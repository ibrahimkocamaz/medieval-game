extends Node3D
## Sets up the territory and connects everything.
## Territory = the land data, Estate = time, people and stores, Construction = the
## rules that turn plans into buildings. Views only draw; BuildMode only edits plans.

const SAVE_PATH := "user://territory.json"
const OLD_SAVE_COPY := "user://territory_old_v%d.json"  # saves from before the current start are kept here, by version
const ZoneView := preload("res://scripts/views/zone_view.gd")
const PalisadeView := preload("res://scripts/views/palisade_view.gd")
const BridgeView := preload("res://scripts/views/bridge_view.gd")
const FieldView := preload("res://scripts/views/field_view.gd")
const SETTINGS_PATH := "user://settings.cfg"
const MAP_SEED := 1066
const MAP_SIZE := 256
const FOG_DENSITY := 0.0003

## Automated tests run the game with "-- --no-save" so they never touch the player's save.
var saving_enabled := not OS.get_cmdline_user_args().has("--no-save")
## Set by reset_game() just before the scene reloads: start from the village, don't load the save.
static var start_fresh := false
var territory := Territory.new()
var estate := Estate.new()
var construction: Construction
var economy: Economy
var walk: WalkGrid
var zone_view
var palisade_view
var bridge_view
var environment: Environment
var ui_scale := 1.0  # extra interface size on top of scaling with the window (Ctrl/Cmd + = / -)
# Plan data is copied to small GPU textures (one pixel per square) so every shader
# that draws the land reads exactly the same plans.
var _images := {}
var _textures := {}
var _door_bytes := PackedByteArray()  # per square: which side of a building's door square is open

@onready var rig = $CameraRig
@onready var terrain_view = $TerrainView
@onready var forest_view = $ForestView
@onready var plan_markers = $PlanMarkers
@onready var manor = $Manor
@onready var wall_view = $WallView
@onready var structure_view = $StructureView
@onready var villager_view = $VillagerView
@onready var pasture_view = $PastureView
@onready var build_mode = $BuildMode
@onready var ui = $UI


func _ready() -> void:
	_load_settings()
	_stone_from_kit()
	TerritoryGenerator.generate(territory, MAP_SEED, MAP_SIZE)
	if start_fresh:
		start_fresh = false
	else:
		_load_game()
	construction = Construction.new(territory, estate)
	walk = WalkGrid.new(territory)
	walk.rebuild()
	economy = Economy.new(territory, estate, walk)
	construction.economy = economy

	_make_texture("plan_tex", territory.plans, Image.FORMAT_R8)
	_make_texture("progress_tex", territory.progress_bytes, Image.FORMAT_R8)
	_make_texture("project_tex", territory.project_bytes, Image.FORMAT_RG8)
	_make_texture("struct_tex", territory.structures, Image.FORMAT_R8)
	_make_texture("demolish_tex", territory.demolish, Image.FORMAT_R8)
	_make_texture("building_tex", territory.building_bytes, Image.FORMAT_RG8)
	_make_texture("btype_tex", territory.building_type_bytes, Image.FORMAT_R8)
	_make_texture("ground_type_tex", territory.ground, Image.FORMAT_R8)
	_make_texture("deposit_tex", territory.deposits, Image.FORMAT_R8)
	_make_texture("fertility_tex", territory.fertility, Image.FORMAT_R8)
	_door_bytes.resize(MAP_SIZE * MAP_SIZE)
	_make_texture("door_tex", _door_bytes, Image.FORMAT_R8)
	_textures["look_palette"] = _look_palette()

	_setup_world()
	terrain_view.build(territory, _textures)
	forest_view.build(territory)
	manor.build(territory)
	plan_markers.setup(territory)
	wall_view.setup(territory, construction)
	structure_view.economy = economy
	structure_view.setup(territory, construction)
	villager_view.setup(territory, economy, estate, construction)
	pasture_view.setup(territory, economy, estate, construction)
	zone_view = ZoneView.new()
	palisade_view = PalisadeView.new()
	bridge_view = BridgeView.new()
	for v in [zone_view, palisade_view, bridge_view]:
		add_child(v)
		v.setup(territory, construction)
	var field_view := FieldView.new()  # crops growing on the fields
	add_child(field_view)
	field_view.setup(territory, estate, construction)
	var start := territory.cell_center(territory.manor_rect.get_center())
	rig.setup(territory, start + Vector3(0, 0, 20))
	rig.mode_changed.connect(_on_mode_changed)
	build_mode.setup(territory, rig, terrain_view.overlay_material)
	build_mode.instant = construction.instant
	build_mode.structure_view = structure_view
	build_mode.economy = economy
	territory.plans_changed.connect(_on_plans_changed)
	territory.land_changed.connect(_on_land_changed)
	construction.wall_sites_changed.connect(plan_markers.rebuild)
	construction.project_finished.connect(func(order_name): ui.toast("%s is finished" % order_name))
	economy.news.connect(func(text): ui.toast(text))
	walk.rebuilt.connect(_update_doors)
	_update_doors()
	ui.setup(self)
	if saving_enabled and not FileAccess.file_exists(SAVE_PATH):
		save_game()


## Where every building's door is (planned or built), for the planning table: its outline
## is left open there. Buildings without a door (a well) and cut-off ones get none.
func _update_doors() -> void:
	_door_bytes.fill(0)
	for id in walk.entrances:
		var door: Dictionary = walk.entrances[id]
		if door.is_empty() or door.side == Vector2i.ZERO or not Blueprints.has_door(territory.preset_of(id)):
			continue
		var i := territory.cell_index(door.door)
		_door_bytes[i] |= Territory.door_bits(door.side)
	_update_texture("door_tex", _door_bytes)


## Castle walls, towers and gates take the village kit's stone (every material made with
## the wall shader gets these textures).
func _stone_from_kit() -> void:
	var shader: Shader = load("res://shaders/wall.gdshader")
	# The Castle Wall Kit's brick (Loafbrr; LoafbrrAssets, not in git) when present: one texture
	# per 6 m wall face, roughness in the green channel of its MRAO texture.
	var brick := "res://LoafbrrAssets/CastleWallKit/textures/BrickWall/"
	if ResourceLoader.exists(brick + "Base Color_BrickWall.png"):
		shader.set_default_texture_parameter("stone_albedo", load(brick + "Base Color_BrickWall.png"))
		shader.set_default_texture_parameter("stone_rough", load(brick + "MRAO_BrickWall.exr"))
		RenderingServer.global_shader_parameter_set("stone_tile", 6.0)
		RenderingServer.global_shader_parameter_set("stone_rough_mask", Vector4(0, 1, 0, 0))
		RenderingServer.global_shader_parameter_set("stone_tint", Vector3(1.08, 1.0, 0.86))  # a little warmer than the kit's cold grey
		return
	var albedo := "res://assets/quaternius_village/T_UnevenBrick_BaseColor.png"
	if not ResourceLoader.exists(albedo):
		return
	shader.set_default_texture_parameter("stone_albedo", load(albedo))
	shader.set_default_texture_parameter("stone_rough", load("res://assets/quaternius_village/T_UnevenBrick_Roughness.png"))


## The planning table's wash colour for every building look (Blueprints.LOOKS), one pixel each.
func _look_palette() -> ImageTexture:
	var img := Image.create(64, 1, false, Image.FORMAT_RGB8)
	for k in Blueprints.LOOKS.size():
		img.set_pixel(k, 0, Blueprints.LOOKS[k].wash)
	return ImageTexture.create_from_image(img)

func _make_texture(key: String, data: PackedByteArray, format: Image.Format) -> void:
	_images[key] = Image.create_from_data(MAP_SIZE, MAP_SIZE, false, format, data)
	_textures[key] = ImageTexture.create_from_image(_images[key])


func _update_texture(key: String, data: PackedByteArray) -> void:
	var img: Image = _images[key]
	img.set_data(MAP_SIZE, MAP_SIZE, false, img.get_format(), data)
	_textures[key].update(img)


func _setup_world() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.5, 0.78)
	sky_mat.sky_horizon_color = Color(0.72, 0.78, 0.84)
	sky_mat.ground_horizon_color = Color(0.72, 0.78, 0.84)
	sky_mat.ground_bottom_color = Color(0.3, 0.33, 0.3)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.5
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.7, 0.76, 0.84)
	environment.fog_density = FOG_DENSITY
	environment.fog_sky_affect = 0.4
	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.light_energy = 1.4
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 600.0
	add_child(sun)


func _process(delta: float) -> void:
	# Time passes and the workers build.
	var dt_days := delta * estate.speed() / Estate.SECONDS_PER_DAY
	if construction.instant:
		construction.complete_all()
	# Walls rising and roads finishing change where people can walk.
	if not construction.active_sites.is_empty() and Engine.get_process_frames() % 120 == 0:
		walk.mark_dirty()
	walk.update(delta)
	if dt_days > 0.0:
		estate.day += dt_days
		economy.tick(dt_days, construction.builder_demand())
		construction.tick(dt_days)
	else:
		economy.assign(construction.builder_demand())  # keep job numbers current while paused
	_refresh_land()
	if territory.progress_dirty:
		territory.progress_dirty = false
		_update_texture("progress_tex", territory.progress_bytes)

	# One number drives the whole paper look; every shader reads it.
	RenderingServer.global_shader_parameter_set("paper_mix", rig.eased)
	RenderingServer.global_shader_parameter_set("season_look", _season_look())
	# Fog would wash out the far-away planning camera, so it fades with the paper.
	environment.fog_density = FOG_DENSITY * pow(1.0 - rig.eased, 3.0)
	plan_markers.visible = rig.eased < 0.5
	structure_view.labels_visible = rig.eased > 0.85


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_command_or_control_pressed() and event.physical_keycode == KEY_S:
			save_game()
			ui.toast("Territory saved")
		elif event.is_command_or_control_pressed() and event.physical_keycode == KEY_R:
			restart_game()
		elif event.is_command_or_control_pressed() and event.physical_keycode in [KEY_EQUAL, KEY_KP_ADD]:
			set_ui_scale(ui_scale + 0.1)
		elif event.is_command_or_control_pressed() and event.physical_keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
			set_ui_scale(ui_scale - 0.1)
		elif event.physical_keycode == KEY_TAB or event.physical_keycode == KEY_B:
			toggle_planning()
		elif event.physical_keycode == KEY_SPACE:
			set_speed(1 if estate.speed_index == 0 else 0)


## Makes the whole interface bigger or smaller, and remembers it for next time.
func set_ui_scale(value: float) -> void:
	ui_scale = clampf(snappedf(value, 0.1), 0.7, 2.0)
	get_tree().root.content_scale_factor = ui_scale
	var cfg := ConfigFile.new()
	cfg.set_value("interface", "scale", ui_scale)
	cfg.save(SETTINGS_PATH)
	if ui:
		ui.toast("Interface size %d%%" % roundi(ui_scale * 100.0))


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		ui_scale = float(cfg.get_value("interface", "scale", 1.0))
	get_tree().root.content_scale_factor = ui_scale


func toggle_planning() -> void:
	rig.set_planning(not rig.planning)


func set_speed(index: int) -> void:
	estate.speed_index = index
	ui.refresh()


func set_instant_build(on: bool) -> void:
	construction.instant = on
	build_mode.instant = on
	ui.toast("Building instantly (testing)" if on else "Workers build over time")


func highlight_project(id: int) -> void:
	terrain_view.set_highlight(id)


func _on_mode_changed(planning: bool) -> void:
	if not planning:
		save_game()
	ui.refresh()


func _on_plans_changed() -> void:
	_update_texture("plan_tex", territory.plans)
	_update_texture("project_tex", territory.project_bytes)
	_update_texture("progress_tex", territory.progress_bytes)
	_update_texture("demolish_tex", territory.demolish)
	_update_texture("building_tex", territory.building_bytes)
	_update_texture("btype_tex", territory.building_type_bytes)
	plan_markers.rebuild()
	ui.refresh()


## Land used up or cleared: collect the squares and update the views once per frame.
var _changed_land: Array = []


func _on_land_changed(cells: Array) -> void:
	_changed_land.append_array(cells)


func _refresh_land() -> void:
	if _changed_land.is_empty():
		return
	terrain_view.refresh_ground(_changed_land)
	_update_texture("ground_type_tex", territory.ground)
	_update_texture("deposit_tex", territory.deposits)
	_changed_land.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()


## Saves, opens a fresh copy of the game (with the latest code) and closes this one.
## How the land looks through the year: x = autumn colours, y = snow (0..1).
func _season_look() -> Vector2:
	var year_day := fmod(estate.day, float(Estate.DAYS_PER_YEAR)) / Estate.DAYS_PER_SEASON  # 0..4
	var autumn := clampf(1.0 - absf(year_day - 2.6) / 0.9, 0.0, 1.0)
	var snow := clampf(minf(year_day - 3.1, 4.0 - year_day) * 3.0, 0.0, 1.0)
	return Vector2(autumn, snow)


## Back to the starting village (Ibrahim: a button to reset to the starting position).
## The scene reloads with a freshly generated map; the new start is saved over the old.
func reset_game() -> void:
	start_fresh = true
	get_tree().reload_current_scene()


func restart_game() -> void:
	save_game()
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://")])
	var user_args := OS.get_cmdline_user_args()
	if not user_args.is_empty():
		args.append("--")
		args.append_array(user_args)
	OS.create_process(OS.get_executable_path(), args)
	get_tree().quit()


func save_game() -> void:
	if not saving_enabled:
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"territory": territory.save_data(), "estate": estate.save_data()}))


func _load_game() -> void:
	if not saving_enabled or not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not data is Dictionary:
		return
	if data.has("territory") and territory.load_data(data.territory):
		estate.load_data(data.get("estate", {}))
	else:
		# A save from before the current starting settlement: keep a copy, start fresh.
		var version := int(data.get("territory", data).get("version", 1)) if data is Dictionary else 0
		var copy := OLD_SAVE_COPY % version
		if not FileAccess.file_exists(copy):
			DirAccess.copy_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path(copy))
		territory = Territory.new()
		TerritoryGenerator.generate(territory, MAP_SEED, MAP_SIZE)
