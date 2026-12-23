extends Node3D
## Palisades: a row of sharpened stakes along every palisade square, rising as it is
## built; and the wooden gates made where a road crosses one (tall posts and a beam).

const PropShader := preload("res://shaders/prop.gdshader")
const HEIGHT := 3.4
const STAKES := 4  # per square, along the palisade

var territory: Territory
var construction: Construction
var _stakes := MultiMeshInstance3D.new()
var _gates := Node3D.new()
var _dirty := true
var _timer := 0.0


func setup(t: Territory, c: Construction) -> void:
	territory = t
	construction = c
	var stake := CylinderMesh.new()
	stake.top_radius = 0.0
	stake.bottom_radius = 0.2
	stake.height = 0.5
	stake.radial_segments = 6
	stake.rings = 1
	var pole := CylinderMesh.new()
	pole.top_radius = 0.2
	pole.bottom_radius = 0.22
	pole.height = 1.0
	pole.radial_segments = 6
	pole.rings = 1
	# One stake 1 m tall standing on y = 0 (scaled up to the palisade's height): pole and point.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(pole, 0, Transform3D(Basis.from_scale(Vector3(1, 0.88, 1)), Vector3(0, 0.44, 0)))
	st.append_from(stake, 0, Transform3D(Basis.from_scale(Vector3(1, 0.24, 1)), Vector3(0, 0.94, 0)))
	var mesh := st.commit()
	mesh.surface_set_material(0, _material(Color(0.45, 0.33, 0.2)))
	_stakes.multimesh = MultiMesh.new()
	_stakes.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_stakes.multimesh.mesh = mesh
	add_child(_stakes)
	add_child(_gates)
	t.plans_changed.connect(func(): _dirty = true)
	c.wall_sites_changed.connect(func(): _dirty = true)


func _process(delta: float) -> void:
	if territory == null:
		return
	_timer -= delta
	if not _dirty:
		for i in construction.active_sites:
			if territory.plans[i] == Territory.Plan.PALISADE:
				_dirty = true  # rising: redraw a few times a second
				break
	if _dirty and _timer <= 0.0:
		_dirty = false
		_timer = 0.3
		_rebuild()


func _rebuild() -> void:
	var t := territory
	var transforms: Array[Transform3D] = []
	var cs := Territory.CELL_SIZE
	for i in t.plans.size():
		if t.plans[i] != Territory.Plan.PALISADE or t.progress[i] <= 0.0:
			continue
		var c := t.cell_of(i)
		var h := HEIGHT * maxf(t.progress[i], 0.08)
		var along_x := _joins(c + Vector2i.LEFT) or _joins(c + Vector2i.RIGHT)
		var along_z := _joins(c + Vector2i.UP) or _joins(c + Vector2i.DOWN)
		var dirs: Array[Vector2] = []
		if along_x or not along_z:
			dirs.append(Vector2(1, 0))
		if along_z:
			dirs.append(Vector2(0, 1))
		var centre := Vector2(c.x + 0.5, c.y + 0.5) * cs
		for d in dirs:
			for k in STAKES:
				var q := centre + d * ((k + 0.5) / STAKES - 0.5) * cs
				var lean := Basis(Vector3.UP, fmod(q.x * 3.1 + q.y * 1.7, TAU)) * Basis(Vector3.RIGHT, sin(q.x * 7.0 + q.y) * 0.03)
				var s := h * (0.92 + 0.08 * sin(q.x * 13.0 + q.y * 5.0))
				transforms.append(Transform3D(lean.scaled(Vector3(1, s, 1)), Vector3(q.x, t.height_at(q.x, q.y) - 0.2, q.y)))
	_stakes.multimesh.instance_count = transforms.size()
	for k in transforms.size():
		_stakes.multimesh.set_instance_transform(k, transforms[k])
	for child in _gates.get_children():
		child.queue_free()
	for id in t.piece_ids():
		if Blueprints.CATALOG.get(t.preset_of(id), {}).get("wooden", false) and t.is_piece_built(id):
			_gate(t.piece_cells(id))


## Two tall posts at the ends of the opening and a beam across the top.
func _gate(cells: Array) -> void:
	var cs := Territory.CELL_SIZE
	var r := Rect2i(cells[0], Vector2i.ONE)
	for c in cells:
		r = r.expand(c).expand(c + Vector2i.ONE)
	var along_x := _joins_any(r, true)
	var lo := Vector2(r.position) * cs
	var hi := Vector2(r.end) * cs
	var mid := (lo + hi) / 2.0
	# Posts just outside the gate's squares, so the opening is the whole width.
	var ends: Array[Vector2] = [Vector2(lo.x - 0.3, mid.y), Vector2(hi.x + 0.3, mid.y)]
	if not along_x:
		ends = [Vector2(mid.x, lo.y - 0.3), Vector2(mid.x, hi.y + 0.3)]
	var top := territory.height_at(mid.x, mid.y) + HEIGHT + 0.8
	for e in ends:
		var post := CylinderMesh.new()
		post.top_radius = 0.28
		post.bottom_radius = 0.3
		post.height = top - territory.height_at(e.x, e.y) + 0.2
		post.radial_segments = 8
		_add(post, Vector3(e.x, (top + territory.height_at(e.x, e.y)) / 2.0, e.y))
	var beam := BoxMesh.new()
	var span := ends[0].distance_to(ends[1]) + 0.6
	beam.size = Vector3(span, 0.3, 0.35) if along_x else Vector3(0.35, 0.3, span)
	_add(beam, Vector3(mid.x, top - 0.2, mid.y))


func _joins(c: Vector2i) -> bool:
	if not territory.in_bounds(c):
		return false
	return territory.plans[territory.cell_index(c)] in [Territory.Plan.PALISADE, Territory.Plan.GATE, Territory.Plan.TOWER, Territory.Plan.WALL]


## Whether the palisade continues to the left/right of the gate (it then runs along x).
func _joins_any(r: Rect2i, _x: bool) -> bool:
	for y in range(r.position.y, r.end.y):
		if _joins(Vector2i(r.position.x - 1, y)) or _joins(Vector2i(r.end.x, y)):
			return true
	return false


func _add(mesh: Mesh, pos: Vector3) -> void:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = _material(Color(0.38, 0.27, 0.16))
	inst.position = pos
	_gates.add_child(inst)


func _material(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PropShader
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("variation", 0.2)
	return m
