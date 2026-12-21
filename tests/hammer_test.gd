extends SceneTree

const STEP := 1.0 / 60.0
const HAMMER_SCRIPT := preload("res://hammer.gd")

class MockFx:
	var sounds: Array[String] = []
	var bursts := 0
	func sound(key: String) -> void:
		sounds.append(key)
	func burst(_pos: Vector3, _col: Color, _count: int, _force: float) -> void:
		bursts += 1

class MockSkills:
	var earned: Array[int] = []
	func earn(amount: int) -> void:
		earned.append(amount)

class MockHero:
	var position := Vector3.ZERO
	var rotation := Vector3.ZERO
	func animate(_dt: float, _moving: bool, _blend: float) -> void:
		pass

class MockGame:
	var hero := MockHero.new()
	var fx := MockFx.new()
	var skills := MockSkills.new()
	var aim := Vector3.FORWARD
	var messages: Array[String] = []
	var pulses := 0
	var upheavals := 0
	var attack_frames := 0
	var first_frames := 0
	func say(text: String, _duration := 1.1) -> void:
		messages.append(text)
	func pulse(_radius: float) -> void:
		pulses += 1
	func upheaval() -> void:
		upheavals += 1
	func move_by(v: Vector3, _shove: bool) -> void:
		hero.position += v
	func attack_frame(first: bool) -> void:
		attack_frames += 1
		if first:
			first_frames += 1

class MockGameNoSkills:
	var hero := MockHero.new()
	var fx := MockFx.new()
	var aim := Vector3.FORWARD
	func say(_text: String, _duration := 1.1) -> void:
		pass
	func pulse(_radius: float) -> void:
		pass
	func upheaval() -> void:
		pass
	func move_by(v: Vector3, _shove: bool) -> void:
		hero.position += v
	func attack_frame(_first: bool) -> void:
		pass

func _initialize() -> void:
	run.call_deferred()

func advance(h, g, n: int) -> void:
	for i in n:
		h.tick(g, STEP)

func fresh():
	return [HAMMER_SCRIPT.new(), MockGame.new()]

func test_dodge_and_link_windows() -> void:
	# Cleave: [9, 6, 11, 4, 4, 3, 3.8]
	var pair = fresh()
	var h = pair[0]
	var g = pair[1]
	h.press("light")
	h.release("light")
	advance(h, g, 1) # cleave frame 0
	assert(h.action == "cleave" and h.can_dodge())
	advance(h, g, 3) # frame 3 (still < bailout 4)
	assert(h.can_dodge())
	advance(h, g, 1) # frame 4 (bailout closed)
	assert(not h.can_dodge())
	advance(h, g, 12) # frame 16 (recovery 1, < m[5]-1 = 2)
	assert(not h.can_dodge())
	advance(h, g, 1) # frame 17 (recovery 2, next tick is recovery frame 3 == m[5])
	assert(h.can_dodge())
	# Distinct combo link window: tick 18 is recovery frame 3 (dodgeable, NOT yet linkable at m[4]=4).
	h.press("light")
	h.release("light")
	advance(h, g, 1) # frame 18 (recovery 3)
	assert(h.action == "cleave")
	advance(h, g, 1) # frame 19 (recovery 4 == m[4]) -> links to sweep
	assert(h.action == "sweep")

	# Brace: [2, 15, 12, 0, 99, 13, 0.0] cannot dodge-cancel during recovery.
	pair = fresh()
	h = pair[0]
	g = pair[1]
	h.press("brace")
	advance(h, g, 1)
	assert(h.action == "brace" and not h.can_dodge())
	advance(h, g, 27) # frame 27 (recovery 10)
	assert(not h.can_dodge())
	advance(h, g, 1) # frame 28 (recovery 11)
	assert(not h.can_dodge())
	advance(h, g, 1) # frame 29 -> returns to idle
	assert(h.action == "idle" and h.can_dodge())

	# Buffered brace on cooldown must NOT cancel recovery into idle.
	pair = fresh()
	h = pair[0]
	g = pair[1]
	h.brace_cd = 3.0
	h.press("light")
	h.release("light")
	advance(h, g, 19) # cleave recovery 3
	h.press("brace")
	advance(h, g, 2) # cleave recovery 5 (> m[4]=4), brace still on cd
	assert(h.action == "cleave")
	print("PASS dodge and combo link windows + brace cd guard")

func test_quick_release_full_recovery() -> void:
	# Tier 0 quick release Sunder cannot dodge-cancel during its 20 recovery frames.
	var pair = fresh()
	var h = pair[0]
	var g = pair[1]
	h.press("heavy")
	h.release("heavy")
	advance(h, g, 1)
	assert(h.action == "sunder" and h.tier == 0)
	for i in 34:
		assert(not h.can_dodge())
		advance(h, g, 1)
	assert(h.action == "idle" and h.can_dodge())

	# Charged Tier 1 Sunder can dodge-cancel at recovery frame 6 (m[5]=6).
	pair = fresh()
	h = pair[0]
	g = pair[1]
	h.press("heavy")
	advance(h, g, 15) # 0.25s -> tier 1
	h.release("heavy")
	advance(h, g, 1)
	assert(h.action == "sunder" and h.tier == 1)
	advance(h, g, 19) # frame 19 (recovery 5, next tick is recovery frame 6)
	assert(h.action == "sunder" and h.can_dodge())
	h.press("dodge")
	advance(h, g, 1)
	assert(h.dash > 0 and h.action == "idle")
	print("PASS quick release full recovery vs charged Sunder dodge cancel")

func test_charge_continuous_through_dodge_and_ready_sound() -> void:
	var pair = fresh()
	var h = pair[0]
	var g = pair[1]
	h.press("heavy")
	advance(h, g, 10)
	var before = h.charge
	assert(is_equal_approx(before, 10.0 * STEP))
	h.press("dodge")
	advance(h, g, 12) # full 0.20s dodge
	assert(is_equal_approx(h.charge, 22.0 * STEP))
	advance(h, g, 29) # reaches 51 frames == 0.85s
	assert(h.charge == 0.85)
	assert(g.fx.sounds.count("ready") == 1)
	advance(h, g, 10) # keep holding RMB: sound must not spam
	assert(g.fx.sounds.count("ready") == 1)
	print("PASS charge continuous through dodge and single ready sound")

func test_buffered_tap_survives_hitstop() -> void:
	var pair = fresh()
	var h = pair[0]
	var g = pair[1]
	h.press("light")
	h.release("light")
	advance(h, g, 1) # cleave frame 0
	h.freeze = 0.25 # longer than 0.15s input buffer
	advance(h, g, 5)
	h.press("dodge")
	advance(h, g, 11) # wait out remaining freeze (> 0.15s)
	assert(h.buffer.has("dodge"))
	assert(is_equal_approx(h.buffer["dodge"], 0.15))
	advance(h, g, 1) # first unfrozen tick executes buffered dodge immediately
	assert(h.dash > 0)
	print("PASS buffered tap survives hitstop without decaying")

func test_sweet_bonus_timing_rules() -> void:
	# 1. Held repeat must NOT trigger sweet bonus.
	var pair = fresh()
	var h = pair[0]
	var g = pair[1]
	h.press("light")
	advance(h, g, 25) # chains cleave -> sweep via held
	assert(h.action == "sweep" and h.speed == 1.0)
	assert(not g.messages.has("On beat   +5"))

	# 2. Well-timed tap at link window DOES trigger sweet bonus.
	pair = fresh()
	h = pair[0]
	g = pair[1]
	h.press("light")
	h.release("light")
	advance(h, g, 19) # cleave frame 18 (recovery 3)
	h.press("light")
	h.release("light")
	advance(h, g, 1) # cleave frame 19 (recovery 4 == m[4]) -> sweep
	assert(h.action == "sweep" and is_equal_approx(h.speed, 1.15))
	assert(h.momentum == 5.0 and g.messages.has("On beat   +5"))

	# 3. Early mash during active frames chains without sweet bonus.
	pair = fresh()
	h = pair[0]
	g = pair[1]
	h.press("light")
	h.release("light")
	advance(h, g, 12) # cleave frame 11 (active, 8 ticks before link)
	h.press("light")
	h.release("light")
	advance(h, g, 8) # frame 19 -> sweep chains from buffer (0.017s < 0.08s)
	assert(h.action == "sweep" and h.speed == 1.0 and h.momentum == 0.0)

	# 4. Late tap (recovery >= m[4] + 3) does NOT trigger sweet bonus.
	pair = fresh()
	h = pair[0]
	g = pair[1]
	h.press("light")
	h.release("light")
	advance(h, g, 22) # cleave frame 21 (recovery 6)
	h.press("light")
	h.release("light")
	advance(h, g, 1) # frame 22 (recovery 7 == m[4] + 3)
	assert(h.action == "sweep" and h.speed == 1.0 and h.momentum == 0.0)

	# 5. Buffering light + brace on link frame must NOT leak sweet to next light attack.
	pair = fresh()
	h = pair[0]
	g = pair[1]
	h.press("light")
	h.release("light")
	advance(h, g, 19)
	h.press("light")
	h.release("light")
	h.press("brace")
	advance(h, g, 1)
	assert(h.action == "brace" and not h.sweet)
	advance(h, g, 29) # brace ends
	h.press("light")
	advance(h, g, 1)
	assert(h.speed == 1.0 and h.momentum == 0.0)
	print("PASS sweet bonus timing rules (tap only, no held/early/late/leaked)")

func test_perfect_dodge_and_brace_rewards_and_charge() -> void:
	# Perfect dodge: charge=0.85, bonus=0.3, bank=1.2, skills.earn(12), sound('ready').
	var pair = fresh()
	var h = pair[0]
	var g = pair[1]
	h.press("dodge")
	advance(h, g, 3)
	assert(h.defend(g) == 0.0)
	assert(h.charge == 0.85 and is_equal_approx(h.bonus, 0.3) and is_equal_approx(h.bank, 1.2))
	assert(g.skills.earned == [12])
	assert(g.fx.sounds.has("ready"))

	# Perfect brace: preserves charge, doesn't shrink 0.3 bonus if already active, calls earn(12) + 'brace' + 'ready'.
	pair = fresh()
	h = pair[0]
	g = pair[1]
	h.bonus = 0.3
	h.press("brace")
	advance(h, g, 5)
	assert(h.defend(g) == 0.0)
	assert(h.action == "idle" and h.charge == 0.85 and is_equal_approx(h.bonus, 0.3 - 5.0 * STEP))
	assert(g.skills.earned == [12])
	assert(g.fx.sounds.has("brace") and g.fx.sounds.has("ready"))

	# Safe when game object has no skills property.
	var h_no = HAMMER_SCRIPT.new()
	var g_no = MockGameNoSkills.new()
	h_no.press("dodge")
	advance(h_no, g_no, 3)
	assert(h_no.defend(g_no) == 0.0 and h_no.charge == 0.85)
	advance(h_no, g_no, 10) # wait for dodge to end before bracing
	h_no.press("brace")
	advance(h_no, g_no, 5)
	assert(h_no.defend(g_no) == 0.0 and g_no.fx.sounds.has("brace"))
	print("PASS perfect dodge/brace charge, skills.earn(12), brace/ready sounds")

func test_rmb_queue_hygiene() -> void:
	# 1. Stale RMB release after buffer expired while charge==0 must NOT steal a later perfect brace charge.
	var pair = fresh()
	var h = pair[0]
	var g = pair[1]
	h.press("light")
	h.release("light")
	advance(h, g, 1) # cleave frame 0
	h.press("heavy")
	advance(h, g, 12) # buffer["heavy"] expired (0.20s), charge still 0.0
	h.release("heavy")
	advance(h, g, 1)
	assert(not h.released and not h.pending_sunder)
	advance(h, g, 20) # back to idle
	h.press("brace")
	advance(h, g, 5)
	h.defend(g) # perfect brace -> charge 0.85
	advance(h, g, 3)
	assert(h.action == "idle" and h.charge == 0.85)

	# 2. Quick RMB tap during Tier 0 Sunder must expire instead of queuing a second Sunder forever.
	pair = fresh()
	h = pair[0]
	g = pair[1]
	h.press("heavy")
	h.release("heavy")
	advance(h, g, 1)
	assert(h.action == "sunder" and h.tier == 0)
	advance(h, g, 5) # early in Sunder (28 frames left = 0.47s)
	h.press("heavy")
	h.release("heavy")
	advance(h, g, 9) # 0.15s passes -> pending_sunder expired
	assert(not h.pending_sunder)
	advance(h, g, 25)
	assert(h.action == "idle")

	# 3. RMB released mid-dodge STILL fires Sunder when dodge ends.
	pair = fresh()
	h = pair[0]
	g = pair[1]
	h.press("heavy")
	advance(h, g, 20)
	h.press("dodge")
	advance(h, g, 1) # dash = 0.1833s (> 0.15s!)
	h.release("heavy")
	advance(h, g, 12)
	assert(h.action == "sunder" and h.tier >= 1)

	# 4. Dodge cancels an uncharged pre-dodge pending_sunder.
	pair = fresh()
	h = pair[0]
	g = pair[1]
	h.press("light")
	h.release("light")
	advance(h, g, 18) # cleave frame 17, recovery 2 (dodgeable)
	h.pending_sunder = true
	h.pending_time = 0.15
	h.press("dodge")
	advance(h, g, 1)
	assert(h.dash > 0 and not h.pending_sunder)
	advance(h, g, 15)
	assert(h.action == "idle")

	# 5. Re-pressing RMB cancels an unspent pending_sunder.
	pair = fresh()
	h = pair[0]
	g = pair[1]
	h.pending_sunder = true
	h.pending_time = 0.15
	h.press("heavy")
	assert(h.charging and not h.pending_sunder and h.pending_time == 0.0)
	print("PASS RMB queue hygiene (no stale steal, expires, survives dodge)")

func run() -> void:
	test_dodge_and_link_windows()
	test_quick_release_full_recovery()
	test_charge_continuous_through_dodge_and_ready_sound()
	test_buffered_tap_survives_hitstop()
	test_sweet_bonus_timing_rules()
	test_perfect_dodge_and_brace_rewards_and_charge()
	test_rmb_queue_hygiene()
	print("PASS hammer_test.gd")
	quit()
