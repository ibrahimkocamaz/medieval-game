class_name TerritoryGenerator
extends RefCounted
## Creates the starting land: a flat valley with the manor, hills, forests,
## a river along the east and mountains to the north. Same seed = same land.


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

	for y in range(t.manor_rect.position.y, t.manor_rect.end.y):
		for x in range(t.manor_rect.position.x, t.manor_rect.end.x):
			t.structures[y * map_size + x] = 1
			t.ground[y * map_size + x] = Territory.Ground.GRASS
	add_village_fields(t)
	add_deposits(t)
	add_reserves(t)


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


## The old village's fields, already ploughed, so the people can eat from day one.
## Also used to give saves from before the economy existed their fields.
static func add_village_fields(t: Territory) -> void:
	var fields := Rect2i(t.manor_rect.position.x - 32, t.manor_rect.end.y + 4, 26, 18)
	for y in range(fields.position.y, fields.end.y):
		for x in range(fields.position.x, fields.end.x):
			var i := y * t.size + x
			if x < 0 or t.plans[i] != Territory.Plan.NONE or t.structures[i] != 0:
				continue
			if t.ground[i] in [Territory.Ground.GRASS, Territory.Ground.FOREST]:
				t.ground[i] = Territory.Ground.GRASS
				t.plans[i] = Territory.Plan.FIELD
				t.set_progress(i, 1.0)
