class_name UI
extends RefCounted
## Shared look for menus: chunky rounded buttons with a thick outline and a
## hard drop shadow, matching the cartoon art in the kitchen.

const INK := Color("3a2418")
const CREAM := Color("fff8ea")
const GOLD := Color("ffc928")
const RED := Color("e8433a")
const BLUE := Color("2f7fd8")
const GREEN := Color("43c043")
const GREY := Color("cfc6bb")

static var _font: Font = null
static var _theme: Theme = null


static func font() -> Font:
	if _font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Arial Rounded MT Bold", "Nunito", "Trebuchet MS", "Verdana", "sans-serif"])
		sf.font_weight = 800
		_font = sf
	return _font


static func box(bg: Color, radius: int = 24, border: int = 5, drop: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = INK
	sb.shadow_color = INK
	sb.shadow_size = 1
	sb.shadow_offset = Vector2(0, drop)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	sb.anti_aliasing = true
	return sb


## Keyboard/gamepad focus ring: outline only, never covers the label.
static func focus_box() -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.set_corner_radius_all(28)
	f.set_border_width_all(5)
	f.border_color = Color.WHITE
	f.set_expand_margin_all(6)
	f.shadow_size = 0
	return f


static func reset_theme() -> void:
	_theme = null


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var th := Theme.new()
	th.default_font = font()
	th.default_font_size = 43 if Save.setting("big_text") else 36
	_style_button(th, "Button", GOLD)
	th.set_color("font_color", "Label", INK)
	th.set_color("font_outline_color", "Label", INK)
	th.set_stylebox("panel", "PanelContainer", box(CREAM, 32, 6, 12))
	th.set_constant("separation", "VBoxContainer", 18)
	th.set_constant("separation", "HBoxContainer", 18)
	th.set_color("font_color", "CheckButton", INK)
	th.set_color("font_hover_color", "CheckButton", INK)
	th.set_color("font_pressed_color", "CheckButton", INK)
	th.set_color("font_hover_pressed_color", "CheckButton", INK)
	th.set_color("font_focus_color", "CheckButton", INK)
	_theme = th
	return th


static func _style_button(th: Theme, type: String, col: Color) -> void:
	th.set_stylebox("normal", type, box(col))
	th.set_stylebox("hover", type, box(col.lightened(0.12)))
	th.set_stylebox("pressed", type, box(col.darkened(0.08), 24, 5, 2))
	th.set_stylebox("disabled", type, box(GREY))
	th.set_stylebox("focus", type, focus_box())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		th.set_color(c, type, INK)
	th.set_color("font_disabled_color", type, Color(INK, 0.45))


static func button(text: String, col: Color = GOLD, min_size: Vector2 = Vector2(320, 100), font_size: int = 38) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_stylebox_override("normal", box(col))
	b.add_theme_stylebox_override("hover", box(col.lightened(0.12)))
	b.add_theme_stylebox_override("pressed", box(col.darkened(0.08), 24, 5, 2))
	b.add_theme_stylebox_override("focus", focus_box())
	b.add_theme_stylebox_override("disabled", box(GREY))
	b.add_theme_font_size_override("font_size", font_size)
	var light := col.get_luminance() < 0.45
	if light:
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(c, Color.WHITE)
		b.add_theme_constant_override("outline_size", 8)
		b.add_theme_color_override("font_outline_color", INK)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func() -> void: Sfx.play("tap"))
	return b


static func label(text: String, size: int = 36, col: Color = INK, outline: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


## Full-screen dimmed overlay with a centered panel; returns the VBox to fill.
static func modal(parent: Node) -> VBoxContainer:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = theme()
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.2, 0.3, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 30)
	panel.add_child(margin)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.custom_minimum_size = Vector2(620, 0)
	margin.add_child(v)
	return v


## Standard screen layout: backdrop, title, scrollable centred column and a
## back button. Returns the column to fill.
static func scaffold(screen: Control, title: String, back: Callable = Callable()) -> VBoxContainer:
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.theme = theme()
	screen.add_child(Backdrop.new())
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 60)
	margin.add_theme_constant_override("margin_top", 90)
	margin.add_theme_constant_override("margin_bottom", 30)
	screen.add_child(margin)
	var outer := VBoxContainer.new()
	margin.add_child(outer)
	var head := HBoxContainer.new()
	outer.add_child(head)
	if back.is_valid():
		var b := button(DB.text("back"), BLUE, Vector2(200, 84), 30)
		b.pressed.connect(back)
		head.add_child(b)
	var t := label(title, 72, RED, 18)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var wallet := label("%d  ·  %d %s  ·  %d %s" % [Save.coins(), Save.gems(), DB.text("gems"), int(Save.data["keys"]), DB.text("keys")], 28, GOLD, 8)
	head.add_child(wallet)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(v)
	return v


## A cream card panel with a vertical box inside.
static func card(parent: Control, min_size: Vector2 = Vector2(0, 0)) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = min_size
	parent.add_child(panel)
	var m := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(side, 20)
	panel.add_child(m)
	var v := VBoxContainer.new()
	m.add_child(v)
	return v


## Toggle-style chip button.
static func chip(text: String, on: bool, min_size: Vector2 = Vector2(220, 76)) -> Button:
	var b := button(text, GOLD if on else CREAM, min_size, 26)
	b.toggle_mode = true
	b.button_pressed = on
	return b


static func set_chip(b: Button, on: bool) -> void:
	var col := GOLD if on else CREAM
	b.add_theme_stylebox_override("normal", box(col))
	b.add_theme_stylebox_override("hover", box(col.lightened(0.12)))
	b.add_theme_stylebox_override("pressed", box(col.darkened(0.08), 24, 5, 2))
