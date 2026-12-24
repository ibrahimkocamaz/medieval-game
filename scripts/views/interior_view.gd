class_name InteriorView
extends Node2D
## The insides of the buildings, shown when the lord lifts the roofs (I key / "Interiors" button):
## the floor (planks, flagstones or beaten earth), the walls with the doorway, and the furniture
## of each building's ready-made layout (Interiors). Drawn once; showing and hiding only fades it
## (modulate), and the roofs in WorldView fade the other way. Not on the planning table.

signal toggled(shown: bool)

const BLEND := 4.0  # fades in a quarter of a second
const INK := Color(0.16, 0.12, 0.09)
const WOOD := Color(0.56, 0.39, 0.23)
const DARK_WOOD := Color(0.38, 0.25, 0.14)
const STONE := Color(0.6, 0.58, 0.54)
const IRON := Color(0.3, 0.3, 0.32)
const STRAW := Color(0.83, 0.72, 0.42)
const LINEN := Color(0.9, 0.86, 0.76)
const BLANKETS := [Color(0.55, 0.22, 0.18), Color(0.28, 0.36, 0.55), Color(0.4, 0.48, 0.28), Color(0.6, 0.5, 0.3), Color(0.45, 0.3, 0.42)]
const EARTH_LOOKS := [6, 7, 8, 9, 11, 16, 17, 21, 22, 24, 29, 30]  # huts, yards, barns: beaten earth floors

var territory: Territory
var interiors: Interiors
var rig
var shown := false
var lift := 0.0  # 0 = roofs on ... 1 = insides shown (eased)


func setup(t: Territory, i: Interiors, camera_rig) -> void:
	territory = t
	interiors = i
	rig = camera_rig
	t.plans_changed.connect(queue_redraw)
	modulate.a = 0.0
	visible = false


func toggle() -> void:
	shown = not shown
	toggled.emit(shown)


func _process(delta: float) -> void:
	var goal := 1.0 if shown else 0.0
	lift = move_toward(lift, goal, delta * BLEND)
	var paper: float = rig.eased if rig else 0.0
	var a := lift * (1.0 - smoothstep(0.55, 0.95, paper))
	modulate.a = a
	visible = a > 0.0


## How much the insides show right now (0 = roofs, 1 = insides), for people inside and roofs.
func amount() -> float:
	return modulate.a


func _draw() -> void:
	if territory == null:
		return
	for id in territory.piece_ids():
		if interiors.has_inside(id):
			_draw_inside(id)


func _draw_inside(id: int) -> void:
	var t := territory
	var cs := Territory.CELL_SIZE
	var cells: Array = t.piece_cells(id)
	var look_index := int(t.pieces[id].get("type", 0))
	var look := Blueprints.look(look_index)
	var own := {}
	for c in cells:
		own[c] = true
	# Floor.
	var floor_kind := "earth" if look_index in EARTH_LOOKS else "stone" if look.get("stone", false) else "planks"
	for c in cells:
		_draw_floor(Rect2(Vector2(c) * cs, Vector2(cs, cs)), floor_kind, c)
	# Furniture.
	for item in interiors.items(id):
		draw_set_transform(item.pos, item.angle)
		_draw_item(item.kind, item.size, item.seed)
	draw_set_transform(Vector2.ZERO, 0.0)
	# Walls on every outer edge, open at the doorway.
	var wall: Color = STONE.darkened(0.1) if look.get("stone", false) else look.get("wall", Color(0.7, 0.6, 0.45)).darkened(0.3)
	var door: Dictionary = t.entrance_of(id)
	var th := 0.32
	for c in cells:
		var r := Rect2(Vector2(c) * cs, Vector2(cs, cs))
		for side in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if own.has(c + side):
				continue
			var a: Vector2
			var b: Vector2
			match side:
				Vector2i.UP: a = r.position; b = Vector2(r.end.x, r.position.y)
				Vector2i.DOWN: a = Vector2(r.position.x, r.end.y); b = r.end
				Vector2i.LEFT: a = r.position; b = Vector2(r.position.x, r.end.y)
				_: a = Vector2(r.end.x, r.position.y); b = r.end
			var inward := -Vector2(side) * th * 0.5
			if not door.is_empty() and door.door == c and door.side == side:
				var mid := (a + b) / 2.0
				var along := (b - a).normalized()
				_wall(a, mid - along * 0.7, inward, wall, th)
				_wall(mid + along * 0.7, b, inward, wall, th)
				# The door leaf, swung open inwards against the wall.
				var hinge := mid - along * 0.7 - Vector2(side) * th * 0.5
				draw_line(hinge, hinge - Vector2(side) * 1.2, DARK_WOOD, 0.14)
			else:
				_wall(a, b, inward, wall, th)


func _wall(a: Vector2, b: Vector2, inward: Vector2, colour: Color, th: float) -> void:
	draw_line(a + inward, b + inward, INK, th + 0.1)
	draw_line(a + inward, b + inward, colour, th)


func _draw_floor(r: Rect2, kind: String, c: Vector2i) -> void:
	match kind:
		"planks":
			draw_rect(r, Color(0.66, 0.5, 0.33))
			for k in 4:
				var y: float = r.position.y + (k + 1) * r.size.y / 4.0
				draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0.5, 0.36, 0.22), 0.04)
			var x: float = r.position.x + (0.3 + 0.4 * float((c.x * 7 + c.y * 3) % 5) / 4.0) * r.size.x
			draw_line(Vector2(x, r.position.y), Vector2(x, r.position.y + r.size.y / 2.0), Color(0.5, 0.36, 0.22), 0.04)
		"stone":
			draw_rect(r, Color(0.64, 0.62, 0.58))
			draw_line(Vector2(r.position.x, r.get_center().y), Vector2(r.end.x, r.get_center().y), Color(0.5, 0.48, 0.45), 0.05)
			var off := 0.5 if (c.y % 2) == 0 else 0.0
			draw_line(Vector2(r.position.x + r.size.x * (0.25 + off), r.position.y), Vector2(r.position.x + r.size.x * (0.25 + off), r.get_center().y), Color(0.5, 0.48, 0.45), 0.05)
			draw_line(Vector2(r.position.x + r.size.x * (0.75 - off), r.get_center().y), Vector2(r.position.x + r.size.x * (0.75 - off), r.end.y), Color(0.5, 0.48, 0.45), 0.05)
		_:
			draw_rect(r, Color(0.55, 0.45, 0.32))
			for k in 3:
				var h := float((c.x * 31 + c.y * 17 + k * 11) % 97) / 97.0
				var p := r.position + Vector2(fmod(h * 7.3, 1.0), fmod(h * 3.7, 1.0)) * r.size
				draw_circle(p, 0.08, Color(0.62, 0.52, 0.36))


# --- Furniture, drawn around its centre in its own turned frame (y = towards the back wall
# at rotation 0 is -y) -------------------------------------------------------------------------

func _draw_item(kind: String, s: Vector2, n_seed: int) -> void:
	var r := Rect2(-s / 2.0, s)
	var small := minf(s.x, s.y)
	match kind:
		"bed", "bunk":
			draw_rect(r, DARK_WOOD)
			var mattress := r.grow(-0.08)
			draw_rect(mattress, LINEN)
			var blanket := Rect2(mattress.position + Vector2(0, mattress.size.y * 0.35), Vector2(mattress.size.x, mattress.size.y * 0.65))
			draw_rect(blanket, BLANKETS[n_seed % BLANKETS.size()])
			draw_rect(Rect2(mattress.position + Vector2(0.1, 0.08), Vector2(mattress.size.x - 0.2, mattress.size.y * 0.2)), Color(0.96, 0.94, 0.88))
			if kind == "bunk":
				draw_line(Vector2(r.position.x, 0.15), Vector2(r.end.x, 0.15), DARK_WOOD, 0.08)
		"pallet":
			draw_rect(r, STRAW)
			draw_rect(Rect2(r.position + Vector2(0.05, r.size.y * 0.4), Vector2(r.size.x - 0.1, r.size.y * 0.55)), BLANKETS[n_seed % BLANKETS.size()].lightened(0.15))
		"hearth":
			if absf(s.x - s.y) > 0.3:  # a long hearth
				draw_rect(r, STONE)
				draw_rect(r.grow(-0.18), Color(0.2, 0.15, 0.12))
				draw_rect(r.grow(-0.3), Color(0.9, 0.45, 0.12))
			else:
				draw_circle(Vector2.ZERO, small / 2.0, STONE)
				draw_circle(Vector2.ZERO, small / 2.0 - 0.16, Color(0.2, 0.15, 0.12))
				draw_circle(Vector2.ZERO, small / 4.0, Color(0.92, 0.48, 0.12))
				draw_circle(Vector2.ZERO, small / 8.0, Color(1.0, 0.85, 0.4))
		"table", "workbench", "counter", "stonebench", "dais":
			var top := {"table": WOOD, "workbench": DARK_WOOD.lightened(0.1), "counter": DARK_WOOD, "stonebench": STONE, "dais": WOOD.lightened(0.15)}[kind] as Color
			draw_rect(r, top)
			draw_rect(r, INK, false, 0.05)
			if kind != "stonebench":
				var along_x := s.x >= s.y
				for k in range(1, 3):
					if along_x:
						var y: float = r.position.y + r.size.y * k / 3.0
						draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), top.darkened(0.2), 0.03)
					else:
						var x: float = r.position.x + r.size.x * k / 3.0
						draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), top.darkened(0.2), 0.03)
			if kind == "workbench":
				draw_rect(Rect2(r.position + r.size * Vector2(0.2, 0.3), Vector2(0.3, 0.12)), IRON)
				draw_circle(r.position + r.size * Vector2(0.7, 0.5), 0.1, IRON)
		"round":
			draw_circle(Vector2.ZERO, small / 2.0, WOOD)
			draw_arc(Vector2.ZERO, small / 2.0, 0, TAU, 20, INK, 0.05)
			draw_circle(Vector2(0.15, -0.1), 0.12, Color(0.7, 0.6, 0.45))  # a mug
		"bench", "pew", "chair":
			draw_rect(r, WOOD if kind != "pew" else DARK_WOOD)
			draw_rect(r, INK, false, 0.04)
			if kind == "chair":
				draw_rect(Rect2(r.position, Vector2(r.size.x, 0.12)), DARK_WOOD)
		"chest":
			draw_rect(r, DARK_WOOD)
			draw_rect(r, INK, false, 0.05)
			for f in [0.25, 0.75]:
				var x: float = r.position.x + r.size.x * f
				draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), IRON, 0.06)
		"barrel", "churn":
			draw_circle(Vector2.ZERO, small / 2.0, WOOD)
			draw_arc(Vector2.ZERO, small / 2.0, 0, TAU, 16, IRON, 0.06)
			draw_arc(Vector2.ZERO, small / 2.0 - 0.12, 0, TAU, 16, DARK_WOOD, 0.04)
		"barrels":
			for g in _grid(r, 0.7):
				var p: Vector2 = g[0]
				var d: float = g[1]
				draw_circle(p, d * 0.45, WOOD)
				draw_arc(p, d * 0.45, 0, TAU, 12, IRON, 0.05)
		"sacks":
			for g in _grid(r, 0.6):
				var p: Vector2 = g[0]
				var d: float = g[1]
				draw_circle(p, d * 0.47, Color(0.78, 0.68, 0.48))
				draw_circle(p + Vector2(0, -d * 0.3), d * 0.12, Color(0.6, 0.5, 0.33))
		"crates":
			for g in _grid(r, 0.8):
				var p: Vector2 = g[0]
				var d: float = g[1]
				draw_rect(Rect2(p - Vector2(d, d) * 0.44, Vector2(d, d) * 0.88), WOOD)
				draw_rect(Rect2(p - Vector2(d, d) * 0.44, Vector2(d, d) * 0.88), DARK_WOOD, false, 0.05)
				draw_line(p - Vector2(d, d) * 0.44, p + Vector2(d, d) * 0.44, DARK_WOOD, 0.04)
		"baskets":
			for g in _grid(r, 0.55):
				var p: Vector2 = g[0]
				var d: float = g[1]
				draw_circle(p, d * 0.45, Color(0.6, 0.46, 0.26))
				draw_circle(p, d * 0.3, Color(0.45, 0.6, 0.3))
		"woodpile", "logs":
			if kind == "logs":
				var n := maxi(2, int(s.y / 0.4))
				for k in n:
					var y: float = r.position.y + (k + 0.5) * s.y / n
					draw_line(Vector2(r.position.x + 0.1, y), Vector2(r.end.x - 0.1, y), Color(0.5, 0.34, 0.2), s.y / n * 0.9)
					draw_circle(Vector2(r.end.x - 0.1, y), s.y / n * 0.45, Color(0.78, 0.62, 0.42))
			else:
				for g in _grid(r, 0.3):
					var p: Vector2 = g[0]
					var d: float = g[1]
					draw_circle(p, d * 0.48, Color(0.72, 0.56, 0.36))
					draw_arc(p, d * 0.48, 0, TAU, 8, Color(0.45, 0.3, 0.18), 0.03)
		"planks":
			draw_rect(r, Color(0.76, 0.6, 0.4))
			var n := maxi(2, int(s.y / 0.3))
			for k in n:
				var y: float = r.position.y + k * s.y / n
				draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0.55, 0.4, 0.25), 0.03)
		"blocks":
			for g in _grid(r, 0.7):
				var p: Vector2 = g[0]
				var d: float = g[1]
				draw_rect(Rect2(p - Vector2(d, d * 0.8) * 0.45, Vector2(d, d * 0.8) * 0.9), STONE.lightened(0.05))
				draw_rect(Rect2(p - Vector2(d, d * 0.8) * 0.45, Vector2(d, d * 0.8) * 0.9), STONE.darkened(0.3), false, 0.04)
		"ore":
			for g in _grid(r, 0.4):
				var p: Vector2 = g[0]
				var d: float = g[1]
				draw_circle(p, d * 0.5, Color(0.45, 0.3, 0.26))
		"clay":
			for g in _grid(r, 0.5):
				var p: Vector2 = g[0]
				var d: float = g[1]
				draw_circle(p, d * 0.55, Color(0.72, 0.46, 0.3))
		"iron":
			var n := maxi(2, int(s.y / 0.25))
			for k in n:
				var y: float = r.position.y + (k + 0.5) * s.y / n
				draw_line(Vector2(r.position.x + 0.1, y), Vector2(r.end.x - 0.1, y), IRON.lightened(0.1 * (k % 2)), s.y / n * 0.7)
		"hides":
			draw_rect(r, Color(0.66, 0.5, 0.34))
			draw_rect(r.grow(-0.15), Color(0.58, 0.42, 0.28))
		"bin":
			draw_rect(r, DARK_WOOD)
			draw_rect(r.grow(-0.12), Color(0.86, 0.72, 0.36))
		"shelf":
			draw_rect(r, DARK_WOOD)
			var n := maxi(2, int(maxf(s.x, s.y) / 0.35))
			for k in n:
				var f: float = (k + 0.5) / n
				var p := r.position + (Vector2(r.size.x * f, r.size.y * 0.5) if s.x > s.y else Vector2(r.size.x * 0.5, r.size.y * f))
				draw_circle(p, small * 0.28, BLANKETS[(n_seed + k) % BLANKETS.size()].lightened(0.2))
		"cart":
			draw_rect(Rect2(r.position + Vector2(0.25, 0.2), Vector2(r.size.x - 0.5, r.size.y * 0.7)), WOOD)
			draw_rect(Rect2(r.position + Vector2(0.25, 0.2), Vector2(r.size.x - 0.5, r.size.y * 0.7)), DARK_WOOD, false, 0.08)
			for x in [r.position.x + 0.1, r.end.x - 0.1]:
				draw_line(Vector2(x, -0.45), Vector2(x, 0.45), IRON, 0.16)  # wheels
			draw_line(Vector2(-0.35, r.position.y + r.size.y * 0.9), Vector2(-0.35, r.end.y), DARK_WOOD, 0.07)
			draw_line(Vector2(0.35, r.position.y + r.size.y * 0.9), Vector2(0.35, r.end.y), DARK_WOOD, 0.07)
		"wheel":
			draw_arc(Vector2.ZERO, small * 0.45, 0, TAU, 16, DARK_WOOD, 0.1)
			for k in 4:
				draw_line(Vector2.from_angle(k * PI / 4.0) * small * 0.45, -Vector2.from_angle(k * PI / 4.0) * small * 0.45, WOOD, 0.05)
		"spin":
			draw_arc(Vector2.ZERO, small * 0.45, 0, TAU, 16, DARK_WOOD, 0.07)
			for k in 3:
				var a := k * PI / 3.0
				draw_line(Vector2.from_angle(a) * small * 0.45, -Vector2.from_angle(a) * small * 0.45, WOOD, 0.04)
		"stairs":
			draw_rect(r, WOOD)
			var n := int(s.y / 0.3)
			for k in n:
				var y: float = r.position.y + k * s.y / n
				draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), DARK_WOOD, 0.04)
		"scales":
			draw_line(Vector2(r.position.x, 0), Vector2(r.end.x, 0), IRON, 0.06)
			draw_circle(Vector2(r.position.x + 0.15, 0), 0.15, Color(0.7, 0.55, 0.3))
			draw_circle(Vector2(r.end.x - 0.15, 0), 0.15, Color(0.7, 0.55, 0.3))
		"millstone", "grindstone":
			draw_circle(Vector2.ZERO, small / 2.0, Color(0.68, 0.66, 0.62))
			draw_arc(Vector2.ZERO, small / 2.0, 0, TAU, 24, STONE.darkened(0.35), 0.05)
			for k in 6:
				draw_line(Vector2.ZERO, Vector2.from_angle(k * TAU / 6.0) * small * 0.45, STONE.darkened(0.2), 0.03)
			draw_circle(Vector2.ZERO, small * 0.1, Color(0.3, 0.28, 0.26))
		"gears":
			draw_circle(Vector2(-s.x * 0.2, 0), small * 0.45, WOOD)
			draw_circle(Vector2(s.x * 0.28, 0), small * 0.3, DARK_WOOD)
			draw_line(Vector2(r.position.x, 0), Vector2(r.end.x, 0), DARK_WOOD, 0.1)
		"oven", "kiln", "furnace":
			var brick := Color(0.66, 0.4, 0.3) if kind != "furnace" else STONE
			if kind == "kiln":
				draw_rect(r, brick)
				draw_rect(r.grow(-0.3), Color(0.35, 0.2, 0.15))
				draw_rect(Rect2(Vector2(-0.35, r.end.y - 0.5), Vector2(0.7, 0.5)), Color(0.95, 0.5, 0.15))
			else:
				draw_circle(Vector2.ZERO, small / 2.0, brick)
				draw_arc(Vector2.ZERO, small / 2.0, 0, TAU, 20, brick.darkened(0.35), 0.06)
				draw_circle(Vector2.ZERO, small * 0.22, Color(0.95, 0.5, 0.15))
				draw_rect(Rect2(Vector2(-0.25, small * 0.3), Vector2(0.5, small * 0.22)), Color(0.15, 0.1, 0.08))
		"forge":
			draw_rect(r, STONE)
			draw_rect(r.grow(-0.25), Color(0.18, 0.13, 0.11))
			for g in _grid(r.grow(-0.3), 0.25):
				var p: Vector2 = g[0]
				var d: float = g[1]
				draw_circle(p, d * 0.4, Color(0.95, 0.45 + 0.1 * sin(p.x * 9.0), 0.12))
		"bellows":
			draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.2), Vector2(r.size.x, r.size.y * 0.7)), Color(0.45, 0.3, 0.2))
			draw_line(Vector2(0, r.position.y), Vector2(0, r.position.y + r.size.y * 0.3), DARK_WOOD, 0.08)
		"anvil":
			draw_rect(Rect2(r.position + Vector2(r.size.x * 0.2, 0), Vector2(r.size.x * 0.8, r.size.y)), IRON)
			draw_circle(Vector2(r.position.x + r.size.x * 0.2, 0), r.size.y * 0.35, IRON)
			draw_rect(Rect2(r.position + Vector2(r.size.x * 0.25, r.size.y * 0.15), Vector2(r.size.x * 0.65, r.size.y * 0.3)), IRON.lightened(0.25))
		"kettle":
			draw_circle(Vector2.ZERO, small / 2.0, STONE)
			draw_circle(Vector2.ZERO, small / 2.0 - 0.2, Color(0.74, 0.46, 0.25))
			draw_circle(Vector2.ZERO, small / 2.0 - 0.38, Color(0.5, 0.33, 0.15))
		"vat", "tanvat":
			draw_circle(Vector2.ZERO, small / 2.0, WOOD)
			draw_arc(Vector2.ZERO, small / 2.0, 0, TAU, 20, IRON, 0.06)
			draw_circle(Vector2.ZERO, small / 2.0 - 0.14, Color(0.55, 0.38, 0.16) if kind == "vat" else Color(0.36, 0.24, 0.16))
		"rack", "hooks":
			if s.x >= s.y:
				draw_line(Vector2(r.position.x, 0), Vector2(r.end.x, 0), DARK_WOOD, 0.08)
			else:
				draw_line(Vector2(0, r.position.y), Vector2(0, r.end.y), DARK_WOOD, 0.08)
			var n := maxi(2, int(maxf(s.x, s.y) / 0.45))
			for k in n:
				var f: float = (k + 0.5) / n
				var p := Vector2(r.position.x + r.size.x * f, 0) if s.x >= s.y else Vector2(0, r.position.y + r.size.y * f)
				var c := Color(0.62, 0.45, 0.3) if kind == "hooks" else Color(0.5, 0.6, 0.35) if n_seed % 2 == 0 else Color(0.66, 0.5, 0.34)
				draw_rect(Rect2(p - Vector2(0.15, 0.15), Vector2(0.3, 0.3)), c)
		"nets":
			draw_rect(r, Color(0.5, 0.45, 0.35, 0.6))
			for k in range(1, 6):
				var x: float = r.position.x + r.size.x * k / 6.0
				var y: float = r.position.y + r.size.y * k / 6.0
				draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0.35, 0.3, 0.22), 0.03)
				draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0.35, 0.3, 0.22), 0.03)
		"oars":
			draw_line(Vector2(-0.1, r.position.y), Vector2(-0.1, r.end.y), WOOD, 0.08)
			draw_line(Vector2(0.12, r.position.y), Vector2(0.12, r.end.y), WOOD, 0.08)
		"arms", "tools":
			var along_x := s.x >= s.y
			if along_x:
				draw_line(Vector2(r.position.x, 0), Vector2(r.end.x, 0), DARK_WOOD, 0.1)
			else:
				draw_line(Vector2(0, r.position.y), Vector2(0, r.end.y), DARK_WOOD, 0.1)
			var n := maxi(2, int(maxf(s.x, s.y) / 0.35))
			for k in n:
				var f: float = (k + 0.5) / n
				var p := Vector2(r.position.x + r.size.x * f, 0) if along_x else Vector2(0, r.position.y + r.size.y * f)
				var across := Vector2(0, 1) if along_x else Vector2(1, 0)
				draw_line(p - across * 0.3, p + across * 0.25, WOOD, 0.05)
				draw_circle(p - across * 0.3, 0.06, IRON.lightened(0.4))
		"shields":
			var n := maxi(2, int(maxf(s.x, s.y) / 0.6))
			for k in n:
				var f: float = (k + 0.5) / n
				var p := Vector2(r.position.x + r.size.x * f, 0) if s.x >= s.y else Vector2(0, r.position.y + r.size.y * f)
				draw_circle(p, 0.26, [Color(0.62, 0.14, 0.12), Color(0.85, 0.78, 0.55)][k % 2])
				draw_circle(p, 0.07, IRON)
		"stand", "dummy":
			draw_circle(Vector2.ZERO, small / 2.0, IRON.lightened(0.35) if kind == "stand" else BLANKETS[n_seed % BLANKETS.size()])
			draw_line(Vector2(-small / 2.0, 0), Vector2(small / 2.0, 0), DARK_WOOD, 0.06)
		"block":
			draw_circle(Vector2.ZERO, small / 2.0, Color(0.66, 0.5, 0.32))
			draw_arc(Vector2.ZERO, small * 0.3, 0, TAU, 12, Color(0.5, 0.36, 0.22), 0.03)
			draw_line(Vector2(-0.1, -0.1), Vector2(0.25, 0.2), IRON, 0.06)  # the axe in it
		"seedlings":
			draw_rect(r, Color(0.42, 0.32, 0.22))
			for g in _grid(r, 0.35):
				var p: Vector2 = g[0]
				var d: float = g[1]
				draw_circle(p, d * 0.3, Color(0.35, 0.6, 0.25))
		"shaft":
			draw_rect(r, DARK_WOOD)
			draw_rect(r.grow(-0.2), Color(0.06, 0.05, 0.05))
			draw_line(Vector2(r.position.x - 0.1, 0), Vector2(r.end.x + 0.1, 0), WOOD, 0.14)
			draw_line(Vector2(0, 0), Vector2(0, 0.4), Color(0.7, 0.62, 0.45), 0.03)
		"cart":
			draw_rect(r.grow(-0.08), WOOD)
			draw_rect(Rect2(r.position - Vector2(0.06, -0.2), Vector2(0.1, 0.4)), IRON)
			draw_rect(Rect2(Vector2(r.end.x - 0.04, r.position.y + 0.2), Vector2(0.1, 0.4)), IRON)
			for g in _grid(r.grow(-0.2), 0.3):
				var p: Vector2 = g[0]
				var d: float = g[1]
				draw_circle(p, d * 0.45, Color(0.45, 0.3, 0.26))
		"trough":
			draw_rect(r, WOOD)
			draw_rect(r.grow(-0.08), Color(0.3, 0.45, 0.55))
		"racks":
			var n := maxi(2, int(s.y / 0.6))
			for k in n:
				var y: float = r.position.y + (k + 0.5) * s.y / n
				draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), DARK_WOOD, 0.06)
				var m := int(s.x / 0.3)
				for j in m:
					draw_rect(Rect2(Vector2(r.position.x + (j + 0.15) * s.x / m, y - 0.1), Vector2(s.x / m * 0.7, 0.2)), Color(0.72, 0.42, 0.3))
		"pit":
			draw_rect(r, Color(0.2, 0.15, 0.1))
			draw_rect(Rect2(Vector2(r.position.x - 0.2, -0.2), Vector2(r.size.x + 0.4, 0.4)), Color(0.66, 0.5, 0.3))
			draw_line(Vector2(0.4, r.position.y - 0.1), Vector2(0.4, r.end.y + 0.1), IRON.lightened(0.3), 0.05)  # the saw
		"sawhorse":
			draw_line(r.position, r.end, WOOD, 0.08)
			draw_line(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), WOOD, 0.08)
			draw_line(Vector2(r.position.x, 0), Vector2(r.end.x, 0), DARK_WOOD, 0.1)
		"mound":
			draw_circle(Vector2.ZERO, small / 2.0, Color(0.3, 0.26, 0.22))
			draw_circle(Vector2.ZERO, small * 0.38, Color(0.38, 0.32, 0.26))
			draw_circle(Vector2(0.2, -0.2), small * 0.1, Color(0.7, 0.68, 0.65, 0.7))  # smoke
		"altar":
			draw_rect(r, STONE.lightened(0.1))
			draw_rect(Rect2(r.position + Vector2(0.1, 0.1), Vector2(r.size.x - 0.2, r.size.y * 0.5)), Color(0.95, 0.93, 0.88))
			draw_line(Vector2(0, r.position.y + 0.1), Vector2(0, r.end.y - 0.15), Color(0.85, 0.7, 0.25), 0.07)
			draw_line(Vector2(-0.2, -0.05), Vector2(0.2, -0.05), Color(0.85, 0.7, 0.25), 0.07)
			for x in [r.position.x + 0.25, r.end.x - 0.25]:
				draw_circle(Vector2(x, 0), 0.08, Color(1.0, 0.85, 0.4))
		"lectern":
			draw_rect(r, DARK_WOOD)
			draw_rect(r.grow(-0.12), Color(0.9, 0.85, 0.7))
		"font":
			draw_circle(Vector2.ZERO, small / 2.0, STONE.lightened(0.1))
			draw_circle(Vector2.ZERO, small / 2.0 - 0.18, Color(0.4, 0.55, 0.65))
		"tomb":
			draw_rect(r, STONE.lightened(0.08))
			draw_rect(r, STONE.darkened(0.3), false, 0.05)
			draw_line(Vector2(r.position.x + 0.3, 0), Vector2(r.end.x - 0.3, 0), STONE.darkened(0.3), 0.05)
		"stall", "pen":
			draw_rect(r, STRAW.darkened(0.15) if kind == "stall" else Color(0.45, 0.36, 0.25))
			draw_rect(r, WOOD, false, 0.1)
		"hay", "straw":
			draw_rect(r, STRAW)
			for k in 5:
				var x: float = r.position.x + r.size.x * (k + 0.5) / 5.0
				draw_line(Vector2(x, r.position.y + 0.1), Vector2(x + 0.1, r.end.y - 0.1), STRAW.darkened(0.2), 0.03)
		"partition":
			draw_rect(r.grow(0.05), INK)
			draw_rect(r, Color(0.6, 0.48, 0.32))
		_:
			draw_rect(r, WOOD)


## A grid of places for round or square things about `d` metres across: [centre, size].
func _grid(r: Rect2, d: float) -> Array:
	var nx := maxi(1, int(r.size.x / d))
	var ny := maxi(1, int(r.size.y / d))
	var step := Vector2(r.size.x / nx, r.size.y / ny)
	var out := []
	for y in ny:
		for x in nx:
			out.append([r.position + step * (Vector2(x, y) + Vector2(0.5, 0.5)), minf(step.x, step.y)])
	return out
