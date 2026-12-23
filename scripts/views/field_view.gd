extends Node3D
## Crops on finished fields: a tile of wheat (Low Poly Medieval Village pack, assets/lowpoly_village)
## on every field square. Sown in spring, it grows through summer turning from green to gold,
## is cut square by square during the autumn harvest, and the fields lie bare in winter
## (the ploughed ground is the terrain shader's). Without the pack: no crops, as before.

const CROP := "res://assets/lowpoly_village/SM_Crop_Wheat.glb"
const VISIBLE := 260.0  # metres: farther crops are not drawn
const GREEN := Color(0.55, 0.85, 0.4)  # tint of young wheat
const RIPE := Color(0.88, 0.7, 0.38)  # tint of ripe wheat (the model's own colour is a pale straw)

var territory: Territory
var estate: Estate
var _mm: MultiMesh
var _wheat: Array[ShaderMaterial] = []  # the wheat's materials (tinted as it ripens)
var _cells: Array[Vector2i] = []
var _dirty := true
var _stage := -1


func setup(t: Territory, e: Estate, c: Construction) -> void:
	territory = t
	estate = e
	var mesh := KitMesh.load_mesh(CROP)
	if mesh == null:
		return
	for s in mesh.get_surface_count():
		var m: ShaderMaterial = mesh.surface_get_material(s)
		if m.get_meta("source", "").contains("Wheat"):
			_wheat.append(m)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = mesh
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = _mm
	inst.visibility_range_end = VISIBLE
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # thousands of thin blades: too costly
	add_child(inst)
	t.plans_changed.connect(func(): _dirty = true)
	c.wall_sites_changed.connect(func(): _dirty = true)


func _process(_delta: float) -> void:
	if _mm == null:
		return
	if _dirty:
		_dirty = false
		_cells.clear()
		for i in territory.plans.size():
			if territory.plans[i] == Territory.Plan.FIELD and territory.progress[i] >= 1.0:
				_cells.append(territory.cell_of(i))
		_stage = -1
	# Redraw when the crops have visibly changed (a few hundred steps a year).
	var stage := int(fmod(estate.day, Estate.DAYS_PER_YEAR) * 4.0)
	if stage != _stage:
		_stage = stage
		_update()


func _update() -> void:
	var d := fmod(estate.day, Estate.DAYS_PER_YEAR)
	var season := Estate.DAYS_PER_SEASON
	var height := 0.0  # how tall the crop stands (1 = the model)
	var ripe := 0.0
	var cut := 0.0  # share of squares harvested
	if d < season:  # spring: sown, sprouting
		height = lerpf(0.08, 0.35, d / season)
	elif d < 2 * season:  # summer: growing and ripening
		height = lerpf(0.35, 1.0, (d - season) / season)
		ripe = clampf((d - season - 5.0) / (season - 5.0), 0.0, 1.0)
	elif d < 3 * season:  # autumn: the harvest
		height = 1.0
		ripe = 1.0
		cut = (d - 2 * season) / season
	var tint := GREEN.lerp(RIPE, ripe)
	for m in _wheat:
		m.set_shader_parameter("tint", m.get_meta("tint", Color.WHITE) * tint)
	var transforms: Array[Transform3D] = []
	if height > 0.0:
		for c in _cells:
			var h := height
			if fposmod(sin(c.x * 12.9898 + c.y * 78.233) * 43758.5453, 1.0) < cut:
				h = 0.06  # stubble
			transforms.append(Transform3D(_ground_basis(c).scaled(Vector3(1, h, 1)), _centre(c)))
	_mm.instance_count = transforms.size()
	for k in transforms.size():
		_mm.set_instance_transform(k, transforms[k])


func _centre(c: Vector2i) -> Vector3:
	var p := territory.cell_center(c)
	return Vector3(p.x, territory.height_at(p.x, p.z) - 0.03, p.z)


## The tile tilted to lie on the slope of its square.
func _ground_basis(c: Vector2i) -> Basis:
	var cs := Territory.CELL_SIZE
	var dx := (territory.corner_height(c.x + 1, c.y) + territory.corner_height(c.x + 1, c.y + 1) - territory.corner_height(c.x, c.y) - territory.corner_height(c.x, c.y + 1)) / (2.0 * cs)
	var dz := (territory.corner_height(c.x, c.y + 1) + territory.corner_height(c.x + 1, c.y + 1) - territory.corner_height(c.x, c.y) - territory.corner_height(c.x + 1, c.y)) / (2.0 * cs)
	var x := Vector3(1, dx, 0).normalized()
	var z := Vector3(0, dz, 1).normalized()
	return Basis(x, z.cross(x).normalized(), z)
