extends Node2D
## Everything on the 2D map that has a shape, drawn in code on top of MapView: building roofs (a
## gable over each rectangle of the footprint, light side to the north-west, ridge along the long
## side), building sites, towers (round, square or D-shaped, with battlements), the keep, wells,
## zone props (stalls, targets, posts, piles), and the preview of a tower or barn being placed.
## On the planning table roofs fade out (the paper shows plans in ink) and towers turn to ink.
## Also keeps the list of names for the planning table (LabelLayer draws them).
## World units are metres: x = east, y = south.

const INK := Color(0.22, 0.17, 0.12)
const PAPER := Color(0.94, 0.9, 0.81)
const STONE := Color(0.6, 0.58, 0.54)
const REDRAW_BUSY := 0.4  # seconds between redraws while something is being built

var territory: Territory
var construction: Construction
var economy: Economy
var rig
var interior_view  # InteriorView: roofs fade out while the insides are shown
var labels: Array = []  # [text, centre (metres), size (metres), along y]
var _ghost := {}  # {"cells", "shape", "flat", "color"}
var _fields_dirty := true
var _field_cache := []  # field labels, rebuilt when plans change
var _timer := 0.0
var _paper := 0.0
var _inside := 0.0


func setup(t: Territory, c: Construction, camera_rig) -> void:
	territory = t
	construction = c
	rig = camera_rig
	t.plans_changed.connect(_on_plans_changed)
	_fields_dirty = true
	c.wall_sites_changed.connect(queue_redraw)


func _process(delta: float) -> void:
	if territory == null:
		return
	_timer -= delta
	var paper: float = rig.eased
	if absf(paper - _paper) > 0.02 or (paper != _paper and (paper == 0.0 or paper == 1.0)):
		_paper = paper
		queue_redraw()
	var inside: float = interior_view.lift if interior_view else 0.0
	if absf(inside - _inside) > 0.02 or (inside != _inside and (inside == 0.0 or inside == 1.0)):
		_inside = inside
		queue_redraw()
	if _timer <= 0.0 and not construction.active_sites.is_empty():
		_timer = REDRAW_BUSY
		queue_redraw()


func _on_plans_changed() -> void:
	_fields_dirty = true
	queue_redraw()


func show_ghost(cells: Array, shape: String, flat: Vector2i, color: Color) -> void:
	var ghost := {"cells": cells, "shape": shape, "flat": flat, "color": color}
	if ghost == _ghost:
		return  # called every frame while placing: only redraw when it changes
	_ghost = ghost
	queue_redraw()


func clear_ghost() -> void:
	if not _ghost.is_empty():
		_ghost = {}
		queue_redraw()


func _draw() -> void:
	if territory == null:
		return
	labels.clear()
	var t := territory
	var roofs := 1.0 - smoothstep(0.55, 0.95, _paper)
	for id in t.piece_ids():
		var cells: Array = t.piece_cells(id)
		if cells.is_empty():
			continue
		var key := t.preset_of(id)
		var piece: Dictionary = Blueprints.CATALOG.get(key, {})
		var plan: int = t.plans[t.cell_index(cells[0])]
		var built := t.is_piece_built(id)
		match plan:
			Territory.Plan.TOWER:
				_draw_tower(cells, piece.get("shape", "round"), Blueprints.flat_side(t.pieces[id].get("rot", 0)), built)
			Territory.Plan.BUILDING:
				_draw_building(id, cells, piece, built, roofs * (1.0 - _inside) if built and Blueprints.look(t.pieces[id].get("type", 0)).get("extra", "") != "well" else roofs)
				labels.append([t.piece_name(id), _centre(cells), _size(cells)])
			Territory.Plan.ZONE:
				if built:
					_draw_zone(key, _bounds(cells), roofs)
				labels.append([t.piece_name(id), _centre(cells), _size(cells)])
	_field_labels()
	if not _ghost.is_empty():
		_draw_ghost()


# --- buildings ---------------------------------------------------------------------------

func _draw_building(id: int, cells: Array, piece: Dictionary, built: bool, roofs: float) -> void:
	var t := territory
	var look := Blueprints.look(t.pieces[id].get("type", 0))
	if look.get("extra", "") == "well":
		_draw_well(cells, roofs)
		return
	if look.get("extra", "") == "camp" and built:
		_draw_camp(cells, roofs)
		return
	var cs := Territory.CELL_SIZE
	if not built:
		# A building site: a timber frame on the footprint, filling in as it rises.
		var done := 0.0
		for c in cells:
			done += t.progress[t.cell_index(c)]
		done /= cells.size()
		if done <= 0.0:
			return
		for r in _rectangles(cells):
			var rect := Rect2(Vector2(r.position) * cs, Vector2(r.size) * cs).grow(-0.25)
			draw_rect(rect, Color(0.62, 0.48, 0.3, roofs * done), true)
			draw_rect(rect, Color(0.42, 0.28, 0.15, roofs), false, 0.25)
			var step := 1.0
			var x := rect.position.x
			while x < rect.end.x:
				draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), Color(0.42, 0.28, 0.15, roofs * 0.6), 0.12)
				x += step
		return
	var roof: Color = look.get("roof", Color(0.6, 0.4, 0.3))
	var rects := _rectangles(cells)
	for r in rects:
		_draw_roof(Rect2(Vector2(r.position) * cs, Vector2(r.size) * cs), roof, roofs, look.get("height", 3.0))
	if look.get("extra", "") == "chimney" and not rects.is_empty():
		var r0: Rect2i = rects[0]
		var at := (Vector2(r0.position) + Vector2(r0.size) * Vector2(0.75, 0.3)) * cs
		draw_rect(Rect2(at - Vector2(0.4, 0.4), Vector2(0.8, 0.8)), Color(0.45, 0.42, 0.4, roofs))
		draw_rect(Rect2(at - Vector2(0.25, 0.25), Vector2(0.5, 0.5)), Color(0.15, 0.13, 0.12, roofs))
	# The door: a small dark doorstep on its side.
	var door: Dictionary = t.entrance_of(id)
	if not door.is_empty() and Blueprints.has_door(t.preset_of(id)):
		var dc: Vector2i = door.door
		var side: Vector2i = door.side
		var mid := (Vector2(dc) + Vector2(0.5, 0.5)) * cs + Vector2(side) * cs * 0.5
		var along := Vector2(absf(side.y), absf(side.x))
		draw_rect(Rect2(mid - along * 0.55 - Vector2(side).abs() * 0.18, along * 1.1 + Vector2(side).abs() * 0.36), Color(0.32, 0.2, 0.11, roofs))


## A gabled roof seen from above: two slopes, the north-west one in the light.
func _draw_roof(rect: Rect2, roof: Color, alpha: float, height: float) -> void:
	var r := rect.grow(-0.1)
	var along_x := r.size.x >= r.size.y
	var eave := Color(roof.darkened(0.45), alpha)
	draw_rect(r.grow(0.15), eave)  # eaves
	if along_x:
		var top := Rect2(r.position, Vector2(r.size.x, r.size.y / 2.0))
		var bottom := Rect2(r.position + Vector2(0, r.size.y / 2.0), Vector2(r.size.x, r.size.y / 2.0))
		draw_rect(top, Color(roof.lightened(0.12), alpha))
		draw_rect(bottom, Color(roof.darkened(0.2), alpha))
		_roof_lines(top, true, roof, alpha)
		_roof_lines(bottom, true, roof, alpha)
		draw_line(Vector2(r.position.x, r.get_center().y), Vector2(r.end.x, r.get_center().y), Color(roof.darkened(0.5), alpha), 0.22)
	else:
		var left := Rect2(r.position, Vector2(r.size.x / 2.0, r.size.y))
		var right := Rect2(r.position + Vector2(r.size.x / 2.0, 0), Vector2(r.size.x / 2.0, r.size.y))
		draw_rect(left, Color(roof.lightened(0.12), alpha))
		draw_rect(right, Color(roof.darkened(0.2), alpha))
		_roof_lines(left, false, roof, alpha)
		_roof_lines(right, false, roof, alpha)
		draw_line(Vector2(r.get_center().x, r.position.y), Vector2(r.get_center().x, r.end.y), Color(roof.darkened(0.5), alpha), 0.22)
	draw_rect(r.grow(0.15), Color(0.12, 0.09, 0.07, alpha * 0.8), false, 0.18)


## Rows of tiles or thatch running down the slope.
func _roof_lines(slope: Rect2, along_x: bool, roof: Color, alpha: float) -> void:
	var line := Color(roof.darkened(0.3), alpha * 0.55)
	if along_x:
		var x := slope.position.x + 0.5
		while x < slope.end.x:
			draw_line(Vector2(x, slope.position.y), Vector2(x, slope.end.y), line, 0.07)
			x += 0.5
	else:
		var y := slope.position.y + 0.5
		while y < slope.end.y:
			draw_line(Vector2(slope.position.x, y), Vector2(slope.end.x, y), line, 0.07)
			y += 0.5


func _draw_well(cells: Array, alpha: float) -> void:
	var c := _centre(cells)
	draw_circle(c + Vector2(0.3, 0.3), 0.95, Color(0, 0, 0, 0.25 * alpha))
	draw_circle(c, 0.9, Color(0.55, 0.53, 0.5, alpha))
	draw_circle(c, 0.55, Color(0.2, 0.36, 0.5, alpha))
	draw_line(c + Vector2(-0.9, 0), c + Vector2(0.9, 0), Color(0.42, 0.28, 0.16, alpha), 0.18)


## The camp the lord arrived with: canvas tents round a fire and the supply cart (10 x 8 m).
func _draw_camp(cells: Array, alpha: float) -> void:
	var r := _bounds(cells)
	var cs := Territory.CELL_SIZE
	var o := Vector2(r.position) * cs
	var canvas := Color(0.86, 0.8, 0.64)
	for t in [Rect2(0.4, 0.4, 2.6, 2.0), Rect2(3.6, 0.3, 2.8, 2.2), Rect2(0.5, 3.4, 2.4, 2.0), Rect2(7.0, 0.5, 2.5, 2.0)]:
		var tent: Rect2 = t
		tent.position += o
		draw_rect(Rect2(tent.position + Vector2(0.35, 0.35), tent.size), Color(0, 0, 0, 0.22 * alpha))
		_draw_roof(tent, canvas, alpha, 1.8)
	# The fire.
	var fire := o + Vector2(5.0, 4.6)
	draw_circle(fire, 0.75, Color(0.35, 0.32, 0.3, alpha))
	draw_circle(fire, 0.45, Color(0.95, 0.55, 0.15, alpha))
	draw_circle(fire, 0.22, Color(1.0, 0.85, 0.35, alpha))
	# The supply cart with its load, shafts to the south-east.
	var cart := Rect2(o + Vector2(6.6, 3.6), Vector2(2.6, 1.5))
	draw_rect(Rect2(cart.position + Vector2(0.3, 0.3), cart.size), Color(0, 0, 0, 0.25 * alpha))
	draw_rect(cart, Color(0.5, 0.34, 0.18, alpha))
	draw_rect(cart.grow(-0.25), Color(0.78, 0.68, 0.45, alpha))
	for w in [Vector2(0.6, -0.12), Vector2(1.9, -0.12), Vector2(0.6, 1.62), Vector2(1.9, 1.62)]:
		draw_rect(Rect2(cart.position + w - Vector2(0.35, 0.1), Vector2(0.7, 0.2)), Color(0.25, 0.17, 0.1, alpha))
	draw_line(cart.position + Vector2(cart.size.x, 0.4), cart.position + Vector2(cart.size.x + 0.9, 0.4), Color(0.4, 0.27, 0.14, alpha), 0.12)
	draw_line(cart.position + Vector2(cart.size.x, 1.1), cart.position + Vector2(cart.size.x + 0.9, 1.1), Color(0.4, 0.27, 0.14, alpha), 0.12)
	# Sacks and barrels by the cart.
	for b in [Vector2(6.9, 6.0), Vector2(7.6, 6.2), Vector2(8.4, 6.0)]:
		draw_circle(o + b, 0.38, Color(0.62, 0.5, 0.32, alpha))


# --- towers ---------------------------------------------------------------------------

## Where a tower stands and how big it is: [centre, radius, flat side] (metres).
func _tower_geometry(cells: Array, shape: String, flat: Vector2i) -> Array:
	var r := _bounds(cells)
	var cs := Territory.CELL_SIZE
	var centre := (Vector2(r.position) + Vector2(r.size) / 2.0) * cs
	var radius := minf(r.size.x, r.size.y) * cs / 2.0 - 0.15
	if shape == "half":
		# A D: the round side away from its flat side, the centre on the flat side.
		radius = minf(maxf(r.size.x, r.size.y) / 2.0, minf(r.size.x, r.size.y)) * cs - 0.15
		centre += Vector2(flat) * minf(r.size.x, r.size.y) * cs / 2.0
	else:
		flat = Vector2i.ZERO
	return [centre, radius, flat]


## The real outline of a piece that isn't drawn as squares (towers, the well), in metres;
## empty for pieces whose squares are their shape. HoverView outlines with it.
func piece_outline(id: int) -> PackedVector2Array:
	var t := territory
	var cells: Array = t.piece_cells(id)
	if cells.is_empty():
		return PackedVector2Array()
	var key := t.preset_of(id)
	var piece: Dictionary = Blueprints.CATALOG.get(key, {})
	if piece.get("door", "") == "none" and key == "well":
		return _tower_outline(_centre(cells), 0.95, "round", Vector2i.ZERO)
	if t.plans[t.cell_index(cells[0])] == Territory.Plan.TOWER:
		var shape: String = piece.get("shape", "round")
		var g := _tower_geometry(cells, shape, Blueprints.flat_side(t.pieces[id].get("rot", 0)))
		return _tower_outline(g[0], g[1], shape, g[2])
	return PackedVector2Array()


func _draw_tower(cells: Array, shape: String, flat: Vector2i, built: bool) -> void:
	var g := _tower_geometry(cells, shape, flat)
	var centre: Vector2 = g[0]
	var radius: float = g[1]
	flat = g[2]
	var done := 0.0
	for c in cells:
		done += territory.progress[territory.cell_index(c)]
	done /= cells.size()
	if _paper > 0.5:
		_tower_ink(centre, radius, shape, flat, built)
	elif done > 0.0:
		_tower_shape(centre, radius, shape, flat, 1.0, built)


## A stone tower from above: its shadow, the stone, the roof platform and battlements on the rim.
func _tower_shape(centre: Vector2, radius: float, shape: String, flat: Vector2i, alpha: float, built: bool) -> void:
	var outline := _tower_outline(centre, radius, shape, flat)
	# Its shadow to the south-east, in its own shape, soft at the edge (towers stand taller than walls).
	for k in 2:
		var shadow := PackedVector2Array()
		for p in outline:
			shadow.append(p + Vector2.ONE * (1.1 + 0.5 * k))
		draw_colored_polygon(shadow, Color(0, 0, 0, 0.17 * alpha))
	draw_colored_polygon(outline, Color(STONE, alpha) if built else Color(0.66, 0.56, 0.4, alpha * 0.8))
	if not built:
		draw_polyline(_closed(outline), Color(0.42, 0.28, 0.15, alpha), 0.2)
		return
	var inner := _tower_outline(centre, radius - 0.7, shape, flat)
	draw_colored_polygon(inner, Color(STONE.darkened(0.25), alpha))
	# Merlons around the rim.
	var count := maxi(8, int(radius * 4.0))
	var rim := _tower_outline(centre, radius - 0.35, shape, flat)
	for k in count:
		var p := rim[int(float(k) / count * rim.size()) % rim.size()]
		draw_rect(Rect2(p - Vector2(0.28, 0.28), Vector2(0.56, 0.56)), Color(STONE.lightened(0.15), alpha))
	draw_polyline(_closed(outline), Color(0.2, 0.18, 0.16, alpha), 0.15)


func _tower_ink(centre: Vector2, radius: float, shape: String, flat: Vector2i, built: bool) -> void:
	var outline := _tower_outline(centre, radius, shape, flat)
	var a := clampf((_paper - 0.5) * 2.0, 0.0, 1.0)
	draw_colored_polygon(outline, Color(0.32, 0.12, 0.08, a * (0.75 if built else 0.3)))
	draw_polyline(_closed(outline), Color(INK, a), 0.25)


func _tower_outline(centre: Vector2, radius: float, shape: String, flat: Vector2i) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if shape == "square":
		for v in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			pts.append(centre + v * radius)
		return pts
	var segments := 28
	for k in segments:
		var a := TAU * k / segments
		var p := Vector2(cos(a), sin(a)) * radius
		if flat != Vector2i.ZERO and Vector2(p).dot(Vector2(flat)) > 0.0:
			p -= Vector2(flat) * Vector2(p).dot(Vector2(flat))  # the flat side of a D-shaped tower
		pts.append(centre + p)
	return pts


func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out


# --- zones ---------------------------------------------------------------------------

func _draw_zone(key: String, r: Rect2i, alpha: float) -> void:
	var cs := Territory.CELL_SIZE
	var rng := RandomNumberGenerator.new()
	rng.seed = r.position.x * 4099 + r.position.y * 131
	match key:
		"market_square":
			var colours := [Color(0.75, 0.22, 0.18), Color(0.25, 0.42, 0.65), Color(0.85, 0.75, 0.35), Color(0.35, 0.55, 0.28)]
			var k := 0
			for y in range(r.position.y + 1, r.end.y - 1, 3):
				for x in range(r.position.x + 1, r.end.x - 1, 3):
					var at := Vector2(x + 0.5, y + 0.5) * cs
					draw_rect(Rect2(at - Vector2(1.0, 0.6) + Vector2(0.3, 0.3), Vector2(2.0, 1.2)), Color(0, 0, 0, 0.25 * alpha))
					var col: Color = colours[k % colours.size()]
					draw_rect(Rect2(at - Vector2(1.0, 0.6), Vector2(2.0, 1.2)), Color(col, alpha))
					for s in 4:  # stripes on the awning
						draw_rect(Rect2(at - Vector2(1.0, 0.6) + Vector2(s * 0.5, 0), Vector2(0.25, 1.2)), Color(1, 1, 1, 0.5 * alpha))
					k += 1
		"training_yard":
			for k in maxi(2, r.get_area() / 12):
				var at := (Vector2(r.position) + Vector2(rng.randf_range(1, r.size.x - 1), rng.randf_range(1, r.size.y - 1))) * cs
				draw_circle(at + Vector2(0.2, 0.2), 0.3, Color(0, 0, 0, 0.3 * alpha))
				draw_circle(at, 0.28, Color(0.45, 0.3, 0.17, alpha))
		"archery_range":
			var along_x := r.size.x >= r.size.y
			var across := r.size.y if along_x else r.size.x
			for k in maxi(1, across / 2):
				var cell := r.position + (Vector2i(r.size.x - 1, k * 2 + across % 2) if along_x else Vector2i(k * 2 + across % 2, r.size.y - 1))
				var at := (Vector2(cell) + Vector2(0.5, 0.5)) * cs
				draw_circle(at, 0.7, Color(0.85, 0.75, 0.45, alpha))
				draw_circle(at, 0.45, Color(0.8, 0.2, 0.15, alpha))
				draw_circle(at, 0.18, Color(0.95, 0.9, 0.8, alpha))
		"stockyard":
			for k in maxi(1, r.get_area() / 6):
				var at := (Vector2(r.position) + Vector2(rng.randf_range(0.5, r.size.x - 0.5), rng.randf_range(0.5, r.size.y - 0.5))) * cs
				if rng.randf() < 0.5:
					for l in 4:  # a pile of logs
						draw_line(at + Vector2(-0.8, l * 0.3), at + Vector2(0.8, l * 0.3), Color(0.5, 0.35, 0.2, alpha), 0.26)
				else:
					draw_rect(Rect2(at - Vector2(0.5, 0.4), Vector2(1.0, 0.8)), Color(0.6, 0.58, 0.54, alpha))


## Field labels are worked out only when plans change (it scans every square).
func _field_labels() -> void:
	if _fields_dirty:
		_fields_dirty = false
		_field_cache = _find_field_labels()
	labels.append_array(_field_cache)


func _find_field_labels() -> Array:
	var found := []
	var fields := {}
	for i in territory.plans.size():
		if territory.plans[i] == Territory.Plan.FIELD:
			fields[territory.cell_of(i)] = true
	if fields.is_empty():
		return found
	# One label per connected field.
	var seen := {}
	for c in fields:
		if seen.has(c):
			continue
		var group := []
		var todo := [c]
		seen[c] = true
		while not todo.is_empty():
			var q: Vector2i = todo.pop_back()
			group.append(q)
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var nb: Vector2i = q + d
				if fields.has(nb) and not seen.has(nb):
					seen[nb] = true
					todo.append(nb)
		var farmers: int = group.size() / Economy.FIELD_SQUARES_PER_FARMER
		found.append(["Field: %d farmer%s" % [farmers, "" if farmers == 1 else "s"], _centre(group), _size(group)])
	return found


func _draw_ghost() -> void:
	var cells: Array = _ghost.cells
	var r := _bounds(cells)
	var cs := Territory.CELL_SIZE
	var centre := (Vector2(r.position) + Vector2(r.size) / 2.0) * cs
	var color: Color = _ghost.color
	var shape: String = _ghost.shape
	var outline: PackedVector2Array
	if shape == "square" and r.size.x != r.size.y:
		outline = PackedVector2Array([Vector2(r.position) * cs, Vector2(r.end.x, r.position.y) * cs, Vector2(r.end) * cs, Vector2(r.position.x, r.end.y) * cs])
	elif shape == "half":
		var flat: Vector2i = _ghost.flat
		var radius := minf(maxf(r.size.x, r.size.y) / 2.0, minf(r.size.x, r.size.y)) * cs - 0.15
		outline = _tower_outline(centre + Vector2(flat) * minf(r.size.x, r.size.y) * cs / 2.0, radius, shape, flat)
	else:
		outline = _tower_outline(centre, minf(r.size.x, r.size.y) * cs / 2.0 - 0.15, shape, Vector2i.ZERO)
	draw_colored_polygon(outline, Color(color, 0.35))
	draw_polyline(_closed(outline), color, 0.25)


# --- helpers ---------------------------------------------------------------------------

func _bounds(cells: Array) -> Rect2i:
	var r := Rect2i(cells[0], Vector2i.ONE)
	for c in cells:
		r = r.expand(c).expand(c + Vector2i.ONE)
	return r


func _centre(cells: Array) -> Vector2:
	var r := _bounds(cells)
	return (Vector2(r.position) + Vector2(r.size) / 2.0) * Territory.CELL_SIZE


func _size(cells: Array) -> Vector2:
	return Vector2(_bounds(cells).size) * Territory.CELL_SIZE


## The footprint split into rectangles, largest first.
func _rectangles(cells: Array) -> Array:
	var left := {}
	for c in cells:
		left[c] = true
	var rects := []
	var ordered := cells.duplicate()
	ordered.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	for c in ordered:
		if not left.has(c):
			continue
		var w := 1
		while left.has(c + Vector2i(w, 0)):
			w += 1
		var h := 1
		var full := true
		while full:
			for x in w:
				if not left.has(c + Vector2i(x, h)):
					full = false
					break
			if full:
				h += 1
		for y in h:
			for x in w:
				left.erase(c + Vector2i(x, y))
		rects.append(Rect2i(c, Vector2i(w, h)))
	rects.sort_custom(func(a, b): return a.get_area() > b.get_area())
	return rects
