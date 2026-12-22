class_name Territory
extends RefCounted
## The player's land: terrain, existing structures and the lord's plans.
## This is the single source of truth. Every view (3D world, planning table)
## only reads from it, and only the planning tools change it.

signal plans_changed

enum Ground { GRASS, FOREST, WATER, ROCK, SAND }
enum Plan { NONE, WALL, ROAD, FIELD }

const CELL_SIZE := 2.0  # metres per grid square (PROPOSED, see docs)
const PLAN_NAMES := {Plan.WALL: "Wall", Plan.ROAD: "Road", Plan.FIELD: "Field"}

var size := 256  # squares per side
var map_seed := 0
var water_level := 0.0
var heights := PackedFloat32Array()  # (size + 1)^2 corner heights in metres
var ground := PackedByteArray()  # size^2, one Ground value per square
var structures := PackedByteArray()  # size^2, 1 = existing building (can't plan there)
var plans := PackedByteArray()  # size^2, one Plan value per square
var manor_rect := Rect2i()


func cell_index(c: Vector2i) -> int:
	return c.y * size + c.x


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < size and c.y < size


func world_size() -> float:
	return size * CELL_SIZE


func corner_height(x: int, y: int) -> float:
	return heights[y * (size + 1) + x]


## Smooth ground height at any world position.
func height_at(x: float, z: float) -> float:
	var gx := clampf(x / CELL_SIZE, 0.0, size - 0.001)
	var gz := clampf(z / CELL_SIZE, 0.0, size - 0.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var top := lerpf(corner_height(ix, iz), corner_height(ix + 1, iz), fx)
	var bottom := lerpf(corner_height(ix, iz + 1), corner_height(ix + 1, iz + 1), fx)
	return lerpf(top, bottom, fz)


func cell_at(world: Vector3) -> Vector2i:
	return Vector2i(floori(world.x / CELL_SIZE), floori(world.z / CELL_SIZE))


func cell_center(c: Vector2i) -> Vector3:
	var x := (c.x + 0.5) * CELL_SIZE
	var z := (c.y + 0.5) * CELL_SIZE
	return Vector3(x, height_at(x, z), z)


func can_plan(c: Vector2i, plan: int) -> bool:
	if not in_bounds(c):
		return false
	var i := cell_index(c)
	if structures[i] != 0:
		return false
	if plan == Plan.NONE:
		return true
	if ground[i] == Ground.WATER:
		return false  # bridges and docks come later
	if plan == Plan.FIELD and ground[i] == Ground.ROCK:
		return false
	return true


## Sets the plan on many squares at once. Returns {square index: previous plan} for undo.
func paint(cells: Array[Vector2i], plan: int) -> Dictionary:
	var changed := {}
	for c in cells:
		if not can_plan(c, plan):
			continue
		var i := cell_index(c)
		if plans[i] == plan:
			continue
		changed[i] = plans[i]
		plans[i] = plan
	if not changed.is_empty():
		plans_changed.emit()
	return changed


func restore(changes: Dictionary) -> void:
	for i in changes:
		plans[i] = changes[i]
	if not changes.is_empty():
		plans_changed.emit()


func count_plans() -> Dictionary:
	var counts := {Plan.WALL: 0, Plan.ROAD: 0, Plan.FIELD: 0}
	for p in plans:
		if p != Plan.NONE:
			counts[p] += 1
	return counts


func save_data() -> Dictionary:
	return {"version": 1, "seed": map_seed, "size": size, "plans": Marshalls.raw_to_base64(plans)}


func load_data(data: Dictionary) -> bool:
	if int(data.get("seed", -1)) != map_seed or int(data.get("size", -1)) != size:
		return false  # saved for a different map
	var raw := Marshalls.base64_to_raw(str(data.get("plans", "")))
	if raw.size() != size * size:
		return false
	plans = raw
	return true
