class_name PersonPanel
extends PanelContainer
## Click a villager on the land view to pin who they are on the left (Ibrahim: hovering is
## fine, but people walk away from the mouse, so a click should keep the information fixed).
## The panel keeps updating (what they are doing now), the gold ring stays on them, and
## Follow makes the camera walk with them until the view is moved by hand.
## Click another villager to switch, click open ground or press Esc to close.
## A small tag above the villager on the map says what they are doing right now (Ibrahim 25 Dec:
## "see what my selected villager is doing at that moment"), also when they are indoors.

const REFRESH := 0.25

var main
var person := 0
var following := false
var _title: Label
var _kind: Label
var _body: Label
var _follow: Button
var _timer := 0.0
var _tag: PanelContainer  # floats above the villager on the map
var _tag_label: Label


func setup(m) -> void:
	main = m
	visible = false
	var box := VBoxContainer.new()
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
	_body.custom_minimum_size = Vector2(380, 0)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD
	_body.add_theme_constant_override("line_spacing", 4)
	box.add_child(_body)
	var row := HBoxContainer.new()
	_follow = _button("Follow (F)", func(): set_following(not following))
	_follow.toggle_mode = true
	row.add_child(_follow)
	row.add_child(_button("Close (Esc)", close))
	box.add_child(row)
	_tag = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = UiTheme.IRON
	style.border_color = UiTheme.IRON_HOVER
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	_tag.add_theme_stylebox_override("panel", style)
	_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag_label = Label.new()
	_tag_label.add_theme_font_size_override("font_size", UiTheme.SMALL)
	_tag_label.add_theme_color_override("font_color", UiTheme.LIMEWASH)
	_tag.add_child(_tag_label)
	_tag.visible = false
	add_child.call_deferred(_tag)
	_tag.top_level = true  # placed in screen space, not inside the panel
	main.rig.panned.connect(func(): set_following(false))
	main.rig.mode_changed.connect(func(planning): if planning: close())


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	return b


func open(pid: int) -> void:
	person = pid
	visible = true
	_timer = 0.0
	_fill()


func close() -> void:
	person = 0
	visible = false
	_tag.visible = false
	set_following(false)


func set_following(on: bool) -> void:
	following = on and person != 0
	_follow.set_pressed_no_signal(following)


func _unhandled_input(event: InputEvent) -> void:
	if main == null or main.rig.planning:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var zoom: float = main.get_viewport().get_canvas_transform().get_scale().x
		var pid: int = main.villager_view.person_at(main.rig.mouse_world(), maxf(0.6, 9.0 / maxf(zoom, 0.001)))
		if pid != 0:
			main.build_mode.select(0)
			open(pid)
			get_viewport().set_input_as_handled()
		else:
			if visible:
				close()
			# A building on the land: its panel (workers can be set there; Ibrahim 25 Dec).
			var c: Vector2i = main.build_mode.mouse_cell()
			var id: int = main.territory.building_at(c) if main.territory.in_bounds(c) else 0
			if id != 0 and main.territory.plans[main.territory.cell_index(c)] == Territory.Plan.BUILDING:
				main.build_mode.select(id)
				get_viewport().set_input_as_handled()
			elif main.build_mode.selected != 0:
				main.build_mode.select(0)
	elif visible and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_F:
			set_following(not following)
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if main == null:
		return
	main.hover_view.pinned = person
	if person == 0:
		return
	if not main.folk.people.has(person):
		main.ui.toast("%s is no longer in the village" % _title.text)
		close()
		return
	if following:
		var at = main.villager_view.position_of(person)
		if at != null:
			main.rig.target = at
	_timer -= delta
	if _timer <= 0.0:
		_timer = REFRESH
		_fill()
	_place_tag()


## Keeps the tag just above the villager's head on screen.
func _place_tag() -> void:
	var at = main.villager_view.position_of(person)
	if at == null or main.rig.planning:
		_tag.visible = false
		return
	var screen: Vector2 = main.get_viewport().get_canvas_transform() * at
	_tag.visible = true
	_tag.reset_size()
	_tag.position = screen - Vector2(_tag.size.x / 2.0, _tag.size.y + 22.0)


func _fill() -> void:
	var folk: Folk = main.folk
	var p: Dictionary = folk.people.get(person, {})
	if p.is_empty():
		return
	_title.text = folk.full_name(person)
	_kind.text = "%s, aged %d" % [folk.role(person), int(p.age)]
	var lines := folk.describe(person, main.territory)
	var doing: String = main.villager_view.activity(person)
	lines.insert(0, "Now: " + (doing if doing != "" else "out of sight"))
	_tag_label.text = "%s: %s" % [p.first, doing if doing != "" else "out of sight"]
	_body.text = "\n".join(lines)
	reset_size()
