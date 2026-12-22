extends RefCounted

# High-craft medieval fantasy UI icon atlas & sculpted frame drawing helpers.
# Bakes multi-layered shaded SVG icons (gradients, ink outlines, metallic rims, glow)
# at 2x resolution into cached ImageTextures for razor-sharp rendering at 1440x810.

const PAL := {
	"iron_dark": Color("0a101df0"),
	"iron_mid": Color("141e33f2"),
	"iron_light": Color("243452"),
	"panel_bg": Color("09101eec"),
	"panel_deep": Color("060b16f5"),
	"gold": Color("e8be6b"),
	"gold_bright": Color("ffe29c"),
	"gold_dim": Color("8a6d3b"),
	"gold_dark": Color("47361d"),
	"ivory": Color("f6efe0"),
	"muted": Color("9aa9c4"),
	"ruby": Color("d12c38"),
	"ruby_hi": Color("ff6b6b"),
	"emerald": Color("1f8446"),
	"emerald_hi": Color("6ef09c"),
	"mana": Color("1c74c9"),
	"mana_hi": Color("88dcff"),
	"arcane": Color("9b63f5"),
	"amber": Color("f2922c"),
}

static var _cache: Dictionary = {}


# Returns a cached 2x-DPI ImageTexture for any icon key.
static func tex(key: String) -> ImageTexture:
	if _cache.has(key):
		return _cache[key]
	var body := _svg_body(key)
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 96 96">' + _svg_defs() + body + '</svg>'
	var img := Image.new()
	var err := img.load_svg_from_string(svg, 1.5)
	if err != OK:
		img = Image.create(64, 64, false, Image.FORMAT_RGBA8)
		img.fill(Color("e8be6b"))
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


static func _svg_defs() -> String:
	return """
<defs>
  <linearGradient id="gGold" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0%" stop-color="#fff0b8"/><stop offset="48%" stop-color="#e8b84c"/><stop offset="100%" stop-color="#8c5f18"/>
  </linearGradient>
  <linearGradient id="gSteel" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0%" stop-color="#eef5ff"/><stop offset="45%" stop-color="#9db0c9"/><stop offset="100%" stop-color="#3c495e"/>
  </linearGradient>
  <linearGradient id="gWood" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0%" stop-color="#a86f3e"/><stop offset="100%" stop-color="#4a2a12"/>
  </linearGradient>
  <linearGradient id="gFire" x1="0" y1="1" x2="0" y2="0">
    <stop offset="0%" stop-color="#c92412"/><stop offset="52%" stop-color="#ff7a1c"/><stop offset="100%" stop-color="#fff099"/>
  </linearGradient>
  <linearGradient id="gMana" x1="0" y1="0" x2="0.8" y2="1">
    <stop offset="0%" stop-color="#b8f2ff"/><stop offset="45%" stop-color="#33a8ff"/><stop offset="100%" stop-color="#124a9e"/>
  </linearGradient>
  <linearGradient id="gArcane" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0%" stop-color="#f0c8ff"/><stop offset="50%" stop-color="#9a52ff"/><stop offset="100%" stop-color="#401a8c"/>
  </linearGradient>
  <linearGradient id="gPoison" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0%" stop-color="#b8ff85"/><stop offset="50%" stop-color="#3bc954"/><stop offset="100%" stop-color="#145c26"/>
  </linearGradient>
  <linearGradient id="gCrimson" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0%" stop-color="#ff8a7a"/><stop offset="50%" stop-color="#d62b38"/><stop offset="100%" stop-color="#690e1c"/>
  </linearGradient>
  <radialGradient id="bgWarm" cx="50%" cy="45%" r="55%">
    <stop offset="0%" stop-color="#4a2e16"/><stop offset="100%" stop-color="#0d111c"/>
  </radialGradient>
  <radialGradient id="bgBlue" cx="50%" cy="45%" r="55%">
    <stop offset="0%" stop-color="#163a66"/><stop offset="100%" stop-color="#090f1d"/>
  </radialGradient>
  <radialGradient id="bgArcane" cx="50%" cy="45%" r="55%">
    <stop offset="0%" stop-color="#381d66"/><stop offset="100%" stop-color="#0b0c1c"/>
  </radialGradient>
  <radialGradient id="bgGreen" cx="50%" cy="45%" r="55%">
    <stop offset="0%" stop-color="#17472a"/><stop offset="100%" stop-color="#091315"/>
  </radialGradient>
  <radialGradient id="bgRed" cx="50%" cy="45%" r="55%">
    <stop offset="0%" stop-color="#52161c"/><stop offset="100%" stop-color="#0f0b14"/>
  </radialGradient>
</defs>"""


static func _svg_body(key: String) -> String:
	match key:
		# --- Class Crests ---
		"hero_vanguard":
			return """<rect width="96" height="96" rx="14" fill="url(#bgBlue)"/>
<path d="M48 12 C28 16 20 34 22 56 L30 78 L48 84 L66 78 L74 56 C76 34 68 16 48 12 Z" fill="url(#gSteel)" stroke="#0c1220" stroke-width="3"/>
<path d="M48 12 L48 84" stroke="#3b4d68" stroke-width="2.5"/>
<path d="M26 44 L44 50 L44 58 L28 54 Z M70 44 L52 50 L52 58 L68 54 Z" fill="#101829"/>
<path d="M48 6 L56 26 L48 22 L40 26 Z" fill="url(#gGold)" stroke="#1b1408" stroke-width="2"/>
<path d="M18 32 Q10 18 28 24 M78 32 Q86 18 68 24" fill="none" stroke="url(#gGold)" stroke-width="5" stroke-linecap="round"/>"""
		"hero_magus":
			return """<rect width="96" height="96" rx="14" fill="url(#bgArcane)"/>
<path d="M48 10 L70 58 L84 64 L48 74 L12 64 L26 58 Z" fill="url(#gArcane)" stroke="#140924" stroke-width="3"/>
<path d="M24 58 Q48 66 72 58" fill="none" stroke="url(#gGold)" stroke-width="5"/>
<circle cx="48" cy="40" r="10" fill="url(#gMana)" stroke="#fff" stroke-width="2"/>
<path d="M48 22 L52 34 L64 38 L52 42 L48 54 L44 42 L32 38 L44 34 Z" fill="url(#gGold)" opacity="0.9"/>"""
		"hero_arbalest":
			return """<rect width="96" height="96" rx="14" fill="url(#bgGreen)"/>
<path d="M18 30 Q48 14 78 30" fill="none" stroke="url(#gWood)" stroke-width="8" stroke-linecap="round"/>
<path d="M20 31 L48 56 L76 31" fill="none" stroke="#e8dcc0" stroke-width="2.5"/>
<rect x="44" y="18" width="8" height="62" rx="3" fill="url(#gWood)" stroke="#1a120a" stroke-width="2.5"/>
<polygon points="48,10 56,26 40,26" fill="url(#gSteel)" stroke="#101824" stroke-width="2"/>
<circle cx="48" cy="54" r="6" fill="url(#gGold)"/>"""
		"hero_warden":
			return """<rect width="96" height="96" rx="14" fill="url(#bgWarm)"/>
<circle cx="48" cy="48" r="28" fill="none" stroke="url(#gGold)" stroke-width="4" opacity="0.65"/>
<path d="M48 10 L55 36 L82 48 L55 60 L48 86 L41 60 L14 48 L41 36 Z" fill="url(#gGold)" stroke="#291a08" stroke-width="2.5"/>
<circle cx="48" cy="48" r="10" fill="url(#gMana)" stroke="#fff5cc" stroke-width="2.5"/>"""

		# --- Vanguard Skills ---
		"sk_vanguard_0": # Hammer Chain
			return """<rect width="96" height="96" rx="10" fill="url(#bgWarm)"/>
<path d="M18 76 L58 36" stroke="url(#gWood)" stroke-width="10" stroke-linecap="round"/>
<rect x="42" y="14" width="38" height="24" rx="4" transform="rotate(45 61 26)" fill="url(#gSteel)" stroke="#0d1320" stroke-width="3"/>
<path d="M16 32 Q36 10 68 18" fill="none" stroke="url(#gGold)" stroke-width="4" stroke-linecap="round" opacity="0.9"/>"""
		"sk_vanguard_1": # Charged Sunder
			return """<rect width="96" height="96" rx="10" fill="url(#bgRed)"/>
<path d="M12 78 L34 52 L28 46 L52 24 L48 16 L84 14 L64 46 L72 52 L42 82 Z" fill="url(#gFire)" stroke="#1e0808" stroke-width="3"/>
<path d="M22 76 L46 48 L40 44 L72 20" fill="none" stroke="#fff4bf" stroke-width="4" stroke-linecap="round"/>"""
		"sk_vanguard_2": # Upheaval (Pull)
			return """<rect width="96" height="96" rx="10" fill="url(#bgWarm)"/>
<circle cx="48" cy="48" r="12" fill="url(#gGold)" stroke="#241506" stroke-width="3"/>
<path d="M16 16 L36 36 M36 24 L36 36 L24 36 M80 16 L60 36 M60 24 L60 36 L72 36 M16 80 L36 60 M24 60 L36 60 L36 72 M80 80 L60 60 M72 60 L60 60 L60 72" fill="none" stroke="url(#gGold)" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>"""
		"sk_vanguard_3": # Vault Slam
			return """<rect width="96" height="96" rx="10" fill="url(#bgBlue)"/>
<path d="M16 64 Q36 10 68 54" fill="none" stroke="url(#gGold)" stroke-width="6" stroke-linecap="round"/>
<polygon points="72,62 56,52 74,40" fill="url(#gGold)"/>
<path d="M14 76 L32 68 L48 80 L66 66 L84 76" fill="none" stroke="url(#gFire)" stroke-width="5" stroke-linecap="round"/>"""
		"sk_vanguard_4": # Shatter Roar
			return """<rect width="96" height="96" rx="10" fill="url(#bgBlue)"/>
<path d="M16 42 L34 38 L52 20 L52 76 L34 58 L16 54 Z" fill="url(#gGold)" stroke="#1c1306" stroke-width="3"/>
<path d="M62 34 Q72 48 62 62 M72 24 Q88 48 72 72" fill="none" stroke="url(#gMana)" stroke-width="5" stroke-linecap="round"/>"""
		"sk_vanguard_5": # Cataclysm
			return """<rect width="96" height="96" rx="10" fill="url(#bgRed)"/>
<circle cx="48" cy="48" r="32" fill="none" stroke="url(#gGold)" stroke-width="3" opacity="0.6"/>
<path d="M48 8 L56 38 L86 26 L60 48 L86 70 L56 58 L48 88 L40 58 L10 70 L36 48 L10 26 L40 38 Z" fill="url(#gFire)" stroke="#240a06" stroke-width="2.5"/>
<circle cx="48" cy="48" r="10" fill="#fff7cc"/>"""

		# --- Magus Skills ---
		"sk_magus_0":
			return """<rect width="96" height="96" rx="10" fill="url(#bgBlue)"/>
<path d="M16 74 L58 34" stroke="url(#gMana)" stroke-width="8" stroke-linecap="round" opacity="0.7"/>
<circle cx="64" cy="30" r="16" fill="url(#gMana)" stroke="#e6fbff" stroke-width="3"/>"""
		"sk_magus_1":
			return """<rect width="96" height="96" rx="10" fill="url(#bgArcane)"/>
<path d="M14 82 L82 14" stroke="url(#gArcane)" stroke-width="14" stroke-linecap="round"/>
<path d="M18 78 L80 16" stroke="#f7e3ff" stroke-width="4" stroke-linecap="round"/>
<polygon points="86,10 64,16 80,32" fill="#ffffff"/>"""
		"sk_magus_2":
			return """<rect width="96" height="96" rx="10" fill="url(#bgBlue)"/>
<circle cx="48" cy="48" r="32" fill="none" stroke="url(#gMana)" stroke-width="6"/>
<circle cx="48" cy="48" r="18" fill="none" stroke="#d4f6ff" stroke-width="4"/>
<circle cx="48" cy="48" r="7" fill="#ffffff"/>"""
		"sk_magus_3":
			return """<rect width="96" height="96" rx="10" fill="url(#bgArcane)"/>
<path d="M22 66 Q48 16 74 30" fill="none" stroke="url(#gArcane)" stroke-width="7" stroke-dasharray="8 6" stroke-linecap="round"/>
<polygon points="82,34 62,18 66,44" fill="#f0d4ff"/>
<circle cx="22" cy="66" r="9" fill="url(#gArcane)" opacity="0.55"/>"""
		"sk_magus_4":
			return """<rect width="96" height="96" rx="10" fill="url(#bgBlue)"/>
<circle cx="48" cy="48" r="24" fill="none" stroke="url(#gGold)" stroke-width="7" stroke-dasharray="12 6"/>
<path d="M52 20 L34 50 L48 50 L42 76 L64 44 L50 44 Z" fill="url(#gMana)" stroke="#0c1930" stroke-width="2"/>"""
		"sk_magus_5":
			return """<rect width="96" height="96" rx="10" fill="url(#bgRed)"/>
<path d="M22 14 L64 56" stroke="url(#gFire)" stroke-width="14" stroke-linecap="round"/>
<circle cx="62" cy="58" r="20" fill="url(#gFire)" stroke="#380d06" stroke-width="3"/>
<circle cx="58" cy="54" r="8" fill="#fff5ba"/>"""

		# --- Arbalest Skills ---
		"sk_arbalest_0":
			return """<rect width="96" height="96" rx="10" fill="url(#bgGreen)"/>
<path d="M18 76 L74 22" stroke="url(#gGold)" stroke-width="7" stroke-linecap="round"/>
<polygon points="82,14 60,18 78,36" fill="url(#gSteel)"/>
<path d="M16 64 L32 80" stroke="#78f09c" stroke-width="5" stroke-linecap="round"/>"""
		"sk_arbalest_1":
			return """<rect width="96" height="96" rx="10" fill="url(#bgWarm)"/>
<path d="M12 76 L80 20" stroke="url(#gFire)" stroke-width="9" stroke-linecap="round"/>
<polygon points="86,14 60,18 76,38" fill="#fff2b2"/>
<circle cx="48" cy="46" r="14" fill="none" stroke="#ff9642" stroke-width="4"/>"""
		"sk_arbalest_2":
			return """<rect width="96" height="96" rx="10" fill="url(#bgGreen)"/>
<path d="M22 76 L34 20 M22 76 L58 24 M22 76 L78 46" stroke="url(#gGold)" stroke-width="5" stroke-linecap="round"/>
<polygon points="36,14 26,28 42,30" fill="url(#gSteel)"/>
<polygon points="62,18 50,28 64,34" fill="url(#gSteel)"/>
<polygon points="84,44 68,42 74,56" fill="url(#gSteel)"/>"""
		"sk_arbalest_3":
			return """<rect width="96" height="96" rx="10" fill="url(#bgGreen)"/>
<path d="M74 62 Q48 16 20 56" fill="none" stroke="#7bf09d" stroke-width="6" stroke-linecap="round"/>
<polygon points="14,64 18,44 32,58" fill="#7bf09d"/>
<polygon points="56,74 64,58 72,74" fill="url(#gSteel)"/>
<polygon points="36,78 44,62 52,78" fill="url(#gSteel)"/>"""
		"sk_arbalest_4":
			return """<rect width="96" height="96" rx="10" fill="url(#bgRed)"/>
<circle cx="48" cy="48" r="28" fill="none" stroke="url(#gCrimson)" stroke-width="6"/>
<path d="M48 12 L48 32 M48 64 L48 84 M12 48 L32 48 M64 48 L84 48" stroke="#ff8278" stroke-width="5" stroke-linecap="round"/>
<circle cx="48" cy="48" r="7" fill="#ff544a"/>"""
		"sk_arbalest_5":
			return """<rect width="96" height="96" rx="10" fill="url(#bgWarm)"/>
<path d="M24 14 L24 72 M48 18 L48 78 M72 14 L72 72" stroke="url(#gGold)" stroke-width="5" stroke-linecap="round"/>
<polygon points="24,82 16,66 32,66" fill="#fff0b8"/>
<polygon points="48,86 40,70 56,70" fill="#fff0b8"/>
<polygon points="72,82 64,66 80,66" fill="#fff0b8"/>"""

		# --- Warden Skills ---
		"sk_warden_0":
			return """<rect width="96" height="96" rx="10" fill="url(#bgWarm)"/>
<path d="M20 78 L72 26" stroke="url(#gGold)" stroke-width="7" stroke-linecap="round"/>
<path d="M52 16 Q80 20 76 48 L56 36 Z" fill="url(#gSteel)" stroke="#141a29" stroke-width="2.5"/>
<path d="M24 30 Q48 12 76 30" fill="none" stroke="url(#gMana)" stroke-width="4" stroke-linecap="round"/>"""
		"sk_warden_1":
			return """<rect width="96" height="96" rx="10" fill="url(#bgWarm)"/>
<path d="M16 80 L76 20" stroke="url(#gGold)" stroke-width="11" stroke-linecap="round"/>
<polygon points="84,12 58,20 76,38" fill="#fff6cc"/>"""
		"sk_warden_2":
			return """<rect width="96" height="96" rx="10" fill="url(#bgWarm)"/>
<circle cx="48" cy="48" r="28" fill="none" stroke="url(#gGold)" stroke-width="7" stroke-dasharray="30 10"/>
<circle cx="48" cy="48" r="10" fill="url(#gSteel)"/>"""
		"sk_warden_3":
			return """<rect width="96" height="96" rx="10" fill="url(#bgBlue)"/>
<rect x="24" y="14" width="6" height="70" fill="url(#gGold)"/>
<path d="M30 18 L76 26 L64 42 L76 58 L30 56 Z" fill="url(#gCrimson)" stroke="url(#gGold)" stroke-width="3"/>
<polygon points="48,30 52,38 60,40 52,44 48,52 44,44 36,40 44,38" fill="#ffe89c"/>"""
		"sk_warden_4":
			return """<rect width="96" height="96" rx="10" fill="url(#bgBlue)"/>
<path d="M28 70 L34 32 L40 40 L48 22 L56 40 L62 32 L68 70 Z" fill="url(#gGold)" stroke="#241606" stroke-width="2.5"/>
<circle cx="48" cy="48" r="34" fill="none" stroke="url(#gMana)" stroke-width="4" stroke-dasharray="10 6"/>"""
		"sk_warden_5":
			return """<rect width="96" height="96" rx="10" fill="url(#bgWarm)"/>
<circle cx="48" cy="48" r="18" fill="#fff4be" stroke="url(#gGold)" stroke-width="4"/>
<path d="M48 8 L48 24 M48 72 L48 88 M8 48 L24 48 M72 48 L88 48 M18 18 L30 30 M66 66 L78 78 M78 18 L66 30 M30 66 L18 78" stroke="url(#gGold)" stroke-width="5" stroke-linecap="round"/>"""

		# --- 16 Defenses ---
		"def_barricade":
			return """<rect width="96" height="96" rx="10" fill="url(#bgWarm)"/>
<rect x="14" y="42" width="68" height="34" rx="4" fill="url(#gWood)" stroke="#170d06" stroke-width="3"/>
<rect x="12" y="54" width="72" height="8" fill="url(#gSteel)"/>
<polygon points="22,42 28,16 34,42" fill="url(#gSteel)" stroke="#10141f" stroke-width="2"/>
<polygon points="42,42 48,12 54,42" fill="url(#gSteel)" stroke="#10141f" stroke-width="2"/>
<polygon points="62,42 68,16 74,42" fill="url(#gSteel)" stroke="#10141f" stroke-width="2"/>"""
		"def_ballista":
			return """<rect width="96" height="96" rx="10" fill="url(#bgWarm)"/>
<path d="M16 40 Q48 16 80 40" fill="none" stroke="url(#gWood)" stroke-width="9" stroke-linecap="round"/>
<path d="M18 42 L48 64 L78 42" fill="none" stroke="#e8dcc0" stroke-width="3"/>
<rect x="42" y="20" width="12" height="60" rx="3" fill="url(#gWood)" stroke="#170e07" stroke-width="2.5"/>
<polygon points="48,8 58,28 38,28" fill="url(#gGold)" stroke="#241606" stroke-width="2"/>"""
		"def_flail":
			return """<rect width="96" height="96" rx="10" fill="url(#bgBlue)"/>
<circle cx="48" cy="48" r="18" fill="url(#gSteel)" stroke="#101624" stroke-width="3"/>
<path d="M48 12 L54 30 L42 30 Z M48 84 L54 66 L42 66 Z M12 48 L30 42 L30 54 Z M84 48 L66 42 L66 54 Z M22 22 L38 32 L32 38 Z M74 74 L58 64 L64 58 Z M74 22 L64 38 L58 32 Z M22 74 L32 58 L38 64 Z" fill="url(#gGold)"/>"""
		"def_cauldron":
			return """<rect width="96" height="96" rx="10" fill="url(#bgRed)"/>
<path d="M22 44 C20 72 32 82 48 82 C64 82 76 72 74 44 Z" fill="url(#gSteel)" stroke="#0d1018" stroke-width="3"/>
<ellipse cx="48" cy="44" rx="28" ry="8" fill="url(#gFire)" stroke="#291206" stroke-width="2.5"/>
<path d="M36 36 Q42 16 48 28 Q56 12 60 36" fill="url(#gFire)"/>"""
		"def_obelisk":
			return """<rect width="96" height="96" rx="10" fill="url(#bgBlue)"/>
<polygon points="48,14 64,80 32,80" fill="url(#gSteel)" stroke="#101828" stroke-width="3"/>
<polygon points="48,14 56,34 40,34" fill="url(#gMana)"/>
<circle cx="48" cy="48" r="7" fill="url(#gMana)"/>"""
		"def_brazier":
			return """<rect width="96" height="96" rx="10" fill="url(#bgRed)"/>
<path d="M24 54 L72 54 L64 78 L32 78 Z" fill="url(#gSteel)" stroke="#11141e" stroke-width="3"/>
<path d="M30 52 C26 30 40 22 48 10 C56 22 70 30 66 52 Z" fill="url(#gFire)"/>
<path d="M38 52 C38 38 44 34 48 24 C52 34 58 38 58 52 Z" fill="#fff3b5"/>"""
		"def_spire":
			return """<rect width="96" height="96" rx="10" fill="url(#bgArcane)"/>
<rect x="43" y="34" width="10" height="48" fill="url(#gGold)"/>
<ellipse cx="48" cy="48" rx="22" ry="6" fill="none" stroke="url(#gGold)" stroke-width="4"/>
<ellipse cx="48" cy="62" rx="26" ry="7" fill="none" stroke="url(#gGold)" stroke-width="4"/>
<circle cx="48" cy="24" r="14" fill="url(#gArcane)" stroke="#f0d4ff" stroke-width="3"/>"""
		"def_frost":
			return """<rect width="96" height="96" rx="10" fill="url(#bgBlue)"/>
<polygon points="48,10 62,78 34,78" fill="url(#gMana)" stroke="#0d2240" stroke-width="2.5"/>
<polygon points="24,34 42,78 20,78" fill="#82e6ff" stroke="#0d2240" stroke-width="2"/>
<polygon points="72,34 76,78 54,78" fill="#82e6ff" stroke="#0d2240" stroke-width="2"/>"""
		"def_spike_pit":
			return """<rect width="96" height="96" rx="10" fill="url(#bgWarm)"/>
<ellipse cx="48" cy="70" rx="34" ry="12" fill="#181c26" stroke="url(#gSteel)" stroke-width="4"/>
<polygon points="26,68 32,28 38,68" fill="url(#gSteel)"/>
<polygon points="42,70 48,20 54,70" fill="url(#gGold)"/>
<polygon points="58,68 64,28 70,68" fill="url(#gSteel)"/>"""
		"def_powder_mine":
			return """<rect width="96" height="96" rx="10" fill="url(#bgRed)"/>
<rect x="28" y="34" width="40" height="46" rx="10" fill="url(#gWood)" stroke="#1a0d06" stroke-width="3"/>
<rect x="26" y="44" width="44" height="6" fill="url(#gSteel)"/>
<rect x="26" y="64" width="44" height="6" fill="url(#gSteel)"/>
<path d="M48 34 Q54 20 64 18" fill="none" stroke="#e8d09e" stroke-width="4"/>
<circle cx="66" cy="18" r="9" fill="url(#gFire)"/>"""
		"def_gas_trap":
			return """<rect width="96" height="96" rx="10" fill="url(#bgGreen)"/>
<rect x="40" y="16" width="16" height="14" rx="2" fill="url(#gGold)"/>
<circle cx="48" cy="56" r="24" fill="url(#gPoison)" stroke="#0d2e14" stroke-width="3"/>
<circle cx="40" cy="48" r="6" fill="#d9ffba" opacity="0.7"/>"""
		"def_tar_snare":
			return """<rect width="96" height="96" rx="10" fill="url(#bgWarm)"/>
<ellipse cx="48" cy="58" rx="34" ry="20" fill="#1a1616" stroke="url(#gGold)" stroke-width="4"/>
<circle cx="36" cy="54" r="7" fill="#3a3332"/>
<circle cx="58" cy="60" r="9" fill="#3a3332"/>
<circle cx="48" cy="46" r="5" fill="#4f4645"/>"""
		"def_ensnare_ward":
			return """<rect width="96" height="96" rx="10" fill="url(#bgBlue)"/>
<circle cx="48" cy="48" r="32" fill="none" stroke="url(#gMana)" stroke-width="5" stroke-dasharray="14 6"/>
<circle cx="48" cy="48" r="18" fill="none" stroke="#b8f2ff" stroke-width="4"/>
<polygon points="48,28 58,48 48,68 38,48" fill="url(#gMana)"/>"""
		"def_voltaic_ward":
			return """<rect width="96" height="96" rx="10" fill="url(#bgArcane)"/>
<circle cx="48" cy="48" r="32" fill="none" stroke="url(#gArcane)" stroke-width="5"/>
<path d="M54 18 L34 50 L48 50 L42 78 L64 44 L50 44 Z" fill="#f0d4ff"/>"""
		"def_sunder_ward":
			return """<rect width="96" height="96" rx="10" fill="url(#bgRed)"/>
<circle cx="48" cy="48" r="32" fill="none" stroke="url(#gFire)" stroke-width="5"/>
<path d="M30 28 L46 24 L42 70 L30 58 Z M52 24 L66 28 L66 58 L50 70 Z" fill="url(#gFire)"/>"""
		"def_sanctuary_ward":
			return """<rect width="96" height="96" rx="10" fill="url(#bgGreen)"/>
<circle cx="48" cy="48" r="32" fill="none" stroke="url(#gPoison)" stroke-width="5"/>
<path d="M41 24 H55 V41 H72 V55 H55 V72 H41 V55 H24 V41 H41 Z" fill="url(#gPoison)"/>"""

		# --- Utility & Resource Icons ---
		"ui_dodge":
			return """<rect width="96" height="96" rx="10" fill="url(#bgBlue)"/>
<path d="M26 24 L56 24 L48 52 L72 64 L66 76 L26 68 Z" fill="url(#gGold)" stroke="#241606" stroke-width="3"/>
<path d="M12 36 L26 36 M8 50 L24 50" stroke="#88dcff" stroke-width="5" stroke-linecap="round"/>"""
		"ui_brace":
			return """<rect width="96" height="96" rx="10" fill="url(#bgWarm)"/>
<path d="M48 12 L78 24 L74 58 L48 84 L22 58 L18 24 Z" fill="url(#gSteel)" stroke="url(#gGold)" stroke-width="5"/>
<path d="M48 24 L48 72 M30 44 L66 44" stroke="url(#gGold)" stroke-width="6"/>"""
		"ui_crystal":
			return """<polygon points="48,6 76,48 48,90 20,48" fill="url(#gMana)" stroke="#fff4cc" stroke-width="4"/>
<polygon points="48,18 62,48 48,78 34,48" fill="#d8f8ff" opacity="0.6"/>"""
		"ui_mana":
			return """<polygon points="48,10 74,48 48,86 22,48" fill="url(#gMana)" stroke="#0d2240" stroke-width="4"/>
<polygon points="48,20 60,48 48,64 36,48" fill="#c9f4ff" opacity="0.7"/>"""
		"ui_du":
			return """<path d="M22 82 L26 34 L20 34 L20 18 L34 18 L34 26 L42 26 L42 18 L54 18 L54 26 L62 26 L62 18 L76 18 L76 34 L70 34 L74 82 Z" fill="url(#gGold)" stroke="#241606" stroke-width="4"/>
<rect x="42" y="54" width="12" height="28" rx="6" fill="#18233a"/>"""
		"ui_gold":
			return """<circle cx="48" cy="48" r="36" fill="url(#gGold)" stroke="#3d270a" stroke-width="5"/>
<circle cx="48" cy="48" r="24" fill="none" stroke="#fff2bd" stroke-width="3"/>
<polygon points="48,28 54,44 70,48 54,52 48,68 42,52 26,48 42,44" fill="#fff2bd"/>"""
		"ui_skull":
			return """<path d="M48 14 C28 14 18 28 18 46 C18 58 24 66 32 70 L32 82 L64 82 L64 70 C72 66 78 58 78 46 C78 28 68 14 48 14 Z" fill="url(#gCrimson)" stroke="#26080c" stroke-width="4"/>
<circle cx="36" cy="48" r="8" fill="#14080c"/><circle cx="60" cy="48" r="8" fill="#14080c"/>
<path d="M44 62 L48 54 L52 62 Z" fill="#14080c"/>"""
		"ui_gear":
			return """<path d="M48 12 L78 26 L74 60 L48 84 L22 60 L18 26 Z" fill="url(#bgBlue)" stroke="url(#gGold)" stroke-width="5"/>
<polygon points="48,26 56,42 72,48 56,54 48,70 40,54 24,48 40,42" fill="url(#gGold)"/>"""
		_:
			return """<rect width="96" height="96" rx="10" fill="url(#bgBlue)"/>
<polygon points="48,14 60,40 86,48 60,56 48,82 36,56 10,48 36,40" fill="url(#gGold)"/>"""


# --- Sculpted Medieval Drawing Helpers (called from dd_hud.gd) ---

static func draw_bevel_panel(c: CanvasItem, r: Rect2, edge: Color = PAL.gold, fill: Color = PAL.panel_bg, corner_rivets: bool = true) -> void:
	# Drop shadow
	c.draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0.01, 0.02, 0.05, 0.58))
	# Deep slate body + subtle top sheen gradient (two-band metallic depth)
	c.draw_rect(r, fill)
	c.draw_rect(Rect2(r.position, Vector2(r.size.x, minf(26.0, r.size.y * 0.42))), Color(0.18, 0.28, 0.48, 0.16))
	# Recessed dark inner trim + bright metallic outer bevel
	c.draw_rect(r.grow(-2.5), Color(edge.r, edge.g, edge.b, 0.30), false, 1.0)
	c.draw_rect(r, edge, false, 1.8)
	# Top highlight line for forged-metal sheen
	c.draw_line(r.position + Vector2(2, 1), Vector2(r.end.x - 2, r.position.y + 1), Color(1.0, 0.96, 0.84, 0.35), 1.0)
	if corner_rivets:
		for pt in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
			draw_diamond(c, pt, 3.6, edge, Color("090f1d"))


static func draw_diamond(c: CanvasItem, p: Vector2, r: float, fill: Color, edge: Color, lw: float = 1.4) -> void:
	var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0), p + Vector2(0, -r)])
	c.draw_colored_polygon(pts, fill)
	c.draw_polyline(pts, edge, lw, true)


static func draw_shield(c: CanvasItem, center: Vector2, hw: float, hh: float, fill: Color, edge: Color, lw: float = 2.0) -> void:
	var pts := PackedVector2Array([
		center + Vector2(-hw, -hh * 0.82),
		center + Vector2(0, -hh),
		center + Vector2(hw, -hh * 0.82),
		center + Vector2(hw * 0.88, hh * 0.25),
		center + Vector2(0, hh),
		center + Vector2(-hw * 0.88, hh * 0.25),
		center + Vector2(-hw, -hh * 0.82),
	])
	c.draw_colored_polygon(pts, fill)
	c.draw_polyline(pts, edge, lw, true)


static func draw_ornate_bar(c: CanvasItem, r: Rect2, frac: float, col: Color, hi: Color, ticks: int = 0) -> void:
	c.draw_rect(r.grow(1.5), Color("050912"))
	c.draw_rect(r, Color("0d1526"))
	var w := maxf(0.0, (r.size.x - 2.0) * clampf(frac, 0.0, 1.0))
	if w > 1.0:
		var fr := Rect2(r.position + Vector2(1, 1), Vector2(w, r.size.y - 2.0))
		c.draw_rect(fr, col)
		c.draw_rect(Rect2(fr.position, Vector2(fr.size.x, minf(3.0, fr.size.y * 0.24))), Color(hi.r, hi.g, hi.b, 0.50))
		c.draw_line(Vector2(fr.end.x, fr.position.y), Vector2(fr.end.x, fr.end.y), Color(1, 1, 1, 0.65), 1.5)
	if ticks > 1:
		for i in range(1, ticks):
			var tx := r.position.x + r.size.x * float(i) / float(ticks)
			c.draw_line(Vector2(tx, r.position.y + 1), Vector2(tx, r.end.y - 1), Color(0.03, 0.05, 0.10, 0.72), 1.6)
	c.draw_rect(r, PAL.gold_dim, false, 1.3)


static func draw_clock_sweep(c: CanvasItem, r: Rect2, frac: float) -> void:
	# Classic WoW radial clockwise cooldown shadow wedge inside a square icon socket.
	var f := clampf(frac, 0.0, 1.0)
	if f <= 0.005:
		return
	var ctr := r.get_center()
	var rad := maxf(r.size.x, r.size.y) * 0.74
	var steps := maxi(6, int(ceil(f * 28.0)))
	var pts := PackedVector2Array([ctr])
	var start_a := -PI * 0.5
	var end_a := start_a + TAU * f
	for i in range(steps + 1):
		var a := lerpf(start_a, end_a, float(i) / float(steps))
		var raw := ctr + Vector2(cos(a), sin(a)) * rad
		pts.append(Vector2(clampf(raw.x, r.position.x, r.end.x), clampf(raw.y, r.position.y, r.end.y)))
	c.draw_colored_polygon(pts, Color(0.02, 0.04, 0.09, 0.74))
	# Crisp glowing sweep hand
	var tip := ctr + Vector2(cos(end_a), sin(end_a)) * (minf(r.size.x, r.size.y) * 0.48)
	c.draw_line(ctr, tip, Color(1.0, 0.88, 0.55, 0.65), 1.4, true)
