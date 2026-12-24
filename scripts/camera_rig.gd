extends Camera2D
## The top-down camera (Ibrahim 24 Dec: the game is 2D, top-down). The world is drawn in
## metres (x = east, y = south, like the territory's x / z), the camera's zoom turns metres into
## screen pixels. Tab switches to the planning table: the same view, the land fading into the
## paper look (`eased` drives the global shader parameter paper_mix).

signal mode_changed(planning: bool)
signal panned  # the player moved the view by hand (drag or keys): stops following a villager

const BLEND_TIME := 0.35
const MIN_VIEW := 12.0  # metres of land visible top to bottom, zoomed in
const MAX_VIEW := 700.0  # zoomed out

var territory: Territory
var target := Vector2.ZERO  # the point in the middle of the screen, in metres
var view_height := 150.0  # metres of land visible top to bottom: the zoom level
var planning := false
var blend := 0.0  # 0 = the land, 1 = the planning table
var eased := 0.0


func _ready() -> void:
	make_current()


func setup(t: Territory, start: Vector3) -> void:
	territory = t
	target = Vector2(start.x, start.z)


func set_planning(on: bool) -> void:
	if on == planning:
		return
	planning = on
	mode_changed.emit(on)


## True once the planning table is fully shown and painting can begin.
func is_flat() -> bool:
	return planning and blend >= 1.0


## The point of the land under the mouse, in metres.
func mouse_world() -> Vector2:
	return get_global_mouse_position()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(0.88, true)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(1.0 / 0.88, true)
	elif event is InputEventPanGesture:
		_zoom(pow(1.03, event.delta.y), true)  # two-finger scroll on a trackpad
	elif event is InputEventMagnifyGesture:
		_zoom(1.0 / event.factor, true)  # pinch
	elif event is InputEventMouseMotion:
		if event.button_mask & (MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_RIGHT):
			target -= event.relative / zoom.x  # drag the map like a sheet of paper
			panned.emit()


## Zooms; towards the mouse when `at_mouse` (the point under it stays put).
func _zoom(factor: float, at_mouse := false) -> void:
	var before := get_global_mouse_position()
	view_height = clampf(view_height * factor, MIN_VIEW, MAX_VIEW)
	_apply()
	if at_mouse:
		target += before - get_global_mouse_position()


func _move(delta: float) -> void:
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META):
		return  # don't move while using shortcuts like Ctrl+S
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir.y += 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1
	target += dir * view_height * (1.6 if Input.is_key_pressed(KEY_SHIFT) else 0.7) * delta
	if dir != Vector2.ZERO:
		panned.emit()
	if Input.is_physical_key_pressed(KEY_EQUAL) or Input.is_physical_key_pressed(KEY_KP_ADD):
		_zoom(pow(0.25, delta))
	if Input.is_physical_key_pressed(KEY_MINUS) or Input.is_physical_key_pressed(KEY_KP_SUBTRACT):
		_zoom(pow(4.0, delta))


func _apply() -> void:
	var px := get_viewport_rect().size.y / view_height
	zoom = Vector2(px, px)
	if territory:
		var w := territory.world_size()
		target = target.clamp(Vector2.ZERO, Vector2(w, w))
	position = target


func _process(delta: float) -> void:
	if territory == null:
		return
	blend = move_toward(blend, 1.0 if planning else 0.0, delta / BLEND_TIME)
	eased = blend * blend * (3.0 - 2.0 * blend)
	_move(delta)
	_apply()
