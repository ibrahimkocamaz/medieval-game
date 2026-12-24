extends Node2D
## The villagers as figures in the world: one for each person of Folk (up to a limit; workers
## first, then villagers without work, children, elders), so every figure is somebody with a
## name. Unassigned villagers carry goods or meet at the market, children play near home,
## elders sit at home or talk at the market. They walk real paths (WalkGrid): round
## walls and buildings, through gates and over bridges, quicker on roads. Each does its job:
## - farmers and gardeners work the fields and beds, herders walk among their animals,
## - woodcutters, quarrymen and miners work the next square the economy takes from,
## - foragers and hunters roam the forest, fishers stand on the bank, foresters plant,
## - craftsmen, priests and innkeepers work INSIDE, at their workstation (Interiors),
## - builders work at building sites, carters drive their carts between the fullest piles and
##   the stores (big loads, quicker), waiting at the cart shed when nothing needs carrying,
## - recruits train on the training yard or archery range, soldiers stand guard at gates and towers,
## and after some work they carry what they made to the nearest store; unassigned
## villagers carry from the fullest piles. The loads are REAL (Haulage): taken off the
## workplace's pile at pickup, into stock only when the figure reaches the store.
## People go in through the door (Ibrahim 25 Dec: nobody waits outside houses or workplaces):
## home means a bed, a bench or the hearth inside their house, goods go into the store's stacks.
## Inside a building they are hidden under the roof, and seen when the roofs are lifted (I).
## The work itself is counted by Economy; the carrying is done by these figures.
## Drawn on the 2D map as small top-down figures (Ibrahim 24 Dec: 2D, drawn in code): clothes,
## head and hair, a tool swinging at work, the load they carry, spears and bows for soldiers.

const MAX_FIGURES := 400
const WALK_SPEED := 3.25  # metres per second at 1x speed, on open ground (brisk; was 1.3, Ibrahim 25 Dec: about 100 m a game day)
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
const CART_PACE := 1.5  # carters with their cart are this much quicker (they keep to the roads)
const LOADED_OFF_ROAD := 0.65  # a load is much slower to carry off the roads (Ibrahim 25 Dec)
const FIGURE := 0.36  # metres: body radius (a little larger than life, to be seen)

var rig  # for the paper look (figures fade a little on the planning table)
var territory: Territory
var economy: Economy
var folk: Folk
var estate: Estate
var construction: Construction
var walk: WalkGrid
var interiors: Interiors
var interior_view: InteriorView
var _people: Array[Dictionary] = []
var _waiting: Array[Dictionary] = []  # people who need a path
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _stops := {}  # pile source -> the road square where a cart can load there ((-1, -1) = no road)
var _stops_version := -1
var _started := false  # the first people (at the start or after loading) begin at their work


func setup(t: Territory, eco: Economy, e: Estate, c: Construction) -> void:
	territory = t
	economy = eco
	estate = e
	construction = c
	walk = eco.walk
	eco.haulage.visible = true  # these figures carry the goods
	_rng.seed = 7



# --- Who is out there --------------------------------------------------------------

## What a person's figure does: their job, "levy" when called up, STROLL for an adult without
## work, "child" or "elder".
func _figure_job(person: Dictionary) -> String:
	if person.stage != "adult":
		return person.stage
	if person.levy and estate.levy_called:
		return "levy"
	return person.job if person.job != "" else STROLL


## Keeps one figure per person: new people get a figure, those gone lose theirs, and a figure
## whose person changed job or home starts over from there.
func _sync() -> void:
	if folk == null:
		return
	var order: Array = folk.people.values()
	var rank := func(q): return 0 if q.stage == "adult" and q.job != "" else 1 if q.stage == "adult" else 2 if q.stage == "child" else 3
	order.sort_custom(func(a, b): return rank.call(a) < rank.call(b) or (rank.call(a) == rank.call(b) and a.id < b.id))
	var wanted := {}
	for k in mini(order.size(), MAX_FIGURES):
		wanted[order[k].id] = order[k]
	for k in range(_people.size() - 1, -1, -1):
		if not wanted.has(_people[k].pid):
			_drop_load(_people[k])
			_waiting.erase(_people[k])
			_people.remove_at(k)
	var have := {}
	for p in _people:
		have[p.pid] = p
		var person: Dictionary = wanted[p.pid]
		var job := _figure_job(person)
		if job != p.job or person.work != p.get("work_id", 0):
			p.job = job
			p.work_id = person.work
			p.place = _pick_place(job, person.work)
			_drop_load(p)
			p.trips = 0
			if p.state == "wait":
				_waiting.erase(p)
			p.state = "idle"
			p.timer = _rng.randf_range(0.2, 1.5)
		if person.home != p.house:
			p.house = person.home
			p.home = _door_of(person.home)
	# Who carries for which pile (a pile nobody here works at goes to the stores by itself).
	var counts := {}
	for p in _people:
		if Catalog.JOBS.get(p.job, {}).has("load"):
			var source := _source_of(p)
			if source >= 0:
				counts[source] = counts.get(source, 0) + 1
	economy.haulage.figured = counts
	for id in wanted:
		if not have.has(id):
			var p := _new_person(wanted[id])
			_people.append(p)
			if not _started:
				_start_at_work(p)


## The door of a house, or the manor's for the homeless.
func _door_of(house_id: int) -> Vector2i:
	for h in economy.houses:
		if h.id == house_id:
			return h.door
	return territory.manor_door()


func _new_person(person: Dictionary) -> Dictionary:
	var home := _door_of(person.home)
	var job := _figure_job(person)
	var p := {"pid": person.id, "job": job, "cell": home, "pos": _world(home) + _jitter(0.6), "home": home, "path": [], "step": 0,
			"goal": home, "state": "idle", "timer": _rng.randf_range(0.0, 2.0), "load": "", "trips": 0,
			"seed": _rng.randf() * 100.0, "place": _pick_place(job, person.work), "work_id": person.work,
			"offset": Vector2(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.5, 0.5)), "house": person.home,
			"route": [], "into": 0, "post": []}
	return p


## Puts a person straight where they would go first, already there (Ibrahim: at the start or
## after loading, people don't all walk out from the keep to their places).
func _start_at_work(p: Dictionary) -> void:
	_next(p)
	if p.state != "wait":
		return
	_waiting.erase(p)
	p.cell = p.goal
	if not p.post.is_empty():
		var spot: Vector2 = p.post[p.post.size() - 1]
		p.pos = Vector3(spot.x, 0, spot.y)
	else:
		p.pos = _world(p.goal) + Vector3(p.offset.x, 0, p.offset.y)
	p.pos.y = territory.height_at(p.pos.x, p.pos.z)
	p.route = []
	p.step = 0
	_arrive(p)


## The person's own workplace (Folk gave them one), else one of this job, chosen in
## proportion to the workers it has.
func _pick_place(job: String, work_id := 0) -> Dictionary:
	if work_id != 0:
		for w in economy.workplaces:
			if w.id == work_id and w.job == job:
				return w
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
		p.place = _pick_place(job, p.get("work_id", 0))
	var place: Dictionary = p.place
	var at: Vector2i = place.get("out", p.home)
	# After a few rounds of work, carry what waits on the pile to the store (a real load).
	var load: String = Catalog.JOBS.get(job, {}).get("load", "")
	if load != "" and p.load == "":
		var source := _source_of(p)
		var store := economy.haulage.main_kind(source) if source >= 0 else ""
		# Arms are carried as soon as one is finished; other goods after a couple of work rounds.
		if store != "" and (p.trips >= 2 or store == "arms") \
				and economy.haulage.amount_for(source, store) >= (0.99 if store == "arms" else 5.0) and _pick_up(p, source, store):
			p.trips = 0
			return
		if p.trips >= 2:
			p.trips = 0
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
			_go(p, _forest_near(at, 30), "work")
		"water":
			_go(p, _bank_near(at), "work")
		"forest":
			_go(p, _forest_near(at, 12), "work")
		"craft", "service":
			if place.get("id", 0) != 0:
				_go_in(p, place.id, ["work"], "work", p.pid)
			else:
				_go(p, at, "work")
		"build":
			if construction.active_sites.is_empty():
				_go(p, _near(p.home, 5), "idle")
			else:
				var i: int = construction.active_sites[_rng.randi_range(0, construction.active_sites.size() - 1)]
				_go(p, territory.cell_of(i), "work")
		"soldier":
			_soldier(p)
		"carry":
			_carter(p)
		_:
			if job == "child":
				_child(p)
			elif job == "elder":
				_elder(p)
			else:
				_carrier(p)


## Recruits train on their yard or range; serving soldiers stand guard
## at a gate or tower (or patrol near the manor).
func _soldier(p: Dictionary) -> void:
	var type: String = p.job
	var zone: String = Catalog.SOLDIERS[type].trains_at
	var m: Military = economy.military
	var learning := float(m.in_training(type)) / maxf(economy.workers.get(type, 0), 1.0)  # recruits always train
	var drilling := _rng.randf() < learning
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
	if p.load == "" and _rng.randf() < 0.6:
		var busy := {}
		for q in _people:
			if q.get("then", "") == "pickup" and (q.state == "walk" or q.state == "wait"):
				busy[q.fetch] = busy.get(q.fetch, 0) + 1
		var pick := economy.haulage.fullest(busy)
		if not pick.is_empty():
			p.fetch = pick[0]
			p.fetch_kind = pick[1]
			if pick[0] == Haulage.FIELDS:
				_go(p, _pick(economy.field_cells, p.home), "pickup")
			else:
				_go_in(p, pick[0], ["store", "work"], "pickup")
			return
	var market := _zone_cells("market_square")
	if not market.is_empty() and _rng.randf() < 0.8:
		_go(p, market[_rng.randi_range(0, market.size() - 1)], "chat")
		return
	_go_home(p)


## Carters keep to the roads (Ibrahim 25 Dec: carts can't reach places without roads): to the
## fullest pile that has a road beside it (one cart per pile), load the cart there, along the
## roads to a store with a road; when nothing waits, back into the cart shed.
func _carter(p: Dictionary) -> void:
	var busy := {}
	for q in _people:
		if q.get("then", "") == "pickup" and (q.state == "walk" or q.state == "wait"):
			busy[q.fetch] = busy.get(q.fetch, 0) + (3 if _carting(q) else 1)
	var by_cart := busy.duplicate()
	for source in economy.haulage.piles:
		if _cart_stop(source).x < 0 or _cart_store(economy.haulage.main_kind(source), _cart_stop(source)).is_empty():
			by_cart[source] = 1000  # no road there, or no store with a road for it
	var pick := economy.haulage.fullest(by_cart)
	if not pick.is_empty():
		p.on_foot = false
		p.fetch = pick[0]
		p.fetch_kind = pick[1]
		_go(p, _cart_stop(pick[0]), "pickup")
		return
	# Nothing a cart can reach: leave the cart in the shed and carry by hand (Ibrahim 25 Dec:
	# carters waited while workshops off the roads had goods waiting).
	pick = economy.haulage.fullest(busy)
	if not pick.is_empty():
		p.on_foot = true
		p.fetch = pick[0]
		p.fetch_kind = pick[1]
		if pick[0] == Haulage.FIELDS:
			_go(p, _pick(economy.field_cells, p.home), "pickup")
		else:
			_go_in(p, pick[0], ["store", "work"], "pickup")
		return
	if p.place.get("id", 0) != 0:
		_go_in(p, p.place.id, ["store", "sit"], "idle")
	else:
		_go(p, p.home, "idle")


## A carter with the cart (not carrying by hand).
func _carting(p: Dictionary) -> bool:
	return p.job == "carter" and not p.get("on_foot", false)


## Where a cart loads at a pile: the road beside the workplace, or beside the fields.
func _cart_stop(source: int) -> Vector2i:
	if _stops_version != walk.version:
		_stops.clear()
		_stops_version = walk.version
	if not _stops.has(source):
		var stop := Vector2i(-1, -1)
		if source == Haulage.FIELDS:
			for c in economy.field_cells:
				var r := walk.road_next_to(c)
				if r.x >= 0:
					stop = r
					break
		elif source > 0:
			stop = walk.cart_stop(source)
			if stop.x < 0 and Blueprints.CATALOG.get(territory.preset_of(source), {}).has("animal"):
				# A barn: a road along its pasture will do (the cart loads at the fence).
				var own := {}
				for c in economy.road_cells(source):
					own[c] = true
				for c in own:
					for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
						if stop.x < 0 and not own.has(c + d) and walk.is_road(c + d):
							stop = c + d
		_stops[source] = stop
	return _stops[source]


## The store of this kind a cart reaches soonest along the roads: {"stop", "name"} ({} if none
## has a road). Measured along the road, not as the crow flies (walls are in the way).
func _cart_store(kind: String, from: Vector2i) -> Dictionary:
	if kind == "":
		return {}
	var on := walk.road_next_to(from)
	var options := []
	var manor := walk.road_next_to(territory.manor_door())
	if manor.x >= 0:
		options.append({"stop": manor, "name": "the manor"})
	for id in walk.entrances:
		if walk.entrances[id].is_empty() or not territory.is_piece_built(id):
			continue
		if not Blueprints.CATALOG.get(territory.preset_of(id), {}).get("storage", {}).has(kind):
			continue
		var stop := _cart_stop(id)
		if stop.x >= 0:
			options.append({"stop": stop, "name": territory.piece_name(id)})
	var best := {}
	var best_d := INF
	for o in options:
		var d: float = Vector2(o.stop).distance_to(Vector2(from))
		if on.x >= 0:
			var road := walk.road_path(on, o.stop)
			if road.is_empty():
				continue  # not on the same roads
			d = road.size()
		if d < best_d:
			best_d = d
			best = o
	return best


## Children play near their home, and sometimes run to the market square.
func _child(p: Dictionary) -> void:
	var market := _zone_cells("market_square")
	if not market.is_empty() and _rng.randf() < 0.25:
		_go(p, market[_rng.randi_range(0, market.size() - 1)], "play")
	else:
		_go(p, _near(p.home, 4), "play")


## Elders rest at home, or go and talk at the market square.
func _elder(p: Dictionary) -> void:
	var market := _zone_cells("market_square")
	if not market.is_empty() and _rng.randf() < 0.45:
		_go(p, market[_rng.randi_range(0, market.size() - 1)], "chat")
	else:
		_go_home(p)


func _go(p: Dictionary, goal: Vector2i, then: String) -> void:
	p.goal = walk.nearest_walkable(goal)
	p.then = then
	p.state = "wait"
	p.into = 0
	p.post = []
	p.spot_kind = ""
	p.dest = ""
	if then != "idle" or p.get("just", "") == "":
		p.just = ""
	_waiting.append(p)


## Goes into a building, to one of its spots for these uses (`pick` chooses a fixed one, e.g.
## each worker their own workstation; else a random one). Outside its door if it has none.
func _go_in(p: Dictionary, id: int, uses: Array, then: String, pick := -1) -> void:
	var door: Dictionary = walk.entrances.get(id, {})
	var spots: Array = interiors.spots(id, uses) if interiors and interiors.has_inside(id) else []
	if door.is_empty() or spots.is_empty():
		_go(p, door.get("out", p.home), then)
		return
	var spot: Vector2 = spots[pick % spots.size()] if pick >= 0 else spots[_rng.randi_range(0, spots.size() - 1)]
	var way := interiors.path_in(id, spot)
	_go(p, door.out, then)
	p.dest = territory.piece_name(id)
	for item in interiors.items(id):
		if item.spot == spot:
			p.spot_kind = item.kind  # the bed, the anvil, ... (for "what are they doing")
			break
	if not way.is_empty():
		p.into = id
		p.post = way


## Which pile a worker carries from: their workplace's, or the fields' for farmers (-1 = none).
func _source_of(p: Dictionary) -> int:
	if p.job == "farmer":
		return Haulage.FIELDS
	var id: int = p.place.get("id", 0) if not p.place.is_empty() else 0
	return id if id != 0 else -1


## Takes a load off a pile for stores of this kind and sets off to the store with it.
func _pick_up(p: Dictionary, source: int, kind: String) -> bool:
	var got := economy.haulage.take(source, kind, Haulage.CART_LOAD if _carting(p) else Haulage.LOAD)
	if got.is_empty():
		return false
	p.token = got.token
	p.cargo_text = _cargo_text(got.cargo)
	var main := ""
	var most := 0.0
	for good in got.cargo:
		if got.cargo[good] > most:
			most = got.cargo[good]
			main = good
	p.load = {"timber": "log", "planks": "log", "stone": "stone", "clay": "stone", "bricks": "stone", "ore": "ore", "iron": "ore"}.get(main, "sack")
	var store := _cart_store(kind, p.cell) if _carting(p) else {}
	if not store.is_empty():
		_go(p, store.stop, "deliver")  # the cart unloads at the store's road
		p.dest = store.name
	else:
		_go_store(p, kind)
	return true


## A load that is not delivered goes back onto its pile.
func _drop_load(p: Dictionary) -> void:
	if p.get("token", 0) != 0:
		economy.haulage.give_back(p.token)
	p.token = 0
	p.load = ""
	p.cargo_text = ""


func _cargo_text(cargo: Dictionary) -> String:
	var parts := PackedStringArray()
	for good in cargo:
		if cargo[good] >= 0.5:
			parts.append("%d %s" % [roundi(cargo[good]), Catalog.good_name(good).to_lower()])
	return " and ".join(parts) if not parts.is_empty() else "a little"


## Home: a bed, a bench or the hearth inside their own house (the homeless wait by the manor).
func _go_home(p: Dictionary) -> void:
	if p.house != 0 and walk.entrances.has(p.house):
		_go_in(p, p.house, ["sleep", "sit"], "home")
	else:
		_go(p, p.home, "home")


## Carries the load into the nearest store of this kind (to its stacks), or to the manor door.
func _go_store(p: Dictionary, kind: String) -> void:
	var square := walk.nearest_store(kind, p.cell)
	for id in walk.entrances:
		var door: Dictionary = walk.entrances[id]
		if not door.is_empty() and door.out == square and Blueprints.CATALOG.get(territory.preset_of(id), {}).get("storage", {}).has(kind):
			_go_in(p, id, ["store"], "deliver")
			return
	_go(p, square, "deliver")
	p.dest = "the manor" if square == territory.manor_door() else "the store"


## A cart's way: onto the road next to where it is, along the roads, off at the road next to
## the goal. Empty if the goal has no road beside it.
func _cart_path(start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var on := walk.road_next_to(start)
	var off := walk.road_next_to(goal)
	if off.x < 0:
		return []
	if on.x < 0:
		return _straighten(walk.path(start, goal))  # stranded off the road: push the cart back by hand
	var road := walk.road_path(on, off)
	if road.is_empty():
		return []
	var out: Array[Vector2i] = []
	if start != on:
		out.append(start)
	out.append_array(_straighten(road))
	if goal != off:
		out.append(goal)
	return out


## The building with an inside that this point is in (0 = outside).
func _inside_at(pos: Vector3) -> int:
	var c := territory.cell_at(pos)
	if not territory.in_bounds(c) or territory.plans[territory.cell_index(c)] != Territory.Plan.BUILDING:
		return 0
	var id := territory.building_at(c)
	return id if interiors and interiors.has_inside(id) else 0


## The way from where the person is to their goal: out of the building they are in (through its
## door), along the path, and into the building they are going to (to their spot). [] = no way.
func _route(p: Dictionary) -> Array:
	var route := []
	var here := Vector2(p.pos.x, p.pos.z)
	var start := walk.nearest_walkable(territory.cell_at(p.pos))
	var inside := _inside_at(p.pos)
	if inside != 0:
		if inside == p.into and not p.post.is_empty():
			return [p.post[p.post.size() - 1]]  # another spot in the same building
		var way := interiors.path_in(inside, here)
		if not way.is_empty():
			way.reverse()
			route.append_array(way.slice(1))  # from here to the square in front of the door
			start = walk.entrances.get(inside, {}).get("out", start)
	var path: Array[Vector2i] = []
	if _carting(p):
		path = _cart_path(start, p.goal)
	else:
		path = _straighten(walk.path(start, p.goal))
	if path.is_empty():
		return []
	for k in path.size():
		if k == 0 and not route.is_empty():
			continue  # already in front of the door
		var at := _world(path[k])
		if p.into != 0 and k == path.size() - 1:
			route.append(Vector2(at.x, at.z))
		else:
			route.append(Vector2(at.x + p.offset.x, at.z + p.offset.y))
	if p.into != 0:
		route.append_array(p.post.slice(1))
	return route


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
			if p.get("cargo_text", "") != "":
				p.just = "Putting %s into %s" % [p.cargo_text, _the(p.get("dest", ""))]
			if p.get("token", 0) != 0:
				economy.haulage.deliver(p.token)
			p.token = 0
			p.load = ""
			p.cargo_text = ""
			p.state = "idle"
			p.timer = _rng.randf_range(0.5, 1.5)
		"pickup":
			if not _pick_up(p, p.fetch, p.fetch_kind):
				p.state = "idle"  # somebody else took it
				p.timer = _rng.randf_range(0.5, 2.0)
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
			p.state = "home"
			p.timer = _rng.randf_range(8.0, 20.0) * (2.0 if p.job == "elder" else 1.0)
		"play":
			p.state = "play"
			p.timer = _rng.randf_range(4.0, 12.0)
		_:
			p.state = "idle"
			p.timer = _rng.randf_range(1.0, 4.0)


func _update(p: Dictionary, dt: float) -> void:
	match p.state:
		"walk":
			var route: Array = p.route
			if p.step >= route.size():
				p.cell = p.goal
				_arrive(p)
			else:
				var target := Vector3(route[p.step].x, 0, route[p.step].y)
				var to: Vector3 = target - p.pos
				to.y = 0.0
				if to.length() > 0.05:
					# Turn smoothly towards where the feet are going (no snapping at every square).
					p.heading = lerp_angle(p.get("heading", p.seed), atan2(-to.x, -to.z), clampf(dt * 5.0, 0.0, 1.0))
				var c := territory.cell_at(p.pos)
				var cost: int = walk.cost[territory.cell_index(c)] if territory.in_bounds(c) and walk.cost[territory.cell_index(c)] > 0 else WalkGrid.COST_OPEN
				p.pace = WALK_SPEED * float(WalkGrid.COST_OPEN) / cost  # quicker on roads, slower in fields
				p.pace *= 0.7 if p.job == "elder" else 1.15 if p.job == "child" else CART_PACE if _carting(p) else 1.0
				if p.load != "" and cost != WalkGrid.COST_ROAD and not _carting(p):
					p.pace *= LOADED_OFF_ROAD
				var step: float = p.pace * dt
				if to.length() <= step:
					p.pos = Vector3(target.x, 0, target.z)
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
		var route := _route(p)
		if route.is_empty():
			p.state = "idle"  # nowhere to go from here: try something else soon
			p.timer = _rng.randf_range(1.0, 3.0)
		else:
			p.route = route
			p.step = 0
			p.state = "walk"
	if dt > 0.0:
		for p in _people:
			_update(p, dt)
	queue_redraw()


# --- Drawing -----------------------------------------------------------------------

func _draw() -> void:
	var alpha: float = 1.0 - 0.4 * (rig.eased if rig else 0.0)
	var insides: float = interior_view.amount() if interior_view else 0.0
	for p in _people:
		if _inside_at(p.pos) == 0:
			_draw_person(p, alpha)
		elif insides > 0.01:
			_draw_person(p, alpha * insides)  # under the roof: seen only when the roofs are lifted


## One person from above, facing their heading (0 = north, -z): shadow, body in their clothes,
## arms swinging or working, the load, the head with hair.
func _draw_person(p: Dictionary, alpha: float) -> void:
	var fig := FIGURE * (0.68 if p.job == "child" else 1.0)  # children are smaller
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
	if _carting(p):
		_draw_cart(at + fwd * 1.15, fwd, side, p.load != "", alpha)
	draw_circle(at + Vector2(0.12, 0.14), fig * 1.05, Color(0, 0, 0, 0.28 * alpha))
	# Arms and hands.
	var hand_r := at + side * fig * 0.95 + fwd * fig * (0.35 * sway)
	var hand_l := at - side * fig * 0.95 - fwd * fig * (0.35 * sway)
	var skin: Color = SKIN[k % SKIN.size()]
	if working:
		var swing := 0.5 + 0.5 * sin(_clock * 7.0 + p.seed)
		hand_r = at + (side * 0.4 + fwd * (0.6 + 0.5 * swing)).normalized() * fig * 1.3
	draw_circle(hand_r, fig * 0.28, Color(skin, alpha))
	draw_circle(hand_l, fig * 0.28, Color(skin, alpha))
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
	draw_circle(at, fig, Color(clothes, alpha))
	draw_arc(at, fig, 0.0, TAU, 12, Color(clothes.darkened(0.4), alpha), 0.06)
	if p.load == "log":
		draw_line(at - side * 0.7 - fwd * 0.1, at + side * 0.7 - fwd * 0.1, Color(0.45, 0.3, 0.17, alpha), 0.26)
	elif p.load == "sack":
		draw_circle(at - fwd * fig * 0.75, fig * 0.6, Color(0.8, 0.7, 0.5, alpha))
	elif p.load != "":
		draw_rect(Rect2(at - fwd * fig * 0.8 - Vector2(0.2, 0.2), Vector2(0.4, 0.4)), Color(0.6, 0.58, 0.55, alpha) if p.load == "stone" else Color(0.5, 0.28, 0.18, alpha))
	# Head and hair (a helmet for soldiers).
	var head := at + fwd * fig * 0.12
	draw_circle(head, fig * 0.55, Color(skin, alpha))
	var hair: Color = Color(0.62, 0.63, 0.66) if soldier and p.job != "archer" else HAIR[(k / 7) % HAIR.size()]
	if p.job == "elder":
		hair = Color(0.82, 0.82, 0.8)  # grey with age
	draw_circle(head - fwd * fig * 0.12, fig * 0.48, Color(hair, alpha))


## A handcart pulled ahead of the carter: shafts, a plank bed with sides, two wheels, the load.
func _draw_cart(c: Vector2, fwd: Vector2, side: Vector2, loaded: bool, alpha: float) -> void:
	var wood := Color(0.52, 0.36, 0.2, alpha)
	var dark := Color(0.32, 0.21, 0.12, alpha)
	var half_l := fwd * 0.75
	var half_w := side * 0.5
	var bed := PackedVector2Array([c - half_l - half_w, c + half_l - half_w, c + half_l + half_w, c - half_l + half_w])
	draw_colored_polygon(PackedVector2Array([bed[0] + Vector2(0.15, 0.18), bed[1] + Vector2(0.15, 0.18), bed[2] + Vector2(0.15, 0.18), bed[3] + Vector2(0.15, 0.18)]), Color(0, 0, 0, 0.25 * alpha))
	for s in [-1.0, 1.0]:
		draw_line(c + side * 0.62 * s - fwd * 0.3, c + side * 0.62 * s + fwd * 0.3, Color(0.2, 0.18, 0.16, alpha), 0.16)  # wheels
		draw_line(c - half_l + side * 0.3 * s, c - half_l - fwd * 0.75 + side * 0.25 * s, dark, 0.07)  # shafts to the carter
	draw_colored_polygon(bed, wood)
	draw_polyline(PackedVector2Array([bed[0], bed[1], bed[2], bed[3], bed[0]]), dark, 0.07)
	if loaded:
		for k in 3:
			for j in 2:
				var at := c + fwd * (-0.45 + 0.45 * k) + side * (-0.2 + 0.4 * j)
				draw_circle(at, 0.2, Color(0.8, 0.7, 0.48, alpha))


# --- Helpers -----------------------------------------------------------------------

## The path with its grid staircase taken out: from each point, straight on to the farthest of
## the next few points that can be reached in a straight line over walkable squares no harder
## to cross than the path's own (so nobody leaves a road to cut a corner).
# --- Who is this, and what are they doing -----------------------------------------------

const DOING := {"gardener": "Hoeing the vegetable beds", "forager": "Gathering berries, nuts and herbs in the forest",
		"fisher": "Fishing from the river bank", "hunter": "Stalking game in the forest", "woodcutter": "Felling a tree",
		"forester": "Planting young trees", "quarryman": "Cutting stone from the rock", "miner": "Digging iron ore",
		"builder": "Building"}
## Going to work, by job (else "Walking to the <workplace>").
const GOING := {"farmer": "Walking out to the fields", "gardener": "Walking to the vegetable beds",
		"forager": "Heading into the forest to gather food", "fisher": "Walking to the river to fish",
		"hunter": "Heading into the forest to hunt", "woodcutter": "Walking to the forest to fell trees",
		"forester": "Walking out to plant trees", "quarryman": "Walking to the rock face", "miner": "Walking to the mine",
		"builder": "Going to the building site"}
## Moving on to the next spot once already among the trees.
const IN_FOREST := {"hunter": "Following tracks through the forest", "forager": "Searching the forest for food",
		"forester": "Looking for a clearing to plant"}
## Farmers' work by season (spring, summer, autumn, winter).
const FARM_WORK := ["Sowing seed in the fields", "Weeding the growing crops", "Harvesting the grain with a sickle",
		"Mending fences and clearing ditches"]
## What a worker does at the furniture they stand at (Interiors kinds).
const AT_WORK := {"forge": "Heating iron in the forge", "anvil": "Hammering at the anvil", "oven": "Baking at the oven",
		"millstone": "Grinding grain at the millstone", "loom": "Weaving at the loom", "spin": "Spinning wool",
		"kettle": "Brewing ale in the copper", "vat": "Stirring the brewing vats", "workbench": "Working at the bench",
		"counter": "Serving ale at the counter", "altar": "Leading prayers at the altar", "tanvat": "Soaking hides in the tanning vats",
		"kiln": "Firing the kiln", "mound": "Tending the smouldering charcoal mound", "furnace": "Smelting ore in the furnace",
		"grindstone": "Sharpening blades at the grindstone", "pit": "Sawing logs into planks at the sawpit",
		"block": "Splitting logs", "stonebench": "Dressing stone blocks", "seedlings": "Tending the seedlings",
		"shaft": "Hauling ore up the mine shaft", "cart": "Seeing to the carts"}
## At home, by what they are at.
const AT_HOME := {"bed": "Asleep in bed", "pallet": "Asleep on a straw bed", "bunk": "Asleep in a bunk",
		"hearth": "Warming up by the hearth", "table": "Eating at the table", "bench": "Sitting on the bench",
		"chair": "Sitting in a chair"}
const LOADS := {"log": "timber", "stone": "stone", "ore": "ore", "clay": "clay"}


## The person (Folk id) whose figure is nearest `at` (metres), within `radius`, or 0.
func person_at(at: Vector2, radius: float) -> int:
	var best := 0
	var best_d := radius * radius
	var insides: float = interior_view.amount() if interior_view else 0.0
	for p in _people:
		if insides < 0.5 and _inside_at(p.pos) != 0:
			continue  # hidden under a roof
		var d := Vector2(p.pos.x, p.pos.z).distance_squared_to(at)
		if d < best_d:
			best_d = d
			best = p.pid
	return best


## Where the person's figure is (metres), or null when they have no figure.
func position_of(pid: int):
	for p in _people:
		if p.pid == pid:
			return Vector2(p.pos.x, p.pos.z)
	return null


## What the person is doing right now, in words, as exactly as the figure shows it
## ("Carrying 12 meat and 2 hides to the Granary - 40 m to go").
func activity(pid: int) -> String:
	var p: Dictionary = {}
	for q in _people:
		if q.pid == pid:
			p = q
			break
	if p.is_empty():
		return ""
	var text := _doing(p)
	if p.state == "walk":
		var left := _distance_left(p)
		if left >= 6.0:
			text += " - %d m to go" % (roundi(left / 5.0) * 5)
	return text


func _doing(p: Dictionary) -> String:
	var place_name := ""
	if not p.place.is_empty() and p.place.get("id", 0) != 0:
		place_name = territory.piece_name(p.place.id)
	var then: String = p.get("then", "")
	var carter: bool = _carting(p)
	var kind: String = Catalog.JOBS.get(p.job, {}).get("kind", "")
	var dest: String = p.get("dest", "")
	if p.state == "walk" or p.state == "wait":
		match then:
			"deliver":
				var what: String = p.cargo_text if p.get("cargo_text", "") != "" else _load_name(p)
				return "%s %s to %s" % ["Driving the cart with" if carter else "Carrying", what, _the(dest) if dest != "" else "the store"]
			"pickup":
				var from: int = p.get("fetch", -1)
				var where := "the fields" if from == Haulage.FIELDS else _the(territory.piece_name(from)) if from > 0 else "a workplace"
				var good := _pile_good(from)
				return "%s %s to fetch %s" % ["Driving the cart to" if carter else "Going to", where, good if good != "" else "goods"]
			"work":
				if p.job == "herder":
					return "Going out to the %s" % _herd_animal(p)
				var c := territory.cell_at(p.pos)
				var in_forest := territory.in_bounds(c) and territory.ground[territory.cell_index(c)] == Territory.Ground.FOREST
				if in_forest and IN_FOREST.has(p.job):
					return IN_FOREST[p.job]
				if GOING.has(p.job):
					return GOING[p.job]
				return "Walking to %s" % _the(place_name) if place_name != "" else "Going to work"
			"drill":
				return "Going to train at the archery range" if p.job == "archer" else "Going to train on the training yard"
			"guard":
				return "Going to stand guard"
			"chat":
				return "Going to the market square to meet people"
			"home":
				return "Going home to %s" % _the(dest) if dest != "" else "Going to the manor (no home yet)"
			"play":
				return "Running off to play"
			"idle":
				if p.job == "carter" and not carter and _inside_at(p.pos) == 0:
					return "Walking back to %s" % _the(place_name) if place_name != "" else "Walking back"
				if carter and _inside_at(p.pos) == 0:
					return "Taking the cart back to %s" % _the(place_name) if place_name != "" else "Taking the cart back"
				if p.job == "carter":
					return "Waiting at %s for goods to carry" % _the(place_name)
		return "Walking"
	match p.state:
		"work":
			if p.job == "farmer":
				return FARM_WORK[estate.season()]
			if p.job == "herder":
				return "Watching over the %s" % _herd_animal(p)
			if AT_WORK.has(p.get("spot_kind", "")):
				var making := PackedStringArray()
				for good in Catalog.JOBS.get(p.job, {}).get("out", {}):
					making.append(Catalog.good_name(good).to_lower())
				var text: String = AT_WORK[p.spot_kind] + (" in " + _the(place_name) if place_name != "" else "")
				return text + (" - making %s" % " and ".join(making) if not making.is_empty() else "")
			if DOING.has(p.job):
				return DOING[p.job]
			return "Working at %s" % _the(place_name) if place_name != "" else "Working"
		"drill":
			return "Shooting at the butts on the archery range" if p.job == "archer" else "Drilling with spear and shield on the training yard"
		"guard":
			var at := territory.building_at(p.cell)
			return "Standing guard%s" % (" at " + _the(territory.piece_name(at)).to_lower() if at != 0 else "")
		"chat":
			return "Talking with neighbours at the market"
		"home":
			var at_home: String = AT_HOME.get(p.get("spot_kind", ""), "Resting at home" if p.job == "elder" else "At home")
			if p.job == "child" and at_home.begins_with("Asleep"):
				at_home = "Napping"
			return at_home + (" in " + _the(dest) if dest != "" else "")
		"play":
			return "Playing near home" if p.get("then", "") == "play" else "Playing"
	if p.get("just", "") != "":
		return p.just
	if p.job == "carter":
		return "Waiting at %s for goods to carry" % _the(place_name) if place_name != "" else "Waiting for goods to carry"
	return "Taking a short rest"


## "the Granary", "the manor": names of places read in a sentence.
func _the(name: String) -> String:
	if name == "" or name.begins_with("the "):
		return name
	return "the " + name


## The good most of a pile is (for "to fetch grain").
func _pile_good(source: int) -> String:
	var pile: Dictionary = economy.haulage.piles.get(source, {})
	var best := ""
	var most := 0.0
	for good in pile:
		if pile[good] > most:
			most = pile[good]
			best = good
	return Catalog.good_name(best).to_lower() if best != "" else ""


func _herd_animal(p: Dictionary) -> String:
	var id: int = p.place.get("id", 0) if not p.place.is_empty() else 0
	var animal: String = Blueprints.CATALOG.get(territory.preset_of(id), {}).get("animal", "herd") if id != 0 else "herd"
	return {"sheep": "sheep", "cattle": "cattle", "pigs": "pigs"}.get(animal, "herd")


## Metres left along the person's route.
func _distance_left(p: Dictionary) -> float:
	var route: Array = p.get("route", [])
	var at := Vector2(p.pos.x, p.pos.z)
	var d := 0.0
	for k in range(p.step, route.size()):
		d += at.distance_to(route[k])
		at = route[k]
	return d


func _load_name(p: Dictionary) -> String:
	if LOADS.has(p.load):
		return LOADS[p.load]
	var out: Dictionary = Catalog.JOBS.get(p.job, {}).get("out", {})
	if p.load == "sack" and not out.is_empty():
		return Catalog.good_name(out.keys()[0]).to_lower()
	return "goods"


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


## A forest square within r of c (hunters and foragers go into the trees), else somewhere near.
func _forest_near(c: Vector2i, r: int) -> Vector2i:
	for k in 40:
		var o := _near(c, r)
		if territory.ground[territory.cell_index(o)] == Territory.Ground.FOREST and walk.is_walkable(o):
			return o
	return _near(c, mini(r, 10))


func _near(c: Vector2i, r: int) -> Vector2i:
	var o := c + Vector2i(_rng.randi_range(-r, r), _rng.randi_range(-r, r))
	return Vector2i(clampi(o.x, 1, territory.size - 2), clampi(o.y, 1, territory.size - 2))


func _pick(list: Array, fallback: Vector2i) -> Vector2i:
	return list[_rng.randi_range(0, list.size() - 1)] if not list.is_empty() else fallback
