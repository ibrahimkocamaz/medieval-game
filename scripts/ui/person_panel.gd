class_name PersonPanel
extends PanelContainer
## Click a villager on the land view to pin who they are on the left (Ibrahim: hovering is
## fine, but people walk away from the mouse, so a click should keep the information fixed).
## The panel keeps updating (what they are doing now), the gold ring stays on them, and
## Follow makes the camera walk with them until the view is moved by hand.
## Click another villager to switch, click open ground or press Esc to close.

const REFRESH := 0.25

var main
var person := 0
var following := false
var _title: Label
var _kind: Label
var _body: Label
var _follow: Button
var _timer := 0.0


func setup(m) -> void:
	main = m
	visible = false
	var box := VBoxContainer.new()
	add_child(box)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 22)
	box.add_child(_title)
	_kind = Label.new()
	_kind.add_theme_font_size_override("font_size", 14)
	_kind.add_theme_color_override("font_color", Color(0.45, 0.34, 0.22))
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
			open(pid)
			get_viewport().set_input_as_handled()
		elif visible:
			close()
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
	_body.text = "\n".join(lines)
	reset_size()
