class_name ProfileScreen
extends Control
## Profile (avatar editor + stats), friends, club and leaderboards.
## Friends, clubs and the global/country leaderboards come from the server
## when connected; offline you see recent opponents and your local record.

var app
var tab := "profile"
var av: AvatarView
var content: VBoxContainer


func _init(app_ref, start_tab: String = "profile") -> void:
	app = app_ref
	tab = start_tab


func _ready() -> void:
	var v := UI.scaffold(self, DB.text("profile"), func() -> void: app.show_menu())
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(tabs)
	for t in ["profile", "friends", "club", "leaderboards"]:
		var b := UI.chip(DB.text("tab_" + t), t == tab, Vector2(300, 80))
		b.pressed.connect(func() -> void: app.show_profile(t))
		tabs.add_child(b)
	content = v
	match tab:
		"profile":
			_profile(v)
		"friends":
			_friends(v)
		"club":
			_club(v)
		"leaderboards":
			_leaderboards(v)


func _profile(v: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var left := UI.card(row, Vector2(460, 0))
	av = AvatarView.new(Save.data["avatar"])
	av.custom_minimum_size = Vector2(380, 380)
	av.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	left.add_child(av)
	var name_edit := LineEdit.new()
	name_edit.text = str(Save.data["name"])
	name_edit.max_length = 16
	name_edit.custom_minimum_size = Vector2(380, 70)
	name_edit.add_theme_font_size_override("font_size", 32)
	name_edit.text_submitted.connect(func(tx: String) -> void: _set_name(tx))
	name_edit.focus_exited.connect(func() -> void: _set_name(name_edit.text))
	left.add_child(name_edit)
	var ed := UI.card(row, Vector2(560, 0))
	ed.add_child(UI.label(DB.text("customize"), 34, Art.INK))
	_cycler(ed, DB.text("skin"), "skin", DB.looks.get("skin", []).size())
	_cycler(ed, DB.text("hair"), "hair", DB.looks.get("hair", []).size())
	_cycler(ed, DB.text("hairstyle"), "style", int(DB.looks.get("styles", 7)))
	ed.add_child(UI.label(DB.text("cosmetics_hint"), 22, Color("7a5a3a")))
	var shop := UI.button(DB.text("shop"), UI.GOLD, Vector2(300, 76), 28)
	shop.pressed.connect(func() -> void: app.show_shop("shop"))
	ed.add_child(shop)
	var st := UI.card(row, Vector2(460, 0))
	var s: Dictionary = Save.data["stats"]
	var lines := [
		[DB.text("chef_level"), str(Save.data["level"])],
		[DB.text("rank"), "%s (%d)" % [Meta.league_label(int(Save.data["rating"])), int(Save.data["rating"])]],
		[DB.text("duels"), str(s["duels"])],
		[DB.text("winrate"), "%d%%" % Meta.winrate()],
		[DB.text("max_combo"), str(s["max_combo"])],
		[DB.text("served"), str(s["served"])],
		[DB.text("fav_rest"), Meta.favorite_restaurant()],
		[DB.text("stars"), str(Save.total_stars())],
		[DB.text("cups_won"), str(s.get("cups_won", 0))],
	]
	for l in lines:
		var h := HBoxContainer.new()
		st.add_child(h)
		var a := UI.label(str(l[0]), 24, Color("7a5a3a"))
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		h.add_child(a)
		h.add_child(UI.label(str(l[1]), 24, Art.INK))
	var code := UI.label(DB.text("player_code") % str(Save.data["player_id"]).substr(0, 8), 22, Color("7a5a3a"))
	st.add_child(code)


func _set_name(tx: String) -> void:
	var clean := tx.strip_edges().substr(0, 16)
	if clean != "":
		Save.data["name"] = clean
		Save.save_game()


func _cycler(parent: VBoxContainer, label: String, key: String, count: int) -> void:
	var h := HBoxContainer.new()
	parent.add_child(h)
	var l := UI.label(label, 28, Art.INK)
	l.custom_minimum_size = Vector2(200, 0)
	h.add_child(l)
	for d in [-1, 1]:
		var b := UI.button("<" if d < 0 else ">", UI.CREAM, Vector2(90, 70), 30)
		b.pressed.connect(func() -> void:
			var cur := int(Save.data["avatar"].get(key, 0))
			Save.data["avatar"][key] = posmod(cur + d, maxi(1, count))
			Save.save_game()
			av.avatar = Save.data["avatar"]
		)
		h.add_child(b)


func _friends(v: VBoxContainer) -> void:
	v.add_child(UI.label(DB.text("friends_note"), 26, Color("7a5a3a")))
	var add_row := HBoxContainer.new()
	v.add_child(add_row)
	var edit := LineEdit.new()
	edit.placeholder_text = DB.text("friend_add_ph")
	edit.custom_minimum_size = Vector2(500, 70)
	edit.add_theme_font_size_override("font_size", 28)
	add_row.add_child(edit)
	var add := UI.button(DB.text("add"), UI.GREEN, Vector2(200, 70), 28)
	add.pressed.connect(func() -> void:
		var code := edit.text.strip_edges().to_lower()
		if code.length() >= 4 and not Save.data["friends"].has(code):
			Save.data["friends"].append(code)
			Save.save_game()
			Net.request("friend_add", {"code": code})
			app.show_profile("friends")
	)
	add_row.add_child(add)
	for f in Save.data["friends"]:
		var info: Dictionary = Net.friend_info.get(str(f), {})
		var txt := "%s   %s" % [str(info.get("name", str(f))), Meta.league_label(int(info.get("rating", 1000))) if info.has("rating") else ""]
		if bool(info.get("online", false)):
			txt += "   ● online"
		v.add_child(UI.label(txt, 28, Art.INK))
	v.add_child(UI.label(DB.text("recent"), 32, Color("2f5fa8"), 6))
	for r in Save.data.get("recent", []):
		var res := DB.text("won_short") if int(r.get("won", -1)) == 1 else (DB.text("lost_short2") if int(r.get("won", -1)) == 0 else "=")
		v.add_child(UI.label("%s  ·  %s  ·  %s" % [str(r.get("name", "")), res, str(r.get("date", ""))], 24, Art.INK))
	if Net.connected:
		Net.request("friends", {"codes": Save.data["friends"]})


func _club(v: VBoxContainer) -> void:
	var club := str(Save.data.get("club", ""))
	if not Net.connected:
		v.add_child(UI.label(DB.text("needs_server"), 28, Color("7a5a3a")))
		var c := UI.button(DB.text("connect"), UI.GREEN, Vector2(360, 80), 30)
		c.pressed.connect(func() -> void:
			Net.connect_to_server()
			get_tree().create_timer(1.0).timeout.connect(func() -> void: app.show_profile("club"))
		)
		v.add_child(c)
		return
	if club == "":
		v.add_child(UI.label(DB.text("club_none"), 28, Art.INK))
		var row := HBoxContainer.new()
		v.add_child(row)
		var edit := LineEdit.new()
		edit.placeholder_text = DB.text("club_name_ph")
		edit.max_length = 20
		edit.custom_minimum_size = Vector2(480, 70)
		edit.add_theme_font_size_override("font_size", 28)
		row.add_child(edit)
		var join := UI.button(DB.text("club_join"), UI.GREEN, Vector2(320, 70), 26)
		join.pressed.connect(func() -> void:
			if edit.text.strip_edges() != "":
				Net.request("club_join", {"club": edit.text.strip_edges()})
				get_tree().create_timer(0.8).timeout.connect(func() -> void: app.show_profile("club"))
		)
		row.add_child(join)
		return
	var info: Dictionary = Net.club_info
	v.add_child(UI.label(club, 48, UI.RED, 10))
	v.add_child(UI.label(DB.text("club_goal") % [int(info.get("week_wins", 0)), int(info.get("goal", 50))], 30, Art.INK))
	for m in info.get("members", []):
		v.add_child(UI.label("%s   %d   (%d)" % [str(m.get("name", "")), int(m.get("week_wins", 0)), int(m.get("rating", 1000))], 26, Art.INK))
	var leave := UI.button(DB.text("club_leave"), UI.GREY, Vector2(300, 70), 26)
	leave.pressed.connect(func() -> void:
		Net.request("club_leave", {})
		Save.data["club"] = ""
		Save.save_game()
		app.show_profile("club")
	)
	v.add_child(leave)
	Net.request("club_info", {})


func _leaderboards(v: VBoxContainer) -> void:
	if not Net.connected:
		v.add_child(UI.label(DB.text("needs_server"), 28, Color("7a5a3a")))
		v.add_child(UI.label(DB.text("local_record") % [int(Save.data["rating"]), Meta.league_label(int(Save.data["rating"]))], 30, Art.INK))
		var c := UI.button(DB.text("connect"), UI.GREEN, Vector2(360, 80), 30)
		c.pressed.connect(func() -> void:
			Net.connect_to_server()
			get_tree().create_timer(1.0).timeout.connect(func() -> void: app.show_profile("leaderboards"))
		)
		v.add_child(c)
		return
	var scopes := HBoxContainer.new()
	scopes.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(scopes)
	for sc in ["global", "country", "friends", "club"]:
		var b := UI.button(DB.text("lb_" + sc), UI.CREAM, Vector2(240, 70), 26)
		b.pressed.connect(func() -> void:
			Net.request("leaderboard", {"scope": sc, "country": OS.get_locale_language(), "codes": Save.data["friends"], "club": Save.data.get("club", "")})
			get_tree().create_timer(0.6).timeout.connect(func() -> void: app.show_profile("leaderboards"))
		)
		scopes.add_child(b)
	var rows: Array = Net.leaderboard
	if rows.is_empty():
		Net.request("leaderboard", {"scope": "global"})
		v.add_child(UI.label(DB.text("loading"), 28, Color("7a5a3a")))
	for i in rows.size():
		var r: Dictionary = rows[i]
		var me := str(r.get("id", "")) == str(Save.data["player_id"]).substr(0, 8)
		v.add_child(UI.label("%d.  %s   %d   %s" % [i + 1, str(r.get("name", "")), int(r.get("rating", 0)), Meta.league_label(int(r.get("rating", 0)))], 28, UI.RED if me else Art.INK))
