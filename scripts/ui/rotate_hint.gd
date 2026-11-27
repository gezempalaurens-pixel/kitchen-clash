class_name RotateHint
extends CanvasLayer
## Full-screen "rotate your phone" cover while the screen is portrait.

var cover: Control


func _ready() -> void:
	layer = 100
	cover = Hint.new()
	add_child(cover)
	get_viewport().size_changed.connect(_check)
	_check()


func _check() -> void:
	var s := get_viewport().get_visible_rect().size
	cover.visible = s.y > s.x * 1.05


class Hint:
	extends Control

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _process(_d: float) -> void:
		if visible:
			queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("2b6b38"))
		var c := size / 2.0
		var a := sin(Time.get_ticks_msec() / 400.0) * 0.6 - 0.6
		var w := minf(size.x, size.y) * 0.22
		var pts := Art.rrect_pts(Rect2(-w / 2.0, -w, w, w * 2.0), w * 0.15)
		var rot := PackedVector2Array()
		for p in pts:
			rot.append(c + Vector2(0, -size.y * 0.08) + p.rotated(a))
		Art.poly(self, rot, Color.WHITE, Art.INK, 8.0)
		var f := UI.font()
		for line in [[DB.text("rotate"), 0.62, 64, Art.GOLD], [DB.text("rotate_sub"), 0.72, 36, Color.WHITE]]:
			var fs: int = int(line[2] * size.x / 1080.0)
			var tw := f.get_string_size(str(line[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var pos := Vector2(c.x - tw / 2.0, size.y * float(line[1]))
			draw_string_outline(f, pos, str(line[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 12, Art.INK)
			draw_string(f, pos, str(line[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, line[3])
