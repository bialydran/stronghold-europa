extends SceneTree

const STEP := 1.0 / 60.0
const Data = preload("res://dd_data.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var menu = load("res://main.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	menu.play_keep()
	await process_frame
	var m = menu.world
	assert(m != null and m.phase == "build" and m.wave == 1)
	assert(m.mana >= 160 and m.defenses.du_used == 0)
	print("PASS Build Phase start, initial Mana and DU")

	# 1) Open a Build Phase mana chest
	var start_mana: int = m.mana
	var c0: Dictionary = m.loot.chests[0]
	var gained: int = m.loot.open_chest(c0, m.fx)
	m.mana += gained
	assert(gained > 0 and m.mana == start_mana + gained and c0.opened)
	print("PASS Mana chest opens and grants Defense Mana")

	# 2) Hero Deck swapping in Build Phase + placing multi-class killbox (Barricade, Ballista, Tar Snare, Ensnare Ward)
	var b1: Dictionary = m.defenses.place("barricade", Vector3(0, 0, -6.5), 0.0, m.hero_stats(0), m.wave, m.map, m.fx)
	var b2: Dictionary = m.defenses.place("ballista", Vector3(0, 0, -2.5), 0.0, m.hero_stats(0), m.wave, m.map, m.fx)
	assert(m.swap_hero(2))
	var t1: Dictionary = m.defenses.place("tar_snare", Vector3(0, 0, -8.5), 0.0, m.hero_stats(2), m.wave, m.map, m.fx)
	assert(m.swap_hero(3))
	var w1: Dictionary = m.defenses.place("ensnare_ward", Vector3(0, 0, -7.2), 0.0, m.hero_stats(3), m.wave, m.map, m.fx)
	assert(m.swap_hero(1))
	var f1: Dictionary = m.defenses.place("brazier", Vector3(2.8, 0, -5.0), 0.35, m.hero_stats(1), m.wave, m.map, m.fx)
	assert(m.swap_hero(0))
	assert(m.defenses.placed.size() == 5)
	assert(m.defenses.du_used == 3 + 6 + 3 + 3 + 5)
	print("PASS 4-hero Warband build-phase swapping and multi-class killbox placement")

	# 3) Upgrade, damage, repair, and sell defense lifecycle
	m.mana = 500
	var upg_cost: int = m.defenses.upgrade(b2, m.mana, m.fx)
	m.mana -= upg_cost
	assert(upg_cost > 0 and b2.tier == 2 and b2.dmg > b2.base_dmg)
	m.defenses.damage_defense(b1, 100.0, m.fx)
	assert(b1.hp < b1.max_hp)
	var rep_cost: int = m.defenses.repair(b1, m.mana, m.fx)
	m.mana -= rep_cost
	assert(rep_cost > 0 and b1.hp == b1.max_hp)
	var refund: int = m.defenses.sell(f1, m.wave, true, m.fx)
	assert(refund == int(Data.defense_def("brazier").mana) and m.defenses.placed.size() == 4)
	print("PASS Defense upgrade, damage, repair, and full build-phase refund sell")

	# 4) Start Combat Phase -> autonomous defenses + Vanguard Earthshatter hammer combo
	assert(m.start_combat_phase())
	assert(m.phase == "combat" and m.enemies.remaining_count() > 0)
	# Verify combat hero swap triggers cooldown
	assert(m.swap_hero(1) and m.swap_cd > 0.0)
	assert(not m.swap_hero(0))
	m.swap_cd = 0.0
	assert(m.swap_hero(0))

	# Spawn a close target in front of Vanguard and test pure-WoW key-1 hammer combo + fault line
	var test_imp: Dictionary = m.enemies.spawn_one("imp", "north", 1)
	test_imp.pos = m.hero.position + m.cam_ctrl.forward() * 2.2
	m.hammer.press("light")
	for _i in 68:
		m._physics_process(STEP)
	m.hammer.release("light")
	assert(m.faults.size() >= 1)
	print("PASS Combat Phase, hero swap CD, and Vanguard Earthshatter combo + Fault")

	# 5) Autonomous defenses damage & kill enemies marching down the North Bridge
	var foe: Dictionary = m.enemies.spawn_one("imp", "north", 1)
	foe.pos = Vector3(0.0, 0.0, -7.8)
	var initial_kills: int = m.kills
	for _i in 180:
		m._physics_process(STEP)
	assert(m.kills > initial_kills or foe.hp < foe.max_hp)
	print("PASS Autonomous defenses engage and damage wave enemies")

	# 6) Ground loot drop -> Equip -> Hero & Defense stats increase -> Wave clear -> Build Phase Wave 2
	for slot in Data.SLOTS:
		m.warband_gear[0][slot] = null
	var drop: Dictionary = m.loot.spawn_loot_drop(m.hero.position + Vector3(1, 0, 0), 1, 2, m.fx)
	var before_stats: Dictionary = m.hero_stats(0)
	m._equip_loot(drop)
	var after_stats: Dictionary = m.hero_stats(0)
	var stat_sum_before := 0
	var stat_sum_after := 0
	for k in before_stats:
		stat_sum_before += int(before_stats[k])
		stat_sum_after += int(after_stats[k])
	assert(stat_sum_after > stat_sum_before)
	print("PASS Ground loot drop equips and increases Hero/Defense stats")

	# Clear remaining wave enemies and verify automatic transition to Build Phase Wave 2 with refilled chests
	m.enemies.clear_all()
	m._physics_process(STEP)
	assert(m.phase == "build" and m.wave == 2 and not m.loot.chests[0].opened)
	print("PASS Wave clear transitions to Build Phase Wave 2 and refills chests")

	menu.show_menu()
	await process_frame
	print("ALL DD TESTS PASSED")
	quit()
