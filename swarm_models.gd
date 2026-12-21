extends Node3D

# Stylized chunky fantasy horde renderer matched to build/earthshatter/3.png.
# Facing: -Z forward, +Y up, +X right. Feet/wheels rest on y = 0.0.
# Public API: sync(mobs: Array, time: float) -> void

const INITIAL_IMP_CAP := 320
const INITIAL_FX_CAP := 256
const STATUS_STARS := 3
const STATUS_BOLTS := 4
const STATUS_SHARDS := 4
const DEFAULT_FORWARD := Vector3(0.0, 0.0, -1.0)
const BASE_BOUNDS := AABB(Vector3(-60.0, -4.0, -60.0), Vector3(120.0, 24.0, 120.0))

# Reusable vertex-colored mesh builder enforcing outward Godot CW winding.
class MeshBuilder:
	var st: SurfaceTool
	var shade_top: float = 1.12
	var shade_bot: float = 0.72

	func _init() -> void:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func _shade(col: Color, n: Vector3) -> Color:
		var t := clampf(n.y * 0.5 + 0.5, 0.0, 1.0)
		var k := lerpf(shade_bot, shade_top, t)
		return Color(
			clampf(col.r * k, 0.0, 1.0),
			clampf(col.g * k, 0.0, 1.0),
			clampf(col.b * k, 0.0, 1.0),
			col.a
		)

	func _tri(
		a: Vector3, b: Vector3, c: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3,
		ca: Color, cb: Color, cc: Color
	) -> void:
		var avg_n := (na + nb + nc).normalized()
		if avg_n.length_squared() < 0.0001:
			avg_n = (c - a).cross(b - a).normalized()
		# Godot front-face winding is CW looking at the face: (c - a) x (b - a) points outward.
		if (c - a).cross(b - a).dot(avg_n) < 0.0:
			var tv := b; b = c; c = tv
			var tn := nb; nb = nc; nc = tn
			var tc := cb; cb = cc; cc = tc
		st.set_color(_shade(ca, na))
		st.set_normal(na)
		st.add_vertex(a)
		st.set_color(_shade(cb, nb))
		st.set_normal(nb)
		st.add_vertex(b)
		st.set_color(_shade(cc, nc))
		st.set_normal(nc)
		st.add_vertex(c)

	func _quad(
		a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3,
		ca: Color, cb: Color, cc: Color, cd: Color
	) -> void:
		_tri(a, b, c, na, nb, nc, ca, cb, cc)
		_tri(a, c, d, na, nc, nd, ca, cc, cd)

	func _frame_from_dir(dir: Vector3) -> Basis:
		var y := dir.normalized()
		var ref := Vector3.UP if absf(y.y) < 0.92 else Vector3.RIGHT
		var x := ref.cross(y).normalized()
		var z := x.cross(y).normalized()
		return Basis(x, y, z)

	func add_sphere(
		center: Vector3, radius: float, segs: int, rings: int,
		col: Color, scale: Vector3 = Vector3.ONE, rot: Vector3 = Vector3.ZERO
	) -> void:
		var basis := Basis.from_euler(rot)
		var inv_s := Vector3(1.0 / maxf(scale.x, 0.001), 1.0 / maxf(scale.y, 0.001), 1.0 / maxf(scale.z, 0.001))
		for i in range(rings):
			var v0 := float(i) / float(rings) * PI
			var v1 := float(i + 1) / float(rings) * PI
			var sy0 := cos(v0); var sr0 := sin(v0)
			var sy1 := cos(v1); var sr1 := sin(v1)
			for j in range(segs):
				var u0 := float(j) / float(segs) * TAU
				var u1 := float(j + 1) / float(segs) * TAU
				var d00 := Vector3(cos(u0) * sr0, sy0, sin(u0) * sr0)
				var d10 := Vector3(cos(u1) * sr0, sy0, sin(u1) * sr0)
				var d11 := Vector3(cos(u1) * sr1, sy1, sin(u1) * sr1)
				var d01 := Vector3(cos(u0) * sr1, sy1, sin(u0) * sr1)
				var p00 := center + basis * (d00 * scale * radius)
				var p10 := center + basis * (d10 * scale * radius)
				var p11 := center + basis * (d11 * scale * radius)
				var p01 := center + basis * (d01 * scale * radius)
				var n00 := (basis * (d00 * inv_s)).normalized()
				var n10 := (basis * (d10 * inv_s)).normalized()
				var n11 := (basis * (d11 * inv_s)).normalized()
				var n01 := (basis * (d01 * inv_s)).normalized()
				if i == 0:
					_tri(p00, p11, p01, n00, n11, n01, col, col, col)
				elif i == rings - 1:
					_tri(p00, p10, p11, n00, n10, n11, col, col, col)
				else:
					_quad(p00, p10, p11, p01, n00, n10, n11, n01, col, col, col, col)

	func add_taper(
		p0: Vector3, p1: Vector3, r0: float, r1: float, segs: int,
		col0: Color, col1: Color, cap0: bool = true, cap1: bool = true,
		scale_xz: Vector2 = Vector2.ONE
	) -> void:
		var delta := p1 - p0
		var length := delta.length()
		if length < 0.0005:
			return
		var frame := _frame_from_dir(delta)
		var slope := (r0 - r1) / length
		for j in range(segs):
			var u0 := float(j) / float(segs) * TAU
			var u1 := float(j + 1) / float(segs) * TAU
			var c0 := cos(u0); var s0 := sin(u0)
			var c1 := cos(u1); var s1 := sin(u1)
			var dir0 := Vector3(c0 * scale_xz.x, 0.0, s0 * scale_xz.y)
			var dir1 := Vector3(c1 * scale_xz.x, 0.0, s1 * scale_xz.y)
			var a := p0 + frame * (dir0 * r0)
			var b := p0 + frame * (dir1 * r0)
			var c := p1 + frame * (dir1 * r1)
			var d := p1 + frame * (dir0 * r1)
			var na := (frame * Vector3(c0 / scale_xz.x, slope, s0 / scale_xz.y)).normalized()
			var nb := (frame * Vector3(c1 / scale_xz.x, slope, s1 / scale_xz.y)).normalized()
			_quad(a, b, c, d, na, nb, nb, na, col0, col0, col1, col1)
			if cap0 and r0 > 0.001:
				_tri(p0, b, a, -frame.y, -frame.y, -frame.y, col0, col0, col0)
			if cap1 and r1 > 0.001:
				_tri(p1, d, c, frame.y, frame.y, frame.y, col1, col1, col1)

	func add_cone(
		p0: Vector3, p1: Vector3, r0: float, segs: int,
		col0: Color, col1: Color, cap0: bool = true
	) -> void:
		var delta := p1 - p0
		var length := delta.length()
		if length < 0.0005:
			return
		var frame := _frame_from_dir(delta)
		var slope := r0 / length
		for j in range(segs):
			var u0 := float(j) / float(segs) * TAU
			var u1 := float(j + 1) / float(segs) * TAU
			var c0 := cos(u0); var s0 := sin(u0)
			var c1 := cos(u1); var s1 := sin(u1)
			var a := p0 + frame * (Vector3(c0, 0.0, s0) * r0)
			var b := p0 + frame * (Vector3(c1, 0.0, s1) * r0)
			var na := (frame * Vector3(c0, slope, s0)).normalized()
			var nb := (frame * Vector3(c1, slope, s1)).normalized()
			var nt := (na + nb).normalized()
			_tri(a, b, p1, na, nb, nt, col0, col0, col1)
			if cap0 and r0 > 0.001:
				_tri(p0, b, a, -frame.y, -frame.y, -frame.y, col0, col0, col0)

	func add_box(center: Vector3, size: Vector3, rot: Vector3, col: Color) -> void:
		var hs := size * 0.5
		var b := Basis.from_euler(rot)
		var faces := [
			[Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1), Vector3(0, 0, 1)],
			[Vector3(1, -1, -1), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(0, 0, -1)],
			[Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(1, 0, 0)],
			[Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(-1, 1, -1), Vector3(-1, 0, 0)],
			[Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(-1, 1, -1), Vector3(0, 1, 0)],
			[Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(-1, -1, 1), Vector3(0, -1, 0)],
		]
		for f in faces:
			var n: Vector3 = (b * f[4]).normalized()
			_quad(
				center + b * (f[0] * hs),
				center + b * (f[1] * hs),
				center + b * (f[2] * hs),
				center + b * (f[3] * hs),
				n, n, n, n, col, col, col, col
			)

	func add_curved(
		pts: Array, radii: Array, cols: Array, segs: int,
		cap0: bool = true, cap1: bool = true
	) -> void:
		var count := pts.size()
		if count < 2:
			return
		var rings: Array = []
		var ring_ns: Array = []
		var prev_x := Vector3.RIGHT
		for i in range(count):
			var p: Vector3 = pts[i]
			var tangent: Vector3
			if i == 0:
				tangent = (pts[1] - p).normalized()
			elif i == count - 1:
				tangent = (p - pts[i - 1]).normalized()
			else:
				tangent = (pts[i + 1] - pts[i - 1]).normalized()
			if tangent.length_squared() < 0.0001:
				tangent = Vector3.UP
			var x := prev_x - tangent * prev_x.dot(tangent)
			if x.length_squared() < 0.0001:
				var ref := Vector3.UP if absf(tangent.y) < 0.9 else Vector3.RIGHT
				x = ref.cross(tangent)
			x = x.normalized()
			var z := x.cross(tangent).normalized()
			prev_x = x
			var r: float = radii[i]
			var rv: Array = []
			var rn: Array = []
			for j in range(segs):
				var u := float(j) / float(segs) * TAU
				var radial := x * cos(u) + z * sin(u)
				rv.append(p + radial * r)
				rn.append(radial)
			rings.append(rv)
			ring_ns.append(rn)
		for i in range(count - 1):
			var c0: Color = cols[i]
			var c1: Color = cols[i + 1]
			for j in range(segs):
				var jn := (j + 1) % segs
				_quad(
					rings[i][j], rings[i][jn], rings[i + 1][jn], rings[i + 1][j],
					ring_ns[i][j], ring_ns[i][jn], ring_ns[i + 1][jn], ring_ns[i + 1][j],
					c0, c0, c1, c1
				)
		if cap0 and radii[0] > 0.001:
			var t0: Vector3 = (pts[0] - pts[1]).normalized()
			for j in range(segs):
				var jn := (j + 1) % segs
				_tri(pts[0], rings[0][jn], rings[0][j], t0, t0, t0, cols[0], cols[0], cols[0])
		if cap1 and radii[count - 1] > 0.001:
			var t1: Vector3 = (pts[count - 1] - pts[count - 2]).normalized()
			for j in range(segs):
				var jn := (j + 1) % segs
				_tri(pts[count - 1], rings[count - 1][j], rings[count - 1][jn], t1, t1, t1, cols[count - 1], cols[count - 1], cols[count - 1])

	func add_box_beam(p0: Vector3, p1: Vector3, w: float, h: float, col: Color) -> void:
		var d := p1 - p0
		var l := d.length()
		if l < 0.0005:
			return
		var frame := _frame_from_dir(d)
		var mid := (p0 + p1) * 0.5
		var hw := w * 0.5; var hl := l * 0.5; var hh := h * 0.5
		var corners := [
			Vector3(-hw, -hl, -hh), Vector3(hw, -hl, -hh),
			Vector3(hw, hl, -hh), Vector3(-hw, hl, -hh),
			Vector3(-hw, -hl, hh), Vector3(hw, -hl, hh),
			Vector3(hw, hl, hh), Vector3(-hw, hl, hh),
		]
		var wp: Array = []
		for c in corners:
			wp.append(mid + frame * c)
		var fz := frame.z; var fx := frame.x; var fy := frame.y
		_quad(wp[4], wp[5], wp[6], wp[7], fz, fz, fz, fz, col, col, col, col)
		_quad(wp[1], wp[0], wp[3], wp[2], -fz, -fz, -fz, -fz, col, col, col, col)
		_quad(wp[5], wp[1], wp[2], wp[6], fx, fx, fx, fx, col, col, col, col)
		_quad(wp[0], wp[4], wp[7], wp[3], -fx, -fx, -fx, -fx, col, col, col, col)
		_quad(wp[7], wp[6], wp[2], wp[3], fy, fy, fy, fy, col, col, col, col)
		_quad(wp[0], wp[1], wp[5], wp[4], -fy, -fy, -fy, -fy, col, col, col, col)

	func add_flame_cluster(base: Vector3, height: float, radius: float, outer_col: Color, core_col: Color) -> void:
		add_cone(base, base + Vector3(0.0, height, 0.0), radius, 6, outer_col, core_col, true)
		add_cone(base + Vector3(-radius * 0.42, 0.0, radius * 0.18), base + Vector3(-radius * 0.58, height * 0.72, radius * 0.25), radius * 0.62, 5, outer_col, core_col, true)
		add_cone(base + Vector3(radius * 0.44, 0.0, -radius * 0.16), base + Vector3(radius * 0.6, height * 0.78, -radius * 0.22), radius * 0.64, 5, outer_col, core_col, true)
		add_cone(base + Vector3(0.0, 0.0, radius * 0.36), base + Vector3(0.08, height * 0.66, radius * 0.48), radius * 0.55, 5, outer_col, core_col, true)
		add_cone(base + Vector3(0.0, 0.0, -radius * 0.34), base + Vector3(-0.08, height * 0.68, -radius * 0.42), radius * 0.55, 5, outer_col, core_col, true)
		add_sphere(base + Vector3(0.0, height * 0.22, 0.0), radius * 0.68, 6, 4, core_col, Vector3(1.0, 1.1, 1.0))

	func commit() -> ArrayMesh:
		return st.commit()


# --- Cached state ---
var _initialized: bool = false
var _last_time: float = -1.0
var _prev_pos: Dictionary = {}
var _smooth_speed: Dictionary = {}

# Shared materials (GL Compatibility friendly)
var _mat_imp_body: StandardMaterial3D
var _mat_imp_eyes: StandardMaterial3D
var _mat_creature: StandardMaterial3D
var _mat_armor: StandardMaterial3D
var _mat_glow: StandardMaterial3D
var _mat_shadow: StandardMaterial3D

# Status override materials for pooled rigs (zero per-frame allocations)
var _mat_shock_override: StandardMaterial3D
var _mat_brittle_override: StandardMaterial3D
var _mat_stun_override: StandardMaterial3D

# Imp MultiMeshes (6 draw calls for ALL 300+ imps)
var _imp_cap: int = 0
var _imp_body_mmi: MultiMeshInstance3D
var _imp_eyes_mmi: MultiMeshInstance3D
var _imp_arm_l_mmi: MultiMeshInstance3D
var _imp_arm_r_mmi: MultiMeshInstance3D
var _imp_leg_l_mmi: MultiMeshInstance3D
var _imp_leg_r_mmi: MultiMeshInstance3D

# Shared FX MultiMeshes (contact shadows + status indicators)
var _shadow_cap: int = 0
var _shadow_mmi: MultiMeshInstance3D
var _star_cap: int = 0
var _star_mmi: MultiMeshInstance3D
var _bolt_cap: int = 0
var _bolt_mmi: MultiMeshInstance3D
var _shard_cap: int = 0
var _shard_mmi: MultiMeshInstance3D

# Cached meshes for imps
var _mesh_imp_body: ArrayMesh
var _mesh_imp_eyes: ArrayMesh
var _mesh_imp_arm_l: ArrayMesh
var _mesh_imp_arm_r: ArrayMesh
var _mesh_imp_leg_l: ArrayMesh
var _mesh_imp_leg_r: ArrayMesh

# Cached meshes for wolves, elites, boars
var _wolf_meshes: Dictionary = {}
var _elite_meshes: Dictionary = {}
var _boar_meshes: Dictionary = {}

# Pooled animated rigs
var _wolf_pool: Array = []
var _elite_pool: Array = []
var _boar_pool: Array = []
var _wolf_by_id: Dictionary = {}
var _elite_by_id: Dictionary = {}
var _boar_by_id: Dictionary = {}


func _ready() -> void:
	_ensure_init()


func _ensure_init() -> void:
	if _initialized:
		return
	_initialized = true
	_create_materials()
	_build_imp_meshes()
	_build_wolf_meshes()
	_build_elite_meshes()
	_build_boar_meshes()
	_setup_imp_multimeshes(INITIAL_IMP_CAP)
	_setup_fx_multimeshes(INITIAL_IMP_CAP + 48, INITIAL_FX_CAP)


static func _hash01(id: int, salt: int) -> float:
	var v := absf(sin(float(id) * 12.9898 + float(salt) * 78.233) * 43758.5453)
	return v - floorf(v)


static func _dir_yaw(dir: Vector3) -> float:
	var len_sq := dir.x * dir.x + dir.z * dir.z
	if len_sq < 0.000001:
		return 0.0
	return atan2(-dir.x, -dir.z)


func _create_materials() -> void:
	_mat_imp_body = StandardMaterial3D.new()
	_mat_imp_body.vertex_color_use_as_albedo = true
	_mat_imp_body.roughness = 0.62
	_mat_imp_body.metallic = 0.08
	_mat_imp_body.rim_enabled = true
	_mat_imp_body.rim = 0.38
	_mat_imp_body.rim_tint = 0.35

	_mat_imp_eyes = StandardMaterial3D.new()
	_mat_imp_eyes.vertex_color_use_as_albedo = true
	_mat_imp_eyes.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_mat_creature = StandardMaterial3D.new()
	_mat_creature.vertex_color_use_as_albedo = true
	_mat_creature.roughness = 0.60
	_mat_creature.metallic = 0.12
	_mat_creature.rim_enabled = true
	_mat_creature.rim = 0.34
	_mat_creature.rim_tint = 0.32

	_mat_armor = StandardMaterial3D.new()
	_mat_armor.vertex_color_use_as_albedo = true
	_mat_armor.roughness = 0.44
	_mat_armor.metallic = 0.28
	_mat_armor.rim_enabled = true
	_mat_armor.rim = 0.48
	_mat_armor.rim_tint = 0.55

	_mat_glow = StandardMaterial3D.new()
	_mat_glow.vertex_color_use_as_albedo = true
	_mat_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_mat_shock_override = StandardMaterial3D.new()
	_mat_shock_override.vertex_color_use_as_albedo = true
	_mat_shock_override.albedo_color = Color(0.68, 1.05, 1.38)
	_mat_shock_override.emission_enabled = true
	_mat_shock_override.emission = Color(0.18, 0.72, 1.0)
	_mat_shock_override.emission_energy_multiplier = 0.42
	_mat_shock_override.roughness = 0.44
	_mat_shock_override.metallic = 0.20

	_mat_brittle_override = StandardMaterial3D.new()
	_mat_brittle_override.vertex_color_use_as_albedo = true
	_mat_brittle_override.albedo_color = Color(0.76, 0.89, 1.22)
	_mat_brittle_override.emission_enabled = true
	_mat_brittle_override.emission = Color(0.28, 0.56, 0.92)
	_mat_brittle_override.emission_energy_multiplier = 0.20
	_mat_brittle_override.roughness = 0.36
	_mat_brittle_override.metallic = 0.24

	_mat_stun_override = StandardMaterial3D.new()
	_mat_stun_override.vertex_color_use_as_albedo = true
	_mat_stun_override.albedo_color = Color(0.82, 0.78, 0.72)
	_mat_stun_override.roughness = 0.78
	_mat_stun_override.metallic = 0.08

	# Soft radial contact shadow texture
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz - 1) * 0.5
	for y in range(sz):
		for x in range(sz):
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var d := sqrt(dx * dx + dy * dy)
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 1.7) * 0.62
			img.set_pixel(x, y, Color(0.02, 0.02, 0.05, a))
	var tex := ImageTexture.create_from_image(img)
	_mat_shadow = StandardMaterial3D.new()
	_mat_shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_shadow.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mat_shadow.albedo_texture = tex
	_mat_shadow.vertex_color_use_as_albedo = true
	_mat_shadow.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_shadow.render_priority = -1


func _make_mmi(mesh: Mesh, mat: Material, cap: int, use_colors: bool, shadows: bool = true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_colors
	mm.mesh = mesh
	mm.instance_count = cap
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.custom_aabb = BASE_BOUNDS
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visible = false
	add_child(mmi)
	return mmi


func _grow_mmi(mmi: MultiMeshInstance3D, new_cap: int) -> void:
	var mm := mmi.multimesh
	mm.instance_count = new_cap
	mm.visible_instance_count = 0


func _setup_imp_multimeshes(cap: int) -> void:
	_imp_cap = cap
	_imp_body_mmi = _make_mmi(_mesh_imp_body, _mat_imp_body, cap, true, true)
	_imp_eyes_mmi = _make_mmi(_mesh_imp_eyes, _mat_imp_eyes, cap, true, false)
	_imp_arm_l_mmi = _make_mmi(_mesh_imp_arm_l, _mat_imp_body, cap, true, true)
	_imp_arm_r_mmi = _make_mmi(_mesh_imp_arm_r, _mat_imp_body, cap, true, true)
	_imp_leg_l_mmi = _make_mmi(_mesh_imp_leg_l, _mat_imp_body, cap, true, true)
	_imp_leg_r_mmi = _make_mmi(_mesh_imp_leg_r, _mat_imp_body, cap, true, true)


func _ensure_imp_cap(needed: int) -> void:
	if needed <= _imp_cap:
		return
	var new_cap := _imp_cap
	while new_cap < needed:
		new_cap *= 2
	_imp_cap = new_cap
	_grow_mmi(_imp_body_mmi, new_cap)
	_grow_mmi(_imp_eyes_mmi, new_cap)
	_grow_mmi(_imp_arm_l_mmi, new_cap)
	_grow_mmi(_imp_arm_r_mmi, new_cap)
	_grow_mmi(_imp_leg_l_mmi, new_cap)
	_grow_mmi(_imp_leg_r_mmi, new_cap)


func _setup_fx_multimeshes(shadow_cap: int, fx_cap: int) -> void:
	_shadow_cap = shadow_cap
	var quad := PlaneMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_shadow_mmi = _make_mmi(quad, _mat_shadow, shadow_cap, true, false)

	_star_cap = fx_cap * STATUS_STARS
	var star_mb := MeshBuilder.new()
	star_mb.shade_top = 1.0
	star_mb.shade_bot = 1.0
	var c_star := Color(1.0, 0.90, 0.25)
	var c_tip := Color(1.0, 1.0, 0.72)
	star_mb.add_cone(Vector3.ZERO, Vector3(0.0, 0.14, 0.0), 0.055, 4, c_star, c_tip, false)
	star_mb.add_cone(Vector3.ZERO, Vector3(0.0, -0.14, 0.0), 0.055, 4, c_star, c_tip, false)
	star_mb.add_cone(Vector3.ZERO, Vector3(0.14, 0.0, 0.0), 0.05, 4, c_star, c_tip, false)
	star_mb.add_cone(Vector3.ZERO, Vector3(-0.14, 0.0, 0.0), 0.05, 4, c_star, c_tip, false)
	_star_mmi = _make_mmi(star_mb.commit(), _mat_glow, _star_cap, true, false)

	_bolt_cap = fx_cap * STATUS_BOLTS
	var bolt_mb := MeshBuilder.new()
	bolt_mb.shade_top = 1.0
	bolt_mb.shade_bot = 1.0
	var c_bolt := Color(0.32, 0.95, 1.0)
	var c_bolt_tip := Color(0.92, 1.0, 1.0)
	bolt_mb.add_taper(Vector3(0.0, -0.22, 0.0), Vector3(0.06, -0.02, 0.03), 0.022, 0.036, 4, c_bolt, c_bolt_tip, false, false)
	bolt_mb.add_taper(Vector3(0.06, -0.02, 0.03), Vector3(-0.05, 0.18, -0.02), 0.036, 0.028, 4, c_bolt_tip, c_bolt, false, false)
	bolt_mb.add_cone(Vector3(-0.05, 0.18, -0.02), Vector3(0.03, 0.34, 0.02), 0.026, 4, c_bolt, c_bolt_tip, false)
	_bolt_mmi = _make_mmi(bolt_mb.commit(), _mat_glow, _bolt_cap, true, false)

	_shard_cap = fx_cap * STATUS_SHARDS
	var shard_mb := MeshBuilder.new()
	shard_mb.shade_top = 1.08
	shard_mb.shade_bot = 0.85
	var c_ice := Color(0.55, 0.86, 1.0)
	var c_ice_tip := Color(0.92, 0.98, 1.0)
	shard_mb.add_cone(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.24, 0.0), 0.075, 4, c_ice, c_ice_tip, false)
	shard_mb.add_cone(Vector3(0.0, 0.0, 0.0), Vector3(0.0, -0.10, 0.0), 0.075, 4, c_ice, Color(0.32, 0.62, 0.92), false)
	_shard_mmi = _make_mmi(shard_mb.commit(), _mat_glow, _shard_cap, true, false)


func _ensure_shadow_cap(needed: int) -> void:
	if needed <= _shadow_cap:
		return
	var new_cap := _shadow_cap
	while new_cap < needed:
		new_cap *= 2
	_shadow_cap = new_cap
	_grow_mmi(_shadow_mmi, new_cap)


func _ensure_status_cap(mmi_star_need: int, mmi_bolt_need: int, mmi_shard_need: int) -> void:
	if mmi_star_need > _star_cap:
		while _star_cap < mmi_star_need:
			_star_cap *= 2
		_grow_mmi(_star_mmi, _star_cap)
	if mmi_bolt_need > _bolt_cap:
		while _bolt_cap < mmi_bolt_need:
			_bolt_cap *= 2
		_grow_mmi(_bolt_mmi, _bolt_cap)
	if mmi_shard_need > _shard_cap:
		while _shard_cap < mmi_shard_need:
			_shard_cap *= 2
		_grow_mmi(_shard_mmi, _shard_cap)


# =====================================================================
# IMP (height 1.25, radius 0.40) - red-skinned horned demon, glowing eyes
# =====================================================================
func _build_imp_meshes() -> void:
	var skin_hi := Color(0.90, 0.20, 0.14)
	var skin_mid := Color(0.72, 0.12, 0.10)
	var skin_dark := Color(0.42, 0.07, 0.08)
	var horn_base := Color(0.18, 0.12, 0.12)
	var horn_tip := Color(0.76, 0.62, 0.46)
	var cloth := Color(0.19, 0.17, 0.22)
	var buckle := Color(0.68, 0.52, 0.26)
	var claw := Color(0.86, 0.76, 0.60)
	var hoof := Color(0.16, 0.11, 0.12)

	# Body (torso, loincloth, tail, head, ears, curved horns)
	var mb := MeshBuilder.new()
	# Hips & dark loincloth belt
	mb.add_taper(Vector3(0.0, 0.36, 0.02), Vector3(0.0, 0.50, 0.0), 0.16, 0.15, 8, cloth, cloth, true, true, Vector2(1.15, 0.88))
	mb.add_box(Vector3(0.0, 0.45, -0.125), Vector3(0.09, 0.07, 0.04), Vector3.ZERO, buckle)
	# Front/back loin flaps
	mb.add_box(Vector3(0.0, 0.34, -0.10), Vector3(0.14, 0.15, 0.04), Vector3(-0.18, 0.0, 0.0), cloth)
	mb.add_box(Vector3(0.0, 0.35, 0.11), Vector3(0.15, 0.14, 0.04), Vector3(0.18, 0.0, 0.0), cloth)
	# Hunched muscular chest
	mb.add_taper(Vector3(0.0, 0.48, 0.02), Vector3(0.0, 0.78, -0.05), 0.145, 0.20, 8, skin_dark, skin_hi, true, true, Vector2(1.22, 0.88))
	# Broad shoulder cap for strong top-down silhouette
	mb.add_sphere(Vector3(0.0, 0.74, -0.04), 0.175, 8, 5, skin_hi, Vector3(1.36, 0.62, 0.85))
	# Spine spikes on back
	mb.add_cone(Vector3(0.0, 0.72, 0.09), Vector3(0.0, 0.80, 0.17), 0.036, 4, skin_dark, horn_tip)
	mb.add_cone(Vector3(0.0, 0.60, 0.11), Vector3(0.0, 0.66, 0.19), 0.032, 4, skin_dark, horn_tip)
	# Devil tail curving backward
	mb.add_curved(
		[Vector3(0.0, 0.42, 0.12), Vector3(0.0, 0.36, 0.28), Vector3(0.0, 0.48, 0.39), Vector3(0.0, 0.64, 0.36)],
		[0.038, 0.030, 0.022, 0.014],
		[skin_dark, skin_mid, skin_mid, skin_hi], 5
	)
	mb.add_cone(Vector3(0.0, 0.62, 0.36), Vector3(0.0, 0.72, 0.32), 0.042, 4, skin_dark, horn_base)

	# Chunky demon head slightly pitched forward so face & glowing eyes pop from 55°
	var hc := Vector3(0.0, 0.94, -0.10)
	mb.add_sphere(hc, 0.165, 9, 6, skin_hi, Vector3(1.08, 0.98, 1.02))
	# Angled brow ridge lifted slightly so eyes stay visible from high camera
	mb.add_box(hc + Vector3(0.0, 0.075, -0.125), Vector3(0.22, 0.036, 0.06), Vector3(0.26, 0.0, 0.0), skin_dark)
	# Snout / grimacing jaw
	mb.add_box(hc + Vector3(0.0, -0.075, -0.115), Vector3(0.145, 0.062, 0.075), Vector3(-0.14, 0.0, 0.0), skin_mid)
	# Tiny white fangs
	mb.add_cone(hc + Vector3(-0.045, -0.06, -0.145), hc + Vector3(-0.045, -0.015, -0.15), 0.018, 4, claw, Color.WHITE)
	mb.add_cone(hc + Vector3(0.045, -0.06, -0.145), hc + Vector3(0.045, -0.015, -0.15), 0.018, 4, claw, Color.WHITE)
	# Pointed bat-like ears flaring sideways
	for s in [-1.0, 1.0]:
		mb.add_cone(
			hc + Vector3(s * 0.14, 0.02, -0.01),
			hc + Vector3(s * 0.30, 0.11, 0.06),
			0.052, 4, skin_mid, skin_dark
		)
		# Big iconic curved horns reaching exact height ~1.25
		mb.add_curved(
			[
				hc + Vector3(s * 0.095, 0.11, -0.02),
				hc + Vector3(s * 0.20, 0.18, 0.02),
				hc + Vector3(s * 0.26, 0.25, -0.01),
				hc + Vector3(s * 0.24, 0.31, -0.06),
			],
			[0.052, 0.040, 0.024, 0.008],
			[horn_base, horn_base, Color(0.52, 0.40, 0.30), horn_tip],
			6
		)
	_mesh_imp_body = mb.commit()

	# Eyes (pure white vertex color so per-instance color drives glow & status flash)
	var eb := MeshBuilder.new()
	eb.shade_top = 1.0
	eb.shade_bot = 1.0
	var ec := Color.WHITE
	for s in [-1.0, 1.0]:
		eb.add_sphere(hc + Vector3(s * 0.068, 0.028, -0.162), 0.046, 6, 4, ec, Vector3(1.18, 0.80, 0.82), Vector3(0.18, s * -0.25, s * -0.35))
	_mesh_imp_eyes = eb.commit()

	# Arms (pivoted at local origin = shoulder joint)
	_mesh_imp_arm_l = _build_imp_arm(-1.0, skin_hi, skin_mid, cloth, claw)
	_mesh_imp_arm_r = _build_imp_arm(1.0, skin_hi, skin_mid, cloth, claw)

	# Legs (pivoted at local origin = hip joint at y ~ 0.38; foot lands at -0.38 -> y = 0.0)
	_mesh_imp_leg_l = _build_imp_leg(-1.0, skin_mid, skin_dark, hoof)
	_mesh_imp_leg_r = _build_imp_leg(1.0, skin_mid, skin_dark, hoof)


func _build_imp_arm(side: float, skin_hi: Color, skin_mid: Color, cloth: Color, claw: Color) -> ArrayMesh:
	var ab := MeshBuilder.new()
	var elbow := Vector3(side * 0.13, -0.10, -0.05)
	var hand := Vector3(side * 0.19, -0.06, -0.20)
	ab.add_sphere(Vector3.ZERO, 0.072, 6, 4, skin_hi)
	ab.add_taper(Vector3.ZERO, elbow, 0.064, 0.050, 6, skin_hi, skin_mid)
	ab.add_taper(elbow, hand, 0.052, 0.056, 6, skin_mid, skin_hi)
	# Dark wrist bracer
	var bracer_a := elbow.lerp(hand, 0.55)
	ab.add_taper(bracer_a, hand, 0.062, 0.060, 6, cloth, cloth)
	# Palm & 3 chunky pale claws
	ab.add_sphere(hand, 0.052, 5, 4, skin_hi)
	for ci in [-1, 0, 1]:
		var off := Vector3(float(ci) * 0.032, 0.015, -0.025)
		ab.add_cone(hand + off, hand + off + Vector3(side * 0.01 + float(ci) * 0.025, 0.01, -0.085), 0.016, 4, claw, Color.WHITE)
	return ab.commit()


func _build_imp_leg(side: float, skin_mid: Color, skin_dark: Color, hoof: Color) -> ArrayMesh:
	var lb := MeshBuilder.new()
	var knee := Vector3(side * 0.05, -0.18, -0.05)
	var ankle := Vector3(side * 0.02, -0.32, 0.01)
	lb.add_taper(Vector3.ZERO, knee, 0.075, 0.056, 6, skin_mid, skin_dark)
	lb.add_taper(knee, ankle, 0.054, 0.044, 6, skin_dark, skin_mid)
	# Cloven hoof flat on y = -0.38 so feet rest flush at y = 0.0
	lb.add_taper(ankle, Vector3(side * 0.02, -0.38, 0.01), 0.048, 0.056, 6, hoof, hoof, true, true, Vector2(0.95, 1.25))
	return lb.commit()


# =====================================================================
# WOLF (purple spiked flanker matching build/earthshatter/3.png)
# =====================================================================
func _build_wolf_meshes() -> void:
	var fur_dark := Color(0.22, 0.08, 0.40)
	var fur_mid := Color(0.46, 0.16, 0.78)
	var fur_hi := Color(0.68, 0.30, 0.96)
	var fur_tip := Color(0.86, 0.56, 1.00)
	var fang := Color(0.96, 0.93, 0.98)
	var claw := Color(0.82, 0.74, 0.90)

	# Body + spiky mane crest
	var mb := MeshBuilder.new()
	# Deep barrel chest & tapered loin
	mb.add_sphere(Vector3(0.0, 0.72, -0.28), 0.34, 9, 6, fur_mid, Vector3(0.88, 0.94, 1.25))
	mb.add_sphere(Vector3(0.0, 0.68, 0.16), 0.27, 8, 5, fur_dark, Vector3(0.82, 0.85, 1.25))
	mb.add_sphere(Vector3(0.0, 0.72, 0.50), 0.29, 8, 5, fur_mid, Vector3(0.84, 0.90, 1.10))
	# Thick hunched neck
	mb.add_taper(Vector3(0.0, 0.78, -0.34), Vector3(0.0, 0.96, -0.72), 0.28, 0.21, 8, fur_mid, fur_hi, true, true, Vector2(0.92, 1.05))
	# Thick fierce shoulder ruff & swept-back layered mane blades (dire-wolf silhouette!)
	var mane_specs := [
		[Vector3(0.0, 1.02, -0.56), Vector3(0.0, 1.34, -0.14), 0.19],
		[Vector3(0.0, 0.98, -0.32), Vector3(0.0, 1.28, 0.18), 0.175],
		[Vector3(0.0, 0.92, -0.06), Vector3(0.0, 1.18, 0.42), 0.145],
		[Vector3(0.0, 0.85, 0.22), Vector3(0.0, 1.02, 0.62), 0.115],
	]
	for ms in mane_specs:
		mb.add_cone(ms[0], ms[1], ms[2], 5, fur_hi, fur_tip)
	# Thick flaring neck/shoulder collar tufts
	for s in [-1.0, 1.0]:
		mb.add_cone(Vector3(s * 0.18, 0.96, -0.52), Vector3(s * 0.48, 1.14, -0.06), 0.16, 5, fur_mid, fur_tip)
		mb.add_cone(Vector3(s * 0.22, 0.80, -0.38), Vector3(s * 0.56, 0.92, 0.06), 0.145, 5, fur_mid, fur_tip)
		mb.add_cone(Vector3(s * 0.23, 0.66, -0.22), Vector3(s * 0.46, 0.72, 0.20), 0.115, 5, fur_dark, fur_hi)
	_wolf_meshes["body"] = mb.commit()

	# Head (pivoted at neck front (0, 0.94, -0.68))
	var hb := MeshBuilder.new()
	hb.add_sphere(Vector3(0.0, 0.02, -0.14), 0.21, 8, 6, fur_hi, Vector3(0.95, 0.88, 1.15))
	# Fierce upper snout
	hb.add_taper(Vector3(0.0, 0.01, -0.24), Vector3(0.0, -0.02, -0.60), 0.14, 0.075, 6, fur_mid, fur_dark, true, true, Vector2(0.95, 0.78))
	# Nose tip
	hb.add_sphere(Vector3(0.0, 0.01, -0.61), 0.055, 6, 4, Color(0.14, 0.05, 0.20))
	# Upper fangs
	for s in [-1.0, 1.0]:
		hb.add_cone(Vector3(s * 0.052, -0.04, -0.49), Vector3(s * 0.052, -0.12, -0.51), 0.022, 4, fang, Color.WHITE)
		hb.add_cone(Vector3(s * 0.064, -0.03, -0.39), Vector3(s * 0.066, -0.095, -0.40), 0.020, 4, fang, Color.WHITE)
		# Tall swept-back sharp wolf ears
		hb.add_cone(Vector3(s * 0.12, 0.14, -0.06), Vector3(s * 0.22, 0.42, 0.14), 0.088, 4, fur_hi, fur_tip)
		# Cheek fur blades
		hb.add_cone(Vector3(s * 0.16, -0.02, -0.08), Vector3(s * 0.34, 0.0, 0.14), 0.082, 4, fur_mid, fur_tip)
	# Crown tuft
	hb.add_cone(Vector3(0.0, 0.16, -0.04), Vector3(0.0, 0.34, 0.22), 0.10, 4, fur_hi, fur_tip)
	_wolf_meshes["head"] = hb.commit()

	# Glowing magenta-pink eyes
	var eb := MeshBuilder.new()
	eb.shade_top = 1.0
	eb.shade_bot = 1.0
	var ec := Color(1.0, 0.36, 0.96)
	for s in [-1.0, 1.0]:
		eb.add_sphere(Vector3(s * 0.115, 0.075, -0.29), 0.046, 6, 4, ec, Vector3(1.1, 0.72, 1.2), Vector3(0.12, s * -0.28, s * -0.3))
	_wolf_meshes["eyes"] = eb.commit()

	# Articulated lower jaw (pivoted at (0, -0.06, -0.18) inside head)
	var jb := MeshBuilder.new()
	jb.add_taper(Vector3.ZERO, Vector3(0.0, -0.03, -0.38), 0.10, 0.055, 6, fur_dark, fur_mid, true, true, Vector2(0.95, 0.65))
	for s in [-1.0, 1.0]:
		jb.add_cone(Vector3(s * 0.044, 0.01, -0.30), Vector3(s * 0.044, 0.078, -0.32), 0.019, 4, fang, Color.WHITE)
	_wolf_meshes["jaw"] = jb.commit()

	# Legs (pivot at hip/shoulder y = 0.56 -> paw sole rests at -0.56)
	for key in ["leg_fl", "leg_fr", "leg_bl", "leg_br"]:
		var is_front: bool = key.begins_with("leg_f")
		var side := -1.0 if key.ends_with("l") else 1.0
		var lb := MeshBuilder.new()
		var knee := Vector3(side * 0.03, -0.26, -0.08 if is_front else 0.12)
		var ankle := Vector3(side * 0.02, -0.48, 0.02 if is_front else -0.04)
		var top_r := 0.135 if is_front else 0.165
		lb.add_taper(Vector3.ZERO, knee, top_r, 0.095, 6, fur_mid, fur_dark)
		lb.add_taper(knee, ankle, 0.088, 0.068, 6, fur_dark, fur_mid)
		# Fur tuft on calf
		lb.add_cone(knee + Vector3(0.0, 0.02, 0.06), knee + Vector3(side * 0.04, 0.06, 0.22), 0.06, 4, fur_mid, fur_tip)
		# Paw & claws touching -0.56
		lb.add_sphere(Vector3(side * 0.02, -0.52, -0.08), 0.078, 6, 4, fur_dark, Vector3(1.0, 0.55, 1.35))
		for ci in [-1, 0, 1]:
			lb.add_cone(
				Vector3(side * 0.02 + float(ci) * 0.035, -0.53, -0.14),
				Vector3(side * 0.02 + float(ci) * 0.045, -0.54, -0.24),
				0.018, 4, claw, Color.WHITE
			)
		_wolf_meshes[key] = lb.commit()

	# Bushy spiked tail (pivoted at (0, 0.72, 0.68))
	var tb := MeshBuilder.new()
	tb.add_curved(
		[Vector3.ZERO, Vector3(0.0, 0.08, 0.30), Vector3(0.0, 0.18, 0.62), Vector3(0.0, 0.12, 0.90)],
		[0.10, 0.16, 0.14, 0.02],
		[fur_dark, fur_mid, fur_hi, fur_tip], 6
	)
	tb.add_cone(Vector3(0.0, 0.12, 0.26), Vector3(0.0, 0.34, 0.56), 0.11, 4, fur_hi, fur_tip)
	tb.add_cone(Vector3(0.0, 0.16, 0.48), Vector3(0.0, 0.36, 0.80), 0.095, 4, fur_hi, fur_tip)
	_wolf_meshes["tail"] = tb.commit()


func _spawn_wolf_rig() -> Dictionary:
	var root := Node3D.new()
	root.visible = false
	add_child(root)

	var body := _add_part(root, _wolf_meshes["body"], _mat_creature)
	var head := Node3D.new()
	head.position = Vector3(0.0, 0.94, -0.68)
	body.add_child(head)
	var head_m := _add_part(head, _wolf_meshes["head"], _mat_creature)
	_add_part(head, _wolf_meshes["eyes"], _mat_glow, false)
	var jaw := _add_part(head, _wolf_meshes["jaw"], _mat_creature)
	jaw.position = Vector3(0.0, -0.06, -0.18)

	var leg_fl := _add_part(body, _wolf_meshes["leg_fl"], _mat_creature)
	leg_fl.position = Vector3(-0.24, 0.56, -0.34)
	var leg_fr := _add_part(body, _wolf_meshes["leg_fr"], _mat_creature)
	leg_fr.position = Vector3(0.24, 0.56, -0.34)
	var leg_bl := _add_part(body, _wolf_meshes["leg_bl"], _mat_creature)
	leg_bl.position = Vector3(-0.22, 0.56, 0.44)
	var leg_br := _add_part(body, _wolf_meshes["leg_br"], _mat_creature)
	leg_br.position = Vector3(0.22, 0.56, 0.44)

	var tail := _add_part(body, _wolf_meshes["tail"], _mat_creature)
	tail.position = Vector3(0.0, 0.72, 0.68)

	return {
		"root": root, "body": body, "head": head, "jaw": jaw,
		"leg_fl": leg_fl, "leg_fr": leg_fr, "leg_bl": leg_bl, "leg_br": leg_br,
		"tail": tail,
		"tint_parts": [body, head_m, jaw, leg_fl, leg_fr, leg_bl, leg_br, tail],
		"base_mats": [_mat_creature, _mat_creature, _mat_creature, _mat_creature, _mat_creature, _mat_creature, _mat_creature, _mat_creature],
		"status_state": 0,
	}


# =====================================================================
# ELITE (height 2.50, armored mace juggernaut matching build/earthshatter/3.png)
# =====================================================================
func _build_elite_meshes() -> void:
	var iron := Color(0.32, 0.35, 0.41)
	var iron_dark := Color(0.20, 0.22, 0.27)
	var iron_hi := Color(0.48, 0.52, 0.59)
	var bronze := Color(0.76, 0.56, 0.26)
	var skin := Color(0.50, 0.39, 0.33)
	var skin_hi := Color(0.62, 0.49, 0.41)
	var skin_dark := Color(0.34, 0.26, 0.22)
	var bone := Color(0.84, 0.76, 0.62)
	var leather := Color(0.26, 0.17, 0.13)

	# Torso flesh & straps
	var tb := MeshBuilder.new()
	tb.add_sphere(Vector3(0.0, 1.56, 0.0), 0.56, 10, 6, skin_hi, Vector3(1.18, 0.96, 0.78))
	tb.add_taper(Vector3(0.0, 0.96, 0.02), Vector3(0.0, 1.44, -0.02), 0.44, 0.52, 9, skin_dark, skin, true, true, Vector2(1.18, 0.78))
	# Heavy neck trap mass
	tb.add_taper(Vector3(0.0, 1.88, -0.02), Vector3(0.0, 2.16, -0.08), 0.44, 0.28, 8, skin_hi, skin)
	# Leather tassets / loincloth
	tb.add_box(Vector3(0.0, 0.80, -0.34), Vector3(0.42, 0.40, 0.09), Vector3(-0.14, 0.0, 0.0), leather)
	tb.add_box(Vector3(0.0, 0.82, 0.34), Vector3(0.44, 0.38, 0.09), Vector3(0.14, 0.0, 0.0), leather)
	_elite_meshes["torso_skin"] = tb.commit()

	# Torso heavy iron armor & bronze trim
	var ab := MeshBuilder.new()
	# Heavy chest harness & sculpted riveted cuirass
	ab.add_box(Vector3(0.0, 1.62, -0.36), Vector3(0.78, 0.50, 0.24), Vector3(0.12, 0.0, 0.0), iron)
	ab.add_box(Vector3(0.0, 1.84, -0.42), Vector3(0.82, 0.09, 0.16), Vector3(0.12, 0.0, 0.0), bronze)
	ab.add_box(Vector3(0.0, 1.40, -0.40), Vector3(0.74, 0.08, 0.16), Vector3(0.12, 0.0, 0.0), bronze)
	ab.add_box(Vector3(0.0, 1.62, -0.48), Vector3(0.22, 0.22, 0.08), Vector3(0.12, 0.0, 0.785), bronze)
	for rs in [-0.28, 0.28]:
		ab.add_sphere(Vector3(rs, 1.62, -0.48), 0.042, 5, 3, bronze)
	# Back dorsal carapace plate + 2 short spikes
	ab.add_box(Vector3(0.0, 1.66, 0.36), Vector3(0.84, 0.62, 0.24), Vector3(-0.16, 0.0, 0.0), iron_dark)
	for s in [-1.0, 1.0]:
		ab.add_cone(Vector3(s * 0.28, 1.92, 0.38), Vector3(s * 0.36, 2.26, 0.56), 0.075, 5, iron_hi, bone)
	# Iron collar gorget
	ab.add_taper(Vector3(0.0, 1.88, -0.02), Vector3(0.0, 2.04, -0.04), 0.48, 0.42, 10, iron_dark, bronze, false, false, Vector2(1.16, 0.92))
	# Heavy iron belt & massive bronze buckle
	ab.add_taper(Vector3(0.0, 0.95, 0.0), Vector3(0.0, 1.15, 0.0), 0.48, 0.50, 10, iron_dark, iron, true, true, Vector2(1.18, 0.85))
	ab.add_box(Vector3(0.0, 1.05, -0.43), Vector3(0.28, 0.24, 0.12), Vector3.ZERO, bronze)
	# Side hip tasset armor plates
	for s in [-1.0, 1.0]:
		ab.add_box(Vector3(s * 0.54, 0.86, 0.0), Vector3(0.10, 0.36, 0.46), Vector3(0.0, 0.0, s * 0.20), iron)
		ab.add_box(Vector3(s * 0.57, 0.72, 0.0), Vector3(0.08, 0.07, 0.48), Vector3(0.0, 0.0, s * 0.20), bronze)
	# Shoulder harness straps
	for s in [-1.0, 1.0]:
		ab.add_box_beam(Vector3(s * 0.42, 1.14, -0.34), Vector3(s * 0.52, 1.90, -0.26), 0.12, 0.08, iron_dark)
		ab.add_box_beam(Vector3(s * 0.42, 1.14, 0.32), Vector3(s * 0.52, 1.90, 0.26), 0.12, 0.08, iron_dark)
	_elite_meshes["torso_armor"] = ab.commit()

	# Head (pivoted at (0, 2.08, -0.14))
	var hb := MeshBuilder.new()
	hb.add_sphere(Vector3(0.0, 0.05, 0.0), 0.27, 9, 6, skin_hi, Vector3(1.06, 0.98, 1.05))
	# Heavy horned brow/scowl
	hb.add_box(Vector3(0.0, 0.14, -0.20), Vector3(0.38, 0.11, 0.16), Vector3(0.24, 0.0, 0.0), skin_dark)
	# Lower jaw & huge upturned tusks
	hb.add_box(Vector3(0.0, -0.10, -0.18), Vector3(0.32, 0.14, 0.18), Vector3(-0.1, 0.0, 0.0), skin)
	for s in [-1.0, 1.0]:
		hb.add_curved(
			[Vector3(s * 0.11, -0.10, -0.25), Vector3(s * 0.15, -0.02, -0.32), Vector3(s * 0.13, 0.08, -0.30)],
			[0.036, 0.028, 0.008], [bone, bone, Color.WHITE], 5
		)
		# Big sweeping horns
		hb.add_curved(
			[Vector3(s * 0.18, 0.18, -0.02), Vector3(s * 0.34, 0.26, -0.04), Vector3(s * 0.42, 0.40, -0.10)],
			[0.070, 0.052, 0.014], [iron_dark, bone, Color.WHITE], 6
		)
	_elite_meshes["head_skin"] = hb.commit()

	# Iron helm band & crown rim
	var hmb := MeshBuilder.new()
	hmb.add_taper(Vector3(0.0, 0.14, 0.0), Vector3(0.0, 0.26, 0.02), 0.28, 0.25, 9, iron_dark, iron, true, true, Vector2(1.06, 1.05))
	hmb.add_box(Vector3(0.0, 0.24, -0.22), Vector3(0.10, 0.20, 0.09), Vector3(0.2, 0.0, 0.0), bronze)
	_elite_meshes["head_armor"] = hmb.commit()

	# Glowing red-orange eyes
	var eb := MeshBuilder.new()
	eb.shade_top = 1.0
	eb.shade_bot = 1.0
	var ec := Color(1.0, 0.28, 0.10)
	for s in [-1.0, 1.0]:
		eb.add_sphere(Vector3(s * 0.105, 0.06, -0.24), 0.052, 6, 4, ec, Vector3(1.2, 0.72, 0.8), Vector3(0.1, s * -0.25, s * -0.35))
	_elite_meshes["eyes"] = eb.commit()

	# Left & Right Arms with massive spiked horned pauldrons (pivoted at shoulder (±0.74, 1.82, -0.02))
	for s in [-1.0, 1.0]:
		var key_s := "arm_l" if s < 0.0 else "arm_r"
		var skb := MeshBuilder.new()
		var elbow := Vector3(s * 0.22, -0.46, -0.08)
		var fist := Vector3(s * 0.24, -0.84, -0.34)
		skb.add_taper(Vector3.ZERO, elbow, 0.23, 0.19, 8, skin_hi, skin)
		skb.add_taper(elbow, fist, 0.19, 0.18, 8, skin, skin_hi)
		skb.add_sphere(fist, 0.18, 7, 5, skin_hi)
		_elite_meshes[key_s + "_skin"] = skb.commit()

		var arb := MeshBuilder.new()
		# Enormous curved gunmetal pauldron with bronze rim, rivets & curved upward horn
		arb.add_sphere(Vector3(s * 0.04, 0.14, 0.0), 0.42, 10, 6, iron, Vector3(1.12, 0.88, 1.12), Vector3(0.0, 0.0, s * -0.35))
		arb.add_taper(Vector3(s * 0.02, -0.02, 0.0), Vector3(s * 0.06, 0.09, 0.0), 0.46, 0.44, 10, bronze, iron_hi, false, false, Vector2(1.06, 1.06))
		for rv in range(4):
			var r_ang := float(rv) * 0.85 - 1.25
			arb.add_sphere(Vector3(s * (0.34 + cos(r_ang) * 0.08), 0.08, sin(r_ang) * 0.34), 0.045, 5, 3, bronze)
		# Curved main pauldron horn + flank spikes
		arb.add_curved(
			[Vector3(s * 0.14, 0.34, -0.02), Vector3(s * 0.26, 0.54, -0.02), Vector3(s * 0.38, 0.70, -0.05)],
			[0.115, 0.072, 0.015], [iron_dark, iron_hi, bone], 6
		)
		arb.add_cone(Vector3(s * 0.32, 0.20, 0.08), Vector3(s * 0.62, 0.44, 0.18), 0.085, 5, iron_dark, iron_hi)
		arb.add_cone(Vector3(s * 0.26, 0.18, -0.22), Vector3(s * 0.50, 0.36, -0.36), 0.070, 5, iron_dark, bronze)
		# Heavy armored bracer / gauntlet
		var br_a := elbow.lerp(fist, 0.32)
		arb.add_taper(br_a, fist + Vector3(0.0, 0.06, 0.05), 0.22, 0.23, 8, iron_dark, iron_hi)
		arb.add_taper(br_a, br_a.lerp(fist, 0.18), 0.24, 0.24, 8, bronze, bronze)
		arb.add_box(fist + Vector3(s * 0.04, 0.02, -0.14), Vector3(0.24, 0.20, 0.10), Vector3.ZERO, bronze)
		_elite_meshes[key_s + "_armor"] = arb.commit()

	# Colossal spiked morningstar mace (pivoted at right fist)
	var mcb := MeshBuilder.new()
	var shaft_bot := Vector3(0.0, 0.0, 0.38)
	var shaft_top := Vector3(0.0, 0.0, -1.68)
	mcb.add_taper(shaft_bot, shaft_top, 0.075, 0.095, 7, leather, iron_dark)
	mcb.add_sphere(shaft_bot, 0.115, 6, 4, bronze)
	mcb.add_taper(shaft_top + Vector3(0, 0, 0.28), shaft_top + Vector3(0, 0, 0.16), 0.15, 0.17, 8, bronze, bronze)
	var head_c := shaft_top
	mcb.add_sphere(head_c, 0.34, 10, 7, iron_dark)
	# Brass band rings around mace head
	mcb.add_taper(head_c + Vector3(0, 0, -0.09), head_c + Vector3(0, 0, 0.09), 0.36, 0.36, 10, bronze, bronze, false, false)
	# 12 chunky forged spikes projecting outward
	var spike_dirs := [
		Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0),
		Vector3(0.7, 0.7, -0.2).normalized(), Vector3(-0.7, 0.7, -0.2).normalized(),
		Vector3(0.7, -0.7, -0.2).normalized(), Vector3(-0.7, -0.7, -0.2).normalized(),
		Vector3(0.68, 0.25, 0.68).normalized(), Vector3(-0.68, 0.25, 0.68).normalized(),
		Vector3(0, 0.75, 0.65).normalized(),
	]
	for sd in spike_dirs:
		mcb.add_cone(head_c + sd * 0.28, head_c + sd * 0.62, 0.095, 5, iron_hi, bone)
	_elite_meshes["mace"] = mcb.commit()

	# Legs (pivoted at hip y = 0.92; heavy boots rest at -0.92 -> y = 0.0)
	for s in [-1.0, 1.0]:
		var lkey := "leg_l" if s < 0.0 else "leg_r"
		var lsk := MeshBuilder.new()
		lsk.add_taper(Vector3.ZERO, Vector3(s * 0.06, -0.38, -0.06), 0.24, 0.20, 8, skin_dark, skin)
		_elite_meshes[lkey + "_skin"] = lsk.commit()

		var lar := MeshBuilder.new()
		# Iron knee guard
		lar.add_sphere(Vector3(s * 0.06, -0.40, -0.14), 0.16, 7, 5, bronze, Vector3(1.1, 1.1, 0.8))
		# Thick gunmetal greave
		lar.add_taper(Vector3(s * 0.06, -0.38, -0.04), Vector3(s * 0.06, -0.78, 0.0), 0.22, 0.24, 8, iron, iron_dark)
		# Heavy armored boot resting flush at y = -0.92
		lar.add_box(Vector3(s * 0.06, -0.84, -0.10), Vector3(0.36, 0.16, 0.50), Vector3.ZERO, iron_dark)
		lar.add_box(Vector3(s * 0.06, -0.85, -0.34), Vector3(0.34, 0.13, 0.10), Vector3(0.2, 0.0, 0.0), bronze)
		_elite_meshes[lkey + "_armor"] = lar.commit()


func _spawn_elite_rig() -> Dictionary:
	var root := Node3D.new()
	root.visible = false
	add_child(root)

	var body := Node3D.new()
	root.add_child(body)
	var t_skin := _add_part(body, _elite_meshes["torso_skin"], _mat_creature)
	var t_arm := _add_part(body, _elite_meshes["torso_armor"], _mat_armor)

	var head := Node3D.new()
	head.position = Vector3(0.0, 2.13, -0.16)
	body.add_child(head)
	var h_skin := _add_part(head, _elite_meshes["head_skin"], _mat_creature)
	var h_arm := _add_part(head, _elite_meshes["head_armor"], _mat_armor)
	_add_part(head, _elite_meshes["eyes"], _mat_glow, false)

	var arm_l := Node3D.new()
	arm_l.position = Vector3(-0.74, 1.82, -0.02)
	body.add_child(arm_l)
	var al_skin := _add_part(arm_l, _elite_meshes["arm_l_skin"], _mat_creature)
	var al_arm := _add_part(arm_l, _elite_meshes["arm_l_armor"], _mat_armor)

	var arm_r := Node3D.new()
	arm_r.position = Vector3(0.74, 1.82, -0.02)
	body.add_child(arm_r)
	var ar_skin := _add_part(arm_r, _elite_meshes["arm_r_skin"], _mat_creature)
	var ar_arm := _add_part(arm_r, _elite_meshes["arm_r_armor"], _mat_armor)
	var mace := _add_part(arm_r, _elite_meshes["mace"], _mat_armor)
	mace.position = Vector3(0.24, -0.84, -0.34)

	var leg_l := Node3D.new()
	leg_l.position = Vector3(-0.42, 0.92, 0.0)
	root.add_child(leg_l)
	var ll_skin := _add_part(leg_l, _elite_meshes["leg_l_skin"], _mat_creature)
	var ll_arm := _add_part(leg_l, _elite_meshes["leg_l_armor"], _mat_armor)

	var leg_r := Node3D.new()
	leg_r.position = Vector3(0.42, 0.92, 0.0)
	root.add_child(leg_r)
	var lr_skin := _add_part(leg_r, _elite_meshes["leg_r_skin"], _mat_creature)
	var lr_arm := _add_part(leg_r, _elite_meshes["leg_r_armor"], _mat_armor)

	return {
		"root": root, "body": body, "head": head,
		"arm_l": arm_l, "arm_r": arm_r, "mace": mace,
		"leg_l": leg_l, "leg_r": leg_r,
		"tint_parts": [t_skin, t_arm, h_skin, h_arm, al_skin, al_arm, ar_skin, ar_arm, mace, ll_skin, ll_arm, lr_skin, lr_arm],
		"base_mats": [_mat_creature, _mat_armor, _mat_creature, _mat_armor, _mat_creature, _mat_armor, _mat_creature, _mat_armor, _mat_armor, _mat_creature, _mat_armor, _mat_creature, _mat_armor],
		"status_state": 0,
	}


# =====================================================================
# BOAR (massive 3.7m high armored siege boar with flaming tower)
# =====================================================================
func _build_boar_meshes() -> void:
	var hide := Color(0.42, 0.25, 0.17)
	var hide_dark := Color(0.26, 0.15, 0.11)
	var snout_col := Color(0.62, 0.38, 0.32)
	var iron := Color(0.32, 0.32, 0.37)
	var iron_dark := Color(0.20, 0.20, 0.24)
	var bronze := Color(0.78, 0.56, 0.26)
	var war_red := Color(0.84, 0.16, 0.14)
	var wood := Color(0.46, 0.30, 0.18)
	var wood_dark := Color(0.30, 0.19, 0.12)
	var ivory := Color(0.95, 0.87, 0.66)
	var flame_out := Color(1.0, 0.38, 0.08)
	var flame_in := Color(1.0, 0.90, 0.26)

	# Boar fleshy chassis + bristles
	var bb := MeshBuilder.new()
	bb.add_sphere(Vector3(0.0, 1.24, -0.78), 0.90, 10, 7, hide, Vector3(1.04, 0.92, 1.28))
	bb.add_sphere(Vector3(0.0, 1.18, 0.18), 0.78, 9, 6, hide_dark, Vector3(0.96, 0.86, 1.05))
	# Bristly ridge along nape
	for i in range(5):
		var z := -1.30 + float(i) * 0.22
		bb.add_cone(Vector3(0.0, 1.98, z), Vector3(0.0, 2.34 - float(i) * 0.04, z + 0.18), 0.12, 4, hide_dark, Color(0.45, 0.28, 0.20))
	_boar_meshes["boar_hide"] = bb.commit()

	# Boar heavy iron barding armor with crimson war-paint & bronze trim + side lantern cages
	var ba := MeshBuilder.new()
	# Curved saddle/shoulder iron plates hugging rounded boar back
	ba.add_sphere(Vector3(0.0, 1.40, -0.84), 0.92, 12, 6, iron, Vector3(1.08, 0.82, 1.04))
	# Sculpted crimson war-paint chevron hugging top & flanks (matches 3.png!)
	ba.add_cone(Vector3(0.0, 2.08, -0.62), Vector3(0.0, 1.98, -1.52), 0.44, 4, war_red, war_red)
	ba.add_taper(Vector3(0.0, 1.42, -0.78), Vector3(0.0, 1.42, -0.96), 0.96, 0.96, 12, bronze, iron_dark, false, false, Vector2(1.09, 0.84))
	for s in [-1.0, 1.0]:
		ba.add_cone(Vector3(s * 0.78, 1.72, -0.68), Vector3(s * 0.96, 1.24, -1.22), 0.28, 4, war_red, war_red)
		# Bronze armor ridge rivets & spiked flange
		ba.add_box(Vector3(s * 0.94, 1.38, -0.82), Vector3(0.12, 0.18, 1.22), Vector3(0.0, 0.0, s * -0.15), bronze)
		ba.add_cone(Vector3(s * 0.96, 1.72, -1.16), Vector3(s * 1.26, 1.98, -1.32), 0.09, 5, iron_dark, ivory)
		# Harness coupling beams reaching back to siege carriage
		ba.add_box_beam(Vector3(s * 0.88, 1.18, -0.96), Vector3(s * 1.10, 1.02, 0.35), 0.16, 0.18, iron_dark)
		# Side brazier lantern cage brackets (thinner clean iron frame around glowing core)
		var lc := Vector3(s * 1.22, 1.38, -0.96)
		ba.add_box_beam(Vector3(s * 0.92, 1.32, -0.96), lc + Vector3(0.0, -0.16, 0.0), 0.09, 0.09, iron_dark)
		ba.add_taper(lc + Vector3(0.0, -0.22, 0.0), lc + Vector3(0.0, -0.06, 0.0), 0.18, 0.22, 6, iron_dark, bronze)
		ba.add_taper(lc + Vector3(0.0, 0.28, 0.0), lc + Vector3(0.0, 0.37, 0.0), 0.19, 0.09, 6, bronze, iron_dark)
		for bi in range(4):
			var ang := float(bi) / 4.0 * TAU + 0.4
			var off := Vector3(cos(ang) * 0.19, 0.0, sin(ang) * 0.19)
			ba.add_box_beam(lc + off + Vector3(0.0, -0.08, 0.0), lc + off + Vector3(0.0, 0.30, 0.0), 0.028, 0.028, iron_dark)
	_boar_meshes["boar_armor"] = ba.commit()

	# Boar head + massive sweeping ivory tusks (pivoted at (0, 1.26, -1.58))
	var bh := MeshBuilder.new()
	bh.add_sphere(Vector3(0.0, 0.04, -0.26), 0.56, 9, 6, hide, Vector3(1.06, 0.88, 1.15))
	# Broad bristled snout disc with nostrils reaching z ~ -2.65
	bh.add_taper(Vector3(0.0, -0.02, -0.58), Vector3(0.0, -0.06, -1.04), 0.38, 0.25, 8, hide_dark, snout_col, true, true, Vector2(1.06, 0.82))
	bh.add_taper(Vector3(0.0, -0.06, -1.02), Vector3(0.0, -0.06, -1.10), 0.27, 0.23, 8, snout_col, snout_col, true, true, Vector2(1.08, 0.84))
	for s in [-1.0, 1.0]:
		bh.add_sphere(Vector3(s * 0.095, -0.045, -1.10), 0.048, 5, 4, Color(0.14, 0.07, 0.07))
	# Tusks & tufted ears
	for s in [-1.0, 1.0]:
		bh.add_curved(
			[
				Vector3(s * 0.28, -0.14, -0.78),
				Vector3(s * 0.62, -0.10, -1.06),
				Vector3(s * 0.82, 0.16, -1.24),
				Vector3(s * 0.72, 0.56, -1.16),
			],
			[0.14, 0.115, 0.075, 0.016],
			[ivory, ivory, Color(0.98, 0.94, 0.80), Color.WHITE], 7
		)
		# Lower secondary side tusks
		bh.add_cone(Vector3(s * 0.36, -0.18, -0.52), Vector3(s * 0.64, 0.04, -0.72), 0.075, 5, ivory, Color.WHITE)
		# Tufted ears
		bh.add_cone(Vector3(s * 0.42, 0.34, -0.04), Vector3(s * 0.68, 0.68, 0.18), 0.16, 4, hide_dark, snout_col)
	_boar_meshes["head_hide"] = bh.commit()

	# Boar iron face-plate, tapered crimson war crest, cheek guards, tusk bands, nose ring
	var bha := MeshBuilder.new()
	bha.add_box(Vector3(0.0, 0.34, -0.50), Vector3(0.74, 0.16, 0.78), Vector3(0.32, 0.0, 0.0), iron)
	bha.add_cone(Vector3(0.0, 0.44, -0.26), Vector3(0.0, 0.24, -0.92), 0.18, 4, war_red, war_red)
	bha.add_cone(Vector3(0.0, 0.48, -0.34), Vector3(0.0, 0.78, -0.22), 0.10, 5, iron_dark, bronze)
	# Brass nose ring
	bha.add_taper(Vector3(0.0, -0.26, -1.10), Vector3(0.0, -0.14, -1.14), 0.12, 0.12, 8, bronze, bronze, false, false, Vector2(1.0, 0.45))
	for s in [-1.0, 1.0]:
		bha.add_box(Vector3(s * 0.52, 0.08, -0.44), Vector3(0.14, 0.42, 0.56), Vector3(0.12, s * -0.18, 0.0), iron_dark)
		# Iron tusk clamp rings
		bha.add_taper(Vector3(s * 0.48, -0.11, -0.96), Vector3(s * 0.58, -0.09, -1.04), 0.135, 0.128, 7, bronze, iron_dark)
	_boar_meshes["head_armor"] = bha.commit()

	# Boar glowing amber-orange eyes
	var be := MeshBuilder.new()
	be.shade_top = 1.0
	be.shade_bot = 1.0
	var ec := Color(1.0, 0.62, 0.14)
	for s in [-1.0, 1.0]:
		be.add_sphere(Vector3(s * 0.34, 0.18, -0.68), 0.085, 6, 4, ec, Vector3(1.1, 0.72, 1.0), Vector3(0.1, s * -0.3, s * -0.28))
	_boar_meshes["eyes"] = be.commit()

	# Boar stout legs (pivot at y = 0.80 -> hooves rest on -0.80 -> y = 0.0)
	var bl := MeshBuilder.new()
	bl.add_taper(Vector3.ZERO, Vector3(0.0, -0.42, -0.04), 0.24, 0.19, 7, hide, hide_dark)
	bl.add_taper(Vector3(0.0, -0.42, -0.04), Vector3(0.0, -0.80, -0.06), 0.18, 0.20, 7, iron_dark, bronze, true, true, Vector2(0.95, 1.25))
	_boar_meshes["leg"] = bl.commit()

	# Timber-and-iron Siege Tower Carriage (extends z = -0.15 to +2.55, deck y = 1.05..2.85)
	var tw := MeshBuilder.new()
	# Heavy chassis bed & cross axles
	tw.add_box(Vector3(0.0, 0.84, 1.22), Vector3(2.08, 0.28, 2.52), Vector3.ZERO, wood_dark)
	tw.add_box(Vector3(0.0, 0.68, 0.52), Vector3(2.68, 0.20, 0.24), Vector3.ZERO, wood)
	tw.add_box(Vector3(0.0, 0.68, 1.92), Vector3(2.68, 0.20, 0.24), Vector3.ZERO, wood)
	# Lower fortified timber walls
	tw.add_box(Vector3(0.0, 1.44, 1.22), Vector3(1.94, 0.96, 2.26), Vector3.ZERO, wood)
	# Upper tower deck & timber cross braces
	tw.add_box(Vector3(0.0, 2.18, 1.26), Vector3(1.86, 0.48, 2.02), Vector3.ZERO, wood_dark)
	for s in [-1.0, 1.0]:
		# Angled side buttresses
		tw.add_box_beam(Vector3(s * 0.98, 0.98, 0.24), Vector3(s * 0.88, 2.58, 0.36), 0.16, 0.16, wood)
		tw.add_box_beam(Vector3(s * 0.98, 0.98, 2.22), Vector3(s * 0.88, 2.58, 2.12), 0.16, 0.16, wood)
		tw.add_box_beam(Vector3(s * 1.00, 1.12, 0.48), Vector3(s * 1.00, 1.88, 1.96), 0.12, 0.14, wood)
		tw.add_box_beam(Vector3(s * 1.00, 1.88, 0.48), Vector3(s * 1.00, 1.12, 1.96), 0.12, 0.14, wood)
	_boar_meshes["tower_wood"] = tw.commit()

	# Iron framing, spiked battlements, brazier bowls, crimson war shields
	var ti := MeshBuilder.new()
	# 4 corner iron posts rising to y = 2.74
	for cx in [-0.90, 0.90]:
		for cz in [0.32, 2.16]:
			ti.add_box(Vector3(cx, 1.82, cz), Vector3(0.20, 1.84, 0.20), Vector3.ZERO, iron_dark)
			# Corner iron brazier bowl on top (y = 2.74)
			ti.add_taper(Vector3(cx, 2.66, cz), Vector3(cx, 2.86, cz), 0.18, 0.30, 6, iron_dark, bronze)
			ti.add_sphere(Vector3(cx, 2.84, cz), 0.20, 6, 4, flame_out, Vector3(1.0, 0.55, 1.0))
	# Central rear grand brazier cauldron
	ti.add_taper(Vector3(0.0, 2.40, 1.24), Vector3(0.0, 2.78, 1.24), 0.36, 0.56, 8, iron_dark, bronze)
	ti.add_sphere(Vector3(0.0, 2.76, 1.24), 0.42, 7, 4, flame_out, Vector3(1.0, 0.45, 1.0))
	# Iron top crenellations & crimson war banners on sides
	for s in [-1.0, 1.0]:
		ti.add_box(Vector3(s * 0.96, 2.46, 1.24), Vector3(0.14, 0.22, 2.02), Vector3.ZERO, iron)
		ti.add_box(Vector3(s * 1.02, 1.62, 1.24), Vector3(0.08, 0.68, 0.86), Vector3.ZERO, war_red)
		ti.add_box(Vector3(s * 1.05, 1.62, 1.24), Vector3(0.06, 0.24, 0.24), Vector3(0.0, 0.0, 0.785), bronze)
		for sz in [0.68, 1.24, 1.80]:
			ti.add_cone(Vector3(s * 0.96, 2.56, sz), Vector3(s * 1.12, 2.76, sz), 0.075, 4, iron_dark, bronze)
	# Rear ramparts & iron crossband
	ti.add_box(Vector3(0.0, 2.46, 2.22), Vector3(1.94, 0.24, 0.16), Vector3.ZERO, iron)
	ti.add_box(Vector3(0.0, 2.46, 0.28), Vector3(1.94, 0.24, 0.16), Vector3.ZERO, iron)
	_boar_meshes["tower_iron"] = ti.commit()

	# Spiked Siege Wheel (centered at origin, axle along X, outer spike tip at radius 0.68)
	var wb := MeshBuilder.new()
	var w_rad := 0.56
	# Hub
	wb.add_taper(Vector3(-0.18, 0.0, 0.0), Vector3(0.18, 0.0, 0.0), 0.18, 0.18, 8, bronze, bronze)
	# Spokes
	for si in range(6):
		var ang := float(si) / 6.0 * TAU
		var edge := Vector3(0.0, sin(ang) * w_rad, cos(ang) * w_rad)
		wb.add_box_beam(Vector3.ZERO, edge, 0.10, 0.10, wood)
	# Iron rim segments + forged outer spikes touching y = -0.68 when center at y = 0.68
	var segs := 12
	for ri in range(segs):
		var a0 := float(ri) / float(segs) * TAU
		var a1 := float(ri + 1) / float(segs) * TAU
		var p0 := Vector3(0.0, sin(a0) * w_rad, cos(a0) * w_rad)
		var p1 := Vector3(0.0, sin(a1) * w_rad, cos(a1) * w_rad)
		wb.add_box_beam(p0, p1, 0.24, 0.12, iron_dark)
		var am := (a0 + a1) * 0.5
		var dir := Vector3(0.0, sin(am), cos(am))
		wb.add_cone(dir * (w_rad + 0.03), dir * (w_rad + 0.12), 0.062, 4, iron, bronze)
	_boar_meshes["wheel"] = wb.commit()

	# Animated flickering flames (side lanterns + 4 corner braziers + giant central flame rising to y = 3.70!)
	var fb_big := MeshBuilder.new()
	fb_big.shade_top = 1.0
	fb_big.shade_bot = 1.0
	fb_big.add_flame_cluster(Vector3.ZERO, 0.92, 0.36, flame_out, flame_in)
	_boar_meshes["flame_big"] = fb_big.commit()

	var fb_sm := MeshBuilder.new()
	fb_sm.shade_top = 1.0
	fb_sm.shade_bot = 1.0
	fb_sm.add_flame_cluster(Vector3.ZERO, 0.58, 0.20, flame_out, flame_in)
	_boar_meshes["flame_sm"] = fb_sm.commit()


func _spawn_boar_rig() -> Dictionary:
	var root := Node3D.new()
	root.visible = false
	add_child(root)

	var body := Node3D.new()
	root.add_child(body)
	var b_hide := _add_part(body, _boar_meshes["boar_hide"], _mat_creature)
	var b_arm := _add_part(body, _boar_meshes["boar_armor"], _mat_armor)

	var head := Node3D.new()
	head.position = Vector3(0.0, 1.26, -1.58)
	body.add_child(head)
	var h_hide := _add_part(head, _boar_meshes["head_hide"], _mat_creature)
	var h_arm := _add_part(head, _boar_meshes["head_armor"], _mat_armor)
	_add_part(head, _boar_meshes["eyes"], _mat_glow, false)

	var leg_fl := _add_part(body, _boar_meshes["leg"], _mat_creature)
	leg_fl.position = Vector3(-0.62, 0.80, -1.16)
	var leg_fr := _add_part(body, _boar_meshes["leg"], _mat_creature)
	leg_fr.position = Vector3(0.62, 0.80, -1.16)
	var leg_bl := _add_part(body, _boar_meshes["leg"], _mat_creature)
	leg_bl.position = Vector3(-0.56, 0.80, -0.18)
	var leg_br := _add_part(body, _boar_meshes["leg"], _mat_creature)
	leg_br.position = Vector3(0.56, 0.80, -0.18)

	var tower := Node3D.new()
	root.add_child(tower)
	var t_wood := _add_part(tower, _boar_meshes["tower_wood"], _mat_creature)
	var t_iron := _add_part(tower, _boar_meshes["tower_iron"], _mat_armor)

	var wheels: Array = []
	for wp in [
		Vector3(-1.26, 0.68, 0.52), Vector3(1.26, 0.68, 0.52),
		Vector3(-1.26, 0.68, 1.92), Vector3(1.26, 0.68, 1.92),
	]:
		var wm := _add_part(root, _boar_meshes["wheel"], _mat_armor)
		wm.position = wp
		wheels.append(wm)

	# Flames (tower crest reaches 2.78 + 0.92 = 3.70!)
	var flames: Array = []
	var big_f := _add_part(tower, _boar_meshes["flame_big"], _mat_glow, false)
	big_f.position = Vector3(0.0, 2.78, 1.24)
	flames.append(big_f)
	for fp in [
		Vector3(-0.90, 2.84, 0.32), Vector3(0.90, 2.84, 0.32),
		Vector3(-0.90, 2.84, 2.16), Vector3(0.90, 2.84, 2.16),
		Vector3(-1.22, 1.32, -0.96), Vector3(1.22, 1.32, -0.96),
	]:
		var sf := _add_part(tower, _boar_meshes["flame_sm"], _mat_glow, false)
		sf.position = fp
		flames.append(sf)

	var tint_parts: Array = [b_hide, b_arm, h_hide, h_arm, leg_fl, leg_fr, leg_bl, leg_br, t_wood, t_iron]
	var base_mats: Array = [_mat_creature, _mat_armor, _mat_creature, _mat_armor, _mat_creature, _mat_creature, _mat_creature, _mat_creature, _mat_creature, _mat_armor]
	for wm in wheels:
		tint_parts.append(wm)
		base_mats.append(_mat_armor)

	return {
		"root": root, "body": body, "head": head, "tower": tower,
		"leg_fl": leg_fl, "leg_fr": leg_fr, "leg_bl": leg_bl, "leg_br": leg_br,
		"wheels": wheels, "flames": flames,
		"wheel_angle": 0.0,
		"tint_parts": tint_parts, "base_mats": base_mats,
		"status_state": 0,
	}


func _add_part(parent: Node3D, mesh: Mesh, mat: Material, cast_shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _apply_rig_status(rig: Dictionary, shock: float, brittle: float, stun: float) -> void:
	var desired := 0
	if shock > 0.0:
		desired = 1
	elif brittle > 0.0:
		desired = 2
	elif stun > 0.0:
		desired = 3
	if rig["status_state"] == desired:
		return
	rig["status_state"] = desired
	var parts: Array = rig["tint_parts"]
	var bases: Array = rig["base_mats"]
	for i in range(parts.size()):
		var mi: MeshInstance3D = parts[i]
		match desired:
			1: mi.material_override = _mat_shock_override
			2: mi.material_override = _mat_brittle_override
			3: mi.material_override = _mat_stun_override
			_: mi.material_override = bases[i]


# =====================================================================
# PUBLIC API: sync(mobs: Array, time: float)
# =====================================================================
func sync(mobs: Array, time: float) -> void:
	_ensure_init()
	var dt := 0.0
	if _last_time >= 0.0 and time >= _last_time:
		dt = minf(time - _last_time, 0.25)
	_last_time = time

	# Pre-count imp capacity & reset pool usage flags
	var imp_needed := 0
	for m in mobs:
		if String(m.get("kind", "imp")) == "imp":
			imp_needed += 1
	_ensure_imp_cap(maxi(imp_needed, 1))
	_ensure_shadow_cap(maxi(mobs.size(), 1))

	var star_needed := 0
	var bolt_needed := 0
	var shard_needed := 0
	for m in mobs:
		if float(m.get("stun", 0.0)) > 0.0: star_needed += STATUS_STARS
		if float(m.get("shock", 0.0)) > 0.0: bolt_needed += STATUS_BOLTS
		if float(m.get("brittle", 0.0)) > 0.0: shard_needed += STATUS_SHARDS
	_ensure_status_cap(star_needed, bolt_needed, shard_needed)

	var mm_body := _imp_body_mmi.multimesh
	var mm_eyes := _imp_eyes_mmi.multimesh
	var mm_arm_l := _imp_arm_l_mmi.multimesh
	var mm_arm_r := _imp_arm_r_mmi.multimesh
	var mm_leg_l := _imp_leg_l_mmi.multimesh
	var mm_leg_r := _imp_leg_r_mmi.multimesh
	var mm_shadow := _shadow_mmi.multimesh
	var mm_star := _star_mmi.multimesh
	var mm_bolt := _bolt_mmi.multimesh
	var mm_shard := _shard_mmi.multimesh

	var imp_i := 0
	var sh_i := 0
	var st_i := 0
	var bo_i := 0
	var ic_i := 0

	var used_wolves := {}
	var used_elites := {}
	var used_boars := {}
	var next_prev_pos := {}
	var next_speed := {}

	var min_p := Vector3(1e9, 1e9, 1e9)
	var max_p := Vector3(-1e9, -1e9, -1e9)

	for m in mobs:
		var id: int = int(m.get("id", 0))
		var kind: String = String(m.get("kind", "imp"))
		var pos: Vector3 = m.get("pos", Vector3.ZERO)
		var dir: Vector3 = m.get("dir", DEFAULT_FORWARD)
		var wind: float = clampf(float(m.get("wind", 0.0)), 0.0, 1.0)
		var stun: float = maxf(float(m.get("stun", 0.0)), 0.0)
		var shock: float = maxf(float(m.get("shock", 0.0)), 0.0)
		var brittle: float = maxf(float(m.get("brittle", 0.0)), 0.0)
		var hp: float = float(m.get("hp", 1.0))
		var max_hp: float = maxf(float(m.get("max_hp", 1.0)), 0.001)
		var hp_ratio := clampf(hp / max_hp, 0.0, 1.0)

		# Estimate smoothed horizontal speed for responsive gait animation
		var inst_speed := 1.0
		if _prev_pos.has(id) and dt > 0.0001:
			var prev: Vector3 = _prev_pos[id]
			var dx := pos.x - prev.x
			var dz := pos.z - prev.z
			var raw_spd := sqrt(dx * dx + dz * dz) / dt
			var old_spd: float = _smooth_speed.get(id, raw_spd)
			inst_speed = lerpf(old_spd, clampf(raw_spd * 0.25, 0.0, 2.2), clampf(dt * 10.0, 0.0, 1.0))
		else:
			inst_speed = 0.85
		next_prev_pos[id] = pos
		next_speed[id] = inst_speed

		var yaw := _dir_yaw(dir)
		var phase := _hash01(id, 1) * TAU
		var s_var := _hash01(id, 2)
		var air_h := maxf(pos.y, 0.0)

		# Track tight dynamic bounds for frustum culling
		if pos.x - 4.0 < min_p.x: min_p.x = pos.x - 4.0
		if pos.y - 1.0 < min_p.y: min_p.y = pos.y - 1.0
		if pos.z - 4.0 < min_p.z: min_p.z = pos.z - 4.0
		if pos.x + 4.0 > max_p.x: max_p.x = pos.x + 4.0
		if pos.y + 5.0 > max_p.y: max_p.y = pos.y + 5.0
		if pos.z + 4.0 > max_p.z: max_p.z = pos.z + 4.0

		# Shock micro-jitter
		var jitter := Vector3.ZERO
		if shock > 0.0:
			var j := sin(time * 58.0 + phase * 3.0) * 0.045
			jitter = Vector3(j, absf(j) * 0.5, cos(time * 67.0 + phase) * 0.045)

		var shadow_r := 0.45
		var status_h := 1.45
		var status_r := 0.42

		match kind:
			"imp":
				shadow_r = 0.46
				status_h = 1.46
				status_r = 0.36
				var scale := lerpf(0.93, 1.09, s_var)
				var rate := lerpf(7.0, 12.5, clampf(inst_speed, 0.0, 1.0))
				var walk_t := time * rate + phase
				var stride := lerpf(0.18, 0.62, clampf(inst_speed, 0.0, 1.0))
				if stun > 0.0:
					stride = 0.05

				# Attack lunge & overhead double-claw slam
				var atk_swing := 0.0
				var pitch := 0.08 + 0.08 * stride
				if wind > 0.0:
					if wind < 0.72:
						var w := wind / 0.72
						atk_swing = lerpf(0.0, 1.85, w)
						pitch = lerpf(pitch, -0.22, w)
					else:
						var slam := (wind - 0.72) / 0.28
						atk_swing = lerpf(1.85, -1.05, slam * slam)
						pitch = lerpf(-0.22, 0.46, slam)

				var bob := absf(sin(walk_t)) * 0.085 * stride
				var wobble := sin(time * 5.2 + phase) * 0.22 if stun > 0.0 else sin(walk_t) * 0.09 * stride
				if stun > 0.0:
					pitch = 0.28

				var root_b := Basis.from_euler(Vector3(0.0, yaw, 0.0)).scaled(Vector3.ONE * scale)
				if m.get("fallen",false):
					pitch=air_h*1.7
					wobble=air_h*0.55
				var body_b := root_b * Basis.from_euler(Vector3(pitch, sin(walk_t) * 0.14 * stride, wobble))
				var body_pos := pos + jitter + Vector3(0.0, bob, 0.0)
				var body_xf := Transform3D(body_b, body_pos)

				# Subtle per-imp color variation + clear status flashes
				var tint := Color(lerpf(0.92, 1.08, _hash01(id, 3)), lerpf(0.88, 1.06, _hash01(id, 4)), lerpf(0.88, 1.04, _hash01(id, 5)))
				var eye_col := Color(1.0, 0.88, 0.22)
				if wind > 0.15:
					eye_col = eye_col.lerp(Color(1.0, 0.48, 0.12), wind * 0.7)
				if shock > 0.0:
					var flash := 0.5 + 0.5 * sin(time * 42.0 + phase)
					tint = Color(0.75, 1.15, 1.55).lerp(Color(1.15, 1.45, 1.85), flash)
					eye_col = Color(0.55, 0.98, 1.0)
				elif brittle > 0.0:
					tint = Color(0.72, 0.90, 1.38)
					eye_col = Color(0.65, 0.90, 1.0)
				elif stun > 0.0:
					tint = tint * Color(0.84, 0.78, 0.74)
					eye_col = Color(0.95, 0.90, 0.45)

				mm_body.set_instance_transform(imp_i, body_xf)
				mm_body.set_instance_color(imp_i, tint)
				mm_eyes.set_instance_transform(imp_i, body_xf)
				mm_eyes.set_instance_color(imp_i, eye_col)

				# Articulated arms
				var arm_l_rot := Vector3(sin(walk_t) * 0.55 * stride + atk_swing, 0.0, 0.18 + wind * 0.22)
				var arm_r_rot := Vector3(-sin(walk_t) * 0.55 * stride + atk_swing, 0.0, -0.18 - wind * 0.22)
				if stun > 0.0:
					arm_l_rot = Vector3(-0.35, 0.0, 0.55)
					arm_r_rot = Vector3(-0.35, 0.0, -0.55)
				var sh_l := body_pos + body_b * Vector3(-0.22, 0.74, -0.02)
				var sh_r := body_pos + body_b * Vector3(0.22, 0.74, -0.02)
				mm_arm_l.set_instance_transform(imp_i, Transform3D(body_b * Basis.from_euler(arm_l_rot), sh_l))
				mm_arm_l.set_instance_color(imp_i, tint)
				mm_arm_r.set_instance_transform(imp_i, Transform3D(body_b * Basis.from_euler(arm_r_rot), sh_r))
				mm_arm_r.set_instance_color(imp_i, tint)

				# Articulated legs
				var leg_swing := sin(walk_t) * 0.65 * stride
				var hp_l := body_pos + root_b * Vector3(-0.12, 0.38, 0.0)
				var hp_r := body_pos + root_b * Vector3(0.12, 0.38, 0.0)
				mm_leg_l.set_instance_transform(imp_i, Transform3D(root_b * Basis.from_euler(Vector3(-leg_swing, 0.0, 0.0)), hp_l))
				mm_leg_l.set_instance_color(imp_i, tint)
				mm_leg_r.set_instance_transform(imp_i, Transform3D(root_b * Basis.from_euler(Vector3(leg_swing, 0.0, 0.0)), hp_r))
				mm_leg_r.set_instance_color(imp_i, tint)
				imp_i += 1

			"wolf":
				shadow_r = 1.05
				status_h = 1.62
				status_r = 0.76
				var rig := _acquire_rig(_wolf_by_id, _wolf_pool, used_wolves, id, "wolf")
				var root: Node3D = rig["root"]
				root.visible = true
				root.position = pos + jitter
				root.rotation = Vector3(0.0, yaw, 0.0)
				_apply_rig_status(rig, shock, brittle, stun)

				var wt := time * lerpf(6.5, 11.5, clampf(inst_speed, 0.0, 1.0)) + phase
				var strd := lerpf(0.20, 0.85, clampf(inst_speed, 0.0, 1.0))
				if stun > 0.0:
					strd = 0.06
				var body: Node3D = rig["body"]
				var head: Node3D = rig["head"]
				var jaw: Node3D = rig["jaw"]
				var tail: Node3D = rig["tail"]
				var gallop := sin(wt)
				body.position.y = absf(gallop) * 0.14 * strd
				var b_pitch := gallop * 0.10 * strd
				if wind > 0.0:
					b_pitch = lerpf(0.16, -0.22, wind) if wind < 0.7 else lerpf(-0.22, 0.30, (wind - 0.7) / 0.3)
				body.rotation = Vector3(b_pitch, 0.0, sin(time * 4.5 + phase) * 0.16 if stun > 0.0 else 0.0)
				head.rotation = Vector3(-0.14 * wind + sin(wt * 0.5) * 0.05, sin(time * 2.4 + phase) * 0.12 if stun <= 0.0 else sin(time * 6.0) * 0.25, 0.0)
				jaw.rotation = Vector3(0.10 + wind * 0.58 + (0.08 * sin(time * 9.0 + phase) if wind > 0.2 else 0.0), 0.0, 0.0)
				tail.rotation = Vector3(0.14 + wind * 0.22, sin(wt * 1.1) * 0.36, 0.0)
				rig["leg_fl"].rotation.x = sin(wt) * 0.65 * strd + wind * 0.35
				rig["leg_fr"].rotation.x = sin(wt + 0.55) * 0.65 * strd + wind * 0.35
				rig["leg_bl"].rotation.x = -sin(wt) * 0.65 * strd - wind * 0.20
				rig["leg_br"].rotation.x = -sin(wt + 0.55) * 0.65 * strd - wind * 0.20

			"elite":
				shadow_r = 1.38
				status_h = 2.86
				status_r = 0.95
				var rig := _acquire_rig(_elite_by_id, _elite_pool, used_elites, id, "elite")
				var root: Node3D = rig["root"]
				root.visible = true
				root.position = pos + jitter
				root.rotation = Vector3(0.0, yaw, 0.0)
				_apply_rig_status(rig, shock, brittle, stun)

				var et := time * lerpf(3.4, 5.8, clampf(inst_speed, 0.0, 1.0)) + phase
				var strd := lerpf(0.12, 0.72, clampf(inst_speed, 0.0, 1.0))
				if stun > 0.0:
					strd = 0.04
				var body: Node3D = rig["body"]
				var head: Node3D = rig["head"]
				var arm_l: Node3D = rig["arm_l"]
				var arm_r: Node3D = rig["arm_r"]

				# Heavy menacing mace windup & ground slam!
				var twist := 0.0
				var r_pitch := 0.25 + sin(et) * 0.14 * strd
				var r_roll := -0.18
				var l_pitch := -sin(et) * 0.22 * strd
				var body_pitch := 0.06
				if wind > 0.0:
					if wind < 0.72:
						var w := wind / 0.72
						twist = lerpf(0.0, -0.52, w)
						r_pitch = lerpf(0.25, 2.05, w)
						r_roll = lerpf(-0.18, -0.45, w)
						l_pitch = lerpf(0.0, 0.55, w)
						body_pitch = lerpf(0.06, -0.16, w)
					else:
						var s := (wind - 0.72) / 0.28
						var s2 := s * s
						twist = lerpf(-0.52, 0.44, s2)
						r_pitch = lerpf(2.05, -0.82, s2)
						r_roll = lerpf(-0.45, 0.16, s2)
						l_pitch = lerpf(0.55, -0.35, s2)
						body_pitch = lerpf(-0.16, 0.30, s2)
				elif stun > 0.0:
					body_pitch = 0.26
					r_pitch = -0.35
					l_pitch = -0.22

				body.position.y = absf(sin(et)) * 0.075 * strd
				body.rotation = Vector3(body_pitch, twist + sin(et) * 0.08 * strd, sin(time * 3.8 + phase) * 0.12 if stun > 0.0 else sin(et) * 0.04 * strd)
				head.rotation = Vector3(-body_pitch * 0.45, -twist * 0.55 + (sin(time * 5.0 + phase) * 0.18 if stun > 0.0 else 0.0), 0.0)
				arm_l.rotation = Vector3(l_pitch, 0.0, 0.20)
				arm_r.rotation = Vector3(r_pitch, 0.0, r_roll)
				rig["leg_l"].rotation.x = sin(et) * 0.42 * strd
				rig["leg_r"].rotation.x = -sin(et) * 0.42 * strd

			"boar":
				shadow_r = 2.65
				status_h = 4.02
				status_r = 1.55
				var rig := _acquire_rig(_boar_by_id, _boar_pool, used_boars, id, "boar")
				var root: Node3D = rig["root"]
				root.visible = true
				root.position = pos + jitter
				root.rotation = Vector3(0.0, yaw, 0.0)
				_apply_rig_status(rig, shock, brittle, stun)

				var charge_boost := 1.0 + wind * 1.4
				var bt := time * lerpf(5.0, 8.8, clampf(inst_speed, 0.0, 1.0)) * charge_boost + phase
				var strd := lerpf(0.28, 0.90, clampf(inst_speed, 0.0, 1.0))
				if stun > 0.0:
					strd = 0.08
				var body: Node3D = rig["body"]
				var head: Node3D = rig["head"]
				var tower: Node3D = rig["tower"]

				body.position.y = absf(sin(bt)) * 0.09 * strd
				body.rotation = Vector3(wind * 0.10 + sin(bt) * 0.03 * strd, 0.0, sin(bt * 0.5) * 0.03 * strd)
				head.rotation = Vector3(lerpf(0.0, -0.22, wind) + sin(bt) * 0.05 * strd, sin(time * 2.8 + phase) * 0.08 if stun > 0.0 else 0.0, 0.0)
				tower.position.y = sin(bt * 2.0) * 0.035 * strd
				tower.rotation = Vector3(wind * 0.05, 0.0, sin(bt * 0.5) * 0.04 * strd)

				rig["leg_fl"].rotation.x = sin(bt) * 0.55 * strd
				rig["leg_fr"].rotation.x = -sin(bt) * 0.55 * strd
				rig["leg_bl"].rotation.x = -sin(bt) * 0.55 * strd
				rig["leg_br"].rotation.x = sin(bt) * 0.55 * strd

				# Spin spiked iron siege wheels forward around X
				var w_ang: float = rig["wheel_angle"] - maxf(dt, 0.0) * (1.2 + inst_speed * 2.6) * charge_boost
				if dt <= 0.0:
					w_ang = -time * 2.4
				rig["wheel_angle"] = w_ang
				for wm in rig["wheels"]:
					wm.rotation.x = w_ang

				# Roaring animated flames (grow slightly hotter/taller during charge or undamaged)
				var dmg_flare := lerpf(1.22, 1.0, hp_ratio)
				var flames: Array = rig["flames"]
				for fi in range(flames.size()):
					var fl: Node3D = flames[fi]
					var f_ph := phase + float(fi) * 1.9
					var s_y := (0.86 + 0.24 * sin(time * 13.0 + f_ph) + 0.10 * sin(time * 23.0 + f_ph * 1.7)) * (1.0 + wind * 0.28) * dmg_flare
					var s_xz := 0.90 + 0.14 * cos(time * 11.0 + f_ph)
					fl.scale = Vector3(s_xz, s_y, s_xz)
					fl.rotation = Vector3(sin(time * 9.0 + f_ph) * 0.10 + wind * 0.22, time * 1.2 + f_ph, cos(time * 8.0 + f_ph) * 0.10)

		# Grounded contact shadow (stays at y = 0.02 while mob rises during knockup)
		var sh_fade := clampf(1.0 - air_h * 0.18, 0.28, 1.0)
		var sh_scale := shadow_r * lerpf(0.65, 1.0, sh_fade)
		var sh_len := sh_scale * (1.9 if kind == "boar" else (1.55 if kind == "wolf" else 1.0))
		var sh_b := Basis.from_euler(Vector3(0.0, yaw, 0.0)).scaled(Vector3(sh_scale, 1.0, sh_len))
		var sh_pos := Vector3(pos.x, 0.025, pos.z)
		if kind == "boar":
			sh_pos += Vector3(0.0, 0.0, 0.25).rotated(Vector3.UP, yaw)
		mm_shadow.set_instance_transform(sh_i, Transform3D(sh_b, sh_pos))
		mm_shadow.set_instance_color(sh_i, Color(1.0, 1.0, 1.0, sh_fade))
		sh_i += 1

		# Orbiting stun stars
		if stun > 0.0:
			for k in range(STATUS_STARS):
				var ang := time * 4.8 + phase + float(k) * (TAU / float(STATUS_STARS))
				var sp := pos + Vector3(cos(ang) * status_r, status_h + sin(time * 6.0 + ang) * 0.07, sin(ang) * status_r)
				var sb := Basis.from_euler(Vector3(0.0, time * 3.5 + ang, 0.25)).scaled(Vector3.ONE * (1.15 if kind == "boar" else (1.05 if kind == "elite" else 0.78)))
				mm_star.set_instance_transform(st_i, Transform3D(sb, sp))
				mm_star.set_instance_color(st_i, Color(1.0, 1.0, 1.0))
				st_i += 1

		# Crackling shock bolts
		if shock > 0.0:
			for k in range(STATUS_BOLTS):
				var ang := phase + float(k) * (TAU / float(STATUS_BOLTS)) + floorf(time * 14.0) * 1.37
				var bp := pos + Vector3(cos(ang) * (status_r * 1.08), status_h * (0.28 + 0.42 * _hash01(id + k, int(time * 12.0))), sin(ang) * (status_r * 1.08))
				var bs := 0.85 + 0.45 * _hash01(id + k * 7, int(time * 16.0))
				if kind == "boar": bs *= 2.1
				elif kind == "elite": bs *= 1.5
				var bb_b := Basis.from_euler(Vector3(sin(ang) * 0.5, ang, cos(ang) * 0.5)).scaled(Vector3.ONE * bs)
				mm_bolt.set_instance_transform(bo_i, Transform3D(bb_b, bp))
				mm_bolt.set_instance_color(bo_i, Color(0.9, 1.0, 1.0))
				bo_i += 1

		# Brittle frost shards
		if brittle > 0.0:
			for k in range(STATUS_SHARDS):
				var ang := -time * 2.0 + phase + float(k) * (TAU / float(STATUS_SHARDS))
				var ip := pos + Vector3(cos(ang) * (status_r * 1.15), status_h * (0.34 + 0.16 * sin(time * 3.0 + ang)), sin(ang) * (status_r * 1.15))
				var cs := 1.0
				if kind == "boar": cs = 2.0
				elif kind == "elite": cs = 1.45
				elif kind == "wolf": cs = 1.15
				var ib := Basis.from_euler(Vector3(0.28, -ang, 0.22)).scaled(Vector3.ONE * cs)
				mm_shard.set_instance_transform(ic_i, Transform3D(ib, ip))
				mm_shard.set_instance_color(ic_i, Color(1.0, 1.0, 1.0))
				ic_i += 1

	_prev_pos = next_prev_pos
	_smooth_speed = next_speed

	# Hide unused MultiMesh instances & update dynamic bounds
	var bounds := BASE_BOUNDS
	if mobs.size() > 0:
		bounds = AABB(min_p, (max_p - min_p).max(Vector3(4.0, 4.0, 4.0)))

	_finish_mmi(_imp_body_mmi, imp_i, bounds)
	_finish_mmi(_imp_eyes_mmi, imp_i, bounds)
	_finish_mmi(_imp_arm_l_mmi, imp_i, bounds)
	_finish_mmi(_imp_arm_r_mmi, imp_i, bounds)
	_finish_mmi(_imp_leg_l_mmi, imp_i, bounds)
	_finish_mmi(_imp_leg_r_mmi, imp_i, bounds)
	_finish_mmi(_shadow_mmi, sh_i, bounds)
	_finish_mmi(_star_mmi, st_i, bounds)
	_finish_mmi(_bolt_mmi, bo_i, bounds)
	_finish_mmi(_shard_mmi, ic_i, bounds)

	# Hide unused pooled rigs
	_prune_pool(_wolf_by_id, _wolf_pool, used_wolves)
	_prune_pool(_elite_by_id, _elite_pool, used_elites)
	_prune_pool(_boar_by_id, _boar_pool, used_boars)


func _finish_mmi(mmi: MultiMeshInstance3D, count: int, bounds: AABB) -> void:
	mmi.multimesh.visible_instance_count = count
	mmi.visible = count > 0
	if count > 0:
		mmi.custom_aabb = bounds


func _acquire_rig(by_id: Dictionary, pool: Array, used: Dictionary, id: int, kind: String) -> Dictionary:
	var rig: Dictionary
	if by_id.has(id):
		rig = by_id[id]
	elif pool.size() > 0:
		rig = pool.pop_back()
		by_id[id] = rig
	else:
		match kind:
			"wolf": rig = _spawn_wolf_rig()
			"elite": rig = _spawn_elite_rig()
			"boar": rig = _spawn_boar_rig()
		by_id[id] = rig
	used[id] = true
	return rig


func _prune_pool(by_id: Dictionary, pool: Array, used: Dictionary) -> void:
	var stale: Array = []
	for id in by_id:
		if not used.has(id):
			stale.append(id)
	for id in stale:
		var rig: Dictionary = by_id[id]
		rig["root"].visible = false
		pool.append(rig)
		by_id.erase(id)
