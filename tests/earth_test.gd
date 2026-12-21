extends SceneTree

var game
const STEP=1.0/60

func _initialize():
	run.call_deferred()

func advance(n):
	for i in n: game.hammer.tick(game,STEP)

func reset_hammer():
	game.hammer=preload("res://hammer.gd").new()
	game.hero.position=Vector3(0,0,4)
	game.aim=Vector3.FORWARD
	return game.hammer

func run():
	var menu=load("res://main.tscn").instantiate()
	root.add_child(menu)
	menu.trial()
	game=menu.world
	var h=reset_hammer()
	var imp=game.horde.spawn("imp",Vector3(0,0,2))
	h.press("light")
	advance(10)
	assert(imp.hp==68 and h.freeze==0)
	advance(23)
	assert(imp.hp==35)
	advance(33)
	assert(imp.hp<=0 and game.faults.size()==1)
	print("PASS three held strikes, no chaff hitstop, finisher fault")
	h=reset_hammer()
	h.press("heavy")
	advance(23)
	h.press("dodge")
	advance(3)
	assert(h.dash>0 and h.charge>0.4 and h.dodges==1)
	game.hurt(imp,9,false)
	assert(h.dodges==2 and h.charge==0.85 and game.hp==180)
	h.momentum=100
	h.release("heavy")
	advance(11)
	assert(h.action=="sunder" and h.perfect and h.empowered and h.momentum==50)
	print("PASS charge slide, perfect dodge, buffered Sunder, Momentum spend")
	h=reset_hammer()
	h.press("brace")
	advance(5)
	game.hurt(imp,16,false)
	assert(h.brace_cd==0 and h.charge==0.85 and h.momentum==35 and h.action=="idle")
	h=reset_hammer()
	h.press("brace")
	advance(13)
	game.hurt(imp,20,false)
	assert(game.hp==172 and h.brace_cd>4 and h.charge==0)
	print("PASS perfect and standard brace windows")
	game.horde.mobs.clear()
	for f in game.faults: f.node.queue_free()
	game.faults.clear()
	game.place_fault(Vector3(0,0,4),Vector3.FORWARD)
	game.place_fault(Vector3(0,0,-2),Vector3.RIGHT)
	game.place_fault(Vector3(6,0,-2),Vector3.FORWARD)
	game.ignite(Vector3(0,0,4),Vector3.FORWARD,2.0,false)
	assert(game.faults[1].due==INF)
	game.faults[0].due=INF
	game.ignite(Vector3(0,0,4),Vector3.FORWARD,9.0,true)
	assert(game.faults[2].due==0.16)
	var boar=game.horde.spawn("boar",Vector3(0,0,1))
	boar.state="wind"
	game.update_faults(STEP)
	assert(boar.stun>0 and game.faults.size()==2)
	game.elapsed=0.081
	game.update_faults(STEP)
	assert(game.faults.size()==1 and game.walls.size()==1)
	game.elapsed=0.161
	game.update_faults(STEP)
	assert(game.faults.is_empty())
	print("PASS Tier 2 local ignition, full 80ms cascade, ram interrupt and wall collapse")
	game.horde.mobs.clear()
	game.gloves=true
	game.set_rune(1)
	game.place_fault(Vector3(-2,0,4),Vector3.FORWARD)
	game.place_fault(Vector3(2,0,4),Vector3.FORWARD)
	imp=game.horde.spawn("imp",Vector3(0,0,1))
	var second=game.horde.spawn("imp",Vector3(3,0,1))
	var third=game.horde.spawn("imp",Vector3(6,0,1))
	game.socket_tick=0
	game.update_faults(STEP)
	assert(imp.shock>0 and imp.hp==100)
	game.hit(imp,180,["charged"],Vector3.ZERO)
	assert(second.hp<=0 and third.hp==100)
	game.boots=true
	game.hit(boar,9999,["heavy"],Vector3.ZERO)
	assert(game.hammer.free==3)
	game.set_rune(2)
	game.detonate(game.faults[0])
	assert(game.fires.size()==1)
	game.set_rune(3)
	var target=game.horde.spawn("elite",Vector3(-2,0,2))
	game.detonate(game.faults[0])
	assert(target.vel.y>0)
	print("PASS conduit ignition, no recursive glove kills, greaves, magma, tremor")
	for key in [KEY_TAB,KEY_H]:
		var event=InputEventKey.new()
		event.keycode=key
		event.pressed=true
		game._input(event)
	await process_frame
	await process_frame
	game=menu.world
	assert(game.start_wave==8 and game.gloves and game.boots and game.rune==3)
	game.spawn_wave()
	assert(game.horde.mobs.size()==254)
	game.hero.position=Vector3(0,0,4)
	for i in 100: game._physics_process(STEP)
	var attackers=0
	for m in game.horde.mobs:
		if m.kind=="imp" and m.state=="wind": attackers+=1
	assert(attackers<=3)
	print("PASS loadout retained on stress restart, 254 enemies, attack budget")
	menu.show_menu()
	await process_frame
	quit()
