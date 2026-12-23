class_name PeopleKit
extends RefCounted
## Builds animated people from Quaternius' free CC0 character packs (assets/quaternius_people):
## an outfit (Modular Character Outfits - Fantasy: peasant for villagers, ranger for soldiers)
## with the head, forearms and hands cut from a Universal Base Character's body (the free
## outfits come without them), eyes, eyebrows and hair; all on the outfit's skeleton, moved
## by the Universal Animation Library (same 65-bone rig for all of them).
## Characters stand on y = 0 and face +z.

const PATH := "res://assets/quaternius_people/"
const LIBRARY := "UAL1_Standard.glb"
## Body parts taken from the base body: triangles that move mostly with these bones
## (the women's outfit has its own gloved hands, so only the head).
const KEEP_BONES := {"male": ["Head", "neck_01", "lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky"],
		"female": ["Head", "neck_01"]}
const HAIR := {"male": ["Hair_Buzzed", "Hair_SimpleParted", "Hair_Long", ""], "female": ["Hair_Buns", "Hair_Long", "Hair_SimpleParted"]}
const CLOTH_VARIANTS := ["T_Peasant_BaseColor", "T_Peasant_2_BaseColor", "T_Peasant_3_BaseColor"]
## Hair colours (the kit's hair texture is grey, made to be tinted): browns, black, fair, red, grey.
const HAIR_COLOURS := [Color(0.36, 0.24, 0.15), Color(0.22, 0.15, 0.1), Color(0.12, 0.1, 0.09), Color(0.72, 0.58, 0.36),
		Color(0.55, 0.28, 0.14), Color(0.5, 0.33, 0.2), Color(0.62, 0.6, 0.57)]

static var _cache := {}


static func available() -> bool:
	return ResourceLoader.exists(PATH + LIBRARY) and ResourceLoader.exists(PATH + "Male_Peasant.gltf")


## A new person. outfit: "peasant" or "ranger". Returns the root; its "anim" meta is the
## AnimationPlayer (animations as in the library, the import drops "_Loop": Walk, Idle, ...).
## All of a person's parts are one skinned mesh (one skin pass, one draw per material),
## cached per outfit, hair and beard; clothes and hair colours are per-person materials.
static func make(outfit: String, female: bool, rng: RandomNumberGenerator) -> Node3D:
	var sex := "female" if female else "male"
	var hair: String = HAIR[sex][rng.randi_range(0, HAIR[sex].size() - 1)]
	if outfit == "ranger":
		hair = ""  # under the hood
	var beard := not female and rng.randf() < 0.4
	var root: Node3D = _scene(("Female_" if female else "Male_") + outfit.capitalize() + ".gltf").instantiate()
	var skel: Skeleton3D = root.find_child("Skeleton3D", true, false)
	var merged: Array = _merged(outfit, sex, hair, beard)
	for mi in skel.get_children():
		if mi is MeshInstance3D:
			mi.free()
	var mi := _attach(skel, merged[0], merged[1])
	var cloth := rng.randi_range(0, CLOTH_VARIANTS.size() - 1)
	var colour := rng.randi_range(0, HAIR_COLOURS.size() - 1)
	for k in mi.mesh.get_surface_count():
		var mat: Material = mi.mesh.surface_get_material(k)
		if outfit == "peasant" and mat.resource_name.begins_with("MI_Peasant"):
			mi.set_surface_override_material(k, _cloth(cloth))
		elif mat.resource_name.contains("Hair"):
			mi.set_surface_override_material(k, _hair_material(mat, colour))
	var anim := AnimationPlayer.new()
	anim.add_animation_library("", _library())
	root.add_child(anim)
	root.set_meta("anim", anim)
	return root


## [mesh, skin]: the outfit, the base body's head/forearms/hands, eyes and eyebrows, and the
## hair and beard merged into one mesh on the outfit's skin, one surface per material.
static func _merged(outfit: String, sex: String, hair: String, beard: bool) -> Array:
	var key := "_merged_%s_%s_%s_%s" % [outfit, sex, hair, beard]
	if _cache.has(key):
		return _cache[key]
	var parts := []  # [mesh, skin, bind names]
	var src: Node = _scene(("Female_" if sex == "female" else "Male_") + outfit.capitalize() + ".gltf").instantiate()
	var skel: Skeleton3D = src.find_child("Skeleton3D", true, false)
	for mi in src.find_children("*", "MeshInstance3D", true, false):
		parts.append([mi.mesh, mi.skin, _bind_names(mi.skin, skel)])
	src.free()
	parts.append_array(_body_parts(sex))
	for name in ([hair] if hair != "" else []) + (["Hair_Beard"] if beard else []):
		parts.append(_rigged(name))
	var target_skin: Skin = parts[0][1]
	var target := {}  # bone name -> bind index in the target skin
	for i in parts[0][2].size():
		target[parts[0][2][i]] = i
	var groups := {}  # material -> arrays being filled
	for part in parts:
		var mesh: Mesh = part[0]
		for sf in mesh.get_surface_count():
			var mat: Material = mesh.surface_get_material(sf)
			if not groups.has(mat):
				groups[mat] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "t": PackedFloat32Array(), "uv": PackedVector2Array(),
						"b": PackedInt32Array(), "w": PackedFloat32Array(), "i": PackedInt32Array()}
			_append(groups[mat], mesh.surface_get_arrays(sf), part[1], part[2], target_skin, target)
	var out := ImporterMesh.new()
	for mat in groups:
		var g: Dictionary = groups[mat]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g.v
		arrays[Mesh.ARRAY_NORMAL] = g.n
		arrays[Mesh.ARRAY_TANGENT] = g.t
		arrays[Mesh.ARRAY_TEX_UV] = g.uv
		arrays[Mesh.ARRAY_BONES] = g.b
		arrays[Mesh.ARRAY_WEIGHTS] = g.w
		arrays[Mesh.ARRAY_INDEX] = g.i
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mat)
	out.generate_lods(25.0, 60.0, [])  # simpler versions for people far from the camera
	_cache[key] = [out.get_mesh(), target_skin]
	return _cache[key]


## Adds one surface's triangles to group g, moved from its own skin onto the target skin:
## bones renamed to the target's, four per corner, and each corner moved so that it sits the
## same way relative to its main bone (exact for parts on one bone: hair, eyes, the head).
static func _append(g: Dictionary, a: Array, skin: Skin, names: PackedStringArray, target_skin: Skin, target: Dictionary) -> void:
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var tangents = a[Mesh.ARRAY_TANGENT]
	var uvs = a[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var per: int = bones.size() / verts.size()
	var same := skin == target_skin
	var moves := {}  # source bind -> transform onto the target skin
	# Only the corners the triangles use (the cut body keeps all its corners otherwise).
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var remap := {}  # old corner -> new
	for i in index:
		if not remap.has(i):
			remap[i] = g.v.size() + remap.size()
	for v in remap:
		# The four strongest bones of this corner.
		var top := []
		for k in per:
			top.append([weights[v * per + k], bones[v * per + k]])
		top.sort_custom(func(x, y): return x[0] > y[0])
		var total := 0.0
		for k in 4:
			total += top[k][0]
		var xf := Transform3D()
		if not same:
			var b: int = top[0][1]
			if not moves.has(b):
				var tb: int = target.get(names[b], 0)
				moves[b] = target_skin.get_bind_pose(tb).affine_inverse() * skin.get_bind_pose(b)
			xf = moves[b]
		g.v.append(xf * verts[v])
		g.n.append((xf.basis * normals[v]).normalized())
		if tangents != null and tangents.size() == verts.size() * 4:
			var tv: Vector3 = (xf.basis * Vector3(tangents[v * 4], tangents[v * 4 + 1], tangents[v * 4 + 2])).normalized()
			g.t.append_array([tv.x, tv.y, tv.z, tangents[v * 4 + 3]])
		else:
			g.t.append_array([1.0, 0.0, 0.0, 1.0])
		g.uv.append(uvs[v] if uvs != null else Vector2.ZERO)
		for k in 4:
			g.b.append(target.get(names[top[k][1]], 0))
			g.w.append(top[k][0] / maxf(total, 0.0001))
	for i in index:
		g.i.append(remap[i])


## The bone name of each bind of a skin.
static func _bind_names(skin: Skin, skel: Skeleton3D) -> PackedStringArray:
	var names := PackedStringArray()
	for i in skin.get_bind_count():
		var bone := skin.get_bind_name(i)
		names.append(bone if bone != "" else skel.get_bone_name(skin.get_bind_bone(i)))
	return names


## Puts a tool (a model whose origin is its grip, like the Avramania tools) in the person's
## right hand; it follows the hand through every animation.
static func give_tool(person: Node3D, path: String) -> void:
	if not ResourceLoader.exists(path):
		return
	var skel: Skeleton3D = person.find_child("Skeleton3D", true, false)
	var hand := BoneAttachment3D.new()
	hand.bone_name = "hand_r"
	skel.add_child(hand)
	if not _cache.has(path):
		_cache[path] = load(path)
	var tool: Node3D = _cache[path].instantiate()
	tool.rotation_degrees = Vector3(-70, 0, 0)  # through the fist: hangs down-forward, points ahead in a swing
	hand.add_child(tool)


static func _scene(name: String) -> PackedScene:
	if not _cache.has(name):
		_cache[name] = load(PATH + name)
	return _cache[name]


## The animations, set to loop where their names say so and for the ones used for work.
static func _library() -> AnimationLibrary:
	if not _cache.has("_library"):
		var src: Node = _scene(LIBRARY).instantiate()
		var player: AnimationPlayer = src.find_child("AnimationPlayer", true, false)
		var lib: AnimationLibrary = player.get_animation_library("")
		for n in lib.get_animation_list():
			if n.ends_with("_Loop") or n in ["Idle", "Walk", "Sword_Idle", "Push", "Jog_Fwd", "Sprint", "Sword_Attack", "Fixing_Kneeling", "PickUp_Table", "Interact", "Idle_Talking"]:
				lib.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_cache["_library"] = lib
		src.free()
	return _cache["_library"]


static func _cloth(k: int) -> Material:
	var key := "_cloth%d" % k
	if not _cache.has(key):
		var src: Node = _scene("Male_Peasant.gltf").instantiate()
		var mi: MeshInstance3D = src.find_children("*", "MeshInstance3D", true, false)[0]
		var mat: StandardMaterial3D = mi.mesh.surface_get_material(0).duplicate()
		mat.albedo_texture = load(PATH + CLOTH_VARIANTS[k] + ".png")
		_cache[key] = mat
		src.free()
	return _cache[key]


## [[mesh, skin, bind names], ...] of the base body's head/forearms/hands, eyes and eyebrows.
static func _body_parts(sex: String) -> Array:
	var key := "_parts_" + sex
	if not _cache.has(key):
		var src: Node = _scene(("Superhero_Female" if sex == "female" else "Superhero_Male") + "_FullBody.gltf").instantiate()
		var skel: Skeleton3D = src.find_child("Skeleton3D", true, false)
		var parts := []
		for mi in src.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = mi.mesh if mi.name in ["Eyes", "Eyebrows"] else _cut(mi.mesh, mi.skin, skel, KEEP_BONES[sex])
			parts.append([mesh, mi.skin, _bind_names(mi.skin, skel)])
		_cache[key] = parts
		src.free()
	return _cache[key]


## Only the triangles of `mesh` whose three corners move mostly with these bones.
static func _cut(mesh: Mesh, skin: Skin, skel: Skeleton3D, keep_bones: Array) -> ArrayMesh:
	var keep := {}
	for i in skin.get_bind_count():
		var bone := skin.get_bind_name(i)
		if bone == "":
			bone = skel.get_bone_name(skin.get_bind_bone(i))
		for k in keep_bones:
			if bone.begins_with(k):
				keep[i] = true
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per: int = bones.size() / (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()  # 4 or 8 bones per corner
		var kept := PackedInt32Array()
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, index.size(), 3):
			var ok := true
			for c in 3:
				var v := index[t + c]
				var best := 0
				for b in per:
					if weights[v * per + b] > weights[v * per + best]:
						best = b
				if not keep.has(bones[v * per + best]):
					ok = false
					break
			if ok:
				kept.append_array([index[t], index[t + 1], index[t + 2]])
		arrays[Mesh.ARRAY_INDEX] = kept
		for c in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
			arrays[c] = null  # extra channels the kit's own shaders use; ours don't
		var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(s))
	return out


static func _attach(skel: Skeleton3D, mesh: Mesh, skin: Skin) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.skin = skin
	skel.add_child(mi)
	mi.skeleton = mi.get_path_to(skel)
	return mi


## Hair material `mat` tinted with hair colour k.
static func _hair_material(mat: Material, k: int) -> Material:
	var key := "_hair%d_%d" % [mat.get_instance_id(), k]
	if not _cache.has(key):
		var m: BaseMaterial3D = mat.duplicate()
		m.albedo_color = HAIR_COLOURS[k]
		_cache[key] = m
	return _cache[key]


## [mesh, skin, bind names] of another rigged model (hair, beard).
static func _rigged(name: String) -> Array:
	var key := "_rigged_" + name
	if not _cache.has(key):
		var src: Node = _scene(name + ".gltf").instantiate()
		var skel: Skeleton3D = src.find_child("Skeleton3D", true, false)
		var mi: MeshInstance3D = src.find_children("*", "MeshInstance3D", true, false)[0]
		_cache[key] = [mi.mesh, mi.skin, _bind_names(mi.skin, skel)]
		src.free()
	return _cache[key]
