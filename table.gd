extends Node3D

# Natural Earth 1:110m admin-0 boundaries, public domain: naturalearthdata.com.
const MAP_DATA = "res://assets/map_europe.json"

func build() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("111822")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("929fd4")
	environment.ambient_light_energy = 0.44
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 10.3
	camera.position = Vector3(-2.25, 13, 11)
	add_child(camera)
	camera.look_at(Vector3(-2.25, 0, 0), Vector3.UP)
	camera.current = true

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -30, -15)
	sun.light_color = Color("b9d1ff")
	sun.light_energy = 0.55
	sun.shadow_enabled = true
	add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(2, 3, 1)
	fill.light_color = Color("ffba69")
	fill.light_energy = 2.2
	fill.omni_range = 8
	add_child(fill)

	var wood := _material("172037", 0.84)
	var edge := _material("221a19", 0.72)
	var brass := _material("ae8043", 0.35, 0.75)
	var sea := _material("0a1730", 0.88)
	var land := _material("b8a584", 0.92)
	var border := _material("443c42", 0.95)
	_box(Vector3(0, -0.5, 0), Vector3(15, 0.9, 10), edge)
	_box(Vector3(0, -0.02, 0), Vector3(24, 0.16, 16), wood)
	_box(Vector3(1.2, 0.10, 0), Vector3(10.4, 0.16, 7.7), brass)
	_box(Vector3(1.2, 0.20, 0), Vector3(10.25, 0.12, 7.55), sea)
	# Fine parallel wood seams and brass studs make the frame read as crafted furniture.
	for z in [-4.3, -3.0, -1.6, 1.6, 3.0, 4.3]:
		_box(Vector3(0, 0.065, z), Vector3(14.5, 0.012, 0.018), edge)
	for x in [-6.9, -5.8, 6.9]:
		for z in [-4.4, 4.4]:
			_cylinder(Vector3(x, 0.09, z), 0.06, 0.025, brass)

	var file := FileAccess.open(MAP_DATA, FileAccess.READ)
	if file:
		var polygons = JSON.parse_string(file.get_as_text())
		if polygons is Array:
			for polygon in polygons:
				_draw_country(polygon, land, border)
	# Pieces are deliberately oversized, like hand-painted tabletop miniatures.
	_army(Vector3(0.9, 0.35, 0.35), Color("a83d35"), brass, 1)
	_army(Vector3(3.2, 0.35, -0.8), Color("355a78"), brass, -1)
	_army(Vector3(4.0, 0.35, 1.5), Color("a83d35"), brass, 1)

func _map_point(lon: float, lat: float) -> Vector3:
	return Vector3((lon - 15.0) * 0.154 + 1.1, 0.31, (51.0 - lat) * 0.155)

func _draw_country(points: Array, land: Material, border: Material) -> void:
	var flat := PackedVector2Array()
	for point in points:
		var p := _map_point(float(point[0]), float(point[1]))
		flat.append(Vector2(p.x, p.z))
	var indices := Geometry2D.triangulate_polygon(flat)
	if indices.is_empty():
		return
	var vertices := PackedVector3Array()
	for i in indices:
		vertices.append(Vector3(flat[i].x, 0.32, flat[i].y))
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = land
	add_child(instance)
	for i in range(flat.size() - 1):
		var a := flat[i]
		var b := flat[i + 1]
		var length := a.distance_to(b)
		if length < 0.015 or length > 2.0:
			continue
		var line := _box(Vector3((a.x + b.x) / 2.0, 0.335, (a.y + b.y) / 2.0), Vector3(0.018, 0.018, length), border)
		line.rotation.y = atan2(b.x - a.x, b.y - a.y)

func _army(pos: Vector3, color: Color, brass: Material, direction: int) -> void:
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = color
	cloth.roughness = 0.85
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dark := _material("252a2a", 0.8)
	_cylinder(pos, 0.42, 0.12, brass)
	for offset in [Vector2(-0.2, 0), Vector2(0, 0.12), Vector2(0.2, 0)]:
		var p := pos + Vector3(offset.x, 0.10, offset.y)
		_cylinder(p + Vector3(0, 0.13, 0), 0.075, 0.25, cloth)
		_cylinder(p + Vector3(0, 0.30, 0), 0.065, 0.09, brass)
		_cylinder(p + Vector3(0, 0.43, 0), 0.012, 0.55, dark)
	var pole := pos + Vector3(0, 0.82, -0.1)
	_cylinder(pole, 0.025, 1.55, brass)
	_cylinder(pole + Vector3(0, 0.79, 0), 0.065, 0.09, brass)
	var flag := _box(pole + Vector3(direction * 0.32, 0.48, 0), Vector3(0.62, 0.43, 0.035), cloth)
	flag.rotation.z = direction * -0.08
	_box(pole + Vector3(direction * 0.32, 0.48, 0.023), Vector3(0.06, 0.33, 0.015), brass)
	_box(pole + Vector3(direction * 0.32, 0.48, 0.024), Vector3(0.26, 0.06, 0.015), brass)

func _material(hex: String, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = roughness
	mat.metallic = metallic
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

func _box(pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = pos
	instance.material_override = mat
	add_child(instance)
	return instance

func _cylinder(pos: Vector3, radius: float, height: float, mat: Material) -> void:
	var instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	instance.mesh = mesh
	instance.position = pos
	instance.material_override = mat
	add_child(instance)
