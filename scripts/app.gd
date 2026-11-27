extends Node
## Root of main.tscn: switches between screens. Screens are built in code.

var current: Node = null
var ui_layer: CanvasLayer


func _ready() -> void:
	# A dedicated-server export (or "-- --server") runs the duel server instead.
	if OS.has_feature("dedicated_server") or OS.get_cmdline_user_args().has("--server"):
		get_tree().change_scene_to_file.call_deferred("res://server/server.tscn")
		return
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 1
	add_child(ui_layer)
	Net.app = self
	if OS.has_feature("mobile") or OS.has_feature("web"):
		add_child(RotateHint.new())
	show_splash()


func _swap(n: Node) -> void:
	if current != null:
		current.queue_free()
	current = n
	if n is Control:
		ui_layer.add_child(n)
	else:
		add_child(n)


func _quiet() -> void:
	Sfx.stop_music()
	Sfx.stop_loops()
	Sfx.set_music_tempo(1.0)


func show_splash() -> void:
	_swap(SplashScreen.new(self))


func show_menu() -> void:
	_quiet()
	_swap(MenuScreen.new(self))


func show_map() -> void:
	_quiet()
	_swap(MapScreen.new(self))


func show_levels(rest_id: String = "burger_shack") -> void:
	_quiet()
	_swap(LevelSelectScreen.new(self, rest_id))


func show_upgrades(rest_id: String = "burger_shack") -> void:
	_swap(UpgradeScreen.new(self, rest_id))


func start_level(rest_id: String, level_id: int) -> void:
	var lvl: Dictionary = DB.level(rest_id, level_id)
	if str(lvl.get("type", "solo")) == "duel":
		var pools: Array = DB.powerups.keys()
		pools.shuffle()
		var bot := str(lvl.get("bot", "leerling"))
		start_duel({"kind": "level", "rest": rest_id, "level_id": level_id, "mode": str(lvl.get("mode", "quick")),
			"seed": int(lvl.get("seed", 1)), "bot": bot, "margin": lvl.get("goals", {}).get("margin", [1, 40, 100]),
			"names": [str(Save.data["name"]), "Bot " + DB.loc(DB.bots.get(bot, {}).get("name", {}))],
			"loadouts": [DB.duel.get("default_loadout", []).duplicate(), pools.slice(0, 3)], "upgrades": true})
		return
	_swap(GameScreen.new(self, rest_id, level_id))


func show_duel_menu() -> void:
	_quiet()
	_swap(DuelMenuScreen.new(self))


func show_pre_duel(cfg: Dictionary) -> void:
	_swap(PreDuelScreen.new(self, cfg))


func start_duel(cfg: Dictionary) -> void:
	_quiet()
	_swap(DuelScreen.new(self, cfg))


func show_matchmaking(cfg: Dictionary) -> void:
	_quiet()
	_swap(MatchmakingScreen.new(self, cfg))


func show_cup(result: Dictionary = {}) -> void:
	_quiet()
	_swap(CupScreen.new(self, result))


func show_replays() -> void:
	_swap(ReplaysScreen.new(self))


func show_shop(tab: String = "shop") -> void:
	_swap(ShopScreen.new(self, tab))


func show_profile(tab: String = "profile") -> void:
	_swap(ProfileScreen.new(self, tab))


func show_settings() -> void:
	_swap(SettingsScreen.new(self))
