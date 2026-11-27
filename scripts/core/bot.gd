class_name Bot
extends RefCounted
## AI chef. Plays a GameState through the same act_* methods a player uses,
## so it can never do anything a human could not. Difficulty comes from
## data/bots.json: reaction time, error chance, how often it forgets food on
## the fire, and how it uses power-ups.

var gs: GameState
var cfg: Dictionary
var rng := RandomNumberGenerator.new()
var timer := 0.5
var powerup_timer := 3.0


func _init(state: GameState, conf: Dictionary, seed_v: int = 7) -> void:
	gs = state
	cfg = conf
	rng.seed = seed_v


## Returns true when it acted this tick.
func tick(dt: float) -> bool:
	if gs.finished:
		return false
	timer -= dt
	if timer > 0.0:
		return false
	var react := float(cfg.get("reaction_ms", 600)) / 1000.0
	timer = react * rng.randf_range(0.7, 1.35)
	if rng.randf() < float(cfg.get("error_chance", 0.05)):
		_mistake()
		return true
	return _act()


## Picks a power-up slot to fire, or -1. Called by the duel controller.
func choose_powerup(slots: Array, ready: bool, own: GameState, foe: GameState) -> int:
	if not ready or slots.is_empty():
		return -1
	var style := str(cfg.get("powerups", "random"))
	if style == "none":
		return -1
	if style == "random":
		return rng.randi_range(0, slots.size() - 1) if rng.randf() < 0.35 else -1
	# smart: defend when own customers are struggling, attack when the rival is busy
	var own_low := 0
	for c in own.customers:
		if c != null and str(c["state"]) == "wait" and float(c["patience"]) / float(c["max"]) < 0.4:
			own_low += 1
	var foe_busy := 0
	for c in foe.customers:
		if c != null and str(c["state"]) == "wait":
			foe_busy += 1
	for i in slots.size():
		var pid := str(slots[i])
		var kind := str(DB.powerups.get(pid, {}).get("kind", ""))
		if kind == "defense" and own_low >= 2:
			return i
		if kind == "sabotage" and foe_busy >= 2:
			return i
	return -1


func _mistake() -> void:
	match rng.randi_range(0, 2):
		0:
			# grabs a random ingredient
			var items := gs.unlocked.keys()
			if not items.is_empty():
				var it := str(items[rng.randi_range(0, items.size() - 1)])
				if DB.ingredients.has(it):
					gs.act_source(it)
		1:
			# serves the wrong customer
			for i in gs.plates.size():
				if gs.plates[i] != null:
					gs.act_drop({"t": "plate", "i": i}, {"t": "customer", "i": rng.randi_range(0, gs.customers.size() - 1)})
					return
		_:
			pass  # daydreaming


func _act() -> bool:
	var waiting: Array = []
	for i in gs.customers.size():
		var c = gs.customers[i]
		if c != null and str(c["state"]) == "wait":
			waiting.append(i)
	waiting.sort_custom(func(a: int, b: int) -> bool:
		return float(gs.customers[a]["patience"]) < float(gs.customers[b]["patience"]))
	# 1. serve whoever can be served (most urgent first)
	for i in waiting:
		if _can_serve(gs.customers[i]):
			return gs.act_customer(i)
	# 2. clear burnt food
	for app in gs.cookers:
		for s in gs.cookers[app].size():
			if gs.slot_state(app, s) == GameState.Cook.BURNT:
				return gs.act_appliance(app, s)
	# open order entries
	var plated: Array = []
	var held: Dictionary = {}
	var drinks: Dictionary = {}
	for i in waiting:
		for e in gs.customers[i]["order"]:
			if bool(e["done"]):
				continue
			var r: Dictionary = DB.recipes.get(str(e["recipe"]), {})
			match str(r.get("kind", "")):
				"plated":
					plated.append(r)
				"held":
					var h := str(r.get("holder", ""))
					held[h] = int(held.get(h, 0)) + 1
				"drink":
					var a := str(r.get("appliance", ""))
					drinks[a] = int(drinks.get(a, 0)) + 1
	# 3. take finished food off the heat (sometimes the bot is too slow)
	var forget := rng.randf() < float(cfg.get("burn_chance", 0.0))
	if not forget:
		for app in gs.cookers:
			var a: Dictionary = DB.appliances[app]
			for s in gs.cookers[app].size():
				var st := gs.slot_state(app, s)
				if st != GameState.Cook.READY and st != GameState.Cook.WARNING:
					continue
				var dest := str(a.get("output_to", "plate"))
				if dest == "plate":
					if _plate_needing(str(a.get("output", ""))) >= 0:
						return gs.act_appliance(app, s)
				elif int(gs.holders.get(dest, 0)) < int(gs.bal.get("holder_capacity", 4)):
					return gs.act_appliance(app, s)
	# 4. plates: match each plate to a wanted recipe
	var want: Array = plated.duplicate()
	var assigned: Array = []
	for j in gs.plates.size():
		assigned.append(null)
		var p = gs.plates[j]
		if p == null:
			continue
		var best := -1
		for k in want.size():
			if _subset(p, want[k]):
				best = k
				if _exact(p, want[k]):
					break
		if best >= 0:
			assigned[j] = want[best]
			want.remove_at(best)
	for j in gs.plates.size():
		if gs.plates[j] != null and assigned[j] == null:
			return gs.act_drop({"t": "plate", "i": j}, {"t": "trash"})
	for j in gs.plates.size():
		if assigned[j] == null:
			continue
		for comp in assigned[j].get("components", []):
			if gs.plates[j]["comp"].has(comp) or not gs.is_topping(str(comp)):
				continue
			return gs.act_drop({"t": "source", "item": str(comp)}, {"t": "plate", "i": j})
	if not want.is_empty() and gs.plates.has(null):
		return gs.act_source(str(want[0].get("base", "bun")))
	# 5. start cooking what plates and holders still miss (follows feed chains)
	var need_by: Dictionary = {}
	var busy_by: Dictionary = {}
	for pass_i in 2:
		for app in gs.cookers:
			var a: Dictionary = DB.appliances[app]
			var out := str(a.get("output", ""))
			var dest := str(a.get("output_to", "plate"))
			var busy := 0
			for s in gs.cookers[app].size():
				var st := gs.slot_state(app, s)
				if st != GameState.Cook.EMPTY and st != GameState.Cook.BURNT:
					busy += 1
			var need := 0
			if dest == "plate":
				for j in gs.plates.size():
					if assigned[j] != null and not gs.plates[j]["comp"].has(out) and assigned[j].get("components", []).has(out):
						need += 1
				for r in want:
					if r.get("components", []).has(out):
						need += 1
			else:
				var missing := int(held.get(dest, 0)) - int(gs.holders.get(dest, 0))
				need = int(ceil(float(maxi(0, missing)) / float(maxi(1, int(a.get("yield", 1))))))
			need_by[app] = need
			busy_by[app] = busy
			var feed := str(a.get("input_from", ""))
			if pass_i == 0 and feed != "" and need > busy and int(gs.holders.get(feed, 0)) <= 0:
				held[feed] = int(held.get(feed, 0)) + need - busy
	for app in gs.cookers:
		var a: Dictionary = DB.appliances[app]
		var need := int(need_by.get(app, 0))
		var busy := int(busy_by.get(app, 0))
		if need <= busy or busy >= gs.cookers[app].size():
			continue
		var feed := str(a.get("input_from", ""))
		if feed == "":
			return gs.act_source(str(a.get("input", "")))
		if int(gs.holders.get(feed, 0)) > 0:
			return gs.act_holder(feed)
	# 6. drinks
	for app in drinks:
		var cups: Array = gs.dispensers.get(app, [])
		var placed := 0
		for c in cups:
			if float(c) >= 0.0:
				placed += 1
		if int(drinks[app]) > placed and placed < cups.size():
			return gs.act_source(str(DB.appliances[app].get("input", "")))
	return false


func _can_serve(c: Dictionary) -> bool:
	for e in c["order"]:
		if bool(e["done"]):
			continue
		var r: Dictionary = DB.recipes.get(str(e["recipe"]), {})
		match str(r.get("kind", "")):
			"plated":
				for p in gs.plates:
					if gs._plate_matches(p, r):
						return true
			"held":
				if int(gs.holders.get(str(r.get("holder", "")), 0)) > 0:
					return true
			"drink":
				var app := str(r.get("appliance", ""))
				if gs.dispensers.has(app):
					for s in gs.dispensers[app].size():
						if gs.cup_ready(app, s):
							return true
	return false


func _plate_needing(item: String) -> int:
	for j in gs.plates.size():
		var p = gs.plates[j]
		if p != null and not p["comp"].has(item):
			return j
	return -1


func _subset(p: Dictionary, r: Dictionary) -> bool:
	if str(p["base"]) != str(r.get("base", "")):
		return false
	var comps: Array = r.get("components", [])
	for k in p["comp"]:
		if not comps.has(k):
			return false
	return true


func _exact(p: Dictionary, r: Dictionary) -> bool:
	return _subset(p, r) and p["comp"].size() == r.get("components", []).size()
