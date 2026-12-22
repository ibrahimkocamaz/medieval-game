extends CanvasLayer
## On-screen interface: territory info, the planning toolbar, and the paper grain overlay.

const GrainShader := preload("res://shaders/paper_grain.gdshader")
const INK := Color(0.2, 0.15, 0.1)
const PARCHMENT := Color(0.95, 0.91, 0.82, 0.94)

var main
var info: Label
var hint: Label
var mode_button: Button
var toolbar: PanelContainer
var tool_buttons := {}
var brush_label: Label
var toast_label: Label
var type_panel: PanelContainer
var type_buttons: Array[Button] = []
var _type_building := 0  # building whose type is being chosen
var date_label: Label
var stores_label: Label
var people_label: Label
var speed_buttons: Array[Button] = []
var orders_box: VBoxContainer
var orders_scroll: ScrollContainer
var orders_empty: Label
var _order_rows: Array[Dictionary] = []  # {id, bar, status}
var _toast_time := 0.0
var _slow_timer := 0.0


func setup(m) -> void:
	main = m
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	add_child(root)

	var grain := ColorRect.new()
	grain.set_anchors_preset(Control.PRESET_FULL_RECT)
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grain_mat := ShaderMaterial.new()
	grain_mat.shader = GrainShader
	grain.material = grain_mat
	root.add_child(grain)

	var info_panel := PanelContainer.new()
	info_panel.position = Vector2(16, 16)
	info = Label.new()
	info_panel.add_child(info)
	root.add_child(info_panel)

	# Clock and speed, top centre.
	var time_panel := PanelContainer.new()
	var time_box := VBoxContainer.new()
	var time_row := HBoxContainer.new()
	time_row.add_theme_constant_override("separation", 6)
	date_label = Label.new()
	date_label.custom_minimum_size = Vector2(230, 0)
	date_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	time_row.add_child(date_label)
	var speed_group := ButtonGroup.new()
	var speed_names := ["Pause", "1x", "3x", "10x"]
	for k in speed_names.size():
		var b := _small_button(speed_names[k], main.set_speed.bind(k))
		b.toggle_mode = true
		b.button_group = speed_group
		b.custom_minimum_size = Vector2(52, 32)
		time_row.add_child(b)
		speed_buttons.append(b)
	time_box.add_child(time_row)
	people_label = Label.new()
	people_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	time_box.add_child(people_label)
	var army_row := HBoxContainer.new()
	army_row.alignment = BoxContainer.ALIGNMENT_CENTER
	army_row.add_theme_constant_override("separation", 6)
	stores_label = Label.new()
	army_row.add_child(stores_label)
	army_row.add_child(VSeparator.new())
	var army_label := Label.new()
	army_label.text = "Soldiers"
	army_row.add_child(army_label)
	army_row.add_child(_small_button("-", func(): main.estate.set_soldiers(main.estate.soldiers - 1)))
	army_row.add_child(_small_button("+", func(): main.estate.set_soldiers(main.estate.soldiers + 1)))
	time_box.add_child(army_row)
	time_panel.add_child(time_box)
	root.add_child(time_panel)
	time_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 16)

	# Orders list, right side: workers build the top order first.
	var orders_panel := PanelContainer.new()
	var orders_col := VBoxContainer.new()
	var title := Label.new()
	title.text = "ORDERS  (top is built first)"
	orders_col.add_child(title)
	var instant := CheckButton.new()
	instant.text = "Build instantly (testing)"
	instant.focus_mode = Control.FOCUS_NONE
	instant.button_pressed = main.construction.instant
	instant.toggled.connect(main.set_instant_build)
	orders_col.add_child(instant)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(420, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	orders_scroll = scroll
	orders_box = VBoxContainer.new()
	orders_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(orders_box)
	orders_col.add_child(scroll)
	orders_empty = Label.new()
	orders_empty.text = "No orders yet.\nOpen the planning table (Tab)\nand draw what you want built."
	orders_empty.add_theme_font_size_override("font_size", 13)
	orders_col.add_child(orders_empty)
	orders_panel.add_child(orders_col)
	root.add_child(orders_panel)
	orders_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	orders_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN  # widen to the left, never off-screen
	orders_panel.offset_top += 52

	mode_button = Button.new()
	mode_button.focus_mode = Control.FOCUS_NONE
	mode_button.pressed.connect(main.toggle_planning)
	root.add_child(mode_button)
	mode_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)

	toolbar = PanelContainer.new()
	var column := VBoxContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	var names := ["1 Wall", "2 Gate", "3 Tower", "4 Building", "5 Road", "6 Field", "7 Erase", "8 Demolish"]
	for t in names.size():
		var b := Button.new()
		b.text = names[t]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(78, 36)
		b.pressed.connect(main.build_mode.set_tool.bind(t))
		row.add_child(b)
		tool_buttons[t] = b
	row.add_child(VSeparator.new())
	var minus := _small_button("-", func(): main.build_mode.set_brush(main.build_mode.brush - 1))
	row.add_child(minus)
	brush_label = Label.new()
	brush_label.custom_minimum_size = Vector2(80, 0)
	brush_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brush_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(brush_label)
	row.add_child(_small_button("+", func(): main.build_mode.set_brush(main.build_mode.brush + 1)))
	row.add_child(VSeparator.new())
	row.add_child(_small_button("Undo", main.build_mode.undo))
	column.add_child(row)
	hint = Label.new()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 13)
	column.add_child(hint)
	toolbar.add_child(column)
	root.add_child(toolbar)
	toolbar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 16)

	# "What is this building?" - shown after drawing a building, or clicking one.
	type_panel = PanelContainer.new()
	var type_col := VBoxContainer.new()
	var question := Label.new()
	question.text = "What is this building?"
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	type_col.add_child(question)
	var type_row := HBoxContainer.new()
	type_row.add_theme_constant_override("separation", 6)
	var type_group := ButtonGroup.new()
	for k in Territory.BUILDING_TYPES.size():
		var b := _small_button(Territory.BUILDING_TYPES[k], _on_type_chosen.bind(k))
		b.toggle_mode = true
		b.button_group = type_group
		b.custom_minimum_size = Vector2(96, 36)
		type_row.add_child(b)
		type_buttons.append(b)
	type_col.add_child(type_row)
	type_panel.add_child(type_col)
	type_panel.visible = false
	root.add_child(type_panel)
	type_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 130)
	main.build_mode.choose_building_type.connect(_ask_building_type)

	toast_label = Label.new()
	toast_label.add_theme_font_size_override("font_size", 20)
	toast_label.add_theme_color_override("font_outline_color", PARCHMENT)
	toast_label.add_theme_constant_override("outline_size", 8)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(toast_label)
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 170)

	main.build_mode.tool_changed.connect(func(_t): refresh())
	main.build_mode.brush_changed.connect(func(_s): refresh())
	main.build_mode.message.connect(toast)
	main.territory.projects_changed.connect(_rebuild_orders)
	_rebuild_orders()
	refresh()


func _ask_building_type(id: int) -> void:
	_type_building = id
	type_buttons[main.territory.buildings[id].type].button_pressed = true
	type_panel.visible = true


func _on_type_chosen(type: int) -> void:
	main.territory.set_building_type(_type_building, type)
	type_panel.visible = false


func _small_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(36, 36)
	b.pressed.connect(action)
	return b


func toast(text: String) -> void:
	toast_label.text = text
	_toast_time = 1.8


func refresh() -> void:
	if main == null:
		return
	var t: Territory = main.territory
	var planning: bool = main.rig.planning
	var counts := t.count_plans()
	var cs := Territory.CELL_SIZE
	var lines := PackedStringArray()
	lines.append("YOUR TERRITORY   %d m x %d m" % [t.world_size(), t.world_size()])
	lines.append("Planning table" if planning else "Looking over your land")
	lines.append("")
	lines.append("Squares            planned    built")
	for plan in Territory.BUILT_PLANS:
		var n: Vector2i = counts[plan]
		lines.append("  %-16s %7d %8d" % [Territory.PLAN_NAMES[plan], n.x, n.y])
	var walls_built: int = counts[Territory.Plan.WALL].y
	lines.append("  (wall built: %d m)" % [walls_built * cs])
	lines.append("")
	if planning:
		lines.append("Left drag: draw    Right drag: erase")
		lines.append("Shift + drag: straight line")
		lines.append("Middle drag / WASD: move map    Scroll, pinch or - +: zoom")
		lines.append("[ ]: brush size    Ctrl+Z: undo")
	else:
		lines.append("WASD: move    Q/E or right drag: rotate")
		lines.append("Scroll, pinch or - +: zoom    R/F: tilt")
	lines.append("Space: pause / resume")
	lines.append("Tab: %s" % ("back to the land" if planning else "open the planning table"))
	info.text = "\n".join(lines)
	mode_button.text = "Leave planning table  (Tab)" if planning else "Planning table  (Tab)"
	mode_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	toolbar.visible = planning
	if not planning:
		type_panel.visible = false
	var bm = main.build_mode
	tool_buttons[bm.tool].button_pressed = true
	brush_label.text = "Brush %d" % bm.brush
	speed_buttons[main.estate.speed_index].button_pressed = true


func _rebuild_orders() -> void:
	main.highlight_project(0)  # rows are rebuilt, so nothing stays hovered
	for child in orders_box.get_children():
		child.queue_free()
	_order_rows.clear()
	var t: Territory = main.territory
	for k in t.projects.size():
		var p: Dictionary = t.projects[k]
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.mouse_entered.connect(main.highlight_project.bind(p.id))
		row.mouse_exited.connect(main.highlight_project.bind(0))
		var name_label := Label.new()
		name_label.text = "%d. %s" % [k + 1, p.name]
		name_label.custom_minimum_size = Vector2(92, 0)
		row.add_child(name_label)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 0)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(120, 12)
		bar.show_percentage = false
		bar.max_value = 1.0
		col.add_child(bar)
		var status := Label.new()
		status.add_theme_font_size_override("font_size", 12)
		col.add_child(status)
		row.add_child(col)
		row.add_child(_small_button("Up", main.territory.move_project.bind(p.id, -1)))
		row.add_child(_small_button("Down", main.territory.move_project.bind(p.id, 1)))
		row.add_child(_small_button("X", main.territory.cancel_project.bind(p.id)))
		orders_box.add_child(row)
		_order_rows.append({"project": p, "bar": bar, "status": status})
	orders_empty.visible = t.projects.is_empty()
	orders_scroll.custom_minimum_size.y = mini(t.projects.size() * 46, 420)
	_update_orders()


func _update_orders() -> void:
	var t: Territory = main.territory
	for r in _order_rows:
		var p: Dictionary = r.project
		var s := t.project_stats(p)
		r.bar.value = t.project_progress(p)
		var status: String = p.status if p.status != "" else "Waiting"
		if p.workers > 0:
			status += " (%d builders)" % p.workers
		r.status.text = "%s   %d of %d squares" % [status, s.y, s.x]
		r.status.add_theme_color_override("font_color", Color(0.6, 0.15, 0.1) if status.begins_with("Needs") else INK)


func _process(delta: float) -> void:
	if main == null:
		return
	var e: Estate = main.estate
	date_label.text = e.date_text()
	_slow_timer -= delta
	if _slow_timer <= 0.0:
		_slow_timer = 0.25
		var other: int = main.construction.spare_builders
		var building: int = e.builders() - other
		people_label.text = "People %d  -  adults %d:  farming %d,  soldiers %d,  building %d%s" % [
				e.population, e.adults(), e.farmers(), e.soldiers, building,
				(",  other work %d" % other) if other > 0 else ""]
		stores_label.text = "Stone %d     Timber %d" % [e.stock.stone, e.stock.timber]
		_update_orders()
	_toast_time = maxf(0.0, _toast_time - delta)
	toast_label.modulate.a = clampf(_toast_time * 2.0, 0.0, 1.0)
	if toolbar.visible:
		var bm = main.build_mode
		var tip := "Hold Shift for a straight line"
		if bm.tool == bm.Tool.FIELD:
			tip = "Field: drag a rectangle"
		elif bm.tool == bm.Tool.GATE:
			tip = "Paint across a wall; 2-3 squares wide makes a good gate"
		elif bm.tool == bm.Tool.TOWER:
			tip = "Against a wall it is half-round, on its own round. 2x2 or 3x3 works well"
		elif bm.tool == bm.Tool.BUILDING:
			tip = "Drag its shape, then choose the type. Drag from a building to extend it; click one to change it"
		elif bm.tool == bm.Tool.DEMOLISH:
			tip = "Paint over built things; workers tear them down (half the stone comes back)"
		elif bm.tool == bm.Tool.ERASE:
			tip = "Erase removes plans that are not built yet"
		hint.text = "%s     %s" % [bm.hover_info, tip]


func _make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 15
	var panel := StyleBoxFlat.new()
	panel.bg_color = PARCHMENT
	panel.border_color = Color(0.35, 0.27, 0.2)
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(6)
	panel.set_content_margin_all(12)
	theme.set_stylebox("panel", "PanelContainer", panel)
	theme.set_color("font_color", "Label", INK)

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.89, 0.84, 0.72)
	normal.border_color = Color(0.45, 0.36, 0.26)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(4)
	normal.set_content_margin_all(8)
	var hover := normal.duplicate()
	hover.bg_color = Color(0.96, 0.92, 0.8)
	var pressed := normal.duplicate()
	pressed.bg_color = Color(0.4, 0.28, 0.18)
	pressed.border_color = Color(0.25, 0.17, 0.1)
	theme.set_stylebox("normal", "Button", normal)
	theme.set_stylebox("hover", "Button", hover)
	theme.set_stylebox("pressed", "Button", pressed)
	theme.set_stylebox("hover_pressed", "Button", pressed)
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_color("font_color", "Button", INK)
	theme.set_color("font_hover_color", "Button", INK)
	theme.set_color("font_pressed_color", "Button", Color(0.97, 0.93, 0.84))
	theme.set_color("font_hover_pressed_color", "Button", Color(0.97, 0.93, 0.84))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(state, "CheckButton", INK)
	for box in ["normal", "hover", "pressed", "hover_pressed"]:
		theme.set_stylebox(box, "CheckButton", StyleBoxEmpty.new())
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.82, 0.76, 0.64)
	bar_bg.set_corner_radius_all(3)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color(0.45, 0.32, 0.2)
	bar_fill.set_corner_radius_all(3)
	theme.set_stylebox("background", "ProgressBar", bar_bg)
	theme.set_stylebox("fill", "ProgressBar", bar_fill)
	return theme
