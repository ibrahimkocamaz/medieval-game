class_name LordView
extends Node2D
## The lord himself on the land (Ibrahim 25 Dec: "lets see the lord on the field ... for now lets see him as lord
## in manor"; his own banner and character come later). He lives at the manor (the hall, else the camp): stands
## before it, walks about its grounds and now and then goes to look over one of the village's buildings.
## Drawn larger than villagers, in a deep cloak with a gold edge, a gold circlet and a sword, with a gold ring
## under him so he is easy to find. Hovering him shows a card (HoverCard). Walks the same paths as everyone.

const TITLE := "The Lord"
const CLOAK := Color(0.2, 0.22, 0.5)
const TRIM := Color(0.86, 0.7, 0.28)
const SKIN := Color(0.9, 0.74, 0.58)
const HAIR := Color(0.22, 0.15, 0.1)
const PACE := 2.4  # metres a second at 1x: a lord does not hurry
const FIGURE := 0.36 * 1.2  # villagers are 0.36 m (VillagerView.FIGURE)

var territory: Territory
var walk: WalkGrid
var estate: Estate
var rig
var pos := Vector2.ZERO  # metres (x east, y south)
var heading := 0.0
var state := "stand"  # stand / walk / look
var doing := ""  # what he does now, for the card
var _route: Array[Vector2] = []
var _timer := 0.0
var _clock := 0.0
var _place := 0  # the manor piece he is at (moves with him when the hall replaces the camp)
var _visit := ""  # name of the building he is walking to / looking over
var _rng := RandomNumberGenerator.new()


func setup(t: Territory, w: WalkGrid, e: Estate) -> void:
	territory = t
	walk = w
	estate = e
	_rng.randomize()


func present() -> bool:
	return _place != 0


func _process(delta: float) -> void:
	if territory == null:
		return
	var manor := territory.manor_id()
	if manor == 0:
		_place = 0
		visible = false
		return
	visible = true
	if _place == 0:
		_place = manor
		pos = _cell_pos(territory.manor_door())
		_stand("Standing before the %s" % _manor_name())
	elif _place != manor:
		_place = manor  # the hall is built (or the camp packed up): go and live there
		_walk_to(territory.manor_door(), "Walking to his new %s" % _manor_name(), "")
	var dt := delta * estate.speed()
	_clock += dt
	if dt > 0.0:
		_update(dt)
	queue_redraw()


func _manor_name() -> String:
	return territory.piece_name(territory.manor_id())


func _cell_pos(c: Vector2i) -> Vector2:
	var w := territory.cell_center(c)
	return Vector2(w.x, w.z)


func _update(dt: float) -> void:
	match state:
		"walk":
			if _route.is_empty():
				_arrive()
				return
			var to: Vector2 = _route[0] - pos
			if to.length() > 0.05:
				heading = lerp_angle(heading, atan2(-to.x, -to.y), clampf(dt * 5.0, 0.0, 1.0))
			var step := PACE * dt
			if to.length() <= step:
				pos = _route.pop_front()
			else:
				pos += to.normalized() * step
		_:
			_timer -= dt
			if _timer <= 0.0:
				_next()


func _arrive() -> void:
	if _visit != "":
		state = "look"
		doing = "Looking over the %s" % _visit
		_timer = _rng.randf_range(6.0, 14.0)
	else:
		_stand("Standing before the %s" % _manor_name() if territory.cell_at(Vector3(pos.x, 0, pos.y)).distance_to(territory.manor_door()) < 4.0 else "Walking the manor grounds")


func _stand(text: String) -> void:
	state = "stand"
	doing = text
	_timer = _rng.randf_range(5.0, 12.0)


## What next: back to the manor door, a stroll about the manor, or a look at one of the buildings.
func _next() -> void:
	var door := territory.manor_door()
	var r := _rng.randf()
	if state == "look" or r < 0.3:
		_walk_to(door, "Walking back to the %s" % _manor_name(), "")
		return
	if r < 0.65:
		var around := door + Vector2i(_rng.randi_range(-7, 7), _rng.randi_range(-7, 7))
		_walk_to(around, "Walking the manor grounds", "")
		return
	var ids := territory.piece_ids().filter(func(id): return id != territory.manor_id() and territory.is_piece_built(id) \
			and Blueprints.CATALOG.get(territory.preset_of(id), {}).get("kind", -1) == Territory.Plan.BUILDING)
	if ids.is_empty():
		_walk_to(door + Vector2i(_rng.randi_range(-7, 7), _rng.randi_range(-7, 7)), "Walking the manor grounds", "")
		return
	var id: int = ids[_rng.randi_range(0, ids.size() - 1)]
	var goal: Vector2i = walk.entrances.get(id, {}).get("out", territory.piece_cells(id)[0])
	var name := territory.piece_name(id)
	_walk_to(goal, "Walking to the %s to see the work" % name, name)


func _walk_to(goal: Vector2i, text: String, visit: String) -> void:
	var start := walk.nearest_walkable(territory.cell_at(Vector3(pos.x, 0, pos.y)))
	var cells := walk.path(start, walk.nearest_walkable(goal))
	if cells.is_empty():
		_stand("Standing before the %s" % _manor_name())
		return
	_route.clear()
	for c in cells.slice(1):
		_route.append(_cell_pos(c))
	_visit = visit
	state = "walk"
	doing = text


## Whether the mouse (metres) is on him.
func is_at(at: Vector2, radius: float) -> bool:
	return visible and present() and at.distance_to(pos) <= maxf(radius, FIGURE * 1.5)


func describe() -> PackedStringArray:
	var out := PackedStringArray()
	out.append("Now: " + doing)
	out.append("Lives in the %s" % _manor_name())
	out.append("Your own banner and likeness come later")
	return out


func _draw() -> void:
	if not present():
		return
	var alpha: float = 1.0 - 0.4 * (rig.eased if rig else 0.0)
	var fig := FIGURE
	var fwd := Vector2(-sin(heading), -cos(heading))
	var side := Vector2(-fwd.y, fwd.x)
	var walking := state == "walk"
	var sway := sin(_clock * 7.0) if walking else 0.0
	# Gold ring on the ground so he is easy to find, then his shadow.
	draw_arc(pos, fig * 2.1, 0.0, TAU, 28, Color(TRIM, 0.75 * alpha), 0.09)
	draw_circle(pos + Vector2(0.14, 0.16), fig * 1.15, Color(0, 0, 0, 0.3 * alpha))
	# The cloak trails behind him (a fan from the shoulders), edged in gold.
	var back := pos - fwd * fig * (1.55 + 0.1 * sway)
	var cloak := PackedVector2Array([pos + side * fig * 1.05, pos + side * fig * 1.2 - fwd * fig * 0.9 + side * 0.05 * sway,
			back, pos - side * fig * 1.2 - fwd * fig * 0.9 - side * 0.05 * sway, pos - side * fig * 1.05])
	draw_colored_polygon(cloak, Color(CLOAK, alpha))
	draw_polyline(cloak, Color(TRIM, alpha), 0.07)
	# Hands, the sword at his left side.
	var hand_r := pos + side * fig * 0.95 + fwd * fig * 0.3 * sway
	var hand_l := pos - side * fig * 0.95 - fwd * fig * 0.3 * sway
	draw_line(hand_l - fwd * fig * 0.2, hand_l - fwd * fig * 1.6, Color(0.75, 0.76, 0.8, alpha), 0.08)
	draw_line(hand_l - side * 0.12, hand_l + side * 0.12, Color(TRIM, alpha), 0.07)
	draw_circle(hand_r, fig * 0.27, Color(SKIN, alpha))
	draw_circle(hand_l, fig * 0.27, Color(SKIN, alpha))
	# Body (a red tunic under the cloak), head, hair and the gold circlet.
	draw_circle(pos, fig * 0.95, Color(0.6, 0.16, 0.14, alpha))
	draw_arc(pos, fig * 0.95, 0.0, TAU, 14, Color(TRIM, alpha), 0.06)
	var head := pos + fwd * fig * 0.12
	draw_circle(head, fig * 0.55, Color(SKIN, alpha))
	draw_circle(head - fwd * fig * 0.12, fig * 0.47, Color(HAIR, alpha))
	draw_arc(head - fwd * fig * 0.05, fig * 0.5, 0.0, TAU, 16, Color(TRIM, alpha), 0.09)
