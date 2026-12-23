extends Node3D
## Finished gates, towers and buildings, rebuilt from the territory whenever plans change.
## (Walls and anything still under construction are drawn by WallView.)

const WallShader := preload("res://shaders/wall.gdshader")
const BuildingShader := preload("res://shaders/building.gdshader")
const PropShader := preload("res://shaders/prop.gdshader")
const InkShader := preload("res://shaders/paper_ink.gdshader")
const TOWER_INK := Color(0.32, 0.12, 0.08)
const DOOR_INK := Color(0.16, 0.1, 0.06)

const WALL_HEIGHT := 5.0  # same as WallView
const TOWER_HEIGHT := 8.5
const PARAPET_HEIGHT := 1.0  # battlements: same sizes as on the walls (WallView)
const PARAPET_THICKNESS := 0.5
const MERLON := Vector3(0.9, 0.8, 0.5)
const WOOD := Color(0.42, 0.29, 0.17)
const INK := Color(0.2, 0.14, 0.09)
const PAPER := Color(0.95, 0.91, 0.82)
const WALLISH := [Territory.Plan.WALL, Territory.Plan.GATE, Territory.Plan.TOWER, Territory.Plan.PALISADE]

var territory: Territory
var economy: Economy  # how many animals each pasture holds, for its label
var labels_visible := false:
	set(value):
		if value != labels_visible:
			labels_visible = value
			for l in _labels:
				l.visible = value
var _labels: Array[Label3D] = []
var _materials := {}
var _dirty := true
var _ghost := Node3D.new()  # preview of a tower before it is placed, in its real shape
var _ghost_key := ""


func setup(t: Territory, c: Construction) -> void:
	territory = t
	add_child(_ghost)
	t.plans_changed.connect(func(): _dirty = true)
	c.wall_sites_changed.connect(func(): _dirty = true)


func _process(_delta: float) -> void:
	if territory != null and _dirty:
		_dirty = false
		_rebuild()


func _rebuild() -> void:
	for child in get_children():
		if child != _ghost:
			child.queue_free()
	_labels.clear()
	var t := territory
	var pieces := {}  # piece id -> {"plan", "cells"}
	var gates := {}  # every finished gate square; touching ones are drawn as one gate
	var tall_gates := {}  # squares of gatehouses
	var loose_towers := {}  # from older saves, without a piece id
	for i in t.plans.size():
		var p := t.plans[i]
		if not p in Territory.PIECE_PLANS:
			continue
		var c := t.cell_of(i)
		var id := t.building_of(i)
		if p == Territory.Plan.GATE:
			if id != 0 and Blueprints.CATALOG.get(t.preset_of(id), {}).get("wooden", false):
				continue  # palisade gates: PalisadeView
			if t.is_built(i):
				gates[c] = true
				if id != 0 and t.pieces.has(id) and Blueprints.CATALOG.get(t.pieces[id].preset, {}).get("tall", false):
					tall_gates[c] = true
			continue
		if id != 0 and t.pieces.has(id):
			if not pieces.has(id):
				pieces[id] = {"plan": p, "cells": [], "built": true}
			pieces[id].cells.append(c)
			pieces[id].built = pieces[id].built and t.is_built(i)
			continue
		if not t.is_built(i):
			continue
		elif p == Territory.Plan.TOWER:
			loose_towers[c] = true
	for id in pieces:
		var piece: Dictionary = pieces[id]
		var record: Dictionary = t.pieces[id]
		var blueprint: Dictionary = Blueprints.CATALOG.get(record.preset, {})
		if piece.plan == Territory.Plan.ZONE:
			_zone_label(id, piece.cells)
			continue  # the ground and props of zones: terrain shader and ZoneView
		if piece.plan == Territory.Plan.BUILDING:
			# Its door, in ink on the planning table, planned or built (Ibrahim: see where the door is).
			var door := t.entrance_of(id)
			if not door.is_empty():
				_door_marker(door, DOOR_INK, self)
		if piece.plan == Territory.Plan.TOWER:
			# Towers are drawn in ink with their real shape on the planning table, even as plans.
			_tower_ink(piece.cells, blueprint.get("shape", "round"), Blueprints.flat_side(record.rot), piece.built)
		if not piece.built:
			continue  # WallView shows it rising while under construction
		match piece.plan:
			Territory.Plan.TOWER:
				_build_tower(piece.cells, blueprint.get("shape", ""), Blueprints.flat_side(record.rot))
			_:
				_build_building(id, piece.cells)
	# Gates placed side by side or one behind the other (e.g. two in a wall two squares
	# thick) join into a single gate that goes right through the wall.
	for group in _groups(gates):
		var tall := false
		for c in group:
			tall = tall or tall_gates.has(c)
		_build_gate(group, _gate_is_horizontal(group), tall)
	for group in _groups(loose_towers):
		_build_tower(group, "", Vector2i.ZERO)
	# Each field says how many farmers it gives work to.
	var fields := {}
	for i in t.plans.size():
		if t.plans[i] == Territory.Plan.FIELD:
			fields[t.cell_of(i)] = true
	for group in _groups(fields):
		var farmers: int = group.size() / Economy.FIELD_SQUARES_PER_FARMER
		var g := _ground(group)
		_add_label("Field: %d farmer%s" % [farmers, "" if farmers == 1 else "s"], group, g.y + 1.0)
	# Each pasture says what grazes there.
	if economy:
		economy.recount_if_needed()
	for p in t.pastures():
		var counts := {}
		if economy:
			for q in economy.pastures:
				for b in q.barns:
					if b.id in p.barns:
						counts[b.animal] = counts.get(b.animal, 0) + int(b.animals)
		var parts := PackedStringArray()
		for animal in counts:
			parts.append("%d %s" % [counts[animal], animal])
		var text := "Pasture: " + (", ".join(parts) if not parts.is_empty() else "no animals yet")
		var spot := _clear_spot(p.cells, Vector2i(ceili(text.length() * 0.35) + 1, 2))
		_add_label(text, [spot.position, spot.end - Vector2i.ONE], _ground(p.cells).y + 1.0, 1.1)


## A rectangle of `size` lying wholly on these squares, as near their middle as possible
## (so a pasture's label stays off its barns). Falls back to the middle.
func _clear_spot(cells: Array, size: Vector2i) -> Rect2i:
	var on := {}
	var sum := Vector2.ZERO
	for c in cells:
		on[c] = true
		sum += Vector2(c)
	var middle := Vector2i((sum / cells.size()).round())
	var ordered := cells.duplicate()
	ordered.sort_custom(func(a, b): return a.distance_squared_to(middle) < b.distance_squared_to(middle))
	for c in ordered:
		var r := Rect2i(c - size / 2, size)
		var fits := true
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				if not on.has(Vector2i(x, y)):
					fits = false
					break
			if not fits:
				break
		if fits:
			return r
	return Rect2i(middle - size / 2, size)


# --- Helpers --------------------------------------------------------------------------

func _is_wallish(c: Vector2i) -> bool:
	return territory.in_bounds(c) and territory.plans[territory.cell_index(c)] in WALLISH


func _material(kind: String, color := Color.BLACK, timber := false) -> Material:
	var key := "%s %s %s" % [kind, color, timber]
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		if kind == "stone":
			m.shader = WallShader
		elif kind == "building":
			m.shader = BuildingShader
			m.set_shader_parameter("wall_color", color)
			m.set_shader_parameter("timber", timber)
		else:
			m.shader = PropShader
			m.set_shader_parameter("albedo", color)
			m.set_shader_parameter("variation", 0.0)
			m.set_shader_parameter("snows", kind == "roof")  # roofs turn white in winter
		_materials[key] = m
	return _materials[key]


func _add(mesh: Mesh, material: Material, xform: Transform3D) -> void:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = material
	inst.transform = xform
	add_child(inst)


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


## Lowest and average ground height under a set of squares.
func _ground(cells: Array) -> Vector2:
	var low := INF
	var sum := 0.0
	for c in cells:
		low = minf(low, territory.lowest_corner(c))
		sum += territory.cell_center(c).y
	return Vector2(low - 0.3, sum / cells.size())


## Splits a set of squares into groups of touching squares.
func _groups(cells: Dictionary) -> Array:
	var out := []
	var seen := {}
	for start in cells:
		if seen.has(start):
			continue
		var group := []
		var stack := [start]
		seen[start] = true
		while not stack.is_empty():
			var c: Vector2i = stack.pop_back()
			group.append(c)
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n: Vector2i = c + d
				if cells.has(n) and not seen.has(n):
					seen[n] = true
					stack.append(n)
		out.append(group)
	return out


func _bounds(cells: Array) -> Rect2i:
	var r := Rect2i(cells[0], Vector2i.ONE)
	for c in cells:
		r = r.expand(c).expand(c + Vector2i.ONE)
	return r


func _rect_centre(r: Rect2i) -> Vector2:
	return Vector2(r.position + r.end) * 0.5 * Territory.CELL_SIZE


# --- Gates ----------------------------------------------------------------------------
# Touching gate squares along a wall form one gate: stone pillars at both ends,
# a block over the opening with battlements, and two wooden doors standing open
# (swung inwards, as castle gates open).

## Which way a gate runs: along the wall it is set in (walls touching its left/right
## ends mean the wall runs east-west). Without walls around it, along its longer side.
func _gate_is_horizontal(cells: Array) -> bool:
	var r := _bounds(cells)
	var ends_x := 0
	var ends_y := 0
	for y in range(r.position.y, r.end.y):
		ends_x += int(_is_wallish(Vector2i(r.position.x - 1, y))) + int(_is_wallish(Vector2i(r.end.x, y)))
	for x in range(r.position.x, r.end.x):
		ends_y += int(_is_wallish(Vector2i(x, r.position.y - 1))) + int(_is_wallish(Vector2i(x, r.end.y)))
	if ends_x != ends_y:
		return ends_x > ends_y
	return r.size.x >= r.size.y


func _build_gate(cells: Array, horizontal: bool, tall: bool) -> void:
	var cs := Territory.CELL_SIZE
	var r := _bounds(cells)
	var mid := _rect_centre(r)
	var g := _ground(cells)
	var length := (r.size.x if horizontal else r.size.y) * cs
	var depth := (r.size.y if horizontal else r.size.x) * cs
	var height := g.y + WALL_HEIGHT + (3.0 if tall else 0.0) - g.x
	var basis := Basis() if horizontal else Basis(Vector3.UP, PI / 2.0)
	var origin := Vector3(mid.x, g.x, mid.y)
	var stone := _material("stone")
	# The opening is as wide as the gate's squares (Ibrahim: a postern must be at least one
	# square wide); the pillars stand just outside them, in the ends of the wall, standing
	# out a little from its faces.
	var pillar := 0.6
	var opening := length
	for side in [-1.0, 1.0]:
		var px: float = side * (length / 2.0 + pillar / 2.0 - 0.02)
		_add(_box(Vector3(pillar, height + 0.03, depth + 0.16)), stone, Transform3D(basis, origin + basis * Vector3(px, (height + 0.03) / 2.0, 0)))
	var lintel_bottom := (g.y - g.x) + (3.6 if length > cs else 2.6)
	var lintel := height - lintel_bottom
	_add(_box(Vector3(opening, lintel, depth)), stone, Transform3D(basis, origin + basis * Vector3(0, lintel_bottom + lintel / 2.0, 0)))
	# Battlements along the front and back edges, one merlon per square like the walls.
	# A gate's ends stay open so the wall-walk runs across it; a gatehouse rises above
	# the wall, so its ends get battlements too.
	var parapet_y := height + PARAPET_HEIGHT / 2.0
	var merlon_y := height + PARAPET_HEIGHT + MERLON.y / 2.0
	var squares := int(round(length / cs))
	for side in [-1.0, 1.0]:
		var pz: float = side * (depth / 2.0 - PARAPET_THICKNESS / 2.0)
		_add(_box(Vector3(length, PARAPET_HEIGHT, PARAPET_THICKNESS)), stone, Transform3D(basis, origin + basis * Vector3(0, parapet_y, pz)))
		for k in squares:
			var mx := -length / 2.0 + (k + 0.5) * cs
			_add(_box(MERLON), stone, Transform3D(basis, origin + basis * Vector3(mx, merlon_y, pz)))
	if tall:
		_gatehouse_doors(r, horizontal, g.y)
		var ends := int(round(depth / cs))
		for side in [-1.0, 1.0]:
			var px: float = side * (length / 2.0 - PARAPET_THICKNESS / 2.0)
			_add(_box(Vector3(PARAPET_THICKNESS, PARAPET_HEIGHT, depth)), stone, Transform3D(basis, origin + basis * Vector3(px, parapet_y, 0)))
			for k in ends:
				var mz := -depth / 2.0 + (k + 0.5) * cs
				_add(_box(Vector3(MERLON.z, MERLON.y, MERLON.x)), stone, Transform3D(basis, origin + basis * Vector3(px, merlon_y, mz)))
	# Two door leaves, swung open inwards from the pillars.
	var door_h := lintel_bottom - (g.y - g.x) - 0.2
	var leaf := _box(Vector3(opening / 2.0, door_h, 0.12))
	for side in [-1.0, 1.0]:
		var hinge := Vector3(side * opening / 2.0, (g.y - g.x) + door_h / 2.0, -depth / 2.0 + 0.1)
		var swing := Basis(Vector3.UP, -side * 1.25)
		var offset := swing * Vector3(-side * opening / 4.0, 0, 0)
		_add(leaf, _material("prop", WOOD), Transform3D(basis * swing, origin + basis * (hinge + offset)))


## A gatehouse rises above the wall: where a wall-walk meets its end, a door leads in.
func _gatehouse_doors(r: Rect2i, horizontal: bool, ground: float) -> void:
	var t := territory
	var cs := Territory.CELL_SIZE
	for end in [-1, 1]:
		var lateral := 0.0
		var count := 0
		var span: int = r.size.y if horizontal else r.size.x
		for k in span:
			var n: Vector2i
			if horizontal:
				n = Vector2i(r.position.x - 1 if end < 0 else r.end.x, r.position.y + k)
			else:
				n = Vector2i(r.position.x + k, r.position.y - 1 if end < 0 else r.end.y)
			if t.in_bounds(n) and t.plans[t.cell_index(n)] == Territory.Plan.WALL and t.is_built(t.cell_index(n)):
				var wc := t.cell_center(n)
				lateral += wc.z if horizontal else wc.x
				count += 1
		if count == 0:
			continue
		var face := float(r.position.x if end < 0 else r.end.x) * cs if horizontal else float(r.position.y if end < 0 else r.end.y) * cs
		var facing := Vector2(end, 0) if horizontal else Vector2(0, end)
		var out := 0.6  # on the outer face of the gate's pillar
		var pos := Vector2(face + end * out, lateral / count) if horizontal else Vector2(lateral / count, face + end * out)
		_add_wall_walk_door(pos, facing, ground + WALL_HEIGHT)


# --- Towers ---------------------------------------------------------------------------
# Shapes: "round", "square", or "half" (half-round: flat side `flat` towards the wall,
# round towards the outside). An empty shape (older saves) is round, or half-round
# when it touches a wall on exactly one side.

func _build_tower(cells: Array, shape: String, flat: Vector2i) -> void:
	var r := _bounds(cells)
	var centre := _rect_centre(r)
	var outline := _tower_outline(cells, shape, flat)
	var g := _ground(cells)
	var top := g.y + TOWER_HEIGHT
	var stone := _material("stone")
	_add(_extrude(outline, g.x, top), stone, Transform3D(Basis(), Vector3(centre.x, 0, centre.y)))
	# Battlements around the rim.
	var merlon := _box(Vector3(0.8, 1.0, 0.8))
	for p in _along_outline(outline, 1.6):
		var inset := p - p.normalized() * 0.4 if p.length() > 0.5 else p
		_add(merlon, stone, Transform3D(Basis(Vector3.UP, -atan2(p.y, p.x)), Vector3(centre.x + inset.x, top + 0.5, centre.y + inset.y)))
	_tower_doors(cells, r, centre, outline)


## Where a wall-walk runs into the tower, a door leads from it into the tower.
## Walls that only brush past the tower's corner (see WallView) don't get one.
func _tower_doors(cells: Array, r: Rect2i, centre: Vector2, outline: PackedVector2Array) -> void:
	var t := territory
	var cs := Territory.CELL_SIZE
	var inside := {}
	for c in cells:
		inside[c] = true
	var entries := {}  # direction -> walls entering from that side
	for c in cells:
		for d in SIDES:
			var n: Vector2i = c + d
			if inside.has(n) or not t.in_bounds(n):
				continue
			var i := t.cell_index(n)
			if t.plans[i] == Territory.Plan.WALL and t.is_built(i):
				if not entries.has(d):
					entries[d] = []
				entries[d].append(n)
	for d in entries:
		var dir := Vector2(d)
		var u := Vector2(-dir.y, dir.x)
		var half_width := absf(Vector2(r.size).dot(Vector2(absf(u.x), absf(u.y)))) * cs / 2.0
		var lateral := 0.0
		var count := 0
		var walk := 0.0
		for n in entries[d]:
			var wc := t.cell_center(n)
			var off := (Vector2(wc.x, wc.z) - centre).dot(u)
			if absf(off) <= half_width * 0.5 + 0.01:
				lateral += off
				walk += wc.y + WALL_HEIGHT
				count += 1
		if count == 0:
			continue
		var start := u * (lateral / count)
		var reach := 0.0
		while reach < 20.0 and Geometry2D.is_point_in_polygon(start + dir * reach, outline):
			reach += 0.05
		_add_wall_walk_door(centre + start + dir * (reach + 0.02), dir, walk / count)


## The tower's outline (x, z) around the centre of its squares.
func _tower_outline(cells: Array, shape: String, flat: Vector2i) -> PackedVector2Array:
	var cs := Territory.CELL_SIZE
	var r := _bounds(cells)
	var half := Vector2(r.size) * cs / 2.0 + Vector2(0.25, 0.25)
	if shape == "":
		var attached := []
		for side in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			for c in cells:
				var n: Vector2i = c + side
				if not r.has_point(n) and _is_wallish(n):
					attached.append(side)
					break
		shape = "half" if attached.size() == 1 else "round"
		if attached.size() == 1:
			flat = attached[0]
	var outline := PackedVector2Array()
	var segments := 28
	if shape == "square":
		outline = PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)])
	elif shape == "half":
		# u runs along the wall, v points away from it.
		var away: Vector2i = -flat
		var v := Vector2(away)
		var u := Vector2(-v.y, v.x)
		var hu := absf(u.x) * half.x + absf(u.y) * half.y
		var hv := absf(v.x) * half.x + absf(v.y) * half.y
		for k in segments + 1:
			var a := PI * k / segments
			outline.append(u * hu * cos(a) + v * (-hv + 2.0 * hv * sin(a)))
	else:
		for k in segments:
			var a := TAU * k / segments
			outline.append(Vector2(cos(a) * half.x, sin(a) * half.y))
	return outline


## Draws a tower's real shape in ink on the planning table: a wash with cross-hatching
## and a thick outline. Plans are lighter; built towers are solid.
func _tower_ink(cells: Array, shape: String, flat: Vector2i, built: bool) -> void:
	var r := _bounds(cells)
	var centre := _rect_centre(r)
	var outline := _tower_outline(cells, shape, flat)
	var y := _ground(cells).y + TOWER_HEIGHT + 2.0
	var fill := SurfaceTool.new()
	fill.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris := Geometry2D.triangulate_polygon(outline)
	for k in tris:
		fill.add_vertex(Vector3(outline[k].x, 0, outline[k].y))
	_add_ink(fill.commit(), TOWER_INK, 0.75 if built else 0.25, 0.9 if built else 0.5, Vector3(centre.x, y, centre.y))
	_add_ink(_ring_mesh(outline, 0.35), INK, 1.0, 0.0, Vector3(centre.x, y + 0.1, centre.y))


## Shows where a tower would go, in its real shape, in the given colour (red when blocked).
func show_ghost(cells: Array, shape: String, flat: Vector2i, color: Color) -> void:
	var key := "%s %s %s %s" % [cells, shape, flat, color]
	if key == _ghost_key:
		return
	clear_ghost()
	_ghost_key = key
	var r := _bounds(cells)
	var centre := _rect_centre(r)
	var outline := _tower_outline(cells, shape, flat)
	var y := _ground(cells).y + TOWER_HEIGHT + 3.0
	var fill := SurfaceTool.new()
	fill.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in Geometry2D.triangulate_polygon(outline):
		fill.add_vertex(Vector3(outline[k].x, 0, outline[k].y))
	_add_ink(fill.commit(), color, 0.35, 0.0, Vector3(centre.x, y, centre.y), _ghost)
	_add_ink(_ring_mesh(outline, 0.25), color, 1.0, 0.0, Vector3(centre.x, y + 0.1, centre.y), _ghost)


## While placing a building: where its door would be (drawn with the preview).
func show_door_ghost(cells: Array, preset: String, rot: int, color: Color) -> void:
	var key := "door %s %s %s %s" % [cells, preset, rot, color]
	if key == _ghost_key:
		return
	clear_ghost()
	_ghost_key = key
	var door := territory.door_for(cells, preset, rot)
	if not door.is_empty():
		_door_marker(door, color.darkened(0.45), _ghost)


## A door on the planning table: a dark bar across the doorway and an arrow pointing out.
func _door_marker(door: Dictionary, color: Color, parent: Node) -> void:
	var cs := Territory.CELL_SIZE
	var side: Vector2i = door.side
	var at := territory.cell_center(door.door)
	var edge := Vector2(at.x, at.z) + Vector2(side) * (cs / 2.0)
	var along := Vector2(-side.y, side.x)  # along the wall
	var out := Vector2(side)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The doorway: a bar 1.2 m wide across the wall line.
	var bar := [edge - along * 0.6 - out * 0.18, edge + along * 0.6 - out * 0.18, edge + along * 0.6 + out * 0.18, edge - along * 0.6 + out * 0.18]
	for k in [0, 1, 2, 0, 2, 3]:
		st.add_vertex(Vector3(bar[k].x - edge.x, 0, bar[k].y - edge.y))
	# The arrow just outside, pointing out of the door.
	var tip := edge + out * 1.05
	var base := edge + out * 0.35
	for p in [base - along * 0.38, base + along * 0.38, tip]:
		st.add_vertex(Vector3(p.x - edge.x, 0, p.y - edge.y))
	_add_ink(st.commit(), color, 1.0, 0.0, Vector3(edge.x, at.y + 12.0, edge.y), parent)


func clear_ghost() -> void:
	if _ghost_key == "":
		return
	_ghost_key = ""
	for child in _ghost.get_children():
		child.queue_free()


## A band just inside an outline: the inked edge of a shape.
func _ring_mesh(outline: PackedVector2Array, width: float) -> ArrayMesh:
	var ring := SurfaceTool.new()
	ring.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := outline.size()
	for k in n:
		var a := outline[k]
		var b := outline[(k + 1) % n]
		var ai := a * (1.0 - width / maxf(a.length(), 0.5))
		var bi := b * (1.0 - width / maxf(b.length(), 0.5))
		for v in [a, b, bi, a, bi, ai]:
			ring.add_vertex(Vector3(v.x, 0, v.y))
	return ring.commit()


func _add_ink(mesh: Mesh, color: Color, fill: float, hatching: float, pos: Vector3, parent: Node = self) -> void:
	var m := ShaderMaterial.new()
	m.shader = InkShader
	m.render_priority = 15  # above the planning overlay (10), below labels (30)
	m.set_shader_parameter("ink", color)
	m.set_shader_parameter("fill", fill)
	m.set_shader_parameter("hatching", hatching)
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = m
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.position = pos
	parent.add_child(inst)


## Points spaced evenly along a closed outline (for battlements).
func _along_outline(points: PackedVector2Array, spacing: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var carry := 0.0
	for k in points.size():
		var a := points[k]
		var b := points[(k + 1) % points.size()]
		var length := a.distance_to(b)
		var d := carry
		while d < length:
			out.append(a.lerp(b, d / length))
			d += spacing
		carry = d - length
	return out


## A solid shape from a 2D outline (x, z): side walls plus a flat top.
func _extrude(points: PackedVector2Array, y0: float, y1: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := points.size()
	for k in n:
		var a := points[k]
		var b := points[(k + 1) % n]
		var e := (b - a).normalized()
		var normal := Vector3(e.y, 0, -e.x)
		var mid := (a + b) * 0.5
		if normal.x * mid.x + normal.z * mid.y < 0.0:
			normal = -normal
		var quad := [Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y)]
		_double_tri(st, quad[0], quad[1], quad[2], normal)
		_double_tri(st, quad[0], quad[2], quad[3], normal)
	var tris := Geometry2D.triangulate_polygon(points)
	for k in range(0, tris.size(), 3):
		var p0 := points[tris[k]]
		var p1 := points[tris[k + 1]]
		var p2 := points[tris[k + 2]]
		_double_tri(st, Vector3(p0.x, y1, p0.y), Vector3(p1.x, y1, p1.y), Vector3(p2.x, y1, p2.y), Vector3.UP)
	return st.commit()


## Adds a triangle facing both ways, so it shows whichever way it was wound.
func _double_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	for v in [a, b, c, a, c, b]:
		st.set_normal(normal)
		st.add_vertex(v)


# --- Buildings ------------------------------------------------------------------------
# Any drawn shape is split into rectangles; each gets walls and a pitched roof,
# which gives L-shapes and bigger outlines a natural medieval roofline.

func _build_building(id: int, cells: Array) -> void:
	var t := territory
	var type: int = t.pieces[id].type if t.pieces.has(id) else 0
	var style := Blueprints.look(type)
	var wall_mat: Material = _material("stone") if style.get("stone", false) else _material("building", style.get("wall", Color.BLACK), style.get("timber", false))
	var roof_mat := _material("roof", style.roof)
	var g := _ground(cells)
	var rects := _rectangles(cells)
	var extra: String = style.get("extra", "")
	if extra == "well":
		_build_well(cells, g)
		_add_label(t.piece_name(id), cells, g.y + 2.5)
		return
	var highest := _build_body(id, rects, g, g.y + style.height, wall_mat, roof_mat)
	_add_door(id, rects[0], g.y)
	if extra != "":
		highest = maxf(highest, _add_extra(extra, id, rects, g, g.y + style.height, style))
	_add_label(t.piece_name(id), cells, highest)


## A zone's name and what it is for, written on the planning table.
func _zone_label(id: int, cells: Array) -> void:
	var piece: Dictionary = Blueprints.CATALOG.get(territory.preset_of(id), {})
	var text: String = piece.get("name", "Zone")
	if piece.has("trains"):
		text += ": %d at a time" % (cells.size() / int(piece.per))
	elif piece.has("per"):
		text += ": %d gardeners" % (cells.size() / int(piece.per))
	_add_label(text, cells, _ground(cells).y + 1.0, 1.6)


## A stone well with a little roof on two posts, and a bucket.
func _build_well(cells: Array, g: Vector2) -> void:
	var c := territory.cell_center(cells[0])
	var ring := CylinderMesh.new()
	ring.top_radius = 0.75
	ring.bottom_radius = 0.8
	ring.height = 0.9
	ring.radial_segments = 12
	_add(ring, _material("stone"), Transform3D(Basis(), Vector3(c.x, g.y + 0.45, c.z)))
	for side in [-1.0, 1.0]:
		_add(_box(Vector3(0.12, 1.8, 0.12)), _material("prop", WOOD), Transform3D(Basis(), Vector3(c.x + side * 0.7, g.y + 0.9, c.z)))
	var roof := PrismMesh.new()
	roof.size = Vector3(1.9, 0.6, 1.2)
	_add(roof, _material("roof", Color(0.45, 0.3, 0.2)), Transform3D(Basis(), Vector3(c.x, g.y + 2.1, c.z)))
	_add(_box(Vector3(1.5, 0.08, 0.08)), _material("prop", WOOD), Transform3D(Basis(), Vector3(c.x, g.y + 1.55, c.z)))


## Something that makes a building recognisable from afar. Returns its highest point.
func _add_extra(kind: String, id: int, rects: Array, g: Vector2, wall_top: float, style: Dictionary) -> float:
	var r: Rect2i = rects[0]
	var cs := Territory.CELL_SIZE
	var c := _rect_centre(r)
	var size := Vector2(r.size) * cs
	var along_x := size.x >= size.y
	var roof_top := wall_top + minf(size.x, size.y) * 0.5
	var front := _door_side(id)
	match kind:
		"chimney":
			var p := Vector3(c.x + size.x * 0.25, 0.0, c.y - size.y * 0.2)
			_add(_box(Vector3(0.7, roof_top - wall_top + 1.4, 0.7)), _material("stone"), Transform3D(Basis(), Vector3(p.x, (wall_top + roof_top + 1.4) / 2.0, p.z)))
			return roof_top + 1.4
		"spire":
			var end := (size.x * 0.5 - 1.6) if along_x else (size.y * 0.5 - 1.6)
			var p := Vector3(c.x + (end if along_x else 0.0), 0.0, c.y + (0.0 if along_x else end))
			var top := roof_top + 3.0
			_add(_box(Vector3(3.0, top - g.x, 3.0)), _material("stone"), Transform3D(Basis(), Vector3(p.x, (top + g.x) / 2.0, p.z)))
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 2.2
			cone.height = 5.5
			cone.radial_segments = 4
			_add(cone, _material("roof", style.roof), Transform3D(Basis(Vector3.UP, PI / 4.0), Vector3(p.x, top + 2.75, p.z)))
			return top + 5.5
		"sails":
			# Four sails on a hub, facing out of the door side.
			var face := Vector2(front) * (Vector2(size) / 2.0 + Vector2(0.3, 0.3))
			var hub := Vector3(c.x + face.x, wall_top + 1.0, c.y + face.y)
			var turn := Basis(Vector3.UP, atan2(float(front.x), float(front.y)))
			for k in 4:
				var blade := turn * Basis(Vector3.FORWARD, k * PI / 2.0 + 0.35)
				_add(_box(Vector3(0.9, 4.6, 0.06)), _material("prop", Color(0.9, 0.86, 0.76)), Transform3D(blade, hub + blade * Vector3(0.0, 2.5, 0.0)))
			return hub.y + 4.8
		"mound":
			var mound := SphereMesh.new()
			mound.radius = 1.5
			mound.height = 1.8
			var p := Vector3(c.x - Vector2(front).x * (size.x / 2.0 + 1.4), g.y + 0.3, c.y - Vector2(front).y * (size.y / 2.0 + 1.4))
			_add(mound, _material("prop", Color(0.2, 0.18, 0.16)), Transform3D(Basis(), p))
		"racks":
			var side := Vector2(front.y, -front.x)
			var base := Vector2(c.x, c.y) + side * (maxf(size.x, size.y) / 2.0 + 1.0)
			for k in [-1.0, 1.0]:
				var post: Vector2 = base + Vector2(front) * k * 1.0
				_add(_box(Vector3(0.1, 1.6, 0.1)), _material("prop", WOOD), Transform3D(Basis(), Vector3(post.x, g.y + 0.8, post.y)))
			var bar := Basis(Vector3.UP, atan2(float(front.x), float(front.y)))
			_add(_box(Vector3(0.08, 0.08, 2.1)), _material("prop", WOOD), Transform3D(bar, Vector3(base.x, g.y + 1.55, base.y)))
			_add(_box(Vector3(0.05, 0.9, 1.6)), _material("prop", Color(0.6, 0.45, 0.3)), Transform3D(bar, Vector3(base.x, g.y + 1.1, base.y)))
		"sign":
			var at := Vector2(c.x, c.y) + Vector2(front) * (Vector2(size) / 2.0 + Vector2(0.45, 0.45)) + Vector2(-front.y, front.x) * 1.2
			_add(_box(Vector3(0.6, 0.45, 0.06)), _material("prop", Color(0.55, 0.3, 0.15)), Transform3D(Basis(Vector3.UP, atan2(float(front.x), float(front.y))), Vector3(at.x, g.y + 2.6, at.y)))
	return wall_top


func _door_side(id: int) -> Vector2i:
	var e := territory.entrance_of(id)
	return e.side if not e.is_empty() else Vector2i.DOWN


## Walls and a pitched roof for each rectangle of a building. Returns the highest point.
func _build_body(id: int, rects: Array, g: Vector2, wall_top: float, wall_mat: Material, roof_mat: Material) -> float:
	var cs := Territory.CELL_SIZE
	var highest := wall_top
	for r in rects:
		var sides := {}  # side -> {"wall": squares of castle wall along it, "own": squares of this building, "length"}
		for side in SIDES:
			sides[side] = _side_info(r, side, id)
		# Walls: pushed slightly into a castle wall behind them (so the two never flicker),
		# and pulled in a little elsewhere (so neighbouring buildings don't either).
		var lo := Vector2(r.position) * cs
		var hi := Vector2(r.end) * cs
		lo.x += _side_offset(sides[Vector2i.LEFT])
		hi.x -= _side_offset(sides[Vector2i.RIGHT])
		lo.y += _side_offset(sides[Vector2i.UP])
		hi.y -= _side_offset(sides[Vector2i.DOWN])
		var centre := (lo + hi) / 2.0
		var size := hi - lo
		_add(_box(Vector3(size.x, wall_top - g.x, size.y)), wall_mat, Transform3D(Basis(), Vector3(centre.x, (wall_top + g.x) / 2.0, centre.y)))
		# A pitched roof along the long side.
		var along_x := size.x >= size.y
		var span := minf(size.x, size.y)
		var roof_h := span * 0.5
		var prism := PrismMesh.new()
		prism.size = Vector3(span + 0.7, roof_h, maxf(size.x, size.y) + 0.7)
		var roof_basis := Basis(Vector3.UP, PI / 2.0) if along_x else Basis()
		_add(prism, roof_mat, Transform3D(roof_basis, Vector3(centre.x, wall_top + roof_h / 2.0, centre.y)))
		highest = maxf(highest, wall_top + roof_h)
	return highest


const SIDES := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
## What lies along one side of a rectangle of a building: castle wall, the same building, or open ground.
func _side_info(r: Rect2i, side: Vector2i, id: int) -> Dictionary:
	var squares: Array[Vector2i] = []
	if side.y != 0:
		var y := r.position.y - 1 if side.y < 0 else r.end.y
		for x in range(r.position.x, r.end.x):
			squares.append(Vector2i(x, y))
	else:
		var x := r.position.x - 1 if side.x < 0 else r.end.x
		for y in range(r.position.y, r.end.y):
			squares.append(Vector2i(x, y))
	var wall := 0
	var own := 0
	for c in squares:
		if _is_wallish(c):
			wall += 1
		elif territory.building_at(c) == id:
			own += 1
	return {"wall": wall, "own": own, "length": squares.size()}


## How far a building's wall moves in from its squares' edge: -0.3 = into a castle wall.
func _side_offset(info: Dictionary) -> float:
	if info.wall == info.length:
		return -0.3
	if info.own == info.length:
		return 0.0  # joins another part of the same building
	return 0.1


## The front door, where people go in (Territory.entrance_of); if no side is free, on the
## first side of the main part that opens onto free ground.
func _add_door(id: int, r: Rect2i, ground: float) -> void:
	var cs := Territory.CELL_SIZE
	var e := territory.entrance_of(id)
	if not e.is_empty():
		var at := territory.cell_center(e.door)
		var side: Vector2i = e.side
		var pos := Vector3(at.x + side.x * (cs / 2.0 - 0.05), ground + 1.05, at.z + side.y * (cs / 2.0 - 0.05))
		_add(_box(Vector3(1.1, 2.1, 0.15)), _material("prop", WOOD), Transform3D(Basis(Vector3.UP, PI / 2.0) if side.x != 0 else Basis(), pos))
		return
	for side in [Vector2i.DOWN, Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT]:
		var mid := r.get_center()
		var outside: Vector2i = (Vector2i(mid.x, r.end.y) if side == Vector2i.DOWN else Vector2i(mid.x, r.position.y - 1) if side == Vector2i.UP
				else Vector2i(r.end.x, mid.y) if side == Vector2i.RIGHT else Vector2i(r.position.x - 1, mid.y))
		if _is_wallish(outside) or territory.building_at(outside) == id:
			continue
		var c := _rect_centre(r)
		var half := Vector2(r.size) * cs / 2.0
		var pos := Vector3(c.x + side.x * (half.x + 0.05), ground + 1.05, c.y + side.y * (half.y + 0.05))
		var basis := Basis(Vector3.UP, PI / 2.0) if side.x != 0 else Basis()
		_add(_box(Vector3(1.1, 2.1, 0.15)), _material("prop", WOOD), Transform3D(basis, pos))
		return


## A wooden door, its bottom at `bottom`, set into a face looking along `facing` (x, z).
func _add_wall_walk_door(pos: Vector2, facing: Vector2, bottom: float) -> void:
	var basis := Basis(Vector3.UP, atan2(facing.x, facing.y))
	_add(_box(Vector3(1.1, 2.1, 0.2)), _material("prop", WOOD), Transform3D(basis, Vector3(pos.x, bottom + 1.05, pos.y)))


## Greedy split of a set of squares into rectangles, largest-first from the top-left.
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


## The building's name written in ink, lying flat; shown only on the planning table.
func _add_label(text: String, cells: Array, height: float, max_size := 3.0) -> void:
	var r := _bounds(cells)
	var centre := _rect_centre(r)
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.outline_size = 14
	label.modulate = INK
	label.outline_modulate = PAPER
	# Write along the longer side, and small enough to fit inside the building.
	var cs := Territory.CELL_SIZE
	var along := maxf(r.size.x, r.size.y) * cs
	var across := minf(r.size.x, r.size.y) * cs
	var fit_length := along * 0.85 / (text.length() * 64.0 * 0.55)
	var fit_height := clampf(across * 0.35, 0.8, max_size) / 64.0
	label.pixel_size = minf(fit_length, fit_height)
	label.no_depth_test = true
	label.shaded = false
	label.double_sided = true
	label.render_priority = 30
	label.outline_render_priority = 29
	label.rotation = Vector3(-PI / 2.0, PI / 2.0 if r.size.y > r.size.x else 0.0, 0)
	label.position = Vector3(centre.x, height + 2.0, centre.y)
	label.visible = labels_visible
	add_child(label)
	_labels.append(label)
