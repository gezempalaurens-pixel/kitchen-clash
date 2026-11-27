extends Node
## Kitchen Clash duel server (headless Godot).
##   godot --headless res://server/server.tscn -- --port 9080
##
## - Matchmaking: casual + ranked queues; rating window widens while you wait.
##   After 10 s without a match the client is told so (it then plays a bot,
##   clearly labelled, without rating change).
## - Friend rooms with a short code.
## - Authoritative score: clients send events (order, lost, trash); the server
##   checks timing and plausibility, keeps the tally, runs the clock and
##   decides the winner. Implausible events are dropped and the match flagged.
## - Elo rating (start 1000, K 32), leagues, 4-week seasons with a soft reset.
## - Reconnect within 15 s, otherwise the match is lost.
## - Friends, clubs (max 30, weekly goal) and leaderboards.

const SAVE := "user://kc_server.json"
const RECONNECT := 15.0
const NO_MATCH_AFTER := 10.0

var tcp := TCPServer.new()
var peers: Dictionary = {}      # key -> {"ws", "id", "name", ...}
var by_player: Dictionary = {}  # player id -> key
var db: Dictionary = {"players": {}, "clubs": {}, "season": -1}
var queues: Dictionary = {"casual": [], "ranked": []}
var rooms: Dictionary = {}
var matches: Dictionary = {}
var _next_key := 1
var _save_t := 0.0
var max_order_value := 0
var port := 9080
var clock := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--port" and i + 1 < args.size():
			port = int(args[i + 1])
	_load()
	_check_season()
	var top := 0.0
	for rid in DB.recipes:
		top = maxf(top, float(DB.recipes[rid].get("price", 0)))
	# 4 items x best price x 3 (boss pay) + max tip, x 2 combo, + perfect bonus, + 50% for upgrades
	max_order_value = int((top * 4.0 * 3.0 + 40.0) * 2.0 * 1.5) + 60
	var err := tcp.listen(port)
	print("Kitchen Clash server listening on port %d (err=%d)" % [port, err])


func _load() -> void:
	if FileAccess.file_exists(SAVE):
		var parsed = JSON.parse_string(FileAccess.open(SAVE, FileAccess.READ).get_as_text())
		if typeof(parsed) == TYPE_DICTIONARY:
			db = parsed
	for k in ["players", "clubs"]:
		if not db.has(k):
			db[k] = {}


func _save() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(db))


func _season_now() -> int:
	var start := Time.get_unix_time_from_datetime_string("2026-01-01T00:00:00")
	return maxi(0, int((Time.get_unix_time_from_system() - start) / 86400.0) / int(DB.duel.get("elo", {}).get("season_days", 28)))


func _check_season() -> void:
	var s := _season_now()
	if int(db.get("season", -1)) != s:
		for pid in db["players"]:
			var p: Dictionary = db["players"][pid]
			p["rating"] = 1000 + int((int(p.get("rating", 1000)) - 1000) / 2.0)
		db["season"] = s
		_save()


func _week() -> String:
	var d := Time.get_date_dict_from_system()
	return "%d-%d" % [int(d["year"]), int(Time.get_unix_time_from_system() / 604800.0)]


# =====================================================================
# Networking
# =====================================================================

func _process(delta: float) -> void:
	clock += delta
	while tcp.is_connection_available():
		var conn := tcp.take_connection()
		var ws := WebSocketPeer.new()
		ws.accept_stream(conn)
		peers[_next_key] = {"ws": ws, "id": "", "name": "?", "match": "", "last": clock}
		_next_key += 1
	for key in peers.keys():
		var p: Dictionary = peers[key]
		var ws: WebSocketPeer = p["ws"]
		ws.poll()
		var st := ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			while ws.get_available_packet_count() > 0:
				var msg = JSON.parse_string(ws.get_packet().get_string_from_utf8())
				if typeof(msg) == TYPE_DICTIONARY:
					_on_msg(key, msg)
		elif st == WebSocketPeer.STATE_CLOSED:
			_on_close(key)
	_tick_queues()
	_tick_matches()
	_save_t += delta
	if _save_t > 10.0:
		_save_t = 0.0
		_save()


func _send(key: int, msg: Dictionary) -> void:
	if not peers.has(key):
		return
	var ws: WebSocketPeer = peers[key]["ws"]
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(msg))


func _on_close(key: int) -> void:
	var p: Dictionary = peers[key]
	for q in queues:
		queues[q] = queues[q].filter(func(e: Dictionary) -> bool: return int(e["key"]) != key)
	for code in rooms.keys():
		if int(rooms[code]["key"]) == key:
			rooms.erase(code)
	var mid := str(p.get("match", ""))
	if matches.has(mid):
		var m: Dictionary = matches[mid]
		var idx: int = m["keys"].find(key)
		if idx >= 0 and not bool(m["finished"]):
			m["gone_at"][idx] = clock
			_send(int(m["keys"][1 - idx]), {"t": "opp_left", "window": RECONNECT})
	if str(p.get("id", "")) != "" and by_player.get(str(p["id"]), -1) == key:
		by_player.erase(str(p["id"]))
	peers.erase(key)


func _player(pid: String) -> Dictionary:
	if not db["players"].has(pid):
		db["players"][pid] = {"name": "?", "rating": int(DB.duel.get("elo", {}).get("start", 1000)), "wins": 0, "losses": 0,
			"draws": 0, "country": "", "club": "", "friends": [], "week": "", "week_wins": 0}
	return db["players"][pid]


func _on_msg(key: int, m: Dictionary) -> void:
	var p: Dictionary = peers[key]
	p["last"] = clock
	var t := str(m.get("t", ""))
	if t != "hello" and str(p.get("id", "")) == "":
		_send(key, {"t": "error", "msg": "hello first"})
		return
	match t:
		"hello":
			_hello(key, m)
		"queue":
			var q := str(m.get("queue", "casual"))
			if not queues.has(q):
				q = "casual"
			for qq in queues:
				queues[qq] = queues[qq].filter(func(e: Dictionary) -> bool: return int(e["key"]) != key)
			queues[q].append({"key": key, "since": clock, "mode": str(m.get("mode", "quick")), "loadout": _clean_loadout(m.get("loadout", [])), "rating": int(_player(str(p["id"]))["rating"])})
			_send(key, {"t": "queued", "queue": q})
		"cancel":
			for qq in queues:
				queues[qq] = queues[qq].filter(func(e: Dictionary) -> bool: return int(e["key"]) != key)
			for code in rooms.keys():
				if int(rooms[code]["key"]) == key:
					rooms.erase(code)
		"room_create":
			var code := _room_code()
			rooms[code] = {"key": key, "mode": str(m.get("mode", "quick")), "rest": str(m.get("rest", "burger_shack")), "loadout": _clean_loadout(m.get("loadout", []))}
			_send(key, {"t": "room", "code": code})
		"room_join":
			var code := str(m.get("code", "")).to_lower()
			if not rooms.has(code) or int(rooms[code]["key"]) == key:
				_send(key, {"t": "error", "msg": "room not found"})
				return
			var r: Dictionary = rooms[code]
			rooms.erase(code)
			_start_match([int(r["key"]), key], [r["loadout"], _clean_loadout(m.get("loadout", []))], str(r["mode"]), str(r["rest"]), false)
		"snap":
			var m2 := _match_of(key)
			if not m2.is_empty():
				_send(_opp_key(m2, key), {"t": "opp_snap", "s": m.get("s", {})})
		"ev":
			_on_event(key, m.get("e", {}))
		"powerup":
			_on_powerup(key, str(m.get("pid", "")))
		"rematch":
			var m3 := _match_of(key)
			if not m3.is_empty() and bool(m3["finished"]):
				m3["rematch"][m3["keys"].find(key)] = true
				if bool(m3["rematch"][0]) and bool(m3["rematch"][1]):
					_start_match(m3["keys"].duplicate(), m3["loadouts"].duplicate(), str(m3["mode"]), str(m3["rest"]), bool(m3["ranked"]), true)
		"leave":
			var m4 := _match_of(key)
			if not m4.is_empty() and not bool(m4["finished"]):
				_finish(m4, "forfeit", m4["keys"].find(key))
			p["match"] = ""
		"friend_add":
			var me := _player(str(p["id"]))
			var code := str(m.get("code", "")).substr(0, 8)
			if code != "" and not me["friends"].has(code):
				me["friends"].append(code)
		"friends":
			_send(key, {"t": "friends", "list": _friends_list(m.get("codes", []))})
		"club_join":
			_club_join(key, str(m.get("club", "")).strip_edges().substr(0, 20))
		"club_leave":
			_club_leave(str(p["id"]))
			_send(key, {"t": "club", "info": {}})
		"club_info":
			_send(key, {"t": "club", "info": _club_info(str(_player(str(p["id"])).get("club", "")))})
		"leaderboard":
			_send(key, {"t": "leaderboard", "rows": _leaderboard(str(m.get("scope", "global")), m, str(p["id"]))})


func _hello(key: int, m: Dictionary) -> void:
	var pid := str(m.get("id", "")).substr(0, 32)
	if pid.length() < 8:
		_send(key, {"t": "error", "msg": "bad id"})
		return
	var p: Dictionary = peers[key]
	p["id"] = pid
	p["name"] = str(m.get("name", "Chef")).substr(0, 16)
	p["avatar"] = m.get("avatar", {}) if typeof(m.get("avatar")) == TYPE_DICTIONARY else {}
	var rec := _player(pid)
	rec["name"] = p["name"]
	rec["country"] = str(m.get("country", "")).substr(0, 5)
	by_player[pid] = key
	# reconnect into a running match
	var rejoin := str(m.get("rejoin", ""))
	if matches.has(rejoin):
		var mt: Dictionary = matches[rejoin]
		var idx: int = mt["ids"].find(pid)
		if idx >= 0 and not bool(mt["finished"]):
			mt["keys"][idx] = key
			mt["gone_at"][idx] = -1.0
			p["match"] = rejoin
			_send(int(mt["keys"][1 - idx]), {"t": "opp_back"})
	_send(key, {"t": "welcome", "rating": int(rec["rating"]), "league": _league_id(int(rec["rating"])), "season": int(db["season"]), "club": str(rec.get("club", ""))})


func _clean_loadout(lo) -> Array:
	var out: Array = []
	if typeof(lo) != TYPE_ARRAY:
		return out
	for x in lo:
		if DB.powerups.has(str(x)) and not out.has(str(x)) and out.size() < int(DB.duel.get("loadout_size", 3)):
			out.append(str(x))
	return out


func _room_code() -> String:
	var chars := "abcdefghjkmnpqrstuvwxyz23456789"
	var code := ""
	while code == "" or rooms.has(code):
		code = ""
		for i in 5:
			code += chars[randi() % chars.length()]
	return code


# =====================================================================
# Matchmaking + matches
# =====================================================================

func _tick_queues() -> void:
	for q in queues:
		var list: Array = queues[q]
		var used: Array = []
		for i in list.size():
			if used.has(i):
				continue
			var a: Dictionary = list[i]
			for j in range(i + 1, list.size()):
				if used.has(j):
					continue
				var b: Dictionary = list[j]
				var wait := clock - minf(float(a["since"]), float(b["since"]))
				var window := 100.0 + 25.0 * wait
				if str(a["mode"]) == str(b["mode"]) and absf(float(a["rating"]) - float(b["rating"])) <= window:
					used.append(i)
					used.append(j)
					var rests: Array = DB.restaurants.keys()
					_start_match([int(a["key"]), int(b["key"])], [a["loadout"], b["loadout"]], str(a["mode"]), str(rests[randi() % rests.size()]), q == "ranked")
					break
		var keep: Array = []
		for i in list.size():
			if used.has(i):
				continue
			if clock - float(list[i]["since"]) > NO_MATCH_AFTER:
				_send(int(list[i]["key"]), {"t": "no_opponent"})
			else:
				keep.append(list[i])
		queues[q] = keep


func _start_match(keys: Array, loadouts: Array, mode: String, rest: String, ranked: bool, rematch: bool = false) -> void:
	var mid := "m%d_%d" % [Time.get_ticks_msec(), randi() % 1000]
	var md: Dictionary = DB.duel.get("modes", {}).get(mode, {"duration": 90})
	var ids: Array = [str(peers[keys[0]]["id"]), str(peers[keys[1]]["id"])]
	var m := {
		"id": mid, "keys": keys, "ids": ids, "loadouts": loadouts, "mode": mode, "rest": rest, "ranked": ranked,
		"seed": randi() % 100000, "duration": float(md.get("duration", 90)), "target": int(md.get("target", 0)),
		"start": clock + 3.0, "coins": [0, 0], "lost": [0, 0], "trash": [0, 0], "last_order": [-10.0, -10.0],
		"last_power": [-100.0, -100.0], "flags": [0, 0], "finished": false, "gone_at": [-1.0, -1.0], "rematch": [false, false],
	}
	matches[mid] = m
	for i in 2:
		var me: Dictionary = peers[keys[i]]
		var opp: Dictionary = peers[keys[1 - i]]
		me["match"] = mid
		var orec := _player(str(opp["id"]))
		var games := int(orec["wins"]) + int(orec["losses"]) + int(orec["draws"])
		var info := {"t": "rematch_start" if rematch else "match", "match_id": mid, "seed": m["seed"], "rest": rest, "mode": mode,
			"ranked": ranked, "you": i, "opp": {"name": opp["name"], "rating": int(orec["rating"]), "avatar": opp.get("avatar", {}),
			"winrate": 0 if games == 0 else int(100.0 * int(orec["wins"]) / games), "loadout": loadouts[1 - i]}}
		_send(int(keys[i]), info)


func _match_of(key: int) -> Dictionary:
	var mid := str(peers.get(key, {}).get("match", ""))
	return matches.get(mid, {})


func _opp_key(m: Dictionary, key: int) -> int:
	return int(m["keys"][1 - m["keys"].find(key)])


func _elapsed(m: Dictionary) -> float:
	return clock - float(m["start"])


func _score(m: Dictionary, i: int) -> int:
	return int(m["coins"][i]) - int(m["trash"][i]) - int(m["lost"][i]) * int(DB.duel.get("lost_penalty", 30))


## Score events from a client, validated before they count.
func _on_event(key: int, e) -> void:
	var m := _match_of(key)
	if m.is_empty() or typeof(e) != TYPE_DICTIONARY:
		return
	var i: int = m["keys"].find(key)
	var opp := _opp_key(m, key)
	match str(e.get("t", "")):
		"order":
			var c := int(e.get("c", 0))
			var ti := float(e.get("ti", 0))
			if bool(m["finished"]):
				return
			if c < 0 or c > max_order_value or ti - float(m["last_order"][i]) < 0.15 or ti > _elapsed(m) + 3.0:
				m["flags"][i] = int(m["flags"][i]) + 1
				return
			m["last_order"][i] = ti
			m["coins"][i] = int(m["coins"][i]) + c
		"lost":
			if not bool(m["finished"]):
				m["lost"][i] = int(m["lost"][i]) + 1
		"trash":
			if not bool(m["finished"]):
				m["trash"][i] = int(m["trash"][i]) + clampi(int(e.get("c", 0)), 0, 10)
		"emote":
			if DB.duel.get("emotes", []).has(str(e.get("id", ""))):
				_send(opp, {"t": "opp_emote", "id": str(e["id"])})
		"defense":
			_send(opp, {"t": "opp_defense", "pid": str(e.get("pid", ""))})
		"forfeit":
			if not bool(m["finished"]):
				_finish(m, "forfeit", i)
		"end":
			pass


func _on_powerup(key: int, pid: String) -> void:
	var m := _match_of(key)
	if m.is_empty() or bool(m["finished"]):
		return
	var i: int = m["keys"].find(key)
	if not m["loadouts"][i].has(pid) or clock - float(m["last_power"][i]) < float(DB.duel.get("cooldown", 8.0)) - 0.5:
		m["flags"][i] = int(m["flags"][i]) + 1
		return
	m["last_power"][i] = clock
	_send(_opp_key(m, key), {"t": "opp_powerup", "pid": pid})


func _tick_matches() -> void:
	for mid in matches.keys():
		var m: Dictionary = matches[mid]
		if bool(m["finished"]):
			if clock - float(m.get("ended", clock)) > 120.0:
				matches.erase(mid)
			continue
		for i in 2:
			var gone := float(m["gone_at"][i])
			if gone >= 0.0 and clock - gone > RECONNECT:
				_finish(m, "forfeit", i)
				break
		if bool(m["finished"]):
			continue
		if _elapsed(m) >= float(m["duration"]) + 0.5:
			_finish(m, "time", -1)
		elif int(m["target"]) > 0 and (_score(m, 0) >= int(m["target"]) or _score(m, 1) >= int(m["target"])):
			_finish(m, "target", -1)


func _finish(m: Dictionary, reason: String, loser: int) -> void:
	m["finished"] = true
	m["ended"] = clock
	var s := [_score(m, 0), _score(m, 1)]
	var winner := -1
	if loser >= 0:
		winner = 1 - loser
	elif s[0] != s[1]:
		winner = 0 if s[0] > s[1] else 1
	elif int(m["lost"][0]) != int(m["lost"][1]):
		winner = 0 if int(m["lost"][0]) < int(m["lost"][1]) else 1
	var recs := [_player(str(m["ids"][0])), _player(str(m["ids"][1]))]
	var deltas := [0, 0]
	if bool(m["ranked"]):
		var k := float(DB.duel.get("elo", {}).get("k", 32))
		var ra := float(recs[0]["rating"])
		var rb := float(recs[1]["rating"])
		var ea := 1.0 / (1.0 + pow(10.0, (rb - ra) / 400.0))
		var sa := 0.5 if winner == -1 else (1.0 if winner == 0 else 0.0)
		deltas[0] = int(round(k * (sa - ea)))
		deltas[1] = -deltas[0]
		for i in 2:
			recs[i]["rating"] = maxi(0, int(recs[i]["rating"]) + deltas[i])
	for i in 2:
		var r: Dictionary = recs[i]
		if winner == -1:
			r["draws"] = int(r["draws"]) + 1
		elif winner == i:
			r["wins"] = int(r["wins"]) + 1
			_club_win(str(m["ids"][i]))
		else:
			r["losses"] = int(r["losses"]) + 1
	for i in 2:
		var key := int(m["keys"][i])
		_send(key, {"t": "end_now", "reason": reason if not (reason == "forfeit" and loser == i) else "forfeit_self"})
		_send(key, {"t": "result", "winner": winner, "you": i, "scores": s, "reason": reason, "delta": deltas[i],
			"rating": int(recs[i]["rating"]), "league": _league_id(int(recs[i]["rating"])), "flagged": int(m["flags"][i]) > 0,
			"ranked": bool(m["ranked"])})
	_save()


# =====================================================================
# Social
# =====================================================================

func _league_id(rating: int) -> String:
	var best := ""
	for l in DB.duel.get("leagues", []):
		if rating >= int(l.get("min", 0)):
			best = str(l["id"])
	return best


func _friends_list(codes) -> Array:
	var out: Array = []
	if typeof(codes) != TYPE_ARRAY:
		return out
	for c in codes:
		var code := str(c).substr(0, 8)
		for pid in db["players"]:
			if str(pid).begins_with(code):
				var r: Dictionary = db["players"][pid]
				out.append({"code": code, "name": r["name"], "rating": r["rating"], "online": by_player.has(pid)})
				break
	return out


func _club_join(key: int, name: String) -> void:
	if name == "":
		return
	var pid := str(peers[key]["id"])
	_club_leave(pid)
	if not db["clubs"].has(name):
		db["clubs"][name] = {"members": [], "week": _week(), "goal": 50}
	var c: Dictionary = db["clubs"][name]
	if c["members"].size() >= 30:
		_send(key, {"t": "error", "msg": "club full"})
		return
	c["members"].append(pid)
	_player(pid)["club"] = name
	_send(key, {"t": "club", "info": _club_info(name)})


func _club_leave(pid: String) -> void:
	var rec := _player(pid)
	var name := str(rec.get("club", ""))
	if db["clubs"].has(name):
		db["clubs"][name]["members"].erase(pid)
	rec["club"] = ""


func _club_win(pid: String) -> void:
	var rec := _player(pid)
	if str(rec.get("week", "")) != _week():
		rec["week"] = _week()
		rec["week_wins"] = 0
	rec["week_wins"] = int(rec["week_wins"]) + 1


func _club_info(name: String) -> Dictionary:
	if not db["clubs"].has(name):
		return {}
	var c: Dictionary = db["clubs"][name]
	var members: Array = []
	var total := 0
	for pid in c["members"]:
		var r := _player(str(pid))
		var ww := int(r.get("week_wins", 0)) if str(r.get("week", "")) == _week() else 0
		total += ww
		members.append({"name": r["name"], "rating": r["rating"], "week_wins": ww})
	members.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["week_wins"]) > int(b["week_wins"]))
	return {"name": name, "members": members, "week_wins": total, "goal": int(c.get("goal", 50))}


func _leaderboard(scope: String, m: Dictionary, me: String) -> Array:
	var rows: Array = []
	var friends: Array = []
	for c in m.get("codes", []):
		friends.append(str(c).substr(0, 8))
	for pid in db["players"]:
		var r: Dictionary = db["players"][pid]
		match scope:
			"country":
				if str(r.get("country", "")) != str(m.get("country", "")):
					continue
			"friends":
				if not friends.has(str(pid).substr(0, 8)) and pid != me:
					continue
			"club":
				if str(r.get("club", "")) == "" or str(r.get("club", "")) != str(m.get("club", "")):
					continue
		rows.append({"id": str(pid).substr(0, 8), "name": r["name"], "rating": int(r["rating"])})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["rating"]) > int(b["rating"]))
	return rows.slice(0, 50)
