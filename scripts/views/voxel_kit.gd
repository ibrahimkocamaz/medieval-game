class_name VoxelKit
extends RefCounted
## The "Voxel" look (Ibrahim 25 Dec: "use medieval voxel assets for village, walls and everything"):
## the Medieval Voxel Assets pack (assets/voxel_medieval; not in git, it came without a licence).
## Switched in the Menu (Look: Classic / Voxel, saved in user://settings.cfg); Classic is the
## Quaternius village kit and our own walls. The pack is small (3 houses, 2 stalls, towers, wall
## pieces, an arch, a gatehouse), so each building takes the house nearest its shape, fitted
## to its footprint (long ones get a row of houses, L and cross shapes one per wing), towers
## and gates are fitted to theirs, and wall runs are lined with wall pieces fitted to their
## length. In the pack, house fronts face -z and the walls' outer faces +z; the models are
## not centred, so each is recentred on its footprint.

const PATH := "res://assets/voxel_medieval/"
const SETTINGS := "user://settings.cfg"
const WALL_PIECE := 6.0  # metres of wall in one wall piece
const WALL_HEIGHT := 4.5

static var _on := -1
static var _cache := {}  # model -> [PackedScene, offset to centre it on the ground, size]


static func available() -> bool:
	return ResourceLoader.exists(PATH + "Houses/House_1.glb")


static func enabled() -> bool:
	if _on < 0:
		var cfg := ConfigFile.new()
		cfg.load(SETTINGS)
		_on = 1 if available() and cfg.get_value("look", "style", "classic") == "voxel" else 0
	return _on == 1


static func set_enabled(on: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("look", "style", "voxel" if on else "classic")
	cfg.save(SETTINGS)
	_on = -1


static func _info(model: String) -> Array:
	if not _cache.has(model):
		var scene: PackedScene = load(PATH + model + ".glb")
		var node: Node3D = scene.instantiate()
		var box := AABB()
		var first := true
		for mi in node.find_children("*", "MeshInstance3D", true, false):
			var xf := Transform3D()
			var n: Node = mi
			while n != node:
				xf = (n as Node3D).transform * xf
				n = n.get_parent()
			box = (xf * mi.mesh.get_aabb()) if first else box.merge(xf * mi.mesh.get_aabb())
			first = false
		node.free()
		_cache[model] = [scene, -Vector3(box.get_center().x, box.position.y, box.get_center().z), box.size]
	return _cache[model]


## The model standing at `pos` (its bottom centre), filling w x d metres (its own width and
## depth, before turning), turned by `turn`. height < 0: scaled like its width and depth.
static func place(parent: Node3D, model: String, pos: Vector3, w: float, d: float, turn: float, height := -1.0) -> Node3D:
	var info := _info(model)
	var size: Vector3 = info[2]
	var sx := w / size.x
	var sz := d / size.z
	var sy := height / size.y if height > 0.0 else (sx + sz) / 2.0
	var holder := Node3D.new()
	holder.transform = Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(Vector3(sx, sy, sz)), pos)
	var node: Node3D = info[0].instantiate()
	node.position = info[1]
	holder.add_child(node)
	parent.add_child(holder)
	return holder


## The height the model reaches when placed filling w x d.
static func top_of(model: String, w: float, d: float) -> float:
	var size: Vector3 = _info(model)[2]
	return size.y * (w / size.x + d / size.z) / 2.0


## A building on these rectangles (largest first), its front towards the door. Returns the
## highest point (for its label).
static func building(parent: Node3D, t: Territory, rects: Array, door: Dictionary, ground: Vector2) -> float:
	var cs := Territory.CELL_SIZE
	var side: Vector2i = door.get("side", Vector2i.DOWN)
	var turn := atan2(-float(side.x), -float(side.y))  # house fronts face -z
	var across := absi(side.x) == 1  # turned a quarter: the model's width runs along z
	var top := ground.y
	for r in rects:
		var wide: float = (r.size.y if across else r.size.x) * cs  # along the front
		var deep: float = (r.size.x if across else r.size.y) * cs
		# A long front gets a row of houses; a long depth, houses one behind the other.
		var along_front := wide >= deep
		var n := maxi(1, roundi(maxf(wide, deep) / minf(wide, deep) / 1.3))
		var w := wide / n if along_front else wide
		var d := deep if along_front else deep / n
		var model := _house_for(w, d)
		var centre := (Vector2(r.position) + Vector2(r.size) / 2.0) * cs
		var step := Vector2(1, 0).rotated(-turn) if along_front else Vector2(0, 1).rotated(-turn)
		var length := w if along_front else d
		for k in n:
			var at := centre + step * (k - (n - 1) / 2.0) * length
			place(parent, model, Vector3(at.x, ground.y - 0.05, at.y), w, d, turn)
		top = maxf(top, ground.y + top_of(model, w, d))
	return top


static func _house_for(w: float, d: float) -> String:
	if w < 5.0 and d < 5.0:
		return "Houses/House_3"  # small and tall
	if d > w * 1.15:
		return "Houses/House_2"  # narrow front, deep
	return "Houses/House_1"  # wide


## A tower on its footprint rectangle (in squares).
static func tower(parent: Node3D, r: Rect2i, ground: Vector2) -> void:
	var cs := Territory.CELL_SIZE
	var centre := (Vector2(r.position) + Vector2(r.size) / 2.0) * cs
	var model := "Towers/Tower_Complex" if mini(r.size.x, r.size.y) >= 3 else "Towers/Tower_Simple"
	place(parent, model, Vector3(centre.x, ground.x - 0.05, centre.y), r.size.x * cs, r.size.y * cs, 0.0)


## A gate: the arch for gates in a wall, the gatehouse with its two towers for a gatehouse.
static func gate(parent: Node3D, r: Rect2i, horizontal: bool, tall: bool, ground: Vector2) -> void:
	var cs := Territory.CELL_SIZE
	var centre := (Vector2(r.position) + Vector2(r.size) / 2.0) * cs
	var length := (r.size.x if horizontal else r.size.y) * cs
	var depth := (r.size.y if horizontal else r.size.x) * cs
	var turn := 0.0 if horizontal else PI / 2.0
	if tall:
		place(parent, "Walls/Wall_Entrance", Vector3(centre.x, ground.x - 0.05, centre.y), length * 2.0, depth + 1.0, turn)
	else:
		place(parent, "Others/Arc", Vector3(centre.x, ground.x - 0.05, centre.y), length + 1.6, depth + 0.4, turn, WALL_HEIGHT + 0.5)


## Wall pieces along every straight run of finished wall squares (`cells`: square -> true).
## The outer face looks away from `inside` (the manor).
static func walls(parent: Node3D, t: Territory, cells: Dictionary, inside: Vector2i) -> void:
	var cs := Territory.CELL_SIZE
	var done_h := {}
	var done_v := {}
	for c in cells:
		var h: bool = cells.has(c + Vector2i.LEFT) or cells.has(c + Vector2i.RIGHT) or not (cells.has(c + Vector2i.UP) or cells.has(c + Vector2i.DOWN))
		var v: bool = cells.has(c + Vector2i.UP) or cells.has(c + Vector2i.DOWN)
		if h and not done_h.has(c):
			var a: Vector2i = c
			while cells.has(a + Vector2i.LEFT):
				a += Vector2i.LEFT
			var b: Vector2i = a
			while cells.has(b + Vector2i.RIGHT):
				b += Vector2i.RIGHT
			for x in range(a.x, b.x + 1):
				done_h[Vector2i(x, a.y)] = true
			_run(parent, t, a, b, true, a.y > inside.y)
		if v and not done_v.has(c):
			var a: Vector2i = c
			while cells.has(a + Vector2i.UP):
				a += Vector2i.UP
			var b: Vector2i = a
			while cells.has(b + Vector2i.DOWN):
				b += Vector2i.DOWN
			for y in range(a.y, b.y + 1):
				done_v[Vector2i(a.x, y)] = true
			_run(parent, t, a, b, false, a.x > inside.x)


static func _run(parent: Node3D, t: Territory, a: Vector2i, b: Vector2i, horizontal: bool, outward_positive: bool) -> void:
	var cs := Territory.CELL_SIZE
	var squares := (b.x - a.x if horizontal else b.y - a.y) + 1
	var length := squares * cs
	var n := maxi(1, roundi(length / WALL_PIECE))
	var piece := length / n
	# The outer face (+z in the pack) towards the outside.
	var turn := (0.0 if outward_positive else PI) if horizontal else (PI / 2.0 if outward_positive else -PI / 2.0)
	var start := Vector2(a) * cs
	for k in n:
		var along := (k + 0.5) * piece
		var at := start + (Vector2(along, cs / 2.0) if horizontal else Vector2(cs / 2.0, along))
		var lo := INF
		for s in range(int((along - piece / 2.0) / cs), int(ceil((along + piece / 2.0) / cs))):
			var c := a + (Vector2i(s, 0) if horizontal else Vector2i(0, s))
			lo = minf(lo, t.lowest_corner(c))
		var model := "Walls/Wall_Simple_Windows" if k % 3 == 1 else "Walls/Wall_Simple"
		place(parent, model, Vector3(at.x, lo - 0.05, at.y), piece, cs, turn, WALL_HEIGHT)


## A market stall.
static func stall(parent: Node3D, pos: Vector3, k: int) -> void:
	var model := "Shops/Shop_Simple" if k % 2 == 0 else "Shops/Shop_Closed"
	var size: Vector3 = _info(model)[2]
	place(parent, model, pos, size.x * 1.1, size.z * 1.1, 0.0)
