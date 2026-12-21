extends "res://heraldry.gd"

const MUTED = Color("c9d2e2")
const MUTED_GOLD = Color("b69660")
const DIM_EDGE = Color("62533f")
const DIM_ICON = Color("65748f")
const INNER_NAVY = Color("10213e")
const CARD_BG = Color("0a1833e3")
const ROW_BG = Color("0e1e38d6")
const ROW_ACTIVE = Color("2a2112f0")
const ROW_HOVER = Color("172b4ee8")
const READY_FILL = Color("2c2313")
const RUNE_TIPS = [
	"Raw stone and dust",
	"Link two faults to shock enemies",
	"Burning ground restores Momentum",
	"Launch foes and strike them in midair"
]
const ABILITIES = [
	["q", "Q", "Upheaval", "Gather enemies inward"],
	["e", "E", "Vault Slam", "Leap and plant a fault"],
	["r", "R", "Shatter Roar", "Brittle · +25% damage and stagger"],
	["f", "F", "Cataclysm", "6 faults · Kills and perfect timing charge F"]
]

var g
var body = SystemFont.new()


func _ready():
	super()
	body.font_names = ["Segoe UI", "Arial"]
	body.font_weight = 600

func text(s, x, y, w, n = 18, color = PAPER):
	if color!=NIGHT: draw_string_outline(body, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_CENTER, w, n, 4, NIGHT)
	draw_string(body, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_CENTER, w, n, color)

func text_left(s, x, y, w, n = 16, color = PAPER):
	draw_string_outline(body, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, w, n, 4, NIGHT)
	draw_string(body, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, w, n, color)

func _diamond_progress(p: Vector2, r: float, frac: float, color: Color, width: float = 2.6):
	var t = clampf(frac, 0.0, 1.0)
	if t <= 0.001:
		return
	var verts = [
		p + Vector2.UP * r,
		p + Vector2.RIGHT * r,
		p + Vector2.DOWN * r,
		p + Vector2.LEFT * r,
		p + Vector2.UP * r
	]
	var rem = t * 4.0
	var pts = PackedVector2Array([verts[0]])
	for i in 4:
		if rem <= 0.0:
			break
		var seg = minf(1.0, rem)
		pts.append(verts[i].lerp(verts[i + 1], seg))
		rem -= seg
	if pts.size() >= 2:
		draw_polyline(pts, color, width, true)

func _glyph(id: String, p: Vector2, r: float, tint: Color, bright: bool = false):
	var lw = maxf(1.7, r * 0.145)
	match id:
		"q":
			var core = PackedVector2Array([
				p + Vector2(0, -r * 0.23),
				p + Vector2(r * 0.23, 0),
				p + Vector2(0, r * 0.23),
				p + Vector2(-r * 0.23, 0)
			])
			draw_colored_polygon(core, tint)
			for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
				var dn = d.normalized()
				var perp = Vector2(-dn.y, dn.x)
				var outer = p + dn * r * 0.92
				var inner = p + dn * r * 0.36
				draw_line(outer, inner, tint, lw, true)
				draw_polyline(PackedVector2Array([
					inner + dn * r * 0.24 + perp * r * 0.21,
					inner,
					inner + dn * r * 0.24 - perp * r * 0.21
				]), tint, lw * 0.95, true)
		"e":
			var arc = PackedVector2Array([
				p + Vector2(-r * 0.80, r * 0.20),
				p + Vector2(-r * 0.56, -r * 0.44),
				p + Vector2(-r * 0.10, -r * 0.78),
				p + Vector2(r * 0.34, -r * 0.48),
				p + Vector2(r * 0.50, r * 0.02)
			])
			draw_polyline(arc, tint, lw * 1.12, true)
			var land = p + Vector2(r * 0.50, r * 0.14)
			draw_colored_polygon(PackedVector2Array([
				land + Vector2(0, r * 0.22),
				land + Vector2(-r * 0.24, -r * 0.18),
				land + Vector2(r * 0.24, -r * 0.18)
			]), tint)
			var fault = PackedVector2Array([
				p + Vector2(-r * 0.86, r * 0.58),
				p + Vector2(-r * 0.34, r * 0.44),
				p + Vector2(-r * 0.02, r * 0.72),
				p + Vector2(r * 0.36, r * 0.44),
				p + Vector2(r * 0.62, r * 0.68),
				p + Vector2(r * 0.88, r * 0.52)
			])
			draw_polyline(fault, tint, lw * 1.05, true)
			draw_line(p + Vector2(r * 0.50, r * 0.30), p + Vector2(r * 0.82, r * 0.10), tint, lw * 0.78, true)
			draw_line(p + Vector2(r * 0.34, r * 0.30), p + Vector2(r * 0.06, r * 0.08), tint, lw * 0.78, true)
		"r":
			var horn = PackedVector2Array([
				p + Vector2(-r * 0.82, -r * 0.18),
				p + Vector2(-r * 0.48, -r * 0.22),
				p + Vector2(-r * 0.10, -r * 0.54),
				p + Vector2(-r * 0.10, r * 0.54),
				p + Vector2(-r * 0.48, r * 0.22),
				p + Vector2(-r * 0.82, r * 0.18)
			])
			draw_colored_polygon(horn, tint)
			draw_line(p + Vector2(-r * 0.36, -r * 0.38), p + Vector2(-r * 0.50, 0.0), NIGHT, lw * 0.75, true)
			draw_line(p + Vector2(-r * 0.50, 0.0), p + Vector2(-r * 0.30, r * 0.38), NIGHT, lw * 0.75, true)
			var o = p + Vector2(-r * 0.22, 0.0)
			for i in 3:
				draw_arc(o, r * (0.40 + i * 0.30), -0.72, 0.72, 14, tint, lw * (1.05 - i * 0.12), true)
		"f":
			draw_arc(p, r * 0.44, 0.0, TAU, 24, Color(tint.r, tint.g, tint.b, 0.45), maxf(1.1, lw * 0.62), true)
			for i in 6:
				var a = -PI / 2.0 + i * TAU / 6.0
				var d = Vector2(cos(a), sin(a))
				var perp = Vector2(-d.y, d.x)
				var jag = 1.0 if i % 2 == 0 else -1.0
				var mid = p + d * r * 0.52 + perp * r * 0.12 * jag
				draw_polyline(PackedVector2Array([p + d * r * 0.18, mid, p + d * r * 0.95]), tint, lw * 1.05, true)
				draw_line(mid, p + d * r * 0.74 - perp * r * 0.10 * jag, Color(tint.r, tint.g, tint.b, 0.78), maxf(1.0, lw * 0.52), true)
			var core = PackedVector2Array([
				p + Vector2(0, -r * 0.26),
				p + Vector2(r * 0.26, 0),
				p + Vector2(0, r * 0.26),
				p + Vector2(-r * 0.26, 0)
			])
			draw_colored_polygon(core, Color.WHITE if bright else tint)

func _key_badge(label: String, p: Vector2, r: float, active: bool):
	diamond(p, r, GOLD if active else NIGHT, PAPER if active else GOLD)
	text(label, p.x - r, p.y + 5, r * 2, 13, NIGHT if active else GOLD)

func _draw_ability(id: String, key_label: String, title: String, p: Vector2, r: float, cd: float, max_cd: float):
	var ready = cd <= 0.0
	diamond(p, r, NIGHT, GOLD if ready else DIM_EDGE)
	diamond(p, r - 5, INNER_NAVY, Color("8d754f") if ready else Color("34435c"))
	_glyph(id, p + Vector2(0, 2), r * 0.54, GOLD if ready else Color(DIM_ICON.r, DIM_ICON.g, DIM_ICON.b, 0.42))
	if not ready:
		var frac = clampf(cd / maxf(0.1, max_cd), 0.0, 1.0)
		_diamond_progress(p, r - 2, frac, GOLD, 2.5)
		text("%.1f" % cd, p.x - 32, p.y + 7, 64, 19, PAPER)
	_key_badge(key_label, p + Vector2(0, -r), 11, ready)
	text(title, p.x - 52, 785, 104, 14, PAPER if ready else MUTED)

func _draw_ult(p: Vector2, r: float, ult: float):
	var ready = ult >= 100.0
	var pulse = 0.5 + 0.5 * sin(g.elapsed * 6.0)
	if ready:
		diamond(p, r + 5 + pulse * 3.0, Color(GOLD.r, GOLD.g, GOLD.b, 0.14 + pulse * 0.14), Color(GOLD.r, GOLD.g, GOLD.b, 0.45 + pulse * 0.35))
	diamond(p, r, NIGHT, Color.WHITE if (ready and pulse > 0.65) else (GOLD if ready else DIM_EDGE))
	diamond(p, r - 5, READY_FILL if ready else INNER_NAVY, GOLD if ready else Color("34435c"))
	if not ready:
		_diamond_progress(p, r - 2, ult / 100.0, GOLD, 3.0)
		_glyph("f", p + Vector2(0, 2), r * 0.56, Color(DIM_ICON.r, DIM_ICON.g, DIM_ICON.b, 0.42), false)
		text("%d%%" % int(floor(ult)), p.x - 36, p.y + 7, 72, 18, PAPER)
	else:
		_glyph("f", p + Vector2(0, 2), r * 0.59, GOLD, true)
		text("READY", p.x - 42, p.y - r - 18, 84, 12, GOLD)
	_key_badge("F", p + Vector2(0, -r), 12, ready)
	text("Cataclysm", p.x - 54, 785, 108, 14, GOLD if ready else MUTED)

func _draw_utility(icon_name: String, key_label: String, title: String, p: Vector2, r: float, cd: float, max_cd: float, active_glow: bool = false, free_time: float = 0.0):
	var ready = cd <= 0.0 or free_time > 0.0
	diamond(p, r, NIGHT, GOLD if (active_glow or ready) else DIM_EDGE)
	diamond(p, r - 4, READY_FILL if active_glow else INNER_NAVY, Color("8d754f") if ready else Color("34435c"))
	icon(icon_name, p, r * 0.96, GOLD if ready else Color(DIM_ICON.r, DIM_ICON.g, DIM_ICON.b, 0.4))
	if cd > 0.0 and free_time <= 0.0:
		_diamond_progress(p, r - 2, clampf(cd / maxf(0.1, max_cd), 0.0, 1.0), GOLD, 2.2)
		text("%.1f" % cd, p.x - 28, p.y + 6, 56, 16, PAPER)
	elif active_glow and free_time > 0.0:
		_diamond_progress(p, r - 2, clampf(free_time / 3.0, 0.0, 1.0), Color.WHITE, 2.2)
	text("FREE %.1f" % free_time if free_time > 0.0 else title, p.x - 44, 694, 88, 12, GOLD if free_time > 0.0 else MUTED)
	text(key_label, p.x - 32, 777, 64, 13, PAPER if ready else MUTED)

func _pause_buttons() -> Array:
	var btns = []
	if not g.over:
		for i in 4:
			btns.append({"rect": Rect2(746, 208 + i * 60, 602, 52), "key": KEY_1 + i, "kind": "rune", "index": i})
		btns.append({"rect": Rect2(746, 466, 602, 62), "key": KEY_G, "kind": "gloves"})
		btns.append({"rect": Rect2(746, 538, 602, 62), "key": KEY_T, "kind": "boots"})
		btns.append({"rect": Rect2(336, 636, 474, 44), "key": KEY_H, "kind": "wave"})
		btns.append({"rect": Rect2(834, 636, 270, 44), "key": KEY_P, "kind": "action", "label": "P   Anti-aliasing   " + ("Off" if g.performance_mode else "On"), "primary": false})
		btns.append({"rect": Rect2(336, 700, 240, 50), "key": KEY_TAB, "kind": "action", "label": "Tab / Esc   Resume", "primary": true})
		btns.append({"rect": Rect2(600, 700, 240, 50), "key": KEY_R, "kind": "action", "label": "R   Restart", "primary": false})
		btns.append({"rect": Rect2(864, 700, 240, 50), "key": KEY_M, "kind": "action", "label": "M   Main menu", "primary": false})
	else:
		btns.append({"rect": Rect2(420, 636, 600, 44), "key": KEY_H, "kind": "wave"})
		btns.append({"rect": Rect2(462, 700, 240, 50), "key": KEY_R, "kind": "action", "label": "R   Retry", "primary": true})
		btns.append({"rect": Rect2(738, 700, 240, 50), "key": KEY_ESCAPE, "kind": "action", "label": "Esc   Main menu", "primary": false})
	return btns

# Returns the matching KEY_* constant for a paused left click at p, or 0.
func click_at(p: Vector2) -> int:
	if not g.paused:
		return 0
	for b in _pause_buttons():
		if b.rect.has_point(p):
			return b.key
	return 0

func _draw_pill(rect: Rect2, label: String, on: bool):
	draw_rect(rect, GOLD if on else NIGHT)
	draw_rect(rect, GOLD if on else DIM_EDGE, false, 1.4)
	text(label, rect.position.x, rect.position.y + rect.size.y * 0.72, rect.size.x, 13, NIGHT if on else MUTED)

func _draw_card_frame(rect: Rect2):
	draw_rect(rect, CARD_BG)
	draw_line(rect.position, rect.position + Vector2(rect.size.x, 0), GOLD, 1.4)
	draw_line(rect.position + Vector2(0, rect.size.y), rect.end, GOLD, 1.4)

func _draw_pause(fcount: int, max_f: int):
	var mouse = get_local_mouse_position()
	draw_rect(Rect2(0, 0, 1440, 810), Color("061024f0"))
	caption("Trial ended" if g.over else "Earthshatter", Vector2(220, 74), 1000, 42, GOLD)
	for side in [-1, 1]:
		draw_line(Vector2(720 + side * 14, 90), Vector2(720 + side * 340, 90), GOLD, 1.2, true)
		diamond(Vector2(720 + side * 348, 90), 4, GOLD)
	diamond(Vector2(720, 90), 6, GOLD)
	text("Wave %d   ·   %d slain   ·   %d / %d faults" % [g.wave + int(g.next_wave > 0), g.kills, fcount, max_f], 320, 118, 800, 19, PAPER)
	var btns = _pause_buttons()
	if not g.over:
		var ctrl = Rect2(72, 140, 622, 476)
		_draw_card_frame(ctrl)
		caption("CONTROLS", Vector2(ctrl.position.x, 174), ctrl.size.x, 19, GOLD)
		draw_line(Vector2(102, 186), Vector2(664, 186), Color(GOLD.r, GOLD.g, GOLD.b, 0.38), 1.0)
		var basics = [
			["WASD", "Move   ·   Mouse   Aim   ·   Wheel   Zoom"],
			["Hold LMB", "3-hit combo   (hit 3 plants a fault)"],
			["Hold RMB", "Release to plant a fault or chain at full charge"],
			["Space", "Slide / dodge   (2 charges · 1.8s)"],
			["Shift / M4 / M5", "Brace   (early parry · 5.0s cd)"]
		]
		for i in basics.size():
			var y = 216 + i * 31
			text_left(basics[i][0], 102, y, 148, 15, GOLD)
			text_left(basics[i][1], 256, y, 408, 15, PAPER)
		draw_line(Vector2(102, 372), Vector2(664, 372), Color(GOLD.r, GOLD.g, GOLD.b, 0.30), 1.0)
		text("ABILITIES", 102, 396, 562, 13, MUTED_GOLD)
		for i in ABILITIES.size():
			var ab = ABILITIES[i]
			var cy = 428 + i * 44
			diamond(Vector2(124, cy), 15, INNER_NAVY, GOLD)
			_glyph(ab[0], Vector2(124, cy), 9.2, GOLD, ab[0] == "f")
			text_left("%s   %s" % [ab[1], ab[2]], 152, cy + 5, 180, 16, GOLD)
			text_left(ab[3], 338, cy + 5, 330, 15, PAPER)
		text("In combat R casts Shatter Roar   ·   R restarts only while paused", 92, 603, 582, 13, MUTED_GOLD)

		var load_rect = Rect2(726, 140, 642, 476)
		_draw_card_frame(load_rect)
		caption("LOADOUT", Vector2(load_rect.position.x, 174), load_rect.size.x, 19, GOLD)
		text("Click any option or press its key", 726, 195, 642, 13, MUTED_GOLD)
		for b in btns:
			var hovered = b.rect.has_point(mouse)
			if b.kind == "rune":
				var i = b.index
				var active = g.rune == i
				draw_rect(b.rect, ROW_ACTIVE if active else (ROW_HOVER if hovered else ROW_BG))
				draw_rect(b.rect, GOLD if (active or hovered) else Color("344663"), false, 1.8 if active else 1.2)
				var bp = Vector2(b.rect.position.x + 28, b.rect.get_center().y)
				diamond(bp, 14, GOLD if active else NIGHT, GOLD if (active or hovered) else DIM_EDGE)
				text(str(i + 1), bp.x - 14, bp.y + 6, 28, 15, NIGHT if active else GOLD)
				text_left(g.RUNES[i], b.rect.position.x + 56, b.rect.position.y + 23, 440, 17, GOLD if active else PAPER)
				text_left(RUNE_TIPS[i], b.rect.position.x + 56, b.rect.position.y + 42, 440, 13, PAPER if active else MUTED)
				if active:
					_draw_pill(Rect2(b.rect.end.x - 84, b.rect.position.y + 15, 68, 22), "ACTIVE", true)
			elif b.kind == "gloves" or b.kind == "boots":
				var is_gloves = b.kind == "gloves"
				var active = g.gloves if is_gloves else g.boots
				var key_s = "G" if is_gloves else "T"
				var name_s = "Arc gloves" if is_gloves else "Siegebreaker greaves"
				var desc_s = "Explode shocked foes with Sunder or a fault" if is_gloves else "Free slides for 3s on elite break or kill"
				draw_rect(b.rect, ROW_ACTIVE if active else (ROW_HOVER if hovered else ROW_BG))
				draw_rect(b.rect, GOLD if (active or hovered) else Color("344663"), false, 1.8 if active else 1.2)
				var gp = Vector2(b.rect.position.x + 28, b.rect.get_center().y)
				diamond(gp, 15, GOLD if active else NIGHT, GOLD if (active or hovered) else DIM_EDGE)
				text(key_s, gp.x - 14, gp.y + 6, 28, 15, NIGHT if active else GOLD)
				text_left(name_s, b.rect.position.x + 56, b.rect.position.y + 27, 440, 17, GOLD if active else PAPER)
				text_left(desc_s, b.rect.position.x + 56, b.rect.position.y + 47, 440, 14, PAPER if active else MUTED)
				_draw_pill(Rect2(b.rect.end.x - 76, b.rect.position.y + 19, 60, 24), "ON" if active else "OFF", active)
	else:
		var summary = Rect2(340, 230, 760, 250)
		_draw_card_frame(summary)
		diamond(Vector2(720, 278), 20, INNER_NAVY, GOLD)
		_glyph("f", Vector2(720, 278), 13.0, GOLD, true)
		text("Wave %d reached   ·   %d slain" % [g.wave, g.kills], 360, 344, 720, 24, GOLD)
		var gear = []
		if g.gloves:
			gear.append("Arc gloves")
		if g.boots:
			gear.append("Siegebreaker greaves")
		text(g.RUNES[g.rune] + ("   ·   " + "   ·   ".join(gear) if gear.size() > 0 else ""), 360, 392, 720, 18, PAPER)
		text("Press R or click Retry to begin again", 360, 440, 720, 16, MUTED)

	for b in btns:
		if b.kind == "wave":
			var hovered = b.rect.has_point(mouse)
			draw_rect(b.rect, ROW_HOVER if hovered else ROW_BG)
			draw_rect(b.rect, GOLD if hovered else Color("8d754f"), false, 1.5 if hovered else 1.2)
			var wp = Vector2(b.rect.position.x + 28, b.rect.get_center().y)
			diamond(wp, 13, NIGHT, GOLD)
			text("H", wp.x - 13, wp.y + 5, 26, 13, GOLD)
			var label = "Switch to wave 8   ·   254 enemies" if g.start_wave == 1 else "Return to wave 1   ·   77 enemies"
			text(label, b.rect.position.x + 48, b.rect.position.y + 29, b.rect.size.x - 64, 17, GOLD)
		elif b.kind == "action":
			var hovered = b.rect.has_point(mouse)
			var fill = ROW_ACTIVE if (b.primary or hovered) else ROW_BG
			draw_rect(b.rect, fill)
			draw_rect(b.rect, GOLD if (b.primary or hovered) else Color("8d754f"), false, 1.8 if (b.primary or hovered) else 1.3)
			text(b.label, b.rect.position.x, b.rect.position.y + 32, b.rect.size.x, 18, GOLD if (b.primary or hovered) else PAPER)

func _draw():
	var h = g.hammer
	var sk = g.skills
	var fcount = g.faults.size()
	var max_f = 4

	if g.paused:
		_draw_pause(fcount, max_f)
		return

	# Top banner
	draw_rect(Rect2(536, 15, 368, 59), Color("081329ed"))
	for y in [15, 74]:
		draw_line(Vector2(536, y), Vector2(904, y), GOLD)
	diamond(Vector2(536, 44.5), 5, GOLD)
	diamond(Vector2(904, 44.5), 5, GOLD)
	caption("EARTHSHATTER", Vector2(536, 42), 368, 22, GOLD)
	text("Wave %02d    ·    %d alive    ·    %d slain" % [g.wave + int(g.next_wave > 0), g.horde.mobs.size(), g.kills], 536, 65, 368, 16)
	if g.notice > 0:
		text(g.message, 260, 116, 920, 21)
	elif g.next_wave > 0:
		text("%s   ·   Next wave in %d" % [g.APPROACHES[g.wave % 4], ceil(g.next_wave)], 420, 116, 600)

	# Bottom-left: HP, Momentum, Dodge pips, Space (Dodge) and Shift (Brace) timers
	diamond(Vector2(61, 738), 37, NIGHT, GOLD)
	diamond(Vector2(61, 738), 31, INNER_NAVY, Color("8d754f"))
	icon("heart", Vector2(61, 738), 29, Color("ff5669"))
	gauge(Vector2(93, 725), 215, clampf(g.hp / 180.0, 0.0, 1.0))
	text("%d / 180" % g.hp, 95, 714, 88)
	draw_rect(Rect2(91, 748, 222, 14), NIGHT)
	draw_rect(Rect2(94, 751, clampf(h.momentum, 0.0, 100.0) * 2.15, 8), Color.WHITE if h.momentum >= 100.0 else GOLD)
	for i in 3:
		draw_line(Vector2(148 + i * 54, 748), Vector2(148 + i * 54, 763), NIGHT, 3)
	text("Momentum   %d%%" % h.momentum, 78, 787, 168, 16, GOLD)
	for i in 2:
		diamond(Vector2(266 + 30 * i, 781), 10, GOLD if (h.dodges > i or h.free > 0) else NIGHT, GOLD)
	var dodge_cd = maxf(0.0, 1.8 - h.recharge) if (h.dodges == 0 and h.free <= 0) else 0.0
	_draw_utility("boot", "Space", "Dodge", Vector2(358, 731), 27, dodge_cd, 1.8, h.free > 0, maxf(0.0, h.free))
	if h.dodges == 1 and h.free <= 0:
		_diamond_progress(Vector2(358, 731), 25, clampf(h.recharge / 1.8, 0.0, 1.0), Color(GOLD.r, GOLD.g, GOLD.b, 0.65), 1.8)
	_draw_utility("lily", "Shift", "Brace", Vector2(428, 731), 27, maxf(0.0, h.brace_cd), 5.0)

	# Bottom-center: Rune, Faults (with pips), Gear & Loadout hint
	text(g.RUNES[g.rune] + "    ·    %d / %d faults" % [fcount, max_f], 484, 744, 472, 19, GOLD)
	var pip_span = (max_f - 1) * 16.0
	for i in max_f:
		diamond(Vector2(720 - pip_span * 0.5 + i * 16.0, 759), 4.5, GOLD if i < fcount else NIGHT, GOLD if i < fcount else DIM_EDGE)
	text(("Arc gloves   ·   " if g.gloves else "") + ("Greaves   ·   " if g.boots else "") + "Tab   Loadout", 484, 785, 472, 16)

	# Bottom-right: Q / E / R / F abilities with custom glyphs, cooldowns, ult readiness & titles
	_draw_ability("q", "Q", "Upheaval", Vector2(1042, 728), 36, maxf(0.0, h.q_cd), 4.0)
	_draw_ability("e", "E", "Vault Slam", Vector2(1148, 728), 36, sk.vault_cd, sk.VAULT_CD)
	_draw_ability("r", "R", "Shatter Roar", Vector2(1254, 728), 36, sk.roar_cd, sk.ROAR_CD)
	_draw_ult(Vector2(1364, 723), 41, sk.ult)

	# World-space charge & combo indicator
	if h.charge > 0 or h.action in h.COMBO:
		var p = g.cam.unproject_position(g.hero.position) + Vector2(-56, 43)
		if h.charge > 0:
			draw_rect(Rect2(p, Vector2(112, 10)), NIGHT)
			draw_rect(Rect2(p + Vector2(2, 2), Vector2(108 * h.charge / 0.85, 6)), Color.WHITE if h.bonus > 0 else GOLD)
			for t in [0.25, 0.55]:
				draw_line(p + Vector2(t / 0.85 * 108, 0), p + Vector2(t / 0.85 * 108, 10), NIGHT, 2)
		else:
			for i in 3:
				diamond(p + Vector2(38 + 18 * i, 0), 6, GOLD if i <= h.COMBO.find(h.action) else NIGHT)

