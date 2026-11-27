extends Node
## Visual smoke test: runs the real app and saves screenshots.
## xvfb-run godot --rendering-method gl_compatibility res://tests/visual.tscn -- <outdir> <scenario>

var out := "/tmp"
var scenario := "all"
var app: Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		scenario = args[1]
	Save.data["coins"] = 5000
	Save.data["gems"] = 400
	Save.data["keys"] = 5
	Save.data["chests"] = ["wood", "gold"]
	for rid in ["burger_shack", "sunny_bakery"]:
		for i in range(1, 8):
			Save.record_level(rid, i, 3, 100, 0)
	app = load("res://scripts/app.gd").new()
	add_child(app)
	await _wait(2.6)
	await _shot("01_menu")
	if has_method("_" + scenario):
		await call("_" + scenario)
	get_tree().quit()


func _all() -> void:
	await _screens()
	await _bakery()
	await _pizza()
	await _duel()
	await _split()


func _screens() -> void:
	for pair in [["show_map", "02_map"], ["show_duel_menu", "03_duelmenu"], ["show_shop", "05_shop"], ["show_profile", "06_profile"], ["show_settings", "07_settings"]]:
		app.call(pair[0])
		await _wait(0.6)
		await _shot(pair[1])
	app.show_levels("burger_shack")
	await _wait(0.5)
	await _shot("08_levels")
	app.show_upgrades("burger_shack")
	await _wait(0.5)
	await _shot("09_upgrades")
	app.show_pre_duel({"kind": "bot"})
	await _wait(0.5)
	await _shot("10_preduel")
	app.show_shop("pass")
	await _wait(0.5)
	await _shot("11_pass")
	app.show_cup({})
	await _wait(0.5)
	await _shot("12_cup")


func _bakery() -> void:
	app.start_level("sunny_bakery", 5)
	await _play_solo("13_bakery", 14.0)


func _pizza() -> void:
	app.start_level("pizza_volcano", 4)
	await _play_solo("14_pizza", 16.0)


func _play_solo(name: String, secs: float) -> void:
	await _wait(0.3)
	var gs: GameState = app.current.state
	var bot := Bot.new(gs, DB.bots["chef"], 1)
	var tmr := 0.0
	while tmr < secs:
		var dt := get_process_delta_time()
		bot.tick(dt)
		tmr += dt
		await get_tree().process_frame
	await _shot(name)


func _duel() -> void:
	app.start_duel({"kind": "bot", "rest": "burger_shack", "mode": "quick", "seed": 5, "bot": "chef", "names": ["Laurens", "Bot Chef"],
		"loadouts": [["pepper_bomb", "rush_hour", "chefs_shield"], ["smoke_screen", "frozen_fridge", "slippery_floor"]], "upgrades": false})
	await _wait(0.3)
	var ds = app.current
	var bot := Bot.new(ds.duel.players[0], DB.bots["chef"], 9)
	var tmr := 0.0
	var shot := false
	while not ds.duel.finished:
		var dt := get_process_delta_time()
		bot.tick(dt)
		if ds.duel.can_use(0, 0):
			ds.use_power(0, int(tmr) % 3)
		tmr += dt
		if tmr > 25.0 and not shot:
			shot = true
			ds.send_emote("yum")
			await _shot("15_duel")
		if tmr > 160.0:
			break
		await get_tree().process_frame
	await _wait(2.0)
	await _shot("16_duel_result")


func _split() -> void:
	app.start_duel({"kind": "split", "rest": "sunny_bakery", "mode": "quick", "seed": 7, "names": ["Speler 1", "Speler 2"],
		"loadouts": [["pepper_bomb", "rush_hour", "chefs_shield"], ["smoke_screen", "frozen_fridge", "calm_music"]]})
	await _wait(0.3)
	var ds = app.current
	var bots := [Bot.new(ds.duel.players[0], DB.bots["chef"], 1), Bot.new(ds.duel.players[1], DB.bots["kok"], 2)]
	var tmr := 0.0
	while tmr < 20.0:
		var dt := get_process_delta_time()
		for b in bots:
			b.tick(dt)
		tmr += dt
		await get_tree().process_frame
	await _shot("17_split")


## Online: queue on a running server, let a bot play our kitchen, print the
## local result and the server's verdict.
func _online() -> void:
	Save.data["name"] = "Tester%d" % (randi() % 100)
	Save.data["player_id"] = Save._new_id()
	Save.data["settings"]["server"] = OS.get_environment("KC_SERVER") if OS.get_environment("KC_SERVER") != "" else "ws://127.0.0.1:9080"
	app.show_matchmaking({"kind": "online", "queue": str(OS.get_environment("KC_QUEUE")) if OS.get_environment("KC_QUEUE") != "" else "casual",
		"ranked": OS.get_environment("KC_QUEUE") == "ranked", "mode": "quick", "loadout": ["pepper_bomb", "rush_hour", "chefs_shield"]})
	var t := 0.0
	while not (app.current is DuelScreen) and t < 30.0:
		t += get_process_delta_time()
		await get_tree().process_frame
	if not (app.current is DuelScreen):
		print("ONLINE: no match")
		return
	var ds = app.current
	print("ONLINE: matched kind=", ds.kind(), " vs ", ds.duel.names[1])
	var bot := Bot.new(ds.duel.players[0], DB.bots["souschef"], randi() % 1000)
	t = 0.0
	var shot := false
	while not ds.duel.finished and t < 150.0:
		var dt := get_process_delta_time()
		bot.tick(dt)
		if ds.duel.can_use(0, 0):
			ds.use_power(0, randi() % 3)
		t += dt
		if t > 30.0 and not shot and OS.get_environment("KC_SHOT") != "":
			shot = true
			await _shot("20_online")
		await get_tree().process_frame
	t = 0.0
	while Net.last_result.is_empty() and t < 10.0:
		t += get_process_delta_time()
		await get_tree().process_frame
	print("ONLINE LOCAL ", ds.duel.result.get("scores"), " winner=", ds.duel.result.get("winner"), " opp_snapshot_score=", ds.duel.players[1].duel_score())
	print("ONLINE SERVER ", Net.last_result)
	await _wait(1.0)


func _access() -> void:
	for k in ["colorblind", "big_text", "left_handed", "reduce_flash"]:
		Save.data["settings"][k] = true
	Save.data["settings"]["lang"] = "en"
	UI.reset_theme()
	app.show_menu()
	await _wait(0.6)
	await _shot("30_menu_en")
	app.start_duel({"kind": "level", "rest": "burger_shack", "level_id": 6, "mode": "quick", "seed": 5, "bot": "leerling",
		"margin": [1, 40, 100], "names": ["Laurens", "Bot Apprentice"], "loadouts": [["pepper_bomb", "rush_hour", "chefs_shield"], ["smoke_screen", "frozen_fridge", "slippery_floor"]]})
	await _wait(0.3)
	var ds = app.current
	var bot := Bot.new(ds.duel.players[0], DB.bots["kok"], 9)
	var tmr := 0.0
	while tmr < 12.0:
		var dt := get_process_delta_time()
		bot.tick(dt)
		tmr += dt
		await get_tree().process_frame
	await _shot("31_duel_access")


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
	print("shot ", name)
