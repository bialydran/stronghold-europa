extends Node

const MatchScene = preload("res://dd_match.gd")
const Trial = preload("res://earth.gd")
const Art = preload("res://heraldry.gd")
const GOLD = Art.GOLD
const IVORY = Art.PAPER
const PANEL = Color("071229ee")

var ui := CanvasLayer.new()
var world: Node
var menu := true
var body := SystemFont.new()
var bold := FontVariation.new()


func _ready() -> void:
	bold.base_font = Art.FONT
	bold.variation_embolden = 0.55
	body.font_names = ["Segoe UI", "Arial"]
	body.font_weight = 600
	add_child(ui)
	show_menu()


func clear() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if world != null:
		remove_child(world)
		world.queue_free()
		world = null
	for child in ui.get_children():
		ui.remove_child(child)
		child.queue_free()


func label(s: String, x: float, y: float, w: float, h: float, n: int, c: Color = IVORY, parent: Node = ui, serif: bool = false) -> Label:
	var l := Label.new()
	parent.add_child(l)
	l.text = s
	l.add_theme_font_override("font", (bold if n < 32 else Art.FONT) if serif else body)
	l.add_theme_font_size_override("font_size", n)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_shadow_color", Color("010617ec"))
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 4 if serif else 2)
	l.position = Vector2(x, y)
	l.size = Vector2(w, h)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func button(s: String, x: float, y: float, w: float, fn: Callable, parent: Node = ui, focus: bool = false) -> Button:
	var b := Button.new()
	parent.add_child(b)
	b.position = Vector2(x, y)
	b.size = Vector2(w, 56)
	b.text = s
	b.add_theme_font_override("font", bold)
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_color_override("font_color", IVORY)
	b.add_theme_color_override("font_outline_color", Color("081329a0"))
	b.add_theme_constant_override("outline_size", 4)
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		b.add_theme_color_override("font_" + state + "_color", GOLD)
	var mark := ColorRect.new()
	b.add_child(mark)
	mark.color = GOLD
	mark.size = Vector2(12, 12)
	mark.position = Vector2((w - bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x) / 2 - 28, 19)
	mark.rotation = PI / 4
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.hide()
	b.focus_entered.connect(mark.show)
	b.focus_exited.connect(mark.hide)
	b.mouse_entered.connect(b.grab_focus)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(fn)
	if focus:
		b.grab_focus()
	return b


func rule(x: float, y: float, parent: Node = ui) -> void:
	var r := Art.new()
	r.ornament = true
	r.position = Vector2(x, y)
	parent.add_child(r)


func show_menu() -> void:
	clear()
	menu = true
	var art := TextureRect.new()
	ui.add_child(art)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.texture = preload("res://assets/dusk.png")
	art.size = Vector2(1440, 810)
	rule(720, 104)
	label("S T R O N G H O L D", 300, 132, 840, 85, 62, IVORY, ui, true)
	label("E U R O P A", 300, 215, 840, 91, 72, IVORY, ui, true)
	label("Carpathian Keep  ·  4-Hero Action Tower Defense", 320, 304, 800, 36, 18, GOLD, ui, false)
	rule(720, 356)
	button("DEFEND CARPATHIAN KEEP", 470, 412, 500, play_keep, ui, true)
	button("Quit", 530, 488, 380, get_tree().quit)


func play_keep() -> void:
	clear()
	menu = false
	world = MatchScene.new()
	world.leave.connect(show_menu, CONNECT_DEFERRED)
	world.restart.connect(play_keep, CONNECT_DEFERRED)
	add_child(world)


# Preserved entry point for legacy earth_test.gd verification.
func trial() -> void:
	var previous := []
	if world is Trial:
		previous = [world.rune, world.gloves, world.boots, world.start_wave, world.performance_mode]
	clear()
	menu = false
	world = Trial.new()
	if not previous.is_empty():
		world.rune = previous[0]
		world.gloves = previous[1]
		world.boots = previous[2]
		world.start_wave = previous[3]
		world.performance_mode = previous[4]
		world.wave = world.start_wave - 1
	world.leave.connect(show_menu, CONNECT_DEFERRED)
	world.restart.connect(trial, CONNECT_DEFERRED)
	add_child(world)
