extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var menu = load("res://main.tscn").instantiate()
	root.add_child(menu)
	menu.persistent = false
	menu.start()
	var game = menu.world
	game.set_physics_process(false)
	game.skill(4)
	assert(game.forts.back().kind=="barricade")
	game.dash(Vector3.BACK,15,0.3)
	assert(game.hero.position.z>-6)
	game.hero.position = Vector3(-7,0,-9)
	game.remaining=2
	game.spawn()
	var foe = game.enemies[0]
	foe.node.position = Vector3(-7,0,-9.8)
	var barricade = game.forts.back()
	game.strike()
	assert(barricade.hp<90 and foe.stun>0)
	var died = false
	var returned = false
	for i in 2400:
		game._physics_process(0.05)
		if game.dead>0: died=true
		if died and game.dead<=0: returned=true
		if game.lost: break
	assert(returned and game.lost and game.gate.hp==0)
	print("PASS hammer impact, vault, death, respawn, breach and loss")
	menu.sacred=true
	menu.start()
	game=menu.world
	game.set_physics_process(false)
	game.hero.position.z=-12.5
	game.demolish()
	assert(not game.arena.bridge.visible)
	game.hero.position=Vector3(7,0,-9)
	game.skill(4)
	assert(game.seals.size()==1)
	for i in 2400:
		game._physics_process(0.05)
		if game.swing<=0: game.strike()
		if game.cd[2]<=0 and game.enemies.size()>4: game.skill(2)
		if game.offers.size()>0:
			assert(game.offers.size()==3)
			game.equip(0)
			if game.wave>=4: break
	assert(game.wave==4 and game.kills==30 and game.weapon=="sword" and game.seals.is_empty())
	print("PASS west bridge, seals, three full waves and weapon changes")
	menu.show_menu()
	for i in 5: await process_frame
	quit()
