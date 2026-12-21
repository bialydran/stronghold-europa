extends Node3D

# Procedural chunky chibi toy characters for 3D action defense.
# Facing: -Z forward, +Y up, +X right. Feet rest on y = 0.0.
# Hero stands ~2.1 units tall including helmet plume.

const HERO_HEIGHT := 2.1

# Shared caches so spawning many mobs reuses materials, meshes, and eye textures.
static var _mat_cache: Dictionary = {}
static var _mesh_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}

# Runtime state
var _kind: String = "hero"
var _weapon: String = "hammer"
var _built: bool = false
var _time: float = 0.0
var _walk_phase: float = 0.0
var _move_blend: float = 0.0
var _attack_blend: float = 0.0
var _attack_progress: float = 0.0
var _cape_lag: float = 0.0
var _plume_lag: float = 0.0

# Animation pivots
var _root_pivot: Node3D
var _body_pivot: Node3D
var _head_pivot: Node3D
var _plume_pivot: Node3D
var _cape_pivot: Node3D
var _tail_pivot: Node3D
var _arm_l_pivot: Node3D
var _arm_r_pivot: Node3D
var _leg_l_pivot: Node3D
var _leg_r_pivot: Node3D
var _weapon_mount: Node3D

# Weapon nodes & slash VFX
var _hammer_node: Node3D
var _sword_node: Node3D
var _hammer_arc: MeshInstance3D
var _sword_arc: MeshInstance3D
var _enemy_arc: MeshInstance3D

# Base rest transforms per kind for smooth animation offsets
var _body_base_pos: Vector3 = Vector3.ZERO
var _head_base_pos: Vector3 = Vector3.ZERO
var _arm_l_rest_rot: Vector3 = Vector3.ZERO
var _arm_r_rest_rot: Vector3 = Vector3.ZERO
var _arm_l_base_pos: Vector3 = Vector3.ZERO
var _arm_r_base_pos: Vector3 = Vector3.ZERO
var _cape_rest_rot: Vector3 = Vector3.ZERO
var _plume_rest_rot: Vector3 = Vector3.ZERO
var _tail_rest_rot: Vector3 = Vector3.ZERO
var _leg_base_y: float = 0.24


# Builds the visual hierarchy for 'hero', 'raider', 'beast', or 'captain'.
# Call after adding this Node3D to the scene tree.
func build(kind: String) -> void:
	_clear_children()
	_kind = kind.to_lower()
	_time = 0.0
	_walk_phase = 0.0
	_move_blend = 0.0
	_attack_blend = 0.0
	_attack_progress = 0.0
	_cape_lag = 0.0
	_plume_lag = 0.0

	_root_pivot = Node3D.new()
	_root_pivot.name = "VisualRoot"
	add_child(_root_pivot)

	match _kind:
		"hero":
			_build_hero()
		"raider":
			_build_raider()
		"beast":
			_build_beast()
		"captain":
			_build_captain()
		_:
			_kind = "hero"
			_build_hero()

	_built = true
	if _kind == "hero":
		equip(_weapon)


# Swaps the hero's weapon between 'hammer' and 'sword'.
func equip(weapon: String) -> void:
	var w := weapon.to_lower()
	if w != "hammer" and w != "sword":
		w = "hammer"
	_weapon = w
	if not _built or _kind != "hero":
		return
	if _hammer_node != null:
		_hammer_node.visible = (_weapon == "hammer")
	if _sword_node != null:
		_sword_node.visible = (_weapon == "sword")
	if _hammer_arc != null:
		_hammer_arc.visible = false
	if _sword_arc != null:
		_sword_arc.visible = false


# Updates procedural idle, moving, and strike animations each frame.
# attack decays from 1.0 to 0.0 over ~0.35s on strike.
func animate(delta: float, moving: bool, attack: float) -> void:
	if not _built or _body_pivot == null:
		return
	var dt := clampf(delta, 0.0, 0.1)
	_time += dt

	var target_move := 1.0 if moving else 0.0
	_move_blend = move_toward(_move_blend, target_move, dt * (8.5 if moving else 6.5))

	var atk := clampf(attack, 0.0, 1.0)
	if atk > 0.001:
		_attack_blend = move_toward(_attack_blend, 1.0, dt * 18.0)
		_attack_progress = clampf(1.0 - atk, 0.0, 1.0)
	else:
		_attack_blend = move_toward(_attack_blend, 0.0, dt * 10.0)
		if _attack_blend <= 0.001:
			_attack_progress = 0.0

	var stride_rate := 10.8
	match _kind:
		"raider":
			stride_rate = 12.6
		"beast":
			stride_rate = 13.4
		"captain":
			stride_rate = 7.6
	_walk_phase += dt * lerpf(2.8, stride_rate, _move_blend)

	match _kind:
		"hero":
			_animate_hero(dt)
		"raider":
			_animate_raider(dt)
		"beast":
			_animate_beast(dt)
		"captain":
			_animate_captain(dt)


func _clear_children() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_root_pivot = null
	_body_pivot = null
	_head_pivot = null
	_plume_pivot = null
	_cape_pivot = null
	_tail_pivot = null
	_arm_l_pivot = null
	_arm_r_pivot = null
	_leg_l_pivot = null
	_leg_r_pivot = null
	_weapon_mount = null
	_hammer_node = null
	_sword_node = null
	_hammer_arc = null
	_sword_arc = null
	_enemy_arc = null
	_built = false


# ==============================================================================
# HERO: Royal blue chunky chibi toy knight (2.10 units tall, gold trim, huge head)
# ==============================================================================
func _build_hero() -> void:
	var m_blue := _mat("hero_blue", Color(0.11, 0.34, 0.86), 0.16, 0.32, Color.BLACK, 0.0, false, 0.32, 0.45)
	var m_blue_dark := _mat("hero_blue_dark", Color(0.07, 0.18, 0.48), 0.08, 0.56, Color.BLACK, 0.0, false, 0.22)
	var m_blue_light := _mat("hero_blue_light", Color(0.28, 0.62, 0.98), 0.12, 0.28, Color(0.12, 0.42, 0.95), 0.25, false, 0.35, 0.4)
	var m_gold := _mat("hero_gold", Color(0.96, 0.74, 0.18), 0.88, 0.24, Color.BLACK, 0.0, false, 0.25)
	var m_steel := _mat("hero_steel", Color(0.84, 0.88, 0.95), 0.82, 0.25, Color.BLACK, 0.0, false, 0.20)
	var m_leather := _mat("hero_leather", Color(0.27, 0.16, 0.10), 0.02, 0.68)
	var m_skin := _mat("hero_skin", Color(1.0, 0.82, 0.70), 0.0, 0.54, Color.BLACK, 0.0, false, 0.20)
	var m_blush := _mat("hero_blush", Color(1.0, 0.52, 0.58), 0.0, 0.65)
	var m_brow := _mat("hero_brow", Color(0.08, 0.16, 0.40), 0.0, 0.55)
	var m_plume_white := _mat("hero_plume_white", Color(0.98, 0.97, 0.92), 0.0, 0.48, Color.BLACK, 0.0, false, 0.36)
	var m_plume_sky := _mat("hero_plume_sky", Color(0.24, 0.66, 0.98), 0.0, 0.42, Color(0.10, 0.38, 0.75), 0.12, false, 0.38)
	var m_cape := _mat("hero_cape", Color(0.12, 0.31, 0.82), 0.0, 0.62, Color.BLACK, 0.0, true, 0.25)
	var m_cape_trim := _mat("hero_cape_trim", Color(0.95, 0.73, 0.18), 0.78, 0.30, Color.BLACK, 0.0, true)
	var m_eye := _eye_mat("hero_eye", Color(0.07, 0.19, 0.58), Color(0.26, 0.78, 1.0), Color(0.04, 0.08, 0.24), 0.18, "hero")

	_leg_base_y = 0.28
	_leg_l_pivot = _make_pivot(_root_pivot, "LegL", Vector3(-0.155, _leg_base_y, 0.0))
	_leg_r_pivot = _make_pivot(_root_pivot, "LegR", Vector3(0.155, _leg_base_y, 0.0))
	_build_chibi_boot(_leg_l_pivot, m_blue, m_gold, m_leather, m_steel, 0.165, 0.28, -0.05)
	_build_chibi_boot(_leg_r_pivot, m_blue, m_gold, m_leather, m_steel, 0.165, 0.28, -0.05)

	# Body pivot at hips
	_body_base_pos = Vector3(0.0, 0.43, 0.0)
	_body_pivot = _make_pivot(_root_pivot, "Body", _body_base_pos)

	# Chunky rounded barrel torso
	var torso := _add_mesh(_body_pivot, _sphere(0.30, 0.54, 22, 14), m_blue, Vector3(0.0, 0.22, 0.0))
	torso.scale = Vector3(1.06, 0.94, 0.90)

	# Under-armor navy waist + wide leather belt + chunky gold buckle
	_add_mesh(_body_pivot, _cyl(0.27, 0.29, 0.13, 18), m_blue_dark, Vector3(0.0, 0.06, 0.0))
	_add_mesh(_body_pivot, _cyl(0.295, 0.305, 0.085, 18), m_leather, Vector3(0.0, 0.09, 0.0))
	_add_mesh(_body_pivot, _box(Vector3(0.16, 0.12, 0.08)), m_gold, Vector3(0.0, 0.09, -0.265))
	_add_mesh(_body_pivot, _box(Vector3(0.085, 0.065, 0.09)), m_blue_light, Vector3(0.0, 0.09, -0.27))

	# Back belt clasp so rear view has crisp gold detail
	_add_mesh(_body_pivot, _box(Vector3(0.14, 0.09, 0.07)), m_gold, Vector3(0.0, 0.09, 0.275))

	# Flared skirt tassets around hips
	for side in [-1.0, 1.0]:
		var tasset := _add_mesh(_body_pivot, _box(Vector3(0.22, 0.19, 0.26)), m_blue, Vector3(side * 0.25, -0.02, 0.0))
		tasset.rotation_degrees = Vector3(0.0, 0.0, side * 18.0)
		var trim := _add_mesh(_body_pivot, _box(Vector3(0.235, 0.045, 0.275)), m_gold, Vector3(side * 0.268, -0.095, 0.0))
		trim.rotation_degrees = Vector3(0.0, 0.0, side * 18.0)

	# Front & back royal tabard flaps
	_add_mesh(_body_pivot, _box(Vector3(0.21, 0.23, 0.05)), m_blue_dark, Vector3(0.0, -0.05, -0.24)).rotation_degrees.x = 12.0
	_add_mesh(_body_pivot, _box(Vector3(0.22, 0.045, 0.056)), m_gold, Vector3(0.0, -0.15, -0.26)).rotation_degrees.x = 12.0
	_add_mesh(_body_pivot, _box(Vector3(0.22, 0.21, 0.05)), m_blue_dark, Vector3(0.0, -0.04, 0.23)).rotation_degrees.x = -12.0
	_add_mesh(_body_pivot, _box(Vector3(0.23, 0.045, 0.056)), m_gold, Vector3(0.0, -0.13, 0.25)).rotation_degrees.x = -12.0

	# Chest plate collar gorget & royal crest emblem
	var chest_plate := _add_mesh(_body_pivot, _sphere(0.26, 0.34, 18, 12), m_blue, Vector3(0.0, 0.29, -0.07))
	chest_plate.scale = Vector3(1.10, 0.85, 0.82)
	var crest_diamond := _add_mesh(_body_pivot, _box(Vector3(0.11, 0.11, 0.06)), m_gold, Vector3(0.0, 0.28, -0.275))
	crest_diamond.rotation_degrees.z = 45.0
	var crest_gem := _add_mesh(_body_pivot, _box(Vector3(0.055, 0.055, 0.072)), m_blue_light, Vector3(0.0, 0.28, -0.28))
	crest_gem.rotation_degrees.z = 45.0

	var gorget := _add_mesh(_body_pivot, _torus(0.16, 0.25, 22, 10), m_gold, Vector3(0.0, 0.45, 0.0))
	gorget.scale = Vector3(1.06, 0.72, 0.96)
	_add_mesh(_body_pivot, _cyl(0.21, 0.24, 0.07, 18), m_blue_dark, Vector3(0.0, 0.43, 0.0))

	# Twin ornate shoulder clasps connecting cape
	for side in [-1.0, 1.0]:
		var clasp := _add_mesh(_body_pivot, _cyl(0.072, 0.072, 0.045, 14), m_gold, Vector3(side * 0.23, 0.42, -0.15))
		clasp.rotation_degrees = Vector3(72.0, side * 18.0, 0.0)
		_add_mesh(_body_pivot, _sphere(0.04, 0.08, 10, 8), m_blue_light, Vector3(side * 0.235, 0.425, -0.175))

	# Sweeping hero cape with bold gold hem and back heraldry emblem
	_cape_rest_rot = Vector3(-0.18, 0.0, 0.0)
	_cape_pivot = _make_pivot(_body_pivot, "CapePivot", Vector3(0.0, 0.46, 0.20))
	_cape_pivot.rotation = _cape_rest_rot
	_add_mesh(_cape_pivot, _cape_mesh("hero_cape_geo", 0.56, 0.88, 0.82, 0.20, 0.055), m_cape)
	# Gold cape border trim band across bottom hem
	_add_mesh(_cape_pivot, _cape_trim_mesh("hero_cape_trim_geo", 0.56, 0.88, 0.82, 0.20, 0.068, 0.11), m_cape_trim)
	# Upper shoulder mantle roll
	var mantle := _add_mesh(_cape_pivot, _cap(0.11, 0.54, 14, 6), m_blue_dark, Vector3(0.0, 0.01, 0.02))
	mantle.rotation_degrees.z = 90.0
	var mantle_trim := _add_mesh(_cape_pivot, _torus(0.06, 0.095, 14, 8), m_gold, Vector3(0.0, 0.01, 0.02))
	mantle_trim.rotation_degrees.y = 90.0
	# Bold gold diamond star crest on back of cape so rear camera always pops!
	var back_crest := _add_mesh(_cape_pivot, _box(Vector3(0.22, 0.22, 0.06)), m_gold, Vector3(0.0, -0.44, 0.18))
	back_crest.rotation_degrees = Vector3(-13.0, 0.0, 45.0)
	var back_crest_in := _add_mesh(_cape_pivot, _box(Vector3(0.13, 0.13, 0.068)), m_plume_white, Vector3(0.0, -0.44, 0.184))
	back_crest_in.rotation_degrees = Vector3(-13.0, 0.0, 45.0)
	var back_crest_gem := _add_mesh(_cape_pivot, _sphere(0.045, 0.09, 10, 8), m_blue_light, Vector3(0.0, -0.44, 0.215))
	back_crest_gem.scale = Vector3(1.0, 1.0, 0.6)

	# Huge chibi head + open-face royal knight helmet
	_head_base_pos = Vector3(0.0, 0.50, -0.01)
	_head_pivot = _make_pivot(_body_pivot, "Head", _head_base_pos)

	var face := _add_mesh(_head_pivot, _sphere(0.37, 0.70, 26, 18), m_skin, Vector3(0.0, 0.36, -0.015))
	face.scale = Vector3(1.08, 0.98, 0.98)

	# Oversized royal-blue helmet dome wrapping top, sides, and back of head
	var helm := _add_mesh(_head_pivot, _sphere(0.435, 0.80, 28, 18), m_blue, Vector3(0.0, 0.42, 0.045))
	helm.scale = Vector3(1.06, 0.98, 1.03)
	# Rear neck guard flare (great silhouette from behind!)
	var neck_guard := _add_mesh(_head_pivot, _cyl(0.39, 0.47, 0.18, 22), m_blue, Vector3(0.0, 0.17, 0.085))
	neck_guard.rotation_degrees.x = -12.0
	var neck_trim := _add_mesh(_head_pivot, _torus(0.405, 0.47, 24, 10), m_gold, Vector3(0.0, 0.09, 0.10))
	neck_trim.rotation_degrees.x = -12.0
	neck_trim.scale = Vector3(1.02, 0.85, 0.92)

	# Chunky gold brow headband + crown peak V-visor framing face opening
	var brow_band := _add_mesh(_head_pivot, _torus(0.37, 0.43, 28, 10), m_gold, Vector3(0.0, 0.49, 0.015))
	brow_band.scale = Vector3(1.06, 0.95, 1.05)
	brow_band.rotation_degrees.x = -8.0

	# Cheek guard side wings framing the anime face
	for side in [-1.0, 1.0]:
		var cheek_g := _add_mesh(_head_pivot, _box(Vector3(0.11, 0.30, 0.27)), m_blue, Vector3(side * 0.38, 0.30, -0.09))
		cheek_g.rotation_degrees = Vector3(8.0, side * -18.0, side * -8.0)
		var cheek_trim := _add_mesh(_head_pivot, _box(Vector3(0.04, 0.31, 0.06)), m_gold, Vector3(side * 0.345, 0.30, -0.22))
		cheek_trim.rotation_degrees = Vector3(8.0, side * -18.0, side * -8.0)
		# Big shiny gold ear-rosette rivets
		var ear := _add_mesh(_head_pivot, _cyl(0.11, 0.12, 0.08, 16), m_gold, Vector3(side * 0.455, 0.37, 0.02))
		ear.rotation_degrees.z = 90.0
		var ear_gem := _add_mesh(_head_pivot, _sphere(0.055, 0.11, 10, 8), m_blue_light, Vector3(side * 0.495, 0.37, 0.02))
		ear_gem.scale = Vector3(0.55, 1.0, 1.0)
		# Side visor brow wing
		var wing := _add_mesh(_head_pivot, _box(Vector3(0.18, 0.08, 0.07)), m_gold, Vector3(side * 0.17, 0.56, -0.355))
		wing.rotation_degrees = Vector3(-16.0, side * -22.0, side * -22.0)

	# Central gold crown emblem & steel visor crest strip
	var center_crest := _add_mesh(_head_pivot, _box(Vector3(0.12, 0.20, 0.12)), m_gold, Vector3(0.0, 0.62, -0.32))
	center_crest.rotation_degrees.x = -22.0
	_add_mesh(_head_pivot, _sphere(0.055, 0.11, 10, 8), m_blue_light, Vector3(0.0, 0.63, -0.38))

	# Rear helmet vertical gold ridge & steel rivet studs for gorgeous rear view
	var rear_ridge := _add_mesh(_head_pivot, _box(Vector3(0.09, 0.52, 0.22)), m_gold, Vector3(0.0, 0.56, 0.30))
	rear_ridge.rotation_degrees.x = -28.0
	var rear_jewel := _add_mesh(_head_pivot, _sphere(0.06, 0.12, 10, 8), m_blue_light, Vector3(0.0, 0.42, 0.45))
	rear_jewel.scale = Vector3(1.0, 1.2, 0.6)

	# Helmet top crest rail holding plume socket
	var top_rail := _add_mesh(_head_pivot, _box(Vector3(0.11, 0.12, 0.54)), m_gold, Vector3(0.0, 0.80, 0.06))
	top_rail.rotation_degrees.x = -8.0

	# Expressive anime eyes with catchlights, brows, and cute blush
	_add_anime_eyes(_head_pivot, m_eye, m_brow, m_blush, Vector3(0.0, 0.33, -0.365), 0.145, 0.16, 0.20, 10.0)
	# Subtle happy determined mouth line
	var mouth := _add_mesh(_head_pivot, _box(Vector3(0.08, 0.018, 0.02)), m_brow, Vector3(0.0, 0.175, -0.355))
	mouth.rotation_degrees.z = -3.0

	# Sweeping multi-segment plume arcing up to EXACTLY y = 2.10!
	# Body base y=0.43 + Head base y=0.50 + Plume base y=0.83 = 1.76
	_plume_rest_rot = Vector3(0.0, 0.0, 0.0)
	_plume_pivot = _make_pivot(_head_pivot, "PlumePivot", Vector3(0.0, 0.80, 0.02))
	_plume_pivot.scale = Vector3.ONE * 0.85
	_add_mesh(_plume_pivot, _cyl(0.065, 0.085, 0.11, 14), m_gold, Vector3(0.0, 0.03, 0.0))
	var p1 := _add_mesh(_plume_pivot, _sphere(0.125, 0.30, 16, 10), m_plume_sky, Vector3(0.0, 0.17, 0.08))
	p1.scale = Vector3(0.76, 1.02, 1.15)
	p1.rotation_degrees.x = -26.0
	var p2 := _add_mesh(_plume_pivot, _sphere(0.13, 0.34, 16, 10), m_plume_white, Vector3(0.0, 0.21, 0.24))
	p2.scale = Vector3(0.68, 0.96, 1.25)
	p2.rotation_degrees.x = -56.0
	var p3 := _add_mesh(_plume_pivot, _sphere(0.11, 0.30, 16, 10), m_plume_sky, Vector3(0.0, 0.11, 0.42))
	p3.scale = Vector3(0.58, 0.92, 1.22)
	p3.rotation_degrees.x = -88.0
	var p4 := _add_mesh(_plume_pivot, _sphere(0.08, 0.24, 14, 8), m_plume_white, Vector3(0.0, -0.05, 0.56))
	p4.scale = Vector3(0.50, 0.88, 1.15)
	p4.rotation_degrees.x = -118.0
	# Gold tip cap & plume top crown highlight reaching y = 2.10
	var p_gold_crest := _add_mesh(_plume_pivot, _sphere(0.08, 0.18, 12, 8), m_gold, Vector3(0.0, 0.25, 0.18))
	p_gold_crest.scale = Vector3(0.45, 0.85, 1.10)
	p_gold_crest.rotation_degrees.x = -46.0

	# Left arm + chunky royal-blue & gold heater shield
	_arm_l_base_pos = Vector3(-0.37, 0.36, 0.0)
	_arm_l_rest_rot = Vector3(0.28, 0.22, 0.28)
	_arm_l_pivot = _make_pivot(_body_pivot, "ArmL", _arm_l_base_pos)
	_arm_l_pivot.rotation = _arm_l_rest_rot
	_build_chibi_pauldron(_arm_l_pivot, m_blue, m_gold, m_steel, -1.0, 0.175)
	_build_chibi_arm(_arm_l_pivot, m_blue, m_gold, m_steel, m_blue_dark, 0.29)
	_build_hero_shield(_arm_l_pivot, m_blue, m_gold, m_steel, m_blue_light)

	# Right arm + oversized decorated weapon mount (hammer/sword)
	_arm_r_base_pos = Vector3(0.37, 0.36, 0.0)
	_arm_r_rest_rot = Vector3(0.24, -0.14, -0.28)
	_arm_r_pivot = _make_pivot(_body_pivot, "ArmR", _arm_r_base_pos)
	_arm_r_pivot.rotation = _arm_r_rest_rot
	_build_chibi_pauldron(_arm_r_pivot, m_blue, m_gold, m_steel, 1.0, 0.175)
	_build_chibi_arm(_arm_r_pivot, m_blue, m_gold, m_steel, m_blue_dark, 0.29)

	_weapon_mount = _make_pivot(_arm_r_pivot, "WeaponMount", Vector3(0.03, -0.31, -0.05))
	_weapon_mount.rotation_degrees = Vector3(-52.0, 0.0, 0.0)
	_hammer_node = _build_hero_hammer(_weapon_mount, m_blue, m_gold, m_steel, m_leather, m_blue_light)
	_sword_node = _build_hero_sword(_weapon_mount, m_blue, m_gold, m_steel, m_leather, m_blue_light)

	# Wide translucent swing-arc ribbons attached to Body for crisp rear readability on strike
	_hammer_arc = _add_mesh(
		_body_pivot,
		_slash_arc_mesh("hero_hammer_arc", 0.56, 1.18, -0.55, 2.05, 16),
		_mat("arc_gold", Color(1.0, 0.85, 0.28, 0.72), 0.0, 0.2, Color(1.0, 0.72, 0.15), 2.2, true, 0.0, 0.0, true),
		Vector3(0.20, 0.62, -0.22)
	)
	_hammer_arc.rotation_degrees = Vector3(0.0, -90.0, -82.0)
	_hammer_arc.visible = false

	_sword_arc = _add_mesh(
		_body_pivot,
		_slash_arc_mesh("hero_sword_arc", 0.68, 1.62, -1.35, 1.45, 18),
		_mat("arc_cyan", Color(0.55, 0.90, 1.0, 0.74), 0.0, 0.2, Color(0.32, 0.78, 1.0), 2.4, true, 0.0, 0.0, true),
		Vector3(0.0, 0.34, -0.16)
	)
	_sword_arc.rotation_degrees = Vector3(12.0, 0.0, 10.0)
	_sword_arc.visible = false


func _build_hero_shield(arm_pivot: Node3D, m_blue: Material, m_gold: Material, m_steel: Material, m_gem: Material) -> void:
	var shield := _make_pivot(arm_pivot, "Shield", Vector3(-0.14, -0.22, -0.08))
	shield.rotation_degrees = Vector3(-16.0, -68.0, 8.0)
	_add_mesh(shield, _box(Vector3(0.38, 0.44, 0.07)), m_blue, Vector3(0.0, 0.02, 0.0))
	# Bottom taper tip
	var tip := _add_mesh(shield, _box(Vector3(0.27, 0.27, 0.068)), m_blue, Vector3(0.0, -0.16, 0.0))
	tip.rotation_degrees.z = 45.0
	# Gold perimeter bars
	_add_mesh(shield, _box(Vector3(0.42, 0.055, 0.09)), m_gold, Vector3(0.0, 0.24, 0.0))
	for side in [-1.0, 1.0]:
		_add_mesh(shield, _box(Vector3(0.055, 0.46, 0.09)), m_gold, Vector3(side * 0.195, 0.02, 0.0))
		var b_trim := _add_mesh(shield, _box(Vector3(0.28, 0.055, 0.09)), m_gold, Vector3(side * 0.105, -0.26, 0.0))
		b_trim.rotation_degrees.z = side * 42.0
	# Central gold boss & sky-blue jewel
	var boss := _add_mesh(shield, _box(Vector3(0.16, 0.16, 0.095)), m_gold, Vector3(0.0, 0.01, -0.02))
	boss.rotation_degrees.z = 45.0
	var inner_cross_v := _add_mesh(shield, _box(Vector3(0.055, 0.44, 0.085)), m_steel, Vector3(0.0, -0.03, -0.01))
	inner_cross_v.scale = Vector3(1.0, 1.0, 1.0)
	_add_mesh(shield, _sphere(0.06, 0.12, 12, 8), m_gem, Vector3(0.0, 0.01, -0.055))


func _build_hero_hammer(mount: Node3D, m_blue: Material, m_gold: Material, m_steel: Material, m_leather: Material, m_gem: Material) -> Node3D:
	var h := _make_pivot(mount, "Hammer")
	# Thick handle rising along +Y (reaches upward when arm hangs)
	_add_mesh(h, _cyl(0.048, 0.054, 1.12, 14), m_leather, Vector3(0.0, 0.34, 0.0))
	# Gold pommel & grip rings
	_add_mesh(h, _sphere(0.085, 0.17, 12, 8), m_gold, Vector3(0.0, -0.23, 0.0))
	_add_mesh(h, _sphere(0.045, 0.09, 10, 8), m_gem, Vector3(0.0, -0.30, 0.0))
	for ry in [-0.08, 0.16, 0.48, 0.68]:
		_add_mesh(h, _cyl(0.068, 0.068, 0.05, 14), m_gold, Vector3(0.0, ry, 0.0))

	# MASSIVE chunky ornate royal-blue & gold warhammer head
	var head := _make_pivot(h, "HammerHead", Vector3(0.0, 0.86, 0.0))
	_add_mesh(head, _box(Vector3(0.42, 0.40, 0.50)), m_blue, Vector3.ZERO)
	# Twin steel striking faces + thick gold collar rims facing -Z and +Z
	for fz in [-1.0, 1.0]:
		_add_mesh(head, _box(Vector3(0.48, 0.46, 0.09)), m_gold, Vector3(0.0, 0.0, fz * 0.25))
		_add_mesh(head, _box(Vector3(0.39, 0.37, 0.075)), m_steel, Vector3(0.0, 0.0, fz * 0.315))
		# Chunky square striking nubs for chunky toy look
		_add_mesh(head, _box(Vector3(0.24, 0.22, 0.04)), m_gold, Vector3(0.0, 0.0, fz * 0.355))
	# Glowing rune gems & gold frames on left/right sides (readable from behind!)
	for fx in [-1.0, 1.0]:
		var plate := _add_mesh(head, _box(Vector3(0.06, 0.24, 0.24)), m_gold, Vector3(fx * 0.22, 0.0, 0.0))
		plate.rotation_degrees.x = 45.0
		var rune := _add_mesh(head, _box(Vector3(0.075, 0.14, 0.14)), m_gem, Vector3(fx * 0.228, 0.0, 0.0))
		rune.rotation_degrees.x = 45.0
	# Top finial spike & gold crown cap
	_add_mesh(head, _box(Vector3(0.26, 0.08, 0.26)), m_gold, Vector3(0.0, 0.23, 0.0))
	_add_mesh(head, _cyl(0.0, 0.10, 0.22, 8), m_gold, Vector3(0.0, 0.36, 0.0))
	return h


func _build_hero_sword(mount: Node3D, m_blue: Material, m_gold: Material, m_steel: Material, m_leather: Material, m_gem: Material) -> Node3D:
	var s := _make_pivot(mount, "Sword")
	# Grip & big faceted pommel
	_add_mesh(s, _cyl(0.044, 0.050, 0.34, 12), m_leather, Vector3(0.0, 0.02, 0.0))
	_add_mesh(s, _cyl(0.062, 0.062, 0.045, 12), m_gold, Vector3(0.0, -0.09, 0.0))
	var pommel := _add_mesh(s, _box(Vector3(0.12, 0.12, 0.12)), m_gold, Vector3(0.0, -0.17, 0.0))
	pommel.rotation_degrees = Vector3(0.0, 0.0, 45.0)
	_add_mesh(s, _sphere(0.05, 0.10, 10, 8), m_gem, Vector3(0.0, -0.17, 0.0))

	# Wide sculpted winged gold crossguard
	_add_mesh(s, _box(Vector3(0.16, 0.10, 0.44)), m_gold, Vector3(0.0, 0.21, 0.0))
	for fz in [-1.0, 1.0]:
		var wing := _add_mesh(s, _box(Vector3(0.11, 0.16, 0.16)), m_gold, Vector3(0.0, 0.25, fz * 0.24))
		wing.rotation_degrees.x = fz * -26.0
		_add_mesh(s, _sphere(0.055, 0.11, 10, 8), m_gem, Vector3(0.0, 0.29, fz * 0.28))
	_add_mesh(s, _sphere(0.068, 0.14, 12, 8), m_gem, Vector3(0.0, 0.22, 0.0)).scale = Vector3(1.4, 0.9, 0.9)

	# Huge chunky broadsword blade
	var blade := _add_mesh(s, _sword_blade_mesh("hero_sword_blade", 0.29, 0.96, 0.26, 0.075), m_steel, Vector3(0.0, 0.25, 0.0))
	blade.rotation_degrees.y = 90.0
	# Central royal-blue fuller inlay & gold base collar
	_add_mesh(s, _box(Vector3(0.088, 0.66, 0.10)), m_blue, Vector3(0.0, 0.64, 0.0))
	_add_mesh(s, _box(Vector3(0.095, 0.10, 0.16)), m_gold, Vector3(0.0, 0.30, 0.0))
	_add_mesh(s, _box(Vector3(0.096, 0.12, 0.045)), m_gold, Vector3(0.0, 0.95, 0.0))
	return s


# ==============================================================================
# RAIDER: Crimson goblin-knight imp with amber anime eyes, horns & cleaver
# ==============================================================================
func _build_raider() -> void:
	var m_skin := _mat("raider_skin", Color(0.78, 0.14, 0.24), 0.0, 0.50, Color.BLACK, 0.0, false, 0.30)
	var m_armor := _mat("raider_armor", Color(0.32, 0.11, 0.36), 0.38, 0.36, Color.BLACK, 0.0, false, 0.28, 0.30)
	var m_crimson := _mat("raider_crimson", Color(0.88, 0.16, 0.26), 0.12, 0.42, Color.BLACK, 0.0, false, 0.30)
	var m_iron := _mat("raider_iron", Color(0.42, 0.38, 0.48), 0.72, 0.38)
	var m_bone := _mat("raider_bone", Color(0.96, 0.89, 0.74), 0.0, 0.45)
	var m_cape := _mat("raider_cape", Color(0.48, 0.10, 0.32), 0.0, 0.72, Color.BLACK, 0.0, true)
	var m_gold := _mat("raider_gold", Color(0.86, 0.56, 0.22), 0.70, 0.34)
	var m_eye := _eye_mat("raider_eye", Color(1.0, 0.58, 0.08), Color(1.0, 0.92, 0.28), Color(0.18, 0.04, 0.06), 0.55, "fierce")
	var m_brow := _mat("raider_brow", Color(0.22, 0.04, 0.10), 0.0, 0.55)

	_leg_base_y = 0.22
	_leg_l_pivot = _make_pivot(_root_pivot, "LegL", Vector3(-0.135, _leg_base_y, 0.0))
	_leg_r_pivot = _make_pivot(_root_pivot, "LegR", Vector3(0.135, _leg_base_y, 0.0))
	_build_chibi_boot(_leg_l_pivot, m_armor, m_iron, m_iron, m_bone, 0.135, 0.22, -0.04)
	_build_chibi_boot(_leg_r_pivot, m_armor, m_iron, m_iron, m_bone, 0.135, 0.22, -0.04)

	_body_base_pos = Vector3(0.0, 0.34, 0.0)
	_body_pivot = _make_pivot(_root_pivot, "Body", _body_base_pos)

	var torso := _add_mesh(_body_pivot, _sphere(0.25, 0.44, 18, 12), m_armor, Vector3(0.0, 0.19, 0.0))
	torso.scale = Vector3(1.04, 0.94, 0.92)
	_add_mesh(_body_pivot, _cyl(0.23, 0.25, 0.09, 14), m_gold, Vector3(0.0, 0.08, 0.0))
	_add_mesh(_body_pivot, _box(Vector3(0.13, 0.10, 0.08)), m_crimson, Vector3(0.0, 0.08, -0.22))
	# Spiky leather loincloth flaps
	_add_mesh(_body_pivot, _box(Vector3(0.22, 0.17, 0.05)), m_crimson, Vector3(0.0, -0.02, -0.21)).rotation_degrees.x = 14.0
	_add_mesh(_body_pivot, _box(Vector3(0.22, 0.17, 0.05)), m_crimson, Vector3(0.0, -0.02, 0.21)).rotation_degrees.x = -14.0
	# Chest bandolier strap with spikes
	var strap := _add_mesh(_body_pivot, _box(Vector3(0.42, 0.07, 0.44)), m_iron, Vector3(0.0, 0.22, 0.0))
	strap.rotation_degrees.z = 32.0

	# Tattered short violet-crimson capelet
	_cape_rest_rot = Vector3(-0.26, 0.0, 0.0)
	_cape_pivot = _make_pivot(_body_pivot, "CapePivot", Vector3(0.0, 0.36, 0.18))
	_cape_pivot.rotation = _cape_rest_rot
	_add_mesh(_cape_pivot, _cape_mesh("raider_cape_geo", 0.38, 0.56, 0.54, 0.14, 0.045), m_cape)
	_add_mesh(_cape_pivot, _cape_trim_mesh("raider_cape_trim_geo", 0.38, 0.56, 0.54, 0.14, 0.056, 0.08), m_crimson)

	# Huge mischievous crimson imp head
	_head_base_pos = Vector3(0.0, 0.40, -0.03)
	_head_pivot = _make_pivot(_body_pivot, "Head", _head_base_pos)

	var head := _add_mesh(_head_pivot, _sphere(0.36, 0.66, 22, 14), m_skin, Vector3(0.0, 0.34, 0.0))
	head.scale = Vector3(1.10, 0.94, 0.98)

	# Violet spiked iron cap
	var cap := _add_mesh(_head_pivot, _sphere(0.39, 0.50, 20, 12), m_armor, Vector3(0.0, 0.44, 0.035))
	cap.scale = Vector3(1.06, 0.88, 1.03)
	_add_mesh(_head_pivot, _torus(0.33, 0.39, 20, 8), m_iron, Vector3(0.0, 0.41, 0.01)).rotation_degrees.x = -12.0
	# Top mohawk metal spike fin
	for i in range(3):
		var sp := _add_mesh(_head_pivot, _cyl(0.0, 0.055, 0.22 - i * 0.03, 8), m_crimson, Vector3(0.0, 0.72 - i * 0.05, -0.06 + i * 0.16))
		sp.rotation_degrees.x = -20.0 - i * 24.0

	# Big pointy sideways ears + curved ivory horns (unmistakable silhouette!)
	for side in [-1.0, 1.0]:
		var ear := _add_mesh(_head_pivot, _cyl(0.0, 0.10, 0.32, 8), m_skin, Vector3(side * 0.46, 0.31, 0.0))
		ear.rotation_degrees = Vector3(10.0, side * -12.0, side * -102.0)
		var horn := _add_mesh(_head_pivot, _cyl(0.0, 0.075, 0.28, 10), m_bone, Vector3(side * 0.24, 0.67, -0.04))
		horn.rotation_degrees = Vector3(-24.0, 0.0, side * -28.0)

	# Fierce glowing amber anime eyes + underbite fangs
	_add_anime_eyes(_head_pivot, m_eye, m_brow, m_crimson, Vector3(0.0, 0.31, -0.355), 0.14, 0.16, 0.19, 20.0)
	_add_mesh(_head_pivot, _box(Vector3(0.18, 0.03, 0.04)), m_brow, Vector3(0.0, 0.145, -0.345))
	for side in [-1.0, 1.0]:
		var fang := _add_mesh(_head_pivot, _cyl(0.0, 0.028, 0.08, 6), m_bone, Vector3(side * 0.065, 0.165, -0.358))
		fang.rotation_degrees.x = -12.0

	# Left arm with tiny spiky buckler
	_arm_l_base_pos = Vector3(-0.31, 0.30, 0.0)
	_arm_l_rest_rot = Vector3(0.35, 0.18, 0.34)
	_arm_l_pivot = _make_pivot(_body_pivot, "ArmL", _arm_l_base_pos)
	_arm_l_pivot.rotation = _arm_l_rest_rot
	_build_chibi_pauldron(_arm_l_pivot, m_armor, m_crimson, m_bone, -1.0, 0.14, true)
	_build_chibi_arm(_arm_l_pivot, m_skin, m_iron, m_armor, m_armor, 0.24)
	var buckler := _add_mesh(_arm_l_pivot, _cyl(0.17, 0.19, 0.06, 12), m_iron, Vector3(-0.10, -0.18, -0.05))
	buckler.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	var b_spike := _add_mesh(_arm_l_pivot, _cyl(0.0, 0.05, 0.13, 8), m_bone, Vector3(-0.16, -0.18, -0.05))
	b_spike.rotation_degrees.z = 90.0

	# Right arm with oversized jagged iron-crimson cleaver
	_arm_r_base_pos = Vector3(0.31, 0.30, 0.0)
	_arm_r_rest_rot = Vector3(0.42, -0.12, -0.28)
	_arm_r_pivot = _make_pivot(_body_pivot, "ArmR", _arm_r_base_pos)
	_arm_r_pivot.rotation = _arm_r_rest_rot
	_build_chibi_pauldron(_arm_r_pivot, m_armor, m_crimson, m_bone, 1.0, 0.14, true)
	_build_chibi_arm(_arm_r_pivot, m_skin, m_iron, m_armor, m_armor, 0.24)

	var cleaver := _make_pivot(_arm_r_pivot, "Cleaver", Vector3(0.02, -0.25, -0.05))
	cleaver.rotation_degrees = Vector3(-78.0, 0.0, 0.0)
	_add_mesh(cleaver, _cyl(0.038, 0.044, 0.72, 10), m_bone, Vector3(0.0, 0.16, 0.0))
	_add_mesh(cleaver, _box(Vector3(0.075, 0.48, 0.26)), m_iron, Vector3(0.0, 0.56, -0.10))
	_add_mesh(cleaver, _box(Vector3(0.08, 0.42, 0.065)), m_crimson, Vector3(0.0, 0.56, -0.22))
	var c_spike := _add_mesh(cleaver, _cyl(0.0, 0.06, 0.20, 6), m_iron, Vector3(0.0, 0.86, -0.04))
	c_spike.rotation_degrees.x = -18.0

	_enemy_arc = _add_mesh(
		_body_pivot,
		_slash_arc_mesh("enemy_arc_raider", 0.42, 0.96, -1.0, 1.35, 14),
		_mat("arc_crimson", Color(1.0, 0.22, 0.36, 0.68), 0.0, 0.2, Color(1.0, 0.16, 0.34), 2.1, true, 0.0, 0.0, true),
		Vector3(0.08, 0.28, -0.16)
	)
	_enemy_arc.rotation_degrees = Vector3(22.0, -35.0, 28.0)
	_enemy_arc.visible = false


# ==============================================================================
# BEAST: Chunky violet feral monster with crimson mane, claws & wagging tail
# ==============================================================================
func _build_beast() -> void:
	var m_fur := _mat("beast_fur", Color(0.42, 0.17, 0.72), 0.0, 0.66, Color.BLACK, 0.0, false, 0.35)
	var m_dark := _mat("beast_dark", Color(0.22, 0.08, 0.42), 0.0, 0.72, Color.BLACK, 0.0, false, 0.22)
	var m_mane := _mat("beast_mane", Color(0.86, 0.16, 0.42), 0.0, 0.58, Color(0.45, 0.04, 0.18), 0.18, false, 0.40)
	var m_bone := _mat("beast_bone", Color(0.98, 0.92, 0.78), 0.0, 0.38)
	var m_gem := _mat("beast_gem", Color(1.0, 0.22, 0.58), 0.0, 0.22, Color(1.0, 0.18, 0.52), 1.4)
	var m_eye := _eye_mat("beast_eye", Color(0.95, 0.14, 0.46), Color(1.0, 0.85, 0.20), Color(0.14, 0.03, 0.12), 0.72, "beast")
	var m_brow := _mat("beast_brow", Color(0.18, 0.05, 0.28), 0.0, 0.6)

	_leg_base_y = 0.21
	_leg_l_pivot = _make_pivot(_root_pivot, "LegL", Vector3(-0.20, _leg_base_y, 0.02))
	_leg_r_pivot = _make_pivot(_root_pivot, "LegR", Vector3(0.20, _leg_base_y, 0.02))
	_build_beast_paw(_leg_l_pivot, m_fur, m_dark, m_bone)
	_build_beast_paw(_leg_r_pivot, m_fur, m_dark, m_bone)

	_body_base_pos = Vector3(0.0, 0.33, 0.0)
	_body_pivot = _make_pivot(_root_pivot, "Body", _body_base_pos)

	# Squat wide chunky monster torso
	var torso := _add_mesh(_body_pivot, _sphere(0.32, 0.56, 20, 14), m_fur, Vector3(0.0, 0.21, 0.02))
	torso.scale = Vector3(1.16, 0.92, 1.04)
	# Lighter violet-indigo belly patch
	var belly := _add_mesh(_body_pivot, _sphere(0.23, 0.40, 16, 10), m_dark, Vector3(0.0, 0.17, -0.15))
	belly.scale = Vector3(1.0, 0.95, 0.72)

	# Thick spiky crimson-magenta mane ruff around shoulders (huge rear silhouette!)
	for i in range(8):
		var ang := TAU * float(i) / 8.0
		var ruff := _add_mesh(
			_body_pivot,
			_sphere(0.145, 0.28, 12, 8),
			m_mane,
			Vector3(sin(ang) * 0.27, 0.41, cos(ang) * 0.25 + 0.02)
		)
		ruff.scale = Vector3(0.95, 1.15, 0.85)
		ruff.rotation_degrees = Vector3(cos(ang) * -28.0, 0.0, sin(ang) * -28.0)

	# Dorsal glowing crystal spines down back
	for i in range(3):
		var sp := _add_mesh(_body_pivot, _cyl(0.0, 0.068, 0.22 - i * 0.025, 6), m_gem, Vector3(0.0, 0.35 - i * 0.10, 0.28 + i * 0.07))
		sp.rotation_degrees.x = -58.0 - i * 14.0

	# Curled fluffy spiked violet tail that wags energetically
	_tail_rest_rot = Vector3(0.45, 0.0, 0.0)
	_tail_pivot = _make_pivot(_body_pivot, "TailPivot", Vector3(0.0, 0.08, 0.30))
	_tail_pivot.rotation = _tail_rest_rot
	_add_mesh(_tail_pivot, _cap(0.095, 0.32, 12, 6), m_fur, Vector3(0.0, 0.14, 0.08)).rotation_degrees.x = -42.0
	var tail_tip := _add_mesh(_tail_pivot, _sphere(0.12, 0.26, 12, 8), m_mane, Vector3(0.0, 0.28, 0.20))
	tail_tip.scale = Vector3(0.85, 1.15, 0.95)
	_add_mesh(_tail_pivot, _cyl(0.0, 0.055, 0.16, 6), m_bone, Vector3(0.0, 0.38, 0.24)).rotation_degrees.x = -25.0

	# Huge feral chibi wolf-oni head
	_head_base_pos = Vector3(0.0, 0.39, -0.10)
	_head_pivot = _make_pivot(_body_pivot, "Head", _head_base_pos)

	var head := _add_mesh(_head_pivot, _sphere(0.38, 0.68, 22, 14), m_fur, Vector3(0.0, 0.32, 0.0))
	head.scale = Vector3(1.16, 0.96, 1.04)
	# Snout muzzle protruding toward -Z
	var muzzle := _add_mesh(_head_pivot, _box(Vector3(0.34, 0.18, 0.26)), m_dark, Vector3(0.0, 0.19, -0.32))
	muzzle.scale = Vector3(1.0, 0.96, 1.0)
	_add_mesh(_head_pivot, _sphere(0.068, 0.10, 10, 8), m_mane, Vector3(0.0, 0.26, -0.45))

	# Cute fierce underbite fangs
	for side in [-1.0, 1.0]:
		var fang := _add_mesh(_head_pivot, _cyl(0.0, 0.042, 0.13, 6), m_bone, Vector3(side * 0.105, 0.23, -0.435))
		fang.rotation_degrees.x = -10.0

	# Big expressive pointed ears + glowing crimson inner tuft + mini horns
	for side in [-1.0, 1.0]:
		var ear := _add_mesh(_head_pivot, _cyl(0.0, 0.13, 0.38, 8), m_fur, Vector3(side * 0.29, 0.64, 0.06))
		ear.rotation_degrees = Vector3(-16.0, 0.0, side * -26.0)
		var ear_in := _add_mesh(_head_pivot, _cyl(0.0, 0.075, 0.24, 6), m_mane, Vector3(side * 0.29, 0.62, 0.0))
		ear_in.rotation_degrees = Vector3(-16.0, 0.0, side * -26.0)
		var horn := _add_mesh(_head_pivot, _cyl(0.0, 0.055, 0.22, 8), m_bone, Vector3(side * 0.15, 0.67, -0.07))
		horn.rotation_degrees = Vector3(-28.0, 0.0, side * -12.0)

	# Fierce glowing magenta-gold anime eyes
	_add_anime_eyes(_head_pivot, m_eye, m_brow, m_mane, Vector3(0.0, 0.34, -0.375), 0.155, 0.165, 0.195, 22.0)

	# Heavy clawed beast arms
	_arm_l_base_pos = Vector3(-0.37, 0.28, -0.03)
	_arm_l_rest_rot = Vector3(0.32, 0.20, 0.36)
	_arm_l_pivot = _make_pivot(_body_pivot, "ArmL", _arm_l_base_pos)
	_arm_l_pivot.rotation = _arm_l_rest_rot
	_build_beast_arm(_arm_l_pivot, m_fur, m_mane, m_bone)

	_arm_r_base_pos = Vector3(0.37, 0.28, -0.03)
	_arm_r_rest_rot = Vector3(0.32, -0.20, -0.36)
	_arm_r_pivot = _make_pivot(_body_pivot, "ArmR", _arm_r_base_pos)
	_arm_r_pivot.rotation = _arm_r_rest_rot
	_build_beast_arm(_arm_r_pivot, m_fur, m_mane, m_bone)

	_enemy_arc = _add_mesh(
		_body_pivot,
		_slash_arc_mesh("enemy_arc_beast", 0.38, 0.92, -1.25, 1.25, 14),
		_mat("arc_magenta", Color(1.0, 0.20, 0.62, 0.68), 0.0, 0.2, Color(1.0, 0.16, 0.56), 2.3, true, 0.0, 0.0, true),
		Vector3(0.0, 0.26, -0.22)
	)
	_enemy_arc.rotation_degrees = Vector3(8.0, 0.0, 0.0)
	_enemy_arc.visible = false


# ==============================================================================
# CAPTAIN: Towering crimson & violet horned chibi warlord boss (~2.65 units tall)
# ==============================================================================
func _build_captain() -> void:
	var m_violet := _mat("cap_violet", Color(0.22, 0.09, 0.38), 0.42, 0.32, Color.BLACK, 0.0, false, 0.35, 0.42)
	var m_crimson := _mat("cap_crimson", Color(0.84, 0.12, 0.28), 0.18, 0.34, Color(0.38, 0.04, 0.12), 0.15, false, 0.36, 0.35)
	var m_gold := _mat("cap_gold", Color(0.95, 0.70, 0.20), 0.85, 0.26, Color.BLACK, 0.0, false, 0.25)
	var m_obsidian := _mat("cap_obsidian", Color(0.11, 0.06, 0.18), 0.55, 0.28)
	var m_bone := _mat("cap_bone", Color(0.96, 0.89, 0.75), 0.0, 0.40)
	var m_gem := _mat("cap_gem", Color(1.0, 0.22, 0.48), 0.0, 0.18, Color(1.0, 0.16, 0.42), 1.9)
	var m_cape := _mat("cap_cape", Color(0.68, 0.08, 0.24), 0.0, 0.62, Color.BLACK, 0.0, true, 0.28)
	var m_eye := _eye_mat("cap_eye", Color(1.0, 0.14, 0.36), Color(1.0, 0.72, 0.18), Color(0.10, 0.02, 0.08), 0.95, "fierce")
	var m_brow := _mat("cap_brow", Color(0.12, 0.03, 0.16), 0.0, 0.5)

	_leg_base_y = 0.33
	_leg_l_pivot = _make_pivot(_root_pivot, "LegL", Vector3(-0.21, _leg_base_y, 0.0))
	_leg_r_pivot = _make_pivot(_root_pivot, "LegR", Vector3(0.21, _leg_base_y, 0.0))
	_build_chibi_boot(_leg_l_pivot, m_violet, m_gold, m_obsidian, m_crimson, 0.21, 0.33, -0.06)
	_build_chibi_boot(_leg_r_pivot, m_violet, m_gold, m_obsidian, m_crimson, 0.21, 0.33, -0.06)

	_body_base_pos = Vector3(0.0, 0.50, 0.0)
	_body_pivot = _make_pivot(_root_pivot, "Body", _body_base_pos)

	# Massive armored warlord torso
	var torso := _add_mesh(_body_pivot, _sphere(0.39, 0.68, 22, 14), m_violet, Vector3(0.0, 0.28, 0.0))
	torso.scale = Vector3(1.14, 0.94, 0.96)
	_add_mesh(_body_pivot, _cyl(0.37, 0.40, 0.13, 18), m_obsidian, Vector3(0.0, 0.11, 0.0))
	var belt_buckle := _add_mesh(_body_pivot, _box(Vector3(0.22, 0.17, 0.10)), m_gold, Vector3(0.0, 0.11, -0.35))
	_add_mesh(_body_pivot, _sphere(0.065, 0.13, 10, 8), m_gem, Vector3(0.0, 0.11, -0.40))
	# Glowing crimson core diamond on chest
	var core_frame := _add_mesh(_body_pivot, _box(Vector3(0.20, 0.20, 0.08)), m_gold, Vector3(0.0, 0.34, -0.355))
	core_frame.rotation_degrees.z = 45.0
	var core_gem := _add_mesh(_body_pivot, _box(Vector3(0.11, 0.11, 0.095)), m_gem, Vector3(0.0, 0.34, -0.36))
	core_gem.rotation_degrees.z = 45.0
	# Layered heavy tassets
	for side in [-1.0, 1.0]:
		var tasset := _add_mesh(_body_pivot, _box(Vector3(0.28, 0.25, 0.34)), m_violet, Vector3(side * 0.33, -0.02, 0.0))
		tasset.rotation_degrees.z = side * 18.0
		var trim := _add_mesh(_body_pivot, _box(Vector3(0.30, 0.055, 0.36)), m_gold, Vector3(side * 0.355, -0.12, 0.0))
		trim.rotation_degrees.z = side * 18.0

	var gorget := _add_mesh(_body_pivot, _torus(0.23, 0.34, 22, 10), m_gold, Vector3(0.0, 0.56, 0.0))
	gorget.scale = Vector3(1.08, 0.72, 0.96)

	# Massive boss crimson-and-gold cape
	_cape_rest_rot = Vector3(-0.20, 0.0, 0.0)
	_cape_pivot = _make_pivot(_body_pivot, "CapePivot", Vector3(0.0, 0.56, 0.26))
	_cape_pivot.rotation = _cape_rest_rot
	_add_mesh(_cape_pivot, _cape_mesh("cap_cape_geo", 0.74, 1.00, 1.02, 0.24, 0.065), m_cape)
	_add_mesh(_cape_pivot, _cape_trim_mesh("cap_cape_trim_geo", 0.74, 1.00, 1.02, 0.24, 0.078, 0.13), m_gold)
	var b_sigil := _add_mesh(_cape_pivot, _box(Vector3(0.28, 0.28, 0.065)), m_gold, Vector3(0.0, -0.48, 0.19))
	b_sigil.rotation_degrees = Vector3(-13.0, 0.0, 45.0)
	var b_sigil_in := _add_mesh(_cape_pivot, _box(Vector3(0.16, 0.16, 0.078)), m_gem, Vector3(0.0, -0.48, 0.195))
	b_sigil_in.rotation_degrees = Vector3(-13.0, 0.0, 45.0)
	# Twin collar mantle fur puffs
	var mantle := _add_mesh(_cape_pivot, _cap(0.14, 0.74, 14, 6), m_obsidian, Vector3(0.0, 0.02, 0.03))
	mantle.rotation_degrees.z = 90.0

	# Enormous chibi horned warlord head
	_head_base_pos = Vector3(0.0, 0.62, -0.02)
	_head_pivot = _make_pivot(_body_pivot, "Head", _head_base_pos)

	# Dark inner shadow face under open great-helm
	var face := _add_mesh(_head_pivot, _sphere(0.41, 0.76, 22, 14), m_obsidian, Vector3(0.0, 0.40, -0.02))
	face.scale = Vector3(1.08, 0.98, 0.98)
	var helm := _add_mesh(_head_pivot, _sphere(0.49, 0.88, 26, 16), m_violet, Vector3(0.0, 0.46, 0.05))
	helm.scale = Vector3(1.08, 0.98, 1.04)
	# Crowned gold brow ring + jagged spikes
	var crown := _add_mesh(_head_pivot, _torus(0.42, 0.49, 26, 10), m_gold, Vector3(0.0, 0.56, 0.02))
	crown.scale = Vector3(1.08, 0.92, 1.04)
	crown.rotation_degrees.x = -8.0
	for side in [-1.0, 1.0]:
		var cheek := _add_mesh(_head_pivot, _box(Vector3(0.14, 0.36, 0.31)), m_violet, Vector3(side * 0.43, 0.33, -0.10))
		cheek.rotation_degrees = Vector3(8.0, side * -18.0, side * -8.0)
		_add_mesh(_head_pivot, _box(Vector3(0.05, 0.36, 0.08)), m_gold, Vector3(side * 0.39, 0.33, -0.25))
		# Sweeping colossal twin curved horns
		var h1 := _add_mesh(_head_pivot, _cyl(0.068, 0.11, 0.36, 10), m_bone, Vector3(side * 0.44, 0.64, -0.03))
		h1.rotation_degrees = Vector3(-16.0, 0.0, side * -56.0)
		var h2 := _add_mesh(_head_pivot, _cyl(0.0, 0.072, 0.40, 10), m_gold, Vector3(side * 0.62, 0.88, -0.09))
		h2.rotation_degrees = Vector3(-28.0, 0.0, side * -16.0)
		# Cheek spike accents
		_add_mesh(_head_pivot, _cyl(0.0, 0.05, 0.18, 8), m_gold, Vector3(side * 0.53, 0.39, 0.02)).rotation_degrees.z = side * -90.0

	# Central crimson gem on crown
	_add_mesh(_head_pivot, _box(Vector3(0.14, 0.24, 0.12)), m_gold, Vector3(0.0, 0.68, -0.37)).rotation_degrees.x = -20.0
	_add_mesh(_head_pivot, _sphere(0.07, 0.14, 10, 8), m_gem, Vector3(0.0, 0.69, -0.44))

	# Blazing fierce crimson-gold anime eyes inside shadowed visor
	_add_anime_eyes(_head_pivot, m_eye, m_brow, m_crimson, Vector3(0.0, 0.36, -0.415), 0.16, 0.17, 0.21, 18.0, false)

	# Towering spiky crimson warlord plume
	_plume_rest_rot = Vector3.ZERO
	_plume_pivot = _make_pivot(_head_pivot, "PlumePivot", Vector3(0.0, 0.90, 0.03))
	_add_mesh(_plume_pivot, _cyl(0.08, 0.10, 0.14, 14), m_gold, Vector3(0.0, 0.04, 0.0))
	for i in range(4):
		var seg := _add_mesh(
			_plume_pivot,
			_sphere(0.16 - i * 0.022, 0.38 - i * 0.04, 14, 8),
			m_crimson if i % 2 == 0 else m_gem,
			Vector3(0.0, 0.26 - i * 0.08, 0.08 + i * 0.20)
		)
		seg.scale = Vector3(0.68, 1.08, 1.25)
		seg.rotation_degrees.x = -20.0 - i * 32.0

	# Massive spiked twin pauldrons & chunky arms
	_arm_l_base_pos = Vector3(-0.48, 0.44, 0.0)
	_arm_l_rest_rot = Vector3(0.28, 0.16, 0.30)
	_arm_l_pivot = _make_pivot(_body_pivot, "ArmL", _arm_l_base_pos)
	_arm_l_pivot.rotation = _arm_l_rest_rot
	_build_chibi_pauldron(_arm_l_pivot, m_violet, m_gold, m_bone, -1.0, 0.24, true)
	_build_chibi_arm(_arm_l_pivot, m_violet, m_gold, m_crimson, m_obsidian, 0.36)

	_arm_r_base_pos = Vector3(0.48, 0.44, 0.0)
	_arm_r_rest_rot = Vector3(0.38, -0.14, -0.26)
	_arm_r_pivot = _make_pivot(_body_pivot, "ArmR", _arm_r_base_pos)
	_arm_r_pivot.rotation = _arm_r_rest_rot
	_build_chibi_pauldron(_arm_r_pivot, m_violet, m_gold, m_bone, 1.0, 0.24, true)
	_build_chibi_arm(_arm_r_pivot, m_violet, m_gold, m_crimson, m_obsidian, 0.36)

	# Colossal horned boss war-greataxe
	var axe := _make_pivot(_arm_r_pivot, "BossAxe", Vector3(0.04, -0.37, -0.06))
	axe.rotation_degrees = Vector3(-70.0, 0.0, 0.0)
	_add_mesh(axe, _cyl(0.055, 0.062, 1.56, 12), m_obsidian, Vector3(0.0, 0.50, 0.0))
	_add_mesh(axe, _sphere(0.10, 0.20, 12, 8), m_gold, Vector3(0.0, -0.28, 0.0))
	for ry in [0.05, 0.48, 0.90]:
		_add_mesh(axe, _cyl(0.08, 0.08, 0.065, 12), m_gold, Vector3(0.0, ry, 0.0))
	# Twin giant curved axe blades
	var a_hub := _make_pivot(axe, "AxeHead", Vector3(0.0, 1.12, 0.0))
	_add_mesh(a_hub, _box(Vector3(0.22, 0.34, 0.24)), m_violet, Vector3.ZERO)
	_add_mesh(a_hub, _sphere(0.11, 0.22, 12, 8), m_gem, Vector3(0.0, 0.0, 0.0)).scale = Vector3(1.2, 1.0, 1.0)
	for fz in [-1.0, 1.0]:
		var b_plate := _add_mesh(a_hub, _box(Vector3(0.09, 0.62, 0.34)), m_violet, Vector3(0.0, 0.0, fz * 0.28))
		var b_edge := _add_mesh(a_hub, _box(Vector3(0.10, 0.72, 0.11)), m_crimson, Vector3(0.0, 0.0, fz * 0.46))
		var b_trim := _add_mesh(a_hub, _box(Vector3(0.115, 0.20, 0.18)), m_gold, Vector3(0.0, 0.24, fz * 0.32))
		b_plate.rotation_degrees.x = fz * 6.0
		b_edge.rotation_degrees.x = fz * 6.0
		b_trim.rotation_degrees.x = fz * -18.0
	_add_mesh(a_hub, _cyl(0.0, 0.10, 0.38, 8), m_gold, Vector3(0.0, 0.36, 0.0))

	_enemy_arc = _add_mesh(
		_body_pivot,
		_slash_arc_mesh("enemy_arc_captain", 0.76, 1.82, -1.25, 1.85, 18),
		_mat("arc_boss", Color(1.0, 0.18, 0.42, 0.74), 0.0, 0.18, Color(1.0, 0.12, 0.38), 2.5, true, 0.0, 0.0, true),
		Vector3(0.12, 0.48, -0.22)
	)
	_enemy_arc.rotation_degrees = Vector3(16.0, -45.0, 32.0)
	_enemy_arc.visible = false


# ==============================================================================
# ANIMATION ROUTINES (lively, toy-bouncy, readable from behind)
# ==============================================================================
func _animate_hero(dt: float) -> void:
	var idle_bob := sin(_time * 3.1) * 0.025
	var step_sin := sin(_walk_phase)
	var hop := absf(sin(_walk_phase)) * 0.125
	var m := _move_blend
	var a := _attack_blend
	var p := _attack_progress

	# Attack phase envelopes: windup -> explosive slam/slash -> settle
	var wind := 0.0
	var strike := 0.0
	var arc_alpha := 0.0
	var torso_yaw := 0.0
	var torso_pitch := 0.0
	var lunge_z := 0.0
	var impact_squash := 0.0
	var weap_pitch := 0.0
	var weap_yaw := 0.0
	var weap_roll := 0.0
	var shield_pitch := 0.0
	var shield_yaw := 0.0

	if a > 0.001:
		if p < 0.28:
			var t := _ease_out_cubic(p / 0.28)
			wind = t
			torso_yaw = -0.52 * t
			torso_pitch = 0.22 * t
			impact_squash = -0.10 * t
			if _weapon == "hammer":
				weap_pitch = 1.95 * t
				weap_roll = -0.28 * t
				weap_yaw = -0.18 * t
			else:
				weap_pitch = 1.15 * t
				weap_yaw = -0.95 * t
				weap_roll = -0.62 * t
			shield_pitch = 0.35 * t
			shield_yaw = 0.28 * t
		elif p < 0.56:
			var t := _ease_in_out_quad((p - 0.28) / 0.28)
			strike = t
			lunge_z = -0.26 * sin(t * PI * 0.72)
			arc_alpha = sin(t * PI)
			if _weapon == "hammer":
				torso_yaw = lerpf(-0.52, 0.26, t)
				torso_pitch = lerpf(0.22, -0.34, t)
				weap_pitch = lerpf(1.95, -0.58, t)
				weap_roll = lerpf(-0.28, 0.14, t)
				weap_yaw = lerpf(-0.18, 0.20, t)
				impact_squash = -0.18 * pow(t, 2.0)
			else:
				torso_yaw = lerpf(-0.52, 0.68, t)
				torso_pitch = lerpf(0.22, -0.24, t)
				weap_pitch = lerpf(1.15, -0.24, t)
				weap_yaw = lerpf(-0.95, 1.38, t)
				weap_roll = lerpf(-0.62, 0.45, t)
				impact_squash = -0.14 * sin(t * PI)
			shield_pitch = lerpf(0.35, -0.40, t)
			shield_yaw = lerpf(0.28, -0.22, t)
		else:
			var t := _ease_out_cubic((p - 0.56) / 0.44)
			lunge_z = lerpf(-0.18, 0.0, t)
			if _weapon == "hammer":
				torso_yaw = lerpf(0.26, 0.0, t)
				torso_pitch = lerpf(-0.34, 0.0, t)
				weap_pitch = lerpf(-0.58, 0.0, t)
				weap_roll = lerpf(0.14, 0.0, t)
				weap_yaw = lerpf(0.20, 0.0, t)
				impact_squash = lerpf(-0.18, 0.0, t)
			else:
				torso_yaw = lerpf(0.68, 0.0, t)
				torso_pitch = lerpf(-0.24, 0.0, t)
				weap_pitch = lerpf(-0.24, 0.0, t)
				weap_yaw = lerpf(1.38, 0.0, t)
				weap_roll = lerpf(0.45, 0.0, t)
				impact_squash = lerpf(-0.08, 0.0, t)
			shield_pitch = lerpf(-0.40, 0.0, t)
			shield_yaw = lerpf(-0.22, 0.0, t)

	# Body bob, squash/stretch, lean & waddle roll (super lively from behind!)
	var bounce_sq := (absf(step_sin) - 0.5) * 0.10 * m + impact_squash * a
	var idle_sq := sin(_time * 3.1) * 0.018 * (1.0 - m)
	var sy := 1.0 + bounce_sq + idle_sq
	var sxz := 1.0 - (bounce_sq + idle_sq) * 0.52

	_body_pivot.position = _body_base_pos + Vector3(
		step_sin * 0.04 * m,
		idle_bob * (1.0 - m) + hop * m - absf(impact_squash) * 0.10 * a,
		lunge_z * a
	)
	_body_pivot.scale = Vector3(sxz, sy, sxz)
	_body_pivot.rotation = Vector3(
		(-0.15 * m) + (torso_pitch * a),
		(step_sin * 0.11 * m) + (torso_yaw * a),
		-step_sin * 0.11 * m
	)

	# Cute head bounce counter-balance
	_head_pivot.position = _head_base_pos + Vector3(0.0, sin(_time * 3.1 - 0.5) * 0.012 * (1.0 - m), 0.0)
	_head_pivot.rotation = Vector3(
		0.07 * m + 0.08 * wind * a - 0.10 * strike * a,
		sin(_time * 1.4) * 0.05 * (1.0 - m) * (1.0 - a) - torso_yaw * 0.45 * a,
		step_sin * 0.075 * m + sin(_time * 2.1) * 0.03 * (1.0 - m)
	)

	# Plume trailing whip physics
	var target_plume := -0.05 + sin(_time * 3.4 - 0.7) * 0.05 + (0.28 + absf(step_sin) * 0.16) * m + (0.26 * wind - 0.36 * strike) * a
	_plume_lag = lerpf(_plume_lag, target_plume, clampf(dt * 12.0, 0.0, 1.0))
	_plume_pivot.rotation = Vector3(_plume_lag, -torso_yaw * 0.35 * a, step_sin * 0.12 * m)

	# Cape billowing backward (negative X swings hanging cape toward +Z!)
	var target_cape := -0.18 - sin(_time * 2.6) * 0.05 - (0.48 + absf(step_sin) * 0.18) * m - (0.44 * strike - 0.12 * wind) * a
	_cape_lag = lerpf(_cape_lag, target_cape, clampf(dt * 10.0, 0.0, 1.0))
	_cape_pivot.rotation = Vector3(_cape_lag, -step_sin * 0.09 * m - torso_yaw * 0.25 * a, -step_sin * 0.08 * m)

	# Arms
	_arm_l_pivot.rotation = _arm_l_rest_rot + Vector3(
		-step_sin * 0.65 * m + shield_pitch * a,
		shield_yaw * a,
		0.05 * sin(_time * 3.1) * (1.0 - m)
	)
	_arm_r_pivot.rotation = _arm_r_rest_rot + Vector3(
		step_sin * 0.58 * m + weap_pitch * a,
		weap_yaw * a,
		weap_roll * a - 0.04 * sin(_time * 3.1) * (1.0 - m)
	)

	# Weapon swing arcs
	if _hammer_arc != null:
		var show_h := (_weapon == "hammer" and a > 0.1 and arc_alpha > 0.06)
		_hammer_arc.visible = show_h
		if show_h:
			_hammer_arc.scale = Vector3.ONE * lerpf(0.76, 1.12, strike)
			_hammer_arc.rotation_degrees = Vector3(lerpf(30.0, -24.0, strike), -90.0, -82.0)
	if _sword_arc != null:
		var show_s := (_weapon == "sword" and a > 0.1 and arc_alpha > 0.06)
		_sword_arc.visible = show_s
		if show_s:
			_sword_arc.scale = Vector3.ONE * lerpf(0.80, 1.14, strike)
			_sword_arc.rotation_degrees = Vector3(12.0, lerpf(-38.0, 48.0, strike), 10.0)

	# Chibi legs
	_leg_l_pivot.rotation = Vector3(step_sin * 0.85 * m - 0.18 * strike * a, 0.0, 0.0)
	_leg_r_pivot.rotation = Vector3(-step_sin * 0.85 * m + 0.28 * strike * a, 0.0, 0.0)
	_leg_l_pivot.position.y = _leg_base_y + maxf(0.0, step_sin) * 0.09 * m
	_leg_r_pivot.position.y = _leg_base_y + maxf(0.0, -step_sin) * 0.09 * m


func _animate_raider(dt: float) -> void:
	var m := _move_blend
	var a := _attack_blend
	var p := _attack_progress
	var step_sin := sin(_walk_phase)
	var hop := absf(step_sin) * 0.11

	var weap_pitch := 0.0
	var weap_roll := 0.0
	var torso_yaw := 0.0
	var torso_pitch := 0.0
	var lunge_z := 0.0
	var show_arc := false
	var arc_t := 0.0

	if a > 0.001:
		if p < 0.30:
			var t := _ease_out_cubic(p / 0.30)
			weap_pitch = 1.65 * t
			weap_roll = -0.35 * t
			torso_yaw = -0.45 * t
			torso_pitch = 0.16 * t
		elif p < 0.58:
			var t := _ease_in_out_quad((p - 0.30) / 0.28)
			arc_t = t
			show_arc = sin(t * PI) > 0.08
			weap_pitch = lerpf(1.65, -0.82, t)
			weap_roll = lerpf(-0.35, 0.35, t)
			torso_yaw = lerpf(-0.45, 0.55, t)
			torso_pitch = lerpf(0.16, -0.35, t)
			lunge_z = -0.22 * sin(t * PI * 0.78)
		else:
			var t := _ease_out_cubic((p - 0.58) / 0.42)
			weap_pitch = lerpf(-0.82, 0.0, t)
			weap_roll = lerpf(0.35, 0.0, t)
			torso_yaw = lerpf(0.55, 0.0, t)
			torso_pitch = lerpf(-0.35, 0.0, t)
			lunge_z = lerpf(-0.14, 0.0, t)

	var sq := (absf(step_sin) - 0.5) * 0.12 * m
	_body_pivot.position = _body_base_pos + Vector3(step_sin * 0.04 * m, sin(_time * 4.2) * 0.02 * (1.0 - m) + hop * m, lunge_z * a)
	_body_pivot.scale = Vector3(1.0 - sq * 0.5, 1.0 + sq, 1.0 - sq * 0.5)
	_body_pivot.rotation = Vector3(-0.20 * m + torso_pitch * a, step_sin * 0.14 * m + torso_yaw * a, -step_sin * 0.14 * m)
	_head_pivot.rotation = Vector3(0.08 * m, sin(_time * 2.2) * 0.08 * (1.0 - m) - torso_yaw * 0.35 * a, step_sin * 0.09 * m)

	var target_cape := -0.26 - (0.50 + absf(step_sin) * 0.22) * m - 0.35 * a
	_cape_lag = lerpf(_cape_lag, target_cape, clampf(dt * 12.0, 0.0, 1.0))
	_cape_pivot.rotation = Vector3(_cape_lag, -step_sin * 0.12 * m, 0.0)

	_arm_l_pivot.rotation = _arm_l_rest_rot + Vector3(-step_sin * 0.72 * m - 0.35 * a, 0.0, 0.0)
	_arm_r_pivot.rotation = _arm_r_rest_rot + Vector3(step_sin * 0.65 * m + weap_pitch * a, 0.0, weap_roll * a)
	_leg_l_pivot.rotation = Vector3(step_sin * 0.90 * m, 0.0, 0.0)
	_leg_r_pivot.rotation = Vector3(-step_sin * 0.90 * m, 0.0, 0.0)
	_leg_l_pivot.position.y = _leg_base_y + maxf(0.0, step_sin) * 0.08 * m
	_leg_r_pivot.position.y = _leg_base_y + maxf(0.0, -step_sin) * 0.08 * m

	if _enemy_arc != null:
		_enemy_arc.visible = show_arc and a > 0.1
		if _enemy_arc.visible:
			_enemy_arc.scale = Vector3.ONE * lerpf(0.75, 1.15, arc_t)


func _animate_beast(_dt: float) -> void:
	var m := _move_blend
	var a := _attack_blend
	var p := _attack_progress
	var step_sin := sin(_walk_phase)
	var hop := absf(step_sin) * 0.13

	var claw_pitch := 0.0
	var torso_pitch := 0.0
	var lunge_z := 0.0
	var show_arc := false
	var arc_t := 0.0

	if a > 0.001:
		if p < 0.28:
			var t := _ease_out_cubic(p / 0.28)
			claw_pitch = 1.45 * t
			torso_pitch = 0.24 * t
			lunge_z = 0.10 * t
		elif p < 0.56:
			var t := _ease_in_out_quad((p - 0.28) / 0.28)
			arc_t = t
			show_arc = sin(t * PI) > 0.08
			claw_pitch = lerpf(1.45, -1.25, t)
			torso_pitch = lerpf(0.24, -0.44, t)
			lunge_z = lerpf(0.10, -0.32, t)
		else:
			var t := _ease_out_cubic((p - 0.56) / 0.44)
			claw_pitch = lerpf(-1.25, 0.0, t)
			torso_pitch = lerpf(-0.44, 0.0, t)
			lunge_z = lerpf(-0.32, 0.0, t)

	var sq := (absf(step_sin) - 0.5) * 0.14 * m
	_body_pivot.position = _body_base_pos + Vector3(0.0, sin(_time * 4.5) * 0.025 * (1.0 - m) + hop * m, lunge_z * a)
	_body_pivot.scale = Vector3(1.0 - sq * 0.55, 1.0 + sq, 1.0 - sq * 0.55)
	_body_pivot.rotation = Vector3(-0.22 * m + torso_pitch * a, step_sin * 0.10 * m, -step_sin * 0.13 * m)
	_head_pivot.rotation = Vector3(0.12 * m - torso_pitch * 0.5 * a, sin(_time * 2.6) * 0.07 * (1.0 - m), step_sin * 0.09 * m)

	# Wild happy/feral wagging tail
	if _tail_pivot != null:
		var wag_speed := lerpf(4.8, 12.0, m)
		_tail_pivot.rotation = _tail_rest_rot + Vector3(sin(_time * wag_speed * 0.5) * 0.15, sin(_time * wag_speed) * (0.42 + 0.25 * m), 0.0)

	_arm_l_pivot.rotation = _arm_l_rest_rot + Vector3(step_sin * 0.65 * m + claw_pitch * a, 0.0, 0.12 * a)
	_arm_r_pivot.rotation = _arm_r_rest_rot + Vector3(-step_sin * 0.65 * m + claw_pitch * a, 0.0, -0.12 * a)
	_leg_l_pivot.rotation = Vector3(-step_sin * 0.85 * m, 0.0, 0.0)
	_leg_r_pivot.rotation = Vector3(step_sin * 0.85 * m, 0.0, 0.0)
	_leg_l_pivot.position.y = _leg_base_y + maxf(0.0, -step_sin) * 0.08 * m
	_leg_r_pivot.position.y = _leg_base_y + maxf(0.0, step_sin) * 0.08 * m

	if _enemy_arc != null:
		_enemy_arc.visible = show_arc and a > 0.1
		if _enemy_arc.visible:
			_enemy_arc.scale = Vector3.ONE * lerpf(0.75, 1.22, arc_t)


func _animate_captain(dt: float) -> void:
	var m := _move_blend
	var a := _attack_blend
	var p := _attack_progress
	var step_sin := sin(_walk_phase)
	var hop := absf(step_sin) * 0.11

	var weap_pitch := 0.0
	var weap_yaw := 0.0
	var weap_roll := 0.0
	var torso_yaw := 0.0
	var torso_pitch := 0.0
	var lunge_z := 0.0
	var impact_sq := 0.0
	var show_arc := false
	var arc_t := 0.0

	if a > 0.001:
		if p < 0.34:
			var t := _ease_out_cubic(p / 0.34)
			weap_pitch = 1.95 * t
			weap_roll = -0.32 * t
			torso_yaw = -0.58 * t
			torso_pitch = 0.24 * t
			impact_sq = -0.08 * t
		elif p < 0.62:
			var t := _ease_in_out_quad((p - 0.34) / 0.28)
			arc_t = t
			show_arc = sin(t * PI) > 0.06
			weap_pitch = lerpf(1.95, -0.60, t)
			weap_yaw = lerpf(0.0, 0.42, t)
			weap_roll = lerpf(-0.32, 0.22, t)
			torso_yaw = lerpf(-0.58, 0.46, t)
			torso_pitch = lerpf(0.24, -0.34, t)
			lunge_z = -0.30 * sin(t * PI * 0.72)
			impact_sq = -0.18 * pow(t, 2.0)
		else:
			var t := _ease_out_cubic((p - 0.62) / 0.38)
			weap_pitch = lerpf(-0.60, 0.0, t)
			weap_yaw = lerpf(0.42, 0.0, t)
			weap_roll = lerpf(0.22, 0.0, t)
			torso_yaw = lerpf(0.46, 0.0, t)
			torso_pitch = lerpf(-0.34, 0.0, t)
			lunge_z = lerpf(-0.20, 0.0, t)
			impact_sq = lerpf(-0.18, 0.0, t)

	var sq := (absf(step_sin) - 0.5) * 0.09 * m + impact_sq * a
	_body_pivot.position = _body_base_pos + Vector3(step_sin * 0.05 * m, sin(_time * 2.4) * 0.025 * (1.0 - m) + hop * m - absf(impact_sq) * 0.12 * a, lunge_z * a)
	_body_pivot.scale = Vector3(1.0 - sq * 0.5, 1.0 + sq, 1.0 - sq * 0.5)
	_body_pivot.rotation = Vector3(-0.12 * m + torso_pitch * a, step_sin * 0.12 * m + torso_yaw * a, -step_sin * 0.11 * m)
	_head_pivot.rotation = Vector3(0.05 * m + 0.08 * torso_pitch * a, -torso_yaw * 0.40 * a, step_sin * 0.06 * m)

	var target_plume := -0.06 + sin(_time * 2.6 - 0.6) * 0.05 + 0.24 * m - 0.32 * torso_pitch * a
	_plume_lag = lerpf(_plume_lag, target_plume, clampf(dt * 9.0, 0.0, 1.0))
	_plume_pivot.rotation = Vector3(_plume_lag, -torso_yaw * 0.3 * a, step_sin * 0.09 * m)

	var target_cape := -0.20 - sin(_time * 2.1) * 0.05 - (0.42 + absf(step_sin) * 0.15) * m - 0.38 * a
	_cape_lag = lerpf(_cape_lag, target_cape, clampf(dt * 8.0, 0.0, 1.0))
	_cape_pivot.rotation = Vector3(_cape_lag, -step_sin * 0.10 * m - torso_yaw * 0.22 * a, 0.0)

	_arm_l_pivot.rotation = _arm_l_rest_rot + Vector3(-step_sin * 0.52 * m - 0.28 * a, 0.0, 0.08 * a)
	_arm_r_pivot.rotation = _arm_r_rest_rot + Vector3(step_sin * 0.48 * m + weap_pitch * a, weap_yaw * a, weap_roll * a)
	_leg_l_pivot.rotation = Vector3(step_sin * 0.72 * m, 0.0, 0.0)
	_leg_r_pivot.rotation = Vector3(-step_sin * 0.72 * m, 0.0, 0.0)
	_leg_l_pivot.position.y = _leg_base_y + maxf(0.0, step_sin) * 0.09 * m
	_leg_r_pivot.position.y = _leg_base_y + maxf(0.0, -step_sin) * 0.09 * m

	if _enemy_arc != null:
		_enemy_arc.visible = show_arc and a > 0.1
		if _enemy_arc.visible:
			_enemy_arc.scale = Vector3.ONE * lerpf(0.78, 1.18, arc_t)
			_enemy_arc.rotation_degrees = Vector3(16.0, lerpf(-68.0, 18.0, arc_t), 32.0)


# ==============================================================================
# SHARED PART BUILDERS
# ==============================================================================
func _build_chibi_boot(pivot: Node3D, m_main: Material, m_trim: Material, m_sole: Material, m_toe: Material, radius: float, leg_h: float, toe_z: float) -> void:
	# Chunky rounded sole resting strictly at world y = 0.0 (pivot sits at y = leg_h)
	var sole_h := 0.065
	var sole_y := -leg_h + sole_h * 0.5
	var sole := _add_mesh(pivot, _box(Vector3(radius * 1.45, sole_h, radius * 2.05)), m_sole, Vector3(0.0, sole_y, toe_z))
	sole.scale = Vector3(1.0, 1.0, 1.0)
	# Rounded toe cap (clamped above sole bottom so boots rest strictly on y = 0.0)
	var toe_r_y := radius * 0.625 * 0.85
	var toe_y := maxf(sole_y + 0.055, -leg_h + toe_r_y)
	var toe := _add_mesh(pivot, _sphere(radius * 0.76, radius * 1.25, 14, 10), m_toe, Vector3(0.0, toe_y, toe_z - radius * 0.30))
	toe.scale = Vector3(0.95, 0.85, 1.18)
	# Boot shaft + cuff rim
	_add_mesh(pivot, _cyl(radius * 0.72, radius * 0.82, leg_h - sole_h * 0.5, 14), m_main, Vector3(0.0, -leg_h * 0.36, 0.0))
	_add_mesh(pivot, _torus(radius * 0.58, radius * 0.84, 14, 8), m_trim, Vector3(0.0, -0.055, 0.0))


func _build_beast_paw(pivot: Node3D, m_fur: Material, m_dark: Material, m_bone: Material) -> void:
	# Paw base resting cleanly at y = 0.0 (pivot at y = 0.21)
	var pad := _add_mesh(pivot, _sphere(0.145, 0.17, 14, 8), m_dark, Vector3(0.0, -0.135, -0.045))
	pad.scale = Vector3(1.05, 0.88, 1.28)
	_add_mesh(pivot, _cyl(0.11, 0.13, 0.19, 12), m_fur, Vector3(0.0, -0.05, 0.0))
	for side in [-1.0, 0.0, 1.0]:
		var claw := _add_mesh(pivot, _cyl(0.0, 0.028, 0.10, 6), m_bone, Vector3(side * 0.065, -0.165, -0.205))
		claw.rotation_degrees.x = -76.0


func _build_chibi_pauldron(arm_pivot: Node3D, m_main: Material, m_trim: Material, m_accent: Material, side: float, radius: float, spiked: bool = false) -> void:
	var dome := _add_mesh(arm_pivot, _sphere(radius, radius * 1.65, 16, 10), m_main, Vector3(side * 0.04, 0.04, 0.0))
	dome.scale = Vector3(1.08, 0.88, 1.06)
	var rim := _add_mesh(arm_pivot, _torus(radius * 0.72, radius * 1.02, 16, 8), m_trim, Vector3(side * 0.045, -0.015, 0.0))
	rim.rotation_degrees.z = side * -18.0
	if spiked:
		var sp := _add_mesh(arm_pivot, _cyl(0.0, radius * 0.30, radius * 0.95, 8), m_accent, Vector3(side * (radius * 0.85), radius * 0.56, 0.0))
		sp.rotation_degrees.z = side * -42.0
	else:
		_add_mesh(arm_pivot, _sphere(radius * 0.24, radius * 0.42, 10, 8), m_accent, Vector3(side * 0.09, radius * 0.80, 0.0))


func _build_chibi_arm(arm_pivot: Node3D, m_main: Material, m_trim: Material, m_gauntlet: Material, m_under: Material, length: float) -> void:
	_add_mesh(arm_pivot, _cap(0.088, length, 12, 6), m_under, Vector3(0.0, -length * 0.44, 0.0))
	_add_mesh(arm_pivot, _cyl(0.098, 0.112, length * 0.48, 12), m_main, Vector3(0.0, -length * 0.62, 0.0))
	_add_mesh(arm_pivot, _torus(0.072, 0.112, 12, 8), m_trim, Vector3(0.0, -length * 0.84, 0.0))
	# Chunky rounded mitten hand
	_add_mesh(arm_pivot, _sphere(0.11, 0.20, 12, 8), m_gauntlet, Vector3(0.0, -length - 0.01, -0.01))


func _build_beast_arm(arm_pivot: Node3D, m_fur: Material, m_mane: Material, m_bone: Material) -> void:
	_add_mesh(arm_pivot, _sphere(0.16, 0.26, 14, 8), m_mane, Vector3(0.0, 0.02, 0.0))
	_add_mesh(arm_pivot, _cap(0.105, 0.34, 12, 6), m_fur, Vector3(0.0, -0.14, 0.0))
	_add_mesh(arm_pivot, _sphere(0.135, 0.22, 12, 8), m_fur, Vector3(0.0, -0.32, -0.02))
	for side in [-1.0, 0.0, 1.0]:
		var claw := _add_mesh(arm_pivot, _cyl(0.0, 0.032, 0.16, 6), m_bone, Vector3(side * 0.055, -0.43, -0.08))
		claw.rotation_degrees.x = -38.0


# Places large glossy anime eyes with catchlights, sculpted brows, and rosy cheeks on -Z face.
func _add_anime_eyes(parent: Node3D, m_eye: Material, m_brow: Material, m_blush: Material, center: Vector3, eye_x: float, eye_w: float, eye_h: float, brow_tilt_deg: float, with_blush: bool = true) -> void:
	var quad := _eye_quad_mesh(eye_w, eye_h)
	for side in [-1.0, 1.0]:
		var eye := _add_mesh(parent, quad, m_eye, center + Vector3(side * eye_x, 0.0, 0.008 * absf(side)))
		eye.rotation_degrees.y = side * -21.0
		eye.rotation_degrees.x = -4.0
		var brow := _add_mesh(parent, _box(Vector3(eye_w * 0.96, 0.032, 0.035)), m_brow, center + Vector3(side * eye_x, eye_h * 0.56, -0.012))
		brow.rotation_degrees = Vector3(-4.0, side * -21.0, side * brow_tilt_deg)
		if with_blush:
			var blush := _add_mesh(parent, _sphere(0.048, 0.056, 10, 6), m_blush, center + Vector3(side * (eye_x + 0.068), -eye_h * 0.44, 0.025))
			blush.scale = Vector3(1.25, 0.65, 0.35)
			blush.rotation_degrees.y = side * -28.0


func _make_pivot(parent: Node3D, pivot_name: String, pos: Vector3 = Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = pivot_name
	n.position = pos
	parent.add_child(n)
	return n


func _add_mesh(parent: Node3D, mesh: Mesh, material: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


# ==============================================================================
# CACHED MATERIALS, TEXTURES & PRIMITIVE / PROCEDURAL MESHES
# ==============================================================================
static func _mat(
	key: String,
	color: Color,
	metallic: float = 0.0,
	roughness: float = 0.45,
	emission: Color = Color.BLACK,
	emission_energy: float = 0.0,
	cull_disabled: bool = false,
	rim: float = 0.0,
	clearcoat: float = 0.0,
	unshaded_trans: bool = false
) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emission_energy
	if cull_disabled:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if rim > 0.0:
		m.rim_enabled = true
		m.rim = rim
		m.rim_tint = 0.45
	if clearcoat > 0.0:
		m.clearcoat_enabled = true
		m.clearcoat = clearcoat
		m.clearcoat_roughness = 0.28
	if unshaded_trans:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_cache[key] = m
	return m


static func _eye_mat(key: String, iris_top: Color, iris_bot: Color, pupil_color: Color, glow_energy: float, style: String) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var tex := _eye_texture(key, iris_top, iris_bot, pupil_color, style)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.14
	m.metallic = 0.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow_energy > 0.0:
		m.emission_enabled = true
		m.emission_texture = tex
		m.emission_energy_multiplier = glow_energy
	_mat_cache[key] = m
	return m


# Procedurally draws a crisp 128x128 anime eye texture with gradient iris & double catchlights.
static func _eye_texture(key: String, iris_top: Color, iris_bot: Color, pupil_color: Color, style: String) -> ImageTexture:
	var tkey := "eye_tex_" + key
	if _tex_cache.has(tkey):
		return _tex_cache[tkey] as ImageTexture
	var w := 128
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var lash_col := Color(0.06, 0.06, 0.14, 1.0)
	var sclera_col := Color(0.98, 0.98, 1.0, 1.0)
	if style == "beast" or key == "cap_eye":
		sclera_col = Color(0.16, 0.05, 0.16, 1.0)

	for py in range(h):
		var v := (float(py) + 0.5) / float(h)
		for px in range(w):
			var u := (float(px) + 0.5) / float(w)
			var dx := (u - 0.5) / 0.45
			var dy := (v - 0.52) / 0.44
			var r_sclera := dx * dx + dy * dy
			if r_sclera > 1.0:
				continue

			var col := sclera_col
			# Subtle cool shadow under upper lid
			if v < 0.34:
				col = col.lerp(Color(0.76, 0.82, 0.96, 1.0), clampf((0.34 - v) * 2.2, 0.0, 0.65))

			# Large anime iris
			var idx := (u - 0.5) / 0.31
			var idy := (v - 0.54) / 0.34
			var r_iris := idx * idx + idy * idy
			if r_iris <= 1.0:
				var grad_t := clampf((v - 0.22) / 0.66, 0.0, 1.0)
				col = iris_top.lerp(iris_bot, pow(grad_t, 1.15))
				# Dark crisp iris outline
				if r_iris > 0.78:
					col = col.lerp(lash_col, (r_iris - 0.78) / 0.22 * 0.82)
				# Luminous lower anime crescent sparkle
				if v > 0.63 and r_iris < 0.74:
					var glow := clampf((v - 0.63) / 0.18, 0.0, 1.0) * (1.0 - absf(u - 0.5) * 2.2)
					col = col.lerp(Color(1.0, 1.0, 0.96, 1.0), clampf(glow * 0.55, 0.0, 0.65))

			# Central pupil (slightly vertical slit for beast/fierce)
			var p_rx := 0.12 if style == "beast" else 0.155
			var pdx := (u - 0.5) / p_rx
			var pdy := (v - 0.53) / 0.205
			if pdx * pdx + pdy * pdy <= 1.0:
				col = pupil_color

			# Thick curved upper eyelash band
			var lid_curve := 0.21 + absf(u - 0.5) * absf(u - 0.5) * (0.42 if style == "hero" else 0.68)
			if v < lid_curve:
				col = lash_col
			elif v > 0.89 and r_sclera > 0.55:
				col = lash_col

			# Big upper-left glossy white catchlight + small lower-right sparkle dot
			var c1x := (u - 0.36) / 0.125
			var c1y := (v - 0.36) / 0.11
			var c2x := (u - 0.64) / 0.062
			var c2y := (v - 0.68) / 0.062
			if c1x * c1x + c1y * c1y <= 1.0 or c2x * c2x + c2y * c2y <= 1.0:
				col = Color(1.0, 1.0, 1.0, 1.0)

			# Soft anti-aliased edge
			var edge_a := clampf((1.0 - r_sclera) * 14.0, 0.0, 1.0)
			col.a = edge_a
			img.set_pixel(px, py, col)

	var tex := ImageTexture.create_from_image(img)
	_tex_cache[tkey] = tex
	return tex


static func _box(size: Vector3) -> BoxMesh:
	var k := "box_%s" % str(size)
	if _mesh_cache.has(k):
		return _mesh_cache[k] as BoxMesh
	var m := BoxMesh.new()
	m.size = size
	_mesh_cache[k] = m
	return m


static func _sphere(radius: float, height: float = -1.0, radial: int = 20, rings: int = 12) -> SphereMesh:
	var h := height if height > 0.0 else radius * 2.0
	var k := "sph_%.3f_%.3f_%d_%d" % [radius, h, radial, rings]
	if _mesh_cache.has(k):
		return _mesh_cache[k] as SphereMesh
	var m := SphereMesh.new()
	m.radius = radius
	m.height = h
	m.radial_segments = radial
	m.rings = rings
	_mesh_cache[k] = m
	return m


static func _cyl(top_r: float, bot_r: float, height: float, radial: int = 16) -> CylinderMesh:
	var k := "cyl_%.3f_%.3f_%.3f_%d" % [top_r, bot_r, height, radial]
	if _mesh_cache.has(k):
		return _mesh_cache[k] as CylinderMesh
	var m := CylinderMesh.new()
	m.top_radius = top_r
	m.bottom_radius = bot_r
	m.height = height
	m.radial_segments = radial
	_mesh_cache[k] = m
	return m


static func _cap(radius: float, height: float, radial: int = 14, rings: int = 6) -> CapsuleMesh:
	var k := "cap_%.3f_%.3f_%d_%d" % [radius, height, radial, rings]
	if _mesh_cache.has(k):
		return _mesh_cache[k] as CapsuleMesh
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = radial
	m.rings = rings
	_mesh_cache[k] = m
	return m


static func _torus(inner_r: float, outer_r: float, rings: int = 20, ring_segs: int = 10) -> TorusMesh:
	var k := "tor_%.3f_%.3f_%d_%d" % [inner_r, outer_r, rings, ring_segs]
	if _mesh_cache.has(k):
		return _mesh_cache[k] as TorusMesh
	var m := TorusMesh.new()
	m.inner_radius = inner_r
	m.outer_radius = outer_r
	m.rings = rings
	m.ring_segments = ring_segs
	_mesh_cache[k] = m
	return m


static func _eye_quad_mesh(w: float, h: float) -> ArrayMesh:
	var k := "eye_q_%.3f_%.3f" % [w, h]
	if _mesh_cache.has(k):
		return _mesh_cache[k] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := w * 0.5
	var hh := h * 0.5
	# Quad facing -Z so front of head shows UV (0,0) top-left correctly
	var p0 := Vector3(hw, hh, 0.0)
	var p1 := Vector3(-hw, hh, 0.0)
	var p2 := Vector3(-hw, -hh, 0.0)
	var p3 := Vector3(hw, -hh, 0.0)
	var n := Vector3(0.0, 0.0, -1.0)

	st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
	st.set_normal(n); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p1)
	st.set_normal(n); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p2)

	st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
	st.set_normal(n); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p2)
	st.set_normal(n); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p3)

	var mesh := st.commit()
	_mesh_cache[k] = mesh
	return mesh


# Thick sculpted curved cape mesh flaring downward and slightly toward +Z.
static func _cape_mesh(key: String, top_w: float, bot_w: float, length: float, curve_z: float, thickness: float) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var seg_x := 8
	var seg_y := 6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: float in [1.0, -1.0]:
		var z_off: float = face * thickness * 0.5
		for iy in range(seg_y):
			var v0 := float(iy) / float(seg_y)
			var v1 := float(iy + 1) / float(seg_y)
			for ix in range(seg_x):
				var u0 := float(ix) / float(seg_x) - 0.5
				var u1 := float(ix + 1) / float(seg_x) - 0.5
				var a := _cape_point(u0, v0, top_w, bot_w, length, curve_z, z_off)
				var b := _cape_point(u1, v0, top_w, bot_w, length, curve_z, z_off)
				var c := _cape_point(u1, v1, top_w, bot_w, length, curve_z, z_off)
				var d := _cape_point(u0, v1, top_w, bot_w, length, curve_z, z_off)
				if face > 0.0:
					st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
					st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)
				else:
					st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
					st.add_vertex(a); st.add_vertex(d); st.add_vertex(c)
	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


static func _cape_trim_mesh(key: String, top_w: float, bot_w: float, length: float, curve_z: float, thickness: float, band_h: float) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var seg_x := 8
	var v_start := clampf(1.0 - band_h / length, 0.5, 0.98)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: float in [1.0, -1.0]:
		var z_off: float = face * thickness * 0.5
		for ix in range(seg_x):
			var u0 := float(ix) / float(seg_x) - 0.5
			var u1 := float(ix + 1) / float(seg_x) - 0.5
			var a := _cape_point(u0, v_start, top_w, bot_w, length, curve_z, z_off)
			var b := _cape_point(u1, v_start, top_w, bot_w, length, curve_z, z_off)
			var c := _cape_point(u1, 1.0, top_w, bot_w, length, curve_z, z_off)
			var d := _cape_point(u0, 1.0, top_w, bot_w, length, curve_z, z_off)
			if face > 0.0:
				st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
				st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)
			else:
				st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
				st.add_vertex(a); st.add_vertex(d); st.add_vertex(c)
	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


static func _cape_point(u: float, v: float, top_w: float, bot_w: float, length: float, curve_z: float, z_off: float) -> Vector3:
	var w := lerpf(top_w, bot_w, v)
	var x := u * w
	var scallop := sin(absf(u) * PI * 4.0) * 0.025 * v
	var y := -v * length - scallop
	var z := curve_z * (v * v) + (1.0 - 4.0 * u * u) * 0.055 + z_off
	return Vector3(x, y, z)


# Chunky beveled broadsword blade mesh extending upward along +Y.
static func _sword_blade_mesh(key: String, width: float, body_len: float, tip_len: float, thickness: float) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var hw := width * 0.5
	var htw := width * 0.58
	var ht := thickness * 0.5
	var tip_y := body_len + tip_len
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Front (+Z) and back (-Z) beveled diamond cross-section blade faces
	for sz: float in [1.0, -1.0]:
		var center_z: float = sz * ht
		var bl := Vector3(-hw, 0.0, 0.0)
		var br := Vector3(hw, 0.0, 0.0)
		var ml := Vector3(-htw, body_len, 0.0)
		var mr := Vector3(htw, body_len, 0.0)
		var bc := Vector3(0.0, 0.0, center_z)
		var mc := Vector3(0.0, body_len, center_z * 0.85)
		var tip := Vector3(0.0, tip_y, 0.0)

		if sz > 0.0:
			st.add_vertex(bl); st.add_vertex(bc); st.add_vertex(mc)
			st.add_vertex(bl); st.add_vertex(mc); st.add_vertex(ml)
			st.add_vertex(bc); st.add_vertex(br); st.add_vertex(mr)
			st.add_vertex(bc); st.add_vertex(mr); st.add_vertex(mc)
			st.add_vertex(ml); st.add_vertex(mc); st.add_vertex(tip)
			st.add_vertex(mc); st.add_vertex(mr); st.add_vertex(tip)
		else:
			st.add_vertex(bl); st.add_vertex(mc); st.add_vertex(bc)
			st.add_vertex(bl); st.add_vertex(ml); st.add_vertex(mc)
			st.add_vertex(bc); st.add_vertex(mr); st.add_vertex(br)
			st.add_vertex(bc); st.add_vertex(mc); st.add_vertex(mr)
			st.add_vertex(ml); st.add_vertex(tip); st.add_vertex(mc)
			st.add_vertex(mc); st.add_vertex(tip); st.add_vertex(mr)

	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


# Flat curved swoosh ribbon mesh in XZ plane centered around forward (-Z) for attack clarity.
static func _slash_arc_mesh(key: String, inner_r: float, outer_r: float, start_ang: float, end_ang: float, segs: int) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segs):
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var a0 := lerpf(start_ang, end_ang, t0)
		var a1 := lerpf(start_ang, end_ang, t1)
		var w0 := sin(t0 * PI)
		var w1 := sin(t1 * PI)
		var ro0 := lerpf(inner_r, outer_r, w0)
		var ro1 := lerpf(inner_r, outer_r, w1)
		var p0 := Vector3(sin(a0) * inner_r, 0.0, -cos(a0) * inner_r)
		var p1 := Vector3(sin(a0) * ro0, 0.0, -cos(a0) * ro0)
		var p2 := Vector3(sin(a1) * ro1, 0.0, -cos(a1) * ro1)
		var p3 := Vector3(sin(a1) * inner_r, 0.0, -cos(a1) * inner_r)
		st.add_vertex(p0); st.add_vertex(p1); st.add_vertex(p2)
		st.add_vertex(p0); st.add_vertex(p2); st.add_vertex(p3)
	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


static func _ease_out_cubic(t: float) -> float:
	var c := 1.0 - clampf(t, 0.0, 1.0)
	return 1.0 - c * c * c


static func _ease_in_out_quad(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return 2.0 * x * x if x < 0.5 else 1.0 - pow(-2.0 * x + 2.0, 2.0) / 2.0
