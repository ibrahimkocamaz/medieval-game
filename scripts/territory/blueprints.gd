class_name Blueprints
extends RefCounted
## Ready-made gates, towers and buildings the lord can place (a test set; add more freely).
## Footprints are written as rows of squares, '#' = used. At rotation 0 a half-round
## tower's flat side faces north (up on the planning table); R turns pieces 90 degrees clockwise.
## "type" is the building type (index into Territory.BUILDING_TYPES), which sets its look.

const CATALOG := {
	# Gates: the long side goes along the wall.
	"postern": {"name": "Postern gate", "kind": Territory.Plan.GATE, "rows": ["#"]},
	"gate": {"name": "Gate", "kind": Territory.Plan.GATE, "rows": ["##"]},
	"large_gate": {"name": "Large gate", "kind": Territory.Plan.GATE, "rows": ["###"]},
	"gatehouse": {"name": "Gatehouse", "kind": Territory.Plan.GATE, "tall": true, "rows": ["###", "###"]},
	# Towers.
	"turret": {"name": "Turret", "kind": Territory.Plan.TOWER, "shape": "round", "rows": ["##", "##"]},
	"round_tower": {"name": "Round tower", "kind": Territory.Plan.TOWER, "shape": "round", "rows": ["###", "###", "###"]},
	"great_tower": {"name": "Great tower", "kind": Territory.Plan.TOWER, "shape": "round", "rows": ["####", "####", "####", "####"]},
	"square_tower": {"name": "Square tower", "kind": Territory.Plan.TOWER, "shape": "square", "rows": ["###", "###", "###"]},
	"half_tower": {"name": "Half-round tower", "kind": Territory.Plan.TOWER, "shape": "half", "rows": ["###", "###"]},
	# Buildings.
	"cottage": {"name": "Cottage", "kind": Territory.Plan.BUILDING, "type": 0, "rows": ["##", "##", "##"]},
	"house": {"name": "House", "kind": Territory.Plan.BUILDING, "type": 0, "rows": ["###", "###", "###", "###"]},
	"longhouse": {"name": "Longhouse", "kind": Territory.Plan.BUILDING, "type": 0, "rows": ["#######", "#######", "#######"]},
	"workshop": {"name": "Workshop", "kind": Territory.Plan.BUILDING, "type": 3, "rows": ["####", "####", "####", "####"]},
	"storehouse": {"name": "Storehouse", "kind": Territory.Plan.BUILDING, "type": 2, "rows": ["######", "######", "######", "######"]},
	"barracks": {"name": "Barracks", "kind": Territory.Plan.BUILDING, "type": 1, "rows": ["#######", "#######", "##.....", "##....."]},
	"hall": {"name": "Great hall", "kind": Territory.Plan.BUILDING, "type": 4, "rows": ["#########", "#########", "#########", "#########", "#########"]},
	"chapel": {"name": "Chapel", "kind": Territory.Plan.BUILDING, "type": 5, "rows": ["..###..", "#######", "..###..", "..###..", "..###..", "..###.."]},
	# Workplaces (see Economy.WORKPLACES): best placed near forest or rock.
	"forager_hut": {"name": "Forager's hut", "kind": Territory.Plan.BUILDING, "type": 6, "rows": ["##", "##"]},
	"woodcutter": {"name": "Woodcutter's lodge", "kind": Territory.Plan.BUILDING, "type": 7, "rows": ["###", "###"]},
	"quarry": {"name": "Quarry", "kind": Territory.Plan.BUILDING, "type": 8, "rows": ["####", "####", "####"]},
	"mine": {"name": "Mine", "kind": Territory.Plan.BUILDING, "type": 9, "rows": ["###", "###", "###"]},
	"granary": {"name": "Granary", "kind": Territory.Plan.BUILDING, "type": 10, "rows": ["####", "####", "####"]},
	# Barns: never placed alone. Each comes with the pasture rectangle the lord drags out
	# (Pasture tool), on its edge; "animal" says what is kept there (see Economy.ANIMALS).
	"sheepfold": {"name": "Sheepfold", "kind": Territory.Plan.BUILDING, "tool": Territory.Plan.PASTURE, "type": 11, "animal": "sheep", "rows": ["####", "####"]},
	"cowshed": {"name": "Cowshed", "kind": Territory.Plan.BUILDING, "tool": Territory.Plan.PASTURE, "type": 11, "animal": "cattle", "rows": ["#####", "#####", "#####"]},
	"pigsty": {"name": "Pigsty", "kind": Territory.Plan.BUILDING, "tool": Territory.Plan.PASTURE, "type": 11, "animal": "pigs", "rows": ["###", "###"]},
}

## The pieces offered for each tool, in this order.
const ORDER := {
	Territory.Plan.GATE: ["postern", "gate", "large_gate", "gatehouse"],
	Territory.Plan.TOWER: ["turret", "round_tower", "great_tower", "square_tower", "half_tower"],
	Territory.Plan.BUILDING: ["cottage", "house", "longhouse", "workshop", "storehouse", "barracks", "hall", "chapel",
			"granary", "forager_hut", "woodcutter", "quarry", "mine"],
	Territory.Plan.PASTURE: ["sheepfold", "cowshed", "pigsty"],
}

const DIRECTIONS := ["north", "east", "south", "west"]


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


static func size(key: String, rot: int) -> Vector2i:
	var rows: Array = CATALOG[key].rows
	var s := Vector2i(rows[0].length(), rows.size())
	return Vector2i(s.y, s.x) if rot % 2 == 1 else s


## Direction of a half-round tower's flat side after rotation (north at rotation 0).
static func flat_side(rot: int) -> Vector2i:
	return [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT][rot % 4]
