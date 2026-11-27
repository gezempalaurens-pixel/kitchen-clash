class_name PowerButton
extends Button
## Round power-up button: icon, charge state and cooldown ring.

var pid := ""
var ready_now := false
var cooldown := 0.0
var cooldown_max := 8.0


func _init(power_id: String) -> void:
	pid = power_id
	custom_minimum_size = Vector2(112, 112)
	flat = true
	focus_mode = Control.FOCUS_ALL
	tooltip_text = DB.loc(DB.powerups.get(pid, {}).get("desc", {}))


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0 - 6.0
	var p: Dictionary = DB.powerups.get(pid, {})
	var bg := Color("e8433a") if str(p.get("kind", "")) == "sabotage" else Color("2f7fd8")
	if not ready_now:
		bg = bg.lerp(Color("9a8f86"), 0.65)
	Art.circle(self, c + Vector2(0, 5), r, Art.INK, Art.INK, 0.0)
	Art.circle(self, c, r, bg, Art.INK, 5.0)
	Art.circle(self, c, r * 0.62, Color.WHITE, Art.INK, 3.0)
	Art2.powerup_icon(self, str(p.get("icon", "")), c, r * 0.55)
	if cooldown > 0.0:
		draw_arc(c, r - 3.0, -PI / 2.0, -PI / 2.0 + TAU * (cooldown / cooldown_max), 32, Color(0, 0, 0, 0.55), 8.0, true)
	if ready_now:
		draw_arc(c, r + 4.0, 0.0, TAU, 40, Color(1, 0.9, 0.3, 0.5 + 0.5 * sin(Time.get_ticks_msec() / 150.0)), 5.0, true)
	if has_focus():
		draw_arc(c, r + 9.0, 0.0, TAU, 40, Color.WHITE, 4.0, true)
