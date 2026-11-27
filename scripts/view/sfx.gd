extends Node
## Autoload "Sfx": placeholder audio, synthesized at startup on a thread so the
## project needs no sound files. Replace any entry in `streams` with a loaded
## .ogg later (same name) and the rest of the game keeps working.

signal loaded_now

const RATE := 22050
enum Wave { SINE, SQUARE, TRI, SAW }

var streams: Dictionary = {}
var loaded := false
var _pool: Array = []
var _loops: Dictionary = {}
var _music: AudioStreamPlayer
var _want_music := false
var _thread: Thread
var _b := PackedFloat32Array()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = -9.0
	add_child(_music)
	for n in ["sizzle_loop", "bubble_loop"]:
		var lp := AudioStreamPlayer.new()
		lp.volume_db = -60.0
		add_child(lp)
		_loops[n] = lp
	if OS.has_feature("web") or not OS.has_feature("threads"):
		# Web builds are single-threaded: generate on the main thread during the splash.
		get_tree().create_timer(0.3).timeout.connect(_generate_all)
	else:
		_thread = Thread.new()
		_thread.start(_generate_all)


func _exit_tree() -> void:
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()


# ---- public API -----------------------------------------------------------

func play(sound: String, pitch: float = 1.0, vol_db: float = 0.0) -> void:
	if not loaded or not Save.setting("sfx"):
		return
	var st = streams.get(sound)
	if st == null:
		return
	var player: AudioStreamPlayer = _pool[0]
	for p in _pool:
		if not p.playing:
			player = p
			break
	player.stream = st
	player.pitch_scale = clampf(pitch, 0.25, 4.0)
	player.volume_db = vol_db
	player.play()


## level 0..1, where 0 stops the loop.
func set_loop(sound: String, level: float) -> void:
	var lp: AudioStreamPlayer = _loops.get(sound)
	if lp == null or not loaded:
		return
	if level <= 0.01 or not Save.setting("sfx"):
		if lp.playing:
			lp.stop()
		return
	lp.volume_db = linear_to_db(clampf(level, 0.0, 1.0)) - 6.0
	if not lp.playing:
		lp.play()


func stop_loops() -> void:
	for n in _loops:
		set_loop(n, 0.0)


func play_music() -> void:
	_want_music = true
	if not loaded or not Save.setting("music"):
		return
	if _music.stream == null:
		_music.stream = streams.get("music")
	_music.stream_paused = false
	_music.pitch_scale = 1.0
	if not _music.playing:
		_music.play()


func stop_music() -> void:
	_want_music = false
	_music.stop()


func pause_music(paused: bool) -> void:
	_music.stream_paused = paused


## Faster music in the final seconds (rate 1.0 = normal).
func set_music_tempo(rate: float) -> void:
	_music.pitch_scale = clampf(rate, 0.5, 2.0)


func refresh_settings() -> void:
	if not Save.setting("music"):
		_music.stop()
	elif _want_music:
		play_music()
	if not Save.setting("sfx"):
		stop_loops()


func vibrate(ms: int) -> void:
	if Save.setting("vibration"):
		Input.vibrate_handheld(ms)


# ---- synthesis (runs on a worker thread) ---------------------------------

func _generate_all() -> void:
	var s: Dictionary = {}
	_begin(0.06)
	_tone(0.0, 700.0, 900.0, 0.06, Wave.TRI, 0.35)
	s["tap"] = _end()
	_begin(0.16)
	_tone(0.0, 180.0, 80.0, 0.14, Wave.SINE, 0.7)
	_noise(0.0, 0.06, 0.25, 0.08, 0.0, 1.0, 3)
	s["thud"] = _end()
	_begin(0.11)
	_tone(0.0, 620.0, 280.0, 0.1, Wave.SINE, 0.55)
	s["plop"] = _end()
	_begin(0.11)
	_tone(0.0, 520.0, 1040.0, 0.1, Wave.TRI, 0.45)
	s["pickup"] = _end()
	_begin(0.6)
	_noise(0.0, 0.55, 0.45, 0.9, 0.35, 1.2, 11)
	_tone(0.0, 210.0, 120.0, 0.08, Wave.SINE, 0.3)
	s["sizzle_start"] = _end()
	_begin(0.75)
	_noise(0.0, 0.7, 0.55, 0.35, 0.0, 1.5, 12)
	s["fry_in"] = _end()
	_begin(1.6)
	_pour(1.5)
	s["pour"] = _end()
	_begin(0.08)
	_tone(0.0, 1250.0, 1250.0, 0.07, Wave.SINE, 0.35)
	s["tick"] = _end()
	_begin(0.5)
	_tone(0.0, 1568.0, 1568.0, 0.5, Wave.SINE, 0.32)
	_tone(0.0, 3920.0, 3920.0, 0.25, Wave.SINE, 0.1)
	s["ding"] = _end()
	_begin(0.9)
	_noise(0.0, 0.05, 0.35, 1.0, 0.8, 1.0, 21)
	_tone(0.06, 1568.0, 1568.0, 0.7, Wave.SINE, 0.3)
	_tone(0.06, 4327.0, 4327.0, 0.3, Wave.SINE, 0.08)
	_tone(0.16, 2093.0, 2093.0, 0.7, Wave.SINE, 0.3)
	_tone(0.16, 5776.0, 5776.0, 0.3, Wave.SINE, 0.08)
	s["kaching"] = _end()
	_begin(0.3)
	_tone(0.0, 200.0, 200.0, 0.1, Wave.SQUARE, 0.18)
	_tone(0.12, 150.0, 150.0, 0.16, Wave.SQUARE, 0.18)
	s["wrong"] = _end()
	_begin(0.8)
	_tone(0.0, 1318.0, 1318.0, 0.45, Wave.SINE, 0.25)
	_tone(0.16, 1046.0, 1046.0, 0.6, Wave.SINE, 0.25)
	s["doorbell"] = _end()
	_begin(0.6)
	_tone(0.0, 150.0, 95.0, 0.5, Wave.SAW, 0.18)
	_tone(0.0, 153.0, 97.0, 0.5, Wave.SAW, 0.12)
	_noise(0.0, 0.3, 0.25, 0.1, 0.0, 1.0, 5)
	s["hmpf"] = _end()
	_begin(0.2)
	_tone(0.0, 880.0, 880.0, 0.07, Wave.SQUARE, 0.12)
	_tone(0.1, 880.0, 880.0, 0.07, Wave.SQUARE, 0.12)
	s["warn"] = _end()
	_begin(0.55)
	for k in 3:
		_tone(k * 0.11, 520.0 if k % 2 == 0 else 620.0, 520.0 if k % 2 == 0 else 620.0, 0.09, Wave.SQUARE, 0.14)
	_noise(0.0, 0.45, 0.2, 1.0, 0.5, 1.0, 8)
	s["burnt"] = _end()
	_begin(0.25)
	_noise(0.0, 0.2, 0.45, 0.3, 0.0, 1.0, 9)
	_tone(0.0, 140.0, 70.0, 0.15, Wave.SINE, 0.45)
	s["trash"] = _end()
	_begin(0.35)
	_tone(0.0, 1046.0, 1568.0, 0.25, Wave.SINE, 0.3)
	_tone(0.05, 2637.0, 2637.0, 0.25, Wave.SINE, 0.08)
	s["star"] = _end()
	_begin(1.6)
	var notes := [523.0, 659.0, 784.0, 1046.0, 1318.0]
	for k in notes.size():
		_tone(k * 0.11, float(notes[k]), float(notes[k]), 0.22, Wave.TRI, 0.3)
	for f in [1046.0, 1318.0, 1568.0]:
		_tone(0.62, float(f), float(f), 0.9, Wave.TRI, 0.2)
	s["win"] = _end()
	_begin(1.3)
	var down := [392.0, 330.0, 262.0, 196.0]
	for k in down.size():
		_tone(k * 0.2, float(down[k]), float(down[k]) * 0.97, 0.3, Wave.TRI, 0.3)
	s["lose"] = _end()
	_begin(1.5)
	_sizzle_loop(1.5)
	s["sizzle_loop"] = _end(true)
	_begin(1.2)
	_bubble_loop(1.2)
	s["bubble_loop"] = _end(true)
	s["music"] = _music_loop()
	call_deferred("_on_generated", s)


func _on_generated(s: Dictionary) -> void:
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
	streams = s
	for n in _loops:
		var lp: AudioStreamPlayer = _loops[n]
		lp.stream = streams.get(n)
	loaded = true
	loaded_now.emit()
	if _want_music:
		play_music()


func _begin(dur: float) -> void:
	_b = PackedFloat32Array()
	_b.resize(int(dur * RATE))
	_b.fill(0.0)


func _end(loop: bool = false) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(_b.size() * 2)
	for i in _b.size():
		bytes.encode_s16(i * 2, int(clampf(_b[i], -1.0, 1.0) * 32000.0))
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = _b.size()
	return w


func _tone(start: float, f0: float, f1: float, dur: float, wave: int, vol: float) -> void:
	var i0 := int(start * RATE)
	var n := maxi(1, int(dur * RATE))
	var att := maxi(1, int(0.004 * RATE))
	var phase := 0.0
	for i in n:
		var idx := i0 + i
		if idx >= _b.size():
			break
		var u := float(i) / float(n)
		phase += (f0 + (f1 - f0) * u) / RATE
		var ph := phase - floorf(phase)
		var x := 0.0
		match wave:
			Wave.SINE:
				x = sin(TAU * ph)
			Wave.SQUARE:
				x = 1.0 if ph < 0.5 else -1.0
			Wave.TRI:
				x = 4.0 * absf(ph - 0.5) - 1.0
			_:
				x = 2.0 * ph - 1.0
		var env := minf(1.0, float(i) / float(att)) * (1.0 - u) * (1.0 - u)
		_b[idx] += x * env * vol


## lp: 0..1 one-pole lowpass amount (1 = none). hp: 0..1 highpass amount.
func _noise(start: float, dur: float, vol: float, lp: float, hp: float, env_pow: float, seed_v: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var i0 := int(start * RATE)
	var n := maxi(1, int(dur * RATE))
	var low := 0.0
	var low2 := 0.0
	for i in n:
		var idx := i0 + i
		if idx >= _b.size():
			break
		low += lp * ((r.randf() * 2.0 - 1.0) - low)
		var y := low
		if hp > 0.0:
			low2 += hp * (y - low2)
			y -= low2
		var u := float(i) / float(n)
		var env := pow(1.0 - u, env_pow) if env_pow > 0.0 else 1.0
		_b[idx] += y * vol * env * minf(1.0, float(i) / 60.0)


func _pour(dur: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 31
	var n := int(dur * RATE)
	var low := 0.0
	for i in n:
		if i >= _b.size():
			break
		var u := float(i) / float(n)
		var a := 0.05 + 0.25 * u
		low += a * ((r.randf() * 2.0 - 1.0) - low)
		var env := minf(1.0, u * 12.0) * minf(1.0, (1.0 - u) * 6.0)
		_b[i] += low * 0.9 * env


func _sizzle_loop(dur: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 41
	var n := int(dur * RATE)
	var low := 0.0
	for i in n:
		var w := r.randf() * 2.0 - 1.0
		low += 0.35 * (w - low)
		var crackle := 1.0 + (3.0 if r.randf() < 0.002 else 0.0)
		_b[i] += (w - low) * 0.35 * crackle


func _bubble_loop(dur: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 51
	var n := int(dur * RATE)
	var low := 0.0
	for i in n:
		low += 0.06 * ((r.randf() * 2.0 - 1.0) - low)
		var trem := 0.5 + 0.5 * sin(TAU * 7.0 * float(i) / RATE)
		_b[i] += low * 1.6 * trem
	for k in 9:
		_tone(r.randf() * (dur - 0.05), r.randf_range(280.0, 520.0), r.randf_range(600.0, 900.0), 0.04, Wave.SINE, 0.15)


## Cheerful diner loop: I-vi-IV-V, 8 bars at 124 BPM.
func _music_loop() -> AudioStreamWAV:
	var step := 60.0 / 124.0 / 4.0
	var bars := 8
	_begin(step * 16.0 * bars)
	var prog := [[60, 64, 67], [57, 60, 64], [53, 57, 60], [55, 59, 62]]
	var mel := [0, 2, 1, 2, 0, 1, 2, 1]
	for bar in bars:
		var ch: Array = prog[bar % 4]
		for s in 16:
			var t0 := float(bar * 16 + s) * step
			if s == 0 or s == 8 or (bar % 2 == 1 and s == 11):
				_tone(t0, 150.0, 45.0, 0.18, Wave.SINE, 0.7)
			if s == 4 or s == 12:
				_noise(t0, 0.12, 0.3, 0.6, 0.2, 2.0, bar * 16 + s)
			if s % 2 == 0:
				_noise(t0, 0.03 if s % 4 == 0 else 0.07, 0.1, 1.0, 0.7, 2.0, 99 + s)
			if s in [0, 3, 6, 8, 10, 11, 14]:
				var root := int(ch[0]) - 24 + (12 if s == 10 or s == 14 else 0)
				_tone(t0, _mtof(root), _mtof(root), step * 1.7, Wave.TRI, 0.36)
			if s in [2, 6, 10, 14]:
				for nn in ch:
					_tone(t0, _mtof(int(nn)), _mtof(int(nn)), step * 0.9, Wave.SQUARE, 0.035)
			if s in [0, 3, 5, 8, 12, 14]:
				var note := int(ch[int(mel[(s + bar) % 8]) % 3]) + 12
				_tone(t0, _mtof(note), _mtof(note), step * 1.5, Wave.TRI, 0.12)
	return _end(true)


func _mtof(m: int) -> float:
	return 440.0 * pow(2.0, float(m - 69) / 12.0)
