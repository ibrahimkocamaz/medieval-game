extends MultiMeshInstance3D
## Simple people working at the squares being built, bending as they dig, plough or lay stone.
## (Placeholder: real walking, carrying workers come later.)

const PropShader := preload("res://shaders/prop.gdshader")
const SPOTS := [Vector2(-0.9, -0.7), Vector2(0.8, 0.5), Vector2(-0.4, 1.0), Vector2(0.7, -1.0)]

var territory: Territory
var construction: Construction
var _time := 0.0


func setup(t: Territory, c: Construction) -> void:
	territory = t
	construction = c
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _person_mesh()


## A person about 1.7 m tall standing on y = 0, facing -Z: legs, tunic, head, hat and a hoe.
func _person_mesh() -> ArrayMesh:
	var legs := BoxMesh.new()
	legs.size = Vector3(0.28, 0.5, 0.16)
	var tunic := CylinderMesh.new()
	tunic.top_radius = 0.17
	tunic.bottom_radius = 0.3
	tunic.height = 0.95
	tunic.radial_segments = 8
	tunic.rings = 1
	var head := SphereMesh.new()
	head.radius = 0.13
	head.height = 0.26
	head.radial_segments = 8
	head.rings = 4
	var hat := CylinderMesh.new()
	hat.top_radius = 0.06
	hat.bottom_radius = 0.24
	hat.height = 0.12
	hat.radial_segments = 8
	hat.rings = 1
	var hoe := BoxMesh.new()
	hoe.size = Vector3(0.05, 0.05, 1.5)
	var m := ArrayMesh.new()
	_add_part(m, legs, Transform3D(Basis(), Vector3(0, 0.25, 0)), Color(0.22, 0.18, 0.15), 0.2)
	_add_part(m, tunic, Transform3D(Basis(), Vector3(0, 0.95, 0)), Color.WHITE, 0.3, true)
	_add_part(m, head, Transform3D(Basis(), Vector3(0, 1.55, 0)), Color(0.78, 0.6, 0.47), 0.15)
	_add_part(m, hat, Transform3D(Basis(), Vector3(0, 1.69, 0)), Color(0.74, 0.64, 0.38), 0.3)
	_add_part(m, hoe, Transform3D(Basis(Vector3.RIGHT, 0.7), Vector3(0.22, 0.75, -0.45)), Color(0.42, 0.3, 0.18), 0.1)
	return m


func _add_part(m: ArrayMesh, mesh: Mesh, xform: Transform3D, color: Color, variation: float, clothing := false) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(mesh, 0, xform)
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
	var mat := ShaderMaterial.new()
	mat.shader = PropShader
	mat.set_shader_parameter("albedo", color)
	mat.set_shader_parameter("variation", variation)
	mat.set_shader_parameter("clothing", clothing)  # a different tunic colour per person
	m.surface_set_material(m.get_surface_count() - 1, mat)


func _process(delta: float) -> void:
	if construction == null:
		return
	_time += delta
	var transforms: Array[Transform3D] = []
	for s in construction.active_sites.size():
		var i: int = construction.active_sites[s]
		var centre := territory.cell_center(territory.cell_of(i))
		for k in mini(construction.active_crews[s], SPOTS.size()):
			var spot: Vector2 = SPOTS[k]
			var x := centre.x + spot.x
			var z := centre.z + spot.y
			var seed := float(i * 4 + k)
			# Face a fixed random direction and bend forward and back as if working.
			var facing := Basis(Vector3.UP, fmod(seed * 2.399, TAU))
			var bend := Basis(Vector3.RIGHT, -0.4 * (0.5 + 0.5 * sin(_time * 3.0 + seed * 1.7)))
			transforms.append(Transform3D(facing * bend, Vector3(x, territory.height_at(x, z), z)))
	multimesh.instance_count = transforms.size()
	for k in transforms.size():
		multimesh.set_instance_transform(k, transforms[k])
