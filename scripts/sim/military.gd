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
##   Training fades slowly without drill. New recruits lower the average.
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
	for type in Catalog.SOLDIERS:
		var n: int = levy if type == "levy" else eco.workers[type]
		if n > counts[type] and n > 0:  # recruits lower the average training
			estate.training[type] *= float(counts[type]) / n
		counts[type] = n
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
		drilling[type] = counts[type] * drill_share(type)
		var zone: String = Catalog.SOLDIERS[type].trains_at
		wanting[zone] = wanting.get(zone, 0.0) + drilling[type]
	for zone in wanting:
		var room := float(eco.zone_squares.get(zone, 0)) / float(Blueprints.CATALOG[zone].per)
		coverage[zone] = clampf(room / wanting[zone], 0.0, 1.0) if wanting[zone] > 0.0 else (1.0 if room > 0.0 else 0.0)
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
