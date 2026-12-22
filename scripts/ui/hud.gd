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
var _toast_time := 0.0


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
	var names := ["1  Wall", "2  Road", "3  Field", "4  Erase"]
	for t in 4:
		var b := Button.new()
		b.text = names[t]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(92, 36)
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

	toast_label = Label.new()
	toast_label.add_theme_font_size_override("font_size", 20)
	toast_label.add_theme_color_override("font_outline_color", PARCHMENT)
	toast_label.add_theme_constant_override("outline_size", 8)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(toast_label)
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 70)

	main.build_mode.tool_changed.connect(func(_t): refresh())
	main.build_mode.brush_changed.connect(func(_s): refresh())
	main.build_mode.message.connect(toast)
	refresh()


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
	lines.append("Plans (not built yet)")
	lines.append("  Walls:  %d squares  (%d m long)" % [counts[Territory.Plan.WALL], counts[Territory.Plan.WALL] * cs])
	lines.append("  Roads:  %d squares  (%d m)" % [counts[Territory.Plan.ROAD], counts[Territory.Plan.ROAD] * cs])
	lines.append("  Fields: %d squares  (%.2f ha)" % [counts[Territory.Plan.FIELD], counts[Territory.Plan.FIELD] * cs * cs / 10000.0])
	lines.append("")
	if planning:
		lines.append("Left drag: draw    Right drag: erase")
		lines.append("Shift + drag: straight line")
		lines.append("Middle drag / WASD: move map    Scroll, pinch or - +: zoom")
		lines.append("[ ]: brush size    Ctrl+Z: undo")
	else:
		lines.append("WASD: move    Q/E or right drag: rotate")
		lines.append("Scroll, pinch or - +: zoom    R/F: tilt")
	lines.append("Tab: %s" % ("back to the land" if planning else "open the planning table"))
	info.text = "\n".join(lines)
	mode_button.text = "Leave planning table  (Tab)" if planning else "Planning table  (Tab)"
	mode_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	toolbar.visible = planning
	var bm = main.build_mode
	tool_buttons[bm.tool].button_pressed = true
	brush_label.text = "Brush %d" % bm.brush


func _process(delta: float) -> void:
	if main == null:
		return
	_toast_time = maxf(0.0, _toast_time - delta)
	toast_label.modulate.a = clampf(_toast_time * 2.0, 0.0, 1.0)
	if toolbar.visible:
		var bm = main.build_mode
		var tip := "Field: drag a rectangle" if bm.tool == bm.Tool.FIELD else "Hold Shift for a straight line"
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
	return theme
