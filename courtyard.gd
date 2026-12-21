extends Node3D

# Procedural torchlit blue-hour stone courtyard arena.
# Call build() after adding this node to the scene tree.
# Leaves x in [-18, 18], z in [-14, 14] completely flat (top y = 0.0) and unobstructed.

const RNG_SEED := 20261221
const HALF_W := 18.0
const HALF_D := 14.0

var _rng := RandomNumberGenerator.new()
var _built := false
var _flames: Array[Dictionary] = []
var _banners: Array[Node3D] = []
var _time := 0.0

var _mat_cobble: ShaderMaterial
var _mat_stone: ShaderMaterial
var _mat_stone_cap: ShaderMaterial
var _mat_medallion: ShaderMaterial
var _mat_iron: StandardMaterial3D
var _mat_wood: StandardMaterial3D
var _mat_gold: StandardMaterial3D
var _mat_coal: StandardMaterial3D
var _mat_banner: StandardMaterial3D
var _mat_tent_blue: StandardMaterial3D
var _mat_tent_cream: StandardMaterial3D
var _mat_pine: StandardMaterial3D
var _mat_trunk: StandardMaterial3D
var _mat_mountain: StandardMaterial3D
var _mat_ground_outer: StandardMaterial3D
var _mat_mortar: ShaderMaterial
var _mat_mortar_rim: StandardMaterial3D

var _st_walls: SurfaceTool
var _st_caps: SurfaceTool
var _cobble_xforms: Array[Transform3D] = []
var _cobble_colors: Array[Color] = []


func build() -> void:
	if _built:
		return
	_built = true
	_rng.seed = RNG_SEED

	_init_materials()
	_st_walls = SurfaceTool.new()
	_st_walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st_caps = SurfaceTool.new()
	_st_caps.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_environment()
	_build_ground_and_cobbles()
	_build_walls_and_gates()
	_flush_stone_batches()
	_build_banners()
	_build_braziers()
	_build_camp_props()
	_build_surroundings()
	set_process(true)


func _process(delta: float) -> void:
	_time += delta
	for f in _flames:
		var t: float = _time * f.speed + f.phase
		var flicker: float = (
			0.88
			+ 0.09 * sin(t * 7.3)
			+ 0.06 * sin(t * 13.7 + 1.1)
			+ 0.04 * cos(t * 21.1 + 2.4)
		)
		var core: Node3D = f.core
		var mid: Node3D = f.mid
		var outer: Node3D = f.outer
		core.scale = Vector3(1.0 + 0.08 * sin(t * 9.0), flicker * 1.05, 1.0 + 0.08 * cos(t * 8.1))
		mid.scale = Vector3(1.0 + 0.1 * cos(t * 6.5), 0.94 + 0.14 * sin(t * 8.9 + 0.7), 1.0 + 0.1 * sin(t * 7.2))
		outer.scale = Vector3(1.0 + 0.12 * sin(t * 5.2 + 1.3), 0.92 + 0.18 * cos(t * 6.7), 1.0 + 0.12 * cos(t * 5.8))
		outer.rotation.y = sin(t * 3.1) * 0.22
		if f.light != null:
			var light: OmniLight3D = f.light
			light.light_energy = f.base_energy * (0.93 + 0.07 * sin(t * 11.4) + 0.05 * sin(t * 19.3))

	for i in _banners.size():
		var b: Node3D = _banners[i]
		b.rotation.x = sin(_time * 1.35 + i * 1.17) * 0.032 + 0.015


# ---------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------

func _init_materials() -> void:
	# Weathered blue-hour slate cobble shader: restrained neutral slate palette,
	# softened seams, organic granite grain, micro-normal relief for grazing torchlight,
	# analytic wall/pier base grounding, and sparse outer-perimeter moss.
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
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm2(vec2 p) {
	float v = noise2(p) * 0.56;
	v += noise2(p * 2.13 + vec2(5.7, 1.9)) * 0.29;
	v += noise2(p * 4.71 + vec2(2.3, 8.1)) * 0.15;
	return v;
}

float wall_proximity(vec2 wp) {
	// Analytic distance to inner wall faces & bastion corners (no extra geometry/SSAO needed)
	float d_north = wp.y - (-14.7);
	float d_west = wp.x - (-18.8);
	float d_east = 18.8 - wp.x;
	float d_south = 14.2 - wp.y;
	float near_n = (1.0 - smoothstep(0.0, 2.8, max(d_north, 0.0))) * (1.0 - smoothstep(2.8, 5.2, max(0.0, 3.8 - abs(wp.x))) * 0.72);
	float near_w = (1.0 - smoothstep(0.0, 2.5, max(d_west, 0.0))) * smoothstep(-16.0, -13.0, wp.y);
	float near_e = (1.0 - smoothstep(0.0, 2.5, max(d_east, 0.0))) * smoothstep(-16.0, -13.0, wp.y);
	float near_s = (1.0 - smoothstep(0.0, 1.8, max(d_south, 0.0))) * 0.45;
	// Flanking north buttress & gatehouse pier footprints
	float pier_g_l = 1.0 - smoothstep(0.2, 2.1, length(wp - vec2(-4.8, -14.2)));
	float pier_g_r = 1.0 - smoothstep(0.2, 2.1, length(wp - vec2(4.8, -14.2)));
	float pier_b_l = 1.0 - smoothstep(0.2, 2.2, length(wp - vec2(-11.8, -13.8)));
	float pier_b_r = 1.0 - smoothstep(0.2, 2.2, length(wp - vec2(11.8, -13.8)));
	float pier_e_m = 1.0 - smoothstep(0.2, 2.2, length(wp - vec2(18.0, -8.2)));
	float pier_e_s = 1.0 - smoothstep(0.2, 2.2, length(wp - vec2(18.0, -1.2)));
	float pier_w_m = 1.0 - smoothstep(0.2, 2.2, length(wp - vec2(-18.0, -7.3)));
	float prox = max(max(near_n, near_w), max(near_e, near_s));
	prox = max(prox, max(max(pier_g_l, pier_g_r), max(pier_b_l, pier_b_r)));
	prox = max(prox, max(max(pier_e_m, pier_e_s), pier_w_m));
	return clamp(prox, 0.0, 1.0);
}

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	// Convert MultiMesh sRGB instance color to linear explicitly in GL Compatibility.
	v_inst_col = srgb_to_linear(COLOR.rgb);
	v_local_pos = VERTEX;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	float macro = fbm2(wp * 0.21 + vec2(3.7, 1.4));
	float patch_var = noise2(wp * 0.65 + vec2(9.1, 4.3));
	float g_fine = fbm2(wp * 4.8);
	float g_micro = noise2(wp * 15.5 + vec2(1.3, 6.8));
	float grain = (g_fine * 0.62 + g_micro * 0.38) - 0.5;

	// Subtle cool-to-neutral mineral variation across courtyard floor
	float warm_patch = smoothstep(0.38, 0.72, noise2(wp * 0.16 + vec2(11.4, 2.6)));
	vec3 mineral = mix(vec3(0.95, 0.99, 1.04), vec3(1.04, 1.01, 0.96), warm_patch);
	vec3 col = v_inst_col * mineral;

	// Organic weathering grain and gentle macro dusty pools (slightly worn center, calm edges)
	float center_wear = 1.0 - smoothstep(4.0, 18.0, length(wp * vec2(0.85, 1.05)));
	col *= (0.95 + grain * 0.16);
	col *= mix(0.89, 1.11, macro);
	col *= mix(0.96, 1.05, patch_var);
	col *= mix(0.94, 1.05, center_wear);

	// Soft recessed mortar shading ONLY on sloped bevel/skirt (no harsh dark gridlines)
	float skirt_ao = smoothstep(-0.065, -0.002, v_local_pos.y);
	float lip = max(abs(v_local_pos.x), abs(v_local_pos.z));
	float bevel_zone = smoothstep(0.435, 0.496, lip);
	// Subtle weathered chamfer edge polish catching moonlight & torchlight
	float edge_wear = smoothstep(0.415, 0.448, lip) * (1.0 - smoothstep(0.448, 0.484, lip));
	col *= mix(0.86, 1.0, skirt_ao);
	col *= mix(1.0, 0.92, bevel_zone);
	col *= 1.0 + edge_wear * (0.06 + 0.05 * g_micro);

	// Subtle wall & pier grounding AO
	float prox = wall_proximity(wp);
	col *= mix(1.0, 0.72, prox * 0.78);

	// Occasional restrained olive-sage moss tucked only into outer perimeter seams near walls/corners
	float outer_mask = smoothstep(0.16, 0.68, prox);
	float seam_mask = smoothstep(0.38, 0.485, lip);
	float moss_n = fbm2(wp * 0.72 + vec2(4.1, 7.9));
	float moss_detail = noise2(wp * 5.2 + vec2(2.0, 3.3));
	float moss = smoothstep(0.44, 0.68, moss_n * 0.72 + moss_detail * 0.28) * outer_mask * mix(0.28, 1.0, seam_mask);
	vec3 moss_col = mix(vec3(0.092, 0.150, 0.046), vec3(0.150, 0.222, 0.066), moss_detail);
	col = mix(col, moss_col, moss * 0.80);

	// Analytic micro-normal relief in view space so grazing torchlight brings out slate texture
	float h0 = g_fine;
	float hx = fbm2((wp + vec2(0.06, 0.0)) * 4.8);
	float hz = fbm2((wp + vec2(0.0, 0.06)) * 4.8);
	vec3 world_n = normalize(vec3((h0 - hx) * 1.45, 1.0, (h0 - hz) * 1.45));
	// Blend micro-normal gently with mesh bevel normal so chamfer reflections remain crisp
	vec3 view_bump = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, view_bump, 0.28 * (1.0 - bevel_zone)));

	ALBEDO = col;
	ROUGHNESS = clamp(0.80 - grain * 0.15 - edge_wear * 0.11 - center_wear * 0.05 + moss * 0.14, 0.46, 0.93);
	SPECULAR = 0.30;
	METALLIC = 0.02;
}
"""
	_mat_cobble = ShaderMaterial.new()
	_mat_cobble.shader = cobble_shader

	# Mortar bed shader: softened weathered slate-grit slightly darker than stones
	# (never black cracks!), subtle grounding AO near walls, and sparse moss in outer seams.
	var mortar_shader := Shader.new()
	mortar_shader.code = """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	float grit = noise2(wp * 8.5) * 0.55 + noise2(wp * 2.1) * 0.45;
	// Linear space ~64-74% of cobble top brightness so joints feel soft and dusty
	vec3 col = mix(vec3(0.112, 0.122, 0.140), vec3(0.155, 0.168, 0.190), grit);
	// Grounding AO & sparse moss tint tucked into outer perimeter grout
	float d_edge = max(
		1.0 - smoothstep(0.0, 3.2, max(wp.y + 14.7, 0.0)),
		max(1.0 - smoothstep(0.0, 2.8, max(wp.x + 18.8, 0.0)), 1.0 - smoothstep(0.0, 2.8, max(18.8 - wp.x, 0.0)))
	);
	col *= mix(1.0, 0.72, d_edge * 0.72);
	float moss = smoothstep(0.38, 0.65, noise2(wp * 0.82 + vec2(3.3, 6.1))) * d_edge;
	col = mix(col, vec3(0.098, 0.162, 0.050), moss * 0.84);
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.10;
}
"""
	_mat_mortar = ShaderMaterial.new()
	_mat_mortar.shader = mortar_shader

	_mat_mortar_rim = StandardMaterial3D.new()
	_mat_mortar_rim.albedo_color = Color("262b35")
	_mat_mortar_rim.roughness = 0.90

	# Weathered ashlar slate shader shared by walls, piers, bastions, gate, curbs & caps.
	# World-space grain prevents UV stretching; UV carries block-face perimeter for soft seams;
	# UV2.x marks chamfered bevel strips; UV2.y marks upward-facing surfaces.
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
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	return mix(
		mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
		f.z
	);
}

float fbm3(vec3 p) {
	float v = noise3(p) * 0.56;
	v += noise3(p * 2.15 + vec3(3.1, 1.7, 4.9)) * 0.29;
	v += noise3(p * 4.55 + vec3(7.3, 2.5, 1.1)) * 0.15;
	return v;
}

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	// Convert vertex sRGB color to linear explicitly in GL Compatibility.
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

	// Triplanar-style world-space slate grain + faint horizontal bedding strata
	float macro = fbm3(wp * 0.42 + vec3(2.3, 0.7, 5.1));
	float strata = noise3(vec3(wp.x * 0.65 + wp.z * 0.65, wp.y * 2.6, 1.9));
	float grain = fbm3(wp * 3.4);
	float micro = noise3(wp * 11.2);

	vec3 col = v_col;
	// Subtle neutral-to-cool mineral mottling
	float warm_drift = smoothstep(0.35, 0.72, noise3(wp * 0.28 + vec3(8.0, 2.0, 3.0)));
	col *= mix(vec3(0.95, 0.98, 1.03), vec3(1.05, 1.01, 0.96), warm_drift);
	col *= mix(0.84, 1.14, macro);
	col *= mix(0.92, 1.06, strata);
	col *= 0.91 + (grain * 0.65 + micro * 0.35) * 0.20;

	// Gentle mortar-edge softness right along each block face perimeter (not harsh black lines)
	float edge_d = min(min(v_face_uv.x, 1.0 - v_face_uv.x), min(v_face_uv.y, 1.0 - v_face_uv.y));
	float seam_ao = mix(smoothstep(0.0, 0.13, edge_d), 1.0, is_bevel);
	col *= mix(0.86, 1.0, seam_ao);

	// Crisp worn architectural chamfer edge highlight catching moonlight & torchlight
	float wear_n = smoothstep(0.35, 0.78, grain * 0.6 + micro * 0.4);
	col *= 1.0 + is_bevel * (0.11 + 0.09 * wear_n);

	// Subtle horizontal weathering darkening where walls meet the courtyard floor
	float base_ao = smoothstep(-0.02, 1.25, wp.y);
	col *= mix(0.72, 1.0, base_ao);

	// Subtle upward-facing ledge weathering (slightly lighter moonlit dust on caps/merlon tops)
	float top_dust = clamp(max(is_top, smoothstep(0.68, 0.98, v_world_nrm.y)), 0.0, 1.0);
	col *= 1.0 + top_dust * 0.06 * smoothstep(0.25, 0.85, macro);

	// Occasional restrained moss clinging to damp base crevices & rare horizontal ledges
	float base_damp = (1.0 - smoothstep(0.0, 1.15, wp.y)) * (1.0 - wn.y * 0.20);
	float ledge_damp = top_dust * smoothstep(0.4, 3.8, wp.y) * 0.52;
	float moss_patch = fbm3(wp * 0.66 + vec3(4.5, 1.2, 8.7));
	float moss_fine = noise3(wp * 5.0 + vec3(1.1, 3.4, 2.7));
	float moss_mask = smoothstep(0.44, 0.68, moss_patch * 0.72 + moss_fine * 0.28);
	float moss = clamp(moss_mask * (base_damp * 1.0 + ledge_damp * 0.88), 0.0, 1.0);
	vec3 moss_col = mix(vec3(0.092, 0.150, 0.046), vec3(0.152, 0.224, 0.068), moss_fine);
	col = mix(col, moss_col, moss * 0.82);

	// Subtle analytic chiseled stone micro-bump for grazing torchlight
	vec3 eps_x = vec3(0.07, 0.0, 0.0);
	vec3 eps_y = vec3(0.0, 0.07, 0.0);
	vec3 eps_z = vec3(0.0, 0.0, 0.07);
	float h0 = grain;
	vec3 grad = vec3(
		h0 - fbm3((wp + eps_x) * 3.4),
		h0 - fbm3((wp + eps_y) * 3.4),
		h0 - fbm3((wp + eps_z) * 3.4)
	);
	vec3 bumped_w = normalize(v_world_nrm + grad * 0.55);
	vec3 bumped_v = normalize((VIEW_MATRIX * vec4(bumped_w, 0.0)).xyz);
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

	# Carved weathered slate shader for flush center rosette medallion
	var medallion_shader := Shader.new()
	medallion_shader.code = """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world_pos.xz;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float grain = noise2(p * 5.2) * 0.62 + noise2(p * 16.0) * 0.38;
	float macro = noise2(p * 0.8 + vec2(3.1, 1.4));

	// Concentric carved slate bands & faint compass rays flush with floor
	float outer_ring = smoothstep(0.90, 0.95, r);
	float mid_groove = 1.0 - smoothstep(0.0, 0.042, abs(r - 0.60));
	float inner_groove = 1.0 - smoothstep(0.0, 0.030, abs(r - 0.33));
	float spokes = (1.0 - smoothstep(0.0, 0.055, abs(sin(ang * 4.0)))) * smoothstep(0.32, 0.36, r) * (1.0 - smoothstep(0.56, 0.60, r));

	vec3 base_col = mix(vec3(0.185, 0.200, 0.228), vec3(0.225, 0.242, 0.272), macro);
	base_col *= (0.92 + grain * 0.16);
	// Soft recessed carvings
	float groove = max(max(mid_groove, inner_groove), spokes * 0.55);
	base_col *= mix(1.0, 0.78, groove);
	base_col *= mix(1.0, 0.85, outer_ring);
	// Subtle worn inner boss
	base_col += vec3(0.022, 0.024, 0.028) * (1.0 - smoothstep(0.0, 0.32, r));

	ALBEDO = base_col;
	ROUGHNESS = clamp(0.76 - grain * 0.14 + groove * 0.14, 0.48, 0.90);
	SPECULAR = 0.30;
	METALLIC = 0.03;
}
"""
	_mat_medallion = ShaderMaterial.new()
	_mat_medallion.shader = medallion_shader

	_mat_iron = StandardMaterial3D.new()
	_mat_iron.albedo_color = Color("242933")
	_mat_iron.metallic = 0.78
	_mat_iron.roughness = 0.44

	_mat_wood = StandardMaterial3D.new()
	_mat_wood.albedo_color = Color("5c412d")
	_mat_wood.roughness = 0.86

	_mat_gold = StandardMaterial3D.new()
	_mat_gold.albedo_color = Color("d8a948")
	_mat_gold.metallic = 0.82
	_mat_gold.roughness = 0.34

	_mat_coal = StandardMaterial3D.new()
	_mat_coal.albedo_color = Color("2a130b")
	_mat_coal.emission_enabled = true
	_mat_coal.emission = Color("ff5c14")
	_mat_coal.emission_energy_multiplier = 2.6
	_mat_coal.roughness = 0.9

	_mat_banner = _create_banner_material()

	_mat_tent_blue = StandardMaterial3D.new()
	_mat_tent_blue.albedo_color = Color("1f4280")
	_mat_tent_blue.roughness = 0.86

	_mat_tent_cream = StandardMaterial3D.new()
	_mat_tent_cream.albedo_color = Color("969189")
	_mat_tent_cream.roughness = 0.90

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
	_mat_ground_outer.albedo_color = Color("1b212d")
	_mat_ground_outer.roughness = 0.95


func _create_banner_material() -> StandardMaterial3D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="256" height="512" viewBox="0 0 256 512">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#19428d"/>
      <stop offset="55%" stop-color="#153879"/>
      <stop offset="100%" stop-color="#0d2554"/>
    </linearGradient>
    <linearGradient id="gold" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#ffe18c"/>
      <stop offset="50%" stop-color="#e5b044"/>
      <stop offset="100%" stop-color="#b87e20"/>
    </linearGradient>
  </defs>
  <rect x="0" y="0" width="256" height="512" fill="url(#bg)"/>
  <rect x="14" y="10" width="228" height="492" fill="none" stroke="url(#gold)" stroke-width="10"/>
  <rect x="28" y="24" width="200" height="464" fill="none" stroke="#c89a3b" stroke-width="2.5" opacity="0.75"/>
  <g transform="translate(128,195)" fill="url(#gold)">
    <polygon points="0,-96 15,-28 74,-52 30,-8 92,0 30,8 74,52 15,28 0,96 -15,28 -74,52 -30,8 -92,0 -30,-8 -74,-52 -15,-28"/>
    <circle cx="0" cy="0" r="32" fill="#153879" stroke="url(#gold)" stroke-width="7"/>
    <polygon points="0,-20 7,-6 22,0 7,6 0,20 -7,6 -22,0 -7,-6" fill="url(#gold)"/>
  </g>
  <g transform="translate(128,365)" fill="url(#gold)" opacity="0.9">
    <polygon points="0,-26 8,-7 26,0 8,7 0,26 -8,7 -26,0 -8,-7"/>
    <circle cx="-58" cy="0" r="5"/>
    <circle cx="58" cy="0" r="5"/>
    <rect x="-46" y="-2" width="18" height="4"/>
    <rect x="28" y="-2" width="18" height="4"/>
  </g>
</svg>"""
	var img := Image.new()
	img.load_svg_from_string(svg, 1.0)
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.72
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


# ---------------------------------------------------------------------------
# Environment & Moonlight
# ---------------------------------------------------------------------------

func _build_environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("0c1526")
	sky_mat.sky_horizon_color = Color("1f2c42")
	sky_mat.ground_bottom_color = Color("0e1420")
	sky_mat.ground_horizon_color = Color("1b2638")
	sky_mat.sky_curve = 0.16
	sky_mat.ground_curve = 0.12
	sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("5a6c8a")
	env.ambient_light_energy = 0.78
	env.ambient_light_sky_contribution = 0.26

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08

	env.glow_enabled = true
	env.glow_intensity = 0.52
	env.glow_strength = 0.95
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 0.92

	env.fog_enabled = true
	env.fog_light_color = Color("1a2232")
	env.fog_light_energy = 0.68
	env.fog_density = 0.0078
	env.fog_sky_affect = 0.30

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	# Cool blue-hour directional moonlight angled from NW casting crisp shadows SE
	var moon := DirectionalLight3D.new()
	moon.name = "MoonLight"
	moon.light_color = Color("c2d5f2")
	moon.light_energy = 1.08
	moon.rotation_degrees = Vector3(-44.0, -34.0, 0.0)
	moon.shadow_enabled = true
	moon.shadow_bias = 0.035
	moon.shadow_normal_bias = 1.35
	moon.shadow_blur = 1.35
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.directional_shadow_max_distance = 58.0
	add_child(moon)


# ---------------------------------------------------------------------------
# Concentric Slate Cobblestone Courtyard Floor (top at y = 0.0)
# ---------------------------------------------------------------------------

func _build_ground_and_cobbles() -> void:
	# Wide outer earth/rock apron sloping softly outward behind walls and gates
	var outer_mesh := PlaneMesh.new()
	outer_mesh.size = Vector2(180.0, 160.0)
	var outer := MeshInstance3D.new()
	outer.name = "OuterGround"
	outer.mesh = outer_mesh
	outer.material_override = _mat_ground_outer
	outer.position = Vector3(0.0, -0.09, -12.0)
	add_child(outer)

	# Recessed weathered mortar slab underneath the entire courtyard and gate roads
	var mortar_mesh := BoxMesh.new()
	mortar_mesh.size = Vector3(58.0, 0.14, 52.0)
	var mortar := MeshInstance3D.new()
	mortar.name = "MortarBed"
	mortar.mesh = mortar_mesh
	mortar.material_override = _mat_mortar
	mortar.position = Vector3(0.0, -0.085, -4.0)
	mortar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mortar)

	# Central carved flush weathered slate rosette medallion (top flush at y = 0.0)
	var hub := MeshInstance3D.new()
	hub.name = "CenterMedallion"
	hub.mesh = _make_chamfered_disc_mesh(1.02, 0.07, 24)
	hub.material_override = _mat_medallion
	hub.position = Vector3(0.0, -0.035, 0.0)
	hub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hub)

	# Generate concentric cobblestone rings radiating out from (0, 0, 0)
	# Neutral weathered blue-grey slate palette (lifted for true linear PBR after sRGB->linear).
	var palette := [
		Color("767d8b"),
		Color("7e8593"),
		Color("6f7684"),
		Color("848b99"),
		Color("737a87"),
		Color("7b828f"),
		Color("6b7280"),
	]
	var accent_palette := [
		Color("808795"),
		Color("868d9b"),
		Color("79808e"),
	]

	var inner_edge := 1.01
	var ring_idx := 0
	var max_r := 28.5
	while inner_edge <= max_r:
		var is_accent_ring := (ring_idx == 2 or ring_idx == 7 or ring_idx == 14 or ring_idx == 22)
		var dr := 0.68 if is_accent_ring else 0.62
		var r := inner_edge + dr * 0.5
		var target_len := 0.72 if is_accent_ring else (0.50 if ring_idx == 0 else (0.58 if ring_idx == 1 else 0.69))
		var circum := TAU * r
		var count := maxi(10, int(round(circum / target_len)))
		var step_a := TAU / float(count)
		var offset_a := (ring_idx % 2) * (step_a * 0.5)

		for i in count:
			var a := offset_a + float(i) * step_a
			var cx := cos(a) * r
			var cz := sin(a) * r

			# Cull stones well outside visible courtyard / roads / arch approaches
			var in_main := absf(cx) <= 23.2 and cz >= -17.2 and cz <= 15.6
			var in_north_road := absf(cx) <= 5.2 and cz >= -27.5 and cz < -17.0
			var in_side_road := absf(cx) <= 28.5 and cz >= -6.5 and cz <= 5.8
			if not (in_main or in_north_road or in_side_road):
				continue

			var arc_len := circum / float(count)
			var w := (arc_len - 0.022) * _rng.randf_range(0.96, 0.998)
			var d := (dr - 0.024) * _rng.randf_range(0.96, 0.998)
			var y_drop := -_rng.randf_range(0.0, 0.004)
			var yaw := -a + PI * 0.5 + _rng.randf_range(-0.016, 0.016)

			var b := Basis().rotated(Vector3.UP, yaw).scaled_local(Vector3(w, 1.0, d))
			_cobble_xforms.append(Transform3D(b, Vector3(cx, y_drop, cz)))

			var base_col: Color
			if is_accent_ring:
				base_col = accent_palette[_rng.randi() % accent_palette.size()]
			else:
				base_col = palette[_rng.randi() % palette.size()]
			var tint := _rng.randf_range(0.94, 1.06)
			var cool_shift := _rng.randf_range(-0.012, 0.012)
			_cobble_colors.append(Color(
				clampf(base_col.r * tint - cool_shift * 0.5, 0.28, 0.88),
				clampf(base_col.g * tint, 0.30, 0.88),
				clampf(base_col.b * tint + cool_shift, 0.32, 0.92)
			))

		inner_edge += dr
		ring_idx += 1

	var cobble_mesh := _make_beveled_cobble_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cobble_mesh
	mm.instance_count = _cobble_xforms.size()
	for i in _cobble_xforms.size():
		mm.set_instance_transform(i, _cobble_xforms[i])
		mm.set_instance_color(i, _cobble_colors[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Cobblestones"
	mmi.multimesh = mm
	mmi.material_override = _mat_cobble
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


# ---------------------------------------------------------------------------
# Crenellated Walls, Corner Bastions, North Gate Arch & Low South Curb
# ---------------------------------------------------------------------------

func _build_walls_and_gates() -> void:
	# North wall left and right wings (inner face at z = -14.7, strictly outside z = -14)
	_build_wall_run(Vector3(-19.0, 0.0, -15.7), Vector3(-5.8, 0.0, -15.7), 3.3, 2.0, true, 0.0)
	_build_wall_run(Vector3(5.8, 0.0, -15.7), Vector3(19.0, 0.0, -15.7), 3.3, 2.0, true, 0.0)

	# Buttresses flanking north wall
	_build_pier(Vector3(-11.8, 0.0, -15.1), Vector3(1.9, 3.85, 2.6), true)
	_build_pier(Vector3(11.8, 0.0, -15.1), Vector3(1.9, 3.85, 2.6), true)

	# Central Grand North Gate Arch (opening x: -3.6..3.6, clear height 4.15m)
	_build_gate_arch(Vector3(0.0, 0.0, -15.65), 7.2, 4.1, 2.5, 0.0)

	# Corner Bastion Towers framing the north horizon
	_build_bastion_tower(Vector3(-20.4, 0.0, -15.6), Vector3(5.0, 5.2, 5.0))
	_build_bastion_tower(Vector3(20.4, 0.0, -15.6), Vector3(5.0, 5.2, 5.0))

	# West wall: north wing + open side entry/alcove (for tent & mob entry) + low stepped south wing
	_build_wall_run(Vector3(-19.8, 0.0, -13.1), Vector3(-19.8, 0.0, -7.8), 3.2, 2.0, true, 0.0)
	_build_pier(Vector3(-19.3, 0.0, -7.3), Vector3(2.5, 3.55, 2.1), true)

	# West south-side stepped low wall framing foreground corner without occluding interior
	_build_pier(Vector3(-19.3, 0.0, 3.6), Vector3(2.4, 2.2, 2.0), true)
	_build_wall_run(Vector3(-19.7, 0.0, 4.6), Vector3(-19.7, 0.0, 8.6), 1.35, 1.85, true, 0.0)
	_build_pier(Vector3(-19.2, 0.0, 9.5), Vector3(2.2, 0.92, 2.0), false)

	# East wall: dramatic long crenellated wall (matching 2.png right-hand wall) + wide east entry
	_build_wall_run(Vector3(19.8, 0.0, -13.1), Vector3(19.8, 0.0, -2.0), 3.25, 2.05, true, 0.0)
	_build_pier(Vector3(19.2, 0.0, -8.2), Vector3(2.4, 3.7, 2.0), true)
	_build_pier(Vector3(19.2, 0.0, -1.2), Vector3(2.55, 3.45, 2.2), true)

	# East south-side low stepped wall framing bottom-right corner
	_build_pier(Vector3(19.2, 0.0, 5.2), Vector3(2.3, 1.9, 1.9), true)
	_build_wall_run(Vector3(19.6, 0.0, 6.2), Vector3(19.6, 0.0, 9.6), 1.15, 1.85, false, 0.0)
	_build_pier(Vector3(19.1, 0.0, 10.4), Vector3(2.1, 0.85, 1.9), false)

	# Low non-occluding south border curb along z = +14.6 (max height <= 0.38m)
	_build_low_curb(Vector3(-18.2, 0.0, 14.55), Vector3(18.2, 0.0, 14.55), 0.34, 0.85)
	_build_low_curb(Vector3(-18.6, 0.0, 10.4), Vector3(-18.6, 0.0, 14.55), 0.34, 0.85)
	_build_low_curb(Vector3(18.6, 0.0, 10.8), Vector3(18.6, 0.0, 14.55), 0.34, 0.85)


func _build_wall_run(p0: Vector3, p1: Vector3, height: float, thickness: float, crenellated: bool, _unused: float) -> void:
	var diff := p1 - p0
	var length := diff.length()
	if length < 0.2:
		return
	var dir := diff / length
	var yaw := atan2(dir.x, dir.z) - PI * 0.5
	var course_h := 0.56
	var courses := maxi(1, int(round(height / course_h)))
	var real_ch := height / float(courses)
	var block_len := 1.12

	for c in courses:
		var y := (float(c) + 0.5) * real_ch
		var stagger := 0.5 * block_len if (c % 2 == 1) else 0.0
		var s := -stagger
		while s < length:
			var s0 := maxf(0.0, s)
			var s1 := minf(length, s + block_len)
			var seg := s1 - s0
			if seg > 0.22:
				var center := p0 + dir * ((s0 + s1) * 0.5) + Vector3(0.0, y, 0.0)
				_add_block(center, Vector3(seg - 0.035, real_ch - 0.035, thickness), yaw, false)
			s += block_len

	# Wall top walkway coping slab
	var cap_center := (p0 + p1) * 0.5 + Vector3(0.0, height + 0.09, 0.0)
	_add_block(cap_center, Vector3(length + 0.08, 0.18, thickness + 0.24), yaw, true)

	if not crenellated:
		return

	# Crenellated merlons along outer edge + inner low lip
	var merlon_w := 1.05
	var gap_w := 0.72
	var pitch := merlon_w + gap_w
	var normal := Vector3(-dir.z, 0.0, dir.x)
	# Ensure merlons sit toward the outer side facing away from origin
	if normal.dot((p0 + p1) * 0.5) < 0.0:
		normal = -normal
	var m_offset := normal * (thickness * 0.27)
	var m_pos := 0.45
	while m_pos + merlon_w * 0.5 <= length - 0.2:
		var mc := p0 + dir * m_pos + m_offset
		_add_block(mc + Vector3(0.0, height + 0.48, 0.0), Vector3(merlon_w, 0.68, thickness * 0.46), yaw, false)
		_add_block(mc + Vector3(0.0, height + 0.90, 0.0), Vector3(merlon_w + 0.16, 0.18, thickness * 0.58), yaw, true)
		m_pos += pitch


func _build_pier(pos: Vector3, size: Vector3, merlons: bool) -> void:
	# Base plinth
	_add_block(pos + Vector3(0.0, 0.22, 0.0), Vector3(size.x + 0.28, 0.44, size.z + 0.28), 0.0, true)
	# Ashlar coursed body
	var body_h := maxf(0.4, size.y - 0.44)
	var courses := maxi(1, int(round(body_h / 0.58)))
	var ch := body_h / float(courses)
	for c in courses:
		var y := 0.44 + (float(c) + 0.5) * ch
		var inset := 0.03 if (c % 2 == 1) else 0.0
		_add_block(pos + Vector3(0.0, y, 0.0), Vector3(size.x - inset, ch - 0.035, size.z - inset), 0.0, false)
	# Cornice coping top
	_add_block(pos + Vector3(0.0, size.y + 0.10, 0.0), Vector3(size.x + 0.28, 0.22, size.z + 0.28), 0.0, true)

	if not merlons:
		return

	# Corner mini-merlons crowning the pier
	var ox := size.x * 0.31
	var oz := size.z * 0.31
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var mc := pos + Vector3(sx * ox, size.y + 0.46, sz * oz)
			_add_block(mc, Vector3(0.68, 0.56, 0.68), 0.0, false)
			_add_block(mc + Vector3(0.0, 0.35, 0.0), Vector3(0.78, 0.15, 0.78), 0.0, true)


func _build_bastion_tower(pos: Vector3, size: Vector3) -> void:
	# Stepped batter plinth
	_add_block(pos + Vector3(0.0, 0.36, 0.0), Vector3(size.x + 0.65, 0.72, size.z + 0.65), 0.0, true)
	# Coursed stone shaft
	var shaft_h := size.y - 0.72
	var courses := maxi(4, int(round(shaft_h / 0.62)))
	var ch := shaft_h / float(courses)
	for c in courses:
		var y := 0.72 + (float(c) + 0.5) * ch
		var taper := float(c) * 0.025
		_add_block(pos + Vector3(0.0, y, 0.0), Vector3(size.x - taper, ch - 0.04, size.z - taper), 0.0, false)

	# Overhanging cornice & parapet deck
	_add_block(pos + Vector3(0.0, size.y + 0.16, 0.0), Vector3(size.x + 0.55, 0.34, size.z + 0.55), 0.0, true)
	# Perimeter crenellations around bastion roof
	for i in range(-1, 2):
		for side in [-1.0, 1.0]:
			var off_a := float(i) * 1.65
			var pz := pos + Vector3(off_a, size.y + 0.68, side * (size.z * 0.44))
			_add_block(pz, Vector3(1.02, 0.78, 0.72), 0.0, false)
			_add_block(pz + Vector3(0.0, 0.47, 0.0), Vector3(1.14, 0.16, 0.84), 0.0, true)
			if i == 0:
				var px := pos + Vector3(side * (size.x * 0.44), size.y + 0.68, off_a)
				_add_block(px, Vector3(0.72, 0.78, 1.02), 0.0, false)
				_add_block(px + Vector3(0.0, 0.47, 0.0), Vector3(0.84, 0.16, 1.14), 0.0, true)

	# Dark recessed roof floor
	var roof := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(size.x - 0.6, 0.18, size.z - 0.6)
	roof.mesh = rm
	roof.material_override = _mat_mortar_rim
	roof.position = pos + Vector3(0.0, size.y + 0.3, 0.0)
	add_child(roof)

	# Subtle corner brazier crowning each bastion tower (emissive glow, no extra OmniLight slot)
	_create_brazier(pos + Vector3(0.0, size.y + 0.36, 0.0), false, 0.95)


func _build_gate_arch(center: Vector3, open_w: float, spring_y: float, depth: float, yaw: float) -> void:
	var half_open := open_w * 0.5
	var pier_w := 2.4
	var pier_h := spring_y + 1.85

	# Flanking stout gatehouse piers
	_build_pier(center + Vector3(-(half_open + pier_w * 0.5), 0.0, 0.0), Vector3(pier_w, pier_h, depth + 0.7), true)
	_build_pier(center + Vector3((half_open + pier_w * 0.5), 0.0, 0.0), Vector3(pier_w, pier_h, depth + 0.7), true)

	# Radial stone voussoir arch spanning the gate opening
	var arch_r := half_open
	var arch_cy := 2.25
	var segs := 15
	for i in segs:
		var t := float(i) / float(segs - 1)
		var ang: float = lerpf(0.14, PI - 0.14, t)
		var is_keystone := (i == segs / 2)
		var vx := cos(ang) * (arch_r + 0.18)
		var vy := arch_cy + sin(ang) * (arch_r * 0.68 + 0.18)
		var block_h := 1.05 if is_keystone else 0.78
		var block_w := 0.88 if is_keystone else 0.74
		var b_pos := center + Vector3(vx, vy, 0.0)
		var rot := Basis().rotated(Vector3.UP, yaw).rotated(Vector3.BACK, ang - PI * 0.5)
		var v_size := Vector3(block_w, block_h, depth + (0.28 if is_keystone else 0.08))
		if is_keystone:
			_append_chamfered_block(_st_caps, b_pos, v_size, rot, Color("777c86"), 0.042)
		else:
			_append_chamfered_block(_st_walls, b_pos, v_size, rot, _pick_stone_color(false), 0.032)

	# Spandrel wall masonry above the arch curve up to parapet deck
	var deck_y := spring_y + 1.15
	for col in range(-5, 6):
		var sx := float(col) * 0.82
		var norm_x := clampf(sx / (arch_r + 0.25), -1.0, 1.0)
		var arch_top := arch_cy + sqrt(maxf(0.0, 1.0 - norm_x * norm_x)) * (arch_r * 0.68 + 0.55)
		if deck_y > arch_top + 0.15:
			var fill_h := deck_y - arch_top
			_add_block(center + Vector3(sx, arch_top + fill_h * 0.5, 0.0), Vector3(0.79, fill_h - 0.02, depth - 0.08), yaw, false)

	# Upper lintel walkway cornice + gate crenellations
	_add_block(center + Vector3(0.0, deck_y + 0.12, 0.0), Vector3(open_w + 1.0, 0.24, depth + 0.36), yaw, true)
	for mx in [-2.6, -0.85, 0.85, 2.6]:
		_add_block(center + Vector3(mx, deck_y + 0.62, -depth * 0.25), Vector3(1.02, 0.78, 0.88), yaw, false)
		_add_block(center + Vector3(mx, deck_y + 1.08, -depth * 0.25), Vector3(1.16, 0.16, 0.98), yaw, true)

	# Raised wrought-iron portcullis tips tucked high inside arch so entry is completely clear
	var bar_y := arch_cy + arch_r * 0.52
	var bar_mesh := CylinderMesh.new()
	bar_mesh.top_radius = 0.055
	bar_mesh.bottom_radius = 0.055
	bar_mesh.height = 1.15
	for bi in range(-4, 5):
		var bx := float(bi) * 0.68
		var bar := MeshInstance3D.new()
		bar.mesh = bar_mesh
		bar.material_override = _mat_iron
		bar.position = center + Vector3(bx, bar_y, -0.15)
		add_child(bar)
	var cross_mesh := BoxMesh.new()
	cross_mesh.size = Vector3(6.2, 0.12, 0.12)
	var cross := MeshInstance3D.new()
	cross.mesh = cross_mesh
	cross.material_override = _mat_iron
	cross.position = center + Vector3(0.0, bar_y - 0.22, -0.15)
	add_child(cross)


func _build_low_curb(p0: Vector3, p1: Vector3, height: float, width: float) -> void:
	var diff := p1 - p0
	var length := diff.length()
	var dir := diff / length
	var yaw := atan2(dir.x, dir.z) - PI * 0.5
	var seg_len := 1.45
	var s := 0.0
	while s < length:
		var s1 := minf(length, s + seg_len)
		var seg := s1 - s
		var pos := p0 + dir * ((s + s1) * 0.5) + Vector3(0.0, height * 0.5, 0.0)
		_add_block(pos, Vector3(seg - 0.04, height, width), yaw, true)
		s += seg_len


func _add_block(pos: Vector3, size: Vector3, yaw: float, is_cap: bool) -> void:
	var rot := Basis().rotated(Vector3.UP, yaw)
	if is_cap:
		_append_chamfered_block(_st_caps, pos, size, rot, _pick_stone_color(true), 0.042)
	else:
		_append_chamfered_block(_st_walls, pos, size, rot, _pick_stone_color(false), 0.032)


func _pick_stone_color(is_cap: bool) -> Color:
	var base: Array[Color]
	if is_cap:
		base = [Color("888e9b"), Color("9197a4"), Color("7f8592"), Color("969ca8")]
	else:
		base = [Color("787f8c"), Color("818895"), Color("717885"), Color("868c98"), Color("7b808b")]
	var c := base[_rng.randi() % base.size()]
	var v := _rng.randf_range(0.94, 1.07)
	return Color(clampf(c.r * v, 0.28, 0.88), clampf(c.g * v, 0.30, 0.88), clampf(c.b * v, 0.32, 0.90))


func _flush_stone_batches() -> void:
	_st_walls.generate_normals()
	var walls_mi := MeshInstance3D.new()
	walls_mi.name = "StoneWalls"
	walls_mi.mesh = _st_walls.commit()
	walls_mi.material_override = _mat_stone
	walls_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(walls_mi)

	_st_caps.generate_normals()
	var caps_mi := MeshInstance3D.new()
	caps_mi.name = "StoneCaps"
	caps_mi.mesh = _st_caps.commit()
	caps_mi.material_override = _mat_stone_cap
	caps_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(caps_mi)


# ---------------------------------------------------------------------------
# Royal Blue Banners with Gold Motifs
# ---------------------------------------------------------------------------

func _build_banners() -> void:
	# [position, yaw_deg, scale]
	var placements := [
		# Flanking north gate arch facing +Z into courtyard
		[Vector3(-4.8, 4.95, -13.92), 0.0, 1.15],
		[Vector3(4.8, 4.95, -13.92), 0.0, 1.15],
		# North curtain walls
		[Vector3(-11.8, 3.35, -13.65), 0.0, 0.98],
		[Vector3(11.8, 3.35, -13.65), 0.0, 0.98],
		# East dramatic wall facing courtyard (-X)
		[Vector3(17.92, 3.25, -8.2), -90.0, 1.05],
		[Vector3(17.85, 3.10, -1.2), -90.0, 1.0],
		# West wall pier facing courtyard (+X)
		[Vector3(-17.96, 3.15, -7.3), 90.0, 1.0],
	]
	for p in placements:
		_create_banner(p[0], p[1], p[2])


func _create_banner(pos: Vector3, yaw_deg: float, sc: float) -> void:
	var mount := Node3D.new()
	mount.position = pos
	mount.rotation_degrees.y = yaw_deg
	add_child(mount)

	# Crossbar with gold spherical finials
	var bar := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.055 * sc
	bm.bottom_radius = 0.055 * sc
	bm.height = 1.65 * sc
	bar.mesh = bm
	bar.rotation_degrees.z = 90.0
	bar.material_override = _mat_iron
	mount.add_child(bar)

	var finial_mesh := SphereMesh.new()
	finial_mesh.radius = 0.1 * sc
	finial_mesh.height = 0.2 * sc
	for sx in [-1.0, 1.0]:
		var f := MeshInstance3D.new()
		f.mesh = finial_mesh
		f.position = Vector3(sx * 0.86 * sc, 0.0, 0.0)
		f.material_override = _mat_gold
		mount.add_child(f)

	# Hanging draped cloth mesh with pointed heraldic tail
	var cloth_pivot := Node3D.new()
	mount.add_child(cloth_pivot)

	var cloth := MeshInstance3D.new()
	cloth.mesh = _make_banner_cloth_mesh(1.38 * sc, 2.75 * sc)
	cloth.material_override = _mat_banner
	cloth_pivot.add_child(cloth)
	_banners.append(cloth_pivot)


func _make_banner_cloth_mesh(w: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 10
	var hw := w * 0.5
	for r in rows:
		var v0 := float(r) / float(rows)
		var v1 := float(r + 1) / float(rows)
		var y0 := -v0 * h
		var y1 := -v1 * h
		# Subtle wave drape in +Z
		var z0 := sin(v0 * PI * 1.6) * 0.09 + v0 * 0.06
		var z1 := sin(v1 * PI * 1.6) * 0.09 + v1 * 0.06
		# Swallowtail notch on bottom two rows
		var w0: float = hw * (1.0 if v0 < 0.78 else lerpf(1.0, 0.94, (v0 - 0.78) / 0.22))
		var w1: float = hw * (1.0 if v1 < 0.78 else lerpf(1.0, 0.94, (v1 - 0.78) / 0.22))

		if r == rows - 1:
			# Pointed split tail tip: two side points dipping down, center notch higher
			var mid_y := y0 - (y0 - y1) * 0.35
			var mid_z := (z0 + z1) * 0.5
			var p_tl := Vector3(-w0, y0, z0)
			var p_tm := Vector3(0.0, y0, z0)
			var p_tr := Vector3(w0, y0, z0)
			var p_bl := Vector3(-w1, y1, z1)
			var p_bm := Vector3(0.0, mid_y, mid_z)
			var p_br := Vector3(w1, y1, z1)
			_tri(st, p_tl, p_bl, p_bm, Vector2(0, v0), Vector2(0, 1), Vector2(0.5, 0.88))
			_tri(st, p_tl, p_bm, p_tm, Vector2(0, v0), Vector2(0.5, 0.88), Vector2(0.5, v0))
			_tri(st, p_tm, p_bm, p_br, Vector2(0.5, v0), Vector2(0.5, 0.88), Vector2(1, 1))
			_tri(st, p_tm, p_br, p_tr, Vector2(0.5, v0), Vector2(1, 1), Vector2(1, v0))
		else:
			var a := Vector3(-w0, y0, z0)
			var b := Vector3(w0, y0, z0)
			var c := Vector3(w1, y1, z1)
			var d := Vector3(-w1, y1, z1)
			_tri(st, a, d, c, Vector2(0, v0), Vector2(0, v1), Vector2(1, v1))
			_tri(st, a, c, b, Vector2(0, v0), Vector2(1, v1), Vector2(1, v0))

	st.generate_normals()
	return st.commit()


# ---------------------------------------------------------------------------
# Stone Braziers & Warm Flickering Firelight (8 real OmniLight3Ds for GL Compat)
# ---------------------------------------------------------------------------

func _build_braziers() -> void:
	# [position, light_energy, omni_range, scale]
	# Placed cleanly clear of walls and piers so zero iron bowls clip into masonry.
	var spots := [
		# Flanking north gate arch (outside x = -3.8..3.8 entry, tucked tight to pier faces)
		[Vector3(-4.85, 0.0, -13.32), 9.6, 22.5, 0.96],
		[Vector3(4.85, 0.0, -13.32), 9.6, 22.5, 0.96],
		# Upper NW & NE courtyard corner anchors perched cleanly atop inner wall corners
		[Vector3(-19.4, 3.48, -14.3), 9.8, 22.5, 1.0],
		[Vector3(19.4, 3.48, -14.3), 9.8, 22.5, 1.0],
		# Mid side gate braziers (strictly outside |x| <= 18.0 and clear south of pier faces)
		[Vector3(-18.85, 0.0, -5.05), 10.2, 22.5, 0.98],
		[Vector3(18.85, 0.0, 0.95), 10.2, 22.5, 0.98],
		# Foreground SW & SE braziers perched flush atop low corner plinth pier cornices
		[Vector3(-19.2, 1.13, 9.5), 9.4, 21.5, 0.94],
		[Vector3(19.1, 1.06, 10.4), 9.4, 21.5, 0.94],
	]
	for s in spots:
		_create_brazier(s[0], true, s[3], s[1], s[2])


func _create_brazier(pos: Vector3, with_light: bool, sc: float = 1.0, energy: float = 4.2, omni_range: float = 12.0) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)

	# Carved stone pedestal base + waist + flared bowl cornice
	var plinth := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.62 * sc
	pm.bottom_radius = 0.72 * sc
	pm.height = 0.28 * sc
	pm.radial_segments = 8
	plinth.mesh = pm
	plinth.position = Vector3(0.0, 0.14 * sc, 0.0)
	plinth.material_override = _make_color_material(Color("434954"), 0.88, 0.22)
	root.add_child(plinth)

	var shaft := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.44 * sc
	sm.bottom_radius = 0.50 * sc
	sm.height = 0.85 * sc
	sm.radial_segments = 8
	shaft.mesh = sm
	shaft.position = Vector3(0.0, 0.68 * sc, 0.0)
	shaft.material_override = _make_color_material(Color("4b515d"), 0.88, 0.22)
	root.add_child(shaft)

	var cornice := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.68 * sc
	cm.bottom_radius = 0.44 * sc
	cm.height = 0.26 * sc
	cm.radial_segments = 8
	cornice.mesh = cm
	cornice.position = Vector3(0.0, 1.22 * sc, 0.0)
	cornice.material_override = _make_color_material(Color("565c68"), 0.80, 0.28)
	root.add_child(cornice)

	# Forged iron fire bowl
	var bowl := MeshInstance3D.new()
	var bwm := CylinderMesh.new()
	bwm.top_radius = 0.74 * sc
	bwm.bottom_radius = 0.48 * sc
	bwm.height = 0.38 * sc
	bwm.radial_segments = 10
	bowl.mesh = bwm
	bowl.position = Vector3(0.0, 1.48 * sc, 0.0)
	bowl.material_override = _mat_iron
	root.add_child(bowl)

	# Glowing ember bed
	var coal := MeshInstance3D.new()
	var elm := SphereMesh.new()
	elm.radius = 0.58 * sc
	elm.height = 0.32 * sc
	elm.radial_segments = 10
	elm.rings = 5
	coal.mesh = elm
	coal.position = Vector3(0.0, 1.62 * sc, 0.0)
	coal.material_override = _mat_coal
	root.add_child(coal)

	# Layered stylized flame cones (inner white-gold, mid amber, outer fiery orange)
	var flame_root := Node3D.new()
	flame_root.position = Vector3(0.0, 1.68 * sc, 0.0)
	root.add_child(flame_root)

	var outer := _make_flame_cluster(0.56 * sc, 1.28 * sc, Color("ff520e"), 3.2, 4)
	var mid := _make_flame_cluster(0.40 * sc, 0.98 * sc, Color("ffa928"), 4.6, 3)
	mid.position.y = 0.04 * sc
	var core := _make_flame_cluster(0.24 * sc, 0.62 * sc, Color("fff6c9"), 6.4, 2)
	core.position.y = 0.06 * sc
	flame_root.add_child(outer)
	flame_root.add_child(mid)
	flame_root.add_child(core)

	# Soft warm additive halo around flame for torchlight bloom
	var halo := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.95 * sc
	hm.height = 1.9 * sc
	hm.radial_segments = 10
	hm.rings = 6
	halo.mesh = hm
	halo.position = Vector3(0.0, 0.55 * sc, 0.0)
	var hmat := StandardMaterial3D.new()
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.albedo_color = Color(1.0, 0.52, 0.14, 0.16)
	hmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	halo.material_override = hmat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_root.add_child(halo)

	var light: OmniLight3D = null
	if with_light:
		light = OmniLight3D.new()
		light.position = Vector3(0.0, 2.68 * sc, 0.0)
		light.light_color = Color("ff8422")
		light.light_energy = energy
		light.omni_range = omni_range
		light.omni_attenuation = 1.00
		light.shadow_enabled = false
		root.add_child(light)

	_flames.append({
		"core": core,
		"mid": mid,
		"outer": outer,
		"light": light,
		"base_energy": energy,
		"phase": _rng.randf_range(0.0, TAU),
		"speed": _rng.randf_range(0.85, 1.2),
	})


func _make_flame_cluster(radius: float, height: float, color: Color, emission_mult: float, tongues: int) -> Node3D:
	var g := Node3D.new()
	var main := _make_flame_cone(radius * 0.62, height, color, emission_mult)
	g.add_child(main)
	for i in tongues:
		var ang := float(i) / float(tongues) * TAU + 0.45
		var t := _make_flame_cone(radius * 0.46, height * (0.58 + 0.22 * ((i + 1) % 2)), color, emission_mult * 0.94)
		t.position = Vector3(cos(ang) * radius * 0.42, 0.0, sin(ang) * radius * 0.42)
		t.rotation = Vector3(sin(ang) * 0.28, ang, -cos(ang) * 0.28)
		g.add_child(t)
	return g


func _make_flame_cone(radius: float, height: float, color: Color, emission_mult: float) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = 0.02
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = 8
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = emission_mult
	var inst := MeshInstance3D.new()
	inst.mesh = m
	inst.material_override = mat
	inst.position = Vector3(0.0, height * 0.42, 0.0)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst


# ---------------------------------------------------------------------------
# West Perimeter Camp Tent & Wooden Crates (strictly outside x: -18..18)
# ---------------------------------------------------------------------------

func _build_camp_props() -> void:
	# Blue-and-cream striped pavilion tent matching build/earthshatter/2.png west edge
	_create_tent(Vector3(-21.2, 0.0, -3.5), 2.15, 3.25)

	# Stacked wooden crates tucked beside tent & west brazier (clear of brazier at z = -5.05)
	_create_crate(Vector3(-20.1, 0.0, -5.6), 0.92, 0.22)
	_create_crate(Vector3(-19.7, 0.0, -1.5), 0.88, -0.35)
	_create_crate(Vector3(-19.8, 0.88, -1.55), 0.62, 0.45)

	# Small supply cluster outside the east wall corner for visual balance
	_create_crate(Vector3(19.6, 0.0, 2.6), 0.84, 0.30)
	_create_crate(Vector3(19.9, 0.0, 3.65), 0.72, -0.45)


func _create_tent(pos: Vector3, radius: float, height: float) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)

	var sides := 12
	var wall_h := 1.45
	for i in sides:
		var a0 := float(i) / float(sides) * TAU
		var a1 := float(i + 1) / float(sides) * TAU
		var mat := _mat_tent_blue if (i % 2 == 0) else _mat_tent_cream

		# Wall panel
		var p0 := Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1 := Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		var p2 := Vector3(cos(a1) * radius * 0.96, wall_h, sin(a1) * radius * 0.96)
		var p3 := Vector3(cos(a0) * radius * 0.96, wall_h, sin(a0) * radius * 0.96)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tri(st, p0, p1, p2, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0))
		_tri(st, p0, p2, p3, Vector2(0, 1), Vector2(1, 0), Vector2(0, 0))
		# Conical roof wedge with slight overhang
		var r0 := Vector3(cos(a0) * (radius + 0.16), wall_h - 0.08, sin(a0) * (radius + 0.16))
		var r1 := Vector3(cos(a1) * (radius + 0.16), wall_h - 0.08, sin(a1) * (radius + 0.16))
		var apex := Vector3(0.0, height, 0.0)
		_tri(st, r0, r1, apex, Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0))
		st.generate_normals()

		var inst := MeshInstance3D.new()
		inst.mesh = st.commit()
		inst.material_override = mat
		root.add_child(inst)

	# Gold spire finial at apex
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.03
	pm.bottom_radius = 0.07
	pm.height = 0.65
	pole.mesh = pm
	pole.position = Vector3(0.0, height + 0.25, 0.0)
	pole.material_override = _mat_gold
	root.add_child(pole)

	var orb := MeshInstance3D.new()
	var om := SphereMesh.new()
	om.radius = 0.14
	om.height = 0.28
	orb.mesh = om
	orb.position = Vector3(0.0, height + 0.04, 0.0)
	orb.material_override = _mat_gold
	root.add_child(orb)


func _create_crate(pos: Vector3, s: float, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos + Vector3(0.0, s * 0.5, 0.0)
	root.rotation.y = yaw
	add_child(root)

	var core := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(s * 0.92, s * 0.92, s * 0.92)
	core.mesh = cm
	core.material_override = _mat_wood
	root.add_child(core)

	var trim_mat := _make_color_material(Color("7b583d"), 0.78, 0.25)
	var edge := MeshInstance3D.new()
	var em := BoxMesh.new()
	em.size = Vector3(s, s * 0.14, s)
	edge.mesh = em
	edge.position = Vector3(0.0, s * 0.42, 0.0)
	edge.material_override = trim_mat
	root.add_child(edge)
	var edge_b := edge.duplicate() as MeshInstance3D
	edge_b.position = Vector3(0.0, -s * 0.42, 0.0)
	root.add_child(edge_b)


# ---------------------------------------------------------------------------
# Surrounding Mountains & Stylized Pine Forest (MultiMesh batched)
# ---------------------------------------------------------------------------

func _build_surroundings() -> void:
	# Multi-layered blue-hour mountain peaks wrapping north, west, and east horizons
	var peak_xforms: Array[Transform3D] = []
	var peak_colors: Array[Color] = []

	var peak_defs := [
		# Far north alpine ridge seen above gatehouse and north walls
		Vector3(-42.0, -0.5, -42.0), 17.5, 22.0,
		Vector3(-24.0, -0.5, -39.0), 15.0, 20.0,
		Vector3(-8.0, -0.5, -44.0), 19.0, 25.0,
		Vector3(10.0, -0.5, -42.0), 17.0, 23.0,
		Vector3(28.0, -0.5, -38.0), 15.5, 19.5,
		Vector3(46.0, -0.5, -39.0), 18.0, 23.0,
		# West & East flanking peaks
		Vector3(-44.0, -0.5, -20.0), 14.5, 18.0,
		Vector3(-47.0, -0.5, -4.0), 15.0, 17.5,
		Vector3(43.0, -0.5, -21.0), 15.0, 19.0,
		Vector3(46.0, -0.5, -5.0), 14.0, 17.0,
		# Distant backdrop silhouettes
		Vector3(-34.0, -0.5, -56.0), 24.0, 31.0,
		Vector3(-2.0, -0.5, -60.0), 28.0, 35.0,
		Vector3(32.0, -0.5, -55.0), 25.0, 32.0,
	]
	for i in range(0, peak_defs.size(), 3):
		var p: Vector3 = peak_defs[i]
		var rad: float = peak_defs[i + 1]
		var h: float = peak_defs[i + 2]
		var b := Basis().rotated(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled_local(Vector3(rad, h, rad * _rng.randf_range(0.75, 1.15)))
		peak_xforms.append(Transform3D(b, p))
		var t := _rng.randf_range(0.84, 1.12)
		peak_colors.append(Color(0.11 * t, 0.15 * t, 0.23 * t))

	_spawn_multimesh("Mountains", _make_mountain_mesh(), peak_xforms, peak_colors, _mat_mountain, false)

	# Stylized tiered pine forest framing outside the walls & north road
	var pine_xforms: Array[Transform3D] = []
	var pine_colors: Array[Color] = []
	var trunk_xforms: Array[Transform3D] = []
	var trunk_colors: Array[Color] = []

	var tree_spots: Array[Vector3] = []
	# North horizon tree line (leaving road x in [-5.8, 5.8] clear!)
	for tx in range(-32, 34, 4):
		if absf(float(tx)) < 6.4:
			continue
		tree_spots.append(Vector3(float(tx) + _rng.randf_range(-1.4, 1.4), 0.0, _rng.randf_range(-26.5, -19.5)))
	for tx in range(-28, 30, 5):
		if absf(float(tx)) < 7.5:
			continue
		tree_spots.append(Vector3(float(tx) + _rng.randf_range(-1.6, 1.6), 0.0, _rng.randf_range(-33.5, -26.5)))

	# West & East outer pine groves
	for tz in range(-18, 12, 4):
		if tz > -7 and tz < 6:
			continue
		tree_spots.append(Vector3(_rng.randf_range(-31.0, -24.2), 0.0, float(tz) + _rng.randf_range(-1.2, 1.2)))
		tree_spots.append(Vector3(_rng.randf_range(24.2, 31.0), 0.0, float(tz) + _rng.randf_range(-1.2, 1.2)))

	var foliage_palette := [
		Color("1a353f"),
		Color("214049"),
		Color("162c36"),
		Color("25474f"),
	]
	for tp in tree_spots:
		var sc := _rng.randf_range(0.85, 1.55)
		var lean := _rng.randf_range(-0.04, 0.04)
		var rot := Basis().rotated(Vector3.UP, _rng.randf_range(0.0, TAU)).rotated(Vector3.RIGHT, lean)
		pine_xforms.append(Transform3D(rot.scaled(Vector3.ONE * sc), tp))
		pine_colors.append(foliage_palette[_rng.randi() % foliage_palette.size()])
		trunk_xforms.append(Transform3D(rot.scaled(Vector3(sc, sc, sc)), tp))
		trunk_colors.append(Color.WHITE)

	_spawn_multimesh("PineFoliage", _make_pine_foliage_mesh(), pine_xforms, pine_colors, _mat_pine, true)
	_spawn_multimesh("PineTrunks", _make_pine_trunk_mesh(), trunk_xforms, trunk_colors, _mat_trunk, true)


# ---------------------------------------------------------------------------
# Procedural Geometry Helpers
# ---------------------------------------------------------------------------

func _make_beveled_cobble_mesh() -> ArrayMesh:
	# Unit 1x1 cobble with tighter, softer bevel top flush EXACTLY at y = 0.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var top_hw := 0.446
	var bot_hw := 0.496
	var y_top := 0.0
	var y_sh := -0.017
	var y_bot := -0.086

	var tl := Vector3(-top_hw, y_top, -top_hw)
	var tr := Vector3(top_hw, y_top, -top_hw)
	var br := Vector3(top_hw, y_top, top_hw)
	var bl := Vector3(-top_hw, y_top, top_hw)

	var stl := Vector3(-bot_hw, y_sh, -bot_hw)
	var str_ := Vector3(bot_hw, y_sh, -bot_hw)
	var sbr := Vector3(bot_hw, y_sh, bot_hw)
	var sbl := Vector3(-bot_hw, y_sh, bot_hw)

	var btl := Vector3(-bot_hw, y_bot, -bot_hw)
	var btr := Vector3(bot_hw, y_bot, -bot_hw)
	var bbr := Vector3(bot_hw, y_bot, bot_hw)
	var bbl := Vector3(-bot_hw, y_bot, bot_hw)

	# Flat top (winding CW viewed from +Y)
	_quad(st, tl, bl, br, tr)
	# 4 chamfer shoulders
	_quad(st, stl, tl, tr, str_)
	_quad(st, str_, tr, br, sbr)
	_quad(st, sbr, br, bl, sbl)
	_quad(st, sbl, bl, tl, stl)
	# 4 vertical skirts
	_quad(st, btl, stl, str_, btr)
	_quad(st, btr, str_, sbr, bbr)
	_quad(st, bbr, sbr, sbl, bbl)
	_quad(st, bbl, sbl, stl, btl)

	st.generate_normals()
	return st.commit()


func _append_chamfered_block(
	st: SurfaceTool,
	pos: Vector3,
	size: Vector3,
	rot: Basis,
	col: Color,
	bevel: float
) -> void:
	# World-space uniform chamfered ashlar block so long slabs & thin curbs never distort bevels.
	# UV carries [0..1] face coords for subtle seam AO; UV2 = (is_bevel, is_top).
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var b := minf(bevel, minf(hx, minf(hy, hz)) * 0.36)
	var ix := hx - b
	var iy := hy - b
	var iz := hz - b

	st.set_color(col)

	# 6 main inset faces
	_q_xf(st, pos, rot, Vector3(-ix, hy, -iz), Vector3(-ix, hy, iz), Vector3(ix, hy, iz), Vector3(ix, hy, -iz), Vector2(0.0, 1.0))     # +Y
	_q_xf(st, pos, rot, Vector3(-ix, -hy, iz), Vector3(-ix, -hy, -iz), Vector3(ix, -hy, -iz), Vector3(ix, -hy, iz), Vector2(0.0, 0.0)) # -Y
	_q_xf(st, pos, rot, Vector3(-ix, iy, hz), Vector3(-ix, -iy, hz), Vector3(ix, -iy, hz), Vector3(ix, iy, hz), Vector2(0.0, 0.0))     # +Z
	_q_xf(st, pos, rot, Vector3(ix, iy, -hz), Vector3(ix, -iy, -hz), Vector3(-ix, -iy, -hz), Vector3(-ix, iy, -hz), Vector2(0.0, 0.0)) # -Z
	_q_xf(st, pos, rot, Vector3(hx, iy, iz), Vector3(hx, -iy, iz), Vector3(hx, -iy, -iz), Vector3(hx, iy, -iz), Vector2(0.0, 0.0))     # +X
	_q_xf(st, pos, rot, Vector3(-hx, iy, -iz), Vector3(-hx, -iy, -iz), Vector3(-hx, -iy, iz), Vector3(-hx, iy, iz), Vector2(0.0, 0.0)) # -X

	# 4 top bevels
	_q_xf(st, pos, rot, Vector3(-ix, iy, hz), Vector3(ix, iy, hz), Vector3(ix, hy, iz), Vector3(-ix, hy, iz), Vector2(1.0, 0.65))
	_q_xf(st, pos, rot, Vector3(ix, iy, -hz), Vector3(-ix, iy, -hz), Vector3(-ix, hy, -iz), Vector3(ix, hy, -iz), Vector2(1.0, 0.65))
	_q_xf(st, pos, rot, Vector3(hx, iy, iz), Vector3(hx, iy, -iz), Vector3(ix, hy, -iz), Vector3(ix, hy, iz), Vector2(1.0, 0.65))
	_q_xf(st, pos, rot, Vector3(-hx, iy, -iz), Vector3(-hx, iy, iz), Vector3(-ix, hy, iz), Vector3(-ix, hy, -iz), Vector2(1.0, 0.65))

	# 4 vertical corner bevels
	_q_xf(st, pos, rot, Vector3(-hx, iy, iz), Vector3(-hx, -iy, iz), Vector3(-ix, -iy, hz), Vector3(-ix, iy, hz), Vector2(1.0, 0.2))
	_q_xf(st, pos, rot, Vector3(ix, iy, hz), Vector3(ix, -iy, hz), Vector3(hx, -iy, iz), Vector3(hx, iy, iz), Vector2(1.0, 0.2))
	_q_xf(st, pos, rot, Vector3(hx, iy, -iz), Vector3(hx, -iy, -iz), Vector3(ix, -iy, -hz), Vector3(ix, iy, -hz), Vector2(1.0, 0.2))
	_q_xf(st, pos, rot, Vector3(-ix, iy, -hz), Vector3(-ix, -iy, -hz), Vector3(-hx, -iy, -iz), Vector3(-hx, iy, -iz), Vector2(1.0, 0.2))

	# 4 bottom bevels
	_q_xf(st, pos, rot, Vector3(-ix, -hy, iz), Vector3(ix, -hy, iz), Vector3(ix, -iy, hz), Vector3(-ix, -iy, hz), Vector2(1.0, 0.0))
	_q_xf(st, pos, rot, Vector3(ix, -hy, -iz), Vector3(-ix, -hy, -iz), Vector3(-ix, -iy, -hz), Vector3(ix, -iy, -hz), Vector2(1.0, 0.0))
	_q_xf(st, pos, rot, Vector3(hx, -iy, iz), Vector3(ix, -hy, iz), Vector3(ix, -hy, -iz), Vector3(hx, -iy, -iz), Vector2(1.0, 0.0))
	_q_xf(st, pos, rot, Vector3(-hx, -iy, -iz), Vector3(-ix, -hy, -iz), Vector3(-ix, -hy, iz), Vector3(-hx, -iy, iz), Vector2(1.0, 0.0))

	# 8 corner triangular facets to seal chamfer joints cleanly
	var uv_c := Vector2(1.0, 0.35)
	_t_xf(st, pos, rot, Vector3(ix, hy, iz), Vector3(hx, iy, iz), Vector3(ix, iy, hz), uv_c)
	_t_xf(st, pos, rot, Vector3(-ix, hy, iz), Vector3(-ix, iy, hz), Vector3(-hx, iy, iz), uv_c)
	_t_xf(st, pos, rot, Vector3(ix, hy, -iz), Vector3(ix, iy, -hz), Vector3(hx, iy, -iz), uv_c)
	_t_xf(st, pos, rot, Vector3(-ix, hy, -iz), Vector3(-hx, iy, -iz), Vector3(-ix, iy, -hz), uv_c)
	_t_xf(st, pos, rot, Vector3(ix, -hy, iz), Vector3(ix, -iy, hz), Vector3(hx, -iy, iz), uv_c)
	_t_xf(st, pos, rot, Vector3(-ix, -hy, iz), Vector3(-hx, -iy, iz), Vector3(-ix, -iy, hz), uv_c)
	_t_xf(st, pos, rot, Vector3(ix, -hy, -iz), Vector3(hx, -iy, -iz), Vector3(ix, -iy, -hz), uv_c)
	_t_xf(st, pos, rot, Vector3(-ix, -hy, -iz), Vector3(-ix, -iy, -hz), Vector3(-hx, -iy, -iz), uv_c)


func _q_xf(
	st: SurfaceTool,
	pos: Vector3,
	rot: Basis,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	flags: Vector2
) -> void:
	var wa := pos + rot * a
	var wb := pos + rot * b
	var wc := pos + rot * c
	var wd := pos + rot * d
	st.set_uv2(flags)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(wa)
	st.set_uv2(flags)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(wc)
	st.set_uv2(flags)
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(wb)
	st.set_uv2(flags)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(wa)
	st.set_uv2(flags)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(wd)
	st.set_uv2(flags)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(wc)


func _t_xf(
	st: SurfaceTool,
	pos: Vector3,
	rot: Basis,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	flags: Vector2
) -> void:
	st.set_uv2(flags)
	st.set_uv(Vector2(0.5, 0.5))
	st.add_vertex(pos + rot * a)
	st.set_uv2(flags)
	st.set_uv(Vector2(0.5, 0.5))
	st.add_vertex(pos + rot * c)
	st.set_uv2(flags)
	st.set_uv(Vector2(0.5, 0.5))
	st.add_vertex(pos + rot * b)


func _make_chamfered_disc_mesh(radius: float, height: float, segs: int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = radius * 0.92
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = segs
	return m


func _make_mountain_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 7
	var apex := Vector3(0.08, 1.0, -0.05)
	for i in sides:
		var a0 := float(i) / float(sides) * TAU
		var a1 := float(i + 1) / float(sides) * TAU
		var r0 := 0.85 + 0.18 * sin(a0 * 3.0)
		var r1 := 0.85 + 0.18 * sin(a1 * 3.0)
		var p0 := Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
		var p1 := Vector3(cos(a1) * r1, 0.0, sin(a1) * r1)
		_tri_flat(st, p1, p0, apex)
	return st.commit()


func _make_pine_foliage_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tiers := [
		[1.85, 1.05, 2.35],
		[1.42, 2.25, 3.65],
		[0.98, 3.35, 4.95],
		[0.56, 4.30, 5.75],
	]
	var sides := 7
	for t in tiers:
		var rad: float = t[0]
		var y0: float = t[1]
		var y1: float = t[2]
		var apex := Vector3(0.0, y1, 0.0)
		for i in sides:
			var a0 := float(i) / float(sides) * TAU
			var a1 := float(i + 1) / float(sides) * TAU
			var p0 := Vector3(cos(a0) * rad, y0, sin(a0) * rad)
			var p1 := Vector3(cos(a1) * rad, y0, sin(a1) * rad)
			_tri_flat(st, p1, p0, apex)
			# Bottom cap closes shadow silhouette
			_tri_flat(st, Vector3(0.0, y0 + 0.1, 0.0), p0, p1)
	return st.commit()


func _make_pine_trunk_mesh() -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = 0.16
	m.bottom_radius = 0.25
	m.height = 1.6
	m.radial_segments = 6
	return m


func _spawn_multimesh(
	node_name: String,
	mesh: Mesh,
	xforms: Array[Transform3D],
	colors: Array[Color],
	material: Material,
	cast_shadow: bool
) -> void:
	if xforms.is_empty():
		return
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
	mmi.material_override = material
	mmi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	add_child(mmi)


func _make_color_material(col: Color, rough: float, spec: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = rough
	mat.metallic_specular = spec
	return mat


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	# Godot 4 uses clockwise front-face winding for cull_back & generate_normals()
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(b)
	st.add_vertex(a)
	st.add_vertex(d)
	st.add_vertex(c)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2) -> void:
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_uv(uvb)
	st.add_vertex(b)
	st.set_uv(uvc)
	st.add_vertex(c)


func _tri_flat(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)
