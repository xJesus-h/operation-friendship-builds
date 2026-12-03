extends CanvasLayer
## Always-on HUD (1280x720 canvas): timer top-centre, objective top-left, partner radio
## line bottom with "CCTV — VAN" tag, crosshair + hold ring centre, prompt bottom-centre.

const DoorPanel := preload("res://scripts/door_panel.gd")

class Ring extends Control:
	var value := 0.0
	func _draw() -> void:
		draw_line(Vector2(-8, 0), Vector2(8, 0), Color.WHITE, 2)
		draw_line(Vector2(0, -8), Vector2(0, 8), Color.WHITE, 2)
		if value > 0.0:
			draw_arc(Vector2.ZERO, 26, -PI / 2, -PI / 2 + TAU * value, 48, Color(1, 0.9, 0.2), 5)

var fade: ColorRect
var white: ColorRect
var timer_lbl: Label
var obj_lbl: Label
var tag_lbl: Label
var dialog_lbl: Label
var prompt_lbl: Label
var caption_lbl: Label
var hack_lbl: Label
var hack_bar: ProgressBar
var ring: Ring
var center_lbl: Label
var sub_lbl: Label
var door_panel: Panel
var water_tint: ColorRect
var breath_lbl: Label
var breath_bar: ProgressBar
var steps_lbl: Label

func build() -> void:
	water_tint = _rect(Rect2(0, 0, 1280, 720), Color(0.1, 0.35, 0.6, 0.0))
	fade = _rect(Rect2(0, 0, 1280, 720), Color.BLACK)
	_rect(Rect2(0, 596, 1280, 124), Color(0, 0, 0, 0.55))
	timer_lbl = _lbl(Rect2(540, 10, 200, 50), 40, HORIZONTAL_ALIGNMENT_CENTER)
	obj_lbl = _lbl(Rect2(24, 14, 500, 60), 22, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 0.9, 0.3))
	hack_lbl = _lbl(Rect2(760, 18, 500, 30), 18, HORIZONTAL_ALIGNMENT_CENTER, Color(0.5, 1, 0.9))
	hack_bar = ProgressBar.new()
	hack_bar.position = Vector2(860, 50)
	hack_bar.size = Vector2(300, 14)
	hack_bar.max_value = 3.0
	hack_bar.show_percentage = false
	add_child(hack_bar)
	steps_lbl = _lbl(Rect2(24, 180, 520, 140), 18, HORIZONTAL_ALIGNMENT_LEFT, Color(0.85, 0.95, 0.9))
	caption_lbl = _lbl(Rect2(0, 126, 1280, 34), 22, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 0.6, 0.3))
	ring = Ring.new()
	ring.position = Vector2(640, 360)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ring)
	prompt_lbl = _lbl(Rect2(190, 556, 900, 36), 26, HORIZONTAL_ALIGNMENT_CENTER)
	tag_lbl = _lbl(Rect2(30, 600, 300, 26), 18, HORIZONTAL_ALIGNMENT_LEFT, Color(0.5, 1, 0.9))
	tag_lbl.text = "CCTV — VAN"
	dialog_lbl = _lbl(Rect2(30, 628, 1220, 84), 24, HORIZONTAL_ALIGNMENT_LEFT)
	breath_lbl = _lbl(Rect2(1010, 14, 250, 26), 18, HORIZONTAL_ALIGNMENT_RIGHT, Color(0.6, 0.85, 1))
	breath_lbl.text = "BREATH"
	breath_bar = ProgressBar.new()
	breath_bar.position = Vector2(1060, 42)
	breath_bar.size = Vector2(200, 14)
	breath_bar.max_value = 1.0
	breath_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.35, 0.75, 1.0)
	breath_bar.add_theme_stylebox_override("fill", fill)
	add_child(breath_bar)
	set_breath(1.0, 0.0)
	door_panel = DoorPanel.new()
	add_child(door_panel)
	white = _rect(Rect2(0, 0, 1280, 720), Color(1, 1, 1, 0))
	center_lbl = _lbl(Rect2(0, 280, 1280, 110), 84, HORIZONTAL_ALIGNMENT_CENTER)
	sub_lbl = _lbl(Rect2(0, 410, 1280, 110), 30, HORIZONTAL_ALIGNMENT_CENTER)

func _rect(r: Rect2, col: Color) -> ColorRect:
	var c := ColorRect.new()
	c.position = r.position
	c.size = r.size
	c.color = col
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c

func _lbl(r: Rect2, fs: int, align: int, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.position = r.position
	l.size = r.size
	l.horizontal_alignment = align
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	return l

## Tutorial step card: [[text, done], ...]; only the step to do now (like the van's), with how far along.
func set_steps(steps: Array) -> void:
	steps_lbl.text = ""
	for i in steps.size():
		if not steps[i][1]:
			steps_lbl.text = "○ %s  (%d of %d)" % [steps[i][0], i + 1, steps.size()]
			return
	if not steps.is_empty():
		steps_lbl.text = "✓ " + steps[-1][0]

func set_hack(text: String, value: float, on: bool) -> void:
	hack_lbl.visible = on
	hack_bar.visible = on
	hack_lbl.text = text
	hack_bar.value = value

func big(text: String, sub: String, col: Color) -> void:
	center_lbl.text = text
	sub_lbl.text = sub
	center_lbl.add_theme_color_override("font_color", col)
	sub_lbl.add_theme_color_override("font_color", col)
	var dark := col.get_luminance() < 0.5
	for l in [center_lbl, sub_lbl]:
		l.add_theme_constant_override("outline_size", 0 if dark else 6)

## Water over the agent's mouth: blue tint creeps in, breath bar appears and drains.
func set_breath(value: float, wet: float) -> void:
	water_tint.color.a = 0.45 * wet + (0.25 if value < 1.0 else 0.0)
	var show := value < 0.999 or wet > 0.6
	breath_lbl.visible = show
	breath_bar.visible = show
	breath_bar.value = value
	breath_lbl.add_theme_color_override("font_color", Color(1, 0.3, 0.25) if value < 0.4 else Color(0.6, 0.85, 1))
