extends Node2D

# Screen-space telegraph and ground indicator overlay drawn over the 3D scene.
# Expected setup: assign `game` (exposing cam, hero.position, horde.mobs, aim)
# before adding this Node2D to a CanvasLayer under the HUD.

const GROUND_Y := 0.05
const CIRCLE_SEGS := 48
const BOAR_LANE_HALF_W := 1.7 # 3.4m total corridor width
const BOAR_STOMP_RADIUS := 4.5
const ELITE_SLAM_RADIUS := 3.8
const WOLF_FLASH_WIND := 0.77

const COL_RING_EDGE := Color(1.0, 0.24, 0.18, 0.94)
const COL_RING_GLOW := Color(1.0, 0.16, 0.12, 0.24)
const COL_RING_UNDER := Color(0.14, 0.02, 0.02, 0.34)
const COL_SLAM_BASE := Color(0.78, 0.12, 0.10, 0.11)
const COL_SLAM_FILL := Color(0.92, 0.16, 0.12, 0.28)
const COL_SLAM_INNER_EDGE := Color(1.0, 0.34, 0.24, 0.76)

const COL_LANE_BASE := Color(0.82, 0.12, 0.10, 0.16)
const COL_LANE_FILL := Color(0.94, 0.18, 0.14, 0.16)
const COL_CHEVRON := Color(1.0, 0.30, 0.20, 0.72)

const COL_LASER_DARK := Color(0.08, 0.01, 0.02, 0.85)
const COL_LASER_GLOW := Color(1.0, 0.16, 0.12, 0.30)
const COL_LASER_CORE := Color(1.0, 0.28, 0.20, 0.96)
const COL_LASER_FLASH := Color(1.0, 0.98, 0.95, 0.98)

const COL_IMP_OUTLINE := Color(0.10, 0.02, 0.02, 0.82)
const COL_IMP_TICK := Color(1.0, 0.28, 0.20, 0.96)

const COL_GOLD := Color(0.98, 0.80, 0.28, 1.0)
const COL_GOLD_GLINT := Color(1.0, 0.86, 0.36, 0.95)
const COL_GOLD_SOFT := Color(1.0, 0.78, 0.24, 0.30)
const COL_HERO_RING := Color(0.96, 0.78, 0.32, 0.95)
const COL_HERO_RING_SHADOW := Color(0.06, 0.05, 0.03, 0.36)

const COL_BAR_BG := Color(0.05, 0.05, 0.08, 0.78)
const COL_BAR_BORDER := Color(0.0, 0.0, 0.0, 0.92)
const COL_HP_FILL := Color(0.88, 0.22, 0.20, 0.92)
const COL_POSTURE_FILL := Color(0.94, 0.72, 0.22, 0.92)

var game
var _time: float = 0.0


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	if game == null:
		return
	var cam: Camera3D = game.get("cam") as Camera3D
	if cam == null or not is_instance_valid(cam):
		return


	var horde = game.get("horde")
	if horde == null:
		return
	var mobs = horde.get("mobs")
	if not (mobs is Array):
		return

	# Pass 1: ground telegraphs underneath enemy bars and crisp glints.
	for mob in mobs:
		if not (mob is Dictionary):
			continue
		_draw_mob_telegraph(cam, mob)

	# Pass 2: staggerable glints, laser flares, imp ticks, and heavy bars.
	for mob in mobs:
		if not (mob is Dictionary):
			continue
		_draw_mob_overlay(cam, mob)
	_draw_hero_indicator(cam)


func _draw_hero_indicator(cam: Camera3D) -> void:
	var hero = game.get("hero")
	if hero == null:
		return
	var hero_pos: Vector3 = hero.position
	var radius := 0.85

	var ring := _project_ground_circle(cam, hero_pos, radius, 32, true)
	if ring.size() >= 3:
		draw_polyline(ring, COL_HERO_RING_SHADOW, 3.0, true)
		draw_polyline(ring, COL_HERO_RING, 2.0, true)

	var aim_val = game.get("aim")
	if not (aim_val is Vector3):
		return
	var fwd := _flat_dir(aim_val, Vector3.ZERO)
	if fwd == Vector3.ZERO:
		return
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var base := Vector3(hero_pos.x, hero_pos.y + GROUND_Y, hero_pos.z)

	var tip_w := base + fwd * (radius + 0.62)
	var left_w := base + fwd * (radius + 0.24) - right * 0.22
	var right_w := base + fwd * (radius + 0.24) + right * 0.22

	if _in_front(cam, tip_w) and _in_front(cam, left_w) and _in_front(cam, right_w):
		var ptr := PackedVector2Array([
			cam.unproject_position(left_w),
			cam.unproject_position(tip_w),
			cam.unproject_position(right_w),
		])
		draw_polyline(ptr, COL_HERO_RING_SHADOW, 3.0, true)
		draw_polyline(ptr, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.72), 1.4, true)


func _draw_mob_telegraph(cam: Camera3D, mob: Dictionary) -> void:
	var state: String = str(mob.get("state", "idle"))
	if state != "wind" and state != "stomp":
		return
	var kind: String = str(mob.get("kind", ""))
	var pos: Vector3 = mob.get("pos", Vector3.ZERO)
	var wind: float = clampf(float(mob.get("wind", 0.0)), 0.0, 1.0)
	var target: Vector3 = mob.get("target", pos)
	var dir: Vector3 = mob.get("dir", Vector3(0.0, 0.0, -1.0))

	match kind:
		"boar":
			if state == "wind":
				_draw_boar_corridor(cam, pos, target, dir, wind)
			elif state == "stomp":
				_draw_slam_zone(cam, pos, BOAR_STOMP_RADIUS, wind)
		"elite":
			_draw_slam_zone(cam, pos, ELITE_SLAM_RADIUS, wind)


func _draw_mob_overlay(cam: Camera3D, mob: Dictionary) -> void:
	var kind: String = str(mob.get("kind", ""))
	var state: String = str(mob.get("state", "idle"))
	var pos: Vector3 = mob.get("pos", Vector3.ZERO)
	var wind: float = clampf(float(mob.get("wind", 0.0)), 0.0, 1.0)
	var target: Vector3 = mob.get("target", pos)
	var dir: Vector3 = mob.get("dir", Vector3(0.0, 0.0, -1.0))

	if state == "wind" or state == "stomp":
		match kind:
			"boar":
				if state == "wind":
					_draw_stagger_glint(cam, pos + Vector3(0.0, 2.75, 0.0), wind)
			"wolf":
				_draw_wolf_laser(cam, pos, target, dir, wind)
			"imp":
				_draw_imp_tick(cam, pos + Vector3(0.0, 1.48, 0.0))

	if kind == "elite" or kind == "boar":
		_draw_heavy_bars(cam, mob, kind, pos)


func _draw_boar_corridor(cam: Camera3D, pos: Vector3, target: Vector3, dir: Vector3, wind: float) -> void:
	var delta_xz := Vector3(target.x - pos.x, 0.0, target.z - pos.z)
	var lane_len := delta_xz.length()
	var fwd := _flat_dir(delta_xz, _flat_dir(dir, Vector3(0.0, 0.0, -1.0)))
	if lane_len < 0.25:
		lane_len = 8.0
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var y := pos.y + GROUND_Y

	var p0 := Vector3(pos.x, y, pos.z)
	var p1 := p0 + fwd * lane_len

	var bl := p0 - right * BOAR_LANE_HALF_W
	var br := p0 + right * BOAR_LANE_HALF_W
	var fr := p1 + right * BOAR_LANE_HALF_W
	var fl := p1 - right * BOAR_LANE_HALF_W

	var quad := _project_world_poly(cam, [bl, br, fr, fl])
	if quad.size() == 4:
		var pulse := 0.88 + 0.12 * sin(_time * 10.0)
		var base_col := Color(COL_LANE_BASE.r, COL_LANE_BASE.g, COL_LANE_BASE.b, COL_LANE_BASE.a * (0.85 + 0.35 * wind))
		draw_colored_polygon(quad, base_col)

		# Subtle forward windup fill sweep from pos toward target.
		var sweep_end := p0 + fwd * (lane_len * wind)
		var s_quad := _project_world_poly(cam, [
			bl,
			br,
			sweep_end + right * BOAR_LANE_HALF_W,
			sweep_end - right * BOAR_LANE_HALF_W,
		])
		if s_quad.size() == 4 and wind > 0.01:
			draw_colored_polygon(s_quad, COL_LANE_FILL)

		# Crisp thin glowing red rails and end cap.
		var rail_col := Color(COL_RING_EDGE.r, COL_RING_EDGE.g, COL_RING_EDGE.b, clampf(0.84 + 0.14 * pulse, 0.0, 1.0))
		var left_edge := PackedVector2Array([quad[0], quad[3]])
		var right_edge := PackedVector2Array([quad[1], quad[2]])
		var front_edge := PackedVector2Array([quad[3], quad[2]])

		for edge in [left_edge, right_edge]:
			draw_line(edge[0], edge[1], COL_RING_UNDER, 4.2, true)
			draw_line(edge[0], edge[1], COL_RING_GLOW, 5.4, true)
			draw_line(edge[0], edge[1], rail_col, 2.0, true)

		draw_line(front_edge[0], front_edge[1], COL_RING_GLOW, 4.0, true)
		draw_line(front_edge[0], front_edge[1], Color(rail_col.r, rail_col.g, rail_col.b, 0.65), 1.4, true)

	# Forward-marching chevron arrows inside the corridor.
	var spacing := 2.35
	var phase := fmod(_time * 1.45, 1.0)
	var half_cw := BOAR_LANE_HALF_W * 0.56
	var chev_depth := 0.85
	var chev_thick := 0.42
	var count := int(ceil(lane_len / spacing)) + 1

	for i in range(count):
		var d := (float(i) + phase) * spacing
		if d < chev_depth or d > lane_len - 0.15:
			continue
		var fade_in := clampf((d - chev_depth) / 1.2, 0.0, 1.0)
		var fade_out := clampf((lane_len - d) / 1.2, 0.0, 1.0)
		var alpha := COL_CHEVRON.a * fade_in * fade_out * (0.85 + 0.25 * wind)
		if alpha < 0.04:
			continue

		var tip := p0 + fwd * d
		var inner_tip := p0 + fwd * (d - chev_thick)
		var lw_o := p0 + fwd * (d - chev_depth) - right * half_cw
		var rw_o := p0 + fwd * (d - chev_depth) + right * half_cw
		var lw_i := p0 + fwd * (d - chev_depth - chev_thick) - right * half_cw
		var rw_i := p0 + fwd * (d - chev_depth - chev_thick) + right * half_cw

		var c_poly := _project_world_poly(cam, [lw_o, tip, rw_o, rw_i, inner_tip, lw_i])
		if c_poly.size() == 6:
			draw_colored_polygon(c_poly, Color(COL_CHEVRON.r, COL_CHEVRON.g, COL_CHEVRON.b, alpha))


func _draw_slam_zone(cam: Camera3D, pos: Vector3, radius: float, wind: float) -> void:
	var outer_fill := _project_ground_circle(cam, pos, radius, CIRCLE_SEGS, false)
	if outer_fill.size() >= 3:
		draw_colored_polygon(outer_fill, COL_SLAM_BASE)

	var inner_r := radius * wind
	if inner_r > 0.06:
		var inner_pts := _project_ground_circle(cam, pos, inner_r, CIRCLE_SEGS, false)
		if inner_pts.size() >= 3:
			var fill_alpha := COL_SLAM_FILL.a * (0.78 + 0.42 * wind)
			if wind >= 0.80:
				fill_alpha += 0.08 * (0.5 + 0.5 * sin(_time * 22.0))
			draw_colored_polygon(inner_pts, Color(COL_SLAM_FILL.r, COL_SLAM_FILL.g, COL_SLAM_FILL.b, clampf(fill_alpha, 0.0, 0.55)))
			var inner_ring := inner_pts.duplicate()
			inner_ring.append(inner_pts[0])
			draw_polyline(inner_ring, COL_SLAM_INNER_EDGE, 1.3, true)

	if outer_fill.size() >= 3:
		var outer_ring := outer_fill.duplicate()
		outer_ring.append(outer_fill[0])
		var edge_alpha := COL_RING_EDGE.a
		if wind >= 0.80:
			edge_alpha = clampf(0.88 + 0.12 * sin(_time * 22.0), 0.0, 1.0)
		draw_polyline(outer_ring, COL_RING_UNDER, 4.0, true)
		draw_polyline(outer_ring, COL_RING_GLOW, 5.2, true)
		draw_polyline(outer_ring, Color(COL_RING_EDGE.r, COL_RING_EDGE.g, COL_RING_EDGE.b, edge_alpha), 2.0, true)


func _draw_wolf_laser(cam: Camera3D, pos: Vector3, target: Vector3, dir: Vector3, wind: float) -> void:
	var fwd := _flat_dir(Vector3(target.x - pos.x, 0.0, target.z - pos.z), _flat_dir(dir, Vector3(0.0, 0.0, -1.0)))
	var muzzle := pos + fwd * 1.05 + Vector3(0.0, 0.92, 0.0)
	var end_pt := target + Vector3(0.0, 0.55, 0.0) if target.y < 0.2 else target

	if not _in_front(cam, muzzle) or not _in_front(cam, end_pt):
		return

	var a := cam.unproject_position(muzzle)
	var b := cam.unproject_position(end_pt)
	var flashing := wind >= WOLF_FLASH_WIND
	var flash_pulse := 0.5 + 0.5 * sin(_time * 48.0)

	# Dark outline for high contrast over bright stone and lightning.
	draw_line(a, b, COL_LASER_DARK, 4.2, true)
	draw_line(a, b, COL_LASER_GLOW, 3.8, true)

	if flashing:
		var f_col := COL_LASER_CORE.lerp(COL_LASER_FLASH, 0.65 + 0.35 * flash_pulse)
		draw_line(a, b, f_col, 2.2, true)
		_draw_star_glint(b, 8.5 + 3.5 * flash_pulse, Color(1.0, 0.96, 0.90, 0.95), Color(1.0, 0.38, 0.26, 0.40))
	else:
		draw_line(a, b, COL_LASER_CORE, 1.5, true)
		draw_circle(b, 3.4, Color(COL_LASER_GLOW.r, COL_LASER_GLOW.g, COL_LASER_GLOW.b, 0.55))
		draw_circle(b, 1.9, COL_LASER_CORE)


func _draw_imp_tick(cam: Camera3D, world_pt: Vector3) -> void:
	if not _in_front(cam, world_pt):
		return
	var p := cam.unproject_position(world_pt)
	var top := p + Vector2(0.0, -7.5)
	var bot := p + Vector2(0.0, -2.5)
	var dot := p + Vector2(0.0, 0.5)

	draw_line(top, bot, COL_IMP_OUTLINE, 3.4, true)
	draw_circle(dot, 2.1, COL_IMP_OUTLINE)
	draw_line(top, bot, COL_IMP_TICK, 1.6, true)
	draw_circle(dot, 1.0, COL_IMP_TICK)


func _draw_stagger_glint(cam: Camera3D, world_pt: Vector3, wind: float) -> void:
	if not _in_front(cam, world_pt):
		return
	var p := cam.unproject_position(world_pt)
	var pulse := 0.5 + 0.5 * sin(_time * 18.0 + wind * 6.0)
	var size := 8.0 + 4.5 * pulse
	var col := Color(COL_GOLD_GLINT.r, COL_GOLD_GLINT.g, COL_GOLD_GLINT.b, 0.72 + 0.28 * pulse)
	var halo := Color(COL_GOLD_SOFT.r, COL_GOLD_SOFT.g, COL_GOLD_SOFT.b, 0.22 + 0.18 * pulse)
	_draw_star_glint(p, size, col, halo)


func _draw_star_glint(center: Vector2, r: float, core_col: Color, halo_col: Color) -> void:
	var w := r * 0.22
	draw_circle(center, r * 0.62, halo_col)
	var pts := PackedVector2Array([
		center + Vector2(0.0, -r),
		center + Vector2(w, -w),
		center + Vector2(r, 0.0),
		center + Vector2(w, w),
		center + Vector2(0.0, r),
		center + Vector2(-w, w),
		center + Vector2(-r, 0.0),
		center + Vector2(-w, -w),
	])
	draw_colored_polygon(pts, core_col)
	draw_circle(center, maxf(1.6, r * 0.18), Color(1.0, 0.99, 0.92, core_col.a))


func _draw_heavy_bars(cam: Camera3D, mob: Dictionary, kind: String, pos: Vector3) -> void:
	var max_hp := float(mob.get("max_hp", 0.0))
	var hp := float(mob.get("hp", 0.0))
	if max_hp <= 0.0 or hp <= 0.0:
		return
	var max_posture := float(mob.get("max_posture", 0.0))
	var posture := float(mob.get("posture", 0.0))
	var stun := float(mob.get("stun", 0.0))

	var anchor := pos + Vector3(0.0, 3.35 if kind == "boar" else 3.05, 0.0)
	if not _in_front(cam, anchor):
		return
	var center := cam.unproject_position(anchor)

	var bar_w := 52.0 if kind == "boar" else 44.0
	var hp_h := 4.5
	var pos_h := 2.5
	var gap := 1.5
	var left := floorf(center.x - bar_w * 0.5)
	var top := floorf(center.y)

	# HP bar
	var hp_rect := Rect2(left, top, bar_w, hp_h)
	draw_rect(hp_rect.grow(1.0), COL_BAR_BORDER, true)
	draw_rect(hp_rect, COL_BAR_BG, true)
	var hp_frac := clampf(hp / max_hp, 0.0, 1.0)
	if hp_frac > 0.0:
		draw_rect(Rect2(left, top, bar_w * hp_frac, hp_h), COL_HP_FILL, true)

	# Posture bar
	if max_posture > 0.0:
		var pt := top + hp_h + gap
		var p_rect := Rect2(left, pt, bar_w, pos_h)
		draw_rect(p_rect.grow(1.0), COL_BAR_BORDER, true)
		draw_rect(p_rect, COL_BAR_BG, true)
		var p_frac := clampf(posture / max_posture, 0.0, 1.0)
		var p_col := COL_POSTURE_FILL
		if stun > 0.0:
			var sp := 0.5 + 0.5 * sin(_time * 16.0)
			p_col = COL_GOLD_GLINT.lerp(Color(1.0, 0.96, 0.78, 1.0), sp)
			p_frac = 1.0
		if p_frac > 0.0:
			draw_rect(Rect2(left, pt, bar_w * p_frac, pos_h), p_col, true)


func _project_ground_circle(cam: Camera3D, center: Vector3, radius: float, segs: int, close_loop: bool) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var y := center.y + GROUND_Y
	for i in range(segs):
		var ang := TAU * float(i) / float(segs)
		var wp := Vector3(center.x + cos(ang) * radius, y, center.z + sin(ang) * radius)
		if not _in_front(cam, wp):
			return PackedVector2Array()
		pts.append(cam.unproject_position(wp))
	if close_loop and pts.size() >= 3:
		pts.append(pts[0])
	return pts


func _project_world_poly(cam: Camera3D, world_pts: Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for wp in world_pts:
		if not _in_front(cam, wp):
			return PackedVector2Array()
		pts.append(cam.unproject_position(wp))
	return pts


func _in_front(cam: Camera3D, wp: Vector3) -> bool:
	return not cam.is_position_behind(wp)


func _flat_dir(v: Vector3, fallback: Vector3) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	if f.length_squared() < 0.0001:
		return fallback
	return f.normalized()
