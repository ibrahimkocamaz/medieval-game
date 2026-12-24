extends Node2D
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
## Drawn on the 2D map as small top-down figures (Ibrahim 24 Dec: 2D, drawn in code): clothes,
## head and hair, a tool swinging at work, the load they carry, spears and bows for soldiers.

const MAX_FIGURES := 300
const MAX_STROLLERS := 25  # unassigned villagers shown
const WALK_SPEED := 1.3  # metres per second at 1x speed, on open ground (a calm walk)
const PATHS_PER_FRAME := 12  # path searches allowed each frame; the others wait their turn
const STROLL := "stroll"  # "job" of unassigned villagers
## Everyday clothes, picked per person; soldiers wear their colours.
const CLOTHES := [Color(0.55, 0.45, 0.32), Color(0.32, 0.4, 0.55), Color(0.6, 0.27, 0.2), Color(0.38, 0.46, 0.27),
		Color(0.66, 0.62, 0.52), Color(0.45, 0.33, 0.42), Color(0.5, 0.38, 0.22)]
const SOLDIER_CLOTHES := {"spearman": Color(0.62, 0.14, 0.12), "archer": Color(0.3, 0.45, 0.22), "man_at_arms": Color(0.6, 0.61, 0.65), "levy": Color(0.55, 0.3, 0.2)}
const SKIN := [Color(0.93, 0.78, 0.62), Color(0.85, 0.66, 0.5), Color(0.7, 0.5, 0.36)]
const HAIR := [Color(0.25, 0.17, 0.1), Color(0.12, 0.1, 0.08), Color(0.6, 0.45, 0.25), Color(0.5, 0.25, 0.12), Color(0.6, 0.6, 0.58)]
const TOOLS := {"woodcutter": "axe", "quarryman": "pick", "miner": "pick", "builder": "hammer", "smith": "hammer",
		"carpenter": "hammer", "farmer": "spade", "gardener": "spade", "forester": "spade"}
const FIGURE := 0.36  # metres: body radius (a little larger than life, to be seen)

var rig  # for the paper look (figures fade a little on the planning table)
var territory: Territory
var economy: Economy
var estate: Estate
var construction: Construction
var walk: WalkGrid
var _people: Array[Dictionary] = []
var _waiting: Array[Dictionary] = []  # people who need a path
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _started := false  # the first people (at the start or after loading) begin at their work


func setup(t: Territory, eco: Economy, e: Estate, c: Construction) -> void:
	territory = t
	economy = eco
	estate = e
	construction = c
	walk = eco.walk
	_rng.seed = 7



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
	return p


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
	queue_redraw()


# --- Drawing -----------------------------------------------------------------------

func _draw() -> void:
	var alpha: float = 1.0 - 0.4 * (rig.eased if rig else 0.0)
	for p in _people:
		_draw_person(p, alpha)


## One person from above, facing their heading (0 = north, -z): shadow, body in their clothes,
## arms swinging or working, the load, the head with hair.
func _draw_person(p: Dictionary, alpha: float) -> void:
	var h: float = p.get("heading", p.seed)
	var fwd := Vector2(-sin(h), -cos(h))  # the territory's z is the map's y
	var side := Vector2(-fwd.y, fwd.x)
	var at := Vector2(p.pos.x, p.pos.z)
	var walking: bool = p.state == "walk"
	var working: bool = p.state == "work" or p.state == "drill"
	var k := int(p.seed * 13.0)
	var soldier: bool = SOLDIER_CLOTHES.has(p.job)
	var clothes: Color = SOLDIER_CLOTHES[p.job] if soldier else CLOTHES[k % CLOTHES.size()]
	var sway := sin(_clock * 9.0 + p.seed) if walking else 0.0
	draw_circle(at + Vector2(0.12, 0.14), FIGURE * 1.05, Color(0, 0, 0, 0.28 * alpha))
	# Arms and hands.
	var hand_r := at + side * FIGURE * 0.95 + fwd * FIGURE * (0.35 * sway)
	var hand_l := at - side * FIGURE * 0.95 - fwd * FIGURE * (0.35 * sway)
	var skin: Color = SKIN[k % SKIN.size()]
	if working:
		var swing := 0.5 + 0.5 * sin(_clock * 7.0 + p.seed)
		hand_r = at + (side * 0.4 + fwd * (0.6 + 0.5 * swing)).normalized() * FIGURE * 1.3
	draw_circle(hand_r, FIGURE * 0.28, Color(skin, alpha))
	draw_circle(hand_l, FIGURE * 0.28, Color(skin, alpha))
	# Tools and weapons in the right hand.
	if p.job == "archer":
		var bow := PackedVector2Array()
		for s in 7:
			var a := -0.9 + 1.8 * s / 6.0
			bow.append(hand_r + fwd * cos(a) * 0.45 + side * sin(a) * 0.45 - fwd * 0.3)
		draw_polyline(bow, Color(0.4, 0.25, 0.12, alpha), 0.08)
	elif soldier:
		draw_line(hand_r - fwd * 0.6, hand_r + fwd * 1.4, Color(0.45, 0.32, 0.18, alpha), 0.07)
		draw_circle(hand_r + fwd * 1.45, 0.07, Color(0.75, 0.75, 0.78, alpha))
	elif working and TOOLS.has(p.job):
		var tip := hand_r + (hand_r - at).normalized() * 0.55
		draw_line(hand_r, tip, Color(0.45, 0.32, 0.18, alpha), 0.08)
		draw_circle(tip, 0.1, Color(0.6, 0.6, 0.62, alpha) if TOOLS[p.job] != "spade" else Color(0.5, 0.5, 0.48, alpha))
	# Body, then the load on the back or shoulders.
	draw_circle(at, FIGURE, Color(clothes, alpha))
	draw_arc(at, FIGURE, 0.0, TAU, 12, Color(clothes.darkened(0.4), alpha), 0.06)
	if p.load == "log":
		draw_line(at - side * 0.7 - fwd * 0.1, at + side * 0.7 - fwd * 0.1, Color(0.45, 0.3, 0.17, alpha), 0.26)
	elif p.load == "sack":
		draw_circle(at - fwd * FIGURE * 0.75, FIGURE * 0.6, Color(0.8, 0.7, 0.5, alpha))
	elif p.load != "":
		draw_rect(Rect2(at - fwd * FIGURE * 0.8 - Vector2(0.2, 0.2), Vector2(0.4, 0.4)), Color(0.6, 0.58, 0.55, alpha) if p.load == "stone" else Color(0.5, 0.28, 0.18, alpha))
	# Head and hair (a helmet for soldiers).
	var head := at + fwd * FIGURE * 0.12
	draw_circle(head, FIGURE * 0.55, Color(skin, alpha))
	var hair: Color = Color(0.62, 0.63, 0.66) if soldier and p.job != "archer" else HAIR[(k / 7) % HAIR.size()]
	draw_circle(head - fwd * FIGURE * 0.12, FIGURE * 0.48, Color(hair, alpha))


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
