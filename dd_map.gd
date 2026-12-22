extends Node3D

# High-fidelity blue-hour torchlit Carpathian Keep (Dungeon Defenders 3-lane map).
# Reuses Stronghold Europa's PBR slate cobblestone shader, chamfered coursed ashlar
# masonry shader, voussoir gate arches, flickering wrought-iron braziers, SVG royal
# banners, Fort Keep & Seal geometry, alpine pine forests, and mountain ridges.

const Fort = preload("res://fort.gd")

const RELIQUARY_POS := Vector3(0.0, 0.0, 15.0)
const HERO_SPAWN := Vector3(0.0, 0.0, 8.5)
const MAP_MIN_X := -26.5
const MAP_MAX_X := 26.5
const MAP_MIN_Z := -26.5
const MAP_MAX_Z := 21.5
const RNG_SEED := 20261222

const GATES := {
	"north": {
		"name": "North Bridge",
		"pos": Vector3(0.0, 0.0, -24.5),
		"dir": Vector3(0.0, 0.0, 1.0),
		"color": Color("ff5c42"),
		"waypoints": [
			Vector3(0.0, 0.0, -23.5),
			Vector3(0.0, 0.0, -10.5),
			Vector3(0.0, 0.0, -1.5),
			Vector3(0.0, 0.0, 8.0),
			Vector3(0.0, 0.0, 13.8),
		],
	},
	"west": {
		"name": "West Pass",
		"pos": Vector3(-24.5, 0.0, -5.0),
		"dir": Vector3(1.0, 0.0, 0.0),
		"color": Color("ff8c38"),
		"waypoints": [
			Vector3(-23.5, 0.0, -5.0),
			Vector3(-14.5, 0.0, -5.0),
			Vector3(-8.5, 0.0, 1.5),
			Vector3(-4.5, 0.0, 9.5),
			Vector3(-1.0, 0.0, 14.0),
		],
	},
	"east": {
		"name": "East Breach",
		"pos": Vector3(24.5, 0.0, -5.0),
		"dir": Vector3(-1.0, 0.0, 0.0),
		"color": Color("ff6e54"),
		"waypoints": [
			Vector3(23.5, 0.0, -5.0),
			Vector3(14.5, 0.0, -5.0),
			Vector3(8.5, 0.0, 1.5),
			Vector3(4.5, 0.0, 9.5),
			Vector3(1.0, 0.0, 14.0),
		],
	},
}

const CHEST_PADS := [
	Vector3(-6.2, 0.0, 12.2),
	Vector3(6.2, 0.0, 12.2),
	Vector3(0.0, 0.0, -2.5),
]

var obstacles: Array[Dictionary] = []
var ribbon_nodes: Dictionary = {}

var _rng := RandomNumberGenerator.new()
var _time: float = 0.0
var _crystal_node: Node3D
var _crystal_rings: Array[Node3D] = []
var _portal_nodes: Dictionary = {}
var _flames: Array[Dictionary] = []
var _banners: Array[Node3D] = []

var _mat_cobble: ShaderMaterial
var _mat_mortar: ShaderMaterial
var _mat_stone: ShaderMaterial
var _mat_stone_cap: ShaderMaterial
var _mat_medallion: ShaderMaterial
var _mat_iron: StandardMaterial3D
var _mat_wood: StandardMaterial3D
var _mat_gold: StandardMaterial3D
var _mat_coal: StandardMaterial3D
var _mat_banner: StandardMaterial3D
var _mat_slate_roof: StandardMaterial3D
var _mat_pine: StandardMaterial3D
var _mat_trunk: StandardMaterial3D
var _mat_mountain: StandardMaterial3D
var _mat_ground_outer: StandardMaterial3D
var _mat_water: ShaderMaterial
var _mat_crystal: StandardMaterial3D
var _mat_tent_blue: StandardMaterial3D
var _mat_tent_cream: StandardMaterial3D

var _st_walls: SurfaceTool
var _st_caps: SurfaceTool


func build() -> void:
	_rng.seed = RNG_SEED
	obstacles.clear()
	_init_materials()
	_st_walls = SurfaceTool.new()
	_st_walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st_caps = SurfaceTool.new()
	_st_caps.begin(Mesh.PRIMITIVE_TRIANGLES)

	_build_environment()
	_build_ground_and_cobbles()
	_build_walls_and_gatehouses()
	_flush_stone_batches()
	_build_keep_and_reliquary()
	_build_spawn_gates()
	_build_ribbons()
	_build_banners()
	_build_braziers()
	_build_camp_props()
	_build_surroundings()


func _init_materials() -> void:
	# Weathered blue-hour slate cobble shader with granite FBM grain, micro-normals & perimeter moss
	var cobble_shader := Shader.new()
	cobble_shader.code = """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

varying vec3 v_world_pos;
varying vec3 v_local_pos;
varying vec3 v_inst_col;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
	           mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm2(vec2 p) {
	float v = noise2(p) * 0.56;
	v += noise2(p * 2.13 + vec2(5.7, 1.9)) * 0.29;
	v += noise2(p * 4.71 + vec2(2.3, 8.1)) * 0.15;
	return v;
}
vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}
void vertex() {
	v_inst_col = srgb_to_linear(COLOR.rgb);
	v_local_pos = VERTEX;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 wp = v_world_pos.xz;
	float macro = fbm2(wp * 0.20 + vec2(3.7, 1.4));
	float patch_v = noise2(wp * 0.62 + vec2(9.1, 4.3));
	float g_fine = fbm2(wp * 4.6);
	float g_micro = noise2(wp * 15.0 + vec2(1.3, 6.8));
	float grain = (g_fine * 0.62 + g_micro * 0.38) - 0.5;
	float warm = smoothstep(0.36, 0.72, noise2(wp * 0.15 + vec2(11.4, 2.6)));
	vec3 col = v_inst_col * mix(vec3(0.95, 0.99, 1.04), vec3(1.05, 1.01, 0.95), warm);
	col *= (0.94 + grain * 0.17) * mix(0.88, 1.12, macro) * mix(0.96, 1.05, patch_v);

	float skirt_ao = smoothstep(-0.065, -0.002, v_local_pos.y);
	float lip = max(abs(v_local_pos.x), abs(v_local_pos.z));
	float bevel_zone = smoothstep(0.435, 0.496, lip);
	float edge_wear = smoothstep(0.415, 0.448, lip) * (1.0 - smoothstep(0.448, 0.484, lip));
	col *= mix(0.84, 1.0, skirt_ao) * mix(1.0, 0.90, bevel_zone);
	col *= 1.0 + edge_wear * (0.07 + 0.05 * g_micro);

	float edge_d = max(1.0 - smoothstep(0.0, 2.8, abs(abs(wp.x) - 15.2)), 1.0 - smoothstep(0.0, 2.8, abs(wp.y + 9.6)));
	float moss_n = fbm2(wp * 0.72 + vec2(4.1, 7.9));
	float moss_d = noise2(wp * 5.2 + vec2(2.0, 3.3));
	float moss = smoothstep(0.46, 0.70, moss_n * 0.72 + moss_d * 0.28) * edge_d * smoothstep(0.36, 0.48, lip);
	col = mix(col, mix(vec3(0.088, 0.148, 0.048), vec3(0.146, 0.220, 0.068), moss_d), moss * 0.78);

	float h0 = g_fine;
	float hx = fbm2((wp + vec2(0.06, 0.0)) * 4.6);
	float hz = fbm2((wp + vec2(0.0, 0.06)) * 4.6);
	vec3 world_n = normalize(vec3((h0 - hx) * 1.45, 1.0, (h0 - hz) * 1.45));
	vec3 view_bump = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, view_bump, 0.28 * (1.0 - bevel_zone)));

	ALBEDO = col;
	ROUGHNESS = clamp(0.79 - grain * 0.15 - edge_wear * 0.11 + moss * 0.14, 0.45, 0.93);
	SPECULAR = 0.30;
	METALLIC = 0.02;
}
"""
	_mat_cobble = ShaderMaterial.new()
	_mat_cobble.shader = cobble_shader

	var mortar_shader := Shader.new()
	mortar_shader.code = """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
varying vec3 v_world_pos;
float hash21(vec2 p) { p = fract(p * vec2(127.1, 311.7)); p += dot(p, p + 34.23); return fract(p.x * p.y); }
float noise2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() { v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 wp = v_world_pos.xz;
	float grit = noise2(wp * 8.5) * 0.55 + noise2(wp * 2.1) * 0.45;
	ALBEDO = mix(vec3(0.105, 0.116, 0.136), vec3(0.150, 0.164, 0.186), grit);
	ROUGHNESS = 0.95;
	SPECULAR = 0.10;
}
"""
	_mat_mortar = ShaderMaterial.new()
	_mat_mortar.shader = mortar_shader

	# Triplanar weathered ashlar stone shader with bedding strata, chamfer highlight, moss & micro-bump
	var stone_shader := Shader.new()
	stone_shader.code = """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform float base_roughness = 0.80;
uniform float bevel_polish = 0.16;
uniform float spec_level = 0.28;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying vec3 v_col;
varying vec2 v_face_uv;
varying vec2 v_flags;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}
float noise3(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i); float n100 = hash31(i + vec3(1,0,0));
	float n010 = hash31(i + vec3(0,1,0)); float n110 = hash31(i + vec3(1,1,0));
	float n001 = hash31(i + vec3(0,0,1)); float n101 = hash31(i + vec3(1,0,1));
	float n011 = hash31(i + vec3(0,1,1)); float n111 = hash31(i + vec3(1,1,1));
	return mix(mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
	           mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y), f.z);
}
float fbm3(vec3 p) {
	return noise3(p) * 0.56 + noise3(p * 2.15 + vec3(3.1, 1.7, 4.9)) * 0.29 + noise3(p * 4.55 + vec3(7.3, 2.5, 1.1)) * 0.15;
}
vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}
void vertex() {
	v_col = srgb_to_linear(COLOR.rgb);
	v_face_uv = UV;
	v_flags = UV2;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 wp = v_world_pos;
	vec3 wn = abs(v_world_nrm);
	float is_bevel = v_flags.x;
	float is_top = v_flags.y;

	float macro = fbm3(wp * 0.42 + vec3(2.3, 0.7, 5.1));
	float strata = noise3(vec3(wp.x * 0.65 + wp.z * 0.65, wp.y * 2.6, 1.9));
	float grain = fbm3(wp * 3.4);
	float micro = noise3(wp * 11.2);

	vec3 col = v_col;
	float warm_drift = smoothstep(0.35, 0.72, noise3(wp * 0.28 + vec3(8.0, 2.0, 3.0)));
	col *= mix(vec3(0.95, 0.98, 1.03), vec3(1.06, 1.01, 0.95), warm_drift);
	col *= mix(0.84, 1.14, macro) * mix(0.92, 1.06, strata);
	col *= 0.91 + (grain * 0.65 + micro * 0.35) * 0.20;

	float edge_d = min(min(v_face_uv.x, 1.0 - v_face_uv.x), min(v_face_uv.y, 1.0 - v_face_uv.y));
	col *= mix(0.85, 1.0, mix(smoothstep(0.0, 0.13, edge_d), 1.0, is_bevel));
	col *= 1.0 + is_bevel * (0.11 + 0.09 * smoothstep(0.35, 0.78, grain * 0.6 + micro * 0.4));
	col *= mix(0.72, 1.0, smoothstep(-0.02, 1.25, wp.y));

	float top_dust = clamp(max(is_top, smoothstep(0.68, 0.98, v_world_nrm.y)), 0.0, 1.0);
	col *= 1.0 + top_dust * 0.06 * smoothstep(0.25, 0.85, macro);

	float base_damp = (1.0 - smoothstep(0.0, 1.15, wp.y)) * (1.0 - wn.y * 0.20);
	float ledge_damp = top_dust * smoothstep(0.4, 3.8, wp.y) * 0.48;
	float moss_patch = fbm3(wp * 0.66 + vec3(4.5, 1.2, 8.7));
	float moss_fine = noise3(wp * 5.0 + vec3(1.1, 3.4, 2.7));
	float moss = clamp(smoothstep(0.45, 0.69, moss_patch * 0.72 + moss_fine * 0.28) * (base_damp + ledge_damp), 0.0, 1.0);
	col = mix(col, mix(vec3(0.090, 0.148, 0.046), vec3(0.150, 0.222, 0.068), moss_fine), moss * 0.80);

	float h0 = grain;
	vec3 grad = vec3(
		h0 - fbm3((wp + vec3(0.07, 0, 0)) * 3.4),
		h0 - fbm3((wp + vec3(0, 0.07, 0)) * 3.4),
		h0 - fbm3((wp + vec3(0, 0, 0.07)) * 3.4)
	);
	vec3 bumped_v = normalize((VIEW_MATRIX * vec4(normalize(v_world_nrm + grad * 0.55), 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, bumped_v, 0.42 * (1.0 - is_bevel * 0.6)));

	ALBEDO = col;
	ROUGHNESS = clamp(base_roughness - (grain - 0.5) * 0.18 - is_bevel * bevel_polish + moss * 0.14, 0.44, 0.94);
	SPECULAR = spec_level;
	METALLIC = 0.02;
}
"""
	_mat_stone = ShaderMaterial.new()
	_mat_stone.shader = stone_shader
	_mat_stone.set_shader_parameter("base_roughness", 0.81)
	_mat_stone.set_shader_parameter("bevel_polish", 0.15)
	_mat_stone.set_shader_parameter("spec_level", 0.27)

	_mat_stone_cap = ShaderMaterial.new()
	_mat_stone_cap.shader = stone_shader
	_mat_stone_cap.set_shader_parameter("base_roughness", 0.72)
	_mat_stone_cap.set_shader_parameter("bevel_polish", 0.18)
	_mat_stone_cap.set_shader_parameter("spec_level", 0.34)

	# Carved courtyard rosette shader
	var med_shader := Shader.new()
	med_shader.code = """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
varying vec3 v_world_pos;
float hash21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1,0)), f.x), mix(hash21(i + vec2(0,1)), hash21(i + vec2(1,1)), f.x), f.y);
}
void vertex() { v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = v_world_pos.xz - vec2(0.0, 2.0);
	float r = length(p);
	float ang = atan(p.y, p.x);
	float grain = noise2(p * 5.0) * 0.62 + noise2(p * 15.0) * 0.38;
	float groove = max(1.0 - smoothstep(0.0, 0.06, abs(r - 1.1)), 1.0 - smoothstep(0.0, 0.05, abs(r - 0.55)));
	float spokes = (1.0 - smoothstep(0.0, 0.06, abs(sin(ang * 4.0)))) * smoothstep(0.55, 0.62, r) * (1.0 - smoothstep(1.04, 1.1, r));
	vec3 col = vec3(0.21, 0.23, 0.26) * (0.90 + grain * 0.18) * mix(1.0, 0.74, max(groove, spokes * 0.6));
	ALBEDO = col;
	ROUGHNESS = 0.74;
	SPECULAR = 0.30;
}
"""
	_mat_medallion = ShaderMaterial.new()
	_mat_medallion.shader = med_shader

	# Flowing alpine gorge water shader beneath the North Grand Bridge
	var water_shader := Shader.new()
	water_shader.code = """
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
varying vec3 v_wp;
void vertex() { v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float w1 = sin(v_wp.x * 1.4 + TIME * 2.4 + v_wp.z * 0.6);
	float w2 = cos(v_wp.x * 2.7 - TIME * 1.9 + v_wp.z * 1.3);
	float foam = smoothstep(0.55, 0.95, (w1 + w2) * 0.5);
	ALBEDO = mix(vec3(0.04, 0.11, 0.21), vec3(0.18, 0.36, 0.48), foam);
	ROUGHNESS = 0.18;
	SPECULAR = 0.65;
}
"""
	_mat_water = ShaderMaterial.new()
	_mat_water.shader = water_shader

	_mat_iron = StandardMaterial3D.new()
	_mat_iron.albedo_color = Color("242a34")
	_mat_iron.metallic = 0.80
	_mat_iron.roughness = 0.42

	_mat_wood = StandardMaterial3D.new()
	_mat_wood.albedo_color = Color("5c412d")
	_mat_wood.roughness = 0.86

	_mat_gold = StandardMaterial3D.new()
	_mat_gold.albedo_color = Color("e0b248")
	_mat_gold.metallic = 0.84
	_mat_gold.roughness = 0.30

	_mat_coal = StandardMaterial3D.new()
	_mat_coal.albedo_color = Color("2a130b")
	_mat_coal.emission_enabled = true
	_mat_coal.emission = Color("ff5c14")
	_mat_coal.emission_energy_multiplier = 2.6

	_mat_slate_roof = StandardMaterial3D.new()
	_mat_slate_roof.albedo_color = Color("21456e")
	_mat_slate_roof.roughness = 0.54
	_mat_slate_roof.metallic = 0.14

	_mat_crystal = StandardMaterial3D.new()
	_mat_crystal.albedo_color = Color("46c6ff")
	_mat_crystal.roughness = 0.12
	_mat_crystal.metallic = 0.24
	_mat_crystal.emission_enabled = true
	_mat_crystal.emission = Color("28a4ff")
	_mat_crystal.emission_energy_multiplier = 2.5

	_mat_banner = _create_banner_material()

	_mat_pine = StandardMaterial3D.new()
	_mat_pine.vertex_color_use_as_albedo = true
	_mat_pine.albedo_color = Color.WHITE
	_mat_pine.roughness = 0.88

	_mat_trunk = StandardMaterial3D.new()
	_mat_trunk.albedo_color = Color("362820")
	_mat_trunk.roughness = 0.92

	_mat_mountain = StandardMaterial3D.new()
	_mat_mountain.vertex_color_use_as_albedo = true
	_mat_mountain.albedo_color = Color.WHITE
	_mat_mountain.roughness = 0.92

	_mat_ground_outer = StandardMaterial3D.new()
	_mat_ground_outer.albedo_color = Color("18202c")
	_mat_ground_outer.roughness = 0.95

	_mat_tent_blue = StandardMaterial3D.new()
	_mat_tent_blue.albedo_color = Color("1f4280")
	_mat_tent_blue.roughness = 0.86

	_mat_tent_cream = StandardMaterial3D.new()
	_mat_tent_cream.albedo_color = Color("969189")
	_mat_tent_cream.roughness = 0.90


func _build_environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("0c1629")
	sky_mat.sky_horizon_color = Color("24344f")
	sky_mat.ground_bottom_color = Color("0e1420")
	sky_mat.ground_horizon_color = Color("1a263a")
	sky_mat.sky_curve = 0.16
	sky_mat.ground_curve = 0.12
	sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("5a6f92")
	env.ambient_light_energy = 0.72
	env.ambient_light_sky_contribution = 0.25

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.02

	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_strength = 0.88
	env.glow_bloom = 0.10
	env.glow_hdr_threshold = 0.95

	env.fog_enabled = true
	env.fog_light_color = Color("1a2438")
	env.fog_light_energy = 0.72
	env.fog_density = 0.0068
	env.fog_sky_affect = 0.28

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Cool blue-hour directional moonlight casting crisp castle shadows
	var moon := DirectionalLight3D.new()
	moon.light_color = Color("c2d6f5")
	moon.light_energy = 0.98
	moon.rotation_degrees = Vector3(-44.0, -34.0, 0.0)
	moon.shadow_enabled = true
	moon.shadow_bias = 0.035
	moon.shadow_normal_bias = 1.35
	moon.shadow_blur = 1.35
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.directional_shadow_max_distance = 68.0
	add_child(moon)


func _build_ground_and_cobbles() -> void:
	# Deep alpine gorge river beneath North Bridge
	var river := MeshInstance3D.new()
	var rm := PlaneMesh.new(); rm.size = Vector2(150.0, 22.0)
	river.mesh = rm; river.material_override = _mat_water
	river.position = Vector3(0.0, -5.8, -18.0)
	add_child(river)

	# Outer dark rocky ground apron
	var outer := MeshInstance3D.new()
	var om := PlaneMesh.new(); om.size = Vector2(210.0, 190.0)
	outer.mesh = om; outer.material_override = _mat_ground_outer
	outer.position = Vector3(0.0, -6.2, 0.0)
	add_child(outer)

	# Structural stone foundations under the courtyard and 3 approach causeways
	_add_block(Vector3(0.0, -3.1, 5.5), Vector3(33.4, 6.0, 32.0), 0.0, false)
	_add_block(Vector3(0.0, -3.1, -18.0), Vector3(9.4, 6.0, 17.0), 0.0, false)
	_add_block(Vector3(-20.5, -3.1, -5.0), Vector3(11.8, 6.0, 8.6), 0.0, false)
	_add_block(Vector3(20.5, -3.1, -5.0), Vector3(11.8, 6.0, 8.6), 0.0, false)

	# Recessed mortar bed strictly below cobble tops (y = 0.0)
	for slab in [
		[Vector3(0.0, -0.09, 5.5), Vector3(32.2, 0.14, 31.2)],
		[Vector3(0.0, -0.09, -18.0), Vector3(9.0, 0.14, 17.0)],
		[Vector3(-20.5, -0.09, -5.0), Vector3(11.4, 0.14, 8.2)],
		[Vector3(20.5, -0.09, -5.0), Vector3(11.4, 0.14, 8.2)],
	]:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = slab[1]
		m.mesh = bm; m.material_override = _mat_mortar; m.position = slab[0]
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)

	# Central carved slate rosette medallion flush with courtyard cobbles
	var hub := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 1.65; dm.bottom_radius = 1.78; dm.height = 0.08; dm.radial_segments = 24
	hub.mesh = dm; hub.material_override = _mat_medallion; hub.position = Vector3(0.0, -0.036, 2.0)
	hub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hub)

	# High-fidelity beveled cobblestone MultiMesh across the entire fortress & all 3 approaches
	var palette := [
		Color("767d8b"), Color("7f8694"), Color("6e7583"), Color("858c9a"),
		Color("737a87"), Color("7b828f"), Color("6a717f"),
	]
	var road_palette := [
		Color("89857d"), Color("918c83"), Color("807c75"), Color("969187"),
	]
	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []

	# Concentric cobble rings radiating from central courtyard hub (0, 2.0)
	var inner_edge := 1.72
	var ring_idx := 0
	while inner_edge <= 24.5:
		var is_accent := (ring_idx % 5 == 2)
		var dr := 0.72 if is_accent else 0.66
		var r := inner_edge + dr * 0.5
		var circum := TAU * r
		var count := maxi(14, int(round(circum / 0.74)))
		var step_a := TAU / float(count)
		var off_a := (ring_idx % 2) * step_a * 0.5
		for i in count:
			var a := off_a + float(i) * step_a
			var cx := cos(a) * r
			var cz := 2.0 + sin(a) * r
			if absf(cx) > 15.6 or cz < -9.9 or cz > 20.4:
				continue
			var w := (circum / float(count) - 0.022) * _rng.randf_range(0.95, 0.995)
			var d := (dr - 0.024) * _rng.randf_range(0.95, 0.995)
			var yaw := -a + PI * 0.5 + _rng.randf_range(-0.016, 0.016)
			xforms.append(Transform3D(Basis().rotated(Vector3.UP, yaw).scaled_local(Vector3(w, 1.0, d)), Vector3(cx, -_rng.randf_range(0.0, 0.004), cz)))
			var is_road := absf(cx) < 2.5 or (absf(cz + 5.0) < 2.2 and absf(cx) > 5.0)
			var base_col: Color = road_palette[_rng.randi() % road_palette.size()] if is_road else palette[_rng.randi() % palette.size()]
			var tint := _rng.randf_range(0.93, 1.07)
			colors.append(Color(clampf(base_col.r * tint, 0.28, 0.88), clampf(base_col.g * tint, 0.30, 0.88), clampf(base_col.b * tint, 0.32, 0.92)))
		inner_edge += dr
		ring_idx += 1

	# Running-bond beveled road cobbles on North Grand Bridge, West Pass, and East Breach
	_append_road_cobbles(xforms, colors, -4.1, 4.1, -25.8, -9.8, road_palette)
	_append_road_cobbles(xforms, colors, -25.8, -15.4, -8.6, -1.4, road_palette)
	_append_road_cobbles(xforms, colors, 15.4, 25.8, -8.6, -1.4, road_palette)

	var cobble_mesh := _make_beveled_cobble_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cobble_mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat_cobble
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _append_road_cobbles(xforms: Array[Transform3D], colors: Array[Color], x0: float, x1: float, z0: float, z1: float, pal: Array) -> void:
	var step_x := 0.82
	var step_z := 0.72
	var row := 0
	var z := z0 + step_z * 0.5
	while z < z1:
		var stagger := (step_x * 0.5) if (row % 2 == 1) else 0.0
		var x := x0 + step_x * 0.5 - stagger
		while x < x1:
			if x >= x0 + 0.15 and x <= x1 - 0.15:
				var w := (step_x - 0.03) * _rng.randf_range(0.94, 0.99)
				var d := (step_z - 0.03) * _rng.randf_range(0.94, 0.99)
				var b := Basis().rotated(Vector3.UP, _rng.randf_range(-0.02, 0.02)).scaled_local(Vector3(w, 1.0, d))
				xforms.append(Transform3D(b, Vector3(x, -_rng.randf_range(0.0, 0.004), z)))
				var c: Color = pal[_rng.randi() % pal.size()]
				var t := _rng.randf_range(0.93, 1.07)
				colors.append(Color(clampf(c.r * t, 0.28, 0.88), clampf(c.g * t, 0.30, 0.88), clampf(c.b * t, 0.32, 0.90)))
			x += step_x
		z += step_z
		row += 1


func _build_walls_and_gatehouses() -> void:
	# North curtain wall leaving 7.2 m central gatehouse choke
	obstacles.append({"cx": -10.0, "cz": -9.6, "hx": 6.2, "hz": 1.05})
	obstacles.append({"cx": 10.0, "cz": -9.6, "hx": 6.2, "hz": 1.05})
	_build_wall_run(Vector3(-15.8, 0.0, -9.6), Vector3(-4.2, 0.0, -9.6), 3.4, 2.0, true)
	_build_wall_run(Vector3(4.2, 0.0, -9.6), Vector3(15.8, 0.0, -9.6), 3.4, 2.0, true)

	# West curtain wall leaving 5.6 m choke at Z in [-7.8, -2.2]
	obstacles.append({"cx": -15.5, "cz": 9.6, "hx": 1.05, "hz": 11.4})
	obstacles.append({"cx": -15.5, "cz": -9.2, "hx": 1.05, "hz": 1.4})
	_build_wall_run(Vector3(-15.5, 0.0, -1.6), Vector3(-15.5, 0.0, 20.5), 3.3, 2.0, true)

	# East curtain wall leaving 6.4 m choke at Z in [-8.2, -1.8]
	obstacles.append({"cx": 15.5, "cz": 9.6, "hx": 1.05, "hz": 11.4})
	obstacles.append({"cx": 15.5, "cz": -9.2, "hx": 1.05, "hz": 1.4})
	_build_wall_run(Vector3(15.5, 0.0, -1.6), Vector3(15.5, 0.0, 20.5), 3.3, 2.0, true)

	# South Keep rampart behind Reliquary
	obstacles.append({"cx": 0.0, "cz": 20.6, "hx": 16.5, "hz": 1.1})
	_build_wall_run(Vector3(-15.5, 0.0, 20.6), Vector3(15.5, 0.0, 20.6), 3.6, 2.0, true)

	# North Grand Bridge low crenellated stone parapets
	_build_wall_run(Vector3(-4.45, 0.0, -25.2), Vector3(-4.45, 0.0, -10.5), 1.05, 0.65, false)
	_build_wall_run(Vector3(4.45, 0.0, -25.2), Vector3(4.45, 0.0, -10.5), 1.05, 0.65, false)
	for z in [-22.0, -16.5]:
		_build_pier(Vector3(-4.45, 0.0, z), Vector3(1.15, 1.55, 1.15), false)
		_build_pier(Vector3(4.45, 0.0, z), Vector3(1.15, 1.55, 1.15), false)

	# West & East mountain pass parapets
	for sx in [-1.0, 1.0]:
		_build_wall_run(Vector3(sx * 16.0, 0.0, -8.8), Vector3(sx * 25.4, 0.0, -8.8), 1.25, 0.72, false)
		_build_wall_run(Vector3(sx * 16.0, 0.0, -1.2), Vector3(sx * 25.4, 0.0, -1.2), 1.25, 0.72, false)

	# Two carved stone tactical courtyard bastions framing clear killboxes
	obstacles.append({"cx": -6.8, "cz": -1.8, "hx": 1.4, "hz": 1.4})
	obstacles.append({"cx": 6.8, "cz": -1.8, "hx": 1.4, "hz": 1.4})
	_build_pier(Vector3(-6.8, 0.0, -1.8), Vector3(2.55, 2.25, 2.55), true)
	_build_pier(Vector3(6.8, 0.0, -1.8), Vector3(2.55, 2.25, 2.55), true)

	# Four grand corner bastion towers with coursed ashlar shafts & royal slate spire roofs
	for c in [Vector3(-15.8, 0.0, -9.8), Vector3(15.8, 0.0, -9.8), Vector3(-15.8, 0.0, 20.6), Vector3(15.8, 0.0, 20.6)]:
		_build_bastion_tower(c, Vector3(4.2, 6.2, 4.2))
		var roof := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.04; rm.bottom_radius = 3.15; rm.height = 4.2; rm.radial_segments = 8
		roof.mesh = rm; roof.material_override = _mat_slate_roof
		roof.position = c + Vector3(0.0, 8.65, 0.0)
		add_child(roof)
		var finial := MeshInstance3D.new()
		var fm := CylinderMesh.new(); fm.top_radius = 0.04; fm.bottom_radius = 0.14; fm.height = 1.1; fm.radial_segments = 8
		finial.mesh = fm; finial.material_override = _mat_gold
		finial.position = c + Vector3(0.0, 11.1, 0.0)
		add_child(finial)

	# True voussoir-arched stone gatehouses at all 3 choke entries
	_build_gate_arch(Vector3(0.0, 0.0, -9.6), 7.2, 3.8, 2.2, 0.0)
	_build_gate_arch(Vector3(-15.5, 0.0, -5.0), 5.6, 3.5, 2.1, PI * 0.5)
	_build_gate_arch(Vector3(15.5, 0.0, -5.0), 6.2, 3.5, 2.1, PI * 0.5)


func _build_keep_and_reliquary() -> void:
	# Towering sculpted Fort Keep crowning the southern wall behind the Reliquary!
	var keep := Fort.new()
	add_child(keep)
	keep.build("keep")
	keep.position = Vector3(0.0, 2.0, 23.6)
	keep.scale = Vector3.ONE * 1.95
	preload("res://batch.gd").merge(keep)

	# Ornate Keep Reliquary Shrine on the southern sanctum dais
	_crystal_node = Node3D.new()
	_crystal_node.position = RELIQUARY_POS
	add_child(_crystal_node)

	# Reuse Fort's sculpted gilded rune seal as the Reliquary sanctum floor circle
	var seal := Fort.new()
	_crystal_node.add_child(seal)
	seal.build("seal")
	seal.scale = Vector3(1.85, 1.0, 1.85)
	seal.position.y = 0.02

	# Stepped octagonal carved stone & gold shrine pedestal
	var ped1 := MeshInstance3D.new()
	var p1m := CylinderMesh.new(); p1m.top_radius = 1.65; p1m.bottom_radius = 2.05; p1m.height = 0.45; p1m.radial_segments = 8
	ped1.mesh = p1m; ped1.material_override = _mat_stone_cap; ped1.position = Vector3(0, 0.225, 0)
	_crystal_node.add_child(ped1)

	var ped2 := MeshInstance3D.new()
	var p2m := CylinderMesh.new(); p2m.top_radius = 1.15; p2m.bottom_radius = 1.48; p2m.height = 0.55; p2m.radial_segments = 8
	ped2.mesh = p2m; ped2.material_override = _mat_stone; ped2.position = Vector3(0, 0.72, 0)
	_crystal_node.add_child(ped2)

	var rim := MeshInstance3D.new()
	var rm := TorusMesh.new(); rm.inner_radius = 1.12; rm.outer_radius = 1.28; rm.rings = 24; rm.ring_segments = 8
	rim.mesh = rm; rim.material_override = _mat_gold; rim.position = Vector3(0, 1.02, 0)
	_crystal_node.add_child(rim)

	# Faceted sapphire Reliquary Crystal (double 6-sided crystal + inner bright core)
	var gem_holder := Node3D.new()
	gem_holder.name = "Gem"
	gem_holder.position = Vector3(0, 2.85, 0)
	_crystal_node.add_child(gem_holder)
	for s in [-1.0, 1.0]:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0 if s > 0 else 0.78
		cm.bottom_radius = 0.78 if s > 0 else 0.0
		cm.height = 1.48; cm.radial_segments = 6
		cone.mesh = cm; cone.material_override = _mat_crystal
		cone.position = Vector3(0, s * 0.74, 0)
		gem_holder.add_child(cone)

	# Dual rotating gilded astrolabe rings
	for i in 2:
		var rh := Node3D.new()
		rh.position = Vector3(0, 2.85, 0)
		rh.rotation = Vector3(0.45 * (1 if i == 0 else -1), 0, 0.35 * (1 if i == 0 else -1))
		_crystal_node.add_child(rh)
		var torus := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.32 + i * 0.30; tm.outer_radius = 1.42 + i * 0.30; tm.rings = 32; tm.ring_segments = 8
		torus.mesh = tm; torus.material_override = _mat_gold
		rh.add_child(torus)
		_crystal_rings.append(rh)

	# Crisp sapphire sanctum light (doesn't overexpose stone)
	var rel_light := OmniLight3D.new()
	rel_light.position = Vector3(0, 3.2, 0)
	rel_light.light_color = Color("5ec8ff")
	rel_light.light_energy = 4.2
	rel_light.omni_range = 16.0
	rel_light.omni_attenuation = 1.15
	_crystal_node.add_child(rel_light)


func _build_spawn_gates() -> void:
	for gate_id in GATES:
		var g: Dictionary = GATES[gate_id]
		var pos: Vector3 = g.pos
		var dir: Vector3 = g.dir
		var yaw := atan2(dir.x, dir.z)
		var root := Node3D.new()
		root.position = pos
		root.rotation.y = yaw
		add_child(root)

		var portal := MeshInstance3D.new()
		var qm := BoxMesh.new(); qm.size = Vector3(3.6, 3.8, 0.16)
		portal.mesh = qm
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(g.color.r, g.color.g, g.color.b, 0.52)
		pmat.emission_enabled = true; pmat.emission = g.color; pmat.emission_energy_multiplier = 2.2
		pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		portal.material_override = pmat
		portal.position = Vector3(0, 1.95, 0)
		root.add_child(portal)
		_portal_nodes[gate_id] = portal

		# Ornate dark wrought-iron war-gate frame around portal
		for s in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			var pm := CylinderMesh.new(); pm.top_radius = 0.24; pm.bottom_radius = 0.34; pm.height = 4.2; pm.radial_segments = 8
			post.mesh = pm; post.material_override = _mat_iron; post.position = Vector3(s * 2.0, 2.1, 0)
			root.add_child(post)
		var arch_bar := MeshInstance3D.new()
		var am := BoxMesh.new(); am.size = Vector3(4.6, 0.42, 0.45)
		arch_bar.mesh = am; arch_bar.material_override = _mat_iron; arch_bar.position = Vector3(0, 4.1, 0)
		root.add_child(arch_bar)


func _build_ribbons() -> void:
	# Sleek glowing arrow chevrons along each lane (visible only during Build Phase)
	var chevron_mesh := _make_chevron_mesh()
	for gate_id in GATES:
		var g: Dictionary = GATES[gate_id]
		var holder := Node3D.new()
		add_child(holder)
		var pts: Array = g.waypoints
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(g.color.r, g.color.g, g.color.b, 0.62)
		mat.emission_enabled = true; mat.emission = g.color; mat.emission_energy_multiplier = 1.9
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED

		for i in pts.size() - 1:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var seg_len := a.distance_to(b)
			var seg_dir := (b - a).normalized()
			var seg_yaw := atan2(seg_dir.x, seg_dir.z)
			var steps := maxi(2, int(seg_len / 2.6))
			for s in steps:
				var u := (float(s) + 0.5) / float(steps)
				var p := a.lerp(b, u)
				var ch := MeshInstance3D.new()
				ch.mesh = chevron_mesh
				ch.material_override = mat
				ch.position = Vector3(p.x, 0.055, p.z)
				ch.rotation.y = seg_yaw
				ch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(ch)
		ribbon_nodes[gate_id] = holder


func _make_chevron_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Arrow pointing toward +Z (local)
	var tip := Vector3(0.0, 0.0, 0.58)
	var tip_in := Vector3(0.0, 0.0, 0.14)
	var l_out := Vector3(-0.56, 0.0, -0.34)
	var l_in := Vector3(-0.34, 0.0, -0.46)
	var r_out := Vector3(0.56, 0.0, -0.34)
	var r_in := Vector3(0.34, 0.0, -0.46)
	_quad(st, l_out, l_in, tip_in, tip)
	_quad(st, tip, tip_in, r_in, r_out)
	st.generate_normals()
	return st.commit()


func _build_banners() -> void:
	var placements := [
		[Vector3(-4.8, 4.9, -8.35), 0.0, 1.08],
		[Vector3(4.8, 4.9, -8.35), 0.0, 1.08],
		[Vector3(-10.5, 3.5, -8.45), 0.0, 0.95],
		[Vector3(10.5, 3.5, -8.45), 0.0, 0.95],
		[Vector3(-14.35, 3.4, 2.5), 90.0, 1.0],
		[Vector3(14.35, 3.4, 2.5), -90.0, 1.0],
		[Vector3(-8.0, 3.7, 19.4), 180.0, 1.05],
		[Vector3(8.0, 3.7, 19.4), 180.0, 1.05],
	]
	for p in placements:
		_create_banner(p[0], p[1], p[2])


func _create_banner(pos: Vector3, yaw_deg: float, sc: float) -> void:
	var mount := Node3D.new()
	mount.position = pos
	mount.rotation_degrees.y = yaw_deg
	add_child(mount)

	var bar := MeshInstance3D.new()
	var bm := CylinderMesh.new(); bm.top_radius = 0.05 * sc; bm.bottom_radius = 0.05 * sc; bm.height = 1.48 * sc
	bar.mesh = bm; bar.rotation_degrees.z = 90.0; bar.material_override = _mat_gold
	mount.add_child(bar)

	var cloth := MeshInstance3D.new()
	cloth.mesh = _make_banner_cloth_mesh(1.18 * sc, 2.45 * sc)
	cloth.material_override = _mat_banner
	cloth.position = Vector3(0.0, -0.04 * sc, 0.04 * sc)
	mount.add_child(cloth)
	_banners.append(cloth)


func _make_banner_cloth_mesh(w: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 10
	var hw := w * 0.5
	for r in rows:
		var v0 := float(r) / float(rows)
		var v1 := float(r + 1) / float(rows)
		var y0 := -v0 * h; var y1 := -v1 * h
		var z0 := sin(v0 * PI * 1.4) * 0.07; var z1 := sin(v1 * PI * 1.4) * 0.07
		var a := Vector3(-hw, y0, z0); var b := Vector3(hw, y0, z0)
		var c := Vector3(hw, y1, z1); var d := Vector3(-hw, y1, z1)
		_tri_uv(st, a, d, c, Vector2(0, v0), Vector2(0, v1), Vector2(1, v1))
		_tri_uv(st, a, c, b, Vector2(0, v0), Vector2(1, v1), Vector2(1, v0))
	st.generate_normals()
	return st.commit()


func _build_braziers() -> void:
	# 7 warm flickering torchlit braziers (plus 1 Reliquary light = 8 OmniLights total for GL Compat)
	var spots := [
		[Vector3(-4.8, 0.0, -7.8), 7.6, 20.0, 0.92, true],
		[Vector3(4.8, 0.0, -7.8), 7.6, 20.0, 0.92, true],
		[Vector3(-13.8, 0.0, -1.6), 7.2, 19.0, 0.90, true],
		[Vector3(13.8, 0.0, -1.6), 7.2, 19.0, 0.90, true],
		[Vector3(-6.8, 2.35, -1.8), 6.2, 18.0, 0.84, true],
		[Vector3(6.8, 2.35, -1.8), 6.2, 18.0, 0.84, true],
		[Vector3(0.0, 0.0, -15.5), 6.8, 18.0, 0.85, false],
		[Vector3(-4.5, 1.65, -16.5), 0.0, 0.0, 0.65, false],
		[Vector3(4.5, 1.65, -16.5), 0.0, 0.0, 0.65, false],
		[Vector3(-10.0, 0.0, 14.5), 6.4, 18.0, 0.88, true],
		[Vector3(10.0, 0.0, 14.5), 0.0, 0.0, 0.88, false],
	]
	for s in spots:
		_create_brazier(s[0], s[4], s[3], s[1], s[2])


func _create_brazier(pos: Vector3, with_light: bool, sc: float, energy: float, omni_range: float) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)

	var p_mat := StandardMaterial3D.new(); p_mat.albedo_color = Color("4a515d"); p_mat.roughness = 0.86
	for part in [
		[0.58 * sc, 0.68 * sc, 0.26 * sc, 0.13 * sc, p_mat],
		[0.42 * sc, 0.48 * sc, 0.78 * sc, 0.64 * sc, p_mat],
		[0.64 * sc, 0.42 * sc, 0.24 * sc, 1.14 * sc, p_mat],
		[0.70 * sc, 0.46 * sc, 0.36 * sc, 1.40 * sc, _mat_iron],
	]:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = part[0]; cm.bottom_radius = part[1]; cm.height = part[2]; cm.radial_segments = 8
		mi.mesh = cm; mi.material_override = part[4]; mi.position = Vector3(0, part[3], 0)
		root.add_child(mi)

	var coal := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.54 * sc; sm.height = 0.30 * sc; sm.radial_segments = 10; sm.rings = 5
	coal.mesh = sm; coal.material_override = _mat_coal; coal.position = Vector3(0, 1.54 * sc, 0)
	root.add_child(coal)

	var froot := Node3D.new()
	froot.position = Vector3(0, 1.60 * sc, 0)
	root.add_child(froot)
	var outer := _make_flame_cluster(0.52 * sc, 1.22 * sc, Color("ff520e"), 3.1, 4)
	var mid := _make_flame_cluster(0.37 * sc, 0.92 * sc, Color("ffa928"), 4.4, 3)
	var core := _make_flame_cluster(0.22 * sc, 0.58 * sc, Color("fff6c9"), 6.0, 2)
	froot.add_child(outer); froot.add_child(mid); froot.add_child(core)

	var light: OmniLight3D = null
	if with_light and energy > 0.0:
		light = OmniLight3D.new()
		light.position = Vector3(0.0, 2.55 * sc, 0.0)
		light.light_color = Color("ff8626")
		light.light_energy = energy
		light.omni_range = omni_range
		light.omni_attenuation = 1.05
		root.add_child(light)

	_flames.append({
		"core": core, "mid": mid, "outer": outer, "light": light,
		"base_energy": energy, "phase": _rng.randf_range(0.0, TAU), "speed": _rng.randf_range(0.85, 1.2),
	})


func _make_flame_cluster(radius: float, height: float, color: Color, em: float, tongues: int) -> Node3D:
	var g := Node3D.new()
	g.add_child(_make_flame_cone(radius * 0.62, height, color, em))
	for i in tongues:
		var ang := float(i) / float(tongues) * TAU + 0.45
		var t := _make_flame_cone(radius * 0.44, height * (0.58 + 0.22 * ((i + 1) % 2)), color, em * 0.94)
		t.position = Vector3(cos(ang) * radius * 0.40, 0.0, sin(ang) * radius * 0.40)
		t.rotation = Vector3(sin(ang) * 0.26, ang, -cos(ang) * 0.26)
		g.add_child(t)
	return g


func _make_flame_cone(radius: float, height: float, color: Color, em: float) -> MeshInstance3D:
	var m := CylinderMesh.new(); m.top_radius = 0.02; m.bottom_radius = radius; m.height = height; m.radial_segments = 8
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color; mat.emission_enabled = true; mat.emission = color; mat.emission_energy_multiplier = em
	var inst := MeshInstance3D.new()
	inst.mesh = m; inst.material_override = mat; inst.position = Vector3(0, height * 0.42, 0)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst


func _build_camp_props() -> void:
	# Royal striped tents & stacked supply crates tucked outside the inner courtyard corners
	_create_tent(Vector3(-19.6, 0.0, 4.5), 2.1, 3.2)
	_create_tent(Vector3(19.6, 0.0, 4.5), 2.1, 3.2)
	for c in [
		[Vector3(-13.8, 0.0, 17.5), 0.92, 0.22],
		[Vector3(-12.7, 0.0, 18.2), 0.78, -0.35],
		[Vector3(13.6, 0.0, 17.6), 0.88, 0.40],
	]:
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3.ONE * float(c[1])
		box.mesh = bm; box.material_override = _mat_wood
		box.position = c[0] + Vector3(0, float(c[1]) * 0.5, 0)
		box.rotation.y = float(c[2])
		add_child(box)


func _create_tent(pos: Vector3, radius: float, height: float) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var sides := 12
	var wall_h := 1.4
	for i in sides:
		var a0 := float(i) / float(sides) * TAU
		var a1 := float(i + 1) / float(sides) * TAU
		var mat := _mat_tent_blue if (i % 2 == 0) else _mat_tent_cream
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var p0 := Vector3(cos(a0) * radius, 0, sin(a0) * radius)
		var p1 := Vector3(cos(a1) * radius, 0, sin(a1) * radius)
		var p2 := Vector3(cos(a1) * radius * 0.96, wall_h, sin(a1) * radius * 0.96)
		var p3 := Vector3(cos(a0) * radius * 0.96, wall_h, sin(a0) * radius * 0.96)
		_tri_uv(st, p0, p1, p2, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0))
		_tri_uv(st, p0, p2, p3, Vector2(0, 1), Vector2(1, 0), Vector2(0, 0))
		var r0 := Vector3(cos(a0) * (radius + 0.16), wall_h - 0.08, sin(a0) * (radius + 0.16))
		var r1 := Vector3(cos(a1) * (radius + 0.16), wall_h - 0.08, sin(a1) * (radius + 0.16))
		_tri_uv(st, r0, r1, Vector3(0, height, 0), Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0))
		st.generate_normals()
		var inst := MeshInstance3D.new(); inst.mesh = st.commit(); inst.material_override = mat
		root.add_child(inst)


func _build_surroundings() -> void:
	var peak_xforms: Array[Transform3D] = []
	var peak_colors: Array[Color] = []
	var peak_defs := [
		Vector3(-48, -6, -46), 19.0, 28.0, Vector3(-24, -6, -44), 17.0, 26.0,
		Vector3(0, -6, -50), 21.0, 31.0, Vector3(24, -6, -44), 17.5, 25.0,
		Vector3(48, -6, -45), 19.0, 28.0, Vector3(-52, -6, -16), 17.0, 23.0,
		Vector3(-54, -6, 12), 18.0, 24.0, Vector3(52, -6, -16), 17.0, 23.0,
		Vector3(54, -6, 12), 18.0, 24.0,
	]
	for i in range(0, peak_defs.size(), 3):
		var p: Vector3 = peak_defs[i]; var rad: float = peak_defs[i + 1]; var h: float = peak_defs[i + 2]
		var b := Basis().rotated(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled_local(Vector3(rad, h, rad * _rng.randf_range(0.8, 1.15)))
		peak_xforms.append(Transform3D(b, p))
		var t := _rng.randf_range(0.86, 1.14)
		peak_colors.append(Color(0.11 * t, 0.15 * t, 0.24 * t))
	_spawn_mm("Mountains", _make_mountain_mesh(), peak_xforms, peak_colors, _mat_mountain, false)

	var pine_xf: Array[Transform3D] = []
	var pine_col: Array[Color] = []
	var trunk_xf: Array[Transform3D] = []
	var trunk_col: Array[Color] = []
	var foliage_pal := [Color("1a353f"), Color("214049"), Color("162c36"), Color("25474f")]
	for i in 52:
		var ang := float(i) / 52.0 * TAU
		var dist := _rng.randf_range(29.0, 42.0)
		var tp := Vector3(cos(ang) * dist, -5.8, sin(ang) * dist)
		if absf(tp.x) < 7.5 and tp.z < -8.0:
			continue
		var sc := _rng.randf_range(1.4, 2.5)
		var rot := Basis().rotated(Vector3.UP, _rng.randf_range(0.0, TAU))
		pine_xf.append(Transform3D(rot.scaled(Vector3.ONE * sc), tp))
		pine_col.append(foliage_pal[_rng.randi() % foliage_pal.size()])
		trunk_xf.append(Transform3D(rot.scaled(Vector3.ONE * sc), tp))
		trunk_col.append(Color.WHITE)
	_spawn_mm("PineFoliage", _make_pine_foliage_mesh(), pine_xf, pine_col, _mat_pine, true)
	_spawn_mm("PineTrunks", _make_pine_trunk_mesh(), trunk_xf, trunk_col, _mat_trunk, true)


func set_active_gates(plan: Dictionary, show_ribbons: bool) -> void:
	for gate_id in GATES:
		var active: bool = plan.has(gate_id) and not (plan[gate_id] as Array).is_empty()
		if ribbon_nodes.has(gate_id):
			ribbon_nodes[gate_id].visible = show_ribbons and active
		if _portal_nodes.has(gate_id):
			_portal_nodes[gate_id].visible = active


func _process(dt: float) -> void:
	_time += dt
	if _crystal_node != null:
		var gem := _crystal_node.get_node_or_null("Gem")
		if gem != null:
			gem.rotation.y += dt * 0.85
			gem.position.y = 2.85 + sin(_time * 2.4) * 0.20
	for i in _crystal_rings.size():
		_crystal_rings[i].rotation.y += dt * (0.65 if i == 0 else -0.95)
		_crystal_rings[i].rotation.x += dt * (0.28 if i == 0 else -0.22)
	for f in _flames:
		var t: float = _time * f.speed + f.phase
		var fl := 0.88 + 0.09 * sin(t * 7.3) + 0.05 * cos(t * 17.0)
		f.core.scale = Vector3(1.0 + 0.07 * sin(t * 9.0), fl * 1.05, 1.0 + 0.07 * cos(t * 8.1))
		f.mid.scale = Vector3(1.0 + 0.09 * cos(t * 6.5), 0.94 + 0.14 * sin(t * 8.9), 1.0 + 0.09 * sin(t * 7.2))
		f.outer.rotation.y = sin(t * 3.1) * 0.20
		if f.light != null:
			f.light.light_energy = f.base_energy * (0.94 + 0.06 * sin(t * 11.4))
	for i in _banners.size():
		_banners[i].rotation.x = sin(_time * 1.35 + i * 1.17) * 0.032 + 0.015


# --- Walkability & Placement Queries ---

func is_walkable(p: Vector3, pad: float = 0.45) -> bool:
	var in_court := absf(p.x) <= 15.2 - pad and p.z >= -9.8 + pad and p.z <= 20.0 - pad
	var in_north := absf(p.x) <= 4.1 - pad and p.z >= -25.2 + pad and p.z <= -8.8
	var in_west := p.x >= -25.2 + pad and p.x <= -14.2 and absf(p.z + 5.0) <= 3.5 - pad
	var in_east := p.x >= 14.2 and p.x <= 25.2 - pad and absf(p.z + 5.0) <= 3.5 - pad
	if not (in_court or in_north or in_west or in_east):
		return false
	for o in obstacles:
		if absf(p.x - o.cx) < o.hx + pad and absf(p.z - o.cz) < o.hz + pad:
			return false
	return true


func is_buildable(p: Vector3, radius: float = 1.0) -> bool:
	if not is_walkable(p, radius * 0.8):
		return false
	if p.distance_to(RELIQUARY_POS) < 3.4 + radius:
		return false
	for gate_id in GATES:
		var gp: Vector3 = GATES[gate_id].pos
		if p.distance_to(gp) < 4.0 + radius:
			return false
	return true


func clamp_move(from: Vector3, to: Vector3, pad: float = 0.5) -> Vector3:
	if is_walkable(to, pad):
		return Vector3(to.x, 0.0, to.z)
	var try_x := Vector3(to.x, 0.0, from.z)
	if is_walkable(try_x, pad):
		return try_x
	var try_z := Vector3(from.x, 0.0, to.z)
	if is_walkable(try_z, pad):
		return try_z
	return Vector3(from.x, 0.0, from.z)


# --- Coursed Chamfered Ashlar Masonry Builders ---

func _build_wall_run(p0: Vector3, p1: Vector3, height: float, thickness: float, crenellated: bool) -> void:
	var diff := p1 - p0
	var length := diff.length()
	if length < 0.2:
		return
	var dir := diff / length
	var yaw := atan2(dir.x, dir.z) - PI * 0.5
	var courses := maxi(1, int(round(height / 0.58)))
	var ch := height / float(courses)
	var block_len := 1.18
	for c in courses:
		var y := (float(c) + 0.5) * ch
		var stagger := 0.5 * block_len if (c % 2 == 1) else 0.0
		var s := -stagger
		while s < length:
			var s0 := maxf(0.0, s)
			var s1 := minf(length, s + block_len)
			if s1 - s0 > 0.22:
				_add_block(p0 + dir * ((s0 + s1) * 0.5) + Vector3(0, y, 0), Vector3((s1 - s0) - 0.035, ch - 0.035, thickness), yaw, false)
			s += block_len
	_add_block((p0 + p1) * 0.5 + Vector3(0, height + 0.09, 0), Vector3(length + 0.08, 0.18, thickness + 0.22), yaw, true)
	if not crenellated:
		return
	var normal := Vector3(-dir.z, 0.0, dir.x)
	if normal.dot((p0 + p1) * 0.5) < 0.0:
		normal = -normal
	var m_pos := 0.5
	while m_pos + 0.52 <= length - 0.2:
		var mc := p0 + dir * m_pos + normal * (thickness * 0.27)
		_add_block(mc + Vector3(0, height + 0.48, 0), Vector3(1.02, 0.68, thickness * 0.46), yaw, false)
		_add_block(mc + Vector3(0, height + 0.90, 0), Vector3(1.16, 0.18, thickness * 0.58), yaw, true)
		m_pos += 1.78


func _build_pier(pos: Vector3, size: Vector3, merlons: bool) -> void:
	_add_block(pos + Vector3(0, 0.22, 0), Vector3(size.x + 0.28, 0.44, size.z + 0.28), 0.0, true)
	var body_h := maxf(0.4, size.y - 0.44)
	var courses := maxi(1, int(round(body_h / 0.58)))
	var ch := body_h / float(courses)
	for c in courses:
		var inset := 0.03 if (c % 2 == 1) else 0.0
		_add_block(pos + Vector3(0, 0.44 + (float(c) + 0.5) * ch, 0), Vector3(size.x - inset, ch - 0.035, size.z - inset), 0.0, false)
	_add_block(pos + Vector3(0, size.y + 0.10, 0), Vector3(size.x + 0.28, 0.22, size.z + 0.28), 0.0, true)
	if not merlons:
		return
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var mc := pos + Vector3(sx * size.x * 0.31, size.y + 0.44, sz * size.z * 0.31)
			_add_block(mc, Vector3(0.64, 0.52, 0.64), 0.0, false)
			_add_block(mc + Vector3(0, 0.32, 0), Vector3(0.74, 0.14, 0.74), 0.0, true)


func _build_bastion_tower(pos: Vector3, size: Vector3) -> void:
	_add_block(pos + Vector3(0, 0.36, 0), Vector3(size.x + 0.6, 0.72, size.z + 0.6), 0.0, true)
	var shaft_h := size.y - 0.72
	var courses := maxi(4, int(round(shaft_h / 0.64)))
	var ch := shaft_h / float(courses)
	for c in courses:
		var taper := float(c) * 0.025
		_add_block(pos + Vector3(0, 0.72 + (float(c) + 0.5) * ch, 0), Vector3(size.x - taper, ch - 0.04, size.z - taper), 0.0, false)
	_add_block(pos + Vector3(0, size.y + 0.16, 0), Vector3(size.x + 0.5, 0.34, size.z + 0.5), 0.0, true)


func _build_gate_arch(center: Vector3, open_w: float, spring_y: float, depth: float, yaw: float) -> void:
	var rot_y := Basis().rotated(Vector3.UP, yaw)
	var half_open := open_w * 0.5
	var pier_w := 2.0
	var pier_h := spring_y + 1.5
	_build_pier(center + rot_y * Vector3(-(half_open + pier_w * 0.5), 0, 0), Vector3(pier_w, pier_h, depth + 0.5), true)
	_build_pier(center + rot_y * Vector3((half_open + pier_w * 0.5), 0, 0), Vector3(pier_w, pier_h, depth + 0.5), true)

	var arch_cy := 2.15
	var segs := 13
	for i in segs:
		var t := float(i) / float(segs - 1)
		var ang := lerpf(0.16, PI - 0.16, t)
		var is_key := (i == segs / 2)
		var local_p := Vector3(cos(ang) * (half_open + 0.15), arch_cy + sin(ang) * (half_open * 0.64 + 0.15), 0.0)
		var rot := rot_y * Basis().rotated(Vector3.BACK, ang - PI * 0.5)
		var v_size := Vector3(0.84 if is_key else 0.72, 1.02 if is_key else 0.74, depth + (0.26 if is_key else 0.06))
		_append_chamfered_block(_st_caps if is_key else _st_walls, center + rot_y * local_p, v_size, rot, _pick_stone_color(is_key), 0.038)

	var deck_y := spring_y + 1.15
	_append_chamfered_block(_st_caps, center + Vector3(0, deck_y + 0.12, 0), Vector3(open_w + 1.2, 0.28, depth + 0.34), rot_y, _pick_stone_color(true), 0.042)
	for mx in [-2.2, -0.75, 0.75, 2.2]:
		if absf(mx) < half_open:
			_append_chamfered_block(_st_walls, center + rot_y * Vector3(mx, deck_y + 0.58, 0), Vector3(0.95, 0.68, 0.84), rot_y, _pick_stone_color(false), 0.032)
			_append_chamfered_block(_st_caps, center + rot_y * Vector3(mx, deck_y + 1.0, 0), Vector3(1.08, 0.16, 0.94), rot_y, _pick_stone_color(true), 0.04)

	# Raised wrought-iron portcullis teeth tucked high inside the gate arch
	var bar_y := arch_cy + half_open * 0.48
	var bar_mesh := CylinderMesh.new(); bar_mesh.top_radius = 0.05; bar_mesh.bottom_radius = 0.05; bar_mesh.height = 1.0
	for bi in range(-3, 4):
		var bar := MeshInstance3D.new()
		bar.mesh = bar_mesh; bar.material_override = _mat_iron
		bar.position = center + rot_y * Vector3(float(bi) * 0.72, bar_y, 0.0)
		add_child(bar)


func _add_block(pos: Vector3, size: Vector3, yaw: float, is_cap: bool) -> void:
	var rot := Basis().rotated(Vector3.UP, yaw)
	_append_chamfered_block(_st_caps if is_cap else _st_walls, pos, size, rot, _pick_stone_color(is_cap), 0.042 if is_cap else 0.032)


func _pick_stone_color(is_cap: bool) -> Color:
	var base := [Color("888e9b"), Color("9197a4"), Color("7f8592"), Color("969ca8")] if is_cap else [Color("787f8c"), Color("818895"), Color("717885"), Color("868c98"), Color("7b808b")]
	var c: Color = base[_rng.randi() % base.size()]
	var v := _rng.randf_range(0.94, 1.07)
	return Color(clampf(c.r * v, 0.28, 0.88), clampf(c.g * v, 0.30, 0.88), clampf(c.b * v, 0.32, 0.90))


func _flush_stone_batches() -> void:
	_st_walls.generate_normals()
	var wmi := MeshInstance3D.new()
	wmi.mesh = _st_walls.commit(); wmi.material_override = _mat_stone
	wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(wmi)

	_st_caps.generate_normals()
	var cmi := MeshInstance3D.new()
	cmi.mesh = _st_caps.commit(); cmi.material_override = _mat_stone_cap
	cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(cmi)


func _create_banner_material() -> StandardMaterial3D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="256" height="512" viewBox="0 0 256 512">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#19428d"/><stop offset="100%" stop-color="#0d2554"/></linearGradient>
    <linearGradient id="gold" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#ffe18c"/><stop offset="100%" stop-color="#b87e20"/></linearGradient>
  </defs>
  <rect x="0" y="0" width="256" height="512" fill="url(#bg)"/>
  <rect x="14" y="10" width="228" height="492" fill="none" stroke="url(#gold)" stroke-width="10"/>
  <g transform="translate(128,195)" fill="url(#gold)">
    <polygon points="0,-96 15,-28 74,-52 30,-8 92,0 30,8 74,52 15,28 0,96 -15,28 -74,52 -30,8 -92,0 -30,-8 -74,-52 -15,-28"/>
    <circle cx="0" cy="0" r="32" fill="#153879" stroke="url(#gold)" stroke-width="7"/>
  </g>
</svg>"""
	var img := Image.new()
	img.load_svg_from_string(svg, 1.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness = 0.72
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _make_beveled_cobble_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var th := 0.446; var bh := 0.496; var y0 := 0.0; var ys := -0.017; var yb := -0.086
	var tl := Vector3(-th, y0, -th); var tr := Vector3(th, y0, -th); var br := Vector3(th, y0, th); var bl := Vector3(-th, y0, th)
	var stl := Vector3(-bh, ys, -bh); var str_ := Vector3(bh, ys, -bh); var sbr := Vector3(bh, ys, bh); var sbl := Vector3(-bh, ys, bh)
	var btl := Vector3(-bh, yb, -bh); var btr := Vector3(bh, yb, -bh); var bbr := Vector3(bh, yb, bh); var bbl := Vector3(-bh, yb, bh)
	_quad(st, tl, bl, br, tr)
	_quad(st, stl, tl, tr, str_); _quad(st, str_, tr, br, sbr); _quad(st, sbr, br, bl, sbl); _quad(st, sbl, bl, tl, stl)
	_quad(st, btl, stl, str_, btr); _quad(st, btr, str_, sbr, bbr); _quad(st, bbr, sbr, sbl, bbl); _quad(st, bbl, sbl, stl, btl)
	st.generate_normals()
	return st.commit()


func _append_chamfered_block(st: SurfaceTool, pos: Vector3, size: Vector3, rot: Basis, col: Color, bevel: float) -> void:
	var hx := size.x * 0.5; var hy := size.y * 0.5; var hz := size.z * 0.5
	var b := minf(bevel, minf(hx, minf(hy, hz)) * 0.36)
	var ix := hx - b; var iy := hy - b; var iz := hz - b
	st.set_color(col)
	_q_xf(st, pos, rot, Vector3(-ix, hy, -iz), Vector3(-ix, hy, iz), Vector3(ix, hy, iz), Vector3(ix, hy, -iz), Vector2(0, 1))
	_q_xf(st, pos, rot, Vector3(-ix, -hy, iz), Vector3(-ix, -hy, -iz), Vector3(ix, -hy, -iz), Vector3(ix, -hy, iz), Vector2(0, 0))
	_q_xf(st, pos, rot, Vector3(-ix, iy, hz), Vector3(-ix, -iy, hz), Vector3(ix, -iy, hz), Vector3(ix, iy, hz), Vector2(0, 0))
	_q_xf(st, pos, rot, Vector3(ix, iy, -hz), Vector3(ix, -iy, -hz), Vector3(-ix, -iy, -hz), Vector3(-ix, iy, -hz), Vector2(0, 0))
	_q_xf(st, pos, rot, Vector3(hx, iy, iz), Vector3(hx, -iy, iz), Vector3(hx, -iy, -iz), Vector3(hx, iy, -iz), Vector2(0, 0))
	_q_xf(st, pos, rot, Vector3(-hx, iy, -iz), Vector3(-hx, -iy, -iz), Vector3(-hx, -iy, iz), Vector3(-hx, iy, iz), Vector2(0, 0))
	_q_xf(st, pos, rot, Vector3(-ix, iy, hz), Vector3(ix, iy, hz), Vector3(ix, hy, iz), Vector3(-ix, hy, iz), Vector2(1, 0.65))
	_q_xf(st, pos, rot, Vector3(ix, iy, -hz), Vector3(-ix, iy, -hz), Vector3(-ix, hy, -iz), Vector3(ix, hy, -iz), Vector2(1, 0.65))
	_q_xf(st, pos, rot, Vector3(hx, iy, iz), Vector3(hx, iy, -iz), Vector3(ix, hy, -iz), Vector3(ix, hy, iz), Vector2(1, 0.65))
	_q_xf(st, pos, rot, Vector3(-hx, iy, -iz), Vector3(-hx, iy, iz), Vector3(-ix, hy, iz), Vector3(-ix, hy, -iz), Vector2(1, 0.65))
	_q_xf(st, pos, rot, Vector3(-hx, iy, iz), Vector3(-hx, -iy, iz), Vector3(-ix, -iy, hz), Vector3(-ix, iy, hz), Vector2(1, 0.2))
	_q_xf(st, pos, rot, Vector3(ix, iy, hz), Vector3(ix, -iy, hz), Vector3(hx, -iy, iz), Vector3(hx, iy, iz), Vector2(1, 0.2))
	_q_xf(st, pos, rot, Vector3(hx, iy, -iz), Vector3(hx, -iy, -iz), Vector3(ix, -iy, -hz), Vector3(ix, iy, -hz), Vector2(1, 0.2))
	_q_xf(st, pos, rot, Vector3(-ix, iy, -hz), Vector3(-ix, -iy, -hz), Vector3(-hx, -iy, -iz), Vector3(-hx, iy, -iz), Vector2(1, 0.2))
	_q_xf(st, pos, rot, Vector3(-ix, -hy, iz), Vector3(ix, -hy, iz), Vector3(ix, -iy, hz), Vector3(-ix, -iy, hz), Vector2(1, 0))
	_q_xf(st, pos, rot, Vector3(ix, -hy, -iz), Vector3(-ix, -hy, -iz), Vector3(-ix, -iy, -hz), Vector3(ix, -iy, -hz), Vector2(1, 0))
	_q_xf(st, pos, rot, Vector3(hx, -iy, iz), Vector3(ix, -hy, iz), Vector3(ix, -hy, -iz), Vector3(hx, -iy, -iz), Vector2(1, 0))
	_q_xf(st, pos, rot, Vector3(-hx, -iy, -iz), Vector3(-ix, -hy, -iz), Vector3(-ix, -hy, iz), Vector3(-hx, -iy, iz), Vector2(1, 0))
	var uc := Vector2(1, 0.35)
	_t_xf(st, pos, rot, Vector3(ix, hy, iz), Vector3(hx, iy, iz), Vector3(ix, iy, hz), uc)
	_t_xf(st, pos, rot, Vector3(-ix, hy, iz), Vector3(-ix, iy, hz), Vector3(-hx, iy, iz), uc)
	_t_xf(st, pos, rot, Vector3(ix, hy, -iz), Vector3(ix, iy, -hz), Vector3(hx, iy, -iz), uc)
	_t_xf(st, pos, rot, Vector3(-ix, hy, -iz), Vector3(-hx, iy, -iz), Vector3(-ix, iy, -hz), uc)
	_t_xf(st, pos, rot, Vector3(ix, -hy, iz), Vector3(ix, -iy, hz), Vector3(hx, -iy, iz), uc)
	_t_xf(st, pos, rot, Vector3(-ix, -hy, iz), Vector3(-hx, -iy, iz), Vector3(-ix, -iy, hz), uc)
	_t_xf(st, pos, rot, Vector3(ix, -hy, -iz), Vector3(hx, -iy, -iz), Vector3(ix, -iy, -hz), uc)
	_t_xf(st, pos, rot, Vector3(-ix, -hy, -iz), Vector3(-ix, -iy, -hz), Vector3(-hx, -iy, -iz), uc)


func _q_xf(st: SurfaceTool, pos: Vector3, rot: Basis, a: Vector3, b: Vector3, c: Vector3, d: Vector3, flags: Vector2) -> void:
	var wa := pos + rot * a; var wb := pos + rot * b; var wc := pos + rot * c; var wd := pos + rot * d
	st.set_uv2(flags); st.set_uv(Vector2(0, 0)); st.add_vertex(wa)
	st.set_uv2(flags); st.set_uv(Vector2(1, 1)); st.add_vertex(wc)
	st.set_uv2(flags); st.set_uv(Vector2(0, 1)); st.add_vertex(wb)
	st.set_uv2(flags); st.set_uv(Vector2(0, 0)); st.add_vertex(wa)
	st.set_uv2(flags); st.set_uv(Vector2(1, 0)); st.add_vertex(wd)
	st.set_uv2(flags); st.set_uv(Vector2(1, 1)); st.add_vertex(wc)


func _t_xf(st: SurfaceTool, pos: Vector3, rot: Basis, a: Vector3, b: Vector3, c: Vector3, flags: Vector2) -> void:
	st.set_uv2(flags); st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(pos + rot * a)
	st.set_uv2(flags); st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(pos + rot * c)
	st.set_uv2(flags); st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(pos + rot * b)


func _make_mountain_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 7
	var base: Array[Vector3] = []
	var mid: Array[Vector3] = []
	for i in sides:
		var a := float(i) / float(sides) * TAU
		var r0 := 0.86 + 0.24 * sin(float(i) * 2.3)
		var r1 := 0.44 + 0.14 * cos(float(i) * 3.1)
		base.append(Vector3(cos(a) * r0, 0.0, sin(a) * r0))
		mid.append(Vector3(cos(a + 0.18) * r1, 0.54 + 0.08 * sin(float(i) * 1.9), sin(a + 0.18) * r1))
	var apex := Vector3(0.05, 1.0, -0.04)
	for i in sides:
		var n := (i + 1) % sides
		_quad(st, base[i], mid[i], mid[n], base[n])
		st.add_vertex(mid[i]); st.add_vertex(apex); st.add_vertex(mid[n])
	st.generate_normals()
	return st.commit()


func _make_pine_foliage_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tiers := [[1.15, 0.95, 2.3], [0.92, 1.85, 3.3], [0.64, 2.85, 4.35]]
	for t in tiers:
		var r: float = t[0]; var y0: float = t[1]; var y1: float = t[2]
		var tip := Vector3(0, y1, 0)
		for i in 7:
			var a0 := float(i) / 7.0 * TAU; var a1 := float(i + 1) / 7.0 * TAU
			st.add_vertex(Vector3(cos(a0) * r, y0, sin(a0) * r))
			st.add_vertex(tip)
			st.add_vertex(Vector3(cos(a1) * r, y0, sin(a1) * r))
	st.generate_normals()
	return st.commit()


func _make_pine_trunk_mesh() -> CylinderMesh:
	var m := CylinderMesh.new(); m.top_radius = 0.14; m.bottom_radius = 0.24; m.height = 1.6; m.radial_segments = 6
	return m


func _spawn_mm(node_name: String, mesh: Mesh, xforms: Array[Transform3D], colors: Array[Color], mat: Material, shadow: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
	st.add_vertex(a); st.add_vertex(d); st.add_vertex(c)


func _tri_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2) -> void:
	st.set_uv(uva); st.add_vertex(a)
	st.set_uv(uvb); st.add_vertex(b)
	st.set_uv(uvc); st.add_vertex(c)
