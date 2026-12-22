# UFE Ultraman NPCs · Lua source

[中文说明](README.md)

This snapshot contains 628 runtime Lua files for Garry’s Mod Sandbox. The 177 spawn entries count alternate forms and separate ally and enemy variants.

| Game | ID | Entries |
| --- | --- | ---: |
| Ultraman Fighting Evolution 3 | FE3 | 50 |
| Ultraman Fighting Evolution Rebirth | FER | 34 |
| Ultraman Fighting Evolution 0 | FE0 | 17 |
| Ultraman Nexus | NX | 15 |
| Ultraman All-Star Chronicle | ASC | 61 |

## Requirements

The NPCs use the built-in GMod `base_nextbot`. They do not require VJ Base, DrGBase or a particular Workshop map. The main addon and both expansions share one `lua/` directory in this snapshot.

**This source archive cannot run on its own.** It omits models, materials, sound, icons and build tools. If you have matching assets that you are authorized to use, place `lua/`, `models/`, `materials/` and `sound/` side by side in an isolated test addon. Load only one copy of the addon to avoid duplicate registrations. In Sandbox, open **Q → NPCs** and spawn two opponents on open ground. Leave **Disable Thinking** unchecked.

## Code guide

- [Initialization and registration](lua/autorun/ufe_duel.lua) loads the [base roster](lua/ufe/roster.lua) and [additional rosters](lua/ufe/extra/) for FE0, NX and ASC.
- [Character data](lua/ufe/data/) contains move, animation and combat parameters used by [server behavior](lua/ufe/sv_actor.lua) and [target selection](lua/ufe/sv_targets.lua).
- The [tool](lua/weapons/gmod_tool/stools/ufe_tuner.lua) opens [global settings](lua/ufe/cl_tune.lua) and the [character editor](lua/ufe/cl_personal.lua). See [language handling](lua/ufe/cl_language.lua) and the [English text](lua/ufe/english.lua) for localization.

## Controls

| Console command | Action |
| --- | --- |
| `ufe_language en` or `ufe_language zh` | Switch to English or Chinese |
| `ufe_tune_all` | Open global settings |
| `ufe_tune_personal` | Open the list of active characters |
| `ufe_actions` | Open the replay viewer for the targeted character |
| `ufe_screen_shake 0` | Disable local screen shake. Use 100 to restore the default |

With English active, open **Q → Tools → UFE · Ultraman NPCs → Ultraman NPCs**. In multiplayer, admins can adjust all characters. Other players can edit characters they spawned.

## Data and distribution

The client stores presets in `data/ufe_duel_presets.json`. The server stores global settings in `data/ufe_duel_tuning.txt`. Both files are excluded. The current game server can read the selected addon language and shake strength. Applying a preset synchronizes its character settings. Preset names stay on the client.

The snapshot includes Lua data tables needed at runtime. It contains no art or audio assets and grants no license to them. Check permissions for code, data and assets separately before distribution.
