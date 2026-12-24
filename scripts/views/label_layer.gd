extends Control
## The names written on the planning table (buildings, zones, fields), drawn in screen space so the
## text stays crisp at any zoom. The list comes from WorldView; each name shrinks to fit its piece
## and is left out when too small to read.

const INK := Color(0.22, 0.17, 0.12)
const PAPER := Color(0.94, 0.9, 0.81)
const MAX_FONT := 18

var world_view
var rig


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	visible = rig != null and rig.eased > 0.85
	if visible:
		queue_redraw()


func _draw() -> void:
	if world_view == null:
		return
	var font := get_theme_default_font()
	var xform := get_viewport().get_canvas_transform()
	var zoom: float = xform.get_scale().x
	for label in world_view.labels:
		var text: String = label[0]
		var size: Vector2 = label[2] * zoom
		var fit := minf(size.x * 0.9 / maxf(text.length() * 0.55, 1.0), size.y * 0.45)
		var font_size := int(minf(fit, MAX_FONT))
		if font_size < 8:
			continue
		var at: Vector2 = xform * label[1]
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var pos := at + Vector2(-width / 2.0, font_size * 0.35)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, PAPER)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)
