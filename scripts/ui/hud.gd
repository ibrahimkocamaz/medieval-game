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
var piece_panel: PanelContainer  # choose which gate / tower / building to place
var piece_row: HFlowContainer
var _piece_tool := -1
var date_label: Label
var stores_label: Label
var people_label: Label
var warning_label: Label
var site_label: Label  # big efficiency readout beside the mouse while placing a workplace
var speed_buttons: Array[Button] = []
var orders_box: VBoxContainer
var orders_scroll: ScrollContainer
var orders_empty: Label
var _order_rows: Array[Dictionary] = []  # {id, bar, status}
var _toast_time := 0.0
var _slow_timer := 0.0
var labour_box: VBoxContainer
var labour_panel: PanelContainer  # the tabs: Jobs, People, Army, Trade
var tabs: TabContainer
var time_panel: PanelContainer
var orders_panel: PanelContainer
var money_label: Label
var _labour_rows := {}  # job -> {"count": Label, "status": Label}
var _shown_jobs: Array = []
var other_label: Label
var people_tab: VBoxContainer
var _need_rows := {}  # need -> {"bar", "label"}
var population_label: Label
var mood_label: Label
var tax_buttons: Array[Button] = []
var army_box: VBoxContainer
var _army_rows := {}  # soldier type -> {"count", "status", "drill": [Button]}
var army_label: Label
var call_button: Button
var trade_box: VBoxContainer
var trade_label: Label
var _trade_rows := {}  # good -> Label
var reset_dialog: ConfirmationDialog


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
	var info_col := VBoxContainer.new()
	info = Label.new()
	info_col.add_child(info)
	var reset := _small_button("New start (back to the starting lordship)", func(): reset_dialog.popup_centered())
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	info_col.add_child(reset)
	info_panel.add_child(info_col)
	root.add_child(info_panel)
	reset_dialog = ConfirmationDialog.new()
	reset_dialog.title = "New start"
	reset_dialog.dialog_text = "Start again from the starting lordship?\nEverything built since will be gone."
	reset_dialog.ok_button_text = "Start again"
	reset_dialog.confirmed.connect(main.reset_game)
	root.add_child(reset_dialog)

	# Clock and speed, top centre.
	time_panel = PanelContainer.new()
	var time_box := VBoxContainer.new()
	var time_row := HBoxContainer.new()
	time_row.add_theme_constant_override("separation", 6)
	date_label = Label.new()
	date_label.custom_minimum_size = Vector2(200, 0)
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
	money_label = Label.new()
	money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	time_box.add_child(money_label)
	stores_label = Label.new()
	stores_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stores_label.add_theme_font_size_override("font_size", 14)
	time_box.add_child(stores_label)
	warning_label = Label.new()
	warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning_label.add_theme_color_override("font_color", Color(0.65, 0.12, 0.08))
	warning_label.visible = false
	time_box.add_child(warning_label)

	# Tabs, bottom left: Jobs, People, Army, Trade.
	labour_panel = PanelContainer.new()
	tabs = TabContainer.new()
	tabs.custom_minimum_size = Vector2(620, 0)
	labour_panel.add_child(tabs)
	root.add_child(labour_panel)
	_build_jobs_tab()
	_build_people_tab()
	_build_army_tab()
	_build_trade_tab()
	labour_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	labour_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN  # grows upwards
	time_panel.add_child(time_box)
	root.add_child(time_panel)
	time_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 16)

	# Orders list, right side: workers build the top order first.
	orders_panel = PanelContainer.new()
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
	scroll.custom_minimum_size = Vector2(380, 0)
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

	# Piece picker, shown above the toolbar for the Gate, Tower and Building tools.
	piece_panel = PanelContainer.new()
	piece_row = HFlowContainer.new()
	piece_row.custom_minimum_size = Vector2(960, 0)  # wraps onto a second row when there are many pieces
	piece_row.add_theme_constant_override("h_separation", 6)
	piece_row.add_theme_constant_override("v_separation", 6)
	piece_panel.add_child(piece_row)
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
	root.add_child(toast_label)
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 170)

	main.build_mode.tool_changed.connect(func(_t): refresh())
	main.build_mode.brush_changed.connect(func(_s): refresh())
	main.build_mode.message.connect(toast)
	main.territory.projects_changed.connect(_rebuild_orders)
	_rebuild_orders()
	refresh()


func _refresh_pieces() -> void:
	var bm = main.build_mode
	piece_panel.visible = main.rig.planning and bm.picks_piece()
	if not piece_panel.visible:
		return
	if _piece_tool != bm.tool:
		_piece_tool = bm.tool
		for child in piece_row.get_children():
			child.queue_free()
		if bm.placing():
			var rotate := _small_button("Rotate (R)", func(): bm.rotation = (bm.rotation + 1) % 4; bm.blueprint_changed.emit())
			piece_row.add_child(rotate)
			piece_row.add_child(VSeparator.new())
		else:
			var note := Label.new()
			note.text = "Animals:" if bm.tool == bm.Tool.PASTURE else "Zone:"
			piece_row.add_child(note)
		var group := ButtonGroup.new()
		for key in Blueprints.ORDER[bm.TOOL_PLANS[bm.tool]]:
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
			piece_row.add_child(b)
	for b in piece_row.get_children():
		if b.has_meta("key"):
			b.set_pressed_no_signal(b.get_meta("key") == bm.current_blueprint())
	piece_panel.reset_size()
	piece_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 112)


## Change per day, kept short: "+29", "-3.5", or "" when nothing changes.
## On narrower screens the orders panel would cover the end of the top panel: move it below.
func _keep_orders_clear() -> void:
	var top := 68.0
	var t := time_panel.get_rect()
	if orders_panel.get_rect().position.x < t.end.x + 8.0:
		top = t.end.y + 10.0
	orders_panel.offset_top = top
	orders_panel.offset_bottom = top + orders_panel.size.y


func _rate_text(per_day: float) -> String:
	if absf(per_day) < 0.05:
		return ""
	return ("%+.0f" if absf(per_day) >= 10.0 else "%+.1f") % per_day


# --- Jobs tab -------------------------------------------------------------------------

func _build_jobs_tab() -> void:
	var col := VBoxContainer.new()
	col.name = "Jobs"
	var note := Label.new()
	note.text = "How many villagers do what. - / + by 1 (Shift: 5), All = every place. Jobs appear when you build their workplace."
	note.add_theme_font_size_override("font_size", 12)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD
	note.custom_minimum_size = Vector2(600, 0)
	col.add_child(note)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(600, 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	labour_box = VBoxContainer.new()
	labour_box.add_theme_constant_override("separation", 2)
	scroll.add_child(labour_box)
	col.add_child(scroll)
	other_label = Label.new()
	other_label.add_theme_font_size_override("font_size", 13)
	col.add_child(other_label)
	tabs.add_child(col)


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
	other_label.text = "Unassigned (carrying goods): %d of %d adults" % [eco.unassigned, e.adults()]


# --- People tab -----------------------------------------------------------------------

func _build_people_tab() -> void:
	people_tab = VBoxContainer.new()
	people_tab.name = "People"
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
	tabs.add_child(people_tab)


func _update_people() -> void:
	var eco: Economy = main.economy
	var e: Estate = main.estate
	population_label.text = "People %d: %d children, %d adults, %d elders.  Homes %d." % [
			e.people(), int(e.children), e.adults(), int(e.elders), eco.homes]
	var arriving := "  A family is on its way (%d%%)." % roundi(e.arrivals / Economy.FAMILY * 100.0) if e.arrivals > 0.05 else ""
	mood_label.text = "Satisfaction %d%% (heading to %d%%). Above 50%% families move in, below 35%% people leave.%s" % [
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
	army_box.name = "Army"
	var note := Label.new()
	note.text = "Retinue: full-time, paid soldiers (places: manor %d + barracks). Levy: villagers who keep their job and fight when called." % Economy.MANOR_SOLDIERS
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
		var group := ButtonGroup.new()
		var drill_buttons: Array[Button] = []
		for k in Estate.DRILL_NAMES.size():
			var b := _small_button(Estate.DRILL_NAMES[k], func(): main.estate.drill[type] = k)
			b.toggle_mode = true
			b.button_group = group
			b.add_theme_font_size_override("font_size", 12)
			row.add_child(b)
			drill_buttons.append(b)
		var status := Label.new()
		status.add_theme_font_size_override("font_size", 13)
		row.add_child(status)
		army_box.add_child(row)
		_army_rows[type] = {"count": count, "status": status, "drill": drill_buttons}
	call_button = _small_button("Call up the levy", func(): main.estate.levy_called = not main.estate.levy_called)
	call_button.toggle_mode = true
	call_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	army_box.add_child(call_button)
	army_label = Label.new()
	army_label.add_theme_font_size_override("font_size", 13)
	army_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	army_label.custom_minimum_size = Vector2(600, 0)
	army_box.add_child(army_label)
	tabs.add_child(army_box)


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
		var text := "%d serving, %d with %s, trained %d%%" % [n, m.equipped[type], " + ".join(kit), roundi(e.training[type] * 100.0)]
		if m.squads(type) > 0:
			text += ", %d squad%s" % [m.squads(type), "" if m.squads(type) == 1 else "s"]
		row.status.text = text
		row.drill[e.drill[type]].set_pressed_no_signal(true)
	call_button.set_pressed_no_signal(e.levy_called)
	call_button.text = "Send the levy home" if e.levy_called else "Call up the levy (they stop work and drill)"
	var used := 0
	for t in ["spearman", "archer", "man_at_arms"]:
		used += eco.workers[t]
	var yard: int = eco.zone_squares.get("training_yard", 0) / int(Blueprints.CATALOG.training_yard.per)
	var range_room: int = eco.zone_squares.get("archery_range", 0) / int(Blueprints.CATALOG.archery_range.per)
	army_label.text = "Places %d of %d.  Wages %.1f silver a day.  Strength %.0f (safe for %d people).\nTraining yard: room for %d.  Archery range: room for %d.  Drill = time on the yard; guards stand at gates and towers." % [
			used, eco.soldier_slots, m.wages(eco), m.strength, int(m.strength * Economy.PEOPLE_PER_SOLDIER), yard, range_room]


# --- Trade tab ------------------------------------------------------------------------

func _build_trade_tab() -> void:
	var col := VBoxContainer.new()
	col.name = "Trade"
	trade_label = Label.new()
	trade_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	trade_label.custom_minimum_size = Vector2(600, 0)
	col.add_child(trade_label)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(600, 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	trade_box = VBoxContainer.new()
	scroll.add_child(trade_box)
	col.add_child(scroll)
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
	tabs.add_child(col)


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
	trade_box.visible = here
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
	lines.append("Planning table" if planning else "Looking over your land")
	lines.append("")
	if planning:
		lines.append("Left drag: draw    Right drag: erase")
		lines.append("Walls, palisades, roads: drag a line (bends the way you move first)")
		lines.append("A road across water is a bridge; across a wall, a gate")
		lines.append("Middle drag / WASD: move map    Scroll, pinch or - +: zoom")
		lines.append("[ ]: brush size    Ctrl+Z: undo")
	else:
		lines.append("WASD: move    Q/E or right drag: rotate")
		lines.append("Scroll, pinch or - +: zoom    R/F: tilt")
	lines.append("Space: pause / resume    Ctrl + / -: interface size    Ctrl+R: restart (loads new code)")
	lines.append("Tab: %s" % ("back to the land" if planning else "open the planning table"))
	info.text = "\n".join(lines)
	mode_button.text = "Leave planning table  (Tab)" if planning else "Planning table  (Tab)"
	mode_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	toolbar.visible = planning
	labour_panel.visible = not planning  # the planning table needs the room
	_refresh_pieces()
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
		var eco: Economy = main.economy
		people_label.text = "People %d (%d adults) / %d homes     Satisfaction %d%%     %s: %s" % [
				e.people(), e.adults(), eco.homes, roundi(e.satisfaction), e.season_name(), Catalog.SEASON_WORK[e.season()]]
		money_label.text = "Silver %d %s     Stores hold: food %d, goods %d, arms %d each" % [
				e.silver, _rate_text(eco.silver_rate), eco.storage.food, eco.storage.goods, eco.storage.arms]
		var lines := PackedStringArray()
		for group in Catalog.GROUPS:
			var parts := PackedStringArray()
			for good in Catalog.GOODS:
				if Catalog.GOODS[good].group == group and (e.stock[good] >= 0.5 or absf(eco.rates[good]) >= 0.05):
					parts.append("%s %d %s" % [Catalog.GOODS[good].name, e.stock[good], _rate_text(eco.rates[good])])
			if not parts.is_empty():
				lines.append("%s:  %s" % [group, "   ".join(parts)])
		stores_label.text = "\n".join(lines)
		var warnings := eco.warnings()
		warning_label.text = "\n".join(warnings)
		warning_label.visible = not warnings.is_empty()
		_update_labour()
		_update_people()
		_update_army()
		_update_trade()
		_keep_orders_clear()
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
		if bm.tool in [bm.Tool.WALL, bm.Tool.ROAD, bm.Tool.PALISADE]:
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
