class_name Economy
extends RefCounted
## The estate's working life (Ibrahim: one villager pool; the lord chooses how many
## people do each job):
## - workplaces (fields and ready-made pieces) create job places,
## - the lord sets a number for each job; as many as there are places and adults work it,
##   filled in the order of JOB_ORDER; the rest are unassigned (household work),
## - workers produce goods into the shared stock; everyone eats; tools wear out,
## - woodcutters, quarrymen and miners use up the land around their workplace, nearest
##   squares first (forest -> grass, rock -> quarry floor, iron -> gone),
## - animals live in barns and graze the fenced pasture around them; herders tend them,
## - food is kept in the manor and granaries, other goods in the manor and storehouses,
## - the population grows with food and free homes, and shrinks when people starve
##   or have no home.
## All numbers are PROPOSED placeholders for experimenting.

enum Job { FARMER, FORAGER, WOODCUTTER, QUARRYMAN, MINER, SMITH, SOLDIER, BUILDER, HERDER }  # saved by number: add new jobs at the end
const JOB_NAMES := ["Farmers", "Foragers", "Woodcutters", "Quarrymen", "Miners", "Smiths", "Soldiers", "Builders", "Herders"]
const JOB_ORDER := [Job.FARMER, Job.HERDER, Job.FORAGER, Job.WOODCUTTER, Job.QUARRYMAN, Job.MINER, Job.SMITH, Job.SOLDIER, Job.BUILDER]

const FOOD_PER_PERSON := 1.0  # eaten per person per day
const FIELD_SQUARES_PER_FARMER := 8
const OUTPUT := {  # per worker per day, at full efficiency and with tools
	Job.FARMER: {"food": 3.0},
	Job.FORAGER: {"food": 1.8},
	Job.WOODCUTTER: {"timber": 1.2},
	Job.QUARRYMAN: {"stone": 1.5},
	Job.MINER: {"iron": 0.6},
	Job.SMITH: {"tools": 1.0},
}
## Animals per barn when the pasture is big enough ("squares" of grazing each), and what
## each herder gets per day from a full barn.
const ANIMALS := {
	"sheep": {"capacity": 12, "squares": 2, "output": {"wool": 1.5}},
	"cattle": {"capacity": 6, "squares": 4, "output": {"food": 2.5, "leather": 0.4}},
	"pigs": {"capacity": 10, "squares": 2, "output": {"food": 3.0}},
}
const HERDERS_PER_BARN := 2
const MIN_PASTURE := 6  # smallest pasture rectangle, squares per side (the barn stands inside it)
const TOOL_INPUT := {"iron": 0.5, "timber": 0.3}  # used for each tool made
const TOOL_WEAR := 0.01  # tools used up per working person per day
const NO_TOOLS_FACTOR := 0.75  # how well people work without tools
const GROWTH_PER_DAY := 0.004  # with food and free homes
const STARVING_PER_DAY := 0.02  # share lost per day when there is no food at all
const LEAVING_PER_DAY := 0.01  # share of homeless people leaving per day
const BASE_HOMES := 150  # the old village around the manor
const BASE_FOOD_STORAGE := 500.0  # food the manor's cellars hold
const FOOD_PER_GRANARY := 1500.0
const BASE_STORAGE := 1000.0  # each other good, in the manor's stores
const STORAGE_PER_STOREHOUSE := 1000.0
const RESERVE_TIMBER := 4.0  # per forest square (about one tree), so felling shows
const RESERVE_STONE := 40.0  # per rock square
const RESERVE_IRON := 15.0  # per iron square
## Jobs that use up the land, and what they take.
const DEPLETES := {Job.WOODCUTTER: "forest", Job.QUARRYMAN: "rock", Job.MINER: "iron"}
const MANOR_SOLDIERS := 10  # the lord's household guard
const NEARBY := 12  # squares searched around a workplace for forest, rock or iron
const FOREST_FOR_FULL := 120  # forest squares nearby for full efficiency
const ROCK_FOR_FULL := 30
const IRON_FOR_FULL := 20

## What each ready-made piece (Blueprints key) offers.
const WORKPLACES := {
	"forager_hut": {"job": Job.FORAGER, "slots": 3, "needs": "forest"},
	"woodcutter": {"job": Job.WOODCUTTER, "slots": 4, "needs": "forest"},
	"quarry": {"job": Job.QUARRYMAN, "slots": 6, "needs": "rock"},
	"mine": {"job": Job.MINER, "slots": 4, "needs": "iron"},
	"workshop": {"job": Job.SMITH, "slots": 3},
	"barracks": {"job": Job.SOLDIER, "slots": 20},
	"sheepfold": {"job": Job.HERDER, "slots": HERDERS_PER_BARN},
	"cowshed": {"job": Job.HERDER, "slots": HERDERS_PER_BARN},
	"pigsty": {"job": Job.HERDER, "slots": HERDERS_PER_BARN},
}
const HOMES := {"cottage": 6, "house": 10, "longhouse": 16, "hall": 8}
const STOREHOUSES := ["storehouse"]
const GRANARIES := ["granary"]

var territory: Territory
var estate: Estate
var slots := {}  # job -> places available
var efficiency := {}  # job -> 0..1, from forest / rock / iron near its workplaces
var workers := {}  # job -> villagers actually working it
var unassigned := 0  # adults the lord hasn't given a job (or whose job has no place)
var homes := BASE_HOMES
var storage := BASE_STORAGE  # each good except food
var food_storage := BASE_FOOD_STORAGE
var sites := {}  # job -> [{"share", "centre": square, "cells": squares with something to take, nearest first}]
## Where things are, for the villagers walking about (VillagerView):
var workplaces: Array = []  # [{"job", "slots", "centre": square}] for every finished workplace
var field_cells: Array = []  # every built field square
var home_cells: Array = []  # the middle square of every home, plus the manor door for the old village
## Every finished pasture: {"cells": squares, "barns": [{"id", "animal", "centre", "animals", "fill"}]}.
## fill = share of the barn's animals the grass can feed (0..1).
var pastures: Array = []
var rates := {}  # good -> change per day, for the HUD
var _dirty := true


func _init(t: Territory, e: Estate) -> void:
	territory = t
	estate = e
	t.plans_changed.connect(func(): _dirty = true)
	t.land_changed.connect(func(_cells): _dirty = true)
	for job in Job.values():
		slots[job] = 0
		efficiency[job] = 1.0
		workers[job] = 0
	for good in Estate.GOODS:
		rates[good] = 0.0


func storage_of(good: String) -> float:
	return food_storage if good == "food" else storage


func tools_factor() -> float:
	return 1.0 if estate.stock.tools > 0.0 else NO_TOOLS_FACTOR


## How good a spot is for a workplace that needs forest, rock or iron nearby (0..1).
func site_quality(needs: String, centre: Vector2i) -> float:
	if needs == "":
		return 1.0
	var t := territory
	var found := 0
	for y in range(centre.y - NEARBY, centre.y + NEARBY + 1):
		for x in range(centre.x - NEARBY, centre.x + NEARBY + 1):
			var c := Vector2i(x, y)
			if t.in_bounds(c) and t.has_resource(t.cell_index(c), needs):
				found += 1
	var full: int = {"forest": FOREST_FOR_FULL, "rock": ROCK_FOR_FULL, "iron": IRON_FOR_FULL}[needs]
	return clampf(float(found) / full, 0.0, 1.0)


func recount_if_needed() -> void:
	if _dirty:
		recount()


## Re-reads what has been built: job places, homes and storage.
func recount() -> void:
	var t := territory
	for job in Job.values():
		slots[job] = 0
		efficiency[job] = 1.0
	slots[Job.SOLDIER] = MANOR_SOLDIERS
	homes = BASE_HOMES
	var storehouses := 0
	var granaries := 0
	sites.clear()
	for job in DEPLETES:
		sites[job] = []
	var field_squares := 0
	var pieces := {}  # piece id -> {"cells", "built"}
	workplaces.clear()
	field_cells.clear()
	home_cells.clear()
	home_cells.append(Vector2i(t.manor_rect.get_center().x, t.manor_rect.end.y))
	for i in t.plans.size():
		var p := t.plans[i]
		if p == Territory.Plan.FIELD and t.is_built(i):
			field_squares += 1
			field_cells.append(t.cell_of(i))
		elif p in Territory.PIECE_PLANS:
			var id := t.building_of(i)
			if not pieces.has(id):
				pieces[id] = {"cells": [], "built": true}
			pieces[id].cells.append(t.cell_of(i))
			pieces[id].built = pieces[id].built and t.is_built(i)
	slots[Job.FARMER] = field_squares / FIELD_SQUARES_PER_FARMER
	var quality := {}
	for id in pieces:
		if not pieces[id].built or not t.pieces.has(id):
			continue
		var preset: String = t.pieces[id].preset
		homes += HOMES.get(preset, 0)
		var middle: Vector2i = pieces[id].cells[pieces[id].cells.size() / 2]
		if HOMES.has(preset):
			home_cells.append(middle)
		if preset in STOREHOUSES:
			storehouses += 1
		if preset in GRANARIES:
			granaries += 1
		if WORKPLACES.has(preset):
			var w: Dictionary = WORKPLACES[preset]
			var cells: Array = pieces[id].cells
			slots[w.job] += w.slots
			workplaces.append({"job": w.job, "slots": w.slots, "centre": middle})
			if w.get("needs", "") != "":  # only forest / rock / iron workplaces depend on their spot
				var centre: Vector2i = cells[cells.size() / 2]
				var q := site_quality(w.needs, centre)
				quality[w.job] = quality.get(w.job, 0.0) + q * w.slots
				if DEPLETES.has(w.job):
					sites[w.job].append({"share": q * w.slots, "centre": centre, "cells": _cells_to_take(w.needs, centre)})
	_count_pastures(pieces)
	for job in quality:
		efficiency[job] = quality[job] / slots[job]
	storage = BASE_STORAGE + storehouses * STORAGE_PER_STOREHOUSE
	food_storage = BASE_FOOD_STORAGE + granaries * FOOD_PER_GRANARY
	_dirty = false


## The animals in each finished barn: as many as its pasture's grass can feed.
## Barns along one (merged) pasture share its squares.
func _count_pastures(pieces: Dictionary) -> void:
	var t := territory
	pastures.clear()
	var fill_sum := 0.0
	var barn_count := 0
	for p in t.pastures(true):
		var barns := []
		var need := 0.0
		for id in p.barns:
			if not pieces.has(id) or not pieces[id].built:
				continue
			var animal: String = Blueprints.CATALOG[t.pieces[id].preset].animal
			var cells: Array = pieces[id].cells
			barns.append({"id": id, "animal": animal, "centre": cells[cells.size() / 2], "animals": 0, "fill": 0.0})
			need += ANIMALS[animal].capacity * ANIMALS[animal].squares
		var fill := minf(1.0, p.cells.size() / need) if need > 0.0 else 0.0
		for b in barns:
			b.fill = fill
			b.animals = int(ANIMALS[b.animal].capacity * fill)
			fill_sum += fill
			barn_count += 1
		pastures.append({"cells": p.cells, "barns": barns})
	if barn_count > 0:
		efficiency[Job.HERDER] = fill_sum / barn_count
	# Herders walk the pasture of their own barn.
	for w in workplaces:
		if w.job != Job.HERDER:
			continue
		w["cells"] = []
		for p in pastures:
			for b in p.barns:
				if b.centre == w.centre:
					w.cells = p.cells


func animal_count() -> int:
	var n := 0
	for p in pastures:
		for b in p.barns:
			n += b.animals
	return n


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
func _take_from_land(job: int, amount: float) -> float:
	var kind: String = DEPLETES[job]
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
## are places and adults, in JOB_ORDER.
func assign(builder_demand: int) -> void:
	if _dirty:
		recount()
	slots[Job.BUILDER] = builder_demand
	var free := estate.adults()
	for job in JOB_ORDER:
		var n := mini(mini(estate.jobs[job], slots[job]), free)
		workers[job] = n
		free -= n
	unassigned = free


func working_people() -> int:
	var n := 0
	for job in workers:
		if job != Job.SOLDIER:
			n += workers[job]
	return n


## One step of time: produce, eat, wear out tools, grow or shrink.
func tick(dt_days: float, builder_demand: int) -> void:
	assign(builder_demand)
	var s := estate.stock
	var change := {}
	for good in Estate.GOODS:
		change[good] = 0.0
	var tf := tools_factor()
	for job in OUTPUT:
		if job == Job.SMITH:
			continue
		for good in OUTPUT[job]:
			var made: float = workers[job] * OUTPUT[job][good] * efficiency[job] * tf
			if DEPLETES.has(job):
				if s[good] >= storage_of(good):
					made = 0.0  # stores full: leave the land as it is rather than waste it
				else:
					made = _take_from_land(job, made * dt_days) / dt_days  # only what the land still holds
			change[good] += made
	# Herders share out over the barns by places; a barn gives as much as its animals.
	if slots[Job.HERDER] > 0:
		var herders: float = float(workers[Job.HERDER]) * HERDERS_PER_BARN / slots[Job.HERDER]
		for p in pastures:
			for b in p.barns:
				for good in ANIMALS[b.animal].output:
					change[good] += herders * ANIMALS[b.animal].output[good] * b.fill * tf
	# Smiths turn iron and timber into tools, as far as the stores allow.
	var tools: float = workers[Job.SMITH] * OUTPUT[Job.SMITH].tools * tf
	for good in TOOL_INPUT:
		tools = minf(tools, (s[good] / dt_days + change[good]) / TOOL_INPUT[good])
	tools = maxf(tools, 0.0)
	change.tools += tools
	for good in TOOL_INPUT:
		change[good] -= tools * TOOL_INPUT[good]
	change.food -= estate.population * FOOD_PER_PERSON
	change.tools -= working_people() * TOOL_WEAR
	for good in Estate.GOODS:
		rates[good] = change[good]
		s[good] = clampf(s[good] + change[good] * dt_days, 0.0, storage_of(good))

	# Population.
	var pop := estate.population
	if s.food <= 0.0 and change.food < 0.0:
		var shortage := clampf(-change.food / maxf(pop * FOOD_PER_PERSON, 1.0), 0.0, 1.0)
		pop -= pop * STARVING_PER_DAY * shortage * dt_days
	elif pop < homes:
		pop = minf(pop + pop * GROWTH_PER_DAY * dt_days, float(homes))
	if pop > homes:
		pop -= (pop - homes) * LEAVING_PER_DAY * dt_days
	estate.population = maxf(pop, 0.0)


## Problems the lord should know about, each with what to do about it.
func warnings() -> PackedStringArray:
	var out := PackedStringArray()
	var s := estate.stock
	var food_rate: float = rates.food
	if s.tools <= 0.0:
		out.append("No tools: everyone works at %d%%. Smiths in a workshop make tools from iron and timber." % roundi(NO_TOOLS_FACTOR * 100.0))
	elif rates.tools < 0.0 and s.tools / -rates.tools < 30.0:
		out.append("Tools will run out in about %d days. Put smiths to work in a workshop." % ceili(s.tools / -rates.tools))
	if food_rate < 0.0:
		var fields_full: bool = workers[Job.FARMER] >= slots[Job.FARMER]
		var advice := "Plant more fields." if fields_full else "Put more villagers to farming."
		if s.food <= 0.0:
			out.append("People are starving: %d food short each day. %s" % [ceili(-food_rate), advice])
		elif s.food / -food_rate < 30.0:
			out.append("Food runs out in about %d days. %s" % [ceili(s.food / -food_rate), advice])
	if food_rate > 0.0 and s.food >= food_storage - 0.5:
		out.append("Food stores are full: extra food is wasted. Build a granary.")
	for good in ["timber", "stone", "iron"]:
		if s[good] >= storage - 0.5:
			out.append("%s stores are full: work stops. Build a storehouse." % good.capitalize())
	for job in DEPLETES:
		if slots[job] > 0 and efficiency[job] < 0.05:
			var what: String = DEPLETES[job]
			out.append("No %s left near your %s: build a new workplace where there is %s." % [what, JOB_NAMES[job].to_lower(), what])
	for job in JOB_ORDER:
		if estate.jobs[job] > slots[job] and job != Job.BUILDER:
			out.append("%d %s have no place to work: build more %s." % [estate.jobs[job] - slots[job], JOB_NAMES[job].to_lower(),
					"fields" if job == Job.FARMER else "workplaces"])
	for p in pastures:
		for b in p.barns:
			if b.fill < 0.99:
				out.append("A pasture is too small for its animals (%d of %d %s). Make it bigger." % [
						b.animals, ANIMALS[b.animal].capacity, b.animal])
				break
	if estate.population > homes + 0.5:
		out.append("Not enough homes: people are leaving. Build houses.")
	return out
