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
