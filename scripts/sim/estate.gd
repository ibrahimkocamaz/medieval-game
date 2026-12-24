class_name Estate
extends RefCounted
## The lord's household and people: the calendar and seasons, the villagers by age, how
## many the lord has put in each job, the stores and the silver, the tax, the levy and
## the soldiers' drill. Economy does the work; Military trains and equips.
## There is no fixed number of people (Ibrahim): people are born, grow up, grow old and
## die, families move in when the town is good to live in, and people leave when it isn't.
## All numbers here are PROPOSED placeholders for experimenting.

const SECONDS_PER_DAY := 12.0  # real seconds per game day at 1x speed
const DAYS_PER_SEASON := 30
const DAYS_PER_YEAR := DAYS_PER_SEASON * 4
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const SPEEDS := [0, 1, 3, 10]  # paused, 1x, 3x, 10x
const TAX_NAMES := ["None", "Low", "Normal", "High"]
const TAX_PER_ADULT := [0.0, 0.05, 0.1, 0.2]  # silver per adult per day
const DRILL_NAMES := ["Guard", "Half", "Drill"]  # share of a soldier's day spent drilling: 0, 0.5, 1

## The starting village (Ibrahim 25 Dec: start with 50 people).
const START_PEOPLE := {"children": 16.0, "adults": 29.0, "elders": 5.0}
const START_JOBS := {"farmer": 8}  # no soldiers without barracks and a training ground (Ibrahim 25 Dec)
## Food to last the first spring (crops come in at the autumn harvest).
const START_STOCK := {"grain": 1100.0, "produce": 250.0, "meat": 80.0, "timber": 120.0, "planks": 30.0,
		"stone": 60.0, "iron": 10.0, "tools": 14.0, "clothes": 12.0, "spears": 2.0, "shields": 2.0}
const START_SILVER := 60.0

var day := 0.0  # days since the start
var speed_index := 1
var children := 0.0  # kept as fractions so slow change adds up
var adults_f := 0.0
var elders := 0.0
## How many villagers the lord wants in each job (job key -> number). Fewer may work if
## there are fewer places or people.
var jobs := {}
var stock := {}
var orders := {}  # good (Catalog.ORDER_GOODS) -> {"make": still to make (float), "keep": spare to keep in the armouries}
var silver := 0.0
var tax := 2
var satisfaction := 60.0  # 0-100, moves slowly towards what the needs say
var levy := 0  # villagers who keep their job but train and fight when called
var levy_called := false  # called up: they stop work and drill full time
var drill := {"spearman": 1, "archer": 1, "man_at_arms": 1, "levy": 1}  # index into DRILL_NAMES
var training := {"spearman": 0.0, "archer": 0.0, "man_at_arms": 0.0, "levy": 0.0}  # 0..1
var experience := {"spearman": 0.0, "archer": 0.0, "man_at_arms": 0.0, "levy": 0.0}  # from real fights (later)
var serving := {"spearman": 0, "archer": 0, "man_at_arms": 0}  # retinue soldiers who finished their training
var recruits := {"spearman": [], "archer": [], "man_at_arms": []}  # days each recruit has trained so far
var arrivals := 0.0  # immigrants on their way; a family moves in when it reaches 4


func _init() -> void:
	reset()


## Back to the starting village's people, stores and settings.
func reset() -> void:
	day = 0.0
	speed_index = 1
	children = START_PEOPLE.children
	adults_f = START_PEOPLE.adults
	elders = START_PEOPLE.elders
	jobs.clear()
	for job in Catalog.JOB_ORDER:
		jobs[job] = int(START_JOBS.get(job, 0))
	orders.clear()
	for good in Catalog.ORDER_GOODS:
		orders[good] = {"make": 0.0, "keep": 0}
	stock.clear()
	for good in Catalog.GOODS:
		stock[good] = float(START_STOCK.get(good, 0.0))
	silver = START_SILVER
	tax = 2
	satisfaction = 60.0
	levy = 0
	levy_called = false
	for k in training:
		training[k] = 0.0
		experience[k] = 0.0
		drill[k] = 1
	for k in serving:
		serving[k] = 0
		recruits[k] = []
	arrivals = 0.0


func speed() -> int:
	return SPEEDS[speed_index]


func population() -> float:
	return children + adults_f + elders


func people() -> int:
	return int(population() + 0.001)


func adults() -> int:
	return int(adults_f + 0.001)


func season() -> int:
	return (int(day) / DAYS_PER_SEASON) % 4


func season_name() -> String:
	return SEASONS[season()]


func year() -> int:
	return int(day) / DAYS_PER_YEAR + 1


func assigned() -> int:
	var n := 0
	for job in jobs:
		n += jobs[job]
	return n


## Sets how many villagers should do a job: no more than its places (`places`, or any
## number when negative) and the adults not already in other jobs.
func set_job(job: String, count: int, places: int = -1) -> void:
	var others: int = assigned() - jobs[job]
	var most := maxi(adults() - others, 0)
	if places >= 0:
		most = mini(most, places)
	jobs[job] = clampi(count, 0, most)


## When there are fewer adults than jobs set (people left or grew old), the jobs come down to
## match: first the job of the one who went (`hint`), then from the end of the job order. So the
## Jobs page shows the truth and other jobs can still be raised.
func fit_jobs(hint := "") -> void:
	var guard := 0
	while assigned() > roundi(adults_f) and guard < 1000:  # as Folk counts people (rounded)
		guard += 1
		if hint != "" and jobs.get(hint, 0) > 0:
			jobs[hint] -= 1
			hint = ""
			continue
		for k in range(Catalog.JOB_ORDER.size() - 1, -1, -1):
			var job: String = Catalog.JOB_ORDER[k]
			if jobs.get(job, 0) > 0:
				jobs[job] -= 1
				break


func date_text() -> String:
	var d := int(day)
	return "Day %d of %s, Year %d" % [d % DAYS_PER_SEASON + 1, season_name(), year()]


func save_data() -> Dictionary:
	return {"day": day, "children": children, "adults": adults_f, "elders": elders, "jobs": jobs, "stock": stock,
			"silver": silver, "tax": tax, "satisfaction": satisfaction, "levy": levy, "levy_called": levy_called,
			"drill": drill, "training": training, "experience": experience, "arrivals": arrivals, "orders": orders,
			"serving": serving, "recruits": recruits}


func load_data(data: Dictionary) -> void:
	day = float(data.get("day", 0.0))
	children = float(data.get("children", children))
	adults_f = float(data.get("adults", adults_f))
	elders = float(data.get("elders", elders))
	for key in data.get("jobs", {}):
		if jobs.has(key):
			jobs[key] = int(data.jobs[key])
	for key in data.get("stock", {}):
		if stock.has(key):
			stock[key] = float(data.stock[key])
	silver = float(data.get("silver", silver))
	for key in data.get("orders", {}):
		if orders.has(key):
			orders[key] = {"make": float(data.orders[key].get("make", 0)), "keep": int(data.orders[key].get("keep", 0))}
	tax = int(data.get("tax", tax))
	satisfaction = float(data.get("satisfaction", satisfaction))
	levy = int(data.get("levy", 0))
	levy_called = bool(data.get("levy_called", false))
	for table in ["drill", "training", "experience"]:
		var saved: Dictionary = data.get(table, {})
		var own: Dictionary = get(table)
		for key in saved:
			if own.has(key):
				own[key] = int(saved[key]) if table == "drill" else float(saved[key])
	arrivals = float(data.get("arrivals", 0.0))
	for k in serving:  # older saves: the soldiers they had were already serving
		serving[k] = int(data.get("serving", {}).get(k, jobs.get(k, 0)))
		recruits[k] = Array(data.get("recruits", {}).get(k, [])).map(func(v): return float(v))
