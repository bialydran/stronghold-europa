extends Node3D

# Procedural Earthshatter animation overrides and combat VFX for the hammer knight.
# Designed for the 55-degree top-down camera under gl_compatibility.
# Public API:
#   pose(hero, dt, moving, action, progress, charge)
#   swing(origin, dir, action, reach)
#   fault(a, b, rune) -> Node3D
#   erupt(a, b, rune)
#   arc(a, b)

const WEAPON_REST_POS := Vector3(0.03, -0.31, -0.05)
const WEAPON_REST_ROT := Vector3(-0.9075712, 0.0, 0.0) # -52 deg X

const MAX_TRANSIENT_FX := 48
const MAX_ACTIVE_ARCS := 10
const MAX_ACTIVE_ERUPTS := 8
const ERUPT_HOLD_TIME := 0.55
const ERUPT_TOTAL_LIFE := 0.96
const ARC_TOTAL_LIFE := 0.24

const RUNE_COLORS := [
	Color(0.56, 0.52, 0.45), # 0: physical raw stone + muted dusty edge (unruned)
	Color(0.58, 0.36, 0.96), # 1: voltaic lavender lightning
	Color(0.95, 0.36, 0.08), # 2: copper magma ember
	Color(0.24, 0.72, 0.98), # 3: icy blue tremor
]

const RUNE_CORES := [
	Color(0.74, 0.70, 0.62),
	Color(0.84, 0.72, 1.00),
	Color(1.00, 0.70, 0.28),
	Color(0.68, 0.92, 1.00),
]

const RUNE_EMISSION := [0.0, 0.62, 0.68, 0.64]

const SWING_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;
uniform float streak_freq = 28.0;
uniform vec4 core_color : source_color = vec4(1.0, 0.88, 0.42, 1.0);
uniform vec4 edge_color : source_color = vec4(0.94, 0.44, 0.06, 1.0);
void fragment() {
	float along = UV.x;
	float across = UV.y;
	float head = clamp(progress * 1.38, 0.0, 1.06);
	float tail = clamp((progress - 0.12) * 1.05, 0.0, 1.0);
	float len_span = max(0.22, head - tail);
	float t = clamp((along - tail) / len_span, 0.0, 1.0);
	float head_fade = 1.0 - smoothstep(head - 0.04, head, along);
	float tail_fade = pow(t, 1.45) * smoothstep(0.0, 0.10, along) * (1.0 - smoothstep(0.92, 1.0, along));
	float rad_in = smoothstep(0.02, 0.26, across);
	float rad_out = 1.0 - smoothstep(0.88, 1.0, across);
	float center = mix(0.46, 0.68, t);
	float half_w = mix(0.14, 0.46, pow(t, 0.72));
	float band = (1.0 - smoothstep(half_w * 0.20, half_w, abs(across - center))) * rad_in * rad_out;
	float s1 = pow(max(0.0001, 0.5 + 0.5 * sin(across * streak_freq + along * 2.8)), 2.8);
	float s2 = pow(max(0.0001, 0.5 + 0.5 * sin(across * (streak_freq * 1.75) - along * 1.6)), 4.4);
	float outer_rim = smoothstep(0.68, 0.88, across) * rad_out;
	float lead = smoothstep(0.66, 0.98, t);
	float streak = clamp(band * (0.28 + s1 * 0.58 + s2 * 0.44) + outer_rim * (0.34 + lead * 0.62), 0.0, 1.0);
	float energy = streak * tail_fade * head_fade;
	float heat = clamp(lead * 0.58 + outer_rim * 0.44 + s2 * 0.26, 0.0, 1.0);
	vec3 col = mix(edge_color.rgb, core_color.rgb, heat);
	ALBEDO = col;
	ALPHA = clamp(energy * alpha_mul, 0.0, 0.92);
}
"""

const SWING_RIM_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mul : hint_range(0.0, 1.0) = 0.52;
uniform float streak_freq = 18.0;
uniform vec4 core_color : source_color = vec4(1.0, 0.90, 0.52, 1.0);
uniform vec4 edge_color : source_color = vec4(0.95, 0.58, 0.14, 1.0);
void fragment() {
	float along = UV.x;
	float across = UV.y;
	float head = clamp(progress * 1.38, 0.0, 1.05);
	float tail = clamp((progress - 0.18) * 1.08, 0.0, 1.0);
	float len_span = max(0.18, head - tail);
	float t = clamp((along - tail) / len_span, 0.0, 1.0);
	float head_fade = 1.0 - smoothstep(head - 0.035, head, along);
	float tail_fade = pow(t, 2.0) * smoothstep(0.04, 0.16, along) * (1.0 - smoothstep(0.92, 1.0, along));
	float outer_rim = smoothstep(0.42, 0.78, across) * (1.0 - smoothstep(0.86, 1.0, across));
	float fine = pow(max(0.0001, 0.5 + 0.5 * sin(across * streak_freq + along * 3.0)), 3.2);
	float energy = outer_rim * (0.45 + 0.55 * fine) * tail_fade * head_fade;
	vec3 col = mix(edge_color.rgb, core_color.rgb, clamp(pow(t, 1.6) * 0.75 + outer_rim * 0.25, 0.0, 1.0));
	ALBEDO = col * 0.78;
	ALPHA = clamp(energy * alpha_mul, 0.0, 0.65);
}
"""

const WEDGE_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mul : hint_range(0.0, 1.0) = 0.85;
uniform float streak_freq = 22.0;
uniform vec4 core_color : source_color = vec4(1.0, 0.88, 0.44, 1.0);
uniform vec4 edge_color : source_color = vec4(0.92, 0.46, 0.08, 1.0);
void fragment() {
	float along = UV.x;
	float sym = abs(UV.y - 0.5) * 2.0;
	float head = clamp(progress * 1.42, 0.0, 1.06);
	float tail = clamp((progress - 0.12) * 1.06, 0.0, 1.0);
	float len_span = max(0.24, head - tail);
	float t = clamp((along - tail) / len_span, 0.0, 1.0);
	float head_fade = 1.0 - smoothstep(head - 0.08, head, along);
	float tail_fade = smoothstep(0.0, 0.18, along) * (1.0 - smoothstep(0.76, 1.0, along)) * pow(t, 0.9);
	float side_fade = 1.0 - smoothstep(0.28, 1.0, sym);
	float core_line = 1.0 - smoothstep(0.0, 0.42, sym);
	float streaks = 0.52 + 0.48 * pow(max(0.0001, 0.5 + 0.5 * sin(sym * streak_freq - along * 9.0)), 2.2);
	float energy = (side_fade * streaks * 0.72 + core_line * 0.48) * tail_fade * head_fade;
	vec3 col = mix(edge_color.rgb, core_color.rgb, clamp(core_line * 0.72 + t * 0.25, 0.0, 1.0));
	ALBEDO = col;
	ALPHA = clamp(energy * alpha_mul, 0.0, 0.82);
}
"""

const WASH_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mul : hint_range(0.0, 1.0) = 0.36;
uniform vec4 tint_color : source_color = vec4(0.72, 0.48, 0.18, 1.0);
void fragment() {
	float along = UV.x;
	float across = UV.y;
	float head = clamp(progress * 1.40, 0.0, 1.06);
	float tail = clamp((progress - 0.10) * 1.06, 0.0, 1.0);
	float len_span = max(0.24, head - tail);
	float t = clamp((along - tail) / len_span, 0.0, 1.0);
	float head_fade = 1.0 - smoothstep(head - 0.08, head, along);
	float tail_fade = smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.88, 1.0, along));
	float rad_fade = sin(across * 3.14159265);
	float wispy = 0.62 + 0.38 * sin(across * 16.0 + along * 5.0);
	ALBEDO = tint_color.rgb;
	ALPHA = clamp(rad_fade * rad_fade * wispy * tail_fade * head_fade * alpha_mul, 0.0, 1.0);
}
"""

const FAULT_MIX_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform vec4 tint_color : source_color = vec4(0.03, 0.04, 0.06, 1.0);
uniform float alpha_mul : hint_range(0.0, 1.0) = 0.92;
uniform float edge_inner : hint_range(0.0, 0.95) = 0.35;
uniform float vein_strength : hint_range(0.0, 1.0) = 0.0;
uniform float vein_freq = 3.2;
void fragment() {
	float across = abs(UV.y - 0.5) * 2.0;
	float tip = UV2.x;
	float lat = 1.0 - smoothstep(edge_inner, 1.0, across);
	float n = 0.55 + 0.45 * sin(UV.x * vein_freq + 1.1) * cos(UV.x * (vein_freq * 1.9) - 0.4);
	float vein = mix(1.0, smoothstep(0.18, 0.72, n), vein_strength);
	ALBEDO = tint_color.rgb;
	ALPHA = clamp(lat * tip * vein * alpha_mul, 0.0, 1.0);
}
"""

const FAULT_ADD_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform vec4 tint_color : source_color = vec4(0.42, 0.72, 1.0, 1.0);
uniform float alpha_mul : hint_range(0.0, 1.0) = 0.72;
uniform float edge_inner : hint_range(0.0, 0.95) = 0.12;
uniform float vein_strength : hint_range(0.0, 1.0) = 0.45;
uniform float vein_freq = 3.8;
void fragment() {
	float across = abs(UV.y - 0.5) * 2.0;
	float tip = UV2.x;
	float lat = pow(max(0.0001, 1.0 - smoothstep(edge_inner, 1.0, across)), 1.35);
	float n = 0.52 + 0.48 * sin(UV.x * vein_freq + 0.7) * cos(UV.x * (vein_freq * 2.1) - 0.5);
	float vein = mix(1.0, smoothstep(0.16, 0.76, n), vein_strength);
	ALBEDO = tint_color.rgb;
	ALPHA = clamp(lat * tip * vein * alpha_mul, 0.0, 0.85);
}
"""

static var _swing_shader: Shader
static var _swing_rim_shader: Shader
static var _wedge_shader: Shader
static var _wash_shader: Shader
static var _fault_mix_shader: Shader
static var _fault_add_shader: Shader
static var _mat_cache: Dictionary = {}
static var _mesh_cache: Dictionary = {}

var _time: float = 0.0
var _rng := RandomNumberGenerator.new()
var _active_fx: Array[Dictionary] = []

# Reusable hammer charge aura & orbiting rock chips anchored in world space (owned by self).
var _charge_root: Node3D
var _charge_halo: MeshInstance3D
var _charge_core: MeshInstance3D
var _charge_ring: MeshInstance3D
var _charge_halo_mat: StandardMaterial3D
var _charge_core_mat: StandardMaterial3D
var _charge_ring_mat: StandardMaterial3D
var _charge_chips: Array[MeshInstance3D] = []
var _charge_visible: bool = false


func _ready() -> void:
	_rng.randomize()
	set_process(false)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_time += dt
	if _active_fx.size() > 0:
		_tick_fx(dt)
	if _active_fx.is_empty() and not _charge_visible:
		set_process(false)


# ==============================================================================
# PUBLIC API: pose()
# ==============================================================================
# Overrides hero actor.gd pivots after hero.animate(dt, moving, 0) to clearly
# show windup (0..0.4), active strike (0.4..0.65), and recovery (0.65..1.0).
func pose(hero, dt: float, moving: bool, action: String, progress: float, charge: float) -> void:
	if hero == null:
		_set_charge_fx_visible(false)
		return

	var body: Node3D = hero.get("_body_pivot") as Node3D
	var head: Node3D = hero.get("_head_pivot") as Node3D
	var plume: Node3D = hero.get("_plume_pivot") as Node3D
	var cape: Node3D = hero.get("_cape_pivot") as Node3D
	var arm_l: Node3D = hero.get("_arm_l_pivot") as Node3D
	var arm_r: Node3D = hero.get("_arm_r_pivot") as Node3D
	var leg_l: Node3D = hero.get("_leg_l_pivot") as Node3D
	var leg_r: Node3D = hero.get("_leg_r_pivot") as Node3D
	var mount: Node3D = hero.get("_weapon_mount") as Node3D
	var hammer_arc: Node3D = hero.get("_hammer_arc") as Node3D

	if body == null or arm_r == null or arm_l == null:
		_set_charge_fx_visible(false)
		return

	var d := clampf(dt, 0.0, 0.1)
	_time += d
	var p := clampf(progress, 0.0, 1.0)
	var c := clampf(charge, 0.0, 1.0)
	var act := action.to_lower()

	# Hide legacy arc from actor.gd so our swing() smear owns the visual.
	if hammer_arc != null:
		hammer_arc.visible = false

	var body_base: Vector3 = _vec_or(hero.get("_body_base_pos"), Vector3(0.0, 0.43, 0.0))
	var head_base: Vector3 = _vec_or(hero.get("_head_base_pos"), Vector3(0.0, 0.50, -0.01))
	var arm_l_base: Vector3 = _vec_or(hero.get("_arm_l_base_pos"), Vector3(-0.37, 0.36, 0.0))
	var arm_r_base: Vector3 = _vec_or(hero.get("_arm_r_base_pos"), Vector3(0.37, 0.36, 0.0))
	var arm_l_rest: Vector3 = _vec_or(hero.get("_arm_l_rest_rot"), Vector3(0.28, 0.22, 0.28))
	var arm_r_rest: Vector3 = _vec_or(hero.get("_arm_r_rest_rot"), Vector3(0.24, -0.14, -0.28))
	var cape_rest: Vector3 = _vec_or(hero.get("_cape_rest_rot"), Vector3(-0.18, 0.0, 0.0))
	var leg_base_y: float = _float_or(hero.get("_leg_base_y"), 0.28)

	# Keep mount/arm base positions clean if switching back from an override action.
	arm_l.position = arm_l_base
	arm_r.position = arm_r_base
	if mount != null:
		mount.position = WEAPON_REST_POS
		mount.rotation = WEAPON_REST_ROT

	# Subtle idle when uncharged keeps actor.gd's procedural breathing and walk cycle.
	if act == "idle" and c <= 0.02:
		_set_charge_fx_visible(false)
		return

	# Pose targets start from the current animated values so idle/move transitions blend cleanly.
	var body_pos := body.position
	var body_rot := body.rotation
	var body_scl := Vector3.ONE
	var head_rot := head.rotation if head != null else Vector3.ZERO
	var plume_rot := plume.rotation if plume != null else Vector3.ZERO
	var cape_rot := cape.rotation if cape != null else cape_rest
	var arm_l_pos := arm_l_base
	var arm_r_pos := arm_r_base
	var arm_l_rot := arm_l.rotation
	var arm_r_rot := arm_r.rotation
	var leg_l_rot := leg_l.rotation if leg_l != null else Vector3.ZERO
	var leg_r_rot := leg_r.rotation if leg_r != null else Vector3.ZERO
	var leg_l_y := leg_l.position.y if leg_l != null else leg_base_y
	var leg_r_y := leg_r.position.y if leg_r != null else leg_base_y
	var mount_rot := WEAPON_REST_ROT

	var m_f := 1.0 if moving else 0.0
	var wind := _ease_out_cubic(p / 0.4) if p < 0.4 else 1.0
	var act_t := _ease_in_out_quad((p - 0.4) / 0.25) if (p >= 0.4 and p < 0.65) else (1.0 if p >= 0.65 else 0.0)
	var rec := _ease_out_cubic((p - 0.65) / 0.35) if p >= 0.65 else 0.0

	match act:
		"idle":
			# Idle with leftover charge: heft hammer higher overhead ready to slam.
			var k := _ease_out_cubic(c)
			var vib := sin(_time * 34.0) * 0.025 * c * c
			body_pos = body_base + Vector3(vib * 0.5, -0.05 * k, 0.04 * k)
			body_rot = Vector3(0.14 * k, -0.18 * k, 0.0)
			body_scl = Vector3(1.0 + 0.06 * k, 1.0 - 0.06 * k, 1.0 + 0.06 * k)
			arm_r_rot = arm_r_rest.lerp(Vector3(2.15 + vib, -0.12, -0.22), k)
			arm_l_rot = arm_l_rest.lerp(Vector3(2.00 - vib * 0.5, -0.45, 0.24), k)
			arm_l_pos = arm_l_base.lerp(arm_l_base + Vector3(0.10, 0.08, -0.08), k)
			mount_rot = WEAPON_REST_ROT.lerp(Vector3(-1.45, 0.0, 0.0), k)
			cape_rot = Vector3(-0.34 - 0.26 * k, 0.0, 0.0)
			plume_rot = Vector3(0.18 * k, 0.0, 0.0)

		"cleave":
			# 140-deg right -> forward -> left horizontal warhammer cleave (matches 1.png top).
			if p < 0.4:
				var t := wind
				body_pos = body_base + Vector3(0.08 * t, -0.10 * t, 0.14 * t)
				body_rot = Vector3(0.18 * t, -0.96 * t, -0.12 * t)
				body_scl = Vector3(1.0 + 0.08 * t, 1.0 - 0.08 * t, 1.0 + 0.08 * t)
				head_rot = Vector3(-0.08 * t, 0.62 * t, 0.08 * t)
				arm_r_rot = arm_r_rest.lerp(Vector3(0.32, -0.98, -1.25), t)
				arm_r_pos = arm_r_base + Vector3(0.06 * t, 0.0, 0.04 * t)
				arm_l_rot = arm_l_rest.lerp(Vector3(0.65, 0.55, 0.55), t)
				mount_rot = WEAPON_REST_ROT.lerp(Vector3(-1.54, 0.0, 0.0), t)
				leg_l_rot = Vector3(-0.32 * t, 0.0, 0.12 * t)
				leg_r_rot = Vector3(0.42 * t, 0.0, -0.10 * t)
				cape_rot = Vector3(-0.34 - 0.18 * t, 0.34 * t, 0.12 * t)
				plume_rot = Vector3(0.14 * t, 0.28 * t, 0.0)
			elif p < 0.65:
				var t := act_t
				var whip := sin(t * PI)
				body_pos = body_base + Vector3(lerpf(0.08, -0.10, t), lerpf(-0.10, -0.12, whip), lerpf(0.14, -0.34, t))
				body_rot = Vector3(lerpf(0.18, -0.26, t), lerpf(-0.96, 0.94, t), lerpf(-0.12, 0.16, t))
				body_scl = Vector3(1.0 + 0.12 * whip, 1.0 - 0.10 * whip, 1.0 + 0.12 * whip)
				head_rot = Vector3(lerpf(-0.08, 0.10, t), lerpf(0.62, -0.58, t), -0.06 * t)
				arm_r_rot = Vector3(lerpf(0.32, 0.44, t), lerpf(-0.98, 1.15, t), lerpf(-1.25, 0.85, t))
				arm_r_pos = arm_r_base + Vector3(lerpf(0.06, -0.04, t), 0.02 * whip, -0.10 * t)
				arm_l_rot = Vector3(lerpf(0.65, 0.35, t), lerpf(0.55, -0.70, t), lerpf(0.55, 0.38, t))
				mount_rot = Vector3(-1.54, 0.0, 0.0)
				leg_l_rot = Vector3(lerpf(-0.32, 0.44, t), 0.0, 0.14 * t)
				leg_r_rot = Vector3(lerpf(0.42, -0.46, t), 0.0, -0.12 * t)
				cape_rot = Vector3(-0.78 - 0.36 * whip, lerpf(0.34, -0.62, t), -0.22 * t)
				plume_rot = Vector3(-0.22 * whip, -0.42 * t, -0.10 * t)
			else:
				var t := rec
				body_pos = (body_base + Vector3(-0.10, 0.0, -0.34)).lerp(body.position, t)
				body_rot = Vector3(-0.26, 0.94, 0.16).lerp(body.rotation, t)
				body_scl = Vector3.ONE
				head_rot = Vector3(0.10, -0.58, -0.06).lerp(head_rot, t)
				arm_r_rot = Vector3(0.44, 1.15, 0.85).lerp(arm_r_rot, t)
				arm_r_pos = (arm_r_base + Vector3(-0.04, 0.0, -0.10)).lerp(arm_r_base, t)
				arm_l_rot = Vector3(0.35, -0.70, 0.38).lerp(arm_l_rot, t)
				mount_rot = Vector3(-1.54, 0.0, 0.0).lerp(WEAPON_REST_ROT, t)
				leg_l_rot = Vector3(0.44, 0.0, 0.14).lerp(leg_l_rot, t)
				leg_r_rot = Vector3(-0.46, 0.0, -0.12).lerp(leg_r_rot, t)
				cape_rot = Vector3(-0.78, -0.62, -0.22).lerp(cape_rot, t)
				plume_rot = Vector3(0.0, -0.42, -0.10).lerp(plume_rot, t)

		"sweep":
			# Reverse 160-deg left -> forward -> right wide backhand sweep (matches 1.png middle).
			if p < 0.4:
				var t := wind
				body_pos = body_base + Vector3(-0.08 * t, -0.14 * t, 0.12 * t)
				body_rot = Vector3(0.14 * t, 1.08 * t, 0.12 * t)
				body_scl = Vector3(1.0 + 0.10 * t, 1.0 - 0.10 * t, 1.0 + 0.10 * t)
				head_rot = Vector3(-0.05 * t, -0.68 * t, -0.06 * t)
				arm_r_rot = arm_r_rest.lerp(Vector3(0.55, 1.05, 0.92), t)
				arm_r_pos = arm_r_base + Vector3(-0.08 * t, 0.02 * t, -0.08 * t)
				arm_l_rot = arm_l_rest.lerp(Vector3(0.28, -0.65, 0.32), t)
				mount_rot = WEAPON_REST_ROT.lerp(Vector3(-1.52, 0.0, 0.0), t)
				leg_l_rot = Vector3(0.36 * t, 0.0, 0.16 * t)
				leg_r_rot = Vector3(-0.38 * t, 0.0, -0.14 * t)
				cape_rot = Vector3(-0.36 - 0.16 * t, -0.42 * t, -0.14 * t)
				plume_rot = Vector3(0.12 * t, -0.34 * t, 0.0)
			elif p < 0.65:
				var t := act_t
				var whip := sin(t * PI)
				body_pos = body_base + Vector3(lerpf(-0.08, 0.10, t), lerpf(-0.14, -0.16, whip), lerpf(0.12, -0.30, t))
				body_rot = Vector3(lerpf(0.14, -0.22, t), lerpf(1.08, -1.10, t), lerpf(0.12, -0.18, t))
				body_scl = Vector3(1.0 + 0.14 * whip, 1.0 - 0.12 * whip, 1.0 + 0.14 * whip)
				head_rot = Vector3(lerpf(-0.05, 0.08, t), lerpf(-0.68, 0.64, t), 0.08 * t)
				arm_r_rot = Vector3(lerpf(0.55, 0.28, t), lerpf(1.05, -1.25, t), lerpf(0.92, -1.35, t))
				arm_r_pos = arm_r_base + Vector3(lerpf(-0.08, 0.08, t), 0.0, lerpf(-0.08, 0.06, t))
				arm_l_rot = Vector3(lerpf(0.28, 0.85, t), lerpf(-0.65, 0.50, t), lerpf(0.32, 0.62, t))
				mount_rot = Vector3(-1.52, 0.0, 0.0)
				leg_l_rot = Vector3(lerpf(0.36, -0.44, t), 0.0, 0.18 * t)
				leg_r_rot = Vector3(lerpf(-0.38, 0.48, t), 0.0, -0.16 * t)
				cape_rot = Vector3(-0.76 - 0.40 * whip, lerpf(-0.42, 0.68, t), 0.24 * t)
				plume_rot = Vector3(-0.20 * whip, 0.48 * t, 0.10 * t)
			else:
				var t := rec
				body_pos = (body_base + Vector3(0.10, 0.0, -0.30)).lerp(body.position, t)
				body_rot = Vector3(-0.22, -1.10, -0.18).lerp(body.rotation, t)
				body_scl = Vector3.ONE
				head_rot = Vector3(0.08, 0.64, 0.08).lerp(head_rot, t)
				arm_r_rot = Vector3(0.28, -1.25, -1.35).lerp(arm_r_rot, t)
				arm_r_pos = (arm_r_base + Vector3(0.08, 0.0, 0.06)).lerp(arm_r_base, t)
				arm_l_rot = Vector3(0.85, 0.50, 0.62).lerp(arm_l_rot, t)
				mount_rot = Vector3(-1.52, 0.0, 0.0).lerp(WEAPON_REST_ROT, t)
				leg_l_rot = Vector3(-0.44, 0.0, 0.18).lerp(leg_l_rot, t)
				leg_r_rot = Vector3(0.48, 0.0, -0.16).lerp(leg_r_rot, t)
				cape_rot = Vector3(-0.76, 0.68, 0.24).lerp(cape_rot, t)
				plume_rot = Vector3(0.0, 0.48, 0.10).lerp(plume_rot, t)

		"overhead":
			# Colossal two-handed overhead earth-shatter slam (matches 1.png bottom into smash).
			var vib := sin(_time * 42.0) * 0.025 * c
			if p < 0.4:
				var t := wind
				body_pos = body_base + Vector3(vib * 0.4, 0.16 * t, 0.12 * t)
				body_rot = Vector3(0.32 * t, -0.14 * t, 0.0)
				body_scl = Vector3(1.0 - 0.08 * t, 1.0 + 0.14 * t, 1.0 - 0.08 * t)
				head_rot = Vector3(-0.18 * t, 0.08 * t, 0.0)
				arm_r_rot = arm_r_rest.lerp(Vector3(2.30 + vib, -0.10, -0.20), t)
				arm_l_rot = arm_l_rest.lerp(Vector3(2.15 - vib * 0.5, -0.46, 0.26), t)
				arm_l_pos = arm_l_base.lerp(arm_l_base + Vector3(0.11, 0.08, -0.09), t)
				mount_rot = WEAPON_REST_ROT.lerp(Vector3(-1.52, 0.0, 0.0), t)
				leg_l_rot = Vector3(-0.22 * t, 0.0, 0.08 * t)
				leg_r_rot = Vector3(0.28 * t, 0.0, -0.08 * t)
				cape_rot = Vector3(-0.24 - 0.34 * t, 0.0, 0.0)
				plume_rot = Vector3(0.34 * t, 0.0, 0.0)
			elif p < 0.65:
				var t := act_t
				var impact := pow(t, 2.2)
				body_pos = body_base + Vector3(0.0, lerpf(0.16, -0.20, t), lerpf(0.12, -0.38, t))
				body_rot = Vector3(lerpf(0.32, -0.56, t), lerpf(-0.14, 0.06, t), 0.0)
				body_scl = Vector3(1.0 + 0.20 * impact, 1.0 - 0.22 * impact, 1.0 + 0.20 * impact)
				head_rot = Vector3(lerpf(-0.18, 0.24, t), 0.0, 0.0)
				arm_r_rot = Vector3(lerpf(2.30, 0.16, t), lerpf(-0.10, 0.0, t), lerpf(-0.20, -0.10, t))
				arm_l_rot = Vector3(lerpf(2.15, 0.18, t), lerpf(-0.46, -0.30, t), lerpf(0.26, 0.20, t))
				arm_l_pos = arm_l_base + Vector3(0.11, lerpf(0.08, -0.04, t), lerpf(-0.09, -0.12, t))
				mount_rot = Vector3(-1.52, 0.0, 0.0)
				leg_l_rot = Vector3(lerpf(-0.22, 0.56, t), 0.0, 0.10 * t)
				leg_r_rot = Vector3(lerpf(0.28, -0.54, t), 0.0, -0.10 * t)
				cape_rot = Vector3(lerpf(-0.58, -1.24, t), 0.0, 0.0)
				plume_rot = Vector3(lerpf(0.34, -0.44, t), 0.0, 0.0)
			else:
				# Hold ground impact briefly so weight reads clearly at 55 deg.
				var t := _ease_out_cubic(clampf((p - 0.76) / 0.24, 0.0, 1.0))
				body_pos = (body_base + Vector3(0.0, -0.20, -0.38)).lerp(body.position, t)
				body_rot = Vector3(-0.56, 0.06, 0.0).lerp(body.rotation, t)
				body_scl = Vector3(1.16, 0.80, 1.16).lerp(Vector3.ONE, t)
				head_rot = Vector3(0.24, 0.0, 0.0).lerp(head_rot, t)
				arm_r_rot = Vector3(0.16, 0.0, -0.10).lerp(arm_r_rot, t)
				arm_l_rot = Vector3(0.18, -0.30, 0.20).lerp(arm_l_rot, t)
				arm_l_pos = (arm_l_base + Vector3(0.11, -0.04, -0.12)).lerp(arm_l_base, t)
				mount_rot = Vector3(-1.52, 0.0, 0.0).lerp(WEAPON_REST_ROT, t)
				leg_l_rot = Vector3(0.56, 0.0, 0.10).lerp(leg_l_rot, t)
				leg_r_rot = Vector3(-0.54, 0.0, -0.10).lerp(leg_r_rot, t)
				cape_rot = Vector3(-1.24, 0.0, 0.0).lerp(cape_rot, t)
				plume_rot = Vector3(-0.44, 0.0, 0.0).lerp(plume_rot, t)

		"drive":
			# Forceful forward battering-ram hammer lunge along -Z.
			if p < 0.4:
				var t := wind
				body_pos = body_base + Vector3(0.04 * t, -0.12 * t, 0.20 * t)
				body_rot = Vector3(0.10 * t, -0.46 * t, -0.06 * t)
				body_scl = Vector3(1.0 + 0.08 * t, 1.0 - 0.09 * t, 1.0 + 0.10 * t)
				arm_r_rot = arm_r_rest.lerp(Vector3(-0.18, -0.20, -0.22), t)
				arm_r_pos = arm_r_base + Vector3(0.04 * t, -0.04 * t, 0.16 * t)
				arm_l_rot = arm_l_rest.lerp(Vector3(0.75, 0.50, 0.22), t)
				mount_rot = WEAPON_REST_ROT.lerp(Vector3(-1.46, 0.0, 0.0), t)
				leg_l_rot = Vector3(-0.45 * t, 0.0, 0.0)
				leg_r_rot = Vector3(0.55 * t, 0.0, 0.0)
				cape_rot = Vector3(-0.30 - 0.25 * t, 0.15 * t, 0.0)
			elif p < 0.65:
				var t := act_t
				var pop := sin(t * PI)
				body_pos = body_base + Vector3(0.0, lerpf(-0.12, -0.14, t), lerpf(0.20, -0.46, t))
				body_rot = Vector3(lerpf(0.10, -0.44, t), lerpf(-0.46, 0.16, t), 0.0)
				body_scl = Vector3(1.0 - 0.06 * pop, 1.0 - 0.06 * pop, 1.0 + 0.18 * pop)
				head_rot = Vector3(0.24 * t, -0.12 * t, 0.0)
				arm_r_rot = Vector3(lerpf(-0.18, 1.48, t), lerpf(-0.20, 0.06, t), lerpf(-0.22, -0.16, t))
				arm_r_pos = arm_r_base + Vector3(0.0, 0.0, lerpf(0.16, -0.18, t))
				arm_l_rot = Vector3(lerpf(0.75, -0.35, t), lerpf(0.50, 0.15, t), 0.22)
				mount_rot = Vector3(-1.46, 0.0, 0.0)
				leg_l_rot = Vector3(lerpf(-0.45, 0.62, t), 0.0, 0.0)
				leg_r_rot = Vector3(lerpf(0.55, -0.68, t), 0.0, 0.0)
				cape_rot = Vector3(lerpf(-0.55, -1.18, t), -0.10 * t, 0.0)
				plume_rot = Vector3(-0.36 * t, 0.0, 0.0)
			else:
				var t := rec
				body_pos = (body_base + Vector3(0.0, -0.14, -0.46)).lerp(body.position, t)
				body_rot = Vector3(-0.44, 0.16, 0.0).lerp(body.rotation, t)
				body_scl = Vector3(1.04, 0.94, 1.08).lerp(Vector3.ONE, t)
				head_rot = Vector3(0.24, -0.12, 0.0).lerp(head_rot, t)
				arm_r_rot = Vector3(1.48, 0.06, -0.16).lerp(arm_r_rot, t)
				arm_r_pos = (arm_r_base + Vector3(0.0, 0.0, -0.18)).lerp(arm_r_base, t)
				arm_l_rot = Vector3(-0.35, 0.15, 0.22).lerp(arm_l_rot, t)
				mount_rot = Vector3(-1.46, 0.0, 0.0).lerp(WEAPON_REST_ROT, t)
				leg_l_rot = Vector3(0.62, 0.0, 0.0).lerp(leg_l_rot, t)
				leg_r_rot = Vector3(-0.68, 0.0, 0.0).lerp(leg_r_rot, t)
				cape_rot = Vector3(-1.18, -0.10, 0.0).lerp(cape_rot, t)
				plume_rot = Vector3(-0.36, 0.0, 0.0).lerp(plume_rot, t)

		"sunder":
			# Huge ground-splitting overhead diagonal cleave (matches 2.png middle).
			if p < 0.4:
				var t := wind
				body_pos = body_base + Vector3(0.06 * t, 0.18 * t, 0.16 * t)
				body_rot = Vector3(0.36 * t, -0.40 * t, -0.08 * t)
				body_scl = Vector3(1.0 - 0.10 * t, 1.0 + 0.16 * t, 1.0 - 0.10 * t)
				head_rot = Vector3(-0.22 * t, 0.24 * t, 0.0)
				arm_r_rot = arm_r_rest.lerp(Vector3(2.38, -0.34, -0.36), t)
				arm_l_rot = arm_l_rest.lerp(Vector3(2.12, -0.52, 0.30), t)
				arm_l_pos = arm_l_base.lerp(arm_l_base + Vector3(0.12, 0.09, -0.08), t)
				mount_rot = WEAPON_REST_ROT.lerp(Vector3(-1.54, 0.0, 0.0), t)
				leg_l_rot = Vector3(-0.30 * t, 0.0, 0.14 * t)
				leg_r_rot = Vector3(0.34 * t, 0.0, -0.14 * t)
				cape_rot = Vector3(-0.32 - 0.32 * t, 0.18 * t, 0.0)
				plume_rot = Vector3(0.42 * t, 0.12 * t, 0.0)
			elif p < 0.65:
				var t := act_t
				var impact := pow(t, 2.0)
				body_pos = body_base + Vector3(lerpf(0.06, -0.02, t), lerpf(0.18, -0.22, t), lerpf(0.16, -0.42, t))
				body_rot = Vector3(lerpf(0.36, -0.60, t), lerpf(-0.40, 0.22, t), lerpf(-0.08, 0.04, t))
				body_scl = Vector3(1.0 + 0.24 * impact, 1.0 - 0.24 * impact, 1.0 + 0.24 * impact)
				head_rot = Vector3(lerpf(-0.22, 0.28, t), lerpf(0.24, -0.14, t), 0.0)
				arm_r_rot = Vector3(lerpf(2.38, 0.12, t), lerpf(-0.34, 0.08, t), lerpf(-0.36, -0.08, t))
				arm_l_rot = Vector3(lerpf(2.12, 0.14, t), lerpf(-0.52, -0.28, t), lerpf(0.30, 0.18, t))
				arm_l_pos = arm_l_base + Vector3(0.12, lerpf(0.09, -0.05, t), lerpf(-0.08, -0.12, t))
				mount_rot = Vector3(-1.54, 0.0, 0.0)
				leg_l_rot = Vector3(lerpf(-0.30, 0.62, t), 0.0, 0.16 * t)
				leg_r_rot = Vector3(lerpf(0.34, -0.60, t), 0.0, -0.16 * t)
				cape_rot = Vector3(lerpf(-0.64, -1.32, t), lerpf(0.18, -0.12, t), 0.0)
				plume_rot = Vector3(lerpf(0.42, -0.48, t), 0.0, 0.0)
			else:
				var t := _ease_out_cubic(clampf((p - 0.78) / 0.22, 0.0, 1.0))
				body_pos = (body_base + Vector3(-0.02, -0.22, -0.42)).lerp(body.position, t)
				body_rot = Vector3(-0.60, 0.22, 0.04).lerp(body.rotation, t)
				body_scl = Vector3(1.20, 0.78, 1.20).lerp(Vector3.ONE, t)
				head_rot = Vector3(0.28, -0.14, 0.0).lerp(head_rot, t)
				arm_r_rot = Vector3(0.12, 0.08, -0.08).lerp(arm_r_rot, t)
				arm_l_rot = Vector3(0.14, -0.28, 0.18).lerp(arm_l_rot, t)
				arm_l_pos = (arm_l_base + Vector3(0.12, -0.05, -0.12)).lerp(arm_l_base, t)
				mount_rot = Vector3(-1.54, 0.0, 0.0).lerp(WEAPON_REST_ROT, t)
				leg_l_rot = Vector3(0.62, 0.0, 0.16).lerp(leg_l_rot, t)
				leg_r_rot = Vector3(-0.60, 0.0, -0.16).lerp(leg_r_rot, t)
				cape_rot = Vector3(-1.32, -0.12, 0.0).lerp(cape_rot, t)
				plume_rot = Vector3(-0.48, 0.0, 0.0).lerp(plume_rot, t)

		"brace":
			# Wide planted shield-guard crouch with hammer tucked for counter-blow.
			var pulse := sin(_time * 8.0) * 0.02
			body_pos = body_base + Vector3(0.0, -0.14 + pulse, 0.04)
			body_rot = Vector3(-0.22, 0.42, 0.0)
			body_scl = Vector3(1.10, 0.88 - pulse * 0.5, 1.10)
			head_rot = Vector3(0.18, -0.34, 0.0)
			arm_l_rot = Vector3(1.12, 0.62, 0.18)
			arm_l_pos = arm_l_base + Vector3(0.06, -0.02, -0.16)
			arm_r_rot = Vector3(0.35, -0.58, -0.52)
			mount_rot = Vector3(-0.72, 0.0, 0.0)
			leg_l_rot = Vector3(0.36, 0.0, 0.20)
			leg_r_rot = Vector3(-0.32, 0.0, -0.20)
			cape_rot = Vector3(-0.42, -0.18, 0.0)
			plume_rot = Vector3(-0.10, -0.16, 0.0)

		"slide":
			# Heroic power-slide (matches 1.png bottom). Keep hammer cocked overhead when charged!
			var k := clampf(c, 0.0, 1.0)
			var vib := sin(_time * 36.0) * 0.02 * k
			body_pos = body_base + Vector3(0.0, -0.14 + 0.02 * sin(_time * 16.0) * m_f, -0.14)
			body_rot = Vector3(-0.36 + 0.12 * k, -0.12 * k, 0.0)
			body_scl = Vector3(1.08, 0.90, 1.08)
			head_rot = Vector3(0.26 - 0.10 * k, 0.08 * k, 0.0)
			# Uncharged: low trailing hammer. Charged: cocked towering overhead with two hands!
			var uncharged_r := Vector3(-0.42, -0.38, -0.55)
			var charged_r := Vector3(2.26 + vib, -0.14, -0.22)
			var uncharged_l := Vector3(0.95, 0.48, 0.28)
			var charged_l := Vector3(2.10 - vib * 0.4, -0.46, 0.26)
			arm_r_rot = uncharged_r.lerp(charged_r, k)
			arm_l_rot = uncharged_l.lerp(charged_l, k)
			arm_l_pos = arm_l_base.lerp(arm_l_base + Vector3(0.11, 0.08, -0.09), k)
			mount_rot = Vector3(-1.18, 0.0, 0.0).lerp(Vector3(-1.52, 0.0, 0.0), k)
			leg_l_rot = Vector3(0.72, 0.0, 0.08)
			leg_r_rot = Vector3(-0.78, 0.0, -0.08)
			leg_l_y = leg_base_y + 0.02
			leg_r_y = leg_base_y - 0.02
			cape_rot = Vector3(-1.28, sin(_time * 22.0) * 0.08, 0.0)
			plume_rot = Vector3(-0.46, sin(_time * 20.0) * 0.06, 0.0)

		"charge":
			# Coiling high overhead charge stance intensifying with charge (0..1).
			var k := _ease_out_cubic(maxf(c, p * 0.65))
			var tremor := sin(_time * (28.0 + 24.0 * k)) * 0.032 * k * k
			body_pos = body_base + Vector3(tremor * 0.6, -0.12 * k, 0.14 * k)
			body_rot = Vector3(0.32 * k, -0.18 * k, tremor * 0.4)
			body_scl = Vector3(1.0 + 0.10 * k, 1.0 - 0.11 * k, 1.0 + 0.10 * k)
			head_rot = Vector3(-0.18 * k, 0.10 * k, 0.0)
			arm_r_rot = arm_r_rest.lerp(Vector3(2.36 + tremor, -0.12, -0.22), k)
			arm_l_rot = arm_l_rest.lerp(Vector3(2.18 - tremor * 0.6, -0.48, 0.26), k)
			arm_l_pos = arm_l_base.lerp(arm_l_base + Vector3(0.11, 0.09, -0.09), k)
			mount_rot = WEAPON_REST_ROT.lerp(Vector3(-1.54, 0.0, 0.0), k)
			leg_l_rot = Vector3(-0.34 * k, 0.0, 0.18 * k)
			leg_r_rot = Vector3(0.38 * k, 0.0, -0.18 * k)
			cape_rot = Vector3(-0.32 - 0.56 * k, sin(_time * 18.0) * 0.08 * k, 0.0)
			plume_rot = Vector3(0.28 * k, 0.0, 0.0)

		"upheaval":
			# Deep low plant ripped skyward into towering earth-wrenching uppercut.
			if p < 0.4:
				var t := wind
				body_pos = body_base + Vector3(0.0, -0.24 * t, -0.20 * t)
				body_rot = Vector3(-0.54 * t, -0.16 * t, 0.0)
				body_scl = Vector3(1.0 + 0.18 * t, 1.0 - 0.20 * t, 1.0 + 0.18 * t)
				head_rot = Vector3(0.30 * t, 0.0, 0.0)
				arm_r_rot = arm_r_rest.lerp(Vector3(-0.22, -0.10, -0.18), t)
				arm_l_rot = arm_l_rest.lerp(Vector3(0.10, -0.32, 0.22), t)
				arm_l_pos = arm_l_base.lerp(arm_l_base + Vector3(0.10, -0.06, -0.10), t)
				mount_rot = WEAPON_REST_ROT.lerp(Vector3(-1.42, 0.0, 0.0), t)
				leg_l_rot = Vector3(0.50 * t, 0.0, 0.14 * t)
				leg_r_rot = Vector3(-0.46 * t, 0.0, -0.14 * t)
				cape_rot = Vector3(-0.40 - 0.34 * t, 0.0, 0.0)
			elif p < 0.65:
				var t := act_t
				var peak := sin(t * PI)
				body_pos = body_base + Vector3(0.0, lerpf(-0.24, 0.24, t), lerpf(-0.20, 0.08, t))
				body_rot = Vector3(lerpf(-0.54, 0.36, t), lerpf(-0.16, 0.08, t), 0.0)
				body_scl = Vector3(1.0 - 0.12 * peak, 1.0 + 0.20 * peak, 1.0 - 0.12 * peak)
				head_rot = Vector3(lerpf(0.30, -0.22, t), 0.0, 0.0)
				arm_r_rot = Vector3(lerpf(-0.22, 2.48, t), 0.0, -0.14)
				arm_l_rot = Vector3(lerpf(0.10, 2.34, t), -0.44, 0.24)
				arm_l_pos = arm_l_base + Vector3(0.11, lerpf(-0.06, 0.10, t), -0.10)
				mount_rot = Vector3(-1.42, 0.0, 0.0).lerp(Vector3(-1.56, 0.0, 0.0), t)
				leg_l_rot = Vector3(lerpf(0.50, -0.28, t), 0.0, 0.08)
				leg_r_rot = Vector3(lerpf(-0.46, 0.32, t), 0.0, -0.08)
				cape_rot = Vector3(lerpf(-0.74, -0.18, t), 0.0, 0.0)
				plume_rot = Vector3(0.46 * t, 0.0, 0.0)
			else:
				var t := rec
				body_pos = (body_base + Vector3(0.0, 0.24, 0.08)).lerp(body.position, t)
				body_rot = Vector3(0.36, 0.08, 0.0).lerp(body.rotation, t)
				body_scl = Vector3(0.94, 1.10, 0.94).lerp(Vector3.ONE, t)
				head_rot = Vector3(-0.22, 0.0, 0.0).lerp(head_rot, t)
				arm_r_rot = Vector3(2.48, 0.0, -0.14).lerp(arm_r_rot, t)
				arm_l_rot = Vector3(2.34, -0.44, 0.24).lerp(arm_l_rot, t)
				arm_l_pos = (arm_l_base + Vector3(0.11, 0.10, -0.10)).lerp(arm_l_base, t)
				mount_rot = Vector3(-1.56, 0.0, 0.0).lerp(WEAPON_REST_ROT, t)
				leg_l_rot = Vector3(-0.28, 0.0, 0.08).lerp(leg_l_rot, t)
				leg_r_rot = Vector3(0.32, 0.0, -0.08).lerp(leg_r_rot, t)
				cape_rot = Vector3(-0.18, 0.0, 0.0).lerp(cape_rot, t)
				plume_rot = Vector3(0.46, 0.0, 0.0).lerp(plume_rot, t)

		_:
			_set_charge_fx_visible(false)
			return

	body.position = body_pos
	body.rotation = body_rot
	body.scale = body_scl
	if head != null:
		head.position = head_base
		head.rotation = head_rot
	if plume != null:
		plume.rotation = plume_rot
	if cape != null:
		cape.rotation = cape_rot
	arm_l.position = arm_l_pos
	arm_l.rotation = arm_l_rot
	arm_r.position = arm_r_pos
	arm_r.rotation = arm_r_rot
	if leg_l != null:
		leg_l.rotation = leg_l_rot
		leg_l.position.y = leg_l_y
	if leg_r != null:
		leg_r.rotation = leg_r_rot
		leg_r.position.y = leg_r_y
	if mount != null:
		mount.rotation = mount_rot

	_update_charge_fx(hero, c, act == "charge" or act == "slide" or act == "overhead" or act == "sunder" or c > 0.05)


# ==============================================================================
# PUBLIC API: swing()
# ==============================================================================
# Spawns a transient gold tapered arc smear matching 140-deg cleave, reverse
# 160-deg sweep, forward ground wedge for sunder, or slam burst, plus dust.
func swing(origin: Vector3, dir: Vector3, action: String, reach: float) -> void:
	_prune_fx_cap()
	var fwd := Vector3(dir.x, 0.0, dir.z)
	if fwd.length_squared() < 0.0001:
		fwd = Vector3(0.0, 0.0, -1.0)
	else:
		fwd = fwd.normalized()
	var r := maxf(reach, 0.8)
	var yaw := atan2(-fwd.x, -fwd.z)
	var act := action.to_lower()

	var root := Node3D.new()
	root.name = "HammerSwingFX_" + act
	add_child(root)
	_place_world_node(root, origin)
	root.rotation = Vector3(0.0, yaw, 0.0)

	var dust_mm: MultiMesh = null
	var spark_mm: MultiMesh = null
	var dust_items: Array[Dictionary] = []
	var spark_items: Array[Dictionary] = []
	var shader_mats: Array[ShaderMaterial] = []
	var ring_mi: MeshInstance3D = null
	var ring_mat: StandardMaterial3D = null
	var duration := 0.44

	match act:
		"sweep":
			# Reverse 160-deg arc: left (-80 deg) -> forward (0) -> right (+80 deg), outer rim matches reach (4.2m).
			var start_a := deg_to_rad(-80.0)
			var end_a := deg_to_rad(80.0)
			_build_arc_smear_stack(root, r * 0.38, r * 1.0, start_a, end_a, 0.56, shader_mats, 1.04, true)
			var ds := _spawn_arc_dust(root, r * 0.78, start_a, end_a, 11, dust_items, spark_items, true)
			dust_mm = ds[0]
			spark_mm = ds[1]
			duration = 0.45

		"sunder":
			# Forward ground wedge + concentric golden slam swirl + soft shock ring.
			_build_ground_wedge_stack(root, r * 1.0, shader_mats)
			var swirl := _make_slam_swirl(root, Vector3(0.0, 0.14, -r * 0.12), r * 0.48, shader_mats)
			swirl.rotation.y = 0.4
			ring_mat = _fresh_unshaded_mat(Color(0.96, 0.76, 0.28, 0.48), false)
			ring_mi = _add_mesh_node(root, _ring_mesh(), ring_mat, Vector3(0.0, 0.12, -r * 0.18))
			ring_mi.scale = Vector3(0.35, 0.16, 0.35)
			var ds := _spawn_wedge_dust(root, r * 0.96, 12, dust_items, spark_items)
			dust_mm = ds[0]
			spark_mm = ds[1]
			duration = 0.48

		"overhead":
			# Downward vertical crescent + ground slam swirl + dust ring.
			_build_arc_smear_stack(root, r * 0.30, r * 0.88, deg_to_rad(-65.0), deg_to_rad(65.0), 0.18, shader_mats, 0.90, false)
			var v_arc := _make_vertical_slam_arc(root, r * 0.88, shader_mats)
			v_arc.position = Vector3(0.0, 0.52, -r * 0.22)
			ring_mat = _fresh_unshaded_mat(Color(0.96, 0.74, 0.26, 0.52), false)
			ring_mi = _add_mesh_node(root, _ring_mesh(), ring_mat, Vector3(0.0, 0.10, -r * 0.52))
			ring_mi.scale = Vector3(0.3, 0.18, 0.3)
			var ds := _spawn_radial_dust(root, Vector3(0.0, 0.10, -r * 0.52), r * 0.50, 12, dust_items, spark_items)
			dust_mm = ds[0]
			spark_mm = ds[1]
			duration = 0.46

		"drive":
			# Narrow piercing forward ram smear.
			_build_ground_wedge_stack(root, r * 0.96, shader_mats, 0.55)
			var ds := _spawn_wedge_dust(root, r * 0.9, 8, dust_items, spark_items)
			dust_mm = ds[0]
			spark_mm = ds[1]
			duration = 0.36

		"upheaval":
			# Rising radial eruption swirl + heavy upward dust burst.
			_make_slam_swirl(root, Vector3(0.0, 0.22, -r * 0.30), r * 0.66, shader_mats)
			ring_mat = _fresh_unshaded_mat(Color(0.96, 0.76, 0.30, 0.52), false)
			ring_mi = _add_mesh_node(root, _ring_mesh(), ring_mat, Vector3(0.0, 0.16, -r * 0.30))
			ring_mi.scale = Vector3(0.32, 0.26, 0.32)
			var ds := _spawn_radial_dust(root, Vector3(0.0, 0.14, -r * 0.30), r * 0.58, 12, dust_items, spark_items)
			dust_mm = ds[0]
			spark_mm = ds[1]
			duration = 0.48

		_:
			# "cleave" default: 140-deg right (+70 deg) -> forward (0) -> left (-70 deg), outer rim matches reach (3.8m).
			var start_a := deg_to_rad(70.0)
			var end_a := deg_to_rad(-70.0)
			_build_arc_smear_stack(root, r * 0.40, r * 1.0, start_a, end_a, 0.60, shader_mats, 1.0, false)
			var ds := _spawn_arc_dust(root, r * 0.78, start_a, end_a, 10, dust_items, spark_items, false)
			dust_mm = ds[0]
			spark_mm = ds[1]
			duration = 0.42

	_active_fx.append({
		"kind": "swing",
		"root": root,
		"age": 0.0,
		"life": duration,
		"shader_mats": shader_mats,
		"ring_mi": ring_mi,
		"ring_mat": ring_mat,
		"ring_max": r * (0.27 if act == "sunder" else 0.50),
		"dust_mm": dust_mm,
		"spark_mm": spark_mm,
		"dust": dust_items,
		"sparks": spark_items,
	})
	set_process(true)


# ==============================================================================
# PUBLIC API: fault()
# ==============================================================================
# Creates a lasting jagged fractured-earth trench with raised raw stone slabs
# between world points a and b. Adds as child of self and returns handle.
func fault(a: Vector3, b: Vector3, rune: int = 0) -> Node3D:
	var r_idx := clampi(rune, 0, RUNE_COLORS.size() - 1)
	var rune_col: Color = RUNE_COLORS[r_idx]
	var core_col: Color = RUNE_CORES[r_idx]
	var emit_mul: float = RUNE_EMISSION[r_idx]

	var root := Node3D.new()
	root.name = "EarthFault_r%d" % r_idx
	add_child(root)
	_place_world_node(root, a)

	var delta_v := b - a
	delta_v.y = 0.0
	var seg_len := delta_v.length()
	if seg_len < 0.08:
		# Tiny endpoint cluster so callers always receive a clean visible handle.
		var stone_m := _stone_mat(0)
		for i in range(4):
			var ang := TAU * float(i) / 4.0 + 0.3
			var chip := _add_mesh_node(root, _rock_slab_mesh(i), stone_m, Vector3(cos(ang) * 0.22, 0.04, sin(ang) * 0.22))
			chip.scale = Vector3(0.24, 0.14, 0.20)
			chip.rotation = Vector3(0.25 * sin(ang), ang, 0.25 * cos(ang))
		return root

	var seed_val := int(absf(a.x * 73.1 + a.z * 131.7 + b.x * 37.3 + b.z * 97.9) * 100.0) + r_idx * 919
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var pts := _jagged_path(Vector3.ZERO, delta_v, seg_len, 0.36, rng)

	# Branching side hairline cracks matching 2.png panel 3 (merged into same 3 ribbon meshes).
	var branch_pts_list: Array = []
	for i in range(1, pts.size() - 1):
		if rng.randf() < 0.60:
			var p: Vector3 = pts[i]
			var tangent := (pts[i + 1] - pts[i - 1]).normalized()
			var side_sign := 1.0 if rng.randf() > 0.5 else -1.0
			var side := Vector3(-tangent.z, 0.0, tangent.x) * side_sign
			var b_dir := (side * 0.85 + tangent * rng.randf_range(-0.45, 0.45)).normalized()
			var b_len := rng.randf_range(0.32, 0.82)
			var mid := p + b_dir * (b_len * 0.52) + tangent * rng.randf_range(-0.14, 0.14)
			var tip := p + b_dir * b_len
			branch_pts_list.append([p, mid, tip])

	var st_chasm := SurfaceTool.new()
	var st_seam := SurfaceTool.new()
	var st_rim := SurfaceTool.new()
	st_chasm.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_seam.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_rim.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Main fault ribbons: tapered tips, soft edges, dark physical chasm framing a crisp thin seam.
	var chasm_w := 0.36 if r_idx > 0 else 0.32
	var seam_w := 0.13 if r_idx > 0 else 0.075
	var rim_w := 0.62 if r_idx > 0 else 0.48
	_append_polyline_ribbon(st_chasm, pts, chasm_w, 0.022, true, false)
	_append_polyline_ribbon(st_seam, pts, seam_w, 0.032, true, false)
	_append_polyline_ribbon(st_rim, pts, rim_w, 0.015, true, false)

	for bp in branch_pts_list:
		var bp_arr: Array[Vector3] = [bp[0], bp[1], bp[2]]
		_append_polyline_ribbon(st_chasm, bp_arr, 0.13, 0.019, false, true)
		_append_polyline_ribbon(st_seam, bp_arr, 0.048 if r_idx > 0 else 0.030, 0.028, false, true)
		if r_idx > 0:
			_append_polyline_ribbon(st_rim, bp_arr, 0.24, 0.014, false, true)

	st_chasm.generate_normals()
	st_seam.generate_normals()
	st_rim.generate_normals()

	var dark_mat := _cached_fault_mix_mat("fault_chasm", Color(0.03, 0.035, 0.055), 0.96, 0.42, 0.0, 3.0)
	dark_mat.render_priority = 1
	var rim_mat: ShaderMaterial
	var glow_mat: ShaderMaterial
	if r_idx == 0:
		# Physical unruned stone: muted dusty shadow/edge, zero emissive magic.
		rim_mat = _cached_fault_mix_mat("fault_lip_0", Color(0.24, 0.22, 0.19), 0.42, 0.08, 0.35, 3.0)
		glow_mat = _cached_fault_mix_mat("fault_seam_0", Color(0.54, 0.50, 0.43), 0.46, 0.18, 0.45, 3.6)
		glow_mat.render_priority = 2
	else:
		var rim_col := rune_col.lerp(Color(0.08, 0.10, 0.16), 0.28)
		rim_mat = _cached_fault_mix_mat("fault_lip_%d" % r_idx, rim_col, 0.36, 0.05, 0.35, 3.0)
		var sc := core_col.lerp(rune_col, 0.38)
		var sk := clampf(emit_mul + 0.18, 0.55, 0.86)
		var seam_col := Color(sc.r * sk, sc.g * sk, sc.b * sk, 1.0)
		glow_mat = _cached_fault_add_mat("fault_seam_%d" % r_idx, seam_col, 0.82, 0.12, 0.48, 4.1)

	var m_rim := st_rim.commit()
	var m_chasm := st_chasm.commit()
	var m_seam := st_seam.commit()
	if m_rim.get_surface_count() > 0:
		_add_mesh_node(root, m_rim, rim_mat)
	if m_chasm.get_surface_count() > 0:
		_add_mesh_node(root, m_chasm, dark_mat)
	if m_seam.get_surface_count() > 0:
		_add_mesh_node(root, m_seam, glow_mat)

	# Raised angular dark-slate curb stones lining both fractured edges of the crack.
	var stone_dark := _stone_mat(0)
	var stone_mid := _stone_mat(1)

	var st_stones_d := SurfaceTool.new()
	var st_stones_m := SurfaceTool.new()
	st_stones_d.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_stones_m.begin(Mesh.PRIMITIVE_TRIANGLES)

	var stone_step := 0.50
	for i in range(pts.size() - 1):
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var seg := p1 - p0
		var l := seg.length()
		if l < 0.01:
			continue
		var t_dir := seg / l
		var n_dir := Vector3(-t_dir.z, 0.0, t_dir.x)
		var count := maxi(1, int(ceilf(l / stone_step)))
		for j in range(count):
			var u := (float(j) + rng.randf_range(0.18, 0.82)) / float(count)
			var base_p := p0.lerp(p1, u)
			for side_sign: float in [-1.0, 1.0]:
				if rng.randf() < 0.18:
					continue
				var offset := rng.randf_range(0.16, 0.34)
				var sp := base_p + n_dir * (side_sign * offset)
				var sx := rng.randf_range(0.20, 0.44)
				var sy := rng.randf_range(0.08, 0.22)
				var sz := rng.randf_range(0.18, 0.38)
				var yaw := atan2(-t_dir.x, -t_dir.z) + rng.randf_range(-0.55, 0.55)
				var tilt := side_sign * rng.randf_range(-0.52, -0.18)
				var xform := Transform3D(
					Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), yaw, tilt)).scaled(Vector3(sx, sy, sz)),
					sp + Vector3(0.0, sy * 0.20, 0.0)
				)
				if rng.randf() < 0.56:
					_append_faceted_rock(st_stones_d, xform, rng)
				else:
					_append_faceted_rock(st_stones_m, xform, rng)
				# Scattered loose outer rubble chips.
				if rng.randf() < 0.34:
					var cp := base_p + n_dir * (side_sign * rng.randf_range(0.42, 0.84))
					var cs := rng.randf_range(0.08, 0.17)
					var cx := Transform3D(
						Basis.from_euler(Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0.0, TAU), rng.randf_range(-0.6, 0.6))).scaled(Vector3(cs * 1.2, cs * 0.62, cs)),
						cp + Vector3(0.0, cs * 0.22, 0.0)
					)
					_append_faceted_rock(st_stones_m, cx, rng)

	st_stones_d.generate_normals()
	st_stones_m.generate_normals()
	var m_d := st_stones_d.commit()
	var m_m := st_stones_m.commit()
	if m_d.get_surface_count() > 0:
		_add_mesh_node(root, m_d, stone_dark)
	if m_m.get_surface_count() > 0:
		_add_mesh_node(root, m_m, stone_mid)

	return root


# ==============================================================================
# PUBLIC API: erupt()
# ==============================================================================
# Spawns temporary animated stone slabs bursting up along segment a -> b
# (matching 2.png middle), fading out after 0.55s and freeing automatically.
func erupt(a: Vector3, b: Vector3, rune: int = 0) -> void:
	_prune_kind_cap("erupt", MAX_ACTIVE_ERUPTS)
	_prune_fx_cap()
	var r_idx := clampi(rune, 0, RUNE_COLORS.size() - 1)
	var rune_col: Color = RUNE_COLORS[r_idx]
	var core_col: Color = RUNE_CORES[r_idx]
	var emit_mul: float = RUNE_EMISSION[r_idx]

	var root := Node3D.new()
	root.name = "EarthErupt_r%d" % r_idx
	add_child(root)
	_place_world_node(root, a)

	var delta_v := b - a
	delta_v.y = 0.0
	var seg_len := delta_v.length()
	var dir := delta_v.normalized() if seg_len >= 0.08 else Vector3(0.0, 0.0, -1.0)
	var right := Vector3(-dir.z, 0.0, dir.x)
	var safe_len := maxf(seg_len, 0.4)

	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(a.x * 53.3 + a.z * 97.1 + b.x * 29.7 + b.z * 61.9) * 100.0) + int(Time.get_ticks_usec() % 65521) + r_idx * 997

	var pts := _jagged_path(Vector3.ZERO, dir * safe_len, safe_len, 0.34, rng)

	# Restrained tapered seam + soft blend_mix glow wash so 6 simultaneous detonations stay crisp, not white.
	var seam_mat: ShaderMaterial
	var glow_mat: ShaderMaterial
	var seam_base_a: float
	var glow_base_a: float
	var shard_mat: StandardMaterial3D
	if r_idx == 0:
		seam_mat = _fresh_fault_mix_mat(Color(0.58, 0.54, 0.46), 0.72, 0.22, 0.35, 3.8)
		seam_mat.render_priority = 2
		glow_mat = _fresh_fault_mix_mat(Color(0.20, 0.20, 0.24), 0.42, 0.05, 0.25, 3.0)
		seam_base_a = 0.72
		glow_base_a = 0.42
		shard_mat = _fresh_unshaded_mat(Color(0.36, 0.38, 0.44, 0.92), false)
	else:
		var sc := core_col.lerp(rune_col, 0.34)
		var sk := clampf(emit_mul + 0.22, 0.62, 0.92)
		var s_col := Color(sc.r * sk, sc.g * sk, sc.b * sk, 1.0)
		seam_mat = _fresh_fault_add_mat(s_col, 0.86, 0.14, 0.32, 4.2)
		glow_mat = _fresh_fault_mix_mat(rune_col.lerp(Color(0.08, 0.10, 0.16), 0.24), 0.46, 0.04, 0.30, 3.2)
		seam_base_a = 0.86
		glow_base_a = 0.46
		shard_mat = _fresh_emissive_mat(core_col, rune_col, emit_mul * 1.05, 0.86)

	var slab_mat := _fresh_stone_fade_mat(r_idx)
	var dust_col := Color(0.50, 0.47, 0.42, 0.38) if r_idx == 0 else Color(0.38, 0.42, 0.50, 0.38).lerp(Color(rune_col.r, rune_col.g, rune_col.b, 0.38), 0.24)
	var dust_mat := _fresh_unshaded_mat(dust_col, false)

	var seam_mi := _add_mesh_node(root, _polyline_ribbon_mesh(pts, 0.40 if r_idx > 0 else 0.28, 0.042, true), seam_mat)
	var glow_mi := _add_mesh_node(root, _polyline_ribbon_mesh(pts, 1.02 if r_idx > 0 else 0.68, 0.022, true), glow_mat)

	# MultiMesh-batched jagged angular slate wedge slabs erupting along a wave from a -> b (2.png middle).
	var slab_count := clampi(int(round(safe_len * 2.0)), 6, 14)
	var slab_mm := MultiMesh.new()
	slab_mm.transform_format = MultiMesh.TRANSFORM_3D
	slab_mm.mesh = _rock_slab_mesh(0)
	slab_mm.instance_count = slab_count
	var slab_mmi := _add_multimesh_node(root, slab_mm, slab_mat)
	slab_mmi.custom_aabb = AABB(Vector3(-safe_len - 3.0, -1.0, -safe_len - 3.0), Vector3(safe_len * 2.0 + 6.0, 6.0, safe_len * 2.0 + 6.0))

	var slabs: Array[Dictionary] = []
	var yaw_base := atan2(-dir.x, -dir.z)
	for i in range(slab_count):
		var u := (float(i) + rng.randf_range(0.08, 0.92)) / float(slab_count)
		var base_p := _sample_polyline(pts, u)
		var side_sign := -1.0 if (i % 2 == 0) else 1.0
		var pos := base_p + right * (side_sign * rng.randf_range(0.14, 0.42))
		var target_scale := Vector3(
			rng.randf_range(0.30, 0.62),
			rng.randf_range(0.68, 1.44),
			rng.randf_range(0.14, 0.28)
		)
		var base_rot := Vector3(
			rng.randf_range(-0.32, 0.32),
			yaw_base + rng.randf_range(-0.48, 0.48),
			side_sign * rng.randf_range(-0.76, -0.24)
		)
		slab_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.01), pos))
		slabs.append({
			"base_pos": pos,
			"base_rot": base_rot,
			"scale": target_scale,
			"delay": u * 0.14,
			"peak_y": rng.randf_range(0.72, 1.65),
			"drift_x": side_sign * rng.randf_range(0.24, 0.80),
			"spin": Vector3(rng.randf_range(-2.0, 2.0), rng.randf_range(-1.2, 1.2), side_sign * rng.randf_range(-2.6, -0.8)),
			"right": right,
		})

	# MultiMesh-batched smoky dust clouds hugging the erupting fissure.
	var puff_count := clampi(int(round(safe_len * 1.4)), 5, 10)
	var puff_mm := MultiMesh.new()
	puff_mm.transform_format = MultiMesh.TRANSFORM_3D
	puff_mm.mesh = _dust_puff_mesh()
	puff_mm.instance_count = puff_count
	var puff_mmi := _add_multimesh_node(root, puff_mm, dust_mat)
	puff_mmi.custom_aabb = slab_mmi.custom_aabb

	var puffs: Array[Dictionary] = []
	for i in range(puff_count):
		var u := (float(i) + rng.randf_range(0.0, 1.0)) / float(puff_count)
		var base_p := _sample_polyline(pts, u)
		var side_sign := 1.0 if rng.randf() > 0.5 else -1.0
		var p_pos := base_p + right * (side_sign * rng.randf_range(0.20, 0.65)) + Vector3(0.0, 0.16, 0.0)
		var end_s := rng.randf_range(0.62, 1.18)
		puff_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.14), p_pos))
		puffs.append({
			"base_pos": p_pos,
			"vel": right * (side_sign * rng.randf_range(0.7, 1.7)) + Vector3(0.0, rng.randf_range(0.7, 1.5), 0.0),
			"end_s": end_s,
			"delay": u * 0.13,
		})

	# MultiMesh-batched shards shooting upward along the trench.
	var shard_count := clampi(int(round(safe_len * 1.1)), 4, 9)
	var shard_mm := MultiMesh.new()
	shard_mm.transform_format = MultiMesh.TRANSFORM_3D
	shard_mm.mesh = _spark_mesh()
	shard_mm.instance_count = shard_count
	var shard_mmi := _add_multimesh_node(root, shard_mm, shard_mat)
	shard_mmi.custom_aabb = slab_mmi.custom_aabb

	var shards: Array[Dictionary] = []
	for i in range(shard_count):
		var u := rng.randf()
		var base_p := _sample_polyline(pts, u) + Vector3(0.0, 0.15, 0.0)
		var s_vel := Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(3.0, 5.8), rng.randf_range(-1.5, 1.5))
		shard_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), base_p))
		shards.append({
			"pos": base_p,
			"vel": s_vel,
			"rot": Vector3(rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU), 0.0),
			"delay": u * 0.12,
		})

	_active_fx.append({
		"kind": "erupt",
		"root": root,
		"age": 0.0,
		"life": ERUPT_TOTAL_LIFE,
		"seam_mi": seam_mi,
		"glow_mi": glow_mi,
		"seam_mat": seam_mat,
		"glow_mat": glow_mat,
		"seam_base_a": seam_base_a,
		"glow_base_a": glow_base_a,
		"slab_mat": slab_mat,
		"dust_mat": dust_mat,
		"shard_mat": shard_mat,
		"shard_base_a": shard_mat.albedo_color.a,
		"slab_mm": slab_mm,
		"puff_mm": puff_mm,
		"shard_mm": shard_mm,
		"slabs": slabs,
		"puffs": puffs,
		"shards": shards,
		"base_slab_col": slab_mat.albedo_color,
		"base_dust_col": dust_mat.albedo_color,
	})
	set_process(true)


# ==============================================================================
# PUBLIC API: arc()
# ==============================================================================
# Spawns a crisp temporary jagged lightning bolt between world points a and b
# (matching 2.png top). Crossed quad geometry reads sharply from every angle.
func arc(a: Vector3, b: Vector3) -> void:
	_prune_kind_cap("arc", MAX_ACTIVE_ARCS)
	_prune_fx_cap()
	var root := Node3D.new()
	root.name = "LightningArcFX"
	add_child(root)
	_place_world_node(root, a)

	var end_local := b - a
	var dist := end_local.length()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(a.x * 41.7 + a.z * 83.1 + b.x * 19.3 + b.z * 67.7) * 100.0) + int(Time.get_ticks_usec() % 65521)

	var core_mat := _fresh_unshaded_mat(Color(0.78, 0.92, 1.0, 0.78), true)
	var mid_mat := _fresh_unshaded_mat(Color(0.32, 0.66, 0.98, 0.66), true)
	var halo_mat := _fresh_unshaded_mat(Color(0.42, 0.34, 0.92, 0.24), true)

	if dist < 0.06:
		var flash := _add_mesh_node(root, _sphere_mesh(0.12), core_mat)
		_active_fx.append({
			"kind": "arc",
			"root": root,
			"age": 0.0,
			"life": 0.18,
			"core_mat": core_mat,
			"mid_mat": mid_mat,
			"halo_mat": halo_mat,
			"flash_a": flash,
			"flash_b": null,
		})
		set_process(true)
		return

	var main_pts := _lightning_path(Vector3.ZERO, end_local, dist, 0.38, rng)
	var st_halo := SurfaceTool.new()
	var st_mid := SurfaceTool.new()
	var st_core := SurfaceTool.new()
	st_halo.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_mid.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_core.begin(Mesh.PRIMITIVE_TRIANGLES)

	_append_crossed_bolt_polyline(st_halo, main_pts, 0.22, false)
	_append_crossed_bolt_polyline(st_mid, main_pts, 0.10, false)
	_append_crossed_bolt_polyline(st_core, main_pts, 0.042, false)

	# Forking side mini-bolts merged into the same 3 meshes (matching 2.png top).
	var branch_count := clampi(int(round(dist * 0.42)), 2, 5)
	var tangent := end_local / dist
	var perp := tangent.cross(Vector3.UP)
	perp = Vector3.RIGHT if perp.length_squared() < 0.01 else perp.normalized()
	for i in range(branch_count):
		var idx := rng.randi_range(1, maxi(1, main_pts.size() - 2))
		var bp0: Vector3 = main_pts[idx]
		var side := 1.0 if rng.randf() > 0.5 else -1.0
		var b_dir := (tangent * rng.randf_range(0.3, 0.75) + perp * (side * rng.randf_range(0.55, 1.0)) + Vector3.UP * rng.randf_range(-0.18, 0.30)).normalized()
		var b_len := clampf(dist * rng.randf_range(0.12, 0.26), 0.5, 2.0)
		var b_pts := _lightning_path(bp0, bp0 + b_dir * b_len, b_len, 0.24, rng)
		_append_crossed_bolt_polyline(st_mid, b_pts, 0.062, true)
		_append_crossed_bolt_polyline(st_core, b_pts, 0.025, true)

	st_halo.generate_normals()
	st_mid.generate_normals()
	st_core.generate_normals()
	_add_mesh_node(root, st_halo.commit(), halo_mat)
	_add_mesh_node(root, st_mid.commit(), mid_mat)
	_add_mesh_node(root, st_core.commit(), core_mat)

	var flash_a := _add_mesh_node(root, _sphere_mesh(0.10), mid_mat, Vector3.ZERO)
	var flash_b := _add_mesh_node(root, _sphere_mesh(0.12), mid_mat, end_local)

	_active_fx.append({
		"kind": "arc",
		"root": root,
		"age": 0.0,
		"life": ARC_TOTAL_LIFE,
		"core_mat": core_mat,
		"mid_mat": mid_mat,
		"halo_mat": halo_mat,
		"flash_a": flash_a,
		"flash_b": flash_b,
	})
	set_process(true)


# ==============================================================================
# ACTIVE EFFECT TICKING
# ==============================================================================
func _tick_fx(dt: float) -> void:
	for i in range(_active_fx.size() - 1, -1, -1):
		var fx: Dictionary = _active_fx[i]
		var age: float = float(fx["age"]) + dt
		var life: float = float(fx["life"])
		var root: Node3D = fx["root"] as Node3D

		if root == null or not is_instance_valid(root) or age >= life:
			if root != null and is_instance_valid(root):
				root.queue_free()
			_active_fx.remove_at(i)
			continue

		fx["age"] = age
		var u := clampf(age / life, 0.0, 1.0)
		match String(fx["kind"]):
			"swing":
				_tick_swing(fx, u, dt)
			"erupt":
				_tick_erupt(fx, age, dt)
			"arc":
				_tick_arc(fx, u)


func _tick_swing(fx: Dictionary, u: float, dt: float) -> void:
	var sweep_p := clampf(u * 1.44, 0.0, 1.0)
	var fade := 1.0 if u < 0.28 else clampf(pow(1.0 - (u - 0.28) / 0.72, 1.45), 0.0, 1.0)
	var mats: Array = fx["shader_mats"]
	for m in mats:
		var sm := m as ShaderMaterial
		if sm != null:
			sm.set_shader_parameter("progress", sweep_p)
			var base_a := float(sm.get_meta("base_alpha", 1.0))
			sm.set_shader_parameter("alpha_mul", base_a * fade)

	var ring_mi: MeshInstance3D = fx["ring_mi"] as MeshInstance3D
	var ring_mat: StandardMaterial3D = fx["ring_mat"] as StandardMaterial3D
	if ring_mi != null and ring_mat != null:
		var max_r := float(fx["ring_max"])
		var re := _ease_out_cubic(u)
		var r := lerpf(0.28, max_r, re)
		ring_mi.scale = Vector3(r, lerpf(0.24, 0.05, re), r)
		var rc := ring_mat.albedo_color
		rc.a = clampf(pow(1.0 - u, 1.55) * 0.44, 0.0, 1.0)
		ring_mat.albedo_color = rc

	var dust_mm: MultiMesh = fx["dust_mm"] as MultiMesh
	var dust: Array = fx["dust"]
	if dust_mm != null:
		for i in range(dust.size()):
			var d_item: Dictionary = dust[i]
			var vel: Vector3 = d_item["vel"]
			vel.x *= exp(-2.8 * dt)
			vel.z *= exp(-2.8 * dt)
			vel.y = maxf(vel.y - 1.2 * dt, 0.05)
			d_item["vel"] = vel
			var pos: Vector3 = d_item["pos"]
			pos += vel * dt
			d_item["pos"] = pos
			var delay := float(d_item["delay"])
			var lu := clampf((u - delay) / maxf(0.2, 1.0 - delay), 0.0, 1.0)
			var s := lerpf(0.16, float(d_item["end_s"]), _ease_out_cubic(lu))
			dust_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), pos))
			var col: Color = d_item["col"]
			col.a = clampf(sin(lu * PI) * 0.42 * (1.0 - u * 0.35), 0.0, 1.0)
			dust_mm.set_instance_color(i, col)

	var spark_mm: MultiMesh = fx["spark_mm"] as MultiMesh
	var sparks: Array = fx["sparks"]
	if spark_mm != null:
		for i in range(sparks.size()):
			var sp: Dictionary = sparks[i]
			var svel: Vector3 = sp["vel"]
			svel.y -= 14.0 * dt
			sp["vel"] = svel
			var spos: Vector3 = sp["pos"]
			spos += svel * dt
			if spos.y < 0.04:
				spos.y = 0.04
				svel.y = absf(svel.y) * 0.3
				sp["vel"] = svel
			sp["pos"] = spos
			var srot: Vector3 = sp["rot"]
			srot += Vector3(6.0, 9.0, 7.0) * dt
			sp["rot"] = srot
			var ss := maxf(0.01, (1.0 - u) * float(sp["size"]))
			spark_mm.set_instance_transform(i, Transform3D(Basis.from_euler(srot).scaled(Vector3(ss, ss * 1.4, ss * 0.65)), spos))


func _tick_erupt(fx: Dictionary, age: float, dt: float) -> void:
	# Slabs burst up rapidly, hang violently, then settle/fade cleanly after 0.55s.
	var fade := 1.0
	if age > ERUPT_HOLD_TIME:
		fade = clampf(1.0 - (age - ERUPT_HOLD_TIME) / (ERUPT_TOTAL_LIFE - ERUPT_HOLD_TIME), 0.0, 1.0)

	var seam_mat := fx["seam_mat"] as ShaderMaterial
	if seam_mat != null:
		var pulse := 1.0 if age < 0.14 else lerpf(1.0, 0.72, clampf((age - 0.14) / 0.25, 0.0, 1.0))
		seam_mat.set_shader_parameter("alpha_mul", float(fx["seam_base_a"]) * pulse * fade)

	var glow_mat := fx["glow_mat"] as ShaderMaterial
	if glow_mat != null:
		glow_mat.set_shader_parameter("alpha_mul", float(fx["glow_base_a"]) * fade)

	var slab_mat := fx["slab_mat"] as StandardMaterial3D
	if slab_mat != null:
		var base_sc: Color = fx["base_slab_col"]
		slab_mat.albedo_color = Color(base_sc.r, base_sc.g, base_sc.b, fade)

	var dust_mat := fx["dust_mat"] as StandardMaterial3D
	if dust_mat != null:
		var base_dc: Color = fx["base_dust_col"]
		var d_in := clampf(age / 0.14, 0.0, 1.0)
		dust_mat.albedo_color = Color(base_dc.r, base_dc.g, base_dc.b, base_dc.a * d_in * fade)

	var shard_mat := fx["shard_mat"] as StandardMaterial3D
	if shard_mat != null:
		var shc := shard_mat.albedo_color
		shc.a = float(fx["shard_base_a"]) * fade
		shard_mat.albedo_color = shc

	var slab_mm: MultiMesh = fx["slab_mm"] as MultiMesh
	var slabs: Array = fx["slabs"]
	if slab_mm != null:
		var shrink := lerpf(1.0, 0.55, 1.0 - fade)
		for i in range(slabs.size()):
			var s_item: Dictionary = slabs[i]
			var local_t := maxf(0.0, age - float(s_item["delay"]))
			var pop := _ease_out_cubic(clampf(local_t / 0.14, 0.0, 1.0))
			var drop := 0.0
			if local_t > 0.24:
				var fall_u := clampf((local_t - 0.24) / 0.66, 0.0, 1.0)
				drop = fall_u * fall_u
			var h_off := float(s_item["peak_y"]) * pop * (1.0 - drop * 0.72)
			var out_off := float(s_item["drift_x"]) * (pop * 0.45 + drop * 0.65)
			var right: Vector3 = s_item["right"]
			var bp: Vector3 = s_item["base_pos"]
			var pos := bp + Vector3(0.0, h_off, 0.0) + right * out_off
			var ts: Vector3 = s_item["scale"]
			var scl := ts * (0.12 + 0.88 * pop) * shrink
			var brot: Vector3 = s_item["base_rot"]
			var spin: Vector3 = s_item["spin"]
			slab_mm.set_instance_transform(i, Transform3D(Basis.from_euler(brot + spin * (local_t * 0.65)).scaled(scl), pos))

	var puff_mm: MultiMesh = fx["puff_mm"] as MultiMesh
	var puffs: Array = fx["puffs"]
	if puff_mm != null:
		for i in range(puffs.size()):
			var p_item: Dictionary = puffs[i]
			var local_t := maxf(0.0, age - float(p_item["delay"]))
			var u := clampf(local_t / 0.72, 0.0, 1.0)
			var vel: Vector3 = p_item["vel"]
			var bp: Vector3 = p_item["base_pos"]
			var pos := bp + vel * (_ease_out_cubic(u) * 0.50)
			var s := lerpf(0.16, float(p_item["end_s"]), _ease_out_cubic(u))
			puff_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), pos))

	var shard_mm: MultiMesh = fx["shard_mm"] as MultiMesh
	var shards: Array = fx["shards"]
	if shard_mm != null:
		var s_scl := Vector3(0.07, 0.24, 0.07) * maxf(0.05, fade)
		for i in range(shards.size()):
			var sh: Dictionary = shards[i]
			var local_t := age - float(sh["delay"])
			if local_t < 0.0:
				shard_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), sh["pos"]))
				continue
			var vel: Vector3 = sh["vel"]
			vel.y -= 16.0 * dt
			sh["vel"] = vel
			var pos: Vector3 = sh["pos"]
			pos += vel * dt
			if pos.y < 0.04:
				pos.y = 0.04
				vel.y = absf(vel.y) * 0.25
				sh["vel"] = vel
			sh["pos"] = pos
			var srot: Vector3 = sh["rot"]
			srot += Vector3(8.0, 5.0, 10.0) * dt
			sh["rot"] = srot
			shard_mm.set_instance_transform(i, Transform3D(Basis.from_euler(srot).scaled(s_scl), pos))


func _tick_arc(fx: Dictionary, u: float) -> void:
	# Crisp electric strobe with restrained restrike so chained arcs stay cyan/lavender, not white.
	var flicker := 1.0
	if u > 0.24 and u < 0.36:
		flicker = 0.38
	elif u > 0.52:
		flicker = clampf(pow(1.0 - (u - 0.52) / 0.48, 1.35), 0.0, 1.0)
	var core_mat := fx["core_mat"] as StandardMaterial3D
	var mid_mat := fx["mid_mat"] as StandardMaterial3D
	var halo_mat := fx["halo_mat"] as StandardMaterial3D
	if core_mat != null:
		core_mat.albedo_color.a = clampf(0.78 * flicker, 0.0, 1.0)
	if mid_mat != null:
		mid_mat.albedo_color.a = clampf(0.66 * flicker, 0.0, 1.0)
	if halo_mat != null:
		halo_mat.albedo_color.a = clampf(0.24 * flicker, 0.0, 1.0)
	var flash_a: MeshInstance3D = fx["flash_a"] as MeshInstance3D
	var flash_b: MeshInstance3D = fx["flash_b"] as MeshInstance3D
	var f_s := lerpf(0.95, 0.22, u) * (0.75 + 0.30 * flicker)
	if flash_a != null:
		flash_a.scale = Vector3.ONE * f_s
	if flash_b != null:
		flash_b.scale = Vector3.ONE * (f_s * 1.1)


# ==============================================================================
# CHARGE AURA ON HAMMER HEAD (matches 1.png bottom)
# ==============================================================================
func _ensure_charge_fx() -> void:
	if _charge_root != null:
		return
	_charge_root = Node3D.new()
	_charge_root.name = "HammerChargeAura"
	_charge_root.visible = false
	add_child(_charge_root)

	_charge_core_mat = _fresh_unshaded_mat(Color(1.0, 0.94, 0.58, 0.42), true)
	_charge_halo_mat = _fresh_unshaded_mat(Color(1.0, 0.68, 0.16, 0.28), true)
	_charge_ring_mat = _fresh_unshaded_mat(Color(1.0, 0.85, 0.32, 0.55), true)

	_charge_core = _add_mesh_node(_charge_root, _sphere_mesh(0.44), _charge_core_mat)
	_charge_halo = _add_mesh_node(_charge_root, _sphere_mesh(0.68), _charge_halo_mat)
	_charge_ring = _add_mesh_node(_charge_root, _ring_mesh(), _charge_ring_mat)
	_charge_ring.rotation_degrees = Vector3(18.0, 0.0, 0.0)

	var chip_mat := _stone_mat(1)
	for i in range(6):
		var cm := _add_mesh_node(_charge_root, _rock_slab_mesh(i % 4), chip_mat)
		cm.scale = Vector3.ONE * _rng.randf_range(0.09, 0.16)
		_charge_chips.append(cm)


func _set_charge_fx_visible(vis: bool) -> void:
	_charge_visible = vis
	if _charge_root != null:
		_charge_root.visible = vis
	if vis:
		set_process(true)


func _update_charge_fx(hero, charge: float, active_flag: bool) -> void:
	if not active_flag or charge <= 0.04 or not is_inside_tree():
		_set_charge_fx_visible(false)
		return
	var h_node: Node3D = hero.get("_hammer_node") as Node3D
	if h_node == null or not h_node.is_inside_tree():
		_set_charge_fx_visible(false)
		return
	var h_head: Node3D = h_node.get_node_or_null("HammerHead") as Node3D
	var target: Node3D = h_head if h_head != null else h_node
	_ensure_charge_fx()
	_charge_root.global_position = target.global_position
	_set_charge_fx_visible(true)

	var pulse := 1.0 + sin(_time * 16.0) * 0.12
	var k := clampf(charge, 0.0, 1.0)
	_charge_core.scale = Vector3.ONE * (0.65 + 0.55 * k) * pulse
	_charge_halo.scale = Vector3.ONE * (0.72 + 0.65 * k) * pulse
	_charge_ring.scale = Vector3(0.55 + 0.45 * k, 0.35, 0.55 + 0.45 * k) * pulse
	_charge_ring.rotation.y = _time * 3.8
	_charge_core_mat.albedo_color.a = 0.22 + 0.32 * k
	_charge_halo_mat.albedo_color.a = 0.14 + 0.26 * k
	_charge_ring_mat.albedo_color.a = 0.25 + 0.45 * k

	# Orbiting floating stone pebbles around charged hammer head (matches 1.png bottom).
	for i in range(_charge_chips.size()):
		var cm := _charge_chips[i]
		var ang := TAU * float(i) / float(_charge_chips.size()) + _time * (2.6 + k * 2.2)
		var rad := 0.52 + 0.36 * k + sin(_time * 4.5 + float(i) * 1.9) * 0.08
		var y_off := sin(_time * 3.2 + float(i) * 2.3) * (0.28 + 0.18 * k)
		cm.position = Vector3(cos(ang) * rad, y_off, sin(ang) * rad)
		cm.rotation = Vector3(_time * 2.1 + float(i), ang, _time * 1.7)
		cm.scale = Vector3.ONE * (0.08 + 0.08 * k) * (0.85 + 0.25 * float(i % 2))


# ==============================================================================
# SWING SMEAR & DUST BUILDERS
# ==============================================================================
func _build_arc_smear_stack(root: Node3D, inner_r: float, outer_r: float, start_a: float, end_a: float, y_base: float, shader_mats: Array[ShaderMaterial], bright: float, is_sweep: bool) -> void:
	# Layer 0: warm ochre translucent wash ribbon (blend_mix) keeping dark courtyard visible.
	var wash_mat := _fresh_wash_mat(Color(0.68, 0.44, 0.14, 1.0), 0.36 * bright)
	_add_mesh_node(root, _arc_ribbon_mesh(inner_r * 0.90, outer_r * 1.01, start_a, end_a, 34, 0.02), wash_mat, Vector3(0.0, y_base - 0.08, 0.0))
	shader_mats.append(wash_mat)

	# Layer 1: rich saturated gold/amber streak body (blend_mix so it reads gold, never clipped white).
	var body_core := Color(1.0, 0.86, 0.36, 1.0) if not is_sweep else Color(1.0, 0.90, 0.44, 1.0)
	var body_edge := Color(0.88, 0.40, 0.05, 1.0) if not is_sweep else Color(0.94, 0.46, 0.08, 1.0)
	var mid_mat := _fresh_swing_mat(body_core, body_edge, 28.0 if not is_sweep else 24.0, 0.88 * bright)
	var mid_mi := _add_mesh_node(root, _arc_ribbon_mesh(inner_r, outer_r, start_a, end_a, 36, 0.08), mid_mat, Vector3(0.0, y_base, 0.0))
	mid_mi.rotation.x = 0.05 if not is_sweep else 0.06
	shader_mats.append(mid_mat)

	# Layer 2: restrained golden leading-edge outer crescent (blend_add capped so gl_compatibility stays gold).
	var rim_mat := _fresh_swing_rim_mat(Color(1.0, 0.92, 0.56, 1.0), Color(0.96, 0.58, 0.12, 1.0), 18.0, 0.52 * bright)
	_add_mesh_node(root, _arc_ribbon_mesh(outer_r * 0.72, outer_r * 1.015, start_a, end_a, 34, 0.04), rim_mat, Vector3(0.0, y_base + 0.09, 0.0))
	shader_mats.append(rim_mat)


func _build_ground_wedge_stack(root: Node3D, reach: float, shader_mats: Array[ShaderMaterial], width_mul: float = 1.0) -> void:
	var half_w := reach * 0.38 * width_mul
	var outer_mat := _fresh_wedge_mat(Color(1.0, 0.86, 0.38, 1.0), Color(0.86, 0.40, 0.06, 1.0), 20.0, 0.80)
	_add_mesh_node(root, _wedge_mesh(reach, half_w, 16), outer_mat, Vector3(0.0, 0.08, 0.0))
	shader_mats.append(outer_mat)

	var core_mat := _fresh_wedge_mat(Color(1.0, 0.92, 0.56, 1.0), Color(0.96, 0.62, 0.14, 1.0), 12.0, 0.62)
	_add_mesh_node(root, _wedge_mesh(reach * 0.98, half_w * 0.44, 14), core_mat, Vector3(0.0, 0.11, 0.0))
	shader_mats.append(core_mat)


func _make_slam_swirl(root: Node3D, pos: Vector3, radius: float, shader_mats: Array[ShaderMaterial]) -> MeshInstance3D:
	var mat := _fresh_swing_mat(Color(1.0, 0.86, 0.40, 1.0), Color(0.90, 0.44, 0.08, 1.0), 24.0, 0.82)
	shader_mats.append(mat)
	return _add_mesh_node(root, _arc_ribbon_mesh(radius * 0.28, radius, 0.0, TAU * 0.94, 32, 0.04), mat, pos)


func _make_vertical_slam_arc(root: Node3D, radius: float, shader_mats: Array[ShaderMaterial]) -> MeshInstance3D:
	var mat := _fresh_swing_mat(Color(1.0, 0.88, 0.46, 1.0), Color(0.92, 0.48, 0.08, 1.0), 18.0, 0.84)
	shader_mats.append(mat)
	var mi := _add_mesh_node(root, _arc_ribbon_mesh(radius * 0.44, radius, deg_to_rad(-25.0), deg_to_rad(135.0), 24, 0.05), mat)
	mi.rotation_degrees = Vector3(0.0, 0.0, -90.0)
	return mi


func _make_dust_multimesh(root: Node3D, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _dust_puff_mesh()
	mm.instance_count = count
	var mmi := _add_multimesh_node(root, mm, _cached_vcolor_unshaded_mat("swing_dust_vcol", false))
	mmi.custom_aabb = AABB(Vector3(-12.0, -2.0, -12.0), Vector3(24.0, 8.0, 24.0))
	return mm


func _make_spark_multimesh(root: Node3D, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _spark_mesh()
	mm.instance_count = count
	var mmi := _add_multimesh_node(root, mm, _cached_emissive_mat("swing_spark", Color(1.0, 0.90, 0.50), Color(0.96, 0.56, 0.10), 0.92, 0.88))
	mmi.custom_aabb = AABB(Vector3(-12.0, -2.0, -12.0), Vector3(24.0, 8.0, 24.0))
	return mm


func _spawn_arc_dust(root: Node3D, radius: float, start_a: float, end_a: float, count: int, dust_out: Array[Dictionary], spark_out: Array[Dictionary], reverse: bool) -> Array:
	var dust_mm := _make_dust_multimesh(root, count)
	var spark_count := (count + 1) / 2
	var spark_mm := _make_spark_multimesh(root, spark_count)
	var s_idx := 0
	for i in range(count):
		var t := float(i) / maxf(1.0, float(count - 1))
		var ang := lerpf(start_a, end_a, t)
		var r_j := radius * _rng.randf_range(0.78, 1.06)
		var pos := Vector3(sin(ang) * r_j, _rng.randf_range(0.08, 0.24), -cos(ang) * r_j)
		var radial := Vector3(sin(ang), 0.0, -cos(ang))
		var tang := Vector3(cos(ang), 0.0, sin(ang)) * (1.0 if reverse else -1.0)
		var col := Color(0.56, 0.48, 0.36, 0.0)
		dust_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.16), pos))
		dust_mm.set_instance_color(i, col)
		dust_out.append({
			"pos": pos,
			"col": col,
			"vel": radial * _rng.randf_range(1.1, 2.5) + tang * _rng.randf_range(0.6, 1.6) + Vector3(0.0, _rng.randf_range(0.5, 1.2), 0.0),
			"end_s": _rng.randf_range(0.48, 0.88),
			"delay": t * 0.22,
		})
		if i % 2 == 0 and s_idx < spark_count:
			var sp_pos := pos + Vector3(0.0, 0.32, 0.0)
			spark_mm.set_instance_transform(s_idx, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.08), sp_pos))
			spark_out.append({
				"pos": sp_pos,
				"rot": Vector3.ZERO,
				"vel": radial * _rng.randf_range(3.2, 6.2) + tang * _rng.randf_range(1.4, 3.4) + Vector3(0.0, _rng.randf_range(2.0, 4.2), 0.0),
				"size": _rng.randf_range(0.07, 0.13),
			})
			s_idx += 1
	return [dust_mm, spark_mm]


func _spawn_wedge_dust(root: Node3D, reach: float, count: int, dust_out: Array[Dictionary], spark_out: Array[Dictionary]) -> Array:
	var dust_mm := _make_dust_multimesh(root, count)
	var spark_count := (count + 1) / 2
	var spark_mm := _make_spark_multimesh(root, spark_count)
	var s_idx := 0
	for i in range(count):
		var t := float(i) / maxf(1.0, float(count - 1))
		var side := -1.0 if (i % 2 == 0) else 1.0
		var z := -t * reach
		var x := side * (0.24 + t * reach * 0.34) * _rng.randf_range(0.65, 1.12)
		var pos := Vector3(x, _rng.randf_range(0.08, 0.22), z)
		var col := Color(0.56, 0.48, 0.36, 0.0)
		dust_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.16), pos))
		dust_mm.set_instance_color(i, col)
		dust_out.append({
			"pos": pos,
			"col": col,
			"vel": Vector3(side * _rng.randf_range(1.2, 2.8), _rng.randf_range(0.6, 1.4), _rng.randf_range(-2.0, -0.4)),
			"end_s": _rng.randf_range(0.50, 0.92),
			"delay": t * 0.18,
		})
		if i % 2 == 0 and s_idx < spark_count:
			var sp_pos := pos + Vector3(0.0, 0.22, 0.0)
			spark_mm.set_instance_transform(s_idx, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.08), sp_pos))
			spark_out.append({
				"pos": sp_pos,
				"rot": Vector3.ZERO,
				"vel": Vector3(side * _rng.randf_range(2.0, 4.8), _rng.randf_range(2.4, 5.0), _rng.randf_range(-4.8, -1.5)),
				"size": _rng.randf_range(0.07, 0.13),
			})
			s_idx += 1
	return [dust_mm, spark_mm]


func _spawn_radial_dust(root: Node3D, center: Vector3, radius: float, count: int, dust_out: Array[Dictionary], spark_out: Array[Dictionary]) -> Array:
	var dust_mm := _make_dust_multimesh(root, count)
	var spark_count := (count + 1) / 2
	var spark_mm := _make_spark_multimesh(root, spark_count)
	var s_idx := 0
	for i in range(count):
		var ang := TAU * float(i) / float(count) + _rng.randf_range(-0.18, 0.18)
		var r_dir := Vector3(cos(ang), 0.0, sin(ang))
		var pos := center + r_dir * (radius * _rng.randf_range(0.32, 0.85))
		var col := Color(0.56, 0.48, 0.36, 0.0)
		dust_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.16), pos))
		dust_mm.set_instance_color(i, col)
		dust_out.append({
			"pos": pos,
			"col": col,
			"vel": r_dir * _rng.randf_range(1.6, 3.4) + Vector3(0.0, _rng.randf_range(0.7, 1.6), 0.0),
			"end_s": _rng.randf_range(0.54, 0.96),
			"delay": _rng.randf_range(0.0, 0.08),
		})
		if i % 2 == 0 and s_idx < spark_count:
			var sp_pos := pos + Vector3(0.0, 0.24, 0.0)
			spark_mm.set_instance_transform(s_idx, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.08), sp_pos))
			spark_out.append({
				"pos": sp_pos,
				"rot": Vector3.ZERO,
				"vel": r_dir * _rng.randf_range(2.6, 5.2) + Vector3(0.0, _rng.randf_range(2.6, 5.2), 0.0),
				"size": _rng.randf_range(0.07, 0.13),
			})
			s_idx += 1
	return [dust_mm, spark_mm]


# ==============================================================================
# PROCEDURAL GEOMETRY HELPERS
# ==============================================================================
static func _arc_ribbon_mesh(inner_r: float, outer_r: float, start_a: float, end_a: float, segs: int, y_lift: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segs):
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var a0 := lerpf(start_a, end_a, t0)
		var a1 := lerpf(start_a, end_a, t1)
		var y0 := sin(t0 * PI) * y_lift
		var y1 := sin(t1 * PI) * y_lift
		var p0 := Vector3(sin(a0) * inner_r, y0, -cos(a0) * inner_r)
		var p1 := Vector3(sin(a0) * outer_r, y0, -cos(a0) * outer_r)
		var p2 := Vector3(sin(a1) * outer_r, y1, -cos(a1) * outer_r)
		var p3 := Vector3(sin(a1) * inner_r, y1, -cos(a1) * inner_r)
		st.set_uv(Vector2(t0, 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(t0, 1.0)); st.add_vertex(p1)
		st.set_uv(Vector2(t1, 1.0)); st.add_vertex(p2)
		st.set_uv(Vector2(t0, 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(t1, 1.0)); st.add_vertex(p2)
		st.set_uv(Vector2(t1, 0.0)); st.add_vertex(p3)
	st.generate_normals()
	return st.commit()


static func _wedge_mesh(reach: float, half_w: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segs):
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var z0 := -t0 * reach
		var z1 := -t1 * reach
		var w0 := lerpf(0.28, half_w, t0)
		var w1 := lerpf(0.28, half_w, t1)
		var p0 := Vector3(-w0, 0.0, z0)
		var p1 := Vector3(w0, 0.0, z0)
		var p2 := Vector3(w1, 0.0, z1)
		var p3 := Vector3(-w1, 0.0, z1)
		st.set_uv(Vector2(t0, 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(t0, 1.0)); st.add_vertex(p1)
		st.set_uv(Vector2(t1, 1.0)); st.add_vertex(p2)
		st.set_uv(Vector2(t0, 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(t1, 1.0)); st.add_vertex(p2)
		st.set_uv(Vector2(t1, 0.0)); st.add_vertex(p3)
	st.generate_normals()
	return st.commit()


static func _append_polyline_ribbon(st: SurfaceTool, pts: Array[Vector3], width: float, y_pos: float, taper_both: bool, branch_taper: bool) -> void:
	var n_pts := pts.size()
	if n_pts < 2:
		return
	var hw := width * 0.5
	var left_v := PackedVector3Array()
	var right_v := PackedVector3Array()
	var dists := PackedFloat32Array()
	var tips := PackedFloat32Array()
	left_v.resize(n_pts)
	right_v.resize(n_pts)
	dists.resize(n_pts)
	tips.resize(n_pts)

	var dist_acc := 0.0
	for i in range(n_pts):
		if i > 0:
			var seg_d := pts[i] - pts[i - 1]
			seg_d.y = 0.0
			dist_acc += seg_d.length()
		dists[i] = dist_acc

		var tangent: Vector3
		if i == 0:
			tangent = pts[1] - pts[0]
		elif i == n_pts - 1:
			tangent = pts[i] - pts[i - 1]
		else:
			tangent = pts[i + 1] - pts[i - 1]
		tangent.y = 0.0
		if tangent.length_squared() < 0.0001:
			tangent = Vector3(0.0, 0.0, -1.0)
		else:
			tangent = tangent.normalized()
		var side := Vector3(-tangent.z, 0.0, tangent.x)
		var u := float(i) / float(n_pts - 1)
		var w_mul := 1.0
		var tip := 1.0
		if branch_taper:
			w_mul = maxf(0.04, 1.0 - pow(u, 1.35))
			tip = maxf(0.0, 1.0 - smoothstep(0.60, 1.0, u))
		elif taper_both:
			var end_env := sin(u * PI)
			w_mul = 0.10 + 0.90 * pow(maxf(0.0, end_env), 0.55)
			tip = smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.84, 1.0, u))
		tips[i] = tip
		var c := Vector3(pts[i].x, y_pos, pts[i].z)
		left_v[i] = c - side * (hw * w_mul)
		right_v[i] = c + side * (hw * w_mul)

	for i in range(n_pts - 1):
		var d0 := dists[i]
		var d1 := dists[i + 1]
		var tip0 := tips[i]
		var tip1 := tips[i + 1]
		var p0 := left_v[i]
		var p1 := right_v[i]
		var p2 := right_v[i + 1]
		var p3 := left_v[i + 1]
		st.set_uv(Vector2(d0, 0.0)); st.set_uv2(Vector2(tip0, 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(d0, 1.0)); st.set_uv2(Vector2(tip0, 0.0)); st.add_vertex(p1)
		st.set_uv(Vector2(d1, 1.0)); st.set_uv2(Vector2(tip1, 0.0)); st.add_vertex(p2)
		st.set_uv(Vector2(d0, 0.0)); st.set_uv2(Vector2(tip0, 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(d1, 1.0)); st.set_uv2(Vector2(tip1, 0.0)); st.add_vertex(p2)
		st.set_uv(Vector2(d1, 0.0)); st.set_uv2(Vector2(tip1, 0.0)); st.add_vertex(p3)


static func _polyline_ribbon_mesh(pts: Array[Vector3], width: float, y_pos: float, taper_ends: bool = false, soft_edges: bool = false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_polyline_ribbon(st, pts, width, y_pos, taper_ends or soft_edges, false)
	st.generate_normals()
	return st.commit()


static func _append_crossed_bolt_polyline(st: SurfaceTool, pts: Array[Vector3], width: float, branch_taper: bool) -> void:
	var n_pts := pts.size()
	if n_pts < 2:
		return
	var hw := width * 0.5
	for i in range(n_pts - 1):
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var d := p1 - p0
		if d.length_squared() < 0.0001:
			continue
		var dir := d.normalized()
		var s1 := dir.cross(Vector3.UP)
		if s1.length_squared() < 0.001:
			s1 = Vector3.RIGHT
		else:
			s1 = s1.normalized()
		var s2 := dir.cross(s1).normalized()
		var t0 := float(i) / float(n_pts - 1)
		var t1 := float(i + 1) / float(n_pts - 1)
		var w0: float
		var w1: float
		if branch_taper:
			w0 = hw * (1.0 - t0 * 0.92)
			w1 = hw * (1.0 - t1 * 0.92)
		else:
			w0 = hw * (0.18 + 0.88 * sin(t0 * PI))
			w1 = hw * (0.18 + 0.88 * sin(t1 * PI))
		for axis: Vector3 in [s1, s2]:
			var a := p0 - axis * w0
			var b := p0 + axis * w0
			var c := p1 + axis * w1
			var e := p1 - axis * w1
			st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
			st.add_vertex(a); st.add_vertex(c); st.add_vertex(e)


static func _jagged_path(start: Vector3, end: Vector3, seg_len: float, amp: float, rng: RandomNumberGenerator) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	var steps := clampi(int(round(seg_len / 0.85)), 3, 18)
	var d := end - start
	var fwd := d.normalized() if d.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	for i in range(steps + 1):
		var u := float(i) / float(steps)
		var p := start.lerp(end, u)
		if i > 0 and i < steps:
			var edge_env := sin(u * PI)
			p += side * rng.randf_range(-amp, amp) * (0.45 + 0.55 * edge_env)
		pts.append(p)
	return pts


static func _lightning_path(start: Vector3, end: Vector3, dist: float, amp: float, rng: RandomNumberGenerator) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	var steps := clampi(int(round(dist * 1.45)), 5, 22)
	var dir := (end - start).normalized()
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	else:
		side = side.normalized()
	var up := side.cross(dir).normalized()
	for i in range(steps + 1):
		var u := float(i) / float(steps)
		var p := start.lerp(end, u)
		if i > 0 and i < steps:
			var env := 0.35 + 0.65 * sin(u * PI)
			p += side * rng.randf_range(-amp, amp) * env
			p += up * rng.randf_range(-amp * 0.45, amp * 0.45) * env
		pts.append(p)
	return pts


static func _sample_polyline(pts: Array[Vector3], u: float) -> Vector3:
	if pts.is_empty():
		return Vector3.ZERO
	if pts.size() == 1:
		return pts[0]
	var scaled := clampf(u, 0.0, 1.0) * float(pts.size() - 1)
	var idx := mini(int(floor(scaled)), pts.size() - 2)
	return pts[idx].lerp(pts[idx + 1], scaled - float(idx))


static func _append_faceted_rock(st: SurfaceTool, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	# Irregular beveled wedge slab matching shattered cobblestone blocks in 2.png.
	var top_shrink := rng.randf_range(0.55, 0.86)
	var slant_x := rng.randf_range(-0.22, 0.22)
	var slant_z := rng.randf_range(-0.22, 0.22)
	var b0 := xf * Vector3(-0.5, -0.35, -0.5)
	var b1 := xf * Vector3(0.5, -0.35, -0.45)
	var b2 := xf * Vector3(0.45, -0.35, 0.5)
	var b3 := xf * Vector3(-0.48, -0.35, 0.46)
	var t0 := xf * Vector3(-0.5 * top_shrink + slant_x, 0.65, -0.48 * top_shrink + slant_z)
	var t1 := xf * Vector3(0.46 * top_shrink + slant_x, 0.58 + rng.randf_range(-0.08, 0.14), -0.42 * top_shrink + slant_z)
	var t2 := xf * Vector3(0.42 * top_shrink + slant_x, 0.68, 0.45 * top_shrink + slant_z)
	var t3 := xf * Vector3(-0.44 * top_shrink + slant_x, 0.56 + rng.randf_range(-0.08, 0.14), 0.42 * top_shrink + slant_z)
	# Top
	st.add_vertex(t0); st.add_vertex(t1); st.add_vertex(t2)
	st.add_vertex(t0); st.add_vertex(t2); st.add_vertex(t3)
	# Bottom
	st.add_vertex(b0); st.add_vertex(b2); st.add_vertex(b1)
	st.add_vertex(b0); st.add_vertex(b3); st.add_vertex(b2)
	# Sides
	st.add_vertex(b0); st.add_vertex(b1); st.add_vertex(t1)
	st.add_vertex(b0); st.add_vertex(t1); st.add_vertex(t0)
	st.add_vertex(b1); st.add_vertex(b2); st.add_vertex(t2)
	st.add_vertex(b1); st.add_vertex(t2); st.add_vertex(t1)
	st.add_vertex(b2); st.add_vertex(b3); st.add_vertex(t3)
	st.add_vertex(b2); st.add_vertex(t3); st.add_vertex(t2)
	st.add_vertex(b3); st.add_vertex(b0); st.add_vertex(t0)
	st.add_vertex(b3); st.add_vertex(t0); st.add_vertex(t3)


static func _rock_slab_mesh(variant: int) -> ArrayMesh:
	var k := "rock_slab_%d" % variant
	if _mesh_cache.has(k):
		return _mesh_cache[k] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 4099 + variant * 733
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_faceted_rock(st, Transform3D.IDENTITY, rng)
	st.generate_normals()
	var m := st.commit()
	_mesh_cache[k] = m
	return m


static func _dust_puff_mesh() -> SphereMesh:
	var k := "dust_puff"
	if _mesh_cache.has(k):
		return _mesh_cache[k] as SphereMesh
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 0.72
	m.radial_segments = 10
	m.rings = 6
	_mesh_cache[k] = m
	return m


static func _spark_mesh() -> BoxMesh:
	var k := "spark_box"
	if _mesh_cache.has(k):
		return _mesh_cache[k] as BoxMesh
	var m := BoxMesh.new()
	m.size = Vector3(1.0, 1.0, 1.0)
	_mesh_cache[k] = m
	return m


static func _sphere_mesh(radius: float) -> SphereMesh:
	var k := "sph_%.2f" % radius
	if _mesh_cache.has(k):
		return _mesh_cache[k] as SphereMesh
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 12
	m.rings = 8
	_mesh_cache[k] = m
	return m


static func _ring_mesh() -> TorusMesh:
	var k := "slam_ring"
	if _mesh_cache.has(k):
		return _mesh_cache[k] as TorusMesh
	var m := TorusMesh.new()
	m.inner_radius = 0.76
	m.outer_radius = 1.0
	m.rings = 28
	m.ring_segments = 6
	_mesh_cache[k] = m
	return m


# ==============================================================================
# MATERIAL & SHADER HELPERS
# ==============================================================================
static func _get_swing_shader() -> Shader:
	if _swing_shader == null:
		_swing_shader = Shader.new()
		_swing_shader.code = SWING_SHADER_CODE
	return _swing_shader


static func _get_swing_rim_shader() -> Shader:
	if _swing_rim_shader == null:
		_swing_rim_shader = Shader.new()
		_swing_rim_shader.code = SWING_RIM_SHADER_CODE
	return _swing_rim_shader


static func _get_wedge_shader() -> Shader:
	if _wedge_shader == null:
		_wedge_shader = Shader.new()
		_wedge_shader.code = WEDGE_SHADER_CODE
	return _wedge_shader


static func _get_wash_shader() -> Shader:
	if _wash_shader == null:
		_wash_shader = Shader.new()
		_wash_shader.code = WASH_SHADER_CODE
	return _wash_shader


static func _get_fault_mix_shader() -> Shader:
	if _fault_mix_shader == null:
		_fault_mix_shader = Shader.new()
		_fault_mix_shader.code = FAULT_MIX_SHADER_CODE
	return _fault_mix_shader


static func _get_fault_add_shader() -> Shader:
	if _fault_add_shader == null:
		_fault_add_shader = Shader.new()
		_fault_add_shader.code = FAULT_ADD_SHADER_CODE
	return _fault_add_shader


static func _fresh_swing_mat(core_col: Color, edge_col: Color, streak_freq: float, base_alpha: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _get_swing_shader()
	m.render_priority = 1
	m.set_shader_parameter("core_color", core_col)
	m.set_shader_parameter("edge_color", edge_col)
	m.set_shader_parameter("streak_freq", streak_freq)
	m.set_shader_parameter("progress", 0.0)
	m.set_shader_parameter("alpha_mul", base_alpha)
	m.set_meta("base_alpha", base_alpha)
	return m


static func _fresh_swing_rim_mat(core_col: Color, edge_col: Color, streak_freq: float, base_alpha: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _get_swing_rim_shader()
	m.render_priority = 2
	m.set_shader_parameter("core_color", core_col)
	m.set_shader_parameter("edge_color", edge_col)
	m.set_shader_parameter("streak_freq", streak_freq)
	m.set_shader_parameter("progress", 0.0)
	m.set_shader_parameter("alpha_mul", base_alpha)
	m.set_meta("base_alpha", base_alpha)
	return m


static func _fresh_wedge_mat(core_col: Color, edge_col: Color, streak_freq: float, base_alpha: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _get_wedge_shader()
	m.render_priority = 1
	m.set_shader_parameter("core_color", core_col)
	m.set_shader_parameter("edge_color", edge_col)
	m.set_shader_parameter("streak_freq", streak_freq)
	m.set_shader_parameter("progress", 0.0)
	m.set_shader_parameter("alpha_mul", base_alpha)
	m.set_meta("base_alpha", base_alpha)
	return m


static func _fresh_wash_mat(tint: Color, base_alpha: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _get_wash_shader()
	m.render_priority = 0
	m.set_shader_parameter("tint_color", tint)
	m.set_shader_parameter("progress", 0.0)
	m.set_shader_parameter("alpha_mul", base_alpha)
	m.set_meta("base_alpha", base_alpha)
	return m


static func _fresh_fault_mix_mat(tint: Color, alpha: float, edge_inner: float, vein_strength: float, vein_freq: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _get_fault_mix_shader()
	m.render_priority = 0
	m.set_shader_parameter("tint_color", tint)
	m.set_shader_parameter("alpha_mul", alpha)
	m.set_shader_parameter("edge_inner", edge_inner)
	m.set_shader_parameter("vein_strength", vein_strength)
	m.set_shader_parameter("vein_freq", vein_freq)
	return m


static func _cached_fault_mix_mat(key: String, tint: Color, alpha: float, edge_inner: float, vein_strength: float, vein_freq: float) -> ShaderMaterial:
	if _mat_cache.has(key):
		return _mat_cache[key] as ShaderMaterial
	var m := _fresh_fault_mix_mat(tint, alpha, edge_inner, vein_strength, vein_freq)
	_mat_cache[key] = m
	return m


static func _fresh_fault_add_mat(tint: Color, alpha: float, edge_inner: float, vein_strength: float, vein_freq: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _get_fault_add_shader()
	m.render_priority = 2
	m.set_shader_parameter("tint_color", tint)
	m.set_shader_parameter("alpha_mul", alpha)
	m.set_shader_parameter("edge_inner", edge_inner)
	m.set_shader_parameter("vein_strength", vein_strength)
	m.set_shader_parameter("vein_freq", vein_freq)
	return m


static func _cached_fault_add_mat(key: String, tint: Color, alpha: float, edge_inner: float, vein_strength: float, vein_freq: float) -> ShaderMaterial:
	if _mat_cache.has(key):
		return _mat_cache[key] as ShaderMaterial
	var m := _fresh_fault_add_mat(tint, alpha, edge_inner, vein_strength, vein_freq)
	_mat_cache[key] = m
	return m


static func _cached_vcolor_unshaded_mat(key: String, additive: bool) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := _fresh_unshaded_mat(Color.WHITE, additive)
	m.vertex_color_use_as_albedo = true
	_mat_cache[key] = m
	return m


static func _cached_unshaded_mat(key: String, color: Color, additive: bool) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := _fresh_unshaded_mat(color, additive)
	_mat_cache[key] = m
	return m


static func _fresh_unshaded_mat(color: Color, additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


static func _cached_emissive_mat(key: String, albedo: Color, emission: Color, energy: float, alpha: float) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := _fresh_emissive_mat(albedo, emission, energy, alpha)
	_mat_cache[key] = m
	return m


static func _fresh_emissive_mat(albedo: Color, emission: Color, energy: float, alpha: float) -> StandardMaterial3D:
	# SHADING_MODE_UNSHADED ignores emission in Godot 4; clamp <= 1.0 so gl_compatibility doesn't clip white.
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var blended := albedo.lerp(emission, 0.5)
	var boost := clampf(energy, 0.25, 1.0)
	m.albedo_color = Color(
		clampf(blended.r * boost, 0.0, 1.0),
		clampf(blended.g * boost, 0.0, 1.0),
		clampf(blended.b * boost, 0.0, 1.0),
		alpha
	)
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m


static func _stone_mat(variant: int) -> StandardMaterial3D:
	var key := "stone_%d" % variant
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.17, 0.20, 0.26) if variant == 0 else Color(0.28, 0.31, 0.38)
	m.roughness = 0.88
	m.metallic = 0.04
	_mat_cache[key] = m
	return m


static func _fresh_stone_fade_mat(rune: int) -> StandardMaterial3D:
	# Keep rock slabs physical dark slate; runes tint only the rim highlight, never face emission.
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.22, 0.25, 0.32, 1.0)
	m.roughness = 0.84
	m.metallic = 0.05
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if rune > 0:
		m.rim_enabled = true
		m.rim = 0.55
		m.rim_tint = 0.25
	else:
		m.rim_enabled = true
		m.rim = 0.22
		m.rim_tint = 0.55
	return m


# ==============================================================================
# MISC HELPERS
# ==============================================================================
func _add_mesh_node(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_multimesh_node(parent: Node3D, mm: MultiMesh, mat: Material) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi


func _place_world_node(n: Node3D, world_pos: Vector3) -> void:
	if is_inside_tree() and n.is_inside_tree():
		n.global_position = world_pos
		n.global_basis = Basis.IDENTITY
	else:
		n.position = world_pos


func _prune_kind_cap(kind: String, cap: int) -> void:
	var count := 0
	for fx in _active_fx:
		if String(fx["kind"]) == kind:
			count += 1
	while count >= cap:
		var found := -1
		for i in range(_active_fx.size()):
			if String(_active_fx[i]["kind"]) == kind:
				found = i
				break
		if found < 0:
			break
		var old_root: Node3D = _active_fx[found]["root"] as Node3D
		if old_root != null and is_instance_valid(old_root):
			old_root.queue_free()
		_active_fx.remove_at(found)
		count -= 1


func _prune_fx_cap() -> void:
	while _active_fx.size() >= MAX_TRANSIENT_FX:
		# Prefer evicting oldest lightning arc before dropping an active swing or erupt.
		var drop_idx := 0
		for i in range(_active_fx.size()):
			if String(_active_fx[i]["kind"]) == "arc":
				drop_idx = i
				break
		var old: Dictionary = _active_fx[drop_idx]
		var old_root: Node3D = old["root"] as Node3D
		if old_root != null and is_instance_valid(old_root):
			old_root.queue_free()
		_active_fx.remove_at(drop_idx)


static func _vec_or(v, fallback: Vector3) -> Vector3:
	return v if v is Vector3 else fallback


static func _float_or(v, fallback: float) -> float:
	return float(v) if (v is float or v is int) else fallback


static func _ease_out_cubic(t: float) -> float:
	var c := 1.0 - clampf(t, 0.0, 1.0)
	return 1.0 - c * c * c


static func _ease_in_out_quad(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return 2.0 * x * x if x < 0.5 else 1.0 - pow(-2.0 * x + 2.0, 2.0) / 2.0
