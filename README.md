# VANTA — ROB RUSH / ROB RUNNER

No-key Roblox executor hub for ROB RUSH and ROB RUNNER. RightShift toggles the menu, Escape cancels bind capture. The multi-game loader detects the current game and loads the matching hub.

## Loadstring

Auto-detect loader (recommended — checks the game then loads RobRush.lua or RobRunner.lua):

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/diamantmuqici-dotcom/vanta/main/VANTA_Loader.lua"))()
```

Direct — ROB RUSH:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/diamantmuqici-dotcom/vanta/main/RobRush.lua"))()
```

Direct — ROB RUNNER:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/diamantmuqici-dotcom/vanta/main/RobRunner.lua"))()
```

## Files

- `VANTA_Loader.lua` — multi-game loader (v2.0.0). Detects the active game by PlaceId, GameId (universe), then game name, checks the supported list, and loads the matching script from the first mirror that answers.
- `RobRush.lua` — full ROB RUSH hub (VANTA v4.1.0).
- `RobRunner.lua` — full ROB RUNNER hub (VANTA v3.2.0).
- `sounds/*.wav` — 51 hit/kill presets (16-bit mono 44.1 kHz), fetched by the hubs at runtime.

## Loader

- Supported games table: `robrush` (place `114707381191026`, aliases `134478737307892`; universes `10792841833`, `10778875696`) -> `RobRush.lua`; `robrunner` (place `139717965046492`; universe `10779256961`) -> `RobRunner.lua`.
- Fast path matches `game.PlaceId` or `game.GameId` against the whitelist. If an update moves the game, the loader reads `MarketplaceService:GetProductInfo` and the `games.roblox.com` title, then matches by name.
- Every game has the same mirrored URL fallbacks: GitHub raw `main`, jsDelivr `@main`, then the local test URL `http://127.0.0.1:8787/<file>`. The old pinned jsDelivr and Catbox mirrors were dropped so a stale hub cannot load.
- The chosen source must contain the game's header marker before it compiles, so a stale mirror cannot load the wrong hub.
- Unsupported game: the loader prints one supported-games line with place IDs and returns without loading. Force a specific hub for testing with `getgenv().VANTA_ForceGame = "robrush"` or `"robrunner"`.
- On success: `getgenv().VANTA_ActiveGame` holds `{ id, name, placeId, universeId, loadedFrom }`; the hub prints the game name, version and FPS in its status bar.

## Chams & Menu

- **Player chams**: world-space `Highlight` over every valid player, colored by role (Police blue, Civilian gray, Criminal red, priority cyan). Chams Color Mode overrides every player with Cyan, Purple, Gold, Lime, Red or Rainbow (animated hue). Chams Opacity slider (0.15 solid to 0.95 faint), Chams Pulse breathes the fill, Chams Through Walls uses `AlwaysOnTop`.
- **Car chams**: `Highlight` over every VehicleSeat model. Color by vehicle type: Police blue, SWAT/Armored red, truck/van yellow, all other cars orange. Car Chams Opacity slider, Car Chams Through Walls toggle, Car ESP Driver Name tags the occupying player next to the vehicle name.
- **Menu**: sidebar tab search filter, active tab gradient indicator, animated page slide on tab switch, tweened toggle knobs, row strokes, per-page descriptions, status bar with detected game + live FPS counter colored green/amber/red.
- New VISUALS toggles are saved in the config file and listed in the BINDS tab; sliders and dropdowns are saved in config. New STEALTH tab exposes the anti-cheat Stealth Guard switches.

## Tabs

COMBAT · VISUALS · MOVEMENT · VEHICLE · LOOT · CUSTOMIZATION · STEALTH · TARGETS · BLACKLIST · PREVIEW · BINDS · CONFIG

ROB RUSH config saves to `robrush_vanta_config.json`; ROB RUNNER saves to `robrunner_ollie_config.json`.

## Config

The CONFIG tab has a Saved Configs panel: type a name and press SAVE AS CONFIG to capture every feature, slider, dropdown, sound, bind and blacklist entry. Each row has an editable name box plus LOAD, RENAME and DELETE. Up to 50 named configs are stored inside the same config file and survive re-exec. Quick Presets (Legit / Rage) are unsaved starting points; reset defaults leaves saved configs intact.

## Resolver

COMBAT -> Resolver leads aimbot, silent aim, trigger bot and auto kill by target velocity × lead time plus half ping. Modes: Hybrid (measured motion, rejects spoofed velocity), Velocity, Delta, MoveDir, LookVector, Zero.

## Sounds

The CONFIG tab exposes 51 shared hit/kill sound presets, led by `neverlose`, `gamesense`, `skeet`, `rust`, `uwu`. Every preset is a different clip stored under `sounds/<name>.wav`; `rust` is the Rust headshot sound and `triple t` is the Tung Tung Tung Sahur / triple-t knock pattern. On first play (and on startup for the seven configured cues) the hub fetches the WAV from GitHub raw or jsDelivr into `rr_ollie_snd_<name>.wav`, loads it with `getcustomasset`, and falls back to the built-in synth or pitched rbxasset sounds only if the executor cannot write custom assets or the download fails. Switching presets prunes unused WAVs. The Loader's Catbox mirror only serves `RobRunner.lua`, so `sounds/*.wav` still come from GitHub raw or jsDelivr.

## Customization

The CUSTOMIZATION tab is client-local visuals only — nothing is written to network state, hitboxes or damage stay on your real character.

- **Custom Character** replaces what you see on your own avatar. Rigs: `Tung Tung Tung Sahur` (wooden kentongan log body, big cartoon eyes, toothy grin, bare feet and a swinging wooden bat), `Neon Runner`, `Golden Pharaoh`, `Frost Warden`, `Crimson Oni`. The rig is rendered in a hidden `ViewportFrame` overlay under the same protected parent as the menu, with a viewport camera copying the active camera each frame and the rig placed at `HumanoidRootPart` (scaled 1.3x about the feet to cover the avatar silhouette). Nothing is added to `Workspace` and no character part properties are written; the overlay hides in first person and when world geometry blocks sight of the character. Idle bob and bat swing can be toggled; the rig rebuilds on respawn and restores on `None`, config reload or unload.
- **Gun Color** recolors your held weapon locally. Presets: Purple, Rainbow, Cyan, Gold, Crimson, Emerald, Pink, Ice, Fire, Galaxy, Toxic, Void and Custom hex (`#RRGGBB`). Styles: Matte, Neon, Metallic, Glow (adds a Highlight glow). Animated presets run at the Animated Color Speed slider; Gun Aura Particles adds a ParticleEmitter. Original Color and Material are restored on Off, unequip/despawn, config reload or unload. Scans the equipped Tool, CurrentCamera viewmodel, and nearby weapon models matching the equipped weapon Id/Name.

## Rage / Auto Kill Ammo Guard

`Ammo Guard (No Wasted Shots)` plus the reworked `rrFireAt`:

- Auto Kill respects the weapon's real fire interval (no forced wallbang / forced 0.03s gate unless Rapid Fire is on).
- Shots are never faked through walls: every pellet is a real raycast and aimbot, silent aim, trigger bot and auto kill refuse cover-only shots before `Fire` is called. Wallbang ship-through was removed because the server re-raycasts the direction; blocked shots return `blocked` and never spend ammo.
- Insta Reload runs at 0.1 ms per-frame cadence (`INSTA_RELOAD_INTERVAL = 0.0001`, 0.35s burst): Reload is sent every RenderStepped frame while empty, the local `Reloading` lock is cleared and the magazine is staged full, and Insta Reload takes priority over Auto Switch so an empty mag actually reloads.
- Ammo Guard tracks shots in flight per victim: firing pauses once pending shots cover `HP + Armor` (armor included), `HitConfirm` spends one per hit, `KillFeed` clears the target, and pending shots expire after 0.65s.
- Dead targets, `ForceField`-protected characters, blacklisted players, out-of-range targets, melee and empty magazines refuse the shot without calling the fire remote; empty mags share one throttled Reload/Auto-Switch request.
- Smart Auto Kill scoring prefers visible targets, low HP, low Armor, fewer shots-to-kill, targets facing you or firing at you (Shooter/FireFx) and a small bag-value nudge; Sticky Target Lock keeps a live target (and a target with pending shots) until another beats it by >20 or it dies / reaches 150 confirmed damage / leaves range / enters a green safezone / is blacklisted.
- Smart Rapid Fire tracks confirmed HitConfirm damage per victim: at 150 damage, death, Down, KillFeed or a dead Humanoid it stops firing on that player and Auto Kill switches to the next live target in the same frame.

## Hit / Miss Log + Self-Learning Roles

- Hit log prints and shows on the top-right HUD: `HIT  <player>  dmg <amount>  <hitchance>%` (victim name, damage dealt, hitchance at fire time).
- Miss log shows `MISS  <player>  <reason>  <hitchance>%` for skipped or failed targets: `target was civilian`, `target was behind a wall (Visible Only)`, `shot blocked by cover (no wallbang)`, `shot missed (no HitConfirm)` / `N shots missed (no HitConfirm)`, `2 shots missed ...`. Hitchance is computed from target speed, ping (Stats Data Ping), range and a direct line-of-sight raycast.
- Self-learning: a miss logged as `target was civilian` immediately marks that player Civilian in `S.roleLearned` for the session (persists across respawns), so target selection never picks them again. If FireFx later shows them shooting, the learned Civilian tag is cleared and they resolve Criminal again. Logs also print to the console with `print("[RR HIT] ...")` / `print("[RR MISS] ...")`.

## Emotes (H key / EMO touch button)

- Press H (or tap EMO on mobile) to open the emote wheel with 16 Fortnite-style emotes: Take the L, Floss, Orange Justice, Best Mates, Electro Shuffle, Fresh, Reanimated, Ride the Pony, Default Dance, Hype, Twist, Laugh It Up, Whip, The Worm, Macarena, Groove Jam. Click one or press 1-9, Escape closes the wheel.
- Not just a visual label: every emote plays a real procedural R6/R15 animation on the character's Motor6D joints (`Motor6D.C0` driven every frame with original C0 restored on stop), and also calls `Humanoid:PlayEmote` plus any game emote remote (`*emote*` RemoteEvent/RemoteFunction in ReplicatedStorage) when present so the server/game emote system sees it. Emotes cancel on movement, jumping, firing, death or sitting.

## Mobile / Touch Support

- Auto-detects touch devices (`UserInputService.TouchEnabled`). The 1020x640 window scales to fit any viewport via `UIScale` (`ui.updateMainScale`).
- Floating draggable RR button opens/closes the menu. Touch buttons: AIM, AK (auto kill), FLY, NC (noclip), LOOT, EMO toggles; UP/DN hold buttons drive fly vertical input via `S.touchVertical`.
- Touch tap on the game world fires a short aim/trigger pulse (no Mouse1 needed); touch flight reads `Humanoid.MoveDirection` when no keys are available.

## Smart Fly / Smart Noclip Ground Guard

- Shared `rrGroundProbe` (raycast down from root, ignoring the local character, effects, loot, zones and water) plus `rrGroundGuard` keep both smart movement modes above the floor.
- Smart Fly: inertia Lerp + hover, clamps downward velocity at 2.9 studs above the detected/remembered floor, refuses down input at the floor and snaps up if the character is ever below it. `voidProtect` shares the same floor bound.
- Smart Noclip: phases body/torso/limb parts only while overlapping or moving into geometry, restores `CanCollide` on open ground, skips Tools and accessories, and runs the ground guard every frame while noclip is active (classic noclip too) so phasing never sinks the character underground. Last known floor Y is remembered as a fallback when no floor is under the root.

## Movement Safety Guard

After the server-side movement audit update, every movement runtime path clamps to stale-proof limits even when an old saved config or over-range profile carries a higher number:

- Walk Speed clamped to 8-24, Jump Power to 20-60, Spin Speed to 90-360 deg/s.
- Infinite Jump vertical boost capped at 60 with a 0.30s cooldown.
- Character Fly total velocity capped at 20 studs/s, velocity-only, no PlatformStand and no CFrame write.
- Car Fly drives with `AssemblyLinearVelocity` only: horizontal 30, vertical 12, no `PivotTo` model teleport; releasing keys lets the car settle with normal physics.
- Auto Loot reach capped at 12 studs and each prompt's own `MaxActivationDistance`, maximum two prompts per pass, 1s per-prompt cooldown.
- Saved profiles are sanitized and over-cap profile values are clamped by the widget bounds on load. Noclip still toggles character `CanCollide` and remains a high-risk toggle; it is off by default and is not shielded by the speed clamps.
