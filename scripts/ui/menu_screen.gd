class_name MenuScreen
extends Control
## Main menu: big DUEL button, Solo (restaurant map), Upgrades via the map,
## Shop, Profile, Settings. Shows player level, wallet, daily login and quests.

var app


func _init(app_ref) -> void:
	app = app_ref


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.theme()
	_build()
	if Net.link_room != "":
		# Opened from an invite link: join the friend's room straight away.
		var code := Net.link_room
		Net.link_room = ""
		var lo: Array = Save.data.get("loadout", [])
		if lo.size() != int(DB.duel.get("loadout_size", 3)):
			lo = DB.duel.get("default_loadout", []).duplicate()
		app.show_matchmaking.call_deferred({"kind": "online", "queue": "friend", "code": code, "mode": "quick", "loadout": lo})
		return
	if Meta.daily_available():
		call_deferred("_daily_popup")


func _build() -> void:
	for ch in get_children():
		ch.queue_free()
	add_child(Backdrop.new())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(v)
	v.add_child(UI.label(DB.text("title"), 110, Color("e8433a"), 22))
	v.add_child(UI.label(DB.text("subtitle"), 50, Color("2f7fd8"), 14))
	var duel := UI.button(DB.text("duel"), UI.RED, Vector2(760, 140), 64)
	duel.pressed.connect(func() -> void: app.show_duel_menu())
	v.add_child(duel)
	var row1 := HBoxContainer.new()
	row1.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row1)
	var solo := UI.button(DB.text("solo"), UI.GOLD, Vector2(370, 110))
	solo.pressed.connect(func() -> void:
		var last := "burger_shack"
		for rid in DB.restaurants:
			if Save.restaurant_unlocked(rid):
				last = rid
		app.show_levels(last)
	)
	row1.add_child(solo)
	var rests := UI.button(DB.text("restaurants"), UI.GOLD, Vector2(370, 110))
	rests.pressed.connect(func() -> void: app.show_map())
	row1.add_child(rests)
	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row2)
	var shop := UI.button(DB.text("shop"), UI.GOLD, Vector2(240, 96), 32)
	shop.pressed.connect(func() -> void: app.show_shop("shop"))
	row2.add_child(shop)
	var prof := UI.button(DB.text("profile"), UI.GOLD, Vector2(240, 96), 32)
	prof.pressed.connect(func() -> void: app.show_profile("profile"))
	row2.add_child(prof)
	var settings := UI.button(DB.text("settings"), UI.BLUE, Vector2(260, 96), 32)
	settings.pressed.connect(func() -> void: app.show_settings())
	row2.add_child(settings)
	# top-right: level + wallet
	var info := VBoxContainer.new()
	info.anchor_left = 1.0
	info.anchor_right = 1.0
	info.offset_left = -560.0
	info.offset_right = -40.0
	info.offset_top = 90.0
	add_child(info)
	var lvl := int(Save.data["level"])
	var xl := UI.label("%s %d  ·  %s %d" % [DB.text("chef_level"), lvl, DB.text("rank"), int(Save.data["rating"])], 30, Color.WHITE, 8)
	xl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.add_child(xl)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(520, 22)
	bar.max_value = Meta.xp_needed(lvl)
	bar.value = int(Save.data["xp"])
	bar.show_percentage = false
	info.add_child(bar)
	var wl := UI.label("%d %s  ·  %d %s  ·  %d %s" % [Save.coins(), DB.text("coins").to_lower(), Save.gems(), DB.text("gems").to_lower(), int(Save.data["keys"]), DB.text("keys").to_lower()], 28, Art.GOLD, 8)
	wl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.add_child(wl)
	# left: daily quests
	var qbox := VBoxContainer.new()
	qbox.position = Vector2(40, 90)
	add_child(qbox)
	qbox.add_child(UI.label(DB.text("daily_quests"), 30, Color.WHITE, 8))
	var qs: Array = Meta.quests()
	for i in qs.size():
		var q: Dictionary = qs[i]
		var done := int(q["progress"]) >= int(q["target"])
		var txt := "%s  (%d/%d)" % [Meta.quest_text(q), mini(int(q["progress"]), int(q["target"])), int(q["target"])]
		if bool(q["claimed"]):
			txt += "  (OK)"
		var b := UI.button(txt, UI.GREEN if done and not bool(q["claimed"]) else UI.CREAM, Vector2(540, 64), 22)
		b.disabled = not done or bool(q["claimed"])
		b.pressed.connect(func() -> void:
			var r := Meta.claim_quest(i)
			if not r.is_empty():
				Sfx.play("kaching")
				_build()
		)
		qbox.add_child(b)
	duel.grab_focus()


func _daily_popup() -> void:
	var v := UI.modal(self)
	var root: Control = v.get_parent().get_parent().get_parent().get_parent()
	v.add_child(UI.label(DB.text("daily_login"), 56, Art.INK))
	var streak := Meta.daily_streak()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var rewards: Array = Meta.meta.get("daily_login", [])
	for i in rewards.size():
		var c := UI.card(row, Vector2(120, 0))
		c.add_child(UI.label("%s %d" % [DB.text("day"), i + 1], 22, UI.RED if i + 1 == streak else Color("7a5a3a")))
		var rl := UI.label(Meta.reward_text(rewards[i]), 18, Art.INK)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl.custom_minimum_size = Vector2(110, 0)
		c.add_child(rl)
	var claim := UI.button(DB.text("claim"), UI.GREEN, Vector2(400, 96), 36)
	claim.pressed.connect(func() -> void:
		Meta.claim_daily()
		Sfx.play("kaching")
		root.queue_free()
		_build()
	)
	v.add_child(claim)
	claim.grab_focus()
