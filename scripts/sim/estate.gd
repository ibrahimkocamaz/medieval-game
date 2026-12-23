class_name Estate
extends RefCounted
## The lord's household and people: the calendar, the villagers, how many of them the
## lord has put in each job, and the stores. Economy does the work.
## All numbers here are PROPOSED placeholders for experimenting.

const SECONDS_PER_DAY := 12.0  # real seconds per game day at 1x speed
const DAYS_PER_SEASON := 30
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const SPEEDS := [0, 1, 3, 10]  # paused, 1x, 3x, 10x
const ADULT_SHARE := 0.55  # share of people old enough to work or fight
const GOODS := ["food", "timber", "stone", "iron", "tools", "wool", "leather"]
## Who works where at the start (82 adults): only the village fields and the manor's
## guard have places yet; everyone else waits for the lord to build and assign.
const START_JOBS := {
	Economy.Job.FARMER: 55, Economy.Job.FORAGER: 0, Economy.Job.WOODCUTTER: 0, Economy.Job.QUARRYMAN: 0,
	Economy.Job.MINER: 0, Economy.Job.SMITH: 0, Economy.Job.SOLDIER: 10, Economy.Job.BUILDER: 0,
	Economy.Job.HERDER: 0,
}
## Saves from the trades version: each trade's workers carry on in the matching job.
const TRADE_TO_JOB := [Economy.Job.FARMER, Economy.Job.WOODCUTTER, Economy.Job.QUARRYMAN, Economy.Job.MINER,
		Economy.Job.SMITH, Economy.Job.SOLDIER, Economy.Job.BUILDER]

var day := 0.0  # days since the start
var speed_index := 1
var population := 150.0  # kept as a fraction so slow growth adds up
## How many villagers the lord wants in each job (Ibrahim: one villager pool, the lord
## chooses the numbers). Fewer may work if there are fewer places or people.
var jobs := START_JOBS.duplicate()
var stock := {"food": 400.0, "timber": 400.0, "stone": 800.0, "iron": 40.0, "tools": 60.0, "wool": 0.0, "leather": 0.0}


func speed() -> int:
	return SPEEDS[speed_index]


func people() -> int:
	return int(population)


func adults() -> int:
	return int(population * ADULT_SHARE + 0.001)


func assigned() -> int:
	var n := 0
	for job in jobs:
		n += jobs[job]
	return n


## Sets how many villagers should do a job: no more than its places (`places`, or any
## number when negative) and the adults not already in other jobs.
func set_job(job: int, count: int, places: int = -1) -> void:
	var others: int = assigned() - jobs[job]
	var most := maxi(adults() - others, 0)
	if places >= 0:
		most = mini(most, places)
	jobs[job] = clampi(count, 0, most)


func date_text() -> String:
	var d := int(day)
	var season: String = SEASONS[(d / DAYS_PER_SEASON) % SEASONS.size()]
	var year := d / (DAYS_PER_SEASON * SEASONS.size()) + 1
	return "Day %d of %s, Year %d" % [d % DAYS_PER_SEASON + 1, season, year]


func save_data() -> Dictionary:
	return {"day": day, "population": population, "jobs": jobs, "stock": stock}


func load_data(data: Dictionary) -> void:
	day = float(data.get("day", 0.0))
	var s: Dictionary = data.get("stock", {})
	for key in s:
		stock[key] = float(s[key])
	if data.has("population"):
		population = float(data.population)
	elif data.has("trades"):  # saves from the trades version: everyone back into one pool
		population = 0.0
		for key in data.trades:
			population += float(data.trades[key])
			jobs[TRADE_TO_JOB[int(key)]] = int(float(data.trades[key]) * ADULT_SHARE + 0.001)
		for t in data.get("training", []):
			population += float(t.workers) / ADULT_SHARE
	if data.has("jobs"):
		for key in data.jobs:
			jobs[int(key)] = int(data.jobs[key])
