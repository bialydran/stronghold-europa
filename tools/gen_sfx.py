"""Studio-grade offline SFX generator for Stronghold Europa.

Generates 44.1 kHz stereo 16-bit PCM WAV files with round-robin variants
into assets/sfx/<key>_<idx>.wav using NumPy only.

Run:
    python tools/gen_sfx.py
"""

from __future__ import annotations

import math
import os
import wave
from pathlib import Path

import numpy as np

SR = 44100
OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "sfx"


# ---------------------------------------------------------------------------
# Basic DSP helpers (NumPy vectorized, zero SciPy dependency)
# ---------------------------------------------------------------------------

def next_pow2(n: int) -> int:
    return 1 << (n - 1).bit_length()


def ensure_stereo(x: np.ndarray) -> np.ndarray:
    if x.ndim == 1:
        return np.stack([x, x], axis=-1).astype(np.float64)
    return x.astype(np.float64)


def pan_stereo(mono: np.ndarray, pan: float | np.ndarray) -> np.ndarray:
    """Equal-power pan in [-1, 1]."""
    p = np.clip(pan, -1.0, 1.0)
    ang = (p + 1.0) * (math.pi * 0.25)
    return np.stack([mono * np.cos(ang), mono * np.sin(ang)], axis=-1)


def delay_stereo(x: np.ndarray, delay_ms: float) -> np.ndarray:
    n = int(round(SR * delay_ms * 0.001))
    if n <= 0:
        return x
    out = np.zeros_like(x)
    if n < len(x):
        out[n:] = x[:-n]
    return out


def haas_widen(mono: np.ndarray, rng: np.random.Generator, ms: float = 0.65, mix: float = 0.45) -> np.ndarray:
    d_n = max(1, int(SR * ms * 0.001))
    delayed = np.zeros_like(mono)
    delayed[d_n:] = mono[:-d_n]
    sign = 1.0 if rng.random() > 0.5 else -1.0
    l = mono * (1.0 - 0.5 * mix) + (delayed if sign > 0 else mono) * (0.5 * mix)
    r = mono * (1.0 - 0.5 * mix) + (mono if sign > 0 else delayed) * (0.5 * mix)
    return np.stack([l, r], axis=-1)


def norm_rms(x: np.ndarray, target: float = 0.25) -> np.ndarray:
    rms = float(np.sqrt(np.mean(x ** 2))) + 1e-12
    return x * (target / rms)


def norm_peak(x: np.ndarray, target: float = 1.0) -> np.ndarray:
    pk = float(np.max(np.abs(x))) + 1e-12
    return x * (target / pk)


def biquad_coeffs(kind: str, freq: float, q: float = 0.7071, gain_db: float = 0.0) -> tuple[np.ndarray, np.ndarray]:
    f = float(np.clip(freq, 18.0, SR * 0.46))
    q = max(float(q), 0.1)
    w0 = 2.0 * math.pi * f / SR
    cw = math.cos(w0)
    sw = math.sin(w0)
    alpha = sw / (2.0 * q)
    a_amp = 10.0 ** (gain_db / 40.0)

    if kind == "lp":
        b = np.array([(1 - cw) * 0.5, 1 - cw, (1 - cw) * 0.5])
        a = np.array([1 + alpha, -2 * cw, 1 - alpha])
    elif kind == "hp":
        b = np.array([(1 + cw) * 0.5, -(1 + cw), (1 + cw) * 0.5])
        a = np.array([1 + alpha, -2 * cw, 1 - alpha])
    elif kind == "bp":
        b = np.array([alpha, 0.0, -alpha])
        a = np.array([1 + alpha, -2 * cw, 1 - alpha])
    elif kind == "peak":
        b = np.array([1 + alpha * a_amp, -2 * cw, 1 - alpha * a_amp])
        a = np.array([1 + alpha / a_amp, -2 * cw, 1 - alpha / a_amp])
    elif kind == "lowshelf":
        sa = 2.0 * math.sqrt(a_amp) * alpha
        b = np.array([
            a_amp * ((a_amp + 1) - (a_amp - 1) * cw + sa),
            2 * a_amp * ((a_amp - 1) - (a_amp + 1) * cw),
            a_amp * ((a_amp + 1) - (a_amp - 1) * cw - sa),
        ])
        a = np.array([
            (a_amp + 1) + (a_amp - 1) * cw + sa,
            -2 * ((a_amp - 1) + (a_amp + 1) * cw),
            (a_amp + 1) + (a_amp - 1) * cw - sa,
        ])
    elif kind == "highshelf":
        sa = 2.0 * math.sqrt(a_amp) * alpha
        b = np.array([
            a_amp * ((a_amp + 1) + (a_amp - 1) * cw + sa),
            -2 * a_amp * ((a_amp - 1) + (a_amp + 1) * cw),
            a_amp * ((a_amp + 1) + (a_amp - 1) * cw - sa),
        ])
        a = np.array([
            (a_amp + 1) - (a_amp - 1) * cw + sa,
            2 * ((a_amp - 1) - (a_amp + 1) * cw),
            (a_amp + 1) - (a_amp - 1) * cw - sa,
        ])
    else:
        raise ValueError(f"Unknown biquad kind: {kind}")

    return b / a[0], a / a[0]


def biquad_filter(x: np.ndarray, kind: str, freq: float, q: float = 0.7071, gain_db: float = 0.0, order: int = 1) -> np.ndarray:
    """Exact causal RBJ biquad via zero-padded FFT (zero pre-ringing, very fast)."""
    b, a = biquad_coeffs(kind, freq, q, gain_db)
    n = len(x)
    pad = min(max(int(SR * 0.18), 4096), max(4096, int(SR * 2.0 / max(freq, 20.0) * max(q, 1.0))))
    n_fft = next_pow2(n + pad)
    w = np.fft.rfftfreq(n_fft, d=1.0 / SR) * (2.0 * math.pi)
    z1 = np.exp(-1j * w)
    z2 = z1 * z1
    h = (b[0] + b[1] * z1 + b[2] * z2) / (a[0] + a[1] * z1 + a[2] * z2)
    if order > 1:
        h = h ** order
    if x.ndim == 1:
        y = np.fft.irfft(np.fft.rfft(x, n_fft) * h, n_fft)[:n]
        return y
    out = np.empty_like(x, dtype=np.float64)
    for ch in range(x.shape[1]):
        out[:, ch] = np.fft.irfft(np.fft.rfft(x[:, ch], n_fft) * h, n_fft)[:n]
    return out


def stft_sweep_filter(
    x: np.ndarray,
    freq_curve: np.ndarray,
    q: float = 2.6,
    kind: str = "bp",
    win_size: int = 512,
    hop: int = 64,
    gain_db: float = 0.0,
) -> np.ndarray:
    """Smooth time-varying spectral filter using Hann-windowed STFT."""
    n = len(x)
    win = np.hanning(win_size)
    # Pad edges so start/end preserve full energy
    pad_l = win_size // 2
    pad_r = win_size
    xp = np.pad(x, (pad_l, pad_r))
    out = np.zeros_like(xp, dtype=np.float64)
    norm = np.zeros_like(xp, dtype=np.float64)
    freqs = np.fft.rfftfreq(win_size, d=1.0 / SR)

    pos = 0
    while pos + win_size <= len(xp):
        center = int(np.clip(pos + win_size // 2 - pad_l, 0, n - 1))
        fc = float(np.clip(freq_curve[center], 25.0, SR * 0.45))
        if kind == "bp":
            ratio = np.log2(np.maximum(freqs, 1.0) / fc)
            bw = 1.0 / max(q, 0.25)
            mag = np.exp(-0.5 * (ratio / bw) ** 2)
        elif kind == "lp":
            ratio = np.maximum(freqs, 1.0) / fc
            mag = 1.0 / np.sqrt(1.0 + ratio ** (2.0 * max(q, 1.0)))
        elif kind == "hp":
            ratio = fc / np.maximum(freqs, 1.0)
            mag = 1.0 / np.sqrt(1.0 + ratio ** (2.0 * max(q, 1.0)))
        elif kind == "peak":
            ratio = np.log2(np.maximum(freqs, 1.0) / fc)
            bw = 1.0 / max(q, 0.25)
            mag = 10.0 ** ((gain_db / 20.0) * np.exp(-0.5 * (ratio / bw) ** 2))
        else:
            mag = np.ones_like(freqs)

        frame = xp[pos : pos + win_size] * win
        yf = np.fft.irfft(np.fft.rfft(frame) * mag, win_size) * win
        out[pos : pos + win_size] += yf
        norm[pos : pos + win_size] += win * win
        pos += hop

    out /= np.maximum(norm, 1e-8)
    return out[pad_l : pad_l + n]


def convolve_stereo(x: np.ndarray, ir: np.ndarray, wet: float = 0.22) -> np.ndarray:
    """Fast stereo FFT convolution preserving tail length = len(x) + ir_tail."""
    xs = ensure_stereo(x)
    # Keep tail proportional to IR length minus small trim
    out_len = len(xs) + len(ir)
    n_fft = next_pow2(out_len)
    out = np.zeros((out_len, 2), dtype=np.float64)
    for ch in range(2):
        # True stereo: L*IR_L + R*IR_R-cross slight blend for natural space
        s_main = np.fft.irfft(np.fft.rfft(xs[:, ch], n_fft) * np.fft.rfft(ir[:, ch], n_fft), n_fft)[:out_len]
        s_cross = np.fft.irfft(np.fft.rfft(xs[:, 1 - ch], n_fft) * np.fft.rfft(ir[:, 1 - ch], n_fft), n_fft)[:out_len]
        out[:, ch] = s_main * 0.78 + s_cross * 0.22
    dry = np.zeros((out_len, 2), dtype=np.float64)
    dry[: len(xs)] = xs
    return dry + out * wet


def build_courtyard_ir(seed: int = 1337, duration: float = 1.15, dark_cutoff: float = 2800.0) -> np.ndarray:
    """Physically-inspired dark Carpathian stone courtyard / mountain pass IR."""
    rng = np.random.default_rng(seed)
    n = int(SR * duration)
    ir = np.zeros((n, 2), dtype=np.float64)

    # Early reflections off stone walls & parapet (11–82 ms)
    early = [
        (11.5, 0.50, -0.55, 5800),
        (17.2, 0.42, 0.62, 5200),
        (24.8, 0.34, -0.25, 4600),
        (33.4, 0.29, 0.42, 4100),
        (46.0, 0.22, -0.68, 3500),
        (61.5, 0.16, 0.52, 2900),
        (79.0, 0.11, -0.18, 2400),
    ]
    for ms, amp, p, lp_f in early:
        idx = int(SR * ms * 0.001)
        if idx + 128 < n:
            burst = rng.normal(0.0, 1.0, 96) * np.hanning(96)
            burst = biquad_filter(burst, "lp", lp_f, 0.7)
            pan_b = pan_stereo(burst * amp, p)
            ir[idx : idx + 96] += pan_b

    # Decorrelated velvet-noise late diffuse tail with frequency-dependent decay
    t = np.arange(n) / SR
    pre_delay = int(SR * 0.014)
    for ch in range(2):
        # Balanced stone reflections: crisp mid-air dies faster than warm body
        low_noise = rng.normal(0.0, 1.0, n)
        mid_noise = rng.normal(0.0, 1.0, n)
        onset = np.clip((t - 0.014) / 0.032, 0.0, 1.0)
        low_env = onset * np.exp(-np.maximum(t - 0.014, 0.0) / 0.24)
        mid_env = onset * np.exp(-np.maximum(t - 0.014, 0.0) / 0.14)
        low_tail = norm_rms(biquad_filter(low_noise, "bp", 480.0, 0.65), 0.18) * low_env
        mid_tail = norm_rms(biquad_filter(biquad_filter(mid_noise, "lp", dark_cutoff, 0.7), "hp", 600.0, 0.7), 0.15) * mid_env
        tail = low_tail + mid_tail
        tail[:pre_delay] = 0.0
        ir[:, ch] += tail

    # Normalize IR energy so wet=1.0 is roughly unity loudness
    rms = np.sqrt(np.mean(ir ** 2)) + 1e-12
    ir *= 0.085 / rms
    return ir


def build_hall_ir(seed: int = 4242, duration: float = 1.35) -> np.ndarray:
    """Wider stone canyon/keep reverb IR for warhorns, bells, and cataclysmic hits."""
    rng = np.random.default_rng(seed)
    n = int(SR * duration)
    ir = np.zeros((n, 2), dtype=np.float64)
    early = [
        (16.0, 0.45, -0.60, 6200),
        (27.5, 0.39, 0.55, 5400),
        (43.0, 0.30, -0.35, 4500),
        (68.0, 0.23, 0.65, 3800),
        (104.0, 0.16, -0.45, 3000),
        (152.0, 0.11, 0.32, 2400),
    ]
    for ms, amp, p, lp_f in early:
        idx = int(SR * ms * 0.001)
        if idx + 160 < n:
            burst = rng.normal(0.0, 1.0, 128) * np.hanning(128)
            burst = biquad_filter(burst, "lp", lp_f, 0.7)
            ir[idx : idx + 128] += pan_stereo(burst * amp, p)

    t = np.arange(n) / SR
    pre = int(SR * 0.022)
    for ch in range(2):
        onset = np.clip((t - 0.022) / 0.06, 0.0, 1.0)
        body = norm_rms(biquad_filter(rng.normal(0.0, 1.0, n), "bp", 560.0, 0.55), 0.18) * onset * np.exp(-np.maximum(t - 0.022, 0.0) / 0.42)
        air = norm_rms(biquad_filter(biquad_filter(rng.normal(0.0, 1.0, n), "lp", 5600.0, 0.7), "hp", 700.0, 0.7), 0.16) * onset * np.exp(-np.maximum(t - 0.022, 0.0) / 0.24)
        tail = body + air
        tail[:pre] = 0.0
        ir[:, ch] += tail

    rms = np.sqrt(np.mean(ir ** 2)) + 1e-12
    ir *= 0.090 / rms
    return ir


COURTYARD_IR = build_courtyard_ir(1337, 0.85, 4800.0)
HALL_IR = build_hall_ir(4242, 1.25)


def pink_noise(n: int, rng: np.random.Generator) -> np.ndarray:
    """1/f-like pink noise via FFT spectral shaping (organic, warm)."""
    w = rng.normal(0.0, 1.0, n)
    spec = np.fft.rfft(w)
    f = np.fft.rfftfreq(n, d=1.0 / SR)
    scale = 1.0 / np.maximum(np.sqrt(f / 100.0), 0.7)
    scale[0] = 0.0
    y = np.fft.irfft(spec * scale, n)
    return y / (np.std(y) + 1e-12)


def brown_noise(n: int, rng: np.random.Generator) -> np.ndarray:
    w = rng.normal(0.0, 1.0, n)
    spec = np.fft.rfft(w)
    f = np.fft.rfftfreq(n, d=1.0 / SR)
    scale = 1.0 / np.maximum(f / 55.0, 1.0)
    scale[0] = 0.0
    y = np.fft.irfft(spec * scale, n)
    return y / (np.std(y) + 1e-12)


def modal_bank(
    t: np.ndarray,
    base_freq: float,
    modes: list[tuple[float, float, float]],
    rng: np.random.Generator,
    detune_cents: float = 0.0,
    attack_s: float = 0.0012,
    glide_ratio: float = 1.0,
    glide_tau: float = 0.025,
    random_phase: bool = False,
) -> np.ndarray:
    """Physical modal resonator bank: modes = [(freq_ratio, amp, decay_tau_s), ...]."""
    out = np.zeros_like(t, dtype=np.float64)
    atk = np.clip(t / max(attack_s, 1e-5), 0.0, 1.0)
    if abs(glide_ratio - 1.0) > 1e-4:
        dt = t[1] - t[0] if len(t) > 1 else 1.0 / SR
        f_env = 1.0 + (glide_ratio - 1.0) * np.exp(-t / max(glide_tau, 1e-4))
        phase_base = np.cumsum(base_freq * f_env) * (2.0 * math.pi * dt)
    else:
        phase_base = 2.0 * math.pi * base_freq * t

    for idx, (ratio, amp, tau) in enumerate(modes):
        cents = rng.uniform(-detune_cents, detune_cents) if detune_cents > 0 else 0.0
        r = ratio * (2.0 ** (cents / 1200.0))
        phi = rng.uniform(0.0, 2.0 * math.pi) if random_phase else (idx * 0.45)
        out += amp * np.exp(-t / max(tau, 1e-4)) * np.sin(phase_base * r + phi)
    return out * atk


def sub_punch(t: np.ndarray, f_start: float, f_end: float, pitch_tau: float, amp_tau: float, drive: float = 1.6, atk_s: float = 0.002) -> np.ndarray:
    """Tight punchy sub-bass thump with fast pitch drop and warm saturation."""
    dt = 1.0 / SR
    freq = f_end + (f_start - f_end) * np.exp(-t / max(pitch_tau, 1e-4))
    phase = np.cumsum(freq) * (2.0 * math.pi * dt)
    raw = np.sin(phase)
    sat = np.tanh(raw * drive) / math.tanh(drive)
    env = np.clip(t / max(atk_s, 1e-5), 0.0, 1.0) * np.exp(-t / max(amp_tau, 1e-4))
    return sat * env


def grain_debris(
    duration: float,
    count: int,
    t_start: float,
    t_end: float,
    freq_range: tuple[float, float],
    q_range: tuple[float, float],
    dur_range_ms: tuple[float, float],
    amp_bias_pow: float,
    rng: np.random.Generator,
    spread: float = 0.85,
) -> np.ndarray:
    """Scatter realistic stone/timber clack micro-grains across stereo field (zero static fizz)."""
    n = int(SR * duration)
    out = np.zeros((n, 2), dtype=np.float64)
    for _ in range(count):
        u = rng.random() ** amp_bias_pow
        at = t_start + u * max(t_end - t_start, 0.005)
        idx = int(at * SR)
        g_ms = rng.uniform(*dur_range_ms)
        g_n = max(48, int(SR * g_ms * 0.001))
        if idx >= n or idx + g_n > n:
            continue
        gt = np.arange(g_n) / SR
        fc = math.exp(rng.uniform(math.log(freq_range[0]), math.log(freq_range[1])))
        q = min(rng.uniform(*q_range), 1.8)
        tau = g_ms * 0.001 * rng.uniform(0.20, 0.34)
        env = np.clip(gt / 0.0012, 0.0, 1.0) * np.exp(-gt / tau)
        # Woody/stony dull knock: damped fundamental + subtle filtered thump (not ringing whistle!)
        body = np.sin(2.0 * math.pi * fc * gt + rng.uniform(0, 0.8)) * 0.55
        body += np.sin(2.0 * math.pi * fc * 1.48 * gt) * 0.25
        thump = biquad_filter(rng.normal(0.0, 1.0, g_n), "lp", min(fc * 1.8, 2200.0), 0.7) * 0.38
        grain = norm_peak((body + thump) * env, 1.0)
        amp = (1.0 - 0.65 * u) * rng.uniform(0.32, 0.95)
        p = rng.uniform(-spread, spread)
        out[idx : idx + g_n] += pan_stereo(grain * amp, p)
    return out


def stone_knock(t: np.ndarray, start_s: float, base_f: float, amp: float, pan: float, rng: np.random.Generator) -> np.ndarray:
    """Clean, physical tumbling stone/boulder or heavy timber thud."""
    lt = np.maximum(t - start_s, 0.0)
    on = (t >= start_s).astype(np.float64)
    th = sub_punch(lt, base_f * 1.6, base_f * 0.55, 0.014, 0.055, drive=1.45, atk_s=0.0012) * 0.78
    mode = modal_bank(
        lt, base_f * 2.2,
        [(1.0, 0.45, 0.028), (1.52, 0.26, 0.018), (2.28, 0.14, 0.011)],
        rng, detune_cents=16.0, attack_s=0.0008,
    ) * 0.42
    sig = (th + mode) * on * amp
    return pan_stereo(sig, pan)


def soft_saturate(x: np.ndarray, drive: float = 1.35) -> np.ndarray:
    """Warm analog-style asymmetric saturation for perceived weight."""
    return np.tanh(x * drive + 0.04 * (x ** 2) * np.sign(x)) / math.tanh(drive)


def bandlimited_saw(phase: np.ndarray, harmonics: int = 24, rolloff: float = 0.0) -> np.ndarray:
    """Alias-free additive sawtooth wave with optional gentle high-harmonic rolloff."""
    out = np.zeros_like(phase, dtype=np.float64)
    for k in range(1, harmonics + 1):
        w = (1.0 / k) * math.exp(-rolloff * (k - 1))
        out += w * np.sin(phase * k)
    return out * 0.55


def finalize_audio(
    x: np.ndarray,
    peak_db: float = -1.2,
    rms_target_db: float | None = None,
    trim_tail_db: float = -54.0,
    fade_in_ms: float = 0.8,
    fade_out_ms: float = 18.0,
    max_dur_s: float | None = None,
    hp_hz: float = 24.0,
) -> np.ndarray:
    """Clean DC, highpass sub-rumble, trim silence tail, apply fades, normalize & peak-limit."""
    xs = ensure_stereo(x)
    xs -= np.mean(xs, axis=0, keepdims=True)
    if hp_hz > 0:
        xs = biquad_filter(xs, "hp", hp_hz, 0.7071)

    if max_dur_s is not None:
        max_n = int(SR * max_dur_s)
        if len(xs) > max_n:
            xs = xs[:max_n].copy()

    # Trim dead tail below threshold (keep a little room so reverb doesn't click)
    env = np.max(np.abs(xs), axis=1)
    peak_raw = float(np.max(env)) + 1e-12
    thresh = peak_raw * (10.0 ** (trim_tail_db / 20.0))
    above = np.where(env > thresh)[0]
    if len(above) > 0:
        end_idx = min(len(xs), int(above[-1]) + int(SR * 0.03))
        xs = xs[:end_idx]

    # Gentle RMS-aware scaling capped by peak_db
    peak_lin = 10.0 ** (peak_db / 20.0)
    peak_now = float(np.max(np.abs(xs))) + 1e-12
    if rms_target_db is not None:
        rms_now = float(np.sqrt(np.mean(xs ** 2))) + 1e-12
        gain = (10.0 ** (rms_target_db / 20.0)) / rms_now
        xs *= gain
        # Soft-limit only if overshooting peak ceiling
        pk = float(np.max(np.abs(xs)))
        if pk > peak_lin:
            xs = np.tanh(xs * (1.0 / peak_lin)) * peak_lin
            # Hard safety cap
            xs *= min(1.0, peak_lin / (float(np.max(np.abs(xs))) + 1e-12))
    else:
        xs *= peak_lin / peak_now

    # Click-free fades
    fi = min(int(SR * fade_in_ms * 0.001), len(xs) // 8)
    if fi > 1:
        xs[:fi] *= np.linspace(0.0, 1.0, fi)[:, None]
    fo = min(int(SR * fade_out_ms * 0.001), len(xs) // 4)
    if fo > 1:
        xs[-fo:] *= (np.linspace(1.0, 0.0, fo) ** 1.6)[:, None]

    # Final safety DC & peak check
    xs -= np.mean(xs, axis=0, keepdims=True)
    xs = np.clip(xs, -peak_lin, peak_lin)
    return xs


def write_wav(path: Path, stereo: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = np.round(np.clip(stereo, -1.0, 1.0) * 32767.0).astype("<i2")
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


# ---------------------------------------------------------------------------
# Sound recipes (18 keys, dark medieval steel/stone/earthshatter palette)
# ---------------------------------------------------------------------------

def make_hit(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Clean meaty impact thwack: tight sub kick + dull armor/flesh thud + brief crisp slap."""
    dur = 0.14 + rng.uniform(-0.01, 0.012)
    n = int(SR * dur)
    t = np.arange(n) / SR
    pv = [0.94, 1.01, 1.08][variant % 3] * rng.uniform(0.98, 1.02)

    sub = sub_punch(t, 168.0 * pv, 56.0 * pv, 0.009, 0.032, drive=1.55, atk_s=0.0007) * 0.85
    body = modal_bank(
        t, 285.0 * pv,
        [(1.0, 0.58, 0.022), (1.58, 0.34, 0.015), (2.37, 0.18, 0.009)],
        rng, detune_cents=10.0, attack_s=0.0006, glide_ratio=1.28, glide_tau=0.010,
    ) * 0.56
    # Clean, short leather/flesh slap (NO harsh static fizz!)
    slap = norm_rms(biquad_filter(pink_noise(n, rng), "bp", 980.0 * pv, 0.9), 0.42) * np.exp(-t / 0.012) * np.clip(t / 0.0005, 0, 1)
    # Subtle short iron mail clink
    iron = modal_bank(
        t, 1180.0 * pv,
        [(1.0, 0.16, 0.024), (2.19, 0.09, 0.014)],
        rng, detune_cents=12.0, attack_s=0.0004,
    ) * 0.24

    mono = biquad_filter(sub + body + slap + iron, "lp", 3600.0, 0.7)
    st = haas_widen(mono, rng, ms=0.35, mix=0.28)
    st = convolve_stereo(st, COURTYARD_IR, wet=0.07)
    return finalize_audio(st, peak_db=-2.0, rms_target_db=-15.2, trim_tail_db=-44.0, max_dur_s=0.19, fade_in_ms=0.4, fade_out_ms=22.0, hp_hz=38.0)


def make_smash(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Heavy clean bone/stone smash: punchy boom, dense crack, tumbling stone taps."""
    dur = 0.36 + rng.uniform(-0.02, 0.02)
    n = int(SR * dur)
    t = np.arange(n) / SR
    pv = [0.95, 1.0, 1.06][variant % 3] * rng.uniform(0.98, 1.02)

    sub = sub_punch(t, 152.0 * pv, 40.0 * pv, 0.015, 0.088, drive=1.7, atk_s=0.0008) * 0.92
    stone = modal_bank(
        t, 178.0 * pv,
        [(1.0, 0.56, 0.052), (1.46, 0.38, 0.036), (2.15, 0.24, 0.024)],
        rng, detune_cents=16.0, attack_s=0.0008, glide_ratio=1.22, glide_tau=0.014,
    ) * 0.58
    # Clean, tight crack (bandlimited so no frying-egg hiss!)
    c1 = norm_rms(biquad_filter(pink_noise(n, rng), "bp", 780.0 * pv, 0.8), 0.54) * np.exp(-t / 0.026)
    c2 = norm_rms(biquad_filter(pink_noise(n, rng), "bp", 1750.0 * pv, 1.0), 0.34) * np.exp(-t / 0.011)
    rumble = norm_rms(biquad_filter(brown_noise(n, rng), "lp", 180.0, 0.7), 0.32) * np.exp(-t / 0.11) * np.clip(t / 0.005, 0, 1)

    mono = biquad_filter(sub + stone + c1 + c2 + rumble, "lp", 3400.0, 0.7)
    st = haas_widen(mono, rng, ms=0.65, mix=0.40)
    # 4 crisp physical stone chunk bounces instead of white-noise static
    st += stone_knock(t, 0.048, 165.0 * pv, 0.30, -0.42, rng)
    st += stone_knock(t, 0.105, 195.0 * pv, 0.22, 0.48, rng)
    st += stone_knock(t, 0.168, 225.0 * pv, 0.15, -0.24, rng)
    st += stone_knock(t, 0.235, 255.0 * pv, 0.10, 0.32, rng)
    st += grain_debris(dur, 18, 0.02, 0.24, (280.0, 1250.0), (0.9, 1.5), (8.0, 22.0), 1.6, rng, 0.75) * 0.22
    st = convolve_stereo(st, COURTYARD_IR, wet=0.17)
    return finalize_audio(st, peak_db=-1.6, rms_target_db=-13.8, trim_tail_db=-44.0, max_dur_s=0.52, fade_in_ms=0.5, fade_out_ms=36.0, hp_hz=34.0)


def make_dash(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Clean athletic evade: tight leather/boot scuff + smooth dark cloak wind whoosh."""
    dur = 0.24
    n = int(SR * dur)
    t = np.arange(n) / SR
    u = t / dur
    dir_sign = -1.0 if variant % 2 == 0 else 1.0

    scuff = norm_rms(biquad_filter(pink_noise(n, rng), "bp", 780.0, 0.9), 0.30) * np.exp(-t / 0.022) * np.clip(t / 0.002, 0, 1)
    thump = sub_punch(t, 120.0, 58.0, 0.013, 0.028, drive=1.35, atk_s=0.002) * 0.34

    # Darker, smoother cloak air displacement (no steam-hiss ssss!)
    fc_curve = 210.0 + 980.0 * (np.sin(np.clip(u * 1.12, 0.0, 1.0) * math.pi) ** 1.1)
    whoosh_hi = norm_rms(stft_sweep_filter(pink_noise(n, rng), fc_curve, q=1.15, kind="bp"), 0.44)
    whoosh_lo = norm_rms(stft_sweep_filter(brown_noise(n, rng), fc_curve * 0.42 + 95.0, q=0.95, kind="bp"), 0.38)
    w_env = (np.sin(np.clip(u, 0.0, 1.0) * math.pi) ** 0.72) * np.exp(-t * 3.2)
    whoosh = (whoosh_hi + whoosh_lo) * w_env

    pan_curve = np.linspace(-0.55 * dir_sign, 0.55 * dir_sign, n)
    st = pan_stereo(whoosh, pan_curve) + haas_widen(scuff + thump, rng, 0.4, 0.3)
    st = biquad_filter(st, "lp", 2600.0, 0.7)
    st = convolve_stereo(st, COURTYARD_IR, wet=0.11)
    return finalize_audio(st, peak_db=-2.2, rms_target_db=-16.0, trim_tail_db=-44.0, max_dur_s=0.34, fade_in_ms=1.0, fade_out_ms=28.0, hp_hz=55.0)


def make_cleave(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Clean heavy horizontal warhammer chop: smooth L->R air tear, iron thump, brief ring."""
    dur = 0.27
    n = int(SR * dur)
    t = np.arange(n) / SR
    u = t / dur
    pv = [0.95, 1.01, 1.07][variant % 3] * rng.uniform(0.98, 1.02)
    dir_sign = 1.0 if variant % 2 == 0 else -1.0

    fc = 1450.0 * pv * np.exp(-u * 1.9) + 190.0
    whoosh = norm_rms(stft_sweep_filter(pink_noise(n, rng), fc, q=1.15, kind="bp"), 0.46)
    w_env = (np.sin(np.clip(u * 1.18, 0.0, 1.0) * math.pi) ** 0.52) * np.exp(-t * 3.6)
    air_low = norm_rms(stft_sweep_filter(brown_noise(n, rng), fc * 0.35 + 100.0, q=0.95, kind="bp"), 0.36) * w_env

    it = np.maximum(t - 0.018, 0.0)
    active = (t >= 0.018).astype(np.float64)
    sub = sub_punch(it, 170.0 * pv, 50.0 * pv, 0.013, 0.058, drive=1.65, atk_s=0.0007) * active * 0.78
    iron_body = modal_bank(
        it, 390.0 * pv,
        [(1.0, 0.44, 0.048), (1.71, 0.28, 0.032), (2.756, 0.20, 0.025)],
        rng, detune_cents=10.0, attack_s=0.0005, glide_ratio=1.16, glide_tau=0.012,
    ) * active * 0.48
    bite = norm_rms(biquad_filter(pink_noise(n, rng), "bp", 1250.0 * pv, 0.9), 0.44) * active * np.exp(-it / 0.016)

    pan_c = np.linspace(-0.62 * dir_sign, 0.62 * dir_sign, n)
    st = pan_stereo(whoosh * w_env + air_low, pan_c)
    st += haas_widen(sub + iron_body + bite, rng, 0.55, 0.42)
    st = biquad_filter(st, "lp", 3600.0, 0.7)
    st = convolve_stereo(st, COURTYARD_IR, wet=0.14)
    return finalize_audio(st, peak_db=-1.6, rms_target_db=-14.2, trim_tail_db=-44.0, max_dur_s=0.40, fade_in_ms=0.5, fade_out_ms=28.0, hp_hz=36.0)


def make_sweep(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Wide massive arcing warhammer swing: smooth swirling air mass, hefty hum, floor brush."""
    dur = 0.36
    n = int(SR * dur)
    t = np.arange(n) / SR
    u = t / dur
    pv = [0.95, 1.0, 1.06][variant % 3] * rng.uniform(0.98, 1.02)
    dir_sign = -1.0 if variant % 2 == 0 else 1.0

    arc = np.sin(np.clip(u, 0.0, 1.0) * math.pi)
    fc1 = (200.0 + 1080.0 * (arc ** 1.05)) * pv
    fc2 = (110.0 + 360.0 * (arc ** 0.9)) * pv
    w1 = norm_rms(stft_sweep_filter(pink_noise(n, rng), fc1, q=1.2, kind="bp"), 0.48) * (arc ** 0.65)
    w2 = norm_rms(stft_sweep_filter(brown_noise(n, rng), fc2, q=0.95, kind="bp"), 0.42) * (arc ** 0.75)

    mt = np.maximum(t - 0.095, 0.0)
    m_on = (t >= 0.095).astype(np.float64)
    heft = sub_punch(mt, 130.0 * pv, 46.0 * pv, 0.026, 0.082, drive=1.5, atk_s=0.010) * m_on * 0.54
    iron = modal_bank(
        t, 330.0 * pv,
        [(1.0, 0.22, 0.14), (2.756, 0.12, 0.08)],
        rng, detune_cents=8.0, attack_s=0.04, glide_ratio=1.16, glide_tau=0.14,
    ) * (arc ** 1.1) * 0.46

    pan_c = np.linspace(-0.78 * dir_sign, 0.78 * dir_sign, n)
    st = pan_stereo(w1 + w2 + iron, pan_c) + haas_widen(heft, rng, 0.6, 0.38)
    st += stone_knock(t, 0.19, 260.0 * pv, 0.14, 0.35 * dir_sign, rng)
    st = biquad_filter(st, "lp", 3200.0, 0.7)
    st = convolve_stereo(st, COURTYARD_IR, wet=0.16)
    return finalize_audio(st, peak_db=-1.6, rms_target_db=-14.0, trim_tail_db=-44.0, max_dur_s=0.50, fade_in_ms=1.0, fade_out_ms=34.0, hp_hz=38.0)


def make_overhead(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Massive clean vertical meteor slam: tight wind drop -> chest-caving boom -> anvil ring -> boulders."""
    dur = 0.68
    n = int(SR * dur)
    t = np.arange(n) / SR
    pv = [0.96, 1.04][variant % 2] * rng.uniform(0.98, 1.02)
    impact_t = 0.048

    air_mask = np.clip(t / impact_t, 0.0, 1.0) * (t < impact_t + 0.015)
    fc_fall = np.linspace(260.0, 1300.0, n)
    fall_air = norm_rms(stft_sweep_filter(pink_noise(n, rng), fc_fall, q=1.1, kind="bp"), 0.42) * (air_mask ** 1.3)

    lt = np.maximum(t - impact_t, 0.0)
    on = (t >= impact_t).astype(np.float64)

    sub = sub_punch(lt, 152.0 * pv, 34.0 * pv, 0.022, 0.18, drive=1.85, atk_s=0.0008) * on * 0.98
    granite = modal_bank(
        lt, 158.0 * pv,
        [(1.0, 0.56, 0.088), (1.42, 0.40, 0.066), (1.94, 0.28, 0.048), (2.68, 0.18, 0.032)],
        rng, detune_cents=18.0, attack_s=0.0008, glide_ratio=1.20, glide_tau=0.018,
    ) * on * 0.52
    anvil = modal_bank(
        lt, 580.0 * pv,
        [(1.0, 0.30, 0.21), (1.51, 0.22, 0.15), (2.756, 0.18, 0.11), (3.92, 0.10, 0.065)],
        rng, detune_cents=6.0, attack_s=0.0005,
    ) * on * 0.42

    crack = norm_rms(biquad_filter(pink_noise(n, rng), "bp", 920.0 * pv, 0.8), 0.60) * on * np.exp(-lt / 0.042)
    snap = norm_rms(biquad_filter(pink_noise(n, rng), "bp", 2200.0 * pv, 0.95), 0.38) * on * np.exp(-lt / 0.012)
    rumble = norm_rms(biquad_filter(brown_noise(n, rng), "lp", 170.0, 0.7), 0.44) * on * np.exp(-lt / 0.24) * np.clip(lt / 0.008, 0, 1)

    mono = biquad_filter(fall_air + sub + granite + anvil + crack + snap + rumble, "lp", 3800.0, 0.7)
    st = haas_widen(mono, rng, ms=0.85, mix=0.50)

    # Distinct clean bouncing stone chunks (ZERO static fizz tail!)
    for bt, bf, ba, bp in [
        (0.145, 138.0, 0.38, -0.45),
        (0.225, 168.0, 0.26, 0.50),
        (0.315, 196.0, 0.18, -0.28),
        (0.410, 224.0, 0.12, 0.38),
        (0.515, 250.0, 0.08, -0.18),
    ]:
        st += stone_knock(t, bt, bf * pv, ba, bp, rng)

    st += grain_debris(dur, 24, impact_t + 0.02, 0.56, (220.0, 1150.0), (0.85, 1.45), (10.0, 28.0), 1.6, rng, 0.88) * 0.24
    st = convolve_stereo(st, HALL_IR, wet=0.25)
    return finalize_audio(st, peak_db=-1.2, rms_target_db=-12.8, trim_tail_db=-44.0, max_dur_s=0.98, fade_in_ms=0.6, fade_out_ms=60.0, hp_hz=32.0)


def make_sunder(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Earth-splitting tectonic rupture: clean sharp crack, triple shockwave boom, boulder tumble."""
    dur = 0.96
    n = int(SR * dur)
    t = np.arange(n) / SR
    pv = [0.96, 1.04][variant % 2] * rng.uniform(0.98, 1.02)

    crack = norm_rms(biquad_filter(pink_noise(n, rng), "bp", 1250.0 * pv, 0.8), 0.64) * np.exp(-t / 0.032)
    snap = norm_rms(biquad_filter(pink_noise(n, rng), "bp", 2400.0 * pv, 0.95), 0.36) * np.exp(-t / 0.012)

    # Cascading tectonic sub-bass shockwaves
    sub = sub_punch(t, 162.0 * pv, 32.0 * pv, 0.030, 0.26, drive=1.9, atk_s=0.001) * 0.96
    pulse1 = sub_punch(np.maximum(t - 0.115, 0.0), 118.0 * pv, 36.0, 0.026, 0.17, 1.75, 0.006) * (t >= 0.115) * 0.68
    pulse2 = sub_punch(np.maximum(t - 0.255, 0.0), 96.0 * pv, 32.0, 0.030, 0.19, 1.65, 0.008) * (t >= 0.255) * 0.48

    # Smooth dark bedrock roar (clean lowpass, NO static saw buzz!)
    bed_env = np.clip(t / 0.015, 0.0, 1.0) * np.exp(-t / 0.40)
    bedrock = norm_rms(biquad_filter(brown_noise(n, rng), "lp", 200.0, 0.75), 0.56) * bed_env
    fc_tear = 1050.0 * np.exp(-t * 2.4) + 150.0
    tear = norm_rms(stft_sweep_filter(pink_noise(n, rng), fc_tear, q=1.1, kind="bp"), 0.42) * np.exp(-t / 0.28)

    # Clean deep stone-bell harmonic resonance
    ring = modal_bank(
        t, 220.0 * pv,
        [(0.5, 0.32, 0.30), (1.0, 0.30, 0.22), (1.498, 0.22, 0.18), (2.756, 0.14, 0.12)],
        rng, detune_cents=10.0, attack_s=0.002,
    ) * 0.38

    mono = biquad_filter(crack + snap + sub + pulse1 + pulse2 + bedrock + tear + ring, "lp", 3400.0, 0.7)
    st = haas_widen(mono, rng, ms=1.0, mix=0.55)

    for bt, bf, ba, bp in [
        (0.09, 128.0, 0.34, -0.52),
        (0.19, 152.0, 0.28, 0.56),
        (0.31, 140.0, 0.22, -0.35),
        (0.45, 174.0, 0.16, 0.42),
        (0.60, 198.0, 0.11, -0.22),
    ]:
        st += stone_knock(t, bt, bf * pv, ba, bp, rng)

    st += grain_debris(dur, 32, 0.02, 0.78, (180.0, 980.0), (0.85, 1.4), (12.0, 32.0), 1.4, rng, 0.92) * 0.26
    st = convolve_stereo(st, HALL_IR, wet=0.28)
    return finalize_audio(st, peak_db=-1.0, rms_target_db=-12.4, trim_tail_db=-44.0, max_dur_s=1.35, fade_in_ms=0.6, fade_out_ms=90.0, hp_hz=30.0)


def make_quake(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Deep clean rolling earthquake: massive beating sub waves, dark bedrock swells, boulder knocks."""
    dur = 1.08
    n = int(SR * dur)
    t = np.arange(n) / SR
    pv = [0.95, 1.05][variant % 2] * rng.uniform(0.98, 1.02)

    sub_env = np.clip(t / 0.016, 0.0, 1.0) * np.exp(-t / 0.52)
    f1 = 48.0 * pv - 10.0 * (1.0 - np.exp(-t / 0.45))
    f2 = 54.6 * pv - 12.0 * (1.0 - np.exp(-t / 0.45))
    ph1 = np.cumsum(f1) * (2.0 * math.pi / SR)
    ph2 = np.cumsum(f2) * (2.0 * math.pi / SR)
    sub = soft_saturate(np.sin(ph1) * 0.65 + np.sin(ph2) * 0.38, drive=1.5) * sub_env * 0.86
    kick = sub_punch(t, 128.0 * pv, 38.0, 0.022, 0.15, drive=1.7, atk_s=0.002) * 0.72

    swell_env = (
        np.exp(-t / 0.58) * 0.65
        + 0.45 * np.exp(-((t - 0.16) / 0.09) ** 2)
        + 0.36 * np.exp(-((t - 0.38) / 0.12) ** 2)
        + 0.24 * np.exp(-((t - 0.64) / 0.14) ** 2)
    ) * np.clip(t / 0.012, 0.0, 1.0)

    # Pure deep rolling bedrock (LP @ 175 Hz -> ZERO gravel hiss/static!)
    rumble_l = norm_rms(biquad_filter(brown_noise(n, rng), "lp", 175.0, 0.75), 0.56) * swell_env
    rumble_r = norm_rms(biquad_filter(brown_noise(n, rng), "lp", 175.0, 0.75), 0.56) * swell_env
    mid_l = norm_rms(biquad_filter(brown_noise(n, rng), "bp", 340.0, 0.85), 0.28) * swell_env
    mid_r = norm_rms(biquad_filter(brown_noise(n, rng), "bp", 370.0, 0.85), 0.28) * swell_env

    st = np.stack([sub + kick + rumble_l + mid_l, sub + kick + rumble_r + mid_r], axis=-1)
    # Tight muffled initial rock-plate shift
    shift = norm_rms(biquad_filter(pink_noise(n, rng), "bp", 680.0, 0.8), 0.42) * np.exp(-t / 0.032)
    st += haas_widen(shift, rng, 0.8, 0.45)

    for bt, bf, ba, bp in [
        (0.08, 118.0, 0.32, -0.58),
        (0.21, 134.0, 0.28, 0.60),
        (0.35, 110.0, 0.24, -0.30),
        (0.51, 146.0, 0.19, 0.44),
        (0.68, 162.0, 0.14, -0.40),
        (0.84, 178.0, 0.09, 0.28),
    ]:
        st += stone_knock(t, bt, bf * pv, ba, bp, rng)

    st += grain_debris(dur, 30, 0.02, 0.90, (160.0, 820.0), (0.85, 1.4), (14.0, 36.0), 1.3, rng, 0.95) * 0.26
    st = biquad_filter(st, "lp", 2400.0, 0.7)
    st = convolve_stereo(st, HALL_IR, wet=0.26)
    return finalize_audio(st, peak_db=-1.2, rms_target_db=-12.4, trim_tail_db=-44.0, max_dur_s=1.48, fade_in_ms=1.0, fade_out_ms=110.0, hp_hz=28.0)


def make_vault(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Heavy heroic armored leap: clean flagstone stomp, iron greave clink, smooth rising air rush."""
    dur = 0.34
    n = int(SR * dur)
    t = np.arange(n) / SR
    u = t / dur
    pv = [0.96, 1.05][variant % 2]

    stomp = sub_punch(t, 145.0 * pv, 50.0 * pv, 0.014, 0.050, drive=1.6, atk_s=0.001) * 0.78
    stone_tap = modal_bank(
        t, 285.0 * pv,
        [(1.0, 0.44, 0.026), (1.64, 0.28, 0.016)],
        rng, detune_cents=12.0, attack_s=0.0007,
    ) * 0.46
    clink = modal_bank(
        t, 1140.0 * pv,
        [(1.0, 0.20, 0.052), (2.14, 0.12, 0.032)],
        rng, detune_cents=10.0, attack_s=0.0005,
    ) * 0.30

    fc_up = 210.0 + 1350.0 * (u ** 0.85)
    air_env = (np.sin(np.clip((u - 0.05) / 0.95, 0.0, 1.0) * math.pi) ** 0.65)
    air = norm_rms(stft_sweep_filter(pink_noise(n, rng), fc_up, q=1.1, kind="bp"), 0.44) * air_env
    body_air = norm_rms(stft_sweep_filter(brown_noise(n, rng), fc_up * 0.38 + 100.0, q=0.95, kind="bp"), 0.34) * air_env

    st = haas_widen(stomp + stone_tap + clink, rng, 0.5, 0.36) + haas_widen(air + body_air, rng, 0.9, 0.6)
    st = biquad_filter(st, "lp", 3000.0, 0.7)
    st = convolve_stereo(st, COURTYARD_IR, wet=0.15)
    return finalize_audio(st, peak_db=-1.6, rms_target_db=-14.6, trim_tail_db=-44.0, max_dur_s=0.50, fade_in_ms=0.6, fade_out_ms=34.0, hp_hz=36.0)


def make_roar(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Primal dark battle-cry shockwave: deep chest bellow + warm brass-like battle horn + air push."""
    dur = 0.82
    n = int(SR * dur)
    t = np.arange(n) / SR
    u = t / dur
    pv = [0.97, 1.04][variant % 2] * rng.uniform(0.98, 1.02)

    # Organic deep chest contour: fierce attack rise, sustained bellow, dark drop
    f0 = (88.0 + 42.0 * np.exp(-((u - 0.14) / 0.20) ** 2) - 20.0 * (u ** 1.35)) * pv
    jitter = norm_rms(biquad_filter(rng.normal(0.0, 1.0, n), "lp", 18.0, 0.7), 1.0)
    f0 = np.maximum(52.0, f0 + jitter * 3.2)
    ph = np.cumsum(f0) * (2.0 * math.pi / SR)

    env = np.clip(t / 0.038, 0.0, 1.0) * (0.88 + 0.12 * np.sin(math.pi * u)) * np.clip((dur - t) / 0.26, 0.0, 1.0) ** 1.35

    # Warm organic additive vocal/horn blend (NO harsh chainsaw sawtooth!)
    chest_wave = (
        0.75 * np.sin(ph)
        + 0.48 * np.sin(2.0 * ph + 0.3)
        + 0.30 * np.sin(3.0 * ph + 0.7)
        + 0.18 * np.sin(4.0 * ph + 1.1)
        + 0.10 * np.sin(5.0 * ph)
        + 0.36 * np.sin(0.5 * ph)  # subharmonic weight
    )
    # Gentle organic breathy roughness (subtle FM wobble, NOT robotic vocoder!)
    growl_mod = 0.82 + 0.18 * np.sin(2.0 * math.pi * 24.0 * t + jitter * 2.5)
    bellow = soft_saturate(chest_wave * growl_mod * 0.75, drive=1.55)

    # Broad, natural warm breath rush (low-Q so zero whistling!)
    breath_raw = pink_noise(n, rng)
    breath = (
        norm_rms(biquad_filter(breath_raw, "bp", 480.0 * pv, 0.85), 0.34)
        + norm_rms(biquad_filter(breath_raw, "bp", 1050.0 * pv, 1.0), 0.24)
    ) * (0.75 + 0.25 * growl_mod)

    # Broad vowel body shaping (open heroic "OH-AAH", super smooth Q!)
    body_bellow = (
        norm_rms(biquad_filter(bellow, "bp", 320.0 * pv, 0.9), 0.44)
        + norm_rms(biquad_filter(bellow, "bp", 720.0 * pv, 1.0), 0.30)
        + norm_rms(biquad_filter(bellow, "lp", 220.0 * pv, 0.7), 0.36)
    )

    puff = sub_punch(t, 128.0 * pv, 46.0 * pv, 0.032, 0.14, 1.5, 0.012) * 0.56
    voice = biquad_filter((body_bellow + breath) * env, "lp", 2200.0, 0.7)

    st = np.stack([
        voice * 0.95 + puff,
        delay_stereo(ensure_stereo(voice), 9.0)[:, 0] * 0.92 + puff,
    ], axis=-1)
    st = convolve_stereo(st, HALL_IR, wet=0.36)
    return finalize_audio(st, peak_db=-1.2, rms_target_db=-12.8, trim_tail_db=-44.0, max_dur_s=1.32, fade_in_ms=2.5, fade_out_ms=95.0, hp_hz=42.0)


def make_brace(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Iron-and-stone guard lock-in: heavy planted boot, forged steel plate clank, taut lock."""
    dur = 0.36 + rng.uniform(-0.02, 0.02)
    n = int(SR * dur)
    t = np.arange(n) / SR
    pv = [0.97, 1.03][variant % 2]

    thud = sub_punch(t, 148.0 * pv, 50.0 * pv, 0.014, 0.058, drive=1.9, atk_s=0.001) * 0.58
    steel = modal_bank(
        t, 520.0 * pv,
        [(1.0, 0.46, 0.16), (1.59, 0.36, 0.12), (2.756, 0.28, 0.09), (3.88, 0.18, 0.055), (5.404, 0.12, 0.032)],
        rng, detune_cents=10.0, attack_s=0.0004,
    ) * 0.62
    lt = np.maximum(t - 0.022, 0.0)
    lon = (t >= 0.022).astype(np.float64)
    latch = modal_bank(
        lt, 1040.0 * pv,
        [(1.0, 0.30, 0.12), (2.01, 0.18, 0.08), (3.12, 0.12, 0.045)],
        rng, detune_cents=6.0, attack_s=0.0004,
    ) * lon * 0.52

    snap = norm_rms(biquad_filter(rng.normal(0.0, 1.0, n), "bp", 3400.0 * pv, 1.4), 0.55) * np.exp(-t / 0.011)
    mono = soft_saturate(thud + steel + latch + snap, drive=1.35)
    st = haas_widen(mono, rng, 0.6, 0.48)
    st = convolve_stereo(st, COURTYARD_IR, wet=0.22)
    return finalize_audio(st, peak_db=-1.2, rms_target_db=-13.6, trim_tail_db=-44.0, max_dur_s=0.56, fade_in_ms=0.5, fade_out_ms=38.0, hp_hz=36.0)


def make_build(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Satisfying medieval fortification placement: heavy timber/stone drop + double mallet tap + iron pin."""
    dur = 0.30 + rng.uniform(-0.015, 0.015)
    n = int(SR * dur)
    t = np.arange(n) / SR
    pv = [0.96, 1.05][variant % 2]

    thud = sub_punch(t, 168.0 * pv, 58.0 * pv, 0.014, 0.048, drive=1.6, atk_s=0.001) * 0.52
    wood = modal_bank(
        t, 285.0 * pv,
        [(1.0, 0.60, 0.044), (1.62, 0.38, 0.028), (2.48, 0.24, 0.018)],
        rng, detune_cents=14.0, attack_s=0.0006,
    ) * 0.68
    grit = norm_rms(biquad_filter(pink_noise(n, rng), "bp", 1250.0, 1.15), 0.44) * np.exp(-t / 0.026)

    t2 = np.maximum(t - 0.072, 0.0)
    on2 = (t >= 0.072).astype(np.float64)
    tap2 = sub_punch(t2, 220.0 * pv, 92.0 * pv, 0.010, 0.032, drive=1.4, atk_s=0.0008) * on2 * 0.42
    wood2 = modal_bank(
        t2, 390.0 * pv,
        [(1.0, 0.52, 0.036), (1.62, 0.32, 0.022)],
        rng, detune_cents=12.0, attack_s=0.0005,
    ) * on2 * 0.56
    rivet = modal_bank(
        t2, 1480.0 * pv,
        [(1.0, 0.26, 0.095), (2.11, 0.16, 0.056), (3.42, 0.10, 0.032)],
        rng, detune_cents=8.0, attack_s=0.0004,
    ) * on2 * 0.48

    mono = soft_saturate(thud + wood + grit + tap2 + wood2 + rivet, drive=1.3)
    st = haas_widen(mono, rng, 0.5, 0.4)
    st += grain_debris(dur, 18, 0.005, 0.16, (350.0, 1400.0), (0.9, 1.5), (6.0, 16.0), 1.6, rng, 0.6) * 0.20
    st = convolve_stereo(st, COURTYARD_IR, wet=0.17)
    return finalize_audio(st, peak_db=-1.6, rms_target_db=-14.2, trim_tail_db=-44.0, max_dur_s=0.46, fade_in_ms=0.5, fade_out_ms=28.0, hp_hz=40.0)


def make_click(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Classy, crisp tactile slate/wood UI tick (zero rubber bubble pop)."""
    dur = 0.062
    n = int(SR * dur)
    t = np.arange(n) / SR
    pv = [0.97, 1.04][variant % 2]

    wood = modal_bank(
        t, 760.0 * pv,
        [(1.0, 0.52, 0.009), (1.72, 0.30, 0.006), (2.88, 0.16, 0.004)],
        rng, detune_cents=8.0, attack_s=0.0003,
    )
    snap = norm_rms(biquad_filter(rng.normal(0.0, 1.0, n), "bp", 2900.0 * pv, 1.7), 0.52) * np.exp(-t / 0.005)
    body = sub_punch(t, 280.0 * pv, 120.0, 0.005, 0.010, 1.25, 0.0004) * 0.22
    mono = wood + snap + body
    mono = biquad_filter(mono, "lp", 5200.0, 0.7)
    st = haas_widen(mono, rng, 0.25, 0.2)
    return finalize_audio(st, peak_db=-2.0, rms_target_db=-19.0, trim_tail_db=-44.0, max_dur_s=0.075, fade_in_ms=0.2, fade_out_ms=10.0, hp_hz=80.0)


def make_lock(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Wolf/enemy telegraph lock-on: taut metallic tension snap + sharp dark blade glint."""
    dur = 0.24
    n = int(SR * dur)
    t = np.arange(n) / SR
    pv = [0.98, 1.03][variant % 2]

    t1_snap = norm_rms(biquad_filter(rng.normal(0.0, 1.0, n), "bp", 3400.0 * pv, 2.0), 0.56) * np.exp(-t / 0.008)
    jaw = modal_bank(
        t, 820.0 * pv,
        [(1.0, 0.42, 0.018), (1.84, 0.24, 0.012)],
        rng, detune_cents=12.0, attack_s=0.0003,
    ) * 0.48

    lt = np.maximum(t - 0.038, 0.0)
    on = (t >= 0.038).astype(np.float64)
    blade = modal_bank(
        lt, 1174.66 * pv,
        [(1.0, 0.34, 0.11), (1.414, 0.26, 0.085), (2.756, 0.18, 0.06), (3.62, 0.10, 0.036)],
        rng, detune_cents=8.0, attack_s=0.0004,
    ) * on * 0.62
    clunk = sub_punch(lt, 210.0 * pv, 80.0, 0.011, 0.028, 1.6, 0.0006) * on * 0.34
    scrape = norm_rms(biquad_filter(pink_noise(n, rng), "hp", 3200.0, 0.9), 0.38) * on * np.exp(-lt / 0.018)

    mono = soft_saturate(t1_snap + jaw + blade + clunk + scrape, drive=1.25)
    st = haas_widen(mono, rng, 0.45, 0.4)
    st = convolve_stereo(st, COURTYARD_IR, wet=0.15)
    return finalize_audio(st, peak_db=-1.6, rms_target_db=-14.6, trim_tail_db=-44.0, max_dur_s=0.36, fade_in_ms=0.3, fade_out_ms=26.0, hp_hz=60.0)


def make_ready(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Heroic charge-max / perfect parry cue: tempered steel anvil strike + warm bronze harmonic swell."""
    dur = 0.60
    n = int(SR * dur)
    t = np.arange(n) / SR
    pv = [1.0, 1.015][variant % 2]

    pulse = sub_punch(t, 175.0 * pv, 73.42 * pv, 0.020, 0.11, drive=1.5, atk_s=0.0015) * 0.34

    bell1 = modal_bank(
        t, 587.33 * pv,
        [(0.5, 0.14, 0.32), (1.0, 0.56, 0.32), (1.50, 0.24, 0.24), (2.0, 0.28, 0.22), (2.756, 0.18, 0.14), (4.08, 0.12, 0.09), (5.40, 0.08, 0.06)],
        rng, detune_cents=4.5, attack_s=0.0007,
    ) * 0.58

    lt = np.maximum(t - 0.055, 0.0)
    on = (t >= 0.055).astype(np.float64)
    bell2 = modal_bank(
        lt, 880.0 * pv,
        [(1.0, 0.48, 0.34), (1.50, 0.22, 0.24), (2.0, 0.26, 0.20), (2.756, 0.18, 0.13), (4.08, 0.10, 0.08)],
        rng, detune_cents=3.5, attack_s=0.0008,
    ) * on * 0.52

    shimmer = norm_rms(stft_sweep_filter(pink_noise(n, rng), np.linspace(1800.0, 5600.0, n), q=2.0, kind="bp"), 0.20)
    shimmer *= (np.sin(np.clip(t / 0.34, 0.0, 1.0) * math.pi) ** 1.1)

    spark = norm_rms(biquad_filter(rng.normal(0.0, 1.0, n), "hp", 3800.0, 0.8), 0.38) * np.exp(-t / 0.012)

    st = haas_widen(pulse + bell1 + spark, rng, 0.5, 0.38) + pan_stereo(bell2, 0.22) + haas_widen(shimmer, rng, 1.4, 0.7)
    st = biquad_filter(st, "lp", 6800.0, 0.7)
    st = convolve_stereo(st, HALL_IR, wet=0.34)
    return finalize_audio(st, peak_db=-1.6, rms_target_db=-14.6, trim_tail_db=-44.0, max_dur_s=0.98, fade_in_ms=0.8, fade_out_ms=70.0, hp_hz=55.0)


def make_loot(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Relic offered/equipped: struck hammered-bronze sanctuary bell chord (warm, medieval, rich)."""
    dur = 0.86
    n = int(SR * dur)
    t = np.arange(n) / SR
    pv = [1.0, 1.012][variant % 2]

    def bronze_bell(start_s: float, f: float, amp: float, decay: float) -> np.ndarray:
        lt = np.maximum(t - start_s, 0.0)
        on = (t >= start_s).astype(np.float64)
        modes = [
            (0.5, 0.22, decay * 1.10),
            (1.0, 0.58, decay),
            (1.189, 0.16, decay * 0.70),
            (1.50, 0.34, decay * 0.84),
            (2.0, 0.36, decay * 0.68),
            (2.756, 0.20, decay * 0.48),
            (3.011, 0.16, decay * 0.42),
            (4.16, 0.12, decay * 0.28),
            (5.40, 0.08, decay * 0.18),
        ]
        sig = modal_bank(lt, f * pv, modes, rng, detune_cents=4.0, attack_s=0.001)
        strike = norm_rms(biquad_filter(rng.normal(0.0, 1.0, n), "bp", f * 3.8, 2.0), 0.38) * np.exp(-lt / 0.010)
        return (sig + strike) * on * amp

    b1 = bronze_bell(0.0, 293.66, 0.44, 0.46)
    b2 = bronze_bell(0.09, 440.0, 0.40, 0.44)
    b3 = bronze_bell(0.18, 587.33, 0.40, 0.50)

    clasp = sub_punch(t, 130.0, 62.0, 0.014, 0.040, 1.35, 0.001) * 0.18

    st = pan_stereo(b1, -0.25) + pan_stereo(b2, 0.22) + pan_stereo(b3, 0.0) + haas_widen(clasp, rng, 0.4, 0.3)
    st = biquad_filter(st, "highshelf", 2100.0, 0.7, gain_db=4.5)
    st = convolve_stereo(st, HALL_IR, wet=0.38)
    return finalize_audio(st, peak_db=-1.6, rms_target_db=-14.6, trim_tail_db=-44.0, max_dur_s=1.35, fade_in_ms=1.0, fade_out_ms=95.0, hp_hz=55.0)


def make_fall(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Clean structural masonry & heavy timber collapse (distinct tumbling boulders, ZERO fizz)."""
    dur = 0.78
    n = int(SR * dur)
    t = np.arange(n) / SR
    pv = [0.95, 1.04][variant % 2]

    st = np.zeros((n, 2), dtype=np.float64)

    # Initial clean timber beam / masonry snap
    crack = norm_rms(biquad_filter(pink_noise(n, rng), "bp", 920.0 * pv, 0.85), 0.46) * np.exp(-t / 0.022)
    timber = modal_bank(
        t, 280.0 * pv,
        [(1.0, 0.50, 0.044), (1.62, 0.32, 0.028), (2.48, 0.20, 0.018)],
        rng, detune_cents=18.0, attack_s=0.0007,
    ) * 0.54
    st += haas_widen(crack + timber, rng, 0.65, 0.45)

    # Unmistakable staggered tumbling boulder & heavy beam crashes
    for at, amp, pan, bf in [
        (0.018, 0.95, -0.15, 128.0),
        (0.118, 0.76,  0.50, 108.0),
        (0.212, 0.60, -0.52, 142.0),
        (0.325, 0.45,  0.30, 118.0),
        (0.450, 0.32, -0.34, 156.0),
        (0.575, 0.22,  0.58, 174.0),
        (0.680, 0.14, -0.20, 192.0),
    ]:
        st += stone_knock(t, at + rng.uniform(-0.008, 0.012), bf * pv, amp * 0.82, pan, rng)

    rumble_l = norm_rms(biquad_filter(brown_noise(n, rng), "lp", 185.0, 0.7), 0.36) * np.exp(-t / 0.34) * np.clip(t / 0.02, 0, 1)
    rumble_r = norm_rms(biquad_filter(brown_noise(n, rng), "lp", 185.0, 0.7), 0.36) * np.exp(-t / 0.34) * np.clip(t / 0.02, 0, 1)
    st += np.stack([rumble_l, rumble_r], axis=-1)

    st += grain_debris(dur, 36, 0.015, 0.72, (190.0, 1050.0), (0.85, 1.45), (10.0, 30.0), 1.3, rng, 0.92) * 0.28
    st = biquad_filter(st, "lp", 2900.0, 0.7)
    st = convolve_stereo(st, HALL_IR, wet=0.28)
    return finalize_audio(st, peak_db=-1.4, rms_target_db=-13.2, trim_tail_db=-44.0, max_dur_s=1.18, fade_in_ms=0.6, fade_out_ms=85.0, hp_hz=32.0)


def make_wave(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Noble Carpathian siege warhorn: warm additive brass horn call (D3/A3 over D2) + war drum."""
    dur = 1.68
    n = int(SR * dur)
    t = np.arange(n) / SR
    pv = [0.995, 1.015][variant % 2]

    def noble_horn(freq_hz: float, start_s: float, hold_s: float, amp: float, detune_cents: float = 0.0) -> np.ndarray:
        lt = np.maximum(t - start_s, 0.0)
        on = (t >= start_s).astype(np.float64)
        atk = np.clip(lt / 0.16, 0.0, 1.0) ** 0.75
        rel = np.clip((start_s + hold_s - t) / 0.44, 0.0, 1.0) ** 1.35
        env = atk * rel * on

        # Warm realistic French/warhorn pitch scoop + slow late vibrato
        vib = np.clip((lt - 0.30) / 0.35, 0.0, 1.0) * 0.0038 * np.sin(2.0 * math.pi * 4.4 * lt)
        scoop = 1.0 - 0.016 * np.exp(-lt / 0.09)
        f_inst = freq_hz * pv * (2.0 ** (detune_cents / 1200.0)) * scoop * (1.0 + vib)
        ph = np.cumsum(f_inst) * (2.0 * math.pi / SR)

        # Measured warm brass horn harmonic envelope (rich 1..5, silky bloom on 2..4 during swell!)
        swell = 0.35 + 0.65 * (atk ** 1.2)
        coeffs = [
            (1, 0.85, 0.0),
            (2, 0.78 * swell, 0.25),
            (3, 0.56 * swell, 0.50),
            (4, 0.38 * swell, 0.75),
            (5, 0.24 * swell, 1.0),
            (6, 0.14 * swell, 1.2),
            (7, 0.08 * swell, 1.4),
            (8, 0.045 * swell, 1.6),
        ]
        sig = np.zeros_like(t)
        for k, a_k, phi_k in coeffs:
            sig += a_k * np.sin(ph * k + phi_k)

        # Subtle warm air puff on attack only
        puff = norm_rms(biquad_filter(pink_noise(n, rng), "bp", freq_hz * 3.0, 1.2), 0.10) * np.exp(-lt / 0.14) * on
        # Gentle brass bell warmth filter (zero buzzing fuzz!)
        horn = biquad_filter(sig * 0.45 + puff, "lp", 2200.0, 0.72)
        return horn * env * amp

    # Two dignified distant war-drum pulses
    d1 = sub_punch(t, 112.0 * pv, 54.0 * pv, 0.025, 0.16, drive=1.45, atk_s=0.005) * 0.46
    d1_skin = norm_rms(biquad_filter(pink_noise(n, rng), "bp", 280.0, 1.0), 0.16) * np.exp(-t / 0.048)
    dt2 = np.maximum(t - 0.38, 0.0)
    d2 = sub_punch(dt2, 102.0 * pv, 50.0 * pv, 0.026, 0.18, drive=1.4, atk_s=0.005) * (t >= 0.38) * 0.34

    # Classic majestic medieval horn call: warm D2 drone + bold A2 -> D3 -> A3 fifth chord
    h_low1 = noble_horn(73.42,  0.04, 1.50, 0.36, -4.0)   # D2
    h_low2 = noble_horn(146.83, 0.06, 1.48, 0.68, -2.5)   # D3 main
    h_low3 = noble_horn(146.83, 0.08, 1.46, 0.56,  3.5)   # D3 chorus pair
    h_fif  = noble_horn(220.0,  0.34, 1.22, 0.60, -2.0)   # A3 answering fifth
    h_oct  = noble_horn(293.66, 0.58, 0.98, 0.40,  2.5)   # D4 heroic top bloom

    st = (
        pan_stereo(h_low1,  0.0)
        + pan_stereo(h_low2, -0.28)
        + pan_stereo(h_low3,  0.28)
        + pan_stereo(h_fif,  -0.18)
        + pan_stereo(h_oct,   0.22)
        + haas_widen(d1 + d1_skin + d2, rng, 0.9, 0.48)
    )
    st = biquad_filter(st, "lp", 2600.0, 0.7)
    st = convolve_stereo(st, HALL_IR, wet=0.44)
    return finalize_audio(st, peak_db=-1.2, rms_target_db=-13.8, trim_tail_db=-44.0, max_dur_s=2.35, fade_in_ms=3.0, fade_out_ms=160.0, hp_hz=48.0)


# ---------------------------------------------------------------------------
# Manifest & generator runner
# ---------------------------------------------------------------------------

RECIPES = [
    ("hit",      make_hit,      3),
    ("smash",    make_smash,    3),
    ("dash",     make_dash,     2),
    ("loot",     make_loot,     2),
    ("wave",     make_wave,     2),
    ("fall",     make_fall,     2),
    ("build",    make_build,    2),
    ("click",    make_click,    2),
    ("cleave",   make_cleave,   3),
    ("sweep",    make_sweep,    3),
    ("overhead", make_overhead, 2),
    ("sunder",   make_sunder,   2),
    ("roar",     make_roar,     2),
    ("vault",    make_vault,    2),
    ("quake",    make_quake,    2),
    ("brace",    make_brace,    2),
    ("lock",     make_lock,     2),
    ("ready",    make_ready,    2),
]


def audit_wav(stereo: np.ndarray) -> tuple[float, float, float, float, float, float]:
    peak_db = 20.0 * math.log10(float(np.max(np.abs(stereo))) + 1e-12)
    rms_db = 20.0 * math.log10(float(np.sqrt(np.mean(stereo ** 2))) + 1e-12)
    crest_db = peak_db - rms_db
    mono = np.mean(stereo, axis=1)
    spec = np.abs(np.fft.rfft(mono)) ** 2
    freqs = np.fft.rfftfreq(len(mono), d=1.0 / SR)
    total = float(np.sum(spec)) + 1e-12
    low_pct = 100.0 * float(np.sum(spec[freqs < 250.0])) / total
    mid_pct = 100.0 * float(np.sum(spec[(freqs >= 250.0) & (freqs < 2500.0)])) / total
    hi_pct = 100.0 * float(np.sum(spec[freqs >= 2500.0])) / total
    return peak_db, rms_db, crest_db, low_pct, mid_pct, hi_pct


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    total_bytes = 0
    print(f"{'FILE':<18} {'DUR':>5} {'PEAK':>6} {'RMS':>6} {'CREST':>6} {'LOW%':>5} {'MID%':>5} {'HI%':>5}")
    print("-" * 68)
    for key, fn, count in RECIPES:
        for i in range(count):
            seed = (sum(ord(c) * (idx + 1) * 31 for idx, c in enumerate(key)) + i * 9973) & 0xFFFFFFFF
            rng = np.random.default_rng(seed)
            audio = fn(rng, i)
            out_path = OUT_DIR / f"{key}_{i}.wav"
            write_wav(out_path, audio)
            size = out_path.stat().st_size
            total_bytes += size
            dur = len(audio) / SR
            pk, rms, cr, lo, md, hi = audit_wav(audio)
            print(f"{out_path.name:<18} {dur:>4.2f}s {pk:>5.1f} {rms:>5.1f} {cr:>5.1f} {lo:>4.0f}% {md:>4.0f}% {hi:>4.0f}%")
    print("-" * 68)
    print(f"Generated {sum(c for _, _, c in RECIPES)} WAV files ({total_bytes / 1024 / 1024:.2f} MB) in {OUT_DIR}")


if __name__ == "__main__":
    main()
