extends RefCounted

const CELL := 2.0
const NEIGHBOR_LIMIT := 8
const RAM_HALF_WIDTH := 1.7
const STATS := {
	"imp": [100.0, 35.0, 0.43],
	"wolf": [150.0, 55.0, 0.52],
	"elite": [720.0, 200.0, 0.9],
	"boar": [2400.0, 480.0, 1.15],
}

const ARENA_MIN_X := -18.0
const ARENA_MAX_X := 18.0
const ARENA_MIN_Z := -14.0
const ARENA_MAX_Z := 14.0
const WALL_HALF_X := 2.5
const WALL_HALF_Z := 0.55

const _GRID_CELL := 2.0
const _GRID_INV := 0.5
const _GRID_W := 19
const _GRID_H := 15
const _GRID_SIZE := 285
const _SEP_NEIGHBOR_CAP := 8

const _KIND_IMP := 0
const _KIND_WOLF := 1
const _KIND_ELITE := 2
const _KIND_BOAR := 3

const _KIND_MASS := [1.0, 1.5, 4.0, 8.0]

var mobs: Array[Dictionary] = []
var _next_id := 0
var _grid: Dictionary = {}

# Reusable flat spatial grid and per-tick SoA caches (zero per-tick allocations).
var _grid_head := PackedInt32Array()
var _grid_next := PackedInt32Array()
var _px := PackedFloat32Array()
var _pz := PackedFloat32Array()
var _rad := PackedFloat32Array()
var _mid := PackedInt32Array()
var _mass := PackedFloat32Array()
var _kind_id := PackedByteArray()
var _alive := PackedByteArray()
var _sep_xb := PackedFloat32Array()
var _sep_zb := PackedFloat32Array()
var _dep_xb := PackedFloat32Array()
var _dep_zb := PackedFloat32Array()
var _hp_dirty := false

# Per-tick wall rect cache (refreshed immediately if a boar destroys a wall).
var _wx := PackedFloat32Array()
var _wz := PackedFloat32Array()
var _wall_count := 0

# Scratch outputs for allocation-free wall-steering math.
var _det_x := 0.0
var _det_z := 0.0


func _init() -> void:
	_grid_head.resize(_GRID_SIZE)
	_grid_head.fill(-1)


func spawn(kind: String, p: Vector3) -> Dictionary:
	var stats: Array = STATS[kind]
	_next_id += 1
	var mob := {
		"id": _next_id, "kind": kind, "pos": p, "dir": Vector3.FORWARD,
		"wind": 0.0, "stun": 0.0, "shock": 0.0, "brittle": 0.0,
		"hp": stats[0], "max_hp": stats[0], "posture": stats[1],
		"max_posture": stats[1], "freeze": 0.0, "slow": 0.0,
		"vel": Vector3.ZERO, "state": "idle", "target": p, "radius": stats[2],
		"elapsed": 0.0, "recovery": 0.0, "locked": false, "struck": false,
		"bowl_cooldown": 0.0,
	}
	mobs.append(mob)
	return mob


func tick(g, dt: float) -> void:
	var hero: Vector3 = g.hero.position
	var hero_x := hero.x
	var hero_z := hero.z
	var imp_attackers := 0
	var count := mobs.size()
	if count == 0:
		return

	_sync_walls(g)
	_ensure_buffers(count)
	_grid_head.fill(-1)
	_hp_dirty = false

	for i in range(count):
		var mob: Dictionary = mobs[i]
		if mob.hp <= 0.0:
			_alive[i] = 0
			continue
		_alive[i] = 1

		var stun: float = mob.stun
		if stun > 0.0:
			stun = maxf(0.0, stun - dt)
			mob.stun = stun
		if mob.shock > 0.0:
			mob.shock = maxf(0.0, mob.shock - dt)
		if mob.brittle > 0.0:
			mob.brittle = maxf(0.0, mob.brittle - dt)
		if mob.freeze > 0.0:
			mob.freeze = maxf(0.0, mob.freeze - dt)
		if mob.slow > 0.0:
			mob.slow = maxf(0.0, mob.slow - dt)
		if mob.recovery > 0.0:
			mob.recovery = maxf(0.0, mob.recovery - dt)
		if mob.bowl_cooldown > 0.0:
			mob.bowl_cooldown = maxf(0.0, mob.bowl_cooldown - dt)

		if stun > 0.0:
			_idle(mob)
		var kind: String = mob.kind
		var kid := _KIND_IMP
		if kind != "imp":
			if kind == "wolf":
				kid = _KIND_WOLF
			elif kind == "elite":
				kid = _KIND_ELITE
			else:
				kid = _KIND_BOAR
		elif mob.state == "wind":
			imp_attackers += 1

		var p: Vector3 = mob.pos
		_px[i] = p.x
		_pz[i] = p.z
		_rad[i] = mob.radius
		_mid[i] = int(mob.id)
		_kind_id[i] = kid
		_mass[i] = _KIND_MASS[kid]
		_sep_xb[i] = 0.0
		_sep_zb[i] = 0.0
		_dep_xb[i] = 0.0
		_dep_zb[i] = 0.0

		var cell_idx := _grid_index(p.x, p.z)
		_grid_next[i] = _grid_head[cell_idx]
		_grid_head[cell_idx] = i

	_separation_pass()

	for i in range(count):
		var mob: Dictionary = mobs[i]
		if mob.hp <= 0.0 or mob.freeze > 0.0:
			continue
		var velocity: Vector3 = mob.vel
		var p: Vector3 = mob.pos
		if velocity.x != 0.0 or velocity.y != 0.0 or velocity.z != 0.0 or p.y > 0.0:
			var vx := velocity.x
			var vz := velocity.z
			var vy := velocity.y
			var h2 := vx * vx + vz * vz
			if h2 > 0.01:
				var speed_len := sqrt(h2)
				var blocked := _move_xz(mob, p.x, p.y, p.z, vx * dt, vz * dt, mob.radius)
				p = mob.pos
				if blocked:
					if h2 >= 64.0:
						g.hit(mob, speed_len * 4.0, ["wall_splat"], Vector3.ZERO)
						_hp_dirty = true
						if mob.hp <= 0.0:
							_alive[i] = 0
					vx = 0.0
					vz = 0.0
				else:
					if h2 >= 100.0:
						_bowl_idx(g, i, p.x, p.y, p.z, mob.radius, vx, vz, speed_len)
					var next_len := maxf(0.0, speed_len - 19.0 * dt)
					var scale := next_len / speed_len
					vx *= scale
					vz *= scale
			if p.y > 0.0 or vy > 0.0:
				vy -= 24.0 * dt
				p.y = maxf(0.0, p.y + vy * dt)
				mob.pos = p
				if p.y <= 0.0:
					vy = 0.0
			else:
				vy = 0.0
			if velocity.x != vx or velocity.y != vy or velocity.z != vz:
				mob.vel = Vector3(vx, vy, vz)
		if mob.hp <= 0.0 or mob.stun > 0.0 or mob.freeze > 0.0 or p.y > 0.05:
			continue
		if mob.state == "idle":
			var kid := _kind_id[i]
			if _chase_idx(g, i, mob, kid, p.x, p.y, p.z, hero, hero_x, hero_z, dt, imp_attackers < 3) and kid == _KIND_IMP:
				imp_attackers += 1
		else:
			if _attack(g, mob, hero, dt) and _kind_id[i] == _KIND_IMP:
				imp_attackers -= 1


func _chase_idx(
	g, idx: int, mob: Dictionary, kid: int,
	px: float, py: float, pz: float,
	hero: Vector3, hero_x: float, hero_z: float,
	dt: float, imp_slot: bool
) -> bool:
	var tx := hero_x - px
	var tz := hero_z - pz
	var dist2 := tx * tx + tz * tz
	var distance := sqrt(dist2)
	var hx := 0.0
	var hz := 0.0
	if distance > 0.00001:
		var inv_d := 1.0 / distance
		hx = tx * inv_d
		hz = tz * inv_d

	var range_limit := 1.55
	var speed := 4.6
	match kid:
		_KIND_WOLF:
			range_limit = 5.2
			speed = 6.5
		_KIND_ELITE:
			range_limit = 3.3
			speed = 3.0
		_KIND_BOAR:
			range_limit = 12.0
			speed = 3.7

	var radius: float = mob.radius
	var recovery: float = mob.recovery
	var wolf_wall_blocked := false
	if kid == _KIND_WOLF and distance <= range_limit and recovery <= 0.0:
		wolf_wall_blocked = _segment_hits_wall(px, pz, hero_x, hero_z, radius * 0.7)

	if distance <= range_limit and recovery <= 0.0 and (kid != _KIND_IMP or imp_slot) and not wolf_wall_blocked:
		if hx != 0.0 or hz != 0.0:
			mob.dir = Vector3(hx, 0.0, hz)
		mob.target = hero
		if kid == _KIND_BOAR and distance > 4.1:
			mob.target = _endpoint(mob.pos, hero, 3.0, 15.0)
		mob.state = "stomp" if kid == _KIND_BOAR and distance <= 4.1 else "wind"
		mob.elapsed = 0.0
		return true

	var mid := _mid[idx]
	var side := 1.0 if (mid & 1) == 0 else -1.0
	var detour_wall := -1
	if kid != _KIND_BOAR or distance > range_limit or recovery > 0.0:
		detour_wall = _find_detour_wall(px, pz, hero_x, hero_z, radius, minf(distance, 8.5))

	if detour_wall >= 0:
		_compute_wall_detour(detour_wall, px, pz, hero_x, hero_z, radius, side)
		hx = _det_x
		hz = _det_z
	elif kid == _KIND_WOLF:
		# Pick the clearer flank side so wolves arc cleanly around edges instead of hugging boundaries.
		var flank_side := _choose_wolf_side(px, pz, hx, hz, radius, side)
		var perp_x := -hz * flank_side
		var perp_z := hx * flank_side
		if distance > range_limit:
			var arc := clampf((distance - range_limit) / 4.5, 0.35, 0.85)
			hx += perp_x * arc
			hz += perp_z * arc
			var hl := sqrt(hx * hx + hz * hz)
			if hl > 0.0001:
				hx /= hl
				hz /= hl
		elif recovery > 0.0:
			# Peel laterally after a lunge so the next attack comes from a flank angle.
			var radial := 0.25 if distance > 3.2 else -0.45
			hx = hx * radial + perp_x * 0.95
			hz = hz * radial + perp_z * 0.95
			var hl := sqrt(hx * hx + hz * hz)
			if hl > 0.0001:
				hx /= hl
				hz /= hl
		elif distance < 1.35:
			hx = 0.0
			hz = 0.0
	elif distance < 1.35:
		hx = 0.0
		hz = 0.0
	elif kid == _KIND_IMP:
		if (not imp_slot or recovery > 0.0) and distance < 3.6:
			# Waiting imps wrap around the flanks instead of piling into the front attackers.
			var wrap_x := -hz * side
			var wrap_z := hx * side
			var radial := 0.15 if distance < 2.4 else 0.55
			hx = hx * radial + wrap_x * 0.9
			hz = hz * radial + wrap_z * 0.9
			var hl := sqrt(hx * hx + hz * hz)
			if hl > 0.0001:
				hx /= hl
				hz /= hl
		elif distance > 2.0:
			# Vary approach angles so the back ranks flow around a blocked front.
			var flank := float((mid % 7) - 3) * 0.18
			var fx := hx - hz * flank
			var fz := hz + hx * flank
			var fl := sqrt(fx * fx + fz * fz)
			if fl > 0.0001:
				hx = fx / fl
				hz = fz / fl
	elif kid == _KIND_ELITE and distance > 2.4:
		# Subtle spread helps multiple elites fan out instead of stacking one slam ring.
		var e_flank := float((mid % 5) - 2) * 0.14
		var efx := hx - hz * e_flank
		var efz := hz + hx * e_flank
		var efl := sqrt(efx * efx + efz * efz)
		if efl > 0.0001:
			hx = efx / efl
			hz = efz / efl

	var sx := _sep_xb[idx]
	var sz := _sep_zb[idx]
	var sl2 := sx * sx + sz * sz
	if sl2 > 1.0:
		var inv_s := 1.0 / sqrt(sl2)
		sx *= inv_s
		sz *= inv_s

	var sep_weight := 2.4 if kid == _KIND_IMP or kid == _KIND_WOLF else (1.7 if kid == _KIND_ELITE else 1.2)
	var st_x := hx + sx * sep_weight
	var st_z := hz + sz * sep_weight
	var st_len2 := st_x * st_x + st_z * st_z
	if st_len2 > 1.0:
		var inv_st := 1.0 / sqrt(st_len2)
		st_x *= inv_st
		st_z *= inv_st
		st_len2 = 1.0

	var move_scale := speed * dt * (0.6 if mob.slow > 0.0 else 1.0)
	var step_x := 0.0
	var step_z := 0.0
	if st_len2 > 0.01:
		var st_len := sqrt(st_len2)
		mob.dir = Vector3(st_x / st_len, 0.0, st_z / st_len)
		step_x = st_x * move_scale
		step_z = st_z * move_scale

	var dep_x := _dep_xb[idx]
	var dep_z := _dep_zb[idx]
	var dep_len2 := dep_x * dep_x + dep_z * dep_z
	if dep_len2 > 0.000025:
		var dep_len := sqrt(dep_len2)
		var dep_push := minf(dep_len * 0.35, minf(0.22, move_scale * 0.85))
		var ds := dep_push / dep_len
		step_x += dep_x * ds
		step_z += dep_z * ds

	if step_x * step_x + step_z * step_z > 0.000001:
		var blocked := _move_xz(mob, px, py, pz, step_x, step_z, radius)
		if blocked:
			var np: Vector3 = mob.pos
			var moved_x := np.x - px
			var moved_z := np.z - pz
			var wanted_len2 := step_x * step_x + step_z * step_z
			if moved_x * moved_x + moved_z * moved_z < wanted_len2 * 0.25:
				var hit_wall := _blocking_wall_index(px + step_x, pz + step_z, radius)
				var slide_len := sqrt(wanted_len2) * 0.85
				if hit_wall >= 0:
					_compute_wall_detour(hit_wall, px, pz, hero_x, hero_z, radius, side)
					if _move_xz(mob, np.x, py, np.z, _det_x * slide_len, _det_z * slide_len, radius):
						_move_xz(mob, np.x, py, np.z, -_det_x * slide_len, -_det_z * slide_len, radius)
				else:
					var px_dir := -st_z * side
					var pz_dir := st_x * side
					var pl := sqrt(px_dir * px_dir + pz_dir * pz_dir)
					if pl > 0.0001:
						px_dir /= pl
						pz_dir /= pl
						if _move_xz(mob, np.x, py, np.z, px_dir * slide_len, pz_dir * slide_len, radius):
							_move_xz(mob, np.x, py, np.z, -px_dir * slide_len, -pz_dir * slide_len, radius)
	return false


func _attack(g, mob: Dictionary, hero: Vector3, dt: float) -> bool:
	var kind: String = mob.kind
	if mob.state == "rush":
		var previous: Vector3 = mob.pos
		var step := _flat(mob.target - previous).limit_length(
			(23.0 if kind == "boar" else 19.0) * dt * _speed_scale(mob)
		)
		var wall = _blocking_wall(g, previous + step, mob.radius)
		if wall != null and kind == "boar":
			g.wall_hit(wall, 220.0)
			_sync_walls(g)
		var blocked := wall != null or _move(g, mob, step)
		var current: Vector3 = mob.pos
		var reach := RAM_HALF_WIDTH if kind == "boar" else 1.05
		if not mob.struck and _segment_distance(hero, previous, current) <= reach:
			mob.struck = true
			g.hurt(mob, 38 if kind == "boar" else 16, kind == "boar")
		if blocked or _flat(mob.target - current).length_squared() < 0.0025 or current == previous:
			_finish(mob, 1.0)
		return false

	mob.elapsed += dt
	var duration := 0.48
	match kind:
		"wolf":
			duration = 0.65
			if not mob.locked:
				mob.target = _endpoint(mob.pos, hero, 1.0, 7.0)
				if mob.elapsed + 0.00001 >= 0.5:
					mob.locked = true
					g.fx.sound("lock")
		"elite":
			duration = 0.9
			mob.target = mob.pos
		"boar":
			duration = 1.1 if mob.state == "stomp" else 1.6
			if mob.state == "stomp":
				mob.target = mob.pos
		"imp":
			mob.target = hero
	var direction := _flat(mob.target - mob.pos).normalized()
	if direction != Vector3.ZERO:
		mob.dir = direction
	mob.wind = minf(1.0, mob.elapsed / duration)
	if mob.elapsed + 0.00001 < duration:
		return false
	if kind == "wolf" or (kind == "boar" and mob.state == "wind"):
		mob.state = "rush"
		mob.wind = 1.0
		return false

	var reach := 1.85
	var damage := 9
	if kind == "elite":
		reach = 3.8
		damage = 28
	elif kind == "boar":
		reach = 4.5
		damage = 32
	if _flat(hero - mob.pos).length_squared() <= reach * reach:
		g.hurt(mob, damage, kind != "imp")
	_finish(mob, 0.85 if kind == "imp" else 1.15)
	return true


func _idle(mob: Dictionary) -> void:
	mob.state = "idle"
	mob.wind = 0.0
	mob.elapsed = 0.0
	mob.locked = false
	mob.struck = false


func _finish(mob: Dictionary, recovery: float) -> void:
	_idle(mob)
	mob.recovery = recovery


func _move(g, mob: Dictionary, step: Vector3) -> bool:
	_sync_walls(g)
	var p: Vector3 = mob.pos
	return _move_xz(mob, p.x, p.y, p.z, step.x, step.z, mob.radius)


func _move_xz(mob: Dictionary, px: float, py: float, pz: float, sx: float, sz: float, radius: float) -> bool:
	var nx := clampf(px + sx, ARENA_MIN_X, ARENA_MAX_X)
	var nz := clampf(pz + sz, ARENA_MIN_Z, ARENA_MAX_Z)
	if _blocking_wall_index(nx, nz, radius) < 0:
		mob.pos = Vector3(nx, py, nz)
		return false
	if nx != px and _blocking_wall_index(nx, pz, radius) < 0:
		mob.pos = Vector3(nx, py, pz)
	elif nz != pz and _blocking_wall_index(px, nz, radius) < 0:
		mob.pos = Vector3(px, py, nz)
	return true


func _blocking_wall(g, p: Vector3, radius: float):
	for wall in g.walls:
		var wp: Vector3 = wall.pos
		if absf(p.x - wp.x) < WALL_HALF_X + radius and absf(p.z - wp.z) < WALL_HALF_Z + radius:
			return wall
	return null


func _blocking_wall_index(px: float, pz: float, radius: float) -> int:
	var hx := WALL_HALF_X + radius
	var hz := WALL_HALF_Z + radius
	for w in range(_wall_count):
		if absf(px - _wx[w]) < hx and absf(pz - _wz[w]) < hz:
			return w
	return -1


func _sync_walls(g) -> void:
	var walls: Array = g.walls
	var n := walls.size()
	if _wx.size() < n:
		_wx.resize(n)
		_wz.resize(n)
	_wall_count = n
	for w in range(n):
		var wp: Vector3 = walls[w].pos
		_wx[w] = wp.x
		_wz[w] = wp.z


func _segment_hits_wall(ax: float, az: float, bx: float, bz: float, pad: float) -> bool:
	if _wall_count == 0:
		return false
	var hx := WALL_HALF_X + pad
	var hz := WALL_HALF_Z + pad
	var min_x := minf(ax, bx)
	var max_x := maxf(ax, bx)
	var min_z := minf(az, bz)
	var max_z := maxf(az, bz)
	var dx := bx - ax
	var dz := bz - az
	for w in range(_wall_count):
		var wx := _wx[w]
		var wz := _wz[w]
		if max_x < wx - hx or min_x > wx + hx or max_z < wz - hz or min_z > wz + hz:
			continue
		var t_min := 0.0
		var t_max := 1.0
		if absf(dx) < 0.00001:
			if absf(ax - wx) >= hx:
				continue
		else:
			var tx1 := (wx - hx - ax) / dx
			var tx2 := (wx + hx - ax) / dx
			if tx1 > tx2:
				var tmp := tx1
				tx1 = tx2
				tx2 = tmp
			t_min = maxf(t_min, tx1)
			t_max = minf(t_max, tx2)
			if t_min > t_max:
				continue
		if absf(dz) < 0.00001:
			if absf(az - wz) >= hz:
				continue
		else:
			var tz1 := (wz - hz - az) / dz
			var tz2 := (wz + hz - az) / dz
			if tz1 > tz2:
				var tmp := tz1
				tz1 = tz2
				tz2 = tmp
			t_min = maxf(t_min, tz1)
			t_max = minf(t_max, tz2)
			if t_min > t_max:
				continue
		return true
	return false


func _find_detour_wall(px: float, pz: float, gx: float, gz: float, radius: float, lookahead: float) -> int:
	if _wall_count == 0:
		return -1
	var dx := gx - px
	var dz := gz - pz
	var dist2 := dx * dx + dz * dz
	if dist2 < 0.01:
		return -1
	var dist := sqrt(dist2)
	var use_len := minf(dist, lookahead)
	var s := use_len / dist
	var ex := px + dx * s
	var ez := pz + dz * s
	var hx := WALL_HALF_X + radius + 0.08
	var hz := WALL_HALF_Z + radius + 0.08
	var min_x := minf(px, ex)
	var max_x := maxf(px, ex)
	var min_z := minf(pz, ez)
	var max_z := maxf(pz, ez)
	var sdx := ex - px
	var sdz := ez - pz
	var best_w := -1
	var best_t := 2.0
	for w in range(_wall_count):
		var wx := _wx[w]
		var wz := _wz[w]
		if max_x < wx - hx or min_x > wx + hx or max_z < wz - hz or min_z > wz + hz:
			continue
		var t_min := 0.0
		var t_max := 1.0
		if absf(sdx) < 0.00001:
			if absf(px - wx) >= hx:
				continue
		else:
			var tx1 := (wx - hx - px) / sdx
			var tx2 := (wx + hx - px) / sdx
			if tx1 > tx2:
				var tmp := tx1
				tx1 = tx2
				tx2 = tmp
			t_min = maxf(t_min, tx1)
			t_max = minf(t_max, tx2)
			if t_min > t_max:
				continue
		if absf(sdz) < 0.00001:
			if absf(pz - wz) >= hz:
				continue
		else:
			var tz1 := (wz - hz - pz) / sdz
			var tz2 := (wz + hz - pz) / sdz
			if tz1 > tz2:
				var tmp := tz1
				tz1 = tz2
				tz2 = tmp
			t_min = maxf(t_min, tz1)
			t_max = minf(t_max, tz2)
			if t_min > t_max:
				continue
		if t_min < best_t:
			best_t = t_min
			best_w = w
	return best_w


func _compute_wall_detour(w: int, px: float, pz: float, gx: float, gz: float, radius: float, side: float) -> void:
	var wx := _wx[w]
	var wz := _wz[w]
	var hx := WALL_HALF_X + radius + 0.45
	var hz := WALL_HALF_Z + radius + 0.45
	var tx := 0.0
	var tz := 0.0
	var goal_z_sign := 1.0 if gz >= wz else -1.0
	var goal_x_sign := 1.0 if gx >= wx else -1.0
	var clear_x := WALL_HALF_X + radius + 0.08
	var clear_z := WALL_HALF_Z + radius + 0.08
	if absf(pz - wz) >= WALL_HALF_Z + radius:
		var left_x := wx - hx
		var right_x := wx + hx
		var cost_l := absf(px - left_x) + absf(gx - left_x)
		var cost_r := absf(px - right_x) + absf(gx - right_x)
		if left_x < ARENA_MIN_X + 0.4 or _blocking_wall_index(left_x, wz, radius) >= 0:
			cost_l += 100.0
		if right_x > ARENA_MAX_X - 0.4 or _blocking_wall_index(right_x, wz, radius) >= 0:
			cost_r += 100.0
		var pick_x := left_x if (cost_l + 0.15 * side < cost_r) else right_x
		if absf(px - wx) >= clear_x:
			# Already clear of the wall end horizontally: move past the wall instead of cutting back into the corner.
			tx = px
			tz = wz + goal_z_sign * hz
		else:
			tx = pick_x
			tz = wz - goal_z_sign * (WALL_HALF_Z + radius + 0.3)
	else:
		var top_z := wz - hz
		var bot_z := wz + hz
		var cost_t := absf(pz - top_z) + absf(gz - top_z)
		var cost_b := absf(pz - bot_z) + absf(gz - bot_z)
		if top_z < ARENA_MIN_Z + 0.4 or _blocking_wall_index(wx, top_z, radius) >= 0:
			cost_t += 100.0
		if bot_z > ARENA_MAX_Z - 0.4 or _blocking_wall_index(wx, bot_z, radius) >= 0:
			cost_b += 100.0
		var pick_z := top_z if (cost_t + 0.15 * side < cost_b) else bot_z
		if absf(pz - wz) >= clear_z:
			tx = wx + goal_x_sign * hx
			tz = pz
		else:
			tx = wx - goal_x_sign * (WALL_HALF_X + radius + 0.3)
			tz = pick_z
	var dx := tx - px
	var dz := tz - pz
	var dl := sqrt(dx * dx + dz * dz)
	if dl > 0.0001:
		_det_x = dx / dl
		_det_z = dz / dl
	else:
		_det_x = side
		_det_z = 0.0


func _choose_wolf_side(px: float, pz: float, hx: float, hz: float, radius: float, pref_side: float) -> float:
	var sx := -hz * pref_side
	var sz := hx * pref_side
	var probe := 3.2
	var ax := px + sx * probe
	var az := pz + sz * probe
	var pref_bad := ax < ARENA_MIN_X + 1.0 or ax > ARENA_MAX_X - 1.0 or az < ARENA_MIN_Z + 1.0 or az > ARENA_MAX_Z - 1.0 or _blocking_wall_index(ax, az, radius) >= 0
	if not pref_bad:
		return pref_side
	var alt := -pref_side
	var bx := px - sx * probe
	var bz := pz - sz * probe
	var alt_bad := bx < ARENA_MIN_X + 1.0 or bx > ARENA_MAX_X - 1.0 or bz < ARENA_MIN_Z + 1.0 or bz > ARENA_MAX_Z - 1.0 or _blocking_wall_index(bx, bz, radius) >= 0
	return alt if not alt_bad else pref_side


func _separation_pass() -> void:
	# Symmetric half-neighborhood pass: visits 5 cells instead of 9 and computes each pair once.
	for cz in range(_GRID_H):
		var row := cz * _GRID_W
		var has_next_row := cz + 1 < _GRID_H
		var next_row := (cz + 1) * _GRID_W
		for cx in range(_GRID_W):
			var head := _grid_head[row + cx]
			if head < 0:
				continue
			var i := head
			while i >= 0:
				var mx := _px[i]
				var mz := _pz[i]
				var mr := _rad[i]
				var mm := _mass[i]
				var mid_i := _mid[i]
				var j := _grid_next[i]
				var checked := 0
				while j >= 0 and checked < _SEP_NEIGHBOR_CAP:
					var ox := mx - _px[j]
					var oz := mz - _pz[j]
					var reach := mr + _rad[j] + 0.26
					var d2 := ox * ox + oz * oz
					if d2 < reach * reach:
						_sep_pair_hit(i, j, ox, oz, d2, reach, reach - 0.26, mm, mid_i)
					j = _grid_next[j]
					checked += 1
				if cx + 1 < _GRID_W:
					j = _grid_head[row + cx + 1]
					checked = 0
					while j >= 0 and checked < _SEP_NEIGHBOR_CAP:
						var ox := mx - _px[j]
						var oz := mz - _pz[j]
						var reach := mr + _rad[j] + 0.26
						var d2 := ox * ox + oz * oz
						if d2 < reach * reach:
							_sep_pair_hit(i, j, ox, oz, d2, reach, reach - 0.26, mm, mid_i)
						j = _grid_next[j]
						checked += 1
				if has_next_row:
					if cx > 0:
						j = _grid_head[next_row + cx - 1]
						checked = 0
						while j >= 0 and checked < _SEP_NEIGHBOR_CAP:
							var ox := mx - _px[j]
							var oz := mz - _pz[j]
							var reach := mr + _rad[j] + 0.26
							var d2 := ox * ox + oz * oz
							if d2 < reach * reach:
								_sep_pair_hit(i, j, ox, oz, d2, reach, reach - 0.26, mm, mid_i)
							j = _grid_next[j]
							checked += 1
					j = _grid_head[next_row + cx]
					checked = 0
					while j >= 0 and checked < _SEP_NEIGHBOR_CAP:
						var ox := mx - _px[j]
						var oz := mz - _pz[j]
						var reach := mr + _rad[j] + 0.26
						var d2 := ox * ox + oz * oz
						if d2 < reach * reach:
							_sep_pair_hit(i, j, ox, oz, d2, reach, reach - 0.26, mm, mid_i)
						j = _grid_next[j]
						checked += 1
					if cx + 1 < _GRID_W:
						j = _grid_head[next_row + cx + 1]
						checked = 0
						while j >= 0 and checked < _SEP_NEIGHBOR_CAP:
							var ox := mx - _px[j]
							var oz := mz - _pz[j]
							var reach := mr + _rad[j] + 0.26
							var d2 := ox * ox + oz * oz
							if d2 < reach * reach:
								_sep_pair_hit(i, j, ox, oz, d2, reach, reach - 0.26, mm, mid_i)
							j = _grid_next[j]
							checked += 1
				i = _grid_next[i]


func _sep_pair_hit(
	i: int, j: int, ox: float, oz: float, d2: float,
	reach: float, min_sep: float, mm: float, mid_i: int
) -> void:
	var om := _mass[j]
	var wi := 1.0
	var wj := 1.0
	if mm != om:
		var inv_sum := 2.0 / (mm + om)
		wi = om * inv_sum
		wj = mm * inv_sum
	if d2 < 0.000001:
		var angle := float(mid_i % 17) * TAU / 17.0
		var ux := cos(angle)
		var uz := sin(angle)
		_sep_xb[i] += ux * wi
		_sep_zb[i] += uz * wi
		_sep_xb[j] -= ux * wj
		_sep_zb[j] -= uz * wj
		_dep_xb[i] += ux * 0.2 * wi
		_dep_zb[i] += uz * 0.2 * wi
		_dep_xb[j] -= ux * 0.2 * wj
		_dep_zb[j] -= uz * 0.2 * wj
		return
	var dist := sqrt(d2)
	var inv_d := 1.0 / dist
	var nx := ox * inv_d
	var nz := oz * inv_d
	var strength := (reach - dist) / reach
	var fx := nx * strength
	var fz := nz * strength
	_sep_xb[i] += fx * wi
	_sep_zb[i] += fz * wi
	_sep_xb[j] -= fx * wj
	_sep_zb[j] -= fz * wj
	if dist < min_sep:
		var pen := min_sep - dist
		var px_p := nx * pen
		var pz_p := nz * pen
		_dep_xb[i] += px_p * wi
		_dep_zb[i] += pz_p * wi
		_dep_xb[j] -= px_p * wj
		_dep_zb[j] -= pz_p * wj


func _bowl_idx(
	g, idx: int, mx: float, my: float, mz: float,
	m_radius: float, vx: float, vz: float, speed_len: float
) -> void:
	var m_cx := clampi(int(floorf((mx - ARENA_MIN_X) * _GRID_INV)), 0, _GRID_W - 1)
	var m_cz := clampi(int(floorf((mz - ARENA_MIN_Z) * _GRID_INV)), 0, _GRID_H - 1)
	var x0 := maxi(0, m_cx - 1)
	var x1 := mini(_GRID_W - 1, m_cx + 1)
	var z0 := maxi(0, m_cz - 1)
	var z1 := mini(_GRID_H - 1, m_cz + 1)
	var dmg := speed_len * 3.0
	var knock := Vector3(vx * 0.55, 2.0, vz * 0.55)
	for cz in range(z0, z1 + 1):
		var row := cz * _GRID_W
		for cx in range(x0, x1 + 1):
			var other_idx := _grid_head[row + cx]
			var checked := 0
			while other_idx >= 0 and checked < NEIGHBOR_LIMIT:
				var curr := other_idx
				other_idx = _grid_next[curr]
				if curr == idx or _alive[curr] == 0:
					continue
				checked += 1
				var okid := _kind_id[curr]
				if okid != _KIND_IMP and okid != _KIND_WOLF:
					continue
				var other: Dictionary = mobs[curr]
				if other.hp <= 0.0:
					_alive[curr] = 0
					continue
				if other.bowl_cooldown > 0.0:
					continue
				var reach := m_radius + _rad[curr] + 0.25
				var ox := mx - _px[curr]
				var oz := mz - _pz[curr]
				var oy := my - (other.pos as Vector3).y
				if ox * ox + oy * oy + oz * oz <= reach * reach:
					other.bowl_cooldown = 0.3
					g.hit(other, dmg, ["bowling"], knock)
					_hp_dirty = true
					if other.hp <= 0.0:
						_alive[curr] = 0


func _ensure_buffers(n: int) -> void:
	if _px.size() >= n:
		return
	var cap := maxi(n, _px.size() * 2)
	_grid_next.resize(cap)
	_px.resize(cap)
	_pz.resize(cap)
	_rad.resize(cap)
	_mid.resize(cap)
	_mass.resize(cap)
	_kind_id.resize(cap)
	_alive.resize(cap)
	_sep_xb.resize(cap)
	_sep_zb.resize(cap)
	_dep_xb.resize(cap)
	_dep_zb.resize(cap)


func _grid_index(x: float, z: float) -> int:
	var cx := clampi(int(floorf((x - ARENA_MIN_X) * _GRID_INV)), 0, _GRID_W - 1)
	var cz := clampi(int(floorf((z - ARENA_MIN_Z) * _GRID_INV)), 0, _GRID_H - 1)
	return cz * _GRID_W + cx


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _endpoint(from: Vector3, aim: Vector3, overshoot: float, max_distance: float) -> Vector3:
	var delta := _flat(aim - from)
	var endpoint := from + (delta + delta.normalized() * overshoot).limit_length(max_distance)
	endpoint.x = clampf(endpoint.x, ARENA_MIN_X, ARENA_MAX_X)
	endpoint.z = clampf(endpoint.z, ARENA_MIN_Z, ARENA_MAX_Z)
	return endpoint


func _segment_distance(p: Vector3, from: Vector3, to: Vector3) -> float:
	var segment := _flat(to - from)
	var offset := _flat(p - from)
	var length_squared := segment.length_squared()
	if length_squared == 0.0:
		return offset.length()
	return (offset - segment * clampf(offset.dot(segment) / length_squared, 0.0, 1.0)).length()


func _speed_scale(mob: Dictionary) -> float:
	return 0.6 if mob.slow > 0.0 else 1.0
