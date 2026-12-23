extends Node3D
## Places thousands of trees on forest squares using MultiMesh (one draw call per tree kind),
## plus ore rocks on iron. When the land changes (trees felled, iron mined out) the
## affected trees and rocks are hidden; where forest grows back, young trees appear.

const PropShader := preload("res://shaders/prop.gdshader")

var territory: Territory
var _trees := {}  # square -> [[multimesh, instance], ...]
var _rocks := {}  # square -> [[multimesh, instance], ...]
var _young := {}  # square -> tree transform, for forest that grew back
var _young_mm: MultiMesh


func build(t: Territory) -> void:
	territory = t
	t.land_changed.connect(_on_land_changed)
	var rng := RandomNumberGenerator.new()
	rng.seed = t.map_seed + 7
	var pines: Array[Transform3D] = []
	var oaks: Array[Transform3D] = []
	var pine_cells: Array[int] = []
	var oak_cells: Array[int] = []
	var cs := Territory.CELL_SIZE
	for y in t.size:
		for x in t.size:
			if t.ground[y * t.size + x] != Territory.Ground.FOREST or rng.randf() > 0.8:
				continue
			if t.deposits[y * t.size + x] != Territory.Deposit.NONE:
				continue  # iron veins break through as rocky clearings, so they can be seen
			var px := (x + rng.randf_range(0.15, 0.85)) * cs
			var pz := (y + rng.randf_range(0.15, 0.85)) * cs
			var s := rng.randf_range(0.75, 1.3)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.85, 1.15), s))
			var xf := Transform3D(b, Vector3(px, t.height_at(px, pz) - 0.2, pz))
			if rng.randf() < 0.6:
				pines.append(xf)
				pine_cells.append(y * t.size + x)
			else:
				oaks.append(xf)
				oak_cells.append(y * t.size + x)
	_index(_trees, _add(_pine_mesh(), pines), pine_cells)
	_index(_trees, _add(_oak_mesh(), oaks), oak_cells)
	var rock_cells: Array[int] = []
	var rocks := _ore_rocks(t, rng, rock_cells)
	_index(_rocks, _add(_ore_mesh(), rocks), rock_cells)
	_young_mm = _add(_oak_mesh(), [])  # (forest saved after growing back already got trees above)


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
	var s := rng.randf_range(0.6, 1.0)
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(px, territory.height_at(px, pz) - 0.2, pz))


func _fill_young() -> void:
	_young_mm.instance_count = _young.size()
	var k := 0
	for i in _young:
		_young_mm.set_instance_transform(k, _young[i])
		k += 1


## Rust-coloured rocks breaking through the ground where there is iron.
func _ore_rocks(t: Territory, rng: RandomNumberGenerator, cells: Array[int]) -> Array[Transform3D]:
	var rocks: Array[Transform3D] = []
	var cs := Territory.CELL_SIZE
	for i in t.deposits.size():
		if t.deposits[i] != Territory.Deposit.IRON or rng.randf() > 0.35:
			continue
		var c := t.cell_of(i)
		var px := (c.x + rng.randf_range(0.2, 0.8)) * cs
		var pz := (c.y + rng.randf_range(0.2, 0.8)) * cs
		var s := rng.randf_range(0.5, 1.1)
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


func _add(mesh: Mesh, transforms: Array[Transform3D]) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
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


func _pine_mesh() -> ArrayMesh:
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
	_add_surface(m, [_trunk()], Color(0.33, 0.24, 0.16))
	_add_surface(m, [[low, Transform3D(Basis(), Vector3(0, 4.2, 0))], [high, Transform3D(Basis(), Vector3(0, 6.3, 0))]], Color(0.16, 0.3, 0.17), 2)
	return m


func _oak_mesh() -> ArrayMesh:
	var crown := SphereMesh.new()
	crown.radius = 2.3
	crown.height = 3.8
	crown.radial_segments = 8
	crown.rings = 4
	var m := ArrayMesh.new()
	_add_surface(m, [_trunk()], Color(0.33, 0.24, 0.16))
	_add_surface(m, [[crown, Transform3D(Basis(), Vector3(0, 4.2, 0))]], Color(0.3, 0.42, 0.16), 1)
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
