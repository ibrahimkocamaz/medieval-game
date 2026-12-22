extends Node3D
## Places thousands of trees on forest squares using MultiMesh (one draw call per tree kind).

const PropShader := preload("res://shaders/prop.gdshader")


func build(t: Territory) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = t.map_seed + 7
	var pines: Array[Transform3D] = []
	var oaks: Array[Transform3D] = []
	var cs := Territory.CELL_SIZE
	for y in t.size:
		for x in t.size:
			if t.ground[y * t.size + x] != Territory.Ground.FOREST or rng.randf() > 0.8:
				continue
			var px := (x + rng.randf_range(0.15, 0.85)) * cs
			var pz := (y + rng.randf_range(0.15, 0.85)) * cs
			var s := rng.randf_range(0.75, 1.3)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.85, 1.15), s))
			var xf := Transform3D(b, Vector3(px, t.height_at(px, pz) - 0.2, pz))
			if rng.randf() < 0.6:
				pines.append(xf)
			else:
				oaks.append(xf)
	_add(_pine_mesh(), pines)
	_add(_oak_mesh(), oaks)


func _add(mesh: Mesh, transforms: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	add_child(inst)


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
	_add_surface(m, [[low, Transform3D(Basis(), Vector3(0, 4.2, 0))], [high, Transform3D(Basis(), Vector3(0, 6.3, 0))]], Color(0.16, 0.3, 0.17))
	return m


func _oak_mesh() -> ArrayMesh:
	var crown := SphereMesh.new()
	crown.radius = 2.3
	crown.height = 3.8
	crown.radial_segments = 8
	crown.rings = 4
	var m := ArrayMesh.new()
	_add_surface(m, [_trunk()], Color(0.33, 0.24, 0.16))
	_add_surface(m, [[crown, Transform3D(Basis(), Vector3(0, 4.2, 0))]], Color(0.3, 0.42, 0.16))
	return m


func _add_surface(m: ArrayMesh, parts: Array, color: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in parts:
		st.append_from(part[0], 0, part[1])
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
	var mat := ShaderMaterial.new()
	mat.shader = PropShader
	mat.set_shader_parameter("albedo", color)
	m.surface_set_material(m.get_surface_count() - 1, mat)
