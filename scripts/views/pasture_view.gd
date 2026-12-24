extends Node2D
## The animals of each barn grazing on their pasture, drawn on the 2D map from above (the fence is
## drawn by the map shader). Each animal wanders a few squares at a time and grazes a while.
## World units are metres: x = east, y = south.

## How each kind of animal moves (metres per second at 1x) and how long it grazes in one place.
const PACE := {"sheep": 0.5, "cattle": 0.5, "pigs": 0.45}
const GRAZE := Vector2(4.0, 12.0)
## Body (length, width) in metres and colours, by kind.
const LOOK := {
	"sheep": {"body": Vector2(1.2, 0.8), "coat": Color(0.93, 0.91, 0.85), "head": Color(0.18, 0.16, 0.15)},
	"cattle": {"body": Vector2(2.1, 0.9), "coat": Color(0.55, 0.36, 0.22), "head": Color(0.42, 0.27, 0.17)},
	"pigs": {"body": Vector2(1.3, 0.75), "coat": Color(0.92, 0.68, 0.62), "head": Color(0.85, 0.6, 0.55)},
}

var territory: Territory
var economy: Economy
var estate: Estate
var rig
var _animals := {}  # barn piece id -> [{"pos", "target", "timer", "seed", "facing"}]
var _rng := RandomNumberGenerator.new()
var _clock := 0.0


func setup(t: Territory, eco: Economy, e: Estate, _c: Construction) -> void:
	territory = t
	economy = eco
	estate = e
	_rng.seed = 11


func _process(delta: float) -> void:
	if economy == null:
		return
	economy.recount_if_needed()
	var dt := delta * estate.speed()
	_clock += dt
	_sync_animals()
	_move_animals(dt)
	queue_redraw()


## Keeps as many animals in each barn's pasture as the economy says it holds.
func _sync_animals() -> void:
	var alive := {}
	for p in economy.pastures:
		for b in p.barns:
			alive[b.id] = true
			var herd: Array = _animals.get(b.id, [])
			var count := int(b.animals)  # the herd grows in fractions as it breeds: whole animals only
			while herd.size() > count:
				herd.pop_back()
			while herd.size() < count:
				var at := _spot(p.cells, Vector2.INF)
				herd.append({"pos": at, "target": at, "timer": _rng.randf_range(0.0, GRAZE.y), "seed": _rng.randf() * 100.0})
			_animals[b.id] = herd
	for id in _animals.keys():
		if not alive.has(id):
			_animals.erase(id)


## A grazing spot on the pasture: near `near` (a few squares) when given, so animals
## wander rather than cross the whole field at once.
func _spot(cells: Array, near: Vector2) -> Vector2:
	var pick: Vector2i = cells[_rng.randi_range(0, cells.size() - 1)]
	if near != Vector2.INF:
		var here := Vector2i((near / Territory.CELL_SIZE).floor())
		for k in 24:
			var c: Vector2i = cells[_rng.randi_range(0, cells.size() - 1)]
			if c.distance_squared_to(here) <= 16:
				pick = c
				break
	return (Vector2(pick) + Vector2(0.5, 0.5)) * Territory.CELL_SIZE + Vector2(_rng.randf_range(-0.7, 0.7), _rng.randf_range(-0.7, 0.7))


func _move_animals(dt: float) -> void:
	for p in economy.pastures:
		for b in p.barns:
			var pace: float = PACE[b.animal]
			for a in _animals.get(b.id, []):
				var to: Vector2 = a.target - a.pos
				if to.length() > 0.05:
					a.pos += to.normalized() * minf(pace * dt, to.length())
					a.facing = to.angle()
				else:
					a.timer -= dt
					if a.timer <= 0.0:
						a.timer = _rng.randf_range(GRAZE.x, GRAZE.y)
						a.target = _spot(p.cells, a.pos)


func _draw() -> void:
	var alpha: float = 1.0 - 0.4 * (rig.eased if rig else 0.0)
	for p in economy.pastures if economy else []:
		for b in p.barns:
			var look: Dictionary = LOOK[b.animal]
			for a in _animals.get(b.id, []):
				_draw_animal(a, look, b.animal, alpha)


## An animal from above: shadow, body, head (dipping while it grazes), legs stepping as it walks.
func _draw_animal(a: Dictionary, look: Dictionary, kind: String, alpha: float) -> void:
	var dir := Vector2.from_angle(a.get("facing", a.seed))
	var side := Vector2(-dir.y, dir.x)
	var body: Vector2 = look.body
	var at: Vector2 = a.pos
	var moving: bool = (a.target - a.pos).length() > 0.05
	draw_set_transform(at + Vector2(0.15, 0.18), dir.angle(), Vector2.ONE)
	_ellipse(Vector2.ZERO, body / 2.0 * 1.05, Color(0, 0, 0, 0.25 * alpha))
	draw_set_transform(at, dir.angle(), Vector2.ONE)
	if moving:  # legs stepping
		var step := sin(_clock * 8.0 + a.seed) * 0.15
		for lx in [body.x * 0.3, -body.x * 0.3]:
			for ly in [body.y * 0.42, -body.y * 0.42]:
				var s: float = step if (lx > 0) == (ly > 0) else -step
				draw_circle(Vector2(lx + s, ly), 0.09, Color(look.head, alpha))
	_ellipse(Vector2.ZERO, body / 2.0, Color(look.coat, alpha))
	if kind == "sheep":  # a woolly edge
		for k in 10:
			var ang := TAU * k / 10.0
			draw_circle(Vector2(cos(ang) * body.x * 0.42, sin(ang) * body.y * 0.42), body.y * 0.18, Color(look.coat.darkened(0.06), alpha))
	elif kind == "cattle":  # patches
		draw_circle(Vector2(-body.x * 0.15, body.y * 0.1), body.y * 0.25, Color(look.coat.darkened(0.3), alpha))
	var graze := 0.0 if moving else maxf(0.0, sin(_clock * 1.3 + a.seed)) * 0.12
	var head := Vector2(body.x * 0.5 + 0.12 - graze, 0)
	draw_circle(head, body.y * 0.3, Color(look.head, alpha))
	if kind == "cattle":  # horns
		draw_line(head + Vector2(0.05, -0.3), head + Vector2(0.05, 0.3), Color(0.9, 0.86, 0.75, alpha), 0.07)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _ellipse(centre: Vector2, radii: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for k in 16:
		var ang := TAU * k / 16.0
		pts.append(centre + Vector2(cos(ang) * radii.x, sin(ang) * radii.y))
	draw_colored_polygon(pts, color)
