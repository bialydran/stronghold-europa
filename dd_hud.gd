extends Node2D

# Top-tier medieval fantasy ARPG / WoW / Dungeon Defenders HUD (1440x810).
# Uses baked 2x shaded SVG iconography, beveled forged-iron & gold frames,
# compact WoW unit frames, Warband medallions, radial clock cooldown sweeps,
# live mouse-hover tooltips, heraldic gate shields, and Diablo-style loot cards.

const Data = preload("res://dd_data.gd")
const Map = preload("res://dd_map.gd")
const Art = preload("res://dd_ui_art.gd")
const FONT_SERIF = preload("res://assets/Cinzel.ttf")

const PAL = Art.PAL

var m # dd_match.gd instance
var body_font := SystemFont.new()
var serif_bold := FontVariation.new()
var _hitboxes: Array[Dictionary] = []
var _hover_tip: Dictionary = {}


func _ready() -> void:
	body_font.font_names = ["Segoe UI", "Arial"]
	body_font.font_weight = 600
	serif_bold.base_font = FONT_SERIF
	serif_bold.variation_embolden = 0.6


func handle_click(pos: Vector2) -> bool:
	for h in _hitboxes:
		if (h.rect as Rect2).has_point(pos):
			var fn: Callable = h.fn
			fn.call()
			return true
	return false


func _btn(rect: Rect2, fn: Callable) -> void:
	_hitboxes.append({"rect": rect, "fn": fn})


func _draw() -> void:
	_hitboxes.clear()
	_hover_tip = {}
	if m == null:
		return

	var mouse := get_local_mouse_position()
	_draw_world_overlays()
	_draw_top_crest_banner(mouse)
	_draw_wow_unit_frame(mouse)
	_draw_boss_bar()
	_draw_target_frame()
	_draw_inspector_card(mouse)
	_draw_loot_card(mouse)
	_draw_action_dock(mouse)
	_draw_toast()

	if not _hover_tip.is_empty() and not m.paused and not m.over and not m.show_gear:
		_draw_hover_tooltip(_hover_tip)

	if m.show_gear:
		_draw_gear_modal(mouse)
	if m.paused or m.over:
		_draw_pause_or_over_modal(mouse)


# --- World-Space Heraldic Gate Shields & Structure Bars ---

func _draw_world_overlays() -> void:
	if m.cam == null:
		return
	if m.phase == "build":
		for gate_id in Map.GATES:
			var entries: Array = m.next_plan.get(gate_id, [])
			if entries.is_empty():
				continue
			var g: Dictionary = Map.GATES[gate_id]
			var wp: Vector3 = g.pos + Vector3(0, 5.4, 0)
			if m.cam.is_position_behind(wp):
				continue
			var sp: Vector2 = m.cam.unproject_position(wp)
			if sp.x < -60 or sp.x > 1500 or sp.y < -80 or sp.y > 640:
				continue
			var total := 0
			var tags: Array[String] = []
			for e in entries:
				total += int(e.count)
				tags.append("%dx %s" % [int(e.count), String(e.kind).capitalize()])
			var cx := clampf(sp.x, 385.0, 1055.0)
			var cy := clampf(sp.y, 152.0, 585.0)

			# Compact heraldic crimson war shield + clean foe pill
			var pill := Rect2(cx - 72, cy + 12, 144, 22)
			draw_rect(pill, Color("070c18e6"))
			draw_rect(pill, Color(g.color.r, g.color.g, g.color.b, 0.72), false, 1.2)
			_text_center(", ".join(tags), Vector2(pill.position.x, pill.position.y + 15), pill.size.x, 10, PAL.ivory)

			var shield_c := Vector2(cx, cy - 4)
			Art.draw_shield(self, shield_c, 22, 22, Color("1c0c14f2"), g.color, 2.0)
			draw_texture_rect(Art.tex("ui_skull"), Rect2(shield_c - Vector2(12, 14), Vector2(24, 24)), false)
			_text_center(str(total), Vector2(cx - 18, cy + 12), 36, 12, PAL.gold_bright)

	# Sleek floating HP bars on damaged defenses
	for d in m.defenses.placed:
		var ratio := clampf(float(d.hp) / maxf(1.0, float(d.max_hp)), 0.0, 1.0)
		if ratio >= 0.99 and d != m.selected_defense:
			continue
		var wp: Vector3 = d.pos + Vector3(0, 2.4, 0)
		if m.cam.is_position_behind(wp):
			continue
		var sp: Vector2 = m.cam.unproject_position(wp)
		Art.draw_ornate_bar(self, Rect2(sp.x - 32, sp.y - 6, 64, 8), ratio, PAL.emerald if ratio > 0.4 else PAL.ruby, PAL.emerald_hi if ratio > 0.4 else PAL.ruby_hi)


# --- Top-Center Heraldic Fortress Banner ---

func _draw_top_crest_banner(mouse: Vector2) -> void:
	# Pointed hexagonal dark-navy banner ribbon with central Reliquary Shield Crest
	var poly := PackedVector2Array([
		Vector2(418, 38), Vector2(448, 12), Vector2(992, 12), Vector2(1022, 38),
		Vector2(992, 66), Vector2(448, 66), Vector2(418, 38),
	])
	draw_colored_polygon(poly, Color("070e1df0"))
	draw_polyline(poly, PAL.gold, 1.8, true)
	draw_line(Vector2(452, 15), Vector2(988, 15), Color(1.0, 0.94, 0.78, 0.30), 1.0)
	Art.draw_diamond(self, Vector2(422, 38), 5.0, PAL.gold, Color("070e1d"))
	Art.draw_diamond(self, Vector2(1018, 38), 5.0, PAL.gold, Color("070e1d"))

	# Left wing: Wave title + Phase badge
	_text_serif("WAVE  %02d" % m.wave, Vector2(454, 41), 150, 20, PAL.gold_bright)
	var is_build: bool = (m.phase == "build")
	var phase_s := "BUILD PHASE" if is_build else ("%d FOES LEFT" % m.enemies.remaining_count())
	var phase_c := PAL.emerald_hi if is_build else PAL.ruby_hi
	draw_circle(Vector2(460, 54), 3.5, phase_c)
	_text_left(phase_s, Vector2(470, 58), 140, 11, phase_c)

	# Center Heraldic Reliquary Shield Medallion
	var crest_c := Vector2(636, 40)
	Art.draw_shield(self, crest_c, 28, 32, Color("0e2142"), PAL.gold, 2.2)
	draw_texture_rect(Art.tex("ui_crystal"), Rect2(crest_c - Vector2(18, 20), Vector2(36, 36)), false)

	# Right wing: Reliquary HP bar + 3 icon resource chips (Mana, DU, Gold)
	var rel_ratio := clampf(m.reliquary_hp / maxf(1.0, m.reliquary_max_hp), 0.0, 1.0)
	Art.draw_ornate_bar(self, Rect2(674, 20, 304, 16), rel_ratio, PAL.mana if rel_ratio > 0.35 else PAL.ruby, PAL.mana_hi if rel_ratio > 0.35 else PAL.ruby_hi, 4)
	_text_center("KEEP RELIQUARY   %d / %d" % [roundi(m.reliquary_hp), roundi(m.reliquary_max_hp)], Vector2(674, 33), 304, 11, PAL.ivory)

	# Resource chips with real icons
	_draw_resource_chip(Vector2(676, 42), "ui_mana", str(m.mana), PAL.mana_hi)
	_draw_resource_chip(Vector2(778, 42), "ui_du", "%d / %d" % [m.defenses.du_used, Data.MAX_DU], PAL.gold_bright)
	_draw_resource_chip(Vector2(898, 42), "ui_gold", str(m.gold), PAL.gold)

	# Build Phase War Horn Start Button
	if is_build:
		var pulse := 0.5 + 0.5 * sin(m.elapsed * 4.5)
		var go := Rect2(598, 82, 244, 36)
		var hov := go.has_point(mouse)
		var edge := PAL.gold_bright if hov else PAL.emerald_hi.lerp(PAL.gold, pulse * 0.45)
		Art.draw_bevel_panel(self, go, edge, Color("133425f4") if not hov else Color("1c4a34f6"), true)
		_text_serif("START WAVE %d   [G]" % m.wave, Vector2(go.position.x, go.position.y + 24), go.size.x, 14, PAL.ivory, HORIZONTAL_ALIGNMENT_CENTER)
		_btn(go, m.start_combat_phase)


func _draw_resource_chip(pos: Vector2, icon_key: String, value: String, col: Color) -> void:
	draw_texture_rect(Art.tex(icon_key), Rect2(pos, Vector2(18, 18)), false)
	_text_left(value, Vector2(pos.x + 22, pos.y + 14), 76, 13, col)


# --- Top-Left Compact WoW Player Unit Frame + Warband Medallions ---

func _draw_wow_unit_frame(mouse: Vector2) -> void:
	var def: Dictionary = m.active_hero_def()
	var frame := Rect2(58, 18, 256, 56)
	Art.draw_bevel_panel(self, frame, PAL.gold_dim, PAL.panel_bg, false)

	# Hero name + clickable [C] Gear emblem button
	_text_serif(String(def.name).to_upper(), Vector2(88, 35), 140, 14, PAL.gold_bright)
	var gear_r := Rect2(256, 20, 54, 20)
	var g_hov := gear_r.has_point(mouse)
	draw_rect(gear_r, Color("1a2d4ee8") if g_hov else Color("0d172ce0"))
	draw_rect(gear_r, PAL.gold if g_hov else PAL.gold_dim, false, 1.2)
	draw_texture_rect(Art.tex("ui_gear"), Rect2(259, 22, 16, 16), false)
	_text_left("[C]", Vector2(279, 34), 28, 11, PAL.gold_bright if g_hov else PAL.ivory)
	_btn(gear_r, func(): m.show_gear = not m.show_gear)
	if g_hov:
		_hover_tip = {"title": "Warband Equipment [C]", "sub": "Hero & Defense Stats", "desc": "Inspect 6 gear slots and separate Hero vs Defense stats for all 4 heroes.", "color": PAL.gold}

	# Sleek Ruby Health Bar
	var hp_r := Rect2(86, 42, 220, 16)
	var hp_frac := clampf(m.hp / maxf(1.0, m.max_hp), 0.0, 1.0)
	Art.draw_ornate_bar(self, hp_r, hp_frac, PAL.ruby, PAL.ruby_hi)
	_text_center("%d / %d" % [roundi(m.hp), roundi(m.max_hp)], Vector2(hp_r.position.x, hp_r.position.y + 13), hp_r.size.x, 11, PAL.ivory)

	# Secondary Resource Bar (Vanguard Momentum with 4 notches, or Hero Buff timer)
	var res_r := Rect2(86, 61, 220, 9)
	if m.hero_idx == 0:
		var mom_f := clampf(float(m.hammer.momentum) / 100.0, 0.0, 1.0)
		Art.draw_ornate_bar(self, res_r, mom_f, Color("d4982a"), PAL.gold_bright, 4)
	else:
		var buff_f := clampf(m.hero_buff_timer / 8.0, 0.0, 1.0)
		Art.draw_ornate_bar(self, res_r, buff_f, PAL.arcane, Color("e6c8ff"))

	# Sculpted Hero Portrait Medallion anchored over left end of unit frame
	var port_r := Rect2(14, 12, 68, 68)
	draw_rect(Rect2(port_r.position + Vector2(3, 4), port_r.size), Color(0, 0, 0, 0.6))
	draw_texture_rect(Art.tex("hero_" + String(def.id)), port_r, false)
	draw_rect(port_r, def.color, false, 2.6)
	draw_rect(port_r.grow(2.0), PAL.gold, false, 1.4)
	Art.draw_diamond(self, Vector2(port_r.get_center().x, port_r.end.y + 1), 8.5, Color("0a1222"), PAL.gold, 1.4)
	_text_center("F%d" % (m.hero_idx + 1), Vector2(port_r.get_center().x - 14, port_r.end.y + 5), 28, 10, PAL.gold_bright)

	# 4 Compact Warband Class Medallions underneath (F1-F4)
	for i in Data.HEROES.size():
		var h: Dictionary = Data.HEROES[i]
		var mr := Rect2(86 + i * 56.0, 82, 46, 46)
		var active: bool = (i == m.hero_idx)
		var hov := mr.has_point(mouse)
		draw_rect(Rect2(mr.position + Vector2(2, 3), mr.size), Color(0, 0, 0, 0.5))
		draw_texture_rect(Art.tex("hero_" + String(h.id)), mr, false, Color.WHITE if (active or hov) else Color(0.68, 0.72, 0.80, 0.92))
		if not active and m.phase == "combat" and m.swap_cd > 0.0:
			Art.draw_clock_sweep(self, mr, clampf(m.swap_cd / Data.HERO_SWAP_COMBAT_CD, 0.0, 1.0))
			_text_center("%.0f" % ceil(m.swap_cd), Vector2(mr.position.x, mr.position.y + 29), mr.size.x, 14, PAL.ivory)
		draw_rect(mr, PAL.gold_bright if active else (h.color if hov else PAL.gold_dim), false, 2.4 if active else 1.4)
		# Tiny top-left key tag
		draw_rect(Rect2(mr.position, Vector2(18, 13)), Color("070d1ae6"))
		_text_center("F%d" % (i + 1), Vector2(mr.position.x, mr.position.y + 10), 18, 9, PAL.gold_bright)
		_btn(mr, m.swap_hero.bind(i))
		if hov:
			_hover_tip = {
				"title": "%s  ·  %s [F%d]" % [h.name, h.title, i + 1],
				"sub": "Instant swap in Build Phase  ·  6s CD in Combat",
				"desc": "Defenses: " + ", ".join((h.defenses as Array).map(func(id): return String(Data.defense_def(id).name))),
				"color": h.color,
			}


func _draw_boss_bar() -> void:
	var boss: Dictionary = m.enemies.active_boss()
	if boss.is_empty():
		return
	var r := Rect2(440, 82, 560, 42)
	Art.draw_bevel_panel(self, r, PAL.ruby_hi, Color("1a0a10f4"), true)
	draw_texture_rect(Art.tex("ui_skull"), Rect2(r.position + Vector2(12, 7), Vector2(28, 28)), false)
	_text_serif("SIEGE CAPTAIN", Vector2(r.position.x + 48, r.position.y + 17), 200, 13, PAL.gold_bright)
	_text_left("%d / %d" % [roundi(boss.hp), roundi(boss.max_hp)], Vector2(r.end.x - 108, r.position.y + 16), 96, 12, PAL.ivory)
	Art.draw_ornate_bar(self, Rect2(r.position.x + 48, r.position.y + 22, r.size.x - 64, 12), clampf(float(boss.hp) / maxf(1.0, float(boss.max_hp)), 0.0, 1.0), PAL.ruby, PAL.ruby_hi, 5)


func _draw_target_frame() -> void:
	if m.selected_mob.is_empty() or float(m.selected_mob.hp) <= 0.0:
		return
	var mob: Dictionary = m.selected_mob
	var r := Rect2(1152, 16, 272, 56)
	Art.draw_bevel_panel(self, r, PAL.ruby, PAL.panel_bg, true)
	draw_texture_rect(Art.tex("ui_skull"), Rect2(r.position + Vector2(10, 12), Vector2(32, 32)), false)
	_text_serif(String(mob.kind).to_upper(), Vector2(r.position.x + 50, r.position.y + 21), 160, 13, PAL.gold_bright)
	Art.draw_ornate_bar(self, Rect2(r.position.x + 50, r.position.y + 28, 208, 17), clampf(float(mob.hp) / maxf(1.0, float(mob.max_hp)), 0.0, 1.0), PAL.ruby, PAL.ruby_hi)
	_text_center("%d / %d" % [roundi(mob.hp), roundi(mob.max_hp)], Vector2(r.position.x + 50, r.position.y + 41), 208, 11, PAL.ivory)


# --- Right-Side Carved Defense Inspector & Diablo Loot Tooltip ---

func _draw_inspector_card(mouse: Vector2) -> void:
	var d: Dictionary = m.selected_defense
	if d.is_empty():
		return
	var r := Rect2(1126, 92, 298, 184)
	Art.draw_bevel_panel(self, r, d.color, PAL.panel_deep, true)
	# Icon medallion + title + 5-star tier display
	var ir := Rect2(r.position + Vector2(12, 12), Vector2(48, 48))
	draw_texture_rect(Art.tex("def_" + String(d.def_id)), ir, false)
	draw_rect(ir, d.color, false, 1.8)
	_text_serif(String(d.name), Vector2(ir.end.x + 12, r.position.y + 28), 218, 15, PAL.gold_bright)
	var tier_i := int(d.tier)
	for s in 5:
		var sx := ir.end.x + 16 + s * 16.0
		Art.draw_diamond(self, Vector2(sx, r.position.y + 48), 5.0, PAL.gold_bright if s < tier_i else Color("172238"), PAL.gold if s < tier_i else PAL.gold_dim)
	_text_left("Tier %d" % tier_i, Vector2(ir.end.x + 102, r.position.y + 53), 60, 11, PAL.muted)

	# Durability / Charges bar
	var hp_r := Rect2(r.position.x + 12, r.position.y + 70, 274, 15)
	var ratio := clampf(float(d.hp) / maxf(1.0, float(d.max_hp)), 0.0, 1.0)
	Art.draw_ornate_bar(self, hp_r, ratio, PAL.emerald if ratio > 0.4 else PAL.ruby, PAL.emerald_hi if ratio > 0.4 else PAL.ruby_hi)
	var hp_lbl := "Charges" if d.kind == "trap" else "Integrity"
	_text_center("%s  %d / %d" % [hp_lbl, roundi(d.hp), roundi(d.max_hp)], Vector2(hp_r.position.x, hp_r.position.y + 12), hp_r.size.x, 10, PAL.ivory)

	_text_left("DMG %d  ·  Range %.1fm  ·  %d DU" % [roundi(d.dmg), float(d.range), int(d.du)], Vector2(r.position.x + 14, r.position.y + 102), 270, 11, PAL.ivory)
	_text_left("Slain %d  ·  Damage %d" % [int(d.kills), roundi(d.total_dmg)], Vector2(r.position.x + 14, r.position.y + 118), 270, 11, PAL.muted)

	var rep_cost: int = m.defenses.repair_cost(d)
	var upg_cost: int = Data.upgrade_cost(d.def_id, tier_i) if tier_i < 5 else 0
	var b1 := Rect2(r.position.x + 12, r.position.y + 128, 86, 44)
	var b2 := Rect2(r.position.x + 106, r.position.y + 128, 86, 44)
	var b3 := Rect2(r.position.x + 200, r.position.y + 128, 86, 44)

	_draw_action_pill(b1, "[T] Repair", ("%d M" % rep_cost) if rep_cost > 0 else "Full", PAL.emerald_hi if rep_cost > 0 and m.mana >= rep_cost else PAL.gold_dim, b1.has_point(mouse), m._try_repair_selected)
	_draw_action_pill(b2, "[U] Upgrade", ("%d M" % upg_cost) if upg_cost > 0 else "MAX", PAL.gold_bright if upg_cost > 0 and m.mana >= upg_cost else PAL.gold_dim, b2.has_point(mouse), m._try_upgrade_selected)
	_draw_action_pill(b3, "[X] Sell", "+Mana", PAL.ruby_hi, b3.has_point(mouse), m._try_sell_selected)


func _draw_action_pill(r: Rect2, top: String, bot: String, accent: Color, hov: bool, fn: Callable) -> void:
	draw_rect(r, Color("1a2a46f0") if hov else Color("0e182ce8"))
	draw_rect(r, PAL.gold_bright if hov else accent, false, 1.6 if hov else 1.2)
	_text_center(top, Vector2(r.position.x, r.position.y + 18), r.size.x, 11, PAL.ivory)
	_text_center(bot, Vector2(r.position.x, r.position.y + 35), r.size.x, 11, accent)
	_btn(r, fn)


func _draw_loot_card(mouse: Vector2) -> void:
	if m.hovered_loot.is_empty():
		return
	var item: Dictionary = m.hovered_loot.item
	var cur = m.warband_gear[m.hero_idx].get(item.slot, null)
	var col: Color = item.color
	var r := Rect2(1126, 288, 298, 198)
	Art.draw_bevel_panel(self, r, col, PAL.panel_deep, true)
	# Diablo-style rarity header glow band
	draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4, 44)), Color(col.r, col.g, col.b, 0.16))
	_text_serif(String(item.name), Vector2(r.position.x + 14, r.position.y + 24), 270, 14, col)
	_text_left("%s %s  ·  %d Gold" % [item.rarity_name, Data.SLOT_LABELS[item.slot], int(item.gold)], Vector2(r.position.x + 14, r.position.y + 42), 270, 11, PAL.muted)
	draw_line(Vector2(r.position.x + 12, r.position.y + 50), Vector2(r.end.x - 12, r.position.y + 50), Color(col.r, col.g, col.b, 0.48), 1.0)

	var y := r.position.y + 68.0
	for pair in [["vitality", "Vitality"], ["might", "Might"], ["haste", "Haste"], ["focus", "Focus"], ["fort", "Def Fort"], ["power", "Def Power"], ["cadence", "Def Rate"], ["reach", "Def Reach"]]:
		var k: String = pair[0]
		var val := int(item.stats.get(k, 0))
		var old_v := int(cur.stats.get(k, 0)) if cur is Dictionary else 0
		if val == 0 and old_v == 0:
			continue
		var diff := val - old_v
		var arrow := ("  ▲ +%d" % diff) if diff > 0 else (("  ▼ %d" % diff) if diff < 0 else "")
		var sc := PAL.emerald_hi if diff > 0 else (PAL.ruby_hi if diff < 0 else PAL.ivory)
		_text_left("%s  +%d%s" % [pair[1], val, arrow], Vector2(r.position.x + 16, y), 266, 12, sc)
		y += 17.0
		if y > r.position.y + 140.0:
			break

	var b_eq := Rect2(r.position.x + 14, r.end.y - 42, 130, 30)
	var b_sell := Rect2(r.position.x + 154, r.end.y - 42, 130, 30)
	draw_rect(b_eq, Color("193e2af2") if b_eq.has_point(mouse) else Color("122c1ef0"))
	draw_rect(b_eq, PAL.emerald_hi, false, 1.5)
	_text_center("[E] Equip", Vector2(b_eq.position.x, b_eq.position.y + 20), b_eq.size.x, 12, PAL.ivory)
	_btn(b_eq, m._equip_loot.bind(m.hovered_loot))

	draw_rect(b_sell, Color("2d2214f2") if b_sell.has_point(mouse) else Color("18130ef0"))
	draw_rect(b_sell, PAL.gold, false, 1.5)
	_text_center("[X] Sell (+%d M)" % int(item.mana_value), Vector2(b_sell.position.x, b_sell.position.y + 20), b_sell.size.x, 11, PAL.gold_bright)
	_btn(b_sell, m._sell_loot.bind(m.hovered_loot))


# --- Bottom-Center Unified WoW / Diablo Icon Action Bar Dock ---

func _draw_action_dock(mouse: Vector2) -> void:
	var def: Dictionary = m.active_hero_def()
	var hero_id: String = String(def.id)

	# Vanguard Charged Sunder gauge floating cleanly above the dock with Tier 1/2/3 ticks
	if m.hero_idx == 0 and float(m.hammer.charge) > 0.01:
		var ch := clampf(float(m.hammer.charge) / 0.85, 0.0, 1.0)
		var cr := Rect2(560, 676, 320, 14)
		Art.draw_ornate_bar(self, cr, ch, PAL.amber if ch < 0.99 else PAL.ruby_hi, PAL.gold_bright, 3)
		_text_center("SUNDER CHARGE", Vector2(cr.position.x, cr.position.y + 11), cr.size.x, 10, PAL.ivory)

	# Placement instruction strip only when actively placing a blueprint
	if m.defenses.placing_id != "":
		var pd := Data.defense_def(m.defenses.placing_id)
		var hr := Rect2(448, 658, 544, 30)
		Art.draw_bevel_panel(self, hr, pd.color, PAL.panel_deep, false)
		_text_center("Placing %s (%d Mana · %d DU)  ·  LMB Place  ·  Wheel/Q/E Rotate  ·  RMB Cancel" % [pd.name, int(pd.mana), int(pd.du)], Vector2(hr.position.x, hr.position.y + 20), hr.size.x, 11, PAL.ivory)

	# Tapered forged-iron & gold ceremonial dock cradle
	var dock := PackedVector2Array([
		Vector2(228, 798), Vector2(252, 706), Vector2(1188, 706), Vector2(1212, 798), Vector2(228, 798),
	])
	draw_colored_polygon(dock, Color("070d1af2"))
	draw_polyline(dock, PAL.gold_dim, 1.8, true)
	draw_line(Vector2(254, 708), Vector2(1186, 708), PAL.gold, 1.8)
	Art.draw_diamond(self, Vector2(252, 708), 5.0, PAL.gold, Color("070d1a"))
	Art.draw_diamond(self, Vector2(1188, 708), 5.0, PAL.gold, Color("070d1a"))

	# Left Utility Wing: Space (Dodge) + Shift (Brace)
	_draw_utility_socket(Vector2(292, 752), "ui_dodge", "SPC", mouse, "Dodge / Vault", "Evade attacks or leap low barricades.")
	_draw_utility_socket(Vector2(348, 752), "ui_brace", "SHF", mouse, "Brace / Parry", "Block incoming hits; early timing triggers Perfect Brace.")

	# Subtle divider between Utility and Combat
	draw_line(Vector2(382, 718), Vector2(382, 788), Color(PAL.gold.r, PAL.gold.g, PAL.gold.b, 0.35), 1.2)

	# Center Combat Bar: 6 Painted Icon Sockets (1, 2, Q, E, R, F)
	var skills_list: Array = def.skills
	for i in skills_list.size():
		var sk: Dictionary = skills_list[i]
		var is_ult := (i == 5)
		var sz := 66.0 if is_ult else 62.0
		var sx := 396.0 + i * 74.0
		var sy := 718.0 if not is_ult else 716.0
		var r := Rect2(sx, sy, sz, sz)
		var cd := _skill_cd(i)
		var max_cd := _skill_max_cd(i)
		var ult_ready: bool = (not is_ult) or int(m.hero_idx) != 0 or float(m.skills.ult) >= 100.0
		var ready: bool = cd <= 0.02 and ult_ready
		var hov := r.has_point(mouse)

		# Pulsing gold crown glow when Ultimate is ready
		if is_ult and ready:
			var p := 0.5 + 0.5 * sin(m.elapsed * 5.5)
			draw_rect(r.grow(3.5 + p * 2.0), Color(PAL.gold_bright.r, PAL.gold_bright.g, PAL.gold_bright.b, 0.30 + p * 0.28), false, 2.5)

		draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.6))
		var tint := Color.WHITE if ready else Color(0.55, 0.60, 0.68, 0.92)
		draw_texture_rect(Art.tex("sk_%s_%d" % [hero_id, i]), r, false, tint)

		# Radial clockwise cooldown sweep or Ultimate charge sweep
		if is_ult and m.hero_idx == 0 and float(m.skills.ult) < 100.0:
			Art.draw_clock_sweep(self, r, 1.0 - clampf(float(m.skills.ult) / 100.0, 0.0, 1.0))
			_text_center("%d%%" % roundi(float(m.skills.ult)), Vector2(r.position.x, r.position.y + 40), r.size.x, 15, PAL.gold_bright)
		elif cd > 0.05:
			Art.draw_clock_sweep(self, r, clampf(cd / maxf(0.1, max_cd), 0.0, 1.0))
			_text_center("%.1f" % cd, Vector2(r.position.x, r.position.y + 40), r.size.x, 16, PAL.ivory)

		# Beveled metal frame
		var edge := PAL.gold_bright if (hov or (is_ult and ready)) else (PAL.gold if ready else PAL.gold_dark)
		draw_rect(r, edge, false, 2.2 if (hov or is_ult) else 1.6)
		draw_rect(r.grow(-2.0), Color(0, 0, 0, 0.55), false, 1.0)

		# Diamond keycap badge on top-left corner
		var kp := r.position + Vector2(10, 10)
		Art.draw_diamond(self, kp, 10.0, PAL.gold if ready else Color("0c1322"), PAL.ivory if ready else PAL.gold_dim, 1.2)
		_text_center(String(sk.key), Vector2(kp.x - 10, kp.y + 4), 20, 10, Color("090f1d") if ready else PAL.gold)

		_btn(r, _trigger_skill_click.bind(i))
		if hov:
			_hover_tip = {"title": "%s  [%s]" % [sk.name, sk.key], "sub": "%s Ability" % def.name, "desc": String(sk.desc), "color": def.color}

	# Ornate vertical gold divider with center diamond separating Combat from Defenses
	draw_line(Vector2(856, 714), Vector2(856, 790), PAL.gold, 1.6)
	Art.draw_diamond(self, Vector2(856, 752), 5.5, PAL.gold_bright, Color("070d1a"))

	# Right Defense Bar: 4 Sculpted Painted Defense Sockets (3, 4, 5, 6)
	var defs: Array = def.defenses
	for i in defs.size():
		var did: String = defs[i]
		var dd := Data.defense_def(did)
		var r := Rect2(876.0 + i * 76.0, 718.0, 64.0, 64.0)
		var selected: bool = (m.defenses.placing_id == did)
		var afford: bool = m.mana >= int(dd.mana) and m.defenses.du_used + int(dd.du) <= Data.MAX_DU
		var hov := r.has_point(mouse)

		if selected:
			draw_rect(r.grow(3.5), Color(dd.color.r, dd.color.g, dd.color.b, 0.55), false, 2.6)

		draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.6))
		var dtint := Color.WHITE if (afford or selected) else Color(0.42, 0.50, 0.66, 0.90)
		draw_texture_rect(Art.tex("def_" + did), r, false, dtint)

		var edge: Color = dd.color if selected else (PAL.gold_bright if hov else (PAL.gold if afford else PAL.gold_dark))
		draw_rect(r, edge, false, 2.4 if (selected or hov) else 1.6)
		draw_rect(r.grow(-2.0), Color(0, 0, 0, 0.55), false, 1.0)

		# Keycap top-left
		var kp := r.position + Vector2(10, 10)
		Art.draw_diamond(self, kp, 10.0, dd.color if selected else (PAL.gold if afford else Color("0c1322")), PAL.ivory, 1.2)
		_text_center(str(i + 3), Vector2(kp.x - 10, kp.y + 4), 20, 10, Color("090f1d") if (afford or selected) else PAL.muted)

		# Compact DU pill top-right & Mana cost pill bottom-center
		draw_rect(Rect2(r.end.x - 28, r.position.y + 2, 26, 13), Color("060b16e8"))
		_text_center("%dDU" % int(dd.du), Vector2(r.end.x - 28, r.position.y + 12), 26, 9, PAL.gold_bright)

		draw_rect(Rect2(r.position.x + 2, r.end.y - 15, r.size.x - 4, 14), Color("060b16ee"))
		_text_center("%d M" % int(dd.mana), Vector2(r.position.x, r.end.y - 4), r.size.x, 10, PAL.mana_hi if afford else PAL.ruby_hi)

		_btn(r, _click_defense_slot.bind(did))
		if hov:
			_hover_tip = {
				"title": "%s  [%d]" % [dd.name, i + 3],
				"sub": "%d Mana  ·  %d DU  ·  Range %.0fm" % [int(dd.mana), int(dd.du), float(dd.range)],
				"desc": String(dd.desc),
				"color": dd.color,
			}


func _draw_utility_socket(center: Vector2, icon_key: String, key_lbl: String, mouse: Vector2, title: String, desc: String) -> void:
	var r := Rect2(center - Vector2(22, 22), Vector2(44, 44))
	var hov := r.has_point(mouse)
	draw_texture_rect(Art.tex(icon_key), r, false)
	if m.hero_idx == 0 and icon_key == "ui_brace" and float(m.hammer.brace_cd) > 0.05:
		Art.draw_clock_sweep(self, r, clampf(float(m.hammer.brace_cd) / 5.0, 0.0, 1.0))
	draw_rect(r, PAL.gold_bright if hov else PAL.gold_dim, false, 1.6)
	# Dodge charge pips underneath
	if m.hero_idx == 0 and icon_key == "ui_dodge":
		for i in 2:
			var filled: bool = int(m.hammer.dodges) > i or float(m.hammer.free) > 0.0
			Art.draw_diamond(self, Vector2(center.x - 7 + i * 14, r.end.y + 9), 4.0, PAL.gold_bright if filled else Color("0d1526"), PAL.gold)
	else:
		_text_center(key_lbl, Vector2(r.position.x, r.end.y + 13), r.size.x, 9, PAL.muted)
	if hov:
		_hover_tip = {"title": title, "sub": "Utility Action", "desc": desc, "color": PAL.gold}


func _draw_hover_tooltip(tip: Dictionary) -> void:
	var col: Color = tip.get("color", PAL.gold)
	var r := Rect2(510, 606, 420, 84)
	Art.draw_bevel_panel(self, r, col, PAL.panel_deep, true)
	draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4, 28)), Color(col.r, col.g, col.b, 0.14))
	_text_serif(String(tip.title), Vector2(r.position.x + 14, r.position.y + 21), 392, 13, PAL.gold_bright)
	_text_left(String(tip.sub), Vector2(r.position.x + 14, r.position.y + 42), 392, 11, col)
	_text_left(String(tip.desc), Vector2(r.position.x + 14, r.position.y + 62), 392, 11, PAL.ivory)


func _draw_toast() -> void:
	if m.notice <= 0.0 or m.message == "" or not _hover_tip.is_empty():
		return
	var r := Rect2(440, 622, 560, 34)
	Art.draw_bevel_panel(self, r, PAL.gold_dim, Color("081020e6"), false)
	_text_serif(m.message, Vector2(r.position.x, r.position.y + 23), r.size.x, 14, PAL.ivory, HORIZONTAL_ALIGNMENT_CENTER)


# --- Character Sheet Modal [C] ---

func _draw_gear_modal(mouse: Vector2) -> void:
	draw_rect(Rect2(0, 0, 1440, 810), Color("040812b8"))
	var r := Rect2(290, 118, 860, 540)
	Art.draw_bevel_panel(self, r, PAL.gold, PAL.panel_deep, true)
	var def: Dictionary = m.active_hero_def()
	var st: Dictionary = m.hero_stats()

	# Header with hero crest medallion
	draw_texture_rect(Art.tex("hero_" + String(def.id)), Rect2(r.position + Vector2(20, 16), Vector2(52, 52)), false)
	draw_rect(Rect2(r.position + Vector2(20, 16), Vector2(52, 52)), def.color, false, 2.0)
	_text_serif("%s  ·  %s" % [String(def.name).to_upper(), String(def.title).to_upper()], Vector2(r.position.x + 86, r.position.y + 42), 540, 22, PAL.gold_bright)
	_text_left("Press F1-F4 to switch Warband hero  ·  Treasury Gold: %d" % m.gold, Vector2(r.position.x + 86, r.position.y + 62), 540, 12, PAL.muted)

	var close := Rect2(r.end.x - 54, r.position.y + 16, 36, 32)
	draw_rect(close, Color("38141af0") if close.has_point(mouse) else Color("1d0d14f0"))
	draw_rect(close, PAL.ruby_hi, false, 1.4)
	_text_center("X", Vector2(close.position.x, close.position.y + 22), close.size.x, 14, PAL.ivory)
	_btn(close, func(): m.show_gear = false)

	draw_line(Vector2(r.position.x + 20, r.position.y + 82), Vector2(r.end.x - 20, r.position.y + 82), PAL.gold_dim, 1.2)

	# Hero Stats vs Defense Stats two-column split
	_text_serif("HERO STATS", Vector2(r.position.x + 28, r.position.y + 110), 220, 14, PAL.gold)
	_text_left("Vitality: %d   (Max HP %d)" % [st.vitality, roundi(m.max_hp)], Vector2(r.position.x + 28, r.position.y + 134), 340, 13, PAL.ivory)
	_text_left("Might:    %d   (Hero Weapon Damage)" % st.might, Vector2(r.position.x + 28, r.position.y + 154), 340, 13, PAL.ivory)
	_text_left("Haste:    %d   (Attack & Move Speed)" % st.haste, Vector2(r.position.x + 28, r.position.y + 174), 340, 13, PAL.ivory)
	_text_left("Focus:    %d   (Ability Power)" % st.focus, Vector2(r.position.x + 28, r.position.y + 194), 340, 13, PAL.ivory)

	_text_serif("DEFENSE STATS", Vector2(r.position.x + 440, r.position.y + 110), 260, 14, PAL.mana_hi)
	_text_left("Fortification: %d   (Tower HP & Trap Charges)" % st.fort, Vector2(r.position.x + 440, r.position.y + 134), 380, 13, PAL.ivory)
	_text_left("Firepower:     %d   (Autonomous Defense DMG)" % st.power, Vector2(r.position.x + 440, r.position.y + 154), 380, 13, PAL.ivory)
	_text_left("Cadence:       %d   (Fire & Trigger Rate)" % st.cadence, Vector2(r.position.x + 440, r.position.y + 174), 380, 13, PAL.ivory)
	_text_left("Reach:         %d   (Tower & Ward Radius)" % st.reach, Vector2(r.position.x + 440, r.position.y + 194), 380, 13, PAL.ivory)

	# 6 Equipment Slots
	var eq: Dictionary = m.warband_gear[m.hero_idx]
	for i in Data.SLOTS.size():
		var slot: String = Data.SLOTS[i]
		var sr := Rect2(r.position.x + 28 + (i % 2) * 408.0, r.position.y + 220 + (i / 2) * 98.0, 392, 86)
		var item = eq.get(slot, null)
		var sc: Color = item.color if item is Dictionary else PAL.gold_dark
		Art.draw_bevel_panel(self, sr, sc, Color("0d1629f2"), false)
		_text_left(Data.SLOT_LABELS[slot].to_upper(), Vector2(sr.position.x + 14, sr.position.y + 20), 140, 10, PAL.muted)
		if item is Dictionary:
			_text_serif(String(item.name), Vector2(sr.position.x + 14, sr.position.y + 42), 360, 14, sc)
			var parts: Array[String] = []
			for k in item.stats:
				if int(item.stats[k]) > 0:
					parts.append("+%d %s" % [int(item.stats[k]), String(k).capitalize()])
			_text_left("  ·  ".join(parts), Vector2(sr.position.x + 14, sr.position.y + 68), 366, 11, PAL.ivory)
		else:
			_text_left("Empty slot  ·  Slay foes for ground loot", Vector2(sr.position.x + 14, sr.position.y + 50), 360, 12, PAL.muted)


# --- Pause / Defeat Modal ---

func _draw_pause_or_over_modal(mouse: Vector2) -> void:
	draw_rect(Rect2(0, 0, 1440, 810), Color("040812d8"))
	var r := Rect2(410, 165, 620, 455)
	Art.draw_bevel_panel(self, r, PAL.ruby_hi if m.over else PAL.gold, PAL.panel_deep, true)
	var title := "THE KEEP RELIQUARY FELL" if m.over else "SIEGE PAUSED"
	_text_serif(title, Vector2(r.position.x, r.position.y + 56), r.size.x, 28, PAL.ivory, HORIZONTAL_ALIGNMENT_CENTER)
	_text_center("Wave %d   ·   %d Slain   ·   Best Wave %d" % [m.wave, m.kills, maxi(m.best_wave, m.wave - 1)], Vector2(r.position.x, r.position.y + 92), r.size.x, 15, PAL.gold_bright)
	draw_line(Vector2(r.position.x + 48, r.position.y + 114), Vector2(r.end.x - 48, r.position.y + 114), PAL.gold_dim, 1.2)

	var controls := [
		["Mouse (WoW)", "LMB drag orbit · RMB drag steer · LMB+RMB run · Click select/place"],
		["Movement", "WASD move · Space dodge / vault · Shift brace / parry · V tactical cam"],
		["Combat", "1 primary chain · 2 charged heavy · Q / E / R / F abilities · Tab target"],
		["Defenses", "3-6 place blueprint · Wheel / Q / E rotate · T repair · U upgrade · X sell"],
		["Warband", "F1-F4 swap hero · C character equipment · G start wave"],
	]
	for i in controls.size():
		var cy := r.position.y + 144 + i * 32.0
		_text_left(controls[i][0], Vector2(r.position.x + 36, cy), 126, 12, PAL.gold)
		_text_left(controls[i][1], Vector2(r.position.x + 162, cy), 430, 12, PAL.ivory)

	var b1 := Rect2(550, 488, 340, 46)
	var b2 := Rect2(550, 546, 340, 46)
	Art.draw_bevel_panel(self, b1, PAL.emerald_hi if b1.has_point(mouse) else PAL.emerald, Color("143625f2"), true)
	_text_serif("RETRY CARPATHIAN KEEP   [R]" if m.over else "RESUME SIEGE   [ESC]", Vector2(b1.position.x, b1.position.y + 29), b1.size.x, 15, PAL.ivory, HORIZONTAL_ALIGNMENT_CENTER)
	_btn(b1, func():
		if m.over: m.restart.emit()
		else: m.paused = false
	)
	Art.draw_bevel_panel(self, b2, PAL.gold_bright if b2.has_point(mouse) else PAL.gold_dim, Color("121d33f2"), true)
	_text_serif("MAIN MENU   [M]", Vector2(b2.position.x, b2.position.y + 29), b2.size.x, 15, PAL.gold_bright, HORIZONTAL_ALIGNMENT_CENTER)
	_btn(b2, func(): m.leave.emit())


# --- Skill & Cooldown Helpers ---

func _skill_cd(i: int) -> float:
	if m.hero_idx == 0:
		match i:
			2: return float(m.hammer.q_cd)
			3: return float(m.skills.vault_cd)
			4: return float(m.skills.roar_cd)
			_: return 0.0
	return float(m.alt_cds[i])


func _skill_max_cd(i: int) -> float:
	if m.hero_idx == 0:
		return [0.5, 0.85, 4.0, 5.5, 7.0, 1.0][i]
	return [0.35, 3.0, 5.0, 6.0, 10.0, 14.0][i]


func _trigger_skill_click(i: int) -> void:
	var codes := [KEY_1, KEY_2, KEY_Q, KEY_E, KEY_R, KEY_F]
	m._handle_combat_key_down(codes[i])
	if m.hero_idx == 0 and i == 0:
		m.hammer.release("light")
	elif m.hero_idx == 0 and i == 1:
		m.hammer.release("heavy")


func _click_defense_slot(did: String) -> void:
	if m.defenses.placing_id == did:
		m.defenses.cancel_place()
	else:
		m.defenses.begin_place(did, m.cam_ctrl.hero_yaw)
		m.selected_defense = {}
		m.defenses.set_selected({})


func _text_left(s: String, pos: Vector2, w: float, sz: int, col: Color) -> void:
	draw_string_outline(body_font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, w, sz, 3, Color("040812"))
	draw_string(body_font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, w, sz, col)


func _text_center(s: String, pos: Vector2, w: float, sz: int, col: Color) -> void:
	draw_string_outline(body_font, pos, s, HORIZONTAL_ALIGNMENT_CENTER, w, sz, 3, Color("040812"))
	draw_string(body_font, pos, s, HORIZONTAL_ALIGNMENT_CENTER, w, sz, col)


func _text_serif(s: String, pos: Vector2, w: float, sz: int, col: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string_outline(serif_bold, pos, s, align, w, sz, 4, Color("040812"))
	draw_string(serif_bold, pos, s, align, w, sz, col)
