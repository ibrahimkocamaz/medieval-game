class_name Construction
extends RefCounted
## Turns plans into real things. Every tick, workers go to the orders in priority
## order: crews of CREW workers take the next unfinished squares of the top order,
## and only spare crews move on to the next order.

signal wall_sites_changed  # a wall square started or finished (3D walls need rebuilding)
signal project_finished(order_name: String)

const CREW := 4
const COST := {  # per square: worker-days of labour and materials (PROPOSED)
	Territory.Plan.WALL: {"days": 6.0, "stone": 12.0, "timber": 1.0},
	Territory.Plan.ROAD: {"days": 0.6},
	Territory.Plan.FIELD: {"days": 0.25},
	Territory.Plan.GATE: {"days": 8.0, "stone": 10.0, "timber": 4.0},
	Territory.Plan.TOWER: {"days": 9.0, "stone": 18.0, "timber": 1.0},
	Territory.Plan.BUILDING: {"days": 3.0, "stone": 2.0, "timber": 4.0},
	Territory.Plan.PASTURE: {"days": 0.3, "timber": 0.5},  # fencing
	Territory.Plan.PALISADE: {"days": 1.5, "timber": 3.0},
	Territory.Plan.ZONE: {"days": 0.3, "timber": 0.2},
}
const BRIDGE_COST := {"days": 4.0, "timber": 6.0, "stone": 2.0}  # a road square over water
## Pieces drawn in 3D by WallView; it rebuilds when one of these starts or finishes.
const STRUCTURE_PLANS := [Territory.Plan.WALL, Territory.Plan.GATE, Territory.Plan.TOWER, Territory.Plan.BUILDING, Territory.Plan.PALISADE]
const MATERIALS := ["stone", "timber", "planks", "bricks"]
const DEMOLISH_DAYS := {  # worker-days to tear one square down (PROPOSED)
	Territory.Plan.WALL: 2.0,
	Territory.Plan.ROAD: 0.3,
	Territory.Plan.FIELD: 0.1,
	Territory.Plan.GATE: 2.5,
	Territory.Plan.TOWER: 3.0,
	Territory.Plan.BUILDING: 1.0,
	Territory.Plan.PASTURE: 0.1,
	Territory.Plan.PALISADE: 0.6,
	Territory.Plan.ZONE: 0.1,
}
const SALVAGE := 0.5  # share of the materials that comes back when demolishing

var territory: Territory
var estate: Estate
var economy: Economy  # decides how many people work as builders
var active_sites: Array[int] = []  # squares being worked on right now
var active_crews: Array[int] = []  # workers at each of those squares
## Testing setting (Ibrahim, for now): finish every order at once, free of cost.
var instant := true
var spare_builders := 0  # builders with nothing to build this moment (they do other work)


func _init(t: Territory, e: Estate) -> void:
	territory = t
	estate = e


## What one square of this plan costs: a piece may have its own cost (Blueprints "cost"),
## and a road over water is a bridge.
func cost_of(plan: int, i: int) -> Dictionary:
	var t := territory
	if plan == Territory.Plan.ROAD and t.ground[i] == Territory.Ground.WATER:
		return BRIDGE_COST
	if plan in Territory.PIECE_PLANS:
		var piece: Dictionary = Blueprints.CATALOG.get(t.preset_of(t.building_of(i)), {})
		if piece.has("cost"):
			return piece.cost
	return COST[plan]


func _closed(p: Dictionary, i: int) -> bool:
	return territory.project_of(i) != p.id or territory.square_done(p, i)


## Instant mode: build (or tear down) everything that is ordered, right now.
func complete_all() -> void:
	var t := territory
	if t.projects.is_empty():
		return
	var touched := false
	for p in t.projects:
		for i in p.cells:
			if _closed(p, i):
				continue
			if p.type == Territory.Plan.DEMOLISH:
				t.finish_demolition(i, false)
			else:
				t.set_progress(i, 1.0)
			touched = true
	t.prune_projects()
	if touched:
		t.plans_changed.emit()
		wall_sites_changed.emit()


## How many builders the open orders could use right now (crews of CREW per square).
func builder_demand() -> int:
	if instant:
		return 0
	var open := 0
	for p in territory.projects:
		for i in p.cells:
			if not _closed(p, i):
				open += 1
				if open >= 50:
					return open * CREW
	return open * CREW


func tick(dt_days: float) -> void:
	var t := territory
	var free: int = economy.workers["builder"] * Families.PEOPLE_PER_FAMILY if economy else 0  # builder families
	active_sites.clear()
	active_crews.clear()
	var finished: Array[Dictionary] = []

	for p in t.projects:
		p.workers = 0
		var cells: Array = p.cells
		# Skip squares at the front that are already done or were removed.
		while p.cursor < cells.size() and _closed(p, cells[p.cursor]):
			p.cursor += 1
		if p.cursor >= cells.size():
			if not cells.is_empty():
				finished.append(p)
			continue
		if p.type == Territory.Plan.DEMOLISH:
			free = _demolish(p, dt_days, free)
			p.status = "Tearing down" if p.workers > 0 else "Waiting for workers"
			continue
		var short := ""
		var k: int = p.cursor
		while k < cells.size() and free > 0:
			var i: int = cells[k]
			k += 1
			if _closed(p, i):
				continue
			var cost := cost_of(p.type, i)
			var crew := mini(CREW, free)
			var dp := minf(crew * dt_days / cost.days, 1.0 - t.progress[i])
			for m in MATERIALS:
				var per_square: float = cost.get(m, 0.0)
				if per_square > 0.0 and estate.stock[m] < per_square * dp:
					dp = estate.stock[m] / per_square
					short = m
			if dp <= 0.0:
				break  # out of materials: these workers try the next order
			for m in MATERIALS:
				estate.stock[m] -= cost.get(m, 0.0) * dp
			var before: float = t.progress[i]
			t.set_progress(i, before + dp)
			if p.type in STRUCTURE_PLANS and (before == 0.0 or t.is_built(i)):
				wall_sites_changed.emit()
			free -= crew
			p.workers += crew
			active_sites.append(i)
			active_crews.append(crew)
		if p.workers > 0:
			p.status = "Building"
		elif short != "":
			p.status = "Needs " + short
		else:
			p.status = "Waiting for workers"

	spare_builders = free
	if not finished.is_empty():
		for p in finished:
			if t.project_stats(p).y > 0:
				project_finished.emit(p.name)
		t.prune_projects()


## Tears squares down; returns the workers still free afterwards.
func _demolish(p: Dictionary, dt_days: float, free: int) -> int:
	var t := territory
	var cells: Array = p.cells
	var k: int = p.cursor
	while k < cells.size() and free > 0:
		var i: int = cells[k]
		k += 1
		if _closed(p, i):
			continue
		var type: int = t.plans[i]
		var crew := mini(CREW, free)
		var dp := minf(crew * dt_days / DEMOLISH_DAYS[type], t.progress[i])
		for m in MATERIALS:
			estate.stock[m] += cost_of(type, i).get(m, 0.0) * dp * SALVAGE
		var before: float = t.progress[i]
		t.set_progress(i, before - dp)
		if type in STRUCTURE_PLANS and before >= 1.0:
			wall_sites_changed.emit()
		if t.progress[i] <= 0.0:
			t.finish_demolition(i)
		free -= crew
		p.workers += crew
		active_sites.append(i)
		active_crews.append(crew)
	return free
