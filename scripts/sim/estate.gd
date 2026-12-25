class_name Estate
extends RefCounted
## The lord's household and people: the calendar and seasons, the villagers by age, how
## many the lord has put in each job, the stores and the silver, the tax, the levy and
## the soldiers. Economy does the work; Military trains recruits and equips.
## FAMILY SYSTEM (Ibrahim 25 Dec): commoners are whole families of 3 adults (Families). Only the number of
## families is stored; people = families x 3. Families settle or leave once a month by approval (Economy).
## All numbers here are PROPOSED placeholders for experimenting.

## Ibrahim 25 Dec: a month should take 20-25 real minutes at 1x like Manor Lords, but with only 10 days so nobody
## walks "all day to reach the storage": 10 days of 135 s = 22.5 min a month, 4.5 h a year (was 30 s a day).
const SECONDS_PER_DAY := 135.0  # real seconds per game day at 1x speed
const DAYS_PER_MONTH := 10
const MONTHS := ["March", "April", "May", "June", "July", "August", "September", "October", "November", "December",
		"January", "February"]  # the year starts in spring: Spring = Mar-May ... Winter = Dec-Feb, harvest in September
const DAYS_PER_SEASON := DAYS_PER_MONTH * 3
const DAYS_PER_YEAR := DAYS_PER_SEASON * 4
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const SPEEDS := [0, 1, 3, 10]  # paused, 1x, 3x, 10x
const TAX_NAMES := ["None", "Low", "Normal", "High"]
const TAX_PER_ADULT := [0.0, 0.05, 0.1, 0.2]  # silver per adult per day

const START_JOBS := {}  # no fields yet: the lord sets jobs as he builds (new start, Ibrahim 25 Dec)
## Food to last the first spring (crops come in at the autumn harvest).
const START_STOCK := {"grain": 700.0, "produce": 120.0, "meat": 60.0, "timber": 160.0, "planks": 40.0,
		"stone": 60.0, "iron": 6.0, "tools": 10.0, "clothes": 10.0, "spears": 2.0, "shields": 2.0}  # the supply cart
const START_SILVER := 100.0

var day := 0.0  # days since the start
var speed_index := 1
var families := Families.START_FAMILIES  # the only population number stored (people = families x 3)
var settled_month := 0  # months since the start whose settlers have been counted (day 1 of each month)
## Everyone is an adult now (family system): kept as read-only numbers for the code that asks.
var adults_f: float:
	get:
		return float(Families.people(families))
var children: float:
	get:
		return 0.0
var elders: float:
	get:
		return 0.0
## How many villagers the lord wants in each job (job key -> number). Fewer may work if
## there are fewer places or people.
var jobs := {}
var stock := {}
var orders := {}  # good (Catalog.ORDER_GOODS) -> {"make": still to make (float), "keep": spare to keep in the armouries}
var silver := 0.0
var tax := 2
var satisfaction := 60.0  # 0-100, moves slowly towards what the needs say
var levy := 0  # villagers who keep their job but train and fight when called
var levy_called := false  # called up: they stop work and stand guard
var serving := {"spearman": 0, "archer": 0, "man_at_arms": 0}  # retinue soldiers who finished their training
var recruits := {"spearman": [], "archer": [], "man_at_arms": []}  # days each recruit has trained so far
var stage := 0  # Progress stage (build menu opens stage by stage, never closes again)


func _init() -> void:
	reset()


## Back to the starting village's people, stores and settings.
func reset() -> void:
	day = 0.0
	speed_index = 1
	families = Families.START_FAMILIES
	settled_month = 0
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
	for k in serving:
		serving[k] = 0
		recruits[k] = []
	stage = 0


func speed() -> int:
	return SPEEDS[speed_index]


func population() -> float:
	return float(people())


func people() -> int:
	return Families.people(families)


func adults() -> int:
	return people()


## Whole months since the start (0 in the first month).
func month_count() -> int:
	return int(day) / DAYS_PER_MONTH


func season() -> int:
	return (int(day) / DAYS_PER_SEASON) % 4


func month() -> int:
	return (int(day) / DAYS_PER_MONTH) % 12


func month_name() -> String:
	return MONTHS[month()]


func season_name() -> String:
	return SEASONS[season()]


func year() -> int:
	return int(day) / DAYS_PER_YEAR + 1


## Families with a job (retinue soldiers are hired from outside, not families).
func assigned() -> int:
	var n := 0
	for job in jobs:
		if not Catalog.is_soldier(job):
			n += jobs[job]
	return n


## Sets how many FAMILIES should do a job: no more than its places (`places`, or any number when
## negative) and the families not already in other jobs. Retinue soldiers are counted one by one.
func set_job(job: String, count: int, places: int = -1) -> void:
	var others: int = assigned() - (0 if Catalog.is_soldier(job) else jobs[job])
	var most := 1000000 if Catalog.is_soldier(job) else maxi(families - others, 0)
	if places >= 0:
		most = mini(most, places)
	jobs[job] = clampi(count, 0, most)


## When there are fewer adults than jobs set (people left or grew old), the jobs come down to
## match: first the job of the one who went (`hint`), then from the end of the job order. So the
## Jobs page shows the truth and other jobs can still be raised.
func fit_jobs(hint := "") -> void:
	var guard := 0
	while assigned() > families and guard < 1000:
		guard += 1
		if hint != "" and jobs.get(hint, 0) > 0:
			jobs[hint] -= 1
			hint = ""
			continue
		for k in range(Catalog.JOB_ORDER.size() - 1, -1, -1):
			var job: String = Catalog.JOB_ORDER[k]
			if jobs.get(job, 0) > 0 and not Catalog.is_soldier(job):
				jobs[job] -= 1
				break


func date_text() -> String:
	var d := int(day)
	return "%d %s, Year %d (%s)" % [d % DAYS_PER_MONTH + 1, month_name(), year(), season_name()]


func save_data() -> Dictionary:
	return {"day": day, "families": families, "settled_month": settled_month, "jobs": jobs, "job_unit": "family", "stock": stock,
			"silver": silver, "tax": tax, "satisfaction": satisfaction, "levy": levy, "levy_called": levy_called,
			"orders": orders,
			"serving": serving, "recruits": recruits, "stage": stage}


func load_data(data: Dictionary) -> void:
	day = float(data.get("day", 0.0))
	if data.has("families"):
		families = int(data.families)
	else:  # a save from before families: everyone grouped in threes, rounded up
		families = maxi(1, ceili((float(data.get("children", 0)) + float(data.get("adults", 0)) + float(data.get("elders", 0))) / Families.PEOPLE_PER_FAMILY))
	settled_month = int(data.get("settled_month", int(day) / DAYS_PER_MONTH))
	for key in data.get("jobs", {}):
		if jobs.has(key):
			jobs[key] = int(data.jobs[key])
			if data.get("job_unit", "") != "family" and not Catalog.is_soldier(key):
				jobs[key] = ceili(jobs[key] / float(Families.PEOPLE_PER_FAMILY))  # jobs were set in people
	fit_jobs()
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
	stage = int(data.get("stage", 0))
	for k in serving:  # older saves: the soldiers they had were already serving
		serving[k] = int(data.get("serving", {}).get(k, jobs.get(k, 0)))
		recruits[k] = Array(data.get("recruits", {}).get(k, [])).map(func(v): return float(v))
