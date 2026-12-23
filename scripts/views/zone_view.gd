extends Node3D
## The things standing on finished zones: wooden posts and a weapon rack on a training
## yard, straw targets on an archery range, stalls on a market square, piles of timber
## and stone on a stockyard, a low fence and a scarecrow round a garden.
## (The ground of a zone is drawn by the terrain shader; its label by StructureView.)
## With the Low Poly Medieval Village pack (assets/lowpoly_village) these are its models:
## weapon rack and armour stands, archery targets, market stalls, woodpiles, crates, barrels
## and sacks, cabbage and pumpkin beds and a scarecrow; else simple shapes.

const PropShader := preload("res://shaders/prop.gdshader")
const WOOD := Color(0.42, 0.29, 0.17)
const KIT := "res://assets/lowpoly_village/SM_"
const STALLS := ["Market_Stall_Fruit", "Market_Stall_Cloth", "Market_Stall_Bread"]
const STOCK := ["Woodpile", "Crate_Stack", "Barrel_Stack", "Sack_Pile", "Woodpile", "Crate"]

var territory: Territory
var _dirty := true
var _materials := {}
var _kit := false


func setup(t: Territory, c: Construction) -> void:
	territory = t
	_kit = ResourceLoader.exists(KIT + "Archery_Target.glb")
	t.plans_changed.connect(func(): _dirty = true)
	c.wall_sites_changed.connect(func(): _dirty = true)


func _process(_delta: float) -> void:
	if territory != null and _dirty:
		_dirty = false
		_rebuild()


func _rebuild() -> void:
	for child in get_children():
		child.queue_free()
	var t := territory
	for id in t.piece_ids():
		var cells: Array = t.piece_cells(id)
		if t.plans[t.cell_index(cells[0])] != Territory.Plan.ZONE or not t.is_piece_built(id):
			continue
		var r := Rect2i(cells[0], Vector2i.ONE)
		for c in cells:
			r = r.expand(c).expand(c + Vector2i.ONE)
		match t.preset_of(id):
			"training_yard": _training_yard(r)
			"archery_range": _archery_range(r)
			"market_square": _market(r)
			"stockyard": _stockyard(r)
			"garden": _garden(r)


func _training_yard(r: Rect2i) -> void:
	_rail(r, 0.9)
	var rng := _rng(r)
	if _kit:
		for k in maxi(2, r.get_area() / 12):  # armour stands to strike at
			_model("Armor_Stand", _spot(r, rng, 1), rng.randf() * TAU)
		_model("Weapon_Rack", _spot(r, rng, 1), rng.randf() * TAU)
		return
	for k in maxi(2, r.get_area() / 12):
		var p := _spot(r, rng, 1)
		_add(_cylinder(0.14, 1.8), WOOD, p + Vector3(0, 0.9, 0))  # a pell to strike at
	var rack := _spot(r, rng, 1)
	_add(_box(Vector3(1.6, 0.1, 0.1)), WOOD, rack + Vector3(0, 1.2, 0))
	for k in 4:
		_add(_box(Vector3(0.05, 2.0, 0.05)), Color(0.55, 0.45, 0.35), rack + Vector3(-0.6 + k * 0.4, 1.0, 0.05), Basis(Vector3.RIGHT, 0.15))


func _archery_range(r: Rect2i) -> void:
	var along_x := r.size.x >= r.size.y
	var length := (r.size.x if along_x else r.size.y)
	var across := (r.size.y if along_x else r.size.x)
	for k in maxi(1, across / 2):
		var a := r.position + (Vector2i(length - 1, k * 2 + across % 2) if along_x else Vector2i(k * 2 + across % 2, length - 1))
		var p := territory.cell_center(a)
		if _kit:
			# The target faces back down the range, towards the shooting line.
			_model("Archery_Target", Vector3(p.x, territory.height_at(p.x, p.z), p.z), PI / 2.0 if along_x else PI)
			continue
		var face := Basis(Vector3.UP, PI / 2.0 if along_x else 0.0) * Basis(Vector3.RIGHT, PI / 2.0)
		_add(_cylinder(0.65, 0.35), Color(0.8, 0.7, 0.4), p + Vector3(0, 1.0, 0), face)  # straw butt
		_add(_cylinder(0.25, 0.37), Color(0.7, 0.15, 0.1), p + Vector3(0, 1.0, 0), face)  # the mark
		_add(_box(Vector3(0.1, 1.0, 0.1)), WOOD, p + Vector3(0, 0.4, 0))
	# The line the archers shoot from.
	var start := territory.cell_center(r.position)
	var end := territory.cell_center(r.position + (Vector2i(0, across - 1) if along_x else Vector2i(across - 1, 0)))
	var mid := (start + end) / 2.0
	var span := start.distance_to(end) + 2.0
	_add(_box(Vector3(span if not along_x else 0.1, 0.1, span if along_x else 0.1)), WOOD, mid + Vector3(0, 0.5, 0))


func _market(r: Rect2i) -> void:
	var colours := [Color(0.7, 0.2, 0.15), Color(0.25, 0.4, 0.6), Color(0.8, 0.7, 0.4), Color(0.35, 0.5, 0.25)]
	var k := 0
	for y in range(r.position.y + 1, r.end.y - 1, 3):
		for x in range(r.position.x + 1, r.end.x - 1, 3):
			var p := territory.cell_center(Vector2i(x, y))
			if VoxelKit.enabled():
				VoxelKit.stall(self, Vector3(p.x, territory.height_at(p.x, p.z), p.z), k)
				k += 1
				continue
			if _kit:
				_model(STALLS[k % STALLS.size()], Vector3(p.x, territory.height_at(p.x, p.z), p.z), 0.0)
				k += 1
				continue
			_add(_box(Vector3(1.8, 0.8, 1.0)), WOOD, p + Vector3(0, 0.4, 0))  # the counter
			for corner in [Vector3(-0.85, 0, -0.45), Vector3(0.85, 0, -0.45), Vector3(-0.85, 0, 0.45), Vector3(0.85, 0, 0.45)]:
				_add(_box(Vector3(0.07, 2.0, 0.07)), WOOD, p + corner + Vector3(0, 1.0, 0))
			_add(_box(Vector3(2.1, 0.08, 1.4)), colours[k % colours.size()], p + Vector3(0, 2.05, 0), Basis(Vector3.RIGHT, 0.12))
			_add(_box(Vector3(0.4, 0.3, 0.4)), Color(0.6, 0.5, 0.3), p + Vector3(-0.4, 0.95, 0))  # goods
			k += 1


func _stockyard(r: Rect2i) -> void:
	var rng := _rng(r)
	for k in maxi(1, r.get_area() / 6):
		var p := _spot(r, rng, 0)
		if _kit:
			_model(STOCK[k % STOCK.size()], p, rng.randf_range(-0.3, 0.3) + (PI / 2.0 if rng.randf() < 0.5 else 0.0))
			continue
		if rng.randf() < 0.5:
			for n in 5:  # a stack of logs
				var log := Vector3((n % 3) * 0.32 - 0.32 + (0.16 if n >= 3 else 0.0), 0.16 + (0.28 if n >= 3 else 0.0), 0)
				_add(_cylinder(0.15, 1.8), Color(0.45, 0.32, 0.2), p + log, Basis(Vector3.RIGHT, PI / 2.0))
		else:
			for n in 3:  # stone blocks
				_add(_box(Vector3(0.6, 0.4, 0.5)), Color(0.58, 0.56, 0.52), p + Vector3(n * 0.65 - 0.65, 0.2, 0))


func _garden(r: Rect2i) -> void:
	_rail(r, 0.6)
	var p := territory.cell_center(r.position + r.size / 2)
	if _kit:
		# Beds of cabbages and pumpkins on every square, the scarecrow in the middle.
		var middle := r.position + r.size / 2
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				if Vector2i(x, y) == middle:
					continue
				var q := territory.cell_center(Vector2i(x, y))
				_model("Crop_Cabbage" if (x + y) % 3 != 0 else "Crop_Pumpkin", Vector3(q.x, territory.height_at(q.x, q.z) - 0.03, q.z), 0.0)
		_model("Scarecrow", Vector3(p.x, territory.height_at(p.x, p.z), p.z), 0.4)
		return
	_add(_box(Vector3(0.08, 1.8, 0.08)), WOOD, p + Vector3(0, 0.9, 0))  # scarecrow
	_add(_box(Vector3(1.2, 0.08, 0.08)), WOOD, p + Vector3(0, 1.4, 0))
	_add(_box(Vector3(0.5, 0.6, 0.25)), Color(0.55, 0.45, 0.3), p + Vector3(0, 1.3, 0))
	_add(_cylinder(0.3, 0.12), Color(0.74, 0.64, 0.38), p + Vector3(0, 1.9, 0))


## A low wooden rail with posts round the zone's edge.
func _rail(r: Rect2i, height: float) -> void:
	var cs := Territory.CELL_SIZE
	var lo := Vector2(r.position) * cs + Vector2(0.15, 0.15)
	var hi := Vector2(r.end) * cs - Vector2(0.15, 0.15)
	var corners := [lo, Vector2(hi.x, lo.y), hi, Vector2(lo.x, hi.y)]
	for k in 4:
		var a: Vector2 = corners[k]
		var b: Vector2 = corners[(k + 1) % 4]
		var n := maxi(1, int(a.distance_to(b) / 2.0))
		for s in n + 1:
			var q := a.lerp(b, float(s) / n)
			_add(_box(Vector3(0.1, height, 0.1)), WOOD, Vector3(q.x, territory.height_at(q.x, q.y) + height / 2.0, q.y))
		var mid := (a + b) / 2.0
		var length := a.distance_to(b)
		var y := territory.height_at(mid.x, mid.y) + height * 0.8
		_add(_box(Vector3(length, 0.06, 0.06)), WOOD, Vector3(mid.x, y, mid.y), Basis(Vector3.UP, -atan2(b.y - a.y, b.x - a.x)))


## A model of the pack standing at `pos`, turned by `turn` radians.
func _model(name: String, pos: Vector3, turn: float) -> void:
	var inst := MeshInstance3D.new()
	inst.mesh = KitMesh.load_mesh(KIT + name + ".glb")
	inst.transform = Transform3D(Basis(Vector3.UP, turn), pos)
	add_child(inst)


func _rng(r: Rect2i) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = r.position.x * 4099 + r.position.y * 131 + r.size.x
	return rng


## A random point on the zone, keeping `margin` squares from its edge.
func _spot(r: Rect2i, rng: RandomNumberGenerator, margin: int) -> Vector3:
	var cs := Territory.CELL_SIZE
	var x := rng.randf_range(r.position.x + margin + 0.3, r.end.x - margin - 0.3) * cs
	var z := rng.randf_range(r.position.y + margin + 0.3, r.end.y - margin - 0.3) * cs
	return Vector3(x, territory.height_at(x, z), z)


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _cylinder(radius: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 10
	c.rings = 1
	return c


func _add(mesh: Mesh, color: Color, pos: Vector3, basis := Basis()) -> void:
	var key := str(color)
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = PropShader
		m.set_shader_parameter("albedo", color)
		m.set_shader_parameter("variation", 0.1)
		_materials[key] = m
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = _materials[key]
	inst.transform = Transform3D(basis, pos)
	add_child(inst)
