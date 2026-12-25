class_name HoverCard
extends PanelContainer
## A small card beside the mouse naming the building under it and what it does: who lives
## there, who works there, what it makes (Economy.describe_piece). Shown on the land view and
## with the Select tool, never while placing or painting (Ibrahim: from above every building
## looks alike, so pointing at one should tell what it is). The piece is outlined by HoverView.
## Pointing at a villager shows who they are (Folk): name, age, what they are, family, home,
## work, and what they are doing right now (VillagerView.activity).

const OFFSET := Vector2(22, 22)
const REFRESH := 0.5  # seconds between updates of the numbers while hovering the same piece

var main
var _title: Label
var _kind: Label
var _body: Label
var _id := 0
var _person := 0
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
	_title.add_theme_font_size_override("font_size", UiTheme.TITLE)
	_title.add_theme_font_override("font", UiTheme.title_font())
	box.add_child(_title)
	_kind = Label.new()
	_kind.add_theme_font_size_override("font_size", UiTheme.SMALL)
	_kind.add_theme_color_override("font_color", UiTheme.MUTED)
	box.add_child(_kind)
	_body = Label.new()
	_body.add_theme_font_size_override("font_size", UiTheme.SMALL)
	_body.add_theme_constant_override("line_spacing", 2)
	box.add_child(_body)
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiTheme.IRON
	sb.border_color = UiTheme.IRON_HOVER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(2, 2)
	add_theme_stylebox_override("panel", sb)


## Whether the card may show at all: not while placing or painting, mid-blend or over the UI.
func _may_show() -> bool:
	var bm = main.build_mode
	if main.rig.planning and bm.tool != bm.Tool.SELECT:
		return false  # placing or painting: the tools show their own preview
	if main.rig.planning != main.rig.is_flat():
		return false  # still blending between the views
	return get_viewport().gui_get_hovered_control() == null  # not over the interface


## The villager under the mouse (people stand on top of buildings, so they come first).
func _hovered_person() -> int:
	if main.rig.planning:
		return 0
	var zoom: float = main.get_viewport().get_canvas_transform().get_scale().x
	var radius := maxf(0.6, 9.0 / maxf(zoom, 0.001))
	return main.villager_view.person_at(main.rig.mouse_world(), radius)


## The piece under the mouse, or 0.
func _hovered_piece() -> int:
	var bm = main.build_mode
	var t: Territory = main.territory
	var id := t.building_at(bm.mouse_cell())
	return id if not t.piece_cells(id).is_empty() else 0


func _process(delta: float) -> void:
	if main == null:
		return
	var ok := _may_show()
	if ok and not main.rig.planning and _on_lord():
		main.hover_view.person = 0
		main.hover_view.piece = 0
		_id = 0
		_person = 0
		_title.text = LordView.TITLE
		_kind.text = "Lord of the manor"
		_kind.visible = true
		_body.text = "\n".join(main.lord_view.describe())
		_body.visible = true
		reset_size()
		visible = true
		_place_card()
		return
	var person := _hovered_person() if ok else 0
	if person != 0 and person == main.ui.person_panel.person:
		person = -1  # already pinned on the left: no card, and no building card under them either
	var id := _hovered_piece() if ok and person == 0 else 0
	person = maxi(person, 0)
	main.hover_view.person = person
	main.hover_view.piece = id if not main.rig.planning else 0  # the planning table outlines it itself
	if id == 0 and person == 0:
		visible = false
		_id = 0
		_person = 0
		return
	_timer -= delta
	if id != _id or person != _person or _timer <= 0.0:
		_id = id
		_person = person
		_timer = REFRESH
		if person != 0:
			_fill_person(person)
		else:
			_fill(id)
	visible = true
	_place_card()


func _on_lord() -> bool:
	var zoom: float = main.get_viewport().get_canvas_transform().get_scale().x
	return main.lord_view != null and main.lord_view.is_at(main.rig.mouse_world(), 9.0 / maxf(zoom, 0.001))


## Beside the mouse, kept on screen.
func _place_card() -> void:
	var screen := get_viewport().get_visible_rect().size
	var at := get_global_mouse_position() + OFFSET
	if at.x + size.x > screen.x - 8:
		at.x = get_global_mouse_position().x - OFFSET.x - size.x
	if at.y + size.y > screen.y - 8:
		at.y = screen.y - 8 - size.y
	global_position = at


func _fill_person(pid: int) -> void:
	var folk: Folk = main.folk
	var p: Dictionary = folk.people.get(pid, {})
	if p.is_empty():
		return
	_title.text = folk.full_name(pid)
	_kind.text = "%s, %s %d" % [folk.role(pid), "aged", int(p.age)]
	_kind.visible = true
	var lines := folk.describe(pid, main.territory)
	var doing: String = main.villager_view.activity(pid)
	if doing != "":
		lines.insert(0, "Now: " + doing)
	_body.text = "\n".join(lines)
	_body.visible = true
	reset_size()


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
