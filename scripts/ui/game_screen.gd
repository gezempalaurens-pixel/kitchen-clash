class_name GameScreen
extends Node
## One solo level: owns the GameState (with upgrade mods), the KitchenView and
## the pause / result overlays. Saves stars, best score, coins and XP.

var app
var rest_id: String
var level_id: int
var state: GameState
var view: KitchenView
var layer: CanvasLayer
var overlay: Control = null


func _init(app_ref, rid: String, lid: int) -> void:
	app = app_ref
	rest_id = rid
	level_id = lid


func _ready() -> void:
	var lvl: Dictionary = DB.level(rest_id, level_id)
	state = GameState.new(rest_id, lvl, Meta.mods_for(rest_id))
	view = KitchenView.new(state, DB.restaurants.get(rest_id, {}))
	add_child(view)
	view.pause_requested.connect(_on_pause)
	view.level_finished.connect(_on_finished)
	layer = CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	Sfx.play_music()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if view != null and not view.paused and not state.finished:
			_on_pause()


func _close_overlay() -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null


func _modal() -> VBoxContainer:
	_close_overlay()
	var v := UI.modal(layer)
	overlay = v.get_parent().get_parent().get_parent().get_parent()
	return v


func _on_pause() -> void:
	if state.finished or overlay != null:
		return
	view.paused = true
	Sfx.pause_music(true)
	var v := _modal()
	v.add_child(UI.label(DB.text("paused"), 64, Art.INK))
	var resume := UI.button(DB.text("resume"), UI.GREEN, Vector2(520, 100))
	resume.pressed.connect(_resume)
	v.add_child(resume)
	var restart := UI.button(DB.text("restart"), UI.GOLD, Vector2(520, 100))
	restart.pressed.connect(func() -> void: app.start_level(rest_id, level_id))
	v.add_child(restart)
	var menu := UI.button(DB.text("levels"), UI.RED, Vector2(520, 100))
	menu.pressed.connect(func() -> void: app.show_levels(rest_id))
	v.add_child(menu)
	resume.grab_focus()


func _resume() -> void:
	_close_overlay()
	view.paused = false
	Sfx.pause_music(false)


func _on_finished(result: Dictionary) -> void:
	var stars := int(result.get("stars", 0))
	var passed := bool(result.get("passed", false))
	var before := Save.level_stars(rest_id, level_id)
	Save.record_level(rest_id, level_id, stars, int(result.get("coins", 0)), int(result.get("coins", 0)))
	Meta.track("level_played", 1)
	Meta.track("served", int(result.get("served", 0)))
	Meta.track("combo", int(result.get("max_combo", 0)))
	Meta.track("perfect", state.perfect_count)
	if stars > before:
		Meta.track("stars", stars - before)
	var x: Dictionary = Meta.prog.get("xp", {})
	var levels := Meta.add_xp(int(x.get("solo_base", 10)) + int(x.get("solo_per_star", 5)) * stars)
	Sfx.stop_music()
	var v := _modal()
	v.add_child(UI.label(DB.text("won") if passed else DB.text("lost"), 64, UI.GREEN if passed else UI.RED, 12))
	var sr := StarRow.new(stars, 84.0, true)
	sr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(sr)
	v.add_child(UI.label("%s: %d" % [DB.text("coins"), int(result.get("coins", 0))], 44, Art.GOLD, 10))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 6)
	v.add_child(grid)
	var rows := [
		[DB.text("served"), str(int(result.get("served", 0)))],
		[DB.text("lost_cust"), str(int(result.get("lost", 0)))],
		[DB.text("burnt"), str(int(result.get("burnt", 0)))],
		[DB.text("max_combo"), str(int(result.get("max_combo", 0)))],
	]
	if int(result.get("critic_stars", 0)) > 0:
		rows.append([DB.text("critic_stars"), str(int(result["critic_stars"]))])
	for r in rows:
		var a := UI.label(str(r[0]), 30, Color("7a5a3a"))
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		grid.add_child(a)
		var b := UI.label(str(r[1]), 30, Art.INK)
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(b)
	for rq in result.get("requirements", []):
		var ok := bool(rq["ok"])
		var txt := "%s  —  %s" % [view._req_text(rq["req"]), DB.text("ok") if ok else DB.text("fail")]
		v.add_child(UI.label(txt, 28, UI.GREEN.darkened(0.2) if ok else UI.RED))
	for lv in levels:
		v.add_child(UI.label(DB.text("level_up") % int(lv["level"]) + "  " + Meta.reward_text(lv["reward"]), 30, Art.GOLD, 8))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var has_next := not DB.level(rest_id, level_id + 1).is_empty()
	var focus: Button = null
	if passed and has_next:
		var next := UI.button(DB.text("next"), UI.GREEN, Vector2(260, 96), 34)
		next.pressed.connect(func() -> void: app.start_level(rest_id, level_id + 1))
		row.add_child(next)
		focus = next
	var again := UI.button(DB.text("restart"), UI.GOLD, Vector2(260, 96), 34)
	again.pressed.connect(func() -> void: app.start_level(rest_id, level_id))
	row.add_child(again)
	var up := UI.button(DB.text("upgrades"), UI.CREAM, Vector2(260, 96), 34)
	up.pressed.connect(func() -> void: app.show_upgrades(rest_id))
	row.add_child(up)
	var lv_btn := UI.button(DB.text("levels"), UI.BLUE, Vector2(260, 96), 34)
	lv_btn.pressed.connect(func() -> void: app.show_levels(rest_id))
	row.add_child(lv_btn)
	(focus if focus != null else again).grab_focus()
