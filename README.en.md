# Ultraman NPCs for Garry’s Mod

[中文](README.md)

This source package contains the Sandbox Lua code and two readmes. In a separate test addon, put `lua/` next to matching, authorized copies of `models/`, `materials/` and `sound/`. Enable only one copy. Lua alone cannot display the characters. Old asset packs lack the new models.

| Game | ID | Fighters | Support | Placeable models |
|---|---|---:|---:|---:|
| Fighting Evolution 3 | FE3 | 50 | 21 | 47 |
| Fighting Evolution Rebirth | FER | 34 | 7 | 28 |
| Fighting Evolution 0 | FE0 | 17 | 0 | 16 |
| Ultraman Nexus | NX | 15 | 16 | 23 |
| All-Star Chronicle | ASC | 61 | 0 | 66 |
| Ultraman (PS2, 2004) | PS04 | 29 | 13 | 46 |
| Ultra Coliseum DX | DX | 102 | 4 | 17 |
| Total | | 308 | 61 | 243 |

Counts include distinct forms, game versions and factions. Support units also appear in the placeable model list. Some fighters have limited moves or lack walking or ranged attacks. Some transformation gestures and timer sounds are stand-ins.

## Play a match

Press **Q → NPCs**, spawn opponents from different factions on open ground and enable NPC thinking. Hold C and right-click a fighter, then choose **Control Ultra / Kaiju**. With the Ultraman NPCs tool, right-click to open the menu or Shift + right-click to take control. To transform, equip the changer, right-click to pick a form and left-click to start. Press R before the transformation finishes to cancel.

| Action | Keyboard and mouse | Controller |
| --- | --- | --- |
| Move, run, jump | WASD, Shift, Space or H | Left stick, RB, View |
| Light, heavy | J or LMB, K or E | X, Y |
| Skill, guard | L or RMB, F or I | B, A |
| Sidestep | Shift + sideways | RB + sideways |
| Close throw | G | Press X and Y together |
| Cycle targets, switch camera, exit | Ctrl, Alt, R | LB, R3, hold L3 |
| Team attack when prompted | E + RMB | Y + B |

Jump away from your opponent to backflip if your fighter has that move. Other jumpers hop back. Use Light or Heavy in the air, or tap just before landing to queue a ground attack. Throws need a compatible pair at close range. Otherwise the fighter tries a heavy strike. Press **R** or hold C and right-click to release control. Toggle **Control hints** in the tool panel.

A player-controlled pair must both agree to a team attack. Locking on leaves beam attacks under your control. Unarmed support units can move but cannot attack.

### Lead a squad

Aim at your own spawn and press **E** to start following. Press it again to dismiss. Hold C and right-click, or right-click with the tuning tool, to choose a follow, hold or dismiss order. Press E on a waiting unit to bring it back.

Your squad defends you first, then assists against the enemy you hit. Distant units regroup before fighting. Civilians can follow and flee. Unarmed vehicles cannot join. Stationary fighters defend their position.

### Use a finisher

**Fight style** follows the fighter's game by default. Other games use FE3. Switch in the tool panel or set `ufe_fight_style` to 0 for Auto, 1 for FE3, 2 for Rebirth or 3 for FE0. The Sandbox clock shows elapsed fight time.

- **Fighting Evolution 3** — Stun an opponent with a heavy attack, then choose a lit button with J, K, L, I or X, Y, B, A. Press Ctrl or LB to turn the page when more moves are available.
- **Rebirth** — Stand still and hold Shift or RB to charge. Press J, K, L or X, Y, B to pick a move. For more than three moves, keep charging and tap Ctrl or LB to turn the page. Release the charge button to use Ctrl or LB for target switching again. Dimmed moves are unavailable. Use Shift or RB while moving to run. Hold Heavy to charge a hit.
- **Fighting Evolution 0** — In the side view, press toward, down or away with Skill for the three tiers. With a free camera, use forward, sideways or back with Skill. Moves depend on the character and remaining energy.

### Pose and tune

- Open **Replay** from the tool panel or type `ufe_studio` to pick a fighter on the map. To preselect one, right-click them with the tool or hold C and right-click, then choose **Replay**. Drag the timeline to pause at a frame. Scroll to step through frames.
- Press **H** to hide or restore the menu. You can switch weapons and use the physics gun to move and rotate the fighter. In single player, hiding the menu also holds nearby actors, physics props and new spawns. You can pose multiple fighters in turn. In multiplayer only the selected fighter pauses. Choose **End replay** to release the scene.
- Use `ufe_tune_all` to manage entrance and idle animations, body lifetime and revive health. In multiplayer these settings are for admins.
- Use `ufe_tune_personal` to edit your own spawns. Body glow affects the entire fighter. Color cycle affects the selected part. Apply your changes before closing. Use `ufe_language en` or `ufe_language zh` to switch languages.
- Under **Global → External hits**, set damage from players and outside NPCs to 0 to prevent HP loss, or 1 for normal damage. Turn **Small melee** off to stop small attackers from hurting, pushing or knocking down giants in melee. Giants can still step on small enemies.
- **Poise (ext.)** ranges from 0.25× to 20× in Global and Character settings. Raise it to reduce staggers and knockdowns from players and NPCs outside this addon. Damage and combos between fighters in this addon stay the same.
- **Global → Other settings → Auto transform** starts enabled. Eligible AI hosts transform after repeated hits on the same kaiju deal very little damage. When the area is clear, they fly away if there is room, revert to human form and rest. Indoors they revert in place. Player control takes priority.

### Save a separate character

1. Edit a spawn under **Character**, choose **Save NPC** and enter a name of 1–18 characters.
2. Pick a pose and drag the frame slider. Left-drag to rotate, right-drag to pan and scroll to zoom. Click **Capture & save**. If the same base character already has a save with this name, click again to replace it.
3. Look under **Q → NPCs → the original category** for the new portrait with a **Custom** badge. The original remains available. Right-click the portrait to delete the local save. Already spawned NPCs stay in the world.

Settings and portraits stay in `data/ufe_characters/` on your computer. In multiplayer, other players see the NPC you spawn. Your local list and portraits stay private. Server spawn and tuning permissions still apply.

To check hit reactions, try sustained fire from a ranged NPC, then a melee attacker. Check whether the fighter can still attack. A short burst can deal fractional damage before the HP counter changes.

## Edit a local copy

1. Start at [registration](lua/autorun/ufe_duel.lua), the [base roster](lua/ufe/roster.lua), [extra games](lua/ufe/extra/) and [support units](lua/ufe/units/).
2. Find a fighter by ID in [move data](lua/ufe/data/). [Combat](lua/ufe/sv_actor.lua), [hit detection](lua/ufe/sv_targets.lua) and [controls](lua/ufe/control.lua) use these tables.
3. Edit your own copy and restart Sandbox to test. Changes to your fork do not automatically change the upstream project or Workshop item.

Presets live in `data/ufe_duel_presets.json` on the client. Global settings live in `data/ufe_duel_tuning.txt` on the server. By default, the server remembers applied settings for each player and spawn entry. Quick presets take effect immediately. Melee arena requires a melee attack, and Beam duel requires a damaging skill. Beam duel changes tactics and skill damage. The tooltip indicates whether the fighter has a clash-capable move. Switch forms to tune a move exclusive to a different form. Click a dimmed preset to see why it is unavailable. Choose **Apply to character** after manual edits. Undo and respawn to reuse your settings, excluding current HP and energy. Disable **Remember on spawn** before applying for a one-off edit, or choose **Use global settings** to clear the saved override. These files and settings are excluded from the source archive.

This addon was made with AI assistance. Please report issues with the game, character, map, scale, steps and any errors. If a fighter gets stuck in a T-pose after a hit, include the attacking NPC or Workshop link, the weapon, what the fighter was doing and whether it recovered. Remove personal information from logs or screenshots before sharing. Suggestions and edits to your own copy are welcome. This package includes no assets or asset licenses.
