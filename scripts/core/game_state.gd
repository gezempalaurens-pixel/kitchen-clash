class_name GameState
extends RefCounted
## Pure game logic for ONE kitchen. No Nodes, no drawing, no sound.
##
## - The view reads the public fields and calls drain_events() every frame.
## - Player input arrives through the act_* methods (each one tap or one drop).
## - advance(dt) runs fixed 1/60 s steps. Every action is logged with the step
##   it happened on, so a replay with the same seed reproduces the game exactly.
## - All randomness comes from `rng`, seeded by the level. Both duel players
##   get the same seed and therefore the same customers in the same order.

enum Cook { EMPTY, COOKING, READY, WARNING, BURNT }
const STEP := 1.0 / 60.0

var bal: Dictionary
var level: Dictionary
var restaurant_id: String
var mods: Dictionary = {}       # upgrades, see Progress.mods_for()
var rng := RandomNumberGenerator.new()
var rng_extra := RandomNumberGenerator.new()  # extra customers (Rush Hour) never disturb `rng`

# progress
var time := 0.0
var steps := 0
var coins := 0
var combo := 0
var max_combo := 0
var last_serve_time := -100.0
var served := 0
var served_items := 0
var lost := 0
var burnt := 0
var spawned := 0
var refusals := 0
var perfect_streak := 0
var perfect_bonus_total := 0
var perfect_count := 0
var critic_stars := 0
var finished := false
var timed_out := false
var result: Dictionary = {}

# kitchen
var menu: Array = []
var unlocked: Dictionary = {}
var customers: Array = []
var next_spawn := 0.0
var cookers: Dictionary = {}
var dispensers: Dictionary = {}
var holders: Dictionary = {}
var plates: Array = []
var selected_plate := -1
var tutorial_step := 0
var events: Array = []
var outbox: Array = []        # score events for the online server
var net_out := false
var action_log: Array = []
var recording := true
var _uid := 0
var _acc := 0.0

# duel effects: id -> seconds left
var effects: Dictionary = {}
var frozen_item := ""
var serve_lock := 0.0
var extra_queue: Array = []
var endless := false


func _init(rest_id: String, lvl: Dictionary, upgrade_mods: Dictionary = {}) -> void:
	restaurant_id = rest_id
	level = lvl
	mods = upgrade_mods
	bal = DB.balance
	rng.seed = int(lvl.get("seed", 1))
	rng_extra.seed = int(lvl.get("seed", 1)) * 7919 + 17
	endless = int(lvl.get("customers", 10)) <= 0
	menu = lvl.get("recipes", [])
	for rid in menu:
		_unlock_recipe(DB.recipes.get(rid, {}))
	var rest: Dictionary = DB.restaurants.get(rest_id, {})
	for app_id in rest.get("appliances", []):
		var a: Dictionary = DB.appliances.get(app_id, {})
		var slots: Array = []
		var n := int(a.get("slots", 1)) + int(mods.get("extra_slots", {}).get(app_id, 0))
		for i in n:
			slots.append(-1.0)
		if str(a.get("kind", "")) == "dispenser":
			dispensers[app_id] = slots
		else:
			cookers[app_id] = slots
	for h in rest.get("holders", []):
		holders[str(h.get("id", "")) if typeof(h) == TYPE_DICTIONARY else str(h)] = 0
	for i in int(bal.get("plate_slots", 4)):
		plates.append(null)
	for i in int(bal.get("max_customers", 4)):
		customers.append(null)
	next_spawn = float(bal.get("first_spawn_delay", 1.0))


func _unlock_recipe(r: Dictionary) -> void:
	var needs: Array = []
	if str(r.get("kind", "")) == "plated":
		needs.append(str(r.get("base", "bun")))
		needs.append_array(r.get("components", []))
	var product := str(r.get("product", ""))
	var chain: Array = []
	for app_id in DB.appliances:
		var a: Dictionary = DB.appliances[app_id]
		var out := str(a.get("output", ""))
		if (product != "" and out == product) or needs.has(out):
			chain.append(app_id)
	# follow appliances that feed other appliances (dough -> proofer -> oven)
	var i := 0
	while i < chain.size():
		var a: Dictionary = DB.appliances[chain[i]]
		unlocked[chain[i]] = true
		var feed := str(a.get("input_from", ""))
		if feed == "":
			unlocked[str(a.get("input", ""))] = true
		else:
			for other in DB.appliances:
				if str(DB.appliances[other].get("output_to", "")) == feed and not chain.has(other):
					chain.append(other)
		i += 1
	for n in needs:
		unlocked[n] = true


# =====================================================================
# Queries
# =====================================================================

## [cook_time, ready_window, warn_window] including upgrades.
func timing(app_id: String) -> Array:
	var a: Dictionary = DB.appliances.get(app_id, {})
	var cm := float(mods.get("cook_mult", {}).get(app_id, 1.0))
	var wm := float(mods.get("window_mult", {}).get(app_id, 1.0))
	return [float(a.get("cook_time", 4.0)) * cm, float(a.get("ready_window", 4.0)) * wm, float(a.get("warn_window", 2.0)) * wm]


func cook_state(app_id: String, t: float) -> int:
	if t < 0.0:
		return Cook.EMPTY
	var tm := timing(app_id)
	if t < tm[0]:
		return Cook.COOKING
	if t < tm[0] + tm[1]:
		return Cook.READY
	if t < tm[0] + tm[1] + tm[2]:
		return Cook.WARNING
	return Cook.BURNT


func slot_state(app_id: String, slot: int) -> int:
	return cook_state(app_id, float(cookers[app_id][slot]))


func fill_time(app_id: String) -> float:
	return float(DB.appliances.get(app_id, {}).get("fill_time", 2.0)) * float(mods.get("cook_mult", {}).get(app_id, 1.0))


func cup_ready(app_id: String, slot: int) -> bool:
	return float(dispensers[app_id][slot]) >= fill_time(app_id)


func hearts_of(c: Dictionary) -> int:
	var h := int(bal.get("hearts", 5))
	var frac := float(c["patience"]) / maxf(0.001, float(c["max"]))
	return clampi(int(ceil(frac * h)), 0, h)


func is_base(item: String) -> bool:
	return str(DB.ingredients.get(item, {}).get("role", "")) == "base"


func is_topping(item: String) -> bool:
	return str(DB.ingredients.get(item, {}).get("role", "")) == "topping"


func combo_mult() -> float:
	var m := 1.0
	for tier in bal.get("combo_tiers", []):
		if combo >= int(tier.get("min", 0)):
			m = float(tier.get("mult", 1.0))
	return m


func customers_total() -> int:
	return 1000000 if endless else int(level.get("customers", 10))


func time_limit() -> float:
	return float(level.get("time_limit", 0))


## Duel score: coins (already minus burnt food) minus a penalty per lost customer.
func duel_score() -> int:
	return coins - lost * int(DB.duel.get("lost_penalty", 30))


func has_effect(id: String) -> bool:
	return float(effects.get(id, 0.0)) > 0.0


func tutorial_text() -> String:
	var tut: Array = level.get("tutorial", [])
	if tutorial_step < tut.size():
		return DB.loc(tut[tutorial_step].get("text", ""))
	return ""


func drain_events() -> Array:
	var out := events
	events = []
	return out


# =====================================================================
# Simulation
# =====================================================================

## Real-time driver: runs as many fixed steps as `dt` covers.
func advance(dt: float) -> void:
	_acc += minf(dt, 0.25)
	while _acc >= STEP and not finished:
		_acc -= STEP
		tick(STEP)


func tick(dt: float) -> void:
	if finished:
		return
	steps += 1
	time += dt
	for id in effects.keys():
		effects[id] = float(effects[id]) - dt
		if float(effects[id]) <= 0.0:
			effects.erase(id)
			if id == "frozen":
				frozen_item = ""
			_emit("effect_end", {"effect": id})
	serve_lock = maxf(0.0, serve_lock - dt)
	var speed := float(DB.powerups.get("turbo_burner", {}).get("speed", 1.3)) if has_effect("turbo_burner") else 1.0
	_tick_cookers(dt * speed)
	_tick_dispensers(dt * speed)
	if combo > 0 and time - last_serve_time > float(bal.get("combo_window", 3.0)):
		combo = 0
		_emit("combo_end", {})
	_tick_customers(dt)
	_tick_spawn(dt)
	_check_end()


func _tick_cookers(dt: float) -> void:
	for app_id in cookers:
		var slots: Array = cookers[app_id]
		for i in slots.size():
			var t := float(slots[i])
			if t < 0.0:
				continue
			var before := cook_state(app_id, t)
			slots[i] = t + dt
			var after := cook_state(app_id, t + dt)
			if after != before:
				_on_cook_change(app_id, i, after)


func _on_cook_change(app_id: String, i: int, after: int) -> void:
	if after == Cook.READY:
		_emit("ready", {"app": app_id, "slot": i})
	elif after == Cook.WARNING:
		_emit("warn", {"app": app_id, "slot": i})
	elif after == Cook.BURNT:
		burnt += 1
		_emit("burnt", {"app": app_id, "slot": i})


func _tick_dispensers(dt: float) -> void:
	for app_id in dispensers:
		var cups: Array = dispensers[app_id]
		var fill := fill_time(app_id)
		for i in cups.size():
			var t := float(cups[i])
			if t < 0.0 or t >= fill:
				continue
			cups[i] = minf(fill, t + dt)
			if float(cups[i]) >= fill:
				_emit("cup_ready", {"app": app_id, "slot": i})


func _tick_customers(dt: float) -> void:
	var calm := has_effect("calm_music")
	for spot in customers.size():
		var c = customers[spot]
		if c == null:
			continue
		match str(c["state"]):
			"enter":
				c["timer"] = float(c["timer"]) - dt
				if float(c["timer"]) <= 0.0:
					c["state"] = "wait"
			"wait":
				if not calm:
					c["patience"] = float(c["patience"]) - dt
				if float(c["patience"]) <= 0.0:
					c["patience"] = 0.0
					_customer_lost(spot)
			"leave_happy", "leave_angry":
				c["timer"] = float(c["timer"]) - dt
				if float(c["timer"]) <= 0.0:
					customers[spot] = null


func _tick_spawn(dt: float) -> void:
	if (spawned >= customers_total() and extra_queue.is_empty()) or _time_up():
		return
	next_spawn -= dt
	if next_spawn > 0.0:
		return
	var free: Array = []
	for i in customers.size():
		if customers[i] == null:
			free.append(i)
	if free.is_empty():
		next_spawn = 0.5
		return
	if not extra_queue.is_empty():
		var typ := str(extra_queue.pop_front())
		_spawn_customer(int(free[rng_extra.randi_range(0, free.size() - 1)]), typ, rng_extra, true)
		next_spawn = 0.8
		return
	if spawned >= customers_total():
		return
	var forced := ""
	if spawned == customers_total() - 1 and str(level.get("final_customer", "")) != "":
		forced = str(level["final_customer"])
	_spawn_customer(int(free[rng.randi_range(0, free.size() - 1)]), forced, rng, false)
	next_spawn = _spawn_interval()


func _spawn_interval() -> float:
	var iv: Array = level.get("spawn_interval", bal.get("spawn_interval", [3.0, 6.0]))
	var n_steps := floorf(time / float(bal.get("spawn_speedup_every", 30.0)))
	var factor := maxf(float(bal.get("spawn_min_factor", 0.4)), 1.0 - n_steps * float(bal.get("spawn_speedup_factor", 0.1)))
	return rng.randf_range(float(iv[0]), float(iv[1])) * factor


func _spawn_customer(spot: int, forced_type: String, r: RandomNumberGenerator, extra: bool) -> void:
	var type_id := forced_type if forced_type != "" else _pick_weighted(level.get("customer_types", {"normal": 1}), r)
	var t: Dictionary = DB.customer_types.get(type_id, DB.customer_types.get("normal", {}))
	var size_range: Array = t.get("order_size", [1, 3])
	var hi := mini(int(size_range[1]), int(level.get("max_items", 4)))
	if type_id == "boss":
		hi = int(size_range[1])
	var lo := mini(int(size_range[0]), hi)
	var n := clampi(r.randi_range(lo, hi), 1, 4)
	var weights: Dictionary = {}
	for rid in menu:
		weights[rid] = float(DB.recipes.get(rid, {}).get("weight", 1))
	var order: Array = []
	for i in n:
		order.append({"recipe": _pick_weighted(weights, r), "done": false})
	var patience := float(t.get("patience", 25.0)) * float(level.get("patience_mult", 1.0)) * float(mods.get("patience_mult", 1.0))
	_uid += 1
	customers[spot] = {
		"uid": _uid, "type": type_id, "order": order, "patience": patience, "max": patience,
		"state": "enter", "timer": float(bal.get("walk_in_time", 1.1)), "refused": 0,
		"look": _make_look(r), "extra": extra,
	}
	if not extra:
		spawned += 1
	_emit("customer_arrived", {"spot": spot, "type": type_id})


func _make_look(r: RandomNumberGenerator) -> Dictionary:
	var lk: Dictionary = DB.looks
	return {
		"skin": r.randi_range(0, maxi(0, lk.get("skin", []).size() - 1)),
		"shirt": r.randi_range(0, maxi(0, lk.get("shirt", []).size() - 1)),
		"hair": r.randi_range(0, maxi(0, lk.get("hair", []).size() - 1)),
		"eye": r.randi_range(0, maxi(0, lk.get("eye", []).size() - 1)),
		"style": r.randi_range(0, maxi(0, int(lk.get("styles", 7)) - 1)),
		"lash": r.randf() < 0.4,
		"glasses": r.randf() < 0.18,
	}


func _pick_weighted(w: Dictionary, r: RandomNumberGenerator) -> String:
	var total := 0.0
	for k in w:
		total += float(w[k])
	var x := r.randf() * total
	for k in w:
		x -= float(w[k])
		if x <= 0.0:
			return str(k)
	return str(w.keys()[0])


func _time_up() -> bool:
	return time_limit() > 0.0 and time >= time_limit()


func _check_end() -> void:
	if endless:
		return
	var anyone := false
	for c in customers:
		if c != null:
			anyone = true
			break
	if _time_up():
		timed_out = true
		_finish()
	elif spawned >= customers_total() and not anyone and extra_queue.is_empty():
		_finish()


## Ends the game from outside (duel timer, forfeit).
func force_finish() -> void:
	_finish()


func _finish() -> void:
	if finished:
		return
	if timed_out:
		for c in customers:
			if c != null and str(c["state"]) in ["enter", "wait"]:
				lost += 1
		lost += maxi(0, customers_total() - spawned)
	finished = true
	result = evaluate()
	_emit("level_end", result.duplicate())


func evaluate() -> Dictionary:
	var goals: Dictionary = level.get("goals", {})
	var targets: Array = goals.get("coins", [])
	var stars := 0
	for t in targets:
		if coins >= int(t):
			stars += 1
	var reqs: Array = []
	var all_ok := true
	for r in goals.get("requirements", []):
		var ok := requirement_met(r)
		reqs.append({"req": r, "ok": ok})
		if not ok:
			all_ok = false
	if not all_ok:
		stars = 0
	return {
		"stars": stars, "passed": stars > 0, "coins": coins, "served": served,
		"lost": lost, "burnt": burnt, "max_combo": max_combo, "critic_stars": critic_stars,
		"requirements": reqs, "time": time, "score": duel_score(), "perfect": perfect_count,
	}


func requirement_met(r: Dictionary) -> bool:
	match str(r.get("type", "")):
		"max_lost":
			return lost <= int(r.get("value", 0))
		"min_combo":
			return max_combo >= int(r.get("value", 0))
		"no_burn":
			return burnt == 0
		"min_served":
			return served >= int(r.get("value", 0))
	return true


# =====================================================================
# Duel effects (power-ups). The Duel controller decides who gets what.
# =====================================================================

## Returns false when a Chef's Shield absorbed it.
func receive_sabotage(pid: String) -> bool:
	_log("receive_sabotage", [pid])
	if has_effect("chefs_shield"):
		effects.erase("chefs_shield")
		_emit("blocked", {"powerup": pid})
		return false
	var p: Dictionary = DB.powerups.get(pid, {})
	match pid:
		"pepper_bomb":
			var add := float(p.get("burn_seconds", 3.0))
			for app_id in cookers:
				var slots: Array = cookers[app_id]
				for i in slots.size():
					if float(slots[i]) >= 0.0:
						var before := cook_state(app_id, float(slots[i]))
						slots[i] = float(slots[i]) + add
						var after := cook_state(app_id, float(slots[i]))
						if after != before:
							_on_cook_change(app_id, i, after)
		"rush_hour":
			for k in int(p.get("customers", 2)):
				extra_queue.append(str(p.get("customer_type", "hasty")))
			next_spawn = minf(next_spawn, 0.6)
		"frozen_fridge":
			var sources: Array = []
			for item in unlocked:
				var role := str(DB.ingredients.get(item, {}).get("role", ""))
				if role != "":
					sources.append(item)
			if not sources.is_empty():
				sources.sort()
				frozen_item = str(sources[rng_extra.randi_range(0, sources.size() - 1)])
				effects["frozen"] = float(p.get("duration", 4.0))
		_:
			effects[pid] = float(p.get("duration", 4.0))
	_emit("sabotaged", {"powerup": pid, "item": frozen_item})
	return true


func use_defense(pid: String) -> void:
	_log("use_defense", [pid])
	var p: Dictionary = DB.powerups.get(pid, {})
	effects[pid] = float(p.get("duration", 5.0))
	_emit("defense", {"powerup": pid})


# =====================================================================
# Player actions: every action is one tap (or one drag-and-drop)
# =====================================================================

func _log(name: String, args: Array) -> void:
	if recording:
		action_log.append([steps, name, args])


## Re-run a logged action (replays).
func apply_logged(name: String, args: Array) -> void:
	recording = false
	callv(name, args)
	recording = true


func act_source(item: String) -> bool:
	if finished:
		return false
	_log("act_source", [item])
	if not unlocked.has(item):
		_emit("locked", {"item": item})
		return false
	if item == frozen_item and has_effect("frozen"):
		_emit("frozen", {"item": item})
		return false
	for app_id in cookers:
		var a: Dictionary = DB.appliances[app_id]
		if str(a.get("input", "")) == item and str(a.get("input_from", "")) == "":
			return _start_cook(app_id, -1)
	for app_id in dispensers:
		if str(DB.appliances[app_id].get("input", "")) == item:
			return _place_cup(app_id, -1)
	if is_base(item):
		return _place_base(item, -1)
	return _add_topping(item, -1)


func act_appliance(app_id: String, slot: int) -> bool:
	if finished:
		return false
	_log("act_appliance", [app_id, slot])
	if not unlocked.has(app_id):
		_emit("locked", {"item": app_id})
		return false
	if dispensers.has(app_id):
		if float(dispensers[app_id][slot]) < 0.0:
			return _place_cup(app_id, slot)
		return false
	match slot_state(app_id, slot):
		Cook.EMPTY:
			return _start_cook(app_id, slot)
		Cook.COOKING:
			_emit("still_cooking", {"app": app_id, "slot": slot})
			return false
		Cook.READY, Cook.WARNING:
			return _take_cooked(app_id, slot, -1)
		Cook.BURNT:
			return _trash_burnt(app_id, slot)
	return false


## Tap on a holder (fries warmer, dough tray): feeds an appliance that takes from it.
func act_holder(holder_id: String) -> bool:
	if finished:
		return false
	_log("act_holder", [holder_id])
	for app_id in cookers:
		if str(DB.appliances[app_id].get("input_from", "")) == holder_id:
			return _start_cook(app_id, -1)
	return false


func act_plate(i: int) -> void:
	if finished or plates[i] == null:
		return
	_log("act_plate", [i])
	selected_plate = -1 if selected_plate == i else i
	_emit("select", {"plate": selected_plate})


func act_trash() -> bool:
	if finished:
		return false
	_log("act_trash", [])
	var i := selected_plate
	if i < 0 or plates[i] == null:
		i = -1
		for k in plates.size():
			if plates[k] != null and not _plate_fits_any_order(plates[k], ""):
				i = k
				break
	if i < 0:
		return false
	return _discard_plate(i)


func act_customer(spot: int) -> bool:
	if finished:
		return false
	_log("act_customer", [spot])
	var c = customers[spot]
	if c == null or str(c["state"]) != "wait":
		return false
	if _locked_serve():
		return false
	if selected_plate >= 0 and plates[selected_plate] != null:
		var p := selected_plate
		selected_plate = -1
		return _serve_plate(spot, p)
	var n := 0
	var order: Array = c["order"]
	for k in order.size():
		if bool(order[k]["done"]):
			continue
		if _deliver_entry(spot, k):
			n += 1
		if customers[spot] == null or str(customers[spot]["state"]) != "wait":
			break
		if serve_lock > 0.0:
			break
	if n == 0:
		_emit("nothing_ready", {"spot": spot})
	return n > 0


func act_drop(src: Dictionary, dst: Dictionary) -> bool:
	if finished:
		return false
	_log("act_drop", [src, dst])
	var dt := str(dst.get("t", ""))
	if dt == "customer" and _locked_serve():
		return false
	match str(src.get("t", "")):
		"plate":
			var i := int(src["i"])
			if plates[i] == null:
				return false
			if dt == "customer":
				return _serve_plate(int(dst["i"]), i)
			if dt == "trash":
				return _discard_plate(i)
		"cooker":
			var app := str(src["app"])
			var slot := int(src["slot"])
			var cs := slot_state(app, slot)
			if cs == Cook.BURNT:
				return _trash_burnt(app, slot)
			if cs != Cook.READY and cs != Cook.WARNING:
				return false
			if dt == "plate":
				return _take_cooked(app, slot, int(dst["i"]))
			if dt == "holder":
				return _take_cooked(app, slot, -1)
			if dt == "trash":
				cookers[app][slot] = -1.0
				_emit("trashed", {"app": app, "slot": slot, "cost": 0})
				return true
		"disp":
			var app := str(src["app"])
			var slot := int(src["slot"])
			if not cup_ready(app, slot):
				return false
			if dt == "customer":
				return _serve_drink(int(dst["i"]), app, slot)
			if dt == "trash":
				dispensers[app][slot] = -1.0
				_emit("trashed", {"app": app, "slot": slot, "cost": 0})
				return true
		"holder":
			if dt == "customer":
				return _serve_held(int(dst["i"]), str(src["id"]))
		"source":
			var item := str(src["item"])
			if item == frozen_item and has_effect("frozen"):
				_emit("frozen", {"item": item})
				return false
			if dt == "plate" and unlocked.has(item):
				if is_base(item):
					return _place_base(item, int(dst["i"]))
				if is_topping(item):
					return _add_topping(item, int(dst["i"]))
	return false


func _locked_serve() -> bool:
	if serve_lock > 0.0:
		_emit("slippery", {})
		return true
	return false


# =====================================================================
# Action helpers
# =====================================================================

func _start_cook(app_id: String, slot: int) -> bool:
	var a: Dictionary = DB.appliances[app_id]
	var feed := str(a.get("input_from", ""))
	if feed != "" and int(holders.get(feed, 0)) <= 0:
		_emit("need_input", {"app": app_id, "holder": feed})
		return false
	var slots: Array = cookers[app_id]
	var i := slot
	if i < 0:
		i = -1
		for k in slots.size():
			if float(slots[k]) < 0.0:
				i = k
				break
	if i < 0 or float(slots[i]) >= 0.0:
		_emit("full", {"app": app_id})
		return false
	if feed != "":
		holders[feed] = int(holders[feed]) - 1
	slots[i] = 0.0
	_emit("cook_start", {"app": app_id, "slot": i, "item": str(a.get("input", ""))})
	return true


func _place_cup(app_id: String, slot: int) -> bool:
	var cups: Array = dispensers[app_id]
	var i := slot
	if i < 0:
		i = -1
		for k in cups.size():
			if float(cups[k]) < 0.0:
				i = k
				break
	if i < 0 or float(cups[i]) >= 0.0:
		_emit("full", {"app": app_id})
		return false
	cups[i] = 0.0
	_emit("cup_placed", {"app": app_id, "slot": i})
	return true


func _place_base(item: String, plate_i: int) -> bool:
	var i := plate_i
	if i < 0:
		i = plates.find(null)
	if i < 0 or plates[i] != null:
		_emit("no_plate", {})
		return false
	plates[i] = {"base": item, "comp": {}}
	_emit("base_placed", {"plate": i, "item": item})
	return true


func _add_topping(item: String, plate_i: int) -> bool:
	var i := plate_i
	if i < 0:
		i = _target_plate(item)
	if i < 0 or plates[i] == null or plates[i]["comp"].has(item) or not _base_allows(plates[i], item):
		_emit("need_base", {"item": item})
		return false
	plates[i]["comp"][item] = true
	_emit("topping_added", {"plate": i, "item": item})
	return true


## A component only fits on a base that some recipe in this level combines it with.
func _base_allows(p: Dictionary, item: String) -> bool:
	for rid in menu:
		var r: Dictionary = DB.recipes.get(rid, {})
		if str(r.get("base", "")) == str(p["base"]) and r.get("components", []).has(item):
			return true
	return false


func _target_plate(item: String) -> int:
	if selected_plate >= 0 and plates[selected_plate] != null and not plates[selected_plate]["comp"].has(item) and _base_allows(plates[selected_plate], item):
		return selected_plate
	var fallback := -1
	for i in plates.size():
		var p = plates[i]
		if p == null or p["comp"].has(item) or not _base_allows(p, item):
			continue
		if fallback < 0:
			fallback = i
		if _plate_fits_any_order(p, item):
			return i
	return fallback


func _plate_fits_any_order(p: Dictionary, extra: String) -> bool:
	var have: Dictionary = p["comp"].duplicate()
	if extra != "":
		have[extra] = true
	for c in customers:
		if c == null or str(c["state"]) != "wait":
			continue
		for e in c["order"]:
			if bool(e["done"]):
				continue
			var r: Dictionary = DB.recipes.get(str(e["recipe"]), {})
			if str(r.get("kind", "")) != "plated" or str(r.get("base", "")) != str(p["base"]):
				continue
			var comps: Array = r.get("components", [])
			var subset := true
			for k in have:
				if not comps.has(k):
					subset = false
					break
			if subset:
				return true
	return false


func _take_cooked(app_id: String, slot: int, plate_i: int) -> bool:
	var a: Dictionary = DB.appliances[app_id]
	var out := str(a.get("output", ""))
	var dest := str(a.get("output_to", "plate"))
	if dest == "plate":
		var i := plate_i
		if i < 0:
			i = _target_plate(out)
		if i < 0 or plates[i] == null or plates[i]["comp"].has(out) or not _base_allows(plates[i], out):
			_emit("need_base", {"item": out})
			return false
		plates[i]["comp"][out] = true
		cookers[app_id][slot] = -1.0
		_emit("to_plate", {"plate": i, "item": out, "app": app_id, "slot": slot})
		return true
	var cap := int(bal.get("holder_capacity", 4))
	var have := int(holders.get(dest, 0))
	if have >= cap:
		_emit("holder_full", {"holder": dest})
		return false
	holders[dest] = mini(cap, have + int(a.get("yield", 1)))
	cookers[app_id][slot] = -1.0
	_emit("to_holder", {"holder": dest, "item": out, "app": app_id, "slot": slot})
	return true


func _trash_burnt(app_id: String, slot: int) -> bool:
	var cost := int(bal.get("burnt_trash_cost", 3))
	cookers[app_id][slot] = -1.0
	coins = maxi(0, coins - cost)
	_emit("trashed", {"app": app_id, "slot": slot, "cost": cost})
	return true


func _discard_plate(i: int) -> bool:
	plates[i] = null
	if selected_plate == i:
		selected_plate = -1
	_emit("trashed", {"plate": i, "cost": 0})
	return true


# ---- serving --------------------------------------------------------------

func _plate_matches(p, r: Dictionary) -> bool:
	if p == null or str(r.get("kind", "")) != "plated":
		return false
	if str(p["base"]) != str(r.get("base", "")):
		return false
	var comps: Array = r.get("components", [])
	if p["comp"].size() != comps.size():
		return false
	for x in comps:
		if not p["comp"].has(x):
			return false
	return true


func _deliver_entry(spot: int, k: int) -> bool:
	var c: Dictionary = customers[spot]
	var r: Dictionary = DB.recipes.get(str(c["order"][k]["recipe"]), {})
	match str(r.get("kind", "")):
		"plated":
			for i in plates.size():
				if _plate_matches(plates[i], r):
					plates[i] = null
					if selected_plate == i:
						selected_plate = -1
					_mark_served(spot, k, {"from": "plate", "plate": i})
					return true
		"held":
			var h := str(r.get("holder", ""))
			if int(holders.get(h, 0)) > 0:
				holders[h] = int(holders[h]) - 1
				_mark_served(spot, k, {"from": h})
				return true
		"drink":
			var app := str(r.get("appliance", ""))
			if dispensers.has(app):
				var cups: Array = dispensers[app]
				for i in cups.size():
					if cup_ready(app, i):
						cups[i] = -1.0
						_mark_served(spot, k, {"from": app, "slot": i})
						return true
	return false


func _open_entry(spot: int, test: Callable) -> int:
	var c = customers[spot]
	if c == null or str(c["state"]) != "wait":
		return -2
	var order: Array = c["order"]
	for k in order.size():
		if bool(order[k]["done"]):
			continue
		if test.call(DB.recipes.get(str(order[k]["recipe"]), {})):
			return k
	return -1


func _serve_plate(spot: int, plate_i: int) -> bool:
	var p = plates[plate_i]
	var k := _open_entry(spot, func(r: Dictionary) -> bool: return _plate_matches(p, r))
	if k == -2:
		return false
	if k < 0:
		_refuse(spot)
		return false
	plates[plate_i] = null
	if selected_plate == plate_i:
		selected_plate = -1
	_mark_served(spot, k, {"from": "plate", "plate": plate_i})
	return true


func _serve_drink(spot: int, app_id: String, slot: int) -> bool:
	var k := _open_entry(spot, func(r: Dictionary) -> bool: return str(r.get("kind", "")) == "drink" and str(r.get("appliance", "")) == app_id)
	if k == -2:
		return false
	if k < 0:
		_refuse(spot)
		return false
	dispensers[app_id][slot] = -1.0
	_mark_served(spot, k, {"from": app_id, "slot": slot})
	return true


func _serve_held(spot: int, holder: String) -> bool:
	if int(holders.get(holder, 0)) <= 0:
		return false
	var k := _open_entry(spot, func(r: Dictionary) -> bool: return str(r.get("kind", "")) == "held" and str(r.get("holder", "")) == holder)
	if k == -2:
		return false
	if k < 0:
		_refuse(spot)
		return false
	holders[holder] = int(holders[holder]) - 1
	_mark_served(spot, k, {"from": holder})
	return true


func _refuse(spot: int) -> void:
	var c: Dictionary = customers[spot]
	var per_heart := float(c["max"]) / float(bal.get("hearts", 5))
	c["patience"] = maxf(0.0, float(c["patience"]) - per_heart * float(bal.get("wrong_dish_heart_penalty", 1)))
	c["refused"] = int(c["refused"]) + 1
	refusals += 1
	_emit("refuse", {"spot": spot})
	if float(c["patience"]) <= 0.0:
		_customer_lost(spot)


func _mark_served(spot: int, k: int, info: Dictionary) -> void:
	var c: Dictionary = customers[spot]
	c["order"][k]["done"] = true
	if time - last_serve_time <= float(bal.get("combo_window", 3.0)):
		combo += 1
	else:
		combo = 1
	last_serve_time = time
	max_combo = maxi(max_combo, combo)
	served_items += 1
	if has_effect("slippery_floor"):
		serve_lock = float(DB.powerups.get("slippery_floor", {}).get("serve_delay", 0.45))
	info["spot"] = spot
	info["k"] = k
	info["combo"] = combo
	info["mult"] = combo_mult()
	_emit("served_item", info)
	for e in c["order"]:
		if not bool(e["done"]):
			return
	_complete(spot)


func price_of(recipe_id: String) -> float:
	var base := float(DB.recipes.get(recipe_id, {}).get("price", 0))
	return base * float(mods.get("price_mult", {}).get(recipe_id, 1.0))


func _complete(spot: int) -> void:
	var c: Dictionary = customers[spot]
	var t: Dictionary = DB.customer_types.get(str(c["type"]), {})
	var hearts := hearts_of(c)
	var full := int(bal.get("hearts", 5))
	var pay := 0.0
	for e in c["order"]:
		pay += price_of(str(e["recipe"]))
	pay *= float(t.get("pay_mult", 1.0))
	var interior := float(mods.get("tip_mult", bal.get("interior_tip_bonus", 1.0)))
	var tip := float(bal.get("tip_base", 2.0)) * hearts * interior * float(t.get("tip_mult", 1.0))
	var mult := combo_mult()
	var total := int(round((pay + tip) * mult))
	coins += total
	served += 1
	var bonus := 0
	if hearts >= full:
		perfect_count += 1
		perfect_streak += 1
		if perfect_streak % int(bal.get("perfect_service_streak", 10)) == 0:
			bonus = int(bal.get("perfect_service_bonus", 50))
			coins += bonus
			perfect_bonus_total += bonus
	else:
		perfect_streak = 0
	var critic := false
	if t.has("perfect_bonus_stars") and hearts >= full and int(c["refused"]) == 0:
		critic_stars += int(t["perfect_bonus_stars"])
		critic = true
	c["state"] = "leave_happy"
	c["timer"] = float(bal.get("leave_time", 0.9))
	_emit("order_complete", {"spot": spot, "coins": total, "tip": int(round(tip)), "mult": mult,
		"hearts": hearts, "perfect_bonus": bonus, "critic": critic, "items": c["order"].size(), "type": str(c["type"])})


func _customer_lost(spot: int) -> void:
	var c: Dictionary = customers[spot]
	c["state"] = "leave_angry"
	c["timer"] = float(bal.get("leave_time", 0.9))
	lost += 1
	combo = 0
	perfect_streak = 0
	_emit("customer_lost", {"spot": spot})


func _emit(kind: String, data: Dictionary) -> void:
	data["kind"] = kind
	events.append(data)
	if net_out:
		match kind:
			"order_complete":
				outbox.append({"t": "order", "c": int(data["coins"]), "n": int(data["items"]), "pb": int(data["perfect_bonus"]), "ti": snappedf(time, 0.01)})
			"customer_lost":
				outbox.append({"t": "lost", "ti": snappedf(time, 0.01)})
			"trashed":
				if int(data.get("cost", 0)) > 0:
					outbox.append({"t": "trash", "c": int(data["cost"]), "ti": snappedf(time, 0.01)})
	var tut: Array = level.get("tutorial", [])
	if tutorial_step >= tut.size():
		return
	var until := str(tut[tutorial_step].get("until", ""))
	var key := kind
	if data.has("item"):
		key = kind + ":" + str(data["item"])
	if until == kind or until == key:
		tutorial_step += 1
		events.append({"kind": "tutorial_next", "step": tutorial_step})


# =====================================================================
# Snapshots: a compact copy of what the view needs (online mini view).
# =====================================================================

func to_snapshot() -> Dictionary:
	var cs: Array = []
	for c in customers:
		if c == null:
			cs.append(null)
		else:
			var done: Array = []
			var rec: Array = []
			for e in c["order"]:
				rec.append(str(e["recipe"]))
				done.append(1 if bool(e["done"]) else 0)
			cs.append({"u": c["uid"], "ty": c["type"], "o": rec, "d": done, "p": snappedf(float(c["patience"]), 0.1),
				"m": snappedf(float(c["max"]), 0.1), "s": c["state"], "t": snappedf(float(c["timer"]), 0.05), "l": c["look"]})
	var pl: Array = []
	for p in plates:
		pl.append(null if p == null else {"b": p["base"], "c": p["comp"].keys()})
	var ck: Dictionary = {}
	for a in cookers:
		var arr: Array = []
		for v in cookers[a]:
			arr.append(snappedf(float(v), 0.05))
		ck[a] = arr
	var dp: Dictionary = {}
	for a in dispensers:
		var arr: Array = []
		for v in dispensers[a]:
			arr.append(snappedf(float(v), 0.05))
		dp[a] = arr
	return {"co": coins, "cb": combo, "mc": max_combo, "lo": lost, "bu": burnt, "sv": served, "si": served_items,
		"ti": snappedf(time, 0.05), "cu": cs, "pl": pl, "ck": ck, "dp": dp, "ho": holders.duplicate(),
		"ef": effects.keys(), "fz": frozen_item, "fi": finished}


func apply_snapshot(s: Dictionary) -> void:
	coins = int(s.get("co", 0))
	combo = int(s.get("cb", 0))
	max_combo = int(s.get("mc", 0))
	lost = int(s.get("lo", 0))
	burnt = int(s.get("bu", 0))
	served = int(s.get("sv", 0))
	served_items = int(s.get("si", 0))
	time = float(s.get("ti", time))
	var cs: Array = s.get("cu", [])
	for i in customers.size():
		var c = cs[i] if i < cs.size() else null
		if typeof(c) != TYPE_DICTIONARY:
			customers[i] = null
			continue
		var order: Array = []
		var rec: Array = c.get("o", [])
		var done: Array = c.get("d", [])
		for k in mini(rec.size(), 4):
			if DB.recipes.has(str(rec[k])):
				order.append({"recipe": str(rec[k]), "done": k < done.size() and int(done[k]) == 1})
		var look: Dictionary = c.get("l", {}) if typeof(c.get("l")) == TYPE_DICTIONARY else {}
		customers[i] = {"uid": int(c.get("u", 0)), "type": str(c.get("ty", "normal")), "order": order,
			"patience": float(c.get("p", 0)), "max": maxf(1.0, float(c.get("m", 1))), "state": str(c.get("s", "wait")),
			"timer": float(c.get("t", 0)), "refused": 0, "look": look}
	var pl: Array = s.get("pl", [])
	for i in plates.size():
		var p = pl[i] if i < pl.size() else null
		if typeof(p) != TYPE_DICTIONARY:
			plates[i] = null
			continue
		var comp: Dictionary = {}
		for x in p.get("c", []):
			comp[str(x)] = true
		plates[i] = {"base": str(p.get("b", "")), "comp": comp}
	var ck: Dictionary = s.get("ck", {})
	for a in cookers:
		var arr: Array = ck.get(a, [])
		for i in cookers[a].size():
			cookers[a][i] = float(arr[i]) if i < arr.size() else -1.0
	var dp: Dictionary = s.get("dp", {})
	for a in dispensers:
		var arr: Array = dp.get(a, [])
		for i in dispensers[a].size():
			dispensers[a][i] = float(arr[i]) if i < arr.size() else -1.0
	var ho: Dictionary = s.get("ho", {})
	for h in holders:
		holders[h] = int(ho.get(h, 0))
	effects.clear()
	for e in s.get("ef", []):
		effects[str(e)] = 1.0
	frozen_item = str(s.get("fz", ""))
	finished = bool(s.get("fi", false))
