class_name Folk
extends RefCounted
## Every villager as a person (Ibrahim 24 Dec: "each person to have real name, info, what they
## are, what are they doing"): a name, a family and household, sex, age, home, job and workplace.
## The population numbers stay with Estate/Economy (births, ageing, deaths, families moving in,
## people leaving); Folk follows them person by person: the oldest child grows up, the oldest
## adult grows old, the oldest elder dies, a baby is born to a couple, a family of four arrives,
## the unhappy and homeless leave first. Jobs follow Economy's worker numbers, homes its houses.
## What a person is doing right now comes from their figure (VillagerView.activity).

signal news(text: String)
var incoming: Array = []  # newcomer groups (Vector2i adults, children) Economy let in, made on the next update

const MALE := ["John", "William", "Thomas", "Richard", "Robert", "Henry", "Walter", "Hugh", "Roger", "Ralph",
		"Simon", "Geoffrey", "Nicholas", "Adam", "Peter", "Stephen", "Gilbert", "Alan", "Philip", "Godfrey",
		"Osbert", "Baldwin", "Edmund", "Martin", "Laurence", "Reginald", "Bartholomew", "Matthew", "Andrew", "Giles",
		"Edward", "Alexander", "Ivo", "Jordan", "Humphrey", "Lambert", "Miles", "Odo", "Thurstan", "Wulfric"]
const FEMALE := ["Alice", "Agnes", "Joan", "Matilda", "Margery", "Emma", "Isabel", "Cecily", "Edith", "Beatrice",
		"Margaret", "Juliana", "Christina", "Avice", "Mabel", "Sybil", "Rose", "Lucy", "Eleanor", "Petronilla",
		"Amice", "Felicia", "Hawise", "Idonea", "Lettice", "Maud", "Nichola", "Olive", "Sarah", "Gundred",
		"Elena", "Katherine", "Mary", "Denise", "Eve", "Goda", "Helewise", "Joanna", "Muriel", "Wymarc"]
const FAMILIES := ["Miller", "Smith", "Baker", "Carter", "Fletcher", "Thatcher", "Cooper", "Mason", "Tanner",
		"Webb", "Turner", "Fuller", "Archer", "Ward", "Shepherd", "Hayward", "Reeve", "Brewer", "Wright", "Chandler",
		"Atwood", "Atwell", "Brook", "Hill", "Green", "Fieldhouse", "Marsh", "Ford", "Underwood", "Ashby",
		"Crowther", "Dyer", "Fisher", "Hunt", "Knott", "Lacy", "Mercer", "Newman", "Page", "Pike",
		"Rolfe", "Sawyer", "Stone", "Thorne", "Tilley", "Wade", "Warren", "Wells", "Woodward", "Young"]
const CHILD_AGE := 14.0  # human years shown: children 0-13, adults 14-55, elders 56+
const ELDER_AGE := 56.0
## Human years that pass per game day in each stage, so the stages last as long as Economy says.
const AGE_RATE := {
	"child": CHILD_AGE / (Economy.CHILD_YEARS * Estate.DAYS_PER_YEAR),
	"adult": (ELDER_AGE - CHILD_AGE) / (Economy.ADULT_YEARS * Estate.DAYS_PER_YEAR),
	"elder": 20.0 / (Economy.ELDER_YEARS * Estate.DAYS_PER_YEAR),
}
const STAGE_NAMES := {"child": "Child", "adult": "Adult", "elder": "Elder"}

var estate: Estate
var people := {}  # id -> {"id", "first", "family", "sex" ("m"/"f"), "age", "stage", "household",
#                          "home" (house piece id, 0 = none), "job" ("" = none), "work" (workplace piece id),
#                          "levy" (bool), "spouse", "father", "mother" (person ids, 0 = none)}
var next_id := 1
var next_household := 1
var rng := RandomNumberGenerator.new()
var _leaving := 0  # household leaving together this update


func _init(e: Estate) -> void:
	estate = e
	rng.seed = 1066


# --- Who lives here -----------------------------------------------------------------

## The starting villagers from Estate's numbers: married couples with their children, some
## with an old parent, single adults and old widows for the rest.
func generate() -> void:
	people.clear()
	next_id = 1
	next_household = 1
	var c := roundi(estate.children)
	var a := roundi(estate.adults_f)
	var el := roundi(estate.elders)
	var families: Array = []  # household ids with a couple
	while a >= 2:
		var hid := _new_household()
		var family := _family_name()
		var husband := _add("m", family, rng.randf_range(22.0, 50.0), "adult", hid)
		var wife := _add("f", family, clampf(husband.age - rng.randf_range(0.0, 7.0), 18.0, 50.0), "adult", hid)
		husband.spouse = wife.id
		wife.spouse = husband.id
		a -= 2
		var couples_left := maxi(a / 2, 0) + 1
		var kids := mini(c, clampi(ceili(float(c) / couples_left) + rng.randi_range(-1, 1), 0, 4))
		for k in kids:
			var age := minf(rng.randf_range(0.0, CHILD_AGE - 0.1), wife.age - 17.0)
			var child := _add("m" if rng.randf() < 0.5 else "f", family, maxf(age, 0.2), "child", hid)
			child.father = husband.id
			child.mother = wife.id
		c -= kids
		if el > 0 and rng.randf() < 0.45:
			var parent := _add("m" if rng.randf() < 0.4 else "f", family, rng.randf_range(ELDER_AGE, 72.0), "elder", hid)
			husband.father = parent.id if parent.sex == "m" else 0
			husband.mother = parent.id if parent.sex == "f" else 0
			el -= 1
		families.append(hid)
	if a == 1:
		_add("m" if rng.randf() < 0.5 else "f", _family_name(), rng.randf_range(18.0, 40.0), "adult", _new_household())
	for k in c:  # children left over: orphans taken in by a family
		var hid: int = families[rng.randi_range(0, families.size() - 1)] if not families.is_empty() else _new_household()
		_add("m" if rng.randf() < 0.5 else "f", _household_family(hid), rng.randf_range(0.5, CHILD_AGE - 0.5), "child", hid)
	for k in el:  # old widows and widowers living on their own
		_add("f" if rng.randf() < 0.6 else "m", _family_name(), rng.randf_range(ELDER_AGE, 74.0), "elder", _new_household())


func _new_household() -> int:
	next_household += 1
	return next_household - 1


func _household_family(hid: int) -> String:
	for p in people.values():
		if p.household == hid:
			return p.family
	return _family_name()


func _family_name() -> String:
	# Prefer a name no household uses yet.
	var used := {}
	for p in people.values():
		used[p.family] = true
	for k in 12:
		var f: String = FAMILIES[rng.randi_range(0, FAMILIES.size() - 1)]
		if not used.has(f):
			return f
	return FAMILIES[rng.randi_range(0, FAMILIES.size() - 1)]


func _first_name(sex: String, family: String) -> String:
	# Not the same first name twice in one family.
	var list: Array = MALE if sex == "m" else FEMALE
	var taken := {}
	for p in people.values():
		if p.family == family:
			taken[p.first] = true
	for k in 10:
		var n: String = list[rng.randi_range(0, list.size() - 1)]
		if not taken.has(n):
			return n
	return list[rng.randi_range(0, list.size() - 1)]


func _add(sex: String, family: String, age: float, stage: String, hid: int) -> Dictionary:
	var p := {"id": next_id, "first": _first_name(sex, family), "family": family, "sex": sex, "age": age,
			"stage": stage, "household": hid, "home": 0, "job": "", "work": 0, "levy": false,
			"spouse": 0, "father": 0, "mother": 0}
	people[next_id] = p
	next_id += 1
	return p


# --- Following the numbers ----------------------------------------------------------

## Ages everyone and brings the people in line with Estate's numbers.
func update(dt_days: float) -> void:
	for p in people.values():
		p.age += AGE_RATE[p.stage] * dt_days
		# They wait at the edge of their stage until the numbers say they move on.
		if p.stage == "child":
			p.age = minf(p.age, CHILD_AGE - 0.01)
		elif p.stage == "adult":
			p.age = minf(p.age, ELDER_AGE - 0.01)
	var want := {"child": roundi(estate.children), "adult": roundi(estate.adults_f), "elder": roundi(estate.elders)}
	var have := _counts()
	_leaving = 0
	var guard := 0
	while guard < 400:
		guard += 1
		if have.adult < want.adult and have.child > want.child:
			_grow_up(_oldest("child"))
		elif have.elder < want.elder and have.adult > want.adult:
			_grow_old(_oldest("adult"))
		elif not incoming.is_empty() and have.adult + incoming[0].x <= want.adult and have.child + incoming[0].y <= want.child:
			_group_arrives(incoming.pop_front())
		elif have.adult + 2 <= want.adult and have.child + 2 <= want.child:
			_family_arrives()
		elif have.child < want.child:
			_birth()
		elif have.adult < want.adult:
			_add("m" if rng.randf() < 0.5 else "f", _family_name(), rng.randf_range(17.0, 35.0), "adult", _new_household())
		elif have.elder < want.elder:
			_add("f" if rng.randf() < 0.6 else "m", _family_name(), ELDER_AGE + rng.randf_range(0.0, 5.0), "elder", _new_household())
		elif have.elder > want.elder and have.adult <= want.adult and have.child <= want.child:
			_die(_oldest("elder"))  # only the old are fewer: one has died (when all are fewer, people left)
		elif have.elder > want.elder or have.adult > want.adult or have.child > want.child:
			var stage := "elder" if have.elder > want.elder else "adult" if have.adult > want.adult else "child"
			_leave(stage)
		else:
			break
		have = _counts()
	estate.fit_jobs()  # never more jobs set than adults (leavers' own jobs were cut first)


func _counts() -> Dictionary:
	var n := {"child": 0, "adult": 0, "elder": 0}
	for p in people.values():
		n[p.stage] += 1
	return n


func _oldest(stage: String) -> Dictionary:
	var best: Dictionary = {}
	for p in people.values():
		if p.stage == stage and (best.is_empty() or p.age > best.age):
			best = p
	return best


func _grow_up(p: Dictionary) -> void:
	p.stage = "adult"
	p.age = maxf(p.age, CHILD_AGE)


func _grow_old(p: Dictionary) -> void:
	p.stage = "elder"
	p.age = maxf(p.age, ELDER_AGE)
	estate.fit_jobs(p.job)
	p.job = ""
	p.work = 0
	p.levy = false


func _die(p: Dictionary) -> void:
	if p.is_empty():
		return
	news.emit("%s died, aged %d" % [full_name(p.id), int(p.age)])
	_remove(p.id)


func _remove(id: int) -> void:
	for q in people.values():
		if q.spouse == id:
			q.spouse = 0
		if q.father == id:
			q.father = 0
		if q.mother == id:
			q.mother = 0
	people.erase(id)


## A baby for a couple (the mother young enough), named for the father's family.
func _birth() -> void:
	var mothers: Array = people.values().filter(func(p): return p.stage == "adult" and p.sex == "f" and p.spouse != 0 and p.age < 44.0)
	var child: Dictionary
	if mothers.is_empty():
		var hid: int = people.values()[rng.randi_range(0, people.size() - 1)].household if not people.is_empty() else _new_household()
		child = _add("m" if rng.randf() < 0.5 else "f", _household_family(hid), 0.0, "child", hid)
	else:
		var mother: Dictionary = mothers[rng.randi_range(0, mothers.size() - 1)]
		var father: Dictionary = people.get(mother.spouse, {})
		var family: String = father.get("family", mother.family)
		child = _add("m" if rng.randf() < 0.5 else "f", family, 0.0, "child", mother.household)
		child.mother = mother.id
		child.father = father.get("id", 0)
		child.home = mother.home


## Newcomers Economy let in (Vector2i adults, children): one person, a couple, or a couple with children.
func _group_arrives(g: Vector2i) -> void:
	if g.x >= 2:
		var ids := _family_arrives(g.y)
		var first: Dictionary = people[ids[0]]
		var what := "with %d child%s" % [g.y, "ren" if g.y > 1 else ""] if g.y > 0 else ""
		news.emit(("%s and %s %s moved in %s" % [first.first, people[ids[1]].first, first.family, what]).strip_edges())
		return
	var p := _add("m" if rng.randf() < 0.6 else "f", _family_name(), rng.randf_range(17.0, 35.0), "adult", _new_household())
	news.emit("%s, a newcomer, moved in" % full_name(p.id))


func _family_arrives(children := 2) -> Array:
	var hid := _new_household()
	var family := _family_name()
	var husband := _add("m", family, rng.randf_range(24.0, 40.0), "adult", hid)
	var wife := _add("f", family, clampf(husband.age - rng.randf_range(0.0, 6.0), 19.0, 40.0), "adult", hid)
	husband.spouse = wife.id
	wife.spouse = husband.id
	var ids := [husband.id, wife.id]
	for k in children:
		var child := _add("m" if rng.randf() < 0.5 else "f", family, rng.randf_range(0.5, minf(12.0, wife.age - 18.0)), "child", hid)
		child.father = husband.id
		child.mother = wife.id
		ids.append(child.id)
	return ids


## Someone of this stage leaves: from a household already leaving if there is one, else the
## homeless first, then those without work.
func _leave(stage: String) -> void:
	var pick: Dictionary = {}
	var score := -1.0
	for p in people.values():
		if p.stage != stage:
			continue
		# Anyone may leave, workers too (Ibrahim 25 Dec: workers never left); a household leaves
		# together, the homeless are the first to go, the jobless a little more likely.
		var s := rng.randf()
		if p.household == _leaving:
			s += 10.0
		if p.home == 0:
			s += 4.0
		if p.job == "":
			s += 0.3
		if s > score:
			score = s
			pick = p
	if pick.is_empty():
		return
	_leaving = pick.household
	var job: String = pick.job
	_remove(pick.id)
	estate.fit_jobs(job)


# --- Homes and work -----------------------------------------------------------------

## Puts everyone in a house: people keep their home while it stands and has room; households
## without one move in together where they fit (nearest the manor first), split if they must.
## `houses` is Economy.houses ([{"id", "homes", "door"}], nearest the manor first).
## The camp is only a stopgap (Ibrahim 25 Dec: "when i make homes, people should move out from the camp"):
## everyone in it looks for a real home each time, households first, and the camp is used last.
func house(houses: Array) -> void:
	var room := {}
	var camps := {}
	for h in houses:
		room[h.id] = h.homes
		if h.get("camp", false):
			camps[h.id] = true
	houses = houses.filter(func(h): return not camps.has(h.id)) + houses.filter(func(h): return camps.has(h.id))
	var ids := people.keys()
	ids.sort_custom(func(a, b): return people[a].household < people[b].household or (people[a].household == people[b].household and a < b))
	for id in ids:
		var p: Dictionary = people[id]
		if room.get(p.home, 0) > 0 and not camps.has(p.home):
			room[p.home] -= 1
		else:
			p.home = 0  # also campers: they move into a house if one has room, else back to the camp
	# Households (or the part of one) without a home.
	var waiting := {}  # household -> [ids]
	for id in ids:
		if people[id].home == 0:
			var hid: int = people[id].household
			if not waiting.has(hid):
				waiting[hid] = []
			waiting[hid].append(id)
	for hid in waiting:
		var members: Array = waiting[hid]
		# A house where some of the household already live, else one that takes them all, else the roomiest.
		var best := 0
		for id in people:
			var q: Dictionary = people[id]
			if q.household == hid and q.home != 0 and room.get(q.home, 0) > 0 and not camps.has(q.home):
				best = q.home
				break
		if best == 0:
			for h in houses:
				if room[h.id] >= members.size():
					best = h.id
					break
		while not members.is_empty():
			if best == 0 or room.get(best, 0) <= 0:
				best = 0
				var most := 0
				for h in houses:
					if room[h.id] > most:
						most = room[h.id]
						best = h.id
				if best == 0:
					break  # no room anywhere: homeless
			people[members.pop_front()].home = best
			room[best] -= 1


func residents(house_id: int) -> Array:
	return people.values().filter(func(p): return p.home == house_id)


func homeless() -> int:
	var n := 0
	for p in people.values():
		if p.home == 0:
			n += 1
	return n


## Gives the adults their jobs so each job has as many as Economy has working, and a workplace
## among that job's workplaces (by their worker numbers). People keep their job while they can.
func assign_jobs(workers: Dictionary, workplaces: Array, levy: int) -> void:
	var adults: Array = people.values().filter(func(p): return p.stage == "adult")
	adults.sort_custom(func(a, b): return a.id < b.id)
	for p in people.values():
		if p.stage != "adult":
			p.job = ""
			p.work = 0
			p.levy = false
	var by_job := {}
	for p in adults:
		if p.job != "":
			if not by_job.has(p.job):
				by_job[p.job] = []
			by_job[p.job].append(p)
	for job in Catalog.JOB_ORDER:
		var target: int = workers.get(job, 0)
		var have: Array = by_job.get(job, [])
		while have.size() > target:
			var p: Dictionary = have.pop_back()
			p.job = ""
			p.work = 0
		by_job[job] = have
	var soldier_jobs := Catalog.JOB_ORDER.filter(func(j): return Catalog.JOBS[j].get("soldier", false))
	for job in Catalog.JOB_ORDER:
		var target: int = workers.get(job, 0)
		var have: Array = by_job[job]
		while have.size() < target:
			var free: Array = adults.filter(func(p): return p.job == "")
			if free.is_empty():
				break
			var pick: Dictionary = free[0]
			if job in soldier_jobs:
				for p in free:  # the retinue takes men first where it can
					if p.sex == "m":
						pick = p
						break
			pick.job = job
			have.append(pick)
		_assign_workplaces(job, have, workplaces)
	# The levy: villagers with a (non-soldier) job who also train.
	var count := 0
	for p in adults:
		p.levy = false
		if count < levy and p.job != "" and not p.job in soldier_jobs:
			p.levy = true
			count += 1


func _assign_workplaces(job: String, have: Array, workplaces: Array) -> void:
	var places := workplaces.filter(func(w): return w.job == job)
	var left := {}
	for w in places:
		left[w.id] = int(w.get("workers", 0))
	var homeless_work := []
	for p in have:
		if left.get(p.work, 0) > 0:
			left[p.work] -= 1
		else:
			p.work = 0
			homeless_work.append(p)
	for p in homeless_work:
		for w in places:
			if left[w.id] > 0:
				p.work = w.id
				left[w.id] -= 1
				break


# --- Telling about them -------------------------------------------------------------

func full_name(id: int) -> String:
	var p: Dictionary = people.get(id, {})
	return "%s %s" % [p.first, p.family] if not p.is_empty() else "Someone"


func role(id: int) -> String:
	var p: Dictionary = people.get(id, {})
	if p.is_empty():
		return ""
	if p.stage != "adult":
		return STAGE_NAMES[p.stage]
	if p.job == "":
		return "Villager (no job)"
	return singular(Catalog.JOBS[p.job].name)


## "Farmers" -> "Farmer", "Spearmen" -> "Spearman", "Men-at-arms" -> "Man-at-arms".
static func singular(plural: String) -> String:
	if plural.begins_with("Men-"):
		return "Man-" + plural.substr(4)
	if plural.ends_with("men"):
		return plural.trim_suffix("men") + "man"
	if plural.ends_with("ss"):
		return plural
	return plural.trim_suffix("s")


func children_of(id: int) -> Array:
	return people.values().filter(func(q): return q.father == id or q.mother == id)


func household_size(hid: int) -> int:
	var n := 0
	for p in people.values():
		if p.household == hid:
			n += 1
	return n


## What there is to say about a person (their name is the card's title): age and what they
## are, family, home, work. `territory` names their home and workplace.
func describe(id: int, territory: Territory) -> PackedStringArray:
	var out := PackedStringArray()
	var p: Dictionary = people.get(id, {})
	if p.is_empty():
		return out
	var man: bool = p.sex == "m"
	var spouse: Dictionary = people.get(p.spouse, {})
	if not spouse.is_empty():
		out.append("%s of %s" % ["Husband" if man else "Wife", full_name(spouse.id)])
	var father: Dictionary = people.get(p.father, {})
	var mother: Dictionary = people.get(p.mother, {})
	if not father.is_empty() or not mother.is_empty():
		var parents := ""
		if not father.is_empty() and not mother.is_empty():
			parents = "%s and %s %s" % [father.first, mother.first, father.family]
		else:
			parents = full_name(father.get("id", mother.get("id", 0)))
		out.append("%s of %s" % ["Son" if man else "Daughter", parents])
	var kids := children_of(id)
	if not kids.is_empty():
		kids.sort_custom(func(a, b): return a.age > b.age)
		out.append("Children: " + ", ".join(PackedStringArray(kids.map(func(k): return "%s (%d)" % [k.first, int(k.age)]))))
	var size := household_size(p.household)
	if size > 1:
		out.append("Household of %d" % size)
	out.append("Home: %s" % (territory.piece_name(p.home) if p.home != 0 else "none (sleeps where they can)"))
	if p.stage == "adult":
		if p.job == "":
			out.append("No job: carries goods and helps where needed")
		elif Catalog.JOBS[p.job].get("soldier", false):
			out.append("Serves in the lord's retinue")
		elif p.work != 0:
			out.append("Works at: %s" % territory.piece_name(p.work))
		elif p.job == "farmer":
			out.append("Works the fields")
		elif p.job == "builder":
			out.append("Builds wherever the orders are")
		if p.levy:
			out.append("In the levy: trains to fight when called")
	return out


## Short lines naming people, a household per line: "Millers: John 34, Agnes 31, Tom 8".
func name_lines(list: Array) -> PackedStringArray:
	var by_family := {}
	var order := []
	for p in list:
		var key: String = p.family
		if not by_family.has(key):
			by_family[key] = []
			order.append(key)
		by_family[key].append(p)
	var out := PackedStringArray()
	for key in order:
		var members: Array = by_family[key]
		members.sort_custom(func(a, b): return a.age > b.age)
		out.append("   %s: %s" % [key, ", ".join(PackedStringArray(members.map(func(m): return "%s %d" % [m.first, int(m.age)])))])
	return out


# --- Saving -------------------------------------------------------------------------

func save_data() -> Dictionary:
	var list := []
	for p in people.values():
		list.append(p)
	return {"people": list, "next_id": next_id, "next_household": next_household}


func load_data(data: Dictionary) -> bool:
	var list: Array = data.get("people", [])
	if list.is_empty():
		return false
	people.clear()
	for d in list:
		var p := {"id": int(d.id), "first": str(d.first), "family": str(d.family), "sex": str(d.sex), "age": float(d.age),
				"stage": str(d.stage), "household": int(d.household), "home": int(d.get("home", 0)), "job": str(d.get("job", "")),
				"work": int(d.get("work", 0)), "levy": bool(d.get("levy", false)), "spouse": int(d.get("spouse", 0)),
				"father": int(d.get("father", 0)), "mother": int(d.get("mother", 0))}
		people[p.id] = p
	next_id = int(data.get("next_id", people.size() + 1))
	next_household = int(data.get("next_household", 1))
	return true
