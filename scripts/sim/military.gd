class_name Military
extends RefCounted
## The lord's soldiers: the paid retinue (spearmen, archers, men-at-arms, full time, from
## the barracks' places) and the levy (villagers who keep their job and fight when called up).
## Kept simple on purpose (Ibrahim 25 Dec: "drill should be only to train new soldiers"):
## - RECRUITS: a new retinue soldier trains RECRUIT_DAYS on his training ground (training
##   yard; archers: archery range), sharing its room; then he serves as a full soldier.
##   Without the ground nobody can be recruited (Economy.assign). Serving soldiers stand guard
##   at gates and towers (VillagerView); there is no training level or drill setting.
## - Equipment: each type needs a kit from the armoury (Catalog.SOLDIERS); best soldiers first.
## - Squads of SQUAD soldiers.
## - Strength: what the soldiers are worth together; it keeps the people feeling safe.
## All numbers are PROPOSED placeholders for experimenting.

const SQUAD := 10
const RECRUIT_DAYS := 10.0  # days on the training ground before a recruit serves

var estate: Estate
var counts := {}  # type -> serving soldiers (levy: villagers in it)
var equipped := {}  # type -> soldiers with a full kit
var coverage := {}  # zone key -> 0..1, how many of the recruits fit on it at once
var strength := 0.0


func _init(e: Estate) -> void:
	estate = e
	for type in Catalog.SOLDIERS:
		counts[type] = 0
		equipped[type] = 0


func update(eco: Economy, dt_days: float) -> void:
	counts.levy = mini(estate.levy, estate.adults())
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
	# Recruits share their ground.
	var wanting := {}
	for type in estate.recruits:
		var zone: String = Catalog.SOLDIERS[type].trains_at
		wanting[zone] = wanting.get(zone, 0.0) + in_training(type)
	for zone in wanting:
		var room := float(eco.zone_squares.get(zone, 0)) / float(Blueprints.CATALOG[zone].per)
		coverage[zone] = clampf(room / wanting[zone], 0.0, 1.0) if wanting[zone] > 0.0 else (1.0 if room > 0.0 else 0.0)
	_train_recruits(dt_days)
	strength = 0.0
	for type in Catalog.SOLDIERS:
		var n: int = counts[type]
		if n > 0:
			strength += n * Catalog.SOLDIERS[type].power * (0.3 + 0.7 * float(equipped[type]) / n)


## Recruits learn on their ground (as far as it has room); those done start serving.
func _train_recruits(dt_days: float) -> void:
	for type in estate.recruits:
		var r: Array = estate.recruits[type]
		var pace: float = coverage.get(Catalog.SOLDIERS[type].trains_at, 0.0)
		for k in r.size():
			r[k] += pace * dt_days
		while not r.is_empty() and r.max() >= RECRUIT_DAYS:
			r.erase(r.max())
			estate.serving[type] += 1
			counts[type] = estate.serving[type]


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
