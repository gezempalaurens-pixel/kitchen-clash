extends Node
## Autoload "Meta": progression and the meta layer on top of Save.
## XP and player level, upgrades -> GameState mods, daily login, daily quests,
## chests, the Chef Pass, cosmetics, leagues and duel rewards.

signal changed

var prog: Dictionary = {}
var meta: Dictionary = {}


func _ready() -> void:
	prog = DB.load_json("res://data/progression.json")
	meta = DB.load_json("res://data/meta.json")
	_refresh_day()


func _today() -> String:
	return Time.get_date_string_from_system()


# ---- XP / player level ------------------------------------------------------

func xp_needed(lvl: int) -> int:
	var x: Dictionary = prog.get("xp", {})
	return int(x.get("base", 100)) + int(x.get("per_level", 25)) * (lvl - 1)


## Adds XP (also to the Chef Pass). Returns the reward of every level gained.
func add_xp(amount: int) -> Array:
	var gained: Array = []
	var d: Dictionary = Save.data
	d["xp"] = int(d["xp"]) + amount
	d["pass"]["xp"] = int(d["pass"]["xp"]) + amount
	var max_l := int(prog.get("xp", {}).get("max_level", 100))
	while int(d["level"]) < max_l and int(d["xp"]) >= xp_needed(int(d["level"])):
		d["xp"] = int(d["xp"]) - xp_needed(int(d["level"]))
		d["level"] = int(d["level"]) + 1
		var r := _level_reward(int(d["level"]))
		_give(r)
		gained.append({"level": d["level"], "reward": r})
	Save.save_game()
	changed.emit()
	return gained


func _level_reward(lvl: int) -> Dictionary:
	var lr: Dictionary = prog.get("level_rewards", {})
	var r := {"coins": int(lr.get("coins_base", 50)) + int(lr.get("coins_per_level", 10)) * lvl}
	if lvl % int(lr.get("gems_every", 5)) == 0:
		r["gems"] = int(lr.get("gems", 5))
	if lvl % int(lr.get("chest_every", 10)) == 0:
		r["chest"] = str(lr.get("chest", "silver"))
	return r


## Applies a reward dictionary {coins, gems, keys, chest, cosmetic}.
func _give(r: Dictionary) -> void:
	var d: Dictionary = Save.data
	d["coins"] = int(d["coins"]) + int(r.get("coins", 0))
	d["gems"] = int(d["gems"]) + int(r.get("gems", 0))
	d["keys"] = int(d["keys"]) + int(r.get("keys", 0))
	if r.has("chest"):
		d["chests"].append(str(r["chest"]))
	if r.has("cosmetic"):
		Save.grant(str(r["cosmetic"]))


func reward_text(r: Dictionary) -> String:
	var parts := PackedStringArray()
	if int(r.get("coins", 0)) > 0:
		parts.append("+%d %s" % [int(r["coins"]), DB.text("coins").to_lower()])
	if int(r.get("gems", 0)) > 0:
		parts.append("+%d %s" % [int(r["gems"]), DB.text("gems").to_lower()])
	if int(r.get("keys", 0)) > 0:
		parts.append("+%d %s" % [int(r["keys"]), DB.text("keys").to_lower()])
	if r.has("chest"):
		parts.append(DB.loc(chest_def(str(r["chest"])).get("name", "")))
	if r.has("cosmetic"):
		parts.append(DB.loc(cosmetic(str(r["cosmetic"])).get("name", "")))
	return ", ".join(parts)


# ---- upgrades -> GameState mods ----------------------------------------------

## Modifiers for a kitchen. normalized=true gives every player the same
## baseline (ranked duels): skill decides, not money.
func mods_for(rest_id: String, normalized: bool = false) -> Dictionary:
	if normalized:
		return {}
	var rest: Dictionary = DB.restaurants.get(rest_id, {})
	var cook_mult := {}
	var window_mult := {}
	var extra := {}
	for app_id in rest.get("appliances", []):
		var lvl := Save.upgrade_level(rest_id, "appliances", app_id)
		for u in DB.appliances.get(app_id, {}).get("upgrades", []):
			if int(u.get("level", 1)) == lvl:
				cook_mult[app_id] = float(u.get("cook_mult", 1.0))
				window_mult[app_id] = float(u.get("window_mult", 1.0))
				extra[app_id] = int(u.get("extra_slots", 0))
	var price := {}
	var bonus := float(prog.get("ingredient_upgrade", {}).get("price_bonus", 0.15))
	for rid in DB.recipes:
		var ings := recipe_ingredients(rid)
		if ings.is_empty():
			continue
		var total := 0.0
		for ing in ings:
			total += float(Save.upgrade_level(rest_id, "ingredients", ing) - 1)
		price[rid] = 1.0 + bonus * total / float(ings.size())
	var patience := 1.0
	var tip := 1.0
	for iid in prog.get("interior", {}):
		var lvl := Save.upgrade_level(rest_id, "interior", iid)
		var it: Dictionary = prog["interior"][iid]
		patience += float(it.get("patience", 0.0)) * lvl
		tip += float(it.get("tip", 0.0)) * lvl
	return {"cook_mult": cook_mult, "window_mult": window_mult, "extra_slots": extra, "price_mult": price,
		"patience_mult": patience, "tip_mult": tip}


## Raw ingredients a recipe is made from (for the +15% price upgrades).
func recipe_ingredients(rid: String) -> Array:
	var r: Dictionary = DB.recipes.get(rid, {})
	var out: Array = []
	if str(r.get("kind", "")) == "plated":
		out.append(str(r.get("base", "")))
		for c in r.get("components", []):
			if DB.ingredients.has(c):
				out.append(c)
			else:
				for app in DB.appliances:
					if str(DB.appliances[app].get("output", "")) == c:
						out.append(str(DB.appliances[app].get("input", "")))
	else:
		var product := str(r.get("product", ""))
		var seen := 0
		var want := product
		while want != "" and seen < 4:
			seen += 1
			var found := ""
			for app in DB.appliances:
				var a: Dictionary = DB.appliances[app]
				if str(a.get("output", "")) == want:
					var inp := str(a.get("input", ""))
					if DB.ingredients.has(inp):
						out.append(inp)
					else:
						found = inp
			want = found
	var clean: Array = []
	for x in out:
		if DB.ingredients.has(x) and not clean.has(x):
			clean.append(x)
	return clean


func upgrade_cost(rest_id: String, group: String, id: String) -> int:
	var lvl := Save.upgrade_level(rest_id, group, id)
	match group:
		"appliances":
			for u in DB.appliances.get(id, {}).get("upgrades", []):
				if int(u.get("level", 1)) == lvl + 1:
					return int(u.get("cost", 0))
		"ingredients":
			var costs: Array = prog.get("ingredient_upgrade", {}).get("costs", [])
			if lvl < costs.size():
				return int(costs[lvl])
		"interior":
			var costs: Array = prog.get("interior", {}).get(id, {}).get("costs", [])
			if lvl < costs.size():
				return int(costs[lvl])
	return -1


func buy_upgrade(rest_id: String, group: String, id: String) -> bool:
	var cost := upgrade_cost(rest_id, group, id)
	if cost < 0 or not Save.spend(cost):
		return false
	Save.set_upgrade(rest_id, group, id, Save.upgrade_level(rest_id, group, id) + 1)
	changed.emit()
	return true


# ---- daily login + quests -------------------------------------------------------

func _refresh_day() -> void:
	var dl: Dictionary = Save.data["daily"]
	var today := _today()
	if str(dl.get("quests_day", "")) != today:
		dl["quests_day"] = today
		var pool: Array = meta.get("quests", []).duplicate()
		var r := RandomNumberGenerator.new()
		r.seed = hash(today + str(Save.data["player_id"]))
		var picked: Array = []
		while picked.size() < 3 and not pool.is_empty():
			var q: Dictionary = pool.pop_at(r.randi_range(0, pool.size() - 1))
			var targets: Array = q.get("targets", [1])
			picked.append({"id": q["id"], "target": int(targets[r.randi_range(0, targets.size() - 1)]), "progress": 0, "claimed": false})
		dl["quests"] = picked
	if str(dl.get("day", "")) != today:
		var yesterday := Time.get_date_string_from_unix_time(Time.get_unix_time_from_system() - 86400)
		dl["streak"] = (int(dl.get("streak", 0)) % 7) + 1 if str(dl.get("day", "")) == yesterday else 1
		dl["day"] = today
	Save.save_game()


func daily_available() -> bool:
	_refresh_day()
	return str(Save.data["daily"].get("claimed_day", "")) != _today()


func daily_streak() -> int:
	return int(Save.data["daily"].get("streak", 1))


func claim_daily() -> Dictionary:
	if not daily_available():
		return {}
	var rewards: Array = meta.get("daily_login", [])
	var r: Dictionary = rewards[clampi(daily_streak() - 1, 0, rewards.size() - 1)]
	_give(r)
	Save.data["daily"]["claimed_day"] = _today()
	Save.save_game()
	changed.emit()
	return r


func quest_def(id: String) -> Dictionary:
	for q in meta.get("quests", []):
		if str(q["id"]) == id:
			return q
	return {}


func quests() -> Array:
	_refresh_day()
	return Save.data["daily"]["quests"]


## Report progress: track("served", 3), track("combo", 12) ...
func track(event: String, amount: int = 1) -> void:
	for q in Save.data["daily"].get("quests", []):
		var d := quest_def(str(q["id"]))
		if str(d.get("event", "")) != event:
			continue
		if str(d.get("mode", "")) == "max":
			q["progress"] = maxi(int(q["progress"]), amount)
		else:
			q["progress"] = int(q["progress"]) + amount
	Save.save_game()


func claim_quest(i: int) -> Dictionary:
	var q: Dictionary = Save.data["daily"]["quests"][i]
	if bool(q["claimed"]) or int(q["progress"]) < int(q["target"]):
		return {}
	q["claimed"] = true
	var r: Dictionary = quest_def(str(q["id"])).get("reward", {})
	_give(r)
	Save.save_game()
	changed.emit()
	return r


func quest_text(q: Dictionary) -> String:
	return DB.loc(quest_def(str(q["id"])).get("text", {})) % int(q["target"])


# ---- chests -------------------------------------------------------------------

func chest_def(id: String) -> Dictionary:
	return meta.get("chests", {}).get(id, {})


func open_chest(index: int) -> Dictionary:
	var chests: Array = Save.data["chests"]
	if index < 0 or index >= chests.size():
		return {}
	var id := str(chests[index])
	var c := chest_def(id)
	var need := int(c.get("keys", 1))
	if int(Save.data["keys"]) < need:
		return {}
	Save.data["keys"] = int(Save.data["keys"]) - need
	chests.remove_at(index)
	var r := RandomNumberGenerator.new()
	r.randomize()
	var cr: Array = c.get("coins", [50, 100])
	var gr: Array = c.get("gems", [0, 1])
	var reward := {"coins": r.randi_range(int(cr[0]), int(cr[1])), "gems": r.randi_range(int(gr[0]), int(gr[1]))}
	if r.randf() < float(c.get("cosmetic_chance", 0.0)):
		var pool: Array = []
		for cid in meta.get("cosmetics", {}):
			var price: Dictionary = meta["cosmetics"][cid].get("price", {})
			if not Save.owns(cid) and not price.has("pass"):
				pool.append(cid)
		if not pool.is_empty():
			reward["cosmetic"] = pool[r.randi_range(0, pool.size() - 1)]
	_give(reward)
	Save.save_game()
	changed.emit()
	return reward


## Spend one key on a wooden chest (available any time).
func buy_wood_chest() -> bool:
	if int(Save.data["keys"]) < 1:
		return false
	Save.data["chests"].append("wood")
	Save.save_game()
	return true


# ---- Chef Pass -------------------------------------------------------------------

func season_index() -> int:
	var p: Dictionary = meta.get("pass", {})
	var start := Time.get_unix_time_from_datetime_string(str(p.get("season_start", "2026-01-01")) + "T00:00:00")
	var days := int((Time.get_unix_time_from_system() - start) / 86400.0)
	return maxi(0, days / int(p.get("season_days", 28)))


func season_days_left() -> int:
	var p: Dictionary = meta.get("pass", {})
	var start := Time.get_unix_time_from_datetime_string(str(p.get("season_start", "2026-01-01")) + "T00:00:00")
	var days := int((Time.get_unix_time_from_system() - start) / 86400.0)
	var season_len := int(p.get("season_days", 28))
	return season_len - days % season_len


func _check_season() -> void:
	var s := season_index()
	var ps: Dictionary = Save.data["pass"]
	if int(ps.get("season", -1)) != s:
		ps["season"] = s
		ps["xp"] = 0
		ps["free"] = []
		ps["premium"] = []
		ps["has_premium"] = false
		# soft reset of the local rating copy: halfway back to 1000
		Save.data["rating"] = 1000 + int((int(Save.data["rating"]) - 1000) / 2.0)
		Save.save_game()


func pass_tier() -> int:
	_check_season()
	var per := int(meta.get("pass", {}).get("xp_per_tier", 100))
	return mini(int(meta.get("pass", {}).get("tiers", 30)), int(Save.data["pass"]["xp"]) / per)


func pass_free_reward(tier: int) -> Dictionary:
	match tier % 3:
		0:
			return {"gems": 3}
		1:
			return {"coins": 60 + tier * 5}
	return {"keys": 1}


func pass_premium_reward(tier: int) -> Dictionary:
	var cos: Dictionary = meta.get("pass_premium_rewards", {})
	if cos.has(str(tier)):
		return {"cosmetic": str(cos[str(tier)])}
	return {"coins": 120 + tier * 10, "gems": 2}


func claim_pass(tier: int, premium: bool) -> Dictionary:
	_check_season()
	var ps: Dictionary = Save.data["pass"]
	var key := "premium" if premium else "free"
	if tier > pass_tier() or ps[key].has(tier) or (premium and not bool(ps["has_premium"])):
		return {}
	var r := pass_premium_reward(tier) if premium else pass_free_reward(tier)
	ps[key].append(tier)
	_give(r)
	Save.save_game()
	changed.emit()
	return r


func buy_premium_pass() -> bool:
	var cost := int(meta.get("pass", {}).get("premium_gems", 300))
	if bool(Save.data["pass"]["has_premium"]) or not Save.spend(0, cost):
		return false
	Save.data["pass"]["has_premium"] = true
	Save.save_game()
	changed.emit()
	return true


# ---- cosmetics ----------------------------------------------------------------

func cosmetic(cid: String) -> Dictionary:
	return meta.get("cosmetics", {}).get(cid, {})


func buy_cosmetic(cid: String) -> bool:
	var price: Dictionary = cosmetic(cid).get("price", {})
	if Save.owns(cid) or price.has("pass"):
		return false
	if not Save.spend(int(price.get("coins", 0)), int(price.get("gems", 0))):
		return false
	Save.grant(cid)
	Save.save_game()
	changed.emit()
	return true


# ---- leagues + duel rewards -----------------------------------------------------

func league(rating: int) -> Dictionary:
	var best: Dictionary = {}
	for l in DB.duel.get("leagues", []):
		if rating >= int(l.get("min", 0)):
			best = l
	return best


## "Goud II" style label. Each league has 3 divisions (III lowest).
func league_label(rating: int) -> String:
	var ls: Array = DB.duel.get("leagues", [])
	var l := league(rating)
	var idx := ls.find(l)
	var lo := int(l.get("min", 0))
	var hi := int(ls[idx + 1].get("min", lo + 150)) if idx + 1 < ls.size() else lo + 300
	var step := maxf(1.0, float(hi - lo) / 3.0)
	var div := 3 - clampi(int(float(rating - lo) / step), 0, 2)
	return "%s %s" % [DB.loc(l.get("name", {})), ["I", "II", "III"][div - 1]]


## Rewards + stats after a duel. Returns what the player got.
func apply_duel_result(won: int, my_stats: Dictionary, kind: String) -> Dictionary:
	var rw: Dictionary = DB.duel.get("rewards", {})
	var st: Dictionary = Save.data["stats"]
	st["duels"] = int(st["duels"]) + 1
	var r := {}
	if won == 1:
		st["wins"] = int(st["wins"]) + 1
		r = {"coins": int(rw.get("win_coins", 60)), "keys": int(rw.get("win_key", 1))}
		track("duel_win", 1)
	elif won == 0:
		st["losses"] = int(st["losses"]) + 1
		r = {"coins": int(rw.get("loss_coins", 20))}
	else:
		st["draws"] = int(st["draws"]) + 1
		r = {"coins": int(rw.get("loss_coins", 20))}
	st["max_combo"] = maxi(int(st["max_combo"]), int(my_stats.get("max_combo", 0)))
	st["served"] = int(st["served"]) + int(my_stats.get("served", 0))
	track("served", int(my_stats.get("served", 0)))
	track("combo", int(my_stats.get("max_combo", 0)))
	track("perfect", int(my_stats.get("perfect", 0)))
	_give(r)
	var lv := add_xp(int(rw.get("win_xp", 50)) if won == 1 else int(rw.get("loss_xp", 20)))
	r["levels"] = lv
	Save.save_game()
	return r


func winrate() -> int:
	var st: Dictionary = Save.data["stats"]
	var n := int(st["duels"])
	return 0 if n == 0 else int(round(100.0 * float(st["wins"]) / float(n)))


func favorite_restaurant() -> String:
	var plays: Dictionary = Save.data["stats"].get("rest_plays", {})
	var best := ""
	var bn := -1
	for k in plays:
		if int(plays[k]) > bn:
			bn = int(plays[k])
			best = str(k)
	return DB.loc(DB.restaurants.get(best, {}).get("name", "-")) if best != "" else "-"
