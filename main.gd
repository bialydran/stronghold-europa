extends Node

const Trial = preload("res://earth.gd")
const Art = preload("res://heraldry.gd")
const GOLD = Art.GOLD
const IVORY = Art.PAPER
const INK = Art.NIGHT
const PANEL = Color("071229ee")
var ui = CanvasLayer.new()
var world
var menu = true
var sacred = false
var persistent = true
var modal
var hud = {}
var body = SystemFont.new()
var options = false
var bold = FontVariation.new()

func _ready():
	bold.base_font=Art.FONT
	bold.variation_embolden=0.55
	body.font_names = ["Segoe UI","Arial"]
	body.font_weight = 600
	add_child(ui)
	show_menu()

func clear():
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if world:
		remove_child(world)
		world.queue_free()
		world=null
	for child in ui.get_children():
		ui.remove_child(child)
		child.queue_free()
	modal = null
	hud.clear()

func panel(x,y,w,h,c=PANEL,parent=ui):
	var p = ColorRect.new()
	parent.add_child(p)
	p.color=c
	p.position=Vector2(x,y)
	p.size=Vector2(w,h)
	p.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return p

func label(s,x,y,w,h,n,c=IVORY,parent=ui,serif=false):
	var l = Label.new()
	parent.add_child(l)
	l.text=s
	l.add_theme_font_override("font",(bold if n<32 else Art.FONT) if serif else body)
	l.add_theme_font_size_override("font_size",n)
	l.add_theme_color_override("font_color",c)
	l.add_theme_color_override("font_shadow_color",Color("010617ec"))
	l.add_theme_constant_override("shadow_offset_y",2)
	l.add_theme_constant_override("shadow_outline_size",4 if serif else 2)
	l.position=Vector2(x,y)
	l.size=Vector2(w,h)
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return l

func button(s,x,y,w,fn,parent=ui,focus=false):
	var b = Button.new()
	parent.add_child(b)
	b.position=Vector2(x,y)
	b.size=Vector2(w,56)
	b.text=s
	b.add_theme_font_override("font",bold)
	b.add_theme_font_size_override("font_size",24)
	b.add_theme_color_override("font_color",IVORY)
	b.add_theme_color_override("font_outline_color",Color("081329a0"))
	b.add_theme_constant_override("outline_size",4)
	for state in ["normal","hover","pressed","focus","hover_pressed"]:
		b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		b.add_theme_color_override("font_"+state+"_color",GOLD)
	var mark=ColorRect.new()
	b.add_child(mark)
	mark.color=GOLD
	mark.size=Vector2(12,12)
	mark.position=Vector2((w-bold.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,24).x)/2-28,19)
	mark.rotation=PI/4
	mark.mouse_filter=Control.MOUSE_FILTER_IGNORE
	mark.hide()
	b.focus_entered.connect(mark.show)
	b.focus_exited.connect(mark.hide)
	b.mouse_entered.connect(b.grab_focus)
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.pressed.connect(fn)
	if focus: b.grab_focus()
	return b

func rule(x,y,parent=ui):
	var r=Art.new()
	r.ornament=true
	r.position=Vector2(x,y)
	parent.add_child(r)

func show_menu():
	clear()
	menu=true
	options=false
	var art=TextureRect.new()
	ui.add_child(art)
	art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	art.texture=preload("res://assets/dusk.png")
	art.size=Vector2(1440,810)
	rule(720,104)
	label("S T R O N G H O L D",300,132,840,85,62,IVORY,ui,true)
	label("E U R O P A",300,215,840,91,72,IVORY,ui,true)
	rule(720,342)
	button("EARTHSHATTER",530,388,380,trial,ui,true)
	button("Endless siege",530,454,380,start)
	button("Siege loadout",530,520,380,loadout)
	button("Quit",530,586,380,get_tree().quit)

func trial():
	var previous=[]
	if world is Trial:
		previous=[world.rune,world.gloves,world.boots,world.start_wave,world.performance_mode]
	clear()
	world=Trial.new()
	if not previous.is_empty():
		world.rune=previous[0]
		world.gloves=previous[1]
		world.boots=previous[2]
		world.start_wave=previous[3]
		world.performance_mode=previous[4]
		world.wave=world.start_wave-1
	world.leave.connect(show_menu,CONNECT_DEFERRED)
	world.restart.connect(trial,CONNECT_DEFERRED)
	add_child(world)

func loadout(defense_focus=true):
	if not options:
		clear()
		world=preload("res://table.gd").new()
		add_child(world)
		world.build()
		preload("res://batch.gd").merge(world)
	else:
		for child in ui.get_children():
			ui.remove_child(child)
			child.queue_free()
	options=true
	panel(0,0,530,810)
	panel(529,0,1,810,GOLD)
	label("Carpathian Pass",0,72,530,68,38,IVORY,ui,true)
	rule(265,163)
	label("D E F E N S E",0,213,530,28,16,GOLD)
	button("‹    Sacred seals    ›" if sacred else "‹    Engineering    ›",30,248,470,toggle.bind(true),ui,defense_focus)
	label("Strike foes in a seal to trigger nearby seals." if sacred else "Hammer foes into barricades to stun them.",0,311,530,33,18)
	label("E Q U I P M E N T",0,397,530,28,16,GOLD)
	button("‹    Persistent    ›" if persistent else "‹    Fresh run    ›",30,432,470,toggle.bind(false),ui,not defense_focus)
	label("Keep equipped gear between sieges." if persistent else "Begin with a hammer. Gear lasts one siege.",0,495,530,33,18)
	rule(265,591)
	button("P L A Y",30,629,470,start)
	button("B A C K",30,698,470,show_menu)

func toggle(defense):
	if defense: sacred=not sacred
	else: persistent=not persistent
	loadout(defense)

func start():
	clear()
	menu=false
	world=preload("res://siege.gd").new()
	add_child(world)
	world.begin(sacred,persistent)
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	hud.art=Art.new()
	hud.art.game=world
	ui.add_child(hud.art)
	hud.count=label("",420,91,600,29,18)
	hud.notice=label("",170,136,1100,40,22,IVORY,ui,true)
	hud.guide=label("",300,739,770,42,18)
	hud.loot=panel(0,0,0,0,Color.TRANSPARENT)
	panel(974,189,435,44,PANEL,hud.loot)
	label("Choose one   ·   Tab to hide",974,188,435,39,19,GOLD,hud.loot,true)
	for i in 3:
		var y=234+104*i
		hud[i]=label("",1050,y+7,355,32,20,GOLD,hud.loot,true)
		hud[i+3]=label("",1050,y+40,355,48,16,IVORY,hud.loot)
	refresh()

func refresh():
	var g=world
	hud.art.queue_redraw()
	hud.count.text=("Next wave in %ds"%ceil(g.rest)) if g.rest>0 else "West   %d      ·      East   %d"%[g.left_count,g.right_count]
	hud.notice.text=("Returning in %ds"%ceil(g.dead)) if g.dead>0 else (g.message if g.banner>0 else "")
	hud.guide.text="WASD   Move     ·     LMB   Strike     ·     Space   Vault     ·     B   Build     ·     Esc   Help" if g.wave==1 and g.rest>0 else ""
	hud.loot.visible=not g.offers.is_empty() and g.show_loot
	if not g.offers.is_empty() and not g.show_loot: hud.guide.text="Tab   View spoils"
	if hud.loot.visible:
		for i in g.offers.size():
			var item=g.offers[i]
			var data=g.ITEMS[item[0]]
			var old=g.gear[data[0]]
			var diff=(item[1]-old[1])*(6 if data[0]=="weapon" else 3)
			hud[i].text="%s +%d"%[data[1],item[1]]
			hud[i+3].text="%s\n%+d ATK   ·   %s"%[data[2],diff,"Empty slot" if old[0]=="" else "Replaces "+g.ITEMS[old[0]][1]]

func _process(_dt):
	if menu or modal: return
	refresh()
	if world.lost: pause_game(true)

func _input(e):
	if not e is InputEventKey or not e.pressed or e.echo: return
	if menu:
		if e.keycode==KEY_ESCAPE and options: show_menu()
		return
	if e.keycode==KEY_ESCAPE and not world.lost:
		if modal: resume()
		else: pause_game(false)
	elif e.keycode==KEY_TAB and not modal:
		world.show_loot=not world.show_loot

func pause_game(over):
	world.process_mode=Node.PROCESS_MODE_DISABLED
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	for child in ui.get_children(): child.hide()
	modal=panel(0,0,1440,810,Color("060f23de"))
	rule(720,96,modal)
	label("The keep fell" if over else "Siege paused",400,126,640,68,44,IVORY,modal,true)
	label("Wave %d     ·     %d slain     ·     %s"%[world.wave,world.kills,"Sacred seals" if sacred else "Engineering"],300,214,840,36,21,GOLD,modal)
	label(world.status(),300,266,840,65,19,IVORY,modal)
	label(world.ITEMS[world.weapon][1]+"    ·    "+world.loadout(),250,351,940,40,21,GOLD,modal,true)
	var skills="Q   Quake      E   Ram      R   Thunder" if world.weapon=="hammer" else "Q   Whirl      E   Pierce      R   Tempest"
	label("WASD   Move      Mouse   Orbit      LMB   Strike      Space   Dodge / vault\n"+skills+"      B   Build\nF   Demolish nearby      Tab   Loot      1 / 2 / 3   Equip",300,413,840,102,19,IVORY,modal)
	rule(720,554,modal)
	button("New siege" if over else "Resume",545,592,350,start if over else resume,modal,true)
	button("Main menu",545,657,350,show_menu,modal)

func resume():
	for child in ui.get_children(): child.show()
	refresh()
	modal.queue_free()
	modal=null
	world.process_mode=Node.PROCESS_MODE_INHERIT
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
