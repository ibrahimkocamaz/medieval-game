class_name Territory
extends RefCounted
## The player's land: terrain, existing structures, the lord's plans and how far
## each one has been built. This is the single source of truth. Every view
## (3D world, planning table) only reads from it.
##
## Plans are grouped into orders ("projects"). Each stroke on the planning table
## becomes one order; the list `projects` is in priority order (first = built first).

signal plans_changed
signal projects_changed
signal land_changed(cells: Array)  # forest felled, rock quarried out, iron mined out, ground cleared

enum Ground { GRASS, FOREST, WATER, ROCK, SAND }
enum Deposit { NONE, IRON, CLAY }  # what can be dug from a square
enum Plan { NONE, WALL, ROAD, FIELD, DEMOLISH, GATE, TOWER, BUILDING, PASTURE, PALISADE, ZONE }  # DEMOLISH is only an order type, never stored in `plans`

const CELL_SIZE := 2.0  # metres per grid square (PROPOSED, see docs)
const PLAN_NAMES := {Plan.WALL: "Wall", Plan.ROAD: "Road", Plan.FIELD: "Field", Plan.DEMOLISH: "Demolition",
		Plan.GATE: "Gate", Plan.TOWER: "Tower", Plan.BUILDING: "Building", Plan.PASTURE: "Pasture",
		Plan.PALISADE: "Palisade", Plan.ZONE: "Zone"}
const BUILT_PLANS := [Plan.WALL, Plan.GATE, Plan.TOWER, Plan.BUILDING, Plan.ROAD, Plan.FIELD, Plan.PASTURE, Plan.PALISADE, Plan.ZONE]
const PIECE_PLANS := [Plan.GATE, Plan.TOWER, Plan.BUILDING, Plan.ZONE]  # placed whole, from Blueprints
const LOOK_PLANS := [Plan.BUILDING, Plan.ZONE]  # pieces whose look (Blueprints.LOOKS) the planning table colours
const BLOCKING_PLANS := [Plan.WALL, Plan.TOWER, Plan.PALISADE, Plan.BUILDING]  # nobody walks through these once built
const SAVE_VERSION := 7  # 4 = open village, 5 = walled town and castle, 6 = life-size buildings with insides,
## 7 = the new start: a camp of 10 people on empty land, the modular manor

var size := 256  # squares per side
var map_seed := 0
var water_level := 0.0
var heights := PackedFloat32Array()  # (size + 1)^2 corner heights in metres
var ground := PackedByteArray()  # size^2, one Ground value per square
var structures := PackedByteArray()  # size^2, 1 = existing building (can't plan there)
var deposits := PackedByteArray()  # size^2, one Deposit value per square
## What is left to take from each square: timber in forest, stone in rock (by ground),
## and iron in iron deposits (ore). Squares run out; the land changes when they do.
var reserves := PackedFloat32Array()
var ore := PackedFloat32Array()
var plans := PackedByteArray()  # size^2, one Plan value per square
var progress := PackedFloat32Array()  # size^2, 0 = only planned ... 1 = built
var progress_bytes := PackedByteArray()  # the same progress as 0-255, for the GPU
var project_bytes := PackedByteArray()  # 2 bytes per square: id of the order it belongs to
var demolish := PackedByteArray()  # size^2, 1 = marked to be torn down
var building_bytes := PackedByteArray()  # 2 bytes per square: which piece (gate, tower, building) it is part of
var building_type_bytes := PackedByteArray()  # size^2, building type + 1 (0 = not a building), for the GPU
var progress_dirty := false  # set when progress changed and the GPU copy needs updating
var manor_rect := Rect2i()
## Soil quality per square, 0-255 for 0.4-1.4 times the usual harvest (from the seed, not saved).
var fertility := PackedByteArray()
## Young trees a forester planted: square -> day planted. They become forest when grown.
var saplings := {}
var _piece_index := {}  # piece id -> its squares, rebuilt when plans change
var _piece_index_dirty := true


var _manor := -2  # cached manor piece id (-2 = work it out again); see manor_id
var _manor_door := Vector2i(-1, -1)


func _init() -> void:
	plans_changed.connect(_on_plans_changed)


func _on_plans_changed() -> void:
	_piece_index_dirty = true
	_manor = -2

var projects: Array[Dictionary] = []  # orders in priority order
var next_project_id := 1
var name_counters := {}  # per plan type, for names like "Wall 3"
var _removed_projects := {}  # id -> order, so undo can bring an order back
var pieces := {}  # piece id -> {"preset": Blueprints key, "type": building type, "rot": quarter turns}
var next_piece_id := 1


func init_plan_data() -> void:
	var cells := size * size
	plans.resize(cells)
	plans.fill(Plan.NONE)
	progress.resize(cells)
	progress.fill(0.0)
	progress_bytes.resize(cells)
	progress_bytes.fill(0)
	project_bytes.resize(cells * 2)
	project_bytes.fill(0)
	demolish.resize(cells)
	demolish.fill(0)
	building_bytes.resize(cells * 2)
	building_bytes.fill(0)
	building_type_bytes.resize(cells)
	building_type_bytes.fill(0)


# --- Geometry ----------------------------------------------------------------------

func cell_index(c: Vector2i) -> int:
	return c.y * size + c.x


func cell_of(i: int) -> Vector2i:
	return Vector2i(i % size, i / size)


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < size and c.y < size


func world_size() -> float:
	return size * CELL_SIZE


func corner_height(x: int, y: int) -> float:
	return heights[y * (size + 1) + x]


## Smooth ground height at any world position.
func height_at(x: float, z: float) -> float:
	var gx := clampf(x / CELL_SIZE, 0.0, size - 0.001)
	var gz := clampf(z / CELL_SIZE, 0.0, size - 0.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var top := lerpf(corner_height(ix, iz), corner_height(ix + 1, iz), fx)
	var bottom := lerpf(corner_height(ix, iz + 1), corner_height(ix + 1, iz + 1), fx)
	return lerpf(top, bottom, fz)


func lowest_corner(c: Vector2i) -> float:
	return minf(minf(corner_height(c.x, c.y), corner_height(c.x + 1, c.y)),
			minf(corner_height(c.x, c.y + 1), corner_height(c.x + 1, c.y + 1)))


func cell_at(world: Vector3) -> Vector2i:
	return Vector2i(floori(world.x / CELL_SIZE), floori(world.z / CELL_SIZE))


func cell_center(c: Vector2i) -> Vector3:
	var x := (c.x + 0.5) * CELL_SIZE
	var z := (c.y + 0.5) * CELL_SIZE
	return Vector3(x, height_at(x, z), z)


# --- Plans -------------------------------------------------------------------------

func project_of(i: int) -> int:
	return project_bytes[i * 2] | (project_bytes[i * 2 + 1] << 8)


func _set_project_of(i: int, id: int) -> void:
	project_bytes[i * 2] = id & 0xFF
	project_bytes[i * 2 + 1] = (id >> 8) & 0xFF


func set_progress(i: int, value: float) -> void:
	progress[i] = clampf(value, 0.0, 1.0)
	progress_bytes[i] = int(progress[i] * 255.0)
	progress_dirty = true
	if progress[i] >= 1.0 and ground[i] == Ground.FOREST and plans[i] != Plan.NONE:
		ground[i] = Ground.GRASS  # building here cleared the trees
		reserves[i] = 0.0
		land_changed.emit([i])


## Takes up to `amount` of a square's timber or stone ("forest" / "rock") or iron ("iron").
## When a square runs out, the land changes: forest becomes grass, rock a bare quarry
## floor, an iron deposit disappears. Returns how much was taken.
func take_resource(i: int, kind: String, amount: float) -> float:
	if kind == "clay":
		return amount if has_resource(i, kind) else 0.0  # river clay doesn't run out
	var store := ore if kind == "iron" else reserves
	var taken := minf(store[i], amount)
	store[i] -= taken
	if store[i] <= 0.0001 and taken > 0.0:
		store[i] = 0.0
		if kind == "iron":
			deposits[i] = Deposit.NONE
		elif kind == "forest":
			ground[i] = Ground.GRASS
		else:
			ground[i] = Ground.SAND  # quarried out
		land_changed.emit([i])
	return taken


func has_resource(i: int, kind: String) -> bool:
	if kind == "iron":
		return deposits[i] == Deposit.IRON and ore[i] > 0.0
	if kind == "clay":
		return deposits[i] == Deposit.CLAY and plans[i] == Plan.NONE
	if kind == "water":
		return ground[i] == Ground.WATER
	var want := Ground.FOREST if kind == "forest" else Ground.ROCK
	return ground[i] == want and reserves[i] > 0.0


func is_built(i: int) -> bool:
	return progress[i] >= 1.0


func can_plan(c: Vector2i, plan: int) -> bool:
	return why_not(c, plan) == ""


## Why `plan` can't go on square c, or "" if it can. Things never overlap (Ibrahim:
## collision): "same" (already that plan, nothing to do), "outside", "village", "built",
## "occupied" (another plan), "water", "rock", "forest".
func why_not(c: Vector2i, plan: int) -> String:
	if not in_bounds(c):
		return "outside"
	var i := cell_index(c)
	if structures[i] != 0:
		return "village"
	var current := plans[i]
	# Gates and towers can be set straight into a wall, built or planned (gates into a palisade,
	# and onto a road where a wall is drawn across it, too).
	var into_wall := (current == Plan.WALL and (plan == Plan.GATE or plan == Plan.TOWER)) \
			or ((current == Plan.PALISADE or current == Plan.ROAD) and plan == Plan.GATE)
	if is_built(i):
		if current == plan:
			return "same"
		if not into_wall:
			return "built"  # demolish it first
	if plan == Plan.NONE:
		return ""
	if current != Plan.NONE and current != plan and not into_wall:
		return "occupied"  # erase the other plan first
	if ground[i] == Ground.WATER and plan != Plan.ROAD:
		return "water"  # a road across water becomes a bridge
	if plan in [Plan.FIELD, Plan.PASTURE, Plan.ZONE] and ground[i] == Ground.ROCK:
		return "rock"
	# Fields, pastures, zones, buildings and towers need open land: woodcutters clear forest first
	# (Ibrahim, towers: "I can build towers where forests are, which I don't think I should").
	# Walls, palisades, gates and roads may be cut through it (cleared when built).
	if plan in [Plan.FIELD, Plan.PASTURE, Plan.BUILDING, Plan.ZONE, Plan.TOWER] and ground[i] == Ground.FOREST:
		return "forest"
	return ""


## What to tell the lord when `plan` is blocked for this reason ("" = say nothing).
static func blocked_text(reason: String, plan: int) -> String:
	var what: String = (PLAN_NAMES.get(plan, "That") + "s") if plan != Plan.NONE else "That"
	match reason:
		"forest": return "%s can't go in the forest: woodcutters must clear it first" % what
		"water": return "Can't build on water"
		"rock": return "%s can't go on bare rock" % what
		"built": return "Something is already built there: demolish it first"
		"occupied": return "Something else is planned there: erase it first"
		"village": return "The manor is in the way"
		"manor_twice": return "You already have a manor hall: add rooms to it"
		"camp_twice": return "Your people have already made camp"
		"camp_first": return "First choose where to make camp (Camp, in the Manor group)"
		"manor_first": return "Place the manor hall first (Manor group)"
		"manor_touch": return "Rooms must be built onto the manor (sharing a side with the hall or another room)"
		"road": return "Buildings must touch a road: draw a road to it first"
	return ""


## Starts a new order; plans painted with its id join it. New orders go last.
func create_project(plan: int) -> int:
	var id := next_project_id
	next_project_id += 1
	name_counters[plan] = name_counters.get(plan, 0) + 1
	projects.append({"id": id, "type": plan, "name": "%s %d" % [PLAN_NAMES[plan], name_counters[plan]],
			"cells": [], "cursor": 0, "status": "", "workers": 0})
	projects_changed.emit()
	return id


func get_project(id: int) -> Dictionary:
	for p in projects:
		if p.id == id:
			return p
	return {}


## Undo records are {square: [plan, order, progress before, progress after, demolish mark before, building]}.

## The order a stroke paints into. If it already finished while the mouse was still
## dragging (e.g. when building instantly), it is brought back so the stroke can continue.
func _live_project(id: int) -> Dictionary:
	var project := get_project(id)
	if project.is_empty() and _removed_projects.has(id):
		project = _removed_projects[id]
		_removed_projects.erase(id)
		projects.append(project)
		projects_changed.emit()
	return project


## Sets the plan on many squares at once. Returns an undo record.
## building_id: for Plan.BUILDING, the building these squares become part of.
func paint(cells: Array[Vector2i], plan: int, project_id: int = 0, building_id: int = 0) -> Dictionary:
	var changed := {}
	var project := _live_project(project_id)
	for c in cells:
		if not can_plan(c, plan):
			continue
		var i := cell_index(c)
		var new_id := project_id if plan != Plan.NONE else 0
		var new_building := building_id if plan in PIECE_PLANS or plan == Plan.PASTURE else 0  # pasture: its barn
		if plans[i] == plan and project_of(i) == new_id and building_of(i) == new_building:
			continue
		changed[i] = [plans[i], project_of(i), progress[i], 0.0, demolish[i], building_of(i)]
		plans[i] = plan
		_set_project_of(i, new_id)
		_set_building_of(i, new_building)
		set_progress(i, 0.0)
		demolish[i] = 0
		if not project.is_empty():
			project.cells.append(i)
	if not changed.is_empty():
		plans_changed.emit()
	return changed


func can_demolish(c: Vector2i) -> bool:
	if not in_bounds(c):
		return false
	var i := cell_index(c)
	return plans[i] != Plan.NONE and progress[i] > 0.0 and demolish[i] == 0


## Marks built (or half-built) squares to be torn down by the workers of a demolition order.
func mark_demolish(cells: Array[Vector2i], project_id: int) -> Dictionary:
	var changed := {}
	var project := _live_project(project_id)
	if project.is_empty():
		return changed
	for c in cells:
		if not can_demolish(c):
			continue
		var i := cell_index(c)
		changed[i] = [plans[i], project_of(i), progress[i], progress[i], 0, building_of(i)]
		_set_project_of(i, project_id)
		demolish[i] = 1
		project.cells.append(i)
	if not changed.is_empty():
		plans_changed.emit()
	return changed


## A demolished square becomes empty land again.
func finish_demolition(i: int, notify := true) -> void:
	plans[i] = Plan.NONE
	demolish[i] = 0
	_set_building_of(i, 0)
	set_progress(i, 0.0)
	if notify:
		plans_changed.emit()


## force: undo even squares the workers changed since (used when building instantly).
func restore(changes: Dictionary, force := false) -> void:
	for i in changes:
		if i < 0:
			if pieces.has(-i):
				pieces[-i].rot = changes[i]  # a rotated piece turns back
			continue
		var old: Array = changes[i]
		if progress[i] != old[3] and not force:
			continue  # workers already changed it since; leave it
		plans[i] = old[0]
		_set_project_of(i, old[1])
		set_progress(i, old[2])
		demolish[i] = old[4]
		_set_building_of(i, old[5])
		if old[1] != 0:
			var p := get_project(old[1])
			if p.is_empty() and _removed_projects.has(old[1]):
				p = _removed_projects[old[1]]
				_removed_projects.erase(old[1])
				projects.append(p)
			if not p.is_empty():
				if not p.cells.has(i):
					p.cells.append(i)
				p.cursor = 0
	if not changes.is_empty():
		prune_projects()
		plans_changed.emit()
		projects_changed.emit()


## Whether a square of this order is finished (built, or torn down for demolition).
func square_done(p: Dictionary, i: int) -> bool:
	if p.type == Plan.DEMOLISH:
		return plans[i] == Plan.NONE
	return is_built(i)


## Number of squares still belonging to an order, and how many of them are done.
func project_stats(p: Dictionary) -> Vector2i:
	var total := 0
	var done := 0
	for i in p.cells:
		if project_of(i) == p.id:
			total += 1
			if square_done(p, i):
				done += 1
	return Vector2i(total, done)


func project_progress(p: Dictionary) -> float:
	var total := 0
	var sum := 0.0
	for i in p.cells:
		if project_of(i) == p.id:
			total += 1
			sum += (1.0 - progress[i]) if p.type == Plan.DEMOLISH else progress[i]
	return sum / total if total > 0 else 0.0


## Removes orders that no longer have any unfinished squares.
func prune_projects() -> void:
	var kept: Array[Dictionary] = []
	for p in projects:
		var s := project_stats(p)
		if p.cells.is_empty() or s.x > s.y:  # empty = just created, still being drawn
			kept.append(p)
		else:
			_removed_projects[p.id] = p
	if kept.size() != projects.size():
		projects = kept
		projects_changed.emit()


## Called when a stroke ends: drop its order if nothing was actually painted.
func discard_if_empty(id: int) -> void:
	var p := get_project(id)
	if not p.is_empty() and p.cells.is_empty():
		projects.erase(p)
		projects_changed.emit()


func move_project(id: int, delta: int) -> void:
	for k in projects.size():
		if projects[k].id == id:
			var to := clampi(k + delta, 0, projects.size() - 1)
			var p := projects[k]
			projects.remove_at(k)
			projects.insert(to, p)
			projects_changed.emit()
			return


## Cancels an order: its unbuilt squares go back to being empty land.
## Cancelling a demolition keeps what still stands; half-torn-down squares get a repair order.
func cancel_project(id: int) -> void:
	var p := get_project(id)
	if p.is_empty():
		return
	if p.type == Plan.DEMOLISH:
		_cancel_demolition(p)
		return
	var cells: Array[Vector2i] = []
	for i in p.cells:
		if project_of(i) == id and not is_built(i):
			cells.append(cell_of(i))
	paint(cells, Plan.NONE)
	prune_projects()


func _cancel_demolition(p: Dictionary) -> void:
	var repairs := {}  # plan type -> repair order
	for i in p.cells:
		if project_of(i) != p.id or plans[i] == Plan.NONE:
			continue
		demolish[i] = 0
		if is_built(i):
			_set_project_of(i, 0)
			continue
		var type: int = plans[i]
		if not repairs.has(type):
			repairs[type] = get_project(create_project(type))
			repairs[type].name += " (repair)"
		_set_project_of(i, repairs[type].id)
		repairs[type].cells.append(i)
	_drop_project(p)
	prune_projects()
	plans_changed.emit()
	projects_changed.emit()


func _drop_project(p: Dictionary) -> void:
	projects.erase(p)
	_removed_projects[p.id] = p


## {plan type: Vector2i(planned but unbuilt, built)}
func count_plans() -> Dictionary:
	var counts := {}
	for plan in BUILT_PLANS:
		counts[plan] = Vector2i.ZERO
	for i in plans.size():
		var p := plans[i]
		if p != Plan.NONE:
			counts[p] += Vector2i(0, 1) if progress[i] >= 1.0 else Vector2i(1, 0)
	return counts


# --- Placed pieces -------------------------------------------------------------------
# Gates, towers and buildings are ready-made pieces (see Blueprints). All squares of one
# piece share a piece id; the piece record says which blueprint it is and how it is turned.

func building_of(i: int) -> int:
	return building_bytes[i * 2] | (building_bytes[i * 2 + 1] << 8)


func _set_building_of(i: int, id: int) -> void:
	building_bytes[i * 2] = id & 0xFF
	building_bytes[i * 2 + 1] = (id >> 8) & 0xFF
	var is_building := id != 0 and plans[i] in LOOK_PLANS and pieces.has(id)
	building_type_bytes[i] = int(pieces[id].type) + 1 if is_building else 0


func building_at(c: Vector2i) -> int:
	return building_of(cell_index(c)) if in_bounds(c) and plans[cell_index(c)] in PIECE_PLANS else 0


func create_piece(preset: String, rot: int) -> int:
	var id := next_piece_id
	next_piece_id += 1
	pieces[id] = {"preset": preset, "type": int(Blueprints.CATALOG[preset].get("type", 0)), "rot": rot}
	return id


func piece_name(id: int) -> String:
	if not pieces.has(id):
		return "Building"
	var preset: String = pieces[id].preset
	return Blueprints.CATALOG[preset].name if Blueprints.CATALOG.has(preset) else Blueprints.look(pieces[id].type).name


## The squares of every placed piece (rebuilt after plans change).
func piece_cells(id: int) -> Array:
	if _piece_index_dirty:
		_piece_index.clear()
		for i in plans.size():
			if plans[i] in PIECE_PLANS:
				var b := building_of(i)
				if b != 0:
					if not _piece_index.has(b):
						_piece_index[b] = []
					_piece_index[b].append(cell_of(i))
		_piece_index_dirty = false
	return _piece_index.get(id, [])


## Every placed piece id that has squares on the map.
func piece_ids() -> Array:
	piece_cells(0)
	return _piece_index.keys()


func is_piece_built(id: int) -> bool:
	var cells := piece_cells(id)
	if cells.is_empty():
		return false
	for c in cells:
		if not is_built(cell_index(c)):
			return false
	return true


func preset_of(id: int) -> String:
	return pieces[id].preset if pieces.has(id) else ""


## Can people walk onto square c (ignoring the piece `own`)? Built walls, towers,
## palisades and buildings are in the way; gates and bridges (roads on water) are not.
func walkable(c: Vector2i) -> bool:
	if not in_bounds(c):
		return false
	var i := cell_index(c)
	if structures[i] != 0:
		return false
	if ground[i] == Ground.WATER:
		return plans[i] == Plan.ROAD and is_built(i)
	return not (plans[i] in BLOCKING_PLANS and progress[i] > 0.0)


## A building's way in: {"door": its square with the door, "out": the free square in
## front of it, "side"}. The door is on the blueprint's door side if that is free, else on
## the nearest free side. {} if every side is blocked (the building is cut off).
func entrance_of(id: int) -> Dictionary:
	var cells := piece_cells(id)
	if cells.is_empty() or not pieces.has(id):
		return {}
	if plans[cell_index(cells[0])] == Plan.ZONE:
		var mid := _middle(cells)
		return {"door": mid, "out": mid, "side": Vector2i.ZERO}
	return door_for(cells, pieces[id].preset, int(pieces[id].rot))


## Where the door of a building would be on these squares (also for one not placed yet).
func door_for(cells: Array, preset: String, rot: int) -> Dictionary:
	if cells.is_empty():
		return {}
	var own := {}
	for c in cells:
		own[c] = true
	var mid := Vector2(_middle(cells))
	var first := Blueprints.door_side(preset, rot)
	var fixed = Blueprints.CATALOG.get(preset, {}).get("door_cell")
	if fixed == null and Interiors.LAYOUTS.has(preset) and Blueprints.CATALOG[preset].get("door", "S") == "S":
		# The door square the furnished layout keeps clear: bottom row, nearest the middle (rotation 0).
		var s0 := Blueprints.size(preset, 0)
		fixed = Vector2i((s0.x - 1) / 2, s0.y - 1)
	if fixed is Vector2i:
		var lo: Vector2i = cells[0]
		for c in cells:
			lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		var dc: Vector2i = lo + Blueprints.turn_cell(preset, rot, fixed)
		var out: Vector2i = dc + first
		if own.has(dc) and not own.has(out) and walkable(out) and (building_at(out) == 0 \
				or plans[cell_index(out)] in [Plan.GATE, Plan.ZONE]):
			return {"door": dc, "out": out, "side": first}
	var sides: Array[Vector2i] = [first, Vector2i(-first.y, first.x), Vector2i(first.y, -first.x), -first]
	for side in sides:
		var best := {}
		var best_d := INF
		for c in cells:
			var out: Vector2i = c + side
			if own.has(out) or not walkable(out):
				continue
			var other := building_at(out)
			if other != 0 and plans[cell_index(out)] != Plan.GATE and plans[cell_index(out)] != Plan.ZONE:
				continue
			var d := Vector2(c).distance_to(mid)
			if d < best_d:
				best_d = d
				best = {"door": c, "out": out, "side": side}
		if not best.is_empty():
			return best
	return {}


func _middle(cells: Array) -> Vector2i:
	var lo: Vector2i = cells[0]
	var hi: Vector2i = cells[0]
	for c in cells:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	return (lo + hi) / 2


## The side bits the planning table uses to leave a doorway open (1 N, 2 E, 4 S, 8 W).
static func door_bits(side: Vector2i) -> int:
	return {Vector2i.UP: 1, Vector2i.RIGHT: 2, Vector2i.DOWN: 4, Vector2i.LEFT: 8}.get(side, 0)


## The lord's seat: the manor hall once placed, before that the camp the lord arrived with
## (Ibrahim 25 Dec: modular manor, new start). 0 if neither is on the map.
func manor_id() -> int:
	if _manor == -2:
		_manor = 0
		var camp := 0
		for id in piece_ids():
			var key := preset_of(id)
			if key == "manor_hall":
				_manor = id
				break
			if key == "camp" and camp == 0:
				camp = id
		if _manor == 0:
			_manor = camp
		_manor_door = Vector2i(manor_rect.get_center().x, manor_rect.end.y)
		if _manor != 0:
			var e := entrance_of(_manor)
			if not e.is_empty():
				_manor_door = e.out
	return _manor


## The square in front of the manor's door (the hall's, or the camp's).
func manor_door() -> Vector2i:
	manor_id()
	return _manor_door


## The middle of the manor (or of the camp, or where the lord arrived).
func manor_centre() -> Vector2i:
	var id := manor_id()
	if id == 0 or piece_cells(id).is_empty():
		return manor_rect.get_center()
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-1, -1)
	for c in piece_cells(id):
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	return (lo + hi) / 2


## Whether a piece of this blueprint is on the map (planned or built).
func has_preset(key: String) -> bool:
	for id in piece_ids():
		if preset_of(id) == key:
			return true
	return false


func fertility_at(i: int) -> float:
	return 0.4 + fertility[i] / 255.0 if i < fertility.size() else 1.0


## True if every square of a piece can be planned there and no other piece is in the way.
## needs_road = false for a pasture's barn (it stands in its pasture, not on a street).
func can_place(cells: Array[Vector2i], plan: int, needs_road := true) -> bool:
	return place_problem(cells, plan, needs_road) == ""


## Why a piece can't go on these squares (see why_not; "occupied" for another piece), or "".
func place_problem(cells: Array[Vector2i], plan: int, needs_road := true, key := "") -> String:
	# The modular manor: one hall, placed first; rooms built onto it.
	var manor: String = Blueprints.CATALOG.get(key, {}).get("manor", "")
	if manor == "camp" and (has_preset("camp") or has_preset("manor_hall")):
		return "camp_twice"
	if manor in ["hall", "room"] and manor_id() == 0:
		return "camp_first"
	if manor == "hall" and has_preset("manor_hall"):
		return "manor_twice"
	if manor == "room":
		if not has_preset("manor_hall"):
			return "manor_first"
		var touching := false
		for c in cells:
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var other := building_at(c + d)
				if other != 0 and not cells.has(c + d) and Blueprints.CATALOG.get(preset_of(other), {}).get("manor", "") in ["hall", "room"]:
					touching = true
		if not touching:
			return "manor_touch"
	for c in cells:
		var reason := why_not(c, plan)
		if reason == "same":
			reason = "built"
		if reason == "" and building_at(c) != 0:
			reason = "occupied"
		if reason != "":
			return reason
	# Buildings may stand away from roads (Ibrahim 25 Dec): carrying is slower there, carts can't
	# reach them, and homes without a road make their people unhappy (Economy).
	return ""


## Whether a footprint has a road (planned or built, or a gate in it) on one of its sides;
## built_only: only a finished road counts (for road access: carts, homes).
func touches_road(cells: Array, built_only := false) -> bool:
	var own := {}
	for c in cells:
		own[c] = true
	for c in cells:
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if not own.has(n) and in_bounds(n) and plans[cell_index(n)] in [Plan.ROAD, Plan.GATE] \
					and (not built_only or is_built(cell_index(n))):
				return true
	return false


## Turns a placed piece a quarter turn clockwise around its centre, if the new
## footprint fits. Returns an undo record ({} if it doesn't fit). The turned piece is
## planned again (rebuilt by the workers, or at once when building instantly).
func rotate_piece(id: int) -> Dictionary:
	if not pieces.has(id) or not Blueprints.CATALOG.has(pieces[id].preset):
		return {}
	var record: Dictionary = pieces[id]
	var plan: int = Blueprints.CATALOG[record.preset].kind
	var old := {}
	for i in plans.size():
		if plans[i] in PIECE_PLANS and building_of(i) == id:
			old[i] = true
	if old.is_empty():
		return {}
	var r := Rect2i(cell_of(old.keys()[0]), Vector2i.ONE)
	for i in old:
		r = r.expand(cell_of(i)).expand(cell_of(i) + Vector2i.ONE)
	var new_rot := (int(record.rot) + 1) % 4
	var origin := r.get_center() - Blueprints.size(record.preset, new_rot) / 2
	var new_cells: Array[Vector2i] = []
	for c in Blueprints.cells(record.preset, new_rot):
		var n := c + origin
		if not in_bounds(n):
			return {}
		if not old.has(cell_index(n)) and (not can_plan(n, plan) or building_at(n) != 0):
			return {}
		new_cells.append(n)
	var changes := {-id: record.rot}  # negative key: the piece's rotation before
	for i in old:
		changes[i] = [plans[i], project_of(i), progress[i], 0.0, demolish[i], building_of(i)]
		plans[i] = Plan.NONE
		_set_project_of(i, 0)
		_set_building_of(i, 0)
		set_progress(i, 0.0)
		demolish[i] = 0
	record.rot = new_rot
	var project := get_project(create_project(plan))
	for c in new_cells:
		var i := cell_index(c)
		if not changes.has(i):
			changes[i] = [plans[i], project_of(i), progress[i], 0.0, demolish[i], building_of(i)]
		plans[i] = plan
		_set_project_of(i, project.id)
		_set_building_of(i, id)
		set_progress(i, 0.0)
		demolish[i] = 0
		project.cells.append(i)
	prune_projects()
	plans_changed.emit()
	return changes


## Adds the remaining squares of any piece the given squares touch, so pieces are
## always erased or demolished whole.
func expand_pieces(cells: Array[Vector2i]) -> Array[Vector2i]:
	var ids := {}
	for c in cells:
		var id := building_at(c)
		if id != 0:
			ids[id] = true
	if ids.is_empty():
		return cells
	var out := cells.duplicate()
	for i in plans.size():
		if plans[i] in PIECE_PLANS and ids.has(building_of(i)):
			out.append(cell_of(i))
	return out


# --- Pastures ------------------------------------------------------------------------
# A pasture is a group of touching pasture squares (rectangles the lord drew merge when
# they touch), fenced all round. Each rectangle came with a barn (a ready-made piece
# with an "animal" in Blueprints) standing on its edge; the barns along a group share it.

func is_barn(id: int) -> bool:
	return pieces.has(id) and Blueprints.CATALOG.get(pieces[id].preset, {}).has("animal")


## The animals a barn keeps ("" if it isn't a barn).
func animal_of(id: int) -> String:
	return str(Blueprints.CATALOG.get(pieces[id].preset, {}).get("animal", "")) if pieces.has(id) else ""


func is_pasture(c: Vector2i, built_only := false) -> bool:
	if not in_bounds(c):
		return false
	var i := cell_index(c)
	return plans[i] == Plan.PASTURE and (not built_only or is_built(i))


## The barn a pasture square belongs to (0 = none). Touching pastures of different barns stay apart.
func pasture_owner(c: Vector2i) -> int:
	return building_of(cell_index(c)) if is_pasture(c) else 0


## The pasture that square c belongs to: {"cells": [squares], "barns": [piece ids]}, or {} if c is not pasture.
## Only touching squares of the same barn count, so a cow pasture beside a sheep pasture is its own pasture.
func pasture_at(c: Vector2i, built_only := false) -> Dictionary:
	if not is_pasture(c, built_only):
		return {}
	var owner := pasture_owner(c)
	var animal := animal_of(owner)
	var cells: Array[Vector2i] = []
	var barns := {}
	var seen := {c: true}
	var stack: Array[Vector2i] = [c]
	while not stack.is_empty():
		var at: Vector2i = stack.pop_back()
		cells.append(at)
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = at + d
			if seen.has(n):
				continue
			seen[n] = true
			if is_pasture(n, built_only):
				if pasture_owner(n) == owner:
					stack.append(n)
			elif is_barn(building_at(n)) and (owner == 0 or animal_of(building_at(n)) == animal):
				barns[building_at(n)] = true
	return {"cells": cells, "barns": barns.keys()}


## Pastures from before squares knew their barn: each touching group takes its first barn.
func _tag_old_pastures() -> void:
	for i in plans.size():
		if plans[i] != Plan.PASTURE or building_of(i) != 0:
			continue
		var p := pasture_at(cell_of(i))
		if p.barns.is_empty():
			continue
		for c in p.cells:
			_set_building_of(cell_index(c), p.barns[0])


## Every pasture on the land (see pasture_at).
func pastures(built_only := false) -> Array:
	var out := []
	var seen := {}
	for i in plans.size():
		if plans[i] != Plan.PASTURE or seen.has(i) or (built_only and not is_built(i)):
			continue
		var p := pasture_at(cell_of(i), built_only)
		for c in p.cells:
			seen[cell_index(c)] = true
		out.append(p)
	return out


# --- Saving --------------------------------------------------------------------------

func save_data() -> Dictionary:
	var orders := []
	for p in projects:
		var live := []
		for i in p.cells:
			if project_of(i) == p.id:
				live.append(i)
		orders.append({"id": p.id, "type": p.type, "name": p.name, "cells": live})
	return {
		"version": SAVE_VERSION, "seed": map_seed, "size": size, "saplings": saplings,
		"plans": Marshalls.raw_to_base64(plans),
		"progress": Marshalls.raw_to_base64(progress.to_byte_array()),
		"project_map": Marshalls.raw_to_base64(project_bytes),
		"demolish": Marshalls.raw_to_base64(demolish),
		"building_map": Marshalls.raw_to_base64(building_bytes),
		"pieces": pieces, "next_piece_id": next_piece_id,
		# The land itself changes (felled forest, quarries, mined iron), so it is saved too.
		"ground": Marshalls.raw_to_base64(ground),
		"deposits": Marshalls.raw_to_base64(deposits),
		"reserves": Marshalls.raw_to_base64(reserves.to_byte_array()),
		"ore": Marshalls.raw_to_base64(ore.to_byte_array()),
		"projects": orders, "next_project_id": next_project_id, "name_counters": name_counters,
	}


func load_data(data: Dictionary) -> bool:
	_manor = -2
	if int(data.get("seed", -1)) != map_seed or int(data.get("size", -1)) != size:
		return false  # saved for a different map
	if int(data.get("version", 1)) < SAVE_VERSION:
		return false  # from before the current starting settlement: the game starts fresh (main keeps a copy)
	var raw := Marshalls.base64_to_raw(str(data.get("plans", "")))
	if raw.size() != size * size:
		return false
	plans = raw
	progress = Marshalls.base64_to_raw(str(data.progress)).to_float32_array()
	for i in progress.size():
		progress_bytes[i] = int(progress[i] * 255.0)
	project_bytes = Marshalls.base64_to_raw(str(data.project_map))
	if data.has("demolish"):
		demolish = Marshalls.base64_to_raw(str(data.demolish))
	if data.has("reserves"):
		ground = Marshalls.base64_to_raw(str(data.ground))
		deposits = Marshalls.base64_to_raw(str(data.deposits))
		reserves = Marshalls.base64_to_raw(str(data.reserves)).to_float32_array()
		ore = Marshalls.base64_to_raw(str(data.ore)).to_float32_array()
	if data.has("building_map"):
		building_bytes = Marshalls.base64_to_raw(str(data.building_map))
		next_piece_id = int(data.get("next_piece_id", data.get("next_building_id", 1)))
		var saved: Dictionary = data.get("pieces", data.get("buildings", {}))
		for key in saved:
			var r: Dictionary = saved[key]
			pieces[int(key)] = {"preset": str(r.get("preset", "")), "type": int(r.get("type", 0)), "rot": int(r.get("rot", 0))}
			if r.has("animals"):
				pieces[int(key)]["animals"] = float(r.animals)  # the herd in a barn
			if r.has("staff"):
				pieces[int(key)]["staff"] = int(r.staff)  # workers the lord set on its panel
			if r.get("paused", false):
				pieces[int(key)]["paused"] = true  # paused on its panel: nobody works there
		for i in plans.size():
			_set_building_of(i, building_of(i))
		_tag_old_pastures()
	next_project_id = int(data.next_project_id)
	for key in data.name_counters:
		name_counters[int(key)] = int(data.name_counters[key])
	projects.clear()
	for o in data.projects:
		projects.append({"id": int(o.id), "type": int(o.type), "name": str(o.name),
				"cells": o.cells.map(func(v): return int(v)), "cursor": 0, "status": "", "workers": 0})
	saplings.clear()
	var saved_saplings: Dictionary = data.get("saplings", {})
	for key in saved_saplings:
		saplings[int(key)] = float(saved_saplings[key])
	plans_changed.emit()
	return true
