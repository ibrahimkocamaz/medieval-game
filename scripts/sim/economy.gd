class_name Economy
extends RefCounted
## The estate's working life, organised by TRADE (Ibrahim: distinct farmers, miners,
## woodcutters... not a job pool):
## - every person belongs to a trade; a workplace only takes workers of its trade,
## - labourers build; people with nothing to do in their own trade (labourers first)
##   help in simple jobs (fields, foraging, woodcutting, quarrying) at reduced output,
## - a trade grows by its own families, by training (the lord's order) and by skilled
##   newcomers who come for empty places when there are free homes,
## - in hard times skilled people leave first (they can find work elsewhere), peasants
##   last (tied to the land); idle skilled workers drift away slowly,
## - workers produce goods into the shared stock; everyone eats; tools wear out,
## - woodcutters, quarrymen and miners use up the land around their workplace, nearest
##   squares first (forest -> grass, rock -> quarry floor, iron -> gone),
## - food is kept in the manor and granaries, other goods in the manor and storehouses.
## All numbers are PROPOSED placeholders for experimenting.

enum Job { FARMER, FORAGER, WOODCUTTER, QUARRYMAN, MINER, SMITH, SOLDIER, BUILDER }
enum Trade { PEASANT, WOODSMAN, QUARRYMAN, MINER, SMITH, SOLDIER, LABOURER }
const JOB_NAMES := ["farming", "foraging", "woodcutting", "quarrying", "mining", "smithing", "guarding", "building"]
const TRADE_NAMES := ["Peasants", "Woodsmen", "Quarrymen", "Miners", "Smiths", "Soldiers", "Labourers"]
## The jobs each trade does, in the order they are filled.
const TRADE_JOBS := {
	Trade.PEASANT: [Job.FARMER, Job.FORAGER],
	Trade.WOODSMAN: [Job.WOODCUTTER],
	Trade.QUARRYMAN: [Job.QUARRYMAN],
	Trade.MINER: [Job.MINER],
	Trade.SMITH: [Job.SMITH],
	Trade.SOLDIER: [Job.SOLDIER],
	Trade.LABOURER: [Job.BUILDER],
}
const HELPABLE := [Job.FARMER, Job.FORAGER, Job.WOODCUTTER, Job.QUARRYMAN]  # labourers may help here
const HELPER_FACTOR := 0.6  # how well a labourer does someone else's job
const TRAINING_DAYS := {
	Trade.PEASANT: 3, Trade.WOODSMAN: 5, Trade.QUARRYMAN: 5, Trade.MINER: 10,
	Trade.SMITH: 20, Trade.SOLDIER: 10, Trade.LABOURER: 2,
}
## Who goes first when people leave: skilled people can find work elsewhere, peasants
## are tied to the land.
const LEAVING_ORDER := [Trade.SMITH, Trade.MINER, Trade.QUARRYMAN, Trade.WOODSMAN, Trade.SOLDIER, Trade.LABOURER, Trade.PEASANT]
const SKILLED := [Trade.WOODSMAN, Trade.QUARRYMAN, Trade.MINER, Trade.SMITH]  # come as newcomers, drift away when idle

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
const NO_TOOLS_FACTOR := 0.75  # how well people work without tools
const GROWTH_PER_DAY := 0.004  # families, with food and free homes
const STARVING_PER_DAY := 0.02  # share lost per day when there is no food at all
const LEAVING_PER_DAY := 0.01  # share of homeless people leaving per day
const IDLE_LEAVING_PER_DAY := 0.005  # share of idle skilled workers moving away per day
const ARRIVALS_PER_PLACE := 0.05  # skilled newcomers per empty place per day
const BASE_HOMES := 150  # the old village around the manor
const BASE_FOOD_STORAGE := 500.0  # food the manor's cellars hold
const FOOD_PER_GRANARY := 1500.0
const BASE_STORAGE := 1000.0  # each other good, in the manor's stores
const STORAGE_PER_STOREHOUSE := 1000.0
const RESERVE_TIMBER := 10.0  # per forest square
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
}
const HOMES := {"cottage": 6, "house": 10, "longhouse": 16, "hall": 8}
const STOREHOUSES := ["storehouse"]
const GRANARIES := ["granary"]

var territory: Territory
var estate: Estate
var slots := {}  # job -> places available
var efficiency := {}  # job -> 0..1, from forest / rock / iron near its workplaces
var workers := {}  # job -> workers of the job's own trade
var helpers := {}  # job -> labourers helping out
var idle := {}  # trade -> workers with nothing to do
var homes := BASE_HOMES
var storage := BASE_STORAGE  # each good except food
var food_storage := BASE_FOOD_STORAGE
var sites := {}  # job -> [{"share": weight, "cells": squares with something to take, nearest first}]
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
		helpers[job] = 0
	for trade in Trade.values():
		idle[trade] = 0
	for good in Estate.GOODS:
		rates[good] = 0.0


func storage_of(good: String) -> float:
	return food_storage if good == "food" else storage


func tools_factor() -> float:
	return 1.0 if estate.stock.tools > 0.0 else NO_TOOLS_FACTOR


## Places in all the workplaces of a trade.
func places_of(trade: int) -> int:
	var n := 0
	for job in TRADE_JOBS[trade]:
		n += slots[job]
	return n


func working_of(trade: int) -> int:
	var n := 0
	for job in TRADE_JOBS[trade]:
		n += workers[job]
	return n


## How good a spot is for a workplace that needs forest, rock or iron nearby (0..1).
func site_quality(needs: String, centre: Vector2i) -> float:
	if needs == "":
		return 1.0
	var t := territory
	var found := 0
	for y in range(centre.y - NEARBY, centre.y + NEARBY + 1):
		for x in range(centre.x - NEARBY, centre.x + NEARBY + 1):
			var c := Vector2i(x, y)
			if not t.in_bounds(c):
				continue
			var i := t.cell_index(c)
			if t.has_resource(i, needs):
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
	var granaries := 0
	sites.clear()
	for job in DEPLETES:
		sites[job] = []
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
		if preset in GRANARIES:
			granaries += 1
		if WORKPLACES.has(preset):
			var w: Dictionary = WORKPLACES[preset]
			var cells: Array = pieces[id].cells
			slots[w.job] += w.slots
			if w.get("needs", "") != "":  # only forest / rock / iron workplaces depend on their spot
				var centre: Vector2i = cells[cells.size() / 2]
				var q := site_quality(w.needs, centre)
				quality[w.job] = quality.get(w.job, 0.0) + q * w.slots
				if DEPLETES.has(w.job):
					sites[w.job].append({"share": q * w.slots, "cells": _cells_to_take(w.needs, centre)})
	for job in quality:
		efficiency[job] = quality[job] / slots[job]
	storage = BASE_STORAGE + storehouses * STORAGE_PER_STOREHOUSE
	food_storage = BASE_FOOD_STORAGE + granaries * FOOD_PER_GRANARY
	_dirty = false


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


## Puts each trade to work at its own workplaces; labourers build, then help out.
func assign(builder_demand: int) -> void:
	if _dirty:
		recount()
	slots[Job.BUILDER] = builder_demand
	for job in Job.values():
		workers[job] = 0
		helpers[job] = 0
	for trade in Trade.values():
		var free := estate.workers_of(trade)
		for job in TRADE_JOBS[trade]:
			var n := mini(slots[job], free)
			workers[job] = n
			free -= n
		idle[trade] = free
	# Whoever has nothing to do in their own trade helps out (labourers first, never soldiers).
	for trade in [Trade.LABOURER, Trade.PEASANT, Trade.WOODSMAN, Trade.QUARRYMAN, Trade.MINER, Trade.SMITH]:
		var spare: int = idle[trade]
		for job in HELPABLE:
			if job in TRADE_JOBS[trade]:
				continue
			var n := mini(slots[job] - workers[job] - helpers[job], spare)
			helpers[job] += n
			spare -= n
		idle[trade] = spare


func working_people() -> int:
	var n := 0
	for job in workers:
		if job != Job.SOLDIER:
			n += workers[job] + helpers[job]
	return n


## Workers doing a job, counting helpers at their reduced output.
func effective(job: int) -> float:
	return workers[job] + helpers[job] * HELPER_FACTOR


## One step of time: train, produce, eat, wear out tools, grow or shrink.
func tick(dt_days: float, builder_demand: int) -> void:
	estate.advance_training(dt_days)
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
			var made: float = effective(job) * OUTPUT[job][good] * efficiency[job] * tf
			if DEPLETES.has(job):
				if s[good] >= storage_of(good):
					made = 0.0  # stores full: leave the land as it is rather than waste it
				else:
					made = _take_from_land(job, made * dt_days) / dt_days  # only what the land still holds
			change[good] += made
	# Smiths turn iron and timber into tools, as far as the stores allow.
	var tools: float = effective(Job.SMITH) * OUTPUT[Job.SMITH].tools * tf
	for good in TOOL_INPUT:
		tools = minf(tools, (s[good] / dt_days + change[good]) / TOOL_INPUT[good])
	tools = maxf(tools, 0.0)
	change.tools += tools
	for good in TOOL_INPUT:
		change[good] -= tools * TOOL_INPUT[good]
	var pop := estate.population()
	change.food -= pop * FOOD_PER_PERSON
	change.tools -= working_people() * TOOL_WEAR
	for good in Estate.GOODS:
		rates[good] = change[good]
		s[good] = clampf(s[good] + change[good] * dt_days, 0.0, storage_of(good))
	_people(dt_days, change.food)


func _people(dt_days: float, food_change: float) -> void:
	var trades := estate.trades
	var pop := estate.population()
	var share := Estate.ADULT_SHARE
	if estate.stock.food <= 0.0 and food_change < 0.0:
		# Famine: skilled people leave first, peasants last.
		var shortage := clampf(-food_change / maxf(pop * FOOD_PER_PERSON, 1.0), 0.0, 1.0)
		_remove(pop * STARVING_PER_DAY * shortage * dt_days)
	elif pop < homes:
		# Families grow, each in its own trade.
		var room := homes - pop
		var grow := minf(pop * GROWTH_PER_DAY * dt_days, room)
		for trade in trades:
			trades[trade] += grow * trades[trade] / maxf(pop, 1.0)
		room -= grow
		# Skilled newcomers come for empty places, if there are homes for them.
		for trade in SKILLED:
			var empty := places_of(trade) - estate.workers_of(trade) - estate.training_into(trade)
			if empty > 0 and room > 0.0:
				var arrive := minf(empty * ARRIVALS_PER_PLACE * dt_days / share, room)
				trades[trade] += arrive
				room -= arrive
	if estate.population() > homes:
		_remove((estate.population() - homes) * LEAVING_PER_DAY * dt_days)
	# Idle skilled workers drift away to find work elsewhere.
	for trade in SKILLED:
		if idle[trade] > 0:
			trades[trade] = maxf(trades[trade] - idle[trade] * IDLE_LEAVING_PER_DAY * dt_days / share, 0.0)


## Takes `amount` people away: those without work first, then by LEAVING_ORDER.
func _remove(amount: float) -> void:
	var trades := estate.trades
	var share := Estate.ADULT_SHARE
	for pass_idle in [true, false]:
		for trade in LEAVING_ORDER:
			if amount <= 0.0:
				return
			var can: float = (idle[trade] / share) if pass_idle else trades[trade]
			var take := minf(minf(can, trades[trade]), amount)
			trades[trade] -= take
			amount -= take
			if pass_idle:
				idle[trade] = maxi(idle[trade] - int(take * share), 0)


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
		var fields_full: bool = workers[Job.FARMER] + helpers[Job.FARMER] >= slots[Job.FARMER]
		var advice := "Plant more fields." if fields_full else "Not enough peasants to work the fields: train more."
		if s.food <= 0.0:
			out.append("People are starving: %d food short each day. %s" % [ceili(-food_rate), advice])
		elif s.food / -food_rate < 30.0:
			out.append("Food runs out in about %d days. %s" % [ceili(s.food / -food_rate), advice])
	for trade in SKILLED:
		var name: String = TRADE_NAMES[trade].to_lower()
		if places_of(trade) > 0 and estate.workers_of(trade) == 0 and estate.training_into(trade) == 0:
			out.append("No %s for their workplace: train some, or wait for newcomers." % name)
		elif idle[trade] >= 3:
			out.append("%d %s have no work and will drift away. Build them a workplace." % [idle[trade], name])
	if food_rate > 0.0 and s.food >= food_storage - 0.5:
		out.append("Food stores are full: extra food is wasted. Build a granary.")
	for good in ["timber", "stone", "iron"]:
		if s[good] >= storage - 0.5:
			out.append("%s stores are full: work stops. Build a storehouse." % good.capitalize())
	for job in DEPLETES:
		if slots[job] > 0 and efficiency[job] < 0.05:
			var what: String = {"forest": "forest", "rock": "rock", "iron": "iron"}[DEPLETES[job]]
			out.append("No %s left near your %s: build a new one where there is %s." % [what, JOB_NAMES[job] + " site", what])
	if estate.population() > homes + 0.5:
		out.append("Not enough homes: people are leaving. Build houses.")
	return out
