extends Node3D
## The lord's manor house, the keep of the small castle: two storeys of stone built from the
## village kit's pieces (VillageKit), with a round tower in the kit's stone, capped with the
## kit's tower roof. Without the kit: the old placeholder shapes.

const PropShader := preload("res://shaders/prop.gdshader")
const WallShader := preload("res://shaders/wall.gdshader")
const TOWER_RADIUS := 2.2
const TOWER_HEIGHT := 11.0


func build(t: Territory) -> void:
	if VoxelKit.enabled():
		_build_voxel(t)
		return
	if VillageKit.available():
		_build_kit(t)
		return
	var r := t.manor_rect
	var cs := Territory.CELL_SIZE
	var cx := (r.position.x + r.size.x / 2.0) * cs
	var cz := (r.position.y + r.size.y / 2.0) * cs
	position = Vector3(cx, t.height_at(cx, cz), cz)
	var w := r.size.x * cs - 1.0
	var d := r.size.y * cs - 1.0
	var stone := Color(0.62, 0.58, 0.52)
	_add(_box(Vector3(w, 5.0, d)), stone, Vector3(0, 2.5, 0))
	var roof := PrismMesh.new()
	roof.size = Vector3(d + 0.8, 3.6, w + 0.8)
	_add(roof, Color(0.5, 0.24, 0.16), Vector3(0, 6.8, 0), Basis(Vector3.UP, PI / 2.0))
	_add(_box(Vector3(1.6, 2.6, 0.3)), Color(0.3, 0.2, 0.12), Vector3(0, 1.3, d / 2.0 + 0.1))
	var tower := CylinderMesh.new()
	tower.top_radius = 2.0
	tower.bottom_radius = 2.2
	tower.height = 10.0
	var tower_pos := Vector3(w / 2.0 - 0.5, 5.0, -d / 2.0 + 0.5)
	_add(tower, stone.darkened(0.08), tower_pos)
	var cap := CylinderMesh.new()
	cap.top_radius = 0.0
	cap.bottom_radius = 2.6
	cap.height = 3.5
	_add(cap, Color(0.45, 0.22, 0.15), tower_pos + Vector3(0, 6.75, 0))


func _build_kit(t: Territory) -> void:
	var r := t.manor_rect
	var cs := Territory.CELL_SIZE
	var lo := INF
	var hi := -INF
	for y in range(r.position.y, r.end.y + 1):
		for x in range(r.position.x, r.end.x + 1):
			lo = minf(lo, t.corner_height(x, y))
			hi = maxf(hi, t.corner_height(x, y))
	var door := {"door": Vector2i(r.get_center().x, r.end.y - 1), "side": Vector2i.DOWN}
	VillageKit.build(self, t, 0, [r], door, {"stone": true, "height": 6.0}, Vector2(lo, hi))
	# The round tower at the back corner, rising above the roof.
	var at := Vector3((r.end.x - 1.0) * cs, hi, (r.position.y + 1.0) * cs)
	var tower := CylinderMesh.new()
	tower.top_radius = TOWER_RADIUS
	tower.bottom_radius = TOWER_RADIUS + 0.15
	tower.height = TOWER_HEIGHT
	tower.radial_segments = 20
	var body := MeshInstance3D.new()
	body.mesh = tower
	var mat := ShaderMaterial.new()
	mat.shader = WallShader
	body.material_override = mat
	body.position = at + Vector3(0, TOWER_HEIGHT / 2.0 - 0.3, 0)
	add_child(body)
	var cap: Node3D = VillageKit.scene("Roof_Tower_RoundTiles").instantiate()
	var s := (TOWER_RADIUS + 0.5) / 2.8
	cap.transform = Transform3D(Basis.from_scale(Vector3(s, s, s)), at + Vector3(0, TOWER_HEIGHT - 0.3, 0))
	add_child(cap)


## The voxel look: the pack's wide house as the keep, with its tower at the back corner.
func _build_voxel(t: Territory) -> void:
	var r := t.manor_rect
	var lo := INF
	var hi := -INF
	for y in range(r.position.y, r.end.y + 1):
		for x in range(r.position.x, r.end.x + 1):
			lo = minf(lo, t.corner_height(x, y))
			hi = maxf(hi, t.corner_height(x, y))
	VoxelKit.building(self, t, [r], {"side": Vector2i.DOWN}, Vector2(lo, hi))
	VoxelKit.tower(self, Rect2i(r.end.x - 2, r.position.y - 1, 3, 3), Vector2(lo, hi))


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _add(mesh: Mesh, color: Color, pos: Vector3, basis := Basis()) -> void:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = PropShader
	mat.set_shader_parameter("albedo", color)
	mat.set_shader_parameter("variation", 0.0)
	inst.material_override = mat
	inst.transform = Transform3D(basis, pos)
	add_child(inst)
