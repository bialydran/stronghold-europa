extends Node3D

# Procedural toy-medieval destructible building visuals (static meshes only).
# Usage:
#   var fort := preload("res://fort.gd").new()
#   add_child(fort)
#   fort.build("keep")  # 'wall' | 'gate' | 'keep' | 'hut' | 'barricade' | 'seal'
# Local origin is center feet (y = 0.0, centered in X and Z); front faces +Z.

var _mats: Dictionary = {}


func build(kind: String) -> void:
	_clear_children()
	_mats.clear()

	match kind.strip_edges().to_lower():
		"wall":
			_build_wall()
		"gate":
			_build_gate()
		"keep":
			_build_keep()
		"hut":
			_build_hut()
		"barricade":
			_build_barricade()
		"seal":
			_build_seal()
		_:
			push_warning("fort.gd: unknown kind '%s'" % kind)


func _clear_children() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()


# ---------------------------------------------------------------------------
# Material Palette (ivory sandstone, blue slate, royal gold, royal blue cloth)
# ---------------------------------------------------------------------------

func _mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]

	var m := StandardMaterial3D.new()
	match key:
		"stone":
			m.albedo_color = Color("d9c7a8")
			m.roughness = 0.88
		"stone_light":
			m.albedo_color = Color("e8d9be")
			m.roughness = 0.84
		"stone_mid":
			m.albedo_color = Color("bfad8c")
			m.roughness = 0.90
		"stone_dark":
			m.albedo_color = Color("877863")
			m.roughness = 0.94
		"slate":
			m.albedo_color = Color("264d75")
			m.roughness = 0.58
			m.metallic = 0.10
		"slate_light":
			m.albedo_color = Color("356594")
			m.roughness = 0.54
			m.metallic = 0.12
		"slate_dark":
			m.albedo_color = Color("1b3754")
			m.roughness = 0.66
			m.metallic = 0.08
		"gold":
			m.albedo_color = Color("d49f35")
			m.roughness = 0.28
			m.metallic = 0.84
		"gold_bright":
			m.albedo_color = Color("edc24e")
			m.roughness = 0.20
			m.metallic = 0.90
		"gold_dark":
			m.albedo_color = Color("8f651d")
			m.roughness = 0.42
			m.metallic = 0.72
		"blue_flag":
			m.albedo_color = Color("1a5aa8")
			m.roughness = 0.78
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"blue_dark":
			m.albedo_color = Color("123c73")
			m.roughness = 0.82
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"wood":
			m.albedo_color = Color("6b4327")
			m.roughness = 0.86
		"wood_light":
			m.albedo_color = Color("8c5f3a")
			m.roughness = 0.84
		"wood_dark":
			m.albedo_color = Color("422816")
			m.roughness = 0.92
		"iron":
			m.albedo_color = Color("313842")
			m.roughness = 0.46
			m.metallic = 0.78
		"rope":
			m.albedo_color = Color("b59767")
			m.roughness = 0.94
		"recess":
			m.albedo_color = Color("1a1f29")
			m.roughness = 0.96
		"window_glow":
			m.albedo_color = Color("ffcf66")
			m.roughness = 0.35
			m.emission_enabled = true
			m.emission = Color("ff9e24")
			m.emission_energy_multiplier = 1.25
		"rune_gold":
			m.albedo_color = Color("f0b82e")
			m.roughness = 0.26
			m.metallic = 0.55
			m.emission_enabled = true
			m.emission = Color("d98f10")
			m.emission_energy_multiplier = 1.45
		"rune_core":
			m.albedo_color = Color("ffe478")
			m.roughness = 0.20
			m.metallic = 0.25
			m.emission_enabled = true
			m.emission = Color("ffbe29")
			m.emission_energy_multiplier = 1.95
		"rune_bronze":
			m.albedo_color = Color("7d5212")
			m.roughness = 0.45
			m.metallic = 0.65
			m.emission_enabled = true
			m.emission = Color("5e3807")
			m.emission_energy_multiplier = 0.28
		"rune_aura":
			m.albedo_color = Color(1.0, 0.74, 0.16, 0.20)
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"rune_pool":
			m.albedo_color = Color(1.0, 0.80, 0.22, 0.30)
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"sapphire":
			m.albedo_color = Color("2478e0")
			m.roughness = 0.20
			m.metallic = 0.35
			m.emission_enabled = true
			m.emission = Color("1960c9")
			m.emission_energy_multiplier = 1.05
		_:
			m.albedo_color = Color("e6dac3")

	_mats[key] = m
	return m


# ---------------------------------------------------------------------------
# 1. WALL — crenellated stone, width 5.0, depth 1.1, height 1.6
# ---------------------------------------------------------------------------

func _build_wall() -> void:
	# Stepped battered foundation plinth
	_box(Vector3(0, 0.12, 0), Vector3(5.0, 0.24, 1.10), _mat("stone_dark"))
	_box(Vector3(0, 0.29, 0), Vector3(4.92, 0.10, 1.02), _mat("stone_mid"))

	# Core masonry wall body
	_box(Vector3(0, 0.77, 0), Vector3(4.82, 0.86, 0.86), _mat("stone"))

	# End pilasters for clean interlocking edges
	for sx in [-1.0, 1.0]:
		_box(Vector3(sx * 2.22, 0.80, 0), Vector3(0.54, 0.92, 1.04), _mat("stone_light"))
		_box(Vector3(sx * 2.22, 0.22, 0), Vector3(0.56, 0.24, 1.10), _mat("stone_mid"))
		_box(Vector3(sx * 2.22, 1.24, 0), Vector3(0.56, 0.10, 1.08), _mat("stone_light"))

	# Chunky stepped buttresses on front & back
	for bx in [-0.92, 0.92]:
		for sz in [-1.0, 1.0]:
			_box(Vector3(bx, 0.44, sz * 0.465), Vector3(0.32, 0.56, 0.11), _mat("stone_mid"))
			_box(Vector3(bx, 0.86, sz * 0.445), Vector3(0.28, 0.36, 0.08), _mat("stone_light"))
			_box(Vector3(bx, 0.73, sz * 0.485), Vector3(0.34, 0.06, 0.11), _mat("stone_light"))

	# Protruding alternating ashlar stone blocks on both faces
	var ashlar := [
		[-1.56, 0.46, 0.42, 0.16, "stone_light"],
		[-0.36, 0.46, 0.38, 0.16, "stone_mid"],
		[0.38, 0.48, 0.40, 0.15, "stone_light"],
		[1.56, 0.46, 0.44, 0.16, "stone_mid"],
		[-1.54, 0.74, 0.34, 0.16, "stone_mid"],
		[-0.42, 0.76, 0.36, 0.15, "stone_light"],
		[1.50, 0.74, 0.36, 0.16, "stone_light"],
		[-1.60, 0.98, 0.40, 0.14, "stone_light"],
		[0.0, 0.98, 0.42, 0.14, "stone_mid"],
		[1.62, 0.98, 0.38, 0.14, "stone_light"],
	]
	for sz in [-1.0, 1.0]:
		for b in ashlar:
			_box(Vector3(b[0], b[1], sz * 0.445), Vector3(b[2], b[3], 0.055), _mat(b[4]))

	# Gold trim band beneath corbel walkway
	_box(Vector3(0, 1.135, 0), Vector3(4.92, 0.05, 0.94), _mat("gold"))

	# Corbelled walkway overhang & dark stone deck
	_box(Vector3(0, 1.23, 0), Vector3(4.98, 0.11, 1.06), _mat("stone_light"))
	_box(Vector3(0, 1.29, 0), Vector3(4.78, 0.03, 0.62), _mat("stone_dark"))

	# Stone corbel brackets supporting the overhang
	for sz in [-1.0, 1.0]:
		for i in range(9):
			var cx := -2.0 + float(i) * 0.5
			_box(Vector3(cx, 1.11, sz * 0.47), Vector3(0.16, 0.13, 0.10), _mat("stone_mid"))

	# Crenellated parapets front and back (total height = 1.60)
	for sz in [-1.0, 1.0]:
		_box(Vector3(0, 1.33, sz * 0.41), Vector3(4.92, 0.10, 0.24), _mat("stone"))
		for mx in [-2.12, -1.06, 0.0, 1.06, 2.12]:
			_box(Vector3(mx, 1.46, sz * 0.41), Vector3(0.62, 0.18, 0.24), _mat("stone"))
			_box(Vector3(mx, 1.575, sz * 0.41), Vector3(0.68, 0.05, 0.28), _mat("stone_light"))
		# Tiny recessed arrow slit on inner wall merlons
		for sx in [-1.06, 1.06]:
			_box(Vector3(sx, 1.46, sz * 0.532), Vector3(0.06, 0.13, 0.02), _mat("recess"))

	# Corner gold finial studs sitting right inside height 1.60
	for sx in [-2.36, 2.36]:
		for sz in [-0.41, 0.41]:
			_cyl(Vector3(sx, 1.585, sz), 0.045, 0.045, 0.03, _mat("gold_bright"), 8)

	# Blue heraldic hanging banners & central gold-rimmed shield on front/back
	for sz in [-1.0, 1.0]:
		_add_shield(Vector3(0, 0.72, sz * 0.46), sz, 0.34)
		for bx in [-1.52, 1.52]:
			_add_hanging_banner(Vector3(bx, 1.08, sz * 0.46), sz, 0.34, 0.54)


# ---------------------------------------------------------------------------
# 2. GATE — wooden gatehouse arch, width 5.0, depth 1.1, height 2.4
# ---------------------------------------------------------------------------

func _build_gate() -> void:
	# Wide ground foundation flanking the central passage
	for sx in [-1.0, 1.0]:
		_box(Vector3(sx * 1.72, 0.14, 0), Vector3(1.56, 0.28, 1.10), _mat("stone_dark"))
		_box(Vector3(sx * 1.72, 0.33, 0), Vector3(1.50, 0.10, 1.04), _mat("stone_mid"))

		# Pier body
		_box(Vector3(sx * 1.72, 1.14, 0), Vector3(1.44, 1.52, 0.90), _mat("stone"))

		# Alternating corner quoins up each pier
		for i in range(5):
			var qy := 0.52 + float(i) * 0.28
			var wide := (i % 2 == 0)
			var qw := 0.34 if wide else 0.24
			for ox in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					_box(Vector3(sx * 1.72 + ox * (0.72 - qw * 0.35), qy, sz * 0.455), Vector3(qw, 0.16, 0.08), _mat("stone_light"))

		# Front/back arrow slits with gold sill accents
		for sz in [-1.0, 1.0]:
			_box(Vector3(sx * 1.72, 1.40, sz * 0.455), Vector3(0.11, 0.38, 0.04), _mat("recess"))
			_box(Vector3(sx * 1.72, 1.18, sz * 0.47), Vector3(0.24, 0.06, 0.07), _mat("stone_light"))
			_add_hanging_banner(Vector3(sx * 1.72, 1.02, sz * 0.46), sz, 0.36, 0.62)

		# Gold band & corbelled pier crown
		_box(Vector3(sx * 1.72, 1.86, 0), Vector3(1.52, 0.06, 0.98), _mat("gold"))
		_box(Vector3(sx * 1.72, 1.96, 0), Vector3(1.54, 0.14, 1.04), _mat("stone_light"))

		# Pier corbel brackets
		for sz in [-1.0, 1.0]:
			for ox in [-0.52, 0.0, 0.52]:
				_box(Vector3(sx * 1.72 + ox, 1.82, sz * 0.465), Vector3(0.14, 0.12, 0.08), _mat("stone_mid"))

		# Blue slate sloped mini-cap roof inside height 2.40
		_add_hip_roof(Vector3(sx * 1.72, 2.02, 0), 1.54, 1.06, 0.72, 0.24, 0.32, _mat("slate"))
		# Lower slate eave trim skirt
		_box(Vector3(sx * 1.72, 2.04, 0), Vector3(1.56, 0.05, 1.08), _mat("slate_dark"))
		# Gold ridge beam & finials right at y = 2.38..2.40
		_box(Vector3(sx * 1.72, 2.35, 0), Vector3(0.76, 0.05, 0.09), _mat("gold_bright"))
		for fx in [-0.36, 0.36]:
			_sphere(Vector3(sx * 1.72 + fx, 2.365, 0), 0.035, _mat("gold_bright"), 8, 6)

	# Threshold stone cobble sill under the gate
	_box(Vector3(0, 0.05, 0), Vector3(2.04, 0.10, 1.06), _mat("stone_dark"))
	_box(Vector3(0, 0.105, 0), Vector3(1.96, 0.03, 0.94), _mat("stone_mid"))

	# Central bridge spandrel wall above the arch
	_box(Vector3(0, 1.78, 0), Vector3(2.02, 0.52, 0.88), _mat("stone"))
	_box(Vector3(0, 1.86, 0), Vector3(2.06, 0.06, 0.94), _mat("gold"))
	_box(Vector3(0, 1.98, 0), Vector3(2.06, 0.12, 0.98), _mat("stone_light"))

	# Central parapet crenellations (reaching y = 2.38)
	for sz in [-1.0, 1.0]:
		_box(Vector3(0, 2.10, sz * 0.37), Vector3(1.96, 0.12, 0.22), _mat("stone"))
		for mx in [-0.56, 0.0, 0.56]:
			_box(Vector3(mx, 2.24, sz * 0.37), Vector3(0.38, 0.18, 0.22), _mat("stone"))
			_box(Vector3(mx, 2.355, sz * 0.37), Vector3(0.44, 0.05, 0.26), _mat("stone_light"))

	# Central arch voussoirs & gold keystone on front and back (tight stone arch ring)
	var arch_r := 0.99
	var arch_cy := 0.68
	for sz in [-1.0, 1.0]:
		# Backing stone spandrel corners so no dark holes show beside the curve
		for ox in [-0.88, 0.88]:
			_box(Vector3(ox, 1.48, sz * 0.30), Vector3(0.30, 0.36, 0.28), _mat("stone"))
		for i in range(9):
			var t := float(i) / 8.0
			var ang := lerpf(-1.02, 1.02, t)
			var vx := sin(ang) * arch_r
			var vy := arch_cy + cos(ang) * arch_r
			var is_key := (i == 4)
			var vw := 0.27 if is_key else 0.25
			var vh := 0.23 if is_key else 0.21
			var vd := 0.16 if is_key else 0.13
			var vmat := _mat("gold_bright") if is_key else (_mat("stone_light") if i % 2 == 0 else _mat("stone_mid"))
			var block := _box(Vector3(vx, vy, sz * 0.43), Vector3(vw, vh, vd), vmat)
			block.rotation.z = -ang
		# Small gold heraldic crest shield centered above the keystone
		_add_shield(Vector3(0, 1.98, sz * 0.49), sz, 0.26)

	# Heavy oak double wooden gate leaves recessed at z = 0
	var door_h := 1.56
	var door_cy := 0.10 + door_h * 0.5
	var plank_w := 0.22
	for i in range(8):
		var px := -0.84 + float(i) * 0.24
		var pmat := _mat("wood") if (i % 2 == 0) else _mat("wood_light")
		# Skip slight seam look by spacing 0.24 with plank width 0.22
		var off_z := 0.008 if (i % 2 == 0) else -0.008
		_box(Vector3(px, door_cy, off_z), Vector3(plank_w, door_h, 0.22), pmat)
	# Dark center door split seam
	_box(Vector3(0, door_cy, 0), Vector3(0.05, door_h, 0.25), _mat("recess"))

	# Horizontal forged-iron strap hinges & rivet studs (both faces)
	for sz in [-1.0, 1.0]:
		for hy in [0.42, 0.88, 1.32]:
			for sx in [-1.0, 1.0]:
				_box(Vector3(sx * 0.52, hy, sz * 0.125), Vector3(0.86, 0.10, 0.04), _mat("iron"))
				for rx in [-0.30, 0.0, 0.30]:
					_box(Vector3(sx * 0.52 + rx, hy, sz * 0.15), Vector3(0.05, 0.05, 0.03), _mat("gold"))
		# Gold ring knockers on iron plates
		for sx in [-1.0, 1.0]:
			_box(Vector3(sx * 0.22, 0.72, sz * 0.13), Vector3(0.14, 0.16, 0.03), _mat("iron"))
			var ring := _torus(Vector3(sx * 0.22, 0.68, sz * 0.165), 0.06, 0.018, _mat("gold_bright"), 12)
			ring.rotation.x = PI * 0.5

	# Rear timber diagonal cross-bracing (-Z interior)
	for sx in [-1.0, 1.0]:
		var brace := _box(Vector3(sx * 0.48, 0.86, -0.145), Vector3(0.13, 1.18, 0.06), _mat("wood_dark"))
		brace.rotation.z = sx * 0.56

	# Raised forged-iron portcullis teeth peeking down in front of doors
	_box(Vector3(0, 1.46, 0.26), Vector3(1.94, 0.07, 0.06), _mat("iron"))
	for i in range(5):
		var tx := -0.68 + float(i) * 0.34
		_cyl(Vector3(tx, 1.39, 0.26), 0.032, 0.032, 0.30, _mat("iron"), 8)
		_cyl(Vector3(tx, 1.18, 0.26), 0.0, 0.038, 0.14, _mat("iron"), 8)


# ---------------------------------------------------------------------------
# 3. KEEP — miniature fantasy castle, width 7.0, depth 5.0, height 6.0
# ---------------------------------------------------------------------------

func _build_keep() -> void:
	# Broad stepped foundation plinth
	_box(Vector3(0, 0.20, 0), Vector3(6.60, 0.40, 4.50), _mat("stone_dark"))
	_box(Vector3(0, 0.48, 0), Vector3(6.24, 0.16, 4.18), _mat("stone_mid"))
	_box(Vector3(0, 0.61, 0), Vector3(6.14, 0.08, 4.08), _mat("gold"))

	# Main lower keep hall
	_box(Vector3(0, 1.72, 0), Vector3(4.90, 2.22, 3.16), _mat("stone"))
	# Corner wall pilasters & decorative ashlar bands
	for sz in [-1.0, 1.0]:
		for bx in [-1.45, 1.45]:
			_box(Vector3(bx, 1.72, sz * 1.62), Vector3(0.32, 2.18, 0.14), _mat("stone_light"))
		# Lower hall ashlar texture blocks
		for b in [
			[-1.9, 1.0, 0.38, 0.18], [-0.95, 1.15, 0.34, 0.18], [0.95, 1.05, 0.36, 0.18],
			[1.9, 1.25, 0.36, 0.18], [-1.95, 2.05, 0.40, 0.18], [1.9, 2.10, 0.38, 0.18],
		]:
			_box(Vector3(b[0], b[1], sz * 1.595), Vector3(b[2], b[3], 0.06), _mat("stone_mid"))

	# Side buttresses on ±X faces
	for sx in [-1.0, 1.0]:
		for bz in [-0.72, 0.72]:
			_box(Vector3(sx * 2.50, 1.40, bz), Vector3(0.22, 1.56, 0.32), _mat("stone_mid"))
			_box(Vector3(sx * 2.48, 2.20, bz), Vector3(0.18, 0.08, 0.36), _mat("stone_light"))

	# Upper hall parapet ledge, gold molding & crenellations
	_box(Vector3(0, 2.86, 0), Vector3(5.06, 0.10, 3.32), _mat("gold"))
	_box(Vector3(0, 2.98, 0), Vector3(5.12, 0.16, 3.38), _mat("stone_light"))
	for sz in [-1.0, 1.0]:
		for mx in [-1.65, -0.82, 0.0, 0.82, 1.65]:
			_box(Vector3(mx, 3.16, sz * 1.58), Vector3(0.46, 0.22, 0.22), _mat("stone"))
			_box(Vector3(mx, 3.29, sz * 1.58), Vector3(0.52, 0.05, 0.26), _mat("stone_light"))
	for sx in [-1.0, 1.0]:
		for mz in [-0.75, 0.0, 0.75]:
			_box(Vector3(sx * 2.45, 3.16, mz), Vector3(0.22, 0.22, 0.44), _mat("stone"))
			_box(Vector3(sx * 2.45, 3.29, mz), Vector3(0.26, 0.05, 0.50), _mat("stone_light"))

	# Lower hall windows (front flanking portal, rear, sides)
	for wx in [-1.45, 1.45]:
		_add_window(Vector3(wx, 1.98, 1.69), 0.0, 0.40, 0.64)
		_add_window(Vector3(wx, 1.98, -1.69), PI, 0.40, 0.64)
	_add_window(Vector3(0, 1.98, -1.59), PI, 0.48, 0.78)
	for sx in [-1.0, 1.0]:
		_add_window(Vector3(sx * 2.46, 1.92, 0.0), sx * PI * 0.5, 0.42, 0.68)

	# Grand front entrance porch & arched oak doors (+Z)
	_box(Vector3(0, 0.14, 2.18), Vector3(1.86, 0.28, 0.52), _mat("stone_dark"))
	_box(Vector3(0, 0.07, 2.38), Vector3(1.56, 0.14, 0.24), _mat("stone_mid"))
	_box(Vector3(0, 1.18, 1.78), Vector3(1.78, 1.88, 0.52), _mat("stone_light"))
	# Porch blue slate gable hood roof
	_add_gable_roof_x(Vector3(0, 2.12, 1.82), 1.98, 0.78, 0.48, _mat("slate"))
	_box(Vector3(0, 2.12, 1.82), Vector3(2.02, 0.06, 0.80), _mat("gold"))
	_box(Vector3(0, 2.61, 1.82), Vector3(0.08, 0.06, 0.82), _mat("gold_bright"))
	_sphere(Vector3(0, 2.63, 2.22), 0.055, _mat("gold_bright"), 8, 6)
	# Recessed arched oak portal doors
	_box(Vector3(0, 0.96, 1.98), Vector3(0.96, 1.32, 0.18), _mat("wood"))
	_cyl(Vector3(0, 1.60, 1.98), 0.48, 0.48, 0.18, _mat("wood"), 12).rotation.x = PI * 0.5
	_box(Vector3(0, 0.96, 2.08), Vector3(0.04, 1.32, 0.04), _mat("recess"))
	for hy in [0.68, 1.18]:
		_box(Vector3(0, hy, 2.08), Vector3(0.92, 0.08, 0.04), _mat("iron"))
	for sx in [-1.0, 1.0]:
		_torus(Vector3(sx * 0.18, 0.92, 2.11), 0.06, 0.018, _mat("gold_bright"), 10).rotation.x = PI * 0.5
	# Arch frame around portal
	for i in range(7):
		var t := float(i) / 6.0
		var ang := lerpf(-1.05, 1.05, t)
		var vmat := _mat("gold_bright") if i == 3 else _mat("stone_mid")
		var v := _box(Vector3(sin(ang) * 0.56, 1.48 + cos(ang) * 0.50, 2.05), Vector3(0.18, 0.22, 0.14), vmat)
		v.rotation.z = -ang
	# Two tiny gold sconces flanking the grand door
	for sx in [-0.72, 0.72]:
		_box(Vector3(sx, 1.24, 2.08), Vector3(0.12, 0.18, 0.10), _mat("gold"))
		_box(Vector3(sx, 1.24, 2.11), Vector3(0.08, 0.12, 0.06), _mat("window_glow"))

	# 4 Corner Bastion Towers (outer footprint X = ±3.46 <= 3.5, Z = ±2.49 <= 2.5)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var tc := Vector3(sx * 2.52, 0.0, sz * 1.55)
			# Flared stone base plinth
			_cyl(tc + Vector3(0, 0.28, 0), 0.78, 0.92, 0.56, _mat("stone_dark"), 12)
			# Tower shaft
			_cyl(tc + Vector3(0, 1.82, 0), 0.72, 0.76, 2.52, _mat("stone"), 12)
			# Gold trim bands
			_cyl(tc + Vector3(0, 1.68, 0), 0.78, 0.78, 0.08, _mat("gold"), 12)
			_cyl(tc + Vector3(0, 2.94, 0), 0.80, 0.80, 0.08, _mat("gold"), 12)
			# Flared machicolation collar & battlements
			_cyl(tc + Vector3(0, 3.12, 0), 0.88, 0.76, 0.28, _mat("stone_light"), 12)
			for k in range(8):
				var ka := float(k) * TAU / 8.0
				var mpos := tc + Vector3(cos(ka) * 0.79, 3.30, sin(ka) * 0.79)
				var merlon := _box(mpos, Vector3(0.28, 0.18, 0.18), _mat("stone_mid"))
				merlon.rotation.y = -ka + PI * 0.5
			# Arrow slits on outer faces of towers
			for sa in [atan2(sz, sx), atan2(sz, sx) + 0.75 * sx * sz]:
				var sl := _box(tc + Vector3(cos(sa) * 0.74, 2.28, sin(sa) * 0.74), Vector3(0.10, 0.36, 0.06), _mat("recess"))
				sl.rotation.y = -sa + PI * 0.5
			# Conical blue slate spire roof with subtle shingle accent bands (max radius 0.94)
			_cyl(tc + Vector3(0, 3.38, 0), 0.90, 0.94, 0.12, _mat("slate_dark"), 12)
			_cyl(tc + Vector3(0, 3.96, 0), 0.0, 0.89, 1.24, _mat("slate"), 12)
			# Subtle tight shingle tier bands
			_cyl(tc + Vector3(0, 3.74, 0), 0.65, 0.70, 0.07, _mat("slate_light"), 12)
			_cyl(tc + Vector3(0, 4.04, 0), 0.44, 0.48, 0.06, _mat("slate_light"), 12)
			_cyl(tc + Vector3(0, 4.30, 0), 0.25, 0.29, 0.06, _mat("slate_dark"), 12)
			# Gold finial cap
			_cyl(tc + Vector3(0, 4.54, 0), 0.05, 0.11, 0.14, _mat("gold"), 10)
			_sphere(tc + Vector3(0, 4.66, 0), 0.075, _mat("gold_bright"), 10, 8)
			# Corner pennants on front towers
			if sz > 0.0:
				_cyl(tc + Vector3(0, 4.86, 0), 0.022, 0.028, 0.42, _mat("gold"), 6)
				_add_flag(tc + Vector3(0.02, 4.92, 0), 0.64, 0.28, 0.14, 0.035)
				_sphere(tc + Vector3(0, 5.08, 0), 0.04, _mat("gold_bright"), 8, 6)

	# Upper Citadel / Donjon Tower
	_box(Vector3(0, 3.74, 0), Vector3(3.16, 1.66, 2.28), _mat("stone_light"))
	# Corner pilasters
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(Vector3(sx * 1.54, 3.74, sz * 1.10), Vector3(0.30, 1.68, 0.30), _mat("stone_mid"))
	# Upper donjon gold molding & corbelled eave
	_box(Vector3(0, 4.46, 0), Vector3(3.32, 0.09, 2.44), _mat("gold"))
	_box(Vector3(0, 4.58, 0), Vector3(3.40, 0.14, 2.52), _mat("stone_light"))

	# Glowing tall upper windows on all 4 sides
	for wx in [-0.78, 0.78]:
		_add_window(Vector3(wx, 3.82, 1.15), 0.0, 0.38, 0.74)
		_add_window(Vector3(wx, 3.82, -1.15), PI, 0.38, 0.74)
	for sx in [-1.0, 1.0]:
		_add_window(Vector3(sx * 1.59, 3.82, 0.0), sx * PI * 0.5, 0.42, 0.76)

	# Large royal blue heraldic banners hanging on front & back of the donjon
	for sz in [-1.0, 1.0]:
		_add_hanging_banner(Vector3(0, 4.30, sz * 1.18), sz, 0.60, 1.04)

	# Grand hipped blue slate central roof (4.62..5.42)
	_box(Vector3(0, 4.65, 0), Vector3(3.56, 0.08, 2.66), _mat("slate_dark"))
	_add_hip_roof(Vector3(0, 4.68, 0), 3.52, 2.62, 1.84, 0.30, 0.74, _mat("slate"))
	# Crisp elevated mid-slope shingle trim ring (no coplanar z-fighting)
	_add_hip_roof(Vector3(0, 4.96, 0), 2.90, 2.02, 2.40, 1.38, 0.20, _mat("slate_light"))
	# Front & rear gold-trimmed roof dormers
	for sz in [-1.0, 1.0]:
		_box(Vector3(0, 4.94, sz * 0.90), Vector3(0.56, 0.40, 0.44), _mat("stone_light"))
		_add_gable_roof_x(Vector3(0, 5.14, sz * 0.90), 0.66, 0.52, 0.24, _mat("slate_dark"))
		_box(Vector3(0, 4.92, sz * 1.125), Vector3(0.24, 0.28, 0.04), _mat("window_glow"))
		_box(Vector3(0, 5.14, sz * 1.13), Vector3(0.66, 0.05, 0.06), _mat("gold"))

	# Gold ridge beam & end finials
	_box(Vector3(0, 5.42, 0), Vector3(1.94, 0.09, 0.16), _mat("gold_bright"))
	for fx in [-0.95, 0.95]:
		_cyl(Vector3(fx, 5.52, 0), 0.04, 0.09, 0.14, _mat("gold"), 8)
		_sphere(Vector3(fx, 5.62, 0), 0.065, _mat("gold_bright"), 8, 6)

	# Hero central royal flagpole & flowing blue flag (apex strictly at y = 6.00)
	_cyl(Vector3(0, 5.48, 0), 0.16, 0.22, 0.16, _mat("gold"), 10)
	_cyl(Vector3(0, 5.72, 0), 0.036, 0.046, 0.46, _mat("gold"), 8)
	_sphere(Vector3(0, 5.955, 0), 0.045, _mat("gold_bright"), 10, 8)
	_add_flag(Vector3(0.03, 5.68, 0), 1.30, 0.48, 0.24, 0.065)


# ---------------------------------------------------------------------------
# 4. HUT — chunky medieval cottage, width 3.0, depth 3.0, height 3.0
# ---------------------------------------------------------------------------

func _build_hut() -> void:
	# Rounded chunky stone plinth foundation
	_box(Vector3(0, 0.16, 0), Vector3(2.42, 0.32, 2.42), _mat("stone_dark"))
	_box(Vector3(0, 0.34, 0), Vector3(2.30, 0.08, 2.30), _mat("stone_mid"))
	# Corner grounding boulders
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(Vector3(sx * 1.18, 0.12, sz * 1.18), Vector3(0.28, 0.24, 0.28), _mat("stone_mid"))

	# Front doorstep
	_box(Vector3(0, 0.10, 1.32), Vector3(0.96, 0.20, 0.32), _mat("stone_mid"))
	_box(Vector3(0, 0.21, 1.24), Vector3(0.84, 0.06, 0.24), _mat("stone_light"))

	# Main ivory sandstone plaster cottage walls
	_box(Vector3(0, 0.94, 0), Vector3(2.18, 1.18, 2.18), _mat("stone"))

	# Half-timber oak corner posts & wall plates
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(Vector3(sx * 1.07, 0.95, sz * 1.07), Vector3(0.18, 1.22, 0.18), _mat("wood_dark"))
	_box(Vector3(0, 0.92, 0), Vector3(2.24, 0.10, 2.24), _mat("wood"))
	_box(Vector3(0, 1.50, 0), Vector3(2.28, 0.12, 2.28), _mat("wood_dark"))
	# Diagonal timber braces on side walls
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var brace := _box(Vector3(sx * 1.10, 0.64, sz * 0.68), Vector3(0.06, 0.62, 0.09), _mat("wood"))
			brace.rotation.x = sz * 0.62

	# Arched front oak door (+Z) with sandstone surround & tiny blue awning
	_box(Vector3(0, 0.86, 1.10), Vector3(0.76, 1.02, 0.12), _mat("stone_light"))
	_box(Vector3(0, 0.80, 1.13), Vector3(0.56, 0.88, 0.10), _mat("wood_light"))
	_cyl(Vector3(0, 1.22, 1.13), 0.28, 0.28, 0.10, _mat("wood_light"), 10).rotation.x = PI * 0.5
	_box(Vector3(0, 0.72, 1.185), Vector3(0.50, 0.07, 0.03), _mat("iron"))
	_box(Vector3(0, 1.04, 1.185), Vector3(0.50, 0.07, 0.03), _mat("iron"))
	_sphere(Vector3(0.18, 0.84, 1.20), 0.045, _mat("gold_bright"), 8, 6)
	# Awning over door
	var awning := _box(Vector3(0, 1.44, 1.28), Vector3(0.96, 0.07, 0.38), _mat("slate"))
	awning.rotation.x = 0.42
	_box(Vector3(0, 1.51, 1.16), Vector3(0.98, 0.04, 0.06), _mat("gold"))
	# Warm glowing hanging lantern beside door
	_box(Vector3(-0.56, 1.20, 1.20), Vector3(0.05, 0.05, 0.18), _mat("iron"))
	_box(Vector3(-0.56, 1.04, 1.26), Vector3(0.13, 0.17, 0.13), _mat("window_glow"))
	_box(Vector3(-0.56, 1.14, 1.26), Vector3(0.17, 0.05, 0.17), _mat("gold"))
	_box(Vector3(-0.56, 0.94, 1.26), Vector3(0.16, 0.04, 0.16), _mat("iron"))

	# Warm glowing windows with blue wooden shutters on left, right, back
	for side_angle in [PI * 0.5, -PI * 0.5, PI]:
		var dir := Vector3(sin(side_angle), 0, cos(side_angle))
		_add_window(dir * 1.10 + Vector3(0, 0.96, 0), side_angle, 0.46, 0.46, true)

	# Ivory sandstone gable triangles tucked inside front & rear eaves
	_add_gable_wall_z(Vector3(0, 1.54, 1.06), 2.16, 1.14, 0.16, _mat("stone_light"))
	_add_gable_wall_z(Vector3(0, 1.54, -1.06), 2.16, 1.14, 0.16, _mat("stone_light"))
	# Small blue shield crest on front gable
	_add_shield(Vector3(0, 1.98, 1.18), 1.0, 0.34)

	# Steep chunky stepped blue slate roof (footprint X ∈ [-1.48, 1.48], Z ∈ [-1.46, 1.46])
	# Built from two angled shingle-layered roof planes per side for unmistakable tactile chunkiness
	var slope_angle := 0.72
	for sx in [-1.0, 1.0]:
		var base_plane := _box(Vector3(sx * 0.72, 2.04, 0), Vector3(1.88, 0.14, 2.74), _mat("slate_dark"))
		base_plane.rotation.z = -sx * slope_angle
		# Three stepped overlapping shingle tiers (kept inside Z = ±1.39 so bargeboards sit cleanly outside)
		var tiers := [
			[1.20, 1.62, 0.58, 2.76, "slate"],
			[0.74, 2.04, 0.58, 2.74, "slate_light"],
			[0.29, 2.45, 0.56, 2.72, "slate"],
		]
		for t in tiers:
			var slab := _box(Vector3(sx * t[0], t[1], 0), Vector3(t[2], 0.11, t[3]), _mat(t[4]))
			slab.rotation.z = -sx * (slope_angle + 0.05)

		# Gold eave fascia bars along outer lower roof edges
		_box(Vector3(sx * 1.44, 1.44, 0), Vector3(0.08, 0.09, 2.94), _mat("gold"))

	# Oak bargeboards framing front & rear gable edges cleanly outside shingle ends
	for sz in [-1.0, 1.0]:
		for sx in [-1.0, 1.0]:
			var barge := _box(Vector3(sx * 0.72, 2.07, sz * 1.425), Vector3(1.94, 0.13, 0.11), _mat("wood_dark"))
			barge.rotation.z = -sx * slope_angle

	# Gold ridge beam & end finials
	_box(Vector3(0, 2.71, 0), Vector3(0.18, 0.11, 2.92), _mat("gold_bright"))
	for sz in [-1.0, 1.0]:
		_sphere(Vector3(0, 2.79, sz * 1.42), 0.075, _mat("gold_bright"), 8, 6)

	# Chunky stone chimney on rear right roof slope (reaches y = 2.96)
	_box(Vector3(0.66, 2.38, -0.58), Vector3(0.46, 0.96, 0.46), _mat("stone_mid"))
	_box(Vector3(0.66, 2.82, -0.58), Vector3(0.54, 0.08, 0.54), _mat("gold"))
	_box(Vector3(0.66, 2.91, -0.58), Vector3(0.56, 0.10, 0.56), _mat("stone_light"))
	_box(Vector3(0.66, 2.965, -0.58), Vector3(0.30, 0.02, 0.30), _mat("recess"))

	# Cute blue pennant flag on short front gable mast (exact peak y = 3.00)
	_cyl(Vector3(0, 2.82, 1.24), 0.024, 0.030, 0.30, _mat("gold"), 6)
	_sphere(Vector3(0, 2.97, 1.24), 0.03, _mat("gold_bright"), 8, 6)
	_add_flag(Vector3(0.02, 2.84, 1.24), 0.54, 0.22, 0.12, 0.03)


# ---------------------------------------------------------------------------
# 5. BARRICADE — angled wooden stakes, width 4.0, depth 0.7, height 1.2
# ---------------------------------------------------------------------------

func _build_barricade() -> void:
	# Three chunky ivory sandstone anchor blocks grounding the barricade
	for bx in [-1.42, 0.0, 1.42]:
		_box(Vector3(bx, 0.11, 0), Vector3(0.56, 0.22, 0.64), _mat("stone_dark"))
		_box(Vector3(bx, 0.24, 0), Vector3(0.50, 0.06, 0.58), _mat("stone_light"))

	# Horizontal heavy oak runner beams across the width (3.86 <= 4.0)
	_box(Vector3(0, 0.32, 0.01), Vector3(3.86, 0.13, 0.15), _mat("wood_dark"))
	_box(Vector3(0, 0.56, 0.03), Vector3(3.80, 0.13, 0.14), _mat("wood"))

	# Forged iron straps & gold rivets clamping the rail ends & center
	for ix in [-1.84, -0.72, 0.72, 1.84]:
		_box(Vector3(ix, 0.32, 0.01), Vector3(0.09, 0.16, 0.18), _mat("iron"))
		_box(Vector3(ix, 0.56, 0.03), Vector3(0.09, 0.16, 0.17), _mat("iron"))
		_box(Vector3(ix, 0.56, 0.12), Vector3(0.04, 0.05, 0.02), _mat("gold"))

	# Front row: 7 forward-angled sharpened stakes (tip Z <= 0.35, tip Y <= 1.20)
	var front_stakes := [
		[-1.68, 0.095, 1.04, 0.34, 0.04, false],
		[-1.12, 0.105, 1.12, 0.36, -0.05, true],
		[-0.56, 0.095, 1.02, 0.32, 0.03, false],
		[0.0,   0.106, 1.15, 0.35, 0.00, true],
		[0.56,  0.098, 1.06, 0.34, -0.04, false],
		[1.12,  0.105, 1.10, 0.35, 0.05, true],
		[1.68,  0.095, 1.04, 0.33, -0.03, false],
	]
	for s in front_stakes:
		var x: float = s[0]
		var r: float = s[1]
		var body_h: float = s[2] * 0.72
		var tip_h: float = s[2] * 0.28
		var tilt_x: float = s[3]
		var roll_z: float = s[4]
		var iron_tip: bool = s[5]
		_add_stake(Vector3(x, 0.08, -0.15), r, body_h, tip_h, tilt_x, roll_z, iron_tip, true)

	# Rear row: 4 counter-angled brace stakes for dense silhouette from every side
	var rear_stakes := [
		[-1.40, 0.085, 0.88, -0.32, 0.04],
		[-0.30, 0.088, 0.94, -0.28, -0.03],
		[0.32,  0.088, 0.92, -0.30, 0.03],
		[1.40,  0.085, 0.90, -0.33, -0.04],
	]
	for rs in rear_stakes:
		_add_stake(Vector3(rs[0], 0.08, 0.07), rs[1], rs[2] * 0.72, rs[2] * 0.28, rs[3], rs[4], false, false)

	# Faction accents: central royal blue shield on front beam & flanking gold-trimmed tabs
	_add_shield(Vector3(0, 0.56, 0.16), 1.0, 0.34)
	for px in [-1.12, 1.12]:
		_box(Vector3(px, 0.43, 0.145), Vector3(0.24, 0.30, 0.035), _mat("blue_flag"))
		_box(Vector3(px, 0.55, 0.155), Vector3(0.26, 0.04, 0.04), _mat("gold"))
		_box(Vector3(px, 0.30, 0.155), Vector3(0.26, 0.04, 0.04), _mat("gold"))


func _add_stake(base_pos: Vector3, radius: float, body_h: float, tip_h: float, tilt_x: float, roll_z: float, iron_tip: bool, with_rope: bool) -> void:
	var pivot := Node3D.new()
	pivot.position = base_pos
	pivot.rotation = Vector3(tilt_x, 0.0, roll_z)
	add_child(pivot)

	var body := _cyl(Vector3(0, body_h * 0.5, 0), radius * 0.90, radius, body_h, _mat("wood"), 8)
	body.reparent(pivot, false)

	var tip_mat := _mat("iron") if iron_tip else _mat("wood_light")
	var tip := _cyl(Vector3(0, body_h + tip_h * 0.5, 0), 0.0, radius * 0.90, tip_h, tip_mat, 8)
	tip.reparent(pivot, false)

	if iron_tip:
		var collar := _cyl(Vector3(0, body_h + 0.02, 0), radius * 0.97, radius * 0.97, 0.055, _mat("gold"), 8)
		collar.reparent(pivot, false)

	if with_rope:
		var lashing := _torus(Vector3(0, 0.52, 0), radius * 0.96, 0.028, _mat("rope"), 10)
		lashing.reparent(pivot, false)


# ---------------------------------------------------------------------------
# 6. SEAL — glowing gold sacred rune, radius 2.8 at y = 0.12
# ---------------------------------------------------------------------------

func _build_seal() -> void:
	var y := 0.12

	# Soft translucent golden ground aura marking the full radius 2.8 zone
	_cyl_ns(Vector3(0, y - 0.004, 0), 2.80, 2.80, 0.006, _mat("rune_aura"), 48)

	# Outer bronze backing rim for crisp silhouette contrast on light stone
	_flat_ring(Vector3(0, y - 0.002, 0), 2.80, 2.60, 0.008, _mat("rune_bronze"), 48)
	_flat_ring(Vector3(0, y + 0.004, 0), 2.77, 2.65, 0.010, _mat("rune_gold"), 48)

	# Inner concentric ring framing the glyph track
	_flat_ring(Vector3(0, y - 0.001, 0), 2.34, 2.21, 0.008, _mat("rune_bronze"), 48)
	_flat_ring(Vector3(0, y + 0.005, 0), 2.31, 2.24, 0.010, _mat("rune_gold"), 48)

	# Runic glyphs distributed around the circular rune band (16 glyphs)
	for i in range(16):
		var a := float(i) * TAU / 16.0
		var r := 2.48
		var pos := Vector3(cos(a) * r, y + 0.010, sin(a) * r)
		var gnode := Node3D.new()
		gnode.position = pos
		gnode.rotation.y = -a + PI * 0.5
		add_child(gnode)
		match i % 4:
			0:
				# Cardinal / anchor ornate diamond medallion with sapphire center inlay
				var outer_d := _box_ns(Vector3.ZERO, Vector3(0.24, 0.014, 0.24), _mat("rune_gold"))
				outer_d.rotation.y = PI * 0.25
				outer_d.reparent(gnode, false)
				var inner_d := _box_ns(Vector3(0, 0.006, 0), Vector3(0.11, 0.014, 0.11), _mat("sapphire"))
				inner_d.rotation.y = PI * 0.25
				inner_d.reparent(gnode, false)
			1:
				# Triple-bar sacred rune
				_box_ns(Vector3(0, 0, 0), Vector3(0.055, 0.012, 0.25), _mat("rune_core")).reparent(gnode, false)
				_box_ns(Vector3(0.085, 0, -0.045), Vector3(0.12, 0.012, 0.05), _mat("rune_core")).reparent(gnode, false)
				_box_ns(Vector3(-0.085, 0, 0.045), Vector3(0.12, 0.012, 0.05), _mat("rune_core")).reparent(gnode, false)
			2:
				# Intercardinal smaller diamond node
				var sd := _box_ns(Vector3.ZERO, Vector3(0.18, 0.013, 0.18), _mat("rune_gold"))
				sd.rotation.y = PI * 0.25
				sd.reparent(gnode, false)
				var sc := _box_ns(Vector3(0, 0.005, 0), Vector3(0.085, 0.013, 0.085), _mat("rune_core"))
				sc.rotation.y = PI * 0.25
				sc.reparent(gnode, false)
			3:
				# Sacred chevron / V rune
				var l := _box_ns(Vector3(-0.06, 0, 0), Vector3(0.05, 0.012, 0.23), _mat("rune_core"))
				l.rotation.y = 0.42
				l.reparent(gnode, false)
				var rr := _box_ns(Vector3(0.06, 0, 0), Vector3(0.05, 0.012, 0.23), _mat("rune_core"))
				rr.rotation.y = -0.42
				rr.reparent(gnode, false)
				_box_ns(Vector3(0, 0, -0.105), Vector3(0.06, 0.012, 0.06), _mat("rune_gold")).reparent(gnode, false)

	# Sacred 8-pointed star (two interlaced squares inscribed inside r = 2.23)
	var sq_r := 2.22
	var side := sq_r * sqrt(2.0)
	var offset := side * 0.5
	for rot in [0.0, PI * 0.25]:
		var sq_node := Node3D.new()
		sq_node.position = Vector3(0, y + 0.008, 0)
		sq_node.rotation.y = rot
		add_child(sq_node)
		for sz in [-1.0, 1.0]:
			_box_ns(Vector3(0, 0, sz * offset), Vector3(side, 0.012, 0.085), _mat("rune_gold")).reparent(sq_node, false)
			_box_ns(Vector3(0, 0.004, sz * offset), Vector3(side - 0.06, 0.010, 0.032), _mat("rune_core")).reparent(sq_node, false)
		for sx in [-1.0, 1.0]:
			_box_ns(Vector3(sx * offset, 0, 0), Vector3(0.085, 0.012, side), _mat("rune_gold")).reparent(sq_node, false)
			_box_ns(Vector3(sx * offset, 0.004, 0), Vector3(0.032, 0.010, side - 0.06), _mat("rune_core")).reparent(sq_node, false)

	# Mid inner ring & sunburst rays
	_flat_ring(Vector3(0, y + 0.002, 0), 1.56, 1.46, 0.008, _mat("rune_bronze"), 40)
	_flat_ring(Vector3(0, y + 0.008, 0), 1.54, 1.48, 0.010, _mat("rune_gold"), 40)

	for i in range(8):
		var a := float(i) * TAU / 8.0
		var is_cardinal := (i % 2 == 0)
		var ray_len := 0.80 if is_cardinal else 0.56
		var base_w := 0.20 if is_cardinal else 0.13
		var tip_w := 0.03
		var rm := _mat("rune_core") if is_cardinal else _mat("rune_gold")
		var ray := _wedge_ns(Vector3(cos(a) * (0.72 + ray_len * 0.5), y + 0.009, sin(a) * (0.72 + ray_len * 0.5)), ray_len, base_w, tip_w, 0.012, rm)
		ray.rotation.y = -a + PI * 0.5

	# Inner glowing sacred pool & ring
	_cyl_ns(Vector3(0, y + 0.001, 0), 0.72, 0.72, 0.006, _mat("rune_pool"), 32)
	_flat_ring(Vector3(0, y + 0.004, 0), 0.78, 0.65, 0.010, _mat("rune_bronze"), 32)
	_flat_ring(Vector3(0, y + 0.010, 0), 0.75, 0.68, 0.012, _mat("rune_core"), 32)

	# Center cross-diamond sigil with small sapphire core
	for rot in [0.0, PI * 0.5]:
		var bar := _box_ns(Vector3(0, y + 0.012, 0), Vector3(1.18, 0.014, 0.085), _mat("rune_gold"))
		bar.rotation.y = rot
	var center_d := _box_ns(Vector3(0, y + 0.014, 0), Vector3(0.46, 0.016, 0.46), _mat("rune_gold"))
	center_d.rotation.y = PI * 0.25
	var center_c := _box_ns(Vector3(0, y + 0.019, 0), Vector3(0.30, 0.016, 0.30), _mat("rune_core"))
	center_c.rotation.y = PI * 0.25
	var jewel := _box_ns(Vector3(0, y + 0.025, 0), Vector3(0.16, 0.018, 0.16), _mat("sapphire"))
	jewel.rotation.y = PI * 0.25


# ---------------------------------------------------------------------------
# Reusable Architectural Props
# ---------------------------------------------------------------------------

func _add_shield(pos: Vector3, face_z: float, size: float) -> void:
	var n := Node3D.new()
	n.position = pos
	if face_z < 0.0:
		n.rotation.y = PI
	add_child(n)
	# Gold outer rim & royal blue kite face
	_box(Vector3(0, 0.04 * size, 0), Vector3(size * 0.86, size * 0.78, 0.055), _mat("gold")).reparent(n, false)
	var tip_g := _box(Vector3(0, -size * 0.30, 0), Vector3(size * 0.61, size * 0.61, 0.055), _mat("gold"))
	tip_g.rotation.z = PI * 0.25
	tip_g.reparent(n, false)

	_box(Vector3(0, 0.04 * size, 0.018), Vector3(size * 0.68, size * 0.62, 0.04), _mat("blue_flag")).reparent(n, false)
	var tip_b := _box(Vector3(0, -size * 0.26, 0.018), Vector3(size * 0.48, size * 0.48, 0.04), _mat("blue_flag"))
	tip_b.rotation.z = PI * 0.25
	tip_b.reparent(n, false)

	# Gold vertical & horizontal heraldic cross boss
	_box(Vector3(0, -0.02 * size, 0.036), Vector3(size * 0.12, size * 0.68, 0.024), _mat("gold_bright")).reparent(n, false)
	_box(Vector3(0, 0.08 * size, 0.036), Vector3(size * 0.50, size * 0.12, 0.024), _mat("gold_bright")).reparent(n, false)


func _add_hanging_banner(top_pos: Vector3, face_z: float, width: float, length: float) -> void:
	var n := Node3D.new()
	n.position = top_pos
	if face_z < 0.0:
		n.rotation.y = PI
	add_child(n)

	# Gold crossbar rod with end knobs
	var rod := _cyl(Vector3(0, 0, 0.02), 0.024, 0.024, width + 0.12, _mat("gold_bright"), 8)
	rod.rotation.z = PI * 0.5
	rod.reparent(n, false)
	for sx in [-1.0, 1.0]:
		_sphere(Vector3(sx * (width * 0.5 + 0.07), 0, 0.02), 0.032, _mat("gold_bright"), 8, 6).reparent(n, false)

	# Royal blue cloth body & pointed swallowtail bottom
	var body_h := length * 0.72
	_box(Vector3(0, -body_h * 0.5, 0.015), Vector3(width, body_h, 0.028), _mat("blue_flag")).reparent(n, false)
	var point_size := width * 0.707
	var point := _box(Vector3(0, -body_h, 0.015), Vector3(point_size, point_size, 0.026), _mat("blue_flag"))
	point.rotation.z = PI * 0.25
	point.reparent(n, false)

	# Gold border stripe & center diamond emblem
	_box(Vector3(0, -body_h * 0.5, 0.024), Vector3(width * 0.18, body_h * 0.88, 0.016), _mat("gold")).reparent(n, false)
	_box(Vector3(0, -0.05, 0.026), Vector3(width + 0.02, 0.045, 0.02), _mat("gold")).reparent(n, false)
	var emb := _box(Vector3(0, -body_h * 0.45, 0.032), Vector3(width * 0.36, width * 0.36, 0.02), _mat("gold_bright"))
	emb.rotation.z = PI * 0.25
	emb.reparent(n, false)


func _add_window(pos: Vector3, yaw: float, w: float, h: float, shutters: bool = false) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	add_child(n)

	# Stone sill & lintel
	_box(Vector3(0, -h * 0.5 - 0.04, 0.04), Vector3(w + 0.18, 0.08, 0.14), _mat("stone_light")).reparent(n, false)
	_box(Vector3(0, h * 0.5 + 0.04, 0.03), Vector3(w + 0.14, 0.08, 0.11), _mat("stone_light")).reparent(n, false)
	# Frame
	_box(Vector3(0, 0, 0.01), Vector3(w + 0.08, h + 0.04, 0.06), _mat("wood_dark")).reparent(n, false)
	# Glowing glass pane
	_box(Vector3(0, 0, 0.028), Vector3(w - 0.02, h - 0.02, 0.03), _mat("window_glow")).reparent(n, false)
	# Gold/dark cross mullion
	_box(Vector3(0, 0, 0.046), Vector3(0.04, h - 0.02, 0.02), _mat("wood_dark")).reparent(n, false)
	_box(Vector3(0, 0, 0.046), Vector3(w - 0.02, 0.04, 0.02), _mat("wood_dark")).reparent(n, false)

	if shutters:
		for sx in [-1.0, 1.0]:
			var sh := _box(Vector3(sx * (w * 0.5 + 0.14), 0, 0.055), Vector3(0.18, h, 0.04), _mat("blue_flag"))
			sh.rotation.y = -sx * 0.25
			sh.reparent(n, false)


func _add_flag(attach_pos: Vector3, length: float, height: float, swallow_depth: float, wave_amp: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 6
	var half_h := height * 0.5
	for i in range(segs):
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var x0 := u0 * length
		var x1 := u1 * length
		var z0 := sin(u0 * TAU * 1.05) * wave_amp * u0
		var z1 := sin(u1 * TAU * 1.05) * wave_amp * u1

		var top0 := Vector3(x0, half_h - u0 * 0.04, z0)
		var top1 := Vector3(x1, half_h - u1 * 0.04, z1)
		var bot0 := Vector3(x0, -half_h - u0 * 0.04, z0)
		var bot1 := Vector3(x1, -half_h - u1 * 0.04, z1)
		if i < segs - 1:
			_quad(st, top0, top1, bot1, bot0)
		else:
			# Swallowtail notch at the trailing tip
			var notch := Vector3(x1 - swallow_depth, -u1 * 0.04, z1 + wave_amp * 0.25)
			_tri(st, top0, top1, notch)
			_tri(st, top0, notch, bot0)
			_tri(st, bot0, notch, bot1)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.position = attach_pos
	mi.material_override = _mat("blue_flag")
	add_child(mi)

	# Gold decorative stripe along mid-flag
	var s_len := maxf(0.12, length - swallow_depth - 0.10)
	_box(attach_pos + Vector3(s_len * 0.5, -0.015, wave_amp * 0.22), Vector3(s_len, height * 0.22, 0.02), _mat("gold_bright"))


# ---------------------------------------------------------------------------
# Custom Geometry Builders (flat-shaded crisp toy facets)
# ---------------------------------------------------------------------------

func _add_hip_roof(base_pos: Vector3, base_w: float, base_d: float, ridge_w: float, ridge_d: float, height: float, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bw := base_w * 0.5
	var bd := base_d * 0.5
	var rw := ridge_w * 0.5
	var rd := ridge_d * 0.5

	var b0 := Vector3(-bw, 0, bd)
	var b1 := Vector3(bw, 0, bd)
	var b2 := Vector3(bw, 0, -bd)
	var b3 := Vector3(-bw, 0, -bd)
	var t0 := Vector3(-rw, height, rd)
	var t1 := Vector3(rw, height, rd)
	var t2 := Vector3(rw, height, -rd)
	var t3 := Vector3(-rw, height, -rd)

	# Sides (CCW/CW outward consistent with Godot CW front-face convention)
	_quad(st, b0, t0, t1, b1) # +Z front slope
	_quad(st, b1, t1, t2, b2) # +X right slope
	_quad(st, b2, t2, t3, b3) # -Z back slope
	_quad(st, b3, t3, t0, b0) # -X left slope
	_quad(st, t0, t3, t2, t1) # top ridge cap
	_quad(st, b0, b1, b2, b3) # bottom cap

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.position = base_pos
	mi.material_override = mat
	add_child(mi)
	return mi


func _add_gable_roof_x(base_pos: Vector3, width: float, depth: float, height: float, mat: Material) -> MeshInstance3D:
	# Ridge runs along Z (front/back gable faces ±Z)
	return _add_hip_roof(base_pos, width, depth, 0.04, depth, height, mat)


func _add_gable_wall_z(base_pos: Vector3, width: float, height: float, thickness: float, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var ht := thickness * 0.5
	var fl := Vector3(-hw, 0, ht)
	var fr := Vector3(hw, 0, ht)
	var ft := Vector3(0, height, ht)
	var bl := Vector3(-hw, 0, -ht)
	var br := Vector3(hw, 0, -ht)
	var bt := Vector3(0, height, -ht)

	_tri(st, fl, ft, fr)   # front +Z
	_tri(st, br, bt, bl)   # back -Z
	_quad(st, fl, bl, bt, ft) # left slope
	_quad(st, fr, ft, bt, br) # right slope
	_quad(st, fl, fr, br, bl) # bottom

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.position = base_pos
	mi.material_override = mat
	add_child(mi)
	return mi


func _flat_ring(pos: Vector3, outer_r: float, inner_r: float, height: float, mat: Material, segments: int = 36) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hh := height * 0.5
	for i in range(segments):
		var a0 := float(i) * TAU / float(segments)
		var a1 := float(i + 1) * TAU / float(segments)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)

		var o0t := Vector3(c0 * outer_r, hh, s0 * outer_r)
		var o1t := Vector3(c1 * outer_r, hh, s1 * outer_r)
		var i0t := Vector3(c0 * inner_r, hh, s0 * inner_r)
		var i1t := Vector3(c1 * inner_r, hh, s1 * inner_r)

		var o0b := Vector3(c0 * outer_r, -hh, s0 * outer_r)
		var o1b := Vector3(c1 * outer_r, -hh, s1 * outer_r)
		var i0b := Vector3(c0 * inner_r, -hh, s0 * inner_r)
		var i1b := Vector3(c1 * inner_r, -hh, s1 * inner_r)

		# Top (+Y), outer rim, inner rim
		_quad(st, o0t, o1t, i1t, i0t)
		_quad(st, o0b, o1b, o1t, o0t)
		_quad(st, i1b, i0b, i0t, i1t)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _wedge_ns(pos: Vector3, length: float, base_w: float, tip_w: float, height: float, mat: Material) -> MeshInstance3D:
	# Pointing toward -Z in local space (rotated cleanly by yaw)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hl := length * 0.5
	var hb := base_w * 0.5
	var ht := tip_w * 0.5
	var hh := height * 0.5

	var t0 := Vector3(-hb, hh, hl)
	var t1 := Vector3(hb, hh, hl)
	var t2 := Vector3(ht, hh, -hl)
	var t3 := Vector3(-ht, hh, -hl)
	var b0 := Vector3(-hb, -hh, hl)
	var b1 := Vector3(hb, -hh, hl)
	var b2 := Vector3(ht, -hh, -hl)
	var b3 := Vector3(-ht, -hh, -hl)

	_quad(st, t0, t3, t2, t1) # top
	_quad(st, b0, b1, b2, b3) # bottom
	_quad(st, b0, t0, t1, b1) # base
	_quad(st, b1, t1, t2, b2) # right
	_quad(st, b2, t2, t3, b3) # tip
	_quad(st, b3, t3, t0, b0) # left

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)


# ---------------------------------------------------------------------------
# Primitive Helpers
# ---------------------------------------------------------------------------

func _box(pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	add_child(mi)
	return mi


func _box_ns(pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := _box(pos, size, mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _cyl(pos: Vector3, top_r: float, bot_r: float, height: float, mat: Material, segments: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bot_r
	mesh.height = height
	mesh.radial_segments = segments
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	add_child(mi)
	return mi


func _cyl_ns(pos: Vector3, top_r: float, bot_r: float, height: float, mat: Material, segments: int = 16) -> MeshInstance3D:
	var mi := _cyl(pos, top_r, bot_r, height, mat, segments)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _sphere(pos: Vector3, radius: float, mat: Material, radial: int = 10, rings: int = 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = radial
	mesh.rings = rings
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	add_child(mi)
	return mi


func _torus(pos: Vector3, inner_radius: float, tube_radius: float, mat: Material, rings: int = 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(0.005, inner_radius - tube_radius)
	mesh.outer_radius = inner_radius + tube_radius
	mesh.rings = rings
	mesh.ring_segments = 8
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	add_child(mi)
	return mi
