class_name Families
extends RefCounted
## THE FAMILY SYSTEM's numbers, all in one place (Ibrahim's family doc, 25 Dec 2026). Commoners are counted in whole
## families: 1 family = 3 adults = 1 living space = 1 job slot. No children, elders, ageing, births or deaths for
## commoners (nobles are a separate system, later). People are always families x 3 (Estate stores families only).
## [ML] = taken from Manor Lords, [OURS] = a starting value to tune after playtesting.
## Build order (his doc): 1 houses + settlers (DONE), 2 jobs, 3 food + fuel, 4 fields, 5 militia.

const PEOPLE_PER_FAMILY := 3  # [ML]

## --- Houses ---
const HOUSE_SQUARES_PER_FAMILY := 12  # [OURS] floor squares (2 m each) per living space: 3 x 4 squares = 6 x 8 m
const MAX_FAMILIES_PER_HOUSE := 4  # [ML] a plot, an extension, level 3 doubles it
const MIN_HOUSE_WIDTH := 3  # [OURS] narrower than 3 squares is never a house
const CAMP_FAMILIES := 5  # the camp holds the starting families until there are houses

## --- Settlers ---
const START_FAMILIES := 5  # [ML count; ours are 3 people each] = 15 people in the camp
## Families a month by approval, checked on day 1 of each month: [lowest approval, families]. [ML]
const SETTLERS := [[75.0, 2], [50.0, 1], [25.0, 0], [0.0, -1]]
const FIRST_YEAR_MONTHS := 12  # [ML] for the first 12 months ...
const FIRST_YEAR_BONUS := 1  # ... +1 family a month when approval is at least FIRST_YEAR_APPROVAL [ML; 50% is OURS]
const FIRST_YEAR_APPROVAL := 50.0

## --- Food and fuel (step 3) ---
## UNITS: the game keeps 1 food = one person for one day; a month is 10 days. So the doc's "1 food per family per
## month" = 3 people x 10 days = DOC_FOOD (30) of ours. Every doc food number below is x DOC_FOOD in the game.
const DOC_FOOD := 30.0
const FOOD_PER_FAMILY_MONTH := 1.0  # [ML] doc units (= 30 game food: Economy.FOOD_PER_PERSON 1 a day)
const FUEL_PER_FAMILY_MONTH := 1.0  # timber burned (no separate firewood, Ibrahim 25 Dec); x2 in Dec, Jan, Feb [OURS]
const FUEL_WINTER := 2.0  # = 15 timber a family a year
const HUNT_PER_FAMILY_MONTH := 4.0  # [OURS] doc units = 120 game meat a month; the hut's 2 families = the ground's cap of 8
const FORAGE_PER_FAMILY_MONTH := 5.0  # [OURS] doc units, April to September only
const FORAGE_MONTHS := [1, 2, 3, 4, 5, 6]  # April .. September (month 0 = March)
const FORAGE_PER_FOREST_SQUARE_MONTH := 1.0 / 30.0  # doc units: 1 a month per 30 forest squares within 12 squares
## Stock targets checked in autumn (doc: on 1 November): food months, wood per family.
const FOOD_MONTHS_TARGET := 6  # [ML] when the village also hunts, forages or fishes
const FOOD_MONTHS_FARMING_ONLY := 10  # the next harvest is in September
const FUEL_TARGET := 9.0  # [OURS] timber per family, November to April

## --- Fields ---
const FIELD_SQUARES_PER_FAMILY := 120  # [OURS] 1 person works 40 squares
const FIELD_YIELD := 0.4  # [OURS] doc food per worked square per year, x fertility (= 12 game food)
const SOLDIERS_PER_FAMILY := 2  # [ML] militia; output while away = (3 - away) / 3 (Ibrahim 25 Dec)


static func people(families: int) -> int:
	return families * PEOPLE_PER_FAMILY


## A need written in people becomes whole families, rounded up: a task is never planned short.
static func for_people(n: int) -> int:
	return ceili(float(n) / PEOPLE_PER_FAMILY)


## Living spaces of a house piece from its floor (rounded down: a house never holds more than it has room for).
static func living_spaces(key: String) -> int:
	var piece: Dictionary = Blueprints.CATALOG.get(key, {})
	if piece.get("camp", false):
		return CAMP_FAMILIES
	if not piece.has("homes"):
		return 0
	var s: Vector2i = Blueprints.size(key, 0)
	if mini(s.x, s.y) < MIN_HOUSE_WIDTH:
		return 0
	var squares: int = Blueprints.cells(key, 0).size()
	return mini(MAX_FAMILIES_PER_HOUSE, squares / HOUSE_SQUARES_PER_FAMILY)


## Families arriving (or, below 0, leaving) this month at this approval; `month` counts from 0 at the start.
static func settlers(approval: float, month: int) -> int:
	var n := 0
	for row in SETTLERS:
		if approval >= row[0]:
			n = row[1]
			break
	if month < FIRST_YEAR_MONTHS and approval >= FIRST_YEAR_APPROVAL:
		n += FIRST_YEAR_BONUS
	return n
