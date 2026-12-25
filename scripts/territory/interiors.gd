class_name Interiors
extends RefCounted
## The inside of every building (Ibrahim 25 Dec: "every building will have interior. and people
## wont wait outside"): a ready-made furnished floor plan per building type, turned with the piece.
## Layouts are written for rotation 0 in metres from the footprint's top-left corner (x east,
## y south; a square is 2 m), with the door on the south side, in the square nearest the middle
## (or the blueprint's "door_cell"); the strip in front of the door is kept clear.
## Each entry: [kind, x, y, width, height]. What a kind is used for (USES) gives people their
## spots: beds to sleep in, benches and hearths to sit at, workstations, stores to put goods.
## Drawn by InteriorView; VillagerView walks people in through the door to their spot.

## kind -> what people do there. Kinds not listed are only furniture.
const USES := {
	"bed": "sleep", "pallet": "sleep", "bunk": "sleep",
	"bench": "sit", "pew": "sit", "hearth": "sit", "table": "sit", "chair": "sit",
	"forge": "work", "anvil": "work", "oven": "work", "millstone": "work", "loom": "work", "spin": "work",
	"kettle": "work", "vat": "work", "workbench": "work", "block": "work", "pit": "work", "mound": "work",
	"furnace": "work", "kiln": "work", "grindstone": "work", "counter": "work", "altar": "work",
	"stonebench": "work", "tanvat": "work", "shaft": "work", "seedlings": "work", "cart": "work",
	"crates": "store", "sacks": "store", "barrels": "store", "bin": "store", "logs": "store",
	"woodpile": "store", "planks": "store", "blocks": "store", "ore": "store", "clay": "store",
	"iron": "store", "hides": "store", "baskets": "store", "hay": "store",
}
## Spots on the furniture itself (lying in bed, sitting on a bench); the rest are in front of it.
const ON_TOP := ["bed", "pallet", "bunk", "bench", "pew", "chair"]

const LAYOUTS := {
	# --- Homes ---
	"cottage": [  # 8 x 6 m, door x 2-4
		["bed", 0.3, 0.3, 1.6, 2.0], ["pallet", 6.2, 0.3, 1.4, 1.9], ["pallet", 6.2, 2.4, 1.4, 1.9],
		["hearth", 3.4, 1.8, 1.2, 1.2], ["chest", 4.6, 0.3, 1.2, 0.6], ["table", 0.4, 2.9, 1.5, 1.0],
		["bench", 0.4, 4.1, 1.5, 0.4], ["barrel", 6.7, 4.7, 0.7, 0.7], ["shelf", 2.3, 0.3, 1.6, 0.4]],
	"house": [  # 12 x 8 m, door x 4-8 kept clear; two families, one at each end round a shared hearth
		["bed", 0.3, 0.3, 1.6, 2.0], ["pallet", 2.2, 0.3, 1.4, 1.9], ["pallet", 0.3, 5.8, 1.4, 1.9],
		["table", 0.5, 3.4, 2.2, 1.0], ["bench", 0.5, 2.8, 2.2, 0.4], ["bench", 0.5, 4.6, 2.2, 0.4],
		["bed", 10.1, 0.3, 1.6, 2.0], ["pallet", 8.4, 0.3, 1.4, 1.9], ["pallet", 10.3, 5.8, 1.4, 1.9],
		["table", 9.3, 3.4, 2.2, 1.0], ["bench", 9.3, 2.8, 2.2, 0.4], ["bench", 9.3, 4.6, 2.2, 0.4],
		["hearth", 5.4, 3.0, 1.2, 1.2], ["chest", 4.2, 0.3, 1.2, 0.6], ["shelf", 5.8, 0.3, 2.0, 0.4],
		["barrel", 2.0, 6.8, 0.7, 0.7], ["barrel", 2.8, 6.8, 0.7, 0.7], ["spin", 8.7, 6.7, 0.9, 0.9]],
	"longhouse": [  # 18 x 8 m, door x 8-10; family at the west end, animals in the byre at the east end
		["bed", 0.3, 0.3, 1.6, 2.0], ["bed", 2.2, 0.3, 1.6, 2.0], ["bed", 4.1, 0.3, 1.6, 2.0],
		["pallet", 6.0, 0.3, 1.4, 1.9], ["pallet", 7.6, 0.3, 1.4, 1.9], ["pallet", 9.2, 0.3, 1.4, 1.9],
		["hearth", 5.6, 3.2, 3.0, 1.0], ["table", 0.5, 3.6, 2.6, 1.0], ["bench", 0.5, 3.0, 2.6, 0.4],
		["bench", 0.5, 4.8, 2.6, 0.4], ["chest", 3.6, 6.8, 1.2, 0.6], ["barrel", 0.4, 6.8, 0.7, 0.7],
		["barrel", 1.2, 6.8, 0.7, 0.7], ["spin", 5.2, 6.6, 0.9, 0.9], ["partition", 11.6, 0.3, 0.25, 5.0],
		["stall", 12.2, 0.3, 2.6, 2.4], ["stall", 15.1, 0.3, 2.6, 2.4], ["trough", 12.4, 3.0, 5.2, 0.5],
		["hay", 14.6, 5.4, 3.1, 2.3]],
	"townhouse": [  # 8 x 12 m, door x 2-4; a shop at the front, two families' rooms at the back and upstairs
		["stairs", 0.3, 0.3, 1.0, 2.6], ["pallet", 1.6, 0.3, 1.4, 1.9], ["hearth", 3.4, 0.3, 1.2, 1.0],
		["bed", 5.9, 0.3, 1.6, 2.0], ["table", 2.6, 2.4, 2.2, 1.0], ["bench", 2.6, 3.6, 2.2, 0.4],
		["chest", 6.2, 2.6, 1.3, 0.6], ["pallet", 0.3, 5.0, 1.9, 1.4], ["pallet", 5.8, 5.0, 1.9, 1.4],
		["partition", 0.3, 7.0, 3.2, 0.25], ["partition", 5.0, 7.0, 2.7, 0.25], ["counter", 4.6, 8.6, 3.0, 0.7],
		["shelf", 7.3, 9.6, 0.4, 2.0], ["crates", 5.6, 10.4, 1.4, 1.2], ["barrel", 0.4, 8.0, 0.7, 0.7],
		["barrel", 0.4, 8.8, 0.7, 0.7]],
	"hall": [  # 22 x 14 m, door x 10-12: the lord's household eats in the hall and sleeps at the ends
		["dais", 5.5, 0.3, 11.0, 2.4], ["table", 7.0, 0.7, 8.0, 1.0], ["chair", 10.6, 1.8, 0.8, 0.6],
		["hearth", 9.5, 5.6, 3.0, 1.4], ["table", 2.0, 4.0, 5.0, 1.0], ["bench", 2.0, 3.4, 5.0, 0.4],
		["bench", 2.0, 5.2, 5.0, 0.4], ["table", 15.0, 4.0, 5.0, 1.0], ["bench", 15.0, 3.4, 5.0, 0.4],
		["bench", 15.0, 5.2, 5.0, 0.4], ["table", 2.0, 8.2, 5.0, 1.0], ["bench", 2.0, 7.6, 5.0, 0.4],
		["bench", 2.0, 9.4, 5.0, 0.4], ["table", 15.0, 8.2, 5.0, 1.0], ["bench", 15.0, 7.6, 5.0, 0.4],
		["bench", 15.0, 9.4, 5.0, 0.4], ["bed", 0.3, 10.2, 2.0, 1.6], ["bed", 0.3, 12.1, 2.0, 1.6],
		["bed", 19.7, 10.2, 2.0, 1.6], ["bed", 19.7, 12.1, 2.0, 1.6], ["chest", 0.3, 0.3, 1.2, 0.7],
		["chest", 20.5, 0.3, 1.2, 0.7], ["barrels", 2.6, 11.8, 2.2, 1.8], ["barrels", 17.2, 11.8, 2.2, 1.8]],
	# --- The camp and the manor (Ibrahim 25 Dec) ---
	"camp": [  # 10 x 8 m, door x 4-6: bedrolls round a fire, the supply cart and its load
		["pallet", 0.3, 0.3, 1.4, 1.9], ["pallet", 1.9, 0.3, 1.4, 1.9], ["pallet", 6.7, 0.3, 1.4, 1.9],
		["pallet", 8.3, 0.3, 1.4, 1.9], ["pallet", 0.3, 2.5, 1.4, 1.9], ["hearth", 4.4, 2.6, 1.2, 1.2],
		["cart", 6.8, 2.8, 2.8, 1.4], ["sacks", 6.8, 4.6, 1.6, 1.2], ["barrels", 8.6, 4.6, 1.1, 1.6],
		["crates", 0.3, 5.0, 1.8, 1.4], ["woodpile", 2.4, 5.4, 1.2, 0.9]],
	"manor_hall": [  # 12 x 8 m, door x 4-6: the lord's household eats by the hearth and sleeps along the walls
		["dais", 3.0, 0.3, 6.0, 1.6], ["table", 3.6, 0.5, 4.8, 0.9], ["chair", 5.6, 1.5, 0.8, 0.5],
		["hearth", 5.2, 3.4, 1.6, 1.2], ["table", 0.6, 3.0, 2.6, 0.9], ["bench", 0.6, 4.1, 2.6, 0.4],
		["bed", 0.3, 0.3, 2.0, 1.5], ["pallet", 9.9, 0.3, 1.8, 1.4], ["pallet", 9.9, 2.0, 1.8, 1.4],
		["pallet", 9.9, 3.7, 1.8, 1.4], ["bench", 8.6, 3.4, 0.4, 2.0], ["barrels", 0.3, 6.0, 1.8, 1.7],
		["chest", 9.5, 6.9, 1.2, 0.7], ["sacks", 7.6, 6.2, 1.6, 1.5]],
	"manor_chamber": [  # 6 x 6 m, door x 2-4
		["bed", 0.3, 0.3, 2.0, 2.2], ["chest", 2.6, 0.3, 1.2, 0.6], ["bed", 4.0, 0.3, 1.7, 2.0],
		["hearth", 4.6, 3.0, 1.1, 1.0], ["chair", 0.6, 3.4, 0.7, 0.6]],
	"manor_storeroom": [  # 8 x 6 m, door x 2-4
		["sacks", 0.3, 0.3, 2.6, 1.6], ["barrels", 3.2, 0.3, 2.0, 1.6], ["crates", 5.5, 0.3, 2.2, 1.6],
		["sacks", 5.6, 2.3, 2.1, 1.6], ["crates", 0.3, 2.3, 1.6, 1.6], ["shelf", 0.3, 4.4, 0.4, 1.3]],
	"manor_kitchen": [  # 6 x 6 m, door x 2-4
		["oven", 0.3, 0.3, 2.0, 1.6], ["hearth", 3.8, 0.3, 1.8, 1.2], ["table", 1.6, 2.6, 2.6, 0.9],
		["barrels", 4.8, 2.2, 0.9, 1.6], ["sacks", 0.3, 2.4, 1.0, 1.4], ["shelf", 5.3, 4.2, 0.4, 1.5]],
	"manor_guardroom": [  # 8 x 6 m, door x 2-4: bunks and the arms rack
		["bunk", 0.3, 0.3, 1.0, 2.0], ["bunk", 1.5, 0.3, 1.0, 2.0], ["bunk", 2.7, 0.3, 1.0, 2.0],
		["arms", 5.0, 0.3, 2.7, 0.7], ["shields", 7.2, 1.3, 0.5, 1.8], ["table", 4.4, 2.4, 2.0, 0.9],
		["bench", 4.4, 3.5, 2.0, 0.4], ["chest", 0.3, 4.6, 1.2, 0.7]],
	"manor_chapel": [  # 6 x 8 m, door x 2-4
		["altar", 1.8, 0.4, 2.4, 0.9], ["lectern", 4.6, 1.6, 0.6, 0.6], ["pew", 0.5, 3.0, 2.0, 0.5],
		["pew", 3.5, 3.0, 2.0, 0.5], ["pew", 0.5, 4.4, 2.0, 0.5], ["pew", 3.5, 4.4, 2.0, 0.5]],
	"manor_solar": [  # 6 x 6 m, door x 2-4: the lord's private room, where accounts are kept
		["table", 1.2, 0.6, 2.4, 1.1], ["chair", 2.0, 1.8, 0.7, 0.6], ["chest", 4.2, 0.3, 1.4, 0.7],
		["shelf", 0.3, 0.3, 0.4, 2.2], ["hearth", 4.6, 2.8, 1.1, 1.0], ["bench", 0.4, 3.6, 1.8, 0.4]],
	# --- Food ---
	"granary": [  # 10 x 8 m, door x 4-6
		["sacks", 0.3, 0.3, 3.5, 1.6], ["sacks", 0.3, 2.3, 3.5, 1.6], ["sacks", 0.3, 4.3, 3.0, 1.6],
		["bin", 6.2, 0.3, 3.5, 2.0], ["bin", 6.2, 2.7, 3.5, 2.0], ["sacks", 6.6, 5.2, 3.0, 1.4],
		["scales", 4.3, 0.5, 1.2, 0.7]],
	"windmill": [  # 6 x 6 m, door x 2-4
		["millstone", 1.8, 1.0, 2.2, 2.2], ["sacks", 4.3, 0.3, 1.4, 2.6], ["sacks", 0.3, 0.3, 1.2, 1.4],
		["stairs", 4.5, 3.3, 1.1, 2.2]],
	"watermill": [  # 10 x 8 m, door x 4-6
		["millstone", 1.0, 1.0, 2.2, 2.2], ["millstone", 6.6, 1.0, 2.2, 2.2], ["gears", 3.9, 0.3, 2.2, 1.4],
		["sacks", 0.3, 4.8, 2.8, 2.2], ["sacks", 7.0, 4.8, 2.7, 2.2]],
	"bakery": [  # 8 x 6 m, door x 2-4
		["oven", 0.3, 0.3, 2.2, 2.0], ["oven", 5.5, 0.3, 2.2, 2.0], ["workbench", 2.9, 0.5, 2.2, 1.0],
		["sacks", 6.3, 3.0, 1.4, 1.6], ["shelf", 0.3, 2.9, 0.5, 2.4], ["woodpile", 4.6, 4.6, 1.4, 1.0]],
	"brewery": [  # 10 x 8 m, door x 4-6
		["kettle", 0.8, 0.8, 2.2, 2.2], ["vat", 4.2, 0.5, 2.0, 2.0], ["vat", 7.0, 0.5, 2.0, 2.0],
		["barrels", 0.3, 5.2, 2.8, 2.4], ["barrels", 7.0, 5.2, 2.7, 2.4], ["sacks", 7.6, 2.9, 2.0, 1.6],
		["woodpile", 0.4, 3.4, 1.4, 1.2]],
	"forager_hut": [  # 6 x 6 m
		["baskets", 0.3, 0.3, 1.4, 1.4], ["baskets", 4.3, 0.3, 1.4, 1.4], ["rack", 0.3, 2.2, 0.5, 2.6],
		["workbench", 2.0, 0.4, 2.0, 1.0], ["baskets", 4.6, 3.0, 1.1, 1.1]],
	"fisher_hut": [  # 6 x 6 m
		["nets", 0.3, 0.3, 2.0, 1.6], ["rack", 3.9, 0.3, 1.8, 0.5], ["workbench", 2.3, 2.2, 1.6, 1.0],
		["barrels", 0.3, 3.8, 1.4, 1.4], ["oars", 5.0, 1.6, 0.5, 2.6]],
	"hunter": [  # 8 x 6 m
		["rack", 0.3, 0.3, 2.0, 0.5], ["hooks", 2.8, 0.3, 2.2, 0.5], ["rack", 5.6, 0.3, 2.0, 0.5],
		["workbench", 5.4, 2.0, 2.0, 1.0], ["hearth", 0.6, 2.4, 1.2, 1.2], ["arms", 7.2, 3.3, 0.5, 2.3],
		["hides", 0.4, 4.4, 1.4, 1.2]],
	# --- Land ---
	"woodcutter": [  # 8 x 6 m
		["logs", 0.3, 0.3, 3.0, 1.4], ["logs", 4.6, 0.3, 3.0, 1.4], ["block", 5.0, 2.6, 0.8, 0.8],
		["tools", 7.2, 2.2, 0.5, 2.2], ["woodpile", 0.3, 3.0, 1.6, 2.0]],
	"forester": [  # 6 x 6 m
		["seedlings", 0.3, 0.3, 2.4, 1.4], ["seedlings", 3.4, 0.3, 2.3, 1.4], ["workbench", 3.4, 2.4, 2.0, 1.0],
		["tools", 0.3, 2.4, 0.5, 2.2], ["sacks", 4.4, 4.4, 1.3, 1.2]],
	"quarry": [  # 10 x 8 m
		["blocks", 0.3, 0.3, 3.0, 2.0], ["blocks", 0.3, 2.6, 2.4, 1.8], ["stonebench", 6.0, 1.0, 2.4, 1.4],
		["tools", 9.2, 0.3, 0.5, 2.4], ["blocks", 6.6, 5.0, 3.0, 2.6]],
	"mine": [  # 8 x 6 m
		["shaft", 2.6, 0.6, 2.4, 2.4], ["ore", 0.3, 3.4, 1.8, 1.8], ["ore", 5.9, 0.3, 1.8, 1.8],
		["tools", 7.2, 2.6, 0.5, 2.4], ["cart", 5.6, 3.6, 1.0, 1.6]],
	"clay_pit": [  # 10 x 8 m
		["clay", 0.3, 0.3, 3.2, 2.4], ["clay", 6.4, 0.3, 3.3, 2.4], ["trough", 3.8, 0.5, 2.2, 0.7],
		["workbench", 0.5, 4.5, 2.4, 1.0], ["racks", 7.0, 4.0, 2.7, 2.7]],
	# --- Materials ---
	"storehouse": [  # 16 x 10 m, door x 6-8, an aisle up the middle
		["crates", 0.3, 0.3, 2.6, 2.0], ["crates", 3.1, 0.3, 2.6, 2.0], ["barrels", 8.4, 0.3, 3.0, 2.0],
		["sacks", 11.8, 0.3, 3.9, 2.0], ["crates", 0.3, 3.2, 5.4, 1.8], ["barrels", 8.4, 3.2, 7.3, 1.8],
		["planks", 0.3, 6.0, 5.4, 1.8], ["blocks", 8.4, 6.0, 3.4, 2.0], ["crates", 12.2, 6.0, 3.5, 2.0]],
	"sawpit": [  # 10 x 6 m, door x 4-6
		["pit", 1.0, 1.0, 6.0, 1.6], ["logs", 0.3, 3.4, 3.4, 1.4], ["planks", 6.4, 3.4, 3.3, 1.4],
		["sawhorse", 8.0, 0.6, 1.4, 0.7]],
	"charcoal": [  # 8 x 8 m
		["mound", 3.4, 0.8, 3.6, 3.6], ["woodpile", 0.3, 0.3, 2.6, 1.6], ["woodpile", 0.3, 2.3, 1.4, 2.6],
		["sacks", 5.8, 5.4, 1.9, 1.8], ["tools", 7.3, 0.3, 0.4, 2.2]],
	"bloomery": [  # 8 x 6 m
		["furnace", 0.6, 0.6, 1.8, 1.8], ["bellows", 2.6, 0.8, 1.0, 1.2], ["anvil", 5.0, 1.4, 1.0, 0.6],
		["ore", 6.0, 3.4, 1.7, 1.6], ["sacks", 0.3, 3.6, 1.6, 1.6], ["trough", 5.4, 0.3, 2.2, 0.5]],
	"brick_kiln": [  # 10 x 8 m
		["kiln", 0.6, 0.6, 3.4, 3.0], ["blocks", 7.0, 0.3, 2.7, 1.8], ["blocks", 7.0, 2.5, 2.7, 1.8],
		["racks", 0.3, 5.0, 3.2, 2.6], ["workbench", 6.6, 5.4, 2.4, 1.0]],
	# --- Crafts ---
	"workshop": [  # smithy, 10 x 8 m
		["forge", 0.3, 0.3, 2.4, 2.0], ["bellows", 2.8, 0.5, 1.0, 1.2], ["anvil", 1.0, 3.0, 1.0, 0.6],
		["anvil", 4.2, 2.6, 1.0, 0.6], ["trough", 0.3, 4.4, 2.2, 0.6], ["workbench", 6.8, 0.3, 2.9, 1.0],
		["tools", 9.2, 1.6, 0.5, 3.0], ["iron", 6.8, 5.4, 2.6, 1.6]],
	"tannery": [  # 10 x 8 m
		["tanvat", 0.4, 0.4, 1.7, 1.7], ["tanvat", 2.4, 0.4, 1.7, 1.7], ["tanvat", 0.4, 2.4, 1.7, 1.7],
		["tanvat", 2.4, 2.4, 1.7, 1.7], ["rack", 6.2, 0.3, 3.5, 0.5], ["rack", 6.2, 1.6, 3.5, 0.5],
		["workbench", 6.4, 3.4, 2.4, 1.0], ["barrels", 0.3, 5.6, 2.0, 1.6], ["hides", 7.4, 5.8, 2.2, 1.4]],
	"weaver": [  # 8 x 8 m
		["loom", 0.4, 0.4, 2.2, 1.6], ["loom", 4.6, 0.4, 2.2, 1.6], ["spin", 0.6, 3.0, 0.9, 0.9],
		["baskets", 5.6, 3.4, 1.2, 1.2], ["shelf", 7.2, 3.4, 0.5, 2.6], ["bench", 0.4, 5.2, 1.6, 0.4]],
	"tailor": [  # 8 x 6 m
		["workbench", 0.4, 0.4, 2.6, 1.2], ["workbench", 4.6, 0.4, 1.8, 0.6], ["shelf", 7.2, 0.3, 0.5, 2.6],
		["dummy", 5.0, 3.0, 0.7, 0.7], ["chest", 0.3, 3.6, 1.4, 0.7]],
	# --- Arms ---
	"weaponsmith": [  # 10 x 8 m
		["forge", 0.3, 0.3, 2.4, 2.0], ["bellows", 2.8, 0.5, 1.0, 1.2], ["anvil", 1.0, 3.0, 1.0, 0.6],
		["grindstone", 4.4, 1.0, 1.0, 1.0], ["trough", 0.3, 4.4, 2.2, 0.6], ["arms", 9.2, 0.3, 0.5, 3.4],
		["arms", 6.0, 0.3, 2.8, 0.5], ["iron", 6.8, 5.4, 2.6, 1.6]],
	"bowyer": [  # 8 x 6 m
		["workbench", 0.4, 0.4, 2.6, 1.0], ["arms", 4.0, 0.3, 2.6, 0.5], ["rack", 7.2, 0.3, 0.5, 2.8],
		["workbench", 5.0, 2.4, 1.8, 0.9], ["barrel", 0.4, 4.2, 0.8, 0.8]],
	"carpenter": [  # 10 x 6 m, door x 4-6
		["workbench", 0.4, 0.4, 2.8, 1.0], ["workbench", 4.0, 0.4, 2.8, 1.0], ["planks", 7.4, 0.3, 2.3, 2.6],
		["sawhorse", 0.6, 2.4, 1.4, 0.7], ["arms", 0.3, 4.0, 2.6, 0.5], ["tools", 9.2, 3.2, 0.5, 2.2]],
	"armourer": [  # 10 x 8 m
		["forge", 0.3, 0.3, 2.4, 2.0], ["bellows", 2.8, 0.5, 1.0, 1.2], ["anvil", 1.0, 3.0, 1.0, 0.6],
		["anvil", 4.2, 2.6, 1.0, 0.6], ["stand", 7.0, 0.6, 0.9, 0.9], ["stand", 8.5, 0.6, 0.9, 0.9],
		["workbench", 6.8, 3.0, 2.9, 1.0], ["trough", 0.3, 4.4, 2.2, 0.6], ["iron", 7.0, 5.6, 2.6, 1.4]],
	"armoury": [  # 12 x 8 m, door x 4-6
		["arms", 0.3, 0.3, 4.0, 0.5], ["arms", 0.3, 1.6, 4.0, 0.5], ["arms", 6.6, 0.3, 5.0, 0.5],
		["shields", 11.2, 1.4, 0.5, 4.0], ["stand", 7.0, 2.2, 0.9, 0.9], ["stand", 8.5, 2.2, 0.9, 0.9],
		["stand", 10.0, 2.2, 0.9, 0.9], ["crates", 0.3, 5.4, 2.8, 2.2], ["crates", 8.4, 5.8, 2.6, 1.6]],
	"barracks": [  # L-shaped: hall 18 x 6 m with the door at x 8-10, a 6 x 4 m wing below its west end
		["bunk", 0.3, 0.3, 1.0, 2.0], ["bunk", 1.65, 0.3, 1.0, 2.0], ["bunk", 3.0, 0.3, 1.0, 2.0],
		["bunk", 4.35, 0.3, 1.0, 2.0], ["bunk", 5.7, 0.3, 1.0, 2.0], ["bunk", 7.05, 0.3, 1.0, 2.0],
		["bunk", 8.4, 0.3, 1.0, 2.0], ["bunk", 9.75, 0.3, 1.0, 2.0], ["bunk", 11.1, 0.3, 1.0, 2.0],
		["bunk", 12.45, 0.3, 1.0, 2.0], ["bunk", 13.8, 0.3, 1.0, 2.0], ["bunk", 15.15, 0.3, 1.0, 2.0],
		["bunk", 16.5, 0.3, 1.0, 2.0], ["table", 11.5, 3.4, 5.0, 1.0], ["bench", 11.5, 2.8, 5.0, 0.4],
		["bench", 11.5, 4.6, 5.0, 0.4], ["hearth", 2.4, 3.2, 1.2, 1.2], ["chest", 0.4, 6.5, 1.4, 0.7],
		["chest", 2.2, 6.5, 1.4, 0.7], ["arms", 0.3, 9.2, 5.4, 0.5], ["arms", 5.2, 6.4, 0.5, 2.6]],
	# --- Town ---
	"chapel": [  # cross, 14 x 12 m; nave x 4-10, door at its south end (x 6-8)
		["altar", 5.8, 0.4, 2.4, 0.9], ["lectern", 8.6, 2.4, 0.7, 0.7], ["font", 1.0, 2.4, 1.2, 1.2],
		["pew", 4.4, 4.6, 2.0, 0.5], ["pew", 7.6, 4.6, 2.0, 0.5], ["pew", 4.4, 5.8, 2.0, 0.5],
		["pew", 7.6, 5.8, 2.0, 0.5], ["pew", 4.4, 7.0, 2.0, 0.5], ["pew", 7.6, 7.0, 2.0, 0.5],
		["pew", 4.4, 8.2, 2.0, 0.5], ["pew", 7.6, 8.2, 2.0, 0.5], ["tomb", 11.4, 2.5, 2.2, 1.1]],
	"church": [  # cross, 22 x 16 m; nave x 8-14, door at its south end (x 10-12)
		["altar", 9.8, 0.4, 2.4, 0.9], ["lectern", 13.0, 2.4, 0.7, 0.7], ["font", 1.2, 3.2, 1.4, 1.4],
		["pew", 8.4, 6.6, 2.2, 0.5], ["pew", 11.4, 6.6, 2.2, 0.5], ["pew", 8.4, 8.0, 2.2, 0.5],
		["pew", 11.4, 8.0, 2.2, 0.5], ["pew", 8.4, 9.4, 2.2, 0.5], ["pew", 11.4, 9.4, 2.2, 0.5],
		["pew", 8.4, 10.8, 2.2, 0.5], ["pew", 11.4, 10.8, 2.2, 0.5], ["pew", 8.4, 12.2, 2.2, 0.5],
		["pew", 11.4, 12.2, 2.2, 0.5], ["tomb", 18.0, 3.4, 2.6, 1.2], ["tomb", 4.0, 3.4, 2.6, 1.2],
		["pew", 15.4, 2.6, 2.2, 0.5], ["pew", 15.4, 4.6, 2.2, 0.5]],
	"tavern": [  # 12 x 8 m, door x 4-6
		["barrels", 8.0, 0.3, 3.7, 1.6], ["counter", 7.4, 2.6, 4.3, 0.7], ["hearth", 0.3, 0.3, 1.4, 1.2],
		["table", 2.2, 0.4, 2.4, 1.0], ["bench", 2.2, 1.5, 2.4, 0.4], ["round", 0.8, 3.2, 1.4, 1.4],
		["round", 0.8, 5.8, 1.4, 1.4], ["round", 7.6, 5.0, 1.4, 1.4], ["round", 9.8, 5.0, 1.4, 1.4],
		["chair", 2.4, 3.6, 0.6, 0.6], ["chair", 2.4, 6.2, 0.6, 0.6], ["chair", 7.0, 6.6, 0.6, 0.6],
		["chair", 11.3, 5.4, 0.6, 0.6]],
	"cart_shed": [  # 10 x 6 m, door x 4-6: carts wait here, the carters sit by the hay
		["cart", 0.4, 0.4, 2.0, 3.4], ["cart", 7.6, 0.4, 2.0, 3.4], ["hooks", 3.0, 0.3, 4.0, 0.5],
		["hay", 3.2, 1.4, 1.6, 1.4], ["wheel", 5.4, 1.5, 1.1, 1.1], ["bench", 0.4, 5.0, 2.0, 0.4]],
	# --- Barns ---
	"sheepfold": [  # 8 x 6 m
		["hay", 0.3, 0.3, 2.0, 1.6], ["trough", 2.8, 0.3, 3.0, 0.5], ["pen", 0.3, 2.4, 1.6, 3.3],
		["pen", 4.4, 2.0, 3.3, 3.7]],
	"cowshed": [  # 10 x 8 m, door x 4-6
		["stall", 0.3, 0.3, 2.0, 2.6], ["stall", 2.4, 0.3, 2.0, 2.6], ["stall", 5.6, 0.3, 2.0, 2.6],
		["stall", 7.7, 0.3, 2.0, 2.6], ["trough", 0.3, 3.1, 9.4, 0.5], ["hay", 0.3, 5.6, 2.6, 2.0],
		["churn", 7.6, 5.8, 0.8, 0.8]],
	"pigsty": [  # 6 x 6 m
		["pen", 0.3, 0.3, 5.4, 3.0], ["trough", 1.0, 2.3, 3.0, 0.5], ["straw", 4.4, 4.2, 1.3, 1.5]],
}

var territory: Territory
var _cache := {}  # piece id -> {"items": [...], "door": entrance, "rect": Rect2 (metres)}


func _init(t: Territory) -> void:
	territory = t
	t.plans_changed.connect(func(): _cache.clear())


## A built building with a furnished inside (not the well, gates, towers or zones).
func has_inside(id: int) -> bool:
	return LAYOUTS.has(territory.preset_of(id)) and territory.pieces.has(id) and territory.is_piece_built(id)


## The furniture of a piece: [{"kind", "pos" (centre, metres), "size" (unturned), "angle", "use", "spot"}].
func items(id: int) -> Array:
	return _info(id).get("items", [])


## The spots in a building for these uses ("sleep", "sit", "work", "store"), in layout order.
func spots(id: int, uses: Array) -> Array:
	var out := []
	for item in items(id):
		if item.use in uses:
			out.append(item.spot)
	return out


## The walk from the square in front of the door to a spot inside (metres), door step included.
## Through the squares of the piece for L-shapes and crosses. Empty if there is no way in.
func path_in(id: int, spot: Vector2) -> Array:
	var info := _info(id)
	var door: Dictionary = info.get("door", {})
	if door.is_empty():
		return []
	var cs := Territory.CELL_SIZE
	var dc: Vector2i = door.door
	var side: Vector2i = door.side
	var centre := (Vector2(dc) + Vector2(0.5, 0.5)) * cs
	var out: Array = [(Vector2(door.out) + Vector2(0.5, 0.5)) * cs, centre + Vector2(side) * cs * 0.5, centre - Vector2(side) * 0.3]
	var cells: Array = territory.piece_cells(id)
	var target := Vector2i((spot / cs).floor())
	if cells.size() != info.box.get_area():
		for c in _cells_between(cells, dc, target):
			out.append((Vector2(c) + Vector2(0.5, 0.5)) * cs)
	out.append(spot)
	return out


## Squares from a to b inside the piece (a and b not included), found square by square.
func _cells_between(cells: Array, a: Vector2i, b: Vector2i) -> Array:
	var own := {}
	for c in cells:
		own[c] = true
	if not own.has(b) or a == b:
		return []
	var from := {a: a}
	var queue := [a]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c == b:
			break
		for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var n: Vector2i = c + d
			if own.has(n) and not from.has(n):
				from[n] = c
				queue.append(n)
	var out := []
	var c: Vector2i = from.get(b, a)
	while c != a:
		out.push_front(c)
		c = from[c]
	return out


func _info(id: int) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var info := {}
	var key := territory.preset_of(id)
	var cells: Array = territory.piece_cells(id)
	if LAYOUTS.has(key) and not cells.is_empty() and territory.pieces.has(id):
		var rot := int(territory.pieces[id].get("rot", 0))
		var cs := Territory.CELL_SIZE
		var lo: Vector2i = cells[0]
		var hi: Vector2i = cells[0]
		for c in cells:
			lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
			hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
		info.box = Rect2i(lo, hi - lo + Vector2i.ONE)
		info.rect = Rect2(Vector2(lo) * cs, Vector2(info.box.size) * cs)
		info.door = territory.entrance_of(id)
		var base := Vector2(Blueprints.size(key, 0)) * cs  # the layout's frame at rotation 0
		var own := {}
		for c in cells:
			own[c] = true
		var keep_clear := Rect2()
		if not info.door.is_empty():
			# The half of the door square next to the doorway stays free, wherever the door ended up.
			var dc: Vector2i = info.door.door
			var side := Vector2(info.door.side)
			var mid := (Vector2(dc) + Vector2(0.5, 0.5)) * cs + side * cs * 0.3
			keep_clear = Rect2(mid - Vector2(0.7, 0.7), Vector2(1.4, 1.4))
		var list := []
		for row in LAYOUTS[key]:
			var size := Vector2(row[3], row[4])
			var centre: Vector2 = _turn(Vector2(row[1], row[2]) + size / 2.0, base, rot) + info.rect.position
			var turned := size if rot % 2 == 0 else Vector2(size.y, size.x)
			var box := Rect2(centre - turned / 2.0, turned)
			if box.intersects(keep_clear) or not own.has(Vector2i((centre / cs).floor())):
				continue
			var kind: String = row[0]
			var item := {"kind": kind, "pos": centre, "size": size, "angle": rot * PI / 2.0, "use": USES.get(kind, ""),
					"box": box, "seed": list.size() * 7 + id * 13}
			item.spot = centre if kind in ON_TOP else _front(box, info.rect, info.door)
			list.append(item)
		info.items = list
	_cache[id] = info
	return info


## A point of the layout frame (base = its size at rotation 0) after turning `rot` quarter turns.
static func _turn(p: Vector2, base: Vector2, rot: int) -> Vector2:
	var b := base
	for k in rot % 4:
		p = Vector2(b.y - p.y, p.x)
		b = Vector2(b.y, b.x)
	return p


## Where someone stands to use a piece of furniture: just off its side facing the middle of
## the room (or the door, for things in the middle), kept inside the walls.
static func _front(box: Rect2, room: Rect2, door: Dictionary) -> Vector2:
	var c := box.get_center()
	var to := room.get_center() - c
	if to.length() < 0.6 and not door.is_empty():
		to = Vector2(door.side)
	var spot := c
	if absf(to.x) > absf(to.y):
		spot.x += signf(to.x) * (box.size.x / 2.0 + 0.4)
	else:
		spot.y += signf(to.y) * (box.size.y / 2.0 + 0.4)
	return spot.clamp(room.position + Vector2(0.5, 0.5), room.end - Vector2(0.5, 0.5))
