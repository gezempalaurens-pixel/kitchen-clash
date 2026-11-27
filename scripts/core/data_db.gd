extends Node
## Autoload "DB": loads every JSON data file once.
## Recipes, appliances, customers, restaurants, levels and balance values live
## in res://data so designers can tune them without touching code.

var balance: Dictionary = {}
var recipes: Dictionary = {}
var ingredients: Dictionary = {}
var appliances: Dictionary = {}
var customer_types: Dictionary = {}
var looks: Dictionary = {}
var restaurants: Dictionary = {}
var strings: Dictionary = {}
var bots: Dictionary = {}
var powerups: Dictionary = {}
var duel: Dictionary = {}
var _levels_cache: Dictionary = {}


func _ready() -> void:
	balance = load_json("res://data/balance.json")
	var r: Dictionary = load_json("res://data/recipes.json")
	recipes = r.get("recipes", {})
	ingredients = r.get("ingredients", {})
	appliances = load_json("res://data/appliances.json")
	var c: Dictionary = load_json("res://data/customers.json")
	customer_types = c.get("types", {})
	looks = c.get("looks", {})
	restaurants = load_json("res://data/restaurants.json")
	strings = load_json("res://data/strings.json")
	bots = load_json("res://data/bots.json")
	powerups = load_json("res://data/powerups.json") if FileAccess.file_exists("res://data/powerups.json") else {}
	duel = load_json("res://data/duel.json") if FileAccess.file_exists("res://data/duel.json") else {}


static func load_json(path: String) -> Dictionary:
	if path == "" or not FileAccess.file_exists(path):
		push_error("Databestand ontbreekt: %s" % path)
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Kan %s niet openen" % path)
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Ongeldige JSON in %s" % path)
		return {}
	return parsed


func levels_for(restaurant_id: String) -> Array:
	if not _levels_cache.has(restaurant_id):
		var rest: Dictionary = restaurants.get(restaurant_id, {})
		var data: Dictionary = load_json(str(rest.get("levels_file", "")))
		_levels_cache[restaurant_id] = data.get("levels", [])
	return _levels_cache[restaurant_id]


func level(restaurant_id: String, level_id: int) -> Dictionary:
	for l in levels_for(restaurant_id):
		if int(l.get("id", 0)) == level_id:
			return l
	return {}


## Localized UI string from strings.json.
func text(key: String) -> String:
	var entry = strings.get(key)
	if typeof(entry) != TYPE_DICTIONARY:
		return key
	return str(entry.get(Save.lang(), entry.get("nl", key)))


## Localized list (for example the loading tips).
func text_list(key: String) -> Array:
	var entry = strings.get(key)
	if typeof(entry) != TYPE_DICTIONARY:
		return []
	var v = entry.get(Save.lang(), entry.get("nl", []))
	return v if typeof(v) == TYPE_ARRAY else []


## Localized value from a {"nl": "...", "en": "..."} dictionary in the data.
func loc(d) -> String:
	if typeof(d) == TYPE_DICTIONARY:
		return str(d.get(Save.lang(), d.get("nl", "")))
	return str(d)
