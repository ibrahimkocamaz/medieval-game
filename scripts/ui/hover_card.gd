class_name HoverCard
extends PanelContainer
## A small card beside the mouse naming the building under it and what it does: who lives
## there, who works there, what it makes (Economy.describe_piece). Shown on the land view and
## with the Select tool, never while placing or painting (Ibrahim: from above every building
## looks alike, so pointing at one should tell what it is). The piece is outlined by HoverView.

const OFFSET := Vector2(22, 22)
const REFRESH := 0.5  # seconds between updates of the numbers while hovering the same piece

var main
var _title: Label
var _kind: Label
var _body: Label
var _id := 0
var _timer := 0.0


func setup(m) -> void:
	main = m
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	add_child(box)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 20)
	box.add_child(_title)
	_kind = Label.new()
	_kind.add_theme_font_size_override("font_size", 13)
	_kind.add_theme_color_override("font_color", Color(0.45, 0.34, 0.22))
	box.add_child(_kind)
	_body = Label.new()
	_body.add_theme_font_size_override("font_size", 15)
	_body.add_theme_constant_override("line_spacing", 2)
	box.add_child(_body)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.91, 0.82, 0.96)
	sb.border_color = Color(0.35, 0.27, 0.2)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(2, 2)
	add_theme_stylebox_override("panel", sb)


## The piece under the mouse, or 0 when the card shouldn't show.
func _hovered_piece() -> int:
	var bm = main.build_mode
	if main.rig.planning and bm.tool != bm.Tool.SELECT:
		return 0  # placing or painting: the tools show their own preview
	if main.rig.planning != main.rig.is_flat():
		return 0  # still blending between the views
	var over := get_viewport().gui_get_hovered_control()
	if over != null:
		return 0  # the mouse is over the interface
	var t: Territory = main.territory
	var id := t.building_at(bm.mouse_cell())
	return id if not t.piece_cells(id).is_empty() else 0


func _process(delta: float) -> void:
	if main == null:
		return
	var id := _hovered_piece()
	main.hover_view.piece = id if not main.rig.planning else 0  # the planning table outlines it itself
	if id == 0:
		visible = false
		_id = 0
		return
	_timer -= delta
	if id != _id or _timer <= 0.0:
		_id = id
		_timer = REFRESH
		_fill(id)
	visible = true
	# Beside the mouse, kept on screen.
	var screen := get_viewport().get_visible_rect().size
	var at := get_global_mouse_position() + OFFSET
	if at.x + size.x > screen.x - 8:
		at.x = get_global_mouse_position().x - OFFSET.x - size.x
	if at.y + size.y > screen.y - 8:
		at.y = screen.y - 8 - size.y
	global_position = at


func _fill(id: int) -> void:
	var t: Territory = main.territory
	_title.text = t.piece_name(id)
	var key := t.preset_of(id)
	var kind := ""
	for c in Blueprints.CATEGORIES:
		if key in Blueprints.CATEGORIES[c]:
			kind = c
	if kind == "":
		kind = Territory.PLAN_NAMES.get(t.plans[t.cell_index(t.piece_cells(id)[0])], "")
	_kind.text = kind
	_kind.visible = kind != ""
	var lines := PackedStringArray()
	for line in main.economy.describe_piece(id):
		if line.begins_with("Cost") or line == "Built":
			continue  # the card is about what it is and does; costs are in the details panel
		lines.append(line)
	_body.text = "\n".join(lines)
	_body.visible = not lines.is_empty()
	reset_size()
