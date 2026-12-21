extends SceneTree

var g
const DT=1.0/60

func _initialize():
	run.call_deferred()

func key(k):
	var e=InputEventKey.new()
	e.pressed=true
	e.keycode=k
	g._input(e)

func click(p):
	var e=InputEventMouseButton.new()
	e.pressed=true
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=p
	g._input(e)

func run():
	var menu=load("res://main.tscn").instantiate()
	root.add_child(menu)
	menu.trial()
	g=menu.world
	g.set_physics_process(false)
	g.set_process(false)
	g.aim=Vector3.FORWARD
	g.hero.position=Vector3(-8,0,4)
	g.hammer.dodges=0
	g.hammer.action="cleave"
	g.hammer.frame=6
	assert(not g.skills.cast(g,"vault"))
	g.hammer.frame=2
	key(KEY_E)
	for i in 7: g._physics_process(DT)
	assert(g.skills.airborne and g.hero.position.y>1.8)
	var peak=g.hero.position
	key(KEY_TAB)
	for i in 20: g._physics_process(DT)
	assert(g.hero.position==peak)
	var original=root.msaa_3d
	click(Vector2(960,655))
	assert(g.performance_mode and root.msaa_3d==Viewport.MSAA_DISABLED)
	key(KEY_P)
	assert(not g.performance_mode and root.msaa_3d==original)
	click(Vector2(1020,290))
	click(Vector2(1020,494))
	assert(g.rune==1 and g.gloves and g.paused)
	click(Vector2(455,725))
	assert(not g.paused and not g.hammer.held)
	for i in 10: g._physics_process(DT)
	assert(g.hero.position.y==0 and abs(g.hero.position.z+2)>=0.98)
	assert(g.faults.size()==1 and not g.skills.cast(g,"vault"))
	print("PASS vault landing, airborne pause, clickable loadout and cooldown")
	g.hero.position=Vector3.ZERO
	var wolf=g.horde.spawn("wolf",Vector3.RIGHT*3)
	wolf.state="rush"
	var elite=g.horde.spawn("elite",Vector3.RIGHT*4)
	key(KEY_R)
	assert(wolf.stun>0 and wolf.state=="idle" and elite.brittle==4)
	g.hit(elite,100,["melee"],Vector3.ZERO)
	assert(elite.hp==595 and elite.posture==185)
	assert(not g.skills.cast(g,"roar"))
	print("PASS roar interrupts and applies +25% damage and posture damage")
	g.horde.mobs.clear()
	assert(not g.skills.cast(g,"cataclysm"))
	for i in 6:
		g.horde.spawn("imp",Vector3.FORWARD.rotated(Vector3.UP,TAU*i/6.0)*5)
	g.skills.earn(100)
	key(KEY_F)
	assert(g.skills.ult==0)
	for i in 8: g._physics_process(DT)
	assert(g.kills==0)
	for pair in 3:
		for i in (1 if pair==0 else 9): g._physics_process(DT)
		assert(g.kills==2*(pair+1))
	assert(g.skills.ult==0 and g.faults.size()==1)
	print("PASS three paired eruptions, no self-charge, planted fault preserved")
	menu.show_menu()
	await process_frame
	quit()
