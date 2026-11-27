class_name ShopScreen
extends Control
## Shop: cosmetics (coins or gems), chests (opened with keys) and the Chef
## Pass. Prices are always shown up front; nothing gives an edge in ranked.
## Real-money purchases are not part of this prototype.

var app
var tab := "shop"


func _init(app_ref, start_tab: String = "shop") -> void:
	app = app_ref
	tab = start_tab


func _ready() -> void:
	var v := UI.scaffold(self, DB.text("shop"), func() -> void: app.show_menu())
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(tabs)
	for t in ["shop", "chests", "pass"]:
		var b := UI.chip(DB.text("tab_" + t), t == tab, Vector2(300, 80))
		b.pressed.connect(func() -> void: app.show_shop(t))
		tabs.add_child(b)
	match tab:
		"shop":
			_cosmetics(v)
		"chests":
			_chests(v)
		"pass":
			_pass(v)


func _cosmetics(v: VBoxContainer) -> void:
	v.add_child(UI.label(DB.text("shop_note"), 24, Color("7a5a3a")))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	v.add_child(grid)
	var cos: Dictionary = Meta.meta.get("cosmetics", {})
	for cid in cos:
		var c: Dictionary = cos[cid]
		var card := UI.card(grid, Vector2(380, 0))
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(0, 40)
		sw.color = Color(str(c.get("color", c.get("colors", {}).get("wall", "#dddddd"))))
		card.add_child(sw)
		card.add_child(UI.label(DB.loc(c.get("name", {})), 28, Art.INK))
		card.add_child(UI.label(DB.text("slot_" + str(c.get("slot", ""))), 22, Color("7a5a3a")))
		var price: Dictionary = c.get("price", {})
		if Save.owns(cid):
			var equipped: bool = str(Save.data["cosmetics"].get(str(c.get("slot", "")), "")) == cid
			var eb := UI.button(DB.text("equipped") if equipped else DB.text("equip"), UI.CREAM if equipped else UI.BLUE, Vector2(300, 70), 26)
			eb.disabled = equipped
			eb.pressed.connect(func() -> void:
				Save.equip(cid)
				app.show_shop("shop")
			)
			card.add_child(eb)
		elif price.has("pass"):
			card.add_child(UI.label(DB.text("from_pass"), 24, Color("2f5fa8")))
		else:
			var txt := DB.text("buy_for") % int(price.get("coins", 0)) if price.has("coins") else DB.text("buy_gems") % int(price.get("gems", 0))
			var bb := UI.button(txt, UI.GREEN, Vector2(300, 70), 26)
			bb.pressed.connect(func() -> void:
				if Meta.buy_cosmetic(cid):
					Sfx.play("kaching")
					Save.equip(cid)
				else:
					Sfx.play("wrong")
				app.show_shop("shop")
			)
			card.add_child(bb)
	v.add_child(UI.label(DB.text("gems_note"), 24, Color("7a5a3a")))


func _chests(v: VBoxContainer) -> void:
	v.add_child(UI.label(DB.text("keys_have") % int(Save.data["keys"]), 34, Art.INK))
	var buy := UI.button(DB.text("buy_wood"), UI.GOLD, Vector2(520, 90), 30)
	buy.disabled = int(Save.data["keys"]) < 1
	buy.pressed.connect(func() -> void:
		Meta.buy_wood_chest()
		app.show_shop("chests")
	)
	v.add_child(buy)
	var chests: Array = Save.data.get("chests", [])
	if chests.is_empty():
		v.add_child(UI.label(DB.text("no_chests"), 28, Color("7a5a3a")))
	var grid := GridContainer.new()
	grid.columns = 4
	v.add_child(grid)
	for i in chests.size():
		var cd := Meta.chest_def(str(chests[i]))
		var card := UI.card(grid, Vector2(320, 0))
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(0, 80)
		sw.color = Color(str(cd.get("color", "#b9743a")))
		card.add_child(sw)
		card.add_child(UI.label(DB.loc(cd.get("name", {})), 28, Art.INK))
		var need := int(cd.get("keys", 1))
		var ob := UI.button(DB.text("open_keys") % need, UI.GREEN, Vector2(260, 70), 26)
		ob.disabled = int(Save.data["keys"]) < need
		ob.pressed.connect(func() -> void:
			var r := Meta.open_chest(i)
			if not r.is_empty():
				Sfx.play("win")
				_reward_popup(r)
		)
		card.add_child(ob)


func _reward_popup(r: Dictionary) -> void:
	var v := UI.modal(self)
	v.add_child(UI.label(DB.text("chest_open"), 56, Art.GOLD, 10))
	v.add_child(UI.label(Meta.reward_text(r), 34, Art.INK))
	var ok := UI.button(DB.text("close"), UI.GREEN, Vector2(300, 90), 32)
	ok.pressed.connect(func() -> void: app.show_shop("chests"))
	v.add_child(ok)
	ok.grab_focus()


func _pass(v: VBoxContainer) -> void:
	var tier := Meta.pass_tier()
	var ps: Dictionary = Save.data["pass"]
	var per := int(Meta.meta.get("pass", {}).get("xp_per_tier", 100))
	v.add_child(UI.label(DB.text("pass_info") % [Meta.season_index() + 1, tier, Meta.season_days_left()], 30, Art.INK))
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(800, 24)
	bar.max_value = per
	bar.value = int(ps["xp"]) % per
	bar.show_percentage = false
	v.add_child(bar)
	if not bool(ps["has_premium"]):
		var pb := UI.button(DB.text("buy_premium") % int(Meta.meta.get("pass", {}).get("premium_gems", 300)), UI.GOLD, Vector2(640, 90), 30)
		pb.disabled = Save.gems() < int(Meta.meta.get("pass", {}).get("premium_gems", 300))
		pb.pressed.connect(func() -> void:
			Meta.buy_premium_pass()
			app.show_shop("pass")
		)
		v.add_child(pb)
	v.add_child(UI.label(DB.text("pass_note"), 22, Color("7a5a3a")))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for t in range(1, int(Meta.meta.get("pass", {}).get("tiers", 30)) + 1):
		var card := UI.card(grid, Vector2(380, 0))
		card.add_child(UI.label("%s %d" % [DB.text("tier"), t], 24, UI.RED if t <= tier else Color("9a8a7a")))
		for prem in [false, true]:
			var r := Meta.pass_premium_reward(t) if prem else Meta.pass_free_reward(t)
			var claimed: bool = ps["premium" if prem else "free"].has(t)
			var label := ("Premium: " if prem else "") + Meta.reward_text(r)
			var b := UI.button(label, UI.GOLD if prem else UI.CREAM, Vector2(340, 60), 18)
			b.disabled = claimed or t > tier or (prem and not bool(ps["has_premium"]))
			if claimed:
				b.text = "(OK) " + label
			b.pressed.connect(func() -> void:
				if not Meta.claim_pass(t, prem).is_empty():
					Sfx.play("kaching")
					app.show_shop("pass")
			)
			card.add_child(b)
