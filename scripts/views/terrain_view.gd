extends MeshInstance3D
## Draws the territory's ground, water, and (as an overlay) the planning table.

const TerrainShader := preload("res://shaders/terrain.gdshader")
const OverlayShader := preload("res://shaders/plan_overlay.gdshader")
const WaterShader := preload("res://shaders/water.gdshader")
const PropShader := preload("res://shaders/prop.gdshader")

const GROUND_COLORS := {
	Territory.Ground.GRASS: Color(0.34, 0.47, 0.2),
	Territory.Ground.FOREST: Color(0.22, 0.32, 0.14),
	Territory.Ground.WATER: Color(0.33, 0.31, 0.24),
	Territory.Ground.ROCK: Color(0.46, 0.44, 0.41),
	Territory.Ground.SAND: Color(0.6, 0.55, 0.4),
}
const MEADOW := Color(0.5, 0.52, 0.24)

var overlay_material: ShaderMaterial
var territory: Territory
var _ground_image: Image
var _ground_tex: ImageTexture
var _patches := FastNoiseLite.new()


func set_highlight(project_id: int) -> void:
	material_override.set_shader_parameter("highlight_project", project_id)
	overlay_material.set_shader_parameter("highlight_project", project_id)


## textures: {"plan_tex", "progress_tex", "project_tex", "struct_tex"}, kept up to date by main.gd.
func build(t: Territory, textures: Dictionary) -> void:
	mesh = _build_mesh(t)

	var mat := ShaderMaterial.new()
	mat.shader = TerrainShader
	territory = t
	mat.set_shader_parameter("ground_tex", _ground_texture(t))
	mat.set_shader_parameter("map_cells", float(t.size))
	mat.set_shader_parameter("cell_size", Territory.CELL_SIZE)
	material_override = mat

	# The planning overlay is drawn on the same ground mesh, on top of everything else.
	overlay_material = ShaderMaterial.new()
	overlay_material.shader = OverlayShader
	overlay_material.render_priority = 10
	overlay_material.set_shader_parameter("map_cells", float(t.size))
	overlay_material.set_shader_parameter("cell_size", Territory.CELL_SIZE)
	material_overlay = overlay_material
	for key in textures:
		mat.set_shader_parameter(key, textures[key])
		overlay_material.set_shader_parameter(key, textures[key])

	var w := t.world_size()
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(w, w)
	water.mesh = plane
	water.position = Vector3(w / 2.0, t.water_level, w / 2.0)
	var water_mat := ShaderMaterial.new()
	water_mat.shader = WaterShader
	water.material_override = water_mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

	# Land outside the territory, so the map doesn't float in the sky.
	var skirt := MeshInstance3D.new()
	var skirt_plane := PlaneMesh.new()
	skirt_plane.size = Vector2(w * 12.0, w * 12.0)
	skirt.mesh = skirt_plane
	skirt.position = Vector3(w / 2.0, -3.0, w / 2.0)
	var skirt_mat := ShaderMaterial.new()
	skirt_mat.shader = PropShader
	skirt_mat.set_shader_parameter("albedo", Color(0.2, 0.28, 0.13))
	skirt_mat.set_shader_parameter("variation", 0.0)
	skirt.material_override = skirt_mat
	add_child(skirt)


func _build_mesh(t: Territory) -> ArrayMesh:
	var n := t.size + 1
	var cs := Territory.CELL_SIZE
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	verts.resize(n * n)
	normals.resize(n * n)
	uvs.resize(n * n)
	for y in n:
		for x in n:
			var i := y * n + x
			verts[i] = Vector3(x * cs, t.corner_height(x, y), y * cs)
			var hl := t.corner_height(maxi(x - 1, 0), y)
			var hr := t.corner_height(mini(x + 1, n - 1), y)
			var hu := t.corner_height(x, maxi(y - 1, 0))
			var hd := t.corner_height(x, mini(y + 1, n - 1))
			normals[i] = Vector3(hl - hr, 2.0 * cs, hu - hd).normalized()
			uvs[i] = Vector2(x, y) / float(t.size)
	var indices := PackedInt32Array()
	indices.resize(t.size * t.size * 6)
	var k := 0
	for y in t.size:
		for x in t.size:
			var a := y * n + x
			var b := a + 1
			var c := a + n
			var d := c + 1
			indices[k] = a; indices[k + 1] = b; indices[k + 2] = c
			indices[k + 3] = b; indices[k + 4] = d; indices[k + 5] = c
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _ground_texture(t: Territory) -> ImageTexture:
	_ground_image = Image.create(t.size, t.size, false, Image.FORMAT_RGB8)
	_patches.seed = t.map_seed + 3
	_patches.frequency = 0.03
	for y in t.size:
		for x in t.size:
			_ground_image.set_pixel(x, y, _ground_color(x, y))
	_ground_tex = ImageTexture.create_from_image(_ground_image)
	return _ground_tex


func _ground_color(x: int, y: int) -> Color:
	var g: int = territory.ground[y * territory.size + x]
	var col: Color = GROUND_COLORS[g]
	if g == Territory.Ground.GRASS:
		col = col.lerp(MEADOW, clampf(_patches.get_noise_2d(x, y) + 0.3, 0.0, 1.0) * 0.6)
	return col


## Recolours squares whose ground changed (felled forest, quarried rock).
func refresh_ground(cells: Array) -> void:
	for i in cells:
		var c := territory.cell_of(i)
		_ground_image.set_pixel(c.x, c.y, _ground_color(c.x, c.y))
	_ground_tex.update(_ground_image)
