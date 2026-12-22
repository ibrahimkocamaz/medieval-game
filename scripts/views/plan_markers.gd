extends MultiMeshInstance3D
## In the 3D view, planned walls are marked by wooden stakes in the ground,
## the way a real builder would peg out a wall before work starts.
## Stakes disappear once work on that square begins.

var territory: Territory


func setup(t: Territory) -> void:
	territory = t
	var stake := BoxMesh.new()
	stake.size = Vector3(0.12, 1.3, 0.12)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.47, 0.3)
	stake.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = stake
	rebuild()


func rebuild() -> void:
	var transforms: Array[Transform3D] = []
	for i in territory.plans.size():
		if not territory.plans[i] in Construction.STRUCTURE_PLANS or territory.progress[i] > 0.0:
			continue
		var c := Vector2i(i % territory.size, i / territory.size)
		var p := territory.cell_center(c)
		var tilt := Basis(Vector3(1, 0, 1).normalized(), sin(i * 12.9898) * 0.08)
		transforms.append(Transform3D(tilt, p + Vector3(0, 0.5, 0)))
	multimesh.instance_count = transforms.size()
	for k in transforms.size():
		multimesh.set_instance_transform(k, transforms[k])
