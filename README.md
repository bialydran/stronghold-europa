# Stronghold Europa

Solo endless siege demo for Godot 4.8. Start the Windows executable in `build` or open `project.godot` and press F5.

## Earthshatter combat trial

Select Earthshatter to play the standalone survival arena. No siege saves are read or changed. The first wave has 77 enemies. Press Tab, then H to restart with 254. Attackers alternate between frontal waves and flanks. Tab pauses for clickable equipment and controls. Press P there to toggle anti-aliasing for the trial. R retries from pause or defeat, retaining your choices. M returns to the title when paused.

- WASD moves, the cursor aims, and the wheel zooms. Hold LMB for a three-hit chain or time taps during recovery for a faster link. Strike three plants a fault.
- Hold RMB for 0.25 s to plant another fault, 0.55 s to pop those in the cone, or 0.85 s to chain connected faults. Place one against a wall or under a charging boar. Full Sunder spends 50 Momentum at 100.
- Space slides without dropping a charge. A perfect dodge refunds it. Shift or Mouse 4/5 braces. A perfect brace grants a full charge and 35 Momentum. Q pulls enemies onto faults.
- E vaults 6 m toward the cursor and plants a fault on landing. R interrupts nearby attackers and makes them take 25% more damage and stagger for four seconds.
- Kills, perfect dodges and perfect braces charge F. Cataclysm erupts in three pairs of opposing fault lines without consuming planted faults.
- 1 removes the rune. 2 links faults with lightning, 3 leaves burning ground, 4 launches enemies. Toggle G for gloves that explode shocked foes on charged or detonation kills. T grants free slides for three seconds on elite breaks or kills while the greaves are equipped.

## Endless siege

Defend the Carpathian keep. The attackers arrive from two passes, batter the outer walls and then converge on the courtyard gate. Captains join every fifth wave. If you fall, the siege continues during a four-second respawn. If the keep falls, the run ends.

## First siege

- Move with WASD. Orbit with the mouse and zoom with the wheel. Hold left click to strike. Aim toward a nearby enemy for soft targeting.
- Space dodges in your movement direction and vaults low defenses. Q hits the surrounding pack, E charges forward and R unleashes a weapon-specific ultimate.
- B places a defense ahead of you. Engineering raises up to six barricades. Get behind a group and hammer it into a barricade to trade wall durability for a crushing stun. Sacred seals detonate when you strike enemies standing inside them. Link up to five seals by placing them within roughly one diameter of one another.
- F demolishes the nearest eligible structure. Use it at the western bridge to drop enemies into the gorge and reroute attackers to the east. Your keep cannot be demolished.
- Press 1, 2 or 3 for one of three rewards after each wave. Tab hides or reveals the choices. Unclaimed rewards expire when the next wave clears. Persistent saves equipped items locally in Godot's user data folder. Fresh runs never touch that save.
- Esc pauses and releases the cursor. Choose Loadout on the title screen to change modes at the war table.

## Development

Run each `tests/*_test.gd` with the Godot console executable, for example `godot --headless --path . --script tests/earth_test.gd --quit-after 90`. Check for PASS lines and script errors.

The Windows export preset expects the Godot 4.8 Windows x86-64 release template at `build/template.exe`. Run `godot --headless --path . --export-release "Windows Desktop" "build/Stronghold Europa.exe"`. Only the resulting Stronghold Europa executable is needed to play.

The title and HUD use Cinzel under the SIL Open Font License (assets/Cinzel-OFL.txt). The war table uses simplified [Natural Earth](https://www.naturalearthdata.com/) 1:110m public-domain country boundaries. It is decorative. Campaign, other fronts, multiplayer and Steam integration are outside this demo.
