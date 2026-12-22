extends Node3D
## Orbiting 3D camera that folds down into a flat, straight-down planning view.
## The switch is animated: the camera tilts to vertical while its field of view
## narrows (keeping the same area in frame), then becomes truly orthographic.

signal mode_changed(planning: bool)

const FOV_3D := 50.0
const FOV_FLAT := 2.0
const BLEND_TIME := 0.7
const MIN_VIEW := 12.0
const MAX_VIEW := 700.0
const MIN_PITCH := deg_to_rad(20.0)
const MAX_PITCH := deg_to_rad(85.0)

var camera := Camera3D.new()
var territory: Territory
var target := Vector3.ZERO
var yaw := 0.6
var pitch := deg_to_rad(42.0)
var view_height := 150.0  # metres of ground visible top to bottom; the zoom level in both views
var planning := false
var blend := 0.0  # 0 = 3D view, 1 = flat planning view
var eased := 0.0


func _ready() -> void:
	add_child(camera)
	camera.current = true


func setup(t: Territory, start: Vector3) -> void:
	territory = t
	target = start


func set_planning(on: bool) -> void:
	if on == planning:
		return
	planning = on
	mode_changed.emit(on)


## True once the camera is fully top-down and painting can begin.
func is_flat() -> bool:
	return planning and blend >= 1.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(0.88)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(1.0 / 0.88)
	elif event is InputEventPanGesture:
		# Two-finger scroll on a Mac trackpad.
		_zoom(pow(1.03, event.delta.y))
	elif event is InputEventMagnifyGesture:
		# Pinch on a trackpad.
		_zoom(1.0 / event.factor)
	elif event is InputEventMouseMotion:
		var middle: bool = event.button_mask & MOUSE_BUTTON_MASK_MIDDLE
		var right: bool = event.button_mask & MOUSE_BUTTON_MASK_RIGHT
		if planning and middle:
			# Drag the map like a sheet of paper.
			var metres_per_px := view_height / get_viewport().get_visible_rect().size.y
			target -= _right() * event.relative.x * metres_per_px
			target -= _forward() * -event.relative.y * metres_per_px
		elif not planning and (middle or right):
			yaw -= event.relative.x * 0.006
			pitch = clampf(pitch + event.relative.y * 0.005, MIN_PITCH, MAX_PITCH)


func _zoom(factor: float) -> void:
	view_height = clampf(view_height * factor, MIN_VIEW, MAX_VIEW)


func _effective_yaw() -> float:
	return lerp_angle(yaw, 0.0, eased)


func _forward() -> Vector3:
	var y := _effective_yaw()
	return Vector3(-sin(y), 0, -cos(y))


func _right() -> Vector3:
	var y := _effective_yaw()
	return Vector3(cos(y), 0, -sin(y))


func _move(delta: float) -> void:
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META):
		return  # don't move while using shortcuts like Ctrl+S
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir.y += 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir.y -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1
	var speed := view_height * (1.6 if Input.is_key_pressed(KEY_SHIFT) else 0.7)
	target += (_forward() * dir.y + _right() * dir.x) * speed * delta
	# Keyboard zoom: - and = (the + key), works without a mouse wheel.
	if Input.is_physical_key_pressed(KEY_EQUAL) or Input.is_physical_key_pressed(KEY_KP_ADD):
		_zoom(pow(0.25, delta))
	if Input.is_physical_key_pressed(KEY_MINUS) or Input.is_physical_key_pressed(KEY_KP_SUBTRACT):
		_zoom(pow(4.0, delta))
	if not planning:
		if Input.is_physical_key_pressed(KEY_Q):
			yaw += 1.6 * delta
		if Input.is_physical_key_pressed(KEY_E):
			yaw -= 1.6 * delta
		# Tilt with R/F (trackpads have no middle button).
		if Input.is_physical_key_pressed(KEY_R):
			pitch = clampf(pitch + 1.2 * delta, MIN_PITCH, MAX_PITCH)
		if Input.is_physical_key_pressed(KEY_F):
			pitch = clampf(pitch - 1.2 * delta, MIN_PITCH, MAX_PITCH)
	var w := territory.world_size()
	target.x = clampf(target.x, 0.0, w)
	target.z = clampf(target.z, 0.0, w)


func _process(delta: float) -> void:
	if territory == null:
		return
	blend = move_toward(blend, 1.0 if planning else 0.0, delta / BLEND_TIME)
	eased = blend * blend * (3.0 - 2.0 * blend)
	_move(delta)
	var ground := maxf(territory.height_at(target.x, target.z), territory.water_level)
	target.y = lerpf(target.y, ground, clampf(delta * 5.0, 0.0, 1.0))

	var b := Basis.from_euler(Vector3(-lerpf(pitch, PI / 2.0, eased), _effective_yaw(), 0.0))
	if blend >= 1.0:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = view_height
		camera.near = 1.0
		camera.far = 2000.0
		camera.global_transform = Transform3D(b, target + b * Vector3(0, 0, 600))
	else:
		var fov := lerpf(FOV_3D, FOV_FLAT, eased)
		var dist := view_height / (2.0 * tan(deg_to_rad(fov) / 2.0))
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.fov = fov
		camera.near = maxf(0.3, dist * 0.01)
		camera.far = dist + 3000.0
		var pos := target + b * Vector3(0, 0, dist)
		pos.y = maxf(pos.y, territory.height_at(pos.x, pos.z) + 3.0)  # never dip below the hills
		camera.global_transform = Transform3D(b, pos)
