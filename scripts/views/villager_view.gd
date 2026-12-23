extends Node3D
## The villagers as figures in the world: one for each working adult (up to a limit),
## plus a few of the unassigned strolling near home. Each walks from home to its
## workplace and does its job there:
## - farmers spread over the fields, hoeing,
## - woodcutters, quarrymen and miners walk to the square the economy takes from next,
##   work it (the tree disappears when it is used up) and carry a load back,
## - herders walk among the animals on their barn's pasture,
## - foragers search the nearby forest, smiths hammer at the workshop, soldiers patrol,
##   builders work at building sites.
## Goods still go straight into the stock; the figures show the work being done.
## They walk in straight lines for now (no paths around walls yet).

const PropShader := preload("res://shaders/prop.gdshader")
const MAX_FIGURES := 300
const MAX_STROLLERS := 25  # unassigned villagers shown walking about
const WALK_SPEED := 3.0  # metres per second at 1x speed
const STROLL := -1  # "job" of unassigned villagers
const LOADS := {Economy.Job.WOODCUTTER: "log", Economy.Job.QUARRYMAN: "stone", Economy.Job.MINER: "ore"}

var territory: Territory
var economy: Economy
var estate: Estate
var construction: Construction
var _people: Array[Dictionary] = []
var _bodies := MultiMeshInstance3D.new()
var _logs := MultiMeshInstance3D.new()
var _stones := MultiMeshInstance3D.new()
var _rng := RandomNumberGenerator.new()
var _clock := 0.0


func setup(t: Territory, eco: Economy, e: Estate, c: Construction) -> void:
	territory = t
	economy = eco
	estate = e
	construction = c
	_rng.seed = 7
	_bodies.multimesh = _multimesh(_person_mesh())
	var log := CylinderMesh.new()
	log.top_radius = 0.12
	log.bottom_radius = 0.12
	log.height = 1.6
	log.radial_segments = 6
	_logs.multimesh = _multimesh(_coloured(log, Color(0.45, 0.32, 0.2)))
	var stone := BoxMesh.new()
	stone.size = Vector3(0.45, 0.35, 0.4)
	_stones.multimesh = _multimesh(_coloured(stone, Color(0.55, 0.53, 0.5)))
	for n in [_bodies, _logs, _stones]:
		add_child(n)


# --- Who is out there --------------------------------------------------------------

## Adds or removes figures so each job has as many as the economy has working.
func _sync() -> void:
	var want := {}
	for job in Economy.JOB_ORDER:
		want[job] = economy.workers[job]
	want[STROLL] = mini(economy.unassigned, MAX_STROLLERS)
	var have := {}
	for p in _people:
		have[p.job] = have.get(p.job, 0) + 1
	var total := 0
	for job in want:
		total += want[job]
	var scale := minf(1.0, float(MAX_FIGURES) / maxf(total, 1.0))
	for job in want:
		var target := int(want[job] * scale)
		var n: int = have.get(job, 0)
		while n > target:
			for k in range(_people.size() - 1, -1, -1):
				if _people[k].job == job:
					_people.remove_at(k)
					break
			n -= 1
		while n < target:
			_people.append(_new_person(job))
			n += 1


func _new_person(job: int) -> Dictionary:
	var home := _world(_pick(economy.home_cells, Vector2i(territory.size / 2, territory.size / 2)))
	home += Vector3(_rng.randf_range(-3, 3), 0, _rng.randf_range(-3, 3))
	var p := {"job": job, "pos": home, "home": home, "target": home, "state": "go", "timer": 0.0,
			"load": "", "seed": _rng.randf() * 100.0, "place": _pick_place(job)}
	p.target = _work_target(p)
	return p


## A workplace of this job, chosen in proportion to its places.
func _pick_place(job: int) -> Dictionary:
	var total := 0
	for w in economy.workplaces:
		if w.job == job:
			total += w.slots
	if total == 0:
		return {}
	var r := _rng.randi_range(0, total - 1)
	for w in economy.workplaces:
		if w.job == job:
			r -= w.slots
			if r < 0:
				return w
	return {}


# --- What they do ------------------------------------------------------------------

func _work_target(p: Dictionary) -> Vector3:
	var job: int = p.job
	var place: Dictionary = p.place
	var at_place: Vector3 = _world(place.centre) if not place.is_empty() else p.home
	match job:
		Economy.Job.FARMER:
			if economy.field_cells.is_empty():
				return _near(p.home, 8.0)
			return _world(_pick(economy.field_cells, Vector2i.ZERO)) + _jitter(0.6)
		Economy.Job.WOODCUTTER, Economy.Job.QUARRYMAN, Economy.Job.MINER:
			var cells := _site_cells(job, place)
			if cells.is_empty():
				return _near(at_place, 3.0)
			# The next squares the economy will take from: the nearest ones.
			return _world(territory.cell_of(cells[_rng.randi_range(0, mini(3, cells.size() - 1))])) + _jitter(0.5)
		Economy.Job.HERDER:
			if place.get("cells", []).is_empty():
				return _near(at_place, 4.0)
			return _world(_pick(place.cells, Vector2i.ZERO)) + _jitter(0.6)
		Economy.Job.FORAGER:
			return _near(at_place, 18.0)
		Economy.Job.SOLDIER:
			return _near(at_place if not place.is_empty() else _world(economy.home_cells[0]), 14.0)
		Economy.Job.BUILDER:
			if construction.active_sites.is_empty():
				return _near(p.home, 6.0)
			var i: int = construction.active_sites[_rng.randi_range(0, construction.active_sites.size() - 1)]
			return territory.cell_center(territory.cell_of(i)) + _jitter(1.2)
		_:
			return _near(p.home, 12.0)


func _site_cells(job: int, place: Dictionary) -> Array:
	if place.is_empty() or not economy.sites.has(job):
		return []
	for site in economy.sites[job]:
		if site.centre.distance_to(place.centre) < 8.0:
			return site.cells
	return []


func _update(p: Dictionary, dt: float) -> void:
	if p.place.is_empty() and p.job in [Economy.Job.WOODCUTTER, Economy.Job.QUARRYMAN, Economy.Job.MINER, Economy.Job.SMITH, Economy.Job.FORAGER, Economy.Job.HERDER]:
		p.place = _pick_place(p.job)
	match p.state:
		"go", "carry":
			var to: Vector3 = p.target - p.pos
			to.y = 0.0
			var step := WALK_SPEED * dt
			if to.length() <= step:
				p.pos = Vector3(p.target.x, 0, p.target.z)
				if p.state == "carry":
					p.load = ""  # dropped at the workplace
					p.state = "go"
					p.target = _work_target(p)
				else:
					p.state = "work"
					p.timer = _rng.randf_range(3.0, 7.0)
			else:
				p.pos += to.normalized() * step
		"work":
			p.timer -= dt
			if p.timer <= 0.0:
				if LOADS.has(p.job) and not p.place.is_empty():
					p.load = LOADS[p.job]
					p.state = "carry"
					p.target = _world(p.place.centre) + _jitter(1.0)
				else:
					p.state = "go"
					p.target = _work_target(p)
	p.pos.y = territory.height_at(p.pos.x, p.pos.z)


func _process(delta: float) -> void:
	if economy == null:
		return
	var dt := delta * estate.speed()  # frozen when paused, faster at 3x / 10x
	_clock += dt
	_sync()
	for p in _people:
		_update(p, dt)
	_draw()


# --- Drawing -----------------------------------------------------------------------

func _draw() -> void:
	var bodies: Array[Transform3D] = []
	var logs: Array[Transform3D] = []
	var stones: Array[Transform3D] = []
	for p in _people:
		var to: Vector3 = p.target - p.pos
		var facing := Basis(Vector3.UP, atan2(-to.x, -to.z)) if to.length() > 0.05 else Basis(Vector3.UP, p.seed)
		var pos: Vector3 = p.pos
		var b := facing
		if p.state == "work":
			# Bending to hoe, chop or hammer.
			var swing := 0.5 + 0.5 * sin(_clock * 7.0 + p.seed)
			b = facing * Basis(Vector3.RIGHT, -0.5 * swing)
		else:
			pos.y += absf(sin(_clock * 9.0 + p.seed)) * 0.06  # walking bob
		bodies.append(Transform3D(b, pos))
		if p.load == "log":
			logs.append(Transform3D(facing * Basis(Vector3.FORWARD, PI / 2.0), pos + facing * Vector3(0.0, 1.45, 0.05)))
		elif p.load != "":
			stones.append(Transform3D(facing, pos + facing * Vector3(0.0, 1.05, -0.35)))
	_fill(_bodies.multimesh, bodies)
	_fill(_logs.multimesh, logs)
	_fill(_stones.multimesh, stones)


func _fill(mm: MultiMesh, transforms: Array[Transform3D]) -> void:
	mm.instance_count = transforms.size()
	for k in transforms.size():
		mm.set_instance_transform(k, transforms[k])


# --- Helpers -----------------------------------------------------------------------

func _world(c: Vector2i) -> Vector3:
	return territory.cell_center(c)


func _jitter(r: float) -> Vector3:
	return Vector3(_rng.randf_range(-r, r), 0, _rng.randf_range(-r, r))


func _near(centre: Vector3, r: float) -> Vector3:
	var p := centre + _jitter(r)
	var w := territory.world_size()
	return Vector3(clampf(p.x, 1.0, w - 1.0), 0, clampf(p.z, 1.0, w - 1.0))


func _pick(list: Array, fallback: Vector2i) -> Vector2i:
	return list[_rng.randi_range(0, list.size() - 1)] if not list.is_empty() else fallback


func _multimesh(mesh: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	return mm


func _coloured(mesh: Mesh, color: Color) -> ArrayMesh:
	var m := ArrayMesh.new()
	_add_part(m, mesh, Transform3D(), color, 0.15)
	return m


## A person about 1.7 m tall standing on y = 0, facing -Z: legs, tunic, head and hat.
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
	var m := ArrayMesh.new()
	_add_part(m, legs, Transform3D(Basis(), Vector3(0, 0.25, 0)), Color(0.22, 0.18, 0.15), 0.2)
	_add_part(m, tunic, Transform3D(Basis(), Vector3(0, 0.95, 0)), Color.WHITE, 0.3, true)
	_add_part(m, head, Transform3D(Basis(), Vector3(0, 1.55, 0)), Color(0.78, 0.6, 0.47), 0.15)
	_add_part(m, hat, Transform3D(Basis(), Vector3(0, 1.69, 0)), Color(0.74, 0.64, 0.38), 0.3)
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
