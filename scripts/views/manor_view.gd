extends Node3D
## The lord's manor house at the heart of the territory (placeholder shapes for now).

const PropShader := preload("res://shaders/prop.gdshader")


func build(t: Territory) -> void:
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
