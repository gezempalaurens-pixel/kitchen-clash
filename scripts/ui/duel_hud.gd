class_name DuelHud
extends Control
## Overlay for a duel: timer, power-up buttons + meter, emotes, the rival's
## stats under the mini view, sabotage banners and emote bubbles.

var screen
var duel: Duel
var font: Font
var power_rows: Array = [[], []]
var banners: Array = []
var bubbles: Array = []
var confirm: Control = null
var tip_text := ""
var tip_t := 0.0
var speed_btn: Button = null


func _init(duel_screen) -> void:
	screen = duel_screen
	duel = duel_screen.duel


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UI.theme()
	font = UI.font()
	var k: String = screen.kind()
	var players := [0, 1] if k == "split" else [0]
	if k == "replay":
		players = []
	for p in players:
		for slot in duel.loadouts[p].size():
			var b := PowerButton.new(str(duel.loadouts[p][slot]))
			add_child(b)
			b.pressed.connect(func() -> void: screen.use_power(p, slot))
			power_rows[p].append(b)
	if k in ["bot", "online", "cup", "level"]:
		var ids: Array = DB.duel.get("emotes", [])
		for i in ids.size():
			var eb := UI.button(DB.loc(DB.duel.get("emote_text", {}).get(str(ids[i]), {})), UI.CREAM, Vector2(186, 52), 22)
			eb.set_meta("emote", true)
			eb.pressed.connect(func() -> void: screen.send_emote(str(ids[i])))
			add_child(eb)
		var ff := UI.button(DB.text("forfeit"), UI.GREY, Vector2(180, 54), 22)
		ff.set_meta("forfeit", true)
		ff.pressed.connect(confirm_forfeit)
		add_child(ff)
	elif k == "split":
		var stop := UI.button(DB.text("stop"), UI.GREY, Vector2(160, 54), 22)
		stop.set_meta("forfeit", true)
		stop.pressed.connect(func() -> void: screen.app.show_duel_menu())
		add_child(stop)
	elif k == "replay":
		speed_btn = UI.button("1x", UI.CREAM, Vector2(110, 60), 26)
		speed_btn.set_meta("forfeit", true)
		speed_btn.pressed.connect(func() -> void:
			var nxt := 2.0 if screen.speed == 1.0 else (4.0 if screen.speed == 2.0 else 1.0)
			screen.set_speed(nxt)
			speed_btn.text = "%dx" % int(nxt)
		)
		add_child(speed_btn)
		var ex := UI.button(DB.text("stop"), UI.GREY, Vector2(160, 60), 24)
		ex.set_meta("exit", true)
		ex.pressed.connect(func() -> void: screen.app.show_duel_menu())
		add_child(ex)
	resized.connect(_place)
	_place()


func _place() -> void:
	var vp := size
	var left := Save.setting("left_handed")
	var k: String = screen.kind()
	for p in 2:
		var row: Array = power_rows[p]
		for i in row.size():
			var b: PowerButton = row[i]
			if k == "split":
				b.position = Vector2(vp.x / 2.0 * p + 30.0 + i * 122.0, vp.y - 128.0)
			elif left:
				b.position = Vector2(vp.x - 30.0 - (row.size() - i) * 118.0, 300.0)
			else:
				b.position = Vector2(20.0 + i * 118.0, 300.0)
			b.size = Vector2(112, 112)
	var ex := 16.0 if left else vp.x - 1920.0 * 0.2 - 16.0
	var n := 0
	for c in get_children():
		if c.has_meta("emote"):
			c.position = Vector2(ex + (n % 2) * 196.0, 292.0 + int(n / 2.0) * 60.0)
			n += 1
		elif c.has_meta("forfeit"):
			c.position = Vector2(vp.x / 2.0 + 196.0, 36.0)
		elif c.has_meta("exit"):
			c.position = Vector2(vp.x / 2.0 + 196.0, 104.0)


func _process(delta: float) -> void:
	for p in 2:
		for i in power_rows[p].size():
			var b: PowerButton = power_rows[p][i]
			b.ready_now = duel.can_use(p, i)
			b.cooldown = float(duel.cooldown[p])
			b.cooldown_max = float(DB.duel.get("cooldown", 8.0))
			b.disabled = not b.ready_now
	tip_t = maxf(0.0, tip_t - delta)
	for x in banners:
		x["t"] = float(x["t"]) + delta
	banners = banners.filter(func(x: Dictionary) -> bool: return float(x["t"]) < 1.8)
	for x in bubbles:
		x["t"] = float(x["t"]) + delta
	bubbles = bubbles.filter(func(x: Dictionary) -> bool: return float(x["t"]) < 2.2)
	queue_redraw()


## A longer hint (tutorial duel) shown for a few seconds.
func tip(text: String, secs: float = 8.0) -> void:
	tip_text = text
	tip_t = secs


func banner(text: String, col: Color, pid: String = "", by: int = 0) -> void:
	banners.append({"text": text, "col": col, "pid": pid, "t": 0.0, "by": by})


func emote(by: int, id: String) -> void:
	bubbles.append({"by": by, "text": DB.loc(DB.duel.get("emote_text", {}).get(id, {})), "t": 0.0})


func confirm_forfeit() -> void:
	if confirm != null or duel.finished:
		return
	var v := UI.modal(self)
	confirm = v.get_parent().get_parent().get_parent().get_parent()
	v.add_child(UI.label(DB.text("forfeit_q"), 44, Art.INK))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var yes := UI.button(DB.text("forfeit"), UI.RED, Vector2(240, 90), 30)
	yes.pressed.connect(func() -> void:
		confirm.queue_free()
		confirm = null
		screen.forfeit()
	)
	row.add_child(yes)
	var no := UI.button(DB.text("keep_playing"), UI.GREEN, Vector2(300, 90), 30)
	no.pressed.connect(func() -> void:
		confirm.queue_free()
		confirm = null
	)
	row.add_child(no)
	no.grab_focus()


func _t(pos: Vector2, txt: String, fsize: int, col: Color, outline: int = 10) -> void:
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var p := pos - Vector2(w / 2.0, 0)
	if outline > 0:
		draw_string_outline(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, outline, Art.INK)
	draw_string(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)


func _draw() -> void:
	var vp := size
	var k: String = screen.kind()
	var left := Save.setting("left_handed")
	# timer
	var tr := Rect2(vp.x / 2.0 - 180.0, 12.0, 360.0, 104.0)
	Art.poly(self, Art.rrect_pts(tr, 24), Color("fff8ea"))
	var tl := duel.time_left()
	var col := Art.RED if tl < 15.0 else Art.INK
	_t(Vector2(tr.get_center().x, tr.position.y + 62.0), "%d:%02d" % [int(tl) / 60, int(tl) % 60], 56, col, 0)
	var sub := DB.loc(duel.mode.get("name", {}))
	if duel.target > 0:
		sub = "%s  ·  %d / %d" % [sub, maxi(duel.score(0), duel.score(1)), duel.target]
	_t(Vector2(tr.get_center().x, tr.end.y - 12.0), sub, 22, Color("7a5a3a"), 0)
	# scores in split-screen are drawn by each half; mini view frame + stats otherwise
	if k != "split":
		var mx := 16.0 if left else vp.x - 1920.0 * 0.2 - 16.0
		var fr := Rect2(mx, 16.0, 1920.0 * 0.2, 1080.0 * 0.2)
		draw_rect(fr.grow(3), Art.INK, false, 6.0)
		var strip := Rect2(fr.position.x, fr.end.y + 4.0, fr.size.x, 62.0)
		Art.poly(self, Art.rrect_pts(strip, 14), Color("2f5fa8"))
		var p1: GameState = duel.players[1]
		var line1 := "%s   %d" % [str(duel.names[1]), duel.score(1)]
		_t(Vector2(strip.get_center().x, strip.position.y + 28.0), line1, 26, Color.WHITE, 6)
		var line2 := "%s %d   ·   %s %d" % [DB.text("combo_short"), p1.combo, DB.text("lost_short"), p1.lost]
		if not p1.effects.is_empty():
			var names := PackedStringArray()
			for x in p1.effects.keys():
				names.append(DB.loc(DB.powerups.get(str(x), {}).get("name", str(x))))
			line2 += "   ·   " + ", ".join(names)
		_t(Vector2(strip.get_center().x, strip.end.y - 10.0), line2, 20, Color("dfe8ff"), 0)
	# power meters
	for p in 2:
		var row: Array = power_rows[p]
		if row.is_empty():
			continue
		var first: PowerButton = row[0]
		var bar := Rect2(first.position + Vector2(0, -26), Vector2(row.size() * 118.0 - 6.0, 18))
		Art.poly(self, Art.rrect_pts(bar, 9), Color(0, 0, 0, 0.45), Art.INK, 3.0)
		var fill := clampf(float(duel.meter[p]) / 100.0, 0.0, 1.0)
		if fill > 0.05:
			Art.poly(self, Art.rrect_pts(Rect2(bar.position, Vector2(bar.size.x * fill, bar.size.y)), 9), Art.GOLD, Art.INK, 0.0)
		for c in int(DB.duel.get("meter", {}).get("max_charges", 3)):
			var lit := c < int(duel.charges[p])
			var px := bar.position.x + bar.size.x + 22.0 + c * 26.0
			if left and k != "split":
				px = bar.position.x - 22.0 - c * 26.0
			Art.circle(self, Vector2(px, bar.position.y + 9.0), 10.0, Art.GOLD if lit else Color("8a7a6a"), Art.INK, 3.0)
	# banners
	var by_y := 420.0
	for b in banners:
		var a := clampf(2.0 - float(b["t"]) * 1.2, 0.0, 1.0)
		var sc := 1.0 + 0.3 * maxf(0.0, 0.25 - float(b["t"])) * 4.0
		var bx := vp.x / 2.0
		if k == "split":
			bx = vp.x / 4.0 + vp.x / 2.0 * (1 - int(b["by"]))
		var c: Color = b["col"]
		c.a = a
		_t(Vector2(bx, by_y), str(b["text"]), int(54 * sc), c, 14)
		if str(b["pid"]) != "" and a > 0.1:
			Art.circle(self, Vector2(bx, by_y - 100.0), 46.0, Color(1, 1, 1, a), Art.INK, 5.0)
			Art2.powerup_icon(self, str(DB.powerups.get(str(b["pid"]), {}).get("icon", "")), Vector2(bx, by_y - 100.0), 44.0)
		by_y += 70.0
	# tutorial tip
	if tip_t > 0.0 and tip_text != "":
		var fs := 30
		var tw := minf(vp.x - 200.0, font.get_string_size(tip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 60.0)
		var r := Rect2(vp.x / 2.0 - tw / 2.0, 470.0, tw, 64.0)
		Art.poly(self, Art.rrect_pts(r, 30), Color(1, 0.97, 0.92, minf(1.0, tip_t)), Art.GOLD, 5.0)
		draw_string(font, Vector2(r.position.x + 30.0, r.position.y + 42.0), tip_text, HORIZONTAL_ALIGNMENT_LEFT, tw - 60.0, fs, Color(Art.INK, minf(1.0, tip_t)))
	# emote bubbles
	for e in bubbles:
		var me := int(e["by"]) == 0
		var pos := Vector2(560.0, 64.0) if me else Vector2((16.0 if left else vp.x - 1920.0 * 0.2 - 16.0) + 190.0, 120.0)
		if left and me:
			pos.x = vp.x - 560.0
		var tw := font.get_string_size(str(e["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x + 40.0
		var r := Rect2(pos - Vector2(tw / 2.0, 30), Vector2(tw, 56))
		Art.poly(self, Art.rrect_pts(r, 26), Color.WHITE)
		_t(Vector2(pos.x, pos.y + 10.0), str(e["text"]), 32, Art.INK, 0)
