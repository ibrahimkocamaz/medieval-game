class_name Estate
extends RefCounted
## The lord's household and people: the calendar, the people of each trade, the
## training under way, and the stores. Economy decides who works where.
## All numbers here are PROPOSED placeholders for experimenting.

const SECONDS_PER_DAY := 12.0  # real seconds per game day at 1x speed
const DAYS_PER_SEASON := 30
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const SPEEDS := [0, 1, 3, 10]  # paused, 1x, 3x, 10x
const ADULT_SHARE := 0.55  # share of people old enough to work or fight
const GOODS := ["food", "timber", "stone", "iron", "tools"]
## The starting village, in workers of each trade (their families come with them).
const START_WORKERS := {
	Economy.Trade.PEASANT: 55, Economy.Trade.WOODSMAN: 4, Economy.Trade.QUARRYMAN: 3,
	Economy.Trade.MINER: 2, Economy.Trade.SMITH: 2, Economy.Trade.SOLDIER: 10, Economy.Trade.LABOURER: 6,
}

var day := 0.0  # days since the start
var speed_index := 1
## People (workers plus their families) of each trade, kept as fractions so slow change adds up.
var trades := {}
## Workers learning a new trade: [{"to": trade, "workers": n, "days": days left}]
var training: Array = []
var stock := {"food": 400.0, "timber": 400.0, "stone": 800.0, "iron": 40.0, "tools": 60.0}


func _init() -> void:
	for trade in Economy.Trade.values():
		trades[trade] = START_WORKERS[trade] / ADULT_SHARE


func speed() -> int:
	return SPEEDS[speed_index]


func population() -> float:
	var total := 0.0
	for trade in trades:
		total += trades[trade]
	for t in training:
		total += t.workers / ADULT_SHARE
	return total


func people() -> int:
	return int(population())


func adults() -> int:
	return int(population() * ADULT_SHARE)


func workers_of(trade: int) -> int:
	return int(trades[trade] * ADULT_SHARE + 0.001)  # the small extra stops 3.9999 counting as 3


func training_into(trade: int) -> int:
	var n := 0
	for t in training:
		if t.to == trade:
			n += t.workers
	return n


## Starts teaching `count` workers a trade. They come from the peasants (or, to make
## peasants, from the labourers) and don't work while learning. Returns false if
## there aren't enough people to take.
func train(trade: int, count: int) -> bool:
	var source := Economy.Trade.LABOURER if trade == Economy.Trade.PEASANT else Economy.Trade.PEASANT
	if workers_of(source) < count:
		return false
	trades[source] -= count / ADULT_SHARE
	training.append({"to": trade, "workers": count, "days": float(Economy.TRAINING_DAYS[trade])})
	return true


## Moves time on for the people learning: finished ones join their new trade.
func advance_training(dt_days: float) -> void:
	var still: Array = []
	for t in training:
		t.days -= dt_days
		if t.days <= 0.0:
			trades[t.to] += t.workers / ADULT_SHARE
		else:
			still.append(t)
	training = still


func date_text() -> String:
	var d := int(day)
	var season: String = SEASONS[(d / DAYS_PER_SEASON) % SEASONS.size()]
	var year := d / (DAYS_PER_SEASON * SEASONS.size()) + 1
	return "Day %d of %s, Year %d" % [d % DAYS_PER_SEASON + 1, season, year]


func save_data() -> Dictionary:
	return {"day": day, "trades": trades, "training": training, "stock": stock}


func load_data(data: Dictionary) -> void:
	day = float(data.get("day", 0.0))
	var s: Dictionary = data.get("stock", {})
	for key in s:
		stock[key] = float(s[key])
	if data.has("trades"):
		for key in data.trades:
			trades[int(key)] = float(data.trades[key])
		training = []
		for t in data.get("training", []):
			training.append({"to": int(t.to), "workers": int(t.workers), "days": float(t.days)})
	elif data.has("population"):
		# Saves from before trades: share the people out like the starting village.
		var total := 0.0
		for trade in START_WORKERS:
			total += START_WORKERS[trade]
		for trade in START_WORKERS:
			trades[trade] = float(data.population) * START_WORKERS[trade] / total
