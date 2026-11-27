extends Node
## Autoload "Net": WebSocket client for online duels, friends, clubs and
## leaderboards. Messages are small JSON objects {"t": type, ...}.
##
## Netcode: each client simulates its own kitchen locally (instant input).
## Only events are sent (orders, lost customers, burnt food, power-ups,
## emotes) plus a small snapshot a few times per second for the rival's live
## mini view. The server keeps the authoritative score from those events,
## checks their timing and plausibility, runs the clock and decides the result.

signal status_changed(text: String)
signal matched(info: Dictionary)
signal no_opponent
signal room_code(code: String)
signal result(info: Dictionary)

const RECONNECT_WINDOW := 15.0

var app = null
var ws: WebSocketPeer = null
var connected := false
var match_info: Dictionary = {}
var duel_screen = null
var friend_info: Dictionary = {}
var club_info: Dictionary = {}
var leaderboard: Array = []
var last_result: Dictionary = {}
var _state := WebSocketPeer.STATE_CLOSED
var _pending: Array = []
var _reconnect_t := -1.0
var _want_queue: Dictionary = {}


var link_room := ""   # room code from an invite link (?room=abcde)


func _ready() -> void:
	# Old builds pointed at a server address that does not exist; forget it.
	if str(Save.data["settings"].get("server", "")) in ["wss://kitchen-clash-server.onrender.com", "ws://127.0.0.1:9080"] and OS.has_feature("web"):
		Save.data["settings"]["server"] = ""
		Save.save_game()
	_read_web_link()


func url() -> String:
	var s := str(Save.data["settings"].get("server", ""))
	if s != "":
		return s
	var cfg: Dictionary = DB.load_json("res://data/net.json")
	if OS.has_feature("web") and str(cfg.get("web_default_server", "")) != "":
		return str(cfg["web_default_server"])
	return str(cfg.get("default_server", "ws://127.0.0.1:9080"))


## Web: read ?server=wss://...&room=abcde from the page address.
func _read_web_link() -> void:
	if not OS.has_feature("web"):
		return
	var q = JavaScriptBridge.eval("window.location.search", true)
	if typeof(q) != TYPE_STRING or q == "":
		return
	for part in str(q).trim_prefix("?").split("&"):
		var kv := part.split("=", true, 1)
		if kv.size() != 2:
			continue
		var v := kv[1].uri_decode().strip_edges()
		if kv[0] == "server" and (v.begins_with("wss://") or v.begins_with("ws://")):
			Save.data["settings"]["server"] = v
			Save.save_game()
		elif kv[0] == "room":
			link_room = v.to_lower().substr(0, 8)


## Invite link for a room, e.g. https://site/?room=abcde (server stays in the saved setting).
func invite_link(code: String) -> String:
	if not OS.has_feature("web"):
		return code.to_upper()
	var base = JavaScriptBridge.eval("window.location.origin + window.location.pathname", true)
	return "%s?server=%s&room=%s" % [str(base), url().uri_encode(), code]


func connect_to_server() -> void:
	if ws != null and (_state == WebSocketPeer.STATE_OPEN or _state == WebSocketPeer.STATE_CONNECTING):
		return
	ws = WebSocketPeer.new()
	var err := ws.connect_to_url(url())
	if err != OK:
		status_changed.emit(DB.text("net_fail"))
		ws = null
		return
	_state = WebSocketPeer.STATE_CONNECTING
	status_changed.emit(DB.text("net_connecting"))


func disconnect_from_server() -> void:
	if ws != null:
		ws.close()
	ws = null
	connected = false
	_state = WebSocketPeer.STATE_CLOSED


func _process(delta: float) -> void:
	if ws == null:
		if _reconnect_t >= 0.0:
			_reconnect_t += delta
			if fmod(_reconnect_t, 2.0) < delta:
				connect_to_server()
			if _reconnect_t > RECONNECT_WINDOW:
				_reconnect_t = -1.0
				status_changed.emit(DB.text("net_lost"))
		return
	ws.poll()
	var st := ws.get_ready_state()
	if st != _state:
		_state = st
		if st == WebSocketPeer.STATE_OPEN:
			connected = true
			_reconnect_t = -1.0
			_send_now({"t": "hello", "id": str(Save.data["player_id"]), "name": str(Save.data["name"]),
				"avatar": Save.data["avatar"], "country": OS.get_locale_language(), "club": str(Save.data.get("club", "")),
				"rejoin": str(match_info.get("match_id", "")), "version": 1})
			for m in _pending:
				_send_now(m)
			_pending.clear()
			status_changed.emit(DB.text("net_online"))
		elif st == WebSocketPeer.STATE_CLOSED:
			connected = false
			ws = null
			if not match_info.is_empty() and duel_screen != null:
				_reconnect_t = 0.0
				status_changed.emit(DB.text("net_reconnecting"))
			else:
				status_changed.emit(DB.text("net_offline"))
			return
	if st != WebSocketPeer.STATE_OPEN:
		return
	while ws.get_available_packet_count() > 0:
		var txt := ws.get_packet().get_string_from_utf8()
		var msg = JSON.parse_string(txt)
		if typeof(msg) == TYPE_DICTIONARY:
			_on_message(msg)


func _send_now(msg: Dictionary) -> void:
	if ws != null and _state == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(msg))


func send(msg: Dictionary) -> void:
	if connected:
		_send_now(msg)
	else:
		_pending.append(msg)
		connect_to_server()


func request(kind: String, payload: Dictionary) -> void:
	var m := payload.duplicate()
	m["t"] = kind
	send(m)


# ---- matchmaking ----------------------------------------------------------------

func queue(cfg: Dictionary) -> void:
	_want_queue = cfg
	match str(cfg.get("queue", "casual")):
		"friend":
			if str(cfg.get("code", "")) != "":
				send({"t": "room_join", "code": str(cfg["code"]), "loadout": cfg.get("loadout", [])})
			else:
				send({"t": "room_create", "mode": cfg.get("mode", "quick"), "rest": cfg.get("rest", "burger_shack"), "loadout": cfg.get("loadout", [])})
		_:
			send({"t": "queue", "queue": cfg.get("queue", "casual"), "mode": cfg.get("mode", "quick"), "loadout": cfg.get("loadout", [])})


func cancel_queue() -> void:
	send({"t": "cancel"})
	_want_queue = {}


func duel_started(screen) -> void:
	duel_screen = screen


func send_snapshot(snap: Dictionary, score: int) -> void:
	_send_now({"t": "snap", "s": snap, "score": score})
	if duel_screen != null:
		var gs: GameState = duel_screen.duel.players[0]
		for e in gs.outbox:
			_send_now({"t": "ev", "e": e})
		gs.outbox.clear()


func send_powerup(pid: String) -> void:
	_send_now({"t": "powerup", "pid": pid})


func send_event(e: Dictionary) -> void:
	_send_now({"t": "ev", "e": e})


func request_rematch() -> void:
	send({"t": "rematch"})


func leave_match() -> void:
	send({"t": "leave"})
	match_info = {}
	duel_screen = null


# ---- incoming ----------------------------------------------------------------------

func _on_message(m: Dictionary) -> void:
	match str(m.get("t", "")):
		"welcome":
			if m.has("rating"):
				Save.data["rating"] = int(m["rating"])
				Save.data["best_rating"] = maxi(int(Save.data.get("best_rating", 1000)), int(m["rating"]))
			if m.has("club"):
				Save.data["club"] = str(m["club"])
			Save.save_game()
		"queued":
			status_changed.emit(DB.text("net_queued"))
		"no_opponent":
			no_opponent.emit()
		"room":
			room_code.emit(str(m.get("code", "")))
		"match":
			match_info = m
			matched.emit(m)
		"opp_snap":
			if duel_screen != null and typeof(m.get("s")) == TYPE_DICTIONARY:
				duel_screen.duel.players[1].apply_snapshot(m["s"])
		"opp_powerup":
			if duel_screen != null and DB.powerups.has(str(m.get("pid", ""))):
				duel_screen.duel.incoming_sabotage(str(m["pid"]))
		"opp_defense":
			if duel_screen != null:
				duel_screen.duel.events.append({"kind": "powerup", "by": 1, "pid": str(m.get("pid", "")), "blocked": false})
		"opp_emote":
			if duel_screen != null and DB.duel.get("emotes", []).has(str(m.get("id", ""))):
				duel_screen.duel.emote(1, str(m["id"]))
		"opp_left":
			status_changed.emit(DB.text("net_opp_left"))
		"opp_back":
			status_changed.emit(DB.text("net_opp_back"))
		"end_now":
			if duel_screen != null and not duel_screen.duel.finished:
				if str(m.get("reason", "")) == "forfeit":
					duel_screen.duel.forfeit(1)
				else:
					duel_screen.duel._finish(str(m.get("reason", "time")))
		"result":
			last_result = m
			if m.has("rating"):
				Save.data["rating"] = int(m["rating"])
				Save.data["best_rating"] = maxi(int(Save.data.get("best_rating", 1000)), int(m["rating"]))
				Save.save_game()
			result.emit(m)
		"rematch_start":
			match_info = m
			if app != null:
				app.start_duel(_duel_cfg(m))
		"friends":
			for f in m.get("list", []):
				friend_info[str(f.get("code", ""))] = f
		"club":
			club_info = m.get("info", {})
			Save.data["club"] = str(club_info.get("name", Save.data.get("club", "")))
			Save.save_game()
		"leaderboard":
			leaderboard = m.get("rows", [])
		"error":
			status_changed.emit(str(m.get("msg", "")))


## Turn a "match" message into a DuelScreen config.
func _duel_cfg(m: Dictionary) -> Dictionary:
	var opp: Dictionary = m.get("opp", {})
	return {
		"kind": "online", "rest": str(m.get("rest", "burger_shack")), "mode": str(m.get("mode", "quick")),
		"seed": int(m.get("seed", 1)), "names": [str(Save.data["name"]), str(opp.get("name", "?"))],
		"loadouts": [_want_queue.get("loadout", Save.data.get("loadout", [])), opp.get("loadout", [])],
		"ranked": bool(m.get("ranked", false)), "upgrades": not bool(m.get("ranked", false)) and bool(_want_queue.get("upgrades", false)),
	}


func start_matched_duel() -> void:
	if app != null and not match_info.is_empty():
		app.start_duel(_duel_cfg(match_info))


## Share text via the phone's share sheet (WhatsApp etc.) on web; clipboard elsewhere.
## Returns true when the native share sheet was used.
func share(text: String) -> bool:
	DisplayServer.clipboard_set(text)
	if OS.has_feature("web"):
		var js := "if (navigator.share) { navigator.share({title: 'Kitchen Clash', text: 'Kook tegen me in Kitchen Clash!', url: %s}).catch(function(){}); true } else { false }" % JSON.stringify(text)
		return bool(JavaScriptBridge.eval(js, true))
	return false
