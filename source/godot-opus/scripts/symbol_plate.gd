extends Control
## Draws one door symbol (sym_id) or one cell of the alien mosaic (cell 0..5). All procedural.

const INK := Color(0.05, 0.05, 0.08)
const CELL := 110.0

var sym_id := ""
var cell := -1
var glyph := ""
var ghost := false   # faint "embossed" outline of a picture cell, for the empty frame slot

func _draw() -> void:
	if glyph != "":
		draw_glyph(self, glyph, size / 2.0, min(size.x, size.y) * 0.32)
	elif cell >= 0:
		@warning_ignore("integer_division")
		var org := Vector2((cell % 3) * CELL, (cell / 3) * CELL)
		draw_set_transform(-org)
		draw_mosaic(self)
		draw_set_transform(Vector2.ZERO)
		if ghost:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.72, 0.77, 0.82, 0.78))
	elif sym_id != "":
		draw_symbol(self, sym_id, size / 2.0, min(size.x, size.y) * 0.4)

static func _ell(o: Vector2, rx: float, ry: float, n: int = 28) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(o + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

static func _ring(c: CanvasItem, o: Vector2, rx: float, ry: float, w: float) -> void:
	var pts := _ell(o, rx, ry)
	pts.append(pts[0])
	c.draw_polyline(pts, INK, w)

static func draw_symbol(c: CanvasItem, id: String, o: Vector2, r: float) -> void:
	var w: float = max(2.0, r * 0.07)
	if id.begins_with("spiral"):
		_ring(c, o, r, r * 0.6, w)
		var dir := -1.0 if id == "spiral_flipped" else 1.0
		var pts := PackedVector2Array()
		for i in 41:
			var t := i / 40.0
			var a := t * TAU * 2.5
			pts.append(o + Vector2(cos(a) * dir, sin(a)) * r * 0.45 * t)
		c.draw_polyline(pts, INK, w)
		if id != "spiral_no_notch":
			c.draw_line(o + Vector2(0, -0.6 * r), o + Vector2(0, -0.98 * r), INK, w)
		if id == "spiral_dots":
			c.draw_circle(o + Vector2(-0.25 * r, 0.85 * r), r * 0.09, INK)
			c.draw_circle(o + Vector2(0.25 * r, 0.85 * r), r * 0.09, INK)
		if id == "spiral_line":
			c.draw_line(o + Vector2(-0.6 * r, 0.85 * r), o + Vector2(0.6 * r, 0.85 * r), INK, w)
	elif id.begins_with("alien"):
		_alien(c, id, o, r, w)
	elif id == "planet":
		c.draw_colored_polygon(_ell(o, r * 0.6, r * 0.6), Color(0.95, 0.6, 0.25))
		_ring(c, o, r * 0.6, r * 0.6, w)
		for k in [-0.3, 0.0, 0.3]:
			var half: float = sqrt(0.36 - k * k) * r
			c.draw_line(o + Vector2(-half, k * r), o + Vector2(half, k * r), INK, w)
		_ring(c, o, r, r * 0.22, w)
	elif id == "ufo":
		c.draw_arc(o + Vector2(0, 0.05 * r), r * 0.42, PI, TAU, 16, INK, w)
		c.draw_colored_polygon(_ell(o + Vector2(0, 0.15 * r), r * 0.95, r * 0.26), Color(0.7, 0.75, 0.85))
		_ring(c, o + Vector2(0, 0.15 * r), r * 0.95, r * 0.26, w)
		for k in [-0.5, 0.0, 0.5]:
			c.draw_circle(o + Vector2(k * r, 0.17 * r), r * 0.08, Color(1, 0.9, 0.2))

## Same base alien every time; exactly one small difference per id ("alien_base" = none).
static func _alien(c: CanvasItem, id: String, o: Vector2, r: float, w: float) -> void:
	var ho := o + Vector2(0, -0.05 * r)
	# tentacles
	var ty := 0.2
	if id == "alien_tent_down":
		ty = 0.65
	elif id == "alien_tent_up":
		ty = -0.25
	for sx in [-1.0, 1.0]:
		c.draw_line(o + Vector2(sx * 0.58 * r, 0.2 * r), o + Vector2(sx * 0.95 * r, ty * r), INK, w)
	# antennae
	for sx in [-1.0, 1.0]:
		if id == "alien_antenna" and sx > 0:
			continue
		c.draw_line(o + Vector2(sx * 0.3 * r, -0.68 * r), o + Vector2(sx * 0.45 * r, -0.98 * r), INK, w)
		c.draw_circle(o + Vector2(sx * 0.45 * r, -0.98 * r), r * 0.07, INK)
	c.draw_colored_polygon(_ell(ho, r * 0.62, r * 0.7), Color(0.45, 0.85, 0.4))
	_ring(c, ho, r * 0.62, r * 0.7, w)
	# eyes
	for sx in [-1.0, 1.0]:
		var e := o + Vector2(sx * 0.25 * r, -0.2 * r)
		if id == "alien_squinty":
			c.draw_line(e + Vector2(-0.13 * r, 0), e + Vector2(0.13 * r, 0), INK, w)
		elif id == "alien_wide":
			c.draw_circle(e, r * 0.2, Color.WHITE)
			c.draw_arc(e, r * 0.2, 0, TAU, 20, INK, w * 0.7)
			c.draw_circle(e, r * 0.07, INK)
		else:
			c.draw_circle(e, r * 0.11, INK)
	if id == "alien_three":
		c.draw_circle(o + Vector2(0, -0.45 * r), r * 0.11, INK)
	if id == "alien_dot":
		c.draw_circle(o + Vector2(0, -0.5 * r), r * 0.05, INK)
	# mouth
	if id == "alien_smiley":
		c.draw_arc(o + Vector2(0, 0.2 * r), r * 0.22, 0.2, PI - 0.2, 12, INK, w)
	elif id == "alien_frowny":
		c.draw_arc(o + Vector2(0, 0.45 * r), r * 0.22, PI + 0.2, TAU - 0.2, 12, INK, w)
	else:
		c.draw_line(o + Vector2(-0.2 * r, 0.32 * r), o + Vector2(0.2 * r, 0.32 * r), INK, w)
	if id == "alien_squinty":
		var m := PackedVector2Array()
		for i in 7:
			m.append(o + Vector2((-0.3 + 0.1 * i) * r, (0.12 if i % 2 == 0 else 0.2) * r))
		c.draw_polyline(m, INK, w)

## Mosaic piece backs: coloured shapes, in same-colour lookalike pairs.
static func draw_glyph(c: CanvasItem, id: String, o: Vector2, r: float) -> void:
	var col: Color = {"red": Color(0.9, 0.2, 0.2), "blue": Color(0.2, 0.45, 0.95), "green": Color(0.2, 0.7, 0.3),
		"yellow": Color(0.95, 0.8, 0.1), "purple": Color(0.6, 0.3, 0.8)}[id.get_slice("_", 1)]
	var w := r * 0.18
	match id.get_slice("_", 0):
		"tri":
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(0, -r), o + Vector2(r, r * 0.8), o + Vector2(-r, r * 0.8)]), col)
		"dia":
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(0, -r), o + Vector2(r * 0.7, 0), o + Vector2(0, r), o + Vector2(-r * 0.7, 0)]), col)
		"circle":
			c.draw_circle(o, r, col)
		"ring":
			c.draw_arc(o, r * 0.85, 0, TAU, 32, col, w * 1.3)
		"square":
			c.draw_rect(Rect2(o - Vector2(r, r) * 0.85, Vector2(r, r) * 1.7), col)
		"cross":
			c.draw_rect(Rect2(o - Vector2(r, r * 0.3), Vector2(r * 2, r * 0.6)), col)
			c.draw_rect(Rect2(o - Vector2(r * 0.3, r), Vector2(r * 0.6, r * 2)), col)
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI / 2 + i * PI / 5
				pts.append(o + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.42))
			c.draw_colored_polygon(pts, col)
		"arrow":
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(0, -r), o + Vector2(r, 0), o + Vector2(r * 0.35, 0),
				o + Vector2(r * 0.35, r), o + Vector2(-r * 0.35, r), o + Vector2(-r * 0.35, 0), o + Vector2(-r, 0)]), col)
		"wave":
			var pts := PackedVector2Array()
			for i in 25:
				var t := i / 24.0
				pts.append(o + Vector2((t * 2 - 1) * r, sin(t * TAU * 1.5) * r * 0.4))
			c.draw_polyline(pts, col, w)
		"zig":
			var pts := PackedVector2Array()
			for i in 6:
				pts.append(o + Vector2((i / 5.0 * 2 - 1) * r, (-0.4 if i % 2 == 0 else 0.4) * r))
			c.draw_polyline(pts, col, w)

## The whole (unbroken) mosaic picture, 330 x 220, cut into 3 x 2 cells of 110.
static func draw_mosaic(c: CanvasItem) -> void:
	c.draw_rect(Rect2(0, 0, 330, 220), Color(0.78, 0.7, 0.5))
	for i in 8:
		c.draw_line(Vector2(i * 60 - 100, 220), Vector2(i * 60 + 20, 0), Color(0.7, 0.6, 0.42), 6)
	_alien(c, "alien_base", Vector2(165, 115), 90, 5)
	draw_symbol(c, "planet", Vector2(40, 40), 30)
	draw_symbol(c, "ufo", Vector2(290, 40), 30)
	draw_symbol(c, "spiral_plain", Vector2(40, 180), 30)
	for p in [Vector2(280, 170), Vector2(305, 190), Vector2(270, 200)]:
		c.draw_circle(p, 7, Color(0.3, 0.5, 0.9))
