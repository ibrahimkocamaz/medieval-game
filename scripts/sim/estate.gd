class_name Estate
extends RefCounted
## The lord's household and people: the calendar, the population and the stores.
## All numbers here are PROPOSED placeholders for experimenting.
##
## How the people are split (nobody is ever idle):
##   adults   = population x ADULT_SHARE
##   farmers  = population / PEOPLE_FED_PER_FARMER   (everyone must be fed, soldiers too)
##   soldiers = chosen by the lord
##   builders = adults - farmers - soldiers           (when there is nothing to build,
##                                                      they do other work instead)

const SECONDS_PER_DAY := 12.0  # real seconds per game day at 1x speed
const DAYS_PER_SEASON := 30
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const SPEEDS := [0, 1, 3, 10]  # paused, 1x, 3x, 10x
const ADULT_SHARE := 0.55  # share of people old enough to work or fight
const PEOPLE_FED_PER_FARMER := 3.0  # one adult working the land feeds this many people

var day := 0.0  # days since the start
var speed_index := 1
var population := 150
var soldiers := 10
var stock := {"stone": 2500.0, "timber": 400.0}


func speed() -> int:
	return SPEEDS[speed_index]


func adults() -> int:
	return roundi(population * ADULT_SHARE)


func farmers() -> int:
	return ceili(population / PEOPLE_FED_PER_FARMER)


func max_soldiers() -> int:
	return maxi(0, adults() - farmers())


## People free to build after the fields are worked and the soldiers are counted.
func builders() -> int:
	return maxi(0, adults() - farmers() - soldiers)


func set_soldiers(n: int) -> void:
	soldiers = clampi(n, 0, max_soldiers())


func date_text() -> String:
	var d := int(day)
	var season: String = SEASONS[(d / DAYS_PER_SEASON) % SEASONS.size()]
	var year := d / (DAYS_PER_SEASON * SEASONS.size()) + 1
	return "Day %d of %s, Year %d" % [d % DAYS_PER_SEASON + 1, season, year]


func save_data() -> Dictionary:
	return {"day": day, "population": population, "soldiers": soldiers, "stock": stock}


func load_data(data: Dictionary) -> void:
	day = float(data.get("day", 0.0))
	population = int(data.get("population", population))
	set_soldiers(int(data.get("soldiers", soldiers)))
	var s: Dictionary = data.get("stock", {})
	for key in s:
		stock[key] = float(s[key])
