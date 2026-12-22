extends Node3D

# Autonomous Dungeon Defenders defense system:
# - All 16 medieval defenses (blockades, turrets, traps, sacred auras)
# - Live 3D placement blueprint ghost with range/cone preview
# - Autonomous targeting, projectiles, beams, burning/poison pools
# - Repair, Upgrade (Tier 1 to 5), and Sell with mana/DU refund

const Data = preload("res://dd_data.gd")
const Fort = preload("res://fort.gd")

var placed: Array[Dictionary] = []
var projectiles: Array[Dictionary] = []
var puddles: Array[Dictionary] = []
var du_used: int = 0
var _next_id: int = 1
var _time: float = 0.0

# Blueprint preview state
var placing_id: String = ""
var place_pos: Vector3 = Vector3.ZERO
var place_yaw: float = 0.0
var place_valid: bool = false
var _ghost_root: Node3D
var _ghost_mesh: Node3D
var _ghost_ring: MeshInstance3D
var _ghost_cone: MeshInstance3D
var _ghost_mat_ok: StandardMaterial3D
var _ghost_mat_bad: StandardMaterial3D
var _select_ring: MeshInstance3D


func _ready() -> void:
	_ghost_mat_ok = StandardMaterial3D.new()
	_ghost_mat_ok.albedo_color = Color(0.32, 0.88, 0.56, 0.45)
	_ghost_mat_ok.emission_enabled = true
	_ghost_mat_ok.emission = Color("3ee082")
	_ghost_mat_ok.emission_energy_multiplier = 0.9
	_ghost_mat_ok.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat_ok.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_ghost_mat_bad = StandardMaterial3D.new()
	_ghost_mat_bad.albedo_color = Color(0.95, 0.28, 0.26, 0.48)
	_ghost_mat_bad.emission_enabled = true
	_ghost_mat_bad.emission = Color("ff4438")
	_ghost_mat_bad.emission_energy_multiplier = 0.9
	_ghost_mat_bad.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat_bad.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_ghost_root = Node3D.new()
	_ghost_root.visible = false
	add_child(_ghost_root)

	_select_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.45; tm.outer_radius = 1.62; tm.rings = 28; tm.ring_segments = 6
	_select_ring.mesh = tm
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color("ffd56e")
	smat.emission_enabled = true
	smat.emission = Color("ffd56e")
	smat.emission_energy_multiplier = 1.8
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_select_ring.material_override = smat
	_select_ring.position.y = 0.14
	_select_ring.visible = false
	add_child(_select_ring)


func begin_place(def_id: String, initial_yaw: float) -> void:
	placing_id = def_id
	place_yaw = initial_yaw
	_rebuild_ghost()
	_ghost_root.visible = true


func cancel_place() -> void:
	placing_id = ""
	if _ghost_root != null:
		_ghost_root.visible = false


func rotate_place(delta_rad: float) -> void:
	place_yaw = wrapf(place_yaw + delta_rad, -PI, PI)


func update_ghost(pos: Vector3, map, mana: int) -> void:
	if placing_id == "":
		return
	place_pos = Vector3(pos.x, 0.0, pos.z)
	var def: Dictionary = Data.defense_def(placing_id)
	place_valid = can_place_at(placing_id, place_pos, map, mana)
	_ghost_root.position = place_pos
	_ghost_root.rotation.y = place_yaw
	var mat := _ghost_mat_ok if place_valid else _ghost_mat_bad
	if _ghost_mesh != null:
		for mi in _ghost_mesh.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = mat
	if _ghost_ring != null:
		var rmat := _ghost_ring.material_override as StandardMaterial3D
		if rmat != null:
			rmat.albedo_color = Color(0.32, 0.92, 0.62, 0.55) if place_valid else Color(0.98, 0.3, 0.25, 0.55)
			rmat.emission = Color("3ee082") if place_valid else Color("ff4438")
	if _ghost_cone != null:
		_ghost_cone.visible = float(def.arc) < 350.0


func can_place_at(def_id: String, pos: Vector3, map, mana: int) -> bool:
	var def: Dictionary = Data.defense_def(def_id)
	if mana < int(def.mana):
		return false
	if du_used + int(def.du) > Data.MAX_DU:
		return false
	var r: float = float(def.radius)
	if not map.is_buildable(pos, r):
		return false
	for d in placed:
		var min_dist: float = float(d.radius) + r - (0.5 if def.kind in ["trap", "aura"] or d.kind in ["trap", "aura"] else 0.1)
		if pos.distance_to(d.pos) < maxf(1.2, min_dist):
			return false
	return true


func place(def_id: String, pos: Vector3, yaw: float, builder_stats: Dictionary, wave: int, map, fx) -> Dictionary:
	var def: Dictionary = Data.defense_def(def_id)
	var fort_mult := 1.0 + float(builder_stats.get("fort", 10)) * 0.045
	var pwr_mult := 1.0 + float(builder_stats.get("power", 10)) * 0.055
	var cad_mult := 1.0 + float(builder_stats.get("cadence", 10)) * 0.025
	var rch_mult := 1.0 + float(builder_stats.get("reach", 10)) * 0.022

	var max_hp := roundf(float(def.hp) * fort_mult)
	var d := {
		"id": _next_id,
		"def_id": def_id,
		"name": String(def.name),
		"kind": String(def.kind),
		"pos": Vector3(pos.x, 0.0, pos.z),
		"yaw": yaw,
		"du": int(def.du),
		"mana_spent": int(def.mana),
		"placed_wave": wave,
		"tier": 1,
		"hp": max_hp,
		"max_hp": max_hp,
		"base_hp": max_hp,
		"dmg": float(def.dmg) * pwr_mult,
		"base_dmg": float(def.dmg) * pwr_mult,
		"rate": maxf(0.18, float(def.rate) / cad_mult),
		"base_rate": maxf(0.18, float(def.rate) / cad_mult),
		"range": float(def.range) * rch_mult,
		"arc": float(def.arc),
		"radius": float(def.radius),
		"color": def.color,
		"cd": 0.15,
		"kills": 0,
		"total_dmg": 0.0,
		"buff_timer": 0.0,
		"node": null,
		"head": null,
		"ring": null,
		"tier_trim": null,
	}
	_next_id += 1
	var built := _build_defense_visual(def_id, d)
	built.position = d.pos
	built.rotation.y = yaw
	add_child(built)
	d.node = built
	placed.append(d)
	du_used += int(def.du)
	if fx != null:
		fx.ring(d.pos, def.color, maxf(2.0, d.radius * 1.6))
		fx.burst(d.pos + Vector3.UP * 0.6, def.color, 14, 5.0)
		fx.sound("build")
	return d


func pick_at(point: Vector3, max_dist: float = 2.6) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for d in placed:
		var dist := point.distance_to(d.pos)
		if dist < best_d:
			best_d = dist
			best = d
	return best


func set_selected(d: Dictionary) -> void:
	if _select_ring == null:
		return
	if d.is_empty():
		_select_ring.visible = false
	else:
		_select_ring.visible = true
		_select_ring.position = Vector3(d.pos.x, 0.14, d.pos.z)
		var sc := maxf(1.0, float(d.radius) * 0.95)
		_select_ring.scale = Vector3(sc, 1.0, sc)


func repair_cost(d: Dictionary) -> int:
	if d.is_empty() or float(d.hp) >= float(d.max_hp) - 0.5:
		return 0
	var missing_ratio := 1.0 - float(d.hp) / maxf(1.0, float(d.max_hp))
	return maxi(5, roundi(float(Data.defense_def(d.def_id).mana) * 0.55 * missing_ratio))


func repair(d: Dictionary, mana: int, fx) -> int:
	var cost := repair_cost(d)
	if cost <= 0 or mana < cost:
		return 0
	d.hp = d.max_hp
	if fx != null:
		fx.ring(d.pos, Color("6bf09a"), maxf(2.2, float(d.radius) * 1.5))
		fx.sound("build")
	return cost


func upgrade(d: Dictionary, mana: int, fx) -> int:
	if d.is_empty() or int(d.tier) >= 5:
		return 0
	var cost := Data.upgrade_cost(d.def_id, int(d.tier))
	if mana < cost:
		return 0
	d.tier = int(d.tier) + 1
	d.mana_spent = int(d.mana_spent) + cost
	var mult := 1.0 + (int(d.tier) - 1) * 0.34
	var old_ratio := clampf(float(d.hp) / maxf(1.0, float(d.max_hp)), 0.25, 1.0)
	d.max_hp = roundf(float(d.base_hp) * mult)
	d.hp = minf(d.max_hp, roundf(d.max_hp * maxf(old_ratio, 0.85)))
	d.dmg = float(d.base_dmg) * (1.0 + (int(d.tier) - 1) * 0.38)
	d.rate = maxf(0.15, float(d.base_rate) / (1.0 + (int(d.tier) - 1) * 0.08))
	if d.tier_trim != null and is_instance_valid(d.tier_trim):
		d.tier_trim.scale = Vector3.ONE * (1.0 + (int(d.tier) - 1) * 0.12)
		d.tier_trim.visible = true
	if fx != null:
		fx.ring(d.pos, Color("ffd166"), maxf(2.6, float(d.radius) * 1.8))
		fx.burst(d.pos + Vector3.UP * 1.0, Color("ffd166"), 18, 6.0)
		fx.sound("ready")
	return cost


func sell(d: Dictionary, current_wave: int, in_build_phase: bool, fx) -> int:
	if d.is_empty():
		return 0
	var full_refund := in_build_phase and int(d.placed_wave) == current_wave
	var refund := int(d.mana_spent) if full_refund else roundi(float(d.mana_spent) * 0.75)
	_remove_defense(d, fx, false)
	if fx != null:
		fx.sound("loot")
	return refund


func damage_defense(d: Dictionary, amount: float, fx) -> bool:
	if d.is_empty() or float(d.hp) <= 0.0:
		return false
	d.hp = maxf(0.0, float(d.hp) - amount)
	if fx != null:
		fx.burst(d.pos + Vector3.UP * 0.8, Color("d6b38a"), 5, 4.0)
	if float(d.hp) <= 0.0:
		_remove_defense(d, fx, true)
		return true
	return false


func buff_nearby(origin: Vector3, radius: float, duration: float, heal_frac: float = 0.0) -> int:
	var count := 0
	for d in placed:
		if origin.distance_to(d.pos) <= radius:
			d.buff_timer = maxf(float(d.buff_timer), duration)
			if heal_frac > 0.0:
				d.hp = minf(float(d.max_hp), float(d.hp) + float(d.max_hp) * heal_frac)
			count += 1
	return count


func _remove_defense(d: Dictionary, fx, destroyed: bool) -> void:
	du_used = maxi(0, du_used - int(d.du))
	placed.erase(d)
	if d.node != null and is_instance_valid(d.node):
		d.node.queue_free()
	if destroyed and fx != null:
		fx.burst(d.pos + Vector3.UP * 0.8, Color("c49a6c"), 26, 8.0)
		fx.sound("fall")


func tick(match_node, dt: float) -> void:
	_time += dt
	var mobs: Array = match_node.enemies.mobs
	if _select_ring != null and _select_ring.visible:
		_select_ring.rotation.y += dt * 1.4

	for d in placed.duplicate():
		if float(d.hp) <= 0.0:
			continue
		if float(d.buff_timer) > 0.0:
			d.buff_timer = maxf(0.0, float(d.buff_timer) - dt)
		var speed_mul := 1.45 if float(d.buff_timer) > 0.0 else 1.0
		var dmg_mul := 1.35 if float(d.buff_timer) > 0.0 else 1.0
		d.cd = maxf(0.0, float(d.cd) - dt * speed_mul)

		# Idle visual motion for spinning flails / pulsing wards
		if d.def_id == "flail" and d.head != null:
			d.head.rotation.y += dt * (4.5 if float(d.buff_timer) > 0.0 else 2.8)
		elif d.kind == "aura" and d.ring != null:
			d.ring.rotation.y += dt * 0.55

		if float(d.cd) > 0.0:
			continue

		var def: Dictionary = Data.defense_def(d.def_id)
		match d.kind:
			"blockade":
				pass
			"turret":
				_tick_turret(match_node, d, def, mobs, dmg_mul)
			"trap":
				_tick_trap(match_node, d, def, mobs, dmg_mul)
			"aura":
				_tick_aura(match_node, d, def, mobs, dmg_mul)

	_tick_projectiles(match_node, dt)
	_tick_puddles(match_node, dt)


func _in_arc(d: Dictionary, target_pos: Vector3) -> bool:
	if float(d.arc) >= 350.0:
		return true
	var fwd := Vector3.FORWARD.rotated(Vector3.UP, float(d.yaw))
	var to: Vector3 = target_pos - (d.pos as Vector3)
	to.y = 0.0
	if to.length_squared() < 0.01:
		return true
	return fwd.dot(to.normalized()) >= cos(deg_to_rad(float(d.arc) * 0.5))


func _tick_turret(m, d: Dictionary, def: Dictionary, mobs: Array, dmg_mul: float) -> void:
	var best = null
	var best_score := INF
	var r: float = float(d.range)
	for mob in mobs:
		if mob.hp <= 0.0:
			continue
		var dist: float = d.pos.distance_to(mob.pos)
		if dist > r + float(mob.radius) or not _in_arc(d, mob.pos):
			continue
		# Prioritize enemies closest to the Keep Reliquary (classic TD First targeting).
		var score: float = mob.pos.distance_to(m.map.RELIQUARY_POS)
		if mob.kind == "sapper":
			score -= 12.0
		if score < best_score:
			best_score = score
			best = mob
	if best == null:
		return

	d.cd = float(d.rate)
	var dmg: float = float(d.dmg) * dmg_mul
	var aim_dir: Vector3 = (best.pos - d.pos)
	aim_dir.y = 0.0
	if aim_dir.length_squared() > 0.001:
		aim_dir = aim_dir.normalized()
		if d.head != null and d.def_id != "flail":
			d.head.global_rotation.y = atan2(-aim_dir.x, -aim_dir.z)

	match d.def_id:
		"ballista":
			_spawn_projectile(d.pos + Vector3.UP * 1.35, aim_dir * 32.0, dmg, d, "bolt", int(def.get("pierce", 4)))
			m.fx.sound("hit")
		"flail":
			m.fx.ring(d.pos + Vector3.UP * 0.5, d.color, float(d.range))
			m.fx.sound("cleave")
			for mob in mobs.duplicate():
				if mob.hp > 0.0 and d.pos.distance_to(mob.pos) <= float(d.range) + float(mob.radius):
					var push: Vector3 = ((mob.pos as Vector3) - (d.pos as Vector3)).normalized() * 4.5
					m.hit_mob(mob, dmg, ["defense", "physical"], push, d)
		"cauldron":
			_spawn_projectile(d.pos + Vector3.UP * 1.8, Vector3.ZERO, dmg, d, "mortar", 1, best.pos)
			m.fx.sound("overhead")
		"obelisk":
			_spawn_projectile(d.pos + Vector3.UP * 2.2, aim_dir * 26.0, dmg, d, "arcane", 1)
			m.fx.sound("click")
		"brazier":
			m.fx.ring(d.pos + aim_dir * 2.4, Color("ff6e30"), 2.4)
			for mob in mobs.duplicate():
				if mob.hp <= 0.0:
					continue
				var dist: float = d.pos.distance_to(mob.pos)
				if dist <= float(d.range) + float(mob.radius) and _in_arc(d, mob.pos):
					var fire_dmg := dmg * (1.5 if float(mob.get("oiled", 0.0)) > 0.0 else 1.0)
					m.hit_mob(mob, fire_dmg, ["defense", "fire"], Vector3.ZERO, d)
		"spire":
			var hit_list: Array = []
			var curr = best
			var prev_pos: Vector3 = d.pos + Vector3.UP * 2.6
			for _hop in int(def.get("chain", 5)):
				if curr == null:
					break
				hit_list.append(curr)
				curr.shock = maxf(float(curr.shock), 3.0)
				m.art.arc(prev_pos, curr.pos + Vector3.UP * 0.9)
				m.hit_mob(curr, dmg, ["defense", "shock"], Vector3.ZERO, d)
				prev_pos = curr.pos + Vector3.UP * 0.9
				var next_mob = null
				var best_d := 6.5
				for cand in mobs:
					if cand.hp > 0.0 and not hit_list.has(cand):
						var cd_dist: float = (curr.pos as Vector3).distance_to(cand.pos)
						if cd_dist < best_d:
							best_d = cd_dist
							next_mob = cand
				curr = next_mob
			m.fx.sound("ready")
		"frost":
			m.fx.ring(d.pos + Vector3.UP * 0.5, Color("72e8ff"), float(d.range))
			for mob in mobs.duplicate():
				if mob.hp > 0.0 and d.pos.distance_to(mob.pos) <= float(d.range) + float(mob.radius):
					mob.slow = maxf(float(mob.slow), 2.5)
					mob.brittle = maxf(float(mob.brittle), 3.0)
					m.hit_mob(mob, dmg, ["defense", "frost"], Vector3.ZERO, d)


func _tick_trap(m, d: Dictionary, _def: Dictionary, mobs: Array, dmg_mul: float) -> void:
	var triggered := false
	for mob in mobs:
		if mob.hp > 0.0 and d.pos.distance_to(mob.pos) <= float(d.range) * 0.72 + float(mob.radius):
			triggered = true
			break
	if not triggered:
		return
	d.cd = float(d.rate)
	var dmg: float = float(d.dmg) * dmg_mul
	match d.def_id:
		"spike_pit":
			m.fx.ring(d.pos, Color("d4b07b"), float(d.range))
			m.fx.sound("smash")
			for mob in mobs.duplicate():
				if mob.hp > 0.0 and d.pos.distance_to(mob.pos) <= float(d.range) + float(mob.radius):
					mob.slow = maxf(float(mob.slow), 2.0)
					m.hit_mob(mob, dmg, ["defense", "trap"], Vector3.UP * 2.5, d)
		"powder_mine":
			m.fx.ring(d.pos, Color("ff5c38"), float(d.range))
			m.fx.burst(d.pos + Vector3.UP * 0.4, Color("ff7838"), 24, 9.0)
			m.fx.sound("quake")
			for mob in mobs.duplicate():
				if mob.hp > 0.0 and d.pos.distance_to(mob.pos) <= float(d.range) + float(mob.radius):
					var away: Vector3 = (mob.pos as Vector3) - (d.pos as Vector3)
					away.y = 0.0
					var knock: Vector3 = (away.normalized() if away.length() > 0.05 else Vector3.FORWARD) * 7.0 + Vector3.UP * 4.0
					var fire_dmg := dmg * (1.5 if float(mob.get("oiled", 0.0)) > 0.0 else 1.0)
					m.hit_mob(mob, fire_dmg, ["defense", "trap", "heavy", "fire"], knock, d)
		"gas_trap":
			_spawn_puddle(d.pos, float(d.range), 4.0, dmg, "poison", d)
			m.fx.ring(d.pos, Color("64db5c"), float(d.range))
			m.fx.sound("roar")
		"tar_snare":
			_spawn_puddle(d.pos, float(d.range), 4.5, dmg, "oil", d)
			m.fx.ring(d.pos, Color("5a4f46"), float(d.range))
			m.fx.sound("hit")
	# Traps spend 1 charge per trigger
	d.hp = maxf(0.0, float(d.hp) - 1.0)
	if float(d.hp) <= 0.0:
		_remove_defense(d, m.fx, true)


func _tick_aura(m, d: Dictionary, _def: Dictionary, mobs: Array, dmg_mul: float) -> void:
	d.cd = float(d.rate)
	var dmg: float = float(d.dmg) * dmg_mul
	var affected := 0
	if d.def_id == "sanctuary_ward":
		if m.hero.position.distance_to(d.pos) <= float(d.range) and m.hp < m.max_hp:
			m.hp = minf(m.max_hp, m.hp + 10.0 * dmg_mul)
			affected += 1
		for other in placed:
			if other != d and other.kind in ["blockade", "turret"] and other.pos.distance_to(d.pos) <= float(d.range):
				if float(other.hp) < float(other.max_hp):
					other.hp = minf(float(other.max_hp), float(other.hp) + float(other.max_hp) * 0.035)
					affected += 1
	else:
		for mob in mobs.duplicate():
			if mob.hp <= 0.0 or d.pos.distance_to(mob.pos) > float(d.range) + float(mob.radius):
				continue
			affected += 1
			match d.def_id:
				"ensnare_ward":
					mob.slow = maxf(float(mob.slow), 1.4)
				"voltaic_ward":
					mob.shock = maxf(float(mob.shock), 2.5)
					m.hit_mob(mob, dmg, ["defense", "aura", "shock"], Vector3.ZERO, d)
				"sunder_ward":
					mob.brittle = maxf(float(mob.brittle), 1.6)
					mob.sundered = maxf(float(mob.get("sundered", 0.0)), 1.6)
					if dmg > 0.0:
						m.hit_mob(mob, dmg, ["defense", "aura"], Vector3.ZERO, d)
	if affected > 0:
		d.hp = maxf(0.0, float(d.hp) - minf(2.2, 0.35 + affected * 0.12))
		if float(d.hp) <= 0.0:
			_remove_defense(d, m.fx, true)


func _spawn_projectile(pos: Vector3, vel: Vector3, dmg: float, source: Dictionary, kind: String, pierce: int, target_pos: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if kind == "bolt":
		var bm := BoxMesh.new()
		bm.size = Vector3(0.14, 0.14, 1.35)
		mi.mesh = bm
		mat.albedo_color = Color("ffd573")
		mi.rotation.y = atan2(-vel.x, -vel.z)
	elif kind == "mortar":
		var sm := SphereMesh.new()
		sm.radius = 0.34; sm.height = 0.68
		mi.mesh = sm
		mat.albedo_color = Color("ff7a29")
	else:
		var sm := SphereMesh.new()
		sm.radius = 0.22; sm.height = 0.44
		mi.mesh = sm
		mat.albedo_color = Color("66c7ff")
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	var flight := 0.65 if kind == "mortar" else 0.9
	projectiles.append({
		"pos": pos, "start": pos, "target": target_pos, "vel": vel,
		"dmg": dmg, "source": source, "kind": kind, "pierce": pierce,
		"hit_ids": {}, "age": 0.0, "life": flight, "node": mi,
	})


func _tick_projectiles(m, dt: float) -> void:
	var mobs: Array = m.enemies.mobs
	for p in projectiles.duplicate():
		p.age = float(p.age) + dt
		var done := false
		if p.kind == "mortar":
			var u := clampf(float(p.age) / float(p.life), 0.0, 1.0)
			var flat: Vector3 = (p.start as Vector3).lerp(p.target, u)
			flat.y = lerpf(p.start.y, 0.2, u) + sin(u * PI) * 5.2
			p.pos = flat
			p.node.position = flat
			if u >= 1.0:
				done = true
				m.fx.ring(p.target, Color("ff7a29"), 3.9)
				m.fx.burst(p.target + Vector3.UP * 0.4, Color("ff8030"), 20, 8.0)
				m.fx.sound("smash")
				for mob in mobs.duplicate():
					if mob.hp > 0.0 and mob.pos.distance_to(p.target) <= 3.9 + float(mob.radius):
						var fire_dmg := float(p.dmg) * (1.5 if float(mob.get("oiled", 0.0)) > 0.0 else 1.0)
						m.hit_mob(mob, fire_dmg, ["defense", "fire", "heavy"], Vector3.ZERO, p.source)
				_spawn_puddle(p.target, 3.2, 3.5, float(p.dmg) * 0.22, "fire", p.source)
		else:
			p.pos += (p.vel as Vector3) * dt
			p.node.position = p.pos
			for mob in mobs.duplicate():
				if mob.hp <= 0.0 or p.hit_ids.has(mob.id):
					continue
				var flat_p := Vector3(p.pos.x, 0.0, p.pos.z)
				if flat_p.distance_to(mob.pos) <= float(mob.radius) + 0.65:
					p.hit_ids[mob.id] = true
					m.hit_mob(mob, float(p.dmg), ["defense", "projectile"], Vector3.ZERO, p.source)
					p.pierce = int(p.pierce) - 1
					if int(p.pierce) <= 0:
						done = true
						break
			if float(p.age) >= float(p.life):
				done = true
		if done:
			if p.node != null and is_instance_valid(p.node):
				p.node.queue_free()
			projectiles.erase(p)


func _spawn_puddle(pos: Vector3, radius: float, duration: float, tick_dmg: float, kind: String, source: Dictionary) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius; cm.bottom_radius = radius; cm.height = 0.05; cm.radial_segments = 20
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	match kind:
		"fire":
			mat.albedo_color = Color(1.0, 0.42, 0.12, 0.36)
		"poison":
			mat.albedo_color = Color(0.32, 0.88, 0.30, 0.32)
		_:
			mat.albedo_color = Color(0.16, 0.14, 0.13, 0.56)
	mi.material_override = mat
	mi.position = Vector3(pos.x, 0.06, pos.z)
	add_child(mi)
	puddles.append({
		"pos": Vector3(pos.x, 0.0, pos.z), "radius": radius, "life": duration,
		"tick": 0.0, "dmg": tick_dmg, "kind": kind, "source": source, "node": mi,
	})


func _tick_puddles(m, dt: float) -> void:
	var mobs: Array = m.enemies.mobs
	for p in puddles.duplicate():
		p.life = float(p.life) - dt
		p.tick = float(p.tick) - dt
		if float(p.tick) <= 0.0:
			p.tick = 0.45
			for mob in mobs.duplicate():
				if mob.hp <= 0.0 or mob.pos.distance_to(p.pos) > float(p.radius) + float(mob.radius):
					continue
				match p.kind:
					"fire":
						var fd := float(p.dmg) * (1.5 if float(mob.get("oiled", 0.0)) > 0.0 else 1.0)
						m.hit_mob(mob, fd, ["defense", "fire"], Vector3.ZERO, p.source)
					"poison":
						mob.brittle = maxf(float(mob.brittle), 1.5)
						m.hit_mob(mob, float(p.dmg), ["defense", "poison"], Vector3.ZERO, p.source)
					"oil":
						mob.slow = maxf(float(mob.slow), 1.6)
						mob.oiled = maxf(float(mob.get("oiled", 0.0)), 4.0)
		if float(p.life) <= 0.0:
			if p.node != null and is_instance_valid(p.node):
				p.node.queue_free()
			puddles.erase(p)


func _rebuild_ghost() -> void:
	for c in _ghost_root.get_children():
		_ghost_root.remove_child(c)
		c.queue_free()
	var def: Dictionary = Data.defense_def(placing_id)
	_ghost_mesh = _build_defense_visual(placing_id, {"color": def.color, "range": def.range, "kind": def.kind})
	_ghost_root.add_child(_ghost_mesh)

	# Range ring preview on ground
	_ghost_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	var r: float = float(def.range)
	tm.inner_radius = maxf(0.5, r - 0.12)
	tm.outer_radius = r
	tm.rings = 36
	tm.ring_segments = 6
	_ghost_ring.mesh = tm
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.32, 0.92, 0.62, 0.55)
	rmat.emission_enabled = true
	rmat.emission = Color("3ee082")
	rmat.emission_energy_multiplier = 1.1
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_ring.material_override = rmat
	_ghost_ring.position.y = 0.1
	_ghost_root.add_child(_ghost_ring)

	# Direction arrow / cone indicator for directional defenses
	_ghost_cone = MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.45, 0.06, minf(r, 7.5))
	_ghost_cone.mesh = cm
	_ghost_cone.material_override = rmat
	_ghost_cone.position = Vector3(0.0, 0.12, -minf(r, 7.5) * 0.5)
	_ghost_root.add_child(_ghost_cone)


func _build_defense_visual(def_id: String, d: Dictionary) -> Node3D:
	var root := Node3D.new()
	var col: Color = d.color
	var wood := _smat(Color("5b3a20"), 0.85)
	var wood_dark := _smat(Color("3c2413"), 0.90)
	var stone := _smat(Color("454c59"), 0.88)
	var stone_cap := _smat(Color("58606e"), 0.82)
	var iron := _smat(Color("272d38"), 0.40, 0.82)
	var bronze := _smat(Color("8f632b"), 0.36, 0.78)
	var gold := _smat(Color("dfb248"), 0.26, 0.86)
	var accent := _smat(col, 0.24, 0.25, col, 1.35)
	var coal := _smat(Color("281008"), 0.90, 0.0, Color("ff5814"), 2.4)

	match def_id:
		"barricade":
			# Reuse Fort's sculpted medieval timber-and-iron spiked barricade!
			var fort := Fort.new()
			root.add_child(fort)
			fort.build("barricade")
			fort.scale = Vector3(1.12, 1.12, 1.12)
		"ballista":
			_add_oct_plinth(root, 1.05, 0.92, stone, stone_cap, iron)
			var head := Node3D.new()
			head.position = Vector3(0, 1.06, 0)
			root.add_child(head)
			# Swivel yoke + timber rail + iron fittings
			_m_box(head, Vector3(0, 0.14, 0.05), Vector3(0.46, 0.28, 2.35), wood)
			_m_box(head, Vector3(0, 0.29, 0.05), Vector3(0.18, 0.08, 2.25), iron)
			_m_box(head, Vector3(0, 0.14, -0.82), Vector3(0.76, 0.34, 0.42), bronze)
			# Swept composite bow prod arms + taut bowstring
			for s in [-1.0, 1.0]:
				var arm := _m_box(head, Vector3(s * 0.92, 0.18, -0.58), Vector3(1.38, 0.14, 0.22), wood_dark)
				arm.rotation.y = -s * 0.28
				_m_cyl(head, Vector3(s * 1.48, 0.18, -0.38), 0.07, 0.24, gold)
				var str_seg := _m_box(head, Vector3(s * 0.74, 0.22, 0.12), Vector3(1.56, 0.03, 0.03), _smat(Color("ccb892"), 0.9))
				str_seg.rotation.y = s * 0.56
			# Rear bronze crank wheel & iron-tipped war bolt
			_m_torus(head, Vector3(0.32, 0.14, 0.92), 0.18, 0.25, bronze).rotation.z = PI * 0.5
			_m_cyl(head, Vector3(0, 0.34, -0.25), 0.045, 2.1, wood_dark).rotation.x = PI * 0.5
			var tip := _m_cone(head, Vector3(0, 0.34, -1.38), 0.11, 0.34, gold)
			tip.rotation.x = -PI * 0.5
			d["head"] = head
		"flail":
			_add_oct_plinth(root, 0.88, 1.48, stone, stone_cap, iron)
			_m_cyl(root, Vector3(0, 1.62, 0), 0.48, 0.30, bronze)
			var spin := Node3D.new()
			spin.position = Vector3(0, 1.48, 0)
			root.add_child(spin)
			_m_cyl(spin, Vector3(0, 0.06, 0), 0.36, 0.26, iron)
			for i in 4:
				var ang := float(i) * PI * 0.5
				var arm_holder := Node3D.new()
				arm_holder.rotation.y = ang
				spin.add_child(arm_holder)
				# Forged iron crossbar + chain links + spiked morningstar ball
				_m_box(arm_holder, Vector3(0.65, 0.05, 0), Vector3(1.15, 0.11, 0.14), iron)
				for li in 3:
					var link := _m_torus(arm_holder, Vector3(1.25 + li * 0.22, -0.02 - li * 0.04, 0), 0.06, 0.10, iron)
					link.rotation.x = PI * 0.5 if li % 2 == 0 else 0.0
				var ball_p := Vector3(1.98, -0.14, 0)
				_m_sphere(arm_holder, ball_p, 0.28, iron)
				for sp_dir in [Vector3.RIGHT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
					var sp := _m_cone(arm_holder, ball_p + sp_dir * 0.28, 0.075, 0.22, gold)
					if sp_dir == Vector3.RIGHT: sp.rotation.z = -PI * 0.5
					elif sp_dir == Vector3.DOWN: sp.rotation.z = PI
					elif sp_dir == Vector3.FORWARD: sp.rotation.x = -PI * 0.5
					elif sp_dir == Vector3.BACK: sp.rotation.x = PI * 0.5
			d["head"] = spin
		"cauldron":
			# Stone brick hearth furnace + glowing coals + riveted iron cauldron + boiling amber oil
			_add_oct_plinth(root, 1.12, 1.15, stone, stone_cap, iron)
			_m_sphere(root, Vector3(0, 1.05, 0), 0.65, coal)
			_m_cyl(root, Vector3(0, 1.56, 0), 0.92, 0.78, iron)
			_m_torus(root, Vector3(0, 1.94, 0), 0.84, 0.98, iron)
			_m_torus(root, Vector3(0, 1.44, 0), 0.88, 0.95, bronze)
			_m_cyl(root, Vector3(0, 1.92, 0), 0.80, 0.10, accent)
			for s in [-1.0, 1.0]:
				_m_box(root, Vector3(s * 0.96, 1.52, 0), Vector3(0.14, 0.95, 0.22), iron)
				_m_torus(root, Vector3(s * 1.02, 1.75, 0), 0.10, 0.15, gold).rotation.z = PI * 0.5
		"obelisk":
			_add_oct_plinth(root, 0.92, 0.65, stone, stone_cap, gold)
			_m_cone(root, Vector3(0, 1.65, 0), 0.48, 1.95, stone)
			for i in 4:
				var rib := _m_box(root, Vector3(0, 1.38, 0).rotated(Vector3.UP, i * PI * 0.5), Vector3(0.10, 1.55, 0.58), bronze)
				rib.rotation.y = i * PI * 0.5
			# Floating double-pyramid rune crystal + orbiting bronze ring
			var gem := Node3D.new()
			gem.position = Vector3(0, 2.85, 0)
			root.add_child(gem)
			_m_cone(gem, Vector3(0, 0.28, 0), 0.28, 0.56, accent)
			var bot := _m_cone(gem, Vector3(0, -0.28, 0), 0.28, 0.56, accent)
			bot.rotation.z = PI
			_m_torus(gem, Vector3.ZERO, 0.44, 0.50, gold).rotation.x = 0.5
			d["head"] = gem
		"brazier":
			_add_oct_plinth(root, 0.94, 1.24, stone, stone_cap, iron)
			var head := Node3D.new()
			head.position = Vector3(0, 1.42, 0)
			root.add_child(head)
			_m_cyl(head, Vector3(0, 0, 0), 0.80, 0.44, iron)
			_m_torus(head, Vector3(0, 0.22, 0), 0.76, 0.86, bronze)
			_m_sphere(head, Vector3(0, 0.20, 0), 0.58, coal)
			# Multi-tongue stylized fire cluster + brass directional nozzle
			_m_cone(head, Vector3(0, 0.68, 0), 0.42, 0.95, accent)
			_m_cone(head, Vector3(0.22, 0.52, -0.15), 0.24, 0.62, _smat(Color("ffbe42"), 0.2, 0.0, Color("ffbe42"), 2.4))
			_m_cone(head, Vector3(-0.20, 0.56, 0.14), 0.22, 0.58, _smat(Color("fff2b8"), 0.2, 0.0, Color("fff2b8"), 2.8))
			_m_cyl(head, Vector3(0, 0.16, -0.82), 0.24, 0.72, bronze).rotation.x = PI * 0.5
			d["head"] = head
		"spire":
			_add_oct_plinth(root, 0.96, 1.05, stone, stone_cap, iron)
			_m_cyl(root, Vector3(0, 2.05, 0), 0.20, 1.95, bronze)
			for i in 3:
				_m_torus(root, Vector3(0, 1.65 + i * 0.46, 0), 0.58 - i * 0.10, 0.68 - i * 0.10, gold)
			_m_sphere(root, Vector3(0, 3.25, 0), 0.40, accent)
			_m_torus(root, Vector3(0, 3.25, 0), 0.54, 0.60, accent).rotation = Vector3(0.7, 0.0, 0.5)
		"frost":
			_add_oct_plinth(root, 0.96, 0.72, stone, stone_cap, _smat(Color("294f75"), 0.5, 0.2))
			# Clustered faceted ice crystals jutting outward
			_m_cone(root, Vector3(0, 1.72, 0), 0.44, 1.95, accent)
			for i in 5:
				var a := float(i) / 5.0 * TAU
				var sp := _m_cone(root, Vector3(cos(a) * 0.45, 1.24, sin(a) * 0.45), 0.24, 1.15, accent)
				sp.rotation = Vector3(sin(a) * 0.35, a, -cos(a) * 0.35)
			_m_torus(root, Vector3(0, 1.08, 0), 0.76, 0.84, gold)
		"spike_pit":
			_m_cyl(root, Vector3(0, 0.06, 0), 1.32, 0.12, stone_cap)
			_m_cyl(root, Vector3(0, 0.09, 0), 1.08, 0.08, iron)
			for gx in [-0.55, 0.0, 0.55]:
				_m_box(root, Vector3(gx, 0.14, 0), Vector3(0.08, 0.05, 1.9), iron)
				_m_box(root, Vector3(0, 0.14, gx), Vector3(1.9, 0.05, 0.08), iron)
				for gz in [-0.55, 0.0, 0.55]:
					_m_cone(root, Vector3(gx, 0.32, gz), 0.09, 0.42, gold if (gx == 0.0 and gz == 0.0) else iron)
		"powder_mine":
			_m_cyl(root, Vector3(0, 0.06, 0), 1.22, 0.12, stone_cap)
			# Iron-banded oak powder keg + glowing ember fuse
			_m_cyl(root, Vector3(0, 0.44, 0), 0.46, 0.72, wood)
			_m_torus(root, Vector3(0, 0.24, 0), 0.45, 0.50, iron)
			_m_torus(root, Vector3(0, 0.62, 0), 0.45, 0.50, iron)
			_m_cyl(root, Vector3(0, 0.84, 0), 0.14, 0.12, bronze)
			_m_sphere(root, Vector3(0, 0.98, 0), 0.16, accent)
		"gas_trap":
			_m_cyl(root, Vector3(0, 0.06, 0), 1.24, 0.12, stone_cap)
			_m_torus(root, Vector3(0, 0.22, 0), 0.66, 0.72, iron)
			for i in 3:
				var a := float(i) * TAU / 3.0
				var p := Vector3(cos(a) * 0.42, 0.36, sin(a) * 0.42)
				_m_sphere(root, p, 0.24, accent)
				_m_cyl(root, p + Vector3(0, 0.26, 0), 0.08, 0.18, bronze)
		"tar_snare":
			_m_torus(root, Vector3(0, 0.12, 0), 1.05, 1.28, stone_cap)
			var tar := _smat(Color("161312"), 0.14, 0.18)
			_m_cyl(root, Vector3(0, 0.08, 0), 1.06, 0.10, tar)
			for bp in [Vector3(-0.35, 0.15, 0.2), Vector3(0.4, 0.14, -0.3), Vector3(0.05, 0.16, 0.45)]:
				_m_sphere(root, bp, 0.16, tar)
		_:
			# Sacred Wards: embed Fort's sculpted gilded rune seal + floating crystal spire + aura ring
			var seal := Fort.new()
			root.add_child(seal)
			seal.build("seal")
			seal.scale = Vector3(0.76, 1.0, 0.76)
			seal.position.y = 0.02
			_m_cone(root, Vector3(0, 0.92, 0), 0.24, 0.62, accent)
			var bot := _m_cone(root, Vector3(0, 0.46, 0), 0.24, 0.34, accent)
			bot.rotation.z = PI
			var ring := _m_torus(root, Vector3(0, 0.07, 0), maxf(1.5, float(d.range) - 0.14), float(d.range), _aura_mat(col))
			d["ring"] = ring

	var trim := _m_torus(root, Vector3(0, 0.18, 0), 1.05, 1.18, gold)
	trim.visible = false
	d["tier_trim"] = trim
	return root


func _add_oct_plinth(parent: Node3D, r: float, h: float, stone: Material, cap: Material, band: Material) -> void:
	_m_cyl_segs(parent, Vector3(0, 0.14, 0), r * 1.08, r * 1.16, 0.28, cap, 8)
	_m_cyl_segs(parent, Vector3(0, 0.28 + maxf(0.1, h - 0.46) * 0.5, 0), r * 0.92, r * 0.98, maxf(0.1, h - 0.46), stone, 8)
	_m_cyl_segs(parent, Vector3(0, h - 0.09, 0), r * 1.04, r * 0.94, 0.18, cap, 8)
	_m_torus(parent, Vector3(0, h * 0.52, 0), r * 0.94, r * 1.00, band)


func _m_cyl_segs(parent: Node3D, pos: Vector3, top_r: float, bot_r: float, h: float, mat: Material, segs: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = top_r; cm.bottom_radius = bot_r; cm.height = h; cm.radial_segments = segs
	mi.mesh = cm; mi.material_override = mat; mi.position = pos
	parent.add_child(mi)
	return mi


func _smat(col: Color, rough: float = 0.7, met: float = 0.0, em: Color = Color.BLACK, em_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = met
	if em_e > 0.0:
		m.emission_enabled = true
		m.emission = em
		m.emission_energy_multiplier = em_e
	return m


func _aura_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, 0.62)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 1.5
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _m_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm; mi.material_override = mat; mi.position = pos
	parent.add_child(mi)
	return mi


func _m_cyl(parent: Node3D, pos: Vector3, r: float, h: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = r; cm.bottom_radius = r; cm.height = h; cm.radial_segments = 12
	mi.mesh = cm; mi.material_override = mat; mi.position = pos
	parent.add_child(mi)
	return mi


func _m_cone(parent: Node3D, pos: Vector3, r: float, h: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = 0.0; cm.bottom_radius = r; cm.height = h; cm.radial_segments = 10
	mi.mesh = cm; mi.material_override = mat; mi.position = pos
	parent.add_child(mi)
	return mi


func _m_sphere(parent: Node3D, pos: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = r; sm.height = r * 2.0
	mi.mesh = sm; mi.material_override = mat; mi.position = pos
	parent.add_child(mi)
	return mi


func _m_torus(parent: Node3D, pos: Vector3, inner: float, outer: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = inner; tm.outer_radius = outer; tm.rings = 32; tm.ring_segments = 6
	mi.mesh = tm; mi.material_override = mat; mi.position = pos
	parent.add_child(mi)
	return mi
