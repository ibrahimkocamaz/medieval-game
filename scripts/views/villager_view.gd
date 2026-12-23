extends Node3D
## The villagers as figures in the world: one for each working adult (up to a limit), plus
## unassigned villagers carrying goods or strolling. They walk real paths (WalkGrid): round
## walls and buildings, through gates and over bridges, quicker on roads. Each does its job:
## - farmers and gardeners work the fields and beds, herders walk among their animals,
## - woodcutters, quarrymen and miners work the next square the economy takes from,
## - foragers and hunters roam the forest, fishers stand on the bank, foresters plant,
## - craftsmen work at their workshop's door, priests and innkeepers at theirs,
## - builders work at building sites,
## - soldiers drill on the training yard or archery range, or stand guard at gates and towers,
## and after some work they carry what they made to the nearest store; unassigned
## villagers carry goods from far workplaces (the carriers of Economy).
## The figures show the work; the goods themselves are counted by Economy.
## People are animated characters from Quaternius' free packs (PeopleKit): villagers in
## peasant clothes, soldiers in hooded ranger gear; without the packs, simple figures.

const PropShader := preload("res://shaders/prop.gdshader")
const MAX_FIGURES := 300
const MAX_STROLLERS := 25  # unassigned villagers shown
const WALK_SPEED := 1.3  # metres per second at 1x speed, on open ground (a calm walk)
const WALK_ANIM_SPEED := 0.975  # metres per second the Walk animation is made for (its feet stay put at this pace)
const PATHS_PER_FRAME := 12  # path searches allowed each frame; the others wait their turn
const STROLL := "stroll"  # "job" of unassigned villagers
## The animation a person plays at work, by job (others: WORK_ANIM_DEFAULT).
const WORK_ANIM := {"woodcutter": "Sword_Attack", "quarryman": "Sword_Attack", "miner": "Sword_Attack",
		"farmer": "Fixing_Kneeling", "gardener": "Fixing_Kneeling", "builder": "Fixing_Kneeling", "forester": "Fixing_Kneeling",
		"fisher": "Idle", "herder": "Idle", "priest": "Idle", "innkeeper": "Idle"}
const WORK_ANIM_DEFAULT := "PickUp_Table"
## The tool in a person's hand, by job (Avramania props, assets/avramania_props).
const TOOLS := {"woodcutter": "axe_01", "quarryman": "hammer_01", "miner": "hammer_01", "builder": "hammer_01",
		"carpenter": "hammer_01", "smith": "hammer_01", "farmer": "shovel_01", "gardener": "shovel_01", "forester": "shovel_01"}
const TOOL_PATH := "res://assets/avramania_props/mdvl_props_%s.glb"
const PEOPLE_VISIBLE := 220.0  # metres: farther people are not drawn (tiny anyway)
const ANIM_NEAR := 45.0  # metres: nearer people animate every frame, farther ones every ANIM_FAR_EVERY frames
const ANIM_FAR_EVERY := 3
const SHADOWS_NEAR := 60.0  # metres: only people this near the camera cast shadows

var territory: Territory
var economy: Economy
var estate: Estate
var construction: Construction
var walk: WalkGrid
var _people: Array[Dictionary] = []
var _waiting: Array[Dictionary] = []  # people who need a path
var _meshes := {}  # name -> MultiMeshInstance3D
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _kit := false  # animated characters (PeopleKit) instead of simple figures
var _started := false  # the first people (at the start or after loading) begin at their work
var _frame := 0
var _camera_pos := Vector3.ZERO


func setup(t: Territory, eco: Economy, e: Estate, c: Construction) -> void:
	territory = t
	economy = eco
	estate = e
	construction = c
	walk = eco.walk
	_rng.seed = 7
	_kit = PeopleKit.available()
	_mesh("villager", _person_mesh(Color.WHITE, true, "hat"))
	_mesh("soldier", _person_mesh(Color(0.6, 0.12, 0.1), false, "helmet"))
	_mesh("armoured", _person_mesh(Color(0.55, 0.56, 0.6), false, "helmet"))
	var log := CylinderMesh.new()
	log.top_radius = 0.12
	log.bottom_radius = 0.12
	log.height = 1.6
	log.radial_segments = 6
	_mesh("log", _coloured(log, Color(0.45, 0.32, 0.2)))
	var stone := BoxMesh.new()
	stone.size = Vector3(0.45, 0.35, 0.4)
	_mesh("stone", _coloured(stone, Color(0.55, 0.53, 0.5)))
	_mesh("ore", _coloured(stone, Color(0.45, 0.25, 0.16)))
	var sack := SphereMesh.new()
	sack.radius = 0.25
	sack.height = 0.55
	sack.radial_segments = 6
	sack.rings = 3
	_mesh("sack", _coloured(sack, Color(0.75, 0.66, 0.48)))
	var spear := CylinderMesh.new()
	spear.top_radius = 0.02
	spear.bottom_radius = 0.03
	spear.height = 2.6
	spear.radial_segments = 4
	spear.rings = 1
	_mesh("spear", _coloured(spear, Color(0.4, 0.3, 0.2)))
	var bow := BoxMesh.new()
	bow.size = Vector3(0.05, 1.5, 0.08)
	_mesh("bow", _coloured(bow, Color(0.35, 0.22, 0.12)))


func _mesh(key: String, mesh: Mesh) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	add_child(inst)
	_meshes[key] = inst


# --- Who is out there --------------------------------------------------------------

## Adds or removes figures so each job has as many as the economy has working.
func _sync() -> void:
	var want := {}
	for job in Catalog.JOB_ORDER:
		want[job] = economy.workers[job]
	want["levy"] = mini(estate.levy, estate.adults()) if estate.levy_called else 0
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
					_waiting.erase(_people[k])
					if _people[k].has("node"):
						_people[k].node.queue_free()
					_people.remove_at(k)
					break
			n -= 1
		while n < target:
			var p := _new_person(job)
			_people.append(p)
			if not _started:
				_start_at_work(p)
			n += 1


## A house for a new figure: one with fewer figures than residents (every figure belongs to a
## house, Ibrahim 25 Dec), else any house, else the manor.
func _pick_house() -> Array:
	economy.house_people()
	var living := {}
	for p in _people:
		living[p.get("house", 0)] = living.get(p.get("house", 0), 0) + 1
	var best: Dictionary = {}
	var room := 0
	for h in economy.houses:
		var free: int = economy.residents.get(h.id, 0) - living.get(h.id, 0)
		if free > room:
			room = free
			best = h
	if best.is_empty() and not economy.houses.is_empty():
		best = economy.houses[_rng.randi_range(0, economy.houses.size() - 1)]
	return [best.get("id", 0), best.get("door", territory.manor_door())]


func _new_person(job: String) -> Dictionary:
	var house := _pick_house()
	var home: Vector2i = house[1]
	var p := {"job": job, "cell": home, "pos": _world(home) + _jitter(0.6), "home": home, "path": [], "step": 0,
			"goal": home, "state": "idle", "timer": _rng.randf_range(0.0, 2.0), "load": "", "trips": 0,
			"seed": _rng.randf() * 100.0, "place": _pick_place(job), "offset": Vector2(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.5, 0.5)),
			"house": house[0]}
	if _kit:
		var soldier := Catalog.SOLDIERS.has(job) or job == "levy"
		var female := _rng.randf() < (0.2 if soldier else 0.5)
		var node := PeopleKit.make("ranger" if soldier and job != "levy" else "peasant", female, _rng)
		if TOOLS.has(job):
			PeopleKit.give_tool(node, TOOL_PATH % TOOLS[job])
		for mi in node.find_children("*", "MeshInstance3D", true, false):
			mi.visibility_range_end = PEOPLE_VISIBLE
		# Animations are advanced by _draw_character (often near the camera, less far away).
		node.get_meta("anim").callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		add_child(node)
		p["node"] = node
		p["anim_time"] = 0.0
	return p


## The animation for what this person is doing now.
func _anim_for(p: Dictionary) -> String:
	match p.state:
		"walk":
			return "Walk"
		"work":
			return WORK_ANIM.get(p.job, WORK_ANIM_DEFAULT)
		"drill":
			return "Sword_Attack"
		"chat":
			return "Idle_Talking"
	return "Sword_Idle" if Catalog.SOLDIERS.has(p.job) else "Idle"


## Puts a person straight where they would go first, already there (Ibrahim: at the start or
## after loading, people don't all walk out from the keep to their places).
func _start_at_work(p: Dictionary) -> void:
	_next(p)
	if p.state != "wait":
		return
	_waiting.erase(p)
	p.cell = p.goal
	p.pos = _world(p.goal) + Vector3(p.offset.x, 0, p.offset.y)
	p.pos.y = territory.height_at(p.pos.x, p.pos.z)
	p.path = []
	p.step = 0
	_arrive(p)


## A workplace of this job, chosen in proportion to the workers it has.
func _pick_place(job: String) -> Dictionary:
	var total := 0
	for w in economy.workplaces:
		if w.job == job:
			total += maxi(w.get("workers", 0), 1)
	if total == 0:
		return {}
	var r := _rng.randi_range(0, total - 1)
	for w in economy.workplaces:
		if w.job == job:
			r -= maxi(w.get("workers", 0), 1)
			if r < 0:
				return w
	return {}


# --- What they do ------------------------------------------------------------------

## Decides where a person goes next and asks for a path there.
func _next(p: Dictionary) -> void:
	var job: String = p.job
	var kind: String = Catalog.JOBS.get(job, {}).get("kind", "soldier" if job == "levy" else "stroll")
	if p.place.is_empty() or not economy.workplaces.has(p.place):
		p.place = _pick_place(job)
	var place: Dictionary = p.place
	var at: Vector2i = place.get("out", p.home)
	# After a few rounds of work, carry the goods to the store.
	var load: String = Catalog.JOBS.get(job, {}).get("load", "")
	if load != "" and p.load == "" and p.trips >= 2 and not place.is_empty():
		p.trips = 0
		p.load = load
		var kind_of_store := "goods"
		for good in Catalog.JOBS[job].get("out", {}):
			if Catalog.GOODS[good].store == "food":
				kind_of_store = "food"
		_go(p, walk.nearest_store(kind_of_store, p.cell), "deliver")
		return
	match kind:
		"field":
			var cells: Array = economy.garden_cells if job == "gardener" else economy.field_cells
			_go(p, _pick(cells, at), "work")
		"land":
			var cells := _site_cells(job, place)
			_go(p, territory.cell_of(cells[_rng.randi_range(0, mini(3, cells.size() - 1))]) if not cells.is_empty() else _near(at, 3), "work")
		"herd":
			_go(p, _pick(place.get("cells", []), at), "work")
		"wild":
			_go(p, _near(at, 16), "work")
		"water":
			_go(p, _bank_near(at), "work")
		"forest":
			_go(p, _near(at, 10), "work")
		"craft", "service":
			_go(p, at, "work")
		"build":
			if construction.active_sites.is_empty():
				_go(p, _near(p.home, 5), "idle")
			else:
				var i: int = construction.active_sites[_rng.randi_range(0, construction.active_sites.size() - 1)]
				_go(p, territory.cell_of(i), "work")
		"soldier":
			_soldier(p)
		_:
			_carrier(p)


## Soldiers drill on their yard or range when it is their drill time, otherwise stand guard
## at a gate or tower (or patrol near the manor).
func _soldier(p: Dictionary) -> void:
	var type: String = p.job
	var zone: String = Catalog.SOLDIERS[type].trains_at
	var drilling := _rng.randf() < economy.military.drill_share(type)
	if drilling:
		var cells := _zone_cells(zone)
		if not cells.is_empty():
			_go(p, cells[_rng.randi_range(0, cells.size() - 1)], "drill")
			return
	var posts := _posts()
	if posts.is_empty():
		_go(p, _near(territory.manor_door(), 10), "guard")
	else:
		_go(p, posts[_rng.randi_range(0, posts.size() - 1)], "guard")


## Unassigned villagers: now and then carry a sack from a far workplace to the store; mostly
## they meet at the market square and talk (Ibrahim: not walking aimlessly or waiting at
## home), or go back to their own house for a while.
func _carrier(p: Dictionary) -> void:
	if p.load == "" and _rng.randf() < 0.25:
		var far: Array = economy.workplaces.filter(func(w): return w.dist > 60 and w.dist < WalkGrid.FAR and w.get("workers", 0) > 0)
		if not far.is_empty():
			var w: Dictionary = far[_rng.randi_range(0, far.size() - 1)]
			p.place = w
			_go(p, w.out, "pickup")
			return
	var market := _zone_cells("market_square")
	if not market.is_empty() and _rng.randf() < 0.8:
		_go(p, market[_rng.randi_range(0, market.size() - 1)], "chat")
		return
	_go(p, p.home, "home")


func _go(p: Dictionary, goal: Vector2i, then: String) -> void:
	p.goal = walk.nearest_walkable(goal)
	p.then = then
	p.state = "wait"
	_waiting.append(p)


func _site_cells(job: String, place: Dictionary) -> Array:
	if place.is_empty() or not economy.sites.has(job):
		return []
	for site in economy.sites[job]:
		if site.centre.distance_to(place.centre) < 8.0:
			return site.cells
	return []


func _zone_cells(zone: String) -> Array:
	var out := []
	for id in territory.piece_ids():
		if territory.preset_of(id) == zone and territory.is_piece_built(id):
			out.append_array(territory.piece_cells(id))
	return out


## Squares next to built gates and towers where guards stand.
func _posts() -> Array:
	var out := []
	for id in territory.piece_ids():
		var cells: Array = territory.piece_cells(id)
		var plan := territory.plans[territory.cell_index(cells[0])]
		if (plan == Territory.Plan.GATE or plan == Territory.Plan.TOWER) and territory.is_piece_built(id):
			out.append(cells[cells.size() / 2])
	return out


func _bank_near(c: Vector2i) -> Vector2i:
	for k in 30:
		var o: Vector2i = c + Vector2i(_rng.randi_range(-10, 10), _rng.randi_range(-10, 10))
		if walk.is_walkable(o):
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var w: Vector2i = o + d
				if territory.in_bounds(w) and territory.ground[territory.cell_index(w)] == Territory.Ground.WATER:
					return o
	return c


func _arrive(p: Dictionary) -> void:
	match p.then:
		"deliver":
			p.load = ""
			p.state = "idle"
			p.timer = _rng.randf_range(0.5, 1.5)
		"pickup":
			p.load = "sack"
			var kind := "goods"
			for good in Catalog.JOBS[p.place.job].get("out", {}):
				if Catalog.GOODS[good].store == "food":
					kind = "food"
			_go(p, walk.nearest_store(kind, p.cell), "deliver")
		"work", "drill", "guard":
			p.state = p.then
			p.timer = _rng.randf_range(3.0, 7.0) if p.then == "work" else _rng.randf_range(6.0, 14.0)
			p.trips += 1
		"chat":
			# Stand and talk a good while, facing the middle of the square (towards the others).
			p.state = "chat"
			p.timer = _rng.randf_range(15.0, 40.0)
			var market := _zone_cells("market_square")
			if not market.is_empty():
				var mid := Vector3.ZERO
				for c in market:
					mid += _world(c)
				mid /= market.size()
				var to: Vector3 = mid - p.pos
				p.heading = atan2(-to.x, -to.z) + _rng.randf_range(-0.6, 0.6)
		"home":
			p.state = "idle"
			p.timer = _rng.randf_range(8.0, 20.0)
		_:
			p.state = "idle"
			p.timer = _rng.randf_range(1.0, 4.0)


func _update(p: Dictionary, dt: float) -> void:
	match p.state:
		"walk":
			var path: Array = p.path
			if p.step >= path.size():
				p.cell = p.goal
				_arrive(p)
			else:
				var target := _world(path[p.step]) + Vector3(p.offset.x, 0, p.offset.y)
				var to: Vector3 = target - p.pos
				to.y = 0.0
				if to.length() > 0.05:
					# Turn smoothly towards where the feet are going (no snapping at every square).
					p.heading = lerp_angle(p.get("heading", p.seed), atan2(-to.x, -to.z), clampf(dt * 5.0, 0.0, 1.0))
				var c := territory.cell_at(p.pos)
				var cost: int = walk.cost[territory.cell_index(c)] if territory.in_bounds(c) and walk.cost[territory.cell_index(c)] > 0 else WalkGrid.COST_OPEN
				p.pace = WALK_SPEED * float(WalkGrid.COST_OPEN) / cost  # quicker on roads, slower in fields
				var step: float = p.pace * dt
				if to.length() <= step:
					p.pos = Vector3(target.x, 0, target.z)
					p.cell = path[p.step]
					p.step += 1
				else:
					p.pos += to.normalized() * step
		"wait":
			pass
		_:
			p.timer -= dt
			if p.timer <= 0.0:
				_next(p)
	p.pos.y = territory.height_at(p.pos.x, p.pos.z)


func _process(delta: float) -> void:
	if economy == null:
		return
	var dt := delta * estate.speed()  # frozen when paused, faster at 3x / 10x
	_clock += dt
	economy.recount_if_needed()  # homes and workplaces known before anyone is placed
	_sync()
	_started = _started or not _people.is_empty()
	var budget := PATHS_PER_FRAME
	while budget > 0 and not _waiting.is_empty():
		var p: Dictionary = _waiting.pop_front()
		budget -= 1
		var start := walk.nearest_walkable(p.cell)
		var path := walk.path(start, p.goal)
		if path.is_empty():
			p.state = "idle"  # nowhere to go from here: try something else soon
			p.timer = _rng.randf_range(1.0, 3.0)
		else:
			p.path = _straighten(path)
			p.step = 0
			p.state = "walk"
	if dt > 0.0:
		for p in _people:
			_update(p, dt)
	_draw()


# --- Drawing -----------------------------------------------------------------------

func _draw() -> void:
	_frame += 1
	var cam := get_viewport().get_camera_3d()
	_camera_pos = cam.global_position if cam else Vector3.ZERO
	var lists := {}
	for key in _meshes:
		lists[key] = []
	for p in _people:
		var facing := Basis(Vector3.UP, p.get("heading", p.seed))  # kept when they stop
		var pos: Vector3 = p.pos
		if p.has("node"):
			_draw_character(p, facing, pos, lists)
			continue
		var b := facing
		if p.state == "work" or p.state == "drill":
			var swing := 0.5 + 0.5 * sin(_clock * 7.0 + p.seed)  # hoeing, chopping, hammering, thrusting
			b = facing * Basis(Vector3.RIGHT, -0.5 * swing)
		elif p.state == "walk":
			pos.y += absf(sin(_clock * 9.0 + p.seed)) * 0.06  # walking bob
		var body := "villager"
		if Catalog.SOLDIERS.has(p.job):
			body = "armoured" if p.job == "man_at_arms" else "soldier"
			if p.job == "archer":
				lists.bow.append(Transform3D(facing, pos + facing * Vector3(0.32, 1.1, 0.0)))
			else:
				lists.spear.append(Transform3D(b, pos + facing * Vector3(0.32, 1.3, 0.0)))
		lists[body].append(Transform3D(b, pos))
		if p.load == "log":
			lists.log.append(Transform3D(facing * Basis(Vector3.FORWARD, PI / 2.0), pos + facing * Vector3(0.0, 1.45, 0.05)))
		elif p.load == "sack":
			lists.sack.append(Transform3D(facing, pos + facing * Vector3(0.0, 1.55, 0.1)))
		elif p.load != "":
			lists[p.load].append(Transform3D(facing, pos + facing * Vector3(0.0, 1.05, -0.35)))
	for key in _meshes:
		_fill(_meshes[key].multimesh, lists[key])


## An animated character: placed, turned (the models face +z) and playing its animation;
## soldiers' weapons and carried loads are still drawn as props.
func _draw_character(p: Dictionary, facing: Basis, pos: Vector3, lists: Dictionary) -> void:
	p.node.transform = Transform3D(facing * Basis(Vector3.UP, PI), pos)
	var anim: AnimationPlayer = p.node.get_meta("anim")
	var want := _anim_for(p)
	if anim.current_animation != want:
		anim.play(want, 0.25)
	# The walk at the rate that matches the pace, so the feet don't slide.
	anim.speed_scale = p.get("pace", WALK_SPEED) / WALK_ANIM_SPEED if want == "Walk" else 1.0
	# Advance the animation by game time; far from the camera only every few frames.
	p.anim_time += get_process_delta_time() * estate.speed()
	var dist2 := pos.distance_squared_to(_camera_pos)
	var shadow := dist2 < SHADOWS_NEAR * SHADOWS_NEAR
	if p.get("shadow", true) != shadow:
		p.shadow = shadow
		for mi in p.node.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var near := dist2 < ANIM_NEAR * ANIM_NEAR
	if p.anim_time > 0.0 and (near or (_frame + int(p.seed)) % ANIM_FAR_EVERY == 0) and pos.distance_squared_to(_camera_pos) < PEOPLE_VISIBLE * PEOPLE_VISIBLE:
		anim.advance(p.anim_time)
		p.anim_time = 0.0
	if p.job == "archer":
		lists.bow.append(Transform3D(facing, pos + facing * Vector3(0.3, 1.0, 0.1)))
	elif Catalog.SOLDIERS.has(p.job):
		lists.spear.append(Transform3D(facing, pos + facing * Vector3(0.3, 1.2, 0.0)))
	if p.load == "log":
		lists.log.append(Transform3D(facing * Basis(Vector3.FORWARD, PI / 2.0), pos + facing * Vector3(0.0, 1.55, 0.05)))
	elif p.load == "sack":
		lists.sack.append(Transform3D(facing, pos + facing * Vector3(0.0, 1.65, 0.1)))
	elif p.load != "":
		lists[p.load].append(Transform3D(facing, pos + facing * Vector3(0.0, 1.05, -0.35)))


func _fill(mm: MultiMesh, transforms: Array) -> void:
	mm.instance_count = transforms.size()
	for k in transforms.size():
		mm.set_instance_transform(k, transforms[k])


# --- Helpers -----------------------------------------------------------------------

## The path with its grid staircase taken out: from each point, straight on to the farthest of
## the next few points that can be reached in a straight line over walkable squares no harder
## to cross than the path's own (so nobody leaves a road to cut a corner).
func _straighten(path: Array[Vector2i]) -> Array[Vector2i]:
	if path.size() < 3:
		return path
	var out: Array[Vector2i] = [path[0]]
	var i := 0
	while i < path.size() - 1:
		var j := mini(i + 10, path.size() - 1)
		while j > i + 1 and not _straight_ok(path, i, j):
			j -= 1
		out.append(path[j])
		i = j
	return out


func _straight_ok(path: Array[Vector2i], i: int, j: int) -> bool:
	var worst := 0
	for k in range(i, j + 1):
		worst = maxi(worst, walk.cost[territory.cell_index(path[k])])
	var a := Vector2(path[i])
	var b := Vector2(path[j])
	var steps := int(a.distance_to(b) * 3.0) + 1
	for s in steps + 1:
		var q := a.lerp(b, float(s) / steps)
		for c in [Vector2i(roundi(q.x), roundi(q.y)), Vector2i(roundi(q.x + 0.3), roundi(q.y + 0.3)), Vector2i(roundi(q.x - 0.3), roundi(q.y - 0.3))]:
			if not walk.is_walkable(c) or walk.cost[territory.cell_index(c)] > worst:
				return false
	return true


func _world(c: Vector2i) -> Vector3:
	return territory.cell_center(c)


func _jitter(r: float) -> Vector3:
	return Vector3(_rng.randf_range(-r, r), 0, _rng.randf_range(-r, r))


func _near(c: Vector2i, r: int) -> Vector2i:
	var o := c + Vector2i(_rng.randi_range(-r, r), _rng.randi_range(-r, r))
	return Vector2i(clampi(o.x, 1, territory.size - 2), clampi(o.y, 1, territory.size - 2))


func _pick(list: Array, fallback: Vector2i) -> Vector2i:
	return list[_rng.randi_range(0, list.size() - 1)] if not list.is_empty() else fallback


func _coloured(mesh: Mesh, color: Color) -> ArrayMesh:
	var m := ArrayMesh.new()
	_add_part(m, mesh, Transform3D(), color, 0.15)
	return m


## A person about 1.7 m tall standing on y = 0, facing -Z: legs, tunic, head and a hat or helmet.
func _person_mesh(tunic_color: Color, clothing: bool, headwear: String) -> ArrayMesh:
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
	var m := ArrayMesh.new()
	_add_part(m, legs, Transform3D(Basis(), Vector3(0, 0.25, 0)), Color(0.22, 0.18, 0.15), 0.2)
	_add_part(m, tunic, Transform3D(Basis(), Vector3(0, 0.95, 0)), tunic_color, 0.3 if clothing else 0.08, clothing)
	_add_part(m, head, Transform3D(Basis(), Vector3(0, 1.55, 0)), Color(0.78, 0.6, 0.47), 0.15)
	if headwear == "helmet":
		var helmet := SphereMesh.new()
		helmet.radius = 0.15
		helmet.height = 0.2
		helmet.radial_segments = 8
		helmet.rings = 3
		_add_part(m, helmet, Transform3D(Basis(), Vector3(0, 1.62, 0)), Color(0.5, 0.5, 0.52), 0.05)
	else:
		var hat := CylinderMesh.new()
		hat.top_radius = 0.06
		hat.bottom_radius = 0.24
		hat.height = 0.12
		hat.radial_segments = 8
		hat.rings = 1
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
