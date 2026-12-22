extends Node3D

# Procedural pooled VFX (cube shrapnel, magic rings, floating damage numbers)
# and cached CC0 recorded SFX with round-robin variants for Stronghold Europa.
# Usage: attach to a Node3D in the scene tree (ideally at world origin) and call:
#   fx.burst(pos, color, count, force)
#   fx.ring(pos, color, radius)
#   fx.number(pos, value, color)
#   fx.sound(key)  # siege + Earthshatter keys in SFX_KEYS

const MAX_CUBES := 384
const MAX_RINGS := 24
const MAX_NUMBERS := 48
const MAX_AUDIO_PLAYERS := 14
const SFX_BUS := "SFX"

const GRAVITY := 24.0
const AIR_DRAG := 1.6
const GROUND_FRICTION := 0.72
const SPIN_DAMPING := 0.70

const RING_DURATION := 0.34
const NUMBER_DURATION := 0.78

const SFX_KEYS: Array[String] = [
	"hit", "smash", "dash", "loot", "wave", "fall", "build", "click",
	"cleave", "sweep", "overhead", "sunder", "roar", "vault", "quake", "brace", "lock", "ready"
]

const SFX_FILES := {
	"hit": ["hit_0.ogg", "hit_1.ogg", "hit_2.ogg", "hit_3.ogg"],
	"smash": ["smash_0.ogg", "smash_1.ogg", "smash_2.ogg"],
	"cleave": ["cleave_0.wav", "cleave_1.wav", "cleave_2.wav"],
	"sweep": ["sweep_0.wav", "sweep_1.wav"],
	"overhead": ["overhead_0.ogg", "overhead_1.ogg"],
	"sunder": ["sunder_0.mp3", "sunder_1.ogg"],
	"quake": ["quake_0.ogg", "quake_1.ogg"],
	"roar": ["roar_0.ogg", "roar_1.ogg", "roar_2.ogg"],
	"vault": ["vault_0.wav", "vault_1.wav"],
	"dash": ["dash_0.wav", "dash_1.wav"],
	"brace": ["brace_0.ogg", "brace_1.ogg", "brace_2.wav"],
	"lock": ["lock_0.ogg", "lock_1.ogg"],
	"ready": ["ready_0.ogg"],
	"fall": ["fall_0.ogg", "fall_1.ogg", "fall_2.ogg"],
	"build": ["build_0.ogg", "build_1.ogg", "build_2.ogg"],
	"click": ["click_0.ogg", "click_1.ogg"],
	"loot": ["loot_0.ogg", "loot_1.ogg"],
	"wave": ["wave_0.ogg"],
}

@export var ground_y: float = 0.0
@export var sfx_volume_db: float = -3.0

var _initialized := false
var _rng := RandomNumberGenerator.new()

# Pooled cube shrapnel (single MultiMesh draw call)
var _cube_mmi: MultiMeshInstance3D
var _cube_mm: MultiMesh
var _cube_pos := PackedVector3Array()
var _cube_vel := PackedVector3Array()
var _cube_rot := PackedVector3Array()
var _cube_ang := PackedVector3Array()
var _cube_age := PackedFloat32Array()
var _cube_life := PackedFloat32Array()
var _cube_size := PackedFloat32Array()
var _cube_restitution := PackedFloat32Array()
var _cube_floor := PackedFloat32Array()
var _cube_color := PackedColorArray()
var _cube_active := PackedByteArray()
var _cube_cursor := 0
var _active_cubes := 0

# Pooled expanding shockwave rings
var _ring_root: Node3D
var _ring_mesh: TorusMesh
var _ring_nodes: Array[MeshInstance3D] = []
var _ring_mats: Array[StandardMaterial3D] = []
var _ring_age := PackedFloat32Array()
var _ring_life := PackedFloat32Array()
var _ring_radius := PackedFloat32Array()
var _ring_color := PackedColorArray()
var _ring_active := PackedByteArray()
var _ring_cursor := 0
var _active_rings := 0

# Pooled floating damage numbers
var _num_root: Node3D
var _num_nodes: Array[Label3D] = []
var _num_pos := PackedVector3Array()
var _num_vel := PackedVector3Array()
var _num_age := PackedFloat32Array()
var _num_life := PackedFloat32Array()
var _num_scale := PackedFloat32Array()
var _num_color := PackedColorArray()
var _num_active := PackedByteArray()
var _num_cursor := 0
var _active_numbers := 0

# Cached multi-variant SFX + round-robin player pool
var _sfx_cache: Dictionary = {}
var _sfx_last_ms: Dictionary = {}
var _sfx_last_idx: Dictionary = {}
var _audio_players: Array[AudioStreamPlayer] = []
var _player_keys: Array[String] = []
var _audio_cursor := 0
var _sfx_warmed := false


func _ready() -> void:
	_ensure_initialized()
	_warm_sfx_cache()
	set_process(_has_active_fx())


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	_rng.randomize()
	_init_cube_pool()
	_init_ring_pool()
	_init_number_pool()
	_init_audio_pool()


func _init_cube_pool() -> void:
	_cube_mm = MultiMesh.new()
	_cube_mm.transform_format = MultiMesh.TRANSFORM_3D
	_cube_mm.use_colors = true
	_cube_mm.instance_count = MAX_CUBES

	var box := BoxMesh.new()
	box.size = Vector3.ONE
	_cube_mm.mesh = box

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.42
	mat.metallic = 0.05

	_cube_mmi = MultiMeshInstance3D.new()
	_cube_mmi.name = "CubeShrapnelPool"
	_cube_mmi.multimesh = _cube_mm
	_cube_mmi.material_override = mat
	_cube_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cube_mmi.extra_cull_margin = 100.0
	_cube_mmi.custom_aabb = AABB(Vector3(-256.0, -64.0, -256.0), Vector3(512.0, 160.0, 512.0))
	add_child(_cube_mmi)

	_cube_pos.resize(MAX_CUBES)
	_cube_vel.resize(MAX_CUBES)
	_cube_rot.resize(MAX_CUBES)
	_cube_ang.resize(MAX_CUBES)
	_cube_age.resize(MAX_CUBES)
	_cube_life.resize(MAX_CUBES)
	_cube_size.resize(MAX_CUBES)
	_cube_restitution.resize(MAX_CUBES)
	_cube_floor.resize(MAX_CUBES)
	_cube_color.resize(MAX_CUBES)
	_cube_active.resize(MAX_CUBES)

	var hidden_xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -999.0, 0.0))
	var hidden_col := Color(0.0, 0.0, 0.0, 0.0)
	for i in MAX_CUBES:
		_cube_active[i] = 0
		_cube_mm.set_instance_transform(i, hidden_xf)
		_cube_mm.set_instance_color(i, hidden_col)


func _init_ring_pool() -> void:
	_ring_root = Node3D.new()
	_ring_root.name = "ShockwaveRingPool"
	add_child(_ring_root)

	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 0.78
	_ring_mesh.outer_radius = 1.0
	_ring_mesh.rings = 32
	_ring_mesh.ring_segments = 8

	_ring_age.resize(MAX_RINGS)
	_ring_life.resize(MAX_RINGS)
	_ring_radius.resize(MAX_RINGS)
	_ring_color.resize(MAX_RINGS)
	_ring_active.resize(MAX_RINGS)

	for i in MAX_RINGS:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)

		var mi := MeshInstance3D.new()
		mi.mesh = _ring_mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		_ring_root.add_child(mi)

		_ring_nodes.append(mi)
		_ring_mats.append(mat)
		_ring_active[i] = 0


func _init_number_pool() -> void:
	_num_root = Node3D.new()
	_num_root.name = "FloatingNumberPool"
	add_child(_num_root)

	_num_pos.resize(MAX_NUMBERS)
	_num_vel.resize(MAX_NUMBERS)
	_num_age.resize(MAX_NUMBERS)
	_num_life.resize(MAX_NUMBERS)
	_num_scale.resize(MAX_NUMBERS)
	_num_color.resize(MAX_NUMBERS)
	_num_active.resize(MAX_NUMBERS)

	for i in MAX_NUMBERS:
		var lbl := Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.alpha_cut = Label3D.ALPHA_CUT_DISABLED
		lbl.font_size = 48
		lbl.pixel_size = 0.0085
		lbl.outline_size = 10
		lbl.outline_modulate = Color(0.08, 0.05, 0.12, 1.0)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.render_priority = 10
		lbl.outline_render_priority = 9
		lbl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lbl.visible = false
		_num_root.add_child(lbl)

		_num_nodes.append(lbl)
		_num_active[i] = 0


func _init_audio_pool() -> void:
	_ensure_sfx_bus()
	for i in MAX_AUDIO_PLAYERS:
		var player := AudioStreamPlayer.new()
		player.bus = SFX_BUS
		player.volume_db = sfx_volume_db
		add_child(player)
		_audio_players.append(player)
		_player_keys.append("")


func _ensure_sfx_bus() -> void:
	if AudioServer.get_bus_index(SFX_BUS) != -1:
		return
	var idx := AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, SFX_BUS)
	AudioServer.set_bus_send(idx, "Master")

	var comp := AudioEffectCompressor.new()
	comp.threshold = -12.0
	comp.ratio = 3.0
	comp.attack_us = 6000.0
	comp.release_ms = 90.0
	AudioServer.add_bus_effect(idx, comp)

	var lim := AudioEffectLimiter.new()
	lim.threshold_db = -1.5
	lim.ceiling_db = -0.8
	AudioServer.add_bus_effect(idx, lim)


func _warm_sfx_cache() -> void:
	if _sfx_warmed:
		return
	_sfx_warmed = true
	for key in SFX_KEYS:
		if not _sfx_cache.has(key):
			_sfx_cache[key] = _load_sfx_variants(key)


func _load_sfx_variants(key: String) -> Array[AudioStream]:
	var streams: Array[AudioStream] = []
	var files: Array = SFX_FILES.get(key, [])
	for fname in files:
		var path := "res://assets/sfx/%s" % str(fname)
		if ResourceLoader.exists(path):
			var res := load(path) as AudioStream
			if res != null:
				if res is AudioStreamOggVorbis:
					(res as AudioStreamOggVorbis).loop = false
				elif res is AudioStreamMP3:
					(res as AudioStreamMP3).loop = false
				streams.append(res)
	return streams


func _has_active_fx() -> bool:
	return _active_cubes > 0 or _active_rings > 0 or _active_numbers > 0


func _world_to_local(pos: Vector3) -> Vector3:
	if is_inside_tree():
		return to_local(pos)
	return pos


# Spawns pooled physics cube shrapnel bursting outward with gravity, bounce, spin, and fade.
func burst(pos: Vector3, color: Color, count: int = 12, force: float = 6.0) -> void:
	if count <= 0:
		return
	_ensure_initialized()

	var spawn_count := mini(count, MAX_CUBES)
	var base_force := maxf(force, 0.5)
	var origin := _world_to_local(pos)
	var local_ground := _world_to_local(Vector3(pos.x, ground_y, pos.z)).y
	var floor_y := local_ground if origin.y >= local_ground - 0.25 else origin.y - 0.05

	for i in spawn_count:
		var idx := _cube_cursor
		_cube_cursor = (_cube_cursor + 1) % MAX_CUBES
		if _cube_active[idx] == 0:
			_cube_active[idx] = 1
			_active_cubes += 1

		var is_spark := spawn_count >= 4 and (i % 5 == 0)
		var size := _rng.randf_range(0.09, 0.17) if is_spark else _rng.randf_range(0.16, 0.34)
		var azimuth := _rng.randf_range(0.0, TAU)
		var speed_mul := _rng.randf_range(0.85, 1.38) if is_spark else _rng.randf_range(0.45, 1.15)
		var horiz := base_force * speed_mul
		var up := base_force * _rng.randf_range(0.65, 1.35 if is_spark else 1.12)

		var p := origin + Vector3(
			_rng.randf_range(-0.18, 0.18),
			_rng.randf_range(0.02, 0.26),
			_rng.randf_range(-0.18, 0.18)
		)
		if p.y < floor_y + size * 0.5:
			p.y = floor_y + size * 0.5

		var tint := color
		if is_spark:
			tint = color.lerp(Color(1.0, 0.96, 0.82, 1.0), 0.65)
		else:
			var shade := _rng.randf_range(0.82, 1.18)
			tint = Color(
				clampf(color.r * shade, 0.0, 1.2),
				clampf(color.g * shade, 0.0, 1.2),
				clampf(color.b * shade, 0.0, 1.2),
				1.0
			)
		tint.a = 1.0

		_cube_pos[idx] = p
		_cube_vel[idx] = Vector3(cos(azimuth) * horiz, up, sin(azimuth) * horiz)
		_cube_rot[idx] = Vector3(
			_rng.randf_range(0.0, TAU),
			_rng.randf_range(0.0, TAU),
			_rng.randf_range(0.0, TAU)
		)
		_cube_ang[idx] = Vector3(
			_rng.randf_range(-11.0, 11.0),
			_rng.randf_range(-11.0, 11.0),
			_rng.randf_range(-11.0, 11.0)
		)
		_cube_age[idx] = 0.0
		_cube_life[idx] = _rng.randf_range(0.32, 0.58) if is_spark else _rng.randf_range(0.62, 1.18)
		_cube_size[idx] = size
		_cube_restitution[idx] = _rng.randf_range(0.42, 0.58)
		_cube_floor[idx] = floor_y
		_cube_color[idx] = tint

		var xf := Transform3D(Basis.from_euler(_cube_rot[idx]).scaled(Vector3.ONE * size), p)
		_cube_mm.set_instance_transform(idx, xf)
		_cube_mm.set_instance_color(idx, tint.lerp(Color.WHITE, 0.35))

	set_process(true)


# Spawns a short expanding magic shockwave ring lying flat on the XZ plane.
func ring(pos: Vector3, color: Color, radius: float = 2.0) -> void:
	_ensure_initialized()

	var idx := _ring_cursor
	_ring_cursor = (_ring_cursor + 1) % MAX_RINGS
	if _ring_active[idx] == 0:
		_ring_active[idx] = 1
		_active_rings += 1

	var target_radius := maxf(radius, 0.1)
	var origin := _world_to_local(pos)
	var mi := _ring_nodes[idx]
	var mat := _ring_mats[idx]

	_ring_age[idx] = 0.0
	_ring_life[idx] = RING_DURATION
	_ring_radius[idx] = target_radius
	_ring_color[idx] = Color(color.r, color.g, color.b, 1.0)

	var start_r := target_radius * 0.18
	mi.position = origin + Vector3(0.0, 0.08, 0.0)
	mi.scale = Vector3(start_r, 0.42, start_r)
	mat.albedo_color = _ring_color[idx].lerp(Color.WHITE, 0.55)
	mi.visible = true

	set_process(true)


# Spawns floating billboard damage/status text with pop-in scale, arc motion, and fade.
func number(pos: Vector3, value: String, color: Color = Color.WHITE) -> void:
	_ensure_initialized()

	var idx := _num_cursor
	_num_cursor = (_num_cursor + 1) % MAX_NUMBERS
	if _num_active[idx] == 0:
		_num_active[idx] = 1
		_active_numbers += 1

	var is_crit := value.ends_with("!")
	var base_scale := 1.18 if is_crit else 1.0
	var origin := _world_to_local(pos) + Vector3(
		_rng.randf_range(-0.24, 0.24),
		_rng.randf_range(0.15, 0.35),
		_rng.randf_range(-0.24, 0.24)
	)
	var vel := Vector3(
		_rng.randf_range(-0.65, 0.65),
		_rng.randf_range(3.3, 4.1) if not is_crit else _rng.randf_range(3.9, 4.7),
		_rng.randf_range(-0.65, 0.65)
	)

	var lbl := _num_nodes[idx]
	lbl.text = value
	lbl.position = origin
	lbl.scale = Vector3.ONE * (base_scale * 0.55)
	var clean_col := Color(color.r, color.g, color.b, 1.0)
	lbl.modulate = clean_col
	lbl.outline_modulate = Color(0.08, 0.05, 0.12, 1.0)
	lbl.visible = true

	_num_pos[idx] = origin
	_num_vel[idx] = vel
	_num_age[idx] = 0.0
	_num_life[idx] = NUMBER_DURATION + (0.14 if is_crit else 0.0)
	_num_scale[idx] = base_scale
	_num_color[idx] = clean_col

	set_process(true)


# Plays a cached stereo SFX variant for any key in SFX_KEYS, with cooldown, round-robin, and voice caps.
func sound(key: String) -> void:
	if DisplayServer.get_name() == "headless": return
	_ensure_initialized()

	var variants: Array = _sfx_cache.get(key, [])
	if variants.is_empty():
		if not SFX_KEYS.has(key):
			return
		variants = _load_sfx_variants(key)
		_sfx_cache[key] = variants
	if variants.is_empty():
		return

	var now_ms := Time.get_ticks_msec()
	var cooldown_ms := _key_cooldown_ms(key)
	if _sfx_last_ms.has(key) and now_ms - int(_sfx_last_ms[key]) < cooldown_ms:
		return

	var same_playing := 0
	var total_playing := 0
	for i in _audio_players.size():
		var p := _audio_players[i]
		if p.playing:
			total_playing += 1
			if _player_keys[i] == key:
				same_playing += 1
	if same_playing >= _key_voice_cap(key):
		return

	var stream := _pick_variant(key, variants)
	var player_idx := _pick_audio_player_idx()
	var player := _audio_players[player_idx]
	if not player.is_inside_tree():
		return
	var crowd_duck_db := maxf(-4.5, -0.65 * float(maxi(total_playing - 2, 0)))
	player.stream = stream
	player.volume_db = sfx_volume_db + _key_volume_offset(key) + crowd_duck_db
	player.pitch_scale = _key_pitch(key)
	player.play()
	_player_keys[player_idx] = key
	_sfx_last_ms[key] = now_ms


func _pick_variant(key: String, variants: Array) -> AudioStream:
	var n := variants.size()
	if n == 1:
		return variants[0] as AudioStream
	var last := int(_sfx_last_idx.get(key, -1))
	var idx := _rng.randi_range(0, n - 1)
	if idx == last:
		idx = (idx + 1) % n
	_sfx_last_idx[key] = idx
	return variants[idx] as AudioStream


func _key_cooldown_ms(key: String) -> int:
	match key:
		"hit":
			return 35
		"smash":
			return 55
		"dash":
			return 70
		"loot":
			return 45
		"wave":
			return 250
		"fall":
			return 90
		"build":
			return 60
		"click":
			return 35
		"cleave":
			return 55
		"sweep":
			return 65
		"overhead":
			return 90
		"sunder":
			return 110
		"roar":
			return 220
		"vault":
			return 90
		"quake":
			return 110
		"brace":
			return 90
		"lock":
			return 65
		"ready":
			return 140
		_:
			return 45


func _key_voice_cap(key: String) -> int:
	match key:
		"hit":
			return 3
		"wave", "roar", "brace", "ready":
			return 1
		_:
			return 2


func _pick_audio_player_idx() -> int:
	for i in MAX_AUDIO_PLAYERS:
		var idx := (_audio_cursor + i) % MAX_AUDIO_PLAYERS
		if not _audio_players[idx].playing:
			_audio_cursor = (idx + 1) % MAX_AUDIO_PLAYERS
			return idx
	var fallback := _audio_cursor
	_audio_cursor = (_audio_cursor + 1) % MAX_AUDIO_PLAYERS
	return fallback


func _key_volume_offset(key: String) -> float:
	match key:
		"smash":
			return 1.5
		"wave":
			return -1.5
		"click":
			return -4.5
		"dash":
			return -2.0
		"loot":
			return -1.5
		"build":
			return 0.5
		"fall":
			return 0.5
		"cleave":
			return -0.5
		"sweep":
			return 0.0
		"overhead":
			return 1.5
		"sunder":
			return 1.0
		"roar":
			return 1.5
		"vault":
			return -1.0
		"quake":
			return 1.0
		"brace":
			return 0.0
		"lock":
			return -1.0
		"ready":
			return -1.0
		_:
			return 0.0


func _key_pitch(key: String) -> float:
	match key:
		"hit":
			return _rng.randf_range(0.95, 1.05)
		"smash":
			return _rng.randf_range(0.96, 1.04)
		"dash":
			return _rng.randf_range(0.96, 1.04)
		"loot":
			return _rng.randf_range(0.99, 1.01)
		"build":
			return _rng.randf_range(0.97, 1.03)
		"fall":
			return _rng.randf_range(0.96, 1.03)
		"click":
			return _rng.randf_range(0.98, 1.02)
		"cleave":
			return _rng.randf_range(0.96, 1.04)
		"sweep":
			return _rng.randf_range(0.96, 1.04)
		"overhead":
			return _rng.randf_range(0.97, 1.03)
		"sunder":
			return _rng.randf_range(0.97, 1.02)
		"roar":
			return _rng.randf_range(0.96, 1.03)
		"vault":
			return _rng.randf_range(0.96, 1.04)
		"quake":
			return _rng.randf_range(0.95, 1.03)
		"brace":
			return _rng.randf_range(0.98, 1.02)
		"lock":
			return _rng.randf_range(0.98, 1.02)
		"ready":
			return _rng.randf_range(0.995, 1.01)
		_:
			return 1.0


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	if _active_cubes > 0:
		_update_cubes(dt)
	if _active_rings > 0:
		_update_rings(dt)
	if _active_numbers > 0:
		_update_numbers(dt)
	if not _has_active_fx():
		set_process(false)


func _update_cubes(dt: float) -> void:
	var drag := exp(-AIR_DRAG * dt)
	var hidden_xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -999.0, 0.0))
	var hidden_col := Color(0.0, 0.0, 0.0, 0.0)

	for i in MAX_CUBES:
		if _cube_active[i] == 0:
			continue

		var age := _cube_age[i] + dt
		var life := _cube_life[i]
		if age >= life:
			_cube_active[i] = 0
			_active_cubes -= 1
			_cube_mm.set_instance_transform(i, hidden_xf)
			_cube_mm.set_instance_color(i, hidden_col)
			continue

		var pos := _cube_pos[i]
		var vel := _cube_vel[i]
		var rot := _cube_rot[i]
		var ang := _cube_ang[i]
		var base_size := _cube_size[i]
		var half := base_size * 0.5
		var floor_y := _cube_floor[i]

		vel.y -= GRAVITY * dt
		vel.x *= drag
		vel.z *= drag
		pos += vel * dt
		rot += ang * dt

		if pos.y < floor_y + half:
			pos.y = floor_y + half
			var impact_speed := -vel.y
			if impact_speed > 1.2:
				vel.y = impact_speed * _cube_restitution[i]
				vel.x *= GROUND_FRICTION
				vel.z *= GROUND_FRICTION
				ang *= SPIN_DAMPING
				if impact_speed > 3.2:
					ang.x += (vel.z * 1.4 - ang.x) * 0.25
					ang.z += (-vel.x * 1.4 - ang.z) * 0.25
			else:
				vel.y = 0.0
				vel.x *= 0.84
				vel.z *= 0.84
				ang *= 0.80

		_cube_age[i] = age
		_cube_pos[i] = pos
		_cube_vel[i] = vel
		_cube_rot[i] = rot
		_cube_ang[i] = ang

		var u := age / life
		var size_factor := 1.0
		if u < 0.08:
			size_factor = lerpf(1.18, 1.0, u / 0.08)
		elif u > 0.52:
			var t := (u - 0.52) / 0.48
			size_factor = maxf(0.0, 1.0 - t * t)

		var col := _cube_color[i]
		if u < 0.14:
			col = col.lerp(Color.WHITE, (1.0 - u / 0.14) * 0.42)
		if u > 0.55:
			col.a = clampf(1.0 - (u - 0.55) / 0.45, 0.0, 1.0)
		else:
			col.a = 1.0

		var xf := Transform3D(Basis.from_euler(rot).scaled(Vector3.ONE * (base_size * size_factor)), pos)
		_cube_mm.set_instance_transform(i, xf)
		_cube_mm.set_instance_color(i, col)


func _update_rings(dt: float) -> void:
	for i in MAX_RINGS:
		if _ring_active[i] == 0:
			continue

		var age := _ring_age[i] + dt
		var life := _ring_life[i]
		var mi := _ring_nodes[i]
		if age >= life:
			_ring_active[i] = 0
			_active_rings -= 1
			mi.visible = false
			continue

		_ring_age[i] = age
		var u := age / life
		var eased := 1.0 - pow(1.0 - u, 3.0)
		var radius := _ring_radius[i]
		var r := lerpf(radius * 0.18, radius, eased)
		var thickness_y := lerpf(0.45, 0.06, eased)
		mi.scale = Vector3(r, thickness_y, r)

		var col := _ring_color[i]
		if u < 0.22:
			col = col.lerp(Color.WHITE, (1.0 - u / 0.22) * 0.55)
		col.a = clampf(pow(1.0 - u, 1.65), 0.0, 1.0)
		_ring_mats[i].albedo_color = col


func _update_numbers(dt: float) -> void:
	for i in MAX_NUMBERS:
		if _num_active[i] == 0:
			continue

		var age := _num_age[i] + dt
		var life := _num_life[i]
		var lbl := _num_nodes[i]
		if age >= life:
			_num_active[i] = 0
			_active_numbers -= 1
			lbl.visible = false
			continue

		var pos := _num_pos[i]
		var vel := _num_vel[i]
		vel.y -= 6.2 * dt
		vel.x *= exp(-3.5 * dt)
		vel.z *= exp(-3.5 * dt)
		pos += vel * dt

		_num_age[i] = age
		_num_pos[i] = pos
		_num_vel[i] = vel
		lbl.position = pos

		var u := age / life
		var base_scale := _num_scale[i]
		var s := base_scale
		if u < 0.12:
			s = base_scale * lerpf(0.55, 1.32, u / 0.12)
		elif u < 0.28:
			s = base_scale * lerpf(1.32, 1.0, (u - 0.12) / 0.16)
		elif u > 0.62:
			s = base_scale * lerpf(1.0, 0.84, (u - 0.62) / 0.38)
		lbl.scale = Vector3.ONE * s

		var alpha := 1.0 if u < 0.56 else clampf(1.0 - (u - 0.56) / 0.44, 0.0, 1.0)
		var col := _num_color[i]
		col.a = alpha
		lbl.modulate = col
		lbl.outline_modulate = Color(0.08, 0.05, 0.12, alpha)


