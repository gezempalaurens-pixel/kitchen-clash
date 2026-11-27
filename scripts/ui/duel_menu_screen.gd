class_name DuelMenuScreen
extends Control
## All duel variants: bot, casual / ranked online, friend code, local
## split-screen, the weekly Chef Cup, Team Kitchen (later) and replays.

var app


func _init(app_ref) -> void:
	app = app_ref


func _ready() -> void:
	var v := UI.scaffold(self, DB.text("duel"), func() -> void: app.show_menu())
	var rating := int(Save.data["rating"])
	v.add_child(UI.label("%s  ·  %d" % [Meta.league_label(rating), rating], 34, Color("2f5fa8"), 6))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 20)
	v.add_child(grid)
	var items := [
		["duel_bot", UI.RED, func() -> void: app.show_pre_duel({"kind": "bot"})],
		["duel_casual", UI.GOLD, func() -> void: app.show_pre_duel({"kind": "online", "queue": "casual"})],
		["duel_ranked", UI.GOLD, func() -> void: app.show_pre_duel({"kind": "online", "queue": "ranked", "ranked": true})],
		["duel_friend", UI.GREEN, func() -> void: app.show_pre_duel({"kind": "online", "queue": "friend"})],
		["duel_split", UI.GREEN, func() -> void: app.show_pre_duel({"kind": "split"})],
		["duel_cup", UI.BLUE, func() -> void: app.show_cup({})],
	]
	var first: Button = null
	for it in items:
		var b := UI.button(DB.text(str(it[0])), it[1], Vector2(440, 130), 34)
		b.pressed.connect(it[2])
		grid.add_child(b)
		if first == null:
			first = b
	var team := UI.button(DB.text("duel_team"), UI.GREY, Vector2(440, 130), 30)
	team.disabled = true
	grid.add_child(team)
	var rep := UI.button(DB.text("replays"), UI.CREAM, Vector2(440, 130), 34)
	rep.pressed.connect(func() -> void: app.show_replays())
	grid.add_child(rep)
	var lb := UI.button(DB.text("leaderboards"), UI.CREAM, Vector2(440, 130), 34)
	lb.pressed.connect(func() -> void: app.show_profile("leaderboards"))
	grid.add_child(lb)
	v.add_child(UI.label(DB.text("duel_hint"), 26, Color("7a5a3a")))
	first.grab_focus()
