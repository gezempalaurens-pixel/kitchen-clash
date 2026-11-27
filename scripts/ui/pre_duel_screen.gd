class_name PreDuelScreen
extends Control
## Pre-duel: opponent card, mode, restaurant, power-up loadout (3 of 8) and,
## outside ranked, whether upgrades count. Starts the duel or the matchmaking.

var app
var cfg: Dictionary
var mode_id := "quick"
var rest_id := "burger_shack"
var bot_id := "kok"
var loadout: Array = []
var upgrades := true
var mode_btns: Dictionary = {}
var rest_btns: Dictionary = {}
var bot_btns: Dictionary = {}
var power_btns: Dictionary = {}
var card_box: VBoxContainer
var start_btn: Button
var code_edit: LineEdit
var p2_loadout: Array = []


func _init(app_ref, config: Dictionary) -> void:
	app = app_ref
	cfg = config


func _ready() -> void:
	loadout = Save.data.get("loadout", []).duplicate()
	if loadout.size() != int(DB.duel.get("loadout_size", 3)):
		loadout = DB.duel.get("default_loadout", []).duplicate()
	upgrades = bool(Save.data["settings"].get("upgrades_casual", true))
	var k := str(cfg.get("kind", "bot"))
	var title := DB.text("duel_" + ("bot" if k == "bot" else ("split" if k == "split" else str(cfg.get("queue", "casual")))))
	var v := UI.scaffold(self, title, func() -> void: app.show_duel_menu())
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	# left: opponent card
	card_box = UI.card(row, Vector2(460, 520))
	_build_card()
	# right: options
	var opts := UI.card(row, Vector2(1000, 520))
	opts.add_child(UI.label(DB.text("mode"), 30, Color("7a5a3a")))
	var mrow := HBoxContainer.new()
	opts.add_child(mrow)
	for mid in DB.duel.get("modes", {}):
		var b := UI.chip(DB.loc(DB.duel["modes"][mid].get("name", {})), mid == mode_id, Vector2(290, 70))
		b.pressed.connect(func() -> void: _pick("mode", mid))
		mrow.add_child(b)
		mode_btns[mid] = b
	if k != "online" or str(cfg.get("queue", "")) == "friend":
		opts.add_child(UI.label(DB.text("restaurant"), 30, Color("7a5a3a")))
		var rrow := HBoxContainer.new()
		opts.add_child(rrow)
		for rid in DB.restaurants:
			var rb := UI.chip(DB.loc(DB.restaurants[rid].get("name", {})), rid == rest_id, Vector2(290, 70))
			rb.disabled = not Save.restaurant_unlocked(rid)
			rb.pressed.connect(func() -> void: _pick("rest", rid))
			rrow.add_child(rb)
			rest_btns[rid] = rb
	if k == "bot":
		opts.add_child(UI.label(DB.text("difficulty"), 30, Color("7a5a3a")))
		var brow := HBoxContainer.new()
		opts.add_child(brow)
		for bid in DB.bots:
			var bb := UI.chip(DB.loc(DB.bots[bid].get("name", {})), bid == bot_id, Vector2(176, 70))
			bb.pressed.connect(func() -> void: _pick("bot", bid))
			brow.add_child(bb)
			bot_btns[bid] = bb
	opts.add_child(UI.label(DB.text("loadout") % int(DB.duel.get("loadout_size", 3)), 30, Color("7a5a3a")))
	var pgrid := GridContainer.new()
	pgrid.columns = 4
	opts.add_child(pgrid)
	for pid in DB.powerups:
		var p: Dictionary = DB.powerups[pid]
		var pb := UI.chip(DB.loc(p.get("name", {})), loadout.has(pid), Vector2(236, 66))
		pb.tooltip_text = DB.loc(p.get("desc", {}))
		pb.add_theme_font_size_override("font_size", 22)
		pb.pressed.connect(func() -> void: _toggle_power(pid))
		pgrid.add_child(pb)
		power_btns[pid] = pb
	if not bool(cfg.get("ranked", false)) and k != "split":
		var up := CheckButton.new()
		up.text = DB.text("upgrades_on")
		up.button_pressed = upgrades
		up.add_theme_font_size_override("font_size", 28)
		up.toggled.connect(func(on: bool) -> void:
			upgrades = on
			Save.set_setting("upgrades_casual", on)
		)
		opts.add_child(up)
	elif bool(cfg.get("ranked", false)):
		opts.add_child(UI.label(DB.text("ranked_note"), 24, Color("7a5a3a")))
	if str(cfg.get("queue", "")) == "friend":
		var frow := HBoxContainer.new()
		opts.add_child(frow)
		code_edit = LineEdit.new()
		code_edit.placeholder_text = DB.text("friend_code_ph")
		code_edit.custom_minimum_size = Vector2(380, 70)
		code_edit.add_theme_font_size_override("font_size", 30)
		code_edit.max_length = 8
		frow.add_child(code_edit)
		var join := UI.button(DB.text("join"), UI.GREEN, Vector2(220, 70), 28)
		join.pressed.connect(func() -> void: _start(code_edit.text.strip_edges().to_lower()))
		frow.add_child(join)
	start_btn = UI.button(_start_text(), UI.RED, Vector2(560, 110), 40)
	start_btn.pressed.connect(func() -> void: _start(""))
	v.add_child(start_btn)
	_refresh()
	start_btn.grab_focus()


func _start_text() -> String:
	match str(cfg.get("kind", "")):
		"online":
			return DB.text("create_room") if str(cfg.get("queue", "")) == "friend" else DB.text("find_match")
	return DB.text("start_duel")


func _build_card() -> void:
	for c in card_box.get_children():
		c.queue_free()
	var k := str(cfg.get("kind", "bot"))
	card_box.add_child(UI.label(DB.text("opponent"), 30, Color("7a5a3a")))
	var av := AvatarView.new()
	av.custom_minimum_size = Vector2(300, 300)
	av.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card_box.add_child(av)
	if k == "bot":
		var b: Dictionary = DB.bots.get(bot_id, {})
		av.avatar = {"skin": 2, "hair": 1, "style": 4, "hat": "#ffd23a", "apron": "#2f7fd8"}
		card_box.add_child(UI.label("Bot · " + DB.loc(b.get("name", {})), 36, Art.INK))
		card_box.add_child(UI.label(Meta.league_label(int(b.get("rating", 1000))), 28, Color("2f5fa8")))
		card_box.add_child(UI.label(DB.text("bot_note"), 22, Color("7a5a3a")))
	elif k == "split":
		av.avatar = {"skin": 3, "hair": 2, "style": 1, "hat": "#6fb3ff", "apron": "#e8433a"}
		card_box.add_child(UI.label(DB.text("player2"), 36, Art.INK))
		card_box.add_child(UI.label(DB.text("split_note"), 22, Color("7a5a3a")))
	else:
		av.avatar = {"skin": 0, "hair": 6, "style": 3, "hat": "#bbbbbb", "apron": "#999999"}
		card_box.add_child(UI.label("?", 48, Art.INK))
		card_box.add_child(UI.label(DB.text("online_note"), 22, Color("7a5a3a")))


func _pick(group: String, id: String) -> void:
	match group:
		"mode":
			mode_id = id
		"rest":
			rest_id = id
		"bot":
			bot_id = id
			_build_card()
	_refresh()


func _toggle_power(pid: String) -> void:
	if loadout.has(pid):
		loadout.erase(pid)
	elif loadout.size() < int(DB.duel.get("loadout_size", 3)):
		loadout.append(pid)
	_refresh()


func _refresh() -> void:
	for id in mode_btns:
		UI.set_chip(mode_btns[id], id == mode_id)
	for id in rest_btns:
		UI.set_chip(rest_btns[id], id == rest_id)
	for id in bot_btns:
		UI.set_chip(bot_btns[id], id == bot_id)
	for id in power_btns:
		UI.set_chip(power_btns[id], loadout.has(id))
	start_btn.disabled = loadout.size() != int(DB.duel.get("loadout_size", 3))


func _start(join_code: String) -> void:
	if loadout.size() != int(DB.duel.get("loadout_size", 3)):
		return
	Save.data["loadout"] = loadout.duplicate()
	Save.save_game()
	var k := str(cfg.get("kind", "bot"))
	var c := {"kind": k, "mode": mode_id, "rest": rest_id, "seed": randi() % 100000, "upgrades": upgrades}
	match k:
		"bot":
			var bl: Array = DB.powerups.keys()
			bl.shuffle()
			c["bot"] = bot_id
			c["names"] = [Save.data["name"], "Bot " + DB.loc(DB.bots[bot_id].get("name", {}))]
			c["loadouts"] = [loadout.duplicate(), bl.slice(0, 3)]
			app.start_duel(c)
		"split":
			c["names"] = [DB.text("player1"), DB.text("player2")]
			c["loadouts"] = [loadout.duplicate(), loadout.duplicate()]
			c["upgrades"] = false
			app.start_duel(c)
		"online":
			c["queue"] = str(cfg.get("queue", "casual"))
			c["ranked"] = bool(cfg.get("ranked", false))
			c["loadout"] = loadout.duplicate()
			c["code"] = join_code
			app.show_matchmaking(c)
