class_name SplashScreen
extends Control
## Splash + loading screen with a cooking tip while the audio is generated.

var app
var elapsed := 0.0
var spinner: Control


func _init(app_ref) -> void:
	app = app_ref


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.theme()
	add_child(Backdrop.new())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(v)
	v.add_child(UI.label(DB.text("title"), 120, Color("e8433a"), 22))
	v.add_child(UI.label(DB.text("subtitle"), 56, Color("2f7fd8"), 14))
	var tips: Array = DB.text_list("tips")
	var tip := UI.label(str(tips[randi() % tips.size()]) if tips.size() > 0 else "", 30, Art.INK)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size = Vector2(900, 0)
	v.add_child(tip)
	v.add_child(UI.label(DB.text("loading"), 30, Color("7a5a3a")))


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed > 1.6 and Sfx.loaded:
		set_process(false)
		app.show_menu()
