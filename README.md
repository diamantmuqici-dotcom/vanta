# VANTA — ROB RUNNER

No-key Roblox executor hub for ROB RUNNER. RightShift toggles the menu, Escape cancels bind capture.

## Loadstring

Direct:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/diamantmuqici-dotcom/vanta/main/RobRunner.lua"))()
```

CDN mirror (pinned to the sound release build):

```lua
loadstring(game:HttpGet("https://cdn.jsdelivr.net/gh/diamantmuqici-dotcom/vanta@1c54b0e/RobRunner.lua"))()
```

Loader with fallback mirrors:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/diamantmuqici-dotcom/vanta/main/VANTA_Loader.lua"))()
```

## Files

- `RobRunner.lua` — full hub (VANTA v3.0.0).
- `VANTA_Loader.lua` — fetches `RobRunner.lua` from GitHub raw, jsDelivr, Catbox, then local test URL.
- `sounds/*.wav` — 50 real recorded hit/kill presets (16-bit mono 44.1 kHz), fetched by the hub at runtime.

## Tabs

COMBAT · VISUALS · MOVEMENT · VEHICLE · LOOT · TARGETS · BLACKLIST · PREVIEW · BINDS · CONFIG

Config saves to `robrunner_ollie_config.json`.

## Config

The CONFIG tab has a Saved Configs panel: type a name and press SAVE AS CONFIG to capture every feature, slider, dropdown, sound, bind and blacklist entry. Each row has an editable name box plus LOAD, RENAME and DELETE. Up to 50 named configs are stored inside the same config file and survive re-exec. Quick Presets (Legit / Rage) are unsaved starting points; reset defaults leaves saved configs intact.

## Resolver

COMBAT -> Resolver leads aimbot, silent aim, trigger bot and auto kill by target velocity × lead time plus half ping. Modes: Hybrid (measured motion, rejects spoofed velocity), Velocity, Delta, MoveDir, LookVector, Zero.

## Sounds

The CONFIG tab exposes 50 shared hit/kill sound presets, led by `neverlose`, `gamesense`, `skeet`, `rust`, `uwu`. Every preset is a different real recorded clip stored under `sounds/<name>.wav`; `rust` is the Rust headshot sound and is used for both hit and kill when selected. On first play (and on startup for the seven configured cues) the hub fetches the WAV from GitHub raw or jsDelivr into `rr_ollie_snd_<name>.wav`, loads it with `getcustomasset`, and falls back to the built-in synth or pitched rbxasset sounds only if the executor cannot write custom assets or the download fails. Switching presets prunes unused WAVs. The Loader's Catbox mirror only serves `RobRunner.lua`, so `sounds/*.wav` still come from GitHub raw or jsDelivr.
