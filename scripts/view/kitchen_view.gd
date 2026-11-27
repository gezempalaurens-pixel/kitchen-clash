class_name KitchenView
extends Node2D
## Draws one kitchen from a GameState and turns taps and drags into actions.
## Layout uses a 1920x1080 design space. Modes:
##  - "solo":  full screen, solo HUD (coins, level, pause)
##  - "duel":  full screen, duel HUD (score); the duel screen adds the rest
##  - "split": one half of a local two-player screen (parent scales it)
##  - "mini":  live opponent preview, no input and no sound (parent scales it)
## Touch input supports several fingers at once (needed for split-screen).

signal pause_requested
signal level_finished(result: Dictionary)

const DESIGN := Vector2(1920, 1080)
const COUNTER_Y := 560.0
const KITCHEN_Y := 700.0
const SPOTS := [500.0, 800.0, 1100.0, 1400.0]
const DOOR_X := 1790.0
const PLATE_XS := [790.0, 950.0, 1110.0, 1270.0]
const PLATE_Y := 606.0
const DRAG_START := 18.0
const BUBBLE_TOP := 140.0

var state: GameState
var rest: Dictionary
var palette: Dictionary
var mode := "solo"
var duel: Duel = null
var player_index := 0
var paused := false
var ofs := Vector2.ZERO
var vr := Rect2(Vector2.ZERO, DESIGN)
var t := 0.0
var font: Font

var stations: Array = []
var holder_defs: Array = []
var floaters: Array = []
var coin_fx: Array = []
var puffs: Array = []
var confetti: Array = []
var shake := 0.0
var cust_fx: Dictionary = {}
var looks_cache: Dictionary = {}
var pointers: Dictionary = {}
var tutorial := ""
var toast_text := ""
var toast_t := 0.0
var intro_t := 4.0
var coin_display := 0.0
var combo_pop := 0.0
var _puff_t := 0.0

var cb_mode := false
var calm_fx := false
var big_text := false
var low_quality := false


func _init(st: GameState, rest_data: Dictionary, view_mode: String = "solo", duel_ref: Duel = null, idx: int = 0) -> void:
	state = st
	rest = rest_data
	palette = rest.get("palette", {})
	mode = view_mode
	duel = duel_ref
	player_index = idx
	if mode != "solo":
		intro_t = 0.0


func _ready() -> void:
	font = UI.font()
	cb_mode = Save.setting("colorblind")
	calm_fx = Save.setting("reduce_flash")
	big_text = Save.setting("big_text")
	low_quality = str(Save.data["settings"].get("quality", "high")) == "low"
	_build_stations()
	if mode == "solo" or mode == "duel":
		get_viewport().size_changed.connect(_on_resize)
		_on_resize()
	tutorial = state.tutorial_text()


func _on_resize() -> void:
	var vp := get_viewport_rect().size
	ofs = ((vp - DESIGN) / 2.0).floor()
	vr = Rect2(-ofs, vp)


func _audible() -> bool:
	return mode != "mini"


func _build_stations() -> void:
	stations.clear()
	for sd in rest.get("stations", []):
		var typ := str(sd.get("type", ""))
		var x := float(sd.get("x", 0))
		var st := {"type": typ, "x": x}
		var w := 140.0
		if typ == "appliance":
			var id := str(sd.get("id", ""))
			st["id"] = id
			var n := 1
			if state.cookers.has(id):
				n = state.cookers[id].size()
			elif state.dispensers.has(id):
				n = state.dispensers[id].size()
			var base_n := int(DB.appliances.get(id, {}).get("slots", 1))
			w = 175.0 if base_n == 1 else 60.0 + 115.0 * base_n
			var centers: Array = []
			for i in n:
				centers.append(Vector2(x - w / 2.0 + w * (float(i) + 0.5) / float(n), 840.0))
			st["slots"] = centers
		elif typ == "source":
			st["item"] = str(sd.get("item", ""))
		elif typ == "trash":
			w = 125.0
		st["rect"] = Rect2(x - w / 2.0, 748.0, w, 256.0)
		stations.append(st)
	holder_defs.clear()
	for h in rest.get("holders", []):
		if typeof(h) == TYPE_DICTIONARY:
			holder_defs.append({"id": str(h["id"]), "pos": Vector2(float(h.get("x", 560)), 612.0), "icon": str(h.get("icon", "fries"))})


# =====================================================================
# Frame loop
# =====================================================================

func _process(delta: float) -> void:
	t += delta
	if not paused:
		if mode == "solo" and not state.finished:
			state.advance(delta)
		intro_t = maxf(0.0, intro_t - delta)
		_update_fx(delta)
	for e in state.drain_events():
		_handle_event(e)
	if _audible():
		_update_loops()
	queue_redraw()


func _update_fx(delta: float) -> void:
	shake = maxf(0.0, shake - delta * 40.0)
	toast_t = maxf(0.0, toast_t - delta)
	combo_pop = maxf(0.0, combo_pop - delta * 3.0)
	var target := float(state.duel_score() if mode != "solo" else state.coins)
	coin_display = move_toward(coin_display, target, maxf(40.0, absf(target - coin_display) * 6.0) * delta)
	for uid in cust_fx.keys():
		var fx: Dictionary = cust_fx[uid]
		for k in fx.keys():
			fx[k] = maxf(0.0, float(fx[k]) - delta)
	for f in floaters:
		f["t"] = float(f["t"]) + delta
	floaters = floaters.filter(func(f: Dictionary) -> bool: return float(f["t"]) < 1.3)
	for c in coin_fx:
		c["t"] = float(c["t"]) + delta
	coin_fx = coin_fx.filter(func(c: Dictionary) -> bool: return float(c["t"]) < 0.75)
	for p in puffs:
		p["t"] = float(p["t"]) + delta
		p["pos"] = Vector2(p["pos"]) + Vector2(p["vel"]) * delta
	puffs = puffs.filter(func(p: Dictionary) -> bool: return float(p["t"]) < float(p["life"]))
	for c in confetti:
		c["vel"] = Vector2(c["vel"]) + Vector2(0, 600) * delta
		c["pos"] = Vector2(c["pos"]) + Vector2(c["vel"]) * delta
		c["rot"] = float(c["rot"]) + float(c["spin"]) * delta
	confetti = confetti.filter(func(c: Dictionary) -> bool: return Vector2(c["pos"]).y < vr.end.y + 40.0)
	if low_quality:
		puffs.clear()
		return
	_puff_t += delta
	if _puff_t > 0.14:
		_puff_t = 0.0
		_spawn_ambient_puffs()


func _spawn_ambient_puffs() -> void:
	for st in stations:
		if str(st["type"]) != "appliance" or not state.cookers.has(st["id"]):
			continue
		var slots: Array = st["slots"]
		for i in slots.size():
			var cs := state.slot_state(str(st["id"]), i)
			if cs == GameState.Cook.EMPTY:
				continue
			var dark := cs == GameState.Cook.BURNT or cs == GameState.Cook.WARNING
			if randf() < (0.8 if dark else 0.45):
				_puff(Vector2(slots[i]) + Vector2(randf_range(-26, 26), -20), dark)
	for i in state.customers.size():
		var c = state.customers[i]
		if c != null and str(c["state"]) == "wait" and float(c["patience"]) / maxf(0.01, float(c["max"])) < 0.25 and randf() < 0.5:
			var side := -1.0 if randf() < 0.5 else 1.0
			_puff(Vector2(_cust_x(i) + side * 50.0, COUNTER_Y - 200.0), false, 0.6)


func _puff(pos: Vector2, dark: bool, life: float = 1.1) -> void:
	if low_quality:
		return
	puffs.append({"pos": pos, "vel": Vector2(randf_range(-12, 12), randf_range(-70, -45)), "t": 0.0, "life": life, "dark": dark})


func _update_loops() -> void:
	if mode == "split" and player_index == 1:
		return
	if paused or state.finished:
		Sfx.set_loop("sizzle_loop", 0.0)
		Sfx.set_loop("bubble_loop", 0.0)
		return
	var sizzle := 0.0
	var bubble := 0.0
	for id in state.cookers:
		var art := str(DB.appliances[id].get("art", id))
		for i in state.cookers[id].size():
			var cs := state.slot_state(id, i)
			if cs == GameState.Cook.EMPTY or cs == GameState.Cook.BURNT:
				continue
			if art == "fryer":
				bubble = 0.7
			elif art == "grill":
				sizzle += 0.35
			if cs == GameState.Cook.WARNING:
				sizzle += 0.4
	Sfx.set_loop("sizzle_loop", minf(1.0, sizzle))
	Sfx.set_loop("bubble_loop", bubble)
	if mode == "solo":
		var tl := state.time_limit()
		if tl > 0.0:
			Sfx.set_music_tempo(1.12 if tl - state.time < 15.0 else 1.0)


# =====================================================================
# Events -> sound, effects, text
# =====================================================================

func _snd(name: String, pitch: float = 1.0, vol: float = 0.0) -> void:
	if _audible():
		Sfx.play(name, pitch, vol)


func _handle_event(e: Dictionary) -> void:
	match str(e["kind"]):
		"cook_start":
			var art := str(DB.appliances.get(str(e.get("app")), {}).get("art", ""))
			if art == "fryer":
				_snd("fry_in")
			elif art in ["proofer", "oven", "stone_oven"]:
				_snd("thud")
			else:
				_snd("sizzle_start")
		"to_plate", "to_holder":
			_snd("pickup")
		"base_placed":
			_snd("thud")
		"topping_added":
			_snd("plop", 1.2)
		"cup_placed":
			_snd("pour")
		"cup_ready", "ready":
			_snd("tick", 1.3, -6.0)
		"warn":
			_snd("warn")
		"burnt":
			_snd("burnt")
			var bp := _slot_pos(str(e["app"]), int(e["slot"]))
			for k in 6:
				_puff(bp + Vector2(randf_range(-30, 30), randf_range(-20, 10)), true, 1.4)
		"trashed":
			_snd("trash")
			var cost := int(e.get("cost", 0))
			if cost > 0:
				_floater(_trash_pos() + Vector2(0, -120), "-%d" % cost, Art.RED, 44)
		"served_item":
			var combo := int(e["combo"])
			_snd("ding", 1.0 + 0.07 * mini(combo, 12))
			if combo >= 2:
				combo_pop = 1.0
		"order_complete":
			var spot := int(e["spot"])
			_snd("kaching")
			var cp := Vector2(float(SPOTS[spot]), COUNTER_Y - 260.0)
			_floater(cp, "+%d" % int(e["coins"]), Art.GOLD, 56)
			if not low_quality:
				for k in mini(6, 2 + int(int(e["coins"]) / 10.0)):
					coin_fx.append({"from": cp + Vector2(randf_range(-30, 30), randf_range(-20, 20)), "t": -0.06 * k})
			if int(e.get("perfect_bonus", 0)) > 0:
				_floater(cp + Vector2(0, -70), DB.text("t_perfect") % int(e["perfect_bonus"]), Art.GREEN, 44)
			if bool(e.get("critic", false)):
				_floater(cp + Vector2(0, -120), DB.text("t_critic"), Color("d9a8ff"), 40)
		"refuse":
			_snd("wrong")
			if _audible():
				Sfx.vibrate(80)
			if not calm_fx:
				shake = 14.0
			_cust_flash(int(e["spot"]), 0.9)
		"customer_arrived":
			_snd("doorbell", 1.0, -4.0)
		"customer_lost":
			_snd("hmpf")
			if _audible():
				Sfx.vibrate(120)
			_floater(Vector2(float(SPOTS[int(e["spot"])]), COUNTER_Y - 280.0), DB.text("t_lost"), Art.RED, 44)
		"nothing_ready":
			_snd("tap", 0.7)
			_cust_flash(int(e["spot"]), 0.0)
		"need_base":
			_toast(DB.text("t_need_base"))
			_snd("wrong", 1.3, -6.0)
		"need_input":
			_toast(DB.text("t_need_input"))
			_snd("wrong", 1.3, -6.0)
		"no_plate":
			_toast(DB.text("t_no_plate"))
			_snd("wrong", 1.3, -6.0)
		"full":
			_toast(DB.text("t_full"))
		"holder_full":
			_toast(DB.text("t_holder_full"))
		"locked":
			_toast(DB.text("t_locked"))
			_snd("wrong", 1.3, -6.0)
		"frozen":
			_toast(DB.text("t_frozen"))
			_snd("wrong", 0.8, -4.0)
		"slippery":
			_toast(DB.text("t_slippery"))
		"select":
			_snd("tap", 1.2)
			if int(e["plate"]) >= 0 and tutorial == "" and mode == "solo":
				_toast(DB.text("t_select"))
		"still_cooking":
			_snd("tap", 0.8)
		"tutorial_next":
			tutorial = state.tutorial_text()
			_snd("star", 1.4, -8.0)
		"sabotaged":
			if not calm_fx:
				shake = 18.0
			if str(e.get("powerup", "")) == "pepper_bomb":
				for st in stations:
					if str(st["type"]) == "appliance" and state.cookers.has(st["id"]):
						for sp in st["slots"]:
							for k in 3:
								_puff(Vector2(sp) + Vector2(randf_range(-30, 30), -10), true, 1.2)
		"blocked":
			_floater(Vector2(300, 260), DB.text("t_blocked"), Color("7fb3ff"), 44)
		"level_end":
			if mode != "solo":
				return
			var passed := bool(e.get("passed", false))
			_snd("win" if passed else "lose")
			Sfx.stop_loops()
			if passed and not calm_fx and not low_quality:
				_burst_confetti()
			get_tree().create_timer(1.4).timeout.connect(func() -> void: level_finished.emit(e))


func _cust_flash(spot: int, angry: float) -> void:
	var c = state.customers[spot]
	if c == null:
		return
	cust_fx[int(c["uid"])] = {"shake": 0.35, "angry": angry}


func _floater(pos: Vector2, txt: String, col: Color, size: int) -> void:
	floaters.append({"pos": pos, "txt": txt, "col": col, "size": size, "t": 0.0})


func _toast(txt: String) -> void:
	if mode == "mini":
		return
	toast_text = txt
	toast_t = 1.8


func _burst_confetti() -> void:
	var cols := [Art.GOLD, Art.RED, Art.GREEN, Color("2f7fd8"), Color("ff8fb8"), Color.WHITE]
	for k in 140:
		confetti.append({
			"pos": Vector2(randf_range(vr.position.x, vr.end.x), vr.position.y - randf_range(0, 300)),
			"vel": Vector2(randf_range(-120, 120), randf_range(100, 400)),
			"rot": randf() * TAU, "spin": randf_range(-8, 8), "col": cols[k % cols.size()],
		})


# =====================================================================
# Input: tap = act, press-move-release = drag and drop. Multi-touch aware.
# =====================================================================

func _input_enabled() -> bool:
	return mode != "mini" and not paused and not state.finished and is_visible_in_tree()


func _local(screen_pos: Vector2) -> Vector2:
	return to_local(screen_pos) - ofs


func _unhandled_input(event: InputEvent) -> void:
	if mode == "mini":
		return
	if event is InputEventScreenTouch:
		_pointer(event.index, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		_pointer_move(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		_pointer(-1, event.position, event.pressed)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_pointer_move(-1, event.position)


func _pointer(idx: int, screen_pos: Vector2, pressed: bool) -> void:
	var p := _local(screen_pos)
	if pressed:
		if not _input_enabled() or not vr.has_point(p):
			return
		pointers[idx] = {"target": _hit(p), "start": p, "pos": p, "drag": false}
		get_viewport().set_input_as_handled()
	elif pointers.has(idx):
		var pt: Dictionary = pointers[idx]
		pointers.erase(idx)
		get_viewport().set_input_as_handled()
		if pt["target"] == null or state.finished:
			return
		if bool(pt["drag"]):
			var tgt = _hit(p)
			if tgt != null:
				state.act_drop(pt["target"], tgt)
		else:
			_tap(pt["target"])


func _pointer_move(idx: int, screen_pos: Vector2) -> void:
	if not pointers.has(idx):
		return
	var pt: Dictionary = pointers[idx]
	pt["pos"] = _local(screen_pos)
	if not bool(pt["drag"]) and Vector2(pt["pos"]).distance_to(Vector2(pt["start"])) > DRAG_START and _draggable(pt["target"]):
		pt["drag"] = true


func _tap(tg: Dictionary) -> void:
	if state.finished and str(tg["t"]) != "pause":
		return
	match str(tg["t"]):
		"pause":
			pause_requested.emit()
		"source":
			state.act_source(str(tg["item"]))
		"cooker", "disp":
			state.act_appliance(str(tg["app"]), int(tg["slot"]))
		"plate":
			state.act_plate(int(tg["i"]))
		"customer":
			state.act_customer(int(tg["i"]))
		"trash":
			state.act_trash()
		"holder":
			state.act_holder(str(tg["id"]))


func _hit(p: Vector2):
	if mode == "solo" and _pause_rect().has_point(p):
		return {"t": "pause"}
	for i in PLATE_XS.size():
		if Rect2(float(PLATE_XS[i]) - 76.0, PLATE_Y - 100.0, 152.0, 136.0).has_point(p):
			return {"t": "plate", "i": i}
	for h in holder_defs:
		if Rect2(Vector2(h["pos"]) - Vector2(115, 90), Vector2(230, 130)).has_point(p):
			return {"t": "holder", "id": h["id"]}
	for i in state.customers.size():
		var c = state.customers[i]
		if c != null and str(c["state"]) == "wait" and _customer_rect(i).has_point(p):
			return {"t": "customer", "i": i}
	for st in stations:
		var r: Rect2 = st["rect"]
		if not r.has_point(p):
			continue
		match str(st["type"]):
			"source":
				return {"t": "source", "item": st["item"]}
			"trash":
				return {"t": "trash"}
			"appliance":
				var slots: Array = st["slots"]
				var best := 0
				var bd := INF
				for i in slots.size():
					var d := p.distance_to(Vector2(slots[i]))
					if d < bd:
						bd = d
						best = i
				var kind := str(DB.appliances[st["id"]].get("kind", ""))
				return {"t": "disp" if kind == "dispenser" else "cooker", "app": st["id"], "slot": best}
	return null


func _draggable(tg) -> bool:
	if tg == null:
		return false
	match str(tg["t"]):
		"plate":
			return state.plates[int(tg["i"])] != null
		"cooker":
			return state.slot_state(str(tg["app"]), int(tg["slot"])) >= GameState.Cook.READY
		"disp":
			return state.cup_ready(str(tg["app"]), int(tg["slot"]))
		"holder":
			return int(state.holders.get(str(tg["id"]), 0)) > 0
		"source":
			var item := str(tg["item"])
			return state.unlocked.has(item) and (state.is_topping(item) or state.is_base(item))
	return false


func _is_dragged(kind: String, a, b = null) -> bool:
	for pt in pointers.values():
		if not bool(pt["drag"]) or pt["target"] == null or str(pt["target"]["t"]) != kind:
			continue
		match kind:
			"plate":
				if int(pt["target"]["i"]) == int(a):
					return true
			"cooker", "disp":
				if str(pt["target"]["app"]) == str(a) and int(pt["target"]["slot"]) == int(b):
					return true
			"holder":
				if str(pt["target"]["id"]) == str(a):
					return true
	return false


# =====================================================================
# Geometry helpers
# =====================================================================

func _pause_rect() -> Rect2:
	return Rect2(vr.end.x - 124.0, vr.position.y + 16.0, 100.0, 96.0)


func _customer_rect(i: int) -> Rect2:
	var x := _cust_x(i)
	return Rect2(x - 130.0, BUBBLE_TOP - 10.0, 260.0, COUNTER_Y - BUBBLE_TOP + 20.0)


func _cust_x(i: int) -> float:
	var c = state.customers[i]
	var spot := float(SPOTS[i])
	if c == null:
		return spot
	var walk := float(state.bal.get("walk_in_time", 1.1))
	var leave := float(state.bal.get("leave_time", 0.9))
	match str(c["state"]):
		"enter":
			return lerpf(DOOR_X, spot, ease(clampf(1.0 - float(c["timer"]) / walk, 0.0, 1.0), 0.6))
		"leave_happy", "leave_angry":
			return lerpf(spot, DOOR_X, clampf(1.0 - float(c["timer"]) / leave, 0.0, 1.0))
	return spot


func _slot_pos(app: String, slot: int) -> Vector2:
	for st in stations:
		if str(st.get("id", "")) == app and slot < st["slots"].size():
			return Vector2(st["slots"][slot])
	return Vector2(960, 840)


func _trash_pos() -> Vector2:
	for st in stations:
		if str(st["type"]) == "trash":
			return Rect2(st["rect"]).get_center()
	return Vector2(1830, 860)


func _coin_target() -> Vector2:
	return vr.position + Vector2(70, 70)


func _drink_icon(app_id: String) -> String:
	for rid in DB.recipes:
		var r: Dictionary = DB.recipes[rid]
		if str(r.get("appliance", "")) == app_id:
			return str(r.get("icon", "cola"))
	return "cola"


func _resolve_look(c: Dictionary) -> Dictionary:
	var uid := int(c["uid"])
	if looks_cache.has(uid):
		return looks_cache[uid]
	var lk: Dictionary = c.get("look", {})
	var L: Dictionary = DB.looks
	var pick := func(key: String, idx) -> Color:
		var arr: Array = L.get(key, ["#888888"])
		return Color(str(arr[clampi(int(idx), 0, arr.size() - 1)]))
	var out := {
		"skin": pick.call("skin", lk.get("skin", 0)), "shirt": pick.call("shirt", lk.get("shirt", 0)),
		"hair": pick.call("hair", lk.get("hair", 0)), "eye": pick.call("eye", lk.get("eye", 0)),
		"style": clampi(int(lk.get("style", 0)), 0, 6), "lash": bool(lk.get("lash", false)),
		"glasses": bool(lk.get("glasses", false)),
	}
	looks_cache[uid] = out
	return out


## State colours; colour-blind mode swaps to a blue/orange scheme.
func _col(which: String) -> Color:
	if cb_mode:
		match which:
			"cooking":
				return Color("9aa6b0")
			"ready":
				return Color("2f7fd8")
			"warn":
				return Color("ff9a1a")
	match which:
		"cooking":
			return Color("ffb020")
		"ready":
			return Art.GREEN
		"warn":
			return Art.ORANGE
	return Color.WHITE


func _fs(size: int) -> int:
	return int(size * 1.2) if big_text else size


# =====================================================================
# Drawing
# =====================================================================

func _draw() -> void:
	var sv := Vector2.ZERO
	if shake > 0.5 and not calm_fx:
		sv = Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
	draw_set_transform(ofs + sv)
	_draw_room()
	_draw_customers()
	_draw_counter()
	_draw_kitchen()
	_draw_effects_overlay()
	_draw_fx()
	draw_set_transform(ofs)
	if mode == "solo":
		_draw_hud()
		_draw_banners()
	elif mode == "duel" or mode == "split":
		_draw_duel_hud()
		_draw_banners()
	for pt in pointers.values():
		if bool(pt["drag"]):
			_draw_ghost(pt["target"], Vector2(pt["pos"]))


func _text(pos: Vector2, txt: String, size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_CENTER, outline: int = 10) -> void:
	var p := pos
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		p.x -= font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		p.x -= font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if outline > 0:
		draw_string_outline(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(Art.INK, col.a))
	draw_string(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


# ---- room -----------------------------------------------------------------

func _draw_room() -> void:
	var wall := Color(str(palette.get("wall", "#ffd77a")))
	var wall2 := Color(str(palette.get("wall2", "#ffe6a6")))
	var wood := Color(str(palette.get("wood", "#9c5d26")))
	var skin: Dictionary = Save.equipped_skin()
	if skin.has("wall"):
		wall = Color(str(skin["wall"]))
		wall2 = Color(str(skin["wall2"]))
	var x0 := vr.position.x
	var w := vr.size.x
	draw_rect(Rect2(x0, vr.position.y, w, COUNTER_Y - vr.position.y + 4), wall)
	var x := floorf(x0 / 64.0) * 64.0
	while x < vr.end.x:
		draw_rect(Rect2(x, vr.position.y, 30, 420.0 - vr.position.y), wall2)
		x += 64.0
	for k in 6:
		draw_rect(Rect2(x0, vr.position.y + k * 18.0, w, 18), Color(0, 0, 0, 0.1 - k * 0.016))
	draw_rect(Rect2(x0, 420, w, COUNTER_Y - 416), wood)
	draw_rect(Rect2(x0, 408, w, 16), Color("d9a466"))
	draw_line(Vector2(x0, 406), Vector2(vr.end.x, 406), Art.INK, 4.0)
	var px := floorf(x0 / 220.0) * 220.0
	while px < vr.end.x:
		Art.poly(self, Art.rrect_pts(Rect2(px + 22, 440, 176, 96), 8), wood.darkened(0.12), wood.darkened(0.45), 4.0)
		px += 220.0
	if mode == "solo":
		_draw_menu_board(Rect2(40, 150, 300, 236))
	if not low_quality:
		_draw_shelf(Vector2(950, 250))
	_draw_door(Rect2(1700, 140, 180, 420))
	for lx in [650.0, 1250.0]:
		if not low_quality:
			draw_circle(Vector2(lx, 150), 170, Color(1, 0.95, 0.7, 0.12))
			draw_circle(Vector2(lx, 150), 90, Color(1, 0.95, 0.7, 0.16))
		draw_line(Vector2(lx, vr.position.y), Vector2(lx, 112), Art.INK, 4.0)
		Art.poly(self, Art.ellipse_pts(Vector2(lx, 148), Vector2(48, 38), 20, PI, TAU), Color("2f2a26"), Art.INK, 4.0)
		draw_circle(Vector2(lx, 150), 14, Color("fff6c8"))


func _draw_menu_board(r: Rect2) -> void:
	Art.poly(self, Art.rrect_pts(r, 10), Color("8a5326"), Art.INK, 5.0)
	var inner := r.grow(-14)
	Art.poly(self, Art.rrect_pts(inner, 6), Color("2f4a3a"), Color("22382b"), 3.0)
	_text(Vector2(inner.get_center().x, inner.position.y + 38), "MENU", 30, Color("ffe680"), HORIZONTAL_ALIGNMENT_CENTER, 0)
	var y := inner.position.y + 70.0
	var step := minf(28.0, (inner.size.y - 80.0) / maxf(1.0, float(state.menu.size())))
	for rid in state.menu:
		var rec: Dictionary = DB.recipes.get(rid, {})
		var nm: String = DB.loc(rec.get("name", rid))
		draw_string(font, Vector2(inner.position.x + 14, y), nm, HORIZONTAL_ALIGNMENT_LEFT, inner.size.x - 70, 20, Color("f3f7ea"))
		_text(Vector2(inner.end.x - 14, y), str(int(round(state.price_of(str(rid))))), 20, Color("ffe680"), HORIZONTAL_ALIGNMENT_RIGHT, 0)
		y += step


func _draw_shelf(c: Vector2) -> void:
	draw_rect(Rect2(c.x - 170, c.y, 340, 12), Color("b9743a"))
	draw_rect(Rect2(c.x - 170, c.y, 340, 12), Art.INK, false, 3.0)
	var jars := [Color("f4b23e"), Color("e8553d"), Color("7cc35a"), Color("f3e3c4"), Color("5aa9e6")]
	for k in jars.size():
		var jx := c.x - 140.0 + float(k) * 62.0
		var h := 40.0 + float(k % 2) * 12.0
		Art.poly(self, Art.rrect_pts(Rect2(jx, c.y - h, 40, h), 8), jars[k], Art.INK, 3.0)
		Art.poly(self, Art.rrect_pts(Rect2(jx - 3, c.y - h - 9, 46, 11), 3), Color("c9823f"), Art.INK, 3.0)
		draw_line(Vector2(jx + 9, c.y - h + 8), Vector2(jx + 9, c.y - 8), Color(1, 1, 1, 0.5), 4.0)


func _draw_door(r: Rect2) -> void:
	Art.poly(self, Art.rrect_pts(r.grow(10), 12), Color("d9a466"), Art.INK, 5.0)
	Art.poly(self, Art.rrect_pts(r, 8), Color("7a4419"), Art.INK, 4.0)
	Art.poly(self, Art.rrect_pts(Rect2(r.position + Vector2(24, 24), Vector2(r.size.x - 48, 150)), 8), Color("9fd8ff"), Art.INK, 4.0)
	draw_line(r.position + Vector2(40, 40), r.position + Vector2(70, 40), Color(1, 1, 1, 0.7), 5.0)
	draw_circle(r.position + Vector2(r.size.x - 26, 260), 9, Art.GOLD)
	var door_sign := Rect2(r.position + Vector2(30, 196), Vector2(r.size.x - 60, 44))
	Art.poly(self, Art.rrect_pts(door_sign, 8), Color.WHITE, Art.INK, 3.0)
	_text(Vector2(door_sign.get_center().x, door_sign.end.y - 12), "OPEN", 26, Art.RED, HORIZONTAL_ALIGNMENT_CENTER, 0)


# ---- customers ------------------------------------------------------------

func _draw_customers() -> void:
	for i in state.customers.size():
		var c = state.customers[i]
		if c == null:
			continue
		var fx: Dictionary = cust_fx.get(int(c["uid"]), {})
		var cstate := str(c["state"])
		var frac := float(c["patience"]) / maxf(0.001, float(c["max"]))
		var mood := "ok"
		if cstate == "leave_happy":
			mood = "happy"
		elif cstate == "leave_angry" or float(fx.get("angry", 0.0)) > 0.0:
			mood = "angry"
		elif frac > 0.6:
			mood = "happy"
		elif frac < 0.3:
			mood = "angry"
		var type_data: Dictionary = DB.customer_types.get(str(c["type"]), {})
		var s := 1.0
		if str(c["type"]) == "kid":
			s = 0.84
		elif str(c["type"]) == "boss":
			s = 1.08
		var bob := sin(t * 3.2 + float(i)) * 3.0
		if cstate != "wait":
			bob = -absf(sin(t * 11.0)) * 9.0
		var sx := 0.0
		if float(fx.get("shake", 0.0)) > 0.0 and not calm_fx:
			sx = sin(t * 60.0) * 8.0
		Art.person(self, Vector2(_cust_x(i) + sx, COUNTER_Y + 36.0), s, _resolve_look(c), mood, str(type_data.get("badge", "none")), bob)
		if cstate == "wait":
			_draw_bubble(i, c)
			if state.has_effect("calm_music") and not low_quality:
				for k in 2:
					var nx := _cust_x(i) - 60.0 + float(k) * 120.0
					Art2.powerup_icon(self, "note", Vector2(nx, COUNTER_Y - 230.0 - 14.0 * sin(t * 3.0 + k)), 26.0)


func _draw_bubble(i: int, c: Dictionary) -> void:
	var order: Array = c["order"]
	var n := order.size()
	var cols := n if n <= 3 else 2
	var rows := 1 if n <= 3 else 2
	var cell := 76.0
	var w := maxf(166.0, float(cols) * cell + 30.0)
	var h := float(rows) * cell + 56.0
	var cx := float(SPOTS[i])
	var r := Rect2(cx - w / 2.0, BUBBLE_TOP, w, h)
	Art.poly(self, Art.rrect_pts(r, 24), Color.WHITE)
	Art.poly(self, PackedVector2Array([Vector2(cx - 16, r.end.y - 3), Vector2(cx + 16, r.end.y - 3), Vector2(cx + 2, r.end.y + 26)]), Color.WHITE)
	draw_rect(Rect2(cx - 13, r.end.y - 9, 26, 8), Color.WHITE)
	for k in n:
		var col := k % cols
		var row := int(float(k) / float(cols))
		var p := Vector2(cx + cell * (float(col) - float(cols - 1) / 2.0), r.position.y + 8.0 + cell * float(row + 1) - 4.0)
		var e: Dictionary = order[k]
		_draw_recipe_icon(str(e["recipe"]), p, 0.6)
		if bool(e["done"]):
			draw_circle(p + Vector2(0, -26), 30, Color(1, 1, 1, 0.65))
			draw_polyline(PackedVector2Array([p + Vector2(-16, -26), p + Vector2(-4, -12), p + Vector2(18, -42)]), Art.GREEN, 9.0, true)
	if state.has_effect("smoke_screen"):
		for k in 4:
			draw_circle(Vector2(r.position.x + r.size.x * (0.15 + 0.25 * k), r.position.y + r.size.y * 0.45 + 8.0 * sin(t * 2.0 + k)), 44, Color(0.6, 0.6, 0.62, 0.6))
	var hearts := state.hearts_of(c)
	var blink := hearts <= 1 and fmod(t, 0.5) < 0.25 and not calm_fx
	for k in 5:
		Art.heart(self, Vector2(cx - 56.0 + float(k) * 28.0, r.end.y - 20.0), 24.0, k < hearts and not blink)


func _draw_recipe_icon(rid: String, p: Vector2, s: float) -> void:
	var r: Dictionary = DB.recipes.get(rid, {})
	if str(r.get("kind", "")) == "plated":
		var comp := {}
		for x in r.get("components", []):
			comp[x] = true
		Art2.plated(self, p, s, str(r.get("base", "")), comp)
	else:
		Art2.item(self, str(r.get("icon", "")), p, s)


# ---- counter --------------------------------------------------------------

func _draw_counter() -> void:
	var x0 := vr.position.x
	var w := vr.size.x
	draw_rect(Rect2(x0, COUNTER_Y, w, 72), Color("f4efe8"))
	for k in 5:
		var vx := floorf(x0 / 380.0) * 380.0 + float(k) * 420.0
		draw_polyline(PackedVector2Array([Vector2(vx, COUNTER_Y + 20), Vector2(vx + 120, COUNTER_Y + 8), Vector2(vx + 260, COUNTER_Y + 30), Vector2(vx + 380, COUNTER_Y + 18)]), Color(0.72, 0.66, 0.6, 0.55), 2.0, true)
	draw_rect(Rect2(x0, COUNTER_Y + 2, w, 8), Color(1, 1, 1, 0.7))
	draw_line(Vector2(x0, COUNTER_Y), Vector2(vr.end.x, COUNTER_Y), Art.INK, 6.0)
	draw_rect(Rect2(x0, COUNTER_Y + 72, w, KITCHEN_Y - COUNTER_Y - 72), Color("c9823f"))
	draw_rect(Rect2(x0, COUNTER_Y + 72, w, 10), Color("d9a640"))
	draw_line(Vector2(x0, COUNTER_Y + 72), Vector2(vr.end.x, COUNTER_Y + 72), Art.INK, 3.0)
	draw_line(Vector2(x0, KITCHEN_Y), Vector2(vr.end.x, KITCHEN_Y), Art.INK, 6.0)
	for d in rest.get("decor", []):
		if str(d.get("type", "")) == "register":
			Art.register(self, Vector2(float(d.get("x", 300)), COUNTER_Y + 30))
	for h in holder_defs:
		_draw_holder(h)
	if state.has_effect("slippery_floor"):
		for k in 3:
			Art.poly(self, Art.ellipse_pts(Vector2(700.0 + k * 260.0, COUNTER_Y + 110.0), Vector2(90, 16), 18), Color(0.35, 0.66, 0.9, 0.7), Art.INK, 3.0)
	for i in PLATE_XS.size():
		_draw_plate(i)


func _draw_holder(h: Dictionary) -> void:
	var id := str(h["id"])
	var pos: Vector2 = h["pos"]
	var r := Rect2(pos - Vector2(110, 64), Vector2(220, 84))
	var on := false
	for app in state.cookers:
		var a: Dictionary = DB.appliances[app]
		if (str(a.get("output_to", "")) == id or str(a.get("input_from", "")) == id) and state.unlocked.has(app):
			on = true
	Art.poly(self, Art.rrect_pts(r, 14), Color("b8c4cc") if on else Color("d5d9dc"))
	if on:
		draw_rect(Rect2(r.position + Vector2(10, 8), Vector2(r.size.x - 20, 18)), Color(1, 0.55, 0.2, 0.35 + 0.08 * sin(t * 4.0)))
	var n := int(state.holders.get(id, 0))
	var cap := int(state.bal.get("holder_capacity", 4))
	for k in cap:
		var p := Vector2(r.position.x + 32.0 + float(k) * 52.0, r.end.y - 6.0)
		if k < n and not (k == n - 1 and _is_dragged("holder", id)):
			Art2.item(self, str(h["icon"]), p, 0.62)
		else:
			draw_circle(p + Vector2(0, -16), 14, Color(0, 0, 0, 0.08))


func _draw_plate(i: int) -> void:
	var c := Vector2(float(PLATE_XS[i]), PLATE_Y)
	var p = state.plates[i]
	var sel := state.selected_plate == i and p != null
	if sel:
		Art.poly(self, Art.ellipse_pts(c, Vector2(86, 32), 28), Art.GOLD, Art.INK, 0.0)
	Art.shadow(self, c + Vector2(0, 8), Vector2(74, 16))
	Art.poly(self, Art.ellipse_pts(c, Vector2(70, 24), 28), Color.WHITE, Art.INK, 4.0)
	draw_polyline(Art.ellipse_pts(c, Vector2(46, 15), 24), Color("dfe6ec"), 3.0, true)
	if p == null or _is_dragged("plate", i):
		return
	var lift := 0.0
	if sel:
		lift = sin(t * 6.0) * 4.0 - 6.0
	Art2.plated(self, c + Vector2(0, 4 + lift), 0.95, str(p["base"]), p["comp"])


# ---- kitchen --------------------------------------------------------------

func _draw_kitchen() -> void:
	var x0 := vr.position.x
	var w := vr.size.x
	var skin: Dictionary = Save.equipped_skin()
	var tile := Color(str(skin.get("tile", "#e6edf2")))
	var top := Color(str(skin.get("worktop", "#c3ccd3")))
	draw_rect(Rect2(x0, KITCHEN_Y, w, 48), tile)
	var tx := floorf(x0 / 48.0) * 48.0
	while tx < vr.end.x:
		draw_line(Vector2(tx, KITCHEN_Y), Vector2(tx, KITCHEN_Y + 48), tile.darkened(0.15), 2.0)
		tx += 48.0
	draw_rect(Rect2(x0, KITCHEN_Y + 48, w, vr.end.y - KITCHEN_Y - 48), top)
	if not low_quality:
		var by := KITCHEN_Y + 56.0
		while by < vr.end.y:
			draw_line(Vector2(x0, by), Vector2(vr.end.x, by), Color(1, 1, 1, 0.12), 1.0)
			by += 6.0
	draw_rect(Rect2(x0, KITCHEN_Y + 48, w, 10), top.lightened(0.4))
	draw_line(Vector2(x0, KITCHEN_Y + 48), Vector2(vr.end.x, KITCHEN_Y + 48), top.darkened(0.3), 3.0)
	for st in stations:
		_draw_station(st)


func _draw_station(st: Dictionary) -> void:
	var r: Rect2 = st["rect"]
	var typ := str(st["type"])
	var locked := false
	var label := ""
	var c := r.get_center() + Vector2(0, -16)
	match typ:
		"source":
			var item := str(st["item"])
			var ing: Dictionary = DB.ingredients.get(item, {})
			locked = not state.unlocked.has(item)
			label = DB.loc(ing.get("name", item))
			Art2.source(self, str(ing.get("icon", "")), c)
			if state.frozen_item == item and state.has_effect("frozen"):
				Art.poly(self, Art.rrect_pts(Rect2(c - Vector2(70, 70), Vector2(140, 140)), 18), Color(0.75, 0.9, 1.0, 0.75), Color("5aa9e6"), 5.0)
				Art2.powerup_icon(self, "ice", c, 40.0)
		"appliance":
			var id := str(st["id"])
			locked = not state.unlocked.has(id)
			label = DB.loc(DB.appliances.get(id, {}).get("name", id))
			_draw_appliance(st)
			if state.has_effect("turbo_burner") and state.cookers.has(id):
				Art2.powerup_icon(self, "flame", r.position + Vector2(r.size.x - 26, 30), 26.0)
		"trash":
			label = DB.text("trash")
			Art.trash_bin(self, c + Vector2(0, 6))
	var fsize := 24
	while fsize > 15 and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x + 22.0 > r.size.x + 4.0:
		fsize -= 1
	var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x + 22.0
	var lr := Rect2(r.get_center().x - lw / 2.0, r.end.y - 44.0, lw, 40.0)
	Art.poly(self, Art.rrect_pts(lr, 20), Color(0.23, 0.14, 0.09, 0.92), Art.INK, 0.0)
	_text(Vector2(lr.get_center().x, lr.end.y - 11.0), label, fsize, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0)
	if locked:
		Art.lock_badge(self, c)


func _draw_appliance(st: Dictionary) -> void:
	var id := str(st["id"])
	var a: Dictionary = DB.appliances.get(id, {})
	var r: Rect2 = st["rect"]
	var slots: Array = st["slots"]
	var body := Rect2(r.position + Vector2(6, 14), Vector2(r.size.x - 12, 182))
	var active := false
	if state.cookers.has(id):
		for v in state.cookers[id]:
			if float(v) >= 0.0:
				active = true
	var xs: Array = []
	for sp in slots:
		xs.append(Vector2(sp).x)
	Art2.appliance_body(self, str(a.get("art", id)), body, active, t, xs)
	for i in slots.size():
		if state.cookers.has(id):
			_draw_cook_slot(id, i, Vector2(slots[i]), str(a.get("art", id)))
		elif state.dispensers.has(id):
			_draw_cup_slot(id, i, Vector2(slots[i]))


func _draw_cook_slot(id: String, i: int, c: Vector2, art: String) -> void:
	var tt := float(state.cookers[id][i])
	var cs := state.slot_state(id, i)
	var tm := state.timing(id)
	var cook := float(tm[0])
	var rw := float(tm[1])
	var held := _is_dragged("cooker", id, i)
	var done := cs == GameState.Cook.READY or cs == GameState.Cook.WARNING
	var burnt_s := cs == GameState.Cook.BURNT
	var prog := clampf(tt / cook, 0.0, 1.0)
	if art == "fryer":
		if not held and done:
			Art.fries(self, c + Vector2(0, 34), 0.8)
		elif not held and burnt_s:
			Art.fries(self, c + Vector2(0, 34), 0.8, true)
	elif art == "proofer":
		if cs != GameState.Cook.EMPTY and not held:
			var col := Color("8a8a7a") if burnt_s else Color("f6dfb0")
			var puff := 0.2
			if not burnt_s:
				puff = prog if cs == GameState.Cook.COOKING else 1.0
			Art2.risen_dough(self, c + Vector2(0, 40), 1.0, puff, col)
	elif art == "oven":
		if cs != GameState.Cook.EMPTY and not held:
			if burnt_s:
				Art2.croissant(self, c + Vector2(0, 36), 0.8, true)
			elif done:
				Art2.croissant(self, c + Vector2(0, 36), 0.8)
			else:
				Art2.risen_dough(self, c + Vector2(0, 36), 0.9, 1.0, Color("f6dfb0").lerp(Color("e8a64a"), prog))
	elif art == "stone_oven":
		if cs != GameState.Cook.EMPTY and not held:
			var crust := Color("1e1410") if burnt_s else Color("f6dfb0").lerp(Color("e9b46a"), prog)
			Art.poly(self, Art.ellipse_pts(c + Vector2(0, 30), Vector2(48, 20), 22), crust, Art.INK, 4.0)
	else:
		Art.pan(self, c, 52.0)
		if not held:
			if cs == GameState.Cook.COOKING:
				Art.patty_top(self, c, 34.0, "cooking", prog)
			elif done:
				Art.patty_top(self, c, 34.0, "done")
			elif burnt_s:
				Art.patty_top(self, c, 34.0, "burnt")
	if cs == GameState.Cook.EMPTY:
		return
	var rr := 66.0
	draw_arc(c, rr, 0.0, TAU, 48, Color(0, 0, 0, 0.35), 13.0, true)
	var badge_pos := c + Vector2(50, -52)
	if cs == GameState.Cook.COOKING:
		draw_arc(c, rr, -PI / 2.0, -PI / 2.0 + TAU * prog, 48, _col("cooking"), 10.0, true)
	elif cs == GameState.Cook.READY:
		draw_arc(c, rr, -PI / 2.0, -PI / 2.0 + TAU * clampf(1.0 - (tt - cook) / rw, 0.0, 1.0), 48, _col("ready"), 10.0, true)
		Art.check_badge(self, badge_pos)
	elif cs == GameState.Cook.WARNING:
		if calm_fx or fmod(t, 0.3) < 0.18:
			draw_arc(c, rr, 0.0, TAU, 48, _col("warn"), 10.0, true)
		Art.warn_badge(self, badge_pos)
	elif burnt_s:
		Art.x_badge(self, badge_pos)


func _draw_cup_slot(id: String, i: int, c: Vector2) -> void:
	var tt := float(state.dispensers[id][i])
	var fill := state.fill_time(id)
	var base := c + Vector2(0, 74)
	var icon := _drink_icon(id)
	draw_colored_polygon(Art.ellipse_pts(base, Vector2(40, 10), 16), Color(0, 0, 0, 0.35))
	if tt < 0.0:
		draw_arc(base + Vector2(0, -34), 28, 0.0, TAU, 24, Color(1, 1, 1, 0.35), 3.0, true)
		return
	if _is_dragged("disp", id, i):
		return
	if tt < fill:
		var stream := Color("ffe14a") if icon == "lemonade" else Color("6b2a10")
		draw_line(Vector2(c.x, c.y + 8.0), Vector2(c.x, base.y - 30.0), stream, 6.0)
		Art2.item(self, icon, base, 0.82, tt / fill)
		draw_arc(base + Vector2(0, -34), 52, -PI / 2.0, -PI / 2.0 + TAU * tt / fill, 32, _col("cooking"), 7.0, true)
	else:
		Art2.item(self, icon, base, 0.82)
		Art.check_badge(self, base + Vector2(34, -76), 15.0)


# ---- effects --------------------------------------------------------------

func _draw_effects_overlay() -> void:
	if state.has_effect("smoke_screen") and not low_quality:
		for k in 6:
			draw_circle(Vector2(300.0 + k * 260.0, 230.0 + 20.0 * sin(t + k)), 120, Color(0.5, 0.5, 0.52, 0.18))


func _draw_fx() -> void:
	for p in puffs:
		var k := float(p["t"]) / float(p["life"])
		var col := Color(1, 1, 1, 0.7 * (1.0 - k))
		if bool(p["dark"]):
			col = Color(0.15, 0.13, 0.12, 0.55 * (1.0 - k))
		draw_circle(Vector2(p["pos"]), 10.0 + 22.0 * k, col)
	for c in confetti:
		var pos := Vector2(c["pos"])
		var rot := float(c["rot"])
		var d := Vector2(cos(rot), sin(rot)) * 9.0
		var n := Vector2(-d.y, d.x) * 0.5
		draw_colored_polygon(PackedVector2Array([pos - d - n, pos + d - n, pos + d + n, pos - d + n]), c["col"])
	for f in floaters:
		var k := float(f["t"]) / 1.3
		var col: Color = f["col"]
		col.a = clampf(2.0 - k * 2.0, 0.0, 1.0)
		var pos := Vector2(f["pos"]) + Vector2(0, -80.0 * k)
		_text(pos, str(f["txt"]), _fs(int(f["size"])), col, HORIZONTAL_ALIGNMENT_CENTER, 12)
	for c in coin_fx:
		var k := clampf(float(c["t"]) / 0.75, 0.0, 1.0)
		if float(c["t"]) < 0.0:
			continue
		var from: Vector2 = c["from"]
		var to := _coin_target()
		var mid := (from + to) / 2.0 + Vector2(0, -220)
		var q := from.lerp(mid, k).lerp(mid.lerp(to, k), k)
		Art.coin(self, q, 18.0 + 6.0 * sin(k * PI))


# ---- HUD ------------------------------------------------------------------

func _draw_hud() -> void:
	var top := vr.position.y + 16.0
	var cp := Rect2(vr.position.x + 20.0, top, 380.0, 110.0)
	Art.poly(self, Art.rrect_pts(cp, 24), Color("2b6b38"))
	Art.coin(self, cp.position + Vector2(52, 46), 30.0)
	_text(cp.position + Vector2(96, 66), str(int(round(coin_display))), 52, Art.GOLD, HORIZONTAL_ALIGNMENT_LEFT, 12)
	var targets: Array = state.level.get("goals", {}).get("coins", [])
	if targets.size() > 0:
		var maxv := maxf(1.0, float(targets[targets.size() - 1]))
		var bar := Rect2(cp.position.x + 24.0, cp.end.y - 26.0, cp.size.x - 52.0, 14.0)
		Art.poly(self, Art.rrect_pts(bar, 7), Color(0, 0, 0, 0.35), Art.INK, 0.0)
		var fw := bar.size.x * clampf(float(state.coins) / maxv, 0.0, 1.0)
		if fw > 14.0:
			Art.poly(self, Art.rrect_pts(Rect2(bar.position, Vector2(fw, bar.size.y)), 7), Art.GOLD, Art.INK, 0.0)
		for k in targets.size():
			var sx := bar.position.x + bar.size.x * float(targets[k]) / maxv
			Art.star(self, Vector2(sx, bar.get_center().y), 15.0, Art.GOLD if state.coins >= int(targets[k]) else Color("d9cdbb"), 3.0)
	var cpanel := Rect2(vr.get_center().x - 340.0, top, 680.0, 110.0)
	Art.poly(self, Art.rrect_pts(cpanel, 24), Color("fff8ea"))
	var title := "%s %d  ·  %s" % [DB.text("level"), int(state.level.get("id", 1)), DB.loc(state.level.get("name", ""))]
	_text(Vector2(cpanel.get_center().x, cpanel.position.y + 48.0), title, _fs(34), Art.INK, HORIZONTAL_ALIGNMENT_CENTER, 0)
	var info := "%s %d / %d" % [DB.text("customers"), state.served + state.lost, state.customers_total()]
	var tl := state.time_limit()
	if tl > 0.0:
		var left := maxf(0.0, tl - state.time)
		info += "     %s %d:%02d" % [DB.text("time"), int(left) / 60, int(left) % 60]
	_text(Vector2(cpanel.get_center().x, cpanel.position.y + 92.0), info, _fs(28), Color("7a5a3a"), HORIZONTAL_ALIGNMENT_CENTER, 0)
	if state.combo >= 2:
		_draw_combo(Rect2(vr.end.x - 560.0, top, 410.0, 110.0))
	var pr := _pause_rect()
	Art.poly(self, Art.rrect_pts(pr, 22), Color.WHITE)
	draw_rect(Rect2(pr.get_center() + Vector2(-20, -24), Vector2(14, 48)), Art.INK)
	draw_rect(Rect2(pr.get_center() + Vector2(6, -24), Vector2(14, 48)), Art.INK)


func _draw_combo(cr: Rect2) -> void:
	var pop := 1.0 + combo_pop * 0.25
	var k := cr.size.y / 110.0
	Art.poly(self, Art.rrect_pts(cr, 24), Color("e8433a"))
	_text(Vector2(cr.get_center().x, cr.position.y + cr.size.y * 0.5), DB.text("combo") % state.combo, int(_fs(42) * pop * k), Art.GOLD, HORIZONTAL_ALIGNMENT_CENTER, 12)
	var mult := "%.1f" % state.combo_mult()
	_text(Vector2(cr.get_center().x, cr.position.y + cr.size.y * 0.84), DB.text("combo_mult") % mult, int(26 * k), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 8)
	var left := 1.0 - (state.time - state.last_serve_time) / float(state.bal.get("combo_window", 3.0))
	draw_rect(Rect2(cr.position.x + 24.0, cr.end.y - 12.0, (cr.size.x - 48.0) * clampf(left, 0.0, 1.0), 6.0), Color.WHITE)


## Duel / split HUD: score, effect icons, combo. The duel screen adds the
## timer, power-up buttons, emotes and the opponent preview.
func _draw_duel_hud() -> void:
	var top := vr.position.y + 16.0
	var left_x := vr.position.x + 20.0
	if mode == "duel" and Save.setting("left_handed"):
		left_x = vr.end.x - 400.0
	var cp := Rect2(left_x, top, 380.0, 110.0)
	Art.poly(self, Art.rrect_pts(cp, 24), Color("2b6b38") if player_index == 0 else Color("2f5fa8"))
	Art.coin(self, cp.position + Vector2(52, 52), 30.0)
	_text(cp.position + Vector2(96, 72), str(int(round(coin_display))), 56, Art.GOLD, HORIZONTAL_ALIGNMENT_LEFT, 12)
	var nm := str(duel.names[player_index]) if duel != null else ""
	_text(Vector2(cp.end.x - 18, cp.position.y + 34), nm, 24, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 6)
	if state.lost > 0:
		_text(Vector2(cp.end.x - 18, cp.end.y - 16), "-%d" % (state.lost * int(DB.duel.get("lost_penalty", 30))), 22, Color("ffb0a8"), HORIZONTAL_ALIGNMENT_RIGHT, 6)
	var ex := cp.position.x
	for eff in state.effects.keys():
		var icon := "ice" if str(eff) == "frozen" else str(DB.powerups.get(str(eff), {}).get("icon", "star"))
		Art.circle(self, Vector2(ex + 30, cp.end.y + 34), 26, Color.WHITE, Art.INK, 4.0)
		Art2.powerup_icon(self, icon, Vector2(ex + 30, cp.end.y + 34), 26.0)
		ex += 62.0
	if state.combo >= 2:
		var cy := cp.end.y + (76.0 if not state.effects.is_empty() else 10.0)
		_draw_combo(Rect2(cp.position.x, cy, 300.0, 74.0))


func _draw_banners() -> void:
	if mode == "solo" and intro_t > 0.0 and not state.finished:
		var a := clampf(intro_t, 0.0, 1.0)
		var lines: Array = [DB.text("goal_coins") % int(state.level.get("goals", {}).get("coins", [0])[0])]
		for r in state.level.get("goals", {}).get("requirements", []):
			lines.append(_req_text(r))
		var bw := 760.0
		var br := Rect2(vr.get_center().x - bw / 2.0, 250.0, bw, 70.0 + 44.0 * lines.size())
		Art.poly(self, Art.rrect_pts(br, 26), Color(1, 0.97, 0.92, a), Color(Art.INK, a), 5.0)
		_text(Vector2(br.get_center().x, br.position.y + 50.0), DB.text("goal"), _fs(40), Color(Art.RED, a), HORIZONTAL_ALIGNMENT_CENTER, 0)
		for k in lines.size():
			_text(Vector2(br.get_center().x, br.position.y + 96.0 + 44.0 * k), str(lines[k]), _fs(30), Color(Art.INK, a), HORIZONTAL_ALIGNMENT_CENTER, 0)
	elif tutorial != "" and not state.finished and mode != "mini":
		var fs := _fs(28)
		var tw := minf(vr.size.x - 40.0, font.get_string_size(tutorial, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 84.0)
		var tr := Rect2(vr.get_center().x - tw / 2.0, KITCHEN_Y + 2.0, tw, 46.0)
		var pulse := 1.0 if calm_fx else 0.5 + 0.5 * sin(t * 4.0)
		Art.poly(self, Art.rrect_pts(tr, 23), Color("fff8ea"), Art.GOLD.lerp(Art.INK, pulse), 4.0)
		Art.circle(self, tr.position + Vector2(28, 21), 13.0, Color.WHITE, Art.INK, 3.0)
		draw_rect(Rect2(tr.position + Vector2(19, 24), Vector2(18, 10)), Color.WHITE)
		_text(Vector2(tr.get_center().x + 18.0, tr.position.y + 33.0), tutorial, fs, Art.INK, HORIZONTAL_ALIGNMENT_CENTER, 0)
	if toast_t > 0.0:
		var a := clampf(toast_t * 2.0, 0.0, 1.0)
		_text(Vector2(vr.get_center().x, COUNTER_Y - 24.0), toast_text, _fs(40), Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, 12)


func _req_text(r: Dictionary) -> String:
	var v := int(r.get("value", 0))
	match str(r.get("type", "")):
		"max_lost":
			return DB.text("req_max_lost") % v
		"min_combo":
			return DB.text("req_min_combo") % v
		"no_burn":
			return DB.text("req_no_burn")
		"min_served":
			return DB.text("req_min_served") % v
	return str(r.get("type", ""))


func _draw_ghost(tg, pos: Vector2) -> void:
	if tg == null:
		return
	var p := pos + Vector2(0, 40)
	match str(tg["t"]):
		"plate":
			var pl = state.plates[int(tg["i"])]
			if pl != null:
				Art2.plated(self, p, 1.0, str(pl["base"]), pl["comp"])
		"cooker":
			var app := str(tg["app"])
			var art := str(DB.appliances[app].get("art", ""))
			var burnt_s := state.slot_state(app, int(tg["slot"])) == GameState.Cook.BURNT
			if art == "fryer":
				Art.fries(self, p, 0.9, burnt_s)
			elif art == "oven":
				Art2.croissant(self, p, 0.9, burnt_s)
			elif art == "proofer":
				Art2.risen_dough(self, p, 1.0)
			elif art == "stone_oven":
				Art.poly(self, Art.ellipse_pts(p + Vector2(0, -20), Vector2(48, 20), 22), Color("1e1410") if burnt_s else Color("e9b46a"), Art.INK, 4.0)
			else:
				Art.patty_top(self, p + Vector2(0, -30), 36.0, "burnt" if burnt_s else "done")
		"disp":
			Art2.item(self, _drink_icon(str(tg["app"])), p, 0.9)
		"holder":
			for h in holder_defs:
				if str(h["id"]) == str(tg["id"]):
					Art2.item(self, str(h["icon"]), p, 0.9)
		"source":
			var item := str(tg["item"])
			Art2.source(self, str(DB.ingredients.get(item, {}).get("icon", "")), p + Vector2(0, -60))
