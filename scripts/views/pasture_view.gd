extends Node3D
## Pastures in the 3D world: a wooden post-and-rail fence around every finished pasture
## (touching pasture squares are one pasture, so merged rectangles share one fence), a
## gate on the side nearest the manor, and the animals of each barn grazing inside.
## The barns themselves are ordinary buildings (StructureView); their walls close the fence.
## Animals are Quaternius' Farm Animals (CC0, assets/quaternius_animals): their own idle while
## grazing; when they move, a walk made here (the pack's sheep and pigs have none, and the cow's
## legs stand still for half of its walk, so it slides): each leg swings from the hip, the knee
## lifts on the way forward, the four legs step in a walking order, and the rhythm follows the
## leg length and the pace so the hooves stay planted. Without the models, simple shapes.

const PropShader := preload("res://shaders/prop.gdshader")
const WOOD := Color(0.44, 0.32, 0.2)
const POST_HEIGHT := 1.3
const RAIL_HEIGHTS := [0.55, 1.05]
## How each kind of animal moves (metres per second at 1x) and how long it grazes in one place.
const PACE := {"sheep": 0.5, "cattle": 0.5, "pigs": 0.45}
## The walk: legs (upper bone, lower bone) and where each is in the step cycle (a four-beat
## walk: back left, front left, back right, front right).
const LEGS := [["BackUpLeg.L", "BackLowLeg.L", 0.0], ["FrontUpLeg.L", "FrontLowLeg.L", 0.25],
		["BackUpLeg.R", "BackLowLeg.R", 0.5], ["FrontUpLeg.R", "FrontLowLeg.R", 0.75]]
const SWING := 0.26  # radians each leg swings either way from the hip (short, quick steps)
const KNEE := 0.5  # radians a front knee bends while the leg swings forward (hind hocks bend the other way, less)
const GRAZE := Vector2(4.0, 12.0)
const ANIMAL_PATH := "res://assets/quaternius_animals/"
## Kit model per animal and its scale to real size (the models are about 4-5x too big).
const MODELS := {"sheep": ["Sheep", 0.23], "cattle": ["Cow", 0.27], "pigs": ["Pig", 0.17]}

var territory: Territory
var economy: Economy
var estate: Estate
var _posts := MultiMeshInstance3D.new()
var _rails := MultiMeshInstance3D.new()
var _meshes := {}  # animal kind -> simple mesh, when the kit models are missing
var _animals := {}  # barn piece id -> [{"pos", "target", "timer", "seed"}]
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _dirty := true


func setup(t: Territory, eco: Economy, e: Estate, c: Construction) -> void:
	territory = t
	economy = eco
	estate = e
	_rng.seed = 11
	t.plans_changed.connect(func(): _dirty = true)
	c.wall_sites_changed.connect(func(): _dirty = true)
	var post := BoxMesh.new()
	post.size = Vector3(0.16, POST_HEIGHT, 0.16)
	_posts.multimesh = _multimesh(_coloured(post, WOOD, 0.25))
	var rail := BoxMesh.new()  # unit box, stretched between two posts
	_rails.multimesh = _multimesh(_coloured(rail, WOOD, 0.25))
	add_child(_posts)
	add_child(_rails)
	if not ResourceLoader.exists(ANIMAL_PATH + "Sheep.fbx"):
		_meshes = {"sheep": _sheep_mesh(), "cattle": _cattle_mesh(), "pigs": _pig_mesh()}


## One animal in the world: the kit model (facing +z, turned to face -z like the rest), or
## the simple shape.
func _animal_node(kind: String) -> Node3D:
	var holder := Node3D.new()
	if _meshes.is_empty():
		var model: Node3D = load(ANIMAL_PATH + MODELS[kind][0] + ".fbx").instantiate()
		var s: float = MODELS[kind][1]
		model.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3(s, s, s)), Vector3.ZERO)
		holder.add_child(model)
		var anim: AnimationPlayer = model.find_child("AnimationPlayer", true, false)
		if anim:
			if anim.has_animation("Armature|Idle"):
				anim.get_animation("Armature|Idle").loop_mode = Animation.LOOP_LINEAR
			_setup_legs(holder, model)
			holder.set_meta("anim", anim)
			holder.set_meta("kind", kind)
			anim.play("Armature|Idle")
			anim.seek(randf() * 2.0)
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = _meshes[kind]
		holder.add_child(mi)
	add_child(holder)
	return holder


## For the walk: each leg's bones, its rest pose, the axis it swings about (across the body)
## with the sign that moves the hoof forward, and the leg length (for the rhythm).
func _setup_legs(holder: Node3D, model: Node3D) -> void:
	var sk: Skeleton3D = model.find_child("Skeleton3D", true, false)
	if sk == null:
		return
	var to_model: Transform3D = model.global_transform.affine_inverse() * sk.global_transform if model.is_inside_tree() else _path_xform(model, sk)
	var across: Vector3 = (to_model.basis.inverse() * Vector3.RIGHT).normalized()  # skeleton space
	var forward: Vector3 = (to_model.basis.inverse() * Vector3.BACK).normalized()  # models face +z
	var legs := []
	var length := 0.0
	for leg in LEGS:
		var up := sk.find_bone(leg[0])
		var low := sk.find_bone(leg[1])
		var end := sk.find_bone(leg[1] + "_end")
		if up < 0 or low < 0 or end < 0:
			return
		var hip := sk.get_bone_global_rest(up).origin
		var hoof := sk.get_bone_global_rest(end).origin
		var forward_turn := (Basis(across, 0.1) * (hoof - hip)).dot(forward) > (hoof - hip).dot(forward)
		# The hoof hangs on its own foot bone (on the root), not on the leg: it is moved to the
		# leg's tip every frame, or the hoof stays behind and the mesh stretches.
		var foot := sk.find_bone(String(leg[0]).replace("UpLeg", "Foot"))
		legs.append({"up": up, "low": low, "end": end, "foot": foot, "phase": leg[2],
				"sign": 1.0 if forward_turn else -1.0, "front": String(leg[0]).begins_with("Front")})
		length = maxf(length, (to_model.basis * (hoof - hip)).length())
	holder.set_meta("legs", legs)
	holder.set_meta("skeleton", sk)
	holder.set_meta("across", across)
	holder.set_meta("leg_length", length * model.scale.y)


func _path_xform(from: Node3D, to: Node3D) -> Transform3D:
	var xf := Transform3D()
	var n: Node = to
	while n != from and n is Node3D:
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## One frame of the walk: the cycle advances so far that the hooves keep pace with the ground
## (a hoof sweeps back 2 x leg x sin(swing) in half a cycle while on the ground). The legs move
## from the standing pose of the model's idle (its rest pose has the hooves twisted flat).
func _walk_legs(a: Dictionary, holder: Node3D, pace: float, dt: float) -> void:
	var sk: Skeleton3D = holder.get_meta("skeleton")
	var across: Vector3 = holder.get_meta("across")
	if not holder.has_meta("stand"):
		_capture_stance(holder, sk)
	var stand: Dictionary = holder.get_meta("stand")
	var reach: float = 2.0 * holder.get_meta("leg_length") * sin(SWING)
	a.cycle = fmod(a.get("cycle", 0.0) + dt * pace / maxf(2.0 * reach, 0.05), 1.0)
	for leg in holder.get_meta("legs"):
		var t: float = TAU * (a.cycle + leg.phase)
		var hip: float = leg.sign * SWING * sin(t)
		var lift := maxf(0.0, cos(t))  # while the leg swings forward, off the ground
		var knee: float = (-KNEE if leg.front else KNEE * 0.6) * leg.sign * lift
		var parent_g: Basis = stand.global[sk.get_bone_parent(leg.up)]
		var turn := parent_g.inverse() * Basis(across, hip) * parent_g
		sk.set_bone_pose_rotation(leg.up, turn.get_rotation_quaternion() * stand.local[leg.up])
		var up_g: Basis = stand.global[leg.up]
		var bend := up_g.inverse() * Basis(across, knee) * up_g
		sk.set_bone_pose_rotation(leg.low, bend.get_rotation_quaternion() * stand.local[leg.low])
		if leg.foot >= 0:
			var foot_g: Transform3D = sk.get_bone_global_pose(leg.end) * stand.hoof[leg.foot]
			var local := sk.get_bone_global_pose(sk.get_bone_parent(leg.foot)).affine_inverse() * foot_g
			sk.set_bone_pose_position(leg.foot, local.origin)
			sk.set_bone_pose_rotation(leg.foot, local.basis.get_rotation_quaternion())


## The standing pose (the idle's first frame) of the leg bones and their parents.
func _capture_stance(holder: Node3D, sk: Skeleton3D) -> void:
	var anim: AnimationPlayer = holder.get_meta("anim")
	anim.play("Armature|Idle")
	anim.seek(0.0, true)
	var local := {}
	var global := {}
	var hoof := {}  # foot bone -> where it sits relative to its leg's tip
	for leg in holder.get_meta("legs"):
		for b in [leg.up, leg.low, sk.get_bone_parent(leg.up)]:
			local[b] = sk.get_bone_pose_rotation(b)
			global[b] = sk.get_bone_global_pose(b).basis.orthonormalized()
		if leg.foot >= 0:
			hoof[leg.foot] = sk.get_bone_global_pose(leg.end).affine_inverse() * sk.get_bone_global_pose(leg.foot)
	holder.set_meta("stand", {"local": local, "global": global, "hoof": hoof})


func _process(delta: float) -> void:
	if economy == null:
		return
	economy.recount_if_needed()
	if _dirty:
		_dirty = false
		_build_fences()
	var dt := delta * estate.speed()
	_clock += dt
	_sync_animals()
	_move_animals(dt)
	_draw_animals()


# --- Fences ---------------------------------------------------------------------------

## A fence along every side of a finished pasture square that doesn't touch more
## finished pasture or a barn. Posts at every corner; one gap with a gate per pasture.
func _build_fences() -> void:
	var t := territory
	var cs := Territory.CELL_SIZE
	var posts := {}  # corner (in squares) -> true
	var rails: Array[Transform3D] = []
	var manor_door := Vector2(t.manor_rect.get_center().x, t.manor_rect.end.y) * cs
	for p in t.pastures(true):
		var edges := []  # [corner a, corner b]
		for c in p.cells:
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n: Vector2i = c + d
				if t.is_pasture(n, true) or t.is_barn(t.building_at(n)):
					continue
				edges.append(_edge_corners(c, d))
		if edges.is_empty():
			continue
		# The gate: the fence side nearest the manor, so people come and go that way.
		var gate := 0
		var best := INF
		for k in edges.size():
			var mid := Vector2(edges[k][0] + edges[k][1]) * 0.5 * cs
			var dist := mid.distance_squared_to(manor_door)
			if dist < best:
				best = dist
				gate = k
		for k in edges.size():
			var a: Vector2i = edges[k][0]
			var b: Vector2i = edges[k][1]
			posts[a] = true
			posts[b] = true
			if k == gate:
				_add_gate(rails, a, b)
			else:
				for h in RAIL_HEIGHTS:
					rails.append(_beam(_corner(a, h), _corner(b, h), Vector2(0.07, 0.12)))
	var post_xforms: Array[Transform3D] = []
	for c in posts:
		var lean := Basis(Vector3(1, 0, 1).normalized(), (hash(c) % 100 - 50) * 0.0006)
		post_xforms.append(Transform3D(lean, _corner(c, POST_HEIGHT / 2.0 - 0.1)))
	_fill(_posts.multimesh, post_xforms)
	_fill(_rails.multimesh, rails)


## The two corners (in squares) of side d of square c.
func _edge_corners(c: Vector2i, d: Vector2i) -> Array:
	match d:
		Vector2i.LEFT: return [c, c + Vector2i(0, 1)]
		Vector2i.RIGHT: return [c + Vector2i(1, 0), c + Vector2i(1, 1)]
		Vector2i.UP: return [c, c + Vector2i(1, 0)]
		_: return [c + Vector2i(0, 1), c + Vector2i(1, 1)]


## A point on the ground at a square corner, `up` metres above it.
func _corner(c: Vector2i, up: float) -> Vector3:
	var x := c.x * Territory.CELL_SIZE
	var z := c.y * Territory.CELL_SIZE
	return Vector3(x, territory.height_at(x, z) + up, z)


## A closed wooden gate: three boards and a diagonal brace between two posts.
func _add_gate(rails: Array[Transform3D], a: Vector2i, b: Vector2i) -> void:
	for h in [0.3, 0.7, 1.1]:
		rails.append(_beam(_corner(a, h), _corner(b, h), Vector2(0.05, 0.16)))
	rails.append(_beam(_corner(a, 0.3), _corner(b, 1.1), Vector2(0.05, 0.12)))


## A unit box stretched from a to b, `size` (thickness, height) across.
func _beam(a: Vector3, b: Vector3, size: Vector2) -> Transform3D:
	var along := b - a
	var side := Vector3.UP.cross(along).normalized()
	var basis := Basis(along, Vector3.UP * size.y, side * size.x)
	return Transform3D(basis, (a + b) * 0.5)


# --- Animals --------------------------------------------------------------------------

## Keeps as many animals in each barn's pasture as the economy says it holds.
func _sync_animals() -> void:
	var alive := {}
	for p in economy.pastures:
		for b in p.barns:
			alive[b.id] = true
			var herd: Array = _animals.get(b.id, [])
			var count := int(b.animals)  # the herd grows in fractions as it breeds: whole animals only
			while herd.size() > count:
				herd.pop_back().node.queue_free()
			while herd.size() < count:
				var at := _spot(p.cells, Vector3.INF)
				herd.append({"pos": at, "target": at, "timer": _rng.randf_range(0.0, GRAZE.y), "seed": _rng.randf() * 100.0, "node": _animal_node(b.animal)})
			_animals[b.id] = herd
	for id in _animals.keys():
		if not alive.has(id):
			for a in _animals[id]:
				a.node.queue_free()
			_animals.erase(id)


## A grazing spot on the pasture: near `near` (a few squares) when given, so animals
## wander rather than cross the whole field at once.
func _spot(cells: Array, near: Vector3) -> Vector3:
	var pick: Vector2i = cells[_rng.randi_range(0, cells.size() - 1)]
	if near != Vector3.INF:
		var here := territory.cell_at(near)
		for k in 24:
			var c: Vector2i = cells[_rng.randi_range(0, cells.size() - 1)]
			if c.distance_squared_to(here) <= 16:
				pick = c
				break
	var p := territory.cell_center(pick)
	return p + Vector3(_rng.randf_range(-0.7, 0.7), 0, _rng.randf_range(-0.7, 0.7))


func _move_animals(dt: float) -> void:
	for p in economy.pastures:
		for b in p.barns:
			var pace: float = PACE[b.animal]
			for a in _animals.get(b.id, []):
				var to: Vector3 = a.target - a.pos
				to.y = 0.0
				if to.length() > 0.05:
					var step := minf(pace * dt, to.length())
					a.pos += to.normalized() * step
					a.facing = atan2(-to.x, -to.z)
				else:
					a.timer -= dt
					if a.timer <= 0.0:
						a.timer = _rng.randf_range(GRAZE.x, GRAZE.y)
						a.target = _spot(p.cells, a.pos)
				a.pos.y = territory.height_at(a.pos.x, a.pos.z)


func _draw_animals() -> void:
	var speed := estate.speed()
	for p in economy.pastures:
		for b in p.barns:
			for a in _animals.get(b.id, []):
				var basis := Basis(Vector3.UP, a.get("facing", a.seed))
				var to: Vector3 = a.target - a.pos
				var pos: Vector3 = a.pos
				var moving := Vector2(to.x, to.z).length() > 0.05
				var anim: AnimationPlayer = a.node.get_meta("anim", null)
				if anim:
					anim.speed_scale = speed
					if moving and a.node.has_meta("legs"):
						# Walking: our own leg swing instead of the model's idle.
						if anim.is_playing():
							anim.pause()
						_walk_legs(a, a.node, PACE[b.animal], get_process_delta_time() * speed)
					elif not anim.is_playing():
						a.node.get_meta("skeleton").reset_bone_poses()
						anim.play("Armature|Idle", 0.3)
				elif not moving:
					# Grazing: the head dips now and then.
					basis = basis * Basis(Vector3.RIGHT, -0.08 * maxf(0.0, sin(_clock * 1.3 + a.seed)))
				else:
					pos.y += absf(sin(_clock * 6.0 + a.seed)) * 0.03
				a.node.transform = Transform3D(basis, pos)


# --- Meshes ---------------------------------------------------------------------------
# Simple shapes standing on y = 0 and facing -Z, like the villagers.

func _sheep_mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	var wool := Color(0.9, 0.87, 0.78)
	var dark := Color(0.16, 0.14, 0.13)
	_add_part(m, _capsule(0.3, 0.95), Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 0.55, 0)), wool, 0.12)
	_add_part(m, _box(Vector3(0.2, 0.22, 0.28)), Transform3D(Basis(), Vector3(0, 0.66, -0.52)), dark, 0.1)
	_add_legs(m, Vector2(0.14, 0.27), 0.36, 0.07, dark)
	return m


func _cattle_mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	var hide := Color(0.46, 0.3, 0.19)
	_add_part(m, _box(Vector3(0.7, 0.75, 1.6)), Transform3D(Basis(), Vector3(0, 1.0, 0)), hide, 0.35)
	_add_part(m, _box(Vector3(0.36, 0.4, 0.5)), Transform3D(Basis(), Vector3(0, 1.12, -0.98)), hide, 0.35)
	_add_part(m, _box(Vector3(0.6, 0.06, 0.06)), Transform3D(Basis(), Vector3(0, 1.36, -0.92)), Color(0.85, 0.8, 0.7), 0.05)  # horns
	_add_legs(m, Vector2(0.24, 0.62), 0.66, 0.14, hide.darkened(0.3))
	return m


func _pig_mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	var pink := Color(0.86, 0.62, 0.56)
	_add_part(m, _capsule(0.27, 0.95), Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 0.4, 0)), pink, 0.2)
	_add_part(m, _box(Vector3(0.16, 0.14, 0.1)), Transform3D(Basis(), Vector3(0, 0.4, -0.5)), pink.darkened(0.15), 0.1)
	_add_legs(m, Vector2(0.13, 0.26), 0.2, 0.08, pink.darkened(0.2))
	return m


## Four legs at (+-x, +-z), `height` tall.
func _add_legs(m: ArrayMesh, spread: Vector2, height: float, thick: float, color: Color) -> void:
	var leg := _box(Vector3(thick, height, thick))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_part(m, leg, Transform3D(Basis(), Vector3(sx * spread.x, height / 2.0, sz * spread.y)), color, 0.1)


func _capsule(radius: float, height: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = height
	c.radial_segments = 10
	c.rings = 3
	return c


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


# --- Helpers --------------------------------------------------------------------------

func _multimesh(mesh: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	return mm


func _fill(mm: MultiMesh, transforms: Array[Transform3D]) -> void:
	mm.instance_count = transforms.size()
	for k in transforms.size():
		mm.set_instance_transform(k, transforms[k])


func _coloured(mesh: Mesh, color: Color, variation: float) -> ArrayMesh:
	var m := ArrayMesh.new()
	_add_part(m, mesh, Transform3D(), color, variation)
	return m


func _add_part(m: ArrayMesh, mesh: Mesh, xform: Transform3D, color: Color, variation: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(mesh, 0, xform)
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
	var mat := ShaderMaterial.new()
	mat.shader = PropShader
	mat.set_shader_parameter("albedo", color)
	mat.set_shader_parameter("variation", variation)
	m.surface_set_material(m.get_surface_count() - 1, mat)
