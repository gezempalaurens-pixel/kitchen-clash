extends Node
## Headless test runner: godot --headless res://tests/test_runner.tscn
## 1. every script compiles   2. every solo level is playable by a bot
## 3. bot-vs-bot duels in every restaurant, with power-ups
## 4. a replay reproduces the duel exactly   5. upgrades / meta sanity

var failures := 0


func _ready() -> void:
	await get_tree().process_frame
	_test_compile()
	_test_levels()
	_test_duels()
	_test_meta()
	print("TESTS DONE, failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		push_error("FAIL: " + msg)
		print("FAIL: " + msg)


func _test_compile() -> void:
	var n := 0
	for dir in ["res://scripts/core", "res://scripts/view", "res://scripts/ui", "res://scripts/net", "res://server"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				var s = load(dir + "/" + f)
				check(s != null, "compile " + f)
				n += 1
	print("compiled %d scripts" % n)


func _test_levels() -> void:
	var count := 0
	for rest_id in DB.restaurants:
		for l in DB.levels_for(rest_id):
			if str(l.get("type", "solo")) != "solo":
				continue
			var gs := GameState.new(rest_id, l)
			var bot := Bot.new(gs, DB.bots["chef"], 3)
			var steps := 0
			while not gs.finished and steps < 60 * 900:
				gs.tick(1.0 / 60.0)
				bot.tick(1.0 / 60.0)
				gs.drain_events()
				steps += 1
			check(gs.finished, "%s L%d did not finish" % [rest_id, int(l["id"])])
			count += 1
	print("levels played: %d" % count)


func _run_duel(rid: String, mode: String, seed_v: int) -> Duel:
	var d := Duel.new(rid, mode, seed_v, ["A", "B"], ["bot", "bot"], [["pepper_bomb", "rush_hour", "chefs_shield"], ["smoke_screen", "frozen_fridge", "turbo_burner"]], ["chef", "souschef"])
	var n := 0
	var powers := 0
	while not d.finished and n < 60 * 400:
		d.advance(1.0 / 60.0)
		for e in d.drain_events():
			if str(e["kind"]) == "powerup":
				powers += 1
		for gs in d.players:
			gs.drain_events()
		n += 1
	d.set_meta("powers", powers)
	return d


func _test_duels() -> void:
	for rid in DB.restaurants:
		for mode in ["quick", "first_to"]:
			var d := _run_duel(rid, mode, 42)
			check(d.finished, "duel %s %s finished" % [rid, mode])
			var r := d.result
			print("duel %-14s %-9s winner=%d scores=%s powerups=%d time=%.0f" % [rid, mode, int(r["winner"]), str(r["scores"]), int(d.get_meta("powers")), d.time])
			check(int(d.get_meta("powers")) > 0, "power-ups used in %s" % rid)
			# replay must reproduce exactly
			var rep := Duel.from_replay(JSON.parse_string(JSON.stringify(d.to_replay())))
			var n := 0
			while not rep.finished and n < 60 * 400:
				rep.advance(1.0 / 60.0)
				rep.drain_events()
				for gs in rep.players:
					gs.drain_events()
				n += 1
			check(str(rep.result.get("scores")) == str(r["scores"]), "replay %s %s scores %s vs %s" % [rid, mode, str(rep.result.get("scores")), str(r["scores"])])
	# sabotage cap: 25% of the duel
	var d2 := Duel.new("burger_shack", "quick", 1, ["A", "B"], ["human", "human"], [["rush_hour"], []])
	d2.charges[0] = 3
	var ok := 0
	for k in 3:
		d2.cooldown[0] = 0.0
		if d2.use_powerup(0, 0):
			ok += 1
	check(ok == 3, "three rush hours fit in the cap (%d)" % ok)
	d2.charges[0] = 3
	d2.cooldown[0] = 0.0
	var blocked := not d2.use_powerup(0, 0)
	check(blocked, "sabotage cap blocks the fourth sabotage")


func _test_meta() -> void:
	var m := Meta.mods_for("burger_shack")
	check(m.has("price_mult") and m["price_mult"].has("burger"), "mods include price multipliers")
	check(Meta.recipe_ingredients("croissant").has("dough"), "croissant comes from dough")
	check(Meta.recipe_ingredients("pizza_pepperoni").has("pizza_dough"), "pizza uses pizza dough")
	check(Meta.league_label(1000) != "", "league label")
	var xp0 := int(Save.data["level"])
	Meta.add_xp(0)
	check(int(Save.data["level"]) == xp0, "xp 0 keeps level")
	check(Meta.quests().size() == 3, "three daily quests")
	var snap := GameState.new("burger_shack", Duel.arena_level("burger_shack", 3))
	for k in 600:
		snap.tick(1.0 / 60.0)
	var copy := GameState.new("burger_shack", Duel.arena_level("burger_shack", 3))
	copy.apply_snapshot(JSON.parse_string(JSON.stringify(snap.to_snapshot())))
	check(copy.customers.size() == snap.customers.size() and copy.coins == snap.coins, "snapshot round trip")
