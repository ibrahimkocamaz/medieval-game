extends CanvasLayer
## On-screen interface, kept out of the way of the land:
## - a slim bar along the top: date and speed, the key numbers (hover them for more), and
##   the Stores, Planning, Help and Menu buttons; Stores lists every good, also those you
##   have none of (faded),
## - warnings just under it (the first two, or all of them when opened),
## - Jobs / People / Army / Trade: buttons at the bottom left that open their page,
## - the orders list on the right while there are orders,
## - on the planning table: the toolbar, the piece picker (buildings by group), hints, and
##   with the Select tool the details of the clicked building (left).
## Keys: G stores, H help, J jobs, P people, K army, T trade, Esc closes what is open.

const GrainShader := preload("res://shaders/paper_grain.gdshader")
const INK := Color(0.2, 0.15, 0.1)
const RED_INK := Color(0.62, 0.13, 0.08)
const PARCHMENT := Color(0.95, 0.91, 0.82, 0.94)
const PAGES := ["Jobs", "People", "Army", "Orders", "Trade"]
const PAGE_KEYS := {KEY_J: "Jobs", KEY_P: "People", KEY_K: "Army", KEY_O: "Orders", KEY_T: "Trade"}
const SHOWN_WARNINGS := 2

var main
var info: Label
var hint: Label
var mode_button: Button
var toolbar: PanelContainer
var tool_buttons := {}
var brush_label: Label
var toast_label: Label
var piece_panel: PanelContainer  # choose which gate / tower / building to place
var piece_col: VBoxContainer
var piece_card: PanelContainer  # floats above the building button pointed at: what it is for, its cost
var piece_info: Label
var _piece_hover := ""
var piece_row: HFlowContainer
var category_row: HBoxContainer
var _piece_tool := -1
var _piece_category := ""
var _piece_menu := ""  # stage + manor state the piece row was built for (rebuilt when it opens up)
var date_label: Label
var chips := {}  # key number in the top bar -> Label
var top_bar: PanelContainer
var goods_labels := {}  # good -> [name, amount, change] Labels in the stores panel
var stores_button: Button
var interiors_button: Button  # lifts the roofs to show the insides (I)
var stores_panel: PanelContainer
var stores_note: Label
var bar_bottom := 100.0  # where panels below the top bar start
var warn_panel: PanelContainer
var warn_label: Label
var warn_more: Button
var _warn_open := false
var help_panel: PanelContainer
var menu_panel: PanelContainer
var ui_size_label: Label
var site_label: Label  # big efficiency readout beside the mouse while placing a workplace
var speed_buttons: Array[Button] = []
var orders_box: VBoxContainer
var orders_scroll: ScrollContainer
var _order_rows: Array[Dictionary] = []  # {id, bar, status}
var _toast_time := 0.0
var _slow_timer := 0.0
var dock: HBoxContainer  # Jobs / People / Army / Trade buttons
var dock_buttons := {}
var page_panel: PanelContainer
var pages := {}  # page name -> its content
var _page := ""  # the open page, "" = none
var labour_box: VBoxContainer
var labour_scroll: ScrollContainer
var orders_panel: PanelContainer
var _labour_rows := {}  # job -> {"count": Label, "status": Label}
var _shown_jobs: Array = []
var other_label: Label
var people_tab: VBoxContainer
var folk_list: VBoxContainer  # the townsfolk by name (People page)
var _folk_ids := []
var _need_rows := {}  # need -> {"bar", "label"}
var population_label: Label
var mood_label: Label
var tax_buttons: Array[Button] = []
var army_box: VBoxContainer
var _army_rows := {}  # soldier type -> {"count", "status"}
var army_label: Label
var call_button: Button
var trade_box: VBoxContainer
var trade_scroll: ScrollContainer
var trade_label: Label
var _trade_rows := {}  # good -> Label
var orders_note: Label
var _arms_rows := {}  # good -> {"have", "make", "keep", "status"} labels (Orders page)
var reset_dialog: ConfirmationDialog
var details_panel: PanelContainer
var person_panel: PersonPanel  # the villager clicked on the land view
var details_title: Label
var details_body: Label
var staff_row: HBoxContainer  # Workers: - n / places + (workplaces only)
var staff_label: Label
var details_edit: HBoxContainer  # Rotate / Remove: planning table only
var _root: Control


func setup(m) -> void:
	main = m
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	add_child(root)
	_root = root

	var grain := ColorRect.new()
	grain.set_anchors_preset(Control.PRESET_FULL_RECT)
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grain_mat := ShaderMaterial.new()
	grain_mat.shader = GrainShader
	grain.material = grain_mat
	root.add_child(grain)

	_build_top_bar(root)
	_build_drop_panels(root)

	# Jobs / People / Army / Trade: a row of buttons, bottom left; the open page above it.
	var corner := VBoxContainer.new()
	corner.add_theme_constant_override("separation", 6)
	page_panel = PanelContainer.new()
	page_panel.visible = false
	var page_box := VBoxContainer.new()
	page_panel.add_child(page_box)
	corner.add_child(page_panel)
	var dock_panel := PanelContainer.new()
	dock_panel.add_theme_stylebox_override("panel", _style(PARCHMENT, 6))
	dock = HBoxContainer.new()
	dock.add_theme_constant_override("separation", 6)
	for name in PAGES:
		var key: String = OS.get_keycode_string(PAGE_KEYS.find_key(name))
		var b := _small_button("%s  (%s)" % [name, key], open_page.bind(name))
		b.toggle_mode = true
		dock.add_child(b)
		dock_buttons[name] = b
	dock_panel.add_child(dock)
	corner.add_child(dock_panel)
	root.add_child(corner)
	corner.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	corner.grow_vertical = Control.GROW_DIRECTION_BEGIN  # the page opens upwards
	for builder in [_build_jobs_tab, _build_people_tab, _build_army_tab, _build_arms_orders_tab, _build_trade_tab]:
		builder.call()
	for name in PAGES:
		page_box.add_child(pages[name])
		pages[name].visible = false

	# Orders list, right side: workers build the top order first.
	orders_panel = PanelContainer.new()
	var orders_col := VBoxContainer.new()
	var title := Label.new()
	title.text = "ORDERS  (top is built first)"
	orders_col.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(380, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	orders_scroll = scroll
	orders_box = VBoxContainer.new()
	orders_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(orders_box)
	orders_col.add_child(scroll)
	orders_panel.add_child(orders_col)
	root.add_child(orders_panel)
	orders_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	orders_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN  # widen to the left, never off-screen
	orders_panel.offset_top = bar_bottom + 10.0

	toolbar = PanelContainer.new()
	var column := VBoxContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	var bm_tools = main.build_mode
	for k in bm_tools.TOOL_ORDER.size():
		var t: int = bm_tools.TOOL_ORDER[k]
		var b := Button.new()
		b.text = "%s %s" % [bm_tools.TOOL_KEYS[k], bm_tools.TOOL_NAMES[t]]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(70, 36)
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

	# Piece picker, above the toolbar for the Gate, Tower, Building, Pasture and Zone tools.
	piece_panel = PanelContainer.new()
	piece_col = VBoxContainer.new()
	category_row = HBoxContainer.new()
	category_row.add_theme_constant_override("separation", 4)
	piece_col.add_child(category_row)
	piece_card = PanelContainer.new()  # Ibrahim 25 Dec: floating and short, not under the menu
	piece_card.top_level = true
	piece_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	piece_card.visible = false
	piece_info = Label.new()
	piece_info.add_theme_font_size_override("font_size", 14)
	piece_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	piece_card.add_child(piece_info)
	piece_row = HFlowContainer.new()
	piece_row.custom_minimum_size = Vector2(900, 0)
	piece_row.add_theme_constant_override("h_separation", 6)
	piece_row.add_theme_constant_override("v_separation", 6)
	piece_col.add_child(piece_row)
	root.add_child(piece_card)
	piece_panel.add_child(piece_col)
	piece_panel.visible = false
	root.add_child(piece_panel)
	main.build_mode.blueprint_changed.connect(_refresh_pieces)

	site_label = Label.new()
	site_label.add_theme_font_size_override("font_size", 26)
	site_label.add_theme_color_override("font_outline_color", PARCHMENT)
	site_label.add_theme_constant_override("outline_size", 10)
	site_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	site_label.visible = false
	root.add_child(site_label)

	toast_label = Label.new()
	toast_label.add_theme_font_size_override("font_size", 20)
	toast_label.add_theme_color_override("font_outline_color", PARCHMENT)
	toast_label.add_theme_constant_override("outline_size", 8)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast_label)
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, bar_bottom + 70.0)

	# Details of the building clicked with the Select tool (planning table, left).
	details_panel = PanelContainer.new()
	var details := VBoxContainer.new()
	details_title = Label.new()
	details_title.add_theme_font_size_override("font_size", 22)
	details.add_child(details_title)
	details_body = Label.new()
	details_body.autowrap_mode = TextServer.AUTOWRAP_WORD
	details_body.custom_minimum_size = Vector2(440, 0)
	details_body.add_theme_constant_override("line_spacing", 4)
	details.add_child(details_body)
	# Workers here (Ibrahim 25 Dec: set them on the building, not only on the Jobs page).
	staff_row = HBoxContainer.new()
	staff_row.add_theme_constant_override("separation", 8)
	var staff_title := Label.new()
	staff_title.text = "Workers"
	staff_row.add_child(staff_title)
	staff_row.add_child(_small_button(" - ", _change_staff.bind(-1)))
	staff_label = Label.new()
	staff_label.custom_minimum_size = Vector2(70, 0)
	staff_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	staff_row.add_child(staff_label)
	staff_row.add_child(_small_button(" + ", _change_staff.bind(1)))
	details.add_child(staff_row)
	var details_row := HBoxContainer.new()
	details_edit = HBoxContainer.new()
	details_edit.add_child(_small_button("Rotate (R)", main.build_mode.rotate_selected))
	details_edit.add_child(_small_button("Remove", func(): main.build_mode.remove_piece(main.build_mode.selected)))
	details_row.add_child(details_edit)
	details_row.add_child(_small_button("Close (Esc)", func(): main.build_mode.select(0)))
	details.add_child(details_row)
	details_panel.add_child(details)
	details_panel.visible = false
	root.add_child(details_panel)
	details_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	main.build_mode.inspected.connect(func(_id): _update_details())

	person_panel = PersonPanel.new()
	root.add_child(person_panel)
	person_panel.setup(main)
	person_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 16)

	var card := HoverCard.new()
	root.add_child(card)
	card.setup(main)

	reset_dialog = ConfirmationDialog.new()
	reset_dialog.title = "New start"
	reset_dialog.dialog_text = "Start again from the starting lordship?\nEverything built since will be gone."
	reset_dialog.ok_button_text = "Start again"
	reset_dialog.confirmed.connect(main.reset_game)
	root.add_child(reset_dialog)

	main.build_mode.tool_changed.connect(func(_t): refresh())
	main.build_mode.brush_changed.connect(func(_s): refresh())
	main.build_mode.message.connect(toast)
	main.territory.projects_changed.connect(_rebuild_orders)
	_rebuild_orders()
	refresh_build_menu()


## The slim bar along the top of the screen.
func _build_top_bar(root: Control) -> void:
	var bar := PanelContainer.new()
	top_bar = bar
	bar.add_theme_stylebox_override("panel", _style(PARCHMENT, 0, Vector4(16, 8, 16, 6)))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 4)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	date_label = Label.new()
	date_label.custom_minimum_size = Vector2(250, 0)
	date_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(date_label)
	var speed_group := ButtonGroup.new()
	var speed_names := ["Pause", "1x", "3x", "10x"]
	for k in speed_names.size():
		var b := _small_button(speed_names[k], main.set_speed.bind(k))
		b.toggle_mode = true
		b.button_group = speed_group
		b.custom_minimum_size = Vector2(50, 34)
		row.add_child(b)
		speed_buttons.append(b)
	row.add_child(_spacer(18))
	for key in ["people", "workers", "mood", "silver", "food"]:
		var chip := Label.new()
		chip.mouse_filter = Control.MOUSE_FILTER_STOP  # so hovering shows its tooltip
		chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(chip)
		row.add_child(_spacer(14))
		chips[key] = chip
	stores_button = _small_button("Stores (G)", toggle_stores)
	stores_button.toggle_mode = true
	row.add_child(stores_button)
	interiors_button = _small_button("Interiors (I)", func(): main.interior_view.toggle())
	interiors_button.toggle_mode = true
	interiors_button.tooltip_text = "Lift the roofs to see inside every building, and the people in there"
	main.interior_view.toggled.connect(func(on): interiors_button.set_pressed_no_signal(on))
	row.add_child(interiors_button)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	mode_button = _small_button("Planning table (Tab)", main.toggle_planning)
	row.add_child(mode_button)
	var help := _small_button("Help (H)", toggle_help)
	row.add_child(help)
	row.add_child(_small_button("Menu", func(): menu_panel.visible = not menu_panel.visible))
	rows.add_child(row)
	bar.add_child(rows)
	root.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 0)


## Panels that open under the top bar: stores, warnings, help, menu.
func _build_drop_panels(root: Control) -> void:
	# Stores: every good by group, also those there are none of (Ibrahim: see exactly what I have).
	stores_panel = PanelContainer.new()
	var stores_col := VBoxContainer.new()
	var groups := HBoxContainer.new()
	groups.add_theme_constant_override("separation", 28)
	for group in Catalog.GROUPS:
		var col := VBoxContainer.new()
		var head := Label.new()
		head.text = group.to_upper()
		head.add_theme_font_size_override("font_size", 13)
		head.add_theme_color_override("font_color", Color(0.45, 0.34, 0.22))
		col.add_child(head)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 2)
		for good in Catalog.GOODS:
			if Catalog.GOODS[good].group != group:
				continue
			var cells := []
			for k in 3:
				var label := Label.new()
				label.add_theme_font_size_override("font_size", 15)
				label.mouse_filter = Control.MOUSE_FILTER_STOP  # tooltip: what the stores hold
				if k > 0:
					label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
					label.custom_minimum_size = Vector2(44 if k == 1 else 52, 0)
				grid.add_child(label)
				cells.append(label)
			goods_labels[good] = cells
		col.add_child(grid)
		groups.add_child(col)
	stores_col.add_child(groups)
	stores_note = Label.new()
	stores_note.add_theme_font_size_override("font_size", 13)
	stores_col.add_child(stores_note)
	stores_panel.add_child(stores_col)
	stores_panel.visible = false
	root.add_child(stores_panel)

	warn_panel = PanelContainer.new()
	warn_panel.add_theme_stylebox_override("panel", _style(Color(0.97, 0.9, 0.84, 0.95), 6, Vector4(12, 6, 12, 6), RED_INK))
	var warn_row := HBoxContainer.new()
	warn_label = Label.new()
	warn_label.add_theme_color_override("font_color", RED_INK)
	warn_label.add_theme_font_size_override("font_size", 15)
	warn_row.add_child(warn_label)
	warn_more = _small_button("more", func(): _warn_open = not _warn_open; _update_warnings())
	warn_more.add_theme_font_size_override("font_size", 13)
	warn_more.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	warn_row.add_child(warn_more)
	warn_panel.add_child(warn_row)
	warn_panel.visible = false
	root.add_child(warn_panel)

	help_panel = PanelContainer.new()
	info = Label.new()
	help_panel.add_child(info)
	help_panel.visible = false
	root.add_child(help_panel)
	help_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	help_panel.offset_top = bar_bottom + 10.0

	menu_panel = PanelContainer.new()
	var menu := VBoxContainer.new()
	var instant := CheckButton.new()
	instant.text = "Build instantly (testing)"
	instant.focus_mode = Control.FOCUS_NONE
	instant.button_pressed = main.construction.instant
	instant.toggled.connect(main.set_instant_build)
	menu.add_child(instant)
	var size_row := HBoxContainer.new()
	var size_name := Label.new()
	size_name.text = "Interface size"
	size_name.custom_minimum_size = Vector2(150, 0)
	size_row.add_child(size_name)
	size_row.add_child(_small_button("-", func(): main.set_ui_scale(main.ui_scale - 0.1)))
	ui_size_label = Label.new()
	ui_size_label.custom_minimum_size = Vector2(60, 0)
	ui_size_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	size_row.add_child(ui_size_label)
	size_row.add_child(_small_button("+", func(): main.set_ui_scale(main.ui_scale + 0.1)))
	menu.add_child(size_row)
	menu.add_child(_small_button("Save now (Ctrl+S)", func(): main.save_game(); toast("Territory saved")))
	menu.add_child(_small_button("Restart with new code (Ctrl+R)", main.restart_game))
	menu.add_child(HSeparator.new())
	menu.add_child(_small_button("New start (back to the starting lordship)", func(): reset_dialog.popup_centered()))
	menu_panel.add_child(menu)
	menu_panel.visible = false
	root.add_child(menu_panel)
	menu_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	menu_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	menu_panel.offset_top = bar_bottom + 10.0


## Keeps everything that hangs under the top bar just below it (the goods row may wrap
## onto a second line on a narrow window) and the warnings centred.
func _position_drop_panels() -> void:
	bar_bottom = top_bar.get_rect().end.y
	for panel in [help_panel, menu_panel, orders_panel, details_panel, person_panel]:
		panel.offset_top = bar_bottom + 10.0
	stores_panel.reset_size()
	stores_panel.position = Vector2(clampf(stores_button.get_global_rect().position.x - 12.0, 16.0, _root.size.x - stores_panel.size.x - 16.0), bar_bottom + 6.0)
	var top := bar_bottom + 6.0
	if stores_panel.visible:
		top = stores_panel.get_rect().end.y + 6.0
	warn_panel.reset_size()
	warn_panel.position = Vector2((_root.size.x - warn_panel.size.x) / 2.0, top)
	toast_label.offset_top = bar_bottom + 70.0


func toggle_stores() -> void:
	stores_panel.visible = not stores_panel.visible
	stores_button.set_pressed_no_signal(stores_panel.visible)
	_update_top_bar()
	_position_drop_panels()


func toggle_help() -> void:
	help_panel.visible = not help_panel.visible


## Opens a page (Jobs, People, Army, Trade) at the bottom left, or closes it if it is open.
func open_page(name: String) -> void:
	_page = "" if _page == name else name
	for n in PAGES:
		pages[n].visible = n == _page
		dock_buttons[n].set_pressed_no_signal(n == _page)
	page_panel.visible = _page != ""
	page_panel.reset_size()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or event.is_command_or_control_pressed():
		return
	if event.physical_keycode == KEY_H:
		toggle_help()
	elif event.physical_keycode == KEY_G:
		toggle_stores()
	elif event.physical_keycode == KEY_I and not main.rig.planning:
		main.interior_view.toggle()
	elif event.physical_keycode == KEY_ESCAPE:
		help_panel.visible = false
		menu_panel.visible = false
		if not main.rig.planning and main.build_mode.selected != 0:
			main.build_mode.select(0)
		if stores_panel.visible:
			toggle_stores()
		if _page != "":
			open_page(_page)
	elif PAGE_KEYS.has(event.physical_keycode) and not main.rig.planning:
		open_page(PAGE_KEYS[event.physical_keycode])


## The groups the building picker shows, and the group a building is in.
func _category_of(key: String) -> String:
	for c in Blueprints.CATEGORIES:
		if key in Blueprints.CATEGORIES[c]:
			return c
	return Blueprints.CATEGORIES.keys()[0]


## A stage opened (Progress): show the new tools and pieces.
func refresh_build_menu() -> void:
	var bm = main.build_mode
	for t in tool_buttons:
		tool_buttons[t].visible = main.progress.tool_open(bm.TOOL_PLANS[t])
	bm.fix_blueprints()
	_piece_menu = ""
	refresh()


func _refresh_pieces() -> void:
	var bm = main.build_mode
	piece_panel.visible = main.rig.planning and bm.picks_piece()
	if not piece_panel.visible:
		piece_card.visible = false
		return
	var plan: int = bm.TOOL_PLANS[bm.tool]
	var category := _category_of(bm.current_blueprint()) if plan == Territory.Plan.BUILDING else ""
	var pr: Progress = main.progress
	var menu := "%d/%d/%s" % [pr.stage(), main.territory.manor_id(), main.territory.has_preset("manor_hall")]
	if _piece_tool != bm.tool or _piece_category != category or _piece_menu != menu:
		_piece_tool = bm.tool
		_piece_category = category
		_piece_menu = menu
		piece_card.visible = false
		for child in category_row.get_children() + piece_row.get_children():
			child.queue_free()
		category_row.visible = plan == Territory.Plan.BUILDING
		if category_row.visible:
			for c in Blueprints.CATEGORIES:
				var open: Array = Blueprints.CATEGORIES[c].filter(pr.piece_open)
				if open.is_empty():
					continue  # nothing in this group is shown yet (Progress)
				var cb := _small_button(c, bm.set_blueprint.bind(open[0]))
				cb.toggle_mode = true
				cb.set_pressed_no_signal(c == category)
				cb.add_theme_font_size_override("font_size", 14)
				category_row.add_child(cb)
		if bm.placing():
			var rotate := _small_button("Rotate (R)", func(): bm.rotation = (bm.rotation + 1) % 4; bm.blueprint_changed.emit())
			rotate.add_theme_font_size_override("font_size", 13)
			piece_row.add_child(rotate)
			piece_row.add_child(VSeparator.new())
		else:
			var note := Label.new()
			note.text = "Animals:" if bm.tool == bm.Tool.PASTURE else "Zone:"
			piece_row.add_child(note)
		var group := ButtonGroup.new()
		var keys: Array = Blueprints.CATEGORIES[category] if category != "" else Blueprints.ORDER[plan]
		for key in keys:
			if not pr.piece_open(key):
				continue
			var s := Blueprints.size(key, 0)
			var piece: Dictionary = Blueprints.CATALOG[key]
			var text := "%s  %dx%d" % [piece.name, s.x, s.y]
			if piece.has("animal"):
				text = "%s  (%s %dx%d)" % [piece.animal.capitalize(), piece.name.to_lower(), s.x, s.y]
			elif piece.kind == Territory.Plan.ZONE:
				text = "%s (at least %dx%d)" % [piece.name, piece.min.x, piece.min.y]
			var b := _small_button(text, bm.set_blueprint.bind(key))
			b.add_theme_font_size_override("font_size", 13)
			b.custom_minimum_size = Vector2(0, 30)
			b.toggle_mode = true
			b.button_group = group
			b.set_meta("key", key)
			b.mouse_entered.connect(_hover_piece.bind(key, b))
			b.mouse_exited.connect(_hover_piece.bind("", null))
			piece_row.add_child(b)
	for b in piece_row.get_children():
		if b.has_meta("key"):
			b.set_pressed_no_signal(b.get_meta("key") == bm.current_blueprint())
	piece_panel.reset_size()
	piece_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 112)


func _hover_piece(key: String, button: Control) -> void:
	_piece_hover = key
	piece_card.visible = key != "" and Blueprints.CATALOG.has(key)
	if not piece_card.visible:
		return
	piece_info.text = _piece_card_text(key)
	piece_card.reset_size()
	var r := button.get_global_rect()
	piece_card.global_position = Vector2(clampf(r.position.x, 8.0, get_viewport().get_visible_rect().size.x - piece_card.size.x - 8.0),
			piece_panel.get_global_rect().position.y - piece_card.size.y - 6.0)  # above the whole panel, not over its rows


## Three short lines: name and size, what it is for, what it costs.
func _piece_card_text(key: String) -> String:
	var piece: Dictionary = Blueprints.CATALOG[key]
	var s := Blueprints.size(key, 0)
	var lines := PackedStringArray()
	lines.append(piece.name + ("  %dx%d" % [s.x, s.y] if piece.kind != Territory.Plan.ZONE else ""))
	lines.append(Blueprints.ABOUT.get(key, ""))
	var cost := Blueprints.build_cost(key)
	if cost.is_empty():
		lines.append("Free, put up at once")
		return "\n".join(lines)
	var parts := PackedStringArray()
	var short := PackedStringArray()
	for m in cost:
		if m == "days" or cost[m] <= 0.0:
			continue
		parts.append(("%d %s" if cost[m] >= 10.0 or is_equal_approx(cost[m], roundf(cost[m])) else "%.1f %s") % [cost[m], m])
		var have: float = main.estate.stock.get(m, 0.0)
		if have < cost[m]:
			short.append("%d %s" % [ceili(cost[m] - have), m])
	parts.append("%s days" % ("%.1f" % cost.days if cost.get("days", 0.0) < 10.0 else str(roundi(cost.days))))
	var line := "Cost: " + ", ".join(parts) + (" per square" if piece.kind == Territory.Plan.ZONE else "")
	if not short.is_empty() and piece.kind != Territory.Plan.ZONE:
		line += "  (need %s more)" % ", ".join(short)
	lines.append(line)
	return "\n".join(lines)


## What a piece does, for its button's tooltip.
func _piece_tooltip(key: String) -> String:
	var piece: Dictionary = Blueprints.CATALOG[key]
	var parts := PackedStringArray()
	if piece.has("homes"):
		parts.append("Homes for %d" % piece.homes)
	var job: String = piece.get("work", {}).get("job", "")
	if job != "":
		var info: Dictionary = Catalog.JOBS[job]
		var line := "%s: %s" % [info.name, "%d places" % piece.work.slots if piece.work.has("slots") else "1 per %d squares" % piece.per]
		if info.has("in"):
			line += ", " + " + ".join(PackedStringArray(info["in"].keys().map(Catalog.good_name))) + " ->"
		if info.has("out"):
			line += " " + " + ".join(PackedStringArray(info.out.keys().map(Catalog.good_name)))
		parts.append(line)
	for kind in piece.get("storage", {}):
		parts.append("Stores %d %s" % [piece.storage[kind], kind])
	for kind in piece.get("serves", {}):
		parts.append("%s for %d people" % [kind.capitalize(), piece.serves[kind]])
	if piece.has("soldiers"):
		parts.append("Places for %d soldiers" % piece.soldiers)
	if piece.has("mood"):
		parts.append("People +%d%% happier" % roundi(piece.mood))
	if piece.has("keeps_food"):
		parts.append("Food spoils %d%% slower" % roundi((1.0 - piece.keeps_food) * 100.0))
	if piece.has("tax_bonus"):
		parts.append("Tax +%d%%" % roundi(piece.tax_bonus * 100.0))
	match piece.get("manor", ""):
		"hall": parts.append("Place once; rooms are built onto it")
		"room": parts.append("Must be built onto the manor")
		"camp": parts.append("Place once, first of all")
	var need := Blueprints.site_need(key)
	if need != "":
		parts.append("Needs %s nearby" % need)
	return "\n".join(parts)


func _rate_text(per_day: float) -> String:
	if absf(per_day) < 0.05:
		return ""
	return ("%+.0f" if absf(per_day) >= 10.0 else "%+.1f") % per_day


func _spacer(width: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(width, 0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _style(color: Color, radius: int, margins := Vector4(12, 12, 12, 12), border := Color(0.35, 0.27, 0.2)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = border
	sb.set_border_width_all(2 if radius > 0 else 0)
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margins.x
	sb.content_margin_top = margins.y
	sb.content_margin_right = margins.z
	sb.content_margin_bottom = margins.w
	return sb


# --- Jobs tab -------------------------------------------------------------------------

func _build_jobs_tab() -> void:
	var col := VBoxContainer.new()
	pages["Jobs"] = col
	var note := Label.new()
	note.text = "How many villagers do what. - / + by 1 (Shift: 5), All = every place. Jobs appear when you build their workplace."
	note.add_theme_font_size_override("font_size", 12)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD
	note.custom_minimum_size = Vector2(600, 0)
	col.add_child(note)
	labour_scroll = ScrollContainer.new()
	labour_scroll.custom_minimum_size = Vector2(620, 0)
	labour_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	labour_box = VBoxContainer.new()
	labour_box.add_theme_constant_override("separation", 2)
	labour_scroll.add_child(labour_box)
	col.add_child(labour_scroll)
	other_label = Label.new()
	other_label.add_theme_font_size_override("font_size", 13)
	col.add_child(other_label)


## The jobs worth showing: those with places, or people chosen for them (soldiers are on the Army tab).
func _visible_jobs() -> Array:
	var eco: Economy = main.economy
	return Catalog.JOB_ORDER.filter(func(job): return not Catalog.is_soldier(job) and \
			(job == "farmer" or job == "builder" or eco.slots[job] > 0 or main.estate.jobs[job] > 0))


func _rebuild_labour() -> void:
	for child in labour_box.get_children():
		child.queue_free()
	_labour_rows.clear()
	_shown_jobs = _visible_jobs()
	for job in _shown_jobs:
		var row := HBoxContainer.new()
		var name_label := Label.new()
		name_label.text = Catalog.JOBS[job].name
		name_label.custom_minimum_size = Vector2(130, 0)
		row.add_child(name_label)
		row.add_child(_small_button("-", _change_job.bind(job, -1)))
		var count := Label.new()
		count.custom_minimum_size = Vector2(34, 0)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(count)
		row.add_child(_small_button("+", _change_job.bind(job, 1)))
		row.add_child(_small_button("All", _change_job.bind(job, 1000)))
		var status := Label.new()
		status.add_theme_font_size_override("font_size", 13)
		row.add_child(status)
		labour_box.add_child(row)
		_labour_rows[job] = {"count": count, "status": status}
	labour_scroll.custom_minimum_size.y = mini(_shown_jobs.size() * 40, 400)  # as tall as its rows, up to a limit
	page_panel.reset_size()
	_update_labour()


## The building panel's - / + : one worker fewer or more here (Shift: up to 5).
func _change_staff(step: int) -> void:
	var id: int = main.build_mode.selected
	for k in (5 if Input.is_key_pressed(KEY_SHIFT) else 1):
		var why: String = main.economy.change_staff(id, step, main.construction.builder_demand())
		if why != "":
			toast(why)
			break
	_update_details()
	_update_labour()


func _change_job(job: String, step: int) -> void:
	var e: Estate = main.estate
	var amount := step * (5 if Input.is_key_pressed(KEY_SHIFT) and absi(step) == 1 else 1)
	var places: int = -1 if job == "builder" else main.economy.slots[job]  # builders: any number, used when needed
	e.set_job(job, e.jobs[job] + amount, places)
	main.economy.assign(main.construction.builder_demand())
	_update_labour()
	_update_army()


func _update_labour() -> void:
	var eco: Economy = main.economy
	var e: Estate = main.estate
	if eco == null:
		return
	if _visible_jobs() != _shown_jobs:
		_rebuild_labour()
		return
	for job in _labour_rows:
		var row: Dictionary = _labour_rows[job]
		row.count.text = str(e.jobs[job])
		var places: int = eco.slots[job]
		var text := "working %d of %d places" % [eco.workers[job], places]
		var info: Dictionary = Catalog.JOBS[job]
		if job == "builder":
			text = "building %d (needed %d)" % [eco.workers[job], places] if not main.construction.instant else "not needed (instant build)"
		elif places == 0:
			text = "no workplace yet"
		elif job == "farmer":
			text += "  (%d field squares, soil %d%%)" % [eco.field_cells.size(), roundi(eco.fertility * 100.0)]
		elif job == "herder":
			text += "  (%d animals)" % eco.animal_count()
		if info.has("out") and eco.workers[job] > 0 and job != "farmer":
			text += "  (%d%% at their workplaces)" % roundi(100.0 * eco.effective[job] / eco.workers[job])
		if info.has("in"):
			var inputs := PackedStringArray()
			for good in info["in"]:
				inputs.append(Catalog.good_name(good).to_lower())
			text += "  needs " + ", ".join(inputs)
		row.status.text = text
	other_label.text = "Workers: %d adults, %d with a job, %d free (they carry goods).  Children (%d) and elders (%d) don't work." % [
			e.adults(), e.adults() - eco.unassigned, eco.unassigned, roundi(e.children), roundi(e.elders)]


# --- People tab -----------------------------------------------------------------------

func _build_people_tab() -> void:
	people_tab = VBoxContainer.new()
	pages["People"] = people_tab
	population_label = Label.new()
	people_tab.add_child(population_label)
	mood_label = Label.new()
	people_tab.add_child(mood_label)
	var grid := GridContainer.new()
	grid.columns = 2
	for need in Economy.NEEDS:
		var label := Label.new()
		label.text = Economy.NEED_NAMES[need]
		label.custom_minimum_size = Vector2(190, 0)
		grid.add_child(label)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(300, 18)
		bar.max_value = 1.0
		bar.show_percentage = false
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(bar)
		_need_rows[need] = {"bar": bar, "label": label}
	people_tab.add_child(grid)
	var tax_row := HBoxContainer.new()
	var tax_label := Label.new()
	tax_label.text = "Tax:"
	tax_row.add_child(tax_label)
	var group := ButtonGroup.new()
	for k in Estate.TAX_NAMES.size():
		var b := _small_button(Estate.TAX_NAMES[k], func(): main.estate.tax = k)
		b.toggle_mode = true
		b.button_group = group
		tax_row.add_child(b)
		tax_buttons.append(b)
	people_tab.add_child(tax_row)
	# Everyone by name, family by family; click a name to go to them.
	var head := Label.new()
	head.text = "Townsfolk (click a name to go to them)"
	head.add_theme_font_size_override("font_size", 13)
	head.add_theme_color_override("font_color", Color(0.45, 0.34, 0.22))
	people_tab.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(640, 320)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	folk_list = VBoxContainer.new()
	folk_list.add_theme_constant_override("separation", 0)
	folk_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(folk_list)
	people_tab.add_child(scroll)


## The townsfolk list on the People page: rows rebuilt when people come or go, text refreshed.
func _update_folk_list() -> void:
	var folk: Folk = main.folk
	var ids := folk.people.keys()
	ids.sort_custom(func(a, b):
		var pa: Dictionary = folk.people[a]
		var pb: Dictionary = folk.people[b]
		return pa.household < pb.household or (pa.household == pb.household and pa.age > pb.age))
	if ids != _folk_ids:
		_folk_ids = ids
		for child in folk_list.get_children():
			child.queue_free()
		for id in ids:
			var b := Button.new()
			b.flat = true
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.focus_mode = Control.FOCUS_NONE
			b.add_theme_font_size_override("font_size", 14)
			var slim := StyleBoxEmpty.new()
			slim.content_margin_left = 6
			slim.content_margin_top = 2
			slim.content_margin_bottom = 2
			var slim_hover := StyleBoxFlat.new()
			slim_hover.bg_color = Color(0.89, 0.84, 0.72)
			slim_hover.content_margin_left = 6
			slim_hover.content_margin_top = 2
			slim_hover.content_margin_bottom = 2
			b.add_theme_stylebox_override("normal", slim)
			b.add_theme_stylebox_override("hover", slim_hover)
			b.add_theme_stylebox_override("pressed", slim_hover)
			b.pressed.connect(_go_to_person.bind(id))
			folk_list.add_child(b)
	var rows := folk_list.get_children()
	for k in mini(rows.size(), ids.size()):
		var id: int = ids[k]
		var p: Dictionary = folk.people[id]
		var doing: String = main.villager_view.activity(id)
		rows[k].text = "%s  -  %s, %d%s" % [folk.full_name(id), folk.role(id), int(p.age), ("  -  " + doing) if doing != "" else ""]


## Centres the land view on a person (from the townsfolk list).
func _go_to_person(id: int) -> void:
	var at = main.villager_view.position_of(id)
	if at == null:
		toast("%s is not out and about" % main.folk.full_name(id))
		return
	if main.rig.planning:
		main.toggle_planning()
	main.rig.target = at
	main.rig.view_height = 30.0
	open_page(_page)  # close the page so the person is in view
	person_panel.open(id)


func _update_people() -> void:
	if people_tab.is_visible_in_tree():
		_update_folk_list()
	var eco: Economy = main.economy
	var e: Estate = main.estate
	population_label.text = "People %d: %d children, %d adults (the only ones who work), %d elders.  Homes %d.\nChildren grow up into adults, about a third of them each year; adults grow old after about 14 years." % [
			e.people(), roundi(e.children), e.adults(), roundi(e.elders), eco.homes]
	var arriving := "  %s is on the way (%d%%)." % [eco.group_text().capitalize(), roundi(e.arrivals / eco.group_size() * 100.0)] if e.arrivals > 0.05 else ""
	mood_label.text = "Satisfaction %d%% (heading to %d%%). Above 50%% newcomers move in, below 35%% people leave.%s" % [
			roundi(e.satisfaction), roundi(eco.mood), arriving]
	mood_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	mood_label.custom_minimum_size = Vector2(580, 0)
	for need in _need_rows:
		var v: float = eco.needs[need]
		_need_rows[need].bar.value = v
		_need_rows[need].label.add_theme_color_override("font_color", INK if v >= 0.6 else Color(0.65, 0.15, 0.08))
	tax_buttons[e.tax].set_pressed_no_signal(true)


# --- Army tab -------------------------------------------------------------------------

func _build_army_tab() -> void:
	army_box = VBoxContainer.new()
	pages["Army"] = army_box
	var note := Label.new()
	note.text = "Retinue: full-time, paid soldiers. They need places in barracks, their kit, and a training ground (training yard; archers: archery range) where new recruits train %d days before they serve. Levy: villagers who keep their job and fight when called." % int(Military.RECRUIT_DAYS)
	note.add_theme_font_size_override("font_size", 12)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD
	note.custom_minimum_size = Vector2(600, 0)
	army_box.add_child(note)
	for type in ["spearman", "archer", "man_at_arms", "levy"]:
		var row := HBoxContainer.new()
		var name_label := Label.new()
		name_label.text = Catalog.SOLDIERS[type].name
		name_label.custom_minimum_size = Vector2(110, 0)
		row.add_child(name_label)
		row.add_child(_small_button("-", _change_soldiers.bind(type, -1)))
		var count := Label.new()
		count.custom_minimum_size = Vector2(34, 0)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(count)
		row.add_child(_small_button("+", _change_soldiers.bind(type, 1)))
		var status := Label.new()
		status.add_theme_font_size_override("font_size", 13)
		row.add_child(status)
		army_box.add_child(row)
		_army_rows[type] = {"count": count, "status": status}
	call_button = _small_button("Call up the levy", func(): main.estate.levy_called = not main.estate.levy_called)
	call_button.toggle_mode = true
	call_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	army_box.add_child(call_button)
	army_label = Label.new()
	army_label.add_theme_font_size_override("font_size", 13)
	army_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	army_label.custom_minimum_size = Vector2(600, 0)
	army_box.add_child(army_label)


func _change_soldiers(type: String, step: int) -> void:
	var e: Estate = main.estate
	var amount := step * (5 if Input.is_key_pressed(KEY_SHIFT) else 1)
	if type == "levy":
		e.levy = clampi(e.levy + amount, 0, e.adults())
	else:
		var others := 0
		for t in ["spearman", "archer", "man_at_arms"]:
			if t != type:
				others += e.jobs[t]
		e.set_job(type, e.jobs[type] + amount, maxi(main.economy.soldier_slots - others, 0))
	main.economy.assign(main.construction.builder_demand())
	_update_army()
	_update_labour()


func _update_army() -> void:
	var eco: Economy = main.economy
	var e: Estate = main.estate
	var m: Military = eco.military
	for type in _army_rows:
		var row: Dictionary = _army_rows[type]
		var n: int = m.counts[type]
		row.count.text = str(e.levy if type == "levy" else e.jobs[type])
		var kit := PackedStringArray()
		for good in Catalog.SOLDIERS[type].kit:
			kit.append(Catalog.good_name(good).to_lower())
		var text := "%d serving, %d with %s" % [n, m.equipped[type], " + ".join(kit)]
		if type != "levy":
			var zone: String = Catalog.SOLDIERS[type].trains_at
			var learning := m.in_training(type)
			if learning > 0:
				var days := m.days_to_next(type)
				text += " - %d recruit%s training (%s)" % [learning, "" if learning == 1 else "s",
						"next in %d days" % ceili(days) if days < INF else "the %s is full" % Blueprints.CATALOG[zone].name.to_lower()]
			var short: int = e.jobs[type] - eco.workers[type]
			if short > 0:
				if eco.soldier_slots == 0:
					text += " - build barracks first"
				elif eco.zone_squares.get(zone, 0) == 0:
					text += " - needs a %s to recruit" % Blueprints.CATALOG[zone].name.to_lower()
				elif eco.kits_for().get(type, 0) < e.jobs[type]:
					text += " - %d waiting for their kit (Orders, O)" % short
				else:
					text += " - %d wanted, no room" % short
		if m.squads(type) > 0:
			text += ", %d squad%s" % [m.squads(type), "" if m.squads(type) == 1 else "s"]
		row.status.text = text
	call_button.set_pressed_no_signal(e.levy_called)
	call_button.text = "Send the levy home" if e.levy_called else "Call up the levy (they stop work and stand guard)"
	var used := 0
	for t in ["spearman", "archer", "man_at_arms"]:
		used += eco.workers[t]
	var yard: int = eco.zone_squares.get("training_yard", 0) / int(Blueprints.CATALOG.training_yard.per)
	var range_room: int = eco.zone_squares.get("archery_range", 0) / int(Blueprints.CATALOG.archery_range.per)
	army_label.text = "Barracks places %d of %d. New soldiers train %d days on their ground before they serve.\n" % [used, eco.soldier_slots, int(Military.RECRUIT_DAYS)] + "Wages %.1f silver a day.  Strength %.0f (safe for %d people).\nRecruits training at once: training yard %d, archery range %d. Serving soldiers stand guard at gates and towers." % [
			m.wages(eco), m.strength, int(m.strength * Economy.PEOPLE_PER_SOLDIER), yard, range_room]


# --- Orders tab: arms for the whole town (Ibrahim 25 Dec: one shared screen, not per armoury) ---

## Which workshop job makes a good.
func _maker_of(good: String) -> String:
	for job in Catalog.JOBS:
		if Catalog.JOBS[job].get("out", {}).has(good):
			return job
	return ""


func _build_arms_orders_tab() -> void:
	var col := VBoxContainer.new()
	pages["Orders"] = col
	var note := Label.new()
	note.text = "Arms are made only when ordered. Every workshop of the right kind shares the work; carriers take what is made to the nearest armoury. Make = a one-off order. Keep spare = always keep this many in the armouries (the workshops top it up). Soldiers can only serve with their kit. Shift = 5 at a time."
	note.add_theme_font_size_override("font_size", 12)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD
	note.custom_minimum_size = Vector2(640, 0)
	col.add_child(note)
	for good in Catalog.ORDER_GOODS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var name_label := Label.new()
		name_label.text = Catalog.good_name(good)
		name_label.custom_minimum_size = Vector2(80, 0)
		row.add_child(name_label)
		var have := Label.new()
		have.custom_minimum_size = Vector2(90, 0)
		have.add_theme_font_size_override("font_size", 13)
		row.add_child(have)
		var labels := {"have": have}
		for what in ["make", "keep"]:
			var title := Label.new()
			title.text = "Make" if what == "make" else "Keep spare"
			title.add_theme_font_size_override("font_size", 13)
			row.add_child(title)
			row.add_child(_small_button("-", _change_arms_order.bind(good, what, -1)))
			var count := Label.new()
			count.custom_minimum_size = Vector2(34, 0)
			count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			row.add_child(count)
			row.add_child(_small_button("+", _change_arms_order.bind(good, what, 1)))
			labels[what] = count
		var status := Label.new()
		status.add_theme_font_size_override("font_size", 12)
		row.add_child(status)
		labels["status"] = status
		col.add_child(row)
		_arms_rows[good] = labels
	orders_note = Label.new()
	orders_note.add_theme_font_size_override("font_size", 13)
	orders_note.autowrap_mode = TextServer.AUTOWRAP_WORD
	orders_note.custom_minimum_size = Vector2(640, 0)
	col.add_child(orders_note)


func _change_arms_order(good: String, what: String, step: int) -> void:
	var o: Dictionary = main.estate.orders[good]
	var amount := step * (5 if Input.is_key_pressed(KEY_SHIFT) else 1)
	if what == "make":
		o.make = maxf(float(ceili(o.make - 0.001)) + amount, 0.0)
	else:
		o.keep = maxi(o.keep + amount, 0)
	_update_arms_orders()


func _update_arms_orders() -> void:
	if _arms_rows.is_empty() or not pages["Orders"].visible:
		return
	var eco: Economy = main.economy
	var e: Estate = main.estate
	for good in _arms_rows:
		var row: Dictionary = _arms_rows[good]
		var o: Dictionary = e.orders[good]
		var coming: float = eco.haulage.pending(good)
		row.have.text = "%d in store%s" % [int(e.stock[good]), " +%d coming" % roundi(coming) if coming >= 1.0 else ""]
		row.make.text = str(ceili(o.make - 0.001))
		row.keep.text = str(o.keep)
		var job := _maker_of(good)
		var places := 0
		var working := 0
		for w in eco.workplaces:
			if w.job == job:
				places += 1
				if w.get("workers", 0) > 0:
					working += 1
		var maker: String = Catalog.JOBS[job].name.to_lower() if job != "" else "nobody"
		var needs := PackedStringArray(Catalog.JOBS.get(job, {}).get("in", {}).keys().map(Catalog.good_name)).duplicate()
		var want := eco.order_wanted(good)
		if places == 0:
			row.status.text = "No %s workshop yet: build one (Military)" % maker.trim_suffix("s")
		elif working == 0:
			row.status.text = "%d workshop%s, nobody working: set %s (Jobs)" % [places, "" if places == 1 else "s", maker]
		elif want <= 0.001 and coming >= 1.0:
			row.status.text = "Made: %d being carried to the armoury" % roundi(coming)
		elif want <= 0.001:
			row.status.text = "%d workshop%s resting" % [places, "" if places == 1 else "s"]
		elif eco.short_of.has(job) and eco.made_share.get(job, 1.0) < 0.05:
			row.status.text = "Stopped. " + eco.short_text(job)
		elif eco.short_of.has(job):
			row.status.text = "Slowed (%d%%). " % roundi(eco.made_share[job] * 100.0) + eco.short_text(job)
		else:
			row.status.text = "%d of %d workshop%s making them, from %s" % [working, places, "" if places == 1 else "s", " + ".join(needs).to_lower()]
	var room: float = eco.storage.get("arms", 0.0)
	var kits := eco.kits_for()
	var waiting := PackedStringArray()
	for type in ["man_at_arms", "spearman", "archer"]:
		var short: int = mini(e.jobs[type], eco.soldier_slots) - kits.get(type, 0)
		if short > 0:
			waiting.append("%d %s" % [short, Catalog.JOBS[type].name.to_lower()])
	orders_note.text = "Arms stores hold %d of each kind (camp / manor hall 20, guard room 30, each armoury %d).%s" % [room,
			Blueprints.CATALOG.armoury.storage.arms, ("\nWaiting for their kit: " + ", ".join(waiting)) if not waiting.is_empty() else ""]


# --- Trade tab ------------------------------------------------------------------------

func _build_trade_tab() -> void:
	var col := VBoxContainer.new()
	pages["Trade"] = col
	trade_label = Label.new()
	trade_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	trade_label.custom_minimum_size = Vector2(600, 0)
	col.add_child(trade_label)
	trade_scroll = ScrollContainer.new()
	trade_scroll.custom_minimum_size = Vector2(600, 360)
	trade_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	trade_box = VBoxContainer.new()
	trade_scroll.add_child(trade_box)
	col.add_child(trade_scroll)
	for good in Catalog.GOODS:
		var row := HBoxContainer.new()
		var label := Label.new()
		label.custom_minimum_size = Vector2(330, 0)
		label.add_theme_font_size_override("font_size", 13)
		row.add_child(label)
		row.add_child(_small_button("Buy 10", _trade.bind(good, 10.0)))
		row.add_child(_small_button("Sell 10", _trade.bind(good, -10.0)))
		trade_box.add_child(row)
		_trade_rows[good] = label


func _trade(good: String, amount: float) -> void:
	var done: float = main.economy.trade(good, amount)
	if absf(done) > 0.01:
		toast("%s %d %s" % ["Bought" if done > 0.0 else "Sold", absi(roundi(done)), Catalog.good_name(good).to_lower()])
	_update_trade()


func _update_trade() -> void:
	var eco: Economy = main.economy
	var e: Estate = main.estate
	var here := eco.merchants_here()
	if here:
		trade_label.text = "Merchants are at the market for %d more days. Silver: %d." % [
				Economy.MERCHANT_DAYS - int(e.day) % Estate.DAYS_PER_SEASON, int(e.silver)]
	elif eco.market_ok:
		trade_label.text = "Merchants come for %d days at the start of each season (next in %d days)." % [
				Economy.MERCHANT_DAYS, Estate.DAYS_PER_SEASON - int(e.day) % Estate.DAYS_PER_SEASON]
	else:
		trade_label.text = "No merchants: make a market square (Zone tool) that a path joins to the old road leaving the map."
	trade_scroll.visible = here
	for good in _trade_rows:
		_trade_rows[good].text = "%s: have %d   buy %.1f   sell %.1f" % [Catalog.good_name(good), int(e.stock[good]),
				eco.buy_price(good), eco.sell_price(good)]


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
	var lines := PackedStringArray()
	lines.append("YOUR TERRITORY   %d m x %d m" % [t.world_size(), t.world_size()])
	lines.append("")
	if planning:
		lines.append("Left drag: draw    Right drag: erase")
		lines.append("Walls, palisades, roads: drag a line (bends the way you move first)")
		lines.append("A road across water is a bridge; across a wall, a gate")
		lines.append("Middle drag / WASD: move map    Scroll, pinch or - +: zoom")
		lines.append("[ ]: brush size    R: rotate    Ctrl+Z: undo")
	else:
		lines.append("WASD or middle/right drag: move    Scroll, pinch or - +: zoom")
		lines.append("I: lift the roofs to see inside buildings    Click a villager: who they are")
		lines.append("J: jobs    P: people    K: army    O: orders (arms)    T: trade")
	lines.append("Space: pause / resume    Ctrl+S: save    Ctrl+R: restart with new code")
	lines.append("Tab: %s    H: this help    Esc: close panels" % ("back to the land" if planning else "the planning table"))
	info.text = "\n".join(lines)
	mode_button.text = "Back to the land (Tab)" if planning else "Planning table (Tab)"
	toolbar.visible = planning
	_update_details()
	dock.get_parent().get_parent().visible = not planning  # the planning table needs the room
	orders_panel.visible = not t.projects.is_empty()
	ui_size_label.text = "%d%%" % roundi(main.ui_scale * 100.0)
	_refresh_pieces()
	var bm = main.build_mode
	tool_buttons[bm.tool].button_pressed = true
	brush_label.text = "Brush %d" % bm.brush
	speed_buttons[main.estate.speed_index].button_pressed = true


## The key numbers in the top bar; hovering one tells more.
func _update_top_bar() -> void:
	var e: Estate = main.estate
	var eco: Economy = main.economy
	var food := 0.0
	var food_rate := 0.0
	var food_parts := PackedStringArray()
	for good in Catalog.GOODS:
		if Catalog.GOODS[good].get("eat", false):
			food += e.stock[good]
			food_rate += eco.rates[good]
			if e.stock[good] >= 0.5:
				food_parts.append("%s %d %s" % [Catalog.GOODS[good].name, e.stock[good], _rate_text(eco.rates[good])])
	# Ibrahim 25 Dec: "People 66" read as 66 workers. Two chips: everyone (and homes), and the adults who can work.
	chips.people.text = "People %d (homes %d)" % [e.people(), eco.homes]
	var pr: Progress = main.progress
	chips.people.text = "%s: %s" % [pr.stage_name(), chips.people.text]
	chips.people.tooltip_text = "Everyone: %d children, %d adults, %d elders.\nHomes for %d.\nChildren grow up into adults (about a third of them each year)." % [
			roundi(e.children), e.adults(), roundi(e.elders), eco.homes]
	var eco_days: float = eco.days_to_family()
	chips.people.tooltip_text += "\nNext to move in, %s: %s" % [eco.group_text(), ("in about %d days" % ceili(eco_days)) if eco_days >= 0.0 else "won't come - " + eco.no_family_reason()]
	if pr.next_text() != "":
		chips.people.tooltip_text += "\nNew buildings at the next stage - %s" % pr.next_text()
	chips.workers.text = "Workers %d (%d free)" % [e.adults(), eco.unassigned]
	chips.workers.tooltip_text = "Only adults work: %d adults, %d with a job, %d free.\nFree adults carry goods; give them a job on a building (click it) or the Jobs page (J).\n%d children and %d elders don't work." % [
			e.adults(), e.adults() - eco.unassigned, eco.unassigned, roundi(e.children), roundi(e.elders)]
	chips.workers.add_theme_color_override("font_color", INK)
	chips.mood.text = "Happy %d%%" % roundi(e.satisfaction)
	chips.mood.tooltip_text = "Satisfaction, heading to %d%%.\nAbove 50%% newcomers move in (if there are free homes and food), below 35%% people leave.\nSee People (P)." % roundi(eco.mood)
	chips.mood.add_theme_color_override("font_color", INK if e.satisfaction >= 35.0 else RED_INK)
	chips.silver.text = "Silver %d %s" % [e.silver, _rate_text(eco.silver_rate)]
	chips.silver.tooltip_text = "Tax %s; soldiers' wages %.1f a day" % [Estate.TAX_NAMES[e.tax].to_lower(), eco.military.wages(eco)]
	chips.food.text = "Food %d %s" % [food, _rate_text(food_rate)]
	chips.food.tooltip_text = "\n".join(food_parts) + "\nStores hold %d of each" % eco.storage.food
	chips.food.add_theme_color_override("font_color", INK if eco.needs.food >= 0.99 else RED_INK)
	date_label.text = "%s  -  %s" % [e.date_text(), Catalog.SEASON_WORK[e.season()]]
	if not stores_panel.visible:
		return
	for good in goods_labels:
		var cells: Array = goods_labels[good]
		var have: float = e.stock[good]
		var rate: float = eco.rates[good]
		cells[0].text = Catalog.GOODS[good].name
		cells[1].text = str(int(have))
		cells[2].text = _rate_text(rate)
		var store: String = Catalog.GOODS[good].store
		var tip := "%s: %d (%s a day)\nThe %s stores hold up to %d" % [Catalog.GOODS[good].name, have,
				_rate_text(rate) if _rate_text(rate) != "" else "no change", store, eco.storage_of(good)]
		var short := rate < -0.05 and have < -rate * 10.0  # runs out within ten days
		for label in cells:
			label.modulate.a = 1.0 if have >= 0.5 or absf(rate) >= 0.05 else 0.4  # none: faded
			label.add_theme_color_override("font_color", RED_INK if short else INK)
			label.tooltip_text = tip
	stores_note.text = "Stores hold up to: food %d, goods %d, arms %d of each.  Red = runs out within 10 days." % [
			eco.storage.food, eco.storage.goods, eco.storage.arms]


## The details panel: what the selected building does, its door, workers, cost.
func _update_details() -> void:
	var bm = main.build_mode
	var id: int = bm.selected
	details_panel.visible = id != 0 and not main.territory.piece_cells(id).is_empty()
	if not details_panel.visible:
		return
	details_title.text = main.territory.piece_name(id)
	details_body.text = "\n".join(main.economy.describe_piece(id))
	details_edit.visible = main.rig.planning
	var w: Dictionary = main.economy.workplace_of(id)
	staff_row.visible = not w.is_empty()
	if staff_row.visible:
		staff_label.text = "%d / %d" % [w.get("workers", 0), w.slots]
	details_panel.reset_size()


func _update_warnings() -> void:
	var warnings: PackedStringArray = main.economy.warnings()
	warn_panel.visible = not warnings.is_empty()
	var shown := warnings if _warn_open else warnings.slice(0, SHOWN_WARNINGS)
	warn_label.text = "\n".join(shown)
	warn_more.visible = warnings.size() > SHOWN_WARNINGS
	warn_more.text = "less" if _warn_open else "+%d more" % (warnings.size() - SHOWN_WARNINGS)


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
	orders_scroll.custom_minimum_size.y = mini(t.projects.size() * 46, 420)
	orders_panel.visible = not t.projects.is_empty()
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
	_slow_timer -= delta
	if _slow_timer <= 0.0:
		_slow_timer = 0.25
		_update_top_bar()
		_update_warnings()
		_position_drop_panels()
		_update_labour()
		_update_people()
		_update_army()
		_update_trade()
		_update_arms_orders()
		_update_details()
		_update_orders()
		refresh()  # keep the built / planned counts current while workers build
	var bm_site = main.build_mode
	site_label.visible = bm_site.site_quality >= 0.0
	if site_label.visible:
		var q: float = bm_site.site_quality
		site_label.text = bm_site.site_text
		site_label.add_theme_color_override("font_color", Color(0.15, 0.45, 0.12) if q >= 0.7 else Color(0.7, 0.45, 0.05) if q >= 0.3 else Color(0.7, 0.1, 0.06))
		site_label.position = site_label.get_parent().get_local_mouse_position() + Vector2(28, 20)
	_toast_time = maxf(0.0, _toast_time - delta)
	toast_label.modulate.a = clampf(_toast_time * 2.0, 0.0, 1.0)
	if toolbar.visible:
		var bm = main.build_mode
		var tip := "Hold Shift for a straight line"
		if bm.tool == bm.Tool.SELECT:
			tip = "Pick a tool to plan (1-9), or click a building for its details. Esc: back to Select"
		elif bm.tool in [bm.Tool.WALL, bm.Tool.ROAD, bm.Tool.PALISADE]:
			tip = "Drag from a square: a straight line that bends the way you move first. Let go to plan it"
		elif bm.tool == bm.Tool.FIELD:
			tip = "Field: drag a rectangle. Green = rich soil, brown = poor"
		elif bm.tool == bm.Tool.ZONE:
			tip = "Zone: drag a rectangle of any size; bigger = more room"
		elif bm.tool == bm.Tool.PASTURE:
			tip = "Pasture: drag a rectangle (at least %d x %d). Fence and barn come with it; touching pastures join" % [
					Economy.MIN_PASTURE, Economy.MIN_PASTURE]
		elif bm.placing():
			tip = "Click to place   R: rotate (over a placed piece: turns it)   Right drag: erase"
		elif bm.tool == bm.Tool.DEMOLISH:
			tip = "Paint over built things; workers tear them down (half the stone comes back)"
		elif bm.tool == bm.Tool.ERASE:
			tip = "Erase removes plans that are not built yet"
		hint.text = "%s     %s" % [bm.hover_info, tip]


func _make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 16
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
	# Hover boxes (tooltips): solid parchment with a dark border, easy to read over the land.
	var tip := StyleBoxFlat.new()
	tip.bg_color = Color(0.97, 0.94, 0.86)
	tip.border_color = Color(0.35, 0.27, 0.2)
	tip.set_border_width_all(2)
	tip.set_corner_radius_all(4)
	tip.set_content_margin_all(8)
	tip.shadow_color = Color(0, 0, 0, 0.25)
	tip.shadow_size = 4
	theme.set_stylebox("panel", "TooltipPanel", tip)
	theme.set_color("font_color", "TooltipLabel", INK)
	theme.set_font_size("font_size", "TooltipLabel", 15)
	# Tabs (Jobs, People, Army, Trade): parchment page, tabs like the buttons.
	var page := StyleBoxFlat.new()
	page.bg_color = Color(0.97, 0.94, 0.86)
	page.border_color = Color(0.45, 0.36, 0.26)
	page.set_border_width_all(1)
	page.set_corner_radius_all(4)
	page.set_content_margin_all(8)
	theme.set_stylebox("panel", "TabContainer", page)
	theme.set_stylebox("tab_selected", "TabContainer", pressed)
	theme.set_stylebox("tab_unselected", "TabContainer", normal)
	theme.set_stylebox("tab_hovered", "TabContainer", hover)
	theme.set_color("font_selected_color", "TabContainer", Color(0.97, 0.93, 0.84))
	theme.set_color("font_unselected_color", "TabContainer", INK)
	theme.set_color("font_hovered_color", "TabContainer", INK)
	theme.set_stylebox("fill", "ProgressBar", bar_fill)
	return theme
