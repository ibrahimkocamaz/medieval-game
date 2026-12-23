extends Node3D
## Places thousands of trees on forest squares using MultiMesh, plus ore rocks on iron.
## Trees are our own low-poly shapes (Ibrahim, 25 Dec: the kit trees are too costly to show
## everywhere, and a mix of kit trees near and simple ones far was rejected). Ore rocks are
## Quaternius' Stylized Nature MegaKit rocks (CC0, assets/quaternius_nature) when present.
## The forest is cut into chunks (CHUNK squares a side), one MultiMesh per chunk and model,
## so the GPU skips chunks off screen. KIT_TREES = true brings the kit trees back (near the
## camera only, simple shapes beyond).
## When the land changes (trees felled, iron mined out) the affected trees and rocks are
## hidden; where forest grows back, young trees appear.

const PropShader := preload("res://shaders/prop.gdshader")
const KIT_TREES := false
## Low-poly trees from the Low Poly Medieval Village pack (assets/lowpoly_village), as cheap as
## our own shapes; used when present (else our shapes). [model, scale range]
const LOWPOLY := "res://assets/lowpoly_village/SM_"
const LOWPOLY_BROADLEAF := [["Tree_Oak", Vector2(0.75, 1.05)], ["Tree_Birch", Vector2(0.8, 1.1)], ["Tree_Oak_Large", Vector2(0.55, 0.75)]]
const LOWPOLY_PINES := [["Tree_Pine", Vector2(0.8, 1.15)], ["Tree_Pine_Tall", Vector2(0.6, 0.85)]]
const LOWPOLY_TINT := Color(0.7, 0.75, 0.68)  # the pack's pastel greens, darkened to sit with our land
const NATURE := "res://assets/quaternius_nature/"
const CHUNK := 16
## Share of forest squares with a tree: kit crowns are over 4 m wide, so one tree per few
## squares already closes the canopy (and keeps the GPU cost down).
const KIT_DENSITY := 0.34
const LOD_BIAS := 0.35  # < 1: switch to the simpler versions of the models sooner
const NEAR := 90.0  # metres from the camera to a chunk: kit trees inside, simple shapes beyond
## Colours of the simple far trees, matched to the kit's leaves and bark.
const FAR_LEAVES := Color(0.3, 0.48, 0.17)
const FAR_NEEDLES := Color(0.21, 0.37, 0.15)
const FAR_BARK := Color(0.5, 0.3, 0.22)
const BROADLEAF := ["CommonTree_1", "CommonTree_2", "CommonTree_3"]
const PINES := ["Pine_1", "Pine_2", "Pine_3"]
const BUSH_CHANCE := 0.08  # bushes under the trees on this share of forest squares

var territory: Territory
var _trees := {}  # square -> [[multimesh, instance], ...]
var _rocks := {}  # square -> [[multimesh, instance], ...]
var _young := {}  # square -> tree transform, for forest that grew back
var _young_mm: MultiMesh


func build(t: Territory) -> void:
	territory = t
	t.land_changed.connect(_on_land_changed)
	var kit := ResourceLoader.exists(NATURE + "CommonTree_1.gltf")
	var kit_trees := KIT_TREES and kit
	# The models: [mesh, scale range, simple far mesh or null]. Kit trees are about 7 m tall.
	var kinds: Array = []
	if kit_trees:
		var far_oak := _oak_mesh(FAR_LEAVES, FAR_BARK)
		var far_pine := _pine_mesh(FAR_NEEDLES, FAR_BARK)
		for n in BROADLEAF:
			kinds.append([KitMesh.load_mesh(NATURE + n + ".gltf", {"foliage": 1, "sway": true}), Vector2(0.7, 1.05), far_oak])
		for n in PINES:
			kinds.append([KitMesh.load_mesh(NATURE + n + ".gltf", {"foliage": 2, "sway": true}), Vector2(0.75, 1.1), far_pine])
	elif ResourceLoader.exists(LOWPOLY + "Tree_Oak.glb"):
		for k in LOWPOLY_BROADLEAF + LOWPOLY_PINES:
			var evergreen: bool = k in LOWPOLY_PINES  # all of a pine's leaves stay green in autumn
			kinds.append([KitMesh.load_mesh(LOWPOLY + k[0] + ".glb", {"tint": LOWPOLY_TINT, "foliage": 2 if evergreen else 1}), k[1], null])
	else:
		kinds = [[_oak_mesh(), Vector2(0.75, 1.3), null], [_pine_mesh(), Vector2(0.75, 1.3), null]]
	var bush: Mesh = KitMesh.load_mesh(NATURE + "Bush_Common.gltf", {"foliage": 1, "tint": Color(0.42, 0.6, 0.24), "recolor": true}) if kit_trees else null
	var broadleaf := BROADLEAF.size() if kit_trees else (LOWPOLY_BROADLEAF.size() if kinds.size() > 2 else 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = t.map_seed + 7
	var buckets := {}  # Vector3i(chunk x, chunk y, kind) -> [transforms, squares]
	var cs := Territory.CELL_SIZE
	var density := KIT_DENSITY if kit_trees else 0.8
	for y in t.size:
		for x in t.size:
			if t.ground[y * t.size + x] != Territory.Ground.FOREST or rng.randf() > density:
				continue
			if t.deposits[y * t.size + x] != Territory.Deposit.NONE:
				continue  # iron veins break through as rocky clearings, so they can be seen
			var px := (x + rng.randf_range(0.15, 0.85)) * cs
			var pz := (y + rng.randf_range(0.15, 0.85)) * cs
			# Pines on 60% of squares, broadleaf trees on the rest; the model picked at random.
			var k := rng.randi_range(broadleaf, kinds.size() - 1) if rng.randf() < 0.6 else rng.randi_range(0, broadleaf - 1)
			var s := rng.randf_range(kinds[k][1].x, kinds[k][1].y)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.85, 1.15), s))
			_bucket(buckets, Vector3i(x / CHUNK, y / CHUNK, k), Transform3D(b, Vector3(px, t.height_at(px, pz) - 0.2, pz)), y * t.size + x)
			if bush and rng.randf() < BUSH_CHANCE:
				var bx := (x + rng.randf_range(0.0, 1.0)) * cs
				var bz := (y + rng.randf_range(0.0, 1.0)) * cs
				var bs := rng.randf_range(0.6, 1.1)
				var bb := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(bs, bs, bs))
				_bucket(buckets, Vector3i(x / CHUNK, y / CHUNK, kinds.size()), Transform3D(bb, Vector3(bx, t.height_at(bx, bz) - 0.1, bz)), y * t.size + x)
	for key in buckets:
		if key.z == kinds.size():
			_index(_trees, _add(bush, buckets[key][0], NEAR), buckets[key][1])
			continue
		var far: Mesh = kinds[key.z][2]
		_index(_trees, _add(kinds[key.z][0], buckets[key][0], NEAR if far else 0.0), buckets[key][1])
		if far:
			_index(_trees, _add(far, buckets[key][0], 0.0, NEAR), buckets[key][1])
	var rock_cells: Array[int] = []
	var rocks := _ore_rocks(t, rng, rock_cells, kit)
	var rock_mesh: Mesh = KitMesh.load_mesh(NATURE + "Rock_Medium_1.gltf", {"tint": Color(0.95, 0.6, 0.45)}) if kit else _ore_mesh()
	_index(_rocks, _add(rock_mesh, rocks), rock_cells)
	_young_mm = _add(kinds[0][0] if not kit_trees else kinds[0][2], [])  # (forest saved after growing back already got trees above)


func _bucket(buckets: Dictionary, key: Vector3i, xf: Transform3D, cell: int) -> void:
	if not buckets.has(key):
		buckets[key] = [[] as Array[Transform3D], [] as Array[int]]
	buckets[key][0].append(xf)
	buckets[key][1].append(cell)


func _index(table: Dictionary, mm: MultiMesh, cells: Array[int]) -> void:
	for k in cells.size():
		if not table.has(cells[k]):
			table[cells[k]] = []
		table[cells[k]].append([mm, k])


## Hides trees on squares that are no longer forest, and rocks where the iron is gone.
func _on_land_changed(cells: Array) -> void:
	var gone := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	var young_changed := false
	for i in cells:
		if _trees.has(i) and territory.ground[i] != Territory.Ground.FOREST:
			for entry in _trees[i]:
				entry[0].set_instance_transform(entry[1], gone)
			_trees.erase(i)
		if _rocks.has(i) and territory.deposits[i] == Territory.Deposit.NONE:
			for entry in _rocks[i]:
				entry[0].set_instance_transform(entry[1], gone)
			_rocks.erase(i)
		if territory.ground[i] == Territory.Ground.FOREST and not _trees.has(i):
			_young[i] = _tree_at(i)
			young_changed = true
		elif _young.has(i) and territory.ground[i] != Territory.Ground.FOREST:
			_young.erase(i)
			young_changed = true
	if young_changed:
		_fill_young()


## A tree on square i, always the same for the same square.
func _tree_at(i: int) -> Transform3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = i * 7919 + 13
	var c := territory.cell_of(i)
	var cs := Territory.CELL_SIZE
	var px := (c.x + rng.randf_range(0.2, 0.8)) * cs
	var pz := (c.y + rng.randf_range(0.2, 0.8)) * cs
	var s := rng.randf_range(0.5, 0.8)
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(px, territory.height_at(px, pz) - 0.2, pz))


func _fill_young() -> void:
	_young_mm.instance_count = _young.size()
	var k := 0
	for i in _young:
		_young_mm.set_instance_transform(k, _young[i])
		k += 1


## Rust-coloured rocks breaking through the ground where there is iron.
func _ore_rocks(t: Territory, rng: RandomNumberGenerator, cells: Array[int], kit: bool) -> Array[Transform3D]:
	var rocks: Array[Transform3D] = []
	var cs := Territory.CELL_SIZE
	for i in t.deposits.size():
		if t.deposits[i] != Territory.Deposit.IRON or rng.randf() > 0.35:
			continue
		var c := t.cell_of(i)
		var px := (c.x + rng.randf_range(0.2, 0.8)) * cs
		var pz := (c.y + rng.randf_range(0.2, 0.8)) * cs
		var s := rng.randf_range(0.5, 1.1) * (0.5 if kit else 1.0)  # kit rocks are about 3 m wide
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.3, s * 0.7, s))
		rocks.append(Transform3D(b, Vector3(px, t.height_at(px, pz), pz)))
		cells.append(i)
	return rocks


func _ore_mesh() -> ArrayMesh:
	var rock := SphereMesh.new()
	rock.radius = 0.8
	rock.height = 1.2
	rock.radial_segments = 6
	rock.rings = 3
	var m := ArrayMesh.new()
	_add_surface(m, [[rock, Transform3D()]], Color(0.5, 0.27, 0.16))
	return m


## A MultiMesh of `mesh` at these places; shown only up to `until` metres from the camera
## and from `from` metres on (0 = no limit).
func _add(mesh: Mesh, transforms: Array[Transform3D], until := 0.0, from := 0.0) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.lod_bias = LOD_BIAS
	inst.visibility_range_end = until
	inst.visibility_range_begin = from
	add_child(inst)
	return mm


func _trunk() -> Array:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.16
	trunk.bottom_radius = 0.26
	trunk.height = 2.6
	trunk.radial_segments = 6
	trunk.rings = 1
	return [trunk, Transform3D(Basis(), Vector3(0, 1.3, 0))]


func _pine_mesh(needles := Color(0.16, 0.3, 0.17), bark := Color(0.33, 0.24, 0.16)) -> ArrayMesh:
	var low := CylinderMesh.new()
	low.top_radius = 0.0
	low.bottom_radius = 2.0
	low.height = 4.5
	low.radial_segments = 7
	low.rings = 1
	var high := CylinderMesh.new()
	high.top_radius = 0.0
	high.bottom_radius = 1.4
	high.height = 3.2
	high.radial_segments = 7
	high.rings = 1
	var m := ArrayMesh.new()
	_add_surface(m, [_trunk()], bark)
	_add_surface(m, [[low, Transform3D(Basis(), Vector3(0, 4.2, 0))], [high, Transform3D(Basis(), Vector3(0, 6.3, 0))]], needles, 2)
	return m


func _oak_mesh(leaves := Color(0.3, 0.42, 0.16), bark := Color(0.33, 0.24, 0.16)) -> ArrayMesh:
	var crown := SphereMesh.new()
	crown.radius = 2.3
	crown.height = 3.8
	crown.radial_segments = 8
	crown.rings = 4
	var m := ArrayMesh.new()
	_add_surface(m, [_trunk()], bark)
	_add_surface(m, [[crown, Transform3D(Basis(), Vector3(0, 4.2, 0))]], leaves, 1)
	return m


func _add_surface(m: ArrayMesh, parts: Array, color: Color, foliage := 0) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in parts:
		st.append_from(part[0], 0, part[1])
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
	var mat := ShaderMaterial.new()
	mat.shader = PropShader
	mat.set_shader_parameter("albedo", color)
	mat.set_shader_parameter("foliage", foliage)  # autumn colours / snow (prop shader)
	m.surface_set_material(m.get_surface_count() - 1, mat)
