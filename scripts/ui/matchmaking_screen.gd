class_name MatchmakingScreen
extends Control
## Looking for an opponent (casual / ranked) or waiting in a friend room.
## Shows the opponent card when found. After 10 s without an opponent the
## server says so and you get a bot of similar strength, clearly labelled.

var app
var cfg: Dictionary
var status: Label
var code_label: Label
var t := 0.0
var spinner: Control
var found := false


func _init(app_ref, config: Dictionary) -> void:
	app = app_ref
	cfg = config


func _ready() -> void:
	var v := UI.scaffold(self, DB.text("matchmaking"), func() -> void:
		Net.cancel_queue()
		app.show_duel_menu()
	)
	spinner = Spinner.new()
	spinner.custom_minimum_size = Vector2(220, 220)
	spinner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(spinner)
	status = UI.label(DB.text("net_connecting"), 40, Art.INK)
	v.add_child(status)
	code_label = UI.label("", 90, UI.RED, 14)
	v.add_child(code_label)
	var cancel := UI.button(DB.text("cancel"), UI.GREY, Vector2(320, 90), 32)
	cancel.pressed.connect(func() -> void:
		Net.cancel_queue()
		app.show_duel_menu()
	)
	v.add_child(cancel)
	v.add_child(UI.label(DB.text("server_hint") % Net.url(), 22, Color("7a5a3a")))
	Net.status_changed.connect(_on_status)
	Net.matched.connect(_on_matched)
	Net.no_opponent.connect(_on_no_opponent)
	Net.room_code.connect(func(c: String) -> void:
		code_label.text = c.to_upper()
		status.text = DB.text("room_share")
		var share := UI.button(DB.text("share_invite"), UI.GREEN, Vector2(520, 100), 34)
		share.pressed.connect(func() -> void:
			var used_sheet := Net.share(Net.invite_link(c))
			if not used_sheet:
				status.text = DB.text("invite_copied")
		)
		code_label.add_sibling(share)
		share.grab_focus()
	)
	Net.queue(cfg)
	cancel.grab_focus()


var _retry := 0.0


func _process(delta: float) -> void:
	t += delta
	if Net.connected or found:
		return
	# A free cloud server may be asleep: keep retrying for up to 90 s.
	_retry += delta
	if _retry > 5.0:
		_retry = 0.0
		Net.connect_to_server()
	if t > 90.0:
		status.text = DB.text("net_fail")
	elif t > 6.0:
		status.text = DB.text("net_waking")


func _on_status(txt: String) -> void:
	if is_instance_valid(status) and not found:
		status.text = txt


func _on_matched(info: Dictionary) -> void:
	if found:
		return
	found = true
	for c in get_children():
		c.queue_free()
	var v := UI.scaffold(self, DB.text("match_found"))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var opp: Dictionary = info.get("opp", {})
	for side in 2:
		var card := UI.card(row, Vector2(460, 0))
		var av := AvatarView.new(Save.data["avatar"] if side == 0 else opp.get("avatar", {}))
		av.custom_minimum_size = Vector2(300, 300)
		av.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		card.add_child(av)
		var nm := str(Save.data["name"]) if side == 0 else str(opp.get("name", "?"))
		var rating := int(Save.data["rating"]) if side == 0 else int(opp.get("rating", 1000))
		card.add_child(UI.label(nm, 38, Art.INK))
		card.add_child(UI.label("%s  ·  %d" % [Meta.league_label(rating), rating], 26, Color("2f5fa8")))
		if side == 1:
			card.add_child(UI.label(DB.text("winrate") + " %d%%" % int(opp.get("winrate", 0)), 24, Color("7a5a3a")))
		if side == 0:
			row.add_child(UI.label("VS", 90, UI.RED, 14))
	v.add_child(UI.label(DB.loc(DB.restaurants.get(str(info.get("rest", "")), {}).get("name", "")) + "  ·  " + DB.loc(DB.duel.get("modes", {}).get(str(info.get("mode", "quick")), {}).get("name", {})), 30, Art.INK))
	Sfx.play("doorbell")
	get_tree().create_timer(2.5).timeout.connect(func() -> void: Net.start_matched_duel())


func _on_no_opponent() -> void:
	if found:
		return
	found = true
	var rating := int(Save.data["rating"])
	var best := "kok"
	var bd := 99999
	for bid in DB.bots:
		var d := absi(int(DB.bots[bid].get("rating", 1000)) - rating)
		if d < bd:
			bd = d
			best = bid
	status.text = DB.text("bot_fallback")
	var pools: Array = DB.powerups.keys()
	pools.shuffle()
	get_tree().create_timer(2.0).timeout.connect(func() -> void:
		Net.cancel_queue()
		app.start_duel({"kind": "bot", "rest": "burger_shack", "mode": str(cfg.get("mode", "quick")), "seed": randi() % 100000,
			"bot": best, "names": [str(Save.data["name"]), "Bot " + DB.loc(DB.bots[best].get("name", {}))],
			"loadouts": [cfg.get("loadout", []), pools.slice(0, 3)], "upgrades": false})
	)


class Spinner:
	extends Control

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var c := size / 2.0
		var a := Time.get_ticks_msec() / 400.0
		for k in 8:
			var p := c + Vector2(cos(a + k * TAU / 8.0), sin(a + k * TAU / 8.0)) * 70.0
			Art.circle(self, p, 10.0 + k * 1.5, Art.GOLD.lerp(Art.RED, k / 8.0), Art.INK, 3.0)
		Art.burger(self, c + Vector2(0, 30), 0.8, true, true, true)
