class_name BuildingPanel
extends PanelContainer
## The panel for the selected building (Ibrahim's UI kit, docs/UI_GUIDELINES.md section 5), above the
## view switch. Every building uses the same layout, top to bottom:
##   1 icon, name, close        2 FAMILY SLOTS: a Wheat tile with the family icon per family working here,
##   a dashed tile with + per empty place (click + to add a family, click a family to send it away);
##   and "- 2 / 3 +" buttons under them (Ibrahim 25 Dec, as the old panel had); > 6 places: only "- 7 / 10 +"     3 output: goods icon + one big number "+20 per month"
##   4 storage: a bar and "32 / 50"       5 pause, demolish (asks again first)
## Houses show one tile per living space (Wheat = a family lives there). Everything else the old panel
## said is in the title's tooltip ("short info, dont write a book"). It reads game data and calls
## Economy / BuildMode; it never changes rules itself.

const MAX_TILES := 6
const TILE := 80.0 * UiTheme.S
const TILE_ICON := 42.0 * UiTheme.S
const GAP := 12.0 * UiTheme.S

var main: Node
var piece_id := 0
var _icon: TextureRect
var _title: Label
var _status: Label
var _slots: GridContainer
var _count_row: HBoxContainer
var _count: Label
var _minus: Button
var _plus: Button
var _out_row: HBoxContainer
var _out_icon: TextureRect
var _out_text: Label
var _store_row: VBoxContainer
var _store_bar: ProgressBar
var _store_text: Label
var _actions: HBoxContainer
var _pause: Button
var _demolish: Button
var _demolish_armed := 0.0  # seconds left to click demolish again
var _shown := Vector3i(-1, -1, -1)  # tiles drawn: filled, places, house


## One family place: Wheat with the family icon when filled, dashed with + when empty.
class Tile extends Button:
	var filled := false
	var addable := true

	func _init() -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(BuildingPanel.TILE, BuildingPanel.TILE)
		var none := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, none)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var hover := is_hovered() and (filled or addable)
		var s := BuildingPanel.TILE_ICON
		var icon_rect := Rect2((size - Vector2(s, s)) / 2.0, Vector2(s, s))
		if filled:
			var sb := UiTheme.box(UiTheme.WHEAT.lightened(0.12) if hover else UiTheme.WHEAT, UiTheme.RADIUS, 0)
			draw_style_box(sb, r)
			draw_texture_rect(UiTheme.icon("family"), icon_rect, false, UiTheme.IRON)
		else:
			if hover:
				draw_style_box(UiTheme.box(UiTheme.IRON_LIGHT, UiTheme.RADIUS, 0), r)
			var c := UiTheme.MUTED if addable else UiTheme.IRON_HOVER
			var d := r.grow(-1.5)
			var w := 2.0 * UiTheme.S
			var dash := 8.0 * UiTheme.S
			draw_dashed_line(d.position, Vector2(d.end.x, d.position.y), c, w, dash)
			draw_dashed_line(Vector2(d.end.x, d.position.y), d.end, c, w, dash)
			draw_dashed_line(d.end, Vector2(d.position.x, d.end.y), c, w, dash)
			draw_dashed_line(Vector2(d.position.x, d.end.y), d.position, c, w, dash)
			if addable:
				var p := s * 0.6
				draw_texture_rect(UiTheme.icon("plus"), Rect2((size - Vector2(p, p)) / 2.0, Vector2(p, p)), false,
						UiTheme.LIMEWASH if hover else UiTheme.MUTED)


func _init(main_node: Node) -> void:
	main = main_node
	add_theme_stylebox_override("panel", UiTheme.box(UiTheme.IRON))
	custom_minimum_size = Vector2(UiTheme.PANEL_W, 0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", int(UiTheme.ROW_GAP))
	add_child(col)
	# 1 Icon, name, close.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", int(8 * UiTheme.S))
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.custom_minimum_size = Vector2(UiTheme.ICON, UiTheme.ICON)
	_icon.mouse_filter = Control.MOUSE_FILTER_PASS
	head.add_child(_icon)
	_title = Label.new()
	_title.add_theme_font_override("font", UiTheme.title_font())
	_title.add_theme_font_size_override("font_size", UiTheme.TITLE)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	_title.mouse_filter = Control.MOUSE_FILTER_PASS
	head.add_child(_title)
	head.add_child(UiTheme.icon_button("x", "Close (Esc)", func(): main.build_mode.select(0), UiTheme.BUTTON * 0.8))
	col.add_child(head)
	_head = head
	_status = Label.new()
	_status.add_theme_color_override("font_color", UiTheme.MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	col.add_child(_status)
	# 2 Family slots.
	_slots = GridContainer.new()
	_slots.columns = 3
	_slots.add_theme_constant_override("h_separation", int(GAP))
	_slots.add_theme_constant_override("v_separation", int(GAP))
	col.add_child(_slots)
	_count_row = HBoxContainer.new()
	_count_row.add_theme_constant_override("separation", int(10 * UiTheme.S))
	var fam := TextureRect.new()
	fam.texture = UiTheme.icon("family")
	fam.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fam.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fam.custom_minimum_size = Vector2(UiTheme.ICON, UiTheme.ICON)
	fam.modulate = UiTheme.WHEAT
	_count_row.add_child(fam)
	var minus := UiTheme.icon_button("minus", "One family fewer (Shift: 5)", _step.bind(-1))
	_count_row.add_child(minus)
	_minus = minus
	_count = Label.new()
	_count.add_theme_font_override("font", UiTheme.big_font())
	_count.add_theme_font_size_override("font_size", UiTheme.BIG)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.custom_minimum_size = Vector2(110 * UiTheme.S, 0)
	_count_row.add_child(_count)
	_plus = UiTheme.icon_button("plus", "One family more (Shift: 5)", _step.bind(1))
	_count_row.add_child(_plus)
	col.add_child(_count_row)
	# 3 Output.
	_out_row = HBoxContainer.new()
	_out_row.add_theme_constant_override("separation", int(10 * UiTheme.S))
	_out_row.mouse_filter = Control.MOUSE_FILTER_STOP
	_out_icon = TextureRect.new()
	_out_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_out_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_out_icon.custom_minimum_size = Vector2(UiTheme.ICON, UiTheme.ICON) * 1.2
	_out_icon.mouse_filter = Control.MOUSE_FILTER_PASS
	_out_row.add_child(_out_icon)
	_out_text = Label.new()
	_out_text.add_theme_font_override("font", UiTheme.big_font())
	_out_text.add_theme_font_size_override("font_size", UiTheme.BIG)
	_out_text.mouse_filter = Control.MOUSE_FILTER_PASS
	_out_row.add_child(_out_text)
	col.add_child(_out_row)
	# 4 Storage.
	_store_row = VBoxContainer.new()
	_store_row.add_theme_constant_override("separation", int(4 * UiTheme.S))
	_store_row.mouse_filter = Control.MOUSE_FILTER_STOP
	_store_bar = ProgressBar.new()
	_store_bar.show_percentage = false
	_store_bar.custom_minimum_size = Vector2(0, 10 * UiTheme.S)
	_store_bar.add_theme_stylebox_override("background", UiTheme.box(UiTheme.IRON_HOVER, 4, 0))
	_store_bar.add_theme_stylebox_override("fill", UiTheme.box(UiTheme.WHEAT, 4, 0))
	_store_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_store_row.add_child(_store_bar)
	_store_text = Label.new()
	_store_text.mouse_filter = Control.MOUSE_FILTER_PASS
	_store_row.add_child(_store_text)
	col.add_child(_store_row)
	# 5 Pause, demolish.
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", int(8 * UiTheme.S))
	_pause = UiTheme.icon_button("pause", "Pause\nIts families become free until you start it again.", _toggle_pause)
	_actions.add_child(_pause)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_actions.add_child(spacer)
	_demolish = UiTheme.icon_button("demolish", "Demolish\nClick, then click again to confirm.", _on_demolish)
	_actions.add_child(_demolish)
	col.add_child(_actions)
	visible = false

var _head: HBoxContainer


func _process(delta: float) -> void:
	if _demolish_armed > 0.0:
		_demolish_armed -= delta
		if _demolish_armed <= 0.0:
			_disarm()


## Shows this piece (0 hides the panel) and fills everything from the game data.
func show_piece(id: int) -> void:
	if id != piece_id:
		_disarm()
		_shown = Vector3i(-1, -1, -1)
	piece_id = id
	var t: Territory = main.territory
	visible = id != 0 and not t.piece_cells(id).is_empty()
	if not visible:
		return
	refresh()


func refresh() -> void:
	if not visible or piece_id == 0:
		return
	var t: Territory = main.territory
	var eco: Economy = main.economy
	var key := t.preset_of(piece_id)
	var piece: Dictionary = Blueprints.CATALOG.get(key, {})
	_title.text = t.piece_name(piece_id)
	# Long names get a smaller title so they fit on the one line.
	var room := UiTheme.PANEL_W - 2.0 * UiTheme.PAD - UiTheme.ICON - UiTheme.BUTTON * 0.8 - 20.0 * UiTheme.S
	var fs := UiTheme.TITLE
	while fs > UiTheme.TEXT and UiTheme.title_font().get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		fs -= 1
	_title.add_theme_font_size_override("font_size", fs)
	_icon.texture = UiTheme.icon(_icon_for(key, piece))
	var lines := eco.describe_piece(piece_id)
	_head.tooltip_text = "\n".join(lines)
	var w := eco.workplace_of(piece_id)
	var built := t.is_piece_built(piece_id)
	# Status: one short line, only when there is something to know.
	_status.text = _status_line(lines, w, built)
	_status.visible = _status.text != ""
	# Family places (workplaces) or living spaces (houses).
	var spaces := Families.living_spaces(key)
	if not w.is_empty():
		var places: int = w.get("places", w.slots)
		_fill_slots(w.get("workers", 0), places, false, w.get("paused", false))
	elif spaces > 0 and built:
		var living: int = eco.residents.get(piece_id, 0) / Families.PEOPLE_PER_FAMILY
		_fill_slots(living, spaces, true, false)
	else:
		_slots.visible = false
		_count_row.visible = false
	# Output.
	var out := eco.output_per_month(piece_id)
	_out_row.visible = not out.is_empty()
	if _out_row.visible:
		var good: String = out[0]
		_out_icon.texture = UiTheme.icon(_good_icon(good))
		var n: float = out[1]
		_out_text.text = "+%d per month" % roundi(n) if n >= 0.5 else "+0 per month"
		_out_text.add_theme_color_override("font_color", UiTheme.LIMEWASH if n >= 0.5 else UiTheme.MUTED)
		_out_row.tooltip_text = "%s made here per month (%d days)" % [Catalog.good_name(good), Estate.DAYS_PER_MONTH]
	# Storage.
	var st := eco.storage_of_piece(piece_id)
	_store_row.visible = not st.is_empty() and built
	if _store_row.visible:
		_store_bar.max_value = maxf(st[1], 1.0)
		_store_bar.value = st[0]
		_store_text.text = "%d / %d" % [st[0], st[1]]
		_store_row.tooltip_text = "Waiting to be carried to the stores" if piece.get("storage", {}).is_empty() else "Goods held here (its share of the stock)"
	# Actions.
	_pause.visible = not w.is_empty()
	if _pause.visible:
		var paused: bool = w.get("paused", false)
		_pause.icon = UiTheme.icon("play" if paused else "pause")
		_pause.tooltip_text = "Start work again" if paused else "Pause\nIts families become free until you start it again."
	_demolish.visible = not piece.get("camp", false)
	_fit.call_deferred()


## Shrinks or grows to the content, keeping the bottom-right corner where it is (set by the HUD's anchors),
## at the end of this frame, before anything is drawn: no frame at the wrong size.
func _fit() -> void:
	var m := get_combined_minimum_size()
	offset_left = offset_right - m.x
	offset_top = offset_bottom - m.y


func _fill_slots(filled: int, places: int, house: bool, paused: bool) -> void:
	var tiles := places <= MAX_TILES
	_slots.visible = tiles
	# - n / places + under the tiles on every workplace (Ibrahim 25 Dec: "show plus or minus as we did in the old
	# version"); houses have nothing to add.
	_count_row.visible = not house
	_count.text = "%d / %d" % [filled, places]
	for b in [_minus, _plus]:
		b.disabled = paused
	if not tiles:
		return
	var want := Vector3i(filled, places, 1 if house else (2 if paused else 0))
	if want == _shown:
		return
	_shown = want
	# Reuse the tiles (rebuilding them made the panel grow for a frame, then shrink: Ibrahim "so jumpy").
	while _slots.get_child_count() > places:
		var old := _slots.get_child(_slots.get_child_count() - 1)
		_slots.remove_child(old)
		old.queue_free()
	while _slots.get_child_count() < places:
		var tile := Tile.new()
		tile.pressed.connect(_tile_pressed.bind(_slots.get_child_count()))
		_slots.add_child(tile)
	for k in places:
		var tile: Tile = _slots.get_child(k)
		tile.filled = k < filled
		tile.addable = not house and not paused
		tile.mouse_default_cursor_shape = Control.CURSOR_ARROW if house else Control.CURSOR_POINTING_HAND
		if house:
			tile.tooltip_text = "A family lives here (3 people)" if tile.filled else "Free living space for a family"
		elif tile.filled:
			tile.tooltip_text = "A family works here (3 people)\nClick to send them away"
		elif paused:
			tile.tooltip_text = "Paused"
		else:
			tile.tooltip_text = "Add a family (3 people)"
		tile.queue_redraw()


func _tile_pressed(index: int) -> void:
	var tile: Tile = _slots.get_child(index)
	if _shown.z == 1:
		return  # a house: families move in by themselves
	if tile.filled:
		_step(-1)
	elif tile.addable:
		_step(1)


func _step(step: int) -> void:
	for k in (5 if Input.is_key_pressed(KEY_SHIFT) else 1):
		var why: String = main.economy.change_staff(piece_id, step, main.construction.builder_demand())
		if why != "":
			main.ui.toast(why)
			break
	main._update_folk()
	refresh()


func _toggle_pause() -> void:
	main.economy.toggle_pause(piece_id, main.construction.builder_demand())
	main._update_folk()
	_shown = Vector3i(-1, -1, -1)
	refresh()


func _on_demolish() -> void:
	if _demolish_armed > 0.0:
		_disarm()
		main.build_mode.remove_piece(piece_id)
		return
	_demolish_armed = 3.0
	_demolish.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.MADDER, UiTheme.RADIUS, 0))
	_demolish.add_theme_stylebox_override("hover", UiTheme.box(UiTheme.MADDER.lightened(0.1), UiTheme.RADIUS, 0))
	_demolish.tooltip_text = "Click again to demolish"
	main.ui.toast("Click demolish again to tear it down")


func _disarm() -> void:
	_demolish_armed = 0.0
	if _demolish:
		_demolish.remove_theme_stylebox_override("normal")
		_demolish.remove_theme_stylebox_override("hover")
		_demolish.tooltip_text = "Demolish\nClick, then click again to confirm."


func _status_line(lines: PackedStringArray, w: Dictionary, built: bool) -> String:
	if not built:
		for l in lines:
			if l.begins_with("Planned") or l == "Being torn down":
				return l
	for l in lines:
		if l.begins_with("Cut off"):
			return l
	if w.get("paused", false):
		return "Paused"
	for l in lines:
		if l.begins_with("Short of") or l.begins_with("Nothing to gather") or l.begins_with("No orders") \
				or l.begins_with("Waiting to be carried") or l.begins_with("No way to the stores"):
			return l.get_slice(" - ", 0)
	return ""


static func _good_icon(good: String) -> String:
	if Catalog.GOODS.get(good, {}).get("eat", false) or good == "flour":
		return "food"
	if good in ["timber", "stone"]:
		return good
	if good == "planks":
		return "timber"
	return "cube"


static func _icon_for(key: String, piece: Dictionary) -> String:
	if piece.has("manor") or piece.get("hall", false):
		return "crown"
	if piece.get("camp", false):
		return "fire"
	if piece.has("homes"):
		return "home"
	var job: String = piece.get("work", {}).get("job", "")
	match job:
		"woodcutter": return "axe"
		"forester", "forager": return "leaf"
		"farmer", "gardener", "miller": return "wheat"
		"hunter", "fisher", "baker", "brewer", "herder": return "food"
		"quarryman", "miner", "clay_digger": return "stone"
		"sawyer", "carpenter": return "timber"
	if piece.has("storage"):
		return "box"
	if piece.has("soldiers") or piece.has("trains"):
		return "shield"
	return "hammer" if job != "" else "cube"
