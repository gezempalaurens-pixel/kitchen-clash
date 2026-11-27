class_name LevelSelectScreen
extends Control
## Level select for one restaurant: 30 levels in a grid with stars. A level
## opens once the previous one has at least one star. Boss and duel levels
## are marked.

var app
var rest_id: String


func _init(app_ref, rid: String) -> void:
	app = app_ref
	rest_id = rid


func _ready() -> void:
	var rest: Dictionary = DB.restaurants.get(rest_id, {})
	var v := UI.scaffold(self, DB.loc(rest.get("name", rest_id)), func() -> void: app.show_map())
	var info := HBoxContainer.new()
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(info)
	info.add_child(UI.label("%s: %d / %d" % [DB.text("stars"), Save.total_stars(rest_id), DB.levels_for(rest_id).size() * 3], 30, Art.INK))
	var up := UI.button(DB.text("upgrades"), UI.CREAM, Vector2(260, 76), 28)
	up.pressed.connect(func() -> void: app.show_upgrades(rest_id))
	info.add_child(up)
	if str(rest.get("gimmick_text", "")) != "" or typeof(rest.get("gimmick_text")) == TYPE_DICTIONARY:
		v.add_child(UI.label(DB.loc(rest.get("gimmick_text", "")), 26, Color("7a5a3a")))
	var grid := GridContainer.new()
	grid.columns = 10
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	v.add_child(grid)
	var first: Button = null
	for l in DB.levels_for(rest_id):
		var id := int(l.get("id", 0))
		var open := Save.is_unlocked(rest_id, id)
		var card := _card(l, Save.level_stars(rest_id, id), open)
		grid.add_child(card)
		if open and (first == null or Save.level_stars(rest_id, id) == 0):
			if first == null or Save.level_stars(rest_id, int(first.get_meta("id"))) > 0:
				first = card
	if first != null:
		first.grab_focus()


func _card(l: Dictionary, stars: int, open: bool) -> Button:
	var id := int(l.get("id", 0))
	var boss := str(l.get("final_customer", "")) == "boss"
	var duel := str(l.get("type", "solo")) == "duel"
	var col := UI.CREAM
	if boss:
		col = Color("ffd1a8")
	elif duel:
		col = Color("c8dcff")
	var b := UI.button("", col if open else UI.GREY, Vector2(150, 170), 24)
	b.set_meta("id", id)
	b.disabled = not open
	b.tooltip_text = DB.loc(l.get("name", ""))
	var inner := VBoxContainer.new()
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.alignment = BoxContainer.ALIGNMENT_CENTER
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 0)
	b.add_child(inner)
	var num := UI.label(str(id), 56, Color("e8433a") if open else Color("9a8a7a"), 10)
	num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(num)
	var tag := DB.text("boss") if boss else (DB.text("duel") if duel else "")
	if tag != "":
		var tl := UI.label(tag, 20, Art.INK)
		tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(tl)
	var sr := StarRow.new(stars, 34.0, false)
	sr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	inner.add_child(sr)
	if open:
		b.pressed.connect(func() -> void: app.start_level(rest_id, id))
	return b
