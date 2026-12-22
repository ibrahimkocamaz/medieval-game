class_name Economy
extends RefCounted
## The estate's working life:
## - workplaces (fields and ready-made pieces) create job places,
## - people fill them: first enough food jobs to feed everyone, then the rest of the
##   lord's priority list in order; whoever is left does other (household) work,
## - workers produce goods into the shared stock; everyone eats; tools wear out,
## - the population grows with food and free homes, and shrinks when people starve.
## All numbers are PROPOSED placeholders for experimenting.

enum Job { FARMER, FORAGER, WOODCUTTER, QUARRYMAN, MINER, SMITH, SOLDIER, BUILDER }
const JOB_NAMES := ["Farmers", "Foragers", "Woodcutters", "Quarrymen", "Miners", "Smiths", "Soldiers", "Builders"]
const FOOD_JOBS := [Job.FARMER, Job.FORAGER]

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
const TOOL_INPUT := {"iron": 0.5, "timber": 0.3}  # used for each tool made
const TOOL_WEAR := 0.01  # tools used up per working person per day
const NO_TOOLS_FACTOR := 0.75  # how well people work without tools (0.6 made feeding everyone impossible)
const GROWTH_PER_DAY := 0.004  # with food and free homes
const STARVING_PER_DAY := 0.02  # share lost per day when there is no food at all
const LEAVING_PER_DAY := 0.01  # share of homeless people leaving per day
const BASE_HOMES := 150  # the old village around the manor
const BASE_STORAGE := 1000.0  # per good, in the manor's stores
const STORAGE_PER_STOREHOUSE := 1000.0
const MANOR_SOLDIERS := 10  # the lord's household guard
const NEARBY := 12  # squares searched around a workplace for forest or rock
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
}
const HOMES := {"cottage": 6, "house": 10, "longhouse": 16, "hall": 8}
const STOREHOUSES := ["storehouse"]

var territory: Territory
var estate: Estate
var slots := {}  # job -> places available
var efficiency := {}  # job -> 0..1, from forest / rock near its workplaces
var workers := {}  # job -> people doing it
var other_work := 0
var homes := BASE_HOMES
var storage := BASE_STORAGE
var rates := {}  # good -> change per day, for the HUD
var _dirty := true


func _init(t: Territory, e: Estate) -> void:
	territory = t
	estate = e
	t.plans_changed.connect(func(): _dirty = true)
	for job in Job.values():
		slots[job] = 0
		efficiency[job] = 1.0
		workers[job] = 0
	for good in Estate.GOODS:
		rates[good] = 0.0


func tools_factor() -> float:
	return 1.0 if estate.stock.tools > 0.0 else NO_TOOLS_FACTOR


## How good a spot is for a workplace that needs forest or rock nearby (0..1).
func site_quality(needs: String, centre: Vector2i) -> float:
	if needs == "":
		return 1.0
	var t := territory
	var want := Territory.Ground.FOREST if needs == "forest" else Territory.Ground.ROCK
	var found := 0
	for y in range(centre.y - NEARBY, centre.y + NEARBY + 1):
		for x in range(centre.x - NEARBY, centre.x + NEARBY + 1):
			var c := Vector2i(x, y)
			if not t.in_bounds(c):
				continue
			var i := t.cell_index(c)
			if needs == "iron":
				found += int(t.deposits[i] == Territory.Deposit.IRON)
			elif t.ground[i] == want:
				found += 1
	var full: int = {"forest": FOREST_FOR_FULL, "rock": ROCK_FOR_FULL, "iron": IRON_FOR_FULL}[needs]
	return clampf(float(found) / full, 0.0, 1.0)


## Re-reads what has been built: job places, homes and storage.
func recount() -> void:
	var t := territory
	for job in Job.values():
		slots[job] = 0
		efficiency[job] = 1.0
	slots[Job.SOLDIER] = MANOR_SOLDIERS
	homes = BASE_HOMES
	var storehouses := 0
	var field_squares := 0
	var pieces := {}  # piece id -> {"cells", "built"}
	for i in t.plans.size():
		var p := t.plans[i]
		if p == Territory.Plan.FIELD and t.is_built(i):
			field_squares += 1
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
		if preset in STOREHOUSES:
			storehouses += 1
		if WORKPLACES.has(preset):
			var w: Dictionary = WORKPLACES[preset]
			var cells: Array = pieces[id].cells
			slots[w.job] += w.slots
			if w.get("needs", "") != "":  # only forest / rock workplaces depend on their spot
				var q := site_quality(w.needs, cells[cells.size() / 2])
				quality[w.job] = quality.get(w.job, 0.0) + q * w.slots
	for job in quality:
		efficiency[job] = quality[job] / slots[job]
	storage = BASE_STORAGE + storehouses * STORAGE_PER_STOREHOUSE
	_dirty = false


## Hands out the jobs: enough food jobs to feed everyone, then the priority list.
func assign(builder_demand: int) -> void:
	if _dirty:
		recount()
	slots[Job.BUILDER] = builder_demand
	for job in Job.values():
		workers[job] = 0
	var free := estate.adults()
	var needed := estate.population * FOOD_PER_PERSON
	var food := 0.0
	for job in estate.priority:
		if not job in FOOD_JOBS:
			continue
		var each: float = OUTPUT[job].food * efficiency[job] * tools_factor()
		if each <= 0.0 or food >= needed:
			continue
		var n := mini(mini(slots[job], ceili((needed - food) / each)), free)
		workers[job] += n
		free -= n
		food += n * each
	for job in estate.priority:
		var n := mini(slots[job] - workers[job], free)
		if n > 0:
			workers[job] += n
			free -= n
	other_work = free


## Problems the lord should know about, each with what to do about it.
func warnings() -> PackedStringArray:
	var out := PackedStringArray()
	var s := estate.stock
	var food_rate: float = rates.food
	if s.tools <= 0.0:
		out.append("No tools: everyone works at %d%%. Smiths in a workshop make tools from iron and timber." % roundi(NO_TOOLS_FACTOR * 100.0))
	elif rates.tools < 0.0 and s.tools / -rates.tools < 30.0:
		out.append("Tools will run out in about %d days. Smiths in a workshop make more." % ceili(s.tools / -rates.tools))
	if food_rate < 0.0:
		var food_full := true  # every food place taken?
		for job in FOOD_JOBS:
			food_full = food_full and workers[job] >= slots[job]
		var advice := "Plant more fields." if food_full else "Not enough adults to work the fields."
		if s.food <= 0.0:
			out.append("People are starving: %d food short each day. %s" % [ceili(-food_rate), advice])
		elif s.food / -food_rate < 30.0:
			out.append("Food runs out in about %d days. %s" % [ceili(s.food / -food_rate), advice])
	if estate.population > homes + 0.5:
		out.append("Not enough homes: people are leaving. Build houses.")
	return out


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
		for good in OUTPUT[job]:
			if job == Job.SMITH:
				continue
			change[good] += workers[job] * OUTPUT[job][good] * efficiency[job] * tf
	# Smiths turn iron and timber into tools, as far as the stores allow.
	var tools: float = workers[Job.SMITH] * OUTPUT[Job.SMITH].tools * tf
	for good in TOOL_INPUT:
		var per: float = TOOL_INPUT[good]
		tools = minf(tools, (s[good] / dt_days + change[good]) / per)
	tools = maxf(tools, 0.0)
	change.tools += tools
	for good in TOOL_INPUT:
		change[good] -= tools * TOOL_INPUT[good]
	change.food -= estate.population * FOOD_PER_PERSON
	change.tools -= working_people() * TOOL_WEAR
	for good in Estate.GOODS:
		rates[good] = change[good]
		s[good] = clampf(s[good] + change[good] * dt_days, 0.0, storage)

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
