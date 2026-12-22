extends Node
## The lord's planning tools: paint walls, gates, towers, buildings, roads and fields
## onto the grid as plans.
## Plans are orders, not buildings; later, workers will turn them into the real thing.

signal tool_changed(tool: int)
signal brush_changed(size: int)
signal message(text: String)
signal choose_building_type(building_id: int)  # a building was drawn, or clicked to change its type

enum Tool { WALL, GATE, TOWER, BUILDING, ROAD, FIELD, ERASE, DEMOLISH }  # keys 1-8

const TOOL_PLANS := {
	Tool.WALL: Territory.Plan.WALL,
	Tool.GATE: Territory.Plan.GATE,
	Tool.TOWER: Territory.Plan.TOWER,
	Tool.BUILDING: Territory.Plan.BUILDING,
	Tool.ROAD: Territory.Plan.ROAD,
	Tool.FIELD: Territory.Plan.FIELD,
	Tool.ERASE: Territory.Plan.NONE,
	Tool.DEMOLISH: Territory.Plan.DEMOLISH,
}
const TOOL_COLORS := {
	Tool.WALL: Color(0.5, 0.12, 0.06),
	Tool.GATE: Color(0.45, 0.25, 0.1),
	Tool.TOWER: Color(0.35, 0.1, 0.05),
	Tool.BUILDING: Color(0.6, 0.4, 0.15),
	Tool.ROAD: Color(0.55, 0.38, 0.18),
	Tool.FIELD: Color(0.3, 0.45, 0.1),
	Tool.ERASE: Color(0.2, 0.2, 0.25),
	Tool.DEMOLISH: Color(0.75, 0.08, 0.05),
}
const MAX_UNDO := 200

var territory: Territory
var rig
var overlay: ShaderMaterial
var tool: int = Tool.WALL
var brush := 1  # brush width in squares
var hover_info := ""  # size of the brush / drag shape, shown by the HUD
var instant := false  # mirrors Construction.instant, so undo can take back instant buildings

var _stroke_active := false
var _stroke_erase := false
var _stroke_start := Vector2i.ZERO
var _last_cell := Vector2i.ZERO
var _stroke_changes := {}
var _stroke_project := 0  # the order this stroke adds to (0 when erasing)
var _stroke_building := 0  # Building tool: the building this stroke draws or extends
var _extending := false  # the stroke started on an existing building
var _undo_stack: Array[Dictionary] = []


func setup(t: Territory, camera_rig, overlay_material: ShaderMaterial) -> void:
	territory = t
	rig = camera_rig
	overlay = overlay_material


func set_tool(t: int) -> void:
	tool = t
	tool_changed.emit(t)


func set_brush(size: int) -> void:
	brush = clampi(size, 1, 6)
	brush_changed.emit(brush)


func undo() -> void:
	if _undo_stack.is_empty():
		message.emit("Nothing to undo")
		return
	territory.restore(_undo_stack.pop_back(), instant)
	message.emit("Undone")


func _unhandled_input(event: InputEvent) -> void:
	if rig == null or not rig.planning:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_command_or_control_pressed():
			if event.physical_keycode == KEY_Z:
				undo()
			return
		match event.physical_keycode:
			KEY_1: set_tool(Tool.WALL)
			KEY_2: set_tool(Tool.GATE)
			KEY_3: set_tool(Tool.TOWER)
			KEY_4: set_tool(Tool.BUILDING)
			KEY_5: set_tool(Tool.ROAD)
			KEY_6: set_tool(Tool.FIELD)
			KEY_7, KEY_X: set_tool(Tool.ERASE)
			KEY_8: set_tool(Tool.DEMOLISH)
			KEY_BRACKETLEFT: set_brush(brush - 1)
			KEY_BRACKETRIGHT: set_brush(brush + 1)
	elif not rig.is_flat():
		return
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if event.pressed and not _stroke_active:
			_begin(event.button_index == MOUSE_BUTTON_RIGHT)
		elif not event.pressed and _stroke_active:
			_finish()
	elif event is InputEventMouseMotion and _stroke_active:
		_drag()


# --- Strokes ---------------------------------------------------------------------
# Freehand: paint squares under the brush as the mouse moves.
# Shape: the Field and Building tools, or holding Shift, drag out a rectangle /
# straight line that is only painted when the mouse is released.
# Building tool: starting on an existing building extends it; a click without
# dragging on a building lets the lord change its type.

func _erasing() -> bool:
	return tool == Tool.ERASE or (_stroke_active and _stroke_erase)


func _uses_shape() -> bool:
	return (tool in [Tool.FIELD, Tool.BUILDING] and not _erasing()) or Input.is_key_pressed(KEY_SHIFT)


func _begin(erase: bool) -> void:
	_stroke_active = true
	_stroke_erase = erase
	_stroke_start = mouse_cell()
	_last_cell = _stroke_start
	_stroke_changes = {}
	_stroke_project = 0 if _erasing() else territory.create_project(TOOL_PLANS[tool])
	_stroke_building = 0
	if tool == Tool.BUILDING and not _erasing():
		_stroke_building = territory.building_at(_stroke_start)
		_extending = _stroke_building != 0
		if not _extending:
			_stroke_building = territory.create_building()
	if not _uses_shape():
		_paint(_brush_cells(_stroke_start))


func _drag() -> void:
	var c := mouse_cell()
	if not _uses_shape():
		_paint(_line_cells(_last_cell, c))
	_last_cell = c


func _finish() -> void:
	if _uses_shape():
		_paint(_rect_cells(_shape_rect()))
	_stroke_active = false
	if _stroke_project != 0:
		territory.discard_if_empty(_stroke_project)
	territory.prune_projects()  # erasing may have emptied some orders
	if _stroke_building != 0:
		if _extending and _stroke_changes.is_empty():
			choose_building_type.emit(_stroke_building)  # clicked an existing building
		elif not _extending:
			if _stroke_changes.is_empty():
				territory.buildings.erase(_stroke_building)  # nothing was drawn
			else:
				choose_building_type.emit(_stroke_building)
	if not _stroke_changes.is_empty():
		_undo_stack.append(_stroke_changes)
		if _undo_stack.size() > MAX_UNDO:
			_undo_stack.pop_front()


func _paint(cells: Array[Vector2i]) -> void:
	var changes: Dictionary
	if tool == Tool.DEMOLISH and not _erasing():
		changes = territory.mark_demolish(cells, _stroke_project)
	else:
		var plan: int = Territory.Plan.NONE if _erasing() else TOOL_PLANS[tool]
		changes = territory.paint(cells, plan, _stroke_project, _stroke_building)
	for i in changes:
		if not _stroke_changes.has(i):
			_stroke_changes[i] = changes[i]  # keep the value from before the stroke


# --- Geometry helpers ---------------------------------------------------------------

func mouse_cell() -> Vector2i:
	# The planning camera looks straight down, so the ray's x/z is the ground point.
	var origin: Vector3 = rig.camera.project_ray_origin(get_viewport().get_mouse_position())
	return territory.cell_at(origin)


func _brush_rect(c: Vector2i) -> Rect2i:
	var lo := -(brush - 1) / 2
	return Rect2i(c + Vector2i(lo, lo), Vector2i(brush, brush))


func _brush_cells(c: Vector2i) -> Array[Vector2i]:
	return _rect_cells(_brush_rect(c))


func _rect_cells(r: Rect2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			cells.append(Vector2i(x, y))
	return cells


func _line_cells(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var steps := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for i in steps + 1:
		var t := float(i) / maxf(steps, 1.0)
		var p := Vector2i(roundi(lerpf(a.x, b.x, t)), roundi(lerpf(a.y, b.y, t)))
		cells.append_array(_brush_cells(p))
	return cells


func _shape_rect() -> Rect2i:
	var end := mouse_cell()
	if tool in [Tool.FIELD, Tool.BUILDING] and not _erasing() and not Input.is_key_pressed(KEY_SHIFT):
		var lo := Vector2i(mini(_stroke_start.x, end.x), mini(_stroke_start.y, end.y))
		var hi := Vector2i(maxi(_stroke_start.x, end.x), maxi(_stroke_start.y, end.y))
		return Rect2i(lo, hi - lo + Vector2i.ONE)
	# Straight line locked to the longer axis, as thick as the brush.
	if absi(end.x - _stroke_start.x) >= absi(end.y - _stroke_start.y):
		end.y = _stroke_start.y
	else:
		end.x = _stroke_start.x
	return _brush_rect(_stroke_start).merge(_brush_rect(end))


func _process(_delta: float) -> void:
	if overlay == null:
		return
	if not rig.is_flat():
		overlay.set_shader_parameter("hover_rect", Vector4(-10, -10, -11, -11))
		hover_info = ""
		return
	var r := _shape_rect() if _stroke_active and _uses_shape() else _brush_rect(mouse_cell())
	overlay.set_shader_parameter("hover_rect", Vector4(r.position.x, r.position.y, r.end.x - 1, r.end.y - 1))
	overlay.set_shader_parameter("hover_color", TOOL_COLORS[Tool.ERASE if _erasing() else tool])
	var cs := Territory.CELL_SIZE
	hover_info = "%d x %d squares  (%d m x %d m)" % [r.size.x, r.size.y, r.size.x * cs, r.size.y * cs]
