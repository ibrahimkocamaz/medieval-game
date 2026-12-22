class_name Estate
extends RefCounted
## The lord's household: the calendar, the people available for work and the stores.
## All numbers here are PROPOSED placeholders for experimenting.

const SECONDS_PER_DAY := 12.0  # real seconds per game day at 1x speed
const DAYS_PER_SEASON := 30
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const SPEEDS := [0, 1, 3, 10]  # paused, 1x, 3x, 10x

var day := 0.0  # days since the start
var speed_index := 1
var workers := 24
var stock := {"stone": 2500.0, "timber": 400.0}


func speed() -> int:
	return SPEEDS[speed_index]


func date_text() -> String:
	var d := int(day)
	var season: String = SEASONS[(d / DAYS_PER_SEASON) % SEASONS.size()]
	var year := d / (DAYS_PER_SEASON * SEASONS.size()) + 1
	return "Day %d of %s, Year %d" % [d % DAYS_PER_SEASON + 1, season, year]


func save_data() -> Dictionary:
	return {"day": day, "workers": workers, "stock": stock}


func load_data(data: Dictionary) -> void:
	day = float(data.get("day", 0.0))
	workers = int(data.get("workers", workers))
	var s: Dictionary = data.get("stock", {})
	for key in s:
		stock[key] = float(s[key])
