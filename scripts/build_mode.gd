extends Node
## The lord's planning tools. Walls and roads are drawn as a line from the square clicked
## to the mouse, with one bend (Songs of Syx style); fields are dragged out as rectangles;
## gates, towers and buildings are ready-made pieces (Blueprints) placed whole.
## A pasture is dragged out as a rectangle and comes with its fence and barn.
## Plans are orders, not buildings; workers turn them into the real thing.

signal tool_changed(tool: int)
signal brush_changed(size: int)
signal blueprint_changed
signal message(text: String)
signal inspected(id: int)  # Select tool: the piece clicked (0 = nothing)

enum Tool { WALL, GATE, TOWER, BUILDING, ROAD, FIELD, ERASE, DEMOLISH, PASTURE, PALISADE, ZONE, SELECT }
## Toolbar order: Select (Esc; the planning table opens with it, Ibrahim: no tool picked
## at first), keys 1-9, then 0 = Erase (also X) and Delete = Demolish.
const TOOL_ORDER := [Tool.SELECT, Tool.WALL, Tool.PALISADE, Tool.ROAD, Tool.GATE, Tool.TOWER, Tool.BUILDING, Tool.FIELD,
		Tool.PASTURE, Tool.ZONE, Tool.ERASE, Tool.DEMOLISH]
const TOOL_KEYS := ["Esc", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "Del"]
const TOOL_NAMES := {Tool.SELECT: "Select", Tool.WALL: "Wall", Tool.GATE: "Gate", Tool.TOWER: "Tower", Tool.BUILDING: "Building", Tool.ROAD: "Road",
		Tool.FIELD: "Field", Tool.PASTURE: "Pasture", Tool.ERASE: "Erase", Tool.DEMOLISH: "Demolish",
		Tool.PALISADE: "Palisade", Tool.ZONE: "Zone"}

const TOOL_PLANS := {
	Tool.WALL: Territory.Plan.WALL,
	Tool.GATE: Territory.Plan.GATE,
	Tool.TOWER: Territory.Plan.TOWER,
	Tool.BUILDING: Territory.Plan.BUILDING,
	Tool.ROAD: Territory.Plan.ROAD,
	Tool.FIELD: Territory.Plan.FIELD,
	Tool.ERASE: Territory.Plan.NONE,
	Tool.DEMOLISH: Territory.Plan.DEMOLISH,
	Tool.PASTURE: Territory.Plan.PASTURE,
	Tool.PALISADE: Territory.Plan.PALISADE,
	Tool.ZONE: Territory.Plan.ZONE,
	Tool.SELECT: Territory.Plan.NONE,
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
	Tool.PASTURE: Color(0.35, 0.5, 0.15),
	Tool.PALISADE: Color(0.45, 0.3, 0.12),
	Tool.ZONE: Color(0.6, 0.35, 0.2),
	Tool.SELECT: Color(0.85, 0.6, 0.15),
}
const BLOCKED_COLOR := Color(0.85, 0.1, 0.05)
const MAX_UNDO := 200

var territory: Territory
var rig
var overlay: ShaderMaterial
var structure_view  # WorldView: draws the real-shape preview for towers and barns
var economy: Economy  # tells how good a spot is for workplaces needing forest or rock
var tool: int = Tool.SELECT
var selected := 0  # the piece the Select tool clicked (its details are shown)
var brush := 1  # brush width in squares
var rotation := 0  # quarter turns for placed pieces
var blueprint := {  # chosen piece per placing tool
	Territory.Plan.GATE: "gate",
	Territory.Plan.TOWER: "round_tower",
	Territory.Plan.BUILDING: "camp",  # the first thing to place at the start (then the manor hall)
	Territory.Plan.PASTURE: "sheepfold",  # the barn (and so the animals) a new pasture comes with
	Territory.Plan.ZONE: "training_yard",
}
var progress: Progress  # set by main before setup: hides tools and pieces not open yet
var hover_info := ""  # size of the brush / piece under the mouse, shown by the HUD
var site_text := ""  # e.g. "Forest nearby: 80%", shown big beside the mouse while placing a workplace
var site_quality := -1.0  # 0..1 for site_text, or -1 when not placing a workplace
var instant := false  # mirrors Construction.instant, so undo can take back instant buildings

var _stroke_active := false
var _stroke_erase := false
var _stroke_start := Vector2i.ZERO
var _last_cell := Vector2i.ZERO
var _stroke_changes := {}
var _stroke_project := 0  # the order this stroke adds to (0 when erasing)
var _stroke_cells := {}  # every square the stroke went over
var _stroke_walls := {}  # wall / palisade squares a road stroke ran into (they become gates)
var _stroke_blocked := ""  # why some squares of the stroke couldn't be planned
var _stroke_roads := {}  # road squares a wall / palisade stroke crossed (they become gates)
var _first_axis := 0  # wall / road line: 0 = not moved yet, 1 = goes along x first, 2 = along y first
var _undo_stack: Array[Dictionary] = []

# The squares under the mouse are sent to the overlay shader as a small texture.
var _hover_bytes := PackedByteArray()
var _hover_image: Image
var _hover_texture: ImageTexture
var _hover_cells: Array[Vector2i] = []


func setup(t: Territory, camera_rig, overlay_material: ShaderMaterial) -> void:
	territory = t
	rig = camera_rig
	overlay = overlay_material
	_hover_bytes.resize(t.size * t.size)
	_hover_image = Image.create_from_data(t.size, t.size, false, Image.FORMAT_R8, _hover_bytes)
	_hover_texture = ImageTexture.create_from_image(_hover_image)
	overlay.set_shader_parameter("hover_tex", _hover_texture)
	fix_blueprints()


## Every placing tool's chosen piece is one the build menu shows (the first open one otherwise).
func fix_blueprints() -> void:
	if progress == null:
		return
	for plan in blueprint:
		if progress.piece_open(blueprint[plan]):
			continue
		for key in Blueprints.ORDER.get(plan, []):
			if progress.piece_open(key):
				blueprint[plan] = key
				break


func set_tool(t: int) -> void:
	if progress != null and not progress.tool_open(TOOL_PLANS[t]):
		return  # not shown yet (Progress.TOOLS)
	tool = t
	if t != Tool.SELECT and selected != 0:
		select(0)
	tool_changed.emit(t)


func set_brush(size: int) -> void:
	brush = clampi(size, 1, 6)
	brush_changed.emit(brush)


func set_blueprint(key: String) -> void:
	if progress != null and not progress.piece_open(key):
		return
	blueprint[Blueprints.CATALOG[key].get("tool", Blueprints.CATALOG[key].kind)] = key
	blueprint_changed.emit()


## R: turns the piece under the mouse if there is one, otherwise the piece about to be placed.
func rotate_piece() -> void:
	var id := territory.building_at(mouse_cell()) if rig.is_flat() else 0
	if id != 0:
		var changes := territory.rotate_piece(id)
		if changes.is_empty():
			message.emit("No room to turn it")
		else:
			_undo_stack.append(changes)
		return
	rotation = (rotation + 1) % 4
	blueprint_changed.emit()


func undo() -> void:
	if _undo_stack.is_empty():
		message.emit("Nothing to undo")
		return
	territory.restore(_undo_stack.pop_back(), instant)
	message.emit("Undone")


## Select tool: show this piece's details (0 = none).
func select(id: int) -> void:
	selected = id
	inspected.emit(id)


## Details panel: take a piece away. Only planned: the plan is erased. Built (or partly):
## a demolition order (workers tear it down, half the materials come back). Undoable.
func remove_piece(id: int) -> void:
	var cells: Array[Vector2i] = []
	for c in territory.piece_cells(id):
		cells.append(c)
	if cells.is_empty():
		return
	var started := cells.any(func(c): return territory.progress[territory.cell_index(c)] > 0.0)
	var changes: Dictionary
	if started:
		var order := territory.create_project(Territory.Plan.DEMOLISH)
		territory.get_project(order).name = "Demolish " + territory.piece_name(id).to_lower()
		changes = territory.mark_demolish(cells, order)
		territory.discard_if_empty(order)
		message.emit("%s will be torn down" % territory.piece_name(id))
	else:
		changes = territory.paint(cells, Territory.Plan.NONE)
		territory.prune_projects()
		message.emit("Plan removed")
	if not changes.is_empty():
		_undo_stack.append(changes)
	select(0)


## Details panel: turn a placed piece a quarter turn (undoable).
func rotate_selected() -> void:
	var changes := territory.rotate_piece(selected)
	if changes.is_empty():
		message.emit("No room to turn it")
	else:
		_undo_stack.append(changes)
		inspected.emit(selected)


## True when the current tool places ready-made pieces instead of painting squares.
func placing() -> bool:
	return tool in [Tool.GATE, Tool.TOWER, Tool.BUILDING]


## True when the current tool shows the piece picker (pieces to place, the pasture's barn, the zone kind).
func picks_piece() -> bool:
	return placing() or tool == Tool.PASTURE or tool == Tool.ZONE


func current_blueprint() -> String:
	return blueprint[TOOL_PLANS[tool]]


func _unhandled_input(event: InputEvent) -> void:
	if rig == null or not rig.planning:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_command_or_control_pressed():
			if event.physical_keycode == KEY_Z:
				undo()
			return
		var number: int = event.physical_keycode - KEY_1
		if number >= 0 and number < 9:
			set_tool(TOOL_ORDER[number + 1])
		match event.physical_keycode:
			KEY_ESCAPE:
				if _stroke_active:
					return
				if tool == Tool.SELECT:
					select(0)  # Esc again closes the details
				else:
					set_tool(Tool.SELECT)
			KEY_0, KEY_X: set_tool(Tool.ERASE)
			KEY_DELETE, KEY_BACKSPACE: set_tool(Tool.DEMOLISH)
			KEY_R: rotate_piece()
			KEY_BRACKETLEFT: set_brush(brush - 1)
			KEY_BRACKETRIGHT: set_brush(brush + 1)
	elif not rig.is_flat():
		return
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var erase: bool = event.button_index == MOUSE_BUTTON_RIGHT
		if tool == Tool.SELECT:
			if event.pressed and not erase:
				select(territory.building_at(mouse_cell()))
			return
		if event.pressed and not _stroke_active:
			if placing() and not erase:
				_place()
			else:
				_begin(erase)
		elif not event.pressed and _stroke_active:
			_finish()
	elif event is InputEventMouseMotion and _stroke_active:
		_drag()


# --- Placing pieces -------------------------------------------------------------------

## The squares the chosen piece would cover, centred on square c.
func _footprint(c: Vector2i) -> Array[Vector2i]:
	var key := current_blueprint()
	var origin := c - Blueprints.size(key, rotation) / 2
	var cells := Blueprints.cells(key, rotation)
	for k in cells.size():
		cells[k] += origin
	return cells


## The squares a piece would really take. A gate set into a wall more than one square
## thick reaches right through it, so the passage is never blocked by the rest of the wall.
func _piece_cells(c: Vector2i) -> Array[Vector2i]:
	var cells := _footprint(c)
	if tool != Tool.GATE:
		return cells
	var r := Rect2i(cells[0], Vector2i.ONE)
	for k in cells:
		r = r.expand(k).expand(k + Vector2i.ONE)
	var along_x := r.size.x > r.size.y
	if r.size.x == r.size.y:  # a one-square postern: follow the wall beside it
		along_x = _is_wall(cells[0] + Vector2i.LEFT) or _is_wall(cells[0] + Vector2i.RIGHT)
	var out := cells.duplicate()
	for dir in ([Vector2i.UP, Vector2i.DOWN] if along_x else [Vector2i.LEFT, Vector2i.RIGHT]):
		for step in range(1, 4):
			var row: Array[Vector2i] = []
			for k in cells:
				row.append(k + dir * step)
			if not row.all(_is_wall):
				break
			out.append_array(row)
	return out


func _is_wall(c: Vector2i) -> bool:
	return territory.in_bounds(c) and territory.plans[territory.cell_index(c)] in [Territory.Plan.WALL, Territory.Plan.PALISADE]


func _place() -> void:
	var key := current_blueprint()
	var plan: int = TOOL_PLANS[tool]
	var cells := _piece_cells(mouse_cell())
	if progress != null and not progress.piece_open(key):
		return  # hidden from the menu (e.g. a second camp)
	var problem := territory.place_problem(cells, plan, true, key)
	if problem != "":
		message.emit(Territory.blocked_text(problem, plan) if Territory.blocked_text(problem, plan) != "" else "Can't build there")
		return
	var id := territory.create_piece(key, rotation)
	var changes: Dictionary
	if Blueprints.CATALOG[key].get("camp", false):
		# The camp is pitched at once (tents and the cart), not built by workers.
		changes = territory.paint(cells, plan, 0, id)
		for c in cells:
			territory.set_progress(territory.cell_index(c), 1.0)
		territory.plans_changed.emit()
		if progress != null:
			progress.update()
		blueprint[Territory.Plan.BUILDING] = "woodcutter"  # the next thing to place
		blueprint_changed.emit()
		message.emit("Camp made. Next: a woodcutter, a forager and a field to feed everyone")
	else:
		changes = territory.paint(cells, plan, territory.create_project(plan), id)
	_undo_stack.append(changes)
	if _undo_stack.size() > MAX_UNDO:
		_undo_stack.pop_front()


# --- Strokes ---------------------------------------------------------------------
# Line (walls and roads): a straight line from the square clicked to the mouse, with one
# bend; it first goes the way the mouse first moved (right, then down). Painted on release.
# Shape: the Field and Pasture tools drag out a rectangle, also painted on release
# (Shift turns the other tools into a straight line).
# Freehand (erase, demolish): paint squares under the brush as the mouse moves.

func _erasing() -> bool:
	return tool == Tool.ERASE or (_stroke_active and _stroke_erase)


func _uses_shape() -> bool:
	if _uses_line():
		return false
	return (tool in [Tool.FIELD, Tool.PASTURE, Tool.ZONE] and not _erasing()) or Input.is_key_pressed(KEY_SHIFT)


func _uses_line() -> bool:
	return tool in [Tool.WALL, Tool.ROAD, Tool.PALISADE] and not _erasing()


func _begin(erase: bool) -> void:
	_stroke_active = true
	_stroke_erase = erase
	_stroke_start = mouse_cell()
	_last_cell = _stroke_start
	_stroke_changes = {}
	_stroke_cells = {}
	_stroke_walls = {}
	_stroke_roads = {}
	_stroke_blocked = ""
	_first_axis = 0
	_stroke_project = 0 if _erasing() else territory.create_project(TOOL_PLANS[tool])
	if not _uses_shape() and not _uses_line():
		_paint(_brush_cells(_stroke_start))


func _drag() -> void:
	var c := mouse_cell()
	if _uses_line():
		# The first way the mouse leaves the start square decides where the line bends.
		var d := c - _stroke_start
		if d == Vector2i.ZERO:
			_first_axis = 0
		elif _first_axis == 0:
			_first_axis = 1 if absi(d.x) >= absi(d.y) else 2
	elif not _uses_shape():
		_paint(_line_cells(_last_cell, c))
	_last_cell = c


func _finish() -> void:
	if tool == Tool.PASTURE and not _erasing():
		_place_pasture(_shape_rect())
	elif tool == Tool.ZONE and not _erasing():
		_place_zone(_shape_rect())
	elif _uses_line():
		_paint(_path_cells())
	elif _uses_shape():
		_paint(_rect_cells(_shape_rect()))
	if tool == Tool.ROAD and not _erasing() and not _stroke_walls.is_empty():
		_gates_for_road()
	elif not _erasing() and not _stroke_roads.is_empty():
		_gates_across_roads()
	elif _stroke_blocked != "":
		message.emit(Territory.blocked_text(_stroke_blocked, TOOL_PLANS[tool]))
	_stroke_active = false
	if _stroke_project != 0:
		territory.discard_if_empty(_stroke_project)
	territory.prune_projects()  # erasing may have emptied some orders
	if not _stroke_changes.is_empty():
		_undo_stack.append(_stroke_changes)
		if _undo_stack.size() > MAX_UNDO:
			_undo_stack.pop_front()


func _paint(cells: Array[Vector2i]) -> void:
	var changes: Dictionary
	if tool == Tool.DEMOLISH and not _erasing():
		changes = territory.mark_demolish(territory.expand_pieces(cells), _stroke_project)
	elif _erasing():
		changes = territory.paint(territory.expand_pieces(cells), Territory.Plan.NONE)
	else:
		var plan: int = TOOL_PLANS[tool]
		for c in cells:
			_stroke_cells[c] = true
			if not territory.in_bounds(c):
				continue
			if plan == Territory.Plan.ROAD and _is_wall(c):
				_stroke_walls[c] = true
				continue
			if plan in [Territory.Plan.WALL, Territory.Plan.PALISADE] and territory.plans[territory.cell_index(c)] == Territory.Plan.ROAD:
				_stroke_roads[c] = true
				continue
			var reason := territory.why_not(c, plan)
			if _stroke_blocked == "" and Territory.blocked_text(reason, plan) != "":
				_stroke_blocked = reason
		changes = territory.paint(cells, plan, _stroke_project)
	for i in changes:
		if not _stroke_changes.has(i):
			_stroke_changes[i] = changes[i]  # keep the value from before the stroke


# --- Roads through walls ----------------------------------------------------------------
# Where a road crosses a wall, the wall squares it crosses become a gate as wide as
# the road (postern 1, gate 2, large gate 3; wider roads get gates side by side).

func _gates_for_road() -> void:
	var added := 0
	for group in _groups(_stroke_walls):
		var r := _bounds(group)
		var along_x := _wall_runs_along_x(r)
		# Only where the road really goes through: road on both sides of the wall.
		var before := r.position - (Vector2i(0, 1) if along_x else Vector2i(1, 0))
		var after := r.end - Vector2i.ONE + (Vector2i(0, 1) if along_x else Vector2i(1, 0))
		if not (_stroke_side(r, along_x, before) and _stroke_side(r, along_x, after)):
			continue
		var length: int = r.size.x if along_x else r.size.y
		var start := 0
		for chunk in _gate_chunks(length):
			var cells: Array[Vector2i] = []
			for c in _rect_cells(r):
				var k: int = (c.x - r.position.x) if along_x else (c.y - r.position.y)
				if k >= start and k < start + chunk and _is_wall(c):
					cells.append(c)
			start += chunk
			var wooden := territory.plans[territory.cell_index(cells[0])] == Territory.Plan.PALISADE if not cells.is_empty() else false
			var key: String = (["palisade_postern", "palisade_gate", "palisade_large_gate"] if wooden else ["postern", "gate", "large_gate"])[chunk - 1]
			if cells.is_empty() or not territory.can_place(cells, Territory.Plan.GATE):
				continue
			var id := territory.create_piece(key, 0 if along_x else 1)
			var changes := territory.paint(cells, Territory.Plan.GATE, territory.create_project(Territory.Plan.GATE), id)
			for i in changes:
				if not _stroke_changes.has(i):
					_stroke_changes[i] = changes[i]
			added += 1
	if added > 0:
		message.emit("Gate made where the road goes through the wall" if added == 1 else "%d gates made where the road goes through walls" % added)


## A wall or palisade drawn across a road: the road squares under it become a gate as wide
## as the road (wooden in a palisade), turned to follow the wall.
func _gates_across_roads() -> void:
	var wooden := tool == Tool.PALISADE
	var added := 0
	for group in _groups(_stroke_roads):
		var r := _bounds(group)
		# The wall runs the way the stroke continues on either side of the road.
		var along_x := _stroke_cells.has(r.position + Vector2i.LEFT) or _stroke_cells.has(Vector2i(r.end.x, r.position.y))
		if not along_x and not (_stroke_cells.has(r.position + Vector2i.UP) or _stroke_cells.has(Vector2i(r.position.x, r.end.y))):
			along_x = r.size.x >= r.size.y
		var length: int = r.size.x if along_x else r.size.y
		var start := 0
		for chunk in _gate_chunks(length):
			var cells: Array[Vector2i] = []
			for c in group:
				var k: int = (c.x - r.position.x) if along_x else (c.y - r.position.y)
				if k >= start and k < start + chunk:
					cells.append(c)
			start += chunk
			var key: String = (["palisade_postern", "palisade_gate", "palisade_large_gate"] if wooden else ["postern", "gate", "large_gate"])[chunk - 1]
			if cells.is_empty() or not territory.can_place(cells, Territory.Plan.GATE):
				continue
			var id := territory.create_piece(key, 0 if along_x else 1)
			var changes := territory.paint(cells, Territory.Plan.GATE, territory.create_project(Territory.Plan.GATE), id)
			for i in changes:
				if not _stroke_changes.has(i):
					_stroke_changes[i] = changes[i]
			added += 1
	if added > 0:
		message.emit("Gate made where the %s crosses the road" % ("palisade" if wooden else "wall"))


## Whether the stroke has squares on the row (or column) just outside a crossing.
func _stroke_side(r: Rect2i, along_x: bool, at: Vector2i) -> bool:
	var n: int = r.size.x if along_x else r.size.y
	for k in n:
		var c := Vector2i(r.position.x + k, at.y) if along_x else Vector2i(at.x, r.position.y + k)
		if _stroke_cells.has(c):
			return true
	return false


## Which way the wall runs at a crossing: the side with more wall squares beyond it.
func _wall_runs_along_x(r: Rect2i) -> bool:
	var ends_x := 0
	var ends_y := 0
	for y in range(r.position.y, r.end.y):
		ends_x += int(_is_wall(Vector2i(r.position.x - 1, y))) + int(_is_wall(Vector2i(r.end.x, y)))
	for x in range(r.position.x, r.end.x):
		ends_y += int(_is_wall(Vector2i(x, r.position.y - 1))) + int(_is_wall(Vector2i(x, r.end.y)))
	if ends_x != ends_y:
		return ends_x > ends_y
	return r.size.x >= r.size.y


## Gate widths for a crossing this long, at most 3 each.
func _gate_chunks(length: int) -> Array[int]:
	var out: Array[int] = []
	while length > 3:
		var take := 3 if length != 4 else 2
		out.append(take)
		length -= take
	out.append(length)
	return out


func _groups(cells: Dictionary) -> Array:
	var out := []
	var seen := {}
	for start in cells:
		if seen.has(start):
			continue
		var group: Array[Vector2i] = []
		var stack: Array[Vector2i] = [start]
		seen[start] = true
		while not stack.is_empty():
			var c: Vector2i = stack.pop_back()
			group.append(c)
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n: Vector2i = c + d
				if cells.has(n) and not seen.has(n):
					seen[n] = true
					stack.append(n)
		out.append(group)
	return out


# --- Pastures -------------------------------------------------------------------------
# One drag = one pasture rectangle with its barn on the side facing the village. A rectangle
# touching a pasture of the picked animal extends it (any size; a barn only if it is big
# enough for one). Touching a pasture of another animal, it is a new pasture of its own with
# its own barn and fence (pasture squares remember their barn: Territory.pasture_owner).

## Why a pasture can't go here ("" if it can), the barn it brings (maybe none), and the barn
## whose pasture it extends (owner, 0 for a new pasture).
func _pasture_plan(r: Rect2i) -> Dictionary:
	var key := current_blueprint()
	var owner := _joined_barn(r, key)
	var n := Economy.MIN_PASTURE
	var big := r.size.x >= n and r.size.y >= n
	if owner == 0 and not big:
		return {"problem": "A new pasture must be at least %d x %d squares (or touch a %s pasture to make it bigger)" % [n, n, Blueprints.CATALOG[key].animal]}
	for c in _rect_cells(r):
		if territory.is_pasture(c):
			if owner != 0 and territory.pasture_owner(c) == owner:
				continue  # overlapping the pasture it extends is fine
			return {"problem": "That is another pasture (erase it first)"}
		var text := Territory.blocked_text(territory.why_not(c, Territory.Plan.PASTURE), Territory.Plan.PASTURE)
		if text != "":
			return {"problem": text}
	var barn: Array[Vector2i] = []
	if big:
		barn = _barn_spot(r, key)
		if barn.is_empty() and owner == 0:
			return {"problem": "No room for the %s here" % Blueprints.CATALOG[key].name.to_lower()}
	return {"problem": "", "key": key, "barn": barn, "owner": owner, "joins": owner != 0}


## The barn of a touching pasture with the same animals as the picked barn, or 0.
func _joined_barn(r: Rect2i, key: String) -> int:
	var animal: String = Blueprints.CATALOG[key].get("animal", "")
	for c in _touching(r):
		var id := territory.pasture_owner(c)
		if id != 0 and territory.pieces.has(id) and Blueprints.CATALOG.get(territory.pieces[id].preset, {}).get("animal", "") == animal:
			return id
	return 0


func _touches_pasture(r: Rect2i) -> bool:
	return _touching(r).any(func(c): return territory.is_pasture(c))


## The squares of a rectangle and those sharing a side with it (not the corners).
func _touching(r: Rect2i) -> Array[Vector2i]:
	var cells := _rect_cells(r)
	for x in range(r.position.x, r.end.x):
		cells.append(Vector2i(x, r.position.y - 1))
		cells.append(Vector2i(x, r.end.y))
	for y in range(r.position.y, r.end.y):
		cells.append(Vector2i(r.position.x - 1, y))
		cells.append(Vector2i(r.end.x, y))
	return cells


## Where the barn goes: against the inside of the edge facing the manor (or the next
## best edge with room), its long side along the edge.
func _barn_spot(r: Rect2i, key: String) -> Array[Vector2i]:
	var to_manor := Vector2(territory.manor_centre() - r.get_center())
	var sides := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	sides.sort_custom(func(a, b): return Vector2(a).dot(to_manor) > Vector2(b).dot(to_manor))
	for side in sides:
		var rot := 0 if side.y != 0 else 1
		var s := Blueprints.size(key, rot)
		var along: int = r.size.x - s.x if side.y != 0 else r.size.y - s.y  # room to slide along the edge
		for shift in [0, -1, 1, -2, 2, -3, 3]:
			var slide: int = along / 2 + shift
			if slide < 0 or slide > along:
				continue
			var origin: Vector2i
			match side:
				Vector2i.UP: origin = Vector2i(r.position.x + slide, r.position.y)
				Vector2i.DOWN: origin = Vector2i(r.position.x + slide, r.end.y - s.y)
				Vector2i.LEFT: origin = Vector2i(r.position.x, r.position.y + slide)
				_: origin = Vector2i(r.end.x - s.x, r.position.y + slide)
			var cells := Blueprints.cells(key, rot)
			for k in cells.size():
				cells[k] += origin
			if territory.can_place(cells, Territory.Plan.BUILDING, false):  # a barn, inside its pasture
				return cells
	return []


func _place_pasture(r: Rect2i) -> void:
	var plan := _pasture_plan(r)
	if plan.problem != "":
		message.emit(plan.problem)
		return
	var barn: Array[Vector2i] = plan.barn
	var changes := {}
	var owner: int = plan.owner
	if not barn.is_empty():
		var rot := 0 if _bounds(barn).size.x >= _bounds(barn).size.y else 1
		var id := territory.create_piece(plan.key, rot)
		var barn_order := territory.create_project(Territory.Plan.BUILDING)
		territory.get_project(barn_order).name = Blueprints.CATALOG[plan.key].name
		changes = territory.paint(barn, Territory.Plan.BUILDING, barn_order, id)
		if owner == 0:
			owner = id
	var taken := {}
	for c in barn:
		taken[c] = true
	var grass: Array[Vector2i] = []
	for c in _rect_cells(r):
		if not taken.has(c):
			grass.append(c)
	changes.merge(territory.paint(grass, Territory.Plan.PASTURE, _stroke_project, owner))
	for i in changes:
		if not _stroke_changes.has(i):
			_stroke_changes[i] = changes[i]


# --- Zones ----------------------------------------------------------------------------
# Training yards, archery ranges, market squares, stockyards and gardens are dragged out
# as rectangles of any size (at least the zone's "min"); each rectangle is one zone.

## Why this rectangle can't be the chosen zone, or "".
func _zone_problem(r: Rect2i) -> String:
	var key := current_blueprint()
	var piece: Dictionary = Blueprints.CATALOG[key]
	var lo: Vector2i = piece.min
	if mini(r.size.x, r.size.y) < mini(lo.x, lo.y) or maxi(r.size.x, r.size.y) < maxi(lo.x, lo.y):
		return "A %s must be at least %d x %d squares" % [piece.name.to_lower(), lo.x, lo.y]
	var problem := territory.place_problem(_rect_cells(r), Territory.Plan.ZONE)
	if problem != "":
		var text := Territory.blocked_text(problem, Territory.Plan.ZONE)
		return text if text != "" else "Can't make it there"
	return ""


func _zone_info(r: Rect2i) -> String:
	var piece: Dictionary = Blueprints.CATALOG[current_blueprint()]
	var area := r.get_area()
	if piece.has("trains"):
		return "room for %d %s to train at once" % [area / int(piece.per), "archer recruits" if piece.trains == "archery_range" else "recruits"]
	if piece.has("per"):
		return "work for %d gardeners" % (area / int(piece.per))
	if piece.has("storage_per_square"):
		return "stores %d of each good" % (area * int(piece.storage_per_square.goods))
	if piece.get("market", false):
		return "merchants come each season (needs a way to the road off the map)"
	return ""


func _place_zone(r: Rect2i) -> void:
	var problem := _zone_problem(r)
	if problem != "":
		message.emit(problem)
		return
	var key := current_blueprint()
	var id := territory.create_piece(key, 0)
	territory.get_project(_stroke_project).name = Blueprints.CATALOG[key].name
	var changes := territory.paint(_rect_cells(r), Territory.Plan.ZONE, _stroke_project, id)
	for i in changes:
		if not _stroke_changes.has(i):
			_stroke_changes[i] = changes[i]


func _bounds(cells: Array[Vector2i]) -> Rect2i:
	var r := Rect2i(cells[0], Vector2i.ONE)
	for c in cells:
		r = r.expand(c).expand(c + Vector2i.ONE)
	return r


# --- Geometry helpers ---------------------------------------------------------------

func mouse_cell() -> Vector2i:
	var m: Vector2 = rig.mouse_world()  # metres on the 2D map
	return Vector2i(floori(m.x / Territory.CELL_SIZE), floori(m.y / Territory.CELL_SIZE))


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


## The wall / road line: from the start square to the mouse, first along the axis the
## mouse first moved on, then one bend, as thick as the brush.
func _path_cells() -> Array[Vector2i]:
	var end := mouse_cell()
	var corner := Vector2i(end.x, _stroke_start.y) if _first_axis != 2 else Vector2i(_stroke_start.x, end.y)
	var seen := {}
	var cells: Array[Vector2i] = []
	for c in _line_cells(_stroke_start, corner) + _line_cells(corner, end):
		if not seen.has(c):
			seen[c] = true
			cells.append(c)
	return cells


## Length of the wall / road line in squares, and why some of it can't be planned.
func _path_info(cells: Array[Vector2i]) -> String:
	var end := mouse_cell()
	var length := absi(end.x - _stroke_start.x) + absi(end.y - _stroke_start.y) + 1
	var plan: int = TOOL_PLANS[tool]
	var text := "%s: %d squares long (%d m)" % [TOOL_NAMES[tool], length, length * Territory.CELL_SIZE]
	for c in cells:
		if not territory.in_bounds(c):
			continue
		if plan == Territory.Plan.ROAD and _is_wall(c):
			continue  # becomes a gate
		var reason := Territory.blocked_text(territory.why_not(c, plan), plan)
		if reason != "":
			return text + "  -  some squares blocked: " + reason
	return text


func _shape_rect() -> Rect2i:
	var end := mouse_cell()
	if tool in [Tool.FIELD, Tool.PASTURE, Tool.ZONE] and not _erasing() and not Input.is_key_pressed(KEY_SHIFT):
		var lo := Vector2i(mini(_stroke_start.x, end.x), mini(_stroke_start.y, end.y))
		var hi := Vector2i(maxi(_stroke_start.x, end.x), maxi(_stroke_start.y, end.y))
		return Rect2i(lo, hi - lo + Vector2i.ONE)
	# Straight line locked to the longer axis, as thick as the brush.
	if absi(end.x - _stroke_start.x) >= absi(end.y - _stroke_start.y):
		end.y = _stroke_start.y
	else:
		end.x = _stroke_start.x
	return _brush_rect(_stroke_start).merge(_brush_rect(end))


# --- Cursor ---------------------------------------------------------------------------

func _set_hover(cells: Array[Vector2i]) -> void:
	if cells == _hover_cells:
		return
	for c in _hover_cells:
		if territory.in_bounds(c):
			_hover_bytes[territory.cell_index(c)] = 0
	for c in cells:
		if territory.in_bounds(c):
			_hover_bytes[territory.cell_index(c)] = 255
	_hover_cells = cells
	_hover_image.set_data(territory.size, territory.size, false, Image.FORMAT_R8, _hover_bytes)
	_hover_texture.update(_hover_image)


func _process(_delta: float) -> void:
	if overlay == null:
		return
	site_text = ""
	site_quality = -1.0
	overlay.set_shader_parameter("hover_door", Vector3(-1, -1, 0))
	# Soil quality shows on the planning table while planning fields and gardens.
	overlay.set_shader_parameter("show_fertility", tool == Tool.FIELD or (tool == Tool.ZONE and current_blueprint() == "garden"))
	overlay.set_shader_parameter("area_rect", Vector4(-10, -10, -11, -11))
	if not rig.is_flat():
		_set_hover([])
		structure_view.clear_ghost()
		hover_info = ""
		return
	var cs := Territory.CELL_SIZE
	if tool == Tool.SELECT:
		# Hovering a piece outlines it; the selected one stays outlined.
		var id := territory.building_at(mouse_cell())
		var show := id if id != 0 else selected
		var cells: Array[Vector2i] = []
		for c in territory.piece_cells(show):
			cells.append(c)
		_set_hover(cells)
		structure_view.clear_ghost()
		overlay.set_shader_parameter("hover_color", TOOL_COLORS[tool])
		hover_info = "%s  -  click for details" % territory.piece_name(id) if id != 0 else "Click a building to see its details"
		return
	if placing() and not _stroke_active:
		var key := current_blueprint()
		var cells := _piece_cells(mouse_cell())
		var problem := territory.place_problem(cells, TOOL_PLANS[tool], true, key)
		var ok := problem == ""
		var color: Color = TOOL_COLORS[tool] if ok else BLOCKED_COLOR
		if tool == Tool.TOWER:
			# Towers preview in their real shape (round, square or half-round), not as squares.
			_set_hover([])
			structure_view.show_ghost(cells, Blueprints.CATALOG[key].shape, Blueprints.flat_side(rotation), color)
		elif tool == Tool.BUILDING:
			_set_hover(cells)
			structure_view.clear_ghost()
			# Where its door will be: the preview's outline is left open there.
			var door := territory.door_for(cells, key, rotation) if Blueprints.has_door(key) else {}
			if not door.is_empty():
				overlay.set_shader_parameter("hover_door", Vector3(door.door.x, door.door.y, Territory.door_bits(door.side)))
		else:
			_set_hover(cells)
			structure_view.clear_ghost()
		overlay.set_shader_parameter("hover_color", color)
		var s := Blueprints.size(key, rotation)
		hover_info = "%s  %d x %d squares (%d m x %d m)%s" % [Blueprints.CATALOG[key].name, s.x, s.y,
				s.x * cs, s.y * cs, "" if ok else "  -  " + (Territory.blocked_text(problem, TOOL_PLANS[tool]) if Territory.blocked_text(problem, TOOL_PLANS[tool]) != "" else "can't build here")]
		if Blueprints.CATALOG[key].get("shape", "") == "half":
			hover_info += "  -  flat side faces %s" % Blueprints.DIRECTIONS[rotation]
		var need := Blueprints.site_need(key)
		if economy and need != "":
			var centre := mouse_cell()
			site_quality = economy.site_quality(need, centre)
			site_text = "%s nearby: %d%%" % [need.capitalize(), roundi(site_quality * 100.0)]
			hover_info += "  -  " + site_text
			var n := Economy.NEARBY
			overlay.set_shader_parameter("area_rect", Vector4(centre.x - n, centre.y - n, centre.x + n, centre.y + n))
		return
	structure_view.clear_ghost()
	if _stroke_active and _uses_line():
		var path := _path_cells()
		_set_hover(path)
		overlay.set_shader_parameter("hover_color", TOOL_COLORS[tool])
		hover_info = _path_info(path)
		return
	var r := _shape_rect() if _stroke_active and _uses_shape() else _brush_rect(mouse_cell())
	_set_hover(_rect_cells(r))
	overlay.set_shader_parameter("hover_color", TOOL_COLORS[Tool.ERASE if _erasing() else tool])
	hover_info = "%d x %d squares  (%d m x %d m)" % [r.size.x, r.size.y, r.size.x * cs, r.size.y * cs]
	if tool == Tool.PASTURE and _stroke_active and not _erasing():
		_pasture_preview(r)
	if tool == Tool.ZONE and _stroke_active and not _erasing():
		var problem := _zone_problem(r)
		overlay.set_shader_parameter("hover_color", BLOCKED_COLOR if problem != "" else TOOL_COLORS[tool])
		hover_info += "  -  %s: %s" % [Blueprints.CATALOG[current_blueprint()].name, problem if problem != "" else _zone_info(r)]


## While a pasture is dragged out: red if it can't be built, and where its barn will stand.
func _pasture_preview(r: Rect2i) -> void:
	var plan := _pasture_plan(r)
	if plan.problem != "":
		overlay.set_shader_parameter("hover_color", BLOCKED_COLOR)
		hover_info += "  -  " + plan.problem
		return
	var key: String = plan.key
	var animal: String = Blueprints.CATALOG[key].animal
	var info: Dictionary = Catalog.ANIMALS[animal]
	var grass: int = r.get_area() - plan.barn.size()
	if plan.joins:
		hover_info += "  -  makes the %s pasture bigger (+%d squares%s)" % [animal, grass,
				", another %s" % Blueprints.CATALOG[key].name.to_lower() if not plan.barn.is_empty() else ""]
	else:
		hover_info += "  -  new %s pasture, %s" % [animal, Blueprints.CATALOG[key].name.to_lower()]
		hover_info += "  -  room for %d %s" % [mini(info.capacity, grass / info.squares), animal]
	if plan.barn.is_empty():
		structure_view.clear_ghost()
		return
	structure_view.show_ghost(plan.barn, "square", Vector2i.ZERO, Color(0.45, 0.28, 0.12))
