extends Control
## Draws one door symbol (sym_id, turned by rot), one cell of a mosaic picture (picture + cell 0..11,
## or an empty hole), a piece's glyph back, or (van only) the glyph key over a cell. All procedural.

const INK := Color(0.05, 0.05, 0.08)
const CELL := 110.0
const COLS := 4
const PIC_W := 440.0
const PIC_H := 330.0

var sym_id := ""
var rot := 0.0          # door plates sit at a random angle (agent side)
var picture := 0
var cell := -1
var hole := false       # empty frame socket (agent side, until the piece is in)
var key_glyph := ""     # van side: the glyph that belongs in this cell
var done := false       # van side: the agent has filled this hole
var glyph := ""

func _draw() -> void:
	if glyph != "":
		draw_glyph(self, glyph, size / 2.0, min(size.x, size.y) * 0.32)
	elif cell >= 0:
		if hole:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.07, 0.06))
			draw_rect(Rect2(Vector2(5, 5), size - Vector2(10, 10)), Color(0.3, 0.27, 0.22), false, 2.0)
		else:
			var k := size.x / CELL
			@warning_ignore("integer_division")
			var org := Vector2((cell % COLS) * CELL, (cell / COLS) * CELL)
			draw_set_transform(-org * k, 0.0, Vector2(k, k))
			draw_picture(self, picture)
			draw_set_transform(Vector2.ZERO)
		if key_glyph != "":
			draw_circle(size / 2.0, size.x * 0.3, Color(1, 1, 1, 0.3 if done else 0.9))
			draw_glyph(self, key_glyph, size / 2.0, size.x * 0.2)
			draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(0.35, 0.9, 0.4) if done else Color(1, 0.55, 0.15), false, 3.0)
	elif sym_id != "":
		draw_set_transform(size / 2.0, rot)
		draw_symbol(self, sym_id, Vector2.ZERO, min(size.x, size.y) * 0.4)
		draw_set_transform(Vector2.ZERO)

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
		var turns := 3.5 if id == "spiral_tight" else 2.5
		for i in 41:
			var t := i / 40.0
			var a := t * TAU * turns
			pts.append(o + Vector2(cos(a) * dir, sin(a)) * r * 0.45 * t)
		c.draw_polyline(pts, INK, w)
		if id == "spiral_two_notch":
			for nx in [-0.12, 0.12]:
				c.draw_line(o + Vector2(nx * r, -0.6 * r), o + Vector2(nx * r, -0.98 * r), INK, w)
		elif id != "spiral_no_notch":
			c.draw_line(o + Vector2(0, -0.6 * r), o + Vector2(0, -0.98 * r), INK, w)
		if id == "spiral_pupil":
			c.draw_circle(o, r * 0.08, INK)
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

## The 8 mosaic pictures (one per run), 440 x 330, cut into 4 x 3 cells of 110.
const PIC_BG := [Color(0.78, 0.7, 0.5), Color(0.2, 0.22, 0.4), Color(0.55, 0.72, 0.6), Color(0.32, 0.2, 0.34),
	Color(0.82, 0.58, 0.36), Color(0.62, 0.6, 0.5), Color(0.12, 0.14, 0.24), Color(0.5, 0.62, 0.72)]

static func draw_picture(c: CanvasItem, idx: int) -> void:
	var bg: Color = PIC_BG[idx % PIC_BG.size()]
	c.draw_rect(Rect2(0, 0, PIC_W, PIC_H), bg)
	for i in 10:
		c.draw_line(Vector2(i * 60 - 100, PIC_H), Vector2(i * 60 + 20, 0), bg.darkened(0.1), 6)
	var gold := Color(0.95, 0.78, 0.2)
	var blue := Color(0.3, 0.5, 0.9)
	match idx % 8:
		0:  # The Watcher: one big alien face, spiral eyes in the top corners, blue stones bottom right
			_alien(c, "alien_base", Vector2(220, 170), 120, 6)
			draw_symbol(c, "spiral_plain", Vector2(55, 55), 40)
			draw_symbol(c, "spiral_tight", Vector2(385, 55), 40)
			for p in [Vector2(370, 270), Vector2(400, 295), Vector2(355, 305)]:
				c.draw_circle(p, 10, blue)
			draw_symbol(c, "planet", Vector2(55, 275), 40)
		1:  # Twin Moons: two moons over a mountain ridge, stars
			c.draw_circle(Vector2(120, 80), 50, Color(0.92, 0.92, 0.8))
			c.draw_circle(Vector2(140, 70), 44, bg)
			c.draw_circle(Vector2(320, 90), 40, Color(0.9, 0.6, 0.4))
			c.draw_colored_polygon(PackedVector2Array([Vector2(0, 330), Vector2(80, 200), Vector2(150, 260), Vector2(250, 170),
				Vector2(330, 250), Vector2(440, 190), Vector2(440, 330)]), Color(0.12, 0.12, 0.2))
			for p in [Vector2(30, 30), Vector2(230, 40), Vector2(400, 30), Vector2(260, 120), Vector2(40, 150)]:
				_star(c, p, 9, gold)
		2:  # The Landing: a disc over the ground, light beam, two small aliens
			c.draw_colored_polygon(PackedVector2Array([Vector2(190, 110), Vector2(250, 110), Vector2(330, 300), Vector2(110, 300)]), Color(1, 1, 0.7, 0.45))
			draw_symbol(c, "ufo", Vector2(220, 90), 80)
			c.draw_rect(Rect2(0, 290, 440, 40), Color(0.3, 0.45, 0.25))
			_alien(c, "alien_smiley", Vector2(60, 250), 35, 3)
			_alien(c, "alien_three", Vector2(390, 250), 35, 3)
		3:  # Star Serpent: a long serpent waving across, stars above and below
			var pts := PackedVector2Array()
			for i in 41:
				var t := i / 40.0
				pts.append(Vector2(20 + t * 380, 165 + sin(t * TAU * 1.5) * 90))
			c.draw_polyline(pts, Color(0.3, 0.85, 0.45), 22)
			c.draw_circle(Vector2(410, 165 + sin(TAU * 1.5) * 90), 24, Color(0.3, 0.85, 0.45))
			c.draw_circle(Vector2(418, 160), 5, INK)
			for p in [Vector2(60, 40), Vector2(330, 50), Vector2(150, 300), Vector2(400, 300), Vector2(220, 40)]:
				_star(c, p, 14, gold)
		4:  # The Offering: stepped altar, glowing orb, rays, kneeling figures
			for k in 4:
				c.draw_rect(Rect2(120 + k * 25, 300 - k * 35, 200 - k * 50, 35), Color(0.45, 0.32, 0.22).lightened(k * 0.08))
			c.draw_circle(Vector2(220, 130), 36, Color(0.4, 0.95, 0.9))
			for k in 8:
				var a := TAU * k / 8
				c.draw_line(Vector2(220, 130) + Vector2(cos(a), sin(a)) * 48, Vector2(220, 130) + Vector2(cos(a), sin(a)) * 90, Color(0.4, 0.95, 0.9), 5)
			_alien(c, "alien_tent_up", Vector2(55, 260), 40, 3)
			_alien(c, "alien_tent_up", Vector2(385, 260), 40, 3)
		5:  # Eye Pyramid: pyramid with an eye, sun rays behind
			for k in 12:
				var a := PI + PI * k / 11
				c.draw_line(Vector2(220, 300), Vector2(220, 300) + Vector2(cos(a), sin(a)) * 300, gold.darkened(0.2), 6)
			c.draw_colored_polygon(PackedVector2Array([Vector2(220, 40), Vector2(400, 320), Vector2(40, 320)]), Color(0.55, 0.45, 0.3))
			c.draw_polyline(PackedVector2Array([Vector2(220, 40), Vector2(400, 320), Vector2(40, 320), Vector2(220, 40)]), INK, 5)
			draw_symbol(c, "spiral_pupil", Vector2(220, 200), 50)
		6:  # Comet Rain: comets streaking diagonally, a ringed planet
			for p in [Vector2(80, 60), Vector2(260, 40), Vector2(170, 180), Vector2(370, 150), Vector2(60, 260), Vector2(300, 280)]:
				c.draw_line(p, p + Vector2(-70, -45), Color(0.9, 0.9, 1.0, 0.6), 8)
				c.draw_circle(p, 12, Color(0.95, 0.95, 1))
			draw_symbol(c, "planet", Vector2(380, 70), 45)
		7:  # The Council: three aliens side by side
			for k in 3:
				c.draw_rect(Rect2(25 + k * 140, 250, 110, 80), Color(0.4, 0.35, 0.3))
			_alien(c, "alien_frowny", Vector2(80, 160), 55, 4)
			_alien(c, "alien_wide", Vector2(220, 140), 65, 4)
			_alien(c, "alien_squinty", Vector2(360, 160), 55, 4)
			_star(c, Vector2(220, 30), 18, gold)

static func _star(c: CanvasItem, o: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + i * PI / 5
		pts.append(o + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.42))
	c.draw_colored_polygon(pts, col)
