class_name HoverView
extends Node2D
## Outlines the piece under the mouse on the land view (HoverCard says what it is):
## a light wash over its squares and a gold line around its outer edge; or a gold ring round
## the person under the mouse, following them as they walk.

const LINE := Color(1.0, 0.84, 0.35, 0.95)
const DARK := Color(0.25, 0.16, 0.05, 0.6)
const WASH := Color(1.0, 0.9, 0.55, 0.16)

var territory: Territory
var world_view  # gives the real outline of round pieces (towers, the well)
var villager_view  # where the hovered person is
var person := 0:
	set(v):
		if v != person:
			person = v
			queue_redraw()
var pinned := 0:  # the villager whose panel is open (PersonPanel): ringed while it is open
	set(v):
		if v != pinned:
			pinned = v
			queue_redraw()
var _zoom := 1.0
var piece := 0:
	set(v):
		if v != piece:
			piece = v
			queue_redraw()


func _process(_delta: float) -> void:
	if person != 0 or pinned != 0:
		queue_redraw()  # they move
	var z := get_viewport().get_canvas_transform().get_scale().x
	if piece != 0 and absf(z - _zoom) > _zoom * 0.05:
		_zoom = z
		queue_redraw()  # keep the line a few pixels wide at any zoom


func _draw() -> void:
	_zoom = get_viewport().get_canvas_transform().get_scale().x
	var px := 1.0 / maxf(_zoom, 0.001)  # one screen pixel in metres
	var w := maxf(0.25, 3.0 * px)
	for who in [pinned, person]:
		if who == 0 or villager_view == null:
			continue
		var at = villager_view.position_of(who)
		if at != null:
			var r := maxf(0.75, 10.0 * px)
			draw_arc(at, r, 0.0, TAU, 32, DARK, w * 0.6 + 2.0 * px)
			draw_arc(at, r, 0.0, TAU, 32, LINE if who == pinned else Color(LINE, 0.7), w * 0.6)
	if person != 0:
		return
	if territory == null or piece == 0:
		return
	# Round and D-shaped pieces are outlined in their own shape, never as squares.
	var shape: PackedVector2Array = world_view.piece_outline(piece) if world_view else PackedVector2Array()
	if not shape.is_empty():
		var grown := PackedVector2Array()
		var mid := Vector2.ZERO
		for p in shape:
			mid += p
		mid /= shape.size()
		for p in shape:
			grown.append(mid + (p - mid) * (1.0 + 0.4 / maxf((p - mid).length(), 0.5)))
		draw_colored_polygon(grown, WASH)
		grown.append(grown[0])
		draw_polyline(grown, DARK, w + 2.0 * px)
		draw_polyline(grown, LINE, w)
		return
	var cells: Array = territory.piece_cells(piece)
	var inside := {}
	for c in cells:
		inside[c] = true
	var cs := Territory.CELL_SIZE
	var edges := []  # [from, to] in metres, only where the neighbour isn't part of the piece
	for c in cells:
		var o := Vector2(c) * cs
		draw_rect(Rect2(o, Vector2(cs, cs)), WASH)
		if not inside.has(c + Vector2i.UP):
			edges.append([o, o + Vector2(cs, 0)])
		if not inside.has(c + Vector2i.DOWN):
			edges.append([o + Vector2(0, cs), o + Vector2(cs, cs)])
		if not inside.has(c + Vector2i.LEFT):
			edges.append([o, o + Vector2(0, cs)])
		if not inside.has(c + Vector2i.RIGHT):
			edges.append([o + Vector2(cs, 0), o + Vector2(cs, cs)])
	for e in edges:
		draw_line(e[0], e[1], DARK, w + 2.0 * px)
	for e in edges:
		draw_line(e[0], e[1], LINE, w)
