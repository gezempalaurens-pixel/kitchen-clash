extends Node
## Autoload "Save": everything the player owns and has done, stored locally in
## user://save.json. export_blob()/import_blob() are the hook for cloud save;
## the online server also keeps rating and leaderboard data on its side.

const PATH := "user://save.json"
const VERSION := 2

var data: Dictionary = {}


func _ready() -> void:
	load_game()


func default_data() -> Dictionary:
	return {
		"version": VERSION,
		"player_id": _new_id(),
		"name": "Chef %d" % (randi() % 9000 + 1000),
		"coins": 0, "gems": 10, "xp": 0, "level": 1, "keys": 0,
		"avatar": {"skin": 1, "hair": 0, "style": 0, "hat": "#ffffff", "apron": "#ffffff", "acc": ""},
		"levels": {},
		"upgrades": {},
		"cosmetics": {"owned": ["hat_white", "apron_white", "skin_classic"], "hat": "hat_white", "apron": "apron_white", "kitchen": "skin_classic", "acc": ""},
		"loadout": [],
		"chests": [],
		"stats": {"duels": 0, "wins": 0, "losses": 0, "draws": 0, "max_combo": 0, "served": 0, "rest_plays": {}, "cups_won": 0},
		"rating": 1000, "season": 0, "best_rating": 1000,
		"daily": {"day": "", "streak": 0, "claimed_day": "", "quests_day": "", "quests": []},
		"pass": {"season": 0, "xp": 0, "free": [], "premium": [], "has_premium": false},
		"friends": [], "club": "", "recent": [],
		"replays": [],
		"cup": {},
		"settings": {"music": true, "sfx": true, "vibration": true, "lang": "nl", "colorblind": false,
			"reduce_flash": false, "big_text": false, "left_handed": false, "quality": "high",
			"upgrades_casual": true, "server": ""},
		"cloud": {"last_sync": 0, "dirty": false},
	}


func _new_id() -> String:
	var r := RandomNumberGenerator.new()
	r.randomize()
	var s := ""
	for i in 16:
		s += "0123456789abcdef"[r.randi_range(0, 15)]
	return s


func load_game() -> void:
	data = default_data()
	if not FileAccess.file_exists(PATH):
		save_game()
		return
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		_merge(data, parsed)
	data["version"] = VERSION


func save_game(mark_dirty: bool = true) -> void:
	if mark_dirty:
		data["cloud"]["dirty"] = true
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		push_error("Opslaan mislukt: %s" % PATH)
		return
	f.store_string(JSON.stringify(data, "\t"))


func _merge(into: Dictionary, src: Dictionary) -> void:
	for k in src:
		if typeof(src[k]) == TYPE_DICTIONARY and typeof(into.get(k)) == TYPE_DICTIONARY:
			_merge(into[k], src[k])
		else:
			into[k] = src[k]


# ---- settings -------------------------------------------------------------

func lang() -> String:
	return str(data.get("settings", {}).get("lang", "nl"))


func setting(key: String) -> bool:
	var v = data["settings"].get(key, false)
	return v if typeof(v) == TYPE_BOOL else false


func set_setting(key: String, value) -> void:
	data["settings"][key] = value
	save_game()


# ---- wallet ---------------------------------------------------------------

func coins() -> int:
	return int(data.get("coins", 0))


func gems() -> int:
	return int(data.get("gems", 0))


func add_coins(n: int) -> void:
	data["coins"] = maxi(0, coins() + n)


func spend(coins_cost: int, gems_cost: int = 0) -> bool:
	if coins() < coins_cost or gems() < gems_cost:
		return false
	data["coins"] = coins() - coins_cost
	data["gems"] = gems() - gems_cost
	save_game()
	return true


# ---- solo progress --------------------------------------------------------

func level_record(rest: String, id: int) -> Dictionary:
	var r: Dictionary = data["levels"].get(rest, {})
	return r.get(str(id), {})


func level_stars(rest: String, id: int) -> int:
	return int(level_record(rest, id).get("stars", 0))


func total_stars(rest: String = "") -> int:
	var n := 0
	for r in data["levels"]:
		if rest != "" and r != rest:
			continue
		for k in data["levels"][r]:
			n += int(data["levels"][r][k].get("stars", 0))
	return n


func record_level(rest: String, id: int, stars: int, score: int, coins_earned: int) -> void:
	if not data["levels"].has(rest):
		data["levels"][rest] = {}
	var key := str(id)
	var prev: Dictionary = data["levels"][rest].get(key, {"stars": 0, "best": 0})
	data["levels"][rest][key] = {
		"stars": maxi(int(prev.get("stars", 0)), stars),
		"best": maxi(int(prev.get("best", 0)), score),
	}
	add_coins(coins_earned)
	var plays: Dictionary = data["stats"]["rest_plays"]
	plays[rest] = int(plays.get(rest, 0)) + 1
	save_game()


func is_unlocked(rest: String, id: int) -> bool:
	if id <= 1:
		return true
	return level_stars(rest, id - 1) > 0


func restaurant_unlocked(rest: String) -> bool:
	return total_stars() >= int(DB.restaurants.get(rest, {}).get("unlock_stars", 0))


# ---- upgrades -------------------------------------------------------------

func upgrade_level(rest: String, group: String, id: String) -> int:
	var r: Dictionary = data["upgrades"].get(rest, {})
	return int(r.get(group, {}).get(id, 1 if group != "interior" else 0))


func set_upgrade(rest: String, group: String, id: String, lvl: int) -> void:
	if not data["upgrades"].has(rest):
		data["upgrades"][rest] = {}
	if not data["upgrades"][rest].has(group):
		data["upgrades"][rest][group] = {}
	data["upgrades"][rest][group][id] = lvl
	save_game()


# ---- cosmetics ------------------------------------------------------------

func owns(cid: String) -> bool:
	return data["cosmetics"]["owned"].has(cid)


func grant(cid: String) -> void:
	if not owns(cid):
		data["cosmetics"]["owned"].append(cid)


func equip(cid: String) -> void:
	var c: Dictionary = Meta.cosmetic(cid)
	var slot := str(c.get("slot", ""))
	if slot == "" or not owns(cid):
		return
	data["cosmetics"][slot] = cid
	var col := str(c.get("color", ""))
	if slot == "hat":
		data["avatar"]["hat"] = col
	elif slot == "apron":
		data["avatar"]["apron"] = col
	elif slot == "acc":
		data["avatar"]["acc"] = str(c.get("acc", ""))
	save_game()


func equipped_skin() -> Dictionary:
	if not is_inside_tree():
		return {}
	return Meta.cosmetic(str(data["cosmetics"].get("kitchen", ""))).get("colors", {})


# ---- cloud hook -----------------------------------------------------------

func export_blob() -> String:
	return JSON.stringify(data)


func import_blob(blob: String) -> bool:
	var parsed = JSON.parse_string(blob)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	data = default_data()
	_merge(data, parsed)
	data["cloud"]["dirty"] = false
	data["cloud"]["last_sync"] = Time.get_unix_time_from_system()
	save_game(false)
	return true
