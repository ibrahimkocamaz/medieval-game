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

const INK := UiTheme.LIMEWASH  # text (the kit: limewash on iron)
const RED_INK := UiTheme.DANGER_TEXT
const PARCHMENT := UiTheme.IRON
const PAGES := ["Jobs", "People", "Army", "Orders", "Trade"]
const PAGE_ICONS := {"Jobs": ["axe", "How many people do each job"], "People": ["family", "Everyone by name, needs and taxes"],
	"Army": ["shield", "Soldiers, recruits and the levy"], "Orders": ["orders", "Order spears, shields, bows and mail"],
	"Trade": ["scales", "Buy and sell when merchants come"]}
const PAGE_KEYS := {KEY_J: "Jobs", KEY_P: "People", KEY_K: "Army", KEY_O: "Orders", KEY_T: "Trade"}
const SHOWN_WARNINGS := 2
## The build bar's six categories (UI only; BuildMode keeps the tools; numbers are BuildMode.Tool values).
const BUILD_CATS := [
	{"key": "build", "icon": "hammer", "tools": [3], "tip": "Buildings (6)\nHomes, workplaces, the manor. Click to place, R turns it"},
	{"key": "road", "icon": "road", "tools": [4], "tip": "Roads (3)\nDrag a line; [ ] changes the width"},
	{"key": "walls", "icon": "wall", "tools": [9, 0, 1, 2], "tip": "Walls\nPalisades, stone walls, gates and towers"},
	{"key": "farm", "icon": "wheat", "tools": [5, 8], "tip": "Farms\nFields and pastures: drag a rectangle"},
	{"key": "zone", "icon": "flag", "tools": [10], "tip": "Zones (9)\nTraining yards, markets, gardens: drag a rectangle"},
	{"key": "remove", "icon": "demolish", "tools": [6, 7], "tip": "Remove\nErase plans, or demolish what is built"},
]
const TOOL_TIPS := {"Wall": "Drag a line of stone wall", "Palisade": "Drag a line of cheap timber wall",
	"Gate": "Click to set a gate into a wall", "Tower": "Click to place a tower", "Field": "Drag a rectangle. Green = rich soil",
	"Pasture": "Drag a rectangle; fence and barn come with it", "Erase": "Remove plans not built yet",
	"Demolish": "Workers tear down what is built (half comes back)", "Road": "Drag a line", "Building": "Click to place", "Zone": "Drag a rectangle"}

var main
var info: Label
var view_buttons := {}  # "blueprint" / "city" / "lord" -> Button (bottom right, the kit's view switch)
var view_switch: PanelContainer
var lord_follow := false  # Lord view: the camera stays on the lord until the view is moved by hand
var stocks_panel: PanelContainer
var toolbar: PanelContainer
var tool_buttons := {}  # tool -> Button in the tool row above the build bar
var cat_buttons := {}  # build category -> its icon Button
var tool_row: HBoxContainer
var cursor_tag: Label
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
var chips := {}
var rate_labels := {}  # stock key -> its "+N" per month label
var stock_nums := {}  # stock key -> its number label (beside the icon, the change under it)
const STOCK_CHIPS := [["food", "food"], ["timber", "timber"], ["planks", "planks"], ["stone", "stone"], ["iron", "iron"],
		["tools", "tools"], ["silver", "coin"]]  # key number in the top bar -> Label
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
var speed_buttons: Array[Button] = []
var orders_box: VBoxContainer
var orders_scroll: ScrollContainer
var _order_rows: Array[Dictionary] = []  # {id, bar, status}
var _toast_time := 0.0
var _slow_timer := 0.0
var dock: HBoxContainer  # Jobs / People / Army / Trade buttons
var dock_buttons := {}
var page_title: Label
var page_icon: TextureRect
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
var details_panel: BuildingPanel
var person_panel: PersonPanel  # the villager clicked on the land view
var _root: Control


func setup(m) -> void:
	main = m
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.make()
	add_child(root)
	_root = root

	_build_top_bar(root)
	_build_drop_panels(root)

	# Jobs / People / Army / Trade: a row of buttons, bottom left; the open page above it.
	var corner := VBoxContainer.new()
	corner.add_theme_constant_override("separation", 6)
	page_panel = PanelContainer.new()
	page_panel.visible = false
	var page_box := VBoxContainer.new()
	page_panel.add_child(page_box)
	# Title row (the kit: icon, name, close).
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", int(8 * UiTheme.S))
	page_icon = TextureRect.new()
	page_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	page_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	page_icon.custom_minimum_size = Vector2(UiTheme.ICON, UiTheme.ICON) * 1.2
	head.add_child(page_icon)
	page_title = Label.new()
	page_title.add_theme_font_override("font", UiTheme.title_font())
	page_title.add_theme_font_size_override("font_size", UiTheme.TITLE)
	page_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(page_title)
	head.add_child(UiTheme.icon_button("x", "Close (Esc)", func(): open_page(_page), UiTheme.BUTTON * 0.8))
	page_box.add_child(head)
	corner.add_child(page_panel)
	# Icon buttons in an iron bar like the view switch (Ibrahim 25 Dec: the text buttons "look out of place").
	dock = HBoxContainer.new()
	dock.add_theme_constant_override("separation", int(6 * UiTheme.S))
	for name in PAGES:
		var key: String = OS.get_keycode_string(PAGE_KEYS.find_key(name))
		var b := UiTheme.icon_button(PAGE_ICONS[name][0], "%s (%s)\n%s" % [name, key, PAGE_ICONS[name][1]], open_page.bind(name))
		b.toggle_mode = true
		dock.add_child(b)
		dock_buttons[name] = b
	var dock_panel := UiTheme.bar_panel(dock)
	dock_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN  # its own width, not the open page's
	corner.add_child(dock_panel)
	root.add_child(corner)
	corner.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, UiTheme.EDGE)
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

	# The build bar (Ibrahim 25 Dec: "simplify the build section ... hammer icon to open buildings, roads icons, wall
	# icons, delete icons"; the kit: six categories, bottom centre, only on the planning table). A category with more
	# than one tool shows them in a row above the bar; clicking the open category again goes back to Select (Esc).
	toolbar = PanelContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(6 * UiTheme.S))
	var bm_tools = main.build_mode
	for cat in BUILD_CATS:
		var tip: String = cat.tip
		var b := UiTheme.icon_button(cat.icon, tip, _pick_category.bind(cat.key), UiTheme.BUILD_BUTTON)
		b.add_theme_constant_override("icon_max_width", int(UiTheme.BUILD_ICON))
		b.toggle_mode = true
		row.add_child(b)
		cat_buttons[cat.key] = b
	row.add_child(VSeparator.new())
	row.add_child(UiTheme.icon_button("undo", "Undo (Ctrl+Z)", main.build_mode.undo, UiTheme.BUILD_BUTTON))
	toolbar.add_child(row)
	toolbar.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.IRON, UiTheme.RADIUS, 8.0 * UiTheme.S))
	root.add_child(toolbar)
	toolbar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, UiTheme.EDGE)
	toolbar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toolbar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	# Tools of the open category (Walls: palisade, wall, gate, tower ...), as the first row of the picker.
	tool_row = HBoxContainer.new()
	tool_row.add_theme_constant_override("separation", int(6 * UiTheme.S))
	var tool_group := ButtonGroup.new()
	for t in bm_tools.TOOL_ORDER:
		if t == bm_tools.Tool.SELECT:
			continue
		var tb := Button.new()
		tb.text = bm_tools.TOOL_NAMES[t]
		tb.toggle_mode = true
		tb.button_group = tool_group
		tb.focus_mode = Control.FOCUS_NONE
		tb.tooltip_text = "%s (%s)\n%s" % [bm_tools.TOOL_NAMES[t], bm_tools.TOOL_KEYS[bm_tools.TOOL_ORDER.find(t)], TOOL_TIPS.get(bm_tools.TOOL_NAMES[t], "")]
		tb.pressed.connect(main.build_mode.set_tool.bind(t))
		tool_row.add_child(tb)
		tool_buttons[t] = tb
	# The small tag beside the cursor while planning (the kit: size, length, what is wrong).
	cursor_tag = Label.new()
	cursor_tag.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.IRON, 6, 8.0 * UiTheme.S))
	cursor_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor_tag.visible = false
	cursor_tag.top_level = true

	# Piece picker, above the toolbar for the Gate, Tower, Building, Pasture and Zone tools.
	piece_panel = PanelContainer.new()
	piece_col = VBoxContainer.new()
	piece_col.add_child(tool_row)
	category_row = HBoxContainer.new()
	category_row.add_theme_constant_override("separation", 4)
	piece_col.add_child(category_row)
	piece_card = PanelContainer.new()  # Ibrahim 25 Dec: floating and short, not under the menu
	piece_card.top_level = true
	piece_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	piece_card.visible = false
	piece_info = Label.new()
	piece_info.add_theme_font_size_override("font_size", UiTheme.SMALL)
	piece_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	piece_card.add_child(piece_info)
	piece_row = HFlowContainer.new()
	piece_row.custom_minimum_size = Vector2(0, 0)
	piece_row.add_theme_constant_override("h_separation", 6)
	piece_row.add_theme_constant_override("v_separation", 6)
	piece_col.add_child(piece_row)
	root.add_child(piece_card)
	piece_panel.add_child(piece_col)
	piece_panel.visible = false
	root.add_child(piece_panel)
	# Pinned bottom centre, growing up and to both sides: Godot sizes it in its own layout pass, so it never shows
	# a frame at the old size or place (Ibrahim: "box expands for a moment before collapsing").
	piece_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	piece_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	piece_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(cursor_tag)
	main.build_mode.blueprint_changed.connect(_refresh_pieces)


	toast_label = Label.new()
	toast_label.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.IRON, UiTheme.RADIUS, 10.0 * UiTheme.S))
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast_label)
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, bar_bottom + 70.0)

	# Details of the building clicked with the Select tool (planning table, left).
	# The building panel (UI kit section 5): above the view switch, one panel at a time.
	details_panel = BuildingPanel.new(main)
	root.add_child(details_panel)
	# Anchored bottom right, growing up and left, so a size change never makes it jump (laid out in the same frame).
	details_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	details_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	details_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	details_panel.offset_right = -UiTheme.EDGE
	details_panel.offset_bottom = -(UiTheme.EDGE + UiTheme.BAR_H + 10.0)
	details_panel.offset_left = details_panel.offset_right
	details_panel.offset_top = details_panel.offset_bottom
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
	# Top left: the date and the speed (the kit: nothing else there).
	var left := HBoxContainer.new()
	left.add_theme_constant_override("separation", int(6 * UiTheme.S))
	date_label = Label.new()
	date_label.mouse_filter = Control.MOUSE_FILTER_STOP  # tooltip: the season's work
	date_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	date_label.custom_minimum_size = Vector2(0, UiTheme.BUTTON - 8.0 * UiTheme.S)
	left.add_child(date_label)
	left.add_child(_spacer(6 * UiTheme.S))
	var pause := UiTheme.icon_button("pause", "Pause (Space)", main.set_speed.bind(0), UiTheme.BUTTON - 8.0 * UiTheme.S)
	var play := UiTheme.icon_button("play", "Play (x1)", main.set_speed.bind(1), UiTheme.BUTTON - 8.0 * UiTheme.S)
	var fast := UiTheme.icon_button("fast", "Fast (x3)", main.set_speed.bind(2), UiTheme.BUTTON - 8.0 * UiTheme.S)
	var fastest := UiTheme.icon_button("fastest", "Fastest (x10)", main.set_speed.bind(3), UiTheme.BUTTON - 8.0 * UiTheme.S)
	for b in [pause, play, fast, fastest]:
		b.toggle_mode = true
		left.add_child(b)
	speed_buttons = [pause, play, fast, fastest]
	top_bar = UiTheme.bar_panel(left)
	root.add_child(top_bar)
	top_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, UiTheme.EDGE)

	# Top centre: the people (everyone, free workers, homes, happiness).
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", int(10 * UiTheme.S))
	for pair in [["people", "family"], ["workers", "person"], ["homes", "home"], ["mood", "heart"]]:
		var b := UiTheme.stat(pair[1], open_page.bind("People"))
		mid.add_child(b)
		chips[pair[0]] = b
	var centre := UiTheme.bar_panel(mid)
	root.add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, UiTheme.EDGE)
	centre.grow_horizontal = Control.GROW_DIRECTION_BOTH

	# Top right: the main stocks, each with its change per month (Ibrahim 25 Dec: "i want to see if we are going plus
	# or minus. also add other resources like stone, iron"); clicking opens every good (Stores, G).
	var right := HBoxContainer.new()
	right.add_theme_constant_override("separation", int(8 * UiTheme.S))
	for pair in STOCK_CHIPS:
		# Icon, then the number with its change per month under it (two small lines keep the bar narrow).
		var b := UiTheme.stat(pair[1], toggle_stores)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", -int(4 * UiTheme.S))
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		var n := Label.new()
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var r := Label.new()
		r.add_theme_font_size_override("font_size", int(14 * UiTheme.S))
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(n)
		col.add_child(r)
		b.add_child(col)
		right.add_child(b)
		chips[pair[0]] = b
		stock_nums[pair[0]] = n
		rate_labels[pair[0]] = r
	stores_button = chips.food
	stocks_panel = UiTheme.bar_panel(right)
	root.add_child(stocks_panel)
	stocks_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, UiTheme.EDGE)
	stocks_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN

	# Bottom right: the view switch (Blueprint / City / Lord), then the roofs and the menu.
	var views := HBoxContainer.new()
	views.add_theme_constant_override("separation", int(6 * UiTheme.S))
	var group := ButtonGroup.new()
	for v in [["blueprint", "grid", "Blueprint (Tab)\nThe planning table: draw what to build"],
			["city", "home", "City (Tab)\nThe land as it is"], ["lord", "crown", "Lord\nFollow the lord around his manor"]]:
		var b := UiTheme.icon_button(v[1], v[2], set_view.bind(v[0]))
		b.toggle_mode = true
		b.button_group = group
		views.add_child(b)
		view_buttons[v[0]] = b
	views.add_child(VSeparator.new())
	interiors_button = UiTheme.icon_button("cube", "Interiors (I)\nLift the roofs to see inside", func(): main.interior_view.toggle())
	interiors_button.toggle_mode = true
	main.interior_view.toggled.connect(func(on): interiors_button.set_pressed_no_signal(on))
	views.add_child(interiors_button)
	views.add_child(UiTheme.icon_button("help", "Help (H)\nKeys and controls", toggle_help))
	views.add_child(UiTheme.icon_button("menu", "Menu\nSave, interface size, new start", func(): _show_only(menu_panel)))
	view_switch = UiTheme.bar_panel(views)
	root.add_child(view_switch)
	view_switch.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, UiTheme.EDGE)
	view_switch.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	view_switch.grow_vertical = Control.GROW_DIRECTION_BEGIN
	main.rig.panned.connect(func(): if lord_follow: lord_follow = false; refresh())


## The kit's view switch. Lord: the land view with the camera on the lord (no build bar).
func set_view(view: String) -> void:
	lord_follow = view == "lord"
	if lord_follow:
		main.rig.view_height = minf(main.rig.view_height, 45.0)  # close enough to see him
	if (view == "blueprint") != main.rig.planning:
		main.toggle_planning()
	refresh()


## One panel at a time (the kit): opens this one, closes the others of its kind (or closes it if open).
func _show_only(panel: Control) -> void:
	var open := not panel.visible
	for p in [menu_panel, help_panel, stores_panel]:
		p.visible = false
	panel.visible = open
	if open and main.build_mode.selected != 0:
		main.build_mode.select(0)  # one panel at a time (the kit)
	_position_drop_panels()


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
		head.add_theme_font_size_override("font_size", UiTheme.SMALL)
		head.add_theme_color_override("font_color", UiTheme.MUTED)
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
				label.add_theme_font_size_override("font_size", UiTheme.SMALL)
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
	stores_note.add_theme_font_size_override("font_size", UiTheme.SMALL)
	stores_col.add_child(stores_note)
	stores_panel.add_child(stores_col)
	stores_panel.visible = false
	root.add_child(stores_panel)

	warn_panel = PanelContainer.new()
	warn_panel.add_theme_stylebox_override("panel", _style(UiTheme.IRON, 6, Vector4(12, 6, 12, 6), UiTheme.MADDER))
	var warn_row := HBoxContainer.new()
	warn_label = Label.new()
	warn_label.add_theme_color_override("font_color", RED_INK)
	warn_label.add_theme_font_size_override("font_size", UiTheme.SMALL)
	# A fixed width (text wraps): a new warning never makes the box jump sideways (Ibrahim: "so jumpy").
	warn_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warn_label.custom_minimum_size.x = 620.0 * UiTheme.S
	warn_row.add_child(warn_label)
	warn_more = _small_button("more", func(): _warn_open = not _warn_open; _update_warnings())
	warn_more.add_theme_font_size_override("font_size", UiTheme.SMALL)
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


## Keeps everything that hangs under the top bar just below it (the goods row may wrap
## onto a second line on a narrow window) and the warnings centred.
func _position_drop_panels() -> void:
	bar_bottom = top_bar.get_rect().end.y
	for panel in [orders_panel, person_panel]:
		panel.offset_top = bar_bottom + 10.0
	# Menu, help and the building panel open above the view switch (bottom right), the stores under the stocks.
	for panel in [help_panel, menu_panel]:
		panel.reset_size()
		panel.position = Vector2(_root.size.x - panel.size.x - UiTheme.EDGE, view_switch.get_rect().position.y - panel.size.y - 10.0)
	stores_panel.reset_size()
	stores_panel.position = Vector2(_root.size.x - stores_panel.size.x - UiTheme.EDGE, stocks_panel.get_rect().end.y + 6.0)
	var top := bar_bottom + 6.0
	if stores_panel.visible:
		top = stores_panel.get_rect().end.y + 6.0
	warn_panel.reset_size()
	warn_panel.position = Vector2((_root.size.x - warn_panel.size.x) / 2.0, top)
	toast_label.offset_top = bar_bottom + 70.0


func toggle_stores() -> void:
	_show_only(stores_panel)
	_update_top_bar()


func toggle_help() -> void:
	_show_only(help_panel)


## Opens a page (Jobs, People, Army, Trade) at the bottom left, or closes it if it is open.
func open_page(name: String) -> void:
	_page = "" if _page == name else name
	for n in PAGES:
		pages[n].visible = n == _page
		dock_buttons[n].set_pressed_no_signal(n == _page)
	page_panel.visible = _page != ""
	if _page != "":
		page_title.text = _page
		page_icon.texture = UiTheme.icon(PAGE_ICONS[_page][0])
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


## The tools of a build category that are open (Progress).
func _open_tools(cat: Dictionary) -> Array:
	var bm = main.build_mode
	return cat.tools.filter(func(t): return main.progress.tool_open(bm.TOOL_PLANS[t]))


func _cat_of(tool: int) -> Dictionary:
	for cat in BUILD_CATS:
		if tool in cat.tools:
			return cat
	return {}


## A build category's icon: its first open tool, or back to Select when it is already open.
func _pick_category(key: String) -> void:
	var bm = main.build_mode
	var cat: Dictionary = {}
	for c in BUILD_CATS:
		if c.key == key:
			cat = c
	if _cat_of(bm.tool).get("key", "") == key:
		bm.set_tool(bm.Tool.SELECT)
	elif not _open_tools(cat).is_empty():
		bm.set_tool(_open_tools(cat)[0])
	refresh()


## A stage opened (Progress): show the new tools and pieces.
func refresh_build_menu() -> void:
	var bm = main.build_mode
	for t in tool_buttons:
		tool_buttons[t].visible = main.progress.tool_open(bm.TOOL_PLANS[t])
	for cat in BUILD_CATS:
		cat_buttons[cat.key].visible = not _open_tools(cat).is_empty()
	bm.fix_blueprints()
	_piece_menu = ""
	refresh()


func _refresh_pieces() -> void:
	var bm = main.build_mode
	var cat_tools := _open_tools(_cat_of(bm.tool)) if not _cat_of(bm.tool).is_empty() else []
	tool_row.visible = cat_tools.size() > 1
	for t in tool_buttons:
		tool_buttons[t].visible = t in cat_tools
	piece_panel.visible = main.rig.planning and (bm.picks_piece() or tool_row.visible)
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
			child.get_parent().remove_child(child)  # out at once: no frame with old + new rows (jumpy)
			child.queue_free()
		category_row.visible = plan == Territory.Plan.BUILDING
		piece_row.visible = bm.picks_piece()
		if category_row.visible:
			for c in Blueprints.CATEGORIES:
				var open: Array = Blueprints.CATEGORIES[c].filter(pr.piece_open)
				if open.is_empty():
					continue  # nothing in this group is shown yet (Progress)
				var cb := _small_button(c, bm.set_blueprint.bind(open[0]))
				cb.toggle_mode = true
				cb.set_pressed_no_signal(c == category)
				cb.add_theme_font_size_override("font_size", UiTheme.SMALL)
				category_row.add_child(cb)
		var group := ButtonGroup.new()
		var keys: Array = Blueprints.CATEGORIES[category] if category != "" else Blueprints.ORDER.get(plan, []) if bm.picks_piece() else []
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
			b.add_theme_font_size_override("font_size", UiTheme.SMALL)
			b.custom_minimum_size = Vector2(0, 30)
			b.toggle_mode = true
			b.button_group = group
			b.set_meta("key", key)
			b.mouse_entered.connect(_hover_piece.bind(key, b))
			b.mouse_exited.connect(_hover_piece.bind("", null))
			piece_row.add_child(b)
	# As wide as its buttons (wrapping only past 1400 px), so the picker never has an empty half.
	var row_w := 0.0
	for b in piece_row.get_children():
		row_w += b.get_combined_minimum_size().x + 6.0
	piece_row.custom_minimum_size.x = minf(row_w, 1400.0)
	for b in piece_row.get_children():
		if b.has_meta("key"):
			b.set_pressed_no_signal(b.get_meta("key") == bm.current_blueprint())
	_fit_piece_panel()
	_fit_piece_panel.call_deferred()  # again once the new buttons are measured, still before drawing


## Sizes the picker to its buttons, centred above the build bar (offsets from its bottom-centre anchor).
func _fit_piece_panel() -> void:
	var m := piece_panel.get_combined_minimum_size()
	piece_panel.offset_bottom = toolbar.get_rect().position.y - _root.size.y - 8.0
	piece_panel.offset_top = piece_panel.offset_bottom - m.y
	piece_panel.offset_left = -m.x / 2.0
	piece_panel.offset_right = m.x / 2.0


func _hover_piece(key: String, button: Control) -> void:
	_piece_hover = key
	piece_card.visible = key != "" and Blueprints.CATALOG.has(key)
	if not piece_card.visible:
		return
	piece_info.text = _piece_card_text(key)
	_place_piece_card(button)
	_place_piece_card.call_deferred(button)  # again once the new text is measured, before drawing


func _place_piece_card(button: Control) -> void:
	if not piece_card.visible or not is_instance_valid(button):
		return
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
		var fam := Families.living_spaces(key)
		parts.append("Home for %d %s (%d people)" % [fam, "family" if fam == 1 else "families", Families.people(fam)])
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


func _style(color: Color, radius: int, margins := Vector4(12, 12, 12, 12), border := UiTheme.IRON_HOVER) -> StyleBoxFlat:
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
	note.text = "How many FAMILIES do each job (1 family = 3 people). - / + by 1 family (Shift: 5), All = every place. Jobs appear when you build their workplace."
	note.add_theme_font_size_override("font_size", UiTheme.SMALL)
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
	other_label.add_theme_font_size_override("font_size", UiTheme.SMALL)
	col.add_child(other_label)


## The jobs worth showing: those with places, or people chosen for them (soldiers are on the Army tab).
func _visible_jobs() -> Array:
	var eco: Economy = main.economy
	return Catalog.JOB_ORDER.filter(func(job): return not Catalog.is_soldier(job) and \
			(job == "farmer" or job == "builder" or eco.slots[job] > 0 or main.estate.jobs[job] > 0))


func _rebuild_labour() -> void:
	for child in labour_box.get_children():
		child.get_parent().remove_child(child)  # out at once: no frame with old + new rows (jumpy)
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
		status.add_theme_font_size_override("font_size", UiTheme.SMALL)
		row.add_child(status)
		labour_box.add_child(row)
		_labour_rows[job] = {"count": count, "status": status}
	labour_scroll.custom_minimum_size.y = mini(_shown_jobs.size() * 40, 400)  # as tall as its rows, up to a limit
	page_panel.reset_size()
	_update_labour()


func _change_job(job: String, step: int) -> void:
	var e: Estate = main.estate
	var amount := step * (5 if Input.is_key_pressed(KEY_SHIFT) and absi(step) == 1 else 1)
	var places: int = -1 if job == "builder" else main.economy.slots[job]  # builders: any number, used when needed
	var before: int = e.jobs[job]
	e.set_job(job, e.jobs[job] + amount, places)
	if amount > 0 and e.jobs[job] == before:
		toast("No free families" if e.assigned() >= e.families else "All places are taken")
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
		var text := "%d / %d families working (%d people)" % [eco.workers[job], places, Families.people(eco.workers[job])]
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
	other_label.text = "%d families (%d people): %d with a job, %d free (they build and carry goods). Each place is 1 family of 3." % [
			e.families, e.people(), e.families - eco.unassigned, eco.unassigned]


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
	# Every family (no names: Ibrahim 25 Dec); click one to go to them.
	var head := Label.new()
	head.text = "Families (click one to go to them)"
	head.add_theme_font_size_override("font_size", UiTheme.SMALL)
	head.add_theme_color_override("font_color", UiTheme.MUTED)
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
	var fams := folk.families()  # family id -> one of its figures
	var ids := []
	for hid in fams:
		ids.append(fams[hid].id)
	ids.sort()
	if ids != _folk_ids:
		_folk_ids = ids
		for child in folk_list.get_children():
			child.get_parent().remove_child(child)  # out at once: no frame with old + new rows (jumpy)
			child.queue_free()
		for id in ids:
			var b := Button.new()
			b.flat = true
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.focus_mode = Control.FOCUS_NONE
			b.add_theme_font_size_override("font_size", UiTheme.SMALL)
			var slim := StyleBoxEmpty.new()
			slim.content_margin_left = 6
			slim.content_margin_top = 2
			slim.content_margin_bottom = 2
			var slim_hover := StyleBoxFlat.new()
			slim_hover.bg_color = UiTheme.IRON_HOVER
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
		var where: String = main.territory.piece_name(p.home) if p.home != 0 else "no home"
		var work: String = ("  -  works at " + main.territory.piece_name(p.work)) if p.work != 0 else ""
		rows[k].text = "%s  -  lives in %s%s" % [folk.full_name(id), where, work]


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
	population_label.text = "%d people (%d families of 3).  Homes for %d people." % [
			e.people(), e.families, Families.people(eco.spaces)]
	mood_label.text = "Approval %d%% (heading to %d%%). %s" % [roundi(e.satisfaction), roundi(eco.mood), _settlers_text(eco)]
	mood_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	mood_label.custom_minimum_size = Vector2(580, 0)
	for need in _need_rows:
		var v: float = eco.needs[need]
		_need_rows[need].bar.value = v
		_need_rows[need].label.add_theme_color_override("font_color", INK if v >= 0.6 else UiTheme.DANGER_TEXT)
	tax_buttons[e.tax].set_pressed_no_signal(true)


# --- Army tab -------------------------------------------------------------------------

func _build_army_tab() -> void:
	army_box = VBoxContainer.new()
	pages["Army"] = army_box
	var note := Label.new()
	note.text = "Retinue: full-time, paid soldiers. They need places in barracks, their kit, and a training ground (training yard; archers: archery range) where new recruits train %d days before they serve. Levy: villagers who keep their job and fight when called." % int(Military.RECRUIT_DAYS)
	note.add_theme_font_size_override("font_size", UiTheme.SMALL)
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
		status.add_theme_font_size_override("font_size", UiTheme.SMALL)
		row.add_child(status)
		army_box.add_child(row)
		_army_rows[type] = {"count": count, "status": status}
	call_button = _small_button("Call up the levy", func(): main.estate.levy_called = not main.estate.levy_called)
	call_button.toggle_mode = true
	call_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	army_box.add_child(call_button)
	army_label = Label.new()
	army_label.add_theme_font_size_override("font_size", UiTheme.SMALL)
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
	note.add_theme_font_size_override("font_size", UiTheme.SMALL)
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
		have.add_theme_font_size_override("font_size", UiTheme.SMALL)
		row.add_child(have)
		var labels := {"have": have}
		for what in ["make", "keep"]:
			var title := Label.new()
			title.text = "Make" if what == "make" else "Keep spare"
			title.add_theme_font_size_override("font_size", UiTheme.SMALL)
			row.add_child(title)
			row.add_child(_small_button("-", _change_arms_order.bind(good, what, -1)))
			var count := Label.new()
			count.custom_minimum_size = Vector2(34, 0)
			count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			row.add_child(count)
			row.add_child(_small_button("+", _change_arms_order.bind(good, what, 1)))
			labels[what] = count
		var status := Label.new()
		status.add_theme_font_size_override("font_size", UiTheme.SMALL)
		row.add_child(status)
		labels["status"] = status
		col.add_child(row)
		_arms_rows[good] = labels
	orders_note = Label.new()
	orders_note.add_theme_font_size_override("font_size", UiTheme.SMALL)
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
		label.add_theme_font_size_override("font_size", UiTheme.SMALL)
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
	if planning:
		lord_follow = false
	var view := "blueprint" if planning else "lord" if lord_follow else "city"
	for v in view_buttons:
		view_buttons[v].set_pressed_no_signal(v == view)
	toolbar.visible = planning
	_update_details()
	dock.get_parent().get_parent().visible = not planning  # the planning table needs the room
	orders_panel.visible = not t.projects.is_empty()
	ui_size_label.text = "%d%%" % roundi(main.ui_scale * 100.0)
	_refresh_pieces()
	var bm = main.build_mode
	var open_cat: String = _cat_of(bm.tool).get("key", "")
	for k in cat_buttons:
		cat_buttons[k].set_pressed_no_signal(k == open_cat)
	for tool in tool_buttons:
		tool_buttons[tool].set_pressed_no_signal(tool == bm.tool)
	for k in speed_buttons.size():
		speed_buttons[k].set_pressed_no_signal(k == main.estate.speed_index)


## The tag beside the cursor on the planning table: size / length / what is wrong, and how good the site is.
func _update_cursor_tag() -> void:
	var bm = main.build_mode
	var text: String = bm.hover_info if main.rig.planning and bm.tool != bm.Tool.SELECT else ""
	if bm.site_quality >= 0.0 and bm.site_text != "":
		text += ("\n" if text != "" else "") + bm.site_text
	cursor_tag.visible = text != "" and get_viewport().gui_get_hovered_control() == null
	if not cursor_tag.visible:
		return
	cursor_tag.text = text
	var bad: bool = text.contains("first") or text.contains("can't") or text.contains("Can't") or text.contains("not ")
	cursor_tag.add_theme_color_override("font_color", UiTheme.DANGER_TEXT if bad else UiTheme.LIMEWASH)
	cursor_tag.reset_size()
	var screen := get_viewport().get_visible_rect().size
	var at := get_viewport().get_mouse_position() + Vector2(24, 24) * UiTheme.S
	at.x = minf(at.x, screen.x - cursor_tag.size.x - 8.0)
	at.y = minf(at.y, toolbar.get_global_rect().position.y - cursor_tag.size.y - 8.0)  # never over the build bar
	cursor_tag.global_position = at


## Danger text colour on a stat only when the player must act.
func _tint(b: Button, bad: bool) -> void:
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, UiTheme.DANGER_TEXT if bad else UiTheme.LIMEWASH)


## The stocks show their number in their own label (with the change under it): the button keeps only the icon,
## the tooltip and the click, and is sized to hold the icon and the two lines.
func _sync_stock_items() -> void:
	for pair in STOCK_CHIPS:
		var b: Button = chips[pair[0]]
		var n: Label = stock_nums[pair[0]]
		if b.text != "":
			n.text = b.text
			b.text = ""
		n.add_theme_color_override("font_color", b.get_theme_color("font_color"))
		var col: Control = n.get_parent()
		var icon_w := UiTheme.ICON + 14.0 * UiTheme.S
		var w := maxf(n.get_minimum_size().x, rate_labels[pair[0]].get_minimum_size().x)
		col.position = Vector2(icon_w, 0)
		col.size = Vector2(w, b.size.y)
		b.custom_minimum_size.x = maxf(b.custom_minimum_size.x, icon_w + w + 6.0 * UiTheme.S)


## Top-bar boxes never shrink back (Ibrahim 25 Dec: "the ui is so jumpy"): each keeps the widest it has been, so a
## number going 99 -> 100 -> 99 doesn't push its neighbours to and fro.
func _keep_widths() -> void:
	for key in chips:
		var b: Control = chips[key]
		b.custom_minimum_size.x = maxf(b.custom_minimum_size.x, b.get_minimum_size().x)
	for key in rate_labels:
		var l: Control = rate_labels[key]
		l.custom_minimum_size.x = maxf(l.custom_minimum_size.x, l.get_minimum_size().x)


## The change per month beside a stock: "+120" (quiet green) or "-45" (muted; danger colour when it runs out
## within a month).
func _show_rate(key: String, per_day: float) -> void:
	var l: Label = rate_labels.get(key)
	if l == null:
		return
	var month := per_day * Estate.DAYS_PER_MONTH
	if absf(month) < 0.5:
		l.text = ""  # the label keeps its room, so nothing beside it moves
		return
	l.text = "%+d" % roundi(month)
	var have: float = main.estate.silver if key == "silver" else (main.estate.stock.get(key, 0.0) if key != "food" else -1.0)
	var low := month < 0.0 and have >= 0.0 and have < -month
	l.add_theme_color_override("font_color", UiTheme.GOOD_TEXT if month > 0.0 else (UiTheme.DANGER_TEXT if low else UiTheme.MUTED))


## Next month's settlers in words, e.g. "Next month: 2 families move in".
func _settlers_text(eco: Economy) -> String:
	var n := eco.settlers_next()
	if n > 0:
		return "Next month: %d people move in (%d %s)" % [Families.people(n), n, "family" if n == 1 else "families"]
	if n < 0:
		return "Next month: %d people leave (approval under 25%%)" % Families.people(-n)
	var why := eco.no_family_reason()
	return "Next month: nobody new" + (" - " + why if why != "" else "")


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
	# The kit: icon + number, words only in the tooltips. Red only when the player must act.
	var pr: Progress = main.progress
	var eco_days: float = eco.days_to_family()
	chips.people.text = str(e.people())  # Ibrahim: count people one by one, not as families
	chips.people.tooltip_text = "People - %s\n%d people (%d families of 3).\n%s (in %d days)" % [
			pr.stage_name(), e.people(), e.families, _settlers_text(eco), ceili(eco_days)]
	if pr.next_text() != "":
		chips.people.tooltip_text += "\nNext stage - %s" % pr.next_text()
	chips.workers.text = "Free %d" % Families.people(eco.unassigned)  # Ibrahim: free people one by one, not as families
	chips.workers.tooltip_text = "Free people (no job)\n%d people in %d families without a job; they build and carry goods.\nClick a building and press + to give it a family (3 people)." % [Families.people(eco.unassigned), eco.unassigned]
	_tint(chips.workers, eco.unassigned == 0 and e.families > 0)
	chips.homes.text = "%d / %d" % [Families.people(mini(e.families, eco.spaces)), Families.people(eco.spaces)]
	chips.homes.tooltip_text = "Homes: people housed / room for\n%s\nA cottage holds 3 people (1 family), a house 6 (2 families)." % (
			"%d people without a home" % Families.people(e.families - eco.spaces) if e.families > eco.spaces else "Room for %d more" % Families.people(eco.spaces - e.families))
	_tint(chips.homes, e.families > eco.spaces)
	chips.mood.text = "%d%%" % roundi(e.satisfaction)
	chips.mood.tooltip_text = "Approval, heading to %d%%\nEach month: 75%%+ brings 2 families, 50%%+ 1, under 25%% one leaves." % roundi(eco.mood)
	_tint(chips.mood, e.satisfaction < 35.0)
	chips.food.text = "%d" % food
	chips.food.tooltip_text = "Food (G: all goods)  %s a month\n" % (_rate_text(food_rate * Estate.DAYS_PER_MONTH) if _rate_text(food_rate) != "" else "no change") + "\n".join(food_parts) + "\nStores hold %d of each" % eco.storage.food
	_tint(chips.food, eco.needs.food < 0.99 or (food_rate < 0.0 and food < -food_rate * 10.0))
	_show_rate("food", food_rate)
	_show_rate("silver", eco.silver_rate)
	for good in ["timber", "planks", "stone", "iron", "tools"]:
		var rate: float = eco.rates[good]
		_show_rate(good, rate)
		chips[good].text = "%d" % e.stock[good]
		chips[good].tooltip_text = "%s (G: all goods)  %s a month" % [Catalog.GOODS[good].name, _rate_text(rate * Estate.DAYS_PER_MONTH) if _rate_text(rate) != "" else "no change"]
		_tint(chips[good], rate < -0.05 and e.stock[good] < -rate * 10.0)
	chips.silver.text = "%d" % e.silver
	chips.silver.tooltip_text = "Silver  %s a month\nTax %s; soldiers' wages %.0f a month" % [_rate_text(eco.silver_rate * Estate.DAYS_PER_MONTH) if _rate_text(eco.silver_rate) != "" else "no change",
			Estate.TAX_NAMES[e.tax].to_lower(), eco.military.wages(eco) * Estate.DAYS_PER_MONTH]
	_sync_stock_items()
	_keep_widths()
	_tint(chips.silver, eco.silver_rate < 0.0 and e.silver < -eco.silver_rate * 10.0)
	var d := int(e.day)
	date_label.text = "%d %s, Year %d" % [d % Estate.DAYS_PER_MONTH + 1, e.month_name(), e.year()]
	date_label.tooltip_text = "%s\nSeason's work: %s" % [e.date_text(), Catalog.SEASON_WORK[e.season()]]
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


## The building panel follows the selected piece; opening it closes the menu, help and stores.
func _update_details() -> void:
	if details_panel == null:
		return
	var id: int = main.build_mode.selected
	var was := details_panel.visible
	details_panel.show_piece(id)
	if details_panel.visible and not was:
		for p in [menu_panel, help_panel, stores_panel]:
			p.visible = false
	_position_drop_panels()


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
		child.get_parent().remove_child(child)  # out at once: no frame with old + new rows (jumpy)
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
		status.add_theme_font_size_override("font_size", UiTheme.SMALL)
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
		r.status.add_theme_color_override("font_color", UiTheme.DANGER_TEXT if status.begins_with("Needs") else INK)


func _process(delta: float) -> void:
	if main == null:
		return
	if lord_follow and main.lord_view != null and main.lord_view.present():
		main.rig.target = main.lord_view.pos  # Lord view: the camera walks with him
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
	_toast_time = maxf(0.0, _toast_time - delta)
	toast_label.modulate.a = clampf(_toast_time * 2.0, 0.0, 1.0)
	_update_cursor_tag()


