class_name CupScreen
extends Control
## Weekly Chef Cup: an 8-chef knock-out (quarter-final, semi-final, final).
## Offline the other seven chefs are bots; the bracket resets every week.
## Matches you are not in are decided by the bots' strength.

var app
var last_result: Dictionary


func _init(app_ref, result: Dictionary = {}) -> void:
	app = app_ref
	last_result = result


static func week_id() -> String:
	var d := Time.get_date_dict_from_system()
	var jan1 := Time.get_unix_time_from_datetime_string("%d-01-01T00:00:00" % int(d["year"]))
	var w := int((Time.get_unix_time_from_system() - jan1) / 604800.0) + 1
	return "%d-W%02d" % [int(d["year"]), w]


func _cup() -> Dictionary:
	var cup: Dictionary = Save.data.get("cup", {})
	if str(cup.get("week", "")) != week_id():
		var pool: Array = Meta.meta.get("cup", {}).get("bot_pool", []).duplicate()
		pool.shuffle()
		var entrants: Array = [{"name": str(Save.data["name"]), "bot": ""}]
		for i in 7:
			var bid := str(pool[i % pool.size()])
			entrants.append({"name": "Bot " + DB.loc(DB.bots[bid].get("name", {})) + " " + str(i + 1), "bot": bid})
		cup = {"week": week_id(), "round": 0, "alive": [0, 1, 2, 3, 4, 5, 6, 7], "entrants": entrants, "out": false, "done": false, "claimed": -1}
		Save.data["cup"] = cup
		Save.save_game()
	return cup


func _ready() -> void:
	var cup := _cup()
	if not last_result.is_empty():
		_apply_result(cup, last_result)
	var v := UI.scaffold(self, DB.text("duel_cup"), func() -> void: app.show_duel_menu())
	v.add_child(UI.label(DB.text("cup_week") % week_id(), 28, Color("7a5a3a")))
	var rounds := [DB.text("cup_qf"), DB.text("cup_sf"), DB.text("cup_final")]
	var alive: Array = cup["alive"]
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var r := int(cup["round"])
	for i in alive.size() / 2:
		var a: Dictionary = cup["entrants"][int(alive[i * 2])]
		var b: Dictionary = cup["entrants"][int(alive[i * 2 + 1])]
		var c := UI.card(row, Vector2(330, 0))
		c.add_child(UI.label(str(a["name"]), 26, UI.RED if a["bot"] == "" else Art.INK))
		c.add_child(UI.label("vs", 22, Color("7a5a3a")))
		c.add_child(UI.label(str(b["name"]), 26, UI.RED if b["bot"] == "" else Art.INK))
	if bool(cup["done"]):
		v.add_child(UI.label(DB.text("cup_won") if not bool(cup["out"]) else DB.text("cup_out"), 48, UI.GREEN if not bool(cup["out"]) else UI.RED, 10))
		_claim(v, cup)
		return
	if bool(cup["out"]):
		v.add_child(UI.label(DB.text("cup_out"), 44, UI.RED, 10))
		_claim(v, cup)
		return
	v.add_child(UI.label(rounds[mini(r, 2)], 44, Color("2f5fa8"), 8))
	var opp_i := int(alive[1]) if int(alive[0]) == 0 else int(alive[0])
	var opp: Dictionary = cup["entrants"][opp_i]
	var go := UI.button(DB.text("cup_play") % str(opp["name"]), UI.RED, Vector2(620, 110), 34)
	go.pressed.connect(func() -> void:
		var pools: Array = DB.powerups.keys()
		pools.shuffle()
		var lo: Array = Save.data.get("loadout", DB.duel.get("default_loadout", []))
		app.start_duel({"kind": "cup", "mode": str(Meta.meta.get("cup", {}).get("mode", "quick")), "rest": "burger_shack",
			"seed": randi() % 100000, "bot": str(opp["bot"]), "names": [str(Save.data["name"]), str(opp["name"])],
			"loadouts": [lo.duplicate(), pools.slice(0, 3)], "upgrades": false})
	)
	v.add_child(go)
	go.grab_focus()


func _apply_result(cup: Dictionary, result: Dictionary) -> void:
	if bool(cup["out"]) or bool(cup["done"]):
		return
	var alive: Array = cup["alive"]
	var nxt: Array = []
	for i in alive.size() / 2:
		var a := int(alive[i * 2])
		var b := int(alive[i * 2 + 1])
		var winner := a
		if a == 0 or b == 0:
			winner = 0 if int(result.get("winner", 1)) == 0 else (b if a == 0 else a)
		else:
			var ra := int(DB.bots[str(cup["entrants"][a]["bot"])].get("rating", 1000))
			var rb := int(DB.bots[str(cup["entrants"][b]["bot"])].get("rating", 1000))
			winner = a if randf() < 1.0 / (1.0 + pow(10.0, float(rb - ra) / 400.0)) else b
		nxt.append(winner)
	cup["alive"] = nxt
	cup["round"] = int(cup["round"]) + 1
	if not nxt.has(0):
		cup["out"] = true
	elif nxt.size() == 1:
		cup["done"] = true
		Save.data["stats"]["cups_won"] = int(Save.data["stats"].get("cups_won", 0)) + 1
	Save.save_game()


func _claim(v: VBoxContainer, cup: Dictionary) -> void:
	var reached := int(cup["round"]) - (1 if bool(cup["out"]) else 0)
	var rewards: Array = Meta.meta.get("cup", {}).get("rewards", [])
	if reached < 1 or int(cup.get("claimed", -1)) >= 0:
		v.add_child(UI.label(DB.text("cup_next_week"), 28, Color("7a5a3a")))
		return
	var r: Dictionary = rewards[clampi(reached - 1, 0, rewards.size() - 1)]
	var b := UI.button(DB.text("claim") + ": " + Meta.reward_text(r), UI.GREEN, Vector2(700, 100), 30)
	b.pressed.connect(func() -> void:
		Meta._give(r)
		cup["claimed"] = reached
		Save.save_game()
		app.show_cup({})
	)
	v.add_child(b)
