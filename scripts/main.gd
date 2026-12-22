extends Node3D
## Sets up the territory and connects everything.
## Territory = the data. Views only draw it; BuildMode is the only thing that edits it.

const SAVE_PATH := "user://territory.json"
const MAP_SEED := 1066
const MAP_SIZE := 256
const FOG_DENSITY := 0.0003

var territory := Territory.new()
var plan_image: Image
var plan_texture: ImageTexture
var environment: Environment

@onready var rig = $CameraRig
@onready var terrain_view = $TerrainView
@onready var forest_view = $ForestView
@onready var plan_markers = $PlanMarkers
@onready var manor = $Manor
@onready var build_mode = $BuildMode
@onready var ui = $UI


func _ready() -> void:
	TerritoryGenerator.generate(territory, MAP_SEED, MAP_SIZE)
	_load_game()

	# The plans are uploaded to the GPU as a small texture, one pixel per square,
	# so every shader that draws the land can read the exact same plans.
	plan_image = Image.create_from_data(MAP_SIZE, MAP_SIZE, false, Image.FORMAT_R8, territory.plans)
	plan_texture = ImageTexture.create_from_image(plan_image)
	var struct_image := Image.create_from_data(MAP_SIZE, MAP_SIZE, false, Image.FORMAT_R8, territory.structures)
	var struct_texture := ImageTexture.create_from_image(struct_image)

	_setup_world()
	terrain_view.build(territory, plan_texture, struct_texture)
	forest_view.build(territory)
	manor.build(territory)
	plan_markers.setup(territory)
	var start := territory.cell_center(territory.manor_rect.get_center())
	rig.setup(territory, start + Vector3(0, 0, 20))
	rig.mode_changed.connect(_on_mode_changed)
	build_mode.setup(territory, rig, terrain_view.overlay_material)
	territory.plans_changed.connect(_on_plans_changed)
	ui.setup(self)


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


func _process(_delta: float) -> void:
	# One number drives the whole paper look; every shader reads it.
	RenderingServer.global_shader_parameter_set("paper_mix", rig.eased)
	# Fog would wash out the far-away planning camera, so it fades with the paper.
	environment.fog_density = FOG_DENSITY * pow(1.0 - rig.eased, 3.0)
	plan_markers.visible = rig.eased < 0.5


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_command_or_control_pressed() and event.physical_keycode == KEY_S:
			save_game()
			ui.toast("Territory saved")
		elif event.physical_keycode == KEY_TAB or event.physical_keycode == KEY_B:
			toggle_planning()


func toggle_planning() -> void:
	rig.set_planning(not rig.planning)


func _on_mode_changed(planning: bool) -> void:
	if not planning:
		save_game()
	ui.refresh()


func _on_plans_changed() -> void:
	plan_image.set_data(MAP_SIZE, MAP_SIZE, false, Image.FORMAT_R8, territory.plans)
	plan_texture.update(plan_image)
	plan_markers.rebuild()
	ui.refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()


func save_game() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(territory.save_data()))


func _load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if data is Dictionary:
		territory.load_data(data)
