class_name Military
extends RefCounted
## The lord's soldiers: the paid retinue (spearmen, archers, men-at-arms, full time, from
## the manor's and barracks' places) and the levy (villagers who keep their job, train
## part of the time and fight when called up).
## - Equipment: each type needs a kit from the armoury (Catalog.SOLDIERS); the best
##   soldiers are equipped first. Without a kit a soldier fights badly.
## - Training (0-100%): drilling on a training yard (archers: an archery range) raises it,
##   quickly at first and slower near the top; the retinue can reach TRAINED_CAP, the levy
##   LEVY_CAP; the rest only comes from real fighting (experience, later). Each type has a
##   drill setting (guard / half / drill); a yard that is too small trains fewer at once.
##   Training fades slowly without drill.
## - RECRUITS (Ibrahim 25 Dec: "soldiers should not be immediate"): a new retinue soldier first
##   trains RECRUIT_DAYS on his training ground (yard / range, sharing its room) before he
##   serves (counts, guards, strength); without the ground nobody can be recruited (Economy.assign).
## - Squads of SQUAD soldiers; those on guard stand at gates and towers (VillagerView).
## - Strength: what the soldiers are worth together; it keeps the people feeling safe.
## All numbers are PROPOSED placeholders for experimenting.

const SQUAD := 10
const TRAINED_CAP := 0.8
const LEVY_CAP := 0.4
const DRILL_RATE := 0.03  # per day, times what is still to learn
const FADE_RATE := 0.004  # per day without drill
const LEVY_WORK_LOST := 0.1  # share of a levy villager's work lost when drilling fully
const DRILL_SHARE := [0.0, 0.5, 1.0]
const RECRUIT_DAYS := 10.0  # days on the training ground before a recruit serves
const RECRUIT_LEVEL := 0.25  # training a recruit has when he starts serving

var estate: Estate
var counts := {}  # type -> soldiers
var equipped := {}  # type -> soldiers with a full kit
var drilling := {}  # type -> soldiers drilling right now
var coverage := {}  # zone key -> 0..1, how many of those who want to drill fit
var strength := 0.0


func _init(e: Estate) -> void:
	estate = e
	for type in Catalog.SOLDIERS:
		counts[type] = 0
		equipped[type] = 0
		drilling[type] = 0.0


## Share of the levy's working time spent drilling.
static func levy_work_lost(e: Estate) -> float:
	return DRILL_SHARE[e.drill.levy] * LEVY_WORK_LOST


func drill_share(type: String) -> float:
	if type == "levy":
		return 1.0 if estate.levy_called else DRILL_SHARE[estate.drill.levy] * 0.25  # part time
	return DRILL_SHARE[estate.drill[type]]


func update(eco: Economy, dt_days: float) -> void:
	var levy := mini(estate.levy, estate.adults())
	if levy > counts.levy and levy > 0:  # new levy lowers the average training
		estate.training.levy *= float(counts.levy) / levy
	counts.levy = levy
	for type in estate.serving:
		var n: int = eco.workers[type]
		var r: Array = estate.recruits[type]
		var have: int = estate.serving[type] + r.size()
		for k in maxi(n - have, 0):
			r.append(0.0)
		var drop := maxi(have - n, 0)
		r.sort()
		while drop > 0 and not r.is_empty():  # the least trained go first
			r.pop_front()
			drop -= 1
		estate.serving[type] = maxi(estate.serving[type] - drop, 0)
		counts[type] = estate.serving[type]
	# Kits from the armoury, best soldiers first.
	var left := {}
	for good in Catalog.GOODS:
		if Catalog.GOODS[good].store == "arms":
			left[good] = int(estate.stock[good])
	for type in Catalog.SOLDIER_ORDER:
		var kit: Dictionary = Catalog.SOLDIERS[type].kit
		var n: int = counts[type]
		for good in kit:
			n = mini(n, left[good] / int(kit[good]))
		equipped[type] = n
		for good in kit:
			left[good] -= n * int(kit[good])
	# Drill: soldiers wanting a yard share it.
	var wanting := {}
	for type in Catalog.SOLDIERS:
		drilling[type] = counts[type] * drill_share(type) + in_training(type)
		var zone: String = Catalog.SOLDIERS[type].trains_at
		wanting[zone] = wanting.get(zone, 0.0) + drilling[type]
	for zone in wanting:
		var room := float(eco.zone_squares.get(zone, 0)) / float(Blueprints.CATALOG[zone].per)
		coverage[zone] = clampf(room / wanting[zone], 0.0, 1.0) if wanting[zone] > 0.0 else (1.0 if room > 0.0 else 0.0)
	_train_recruits(dt_days)
	strength = 0.0
	for type in Catalog.SOLDIERS:
		var n: int = counts[type]
		var share := drill_share(type)
		var trained: float = estate.training[type]
		if n > 0:
			var cap := LEVY_CAP if type == "levy" else TRAINED_CAP
			var kit_share := float(equipped[type]) / n
			var drill: float = share * coverage.get(Catalog.SOLDIERS[type].trains_at, 0.0)
			trained += DRILL_RATE * drill * maxf(cap - trained, 0.0) * (0.5 + 0.5 * kit_share) * dt_days
			trained -= FADE_RATE * (1.0 - drill) * trained * dt_days
			estate.training[type] = clampf(trained, 0.0, 1.0)
			strength += n * Catalog.SOLDIERS[type].power * (0.3 + 0.7 * kit_share) * (0.4 + 0.6 * estate.training[type])


## Recruits learn on their ground (as far as it has room); those done start serving.
func _train_recruits(dt_days: float) -> void:
	for type in estate.recruits:
		var r: Array = estate.recruits[type]
		var pace: float = coverage.get(Catalog.SOLDIERS[type].trains_at, 0.0)
		for k in r.size():
			r[k] += pace * dt_days
		while not r.is_empty() and r.max() >= RECRUIT_DAYS:
			r.erase(r.max())
			var n: int = estate.serving[type]
			estate.training[type] = (estate.training[type] * n + RECRUIT_LEVEL) / (n + 1)
			estate.serving[type] = n + 1
			counts[type] = n + 1


func in_training(type: String) -> int:
	return estate.recruits[type].size() if estate.recruits.has(type) else 0


## Days until the next recruit of this type serves (INF if the ground has no room).
func days_to_next(type: String) -> float:
	var r: Array = estate.recruits.get(type, [])
	var pace: float = coverage.get(Catalog.SOLDIERS[type].trains_at, 0.0)
	if r.is_empty() or pace <= 0.0:
		return INF
	return (RECRUIT_DAYS - r.max()) / pace


## Silver per day for the retinue.
func wages(eco: Economy) -> float:
	var total := 0.0
	for type in Catalog.SOLDIERS:
		if type != "levy":
			total += eco.workers[type] * Catalog.SOLDIERS[type].wage
	return total


func squads(type: String) -> int:
	return ceili(float(counts.get(type, 0)) / SQUAD)


## Soldiers of this type standing guard (not drilling).
func on_guard(type: String) -> int:
	return int(counts.get(type, 0) - drilling.get(type, 0.0))
