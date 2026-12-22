extends Node3D
## Stone walls rising out of the ground as they are built, with wooden scaffolding
## around squares that are still under construction and battlements once finished.
## Gates, towers and buildings also rise as plain blocks here while under construction;
## once finished, StructureView draws their real shape.

const WallShader := preload("res://shaders/wall.gdshader")
const WALL_HEIGHT := 5.0
const SCAFFOLD_COLOR := Color(0.55, 0.42, 0.27)

var territory: Territory
var construction: Construction
var _walls := MultiMeshInstance3D.new()
var _merlons := MultiMeshInstance3D.new()
var _scaffolds := MultiMeshInstance3D.new()
var _index := {}  # square -> wall instance number, for quick height updates
var _dirty := true


func setup(t: Territory, c: Construction) -> void:
	territory = t
	construction = c
	var wall_mat := ShaderMaterial.new()
	wall_mat.shader = WallShader
	var block := BoxMesh.new()  # 1 m cube, scaled per square
	block.material = wall_mat
	_walls.multimesh = _new_multimesh(block)
	var merlon := BoxMesh.new()
	merlon.size = Vector3(1.0, 0.9, 1.0)
	merlon.material = wall_mat
	_merlons.multimesh = _new_multimesh(merlon)
	_scaffolds.multimesh = _new_multimesh(_scaffold_mesh())
	for n in [_walls, _merlons, _scaffolds]:
		add_child(n)
	c.wall_sites_changed.connect(func(): _dirty = true)
	t.plans_changed.connect(func(): _dirty = true)


func _new_multimesh(mesh: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	return mm


func _process(_delta: float) -> void:
	if territory == null:
		return
	if _dirty:
		_rebuild()
		_dirty = false
	else:
		# Only squares being worked on change height; update just those.
		for i in construction.active_sites:
			if _index.has(i):
				_walls.multimesh.set_instance_transform(_index[i], _wall_transform(i))


func _wall_transform(i: int) -> Transform3D:
	var c := territory.cell_of(i)
	var centre := territory.cell_center(c)
	var bottom := territory.lowest_corner(c) - 0.3
	var top := centre.y + maxf(territory.progress[i], 0.04) * WALL_HEIGHT
	var cs := Territory.CELL_SIZE
	return Transform3D(Basis.from_scale(Vector3(cs, top - bottom, cs)), Vector3(centre.x, (top + bottom) / 2.0, centre.z))


func _rebuild() -> void:
	var walls: Array[Transform3D] = []
	var merlons: Array[Transform3D] = []
	var scaffolds: Array[Transform3D] = []
	_index.clear()
	var t := territory
	for i in t.plans.size():
		var p := t.plans[i]
		if t.progress[i] <= 0.0 or not p in Construction.STRUCTURE_PLANS:
			continue
		if p != Territory.Plan.WALL and t.is_built(i):
			continue  # finished gates, towers and buildings: StructureView
		_index[i] = walls.size()
		walls.append(_wall_transform(i))
		var c := t.cell_of(i)
		var centre := t.cell_center(c)
		if t.is_built(i):
			if (c.x + c.y) % 2 == 0:
				merlons.append(Transform3D(Basis(), centre + Vector3(0, WALL_HEIGHT + 0.45, 0)))
		else:
			scaffolds.append(Transform3D(Basis(), Vector3(centre.x, t.lowest_corner(c), centre.z)))
	_fill(_walls.multimesh, walls)
	_fill(_merlons.multimesh, merlons)
	_fill(_scaffolds.multimesh, scaffolds)


func _fill(mm: MultiMesh, transforms: Array[Transform3D]) -> void:
	mm.instance_count = transforms.size()
	for k in transforms.size():
		mm.set_instance_transform(k, transforms[k])


## Four poles and two rings of planks around a 2 m square.
func _scaffold_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := WALL_HEIGHT + 1.0
	var pole := BoxMesh.new()
	pole.size = Vector3(0.12, h, 0.12)
	for sx in [-1.15, 1.15]:
		for sz in [-1.15, 1.15]:
			st.append_from(pole, 0, Transform3D(Basis(), Vector3(sx, h / 2.0, sz)))
	for y in [2.0, 4.2]:
		for side in [-1.15, 1.15]:
			var plank_x := BoxMesh.new()
			plank_x.size = Vector3(2.4, 0.08, 0.3)
			st.append_from(plank_x, 0, Transform3D(Basis(), Vector3(0, y, side)))
			var plank_z := BoxMesh.new()
			plank_z.size = Vector3(0.3, 0.08, 2.4)
			st.append_from(plank_z, 0, Transform3D(Basis(), Vector3(side, y, 0)))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
	var mat := StandardMaterial3D.new()
	mat.albedo_color = SCAFFOLD_COLOR
	mesh.surface_set_material(0, mat)
	return mesh
