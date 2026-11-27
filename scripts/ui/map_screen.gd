class_name MapScreen
extends Control
## World map with all restaurants. Playable ones open with enough stars;
## planned ones are shown with their gimmick and "coming soon".

var app
var pins: Array = []


func _init(app_ref) -> void:
	app = app_ref


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.theme()
	var map := MapBackdrop.new()
	add_child(map)
	var head := HBoxContainer.new()
	head.position = Vector2(40, 30)
	add_child(head)
	var back := UI.button(DB.text("back"), UI.BLUE, Vector2(200, 84), 30)
	back.pressed.connect(func() -> void: app.show_menu())
	head.add_child(back)
	head.add_child(UI.label("  " + DB.text("restaurants") + "  ·  %s %d" % [DB.text("stars"), Save.total_stars()], 56, UI.RED, 14))
	var planned: Dictionary = DB.load_json("res://data/restaurants_planned.json")
	var all := {}
	for k in DB.restaurants:
		all[k] = {"data": DB.restaurants[k], "playable": true}
	for k in planned:
		all[k] = {"data": planned[k], "playable": false}
	var first: Button = null
	for k in all:
		var d: Dictionary = all[k]["data"]
		var playable: bool = all[k]["playable"]
		var unlocked := playable and Save.restaurant_unlocked(k)
		var txt := DB.loc(d.get("name", k))
		if playable and not unlocked:
			txt += "\n%s %d" % [DB.text("needs_stars"), int(d.get("unlock_stars", 0))]
		elif not playable:
			txt += "\n" + DB.text("soon")
		else:
			txt += "\n%d / %d" % [Save.total_stars(k), DB.levels_for(k).size() * 3]
		var col := UI.GOLD if unlocked else UI.GREY
		var b := UI.button(txt, col, Vector2(330, 130), 28)
		b.disabled = not unlocked
		b.tooltip_text = DB.loc(d.get("gimmick_text", ""))
		b.set_meta("rel", Vector2(float(d.get("map", {}).get("x", 0.5)), float(d.get("map", {}).get("y", 0.5))))
		if unlocked:
			b.pressed.connect(func() -> void: app.show_levels(k))
			if first == null:
				first = b
		add_child(b)
		pins.append(b)
	resized.connect(_place)
	_place()
	if first != null:
		first.grab_focus()


func _place() -> void:
	for b in pins:
		var rel: Vector2 = b.get_meta("rel")
		b.position = Vector2(size.x * rel.x - 165.0, 120.0 + (size.y - 260.0) * rel.y)


class MapBackdrop:
	extends Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("7fd0ff"))
		var land := Art.ellipse_pts(size / 2.0 + Vector2(0, 40), size * Vector2(0.48, 0.42), 40)
		Art.poly(self, land, Color("8fd36a"), Art.INK, 8.0)
		for k in 5:
			var p := Vector2(size.x * (0.15 + 0.17 * k), size.y * (0.35 + 0.1 * sin(k * 2.0)))
			Art.circle(self, p, 30, Color("4fa84a"), Art.INK, 4.0)
		var road := PackedVector2Array()
		for i in 30:
			var x := size.x * (0.08 + 0.84 * i / 29.0)
			road.append(Vector2(x, size.y * (0.55 + 0.12 * sin(i * 0.5))))
		draw_polyline(road, Color("d9c3a0"), 26.0, true)
		draw_polyline(road, Color("f3e3c4"), 16.0, true)
