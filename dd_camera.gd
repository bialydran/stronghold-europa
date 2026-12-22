extends RefCounted

# Pure World of Warcraft style 3rd-person orbit camera & movement helper.
# - Cursor stays free by default.
# - LMB drag: orbit camera around hero without turning hero.
# - RMB drag: steer camera and rotate hero facing to camera yaw.
# - LMB + RMB held: run forward while steering.
# - V toggles a tactical overhead view for crisp Dungeon Defenders tower placement.

const DRAG_THRESHOLD := 6.0

var cam: Camera3D
var yaw: float = 0.0
var pitch: float = 0.48
var zoom: float = 13.5
var hero_yaw: float = 0.0
var tactical: bool = false
var shake: float = 0.0
var elapsed: float = 0.0

var lmb_down: bool = false
var rmb_down: bool = false
var lmb_dragged: bool = false
var rmb_dragged: bool = false
var _lmb_start: Vector2 = Vector2.ZERO
var _rmb_start: Vector2 = Vector2.ZERO
var _saved_pitch: float = 0.48
var _saved_zoom: float = 13.5


func attach(camera: Camera3D) -> void:
	cam = camera
	cam.fov = 58.0
	cam.near = 0.25
	cam.far = 220.0
	cam.current = true


func toggle_tactical() -> void:
	tactical = not tactical
	if tactical:
		_saved_pitch = pitch
		_saved_zoom = zoom
		pitch = 1.06
		zoom = 26.0
	else:
		pitch = _saved_pitch
		zoom = _saved_zoom


# Handles mouse button/motion events. Returns "lmb_click" or "rmb_click" on clean non-drag releases.
func handle_input(e: InputEvent, block_zoom: bool = false) -> String:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				lmb_down = true
				lmb_dragged = false
				_lmb_start = mb.position
			else:
				var was_click := lmb_down and not lmb_dragged
				lmb_down = false
				lmb_dragged = false
				if was_click:
					return "lmb_click"
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				rmb_down = true
				rmb_dragged = false
				_rmb_start = mb.position
				hero_yaw = yaw
			else:
				var was_rclick := rmb_down and not rmb_dragged
				rmb_down = false
				rmb_dragged = false
				if was_rclick:
					return "rmb_click"
		elif mb.pressed and not block_zoom:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				zoom = maxf(6.5, zoom - 1.35)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				zoom = minf(30.0, zoom + 1.35)
	elif e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		if lmb_down and not lmb_dragged and mm.position.distance_to(_lmb_start) >= DRAG_THRESHOLD:
			lmb_dragged = true
		if rmb_down and not rmb_dragged and mm.position.distance_to(_rmb_start) >= DRAG_THRESHOLD:
			rmb_dragged = true
		if lmb_dragged or rmb_dragged:
			yaw -= mm.relative.x * 0.0046
			pitch = clampf(pitch + mm.relative.y * 0.0036, 0.22, 1.24)
			if rmb_down:
				hero_yaw = yaw
	return ""


func forward() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, hero_yaw)


func cam_forward() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, yaw)


func movement_vector() -> Vector3:
	var fwd_in := int(Input.is_key_pressed(KEY_W)) - int(Input.is_key_pressed(KEY_S))
	var side_in := int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A))
	# Classic WoW: holding both LMB and RMB runs forward along camera direction.
	if lmb_down and rmb_down:
		fwd_in = 1
		hero_yaw = yaw
	var basis_yaw := yaw if rmb_down or tactical else yaw
	var v := Vector3(float(side_in), 0.0, float(-fwd_in))
	if v.length_squared() <= 0.0001:
		return Vector3.ZERO
	var world_dir := v.normalized().rotated(Vector3.UP, basis_yaw)
	if not rmb_down:
		# Smoothly face movement direction when not RMB-steering.
		hero_yaw = atan2(-world_dir.x, -world_dir.z)
	return world_dir


func update(hero_pos: Vector3, dt: float) -> void:
	if cam == null:
		return
	elapsed += dt
	shake = maxf(0.0, shake - dt * 1.8)
	var focus := hero_pos + Vector3(0.0, 1.45, 0.0)
	var offset := Vector3(0.0, sin(pitch), cos(pitch)).rotated(Vector3.UP, yaw) * zoom
	cam.position = focus + offset
	cam.look_at(focus, Vector3.UP)
	cam.h_offset = sin(elapsed * 128.0) * shake
	cam.v_offset = cos(elapsed * 89.0) * shake * 0.6


func cursor_ground_point(viewport: Viewport) -> Variant:
	if cam == null or viewport == null:
		return null
	var mouse := viewport.get_mouse_position()
	return Plane(Vector3.UP, 0.0).intersects_ray(
		cam.project_ray_origin(mouse),
		cam.project_ray_normal(mouse)
	)
