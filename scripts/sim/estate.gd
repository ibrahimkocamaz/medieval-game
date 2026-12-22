class_name Estate
extends RefCounted
## The lord's household and people: the calendar, the population, the stores and the
## order of importance of the jobs. Economy decides who does which job.
## All numbers here are PROPOSED placeholders for experimenting.

const SECONDS_PER_DAY := 12.0  # real seconds per game day at 1x speed
const DAYS_PER_SEASON := 30
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const SPEEDS := [0, 1, 3, 10]  # paused, 1x, 3x, 10x
const ADULT_SHARE := 0.55  # share of people old enough to work or fight
const GOODS := ["food", "timber", "stone", "iron", "tools"]

var day := 0.0  # days since the start
var speed_index := 1
var population := 150.0  # kept as a fraction so slow growth adds up
var stock := {"food": 400.0, "timber": 400.0, "stone": 800.0, "iron": 40.0, "tools": 60.0}
## Jobs in order of importance (Economy.Job values). People fill the top jobs first,
## after food jobs have enough people to feed everyone.
var priority: Array = [
	Economy.Job.FARMER, Economy.Job.FORAGER, Economy.Job.SOLDIER, Economy.Job.BUILDER,
	Economy.Job.WOODCUTTER, Economy.Job.QUARRYMAN, Economy.Job.MINER, Economy.Job.SMITH,
]


func speed() -> int:
	return SPEEDS[speed_index]


func people() -> int:
	return int(population)


func adults() -> int:
	return int(population * ADULT_SHARE)


func move_job(job: int, delta: int) -> void:
	var k := priority.find(job)
	if k < 0:
		return
	var to := clampi(k + delta, 0, priority.size() - 1)
	priority.remove_at(k)
	priority.insert(to, job)


func date_text() -> String:
	var d := int(day)
	var season: String = SEASONS[(d / DAYS_PER_SEASON) % SEASONS.size()]
	var year := d / (DAYS_PER_SEASON * SEASONS.size()) + 1
	return "Day %d of %s, Year %d" % [d % DAYS_PER_SEASON + 1, season, year]


func save_data() -> Dictionary:
	return {"day": day, "population": population, "stock": stock, "priority": priority}


func load_data(data: Dictionary) -> void:
	day = float(data.get("day", 0.0))
	population = float(data.get("population", population))
	var s: Dictionary = data.get("stock", {})
	for key in s:
		stock[key] = float(s[key])
	var saved: Array = data.get("priority", [])
	if saved.size() == priority.size():
		priority = saved.map(func(v): return int(v))
