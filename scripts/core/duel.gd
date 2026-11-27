class_name Duel
extends RefCounted
## Two kitchens, same seed, one clock. Handles the duel timer, scoring,
## the power-up meter and cooldown, sabotage limits, bots and replays.
## Player 0 is always "you" on this device; player 1 is a bot, a second local
## player, a remote player (driven by snapshots) or a replay.

const STEP := 1.0 / 60.0

var rest_id: String
var mode_id: String
var mode: Dictionary
var duration := 90.0
var target := 0
var seed_v := 1
var level: Dictionary
var players: Array = []
var names: Array = ["", ""]
var kinds: Array = ["human", "bot"]     # human | bot | remote | replay
var bots: Array = [null, null]
var loadouts: Array = [[], []]
var meter: Array = [0.0, 0.0]
var charges: Array = [0, 0]
var cooldown: Array = [0.0, 0.0]
var sabotage_taken: Array = [0.0, 0.0]
var forfeited := -1
var time := 0.0
var finished := false
var result: Dictionary = {}
var events: Array = []
var mods: Array = [{}, {}]
var on_sabotage_out: Callable = Callable()   # online: forward our sabotage to the server
var _last_items: Array = [0, 0]
var _acc := 0.0
var _replay_logs: Array = [[], []]
var _replay_ptr: Array = [0, 0]
var _bot_power_t: Array = [2.0, 2.0]
var _emote_rng := RandomNumberGenerator.new()


static func arena_level(rid: String, seed_value: int) -> Dictionary:
	var rest: Dictionary = DB.restaurants.get(rid, {})
	var arena: Dictionary = rest.get("duel", {})
	return {
		"id": 0, "name": rest.get("name", {}), "seed": seed_value, "customers": 0, "time_limit": 0,
		"recipes": arena.get("recipes", []), "max_items": int(arena.get("max_items", 3)),
		"customer_types": arena.get("customer_types", {"normal": 1}),
		"spawn_interval": arena.get("spawn_interval", [3.0, 5.5]), "goals": {}, "tutorial": [],
		"patience_mult": float(arena.get("patience_mult", 1.0)),
	}


func _init(rid: String, mode_key: String, seed_value: int, player_names: Array, player_kinds: Array,
		player_loadouts: Array, bot_ids: Array = ["", ""], player_mods: Array = [{}, {}]) -> void:
	rest_id = rid
	mode_id = mode_key
	mode = DB.duel.get("modes", {}).get(mode_key, {"duration": 90})
	duration = float(mode.get("duration", 90))
	target = int(mode.get("target", 0))
	seed_v = seed_value
	names = player_names.duplicate()
	kinds = player_kinds.duplicate()
	loadouts = player_loadouts.duplicate(true)
	mods = player_mods.duplicate(true)
	level = arena_level(rid, seed_value)
	_emote_rng.seed = seed_value + 99
	for i in 2:
		var gs := GameState.new(rid, level, mods[i])
		players.append(gs)
		if str(kinds[i]) == "bot" and DB.bots.has(str(bot_ids[i])):
			bots[i] = Bot.new(gs, DB.bots[str(bot_ids[i])], seed_value + 31 * (i + 1))


## Replay: rebuild both kitchens and feed them their recorded actions.
static func from_replay(data: Dictionary) -> Duel:
	var d := Duel.new(str(data["rest"]), str(data["mode"]), int(data["seed"]), data["names"], ["replay", "replay"],
		data.get("loadouts", [[], []]), ["", ""], data.get("mods", [{}, {}]))
	d._replay_logs = data.get("logs", [[], []])
	for gs in d.players:
		gs.recording = false
	return d


func to_replay() -> Dictionary:
	return {
		"version": 1, "rest": rest_id, "mode": mode_id, "seed": seed_v, "names": names, "loadouts": loadouts,
		"mods": mods, "logs": [players[0].action_log, players[1].action_log], "result": result,
		"date": Time.get_datetime_string_from_system(false, true),
	}


func time_left() -> float:
	return maxf(0.0, duration - time)


func score(i: int) -> int:
	return players[i].duel_score()


func advance(dt: float) -> void:
	_acc += minf(dt, 0.25)
	while _acc >= STEP and not finished:
		_acc -= STEP
		_step()


func _step() -> void:
	for i in 2:
		var gs: GameState = players[i]
		if str(kinds[i]) == "remote":
			continue
		if str(kinds[i]) == "replay":
			var log_i: Array = _replay_logs[i]
			while int(_replay_ptr[i]) < log_i.size() and int(log_i[_replay_ptr[i]][0]) <= gs.steps:
				var entry: Array = log_i[_replay_ptr[i]]
				gs.apply_logged(str(entry[1]), entry[2])
				_replay_ptr[i] = int(_replay_ptr[i]) + 1
		gs.tick(STEP)
	time += STEP
	for i in 2:
		if bots[i] != null:
			bots[i].tick(STEP)
			_bot_powerups(i)
		cooldown[i] = maxf(0.0, float(cooldown[i]) - STEP)
		_update_meter(i)
	_check_end()


func _update_meter(i: int) -> void:
	var gs: GameState = players[i]
	var delta := gs.served_items - int(_last_items[i])
	if delta <= 0:
		return
	_last_items[i] = gs.served_items
	var m: Dictionary = DB.duel.get("meter", {})
	var max_c := int(m.get("max_charges", 3))
	meter[i] = float(meter[i]) + delta * float(m.get("per_item", 14)) + delta * gs.combo * float(m.get("per_combo", 3))
	while float(meter[i]) >= 100.0 and int(charges[i]) < max_c:
		meter[i] = float(meter[i]) - 100.0
		charges[i] = int(charges[i]) + 1
		events.append({"kind": "charge", "by": i})
	if int(charges[i]) >= max_c:
		meter[i] = minf(float(meter[i]), 100.0)


func can_use(i: int, slot: int) -> bool:
	return not finished and int(charges[i]) > 0 and float(cooldown[i]) <= 0.0 and slot >= 0 and slot < loadouts[i].size()


## Fire the power-up in `slot` for player i. Returns false if not allowed.
func use_powerup(i: int, slot: int) -> bool:
	if not can_use(i, slot):
		return false
	var pid := str(loadouts[i][slot])
	var p: Dictionary = DB.powerups.get(pid, {})
	var foe := 1 - i
	charges[i] = int(charges[i]) - 1
	cooldown[i] = float(DB.duel.get("cooldown", 8.0))
	if str(p.get("kind", "")) == "defense":
		players[i].use_defense(pid)
		events.append({"kind": "powerup", "by": i, "pid": pid, "blocked": false})
		return true
	var weight := float(p.get("weight_seconds", p.get("duration", 4.0)))
	var cap := float(DB.duel.get("max_sabotage_share", 0.25)) * duration
	if float(sabotage_taken[foe]) + weight > cap:
		charges[i] = int(charges[i]) + 1
		cooldown[i] = 0.0
		events.append({"kind": "sabotage_cap", "by": i, "pid": pid})
		return false
	sabotage_taken[foe] = float(sabotage_taken[foe]) + weight
	var blocked := false
	if str(kinds[foe]) == "remote":
		if on_sabotage_out.is_valid():
			on_sabotage_out.call(pid)
	else:
		blocked = not players[foe].receive_sabotage(pid)
	events.append({"kind": "powerup", "by": i, "pid": pid, "blocked": blocked})
	return true


## A remote player used a sabotage on us.
func incoming_sabotage(pid: String) -> bool:
	if finished:
		return false
	var blocked: bool = not players[0].receive_sabotage(pid)
	events.append({"kind": "powerup", "by": 1, "pid": pid, "blocked": blocked})
	return not blocked


func emote(i: int, id: String) -> void:
	events.append({"kind": "emote", "by": i, "id": id})


func forfeit(i: int) -> void:
	if finished:
		return
	forfeited = i
	_finish("forfeit")


func _bot_powerups(i: int) -> void:
	_bot_power_t[i] = float(_bot_power_t[i]) - STEP
	if float(_bot_power_t[i]) > 0.0:
		return
	_bot_power_t[i] = 1.0
	var slot: int = bots[i].choose_powerup(loadouts[i], can_use(i, 0), players[i], players[1 - i])
	if slot >= 0:
		use_powerup(i, slot)
	if _emote_rng.randf() < 0.02:
		emote(i, str(["yum", "oops", "hot"][_emote_rng.randi_range(0, 2)]))


func _check_end() -> void:
	if finished:
		return
	if time >= duration:
		_finish("time")
	elif target > 0 and (score(0) >= target or score(1) >= target):
		_finish("target")
	elif str(kinds[1]) == "remote" and players[1].finished and not players[0].finished and target > 0:
		_finish("target")


func _finish(reason: String) -> void:
	if finished:
		return
	finished = true
	for gs in players:
		if not gs.finished:
			gs.force_finish()
	var s := [score(0), score(1)]
	var winner := -1
	if forfeited >= 0:
		winner = 1 - forfeited
	elif s[0] != s[1]:
		winner = 0 if s[0] > s[1] else 1
	elif players[0].lost != players[1].lost:
		winner = 0 if players[0].lost < players[1].lost else 1
	elif players[0].max_combo != players[1].max_combo:
		winner = 0 if players[0].max_combo > players[1].max_combo else 1
	for i in 2:
		if bots[i] != null and _emote_rng.randf() < 0.7:
			emote(i, "gg")
	result = {
		"winner": winner, "reason": reason, "scores": s, "names": names,
		"stats": [players[0].evaluate(), players[1].evaluate()], "mode": mode_id, "rest": rest_id,
	}
	events.append({"kind": "duel_end", "result": result})


func drain_events() -> Array:
	var out := events
	events = []
	return out
