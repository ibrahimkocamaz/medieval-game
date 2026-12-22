extends MultiMeshInstance3D
## Simple worker figures standing at the squares being built, bobbing as they work.
## (Placeholder: real walking, carrying workers come later.)

const PropShader := preload("res://shaders/prop.gdshader")
const SPOTS := [Vector2(-1.3, -0.6), Vector2(1.3, 0.5), Vector2(-0.5, 1.3), Vector2(0.6, -1.3)]

var territory: Territory
var construction: Construction
var _time := 0.0


func setup(t: Territory, c: Construction) -> void:
	territory = t
	construction = c
	var body := CapsuleMesh.new()
	body.radius = 0.25
	body.height = 1.6
	var mat := ShaderMaterial.new()
	mat.shader = PropShader
	mat.set_shader_parameter("albedo", Color(0.55, 0.4, 0.3))
	mat.set_shader_parameter("variation", 0.8)
	body.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = body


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
			var bob := absf(sin(_time * 5.0 + i * 1.7 + k * 2.1)) * 0.15
			transforms.append(Transform3D(Basis(), Vector3(x, territory.height_at(x, z) + 0.8 + bob, z)))
	multimesh.instance_count = transforms.size()
	for k in transforms.size():
		multimesh.set_instance_transform(k, transforms[k])
