class_name Folk
extends RefCounted
## The villagers, FAMILY BY FAMILY (Ibrahim 25 Dec: "one job slot is for a family of 3 ... no more ages,
## no more names of people ... people are single people, jobs are for families"). A family is 3 adults with
## one home and one job; it has no name, and its people have no names or ages. Estate stores how many
## families there are; Folk follows it: a family arrives or leaves whole (unassigned first, then the
## homeless). Each family has 3 figures in the world (VillagerView), only decoration: all three share the
## family's home, job and workplace. What a figure is doing comes from VillagerView.activity.

signal news(text: String)

var estate: Estate
var people := {}  # figure id -> {"id", "household" (family id), "sex" ("m"/"f", how the figure is drawn),
#                          "stage" ("adult"), "home" (house piece id, 0 = none), "job" ("" = none),
#                          "work" (workplace piece id), "levy" (bool)}
var next_id := 1
var next_household := 1
var rng := RandomNumberGenerator.new()


func _init(e: Estate) -> void:
	estate = e
	rng.seed = 1066


# --- Who lives here -----------------------------------------------------------------

## The starting families.
func generate() -> void:
	people.clear()
	next_id = 1
	next_household = 1
	for k in estate.families:
		_family_arrives()


## Whether the people fit the family system (3 figures per family, no names); else they are made again.
func fits_families() -> bool:
	var sizes := {}
	for p in people.values():
		if p.has("first"):
			return false
		sizes[p.household] = sizes.get(p.household, 0) + 1
	for hid in sizes:
		if sizes[hid] != Families.PEOPLE_PER_FAMILY:
			return false
	return sizes.size() == estate.families


## Brings the families in line with Estate's number: whole families arrive or leave.
func update(_dt_days: float) -> void:
	var have := households()
	var guard := 0
	var came := 0
	while have.size() < estate.families and guard < 200:
		guard += 1
		_family_arrives()
		came += 1
		have = households()
	if came == 1:
		news.emit("A new family moved in (3 people)")
	elif came > 1:
		news.emit("%d new families moved in (%d people)" % [came, Families.people(came)])
	while have.size() > estate.families and guard < 400:
		guard += 1
		_family_leaves(have)
		have = households()
	estate.fit_jobs()  # never more jobs set than families


## family id -> its 3 figures.
func households() -> Dictionary:
	var out := {}
	for p in people.values():
		if not out.has(p.household):
			out[p.household] = []
		out[p.household].append(p)
	return out


## family id -> one of its figures (they share home, job and work).
func families() -> Dictionary:
	var out := {}
	for p in people.values():
		if not out.has(p.household):
			out[p.household] = p
	return out


func _family_arrives() -> void:
	var hid := next_household
	next_household += 1
	for sex in ["m", "f", "m" if rng.randf() < 0.5 else "f"]:
		people[next_id] = {"id": next_id, "household": hid, "sex": sex, "stage": "adult", "home": 0, "job": "",
				"work": 0, "levy": false}
		next_id += 1


## A whole family leaves (Ibrahim's doc: unassigned families first, else from the job with the most
## families); the homeless go before those with a home.
func _family_leaves(have: Dictionary) -> void:
	var job_count := {}
	for p in families().values():
		if p.job != "":
			job_count[p.job] = job_count.get(p.job, 0) + 1
	var pick := -1
	var best := -1.0
	for hid in have:
		var p: Dictionary = have[hid][0]
		var score := rng.randf()
		if p.job == "":
			score += 100.0
		else:
			score += job_count.get(p.job, 0)
		if p.home == 0:
			score += 0.5
		if score > best:
			best = score
			pick = hid
	if pick == -1:
		return
	var p0: Dictionary = have[pick][0]
	news.emit("A %s left the village" % family_label(p0.household).to_lower())
	for m in have[pick]:
		people.erase(m.id)


## Gives every family a living space: families keep their home while it stands and has room, the rest
## move into the first house with room (nearest the manor first). The camp is used last (Ibrahim 25 Dec:
## "when i make homes, people should move out from the camp"). `houses` is Economy.houses.
func house(houses: Array) -> void:
	var room := {}
	var camps := {}
	for h in houses:
		room[h.id] = int(h.spaces)
		if h.get("camp", false):
			camps[h.id] = true
	houses = houses.filter(func(h): return not camps.has(h.id)) + houses.filter(func(h): return camps.has(h.id))
	var fams := households()
	var ids := fams.keys()
	ids.sort()
	var waiting := []
	for hid in ids:
		var home: int = fams[hid][0].home
		if room.get(home, 0) > 0 and not camps.has(home):
			room[home] -= 1
		else:
			waiting.append(hid)
	for hid in waiting:
		var home := 0
		for h in houses:
			if room[h.id] > 0:
				home = h.id
				room[h.id] -= 1
				break
		for p in fams[hid]:
			p.home = home


func residents(house_id: int) -> Array:
	return people.values().filter(func(p): return p.home == house_id)


## Family ids living in a house.
func families_in(house_id: int) -> Array:
	var out := []
	for p in families().values():
		if p.home == house_id:
			out.append(p.household)
	return out


func homeless() -> int:
	var n := 0
	for p in people.values():
		if p.home == 0:
			n += 1
	return n


func homeless_families() -> int:
	return homeless() / Families.PEOPLE_PER_FAMILY


## Gives families their jobs so each job has as many families as Economy has working, and a
## workplace among that job's workplaces (by their family numbers). Families keep their job while they can.
## Retinue soldiers are not families (hired from outside, Ibrahim 25 Dec), so they are not here.
func assign_jobs(workers: Dictionary, workplaces: Array, levy: int) -> void:
	var fams := households()
	var ids := fams.keys()
	ids.sort()
	var by_job := {}
	for hid in ids:
		var job: String = fams[hid][0].job
		if job != "" and (not Catalog.JOBS.has(job) or Catalog.is_soldier(job)):
			_give_job(fams[hid], "", 0)
			job = ""
		if job != "":
			if not by_job.has(job):
				by_job[job] = []
			by_job[job].append(hid)
	for job in Catalog.JOB_ORDER:
		var have: Array = by_job.get(job, [])
		while have.size() > int(workers.get(job, 0)) or (Catalog.is_soldier(job) and not have.is_empty()):
			_give_job(fams[have.pop_back()], "", 0)
		by_job[job] = have
	for job in Catalog.JOB_ORDER:
		if Catalog.is_soldier(job):
			continue
		var have: Array = by_job[job]
		while have.size() < int(workers.get(job, 0)):
			var pick := -1
			for hid in ids:
				if fams[hid][0].job == "":
					pick = hid
					break
			if pick == -1:
				break
			_give_job(fams[pick], job, 0)
			have.append(pick)
		_assign_workplaces(job, have, fams, workplaces)
	# The levy (people, not families): villagers with a job who also train.
	var count := 0
	for hid in ids:
		for p in fams[hid]:
			p.levy = count < levy and p.job != ""
			if p.levy:
				count += 1


func _give_job(members: Array, job: String, work: int) -> void:
	for p in members:
		p.job = job
		p.work = work


func _assign_workplaces(job: String, have: Array, fams: Dictionary, workplaces: Array) -> void:
	var places := workplaces.filter(func(w): return w.job == job)
	var left := {}
	for w in places:
		left[w.id] = int(w.get("workers", 0))
	var without := []
	for hid in have:
		var work: int = fams[hid][0].work
		if left.get(work, 0) > 0:
			left[work] -= 1
		else:
			without.append(hid)
	for hid in without:
		var work := 0
		for w in places:
			if left[w.id] > 0:
				work = w.id
				left[w.id] -= 1
				break
		_give_job(fams[hid], job, work)


# --- Telling about them -------------------------------------------------------------

## "Woodcutter family", "Family without work".
func family_label(hid: int) -> String:
	var p: Dictionary = families().get(hid, {})
	if p.is_empty() or p.job == "":
		return "Family without work"
	return "%s family" % singular(Catalog.JOBS[p.job].name)


## A figure's title: its family.
func full_name(id: int) -> String:
	var p: Dictionary = people.get(id, {})
	return family_label(p.household) if not p.is_empty() else "Villager"


func role(id: int) -> String:
	var p: Dictionary = people.get(id, {})
	if p.is_empty():
		return ""
	if p.job == "":
		return "No job"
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


## What there is to say about a figure's family: home and work.
func describe(id: int, territory: Territory) -> PackedStringArray:
	var out := PackedStringArray()
	var p: Dictionary = people.get(id, {})
	if p.is_empty():
		return out
	out.append("One of a family of 3")
	out.append("Home: %s" % (territory.piece_name(p.home) if p.home != 0 else "none (sleeps where they can)"))
	if p.job == "":
		out.append("No job: builds, carries goods and helps where needed")
	elif p.work != 0:
		out.append("Works at: %s" % territory.piece_name(p.work))
	elif p.job == "farmer":
		out.append("Works the fields")
	elif p.job == "builder":
		out.append("Builds wherever the orders are")
	if p.levy:
		out.append("In the levy: trains to fight when called")
	return out


## One line per family among these figures: "   Woodcutter family (3 people)".
func family_lines(list: Array) -> PackedStringArray:
	var seen := {}
	var out := PackedStringArray()
	for p in list:
		if seen.has(p.household):
			continue
		seen[p.household] = true
		out.append("   %s (3 people)" % family_label(p.household))
	return out


# --- Saving -------------------------------------------------------------------------

func save_data() -> Dictionary:
	return {"people": people.values(), "next_id": next_id, "next_household": next_household}


func load_data(data: Dictionary) -> bool:
	var list: Array = data.get("people", [])
	if list.is_empty():
		return false
	for d in list:
		if d.has("first"):
			return false  # named people from before the family system: made again as families
	people.clear()
	for d in list:
		var p := {"id": int(d.id), "household": int(d.household), "sex": str(d.get("sex", "m")), "stage": "adult",
				"home": int(d.get("home", 0)), "job": str(d.get("job", "")), "work": int(d.get("work", 0)),
				"levy": bool(d.get("levy", false))}
		people[p.id] = p
	next_id = int(data.get("next_id", people.size() + 1))
	next_household = int(data.get("next_household", 1))
	return fits_families()
