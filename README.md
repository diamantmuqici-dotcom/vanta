# VANTA — ROB RUNNER

No-key Roblox executor hub for ROB RUNNER. RightShift toggles the menu, Escape cancels bind capture.

## Loadstring

Direct:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/diamantmuqici-dotcom/vanta/main/RobRunner.lua"))()
```

CDN mirror:

```lua
loadstring(game:HttpGet("https://cdn.jsdelivr.net/gh/diamantmuqici-dotcom/vanta@main/RobRunner.lua"))()
```

Loader with fallback mirrors:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/diamantmuqici-dotcom/vanta/main/VANTA_Loader.lua"))()
```

## Files

- `RobRunner.lua` — full hub (VANTA v3.0.0).
- `VANTA_Loader.lua` — fetches `RobRunner.lua` from GitHub raw, jsDelivr, Catbox, then local test URL.

## Tabs

COMBAT · VISUALS · MOVEMENT · VEHICLE · LOOT · TARGETS · BLACKLIST · PREVIEW · BINDS · CONFIG

Config saves to `robrunner_ollie_config.json`.
