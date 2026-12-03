extends Control
## One ring-lock dial (agent close-up and the van's reference): 5 wedges, a door symbol on each,
## turning with the dial. The wedge under the fixed pointer at the top is the dial's pick.

const Plate := preload("res://scripts/symbol_plate.gd")
const STONE := Color(0.72, 0.75, 0.76)
const RIM := Color(0.48, 0.53, 0.55)
const INK := Color(0.05, 0.05, 0.08)
const TEAL := Color(0.2, 0.95, 0.9)

var ids: Array = []
var pos := 0            # wedge under the pointer
var angle := 0.0        # shown angle, eases toward the target (spins on a new round)
var tint := Color.WHITE

func target_angle() -> float:
	return -pos * TAU / ids.size() if ids.size() > 0 else 0.0

func spin() -> void:
	angle += TAU * 2.0     # whirl two turns into the new position

func _process(d: float) -> void:
	var t := target_angle()
	if absf(angle - t) > 0.001:
		angle = lerp(angle, t, min(1.0, d * 8.0))
		queue_redraw()

func _draw() -> void:
	var c := size / 2.0
	var r: float = min(size.x, size.y) * 0.4
	draw_circle(c, r * 1.16, RIM * tint)
	draw_arc(c, r * 1.16, 0, TAU, 48, INK, 3.0)
	draw_circle(c, r, STONE * tint)
	var n := ids.size()
	if n > 0:   # light the wedge under the pointer: that's the dial's pick
		var pts := PackedVector2Array([c])
		for j in 9:
			var aa := -PI / 2 - PI / n + j * (TAU / n) / 8.0
			pts.append(c + Vector2(cos(aa), sin(aa)) * r)
		draw_colored_polygon(pts, Color(TEAL, 0.35))
	for k in n:
		var a0 := -PI / 2 - PI / n + k * TAU / n + angle
		draw_line(c, c + Vector2(cos(a0), sin(a0)) * r, INK, 2.5)
	for k in n:
		var a := -PI / 2 + k * TAU / n + angle
		draw_set_transform(c + Vector2(cos(a), sin(a)) * r * 0.6, k * TAU / n + angle)
		Plate.draw_symbol(self, ids[k], Vector2.ZERO, r * 0.33)
	draw_set_transform(Vector2.ZERO)
	draw_arc(c, r, 0, TAU, 48, INK, 3.0)
	draw_circle(c, r * 0.15, RIM)
	draw_arc(c, r * 0.15, 0, TAU, 24, INK, 2.0)
	var p := r * 0.2   # fixed pointer
	var tip := c + Vector2(0, -r * 0.92)
	draw_colored_polygon(PackedVector2Array([tip + Vector2(-p, -p * 1.3), tip + Vector2(p, -p * 1.3), tip]), TEAL)
	draw_polyline(PackedVector2Array([tip + Vector2(-p, -p * 1.3), tip + Vector2(p, -p * 1.3), tip, tip + Vector2(-p, -p * 1.3)]), INK, 2.0)
