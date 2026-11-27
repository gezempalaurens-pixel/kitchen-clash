class_name UpgradeScreen
extends Control
## Upgrades per restaurant: appliances (faster, extra slot, slower burning),
## ingredients (+15% price per level) and interior (+patience, +tips).
## Upgrades count in solo; ranked duels normalise them.

var app
var rest_id: String


func _init(app_ref, rid: String) -> void:
	app = app_ref
	rest_id = rid


func _ready() -> void:
	var rest: Dictionary = DB.restaurants.get(rest_id, {})
	var v := UI.scaffold(self, DB.text("upgrades") + " · " + DB.loc(rest.get("name", "")), func() -> void: app.show_levels(rest_id))
	v.add_child(UI.label(DB.text("upgrades_note"), 26, Color("7a5a3a")))
	_section(v, DB.text("appliances"), "appliances", rest.get("appliances", []), 5)
	var ings: Array = []
	for rid in rest.get("duel", {}).get("recipes", []):
		for ing in Meta.recipe_ingredients(rid):
			if not ings.has(ing) and str(DB.ingredients.get(ing, {}).get("role", "")) != "cup":
				ings.append(ing)
	_section(v, DB.text("ingredients"), "ingredients", ings, 5)
	_section(v, DB.text("interior"), "interior", Meta.prog.get("interior", {}).keys(), 3)


func _section(v: VBoxContainer, title: String, group: String, ids: Array, max_lvl: int) -> void:
	v.add_child(UI.label(title, 40, Color("2f5fa8"), 8))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	v.add_child(grid)
	for id in ids:
		var c := UI.card(grid, Vector2(520, 0))
		var nm := str(id)
		var effect := ""
		var lvl := Save.upgrade_level(rest_id, group, str(id))
		match group:
			"appliances":
				nm = DB.loc(DB.appliances.get(id, {}).get("name", id))
				for u in DB.appliances.get(id, {}).get("upgrades", []):
					if int(u.get("level", 1)) == mini(lvl + 1, max_lvl):
						effect = DB.text("next") + ": " + DB.text("up_speed") % int(round((1.0 - float(u.get("cook_mult", 1.0))) * 100.0))
						if int(u.get("extra_slots", 0)) > 0:
							effect += "  ·  +%d %s" % [int(u["extra_slots"]), DB.text("slot")]
			"ingredients":
				nm = DB.loc(DB.ingredients.get(id, {}).get("name", id))
				effect = DB.text("next") + ": " + DB.text("up_price") % int(round(15.0 * mini(lvl, max_lvl - 1)))
			"interior":
				var it: Dictionary = Meta.prog["interior"][id]
				nm = DB.loc(it.get("name", id))
				var nl := mini(lvl + 1, max_lvl)
				effect = DB.text("next") + ": " + DB.text("up_interior") % [int(round(float(it.get("patience", 0)) * 100 * nl)), int(round(float(it.get("tip", 0)) * 100 * nl))]
		c.add_child(UI.label(nm, 32, Art.INK))
		c.add_child(UI.label("%s %d / %d" % [DB.text("level"), lvl, max_lvl], 26, Color("7a5a3a")))
		c.add_child(UI.label(effect, 24, Color("2b6b38")))
		var cost := Meta.upgrade_cost(rest_id, group, str(id))
		if cost < 0:
			c.add_child(UI.label(DB.text("max"), 28, Art.GOLD, 6))
		else:
			var b := UI.button(DB.text("buy_for") % cost, UI.GREEN if Save.coins() >= cost else UI.GREY, Vector2(320, 80), 28)
			b.disabled = Save.coins() < cost
			b.pressed.connect(func() -> void:
				if Meta.buy_upgrade(rest_id, group, str(id)):
					Sfx.play("kaching")
					app.show_upgrades(rest_id)
			)
			c.add_child(b)
