class_name DuelScreen
extends Node
## A running duel. cfg:
##   kind: "bot" | "split" | "online" | "replay" | "level" | "cup"
##   rest, mode, seed, names [me, rival], bot (bot id), loadouts [[..],[..]]
##   ranked (online), upgrades (bool), level_id (kind level), replay (kind replay)
## Shows your kitchen big and the rival as a live mini view top right
## (split-screen: two half kitchens side by side).

var app
var cfg: Dictionary
var duel: Duel
var views: Array = [null, null]
var mini_holder: Node2D
var layer: CanvasLayer
var hud: DuelHud
var overlay: Control = null
var speed := 1.0
var _snap_t := 0.0
var _ended := false
var _music_fast := false
var _net_result: Dictionary = {}
var _net_label: Label = null


func _init(app_ref, config: Dictionary) -> void:
	app = app_ref
	cfg = config


func kind() -> String:
	return str(cfg.get("kind", "bot"))


func _ready() -> void:
	var rid := str(cfg.get("rest", "burger_shack"))
	if kind() == "replay":
		duel = Duel.from_replay(cfg["replay"])
	else:
		var kinds := ["human", "bot"]
		if kind() == "split":
			kinds = ["human", "human"]
		elif kind() == "online":
			kinds = ["human", "remote"]
		var my_mods := {}
		if bool(cfg.get("upgrades", false)) and not bool(cfg.get("ranked", false)):
			my_mods = Meta.mods_for(rid)
		duel = Duel.new(rid, str(cfg.get("mode", "quick")), int(cfg.get("seed", randi() % 100000)), cfg.get("names", ["", ""]),
			kinds, cfg.get("loadouts", [[], []]), ["", str(cfg.get("bot", "kok"))], [my_mods, {}])
	var rest: Dictionary = DB.restaurants.get(rid, {})
	if kind() == "split":
		for i in 2:
			var holder := Node2D.new()
			add_child(holder)
			var v := KitchenView.new(duel.players[i], rest, "split", duel, i)
			holder.add_child(v)
			views[i] = v
	else:
		var v0 := KitchenView.new(duel.players[0], rest, "duel", duel, 0)
		add_child(v0)
		views[0] = v0
		mini_holder = Node2D.new()
		add_child(mini_holder)
		var v1 := KitchenView.new(duel.players[1], rest, "mini", duel, 1)
		mini_holder.add_child(v1)
		views[1] = v1
	layer = CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	hud = DuelHud.new(self)
	layer.add_child(hud)
	get_viewport().size_changed.connect(_layout)
	_layout()
	if kind() == "level":
		var tut: Array = DB.level(str(cfg["rest"]), int(cfg["level_id"])).get("tutorial", [])
		if not tut.is_empty():
			hud.tip(DB.loc(tut[0].get("text", "")), 9.0)
	if kind() == "online":
		duel.players[0].net_out = true
		Net.duel_started(self)
		Net.result.connect(_on_net_result)
		duel.on_sabotage_out = func(pid: String) -> void: Net.send_powerup(pid)
	Sfx.play_music()


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	if kind() == "split":
		var s := minf(vp.x / 2.0 / 1920.0, (vp.y - 150.0) / 1080.0)
		for i in 2:
			var holder: Node2D = views[i].get_parent()
			holder.scale = Vector2(s, s)
			holder.position = Vector2(vp.x / 2.0 * i + (vp.x / 2.0 - 1920.0 * s) / 2.0, maxf(120.0, (vp.y - 1080.0 * s) / 2.0 - 40.0))
	else:
		var ms := 0.2
		var left := Save.setting("left_handed")
		mini_holder.scale = Vector2(ms, ms)
		mini_holder.position = Vector2(16.0 if left else vp.x - 1920.0 * ms - 16.0, 16.0)
	hud.queue_redraw()


func _process(delta: float) -> void:
	if not duel.finished:
		duel.advance(delta * speed)
	for e in duel.drain_events():
		_on_duel_event(e)
	if not _music_fast and duel.time_left() < float(DB.duel.get("final_speedup_seconds", 15)) and not duel.finished:
		_music_fast = true
		Sfx.set_music_tempo(1.15)
	if kind() == "online" and not duel.finished:
		_snap_t += delta
		if _snap_t > 0.12:
			_snap_t = 0.0
			Net.send_snapshot(duel.players[0].to_snapshot(), duel.score(0))


func _on_duel_event(e: Dictionary) -> void:
	match str(e["kind"]):
		"powerup":
			var by := int(e["by"])
			var pid := str(e["pid"])
			var nm := DB.loc(DB.powerups.get(pid, {}).get("name", {}))
			var sab := str(DB.powerups.get(pid, {}).get("kind", "")) == "sabotage"
			if kind() != "split" and by == 1 and sab:
				if bool(e.get("blocked", false)):
					hud.banner(DB.text("t_blocked"), Color("7fb3ff"), pid)
					Sfx.play("star", 0.8)
				else:
					hud.banner(DB.text("incoming") % nm, Art.RED, pid)
					Sfx.play("burnt", 1.2)
					Sfx.play("wrong", 0.7)
					Sfx.vibrate(200)
			elif by == 0 or kind() == "split":
				hud.banner(DB.text("sent") % nm if sab else nm + "!", Art.GOLD if sab else Color("7fb3ff"), pid, by)
				Sfx.play("pickup", 0.8)
				if by == 0 and not (kind() in ["replay", "split"]):
					Meta.track("powerup", 1)
					if kind() == "online":
						if not sab:
							Net.send_event({"t": "defense", "pid": pid})
		"sabotage_cap":
			hud.banner(DB.text("t_cap"), Color.WHITE, "", int(e["by"]))
		"charge":
			if int(e["by"]) == 0 or kind() == "split":
				Sfx.play("star", 1.4, -6.0)
		"emote":
			hud.emote(int(e["by"]), str(e["id"]))
			if int(e["by"]) == 1:
				Sfx.play("plop", 0.9)
		"duel_end":
			_end(e["result"])


func use_power(player: int, slot: int) -> void:
	if kind() == "replay":
		return
	duel.use_powerup(player, slot)


func send_emote(id: String) -> void:
	duel.emote(0, id)
	if kind() == "online":
		Net.send_event({"t": "emote", "id": id})


func forfeit() -> void:
	if kind() == "online":
		Net.send_event({"t": "forfeit"})
	duel.forfeit(0)


func set_speed(v: float) -> void:
	speed = v


func _end(result: Dictionary) -> void:
	if _ended:
		return
	_ended = true
	Sfx.set_music_tempo(1.0)
	Sfx.stop_loops()
	var winner := int(result["winner"])
	var reward := {}
	var me_won := 1 if winner == 0 else (0 if winner == 1 else -1)
	if kind() in ["bot", "online", "cup", "level"]:
		reward = Meta.apply_duel_result(me_won, result["stats"][0], kind())
		Save.data["recent"].push_front({"name": str(duel.names[1]), "kind": kind(), "won": me_won, "date": Time.get_date_string_from_system()})
		if Save.data["recent"].size() > 20:
			Save.data["recent"].resize(20)
		Save.save_game()
	if kind() != "replay":
		_save_replay()
	if kind() == "online":
		Net.send_event({"t": "end", "score": duel.score(0), "stats": result["stats"][0]})
	var level_stars := -1
	if kind() == "level":
		var margin := int(result["scores"][0]) - int(result["scores"][1])
		var m: Array = cfg.get("margin", [1, 40, 100])
		level_stars = 0
		for x in m:
			if margin >= int(x):
				level_stars += 1
		Save.record_level(str(cfg["rest"]), int(cfg["level_id"]), level_stars, int(result["scores"][0]), 0)
	if winner == 0 or (kind() == "split" and winner >= 0):
		Sfx.play("win")
	else:
		Sfx.play("lose")
	get_tree().create_timer(1.3).timeout.connect(func() -> void: _show_result(result, reward, level_stars))


func _save_replay() -> void:
	var data := duel.to_replay()
	DirAccess.make_dir_recursive_absolute("user://replays")
	var file := "user://replays/duel_%d.json" % int(Time.get_unix_time_from_system())
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	var list: Array = Save.data["replays"]
	list.push_front({"file": file, "names": duel.names, "scores": duel.result.get("scores", [0, 0]), "date": data["date"], "rest": duel.rest_id})
	while list.size() > 10:
		var old: Dictionary = list.pop_back()
		DirAccess.remove_absolute(str(old.get("file", "")))
	Save.save_game()


func _show_result(result: Dictionary, reward: Dictionary, level_stars: int) -> void:
	if overlay != null:
		overlay.queue_free()
	var v := UI.modal(layer)
	overlay = v.get_parent().get_parent().get_parent().get_parent()
	var winner := int(result["winner"])
	var title := DB.text("draw")
	var col := Art.INK
	if kind() == "split" or kind() == "replay":
		if winner >= 0:
			title = DB.text("wins") % str(duel.names[winner])
			col = UI.GREEN
	elif winner == 0:
		title = DB.text("you_win")
		col = UI.GREEN
	elif winner == 1:
		title = DB.text("you_lose")
		col = UI.RED
	v.add_child(UI.label(title, 64, col, 12))
	if str(result.get("reason", "")) == "forfeit":
		v.add_child(UI.label(DB.text("by_forfeit"), 28, Color("7a5a3a")))
	if level_stars >= 0:
		var sr := StarRow.new(level_stars, 70.0, true)
		sr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(sr)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 50)
	grid.add_theme_constant_override("v_separation", 4)
	v.add_child(grid)
	var s0: Dictionary = result["stats"][0]
	var s1: Dictionary = result["stats"][1]
	var rows := [
		["", str(duel.names[0]), str(duel.names[1])],
		[DB.text("score"), str(result["scores"][0]), str(result["scores"][1])],
		[DB.text("served"), str(s0.get("served", 0)), str(s1.get("served", 0))],
		[DB.text("lost_cust"), str(s0.get("lost", 0)), str(s1.get("lost", 0))],
		[DB.text("max_combo"), str(s0.get("max_combo", 0)), str(s1.get("max_combo", 0))],
		[DB.text("burnt"), str(s0.get("burnt", 0)), str(s1.get("burnt", 0))],
	]
	for r in rows:
		for k in 3:
			var l := UI.label(str(r[k]), 30 if r[0] != "" else 32, Color("7a5a3a") if k == 0 else Art.INK)
			if k == 0:
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			grid.add_child(l)
	if kind() == "online":
		_net_label = UI.label(DB.text("net_wait_result"), 28, Color("2f5fa8"))
		v.add_child(_net_label)
		if not _net_result.is_empty():
			_on_net_result(_net_result)
	if not reward.is_empty():
		var rt := Meta.reward_text(reward)
		if rt != "":
			v.add_child(UI.label(rt, 30, Color("2b6b38")))
		for lv in reward.get("levels", []):
			v.add_child(UI.label(DB.text("level_up") % int(lv["level"]), 32, Art.GOLD, 8))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var focus: Button = null
	if kind() in ["bot", "split", "level"]:
		var again := UI.button(DB.text("rematch"), UI.GREEN, Vector2(260, 96), 32)
		again.pressed.connect(func() -> void:
			var c2 := cfg.duplicate(true)
			c2["seed"] = randi() % 100000
			app.start_duel(c2)
		)
		row.add_child(again)
		focus = again
	elif kind() == "online":
		var again := UI.button(DB.text("rematch"), UI.GREEN, Vector2(260, 96), 32)
		again.pressed.connect(func() -> void:
			again.disabled = true
			again.text = DB.text("waiting")
			Net.request_rematch()
		)
		row.add_child(again)
		focus = again
	elif kind() == "cup":
		var cont := UI.button(DB.text("continue"), UI.GREEN, Vector2(260, 96), 32)
		cont.pressed.connect(func() -> void: app.show_cup(result))
		row.add_child(cont)
		focus = cont
	if kind() != "replay" and kind() != "cup":
		var rp := UI.button(DB.text("watch_replay"), UI.BLUE, Vector2(300, 96), 30)
		rp.pressed.connect(func() -> void:
			app.start_duel({"kind": "replay", "replay": duel.to_replay(), "rest": duel.rest_id})
		)
		row.add_child(rp)
	var menu := UI.button(DB.text("menu"), UI.GOLD, Vector2(220, 96), 32)
	menu.pressed.connect(func() -> void:
		if kind() == "online":
			Net.leave_match()
		if kind() == "level":
			app.show_levels(str(cfg["rest"]))
		else:
			app.show_duel_menu()
	)
	row.add_child(menu)
	(focus if focus != null else menu).grab_focus()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not duel.finished and overlay == null:
		hud.confirm_forfeit()


func _on_net_result(m: Dictionary) -> void:
	_net_result = m
	if _net_label == null or not is_instance_valid(_net_label):
		return
	var you := int(m.get("you", 0))
	var sc: Array = m.get("scores", [0, 0])
	var txt := DB.text("server_score") % [int(sc[you]), int(sc[1 - you])]
	if bool(m.get("ranked", false)):
		txt += "   ·   %s %+d  →  %d" % [DB.text("rank"), int(m.get("delta", 0)), int(m.get("rating", 1000))]
	if bool(m.get("flagged", false)):
		txt += "   ·   " + DB.text("flagged")
	_net_label.text = txt
