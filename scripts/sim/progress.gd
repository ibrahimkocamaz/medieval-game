class_name Progress
extends RefCounted
## Progressive building (Ibrahim 25 Dec): the build menu starts with only the camp and opens
## stage by stage. Locked pieces and tools are not shown at all ("dont gray it out, better if they
## be shown progressively"); a toast names what is new. Stages never close again (Estate.stage).
## The manor hall waits for a hamlet of 7 families (was 20 people; Ibrahim: "absurd that we build manor immediately").
## All numbers are PROPOSED.

signal opened(stage: int, names: PackedStringArray)

const NAMES := ["Arrival", "Camp", "Hamlet", "Village", "Small town", "Town"]
## What each stage needs (besides the one before): families (Ibrahim 25 Dec family system), and a piece that must stand.
const NEEDS := [
	{},
	{"camp": true},
	{"families": 7},
	{"families": 12, "built": "manor_hall"},
	{"families": 20, "built": "manor_guardroom"},
	{"families": 40},
]
## The stage a piece opens at (pieces not listed: always, e.g. palisade gates made by roads).
const PIECES := {
	"camp": 0,
	"woodcutter": 1, "forager_hut": 1, "hunter": 1, "cottage": 1, "well": 1,
	"manor_hall": 2, "manor_chamber": 2, "manor_storeroom": 2, "manor_kitchen": 2,
	"house": 2, "granary": 2, "storehouse": 2, "sawpit": 2, "quarry": 2, "fisher_hut": 2, "forester": 2,
	"sheepfold": 2, "pigsty": 2, "garden": 2,
	"windmill": 3, "bakery": 3, "brewery": 3, "tavern": 3, "chapel": 3, "longhouse": 3,
	"workshop": 3, "mine": 3, "charcoal": 3, "bloomery": 3, "clay_pit": 3, "brick_kiln": 3,
	"tannery": 3, "weaver": 3, "tailor": 3, "cowshed": 3, "cart_shed": 3, "market_square": 3, "stockyard": 3,
	"manor_guardroom": 3, "manor_solar": 3, "manor_chapel": 3,
	"barracks": 4, "armoury": 4, "training_yard": 4, "archery_range": 4,
	"weaponsmith": 4, "bowyer": 4, "carpenter": 4, "armourer": 4,
	"postern": 4, "gate": 4, "large_gate": 4, "turret": 4, "round_tower": 4, "square_tower": 4, "half_tower": 4,
	"church": 5, "townhouse": 5, "hall": 5, "watermill": 5, "gatehouse": 5, "great_tower": 5,
}
## The stage a planning tool (by the plan it paints) opens at; Select, Building, Erase and
## Demolish are always there.
const TOOLS := {
	Territory.Plan.ROAD: 1, Territory.Plan.FIELD: 1,
	Territory.Plan.PASTURE: 2, Territory.Plan.ZONE: 2, Territory.Plan.PALISADE: 2,
	Territory.Plan.WALL: 4, Territory.Plan.GATE: 4, Territory.Plan.TOWER: 4,
}

var estate: Estate
var territory: Territory


func _init(e: Estate, t: Territory) -> void:
	estate = e
	territory = t


func stage() -> int:
	return estate.stage


func stage_name() -> String:
	return NAMES[clampi(estate.stage, 0, NAMES.size() - 1)]


## Whether this piece is offered in the build menu now.
func piece_open(key: String) -> bool:
	if key == "camp":
		return territory.manor_id() == 0  # only until the camp is made
	var piece: Dictionary = Blueprints.CATALOG.get(key, {})
	if piece.get("manor", "") == "room" and not territory.has_preset("manor_hall"):
		return false  # rooms only once there is a hall to build them onto
	return estate.stage >= int(PIECES.get(key, 0))


func tool_open(plan: int) -> bool:
	return estate.stage >= int(TOOLS.get(plan, 0))


## What the next stage still needs, e.g. "Hamlet: 7 families (you have 5)".
func next_text() -> String:
	var next := estate.stage + 1
	if next >= NEEDS.size():
		return ""
	var need: Dictionary = NEEDS[next]
	var parts := PackedStringArray()
	if need.has("camp"):
		parts.append("make camp")
	if need.has("families"):
		parts.append("%d people (you have %d)" % [Families.people(int(need.families)), estate.people()])
	if need.has("built"):
		parts.append("a %s" % Blueprints.CATALOG[need.built].name.to_lower())
	return "%s: %s" % [NAMES[next], ", ".join(parts)]


## Opens every stage whose needs are met (one after another); toasts through `opened`.
func update() -> void:
	while estate.stage + 1 < NEEDS.size() and _met(NEEDS[estate.stage + 1]):
		estate.stage += 1
		var names := PackedStringArray()
		for key in PIECES:
			if int(PIECES[key]) == estate.stage:
				names.append(Blueprints.CATALOG[key].name)
		opened.emit(estate.stage, names)


func _met(need: Dictionary) -> bool:
	if need.has("camp") and territory.manor_id() == 0:
		return false
	if need.has("families") and estate.families < int(need.families):
		return false
	if need.has("built"):
		var found := false
		for id in territory.piece_ids():
			if territory.preset_of(id) == need.built and territory.is_piece_built(id):
				found = true
		if not found:
			return false
	return true
