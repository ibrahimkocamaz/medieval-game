extends Node2D
## The 2D map: one quad over the whole territory drawn by map2d.gdshader (ground, water, forest,
## everything on squares, and the planning table's paper look). The world is drawn in metres:
## x = east, y = south (the territory's x / z).

const MapShader := preload("res://shaders/map2d.gdshader")

var material_2d := ShaderMaterial.new()
var territory: Territory
var estate: Estate
var _mask_image: Image
var _mask_tex: ImageTexture


## textures: main.gd's per-square textures (plans, progress, buildings, ...), kept up to date there.
func build(t: Territory, e: Estate, textures: Dictionary) -> void:
	territory = t
	estate = e
	material_2d.shader = MapShader
	material_2d.set_shader_parameter("map_cells", float(t.size))
	material_2d.set_shader_parameter("cell_size", Territory.CELL_SIZE)
	for key in textures:
		material_2d.set_shader_parameter(key, textures[key])
	material_2d.set_shader_parameter("ground_mask_tex", _mask_texture(t))
	material_2d.set_shader_parameter("height_tex", _height_texture(t))
	material = material_2d
	queue_redraw()


func _draw() -> void:
	if territory == null:
		return
	var w := territory.world_size()
	# A wide margin of plain land around the territory, then the territory itself.
	draw_rect(Rect2(-w, -w, w * 3.0, w * 3.0), Color(0.36, 0.48, 0.24))
	draw_rect(Rect2(0, 0, w, w), Color.WHITE)


func _process(_delta: float) -> void:
	if estate:
		material_2d.set_shader_parameter("year_phase", fmod(estate.day, float(Estate.DAYS_PER_YEAR)) / Estate.DAYS_PER_SEASON)


func set_highlight(project_id: int) -> void:
	material_2d.set_shader_parameter("highlight_project", project_id)


## Water, forest and rock as a smoothly filtered texture, so banks and forest edges are curves.
func _mask_texture(t: Territory) -> ImageTexture:
	_mask_image = Image.create(t.size, t.size, false, Image.FORMAT_RGBA8)
	for i in t.ground.size():
		var c := t.cell_of(i)
		_mask_image.set_pixel(c.x, c.y, _mask_color(i))
	_mask_tex = ImageTexture.create_from_image(_mask_image)
	return _mask_tex


func _mask_color(i: int) -> Color:
	var g := territory.ground[i]
	return Color(1.0 if g == Territory.Ground.WATER else 0.0, 1.0 if g == Territory.Ground.FOREST else 0.0,
			1.0 if g == Territory.Ground.ROCK else 0.0, 1.0)


## Squares whose ground changed (forest felled or grown, rock quarried).
func refresh_ground(cells: Array) -> void:
	for i in cells:
		var c := territory.cell_of(i)
		_mask_image.set_pixel(c.x, c.y, _mask_color(i))
	_mask_tex.update(_mask_image)


func _height_texture(t: Territory) -> ImageTexture:
	var n := t.size + 1
	var img := Image.create(n, n, false, Image.FORMAT_RF)
	for y in n:
		for x in n:
			img.set_pixel(x, y, Color(t.corner_height(x, y), 0, 0))
	return ImageTexture.create_from_image(img)
