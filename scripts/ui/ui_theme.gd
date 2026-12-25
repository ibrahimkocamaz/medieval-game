class_name UiTheme
extends RefCounted
## The one place for the interface's colours, fonts and sizes (docs/UI_GUIDELINES.md, Ibrahim's UI kit, 25 Dec 2026:
## "i want a layout and ui like this"). Iron panels, limewash text, wheat for what is selected, madder only for danger.
## The kit's pixel sizes are for a 1280 x 720 window; this project's base is 1920 x 1080 and Ibrahim found the full
## 1.5x too big before, so sizes are the kit's x S. No colours or font sizes elsewhere in new UI code.

const S := 1.2  # kit pixels -> this project's pixels

const IRON := Color("#23251f")  # panel background, fully solid
const IRON_LIGHT := Color("#363930")  # buttons inside a panel
const IRON_HOVER := Color("#4a4d42")  # hover, empty part of a bar
const LIMEWASH := Color("#f0ede3")  # text and icons
const MUTED := Color("#bdb9aa")  # less important text
const WHEAT := Color("#d9a441")  # selected things (iron-coloured icons on top)
const MADDER := Color("#a93f26")  # danger only
const DANGER_TEXT := Color("#ff9d7a")  # a stock number that is too low
const GOOD_TEXT := Color("#a8c98a")  # a rising number (quiet, never red)

const EDGE := 16.0 * S  # gap to the screen edge
const BAR_H := 48.0 * S  # top bar height
const BUTTON := 44.0 * S  # icon buttons
const ICON := 24.0 * S
const BUILD_BUTTON := 56.0 * S
const BUILD_ICON := 30.0 * S
const PANEL_W := 296.0 * S
const PAD := 16.0 * S
const ROW_GAP := 18.0 * S
const RADIUS := 8
const TEXT := int(18 * S)  # everything else (nothing smaller than SMALL)
const SMALL := int(16 * S)
const TITLE := int(28 * S)  # panel titles (Grenze)
const BIG := int(28 * S)  # the one key number in a panel

static var _theme: Theme
static var _icons := {}
static var _title_font: FontVariation
static var _big_font: FontVariation


## Lining numerals (all digits the same height), as the kit asks.
static func _lining(font: Font) -> FontVariation:
	var v := FontVariation.new()
	v.base_font = font
	var ts := TextServerManager.get_primary_interface()
	v.opentype_features = {ts.name_to_tag("lnum"): 1}
	return v


static func title_font() -> FontVariation:
	if _title_font == null:
		_title_font = _lining(load("res://ui/fonts/Grenze-Variable.ttf"))
		var ts := TextServerManager.get_primary_interface()
		_title_font.variation_opentype = {ts.name_to_tag("wght"): 600}  # SemiBold
	return _title_font


static func big_font() -> FontVariation:
	if _big_font == null:
		_big_font = _lining(load("res://ui/fonts/AlegreyaSans-ExtraBold.ttf"))
	return _big_font


## A white kit icon (ui/icons/<name>.svg), tinted where it is used.
static func icon(name: String) -> Texture2D:
	if not _icons.has(name):
		_icons[name] = load("res://ui/icons/%s.svg" % name)
	return _icons[name]


static func box(color: Color, radius := RADIUS, pad := PAD, border := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	if border.a > 0.0:
		sb.border_color = border
		sb.set_border_width_all(2)
	return sb


static func make() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = _lining(load("res://ui/fonts/AlegreyaSans-Bold.ttf"))
	t.default_font_size = TEXT
	t.set_stylebox("panel", "PanelContainer", box(IRON))
	t.set_stylebox("panel", "Panel", box(IRON))
	t.set_color("font_color", "Label", LIMEWASH)

	var normal := box(IRON_LIGHT, 6, 8.0 * S)
	var hover := box(IRON_HOVER, 6, 8.0 * S)
	var pressed := box(WHEAT, 6, 8.0 * S)
	var disabled := box(Color(IRON_LIGHT, 0.5), 6, 8.0 * S)
	for kind in ["Button", "MenuButton", "OptionButton"]:
		t.set_stylebox("normal", kind, normal)
		t.set_stylebox("hover", kind, hover)
		t.set_stylebox("pressed", kind, pressed)
		t.set_stylebox("hover_pressed", kind, pressed)
		t.set_stylebox("disabled", kind, disabled)
		t.set_stylebox("focus", kind, StyleBoxEmpty.new())
		t.set_color("font_color", kind, LIMEWASH)
		t.set_color("font_hover_color", kind, LIMEWASH)
		t.set_color("font_pressed_color", kind, IRON)
		t.set_color("font_hover_pressed_color", kind, IRON)
		t.set_color("font_disabled_color", kind, MUTED)
		t.set_color("icon_normal_color", kind, LIMEWASH)
		t.set_color("icon_hover_color", kind, LIMEWASH)
		t.set_color("icon_pressed_color", kind, IRON)
		t.set_color("icon_hover_pressed_color", kind, IRON)
		t.set_constant("icon_max_width", kind, int(ICON))
		t.set_constant("h_separation", kind, int(6 * S))
	# Flat buttons (the stocks in the top bar): no box until hovered.
	t.set_type_variation("FlatButton", "Button")
	t.set_stylebox("normal", "FlatButton", box(Color(0, 0, 0, 0), 6, 6.0 * S))
	t.set_stylebox("hover", "FlatButton", box(IRON_HOVER, 6, 6.0 * S))
	t.set_stylebox("pressed", "FlatButton", box(IRON_LIGHT, 6, 6.0 * S))
	t.set_stylebox("hover_pressed", "FlatButton", box(IRON_HOVER, 6, 6.0 * S))
	t.set_color("font_pressed_color", "FlatButton", LIMEWASH)
	t.set_color("font_hover_pressed_color", "FlatButton", LIMEWASH)
	t.set_color("icon_pressed_color", "FlatButton", LIMEWASH)
	t.set_color("icon_hover_pressed_color", "FlatButton", LIMEWASH)

	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(state, "CheckButton", LIMEWASH)
	for b in ["normal", "hover", "pressed", "hover_pressed"]:
		t.set_stylebox(b, "CheckButton", StyleBoxEmpty.new())

	var bar_bg := box(IRON_HOVER, 3, 0)
	var bar_fill := box(WHEAT, 3, 0)
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fill)
	t.set_color("font_color", "ProgressBar", LIMEWASH)

	var tip := box(IRON, 6, 10.0 * S, IRON_HOVER)
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", LIMEWASH)
	t.set_font_size("font_size", "TooltipLabel", TEXT)

	t.set_stylebox("panel", "TabContainer", box(IRON, 6))
	t.set_stylebox("tab_selected", "TabContainer", box(WHEAT, 6, 8.0 * S))
	t.set_stylebox("tab_unselected", "TabContainer", box(IRON_LIGHT, 6, 8.0 * S))
	t.set_stylebox("tab_hovered", "TabContainer", box(IRON_HOVER, 6, 8.0 * S))
	t.set_color("font_selected_color", "TabContainer", IRON)
	t.set_color("font_unselected_color", "TabContainer", LIMEWASH)
	t.set_color("font_hovered_color", "TabContainer", LIMEWASH)
	t.set_stylebox("separator", "HSeparator", box(IRON_HOVER, 0, 0))
	t.set_constant("separation", "HSeparator", int(ROW_GAP))
	t.set_stylebox("separator", "VSeparator", box(IRON_HOVER, 0, 0))
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	t.set_color("font_color", "LineEdit", LIMEWASH)
	t.set_stylebox("normal", "LineEdit", box(IRON_LIGHT, 6, 8.0 * S))
	t.set_stylebox("panel", "PopupPanel", box(IRON))
	t.set_stylebox("panel", "AcceptDialog", box(IRON))
	t.set_color("title_color", "Window", LIMEWASH)
	t.set_stylebox("embedded_border", "Window", box(IRON, 8, 8.0 * S, IRON_HOVER))
	_theme = t
	return t


## A square button with a kit icon; tooltip "Name (key)" / one short line.
static func icon_button(name: String, tip: String, action: Callable, size := BUTTON) -> Button:
	var b := Button.new()
	b.icon = icon(name)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(size, size)
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.pressed.connect(action)
	return b


## Icon + number (the kit's StatItem), as a flat button so it can be clicked and hovered.
static func stat(name: String, action := Callable()) -> Button:
	var b := Button.new()
	b.theme_type_variation = "FlatButton"
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT  # a box kept wider than its number keeps the number by its icon
	b.icon = icon(name)
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", int(ICON))
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, BUTTON - 8.0 * S)
	if action.is_valid():
		b.pressed.connect(action)
	else:
		b.mouse_default_cursor_shape = Control.CURSOR_ARROW
	return b


## An iron panel holding one row.
static func bar_panel(row: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(IRON, RADIUS, 6.0 * S))
	p.custom_minimum_size = Vector2(0, BAR_H)
	p.add_child(row)
	return p
