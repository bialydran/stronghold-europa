extends Node3D

# Ground loot system for Stronghold Europa:
# - 3 refillable Build-Phase Mana Chests
# - Physical Mana Gems dropped by slain enemies (magnetize + wave-end vacuum)
# - Ground Loot Items with colored rarity beams (hover/approach compare, equip or sell)
# - Persistent Warband gear + Treasury Gold save file

const Data = preload("res://dd_data.gd")
const Map = preload("res://dd_map.gd")
const SAVE_PATH := "user://stronghold_dd.cfg"

var chests: Array[Dictionary] = []
var mana_gems: Array[Dictionary] = []
var ground_loot: Array[Dictionary] = []
var _time: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func build_chests() -> void:
	for c in chests:
		if c.node != null and is_instance_valid(c.node):
			c.node.queue_free()
	chests.clear()
	for i in Map.CHEST_PADS.size():
		var pos: Vector3 = Map.CHEST_PADS[i]
		var node := _make_chest_visual()
		node.position = pos
		add_child(node)
		chests.append({
			"id": i,
			"pos": pos,
			"opened": false,
			"mana": 65,
			"node": node,
			"lid": node.get_node("Lid"),
			"glow": node.get_node("Glow"),
		})


func refill_chests(wave: int) -> void:
	var amount := 65 + mini(110, (wave - 1) * 18)
	for c in chests:
		c.opened = false
		c.mana = amount
		c.lid.rotation.x = 0.0
		c.glow.visible = true


func open_chest(c: Dictionary, fx) -> int:
	if c.opened:
		return 0
	c.opened = true
	c.lid.rotation.x = -1.25
	c.glow.visible = false
	if fx != null:
		fx.ring(c.pos, Color("ffd166"), 2.8)
		fx.burst(c.pos + Vector3.UP * 0.7, Color("56d4ff"), 18, 6.0)
		fx.number(c.pos + Vector3.UP * 1.6, "+%d Mana" % int(c.mana), Color("62d9ff"))
		fx.sound("loot")
	return int(c.mana)


func pick_chest(point: Vector3, max_dist: float = 2.4) -> Dictionary:
	for c in chests:
		if not c.opened and point.distance_to(c.pos) <= max_dist:
			return c
	return {}


func spawn_mana_gem(pos: Vector3, amount: int) -> void:
	if amount <= 0:
		return
	# Cap active gem visuals so 100+ kills stay buttery smooth
	if mana_gems.size() >= 64:
		mana_gems[0].amount = int(mana_gems[0].amount) + amount
		return
	var col := Color("4cc8ff") if amount < 22 else (Color("56e885") if amount < 50 else Color("ffd166"))
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0; cm.bottom_radius = 0.24; cm.height = 0.5; cm.radial_segments = 6
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.9
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	var start := pos + Vector3(_rng.randf_range(-0.6, 0.6), 0.35, _rng.randf_range(-0.6, 0.6))
	mi.position = start
	add_child(mi)
	mana_gems.append({
		"pos": start,
		"vel": Vector3(_rng.randf_range(-2.6, 2.6), 5.5, _rng.randf_range(-2.6, 2.6)),
		"amount": amount,
		"node": mi,
	})


func spawn_loot_drop(pos: Vector3, wave: int, force_min_rarity: int = 0, fx = null) -> Dictionary:
	var item := Data.roll_loot(wave, _rng, force_min_rarity)
	var col: Color = item.color
	var root := Node3D.new()
	var drop_pos := Vector3(pos.x + _rng.randf_range(-0.9, 0.9), 0.0, pos.z + _rng.randf_range(-0.9, 0.9))
	root.position = drop_pos
	add_child(root)

	# Sculpted faceted crystal & gilded ring reliquary drop (instead of a plain cube)
	var box := Node3D.new()
	box.position = Vector3(0, 0.52, 0)
	root.add_child(box)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = col; bmat.roughness = 0.16; bmat.metallic = 0.3
	bmat.emission_enabled = true; bmat.emission = col; bmat.emission_energy_multiplier = 1.6
	for s in [-1.0, 1.0]:
		var gem := MeshInstance3D.new()
		var gm := CylinderMesh.new()
		gm.top_radius = 0.0 if s > 0 else 0.28; gm.bottom_radius = 0.28 if s > 0 else 0.0
		gm.height = 0.42; gm.radial_segments = 6
		gem.mesh = gm; gem.material_override = bmat; gem.position = Vector3(0, s * 0.21, 0)
		box.add_child(gem)
	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new(); rm.inner_radius = 0.34; rm.outer_radius = 0.40; rm.rings = 20; rm.ring_segments = 6
	ring.mesh = rm
	var gmat := StandardMaterial3D.new(); gmat.albedo_color = Color("eab848"); gmat.metallic = 0.85; gmat.roughness = 0.28
	ring.material_override = gmat; ring.rotation.x = 0.55
	box.add_child(ring)

	# Sleek tapered rarity light beam
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02; cm.bottom_radius = 0.20; cm.height = 4.6 + int(item.rarity) * 0.9; cm.radial_segments = 10
	beam.mesh = cm
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(col.r, col.g, col.b, 0.28)
	pmat.emission_enabled = true; pmat.emission = col; pmat.emission_energy_multiplier = 2.0
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	beam.material_override = pmat
	beam.position = Vector3(0, cm.height * 0.5, 0)
	root.add_child(beam)

	var drop := {"pos": drop_pos, "item": item, "node": root, "box": box}
	ground_loot.append(drop)
	if fx != null:
		fx.ring(drop_pos, col, 2.0)
	return drop


func pick_loot(point: Vector3, max_dist: float = 2.4) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for l in ground_loot:
		var d := point.distance_to(l.pos)
		if d < best_d:
			best_d = d
			best = l
	return best


func nearest_loot(hero_pos: Vector3, max_dist: float = 3.2) -> Dictionary:
	return pick_loot(hero_pos, max_dist)


func remove_loot(drop: Dictionary) -> void:
	if drop.is_empty():
		return
	if drop.node != null and is_instance_valid(drop.node):
		drop.node.queue_free()
	ground_loot.erase(drop)


func auto_sell_all_loot() -> Dictionary:
	var total_gold := 0
	var total_mana := 0
	var count := ground_loot.size()
	for l in ground_loot:
		total_gold += int(l.item.gold)
		total_mana += int(l.item.mana_value)
		if l.node != null and is_instance_valid(l.node):
			l.node.queue_free()
	ground_loot.clear()
	return {"count": count, "gold": total_gold, "mana": total_mana}


func vacuum_all_mana() -> int:
	var gained := 0
	for g in mana_gems:
		gained += int(g.amount)
		if g.node != null and is_instance_valid(g.node):
			g.node.queue_free()
	mana_gems.clear()
	return gained


func tick(hero_pos: Vector3, dt: float, in_build_phase: bool, fx) -> int:
	_time += dt
	var collected_mana := 0

	for c in chests:
		if not c.opened:
			c.glow.rotation.y += dt * 1.8
			c.glow.position.y = 1.48 + sin(_time * 2.8 + float(c.id)) * 0.09
			if in_build_phase and hero_pos.distance_to(c.pos) <= 2.3:
				collected_mana += open_chest(c, fx)

	for g in mana_gems.duplicate():
		var pos: Vector3 = g.pos
		var vel: Vector3 = g.vel
		if pos.y > 0.35 or vel.y > 0.0:
			vel.y -= 18.0 * dt
			pos += vel * dt
			if pos.y <= 0.35:
				pos.y = 0.35
				vel = Vector3.ZERO
			g.vel = vel
		var flat_dist := Vector3(pos.x, 0.0, pos.z).distance_to(hero_pos)
		if flat_dist < 5.5:
			var pull := (hero_pos + Vector3.UP * 0.8 - pos).normalized() * 16.0 * dt
			pos += pull
		g.pos = pos
		g.node.position = pos + Vector3(0, sin(_time * 4.0 + pos.x) * 0.08, 0)
		g.node.rotation.y += dt * 3.0
		if flat_dist < 1.15:
			collected_mana += int(g.amount)
			g.node.queue_free()
			mana_gems.erase(g)
			if fx != null:
				fx.sound("click")

	for l in ground_loot:
		l.box.rotation.y += dt * 1.4
		l.box.position.y = 0.32 + sin(_time * 3.2 + l.pos.x) * 0.08

	return collected_mana


static func save_warband(warband_gear: Array, gold: int, best_wave: int) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("warband", "gear", warband_gear)
	cfg.set_value("warband", "gold", gold)
	cfg.set_value("warband", "best_wave", best_wave)
	cfg.save(SAVE_PATH)


static func load_warband() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return {}
	return {
		"gear": cfg.get_value("warband", "gear", []),
		"gold": int(cfg.get_value("warband", "gold", 0)),
		"best_wave": int(cfg.get_value("warband", "best_wave", 0)),
	}


func _make_chest_visual() -> Node3D:
	# Arched-lid iron-banded oak treasure chest with brass lockplate & faceted sapphire mana crystal
	var root := Node3D.new()
	var wood := StandardMaterial3D.new(); wood.albedo_color = Color("52321b"); wood.roughness = 0.84
	var iron := StandardMaterial3D.new(); iron.albedo_color = Color("282e38"); iron.metallic = 0.80; iron.roughness = 0.42
	var gold := StandardMaterial3D.new(); gold.albedo_color = Color("e4b64c"); gold.roughness = 0.26; gold.metallic = 0.86
	var crystal_mat := StandardMaterial3D.new()
	crystal_mat.albedo_color = Color("54d4ff"); crystal_mat.roughness = 0.14; crystal_mat.metallic = 0.22
	crystal_mat.emission_enabled = true; crystal_mat.emission = Color("36baff"); crystal_mat.emission_energy_multiplier = 2.2

	var base := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(1.26, 0.62, 0.84)
	base.mesh = bm; base.material_override = wood; base.position = Vector3(0, 0.31, 0)
	root.add_child(base)

	# Forged iron straps + gold rim + brass lockplate
	for sx in [-0.46, 0.46]:
		var strap := MeshInstance3D.new()
		var sm := BoxMesh.new(); sm.size = Vector3(0.11, 0.64, 0.88)
		strap.mesh = sm; strap.material_override = iron; strap.position = Vector3(sx, 0.32, 0)
		root.add_child(strap)
	var trim := MeshInstance3D.new()
	var tm := BoxMesh.new(); tm.size = Vector3(1.32, 0.10, 0.90)
	trim.mesh = tm; trim.material_override = gold; trim.position = Vector3(0, 0.60, 0)
	root.add_child(trim)
	var lock := MeshInstance3D.new()
	var lkm := BoxMesh.new(); lkm.size = Vector3(0.22, 0.24, 0.08)
	lock.mesh = lkm; lock.material_override = gold; lock.position = Vector3(0, 0.56, 0.44)
	root.add_child(lock)

	# Curved barrel-vault oak lid with iron bands
	var lid_pivot := Node3D.new()
	lid_pivot.name = "Lid"
	lid_pivot.position = Vector3(0, 0.62, -0.42)
	root.add_child(lid_pivot)
	var arch := MeshInstance3D.new()
	var am := CylinderMesh.new(); am.top_radius = 0.41; am.bottom_radius = 0.41; am.height = 1.24; am.radial_segments = 12
	arch.mesh = am; arch.material_override = wood; arch.rotation.z = PI * 0.5; arch.position = Vector3(0, 0.04, 0.42)
	lid_pivot.add_child(arch)
	for sx in [-0.46, 0.46]:
		var lband := MeshInstance3D.new()
		var lbm := CylinderMesh.new(); lbm.top_radius = 0.43; lbm.bottom_radius = 0.43; lbm.height = 0.11; lbm.radial_segments = 12
		lband.mesh = lbm; lband.material_override = iron; lband.rotation.z = PI * 0.5; lband.position = Vector3(sx, 0.04, 0.42)
		lid_pivot.add_child(lband)

	# Floating faceted mana crystal above unopened chest
	var glow := Node3D.new()
	glow.name = "Glow"
	glow.position = Vector3(0, 1.48, 0)
	root.add_child(glow)
	for s in [-1.0, 1.0]:
		var gem := MeshInstance3D.new()
		var gm := CylinderMesh.new()
		gm.top_radius = 0.0 if s > 0 else 0.22; gm.bottom_radius = 0.22 if s > 0 else 0.0
		gm.height = 0.36; gm.radial_segments = 6
		gem.mesh = gm; gem.material_override = crystal_mat; gem.position = Vector3(0, s * 0.18, 0)
		glow.add_child(gem)
	return root
