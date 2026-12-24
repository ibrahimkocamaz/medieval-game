class_name Catalog
extends RefCounted
## What exists in the estate's economy, in one place: goods, jobs, animals and soldier
## types. Ready-made pieces (and what each one does) are in Blueprints.
## Goods and jobs are saved by their key, never by number.
## All numbers are PROPOSED placeholders for experimenting.

## Goods. "store": where they are kept (food = manor cellar + granaries, goods = manor +
## storehouses + stockyards, arms = manor + armouries). "eat": a food people eat
## (1 = one person's food for a day). "spoil": share lost per day. "price": silver at market.
const GOODS := {
	"grain": {"name": "Grain", "group": "Food", "store": "food", "eat": true, "spoil": 0.0005, "price": 1.0},
	"bread": {"name": "Bread", "group": "Food", "store": "food", "eat": true, "spoil": 0.01, "price": 2.0},
	"meat": {"name": "Meat", "group": "Food", "store": "food", "eat": true, "spoil": 0.01, "price": 2.5},
	"fish": {"name": "Fish", "group": "Food", "store": "food", "eat": true, "spoil": 0.012, "price": 2.0},
	"produce": {"name": "Vegetables", "group": "Food", "store": "food", "eat": true, "spoil": 0.008, "price": 1.5},
	"flour": {"name": "Flour", "group": "Food", "store": "food", "spoil": 0.001, "price": 1.3},
	"ale": {"name": "Ale", "group": "Food", "store": "food", "spoil": 0.002, "price": 2.0},
	"timber": {"name": "Timber", "group": "Materials", "store": "goods", "price": 1.0},
	"planks": {"name": "Planks", "group": "Materials", "store": "goods", "price": 1.5},
	"stone": {"name": "Stone", "group": "Materials", "store": "goods", "price": 1.0},
	"clay": {"name": "Clay", "group": "Materials", "store": "goods", "price": 0.5},
	"bricks": {"name": "Bricks", "group": "Materials", "store": "goods", "price": 1.5},
	"charcoal": {"name": "Charcoal", "group": "Materials", "store": "goods", "price": 2.0},
	"ore": {"name": "Iron ore", "group": "Materials", "store": "goods", "price": 2.0},
	"iron": {"name": "Iron", "group": "Materials", "store": "goods", "price": 5.0},
	"tools": {"name": "Tools", "group": "Crafts", "store": "goods", "price": 8.0},
	"wool": {"name": "Wool", "group": "Crafts", "store": "goods", "price": 2.0},
	"cloth": {"name": "Cloth", "group": "Crafts", "store": "goods", "price": 5.0},
	"hides": {"name": "Hides", "group": "Crafts", "store": "goods", "price": 2.0},
	"leather": {"name": "Leather", "group": "Crafts", "store": "goods", "price": 4.0},
	"clothes": {"name": "Clothes", "group": "Crafts", "store": "goods", "price": 8.0},
	"spears": {"name": "Spears", "group": "Arms", "store": "arms", "price": 6.0},
	"shields": {"name": "Shields", "group": "Arms", "store": "arms", "price": 6.0},
	"bows": {"name": "Bows", "group": "Arms", "store": "arms", "price": 8.0},
	"mail": {"name": "Mail", "group": "Arms", "store": "arms", "price": 40.0},
}
const GROUPS := ["Food", "Materials", "Crafts", "Arms"]

## How much each season helps a kind of work (spring, summer, autumn, winter); each
## averages about 1 over the year. Crops are sown in spring, grow in summer and are
## harvested in autumn; nothing grows in winter.
const SEASON_FACTORS := {
	"crops": [0.25, 1.0, 2.75, 0.0],
	"garden": [0.8, 1.4, 1.4, 0.4],
	"wild": [1.0, 1.3, 1.4, 0.3],
	"fish": [1.0, 1.1, 1.0, 0.7],
	"breeding": [2.2, 1.2, 0.4, 0.2],
	"wool": [2.6, 1.0, 0.4, 0.0],
}
const SEASON_WORK := ["sowing", "growing", "harvest", "nothing grows"]

## Jobs, in the order villagers are put to work (and shown). Per worker per day:
## "out" made, "in" used. "land": takes forest / rock / iron from around the workplace
## (the land runs out). "near": needs forest / water / clay nearby (doesn't run out).
## "kind": how the figures behave (VillagerView). "load": what they carry to the stores.
const JOBS := {
	"farmer": {"name": "Farmers", "out": {"grain": 8.0}, "season": "crops", "kind": "field", "load": "sack"},
	"gardener": {"name": "Gardeners", "out": {"produce": 5.0}, "season": "garden", "kind": "field", "load": "sack"},
	"herder": {"name": "Herders", "kind": "herd", "load": "sack"},
	"forager": {"name": "Foragers", "out": {"produce": 3.5}, "near": "forest", "season": "wild", "kind": "wild", "load": "sack"},
	"fisher": {"name": "Fishers", "out": {"fish": 4.5}, "near": "water", "season": "fish", "kind": "water", "load": "sack"},
	"hunter": {"name": "Hunters", "out": {"meat": 2.5, "hides": 0.4}, "near": "forest", "season": "wild", "kind": "wild", "load": "sack"},
	"woodcutter": {"name": "Woodcutters", "out": {"timber": 1.2}, "land": "forest", "kind": "land", "load": "log"},
	"forester": {"name": "Foresters", "kind": "forest"},
	"quarryman": {"name": "Quarrymen", "out": {"stone": 1.5}, "land": "rock", "kind": "land", "load": "stone"},
	"miner": {"name": "Miners", "out": {"ore": 0.6}, "land": "iron", "kind": "land", "load": "ore"},
	"clay_digger": {"name": "Clay diggers", "out": {"clay": 2.0}, "near": "clay", "kind": "craft", "load": "stone"},
	"miller": {"name": "Millers", "in": {"grain": 5.0}, "out": {"flour": 5.0}, "kind": "craft", "load": "sack"},
	"baker": {"name": "Bakers", "in": {"flour": 3.0}, "out": {"bread": 4.0}, "kind": "craft", "load": "sack"},
	"brewer": {"name": "Brewers", "in": {"grain": 2.0}, "out": {"ale": 3.0}, "kind": "craft", "load": "sack"},
	"sawyer": {"name": "Sawyers", "in": {"timber": 1.0}, "out": {"planks": 2.0}, "kind": "craft", "load": "log"},
	"charcoal_burner": {"name": "Charcoal burners", "in": {"timber": 2.0}, "out": {"charcoal": 1.5}, "kind": "craft", "load": "sack"},
	"smelter": {"name": "Smelters", "in": {"ore": 1.0, "charcoal": 1.0}, "out": {"iron": 0.8}, "kind": "craft", "load": "ore"},
	"smith": {"name": "Smiths", "in": {"iron": 0.5, "timber": 0.3}, "out": {"tools": 1.0}, "kind": "craft", "load": "sack"},
	"weaponsmith": {"name": "Weaponsmiths", "in": {"iron": 0.4, "timber": 0.4}, "out": {"spears": 1.0}, "kind": "craft", "load": "sack"},
	"bowyer": {"name": "Bowyers", "in": {"timber": 0.6}, "out": {"bows": 0.8}, "kind": "craft", "load": "sack"},
	"carpenter": {"name": "Carpenters", "in": {"planks": 1.0, "leather": 0.2}, "out": {"shields": 0.8}, "kind": "craft", "load": "sack"},
	"armourer": {"name": "Armourers", "in": {"iron": 1.5}, "out": {"mail": 0.25}, "kind": "craft", "load": "sack"},
	"tanner": {"name": "Tanners", "in": {"hides": 1.0}, "out": {"leather": 1.0}, "kind": "craft", "load": "sack"},
	"weaver": {"name": "Weavers", "in": {"wool": 2.0}, "out": {"cloth": 1.0}, "kind": "craft", "load": "sack"},
	"tailor": {"name": "Tailors", "in": {"cloth": 1.0, "leather": 0.2}, "out": {"clothes": 1.5}, "kind": "craft", "load": "sack"},
	"brickmaker": {"name": "Brickmakers", "in": {"clay": 2.0, "timber": 0.4}, "out": {"bricks": 3.0}, "kind": "craft", "load": "stone"},
	"carter": {"name": "Carters", "kind": "carry"},  # only carry, with a cart: big loads, quick (cart shed)
	"priest": {"name": "Priests", "kind": "service"},
	"innkeeper": {"name": "Innkeepers", "kind": "service"},
	"builder": {"name": "Builders", "kind": "build"},
	# Full-time soldiers (the lord's paid retinue): their places are shared (manor + barracks).
	"spearman": {"name": "Spearmen", "kind": "soldier", "soldier": true},
	"archer": {"name": "Archers", "kind": "soldier", "soldier": true},
	"man_at_arms": {"name": "Men-at-arms", "kind": "soldier", "soldier": true},
}
const JOB_ORDER := ["farmer", "gardener", "herder", "forager", "fisher", "hunter", "woodcutter", "forester",
		"quarryman", "miner", "clay_digger", "miller", "baker", "brewer", "sawyer", "charcoal_burner", "smelter",
		"smith", "weaponsmith", "bowyer", "carpenter", "armourer", "tanner", "weaver", "tailor", "brickmaker",
		"carter", "priest", "innkeeper", "spearman", "archer", "man_at_arms", "builder"]

## Animals live in barns and graze the fenced pasture. The herd grows (breeds) up to what
## the grass can feed; herders slaughter what goes over SLAUGHTER_AT of that for meat and
## hides, shear sheep and milk cows. Without herders the herd neither grows nor gives.
const ANIMALS := {
	"sheep": {"capacity": 12, "squares": 2, "start": 4, "breed": 0.02, "meat": 20.0, "hides": 1.0,
			"daily": {"wool": 0.12}, "daily_season": "wool"},
	"cattle": {"capacity": 6, "squares": 4, "start": 2, "breed": 0.012, "meat": 120.0, "hides": 4.0,
			"daily": {"produce": 0.15}},  # milk and cheese
	"pigs": {"capacity": 10, "squares": 2, "start": 3, "breed": 0.07, "meat": 30.0, "hides": 1.0, "daily": {}},
}
const SLAUGHTER_AT := 0.8

## Soldier types. "kit": what each one needs from the armoury. "wage": silver per day
## (retinue only). "power": strength of one, fully equipped and trained. "trains_at":
## the painted zone where they drill. Levies are villagers who keep their job.
## Goods made only when ordered (the Orders page): the arms of the army.
const ORDER_GOODS := ["spears", "shields", "bows", "mail"]

const SOLDIERS := {
	"spearman": {"name": "Spearmen", "kit": {"spears": 1, "shields": 1}, "wage": 0.25, "power": 1.0, "trains_at": "training_yard"},
	"archer": {"name": "Archers", "kit": {"bows": 1}, "wage": 0.3, "power": 0.9, "trains_at": "archery_range"},
	"man_at_arms": {"name": "Men-at-arms", "kit": {"spears": 1, "shields": 1, "mail": 1}, "wage": 0.6, "power": 1.8, "trains_at": "training_yard"},
	"levy": {"name": "Levy", "kit": {"spears": 1, "shields": 1}, "wage": 0.0, "power": 0.7, "trains_at": "training_yard"},
}
const SOLDIER_ORDER := ["man_at_arms", "spearman", "archer", "levy"]  # who gets equipment first


static func good_name(key: String) -> String:
	return GOODS[key].name if GOODS.has(key) else key.capitalize()


static func is_soldier(job: String) -> bool:
	return JOBS.get(job, {}).get("soldier", false)
