class_name Haulage
extends RefCounted
## Goods are carried for real (Ibrahim 25 Dec: "carrying actually takes the stuff and carries to
## the storage"). What a workplace makes waits in its PILE (at the workplace; the fields' pile is
## out on the fields) until somebody carries it to a store; only then is it in stock. Workers
## carry their own goods now and then, villagers without work carry from the fullest piles
## (VillagerView figures do the walking). A full pile stops the work there until it is carried
## away, so a workplace far from the stores or without carriers makes less.
## Workplaces whose workers have no figure (more people than figures, or no view at all, e.g. in
## tests) have their pile moved straight to the stores.
## Still instant for now: workshops take their inputs from the stores, builders their materials.

const FIELDS := 0  # source id of the fields' pile (every other source is a workplace piece id)
const LOAD := 100.0  # most one person carries in one trip (a sack cart, a barrow: PROPOSED)
const CART_LOAD := 300.0  # a carter's cart (PROPOSED)
const PILE_DAYS := 20.0  # a pile holds this many days of its workplace's output, then work stops
const MIN_PILE := 40.0
const RATE_DAYS := 5.0  # the delivery rate shown in the stores is smoothed over about this long

var economy: Economy
var piles := {}  # source id -> {good: amount}
var caps := {}  # source id -> most it holds (set by Economy each tick)
var figured := {}  # source id -> workers there who have a figure (set by VillagerView)
var visible := false  # set by VillagerView: figures do the carrying
var in_transit := {}  # token -> {"source", "cargo"}
var delivered := {}  # good -> amount since the last tick
var rate := {}  # good -> delivered per day (smoothed)
var _next_token := 1


func _init(e: Economy) -> void:
	economy = e


## What a workplace made goes onto its pile; returns what did not fit (the pile is full).
func add(source: int, good: String, amount: float) -> void:
	if amount <= 0.0:
		return
	if not piles.has(source):
		piles[source] = {}
	piles[source][good] = piles[source].get(good, 0.0) + amount


func total(source: int) -> float:
	var n := 0.0
	for good in piles.get(source, {}):
		n += piles[source][good]
	return n


func cap(source: int) -> float:
	return maxf(caps.get(source, MIN_PILE), MIN_PILE)


func is_full(source: int) -> bool:
	return total(source) >= cap(source)


## How much of the pile goes to stores of this kind ("food", "goods", "arms").
func amount_for(source: int, kind: String) -> float:
	var n := 0.0
	for good in piles.get(source, {}):
		if Catalog.GOODS[good].store == kind:
			n += piles[source][good]
	return n


## The store kind most of this pile goes to ("" when the pile is empty).
func main_kind(source: int) -> String:
	var best := ""
	var most := 0.5
	for kind in ["food", "goods", "arms"]:
		var n := amount_for(source, kind)
		if n > most:
			most = n
			best = kind
	return best


## Somebody picks up a load for stores of this kind: up to `most`, taken off the pile.
## Returns {"token", "cargo": {good: amount}, "amount"} ({} if there is nothing).
func take(source: int, kind: String, most := LOAD) -> Dictionary:
	var have := amount_for(source, kind)
	if have < 0.5:
		return {}
	var share := minf(1.0, most / have)
	var cargo := {}
	var amount := 0.0
	for good in piles[source].keys():
		if Catalog.GOODS[good].store == kind:
			var n: float = piles[source][good] * share
			piles[source][good] -= n
			if piles[source][good] < 0.01:
				piles[source].erase(good)
			cargo[good] = n
			amount += n
	var token := _next_token
	_next_token += 1
	in_transit[token] = {"source": source, "cargo": cargo}
	return {"token": token, "cargo": cargo, "amount": amount}


## The load reaches a store: into stock, as much as there is room for; the rest goes back.
func deliver(token: int) -> void:
	var load: Dictionary = in_transit.get(token, {})
	in_transit.erase(token)
	if load.is_empty():
		return
	var stock: Dictionary = economy.estate.stock
	for good in load.cargo:
		var n: float = load.cargo[good]
		var room := maxf(economy.storage_of(good) - stock[good], 0.0)
		var put := minf(n, room)
		stock[good] += put
		delivered[good] = delivered.get(good, 0.0) + put
		if n - put > 0.01:
			add(load.source, good, n - put)


## The carrier gave up (job changed, left the town): the load goes back onto its pile.
func give_back(token: int) -> void:
	var load: Dictionary = in_transit.get(token, {})
	in_transit.erase(token)
	for good in load.get("cargo", {}):
		add(load.source, good, load.cargo[good])


## Each economy tick: piles nobody visible works at go straight to the stores; the delivery
## rate for the stores panel is updated.
func tick(dt_days: float) -> void:
	for source in piles.keys():
		if not visible or figured.get(source, 0) <= 0:
			for kind in ["food", "goods", "arms"]:
				var load := take(source, kind, INF)
				if not load.is_empty():
					deliver(load.token)
	var k := minf(1.0, dt_days / RATE_DAYS)
	for good in Catalog.GOODS:
		var now: float = delivered.get(good, 0.0) / maxf(dt_days, 0.0001)
		rate[good] = lerpf(rate.get(good, 0.0), now, k)
	delivered.clear()


## The source with the most waiting for carriers, by how full it is: [source, kind] or [].
## `busy` = sources somebody is already on the way to.
func fullest(busy: Dictionary, at_least := 15.0) -> Array:
	var best := []
	var best_fill := 0.0
	for source in piles:
		var kind := main_kind(source)
		if kind == "":
			continue
		var n: float = amount_for(source, kind) - busy.get(source, 0) * LOAD
		if n < (0.99 if kind == "arms" else at_least):  # arms are few but wanted: carry even one
			continue
		var fill: float = n / cap(source)
		if fill > best_fill:
			best_fill = fill
			best = [source, kind]
	return best


## How much of a good waits on piles or is being carried (not in stock yet).
func pending(good: String) -> float:
	var n := 0.0
	for source in piles:
		n += piles[source].get(good, 0.0)
	for token in in_transit:
		n += in_transit[token].cargo.get(good, 0.0)
	return n


## Lines for a building's card: what waits there to be carried.
func describe(source: int) -> PackedStringArray:
	var out := PackedStringArray()
	var pile: Dictionary = piles.get(source, {})
	var parts := PackedStringArray()
	for good in pile:
		if pile[good] >= 0.5:
			parts.append("%d %s" % [roundi(pile[good]), Catalog.good_name(good).to_lower()])
	if parts.is_empty():
		return out
	out.append("Waiting to be carried: " + ", ".join(parts))
	if is_full(source):
		out.append("Pile full: work stops until it is carried to a store")
	return out


func save_data() -> Dictionary:
	# Loads on the way go back onto their piles (the figures are not saved).
	var out := {}
	for source in piles:
		out[str(source)] = piles[source].duplicate()
	for token in in_transit:
		var load: Dictionary = in_transit[token]
		var key := str(load.source)
		if not out.has(key):
			out[key] = {}
		for good in load.cargo:
			out[key][good] = out[key].get(good, 0.0) + load.cargo[good]
	return out


func load_data(data: Dictionary) -> void:
	piles.clear()
	in_transit.clear()
	for key in data:
		var pile := {}
		for good in data[key]:
			if Catalog.GOODS.has(good):
				pile[good] = float(data[key][good])
		piles[int(key)] = pile
