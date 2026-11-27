class_name Art
extends RefCounted
## Cartoon drawing helpers: thick dark outlines, soft shadows, glossy highlights.
## Everything is drawn in code so the prototype needs no image files. Each
## function draws around a fixed anchor, so a sprite can replace it later.

const INK := Color("3a2418")
const OUT := 5.0
const SHINE := Color(1, 1, 1, 0.55)
const SHADOW := Color(0, 0, 0, 0.18)
const GOLD := Color("ffc928")
const GREEN := Color("43c043")
const ORANGE := Color("ff9a1a")
const RED := Color("ef3d3d")


# ---- shapes ---------------------------------------------------------------

static func ellipse_pts(c: Vector2, r: Vector2, n: int = 28, a0: float = 0.0, a1: float = TAU) -> PackedVector2Array:
	var p := PackedVector2Array()
	var full := is_equal_approx(a1 - a0, TAU)
	var count := n if full else n + 1
	for i in count:
		var a := a0 + (a1 - a0) * float(i) / float(n)
		p.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	return p


static func rrect_pts(rect: Rect2, rad: float, n: int = 5) -> PackedVector2Array:
	var p := PackedVector2Array()
	rad = clampf(rad, 1.0, minf(rect.size.x, rect.size.y) * 0.5)
	var centers := [
		rect.position + Vector2(rect.size.x - rad, rad),
		rect.position + Vector2(rect.size.x - rad, rect.size.y - rad),
		rect.position + Vector2(rad, rect.size.y - rad),
		rect.position + Vector2(rad, rad),
	]
	var starts := [-PI / 2.0, 0.0, PI / 2.0, PI]
	for k in 4:
		var c: Vector2 = centers[k]
		for i in n + 1:
			var a: float = float(starts[k]) + (PI / 2.0) * float(i) / float(n)
			p.append(c + Vector2(cos(a), sin(a)) * rad)
	return p


static func poly(ci: CanvasItem, pts: PackedVector2Array, fill: Color, outline: Color = INK, w: float = OUT) -> void:
	if pts.size() < 3:
		return
	ci.draw_colored_polygon(pts, fill)
	if w > 0.0:
		var closed := pts.duplicate()
		closed.append(pts[0])
		ci.draw_polyline(closed, outline, w, true)


static func circle(ci: CanvasItem, c: Vector2, r: float, fill: Color, outline: Color = INK, w: float = OUT) -> void:
	if w > 0.0:
		ci.draw_circle(c, r + w * 0.5, outline)
	ci.draw_circle(c, maxf(1.0, r - w * 0.5), fill)


static func shadow(ci: CanvasItem, c: Vector2, r: Vector2) -> void:
	ci.draw_colored_polygon(ellipse_pts(c, r, 20), SHADOW)


static func star_pts(c: Vector2, r: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + TAU * float(i) / 10.0
		var rr := r if i % 2 == 0 else r * 0.45
		p.append(c + Vector2(cos(a), sin(a)) * rr)
	return p


static func star(ci: CanvasItem, c: Vector2, r: float, fill: Color, w: float = 4.0) -> void:
	poly(ci, star_pts(c, r), fill, INK, w)
	ci.draw_line(c + Vector2(-r * 0.25, -r * 0.35), c + Vector2(-r * 0.05, -r * 0.6), Color(1, 1, 1, 0.6), maxf(2.0, r * 0.12), true)


static func heart_pts(c: Vector2, size: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 32:
		var t := TAU * float(i) / 32.0
		var x := 16.0 * pow(sin(t), 3)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		p.append(c + Vector2(x, y) * size / 34.0)
	return p


static func heart(ci: CanvasItem, c: Vector2, size: float, full: bool) -> void:
	poly(ci, heart_pts(c, size), RED if full else Color("d9cdbb"), INK, maxf(2.0, size * 0.1))
	if full:
		ci.draw_circle(c + Vector2(-size * 0.2, -size * 0.12), size * 0.1, Color(1, 1, 1, 0.7))


static func coin(ci: CanvasItem, c: Vector2, r: float) -> void:
	circle(ci, c, r, GOLD, INK, maxf(2.0, r * 0.14))
	ci.draw_arc(c, r * 0.62, 0.0, TAU, 20, Color("d48a00"), maxf(1.5, r * 0.1), true)
	ci.draw_arc(c, r * 0.75, PI * 1.1, PI * 1.45, 8, Color(1, 1, 1, 0.75), maxf(1.5, r * 0.12), true)


static func check_badge(ci: CanvasItem, c: Vector2, r: float = 18.0) -> void:
	circle(ci, c, r, GREEN, INK, 4.0)
	ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.45, 0), c + Vector2(-r * 0.1, r * 0.38), c + Vector2(r * 0.5, -r * 0.38)]), Color.WHITE, r * 0.28, true)


static func warn_badge(ci: CanvasItem, c: Vector2, r: float = 20.0) -> void:
	poly(ci, PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, r * 0.8), c + Vector2(-r, r * 0.8)]), ORANGE, INK, 4.0)
	ci.draw_line(c + Vector2(0, -r * 0.35), c + Vector2(0, r * 0.25), INK, r * 0.22, true)
	ci.draw_circle(c + Vector2(0, r * 0.55), r * 0.12, INK)


static func x_badge(ci: CanvasItem, c: Vector2, r: float = 18.0) -> void:
	circle(ci, c, r, Color("1e1410"), INK, 4.0)
	ci.draw_line(c + Vector2(-r * 0.4, -r * 0.4), c + Vector2(r * 0.4, r * 0.4), Color.WHITE, r * 0.26, true)
	ci.draw_line(c + Vector2(r * 0.4, -r * 0.4), c + Vector2(-r * 0.4, r * 0.4), Color.WHITE, r * 0.26, true)


static func lock_badge(ci: CanvasItem, c: Vector2, r: float = 34.0) -> void:
	circle(ci, c, r, Color(0.23, 0.14, 0.09, 0.9), GOLD, 4.0)
	ci.draw_arc(c + Vector2(0, -r * 0.1), r * 0.32, PI, TAU, 12, GOLD, r * 0.12, true)
	poly(ci, rrect_pts(Rect2(c + Vector2(-r * 0.42, -r * 0.12), Vector2(r * 0.84, r * 0.6)), r * 0.1), GOLD, INK, 0.0)


# ---- food -----------------------------------------------------------------

## Burger standing on `pos` (bottom center). Layers follow what is on the plate.
static func burger(ci: CanvasItem, pos: Vector2, s: float, patty: bool = true, cheese: bool = false, lettuce: bool = false) -> void:
	shadow(ci, pos + Vector2(0, 3) * s, Vector2(50, 8) * s)
	var w := OUT * s * 0.9
	poly(ci, rrect_pts(Rect2(pos + Vector2(-46, -22) * s, Vector2(92, 22) * s), 10 * s), Color("e39a45"), INK, w)
	ci.draw_line(pos + Vector2(-36, -17) * s, pos + Vector2(36, -17) * s, Color("ffe0a8"), 3 * s, true)
	var y := -22.0
	if lettuce:
		var p := PackedVector2Array()
		for i in 11:
			var x := -52.0 + 10.4 * float(i)
			p.append(pos + Vector2(x, y - (9.0 if i % 2 == 0 else 3.0)) * s)
		p.append(pos + Vector2(50, y + 3) * s)
		p.append(pos + Vector2(-50, y + 3) * s)
		poly(ci, p, Color("6fcf4c"), INK, w * 0.8)
		y -= 6.0
	if patty:
		poly(ci, rrect_pts(Rect2(pos + Vector2(-49, y - 17) * s, Vector2(98, 18) * s), 9 * s), Color("6e3717"), INK, w)
		ci.draw_line(pos + Vector2(-38, y - 12) * s, pos + Vector2(38, y - 12) * s, Color("b0703f"), 3 * s, true)
		for gx in [-24.0, 4.0, 28.0]:
			ci.draw_circle(pos + Vector2(gx, y - 5) * s, 1.8 * s, Color("2b1206"))
		y -= 17.0
	if cheese:
		var cp := PackedVector2Array([
			pos + Vector2(-52, y - 2) * s, pos + Vector2(52, y - 2) * s, pos + Vector2(46, y + 8) * s,
			pos + Vector2(38, y + 3) * s, pos + Vector2(28, y + 13) * s, pos + Vector2(18, y + 3) * s,
			pos + Vector2(-10, y + 4) * s, pos + Vector2(-20, y + 14) * s, pos + Vector2(-30, y + 4) * s,
			pos + Vector2(-52, y + 6) * s])
		poly(ci, cp, Color("ffd23a"), INK, w * 0.7)
		y -= 4.0
	var dome := ellipse_pts(pos + Vector2(0, y) * s, Vector2(50, 40) * s, 24, PI, TAU)
	poly(ci, dome, Color("f3a645"), INK, w)
	ci.draw_arc(pos + Vector2(0, y) * s, 30 * s, PI * 1.18, PI * 1.45, 10, SHINE, 6 * s, true)
	for sd in [Vector2(-22, -14), Vector2(-6, -26), Vector2(12, -24), Vector2(26, -12), Vector2(4, -12)]:
		var sp: Vector2 = pos + (sd + Vector2(0, y)) * s
		ci.draw_colored_polygon(ellipse_pts(sp, Vector2(5, 2.6) * s, 10), Color("fff4d2"))


static func fries(ci: CanvasItem, pos: Vector2, s: float, burnt: bool = false) -> void:
	shadow(ci, pos + Vector2(0, 2) * s, Vector2(30, 6) * s)
	var stick := Color("3a2a12") if burnt else Color("ffd34d")
	for i in 7:
		var x := -24.0 + 8.0 * float(i)
		var h := 46.0 + float(i % 3) * 6.0
		var tilt := float(i - 3) * 2.0
		var p := PackedVector2Array([pos + Vector2(x - 4 + tilt, -10 - h) * s, pos + Vector2(x + 4 + tilt, -10 - h) * s,
			pos + Vector2(x + 4, -20) * s, pos + Vector2(x - 4, -20) * s])
		poly(ci, p, stick, INK, 2.5 * s)
	var box := PackedVector2Array([pos + Vector2(-32, -44) * s, pos + Vector2(-16, -38) * s, pos + Vector2(0, -36) * s,
		pos + Vector2(16, -38) * s, pos + Vector2(32, -44) * s, pos + Vector2(24, 0) * s, pos + Vector2(-24, 0) * s])
	poly(ci, box, Color("e2291f"), INK, OUT * s * 0.8)
	ci.draw_arc(pos + Vector2(0, -26) * s, 10 * s, 0.2, PI - 0.2, 10, Color("ffd34d"), 4 * s, true)
	ci.draw_line(pos + Vector2(-24, -36) * s, pos + Vector2(-18, -6) * s, Color(1, 1, 1, 0.35), 4 * s, true)


## Paper cup. fill < 1 shows the cola level while it is being poured.
static func cola(ci: CanvasItem, pos: Vector2, s: float, fill: float = 1.0) -> void:
	shadow(ci, pos + Vector2(0, 2) * s, Vector2(24, 5) * s)
	var w := OUT * s * 0.8
	poly(ci, PackedVector2Array([pos + Vector2(-26, -70) * s, pos + Vector2(26, -70) * s, pos + Vector2(20, 0) * s, pos + Vector2(-20, 0) * s]),
		Color("f4f7fa"), INK, w)
	if fill < 1.0:
		if fill > 0.06:
			var top := -66.0 * fill
			var half := 20.0 + 6.0 * fill - 3.0
			ci.draw_colored_polygon(PackedVector2Array([pos + Vector2(-half, top) * s, pos + Vector2(half, top) * s,
				pos + Vector2(17, -3) * s, pos + Vector2(-17, -3) * s]), Color("6b2a10"))
	else:
		ci.draw_colored_polygon(PackedVector2Array([pos + Vector2(-24, -52) * s, pos + Vector2(24, -52) * s,
			pos + Vector2(22, -30) * s, pos + Vector2(-22, -30) * s]), Color("e1261d"))
		ci.draw_line(pos + Vector2(8, -76) * s, pos + Vector2(18, -104) * s, INK, 10 * s, true)
		ci.draw_line(pos + Vector2(8, -76) * s, pos + Vector2(18, -104) * s, Color("ff4f9a"), 5 * s, true)
		poly(ci, rrect_pts(Rect2(pos + Vector2(-30, -79) * s, Vector2(60, 11) * s), 5 * s), Color.WHITE, INK, w * 0.8)
	ci.draw_line(pos + Vector2(-18, -62) * s, pos + Vector2(-14, -10) * s, Color(1, 1, 1, 0.6), 4 * s, true)


static func pan(ci: CanvasItem, c: Vector2, r: float) -> void:
	circle(ci, c, r, Color("2a2d33"), Color("111214"), 6.0)
	ci.draw_arc(c, r * 0.8, 0.0, TAU, 32, Color("4b5058"), 3.0, true)
	ci.draw_arc(c, r * 0.9, PI * 1.1, PI * 1.45, 10, Color(1, 1, 1, 0.25), 4.0, true)


## Patty seen from above. f = cooking progress 0..1 (colour shifts raw -> brown).
static func patty_top(ci: CanvasItem, c: Vector2, r: float, kind: String, f: float = 0.0) -> void:
	var col := Color("e98b8b")
	match kind:
		"cooking":
			col = Color("e98b8b").lerp(Color("8a4a22"), clampf(f, 0.0, 1.0))
		"done":
			col = Color("7a3f1d")
		"burnt":
			col = Color("1e1410")
	poly(ci, ellipse_pts(c, Vector2(r, r * 0.85), 24), col, INK, 4.0)
	if kind == "done":
		for k in 3:
			var o := float(k - 1) * r * 0.42
			ci.draw_line(c + Vector2(-r * 0.6, o - r * 0.25), c + Vector2(r * 0.6, o + r * 0.25), Color("2f1405"), 4.0, true)
	elif kind == "burnt":
		ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.5, 0), c + Vector2(-r * 0.15, r * 0.2), c + Vector2(r * 0.1, -r * 0.15), c + Vector2(r * 0.5, r * 0.1)]), Color("e85a20"), 3.0, true)
	else:
		ci.draw_arc(c + Vector2(-r * 0.2, -r * 0.1), r * 0.3, PI, PI * 1.6, 8, Color(1, 1, 1, 0.5), 3.0, true)


# ---- stations -------------------------------------------------------------

static func meat_box(ci: CanvasItem, c: Vector2) -> void:
	shadow(ci, c + Vector2(0, 62), Vector2(64, 10))
	poly(ci, rrect_pts(Rect2(c + Vector2(-58, -10), Vector2(116, 70)), 10), Color("c0392b"))
	for k in 3:
		ci.draw_line(c + Vector2(-50, 8 + k * 18), c + Vector2(50, 8 + k * 18), Color("8e2418"), 3.0, true)
	for k in 3:
		var pc := c + Vector2(-34 + k * 34, -14 + (k % 2) * 4)
		poly(ci, ellipse_pts(pc, Vector2(24, 14), 18), Color("e98b8b"), INK, 4.0)
		ci.draw_arc(pc + Vector2(-6, -3), 8, PI, PI * 1.7, 6, Color(1, 1, 1, 0.5), 2.5, true)


static func bun_basket(ci: CanvasItem, c: Vector2) -> void:
	shadow(ci, c + Vector2(0, 62), Vector2(64, 10))
	for bx in [-24.0, 24.0]:
		var dome := ellipse_pts(c + Vector2(bx, 4), Vector2(34, 30), 18, PI, TAU)
		poly(ci, dome, Color("f3a645"), INK, 4.0)
		ci.draw_arc(c + Vector2(bx, 4), 20, PI * 1.2, PI * 1.45, 6, SHINE, 4.0, true)
	poly(ci, PackedVector2Array([c + Vector2(-62, 4), c + Vector2(62, 4), c + Vector2(50, 60), c + Vector2(-50, 60)]), Color("d9a25c"))
	for k in 3:
		ci.draw_line(c + Vector2(-56 + k * 4, 18 + k * 14), c + Vector2(56 - k * 4, 18 + k * 14), Color("a4652a"), 3.0, true)
	poly(ci, rrect_pts(Rect2(c + Vector2(-66, -2), Vector2(132, 12)), 6), Color("e9b672"))


static func cheese_block(ci: CanvasItem, c: Vector2) -> void:
	shadow(ci, c + Vector2(0, 62), Vector2(64, 10))
	poly(ci, rrect_pts(Rect2(c + Vector2(-62, 40), Vector2(124, 20)), 8), Color("c98a4b"))
	for k in 4:
		var y := 32.0 - float(k) * 12.0
		poly(ci, PackedVector2Array([c + Vector2(-48 + k * 2, y), c + Vector2(48 + k * 2, y), c + Vector2(54 + k * 2, y + 8), c + Vector2(-54 + k * 2, y + 8)]), Color("ffd23a"), INK, 3.5)
	ci.draw_circle(c + Vector2(-10, -4), 4, Color("e3a812"))
	ci.draw_circle(c + Vector2(18, 8), 3, Color("e3a812"))


static func lettuce_bowl(ci: CanvasItem, c: Vector2) -> void:
	shadow(ci, c + Vector2(0, 62), Vector2(60, 10))
	for lf in [Vector2(-30, 0), Vector2(0, -12), Vector2(30, 0), Vector2(-12, 8), Vector2(16, 8)]:
		var lc: Vector2 = c + lf
		poly(ci, ellipse_pts(lc, Vector2(26, 20), 16), Color("6fcf4c"), INK, 3.5)
		ci.draw_line(lc + Vector2(0, -12), lc + Vector2(0, 12), Color("3f9a2e"), 3.0, true)
	poly(ci, ellipse_pts(c + Vector2(0, 14), Vector2(64, 46), 20, 0.0, PI), Color("4a9fe0"))
	ci.draw_arc(c + Vector2(0, 14), 46, PI * 0.15, PI * 0.45, 8, Color(1, 1, 1, 0.45), 6.0, true)


static func potato_sack(ci: CanvasItem, c: Vector2) -> void:
	shadow(ci, c + Vector2(0, 62), Vector2(56, 10))
	poly(ci, PackedVector2Array([c + Vector2(-40, -20), c + Vector2(-26, -36), c + Vector2(26, -36), c + Vector2(40, -20),
		c + Vector2(50, 50), c + Vector2(30, 62), c + Vector2(-30, 62), c + Vector2(-50, 50)]), Color("d2b48c"))
	ci.draw_line(c + Vector2(-30, -18), c + Vector2(30, -18), Color("8a6a3a"), 4.0, true)
	for pp in [Vector2(-18, -40), Vector2(8, -44), Vector2(26, -36)]:
		poly(ci, ellipse_pts(c + pp, Vector2(16, 12), 14), Color("b07a3c"), INK, 3.0)
	ci.draw_arc(c + Vector2(0, 22), 18, 0.2, PI - 0.2, 10, Color("8a6a3a"), 3.0, true)


static func cup_stack(ci: CanvasItem, c: Vector2) -> void:
	shadow(ci, c + Vector2(0, 62), Vector2(40, 8))
	for k in 4:
		var y := 60.0 - float(k) * 16.0
		poly(ci, PackedVector2Array([c + Vector2(-30, y - 62), c + Vector2(30, y - 62), c + Vector2(23, y), c + Vector2(-23, y)]),
			Color("f4f7fa"), INK, 3.5)
		ci.draw_line(c + Vector2(-27, y - 50), c + Vector2(27, y - 50), Color("e1261d"), 5.0, true)


static func trash_bin(ci: CanvasItem, c: Vector2) -> void:
	shadow(ci, c + Vector2(0, 60), Vector2(46, 9))
	poly(ci, PackedVector2Array([c + Vector2(-40, -30), c + Vector2(40, -30), c + Vector2(32, 58), c + Vector2(-32, 58)]), Color("b3bec6"))
	for k in 3:
		var x := -16.0 + float(k) * 16.0
		ci.draw_line(c + Vector2(x, -18), c + Vector2(x * 0.85, 48), Color("7d8a95"), 4.0, true)
	poly(ci, rrect_pts(Rect2(c + Vector2(-48, -44), Vector2(96, 16)), 7), Color("d7dee4"))
	poly(ci, rrect_pts(Rect2(c + Vector2(-12, -54), Vector2(24, 12)), 4), Color("97a4af"), INK, 3.0)


static func grill_body(ci: CanvasItem, r: Rect2, t: float) -> void:
	poly(ci, rrect_pts(r, 16), Color("3a3e45"), Color("17191c"), 6.0)
	var inner := r.grow(-12)
	var glow := 0.45 + 0.1 * sin(t * 3.0)
	ci.draw_colored_polygon(ellipse_pts(inner.get_center() + Vector2(0, 16), inner.size * Vector2(0.5, 0.42), 24), Color(1.0, 0.45, 0.1, glow))
	var x := inner.position.x + 8.0
	while x < inner.end.x - 4.0:
		ci.draw_line(Vector2(x, inner.position.y + 6), Vector2(x, inner.end.y - 6), Color("1b1d20"), 4.0)
		x += 14.0
	ci.draw_line(r.position + Vector2(16, 6), Vector2(r.end.x - 16, r.position.y + 6), Color(1, 1, 1, 0.18), 4.0, true)


static func fryer_body(ci: CanvasItem, r: Rect2, active: bool, t: float) -> void:
	poly(ci, rrect_pts(r, 16), Color("c7d1d9"))
	ci.draw_rect(Rect2(r.position + Vector2(8, r.size.y * 0.55), Vector2(r.size.x - 16, r.size.y * 0.4)), Color(0, 0, 0, 0.08))
	var oil := Rect2(r.position + Vector2(16, 30), Vector2(r.size.x - 32, 92))
	poly(ci, rrect_pts(oil, 12), Color("f0b43a"), INK, 4.0)
	if active:
		for k in 5:
			var bx := oil.position.x + 18.0 + float(k) * (oil.size.x - 36.0) / 4.0
			var ph := fmod(t * (1.3 + float(k) * 0.2) + float(k) * 0.37, 1.0)
			ci.draw_circle(Vector2(bx, oil.end.y - 10.0 - ph * 60.0), 4.0 + float(k % 2) * 2.0, Color(1, 1, 1, 0.8 * (1.0 - ph)))
	ci.draw_line(Vector2(r.end.x - 12, r.position.y + 18), Vector2(r.end.x + 14, r.position.y + 18), INK, 7.0, true)
	ci.draw_circle(r.position + Vector2(26, r.size.y - 24), 8, GREEN if active else Color("9aa6b0"))


static func soda_body(ci: CanvasItem, r: Rect2, nozzles: Array) -> void:
	poly(ci, rrect_pts(r, 18), Color("e1261d"), INK, 6.0)
	var panel := Rect2(r.position + Vector2(18, 14), Vector2(r.size.x - 36, 44))
	poly(ci, rrect_pts(panel, 12), Color.WHITE, INK, 4.0)
	ci.draw_arc(panel.get_center() + Vector2(0, 20), 40, PI * 1.2, PI * 1.8, 12, Color("e1261d"), 6.0, true)
	ci.draw_rect(Rect2(r.position + Vector2(14, 70), Vector2(r.size.x - 28, r.size.y - 84)), Color("3a2418"))
	for nx in nozzles:
		poly(ci, rrect_pts(Rect2(Vector2(float(nx) - 12, r.position.y + 64), Vector2(24, 22)), 5), Color("c7d1d9"), INK, 3.0)
	ci.draw_line(r.position + Vector2(10, 20), r.position + Vector2(10, r.size.y - 20), Color(1, 1, 1, 0.3), 4.0, true)


static func register(ci: CanvasItem, c: Vector2) -> void:
	poly(ci, rrect_pts(Rect2(c + Vector2(-70, -40), Vector2(140, 70)), 12), Color("3fa8d6"))
	poly(ci, rrect_pts(Rect2(c + Vector2(-46, -86), Vector2(92, 46)), 10), Color("2a3a48"))
	ci.draw_rect(Rect2(c + Vector2(-36, -78), Vector2(72, 24)), Color("7dffb0"))
	for k in 6:
		ci.draw_circle(c + Vector2(-42 + (k % 3) * 42, -18 + int(k / 3.0) * 22), 7, Color.WHITE)


# ---- people ---------------------------------------------------------------

## A customer standing behind the counter. `base` is the waist (hidden by the
## counter). look: resolved colours + style ints. mood: happy / ok / angry.
static func person(ci: CanvasItem, base: Vector2, s: float, look: Dictionary, mood: String, badge: String, bob: float) -> void:
	var skin: Color = look["skin"]
	var shirt: Color = look["shirt"]
	var hair: Color = look["hair"]
	var eye: Color = look["eye"]
	var style: int = look["style"]
	var o := base + Vector2(0, bob)
	var w := OUT * s
	# body
	poly(ci, ellipse_pts(o + Vector2(0, -10) * s, Vector2(84, 66) * s, 30), shirt, INK, w)
	ci.draw_colored_polygon(ellipse_pts(o + Vector2(0, 16) * s, Vector2(80, 40) * s, 24), Color(0, 0, 0, 0.14))
	ci.draw_arc(o + Vector2(0, -10) * s, 70 * s, PI * 1.15, PI * 1.4, 10, Color(1, 1, 1, 0.25), 8 * s, true)
	poly(ci, rrect_pts(Rect2(o + Vector2(-18, -98) * s, Vector2(36, 42) * s), 8 * s), skin, INK, w)
	poly(ci, PackedVector2Array([o + Vector2(-26, -66) * s, o + Vector2(0, -44) * s, o + Vector2(26, -66) * s,
		o + Vector2(14, -70) * s, o + Vector2(0, -58) * s, o + Vector2(-14, -70) * s]), Color.WHITE, INK, w * 0.7)
	var hc := o + Vector2(0, -150) * s
	# hair behind the head (long style)
	if style == 1:
		poly(ci, ellipse_pts(o + Vector2(0, -138) * s, Vector2(66, 76) * s, 28), hair, INK, w)
	# ears + head
	circle(ci, o + Vector2(-54, -148) * s, 12 * s, skin, INK, w * 0.8)
	circle(ci, o + Vector2(54, -148) * s, 12 * s, skin, INK, w * 0.8)
	poly(ci, ellipse_pts(hc, Vector2(54, 60) * s, 32), skin, INK, w)
	ci.draw_colored_polygon(ellipse_pts(o + Vector2(0, -116) * s, Vector2(40, 20) * s, 20), Color(0.55, 0.25, 0.1, 0.10))
	if mood == "angry":
		ci.draw_colored_polygon(ellipse_pts(hc, Vector2(50, 56) * s, 24), Color(1, 0.15, 0.15, 0.18))
	_hair(ci, o, s, w, style, hair, shirt)
	# eyes + brows
	var brow := hair.darkened(0.25) if hair.get_luminance() > 0.25 else hair
	for ex in [-20.0, 20.0]:
		var ec := o + Vector2(ex, -152) * s
		var side := signf(ex)
		if mood == "happy":
			ci.draw_arc(ec + Vector2(0, 4) * s, 10 * s, PI * 1.1, PI * 1.9, 10, INK, 5 * s, true)
			ci.draw_arc(o + Vector2(ex, -174) * s, 14 * s, PI * 1.2, PI * 1.8, 8, brow, 6 * s, true)
		elif mood == "angry":
			poly(ci, ellipse_pts(ec, Vector2(11, 8) * s, 16), Color.WHITE, INK, 3 * s)
			ci.draw_circle(ec + Vector2(side * -1.0, 1) * s, 5.5 * s, eye)
			ci.draw_circle(ec + Vector2(side * -1.0, 1) * s, 2.8 * s, Color("1a0f0a"))
			ci.draw_line(o + Vector2(ex * 1.7, -178) * s, o + Vector2(ex * 0.5, -166) * s, brow, 7 * s, true)
		else:
			poly(ci, ellipse_pts(ec, Vector2(11, 13) * s, 16), Color.WHITE, INK, 3 * s)
			ci.draw_circle(ec + Vector2(1, 2) * s, 7 * s, eye)
			ci.draw_circle(ec + Vector2(1, 2) * s, 3.6 * s, Color("1a0f0a"))
			ci.draw_circle(ec + Vector2(3.5, -2) * s, 2.2 * s, Color.WHITE)
			ci.draw_arc(o + Vector2(ex, -174) * s, 14 * s, PI * 1.2, PI * 1.8, 8, brow, 6 * s, true)
		if bool(look.get("lash", false)):
			ci.draw_line(ec + Vector2(side * 10, -6) * s, ec + Vector2(side * 17, -11) * s, INK, 3 * s, true)
		if bool(look.get("glasses", false)):
			poly(ci, rrect_pts(Rect2(ec + Vector2(-15, -12) * s, Vector2(30, 24) * s), 9 * s), Color(1, 1, 1, 0.15), INK, 4 * s)
	if bool(look.get("glasses", false)):
		ci.draw_line(o + Vector2(-5, -152) * s, o + Vector2(5, -152) * s, INK, 4 * s, true)
	# nose, cheeks, mouth
	ci.draw_arc(o + Vector2(2, -134) * s, 7 * s, -0.3, PI * 0.7, 8, Color(INK, 0.5), 3.5 * s, true)
	var blush := Color(1, 0.4, 0.4, 0.55 if mood == "angry" else 0.32)
	ci.draw_colored_polygon(ellipse_pts(o + Vector2(-33, -126) * s, Vector2(10, 6) * s, 12), blush)
	ci.draw_colored_polygon(ellipse_pts(o + Vector2(33, -126) * s, Vector2(10, 6) * s, 12), blush)
	match mood:
		"happy":
			poly(ci, ellipse_pts(o + Vector2(0, -120) * s, Vector2(20, 15) * s, 14, 0.0, PI), Color("7a1f1a"), INK, 3.5 * s)
			ci.draw_colored_polygon(ellipse_pts(o + Vector2(0, -110) * s, Vector2(9, 4) * s, 10), Color("ff7d7d"))
		"angry":
			ci.draw_arc(o + Vector2(0, -104) * s, 14 * s, PI + 0.4, TAU - 0.4, 10, INK, 4.5 * s, true)
		_:
			ci.draw_arc(o + Vector2(0, -126) * s, 14 * s, 0.35, PI - 0.35, 10, INK, 4.5 * s, true)
	_badge(ci, o, s, badge)


static func _hair(ci: CanvasItem, o: Vector2, s: float, w: float, style: int, hair: Color, shirt: Color) -> void:
	var top := o + Vector2(0, -168) * s
	match style:
		2:
			ci.draw_arc(o + Vector2(0, -156) * s, 54 * s, PI * 0.92, PI * 1.12, 8, hair, 10 * s, true)
			ci.draw_arc(o + Vector2(0, -156) * s, 54 * s, PI * 1.88, PI * 2.08, 8, hair, 10 * s, true)
			return
		3:
			circle(ci, o + Vector2(0, -222) * s, 22 * s, hair, INK, w)
		4:
			for a in [PI * 1.02, PI * 1.22, PI * 1.5, PI * 1.78, PI * 1.98]:
				circle(ci, o + Vector2(0, -158) * s + Vector2(cos(a), sin(a)) * 52 * s, 22 * s, hair, INK, w * 0.8)
			return
		5:
			var cap := shirt.darkened(0.2)
			poly(ci, ellipse_pts(top, Vector2(58, 48) * s, 20, PI, TAU), cap, INK, w)
			poly(ci, rrect_pts(Rect2(o + Vector2(-30, -176) * s, Vector2(96, 14) * s), 6 * s), cap, INK, w)
			ci.draw_circle(o + Vector2(0, -214) * s, 6 * s, cap.lightened(0.3))
			return
		6:
			var sp := PackedVector2Array()
			for k in 11:
				var a := PI + PI * float(k) / 10.0
				var rad := (66.0 if k % 2 == 1 else 50.0) * s
				sp.append(o + Vector2(0, -164) * s + Vector2(cos(a) * rad, sin(a) * rad * 0.9))
			poly(ci, sp, hair, INK, w)
			return
	poly(ci, ellipse_pts(top, Vector2(58, 46) * s, 20, PI, TAU), hair, INK, w)
	ci.draw_arc(top, 34 * s, PI * 1.2, PI * 1.45, 8, Color(1, 1, 1, 0.3), 6 * s, true)


static func _badge(ci: CanvasItem, o: Vector2, s: float, badge: String) -> void:
	match badge:
		"crown":
			var c := o + Vector2(0, -6) * s
			poly(ci, PackedVector2Array([c + Vector2(-28, -200) * s, c + Vector2(-16, -222) * s, c + Vector2(-6, -204) * s,
				c + Vector2(0, -228) * s, c + Vector2(6, -204) * s, c + Vector2(16, -222) * s, c + Vector2(28, -200) * s,
				c + Vector2(26, -186) * s, c + Vector2(-26, -186) * s]), GOLD, INK, 4 * s)
			ci.draw_circle(c + Vector2(0, -194) * s, 4 * s, RED)
		"bolt":
			var c := o + Vector2(70, -196) * s
			poly(ci, PackedVector2Array([c + Vector2(4, -30) * s, c + Vector2(-14, 2) * s, c + Vector2(-2, 2) * s,
				c + Vector2(-8, 28) * s, c + Vector2(14, -6) * s, c + Vector2(2, -6) * s]), Color("ffe14a"), INK, 3.5 * s)
		"critic":
			poly(ci, ellipse_pts(o + Vector2(-6, -206) * s, Vector2(50, 15) * s, 20), Color("5b2a6e"), INK, 4 * s)
			ci.draw_circle(o + Vector2(-6, -222) * s, 5 * s, Color("5b2a6e"))
			ci.draw_arc(o + Vector2(20, -152) * s, 16 * s, 0.0, TAU, 20, GOLD, 4 * s, true)
			ci.draw_line(o + Vector2(34, -144) * s, o + Vector2(44, -100) * s, GOLD, 2.5 * s, true)
		"boss":
			poly(ci, rrect_pts(Rect2(o + Vector2(-42, -224) * s, Vector2(84, 30) * s), 8 * s), GOLD, INK, 4 * s)
			for bx in [-26.0, 0.0, 26.0]:
				circle(ci, o + Vector2(bx, -246 - (14.0 if bx == 0.0 else 0.0)) * s, 26 * s, GOLD, INK, 4 * s)
			poly(ci, rrect_pts(Rect2(o + Vector2(-40, -230) * s, Vector2(80, 26) * s), 6 * s), GOLD, INK, 0.0)
			ci.draw_circle(o + Vector2(0, -212) * s, 6 * s, RED)
		"kid":
			poly(ci, ellipse_pts(o + Vector2(0, -186) * s, Vector2(50, 34) * s, 18, PI, TAU), Color("2f7fd8"), INK, 4 * s)
			ci.draw_line(o + Vector2(0, -220) * s, o + Vector2(0, -236) * s, INK, 4 * s, true)
			poly(ci, ellipse_pts(o + Vector2(-14, -238) * s, Vector2(14, 5) * s, 10), RED, INK, 3 * s)
			poly(ci, ellipse_pts(o + Vector2(14, -238) * s, Vector2(14, 5) * s, 10), GOLD, INK, 3 * s)
