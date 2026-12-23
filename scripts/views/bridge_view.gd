extends Node3D
## Bridges: a road drawn across water becomes a wooden bridge (Territory.why_not allows
## roads on water; Construction prices those squares as bridge). A plank deck on piles,
## with a railing along the sides that face open water.

const PropShader := preload("res://shaders/prop.gdshader")
const DECK_ABOVE_WATER := 0.9

var territory: Territory
var _dirty := true
var _timer := 0.0
var _deck_mat: ShaderMaterial
var _pile_mat: ShaderMaterial
var _cells: Array[int] = []  # bridge squares last drawn
var _done := 0  # how many of them were finished then


func setup(t: Territory, c: Construction) -> void:
	territory = t
	_deck_mat = _material(Color(0.5, 0.38, 0.25))
	_pile_mat = _material(Color(0.32, 0.24, 0.16))
	t.plans_changed.connect(func(): _dirty = true)
	c.wall_sites_changed.connect(func(): _dirty = true)


func _process(delta: float) -> void:
	_timer -= delta
	if territory != null and _timer <= 0.0:
		_timer = 1.0  # bridges are built over time too: look again every second
		if _dirty or _any_rising():
			_dirty = false
			_rebuild()


## True when a bridge square under construction has been finished since the last drawing.
func _any_rising() -> bool:
	var done := 0
	for i in _cells:
		if territory.progress[i] >= 0.999:
			done += 1
	return done != _done


func _is_bridge(c: Vector2i, built_only := true) -> bool:
	if not territory.in_bounds(c):
		return false
	var i := territory.cell_index(c)
	return territory.plans[i] == Territory.Plan.ROAD and territory.ground[i] == Territory.Ground.WATER \
			and territory.progress[i] > (0.999 if built_only else 0.0)


func _rebuild() -> void:
	for child in get_children():
		child.queue_free()
	var t := territory
	var cs := Territory.CELL_SIZE
	_cells.clear()
	_done = 0
	for i in t.plans.size():
		var c := t.cell_of(i)
		if not _is_bridge(c, false):
			continue
		_cells.append(i)
		if t.progress[i] >= 0.999:
			_done += 1
		var centre := t.cell_center(c)
		var deck_y := maxf(t.water_level + DECK_ABOVE_WATER, centre.y + 0.3)
		var done := t.progress[i]
		for corner in [Vector2(-0.8, -0.8), Vector2(0.8, -0.8), Vector2(-0.8, 0.8), Vector2(0.8, 0.8)]:
			var bottom := t.height_at(centre.x + corner.x, centre.z + corner.y) - 0.3
			var pile := CylinderMesh.new()
			pile.top_radius = 0.14
			pile.bottom_radius = 0.16
			pile.height = maxf(deck_y - bottom, 0.2)
			pile.radial_segments = 6
			_add(pile, _pile_mat, Vector3(centre.x + corner.x, (deck_y + bottom) / 2.0, centre.z + corner.y))
		if done < 1.0:
			continue  # piles first, then the deck
		var deck := BoxMesh.new()
		deck.size = Vector3(cs, 0.22, cs)
		_add(deck, _deck_mat, Vector3(centre.x, deck_y, centre.z))
		for side in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + side
			if _is_bridge(n, false) or not t.in_bounds(n) or t.ground[t.cell_index(n)] != Territory.Ground.WATER:
				continue
			var rail := BoxMesh.new()
			rail.size = Vector3(0.1, 0.1, cs) if side.x != 0 else Vector3(cs, 0.1, 0.1)
			var at := Vector3(centre.x + side.x * (cs / 2.0 - 0.1), deck_y + 0.9, centre.z + side.y * (cs / 2.0 - 0.1))
			_add(rail, _pile_mat, at)
			for k in [-0.9, 0.9]:
				var post := BoxMesh.new()
				post.size = Vector3(0.1, 0.9, 0.1)
				var along := Vector3(0, 0, k) if side.x != 0 else Vector3(k, 0, 0)
				_add(post, _pile_mat, at + along + Vector3(0, -0.45, 0))


func _add(mesh: Mesh, mat: Material, pos: Vector3) -> void:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	add_child(inst)


func _material(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PropShader
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("variation", 0.15)
	return m
