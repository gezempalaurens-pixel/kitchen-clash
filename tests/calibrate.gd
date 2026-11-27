extends Node
## Sets the coin targets of every generated solo level by letting the "chef"
## bot play it with three different bot seeds. 3 stars = ~92% of the bot's
## average, 2 stars = 72%, 1 star = 50%. Requirements the bot cannot meet
## are relaxed. Run: godot --headless res://tests/calibrate.tscn


func _ready() -> void:
	await get_tree().process_frame
	for rid in DB.restaurants:
		var path := str(DB.restaurants[rid]["levels_file"])
		var data: Dictionary = DB.load_json(path)
		for l in data["levels"]:
			if str(l.get("type", "solo")) != "solo":
				continue
			var total := 0.0
			var fails := {}
			for s in 3:
				var gs := GameState.new(rid, l)
				var bot := Bot.new(gs, DB.bots["chef"], 100 + s)
				var n := 0
				while not gs.finished and n < 60 * 900:
					gs.tick(1.0 / 60.0)
					bot.tick(1.0 / 60.0)
					gs.drain_events()
					n += 1
				total += gs.coins
				for r in l["goals"]["requirements"]:
					if not gs.requirement_met(r):
						fails[str(r["type"])] = int(fails.get(str(r["type"]), 0)) + 1
			var avg := total / 3.0
			l["goals"]["coins"] = [_r5(avg * 0.5), _r5(avg * 0.72), _r5(avg * 0.92)]
			var reqs: Array = []
			for r in l["goals"]["requirements"]:
				var t := str(r["type"])
				if int(fails.get(t, 0)) >= 2:
					match t:
						"max_lost":
							r["value"] = int(r["value"]) + 2
						"min_combo":
							r["value"] = maxi(2, int(r["value"]) - 2)
						"no_burn":
							r = {"type": "max_lost", "value": 2}
				reqs.append(r)
			l["goals"]["requirements"] = reqs
			print("%s L%02d avg=%d targets=%s fails=%s" % [rid, int(l["id"]), int(avg), str(l["goals"]["coins"]), str(fails)])
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(data, "  ", false))
	get_tree().quit()


func _r5(v: float) -> int:
	return maxi(5, int(round(v / 5.0)) * 5)
