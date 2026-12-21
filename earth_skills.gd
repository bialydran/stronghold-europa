extends RefCounted

# Active abilities for Earthshatter: Vault Slam (E), Shatter Roar (R), Cataclysm (F).
# Call tick(g, dt) immediately before hammer.tick(g, dt); skip hammer.tick while airborne.
# Call cast(g, key) with 'vault', 'roar', or 'cataclysm', and earn(amount) from kills/perfects.

const VAULT_CD := 5.5
const VAULT_DIST := 6.0
const VAULT_TIME := 0.24
const VAULT_HEIGHT := 2.1
const VAULT_RADIUS := 3.8
const VAULT_DAMAGE := 95.0
const VAULT_WALL_DAMAGE := 55.0

const ROAR_CD := 7.0
const ROAR_RADIUS := 5.6
const ROAR_BRITTLE := 4.0

const ULT_MAX := 100.0
const CATACLYSM_RAYS := 6
const CATACLYSM_LEN := 7.0
const CATACLYSM_PAIR_DELAY := 0.14

const ARENA_X := 17.6
const ARENA_Z := 13.6
const FAULT_MAX_X := 17.8
const FAULT_MAX_Z := 13.8
const WALL_HX := 2.9
const WALL_HZ := 0.98
const WALL_PAD := 0.06

var vault_cd: float = 0.0
var roar_cd: float = 0.0
var ult: float = 0.0
var airborne: bool = false

var _vault_t: float = 0.0
var _vault_start: Vector3 = Vector3.ZERO
var _vault_end: Vector3 = Vector3.ZERO
var _vault_dir: Vector3 = Vector3.FORWARD
var _temp_faults: Array[Dictionary] = []


# Adds or adjusts Cataclysm charge, clamped to [0, 100].
func earn(amount: float) -> void:
	ult = clampf(ult + amount, 0.0, ULT_MAX)


# Triggers 'vault', 'roar', or 'cataclysm' if ready and allowed.
func cast(g, key: String) -> bool:
	if g == null or g.paused or g.over or airborne:
		return false
	match key:
		"vault":
			return _cast_vault(g)
		"roar":
			return _cast_roar(g)
		"cataclysm":
			return _cast_cataclysm(g)
		_:
			return false


# Advances cooldowns, airborne Vault Slam arc, and temporary Cataclysm detonations.
func tick(g, dt: float) -> void:
	if g == null:
		return
	if g.paused or g.over:
		cancel_vault(g)
		if g.over:
			clear_temp_faults()
		return
	var step: float = clampf(dt, 0.0, 0.05)
	vault_cd = maxf(0.0, vault_cd - step)
	roar_cd = maxf(0.0, roar_cd - step)

	if airborne:
		_vault_t = minf(1.0, _vault_t + step / VAULT_TIME)
		var flat_pos: Vector3 = _vault_start.lerp(_vault_end, _vault_t)
		var y: float = 4.0 * _vault_t * (1.0 - _vault_t) * VAULT_HEIGHT
		g.hero.position = Vector3(flat_pos.x, y, flat_pos.z)
		g.hero.rotation.y = atan2(-_vault_dir.x, -_vault_dir.z)
		g.immunity = maxf(g.immunity, 0.08)
		if _vault_t >= 1.0:
			_finish_vault(g)
	elif g.hero.position.y != 0.0:
		var p: Vector3 = g.hero.position
		g.hero.position = Vector3(p.x, 0.0, p.z)

	_tick_temp_faults(g, step)


# Lands the hero safely with zero residual Y without clearing cooldowns or ult.
func cancel_vault(g = null) -> void:
	airborne = false
	_vault_t = 0.0
	if g != null and g.hero != null:
		var p: Vector3 = g.hero.position
		g.hero.position = Vector3(p.x, 0.0, p.z)


# Frees all pending temporary Cataclysm fault visuals without touching g.faults.
func clear_temp_faults() -> void:
	for f in _temp_faults:
		var node: Node3D = f.get("node") as Node3D
		if node != null and is_instance_valid(node):
			node.queue_free()
	_temp_faults.clear()


# Full cleanup for restarts.
func reset(g = null) -> void:
	cancel_vault(g)
	clear_temp_faults()
	vault_cd = 0.0
	roar_cd = 0.0
	ult = 0.0


func _cast_vault(g) -> bool:
	if vault_cd > 0.0 or g.hammer.freeze>0 or g.hammer.dash>0:
		return false
	if not g.hammer.in_cancel_window():
		return false
	var start: Vector3 = _flat(g.hero.position)
	var dir: Vector3 = _aim_dir(g)
	var desired: Vector3 = start + dir * VAULT_DIST
	var end: Vector3 = _safe_landing(g, start, desired, dir)
	if start.distance_to(end) < 0.25:
		return false

	vault_cd = VAULT_CD
	airborne = true
	_vault_t = 0.0
	_vault_start = start
	_vault_end = end
	_vault_dir = dir

	# Clear leftover slide/swing so landing is clean while preserving charging and combo state.
	g.hammer.hitstop = 0.0
	if g.hammer.action != "idle":
		g.hammer.action = "idle"
		g.hammer.frame = 0.0
	g.hammer.facing = dir
	g.hero.position = start
	g.immunity = maxf(g.immunity, 0.08)

	g.fx.sound("vault")
	g.fx.burst(start + Vector3.UP * 0.15, Color("d4b68b"), 8, 4.0)
	return true


func _finish_vault(g) -> void:
	var land: Vector3 = Vector3(_vault_end.x, 0.0, _vault_end.z)
	var dir: Vector3 = _vault_dir
	airborne = false
	_vault_t = 0.0
	g.hero.position = land
	g.hammer.facing = dir

	g.art.swing(land, dir, "overhead", 4.6)
	g.fx.ring(land, g.GOLD, VAULT_RADIUS)
	g.fx.burst(land + Vector3.UP * 0.15, Color("d4b68b"), 14, 7.0)
	g.fx.sound("smash")
	g.shake = maxf(g.shake, 0.14)

	# Ordinary forward fault uses g.place_fault so the existing 4-fault cap applies.
	g.place_fault(land, dir)

	var hits: int = 0
	for m in g.horde.mobs:
		if m.hp <= 0.0:
			continue
		var diff: Vector3 = _flat(m.pos - land)
		var dist: float = diff.length()
		if dist > VAULT_RADIUS + m.radius:
			continue
		var away: Vector3 = diff / dist if dist > 0.001 else dir
		var knock: Vector3 = away * 7.5 + Vector3.UP * 4.5
		if g.heavy(m):
			knock = Vector3.UP * 2.5 if m.kind == "elite" else Vector3.ZERO
		g.hit(m, VAULT_DAMAGE, ["ground", "vault", "heavy"], knock)
		hits += 1

	for w in g.walls.duplicate():
		var offset: Vector3 = w.pos - land
		var close: Vector3 = offset - Vector3(clampf(offset.x, -2.5, 2.5), 0.0, 0.0)
		var d: float = _flat(close).length()
		if d < 1.8 or (d < 3.4 and _flat(close).normalized().dot(dir) > 0.55):
			g.wall_hit(w, VAULT_WALL_DAMAGE)

	if hits > 0:
		g.hammer.gain(10.0)


func _cast_roar(g) -> bool:
	if roar_cd > 0.0:
		return false
	var origin: Vector3 = _flat(g.hero.position)
	roar_cd = ROAR_CD

	var affected: int = 0
	for m in g.horde.mobs:
		if m.hp <= 0.0:
			continue
		var diff: Vector3 = _flat(m.pos - origin)
		var dist: float = diff.length()
		if dist > ROAR_RADIUS + m.radius:
			continue
		m.brittle = maxf(m.brittle, ROAR_BRITTLE)
		affected += 1

		var away: Vector3 = diff / dist if dist > 0.001 else _aim_dir(g)
		if m.kind in ["imp", "wolf"]:
			m.state = "idle"
			m.wind = 0.0
			m.elapsed = 0.0
			m.locked = false
			m.struck = false
			m.stun = maxf(m.stun, 0.65)
			m.recovery = maxf(m.recovery, 0.35)
			m.vel = away * 6.5
		elif m.kind == "elite" and m.state == "wind":
			m.state = "idle"
			m.wind = 0.0
			m.elapsed = 0.0
			m.locked = false
			m.struck = false
			m.stun = maxf(m.stun, 0.45)

	g.fx.ring(origin, Color("8fd8ff"), ROAR_RADIUS)
	g.fx.burst(origin + Vector3.UP * 0.55, Color("9bd8ff"), 10, 5.5)
	g.fx.sound("roar")
	g.shake = maxf(g.shake, 0.09)
	if affected > 0:
		g.hammer.gain(minf(18.0, 4.0 + affected * 1.5))
		g.say("Shatter Roar   %d brittle" % affected, 0.9)
	else:
		g.say("Shatter Roar", 0.7)
	return true


func _cast_cataclysm(g) -> bool:
	if ult < ULT_MAX:
		return false
	var origin: Vector3 = _flat(g.hero.position)
	var base_dir: Vector3 = _aim_dir(g)
	var base_angle: float = atan2(base_dir.z, base_dir.x)
	var rune_idx: int = int(g.rune)

	ult = 0.0
	for i in CATACLYSM_RAYS:
		var ang: float = base_angle + float(i) * (TAU / float(CATACLYSM_RAYS))
		var ray_dir: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
		var end: Vector3 = _clamp_ray_end(origin, ray_dir, CATACLYSM_LEN)
		if origin.distance_to(end) < 0.25:
			continue
		# Opposite rays (0/3, 1/4, 2/5) share the same delay step, 140ms apart.
		var pair_idx: int = i % 3
		_temp_faults.append({
			"a": origin,
			"b": end,
			"timer": float(pair_idx + 1) * CATACLYSM_PAIR_DELAY,
			"rune": rune_idx,
			"node": g.art.fault(origin, end, rune_idx),
		})

	g.fx.ring(origin, g.GOLD, 3.2)
	g.fx.sound("quake")
	g.shake = maxf(g.shake, 0.16)
	g.say("Cataclysm", 1.3)
	return true


func _tick_temp_faults(g, dt: float) -> void:
	if _temp_faults.is_empty():
		return
	var current_rune: int = int(g.rune)
	var due: Array[Dictionary] = []

	for i in range(_temp_faults.size() - 1, -1, -1):
		var f: Dictionary = _temp_faults[i]
		f.timer = float(f.timer) - dt
		if float(f.timer) <= 0.0:
			var node: Node3D = f.get("node") as Node3D
			if node != null and is_instance_valid(node):
				node.queue_free()
			_temp_faults.remove_at(i)
			due.append(f)
		elif int(f.rune) != current_rune:
			var old_node: Node3D = f.get("node") as Node3D
			if old_node != null and is_instance_valid(old_node):
				old_node.queue_free()
			f.rune = current_rune
			f.node = g.art.fault(f.a, f.b, current_rune)

	for f in due:
		g.detonate(f,true)


func _aim_dir(g) -> Vector3:
	var dir: Vector3 = _flat(g.aim)
	if dir.length_squared() < 0.0001:
		dir = _flat(g.hammer.facing)
	if dir.length_squared() < 0.0001:
		return Vector3.FORWARD
	return dir.normalized()


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _safe_landing(g, start: Vector3, desired: Vector3, _dir: Vector3) -> Vector3:
	var p: Vector3 = Vector3(
		clampf(desired.x, -ARENA_X, ARENA_X),
		0.0,
		clampf(desired.z, -ARENA_Z, ARENA_Z)
	)
	var walls: Array = g.walls
	for _pass in 2:
		var moved: bool = false
		for w in walls:
			var wp: Vector3 = w.pos
			if absf(p.x - wp.x) < WALL_HX + WALL_PAD and absf(p.z - wp.z) < WALL_HZ + WALL_PAD:
				p = _push_out_of_wall(p, wp, WALL_PAD)
				p.x = clampf(p.x, -ARENA_X, ARENA_X)
				p.z = clampf(p.z, -ARENA_Z, ARENA_Z)
				moved = true
		if not moved:
			break

	if not _in_wall(walls, p, WALL_PAD):
		return p

	# Fallback: step back toward start if pushed between overlapping obstacles.
	for i in range(1, 17):
		var u: float = 1.0 - float(i) / 16.0
		var candidate: Vector3 = Vector3(
			clampf(lerpf(start.x, desired.x, u), -ARENA_X, ARENA_X),
			0.0,
			clampf(lerpf(start.z, desired.z, u), -ARENA_Z, ARENA_Z)
		)
		if not _in_wall(walls, candidate, WALL_PAD):
			return candidate
	return Vector3(clampf(start.x, -ARENA_X, ARENA_X), 0.0, clampf(start.z, -ARENA_Z, ARENA_Z))


func _in_wall(walls: Array, p: Vector3, pad: float) -> bool:
	for w in walls:
		var wp: Vector3 = w.pos
		if absf(p.x - wp.x) < WALL_HX + pad and absf(p.z - wp.z) < WALL_HZ + pad:
			return true
	return false


func _push_out_of_wall(p: Vector3, wp: Vector3, pad: float) -> Vector3:
	var hx: float = WALL_HX + pad
	var hz: float = WALL_HZ + pad
	var pen_x: float = hx - absf(p.x - wp.x)
	var pen_z: float = hz - absf(p.z - wp.z)
	if pen_z <= pen_x:
		var sign_z: float = -1.0 if p.z < wp.z else 1.0
		return Vector3(p.x, 0.0, wp.z + sign_z * hz)
	var sign_x: float = -1.0 if p.x < wp.x else 1.0
	return Vector3(wp.x + sign_x * hx, 0.0, p.z)


func _clamp_ray_end(origin: Vector3, dir: Vector3, max_len: float) -> Vector3:
	var t: float = max_len
	if dir.x > 0.0001:
		t = minf(t, (FAULT_MAX_X - origin.x) / dir.x)
	elif dir.x < -0.0001:
		t = minf(t, (-FAULT_MAX_X - origin.x) / dir.x)
	if dir.z > 0.0001:
		t = minf(t, (FAULT_MAX_Z - origin.z) / dir.z)
	elif dir.z < -0.0001:
		t = minf(t, (-FAULT_MAX_Z - origin.z) / dir.z)
	t = maxf(0.0, t)
	return origin + dir * t
