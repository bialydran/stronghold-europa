extends RefCounted

# Static definitions for Stronghold Europa's Dungeon Defenders mode:
# 4 medieval hero classes, 16 autonomous defenses, 6 gear slots, loot tables, and waves.

const MAX_DU := 80
const HERO_SWAP_COMBAT_CD := 6.0
const RELIQUARY_MAX_HP := 1000.0
const HERO_RESPAWN_TIME := 4.0

const RARITIES := [
	{"id": "common", "name": "Common", "color": Color("e2e6ef"), "mult": 1.0, "gold": 20},
	{"id": "fine", "name": "Fine", "color": Color("58e07c"), "mult": 1.35, "gold": 45},
	{"id": "rare", "name": "Rare", "color": Color("4ca6ff"), "mult": 1.75, "gold": 95},
	{"id": "epic", "name": "Epic", "color": Color("c26bff"), "mult": 2.30, "gold": 190},
	{"id": "mythic", "name": "Mythic", "color": Color("ffbe42"), "mult": 3.00, "gold": 360},
]

const SLOTS := ["weapon", "helm", "chest", "gauntlets", "greaves", "relic"]

const SLOT_LABELS := {
	"weapon": "Weapon",
	"helm": "Helm",
	"chest": "Cuirass",
	"gauntlets": "Gauntlets",
	"greaves": "Greaves",
	"relic": "Relic",
}

const HEROES := [
	{
		"id": "vanguard",
		"name": "Vanguard",
		"title": "Hammer Knight",
		"color": Color("4a8ce8"),
		"accent": Color("f5cc84"),
		"hp": 220.0,
		"speed": 8.4,
		"weapon_kind": "hammer",
		"defenses": ["barricade", "ballista", "flail", "cauldron"],
		"skills": [
			{"key": "1", "name": "Hammer Chain", "desc": "3-hit cleave, sweep, overhead. Finisher plants a Fault."},
			{"key": "2", "name": "Charged Sunder", "desc": "Hold to charge. Tier 1 plants Fault, Tier 2/3 detonates Faults."},
			{"key": "Q", "name": "Upheaval", "desc": "Pull nearby enemies inward onto Faults."},
			{"key": "E", "name": "Vault Slam", "desc": "Leap forward and slam, planting a Fault."},
			{"key": "R", "name": "Shatter Roar", "desc": "Interrupt and apply +25% Brittle."},
			{"key": "F", "name": "Cataclysm", "desc": "6 radial Fault Lines (requires 100 Ult)."},
		],
		"base_stats": {"vitality": 14, "might": 12, "haste": 6, "focus": 8, "fort": 14, "power": 10, "cadence": 8, "reach": 8},
	},
	{
		"id": "magus",
		"name": "Magus",
		"title": "Pyromancer",
		"color": Color("9d5ce6"),
		"accent": Color("6ce0ff"),
		"hp": 150.0,
		"speed": 8.8,
		"weapon_kind": "staff",
		"defenses": ["obelisk", "brazier", "spire", "frost"],
		"skills": [
			{"key": "1", "name": "Arcane Bolt", "desc": "Fast ranged bolt with homing curve."},
			{"key": "2", "name": "Arcane Lance", "desc": "Piercing beam down a lane."},
			{"key": "Q", "name": "Mana Wave", "desc": "Knock back surrounding enemies."},
			{"key": "E", "name": "Blink Step", "desc": "Teleport forward through threats."},
			{"key": "R", "name": "Overcharge", "desc": "Repair and haste nearby defenses for 6s."},
			{"key": "F", "name": "Meteor Storm", "desc": "Call fiery meteors around your target."},
		],
		"base_stats": {"vitality": 8, "might": 10, "haste": 8, "focus": 14, "fort": 8, "power": 15, "cadence": 12, "reach": 12},
	},
	{
		"id": "arbalest",
		"name": "Arbalest",
		"title": "Siege Sapper",
		"color": Color("3ea868"),
		"accent": Color("ffd166"),
		"hp": 165.0,
		"speed": 9.6,
		"weapon_kind": "crossbow",
		"defenses": ["spike_pit", "powder_mine", "gas_trap", "tar_snare"],
		"skills": [
			{"key": "1", "name": "Rapid Bolt", "desc": "High-rate repeating crossbow shot."},
			{"key": "2", "name": "Piercing Shot", "desc": "Heavy bolt piercing through ranks."},
			{"key": "Q", "name": "Fan of Bolts", "desc": "5-bolt spread cone."},
			{"key": "E", "name": "Evade Roll", "desc": "Quick roll that drops slowing caltrops."},
			{"key": "R", "name": "Hunter's Mark", "desc": "Enemies in area take +35% damage."},
			{"key": "F", "name": "Arrow Rain", "desc": "Sustained volley over target zone."},
		],
		"base_stats": {"vitality": 9, "might": 14, "haste": 14, "focus": 9, "fort": 10, "power": 13, "cadence": 13, "reach": 10},
	},
	{
		"id": "warden",
		"name": "Warden",
		"title": "Templar",
		"color": Color("e0a93a"),
		"accent": Color("9df2ff"),
		"hp": 195.0,
		"speed": 9.0,
		"weapon_kind": "halberd",
		"defenses": ["ensnare_ward", "voltaic_ward", "sunder_ward", "sanctuary_ward"],
		"skills": [
			{"key": "1", "name": "Radiant Sweep", "desc": "Halberd slash that fires a short light wave."},
			{"key": "2", "name": "Judgment Lance", "desc": "Long radiant thrust piercing enemies."},
			{"key": "Q", "name": "Whirling Pole", "desc": "360 halberd cleave with stun."},
			{"key": "E", "name": "Hero Banner", "desc": "+35% Hero attack and move speed for 8s."},
			{"key": "R", "name": "Tower Hymn", "desc": "+45% attack speed and damage to nearby defenses for 8s."},
			{"key": "F", "name": "Solar Wrath", "desc": "Smite enemies in a wide radiant burst and heal."},
		],
		"base_stats": {"vitality": 12, "might": 11, "haste": 10, "focus": 12, "fort": 12, "power": 11, "cadence": 10, "reach": 15},
	},
]

const DEFENSES := {
	# Vanguard (Fortifications & Siege Engines)
	"barricade": {
		"name": "Spike Barricade", "short": "Barricade", "hero": "vanguard", "kind": "blockade",
		"du": 3, "mana": 40, "hp": 440.0, "dmg": 26.0, "rate": 1.0, "range": 2.4, "arc": 360.0,
		"radius": 1.65, "color": Color("c78d4a"),
		"desc": "Blocks enemies, reflects melee damage, triggers wall-splat stuns.",
	},
	"ballista": {
		"name": "Heavy Ballista", "short": "Ballista", "hero": "vanguard", "kind": "turret",
		"du": 6, "mana": 80, "hp": 250.0, "dmg": 88.0, "rate": 1.25, "range": 19.0, "arc": 65.0,
		"radius": 1.1, "color": Color("d4a456"), "pierce": 4,
		"desc": "Fires piercing bolts down a lane. Shreds elites and sappers.",
	},
	"flail": {
		"name": "Whirling Flail", "short": "Flail", "hero": "vanguard", "kind": "turret",
		"du": 5, "mana": 70, "hp": 340.0, "dmg": 46.0, "rate": 0.72, "range": 3.8, "arc": 360.0,
		"radius": 1.15, "color": Color("9aa6ba"), "aoe": 3.8,
		"desc": "Spinning spiked mill that cleaves surrounding packs.",
	},
	"cauldron": {
		"name": "Oil Mortar", "short": "Oil Mortar", "hero": "vanguard", "kind": "turret",
		"du": 7, "mana": 100, "hp": 230.0, "dmg": 92.0, "rate": 2.1, "range": 16.5, "arc": 360.0,
		"radius": 1.2, "color": Color("e86b2a"), "aoe": 3.9, "burn": true,
		"desc": "Lobs flaming oil pots with heavy AoE splash and burning ground.",
	},
	# Magus (Arcane & Elemental Towers)
	"obelisk": {
		"name": "Rune Obelisk", "short": "Obelisk", "hero": "magus", "kind": "turret",
		"du": 3, "mana": 45, "hp": 210.0, "dmg": 34.0, "rate": 0.58, "range": 14.5, "arc": 360.0,
		"radius": 0.9, "color": Color("58b4ff"),
		"desc": "Fast-firing arcane bolts for cheap lane coverage.",
	},
	"brazier": {
		"name": "Flame Brazier", "short": "Brazier", "hero": "magus", "kind": "turret",
		"du": 5, "mana": 75, "hp": 240.0, "dmg": 32.0, "rate": 0.45, "range": 8.5, "arc": 78.0,
		"radius": 1.0, "color": Color("ff6e30"), "burn": true,
		"desc": "Continuous fire cone. Deals +50% damage to oiled enemies.",
	},
	"spire": {
		"name": "Storm Spire", "short": "Storm Spire", "hero": "magus", "kind": "turret",
		"du": 7, "mana": 110, "hp": 220.0, "dmg": 68.0, "rate": 1.25, "range": 13.5, "arc": 360.0,
		"radius": 1.0, "color": Color("9e7cff"), "chain": 5, "shock": true,
		"desc": "Chain lightning jumps up to 5 foes and applies Shock.",
	},
	"frost": {
		"name": "Frost Bastion", "short": "Frost", "hero": "magus", "kind": "turret",
		"du": 4, "mana": 65, "hp": 260.0, "dmg": 28.0, "rate": 1.35, "range": 7.5, "arc": 360.0,
		"radius": 1.0, "color": Color("72e8ff"), "aoe": 7.5, "chill": true,
		"desc": "Chilling pulse that slows and applies Brittle (+25% dmg taken).",
	},
	# Arbalest (Ground Traps - ignored by melee aggro)
	"spike_pit": {
		"name": "Spike Pit", "short": "Spike Pit", "hero": "arbalest", "kind": "trap",
		"du": 3, "mana": 35, "hp": 18.0, "dmg": 68.0, "rate": 1.1, "range": 2.9, "arc": 360.0,
		"radius": 1.2, "color": Color("b8986b"),
		"desc": "Hidden floor spikes that pierce and slow enemies walking over them.",
	},
	"powder_mine": {
		"name": "Powder Mine", "short": "Mine", "hero": "arbalest", "kind": "trap",
		"du": 4, "mana": 60, "hp": 11.0, "dmg": 155.0, "rate": 2.2, "range": 4.2, "arc": 360.0,
		"radius": 1.2, "color": Color("ff5c38"), "burn": true,
		"desc": "Heavy explosive mine that blasts packs and staggers elites.",
	},
	"gas_trap": {
		"name": "Alchemist Vial", "short": "Gas Trap", "hero": "arbalest", "kind": "trap",
		"du": 4, "mana": 55, "hp": 14.0, "dmg": 34.0, "rate": 2.0, "range": 4.0, "arc": 360.0,
		"radius": 1.2, "color": Color("64db5c"), "poison": true,
		"desc": "Releases a toxic cloud dealing rapid poison damage and Brittle.",
	},
	"tar_snare": {
		"name": "Tar Snare", "short": "Tar Snare", "hero": "arbalest", "kind": "trap",
		"du": 3, "mana": 40, "hp": 22.0, "dmg": 16.0, "rate": 1.4, "range": 4.0, "arc": 360.0,
		"radius": 1.2, "color": Color("3f3834"), "oil": true,
		"desc": "Coats enemies in pitch: heavy slow and +50% fire damage taken.",
	},
	# Warden (Sacred Auras - wide rings, ignored by melee aggro)
	"ensnare_ward": {
		"name": "Ensnare Ward", "short": "Ensnare", "hero": "warden", "kind": "aura",
		"du": 3, "mana": 45, "hp": 120.0, "dmg": 6.0, "rate": 0.45, "range": 5.6, "arc": 360.0,
		"radius": 1.1, "color": Color("54d9ff"),
		"desc": "Wide sacred field that slows all enemies inside by 50%.",
	},
	"voltaic_ward": {
		"name": "Voltaic Ward", "short": "Voltaic", "hero": "warden", "kind": "aura",
		"du": 4, "mana": 65, "hp": 110.0, "dmg": 26.0, "rate": 0.55, "range": 5.2, "arc": 360.0,
		"radius": 1.1, "color": Color("b080ff"), "shock": true,
		"desc": "Continuously zaps enemies inside and primes Shock combos.",
	},
	"sunder_ward": {
		"name": "Sunder Ward", "short": "Sunder", "hero": "warden", "kind": "aura",
		"du": 5, "mana": 80, "hp": 110.0, "dmg": 10.0, "rate": 0.6, "range": 5.2, "arc": 360.0,
		"radius": 1.1, "color": Color("ff7854"),
		"desc": "Weakens enemy attacks by 40% and applies Brittle.",
	},
	"sanctuary_ward": {
		"name": "Sanctuary Ward", "short": "Sanctuary", "hero": "warden", "kind": "aura",
		"du": 4, "mana": 60, "hp": 120.0, "dmg": 0.0, "rate": 0.75, "range": 5.6, "arc": 360.0,
		"radius": 1.1, "color": Color("6bf09a"),
		"desc": "Heals nearby heroes and regenerates barricades and towers.",
	},
}

const ITEM_PREFIXES := [
	"Carpathian", "Ironbound", "Gilded", "Runeforged", "Siegebreaker",
	"Templar", "Stormborn", "Ashen", "Bastion", "Valiant", "Warden's", "Sapper's",
]

const ITEM_BASES := {
	"weapon": ["Warhammer", "Greatmaul", "Sunstaff", "Arbalest", "Halberd", "Sledge"],
	"helm": ["Greathelm", "Crown", "Cowl", "Barbute", "Circlet"],
	"chest": ["Breastplate", "Brigandine", "Mantle", "Hauberk", "Tabard"],
	"gauntlets": ["Gauntlets", "Vambraces", "Bracers", "Grips"],
	"greaves": ["Greaves", "Sabatons", "Treads", "Boots"],
	"relic": ["Signet", "Medallion", "Censer", "Talisman", "Seal"],
}


static func hero_def(idx: int) -> Dictionary:
	return HEROES[clampi(idx, 0, HEROES.size() - 1)]


static func defense_def(id: String) -> Dictionary:
	return DEFENSES.get(id, DEFENSES["barricade"])


static func upgrade_cost(def_id: String, current_tier: int) -> int:
	var base_mana: int = int(defense_def(def_id).mana)
	return roundi(base_mana * (0.65 + current_tier * 0.45))


static func roll_loot(wave: int, rng: RandomNumberGenerator, force_min_rarity: int = 0) -> Dictionary:
	var roll := rng.randf() + minf(0.32, wave * 0.045)
	var rarity_idx := 0
	if roll > 1.08:
		rarity_idx = 4
	elif roll > 0.88:
		rarity_idx = 3
	elif roll > 0.62:
		rarity_idx = 2
	elif roll > 0.34:
		rarity_idx = 1
	rarity_idx = maxi(rarity_idx, force_min_rarity)
	var rar: Dictionary = RARITIES[rarity_idx]
	var slot: String = SLOTS[rng.randi_range(0, SLOTS.size() - 1)]
	var bases: Array = ITEM_BASES[slot]
	var item_name := "%s %s" % [
		ITEM_PREFIXES[rng.randi_range(0, ITEM_PREFIXES.size() - 1)],
		bases[rng.randi_range(0, bases.size() - 1)],
	]
	var budget := (6.0 + wave * 2.8) * float(rar.mult)
	var hero_keys := ["vitality", "might", "haste", "focus"]
	var def_keys := ["fort", "power", "cadence", "reach"]
	var stats := {
		"vitality": 0, "might": 0, "haste": 0, "focus": 0,
		"fort": 0, "power": 0, "cadence": 0, "reach": 0,
	}
	# Roll 2 hero stats and 2 defense stats so every item creates a meaningful Hero vs Defense choice.
	var h1: String = hero_keys[rng.randi_range(0, 3)]
	var h2: String = hero_keys[rng.randi_range(0, 3)]
	var d1: String = def_keys[rng.randi_range(0, 3)]
	var d2: String = def_keys[rng.randi_range(0, 3)]
	var hero_bias := rng.randf_range(0.30, 0.70)
	stats[h1] += maxi(1, roundi(budget * hero_bias * 0.62))
	stats[h2] += maxi(1, roundi(budget * hero_bias * 0.38))
	stats[d1] += maxi(1, roundi(budget * (1.0 - hero_bias) * 0.62))
	stats[d2] += maxi(1, roundi(budget * (1.0 - hero_bias) * 0.38))
	return {
		"name": item_name,
		"slot": slot,
		"rarity": rarity_idx,
		"rarity_name": rar.name,
		"color": rar.color,
		"gold": roundi(float(rar.gold) * (1.0 + wave * 0.18)),
		"mana_value": roundi(14 + rarity_idx * 14 + wave * 3),
		"stats": stats,
	}


static func wave_plan(wave: int) -> Dictionary:
	# Returns gate -> array of {kind, count}
	var scale := 1.0 + maxf(0.0, float(wave - 1)) * 0.28
	var plan := {"north": [], "west": [], "east": []}
	if wave == 1:
		plan.north = [{"kind": "imp", "count": 14}, {"kind": "wolf", "count": 3}]
		plan.west = [{"kind": "imp", "count": 10}, {"kind": "wolf", "count": 2}]
		return plan
	if wave == 2:
		plan.north = [{"kind": "imp", "count": 14}, {"kind": "archer", "count": 4}]
		plan.west = [{"kind": "imp", "count": 10}, {"kind": "wolf", "count": 4}]
		plan.east = [{"kind": "imp", "count": 12}, {"kind": "archer", "count": 3}]
		return plan
	if wave == 3:
		plan.north = [{"kind": "imp", "count": 16}, {"kind": "elite", "count": 2}, {"kind": "sapper", "count": 2}]
		plan.west = [{"kind": "imp", "count": 12}, {"kind": "archer", "count": 4}, {"kind": "wolf", "count": 4}]
		plan.east = [{"kind": "imp", "count": 14}, {"kind": "sapper", "count": 2}, {"kind": "elite", "count": 1}]
		return plan
	if wave == 4:
		plan.north = [{"kind": "imp", "count": 18}, {"kind": "boar", "count": 1}, {"kind": "elite", "count": 2}, {"kind": "archer", "count": 4}]
		plan.west = [{"kind": "imp", "count": 14}, {"kind": "sapper", "count": 3}, {"kind": "elite", "count": 2}]
		plan.east = [{"kind": "imp", "count": 16}, {"kind": "wolf", "count": 6}, {"kind": "archer", "count": 4}, {"kind": "sapper", "count": 2}]
		return plan
	# Wave 5+ (Boss every 5th wave)
	var imp_n := roundi(14 * scale)
	var elite_n := maxi(2, roundi(1.4 * scale))
	var archer_n := maxi(3, roundi(2.5 * scale))
	var sapper_n := maxi(2, roundi(1.6 * scale))
	plan.north = [{"kind": "imp", "count": imp_n}, {"kind": "elite", "count": elite_n}, {"kind": "boar", "count": maxi(1, wave / 4)}, {"kind": "archer", "count": archer_n}]
	if wave % 5 == 0:
		plan.north.append({"kind": "boss", "count": 1})
	plan.west = [{"kind": "imp", "count": roundi(imp_n * 0.8)}, {"kind": "sapper", "count": sapper_n}, {"kind": "elite", "count": maxi(1, elite_n - 1)}, {"kind": "wolf", "count": maxi(4, roundi(3 * scale))}]
	plan.east = [{"kind": "imp", "count": roundi(imp_n * 0.85)}, {"kind": "archer", "count": archer_n}, {"kind": "sapper", "count": sapper_n}, {"kind": "elite", "count": maxi(1, elite_n - 1)}]
	return plan
