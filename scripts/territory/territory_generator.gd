class_name TerritoryGenerator
extends RefCounted
## Creates the starting land: a flat valley where the lord makes camp (manor_rect = the camp's spot), hills,
## forests, a river along the east and mountains to the north, an old road leading south
## off the map. Same seed = same land.


static func river_x(y: float, map_size: int) -> float:
	return map_size * 0.74 + sin(y * 0.021) * 18.0 + sin(y * 0.063 + 1.7) * 7.0


static func generate(t: Territory, map_seed: int, map_size: int) -> void:
	t.map_seed = map_seed
	t.size = map_size
	var n := map_size + 1
	var centre := Vector2(map_size * 0.42, map_size * 0.55)
	t.manor_rect = Rect2i(int(centre.x) - 3, int(centre.y) - 2, 7, 5)

	var hills := FastNoiseLite.new()
	hills.seed = map_seed
	hills.frequency = 0.008
	hills.fractal_octaves = 4
	var detail := FastNoiseLite.new()
	detail.seed = map_seed + 1
	detail.frequency = 0.05

	t.heights.resize(n * n)
	for y in n:
		for x in n:
			var h := 3.0 + hills.get_noise_2d(x, y) * 12.0 + detail.get_noise_2d(x, y) * 0.5
			if h < 1.0:
				h = 1.0 + (h - 1.0) * 0.15  # mostly keep land above water; rare ponds
			# Mountains rise along the northern edge.
			var north := 1.0 - float(y) / map_size
			h += pow(maxf(0.0, north - 0.72), 2.0) * 500.0
			# A flat valley floor around the manor.
			var d := Vector2(x, y).distance_to(centre) / map_size
			h = lerpf(2.5 + detail.get_noise_2d(x, y) * 0.3, h, smoothstep(0.07, 0.22, d))
			# The river carves its bed.
			var rd := absf(x - river_x(y, map_size))
			h = lerpf(-1.8, h, smoothstep(2.5, 12.0, rd))
			t.heights[y * n + x] = h

	# The manor stands on levelled ground.
	var pad := t.manor_rect.grow(2)
	for y in range(pad.position.y, pad.end.y + 1):
		for x in range(pad.position.x, pad.end.x + 1):
			t.heights[y * n + x] = 2.6

	var forest := FastNoiseLite.new()
	forest.seed = map_seed + 2
	forest.frequency = 0.025
	forest.fractal_octaves = 3

	var cells := map_size * map_size
	t.ground.resize(cells)
	t.structures.resize(cells)
	t.structures.fill(0)
	t.init_plan_data()
	for y in map_size:
		for x in map_size:
			var a := t.corner_height(x, y)
			var b := t.corner_height(x + 1, y)
			var c := t.corner_height(x, y + 1)
			var e := t.corner_height(x + 1, y + 1)
			var avg := (a + b + c + e) / 4.0
			var slope := maxf(maxf(a, b), maxf(c, e)) - minf(minf(a, b), minf(c, e))
			var d := Vector2(x, y).distance_to(centre) / map_size
			var g := Territory.Ground.GRASS
			if avg < t.water_level + 0.05:
				g = Territory.Ground.WATER
			elif slope > 2.2 or avg > 24.0:
				g = Territory.Ground.ROCK
			elif avg < 0.45:
				g = Territory.Ground.SAND
			elif d > 0.1 and forest.get_noise_2d(x, y) + avg * 0.012 > 0.12:
				g = Territory.Ground.FOREST
			t.ground[y * map_size + x] = g

	add_deposits(t)
	add_clay(t)
	add_fertility(t)
	add_reserves(t)
	add_camp(t)


## How much each square holds (PROPOSED): forest timber, rock stone, iron ore.
static func add_reserves(t: Territory) -> void:
	var n := t.size * t.size
	t.reserves.resize(n)
	t.ore.resize(n)
	for i in n:
		match t.ground[i]:
			Territory.Ground.FOREST: t.reserves[i] = Economy.RESERVE_TIMBER
			Territory.Ground.ROCK: t.reserves[i] = Economy.RESERVE_STONE
			_: t.reserves[i] = 0.0
		t.ore[i] = Economy.RESERVE_IRON if t.deposits[i] == Territory.Deposit.IRON else 0.0


## Iron veins: a few patches, mostly in rocky hills, with one within reach of the village.
static func add_deposits(t: Territory) -> void:
	var n := t.size
	t.deposits.resize(n * n)
	t.deposits.fill(Territory.Deposit.NONE)
	var rng := RandomNumberGenerator.new()
	rng.seed = t.map_seed + 11
	var manor := t.manor_rect.get_center()
	var candidates: Array[Vector2i] = []
	for y in range(4, n - 4, 3):
		for x in range(4, n - 4, 3):
			var c := Vector2i(x, y)
			var i := t.cell_index(c)
			if t.ground[i] == Territory.Ground.ROCK or t.cell_center(c).y > 9.0:
				candidates.append(c)
	var centres: Array[Vector2i] = []
	# One vein in the hills nearest to the village (but not right on top of it).
	var best := Vector2i(-1, -1)
	var best_d := INF
	for c in candidates:
		var d := c.distance_to(manor)
		if d > 35.0 and d < best_d:
			best_d = d
			best = c
	if best.x >= 0:
		centres.append(best)
	# A few more, spread out.
	for k in range(candidates.size() - 1, 0, -1):  # shuffle with the seeded generator: same map every time
		var j := rng.randi_range(0, k)
		var tmp := candidates[k]
		candidates[k] = candidates[j]
		candidates[j] = tmp
	for c in candidates:
		if centres.size() >= 6:
			break
		var far := true
		for o in centres:
			far = far and c.distance_to(o) > 35.0
		if far:
			centres.append(c)
	var shape := FastNoiseLite.new()
	shape.seed = t.map_seed + 12
	shape.frequency = 0.25
	for centre in centres:
		var radius := rng.randf_range(3.0, 5.5)
		for y in range(centre.y - 7, centre.y + 8):
			for x in range(centre.x - 7, centre.x + 8):
				var c := Vector2i(x, y)
				if not t.in_bounds(c) or t.ground[t.cell_index(c)] == Territory.Ground.WATER:
					continue
				if c.distance_to(centre) < radius + shape.get_noise_2d(x, y) * 2.0:
					t.deposits[t.cell_index(c)] = Territory.Deposit.IRON


## The new start (Ibrahim 25 Dec): the lord lost his home and arrives with ten trusted people
## and a cart of supplies on empty land. Their camp (tents and the cart: homes and stores) stands
## on a cleared patch of the valley, where the old road from the south ends. The first thing to
## build is the manor hall (BuildMode), then rooms onto it, fields, houses.
static func add_camp(t: Territory) -> void:
	var o := t.manor_rect.position
	_clear(t, t.manor_rect.grow(12))
	_place(t, "camp", 0, o)
	var door := Vector2i(o.x + 2, o.y + 4)  # in front of the camp's door (the middle of its south side)
	var road: Array[Vector2i] = []
	for y in range(door.y, t.size):
		road.append(Vector2i(door.x, y))
	_build(t, road, Territory.Plan.ROAD)


## The old walled-town start (replaced 25 Dec, kept for reference): the lordship the lord takes over (Ibrahim: an ongoing lordship, the bare minimum, but a
## small settlement already there, walled, with a small castle):
## - a small castle: the manor is its keep, inside a curtain wall with a round tower at each
##   corner and a gatehouse opening into the town,
## - the town south of it, walled in stone, joined to the castle, round towers at the
##   corners, a gatehouse where the old road leaves (south, off the map) and a gate in the
##   west wall onto the road to the fields,
## - inside: houses and cottages along the road (4 cottages + 5 houses = 64 homes, for the 50 people of Estate.START_PEOPLE
##   with room to grow), two wells, a granary by the west gate, a small market square,
## - outside the west gate: one ploughed field for 8 farmers.
## All of it is real, built pieces: it can be demolished, extended and defended.
static func add_village(t: Territory) -> void:
	var door := t.manor_door()
	var castle := Rect2i(door.x - 7, door.y - 9, 15, 13)  # its south wall is the town's north wall
	var town := Rect2i(door.x - 20, door.y + 3, 41, 37)
	_clear(t, castle)
	_clear(t, town)
	# Roads first: walls are not built across them; the gates go there.
	var road: Array[Vector2i] = []
	for y in range(door.y, t.size):
		road.append(Vector2i(door.x, y))
	for x in range(door.x - 34, door.x):
		road.append(Vector2i(x, door.y + 22))
		road.append(Vector2i(x, door.y + 23))
	_build(t, road, Territory.Plan.ROAD)
	_build(t, _ring(castle), Territory.Plan.WALL)
	_build(t, _ring(town), Territory.Plan.WALL)
	for r in [castle, town]:
		for corner in [r.position, Vector2i(r.end.x - 1, r.position.y), Vector2i(r.position.x, r.end.y - 1), r.end - Vector2i.ONE]:
			_place(t, "round_tower", 0, corner - Vector2i.ONE)
	_place(t, "gatehouse", 0, Vector2i(door.x - 1, castle.end.y - 1))  # castle gate, into the town
	_place(t, "gatehouse", 0, Vector2i(door.x - 1, town.end.y - 1))  # town gate, on the old road
	_place(t, "gate", 1, Vector2i(town.position.x, door.y + 22))  # west gate, to the fields
	# Every building touches a road (Ibrahim: buildings are built touching a road). Life-size
	# buildings with insides (Ibrahim 25 Dec): cottage 8x6 m (6 people), house 10x8 m (8 people).
	# North of the crossroads, along the road from the castle gate.
	_place(t, "cottage", 1, door + Vector2i(1, 5))  # doors facing the road (west)
	_place(t, "house", 1, door + Vector2i(1, 10))
	_place(t, "cottage", 1, door + Vector2i(1, 16))
	_place(t, "well", 0, door + Vector2i(1, 20))
	_place(t, "cottage", 3, door + Vector2i(-3, 5))  # doors facing the road (east)
	_place(t, "house", 3, door + Vector2i(-4, 10))
	# South of the crossroads, along the road to the town gate.
	_place(t, "house", 1, door + Vector2i(1, 25))  # doors facing the road (west)
	_place(t, "house", 1, door + Vector2i(1, 31))
	_place(t, "well", 0, door + Vector2i(1, 36))
	_place(t, "house", 3, door + Vector2i(-4, 25))  # doors facing the road (east)
	_place(t, "cottage", 3, door + Vector2i(-3, 31))
	_place(t, "granary", 0, Vector2i(town.position.x + 2, door.y + 18))  # door onto the west road
	# A small market square on the west road, where villagers without work meet.
	var market := t.create_piece("market_square", 0)
	var square: Array[Vector2i] = []
	for y in range(door.y + 24, door.y + 31):
		for x in range(door.x - 14, door.x - 6):
			square.append(Vector2i(x, y))
	_build(t, square, Territory.Plan.ZONE, market)
	var field_rect := Rect2i(door.x - 39, door.y + 25, 16, 10)  # 160 squares: 8 farmers
	_clear(t, field_rect)
	var field: Array[Vector2i] = []
	for y in range(field_rect.position.y, field_rect.end.y):
		for x in range(field_rect.position.x, field_rect.end.x):
			field.append(Vector2i(x, y))
	_build(t, field, Territory.Plan.FIELD)


## The squares along the edge of a rectangle.
static func _ring(r: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for x in range(r.position.x, r.end.x):
		out.append(Vector2i(x, r.position.y))
		out.append(Vector2i(x, r.end.y - 1))
	for y in range(r.position.y + 1, r.end.y - 1):
		out.append(Vector2i(r.position.x, y))
		out.append(Vector2i(r.end.x - 1, y))
	return out


## Inside the walls the land was cleared long ago.
static func _clear(t: Territory, r: Rect2i) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			if t.in_bounds(c) and t.ground[t.cell_index(c)] == Territory.Ground.FOREST:
				t.ground[t.cell_index(c)] = Territory.Ground.GRASS
				t.reserves[t.cell_index(c)] = 0.0


## A finished ready-made piece with its top-left square at `origin`.
static func _place(t: Territory, key: String, rot: int, origin: Vector2i) -> void:
	var cells: Array[Vector2i] = []
	for c in Blueprints.cells(key, rot):
		cells.append(c + origin)
	_build(t, cells, Blueprints.CATALOG[key].kind, t.create_piece(key, rot))


## Plans these squares and marks them built, clearing any forest first.
static func _build(t: Territory, cells: Array[Vector2i], plan: int, piece := 0) -> void:
	for c in cells:
		var i := t.cell_index(c)
		if t.ground[i] == Territory.Ground.FOREST:
			t.ground[i] = Territory.Ground.GRASS
			t.reserves[i] = 0.0
	t.paint(cells, plan, 0, piece)
	for c in cells:
		if t.plans[t.cell_index(c)] == plan:
			t.set_progress(t.cell_index(c), 1.0)


## Clay in the river banks (for clay pits and brick kilns); it doesn't run out.
static func add_clay(t: Territory) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = t.map_seed + 21
	noise.frequency = 0.06
	for y in t.size:
		var rx := river_x(y, t.size)
		for x in range(maxi(0, int(rx) - 12), mini(t.size, int(rx) + 13)):
			var i := y * t.size + x
			var d := absf(x - rx)
			if d > 4.0 and d < 11.0 and t.ground[i] in [Territory.Ground.GRASS, Territory.Ground.SAND] \
					and t.deposits[i] == Territory.Deposit.NONE and noise.get_noise_2d(x, y) > 0.05:
				t.deposits[i] = Territory.Deposit.CLAY


## Soil quality: best in the low river meadows, poorer up the hills; rock and sand are poor.
static func add_fertility(t: Territory) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = t.map_seed + 31
	noise.frequency = 0.02
	t.fertility.resize(t.size * t.size)
	for y in t.size:
		var rx := river_x(y, t.size)
		for x in t.size:
			var i := y * t.size + x
			var f := 0.6 + noise.get_noise_2d(x, y) * 0.35  # 0.4 .. 1.4 times the usual harvest
			f += 0.25 * (1.0 - smoothstep(6.0, 40.0, absf(x - rx)))  # river meadows
			f -= clampf((t.cell_center(Vector2i(x, y)).y - 4.0) * 0.03, 0.0, 0.4)  # hills
			if t.ground[i] in [Territory.Ground.ROCK, Territory.Ground.SAND]:
				f -= 0.3
			t.fertility[i] = int(clampf(f, 0.0, 1.0) * 255.0)
