class_name ReplaysScreen
extends Control
## Last 10 duels, replayed exactly from their recorded actions.

var app


func _init(app_ref) -> void:
	app = app_ref


func _ready() -> void:
	var v := UI.scaffold(self, DB.text("replays"), func() -> void: app.show_duel_menu())
	var list: Array = Save.data.get("replays", [])
	if list.is_empty():
		v.add_child(UI.label(DB.text("no_replays"), 32, Color("7a5a3a")))
		return
	for r in list:
		var names: Array = r.get("names", ["", ""])
		var scores: Array = r.get("scores", [0, 0])
		var txt := "%s %d  –  %d %s   ·   %s" % [str(names[0]), int(scores[0]), int(scores[1]), str(names[1]), str(r.get("date", "")).substr(0, 16)]
		var b := UI.button(txt, UI.CREAM, Vector2(1200, 90), 28)
		b.pressed.connect(func() -> void:
			var data: Dictionary = DB.load_json(str(r["file"]))
			if not data.is_empty():
				app.start_duel({"kind": "replay", "replay": data, "rest": str(data.get("rest", "burger_shack"))})
		)
		v.add_child(b)
