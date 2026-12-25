class_name Folk
extends RefCounted
## Every villager as a person (Ibrahim 24 Dec: "each person to have real name, info, what they
## are, what are they doing"): a name, a family and household, sex, age, home, job and workplace.
## FAMILY SYSTEM (Ibrahim 25 Dec): every household is one family of 3 adults (a couple and a grown son or
## daughter, or a brother or sister). Estate stores how many families there are; Folk follows it family by
## family: one arrives (named in a toast), or one leaves (no work first, then the homeless). Nobody ages, is
## born or dies. Jobs follow Economy's worker numbers, homes its houses (1 family per living space).
## What a person is doing right now comes from their figure (VillagerView.activity).

signal news(text: String)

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
const CHILD_AGE := 14.0  # (old saves only) children 0-13, adults 14-55, elders 56+
const ELDER_AGE := 56.0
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

## The starting families: one household of 3 adults per family in Estate.
func generate() -> void:
	people.clear()
	next_id = 1
	next_household = 1
	for k in estate.families:
		_family_arrives()


## Whether these people fit the family system (every household 3 adults); older saves get new people.
func fits_families() -> bool:
	var sizes := {}
	for p in people.values():
		if p.stage != "adult":
			return false
		sizes[p.household] = sizes.get(p.household, 0) + 1
	for hid in sizes:
		if sizes[hid] != Families.PEOPLE_PER_FAMILY:
			return false
	return sizes.size() == estate.families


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

## Brings the households in line with Estate's number of families: whole families arrive or leave.
func update(_dt_days: float) -> void:
	var have := households()
	var guard := 0
	while have.size() < estate.families and guard < 200:
		guard += 1
		var ids := _family_arrives()
		var a: Dictionary = people[ids[0]]
		news.emit("The %s family moved in: %s, %s and %s" % [a.family, a.first, people[ids[1]].first, people[ids[2]].first])
		have = households()
	while have.size() > estate.families and guard < 400:
		guard += 1
		_family_leaves(have)
		have = households()
	estate.fit_jobs()  # never more jobs set than adults


## household id -> its people.
func households() -> Dictionary:
	var out := {}
	for p in people.values():
		if not out.has(p.household):
			out[p.household] = []
		out[p.household].append(p)
	return out


func _remove(id: int) -> void:
	for q in people.values():
		if q.spouse == id:
			q.spouse = 0
		if q.father == id:
			q.father = 0
		if q.mother == id:
			q.mother = 0
	people.erase(id)


## A family of 3 adults: a couple and a grown son or daughter, or the husband's brother or sister.
func _family_arrives() -> Array:
	var hid := _new_household()
	var family := _family_name()
	var husband := _add("m", family, rng.randf_range(32.0, 50.0), "adult", hid)
	var wife := _add("f", family, clampf(husband.age - rng.randf_range(0.0, 6.0), 30.0, 50.0), "adult", hid)
	husband.spouse = wife.id
	wife.spouse = husband.id
	var third: Dictionary
	if rng.randf() < 0.75:
		third = _add("m" if rng.randf() < 0.5 else "f", family, rng.randf_range(CHILD_AGE, minf(22.0, wife.age - 16.0)), "adult", hid)
		third.father = husband.id
		third.mother = wife.id
	else:
		third = _add("m" if rng.randf() < 0.5 else "f", family, clampf(husband.age + rng.randf_range(-8.0, 8.0), 18.0, 55.0), "adult", hid)
	return [husband.id, wife.id, third.id]


## A whole family leaves (Ibrahim's doc: unassigned families first, else from the job with the most people);
## the homeless go before those with a home.
func _family_leaves(have: Dictionary) -> void:
	var job_count := {}
	for p in people.values():
		if p.job != "":
			job_count[p.job] = job_count.get(p.job, 0) + 1
	var pick := -1
	var best := -1.0
	for hid in have:
		var members: Array = have[hid]
		var score := rng.randf()
		if members.all(func(m): return m.job == ""):
			score += 100.0
		else:
			for m in members:
				score += job_count.get(m.job, 0) * 0.1
		if members[0].home == 0:
			score += 10.0
		if score > best:
			best = score
			pick = hid
	if pick == -1:
		return
	var members: Array = have[pick]
	news.emit("The %s family left the village" % members[0].family)
	for m in members:
		_remove(m.id)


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
	return fits_families()  # people from before the family system are made again as families
