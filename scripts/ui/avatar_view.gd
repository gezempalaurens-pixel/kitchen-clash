class_name AvatarView
extends Control
## Draws a chef avatar (the player's, an opponent's or a bot's).

var avatar: Dictionary = {}
var mood := "happy"


func _init(av: Dictionary = {}) -> void:
	avatar = av
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y) / 330.0
	Art.circle(self, size / 2.0, minf(size.x, size.y) * 0.48, Color("ffe6a6"), Art.INK, 5.0)
	Art2.chef(self, Vector2(size.x / 2.0, size.y * 0.98), s, avatar, mood)
