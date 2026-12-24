class_name Blueprints
extends RefCounted
## Ready-made pieces the lord can place, what each one does, and how buildings look.
## Footprints are written as rows of squares, '#' = used. At rotation 0 a half-round
## tower's flat side faces north (up on the planning table); R turns pieces 90 degrees clockwise.
## "type" is the look (index into LOOKS).
## What a piece does (read by Economy, Military, WalkGrid):
##   "homes": people it houses          "work": {"job", "slots"} places for a job (Catalog.JOBS)
##   "soldiers": full-time soldier places  "storage": {"food"/"goods"/"arms": amount}
##   "serves": {"faith"/"water"/"drink": people}, staffed by its "work" job if it has one
##   "cost": building cost per square instead of the usual (Construction)
##   "door": side of the door at rotation 0 ("S" when not given; "none" = no door, e.g. a well)
##   "door_cell": the square of the door at rotation 0 (else the one nearest the middle on the door side)
##   "manor": "hall" (the one core, placed first) / "room" (must touch the manor); "camp": the start camp
##   "mood": satisfaction points  "keeps_food": spoiling x this  "tax_bonus": tax income + this share
## Every building has an inside (scripts/territory/interiors.gd), so sizes are life-size: a square is 2 m.
## Zones (kind ZONE) are rectangles the lord drags out, like pastures; "per" = squares per place.

## Looks: planning-table wash colour, and in 3D: walls, roof, wall height, timber framing /
## stone walls, and an "extra" (sails, chimney, ...). Saved by index: add new ones at the end.
const LOOKS := [
	{"name": "House", "wash": Color(0.8, 0.6, 0.32), "wall": Color(0.88, 0.82, 0.68), "roof": Color(0.74, 0.62, 0.34), "height": 3.2, "timber": true},
	{"name": "Barracks", "wash": Color(0.62, 0.3, 0.24), "roof": Color(0.56, 0.26, 0.18), "height": 4.0, "stone": true},
	{"name": "Storehouse", "wash": Color(0.55, 0.45, 0.3), "wall": Color(0.5, 0.37, 0.24), "roof": Color(0.36, 0.31, 0.28), "height": 4.5},
	{"name": "Workshop", "wash": Color(0.72, 0.55, 0.28), "wall": Color(0.82, 0.74, 0.6), "roof": Color(0.52, 0.3, 0.2), "height": 3.6, "timber": true, "extra": "chimney"},
	{"name": "Hall", "wash": Color(0.42, 0.38, 0.52), "roof": Color(0.33, 0.33, 0.37), "height": 6.0, "stone": true},
	{"name": "Chapel", "wash": Color(0.4, 0.48, 0.62), "roof": Color(0.4, 0.4, 0.45), "height": 5.5, "stone": true},
	{"name": "Hut", "wash": Color(0.5, 0.62, 0.3), "wall": Color(0.55, 0.43, 0.3), "roof": Color(0.66, 0.58, 0.36), "height": 2.4},
	{"name": "Lodge", "wash": Color(0.42, 0.5, 0.25), "wall": Color(0.46, 0.34, 0.22), "roof": Color(0.3, 0.26, 0.22), "height": 3.0},
	{"name": "Quarry", "wash": Color(0.55, 0.55, 0.55), "roof": Color(0.42, 0.33, 0.24), "height": 2.6, "stone": true},
	{"name": "Mine", "wash": Color(0.35, 0.33, 0.35), "roof": Color(0.28, 0.25, 0.23), "height": 3.2, "stone": true},
	{"name": "Granary", "wash": Color(0.82, 0.7, 0.3), "wall": Color(0.6, 0.47, 0.3), "roof": Color(0.72, 0.6, 0.3), "height": 4.0, "timber": true},
	{"name": "Barn", "wash": Color(0.62, 0.42, 0.24), "wall": Color(0.48, 0.33, 0.2), "roof": Color(0.7, 0.6, 0.36), "height": 3.0},
	# 12-
	{"name": "Mill", "wash": Color(0.85, 0.78, 0.5), "wall": Color(0.86, 0.8, 0.66), "roof": Color(0.45, 0.32, 0.22), "height": 5.0, "timber": true, "extra": "sails"},
	{"name": "Bakery", "wash": Color(0.86, 0.62, 0.36), "wall": Color(0.88, 0.8, 0.64), "roof": Color(0.6, 0.3, 0.2), "height": 3.2, "timber": true, "extra": "chimney"},
	{"name": "Brewery", "wash": Color(0.7, 0.5, 0.25), "wall": Color(0.62, 0.48, 0.32), "roof": Color(0.5, 0.36, 0.24), "height": 3.8, "extra": "chimney"},
	{"name": "Tavern", "wash": Color(0.78, 0.45, 0.25), "wall": Color(0.9, 0.84, 0.7), "roof": Color(0.55, 0.28, 0.18), "height": 4.4, "timber": true, "extra": "sign"},
	{"name": "Sawpit", "wash": Color(0.6, 0.5, 0.3), "wall": Color(0.5, 0.38, 0.25), "roof": Color(0.4, 0.3, 0.22), "height": 2.4, "extra": "open"},
	{"name": "Charcoal", "wash": Color(0.3, 0.28, 0.26), "wall": Color(0.4, 0.32, 0.24), "roof": Color(0.3, 0.27, 0.24), "height": 2.2, "extra": "mound"},
	{"name": "Smelter", "wash": Color(0.5, 0.3, 0.25), "roof": Color(0.3, 0.27, 0.25), "height": 3.0, "stone": true, "extra": "chimney"},
	{"name": "Forge", "wash": Color(0.45, 0.35, 0.35), "roof": Color(0.35, 0.3, 0.28), "height": 3.4, "stone": true, "extra": "chimney"},
	{"name": "Craft", "wash": Color(0.75, 0.6, 0.42), "wall": Color(0.86, 0.78, 0.62), "roof": Color(0.62, 0.5, 0.3), "height": 3.2, "timber": true},
	{"name": "Tannery", "wash": Color(0.55, 0.42, 0.28), "wall": Color(0.52, 0.4, 0.27), "roof": Color(0.45, 0.4, 0.3), "height": 3.0, "extra": "racks"},
	{"name": "Clay pit", "wash": Color(0.68, 0.45, 0.3), "wall": Color(0.55, 0.42, 0.3), "roof": Color(0.5, 0.42, 0.3), "height": 2.2, "extra": "open"},
	{"name": "Kiln", "wash": Color(0.72, 0.38, 0.26), "roof": Color(0.55, 0.3, 0.22), "height": 3.0, "stone": true, "extra": "chimney"},
	{"name": "Forester", "wash": Color(0.35, 0.55, 0.3), "wall": Color(0.5, 0.4, 0.27), "roof": Color(0.35, 0.42, 0.25), "height": 2.4},
	{"name": "Well", "wash": Color(0.35, 0.5, 0.7), "wall": Color(0.6, 0.58, 0.55), "roof": Color(0.45, 0.3, 0.2), "height": 0.9, "extra": "well"},
	{"name": "Church", "wash": Color(0.5, 0.52, 0.7), "roof": Color(0.35, 0.36, 0.42), "height": 7.0, "stone": true, "extra": "spire"},
	{"name": "Armoury", "wash": Color(0.5, 0.3, 0.3), "roof": Color(0.4, 0.25, 0.2), "height": 4.0, "stone": true},
	{"name": "Townhouse", "wash": Color(0.85, 0.55, 0.35), "wall": Color(0.92, 0.86, 0.72), "roof": Color(0.6, 0.32, 0.22), "height": 6.0, "timber": true},
	{"name": "Fisher", "wash": Color(0.4, 0.6, 0.7), "wall": Color(0.5, 0.42, 0.32), "roof": Color(0.62, 0.56, 0.38), "height": 2.4, "extra": "racks"},
	{"name": "Hunter", "wash": Color(0.45, 0.45, 0.25), "wall": Color(0.42, 0.32, 0.2), "roof": Color(0.32, 0.28, 0.2), "height": 2.8, "extra": "racks"},
	# 31- zones
	{"name": "Training yard", "wash": Color(0.72, 0.4, 0.3)},
	{"name": "Archery range", "wash": Color(0.65, 0.5, 0.3)},
	{"name": "Market square", "wash": Color(0.85, 0.65, 0.3)},
	{"name": "Stockyard", "wash": Color(0.6, 0.55, 0.45)},
	{"name": "Garden", "wash": Color(0.45, 0.62, 0.3)},
	# 36-
	{"name": "Cart shed", "wash": Color(0.6, 0.48, 0.3), "wall": Color(0.5, 0.38, 0.24), "roof": Color(0.5, 0.42, 0.3), "height": 3.0},
	# 37- the camp and the modular manor (Ibrahim 25 Dec)
	{"name": "Camp", "wash": Color(0.78, 0.7, 0.5), "roof": Color(0.82, 0.76, 0.6), "height": 2.0, "extra": "camp"},
	{"name": "Manor", "wash": Color(0.6, 0.36, 0.3), "wall": Color(0.7, 0.66, 0.6), "roof": Color(0.5, 0.28, 0.22), "height": 6.0, "stone": true, "extra": "chimney"},
	{"name": "Manor room", "wash": Color(0.66, 0.42, 0.34), "wall": Color(0.7, 0.66, 0.6), "roof": Color(0.55, 0.32, 0.25), "height": 5.0, "stone": true},
]

const STONE_HEAVY := {"days": 6.0, "stone": 6.0, "timber": 1.0}

const CATALOG := {
	# Gates: the long side goes along the wall.
	"postern": {"name": "Postern gate", "kind": Territory.Plan.GATE, "rows": ["#"]},
	"gate": {"name": "Gate", "kind": Territory.Plan.GATE, "rows": ["##"]},
	"large_gate": {"name": "Large gate", "kind": Territory.Plan.GATE, "rows": ["###"]},
	"gatehouse": {"name": "Gatehouse", "kind": Territory.Plan.GATE, "tall": true, "rows": ["###", "###"]},
	# Wooden gates in a palisade (made when a road crosses one).
	"palisade_postern": {"name": "Palisade gate", "kind": Territory.Plan.GATE, "wooden": true, "rows": ["#"],
			"cost": {"days": 1.0, "timber": 3.0}},
	"palisade_gate": {"name": "Palisade gate", "kind": Territory.Plan.GATE, "wooden": true, "rows": ["##"],
			"cost": {"days": 1.0, "timber": 3.0}},
	"palisade_large_gate": {"name": "Palisade gate", "kind": Territory.Plan.GATE, "wooden": true, "rows": ["###"],
			"cost": {"days": 1.0, "timber": 3.0}},
	# Towers.
	"turret": {"name": "Turret", "kind": Territory.Plan.TOWER, "shape": "round", "rows": ["##", "##"]},
	"round_tower": {"name": "Round tower", "kind": Territory.Plan.TOWER, "shape": "round", "rows": ["###", "###", "###"]},
	"great_tower": {"name": "Great tower", "kind": Territory.Plan.TOWER, "shape": "round", "rows": ["####", "####", "####", "####"]},
	"square_tower": {"name": "Square tower", "kind": Territory.Plan.TOWER, "shape": "square", "rows": ["###", "###", "###"]},
	"half_tower": {"name": "Half-round tower", "kind": Territory.Plan.TOWER, "shape": "half", "rows": ["###", "###"]},
	# Homes.
	"cottage": {"name": "Cottage", "kind": Territory.Plan.BUILDING, "type": 0, "homes": 6, "rows": ["####", "####", "####"]},
	"house": {"name": "House", "kind": Territory.Plan.BUILDING, "type": 0, "homes": 8, "rows": ["#####", "#####", "#####", "#####"]},
	"longhouse": {"name": "Longhouse", "kind": Territory.Plan.BUILDING, "type": 0, "homes": 14, "rows": ["#########", "#########", "#########", "#########"]},
	"townhouse": {"name": "Townhouse", "kind": Territory.Plan.BUILDING, "type": 28, "homes": 12, "rows": ["####", "####", "####", "####", "####"],
			"cost": {"days": 4.0, "stone": 2.0, "timber": 2.0, "planks": 3.0}},
	# Food.
	"granary": {"name": "Granary", "kind": Territory.Plan.BUILDING, "type": 10, "storage": {"food": 6000}, "rows": ["#####", "#####", "#####", "#####"]},
	"windmill": {"name": "Windmill", "kind": Territory.Plan.BUILDING, "type": 12, "work": {"job": "miller", "slots": 2}, "rows": ["###", "###", "###"],
			"cost": {"days": 4.0, "stone": 1.0, "timber": 3.0, "planks": 3.0}},
	"watermill": {"name": "Watermill", "kind": Territory.Plan.BUILDING, "type": 12, "work": {"job": "miller", "slots": 3}, "near": "water",
			"rows": ["#####", "#####", "#####", "#####"], "cost": {"days": 4.0, "stone": 2.0, "timber": 3.0, "planks": 3.0}},
	"bakery": {"name": "Bakery", "kind": Territory.Plan.BUILDING, "type": 13, "work": {"job": "baker", "slots": 2}, "rows": ["####", "####", "####"],
			"cost": {"days": 3.0, "stone": 1.0, "timber": 2.0, "bricks": 2.0}},
	"brewery": {"name": "Brewery", "kind": Territory.Plan.BUILDING, "type": 14, "work": {"job": "brewer", "slots": 2}, "rows": ["#####", "#####", "#####", "#####"]},
	"forager_hut": {"name": "Forager's hut", "kind": Territory.Plan.BUILDING, "type": 6, "work": {"job": "forager", "slots": 3}, "rows": ["###", "###", "###"]},
	"fisher_hut": {"name": "Fisher's hut", "kind": Territory.Plan.BUILDING, "type": 29, "work": {"job": "fisher", "slots": 2}, "rows": ["###", "###", "###"]},
	"hunter": {"name": "Hunter's lodge", "kind": Territory.Plan.BUILDING, "type": 30, "work": {"job": "hunter", "slots": 2}, "rows": ["####", "####", "####"]},
	# Land.
	"woodcutter": {"name": "Woodcutter's lodge", "kind": Territory.Plan.BUILDING, "type": 7, "work": {"job": "woodcutter", "slots": 4}, "rows": ["####", "####", "####"]},
	"forester": {"name": "Forester's hut", "kind": Territory.Plan.BUILDING, "type": 24, "work": {"job": "forester", "slots": 2}, "rows": ["###", "###", "###"]},
	"quarry": {"name": "Quarry", "kind": Territory.Plan.BUILDING, "type": 8, "work": {"job": "quarryman", "slots": 6}, "rows": ["#####", "#####", "#####", "#####"]},
	"mine": {"name": "Mine", "kind": Territory.Plan.BUILDING, "type": 9, "work": {"job": "miner", "slots": 4}, "rows": ["####", "####", "####"]},
	"clay_pit": {"name": "Clay pit", "kind": Territory.Plan.BUILDING, "type": 22, "work": {"job": "clay_digger", "slots": 3}, "rows": ["#####", "#####", "#####", "#####"]},
	# Materials.
	"storehouse": {"name": "Storehouse", "kind": Territory.Plan.BUILDING, "type": 2, "storage": {"goods": 1000}, "rows": ["########", "########", "########", "########", "########"]},
	"sawpit": {"name": "Sawpit", "kind": Territory.Plan.BUILDING, "type": 16, "work": {"job": "sawyer", "slots": 2}, "rows": ["#####", "#####", "#####"]},
	"charcoal": {"name": "Charcoal burner", "kind": Territory.Plan.BUILDING, "type": 17, "work": {"job": "charcoal_burner", "slots": 2}, "rows": ["####", "####", "####", "####"]},
	"bloomery": {"name": "Smelter", "kind": Territory.Plan.BUILDING, "type": 18, "work": {"job": "smelter", "slots": 2}, "rows": ["####", "####", "####"],
			"cost": {"days": 3.0, "stone": 4.0, "timber": 1.0}},
	"brick_kiln": {"name": "Brick kiln", "kind": Territory.Plan.BUILDING, "type": 23, "work": {"job": "brickmaker", "slots": 2}, "rows": ["#####", "#####", "#####", "#####"],
			"cost": {"days": 3.0, "stone": 3.0, "timber": 1.0}},
	# Crafts.
	"workshop": {"name": "Smithy", "kind": Territory.Plan.BUILDING, "type": 3, "work": {"job": "smith", "slots": 3}, "rows": ["#####", "#####", "#####", "#####"]},
	"tannery": {"name": "Tannery", "kind": Territory.Plan.BUILDING, "type": 21, "work": {"job": "tanner", "slots": 2}, "rows": ["#####", "#####", "#####", "#####"]},
	"weaver": {"name": "Weaver", "kind": Territory.Plan.BUILDING, "type": 20, "work": {"job": "weaver", "slots": 2}, "rows": ["####", "####", "####", "####"]},
	"tailor": {"name": "Tailor", "kind": Territory.Plan.BUILDING, "type": 20, "work": {"job": "tailor", "slots": 2}, "rows": ["####", "####", "####"]},
	# Arms.
	"weaponsmith": {"name": "Weaponsmith", "kind": Territory.Plan.BUILDING, "type": 19, "work": {"job": "weaponsmith", "slots": 2}, "rows": ["#####", "#####", "#####", "#####"]},
	"bowyer": {"name": "Bowyer", "kind": Territory.Plan.BUILDING, "type": 20, "work": {"job": "bowyer", "slots": 2}, "rows": ["####", "####", "####"]},
	"carpenter": {"name": "Carpenter", "kind": Territory.Plan.BUILDING, "type": 20, "work": {"job": "carpenter", "slots": 2}, "rows": ["#####", "#####", "#####"]},
	"armourer": {"name": "Armourer", "kind": Territory.Plan.BUILDING, "type": 19, "work": {"job": "armourer", "slots": 2}, "rows": ["#####", "#####", "#####", "#####"]},
	"armoury": {"name": "Armoury", "kind": Territory.Plan.BUILDING, "type": 27, "storage": {"arms": 150}, "rows": ["######", "######", "######", "######"],
			"cost": {"days": 4.0, "stone": 5.0, "timber": 1.0}},
	"barracks": {"name": "Barracks", "kind": Territory.Plan.BUILDING, "type": 1, "soldiers": 20, "rows": ["#########", "#########", "#########", "###......", "###......"]},
	# Town.
	"well": {"name": "Well", "kind": Territory.Plan.BUILDING, "type": 25, "serves": {"water": 50}, "door": "none", "rows": ["#"],
			"cost": {"days": 2.0, "stone": 4.0}},
	"chapel": {"name": "Chapel", "kind": Territory.Plan.BUILDING, "type": 5, "work": {"job": "priest", "slots": 1}, "serves": {"faith": 60}, "door_cell": Vector2i(3, 5),
			"rows": ["..###..", "#######", "..###..", "..###..", "..###..", "..###.."]},
	"church": {"name": "Church", "kind": Territory.Plan.BUILDING, "type": 26, "work": {"job": "priest", "slots": 2}, "serves": {"faith": 220}, "door_cell": Vector2i(5, 7),
			"rows": ["....###....", "###########", "###########", "....###....", "....###....", "....###....", "....###....", "....###...."],
			"cost": {"days": 8.0, "stone": 8.0, "timber": 2.0, "bricks": 2.0}},
	"cart_shed": {"name": "Cart shed", "kind": Territory.Plan.BUILDING, "type": 36, "work": {"job": "carter", "slots": 3},
			"rows": ["#####", "#####", "#####"], "cost": {"days": 2.0, "timber": 3.0, "planks": 2.0}},
	"tavern": {"name": "Tavern", "kind": Territory.Plan.BUILDING, "type": 15, "work": {"job": "innkeeper", "slots": 2}, "serves": {"drink": 80},
			"rows": ["######", "######", "######", "######"], "cost": {"days": 3.0, "timber": 2.0, "planks": 3.0}},
	"hall": {"name": "Great hall", "kind": Territory.Plan.BUILDING, "type": 4, "homes": 8, "hall": true,
			"rows": ["###########", "###########", "###########", "###########", "###########", "###########", "###########"]},
	# The start (Ibrahim 25 Dec: the lord lost his home; a handful of people, a cart of supplies):
	# the camp they arrive with (tents and the cart), placed where the lord likes; set up at once.
	"camp": {"name": "Camp", "kind": Territory.Plan.BUILDING, "type": 37, "homes": 10, "camp": true, "manor": "camp",
			"storage": {"food": 1500, "goods": 400, "arms": 20}, "serves": {"water": 12}, "rows": ["#####", "#####", "#####", "#####"]},
	# The MODULAR MANOR: the hall comes first (only one); rooms must be built onto the manor
	# (sharing a side with the hall or another room). "manor": "hall" / "room".
	"manor_hall": {"name": "Manor hall", "kind": Territory.Plan.BUILDING, "type": 38, "manor": "hall", "homes": 10,
			"storage": {"food": 1000, "goods": 300, "arms": 20}, "serves": {"water": 20}, "rows": ["######", "######", "######", "######"],
			"cost": {"days": 4.0, "stone": 2.0, "timber": 2.0}},
	"manor_chamber": {"name": "Lord's chamber", "kind": Territory.Plan.BUILDING, "type": 39, "manor": "room", "homes": 4, "mood": 3.0,
			"rows": ["###", "###", "###"], "cost": {"days": 3.0, "stone": 2.0, "timber": 2.0}},
	"manor_storeroom": {"name": "Storeroom", "kind": Territory.Plan.BUILDING, "type": 39, "manor": "room",
			"storage": {"food": 1500, "goods": 400}, "rows": ["####", "####", "####"], "cost": {"days": 3.0, "stone": 2.0, "timber": 2.0}},
	"manor_kitchen": {"name": "Kitchen", "kind": Territory.Plan.BUILDING, "type": 39, "manor": "room", "keeps_food": 0.6,
			"rows": ["###", "###", "###"], "cost": {"days": 3.0, "stone": 2.0, "timber": 2.0}},
	"manor_guardroom": {"name": "Guard room", "kind": Territory.Plan.BUILDING, "type": 39, "manor": "room", "soldiers": 6,
			"storage": {"arms": 30}, "rows": ["####", "####", "####"], "cost": {"days": 3.0, "stone": 3.0, "timber": 1.0}},
	"manor_chapel": {"name": "Manor chapel", "kind": Territory.Plan.BUILDING, "type": 39, "manor": "room", "serves": {"faith": 25},
			"rows": ["###", "###", "###", "###"], "cost": {"days": 3.0, "stone": 3.0, "timber": 1.0}},
	"manor_solar": {"name": "Solar", "kind": Territory.Plan.BUILDING, "type": 39, "manor": "room", "tax_bonus": 0.1,
			"rows": ["###", "###", "###"], "cost": {"days": 3.0, "stone": 2.0, "timber": 2.0, "planks": 1.0}},
	# Barns: never placed alone. Each comes with the pasture rectangle the lord drags out
	# (Pasture tool), on its edge; "animal" says what is kept there (see Catalog.ANIMALS).
	"sheepfold": {"name": "Sheepfold", "kind": Territory.Plan.BUILDING, "tool": Territory.Plan.PASTURE, "type": 11, "animal": "sheep",
			"work": {"job": "herder", "slots": 2}, "rows": ["####", "####", "####"]},
	"cowshed": {"name": "Cowshed", "kind": Territory.Plan.BUILDING, "tool": Territory.Plan.PASTURE, "type": 11, "animal": "cattle",
			"work": {"job": "herder", "slots": 2}, "rows": ["#####", "#####", "#####", "#####"]},
	"pigsty": {"name": "Pigsty", "kind": Territory.Plan.BUILDING, "tool": Territory.Plan.PASTURE, "type": 11, "animal": "pigs",
			"work": {"job": "herder", "slots": 2}, "rows": ["###", "###", "###"]},
	# Zones: dragged out as rectangles of any size (at least "min"); "per" = squares per place.
	"training_yard": {"name": "Training yard", "kind": Territory.Plan.ZONE, "type": 31, "min": Vector2i(4, 4), "trains": "training_yard", "per": 4, "rows": ["#"]},
	"archery_range": {"name": "Archery range", "kind": Territory.Plan.ZONE, "type": 32, "min": Vector2i(3, 8), "trains": "archery_range", "per": 6, "rows": ["#"]},
	"market_square": {"name": "Market square", "kind": Territory.Plan.ZONE, "type": 33, "min": Vector2i(5, 5), "market": true, "rows": ["#"]},
	"stockyard": {"name": "Stockyard", "kind": Territory.Plan.ZONE, "type": 34, "min": Vector2i(3, 3), "storage_per_square": {"goods": 40}, "rows": ["#"]},
	"garden": {"name": "Vegetable garden", "kind": Territory.Plan.ZONE, "type": 35, "min": Vector2i(3, 3), "work": {"job": "gardener"}, "per": 6, "rows": ["#"]},
}

## What each piece is for, in one sentence, for the building list (Ibrahim 25 Dec: "the buildings
## should show what they are for at the build menu, also how much they cost").
const ABOUT := {
	"postern": "A narrow door through a wall, one square wide.",
	"gate": "A gate through a wall, two squares wide.",
	"large_gate": "A wide gate for carts, three squares.",
	"gatehouse": "A strong gate with towers on both sides.",
	"turret": "A small round tower on the wall.",
	"round_tower": "A round tower: covers the wall on both sides.",
	"great_tower": "A big round tower, the strongest point of a wall.",
	"square_tower": "A square tower on the wall.",
	"half_tower": "A tower that juts out of the wall, flat side inside.",
	"camp": "Where your people first live: tents and the supply cart. It packs up by itself later.",
	"manor_hall": "The heart of your manor: the lord's household lives and eats here. Build rooms onto it.",
	"manor_chamber": "Private rooms for the lord's family: more homes and happier people.",
	"manor_storeroom": "Cellars and shelves for the manor: much more food and goods storage.",
	"manor_kitchen": "Cooks for the household: food in store spoils more slowly.",
	"manor_guardroom": "Bunks and an arms rack: places for full-time soldiers and arms storage.",
	"manor_chapel": "A small chapel in the manor: faith for a few people, no priest needed.",
	"manor_solar": "The lord's private room where the accounts are kept: more tax income.",
	"cottage": "A small home for one or two families.",
	"house": "A family home.",
	"longhouse": "A long home for several families, with a byre at one end.",
	"townhouse": "A tall stone and timber home with a shop at the front.",
	"hall": "A great hall: homes, more tax and happier people.",
	"granary": "Stores food: grain, flour, meat, bread and more.",
	"windmill": "Millers grind grain into flour.",
	"watermill": "Millers grind grain into flour, faster; must stand by water.",
	"bakery": "Bakers make bread from flour.",
	"brewery": "Brewers make ale from grain.",
	"forager_hut": "Foragers gather berries and roots in the forest.",
	"fisher_hut": "Fishers catch fish; must stand by water.",
	"hunter": "Hunters bring meat and hides from the forest.",
	"woodcutter": "Woodcutters fell trees for timber.",
	"forester": "Foresters plant young trees so the forest grows back.",
	"quarry": "Quarrymen cut stone; best near rock.",
	"mine": "Miners dig iron ore; must stand by an iron vein.",
	"clay_pit": "Clay diggers dig clay by the river banks.",
	"storehouse": "Stores goods: timber, stone, tools, iron and more.",
	"sawpit": "Sawyers saw timber into planks.",
	"charcoal": "Charcoal burners turn timber into charcoal (needed to smelt iron).",
	"bloomery": "Smelters turn iron ore and charcoal into iron.",
	"brick_kiln": "Brickmakers fire clay into bricks.",
	"workshop": "Smiths make tools from iron and timber; tools make everyone work faster.",
	"tannery": "Tanners turn hides into leather.",
	"weaver": "Weavers make cloth from wool.",
	"tailor": "Tailors make clothes from cloth.",
	"weaponsmith": "Makes spears from iron and timber (when ordered, Orders page).",
	"bowyer": "Makes bows from timber (when ordered).",
	"carpenter": "Makes shields from planks and leather (when ordered).",
	"armourer": "Makes mail from iron (when ordered).",
	"armoury": "Stores arms: spears, shields, bows and mail.",
	"barracks": "Places for full-time soldiers.",
	"well": "Clean water for the people around it.",
	"chapel": "Faith for your people; needs a priest.",
	"church": "Faith for many people; needs priests.",
	"cart_shed": "Carters with handcarts carry big loads along the roads.",
	"tavern": "Ale for your people; needs innkeepers.",
	"sheepfold": "Sheep give wool, meat and hides; comes with its pasture.",
	"cowshed": "Cattle give meat, hides and milk; comes with its pasture.",
	"pigsty": "Pigs breed fast and give meat; comes with its pasture.",
	"training_yard": "Where new spearmen and men-at-arms train before they serve.",
	"archery_range": "Where new archers train before they serve.",
	"market_square": "Merchants come here each season to buy and sell.",
	"stockyard": "Open-air storage for goods.",
	"garden": "Gardeners grow vegetables.",
}


## What a piece costs to build at rotation 0: {"days": worker-days, material: amount}.
## Zones and pastures: per square (they are dragged out); the camp is pitched for free.
static func build_cost(key: String) -> Dictionary:
	var piece: Dictionary = CATALOG[key]
	if piece.get("camp", false):
		return {}
	var squares: int = 1 if piece.kind == Territory.Plan.ZONE else cells(key, 0).size()
	var per: Dictionary = piece.get("cost", Construction.COST.get(piece.kind, {}))
	var out := {}
	for m in per:
		out[m] = per[m] * squares
	return out


## The pieces offered for each tool, in this order.
const ORDER := {
	Territory.Plan.GATE: ["postern", "gate", "large_gate", "gatehouse"],
	Territory.Plan.TOWER: ["turret", "round_tower", "great_tower", "square_tower", "half_tower"],
	Territory.Plan.BUILDING: [
		"camp", "manor_hall", "manor_chamber", "manor_storeroom", "manor_kitchen", "manor_guardroom", "manor_chapel", "manor_solar",
		"cottage", "house", "longhouse", "townhouse", "well", "granary", "storehouse",
		"windmill", "watermill", "bakery", "brewery", "tavern",
		"forager_hut", "fisher_hut", "hunter", "woodcutter", "forester", "quarry", "mine", "clay_pit",
		"sawpit", "charcoal", "bloomery", "brick_kiln", "workshop", "tannery", "weaver", "tailor",
		"weaponsmith", "bowyer", "carpenter", "armourer", "armoury", "barracks", "chapel", "church", "hall", "cart_shed"],
	Territory.Plan.PASTURE: ["sheepfold", "cowshed", "pigsty"],
	Territory.Plan.ZONE: ["training_yard", "archery_range", "market_square", "stockyard", "garden"],
}

## The building picker shows buildings by group (each building in one group).
const CATEGORIES := {
	"Manor": ["camp", "manor_hall", "manor_chamber", "manor_storeroom", "manor_kitchen", "manor_guardroom", "manor_chapel", "manor_solar"],
	"Homes": ["cottage", "house", "longhouse", "townhouse", "hall"],
	"Food": ["granary", "windmill", "watermill", "bakery", "brewery", "forager_hut", "fisher_hut", "hunter"],
	"Land": ["woodcutter", "forester", "quarry", "mine", "clay_pit"],
	"Workshops": ["storehouse", "sawpit", "charcoal", "bloomery", "brick_kiln", "workshop", "tannery", "weaver", "tailor"],
	"Military": ["barracks", "armoury", "weaponsmith", "bowyer", "carpenter", "armourer"],
	"Town": ["well", "chapel", "church", "tavern", "cart_shed"],
}

const DIRECTIONS := ["north", "east", "south", "west"]
const DOOR_SIDES := {"N": Vector2i.UP, "E": Vector2i.RIGHT, "S": Vector2i.DOWN, "W": Vector2i.LEFT}


## The squares of a piece turned `rot` quarter turns clockwise, with (0, 0) at the top-left.
static func cells(key: String, rot: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var rows: Array = CATALOG[key].rows
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == "#":
				var c := Vector2i(x, y)
				for k in rot % 4:
					c = Vector2i(-c.y, c.x)  # quarter turn clockwise (y points down/south)
				out.append(c)
	var lo := Vector2i(1 << 20, 1 << 20)
	for c in out:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
	for k in out.size():
		out[k] -= lo
	return out


## Square c of the piece's rows (rotation 0) after turning the piece `rot` quarter turns.
static func turn_cell(key: String, rot: int, c: Vector2i) -> Vector2i:
	var s := size(key, 0)
	for k in rot % 4:
		c = Vector2i(s.y - 1 - c.y, c.x)
		s = Vector2i(s.y, s.x)
	return c


static func size(key: String, rot: int) -> Vector2i:
	var rows: Array = CATALOG[key].rows
	var s := Vector2i(rows[0].length(), rows.size())
	return Vector2i(s.y, s.x) if rot % 2 == 1 else s


## Direction of a half-round tower's flat side after rotation (north at rotation 0).
static func flat_side(rot: int) -> Vector2i:
	return [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT][rot % 4]


## The side a piece's door faces after rotation.
static func door_side(key: String, rot: int) -> Vector2i:
	var d: Vector2i = DOOR_SIDES.get(CATALOG.get(key, {}).get("door", "S"), Vector2i.DOWN)
	for k in rot % 4:
		d = Vector2i(-d.y, d.x)
	return d


static func has_door(key: String) -> bool:
	return CATALOG.get(key, {}).get("door", "S") != "none"


static func look(type: int) -> Dictionary:
	return LOOKS[type] if type >= 0 and type < LOOKS.size() else LOOKS[0]


## Where the job of a workplace needs to be (forest, rock, iron, water, clay), or "".
static func site_need(key: String) -> String:
	var piece: Dictionary = CATALOG.get(key, {})
	if piece.has("near"):
		return piece.near
	var job: Dictionary = Catalog.JOBS.get(piece.get("work", {}).get("job", ""), {})
	return job.get("land", job.get("near", ""))
