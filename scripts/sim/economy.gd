class_name Economy
extends RefCounted
## The estate's working life (Ibrahim: one villager pool; the lord chooses how many
## people do each job):
## - built pieces (Blueprints) give homes, stores, job places and services,
## - the lord sets a number for each job; as many as there are places and adults work it,
##   in Catalog.JOB_ORDER; the rest are unassigned and carry goods for the others,
## - workers fill the best workplaces first (nearest the stores); what they make waits on the
##   workplace's pile until somebody CARRIES it to a store (Haulage): only then is it in
##   stock; a full pile stops the work there (cut off = no work),
## - jobs turn goods into goods (Catalog.JOBS); the seasons set what grows,
## - woodcutters, quarrymen and miners use up the land around their workplace,
##   foresters plant trees, and forest slowly spreads by itself,
## - herds breed up to what their pasture feeds; herders slaughter, shear and milk,
## - people eat a mix of foods, burn firewood in winter, wear out clothes, drink at
##   taverns, fetch water from wells and go to church; how well that goes, plus homes,
##   safety and tax, is their satisfaction,
## - people are born, grow up, grow old and die; families move in when the town is good
##   to live in and people leave when it isn't (there is no fixed number of people),
## - tax brings silver, the retinue costs wages, merchants come to the market square.
## All numbers are PROPOSED placeholders for experimenting.

signal news(text: String)

## A family works as its 3 people did (the per-worker rates below are per person); step 3 (food and fuel)
## brings Ibrahim's per-family numbers.
const PER_FAMILY := 3.0
const FOOD_PER_PERSON := 1.0  # eaten per person per day
const FIELD_SQUARES_PER_FARMER := 20  # (Ibrahim 25 Dec: fewer farmers per field, each feeding more people)
const MIN_PASTURE := 6  # smallest pasture rectangle, squares per side (the barn stands inside it)
const TOOL_WEAR := 0.01  # tools used up per working person per day
const NO_TOOLS_FACTOR := 0.75  # how well people work without tools
const HAUL := 225.0  # walking effort at which carrying halves the work done (WalkGrid costs)
const RESERVE_TIMBER := 4.0  # per forest square (about one tree), so felling shows
const RESERVE_STONE := 40.0  # per rock square
const RESERVE_IRON := 15.0  # per iron square
const NEARBY := 12  # squares searched around a workplace for forest, rock, iron, water or clay
const FOR_FULL := {"forest": 120, "rock": 30, "iron": 20, "water": 15, "clay": 8}
const MANOR_SOLDIERS := 0  # soldier places come from barracks only (Ibrahim 25 Dec)
const MANOR_WATER := 0  # water now comes from the camp / manor hall pieces ("serves")
const BASE_STORAGE := {"food": 0.0, "goods": 0.0, "arms": 0.0}  # all storage is in pieces now (camp, manor rooms, stores)
## People: whole families (Families); settlers come or go once a month by approval (_settlers).
## Needs: weight in satisfaction.
const NEEDS := {"food": 3.0, "homes": 2.0, "warmth": 2.0, "water": 1.5, "variety": 1.0, "clothes": 1.0,
		"faith": 1.0, "drink": 0.5, "safety": 1.0, "roads": 1.0}
const NEED_NAMES := {"food": "Food", "homes": "Homes", "warmth": "Warmth (firewood)", "water": "Water (wells)",
		"variety": "Food variety", "clothes": "Clothes", "faith": "Faith (chapel)", "drink": "Ale (tavern)", "safety": "Safety (soldiers)",
		"roads": "Roads to homes"}
const TAX_MOOD := [8.0, 0.0, -6.0, -15.0]  # satisfaction from the tax level
## Timber burned per person per day, by season (Ibrahim's doc: 1 a family a month, 2 in Dec-Feb = winter).
const FIREWOOD := [Families.FUEL_PER_FAMILY_MONTH / 30.0, Families.FUEL_PER_FAMILY_MONTH / 30.0,
		Families.FUEL_PER_FAMILY_MONTH / 30.0, Families.FUEL_WINTER / 30.0]
const CLOTHES_PER_DAY := 1.0 / 240.0  # clothes last two years
const ALE_PER_DRINKER := 0.15
const PEOPLE_PER_SOLDIER := 12  # one trained, equipped soldier keeps this many people safe
const SAPLING_DAYS := 60.0  # a planted tree becomes forest
const PLANTS_PER_FORESTER := 0.3  # trees per day
const MERCHANT_DAYS := 10  # merchants stay this long at the start of each season
const SELL_SHARE := 0.7  # merchants pay this share of the price

var territory: Territory
var estate: Estate
var walk: WalkGrid
var military: Military
var haulage: Haulage  # piles at the workplaces and the loads being carried to the stores
var slots := {}  # job -> places available
var workers := {}  # job -> villagers actually working it
var effective := {}  # job -> workers counted by how well their workplace works (site, carrying)
var unassigned := 0  # adults without a job (they carry goods)
var soldier_slots := MANOR_SOLDIERS
var homes := 0  # people the houses hold = living spaces x 3 (kept in people so comparisons with population hold)
var spaces := 0  # living spaces = families the houses hold (Families.living_spaces)
var homeless_families := 0
var storage := {}  # "food" / "goods" / "arms" -> how much of each good fits
var serves := {}  # "faith" / "water" / "drink" -> people served (staffed)
var zone_squares := {}  # zone key -> squares
var has_hall := false
var room_mood := 0.0  # satisfaction from manor rooms ("mood")
var keeps_food := 1.0  # spoiling multiplier (a kitchen keeps food longer)
var tax_bonus := 0.0  # extra share of tax (a solar)
var camp_id := 0  # the start camp while it stands (built)
var camp_homes := 0
var camp_storage := {}
var market_ok := false  # a market square merchants can reach from the road off the map
var needs := {}  # need -> 0..1
var mood := 60.0  # what satisfaction is moving towards
var work_factor := 1.0
var rates := {}  # good -> change per day, for the HUD
var made_share := {}  # job -> 0..1, how much of what its workers could make they really made (inputs)
var short_of := {}  # job -> the input good that held it back ("" if none)
var silver_rate := 0.0
var fertility := 1.0  # average soil quality of the fields
var field_haul := 1.0
## Where things are, for the villagers walking about (VillagerView) and the HUD:
var workplaces: Array = []  # [{"id", "job", "slots", "centre", "out", "dist", "site", "quality", "cut_off"}]
var field_cells: Array = []  # every built field square
var garden_cells: Array = []
var home_cells: Array = []  # in front of every home's door (and the manor's)
## Who lives where (Ibrahim 25 Dec: every person belongs to a house): the houses nearest the
## manor fill first. houses: [{"id", "homes", "door"}]; residents: house id -> people living there.
var houses: Array = []
var folk: Folk  # the villagers by name; when set, it decides who lives where
var residents := {}
var homeless := 0
var pastures: Array = []  # {"cells", "barns": [{"id", "animal", "centre", "animals", "capacity"}]}
var sites := {}  # job -> [{"share", "centre", "cells": squares with something to take, nearest first}]
var cut_off: Array = []  # names of buildings nobody can reach
var _dirty := true
var _walk_version := -1
var _plant := 0.0
var _unpaid := 0.0


func _init(t: Territory, e: Estate, w: WalkGrid) -> void:
	territory = t
	estate = e
	walk = w
	military = Military.new(e)
	haulage = Haulage.new(self)
	t.plans_changed.connect(func(): _dirty = true)
	t.land_changed.connect(func(_cells): _dirty = true)
	for job in Catalog.JOBS:
		slots[job] = 0
		workers[job] = 0
		effective[job] = 0.0
	for good in Catalog.GOODS:
		rates[good] = 0.0
	for need in NEEDS:
		needs[need] = 1.0


func storage_of(good: String) -> float:
	return storage.get(Catalog.GOODS[good].store, 0.0)


func tools_factor() -> float:
	var working := maxf(working_people(), 1.0)
	return NO_TOOLS_FACTOR + (1.0 - NO_TOOLS_FACTOR) * minf(1.0, estate.stock.tools / working)


## How good a spot is for a workplace that needs forest, rock, iron, water or clay nearby (0..1).
func site_quality(needs_kind: String, centre: Vector2i) -> float:
	if needs_kind == "":
		return 1.0
	var t := territory
	var found := 0
	for y in range(centre.y - NEARBY, centre.y + NEARBY + 1):
		for x in range(centre.x - NEARBY, centre.x + NEARBY + 1):
			var c := Vector2i(x, y)
			if t.in_bounds(c) and t.has_resource(t.cell_index(c), needs_kind):
				found += 1
	return clampf(float(found) / FOR_FULL.get(needs_kind, 20), 0.0, 1.0)


func _count_near(kind: String, centre: Vector2i) -> int:
	var found := 0
	for y in range(centre.y - NEARBY, centre.y + NEARBY + 1):
		for x in range(centre.x - NEARBY, centre.x + NEARBY + 1):
			var c := Vector2i(x, y)
			if territory.in_bounds(c) and territory.has_resource(territory.cell_index(c), kind):
				found += 1
	return found


## Working people a workplace counts as: families x 3 x its site; foragers are capped by the forest.
func _work_units(w: Dictionary) -> float:
	var units: float = w.get("workers", 0) * PER_FAMILY * w.site
	if w.job == "forager":
		var per_person: float = Catalog.JOBS.forager.out.produce
		var cap: float = w.get("forest", 0) * Families.FORAGE_PER_FOREST_SQUARE_MONTH * Families.DOC_FOOD / Estate.DAYS_PER_MONTH
		units = minf(units, cap / per_person)
	return units


## 1 if a job works this month (foragers: April to September), else 0.
func month_factor(job: Dictionary) -> float:
	if job.get("months", "") == "forage":
		return 1.0 if estate.month() in Families.FORAGE_MONTHS else 0.0
	return 1.0


## How much a walk of `dist` to the stores leaves for work (1 = next door).
func haul_factor(dist: int, help := 0.0) -> float:
	if dist >= WalkGrid.FAR:
		return 0.0
	return 1.0 / (1.0 + dist / (HAUL * (1.0 + help)))


func recount_if_needed() -> void:
	if _dirty or walk.version != _walk_version:
		recount()


## Re-reads what has been built: places, homes, stores, services, and how far each
## workplace is from its store.
func recount() -> void:
	var t := territory
	_walk_version = walk.version
	for job in Catalog.JOBS:
		slots[job] = 0
	soldier_slots = MANOR_SOLDIERS
	homes = 0
	spaces = 0
	storage = BASE_STORAGE.duplicate()
	serves = {"faith": 0.0, "water": float(MANOR_WATER), "drink": 0.0}
	zone_squares = {}
	has_hall = false
	room_mood = 0.0
	keeps_food = 1.0
	tax_bonus = 0.0
	camp_id = 0
	camp_homes = 0
	camp_storage = {}
	workplaces.clear()
	field_cells.clear()
	garden_cells.clear()
	home_cells.clear()
	houses.clear()
	cut_off.clear()
	home_cells.append(t.manor_door())
	sites.clear()
	for job in Catalog.JOBS:
		if Catalog.JOBS[job].has("land"):
			sites[job] = []
	var fert := 0.0
	var haul := 0.0
	for i in t.plans.size():
		if t.plans[i] == Territory.Plan.FIELD and t.is_built(i):
			var c := t.cell_of(i)
			field_cells.append(c)
			fert += t.fertility_at(i)
			haul += haul_factor(walk.to_store("food", c))
	slots["farmer"] = ceili(field_cells.size() / float(Families.FIELD_SQUARES_PER_FAMILY))  # 1 family works 120 squares
	fertility = fert / field_cells.size() if not field_cells.is_empty() else 1.0
	field_haul = haul / field_cells.size() if not field_cells.is_empty() else 1.0
	var market := Vector2i(-1, -1)
	for id in t.piece_ids():
		if not t.is_piece_built(id):
			continue
		var key := t.preset_of(id)
		var piece: Dictionary = Blueprints.CATALOG.get(key, {})
		if piece.is_empty() or piece.kind == Territory.Plan.GATE or piece.kind == Territory.Plan.TOWER:
			continue
		var cells: Array = t.piece_cells(id)
		var centre: Vector2i = cells[cells.size() / 2]
		var entrance: Dictionary = walk.entrances.get(id, {})
		var reachable := not entrance.is_empty() and walk.to_store("goods", entrance.out) < WalkGrid.FAR
		if not reachable:
			cut_off.append(piece.name)
		var living := Families.living_spaces(key)
		spaces += living
		homes += Families.people(living)
		if living > 0 and reachable:
			home_cells.append(entrance.out)
			houses.append({"id": id, "homes": Families.people(living), "spaces": living, "door": entrance.out,
					"road": piece.get("camp", false) or walk.touches_network(cells), "camp": piece.get("camp", false)})
		for kind in piece.get("storage", {}):
			if reachable:
				storage[kind] += piece.storage[kind]
		for kind in piece.get("storage_per_square", {}):
			storage[kind] += piece.storage_per_square[kind] * cells.size()
		soldier_slots += piece.get("soldiers", 0)
		has_hall = has_hall or piece.get("hall", false)
		room_mood += piece.get("mood", 0.0)
		if piece.get("camp", false):
			camp_id = id
			camp_homes = Families.people(Families.CAMP_FAMILIES)
			camp_storage = piece.get("storage", {}) if reachable else {}
		keeps_food = minf(keeps_food, piece.get("keeps_food", 1.0))
		tax_bonus += piece.get("tax_bonus", 0.0)
		if piece.kind == Territory.Plan.ZONE:
			zone_squares[key] = zone_squares.get(key, 0) + cells.size()
			if piece.get("market", false):
				market = centre
			if key == "garden":
				garden_cells.append_array(cells)
		var staffed_by: String = piece.get("work", {}).get("job", "")
		for kind in piece.get("serves", {}):
			if staffed_by == "" and reachable:
				serves[kind] += piece.serves[kind]
		if staffed_by == "":
			continue
		var places: int = piece.work.get("slots", 0)
		if piece.has("per"):
			places = cells.size() / int(piece.per)
		var all_places := places
		var paused: bool = t.pieces.get(id, {}).get("paused", false)
		if paused:
			places = 0  # paused on its panel: its families go back to being free
		slots[staffed_by] += places
		var job: Dictionary = Catalog.JOBS[staffed_by]
		var need := Blueprints.site_need(key)
		var site := site_quality(need, centre) if need != "" else 1.0
		var store := "goods"
		for good in job.get("out", {}):
			if Catalog.GOODS[good].store == "food":
				store = "food"
		var out: Vector2i = entrance.out if reachable else centre
		var dist := walk.to_store(store, out) if reachable else WalkGrid.FAR
		if key == "garden":
			dist = 0
			for c in cells:
				dist += walk.to_store("food", c)
			dist /= cells.size()
		var w := {"id": id, "job": staffed_by, "slots": places, "places": all_places, "paused": paused, "centre": centre, "out": out, "dist": dist,
				"site": site, "cut_off": not reachable, "serves": piece.get("serves", {})}
		if staffed_by == "forager":  # foraging is capped by the forest around (doc: 1 a month per 30 forest squares)
			w["forest"] = roundi(site_quality("forest", centre) * FOR_FULL.forest) if site < 1.0 else _count_near("forest", centre)
			w["site"] = 1.0
		w["quality"] = site * haul_factor(dist) if job.has("out") else (1.0 if reachable else 0.0)
		workplaces.append(w)
		if job.has("land"):
			sites[staffed_by].append({"share": site * places, "centre": centre, "cells": _cells_to_take(job.land, centre)})
	# Best workplaces first: workers fill them in this order.
	workplaces.sort_custom(func(a, b): return a.quality > b.quality)
	_count_pastures()
	market_ok = false
	if market.x >= 0:
		var edge := Vector2i(t.manor_door().x, t.size - 1)
		market_ok = not walk.path(walk.nearest_walkable(edge), walk.nearest_walkable(market)).is_empty()
	_dirty = false


## The herd in each finished barn, and how many animals its pasture's grass can feed.
## Barns along one (merged) pasture share its squares.
func _count_pastures() -> void:
	var t := territory
	pastures.clear()
	for p in t.pastures(true):
		var barns := []
		var need := 0.0
		for id in p.barns:
			if not t.is_piece_built(id):
				continue
			var animal: String = Blueprints.CATALOG[t.preset_of(id)].animal
			var info: Dictionary = Catalog.ANIMALS[animal]
			var cells: Array = t.piece_cells(id)
			if not t.pieces[id].has("animals"):
				t.pieces[id]["animals"] = float(info.start)  # a few animals bought with the barn
			barns.append({"id": id, "animal": animal, "centre": cells[cells.size() / 2], "animals": t.pieces[id].animals})
			need += info.capacity * info.squares
		var fill := minf(1.0, p.cells.size() / need) if need > 0.0 else 0.0
		for b in barns:
			b["capacity"] = Catalog.ANIMALS[b.animal].capacity * fill
		pastures.append({"cells": p.cells, "barns": barns})
	for w in workplaces:
		if w.job != "herder":
			continue
		w["cells"] = []
		for p in pastures:
			for b in p.barns:
				if b.id == w.id:
					w.cells = p.cells


func animal_count() -> int:
	var n := 0.0
	for p in pastures:
		for b in p.barns:
			n += b.animals
	return int(n)


## The squares around a workplace that still hold something, nearest first.
func _cells_to_take(kind: String, centre: Vector2i) -> Array:
	var t := territory
	var found := []
	for y in range(centre.y - NEARBY, centre.y + NEARBY + 1):
		for x in range(centre.x - NEARBY, centre.x + NEARBY + 1):
			var c := Vector2i(x, y)
			if t.in_bounds(c) and t.has_resource(t.cell_index(c), kind):
				found.append([c.distance_squared_to(centre), t.cell_index(c)])
	found.sort_custom(func(a, b): return a[0] < b[0])
	return found.map(func(e): return e[1])


## Takes `amount` from the land around this job's workplaces; returns what was found.
func _take_from_land(job: String, amount: float) -> float:
	var kind: String = Catalog.JOBS[job].land
	var total_share := 0.0
	for site in sites[job]:
		total_share += site.share
	if total_share <= 0.0:
		return 0.0
	var got := 0.0
	for site in sites[job]:
		var want: float = amount * site.share / total_share
		var cells: Array = site.cells
		while want > 0.00001 and not cells.is_empty():
			var i: int = cells[0]
			var taken := territory.take_resource(i, kind, want)
			got += taken
			want -= taken
			if not territory.has_resource(i, kind):
				cells.pop_front()
	return got


## Puts villagers to work: the number the lord chose for each job, as far as there
## are places and adults, in JOB_ORDER. Soldiers share the manor's and barracks' places.
## A called-up levy stops work first.
func assign(builder_demand: int) -> void:
	recount_if_needed()
	slots["builder"] = Families.for_people(builder_demand)
	var free := estate.families  # FAMILY SYSTEM: every job place is one family of 3
	if estate.levy_called:
		free -= mini(ceili(estate.levy / float(Families.SOLDIERS_PER_FAMILY)), free)
	var soldier_room := soldier_slots
	var kits := kits_for()  # no retinue soldier without his kit (Ibrahim 25 Dec)
	for job in Catalog.JOB_ORDER:
		var places: int = slots[job]
		if Catalog.is_soldier(job):
			places = mini(soldier_room, kits.get(job, 0))
			if zone_squares.get(Catalog.SOLDIERS[job].trains_at, 0) == 0:
				places = mini(places, estate.serving[job])  # no training ground: no new recruits
		var n := mini(estate.jobs[job], places)
		if Catalog.is_soldier(job):
			soldier_room -= n  # the retinue is hired from outside: no families taken
		else:
			n = mini(n, free)
			free -= n
		workers[job] = n
	for job in Catalog.JOBS:
		if Catalog.is_soldier(job):
			slots[job] = soldier_slots
	unassigned = free
	# Each job's workers fill its best workplaces first.
	# A workplace given its own number on its panel ("staff", Ibrahim 25 Dec) takes at most that
	# many; leftovers then go where there is room (and its number follows).
	var left := workers.duplicate()
	for job in effective:
		effective[job] = 0.0
	for w in workplaces:
		w["workers"] = 0
	for set_here in [true, false]:  # first those with a number set, then the rest (best first)
		for w in workplaces:
			if territory.pieces.get(w.id, {}).has("staff") != set_here:
				continue
			var n: int = mini(left[w.job], mini(w.slots, staff_of(w.id, w.slots)))
			left[w.job] -= n
			w["workers"] = n
	for w in workplaces:
		if left[w.job] > 0 and w.workers < w.slots:
			var add: int = mini(left[w.job], w.slots - w.workers)
			w.workers += add
			left[w.job] -= add
			if territory.pieces.get(w.id, {}).has("staff"):
				territory.pieces[w.id].staff = w.workers
	effective["farmer"] = farm_units() * fertility * field_haul


## Fields worked, in the old farmer units (FIELD_SQUARES_PER_FARMER squares each): a family works up to
## 120 squares (Families.FIELD_SQUARES_PER_FAMILY). Step 4 (fields) brings the yearly harvest.
func farm_units() -> float:
	return minf(field_cells.size(), workers.get("farmer", 0) * Families.FIELD_SQUARES_PER_FAMILY) / float(FIELD_SQUARES_PER_FARMER)


## The camp packs up by itself (Ibrahim 25 Dec) once the other buildings house everyone and
## the other stores hold everything in stock.
func camp_can_go() -> bool:
	if camp_id == 0 or not territory.has_preset("manor_hall"):
		return false
	if homes - camp_homes < estate.people():
		return false
	for kind in storage:
		var held := 0.0
		for good in Catalog.GOODS:
			if Catalog.GOODS[good].store == kind:
				held = maxf(held, estate.stock[good])  # each good has its own room ("of each")
		if held > storage[kind] - camp_storage.get(kind, 0.0):
			return false
	return true


## Takes the camp down when it can go; true if it did.
func pack_camp() -> bool:
	recount_if_needed()
	if not camp_can_go():
		return false
	var cells: Array[Vector2i] = []
	for c in territory.piece_cells(camp_id):
		cells.append(c)
		territory.set_progress(territory.cell_index(c), 0.0)
	territory.paint(cells, Territory.Plan.NONE)
	recount()
	return true


## The number of workers the lord set on this workplace's panel (`otherwise` if none was set).
func staff_of(id: int, otherwise: int) -> int:
	return int(territory.pieces.get(id, {}).get("staff", otherwise))


## Pauses a workplace or starts it again (its families become free while paused).
func toggle_pause(id: int, builder_demand: int) -> void:
	var piece: Dictionary = territory.pieces.get(id, {})
	if piece.is_empty():
		return
	if piece.get("paused", false):
		piece.erase("paused")
	else:
		piece["paused"] = true
	recount()
	assign(builder_demand)


## What a workplace makes now, per month: [good, amount] of its first output ([] if nothing).
func output_per_month(id: int) -> Array:
	var w := workplace_of(id)
	if w.is_empty():
		return []
	var job: Dictionary = Catalog.JOBS[w.job]
	if not job.has("out"):
		return []
	var good: String = job.out.keys()[0]
	var f: float = Catalog.SEASON_FACTORS[job.season][estate.season()] if job.has("season") else 1.0
	var per_day: float = _work_units(w) * work_factor * month_factor(job) * f * job.out[good] * made_share.get(w.job, 1.0)
	if haulage.is_full(w.id):
		per_day = 0.0
	return [good, per_day * Estate.DAYS_PER_MONTH]


## A building's storage for its panel: [held, room] (a store: what it holds of its kinds; a workplace: its pile
## waiting to be carried). [] if none.
func storage_of_piece(id: int) -> Array:
	var piece: Dictionary = Blueprints.CATALOG.get(territory.preset_of(id), {})
	if piece.has("storage"):
		var held := 0.0
		var room := 0.0
		for kind in piece.storage:
			room += piece.storage[kind]
			var all := 0.0
			for good in Catalog.GOODS:
				if Catalog.GOODS[good].store == kind:
					all += estate.stock[good]
			held += all * piece.storage[kind] / maxf(storage[kind], 1.0)  # each store holds its share
		return [held, room]
	var w := workplace_of(id)
	if not w.is_empty() and haulage.caps.has(id) and haulage.caps[id] > 0.0:
		var pile := 0.0
		for good in haulage.piles.get(id, {}):
			pile += haulage.piles[id][good]
		return [pile, haulage.caps[id]]
	return []


## The workplace record of a piece ({} if it has no workers' places).
func workplace_of(id: int) -> Dictionary:
	for w in workplaces:
		if w.id == id:
			return w
	return {}


## One worker more (step 1) or fewer (-1) at this workplace; the job's total follows.
## Returns why it can't ("" if done).
func change_staff(id: int, step: int, builder_demand: int) -> String:
	var w := workplace_of(id)
	if w.is_empty():
		return "Nobody works here"
	var job: String = w.job
	var now: int = w.get("workers", 0)
	if step > 0:
		if now >= w.slots:
			return "All %d family places are taken" % w.slots
		var before: int = estate.jobs[job]
		estate.set_job(job, maxi(estate.jobs[job], workers[job]) + 1, slots[job])
		if estate.jobs[job] <= before and workers[job] >= estate.jobs[job]:
			return "No free families"
		territory.pieces[id]["staff"] = now + 1
	else:
		if now <= 0:
			return ""
		territory.pieces[id]["staff"] = now - 1
		estate.set_job(job, mini(estate.jobs[job], workers[job]) - 1, slots[job])
	assign(builder_demand)
	return ""


## How many of each retinue soldier the arms in store can equip (best soldiers first, as
## Military hands out the kits). The levy is not limited: it goes as it is.
func kits_for() -> Dictionary:
	var left := {}
	for good in Catalog.GOODS:
		if Catalog.GOODS[good].store == "arms":
			left[good] = int(estate.stock[good])
	var out := {}
	for type in Catalog.SOLDIER_ORDER:
		if type == "levy":
			continue
		var kit: Dictionary = Catalog.SOLDIERS[type].kit
		var n: int = estate.jobs.get(type, 0)
		for good in kit:
			n = mini(n, left[good] / int(kit[good]))
		out[type] = n
		for good in kit:
			left[good] -= n * int(kit[good])
	return out


## Why a job makes less than it could: "Short of iron: 0 in store (iron comes from a mine + smelter)".
func short_text(job: String) -> String:
	var good: String = short_of.get(job, "")
	if good == "":
		return ""
	var maker := ""
	for j in Catalog.JOBS:
		if Catalog.JOBS[j].get("out", {}).has(good):
			maker = Catalog.JOBS[j].name.to_lower()
			break
	var text := "Short of %s: %d in store" % [Catalog.good_name(good).to_lower(), int(estate.stock[good])]
	if good == "iron":
		var ore := int(estate.stock.ore)
		if ore > 0 and workers.get("smelter", 0) == 0:
			return text + " - you have %d iron ORE: build a smelter (it turns ore + charcoal into iron) and a charcoal burner" % ore
		if ore > 0 and estate.stock.charcoal < 1.0:
			return text + " - the smelters have %d iron ore but no charcoal: charcoal burners make it from timber" % ore
		return text + " - miners dig iron ore, the smelter turns it into iron with charcoal, or buy iron from merchants"
	return text + (" - made by %s" % maker if maker != "" else "") + ", or buy it from merchants"


## Arms still wanted from the workshops: what is left of the "make" order, plus what is
## missing from the spare the lord wants kept (counting arms on their way to the armoury).
func order_wanted(good: String) -> float:
	var o: Dictionary = estate.orders.get(good, {})
	if o.is_empty():
		return INF  # not an ordered good: made freely
	var have: float = estate.stock[good] + haulage.pending(good)
	return maxf(o.make, 0.0) + maxf(o.keep - have, 0.0)


## The squares whose sides count for road access: the piece itself, plus its whole pasture for a
## barn (Ibrahim 25 Dec: a road touching the pasture counts, it need not touch the barn).
func road_cells(id: int) -> Array:
	var cells: Array = territory.piece_cells(id).duplicate()
	if Blueprints.CATALOG.get(territory.preset_of(id), {}).has("animal"):
		for p in pastures:
			for b in p.barns:
				if b.id == id:
					cells.append_array(p.cells)
	return cells


func has_road(id: int) -> bool:
	return walk.touches_network(road_cells(id))


## Share of the housed people whose home has a road at its side (Ibrahim 25 Dec: homes may
## stand away from roads, but their people are unhappy about it).
func road_homes_share() -> float:
	var housed := 0.0
	var on_road := 0.0
	for h in houses:
		var n: float = float(folk.residents(h.id).size()) if folk else float(h.homes)
		housed += n
		if h.get("road", true):
			on_road += n
	return on_road / housed if housed > 0.0 else 1.0


func working_people() -> int:
	var n := 0
	for job in workers:
		if not Catalog.is_soldier(job):
			n += workers[job] * Families.PEOPLE_PER_FAMILY
	return n


## One step of time.
func tick(dt_days: float, builder_demand: int) -> void:
	assign(builder_demand)
	var s := estate.stock
	var season := estate.season()
	var change := {}
	for good in Catalog.GOODS:
		change[good] = 0.0
	var pop := estate.population()

	# How well people work: tools, satisfaction, hunger.
	var hunger: float = lerpf(0.5, 1.0, needs.food)
	work_factor = tools_factor() * (0.85 + 0.3 * estate.satisfaction / 100.0) * hunger
	# Workplaces whose pile is full wait for carriers. How much a pile holds follows what its
	# workers make (PILE_DAYS of it).
	for w in workplaces:
		var job: Dictionary = Catalog.JOBS[w.job]
		if job.has("out") or w.job == "herder":
			var per_day := 0.0
			for good in job.get("out", {"meat": 4.0}):
				per_day += job.get("out", {"meat": 4.0})[good]
			var f: float = maxf(Catalog.SEASON_FACTORS[job.season][season], 1.0) if job.has("season") else 1.0
			haulage.caps[w.id] = maxf(_work_units(w), 0.5) * per_day * f * Haulage.PILE_DAYS
		if job.has("out") and not haulage.is_full(w.id):
			effective[w.job] += _work_units(w)
	haulage.caps[Haulage.FIELDS] = farm_units() * fertility * Catalog.JOBS.farmer.out.grain * maxf(Catalog.SEASON_FACTORS.crops[season], 1.0) * Haulage.PILE_DAYS
	effective["farmer"] = 0.0 if haulage.is_full(Haulage.FIELDS) else farm_units() * fertility

	# Production.
	made_share.clear()
	short_of.clear()
	for job_key in Catalog.JOB_ORDER:
		var job: Dictionary = Catalog.JOBS[job_key]
		if not job.has("out") or effective[job_key] <= 0.0:
			continue
		var amount: float = effective[job_key] * work_factor
		if job.has("season"):
			amount *= Catalog.SEASON_FACTORS[job.season][season]
		amount *= month_factor(job)
		if amount <= 0.0:
			continue
		var full := true
		for good in job.out:
			full = full and s[good] >= storage_of(good) - 0.01
		if full:
			continue  # stores full: stop rather than waste
		var ordered := INF  # arms are only made when ordered (the Orders page)
		for good in job.out:
			ordered = minf(ordered, order_wanted(good) / job.out[good])
		if ordered <= 0.001:
			continue
		amount = minf(amount, ordered / dt_days)
		var could := amount
		for good in job.get("in", {}):  # only as much as the inputs allow
			var have: float = s[good] / dt_days + change[good]
			if maxf(have, 0.0) / job["in"][good] < amount:
				amount = maxf(have, 0.0) / job["in"][good]
				short_of[job_key] = good
		made_share[job_key] = amount / could if could > 0.0 else 1.0
		if job.has("land"):
			var good: String = job.out.keys()[0]
			amount = _take_from_land(job_key, amount * job.out[good] * dt_days) / dt_days / job.out[good]
		for good in job.get("in", {}):
			change[good] -= amount * job["in"][good]
		for good in job.out:
			_to_piles(job_key, good, amount * job.out[good] * dt_days)
			if estate.orders.has(good):
				var o: Dictionary = estate.orders[good]
				o.make = maxf(float(o.make) - amount * job.out[good] * dt_days, 0.0)

	_herds(dt_days, season, change)
	_forest(dt_days)

	# Eating: a share of every food in store, so a varied store means a varied diet.
	var eat_need := pop * FOOD_PER_PERSON
	var food_total := 0.0
	var kinds := 0
	for good in Catalog.GOODS:
		if Catalog.GOODS[good].get("eat", false):
			var have: float = maxf(s[good] + (change[good]) * dt_days, 0.0)
			food_total += have
			if have >= pop * 0.5:
				kinds += 1
	var eaten := minf(eat_need * dt_days, food_total)
	if food_total > 0.0:
		for good in Catalog.GOODS:
			if Catalog.GOODS[good].get("eat", false):
				var have: float = maxf(s[good] + change[good] * dt_days, 0.0)
				change[good] -= eaten * have / food_total / dt_days
	needs.food = clampf(eaten / maxf(eat_need * dt_days, 0.0001), 0.0, 1.0) if pop > 0.0 else 1.0
	needs.variety = clampf((kinds - 1) / 2.0, 0.0, 1.0)
	# Spoiling.
	for good in Catalog.GOODS:
		var spoil: float = Catalog.GOODS[good].get("spoil", 0.0)
		if spoil > 0.0:
			change[good] -= s[good] * spoil * keeps_food
	# Firewood, clothes, ale, tools.
	needs.warmth = _use(change, "timber", pop * FIREWOOD[season], dt_days)
	needs.clothes = _use(change, "clothes", pop * CLOTHES_PER_DAY, dt_days)
	var drinkers: float = minf(pop, _staffed("drink"))
	var ale := _use(change, "ale", drinkers * ALE_PER_DRINKER, dt_days)
	needs.drink = clampf(drinkers * ale / maxf(pop, 1.0), 0.0, 1.0)
	change.tools -= working_people() * TOOL_WEAR
	needs.water = clampf(serves.water / maxf(pop, 1.0), 0.0, 1.0)
	needs.faith = clampf(_staffed("faith") / maxf(pop, 1.0), 0.0, 1.0)
	needs.homes = clampf(homes / maxf(pop, 1.0), 0.0, 1.0)
	needs.roads = road_homes_share()

	# Soldiers: recruits, equipment, strength; their safety; their wages.
	military.update(self, dt_days)
	needs.safety = clampf(military.strength * PEOPLE_PER_SOLDIER / maxf(pop, 1.0), 0.0, 1.0)
	var income: float = estate.adults() * Estate.TAX_PER_ADULT[estate.tax] * ((1.1 if has_hall else 1.0) + tax_bonus)
	var wages := military.wages(self)
	silver_rate = income - wages
	estate.silver += silver_rate * dt_days
	if estate.silver < 0.0:
		estate.silver = 0.0
		_unpaid += dt_days
		if _unpaid >= 5.0:  # unpaid soldiers leave the lord's service, one every five days
			_unpaid = 0.0
			for job in ["man_at_arms", "archer", "spearman"]:
				if estate.jobs[job] > 0:
					estate.jobs[job] -= 1
					news.emit("An unpaid %s left your service" % Catalog.JOBS[job].name.to_lower().trim_suffix("s"))
					break
	else:
		_unpaid = 0.0

	for good in Catalog.GOODS:
		s[good] = clampf(s[good] + change[good] * dt_days, 0.0, storage_of(good))
	haulage.tick(dt_days)
	for good in Catalog.GOODS:
		rates[good] = change[good] + haulage.rate.get(good, 0.0)  # what is used + what arrives

	# Satisfaction moves slowly towards what the needs say.
	var total := 0.0
	var weights := 0.0
	for need in NEEDS:
		total += NEEDS[need] * needs[need]
		weights += NEEDS[need]
	mood = clampf(100.0 * total / weights + TAX_MOOD[estate.tax] + (5.0 if has_hall else 0.0) + room_mood, 0.0, 100.0)
	estate.satisfaction += (mood - estate.satisfaction) * minf(1.0, 0.05 * dt_days)
	_people(dt_days)


## Shares out what a job made over its workplaces' piles (by workers and site); farmers'
## grain goes onto the fields' pile.
func _to_piles(job: String, good: String, amount: float) -> void:
	if job == "farmer":
		haulage.add(Haulage.FIELDS, good, amount)
		return
	var weights := {}
	var total := 0.0
	for w in workplaces:
		if w.job == job and not w.cut_off and not haulage.is_full(w.id):
			var k: float = w.get("workers", 0) * w.site
			if k > 0.0:
				weights[w.id] = k
				total += k
	for id in weights:
		haulage.add(id, good, amount * weights[id] / total)


func _field_haul(help: float) -> float:
	if help <= 0.0 or field_haul <= 0.0:
		return field_haul
	# field_haul was worked out without carriers: 1/(1+d/H) -> 1/(1+d/(H(1+help)))
	var d := (1.0 / field_haul - 1.0) * HAUL
	return haul_factor(int(d), help)


## People served by staffed service buildings of this kind (chapels need their priest, ...).
func _staffed(kind: String) -> float:
	var n: float = serves.get(kind, 0.0)
	for w in workplaces:
		if w.serves.has(kind) and not w.cut_off:
			n += w.serves[kind] * float(w.get("workers", 0)) / maxf(w.slots, 1.0)
	return n


## Uses `per_day` of a good if there is any; returns the share that could be had (1 if none needed).
func _use(change: Dictionary, good: String, per_day: float, dt_days: float) -> float:
	if per_day <= 0.0:
		return 1.0
	var have: float = maxf(estate.stock[good] / dt_days + change[good], 0.0)
	var used := minf(per_day, have)
	change[good] -= used
	return used / per_day


## Herds breed up to what the grass feeds; herders slaughter the extra, shear and milk.
func _herds(dt_days: float, season: int, change: Dictionary) -> void:
	for w in workplaces:
		if w.job != "herder":
			continue
		var piece: Dictionary = territory.pieces.get(w.id, {})
		if piece.is_empty():
			continue
		var animal: String = Blueprints.CATALOG[piece.preset].animal
		var info: Dictionary = Catalog.ANIMALS[animal]
		var capacity := 0.0
		for p in pastures:
			for b in p.barns:
				if b.id == w.id:
					capacity = b.capacity
		var herd: float = piece.get("animals", float(info.start))
		var tending: float = float(w.get("workers", 0)) / maxf(w.slots, 1.0) * work_factor
		if capacity > 0.0 and herd < capacity:
			herd += info.breed * herd * (1.0 - herd / capacity) * Catalog.SEASON_FACTORS.breeding[season] * tending * dt_days
		var slaughter := 0.0
		if herd > capacity * Catalog.SLAUGHTER_AT:
			slaughter = (herd - capacity * Catalog.SLAUGHTER_AT) * minf(1.0, 0.2 * dt_days) * maxf(tending, 0.3 if herd > capacity else 0.0)
		herd = maxf(herd - slaughter, 0.0)
		haulage.add(w.id, "meat", slaughter * info.meat)
		haulage.add(w.id, "hides", slaughter * info.hides)
		for good in info.daily:
			var f: float = Catalog.SEASON_FACTORS[info.daily_season][season] if info.has("daily_season") else 1.0
			if not haulage.is_full(w.id):
				haulage.add(w.id, good, info.daily[good] * herd * tending * f * dt_days)
		piece["animals"] = herd
		for p in pastures:
			for b in p.barns:
				if b.id == w.id:
					b.animals = herd


## Foresters plant trees around their hut; forest also slowly spreads onto open land next
## to it. Young trees become forest (with timber) after SAPLING_DAYS.
func _forest(dt_days: float) -> void:
	var t := territory
	_plant += effective_foresters() * PLANTS_PER_FORESTER * dt_days
	var rng := RandomNumberGenerator.new()
	rng.seed = int(estate.day * 1000.0)
	var huts: Array = workplaces.filter(func(w): return w.job == "forester" and w.get("workers", 0) > 0)
	while _plant >= 1.0 and not huts.is_empty():
		_plant -= 1.0
		var hut: Dictionary = huts[rng.randi_range(0, huts.size() - 1)]
		for attempt in 12:
			var c: Vector2i = hut.centre + Vector2i(rng.randi_range(-NEARBY, NEARBY), rng.randi_range(-NEARBY, NEARBY))
			if _can_grow(c):
				t.saplings[t.cell_index(c)] = estate.day
				break
	if huts.is_empty():
		_plant = 0.0
	# Natural spread: a few random squares a day.
	for k in int(ceilf(30.0 * dt_days)):
		var c := Vector2i(rng.randi_range(1, t.size - 2), rng.randi_range(1, t.size - 2))
		if rng.randf() < 0.1 and _can_grow(c) and _forest_around(c) >= 3:
			t.saplings[t.cell_index(c)] = estate.day
	var grown: Array = []
	for i in t.saplings.keys():
		if t.plans[i] != Territory.Plan.NONE or t.ground[i] != Territory.Ground.GRASS:
			t.saplings.erase(i)  # built over
		elif estate.day - t.saplings[i] >= SAPLING_DAYS:
			t.saplings.erase(i)
			t.ground[i] = Territory.Ground.FOREST
			t.reserves[i] = RESERVE_TIMBER
			grown.append(i)
	if not grown.is_empty():
		t.land_changed.emit(grown)


func effective_foresters() -> float:
	return workers.get("forester", 0) * PER_FAMILY * work_factor


func _can_grow(c: Vector2i) -> bool:
	var t := territory
	if not t.in_bounds(c):
		return false
	var i := t.cell_index(c)
	return t.ground[i] == Territory.Ground.GRASS and t.plans[i] == Territory.Plan.NONE and t.structures[i] == 0 \
			and t.deposits[i] == Territory.Deposit.NONE and not t.saplings.has(i) \
			and c.distance_to(t.manor_door()) > 14.0


func _forest_around(c: Vector2i) -> int:
	var n := 0
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var o: Vector2i = c + d
		if territory.in_bounds(o) and territory.ground[territory.cell_index(o)] == Territory.Ground.FOREST:
			n += 1
	return n


## Settlers (Ibrahim's family doc, section 4): on day 1 of each month, families come or go by approval:
## 75%+ two, 50%+ one, 25%+ none, below that one leaves; +1 in the first 12 months at 50%+. They only come
## when there is a free living space (homeless families take free spaces first). Nobody is born, ages or dies.
func _people(_dt_days: float) -> void:
	var e := estate
	while e.settled_month < e.month_count():
		e.settled_month += 1
		var n := Families.settlers(e.satisfaction, e.settled_month)
		if n > 0:
			n = mini(n, free_spaces())
		if n == 0:
			continue
		e.families = maxi(1, e.families + n)
		if folk == null:
			news.emit("%d famil%s %s" % [absi(n), "y" if absi(n) == 1 else "ies", "moved in" if n > 0 else "left the village"])
		recount()


## Living spaces nobody lives in, after the homeless families have taken theirs.
func free_spaces() -> int:
	return maxi(spaces - estate.families, 0)


## Families expected on day 1 of next month (can be below 0: leaving), with the free spaces counted.
func settlers_next() -> int:
	var n := Families.settlers(estate.satisfaction, estate.month_count() + 1)
	return mini(n, free_spaces()) if n > 0 else n


## Why no family will come next month ("" = they will come).
func no_family_reason() -> String:
	if Families.settlers(estate.satisfaction, estate.month_count() + 1) <= 0:
		return "approval is under 50%" if estate.satisfaction < 50.0 else ""
	if free_spaces() <= 0:
		return "no free living space - build a cottage or house"
	return ""


## Days until the next day 1 of a month (when settlers come).
func days_to_family() -> float:
	return float(Estate.DAYS_PER_MONTH) - fmod(estate.day, float(Estate.DAYS_PER_MONTH))


func _food_stock() -> float:
	var n := 0.0
	for good in Catalog.GOODS:
		if Catalog.GOODS[good].get("eat", false):
			n += estate.stock[good]
	return n


## Days until the next harvest begins (the start of autumn), 0 during the harvest.
func days_to_harvest() -> float:
	var in_year := fmod(estate.day, float(Estate.DAYS_PER_YEAR))
	var harvest := 2.0 * Estate.DAYS_PER_SEASON
	if in_year >= harvest and in_year < harvest + Estate.DAYS_PER_SEASON:
		return 0.0
	return fmod(harvest - in_year + Estate.DAYS_PER_YEAR, float(Estate.DAYS_PER_YEAR))


## Food still to come in before the harvest: the crops' share of the coming days, plus
## everything else (gardens, fishing, hunting, herds) at today's rate.
func _food_before_harvest() -> float:
	var days := int(days_to_harvest())
	var crop_days := 0.0
	for k in days:
		var season := int(fmod(estate.day + k, float(Estate.DAYS_PER_YEAR)) / Estate.DAYS_PER_SEASON) % 4
		crop_days += Catalog.SEASON_FACTORS.crops[season]
	var farm: float = effective.farmer * work_factor * Catalog.JOBS.farmer.out.grain * crop_days
	var other := 0.0
	for good in ["produce", "meat", "fish", "bread"]:
		other += maxf(rates[good], 0.0)
	return farm + other * days


# --- Details --------------------------------------------------------------------------

## What the lord sees about one piece in its details panel (the Select tool), line by line.
## Fills the houses with the people, nearest the manor first; the rest are homeless.
func house_people() -> void:
	var manor := t_manor_door()
	houses.sort_custom(func(a, b): return a.door.distance_squared_to(manor) < b.door.distance_squared_to(manor) \
			or (a.door.distance_squared_to(manor) == b.door.distance_squared_to(manor) and a.id < b.id))
	residents.clear()
	if folk != null:
		folk.house(houses)
		for h in houses:
			residents[h.id] = 0
		for p in folk.people.values():
			if p.home != 0:
				residents[p.home] = residents.get(p.home, 0) + 1
		homeless = folk.homeless()
		homeless_families = homeless / Families.PEOPLE_PER_FAMILY
		return
	var left := estate.families
	for h in houses:
		var n := mini(h.spaces, left)
		residents[h.id] = Families.people(n)
		left -= n
	homeless_families = left
	homeless = Families.people(left)


func t_manor_door() -> Vector2i:
	return territory.manor_door()


## How full a store is (Ibrahim: show how full, not just "stores up to 6000").
## Stock is one pool per kind (food, goods, arms), each good up to the room of all stores of
## that kind together, so every store holds its share: room here / room of all such stores.
func _store_lines(kind: String, room: float, in_use: bool) -> PackedStringArray:
	var out := PackedStringArray()
	var what: String = {"food": "food", "goods": "goods", "arms": "weapons and armour"}.get(kind, kind)
	if not in_use:
		out.append("Room for %d of each kind of %s (not in use yet)" % [room, what])
		return out
	var share := room / maxf(storage.get(kind, room), 1.0)
	var held := []  # [amount here, good]
	var total := 0.0
	for good in Catalog.GOODS:
		if Catalog.GOODS[good].store != kind:
			continue
		var here: float = estate.stock.get(good, 0.0) * share
		if here >= 0.5:
			held.append([here, good])
			total += here
	held.sort_custom(func(a, b): return a[0] > b[0])
	if held.is_empty():
		out.append("Empty (room for %d of each kind of %s)" % [room, what])
		return out
	var fullest: float = held[0][0] / room
	out.append("Holds %d %s - fullest: %s %d%%" % [roundi(total), what, Catalog.good_name(held[0][1]).to_lower(), roundi(fullest * 100.0)])
	for h in held:  # every good it holds (Ibrahim: no "and N more")
		var amount: float = h[0]
		out.append("   %s: %d of %d (%d%%)" % [Catalog.good_name(h[1]), roundi(amount), roundi(room), roundi(amount / room * 100.0)])
	return out


func describe_piece(id: int) -> PackedStringArray:
	recount_if_needed()
	var t := territory
	var out := PackedStringArray()
	var cells: Array = t.piece_cells(id)
	if cells.is_empty() or not t.pieces.has(id):
		return out
	var key := t.preset_of(id)
	var piece: Dictionary = Blueprints.CATALOG.get(key, {})
	var lo: Vector2i = cells[0]
	var hi: Vector2i = cells[0]
	var done := 0.0
	var marked := false
	for c in cells:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
		done += t.progress[t.cell_index(c)]
		marked = marked or t.demolish[t.cell_index(c)] != 0
	var size := hi - lo + Vector2i.ONE
	out.append("%d x %d squares (%d m x %d m)" % [size.x, size.y, size.x * Territory.CELL_SIZE, size.y * Territory.CELL_SIZE])
	done /= cells.size()
	if marked:
		out.append("Being torn down")
	elif done >= 0.999:
		out.append("Built")
	else:
		out.append("Planned: %d%% built" % roundi(done * 100.0))
	if piece.get("kind", 0) == Territory.Plan.BUILDING and id in walk.entrances and \
			(walk.entrances[id].is_empty() or walk.to_store("goods", walk.entrances[id].out) >= WalkGrid.FAR):
		out.append("Cut off: nobody can reach it")
	if piece.has("homes"):
		house_people()
		if residents.has(id):
			var room := Families.living_spaces(territory.preset_of(id))
			out.append("Families: %d of %d (%d people)" % [residents[id] / Families.PEOPLE_PER_FAMILY, room, residents[id]])
			if not walk.touches_network(territory.piece_cells(id)):
				out.append("No road to it (joined to the road network): the people living here are unhappy")
			if folk != null:
				out.append_array(folk.family_lines(folk.residents(id)))
		else:
			var room := Families.living_spaces(territory.preset_of(id))
			out.append("Room for %d famil%s (%d people)" % [room, "y" if room == 1 else "ies", Families.people(room)])
	for kind in piece.get("storage", {}):
		var reachable: bool = id in walk.entrances and not walk.entrances[id].is_empty() and done >= 0.999
		out.append_array(_store_lines(kind, piece.storage[kind], reachable))
	for kind in piece.get("storage_per_square", {}):
		out.append_array(_store_lines(kind, piece.storage_per_square[kind] * cells.size(), done >= 0.999))
	if piece.has("soldiers"):
		out.append("Places for %d full-time soldiers" % piece.soldiers)
	if piece.get("hall", false):
		out.append("Feasts: +5 satisfaction, +10% tax")
	if piece.has("trains"):
		out.append("Room for %d recruits to train at once" % (cells.size() / int(piece.per)))
	if piece.get("market", false):
		out.append("Merchants come here %d days each season" % MERCHANT_DAYS + ("" if market_ok else " (no way to the road off the map yet)"))
	# Work done here.
	var w := {}
	for x in workplaces:
		if x.id == id:
			w = x
	var job: String = piece.get("work", {}).get("job", "")
	if job != "":
		var info: Dictionary = Catalog.JOBS[job]
		var places: int = w.get("slots", piece.work.get("slots", 0))
		var fam: int = w.get("workers", 0)
		out.append("%s: %d / %d families (%d people)" % [info.name, fam, places, Families.people(fam)])
		var recipe := ""
		if info.has("in"):
			recipe = " + ".join(PackedStringArray(info["in"].keys().map(Catalog.good_name))) + "  ->  "
		if info.has("out"):
			recipe += " + ".join(PackedStringArray(info.out.keys().map(Catalog.good_name)))
		if recipe != "":
			out.append("Makes: " + recipe)
		for good in info.get("out", {}):
			if estate.orders.has(good):
				var want := order_wanted(good)
				out.append("No orders: resting (Orders page, O)" if want <= 0.001 else "Working on orders: %d %s to go" % [ceili(want), Catalog.good_name(good).to_lower()])
		var need := Blueprints.site_need(key)
		if job == "forager" and not w.is_empty():
			out.append("Forest nearby: %d squares (feeds up to %d families' foraging)" % [w.get("forest", 0), floori(w.get("forest", 0) / (30.0 * Families.FORAGE_PER_FAMILY_MONTH))])
			if not estate.month() in Families.FORAGE_MONTHS:
				out.append("Nothing to gather until April")
		elif need != "" and not w.is_empty():
			out.append("%s nearby: %d%%" % [need.capitalize(), roundi(w.site * 100.0)])
		if info.has("out") and not w.is_empty():
			if w.dist >= WalkGrid.FAR:
				out.append("No way to the stores: nothing gets made")
			if w.get("workers", 0) > 0:
				var per_day: float = _work_units(w) * work_factor * month_factor(info) * (0.0 if haulage.is_full(w.id) else 1.0)
				for good in info.out:
					if order_wanted(good) <= 0.001:
						per_day = 0.0
				if per_day > 0.0 and short_of.has(job):
					per_day *= made_share.get(job, 1.0)  # the inputs are short: only what they allow
					out.append(short_text(job))
				if info.has("season"):
					per_day *= Catalog.SEASON_FACTORS[info.season][estate.season()]
				var made := PackedStringArray()
				for good in info.out:
					made.append("%.1f %s" % [per_day * info.out[good], Catalog.good_name(good).to_lower()])
				if per_day > 0.0:
					out.append("Now: about %s a day" % ", ".join(made))
	if piece.kind == Territory.Plan.BUILDING and Blueprints.has_door(key) and not has_road(id) \
			and (piece.has("work") or piece.has("storage")):
		out.append("No road joined to the road network: carts can't reach it, carrying is slower")
	out.append_array(haulage.describe(id))
	for kind in piece.get("serves", {}):
		var what: String = {"faith": "Church services", "water": "Water", "drink": "Ale"}.get(kind, kind)
		out.append("%s for %d people%s" % [what, piece.serves[kind], " (needs its %s)" % Catalog.JOBS[job].name.to_lower().trim_suffix("s") if job != "" else ""])
	if piece.has("animal"):
		for p in pastures:
			for b in p.barns:
				if b.id == id:
					out.append("%s: %d (the pasture feeds %d)" % [b.animal.capitalize(), int(b.animals), int(b.capacity)])
	# What it costs.
	var cost := {}
	var days := 0.0
	for c in cells:
		var per: Dictionary = Blueprints.CATALOG.get(key, {}).get("cost", Construction.COST.get(piece.get("kind", 0), {}))
		for m in per:
			if m == "days":
				days += per[m]
			else:
				cost[m] = cost.get(m, 0.0) + per[m]
	var parts := PackedStringArray()
	for m in cost:
		parts.append("%d %s" % [cost[m], m])
	if not parts.is_empty():
		out.append("Cost: %s, %d worker-days" % [", ".join(parts), roundi(days)])
	return out


# --- Market --------------------------------------------------------------------------

func merchants_here() -> bool:
	return market_ok and int(estate.day) % Estate.DAYS_PER_SEASON < MERCHANT_DAYS


func buy_price(good: String) -> float:
	return Catalog.GOODS[good].price


func sell_price(good: String) -> float:
	return Catalog.GOODS[good].price * SELL_SHARE


## Buys (amount > 0) or sells (amount < 0) from the merchants; returns what was traded.
func trade(good: String, amount: float) -> float:
	if not merchants_here():
		return 0.0
	var s := estate.stock
	if amount > 0.0:
		amount = minf(amount, minf(estate.silver / buy_price(good), storage_of(good) - s[good]))
		estate.silver -= amount * buy_price(good)
	else:
		amount = -minf(-amount, s[good])
		estate.silver -= amount * sell_price(good)
	s[good] += amount
	return amount


# --- Warnings ------------------------------------------------------------------------

## Problems the lord should know about, each with what to do about it.
func warnings() -> PackedStringArray:
	var out := PackedStringArray()
	var s := estate.stock
	var food_rate := 0.0
	var food := 0.0
	for good in Catalog.GOODS:
		if Catalog.GOODS[good].get("eat", false):
			food_rate += rates[good]
			food += s[good]
	if territory.manor_id() == 0:
		out.append("Choose where to make camp: Blueprint view (Tab) > hammer > Manor > Camp. Time waits until then.")
	elif not territory.has_preset("manor_hall") and estate.stage < 2:
		out.append("Your people are camping: set them to work (woodcutter, forager, a field). The manor hall opens at %d people." % Families.people(int(Progress.NEEDS[2].families)))
	elif not territory.has_preset("manor_hall"):
		out.append("Your people are camping: place the MANOR HALL next (Blueprint view, Tab > hammer > Manor).")
	elif camp_id != 0:
		out.append("Still in camp: it packs up once houses hold everyone (room for %d of %d people) and the stores hold everything." % [
				Families.people(spaces - Families.CAMP_FAMILIES), estate.people()])
	if territory.manor_id() != 0 and unassigned == 0 and estate.families > 0:
		out.append("No free families: nobody is left to build or carry goods. Take a family off a job.")
	if territory.manor_id() != 0 and estate.stage < 3 and no_family_reason() != "":
		out.append("No new families next month: " + no_family_reason() + ".")
	for job in short_of:
		if made_share.get(job, 1.0) < 0.05 and workers.get(job, 0) > 0:
			var how := short_text(job).get_slice(" - ", 1) if short_text(job).contains(" - ") else "buy some from merchants"
			out.append("%s stopped: no %s. %s." % [Catalog.JOBS[job].name, Catalog.good_name(short_of[job]).to_lower(),
					how.left(1).to_upper() + how.substr(1)])
	if s.tools <= 0.0:
		out.append("No tools: everyone works at %d%%. Smiths make tools from iron and timber." % roundi(NO_TOOLS_FACTOR * 100.0))
	elif s.tools < working_people():
		out.append("Not enough tools for everyone (%d for %d workers): smiths make more." % [s.tools, working_people()])
	# Stock targets for winter (Ibrahim's doc: on 1 November), warned from September.
	if estate.month() >= 6 and estate.month() <= 8 and estate.families > 0:
		var wild: bool = workers.get("hunter", 0) + workers.get("forager", 0) + workers.get("fisher", 0) > 0
		var months: int = Families.FOOD_MONTHS_TARGET if wild else Families.FOOD_MONTHS_FARMING_ONLY
		var food_need: float = estate.families * Families.DOC_FOOD * months
		if food < food_need:
			out.append("Not enough food for winter: %d of %d (%d months for %d families)." % [food, food_need, months, estate.families])
		var wood_need: float = estate.families * Families.FUEL_TARGET
		if s.timber < wood_need:
			out.append("Not enough timber to burn this winter: %d of %d." % [s.timber, wood_need])
	if needs.food < 0.99:
		out.append("People are starving. Plant more fields, gardens or pastures, or buy food from merchants.")
	elif food_rate < 0.0 and food / -food_rate < 30.0 and estate.season() != 2:
		out.append("Food runs out in about %d days%s." % [ceili(food / -food_rate),
				"" if estate.season() == 3 else " (the harvest comes in autumn)"])
	elif days_to_harvest() > 0.0 and food + _food_before_harvest() < estate.population() * days_to_harvest():
		out.append("Food may not last until the harvest (%d days away): more farmers, gardens, fishing or hunting." % ceili(days_to_harvest()))
	for kind in ["food", "goods"]:
		var full := false
		for good in Catalog.GOODS:
			full = full or (Catalog.GOODS[good].store == kind and rates[good] > 0.0 and s[good] >= storage[kind] * 0.9)
		if full:
			out.append("%s stores are nearly full. Build a %s." % [kind.capitalize(), "granary" if kind == "food" else "storehouse or stockyard"])
	if estate.season() >= 2 and s.timber < estate.population() * 2.0:
		out.append("Little firewood for winter: people will be cold. Fell more trees.")
	for job in sites:
		if slots[job] > 0 and sites[job].all(func(site): return site.cells.is_empty()):
			out.append("Nothing left near your %s: build a new workplace." % Catalog.JOBS[job].name.to_lower())
	for job in Catalog.JOB_ORDER:
		var places: int = slots[job]
		if estate.jobs[job] > places and job != "builder":
			out.append("%d %s have no place: build more %s." % [estate.jobs[job] - places, Catalog.JOBS[job].name.to_lower(),
					"fields" if job == "farmer" else "barracks" if Catalog.is_soldier(job) else "workplaces"])
	var kits := kits_for()
	for type in ["man_at_arms", "spearman", "archer"]:
		var short: int = mini(estate.jobs[type], soldier_slots) - kits.get(type, 0)
		if short > 0:
			var kit := PackedStringArray()
			for good in Catalog.SOLDIERS[type].kit:
				kit.append(Catalog.good_name(good).to_lower())
			out.append("%d %s wait for their %s: order them on the Orders page (O)." % [short, Catalog.JOBS[type].name.to_lower(), " + ".join(kit)])
	var piling := PackedStringArray()
	for w in workplaces:
		if w.get("workers", 0) > 0 and haulage.is_full(w.id):
			piling.append(territory.piece_name(w.id))
	if workers.farmer > 0 and haulage.is_full(Haulage.FIELDS):
		piling.append("the fields")
	if not piling.is_empty():
		out.append("Goods are piling up at %s: build a cart shed and set carters (Jobs), a store nearer, roads." % ", ".join(piling.slice(0, 3)))
	if not cut_off.is_empty():
		out.append("Nobody can reach: %s. Leave a way to its door (gates, roads)." % ", ".join(PackedStringArray(cut_off.slice(0, 3))))
	for p in pastures:
		for b in p.barns:
			if b.capacity < Catalog.ANIMALS[b.animal].capacity * 0.99:
				out.append("A pasture is too small for its %s: make it bigger." % b.animal)
				break
	var off_road := houses.filter(func(h): return not h.get("road", true))
	if not off_road.is_empty():
		out.append("%d home%s without a road: the people there are unhappy. Draw a road to %s, joined to the other roads." % [off_road.size(),
				"" if off_road.size() == 1 else "s", "it" if off_road.size() == 1 else "them"])
	if estate.population() > homes + 0.5 and territory.manor_id() != 0:  # not while time waits for the camp
		var out_of_home := maxi(estate.families - spaces, 0)
		out.append("%d people without a home: approval falls. Build houses." % Families.people(out_of_home))
	if estate.silver <= 0.0 and military.wages(self) > 0.0:
		out.append("No silver to pay the soldiers: they will leave. Raise taxes or sell goods.")
	if estate.satisfaction < 35.0:
		out.append("People are unhappy (%d%%) and leaving. See the People tab." % roundi(estate.satisfaction))
	return out
