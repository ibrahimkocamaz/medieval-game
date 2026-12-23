class_name KitMesh
extends RefCounted
## Meshes taken from kit models (Quaternius glTF scenes) to draw many at once with MultiMesh,
## their materials swapped for kit_prop.gdshader so they get the seasons, snow and the paper
## look like everything else. Leaves (materials named Leaves/Leaf/M_Leaf...) turn in autumn.
## Only models whose leaves are cut out of a texture use the (costlier) cut-out shader.

const KitShader := preload("res://shaders/kit_prop.gdshader")
const SolidShader := preload("res://shaders/kit_prop_solid.gdshader")

static var _cache := {}


## The first mesh in the model at `path`, or null when the model is missing.
## opts: "tint" (Color), "recolor" (true: the texture's light and dark in the tint colour),
## "foliage" (1 autumn leaves, 2 evergreen; for leaf materials), "sway".
static func load_mesh(path: String, opts := {}) -> Mesh:
	var key := path + str(opts)
	if _cache.has(key):
		return _cache[key]
	if not ResourceLoader.exists(path):
		return null
	var root: Node = load(path).instantiate()
	var found := root.find_children("*", "MeshInstance3D", true, false)
	if found.is_empty():
		root.free()
		return null
	var mesh: ArrayMesh = found[0].mesh.duplicate()
	for s in mesh.get_surface_count():
		mesh.surface_set_material(s, _material(mesh.surface_get_material(s), opts))
	root.free()
	_cache[key] = mesh
	return mesh


static func _material(src: Material, opts: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SolidShader
	var tint: Color = opts.get("tint", Color.WHITE)
	if src is BaseMaterial3D:
		var std := src as BaseMaterial3D
		var leaves := std.resource_name.contains("Lea")
		var cutout := std.albedo_texture != null and std.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		if std.albedo_texture:
			m.set_shader_parameter("albedo_tex", std.albedo_texture)
		else:
			m.set_shader_parameter("albedo_tex", _white())
			tint *= std.albedo_color
		if std.normal_enabled and std.normal_texture:
			m.set_shader_parameter("normal_tex", std.normal_texture)
			m.set_shader_parameter("has_normal", true)
		if cutout:
			m.shader = KitShader
			m.set_shader_parameter("alpha_cut", maxf(std.alpha_scissor_threshold, 0.35))
		if leaves:
			# Evergreen needles (pine leaves) stay green; other leaves turn.
			var needles := std.resource_name.contains("Pine")
			m.set_shader_parameter("foliage", 2 if needles or opts.get("foliage", 1) == 2 else opts.get("foliage", 1))
			m.set_shader_parameter("sway", opts.get("sway", false))
	else:
		m.set_shader_parameter("albedo_tex", _white())
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("recolor", opts.get("recolor", false))
	m.set_meta("source", src.resource_name if src else "")  # the model's material name
	m.set_meta("tint", tint)  # its own colour, for views that tint it further
	return m


static func _white() -> Texture2D:
	if not _cache.has("_white"):
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_cache["_white"] = ImageTexture.create_from_image(img)
	return _cache["_white"]
