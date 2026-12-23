class_name VillageKit
extends RefCounted
## Builds buildings from Quaternius' Medieval Village MegaKit (CC0, assets/quaternius_village):
## modular pieces made for a 2 m grid, the same as ours. One wall piece per grid square along
## the outline (the door piece on the door square, windows on some), corner posts, one or two
## storeys, and the kit roof that fits the footprint (stretched to fit where none does).
## Which walls a building gets comes from its look (Blueprints.LOOKS): stone -> uneven brick,
## timber -> timber-framed plaster, otherwise brick below and plaster above.

const PATH := "res://assets/quaternius_village/"
const WallShader := preload("res://shaders/wall.gdshader")
const STOREY := 3.0  # metres per storey in the kit
## Roofs in the kit: width x length in metres (width across the ridge).
const ROOFS := [[4, 4], [4, 6], [4, 8], [6, 4], [6, 6], [6, 8], [6, 10], [6, 12], [6, 14], [8, 8], [8, 10], [8, 12], [8, 14]]
const SIDES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

static var _scenes := {}


static func scene(name: String) -> PackedScene:
	if not _scenes.has(name):
		_scenes[name] = load(PATH + name + ".gltf")
	return _scenes[name]


static func available() -> bool:
	return ResourceLoader.exists(PATH + "Wall_Plaster_Straight.gltf")


## Builds the building on these squares under `parent`. rects: its rectangles (largest
## first), door: Territory.entrance_of, ground: lowest and highest ground. Returns the
## highest point (for the label).
static func build(parent: Node3D, t: Territory, id: int, rects: Array, door: Dictionary, look: Dictionary, ground: Vector2) -> float:
	var cs := Territory.CELL_SIZE
	var storeys := 2 if look.get("height", 3.0) >= 4.5 else 1
	var base := ground.y - 0.02
	var styles := _wall_styles(look, storeys)
	# A stone footing where the ground slopes, so no wall floats.
	if ground.y - ground.x > 0.05:
		for r in rects:
			var foot := BoxMesh.new()
			foot.size = Vector3(r.size.x * cs, ground.y - ground.x + 0.3, r.size.y * cs)
			var mi := MeshInstance3D.new()
			mi.mesh = foot
			mi.material_override = _stone()
			mi.position = Vector3((r.position.x + r.size.x / 2.0) * cs, (ground.x + ground.y) / 2.0 - 0.15, (r.position.y + r.size.y / 2.0) * cs)
			parent.add_child(mi)
	var own := {}
	for r in rects:
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				own[Vector2i(x, y)] = true
	var top := base + storeys * STOREY
	var k := 0
	for c in own:
		for side in SIDES:
			if own.has(c + side):
				continue  # inside the building: no wall
			var edge := Vector2(c.x + 0.5, c.y + 0.5) * cs + Vector2(side) * (cs / 2.0)
			var turn := _facing(side)
			for s in storeys:
				var piece: String = styles[s].wall
				if s == 0 and not door.is_empty() and door.door == c and door.side == side:
					piece = styles[s].door
				elif (k + s) % 2 == 1:
					piece = styles[s].window
				var wall := _put(parent, piece, Vector3(edge.x, base + s * STOREY, edge.y), turn)
				if piece == styles[s].window:
					wall.add_child(scene("Window_Wide_Round1").instantiate())  # the frame and glazing, made to sit in the hole
				if piece == styles[s].door:
					# The door leaf, hung in the doorway (the kit's door walls are open holes).
					var leaf: Node3D = scene("Door_1_Round").instantiate()
					leaf.position = Vector3(-0.53, 0.0, -0.1)
					wall.add_child(leaf)
			k += 1
	# Corner posts where the outline turns.
	for c in own:
		for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			var cx: Vector2i = c + corner
			var around := 0
			for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
				if own.has(cx + d):
					around += 1
			if around == 1 or around == 3:
				for s in storeys:
					_put(parent, styles[s].corner, Vector3(cx.x * cs, base + s * STOREY, cx.y * cs), Basis())
	# A roof on each rectangle.
	for r in rects:
		_roof(parent, r, top)
	return top + minf(rects[0].size.x, rects[0].size.y) * cs * 0.6


## The kit's stone (the wall shader, its textures set by main._stone_from_kit).
static func _stone() -> ShaderMaterial:
	if not _scenes.has("_stone"):
		var m := ShaderMaterial.new()
		m.shader = WallShader
		_scenes["_stone"] = m
	return _scenes["_stone"]


static func _wall_styles(look: Dictionary, storeys: int) -> Array:
	var brick := {"wall": "Wall_UnevenBrick_Straight", "door": "Wall_UnevenBrick_Door_Round", "window": "Wall_UnevenBrick_Window_Wide_Round", "corner": "Corner_Exterior_Brick"}
	var plaster := {"wall": "Wall_Plaster_Straight", "door": "Wall_Plaster_Door_Round", "window": "Wall_Plaster_Window_Wide_Round", "corner": "Corner_Exterior_Wood"}
	if look.get("stone", false):
		return [brick, brick]
	if look.get("timber", false):
		return [plaster, plaster]
	return [brick, plaster]


## Turns a kit piece (its outside facing +z) to face out of this side.
static func _facing(side: Vector2i) -> Basis:
	return Basis(Vector3.UP, atan2(float(side.x), float(side.y)))


static func _roof(parent: Node3D, r: Rect2i, top: float) -> void:
	var cs := Territory.CELL_SIZE
	var w := r.size.x * cs
	var l := r.size.y * cs
	var turned := w > l  # kit roofs run along z: turn them when the building is longer along x
	if turned:
		var tmp := w
		w = l
		l = tmp
	var best: Array = ROOFS[0]
	var best_d := INF
	for size in ROOFS:
		var d := absf(size[0] - w) * 2.0 + absf(size[1] - l)
		if d < best_d:
			best_d = d
			best = size
	var stretch := Vector3(w / best[0], 1.0 if absf(w - best[0]) < 0.01 else w / best[0], l / best[1])
	var basis := Basis(Vector3.UP, PI / 2.0 if turned else 0.0) * Basis.from_scale(stretch)
	var centre := (Vector2(r.position) + Vector2(r.size) / 2.0) * cs
	_put(parent, "Roof_RoundTiles_%dx%d" % [best[0], best[1]], Vector3(centre.x, top, centre.y), basis)


static func _put(parent: Node3D, name: String, pos: Vector3, basis: Basis) -> Node3D:
	var node: Node3D = scene(name).instantiate()
	node.transform = Transform3D(basis, pos)
	parent.add_child(node)
	return node
