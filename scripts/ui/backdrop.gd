class_name Backdrop
extends Control
## Menu background: sunny diner wall with an awning and a few floating dishes.

var t := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(0, 0, w, h), Color("ffd77a"))
	var x := 0.0
	while x < w:
		draw_rect(Rect2(x, 0, 34, h), Color("ffe6a6"))
		x += 72.0
	draw_rect(Rect2(0, h * 0.78, w, h * 0.22), Color("9c5d26"))
	draw_rect(Rect2(0, h * 0.78 - 12, w, 16), Color("d9a466"))
	draw_line(Vector2(0, h * 0.78 - 12), Vector2(w, h * 0.78 - 12), Art.INK, 4.0)
	# awning
	var stripe := 80.0
	var sx := 0.0
	var k := 0
	while sx < w:
		var col := Color("e8433a") if k % 2 == 0 else Color.WHITE
		draw_rect(Rect2(sx, 0, stripe, 70), col)
		draw_circle(Vector2(sx + stripe / 2.0, 70), stripe / 2.0, col)
		sx += stripe
		k += 1
	draw_line(Vector2(0, 70), Vector2(w, 70), Color(0, 0, 0, 0.15), 6.0)
	# floating dishes
	var bob := sin(t * 2.0) * 10.0
	Art.burger(self, Vector2(w * 0.12, h * 0.72 + bob), 1.6, true, true, true)
	Art.fries(self, Vector2(w * 0.88, h * 0.72 - bob), 1.7)
	Art.cola(self, Vector2(w * 0.8, h * 0.72 + bob), 1.5)
