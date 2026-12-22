extends Node3D
# One city model (pieces + occupied) shown through three camera modes.

enum Mode { BLUEPRINT, CITY, WALK }
const SIZE := 40  # tiles per side
const NAMES := {1: "Wall", 2: "Half-round tower", 3: "Building (drag)", 4: "Gate"}
const COLORS := {1: Color(0.6, 0.58, 0.55), 2: Color(0.5, 0.48, 0.46), 3: Color(0.65, 0.45, 0.28), 4: Color(0.35, 0.22, 0.12)}
const COSTS := {1: Vector2i(0, 5), 2: Vector2i(5, 20), 3: Vector2i(4, 1), 4: Vector2i(10, 8)}  # per tile: timber, stone

var pieces: Array[Dictionary] = []
var occupied := {}  # Vector2i -> piece
var timber := 1000
var stone := 1500
var mode: Mode = Mode.BLUEPRINT
var tool := 1
var turn := 0
var drag_start = null
var yaw := 0.6
var pitch := 0.8
var dist := 40.0
var cam := Camera3D.new()
var grid := MeshInstance3D.new()
var ghost := MeshInstance3D.new()
var lord := MeshInstance3D.new()
var hud := Label.new()

func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.7, 0.85)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := _box(Vector3(SIZE, 0.2, SIZE), Color(0.34, 0.5, 0.25))
	ground.position.y = -0.1
	add_child(ground)
	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in SIZE + 1:
		var p := float(i) - SIZE / 2.0
		for v in [Vector3(p, 0.02, -SIZE / 2.0), Vector3(p, 0.02, SIZE / 2.0), Vector3(-SIZE / 2.0, 0.02, p), Vector3(SIZE / 2.0, 0.02, p)]:
			lines.surface_add_vertex(v)
	lines.surface_end()
	grid.mesh = lines
	add_child(grid)
	ghost.mesh = BoxMesh.new()
	ghost.material_override = _mat(Color(1, 1, 1, 0.4))
	add_child(ghost)
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.2
	capsule.height = 1.0
	lord.mesh = capsule
	lord.material_override = _mat(Color(0.7, 0.1, 0.15))
	lord.position = Vector3(0.5, 0.5, 0.5)
	add_child(lord)
	add_child(cam)
	var layer := CanvasLayer.new()
	hud.position = Vector2(12, 8)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 6)
	layer.add_child(hud)
	add_child(layer)

func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _box(size: Vector3, color: Color, pos := Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	n.mesh = mesh
	n.material_override = _mat(color)
	n.position = pos
	return n

func _world(cell: Vector2i) -> Vector3:
	return Vector3(cell.x - SIZE / 2.0 + 0.5, 0, cell.y - SIZE / 2.0 + 0.5)

func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x + SIZE / 2.0), floori(p.z + SIZE / 2.0))

func _inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < SIZE and c.y < SIZE

func _mouse_cell():
	var m := get_viewport().get_mouse_position()
	var hit = Plane(Vector3.UP, 0.0).intersects_ray(cam.project_ray_origin(m), cam.project_ray_normal(m))
	if hit == null or not _inside(_cell(hit)):
		return null
	return _cell(hit)

func _rect(a: Vector2i, b: Vector2i) -> Rect2i:
	var lo := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var hi := Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
	return Rect2i(lo, hi - lo + Vector2i.ONE)

func _place(rect: Rect2i) -> void:
	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			if occupied.has(Vector2i(x, y)) or Vector2i(x, y) == _cell(lord.position):
				return
	var cost: Vector2i = COSTS[tool] * rect.get_area()
	if cost.x > timber or cost.y > stone:
		return
	timber -= cost.x
	stone -= cost.y
	var piece := {"type": tool, "rect": rect, "turn": turn, "node": Node3D.new()}
	pieces.append(piece)
	add_child(piece.node)
	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			occupied[Vector2i(x, y)] = piece
	_redraw()

func _remove(cell: Vector2i) -> void:
	if not occupied.has(cell):
		return
	var piece: Dictionary = occupied[cell]
	var rect: Rect2i = piece.rect
	var refund: Vector2i = COSTS[piece.type] * rect.get_area()
	timber += refund.x
	stone += refund.y
	for c in occupied.keys():
		if is_same(occupied[c], piece):
			occupied.erase(c)
	pieces.erase(piece)
	piece.node.queue_free()
	_redraw()

# Rebuild visuals so walls join their neighbours.
func _redraw() -> void:
	for piece in pieces:
		var node: Node3D = piece.node
		for child in node.get_children():
			child.queue_free()
		var rect: Rect2i = piece.rect
		var type: int = piece.type
		var color: Color = COLORS[type]
		var center := (_world(rect.position) + _world(rect.end - Vector2i.ONE)) / 2.0
		node.position = center
		if type == 1:
			node.add_child(_box(Vector3(0.45, 2.0, 0.45), color, Vector3(0, 1.0, 0)))
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n: Vector2i = rect.position + d
				if occupied.has(n) and occupied[n].type != 3:
					var size := Vector3(0.5, 1.8, 0.35) if d.x != 0 else Vector3(0.35, 1.8, 0.5)
					node.add_child(_box(size, color, Vector3(d.x * 0.25, 0.9, d.y * 0.25)))
		elif type == 2:
			var tower := CSGPolygon3D.new()
			var points := PackedVector2Array()
			for i in 13:
				points.append(Vector2.from_angle(PI * i / 12.0) * 0.5)
			tower.polygon = points
			tower.depth = 3.2
			tower.rotation.x = -PI / 2.0
			tower.position.y = 3.2
			tower.material = _mat(color)
			var pivot := Node3D.new()
			pivot.rotation.y = piece.turn * PI / 2.0
			pivot.add_child(tower)
			pivot.add_child(_box(Vector3(1.0, 3.2, 0.5), color, Vector3(0, 1.6, 0.25)))
			node.add_child(pivot)
		elif type == 3:
			var w := float(rect.size.x) - 0.1
			var d := float(rect.size.y) - 0.1
			node.add_child(_box(Vector3(w, 1.6, d), color, Vector3(0, 0.8, 0)))
			var roof := MeshInstance3D.new()
			var prism := PrismMesh.new()
			prism.size = Vector3(w, 0.9, d)
			roof.mesh = prism
			roof.material_override = _mat(Color(0.55, 0.2, 0.15))
			roof.position.y = 2.05
			node.add_child(roof)
		else:
			var pivot := Node3D.new()
			pivot.rotation.y = piece.turn * PI / 2.0
			for side in [-0.4, 0.4]:
				pivot.add_child(_box(Vector3(0.2, 2.2, 0.5), color, Vector3(side, 1.1, 0)))
			pivot.add_child(_box(Vector3(1.0, 0.4, 0.5), color, Vector3(0, 2.0, 0)))
			node.add_child(pivot)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_4:
			tool = event.keycode - KEY_0
			drag_start = null
		elif event.keycode == KEY_R:
			turn = (turn + 1) % 4
		elif event.keycode == KEY_TAB:
			mode = ((mode + 1) % 3) as Mode
			drag_start = null
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			yaw -= event.relative.x * 0.008
			pitch = clampf(pitch + event.relative.y * 0.008, 0.2, 1.4)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			dist = maxf(8.0, dist - 3.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			dist = minf(70.0, dist + 3.0)
		var c = _mouse_cell()
		if mode == Mode.WALK:
			return
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and c != null:
			_remove(c)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and c != null:
				if tool == 3:
					drag_start = c
				else:
					_place(Rect2i(c, Vector2i.ONE))
			elif not event.pressed and drag_start != null:
				if c != null:
					_place(_rect(drag_start, c))
				drag_start = null

func _walk(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W): dir.y -= 1
	if Input.is_physical_key_pressed(KEY_S): dir.y += 1
	if Input.is_physical_key_pressed(KEY_A): dir.x -= 1
	if Input.is_physical_key_pressed(KEY_D): dir.x += 1
	var move := Vector3(dir.x, 0, dir.y).normalized().rotated(Vector3.UP, yaw) * 3.0 * delta
	# Test each axis separately so the lord slides along walls.
	for step in [Vector3(move.x, 0, 0), Vector3(0, 0, move.z)]:
		var c := _cell(lord.position + step)
		if _inside(c) and (not occupied.has(c) or occupied[c].type == 4):
			lord.position += step

func _process(delta: float) -> void:
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	if mode == Mode.BLUEPRINT:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = dist
		cam.position = Vector3(0, 60, 0)
		cam.rotation = Vector3(-PI / 2.0, 0, 0)
	else:
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		var target := Vector3.ZERO
		var d := dist
		if mode == Mode.WALK:
			_walk(delta)
			target = lord.position + Vector3.UP
			d = 5.0
		cam.position = target + back * d
		cam.look_at(target)
	grid.visible = mode != Mode.WALK
	var c = _mouse_cell()
	ghost.visible = mode != Mode.WALK and c != null
	var dims := ""
	if ghost.visible:
		var rect := _rect(drag_start if drag_start != null else c, c)
		ghost.position = (_world(rect.position) + _world(rect.end - Vector2i.ONE)) / 2.0 + Vector3(0, 0.1, 0)
		ghost.scale = Vector3(rect.size.x, 0.2, rect.size.y)
		var cost: Vector2i = COSTS[tool] * rect.get_area()
		dims = "%d x %d  |  cost: %d timber, %d stone" % [rect.size.x, rect.size.y, cost.x, cost.y]
	hud.text = "%s view  |  Timber %d  Stone %d\nTool: %s (facing %d°)  %s\n1 Wall  2 Tower  3 Building  4 Gate  R Rotate  Tab Change view\nLeft: build  Right: remove  Wheel: zoom  Middle-drag: orbit  WASD: walk" % [["Blueprint", "City", "Lord"][mode], timber, stone, NAMES[tool], turn * 90, dims]
