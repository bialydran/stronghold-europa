extends Node3D

# Master Dungeon Defenders match controller for Stronghold Europa.
# Unifies:
# - Build Phase (unlimited time, wave previews, chests, DU budget, War Horn G)
# - Combat Phase (multi-lane waves, autonomous defenses, mana gems, loot drops)
# - Pure WoW camera & hotbar controls (LMB orbit, RMB steer, 1-6 + Q/E/R/F/Shift/Space)
# - Full Earthshatter hammer combat for Vanguard via hammer.gd + earth_skills.gd + hammer_art.gd
# - 4-hero Warband swapping (F1-F4) with independent gear & Hero vs Defense stats

signal leave
signal restart

const Data = preload("res://dd_data.gd")
const MapScript = preload("res://dd_map.gd")
const CamScript = preload("res://dd_camera.gd")
const DefScript = preload("res://dd_defenses.gd")
const EnemyScript = preload("res://dd_enemies.gd")
const LootScript = preload("res://dd_loot.gd")
const HudScript = preload("res://dd_hud.gd")
const Actor = preload("res://actor.gd")
const Hammer = preload("res://hammer.gd")
const Skills = preload("res://earth_skills.gd")
const HammerArt = preload("res://hammer_art.gd")
const SwarmModels = preload("res://swarm_models.gd")
const Fx = preload("res://fx.gd")

const GOLD := Color("ffd172")

var map
var cam_ctrl
var cam: Camera3D
var defenses
var enemies
var horde # Alias for enemies so earth_skills.gd works unmodified
var loot
var hero
var hammer
var skills
var art
var models
var fx
var hud

# Match & phase state
var phase: String = "build" # "build" | "combat"
var wave: int = 1
var next_plan: Dictionary = {}
var reliquary_hp: float = Data.RELIQUARY_MAX_HP
var reliquary_max_hp: float = Data.RELIQUARY_MAX_HP
var mana: int = 120
var gold: int = 0
var best_wave: int = 0
var kills: int = 0
var elapsed: float = 0.0
var paused: bool = false
var over: bool = false
var victory_shown: bool = false
var show_gear: bool = false

# Warband & active hero state
var hero_idx: int = 0
var swap_cd: float = 0.0
var warband_gear: Array = [] # 4 dicts mapping slot -> item dict
var hp: float = 220.0
var max_hp: float = 220.0
var immunity: float = 0.0
var respawn_timer: float = 0.0
var hero_buff_timer: float = 0.0
var alt_cds: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0] # For Magus/Arbalest/Warden: [1, 2, Q, E, R, F]
var alt_attack_anim: float = 0.0
var hero_projectiles: Array[Dictionary] = []

# Adapter fields expected by hammer.gd & earth_skills.gd
var aim: Vector3 = Vector3.FORWARD
var shake: float = 0.0
var walls: Array = []
var faults: Array = []
var fires: Array = []
var rune: int = 1 # Voltaic Conduit links faults with lightning for cross-class synergy
var socket_tick: float = 0.0

# Selection & UI messages
var selected_defense: Dictionary = {}
var selected_mob: Dictionary = {}
var hovered_loot: Dictionary = {}
var message: String = ""
var notice: float = 0.0
var _target_ring: MeshInstance3D
var _class_aura: MeshInstance3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_init_warband()

	map = MapScript.new()
	add_child(map)
	map.build()

	defenses = DefScript.new()
	add_child(defenses)

	enemies = EnemyScript.new()
	horde = enemies
	add_child(enemies)

	loot = LootScript.new()
	add_child(loot)
	loot.build_chests()

	art = HammerArt.new()
	add_child(art)

	models = SwarmModels.new()
	add_child(models)

	fx = Fx.new()
	add_child(fx)

	hero = Actor.new()
	add_child(hero)
	hero.build("hero")
	hero.scale = Vector3.ONE * 1.15
	hero.position = MapScript.HERO_SPAWN

	# Subtle colored class crest ring under hero's feet so active Warband class reads instantly.
	_class_aura = MeshInstance3D.new()
	var cm := TorusMesh.new()
	cm.inner_radius = 0.62; cm.outer_radius = 0.74; cm.rings = 24; cm.ring_segments = 6
	_class_aura.mesh = cm
	_class_aura.position.y = 0.08
	hero.add_child(_class_aura)

	# Red WoW-style target ring under Tab-targeted / clicked enemy
	_target_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.72; tm.outer_radius = 0.86; tm.rings = 24; tm.ring_segments = 6
	_target_ring.mesh = tm
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color("ff4c44")
	tmat.emission_enabled = true; tmat.emission = Color("ff4c44"); tmat.emission_energy_multiplier = 1.8
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_target_ring.material_override = tmat
	_target_ring.visible = false
	add_child(_target_ring)

	hammer = Hammer.new()
	skills = Skills.new()

	cam = Camera3D.new()
	add_child(cam)
	cam_ctrl = CamScript.new()
	cam_ctrl.attach(cam)
	cam_ctrl.yaw = 0.0
	cam_ctrl.hero_yaw = 0.0
	cam_ctrl.update(hero.position, 0.0)

	var layer := CanvasLayer.new()
	add_child(layer)
	hud = HudScript.new()
	hud.m = self
	layer.add_child(hud)

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_apply_hero_class(0, false)
	_enter_build_phase(1)


func _init_warband() -> void:
	warband_gear.clear()
	for _i in Data.HEROES.size():
		var eq := {}
		for slot in Data.SLOTS:
			eq[slot] = null
		warband_gear.append(eq)
	var saved := LootScript.load_warband()
	if not saved.is_empty():
		var sg: Array = saved.get("gear", [])
		if sg.size() == Data.HEROES.size():
			warband_gear = sg
		gold = int(saved.get("gold", 0))
		best_wave = int(saved.get("best_wave", 0))


func hero_stats(idx: int = -1) -> Dictionary:
	var h_idx := hero_idx if idx < 0 else idx
	var base: Dictionary = Data.hero_def(h_idx).base_stats.duplicate()
	var eq: Dictionary = warband_gear[h_idx]
	for slot in Data.SLOTS:
		var item = eq.get(slot, null)
		if item is Dictionary and item.has("stats"):
			for k in item.stats:
				base[k] = int(base.get(k, 0)) + int(item.stats[k])
	return base


func active_hero_def() -> Dictionary:
	return Data.hero_def(hero_idx)


func _apply_hero_class(idx: int, announce: bool = true) -> void:
	hero_idx = clampi(idx, 0, Data.HEROES.size() - 1)
	var def := active_hero_def()
	var st := hero_stats(hero_idx)
	var hp_ratio := clampf(hp / maxf(1.0, max_hp), 0.25, 1.0)
	max_hp = roundf(float(def.hp) + float(st.vitality) * 6.5)
	hp = max_hp if not announce else minf(max_hp, roundf(max_hp * hp_ratio))
	hero.equip("hammer" if def.id in ["vanguard", "warden"] else "sword")
	var amat := StandardMaterial3D.new()
	amat.albedo_color = def.color
	amat.emission_enabled = true; amat.emission = def.color; amat.emission_energy_multiplier = 1.6
	amat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_class_aura.material_override = amat
	defenses.cancel_place()
	if announce:
		fx.ring(hero.position, def.color, 2.2)
		fx.sound("ready")
		say("%s  ·  %s" % [def.name, def.title], 1.5)


func swap_hero(idx: int) -> bool:
	if idx == hero_idx or idx < 0 or idx >= Data.HEROES.size() or over:
		return false
	if phase == "combat" and swap_cd > 0.0:
		say("Hero swap ready in %.1fs" % swap_cd, 0.9)
		return false
	if phase == "combat":
		swap_cd = Data.HERO_SWAP_COMBAT_CD
	_apply_hero_class(idx, true)
	return true


func _enter_build_phase(target_wave: int) -> void:
	phase = "build"
	wave = target_wave
	next_plan = Data.wave_plan(wave)
	map.set_active_gates(next_plan, true)
	loot.refill_chests(wave)
	var vacuumed: int = loot.vacuum_all_mana()
	if vacuumed > 0:
		mana += vacuumed
	hp = max_hp
	if wave == 1:
		mana = 160
		say("Build Phase  ·  Grab chests, place defenses (3-6), press G to start Wave 1", 4.5)
	else:
		var bonus := 60 + wave * 15
		mana += bonus
		gold += 40 + wave * 25
		if wave - 1 > best_wave:
			best_wave = wave - 1
		LootScript.save_warband(warband_gear, gold, best_wave)
		if wave == 6 and not victory_shown:
			victory_shown = true
			say("Carpathian Keep Held! Entering Endless Wave %d (+%d Mana)" % [wave, bonus], 4.5)
		else:
			say("Wave %d Cleared! Chests refilled  ·  Press G for Wave %d" % [wave - 1, wave], 3.8)


func start_combat_phase() -> bool:
	if phase != "build" or over:
		return false
	# Auto-sell uncollected ground loot when starting the next wave (classic DD QoL)
	var sold: Dictionary = loot.auto_sell_all_loot()
	if int(sold.count) > 0:
		gold += int(sold.gold)
		mana += int(sold.mana)
	phase = "combat"
	defenses.cancel_place()
	map.set_active_gates(next_plan, false)
	var total: int = enemies.queue_wave(wave, next_plan)
	fx.sound("wave")
	var boss_tag := "  ·  SIEGE CAPTAIN APPROACHING!" if wave % 5 == 0 else ""
	say("Wave %d  ·  %d foes advancing%s" % [wave, total, boss_tag], 3.0)
	return true


func say(text: String, duration: float = 1.6) -> void:
	message = text
	notice = duration


func _input(e: InputEvent) -> void:
	if over:
		if e is InputEventKey and e.pressed and not e.echo:
			if e.keycode == KEY_R:
				restart.emit()
			elif e.keycode == KEY_ESCAPE or e.keycode == KEY_M:
				leave.emit()
		return

	# Let HUD handle button clicks before 3D world click/drag
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if hud != null and hud.handle_click(e.position):
			return

	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			if defenses.placing_id != "":
				defenses.cancel_place()
				return
			if show_gear:
				show_gear = false
				return
			paused = not paused
			return
		if paused:
			if e.keycode == KEY_R:
				restart.emit()
			elif e.keycode == KEY_M:
				leave.emit()
			return

		match e.keycode:
			KEY_F1: swap_hero(0); return
			KEY_F2: swap_hero(1); return
			KEY_F3: swap_hero(2); return
			KEY_F4: swap_hero(3); return
			KEY_G:
				if phase == "build":
					start_combat_phase()
				return
			KEY_V:
				cam_ctrl.toggle_tactical()
				say("Tactical view" if cam_ctrl.tactical else "Over-the-shoulder view", 0.9)
				return
			KEY_C:
				show_gear = not show_gear
				return
			KEY_TAB:
				_cycle_target()
				return
			KEY_3, KEY_4, KEY_5, KEY_6:
				var slot_i: int = int(e.keycode) - int(KEY_3)
				var defs: Array = active_hero_def().defenses
				if slot_i < defs.size():
					var def_id: String = defs[slot_i]
					if defenses.placing_id == def_id:
						defenses.cancel_place()
					else:
						defenses.begin_place(def_id, cam_ctrl.hero_yaw)
						selected_defense = {}
						defenses.set_selected({})
				return
			KEY_B:
				if defenses.placing_id != "":
					defenses.cancel_place()
				else:
					defenses.begin_place(active_hero_def().defenses[0], cam_ctrl.hero_yaw)
				return
			KEY_T:
				_try_repair_selected()
				return
			KEY_U:
				_try_upgrade_selected()
				return
			KEY_BACKSPACE:
				_try_sell_selected()
				return
			KEY_X:
				if not hovered_loot.is_empty():
					_sell_loot(hovered_loot)
				elif not selected_defense.is_empty():
					_try_sell_selected()
				return

		# Blueprint rotation with Q/E while placing
		if defenses.placing_id != "":
			if e.keycode == KEY_Q:
				defenses.rotate_place(PI / 6.0)
				return
			if e.keycode == KEY_E:
				defenses.rotate_place(-PI / 6.0)
				return

		# Interact with nearby ground loot on E (only when not fighting / loot very close & in build phase)
		if e.keycode == KEY_E and phase == "build" and not hovered_loot.is_empty():
			_equip_loot(hovered_loot)
			return

		# Pure WoW Combat Hotbar input
		if respawn_timer <= 0.0:
			_handle_combat_key_down(e.keycode)

	elif e is InputEventKey and not e.pressed:
		if hero_idx == 0:
			if e.keycode == KEY_1:
				hammer.release("light")
			elif e.keycode == KEY_2:
				hammer.release("heavy")

	if paused:
		return

	# Pure WoW mouse handling
	var wheel_for_rotate: bool = String(defenses.placing_id) != ""
	if wheel_for_rotate and e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			defenses.rotate_place(PI / 8.0)
			return
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			defenses.rotate_place(-PI / 8.0)
			return

	var click_kind: String = cam_ctrl.handle_input(e, wheel_for_rotate)
	if click_kind == "lmb_click":
		_handle_world_left_click()
	elif click_kind == "rmb_click":
		if defenses.placing_id != "":
			defenses.cancel_place()


func _handle_combat_key_down(keycode: int) -> void:
	if hero_idx == 0:
		# Vanguard: full Earthshatter hammer combat
		match keycode:
			KEY_1: hammer.press("light")
			KEY_2: hammer.press("heavy")
			KEY_Q: hammer.press("q")
			KEY_E: skills.cast(self, "vault")
			KEY_R: skills.cast(self, "roar")
			KEY_F:
				if skills.ult < 100.0:
					say("Cataclysm  %d / 100" % roundi(skills.ult), 0.7)
				else:
					skills.cast(self, "cataclysm")
			KEY_SHIFT: hammer.press("brace")
			KEY_SPACE: hammer.press("dodge")
	else:
		# Magus, Arbalest, Warden combat skills
		match keycode:
			KEY_1: _cast_alt_skill(0)
			KEY_2: _cast_alt_skill(1)
			KEY_Q: _cast_alt_skill(2)
			KEY_E: _cast_alt_skill(3)
			KEY_R: _cast_alt_skill(4)
			KEY_F: _cast_alt_skill(5)
			KEY_SPACE: _alt_dash()


func _handle_world_left_click() -> void:
	var pt = cam_ctrl.cursor_ground_point(get_viewport())
	if pt == null:
		return
	var p: Vector3 = pt

	# 1) Place blueprint if in Build Mode
	if defenses.placing_id != "":
		defenses.update_ghost(p, map, mana)
		if defenses.place_valid:
			var def: Dictionary = Data.defense_def(defenses.placing_id)
			mana -= int(def.mana)
			var placed_def: Dictionary = defenses.place(
				defenses.placing_id, defenses.place_pos, defenses.place_yaw,
				hero_stats(hero_idx), wave, map, fx
			)
			selected_defense = placed_def
			defenses.set_selected(placed_def)
			# Keep placing same defense if player can still afford another (classic DD build speed!)
			if not defenses.can_place_at(defenses.placing_id, p, map, mana):
				defenses.cancel_place()
		else:
			var def_info: Dictionary = Data.defense_def(defenses.placing_id)
			if mana < int(def_info.mana):
				say("Need %d Mana" % int(def_info.mana), 1.0)
			elif defenses.du_used + int(def_info.du) > Data.MAX_DU:
				say("Defense Unit cap reached (%d/%d)" % [defenses.du_used, Data.MAX_DU], 1.1)
			else:
				say("Cannot build here", 0.9)
		return

	# 2) Click Keep Reliquary in Build Phase to start wave
	if phase == "build" and p.distance_to(MapScript.RELIQUARY_POS) < 2.8:
		start_combat_phase()
		return

	# 3) Click Mana Chest to open it
	var chest: Dictionary = loot.pick_chest(p, 2.2)
	if not chest.is_empty():
		var gained: int = loot.open_chest(chest, fx)
		mana += gained
		return

	# 4) Click Ground Loot to equip immediately
	var drop: Dictionary = loot.pick_loot(p, 2.0)
	if not drop.is_empty():
		_equip_loot(drop)
		return

	# 5) Click Placed Defense to inspect (Repair/Upgrade/Sell)
	var d: Dictionary = defenses.pick_at(p, 2.4)
	if not d.is_empty():
		selected_defense = d
		defenses.set_selected(d)
		selected_mob = {}
		return

	# 6) Click Enemy to target (WoW target ring)
	var best_mob: Dictionary = {}
	var best_dist := 2.4
	for mob in enemies.mobs:
		if float(mob.hp) > 0.0:
			var dist := p.distance_to(mob.pos)
			if dist < best_dist:
				best_dist = dist
				best_mob = mob
	if not best_mob.is_empty():
		selected_mob = best_mob
		selected_defense = {}
		defenses.set_selected({})
		return

	# Empty ground clears defense selection
	selected_defense = {}
	defenses.set_selected({})


func _cycle_target() -> void:
	var best: Dictionary = {}
	var best_score := INF
	var fwd: Vector3 = cam_ctrl.forward()
	for mob in enemies.mobs:
		if float(mob.hp) <= 0.0:
			continue
		if not selected_mob.is_empty() and mob.id == selected_mob.id and enemies.mobs.size() > 1:
			continue
		var diff: Vector3 = mob.pos - hero.position
		var dist := diff.length()
		if dist > 26.0:
			continue
		var front_bonus := -6.0 if diff.normalized().dot(fwd) > 0.25 else 0.0
		var score := dist + front_bonus
		if score < best_score:
			best_score = score
			best = mob
	if not best.is_empty():
		selected_mob = best
		fx.sound("click")


func _try_repair_selected() -> void:
	if selected_defense.is_empty():
		# Convenience: repair nearest damaged defense within 5m
		selected_defense = _nearest_defense(5.5, true)
		defenses.set_selected(selected_defense)
	if selected_defense.is_empty():
		return
	var cost: int = defenses.repair_cost(selected_defense)
	if cost <= 0:
		say("Defense already at full health", 0.9)
		return
	if mana < cost:
		say("Need %d Mana to repair" % cost, 1.0)
		return
	mana -= defenses.repair(selected_defense, mana, fx)
	say("Repaired %s (-%d Mana)" % [selected_defense.name, cost], 1.1)


func _try_upgrade_selected() -> void:
	if selected_defense.is_empty():
		selected_defense = _nearest_defense(5.5, false)
		defenses.set_selected(selected_defense)
	if selected_defense.is_empty():
		return
	if int(selected_defense.tier) >= 5:
		say("Already max Tier 5", 1.0)
		return
	var cost := Data.upgrade_cost(selected_defense.def_id, int(selected_defense.tier))
	if mana < cost:
		say("Need %d Mana to upgrade" % cost, 1.0)
		return
	mana -= defenses.upgrade(selected_defense, mana, fx)
	say("%s upgraded to Tier %d!" % [selected_defense.name, int(selected_defense.tier)], 1.3)


func _try_sell_selected() -> void:
	if selected_defense.is_empty():
		return
	var d_name: String = selected_defense.name
	var refund: int = defenses.sell(selected_defense, wave, phase == "build", fx)
	mana += refund
	selected_defense = {}
	defenses.set_selected({})
	say("Sold %s (+%d Mana)" % [d_name, refund], 1.2)


func _nearest_defense(max_dist: float, damaged_only: bool) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for d in defenses.placed:
		if damaged_only and float(d.hp) >= float(d.max_hp) - 0.5:
			continue
		var dist: float = hero.position.distance_to(d.pos)
		if dist < best_d:
			best_d = dist
			best = d
	return best


func _equip_loot(drop: Dictionary) -> void:
	var item: Dictionary = drop.item
	var slot: String = item.slot
	var old = warband_gear[hero_idx].get(slot, null)
	if old is Dictionary:
		gold += int(old.gold)
	warband_gear[hero_idx][slot] = item
	loot.remove_loot(drop)
	hovered_loot = {}
	_apply_hero_class(hero_idx, false)
	fx.sound("loot")
	say("Equipped %s on %s" % [item.name, active_hero_def().name], 1.6)
	LootScript.save_warband(warband_gear, gold, best_wave)


func _sell_loot(drop: Dictionary) -> void:
	var item: Dictionary = drop.item
	gold += int(item.gold)
	mana += int(item.mana_value)
	loot.remove_loot(drop)
	hovered_loot = {}
	fx.sound("click")
	say("Sold %s (+%d Gold, +%d Mana)" % [item.name, int(item.gold), int(item.mana_value)], 1.3)


func _physics_process(dt: float) -> void:
	if paused or over:
		return
	elapsed += dt
	notice = maxf(0.0, notice - dt)
	immunity = maxf(0.0, immunity - dt)
	swap_cd = maxf(0.0, swap_cd - dt)
	hero_buff_timer = maxf(0.0, hero_buff_timer - dt)
	alt_attack_anim = maxf(0.0, alt_attack_anim - dt * 2.8)
	for i in alt_cds.size():
		alt_cds[i] = maxf(0.0, alt_cds[i] - dt)

	# Keep selected defense / target valid
	if not selected_defense.is_empty() and not defenses.placed.has(selected_defense):
		selected_defense = {}
		defenses.set_selected({})
	if not selected_mob.is_empty() and (float(selected_mob.hp) <= 0.0 or not enemies.mobs.has(selected_mob)):
		selected_mob = {}

	# Compute pure-WoW aim direction (facing direction, soft-snapped to active Tab-target if in front)
	aim = cam_ctrl.forward()
	if not selected_mob.is_empty():
		var to_t: Vector3 = selected_mob.pos - hero.position
		to_t.y = 0.0
		if to_t.length() > 0.2 and to_t.length() < 22.0 and to_t.normalized().dot(aim) > 0.25:
			aim = to_t.normalized()

	# Hero respawn or active movement/combat
	if respawn_timer > 0.0:
		respawn_timer -= dt
		if respawn_timer <= 0.0:
			hp = max_hp
			hero.position = MapScript.HERO_SPAWN
			hero.show()
			immunity = 2.0
			fx.ring(hero.position, active_hero_def().color, 2.4)
	else:
		var move_vec: Vector3 = cam_ctrl.movement_vector()
		if hero_idx == 0:
			hammer.movement = move_vec
			skills.tick(self, dt)
			if not skills.airborne:
				hammer.tick(self, dt)
			hero.position = map.clamp_move(hero.position, hero.position, 0.52)
		else:
			var st := hero_stats(hero_idx)
			var spd := (float(active_hero_def().speed) + float(st.haste) * 0.07) * (1.35 if hero_buff_timer > 0.0 else 1.0)
			if move_vec.length_squared() > 0.001:
				move_by(move_vec * spd * dt, false)
			hero.rotation.y = cam_ctrl.hero_yaw
			# Auto-fire primary while holding key 1 for ranged/warden classes
			if Input.is_key_pressed(KEY_1) and alt_cds[0] <= 0.0:
				_cast_alt_skill(0)

	_update_faults(dt)
	_tick_hero_projectiles(dt)
	defenses.tick(self, dt)
	enemies.tick(self, dt)

	var got_mana: int = loot.tick(hero.position, dt, phase == "build", fx)
	if got_mana > 0:
		mana += got_mana
	hovered_loot = loot.nearest_loot(hero.position, 3.0)

	# Check Combat -> Build wave transition
	if phase == "combat" and enemies.remaining_count() == 0:
		_enter_build_phase(wave + 1)

	if reliquary_hp <= 0.0 and not over:
		over = true
		say("The Keep Reliquary has fallen!", 5.0)
		fx.sound("fall")


func _process(dt: float) -> void:
	if paused:
		return
	cam_ctrl.shake = maxf(cam_ctrl.shake, shake)
	shake = 0.0
	cam_ctrl.update(hero.position, dt)

	# Update placement blueprint under cursor
	if defenses.placing_id != "":
		var pt = cam_ctrl.cursor_ground_point(get_viewport())
		if pt != null:
			defenses.update_ghost(pt, map, mana)

	# Target ring sync
	if not selected_mob.is_empty() and float(selected_mob.hp) > 0.0:
		_target_ring.visible = true
		_target_ring.position = Vector3(selected_mob.pos.x, 0.12, selected_mob.pos.z)
		var r := maxf(0.85, float(selected_mob.radius) * 1.45)
		_target_ring.scale = Vector3(r, 1.0, r)
	else:
		_target_ring.visible = false

	# Hero visual pose
	if respawn_timer <= 0.0:
		if hero_idx == 0:
			if skills.airborne:
				art.pose(hero, dt, true, "overhead", 0.35, hammer.charge / 0.85)
			elif hammer.freeze <= 0.0:
				hammer.pose(self, dt)
		else:
			hero.animate(dt, cam_ctrl.movement_vector().length_squared() > 0.01, alt_attack_anim)

	models.sync(enemies.swarm_list(), elapsed)
	if hud != null:
		hud.queue_redraw()


# --- Vanguard Hammer / Earthshatter Adapter Methods ---

func move_by(v: Vector3, shove: bool) -> void:
	var p: Vector3 = hero.position
	for mob in enemies.mobs:
		if float(mob.hp) <= 0.0 or p.distance_squared_to(mob.pos) > 2.25:
			continue
		var d: Vector3 = p.direction_to(mob.pos)
		if shove and mob.kind in ["imp", "wolf", "archer"]:
			mob.vel = d * 5.5
			mob.stun = maxf(float(mob.stun), 0.14)
	v.y = 0.0
	hero.position = map.clamp_move(p, p + v, 0.5)


func heavy(mob: Dictionary) -> bool:
	return mob.kind in ["elite", "boar", "boss"]


func pulse(radius: float) -> void:
	fx.ring(hero.position, GOLD, radius)
	for mob in enemies.mobs:
		if mob.pos.distance_to(hero.position) < radius and mob.kind not in ["boar", "boss"]:
			mob.stun = maxf(float(mob.stun), 0.7)


func upheaval() -> void:
	var p: Vector3 = hero.position
	art.swing(p, aim, "upheaval", 7.5)
	fx.sound("smash")
	for mob in enemies.mobs:
		var diff: Vector3 = mob.pos - p
		if diff.length() < 7.8 and diff.normalized().dot(aim) > 0.25 and not heavy(mob):
			var dest: Vector3 = p + aim * clampf(diff.dot(aim), 1.6, 3.8)
			for f in faults:
				var cand := Geometry3D.get_closest_point_to_segment(mob.pos, f.a, f.b)
				if cand.distance_to(mob.pos) < 3.4:
					dest = cand
			mob.vel = mob.pos.direction_to(dest) * minf(13.0, sqrt(38.0 * mob.pos.distance_to(dest)))
			mob.stun = maxf(float(mob.stun), 0.65)


func attack_frame(first: bool) -> void:
	var h = hammer
	var a: String = h.action
	var p: Vector3 = hero.position
	var dir: Vector3 = h.facing
	var st := hero_stats(0)
	var dmg_scale := (1.0 + float(st.might) * 0.045) * (1.35 if hero_buff_timer > 0.0 else 1.0)
	var width := 1.25 if h.momentum < 75.0 else 1.5
	if first:
		art.swing(p, dir, a, h.reach)
		fx.sound(a if a != "drive" else "hit")
		if a == "overhead" or (a == "sunder" and h.tier == 1):
			place_fault(p, dir)
		elif a == "sunder" and h.tier >= 2:
			ignite(p, dir, h.reach, h.tier == 3)
			if h.perfect:
				say("Perfect Sunder!", 0.9)
	for mob in enemies.mobs.duplicate():
		if float(mob.hp) <= 0.0 or h.contacts.has(mob.id):
			continue
		var d: Vector3 = mob.pos - p
		d.y = 0.0
		var along := d.dot(dir)
		var side := absf(d.cross(dir).y)
		var dist := d.length()
		var ang := d.normalized().dot(dir) if dist > 0.01 else 1.0
		var inside := dist <= 1.35
		var tags: Array = ["melee"]
		var force := 3.5
		var amount := 36.0
		match a:
			"cleave", "sweep":
				var arc := (72.0 if a == "cleave" else 82.0) + (10.0 if h.momentum >= 75.0 else 0.0)
				inside = inside or (dist < h.reach + float(mob.radius) * 0.5 and ang >= cos(deg_to_rad(arc)))
				amount = 36.0 if a == "cleave" else 38.0
			"drive":
				inside = inside or (along > 0.0 and along < h.reach and side < 1.7)
				amount = 48.0
				force = 7.0
			"overhead":
				inside = inside or (along > 0.0 and along <= 5.6 and side < width) or (d - dir * 5.5).length() < 2.8
				tags.append("heavy")
				amount = 92.0
				force = 11.0
			"sunder":
				inside = inside or (dist < h.reach and ang > 0.72)
				amount = [85.0, 190.0, 275.0, 420.0][h.tier] if not h.empowered else 620.0
				force = 7.0 + h.tier * 4.0
				if h.tier > 0:
					tags.append_array(["charged", "heavy"])
				if h.empowered:
					tags.append("empowered")
				if h.tier == 3:
					tags.append("full")
		if not inside:
			continue
		if h.contacts.is_empty():
			if a == "sunder" and h.empowered:
				h.refund()
			elif a != "sunder":
				h.gain(12.0 if a == "overhead" else 7.0)
			elif h.tier == 0:
				h.gain(1.5)
		h.contacts[mob.id] = true
		if h.contacts.size() <= 6 and a != "sunder":
			h.gain(1.5)
		var knock := dir * force * (1.25 if h.momentum >= 75.0 else 1.0)
		if heavy(mob):
			knock = Vector3.ZERO if mob.kind in ["boar", "boss"] else knock * 0.25
		elif a == "overhead":
			knock.y = 4.2
		hit_mob(mob, amount * dmg_scale, tags, knock)


func place_fault(p: Vector3, dir: Vector3) -> void:
	if faults.size() >= 4:
		faults.pop_front().node.queue_free()
	var end := p + dir * 6.5
	end.x = clampf(end.x, MapScript.MAP_MIN_X + 1.0, MapScript.MAP_MAX_X - 1.0)
	end.z = clampf(end.z, MapScript.MAP_MIN_Z + 1.0, MapScript.MAP_MAX_Z - 1.0)
	if p.distance_to(end) < 0.3:
		return
	faults.append({"a": p, "b": end, "expires": elapsed + 6.5, "due": INF, "node": art.fault(p, end, rune)})


func _near_seg(p: Vector3, f: Dictionary) -> float:
	return p.distance_to(Geometry3D.get_closest_point_to_segment(p, f.a, f.b))


func ignite(p: Vector3, dir: Vector3, reach: float, cascade: bool) -> void:
	var queue: Array = []
	for f in faults:
		if f.due != INF:
			continue
		for i in 15:
			var d: Vector3 = (f.a as Vector3).lerp(f.b, i / 14.0) - p
			if d.length() < reach and (d.length() < 0.6 or d.normalized().dot(dir) >= 0.72):
				f.due = elapsed
				queue.append(f)
				break
	if not cascade or queue.is_empty():
		return
	queue.sort_custom(func(a, b): return _near_seg(p, a) < _near_seg(p, b))
	var idx := 0
	while idx < queue.size():
		var f: Dictionary = queue[idx]
		f.due = elapsed + idx * 0.08
		for n in faults:
			if n.due != INF:
				continue
			var ends := Geometry3D.get_closest_points_between_segments(f.a, f.b, n.a, n.b)
			if ends[0].distance_to(ends[1]) <= 2.8:
				n.due = elapsed
				queue.append(n)
		idx += 1


func detonate(f: Dictionary, ultimate: bool = false) -> void:
	art.erupt(f.a, f.b, rune)
	fx.sound("quake")
	shake = maxf(shake, 0.16)
	var st := hero_stats(0)
	var dmg := 215.0 * (1.0 + float(st.focus) * 0.04)
	for mob in enemies.mobs.duplicate():
		if float(mob.hp) <= 0.0 or _near_seg(mob.pos, f) > 2.5 + float(mob.radius):
			continue
		var knock: Vector3 = (f.a as Vector3).direction_to(mob.pos) * 7.0 + Vector3.UP * 4.5
		if heavy(mob):
			knock = Vector3.ZERO
		var tags: Array = ["ground", "detonation", "heavy"]
		if ultimate:
			tags.append("ultimate")
		# Cross-class synergy: detonating a shocked enemy chains lightning!
		if float(mob.shock) > 0.0:
			for other in enemies.mobs.duplicate():
				if other != mob and float(other.hp) > 0.0 and other.pos.distance_to(mob.pos) < 4.5:
					art.arc(mob.pos + Vector3.UP, other.pos + Vector3.UP)
					hit_mob(other, dmg * 0.45, ["shock", "synergy"], Vector3.ZERO)
		hit_mob(mob, dmg, tags, knock)


func _update_faults(dt: float) -> void:
	socket_tick -= dt
	var tick := socket_tick <= 0.0
	if tick:
		socket_tick = 0.22
	if tick and rune == 1:
		for i in faults.size():
			for j in range(i):
				var a: Vector3 = (faults[i].a as Vector3).lerp(faults[i].b, 0.5)
				var b: Vector3 = (faults[j].a as Vector3).lerp(faults[j].b, 0.5)
				if a.distance_to(b) < 0.3 or a.distance_to(b) > 16.0:
					continue
				art.arc(a + Vector3.UP * 0.5, b + Vector3.UP * 0.5)
				for mob in enemies.mobs:
					if mob.pos.distance_to(Geometry3D.get_closest_point_to_segment(mob.pos, a, b)) < 1.7:
						mob.shock = maxf(float(mob.shock), 2.5)
	for f in faults.duplicate():
		if f.due <= elapsed or f.expires <= elapsed:
			faults.erase(f)
			if f.node != null and is_instance_valid(f.node):
				f.node.queue_free()
			if f.due <= elapsed:
				detonate(f)
		elif tick:
			for mob in enemies.mobs:
				if _near_seg(mob.pos, f) < 0.9:
					mob.slow = maxf(float(mob.slow), 0.35)


# --- Magus / Arbalest / Warden Combat Kits ---

func _alt_dash() -> void:
	if alt_cds[3] > 0.0 and hero_idx == 2:
		return
	var dir: Vector3 = cam_ctrl.movement_vector()
	if dir.length_squared() < 0.01:
		dir = aim
	move_by(dir * 5.2, true)
	immunity = maxf(immunity, 0.35)
	fx.burst(hero.position + Vector3.UP * 0.5, active_hero_def().color, 12, 5.0)
	fx.sound("dash")


func _cast_alt_skill(slot: int) -> void:
	if alt_cds[slot] > 0.0:
		return
	var def := active_hero_def()
	var st := hero_stats(hero_idx)
	var might_mul := (1.0 + float(st.might) * 0.048) * (1.35 if hero_buff_timer > 0.0 else 1.0)
	var focus_mul := 1.0 + float(st.focus) * 0.048
	var haste_div := (1.0 + float(st.haste) * 0.025) * (1.35 if hero_buff_timer > 0.0 else 1.0)
	var p: Vector3 = hero.position
	var dir: Vector3 = aim
	hero.rotation.y = atan2(-dir.x, -dir.z)
	alt_attack_anim = 1.0

	match def.id:
		"magus":
			match slot:
				0:
					alt_cds[0] = 0.34 / haste_div
					_spawn_hero_proj(p + Vector3.UP * 1.2, dir * 28.0, 52.0 * might_mul, Color("66c8ff"), 1, 0.0)
					fx.sound("click")
				1:
					alt_cds[1] = 2.8 / haste_div
					_spawn_hero_proj(p + Vector3.UP * 1.2, dir * 34.0, 145.0 * focus_mul, Color("c47aff"), 6, 0.0)
					fx.sound("sunder")
				2:
					alt_cds[2] = 5.5
					fx.ring(p, Color("84d2ff"), 6.2)
					fx.sound("roar")
					for mob in enemies.mobs.duplicate():
						if mob.pos.distance_to(p) <= 6.2:
							var away: Vector3 = (mob.pos - p).normalized() * 10.0 + Vector3.UP * 3.0
							hit_mob(mob, 65.0 * focus_mul, ["magic"], away if not heavy(mob) else Vector3.ZERO)
				3:
					alt_cds[3] = 4.5
					move_by(dir * 7.5, false)
					fx.ring(hero.position, Color("9d5ce6"), 2.4)
					fx.sound("vault")
				4:
					alt_cds[4] = 9.0
					var n: int = defenses.buff_nearby(p, 11.0, 6.0, 0.25)
					fx.ring(p, Color("6ce0ff"), 11.0)
					fx.sound("ready")
					say("Overcharge  ·  %d defenses boosted & repaired" % n, 1.4)
				5:
					alt_cds[5] = 14.0
					var center := p + dir * 7.5
					fx.ring(center, Color("ff7838"), 6.5)
					fx.burst(center + Vector3.UP, Color("ff8030"), 34, 11.0)
					fx.sound("quake")
					for mob in enemies.mobs.duplicate():
						if mob.pos.distance_to(center) <= 6.5:
							hit_mob(mob, 260.0 * focus_mul, ["magic", "fire", "heavy"], Vector3.UP * 5.0)
		"arbalest":
			match slot:
				0:
					alt_cds[0] = 0.20 / haste_div
					_spawn_hero_proj(p + Vector3.UP * 1.15, dir * 34.0, 42.0 * might_mul, Color("ffd166"), 1, 0.0)
					fx.sound("hit")
				1:
					alt_cds[1] = 2.6 / haste_div
					_spawn_hero_proj(p + Vector3.UP * 1.15, dir * 40.0, 155.0 * might_mul, Color("ff9e42"), 5, 0.0)
					fx.sound("smash")
				2:
					alt_cds[2] = 4.5
					for ang in [-0.34, -0.17, 0.0, 0.17, 0.34]:
						_spawn_hero_proj(p + Vector3.UP * 1.15, dir.rotated(Vector3.UP, ang) * 32.0, 62.0 * might_mul, Color("74f094"), 2, 0.0)
					fx.sound("cleave")
				3:
					alt_cds[3] = 4.5
					move_by(-dir * 5.8, false)
					fx.ring(p, Color("b8986b"), 3.6)
					fx.sound("dash")
					for mob in enemies.mobs.duplicate():
						if mob.pos.distance_to(p) <= 3.6:
							mob.slow = maxf(float(mob.slow), 3.0)
							hit_mob(mob, 55.0 * focus_mul, ["trap"], Vector3.ZERO)
				4:
					alt_cds[4] = 8.0
					var zone := p + dir * 7.0
					fx.ring(zone, Color("ff5c5c"), 6.5)
					fx.sound("lock")
					for mob in enemies.mobs:
						if mob.pos.distance_to(zone) <= 6.5:
							mob.marked = maxf(float(mob.marked), 7.0)
					say("Hunter's Mark  ·  +35% damage taken", 1.2)
				5:
					alt_cds[5] = 13.0
					var zone := p + dir * 8.0
					fx.ring(zone, Color("ffd166"), 6.2)
					fx.burst(zone + Vector3.UP * 1.2, Color("ffd166"), 28, 8.0)
					fx.sound("quake")
					for mob in enemies.mobs.duplicate():
						if mob.pos.distance_to(zone) <= 6.2:
							hit_mob(mob, 230.0 * might_mul, ["ranged", "heavy"], Vector3.ZERO)
		"warden":
			match slot:
				0:
					alt_cds[0] = 0.36 / haste_div
					fx.ring(p + dir * 2.0, Color("ffe07a"), 2.6)
					fx.sound("sweep")
					_spawn_hero_proj(p + Vector3.UP * 1.1, dir * 22.0, 48.0 * might_mul, Color("9df2ff"), 2, 0.0)
					for mob in enemies.mobs.duplicate():
						if mob.pos.distance_to(p) <= 3.8 and (mob.pos - p).normalized().dot(dir) > 0.2:
							hit_mob(mob, 56.0 * might_mul, ["melee"], dir * 4.0)
				1:
					alt_cds[1] = 3.2 / haste_div
					_spawn_hero_proj(p + Vector3.UP * 1.1, dir * 32.0, 140.0 * focus_mul, Color("ffd966"), 5, 0.0)
					fx.sound("overhead")
				2:
					alt_cds[2] = 5.0
					fx.ring(p, Color("ffd966"), 5.2)
					fx.sound("smash")
					for mob in enemies.mobs.duplicate():
						if mob.pos.distance_to(p) <= 5.2:
							mob.stun = maxf(float(mob.stun), 1.2)
							hit_mob(mob, 90.0 * might_mul, ["melee", "heavy"], (mob.pos - p).normalized() * 6.0)
				3:
					alt_cds[3] = 10.0
					hero_buff_timer = 8.0
					hp = minf(max_hp, hp + max_hp * 0.25)
					fx.ring(p, Color("ffd966"), 4.2)
					fx.sound("roar")
					say("Hero Banner  ·  +35% Speed & Damage (8s)", 1.5)
				4:
					alt_cds[4] = 11.0
					var n: int = defenses.buff_nearby(p, 13.0, 8.0, 0.15)
					fx.ring(p, Color("9df2ff"), 13.0)
					fx.sound("ready")
					say("Tower Hymn  ·  %d defenses supercharged (8s)" % n, 1.5)
				5:
					alt_cds[5] = 14.0
					hp = minf(max_hp, hp + max_hp * 0.45)
					fx.ring(p, Color("ffe994"), 8.0)
					fx.sound("quake")
					for mob in enemies.mobs.duplicate():
						if mob.pos.distance_to(p) <= 8.0:
							mob.stun = maxf(float(mob.stun), 1.6)
							hit_mob(mob, 210.0 * focus_mul, ["magic", "heavy"], (mob.pos - p).normalized() * 8.0)


func _spawn_hero_proj(pos: Vector3, vel: Vector3, dmg: float, col: Color, pierce: int, aoe: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.24; sm.height = 0.48
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	hero_projectiles.append({
		"pos": pos, "vel": vel, "dmg": dmg, "col": col, "pierce": pierce, "aoe": aoe,
		"hit_ids": {}, "life": 0.95, "node": mi,
	})


func _tick_hero_projectiles(dt: float) -> void:
	for p in hero_projectiles.duplicate():
		p.life = float(p.life) - dt
		p.pos += (p.vel as Vector3) * dt
		p.node.position = p.pos
		var flat := Vector3(p.pos.x, 0.0, p.pos.z)
		var done: bool = float(p.life) <= 0.0 or not map.is_walkable(flat, 0.1)
		if not done:
			for mob in enemies.mobs.duplicate():
				if float(mob.hp) <= 0.0 or p.hit_ids.has(mob.id):
					continue
				if flat.distance_to(mob.pos) <= float(mob.radius) + 0.72:
					p.hit_ids[mob.id] = true
					hit_mob(mob, float(p.dmg), ["ranged"], Vector3.ZERO)
					p.pierce = int(p.pierce) - 1
					if int(p.pierce) <= 0:
						done = true
						break
		if done:
			if p.node != null and is_instance_valid(p.node):
				p.node.queue_free()
			hero_projectiles.erase(p)


# --- Damage, Posture, Reliquary & Loot Hooks ---

# Adapter name expected by earth_skills.gd
func hit(mob: Dictionary, amount: float, tags: Array, knock: Vector3, _depth: int = 0) -> void:
	hit_mob(mob, amount, tags, knock)


func hit_mob(mob: Dictionary, amount: float, tags: Array, knock: Vector3, source_def: Dictionary = {}) -> void:
	if float(mob.hp) <= 0.0:
		return
	var dmg := amount
	if float(mob.brittle) > 0.0:
		dmg *= 1.25
	if float(mob.marked) > 0.0:
		dmg *= 1.35
	if float(mob.stun) > 0.0 and heavy(mob):
		dmg *= 1.35
	if "wall_splat" in tags:
		mob.stun = maxf(float(mob.stun), 1.5)
	if knock != Vector3.ZERO:
		mob.vel = knock

	mob.hp = float(mob.hp) - dmg
	if not source_def.is_empty():
		source_def.total_dmg = float(source_def.total_dmg) + dmg

	# Posture breaks on Elites / Boars / Boss
	if heavy(mob):
		var p_dmg := (130.0 if "heavy" in tags else 16.0) * (1.25 if float(mob.brittle) > 0.0 else 1.0)
		mob.posture = float(mob.posture) - p_dmg
		if float(mob.posture) <= 0.0 or "wall_splat" in tags:
			mob.posture = float(mob.max_posture)
			mob.stun = maxf(float(mob.stun), 2.1)
			mob.wind = 0.0
			if hero_idx == 0:
				hammer.refund()
			say("Armor Shattered!", 0.9)
		if "melee" in tags or "detonation" in tags:
			var hs := 0.075
			mob.freeze = hs
			if hero_idx == 0 and hs > hammer.hitstop:
				hammer.freeze += hs - hammer.hitstop
				hammer.hitstop = hs
				shake = maxf(shake, 0.14)

	if "defense" not in tags or dmg >= 60.0:
		var num_col := GOLD if "heavy" in tags or "detonation" in tags else (Color("88dcff") if "defense" in tags else Color.WHITE)
		fx.number(mob.pos + Vector3.UP * 1.6, str(roundi(dmg)), num_col)

	if float(mob.hp) <= 0.0:
		_on_mob_killed(mob, tags, source_def)


func _on_mob_killed(mob: Dictionary, tags: Array, source_def: Dictionary) -> void:
	kills += 1
	if not source_def.is_empty():
		source_def.kills = int(source_def.kills) + 1
	if "ultimate" not in tags:
		skills.earn(12.0 if heavy(mob) else 2.2)
	if heavy(mob) and hero_idx == 0:
		hammer.refund()

	# Drop Mana Gem + chance for physical Ground Loot (guaranteed Epic+ from Boss!)
	loot.spawn_mana_gem(mob.pos, int(mob.mana))
	if mob.kind == "boss":
		loot.spawn_loot_drop(mob.pos, wave, 3, fx)
		loot.spawn_loot_drop(mob.pos + Vector3(1.5, 0, 0), wave, 2, fx)
		say("Siege Captain Slain!", 2.5)
	elif mob.kind in ["elite", "boar"] and _rng.randf() < 0.42:
		loot.spawn_loot_drop(mob.pos, wave, 1, fx)
	elif _rng.randf() < 0.06:
		loot.spawn_loot_drop(mob.pos, wave, 0, fx)

	if mob.kind in ["imp", "wolf", "elite"] and enemies.fallen.size() < 28:
		var body := mob.duplicate()
		body.fallen = true
		body.hp = 1.0
		body.vel = (mob.pos - hero.position).normalized() * 6.5 + Vector3.UP * 6.5
		enemies.fallen.append(body)
	fx.burst(mob.pos + Vector3.UP * 0.6, Color("d96245"), 6, 6.0)
	enemies.remove_dead(mob)


func hurt_hero(_mob, amount: float, heavy_hit: bool) -> void:
	if respawn_timer > 0.0:
		return
	var scale: float = float(hammer.defend(self)) if hero_idx == 0 else 1.0
	if immunity > 0.0 or scale == 0.0:
		return
	var dmg := roundf(amount * scale)
	hp = maxf(0.0, hp - dmg)
	immunity = 0.38
	if hero_idx == 0:
		hammer.pause_gain = 0.3
		if heavy_hit and scale == 1.0:
			hammer.momentum = maxf(0.0, hammer.momentum - 20.0)
	fx.number(hero.position + Vector3.UP * 2.0, "-%d" % roundi(dmg), Color("ff5c54"))
	shake = maxf(shake, 0.12)
	if hp <= 0.0:
		respawn_timer = Data.HERO_RESPAWN_TIME
		hero.hide()
		fx.sound("fall")
		say("Hero fallen  ·  Returning in %.0fs" % respawn_timer, 2.2)


func damage_reliquary(amount: float) -> void:
	reliquary_hp = maxf(0.0, reliquary_hp - amount)
	fx.burst(MapScript.RELIQUARY_POS + Vector3.UP * 2.5, Color("ff5c54"), 10, 6.0)
	shake = maxf(shake, 0.14)
	if int(reliquary_hp) % 200 < int(amount) + 1:
		say("The Keep Reliquary is under attack!", 1.8)
