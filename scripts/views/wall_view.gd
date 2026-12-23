extends Node3D
## Stone walls drawn as one continuous shape, so squares join without seams:
## - the top follows the ground smoothly (neighbouring squares share their corners),
## - battlements run only along the outer edges, so a wall two squares thick reads as
##   one thick wall with a walkway on top,
## - where a wall meets a tower it carries on into the tower, so round towers close
##   onto the wall without gaps.
## Gates, towers and buildings under construction rise here as plain blocks with
## scaffolding; once finished, StructureView draws their real shape.

const WallShader := preload("res://shaders/wall.gdshader")
const WALL_HEIGHT := 5.0
const PARAPET_HEIGHT := 1.0
const PARAPET_THICKNESS := 0.5
const MERLON := Vector3(0.9, 0.8, 0.5)  # along the edge, height, thickness
const SCAFFOLD_COLOR := Color(0.55, 0.42, 0.27)
const REBUILD_INTERVAL := 0.25  # seconds between reshaping walls that are being built
const EDGES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]  # N, E, S, W

var territory: Territory
var construction: Construction
var _walls := MeshInstance3D.new()
var _wall_material := ShaderMaterial.new()
var _blocks := MultiMeshInstance3D.new()  # gates, towers, buildings under construction
var _scaffolds := MultiMeshInstance3D.new()
var _block_index := {}  # square -> block instance number, for quick height updates
var _dirty := true
var _timer := 0.0
var _voxel := Node3D.new()  # finished walls in the voxel look (VoxelKit)


func setup(t: Territory, c: Construction) -> void:
	territory = t
	construction = c
	_wall_material.shader = WallShader
	_walls.material_override = _wall_material
	var block := BoxMesh.new()  # 1 m cube, scaled per square
	block.material = _wall_material
	_blocks.multimesh = _new_multimesh(block)
	_scaffolds.multimesh = _new_multimesh(_scaffold_mesh())
	for n in [_walls, _blocks, _scaffolds]:
		add_child(n)
	c.wall_sites_changed.connect(func(): _dirty = true)
	t.plans_changed.connect(func(): _dirty = true)


func _new_multimesh(mesh: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	return mm


func _process(delta: float) -> void:
	if territory == null:
		return
	_timer -= delta
	if not _dirty:
		for i in construction.active_sites:
			if territory.plans[i] == Territory.Plan.WALL:
				_dirty = true  # a wall is rising: reshape it a few times a second
			elif _block_index.has(i):
				_blocks.multimesh.set_instance_transform(_block_index[i], _block_transform(i))
	if _dirty and _timer <= 0.0:
		_dirty = false
		_timer = REBUILD_INTERVAL
		_rebuild()


func _rebuild() -> void:
	var t := territory
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall_count := 0
	var blocks: Array[Transform3D] = []
	var scaffolds: Array[Transform3D] = []
	_block_index.clear()
	var towers := _tower_centres()
	var voxel := VoxelKit.enabled()
	var voxel_cells := {}
	for i in t.plans.size():
		var p := t.plans[i]
		if t.progress[i] <= 0.0 or not p in Construction.STRUCTURE_PLANS or p == Territory.Plan.PALISADE:
			continue  # palisades are drawn by PalisadeView
		var c := t.cell_of(i)
		if not t.is_built(i):
			scaffolds.append(Transform3D(Basis(), Vector3(t.cell_center(c).x, t.lowest_corner(c), t.cell_center(c).z)))
		if p == Territory.Plan.WALL:
			if voxel and t.is_built(i):
				voxel_cells[c] = true  # finished: the pack's wall pieces, below
				continue
			_add_wall_square(st, c, t.progress[i], towers)
			wall_count += 1
		elif not t.is_built(i):
			_block_index[i] = blocks.size()
			blocks.append(_block_transform(i))
	_walls.mesh = st.commit() if wall_count > 0 else null
	if voxel:
		if _voxel.get_parent() == null:
			add_child(_voxel)
		for child in _voxel.get_children():
			child.queue_free()
		VoxelKit.walls(_voxel, t, voxel_cells, t.manor_door())
	_fill(_blocks.multimesh, blocks)
	_fill(_scaffolds.multimesh, scaffolds)


func _fill(mm: MultiMesh, transforms: Array[Transform3D]) -> void:
	mm.instance_count = transforms.size()
	for k in transforms.size():
		mm.set_instance_transform(k, transforms[k])


## A plain block rising on a gate / tower / building square while it is being built.
func _block_transform(i: int) -> Transform3D:
	var c := territory.cell_of(i)
	var centre := territory.cell_center(c)
	var bottom := territory.lowest_corner(c) - 0.3
	var top := centre.y + maxf(territory.progress[i], 0.04) * WALL_HEIGHT
	var cs := Territory.CELL_SIZE
	return Transform3D(Basis.from_scale(Vector3(cs, top - bottom, cs)), Vector3(centre.x, (top + bottom) / 2.0, centre.z))


## Footprint (world x, z, in metres) of every placed tower, by piece id.
func _tower_centres() -> Dictionary:
	var t := territory
	var bounds := {}
	for i in t.plans.size():
		if t.plans[i] != Territory.Plan.TOWER:
			continue
		var id := t.building_of(i)
		var c := t.cell_of(i)
		bounds[id] = bounds[id].expand(c).expand(c + Vector2i.ONE) if bounds.has(id) else Rect2i(c, Vector2i.ONE)
	var areas := {}
	for id in bounds:
		var r: Rect2i = bounds[id]
		areas[id] = Rect2(Vector2(r.position) * Territory.CELL_SIZE, Vector2(r.size) * Territory.CELL_SIZE)
	return areas


# --- One wall square -----------------------------------------------------------------

func _plan_at(c: Vector2i) -> int:
	return territory.plans[territory.cell_index(c)] if territory.in_bounds(c) else Territory.Plan.NONE


func _progress_at(c: Vector2i) -> float:
	return territory.progress[territory.cell_index(c)] if territory.in_bounds(c) else 0.0


func _add_wall_square(st: SurfaceTool, c: Vector2i, progress: float, towers: Dictionary) -> void:
	var t := territory
	var cs := Territory.CELL_SIZE
	var rise := progress * WALL_HEIGHT
	# Corners clockwise from north-west. Using the ground height at each corner makes
	# neighbouring squares share their top edges, so the wall top is one smooth surface.
	var cx := [c.x, c.x + 1, c.x + 1, c.x]
	var cz := [c.y, c.y, c.y + 1, c.y + 1]
	var top := []
	var bottom := []
	for k in 4:
		var g := t.corner_height(cx[k], cz[k])
		top.append(Vector3(cx[k] * cs, g + rise, cz[k] * cs))
		bottom.append(Vector3(cx[k] * cs, g - 0.6, cz[k] * cs))
	_quad(st, top[0], top[1], top[2], top[3], Vector3.UP)
	for e in 4:
		var a: Vector3 = top[e]
		var b: Vector3 = top[(e + 1) % 4]
		var dir: Vector2i = EDGES[e]
		var normal := Vector3(dir.x, 0, dir.y)
		var n := c + dir
		var neighbour := _plan_at(n)
		var n_progress := _progress_at(n)
		if neighbour == Territory.Plan.WALL and n_progress > 0.0:
			if n_progress < progress:  # neighbour still lower: close the step between them
				var drop := Vector3(0, (n_progress - progress) * WALL_HEIGHT, 0)
				_quad(st, a + drop, b + drop, b, a, normal)
			continue
		if neighbour == Territory.Plan.TOWER and n_progress >= 1.0:
			if _extend_into_tower(st, a, b, bottom[e], bottom[(e + 1) % 4], normal, towers.get(t.building_of(t.cell_index(n)))):
				continue
		if neighbour == Territory.Plan.GATE and n_progress >= 1.0:
			continue  # the gate's pillar closes this end
		_quad(st, bottom[e], bottom[(e + 1) % 4], b, a, normal)
		if progress >= 1.0:
			_parapet(st, a, b, normal)


## Battlements along one outer edge: a low wall with merlons, one merlon per square
## so the rhythm continues evenly along the whole wall.
func _parapet(st: SurfaceTool, a: Vector3, b: Vector3, normal: Vector3) -> void:
	var along := (b - a).normalized()
	var inward := -normal * PARAPET_THICKNESS / 2.0
	var mid := (a + b) / 2.0 + inward
	var length := a.distance_to(b) + PARAPET_THICKNESS  # overlap at corners so they close
	_box(st, mid + Vector3(0, PARAPET_HEIGHT / 2.0 - 0.05, 0), along, length, PARAPET_HEIGHT + 0.1, PARAPET_THICKNESS)
	_box(st, mid + Vector3(0, PARAPET_HEIGHT + MERLON.y / 2.0, 0), along, MERLON.x, MERLON.y, MERLON.z)


## Carries the wall on into a tower, up to the tower's centre, so the gaps between a
## square wall end and a round tower are filled. The part inside the tower is hidden.
## Only squares pointing into the middle of the tower extend; a wall running past a
## tower's corner would otherwise poke out beside the round shape. Returns false
## when the wall end should simply be closed instead.
func _extend_into_tower(st: SurfaceTool, a: Vector3, b: Vector3, a_low: Vector3, b_low: Vector3, normal: Vector3, area) -> bool:
	if area == null:
		return false
	var edge_mid := (a + b) / 2.0
	var centre: Vector2 = area.get_center()
	var along := (b - a).normalized()
	var to_centre := Vector3(centre.x, 0, centre.y) - Vector3(edge_mid.x, 0, edge_mid.z)
	var half_width := absf(Vector2(area.size.x, area.size.y).dot(Vector2(absf(along.x), absf(along.z)))) / 2.0
	if absf(to_centre.dot(along)) > half_width * 0.5 + 0.01:
		return false
	var reach := maxf(absf(to_centre.dot(normal)), 0.5)
	var top_y := (a.y + b.y) / 2.0
	var low_y := minf(a_low.y, b_low.y)
	var mid := Vector3(edge_mid.x, (top_y + low_y) / 2.0, edge_mid.z) + normal * reach / 2.0
	_box(st, mid, along, a.distance_to(b), top_y - low_y, reach)
	return true


# --- Geometry helpers ----------------------------------------------------------------

## A box `length` long along `along`, `depth` deep across it, centred on `centre`.
func _box(st: SurfaceTool, centre: Vector3, along: Vector3, length: float, height: float, depth: float) -> void:
	var across := Vector3.UP.cross(along).normalized()
	var hx := along * length / 2.0
	var hy := Vector3.UP * height / 2.0
	var hz := across * depth / 2.0
	var p := func(sx, sy, sz): return centre + hx * sx + hy * sy + hz * sz
	_quad(st, p.call(-1, 1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(-1, 1, 1), Vector3.UP)
	_quad(st, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(-1, 1, -1), -across)
	_quad(st, p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1), across)
	_quad(st, p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1), -along)
	_quad(st, p.call(1, -1, -1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(1, 1, -1), along)


## A four-sided face, added facing both ways so its winding never matters.
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	for v in [a, b, c, a, c, d, a, c, b, a, d, c]:
		st.set_normal(normal)
		st.add_vertex(v)


## Four poles and two rings of planks around a 2 m square.
func _scaffold_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := WALL_HEIGHT + 1.0
	var pole := BoxMesh.new()
	pole.size = Vector3(0.12, h, 0.12)
	for sx in [-1.15, 1.15]:
		for sz in [-1.15, 1.15]:
			st.append_from(pole, 0, Transform3D(Basis(), Vector3(sx, h / 2.0, sz)))
	for y in [2.0, 4.2]:
		for side in [-1.15, 1.15]:
			var plank_x := BoxMesh.new()
			plank_x.size = Vector3(2.4, 0.08, 0.3)
			st.append_from(plank_x, 0, Transform3D(Basis(), Vector3(0, y, side)))
			var plank_z := BoxMesh.new()
			plank_z.size = Vector3(0.3, 0.08, 2.4)
			st.append_from(plank_z, 0, Transform3D(Basis(), Vector3(side, y, 0)))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
	var mat := StandardMaterial3D.new()
	mat.albedo_color = SCAFFOLD_COLOR
	mesh.surface_set_material(0, mat)
	return mesh
