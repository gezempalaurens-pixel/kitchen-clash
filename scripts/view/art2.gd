class_name Art2
extends RefCounted
## More cartoon art: bakery, pizzeria, power-up icons and the player chef.
## Same rules as Art: thick ink outlines, soft shadow, glossy highlight.

const INK := Art.INK


# ---- food -----------------------------------------------------------------

static func cupcake(ci: CanvasItem, pos: Vector2, s: float, frosting: bool, sprinkles: bool, cherry: bool) -> void:
	Art.shadow(ci, pos + Vector2(0, 3) * s, Vector2(40, 7) * s)
	var w := Art.OUT * s * 0.85
	Art.poly(ci, PackedVector2Array([pos + Vector2(-34, -40) * s, pos + Vector2(34, -40) * s, pos + Vector2(26, 0) * s, pos + Vector2(-26, 0) * s]), Color("e85d9a"), INK, w)
	for k in 4:
		var x := -22.0 + float(k) * 15.0
		ci.draw_line(pos + Vector2(x, -36) * s, pos + Vector2(x * 0.8, -4) * s, Color("ffb3d1"), 3.0 * s, true)
	Art.poly(ci, Art.ellipse_pts(pos + Vector2(0, -40) * s, Vector2(38, 24) * s, 22, PI, TAU), Color("c98a4b"), INK, w)
	var top := -52.0
	if frosting:
		for b in [Vector2(-22, -48), Vector2(22, -48), Vector2(-10, -60), Vector2(10, -60), Vector2(0, -72)]:
			Art.circle(ci, pos + b * s, 17 * s, Color("ffc2dc"), INK, w * 0.7)
		ci.draw_arc(pos + Vector2(-6, -68) * s, 8 * s, PI * 1.1, PI * 1.6, 6, Color(1, 1, 1, 0.7), 3 * s, true)
		top = -84.0
	if sprinkles and frosting:
		var cols := [Color("3cc8d8"), Color("ffd23a"), Color("7cc35a"), Color("8a5cf0"), Color("ff7a45")]
		var spots := [Vector2(-24, -52), Vector2(-8, -64), Vector2(14, -58), Vector2(24, -46), Vector2(2, -76), Vector2(-14, -48)]
		for k in spots.size():
			var c: Vector2 = pos + spots[k] * s
			ci.draw_line(c, c + Vector2(5, -3) * s, cols[k % cols.size()], 3.2 * s, true)
	if cherry:
		ci.draw_line(pos + Vector2(2, top - 6) * s, pos + Vector2(10, top - 22) * s, Color("3f9a2e"), 3 * s, true)
		Art.circle(ci, pos + Vector2(0, top) * s, 10 * s, Color("e0192b"), INK, w * 0.7)
		ci.draw_circle(pos + Vector2(-3, top - 3) * s, 2.5 * s, Color(1, 1, 1, 0.8))


static func pizza(ci: CanvasItem, pos: Vector2, s: float, comp: Dictionary) -> void:
	Art.shadow(ci, pos + Vector2(0, 3) * s, Vector2(56, 9) * s)
	var c := pos + Vector2(0, -26) * s
	var w := Art.OUT * s * 0.8
	Art.poly(ci, Art.rrect_pts(Rect2(c + Vector2(48, -6) * s, Vector2(26, 12) * s), 5 * s), Color("b9743a"), INK, w * 0.8)
	Art.poly(ci, Art.ellipse_pts(c, Vector2(54, 26) * s, 26), Color("c98a4b"), INK, w)
	if not comp.has("crust"):
		ci.draw_arc(c, 30 * s, PI * 1.1, PI * 1.4, 8, Color(1, 1, 1, 0.3), 4 * s, true)
		for x in [-20.0, 0.0, 20.0]:
			ci.draw_line(c + Vector2(x - 8, -10) * s, c + Vector2(x + 8, 10) * s, Color("a86426"), 2.5 * s, true)
		return
	Art.poly(ci, Art.ellipse_pts(c, Vector2(46, 21) * s, 24), Color("e9b46a"), INK, w * 0.8)
	if comp.has("sauce"):
		ci.draw_colored_polygon(Art.ellipse_pts(c, Vector2(38, 16) * s, 22), Color("d9381e"))
	if comp.has("mozzarella"):
		for b in [Vector2(-18, -4), Vector2(10, -8), Vector2(20, 4), Vector2(-4, 6), Vector2(-26, 4)]:
			ci.draw_colored_polygon(Art.ellipse_pts(c + b * s, Vector2(9, 5) * s, 10), Color("fff5d6"))
	if comp.has("pepperoni"):
		for b in [Vector2(-12, -6), Vector2(14, 0), Vector2(-2, 8), Vector2(26, -6)]:
			Art.poly(ci, Art.ellipse_pts(c + b * s, Vector2(7, 4) * s, 12), Color("b3261e"), INK, 2.0 * s)
	if comp.has("mushroom"):
		for b in [Vector2(-24, -2), Vector2(6, -8), Vector2(18, 8)]:
			Art.poly(ci, Art.ellipse_pts(c + b * s, Vector2(7, 4) * s, 10, PI, TAU), Color("d9c3a0"), INK, 2.0 * s)
	if comp.has("cut"):
		for a in [0.0, PI / 3.0, 2.0 * PI / 3.0]:
			var d := Vector2(cos(a) * 46.0, sin(a) * 21.0) * s
			ci.draw_line(c - d, c + d, Color(0.25, 0.1, 0.05, 0.75), 2.5 * s, true)


static func croissant(ci: CanvasItem, pos: Vector2, s: float, burnt: bool = false) -> void:
	Art.shadow(ci, pos + Vector2(0, 2) * s, Vector2(40, 7) * s)
	var col := Color("3a2a12") if burnt else Color("e8a64a")
	var c := pos + Vector2(0, -22) * s
	var pts := PackedVector2Array()
	for i in 13:
		var a := PI + PI * float(i) / 12.0
		pts.append(c + Vector2(cos(a) * 44.0, sin(a) * 26.0) * s)
	for i in 13:
		var a := TAU - PI * float(i) / 12.0
		pts.append(c + Vector2(cos(a) * 28.0, sin(a) * 6.0 + 10.0) * s)
	Art.poly(ci, pts, col, INK, Art.OUT * s * 0.8)
	for x in [-20.0, -6.0, 8.0, 22.0]:
		ci.draw_line(c + Vector2(x, -20) * s, c + Vector2(x * 0.7, 4) * s, col.darkened(0.25), 3 * s, true)
	if not burnt:
		ci.draw_arc(c + Vector2(-6, -4) * s, 24 * s, PI * 1.15, PI * 1.45, 8, Art.SHINE, 4 * s, true)


static func coffee(ci: CanvasItem, pos: Vector2, s: float, fill: float = 1.0) -> void:
	Art.shadow(ci, pos + Vector2(0, 2) * s, Vector2(34, 6) * s)
	Art.poly(ci, Art.ellipse_pts(pos + Vector2(0, -4) * s, Vector2(36, 8) * s, 18), Color.WHITE, INK, 3.5 * s)
	ci.draw_arc(pos + Vector2(26, -32) * s, 12 * s, -PI / 2.0, PI / 2.0, 10, INK, 6 * s, true)
	ci.draw_arc(pos + Vector2(26, -32) * s, 12 * s, -PI / 2.0, PI / 2.0, 10, Color.WHITE, 3 * s, true)
	Art.poly(ci, Art.rrect_pts(Rect2(pos + Vector2(-26, -56) * s, Vector2(52, 52) * s), 12 * s), Color.WHITE, INK, 4 * s)
	if fill > 0.05:
		var h := 40.0 * clampf(fill, 0.0, 1.0)
		ci.draw_rect(Rect2(pos + Vector2(-20, -10 - h) * s, Vector2(40, h) * s), Color("6b3a1a"))
	if fill >= 1.0:
		for k in 2:
			ci.draw_arc(pos + Vector2(-8 + k * 14, -70) * s, 6 * s, PI * 0.5, PI * 1.5, 6, Color(1, 1, 1, 0.8), 3 * s, true)


static func lemonade(ci: CanvasItem, pos: Vector2, s: float, fill: float = 1.0) -> void:
	Art.shadow(ci, pos + Vector2(0, 2) * s, Vector2(24, 5) * s)
	var glass := PackedVector2Array([pos + Vector2(-24, -72) * s, pos + Vector2(24, -72) * s, pos + Vector2(18, 0) * s, pos + Vector2(-18, 0) * s])
	Art.poly(ci, glass, Color(0.85, 0.95, 1.0, 0.6), INK, 4 * s)
	if fill > 0.05:
		var top := -68.0 * clampf(fill, 0.0, 1.0)
		ci.draw_colored_polygon(PackedVector2Array([pos + Vector2(-17 - 5 * fill, top) * s, pos + Vector2(17 + 5 * fill, top) * s, pos + Vector2(15, -4) * s, pos + Vector2(-15, -4) * s]), Color("ffe14a"))
	if fill >= 1.0:
		Art.poly(ci, Art.ellipse_pts(pos + Vector2(20, -72) * s, Vector2(12, 12) * s, 14), Color("fff27a"), INK, 3 * s)
		ci.draw_line(pos + Vector2(-6, -60) * s, pos + Vector2(4, -96) * s, Color("ff4f9a"), 5 * s, true)
	ci.draw_line(pos + Vector2(-16, -62) * s, pos + Vector2(-12, -10) * s, Color(1, 1, 1, 0.7), 4 * s, true)


static func risen_dough(ci: CanvasItem, pos: Vector2, s: float, puff: float = 1.0, col: Color = Color("f6dfb0")) -> void:
	Art.shadow(ci, pos + Vector2(0, 2) * s, Vector2(30, 6) * s)
	var r := Vector2(28, 14 + 12 * puff) * s
	Art.poly(ci, Art.ellipse_pts(pos + Vector2(0, -r.y) , r, 20, PI, TAU), col, INK, 4 * s)
	ci.draw_arc(pos + Vector2(-6, -r.y * 0.9), 12 * s, PI * 1.2, PI * 1.5, 6, Color(1, 1, 1, 0.6), 3 * s, true)


## Generic plated dish by its base ingredient.
static func plated(ci: CanvasItem, pos: Vector2, s: float, base: String, comp: Dictionary) -> void:
	match base:
		"cupcake":
			cupcake(ci, pos, s, comp.has("frosting"), comp.has("sprinkles"), comp.has("cherry"))
		"board":
			pizza(ci, pos, s, comp)
		_:
			Art.burger(ci, pos, s, comp.has("patty"), comp.has("cheese"), comp.has("lettuce"))


## Held or drink item by icon name.
static func item(ci: CanvasItem, icon: String, pos: Vector2, s: float, fill: float = 1.0, burnt: bool = false) -> void:
	match icon:
		"fries":
			Art.fries(ci, pos, s, burnt)
		"cola":
			Art.cola(ci, pos, s, fill)
		"coffee":
			coffee(ci, pos, s, fill)
		"lemonade":
			lemonade(ci, pos, s, fill)
		"croissant":
			croissant(ci, pos, s, burnt)
		"risen_dough":
			risen_dough(ci, pos, s)
		_:
			Art.circle(ci, pos + Vector2(0, -24) * s, 22 * s, Color("cccccc"))


# ---- ingredient sources -----------------------------------------------------

static func source(ci: CanvasItem, icon: String, c: Vector2) -> void:
	match icon:
		"meat_box":
			Art.meat_box(ci, c)
		"bun_basket":
			Art.bun_basket(ci, c)
		"cheese_block":
			Art.cheese_block(ci, c)
		"lettuce_bowl":
			Art.lettuce_bowl(ci, c)
		"potato_sack":
			Art.potato_sack(ci, c)
		"cup_stack":
			Art.cup_stack(ci, c)
		"dough_tub":
			_tub(ci, c, Color("9fd8ff"))
			for b in [Vector2(-22, -6), Vector2(8, -10), Vector2(24, 0)]:
				Art.poly(ci, Art.ellipse_pts(c + b, Vector2(18, 12), 14), Color("f6dfb0"), INK, 3.0)
		"cupcake_tray":
			Art.poly(ci, Art.rrect_pts(Rect2(c + Vector2(-62, 30), Vector2(124, 22)), 8), Color("b8c4cc"))
			for x in [-36.0, 0.0, 36.0]:
				cupcake(ci, c + Vector2(x, 36), 0.5, false, false, false)
		"frosting_bowl":
			_bowl(ci, c, Color("ffc2dc"), Color("e85d9a"))
		"sprinkle_jar":
			Art.poly(ci, Art.rrect_pts(Rect2(c + Vector2(-34, -40), Vector2(68, 96)), 14), Color(0.9, 0.97, 1.0, 0.8))
			var cols := [Color("3cc8d8"), Color("ffd23a"), Color("7cc35a"), Color("8a5cf0"), Color("ff7a45")]
			for k in 18:
				var p := c + Vector2(-22 + (k * 13) % 44, 46 - int(k / 4.0) * 12)
				ci.draw_line(p, p + Vector2(6, -3), cols[k % 5], 4.0, true)
			Art.poly(ci, Art.rrect_pts(Rect2(c + Vector2(-38, -52), Vector2(76, 16)), 6), Color("e85d9a"))
		"cherry_bowl":
			_bowl(ci, c, Color("e0192b"), Color("ffd1dc"), true)
		"board_stack":
			for k in 3:
				var y := 40.0 - float(k) * 14.0
				Art.poly(ci, Art.ellipse_pts(c + Vector2(0, y), Vector2(56, 16), 20), Color("c98a4b"))
		"dough_ball":
			Art.poly(ci, Art.rrect_pts(Rect2(c + Vector2(-60, 30), Vector2(120, 24)), 10), Color("b9743a"))
			for b in [Vector2(-28, 22), Vector2(10, 18), Vector2(36, 26)]:
				Art.poly(ci, Art.ellipse_pts(c + b, Vector2(22, 16), 16), Color("f6dfb0"), INK, 3.5)
		"sauce_pot":
			_bowl(ci, c, Color("d9381e"), Color("c7d1d9"))
			ci.draw_line(c + Vector2(20, -6), c + Vector2(44, -46), Color("b9743a"), 8.0, true)
		"mozzarella_bowl":
			_bowl(ci, c, Color("fff5d6"), Color("4a9fe0"), true)
		"pepperoni_plate":
			Art.poly(ci, Art.ellipse_pts(c + Vector2(0, 30), Vector2(60, 20), 20), Color.WHITE)
			for b in [Vector2(-26, 22), Vector2(0, 18), Vector2(26, 22), Vector2(-12, 32), Vector2(14, 32)]:
				Art.poly(ci, Art.ellipse_pts(c + b, Vector2(14, 8), 14), Color("b3261e"), INK, 3.0)
		"mushroom_bowl":
			_bowl(ci, c, Color("d9c3a0"), Color("7cc35a"), true)
		"pizza_cutter":
			Art.poly(ci, Art.rrect_pts(Rect2(c + Vector2(-8, -50), Vector2(16, 60)), 6), Color("b9743a"))
			Art.circle(ci, c + Vector2(0, 30), 30, Color("d7dee4"), INK, 5.0)
			ci.draw_circle(c + Vector2(0, 30), 6, INK)
		_:
			Art.poly(ci, Art.rrect_pts(Rect2(c - Vector2(50, 40), Vector2(100, 90)), 12), Color("d9a25c"))


static func _tub(ci: CanvasItem, c: Vector2, col: Color) -> void:
	Art.shadow(ci, c + Vector2(0, 62), Vector2(60, 10))
	Art.poly(ci, PackedVector2Array([c + Vector2(-58, 0), c + Vector2(58, 0), c + Vector2(48, 60), c + Vector2(-48, 60)]), col)


static func _bowl(ci: CanvasItem, c: Vector2, food: Color, bowl: Color, chunks: bool = false) -> void:
	Art.shadow(ci, c + Vector2(0, 62), Vector2(60, 10))
	if chunks:
		for b in [Vector2(-28, 6), Vector2(0, -2), Vector2(28, 6), Vector2(-12, 12), Vector2(14, 12)]:
			Art.circle(ci, c + b, 13, food, INK, 3.0)
	else:
		Art.poly(ci, Art.ellipse_pts(c + Vector2(0, 12), Vector2(56, 22), 20, PI, TAU), food, INK, 4.0)
	Art.poly(ci, Art.ellipse_pts(c + Vector2(0, 14), Vector2(64, 46), 20, 0.0, PI), bowl)
	ci.draw_arc(c + Vector2(0, 14), 46, PI * 0.15, PI * 0.45, 8, Color(1, 1, 1, 0.45), 6.0, true)


# ---- appliance bodies ---------------------------------------------------------

static func appliance_body(ci: CanvasItem, art: String, r: Rect2, active: bool, t: float, nozzles: Array) -> void:
	match art:
		"grill":
			Art.grill_body(ci, r, t)
		"fryer":
			Art.fryer_body(ci, r, active, t)
		"soda":
			Art.soda_body(ci, r, nozzles)
		"coffee":
			_machine(ci, r, nozzles, Color("5b3a2a"), Color("d9a466"))
		"lemon":
			_machine(ci, r, nozzles, Color("f6c945"), Color("7cc35a"))
		"proofer":
			Art.poly(ci, Art.rrect_pts(r, 16), Color("e6edf2"))
			var win := r.grow(-16)
			Art.poly(ci, Art.rrect_pts(win, 10), Color(1.0, 0.85, 0.55, 0.55 + (0.15 * sin(t * 2.0) if active else 0.0)), INK, 4.0)
			ci.draw_line(win.position + Vector2(10, 10), win.position + Vector2(10, win.size.y - 10), Color(1, 1, 1, 0.5), 5.0, true)
		"oven":
			Art.poly(ci, Art.rrect_pts(r, 16), Color("b8c4cc"))
			var win := Rect2(r.position + Vector2(16, 30), r.size - Vector2(32, 70))
			Art.poly(ci, Art.rrect_pts(win, 10), Color(1.0, 0.5, 0.15, 0.75 if active else 0.25), INK, 4.0)
			for k in 3:
				ci.draw_circle(r.position + Vector2(30 + k * 26, r.size.y - 20), 7, INK)
		"stone_oven":
			var dome := Art.ellipse_pts(r.get_center() + Vector2(0, r.size.y * 0.42), Vector2(r.size.x * 0.5, r.size.y * 0.85), 26, PI, TAU)
			Art.poly(ci, dome, Color("b5523b"))
			for k in 4:
				var y := r.position.y + 30.0 + float(k) * 32.0
				ci.draw_line(Vector2(r.position.x + 30, y), Vector2(r.end.x - 30, y), Color("8a3a26"), 3.0, true)
			var mouth := Art.ellipse_pts(r.get_center() + Vector2(0, r.size.y * 0.42), Vector2(r.size.x * 0.36, r.size.y * 0.5), 22, PI, TAU)
			Art.poly(ci, mouth, Color("2a1410"), INK, 4.0)
			var glow := 0.4 + 0.15 * sin(t * 5.0)
			ci.draw_colored_polygon(Art.ellipse_pts(r.get_center() + Vector2(0, r.size.y * 0.38), Vector2(r.size.x * 0.28, r.size.y * 0.18), 18), Color(1.0, 0.45, 0.1, glow))
		_:
			Art.poly(ci, Art.rrect_pts(r, 16), Color("c7d1d9"))


static func _machine(ci: CanvasItem, r: Rect2, nozzles: Array, body: Color, accent: Color) -> void:
	Art.poly(ci, Art.rrect_pts(r, 18), body, INK, 6.0)
	var panel := Rect2(r.position + Vector2(18, 14), Vector2(r.size.x - 36, 44))
	Art.poly(ci, Art.rrect_pts(panel, 12), accent, INK, 4.0)
	ci.draw_rect(Rect2(r.position + Vector2(14, 70), Vector2(r.size.x - 28, r.size.y - 84)), Color("3a2418"))
	for nx in nozzles:
		Art.poly(ci, Art.rrect_pts(Rect2(Vector2(float(nx) - 12, r.position.y + 64), Vector2(24, 22)), 5), Color("c7d1d9"), INK, 3.0)
	ci.draw_line(r.position + Vector2(10, 20), r.position + Vector2(10, r.size.y - 20), Color(1, 1, 1, 0.3), 4.0, true)


# ---- power-up icons ------------------------------------------------------------

static func powerup_icon(ci: CanvasItem, icon: String, c: Vector2, r: float) -> void:
	match icon:
		"pepper":
			Art.poly(ci, PackedVector2Array([c + Vector2(-r * 0.2, -r * 0.6), c + Vector2(r * 0.5, -r * 0.2), c + Vector2(r * 0.3, r * 0.5), c + Vector2(-r * 0.4, r * 0.7), c + Vector2(-r * 0.55, r * 0.1)]), Color("e0192b"), INK, 3.0)
			ci.draw_line(c + Vector2(-r * 0.2, -r * 0.6), c + Vector2(-r * 0.05, -r * 0.85), Color("3f9a2e"), 4.0, true)
		"puddle":
			Art.poly(ci, Art.ellipse_pts(c + Vector2(0, r * 0.3), Vector2(r * 0.8, r * 0.35), 18), Color("5aa9e6"), INK, 3.0)
			Art.poly(ci, PackedVector2Array([c + Vector2(0, -r * 0.7), c + Vector2(r * 0.3, -r * 0.1), c + Vector2(-r * 0.3, -r * 0.1)]), Color("5aa9e6"), INK, 3.0)
		"clock":
			Art.circle(ci, c, r * 0.7, Color.WHITE, INK, 4.0)
			ci.draw_line(c, c + Vector2(0, -r * 0.45), INK, 4.0, true)
			ci.draw_line(c, c + Vector2(r * 0.35, 0), INK, 4.0, true)
		"smoke":
			for b in [Vector2(-0.3, 0.1), Vector2(0.25, 0.05), Vector2(0, -0.3)]:
				Art.circle(ci, c + b * r, r * 0.38, Color("9aa6b0"), INK, 3.0)
		"ice":
			Art.poly(ci, Art.rrect_pts(Rect2(c - Vector2(r * 0.6, r * 0.6), Vector2(r * 1.2, r * 1.2)), r * 0.2), Color("bfe8ff"), INK, 3.0)
			ci.draw_line(c + Vector2(-r * 0.3, -r * 0.3), c + Vector2(-r * 0.05, -r * 0.45), Color.WHITE, 4.0, true)
		"shield":
			Art.poly(ci, PackedVector2Array([c + Vector2(0, -r * 0.75), c + Vector2(r * 0.6, -r * 0.45), c + Vector2(r * 0.5, r * 0.3), c + Vector2(0, r * 0.75), c + Vector2(-r * 0.5, r * 0.3), c + Vector2(-r * 0.6, -r * 0.45)]), Color("2f7fd8"), INK, 3.0)
			ci.draw_line(c + Vector2(-r * 0.25, 0), c + Vector2(-r * 0.05, r * 0.2), Color.WHITE, 4.0, true)
			ci.draw_line(c + Vector2(-r * 0.05, r * 0.2), c + Vector2(r * 0.3, -r * 0.2), Color.WHITE, 4.0, true)
		"flame":
			Art.poly(ci, PackedVector2Array([c + Vector2(0, -r * 0.8), c + Vector2(r * 0.5, 0), c + Vector2(r * 0.3, r * 0.6), c + Vector2(-r * 0.3, r * 0.6), c + Vector2(-r * 0.5, 0)]), Color("ff9a1a"), INK, 3.0)
			Art.poly(ci, PackedVector2Array([c + Vector2(0, -r * 0.2), c + Vector2(r * 0.22, r * 0.25), c + Vector2(0, r * 0.5), c + Vector2(-r * 0.22, r * 0.25)]), Color("ffe14a"), INK, 0.0)
		"note":
			Art.circle(ci, c + Vector2(-r * 0.25, r * 0.4), r * 0.22, INK, INK, 0.0)
			ci.draw_line(c + Vector2(-r * 0.05, r * 0.4), c + Vector2(-r * 0.05, -r * 0.6), INK, 4.0, true)
			ci.draw_line(c + Vector2(-r * 0.05, -r * 0.6), c + Vector2(r * 0.45, -r * 0.4), INK, 5.0, true)
		_:
			Art.star(ci, c, r * 0.6, Art.GOLD)


# ---- the player's chef --------------------------------------------------------

## Avatar dict from Save: {"skin","hair","style","hat","apron","acc"} (indices / colors).
static func chef(ci: CanvasItem, base: Vector2, s: float, avatar: Dictionary, mood: String = "happy") -> void:
	var L: Dictionary = DB.looks
	var skins: Array = L.get("skin", ["#f9d7bb"])
	var hairs: Array = L.get("hair", ["#3a2418"])
	var look := {
		"skin": Color(str(skins[clampi(int(avatar.get("skin", 0)), 0, skins.size() - 1)])),
		"shirt": Color(str(avatar.get("apron", "#ffffff"))),
		"hair": Color(str(hairs[clampi(int(avatar.get("hair", 0)), 0, hairs.size() - 1)])),
		"eye": Color("5a3a1e"), "style": int(avatar.get("style", 0)), "lash": false,
		"glasses": str(avatar.get("acc", "")) == "glasses",
	}
	Art.person(ci, base, s, look, mood, "none", 0.0)
	var o := base
	var hat := Color(str(avatar.get("hat", "#ffffff")))
	# toque
	Art.poly(ci, Art.rrect_pts(Rect2(o + Vector2(-46, -226) * s, Vector2(92, 34) * s), 8 * s), hat, INK, 4 * s)
	for b in [Vector2(-30, -250), Vector2(0, -268), Vector2(30, -250)]:
		Art.circle(ci, o + b * s, 30 * s, hat, INK, 4 * s)
	Art.poly(ci, Art.rrect_pts(Rect2(o + Vector2(-44, -232) * s, Vector2(88, 30) * s), 6 * s), hat, INK, 0.0)
	if str(avatar.get("acc", "")) == "scarf":
		Art.poly(ci, Art.rrect_pts(Rect2(o + Vector2(-30, -74) * s, Vector2(60, 18) * s), 8 * s), Color("e8433a"), INK, 3 * s)
	elif str(avatar.get("acc", "")) == "bowtie":
		Art.poly(ci, PackedVector2Array([o + Vector2(-22, -76) * s, o + Vector2(0, -66) * s, o + Vector2(-22, -56) * s]), Color("2f7fd8"), INK, 3 * s)
		Art.poly(ci, PackedVector2Array([o + Vector2(22, -76) * s, o + Vector2(0, -66) * s, o + Vector2(22, -56) * s]), Color("2f7fd8"), INK, 3 * s)
