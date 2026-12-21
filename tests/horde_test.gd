extends SceneTree

const STEP := 1.0 / 60.0
const HordeScript := preload("res://horde.gd")


class FakeFx:
	var sounds: Array[String] = []

	func sound(kind: String) -> void:
		sounds.append(kind)


class FakeHero:
	var position := Vector3(0.0, 0.0, 4.0)


class FakeGame:
	var hero := FakeHero.new()
	var fx := FakeFx.new()
	var walls: Array = []
	var hurt_log: Array[Dictionary] = []
	var wall_hits: Array[Dictionary] = []
	var hit_log: Array[Dictionary] = []

	func hurt(mob, amount: int, heavy: bool) -> void:
		hurt_log.append({"kind": mob.kind, "amount": amount, "heavy": heavy})

	func wall_hit(wall, amount: float) -> void:
		wall_hits.append({"wall": wall, "amount": amount})
		wall.hp -= amount
		if wall.hp <= 0.0:
			walls.erase(wall)

	func hit(mob, amount: float, tags: Array, knock: Vector3) -> void:
		hit_log.append({"id": mob.id, "amount": amount, "tags": tags})
		if "wall_splat" in tags:
			mob.stun = maxf(mob.stun, 1.4)
		if knock != Vector3.ZERO:
			mob.vel = knock
		mob.hp -= amount


func _initialize() -> void:
	run.call_deferred()


func _tick_n(h, g: FakeGame, n: int) -> void:
	for _i in range(n):
		h.tick(g, STEP)


func _new_game(hero_pos := Vector3(0.0, 0.0, 4.0)) -> FakeGame:
	var g := FakeGame.new()
	g.hero.position = hero_pos
	return g


func _add_default_walls(g: FakeGame) -> void:
	g.walls = [
		{"pos": Vector3(-8.0, 0.0, -2.0), "hp": 200.0},
		{"pos": Vector3(8.0, 0.0, -2.0), "hp": 200.0},
	]


func _count_imp_wind(h) -> int:
	var c := 0
	for m in h.mobs:
		if m.kind == "imp" and m.state == "wind":
			c += 1
	return c


func run() -> void:
	_test_imp_cap_and_damage()
	_test_wolf_telegraph_rush_and_damage()
	_test_elite_and_boar_attacks_and_wall_ram()
	_test_stun_wall_splat_and_bowling()
	_test_wall_funnel_no_stick()
	_test_wolf_flank_and_wall_los()
	_test_heavy_pressure_through_imps()
	_test_wave8_254_mobs_invariants()
	quit()


func _test_imp_cap_and_damage() -> void:
	var g := _new_game(Vector3.ZERO)
	var h = HordeScript.new()
	for i in range(10):
		var a := float(i) * TAU / 10.0
		h.spawn("imp", Vector3(cos(a) * 1.2, 0.0, sin(a) * 1.2))
	var max_wind := 0
	for _t in range(90):
		h.tick(g, STEP)
		max_wind = maxi(max_wind, _count_imp_wind(h))
		assert(max_wind <= 3, "imp wind cap exceeded: %d" % max_wind)
	assert(max_wind == 3, "expected 3 concurrent imps winding, got %d" % max_wind)
	assert(g.hurt_log.size() >= 3, "expected at least 3 imp hits")
	assert(g.hurt_log[0].amount == 9 and not g.hurt_log[0].heavy)

	# Single imp timing check: 0.48s wind, 0.85s recovery.
	g = _new_game(Vector3.ZERO)
	h = HordeScript.new()
	var imp: Dictionary = h.spawn("imp", Vector3(0.0, 0.0, 1.2))
	h.tick(g, STEP)
	assert(imp.state == "wind")
	_tick_n(h, g, 28) # ~0.483s total
	assert(imp.state == "wind" and imp.wind < 1.0)
	_tick_n(h, g, 1)
	assert(g.hurt_log.size() == 1 and g.hurt_log[0].amount == 9)
	assert(imp.state == "idle" and imp.recovery > 0.8 and imp.recovery <= 0.85)
	print("PASS imp 3-attacker cap, timing, recovery and damage")


func _test_wolf_telegraph_rush_and_damage() -> void:
	var g := _new_game(Vector3(0.0, 0.0, 0.0))
	var h = HordeScript.new()
	var wolf: Dictionary = h.spawn("wolf", Vector3(0.0, 0.0, -4.5))
	h.tick(g, STEP)
	assert(wolf.state == "wind")
	# Should not lock before 0.5s.
	_tick_n(h, g, 29) # 0.5s total elapsed including first tick -> tick 30 locks
	assert(not wolf.locked and g.fx.sounds.is_empty())
	h.tick(g, STEP)
	assert(wolf.locked and g.fx.sounds == ["lock"])
	# Should enter rush at 0.65s (39 ticks).
	_tick_n(h, g, 8)
	assert(wolf.state == "wind")
	h.tick(g, STEP)
	assert(wolf.state == "rush" and wolf.wind == 1.0)
	_tick_n(h, g, 30)
	assert(g.hurt_log.size() == 1)
	assert(g.hurt_log[0].amount == 16 and not g.hurt_log[0].heavy)
	assert(wolf.state == "idle" and wolf.recovery > 0.0)
	print("PASS wolf 0.5s lock cue, 0.65s rush telegraph and damage")


func _test_elite_and_boar_attacks_and_wall_ram() -> void:
	# Elite slam: 0.9s wind, 28 heavy damage, 1.15s recovery.
	var g := _new_game(Vector3.ZERO)
	var h = HordeScript.new()
	var elite: Dictionary = h.spawn("elite", Vector3(0.0, 0.0, -3.0))
	h.tick(g, STEP)
	assert(elite.state == "wind")
	_tick_n(h, g, 53)
	assert(elite.state == "wind")
	h.tick(g, STEP)
	assert(g.hurt_log.size() == 1 and g.hurt_log[0].amount == 28 and g.hurt_log[0].heavy)
	assert(elite.recovery > 1.1 and elite.recovery <= 1.15)

	# Boar stomp (<= 4.1m): 1.1s wind, 32 heavy damage, 1.15s recovery.
	g = _new_game(Vector3.ZERO)
	h = HordeScript.new()
	var boar: Dictionary = h.spawn("boar", Vector3(0.0, 0.0, -3.5))
	h.tick(g, STEP)
	assert(boar.state == "stomp")
	_tick_n(h, g, 65)
	assert(boar.state == "stomp")
	h.tick(g, STEP)
	assert(g.hurt_log.size() == 1 and g.hurt_log[0].amount == 32 and g.hurt_log[0].heavy)
	assert(boar.recovery > 1.1 and boar.recovery <= 1.15)

	# Boar rush (> 4.1m): 1.6s wind, 38 heavy damage, breaks wall with 220 damage.
	g = _new_game(Vector3(0.0, 0.0, 0.0))
	h = HordeScript.new()
	boar = h.spawn("boar", Vector3(0.0, 0.0, -8.0))
	h.tick(g, STEP)
	assert(boar.state == "wind")
	_tick_n(h, g, 95)
	assert(boar.state == "wind")
	h.tick(g, STEP)
	assert(boar.state == "rush")
	_tick_n(h, g, 45)
	assert(g.hurt_log.size() == 1 and g.hurt_log[0].amount == 38 and g.hurt_log[0].heavy)

	g = _new_game(Vector3(-8.0, 0.0, 1.0))
	_add_default_walls(g)
	h = HordeScript.new()
	boar = h.spawn("boar", Vector3(-8.0, 0.0, -6.0))
	_tick_n(h, g, 140)
	assert(g.wall_hits.size() == 1 and g.wall_hits[0].amount == 220.0)
	assert(g.walls.size() == 1, "boar ram should destroy 200 HP wall")
	print("PASS elite slam, boar stomp/rush timings, damage and wall ram")


func _test_stun_wall_splat_and_bowling() -> void:
	var g := _new_game(Vector3(0.0, 0.0, 4.0))
	_add_default_walls(g)
	var h = HordeScript.new()
	var imp: Dictionary = h.spawn("imp", Vector3(-8.0, 0.0, -3.1))
	imp.state = "wind"
	imp.wind = 0.7
	imp.elapsed = 0.3
	imp.stun = 0.5
	h.tick(g, STEP)
	assert(imp.state == "idle" and imp.wind == 0.0 and imp.elapsed == 0.0)

	# Knockback into wall triggers wall_splat (speed >= 8.0).
	imp.stun = 0.0
	imp.vel = Vector3(0.0, 0.0, 12.0)
	h.tick(g, STEP)
	assert(g.hit_log.size() == 1 and "wall_splat" in g.hit_log[0].tags)
	assert(imp.stun > 1.3 and imp.vel.x == 0.0 and imp.vel.z == 0.0)

	# High-speed horizontal knockback bowls nearby imp (speed >= 10.0).
	g = _new_game(Vector3(0.0, 0.0, 4.0))
	h = HordeScript.new()
	var projectile: Dictionary = h.spawn("imp", Vector3(0.0, 0.0, 0.0))
	var bystander: Dictionary = h.spawn("imp", Vector3(0.6, 0.0, 0.0))
	projectile.vel = Vector3(14.0, 0.0, 0.0)
	h.tick(g, STEP)
	assert(g.hit_log.size() == 1 and "bowling" in g.hit_log[0].tags)
	assert(g.hit_log[0].id == bystander.id and bystander.bowl_cooldown > 0.0)
	print("PASS stun cancel, wall_splat and bowling")


func _test_wall_funnel_no_stick() -> void:
	var g := _new_game(Vector3(-8.0, 0.0, 4.0))
	_add_default_walls(g)
	var h = HordeScript.new()
	for i in range(30):
		h.spawn("imp", Vector3(-10.2 + (i % 10) * 0.48, 0.0, -5.0 - float(i / 10) * 1.1))
	_tick_n(h, g, 300)
	var passed := 0
	var stuck := 0
	for m in h.mobs:
		assert(absf(m.pos.x) <= 18.001 and absf(m.pos.z) <= 14.001)
		if m.pos.z > -1.0:
			passed += 1
		elif m.pos.z < -2.4:
			stuck += 1
	assert(passed >= 24, "expected >=24/30 imps past wall in 5s, got %d" % passed)
	assert(stuck <= 3, "expected <=3 imps behind wall after 5s, got %d" % stuck)
	print("PASS wall funnel flow (passed=%d/30, stuck=%d)" % [passed, stuck])


func _test_wolf_flank_and_wall_los() -> void:
	# 1. Wolf behind wall within lunge range must NOT waste windup into the wall.
	var g := _new_game(Vector3(-8.0, 0.0, 0.5))
	_add_default_walls(g)
	var h = HordeScript.new()
	var wolf: Dictionary = h.spawn("wolf", Vector3(-8.0, 0.0, -3.5))
	var wound_behind_wall := false
	for _t in range(240):
		h.tick(g, STEP)
		if wolf.state == "wind" and wolf.pos.z < -2.5 and absf(wolf.pos.x + 8.0) < 2.5:
			wound_behind_wall = true
			break
	assert(not wound_behind_wall, "wolf started windup directly behind wall")
	assert(wolf.pos.z > -1.5 or wolf.state != "idle", "wolf failed to flank around wall")

	# 2. Wolf approaching from afar flanks laterally (non-zero perpendicular offset).
	g = _new_game(Vector3(0.0, 0.0, 4.0))
	h = HordeScript.new()
	wolf = h.spawn("wolf", Vector3(-14.0, 0.0, 4.0))
	_tick_n(h, g, 35)
	assert(absf(wolf.pos.z - 4.0) > 1.2, "wolf did not arc laterally during approach (z=%.2f)" % wolf.pos.z)

	# 3. Recovering wolf close to hero peels laterally instead of face-hugging.
	g = _new_game(Vector3(0.0, 0.0, 4.0))
	h = HordeScript.new()
	wolf = h.spawn("wolf", Vector3(0.0, 0.0, 2.6))
	wolf.recovery = 1.0
	var start_x: float = wolf.pos.x
	_tick_n(h, g, 25)
	assert(absf(wolf.pos.x - start_x) > 1.0, "recovering wolf failed to peel laterally")
	print("PASS wolf wall-LOS flanking, approach arc and recovery peel")


func _test_heavy_pressure_through_imps() -> void:
	var g := _new_game(Vector3(0.0, 0.0, 4.0))
	var h = HordeScript.new()
	var elite: Dictionary = h.spawn("elite", Vector3(0.0, 0.0, -5.0))
	var boar: Dictionary = h.spawn("boar", Vector3(2.5, 0.0, -6.5))
	# Pack imps directly in front of both heavies.
	for i in range(28):
		var row := i / 7
		h.spawn("imp", Vector3(-1.5 + float(i % 7) * 0.85, 0.0, -2.5 - float(row) * 0.9))
	var elite_start_d: float = elite.pos.distance_to(g.hero.position)
	var boar_start_d: float = boar.pos.distance_to(g.hero.position)
	_tick_n(h, g, 120)
	var elite_end_d: float = elite.pos.distance_to(g.hero.position)
	var boar_end_d: float = boar.pos.distance_to(g.hero.position)
	assert(elite_end_d < elite_start_d - 3.0, "elite stalled behind imps: %.2f -> %.2f" % [elite_start_d, elite_end_d])
	assert(boar_end_d < boar_start_d - 3.0 or boar.state in ["wind", "stomp", "rush"], "boar stalled behind imps")
	print("PASS elite/boar push through chaff (elite %.2f->%.2f, boar %.2f->%.2f)" % [
		elite_start_d, elite_end_d, boar_start_d, boar_end_d
	])


func _test_wave8_254_mobs_invariants() -> void:
	var g := _new_game(Vector3(0.0, 0.0, 4.0))
	_add_default_walls(g)
	var h = HordeScript.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in range(240):
		var row := i / 24
		h.spawn("imp", Vector3(
			(i % 24 - 11.5) * 1.1 + rng.randf_range(-0.35, 0.35),
			0.0,
			-13.5 + row * 0.9 + rng.randf_range(-0.3, 0.7)
		))
	for i in range(8):
		h.spawn("wolf", Vector3(16.0 if i % 2 else -16.0, 0.0, rng.randf_range(-6.0, 7.0)))
	for i in range(5):
		h.spawn("elite", Vector3(4.0 - i * 2.7, 0.0, -9.0))
	h.spawn("boar", Vector3(-3.0, 0.0, -8.0))
	assert(h.mobs.size() == 254)

	var max_wind := 0
	for _t in range(360):
		h.tick(g, STEP)
		max_wind = maxi(max_wind, _count_imp_wind(h))
		assert(max_wind <= 3, "imp cap exceeded in wave 8: %d" % max_wind)
	var stuck := 0
	for m in h.mobs:
		assert(absf(m.pos.x) <= 18.001 and absf(m.pos.z) <= 14.001)
		assert(is_finite(m.pos.x) and is_finite(m.pos.z))
		for w in g.walls:
			if absf(m.pos.x - w.pos.x) < 2.5 + m.radius + 0.15 and absf(m.pos.z - w.pos.z) < 0.55 + m.radius + 0.25 and m.pos.z < w.pos.z:
				stuck += 1
				break
	assert(stuck <= 3, "too many mobs stuck behind walls at 6s: %d" % stuck)
	assert(g.hurt_log.size() > 0, "wave 8 failed to threaten hero")
	print("PASS wave-8 254 mobs invariants (max_imp_wind=%d, stuck=%d, hurts=%d)" % [max_wind, stuck, g.hurt_log.size()])
