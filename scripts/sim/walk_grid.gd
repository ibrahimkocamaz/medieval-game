class_name WalkGrid
extends RefCounted
## Where people can walk, and how far things are on foot. Built from the Territory:
## built walls, palisades, towers and buildings are in the way, water too (except bridges);
## gates let people through and roads are quicker. Used for:
## - paths for the villagers (AStarGrid2D),
## - each building's door (Territory.entrance_of): a building whose door can't be reached
##   is cut off and doesn't work,
## - walking distance from every square to the nearest store (food stores, goods stores),
##   which sets how much time workers lose carrying their goods there (Economy).

signal rebuilt

## Effort to cross one square (2 m). 0 = can't.
const COST_ROAD := 2
const COST_OPEN := 3
const COST_FIELD := 4
const COST_PASTURE := 5
const COST_FOREST := 6
const COST_ROCK := 10
const MAX_COST := 10
const FAR := 1 << 29  # not reachable

var territory: Territory
var astar := AStarGrid2D.new()
var road_astar := AStarGrid2D.new()  # carts: only built roads, gates and bridges ON THE NETWORK
## 1 for built road / gate / bridge squares joined to the road network: the roads that leave
## the map (the old road) or reach the manor door. Only these count as "a road" (Ibrahim 25 Dec).
var network := PackedByteArray()
var cost := PackedByteArray()
var version := 0  # goes up with every rebuild
var entrances := {}  # piece id -> Territory.entrance_of result ({} = cut off)
## Walking effort from each square to the nearest store of each kind ("food", "goods").
var distance := {}
var stores := {}  # "food" / "goods" -> the squares goods are delivered to
var _dirty := true
var _cooldown := 0.0


func _init(t: Territory) -> void:
	territory = t
	var n := t.size
	astar.region = Rect2i(0, 0, n, n)
	astar.cell_size = Vector2.ONE
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	road_astar.region = Rect2i(0, 0, n, n)
	road_astar.cell_size = Vector2.ONE
	road_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	road_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	road_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	road_astar.update()
	road_astar.fill_solid_region(road_astar.region, true)
	cost.resize(n * n)
	cost.fill(255)  # so the first rebuild sets every square
	t.plans_changed.connect(mark_dirty)
	t.land_changed.connect(func(_cells): mark_dirty())


func mark_dirty() -> void:
	_dirty = true


## Rebuilds at most twice a second (painting a stroke changes the plans many times).
func update(delta: float) -> void:
	_cooldown -= delta
	if _dirty and _cooldown <= 0.0:
		_cooldown = 0.5
		rebuild()


func rebuild() -> void:
	_dirty = false
	var t := territory
	var n := t.size
	for i in n * n:
		var c := Vector2i(i % n, i / n)
		var k := _square_cost(i, c)
		if k != cost[i]:
			cost[i] = k
			astar.set_point_solid(c, k == 0)
			if k != COST_ROAD:
				road_astar.set_point_solid(c, true)
			if k > 0:
				astar.set_point_weight_scale(c, float(k) / COST_OPEN)
	_find_network()
	entrances.clear()
	for id in t.piece_ids():
		if t.plans[t.cell_index(t.piece_cells(id)[0])] in [Territory.Plan.BUILDING, Territory.Plan.ZONE]:
			entrances[id] = t.entrance_of(id)
	for kind in ["food", "goods", "arms"]:
		stores[kind] = _store_squares(kind)
		distance[kind] = _distances(stores[kind])
	version += 1
	rebuilt.emit()


## Marks the road squares joined to the network (roads leaving the map edge, and the road at
## the manor door) and keeps carts off the others.
func _find_network() -> void:
	var n := territory.size
	var old := network
	network = PackedByteArray()
	network.resize(n * n)
	var stack := PackedInt32Array()
	for k in n:
		for c in [Vector2i(k, 0), Vector2i(k, n - 1), Vector2i(0, k), Vector2i(n - 1, k)]:
			if cost[c.y * n + c.x] == COST_ROAD:
				stack.append(c.y * n + c.x)
	var door := territory.manor_door()
	for d in [Vector2i.ZERO, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var c: Vector2i = door + d
		if territory.in_bounds(c) and cost[c.y * n + c.x] == COST_ROAD:
			stack.append(c.y * n + c.x)
	while not stack.is_empty():
		var i := stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		if network[i] == 1:
			continue
		network[i] = 1
		var x := i % n
		for j in [i - 1 if x > 0 else -1, i + 1 if x < n - 1 else -1, i - n, i + n]:
			if j >= 0 and j < n * n and network[j] == 0 and cost[j] == COST_ROAD:
				stack.append(j)
	for i in n * n:
		if cost[i] == COST_ROAD or (old.size() == n * n and old[i] == 1):
			road_astar.set_point_solid(Vector2i(i % n, i / n), network[i] == 0)


## True if one of these squares (a building) has a side on a road of the network.
func touches_network(cells: Array) -> bool:
	var own := {}
	for c in cells:
		own[c] = true
	for c in cells:
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var m: Vector2i = c + d
			if not own.has(m) and is_road(m):
				return true
	return false


func _square_cost(i: int, c: Vector2i) -> int:
	var t := territory
	if not t.walkable(c):
		return 0
	var p := t.plans[i]
	var built := t.is_built(i)
	if (p == Territory.Plan.ROAD or p == Territory.Plan.GATE) and built:
		return COST_ROAD
	if p == Territory.Plan.FIELD and built:
		return COST_FIELD
	if p == Territory.Plan.PASTURE and built:
		return COST_PASTURE
	match t.ground[i]:
		Territory.Ground.FOREST: return COST_FOREST
		Territory.Ground.ROCK: return COST_ROCK
	return COST_OPEN


## The squares goods are delivered to: in front of the manor door, store buildings, and
## (for goods) every square of a stockyard.
func _store_squares(kind: String) -> Array[Vector2i]:
	var t := territory
	var out: Array[Vector2i] = [t.manor_door()]
	for id in entrances:
		if entrances[id].is_empty() or not t.is_piece_built(id):
			continue
		var piece: Dictionary = Blueprints.CATALOG.get(t.preset_of(id), {})
		if piece.get("storage", {}).has(kind):
			out.append(entrances[id].out)
		elif kind == "goods" and piece.has("storage_per_square"):
			for c in t.piece_cells(id):
				out.append(c)
	return out


## Walking effort from the nearest of `sources` to every square (Dial's algorithm:
## a shortest-path search with whole-number costs, using one bucket per distance).
func _distances(sources: Array[Vector2i]) -> PackedInt32Array:
	var n := territory.size
	var dist := PackedInt32Array()
	dist.resize(n * n)
	dist.fill(FAR)
	var buckets: Array[PackedInt32Array] = []
	for k in MAX_COST + 1:
		buckets.append(PackedInt32Array())
	var pending := 0
	for c in sources:
		if territory.in_bounds(c):
			var i := c.y * n + c.x
			dist[i] = 0
			buckets[0].append(i)
			pending += 1
	var current := 0
	while pending > 0:
		var slot := current % (MAX_COST + 1)
		var bucket := buckets[slot]
		buckets[slot] = PackedInt32Array()
		pending -= bucket.size()
		for i in bucket:
			if dist[i] != current:
				continue  # reached more cheaply since
			var x := i % n
			for j in [i - 1 if x > 0 else -1, i + 1 if x < n - 1 else -1, i - n, i + n]:
				if j < 0 or j >= n * n:
					continue
				var k := cost[j]
				if k == 0:
					continue
				var d := current + k
				if d < dist[j]:
					dist[j] = d
					buckets[d % (MAX_COST + 1)].append(j)
					pending += 1
		current += 1
	return dist


## Walking effort from square c to the nearest store of this kind (FAR if there is no way).
func to_store(kind: String, c: Vector2i) -> int:
	var d: PackedInt32Array = distance.get(kind, PackedInt32Array())
	if d.is_empty() or not territory.in_bounds(c):
		return FAR
	return d[territory.cell_index(c)]


## A walking path between two squares (empty if there is none).
func path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if not astar.is_in_boundsv(from) or not astar.is_in_boundsv(to):
		return []
	return astar.get_id_path(from, to, true)


## The delivery square of the store of this kind nearest to c BY WALKING (around walls,
## through gates; Ibrahim 25 Dec: people took meat to the manor behind the wall because it
## looked closer). Follows the walking-distance field downhill to the store it came from.
func nearest_store(kind: String, c: Vector2i) -> Vector2i:
	var d: PackedInt32Array = distance.get(kind, PackedInt32Array())
	var t := territory
	if not d.is_empty() and t.in_bounds(c) and d[t.cell_index(c)] < FAR:
		var at := c
		var n := t.size
		for step in n * n:
			var here := d[t.cell_index(at)]
			if here == 0:
				return at
			var best := at
			var best_d := here
			for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var m: Vector2i = at + dir
				if t.in_bounds(m) and d[t.cell_index(m)] < best_d:
					best_d = d[t.cell_index(m)]
					best = m
			if best == at:
				break
			at = best
	var best_s := t.manor_door()  # no way there: the nearest as the crow flies
	var best_c := INF
	for s in stores.get(kind, []):
		var dc := Vector2(s).distance_squared_to(Vector2(c))
		if dc < best_c:
			best_c = dc
			best_s = s
	return best_s


## A cart's path along roads between two road squares (empty if there is none).
func road_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if not is_road(from) or not is_road(to):
		return []
	return road_astar.get_id_path(from, to)


func is_road(c: Vector2i) -> bool:
	return road_astar.is_in_boundsv(c) and not road_astar.is_point_solid(c)


## c if it is a road square, else a road square next to it, else (-1, -1).
func road_next_to(c: Vector2i) -> Vector2i:
	if is_road(c):
		return c
	for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		if is_road(c + d):
			return c + d
	return Vector2i(-1, -1)


## The road square beside a piece nearest its door, where a cart stops ((-1, -1) = no road).
func cart_stop(id: int) -> Vector2i:
	var door: Dictionary = entrances.get(id, {})
	var near: Vector2i = door.get("out", Vector2i(-1, -1))
	var best := road_next_to(near) if near.x >= 0 else Vector2i(-1, -1)
	if best.x >= 0:
		return best
	var best_d := INF
	for c in territory.piece_cells(id):
		for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var n: Vector2i = c + d
			if is_road(n):
				var dist := Vector2(n).distance_squared_to(Vector2(near if near.x >= 0 else c))
				if dist < best_d:
					best_d = dist
					best = n
	return best


func is_walkable(c: Vector2i) -> bool:
	return astar.is_in_boundsv(c) and not astar.is_point_solid(c)


## The nearest walkable square to c (c itself if it is walkable), searching outwards.
func nearest_walkable(c: Vector2i, radius := 6) -> Vector2i:
	if is_walkable(c):
		return c
	for r in range(1, radius + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) == r and is_walkable(c + Vector2i(dx, dy)):
					return c + Vector2i(dx, dy)
	return c
