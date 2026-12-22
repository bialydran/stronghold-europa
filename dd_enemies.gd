extends Node3D

# Multi-lane Dungeon Defenders enemy manager.
# - Uses swarm_models.gd for imp, wolf, elite, boar (high FPS instancing)
# - Uses procedural custom 3D nodes for archer (crossbowman), sapper (bomber), and boss (Siege Captain)
# - Follows 3 lane waypoint paths, aggros barricades/turrets and heroes, ignores traps/auras

const Actor = preload("res://actor.gd")
const Data = preload("res://dd_data.gd")
const Map = preload("res://dd_map.gd")

const STATS := {
	"imp": {"hp": 95.0, "posture": 30.0, "speed": 4.3, "dmg": 12.0, "radius": 0.46, "mana": 10},
	"wolf": {"hp": 140.0, "posture": 45.0, "speed": 6.2, "dmg": 16.0, "radius": 0.54, "mana": 14},
	"archer": {"hp": 135.0, "posture": 40.0, "speed": 3.8, "dmg": 15.0, "radius": 0.50, "mana": 18, "range": 10.5},
	"sapper": {"hp": 170.0, "posture": 55.0, "speed": 5.3, "dmg": 135.0, "radius": 0.56, "mana": 24},
	"elite": {"hp": 620.0, "posture": 190.0, "speed": 3.1, "dmg": 28.0, "radius": 0.88, "mana": 38},
	"boar": {"hp": 1250.0, "posture": 320.0, "speed": 4.2, "dmg": 46.0, "radius": 1.12, "mana": 55},
	"boss": {"hp": 3400.0, "posture": 520.0, "speed": 2.9, "dmg": 65.0, "radius": 1.38, "mana": 160},
}

var mobs: Array[Dictionary] = []
var fallen: Array[Dictionary] = []
var spawn_queue: Array[Dictionary] = []
var enemy_bolts: Array[Dictionary] = []
var spawn_timer: float = 0.0
var _next_id: int = 1
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func queue_wave(wave: int, plan: Dictionary) -> int:
	spawn_queue.clear()
	var total := 0
	var per_gate := {}
	for gate_id in plan:
		var list: Array = []
		for entry in plan[gate_id]:
			for _i in int(entry.count):
				list.append({"gate": gate_id, "kind": String(entry.kind)})
				total += 1
		# Interleave heavier units throughout the wave while keeping boss near the end.
		per_gate[gate_id] = list
	var idx := 0
	var added := true
	while added:
		added = false
		for gate_id in ["north", "west", "east"]:
			if per_gate.has(gate_id) and idx < (per_gate[gate_id] as Array).size():
				spawn_queue.append(per_gate[gate_id][idx])
				added = true
		idx += 1
	spawn_timer = 0.25
	return total


func remaining_count() -> int:
	return mobs.size() + spawn_queue.size()


func active_boss() -> Dictionary:
	for mob in mobs:
		if mob.kind == "boss" and float(mob.hp) > 0.0:
			return mob
	return {}


func spawn_one(kind: String, gate_id: String, wave: int) -> Dictionary:
	var g: Dictionary = Map.GATES[gate_id]
	var jitter := Vector3(_rng.randf_range(-1.4, 1.4), 0.0, _rng.randf_range(-1.4, 1.4))
	var start: Vector3 = g.pos + jitter
	var st: Dictionary = STATS[kind]
	var hp_scale := 1.0 + maxf(0.0, float(wave - 1)) * 0.22
	var dmg_scale := 1.0 + maxf(0.0, float(wave - 1)) * 0.14
	var max_hp := roundf(float(st.hp) * hp_scale)
	var mob := {
		"id": _next_id,
		"kind": kind,
		"gate": gate_id,
		"wp": 1,
		"pos": start,
		"dir": g.dir,
		"hp": max_hp,
		"max_hp": max_hp,
		"posture": float(st.posture),
		"max_posture": float(st.posture),
		"speed": float(st.speed),
		"dmg": float(st.dmg) * dmg_scale,
		"radius": float(st.radius),
		"mana": int(st.mana),
		"vel": Vector3.ZERO,
		"state": "idle",
		"wind": 0.0,
		"stun": 0.0,
		"shock": 0.0,
		"brittle": 0.0,
		"slow": 0.0,
		"oiled": 0.0,
		"sundered": 0.0,
		"marked": 0.0,
		"freeze": 0.0,
		"delay": 0.35,
		"elapsed": 0.0,
		"recovery": 0.0,
		"locked": false,
		"struck": false,
		"custom_node": null,
	}
	_next_id += 1
	if kind in ["archer", "sapper", "boss"]:
		var node := _build_custom_mob(kind)
		node.position = start
		add_child(node)
		mob.custom_node = node
	mobs.append(mob)
	return mob


func remove_dead(mob: Dictionary) -> void:
	if mob.custom_node != null and is_instance_valid(mob.custom_node):
		mob.custom_node.queue_free()
		mob.custom_node = null
	mobs.erase(mob)


func clear_all() -> void:
	for mob in mobs:
		if mob.custom_node != null and is_instance_valid(mob.custom_node):
			mob.custom_node.queue_free()
	mobs.clear()
	fallen.clear()
	spawn_queue.clear()
	for b in enemy_bolts:
		if b.node != null and is_instance_valid(b.node):
			b.node.queue_free()
	enemy_bolts.clear()


func tick(m, dt: float) -> void:
	# Drain wave spawn queue
	if not spawn_queue.is_empty() and mobs.size() < 95:
		spawn_timer -= dt
		if spawn_timer <= 0.0:
			var item: Dictionary = spawn_queue.pop_front()
			spawn_one(item.kind, item.gate, m.wave)
			spawn_timer = maxf(0.18, 0.62 - float(m.wave) * 0.045)

	var hero_pos: Vector3 = m.hero.position
	var hero_alive: bool = m.respawn_timer <= 0.0
	var reliquary: Vector3 = Map.RELIQUARY_POS
	var defenses: Array = m.defenses.placed

	for mob in mobs.duplicate():
		if float(mob.hp) <= 0.0:
			continue
		mob.elapsed = float(mob.elapsed) + dt
		if float(mob.freeze) > 0.0:
			mob.freeze = maxf(0.0, float(mob.freeze) - dt)
			continue
		for k in ["stun", "shock", "brittle", "slow", "oiled", "sundered", "marked", "delay", "recovery"]:
			if float(mob[k]) > 0.0:
				mob[k] = maxf(0.0, float(mob[k]) - dt)

		# Knockback / vertical launch physics + wall-splat detection
		var vel: Vector3 = mob.vel
		if vel.length_squared() > 0.04 or mob.pos.y > 0.01:
			var step_pos: Vector3 = mob.pos + Vector3(vel.x, 0.0, vel.z) * dt
			var hit_wall: bool = not m.map.is_walkable(step_pos, float(mob.radius) * 0.6)
			var hit_barricade: Dictionary = {}
			if not hit_wall:
				for d in defenses:
					if d.kind == "blockade" and step_pos.distance_to(d.pos) < float(d.radius) + float(mob.radius):
						hit_wall = true
						hit_barricade = d
						break
			if hit_wall:
				var hspeed := Vector2(vel.x, vel.z).length()
				if hspeed >= 7.5:
					m.hit_mob(mob, hspeed * 5.0, ["wall_splat", "heavy"], Vector3.ZERO)
					if not hit_barricade.is_empty():
						m.fx.ring(mob.pos, Color("ffd166"), 3.2)
						m.fx.sound("smash")
				vel.x = 0.0; vel.z = 0.0
			else:
				mob.pos.x = step_pos.x
				mob.pos.z = step_pos.z
			vel.y -= 26.0 * dt
			mob.pos.y = maxf(0.0, mob.pos.y + vel.y * dt)
			if mob.pos.y <= 0.0:
				vel.y = 0.0
			vel.x = move_toward(vel.x, 0.0, 22.0 * dt)
			vel.z = move_toward(vel.z, 0.0, 22.0 * dt)
			mob.vel = vel
			_sync_custom(mob, dt, false)
			if float(mob.hp) <= 0.0:
				continue

		if float(mob.stun) > 0.0:
			mob.state = "idle"
			mob.wind = 0.0
			_sync_custom(mob, dt, false)
			continue

		# Target priority:
		# 1) Nearby hero (aggro) unless sapper rushing a barricade
		# 2) Blocking barricade / nearby turret (traps & auras are NEVER aggroed)
		# 3) Keep Reliquary
		var target_kind := "lane"
		var target_pos: Vector3 = _lane_waypoint(mob)
		var target_def: Dictionary = {}
		var attack_range := float(mob.radius) + 1.15
		if mob.kind == "archer":
			attack_range = float(STATS.archer.range)

		# Check Keep Reliquary distance
		if mob.pos.distance_to(reliquary) <= 2.3 + float(mob.radius) or (mob.kind == "archer" and mob.pos.distance_to(reliquary) <= attack_range):
			target_kind = "reliquary"
			target_pos = reliquary
		else:
			# Check defenses (blockades & turrets only)
			var best_def_d := 5.6 if mob.kind != "archer" else attack_range
			for d in defenses:
				if d.kind not in ["blockade", "turret"] or float(d.hp) <= 0.0:
					continue
				var dist: float = mob.pos.distance_to(d.pos)
				var bias := -2.2 if d.kind == "blockade" else 0.0
				if dist + bias < best_def_d:
					best_def_d = dist + bias
					target_def = d
			if not target_def.is_empty():
				target_kind = "defense"
				target_pos = target_def.pos
			# Hero aggro if close (except sappers already locked onto a barricade)
			if hero_alive and (mob.kind != "sapper" or target_def.is_empty()):
				var hd: float = (mob.pos as Vector3).distance_to(hero_pos)
				if hd < (4.8 if target_def.is_empty() else 2.8):
					target_kind = "hero"
					target_pos = hero_pos

		var to_target: Vector3 = target_pos - (mob.pos as Vector3)
		to_target.y = 0.0
		var dist: float = to_target.length()
		var dir: Vector3 = to_target / maxf(dist, 0.001)
		mob.dir = dir

		var stop_dist := attack_range
		if target_kind == "defense":
			stop_dist = float(target_def.radius) + float(mob.radius) + (8.0 if mob.kind == "archer" else 0.65)
		elif target_kind == "reliquary":
			stop_dist = 2.1 + float(mob.radius) + (7.5 if mob.kind == "archer" else 0.4)

		var moving := false
		if target_kind != "lane" and dist <= stop_dist:
			mob.state = "wind"
			mob.wind = minf(1.0, float(mob.wind) + dt * 2.2)
			if float(mob.delay) <= 0.0:
				_execute_attack(m, mob, target_kind, target_def)
		else:
			mob.state = "idle"
			mob.wind = 0.0
			var spd: float = float(mob.speed) * (0.48 if float(mob.slow) > 0.0 else 1.0)
			# Soft separation from immediate neighbors so packs fan out cleanly around barricades
			var sep := Vector3.ZERO
			var sep_n := 0
			for other in mobs:
				if other == mob or float(other.hp) <= 0.0:
					continue
				var diff: Vector3 = mob.pos - other.pos
				diff.y = 0.0
				var min_r := float(mob.radius) + float(other.radius) + 0.15
				if diff.length_squared() < min_r * min_r and diff.length_squared() > 0.0001:
					sep += diff.normalized() * (min_r - diff.length())
					sep_n += 1
					if sep_n >= 4:
						break
			var move_dir: Vector3 = (dir + sep * 1.4).normalized()
			var next_pos: Vector3 = m.map.clamp_move(mob.pos, mob.pos + move_dir * spd * dt, float(mob.radius) * 0.7)
			# Prevent walking through barricades
			var blocked := false
			for d in defenses:
				if d.kind == "blockade" and next_pos.distance_to(d.pos) < float(d.radius) + float(mob.radius) - 0.12:
					blocked = true
					break
			if not blocked:
				mob.pos = next_pos
				moving = true

		_sync_custom(mob, dt, moving)

	# Ragdoll launch cleanup for fallen swarm bodies
	for f in fallen.duplicate():
		f.vel.y -= 26.0 * dt
		f.pos += f.vel * dt
		if f.pos.y <= 0.0:
			fallen.erase(f)

	_tick_bolts(m, dt)


func _lane_waypoint(mob: Dictionary) -> Vector3:
	var pts: Array = Map.GATES[mob.gate].waypoints
	var wp := clampi(int(mob.wp), 0, pts.size() - 1)
	var dest: Vector3 = pts[wp]
	if mob.pos.distance_to(dest) < 2.1 and wp < pts.size() - 1:
		mob.wp = wp + 1
		dest = pts[mob.wp]
	return dest


func _execute_attack(m, mob: Dictionary, target_kind: String, target_def: Dictionary) -> void:
	var dmg: float = float(mob.dmg) * (0.6 if float(mob.sundered) > 0.0 else 1.0)
	if mob.kind == "sapper":
		# Suicide explosion against barricade, hero, or reliquary
		m.fx.ring(mob.pos, Color("ff5c38"), 4.2)
		m.fx.burst(mob.pos + Vector3.UP * 0.5, Color("ff7838"), 28, 9.0)
		m.fx.sound("quake")
		if target_kind == "defense" and not target_def.is_empty():
			m.defenses.damage_defense(target_def, dmg, m.fx)
		elif target_kind == "reliquary":
			m.damage_reliquary(dmg)
		elif target_kind == "hero":
			m.hurt_hero(mob, dmg * 0.45, true)
		mob.hp = 0.0
		remove_dead(mob)
		return

	if mob.kind == "archer":
		mob.delay = 1.65
		var tpos: Vector3 = Map.RELIQUARY_POS if target_kind == "reliquary" else ((m.hero.position as Vector3) if target_kind == "hero" else (target_def.pos as Vector3))
		var bdir: Vector3 = tpos - (mob.pos as Vector3)
		bdir.y = 0.0
		bdir = bdir.normalized()
		_spawn_bolt(mob.pos + Vector3.UP * 1.1, bdir * 18.0, dmg, target_kind, target_def)
		return

	mob.delay = 1.25 if mob.kind != "boss" else 1.55
	var is_heavy: bool = mob.kind in ["elite", "boar", "boss"]
	if target_kind == "hero":
		m.hurt_hero(mob, dmg, is_heavy)
	elif target_kind == "defense" and not target_def.is_empty():
		m.defenses.damage_defense(target_def, dmg, m.fx)
		# Spike Barricade thorns reflect damage back to melee attackers!
		if target_def.def_id == "barricade":
			m.hit_mob(mob, float(target_def.dmg), ["defense", "thorns"], Vector3.ZERO, target_def)
	elif target_kind == "reliquary":
		m.damage_reliquary(dmg)


func _spawn_bolt(pos: Vector3, vel: Vector3, dmg: float, target_kind: String, target_def: Dictionary) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(0.1, 0.1, 0.85)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("ff5c4a")
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = atan2(-vel.x, -vel.z)
	add_child(mi)
	enemy_bolts.append({"pos": pos, "vel": vel, "dmg": dmg, "target_kind": target_kind, "target_def": target_def, "life": 1.1, "node": mi})


func _tick_bolts(m, dt: float) -> void:
	for b in enemy_bolts.duplicate():
		b.life = float(b.life) - dt
		b.pos += (b.vel as Vector3) * dt
		b.node.position = b.pos
		var flat := Vector3(b.pos.x, 0.0, b.pos.z)
		var hit := false
		if m.respawn_timer <= 0.0 and flat.distance_to(m.hero.position) < 0.9:
			m.hurt_hero(null, float(b.dmg), false)
			hit = true
		elif flat.distance_to(Map.RELIQUARY_POS) < 2.0:
			m.damage_reliquary(float(b.dmg))
			hit = true
		else:
			for d in m.defenses.placed:
				if d.kind in ["blockade", "turret"] and flat.distance_to(d.pos) < float(d.radius) + 0.35:
					m.defenses.damage_defense(d, float(b.dmg), m.fx)
					hit = true
					break
		if hit or float(b.life) <= 0.0:
			if b.node != null and is_instance_valid(b.node):
				b.node.queue_free()
			enemy_bolts.erase(b)


func swarm_list() -> Array:
	var out: Array = []
	for mob in mobs:
		if mob.kind in ["imp", "wolf", "elite", "boar"]:
			out.append(mob)
	for f in fallen:
		if f.kind in ["imp", "wolf", "elite", "boar"]:
			out.append(f)
	return out


func _sync_custom(mob: Dictionary, dt: float, moving: bool) -> void:
	if mob.custom_node == null or not is_instance_valid(mob.custom_node):
		return
	var n: Node3D = mob.custom_node
	n.position = mob.pos
	var d: Vector3 = mob.dir
	if d.length_squared() > 0.001:
		n.rotation.y = atan2(-d.x, -d.z)
	if n.has_method("animate"):
		n.animate(dt, moving, clampf(float(mob.wind), 0.0, 1.0))
	elif moving:
		n.position.y = absf(sin(float(mob.elapsed) * 11.0)) * 0.14


func _build_custom_mob(kind: String) -> Node3D:
	if kind == "boss":
		var cap := Actor.new()
		cap.build("captain")
		cap.scale = Vector3.ONE * 1.48
		return cap
	# Reuse stylized Actor raider rig as base silhouette and equip medieval crossbow or banded powder keg!
	var base := Actor.new()
	base.build("raider")
	base.scale = Vector3.ONE * (0.94 if kind == "archer" else 1.02)
	var wood := StandardMaterial3D.new(); wood.albedo_color = Color("59381f"); wood.roughness = 0.84
	var iron := StandardMaterial3D.new(); iron.albedo_color = Color("282f3a"); iron.metallic = 0.80; iron.roughness = 0.42
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("ff7828"); glow.emission_enabled = true
	glow.emission = Color("ff5c18"); glow.emission_energy_multiplier = 3.2
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	if kind == "archer":
		var cloak := StandardMaterial3D.new(); cloak.albedo_color = Color("442c54"); cloak.roughness = 0.82
		var hood := MeshInstance3D.new()
		var hm := CylinderMesh.new(); hm.top_radius = 0.04; hm.bottom_radius = 0.38; hm.height = 0.44; hm.radial_segments = 8
		hood.mesh = hm; hood.material_override = cloak; hood.position = Vector3(0, 1.56, 0.04)
		base.add_child(hood)
		var stock := MeshInstance3D.new()
		var sm := BoxMesh.new(); sm.size = Vector3(0.12, 0.12, 0.72)
		stock.mesh = sm; stock.material_override = wood; stock.position = Vector3(0.24, 0.92, -0.54)
		base.add_child(stock)
		var prod := MeshInstance3D.new()
		var pm := BoxMesh.new(); pm.size = Vector3(0.76, 0.08, 0.12)
		prod.mesh = pm; prod.material_override = iron; prod.position = Vector3(0.24, 0.94, -0.80)
		base.add_child(prod)
	else:
		# Iron-banded oak blackpowder barrel hoisted overhead with glowing burning fuse
		var keg := MeshInstance3D.new()
		var km := CylinderMesh.new(); km.top_radius = 0.34; km.bottom_radius = 0.34; km.height = 0.72; km.radial_segments = 12
		keg.mesh = km; keg.material_override = wood; keg.position = Vector3(0, 1.78, -0.06)
		base.add_child(keg)
		for hy in [1.56, 1.98]:
			var band := MeshInstance3D.new()
			var bm := TorusMesh.new(); bm.inner_radius = 0.33; bm.outer_radius = 0.37; bm.rings = 16; bm.ring_segments = 6
			band.mesh = bm; band.material_override = iron; band.position = Vector3(0, hy, -0.06)
			base.add_child(band)
		var spark := MeshInstance3D.new()
		var fm := CylinderMesh.new(); fm.top_radius = 0.02; fm.bottom_radius = 0.22; fm.height = 0.45; fm.radial_segments = 8
		spark.mesh = fm; spark.material_override = glow; spark.position = Vector3(0, 2.34, -0.06)
		base.add_child(spark)
	return base
