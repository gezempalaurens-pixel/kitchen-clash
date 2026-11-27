class_name SettingsScreen
extends Control
## Sound, music, vibration, language, colour-blind mode, bigger text, fewer
## flashes, left-handed layout, graphics quality and the online server.

var app


func _init(app_ref) -> void:
	app = app_ref


func _ready() -> void:
	var v := UI.scaffold(self, DB.text("settings"), func() -> void: app.show_menu())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 60)
	v.add_child(grid)
	for key in ["music", "sfx", "vibration", "colorblind", "big_text", "reduce_flash", "left_handed"]:
		var cb := CheckButton.new()
		cb.text = DB.text("set_" + key)
		cb.button_pressed = Save.setting(key)
		cb.add_theme_font_size_override("font_size", 34)
		cb.toggled.connect(func(on: bool) -> void:
			Save.set_setting(key, on)
			Sfx.refresh_settings()
			if key == "big_text":
				UI.reset_theme()
		)
		grid.add_child(cb)
	var q := str(Save.data["settings"].get("quality", "high"))
	var qb := UI.button(DB.text("quality") % DB.text("q_" + q), UI.GOLD, Vector2(520, 90), 30)
	qb.pressed.connect(func() -> void:
		Save.set_setting("quality", "low" if q == "high" else "high")
		app.show_settings()
	)
	v.add_child(qb)
	var lang := UI.button(DB.text("language"), UI.GOLD, Vector2(520, 90), 30)
	lang.pressed.connect(func() -> void:
		Save.set_setting("lang", "en" if Save.lang() == "nl" else "nl")
		app.show_settings()
	)
	v.add_child(lang)
	var srow := HBoxContainer.new()
	srow.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(srow)
	srow.add_child(UI.label(DB.text("server"), 28, Art.INK))
	var se := LineEdit.new()
	se.text = str(Save.data["settings"].get("server", "ws://127.0.0.1:9080"))
	se.custom_minimum_size = Vector2(620, 70)
	se.add_theme_font_size_override("font_size", 26)
	se.text_submitted.connect(func(tx: String) -> void: Save.set_setting("server", tx.strip_edges()))
	se.focus_exited.connect(func() -> void: Save.set_setting("server", se.text.strip_edges()))
	srow.add_child(se)
	v.add_child(UI.label(DB.text("settings_note"), 22, Color("7a5a3a")))
	lang.grab_focus()
