class_name StarRow
extends Control
## Three stars, lit up to `count`. With animate=true they pop in one by one.

var count := 0
var px := 64.0
var shown := 0.0
var animate := false
var _last_lit := 0


func _init(n: int = 0, star_px: float = 64.0, anim: bool = false) -> void:
	count = n
	px = star_px
	animate = anim
	shown = 0.0 if anim else float(n)
	custom_minimum_size = Vector2(px * 3.6, px * 1.4)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if shown < float(count):
		shown = minf(float(count), shown + delta * 1.8)
		var lit := int(floor(shown + 0.001))
		if lit > _last_lit:
			_last_lit = lit
			Sfx.play("star", 1.0 + 0.12 * lit)
		queue_redraw()


func _draw() -> void:
	for i in 3:
		var big := 1.18 if i == 1 else 1.0
		var c := Vector2(size.x / 2.0 + float(i - 1) * px * 1.15, size.y / 2.0 + (-6.0 if i == 1 else 8.0))
		var lit_amt := clampf(shown - float(i), 0.0, 1.0)
		var pop := 1.0 + 0.35 * sin(lit_amt * PI) if animate else 1.0
		var col := Art.GOLD if lit_amt >= 1.0 else Color("d9cdbb")
		Art.star(self, c, px * 0.5 * big * pop, col, maxf(3.0, px * 0.07))
