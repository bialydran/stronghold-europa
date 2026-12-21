extends Node3D
class_name FortressArena

## Exposed reference to the entire left bridge (x = -7) so the parent can hide
## or collapse it without affecting the right bridge, ravine, or abutments.
var bridge: Node3D

var _built := false
var _rng := RandomNumberGenerator.new()

# Shared materials
var _mat_grass: StandardMaterial3D
var _mat_grass_dark: StandardMaterial3D
var _mat_grass_patch: StandardMaterial3D
var _mat_cliff: StandardMaterial3D
var _mat_cliff_dark: StandardMaterial3D
var _mat_stone: StandardMaterial3D
var _mat_stone_light: StandardMaterial3D
var _mat_stone_dark: StandardMaterial3D
var _mat_cobble_mm: StandardMaterial3D
var _mat_curb_mm: StandardMaterial3D
var _mat_slate: StandardMaterial3D
var _mat_slate_dark: StandardMaterial3D
var _mat_teal: StandardMaterial3D
var _mat_teal_dark: StandardMaterial3D
var _mat_gold: StandardMaterial3D
var _mat_red: StandardMaterial3D
var _mat_red_banner: ShaderMaterial
var _mat_teal_banner: ShaderMaterial
var _mat_gold_banner: ShaderMaterial
var _mat_wood: StandardMaterial3D
var _mat_wood_dark: StandardMaterial3D
var _mat_window_warm: StandardMaterial3D
var _mat_ember: StandardMaterial3D
var _mat_pine_mm: StandardMaterial3D
var _mat_pine_snow_mm: StandardMaterial3D
var _mat_trunk_mm: StandardMaterial3D
var _mat_grass_tuft_mm: StandardMaterial3D
var _mat_flower_mm: StandardMaterial3D
var _mat_boulder_mm: StandardMaterial3D
var _mat_foam: StandardMaterial3D
var _mat_snow: StandardMaterial3D
var _mat_mountain: StandardMaterial3D
var _mat_water: ShaderMaterial
var _mat_waterfall: ShaderMaterial

# Shared reusable meshes
var _mesh_pine_foliage: ArrayMesh
var _mesh_pine_trunk: ArrayMesh
var _mesh_grass_tuft: ArrayMesh
var _mesh_flower: ArrayMesh
var _mesh_boulder: ArrayMesh
var _mesh_cobble: BoxMesh
var _mesh_curb: BoxMesh

# World dimensions (playable flat y=0, x in -15..15, z in -29..14)
const RAVINE_NORTH_Z := -19.0
const RAVINE_SOUTH_Z := -14.0
const RAVINE_CENTER_Z := -16.5
const RAVINE_DEPTH := -6.8
const WATER_Y := -5.85
const BRIDGE_LEFT_X := -7.0
const BRIDGE_RIGHT_X := 7.0
const BRIDGE_WIDTH := 6.0


## Builds the complete Carpathian alpine fortress diorama once.
func build() -> void:
	if _built:
		return
	_built = true
	_rng.seed = 20261221

	_init_materials()
	_init_meshes()

	var terrain_root := _make_group("Terrain")
	var ravine_root := _make_group("Ravine")
	var paths_root := _make_group("Paths")
	var fortress_root := _make_group("Fortress")
	var mountains_root := _make_group("Mountains")
	var water_root := _make_group("WaterfallsAndRiver")
	var foliage_root := _make_group("FoliageAndDetails")

	_build_ground_and_meadow(terrain_root)
	_build_ravine_and_cliffs(ravine_root)
	_build_river(water_root)

	# Build bridges: LEFT bridge exposed via `bridge` property so hiding it
	# cleanly removes deck, cobbles, arches, piers, parapets, banners, lanterns.
	bridge = _build_bridge(BRIDGE_LEFT_X, "LeftBridge", true)
	add_child(bridge)
	var right_bridge := _build_bridge(BRIDGE_RIGHT_X, "RightBridge", false)
	add_child(right_bridge)

	_build_paths_and_plaza(paths_root)
	_build_side_ramparts_and_towers(fortress_root)
	_build_south_terrace(fortress_root)
	_build_north_mountain_pass(fortress_root)
	_build_sentry_cottages_and_props(fortress_root)
	_build_mountains(mountains_root)
	_build_waterfalls(water_root)
	_build_foliage_and_scenery(foliage_root)


# ---------------------------------------------------------------------------
# Materials & Shaders
# ---------------------------------------------------------------------------

func _make_std_mat(color: Color, roughness := 0.82, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _make_mm_mat(roughness := 0.86, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.vertex_color_use_as_albedo = true
	m.roughness = roughness
	m.metallic = metallic
	return m


func _make_banner_shader(primary: Color, stripe: Color, trim: Color) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled;

uniform vec4 primary_col : source_color = vec4(0.77, 0.19, 0.21, 1.0);
uniform vec4 stripe_col : source_color = vec4(0.12, 0.62, 0.61, 1.0);
uniform vec4 trim_col : source_color = vec4(0.92, 0.74, 0.24, 1.0);
uniform float wave_amp = 0.09;
uniform float wave_speed = 3.2;

void vertex() {
	float pin = smoothstep(0.0, 0.95, UV.x);
	float wave = sin(TIME * wave_speed + UV.x * 5.2 + NODE_POSITION_WORLD.x * 0.7 + NODE_POSITION_WORLD.z * 0.5);
	float flutter = sin(TIME * wave_speed * 2.1 + UV.x * 9.0 + UV.y * 4.0) * 0.25;
	VERTEX.z += (wave + flutter) * wave_amp * pin;
	VERTEX.y -= abs(wave) * 0.025 * pin;
}

void fragment() {
	vec3 col = primary_col.rgb;
	if (abs(UV.y - 0.5) < 0.11) {
		col = stripe_col.rgb;
	}
	if (UV.y < 0.11 || UV.y > 0.89 || UV.x > 0.91) {
		col = trim_col.rgb;
	}
	ALBEDO = col;
	ROUGHNESS = 0.72;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = shader
	sm.set_shader_parameter("primary_col", primary)
	sm.set_shader_parameter("stripe_col", stripe)
	sm.set_shader_parameter("trim_col", trim)
	return sm


func _init_materials() -> void:
	# Blue-hour Carpathian alpine meadow palette
	_mat_grass = _make_std_mat(Color("#365d48"), 0.89)
	_mat_grass_dark = _make_std_mat(Color("#27473b"), 0.91)
	_mat_grass_patch = _make_mm_mat(0.92)

	# Stratified limestone & mountain rock
	_mat_cliff = _make_std_mat(Color("#3d4f66"), 0.91)
	_mat_cliff_dark = _make_std_mat(Color("#27354a"), 0.94)
	_mat_stone = _make_std_mat(Color("#8c8e94"), 0.85)
	_mat_stone_light = _make_std_mat(Color("#9ea0a6"), 0.82)
	_mat_stone_dark = _make_std_mat(Color("#5d636e"), 0.88)

	# MultiMesh vertex-colored stone & foliage
	_mat_cobble_mm = _make_mm_mat(0.84)
	_mat_curb_mm = _make_mm_mat(0.80)
	_mat_pine_mm = _make_mm_mat(0.86)
	_mat_pine_snow_mm = _make_mm_mat(0.82)
	_mat_trunk_mm = _make_mm_mat(0.92)
	_mat_grass_tuft_mm = _make_mm_mat(0.88)
	_mat_grass_tuft_mm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_flower_mm = _make_mm_mat(0.75)
	_mat_boulder_mm = _make_mm_mat(0.90)

	# Signature accents: royal blue slate, teal, gold, crimson red
	_mat_slate = _make_std_mat(Color("#214466"), 0.56, 0.08)
	_mat_slate_dark = _make_std_mat(Color("#17304d"), 0.62, 0.08)
	_mat_teal = _make_std_mat(Color("#1f9e9b"), 0.48, 0.06)
	_mat_teal_dark = _make_std_mat(Color("#167678"), 0.58, 0.06)
	_mat_gold = _make_std_mat(Color("#e5b73d"), 0.28, 0.80)
	_mat_red = _make_std_mat(Color("#c43235"), 0.66)

	_mat_red_banner = _make_banner_shader(Color("#c63336"), Color("#1e9e9b"), Color("#ecc24a"))
	_mat_teal_banner = _make_banner_shader(Color("#1e9e9b"), Color("#e8bc45"), Color("#c63336"))
	_mat_gold_banner = _make_banner_shader(Color("#d9a938"), Color("#c63336"), Color("#1e9e9b"))

	# Warm timber
	_mat_wood = _make_std_mat(Color("#6b462d"), 0.84)
	_mat_wood_dark = _make_std_mat(Color("#4b301e"), 0.88)

	# Emissive visual accents (no Light3D nodes created)
	_mat_window_warm = _make_std_mat(Color("#ffb947"), 0.3)
	_mat_window_warm.emission_enabled = true
	_mat_window_warm.emission = Color("#ff8e1a")
	_mat_window_warm.emission_energy_multiplier = 1.9

	_mat_ember = _make_std_mat(Color("#ff741c"), 0.45)
	_mat_ember.emission_enabled = true
	_mat_ember.emission = Color("#ff4e08")
	_mat_ember.emission_energy_multiplier = 2.3

	# Snow & foam
	_mat_snow = _make_std_mat(Color("#cfdbe9"), 0.74)
	_mat_foam = _make_std_mat(Color("#9ebbd6"), 0.45)
	_mat_foam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_foam.albedo_color = Color(0.70, 0.82, 0.94, 0.78)

	# Low-poly faceted mountains with vertex colors
	_mat_mountain = StandardMaterial3D.new()
	_mat_mountain.albedo_color = Color.WHITE
	_mat_mountain.vertex_color_use_as_albedo = true
	_mat_mountain.roughness = 0.88

	# Animated alpine turquoise river shader
	var water_shader := Shader.new()
	water_shader.code = """
shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec4 deep_col : source_color = vec4(0.05, 0.16, 0.30, 0.94);
uniform vec4 shallow_col : source_color = vec4(0.11, 0.34, 0.48, 0.90);
uniform vec4 foam_col : source_color = vec4(0.58, 0.74, 0.88, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float w = sin(wp.x * 1.1 + TIME * 2.4) * 0.06 + cos(wp.z * 2.3 - TIME * 1.8) * 0.04;
	VERTEX.y += w;
}

void fragment() {
	vec2 uv = UV * vec2(26.0, 4.5);
	float n1 = noise(uv + vec2(-TIME * 0.85, sin(TIME * 0.4) * 0.15));
	float n2 = noise(uv * 2.1 + vec2(-TIME * 1.35, 2.7));
	float streak = smoothstep(0.60, 0.83, n1 * 0.65 + n2 * 0.45);
	float bank_foam = smoothstep(0.14, 0.0, min(UV.y, 1.0 - UV.y)) * (0.55 + 0.45 * n2);
	vec3 col = mix(deep_col.rgb, shallow_col.rgb, clamp(n1 * 0.85 + 0.15, 0.0, 1.0));
	col = mix(col, foam_col.rgb, clamp(streak * 0.65 + bank_foam * 0.85, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 0.14;
	SPECULAR = 0.65;
	ALPHA = 0.91;
}
"""
	_mat_water = ShaderMaterial.new()
	_mat_water.shader = water_shader

	# Animated waterfall ribbon shader
	var wf_shader := Shader.new()
	wf_shader.code = """
shader_type spatial;
render_mode cull_disabled;

uniform vec4 water_col : source_color = vec4(0.09, 0.25, 0.44, 0.92);
uniform vec4 foam_col : source_color = vec4(0.45, 0.62, 0.78, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(234.12, 567.89));
	p += dot(p, p + 33.41);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	float v = UV.y;
	float s1 = noise(vec2(UV.x * 10.0, v * 5.0 - TIME * 2.8));
	float s2 = noise(vec2(UV.x * 20.0 + 3.1, v * 9.0 - TIME * 4.1));
	float ribbons = smoothstep(0.36, 0.76, s1 * 0.62 + s2 * 0.55);
	float crest = smoothstep(0.16, 0.0, v);
	float splash = smoothstep(0.78, 1.0, v);
	float foam = clamp(ribbons * 0.72 + crest * 0.9 + splash * 0.95, 0.0, 1.0);
	ALBEDO = mix(water_col.rgb, foam_col.rgb, foam);
	ROUGHNESS = 0.22;
	ALPHA = clamp(0.84 + foam * 0.16, 0.0, 1.0);
}
"""
	_mat_waterfall = ShaderMaterial.new()
	_mat_waterfall.shader = wf_shader


# ---------------------------------------------------------------------------
# Mesh Generation Helpers
# ---------------------------------------------------------------------------

## Adds a triangle guaranteed to face along `outward` under Godot CW front winding.
func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, col: Color) -> void:
	var n := (c - a).cross(b - a)
	st.set_color(col)
	if n.dot(outward) < 0.0:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
	else:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)


func _init_meshes() -> void:
	_mesh_pine_foliage = _build_pine_foliage_mesh()
	_mesh_pine_trunk = _build_pine_trunk_mesh()
	_mesh_grass_tuft = _build_grass_tuft_mesh()
	_mesh_flower = _build_flower_mesh()
	_mesh_boulder = _build_boulder_mesh()

	_mesh_cobble = BoxMesh.new()
	_mesh_cobble.size = Vector3(0.88, 0.06, 0.72)

	_mesh_curb = BoxMesh.new()
	_mesh_curb.size = Vector3(0.46, 0.14, 0.86)


func _build_pine_foliage_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tiers := [
		{"y0": 0.42, "y1": 1.38, "r": 0.92, "sides": 7, "shade": 0.82},
		{"y0": 1.02, "y1": 2.02, "r": 0.74, "sides": 7, "shade": 0.92},
		{"y0": 1.62, "y1": 2.62, "r": 0.56, "sides": 6, "shade": 1.00},
		{"y0": 2.18, "y1": 3.16, "r": 0.36, "sides": 6, "shade": 1.12},
	]
	for t_idx in tiers.size():
		var t: Dictionary = tiers[t_idx]
		var y0: float = t["y0"]
		var y1: float = t["y1"]
		var r: float = t["r"]
		var sides: int = t["sides"]
		var shade: float = t["shade"]
		var rot := float(t_idx) * 0.45
		var apex := Vector3(0.0, y1, 0.0)
		var base_c := Vector3(0.0, y0 + 0.06, 0.0)
		var col_top := Color(clampf(0.95 * shade, 0.0, 1.0), clampf(1.0 * shade, 0.0, 1.0), clampf(0.92 * shade, 0.0, 1.0))
		var col_bot := Color(0.55 * shade, 0.62 * shade, 0.58 * shade)
		for i in sides:
			var a0 := rot + TAU * float(i) / float(sides)
			var a1 := rot + TAU * float(i + 1) / float(sides)
			var r0 := r * (0.94 if i % 2 == 0 else 1.07)
			var r1 := r * (0.94 if (i + 1) % 2 == 0 else 1.07)
			var p0 := Vector3(cos(a0) * r0, y0 + (0.04 if i % 2 == 0 else -0.05), sin(a0) * r0)
			var p1 := Vector3(cos(a1) * r1, y0 + (0.04 if (i + 1) % 2 == 0 else -0.05), sin(a1) * r1)
			var mid := (p0 + p1) * 0.5
			_add_tri(st, apex, p0, p1, Vector3(mid.x, 0.35, mid.z), col_top)
			_add_tri(st, base_c, p1, p0, Vector3(0.0, -1.0, 0.0), col_bot)
	st.generate_normals()
	return st.commit()


func _build_pine_trunk_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 6
	var r0 := 0.21
	var r1 := 0.13
	var h := 0.65
	var col := Color(1.0, 1.0, 1.0)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var b0 := Vector3(cos(a0) * r0, -0.08, sin(a0) * r0)
		var b1 := Vector3(cos(a1) * r0, -0.08, sin(a1) * r0)
		var t0 := Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := Vector3(cos(a1) * r1, h, sin(a1) * r1)
		var out_v := Vector3(cos((a0 + a1) * 0.5), 0.1, sin((a0 + a1) * 0.5))
		_add_tri(st, b0, t0, t1, out_v, col)
		_add_tri(st, b0, t1, b1, out_v, col)
	st.generate_normals()
	return st.commit()


func _build_grass_tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blade_count := 4
	for i in blade_count:
		var ang := TAU * float(i) / float(blade_count) + float(i) * 0.37
		var dx := cos(ang)
		var dz := sin(ang)
		var px := -dz * 0.065
		var pz := dx * 0.065
		var h := 0.24 + float(i % 2) * 0.09
		var lean := 0.11 + float((i + 1) % 2) * 0.05
		var b0 := Vector3(-px, 0.0, -pz)
		var b1 := Vector3(px, 0.0, pz)
		var tip := Vector3(dx * lean, h, dz * lean)
		_add_tri(st, b0, b1, tip, Vector3(dx, 0.5, dz), Color(1.0, 1.0, 1.0))
	st.generate_normals()
	return st.commit()


func _build_flower_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var petals := 5
	var center := Vector3(0.0, 0.13, 0.0)
	var r := 0.09
	for i in petals:
		var a0 := TAU * float(i) / float(petals)
		var a1 := TAU * float(i + 1) / float(petals)
		var p0 := Vector3(cos(a0) * r, 0.10, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, 0.10, sin(a1) * r)
		_add_tri(st, center, p0, p1, Vector3.UP, Color.WHITE)
	st.generate_normals()
	return st.commit()


func _build_boulder_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Faceted low-poly rock (icosahedron-like sculpted dome)
	var rings := 4
	var segs := 7
	var pts: Array = []
	for r_i in range(rings + 1):
		var v := float(r_i) / float(rings)
		var phi := v * PI
		var ring: Array = []
		for s_i in segs:
			var theta := TAU * float(s_i) / float(segs) + float(r_i) * 0.35
			var jitter := 0.84 + 0.28 * absf(sin(theta * 2.1 + phi * 3.3))
			var rad := sin(phi) * jitter
			var y := cos(phi) * 0.68 * (0.9 + 0.15 * cos(theta * 2.0))
			if r_i == rings:
				y = -0.35
			ring.append(Vector3(cos(theta) * rad, y, sin(theta) * rad))
		pts.append(ring)
	for r_i in rings:
		for s_i in segs:
			var ns := (s_i + 1) % segs
			var a: Vector3 = pts[r_i][s_i]
			var b: Vector3 = pts[r_i][ns]
			var c: Vector3 = pts[r_i + 1][ns]
			var d: Vector3 = pts[r_i + 1][s_i]
			var avg := (a + b + c + d) * 0.25
			var shade := clampf(0.76 + avg.y * 0.38, 0.55, 1.08)
			var col := Color(shade, shade, shade * 1.02)
			if r_i > 0:
				_add_tri(st, a, b, c, avg, col)
			if r_i < rings - 1:
				_add_tri(st, a, c, d, avg, col)
	st.generate_normals()
	return st.commit()


# ---------------------------------------------------------------------------
# Node Builders
# ---------------------------------------------------------------------------

func _make_group(node_name: String, parent: Node3D = null) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	if parent != null:
		parent.add_child(n)
	else:
		add_child(n)
	return n


func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot := Vector3.ZERO, node_name := "") -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	if not node_name.is_empty():
		mi.name = node_name
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _add_cyl(parent: Node3D, pos: Vector3, top_r: float, bot_r: float, height: float, mat: Material, segs := 12, rot := Vector3.ZERO) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = height
	cm.radial_segments = segs
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _add_sphere(parent: Node3D, pos: Vector3, radius: float, mat: Material, scale_v := Vector3.ONE, segs := 10) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = segs
	sm.rings = maxi(4, segs / 2)
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.scale = scale_v
	parent.add_child(mi)
	return mi


func _add_multimesh(parent: Node3D, node_name: String, mesh: Mesh, mat: Material, transforms: Array[Transform3D], colors: Array[Color]) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	parent.add_child(mmi)
	return mmi


# ---------------------------------------------------------------------------
# Terrain, Meadows & Ravine
# ---------------------------------------------------------------------------

func _build_ground_and_meadow(parent: Node3D) -> void:
	# North plateau: z -42..-19 (top flat at y = 0.0)
	_add_box(parent, Vector3(0.0, -3.5, -30.5), Vector3(46.0, 7.0, 23.0), _mat_grass, Vector3.ZERO, "NorthPlateau")
	# Outer far northern wings
	_add_box(parent, Vector3(-44.0, -3.2, -33.0), Vector3(44.0, 7.0, 28.0), _mat_grass_dark)
	_add_box(parent, Vector3(44.0, -3.2, -33.0), Vector3(44.0, 7.0, 28.0), _mat_grass_dark)

	# South plateau: z -14..22 (top flat at y = 0.0)
	_add_box(parent, Vector3(0.0, -3.5, 4.0), Vector3(46.0, 7.0, 36.0), _mat_grass, Vector3.ZERO, "SouthPlateau")
	# Outer flank meadows sloping slightly beyond the fortress walls
	_add_box(parent, Vector3(-44.0, -3.7, 4.0), Vector3(44.0, 7.0, 36.0), _mat_grass_dark)
	_add_box(parent, Vector3(44.0, -3.7, 4.0), Vector3(44.0, 7.0, 36.0), _mat_grass_dark)

	# Southern diorama plinth / apron so the arena feels like a crafted tabletop slab
	_add_box(parent, Vector3(0.0, -7.8, 22.8), Vector3(48.0, 2.4, 3.0), _mat_cliff_dark)
	_add_box(parent, Vector3(0.0, -4.6, 22.2), Vector3(47.2, 4.8, 1.4), _mat_cliff)
	# Subtle stone foundation skirting along south foreground edge
	_add_box(parent, Vector3(0.0, -1.35, 22.2), Vector3(46.8, 2.1, 0.9), _mat_stone_dark)

	# Far valley floor under the ravine and surrounding foothills
	_add_box(parent, Vector3(0.0, -7.6, -16.5), Vector3(170.0, 1.6, 130.0), _mat_cliff_dark, Vector3.ZERO, "ValleyFloor")

	# Warm sunlit meadow grass-tone patches flush at y=0.006 for rich painterliness
	var patch_mesh := CylinderMesh.new()
	patch_mesh.top_radius = 1.0
	patch_mesh.bottom_radius = 1.0
	patch_mesh.height = 0.012
	patch_mesh.radial_segments = 10
	var p_xform: Array[Transform3D] = []
	var p_cols: Array[Color] = []
	var patch_palette := [
		Color("#3f6951"),
		Color("#2b4f3d"),
		Color("#487355"),
		Color("#274538"),
		Color("#386149"),
	]
	for i in 54:
		var px := _rng.randf_range(-20.0, 20.0)
		var pz := _rng.randf_range(-34.0, 18.0)
		if pz > RAVINE_NORTH_Z - 0.8 and pz < RAVINE_SOUTH_Z + 0.8:
			continue
		var rx := _rng.randf_range(1.6, 4.6)
		var rz := _rng.randf_range(1.4, 3.8)
		var xf := Transform3D(Basis().rotated(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(rx, 1.0, rz)), Vector3(px, 0.004, pz))
		p_xform.append(xf)
		p_cols.append(patch_palette[i % patch_palette.size()])
	_add_multimesh(parent, "MeadowPatches", patch_mesh, _mat_grass_patch, p_xform, p_cols)

	# Side elevated rocky terrace ledges flanking the outer ramparts (x ±19..28)
	_build_outer_terrace(parent, -1.0)
	_build_outer_terrace(parent, 1.0)


func _build_outer_terrace(parent: Node3D, side: float) -> void:
	# South flank rocky shelf behind rampart
	var base_x := side * 24.5
	_add_box(parent, Vector3(base_x, 0.7, -1.0), Vector3(11.0, 2.2, 26.0), _mat_cliff)
	_add_box(parent, Vector3(base_x, 1.85, -1.0), Vector3(10.6, 0.35, 25.6), _mat_grass)
	# North flank rocky outcrop shelf
	_add_box(parent, Vector3(side * 25.0, 1.1, -27.0), Vector3(12.0, 3.0, 14.5), _mat_cliff_dark)
	_add_box(parent, Vector3(side * 25.0, 2.65, -27.0), Vector3(11.6, 0.4, 14.0), _mat_grass)
	# Stepped cliff shoulder supporting the outer waterfalls
	var wf_x := side * 32.5
	_add_box(parent, Vector3(wf_x, 5.2, -16.8), Vector3(10.5, 24.0, 11.5), _mat_cliff)
	_add_box(parent, Vector3(wf_x + side * 2.2, 11.2, -17.4), Vector3(9.0, 18.0, 12.0), _mat_cliff_dark)
	# Mossy turf cap on top of waterfall cliff
	_add_box(parent, Vector3(wf_x, 17.35, -16.8), Vector3(10.8, 0.65, 11.8), _mat_grass_dark)
	_add_box(parent, Vector3(wf_x + side * 2.2, 20.35, -17.4), Vector3(9.4, 0.75, 12.2), _mat_grass_dark)


func _build_ravine_and_cliffs(parent: Node3D) -> void:
	# Main vertical rocky walls across the entire width z = -19 and z = -14
	_add_box(parent, Vector3(0.0, -3.55, RAVINE_NORTH_Z - 0.55), Vector3(90.0, 6.9, 1.3), _mat_cliff, Vector3.ZERO, "NorthCliffFace")
	_add_box(parent, Vector3(0.0, -3.55, RAVINE_SOUTH_Z + 0.55), Vector3(90.0, 6.9, 1.3), _mat_cliff, Vector3.ZERO, "SouthCliffFace")

	# Horizontal rock strata bands along cliff faces for toy diorama readability
	for band_i in 3:
		var by := -1.4 - float(band_i) * 1.9
		var bmat := _mat_cliff_dark if band_i % 2 == 0 else _mat_stone_dark
		_add_box(parent, Vector3(0.0, by, RAVINE_NORTH_Z + 0.05), Vector3(88.0, 0.45, 0.42), bmat)
		_add_box(parent, Vector3(0.0, by, RAVINE_SOUTH_Z - 0.05), Vector3(88.0, 0.45, 0.42), bmat)

	# Overhanging mossy turf lips along both ravine rims (leaving bridge gaps clean)
	var lip_segments := [
		Vector2(-32.0, -10.3),
		Vector2(-3.7, 3.7),
		Vector2(10.3, 32.0),
	]
	for seg in lip_segments:
		var w: float = seg.y - seg.x
		var cx: float = (seg.x + seg.y) * 0.5
		_add_box(parent, Vector3(cx, -0.14, RAVINE_NORTH_Z + 0.12), Vector3(w, 0.30, 0.52), _mat_grass_dark)
		_add_box(parent, Vector3(cx, -0.14, RAVINE_SOUTH_Z - 0.12), Vector3(w, 0.30, 0.52), _mat_grass_dark)

	# Sculpted rock buttresses jutting from cliff walls (avoiding bridge lanes x ±7)
	var buttress_xs := [-24.0, -19.5, -14.8, -12.1, -1.6, 1.6, 12.1, 14.8, 19.5, 24.0]
	for bx in buttress_xs:
		for side_z in [RAVINE_NORTH_Z + 0.32, RAVINE_SOUTH_Z - 0.32]:
			var bh := _rng.randf_range(4.2, 6.4)
			var bw := _rng.randf_range(1.1, 2.2)
			var bd := _rng.randf_range(0.65, 1.15)
			var bmat := _mat_cliff_dark if _rng.randf() < 0.5 else _mat_cliff
			_add_box(parent, Vector3(bx, -bh * 0.5 - 0.35, side_z), Vector3(bw, bh, bd), bmat, Vector3(0.0, _rng.randf_range(-0.18, 0.18), 0.0))

	# Fixed masonry bridge abutments on the main ground (stay put when left bridge hides!)
	for bx in [BRIDGE_LEFT_X, BRIDGE_RIGHT_X]:
		_build_bridge_abutment(parent, bx, RAVINE_NORTH_Z, 1.0)
		_build_bridge_abutment(parent, bx, RAVINE_SOUTH_Z, -1.0)


func _build_bridge_abutment(parent: Node3D, cx: float, wall_z: float, into_ravine_dir: float) -> void:
	# Sturdy recessed stone bridgehead pad on the ravine edge
	_add_box(parent, Vector3(cx, -0.42, wall_z - into_ravine_dir * 0.32), Vector3(7.1, 0.85, 0.78), _mat_stone_light)
	_add_box(parent, Vector3(cx, -3.6, wall_z - into_ravine_dir * 0.15), Vector3(6.8, 6.4, 0.72), _mat_stone_dark)
	# Twin flanking stone buttress cheeks
	for sx in [-1.0, 1.0]:
		var px: float = cx + sx * 3.35
		_add_box(parent, Vector3(px, -3.45, wall_z + into_ravine_dir * 0.08), Vector3(0.95, 6.9, 1.05), _mat_stone)
		_add_box(parent, Vector3(px, 0.25, wall_z - into_ravine_dir * 0.28), Vector3(1.02, 0.52, 0.92), _mat_stone_light)
		_add_box(parent, Vector3(px, 0.58, wall_z - into_ravine_dir * 0.28), Vector3(0.86, 0.16, 0.78), _mat_teal)


func _build_river(parent: Node3D) -> void:
	# Animated turquoise river running right through the ravine
	var plane := PlaneMesh.new()
	plane.size = Vector2(96.0, 6.2)
	plane.subdivide_width = 48
	plane.subdivide_depth = 8
	var river := MeshInstance3D.new()
	river.name = "AlpineRiver"
	river.mesh = plane
	river.material_override = _mat_water
	river.position = Vector3(0.0, WATER_Y, RAVINE_CENTER_Z)
	parent.add_child(river)

	# River boulders with crisp white foam collars
	var river_rocks := [
		Vector3(-21.5, WATER_Y - 0.1, -15.6),
		Vector3(-15.6, WATER_Y - 0.15, -17.3),
		Vector3(-12.6, WATER_Y - 0.08, -15.3),
		Vector3(-1.4, WATER_Y - 0.05, -16.9),
		Vector3(1.8, WATER_Y - 0.12, -15.4),
		Vector3(12.8, WATER_Y - 0.08, -17.2),
		Vector3(16.2, WATER_Y - 0.15, -15.6),
		Vector3(21.8, WATER_Y - 0.1, -17.1),
	]
	for p in river_rocks:
		var r := _rng.randf_range(0.55, 1.05)
		_add_sphere(parent, p, r, _mat_cliff_dark, Vector3(1.25, 0.62, 0.95), 8)
		_add_cyl(parent, Vector3(p.x, WATER_Y + 0.04, p.z), r * 1.38, r * 1.48, 0.06, _mat_foam, 10)


# ---------------------------------------------------------------------------
# Bridges (LEFT bridge returned as `var bridge: Node3D`)
# ---------------------------------------------------------------------------

func _build_bridge(cx: float, node_name: String, is_left: bool) -> Node3D:
	var root := Node3D.new()
	root.name = node_name

	# Bridge clear deck: width 6.0 (cx - 3.0 .. cx + 3.0), length 5.3 (z -19.15 .. -13.85), top flat at y = 0.0
	var deck_len := 5.3
	_add_box(root, Vector3(cx, -0.26, RAVINE_CENTER_Z), Vector3(BRIDGE_WIDTH, 0.52, deck_len), _mat_stone, Vector3.ZERO, "DeckSlab")
	# Warm timber deck fascia underside trim
	_add_box(root, Vector3(cx, -0.58, RAVINE_CENTER_Z), Vector3(BRIDGE_WIDTH + 0.18, 0.14, deck_len - 0.18), _mat_wood_dark)

	# Flattened cobbled roadway overlay on the bridge deck (multi-colored stones inside bridge node!)
	var cob_xf: Array[Transform3D] = []
	var cob_cols: Array[Color] = []
	var cob_palette := [Color("#948f88"), Color("#827d77"), Color("#9d9790"), Color("#75716c")]
	var row := 0
	var z_cur := RAVINE_NORTH_Z - 0.05
	while z_cur <= RAVINE_SOUTH_Z + 0.05:
		var x_off := 0.24 if row % 2 == 0 else -0.24
		var x_cur := cx - 2.35 + x_off
		while x_cur <= cx + 2.35:
			var sc := Vector3(_rng.randf_range(0.76, 0.92), 0.72, _rng.randf_range(0.78, 0.94))
			cob_xf.append(Transform3D(Basis().scaled(sc), Vector3(x_cur, 0.012, z_cur)))
			cob_cols.append(cob_palette[_rng.randi() % cob_palette.size()])
			x_cur += 0.88
		row += 1
		z_cur += 0.68
	_add_multimesh(root, "BridgeCobbles", _mesh_cobble, _mat_cobble_mm, cob_xf, cob_cols)

	# Recessed side stone arches (spanning ravine north-to-south)
	var arch_segs := 11
	for sx in [-1.0, 1.0]:
		var wall_x: float = cx + sx * (BRIDGE_WIDTH * 0.5 + 0.18)
		for i in arch_segs:
			var t := (float(i) + 0.5) / float(arch_segs)
			var ang := lerpf(-0.92, 0.92, t)
			var z_pos := RAVINE_CENTER_Z + sin(ang) * 2.75
			var y_pos := -2.85 + cos(ang) * 2.28
			var tilt := -ang * 0.95
			var is_key := i == arch_segs / 2
			var vmat := _mat_stone_light if (i % 2 == 0 or is_key) else _mat_stone
			var vsz := Vector3(0.56 if is_key else 0.46, 0.62 if is_key else 0.48, 0.68 if is_key else 0.62)
			_add_box(root, Vector3(wall_x, y_pos, z_pos), vsz, vmat, Vector3(tilt, 0.0, 0.0))
			if is_key:
				# Gold keystone boss emblem on outer bridge face
				_add_box(root, Vector3(wall_x + sx * 0.30, y_pos, z_pos), Vector3(0.08, 0.32, 0.32), _mat_gold)

		# Solid spandrel fill connecting arch to deck
		for s_i in 6:
			var st_t := (float(s_i) + 0.5) / 6.0
			var sz := lerpf(RAVINE_NORTH_Z + 0.2, RAVINE_SOUTH_Z - 0.2, st_t)
			var arch_y := -2.75 + cos((st_t - 0.5) * 1.84) * 2.25
			var fill_h := maxf(0.35, -0.26 - arch_y)
			_add_box(root, Vector3(wall_x - sx * 0.04, -0.26 - fill_h * 0.5, sz), Vector3(0.38, fill_h, 0.86), _mat_stone_dark)

	# Heavy curved timber ribs beneath the deck
	for tx in [-1.8, 0.0, 1.8]:
		for i in 7:
			var t := (float(i) + 0.5) / 7.0
			var ang := lerpf(-0.85, 0.85, t)
			var z_pos := RAVINE_CENTER_Z + sin(ang) * 2.6
			var y_pos := -2.55 + cos(ang) * 2.02
			_add_box(root, Vector3(cx + tx, y_pos, z_pos), Vector3(0.32, 0.28, 0.92), _mat_wood, Vector3(-ang * 0.95, 0.0, 0.0))

	# Twin cutwater stone piers anchored down to the river floor (included in `bridge`!)
	for sz in [-1.0, 1.0]:
		var pz: float = RAVINE_CENTER_Z + sz * 2.22
		_add_box(root, Vector3(cx, -3.95, pz), Vector3(BRIDGE_WIDTH + 0.58, 6.2, 0.86), _mat_stone_dark)
		# Pointed cutwater prows on both river sides
		for sx in [-1.0, 1.0]:
			var px: float = cx + sx * (BRIDGE_WIDTH * 0.5 + 0.42)
			_add_cyl(root, Vector3(px, -3.85, pz), 0.34, 0.48, 6.0, _mat_stone, 4, Vector3(0.0, PI * 0.25, 0.0))
			# Foam ring around pier at waterline (inside bridge node so hiding bridge clears it!)
			_add_cyl(root, Vector3(px, WATER_Y + 0.05, pz), 0.72, 0.82, 0.07, _mat_foam, 8)
		_add_cyl(root, Vector3(cx, WATER_Y + 0.04, pz), 0.95, 1.08, 0.06, _mat_foam, 10)

	# Low outer bridge parapets (placed strictly OUTSIDE the 6.0 walkable width!)
	for sx in [-1.0, 1.0]:
		var px: float = cx + sx * (BRIDGE_WIDTH * 0.5 + 0.22)
		_add_box(root, Vector3(px, 0.34, RAVINE_CENTER_Z), Vector3(0.42, 0.68, deck_len - 0.15), _mat_stone)
		_add_box(root, Vector3(px, 0.72, RAVINE_CENTER_Z), Vector3(0.50, 0.12, deck_len - 0.1), _mat_stone_light)
		# Scalloped teal shield medallions & gold studs along the outer bridge flank
		for mz in [-1.3, 1.3]:
			_add_box(root, Vector3(px + sx * 0.23, 0.38, RAVINE_CENTER_Z + mz), Vector3(0.07, 0.40, 0.36), _mat_red if is_left else _mat_teal)
			_add_box(root, Vector3(px + sx * 0.26, 0.38, RAVINE_CENTER_Z + mz), Vector3(0.05, 0.16, 0.16), _mat_gold)

		# Four corner lantern bollards with pointed blue-slate mini-caps & gold finials
		for sz in [-1.0, 1.0]:
			var bz: float = RAVINE_CENTER_Z + sz * 2.45
			_add_box(root, Vector3(px, 0.62, bz), Vector3(0.64, 1.24, 0.64), _mat_stone_light)
			_add_box(root, Vector3(px, 1.30, bz), Vector3(0.74, 0.14, 0.74), _mat_gold)
			# Lantern cage
			_add_box(root, Vector3(px, 1.62, bz), Vector3(0.32, 0.42, 0.32), _mat_window_warm)
			_add_box(root, Vector3(px, 1.62, bz), Vector3(0.38, 0.08, 0.38), _mat_wood_dark)
			# Blue-slate pyramid cap + gold finial
			_add_cyl(root, Vector3(px, 2.02, bz), 0.04, 0.38, 0.42, _mat_slate, 4, Vector3(0.0, PI * 0.25, 0.0))
			_add_sphere(root, Vector3(px, 2.28, bz), 0.08, _mat_gold, Vector3.ONE, 8)

		# Small fluttering bridge pennant on outer mid-parapet
		var b_mat := _mat_red_banner if is_left else _mat_teal_banner
		_add_flag_pole(root, Vector3(px, 0.78, RAVINE_CENTER_Z), 1.95, Vector2(1.05, 0.52), b_mat, sx * 0.25)

	return root


# ---------------------------------------------------------------------------
# Stone Paths & Keep Courtyard Plaza
# ---------------------------------------------------------------------------

func _sample_converging_path(side: float, t: float) -> Vector2:
	var p0 := Vector2(side * 7.0, -6.0)
	var p1 := Vector2(side * 7.0, -1.5)
	var p2 := Vector2(0.0, -1.2)
	var p3 := Vector2(0.0, 3.0)
	var u := 1.0 - t
	return p0 * (u * u * u) + p1 * (3.0 * u * u * t) + p2 * (3.0 * u * t * t) + p3 * (t * t * t)


func _sample_converging_tangent(side: float, t: float) -> Vector2:
	var p0 := Vector2(side * 7.0, -6.0)
	var p1 := Vector2(side * 7.0, -1.5)
	var p2 := Vector2(0.0, -1.2)
	var p3 := Vector2(0.0, 3.0)
	var u := 1.0 - t
	return (p1 - p0) * (3.0 * u * u) + (p2 - p1) * (6.0 * u * t) + (p3 - p2) * (3.0 * t * t)


func _build_paths_and_plaza(parent: Node3D) -> void:
	var cob_xf: Array[Transform3D] = []
	var cob_cols: Array[Color] = []
	var curb_xf: Array[Transform3D] = []
	var curb_cols: Array[Color] = []

	var cob_palette := [
		Color("#928d87"),
		Color("#837e78"),
		Color("#77736e"),
		Color("#8a857f"),
		Color("#6d6a66"),
	]
	var curb_palette := [
		Color("#8b8782"),
		Color("#787673"),
		Color("#95918c"),
	]

	# Flush warm packed-earth/gravel path underlay ribbons so there are no green gaps between flagstones
	var dirt_mat := _make_std_mat(Color("#54504b"), 0.94)
	for sx in [-1.0, 1.0]:
		var px: float = sx * 7.0
		# North lane z -36..-19
		_add_box(parent, Vector3(px, 0.004, -27.5), Vector3(4.3, 0.012, 17.0), dirt_mat)
		# Post-ravine straight lane z -14..-6
		_add_box(parent, Vector3(px, 0.004, -10.0), Vector3(4.3, 0.012, 8.2), dirt_mat)
		# Straight cobbles
		_append_straight_path(cob_xf, cob_cols, curb_xf, curb_cols, px, -35.0, -19.5, 3.6, cob_palette, curb_palette)
		_append_straight_path(cob_xf, cob_cols, curb_xf, curb_cols, px, -13.4, -6.1, 3.6, cob_palette, curb_palette)
		# Curved converging avenues z -6..3
		_append_curved_path(cob_xf, cob_cols, curb_xf, curb_cols, sx, cob_palette, curb_palette, dirt_mat, parent)

	# Central royal avenue from gate (0, 3) to keep plaza (0, 11)
	_add_box(parent, Vector3(0.0, 0.004, 6.8), Vector3(4.6, 0.012, 7.8), dirt_mat)
	_append_straight_path(cob_xf, cob_cols, curb_xf, curb_cols, 0.0, 3.1, 8.2, 3.8, cob_palette, curb_palette)

	# Flush octagonal/circular Keep Courtyard Plaza centered at (0, 11), completely flat for parent keep
	var plaza_pos := Vector3(0.0, 0.0, 11.0)
	_add_cyl(parent, plaza_pos + Vector3(0.0, 0.009, 0.0), 4.65, 4.78, 0.018, _mat_stone_dark, 20)
	_add_cyl(parent, plaza_pos + Vector3(0.0, 0.014, 0.0), 4.25, 4.25, 0.016, _mat_stone_light, 20)
	_add_cyl(parent, plaza_pos + Vector3(0.0, 0.018, 0.0), 3.55, 3.55, 0.014, _mat_slate, 16)
	_add_cyl(parent, plaza_pos + Vector3(0.0, 0.021, 0.0), 3.12, 3.12, 0.014, _mat_stone_light, 16)
	_add_cyl(parent, plaza_pos + Vector3(0.0, 0.024, 0.0), 2.15, 2.15, 0.014, _mat_teal, 12)
	_add_cyl(parent, plaza_pos + Vector3(0.0, 0.027, 0.0), 1.80, 1.80, 0.014, _mat_gold, 12)
	_add_cyl(parent, plaza_pos + Vector3(0.0, 0.030, 0.0), 1.48, 1.48, 0.014, _mat_stone_light, 12)

	# Compass star inlay spokes around keep center
	for i in 8:
		var ang := float(i) * PI * 0.25
		_add_box(parent, plaza_pos + Vector3(sin(ang) * 2.55, 0.026, cos(ang) * 2.55), Vector3(0.28, 0.016, 1.45), _mat_gold, Vector3(0.0, ang, 0.0))

	_add_multimesh(parent, "PathCobbles", _mesh_cobble, _mat_cobble_mm, cob_xf, cob_cols)
	_add_multimesh(parent, "PathCurbs", _mesh_curb, _mat_curb_mm, curb_xf, curb_cols)


func _append_straight_path(
	cob_xf: Array[Transform3D], cob_cols: Array[Color],
	curb_xf: Array[Transform3D], curb_cols: Array[Color],
	cx: float, z0: float, z1: float, width: float,
	cob_palette: Array, curb_palette: Array
) -> void:
	var half_w := width * 0.5
	var z := z0
	var row := 0
	while z <= z1:
		var x_off := 0.20 if row % 2 == 0 else -0.20
		var x := cx - half_w + 0.45 + x_off
		while x <= cx + half_w - 0.35:
			var sc := Vector3(_rng.randf_range(0.76, 0.96), 0.55, _rng.randf_range(0.78, 0.98))
			var rot := _rng.randf_range(-0.08, 0.08)
			cob_xf.append(Transform3D(Basis().rotated(Vector3.UP, rot).scaled(sc), Vector3(x, 0.008, z)))
			cob_cols.append(cob_palette[_rng.randi() % cob_palette.size()])
			x += 0.92
		# Curbs on both edges (skip right across reserved z=-6 wall and z=3 gate centerlines slightly softer)
		for sx in [-1.0, 1.0]:
			var c_h := 0.45 if (absf(z + 6.0) < 1.3 or absf(z - 3.0) < 1.3) else _rng.randf_range(0.72, 1.05)
			var c_pos := Vector3(cx + sx * (half_w + 0.24), 0.025, z)
			var c_sc := Vector3(_rng.randf_range(0.85, 1.15), c_h, _rng.randf_range(0.86, 1.04))
			curb_xf.append(Transform3D(Basis().rotated(Vector3.UP, _rng.randf_range(-0.05, 0.05)).scaled(c_sc), c_pos))
			curb_cols.append(curb_palette[_rng.randi() % curb_palette.size()])
		z += 0.84
		row += 1


func _append_curved_path(
	cob_xf: Array[Transform3D], cob_cols: Array[Color],
	curb_xf: Array[Transform3D], curb_cols: Array[Color],
	side: float, cob_palette: Array, curb_palette: Array,
	dirt_mat: Material, parent: Node3D
) -> void:
	var steps := 14
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var p := _sample_converging_path(side, t)
		var tan2 := _sample_converging_tangent(side, t).normalized()
		var nrm2 := Vector2(-tan2.y, tan2.x)
		var yaw := atan2(tan2.x, tan2.y)

		# Underlay dirt pad
		if i < steps:
			var p_next := _sample_converging_path(side, float(i + 1) / float(steps))
			var mid := (p + p_next) * 0.5
			var seg_len := p.distance_to(p_next) + 0.35
			_add_box(parent, Vector3(mid.x, 0.004, mid.y), Vector3(4.2, 0.012, seg_len), dirt_mat, Vector3(0.0, yaw, 0.0))

		# Cobble row across path width
		for col_i in 4:
			var lateral := (float(col_i) - 1.5) * 0.88 + (0.14 if i % 2 == 0 else -0.14)
			var cp := p + nrm2 * lateral
			var sc := Vector3(_rng.randf_range(0.76, 0.94), 0.55, _rng.randf_range(0.78, 0.96))
			cob_xf.append(Transform3D(Basis().rotated(Vector3.UP, yaw + _rng.randf_range(-0.08, 0.08)).scaled(sc), Vector3(cp.x, 0.009, cp.y)))
			cob_cols.append(cob_palette[_rng.randi() % cob_palette.size()])

		# Curb stones outside path width (skip overlapping inner side where both curves merge near z=3)
		for sx in [-1.0, 1.0]:
			var ep: Vector2 = p + nrm2 * (float(sx) * 2.04)
			if absf(ep.x) < 1.35 and ep.y > 0.4:
				continue
			var c_h := 0.45 if (absf(ep.y + 6.0) < 1.3 or absf(ep.y - 3.0) < 1.3) else _rng.randf_range(0.72, 1.02)
			curb_xf.append(Transform3D(Basis().rotated(Vector3.UP, yaw).scaled(Vector3(1.0, c_h, 0.95)), Vector3(ep.x, 0.025, ep.y)))
			curb_cols.append(curb_palette[_rng.randi() % curb_palette.size()])


# ---------------------------------------------------------------------------
# Scenic Crenellated Side Ramparts, Towers & Flags (OUTSIDE x -15..15)
# ---------------------------------------------------------------------------

func _build_side_ramparts_and_towers(parent: Node3D) -> void:
	for side in [-1.0, 1.0]:
		var wall_x: float = side * 17.5

		# Main southern side curtain wall: z -13.0 .. 12.2 (breaks neatly at ravine)
		_build_crenellated_wall(parent, wall_x, -12.6, 12.2, 4.1, 1.65, side, true)

		# Northern lower flank bastion wall: z -29.0 .. -20.2
		_build_crenellated_wall(parent, wall_x, -29.0, -20.2, 2.55, 1.35, side, false)

		# Dramatic tall ravine-south corner towers framing the gorge
		_build_round_tower(parent, Vector3(side * 17.9, 0.0, -13.0), 2.15, 7.6, true, side, _mat_red_banner if side < 0 else _mat_teal_banner)

		# Flanking buttress turrets right OUTSIDE the parent's z = -6 wall line
		_build_oct_turret(parent, Vector3(side * 17.8, 0.0, -6.0), 1.85, 6.2, side, _mat_teal_banner if side < 0 else _mat_red_banner)

		# Flanking gate-line turrets right OUTSIDE the parent's z = 3 gate line
		_build_oct_turret(parent, Vector3(side * 17.8, 0.0, 3.0), 1.75, 5.8, side, _mat_gold_banner)

		# Grand south corner keep-flank towers
		_build_round_tower(parent, Vector3(side * 17.8, 0.0, 12.2), 2.35, 8.8, true, side, _mat_red_banner if side < 0 else _mat_teal_banner)

		# Smaller north ravine-edge watchtowers
		_build_oct_turret(parent, Vector3(side * 17.8, 0.0, -20.0), 1.55, 4.6, side, _mat_teal_banner if side < 0 else _mat_red_banner)

		# Distant north corner stone pillars at z -29.0
		_build_mini_bastion(parent, Vector3(side * 17.8, 0.0, -29.2), side)


func _build_crenellated_wall(parent: Node3D, x_pos: float, z0: float, z1: float, height: float, thickness: float, side: float, ornate: bool) -> void:
	var length := z1 - z0
	var cz := (z0 + z1) * 0.5
	# Battered stone foundation plinth
	_add_box(parent, Vector3(x_pos, 0.45, cz), Vector3(thickness + 0.48, 1.15, length), _mat_stone_dark)
	# Main ashlar curtain body
	_add_box(parent, Vector3(x_pos, height * 0.5, cz), Vector3(thickness, height, length), _mat_stone)
	# Top projecting timber/stone walkway gallery
	_add_box(parent, Vector3(x_pos, height + 0.16, cz), Vector3(thickness + 0.36, 0.32, length), _mat_stone_light)
	# Inner walkway deck
	_add_box(parent, Vector3(x_pos, height + 0.33, cz), Vector3(thickness + 0.16, 0.06, length), _mat_wood_dark)

	# Alternating merlons + capstones + machicolation corbels along outer and inner rims
	var spacing := 1.45
	var z_cur := z0 + 0.75
	var idx := 0
	while z_cur < z1 - 0.55:
		# Outer parapet merlon
		var ox := x_pos + side * (thickness * 0.5 + 0.04)
		_add_box(parent, Vector3(ox, height + 0.68, z_cur), Vector3(0.38, 0.74, 0.84), _mat_stone)
		_add_box(parent, Vector3(ox, height + 1.09, z_cur), Vector3(0.46, 0.12, 0.92), _mat_slate_dark if ornate else _mat_stone_light)
		# Inner low parapet curb
		var ix := x_pos - side * (thickness * 0.5 + 0.02)
		_add_box(parent, Vector3(ix, height + 0.54, z_cur), Vector3(0.28, 0.42, 1.15), _mat_stone_light)
		# Corbel bracket beneath overhang
		if idx % 2 == 0:
			_add_box(parent, Vector3(x_pos - side * (thickness * 0.5 + 0.12), height - 0.18, z_cur), Vector3(0.24, 0.48, 0.28), _mat_wood)
			_add_box(parent, Vector3(x_pos + side * (thickness * 0.5 + 0.12), height - 0.18, z_cur), Vector3(0.24, 0.48, 0.28), _mat_wood)
		# Heraldic shields on the arena-facing side of the wall for vivid color pops!
		if ornate and idx % 3 == 1 and absf(z_cur + 6.0) > 2.2 and absf(z_cur - 3.0) > 2.2:
			var smat := _mat_red if (idx % 2 == 0) else _mat_teal
			_add_box(parent, Vector3(x_pos - side * (thickness * 0.5 + 0.04), height * 0.60, z_cur), Vector3(0.10, 0.92, 0.68), smat)
			_add_box(parent, Vector3(x_pos - side * (thickness * 0.5 + 0.09), height * 0.60, z_cur), Vector3(0.06, 0.34, 0.34), _mat_gold)
		z_cur += spacing
		idx += 1

	# Decorative blue-slate wall accent band
	if ornate:
		_add_box(parent, Vector3(x_pos - side * (thickness * 0.5 + 0.02), height - 0.52, cz), Vector3(0.08, 0.18, length - 0.4), _mat_teal_dark)


func _build_round_tower(parent: Node3D, base_pos: Vector3, radius: float, body_h: float, grand: bool, side: float, banner_mat: ShaderMaterial) -> void:
	var t := _make_group("RoundTower", parent)
	t.position = base_pos

	# Battered stone foundation
	_add_cyl(t, Vector3(0.0, 0.75, 0.0), radius + 0.22, radius + 0.52, 1.8, _mat_stone_dark, 14)
	# Cylindrical tower shaft
	_add_cyl(t, Vector3(0.0, body_h * 0.5, 0.0), radius * 0.96, radius * 1.05, body_h, _mat_stone, 14)
	# Teal decorative stone stringcourse ring
	_add_cyl(t, Vector3(0.0, body_h * 0.56, 0.0), radius * 1.06, radius * 1.06, 0.28, _mat_teal_dark, 14)
	# Flared timber hoarding gallery top
	_add_cyl(t, Vector3(0.0, body_h + 0.15, 0.0), radius * 1.24, radius * 1.02, 0.46, _mat_wood, 12)
	_add_cyl(t, Vector3(0.0, body_h + 0.82, 0.0), radius * 1.26, radius * 1.24, 0.96, _mat_stone_light, 12)

	# Battlement merlons circling the gallery
	var merlons := 8
	for i in merlons:
		var a := TAU * float(i) / float(merlons)
		var mx := cos(a) * (radius * 1.24)
		var mz := sin(a) * (radius * 1.24)
		_add_box(t, Vector3(mx, body_h + 1.52, mz), Vector3(0.68, 0.58, 0.34), _mat_stone, Vector3(0.0, -a + PI * 0.5, 0.0))
		_add_box(t, Vector3(mx, body_h + 1.84, mz), Vector3(0.76, 0.11, 0.42), _mat_slate_dark, Vector3(0.0, -a + PI * 0.5, 0.0))

	# Corbels supporting gallery overhang
	for i in 12:
		var a := TAU * float(i) / 12.0
		_add_box(t, Vector3(cos(a) * (radius * 1.05), body_h - 0.16, sin(a) * (radius * 1.05)), Vector3(0.24, 0.55, 0.28), _mat_wood_dark, Vector3(0.0, -a, 0.0))

	# Tall warm-lit arched windows with teal shutters facing inward toward the arena
	for wy in [body_h * 0.42, body_h * 0.74]:
		for wa_off in [-0.45, 0.45]:
			var face_a: float = (PI if side > 0.0 else 0.0) + float(wa_off)
			var wx := cos(face_a) * (radius * 0.97)
			var wz := sin(face_a) * (radius * 0.97)
			_add_box(t, Vector3(wx, wy, wz), Vector3(0.18, 0.92, 0.52), _mat_window_warm, Vector3(0.0, -face_a, 0.0))
			_add_box(t, Vector3(wx * 1.02, wy, wz * 1.02), Vector3(0.12, 1.04, 0.68), _mat_teal, Vector3(0.0, -face_a, 0.0))

	# Iconic steep Carpathian royal blue-slate conical roof
	var roof_h := 4.4 if grand else 3.4
	var roof_y := body_h + 1.25 + roof_h * 0.5
	_add_cyl(t, Vector3(0.0, roof_y, 0.0), 0.10, radius * 1.38, roof_h, _mat_slate, 12)
	# Eaves trim collar in gold & teal
	_add_cyl(t, Vector3(0.0, body_h + 1.32, 0.0), radius * 1.40, radius * 1.40, 0.18, _mat_gold, 12)

	# Charming toy-like dormer windows on the conical roof
	for i in 3:
		var a := (PI if side > 0 else 0.0) + float(i - 1) * 1.45
		var dx := cos(a) * (radius * 0.78)
		var dz := sin(a) * (radius * 0.78)
		_add_box(t, Vector3(dx, body_h + 2.45, dz), Vector3(0.75, 0.85, 0.68), _mat_stone_light, Vector3(0.0, -a, 0.0))
		_add_cyl(t, Vector3(dx, body_h + 3.12, dz), 0.04, 0.56, 0.62, _mat_slate_dark, 4, Vector3(0.0, -a + PI * 0.25, 0.0))
		_add_box(t, Vector3(cos(a) * (radius * 1.15), body_h + 2.42, sin(a) * (radius * 1.15)), Vector3(0.12, 0.44, 0.34), _mat_window_warm, Vector3(0.0, -a, 0.0))

	# Gold spire cap, orb, and flowing pennant!
	var top_y := body_h + 1.25 + roof_h
	_add_cyl(t, Vector3(0.0, top_y + 0.35, 0.0), 0.03, 0.24, 0.85, _mat_gold, 8)
	_add_sphere(t, Vector3(0.0, top_y + 0.25, 0.0), 0.22, _mat_gold, Vector3.ONE, 10)
	_add_flag_pole(t, Vector3(0.0, top_y + 0.7, 0.0), 2.3, Vector2(1.95, 0.82), banner_mat, 0.15 if side < 0 else -0.15)


func _build_oct_turret(parent: Node3D, base_pos: Vector3, radius: float, body_h: float, side: float, banner_mat: ShaderMaterial) -> void:
	var t := _make_group("OctTurret", parent)
	t.position = base_pos

	_add_cyl(t, Vector3(0.0, 0.65, 0.0), radius + 0.18, radius + 0.44, 1.5, _mat_stone_dark, 8)
	_add_cyl(t, Vector3(0.0, body_h * 0.5, 0.0), radius * 0.96, radius * 1.04, body_h, _mat_stone, 8)
	_add_cyl(t, Vector3(0.0, body_h + 0.35, 0.0), radius * 1.22, radius * 1.04, 0.78, _mat_stone_light, 8)
	_add_cyl(t, Vector3(0.0, body_h + 0.76, 0.0), radius * 1.26, radius * 1.26, 0.16, _mat_red, 8)

	# Pointed octagonal blue-slate cap
	var roof_h := 3.1
	_add_cyl(t, Vector3(0.0, body_h + 0.82 + roof_h * 0.5, 0.0), 0.08, radius * 1.34, roof_h, _mat_slate, 8)
	_add_sphere(t, Vector3(0.0, body_h + 0.82 + roof_h + 0.14, 0.0), 0.19, _mat_gold, Vector3.ONE, 8)
	_add_flag_pole(t, Vector3(0.0, body_h + 0.82 + roof_h + 0.25, 0.0), 1.85, Vector2(1.45, 0.66), banner_mat, 0.2 * side)

	# Inner glowing slit window & shield
	var dir_x := -side
	_add_box(t, Vector3(dir_x * (radius * 0.98), body_h * 0.68, 0.0), Vector3(0.14, 0.86, 0.34), _mat_window_warm)
	_add_box(t, Vector3(dir_x * (radius * 1.02), body_h * 0.38, 0.0), Vector3(0.12, 0.92, 0.74), _mat_red if side < 0 else _mat_teal)
	_add_box(t, Vector3(dir_x * (radius * 1.07), body_h * 0.38, 0.0), Vector3(0.06, 0.36, 0.36), _mat_gold)


func _build_mini_bastion(parent: Node3D, base_pos: Vector3, side: float) -> void:
	var m := _make_group("NorthBastion", parent)
	m.position = base_pos
	_add_box(m, Vector3(0.0, 1.5, 0.0), Vector3(2.5, 3.0, 2.5), _mat_stone)
	_add_box(m, Vector3(0.0, 3.18, 0.0), Vector3(2.9, 0.36, 2.9), _mat_stone_light)
	_add_cyl(m, Vector3(0.0, 4.18, 0.0), 0.08, 1.82, 1.75, _mat_slate, 4, Vector3(0.0, PI * 0.25, 0.0))
	_add_sphere(m, Vector3(0.0, 5.12, 0.0), 0.16, _mat_gold, Vector3.ONE, 8)
	_add_brazier(m, Vector3(-side * 1.75, 0.0, 0.85))


func _build_south_terrace(parent: Node3D) -> void:
	# Very LOW scenic parapet behind the keep (z = 16.5..18.5) so camera view is unobstructed!
	for sx in [-1.0, 1.0]:
		var seg_x: float = sx * 10.6
		_add_box(parent, Vector3(seg_x, 0.52, 16.4), Vector3(13.2, 1.04, 1.1), _mat_stone)
		_add_box(parent, Vector3(seg_x, 1.10, 16.4), Vector3(13.5, 0.16, 1.28), _mat_stone_light)
		for i in 5:
			var mx: float = seg_x - 5.2 + float(i) * 2.6
			_add_box(parent, Vector3(mx, 1.38, 16.4), Vector3(0.85, 0.42, 0.62), _mat_stone)
			_add_box(parent, Vector3(mx, 1.62, 16.4), Vector3(0.95, 0.09, 0.72), _mat_teal_dark)

	# Low decorative curved lookout apron at center south z = 16.6 (height <= 0.65)
	_add_box(parent, Vector3(0.0, 0.26, 16.8), Vector3(8.2, 0.52, 1.6), _mat_stone_light)
	_add_box(parent, Vector3(0.0, 0.58, 17.35), Vector3(8.2, 0.14, 0.42), _mat_gold)

	# Twin short heraldic standard poles flanking the south vista
	for sx in [-1.0, 1.0]:
		_add_flag_pole(parent, Vector3(sx * 11.5, 1.15, 16.4), 2.9, Vector2(1.45, 0.62), _mat_red_banner if sx < 0 else _mat_teal_banner, 0.08 * sx)
		_add_brazier(parent, Vector3(sx * 4.6, 0.0, 15.8))


func _build_north_mountain_pass(parent: Node3D) -> void:
	# Dramatic twin stone portal archways framing the two incoming paths beyond the playable z=-29 edge!
	for px in [BRIDGE_LEFT_X, BRIDGE_RIGHT_X]:
		var arch := _make_group("PassArch", parent)
		arch.position = Vector3(px, 0.0, -33.6)
		for sx in [-1.0, 1.0]:
			_add_box(arch, Vector3(sx * 3.1, 2.25, 0.0), Vector3(1.55, 4.5, 1.85), _mat_stone)
			_add_box(arch, Vector3(sx * 3.1, 0.55, 0.0), Vector3(1.88, 1.1, 2.15), _mat_stone_dark)
			_add_cyl(arch, Vector3(sx * 3.1, 5.15, 0.0), 0.06, 1.25, 1.45, _mat_slate, 4, Vector3(0.0, PI * 0.25, 0.0))
			_add_sphere(arch, Vector3(sx * 3.1, 5.95, 0.0), 0.14, _mat_gold, Vector3.ONE, 8)
		# Overhead lintel bridge spanning above incoming path (high clearance y=4.0!)
		_add_box(arch, Vector3(0.0, 4.45, 0.0), Vector3(7.2, 1.15, 1.65), _mat_stone)
		_add_box(arch, Vector3(0.0, 5.15, 0.0), Vector3(7.6, 0.28, 1.92), _mat_slate_dark)
		# Heraldic crest in the middle of the arch lintel
		_add_box(arch, Vector3(0.0, 4.45, 0.88), Vector3(1.25, 0.95, 0.14), _mat_red if px < 0 else _mat_teal)
		_add_box(arch, Vector3(0.0, 4.45, 0.96), Vector3(0.55, 0.55, 0.08), _mat_gold)
		# Flanking glowing braziers at pass entrance
		_add_brazier(parent, Vector3(px - 2.65, 0.0, -30.5))
		_add_brazier(parent, Vector3(px + 2.65, 0.0, -30.5))


func _build_sentry_cottages_and_props(parent: Node3D) -> void:
	# Charming toy-like Carpathian half-timbered guard cottages on the outer rocky shelves
	var cottages := [
		{"pos": Vector3(-23.2, 2.0, -4.5), "rot": 0.28, "roof": _mat_slate},
		{"pos": Vector3(-24.4, 2.0, 6.2), "rot": 0.52, "roof": _mat_slate_dark},
		{"pos": Vector3(23.4, 2.0, -3.2), "rot": -0.32, "roof": _mat_slate},
		{"pos": Vector3(24.6, 2.0, 7.0), "rot": -0.48, "roof": _mat_slate_dark},
		{"pos": Vector3(-23.8, 2.8, -26.5), "rot": 0.42, "roof": _mat_slate},
		{"pos": Vector3(23.6, 2.8, -26.0), "rot": -0.38, "roof": _mat_slate_dark},
	]
	for c in cottages:
		_build_cottage(parent, c["pos"], c["rot"], c["roof"])

	# Stacked supply barrels & crates tucked outside the playable corridor
	var prop_spots := [
		Vector3(-19.8, 0.0, -10.0),
		Vector3(-19.6, 0.0, 0.5),
		Vector3(19.8, 0.0, -9.2),
		Vector3(19.6, 0.0, 1.4),
		Vector3(-15.8, 0.0, -24.2),
		Vector3(15.8, 0.0, -24.6),
	]
	for p in prop_spots:
		_add_cyl(parent, p + Vector3(0.0, 0.42, 0.0), 0.34, 0.38, 0.84, _mat_wood, 10)
		_add_cyl(parent, p + Vector3(0.0, 0.62, 0.0), 0.37, 0.37, 0.08, _mat_gold, 10)
		_add_cyl(parent, p + Vector3(0.0, 0.22, 0.0), 0.39, 0.39, 0.08, _mat_gold, 10)
		_add_box(parent, p + Vector3(0.75, 0.38, 0.35), Vector3(0.72, 0.72, 0.72), _mat_wood_dark, Vector3(0.0, 0.35, 0.0))

	# Small warm braziers near the inner bridge approach corners (outside the playable path lanes!)
	for bx in [BRIDGE_LEFT_X, BRIDGE_RIGHT_X]:
		_add_brazier(parent, Vector3(bx - 3.9, 0.0, -12.6))
		_add_brazier(parent, Vector3(bx + 3.9, 0.0, -12.6))
		_add_brazier(parent, Vector3(bx - 3.9, 0.0, -20.4))
		_add_brazier(parent, Vector3(bx + 3.9, 0.0, -20.4))


func _build_cottage(parent: Node3D, pos: Vector3, yaw: float, roof_mat: Material) -> void:
	var c := _make_group("SentryCottage", parent)
	c.position = pos
	c.rotation.y = yaw

	# Stone foundation
	_add_box(c, Vector3(0.0, 0.45, 0.0), Vector3(3.4, 0.9, 2.7), _mat_stone_dark)
	# Warm cream plaster upper story
	_add_box(c, Vector3(0.0, 1.75, 0.0), Vector3(3.2, 1.75, 2.55), _mat_stone_light)
	# Dark half-timber framing beams
	for sx in [-1.56, 1.56]:
		for sz in [-1.24, 1.24]:
			_add_box(c, Vector3(sx, 1.75, sz), Vector3(0.18, 1.78, 0.18), _mat_wood_dark)
	_add_box(c, Vector3(0.0, 1.75, 1.28), Vector3(3.3, 0.14, 0.12), _mat_wood_dark)
	# Warm glowing window + teal shutters + red flower box
	_add_box(c, Vector3(0.0, 1.72, 1.30), Vector3(0.74, 0.68, 0.08), _mat_window_warm)
	for sx in [-0.52, 0.52]:
		_add_box(c, Vector3(sx, 1.72, 1.31), Vector3(0.28, 0.72, 0.09), _mat_teal)
	_add_box(c, Vector3(0.0, 1.32, 1.40), Vector3(0.88, 0.18, 0.22), _mat_wood)
	_add_box(c, Vector3(0.0, 1.44, 1.40), Vector3(0.76, 0.14, 0.16), _mat_red)

	# Steep pitched blue-slate gable roof
	var roof_mesh := _build_gable_roof(3.9, 2.1, 3.2)
	var roof_mi := MeshInstance3D.new()
	roof_mi.mesh = roof_mesh
	roof_mi.material_override = roof_mat
	roof_mi.position = Vector3(0.0, 2.58, 0.0)
	c.add_child(roof_mi)
	# Gold ridge cap
	_add_box(c, Vector3(0.0, 4.68, 0.0), Vector3(4.05, 0.12, 0.22), _mat_gold)
	# Stone chimney
	_add_box(c, Vector3(1.0, 4.05, -0.55), Vector3(0.58, 1.75, 0.58), _mat_stone)
	_add_box(c, Vector3(1.0, 4.98, -0.55), Vector3(0.70, 0.14, 0.70), _mat_stone_light)


func _build_gable_roof(length_x: float, height: float, width_z: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := length_x * 0.5
	var hz := width_z * 0.5
	var fl := Vector3(-hx, 0.0, hz)
	var fr := Vector3(hx, 0.0, hz)
	var bl := Vector3(-hx, 0.0, -hz)
	var br := Vector3(hx, 0.0, -hz)
	var tl := Vector3(-hx, height, 0.0)
	var tr := Vector3(hx, height, 0.0)
	# Front slope
	_add_tri(st, fl, fr, tr, Vector3(0.0, 0.6, 0.8), Color.WHITE)
	_add_tri(st, fl, tr, tl, Vector3(0.0, 0.6, 0.8), Color.WHITE)
	# Back slope
	_add_tri(st, br, bl, tl, Vector3(0.0, 0.6, -0.8), Color.WHITE)
	_add_tri(st, br, tl, tr, Vector3(0.0, 0.6, -0.8), Color.WHITE)
	# Gable end triangles
	_add_tri(st, bl, fl, tl, Vector3(-1.0, 0.0, 0.0), Color.WHITE)
	_add_tri(st, fr, br, tr, Vector3(1.0, 0.0, 0.0), Color.WHITE)
	st.generate_normals()
	return st.commit()


func _add_brazier(parent: Node3D, pos: Vector3) -> void:
	var b := _make_group("Brazier", parent)
	b.position = pos
	_add_cyl(b, Vector3(0.0, 0.42, 0.0), 0.24, 0.36, 0.84, _mat_stone_dark, 6)
	_add_cyl(b, Vector3(0.0, 0.94, 0.0), 0.46, 0.26, 0.26, _mat_gold, 8)
	_add_sphere(b, Vector3(0.0, 1.12, 0.0), 0.28, _mat_ember, Vector3(1.0, 0.68, 1.0), 8)


func _add_flag_pole(parent: Node3D, base_pos: Vector3, pole_h: float, flag_size: Vector2, banner_mat: ShaderMaterial, yaw := 0.0) -> void:
	var g := _make_group("FlagPole", parent)
	g.position = base_pos
	g.rotation.y = yaw
	_add_cyl(g, Vector3(0.0, pole_h * 0.5, 0.0), 0.045, 0.06, pole_h, _mat_wood_dark, 6)
	_add_sphere(g, Vector3(0.0, pole_h + 0.07, 0.0), 0.095, _mat_gold, Vector3.ONE, 8)

	# Custom swallowtail pennant mesh with UV.x=0 pinned at pole, UV.x=1 fluttering tip
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 6
	var half_h := flag_size.y * 0.5
	for i in segs:
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var x0 := u0 * flag_size.x
		var x1 := u1 * flag_size.x
		var t0 := lerpf(half_h, half_h * 0.32, u0)
		var t1 := lerpf(half_h, half_h * 0.32, u1)
		var notch0 := 0.0
		var notch1 := flag_size.x * 0.14 if i == segs - 1 else 0.0
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(Vector3(x0, t0, 0.0))
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(Vector3(x1, t1, 0.0))
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(Vector3(x1 - notch1, -t1, 0.0))
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(Vector3(x0, t0, 0.0))
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(Vector3(x1 - notch1, -t1, 0.0))
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(Vector3(x0 - notch0, -t0, 0.0))
	st.generate_normals()
	var flag_mi := MeshInstance3D.new()
	flag_mi.mesh = st.commit()
	flag_mi.material_override = banner_mat
	flag_mi.position = Vector3(0.05, pole_h - half_h - 0.14, 0.0)
	g.add_child(flag_mi)


# ---------------------------------------------------------------------------
# Jagged Layered Carpathian Mountains with Snowy Peaks
# ---------------------------------------------------------------------------

func _build_mountains(parent: Node3D) -> void:
	# Layer 1: Foothills framing the outer arena & northern pass
	var foothills := [
		{"pos": Vector3(-36.0, -2.0, -40.0), "r": 16.0, "h": 24.0, "snow": 0.72},
		{"pos": Vector3(36.0, -2.0, -41.0), "r": 17.0, "h": 25.0, "snow": 0.72},
		{"pos": Vector3(-22.0, -2.0, -51.0), "r": 14.5, "h": 27.0, "snow": 0.65},
		{"pos": Vector3(23.0, -2.0, -53.0), "r": 15.0, "h": 26.0, "snow": 0.66},
		{"pos": Vector3(-47.0, -2.5, -14.0), "r": 15.5, "h": 27.0, "snow": 0.68},
		{"pos": Vector3(48.0, -2.5, -12.0), "r": 16.0, "h": 28.0, "snow": 0.68},
		{"pos": Vector3(-48.0, -2.5, 10.0), "r": 14.0, "h": 19.0, "snow": 0.82},
		{"pos": Vector3(49.0, -2.5, 12.0), "r": 14.5, "h": 18.0, "snow": 0.84},
	]
	for p in foothills:
		_add_jagged_peak(parent, p["pos"], p["r"], p["h"], p["snow"], false)

	# Layer 2: Mid-range dramatic jagged Carpathian peaks
	var mid_peaks := [
		{"pos": Vector3(-54.0, -3.0, -56.0), "r": 23.0, "h": 42.0, "snow": 0.56},
		{"pos": Vector3(-30.0, -3.0, -68.0), "r": 22.0, "h": 46.0, "snow": 0.54},
		{"pos": Vector3(0.0, -3.0, -78.0), "r": 21.0, "h": 44.0, "snow": 0.56},
		{"pos": Vector3(31.0, -3.0, -68.0), "r": 22.5, "h": 47.0, "snow": 0.53},
		{"pos": Vector3(55.0, -3.0, -55.0), "r": 23.5, "h": 43.0, "snow": 0.57},
		{"pos": Vector3(-66.0, -3.0, -28.0), "r": 21.0, "h": 38.0, "snow": 0.60},
		{"pos": Vector3(67.0, -3.0, -26.0), "r": 22.0, "h": 39.0, "snow": 0.60},
	]
	for p in mid_peaks:
		_add_jagged_peak(parent, p["pos"], p["r"], p["h"], p["snow"], false)

	# Layer 3: Towering far snowy horizon alpine range
	var far_peaks := [
		{"pos": Vector3(-86.0, -3.5, -82.0), "r": 32.0, "h": 62.0, "snow": 0.44},
		{"pos": Vector3(-48.0, -3.5, -96.0), "r": 31.0, "h": 68.0, "snow": 0.42},
		{"pos": Vector3(-16.0, -3.5, -104.0), "r": 29.0, "h": 64.0, "snow": 0.45},
		{"pos": Vector3(18.0, -3.5, -106.0), "r": 30.0, "h": 70.0, "snow": 0.41},
		{"pos": Vector3(52.0, -3.5, -95.0), "r": 32.0, "h": 66.0, "snow": 0.43},
		{"pos": Vector3(88.0, -3.5, -80.0), "r": 33.0, "h": 60.0, "snow": 0.46},
	]
	for p in far_peaks:
		_add_jagged_peak(parent, p["pos"], p["r"], p["h"], p["snow"], true)


func _add_jagged_peak(parent: Node3D, base_pos: Vector3, radius: float, height: float, snowline: float, distant: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var segs := 10
	var rings := 5
	var seed_off := _rng.randf_range(0.0, 100.0)
	var apex_offset := Vector3(_rng.randf_range(-radius * 0.14, radius * 0.14), height, _rng.randf_range(-radius * 0.14, radius * 0.14))

	var grid: Array = []
	for r_i in range(rings + 1):
		var t := float(r_i) / float(rings) # 0=base, 1=apex
		var ring: Array = []
		var ring_r := radius * pow(1.0 - t, 0.88)
		for s_i in segs:
			var ang := TAU * float(s_i) / float(segs) + float(r_i) * 0.21
			if r_i == rings:
				ring.append(apex_offset)
			else:
				var ridge := 0.78 + 0.34 * absf(sin(ang * 2.5 + seed_off)) + 0.18 * cos(ang * 4.0 + t * 5.0 + seed_off)
				var h_j := (sin(ang * 3.0 + seed_off) * 0.06) * height * (1.0 - t)
				var x := lerpf(cos(ang) * ring_r * ridge, apex_offset.x, t * 0.65)
				var z := lerpf(sin(ang) * ring_r * ridge, apex_offset.z, t * 0.65)
				var y := height * pow(t, 0.94) + h_j
				ring.append(Vector3(x, maxf(0.0, y), z))
		grid.append(ring)

	var meadow_col := Color("#1e3633") if not distant else Color("#1e314a")
	var rock_low := Color("#263854") if not distant else Color("#253959")
	var rock_high := Color("#3d5275") if not distant else Color("#395075")
	var snow_col := Color("#a8bad6")
	var snow_shadow := Color("#5c759e")

	for r_i in rings:
		for s_i in segs:
			var ns := (s_i + 1) % segs
			var a: Vector3 = grid[r_i][s_i]
			var b: Vector3 = grid[r_i][ns]
			var c: Vector3 = grid[r_i + 1][ns]
			var d: Vector3 = grid[r_i + 1][s_i]
			var avg := (a + b + c + d) * 0.25
			var h_norm := avg.y / height
			var local_snow := snowline + sin(atan2(avg.z, avg.x) * 3.0 + seed_off) * 0.07

			var col: Color
			if h_norm >= local_snow:
				col = snow_col if (s_i % 2 == 0 or h_norm > local_snow + 0.14) else snow_shadow
			elif h_norm < 0.23:
				col = meadow_col.lerp(rock_low, h_norm / 0.23)
			else:
				col = rock_low.lerp(rock_high, clampf((h_norm - 0.23) / maxf(0.1, local_snow - 0.23), 0.0, 1.0))

			# Slight facet shade variation for bold readable low-poly alpine facets
			var facet_mul := 0.90 + 0.18 * absf(sin(float(s_i) * 1.9 + float(r_i) * 2.7))
			col = Color(clampf(col.r * facet_mul, 0.0, 1.0), clampf(col.g * facet_mul, 0.0, 1.0), clampf(col.b * facet_mul, 0.0, 1.0))
			var out_v := Vector3(avg.x, height * 0.18, avg.z)
			if r_i == rings - 1:
				_add_tri(st, a, b, c, out_v, col)
			else:
				_add_tri(st, a, b, c, out_v, col)
				_add_tri(st, a, c, d, out_v, col)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Peak"
	mi.mesh = st.commit()
	mi.material_override = _mat_mountain
	mi.position = base_pos
	parent.add_child(mi)


# ---------------------------------------------------------------------------
# Animated Waterfalls & Foaming Plunge Pools
# ---------------------------------------------------------------------------

func _build_waterfalls(parent: Node3D) -> void:
	# Left Great Waterfall pouring directly into the west end of the ravine!
	_build_waterfall_cascade(parent, Vector3(-27.1, 17.5, -16.6), Vector3(-25.8, WATER_Y, -16.6), 4.2, PI * 0.5)
	# Right Great Waterfall pouring directly into the east end of the ravine!
	_build_waterfall_cascade(parent, Vector3(27.1, 17.5, -16.6), Vector3(25.8, WATER_Y, -16.6), 4.4, -PI * 0.5)
	# Distant northern alpine falls adding depth behind the mountain pass
	_build_waterfall_cascade(parent, Vector3(-19.5, 19.5, -43.5), Vector3(-19.5, -0.5, -41.5), 3.1, 0.0)
	_build_waterfall_cascade(parent, Vector3(20.5, 18.2, -45.0), Vector3(20.5, -0.5, -42.8), 2.8, 0.0)


func _build_waterfall_cascade(parent: Node3D, top_pos: Vector3, bot_pos: Vector3, width: float, yaw: float) -> void:
	var g := _make_group("Waterfall", parent)
	g.position = Vector3((top_pos.x + bot_pos.x) * 0.5, (top_pos.y + bot_pos.y) * 0.5, (top_pos.z + bot_pos.z) * 0.5)
	g.rotation.y = yaw

	var fall_h := top_pos.y - bot_pos.y
	var horiz := Vector2(bot_pos.x - top_pos.x, bot_pos.z - top_pos.z).length()

	# Slightly curved vertical waterfall ribbon mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 7
	var hw := width * 0.5
	for i in rows:
		var v0 := float(i) / float(rows)
		var v1 := float(i + 1) / float(rows)
		var y0 := lerpf(fall_h * 0.5, -fall_h * 0.5, v0)
		var y1 := lerpf(fall_h * 0.5, -fall_h * 0.5, v1)
		var z0 := -horiz * 0.5 + sin(v0 * PI * 0.5) * (horiz + 0.65)
		var z1 := -horiz * 0.5 + sin(v1 * PI * 0.5) * (horiz + 0.65)
		st.set_uv(Vector2(0.0, v0)); st.add_vertex(Vector3(-hw, y0, z0))
		st.set_uv(Vector2(1.0, v0)); st.add_vertex(Vector3(hw, y0, z0))
		st.set_uv(Vector2(1.0, v1)); st.add_vertex(Vector3(hw, y1, z1))
		st.set_uv(Vector2(0.0, v0)); st.add_vertex(Vector3(-hw, y0, z0))
		st.set_uv(Vector2(1.0, v1)); st.add_vertex(Vector3(hw, y1, z1))
		st.set_uv(Vector2(0.0, v1)); st.add_vertex(Vector3(-hw, y1, z1))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat_waterfall
	g.add_child(mi)

	# Foaming crest puffs at the waterfall lip
	for i in 4:
		var ox := lerpf(-hw * 0.78, hw * 0.78, float(i) / 3.0)
		_add_sphere(g, Vector3(ox, fall_h * 0.5 - 0.1, -horiz * 0.5 + 0.2), _rng.randf_range(0.55, 0.85), _mat_foam, Vector3(1.1, 0.65, 0.85), 8)

	# Billowing mist & splash ring puffs at the plunge pool
	for i in 6:
		var ox := lerpf(-hw * 0.92, hw * 0.92, float(i) / 5.0)
		var r := _rng.randf_range(0.85, 1.45)
		_add_sphere(g, Vector3(ox, -fall_h * 0.5 + 0.35, horiz * 0.5 + _rng.randf_range(0.1, 0.95)), r, _mat_foam, Vector3(1.15, 0.62, 1.1), 8)


# ---------------------------------------------------------------------------
# MultiMesh Pines, Grass Tufts, Wildflowers & Boulders
# ---------------------------------------------------------------------------

func _is_clear_playable_or_path(x: float, z: float) -> bool:
	# Keep entire playable corridor, bridge lanes, ravine, and south camera edge open for pines/boulders
	if absf(x) < 19.2 and z > -31.0 and z < 17.5:
		return true
	if z > RAVINE_NORTH_Z - 1.4 and z < RAVINE_SOUTH_Z + 1.4:
		return true
	if absf(x) < 11.5 and z <= -28.0 and z > -37.0:
		return true
	return false


func _build_foliage_and_scenery(parent: Node3D) -> void:
	var pine_xf: Array[Transform3D] = []
	var pine_cols: Array[Color] = []
	var trunk_xf: Array[Transform3D] = []
	var trunk_cols: Array[Color] = []

	var snow_pine_xf: Array[Transform3D] = []
	var snow_pine_cols: Array[Color] = []
	var snow_trunk_xf: Array[Transform3D] = []
	var snow_trunk_cols: Array[Color] = []

	var spruce_palette := [
		Color("#235a36"),
		Color("#2f6f3f"),
		Color("#1f4d3a"),
		Color("#3a7c45"),
		Color("#286441"),
	]
	var snow_spruce_palette := [
		Color("#5e8f7e"),
		Color("#74a498"),
		Color("#d6e9ea"),
		Color("#8bb7ad"),
	]
	var bark_col := Color("#5b3b24")

	# Ring of lush alpine pines flanking the fortress, north pass, and outer meadows
	for i in 230:
		var side := -1.0 if i % 2 == 0 else 1.0
		var zone := i % 4
		var px := 0.0
		var pz := 0.0
		var py := 0.0
		if zone == 0:
			# Outer south rocky terraces & flank meadows
			px = side * _rng.randf_range(20.6, 40.0)
			pz = _rng.randf_range(-12.5, 19.0)
			if absf(px) > 19.5 and absf(px) < 29.8 and pz > -13.5 and pz < 12.0:
				py = 2.0 # on outer rocky shelf
			if px > -26.5 and px < -20.5 and absf(pz + 4.5) < 3.4:
				continue
			if px > 20.5 and px < 26.5 and absf(pz + 3.2) < 3.4:
				continue
		elif zone == 1:
			# Northern forest framing the incoming mountain pass
			px = side * _rng.randf_range(12.2, 39.0)
			pz = _rng.randf_range(-42.0, -21.0)
			if absf(px) < 19.5 and pz > -31.5:
				continue
			if absf(px) > 19.5 and absf(px) < 30.8 and pz > -33.5 and pz < -20.2:
				py = 2.85
		elif zone == 2:
			# Ravine rim cliffside mini-pines outside x ±20
			px = side * _rng.randf_range(20.5, 29.5)
			pz = _rng.randf_range(-20.2, -19.2) if _rng.randf() < 0.5 else _rng.randf_range(-13.8, -12.6)
		else:
			# Outer foothill slopes framing the backdrop
			px = side * _rng.randf_range(24.0, 56.0)
			pz = _rng.randf_range(-56.0, -34.0)
			py = _rng.randf_range(0.0, 3.8)

		if _is_clear_playable_or_path(px, pz) and absf(px) < 19.5:
			continue
		if absf(px) > 28.0 and absf(px) < 38.0 and pz > -22.5 and pz < -11.5:
			continue # keep waterfall cliffs clear

		var sc := _rng.randf_range(0.75, 1.55)
		var rot := _rng.randf_range(0.0, TAU)
		var xf := Transform3D(Basis().rotated(Vector3.UP, rot).scaled(Vector3(sc, sc * _rng.randf_range(0.92, 1.25), sc)), Vector3(px, py, pz))
		pine_xf.append(xf)
		pine_cols.append(spruce_palette[_rng.randi() % spruce_palette.size()])
		trunk_xf.append(xf)
		trunk_cols.append(bark_col)

	# High-altitude snow-dusted pines perched around the waterfall plateaus & distant mountain shoulders
	var snow_clusters := [
		Vector3(-33.5, 17.6, -15.5), Vector3(-34.8, 17.6, -18.5), Vector3(-32.2, 20.6, -17.2),
		Vector3(33.5, 17.6, -15.8), Vector3(34.9, 17.6, -18.8), Vector3(32.5, 20.6, -17.4),
	]
	for sp in snow_clusters:
		var sc := _rng.randf_range(1.15, 1.65)
		var xf := Transform3D(Basis().rotated(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * 1.12, sc)), sp)
		snow_pine_xf.append(xf)
		snow_pine_cols.append(snow_spruce_palette[_rng.randi() % snow_spruce_palette.size()])
		snow_trunk_xf.append(xf)
		snow_trunk_cols.append(bark_col)

	_add_multimesh(parent, "AlpinePinesFoliage", _mesh_pine_foliage, _mat_pine_mm, pine_xf, pine_cols)
	_add_multimesh(parent, "AlpinePinesTrunks", _mesh_pine_trunk, _mat_trunk_mm, trunk_xf, trunk_cols)
	_add_multimesh(parent, "SnowPinesFoliage", _mesh_pine_foliage, _mat_pine_snow_mm, snow_pine_xf, snow_pine_cols)
	_add_multimesh(parent, "SnowPinesTrunks", _mesh_pine_trunk, _mat_trunk_mm, snow_trunk_xf, snow_trunk_cols)

	# Grass tufts (dense along outer edges, ravine rims, wall bases; sparse & tiny inside meadow margins)
	var tuft_xf: Array[Transform3D] = []
	var tuft_cols: Array[Color] = []
	var tuft_palette := [Color("#436e50"), Color("#345943"), Color("#4e7b57"), Color("#2c4e3b")]
	for i in 460:
		var gx := _rng.randf_range(-28.0, 28.0)
		var gz := _rng.randf_range(-34.0, 18.5)
		if gz > RAVINE_NORTH_Z - 0.3 and gz < RAVINE_SOUTH_Z + 0.3:
			continue
		# Avoid placing tufts right on the straight incoming roads or central plaza
		if absf(gx + 7.0) < 2.6 and gz < -5.5:
			continue
		if absf(gx - 7.0) < 2.6 and gz < -5.5:
			continue
		if absf(gx) < 2.8 and gz > 2.0 and gz < 15.8:
			continue
		if Vector2(gx, gz - 11.0).length() < 5.0:
			continue
		# Avoid converging curves
		if gz > -6.5 and gz < 3.5:
			var t := clampf((gz + 6.0) / 9.0, 0.0, 1.0)
			if Vector2(gx, gz).distance_to(_sample_converging_path(-1.0, t)) < 2.6:
				continue
			if Vector2(gx, gz).distance_to(_sample_converging_path(1.0, t)) < 2.6:
				continue
		# Skip reserved z=-6 wall and z=3 gate strips inside playable width
		if absf(gx) < 15.5 and (absf(gz + 6.0) < 1.3 or absf(gz - 3.0) < 1.3):
			continue
		var gy := 0.0
		if absf(gx) > 19.2 and absf(gx) < 29.8:
			if gz > -13.8 and gz < 12.0:
				gy = 2.0
			elif gz > -33.5 and gz < -20.2:
				gy = 2.85
		var inside_playable := absf(gx) < 15.0 and gz > -29.0 and gz < 14.0
		var sc := _rng.randf_range(0.62, 0.92) if inside_playable else _rng.randf_range(0.95, 1.55)
		tuft_xf.append(Transform3D(Basis().rotated(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc, sc)), Vector3(gx, gy, gz)))
		tuft_cols.append(tuft_palette[_rng.randi() % tuft_palette.size()])
	_add_multimesh(parent, "GrassTufts", _mesh_grass_tuft, _mat_grass_tuft_mm, tuft_xf, tuft_cols)

	# Alpine wildflowers (red poppies, gold buttercups, white daisies, teal forget-me-nots)
	var fl_xf: Array[Transform3D] = []
	var fl_cols: Array[Color] = []
	var flower_palette := [
		Color("#e03c3c"), # red poppy
		Color("#f5cb42"), # gold buttercup
		Color("#f6f8fa"), # white daisy
		Color("#34c0be"), # teal alpine bloom
	]
	for i in 220:
		var fx := _rng.randf_range(-21.5, 21.5)
		var fz := _rng.randf_range(-32.0, 16.0)
		if fz > RAVINE_NORTH_Z - 0.5 and fz < RAVINE_SOUTH_Z + 0.5:
			continue
		if absf(fx + 7.0) < 2.8 and fz < -5.5:
			continue
		if absf(fx - 7.0) < 2.8 and fz < -5.5:
			continue
		if Vector2(fx, fz - 11.0).length() < 5.2:
			continue
		if absf(fx) < 14.8 and (absf(fz + 6.0) < 1.6 or absf(fz - 3.0) < 1.6):
			continue
		if fz > -6.5 and fz < 3.5:
			var t := clampf((fz + 6.0) / 9.0, 0.0, 1.0)
			if Vector2(fx, fz).distance_to(_sample_converging_path(-1.0, t)) < 2.9:
				continue
			if Vector2(fx, fz).distance_to(_sample_converging_path(1.0, t)) < 2.9:
				continue
		# Cluster flowers mostly near outer borders and tower bases
		if absf(fx) < 11.8 and fz > -26.0 and fz < 10.0 and _rng.randf() < 0.65:
			continue
		var fy := 0.0
		if absf(fx) > 19.2 and fz > -13.8 and fz < 12.0:
			fy = 2.0
		var fsc := _rng.randf_range(0.95, 1.48)
		fl_xf.append(Transform3D(Basis().rotated(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(fsc, fsc, fsc)), Vector3(fx, fy, fz)))
		fl_cols.append(flower_palette[_rng.randi() % flower_palette.size()])
	_add_multimesh(parent, "AlpineWildflowers", _mesh_flower, _mat_flower_mm, fl_xf, fl_cols)

	# Sculpted low-poly boulders along ravine walls, waterfall bases, and outer rocky flanks
	var b_xf: Array[Transform3D] = []
	var b_cols: Array[Color] = []
	var rock_palette := [Color("#7c848c"), Color("#68727c"), Color("#999488"), Color("#5d6670")]
	for i in 120:
		var bx := 0.0
		var by := 0.0
		var bz := 0.0
		if i < 40:
			# Ravine floor & cliff-foot rocks
			bx = _rng.randf_range(-28.0, 28.0)
			bz = _rng.randf_range(RAVINE_NORTH_Z + 0.5, RAVINE_SOUTH_Z - 0.5)
			by = WATER_Y - 0.2
		else:
			var side := -1.0 if i % 2 == 0 else 1.0
			bx = side * _rng.randf_range(19.2, 42.0)
			bz = _rng.randf_range(-38.0, 18.5)
			if absf(bx) > 19.5 and absf(bx) < 29.8 and bz > -13.5 and bz < 12.0:
				by = 2.0
		var sx := _rng.randf_range(0.55, 1.65)
		var sy := _rng.randf_range(0.45, 1.25)
		var sz := _rng.randf_range(0.55, 1.55)
		b_xf.append(Transform3D(Basis().rotated(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(sx, sy, sz)), Vector3(bx, by, bz)))
		b_cols.append(rock_palette[_rng.randi() % rock_palette.size()])
	_add_multimesh(parent, "AlpineBoulders", _mesh_boulder, _mat_boulder_mm, b_xf, b_cols)
