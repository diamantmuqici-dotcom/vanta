-- ROB RUSH | VANTA
-- Lua / Roblox executor script. No key system.
-- right shift toggles the menu. ESP tab is now VISUALS.
-- ROB RUSH build: multi-path adapter, stealth guard (humanized remote
-- timing + rate caps + safe movement limits) so the hub behaves like a
-- normal client to the server-side anti-cheat.


-- Helper functions live on one table so the main chunk stays under
-- Luau's 200-local limit.
local __VH = {}
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local InsertService = game:GetService("InsertService")
local HttpService = game:GetService("HttpService")
local VirtualUser = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LP = Players.LocalPlayer
local Cam = Workspace.CurrentCamera
local okEnv, env = pcall(function() return getgenv and getgenv() end)
local ENV = okEnv and env or nil
local DRAW = Drawing or (ENV and ENV.Drawing)
-- Mobile / touch detection: touch devices get a floating menu button, touch
-- fire input, fly up/down buttons and the menu scales to the viewport.
local IS_TOUCH = false
local IS_MOBILE = false
pcall(function()
    IS_TOUCH = UserInputService.TouchEnabled == true
    IS_MOBILE = IS_TOUCH and not UserInputService.KeyboardEnabled
end)
-- Insta Reload cadence: 0.1 ms (per-frame resend while a reload burst is live).
local INSTA_RELOAD_INTERVAL = 0.0001
local INSTA_RELOAD_BURST = 0.35

-- Re-execution guard: a previous copy of the hub keeps its cleanup closure on
-- getgenv(). Run it before the new copy builds anything so the old loop,
-- connections, drawings and GUI are gone before the bench comes back up.
if ENV and type(ENV.olliE_Cleanup) == "function" then
    local okPrev, errPrev = pcall(ENV.olliE_Cleanup)
    if not okPrev then warn("[VANTA] previous cleanup: " .. tostring(errPrev)) end
end
if ENV then ENV.olliE_Cleanup = nil end

function __VH.safe(fn, ...)
    local args = { ... }
    return pcall(function()
        return fn(table.unpack(args))
    end)
end

function __VH.protect(gui)
    local ok = false
    local okSyn, synLib = pcall(function() return syn end)
    if okSyn and synLib and synLib.protect_gui then
        ok = pcall(synLib.protect_gui, gui)
    elseif type(protect_gui) == "function" then
        ok = pcall(protect_gui, gui)
    end
    if not ok then
        local okParent, parent = pcall(function()
            return (type(gethui) == "function" and gethui()) or game:GetService("CoreGui")
        end)
        if okParent and parent then
            pcall(function() gui.Parent = parent end)
        end
    end
end

local S = {
    esp = {},
    vehicleEsp = {},
    lootEsp = {},
    espPool = {},
    chamsPool = {},
    vehicles = {},
    vehicleModels = {},
    seats = {},
    prompts = {},
    remotes = {},
    thumbCache = {},
    skinObjects = setmetatable({}, { __mode = "k" }),
    charmObjects = setmetatable({}, { __mode = "k" }),
    customApplied = {},
    originalColors = nil,
    priorityTarget = nil,
    statusText = "",
    flashCache = {},
    lastScan = 0,
    lastRemoteScan = 0,
    lastSkin = 0,
    lastCharApply = 0,
    ui = {},
    tabs = {},
    preview = {},
    widgets = {},
    unloaded = false,
}

function __VH.safeCall(name, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        S.errors = S.errors or {}
        local n = (S.errors[name] or 0) + 1
        S.errors[name] = n
        if n <= 3 and not (C and C.hideFromLogs ~= false) then
            warn("[VANTA] " .. tostring(name) .. ": " .. tostring(err))
        end
    end
    return ok
end
S.safeCall = __VH.safeCall

S.conns = S.conns or {}
function __VH.trackConn(conn)
    if conn then table.insert(S.conns, conn) end
    return conn
end
S.trackConn = __VH.trackConn

-- ============================================================
-- CONFIG
-- ============================================================
local DEFAULTS = {
    -- combat
    aimbot = false,
    aimbotMode = "Camera",
    aimbotFov = 160,
    aimbotSmooth = 0.55,
    aimbotAutoFire = true,
    wallbang = false,
    visibleOnly = false,
    ignoreCivilians = true,
    aimbotPart = "Head",
    autoReload = true,
    instaReload = true,
    autoSwitch = true,
    rapidFire = false,
    smartRapidFire = true,
    nospread = true,
    triggerBot = false,
    autoKill = false,
    autoKillRange = 180,
    targetPriority = "Smart",
    autoKillSticky = true,
    ammoGuard = true,
    wallbangDepth = 5,
    resolver = true,
    resolverMode = "Hybrid",
    resolverPrediction = 0.12,
    resolverAdaptive = true,
    smartRoles = true,
    fpsBoost = false,
    shotsToKill = true,
    showFov = true,
    -- esp
    esp = true,
    playerEsp = true,
    civilianEsp = true,
    boxEsp = true,
    cornerBoxes = true,
    healthBar = true,
    nameEsp = true,
    roleEsp = true,
    distEsp = true,
    weaponEsp = true,
    tracerEsp = false,
    chams = true,
    chamsThroughWalls = true,
    skeletonEsp = true,
    armorEsp = true,
    hpTextEsp = true,
    bagEsp = true,
    headDot = true,
    offscreenEsp = true,
    vehicleEsp = true,
    vehicleChams = true,
    vehicleChamsThroughWalls = true,
    vehicleOccupant = true,
    lootEsp = true,
    espMaxDist = 600,
    chamsFill = 0.5,
    chamsColorMode = "Role",
    chamsPulse = false,
    vehicleChamsFill = 0.45,
    -- movement
    spinbot = false,
    spinSpeed = 360,
    speedEnabled = false,
    walkSpeed = 16,
    jumpEnabled = false,
    jumpPower = 50,
    noclip = false,
    noclipSmart = true,
    infiniteJump = false,
    fly = false,
    flySpeed = 20,
    flySmart = true,
    -- vehicle
    carFly = false,
    carFlySpeed = 30,
    carFlyVertical = 12,
    voidProtect = true,
    -- loot
    autoLoot = false,
    autoSell = false,
    autoSellMin = 0,
    fenceWaypoint = true,
    lootFilter = "Quest, Key, Bomb",
    lootRange = 12,
    -- custom characters / gun color (local cosmetics)
    customCharacter = "None",
    customCharacterAnimate = true,
    gunColor = "Off",
    gunColorStyle = "Neon",
    gunColorCustom = "#A855F7",
    gunColorSpeed = 1,
    gunColorAura = false,
    -- sounds (51 real recorded presets shared by every cue, fetched lazily)
    hitSound = true,
    killSound = true,
    hitSoundName = "neverlose",
    killSoundName = "skeet",
    headshotSound = true,
    headshotSoundName = "bell",
    armorSound = true,
    armorSoundName = "glass",
    downSound = true,
    downSoundName = "thud",
    streakSound = true,
    streakSoundName = "pulse",
    vehicleSound = true,
    vehicleSoundName = "shock",
    soundVolume = 1,
    -- anti-cheat stealth (ROB RUSH has a server-side movement/remote audit)
    stealthGuard = true,
    stealthJitter = 0.04,
    stealthFireCap = true,
    hideFromLogs = true,
    -- misc
    fullbright = false,
    fov = 70,
    teamCheck = false,
    blacklist = {},
    autoSaveConfig = true,
    profiles = {},
    activeProfile = "",
    binds = {},
    bindModes = {},
    menuBind = "Key:RightShift",
    panicBind = "",
}
local C = {}
for k, v in pairs(DEFAULTS) do
    if type(v) == "table" then
        local copy = {}
        for kk, vv in pairs(v) do copy[kk] = vv end
        C[k] = copy
    else
        C[k] = v
    end
end
C.binds = C.binds or {}
C.bindModes = C.bindModes or {}

function S.sanitizeBlacklist(raw)
    local out, seen = {}, {}
    if type(raw) ~= "table" then return out end
    local arrayLen = #raw
    for k, v in pairs(raw) do
        local id, name = nil, nil
        local keyId = nil
        if type(k) == "string" then
            keyId = tonumber(k)
        elseif type(k) == "number" and k > arrayLen then
            keyId = k
        end
        if type(v) == "table" then
            id = tonumber(v.id or v.userId or v.Id or v[1]) or keyId
            name = v.name or v.Name or v[2]
        elseif type(v) == "string" or type(v) == "number" then
            if keyId then
                id = keyId
                name = v
            end
        end
        id = tonumber(id)
        if id and id > 0 and not seen[id] then
            seen[id] = true
            out[#out + 1] = { id = id, name = tostring(name or "") }
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

function S.rebuildBlacklistIndex()
    local idx = {}
    for _, entry in ipairs(C.blacklist or {}) do
        if type(entry) == "table" and tonumber(entry.id) then
            idx[tostring(tonumber(entry.id))] = true
        end
    end
    S.blacklistIds = idx
end

S.PROFILE_META = { profiles = true, activeProfile = true, autoSaveConfig = true }
S.PROFILE_LIMIT = 50

function S.cleanProfileName(raw)
    if type(raw) ~= "string" then return nil end
    local clean = string.gsub(raw, "%c", "")
    clean = string.match(clean, "^%s*(.-)%s*$") or ""
    if clean == "" then return nil end
    if #clean > 32 then clean = string.sub(clean, 1, 32) end
    return clean
end

function S.validBindValue(v, allowEmpty)
    if type(v) ~= "string" then return false end
    if allowEmpty and v == "" then return true end
    return v == "MouseButton2" or v == "MouseButton3" or (v:match("^Key:%w+$") ~= nil and v ~= "Key:Escape")
end

function S.copySettingValue(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, val in pairs(v) do out[k] = S.copySettingValue(val) end
    return out
end

function S.sanitizeProfiles(raw)
    local out, count = {}, 0
    if type(raw) ~= "table" then return out end
    for rawName, data in pairs(raw) do
        local name = S.cleanProfileName(rawName)
        if name and type(data) == "table" and count < S.PROFILE_LIMIT then
            local clean = {}
            for k, def in pairs(DEFAULTS) do
                if not S.PROFILE_META[k] and data[k] ~= nil and type(data[k]) == type(def) then
                    local v = data[k]
                    if k == "binds" then
                        local b = {}
                        for feature, bind in pairs(v) do
                            if type(feature) == "string" and type(DEFAULTS[feature]) == "boolean"
                                and type(bind) == "string" and bind ~= "" then
                                b[feature] = bind
                            end
                        end
                        clean[k] = b
                    elseif k == "bindModes" then
                        local bm = {}
                        for feature, mode in pairs(v) do
                            if type(feature) == "string" and type(DEFAULTS[feature]) == "boolean"
                                and (mode == "toggle" or mode == "hold") then
                                -- hold mode removed: every saved bind loads as instant toggle
                                bm[feature] = "toggle"
                            end
                        end
                        clean[k] = bm
                    elseif k == "menuBind" then
                        if S.validBindValue(v, false) then clean[k] = v end
                    elseif k == "panicBind" then
                        if S.validBindValue(v, true) then clean[k] = v end
                    elseif k == "blacklist" then
                        clean[k] = S.sanitizeBlacklist(v)
                    else
                        clean[k] = S.copySettingValue(v)
                    end
                end
            end
            out[name] = clean
            count = count + 1
        end
    end
    return out
end

function S.buildProfileSnapshot()
    local snap = {}
    for k, def in pairs(DEFAULTS) do
        if not S.PROFILE_META[k] then
            local v = C[k]
            if v ~= nil and type(v) == type(def) then
                snap[k] = S.copySettingValue(v)
            else
                snap[k] = S.copySettingValue(def)
            end
        end
    end
    return snap
end

local CONFIG_FILE = "robrush_vanta_config.json"
local RR_NAME = "VANTA"
local RR_VERSION = "4.1.0"

function S.applyConfigData(data)
    if type(data) ~= "table" then return false end
    for k, v in pairs(data) do
        if DEFAULTS[k] ~= nil and type(v) == type(DEFAULTS[k]) then
            if k == "binds" then
                local clean = {}
                for feature, bind in pairs(v) do
                    if type(feature) == "string" and type(bind) == "string" and bind ~= ""
                        and type(DEFAULTS[feature]) == "boolean" then
                        clean[feature] = bind
                    end
                end
                C.binds = clean
            elseif k == "bindModes" then
                local clean = {}
                for feature, mode in pairs(v) do
                    if type(feature) == "string" and type(DEFAULTS[feature]) == "boolean"
                        and (mode == "toggle" or mode == "hold") then
                        -- hold mode removed: every saved bind loads as instant toggle
                        clean[feature] = "toggle"
                    end
                end
                C.bindModes = clean
            elseif k == "menuBind" then
                if v == "MouseButton2" or v == "MouseButton3" or (v:match("^Key:%w+$") and v ~= "Key:Escape") then
                    C.menuBind = v
                end
            elseif k == "panicBind" then
                if v == "" or v == "MouseButton2" or v == "MouseButton3" or (v:match("^Key:%w+$") and v ~= "Key:Escape") then
                    C.panicBind = v
                end
            elseif k == "blacklist" then
                C.blacklist = S.sanitizeBlacklist(v)
            elseif k == "profiles" then
                C.profiles = S.sanitizeProfiles(v)
            elseif k == "activeProfile" then
                C.activeProfile = S.cleanProfileName(v) or ""
            else
                C[k] = v
            end
        end
    end
    C.blacklist = S.sanitizeBlacklist(C.blacklist)
    C.profiles = S.sanitizeProfiles(C.profiles)
    C.activeProfile = S.cleanProfileName(C.activeProfile) or ""
    S.rebuildBlacklistIndex()
    return true
end

function __VH.loadConfig()
    if not (isfile and readfile and isfile(CONFIG_FILE)) then return end
    local ok, data = pcall(function()
        return HttpService:JSONDecode(readfile(CONFIG_FILE))
    end)
    if ok and type(data) == "table" then S.applyConfigData(data) end
end
function __VH.saveConfig()
    if not (writefile and HttpService) then return end
    pcall(function()
        writefile(CONFIG_FILE, HttpService:JSONEncode(C))
    end)
end
__VH.loadConfig()
C.blacklist = S.sanitizeBlacklist(C.blacklist)
C.profiles = S.sanitizeProfiles(C.profiles)
C.activeProfile = S.cleanProfileName(C.activeProfile) or ""
S.rebuildBlacklistIndex()

-- ============================================================
-- UTILITY
-- ============================================================
function __VH.rgb(r, g, b, a)
    return Color3.fromRGB(r or 255, g or 255, b or 255), a or 1
end

function __VH.clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function __VH.lower(s)
    return tostring(s or ""):lower()
end

function __VH.containsAny(s, words)
    s = __VH.lower(s)
    for _, w in ipairs(words) do
        if s:find(w, 1, true) then return true end
    end
    return false
end

function __VH.round(n)
    return math.floor(n + 0.5)
end

function __VH.formatNumber(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    while true do
        local out
        s, out = string.gsub(s, "^(-?%d+)(%d%d%d)", "%1,%2")
        if out == 0 then break end
    end
    return s
end

function S.getPlayerArmor(plr, char)
    char = char or (plr and plr.Character)
    local value = nil
    if char then
        local ok, a = pcall(function() return char:GetAttribute("Armor") end)
        if ok and type(a) == "number" then value = a end
    end
    if value == nil and plr then
        local ok, a = pcall(function() return plr:GetAttribute("Armor") end)
        if ok and type(a) == "number" then value = a end
    end
    if value == nil then return 0 end
    return __VH.clamp(value, 0, 50)
end

function S.getPlayerBagValue(plr)
    if not plr then return 0 end
    local function read(tbl)
        local v = tonumber(tbl and tbl.BagValue)
        if v and v == v and v > 0 and v < 1e12 then return v end
        return 0
    end
    local okA, attrs = pcall(function() return plr:GetAttributes() end)
    if okA and type(attrs) == "table" then
        local v = read(attrs)
        if v > 0 then return v end
    end
    local char = plr.Character
    if char then
        local okC, cattrs = pcall(function() return char:GetAttributes() end)
        if okC and type(cattrs) == "table" then
            local v = read(cattrs)
            if v > 0 then return v end
        end
    end
    return 0
end

function __VH.splitFilter(str)
    local out = {}
    for part in string.gmatch(tostring(str or ""), "[^,]+") do
        local trimmed = part:match("^%s*(.-)%s*$")
        if trimmed ~= "" then table.insert(out, __VH.lower(trimmed)) end
    end
    return out
end

function __VH.isFilteredLoot(name)
    local n = __VH.lower(name)
    for _, f in ipairs(__VH.splitFilter(C.lootFilter)) do
        if n:find(f, 1, true) then return true end
    end
    return false
end

local LOOT_WORDS = {
    "loot", "cash", "bag", "register", "safe", "vault", "item", "pickup", "pick", "drop",
    "steal", "collect", "grab", "money", "gold", "jewel", "diamond", "crate", "chest",
    "weapon", "ammo", "reward", "rob", "store", "case", "bank", "coin",
    "search", "drawer", "fuse", "hack", "smash", "display", "pry", "breach", "glass",
    "cutter", "cabinet",
}

function __VH.lootAttr(obj, name)
    if not obj then return nil end
    local ok, v = pcall(function() return obj:GetAttribute(name) end)
    if ok then return v end
    return nil
end

-- The harbor Fence NPC lives at CitySites.Fence. Anything under that model is
-- a panel prompt, never a loot pickup.
function __VH.isFencePanelPath(obj)
    local node = obj
    local depth = 0
    while node and depth < 12 do
        local okN, n = pcall(function() return node.Name end)
        if okN and type(n) == "string" and __VH.lower(n) == "fence" then
            local okP, p = pcall(function() return node.Parent end)
            if okP and p then
                local okPN, pn = pcall(function() return p.Name end)
                if okPN and type(pn) == "string" and __VH.lower(pn) == "citysites" then return true end
            end
        end
        local okPar, par = pcall(function() return node.Parent end)
        node = okPar and par or nil
        depth = depth + 1
    end
    return false
end

-- A prompt is loot if ROB RUSH tags it (Loot attribute or Loot_* name) or
-- its text reads like a pickup. Server-disabled prompts and panel prompts
-- (Fence, stores, wardrobe, ...) are rejected before any positive tag is read.
function __VH.promptIsLoot(prompt, parent)
    if not prompt then return false end
    if not parent then
        local okPar, par = pcall(function() return prompt.Parent end)
        parent = okPar and par or nil
    end
    if __VH.lootAttr(prompt, "ServerEnabled") == false or __VH.lootAttr(parent, "ServerEnabled") == false then return false end
    local kind = __VH.lootAttr(prompt, "Kind")
    if kind == nil then kind = __VH.lootAttr(parent, "Kind") end
    if kind == "Panel" then return false end
    if __VH.lootAttr(prompt, "Panel") ~= nil or __VH.lootAttr(parent, "Panel") ~= nil then return false end
    if __VH.lootAttr(prompt, "Carry") == "Any" or __VH.lootAttr(parent, "Carry") == "Any" then return false end
    if __VH.isFencePanelPath(parent) or __VH.isFencePanelPath(prompt) then return false end
    if __VH.lootAttr(prompt, "Loot") ~= nil or __VH.lootAttr(parent, "Loot") ~= nil then return true end
    local pname = __VH.lower(prompt.Name) .. " " .. __VH.lower(parent and parent.Name or "")
    if pname:find("loot", 1, true) then return true end
    local label = tostring(prompt.ObjectText or "") .. " " .. tostring(prompt.ActionText or "") .. " " .. tostring(parent and parent.Name or "")
    return __VH.containsAny(label, LOOT_WORDS)
end
S.promptIsLoot = __VH.promptIsLoot

function __VH.hasWaterWord(inst)
    if not inst then return false end
    local n = __VH.lower(inst.Name)
    return n:find("water", 1, true) or n:find("void", 1, true) or n:find("river", 1, true)
        or n:find("ocean", 1, true) or n:find("sea", 1, true)
end

function __VH.isWaterHit(hit)
    if not hit or not hit.Instance then return false end
    if hit.Instance:IsA("Terrain") then
        if hit.Material == Enum.Material.Water then return true end
        local ok, mat = pcall(function()
            return Workspace.Terrain:GetMaterialColor(hit.Material)
        end)
        if ok and hit.Material == Enum.Material.Water then return true end
    end
    local mat = hit.Material
    if mat == Enum.Material.Water then
        return true
    end
    return __VH.hasWaterWord(hit.Instance)
end

function __VH.getChar()
    local c = LP.Character
    if not c then return nil end
    local h = c:FindFirstChildOfClass("Humanoid")
    local r = c:FindFirstChild("HumanoidRootPart")
    if not (h and r) then return nil end
    return c, h, r
end

function __VH.getRoot(plr)
    local c = plr.Character
    if not c then return nil end
    local h = c:FindFirstChildOfClass("Humanoid")
    local r = c:FindFirstChild("HumanoidRootPart")
    if not (h and r) then return nil end
    return r, h, c
end

function __VH.worldToScreen(pos)
    if not Cam then return nil, false end
    local sp, on = Cam:WorldToViewportPoint(pos)
    return sp, on and sp.Z > 0
end

function __VH.getLastNumber(str)
    local s = tostring(str or "")
    local id = s:match("bundles/(%d+)") or s:match("catalog/(%d+)") or s:match("asset/(%d+)")
    if id then return id end
    local last = nil
    for n in string.gmatch(s, "%d+") do
        last = n
    end
    return last
end

function __VH.toast(msg)
    S.statusText = tostring(msg or "")
    if S.ui and S.ui.status then
        S.ui.status.Text = S.statusText
    end
end

-- ============================================================
-- BLACKLIST: never target or damage selected users
-- ============================================================
function S.isBlacklisted(plr)
    if not plr then return false end
    local idx = S.blacklistIds
    if not idx then
        S.rebuildBlacklistIndex()
        idx = S.blacklistIds
    end
    local uid = plr.UserId
    return uid ~= nil and idx[tostring(uid)] == true
end

function S.isBlacklistedHit(inst)
    if not inst then return false end
    if not (C.blacklist and next(C.blacklist)) then return false end
    local ok, plr = pcall(function()
        local model = inst:IsA("Model") and inst or inst:FindFirstAncestorOfClass("Model")
        return model and Players:GetPlayerFromCharacter(model) or nil
    end)
    return ok and plr ~= nil and S.isBlacklisted(plr)
end

function S.stripBlacklistedHits(origin, hits)
    if type(hits) ~= "table" then return false end
    if not (C.blacklist and next(C.blacklist)) then return false end
    local changed = false
    for i = 1, #hits do
        local h = hits[i]
        if type(h) == "table" and h.Hit and S.isBlacklistedHit(h.Hit) then
            local dir = h.Direction
            h.Hit = nil
            if typeof(origin) == "Vector3" and typeof(dir) == "Vector3" and dir.Magnitude > 0.001 then
                h.Position = origin + dir.Unit * 1000
            end
            changed = true
        end
    end
    return changed
end

function S.clearCombatTargetFor(plr)
    if not plr then return end
    if S.priorityTarget == plr then S.priorityTarget = nil end
    if S.aimTarget and S.aimTarget.plr == plr then S.aimTarget = nil end
    if S.silentAimTarget and S.silentAimTarget.plr == plr then S.silentAimTarget = nil end
    if S.autoKillTarget and S.autoKillTarget.plr == plr then S.autoKillTarget = nil end
    if S.AK and S.AK.target == plr then S.AK.target = nil end
end

function S.refreshBlacklistViews()
    if S.refreshTargets then pcall(S.refreshTargets) end
    if S.refreshBlacklistUI then pcall(S.refreshBlacklistUI) end
end

function S.addBlacklist(plr)
    if not plr or plr == LP then return false end
    local id = tonumber(plr.UserId)
    if not id then return false end
    C.blacklist = C.blacklist or {}
    for _, entry in ipairs(C.blacklist) do
        if type(entry) == "table" and tonumber(entry.id) == id then
            S.clearCombatTargetFor(plr)
            return false
        end
    end
    table.insert(C.blacklist, { id = id, name = tostring(plr.Name or plr.DisplayName or "") })
    S.rebuildBlacklistIndex()
    S.clearCombatTargetFor(plr)
    S.saveDirty = true
    __VH.saveConfig()
    S.refreshBlacklistViews()
    __VH.toast("blacklisted " .. tostring(plr.DisplayName or plr.Name or id))
    return true
end

function S.removeBlacklistId(id)
    id = tonumber(id)
    if not id then return false end
    C.blacklist = C.blacklist or {}
    local removed = false
    for i = #C.blacklist, 1, -1 do
        local entry = C.blacklist[i]
        if type(entry) == "table" and tonumber(entry.id) == id then
            table.remove(C.blacklist, i)
            removed = true
        end
    end
    if not removed then return false end
    S.rebuildBlacklistIndex()
    S.saveDirty = true
    __VH.saveConfig()
    S.refreshBlacklistViews()
    __VH.toast("removed from blacklist")
    return true
end

function S.toggleBlacklist(plr)
    if not plr then return false end
    if S.isBlacklisted(plr) then
        return S.removeBlacklistId(tonumber(plr.UserId))
    end
    return S.addBlacklist(plr)
end

function S.clearBlacklist()
    C.blacklist = {}
    S.rebuildBlacklistIndex()
    S.aimTarget = nil
    S.silentAimTarget = nil
    S.autoKillTarget = nil
    if S.AK then S.AK.target = nil end
    S.saveDirty = true
    __VH.saveConfig()
    S.refreshBlacklistViews()
    __VH.toast("blacklist cleared")
end

-- ============================================================
-- KEY / MOUSE BINDS
-- ============================================================
local RESERVED_BINDS = { Escape = true }
local BIND_LABELS = {
    aimbot = "Aimbot", triggerBot = "Trigger Bot", autoReload = "Auto Reload",
    instaReload = "Insta Reload (0.1 ms per-frame spam)", smartRapidFire = "Smart Rapid Fire (stop at 150 dmg / dead)",
    rapidFire = "Rapid Fire", nospread = "No Spread (Noscopes)",
    aimbotAutoFire = "Aimbot Auto Fire", wallbang = "Wallbang", visibleOnly = "Visible Only",
    ignoreCivilians = "Ignore Civilians",
    autoKill = "Auto Kill", fpsBoost = "FPS Boost (Gray Walls)", shotsToKill = "Shots To Kill",
    showFov = "Show Aimbot FOV",
    esp = "Master ESP", playerEsp = "Player ESP", civilianEsp = "Civilian ESP", boxEsp = "Full Box",
    cornerBoxes = "Corner Boxes", healthBar = "Health Bar", nameEsp = "Player Name",
    roleEsp = "Role Tag (Police / Civilian / Criminal)",
    distEsp = "Distance", weaponEsp = "Weapon Icon", tracerEsp = "Tracers",
    chams = "Player Chams (Highlight)", chamsThroughWalls = "Chams Through Walls",
    skeletonEsp = "Skeleton ESP", armorEsp = "Armor ESP (Bar + Value)",
    hpTextEsp = "Health Text (HP)", bagEsp = "Bag Value ESP",
    headDot = "Head Dot", offscreenEsp = "Offscreen Arrows",
    vehicleEsp = "Car ESP", vehicleChams = "Car Chams (Highlight)",
    vehicleChamsThroughWalls = "Car Chams Through Walls", vehicleOccupant = "Car ESP Driver Name",
    lootEsp = "Loot ESP",
    chamsFill = "Chams Opacity", vehicleChamsFill = "Car Chams Opacity",
    chamsColorMode = "Chams Color Mode", chamsPulse = "Chams Pulse",
    spinbot = "Spinbot", fly = "Character Fly", speedEnabled = "Custom Walk Speed",
    jumpEnabled = "Custom Jump Power", infiniteJump = "Infinite Jump", noclip = "Noclip",
    noclipSmart = "Smart Noclip (phase only to pass geometry + ground guard)", flySmart = "Smart Fly (inertia + hover assist + floor guard)",
    resolverAdaptive = "Adaptive Resolver (accel + stale reset)",
    autoKillSticky = "Sticky Target Lock", smartRoles = "Smart Role Finder",
    carFly = "Car Fly", voidProtect = "Void & Water Protection",
    autoLoot = "Auto Loot", autoSell = "Auto Sell (Fence)", fenceWaypoint = "Fence Waypoint (Arrow While Carrying Loot)", fullbright = "Fullbright", teamCheck = "Team Check",
    autoSwitch = "Auto Switch (Empty Mag)", resolver = "Resolver (Predict Target)",
    ammoGuard = "Ammo Guard (No Wasted Shots)",
    customCharacterAnimate = "Custom Character Idle Animation",
    gunColorAura = "Gun Aura Particles",
    hitSound = "Hit Sound", killSound = "Kill Sound",
    headshotSound = "Headshot Sound", armorSound = "Armor Hit / Break Sound",
    downSound = "Down Sound", streakSound = "Kill Streak Sound", vehicleSound = "Vehicle Hit / Wreck Sound",
}
local BINDABLE_KEYS = {
    "aimbot", "triggerBot", "autoReload", "instaReload", "autoSwitch", "rapidFire", "smartRapidFire", "nospread", "aimbotAutoFire", "visibleOnly",
    "ignoreCivilians", "autoKill", "resolver", "fpsBoost", "shotsToKill", "showFov", "teamCheck",
    "esp", "playerEsp", "civilianEsp", "boxEsp", "cornerBoxes", "healthBar", "nameEsp", "roleEsp",
    "distEsp", "weaponEsp", "tracerEsp",
    "chams", "chamsThroughWalls", "chamsPulse", "skeletonEsp", "armorEsp", "hpTextEsp", "bagEsp", "headDot", "offscreenEsp",
    "vehicleEsp", "vehicleChams", "vehicleChamsThroughWalls", "vehicleOccupant", "lootEsp",
    "spinbot", "fly", "speedEnabled", "jumpEnabled", "infiniteJump", "noclip",
    "carFly", "voidProtect",
    "autoLoot", "autoSell", "fenceWaypoint", "fullbright",
    "ammoGuard", "customCharacterAnimate", "gunColorAura",
    "noclipSmart", "flySmart", "resolverAdaptive", "autoKillSticky", "smartRoles",
    "hitSound", "killSound",
    "headshotSound", "armorSound", "downSound", "streakSound", "vehicleSound",
}
local BINDABLE_SET = {}
for _, k in ipairs(BINDABLE_KEYS) do BINDABLE_SET[k] = true end

function __VH.inputToMenuBindName(input)
    if not input then return nil end
    local ut = input.UserInputType
    -- left click stays reserved for gameplay and menus
    if ut == Enum.UserInputType.MouseButton2 then return "MouseButton2" end
    if ut == Enum.UserInputType.MouseButton3 then return "MouseButton3" end
    if ut == Enum.UserInputType.Keyboard then
        local kc = input.KeyCode
        if kc and kc ~= Enum.KeyCode.Unknown then
            local name = kc.Name or tostring(kc)
            if name ~= "Unknown" then return "Key:" .. name end
        end
    end
    return nil
end

function __VH.inputToBindName(input)
    local name = __VH.inputToMenuBindName(input)
    if not name then return nil end
    if name:sub(1, 4) == "Key:" then
        local keyName = name:sub(5)
        if RESERVED_BINDS[keyName] then return nil end
        if (C.menuBind or "Key:RightShift") == name then return nil end
    end
    return name
end

function __VH.bindLabel(bind)
    if not bind or bind == "" then return "UNBOUND" end
    bind = tostring(bind)
    if bind:sub(1, 4) == "Key:" then return string.upper(bind:sub(5)) end
    if bind == "MouseButton1" then return "MOUSE 1" end
    if bind == "MouseButton2" then return "MOUSE 2" end
    if bind == "MouseButton3" then return "MOUSE 3" end
    return string.upper(bind)
end

function __VH.isBindableKey(key)
    return type(key) == "string" and BINDABLE_SET[key] == true and type(DEFAULTS[key]) == "boolean"
end

-- Every bind is instant: one press toggles the feature on or off and it stays
-- that way. Hold mode was removed so a bound auto-grab / auto-sell never needs
-- the key held down. Old configs saved as "hold" resolve as instant toggles.
function __VH.bindModeOf(key)
    return "toggle"
end

S.bindRefreshers = S.bindRefreshers or {}
S.holdRestore = S.holdRestore or {}
S.capturingBind = nil
S.capturingMenu = false
S.capturingPanic = false

function __VH.addBindRefresher(fn)
    table.insert(S.bindRefreshers, fn)
    pcall(fn)
    return fn
end
S.addBindRefresher = __VH.addBindRefresher

function __VH.refreshBindsUI()
    for _, fn in ipairs(S.bindRefreshers or {}) do pcall(fn) end
end
S.refreshBindsUI = __VH.refreshBindsUI

function __VH.beginBindCapture(key)
    if S.capturingBind == key then
        S.capturingBind = nil
        __VH.refreshBindsUI()
        __VH.toast("bind cancelled")
        return
    end
    S.capturingBind = key
    S.capturingMenu = false
    S.capturingPanic = false
    S.bindCaptureReadyAt = tick() + 0.2
    __VH.refreshBindsUI()
    __VH.toast("press a key or mouse button for " .. tostring(BIND_LABELS[key] or key) .. " (ESC cancels)")
end

function __VH.beginMenuBindCapture()
    if S.capturingMenu then
        S.capturingMenu = false
        __VH.refreshBindsUI()
        __VH.toast("menu bind cancelled")
        return
    end
    S.capturingMenu = true
    S.capturingBind = nil
    S.capturingPanic = false
    S.menuCaptureReadyAt = tick() + 0.2
    __VH.refreshBindsUI()
    __VH.toast("press a key or mouse button for the menu (ESC cancels)")
end

function __VH.beginPanicBindCapture()
    if S.capturingPanic then
        S.capturingPanic = false
        __VH.refreshBindsUI()
        __VH.toast("panic bind cancelled")
        return
    end
    S.capturingPanic = true
    S.capturingBind = nil
    S.capturingMenu = false
    S.panicCaptureReadyAt = tick() + 0.2
    __VH.refreshBindsUI()
    __VH.toast("press a key or mouse button for the panic key (ESC cancels)")
end

function __VH.setFeatureState(key, value, quiet, noSave)
    if not __VH.isBindableKey(key) then return false end
    C[key] = value and true or false
    local widget = S.widgets and S.widgets[key]
    if widget and widget.set then pcall(widget.set, C[key]) end
    if S.onUIChange then pcall(S.onUIChange, key, C[key]) end
    if not noSave then S.saveDirty = true end
    if not quiet then
        __VH.toast(tostring(BIND_LABELS[key] or key) .. "  " .. (C[key] and "ON" or "OFF"))
    end
    return true
end

function __VH.releaseAllHolds()
    local released = false
    for feature, prev in pairs(S.holdRestore or {}) do
        S.holdRestore[feature] = nil
        __VH.setFeatureState(feature, prev, true, true)
        released = true
    end
    return released
end
S.releaseAllHolds = __VH.releaseAllHolds

-- ============================================================
-- DRAWING POOL
-- ============================================================
function __VH.newObj(kind)
    if not DRAW then return {} end
    local ok, obj = pcall(DRAW.new, kind)
    if ok then return obj end
    return {}
end

function __VH.removeObj(obj)
    if not obj then return end
    pcall(function() obj:Remove() end)
end

function __VH.showObj(obj, visible)
    if not obj then return end
    obj.Visible = visible and true or false
end

function __VH.setColor(obj, col)
    if not obj then return end
    obj.Color = col
end

-- ============================================================
-- ROLE DETECTION (ROB RUSH: Police / Civilian / Criminal)
-- ============================================================
local ROLE_STYLE = {
    Police = { label = "Police", color = Color3.fromRGB(74, 160, 255) },
    Civilian = { label = "Civilian", color = Color3.fromRGB(180, 188, 204) },
    Criminal = { label = "Criminal", color = Color3.fromRGB(255, 76, 86) },
}
local ROLE_ORDER = { "Police", "Criminal", "Civilian" }
local ROLE_WORDS = {
    Police = { "police", "cop", "cops", "officer", "officers", "law", "sheriff", "patrol", "detective", "constable", "guard" },
    Criminal = { "criminal", "criminals", "robber", "robbers", "thief", "thieves", "outlaw", "outlaws", "masked", "wanted", "gang", "gangster", "mugger" },
    Civilian = { "civilian", "civilians", "citizen", "citizens", "civ", "innocent", "neutral", "hobo", "unmasked" },
}
local ROLE_WORD_LOOKUP = {}
for role, words in pairs(ROLE_WORDS) do
    for _, w in ipairs(words) do ROLE_WORD_LOOKUP[w] = role end
end
local ROLE_SCAN_KEYS = {
    role = true, team = true, class = true, job = true, side = true, occupation = true,
    faction = true, status = true, mode = true, type = true, teamname = true,
}
function __VH.roleFromText(text)
    if type(text) ~= "string" or #text == 0 or #text > 80 then return nil end
    local low = string.lower(text)
    local hits = {}
    for word in string.gmatch(low, "%a+") do
        local role = ROLE_WORD_LOOKUP[word]
        if role then hits[role] = true end
    end
    for _, role in ipairs(ROLE_ORDER) do
        if hits[role] then return role end
    end
    -- fallback for compound keys such as IsCriminal / IsPolice / Team_Civilians
    if string.find(low, "police", 1, true) or string.find(low, "officer", 1, true) or string.find(low, "sheriff", 1, true) then
        return "Police"
    end
    if string.find(low, "crimin", 1, true) or string.find(low, "robber", 1, true) or string.find(low, "outlaw", 1, true)
        or string.find(low, "masked", 1, true) or string.find(low, "thief", 1, true) then
        return "Criminal"
    end
    if string.find(low, "civili", 1, true) or string.find(low, "citizen", 1, true) or string.find(low, "innocent", 1, true) then
        return "Civilian"
    end
    return nil
end
function __VH.roleFromColorName(name)
    if type(name) ~= "string" then return nil end
    local low = string.lower(name)
    if string.find(low, "blue", 1, true) then return "Police" end
    if string.find(low, "red", 1, true) or string.find(low, "crimson", 1, true) or string.find(low, "maroon", 1, true) then
        return "Criminal"
    end
    if string.find(low, "grey", 1, true) or string.find(low, "gray", 1, true) or string.find(low, "white", 1, true)
        or string.find(low, "neutral", 1, true) then
        return "Civilian"
    end
    return nil
end
function __VH.roleFromRGB(r, g, b)
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return nil end
    local maxc = math.max(r, g, b)
    local minc = math.min(r, g, b)
    if maxc < 0.08 then return nil end
    if maxc - minc < 0.12 then return "Civilian" end
    if b > r * 1.2 and b >= g * 1.05 then return "Police" end
    if r > b * 1.2 and r >= g * 1.05 then return "Criminal" end
    return nil
end
function __VH.roleFromValue(v)
    if type(v) == "string" then return __VH.roleFromText(v) end
    if type(v) == "table" or type(v) == "userdata" then
        local ok, name = pcall(function() return v.Name end)
        if ok and type(name) == "string" then return __VH.roleFromText(name) end
    end
    return nil
end
function __VH.looksLikeRoleKey(key)
    if ROLE_SCAN_KEYS[key] then return true end
    if string.find(key, "role", 1, true) ~= nil or string.find(key, "team", 1, true) ~= nil
        or string.find(key, "class", 1, true) ~= nil or string.find(key, "job", 1, true) ~= nil
        or string.find(key, "side", 1, true) ~= nil then return true end
    -- boolean flags like IsCriminal / IsPolice / Wanted / Robber / IsCivilian
    local low = string.lower(tostring(key or ""))
    for _, w in ipairs({ "police", "cop", "criminal", "wanted", "robber", "thief", "civilian", "innocent", "suspect", "arrest" }) do
        if string.find(low, w, 1, true) then return true end
    end
    return false
end
function __VH.scanRoleAttributes(obj)
    if not obj then return nil end
    local ok, attrs = pcall(function() return obj:GetAttributes() end)
    if not (ok and type(attrs) == "table") then return nil end
    local fallback = nil
    for k, v in pairs(attrs) do
        local key = string.gsub(string.lower(tostring(k)), "[^%a]", "")
        local role = nil
        if type(v) == "boolean" then
            if v == true then role = __VH.roleFromText(key) end
        elseif type(v) == "number" then
            role = nil
        else
            role = __VH.roleFromValue(v)
        end
        if role then
            if __VH.looksLikeRoleKey(key) then return role end
            fallback = fallback or role
        end
    end
    return fallback
end
function __VH.scanRoleValues(obj)
    if not obj then return nil end
    local ok, children = pcall(function() return obj:GetChildren() end)
    if not (ok and type(children) == "table") then return nil end
    local fallback = nil
    local count = 0
    for _, d in ipairs(children) do
        count = count + 1
        if count > 250 then break end
        local cls = d.ClassName
        local key = string.gsub(string.lower(tostring(d.Name or "")), "[^%a]", "")
        if cls == "StringValue" or cls == "ObjectValue" then
            local okVal, v = pcall(function() return d.Value end)
            if okVal then
                local role = __VH.roleFromValue(v)
                if role then
                    if __VH.looksLikeRoleKey(key) then return role end
                    fallback = fallback or role
                end
            end
        elseif cls == "BoolValue" then
            local okVal, v = pcall(function() return d.Value end)
            if okVal and v == true then
                local role = __VH.roleFromText(key)
                if role then return role end
            end
        end
    end
    return fallback
end
function __VH.roleFromTeam(plr, nameOnly)
    local okTeam, team = pcall(function() return plr.Team end)
    if okTeam and team then
        local okName, name = pcall(function() return team.Name end)
        if okName and type(name) == "string" then
            local role = __VH.roleFromText(name)
            if not role then
                local lowName = string.lower(name)
                if lowName == "white" or lowName == "whites" then role = "Civilian" end
            end
            if role then return role end
        end
        if not nameOnly then
            local okColor, tc = pcall(function() return team.TeamColor end)
            if okColor and tc then
                local okN, cn = pcall(function() return tc.Name end)
                if okN then
                    local role = __VH.roleFromColorName(cn)
                    if role then return role end
                end
                local okC, c = pcall(function() return tc.Color end)
                if okC and type(c) == "table" then
                    local role = __VH.roleFromRGB(c.R, c.G, c.B)
                    if role then return role end
                end
            end
        end
    end
    if nameOnly then return nil end
    local okTC, tc = pcall(function() return plr.TeamColor end)
    if okTC and tc then
        local okN, cn = pcall(function() return tc.Name end)
        if okN then
            local role = __VH.roleFromColorName(cn)
            if role then return role end
        end
        local okC, c = pcall(function() return tc.Color end)
        if okC and type(c) == "table" then
            local role = __VH.roleFromRGB(c.R, c.G, c.B)
            if role then return role end
        end
    end
    return nil
end
-- BodyColors vote: torso counts double, each limb once. Returns the role with
-- a clear majority or nil when the avatar uses mixed/neutral colors. This is
-- only a low-weight signal in the smart role finder; it can never outvote an
-- explicit role, team or FireFx evidence on its own.
function __VH.roleFromBodyColors(char)
    if not char then return nil end
    local bc = char:FindFirstChildOfClass("BodyColors")
    if not bc then return nil end
    local votes = { Police = 0, Criminal = 0, Civilian = 0 }
    local total = 0
    local function votePart(colorProp, brickProp, weight)
        local role = nil
        local okC, c = pcall(function() return bc[colorProp] end)
        if okC and type(c) == "table" and c.R ~= nil then
            role = __VH.roleFromRGB(c.R, c.G, c.B)
        end
        if not role then
            local okB, b = pcall(function() return bc[brickProp] end)
            if okB and b then
                local okN, n = pcall(function() return b.Name end)
                if okN then role = __VH.roleFromColorName(n) end
                if not role then
                    local okCol, col = pcall(function() return b.Color end)
                    if okCol and type(col) == "table" and col.R ~= nil then role = __VH.roleFromRGB(col.R, col.G, col.B) end
                end
            end
        end
        if role then votes[role] = votes[role] + weight; total = total + weight end
    end
    votePart("TorsoColor3", "TorsoColor", 2)
    votePart("LeftArmColor3", "LeftArmColor", 1)
    votePart("RightArmColor3", "RightArmColor", 1)
    votePart("LeftLegColor3", "LeftLegColor", 1)
    votePart("RightLegColor3", "RightLegColor", 1)
    if total <= 0 then return nil end
    local bestRole, best = nil, 0
    for r, n in pairs(votes) do
        if n > best then bestRole, best = r, n end
    end
    if bestRole and best / total >= 0.6 and best >= 2 then return bestRole end
    return nil
end
S.roleCache = setmetatable({}, { __mode = "k" })
-- Shooter evidence: the server broadcasts FireFx with the shooter as the first
-- argument. Anyone seen firing is Criminal for that life; everyone else stays
-- Civilian until they fire (or is Police when their team/role says Police).
S.roleShots = setmetatable({}, { __mode = "k" })

-- ============================================================
-- HIT / MISS LOG + SELF-LEARNING ROLE MEMORY
-- ============================================================
S.hitLog = S.hitLog or {}
S.missLog = S.missLog or {}
S.logEntries = S.logEntries or {}
S.logDedup = S.logDedup or {}
S.roleLearned = S.roleLearned or setmetatable({}, { __mode = "k" })
S.shotChance = S.shotChance or {}

local LOG_ENTRY_CAP = 30
local LOG_DEDUP_WINDOW = 1.5

function __VH.logPush(kind, text)
    local now = tick()
    local entry = { kind = kind, text = tostring(text), at = now }
    table.insert(S.logEntries, entry)
    if #S.logEntries > LOG_ENTRY_CAP then table.remove(S.logEntries, 1) end
    if kind == "HIT" then
        table.insert(S.hitLog, { at = now, text = entry.text })
        if #S.hitLog > 80 then table.remove(S.hitLog, 1) end
    else
        table.insert(S.missLog, { at = now, text = entry.text })
        if #S.missLog > 80 then table.remove(S.missLog, 1) end
    end
    if not (C and C.hideFromLogs ~= false) then
        pcall(function() print("[RR " .. tostring(kind) .. "] " .. entry.text) end)
    end
    return entry
end
S.logPush = __VH.logPush

function __VH.logHit(plr, dmg, chance)
    local name = (plr and plr.Name) or "?"
    local text = string.format("%s  dmg %d  %d%%", name, math.floor(tonumber(dmg) or 0), math.floor(tonumber(chance) or 0))
    return __VH.logPush("HIT", text)
end
S.logHit = __VH.logHit

function __VH.logMiss(plr, reason, chance)
    local name = (plr and plr.Name) or "?"
    reason = tostring(reason or "missed")
    local key = name .. "|" .. reason
    local now = tick()
    local prev = S.logDedup[key]
    if prev and now - prev < LOG_DEDUP_WINDOW then return nil end
    S.logDedup[key] = now
    local text = string.format("%s  %s  %d%%", name, reason, math.floor(tonumber(chance) or 0))
    return __VH.logPush("MISS", text)
end
S.logMiss = __VH.logMiss

function __VH.rrPingMs()
    local now = tick()
    if S.pingCacheAt and now - S.pingCacheAt < 2 then return S.pingCacheMs or 60 end
    local ms = 60
    pcall(function()
        local stats = game:GetService("Stats")
        local net = stats and stats.Network
        local item = net and net.ServerStatsItem and net.ServerStatsItem["Data Ping"]
        if item then ms = tonumber(item:GetValue()) or ms end
    end)
    S.pingCacheAt = now
    S.pingCacheMs = ms
    return ms
end
S.rrPingMs = __VH.rrPingMs

local ROLE_PROBE = {}
S.ROLE_PROBE = ROLE_PROBE

function ROLE_PROBE.attr(obj, key)
    if not obj then return nil end
    local ok, v = pcall(function() return obj:GetAttribute(key) end)
    if ok then return v end
    return nil
end

-- FireFx proves a player fired a weapon. Mark them Criminal for their current
-- character; a respawn clears the mark until they fire again.
function ROLE_PROBE.markShooter(plr, weaponId)
    if not plr or plr == LP then return false end
    local char = plr.Character
    if not char then return false end
    local prev = S.roleShots[plr]
    local firstAt = tick()
    local count = 1
    if prev and prev.char == char then
        firstAt = prev.firstAt or prev.at or firstAt
        count = (tonumber(prev.count) or 1) + 1
    end
    S.roleShots[plr] = { char = char, at = tick(), firstAt = firstAt, count = count, weapon = weaponId }
    -- firing overrides a learned Civilian tag: they are active Criminal now
    if S.roleLearned then S.roleLearned[plr] = nil end
    S.roleCache[plr] = nil
    return true
end

function ROLE_PROBE.isShooter(plr, char)
    local rec = S.roleShots[plr]
    if not rec then return false end
    if not char or rec.char ~= char or not char.Parent then
        S.roleShots[plr] = nil
        return false
    end
    return true
end

function __VH.rolePlayerFromShooter(shooter)
    if shooter == nil then return nil end
    local okType, t = pcall(function() return typeof(shooter) end)
    if okType and t == "Instance" then
        if shooter:IsA("Player") then return shooter end
        -- exact character, Humanoid/part/tool under a character, or Owner attr
        local okP, p = pcall(function() return Players:GetPlayerFromCharacter(shooter) end)
        if okP and p then return p end
        local okAnc, model = pcall(function()
            if shooter:IsA("Model") then return shooter end
            return shooter:FindFirstAncestorOfClass("Model")
        end)
        if okAnc and model then
            local okP2, p2 = pcall(function() return Players:GetPlayerFromCharacter(model) end)
            if okP2 and p2 then return p2 end
            local owner = ROLE_PROBE.attr(model, "Owner") or ROLE_PROBE.attr(shooter, "Owner")
            if owner ~= nil then
                local okU, p3 = pcall(function() return Players:GetPlayerByUserId(tonumber(owner) or -1) end)
                if okU and p3 then return p3 end
            end
        end
        -- PlayerGui / Backpack / PlayerScripts descendants carry a Player ancestor
        local okPlr, plr = pcall(function() return shooter:FindFirstAncestorOfClass("Player") end)
        if okPlr and plr then return plr end
        local okOwn, own = pcall(function() return shooter:FindFirstAncestorWhichIsA("Player") end)
        if okOwn and own then return own end
    elseif type(shooter) == "string" then
        local okName, p = pcall(function() return Players:FindFirstChild(shooter) end)
        if okName then return p end
    end
    return nil
end
ROLE_PROBE.playerFromShooter = __VH.rolePlayerFromShooter

function ROLE_PROBE.onFireFx(shooter, weaponId)
    local plr = __VH.rolePlayerFromShooter(shooter)
    if plr and plr ~= LP then
        return ROLE_PROBE.markShooter(plr, weaponId)
    end
    return false
end

-- Collect weighted role votes from every independent signal. Explicit role
-- data beats team data, team data beats behavioral FireFx evidence, and
-- body colors only add a small nudge. Police identity (explicit/team) is
-- sticky so an officer who fires is never relabeled Criminal.
function __VH.computePlayerRole(plr)
    local char = plr.Character
    -- learned role override from miss feedback: persistent for the session,
    -- cleared the moment the player fires (FireFx -> Criminal again)
    local learned = S.roleLearned and S.roleLearned[plr]
    if learned and learned.role then
        local info = {
            role = learned.role, source = "learned-" .. tostring(learned.src or "miss-log"),
            confidence = 1, scores = {}, reasons = { "learned:" .. learned.role .. "+200" },
            shooter = ROLE_PROBE.isShooter(plr, char), shooterAge = 0,
            explicit = learned.role, char = char, t = tick(),
        }
        S.roleCache[plr] = info
        return info
    end
    local smart = C.smartRoles ~= false
    local scores = { Police = 0, Criminal = 0, Civilian = 0 }
    local reasons = {}
    local explicit = nil
    local function add(role, weight, src)
        if not role or not weight or weight <= 0 then return end
        scores[role] = (scores[role] or 0) + weight
        reasons[#reasons + 1] = src .. ":" .. role .. "+" .. tostring(weight)
    end

    -- 1. Explicit role attributes / values on player, leaderstats, character.
    explicit = __VH.scanRoleAttributes(plr)
    if not explicit and char then explicit = __VH.scanRoleAttributes(char) end
    if explicit then
        -- explicit Civilian is weak: server state often lags a shot
        add(explicit, explicit == "Civilian" and 30 or 100, "attr")
    end
    local valueRole = __VH.scanRoleValues(plr)
    if not valueRole then
        local ls = plr:FindFirstChild("leaderstats")
        if ls then valueRole = __VH.scanRoleValues(ls) end
    end
    if not valueRole and char then valueRole = __VH.scanRoleValues(char) end
    if valueRole then add(valueRole, valueRole == "Civilian" and 25 or 90, "value") end

    -- 2. CollectionService tags (Role/Criminal/Police/Wanted/Robber/Cop).
    if CollectionService then
        local okGet, GetTags = pcall(function() return CollectionService.GetTags end)
        if okGet and type(GetTags) == "function" then
            for _, obj in ipairs({ plr, char }) do
                if obj then
                    local okT, tags = pcall(GetTags, CollectionService, obj)
                    if okT and type(tags) == "table" then
                        for _, tag in ipairs(tags) do
                            local r = __VH.roleFromText(tostring(tag))
                            if r then add(r, r == "Civilian" and 25 or 90, "tag") end
                        end
                    end
                end
            end
        end
    end

    -- 3. Team: name/team object is stronger than team color alone.
    local teamNameRole = nil
    local teamColorRole = nil
    do
        local okTeam, team = pcall(function() return plr.Team end)
        if okTeam and team then
            local okName, name = pcall(function() return team.Name end)
            if okName and type(name) == "string" then
                teamNameRole = __VH.roleFromText(name)
                if not teamNameRole then
                    local lowName = string.lower(name)
                    if lowName == "white" or lowName == "whites" then teamNameRole = "Civilian" end
                end
            end
            if not teamNameRole then
                local okColor, tc = pcall(function() return team.TeamColor end)
                if okColor and tc then
                    local okN, cn = pcall(function() return tc.Name end)
                    if okN then teamColorRole = __VH.roleFromColorName(cn) end
                    if not teamColorRole then
                        local okC, c = pcall(function() return tc.Color end)
                        if okC and type(c) == "table" and c.R ~= nil then
                            teamColorRole = __VH.roleFromRGB(c.R, c.G, c.B)
                        end
                    end
                end
            end
        end
        if not teamNameRole then
            local fullTeamRole = __VH.roleFromTeam(plr, false)
            if fullTeamRole then teamColorRole = teamColorRole or fullTeamRole end
        end
    end
    if teamNameRole then
        if teamNameRole == "Civilian" then add(teamNameRole, 60, "team-name")
        else add(teamNameRole, 90, "team-name") end
    elseif teamColorRole then
        if teamColorRole == "Civilian" then add(teamColorRole, 45, "team-color")
        else add(teamColorRole, 75, "team-color") end
    end

    -- 4. FireFx behavioral evidence: only meaningful against non-Police.
    local shooterRec = S.roleShots[plr]
    local shooter = ROLE_PROBE.isShooter(plr, char)
    local shooterAge = 0
    if shooter and shooterRec then shooterAge = math.max(0, tick() - (tonumber(shooterRec.at) or tick())) end
    if shooter then add("Criminal", 65, "firefx") end

    -- 5. Low-weight appearance signals (smart mode only).
    if smart and char then
        local bodyRole = __VH.roleFromBodyColors(char)
        if bodyRole then add(bodyRole, 25, "body-color") end
        for _, cls in ipairs({ "Shirt", "Pants" }) do
            local okCloth, cloth = pcall(function() return char:FindFirstChildOfClass(cls) end)
            if okCloth and cloth then
                local okName, nm = pcall(function() return cloth.Name end)
                if okName and type(nm) == "string" then
                    local r = __VH.roleFromText(nm)
                    if r then add(r, r == "Civilian" and 15 or 35, "clothing") end
                end
            end
        end
        local humanoid = char:FindFirstChildOfClass("Humanoid")
        if humanoid then
            local okD, dn = pcall(function() return humanoid.DisplayName end)
            if okD and type(dn) == "string" and smart then
                -- display names are player-chosen; only explicit prefixes like [Police] count, never plain words
                local prefix = dn:match("^%s*%[(.-)%]")
                if prefix then
                    local r = __VH.roleFromText(prefix)
                    if r == "Police" or r == "Criminal" then add(r, 35, "name-tag") end
                end
            end
        end
    end

    -- Decision: strong Police signals cannot be overridden by shooting.
    local role, source, confidence = "Civilian", "default", 0.4
    local bestRole, bestScore = nil, 0
    for r, s in pairs(scores) do
        if s > bestScore then bestRole, bestScore = r, s end
    end
    if explicit == "Police" or (scores.Police >= 70 and scores.Police >= scores.Criminal) then
        role, source = "Police", "police-signal"
        confidence = __VH.clamp(scores.Police / 100, 0.55, 1)
    elseif explicit == "Criminal" then
        role, source, confidence = "Criminal", "explicit-role", 0.95
    elseif scores.Criminal >= 70 and scores.Criminal >= scores.Police then
        role, source = "Criminal", "criminal-signal"
        confidence = __VH.clamp(scores.Criminal / 100, 0.6, 0.98)
    elseif shooter then
        -- shooting overrides civilian/weak appearance signals unless police signal is solid
        if scores.Police >= 60 then
            role, source, confidence = "Police", "police-vs-firefx", 0.7
        else
            role, source, confidence = "Criminal", "firefx", 0.85
        end
    elseif explicit == "Civilian" or scores.Civilian >= 50 then
        role, source, confidence = "Civilian", explicit == "Civilian" and "explicit-role" or "civilian-signal", 0.75
    elseif scores.Police >= 45 and scores.Police > scores.Criminal then
        role, source, confidence = "Police", "weak-police-signal", 0.55
    elseif scores.Criminal >= 45 and scores.Criminal > scores.Police then
        role, source, confidence = "Criminal", "weak-criminal-signal", 0.55
    elseif bestRole and bestScore >= 45 then
        role, source, confidence = bestRole, "weighted", __VH.clamp(bestScore / 100, 0.5, 0.8)
    end
    local info = {
        role = role, source = source, confidence = confidence,
        scores = scores, reasons = reasons, shooter = shooter, shooterAge = shooterAge,
        explicit = explicit, char = char, t = tick(),
    }
    S.roleCache[plr] = info
    return info
end

function __VH.getPlayerRole(plr)
    if not plr then return "Civilian" end
    local char = plr.Character
    local now = tick()
    local cached = S.roleCache[plr]
    if cached and cached.char == char and (now - cached.t) < 0.25 and cached.smart == (C.smartRoles ~= false) then
        return cached.role
    end
    local info = __VH.computePlayerRole(plr)
    info.smart = (C.smartRoles ~= false)
    S.roleCache[plr] = info
    return info.role
end
function S.getPlayerRoleInfo(plr)
    if not plr then return { role = "Civilian", source = "none", confidence = 0, scores = {}, reasons = {} } end
    local char = plr.Character
    local now = tick()
    local cached = S.roleCache[plr]
    if cached and cached.char == char and (now - cached.t) < 0.25 and cached.smart == (C.smartRoles ~= false) then
        return cached
    end
    local info = __VH.computePlayerRole(plr)
    info.smart = (C.smartRoles ~= false)
    S.roleCache[plr] = info
    return info
end
S.getPlayerRole = __VH.getPlayerRole
S.ROLE_STYLE = ROLE_STYLE
S.roleFromBodyColors = __VH.roleFromBodyColors

-- ============================================================
-- CUSTOM HIT / KILL SOUNDS (51 real recorded presets, shared catalog)
-- ============================================================
function __VH.initSoundModule()
    local SOUND = {}
    S.SOUND = SOUND

    -- Every preset downloads its real recorded WAV from the VANTA repo
    -- (sounds/<name>.wav: Rust headshot for rust, game/cheat hitmarkers for
    -- the rest), written with writefile and loaded through getcustomasset.
    -- The synth catalog below is only the offline / no-network fallback, and
    -- buildWav stays intact for tests and for executors that cannot download
    -- binary assets. Hit and kill pickers share this exact catalog. First
    -- five are the house names.
    local CATALOG = {
        { name = "neverlose", wave = "bell", f1 = 1568, f2 = 1568, dur = 0.17, attack = 0.002, decay = 7, noise = 0.02, harm = 0.35, fmRatio = 2.76, fmIndex = 0.5, vol = 0.9 },
        { name = "gamesense", wave = "tri", f1 = 880, f2 = 660, dur = 0.12, attack = 0.002, decay = 9, noise = 0.15, harm = 0.2, fmRatio = 2, fmIndex = 0.2, vol = 0.85 },
        { name = "skeet", wave = "fm", f1 = 2400, f2 = 2400, dur = 0.06, attack = 0.001, decay = 16, noise = 0.25, harm = 0.1, fmRatio = 3.01, fmIndex = 0.8, vol = 0.8 },
        { name = "rust", wave = "metal", f1 = 320, f2 = 240, dur = 0.22, attack = 0.002, decay = 6, noise = 0.45, harm = 0.6, fmRatio = 2, fmIndex = 0.2, vol = 0.9 },
        { name = "uwu", wave = "chirp", f1 = 1100, f2 = 1800, dur = 0.16, attack = 0.002, decay = 5, noise = 0.02, harm = 0.15, fmRatio = 2, fmIndex = 0.2, vibRate = 18, vibDepth = 0.05, vol = 0.75 },
        { name = "fatality", wave = "bell", f1 = 1975, f2 = 1975, dur = 0.24, attack = 0.001, decay = 5, noise = 0.02, harm = 0.5, fmRatio = 3.5, fmIndex = 0.7, vol = 0.9 },
        { name = "aimware", wave = "saw", f1 = 740, f2 = 520, dur = 0.13, attack = 0.002, decay = 10, noise = 0.1, harm = 0.2, fmRatio = 2, fmIndex = 0.2, vol = 0.8 },
        { name = "onetap", wave = "fm", f1 = 2637, f2 = 2637, dur = 0.09, attack = 0.001, decay = 13, noise = 0.05, harm = 0.15, fmRatio = 2, fmIndex = 1.1, vol = 0.8 },
        { name = "legendware", wave = "tri", f1 = 1318, f2 = 1318, dur = 0.14, attack = 0.002, decay = 8, noise = 0.02, harm = 0.2, fmRatio = 2, fmIndex = 0.2, vibRate = 12, vibDepth = 0.01, vol = 0.82 },
        { name = "nixware", wave = "square", f1 = 1046, f2 = 784, dur = 0.1, attack = 0.002, decay = 11, noise = 0.1, harm = 0.1, fmRatio = 2, fmIndex = 0.2, vol = 0.65 },
        { name = "ev0lve", wave = "bell", f1 = 1760, f2 = 1760, dur = 0.2, attack = 0.001, decay = 6, noise = 0.02, harm = 0.6, fmRatio = 2.4, fmIndex = 0.8, vol = 0.88 },
        { name = "pandora", wave = "chirp", f1 = 600, f2 = 1400, dur = 0.18, attack = 0.003, decay = 6, noise = 0.03, harm = 0.2, fmRatio = 2, fmIndex = 0.2, vibRate = 10, vibDepth = 0.02, vol = 0.8 },
        { name = "spirthack", wave = "sine", f1 = 880, f2 = 880, dur = 0.12, attack = 0.002, decay = 10, noise = 0.01, harm = 0.3, fmRatio = 2, fmIndex = 0.2, vol = 0.85 },
        { name = "interium", wave = "metal", f1 = 520, f2 = 520, dur = 0.16, attack = 0.002, decay = 8, noise = 0.25, harm = 0.5, fmRatio = 2, fmIndex = 0.2, vol = 0.82 },
        { name = "memesense", wave = "square", f1 = 660, f2 = 990, dur = 0.11, attack = 0.002, decay = 10, noise = 0.05, harm = 0.1, fmRatio = 2, fmIndex = 0.2, vibRate = 25, vibDepth = 0.02, vol = 0.6 },
        { name = "midnight", wave = "sine", f1 = 440, f2 = 330, dur = 0.24, attack = 0.004, decay = 5, noise = 0.01, harm = 0.2, fmRatio = 2, fmIndex = 0.2, vol = 0.85 },
        { name = "weave", wave = "tri", f1 = 1480, f2 = 1480, dur = 0.13, attack = 0.002, decay = 9, noise = 0.02, harm = 0.15, fmRatio = 2, fmIndex = 0.2, vibRate = 9, vibDepth = 0.03, vol = 0.82 },
        { name = "primordial", wave = "saw", f1 = 220, f2 = 440, dur = 0.22, attack = 0.004, decay = 5, noise = 0.15, harm = 0.4, fmRatio = 2, fmIndex = 0.2, vol = 0.78 },
        { name = "faceit", wave = "fm", f1 = 1318, f2 = 1318, dur = 0.08, attack = 0.001, decay = 14, noise = 0.1, harm = 0.1, fmRatio = 1.5, fmIndex = 1.2, vol = 0.8 },
        { name = "esea", wave = "metal", f1 = 784, f2 = 784, dur = 0.12, attack = 0.002, decay = 10, noise = 0.3, harm = 0.3, fmRatio = 2, fmIndex = 0.2, vol = 0.8 },
        { name = "csgo", wave = "bell", f1 = 1046, f2 = 1046, dur = 0.1, attack = 0.001, decay = 12, noise = 0.08, harm = 0.25, fmRatio = 2, fmIndex = 0.6, vol = 0.85 },
        { name = "cs2", wave = "bell", f1 = 1174, f2 = 1174, dur = 0.12, attack = 0.001, decay = 11, noise = 0.03, harm = 0.3, fmRatio = 2.5, fmIndex = 0.7, vol = 0.86 },
        { name = "valorant", wave = "fm", f1 = 1480, f2 = 2000, dur = 0.09, attack = 0.001, decay = 14, noise = 0.02, harm = 0.1, fmRatio = 2.76, fmIndex = 0.9, vol = 0.82 },
        { name = "apex", wave = "metal", f1 = 392, f2 = 520, dur = 0.15, attack = 0.002, decay = 8, noise = 0.2, harm = 0.4, fmRatio = 2, fmIndex = 0.2, vol = 0.84 },
        { name = "fortnite", wave = "bell", f1 = 1568, f2 = 1568, dur = 0.18, attack = 0.002, decay = 7, noise = 0.02, harm = 0.4, fmRatio = 2, fmIndex = 0.6, vol = 0.85 },
        { name = "warzone", wave = "saw", f1 = 330, f2 = 220, dur = 0.2, attack = 0.002, decay = 6, noise = 0.25, harm = 0.3, fmRatio = 2, fmIndex = 0.2, vol = 0.8 },
        { name = "overwatch", wave = "fm", f1 = 1244, f2 = 1244, dur = 0.14, attack = 0.002, decay = 9, noise = 0.02, harm = 0.1, fmRatio = 3, fmIndex = 0.8, vibRate = 8, vibDepth = 0.02, vol = 0.82 },
        { name = "rainbow", wave = "tri", f1 = 987, f2 = 987, dur = 0.13, attack = 0.002, decay = 9, noise = 0.05, harm = 0.2, fmRatio = 2, fmIndex = 0.2, vol = 0.84 },
        { name = "minecraft", wave = "square", f1 = 440, f2 = 440, dur = 0.12, attack = 0.002, decay = 9, noise = 0.05, harm = 0.1, fmRatio = 2, fmIndex = 0.2, vol = 0.6 },
        { name = "roblox", wave = "bell", f1 = 1318, f2 = 1318, dur = 0.15, attack = 0.002, decay = 8, noise = 0.02, harm = 0.2, fmRatio = 2, fmIndex = 0.4, vol = 0.85 },
        { name = "osu", wave = "chirp", f1 = 880, f2 = 1760, dur = 0.12, attack = 0.002, decay = 8, noise = 0.01, harm = 0.3, fmRatio = 2, fmIndex = 0.2, vol = 0.78 },
        { name = "halo", wave = "bell", f1 = 523, f2 = 523, dur = 0.3, attack = 0.004, decay = 4, noise = 0.02, harm = 0.5, fmRatio = 2, fmIndex = 0.5, vol = 0.82 },
        { name = "doom", wave = "saw", f1 = 110, f2 = 70, dur = 0.28, attack = 0.003, decay = 4, noise = 0.35, harm = 0.4, fmRatio = 2, fmIndex = 0.2, vol = 0.84 },
        { name = "quake", wave = "square", f1 = 1568, f2 = 784, dur = 0.1, attack = 0.001, decay = 12, noise = 0.1, harm = 0.1, fmRatio = 2, fmIndex = 0.2, vol = 0.6 },
        { name = "bhop", wave = "sine", f1 = 1760, f2 = 880, dur = 0.09, attack = 0.001, decay = 13, noise = 0.01, harm = 0.1, fmRatio = 2, fmIndex = 0.2, vibRate = 30, vibDepth = 0.03, vol = 0.78 },
        { name = "anime", wave = "chirp", f1 = 1320, f2 = 2640, dur = 0.16, attack = 0.002, decay = 6, noise = 0.01, harm = 0.2, fmRatio = 2, fmIndex = 0.2, vibRate = 14, vibDepth = 0.03, vol = 0.74 },
        { name = "kawaii", wave = "bell", f1 = 2093, f2 = 2093, dur = 0.18, attack = 0.002, decay = 7, noise = 0.01, harm = 0.25, fmRatio = 2, fmIndex = 0.3, vibRate = 20, vibDepth = 0.04, vol = 0.72 },
        { name = "bell", wave = "bell", f1 = 880, f2 = 880, dur = 0.26, attack = 0.002, decay = 5, noise = 0.01, harm = 0.5, fmRatio = 2.76, fmIndex = 0.5, vol = 0.86 },
        { name = "laser", wave = "saw", f1 = 2400, f2 = 400, dur = 0.16, attack = 0.001, decay = 6, noise = 0.02, harm = 0.2, fmRatio = 2, fmIndex = 0.4, vibRate = 15, vibDepth = 0.02, vol = 0.7 },
        { name = "glass", wave = "bell", f1 = 3136, f2 = 3136, dur = 0.13, attack = 0.001, decay = 11, noise = 0.15, harm = 0.2, fmRatio = 3.01, fmIndex = 0.4, vol = 0.75 },
        { name = "pop", wave = "sine", f1 = 300, f2 = 180, dur = 0.07, attack = 0.001, decay = 15, noise = 0.2, harm = 0.1, fmRatio = 2, fmIndex = 0.2, vol = 0.85 },
        { name = "click", wave = "noise", f1 = 1000, f2 = 1000, dur = 0.04, attack = 0.0005, decay = 25, noise = 0.0, harm = 0, fmRatio = 2, fmIndex = 0, vol = 0.65 },
        { name = "thud", wave = "tri", f1 = 120, f2 = 70, dur = 0.16, attack = 0.002, decay = 10, noise = 0.1, harm = 0.1, fmRatio = 2, fmIndex = 0.2, vol = 0.9 },
        { name = "bass", wave = "saw", f1 = 80, f2 = 55, dur = 0.25, attack = 0.003, decay = 5, noise = 0.05, harm = 0.3, fmRatio = 2, fmIndex = 0.2, vol = 0.85 },
        { name = "shock", wave = "fm", f1 = 1200, f2 = 300, dur = 0.18, attack = 0.001, decay = 7, noise = 0.2, harm = 0.2, fmRatio = 4, fmIndex = 1.3, vol = 0.82 },
        { name = "ice", wave = "bell", f1 = 2637, f2 = 2637, dur = 0.2, attack = 0.001, decay = 6, noise = 0.08, harm = 0.4, fmRatio = 2.76, fmIndex = 0.8, vol = 0.78 },
        { name = "fire", wave = "saw", f1 = 300, f2 = 150, dur = 0.24, attack = 0.003, decay = 5, noise = 0.5, harm = 0.3, fmRatio = 2, fmIndex = 0.2, vol = 0.8 },
        { name = "vinyl", wave = "tri", f1 = 600, f2 = 600, dur = 0.16, attack = 0.002, decay = 7, noise = 0.25, harm = 0.2, fmRatio = 2, fmIndex = 0.2, vibRate = 3, vibDepth = 0.02, vol = 0.82 },
        { name = "pulse", wave = "square", f1 = 740, f2 = 740, dur = 0.1, attack = 0.004, decay = 6, noise = 0.05, harm = 0.1, fmRatio = 2, fmIndex = 0.2, vibRate = 16, vibDepth = 0.03, vol = 0.62 },
        { name = "sniper", wave = "bell", f1 = 1480, f2 = 740, dur = 0.22, attack = 0.001, decay = 6, noise = 0.1, harm = 0.35, fmRatio = 2.5, fmIndex = 0.9, vol = 0.86 },
        { name = "triple t", wave = "metal", f1 = 168, f2 = 104, dur = 0.36, attack = 0.001, decay = 5.5, noise = 0.3, harm = 0.65, fmRatio = 2.4, fmIndex = 0.35, vol = 0.95 },
    }

    local BY_NAME = {}
    local NAMES = {}
    for i = 1, #CATALOG do
        local spec = CATALOG[i]
        spec.index = i
        BY_NAME[spec.name] = spec
        NAMES[i] = spec.name
    end
    SOUND.catalog = CATALOG
    SOUND.names = NAMES
    SOUND.byName = BY_NAME
    SOUND.count = #CATALOG

    local SR = 44100
    local TWO_PI = math.pi * 2

    local function le16(v)
        return string.char(v % 256, math.floor(v / 256) % 256)
    end
    local function le32(v)
        return string.char(v % 256, math.floor(v / 256) % 256, math.floor(v / 65536) % 256, math.floor(v / 16777216) % 256)
    end
    local function rngNext(state)
        state = (state * 1103515245 + 12345) % 2147483648
        return state, (state / 1073741824) - 1
    end

    function SOUND.buildWav(name)
        local spec = BY_NAME[name] or CATALOG[1]
        local dur = math.max(tonumber(spec.dur) or 0.14, 0.02)
        local n = math.max(16, math.floor(dur * SR))
        local f1 = tonumber(spec.f1) or 880
        local f2 = tonumber(spec.f2) or f1
        local ratio = f2 / math.max(f1, 1)
        local attack = math.max(tonumber(spec.attack) or 0.002, 0.0005)
        local decay = tonumber(spec.decay) or 7
        local noiseMix = tonumber(spec.noise) or 0
        local harm = tonumber(spec.harm) or 0
        local fmRatio = tonumber(spec.fmRatio) or 2
        local fmIndex = tonumber(spec.fmIndex) or 0
        local vibRate = tonumber(spec.vibRate) or 0
        local vibDepth = tonumber(spec.vibDepth) or 0
        local vol = tonumber(spec.vol) or 0.85
        local wave = spec.wave or "sine"
        local rng = ((spec.index or 1) * 7919 + 104729) % 2147483647
        local phase = 0
        local parts = {}
        local fadeN = math.min(90, math.floor(n / 4))
        for i = 0, n - 1 do
            local t = i / SR
            local u = t / dur
            local freq = f1 * ratio ^ u
            if vibRate > 0 and vibDepth > 0 then
                freq = freq * (1 + vibDepth * math.sin(TWO_PI * vibRate * t))
            end
            phase = phase + TWO_PI * freq / SR
            local s
            if wave == "noise" then
                rng, s = rngNext(rng)
            elseif wave == "tri" then
                s = (2 / math.pi) * math.asin(math.sin(phase))
            elseif wave == "saw" then
                s = 2 * ((phase / TWO_PI) % 1) - 1
            elseif wave == "square" then
                s = math.sin(phase) >= 0 and 1 or -1
            elseif wave == "bell" then
                s = math.sin(phase) + harm * math.sin(phase * 2) * math.exp(-t * 9) + 0.35 * math.sin(phase * 3.01) * math.exp(-t * 13)
            elseif wave == "metal" then
                s = math.sin(phase) + 0.55 * harm * math.sin(phase * 1.41) + 0.35 * harm * math.sin(phase * 2.37)
            elseif wave == "fm" then
                s = math.sin(phase + fmIndex * math.exp(-t * 12) * math.sin(phase * fmRatio))
            else
                s = math.sin(phase)
            end
            if noiseMix > 0 and wave ~= "noise" then
                local nz
                rng, nz = rngNext(rng)
                s = s * (1 - noiseMix * 0.5) + nz * noiseMix
            end
            local env = math.exp(-decay * u)
            if t < attack then env = env * (t / attack) end
            if i > n - fadeN then env = env * ((n - i) / fadeN) end
            local sample = s * env * vol
            if sample > 0.97 then sample = 0.97 elseif sample < -0.97 then sample = -0.97 end
            local v = math.floor(sample * 32767)
            if v < 0 then v = v + 65536 end
            parts[#parts + 1] = string.char(v % 256, math.floor(v / 256) % 256)
        end
        local data = table.concat(parts)
        local header = "RIFF" .. le32(36 + #data) .. "WAVE" .. "fmt " .. le32(16)
            .. le16(1) .. le16(1) .. le32(SR) .. le32(SR * 2) .. le16(2) .. le16(16)
            .. "data" .. le32(#data)
        return header .. data, dur
    end

    local BUILTIN_SLIDER = "rbxasset://sounds/volume_slider.ogg"
    local BUILTIN_LAND = "rbxasset://sounds/action_jump_land.mp3"
    local function fallbackFor(spec)
        local f1 = tonumber(spec.f1) or 880
        if f1 <= 260 then
            return BUILTIN_LAND, __VH.clamp(f1 / 180, 0.5, 1.8)
        end
        return BUILTIN_SLIDER, __VH.clamp(f1 / 1800, 0.8, 3.2)
    end

    local urlCache = {}
    local writtenFiles = {}
    SOUND.urlCache = urlCache
    SOUND.writtenFiles = writtenFiles

    local function slug(s)
        local out = string.lower(tostring(s))
        out = string.gsub(out, "[^%w]", "")
        return out
    end

    local REMOTE_BASES = {
        "https://raw.githubusercontent.com/diamantmuqici-dotcom/vanta/main/sounds/",
        "https://cdn.jsdelivr.net/gh/diamantmuqici-dotcom/vanta@main/sounds/",
    }
    SOUND.remoteBaseUrls = REMOTE_BASES
    SOUND.remoteHits = 0
    SOUND.synthHits = 0

    local function isWavBytes(body)
        return type(body) == "string" and #body > 1000
            and string.sub(body, 1, 4) == "RIFF"
            and string.sub(body, 9, 12) == "WAVE"
    end

    local function fetchRemoteWav(name)
        local file = slug(name) .. ".wav"
        for _, base in ipairs(REMOTE_BASES) do
            local ok, body = pcall(function() return game:HttpGet(base .. file, true) end)
            if ok and isWavBytes(body) then return body end
        end
        -- some executors only expose syn.request or the global request
        if type(syn) == "table" and type(syn.request) == "function" then
            for _, base in ipairs(REMOTE_BASES) do
                local ok, res = pcall(function() return syn.request({ Url = base .. file, Method = "GET" }) end)
                if ok and type(res) == "table" and isWavBytes(res.Body) then return res.Body end
            end
        end
        if type(request) == "function" then
            for _, base in ipairs(REMOTE_BASES) do
                local ok, res = pcall(function() return request({ Url = base .. file, Method = "GET" }) end)
                if ok and type(res) == "table" and isWavBytes(res.Body) then return res.Body end
            end
        end
        return nil
    end

    local function resolveAsset(name)
        local spec = BY_NAME[name] or CATALOG[1]
        local cached = urlCache[spec.name]
        if cached then return cached, spec, nil end
        if writefile and getcustomasset then
            local path = "rr_ollie_snd_" .. slug(spec.name) .. ".wav"
            local wrote = false
            local remote = fetchRemoteWav(spec.name)
            if remote then
                local okW = pcall(function() writefile(path, remote) end)
                if okW then
                    wrote = true
                    SOUND.remoteHits = SOUND.remoteHits + 1
                end
            end
            if not wrote then
                local okW = pcall(function()
                    local bytes = SOUND.buildWav(spec.name)
                    writefile(path, bytes)
                end)
                if okW then
                    wrote = true
                    SOUND.synthHits = SOUND.synthHits + 1
                end
            end
            if wrote then
                writtenFiles[path] = spec.name
                local okU, url = pcall(getcustomasset, path)
                if okU and type(url) == "string" and #url > 0 then
                    urlCache[spec.name] = url
                    return url, spec, nil
                end
            end
        end
        local id, speed = fallbackFor(spec)
        return id, spec, speed
    end

    function SOUND.prefetch(names)
        if not (writefile and getcustomasset) then return 0 end
        local count, seen = 0, {}
        for _, name in ipairs(names or {}) do
            if BY_NAME[name] and not seen[name] then
                seen[name] = true
                local url, _, speed = resolveAsset(name)
                if url and not speed then count = count + 1 end
            end
        end
        return count
    end

    local KINDS = { "hit", "kill", "headshot", "armor", "down", "streak", "vehicle" }
    local KIND_CFG = {
        hit = { toggle = "hitSound", name = "hitSoundName" },
        kill = { toggle = "killSound", name = "killSoundName" },
        headshot = { toggle = "headshotSound", name = "headshotSoundName" },
        armor = { toggle = "armorSound", name = "armorSoundName" },
        down = { toggle = "downSound", name = "downSoundName" },
        streak = { toggle = "streakSound", name = "streakSoundName" },
        vehicle = { toggle = "vehicleSound", name = "vehicleSoundName" },
    }

    function SOUND.schedulePrefetch()
        if not (task and type(task.spawn) == "function") then return end
        task.spawn(function()
            local names = {}
            for _, kind in ipairs(KINDS) do
                local cfg = KIND_CFG[kind]
                if cfg and (writefile and getcustomasset) then
                    local nm = C[cfg.name]
                    if BY_NAME[nm] then names[#names + 1] = nm end
                end
            end
            SOUND.prefetch(names)
        end)
    end

    local pools, poolIdx, lastPlay = {}, {}, {}
    local poolSize = { hit = 4, kill = 2, headshot = 2, armor = 2, down = 2, streak = 2, vehicle = 2 }
    local minGap = { hit = 0.03, kill = 0.05, headshot = 0.05, armor = 0.05, down = 0.05, streak = 0.08, vehicle = 0.05 }
    local stats = { hit = 0, kill = 0, lastHit = nil, lastKill = nil }
    for _, k in ipairs(KINDS) do
        pools[k] = {}
        poolIdx[k] = 0
        lastPlay[k] = -1e9
    end
    SOUND.pools = pools
    SOUND.stats = stats

    local function getService(name)
        local ok, svc = pcall(function() return game:GetService(name) end)
        if ok then return svc end
        return nil
    end

    local function ensureVoice(kind, slot)
        local v = pools[kind][slot]
        if v and v.Parent then return v end
        local ok, s = pcall(function() return Instance.new("Sound") end)
        if not (ok and s) then return nil end
        pcall(function()
            local label = kind == "hit" and "OllieHitSound"
                or kind == "kill" and "OllieKillSound"
                or ("Ollie" .. kind .. "Sound")
            s.Name = label .. tostring(slot)
            local svc = getService("SoundService")
            if svc then s.Parent = svc end
        end)
        pools[kind][slot] = s
        return s
    end

    function SOUND.play(kind, force)
        local cfg = KIND_CFG[kind]
        if not cfg then return false end
        local name = C[cfg.name]
        if not BY_NAME[name] then name = CATALOG[1].name end
        if not force then
            if not C[cfg.toggle] then return false end
            local now = os.clock()
            if now - (lastPlay[kind] or -1e9) < (minGap[kind] or 0.03) then return false end
            lastPlay[kind] = now
        end
        local url, spec, speed = resolveAsset(name)
        local size = poolSize[kind] or 2
        local slot = (poolIdx[kind] % size) + 1
        poolIdx[kind] = slot
        local voice = ensureVoice(kind, slot)
        if not voice then return false end
        local vol = __VH.clamp(tonumber(C.soundVolume) or 1, 0, 3)
        local ok = pcall(function()
            voice.SoundId = url
            voice.Volume = __VH.clamp(vol * (tonumber(spec.vol) or 0.85), 0, 5)
            voice.PlaybackSpeed = speed or 1
            voice.TimePosition = 0
            voice.Looped = false
            voice:Play()
        end)
        if ok then
            stats[kind] = (stats[kind] or 0) + 1
            if kind == "hit" then
                stats.lastHit = name
            elseif kind == "kill" then
                stats.lastKill = name
            else
                stats["last_" .. kind] = name
            end
        end
        return ok
    end
    SOUND.playHit = function() return SOUND.play("hit") end
    SOUND.playKill = function() return SOUND.play("kill") end
    SOUND.playExtra = function(kind, force) return SOUND.play(kind, force) end
    SOUND.previewHit = function() return SOUND.play("hit", true) end
    SOUND.previewKill = function() return SOUND.play("kill", true) end

    -- Deletes cached WAVs that no configured cue uses any more. Keys stay in
    -- writtenFiles so cleanup still owns (and can re-delete) every file written.
    function SOUND.prune(active)
        if not delfile then return end
        for path, name in pairs(writtenFiles) do
            if name and active and not active[name] then
                pcall(delfile, path)
                writtenFiles[path] = false
                urlCache[name] = nil
            end
        end
    end

    function SOUND.cleanup()
        for _, kind in ipairs(KINDS) do
            local list = pools[kind]
            for slot in pairs(list) do
                local s = list[slot]
                list[slot] = nil
                if s then
                    pcall(function()
                        s:Stop()
                        s:Destroy()
                    end)
                end
            end
            poolIdx[kind] = 0
        end
        for k in pairs(urlCache) do urlCache[k] = nil end
        if delfile then
            for path in pairs(writtenFiles) do
                pcall(delfile, path)
            end
        end
        for path in pairs(writtenFiles) do writtenFiles[path] = nil end
    end
end
__VH.initSoundModule()
if S.SOUND and S.SOUND.schedulePrefetch then pcall(S.SOUND.schedulePrefetch) end

S.skeletonEdges = {
    { "Head", "UpperTorso" },
    { "UpperTorso", "LowerTorso" },
    { "UpperTorso", "LeftUpperArm" },
    { "LeftUpperArm", "LeftLowerArm" },
    { "LeftLowerArm", "LeftHand" },
    { "UpperTorso", "RightUpperArm" },
    { "RightUpperArm", "RightLowerArm" },
    { "RightLowerArm", "RightHand" },
    { "LowerTorso", "LeftUpperLeg" },
    { "LeftUpperLeg", "LeftLowerLeg" },
    { "LeftLowerLeg", "LeftFoot" },
    { "LowerTorso", "RightUpperLeg" },
    { "RightUpperLeg", "RightLowerLeg" },
    { "RightLowerLeg", "RightFoot" },
}
S.skeletonEdgesR6 = {
    { "Head", "Torso" },
    { "Torso", "Left Arm" },
    { "Torso", "Right Arm" },
    { "Torso", "Left Leg" },
    { "Torso", "Right Leg" },
}
S.skeletonLineCount = #S.skeletonEdges

function __VH.newPlayerEsp()
    local t = {
        box = __VH.newObj("Square"),
        name = __VH.newObj("Text"),
        safeTag = __VH.newObj("Text"),
        info = __VH.newObj("Text"),
        dist = __VH.newObj("Text"),
        hpBg = __VH.newObj("Square"),
        hpBar = __VH.newObj("Square"),
        armorBg = __VH.newObj("Square"),
        armorBar = __VH.newObj("Square"),
        hpText = __VH.newObj("Text"),
        armorText = __VH.newObj("Text"),
        bagText = __VH.newObj("Text"),
        tracer = __VH.newObj("Line"),
        iconBg = __VH.newObj("Square"),
        icon = __VH.newObj("Text"),
        headDot = __VH.newObj("Circle"),
        arrow = __VH.newObj("Square"),
        arrowLine = __VH.newObj("Line"),
        arrowText = __VH.newObj("Text"),
        corners = {},
        skeleton = {},
    }
    for i = 1, 8 do
        t.corners[i] = __VH.newObj("Line")
    end
    for i = 1, S.skeletonLineCount do
        local line = __VH.newObj("Line")
        if line then line.Thickness = 1.5 end
        t.skeleton[i] = line
    end
    if t.iconBg then
        t.iconBg.Filled = true
        t.iconBg.Transparency = 0.25
    end
    if t.icon then
        t.icon.Size = 11
        t.icon.Center = true
        t.icon.Outline = true
        t.icon.OutlineColor = Color3.new(0, 0, 0)
    end
    if t.box then
        t.box.Thickness = 1.5
        t.box.Filled = false
    end
    local function initText(obj, size)
        if not obj then return end
        obj.Size = size
        obj.Center = true
        obj.Outline = true
        obj.OutlineColor = Color3.new(0, 0, 0)
    end
    initText(t.name, 13)
    initText(t.safeTag, 10)
    if t.safeTag then t.safeTag.Color = Color3.fromRGB(88, 235, 166) end
    initText(t.info, 11)
    initText(t.dist, 10)
    initText(t.hpText, 11)
    initText(t.armorText, 11)
    initText(t.bagText, 11)
    initText(t.arrowText, 11)
    if t.hpText then t.hpText.Color = Color3.fromRGB(140, 235, 140) end
    if t.armorText then t.armorText.Color = Color3.fromRGB(96, 176, 255) end
    if t.bagText then t.bagText.Color = Color3.fromRGB(255, 215, 90) end
    if t.hpBg then
        t.hpBg.Filled = true
        t.hpBg.Transparency = 0.25
    end
    if t.hpBar then
        t.hpBar.Filled = true
    end
    if t.armorBg then
        t.armorBg.Filled = true
        t.armorBg.Transparency = 0.25
    end
    if t.armorBar then
        t.armorBar.Filled = true
    end
    if t.headDot then
        t.headDot.Filled = true
        t.headDot.Thickness = 1
    end
    if t.arrow then
        t.arrow.Filled = true
    end
    if t.arrowLine then
        t.arrowLine.Thickness = 2
    end
    if t.tracer then
        t.tracer.Thickness = 1
    end
    for i = 1, 8 do
        local c = t.corners[i]
        if c then c.Thickness = 2 end
    end
    return t
end

function __VH.destroyPlayerEsp(t)
    if not t then return end
    __VH.removeObj(t.box)
    __VH.removeObj(t.name)
    __VH.removeObj(t.info)
    __VH.removeObj(t.dist)
    __VH.removeObj(t.hpBg)
    __VH.removeObj(t.hpBar)
    __VH.removeObj(t.armorBg)
    __VH.removeObj(t.armorBar)
    __VH.removeObj(t.hpText)
    __VH.removeObj(t.armorText)
    __VH.removeObj(t.safeTag)
    __VH.removeObj(t.bagText)
    __VH.removeObj(t.tracer)
    __VH.removeObj(t.iconBg)
    __VH.removeObj(t.icon)
    __VH.removeObj(t.headDot)
    __VH.removeObj(t.arrow)
    __VH.removeObj(t.arrowLine)
    __VH.removeObj(t.arrowText)
    for _, c in pairs(t.corners) do __VH.removeObj(c) end
    for _, line in pairs(t.skeleton or {}) do __VH.removeObj(line) end
end

function __VH.hidePlayerEsp(t)
    if not t then return end
    __VH.showObj(t.box, false)
    __VH.showObj(t.name, false)
    __VH.showObj(t.safeTag, false)
    __VH.showObj(t.info, false)
    __VH.showObj(t.dist, false)
    __VH.showObj(t.hpBg, false)
    __VH.showObj(t.hpBar, false)
    __VH.showObj(t.armorBg, false)
    __VH.showObj(t.armorBar, false)
    __VH.showObj(t.hpText, false)
    __VH.showObj(t.armorText, false)
    __VH.showObj(t.bagText, false)
    __VH.showObj(t.tracer, false)
    __VH.showObj(t.iconBg, false)
    __VH.showObj(t.icon, false)
    __VH.showObj(t.headDot, false)
    __VH.showObj(t.arrow, false)
    __VH.showObj(t.arrowLine, false)
    __VH.showObj(t.arrowText, false)
    for _, c in pairs(t.corners) do __VH.showObj(c, false) end
    for _, line in pairs(t.skeleton or {}) do __VH.showObj(line, false) end
end

function __VH.newVehicleEsp()
    return {
        box = __VH.newObj("Square"),
        name = __VH.newObj("Text"),
        dist = __VH.newObj("Text"),
        corner = {
            __VH.newObj("Line"), __VH.newObj("Line"), __VH.newObj("Line"), __VH.newObj("Line"),
            __VH.newObj("Line"), __VH.newObj("Line"), __VH.newObj("Line"), __VH.newObj("Line"),
        },
    }
end

function __VH.hideVehicleEsp(t)
    if not t then return end
    __VH.showObj(t.box, false)
    __VH.showObj(t.name, false)
    __VH.showObj(t.dist, false)
    for _, c in pairs(t.corner or {}) do __VH.showObj(c, false) end
end

function __VH.destroyVehicleEsp(t)
    if not t then return end
    __VH.removeObj(t.box)
    __VH.removeObj(t.name)
    __VH.removeObj(t.dist)
    for _, c in pairs(t.corner or {}) do __VH.removeObj(c) end
    if t.highlight then
        pcall(function() t.highlight.Enabled = false end)
        pcall(function() t.highlight:Destroy() end)
        t.highlight = nil
    end
end

-- Vehicle chams: a world-space Highlight over the vehicle model, same engine
-- feature as the player chams. Parked / police / owned cars get a distinct
-- color so a getaway car reads instantly through walls.
function __VH.applyVehicleChams(entry, vehicle, throughWalls, color)
    if not (entry and vehicle and vehicle.Parent) then return end
    if not entry.highlight or entry.highlight.Parent ~= vehicle then
        if entry.highlight then pcall(function() entry.highlight:Destroy() end) end
        local hi = nil
        local okNew = pcall(function() hi = Instance.new("Highlight") end)
        if not (okNew and hi) then return end
        pcall(function()
            hi.Name = "VantaCarChams"
            hi.Adornee = vehicle
            hi.Parent = vehicle
        end)
        entry.highlight = hi
    end
    local hi = entry.highlight
    pcall(function()
        local fill = __VH.clamp(tonumber(C.vehicleChamsFill) or 0.45, 0.15, 0.95)
        if C.chamsPulse then
            fill = __VH.clamp(fill + math.sin(tick() * 2.4) * 0.12, 0.12, 0.95)
        end
        hi.Enabled = true
        hi.FillColor = color
        hi.OutlineColor = Color3.fromRGB(255, 255, 255)
        hi.FillTransparency = fill
        hi.OutlineTransparency = 0.05
        hi.DepthMode = throughWalls and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
    end)
end

function __VH.hideVehicleChams(entry)
    if entry and entry.highlight then
        pcall(function() entry.highlight.Enabled = false end)
    end
end

function __VH.vehicleChamsColor(vehicle)
    local label = nil
    pcall(function()
        label = vehicle:GetAttribute("VehicleName") or vehicle:GetAttribute("Name") or vehicle.Name
    end)
    local low = string.lower(tostring(label or ""))
    if string.find(low, "police", 1, true) or string.find(low, "cop", 1, true) or string.find(low, "patrol", 1, true) then
        return Color3.fromRGB(74, 160, 255)
    end
    if string.find(low, "armored", 1, true) or string.find(low, "swat", 1, true) then
        return Color3.fromRGB(255, 86, 86)
    end
    if string.find(low, "truck", 1, true) or string.find(low, "cargo", 1, true) or string.find(low, "van", 1, true) then
        return Color3.fromRGB(255, 205, 70)
    end
    return Color3.fromRGB(255, 150, 60)
end
-- ============================================================
-- WORLD SCAN (ALL WORKSPACE PROMPTS + VEHICLE SEATS)
-- ============================================================
function __VH.worldAddPrompt(prompt)
    if not prompt then return end
    S.promptSet = S.promptSet or {}
    S.prompts = S.prompts or {}
    if not S.promptSet[prompt] then
        S.promptSet[prompt] = true
        table.insert(S.prompts, prompt)
    end
end

function __VH.worldRemovePrompt(prompt)
    if not prompt then return end
    if S.promptSet then S.promptSet[prompt] = nil end
    local list = S.prompts
    if list then
        local idx = table.find(list, prompt)
        if idx then table.remove(list, idx) end
    end
end

function __VH.worldAddSeat(seat)
    if not seat then return end
    S.seatSet = S.seatSet or {}
    S.seats = S.seats or {}
    if not S.seatSet[seat] then
        S.seatSet[seat] = true
        table.insert(S.seats, seat)
    end
    local model = seat:FindFirstAncestorOfClass("Model") or seat.Parent
    if model then
        S.vehicleSet = S.vehicleSet or {}
        if not S.vehicleSet[model] then
            S.vehicleSet[model] = true
            S.vehicleModels = S.vehicleModels or {}
            S.vehicles = S.vehicles or {}
            table.insert(S.vehicleModels, model)
            table.insert(S.vehicles, model)
        end
    end
end

function __VH.worldRemoveSeat(seat)
    if not seat then return end
    if S.seatSet then S.seatSet[seat] = nil end
    local list = S.seats
    if list then
        local idx = table.find(list, seat)
        if idx then table.remove(list, idx) end
    end
    local model = seat:FindFirstAncestorOfClass("Model") or seat.Parent
    if model and S.vehicleSet and S.vehicleSet[model] then
        local still = false
        for _, s in ipairs(S.seats or {}) do
            if s and (s:FindFirstAncestorOfClass("Model") or s.Parent) == model then
                still = true
                break
            end
        end
        if not still then
            S.vehicleSet[model] = nil
            local mi = table.find(S.vehicleModels or {}, model)
            if mi then table.remove(S.vehicleModels, mi) end
            local vi = table.find(S.vehicles or {}, model)
            if vi then table.remove(S.vehicles, vi) end
        end
    end
end

function __VH.refreshWorldScan()
    S.prompts = {}
    S.promptSet = {}
    S.seats = {}
    S.seatSet = {}
    S.vehicleModels = {}
    S.vehicles = {}
    S.vehicleSet = {}
    local count = 0
    for _, d in ipairs(Workspace:GetDescendants()) do
        count = count + 1
        if d:IsA("VehicleSeat") then
            __VH.worldAddSeat(d)
        elseif d:IsA("ProximityPrompt") then
            __VH.worldAddPrompt(d)
        end
    end
    S.lastScan = tick()
    S.lastScanCount = count
end
S.refreshWorldScan = __VH.refreshWorldScan

function S.worldDescendantAdded(d)
    if not d then return end
    local okP, isP = pcall(function() return d:IsA("ProximityPrompt") end)
    if okP and isP then
        __VH.worldAddPrompt(d)
        return
    end
    local okS, isS = pcall(function() return d:IsA("VehicleSeat") end)
    if okS and isS then
        __VH.worldAddSeat(d)
    end
end

function S.worldDescendantRemoving(d)
    if not d then return end
    local okP, isP = pcall(function() return d:IsA("ProximityPrompt") end)
    if okP and isP then
        __VH.worldRemovePrompt(d)
        return
    end
    local okS, isS = pcall(function() return d:IsA("VehicleSeat") end)
    if okS and isS then
        __VH.worldRemoveSeat(d)
    end
end

-- ============================================================
-- ROB RUSH ADAPTER (STORE / WEAPONS / STATS / REMOTES)
-- Polsia Studio's ROB RUSH moved its module tree between updates (and the
-- Dec 13 anti-cheat update re-arranged remotes), so nothing is resolved by
-- one fixed path. Every module has candidate paths plus a bounded BFS
-- fallback; every remote is matched by exact name first, then by aliases.
-- ============================================================
local fireproximityprompt = (ENV and ENV.fireproximityprompt) or fireproximityprompt

function __VH.rrFindChildPath(root, names)
    local node = root
    for _, name in ipairs(names) do
        if not node then return nil end
        local ok, child = pcall(function() return node:FindFirstChild(name) end)
        node = ok and child or nil
    end
    return node
end

-- bounded breadth-first module lookup under a root
function __VH.rrFindModule(root, wantedNames, checkFn)
    if not root then return nil end
    local queue = { root }
    local head, visited = 1, 0
    while head <= #queue and visited < 4000 do
        local node = queue[head]
        head = head + 1
        visited = visited + 1
        local ok, children = pcall(function() return node:GetChildren() end)
        if ok and type(children) == "table" then
            for _, c in ipairs(children) do
                if c:IsA("ModuleScript") then
                    local okName, nm = pcall(function() return c.Name end)
                    if okName and wantedNames[nm] then
                        local okReq, mod = pcall(require, c)
                        if okReq and checkFn(mod) then return mod, c end
                    end
                elseif c:IsA("Folder") or c:IsA("Configuration") then
                    if #queue < 4000 then queue[#queue + 1] = c end
                end
            end
        end
    end
    return nil
end

function __VH.rrModuleUsable(mod, method)
    if type(mod) ~= "table" then return false end
    if method and type(mod[method]) == "function" then return true end
    return type(mod.Get) == "function" or type(mod.Compute) == "function" or type(mod.GetWeapon) == "function"
end

function __VH.rrStore()
    if S.rrStore then return S.rrStore end
    local now = tick()
    if S.rrStoreRetry and now < S.rrStoreRetry then return nil end
    S.rrStoreRetry = now + 2
    local candidates = {
        { LP, { "PlayerScripts", "Client", "Store" } },
        { LP, { "PlayerScripts", "Store" } },
        { LP, { "PlayerScripts", "Client", "State", "Store" } },
        { ReplicatedStorage, { "Client", "Store" } },
        { ReplicatedStorage, { "Store" } },
    }
    for _, c in ipairs(candidates) do
        local node = __VH.rrFindChildPath(c[1], c[2])
        if node then
            local ok, store = pcall(require, node)
            if ok and type(store) == "table" and type(store.Get) == "function" then
                S.rrStore = store
                return store
            end
        end
    end
    local found = __VH.rrFindModule(LP, { Store = true, ClientStore = true, StateStore = true }, function(mod)
        return type(mod) == "table" and type(mod.Get) == "function"
    end)
    if found then S.rrStore = found return found end
    return nil
end

function __VH.rrWeapons()
    if S.rrWeapons then return S.rrWeapons end
    local now = tick()
    if S.rrWeaponsRetry and now < S.rrWeaponsRetry then return nil end
    S.rrWeaponsRetry = now + 2
    local candidates = {
        { ReplicatedStorage, { "Shared", "Config", "Weapons" } },
        { ReplicatedStorage, { "Shared", "Weapons" } },
        { ReplicatedStorage, { "Shared", "Config", "WeaponConfig" } },
        { ReplicatedStorage, { "Config", "Weapons" } },
        { ReplicatedStorage, { "Weapons" } },
    }
    for _, c in ipairs(candidates) do
        local node = __VH.rrFindChildPath(c[1], c[2])
        if node then
            local ok, mod = pcall(require, node)
            if ok and type(mod) == "table" and (type(mod.Get) == "function" or type(mod.GetWeapon) == "function") then
                S.rrWeapons = mod
                return mod
            end
        end
    end
    local found = __VH.rrFindModule(ReplicatedStorage, { Weapons = true, WeaponsConfig = true, GunConfig = true, Guns = true }, function(mod)
        return type(mod) == "table" and (type(mod.Get) == "function" or type(mod.GetWeapon) == "function" or type(mod.Definitions) == "table")
    end)
    if found then S.rrWeapons = found return found end
    return nil
end

function __VH.rrWeaponStats()
    if S.rrWeaponStats then return S.rrWeaponStats end
    local now = tick()
    if S.rrWeaponStatsRetry and now < S.rrWeaponStatsRetry then return nil end
    S.rrWeaponStatsRetry = now + 2
    local candidates = {
        { ReplicatedStorage, { "Shared", "Combat", "WeaponStats" } },
        { ReplicatedStorage, { "Shared", "Combat", "Stats" } },
        { ReplicatedStorage, { "Shared", "WeaponStats" } },
        { ReplicatedStorage, { "Combat", "WeaponStats" } },
    }
    for _, c in ipairs(candidates) do
        local node = __VH.rrFindChildPath(c[1], c[2])
        if node then
            local ok, mod = pcall(require, node)
            if ok and type(mod) == "table" and type(mod.Compute) == "function" then
                S.rrWeaponStats = mod
                return mod
            end
        end
    end
    local found = __VH.rrFindModule(ReplicatedStorage, { WeaponStats = true, CombatStats = true, Stats = true }, function(mod)
        return type(mod) == "table" and type(mod.Compute) == "function"
    end)
    if found then S.rrWeaponStats = found return found end
    return nil
end

local REMOTE_ALIASES = {
    Fire = { "Fire", "Shoot", "FireWeapon", "GunFire", "WeaponFire", "Projectile", "FireGun" },
    Reload = { "Reload", "WeaponReload", "ReloadWeapon", "DoReload" },
    Equip = { "Equip", "EquipWeapon", "EquipGun", "SelectWeapon", "SwapWeapon", "SetEquipped" },
    Action = { "Action", "Interact", "PromptAction", "PanelAction", "UseAction" },
    Push = { "Push", "CombatPush", "Feedback", "Events", "Notify", "CombatEvents" },
    FireFx = { "FireFx", "ShotFx", "GunFx", "WeaponFx", "ShotEvent" },
}

function __VH.rrRemoteMatches(name, aliases)
    local low = string.lower(tostring(name or ""))
    for _, a in ipairs(aliases) do
        if low == string.lower(a) then return true end
    end
    -- tolerate prefixed names such as "Weapon/Fire" or "Rush_Shoot"
    for _, a in ipairs(aliases) do
        local al = string.lower(a)
        if #al >= 4 and (low:sub(-#al) == al or low:sub(1, #al) == al) then return true end
    end
    return false
end

function __VH.rrRemote(name)
    if S.rrRemotes and S.rrRemotes[name] then return S.rrRemotes[name] end
    S.rrRemoteCache = S.rrRemoteCache or {}
    local cached = S.rrRemoteCache[name]
    if cached and cached.Parent then return cached end
    local aliases = REMOTE_ALIASES[name] or { name }
    local remotes = __VH.rrFindChildPath(ReplicatedStorage, { "Remotes" })
    local remote = nil
    for _, alias in ipairs(aliases) do
        local ok, found = pcall(function()
            if remotes then return remotes:FindFirstChild(alias) end
            return nil
        end)
        if ok and found then remote = found break end
    end
    if not remote then
        -- bounded BFS of ReplicatedStorage, exact then alias match
        local queue = { ReplicatedStorage }
        local head, visited = 1, 0
        while head <= #queue and visited < 4000 do
            local node = queue[head]
            head = head + 1
            visited = visited + 1
            local ok, children = pcall(function() return node:GetChildren() end)
            if ok and type(children) == "table" then
                for _, c in ipairs(children) do
                    if c:IsA("RemoteEvent") or c:IsA("RemoteFunction") or c:IsA("BindableFunction") then
                        if __VH.rrRemoteMatches(c.Name, aliases) then
                            remote = c
                            break
                        end
                    elseif c:IsA("Folder") or c:IsA("Configuration") then
                        if #queue < 4000 then queue[#queue + 1] = c end
                    end
                end
            end
            if remote then break end
        end
    end
    if remote then
        S.rrRemoteCache[name] = remote
        return remote
    end
    return nil
end

-- ============================================================
-- ANTI-CHEAT STEALTH GUARD
-- ============================================================
-- ROB RUSH's Dec 13 update added server-side auditing for movement speed,
-- remote cadence, impossible shots and reload timing. The hub does not try
-- to lie to the server about state; it simply stays inside client-plausible
-- timing and skips actions a normal client could never perform.
--   stealthGuard  - master switch: when ON, rapid fire is ignored, insta
--                   reload spam is disabled, and every remote send is
--                   humanised with a random jitter window.
--   stealthJitter - max +/- seconds added to each remote send window.
--   stealthFireCap - never send Fire faster than 0.075s and respect the
--                    equipped weapon's real fire interval.
-- ============================================================
function __VH.acJitter(base, spread)
    local j = tonumber(spread) or tonumber(C.stealthJitter) or 0.04
    if j <= 0 then return base end
    return base + (math.random() * 2 - 1) * j
end

function __VH.acStealth()
    return C.stealthGuard ~= false
end

-- token bucket per remote name: at most `burst` sends instantly, refilling
-- at 1/interval per second. Over-budget sends are delayed, never dropped
-- mid-sequence (Fire path checks this, Reload/Equip use it as a hard gate).
local AC_BUCKETS = {}
function __VH.acBucketAllow(name, interval, burst, now)
    now = now or os.clock()
    local b = AC_BUCKETS[name]
    if not b then
        b = { tokens = burst or 1, last = now }
        AC_BUCKETS[name] = b
    end
    local refill = math.max(now - b.last, 0) / math.max(interval, 0.001)
    b.tokens = math.min((burst or 1), b.tokens + refill)
    b.last = now
    if b.tokens >= 1 then
        b.tokens = b.tokens - 1
        return true
    end
    return false
end
S.acBucketAllow = __VH.acBucketAllow
S.acStealth = __VH.acStealth

function __VH.rrWeaponsGet(id)
    if id == nil then return nil end
    local weapons = __VH.rrWeapons()
    if not weapons then return nil end
    local key = tostring(id)
    local ok, def = pcall(weapons.Get, key)
    if ok and type(def) == "table" then return def end
    if type(weapons.GetWeapon) == "function" then
        local ok2, def2 = pcall(weapons.GetWeapon, key)
        if ok2 and type(def2) == "table" then return def2 end
    end
    if type(weapons.Definitions) == "table" then
        local d = weapons.Definitions[key] or weapons.Definitions[tonumber(key) or -1]
        if type(d) == "table" then return d end
    end
    return nil
end

local WEAPON_ICONS = {
    ["Assault Rifle"] = { code = "AR", label = "RIFLE" },
    ["Sniper"] = { code = "SNP", label = "SNIPER" },
    ["SMG"] = { code = "SMG", label = "SMG" },
    ["Shotgun"] = { code = "SHT", label = "SHOTGUN" },
    ["LMG"] = { code = "LMG", label = "LMG" },
    ["Pistol"] = { code = "PST", label = "PISTOL" },
    ["Melee"] = { code = "KNF", label = "MELEE" },
}

function __VH.weaponInfoFromId(id)
    if id == nil or id == "" then return nil end
    local def = __VH.rrWeaponsGet(id)
    local name, cls, dmg, pellets
    if def then
        name = tostring(def.Name or def.DisplayName or def.Id or id)
        cls = tostring(def.Class or def.Category or def.WeaponClass or def.Type or "Weapon")
        dmg = tonumber(def.Damage or def.BaseDamage or def.DamagePerShot or def.DamagePerBullet) or 25
        pellets = tonumber(def.Pellets or def.PelletCount or def.Bullets or def.Projectiles) or 1
    else
        -- before the Weapons module resolves, still show the replicated id
        name = tostring(id)
        cls = "Weapon"
        dmg = 25
        pellets = 1
    end
    if pellets < 1 then pellets = 1 end
    local icon = WEAPON_ICONS[cls] or { code = "GUN", label = string.upper(cls) }
    return {
        code = icon.code,
        label = icon.label,
        name = name,
        id = def and tostring(def.Id or id) or tostring(id),
        class = cls,
        damage = dmg * pellets,
        singleDamage = dmg,
        pellets = pellets,
        def = def,
    }
end

function __VH.getPlayerWeaponInfo(plr)
    local char = plr and plr.Character
    if not char then return nil end
    local id = nil
    local okAttr, attr = pcall(function() return char:GetAttribute("Weapon") end)
    if okAttr and type(attr) == "string" and attr ~= "" then id = attr end
    if not id then
        local okA, attrs = pcall(function() return plr:GetAttributes() end)
        if okA and type(attrs) == "table" then
            for k, v in pairs(attrs) do
                local lk = __VH.lower(tostring(k))
                if type(v) == "string" and v ~= "" and (lk == "weapon" or lk == "gun" or lk == "weaponid") then
                    id = v
                    break
                end
            end
        end
    end
    if not id then
        local okC, cattr = pcall(function() return char:GetAttributes() end)
        if okC and type(cattr) == "table" then
            for k, v in pairs(cattr) do
                local lk = __VH.lower(tostring(k))
                if type(v) == "string" and v ~= "" and (lk == "weapon" or lk == "gun" or lk == "weaponid") then
                    id = v
                    break
                end
            end
        end
    end
    if not id then return nil end
    return __VH.weaponInfoFromId(id)
end

function __VH.shotsFor(health, info, armor)
    local dmg = (info and info.damage) or 25
    if dmg <= 0 then dmg = 25 end
    local total = (tonumber(health) or 100) + math.max(tonumber(armor) or 0, 0)
    return math.max(1, math.ceil(total / dmg))
end

function __VH.getAimPoint(char)
    if not char then return nil end
    local part
    if C.aimbotPart == "Head" then
        part = char:FindFirstChild("Head")
    elseif C.aimbotPart == "Torso" then
        part = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
    end
    if not part then part = char:FindFirstChild("Head") end
    if not part then part = char:FindFirstChild("HumanoidRootPart") end
    return part
end

-- ============================================================
-- RESOLVER: target movement prediction for aimbot / silent / auto kill
-- ============================================================
-- Modes:
--   Hybrid      measured motion first, replicated velocity blended when it
--               agrees (a spoofed high velocity cannot drag the aim point)
--   Velocity    replicated AssemblyLinearVelocity / Velocity
--   Delta       smoothed position delta sampled per frame
--   MoveDir     Humanoid.MoveDirection * WalkSpeed
--   LookVector  root CFrame.LookVector * WalkSpeed while moving
--   Zero        no lead (anti-desync / stationary hold)
do
local RESOLVER_MODES = { "Hybrid", "Velocity", "Delta", "MoveDir", "LookVector", "Zero" }
S.resolverModes = RESOLVER_MODES
S.resolverState = S.resolverState or {}

local function rrIsVec(v)
    return type(v) == "Vector3" or (type(v) == "table" and v.X ~= nil and v.Y ~= nil and v.Z ~= nil)
end

local function rrZeroVec()
    return Vector3.new(0, 0, 0)
end

local function rrReadVelocity(part)
    if not part then return rrZeroVec() end
    local okA, a = pcall(function() return part.AssemblyLinearVelocity end)
    if okA and rrIsVec(a) then return a end
    local okV, v = pcall(function() return part.Velocity end)
    if okV and rrIsVec(v) then return v end
    return rrZeroVec()
end

local function rrSampleTargetVelocity(st, basePos, now)
    local dt = now - (st.lastT or now)
    if not st.lastPos then
        st.lastPos = basePos
        st.lastT = now
        return
    end
    if dt < 0.006 then return end
    local delta = basePos - st.lastPos
    local dist = delta.Magnitude
    local speed = dist / dt
    if dist > 28 or speed > 250 then
        -- teleport or respawn jump: reset history instead of learning it
        st.vel = rrZeroVec()
        st.accel = rrZeroVec()
        st.samples = 0
        st.stillFor = 0
        st.resetT = now
        st.lastPos = basePos
        st.lastT = now
        return
    end
    local raw = delta / dt
    local oldVel = st.vel or rrZeroVec()
    local alpha = 0.38
    if (st.samples or 0) < 1 then
        st.vel = raw
    else
        -- strafe/direction switches need faster adaptation than steady motion
        if (raw - oldVel).Magnitude > 14 then alpha = 0.62 end
        st.vel = oldVel:Lerp(raw, alpha)
    end
    local instAccel = (st.vel - oldVel) / math.max(dt, 0.008)
    if instAccel.Magnitude > 400 then instAccel = rrZeroVec() end
    if st.accel then st.accel = st.accel:Lerp(instAccel, 0.3) else st.accel = instAccel end
    if st.vel.Magnitude > 0.8 then
        st.lastMoveAt = now
        st.stillFor = 0
    else
        st.stillFor = (tonumber(st.stillFor) or 0) + dt
    end
    st.samples = math.min((st.samples or 0) + 1, 90)
    st.lastPos = basePos
    st.lastT = now
end

local function rrComputeResolverVelocity(char, part, st)
    local passive = rrReadVelocity(part)
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if passive.Magnitude < 0.5 and root then
        local rv = rrReadVelocity(root)
        if rv.Magnitude >= 0.5 then passive = rv end
    end
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local walkSpeed = hum and tonumber(hum.WalkSpeed) or 16
    if walkSpeed ~= walkSpeed or walkSpeed < 0 or walkSpeed > 200 then walkSpeed = 16 end
    local moveDir = rrZeroVec()
    if hum then
        local okM, md = pcall(function() return hum.MoveDirection end)
        if okM and rrIsVec(md) then moveDir = md * walkSpeed end
    end
    local lookVec = rrZeroVec()
    if root then
        local okL, lv = pcall(function() return root.CFrame.LookVector end)
        if okL and rrIsVec(lv) then lookVec = lv * walkSpeed end
    end
    local mode = C.resolverMode or "Hybrid"
    if mode == "Zero" then return rrZeroVec() end
    if mode == "Velocity" then return passive end
    if mode == "Delta" then return st.vel or rrZeroVec() end
    if mode == "MoveDir" then return moveDir end
    if mode == "LookVector" then
        if passive.Magnitude < 0.5 and moveDir.Magnitude < 0.5 then return rrZeroVec() end
        return lookVec
    end
    -- Hybrid
    local measured = st.vel or rrZeroVec()
    local samples = st.samples or 0
    local mSpeed = measured.Magnitude
    local pSpeed = passive.Magnitude
    if mSpeed > 250 then measured = rrZeroVec(); mSpeed = 0 end
    if samples < 2 then
        if pSpeed > 0.5 and pSpeed <= 120 then return passive end
        if mSpeed > 0.5 then return measured end
        if moveDir.Magnitude > 0.5 then return moveDir end
        return rrZeroVec()
    end
    if mSpeed <= 0.5 then
        -- measured still: reject an impossible/spoofed reported velocity
        if pSpeed > 60 then return rrZeroVec() end
        if pSpeed > 0.5 and pSpeed < 3 then return passive end
        if moveDir.Magnitude > 0.5 then return moveDir end
        return rrZeroVec()
    end
    if pSpeed > 0.5 and pSpeed < 150 then
        local dot = measured.Unit:Dot(passive.Unit)
        if dot > 0.25 then return measured:Lerp(passive, 0.3) end
    end
    return measured
end

local function rrPingLeadSeconds()
    local okPing, ping = pcall(function()
        local stats = game:GetService("Stats")
        return stats.Network.ServerStatsItem["Data Ping"]:GetValue() / 1000
    end)
    if okPing and type(ping) == "number" and ping > 0 and ping < 0.5 then
        return __VH.clamp(ping * 0.5, 0, 0.12)
    end
    return 0
end

function S.resolveAimPosition(char, part, basePos)
    if not (C.resolver and part and basePos) then return basePos end
    local now = os.clock()
    if now - (S.resolverPruneAt or 0) > 5 then
        S.resolverPruneAt = now
        for p, st in pairs(S.resolverState) do
            if not p.Parent or (st and st.char and not st.char.Parent) then S.resolverState[p] = nil end
        end
    end
    local st = S.resolverState[part]
    if not st or (char and st.char and st.char ~= char) then
        st = { lastPos = basePos, lastT = now, vel = rrZeroVec(), accel = rrZeroVec(), samples = 0, stillFor = 0, char = char }
        S.resolverState[part] = st
    end
    if char then st.char = char end
    rrSampleTargetVelocity(st, basePos, now)
    local adaptive = C.resolverAdaptive ~= false
    local vel = rrComputeResolverVelocity(char, part, st)
    local maxSpeed = 120
    local mag = vel.Magnitude
    if mag > maxSpeed then vel = vel.Unit * maxSpeed end
    local lead = __VH.clamp(tonumber(C.resolverPrediction) or 0.12, 0, 0.35) + rrPingLeadSeconds()
    if adaptive then
        -- teleport reset window: never extrapolate from pre-jump movement
        local sinceReset = now - (tonumber(st.resetT) or -10)
        if sinceReset < 0.05 then
            lead = 0
            vel = rrZeroVec()
        elseif (tonumber(st.stillFor) or 0) > 0.12 then
            -- measured still: drop any spoofed/impossible reported velocity
            vel = rrZeroVec()
        elseif (st.samples or 0) < 2 then
            -- thin sample history: half lead until confidence builds
            lead = lead * 0.5
        end
    end
    lead = __VH.clamp(lead, 0, 0.45)
    local offset = vel * lead
    if adaptive and offset.Magnitude > 0.05 then
        -- acceleration term for strafing targets, bounded so a spike cannot
        -- yank the aim point off the body
        local accel = st.accel or rrZeroVec()
        if accel.Magnitude > 220 then accel = accel.Unit * 220 end
        offset = offset + accel * (0.5 * lead * lead)
        local cap = 14
        if offset.Magnitude > cap then offset = offset.Unit * cap end
    end
    if offset.Magnitude < 0.05 then return basePos end
    return basePos + offset
end
S.rrIsVec = rrIsVec
end

function __VH.rrEquipped()
    local store = __VH.rrStore()
    if not store then return nil end
    local okInv, inv = pcall(store.Get, "Inventory")
    if not (okInv and type(inv) == "table") then return nil end
    local okSlot, slot = pcall(store.Get, "EquippedSlot")
    if not okSlot or (type(slot) ~= "string" and type(slot) ~= "number") then
        slot = inv.Equipped
    end
    if type(slot) == "number" then slot = tostring(slot) end
    if type(slot) ~= "string" or slot == "" then return nil end
    local pockets = inv.Pockets
    local pocket = type(pockets) == "table" and pockets[slot] or nil
    if not (type(pocket) == "table" and pocket.Kind == "Weapon") then return nil end
    local def = __VH.rrWeaponsGet(pocket.Id)
    if not def then return nil end
    local stats = nil
    local statsMod = __VH.rrWeaponStats()
    if statsMod then
        local okS, s = pcall(statsMod.Compute, pocket.Id, pocket.Attachments or {}, pocket.Level or 0)
        if okS and type(s) == "table" then stats = s end
    end
    return pocket, slot, def, stats
end

function __VH.rrIsReloading(store, now)
    if not store then return false end
    local ok, reloading = pcall(store.Get, "Reloading")
    if ok and type(reloading) == "table" then
        local untilT = tonumber(reloading.Until) or 0
        if untilT > now then return true end
    end
    return false
end

function __VH.rrOriginFor(char)
    local head = char and char:FindFirstChild("Head")
    if not head then return nil end
    return head.Position + Vector3.new(0, -0.1, 0)
end

function __VH.rrRaycastParams()
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.IgnoreWater = true
    local ignore = {}
    local char = LP.Character
    if char then table.insert(ignore, char) end
    for _, name in ipairs({ "Effects", "Loot", "Zones" }) do
        local obj = Workspace:FindFirstChild(name)
        if obj then table.insert(ignore, obj) end
    end
    params.FilterDescendantsInstances = ignore
    return params
end

function __VH.rrBuildHits(origin, def, stats, targetChar, aimPos, wallbang, aimPart)
    local pellets = tonumber(def.Pellets) or 1
    if stats and type(stats.Weapon) == "table" and stats.Weapon.Pellets then
        pellets = tonumber(stats.Weapon.Pellets) or pellets
    end
    pellets = math.floor(pellets)
    if pellets < 1 then pellets = 1 end
    local range = (stats and tonumber(stats.Range)) or tonumber(def.Range) or 300
    local dirToAim = aimPos - origin
    if dirToAim.Magnitude < 0.001 then dirToAim = Vector3.new(0, 0, -1) end
    dirToAim = dirToAim.Unit
    local params = __VH.rrRaycastParams()
    local right = dirToAim:Cross(Vector3.new(0, 1, 0))
    if right.Magnitude < 0.01 then right = Vector3.new(1, 0, 0) end
    right = right.Unit
    local up = right:Cross(dirToAim).Unit
    local hits = {}
    for i = 1, pellets do
        local dir = dirToAim
        if pellets > 1 and i > 1 then
            -- keep pellet spread tight around the aim point so every pellet connects
            local ang = ((i - 1) / pellets) * math.pi * 2
            dir = (dirToAim + right * (math.cos(ang) * 0.012) + up * (math.sin(ang) * 0.012)).Unit
        end
        local hitInst, hitPos = nil, origin + dir * range
        local okRay, hit = pcall(function() return Workspace:Raycast(origin, dir * (range + 20), params) end)
        if okRay and hit then
            hitInst = hit.Instance
            hitPos = hit.Position
        end
        -- Wallbangs are never faked: the server re-raycasts this direction, so
        -- a fabricated target hit through cover is rejected. Report the real
        -- cover hit and let the caller refuse the shot without spending ammo.
        hits[i] = { Direction = dir, Position = hitPos, Hit = hitInst }
    end
    return hits
end

-- True when at least one pellet actually lands on the target character from a
-- real raycast. A wall/cover hit must never consume a round from the magazine.
function __VH.rrHitsTouchTarget(hits, targetChar)
    if type(hits) ~= "table" or not targetChar then return false end
    for i = 1, #hits do
        local hit = hits[i]
        local inst = hit and hit.Hit
        if inst then
            if inst == targetChar then return true end
            local ok, desc = pcall(function() return inst:IsDescendantOf(targetChar) end)
            if ok and desc then return true end
        end
    end
    return false
end

-- Equip another loaded weapon instead of waiting out the server reload timer.
-- Only fires the game's own Equip remote; the server stays authoritative.
function __VH.rrSwitchOnEmpty(pocket, slot)
    if not C.autoSwitch then return false end
    local store = __VH.rrStore()
    if not store then return false end
    local inv = nil
    local okInv, invRes = pcall(store.Get, "Inventory")
    if okInv then inv = invRes end
    if not (type(inv) == "table" and type(inv.Pockets) == "table") then return false end
    local bestSlot, bestMag = nil, 0
    for k, p in pairs(inv.Pockets) do
        if tostring(k) ~= tostring(slot) and type(p) == "table" and p.Kind == "Weapon" then
            local def = __VH.rrWeaponsGet(p.Id)
            if def and not def.Melee then
                local mag = tonumber(p.Mag) or 0
                if mag > bestMag then
                    bestMag = mag
                    bestSlot = tostring(k)
                end
            end
        end
    end
    if not bestSlot then return false end
    local now = os.clock()
    if now < (S.rrSwitchBusyUntil or 0) then return false end
    if __VH.acStealth() and not __VH.acBucketAllow("Equip", 0.45, 1, now) then return false end
    local equipRemote = __VH.rrRemote("Equip")
    if not equipRemote then return false end
    local okEq = pcall(function() equipRemote:FireServer(bestSlot) end)
    if not okEq then return false end
    S.rrSwitchBusyUntil = now + 0.45
    S.lastAutoSwitch = now
    return true
end
S.rrSwitchOnEmpty = __VH.rrSwitchOnEmpty

function __VH.rrWeaponMaxMag(pocket, def, stats)
    local candidates = {
        pocket and pocket.MagSize, pocket and pocket.MaxMag, pocket and pocket.Magazine, pocket and pocket.MaxAmmo,
        stats and stats.MagSize, stats and stats.Magazine, stats and stats.Mag, stats and stats.ClipSize,
        def and def.MagSize, def and def.Magazine, def and def.Mag, def and def.ClipSize, def and def.Ammo,
    }
    for _, v in ipairs(candidates) do
        local n = tonumber(v)
        if n and n > 0 and n <= 1000 then return n end
    end
    return nil
end

function __VH.rrRequestReload()
    local store = __VH.rrStore()
    if not store then return false end
    local pocket, slot, def, stats = __VH.rrEquipped()
    if not (pocket and slot and def) or def.Melee then return false end
    local now = os.clock()
    -- Stealth Guard: the anti-cheat flags per-frame Reload bursts (impossible
    -- cadence + mag staged locally). Walk the normal, human-paced reload path.
    local insta = (C.instaReload ~= false) and not __VH.acStealth()
    local mag = tonumber(pocket.Mag) or 0
    local bursting = insta and S.instaReloadBurstUntil and now < S.instaReloadBurstUntil
    if mag > 0 and not bursting then
        S.instaReloadBurstUntil = nil
        return false
    end
    if insta then
        -- 0.1 ms cadence: send Reload every frame, clear the local staging
        -- lock, and stage the magazine full so nothing client-side waits on a
        -- long server ReloadTime. Reload takes priority over Auto Switch so an
        -- empty mag actually reloads; switch only catches a failed remote.
        if now - (S.lastInstaReloadAt or -1e9) >= INSTA_RELOAD_INTERVAL then
            local reloadRemote = __VH.rrRemote("Reload")
            if reloadRemote then
                local ok = pcall(function() reloadRemote:FireServer(slot) end)
                if ok then
                    pcall(function()
                        if type(store.Set) == "function" then store.Set("Reloading", nil) end
                    end)
                    local maxMag = __VH.rrWeaponMaxMag(pocket, def, stats)
                    if maxMag then
                        pcall(function() pocket.Mag = maxMag end)
                    end
                    S.lastInstaReloadAt = now
                    S.instaReloadBurstUntil = now + INSTA_RELOAD_BURST
                    S.rrReloadBusyUntil = now + INSTA_RELOAD_INTERVAL
                    S.lastReloadRequest = now
                    S.instaReloadCount = (tonumber(S.instaReloadCount) or 0) + 1
                    return true
                end
            end
        end
    end
    -- Empty mag: swap to another loaded weapon when Auto Switch is on (insta
    -- reload already had first refusal above).
    if __VH.rrSwitchOnEmpty(pocket, slot) then return true end
    if (tonumber(pocket.Reserve) or 0) <= 0 then return false end
    if __VH.rrIsReloading(store, now) then return false end
    if now < (S.rrReloadBusyUntil or 0) then return false end
    if __VH.acStealth() and not __VH.acBucketAllow("Reload", 0.35, 1, now) then return false end
    local reloadRemote = __VH.rrRemote("Reload")
    if not reloadRemote then return false end
    local ok = pcall(function() reloadRemote:FireServer(slot) end)
    if not ok then return false end
    local reloadTime = (stats and tonumber(stats.ReloadTime)) or tonumber(def.ReloadTime) or 2
    if __VH.acStealth() then reloadTime = reloadTime + __VH.acJitter(0, 0.15) end
    S.rrReloadBusyUntil = now + math.max(reloadTime, 0.5)
    S.lastReloadRequest = now
    return true
end

-- Rage ammo guard + smart rapid fire. Per-target trackers:
--   S.rageShots[plr]  = { count, at, char }   pending shots in flight
--   S.rageDamage[plr] = { dealt, at, char }   confirmed HitConfirm damage
--   S.rageDone[plr]   = { char, at }          150 damage / dead / down / killfeed
local RAGE_CONFIRM_WINDOW = 0.65
local RAGE_KILL_DAMAGE = 150
S.RAGE_CONFIRM_WINDOW = RAGE_CONFIRM_WINDOW
S.RAGE_KILL_DAMAGE = RAGE_KILL_DAMAGE

local rrRagePlayerFromPayload
rrRagePlayerFromPayload = function(victim)
    if victim == nil then return nil end
    local okType, isInst = pcall(function() return typeof(victim) == "Instance" end)
    if okType and isInst then
        if victim:IsA("Player") then return victim end
        return Players:GetPlayerFromCharacter(victim)
    end
    return Players:FindFirstChild(tostring(victim))
end

function __VH.rrRageClear(plr)
    if not plr then return end
    if S.rageShots then S.rageShots[plr] = nil end
    if S.rageDamage then S.rageDamage[plr] = nil end
end

function __VH.rrRageMarkDone(plr, char, reason)
    if not plr then return end
    S.rageDone = S.rageDone or {}
    S.rageDone[plr] = { char = char or (plr.Character), at = tick(), reason = reason or "done" }
    __VH.rrRageClear(plr)
end
S.rageMarkDone = __VH.rrRageMarkDone

function S.rageNoteHit(payload)
    if type(payload) ~= "table" then return end
    local plr = rrRagePlayerFromPayload(payload.Victim)
    if not plr then return end
    local now = tick()
    local char = plr.Character
    local amt = tonumber(payload.Amount) or 0
    S.rageShots = S.rageShots or {}
    S.rageDamage = S.rageDamage or {}
    local tr = S.rageShots[plr]
    if tr then
        if char and tr.char and tr.char ~= char then
            tr = nil
            S.rageShots[plr] = nil
        else
            tr.count = math.max(0, (tonumber(tr.count) or 0) - 1)
            if tr.count <= 0 then S.rageShots[plr] = nil end
        end
    end
    local dr = S.rageDamage[plr]
    if not dr or (char and dr.char and dr.char ~= char) then
        dr = { dealt = 0, at = now, char = char }
        S.rageDamage[plr] = dr
    end
    dr.dealt = (tonumber(dr.dealt) or 0) + math.max(amt, 0)
    dr.at = now
    -- hit log: victim name, damage dealt, hitchance of the connecting shot
    local chance = nil
    local sc = S.shotChance and S.shotChance[plr]
    if sc and (not sc.char or not char or sc.char == char) and (now - (tonumber(sc.at) or 0)) < 2 then
        chance = sc.chance
    end
    if not chance and char and S.rrComputeHitChance then
        local part = char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
        if part then
            local okC, c = pcall(S.rrComputeHitChance, char, part, nil, nil)
            if okC then chance = c end
        end
    end
    if amt > 0 or payload.Result == "Down" then
        if __VH.logHit then pcall(__VH.logHit, plr, amt, chance or 100) end
    end
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if payload.Result == "Down" or (hum and hum.Health <= 0) or dr.dealt >= RAGE_KILL_DAMAGE then
        __VH.rrRageMarkDone(plr, char, payload.Result == "Down" and "down" or "damage")
    end
end

function S.rageNoteKill(payload)
    if type(payload) ~= "table" then return end
    local plr = rrRagePlayerFromPayload(payload.Victim)
    if plr then __VH.rrRageMarkDone(plr, plr.Character, "killfeed") end
end

-- True when the target must not be shot any more: dead humanoid, 150
-- confirmed damage, marked down/killfeed. A new character clears the mark.
function __VH.rrRageIsDone(plr, char)
    if not plr then return false end
    char = char or plr.Character
    if not char then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return true end
    local now = tick()
    local done = S.rageDone and S.rageDone[plr]
    if done then
        if done.char ~= char then
            S.rageDone[plr] = nil
        elseif now - (tonumber(done.at) or 0) > 8 then
            S.rageDone[plr] = nil
        else
            return true
        end
    end
    local dr = S.rageDamage and S.rageDamage[plr]
    if dr then
        if dr.char and dr.char ~= char then
            S.rageDamage[plr] = nil
        elseif (tonumber(dr.dealt) or 0) >= RAGE_KILL_DAMAGE then
            return true
        end
    end
    return false
end
S.rageIsDone = __VH.rrRageIsDone

-- Hitchance estimate (0-99%) used by both the hit log and the miss log.
-- Based on target speed, ping, range, and a direct line-of-sight raycast.
function __VH.rrComputeHitChance(targetChar, part, origin, aimPos)
    if not (targetChar and part) then return 0 end
    local plr = Players:GetPlayerFromCharacter(targetChar)
    local root = targetChar:FindFirstChild("HumanoidRootPart") or targetChar:FindFirstChild("Torso") or part
    local hum = targetChar:FindFirstChildOfClass("Humanoid")
    if not (hum and hum.Health > 0) then return 0 end
    local chance = 100
    local speed = 0
    local okV, v = pcall(function() return root.AssemblyLinearVelocity end)
    if okV and v then speed = Vector3.new(v.X, 0, v.Z).Magnitude end
    local st = S.resolverState and S.resolverState[part]
    if st and st.vel then
        local sv = st.vel.Magnitude
        if sv > speed then speed = sv end
    end
    chance = chance - __VH.clamp((speed or 0) * 0.4, 0, 35)
    local ping = __VH.rrPingMs()
    if ping > 50 then chance = chance - __VH.clamp((ping - 50) * 0.18, 0, 25) end
    if origin and part.Position then
        local dist = (part.Position - origin).Magnitude
        if dist > 80 then chance = chance - __VH.clamp((dist - 80) / 25, 0, 20) end
        local okLos, los = pcall(function()
            local params = __VH.rrRaycastParams()
            local dir = part.Position - origin
            if dir.Magnitude < 0.05 then return true end
            local hit = Workspace:Raycast(origin, dir.Unit * (dir.Magnitude + 1), params)
            if not hit then return true end
            local inst = hit.Instance
            if inst == part then return true end
            local okD, d = pcall(function() return inst:IsDescendantOf(targetChar) end)
            if okD and d == true then return true end
            if plr then
                local okP, hp = pcall(function() return Players:GetPlayerFromCharacter(inst:FindFirstAncestorOfClass("Model")) end)
                if okP and hp == plr then return true end
            end
            return false
        end)
        if not (okLos and los) then chance = 8 end
    end
    return __VH.clamp(math.floor(chance + 0.5), 5, 99)
end
S.rrComputeHitChance = __VH.rrComputeHitChance

function __VH.rrNoteMiss(plr, reason, char, chanceOverride, atTime)
    if not plr then return nil end
    reason = tostring(reason or "missed")
    local now = tick()
    if reason == "target was civilian" then
        if now - (S.lastCivilianMissLog or 0) < 1.2 then return nil end
        S.lastCivilianMissLog = now
    end
    local chance = tonumber(chanceOverride)
    if chance == nil then
        char = char or plr.Character
        local part = char and (__VH.getAimPoint(char) or char:FindFirstChild("Head"))
        local _, _, lroot = __VH.getChar()
        if part and lroot then
            chance = __VH.rrComputeHitChance(char, part, lroot.Position + Vector3.new(0, 1.5, 0), part.Position)
        else
            chance = 0
        end
    end
    if atTime then
        -- allow delayed shot-miss logs to bypass dedupe timestamp confusion
        S.logDedup = S.logDedup or {}
    end
    return __VH.logMiss(plr, reason, chance)
end
S.rrNoteMiss = __VH.rrNoteMiss

-- Flush shot-miss feedback: a fired round with no HitConfirm inside the
-- confirm window is a real miss (server rejected it / target moved / desync).
function S.flushShotLog(now)
    now = now or tick()
    local window = RAGE_CONFIRM_WINDOW + 0.35
    S.rageShots = S.rageShots or {}
    for plr, tr in pairs(S.rageShots) do
        if now - (tonumber(tr.at) or 0) > window then
            S.rageShots[plr] = nil
            local cnt = tonumber(tr.count) or 0
            if cnt > 0 and plr.Parent then
                local chance = tr.chance
                local sc = S.shotChance and S.shotChance[plr]
                if sc then
                    if chance == nil then chance = sc.chance end
                    S.shotChance[plr] = nil
                end
                local reason = cnt > 1 and (tostring(cnt) .. " shots missed (no HitConfirm)") or "shot missed (no HitConfirm)"
                if tr.blocked then reason = "shot blocked by cover" end
                __VH.rrNoteMiss(plr, reason, tr.char, chance)
            end
        end
    end
    -- stale shotChance records with no tracker left
    if S.shotChance then
        for plr, rec in pairs(S.shotChance) do
            if now - (tonumber(rec.at) or 0) > 3 then S.shotChance[plr] = nil end
        end
    end
end

function __VH.rrFireAt(targetChar, aimPos, opts)
    opts = opts or {}
    local store = __VH.rrStore()
    local pocket, slot, def, stats = __VH.rrEquipped()
    if not (store and pocket and slot and def) then return false, "no_weapon" end
    if def.Melee then return false, "melee" end
    local now = os.clock()
    local interval = (stats and tonumber(stats.FireInterval)) or (60 / math.max(tonumber(def.RPM) or 600, 1))
    interval = math.max(tonumber(interval) or 0.1, 0.045)
    local stealth = __VH.acStealth()
    if C.rapidFire or opts.rapid then interval = 0.03 end
    if stealth then
        -- Stealth Guard: never out-run the weapon's real fire interval and
        -- never machine-gun remotes. Add human-looking jitter to each shot.
        local realInt = (stats and tonumber(stats.FireInterval)) or (60 / math.max(tonumber(def.RPM) or 600, 1))
        local floorInt = C.stealthFireCap and math.max(tonumber(realInt) or 0.1, 0.075) or 0.05
        interval = math.max(interval, floorInt)
        interval = math.max(__VH.acJitter(interval, C.stealthJitter or 0.04), 0.045)
        if not __VH.acBucketAllow("Fire", 0.06, 2, now) then return false, "rate" end
    end
    if now - (S.rrLastFire or -1e9) < interval then return false, "rate" end
    if stealth then
        if __VH.rrIsReloading(store, now) then return false, "reloading" end
    elseif C.instaReload ~= false then
        if now < (S.rrReloadBusyUntil or 0) then return false, "reloading" end
    elseif __VH.rrIsReloading(store, now) then
        return false, "reloading"
    end
    local mag = tonumber(pocket.Mag) or 0
    if mag <= 0 then
        if C.autoReload then __VH.rrRequestReload() end
        return false, "empty"
    end
    if not (targetChar and aimPos) then return false, "no_target" end
    local targetPlr = Players:GetPlayerFromCharacter(targetChar)
    if targetPlr and S.isBlacklisted(targetPlr) then return false, "blacklisted" end
    if targetChar:FindFirstChildOfClass("ForceField") then return false, "protected" end
    local targetHum = targetChar:FindFirstChildOfClass("Humanoid")
    if not targetHum or targetHum.Health <= 0 then return false, "dead" end
    local smartRapid = (C.smartRapidFire ~= false) and (opts.smart == true or C.rapidFire or C.autoKill)
    if targetPlr and smartRapid and __VH.rrRageIsDone(targetPlr, targetChar) then return false, "done" end
    local char = LP.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local range = (stats and tonumber(stats.Range)) or tonumber(def.Range) or 300
    if root then
        local dist = (aimPos - root.Position).Magnitude
        if dist > range + 2 then return false, "range" end
    end
    local guardOn = C.ammoGuard or smartRapid
    if guardOn and targetPlr then
        S.rageShots = S.rageShots or {}
        S.rageDamage = S.rageDamage or {}
        local tracker = S.rageShots[targetPlr]
        if tracker and ((now - (tonumber(tracker.at) or 0)) > RAGE_CONFIRM_WINDOW or (tracker.char and tracker.char ~= targetChar)) then
            if (tonumber(tracker.count) or 0) > 0 and targetPlr.Parent then
                local prevChance = tracker.chance or (S.shotChance and S.shotChance[targetPlr] and S.shotChance[targetPlr].chance)
                __VH.rrNoteMiss(targetPlr, (tonumber(tracker.count) or 0) > 1 and "shots missed (no HitConfirm)" or "shot missed (no HitConfirm)", tracker.char, prevChance)
            end
            tracker = nil
            S.rageShots[targetPlr] = nil
            if S.shotChance then S.shotChance[targetPlr] = nil end
        end
        local dr = S.rageDamage[targetPlr]
        local dealt = 0
        if dr and dr.char == targetChar then dealt = tonumber(dr.dealt) or 0 end
        local armor = 0
        local okArmor, armVal = pcall(function() return S.getPlayerArmor(targetPlr, targetChar) end)
        if okArmor then armor = tonumber(armVal) or 0 end
        local dmg = math.max(tonumber(def.Damage) or 25, 1) * math.max(tonumber(def.Pellets) or 1, 1)
        local remaining = math.max(0, ((tonumber(targetHum.Health) or 100) + armor) - dealt)
        if remaining <= 0 then return false, "done" end
        local needed = math.max(1, math.ceil(remaining / dmg))
        if tracker and (tonumber(tracker.count) or 0) >= needed then return false, "pending" end
    end
    local origin = __VH.rrOriginFor(char)
    if not origin then return false, "no_origin" end
    local fireRemote = __VH.rrRemote("Fire")
    if not fireRemote then return false, "no_remote" end
    -- Never through cover: wallbang overrides were removed because the server
    -- re-raycasts the submitted direction and rejects fabricated target hits.
    local hits = __VH.rrBuildHits(origin, def, stats, targetChar, aimPos, false, opts.aimPart)
    S.stripBlacklistedHits(origin, hits)
    if not __VH.rrHitsTouchTarget(hits, targetChar) then
        if targetPlr then
            local chance = __VH.rrComputeHitChance(targetChar, opts.aimPart or targetChar:FindFirstChild("Head"), origin, aimPos)
            __VH.rrNoteMiss(targetPlr, "shot blocked by cover (no wallbang)", targetChar, chance)
        end
        return false, "blocked"
    end
    local fireChance = __VH.rrComputeHitChance(targetChar, opts.aimPart or targetChar:FindFirstChild("Head"), origin, aimPos)
    S.rrOwnFire = true
    local okFire = pcall(function()
        fireRemote:FireServer(slot, origin, hits, { Sliding = false, Airborne = false })
    end)
    S.rrOwnFire = false
    if not okFire then return false, "fire_error" end
    S.rrLastFire = now
    if S.emoteStop then S.emoteStop(true) end
    pcall(function() pocket.Mag = math.max(0, mag - 1) end)
    if targetPlr then
        S.rageShots = S.rageShots or {}
        local tr = S.rageShots[targetPlr]
        if not tr or (tr.char and tr.char ~= targetChar) then
            tr = { count = 0, at = now, char = targetChar }
            S.rageShots[targetPlr] = tr
        end
        tr.count = (tonumber(tr.count) or 0) + 1
        tr.at = now
        tr.chance = fireChance
        S.shotChance = S.shotChance or {}
        S.shotChance[targetPlr] = { chance = fireChance, at = now, char = targetChar }
    end
    if (tonumber(pocket.Mag) or 0) <= 0 and C.autoReload then
        __VH.rrRequestReload()
    end
    return true, "fired"
end

function __VH.autoReloadStep()
    if not C.autoReload then return end
    if C.instaReload ~= false then
        -- every RenderStepped frame hits the 0.1 ms insta path (burst-gated)
        __VH.rrRequestReload()
        return
    end
    local now = os.clock()
    if now - (S.lastAutoReloadTick or 0) < 0.12 then return end
    S.lastAutoReloadTick = now
    if now < (S.rrReloadBusyUntil or 0) then return end
    __VH.rrRequestReload()
end

S.rrFireAt = __VH.rrFireAt
S.rrRequestReload = __VH.rrRequestReload
S.autoReloadStep = __VH.autoReloadStep
S.getPlayerWeaponInfo = __VH.getPlayerWeaponInfo
S.shotsFor = __VH.shotsFor
S.weaponInfoFromId = __VH.weaponInfoFromId

-- ============================================================
-- RAYCASTS, VEHICLE HELPERS
-- ============================================================
function __VH.rayParams(ignore)
    local p = RaycastParams.new()
    p.FilterType = Enum.RaycastFilterType.Exclude
    p.FilterDescendantsInstances = ignore or {}
    p.IgnoreWater = false
    return p
end

function __VH.groundHit(pos, ignore, up, down)
    local params = __VH.rayParams(ignore)
    return Workspace:Raycast(pos + Vector3.new(0, up or 30, 0), Vector3.new(0, -(down or 90), 0), params)
end

function __VH.hasLineOfSight(fromPos, toPos, ignore)
    local params = __VH.rayParams(ignore)
    local dir = toPos - fromPos
    if dir.Magnitude < 0.1 then return true end
    local hit = Workspace:Raycast(fromPos, dir, params)
    return hit == nil
end

function __VH.vehicleFromSeat(seat)
    if not (seat and seat:IsA("BasePart")) then return nil end
    local model = seat:FindFirstAncestorOfClass("Model")
    if model then return model end
    if seat.Parent and seat.Parent:IsA("Model") then return seat.Parent end
    return nil
end

function __VH.getSeatedVehicle()
    local char, hum = __VH.getChar()
    if not (char and hum) then return nil end
    local seat = hum.SeatPart
    if not (seat and seat:IsA("BasePart")) then return nil end
    if not (seat:IsA("VehicleSeat") or seat:IsA("Seat")) then return nil end
    local vehicle = __VH.vehicleFromSeat(seat)
    if not vehicle then return nil end
    return vehicle, seat, char, hum
end

-- ============================================================
-- TARGET SELECTION / AIMBOT / TRIGGER BOT
-- ============================================================
function __VH.attrIsGreenZone(obj)
    if not obj then return false end
    local ok, z = pcall(function() return obj:GetAttribute("Zone") end)
    if ok and z == "Green" then return true end
    local okF, zf = pcall(function() return obj.Zone end)
    return okF and zf == "Green"
end

-- Safezone guard is always on and has no toggle: anyone in a Green zone is
-- never returned by validTarget, so aimbot, trigger bot, auto kill and ESP
-- all leave safezoned players alone.
function __VH.isSafezonePlayer(plr, char)
    if __VH.attrIsGreenZone(plr) then return true end
    if char == nil then
        local okC, c = pcall(function() return plr and plr.Character end)
        if okC and c then char = c end
    end
    return __VH.attrIsGreenZone(char)
end
S.isSafezonePlayer = __VH.isSafezonePlayer

function __VH.validTarget(plr, ignoreSafezone)
    if plr == LP then return false end
    local char = plr.Character
    if not char then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")
    local head = char:FindFirstChild("Head")
    if not (hum and root and head and hum.Health > 0) then return false end
    if not ignoreSafezone and __VH.isSafezonePlayer(plr, char) then return false end
    if C.teamCheck and plr.Team and LP.Team and plr.Team == LP.Team then return false end
    return true, char, hum, root, head
end

function __VH.skipCivilian(plr)
    if C.ignoreCivilians and __VH.getPlayerRole(plr) == "Civilian" then
        -- Learn from the miss: this player is Civilian for the session (until
        -- FireFx proves otherwise) so target selection never picks them again,
        -- and log the miss with the reason + hitchance.
        if plr and S.roleLearned then
            local prev = S.roleLearned[plr]
            if not (prev and prev.role == "Civilian") then
                S.roleLearned[plr] = { role = "Civilian", at = tick(), src = "miss-log" }
                S.roleCache[plr] = nil
            end
        end
        if S.rrNoteMiss then pcall(S.rrNoteMiss, plr, "target was civilian", plr and plr.Character, nil) end
        return true
    end
    return false
end
S.skipCivilian = __VH.skipCivilian

-- One gun gate for aimbot, trigger bot, auto kill and the silent hook: no
-- weapon in hand means no targeting and no fire requests.
function __VH.rrGunReady()
    local pocket, slot, def, stats = __VH.rrEquipped()
    if pocket and slot and def and not def.Melee then
        return true, pocket, slot, def, stats
    end
    return false, nil, nil, nil, nil
end
S.rrGunReady = __VH.rrGunReady

-- ============================================================
-- CUSTOM CHARACTERS + GUN COLOR (local-only cosmetics)
-- ============================================================
-- Both systems are client-side visuals. The custom character is rendered in a
-- hidden ViewportFrame overlay under the same protected parent as the menu:
-- the rig is drawn at the HumanoidRootPart position by a viewport camera that
-- copies the active camera, so nothing is added to Workspace and no character
-- part property is ever written. Gun color recolors only local weapon parts
-- (held Tool, camera viewmodel, near-player weapon model). Nothing here
-- writes network state, so hitboxes, damage and server ammo stay untouched.
local CUSTOM_CHARACTERS = {
    "None",
    "Tung Tung Tung Sahur",
    "Neon Runner",
    "Golden Pharaoh",
    "Frost Warden",
    "Crimson Oni",
}
S.customCharacters = CUSTOM_CHARACTERS

local CUSTOM_MODEL_NAME = "Rig"
local CUSTOM_MODEL_SCALE = 1.3
local CUSTOM_FEET_Y = -2.5
local CUSTOM_OVERLAY_ORDER = 2147483640

function __VH.ccDestroyLayer()
    if S.customCharacterGui then
        pcall(function() S.customCharacterGui:Destroy() end)
    end
    S.customCharacterGui = nil
    S.customCharacterViewport = nil
    S.customCharacterCamera = nil
    S.customCharacterWorld = nil
end

function __VH.ccEnsureLayer()
    local g = S.customCharacterGui
    if g and g.Parent and S.customCharacterViewport and S.customCharacterViewport.Parent
        and S.customCharacterCamera and S.customCharacterWorld then
        return true
    end
    __VH.ccDestroyLayer()
    local ok, built = pcall(function()
        local gui = Instance.new("ScreenGui")
        gui.Name = "Overlay"
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = CUSTOM_OVERLAY_ORDER
        gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

        local view = Instance.new("ViewportFrame")
        view.Name = "View"
        view.Size = UDim2.new(1, 0, 1, 0)
        view.Position = UDim2.new(0, 0, 0, 0)
        view.BackgroundTransparency = 1
        view.BorderSizePixel = 0
        view.Visible = false
        view.Ambient = Color3.fromRGB(190, 190, 190)
        view.LightColor = Color3.fromRGB(250, 250, 250)
        view.LightDirection = Vector3.new(-1, -2, -1)
        view.Parent = gui

        local cam = Instance.new("Camera")
        cam.Name = "ViewCamera"
        cam.CFrame = CFrame.new(0, 20, 20)
        cam.FieldOfView = 70
        cam.Parent = view

        local world = Instance.new("WorldModel")
        world.Name = "Stage"
        world.Parent = view
        view.CurrentCamera = cam

        __VH.protect(gui)
        S.customCharacterGui = gui
        S.customCharacterViewport = view
        S.customCharacterCamera = cam
        S.customCharacterWorld = world
        return gui.Parent ~= nil
    end)
    if not ok or not built then
        __VH.ccDestroyLayer()
        return false
    end
    return true
end

function __VH.ccPart(model, name, size, cf, color, material, shape, transparency)
    local p = Instance.new("Part")
    p.Name = "Part"
    p.Size = size
    p.CFrame = cf
    p.Color = color
    p.Material = material or Enum.Material.SmoothPlastic
    p.Anchored = true
    p.CanCollide = false
    p.CanTouch = false
    p.CanQuery = false
    p.Massless = true
    p.TopSurface = Enum.SurfaceType.Smooth
    p.BottomSurface = Enum.SurfaceType.Smooth
    if shape then p.Shape = shape end
    if transparency then p.Transparency = transparency end
    p.Parent = model
    return p
end

function __VH.ccLimb(model, rootCF, name, fromPos, toPos, diameter, color, material)
    local delta = toPos - fromPos
    local length = math.max(delta.Magnitude, 0.05)
    local mid = fromPos + delta * 0.5
    local cf = CFrame.lookAt(mid, toPos) * CFrame.Angles(0, math.rad(90), 0)
    return __VH.ccPart(model, name, Vector3.new(length, diameter, diameter), cf, color, material, Enum.PartType.Cylinder)
end

function __VH.ccBuildSahur(model, rootCF)
    local wood = Color3.fromRGB(126, 78, 40)
    local woodDark = Color3.fromRGB(74, 42, 20)
    local woodLight = Color3.fromRGB(198, 152, 92)
    local skin = Color3.fromRGB(224, 174, 114)
    local white = Color3.fromRGB(244, 242, 232)
    local ink = Color3.fromRGB(22, 18, 16)
    local woodMat = Enum.Material.Wood
    local anchor = __VH.ccPart(model, "Root", Vector3.new(0.2, 0.2, 0.2), rootCF, wood, Enum.Material.SmoothPlastic, nil, 1)
    model.PrimaryPart = anchor
    -- kentongan log body standing upright (cylinder X axis rotated to Y)
    __VH.ccPart(model, "Body", Vector3.new(3.7, 1.9, 1.9), rootCF * CFrame.new(0, 0.15, 0) * CFrame.Angles(0, 0, math.rad(90)), wood, woodMat, Enum.PartType.Cylinder)
    __VH.ccPart(model, "RingTop", Vector3.new(0.16, 2.0, 2.0), rootCF * CFrame.new(0, 1.92, 0) * CFrame.Angles(0, 0, math.rad(90)), woodDark, woodMat, Enum.PartType.Cylinder)
    __VH.ccPart(model, "RingMid", Vector3.new(0.1, 1.94, 1.94), rootCF * CFrame.new(0, 1.52, 0) * CFrame.Angles(0, 0, math.rad(90)), woodDark, woodMat, Enum.PartType.Cylinder)
    __VH.ccPart(model, "RingBottom", Vector3.new(0.16, 2.0, 2.0), rootCF * CFrame.new(0, -1.62, 0) * CFrame.Angles(0, 0, math.rad(90)), woodDark, woodMat, Enum.PartType.Cylinder)
    -- big cartoon eyes, brows, nose, wide grin and teeth on the front (-Z)
    for _, side in ipairs({ -1, 1 }) do
        __VH.ccPart(model, "EyeWhite", Vector3.new(0.16, 0.62, 0.62), rootCF * CFrame.new(side * 0.44, 0.72, -0.86) * CFrame.Angles(0, math.rad(90), 0), white, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
        __VH.ccPart(model, "Pupil", Vector3.new(0.1, 0.26, 0.26), rootCF * CFrame.new(side * 0.37, 0.68, -0.97) * CFrame.Angles(0, math.rad(90), 0), ink, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
        __VH.ccPart(model, "EyeGlint", Vector3.new(0.06, 0.09, 0.09), rootCF * CFrame.new(side * 0.34, 0.76, -1.02) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(255, 255, 255), Enum.Material.Neon, Enum.PartType.Cylinder)
        local browRot = side < 0 and math.rad(-16) or math.rad(16)
        __VH.ccPart(model, "Brow", Vector3.new(0.66, 0.13, 0.14), rootCF * CFrame.new(side * 0.45, 1.12, -0.86) * CFrame.Angles(0, 0, browRot), woodDark, woodMat)
    end
    __VH.ccPart(model, "Nose", Vector3.new(0.2, 0.24, 0.22), rootCF * CFrame.new(0, 0.36, -0.96), woodDark, woodMat)
    __VH.ccPart(model, "Mouth", Vector3.new(0.86, 0.32, 0.12), rootCF * CFrame.new(0, -0.02, -0.9), ink, Enum.Material.SmoothPlastic)
    __VH.ccPart(model, "MouthL", Vector3.new(0.3, 0.2, 0.12), rootCF * CFrame.new(-0.48, 0.08, -0.86) * CFrame.Angles(0, 0, math.rad(-28)), ink, Enum.Material.SmoothPlastic)
    __VH.ccPart(model, "MouthR", Vector3.new(0.3, 0.2, 0.12), rootCF * CFrame.new(0.48, 0.08, -0.86) * CFrame.Angles(0, 0, math.rad(28)), ink, Enum.Material.SmoothPlastic)
    __VH.ccPart(model, "Teeth", Vector3.new(0.68, 0.09, 0.06), rootCF * CFrame.new(0, 0.07, -0.97), white, Enum.Material.SmoothPlastic)
    __VH.ccPart(model, "ToothGapL", Vector3.new(0.05, 0.11, 0.07), rootCF * CFrame.new(-0.18, 0.07, -0.985), ink, Enum.Material.SmoothPlastic)
    __VH.ccPart(model, "ToothGapR", Vector3.new(0.05, 0.11, 0.07), rootCF * CFrame.new(0.18, 0.07, -0.985), ink, Enum.Material.SmoothPlastic)
    -- short legs and big bare feet with toes
    for _, side in ipairs({ -1, 1 }) do
        __VH.ccPart(model, "Leg", Vector3.new(0.62, 0.36, 0.36), rootCF * CFrame.new(side * 0.52, -1.86, 0) * CFrame.Angles(0, 0, math.rad(90)), woodDark, woodMat, Enum.PartType.Cylinder)
        __VH.ccPart(model, "Foot", Vector3.new(0.66, 0.42, 1.22), rootCF * CFrame.new(side * 0.56, -2.22, -0.42), skin, Enum.Material.SmoothPlastic)
        for ti = -1, 1 do
            __VH.ccPart(model, "Toe", Vector3.new(0.24, 0.24, 0.24), rootCF * CFrame.new(side * 0.56 + ti * 0.22, -2.28, -1.06 - (ti == 0 and 0.08 or 0)), skin, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
        end
    end
    -- left arm resting down
    local shoulderL = (rootCF * CFrame.new(-0.92, 0.95, 0.0)).Position
    local handL = (rootCF * CFrame.new(-1.5, -0.45, -0.32)).Position
    __VH.ccLimb(model, rootCF, "ArmL", shoulderL, handL, 0.36, wood, woodMat)
    -- right arm reaches to the bat grip
    local handOffset = CFrame.new(1.38, 1.02, -0.34) * CFrame.Angles(0, 0, math.rad(24))
    local handPos = (rootCF * handOffset).Position
    local shoulderR = (rootCF * CFrame.new(0.92, 0.95, 0.0)).Position
    __VH.ccLimb(model, rootCF, "ArmR", shoulderR, handPos, 0.36, wood, woodMat)
    -- wooden bat in the right hand, returned so the idle animation can swing it
    local batParts = {}
    local function addBat(name, localOffset, size, color, mat)
        local part = __VH.ccPart(model, name, size, rootCF * handOffset * localOffset, color, mat, Enum.PartType.Cylinder)
        batParts[#batParts + 1] = { part = part, offset = localOffset }
    end
    addBat("BatGrip", CFrame.new(0, 0.02, 0) * CFrame.Angles(0, 0, math.rad(90)), Vector3.new(0.45, 0.2, 0.2), woodDark, woodMat)
    addBat("BatHandle", CFrame.new(0, 1.02, 0) * CFrame.Angles(0, 0, math.rad(90)), Vector3.new(1.66, 0.26, 0.26), woodLight, woodMat)
    addBat("BatBarrel", CFrame.new(0, 1.74, 0) * CFrame.Angles(0, 0, math.rad(90)), Vector3.new(0.95, 0.4, 0.4), woodLight, woodMat)
    addBat("BatCap", CFrame.new(0, 2.26, 0) * CFrame.Angles(0, 0, math.rad(90)), Vector3.new(0.14, 0.44, 0.44), woodDark, woodMat)
    return handOffset, batParts
end

function __VH.ccBuildHumanoid(model, rootCF, pal)
    local mat = pal.material or Enum.Material.SmoothPlastic
    local accent2 = pal.accent2 or pal.accent
    local anchor = __VH.ccPart(model, "Root", Vector3.new(0.2, 0.2, 0.2), rootCF, pal.accent, Enum.Material.SmoothPlastic, nil, 1)
    model.PrimaryPart = anchor
    __VH.ccPart(model, "Torso", Vector3.new(1.85, 1.85, 0.92), rootCF * CFrame.new(0, 0.32, 0), pal.body, mat)
    __VH.ccPart(model, "ChestStripe", Vector3.new(1.87, 0.26, 0.96), rootCF * CFrame.new(0, 0.62, 0), pal.accent, Enum.Material.Neon)
    __VH.ccPart(model, "Belt", Vector3.new(1.9, 0.18, 0.98), rootCF * CFrame.new(0, -0.42, 0), accent2, Enum.Material.Neon)
    for _, side in ipairs({ -1, 1 }) do
        __VH.ccPart(model, "Leg", Vector3.new(0.72, 1.9, 0.74), rootCF * CFrame.new(side * 0.5, -1.52, 0), pal.legs or pal.body, mat)
        __VH.ccPart(model, "Boot", Vector3.new(0.76, 0.38, 0.86), rootCF * CFrame.new(side * 0.5, -2.38, -0.06), accent2, Enum.Material.SmoothPlastic)
        __VH.ccPart(model, "Arm", Vector3.new(0.56, 1.85, 0.6), rootCF * CFrame.new(side * 1.28, 0.25, 0), pal.arms or pal.body, mat)
        __VH.ccPart(model, "ArmBand", Vector3.new(0.6, 0.24, 0.64), rootCF * CFrame.new(side * 1.28, 0.55, 0), pal.accent, Enum.Material.Neon)
        __VH.ccPart(model, "Shoulder", Vector3.new(0.78, 0.5, 0.78), rootCF * CFrame.new(side * 1.34, 1.08, 0), accent2, mat)
    end
    __VH.ccPart(model, "Neck", Vector3.new(0.55, 0.26, 0.55), rootCF * CFrame.new(0, 1.34, 0), accent2, mat)
    __VH.ccPart(model, "Head", Vector3.new(1.05, 1.05, 1.05), rootCF * CFrame.new(0, 1.92, 0), pal.head or pal.body, mat)
    __VH.ccPart(model, "Visor", Vector3.new(0.86, 0.26, 0.08), rootCF * CFrame.new(0, 1.98, -0.54), pal.eye or Color3.fromRGB(0, 229, 255), Enum.Material.Neon)
    if pal.horns then
        for _, side in ipairs({ -1, 1 }) do
            __VH.ccPart(model, "Horn", Vector3.new(0.26, 0.62, 0.26), rootCF * CFrame.new(side * 0.44, 2.62, 0.02) * CFrame.Angles(0, 0, side * math.rad(-24)), pal.hornColor or Color3.fromRGB(255, 214, 140), Enum.Material.SmoothPlastic)
        end
    end
    if pal.crown then
        __VH.ccPart(model, "CrownBase", Vector3.new(1.14, 0.18, 1.14), rootCF * CFrame.new(0, 2.5, 0), pal.crown, Enum.Material.Neon)
        for i = -1, 1 do
            __VH.ccPart(model, "CrownSpike", Vector3.new(0.2, 0.36, 0.2), rootCF * CFrame.new(i * 0.36, 2.72, 0), pal.crown, Enum.Material.Neon)
        end
    end
    if pal.headDress then
        for _, side in ipairs({ -1, 1 }) do
            __VH.ccPart(model, "HeadDress", Vector3.new(0.36, 1.15, 0.95), rootCF * CFrame.new(side * 0.58, 1.92, 0.05), pal.headDress, Enum.Material.SmoothPlastic)
        end
    end
    if pal.crystals then
        for _, side in ipairs({ -1, 1 }) do
            __VH.ccPart(model, "Crystal", Vector3.new(0.34, 0.85, 0.34), rootCF * CFrame.new(side * 1.34, 1.5, 0) * CFrame.Angles(0, 0, side * math.rad(-18)), pal.crystal or Color3.fromRGB(190, 245, 255), Enum.Material.Ice)
        end
    end
    return nil, nil
end

local CUSTOM_CHARACTER_BUILDERS = {
    ["Tung Tung Tung Sahur"] = __VH.ccBuildSahur,
    ["Neon Runner"] = function(model, rootCF)
        return __VH.ccBuildHumanoid(model, rootCF, {
            body = Color3.fromRGB(24, 28, 44), arms = Color3.fromRGB(30, 36, 56), legs = Color3.fromRGB(20, 24, 36),
            head = Color3.fromRGB(26, 32, 50), accent = Color3.fromRGB(0, 229, 255), accent2 = Color3.fromRGB(168, 85, 247),
            eye = Color3.fromRGB(0, 245, 255), material = Enum.Material.SmoothPlastic,
        })
    end,
    ["Golden Pharaoh"] = function(model, rootCF)
        return __VH.ccBuildHumanoid(model, rootCF, {
            body = Color3.fromRGB(226, 174, 62), arms = Color3.fromRGB(200, 150, 44), legs = Color3.fromRGB(176, 126, 32),
            head = Color3.fromRGB(238, 190, 82), accent = Color3.fromRGB(255, 224, 120), accent2 = Color3.fromRGB(56, 44, 120),
            eye = Color3.fromRGB(0, 229, 255), crown = Color3.fromRGB(255, 214, 72), headDress = Color3.fromRGB(36, 70, 150),
            material = Enum.Material.Metal,
        })
    end,
    ["Frost Warden"] = function(model, rootCF)
        return __VH.ccBuildHumanoid(model, rootCF, {
            body = Color3.fromRGB(118, 168, 208), arms = Color3.fromRGB(138, 190, 228), legs = Color3.fromRGB(86, 132, 172),
            head = Color3.fromRGB(152, 204, 238), accent = Color3.fromRGB(220, 248, 255), accent2 = Color3.fromRGB(66, 148, 214),
            eye = Color3.fromRGB(240, 252, 255), crystals = true, crystal = Color3.fromRGB(186, 240, 255),
            material = Enum.Material.Ice,
        })
    end,
    ["Crimson Oni"] = function(model, rootCF)
        return __VH.ccBuildHumanoid(model, rootCF, {
            body = Color3.fromRGB(132, 22, 32), arms = Color3.fromRGB(108, 18, 28), legs = Color3.fromRGB(78, 14, 20),
            head = Color3.fromRGB(164, 30, 40), accent = Color3.fromRGB(255, 78, 88), accent2 = Color3.fromRGB(255, 196, 92),
            eye = Color3.fromRGB(255, 224, 110), horns = true, hornColor = Color3.fromRGB(240, 214, 160),
            material = Enum.Material.SmoothPlastic,
        })
    end,
}

-- Scale the built rig about its feet so the overlay rig covers the visible
-- avatar silhouette, while the invisible root anchor stays at the model pivot
-- where PivotTo expects it.
function __VH.ccScaleModel(model, rootCF, handOffset, batParts)
    local k = CUSTOM_MODEL_SCALE
    local feet = Vector3.new(0, CUSTOM_FEET_Y, 0)
    local anchor = model.PrimaryPart
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("BasePart") and d ~= anchor then
            local rel = rootCF:ToObjectSpace(d.CFrame)
            local pos = feet + (rel.Position - feet) * k
            d.Size = d.Size * k
            d.CFrame = rootCF * (CFrame.new(pos) * (rel - rel.Position))
        end
    end
    local function scaleLocal(cf)
        if not cf then return cf end
        local pos = feet + (cf.Position - feet) * k
        return CFrame.new(pos) * (cf - cf.Position)
    end
    if handOffset then handOffset = scaleLocal(handOffset) end
    if batParts then
        for _, entry in ipairs(batParts) do
            if entry.offset then
                entry.offset = CFrame.new(entry.offset.Position * k) * (entry.offset - entry.offset.Position)
            end
        end
    end
    return handOffset, batParts
end

function S.clearCustomCharacter()
    if S.customCharacterModel then
        pcall(function() S.customCharacterModel:Destroy() end)
    end
    S.customCharacterModel = nil
    S.customCharacterBat = nil
    S.customCharacterHand = nil
    S.customCharacterRootPart = nil
    S.customCharacterChar = nil
    S.customCharacterChoice = nil
    if S.customCharacterViewport then
        pcall(function() S.customCharacterViewport.Visible = false end)
    end
end

function S.applyCustomCharacter()
    local choice = C.customCharacter or "None"
    local builder = CUSTOM_CHARACTER_BUILDERS[choice]
    if not builder then
        S.clearCustomCharacter()
        return false
    end
    local char, hum, root = __VH.getChar()
    if not (char and hum and root) or hum.Health <= 0 then
        S.clearCustomCharacter()
        return false
    end
    if S.customCharacterModel and S.customCharacterRootPart == root and S.customCharacterChoice == choice then
        return true
    end
    S.clearCustomCharacter()
    if not __VH.ccEnsureLayer() then return false end
    local model = Instance.new("Model")
    model.Name = CUSTOM_MODEL_NAME
    local okBuild, handOffset, batParts = pcall(builder, model, root.CFrame)
    if not okBuild then
        pcall(function() model:Destroy() end)
        return false
    end
    local okScale, scaledHand, scaledBat = pcall(__VH.ccScaleModel, model, root.CFrame, handOffset, batParts)
    if okScale then
        handOffset, batParts = scaledHand, scaledBat
    end
    model.Parent = S.customCharacterWorld
    S.customCharacterModel = model
    S.customCharacterHand = handOffset
    S.customCharacterBat = batParts
    S.customCharacterRootPart = root
    S.customCharacterChar = char
    S.customCharacterChoice = choice
    return true
end

function S.customCharacterStep(dt)
    local choice = C.customCharacter or "None"
    if not CUSTOM_CHARACTER_BUILDERS[choice] then
        if S.customCharacterModel then S.clearCustomCharacter() end
        return
    end
    local char, hum, root = __VH.getChar()
    if not (char and hum and root) or hum.Health <= 0 then
        if S.customCharacterModel then S.clearCustomCharacter() end
        return
    end
    if not S.customCharacterModel or S.customCharacterRootPart ~= root or S.customCharacterChar ~= char or S.customCharacterChoice ~= choice then
        S.applyCustomCharacter()
        if not S.customCharacterModel then return end
    end
    local view = S.customCharacterViewport
    local viewCam = S.customCharacterCamera
    local cam = Workspace.CurrentCamera or Cam
    if not (view and viewCam and cam) then return end
    local camCF = cam.CFrame
    local toRoot = root.Position - camCF.Position
    local dist = toRoot.Magnitude
    -- Hidden in first person (the engine already hides the visible avatar
    -- there) and whenever world geometry sits between camera and character.
    local visible = dist > 2.4
    if visible then
        local okRay, hit = pcall(function()
            return Workspace:Raycast(camCF.Position, toRoot, __VH.rrRaycastParams())
        end)
        if okRay and hit and (hit.Position - camCF.Position).Magnitude < dist - 0.9 then
            visible = false
        end
    end
    if view.Visible ~= visible then view.Visible = visible end
    if not visible then return end
    viewCam.CFrame = camCF
    viewCam.FieldOfView = tonumber(cam.FieldOfView) or 70
    local t = tick()
    local animate = C.customCharacterAnimate ~= false
    local bob = animate and (math.sin(t * 4.4) * 0.07) or 0
    local roll = animate and math.rad(math.sin(t * 2.2) * 2.0) or 0
    local baseCF = root.CFrame * CFrame.new(0, bob, 0) * CFrame.Angles(0, 0, roll)
    pcall(function() S.customCharacterModel:PivotTo(baseCF) end)
    if S.customCharacterBat and S.customCharacterHand then
        local swing = animate and (math.sin(t * 4.4 + 0.8) * 0.22) or 0
        local handCF = baseCF * S.customCharacterHand * CFrame.Angles(swing, 0, swing * 0.35)
        for _, entry in ipairs(S.customCharacterBat) do
            pcall(function() entry.part.CFrame = handCF * entry.offset end)
        end
    end
end

-- ------------------------------------------------------------------ gun color
local GUN_COLOR_PRESETS = {
    "Off", "Purple", "Rainbow", "Cyan", "Gold", "Crimson",
    "Emerald", "Pink", "Ice", "Fire", "Galaxy", "Toxic", "Void", "Custom",
}
local GUN_STYLES = { "Matte", "Neon", "Metallic", "Glow" }
local GUN_COLOR_SET, GUN_STYLE_SET = {}, {}
for _, n in ipairs(GUN_COLOR_PRESETS) do GUN_COLOR_SET[n] = true end
for _, n in ipairs(GUN_STYLES) do GUN_STYLE_SET[n] = true end
S.gunColorPresets = GUN_COLOR_PRESETS
S.gunStyles = GUN_STYLES

local GUN_BASE_COLORS = {
    Purple = Color3.fromRGB(168, 85, 247),
    Cyan = Color3.fromRGB(0, 229, 255),
    Gold = Color3.fromRGB(255, 200, 70),
    Crimson = Color3.fromRGB(255, 70, 85),
    Emerald = Color3.fromRGB(77, 255, 136),
    Pink = Color3.fromRGB(255, 105, 180),
}
local GUN_KEYWORDS = {
    "gun", "weapon", "rifle", "pistol", "smg", "shotgun", "sniper", "lmg",
    "viewmodel", "view model", "firearm", "muzzle", "barrel", "revolver", "carbine",
}
S.gunColorSaved = S.gunColorSaved or {}
S.gunColorHighlights = S.gunColorHighlights or {}
S.gunColorEmitters = S.gunColorEmitters or {}
S.gunColorParts = S.gunColorParts or {}

function __VH.gunNameLike(name)
    local l = string.lower(tostring(name or ""))
    if l == "" then return false end
    for _, w in ipairs(GUN_KEYWORDS) do
        if l:find(w, 1, true) then return true end
    end
    return false
end

function __VH.hexByte(hi, lo)
    local digits = "0123456789abcdef"
    local a = digits:find(hi:lower(), 1, true)
    local b = digits:find(lo:lower(), 1, true)
    if not (a and b) then return nil end
    return (a - 1) * 16 + (b - 1)
end

function __VH.parseHexColor(raw, fallback)
    if type(raw) ~= "string" then return fallback end
    local h = string.gsub(raw, "%s", "")
    h = string.gsub(h, "^#", "")
    if #h == 3 then
        h = h:sub(1, 1) .. h:sub(1, 1) .. h:sub(2, 2) .. h:sub(2, 2) .. h:sub(3, 3) .. h:sub(3, 3)
    end
    if #h ~= 6 then return fallback end
    local r = __VH.hexByte(h:sub(1, 2), h:sub(1, 2))
    local g = __VH.hexByte(h:sub(3, 4), h:sub(3, 4))
    local b = __VH.hexByte(h:sub(5, 6), h:sub(5, 6))
    if not (r and g and b) then return fallback end
    return Color3.fromRGB(r, g, b)
end

function __VH.gunStyle(style)
    if style == "Matte" then return Enum.Material.SmoothPlastic, false end
    if style == "Metallic" then return Enum.Material.Metal, false end
    if style == "Glow" then return Enum.Material.Neon, true end
    return Enum.Material.Neon, false
end

function __VH.gunColorFor(preset, t, speed)
    speed = __VH.clamp(tonumber(speed) or 1, 0.1, 3)
    if preset == "Purple" then return GUN_BASE_COLORS.Purple end
    if preset == "Cyan" then return GUN_BASE_COLORS.Cyan end
    if preset == "Gold" then return GUN_BASE_COLORS.Gold end
    if preset == "Crimson" then return GUN_BASE_COLORS.Crimson end
    if preset == "Emerald" then return GUN_BASE_COLORS.Emerald end
    if preset == "Pink" then return GUN_BASE_COLORS.Pink end
    if preset == "Rainbow" then
        return Color3.fromHSV((t * 0.18 * speed) % 1, 0.82, 1)
    elseif preset == "Fire" then
        local k = 0.5 + 0.5 * math.sin(t * 4 * speed)
        return Color3.fromRGB(255, __VH.round(70 + k * 160), __VH.round(18 + k * 40))
    elseif preset == "Ice" then
        local k = 0.5 + 0.5 * math.sin(t * 2.2 * speed)
        return Color3.fromRGB(__VH.round(150 + k * 80), __VH.round(220 + k * 25), 255)
    elseif preset == "Galaxy" then
        local hue = (0.72 + 0.14 * math.sin(t * 1.3 * speed)) % 1
        return Color3.fromHSV(hue, 0.78, 0.95)
    elseif preset == "Toxic" then
        local k = 0.5 + 0.5 * math.sin(t * 3.5 * speed)
        return Color3.fromRGB(__VH.round(90 + k * 110), 255, __VH.round(30 + k * 50))
    elseif preset == "Void" then
        local k = 0.5 + 0.5 * math.sin(t * 2 * speed)
        return Color3.fromRGB(__VH.round(30 + k * 50), __VH.round(10 + k * 20), __VH.round(60 + k * 90))
    elseif preset == "Custom" then
        return __VH.parseHexColor(C.gunColorCustom, GUN_BASE_COLORS.Purple)
    end
    return GUN_BASE_COLORS.Purple
end

function __VH.gunCollectParts()
    local parts, seen = {}, {}
    local char = LP.Character
    local bodySet = {
        Head = true, HumanoidRootPart = true, Torso = true, UpperTorso = true, LowerTorso = true,
        ["Left Arm"] = true, ["Right Arm"] = true, ["Left Leg"] = true, ["Right Leg"] = true,
        LeftUpperArm = true, LeftLowerArm = true, LeftHand = true,
        RightUpperArm = true, RightLowerArm = true, RightHand = true,
        LeftUpperLeg = true, LeftLowerLeg = true, LeftFoot = true,
        RightUpperLeg = true, RightLowerLeg = true, RightFoot = true,
    }
    local weaponNames = {}
    local pocket, slot, def = __VH.rrEquipped()
    if def then
        for _, k in ipairs({ "Name", "Id" }) do
            local v = def[k]
            if type(v) == "string" and v ~= "" then weaponNames[string.lower(v)] = true end
        end
    end
    local function isWeaponName(name)
        local l = string.lower(tostring(name or ""))
        if l == "" then return false end
        if weaponNames[l] then return true end
        for key in pairs(weaponNames) do
            if #key >= 3 and l:find(key, 1, true) then return true end
        end
        return __VH.gunNameLike(l)
    end
    local function addPart(p)
        if #parts >= 96 or seen[p] or not p or not p.Parent then return end
        if not p:IsA("BasePart") then return end
        seen[p] = true
        parts[#parts + 1] = p
    end
    if char then
        for _, d in ipairs(char:GetDescendants()) do
            if #parts >= 96 then break end
            if d:IsA("BasePart") and not bodySet[d.Name] then
                local tool = d:FindFirstAncestorOfClass("Tool")
                local model = d:FindFirstAncestorOfClass("Model")
                local hasHumanoid = model and model:FindFirstChildOfClass("Humanoid") ~= nil
                local nameOk = isWeaponName(d.Name) or (model and isWeaponName(model.Name))
                if tool and tool.Parent == char then
                    addPart(d)
                elseif not hasHumanoid and nameOk and not (model and model == char) then
                    addPart(d)
                end
            end
        end
    end
    local cam = Workspace.CurrentCamera
    if cam then
        local scanned = 0
        for _, d in ipairs(cam:GetDescendants()) do
            scanned = scanned + 1
            if #parts >= 96 or scanned > 1500 then break end
            if d:IsA("BasePart") then
                local skip = false
                if char and (d == char or d:IsDescendantOf(char)) then
                    skip = true
                else
                    local p = d.Parent
                    while p and p ~= cam do
                        local n = string.lower(tostring(p.Name or ""))
                        if string.find(n, "crosshair", 1, true) then skip = true break end
                        if string.find(n, "vanta", 1, true) and not string.find(n, "view", 1, true) then skip = true break end
                        p = p.Parent
                    end
                end
                if not skip and d.Transparency < 0.98 then addPart(d) end
            end
        end
    end
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if root then
        local scanned = 0
        for _, m in ipairs(Workspace:GetChildren()) do
            scanned = scanned + 1
            if scanned > 600 or #parts >= 96 then break end
            if (m:IsA("Model") or m:IsA("Tool")) then
                local okPlayer = m:IsA("Model") and Players:GetPlayerFromCharacter(m) ~= nil
                local hasHum = m:FindFirstChildOfClass("Humanoid") ~= nil
                if not okPlayer and not hasHum and isWeaponName(m.Name) then
                    local near = false
                    local okPivot, pivot = pcall(function() return m:GetPivot().Position end)
                    if okPivot and pivot then
                        local okD, dist = pcall(function() return (pivot - root.Position).Magnitude end)
                        near = okD and dist and dist <= 14
                    end
                    if near then
                        for _, d in ipairs(m:GetDescendants()) do
                            if #parts >= 96 then break end
                            if d:IsA("BasePart") then addPart(d) end
                        end
                    end
                end
            end
        end
    end
    return parts
end

function __VH.gunRootFor(part)
    local char = LP.Character
    local tool = part:FindFirstAncestorOfClass("Tool")
    if tool then return tool end
    local model = part:FindFirstAncestorOfClass("Model")
    if model and model ~= char then return model end
    return part
end

function S.clearGunColor()
    for part, saved in pairs(S.gunColorSaved) do
        if part and saved then
            pcall(function()
                part.Color = saved.Color
                part.Material = saved.Material
            end)
        end
        S.gunColorSaved[part] = nil
    end
    for _, entry in ipairs(S.gunColorHighlights) do
        pcall(function() entry.hl:Destroy() end)
    end
    S.gunColorHighlights = {}
    for _, entry in ipairs(S.gunColorEmitters) do
        pcall(function() entry.emitter:Destroy() end)
    end
    S.gunColorEmitters = {}
    S.gunColorParts = {}
    S.gunColorStyleKey = nil
    S.gunColorLastScan = 0
end

function __VH.gunSetPartColor(part, color, mat, setMat)
    local saved = S.gunColorSaved[part]
    if not saved then
        saved = { Color = part.Color, Material = part.Material }
        S.gunColorSaved[part] = saved
    end
    part.Color = color
    if setMat then part.Material = mat end
end

function __VH.gunRebuildExtras(parts, style, color)
    for _, entry in ipairs(S.gunColorHighlights) do
        pcall(function() entry.hl:Destroy() end)
    end
    S.gunColorHighlights = {}
    for _, entry in ipairs(S.gunColorEmitters) do
        pcall(function() entry.emitter:Destroy() end)
    end
    S.gunColorEmitters = {}
    local roots, seen = {}, {}
    for _, part in ipairs(parts) do
        local root = __VH.gunRootFor(part)
        if root and not seen[root] then
            seen[root] = true
            roots[#roots + 1] = { root = root, part = part }
        end
    end
    local glow = (style == "Glow")
    local aura = C.gunColorAura == true
    for _, item in ipairs(roots) do
        if glow then
            local okHl, hl = pcall(function()
                local h = Instance.new("Highlight")
                h.Name = "VantaGunGlow"
                h.Adornee = item.root
                h.FillColor = color
                h.OutlineColor = color
                h.FillTransparency = 0.55
                h.OutlineTransparency = 0.05
                h.DepthMode = Enum.HighlightDepthMode.Occluded
                h.Parent = item.root
                return h
            end)
            if okHl and hl then
                S.gunColorHighlights[#S.gunColorHighlights + 1] = { hl = hl, root = item.root }
            end
        end
        if aura and item.part then
            local okE, emitter = pcall(function()
                local e = Instance.new("ParticleEmitter")
                e.Name = "VantaGunAura"
                e.Rate = 14
                e.Lifetime = NumberRange.new(0.22, 0.45)
                e.Speed = NumberRange.new(0.4, 1.4)
                e.SpreadAngle = Vector2.new(25, 25)
                e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.09), NumberSequenceKeypoint.new(1, 0) })
                e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
                e.LightEmission = 0.9
                e.Color = ColorSequence.new(color)
                e.Parent = item.part
                return e
            end)
            if okE and emitter then
                S.gunColorEmitters[#S.gunColorEmitters + 1] = { emitter = emitter, part = item.part }
            end
        end
    end
end

function __VH.gunSameParts(a, b)
    if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then return false end
    for i = 1, #a do
        if a[i] ~= b[i] then return false end
    end
    return true
end

function S.refreshGunColor(force)
    local preset = C.gunColor
    if type(preset) ~= "string" or not GUN_COLOR_SET[preset] or preset == "Off" then
        S.clearGunColor()
        return false
    end
    local style = GUN_STYLE_SET[C.gunColorStyle] and C.gunColorStyle or "Neon"
    local mat = __VH.gunStyle(style)
    local now = tick()
    local parts = __VH.gunCollectParts()
    local targetsChanged = force or not __VH.gunSameParts(parts, S.gunColorParts)
    if targetsChanged then
        local keep = {}
        for _, part in ipairs(parts) do keep[part] = true end
        for part, saved in pairs(S.gunColorSaved) do
            if not keep[part] then
                if part and saved then
                    pcall(function()
                        part.Color = saved.Color
                        part.Material = saved.Material
                    end)
                end
                S.gunColorSaved[part] = nil
            end
        end
        S.gunColorParts = parts
    end
    local color = __VH.gunColorFor(preset, now, C.gunColorSpeed)
    for _, part in ipairs(parts) do
        pcall(function() __VH.gunSetPartColor(part, color, mat, true) end)
    end
    local styleKey = preset .. ":" .. style .. ":" .. tostring(C.gunColorAura == true) .. ":" .. tostring(preset == "Custom" and C.gunColorCustom or "")
    if targetsChanged or styleKey ~= S.gunColorStyleKey then
        __VH.gunRebuildExtras(parts, style, color)
        S.gunColorStyleKey = styleKey
    end
    for _, entry in ipairs(S.gunColorHighlights) do
        pcall(function()
            entry.hl.FillColor = color
            entry.hl.OutlineColor = color
        end)
    end
    for _, entry in ipairs(S.gunColorEmitters) do
        pcall(function() entry.emitter.Color = ColorSequence.new(color) end)
    end
    S.gunColorLastScan = now
    return true
end

function S.gunColorStep(dt)
    local preset = C.gunColor
    if type(preset) ~= "string" or not GUN_COLOR_SET[preset] or preset == "Off" then
        local savedCount = 0
        for _ in pairs(S.gunColorSaved) do savedCount = savedCount + 1 end
        if #S.gunColorParts > 0 or savedCount > 0 or #S.gunColorHighlights > 0 or #S.gunColorEmitters > 0 then
            S.clearGunColor()
        end
        return
    end
    local now = tick()
    if now - (S.gunColorLastScan or 0) >= 0.2 then
        S.refreshGunColor(false)
        return
    end
    local animated = preset == "Rainbow" or preset == "Fire" or preset == "Galaxy"
        or preset == "Toxic" or preset == "Void" or preset == "Ice"
        or C.gunColorStyle == "Glow"
    if not animated then return end
    local parts = S.gunColorParts
    if not parts or #parts == 0 then return end
    local color = __VH.gunColorFor(preset, now, C.gunColorSpeed)
    local style = GUN_STYLE_SET[C.gunColorStyle] and C.gunColorStyle or "Neon"
    local mat = __VH.gunStyle(style)
    for _, part in ipairs(parts) do
        pcall(function()
            if part.Parent then __VH.gunSetPartColor(part, color, mat, false) end
        end)
    end
    for _, entry in ipairs(S.gunColorHighlights) do
        pcall(function()
            entry.hl.FillColor = color
            entry.hl.OutlineColor = color
        end)
    end
    for _, entry in ipairs(S.gunColorEmitters) do
        pcall(function() entry.emitter.Color = ColorSequence.new(color) end)
    end
end

-- ============================================================
-- FIRE REMOTE HOOK: SILENT AIM REDIRECT + NO SPREAD
-- ============================================================
-- ROB RUSH's projectile-free weapon controller fires by calling
-- Remotes.Fire:FireServer(slot, origin, hits, state). The hook intercepts that
-- native call (never our own rrFireAt call) and either points the hits at the
-- Silent aim target or rebuilds them along the exact view-center ray with zero
-- random spread, which is what makes unscoped noscopes land on the crosshair.
function __VH.rrViewAimRay()
    local cam = Workspace.CurrentCamera
    if not cam then return nil, nil end
    local vp = cam.ViewportSize
    if vp and vp.X > 0 and vp.Y > 0 then
        local ok, ray = pcall(function() return cam:ViewportPointToRay(vp.X * 0.5, vp.Y * 0.5) end)
        if ok and ray and ray.Origin and ray.Direction then
            local dir = ray.Direction
            if dir.Magnitude > 0.001 then dir = dir.Unit end
            return ray.Origin, dir
        end
    end
    local cf = cam.CFrame
    if cf then return cf.Position, cf.LookVector.Unit end
    return nil, nil
end

function __VH.rrNoSpreadHits(origin, def, stats)
    local camOrigin, camDir = __VH.rrViewAimRay()
    if not (camOrigin and camDir) or not origin then return nil end
    local range = (stats and tonumber(stats.Range)) or tonumber(def.Range) or 300
    local pellets = tonumber(def.Pellets) or 1
    if stats and type(stats.Weapon) == "table" and stats.Weapon.Pellets then
        pellets = tonumber(stats.Weapon.Pellets) or pellets
    end
    pellets = math.floor(pellets)
    if pellets < 1 then pellets = 1 end
    local params = __VH.rrRaycastParams()
    local char, hum = __VH.getChar()
    if hum and hum.SeatPart then
        local seatModel = hum.SeatPart:FindFirstAncestorOfClass("Model")
        if seatModel then
            local list = params.FilterDescendantsInstances or {}
            table.insert(list, seatModel)
            params.FilterDescendantsInstances = list
        end
    end
    local camHit = Workspace:Raycast(camOrigin, camDir * (range + 20), params)
    local aimPos = camHit and camHit.Position or (camOrigin + camDir * range)
    local shotOrigin = origin
    local head = char and char:FindFirstChild("Head")
    if head then
        local scoped = false
        local store = __VH.rrStore()
        if store then
            local okSc, sc = pcall(store.Get, "Scoped")
            scoped = okSc and sc == true
        end
        -- Native unscoped shots pull the ray origin toward the head when the
        -- shoulder offset clips a nearby edge. Replicate that so noscopes peek.
        if not scoped then
            local headGap = aimPos - origin
            if headGap.Magnitude > 0.5 then
                local shoulderHit = Workspace:Raycast(origin, headGap, params)
                if shoulderHit and (shoulderHit.Position - aimPos).Magnitude > 2 then
                    local along = math.max(0, (head.Position - camOrigin):Dot(camDir))
                    local nearHead = camOrigin + camDir * along
                    local toHead = nearHead - head.Position
                    if toHead.Magnitude < 7 and not Workspace:Raycast(head.Position, toHead, params) then
                        local coverHit = Workspace:Raycast(nearHead, aimPos - nearHead, params)
                        if not coverHit or (coverHit.Position - aimPos).Magnitude <= 2 then
                            shotOrigin = nearHead
                        end
                    end
                end
            end
        end
    end
    local delta = aimPos - shotOrigin
    local aimDist = delta.Magnitude
    local dir = aimDist > 0.05 and delta.Unit or camDir
    local travel = math.min(range, aimDist)
    local hit = Workspace:Raycast(shotOrigin, dir * math.min(range, aimDist + 2), params)
    local finalHit = hit and hit.Instance or nil
    local finalPos = hit and hit.Position or (shotOrigin + dir * travel)
    if hit and (finalPos - shotOrigin).Magnitude > range then
        finalPos = shotOrigin + dir * range
        finalHit = nil
    end
    local hits = {}
    for i = 1, pellets do
        hits[i] = { Direction = dir, Position = finalPos, Hit = finalHit }
    end
    return hits
end
S.rrNoSpreadHits = __VH.rrNoSpreadHits

function __VH.rrSilentTargetNow()
    if not (C.aimbot and (C.aimbotMode or "Camera") == "Silent") then return nil end
    local target = S.silentAimTarget
    if not target or not target.plr then return nil end
    local plr = target.plr
    local ok, tchar, thum, troot, thead = __VH.validTarget(plr)
    if not ok or not tchar then return nil end
    if __VH.skipCivilian(plr) or S.isBlacklisted(plr) then return nil end
    local part = __VH.getAimPoint(tchar) or thead or tchar:FindFirstChild("Head")
    if not (part and part.Parent) then return nil end
    local aimPos = S.resolveAimPosition(tchar, part, part.Position)
    return { plr = plr, char = tchar, hum = thum, root = troot, head = thead, part = part, pos = aimPos }
end
S.rrSilentTargetNow = __VH.rrSilentTargetNow

function __VH.rrRewriteFireArgs(args, argc)
    if argc < 3 or args[2] == nil then return nil end
    local origin = args[2]
    local pocket, slot, def, stats = __VH.rrEquipped()
    if not (pocket and slot and def and not def.Melee) then return nil end
    local target = __VH.rrSilentTargetNow()
    if target then
        local part = target.part
        local hits = __VH.rrBuildHits(origin, def, stats, target.char, target.pos or part.Position, false, part)
        if __VH.rrHitsTouchTarget(hits, target.char) then
            args[3] = hits
            S.lastAimFire = tick()
            S.lastAimTarget = target.plr
            S.lastShotMode = "silent"
            return "silent"
        end
        -- silent target is behind cover: leave the native shot untouched
        return nil
    end
    if C.nospread then
        local hits = __VH.rrNoSpreadHits(origin, def, stats)
        if hits then
            args[3] = hits
            S.lastShotMode = "nospread"
            return "nospread"
        end
    end
    return nil
end
S.rrRewriteFireArgs = __VH.rrRewriteFireArgs

function __VH.installFireHook()
    if S.fireHookInstalled then return true end
    if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then return false end
    local origNamecall
    local function hookNamecall(self, ...)
        if not origNamecall then return end
        if S.unloaded or S.rrOwnFire then
            return origNamecall(self, ...)
        end
        if getnamecallmethod() ~= "FireServer" then
            return origNamecall(self, ...)
        end
        local fireRemote = __VH.rrRemote("Fire")
        if not fireRemote or self ~= fireRemote then
            return origNamecall(self, ...)
        end
        if type(checkcaller) == "function" then
            local okCall, isOurs = pcall(checkcaller)
            if okCall and isOurs then
                return origNamecall(self, ...)
            end
        end
        local argc = select("#", ...)
        if argc >= 3 then
            local args = { ... }
            local mode = __VH.rrRewriteFireArgs(args, argc)
            local stripped = false
            if C.blacklist and next(C.blacklist) then
                stripped = S.stripBlacklistedHits(args[2], args[3])
            end
            if mode or stripped then
                return origNamecall(self, table.unpack(args, 1, argc))
            end
        end
        return origNamecall(self, ...)
    end
    local okHook, orig = pcall(hookmetamethod, game, "__namecall", hookNamecall)
    if not okHook or type(orig) ~= "function" then return false end
    origNamecall = orig
    S.origNamecall = orig
    S.namecallHook = hookNamecall
    S.fireHookInstalled = true
    return true
end
S.installFireHook = __VH.installFireHook

function __VH.uninstallFireHook()
    if not S.fireHookInstalled then return end
    S.fireHookInstalled = false
    if S.origNamecall and type(hookmetamethod) == "function" then
        pcall(hookmetamethod, game, "__namecall", S.origNamecall)
    end
    S.namecallHook = nil
    S.origNamecall = nil
end
S.uninstallFireHook = __VH.uninstallFireHook

function __VH.nearestTarget(maxDist)
    local char, hum, root = __VH.getChar()
    if not root then return nil end
    local best, bestD = nil, maxDist or 100000
    for _, plr in ipairs(Players:GetPlayers()) do
        local ok, tchar, thum, troot, thead = __VH.validTarget(plr)
        if ok and not __VH.skipCivilian(plr) and not S.isBlacklisted(plr) then
            local d = (troot.Position - root.Position).Magnitude
            if d <= bestD then
                best = { plr = plr, char = tchar, hum = thum, root = troot, head = thead, dist = d }
                bestD = d
            end
        end
    end
    return best
end

function __VH.getAimbotTarget()
    if not Cam then return nil end
    local camPos = Cam.CFrame.Position
    local look = Cam.CFrame.LookVector
    local best, bestAng = nil, 361
    local fovAngle = math.max(tonumber(C.aimbotFov) or 110, 1) * 0.5
    local priority = S.priorityTarget
    local candidates = {}
    if priority then table.insert(candidates, priority) end
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= priority then table.insert(candidates, p) end
    end
    for _, plr in ipairs(candidates) do
        local ok, tchar, thum, troot, thead = __VH.validTarget(plr)
        if ok and not __VH.skipCivilian(plr) and not S.isBlacklisted(plr) then
            local part = __VH.getAimPoint(tchar) or thead
            local basePos = part.Position
            local aimPos = S.resolveAimPosition(tchar, part, basePos)
            local dir = aimPos - camPos
            local hiddenByWall = false
            if C.visibleOnly then
                hiddenByWall = not __VH.hasLineOfSight(camPos, basePos, { LP.Character, tchar })
                if hiddenByWall and S.rrNoteMiss then
                    pcall(S.rrNoteMiss, plr, "target was behind a wall (Visible Only)", tchar)
                end
            end
            if dir.Magnitude > 0.1 and dir.Magnitude <= 900 and not hiddenByWall then
                local ang = math.deg(math.acos(__VH.clamp(look:Dot(dir.Unit), -1, 1)))
                local isPriority = plr == priority
                if ang <= fovAngle or isPriority then
                    local score = isPriority and (ang - 180) or ang
                    if score < bestAng then
                        bestAng = score
                        best = { plr = plr, char = tchar, hum = thum, root = troot, head = thead, part = part, pos = aimPos }
                    end
                end
            end
        end
    end
    return best
end

function __VH.getTriggerTarget()
    local plr = nil
    local mouse = LP:GetMouse()
    local hit = mouse and mouse.Target
    if hit then
        local okModel, model = pcall(function() return hit:FindFirstAncestorOfClass("Model") end)
        if okModel and model then
            plr = Players:GetPlayerFromCharacter(model)
        end
    end
    if not plr then
        local cam = Workspace.CurrentCamera or Cam
        if cam then
            local origin = cam.CFrame.Position
            local dir = cam.CFrame.LookVector
            local okRay, rh = pcall(function() return Workspace:Raycast(origin, dir * 500, __VH.rrRaycastParams()) end)
            if okRay and rh and rh.Instance then
                local okModel, model = pcall(function() return rh.Instance:FindFirstAncestorOfClass("Model") end)
                if okModel and model then plr = Players:GetPlayerFromCharacter(model) end
            end
        end
    end
    if not plr or plr == LP then return nil end
    local ok, tchar, thum, troot, thead = __VH.validTarget(plr)
    if not ok then return nil end
    if __VH.skipCivilian(plr) or S.isBlacklisted(plr) then return nil end
    local part = __VH.getAimPoint(tchar) or thead
    local basePos = part.Position
    local aimPos = S.resolveAimPosition(tchar, part, basePos)
    if C.visibleOnly then
        local cam = Workspace.CurrentCamera or Cam
        local from = (cam and cam.CFrame.Position) or (troot.Position + Vector3.new(0, 2, 0))
        if not __VH.hasLineOfSight(from, basePos, { LP.Character, tchar }) then return nil end
    end
    return { plr = plr, char = tchar, hum = thum, root = troot, head = thead, part = part, pos = aimPos }
end

function __VH.aimCameraAt(cam, pos, smooth, dt)
    if not (cam and pos) then return false end
    local cur = cam.CFrame
    local want = CFrame.lookAt(cur.Position, pos)
    local alpha = __VH.clamp(tonumber(smooth) or 1, 0.02, 1)
    if alpha >= 0.999 then
        cam.CFrame = want
    else
        local frameAlpha = 1 - (1 - alpha) ^ math.max((tonumber(dt) or 0.016) * 60, 0.2)
        cam.CFrame = cur:Lerp(want, __VH.clamp(frameAlpha, 0, 1))
    end
    return true
end

-- Runs after the game camera update (Camera priority + 1) so Camera/Ragebot
-- aiming is not overwritten by Roblox camera scripts.
function __VH.applyAimCamera(dt)
    if not C.aimbot then return end
    local mode = C.aimbotMode or "Camera"
    if mode ~= "Camera" and mode ~= "Ragebot" then return end
    if not __VH.rrGunReady() then
        S.aimTarget = nil
        return
    end
    local target = S.aimTarget
    if not target or not target.char or not target.char.Parent then return end
    if target.plr and (__VH.isSafezonePlayer(target.plr, target.char) or __VH.skipCivilian(target.plr) or S.isBlacklisted(target.plr)) then
        S.aimTarget = nil
        return
    end
    local cam = Workspace.CurrentCamera or Cam
    if not cam then return end
    local part = __VH.getAimPoint(target.char) or target.head
    if not part then return end
    target.pos = S.resolveAimPosition(target.char, part, part.Position)
    local smooth = mode == "Ragebot" and 1 or C.aimbotSmooth
    pcall(__VH.aimCameraAt, cam, target.pos, smooth, dt or 0.016)
end
S.applyAimCamera = __VH.applyAimCamera

function __VH.runAimbot(dt)
    if not (C.aimbot or C.triggerBot) then
        S.aimTarget = nil
        S.silentAimTarget = nil
        return
    end
    -- no gun in hand => no aimbot, no camera snap, no fire request
    if not __VH.rrGunReady() then
        S.aimTarget = nil
        S.silentAimTarget = nil
        return
    end
    local char, hum, root = __VH.getChar()
    if not (char and hum and root) or hum.Health <= 0 then
        S.aimTarget = nil
        S.silentAimTarget = nil
        return
    end
    local cam = Workspace.CurrentCamera or Cam
    if not cam then return end
    local mode = C.aimbotMode or "Camera"

    -- Auto Kill owns the fire window while it has a target. Camera/Ragebot
    -- follow its target; Silent redirects native shots to the same target.
    local akTarget = C.autoKill and S.autoKillTarget or nil
    if akTarget and (not akTarget.char or not akTarget.char.Parent) then akTarget = nil end
    if akTarget and akTarget.plr and (__VH.isSafezonePlayer(akTarget.plr, akTarget.char) or __VH.skipCivilian(akTarget.plr) or S.isBlacklisted(akTarget.plr)) then
        akTarget = nil
    end
    if akTarget then
        local akPart = (akTarget.part and akTarget.part.Parent) and akTarget.part
            or __VH.getAimPoint(akTarget.char) or akTarget.head
        local akBase = akPart and akPart.Position or akTarget.pos
        local aimPos = akPart and S.resolveAimPosition(akTarget.char, akPart, akBase) or akBase
        akTarget.part = akPart
        akTarget.pos = aimPos
        if C.aimbot and (mode == "Ragebot" or mode == "Camera") then
            S.aimTarget = akTarget
            if mode == "Ragebot" then
                pcall(__VH.aimCameraAt, cam, aimPos, 1, dt)
            else
                pcall(__VH.aimCameraAt, cam, aimPos, C.aimbotSmooth, dt)
            end
        end
        S.silentAimTarget = (C.aimbot and mode == "Silent") and akTarget or nil
        return
    end

    local target = nil
    if C.aimbot then target = __VH.getAimbotTarget() end
    local triggerTarget = nil
    if C.triggerBot then triggerTarget = __VH.getTriggerTarget() end
    local fireTarget = target
    if triggerTarget and (not fireTarget or triggerTarget.plr == fireTarget.plr) then
        fireTarget = triggerTarget
    end
    if not fireTarget then
        S.aimTarget = nil
        S.silentAimTarget = nil
        return
    end
    if fireTarget.plr and (S.isBlacklisted(fireTarget.plr) or __VH.skipCivilian(fireTarget.plr)) then
        S.aimTarget = nil
        S.silentAimTarget = nil
        return
    end
    local firePart = (fireTarget.part and fireTarget.part.Parent) and fireTarget.part
        or __VH.getAimPoint(fireTarget.char) or fireTarget.head
    local fireBase = firePart and firePart.Position or fireTarget.pos
    local aimPos = firePart and S.resolveAimPosition(fireTarget.char, firePart, fireBase) or fireBase
    fireTarget.part = firePart
    fireTarget.pos = aimPos
    S.aimTarget = fireTarget
    S.silentAimTarget = (C.aimbot and mode == "Silent") and fireTarget or nil

    -- Camera / Ragebot move the view for the native gun; Silent leaves the camera alone.
    local wantsCamera = C.aimbot and (mode == "Ragebot" or mode == "Camera")
    if wantsCamera then
        if mode == "Ragebot" then
            pcall(__VH.aimCameraAt, cam, aimPos, 1, dt)
        else
            pcall(__VH.aimCameraAt, cam, aimPos, C.aimbotSmooth, dt)
        end
    end

    local shouldFire = false
    if C.aimbot and C.aimbotAutoFire then
        shouldFire = true
    elseif C.aimbot and mode == "Silent" and S.mouse1Down and not S.fireHookInstalled then
        -- with the Fire hook live, the game's own Mouse1 Fire call is redirected
        -- instead; only fall back to scripted shots when no hook could install.
        shouldFire = true
    end
    if C.triggerBot and triggerTarget then
        shouldFire = true
    end
    if shouldFire then
        local fired, reason = __VH.rrFireAt(fireTarget.char, aimPos, { wallbang = C.wallbang })
        if fired then
            S.lastAimFire = tick()
            S.lastAimTarget = fireTarget.plr
        elseif reason == "empty" and C.autoReload then
            __VH.rrRequestReload()
        end
    end
end

-- ============================================================
-- LOOT AND AUTO KILL
-- ============================================================
local AK = { target = nil }
S.AK = AK

-- Fire a ProximityPrompt instantly, even when the in-game prompt asks for a
-- hold. Executors expose fireproximityprompt; without it the prompt is held
-- locally for a few frames with HoldDuration temporarily lowered, then
-- released and restored so auto grab does not stall on a long hold button.
function __VH.firePrompt(prompt)
    if not (prompt and prompt.Parent) then return false end
    if prompt.Enabled == false then return false end
    local fpp = fireproximityprompt or (ENV and ENV.fireproximityprompt)
    if fpp then
        local okCall, res = pcall(fpp, prompt)
        if okCall and res ~= false then return true end
    end
    local now = tick()
    S.promptHolds = S.promptHolds or {}
    local pending = S.promptHolds[prompt]
    if pending and now < pending.untilT then return false end
    local hold = tonumber(prompt.HoldDuration) or 0
    local origHold = hold
    -- local hold-shortening: only affects this client prompt, restored on release
    if hold > 0.04 then pcall(function() prompt.HoldDuration = 0.01 end) end
    local okBegin = pcall(function()
        if prompt.InputHoldBegin then prompt:InputHoldBegin() end
    end)
    if not okBegin then
        if origHold and origHold ~= hold then pcall(function() prompt.HoldDuration = origHold end) end
        return false
    end
    local waitFor = 0.05
    if hold < 0.05 then hold = 0.05 end
    local token = {}
    S.promptHolds[prompt] = { untilT = now + waitFor + 0.04, token = token }
    local function release()
        local cur = S.promptHolds and S.promptHolds[prompt]
        if not cur or cur.token ~= token then return end
        S.promptHolds[prompt] = nil
        pcall(function()
            if prompt and prompt.Parent then
                if prompt.InputHoldEnd then prompt:InputHoldEnd() end
                if origHold ~= nil then prompt.HoldDuration = origHold end
            end
        end)
    end
    if task and task.delay then
        task.delay(waitFor, release)
    else
        release()
    end
    return true
end

local LOOT_PROMPT_COOLDOWN = 0.55
local LOOT_SAFE_RANGE = 12
local LOOT_MAX_PER_STEP = 4
S.lootNext = S.lootNext or setmetatable({}, { __mode = "k" })
S.LOOT_SAFE_RANGE = LOOT_SAFE_RANGE
S.lastLootAt = S.lastLootAt or 0
S.lootGrabbedCount = S.lootGrabbedCount or 0

function __VH.collectPromptsAround(point, radius, respectFilter)
    if not point then return 0 end
    local count = 0
    local prompts = S.prompts or {}
    local now = tick()
    local reach = __VH.clamp(tonumber(radius) or 0, 0, LOOT_SAFE_RANGE)
    if reach <= 0 then return 0 end
    S.lootNext = S.lootNext or setmetatable({}, { __mode = "k" })
    for _, prompt in ipairs(prompts) do
        if count >= LOOT_MAX_PER_STEP then break end
        if prompt and prompt.Parent and prompt.Enabled ~= false then
            local parent = prompt.Parent
            local okPos, pos = pcall(function()
                if parent:IsA("BasePart") then return parent.Position end
                if parent:IsA("Attachment") and parent.Parent then return parent.Parent.Position end
                return nil
            end)
            local maxAct = tonumber(prompt.MaxActivationDistance) or reach
            local safeReach = math.min(reach, maxAct, LOOT_SAFE_RANGE)
            if okPos and pos and safeReach > 0 and (pos - point).Magnitude <= safeReach then
                local label = tostring(prompt.ObjectText or "") .. " " .. tostring(prompt.ActionText or "") .. " " .. tostring(parent.Name or "")
                if __VH.promptIsLoot(prompt, parent) and not (respectFilter and __VH.isFilteredLoot(label)) then
                    if now >= (S.lootNext[prompt] or 0) then
                        S.lootNext[prompt] = now + LOOT_PROMPT_COOLDOWN
                        if __VH.firePrompt(prompt) then
                            count = count + 1
                            S.lastLootAt = now
                            S.lootGrabbedCount = (tonumber(S.lootGrabbedCount) or 0) + 1
                        end
                    end
                end
            end
        end
    end
    return count
end

function __VH.autoLootStep(now)
    if not C.autoLoot then return end
    if now - (S.lastAutoLoot or 0) < 0.18 then return end
    S.lastAutoLoot = now
    local char, hum, root = __VH.getChar()
    if not root then return end
    if #(S.prompts or {}) == 0 then return end
    __VH.collectPromptsAround(root.Position, tonumber(C.lootRange) or LOOT_SAFE_RANGE, true)
end

-- ============================================================
-- AUTO SELL (FENCE)
-- ============================================================
local AUTOSELL_RANGE = 18
local AUTOSELL_INTERVAL = 0.9
local AUTOSELL_FAIL_INTERVAL = 1.6
local FENCE_SCAN_INTERVAL = 1.5
S.fencePoints = S.fencePoints or {}
S.fenceScanAt = 0

function __VH.isVector3Like(v)
    if type(v) ~= "table" and type(v) ~= "userdata" then return false end
    local okX, x = pcall(function() return v.X end)
    local okY, y = pcall(function() return v.Y end)
    local okZ, z = pcall(function() return v.Z end)
    return okX and okY and okZ and type(x) == "number" and type(y) == "number" and type(z) == "number"
end

function __VH.fenceObjPosition(obj)
    if not obj then return nil end
    local okP, p = pcall(function()
        if obj:IsA("BasePart") then return obj.Position end
        if obj:IsA("Attachment") then
            local par = obj.Parent
            if par and par:IsA("BasePart") then return par.Position end
        end
        if obj:IsA("Model") then
            local rootPart = obj:FindFirstChild("HumanoidRootPart", true) or obj.PrimaryPart
            if rootPart and rootPart:IsA("BasePart") then return rootPart.Position end
            local okPivot, pivot = pcall(function() return obj:GetPivot() end)
            if okPivot and pivot then return pivot.Position end
        end
        return nil
    end)
    if okP and __VH.isVector3Like(p) then return p end
    return nil
end

function __VH.collectFencePoints()
    local points = {}
    local function add(p)
        if not __VH.isVector3Like(p) then return end
        for _, q in ipairs(points) do
            local okD, d = pcall(function() return (q - p).Magnitude end)
            if okD and d and d < 1 then return end
        end
        table.insert(points, p)
    end
    local okA, attr = pcall(function() return Workspace:GetAttribute("FencePos") end)
    if okA then add(attr) end
    if CollectionService then
        local okTag, tagged = pcall(function()
            if type(CollectionService.GetTagged) == "function" then return CollectionService:GetTagged("Fence") end
            return nil
        end)
        if okTag and type(tagged) == "table" then
            for _, obj in ipairs(tagged) do
                add(__VH.fenceObjPosition(obj))
            end
        end
    end
    -- a streamed-in Fence panel prompt marks the NPC position too
    for _, prompt in ipairs(S.prompts or {}) do
        local okP, p = pcall(function()
            local kind = prompt:GetAttribute("Kind")
            local panel = prompt:GetAttribute("Panel")
            local label = tostring(prompt.ObjectText or "") .. " " .. tostring(prompt.ActionText or "") .. " " .. tostring(prompt.Parent and prompt.Parent.Name or "")
            local isPanel = (kind == "Panel" and panel == "Fence") or (__VH.lower(tostring(panel or "")) == "fence")
            if not isPanel and (string.find(__VH.lower(label), "fence", 1, true) ~= nil) and (kind == "Panel" or string.find(__VH.lower(tostring(prompt.ActionText or "")), "sell", 1, true) or string.find(__VH.lower(tostring(prompt.ActionText or "")), "trade", 1, true)) then
                isPanel = true
            end
            if isPanel then return __VH.fenceObjPosition(prompt.Parent) end
            return nil
        end)
        if okP then add(p) end
    end
    if #points == 0 then
        local okM, sites = pcall(function()
            local map = Workspace:FindFirstChild("Map")
            local island = map and map:FindFirstChild("Island")
            return island and island:FindFirstChild("CitySites")
        end)
        if okM and sites then
            for _, c in ipairs(sites:GetChildren()) do
                if __VH.lower(tostring(c.Name)) == "fence" then add(__VH.fenceObjPosition(c)) end
            end
        end
    end
    if #points == 0 then
        -- last resort: bounded scan for any model/part named Fence so a moved
        -- harbor site in a game update still resolves
        local scanned = 0
        for _, d in ipairs(Workspace:GetDescendants()) do
            scanned = scanned + 1
            if scanned > 12000 then break end
            local okN, nm = pcall(function() return d.Name end)
            if okN and type(nm) == "string" and __VH.lower(nm) == "fence" then
                local p = __VH.fenceObjPosition(d)
                if p then add(p) end
            end
        end
    end
    return points
end

function __VH.getFencePoints(now)
    now = now or tick()
    if not S.fencePoints or #S.fencePoints == 0 or now - (S.fenceScanAt or 0) >= FENCE_SCAN_INTERVAL then
        S.fencePoints = __VH.collectFencePoints()
        S.fenceScanAt = now
    end
    return S.fencePoints
end
S.getFencePoints = __VH.getFencePoints

function __VH.nearestFenceDistance(pos, now)
    local best, bestD = nil, nil
    for _, p in ipairs(__VH.getFencePoints(now)) do
        local okD, d = pcall(function() return (p - pos).Magnitude end)
        if okD and d and (not bestD or d < bestD) then
            best, bestD = p, d
        end
    end
    return bestD, best
end

-- Returns count, known. known=false means the Store module or Bag key could
-- not be read, so callers must not treat 0 as "bag empty".
function __VH.readStoreBag(store)
    if not store then return 0, false end
    local ok, bag = pcall(store.Get, "Bag")
    if not ok then return 0, false end
    if type(bag) == "number" then return math.max(0, bag), true end
    if type(bag) == "table" then
        local n = 0
        for _ in pairs(bag) do n = n + 1 end
        return n, true
    end
    if bag == nil then return 0, false end
    return 0, true
end

function __VH.playerHasLoot(now)
    local bagVal = 0
    local okBag, bv = pcall(function() return S.getPlayerBagValue(LP) end)
    if okBag then bagVal = tonumber(bv) or 0 end
    if bagVal > 0 then return true, bagVal end
    local count, known = __VH.readStoreBag(__VH.rrStore())
    if known then return count > 0, bagVal end
    local char = LP.Character
    for _, holder in ipairs({ LP, char }) do
        if holder then
            local okA, attrs = pcall(function() return holder:GetAttributes() end)
            if okA and type(attrs) == "table" then
                for k, v in pairs(attrs) do
                    local lk = __VH.lower(tostring(k))
                    if type(v) == "number" and v > 0 and (string.find(lk, "bag", 1, true) or string.find(lk, "loot", 1, true) or string.find(lk, "carry", 1, true) or string.find(lk, "stolen", 1, true)) then
                        return true, bagVal
                    end
                    if type(v) == "table" and (string.find(lk, "bag", 1, true) or string.find(lk, "loot", 1, true)) and next(v) ~= nil then
                        return true, bagVal
                    end
                end
            end
        end
    end
    -- just grabbed loot and have not sold since
    local lastLoot = tonumber(S.lastLootAt) or 0
    local lastSell = tonumber(S.lastSellOkAt) or 0
    if lastLoot > 0 and now - lastLoot < 8 and lastSell < lastLoot then return true, bagVal end
    return false, bagVal
end
S.playerHasLoot = __VH.playerHasLoot

-- Normalise whatever the Action remote returns into (soldOk, earned, onTable).
function __VH.parseSellResult(res)
    if type(res) == "table" then
        local earned = tonumber(res.earned or res.Earned or res.money or res.cash or res.value) or 0
        local ok = (res.ok == true) or (res.success == true) or (res.Sold == true) or (res.sold == true)
            or earned > 0 or (res.table == true)
        if ok then return true, earned, (res.table == true or res.Table == true) end
        return false, earned, false
    end
    if res == true then return true, 0, false end
    if type(res) == "string" and string.find(string.lower(res), "sold", 1, true) then return true, 0, false end
    return false, 0, false
end

-- An unknown/invalid action name may be the only failure worth trying another
-- spelling for; gameplay failures like "not near fence" stop the attempt.
function __VH.actionResultHardFail(res)
    if res == nil then return true end
    if type(res) == "table" then
        local err = __VH.lower(tostring(res.err or res.error or res.message or ""))
        if err ~= "" and (string.find(err, "unknown", 1, true) or string.find(err, "invalid", 1, true)
            or string.find(err, "not found", 1, true) or string.find(err, "no such", 1, true)) then
            return true
        end
    end
    return false
end

local FENCE_SELL_ACTIONS = { "Fence.Sell", "Fence.SellAll", "FenceSell", "Sell" }

function __VH.invokeFenceSell(action)
    if not action then return false, nil, nil end
    if type(action.InvokeServer) == "function" then
        local lastRes = nil
        for _, name in ipairs(FENCE_SELL_ACTIONS) do
            local ok, res = pcall(function() return action:InvokeServer(name) end)
            if ok then
                lastRes = res
                if not __VH.actionResultHardFail(res) then return true, res, name end
            end
        end
        return lastRes ~= nil, lastRes, FENCE_SELL_ACTIONS[1]
    elseif type(action.FireServer) == "function" then
        for _, name in ipairs(FENCE_SELL_ACTIONS) do
            local ok = pcall(function() action:FireServer(name) end)
            if ok then return true, nil, name end
        end
    end
    return false, nil, nil
end

function __VH.fencePanelPromptNear(pos)
    local best, bestD = nil, math.huge
    for _, prompt in ipairs(S.prompts or {}) do
        if prompt and prompt.Parent and prompt.Enabled ~= false then
            local okInfo, info = pcall(function()
                local kind = prompt:GetAttribute("Kind")
                local panel = prompt:GetAttribute("Panel")
                local label = __VH.lower(tostring(prompt.ObjectText or "") .. " " .. tostring(prompt.ActionText or "") .. " " .. tostring(prompt.Parent and prompt.Parent.Name or ""))
                if kind == "Panel" and (panel == "Fence" or __VH.lower(tostring(panel or "")) == "fence") then return true end
                if string.find(label, "fence", 1, true) and (string.find(label, "sell", 1, true) or string.find(label, "trade", 1, true)) then return true end
                return false
            end)
            if okInfo and info then
                local pp = __VH.fenceObjPosition(prompt.Parent)
                if pp then
                    local okD, d = pcall(function() return (pp - pos).Magnitude end)
                    if okD and d and d < bestD then best, bestD = prompt, d end
                end
            end
        end
    end
    return best, bestD
end

function __VH.autoSellStep(now)
    if not C.autoSell then return end
    now = now or tick()
    if now < (S.autoSellNextAt or 0) then return end
    local char, hum, root = __VH.getChar()
    if not (char and hum and root) or hum.Health <= 0 then return end
    local hasLoot, bagVal = __VH.playerHasLoot(now)
    if not hasLoot then return end
    local dist = __VH.nearestFenceDistance(root.Position, now)
    local near = dist ~= nil and dist <= AUTOSELL_RANGE
    if dist and not near then return end
    local minSell = tonumber(C.autoSellMin) or 0
    if minSell > 0 and bagVal > 0 and bagVal < minSell then return end
    local action = __VH.rrRemote("Action")
    if not near and not action then return end
    S.autoSellNextAt = now + AUTOSELL_FAIL_INTERVAL
    local invoked, res, actionName = false, nil, nil
    if action then invoked, res, actionName = __VH.invokeFenceSell(action) end
    if invoked then
        if type(action.InvokeServer) == "function" then
            local okInfo, info = pcall(function() return action:InvokeServer("Fence.Info") end)
            if okInfo and type(info) == "table" then S.fenceInfo = info end
        end
        local sold, earned, onTable = false, 0, false
        if res ~= nil then
            sold, earned, onTable = __VH.parseSellResult(res)
        else
            -- RemoteEvent fire-and-forget: the server owns the sale; retry on the normal interval
            sold = true
        end
        if sold then
            S.autoSellNextAt = now + AUTOSELL_INTERVAL
            S.lastSellOkAt = now
            S.autoSellLast = { ok = true, earned = earned, table = onTable, action = actionName, at = now }
            if earned > 0 or onTable then
                local msg = "auto sell: +$" .. tostring(earned)
                if onTable then msg = msg .. " (cash on the fence table)" end
                __VH.toast(msg)
            end
        else
            local err = type(res) == "table" and (res.err or res.error or res.message) or (type(res) == "string" and res or "failed")
            S.autoSellLast = { ok = false, err = tostring(err), action = actionName, at = now }
        end
        return
    end
    -- Action missing/failed: use the real Fence panel prompt when close enough
    local panelPrompt, panelDist = __VH.fencePanelPromptNear(root.Position)
    if panelPrompt and panelDist and panelDist <= AUTOSELL_RANGE + 4 then
        if __VH.firePrompt(panelPrompt) then
            S.autoSellNextAt = now + AUTOSELL_INTERVAL
            S.lastSellOkAt = now
            S.autoSellLast = { ok = true, earned = 0, via = "panel", at = now }
            return
        end
    end
    S.autoSellLast = { ok = false, err = action and "action failed" or "no action remote", at = now }
end
S.autoSellStep = __VH.autoSellStep

-- ============================================================
-- FENCE WAYPOINT (on-screen arrow + FENCE label while carrying loot)
-- ============================================================
S.fenceWp = S.fenceWp or { ready = false }

function __VH.fenceWpHide(wp)
    if not wp then return end
    for _, k in ipairs({ "chevA", "chevB", "tip", "label", "dist" }) do
        local obj = wp[k]
        if obj then pcall(function() obj.Visible = false end) end
    end
    wp.shown = false
end

function __VH.fenceWpEnsure()
    local wp = S.fenceWp
    if wp.ready then return wp end
    wp.chevA = __VH.newObj("Line")
    wp.chevB = __VH.newObj("Line")
    wp.tip = __VH.newObj("Square")
    wp.label = __VH.newObj("Text")
    wp.dist = __VH.newObj("Text")
    if wp.tip then
        pcall(function()
            wp.tip.Filled = true
            wp.tip.Color = Color3.fromRGB(70, 255, 140)
        end)
    end
    for _, k in ipairs({ "chevA", "chevB" }) do
        if wp[k] then
            pcall(function()
                wp[k].Thickness = 2.5
                wp[k].Color = Color3.fromRGB(70, 255, 140)
            end)
        end
    end
    if wp.label then
        pcall(function()
            wp.label.Size = 14
            wp.label.Center = true
            wp.label.Outline = true
            wp.label.OutlineColor = Color3.new(0, 0, 0)
            wp.label.Color = Color3.fromRGB(70, 255, 140)
            wp.label.Text = "FENCE"
        end)
    end
    if wp.dist then
        pcall(function()
            wp.dist.Size = 12
            wp.dist.Center = true
            wp.dist.Outline = true
            wp.dist.OutlineColor = Color3.new(0, 0, 0)
            wp.dist.Color = Color3.fromRGB(240, 245, 235)
        end)
    end
    wp.ready = true
    return wp
end
S.fenceWpEnsure = __VH.fenceWpEnsure

function S.updateFenceWaypoint(cam)
    local wp = S.fenceWp or __VH.fenceWpEnsure()
    if not cam then __VH.fenceWpHide(wp); return end
    local now = tick()
    if C.fenceWaypoint == false or not __VH.playerHasLoot(now) then
        if wp.shown then __VH.fenceWpHide(wp) end
        return
    end
    local _, _, root = __VH.getChar()
    local origin = (root and root.Position) or cam.CFrame.Position
    local dist, target = __VH.nearestFenceDistance(origin, now)
    if not target then
        if wp.shown then __VH.fenceWpHide(wp) end
        return
    end
    S.nearestFencePoint = target
    S.nearestFenceDist = dist
    local vp = cam.ViewportSize
    if not vp or vp.X <= 0 or vp.Y <= 0 then __VH.fenceWpHide(wp); return end
    local worldPos = target + Vector3.new(0, 2.6, 0)
    local sp, onScreen = cam:WorldToViewportPoint(worldPos)
    local sx, sy = sp.X, sp.Y
    local onViewport = onScreen and sp.Z > 0.1 and sx > 20 and sx < vp.X - 20 and sy > 30 and sy < vp.Y - 20
    local distText = tostring(math.floor((tonumber(dist) or 0) + 0.5)) .. "m"
    if onViewport then
        pcall(function()
            if wp.chevA then wp.chevA.From = Vector2.new(sx - 14, sy - 30); wp.chevA.To = Vector2.new(sx, sy - 12); wp.chevA.Visible = true end
            if wp.chevB then wp.chevB.From = Vector2.new(sx + 14, sy - 30); wp.chevB.To = Vector2.new(sx, sy - 12); wp.chevB.Visible = true end
            if wp.tip then wp.tip.Position = Vector2.new(sx - 4, sy - 10); wp.tip.Size = Vector2.new(8, 8); wp.tip.Visible = true end
            if wp.label then wp.label.Position = Vector2.new(__VH.clamp(sx, 48, vp.X - 48), math.max(16, sy - 58)); wp.label.Text = "FENCE"; wp.label.Visible = true end
            if wp.dist then wp.dist.Text = distText; wp.dist.Position = Vector2.new(__VH.clamp(sx, 48, vp.X - 48), math.max(32, sy - 42)); wp.dist.Visible = true end
        end)
    else
        local rel = target - cam.CFrame.Position
        local right = cam.CFrame.RightVector or Vector3.new(1, 0, 0)
        local up = cam.CFrame.UpVector or Vector3.new(0, 1, 0)
        local dx = rel:Dot(right)
        local dy = -rel:Dot(up)
        local mag = math.sqrt(dx * dx + dy * dy)
        if mag < 0.001 or (sp.Z <= 0.1) then dx, dy = 0, 1 else dx, dy = dx / mag, dy / mag end
        local ccx, ccy = vp.X * 0.5, vp.Y * 0.5
        local hx = math.max(ccx - 46, 30)
        local hy = math.max(ccy - 54, 30)
        local tx = math.abs(dx) > 1e-4 and (hx / math.abs(dx)) or math.huge
        local ty = math.abs(dy) > 1e-4 and (hy / math.abs(dy)) or math.huge
        local sc = math.min(tx, ty)
        local px, py = ccx + dx * sc, ccy + dy * sc
        local perpX, perpY = -dy, dx
        local apexX, apexY = px + dx * 18, py + dy * 18
        local baseX, baseY = px + dx * 2, py + dy * 2
        local wingLX, wingLY = baseX + perpX * 11, baseY + perpY * 11
        local wingRX, wingRY = baseX - perpX * 11, baseY - perpY * 11
        local labelX = __VH.clamp(px - dx * 26, 48, vp.X - 48)
        local labelY = __VH.clamp(py - dy * 26 - 10, 16, vp.Y - 30)
        pcall(function()
            if wp.chevA then wp.chevA.From = Vector2.new(wingLX, wingLY); wp.chevA.To = Vector2.new(apexX, apexY); wp.chevA.Visible = true end
            if wp.chevB then wp.chevB.From = Vector2.new(wingRX, wingRY); wp.chevB.To = Vector2.new(apexX, apexY); wp.chevB.Visible = true end
            if wp.tip then wp.tip.Position = Vector2.new(apexX - 4, apexY - 4); wp.tip.Size = Vector2.new(8, 8); wp.tip.Visible = true end
            if wp.label then wp.label.Position = Vector2.new(labelX, labelY); wp.label.Text = "FENCE"; wp.label.Visible = true end
            if wp.dist then wp.dist.Text = distText; wp.dist.Position = Vector2.new(labelX, math.min(vp.Y - 16, labelY + 16)); wp.dist.Visible = true end
        end)
    end
    wp.shown = true
end

function S.hideFenceWaypoint()
    if S.fenceWp then __VH.fenceWpHide(S.fenceWp) end
end

-- Smart Auto Kill target selection. Ignores camera FOV / visibleOnly, always
-- aims at the head, and never targets a player who is dead, marked done
-- (150 confirmed damage / Down / KillFeed), blacklisted, in a Green safezone,
-- or skipped as a Civilian unless they are the chosen priority target.
-- Smart score: visibility (cover adds +120), low HP, low Armor, shots-to-kill,
-- facing you, firing at you (FireFx), distance, and a small bag-value nudge.
-- Sticky lock keeps the live target unless another beats it by > 20, or when
-- pending shots are already in flight at the live target.
local AUTO_KILL_SWITCH_MARGIN = 20
function __VH.autoKillWeaponDamage()
    local _, _, def, stats = __VH.rrEquipped()
    local dmg = 25
    if def then
        dmg = math.max(tonumber(def.Damage) or 25, 1) * math.max(tonumber(def.Pellets) or 1, 1)
        if stats and type(stats.Weapon) == "table" and stats.Weapon.Pellets then
            dmg = math.max(tonumber(def.Damage) or 25, 1) * math.max(tonumber(stats.Weapon.Pellets) or 1, 1)
        end
    end
    if dmg <= 0 then dmg = 25 end
    return dmg
end

function __VH.autoKillTargetRecord(plr, lpos, eyePos)
    local ok, tchar, thum, troot, thead = __VH.validTarget(plr)
    if not ok or S.isBlacklisted(plr) then return nil end
    if S.rageIsDone and S.rageIsDone(plr, tchar) then return nil end
    local delta = troot.Position - lpos
    local d = delta.Magnitude
    local part = tchar:FindFirstChild("Head") or __VH.getAimPoint(tchar) or thead
    if not part then return nil end
    local hp = tonumber(thum.Health) or 0
    local maxHp = math.max(tonumber(thum.MaxHealth) or 100, 1)
    local hpPct = __VH.clamp(hp / maxHp, 0, 1)
    local armor = 0
    local okArmor, armVal = pcall(function() return S.getPlayerArmor(plr, tchar) end)
    if okArmor then armor = tonumber(armVal) or 0 end
    local facing = false
    if d > 0.1 and d < 160 then
        local look = troot.CFrame and troot.CFrame.LookVector
        if look then
            local okDot, dot = pcall(function() return look:Dot((-delta).Unit) end)
            facing = (okDot and dot or 0) > 0.55
        end
    end
    local isShooter = false
    if ROLE_PROBE and ROLE_PROBE.isShooter then
        local okS, sv = pcall(ROLE_PROBE.isShooter, plr, tchar)
        isShooter = okS and sv == true
    end
    local bagVal = 0
    local okBag, bv = pcall(function() return S.getPlayerBagValue(plr) end)
    if okBag then bagVal = tonumber(bv) or 0 end
    local visible = true
    if eyePos then
        local okLos, los = pcall(__VH.hasLineOfSight, eyePos, part.Position, { LP.Character, tchar })
        visible = (okLos and los == true)
    end
    return {
        plr = plr, char = tchar, hum = thum, root = troot, head = thead, part = part,
        dist = d, pos = part.Position, hp = hp, hpPct = hpPct, armor = armor,
        facing = facing, shooter = isShooter, bagVal = bagVal, visible = visible,
    }
end

function __VH.autoKillScore(rec, mode, isPriority, wDmg)
    if isPriority then return -1000 end
    local d = rec.dist
    if mode == "Nearest" then
        return d + (rec.visible and 0 or 80)
    elseif mode == "Lowest HP" then
        return rec.hpPct * 1000 + d * 0.01 + (rec.visible and 0 or 80)
    elseif mode == "Highest Bag" then
        return -rec.bagVal + d * 0.001 + (rec.visible and 0 or 80)
    elseif mode == "Shooter" then
        return (rec.shooter and 0 or 100000) + d + rec.hpPct * 10 + (rec.visible and 0 or 80)
    end
    local shots = math.max(1, math.ceil((rec.hp + rec.armor) / math.max(wDmg or 25, 1)))
    local score = d * 0.55 + shots * 9 + (1 - rec.hpPct) * 28 + rec.armor * 0.35
    if rec.facing then score = score - 22 end
    if rec.shooter then score = score - 55 end
    score = score - math.min(rec.bagVal, 5000) * 0.004
    if not rec.visible then score = score + 120 end
    return score
end

function __VH.getAutoKillTarget()
    local range = tonumber(C.autoKillRange) or 180
    local _, _, lroot = __VH.getChar()
    if not lroot then return nil end
    local lpos = lroot.Position
    local eyePos = lpos + Vector3.new(0, 1.5, 0)
    local priority = S.priorityTarget
    local mode = C.targetPriority or "Smart"
    local sticky = C.autoKillSticky ~= false
    local wDmg = __VH.autoKillWeaponDamage()
    local now = tick()
    local prevPlr = (S.AK and (S.AK.lockPlr or S.AK.target)) or nil
    local prev = nil
    local prevScore = nil
    if prevPlr and prevPlr.Parent and prevPlr ~= LP then
        prev = __VH.autoKillTargetRecord(prevPlr, lpos, eyePos)
        if prev then
            local isPriority = prevPlr == priority
            local allowed = isPriority or not __VH.skipCivilian(prevPlr)
            if not allowed or (not isPriority and prev.dist > range) then prev = nil end
        end
        if prev then prevScore = __VH.autoKillScore(prev, mode, prevPlr == priority, wDmg) end
    end
    -- Locked mode keeps the live target until it dies / is done / leaves range
    if mode == "Locked" and prev then return prev end
    local best, bestScore = nil, math.huge
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP then
            local isPriority = plr == priority
            local rec = __VH.autoKillTargetRecord(plr, lpos, eyePos)
            if rec and (isPriority or not __VH.skipCivilian(plr)) and (isPriority or rec.dist <= range) then
                local score = __VH.autoKillScore(rec, mode, isPriority, wDmg)
                rec.score = score
                if score < bestScore then
                    bestScore = score
                    best = rec
                end
            end
        end
    end
    if not best then
        if prev and sticky then return prev end
        return nil
    end
    if prev and prev.plr ~= best.plr then
        local pending = S.rageShots and S.rageShots[prev.plr]
        local pendingLive = pending and (tonumber(pending.count) or 0) > 0
            and (now - (tonumber(pending.at) or 0)) <= (S.RAGE_CONFIRM_WINDOW or 0.65)
            and (pending.char == nil or pending.char == prev.char)
        if sticky and (pendingLive or (prevScore and prevScore <= bestScore + AUTO_KILL_SWITCH_MARGIN)) then
            prev.score = prevScore
            return prev
        end
    end
    if prev and prev.plr == best.plr then best.score = prevScore or best.score end
    return best
end

function __VH.autoKillClear()
    AK.target = nil
    if S.AK then S.AK.lockPlr = nil end
    S.autoKillTarget = nil
end

function __VH.autoKillStep(dt)
    if not C.autoKill then __VH.autoKillClear(); return end
    if not __VH.rrGunReady() then __VH.autoKillClear(); return end
    local char, hum, root = __VH.getChar()
    if not (char and hum and root) or hum.Health <= 0 then __VH.autoKillClear(); return end
    -- up to 3 picks per frame so a target that just died or reached 150 damage
    -- hands off to the next player immediately instead of next frame
    for attempt = 1, 3 do
        local target = __VH.getAutoKillTarget()
        if not target then __VH.autoKillClear(); break end
        if target.plr and S.isBlacklisted(target.plr) then __VH.autoKillClear(); break end
        AK.target = target.plr
        S.AK.lockPlr = target.plr
        S.autoKillTarget = target
        local aimPart = target.part or target.char:FindFirstChild("Head") or __VH.getAimPoint(target.char) or target.head
        local aimBase = aimPart and aimPart.Position or target.pos
        local aimPos = aimPart and S.resolveAimPosition(target.char, aimPart, aimBase) or aimBase
        target.part = aimPart
        target.pos = aimPos
        local fired, reason = __VH.rrFireAt(target.char, aimPos, { smart = true, aimPart = aimPart })
        if fired then
            S.lastAimFire = tick()
            S.lastAimTarget = target.plr
            break
        end
        if reason == "empty" then
            if C.autoReload then __VH.rrRequestReload() end
            break
        elseif reason == "done" or reason == "dead" then
            if target.plr and S.rageMarkDone then pcall(S.rageMarkDone, target.plr, target.char, reason) end
            AK.target = nil
            S.AK.lockPlr = nil
            S.autoKillTarget = nil
            -- loop again to pick the next live target in the same frame
        else
            -- rate / pending / reloading / blocked / protected / range: hold aim, no ammo spent
            break
        end
    end
end

S.getAutoKillTarget = __VH.getAutoKillTarget
S.runAimbot = __VH.runAimbot
S.autoKillStep = __VH.autoKillStep
S.autoLootStep = __VH.autoLootStep
S.collectPromptsAround = __VH.collectPromptsAround

-- ============================================================
-- MOVEMENT: SPINBOT, SPEED, JUMP, NOCLIP, FLY
-- ============================================================
S.noclipOriginal = setmetatable({}, { __mode = "k" })
S.noclipActive = false
S.flyActive = false
S.spinWasOn = false
S.speedWasOn = false
S.jumpWasOn = false
local FLY_STEALTH_CAP = 20
S.FLY_STEALTH_CAP = FLY_STEALTH_CAP
-- Server-side movement audits mostly look for sustained speeds or jumps above
-- ordinary humanoid/car limits. Every runtime path clamps to these caps even
-- when a saved config or slider carries a higher number.
local MOVEMENT_SAFE = {
    walkSpeed = 24,
    jumpPower = 60,
    spinSpeed = 360,
    flySpeed = FLY_STEALTH_CAP,
    carFlySpeed = 30,
    carFlyVertical = 12,
    jumpCooldown = 0.30,
}
S.MOVEMENT_SAFE = MOVEMENT_SAFE

function __VH.noclipEligibleParts(char, includeTools)
    local list = {}
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BasePart") then
            local inTool = d:FindFirstAncestorOfClass("Tool") ~= nil
            local inAcc = d:FindFirstAncestorOfClass("Accessory") ~= nil
            if includeTools or (not inTool and not inAcc) then
                list[#list + 1] = d
            end
        end
    end
    return list
end

function __VH.noclipRestoreAll()
    for part, orig in pairs(S.noclipOriginal or {}) do
        if part and part.Parent then
            pcall(function() part.CanCollide = orig end)
        end
    end
    S.noclipOriginal = setmetatable({}, { __mode = "k" })
    S.noclipPhased = setmetatable({}, { __mode = "k" })
    S.noclipChar = nil
    S.noclipPhasedNow = false
end

-- Classic noclip (Smart Noclip off): every BasePart non-colliding while armed.
function __VH.setNoclip(enabled)
    local char = __VH.getChar()
    if not char then return end
    S.noclipOriginal = S.noclipOriginal or setmetatable({}, { __mode = "k" })
    S.noclipPhased = S.noclipPhased or setmetatable({}, { __mode = "k" })
    if S.noclipChar and S.noclipChar ~= char then __VH.noclipRestoreAll() end
    if not enabled then __VH.noclipRestoreAll(); return end
    if C.noclipSmart ~= false then return end
    S.noclipChar = char
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BasePart") then
            if S.noclipOriginal[d] == nil then S.noclipOriginal[d] = d.CanCollide end
            if d.CanCollide then pcall(function() d.CanCollide = false end) end
        end
    end
end

function __VH.getMoveKeys()
    local move = Vector3.zero
    local vertical = 0
    if UserInputService:GetFocusedTextBox() then
        return move, vertical
    end
    local cam = Workspace.CurrentCamera or Cam
    if not cam then return move, vertical end
    local look = cam.CFrame.LookVector
    local flat = Vector3.new(look.X, 0, look.Z)
    if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, -1) else flat = flat.Unit end
    local rightRaw = cam.CFrame.RightVector
    local right = Vector3.new(rightRaw.X, 0, rightRaw.Z)
    if right.Magnitude < 0.01 then right = Vector3.new(1, 0, 0) else right = right.Unit end
    if UserInputService:IsKeyDown(Enum.KeyCode.W) then move = move + flat end
    if UserInputService:IsKeyDown(Enum.KeyCode.S) then move = move - flat end
    if UserInputService:IsKeyDown(Enum.KeyCode.D) then move = move + right end
    if UserInputService:IsKeyDown(Enum.KeyCode.A) then move = move - right end
    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then vertical = vertical + 1 end
    if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.C) then vertical = vertical - 1 end
    -- touch devices: thumbstick sets Humanoid.MoveDirection; use it for fly
    if IS_TOUCH and move.Magnitude < 0.01 then
        local _, hum = __VH.getChar()
        if hum then
            local okM, md = pcall(function() return hum.MoveDirection end)
            if okM and md and md.Magnitude > 0.05 then
                local m = Vector3.new(md.X, 0, md.Z)
                if m.Magnitude > 0.01 then
                    m = m.Unit
                    move = flat * m:Dot(flat) + right * m:Dot(right)
                end
            end
        end
    end
    if IS_TOUCH and S.touchVertical and S.touchVertical ~= 0 then
        vertical = tonumber(S.touchVertical) or vertical
    end
    return move, vertical
end

function __VH.noclipOverlapParams(char)
    local params = OverlapParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local ignore = {}
    if char then ignore[#ignore + 1] = char end
    for _, name in ipairs({ "Effects", "Loot", "Zones" }) do
        local obj = Workspace:FindFirstChild(name)
        if obj then ignore[#ignore + 1] = obj end
    end
    params.FilterDescendantsInstances = ignore
    params.MaxParts = 40
    return params
end

function __VH.noclipPartBlocks(part)
    if not part or not part.Parent then return false end
    if __VH.hasWaterWord(part) then return false end
    local okT, isT = pcall(function() return part:IsA("Terrain") end)
    if okT and isT then return false end
    local okC, cc = pcall(function() return part.CanCollide end)
    return okC and cc ~= false
end

-- Smart Noclip: only phases body parts while geometry overlaps the torso or
-- sits directly ahead along movement; restores original CanCollide on open
-- ground, when still next to nothing, on respawn, or when toggled off. Tools
-- and accessories are never touched.
-- Ground probe + guard shared by Smart Noclip and Smart Fly: finds the world
-- floor under the root and never lets the character sink below it (no
-- underground, no void fall). The last known floor is kept as a fallback.
function __VH.rrGroundProbe(char, root)
    if not (char and root) then return nil, nil end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local ignore = { char }
    for _, name in ipairs({ "Effects", "Loot", "Zones" }) do
        local obj = Workspace:FindFirstChild(name)
        if obj then ignore[#ignore + 1] = obj end
    end
    params.FilterDescendantsInstances = ignore
    params.IgnoreWater = true
    local from = root.Position + Vector3.new(0, 4, 0)
    local ok, hit = pcall(function() return Workspace:Raycast(from, Vector3.new(0, -600, 0), params) end)
    if ok and hit and hit.Instance then
        return hit.Position.Y, hit.Instance
    end
    return nil, nil
end

function __VH.rrGroundGuard(char, hum, root, clearance)
    if not (char and hum and root) then return false end
    clearance = clearance or 2.9
    local floorY = __VH.rrGroundProbe(char, root)
    local rootY = root.Position.Y
    if floorY then
        local gap = rootY - floorY
        if gap >= -1 and gap <= 14 then S.lastSafeGroundY = floorY end
    else
        floorY = S.lastSafeGroundY
    end
    if not floorY then
        floorY = (tonumber(Workspace.FallenPartsDestroyHeight) or -500) + 40
    end
    local minY = floorY + clearance
    if rootY < minY then
        local lift = minY - rootY + 0.05
        pcall(function() root.CFrame = root.CFrame + Vector3.new(0, lift, 0) end)
        local vel = root.AssemblyLinearVelocity
        if vel and vel.Y < 0 then
            pcall(function() root.AssemblyLinearVelocity = Vector3.new(vel.X, 0, vel.Z) end)
        end
        return true
    end
    return false
end

function __VH.smartNoclipStep(char, hum, root, dt)
    S.noclipOriginal = S.noclipOriginal or setmetatable({}, { __mode = "k" })
    S.noclipPhased = S.noclipPhased or setmetatable({}, { __mode = "k" })
    if S.noclipChar and S.noclipChar ~= char then __VH.noclipRestoreAll() end
    S.noclipChar = char
    if not root then return end
    local needPhase = false
    -- 1. overlapping solid geometry around torso / upper legs (above ground)
    if Workspace.GetPartBoundsInBox then
        local okO, hits = pcall(function()
            return Workspace:GetPartBoundsInBox(root.CFrame + Vector3.new(0, 1.0, 0), Vector3.new(4.6, 3.6, 4.6), __VH.noclipOverlapParams(char))
        end)
        if okO and type(hits) == "table" then
            for _, h in ipairs(hits) do
                if __VH.noclipPartBlocks(h) then
                    needPhase = true
                    break
                end
            end
        end
    end
    -- 2. wall directly ahead along current movement / velocity
    if not needPhase then
        local move = __VH.getMoveKeys()
        local dir = Vector3.new(move.X, 0, move.Z)
        if dir.Magnitude < 0.05 then
            local vel = root.AssemblyLinearVelocity or root.Velocity
            if vel then dir = Vector3.new(vel.X, 0, vel.Z) end
        end
        if dir.Magnitude > 0.2 then
            dir = dir.Unit
            local from = root.Position + Vector3.new(0, 1.2, 0)
            local okR, hit = pcall(function()
                local params = RaycastParams.new()
                params.FilterType = Enum.RaycastFilterType.Exclude
                local ignore = { char }
                params.FilterDescendantsInstances = ignore
                params.IgnoreWater = true
                return Workspace:Raycast(from, dir * 3.4, params)
            end)
            if okR and hit and hit.Instance and hit.Instance:IsA("BasePart") and __VH.noclipPartBlocks(hit.Instance) then
                needPhase = true
            end
        end
    end
    if needPhase then
        for _, part in ipairs(__VH.noclipEligibleParts(char, false)) do
            if part.CanCollide then
                if S.noclipOriginal[part] == nil then S.noclipOriginal[part] = true end
                pcall(function() part.CanCollide = false end)
                S.noclipPhased[part] = true
            end
        end
        S.noclipPhasedNow = true
    else
        for part in pairs(S.noclipPhased) do
            local orig = S.noclipOriginal[part]
            if part and part.Parent then pcall(function() part.CanCollide = orig == true end) end
            S.noclipOriginal[part] = nil
            S.noclipPhased[part] = nil
        end
        S.noclipPhasedNow = false
    end
end

function __VH.movementRuntime(dt)
    local char, hum, root = __VH.getChar()
    if char and hum and root then
        -- spinbot: absolute yaw lock works while walking, sprinting and jumping
        if C.spinbot and hum.Health > 0 and not hum.Sit then
            if not S.spinWasOn then
                S.spinWasOn = true
                local lv = root.CFrame.LookVector
                S.spinAngle = math.atan2(-(lv.X or 0), -(lv.Z or -1))
            end
            pcall(function() hum.AutoRotate = false end)
            local speed = __VH.clamp(tonumber(C.spinSpeed) or MOVEMENT_SAFE.spinSpeed, 90, MOVEMENT_SAFE.spinSpeed)
            S.spinAngle = (S.spinAngle or 0) + math.rad(speed) * dt
            local pos = root.Position
            local vel = root.AssemblyLinearVelocity
            pcall(function()
                root.CFrame = CFrame.new(pos) * CFrame.Angles(0, S.spinAngle, 0)
                root.AssemblyLinearVelocity = vel
                root.AssemblyAngularVelocity = Vector3.zero
            end)
        elseif S.spinWasOn then
            pcall(function() hum.AutoRotate = true end)
            S.spinWasOn = false
        end

        -- walk speed, clamped under the movement audit and restored when off
        if C.speedEnabled then
            if not S.speedWasOn or S.speedChar ~= char then
                S.speedWasOn = true
                S.speedChar = char
                S.speedOriginal = hum.WalkSpeed
                S.speedApplied = nil
            end
            local want = __VH.clamp(tonumber(C.walkSpeed) or 16, 8, MOVEMENT_SAFE.walkSpeed)
            if S.speedApplied ~= want or hum.WalkSpeed ~= want then
                hum.WalkSpeed = want
                S.speedApplied = want
            end
        elseif S.speedWasOn then
            pcall(function() hum.WalkSpeed = tonumber(S.speedOriginal) or 16 end)
            S.speedWasOn = false
            S.speedChar = nil
            S.speedApplied = nil
        end

        -- jump power, clamped so custom values cannot ask for impossible jumps
        if C.jumpEnabled then
            if not S.jumpWasOn or S.jumpChar ~= char then
                S.jumpWasOn = true
                S.jumpChar = char
                S.jumpOriginal = {
                    useJumpPower = hum.UseJumpPower,
                    jumpPower = hum.JumpPower,
                    jumpHeight = hum.JumpHeight,
                }
                S.jumpApplied = nil
            end
            local wantJ = __VH.clamp(tonumber(C.jumpPower) or 50, 20, MOVEMENT_SAFE.jumpPower)
            if S.jumpApplied ~= wantJ or hum.UseJumpPower ~= true or hum.JumpPower ~= wantJ then
                hum.UseJumpPower = true
                hum.JumpPower = wantJ
                S.jumpApplied = wantJ
            end
        elseif S.jumpWasOn then
            local orig = S.jumpOriginal or {}
            pcall(function()
                hum.UseJumpPower = orig.useJumpPower == true
                hum.JumpPower = tonumber(orig.jumpPower) or 50
                if orig.jumpHeight then hum.JumpHeight = orig.jumpHeight end
            end)
            S.jumpWasOn = false
            S.jumpChar = nil
            S.jumpApplied = nil
        end
    end

    -- noclip: classic (all parts non-colliding) or Smart Noclip (phase body
    -- parts only while overlapping / approaching geometry, solid on open ground)
    if C.noclip and char and hum and hum.Health > 0 then
        if C.noclipSmart ~= false then
            __VH.smartNoclipStep(char, hum, root, dt)
        else
            __VH.setNoclip(true)
        end
        -- floor guard: phased/non-colliding body never sinks through the floor
        __VH.rrGroundGuard(char, hum, root, 2.9)
        S.noclipActive = true
    elseif S.noclipActive then
        __VH.setNoclip(false)
        S.noclipActive = false
    end

    -- character fly: velocity-only mover. No PlatformStand, no state override
    -- and no CFrame teleport, with total speed clamped to the safe cap so the
    -- server sees ordinary short-interval physics replication.
    if C.fly and char and hum and root and hum.Health > 0 and not hum.Sit then
        if not S.flyActive then
            S.flyActive = true
            pcall(function() hum.PlatformStand = false end)
        end
        local move, vertical = __VH.getMoveKeys()
        local speed = __VH.clamp(tonumber(C.flySpeed) or FLY_STEALTH_CAP, 4, FLY_STEALTH_CAP)
        local flat = Vector3.new(move.X, 0, move.Z)
        if flat.Magnitude > 1 then flat = flat.Unit end
        local verticalRate = speed * 0.55
        local drive = flat * speed + Vector3.new(0, (tonumber(vertical) or 0) * verticalRate, 0)
        if drive.Magnitude > FLY_STEALTH_CAP then drive = drive.Unit * FLY_STEALTH_CAP end
        local grav = tonumber(Workspace.Gravity) or 196.2
        if C.flySmart ~= false then
            local hasInput = flat.Magnitude > 0.05 or math.abs(tonumber(vertical) or 0) > 0.05
            -- floor probe: clamp descent at ground clearance so up/down flight
            -- never pushes the character underground or through the map
            local rawFloor = __VH.rrGroundProbe(char, root) or S.lastSafeGroundY
            local floorY = rawFloor
            if not floorY then
                floorY = (tonumber(Workspace.FallenPartsDestroyHeight) or -500) + 40
            end
            local minY = floorY + 2.9
            local vel = root.AssemblyLinearVelocity
            if vel.Magnitude > FLY_STEALTH_CAP * 2.5 then
                -- launch / ragdoll spike: clamp instead of lerping from it
                vel = vel.Unit * FLY_STEALTH_CAP
            end
            local desired = drive
            if root.Position.Y <= minY + 0.05 and desired.Y < 0 then
                desired = Vector3.new(desired.X, 0, desired.Z)
            end
            if C.voidProtect then
                local p = root.Position
                if p and p.Y + vel.Y * dt < minY and desired.Y < 0 then
                    desired = Vector3.new(desired.X, 0, desired.Z)
                end
            end
            -- cancel one gravity step, then ease toward the drive velocity so
            -- there is inertia on start/stop and a stable hover with no input
            local base = vel + Vector3.new(0, grav * dt, 0)
            local alpha = 1 - math.exp(-dt * (hasInput and 10 or 7))
            local nextVel = base:Lerp(desired, alpha)
            if nextVel.Magnitude > FLY_STEALTH_CAP then
                nextVel = nextVel.Unit * FLY_STEALTH_CAP
            end
            -- grounded landing: no downward speed below floor clearance
            if root.Position.Y + nextVel.Y * dt < minY then
                if root.Position.Y < minY then
                    pcall(function() root.CFrame = root.CFrame + Vector3.new(0, minY - root.Position.Y + 0.02, 0) end)
                end
                if nextVel.Y < 0 then nextVel = Vector3.new(nextVel.X, 0, nextVel.Z) end
            end
            root.AssemblyLinearVelocity = nextVel
            root.AssemblyAngularVelocity = Vector3.zero
        else
            local vel = drive + Vector3.new(0, grav * dt, 0)
            if vel.Magnitude > FLY_STEALTH_CAP then
                vel = vel.Unit * FLY_STEALTH_CAP
            end
            root.AssemblyLinearVelocity = vel
            root.AssemblyAngularVelocity = Vector3.zero
        end
    elseif S.flyActive then
        S.flyActive = false
    end
end

function __VH.carFlyRuntime(dt)
    if not C.carFly then
        S.carFlyActive = false
        return
    end
    local vehicle, seat, char, hum = __VH.getSeatedVehicle()
    if not (vehicle and seat) then
        S.carFlyActive = false
        return
    end
    if UserInputService:GetFocusedTextBox() then return end
    local anchor = vehicle.PrimaryPart or seat
    if not anchor then return end
    S.carFlyActive = true
    local move, vertical = __VH.getMoveKeys()
    if move.Magnitude < 0.01 and vertical == 0 then
        -- no keys: let the car settle with normal physics instead of freezing
        -- or teleporting the model, which movement audits treat as flight.
        return
    end
    local speed = __VH.clamp(tonumber(C.carFlySpeed) or MOVEMENT_SAFE.carFlySpeed, 5, MOVEMENT_SAFE.carFlySpeed)
    local vSpeed = __VH.clamp(tonumber(C.carFlyVertical) or MOVEMENT_SAFE.carFlyVertical, 2, MOVEMENT_SAFE.carFlyVertical)
    local flat = Vector3.new(move.X, 0, move.Z)
    if flat.Magnitude > 1 then flat = flat.Unit end
    local drive = flat * speed + Vector3.new(0, (tonumber(vertical) or 0) * vSpeed, 0)
    if C.voidProtect then
        local pivotPos = anchor.Position or (anchor.CFrame and anchor.CFrame.Position)
        if pivotPos then
            local nextPos = pivotPos + drive * math.max(dt, 0.016)
            if nextPos.Y < -20 then
                drive = Vector3.new(0, 0, 0)
            else
                local hit = __VH.groundHit(nextPos, { vehicle, LP.Character }, 55, 170)
                if hit and __VH.isWaterHit(hit) and nextPos.Y < hit.Position.Y + 4 and drive.Y <= 0 then
                    drive = Vector3.new(drive.X, 0, drive.Z)
                end
            end
        end
    end
    pcall(function()
        anchor.AssemblyLinearVelocity = drive
        anchor.AssemblyAngularVelocity = Vector3.zero
    end)
end

__VH.trackConn(UserInputService.JumpRequest:Connect(function()
    if C.spinbot then
        local _, hum = __VH.getChar()
        if hum then pcall(function() hum.AutoRotate = false end) end
    end
    if not C.infiniteJump then return end
    local char, hum, root = __VH.getChar()
    if root and hum and hum.Health > 0 and not hum.Sit then
        local now = tick()
        if now - (S.lastInfJump or -1e9) < MOVEMENT_SAFE.jumpCooldown then return end
        S.lastInfJump = now
        local vel = root.AssemblyLinearVelocity
        local cap = __VH.clamp(tonumber(C.jumpPower) or 50, 50, MOVEMENT_SAFE.jumpPower)
        local y = math.min(math.max(tonumber(vel.Y) or 0, cap), MOVEMENT_SAFE.jumpPower)
        root.AssemblyLinearVelocity = Vector3.new(vel.X, y, vel.Z)
    end
end))

-- ============================================================
-- LIGHTING, FULLBRIGHT
-- ============================================================
function __VH.updateLighting()
    local L = Lighting
    if not S.lightingOrig then
        S.lightingOrig = {
            Brightness = L.Brightness, ClockTime = L.ClockTime, Ambient = L.Ambient,
            OutdoorAmbient = L.OutdoorAmbient, FogEnd = L.FogEnd, GlobalShadows = L.GlobalShadows,
            ExposureCompensation = L.ExposureCompensation,
        }
    end
    local o = S.lightingOrig
    if C.fullbright then
        pcall(function()
            L.Brightness = 2
            L.ClockTime = 14
            L.Ambient = Color3.fromRGB(165, 165, 165)
            L.OutdoorAmbient = Color3.fromRGB(165, 165, 165)
            L.FogEnd = 1000000
            L.GlobalShadows = false
            L.ExposureCompensation = 0
        end)
    else
        pcall(function()
            L.Brightness = o.Brightness
            L.ClockTime = o.ClockTime
            L.Ambient = o.Ambient
            L.OutdoorAmbient = o.OutdoorAmbient
            L.FogEnd = o.FogEnd
            L.GlobalShadows = o.GlobalShadows
            L.ExposureCompensation = o.ExposureCompensation
        end)
    end
end
-- ============================================================
-- FPS BOOST (GRAY WALLS)
-- ============================================================
S.fpsGray = Color3.fromRGB(128, 128, 128)
S.fpsSaved = S.fpsSaved or setmetatable({}, { __mode = "k" })
S.fpsDeco = S.fpsDeco or setmetatable({}, { __mode = "k" })

function S.fpsPlayerPart(part)
    for _, plr in ipairs(Players:GetPlayers()) do
        local ch = plr.Character
        if ch and part:IsDescendantOf(ch) then return true end
    end
    return false
end

function S.fpsHideDeco(d)
    local cls = d.ClassName
    if cls == "Decal" or cls == "Texture" then
        if S.fpsDeco[d] == nil then
            local okT, t = pcall(function() return d.Transparency end)
            if okT then S.fpsDeco[d] = { kind = "transparency", value = t } end
        end
        pcall(function() d.Transparency = 1 end)
    elseif cls == "SurfaceAppearance" then
        if S.fpsDeco[d] == nil then
            S.fpsDeco[d] = {
                kind = "surface",
                color = d.Color,
                colorMap = d.ColorMap,
                normalMap = d.NormalMap,
                roughnessMap = d.RoughnessMap,
                metalnessMap = d.MetalnessMap,
            }
        end
        pcall(function()
            d.ColorMap = ""
            d.NormalMap = ""
            d.RoughnessMap = ""
            d.MetalnessMap = ""
            d.Color = S.fpsGray
        end)
    end
end

function S.fpsApplyPart(part)
    if not part or not part:IsA("BasePart") or part.ClassName == "Terrain" then return end
    local name = tostring(part.Name or "")
    if name:sub(1, 5) == "Ollie" then return end
    if S.fpsPlayerPart(part) then return end
    local rec = S.fpsSaved[part]
    if not rec then
        rec = { color = part.Color, material = part.Material }
        S.fpsSaved[part] = rec
    end
    pcall(function()
        part.Color = S.fpsGray
        part.Material = Enum.Material.SmoothPlastic
    end)
    for _, c in ipairs(part:GetChildren()) do
        local cls = c.ClassName
        if cls == "Decal" or cls == "Texture" or cls == "SurfaceAppearance" then
            S.fpsHideDeco(c)
        end
    end
end

function S.fpsApply()
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("BasePart") then
            S.fpsApplyPart(d)
        end
    end
end

function S.fpsRestore()
    for part, rec in pairs(S.fpsSaved) do
        if part and part.Parent then
            pcall(function()
                part.Color = rec.color
                part.Material = rec.material
            end)
        end
    end
    S.fpsSaved = setmetatable({}, { __mode = "k" })
    for d, rec in pairs(S.fpsDeco) do
        if d and d.Parent then
            if rec.kind == "transparency" then
                pcall(function() d.Transparency = rec.value end)
            elseif rec.kind == "surface" then
                pcall(function()
                    d.Color = rec.color
                    d.ColorMap = rec.colorMap
                    d.NormalMap = rec.normalMap
                    d.RoughnessMap = rec.roughnessMap
                    d.MetalnessMap = rec.metalnessMap
                end)
            end
        end
    end
    S.fpsDeco = setmetatable({}, { __mode = "k" })
end

function S.fpsDescendantAdded(d)
    if not C.fpsBoost then return end
    if d:IsA("BasePart") then
        S.fpsApplyPart(d)
    elseif d.ClassName == "Decal" or d.ClassName == "Texture" or d.ClassName == "SurfaceAppearance" then
        local parent = d.Parent
        if parent and parent:IsA("BasePart") and not S.fpsPlayerPart(parent) then
            local name = tostring(parent.Name or "")
            if name:sub(1, 5) ~= "Ollie" then S.fpsHideDeco(d) end
        end
    end
end

-- ============================================================
-- ESP RUNTIME
-- ============================================================
local ESP_ICON_TEXTS = true
function __VH.setCornerLines(t, x, y, w, h, seg, color, visible)
    local corners = t.corners or t.corner
    if not corners then return end
    local defs = {
        { Vector2.new(x, y), Vector2.new(x + seg, y) },
        { Vector2.new(x, y), Vector2.new(x, y + seg) },
        { Vector2.new(x + w, y), Vector2.new(x + w - seg, y) },
        { Vector2.new(x + w, y), Vector2.new(x + w, y + seg) },
        { Vector2.new(x, y + h), Vector2.new(x + seg, y + h) },
        { Vector2.new(x, y + h), Vector2.new(x, y + h - seg) },
        { Vector2.new(x + w, y + h), Vector2.new(x + w - seg, y + h) },
        { Vector2.new(x + w, y + h), Vector2.new(x + w, y + h - seg) },
    }
    for i = 1, 8 do
        local line = corners[i]
        if line then
            local d = defs[i]
            line.From = d[1]
            line.To = d[2]
            line.Color = color
            line.Thickness = 2
            line.Visible = visible and true or false
        end
    end
end

function S.destroyPlayerChams(entry)
    if not entry then return end
    if entry.inst then
        pcall(function() entry.inst.Enabled = false end)
        pcall(function() entry.inst:Destroy() end)
    end
end

function S.hidePlayerChams(entry)
    if entry and entry.inst then
        pcall(function() entry.inst.Enabled = false end)
    end
end

-- Chams color modes: Role keeps the role color, the rest paint every player
-- in a fixed color, and Rainbow cycles the hue every frame.
local CHAMS_COLORS = {
    Cyan = Color3.fromRGB(0, 225, 255),
    Purple = Color3.fromRGB(180, 92, 255),
    Gold = Color3.fromRGB(255, 205, 70),
    Lime = Color3.fromRGB(110, 255, 110),
    Red = Color3.fromRGB(255, 72, 82),
}

function __VH.chamsColorFor(baseCol, isPriority)
    if isPriority then return Color3.fromRGB(0, 225, 255) end
    local mode = tostring(C.chamsColorMode or "Role")
    if mode == "Rainbow" then
        return Color3.fromHSV((tick() * 0.22) % 1, 0.72, 1)
    end
    local fixed = CHAMS_COLORS[mode]
    if fixed then return fixed end
    return baseCol
end
S.chamsColorFor = __VH.chamsColorFor

function __VH.chamsOpacity(base, isPriority)
    local v = __VH.clamp(tonumber(base) or 0.5, 0.15, 0.95)
    if C.chamsPulse then
        v = __VH.clamp(v + math.sin(tick() * 2.4) * 0.12, 0.12, 0.95)
    end
    if isPriority then v = math.max(0.2, v - 0.15) end
    return v
end

function S.applyPlayerChams(plr, char, col, isPriority)
    if S.chamsUnsupported then return end
    local entry = S.chamsPool[plr]
    if entry and (entry.char ~= char or not entry.inst or entry.inst.Parent ~= char) then
        S.destroyPlayerChams(entry)
        S.chamsPool[plr] = nil
        entry = nil
    end
    if not entry then
        local hi = nil
        local okNew = pcall(function()
            if Instance and Instance.new then hi = Instance.new("Highlight") end
        end)
        if not (okNew and hi) then
            S.chamsUnsupported = true
            return
        end
        pcall(function()
            hi.Name = "OllieChams"
            hi.Adornee = char
            hi.Parent = char
        end)
        entry = { inst = hi, char = char }
        S.chamsPool[plr] = entry
    end
    local hi = entry.inst
    pcall(function()
        hi.Enabled = true
        hi.FillColor = col
        hi.FillTransparency = __VH.chamsOpacity(C.chamsFill, isPriority)
        hi.OutlineColor = Color3.fromRGB(255, 255, 255)
        hi.OutlineTransparency = 0.08
        hi.DepthMode = C.chamsThroughWalls and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
    end)
end

function S.updateSkeleton(entry, cam, char, color)
    local lines = entry.skeleton
    if not lines then return end
    if not C.skeletonEsp then
        for _, line in ipairs(lines) do __VH.showObj(line, false) end
        return
    end
    local edges = S.skeletonEdges
    local okUpper, upper = pcall(function() return char:FindFirstChild("UpperTorso") end)
    local okLower, lower = pcall(function() return char:FindFirstChild("LowerTorso") end)
    if not (okUpper and upper and okLower and lower) then edges = S.skeletonEdgesR6 end
    local pts = {}
    local function getPoint(name)
        local cached = pts[name]
        if cached ~= nil then return cached or nil end
        local okPart, part = pcall(function() return char:FindFirstChild(name) end)
        if not (okPart and part) then
            pts[name] = false
            return nil
        end
        local okPos, pos = pcall(function() return part.Position end)
        if not (okPos and pos) then
            pts[name] = false
            return nil
        end
        local sp = cam:WorldToViewportPoint(pos)
        if not sp or sp.Z <= 0.1 then
            pts[name] = false
            return nil
        end
        local pt = Vector2.new(sp.X, sp.Y)
        pts[name] = pt
        return pt
    end
    for i, line in ipairs(lines) do
        local edge = edges[i]
        local a = edge and getPoint(edge[1]) or nil
        local b = edge and getPoint(edge[2]) or nil
        if a and b then
            line.From = a
            line.To = b
            line.Color = color
            line.Thickness = 1.5
            line.Visible = true
        else
            __VH.showObj(line, false)
        end
    end
end

function __VH.updatePlayerESP(cam)
    if not cam then return end
    local vp = cam.ViewportSize
    local chamsOn = C.esp and C.playerEsp and C.chams
    if not chamsOn then
        for _, e in pairs(S.chamsPool) do S.hidePlayerChams(e) end
    end
    if not (C.esp and C.playerEsp) then
        for _, t in pairs(S.espPool) do __VH.hidePlayerEsp(t) end
        return
    end
    local camPos = cam.CFrame.Position
    local maxDist = tonumber(C.espMaxDist) or 600
    local priority = S.priorityTarget
    local chamsSeen = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        -- ESP still shows safezone players tagged Civilian (hidden only when
        -- Civilian ESP is off); targeting paths keep the always-on guard.
        local ok, tchar, thum, troot, thead = __VH.validTarget(plr, true)
        local role = ok and __VH.getPlayerRole(plr) or nil
        if ok and role == "Civilian" and not C.civilianEsp then ok = false end
        if not ok then
            local t = S.espPool[plr]
            if t then __VH.hidePlayerEsp(t) end
            if chamsOn then S.hidePlayerChams(S.chamsPool[plr]) end
        else
            local root = troot
            local dist = (root.Position - camPos).Magnitude
            local inRange = dist <= maxDist
            local entry = S.espPool[plr]
            local isPriority = plr == priority
            local roleStyle = ROLE_STYLE[role]
            local roleCol = roleStyle and roleStyle.color or Color3.fromRGB(255, 72, 82)
            if isPriority then roleCol = Color3.fromRGB(0, 225, 255) end
            local col = isPriority and Color3.fromRGB(0, 225, 255) or Color3.fromRGB(255, 72, 82)

            -- chams: world-space Highlight over the whole character, role or custom colored
            if chamsOn and inRange then
                chamsSeen[plr] = true
                S.applyPlayerChams(plr, tchar, __VH.chamsColorFor(roleCol, isPriority), isPriority)
            elseif chamsOn then
                S.hidePlayerChams(S.chamsPool[plr])
            end

            local doShow = inRange
            local topSP, bottomSP
            if doShow then
                local topPos = root.Position + Vector3.new(0, 2.75, 0)
                local bottomPos = root.Position - Vector3.new(0, 2.25, 0)
                topSP = cam:WorldToViewportPoint(topPos)
                bottomSP = cam:WorldToViewportPoint(bottomPos)
                if topSP.Z <= 0.1 or bottomSP.Z <= 0.1 then doShow = false end
            end
            local x, y, w, h
            if doShow then
                local bh = math.abs(bottomSP.Y - topSP.Y)
                if bh < 6 then bh = 6 end
                w = __VH.clamp(bh * 0.54, 10, 460)
                h = __VH.clamp(bh, 10, 700)
                x = (topSP.X + bottomSP.X) * 0.5 - w * 0.5
                y = math.min(topSP.Y, bottomSP.Y)
                if x + w < -80 or x > vp.X + 80 or y + h < -80 or y > vp.Y + 80 then
                    doShow = false
                end
            end
            local showArrow = inRange and not doShow and C.offscreenEsp
            if not doShow and not showArrow then
                if entry then __VH.hidePlayerEsp(entry) end
            else
                if not entry then
                    entry = __VH.newPlayerEsp()
                    S.espPool[plr] = entry
                end
                if not doShow then
                    __VH.hidePlayerEsp(entry)
                    local rel = root.Position - camPos
                    local right = cam.CFrame.RightVector or Vector3.new(1, 0, 0)
                    local up = cam.CFrame.UpVector or Vector3.new(0, 1, 0)
                    local rx = rel:Dot(right)
                    local ry = rel:Dot(up)
                    local dx, dy = rx, -ry
                    local mag = math.sqrt(dx * dx + dy * dy)
                    if mag < 0.001 then dx, dy = 0, 1 else dx, dy = dx / mag, dy / mag end
                    local ccx, ccy = vp.X * 0.5, vp.Y * 0.5
                    local hx = math.max(vp.X * 0.5 - 34, 20)
                    local hy = math.max(vp.Y * 0.5 - 34, 20)
                    local tx = math.abs(dx) > 1e-4 and (hx / math.abs(dx)) or math.huge
                    local ty = math.abs(dy) > 1e-4 and (hy / math.abs(dy)) or math.huge
                    local sc = math.min(tx, ty)
                    local px, py = ccx + dx * sc, ccy + dy * sc
                    if entry.arrow then
                        entry.arrow.Size = Vector2.new(9, 9)
                        entry.arrow.Position = Vector2.new(px - 4.5, py - 4.5)
                        entry.arrow.Color = roleCol
                        entry.arrow.Visible = true
                    end
                    if entry.arrowLine then
                        entry.arrowLine.From = Vector2.new(px - dx * 16, py - dy * 16)
                        entry.arrowLine.To = Vector2.new(px, py)
                        entry.arrowLine.Color = roleCol
                        entry.arrowLine.Thickness = 2
                        entry.arrowLine.Visible = true
                    end
                    if entry.arrowText then
                        entry.arrowText.Text = tostring(__VH.round(dist)) .. "m"
                        entry.arrowText.Position = Vector2.new(px - dx * 34, py - dy * 34)
                        entry.arrowText.Color = roleCol
                        entry.arrowText.Visible = true
                    end
                    if entry.safeTag then entry.safeTag.Visible = false end
                else
                    local cx = x + w * 0.5
                    if entry.arrow then entry.arrow.Visible = false end
                    if entry.arrowLine then entry.arrowLine.Visible = false end
                    if entry.arrowText then entry.arrowText.Visible = false end
                    if entry.safeTag then entry.safeTag.Visible = false end

                    -- box
                    if entry.box then
                        entry.box.Position = Vector2.new(x, y)
                        entry.box.Size = Vector2.new(w, h)
                        entry.box.Color = col
                        entry.box.Visible = C.boxEsp and true or false
                        entry.box.Thickness = 1.5
                    end
                    -- corner brackets
                    local seg = math.min(w, h) * 0.24
                    if seg < 4 then seg = math.min(w, h) * 0.4 end
                    __VH.setCornerLines(entry, x, y, w, h, seg, col, C.cornerBoxes)

                    -- health bar: 5px dark track with a 3px fill inset so low HP stays readable
                    local hpPct = __VH.clamp((thum.Health or 0) / math.max(thum.MaxHealth or 100, 1), 0, 1)
                    if entry.hpBg and entry.hpBar then
                        local hpx = x - 9
                        entry.hpBg.Position = Vector2.new(hpx, y)
                        entry.hpBg.Size = Vector2.new(5, h)
                        entry.hpBg.Color = Color3.fromRGB(10, 11, 15)
                        entry.hpBg.Transparency = 0.2
                        entry.hpBg.Visible = C.healthBar and true or false
                        entry.hpBar.Position = Vector2.new(hpx + 1, y + h * (1 - hpPct))
                        entry.hpBar.Size = Vector2.new(3, math.max(h * hpPct, 1))
                        entry.hpBar.Color = Color3.fromRGB(__VH.round(255 * (1 - hpPct)), __VH.round(220 * hpPct), 55)
                        entry.hpBar.Visible = C.healthBar and true or false
                    end
                    -- armor bar (character Armor attribute, max 50)
                    local armor = S.getPlayerArmor(plr, tchar)
                    local armorPct = __VH.clamp(armor / 50, 0, 1)
                    if entry.armorBg and entry.armorBar then
                        local apx = x - 16
                        entry.armorBg.Position = Vector2.new(apx, y)
                        entry.armorBg.Size = Vector2.new(5, h)
                        entry.armorBg.Color = Color3.fromRGB(10, 11, 15)
                        entry.armorBg.Transparency = 0.2
                        entry.armorBg.Visible = C.armorEsp and true or false
                        entry.armorBar.Position = Vector2.new(apx + 1, y + h * (1 - armorPct))
                        entry.armorBar.Size = Vector2.new(3, armor > 0 and math.max(h * armorPct, 1) or 0)
                        entry.armorBar.Color = Color3.fromRGB(96, 176, 255)
                        entry.armorBar.Visible = (C.armorEsp and armor > 0) and true or false
                    end

                    -- name (+ role tag)
                    if entry.name then
                        local baseName = plr.DisplayName or plr.Name
                        local prioCol = Color3.fromRGB(0, 225, 255)
                        if C.roleEsp and roleStyle then
                            entry.name.Text = baseName .. "  (" .. roleStyle.label .. ")"
                            entry.name.Color = isPriority and prioCol or roleStyle.color
                        else
                            entry.name.Text = baseName
                            entry.name.Color = isPriority and prioCol or col
                        end
                        entry.name.Position = Vector2.new(cx, y - 32)
                        entry.name.Visible = C.nameEsp and true or false
                    end
                    -- Green safezone marker sits above the name, separate from the role tag
                    if entry.safeTag then
                        local isSafe = S.isSafezonePlayer and S.isSafezonePlayer(plr, tchar)
                        entry.safeTag.Text = "[ SAFE ZONE ]"
                        entry.safeTag.Position = Vector2.new(cx, y - 45)
                        entry.safeTag.Visible = (C.esp and isSafe and (C.nameEsp or C.roleEsp)) and true or false
                    end
                    -- distance
                    if entry.dist then
                        entry.dist.Text = tostring(__VH.round(dist)) .. "m"
                        entry.dist.Position = Vector2.new(cx, y + h + 2)
                        entry.dist.Color = Color3.fromRGB(225, 228, 238)
                        entry.dist.Visible = C.distEsp and true or false
                    end

                    -- weapon icon + shots to kill (replicated character Weapon attribute)
                    local textY = y + h + 16
                    local info = __VH.getPlayerWeaponInfo(plr)
                    if C.weaponEsp and info then
                        if entry.iconBg then
                            local ip = Vector2.new(x + w + 4, y)
                            entry.iconBg.Position = ip
                            entry.iconBg.Size = Vector2.new(24, 19)
                            entry.iconBg.Color = Color3.fromRGB(18, 20, 26)
                            entry.iconBg.Visible = true
                        end
                        if entry.icon then
                            entry.icon.Text = info.code
                            entry.icon.Position = Vector2.new(x + w + 16, y + 10)
                            entry.icon.Color = Color3.fromRGB(255, 190, 70)
                            entry.icon.Visible = true
                        end
                        local infoText = info.label
                        if C.shotsToKill then
                            local shots = __VH.shotsFor(thum.Health, info, armor)
                            infoText = infoText .. "  " .. tostring(shots) .. " STK"
                        end
                        if entry.info then
                            entry.info.Text = infoText
                            entry.info.Position = Vector2.new(cx, textY)
                            entry.info.Color = Color3.fromRGB(255, 210, 110)
                            entry.info.Visible = true
                        end
                        textY = textY + 14
                    else
                        if entry.iconBg then entry.iconBg.Visible = false end
                        if entry.icon then entry.icon.Visible = false end
                        if entry.info then entry.info.Visible = false end
                    end

                    -- numeric vitals: HP and Armor
                    local hpShow = C.hpTextEsp and true or false
                    local armShow = C.armorEsp and true or false
                    if entry.hpText then
                        if hpShow then
                            entry.hpText.Text = "HP " .. tostring(__VH.round(thum.Health or 0))
                            entry.hpText.Position = Vector2.new(armShow and (cx - 30) or cx, textY)
                            entry.hpText.Color = Color3.fromRGB(140, 235, 140)
                            entry.hpText.Visible = true
                        else
                            entry.hpText.Visible = false
                        end
                    end
                    if entry.armorText then
                        if armShow then
                            entry.armorText.Text = "AR " .. tostring(__VH.round(armor))
                            entry.armorText.Position = Vector2.new(hpShow and (cx + 30) or cx, textY)
                            entry.armorText.Color = Color3.fromRGB(96, 176, 255)
                            entry.armorText.Visible = true
                        else
                            entry.armorText.Visible = false
                        end
                    end
                    if hpShow or armShow then textY = textY + 14 end

                    -- bag value
                    if entry.bagText then
                        local bagValue = S.getPlayerBagValue(plr)
                        if C.bagEsp and bagValue > 0 then
                            entry.bagText.Text = "$" .. __VH.formatNumber(bagValue)
                            entry.bagText.Position = Vector2.new(cx, textY)
                            entry.bagText.Color = Color3.fromRGB(255, 215, 90)
                            entry.bagText.Visible = true
                            textY = textY + 14
                        else
                            entry.bagText.Visible = false
                        end
                    end

                    -- skeleton
                    S.updateSkeleton(entry, cam, tchar, roleCol)

                    -- head dot
                    if entry.headDot then
                        if C.headDot then
                            local hsp = cam:WorldToViewportPoint(thead.Position)
                            if hsp and hsp.Z > 0.1 then
                                entry.headDot.Position = Vector2.new(hsp.X, hsp.Y)
                                entry.headDot.Radius = __VH.clamp(w * 0.10, 2.5, 6)
                                entry.headDot.Color = roleCol
                                entry.headDot.Visible = true
                            else
                                entry.headDot.Visible = false
                            end
                        else
                            entry.headDot.Visible = false
                        end
                    end

                    -- tracer
                    if entry.tracer then
                        entry.tracer.From = Vector2.new(vp.X * 0.5, vp.Y)
                        entry.tracer.To = Vector2.new(cx, y + h * 0.5)
                        entry.tracer.Color = col
                        entry.tracer.Thickness = 1.25
                        entry.tracer.Visible = C.tracerEsp and true or false
                    end
                end
            end
        end
    end
    -- drop chams for players who left, went out of range, or while the feature is off
    for plr, ce in pairs(S.chamsPool) do
        if not plr.Parent or not ce then
            if ce then S.destroyPlayerChams(ce) end
            S.chamsPool[plr] = nil
        elseif chamsOn then
            if not chamsSeen[plr] and ce.inst then
                S.destroyPlayerChams(ce)
                S.chamsPool[plr] = nil
            end
        else
            S.hidePlayerChams(ce)
        end
    end
    -- drop entries for players who left
    for plr, t in pairs(S.espPool) do
        if not plr.Parent then
            __VH.destroyPlayerEsp(t)
            S.espPool[plr] = nil
        end
    end
end

function __VH.updateVehicleESP(cam)
    if not cam then return end
    local vp = cam.ViewportSize
    local active = {}
    if C.esp and C.vehicleEsp then
        local camPos = cam.CFrame.Position
        local maxDist = tonumber(C.espMaxDist) or 600
        local col = Color3.fromRGB(255, 178, 50)
        for _, vehicle in ipairs(S.vehicleModels or {}) do
            if vehicle and vehicle.Parent then
                local ok, boxCF, boxSize = pcall(function()
                    local cf, sz = vehicle:GetBoundingBox()
                    return cf, sz
                end)
                if ok and boxCF and boxSize then
                    local dist = (boxCF.Position - camPos).Magnitude
                    local show = dist <= maxDist
                    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
                    if show then
                        local sx, sy, sz = boxSize.X * 0.5, boxSize.Y * 0.5, boxSize.Z * 0.5
                        for _, pitch in ipairs({ -1, 1 }) do
                            for _, yaw in ipairs({ -1, 1 }) do
                                for _, roll in ipairs({ -1, 1 }) do
                                    local world = boxCF:PointToWorldSpace(Vector3.new(sx * pitch, sy * yaw, sz * roll))
                                    local sp = cam:WorldToViewportPoint(world)
                                    if sp.Z <= 0.1 then
                                        show = false
                                        break
                                    end
                                    if sp.X < minX then minX = sp.X end
                                    if sp.Y < minY then minY = sp.Y end
                                    if sp.X > maxX then maxX = sp.X end
                                    if sp.Y > maxY then maxY = sp.Y end
                                end
                                if not show then break end
                            end
                            if not show then break end
                        end
                        if show then
                            local bw, bh = maxX - minX, maxY - minY
                            if bw < 4 or bh < 4 then show = false end
                            if maxX < -80 or minX > vp.X + 80 or maxY < -80 or minY > vp.Y + 80 then show = false end
                        end
                    end
                    if show then
                        active[vehicle] = true
                        local entry = S.vehicleEsp[vehicle]
                        if not entry then
                            entry = __VH.newVehicleEsp()
                            if entry.box then
                                entry.box.Filled = false
                                entry.box.Thickness = 1
                            end
                            if entry.name then
                                entry.name.Size = 13
                                entry.name.Center = true
                                entry.name.Outline = true
                                entry.name.OutlineColor = Color3.new(0, 0, 0)
                            end
                            if entry.dist then
                                entry.dist.Size = 11
                                entry.dist.Center = true
                                entry.dist.Outline = true
                                entry.dist.OutlineColor = Color3.new(0, 0, 0)
                            end
                            S.vehicleEsp[vehicle] = entry
                        end
                        if C.vehicleChams then
                            __VH.applyVehicleChams(entry, vehicle, C.vehicleChamsThroughWalls ~= false, __VH.vehicleChamsColor(vehicle))
                        else
                            __VH.hideVehicleChams(entry)
                        end
                        entry.box.Position = Vector2.new(minX, minY)
                        entry.box.Size = Vector2.new(maxX - minX, maxY - minY)
                        entry.box.Color = col
                        entry.box.Visible = true
                        local seg = math.min(maxX - minX, maxY - minY) * 0.22
                        __VH.setCornerLines(
                            { corner = entry.corner }, minX, minY, maxX - minX, maxY - minY,
                            seg, col, true
                        )
                        local label = vehicle:GetAttribute("VehicleName") or vehicle:GetAttribute("Name")
                        if type(label) ~= "string" or label == "" then label = vehicle.Name end
                        if label == "Model" or label == "Vehicle" or label == "" then label = "CAR" end
                        -- Driver / occupied tag: read the seat occupant without touching the vehicle
                        if C.vehicleOccupant ~= false then
                            local okSeat, seat = pcall(function() return vehicle:FindFirstChildWhichIsA("VehicleSeat", true) end)
                            if okSeat and seat and seat.Occupant then
                                local occName = nil
                                local okPlr, occPlr = pcall(function() return Players:GetPlayerFromCharacter(seat.Occupant.Parent) end)
                                if okPlr and occPlr then occName = occPlr.DisplayName or occPlr.Name end
                                label = tostring(label) .. "  ·  " .. tostring(occName or "OCCUPIED")
                            end
                        end
                        entry.name.Text = string.upper(tostring(label))
                        entry.name.Position = Vector2.new((minX + maxX) * 0.5, minY - 16)
                        entry.name.Color = col
                        entry.name.Visible = true
                        entry.dist.Text = tostring(__VH.round(dist)) .. "m"
                        entry.dist.Position = Vector2.new((minX + maxX) * 0.5, maxY + 2)
                        entry.dist.Color = Color3.fromRGB(240, 235, 225)
                        entry.dist.Visible = true
                    else
                        local entry = S.vehicleEsp[vehicle]
                        if entry then
                            __VH.hideVehicleEsp(entry)
                            __VH.hideVehicleChams(entry)
                        end
                    end
                end
            end
        end
    else
        for _, entry in pairs(S.vehicleEsp) do
            __VH.hideVehicleEsp(entry)
            __VH.hideVehicleChams(entry)
        end
    end
    for vehicle, entry in pairs(S.vehicleEsp) do
        if not active[vehicle] then
            __VH.hideVehicleEsp(entry)
            __VH.hideVehicleChams(entry)
        end
        if not vehicle.Parent then
            __VH.destroyVehicleEsp(entry)
            S.vehicleEsp[vehicle] = nil
        end
    end
end

function __VH.updateLootESP(cam)
    if not cam then return end
    local active = {}
    if C.esp and C.lootEsp then
        local camPos = cam.CFrame.Position
        local maxDist = math.min(tonumber(C.espMaxDist) or 600, 350)
        local seen = 0
        for _, prompt in ipairs(S.prompts or {}) do
            if seen >= 40 then break end
            if prompt and prompt.Parent and prompt.Enabled ~= false then
                local parent = prompt.Parent
                local pos = nil
                if parent:IsA("BasePart") then
                    pos = parent.Position
                elseif parent:IsA("Attachment") and parent.Parent and parent.Parent:IsA("BasePart") then
                    pos = parent.Parent.Position
                end
                if pos then
                    local dist = (pos - camPos).Magnitude
                    if dist <= maxDist then
                        local label = tostring(prompt.ObjectText or "") .. " " .. tostring(prompt.ActionText or "") .. " " .. tostring(parent.Name or "")
                        if __VH.promptIsLoot(prompt, parent) and not __VH.isFilteredLoot(label) then
                            local sp = cam:WorldToViewportPoint(pos + Vector3.new(0, 1.2, 0))
                            if sp.Z > 0.1 then
                                local vp = cam.ViewportSize
                                if sp.X > -40 and sp.X < vp.X + 40 and sp.Y > -40 and sp.Y < vp.Y + 40 then
                                    seen = seen + 1
                                    active[prompt] = true
                                    local obj = S.lootEsp[prompt]
                                    if not obj then
                                        obj = __VH.newObj("Text")
                                        if obj then
                                            obj.Size = 12
                                            obj.Center = true
                                            obj.Outline = true
                                            obj.OutlineColor = Color3.new(0, 0, 0)
                                        end
                                        S.lootEsp[prompt] = obj
                                    end
                                    local pretty = prompt.ObjectText
                                    if not pretty or tostring(pretty) == "" then pretty = parent.Name end
                                    local action = prompt.ActionText
                                    if action and tostring(action) ~= "" then
                                        pretty = tostring(pretty) .. " [" .. tostring(action) .. "]"
                                    end
                                    if #tostring(pretty) > 34 then pretty = string.sub(tostring(pretty), 1, 34) end
                                    local extra = "  ·  " .. tostring(__VH.round(dist)) .. "m"
                                    local okVal, val = pcall(function()
                                        return tonumber(parent:GetAttribute("Value") or parent:GetAttribute("Price") or prompt:GetAttribute("Value"))
                                    end)
                                    if okVal and val and val > 0 then
                                        extra = extra .. "  $" .. __VH.formatNumber(val)
                                    end
                                    obj.Text = "[LOOT] " .. tostring(pretty) .. extra
                                    obj.Position = Vector2.new(sp.X, sp.Y)
                                    obj.Color = Color3.fromRGB(255, 220, 85)
                                    obj.Visible = true
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    for prompt, obj in pairs(S.lootEsp) do
        if not active[prompt] then
            __VH.showObj(obj, false)
        end
        if not prompt.Parent then
            __VH.removeObj(obj)
            S.lootEsp[prompt] = nil
        end
    end
end

function __VH.updateESP()
    local cam = Workspace.CurrentCamera
    if not cam then return end
    __VH.updatePlayerESP(cam)
    __VH.updateVehicleESP(cam)
    __VH.updateLootESP(cam)
    if S.updateFenceWaypoint then pcall(S.updateFenceWaypoint, cam) end
end

function __VH.updateAimbotFovCircle()
    if not S.fovCircle then
        local obj = __VH.newObj("Circle")
        if obj then
            pcall(function()
                obj.Filled = false
                obj.Thickness = 1.5
                obj.Color = Color3.fromRGB(255, 172, 64)
                obj.Transparency = 0.35
            end)
            S.fovCircle = obj
        end
    end
    local circle = S.fovCircle
    if not circle then return end
    local cam = Workspace.CurrentCamera
    if not cam then
        pcall(function() circle.Visible = false end)
        return
    end
    local show = C.showFov and (C.aimbot or C.triggerBot or (S.ui and S.ui.activeTab == "COMBAT"))
    if not show then
        pcall(function() circle.Visible = false end)
        return
    end
    local vp = cam.ViewportSize
    local angle = __VH.clamp(tonumber(C.aimbotFov) or 160, 1, 359)
    local camFov = __VH.clamp(tonumber(cam.FieldOfView) or 70, 1, 179)
    local radius = math.tan(math.rad(angle * 0.5)) / math.max(math.tan(math.rad(camFov * 0.5)), 0.001) * (vp.Y * 0.5)
    radius = __VH.clamp(radius, 4, math.max(vp.X, vp.Y) * 1.25)
    pcall(function()
        circle.Position = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
        circle.Radius = radius
        circle.Visible = true
    end)
end
S.updateAimbotFovCircle = __VH.updateAimbotFovCircle
-- ============================================================
-- UI LIBRARY AND MENU
-- ============================================================
function __VH.buildUI()
    -- VANTA palette: memesense-style near-black panels with a hot coral accent.
    local THEME = {
        bg = Color3.fromRGB(10, 11, 15),
        panel = Color3.fromRGB(18, 20, 27),
        sidebar = Color3.fromRGB(12, 13, 18),
        row = Color3.fromRGB(23, 26, 35),
        rowHi = Color3.fromRGB(32, 36, 49),
        field = Color3.fromRGB(14, 16, 23),
        accent = Color3.fromRGB(255, 70, 88),
        accent2 = Color3.fromRGB(255, 134, 92),
        text = Color3.fromRGB(240, 242, 248),
        muted = Color3.fromRGB(126, 134, 154),
        danger = Color3.fromRGB(255, 84, 104),
        good = Color3.fromRGB(72, 226, 152),
        line = Color3.fromRGB(34, 38, 52),
    }
    local ui = S.ui
    S.theme = THEME
    local gameLabel = "ROB RUSH"
    if ENV and type(ENV.VANTA_ActiveGame) == "table" and type(ENV.VANTA_ActiveGame.name) == "string" then
        gameLabel = ENV.VANTA_ActiveGame.name
    end

    local function inst(class, props, parent)
        local o = Instance.new(class)
        if props then
            for k, v in pairs(props) do
                o[k] = v
            end
        end
        if parent then o.Parent = parent end
        return o
    end

    local function addCorner(obj, radius)
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, radius or 6)
        c.Parent = obj
        return c
    end

    local function addStroke(obj, color, thickness, transparency)
        local s = Instance.new("UIStroke")
        s.Color = color or Color3.fromRGB(50, 56, 74)
        s.Thickness = thickness or 1
        s.Transparency = transparency or 0
        s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        s.Parent = obj
        return s
    end

    local gui = inst("ScreenGui", {
        Name = "OllieHubRoot",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        IgnoreGuiInset = true,
        DisplayOrder = 2147483647,
    })
    ui.gui = gui
    local parentOk = pcall(function()
        local parent = (type(gethui) == "function" and gethui()) or game:GetService("CoreGui")
        gui.Parent = parent
    end)
    if not parentOk then pcall(function() gui.Parent = LP:WaitForChild("PlayerGui") end) end
    __VH.protect(gui)

    local MAIN_W, MAIN_H = 1020, 640
    local main = inst("Frame", {
        Name = "Window",
        Size = UDim2.new(0, MAIN_W, 0, MAIN_H),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundColor3 = THEME.bg,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, gui)
    addCorner(main, 12)
    addStroke(main, THEME.line, 1, 0.15)
    ui.main = main
    local mainGrad = Instance.new("UIGradient")
    mainGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(18, 21, 30)),
        ColorSequenceKeypoint.new(0.5, THEME.bg),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(13, 15, 22)),
    })
    mainGrad.Rotation = 135
    mainGrad.Parent = main
    local mainGlow = Instance.new("UIStroke")
    mainGlow.Color = THEME.accent
    mainGlow.Thickness = 1
    mainGlow.Transparency = 0.82
    mainGlow.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    mainGlow.Parent = main
    -- Adaptive UIScale: fits the fixed 1020x640 window on phone/tablet
    -- viewports instead of letting it spill off screen.
    local mainScale = inst("UIScale", { Name = "AdaptiveScale", Scale = 1 }, main)
    ui.mainScale = mainScale
    local function updateMainScale()
        local cam = Workspace.CurrentCamera or Cam
        local okVp, vp = pcall(function() return cam and cam.ViewportSize end)
        if not (okVp and vp) then vp = Vector2.new(1280, 720) end
        local vx = math.max(tonumber(vp.X) or 1280, 1)
        local vy = math.max(tonumber(vp.Y) or 720, 1)
        local s = math.min(1, (vx - 12) / MAIN_W, (vy - 12) / MAIN_H)
        s = __VH.clamp(s, 0.32, 1)
        if math.abs((mainScale.Scale or 1) - s) > 0.01 then
            mainScale.Scale = s
        end
    end
    updateMainScale()
    ui.updateMainScale = updateMainScale
    S.updateMainScale = updateMainScale

    -- top accent strip
    local accentStrip = inst("Frame", {
        Name = "TopAccent",
        Size = UDim2.new(1, 0, 0, 2),
        Position = UDim2.new(0, 0, 0, 0),
        BackgroundColor3 = THEME.accent,
        BorderSizePixel = 0,
        ZIndex = 5,
    }, main)
    local accentGrad = Instance.new("UIGradient")
    accentGrad.Color = ColorSequence.new(THEME.accent, THEME.accent2)
    accentGrad.Parent = accentStrip

    -- title bar
    local titleBar = inst("Frame", {
        Name = "TitleBar",
        Size = UDim2.new(1, 0, 0, 52),
        Position = UDim2.new(0, 0, 0, 2),
        BackgroundColor3 = THEME.panel,
        BorderSizePixel = 0,
        Active = true,
    }, main)
    ui.titleBar = titleBar
    local titleGrad = Instance.new("UIGradient")
    titleGrad.Color = ColorSequence.new(Color3.fromRGB(26, 30, 43), Color3.fromRGB(17, 19, 27))
    titleGrad.Rotation = 90
    titleGrad.Parent = titleBar
    inst("Frame", {
        Size = UDim2.new(1, 0, 0, 1),
        Position = UDim2.new(0, 0, 1, -1),
        BackgroundColor3 = THEME.line,
        BorderSizePixel = 0,
    }, titleBar)
    local logo = inst("Frame", {
        Name = "Logo",
        Size = UDim2.new(0, 32, 0, 32),
        Position = UDim2.new(0, 16, 0.5, -16),
        BackgroundColor3 = THEME.accent,
        BorderSizePixel = 0,
    }, titleBar)
    addCorner(logo, 9)
    local logoGrad = Instance.new("UIGradient")
    logoGrad.Color = ColorSequence.new(THEME.accent, THEME.accent2)
    logoGrad.Rotation = 45
    logoGrad.Parent = logo
    inst("TextLabel", {
        Name = "LogoText",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = "V",
        Font = Enum.Font.GothamBlack,
        TextSize = 15,
        TextColor3 = Color3.fromRGB(250, 250, 255),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextYAlignment = Enum.TextYAlignment.Center,
    }, logo)
    inst("TextLabel", {
        Name = "Title",
        Size = UDim2.new(0, 360, 0, 22),
        Position = UDim2.new(0, 60, 0, 8),
        BackgroundTransparency = 1,
        Text = RR_NAME,
        Font = Enum.Font.GothamBlack,
        TextSize = 17,
        TextColor3 = THEME.text,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, titleBar)
    inst("TextLabel", {
        Name = "Sub",
        Size = UDim2.new(0, 420, 0, 16),
        Position = UDim2.new(0, 61, 0, 29),
        BackgroundTransparency = 1,
        Text = string.upper(gameLabel) .. "  //  EXTERNAL HUB  //  NO KEY",
        Font = Enum.Font.GothamMedium,
        TextSize = 9,
        TextColor3 = THEME.muted,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, titleBar)
    local versionPill = inst("Frame", {
        Name = "VersionPill",
        Size = UDim2.new(0, 58, 0, 22),
        Position = UDim2.new(1, -246, 0.5, -11),
        BackgroundColor3 = Color3.fromRGB(30, 22, 28),
        BorderSizePixel = 0,
    }, titleBar)
    addCorner(versionPill, 6)
    addStroke(versionPill, THEME.accent, 1, 0.55)
    inst("TextLabel", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = "v" .. RR_VERSION,
        Font = Enum.Font.Code,
        TextSize = 10,
        TextColor3 = THEME.accent,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextYAlignment = Enum.TextYAlignment.Center,
    }, versionPill)
    local hintPill = inst("Frame", {
        Name = "KeyHint",
        Size = UDim2.new(0, 132, 0, 22),
        Position = UDim2.new(1, -182, 0.5, -11),
        BackgroundColor3 = THEME.field,
        BorderSizePixel = 0,
    }, titleBar)
    addCorner(hintPill, 6)
    addStroke(hintPill, THEME.line, 1, 0.1)
    local hintLabel = inst("TextLabel", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = __VH.bindLabel(C.menuBind or "Key:RightShift") .. "  MENU",
        Font = Enum.Font.Code,
        TextSize = 10,
        TextColor3 = THEME.text,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextYAlignment = Enum.TextYAlignment.Center,
    }, hintPill)
    __VH.addBindRefresher(function()
        hintLabel.Text = __VH.bindLabel(C.menuBind or "Key:RightShift") .. "  MENU"
    end)
    local hideBtn = inst("TextButton", {
        Name = "Hide",
        Size = UDim2.new(0, 28, 0, 22),
        Position = UDim2.new(1, -40, 0.5, -11),
        BackgroundColor3 = THEME.row,
        BorderSizePixel = 0,
        Text = "X",
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        TextColor3 = THEME.muted,
        AutoButtonColor = true,
        ZIndex = 6,
    }, titleBar)
    addCorner(hideBtn, 6)
    hideBtn.MouseEnter:Connect(function()
        hideBtn.BackgroundColor3 = THEME.accent
        hideBtn.TextColor3 = THEME.text
    end)
    hideBtn.MouseLeave:Connect(function()
        hideBtn.BackgroundColor3 = THEME.row
        hideBtn.TextColor3 = THEME.muted
    end)
    hideBtn.MouseButton1Click:Connect(function()
        main.Visible = false
    end)

    -- drag
    local dragging, dragStart, startPos = false, nil, nil
    titleBar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = main.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    __VH.trackConn(UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end))

    -- sidebar
    local sidebar = inst("Frame", {
        Name = "Sidebar",
        Size = UDim2.new(0, 172, 1, -84),
        Position = UDim2.new(0, 0, 0, 54),
        BackgroundColor3 = THEME.sidebar,
        BorderSizePixel = 0,
    }, main)
    local sideGrad = Instance.new("UIGradient")
    sideGrad.Color = ColorSequence.new(Color3.fromRGB(16, 18, 26), Color3.fromRGB(10, 11, 16))
    sideGrad.Rotation = 90
    sideGrad.Parent = sidebar
    inst("Frame", {
        Size = UDim2.new(0, 1, 1, 0),
        Position = UDim2.new(1, -1, 0, 0),
        BackgroundColor3 = THEME.line,
        BorderSizePixel = 0,
    }, sidebar)
    inst("TextLabel", {
        Name = "NavLabel",
        Size = UDim2.new(1, -28, 0, 14),
        Position = UDim2.new(0, 16, 0, 12),
        BackgroundTransparency = 1,
        Text = "NAVIGATION",
        Font = Enum.Font.Code,
        TextSize = 9,
        TextColor3 = Color3.fromRGB(84, 91, 112),
        TextXAlignment = Enum.TextXAlignment.Left,
    }, sidebar)
    -- Sidebar quick filter: hides tabs that do not match the typed text.
    local tabSearch = inst("TextBox", {
        Name = "TabSearch",
        Size = UDim2.new(1, -16, 0, 22),
        Position = UDim2.new(0, 8, 0, 27),
        BackgroundColor3 = THEME.field,
        BorderSizePixel = 0,
        Text = "",
        PlaceholderText = "Search tabs...",
        PlaceholderColor3 = Color3.fromRGB(95, 102, 120),
        Font = Enum.Font.Code,
        TextSize = 10,
        TextColor3 = THEME.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
        ZIndex = 4,
    }, sidebar)
    addCorner(tabSearch, 6)
    addStroke(tabSearch, THEME.line, 1, 0.1)
    local tabSearchPad = Instance.new("UIPadding")
    tabSearchPad.PaddingLeft = UDim.new(0, 8)
    tabSearchPad.PaddingRight = UDim.new(0, 8)
    tabSearchPad.Parent = tabSearch

    local content = inst("Frame", {
        Name = "Content",
        Size = UDim2.new(1, -198, 1, -94),
        Position = UDim2.new(0, 186, 0, 60),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
    }, main)
    ui.content = content

    -- page header
    local header = inst("Frame", {
        Name = "PageHeader",
        Size = UDim2.new(1, 0, 0, 50),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
    }, content)
    local headerBar = inst("Frame", {
        Name = "AccentBar",
        Size = UDim2.new(0, 4, 0, 30),
        Position = UDim2.new(0, 2, 0, 8),
        BackgroundColor3 = THEME.accent,
        BorderSizePixel = 0,
    }, header)
    addCorner(headerBar, 2)
    local barGrad = Instance.new("UIGradient")
    barGrad.Color = ColorSequence.new(THEME.accent, THEME.accent2)
    barGrad.Rotation = 90
    barGrad.Parent = headerBar
    local headerTitle = inst("TextLabel", {
        Name = "HeaderTitle",
        Size = UDim2.new(1, -150, 0, 26),
        Position = UDim2.new(0, 16, 0, 1),
        BackgroundTransparency = 1,
        Text = "COMBAT",
        Font = Enum.Font.GothamBlack,
        TextSize = 20,
        TextColor3 = THEME.text,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, header)
    local headerSub = inst("TextLabel", {
        Name = "HeaderSub",
        Size = UDim2.new(1, -150, 0, 18),
        Position = UDim2.new(0, 17, 0, 27),
        BackgroundTransparency = 1,
        Text = "",
        Font = Enum.Font.Gotham,
        TextSize = 11,
        TextColor3 = THEME.muted,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, header)
    local headerTag = inst("TextLabel", {
        Name = "HeaderTag",
        Size = UDim2.new(0, 140, 0, 20),
        Position = UDim2.new(1, -140, 0, 14),
        BackgroundTransparency = 1,
        Text = RR_NAME .. "  v" .. RR_VERSION,
        Font = Enum.Font.Code,
        TextSize = 10,
        TextColor3 = THEME.accent2,
        TextXAlignment = Enum.TextXAlignment.Right,
    }, header)
    ui.headerTitle = headerTitle
    ui.headerSub = headerSub
    ui.headerTag = headerTag
    local pageHost = inst("Frame", {
        Name = "PageHost",
        Size = UDim2.new(1, 0, 1, -54),
        Position = UDim2.new(0, 0, 0, 54),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, content)
    ui.pageHost = pageHost

    -- status bar
    local statusBar = inst("Frame", {
        Name = "StatusBar",
        Size = UDim2.new(1, 0, 0, 30),
        Position = UDim2.new(0, 0, 1, -30),
        BackgroundColor3 = THEME.panel,
        BorderSizePixel = 0,
    }, main)
    inst("Frame", {
        Size = UDim2.new(1, 0, 0, 1),
        Position = UDim2.new(0, 0, 0, 0),
        BackgroundColor3 = THEME.line,
        BorderSizePixel = 0,
    }, statusBar)
    local statusDot = inst("Frame", {
        Name = "StatusDot",
        Size = UDim2.new(0, 6, 0, 6),
        Position = UDim2.new(0, 14, 0.5, -3),
        BackgroundColor3 = THEME.good,
        BorderSizePixel = 0,
    }, statusBar)
    addCorner(statusDot, 3)
    local statusLabel = inst("TextLabel", {
        Size = UDim2.new(1, -370, 1, 0),
        Position = UDim2.new(0, 28, 0, 0),
        BackgroundTransparency = 1,
        Text = "bench is clear",
        Font = Enum.Font.Code,
        TextSize = 10,
        TextColor3 = THEME.muted,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, statusBar)
    ui.status = statusLabel
    local versionTag = inst("TextLabel", {
        Name = "VersionTag",
        Size = UDim2.new(0, 206, 1, 0),
        Position = UDim2.new(1, -310, 0, 0),
        BackgroundTransparency = 1,
        Text = RR_NAME .. "  v" .. RR_VERSION .. "  //  " .. string.upper(gameLabel),
        Font = Enum.Font.Code,
        TextSize = 10,
        TextColor3 = THEME.muted,
        TextXAlignment = Enum.TextXAlignment.Right,
    }, statusBar)
    ui.versionTag = versionTag
    local fpsTag = inst("TextLabel", {
        Name = "FpsTag",
        Size = UDim2.new(0, 84, 1, 0),
        Position = UDim2.new(1, -96, 0, 0),
        BackgroundTransparency = 1,
        Text = "60 FPS",
        Font = Enum.Font.Code,
        TextSize = 10,
        TextColor3 = THEME.accent2,
        TextXAlignment = Enum.TextXAlignment.Right,
    }, statusBar)
    ui.fpsTag = fpsTag

    -- tabs
    local TABS = { "COMBAT", "VISUALS", "MOVEMENT", "VEHICLE", "LOOT", "CUSTOMIZATION", "STEALTH", "TARGETS", "BLACKLIST", "PREVIEW", "BINDS", "CONFIG" }
    local TAB_DESCS = {
        COMBAT = "aimbot, trigger bot, auto kill, auto switch and sounds",
        VISUALS = "player esp, chams, skeleton, vehicles, car chams and loot",
        MOVEMENT = "spinbot, stealth fly, speed, jump power and noclip",
        VEHICLE = "car fly and void & water protection",
        LOOT = "auto loot, range, item filter and fence auto sell",
        CUSTOMIZATION = "custom character rigs and gun color finishes",
        STEALTH = "anti-cheat guard, remote jitter, fire cap and safe limits",
        TARGETS = "live player list, stats and priority lock",
        BLACKLIST = "pick players to never target or damage",
        PREVIEW = "live ESP preview",
        BINDS = "bind features to keys or mouse buttons, panic key",
        CONFIG = "sounds, profiles, import/export and status",
    }
    ui.pages = {}
    ui.tabButtons = {}
    ui.activeTab = "COMBAT"
    for i, name in ipairs(TABS) do
        local btn = inst("TextButton", {
            Name = "Tab_" .. name,
            Size = UDim2.new(1, -16, 0, 30),
            Position = UDim2.new(0, 8, 0, 56 + (i - 1) * 33),
            BackgroundColor3 = THEME.sidebar,
            BackgroundTransparency = 0,
            BorderSizePixel = 0,
            Text = name,
            Font = Enum.Font.GothamBold,
            TextSize = 11,
            TextColor3 = THEME.muted,
            TextXAlignment = Enum.TextXAlignment.Left,
            AutoButtonColor = false,
        }, sidebar)
        addCorner(btn, 6)
        local pad = Instance.new("UIPadding")
        pad.PaddingLeft = UDim.new(0, 30)
        pad.Parent = btn
        local dot = inst("Frame", {
            Name = "Dot",
            Size = UDim2.new(0, 5, 0, 5),
            Position = UDim2.new(0, 13, 0.5, -2.5),
            BackgroundColor3 = THEME.muted,
            BorderSizePixel = 0,
        }, btn)
        addCorner(dot, 3)
        local ind = inst("Frame", {
            Name = "Indicator",
            Size = UDim2.new(0, 3, 0, 16),
            Position = UDim2.new(0, 0, 0.5, -8),
            BackgroundColor3 = THEME.accent,
            BorderSizePixel = 0,
            Visible = false,
        }, btn)
        addCorner(ind, 2)
        local indGrad = Instance.new("UIGradient")
        indGrad.Color = ColorSequence.new(THEME.accent, THEME.accent2)
        indGrad.Rotation = 90
        indGrad.Parent = ind
        ui.tabButtons[name] = { button = btn, indicator = ind, dot = dot }
        btn.MouseButton1Click:Connect(function()
            if ui.selectTab then ui.selectTab(name) end
        end)
        btn.MouseEnter:Connect(function()
            if ui.activeTab ~= name then
                btn.BackgroundColor3 = THEME.row
                btn.TextColor3 = THEME.text
            end
        end)
        btn.MouseLeave:Connect(function()
            if ui.activeTab ~= name then
                btn.BackgroundColor3 = THEME.sidebar
                btn.TextColor3 = THEME.muted
            end
        end)
    end

    local function applyTabFilter(query)
        local q = string.lower(tostring(query or ""))
        local y = 56
        for _, name in ipairs(TABS) do
            local entry = ui.tabButtons[name]
            local hay = string.lower(name .. " " .. (TAB_DESCS[name] or ""))
            local show = (q == "" or string.find(hay, q, 1, true) ~= nil)
            entry.button.Visible = show
            if show then
                entry.button.Position = UDim2.new(0, 8, 0, y)
                y = y + 33
            end
        end
    end
    tabSearch:GetPropertyChangedSignal("Text"):Connect(function()
        applyTabFilter(tabSearch.Text)
    end)
    ui.applyTabFilter = applyTabFilter

    local function selectTab(name)
        if ui.closePopup then ui.closePopup() end
        for tabName, page in pairs(ui.pages) do
            local active = (tabName == name)
            page.Visible = active
            if active then
                page.Position = UDim2.new(0, 14, 0, 0)
                if TweenService then
                    local slide = TweenService:Create(page, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                        Position = UDim2.new(0, 0, 0, 0),
                    })
                    slide:Play()
                else
                    page.Position = UDim2.new(0, 0, 0, 0)
                end
            end
        end
        for tabName, entry in pairs(ui.tabButtons) do
            local active = (tabName == name)
            entry.button.BackgroundColor3 = active and THEME.rowHi or THEME.sidebar
            entry.button.TextColor3 = active and THEME.text or THEME.muted
            entry.indicator.Visible = active
            if entry.dot then entry.dot.BackgroundColor3 = active and THEME.accent or THEME.muted end
        end
        ui.activeTab = name
        ui.headerTitle.Text = name
        ui.headerSub.Text = TAB_DESCS[name] or ""
        if name == "TARGETS" and S.refreshTargets then task.spawn(S.refreshTargets) end
        if name == "CUSTOMIZATION" then
            if S.applyCustomCharacter and C.customCharacter ~= "None" then pcall(S.applyCustomCharacter) end
            if S.refreshGunColor and C.gunColor ~= "Off" then pcall(S.refreshGunColor, true) end
        end
        if name == "BLACKLIST" and S.refreshBlacklistUI then task.spawn(S.refreshBlacklistUI) end
        if name == "PREVIEW" and S.refreshPreviews then S.refreshPreviews() end
        if name == "BINDS" and S.refreshBindsUI then S.refreshBindsUI() end
        if name == "CONFIG" and S.updateConfigStatus then S.updateConfigStatus() end
    end
    ui.selectTab = selectTab

    local function createPage(name)
        local page = inst("Frame", {
            Name = "Page_" .. name,
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Visible = false,
            ClipsDescendants = true,
        }, pageHost)
        ui.pages[name] = page
        return page
    end

    local function createScroll(page, padRight)
        local sf = inst("ScrollingFrame", {
            Name = "List",
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 4,
            ScrollBarImageColor3 = THEME.accent,
            ScrollBarImageTransparency = 0.15,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ElasticBehavior = Enum.ElasticBehavior.Never,
        }, page)
        local layout = Instance.new("UIListLayout")
        layout.Padding = UDim.new(0, 8)
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
        layout.Parent = sf
        local pad = Instance.new("UIPadding")
        pad.PaddingTop = UDim.new(0, 2)
        pad.PaddingLeft = UDim.new(0, 4)
        pad.PaddingRight = UDim.new(0, padRight or 14)
        pad.PaddingBottom = UDim.new(0, 12)
        pad.Parent = sf
        return sf
    end

    local function makeRow(parent, order, height, bg)
        local row = inst("Frame", {
            Name = "Row" .. tostring(order),
            Size = UDim2.new(1, 0, 0, height or 40),
            BackgroundColor3 = bg or THEME.row,
            BorderSizePixel = 0,
            LayoutOrder = order,
        }, parent)
        addCorner(row, 6)
        addStroke(row, THEME.line, 1, 0.65)
        return row
    end

    local function addSection(parent, order, title)
        local wrap = inst("Frame", {
            Name = "Section_" .. tostring(title),
            Size = UDim2.new(1, 0, 0, 30),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            LayoutOrder = order,
        }, parent)
        local tick = inst("Frame", {
            Size = UDim2.new(0, 3, 0, 12),
            Position = UDim2.new(0, 7, 0.5, -6),
            BackgroundColor3 = THEME.accent,
            BorderSizePixel = 0,
        }, wrap)
        addCorner(tick, 2)
        inst("TextLabel", {
            Size = UDim2.new(0, 320, 1, 0),
            Position = UDim2.new(0, 18, 0, 0),
            BackgroundTransparency = 1,
            Text = string.upper(tostring(title)),
            Font = Enum.Font.GothamBold,
            TextSize = 12,
            TextColor3 = THEME.text,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, wrap)
        local line = inst("Frame", {
            Size = UDim2.new(1, -372, 0, 1),
            Position = UDim2.new(1, -8, 0.5, 0),
            AnchorPoint = Vector2.new(1, 0.5),
            BackgroundColor3 = THEME.line,
            BorderSizePixel = 0,
        }, wrap)
        return wrap
    end

    local function addInfo(parent, order, text)
        local label = inst("TextLabel", {
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            Text = tostring(text),
            Font = Enum.Font.Gotham,
            TextSize = 11,
            TextColor3 = THEME.muted,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            LayoutOrder = order,
        }, parent)
        local pad = Instance.new("UIPadding")
        pad.PaddingLeft = UDim.new(0, 8)
        pad.PaddingRight = UDim.new(0, 18)
        pad.PaddingTop = UDim.new(0, 3)
        pad.PaddingBottom = UDim.new(0, 3)
        pad.Parent = label
        return label
    end

    local function addGap(parent, order, height)
        return inst("Frame", {
            Size = UDim2.new(1, 0, 0, height or 2),
            BackgroundTransparency = 1,
            LayoutOrder = order,
        }, parent)
    end

    -- popup dropdown
    local function closePopup()
        if ui.popupOverlay then pcall(function() ui.popupOverlay:Destroy() end) end
        if ui.popup then pcall(function() ui.popup:Destroy() end) end
        ui.popupOverlay = nil
        ui.popup = nil
    end
    ui.closePopup = closePopup

    local function openDropdown(button, options, current, onPick)
        closePopup()
        local overlay = inst("TextButton", {
            Name = "PopupOverlay",
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 60,
        }, gui)
        local vp = (Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize) or Vector2.new(1280, 720)
        local popupH = math.min(#options * 28 + 8, 264)
        local px = button.AbsolutePosition.X
        local py = button.AbsolutePosition.Y + button.AbsoluteSize.Y + 3
        px = __VH.clamp(px, 4, math.max(4, vp.X - 214))
        py = __VH.clamp(py, 4, math.max(4, vp.Y - popupH - 4))
        local popup = inst("Frame", {
            Name = "DropdownPopup",
            Position = UDim2.fromOffset(px, py),
            Size = UDim2.fromOffset(210, popupH),
            BackgroundColor3 = THEME.panel,
            BorderSizePixel = 0,
            ZIndex = 61,
        }, gui)
        addCorner(popup, 8)
        addStroke(popup, THEME.line, 1, 0)
        local sf = inst("ScrollingFrame", {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 3,
            ScrollBarImageColor3 = THEME.accent,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ZIndex = 62,
        }, popup)
        local ll = Instance.new("UIListLayout")
        ll.Padding = UDim.new(0, 2)
        ll.SortOrder = Enum.SortOrder.LayoutOrder
        ll.Parent = sf
        local pad = Instance.new("UIPadding")
        pad.PaddingTop = UDim.new(0, 4)
        pad.PaddingBottom = UDim.new(0, 4)
        pad.PaddingLeft = UDim.new(0, 4)
        pad.PaddingRight = UDim.new(0, 4)
        pad.Parent = sf
        for i, opt in ipairs(options) do
            local isCur = (opt == current)
            local btn = inst("TextButton", {
                Size = UDim2.new(1, 0, 0, 26),
                BackgroundColor3 = isCur and THEME.rowHi or THEME.panel,
                BorderSizePixel = 0,
                Text = "  " .. tostring(opt),
                Font = Enum.Font.Gotham,
                TextSize = 13,
                TextColor3 = isCur and THEME.accent or THEME.text,
                TextXAlignment = Enum.TextXAlignment.Left,
                AutoButtonColor = true,
                LayoutOrder = i,
                ZIndex = 63,
            }, sf)
            addCorner(btn, 4)
            btn.MouseEnter:Connect(function()
                btn.BackgroundColor3 = THEME.rowHi
                btn.TextColor3 = THEME.text
            end)
            btn.MouseLeave:Connect(function()
                btn.BackgroundColor3 = isCur and THEME.rowHi or THEME.panel
                btn.TextColor3 = isCur and THEME.accent or THEME.text
            end)
            btn.MouseButton1Click:Connect(function()
                closePopup()
                onPick(opt)
            end)
        end
        overlay.MouseButton1Click:Connect(closePopup)
        ui.popupOverlay = overlay
        ui.popup = popup
    end

    -- change router, wired before the widgets exist
    local function onChanged(key, value)
        if key == "fullbright" then
            __VH.updateLighting()
        elseif key == "fpsBoost" then
            if value then S.fpsApply() else S.fpsRestore() end
        elseif key == "spinbot" and not value then
            local _, h = __VH.getChar()
            if h then pcall(function() h.AutoRotate = true end) end
        elseif key == "fov" then
            local cam = Workspace.CurrentCamera
            if cam then pcall(function() cam.FieldOfView = tonumber(value) or 70 end) end
        elseif key == "hitSoundName" or key == "killSoundName" or key == "headshotSoundName"
            or key == "armorSoundName" or key == "downSoundName" or key == "streakSoundName"
            or key == "vehicleSoundName" then
            if S.SOUND and S.SOUND.prune then
                S.SOUND.prune({
                    [C.hitSoundName] = true, [C.killSoundName] = true, [value] = true,
                    [C.headshotSoundName] = true, [C.armorSoundName] = true, [C.downSoundName] = true,
                    [C.streakSoundName] = true, [C.vehicleSoundName] = true,
                })
            end
            if value ~= false and S.SOUND then
                if key == "hitSoundName" then S.SOUND.previewHit()
                elseif key == "killSoundName" then S.SOUND.previewKill()
                else S.SOUND.playExtra((string.gsub(key, "SoundName$", "")), true) end
            end
        elseif key == "hitSound" or key == "killSound" or key == "headshotSound"
            or key == "armorSound" or key == "downSound" or key == "streakSound"
            or key == "vehicleSound" then
            if value ~= false and S.SOUND then
                if key == "hitSound" then S.SOUND.previewHit()
                elseif key == "killSound" then S.SOUND.previewKill()
                else S.SOUND.playExtra((string.gsub(key, "Sound$", "")), true) end
            end
        elseif key == "customCharacter" then
            if S.applyCustomCharacter then
                if C.customCharacter ~= "None" then
                    if not pcall(S.applyCustomCharacter) then S.clearCustomCharacter() end
                else
                    pcall(S.clearCustomCharacter)
                end
            end
        elseif key == "customCharacterAnimate" then
            -- read live every frame by S.customCharacterStep
        elseif key == "gunColor" or key == "gunColorStyle" or key == "gunColorCustom"
            or key == "gunColorAura" or key == "gunColorSpeed" then
            if S.clearGunColor then pcall(S.clearGunColor) end
            if C.gunColor ~= "Off" and S.refreshGunColor then pcall(S.refreshGunColor, true) end
        elseif key == "esp" or key == "playerEsp" or key == "boxEsp" or key == "cornerBoxes"
            or key == "healthBar" or key == "armorEsp" or key == "hpTextEsp" or key == "skeletonEsp"
            or key == "chams" or key == "chamsThroughWalls" or key == "chamsFill" or key == "chamsColorMode" or key == "chamsPulse"
            or key == "bagEsp" or key == "headDot" or key == "offscreenEsp"
            or key == "nameEsp" or key == "roleEsp" or key == "distEsp" or key == "weaponEsp"
            or key == "shotsToKill" or key == "tracerEsp"
            or key == "vehicleEsp" or key == "vehicleChams" or key == "vehicleChamsThroughWalls"
            or key == "vehicleChamsFill" or key == "vehicleOccupant" or key == "lootEsp" then
            if S.refreshESPPreview then S.refreshESPPreview() end
        end
        S.saveDirty = true
        if S.refreshBindsUI then pcall(S.refreshBindsUI) end
        if S.updateConfigStatus then pcall(S.updateConfigStatus) end
    end
    S.onUIChange = onChanged

    local function makeBindControls(parent, key, opts)
        opts = opts or {}
        local keyW = opts.keyW or 86
        local keyPos = opts.keyPos or UDim2.new(1, -152, 0.5, -12)
        local modeW = opts.modeW or 60
        local modePos = opts.modePos or UDim2.new(1, -218, 0.5, -12)
        local keyBtn = inst("TextButton", {
            Name = "BindKey_" .. tostring(key),
            Size = UDim2.new(0, keyW, 0, 24),
            Position = keyPos,
            BackgroundColor3 = THEME.field,
            BorderSizePixel = 0,
            Text = "UNBOUND",
            Font = Enum.Font.Code,
            TextSize = 10,
            TextColor3 = THEME.muted,
            AutoButtonColor = false,
            ZIndex = 12,
        }, parent)
        addCorner(keyBtn, 5)
        addStroke(keyBtn, THEME.line, 1, 0.1)
        local modeBtn = inst("TextButton", {
            Name = "BindMode_" .. tostring(key),
            Size = UDim2.new(0, modeW, 0, 24),
            Position = modePos,
            BackgroundColor3 = THEME.field,
            BorderSizePixel = 0,
            Text = "INSTANT",
            Font = Enum.Font.GothamBold,
            TextSize = 9,
            TextColor3 = THEME.muted,
            AutoButtonColor = false,
            ZIndex = 12,
        }, parent)
        addCorner(modeBtn, 5)
        addStroke(modeBtn, THEME.line, 1, 0.1)
        local function refresh()
            local bind = C.binds and C.binds[key]
            local bound = bind and bind ~= ""
            if S.capturingBind == key then
                keyBtn.Text = "PRESS KEY..."
                keyBtn.TextColor3 = THEME.accent
                keyBtn.BackgroundColor3 = THEME.rowHi
            else
                keyBtn.Text = __VH.bindLabel(bind)
                keyBtn.TextColor3 = bound and THEME.accent or THEME.muted
                keyBtn.BackgroundColor3 = THEME.field
            end
            modeBtn.Text = "INSTANT"
            modeBtn.TextColor3 = bound and THEME.accent or THEME.muted
        end
        __VH.addBindRefresher(refresh)
        keyBtn.MouseEnter:Connect(function()
            if S.capturingBind ~= key then keyBtn.BackgroundColor3 = THEME.rowHi end
        end)
        keyBtn.MouseLeave:Connect(function()
            if S.capturingBind ~= key then keyBtn.BackgroundColor3 = THEME.field end
        end)
        keyBtn.MouseButton1Click:Connect(function()
            __VH.beginBindCapture(key)
        end)
        modeBtn.MouseButton1Click:Connect(function()
            C.bindModes = C.bindModes or {}
            C.bindModes[key] = "toggle"
            if S.holdRestore[key] ~= nil then
                local prev = S.holdRestore[key]
                S.holdRestore[key] = nil
                __VH.setFeatureState(key, prev, true, true)
            end
            S.saveDirty = true
            __VH.saveConfig()
            __VH.refreshBindsUI()
            if S.updateConfigStatus then pcall(S.updateConfigStatus) end
            __VH.toast("every bind is an instant toggle")
        end)
        return keyBtn, modeBtn
    end

    local function makeMenuBindRow(parent, order)
        local row = makeRow(parent, order, 46)
        inst("TextLabel", {
            Size = UDim2.new(1, -282, 1, 0),
            Position = UDim2.new(0, 14, 0, 0),
            BackgroundTransparency = 1,
            Text = "Menu Open / Close Keybind",
            Font = Enum.Font.GothamMedium,
            TextSize = 14,
            TextColor3 = THEME.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)
        local btn = inst("TextButton", {
            Name = "MenuBindButton",
            Size = UDim2.new(0, 210, 0, 30),
            Position = UDim2.new(1, -224, 0.5, -15),
            BackgroundColor3 = THEME.field,
            BorderSizePixel = 0,
            Text = "MENU: " .. __VH.bindLabel(C.menuBind or "Key:RightShift"),
            Font = Enum.Font.Code,
            TextSize = 11,
            TextColor3 = THEME.accent2,
            AutoButtonColor = false,
            ZIndex = 12,
        }, row)
        addCorner(btn, 6)
        addStroke(btn, THEME.accent2, 1, 0.25)
        __VH.addBindRefresher(function()
            if S.capturingMenu then
                btn.Text = "PRESS A KEY..."
                btn.TextColor3 = THEME.accent
                btn.BackgroundColor3 = THEME.rowHi
            else
                btn.Text = "MENU: " .. __VH.bindLabel(C.menuBind or "Key:RightShift")
                btn.TextColor3 = THEME.accent2
                btn.BackgroundColor3 = THEME.field
            end
        end)
        btn.MouseButton1Click:Connect(function()
            __VH.beginMenuBindCapture()
        end)
        return btn
    end

    local function makePanicBindRow(parent, order)
        local row = makeRow(parent, order, 46)
        inst("TextLabel", {
            Size = UDim2.new(1, -282, 1, 0),
            Position = UDim2.new(0, 14, 0, 0),
            BackgroundTransparency = 1,
            Text = "Panic Key (turn every feature off + close menu)",
            Font = Enum.Font.GothamMedium,
            TextSize = 13,
            TextColor3 = THEME.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)
        local btn = inst("TextButton", {
            Name = "PanicBindButton",
            Size = UDim2.new(0, 210, 0, 28),
            Position = UDim2.new(1, -224, 0.5, -14),
            BackgroundColor3 = THEME.field,
            BorderSizePixel = 0,
            Text = "PANIC: UNBOUND",
            Font = Enum.Font.Code,
            TextSize = 11,
            TextColor3 = THEME.muted,
            AutoButtonColor = false,
            ZIndex = 12,
        }, row)
        addCorner(btn, 6)
        addStroke(btn, THEME.line, 1, 0.1)
        __VH.addBindRefresher(function()
            local bind = C.panicBind
            local bound = type(bind) == "string" and bind ~= ""
            if S.capturingPanic then
                btn.Text = "PRESS A KEY..."
                btn.TextColor3 = THEME.accent
                btn.BackgroundColor3 = THEME.rowHi
            else
                btn.Text = "PANIC: " .. (bound and __VH.bindLabel(bind) or "UNBOUND")
                btn.TextColor3 = bound and THEME.danger or THEME.muted
                btn.BackgroundColor3 = THEME.field
            end
        end)
        btn.MouseButton1Click:Connect(function()
            __VH.beginPanicBindCapture()
        end)
        return btn
    end

    local function registerToggle(row, key, risky)
        local track = inst("Frame", {
            Size = UDim2.new(0, 40, 0, 20),
            Position = UDim2.new(1, -52, 0.5, -10),
            BackgroundColor3 = Color3.fromRGB(40, 44, 58),
            BorderSizePixel = 0,
        }, row)
        addCorner(track, 10)
        local knob = inst("Frame", {
            Size = UDim2.new(0, 14, 0, 14),
            Position = UDim2.new(0, 3, 0.5, -7),
            BackgroundColor3 = Color3.fromRGB(214, 219, 232),
            BorderSizePixel = 0,
            ZIndex = 2,
        }, track)
        addCorner(knob, 7)
        local function setVisual(v, instant)
            local on = v and true or false
            local targetBg = on and THEME.accent or Color3.fromRGB(40, 44, 58)
            local targetKnobBg = on and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(214, 219, 232)
            local targetPos = on and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7)
            if instant or not TweenService then
                track.BackgroundColor3 = targetBg
                knob.BackgroundColor3 = targetKnobBg
                knob.Position = targetPos
            else
                TweenService:Create(track, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                    BackgroundColor3 = targetBg,
                }):Play()
                TweenService:Create(knob, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                    Position = targetPos,
                    BackgroundColor3 = targetKnobBg,
                }):Play()
            end
        end
        setVisual(C[key] and true or false, true)
        local widget = {
            set = function(v)
                C[key] = v and true or false
                setVisual(C[key])
            end,
            get = function() return C[key] end,
        }
        S.widgets[key] = widget
        -- a dedicated button prevents child clicks / touch emulation from firing twice
        local hit = inst("TextButton", {
            Name = "ToggleHit",
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 8,
        }, row)
        hit.MouseEnter:Connect(function()
            row.BackgroundColor3 = THEME.rowHi
        end)
        hit.MouseLeave:Connect(function()
            row.BackgroundColor3 = THEME.row
        end)
        hit.MouseButton1Click:Connect(function()
            local nextState = not C[key]
            C[key] = nextState
            setVisual(nextState)
            onChanged(key, nextState)
        end)
        if __VH.isBindableKey(key) then
            makeBindControls(row, key)
        end
        return widget
    end

    local function addToggleRow(parent, order, key, label, risky)
        local row = makeRow(parent, order, 40)
        local lbl = inst("TextLabel", {
            Size = UDim2.new(1, -284, 1, 0),
            Position = UDim2.new(0, 14, 0, 0),
            BackgroundTransparency = 1,
            Text = label,
            Font = Enum.Font.GothamMedium,
            TextSize = 13,
            TextColor3 = THEME.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)
        if risky then
            local badge = inst("TextLabel", {
                Size = UDim2.new(0, 42, 0, 17),
                Position = UDim2.new(1, -262, 0.5, -8.5),
                BackgroundColor3 = Color3.fromRGB(58, 22, 30),
                BorderSizePixel = 0,
                Text = "RISKY",
                Font = Enum.Font.GothamBold,
                TextSize = 9,
                TextColor3 = THEME.accent,
                TextXAlignment = Enum.TextXAlignment.Center,
            }, row)
            addCorner(badge, 4)
        end
        return registerToggle(row, key, risky)
    end

    local function addSliderRow(parent, order, key, label, minV, maxV, step)
        local row = makeRow(parent, order, 50)
        local valueLabel = inst("TextLabel", {
            Size = UDim2.new(0, 64, 0, 20),
            Position = UDim2.new(1, -78, 0, 5),
            BackgroundColor3 = THEME.field,
            BorderSizePixel = 0,
            Text = "",
            Font = Enum.Font.Code,
            TextSize = 11,
            TextColor3 = THEME.accent,
            TextXAlignment = Enum.TextXAlignment.Center,
        }, row)
        addCorner(valueLabel, 5)
        inst("TextLabel", {
            Size = UDim2.new(1, -130, 0, 22),
            Position = UDim2.new(0, 14, 0, 4),
            BackgroundTransparency = 1,
            Text = label,
            Font = Enum.Font.GothamMedium,
            TextSize = 13,
            TextColor3 = THEME.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)
        local hit = inst("Frame", {
            Size = UDim2.new(1, -28, 0, 20),
            Position = UDim2.new(0, 14, 0, 27),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
        }, row)
        local track = inst("Frame", {
            Size = UDim2.new(1, 0, 0, 5),
            Position = UDim2.new(0, 0, 0.5, -2.5),
            BackgroundColor3 = Color3.fromRGB(40, 44, 58),
            BorderSizePixel = 0,
            ClipsDescendants = false,
        }, hit)
        addCorner(track, 3)
        local fill = inst("Frame", {
            Size = UDim2.new(0, 0, 1, 0),
            BackgroundColor3 = THEME.accent,
            BorderSizePixel = 0,
        }, track)
        addCorner(fill, 3)
        local fillGrad = Instance.new("UIGradient")
        fillGrad.Color = ColorSequence.new(THEME.accent, THEME.accent2)
        fillGrad.Parent = fill
        local knob = inst("Frame", {
            Size = UDim2.new(0, 12, 0, 12),
            Position = UDim2.new(0, -6, 0.5, -6),
            BackgroundColor3 = Color3.fromRGB(250, 250, 255),
            BorderSizePixel = 0,
            ZIndex = 3,
        }, track)
        addCorner(knob, 6)
        local stepV = tonumber(step) or 1
        if stepV <= 0 then stepV = 1 end
        local function formatVal(v)
            if stepV >= 1 then return tostring(__VH.round(v)) end
            return string.format("%.2f", v)
        end
        local widget
        local function setValue(v, fire)
            v = tonumber(v) or minV
            v = __VH.clamp(v, minV, maxV)
            C[key] = v
            local frac = (maxV > minV) and ((v - minV) / (maxV - minV)) or 0
            fill.Size = UDim2.new(frac, 0, 1, 0)
            knob.Position = UDim2.new(frac, -6, 0.5, -6)
            valueLabel.Text = formatVal(v)
            if fire then onChanged(key, v) end
        end
        widget = { set = function(v) setValue(v, false) end, get = function() return C[key] end }
        S.widgets[key] = widget
        setValue(C[key] ~= nil and C[key] or minV, false)
        local dragging = false
        local function setFromInput(posX)
            local rel = __VH.clamp((posX - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
            local raw = minV + (maxV - minV) * rel
            raw = minV + math.floor((raw - minV) / stepV + 0.5) * stepV
            raw = __VH.clamp(raw, minV, maxV)
            if raw ~= C[key] then setValue(raw, true) end
        end
        hit.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                setFromInput(input.Position.X)
            end
        end)
        __VH.trackConn(UserInputService.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                setFromInput(input.Position.X)
            end
        end))
        __VH.trackConn(UserInputService.InputEnded:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                dragging = false
            end
        end))
        return widget
    end

    local function addDropdownRow(parent, order, key, label, options)
        local row = makeRow(parent, order, 40)
        inst("TextLabel", {
            Size = UDim2.new(1, -246, 1, 0),
            Position = UDim2.new(0, 14, 0, 0),
            BackgroundTransparency = 1,
            Text = label,
            Font = Enum.Font.GothamMedium,
            TextSize = 13,
            TextColor3 = THEME.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)
        local btn = inst("TextButton", {
            Size = UDim2.new(0, 200, 0, 26),
            Position = UDim2.new(1, -214, 0.5, -13),
            BackgroundColor3 = THEME.field,
            BorderSizePixel = 0,
            Text = "  " .. tostring(C[key]) .. "   >",
            Font = Enum.Font.Gotham,
            TextSize = 12,
            TextColor3 = THEME.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            AutoButtonColor = false,
        }, row)
        addCorner(btn, 6)
        addStroke(btn, THEME.line, 1, 0.1)
        btn.MouseEnter:Connect(function() btn.BackgroundColor3 = THEME.rowHi end)
        btn.MouseLeave:Connect(function() btn.BackgroundColor3 = THEME.field end)
        local widget = { set = function(v)
            C[key] = v
            btn.Text = "  " .. tostring(v) .. "   >"
        end }
        S.widgets[key] = widget
        btn.MouseButton1Click:Connect(function()
            openDropdown(btn, options, C[key], function(opt)
                if C[key] == opt then return end
                widget.set(opt)
                onChanged(key, opt)
            end)
        end)
        return widget
    end

    local function addTextboxRow(parent, order, key, label, placeholder)
        local row = makeRow(parent, order, 40)
        inst("TextLabel", {
            Size = UDim2.new(1, -310, 1, 0),
            Position = UDim2.new(0, 14, 0, 0),
            BackgroundTransparency = 1,
            Text = label,
            Font = Enum.Font.GothamMedium,
            TextSize = 13,
            TextColor3 = THEME.text,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, row)
        local box = inst("TextBox", {
            Size = UDim2.new(0, 250, 0, 26),
            Position = UDim2.new(1, -264, 0.5, -13),
            BackgroundColor3 = THEME.field,
            BorderSizePixel = 0,
            Text = tostring(C[key] or ""),
            PlaceholderText = placeholder or "",
            PlaceholderColor3 = Color3.fromRGB(95, 102, 120),
            Font = Enum.Font.Code,
            TextSize = 12,
            TextColor3 = THEME.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            ClearTextOnFocus = false,
        }, row)
        local p = Instance.new("UIPadding")
        p.PaddingLeft = UDim.new(0, 8)
        p.PaddingRight = UDim.new(0, 8)
        p.Parent = box
        addCorner(box, 6)
        addStroke(box, THEME.line, 1, 0.1)
        local widget = { set = function(v)
            C[key] = tostring(v or "")
            box.Text = tostring(v or "")
        end, box = box }
        S.widgets[key] = widget
        box.FocusLost:Connect(function()
            local val = box.Text
            if C[key] ~= val then
                C[key] = val
                onChanged(key, val)
            end
        end)
        return widget
    end

    local function addButtonRow(parent, order, label, btnText, callback)
        local row = makeRow(parent, order, 44)
        inst("TextLabel", {
            Size = UDim2.new(1, -214, 1, 0),
            Position = UDim2.new(0, 14, 0, 0),
            BackgroundTransparency = 1,
            Text = label,
            Font = Enum.Font.GothamMedium,
            TextSize = 13,
            TextColor3 = THEME.text,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, row)
        local btn = inst("TextButton", {
            Size = UDim2.new(0, 164, 0, 28),
            Position = UDim2.new(1, -178, 0.5, -14),
            BackgroundColor3 = Color3.fromRGB(50, 24, 32),
            BorderSizePixel = 0,
            Text = btnText,
            Font = Enum.Font.GothamBold,
            TextSize = 11,
            TextColor3 = THEME.accent,
            AutoButtonColor = false,
        }, row)
        addCorner(btn, 6)
        addStroke(btn, THEME.accent, 1, 0.55)
        btn.MouseEnter:Connect(function() btn.BackgroundColor3 = Color3.fromRGB(64, 28, 38) end)
        btn.MouseLeave:Connect(function() btn.BackgroundColor3 = Color3.fromRGB(50, 24, 32) end)
        btn.MouseButton1Click:Connect(function()
            local ok, err = pcall(callback)
            if not ok then __VH.toast("action failed: " .. tostring(err)) end
        end)
        return btn
    end

    local function buildSpecPage(tabName, spec)
        local page = createPage(tabName)
        local sf = createScroll(page, 14)
        local order = 0
        for _, item in ipairs(spec) do
            order = order + 10
            local kind = item[1]
            if kind == "section" then
                addSection(sf, order, item[2])
            elseif kind == "info" then
                addInfo(sf, order, item[2])
            elseif kind == "gap" then
                addGap(sf, order, item[2])
            elseif kind == "toggle" then
                addToggleRow(sf, order, item[2], item[3], item[4])
            elseif kind == "slider" then
                addSliderRow(sf, order, item[2], item[3], item[4], item[5], item[6])
            elseif kind == "dropdown" then
                addDropdownRow(sf, order, item[2], item[3], item[4])
            elseif kind == "textbox" then
                addTextboxRow(sf, order, item[2], item[3], item[4])
            elseif kind == "button" then
                addButtonRow(sf, order, item[2], item[3], item[4])
            elseif kind == "menubind" then
                makeMenuBindRow(sf, order)
            end
        end
        return page, sf
    end

    ui.createPage = createPage
    ui.createScroll = createScroll
    ui.makeRow = makeRow
    ui.addSection = addSection
    ui.addInfo = addInfo
    ui.addGap = addGap
    ui.addToggleRow = addToggleRow
    ui.addSliderRow = addSliderRow
    ui.addDropdownRow = addDropdownRow
    ui.addTextboxRow = addTextboxRow
    ui.addButtonRow = addButtonRow
    ui.inst = inst
    ui.addCorner = addCorner
    ui.addStroke = addStroke
    ui.openDropdown = openDropdown
    ui.closePopup = closePopup
    ui.THEME = THEME
    -- ============================================================
    -- PAGE SPECS (COMBAT / ESP / MOVEMENT / VEHICLE / CHARACTER / SKINS / LOOT)
    -- ============================================================
    buildSpecPage("COMBAT", {
        { "section", "Aimbot" },
        { "toggle", "aimbot", "Aimbot" },
        { "dropdown", "aimbotMode", "Aim Mode", { "Silent", "Camera", "Ragebot" } },
        { "dropdown", "aimbotPart", "Aim Part", { "Head", "Torso" } },
        { "slider", "aimbotFov", "Aimbot FOV", 10, 360, 1 },
        { "slider", "aimbotSmooth", "Camera Smooth", 0.02, 1, 0.01 },
        { "toggle", "showFov", "Show Aimbot FOV Circle" },
        { "toggle", "aimbotAutoFire", "Auto Fire" },
        { "toggle", "visibleOnly", "Visible Only (skip targets behind walls)" },
        { "toggle", "ignoreCivilians", "Ignore Civilians (skip no-team / no-damage players)" },
        { "toggle", "smartRoles", "Smart Role Finder (attrs + team + FireFx + body color)" },
        { "toggle", "triggerBot", "Trigger Bot" },
        { "toggle", "autoReload", "Auto Reload (0 rounds)" },
        { "toggle", "instaReload", "Insta Reload (0.1 ms per-frame reload spam)" },
        { "toggle", "autoSwitch", "Auto Switch Weapon On Empty Mag" },
        { "toggle", "rapidFire", "Rapid Fire (0.03s floor)" },
        { "toggle", "smartRapidFire", "Smart Rapid Fire (stop at 150 dmg / dead, switch target)" },
        { "toggle", "nospread", "No Spread (Noscopes)" },
        { "toggle", "teamCheck", "Team Check (skip teammates)" },
        { "info", "No gun in hand means no aimbot, trigger bot, auto kill or auto switch. Camera aims the view and Ragebot snaps it; Silent keeps the camera still and redirects ROB RUSH's own Fire remote shots onto the target while holding Mouse1 (Auto Fire lets it fire itself). Auto Reload sends Reload at 0 rounds; Insta Reload resends Reload every 0.1 ms (every RenderStepped frame during a 0.35s burst), clears the local Reloading lock and stages the magazine full so a long server ReloadTime never blocks firing. Auto Switch fires Equip for another loaded weapon instead of waiting out the reload timer. Smart Rapid Fire tracks confirmed damage per target (HitConfirm): once 150 damage lands, or the target dies / goes Down / appears in KillFeed, fire stops on that player and Auto Kill immediately moves to the next target; pending shots are capped to the remaining HP + Armor so a mag is never dumped into a dead body. Hit Log + Miss Log: every HitConfirm prints/prints-on-HUD victim name, damage and hitchance; every skipped or failed target logs victim name, miss reason and hitchance (civilian filter, behind wall, blocked by cover, shot did not register). A miss logged as target was civilian learns that player as Civilian for the session (cleared only if FireFx shows them shooting) so they are never picked again. Mobile: touch tap fires an aim pulse, floating RR button opens the menu, adaptive UIScale fits the window, FLY/NC/AIM/AK/LOOT/EMO touch buttons and UP/DN fly hold buttons. Emotes: H opens the emote wheel (Take the L, Floss, Orange Justice, Best Mates, Electro Shuffle, Fresh, Reanimated, Ride the Pony, Default Dance, Hype, Twist, Laugh It Up, Whip, The Worm, Macarena, Groove Jam); each plays a real R6/R15 Motor6D joint animation and also fires a game emote remote / Humanoid:PlayEmote when available. No Spread rebuilds every native Fire ray along the exact view-center line with zero cone, so unscoped noscopes and hipfire land on the crosshair. Visible Only skips targets behind walls. Ignore Civilians skips anyone who has not fired since spawning (FireFx shooter rule) across aimbot, trigger bot and auto kill. Team Check skips everyone on your own team for aimbot, trigger bot and auto kill. Shots through walls are never faked: every pellet is a real raycast, cover-only shots are refused without spending ammo. Trigger Bot fires on whoever is under your mouse or crosshair. Anyone in a Green safezone is always skipped." },
        { "section", "Resolver" },
        { "toggle", "resolver", "Resolver (Lead Moving Targets)" },
        { "toggle", "resolverAdaptive", "Adaptive Resolver (acceleration + stale reset)" },
        { "dropdown", "resolverMode", "Resolver Mode", { "Hybrid", "Velocity", "Delta", "MoveDir", "LookVector", "Zero" } },
        { "slider", "resolverPrediction", "Lead Time (s)", 0, 0.3, 0.01 },
        { "info", "Resolver predicts where the target will be when the shot lands and leads aimbot, silent aim, trigger bot and auto kill by velocity x lead time, plus half your ping capped at 0.12s. Hybrid samples actual movement so a spoofed high velocity cannot drag the aim point off target; Velocity uses AssemblyLinearVelocity; Delta uses smoothed position change; MoveDir uses Humanoid.MoveDirection x WalkSpeed; LookVector leads along the root facing; Zero is a stationary hold for desync/anti-aim targets. Adaptive Resolver resets history on teleport/respawn jumps, halves lead until two samples exist, drops spoofed velocity while the measured position is still, adapts faster to strafe changes, and adds a bounded acceleration term (max 14 studs offset) so strafing targets stay on the predicted path. Lead Time 0.12s is the default; tune up for fast targets or high ping." },
        { "section", "Auto Kill" },
        { "toggle", "autoKill", "Auto Kill", true },
        { "slider", "autoKillRange", "Target Range", 30, 1000, 5 },
        { "dropdown", "targetPriority", "Target Priority", { "Smart", "Nearest", "Lowest HP", "Highest Bag", "Shooter", "Locked" } },
        { "toggle", "autoKillSticky", "Sticky Target Lock (keeps a winning target briefly)" },
        { "toggle", "ammoGuard", "Ammo Guard (No Wasted Shots)" },
        { "info", "Auto Kill always aims for the head, ignores camera FOV and visibleOnly, and never shoots through walls: every pellet ray is real, so cover-only shots return blocked without calling Fire and without spending ammo. Smart scoring prefers visible targets, low HP, low Armor, fewer shots-to-kill, people facing you or firing at you (Shooter/FireFx), with a small nudge toward high bag value. Sticky Target Lock keeps a live target unless another target beats its score by more than 20 (or a pending-shot target is still alive), and clears the lock the moment the target dies, reaches 150 confirmed damage, leaves range, enters a green safezone, or is blacklisted. Ammo Guard + Smart Rapid Fire track in-flight shots and confirmed HitConfirm damage per victim: firing pauses once pending shots cover the remaining HP + Armor, HitConfirm spends pending shots and adds damage, KillFeed/Down/death marks the target done and Auto Kill switches to the next player in the same frame. Shots To Kill counts armor as extra health. Nearest, Lowest HP, Highest Bag, Shooter (Criminal who fired) and Locked swap the score; Locked keeps the current priority target until it is gone." },
        { "section", "Kill Info" },
        { "toggle", "shotsToKill", "Shots To Kill ESP" },
    })

    buildSpecPage("VISUALS", {
        { "toggle", "esp", "Master ESP" },
        { "toggle", "playerEsp", "Player ESP" },
        { "toggle", "civilianEsp", "Civilian ESP" },
        { "toggle", "boxEsp", "Full Box" },
        { "toggle", "cornerBoxes", "Corner Boxes" },
        { "toggle", "healthBar", "Health Bar" },
        { "toggle", "armorEsp", "Armor ESP (Bar + Value)" },
        { "toggle", "hpTextEsp", "Health Text (HP)" },
        { "toggle", "nameEsp", "Player Name" },
        { "toggle", "roleEsp", "Role Tag (Police / Civilian / Criminal / SAFE)" },
        { "toggle", "distEsp", "Distance" },
        { "toggle", "weaponEsp", "Weapon Icon + Name" },
        { "toggle", "bagEsp", "Bag Value ESP" },
        { "toggle", "tracerEsp", "Tracers" },
        { "toggle", "headDot", "Head Dot" },
        { "toggle", "offscreenEsp", "Offscreen Arrows" },
        { "section", "Chams & Skeleton" },
        { "toggle", "chams", "Player Chams (Highlight)" },
        { "toggle", "chamsThroughWalls", "Player Chams Through Walls" },
        { "dropdown", "chamsColorMode", "Chams Color Mode", { "Role", "Cyan", "Purple", "Gold", "Lime", "Red", "Rainbow" } },
        { "slider", "chamsFill", "Chams Opacity (0.15 = solid, 0.95 = faint)", 0.15, 0.95, 0.05 },
        { "toggle", "chamsPulse", "Chams Pulse (breathing glow)" },
        { "toggle", "skeletonEsp", "Skeleton ESP" },
        { "info", "Chams paints a Highlight over each valid player (Police blue, Civilian gray, Criminal red, Priority cyan) with a white outline; Chams Color Mode overrides the role colors (Cyan, Purple, Gold, Lime, Red, Rainbow) and Chams Pulse breathes the fill transparency. Chams Through Walls keeps it visible behind cover. Skeleton ESP draws joint lines for R15 and R6 rigs. Armor ESP reads the character Armor attribute (max 50) as a blue bar plus AR value; Health Text adds the numeric HP; Bag Value shows carried cash; Head Dot marks the head; Offscreen Arrows point at in-range players outside the viewport in role colors. Anyone in a Green safezone gets a [ SAFE ZONE ] tag above their name." },
        { "section", "World" },
        { "toggle", "vehicleEsp", "Car ESP" },
        { "toggle", "vehicleOccupant", "Car ESP Driver Name" },
        { "toggle", "vehicleChams", "Car Chams (Highlight)" },
        { "toggle", "vehicleChamsThroughWalls", "Car Chams Through Walls" },
        { "slider", "vehicleChamsFill", "Car Chams Opacity (0.15 = solid, 0.95 = faint)", 0.15, 0.95, 0.05 },
        { "toggle", "lootEsp", "Loot / Prompt ESP" },
        { "slider", "espMaxDist", "Max ESP Distance", 50, 2000, 10 },
        { "info", "Car ESP boxes every VehicleSeat model found in Workspace and tags the driver name when occupied. Car Chams paints the whole vehicle with a Highlight: Police blue, SWAT / Armored red, truck / van yellow, everything else orange. Car Chams Through Walls uses AlwaysOnTop; Car Chams Opacity sets the fill. Loot ESP labels nearby loot prompts with value and distance." },
        { "section", "Targets" },
        { "info", "Open the TARGETS tab for the live player list: avatar, health, armor, distance, bag value, equipped weapon icon and priority lock. Click TARGET on a row so auto kill and aimbot prefer that player." },
        { "section", "Preview" },
        { "info", "The PREVIEW tab mirrors box, corners, health, armor, name, distance, weapon icon, shots to kill and skeleton." },
    })

    buildSpecPage("MOVEMENT", {
        { "section", "Character (Safe Caps)" },
        { "toggle", "spinbot", "Spinbot (Character)" },
        { "slider", "spinSpeed", "Spin Speed (deg/s, Cap 360)", 90, 360, 30 },
        { "toggle", "fly", "Character Fly (Stealth)" },
        { "toggle", "flySmart", "Smart Fly (inertia + hover assist)" },
        { "slider", "flySpeed", "Fly Speed (Stealth Cap 20)", 8, 20, 1 },
        { "toggle", "speedEnabled", "Custom Walk Speed" },
        { "slider", "walkSpeed", "Walk Speed (Safe Cap 24)", 8, 24, 1 },
        { "toggle", "jumpEnabled", "Custom Jump Power" },
        { "slider", "jumpPower", "Jump Power (Safe Cap 60)", 20, 60, 2 },
        { "toggle", "infiniteJump", "Infinite Jump (Capped + Cooldown)" },
        { "toggle", "noclip", "Noclip (High Risk)" },
        { "toggle", "noclipSmart", "Smart Noclip (phase only through geometry, solid on open ground)" },
        { "section", "Controls" },
        { "info", "Movement safety guard clamps every active preset to plausible limits: Walk Speed 24, Jump Power 60, Fly 20 total, Spin 360 deg/s, Car Fly 30/12, Infinite Jump 60 with a 0.30s cooldown. Character fly uses W A S D, Space to rise, LeftControl (or C) to descend and velocity-only motion (no PlatformStand, no CFrame teleport). Smart Fly eases toward the drive with inertia and hovers with no input; its floor guard raycasts the floor under the root every frame, blocks downward velocity at 2.9 studs clearance and snaps the character back up if anything ever pushes it below the floor, so it never goes underground or into the void. Smart Noclip only phases body parts while overlapping or moving into geometry, restores CanCollide on open ground, skips Tools and accessories, and shares the same ground probe: the body is lifted back above the floor and downward speed is zeroed if phasing would sink it through the floor. Car fly drives the seated vehicle with AssemblyLinearVelocity only, no PivotTo teleport; keys drive, release lets the car settle, and Void Protect refuses downward water/void pushes. Noclip still toggles CanCollide on character parts, which servers with strict movement audits may treat as an exploit, so keep it off on monitored servers. Controls are read even while the menu is open unless a text box is focused. On touch devices: adaptive UIScale fits the menu, the floating RR button toggles it, touch tap fires, and on-screen buttons cover AIM/AK/FLY/NC/LOOT/EMO plus UP/DN fly." },
    })

    buildSpecPage("VEHICLE", {
        { "section", "Car Fly" },
        { "toggle", "carFly", "Car Fly (sit in any car)", true },
        { "slider", "carFlySpeed", "Car Fly Speed (Safe Cap 30)", 10, 30, 1 },
        { "slider", "carFlyVertical", "Car Fly Vertical Speed (Cap 12)", 4, 12, 1 },
        { "toggle", "voidProtect", "Void & Water Protection" },
        { "info", "Car Fly velocity-drives the seated vehicle with camera-relative WASD, Space to rise, LeftControl/C to descend. No PivotTo or CFrame teleport; releasing keys lets normal vehicle physics settle. Caps: horizontal 30, vertical 12. Protection refuses downward movement into water and blocks downward commands below the map." },
    })

    buildSpecPage("STEALTH", {
        { "section", "Anti-Cheat Guard" },
        { "toggle", "stealthGuard", "Stealth Guard (Master) - humanized timing, no spam" },
        { "slider", "stealthJitter", "Remote Jitter (+/- seconds per send)", 0, 0.15, 0.005 },
        { "toggle", "stealthFireCap", "Fire Rate Cap (never exceed real weapon interval)" },
        { "toggle", "hideFromLogs", "Quiet Console (silence hub prints)" },
        { "info", "ROB RUSH runs a server-side audit (added Dec 13) over movement speed, remote cadence, shot directions and reload timing. Stealth Guard keeps every automated action inside client-plausible limits instead of lying to the server. When ON: Insta Reload per-frame spam is disabled and Reload walks the normal path with a token-bucket limiter (max 1 send per 0.35s), Rapid Fire is ignored, Fire respects the weapon's real FireInterval (minimum 0.075s) plus a random +/- jitter and a 2-burst token bucket, Equip/Action/Reload sends are rate limited, and every send gets human-looking jitter. Movement caps stay enforced regardless: Walk 24, Jump 60, Fly 20, Spin 360, Car Fly 30/12. Noclip is still CanCollide toggling and may be flagged by strict movement audits - keep it off on monitored servers. Nothing here can guarantee zero detection; it removes the obvious machine-cadence signatures that anti-cheat looks for." },
        { "section", "What Gets Limited" },
        { "info", "Stealth Guard actions: Fire cadence clamped to the weapon's real interval with +/- jitter; insta reload spam off; Reload token bucket 1/0.35s; Equip switch cooldown 0.45s; Action (auto sell / fence) rate capped; Car Fly speed capped; Noclip off by default. Turn Stealth Guard off only for testing on your own local server." },
    })

    buildSpecPage("LOOT", {
        { "toggle", "autoLoot", "Auto Loot Nearby (Safe Reach)" },
        { "slider", "lootRange", "Loot Range (Safe Cap 12)", 2, 12, 1 },
        { "textbox", "lootFilter", "Never Pick Up / Loot Filter", "comma separated: Quest, Key, Bomb" },
        { "toggle", "autoSell", "Auto Sell Bag at Fence" },
        { "toggle", "fenceWaypoint", "Fence Waypoint Arrow (when carrying loot)" },
        { "slider", "autoSellMin", "Auto Sell Min Bag Value", 0, 5000, 50 },
        { "info", "Auto Loot tracks every ProximityPrompt in Workspace, including interior sites like the Jewelry store, fires enabled loot prompts within the 12-stud safe reach and inside each prompt's own MaxActivationDistance, up to four prompts per pass, and throttles each prompt 0.55s. Hold prompts are fired instantly (fireproximityprompt, or a shortened local hold fallback). Panel prompts (Fence, shops, wardrobe) and ServerEnabled=false prompts are never looted. Fence Waypoint draws an on-screen arrow labelled FENCE pointing at the nearest harbor Fence whenever your bag holds loot or you just grabbed loot. Auto Sell calls Fence.Sell and reloads Fence.Info only while you stand within 18 studs of the harbor Fence (or when the bag hold is confirmed and the Action remote is present) with a non-empty bag worth at least Min Bag Value; it tries the Action remote as RemoteFunction or RemoteEvent and falls back to the Fence panel prompt if the remote is missing. It does not move your character." },
    })

    buildSpecPage("CUSTOMIZATION", {
        { "section", "Custom Character (Local Visual)" },
        { "dropdown", "customCharacter", "Custom Character", S.customCharacters },
        { "toggle", "customCharacterAnimate", "Idle Animation (bob + bat swing)" },
        { "button", "Remove the custom rig and show your avatar", "CLEAR CHARACTER", function()
            C.customCharacter = "None"
            if S.applyConfigToWidgets then pcall(S.applyConfigToWidgets) end
            if S.clearCustomCharacter then pcall(S.clearCustomCharacter) end
            S.saveDirty = true
            __VH.toast("custom character cleared")
        end },
        { "info", "Custom Character replaces only what YOU see on your own avatar: a local rig (Tung Tung Tung Sahur, Neon Runner, Golden Pharaoh, Frost Warden, Crimson Oni) is drawn in a hidden ViewportFrame overlay in the same protected parent as this menu, aligned to the active camera and placed at HumanoidRootPart each frame. Nothing is added to Workspace and no character part property is written; the real avatar stays untouched underneath, and the overlay hides in first person or when world geometry blocks sight of your character. Tung Tung Tung Sahur is the wooden kentongan log creature with big eyes, a toothy grin, bare feet, and a wooden bat that swings with the idle animation. Nothing is sent to the server, hitboxes and damage stay on your real character, and the rig auto-rebuilds on respawn and clears on None or unload." },
        { "section", "Gun Color (Local Visual)" },
        { "dropdown", "gunColor", "Gun Color", S.gunColorPresets },
        { "dropdown", "gunColorStyle", "Finish Style", S.gunStyles },
        { "slider", "gunColorSpeed", "Animated Color Speed", 0.1, 3, 0.1 },
        { "textbox", "gunColorCustom", "Custom Hex (#RRGGBB)", "#A855F7" },
        { "toggle", "gunColorAura", "Gun Aura Particles" },
        { "button", "Restore original gun materials and clear glow", "CLEAR GUN COLOR", function()
            C.gunColor = "Off"
            if S.applyConfigToWidgets then pcall(S.applyConfigToWidgets) end
            if S.clearGunColor then pcall(S.clearGunColor) end
            S.saveDirty = true
            __VH.toast("gun color cleared")
        end },
        { "info", "Gun Color recolors your held weapon locally: the Tool in your character, the first-person viewmodel under CurrentCamera, and a nearby weapon model matching the equipped weapon's Id/Name. Presets: Purple, Rainbow, Cyan, Gold, Crimson, Emerald, Pink, Ice, Fire, Galaxy, Toxic, Void, or Custom hex. Finish styles: Matte, Neon, Metallic, Glow (adds a Highlight glow). Rainbow/Fire/Ice/Galaxy/Toxic/Void animate at the chosen Speed. Gun Aura adds particles. Everything restores to the original Color and Material on Off, unequip/respawn, config reload, or unload. Purely visual, never touches ammo or damage." },
    })

    -- ============================================================
    -- TARGETS TAB    -- ============================================================
    -- TARGETS TAB
    -- ============================================================
    local function estimateBagValue(plr)
        return S.getPlayerBagValue(plr)
    end

    local targetsPage = createPage("TARGETS")
    local targetsScroll = createScroll(targetsPage, 10)
    -- header row
    local header = inst("Frame", {
        Size = UDim2.new(1, 0, 0, 20),
        BackgroundTransparency = 1,
        LayoutOrder = 0,
    }, targetsScroll)
    local headerCols = {
        { "PLAYER", 60 }, { "HEALTH", 176 }, { "DIST", 232 }, { "BAG VALUE", 292 }, { "WEAPON", 402 },
    }
    for _, col in ipairs(headerCols) do
        inst("TextLabel", {
            Size = UDim2.new(0, 150, 1, 0),
            Position = UDim2.new(0, col[2], 0, 0),
            BackgroundTransparency = 1,
            Text = col[1],
            Font = Enum.Font.GothamBold,
            TextSize = 10,
            TextColor3 = THEME.muted,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, header)
    end

    S.thumbCache = S.thumbCache or {}
    S.thumbFetching = S.thumbFetching or {}
    S.thumbFailed = S.thumbFailed or {}
    S.targetRows = S.targetRows or {}
    local refreshTargets

    local emptyTargets = inst("TextLabel", {
        Name = "EmptyTargets",
        Size = UDim2.new(1, 0, 0, 40),
        BackgroundTransparency = 1,
        Text = "no other players in this server",
        Font = Enum.Font.Gotham,
        TextSize = 13,
        TextColor3 = THEME.muted,
        TextXAlignment = Enum.TextXAlignment.Left,
        LayoutOrder = 9999,
        Visible = false,
    }, targetsScroll)
    local emptyPad = Instance.new("UIPadding")
    emptyPad.PaddingLeft = UDim.new(0, 10)
    emptyPad.Parent = emptyTargets

    local function fetchThumb(plr)
        local uid = plr.UserId
        if S.thumbCache[uid] or S.thumbFetching[uid] or S.thumbFailed[uid] then return end
        S.thumbFetching[uid] = true
        task.spawn(function()
            local ok, content = pcall(function()
                return Players:GetUserThumbnailAsync(uid, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
            end)
            S.thumbFetching[uid] = nil
            if ok and content then
                S.thumbCache[uid] = content
            else
                S.thumbFailed[uid] = true
            end
        end)
    end

    local function buildTargetRow(plr)
        local row = inst("Frame", {
            Name = "Target_" .. plr.Name,
            Size = UDim2.new(1, -2, 0, 58),
            BackgroundColor3 = THEME.row,
            BorderSizePixel = 0,
        }, targetsScroll)
        addCorner(row, 6)
        local priorityStroke = addStroke(row, THEME.accent, 1, 1)

        local avatar = inst("ImageLabel", {
            Size = UDim2.new(0, 44, 0, 44),
            Position = UDim2.new(0, 8, 0.5, -22),
            BackgroundColor3 = Color3.fromRGB(43, 49, 66),
            BorderSizePixel = 0,
            Image = S.thumbCache[plr.UserId] or "",
            ScaleType = Enum.ScaleType.Crop,
        }, row)
        addCorner(avatar, 5)

        local nameLabel = inst("TextLabel", {
            Size = UDim2.new(0, 168, 0, 20),
            Position = UDim2.new(0, 60, 0, 6),
            BackgroundTransparency = 1,
            Text = plr.DisplayName or plr.Name,
            Font = Enum.Font.GothamBold,
            TextSize = 13,
            TextColor3 = THEME.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)

        local hpBg = inst("Frame", {
            Size = UDim2.new(0, 104, 0, 8),
            Position = UDim2.new(0, 60, 0, 32),
            BackgroundColor3 = Color3.fromRGB(15, 17, 24),
            BorderSizePixel = 0,
        }, row)
        addCorner(hpBg, 4)
        local hpFill = inst("Frame", {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundColor3 = Color3.fromRGB(70, 220, 60),
            BorderSizePixel = 0,
        }, hpBg)
        addCorner(hpFill, 4)
        local hpText = inst("TextLabel", {
            Size = UDim2.new(0, 28, 0, 18),
            Position = UDim2.new(0, 170, 0, 27),
            BackgroundTransparency = 1,
            Text = "0",
            Font = Enum.Font.Code,
            TextSize = 11,
            TextColor3 = THEME.muted,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, row)
        local armorText = inst("TextLabel", {
            Size = UDim2.new(0, 34, 0, 18),
            Position = UDim2.new(0, 198, 0, 27),
            BackgroundTransparency = 1,
            Text = "",
            Font = Enum.Font.Code,
            TextSize = 11,
            TextColor3 = Color3.fromRGB(96, 176, 255),
            TextXAlignment = Enum.TextXAlignment.Left,
        }, row)

        local distLabel = inst("TextLabel", {
            Size = UDim2.new(0, 58, 0, 20),
            Position = UDim2.new(0, 232, 0, 19),
            BackgroundTransparency = 1,
            Text = "--",
            Font = Enum.Font.Code,
            TextSize = 13,
            TextColor3 = THEME.text,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, row)

        local bagLabel = inst("TextLabel", {
            Size = UDim2.new(0, 108, 0, 20),
            Position = UDim2.new(0, 292, 0, 19),
            BackgroundTransparency = 1,
            Text = "$0",
            Font = Enum.Font.Code,
            TextSize = 13,
            TextColor3 = Color3.fromRGB(120, 225, 140),
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)

        local iconBg = inst("Frame", {
            Size = UDim2.new(0, 34, 0, 34),
            Position = UDim2.new(0, 402, 0.5, -17),
            BackgroundColor3 = Color3.fromRGB(20, 24, 34),
            BorderSizePixel = 0,
        }, row)
        addCorner(iconBg, 5)
        addStroke(iconBg, Color3.fromRGB(255, 190, 70), 1, 0.55)
        local iconText = inst("TextLabel", {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = "--",
            Font = Enum.Font.GothamBold,
            TextSize = 11,
            TextColor3 = Color3.fromRGB(255, 190, 70),
            TextXAlignment = Enum.TextXAlignment.Center,
            TextYAlignment = Enum.TextYAlignment.Center,
        }, iconBg)

        local weaponLabel = inst("TextLabel", {
            Size = UDim2.new(0, 192, 0, 18),
            Position = UDim2.new(0, 442, 0, 10),
            BackgroundTransparency = 1,
            Text = "UNARMED",
            Font = Enum.Font.GothamBold,
            TextSize = 12,
            TextColor3 = THEME.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)
        local weaponSub = inst("TextLabel", {
            Size = UDim2.new(0, 192, 0, 16),
            Position = UDim2.new(0, 442, 0, 30),
            BackgroundTransparency = 1,
            Text = "no weapon equipped",
            Font = Enum.Font.Gotham,
            TextSize = 11,
            TextColor3 = THEME.muted,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)

        local targetBtn = inst("TextButton", {
            Size = UDim2.new(0, 82, 0, 23),
            Position = UDim2.new(1, -92, 0, 5),
            BackgroundColor3 = THEME.rowHi,
            BorderSizePixel = 0,
            Text = "TARGET",
            Font = Enum.Font.GothamBold,
            TextSize = 10,
            TextColor3 = THEME.accent,
            AutoButtonColor = true,
        }, row)
        addCorner(targetBtn, 5)
        targetBtn.MouseButton1Click:Connect(function()
            if S.isBlacklisted(plr) then
                __VH.toast("blacklisted players cannot be priority targets")
                return
            end
            if S.priorityTarget == plr then
                S.priorityTarget = nil
                __VH.toast("priority target cleared")
            else
                S.priorityTarget = plr
                __VH.toast("priority target: " .. plr.Name)
            end
            refreshTargets(true)
        end)
        local blacklistBtn = inst("TextButton", {
            Size = UDim2.new(0, 82, 0, 23),
            Position = UDim2.new(1, -92, 0, 30),
            BackgroundColor3 = THEME.rowHi,
            BorderSizePixel = 0,
            Text = "BLACKLIST",
            Font = Enum.Font.GothamBold,
            TextSize = 9,
            TextColor3 = THEME.muted,
            AutoButtonColor = true,
        }, row)
        addCorner(blacklistBtn, 5)
        blacklistBtn.MouseButton1Click:Connect(function()
            S.toggleBlacklist(plr)
        end)

        return {
            row = row, priorityStroke = priorityStroke, avatar = avatar,
            name = nameLabel, hpFill = hpFill, hpText = hpText, armorText = armorText,
            dist = distLabel, bag = bagLabel, iconText = iconText,
            weaponLabel = weaponLabel, weaponSub = weaponSub, targetBtn = targetBtn,
            blacklistBtn = blacklistBtn,
        }
    end

    local function updateTargetRow(rec, plr, lroot, order)
        rec.row.LayoutOrder = order
        local isTarget = (S.priorityTarget == plr)
        local isBlocked = S.isBlacklisted(plr)
        rec.priorityStroke.Transparency = isTarget and 0.2 or 1
        rec.row.BackgroundColor3 = isBlocked and Color3.fromRGB(48, 27, 33) or THEME.row

        local uid = plr.UserId
        rec.avatar.Image = S.thumbCache[uid] or ""
        fetchThumb(plr)

        local nameText = plr.DisplayName or plr.Name
        if plr.DisplayName and plr.DisplayName ~= plr.Name then
            nameText = plr.DisplayName .. "  @" .. plr.Name
        end
        local listRole = __VH.getPlayerRole(plr)
        local listRoleStyle = ROLE_STYLE[listRole]
        if C.roleEsp and listRoleStyle then
            nameText = nameText .. "  (" .. listRoleStyle.label .. ")"
        end
        if isBlocked then
            nameText = "[BLACKLIST]  " .. nameText
        end
        rec.name.Text = nameText
        rec.name.TextColor3 = isBlocked and THEME.danger or (isTarget and THEME.accent or (C.roleEsp and listRoleStyle and listRoleStyle.color or THEME.text))

        local char = plr.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local hp = hum and math.max(hum.Health, 0) or 0
        local maxHp = hum and math.max(hum.MaxHealth, 1) or 100
        local pct = __VH.clamp(hp / maxHp, 0, 1)
        rec.hpFill.Size = UDim2.new(pct, 0, 1, 0)
        rec.hpFill.BackgroundColor3 = Color3.fromRGB(__VH.round(255 * (1 - pct)), __VH.round(220 * pct), 60)
        rec.hpText.Text = tostring(__VH.round(hp))
        local armor = S.getPlayerArmor(plr, char)
        if rec.armorText then
            rec.armorText.Text = armor > 0 and ("A" .. tostring(__VH.round(armor))) or ""
        end

        local dist = -1
        local proot = char and char:FindFirstChild("HumanoidRootPart")
        if lroot and proot then dist = (proot.Position - lroot.Position).Magnitude end
        rec.dist.Text = dist >= 0 and (tostring(__VH.round(dist)) .. "m") or "--"

        rec.bag.Text = "$" .. __VH.formatNumber(estimateBagValue(plr))

        local info = __VH.getPlayerWeaponInfo(plr)
        rec.iconText.Text = info and info.code or "--"
        rec.weaponLabel.Text = info and info.name or "UNARMED"
        rec.weaponSub.Text = info and ((info.class or "Weapon") .. "  " .. tostring(__VH.round(info.singleDamage)) .. " dmg") or "no weapon equipped"

        rec.targetBtn.BackgroundColor3 = isTarget and THEME.accent or THEME.rowHi
        rec.targetBtn.Text = isTarget and "LOCKED" or "TARGET"
        rec.targetBtn.TextColor3 = isTarget and Color3.fromRGB(20, 20, 24) or THEME.accent
        if rec.blacklistBtn then
            rec.blacklistBtn.Text = isBlocked and "REMOVE" or "BLACKLIST"
            rec.blacklistBtn.BackgroundColor3 = isBlocked and Color3.fromRGB(64, 24, 28) or THEME.rowHi
            rec.blacklistBtn.TextColor3 = isBlocked and THEME.danger or THEME.muted
        end
    end

    function refreshTargets(force)
        if not targetsPage.Visible then return end
        local now = tick()
        if not force and now - (ui.lastTargets or 0) < 0.5 then return end
        ui.lastTargets = now

        local _, _, lroot = __VH.getChar()
        local list = {}
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LP then table.insert(list, plr) end
        end
        local priority = S.priorityTarget
        table.sort(list, function(a, b)
            if a == priority then return true end
            if b == priority then return false end
            return __VH.lower(a.Name) < __VH.lower(b.Name)
        end)

        local active = {}
        local order = 0
        for _, plr in ipairs(list) do
            order = order + 10
            active[plr] = true
            local rec = S.targetRows[plr]
            if not (rec and rec.row and rec.row.Parent) then
                rec = buildTargetRow(plr)
                S.targetRows[plr] = rec
            end
            updateTargetRow(rec, plr, lroot, order)
        end

        for plr, rec in pairs(S.targetRows) do
            if not active[plr] then
                if rec.row then pcall(function() rec.row:Destroy() end) end
                S.targetRows[plr] = nil
            end
        end

        if S.priorityTarget and not active[S.priorityTarget] then
            S.priorityTarget = nil
        end
        emptyTargets.Visible = (order == 0)
    end
    S.refreshTargets = function()
        refreshTargets(true)
    end
    ui.tickTargets = function()
        refreshTargets(false)
    end
    -- ============================================================
    -- BLACKLIST TAB
    -- ============================================================
    local blacklistPage = createPage("BLACKLIST")
    local blacklistScroll = createScroll(blacklistPage, 14)
    local blacklistRows = {}
    local blacklistSelected = nil
    local blacklistOrder = 0
    local function nextBlacklistOrder()
        blacklistOrder = blacklistOrder + 10
        return blacklistOrder
    end
    addSection(blacklistScroll, nextBlacklistOrder(), "Pick Player")
    addInfo(blacklistScroll, nextBlacklistOrder(), "Choose any player in the server and add them to the blacklist. Blacklisted players are never picked by Aimbot, Trigger Bot, Silent Aim, Auto Kill or Wallbang, cannot be set as Priority Target, and any bullet or pellet that would hit them is turned into a miss - so you cannot kill them and Auto Kill never will. The saved list persists in the config file and also works when that user rejoins later.")
    local pickRow = makeRow(blacklistScroll, nextBlacklistOrder(), 46)
    inst("TextLabel", {
        Size = UDim2.new(1, -280, 1, 0),
        Position = UDim2.new(0, 14, 0, 0),
        BackgroundTransparency = 1,
        Text = "Select Player",
        Font = Enum.Font.GothamMedium,
        TextSize = 14,
        TextColor3 = THEME.text,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, pickRow)
    local pickBtn = inst("TextButton", {
        Name = "BlacklistPickPlayer",
        Size = UDim2.new(0, 250, 0, 30),
        Position = UDim2.new(1, -264, 0.5, -15),
        BackgroundColor3 = THEME.field,
        BorderSizePixel = 0,
        Text = "  SELECT PLAYER...   >",
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextColor3 = THEME.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        AutoButtonColor = true,
    }, pickRow)
    addCorner(pickBtn, 5)
    addStroke(pickBtn, Color3.fromRGB(52, 60, 82), 1, 0.2)
    pickBtn.MouseButton1Click:Connect(function()
        local list = {}
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LP then table.insert(list, plr) end
        end
        table.sort(list, function(a, b) return __VH.lower(a.Name) < __VH.lower(b.Name) end)
        if #list == 0 then
            __VH.toast("no other players in this server")
            return
        end
        local options, map = {}, {}
        for _, plr in ipairs(list) do
            local text = plr.Name
            if plr.DisplayName and plr.DisplayName ~= plr.Name then
                text = plr.DisplayName .. " (@" .. plr.Name .. ")"
            end
            if S.isBlacklisted(plr) then text = text .. "  [BLACKLISTED]" end
            local unique = text
            local n = 1
            while map[unique] do
                n = n + 1
                unique = text .. " " .. tostring(n)
            end
            options[#options + 1] = unique
            map[unique] = plr
        end
        openDropdown(pickBtn, options, nil, function(opt)
            local plr = map[opt]
            if not plr then return end
            blacklistSelected = plr
            pickBtn.Text = "  " .. tostring(plr.Name) .. "   >"
        end)
    end)
    addButtonRow(blacklistScroll, nextBlacklistOrder(), "Add the selected player to the blacklist", "ADD SELECTED", function()
        local plr = blacklistSelected
        if not plr then
            __VH.toast("pick a player first")
            return
        end
        if S.isBlacklisted(plr) then
            __VH.toast(plr.Name .. " is already blacklisted")
            return
        end
        S.addBlacklist(plr)
    end)
    addButtonRow(blacklistScroll, nextBlacklistOrder(), "Wipe every blacklisted user", "CLEAR BLACKLIST", function()
        if not (C.blacklist and #C.blacklist > 0) then
            __VH.toast("blacklist is empty")
            return
        end
        S.clearBlacklist()
    end)
    addSection(blacklistScroll, nextBlacklistOrder(), "Blacklisted Players")
    local blacklistEmpty = inst("TextLabel", {
        Name = "BlacklistEmpty",
        Size = UDim2.new(1, 0, 0, 34),
        BackgroundTransparency = 1,
        Text = "no players blacklisted yet",
        Font = Enum.Font.Gotham,
        TextSize = 13,
        TextColor3 = THEME.muted,
        TextXAlignment = Enum.TextXAlignment.Left,
        LayoutOrder = 900,
    }, blacklistScroll)
    local emptyPad = Instance.new("UIPadding")
    emptyPad.PaddingLeft = UDim.new(0, 12)
    emptyPad.Parent = blacklistEmpty

    local function clearBlacklistRows()
        for _, row in ipairs(blacklistRows) do
            pcall(function() row:Destroy() end)
        end
        blacklistRows = {}
    end

    local function refreshBlacklistUI()
        if not blacklistPage.Visible then return end
        clearBlacklistRows()
        local entries = C.blacklist or {}
        if #entries == 0 then
            blacklistEmpty.Visible = true
            return
        end
        blacklistEmpty.Visible = false
        local sorted = {}
        for _, entry in ipairs(entries) do
            if type(entry) == "table" and tonumber(entry.id) then table.insert(sorted, entry) end
        end
        table.sort(sorted, function(a, b)
            local an = __VH.lower(a.name or "")
            local bn = __VH.lower(b.name or "")
            if an == bn then return tonumber(a.id) < tonumber(b.id) end
            return an < bn
        end)
        for i, entry in ipairs(sorted) do
            local id = tonumber(entry.id)
            local live = Players:GetPlayerByUserId(id)
            local row = makeRow(blacklistScroll, 1000 + i * 10, 42)
            row.Name = "Blacklist_" .. tostring(id)
            local label
            if live then
                label = (live.DisplayName and live.DisplayName ~= live.Name)
                    and (live.DisplayName .. " (@" .. live.Name .. ")") or live.Name
            else
                local stored = tostring(entry.name or "")
                if stored == "" then stored = "unknown" end
                label = stored .. "  (offline)"
            end
            inst("TextLabel", {
                Size = UDim2.new(1, -260, 0, 18),
                Position = UDim2.new(0, 12, 0, 4),
                BackgroundTransparency = 1,
                Text = label,
                Font = Enum.Font.GothamBold,
                TextSize = 13,
                TextColor3 = THEME.danger,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
            }, row)
            inst("TextLabel", {
                Size = UDim2.new(1, -260, 0, 14),
                Position = UDim2.new(0, 12, 0, 22),
                BackgroundTransparency = 1,
                Text = "User ID " .. tostring(id) .. (live and "  -  in server" or "  -  saved"),
                Font = Enum.Font.Code,
                TextSize = 10,
                TextColor3 = THEME.muted,
                TextXAlignment = Enum.TextXAlignment.Left,
            }, row)
            local removeBtn = inst("TextButton", {
                Size = UDim2.new(0, 110, 0, 28),
                Position = UDim2.new(1, -122, 0.5, -14),
                BackgroundColor3 = Color3.fromRGB(64, 24, 28),
                BorderSizePixel = 0,
                Text = "REMOVE",
                Font = Enum.Font.GothamBold,
                TextSize = 10,
                TextColor3 = THEME.danger,
                AutoButtonColor = true,
            }, row)
            addCorner(removeBtn, 5)
            addStroke(removeBtn, THEME.danger, 1, 0.4)
            removeBtn.MouseButton1Click:Connect(function()
                S.removeBlacklistId(id)
            end)
            table.insert(blacklistRows, row)
        end
    end
    S.refreshBlacklistUI = refreshBlacklistUI
    -- ============================================================
    -- PREVIEW TAB (ESP, CAR, CHARACTER, SKIN)
    -- ============================================================
    local previewPage = createPage("PREVIEW")
    S.preview = S.preview or {}
    local P = S.preview

    local function makePreviewCard(x, y, title, sub)
        local card = inst("Frame", {
            Size = UDim2.new(0, 375, 0, 238),
            Position = UDim2.new(0, x, 0, y),
            BackgroundColor3 = THEME.row,
            BorderSizePixel = 0,
        }, previewPage)
        addCorner(card, 8)
        addStroke(card, Color3.fromRGB(42, 48, 66), 1, 0.3)
        inst("TextLabel", {
            Size = UDim2.new(0, 200, 0, 22),
            Position = UDim2.new(0, 10, 0, 3),
            BackgroundTransparency = 1,
            Text = title,
            Font = Enum.Font.GothamBold,
            TextSize = 11,
            TextColor3 = THEME.accent,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, card)
        local subLabel = inst("TextLabel", {
            Size = UDim2.new(0, 190, 0, 22),
            Position = UDim2.new(1, -200, 0, 3),
            BackgroundTransparency = 1,
            Text = sub or "",
            Font = Enum.Font.Gotham,
            TextSize = 11,
            TextColor3 = THEME.muted,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
        return card, subLabel
    end

    -- ESP preview card
    local espCard = makePreviewCard(0, 0, "ESP PREVIEW", "live option mirror")
    local espContent = inst("Frame", {
        Size = UDim2.new(1, -12, 1, -32),
        Position = UDim2.new(0, 6, 0, 26),
        BackgroundColor3 = Color3.fromRGB(12, 15, 22),
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, espCard)
    addCorner(espContent, 6)
    local ESP_RED = Color3.fromRGB(255, 72, 82)
    local ESP_LINE = Color3.fromRGB(70, 82, 110)
    -- mock background lines for depth
    for i = 0, 5 do
        inst("Frame", {
            Size = UDim2.new(1, 0, 0, 1),
            Position = UDim2.new(0, 0, 0, 22 + i * 34),
            BackgroundColor3 = Color3.fromRGB(22, 27, 40),
            BorderSizePixel = 0,
        }, espContent)
    end
    local function dummyPart(x, y, w, h, color)
        local f = inst("Frame", {
            Size = UDim2.new(0, w, 0, h),
            Position = UDim2.new(0, x, 0, y),
            BackgroundColor3 = color,
            BorderSizePixel = 0,
        }, espContent)
        addCorner(f, 4)
        return f
    end
    local dummyHead = dummyPart(164, 34, 34, 34, Color3.fromRGB(255, 204, 153))
    local dummyTorso = dummyPart(157, 68, 48, 50, Color3.fromRGB(40, 110, 200))
    local dummyArmL = dummyPart(143, 70, 14, 44, Color3.fromRGB(40, 110, 200))
    local dummyArmR = dummyPart(205, 70, 14, 44, Color3.fromRGB(40, 110, 200))
    local dummyLegL = dummyPart(159, 118, 20, 44, Color3.fromRGB(35, 90, 45))
    local dummyLegR = dummyPart(181, 118, 20, 44, Color3.fromRGB(35, 90, 45))

    local bx, by, bw, bh = 131, 18, 100, 150
    local fullBox = inst("Frame", {
        Size = UDim2.new(0, bw, 0, bh),
        Position = UDim2.new(0, bx, 0, by),
        BackgroundTransparency = 1,
        BorderColor3 = ESP_RED,
        BorderSizePixel = 1,
    }, espContent)
    local espCorners = {}
    local cornerDefs = {
        { bx, by, 24, 2 }, { bx, by, 2, 24 },
        { bx + bw - 24, by, 24, 2 }, { bx + bw - 2, by, 2, 24 },
        { bx, by + bh - 2, 24, 2 }, { bx, by + bh - 24, 2, 24 },
        { bx + bw - 24, by + bh - 2, 24, 2 }, { bx + bw - 2, by + bh - 24, 2, 24 },
    }
    for _, d in ipairs(cornerDefs) do
        local line = inst("Frame", {
            Size = UDim2.new(0, d[3], 0, d[4]),
            Position = UDim2.new(0, d[1], 0, d[2]),
            BackgroundColor3 = ESP_RED,
            BorderSizePixel = 0,
        }, espContent)
        table.insert(espCorners, line)
    end
    local hpBg = inst("Frame", {
        Size = UDim2.new(0, 4, 0, bh),
        Position = UDim2.new(0, bx - 8, 0, by),
        BackgroundColor3 = Color3.fromRGB(26, 31, 43),
        BorderSizePixel = 0,
    }, espContent)
    addCorner(hpBg, 2)
    local hpBar = inst("Frame", {
        Size = UDim2.new(0, 4, 0, __VH.round(bh * 0.62)),
        Position = UDim2.new(0, bx - 8, 0, by + bh - __VH.round(bh * 0.62)),
        BackgroundColor3 = Color3.fromRGB(70, 220, 110),
        BorderSizePixel = 0,
    }, espContent)
    addCorner(hpBar, 2)
    local armorBg = inst("Frame", {
        Size = UDim2.new(0, 4, 0, bh),
        Position = UDim2.new(0, bx - 14, 0, by),
        BackgroundColor3 = Color3.fromRGB(26, 31, 43),
        BorderSizePixel = 0,
    }, espContent)
    addCorner(armorBg, 2)
    local armorBar = inst("Frame", {
        Size = UDim2.new(0, 4, 0, __VH.round(bh * 0.5)),
        Position = UDim2.new(0, bx - 14, 0, by + bh - __VH.round(bh * 0.5)),
        BackgroundColor3 = Color3.fromRGB(96, 176, 255),
        BorderSizePixel = 0,
    }, espContent)
    addCorner(armorBar, 2)
    local prevArmor = inst("TextLabel", {
        Size = UDim2.new(0, 64, 0, 14),
        Position = UDim2.new(0, bx + bw + 2, 0, by + 40),
        BackgroundTransparency = 1,
        Text = "AR 50",
        Font = Enum.Font.Code,
        TextSize = 10,
        TextColor3 = Color3.fromRGB(96, 176, 255),
        TextXAlignment = Enum.TextXAlignment.Left,
    }, espContent)
    local skeletonSegs = {}
    local function addSkelSeg(x1, y1, x2, y2)
        local w = math.max(math.abs(x2 - x1), 2)
        local h = math.max(math.abs(y2 - y1), 2)
        local seg = inst("Frame", {
            Size = UDim2.new(0, w, 0, h),
            Position = UDim2.new(0, math.min(x1, x2) - 1, 0, math.min(y1, y2) - 1),
            BackgroundColor3 = Color3.fromRGB(255, 130, 138),
            BorderSizePixel = 0,
            ZIndex = 4,
            Visible = false,
        }, espContent)
        table.insert(skeletonSegs, seg)
    end
    addSkelSeg(181, 51, 181, 70)
    addSkelSeg(181, 70, 181, 115)
    addSkelSeg(181, 78, 150, 74)
    addSkelSeg(150, 74, 150, 96)
    addSkelSeg(150, 96, 150, 114)
    addSkelSeg(181, 78, 212, 74)
    addSkelSeg(212, 74, 212, 96)
    addSkelSeg(212, 96, 212, 114)
    addSkelSeg(181, 115, 166, 120)
    addSkelSeg(166, 120, 168, 142)
    addSkelSeg(168, 142, 166, 162)
    addSkelSeg(181, 115, 194, 120)
    addSkelSeg(194, 120, 192, 142)
    addSkelSeg(192, 142, 194, 162)
    local prevName = inst("TextLabel", {
        Size = UDim2.new(0, 220, 0, 16),
        Position = UDim2.new(0, bx + bw * 0.5 - 110, 0, 0),
        BackgroundTransparency = 1,
        Text = "PLAYER",
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextColor3 = ESP_RED,
        TextXAlignment = Enum.TextXAlignment.Center,
    }, espContent)
    local prevDist = inst("TextLabel", {
        Size = UDim2.new(0, 220, 0, 14),
        Position = UDim2.new(0, bx + bw * 0.5 - 110, 0, by + bh + 2),
        BackgroundTransparency = 1,
        Text = "24m",
        Font = Enum.Font.Code,
        TextSize = 11,
        TextColor3 = Color3.fromRGB(236, 238, 244),
        TextXAlignment = Enum.TextXAlignment.Center,
    }, espContent)
    local prevInfo = inst("TextLabel", {
        Size = UDim2.new(0, 220, 0, 14),
        Position = UDim2.new(0, bx + bw * 0.5 - 110, 0, by + bh + 16),
        BackgroundTransparency = 1,
        Text = "RIFLE  3 STK",
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        TextColor3 = Color3.fromRGB(255, 210, 110),
        TextXAlignment = Enum.TextXAlignment.Center,
    }, espContent)
    local iconBg = inst("Frame", {
        Size = UDim2.new(0, 24, 0, 19),
        Position = UDim2.new(0, bx + bw + 4, 0, by),
        BackgroundColor3 = Color3.fromRGB(18, 20, 26),
        BorderSizePixel = 0,
    }, espContent)
    addCorner(iconBg, 4)
    addStroke(iconBg, Color3.fromRGB(255, 190, 70), 1, 0.35)
    local iconText = inst("TextLabel", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = "AR",
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        TextColor3 = Color3.fromRGB(255, 190, 70),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextYAlignment = Enum.TextYAlignment.Center,
    }, iconBg)
    local espOff = inst("TextLabel", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = Color3.fromRGB(12, 15, 22),
        BackgroundTransparency = 0.15,
        BorderSizePixel = 0,
        Text = "PLAYER ESP OFF",
        Font = Enum.Font.GothamBold,
        TextSize = 14,
        TextColor3 = THEME.muted,
        ZIndex = 20,
        Visible = false,
    }, espContent)
    P.esp = {
        box = fullBox, corners = espCorners, hpBg = hpBg, hpBar = hpBar,
        armorBg = armorBg, armorBar = armorBar, armorText = prevArmor,
        skeletonSegs = skeletonSegs, skeletonColor = Color3.fromRGB(255, 130, 138),
        name = prevName, dist = prevDist, info = prevInfo,
        iconBg = iconBg, icon = iconText, off = espOff,
    }

    local function refreshESPPreview()
        local e = P.esp
        if not e then return end
        local on = C.esp and C.playerEsp
        local hidden = not on
        e.off.Visible = hidden
        local function vis(v) return (not hidden) and v and true or false end
        e.box.Visible = vis(C.boxEsp)
        for _, line in ipairs(e.corners) do line.Visible = vis(C.cornerBoxes) end
        e.hpBg.Visible = vis(C.healthBar)
        e.hpBar.Visible = vis(C.healthBar)
        e.armorBg.Visible = vis(C.armorEsp)
        e.armorBar.Visible = vis(C.armorEsp)
        e.armorText.Visible = vis(C.armorEsp)
        for _, seg in ipairs(e.skeletonSegs) do
            seg.Visible = vis(C.skeletonEsp)
        end
        e.name.Visible = vis(C.nameEsp)
        e.dist.Visible = vis(C.distEsp)
        e.iconBg.Visible = vis(C.weaponEsp)
        e.icon.Visible = vis(C.weaponEsp)
        e.info.Visible = vis(C.weaponEsp)
        if C.weaponEsp then
            if C.shotsToKill then
                e.info.Text = "RIFLE  3 STK"
            else
                e.info.Text = "RIFLE"
            end
        end
        if e.name then
            if C.roleEsp and ROLE_STYLE.Criminal then
                e.name.Text = "PLAYER  (Criminal)"
                e.name.TextColor3 = ROLE_STYLE.Criminal.color
            else
                e.name.Text = "PLAYER"
                e.name.TextColor3 = Color3.fromRGB(255, 72, 82)
            end
        end
    end
    S.refreshESPPreview = refreshESPPreview

    local function refreshPreviews()
        refreshESPPreview()
    end
    S.refreshPreviews = refreshPreviews

    local function stepPreviews(dt)
        -- ESP preview is built from 2D frames; nothing to animate.
    end
    S.stepPreviews = stepPreviews

    ui.addValue = nil
    ui.addBindRow = nil

    -- ============================================================
    -- BINDS TAB
    -- ============================================================
    local bindsPage = createPage("BINDS")
    local bindsScroll = createScroll(bindsPage, 14)
    local bindOrder = 0
    local function nextBindOrder()
        bindOrder = bindOrder + 10
        return bindOrder
    end
    local BIND_GROUPS = {
        { "COMBAT", {
            "aimbot", "triggerBot", "autoReload", "instaReload", "autoSwitch", "rapidFire", "smartRapidFire", "nospread", "aimbotAutoFire", "visibleOnly",
            "ignoreCivilians", "autoKill", "ammoGuard", "resolver", "fpsBoost", "shotsToKill", "showFov", "teamCheck",
            "resolverAdaptive", "autoKillSticky", "smartRoles",
        } },
        { "VISUALS", {
            "esp", "playerEsp", "civilianEsp", "boxEsp", "cornerBoxes", "healthBar", "armorEsp", "hpTextEsp",
            "nameEsp", "roleEsp", "distEsp", "weaponEsp", "bagEsp", "tracerEsp",
            "chams", "chamsThroughWalls", "chamsPulse", "skeletonEsp", "headDot", "offscreenEsp",
            "vehicleEsp", "vehicleChams", "vehicleChamsThroughWalls", "vehicleOccupant", "lootEsp",
        } },
        { "MOVEMENT", { "spinbot", "fly", "flySmart", "speedEnabled", "jumpEnabled", "infiniteJump", "noclip", "noclipSmart" } },
        { "VEHICLE", { "carFly", "voidProtect" } },
        { "CUSTOMIZATION", { "customCharacterAnimate", "gunColorAura" } },
        { "SOUNDS", { "hitSound", "killSound", "headshotSound", "armorSound", "downSound", "streakSound", "vehicleSound" } },
        { "LOOT / MISC", { "autoLoot", "autoSell", "fenceWaypoint", "fullbright" } },
    }

    addInfo(bindsScroll, nextBindOrder(), "Every feature row has its own bind chip right next to its toggle. Click the key chip, press a keyboard key or mouse button, and that key is now INSTANT: one press toggles the feature on or off and leaves it that way (hold mode removed). ESC cancels. Left click, RightShift while used as menu key, and Escape are reserved. Binding a key that another feature already uses unbinds the old feature so one key never fires two things.")
    makeMenuBindRow(bindsScroll, nextBindOrder())
    makePanicBindRow(bindsScroll, nextBindOrder())

    addButtonRow(bindsScroll, nextBindOrder(), "Clear Every Key / Mouse Bind", "CLEAR ALL BINDS", function()
        C.binds = {}
        C.bindModes = {}
        S.capturingBind = nil
        S.capturingMenu = false
        __VH.refreshBindsUI()
        S.saveDirty = true
        __VH.saveConfig()
        __VH.toast("all binds cleared")
    end)

    for _, group in ipairs(BIND_GROUPS) do
        addSection(bindsScroll, nextBindOrder(), group[1])
        for _, key in ipairs(group[2]) do
            local row = makeRow(bindsScroll, nextBindOrder(), 38)
            inst("TextLabel", {
                Size = UDim2.new(1, -284, 1, 0),
                Position = UDim2.new(0, 14, 0, 0),
                BackgroundTransparency = 1,
                Text = BIND_LABELS[key] or key,
                Font = Enum.Font.GothamMedium,
                TextSize = 13,
                TextColor3 = THEME.text,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
            }, row)
            makeBindControls(row, key)
        end
    end
    __VH.refreshBindsUI()

    -- ============================================================
    -- CONFIG / FEATURE REFRESH
    -- ============================================================
    local function updateConfigStatus()
        if not ui.configStatus then return end
        local active = {}
        for _, key in ipairs(BINDABLE_KEYS) do
            if C[key] then table.insert(active, key) end
        end
        local bindCount = 0
        for _ in pairs(C.binds or {}) do bindCount = bindCount + 1 end
        local caps = {}
        if Drawing then table.insert(caps, "draw") end
        if mouse1click then table.insert(caps, "mouse") end
        if writefile then table.insert(caps, "config") end
        if type(gethui) == "function" then table.insert(caps, "gethui") end
        local capText = #caps > 0 and table.concat(caps, " + ") or "basic"
        local activeText = #active > 0 and table.concat(active, ", ") or "none"
        local panicText = (type(C.panicBind) == "string" and C.panicBind ~= "") and __VH.bindLabel(C.panicBind) or "none"
        local profileText = (C.activeProfile ~= "" and C.activeProfile) or "custom"
        local profileCount = 0
        for _ in pairs(C.profiles or {}) do profileCount = profileCount + 1 end
        ui.configStatus.Text = string.format(
            "%s v%s  //  CONFIG: %s  //  ACTIVE FEATURES (%d): %s\nBINDS: %d / %d    MENU KEY: %s    PANIC KEY: %s    EXECUTOR: %s\nCONFIG FILE: %s    AUTO-SAVE: %s    SAVED CONFIGS: %d",
            RR_NAME, RR_VERSION, profileText, #active, activeText, bindCount, #BINDABLE_KEYS,
            __VH.bindLabel(C.menuBind or "Key:RightShift"), panicText, capText,
            CONFIG_FILE, C.autoSaveConfig and "ON" or "OFF", profileCount
        )
    end
    S.updateConfigStatus = updateConfigStatus

    local function refreshAllFeatures()
        if C.fpsBoost then S.fpsApply() else S.fpsRestore() end
        __VH.updateLighting()
        local cam = Workspace.CurrentCamera
        if cam then
            pcall(function() cam.FieldOfView = tonumber(C.fov) or 70 end)
        end
        -- cosmetics re-apply from the freshly loaded settings
        if S.clearGunColor then pcall(S.clearGunColor) end
        if C.gunColor ~= "Off" and S.refreshGunColor then pcall(S.refreshGunColor, true) end
        if S.clearCustomCharacter then
            if C.customCharacter ~= "None" and S.applyCustomCharacter then
                pcall(S.applyCustomCharacter)
            else
                pcall(S.clearCustomCharacter)
            end
        end
        if S.refreshPreviews then S.refreshPreviews() end
        __VH.refreshBindsUI()
        updateConfigStatus()
    end
    S.refreshAllFeatures = refreshAllFeatures

    local function applyConfigToWidgets()
        for key, widget in pairs(S.widgets) do
            if widget.set then pcall(widget.set, C[key]) end
        end
        __VH.refreshBindsUI()
        updateConfigStatus()
    end
    S.applyConfigToWidgets = applyConfigToWidgets

    local function resetCurrentSettings()
        __VH.releaseAllHolds()
        for k, v in pairs(DEFAULTS) do
            if not S.PROFILE_META[k] then
                if type(v) == "table" then
                    C[k] = {}
                else
                    C[k] = v
                end
            end
        end
    end

    function S.listProfileNames()
        local names = {}
        for name in pairs(C.profiles or {}) do names[#names + 1] = tostring(name) end
        table.sort(names, function(a, b)
            local la, lb = string.lower(a), string.lower(b)
            if la == lb then return a < b end
            return la < lb
        end)
        return names
    end

    function S.saveProfile(rawName)
        local name = S.cleanProfileName(rawName)
        if not name then __VH.toast("type a config name first") return false end
        C.profiles = C.profiles or {}
        local count = 0
        for _ in pairs(C.profiles) do count = count + 1 end
        local existed = C.profiles[name] ~= nil
        if not existed and count >= S.PROFILE_LIMIT then
            __VH.toast("config limit reached (" .. S.PROFILE_LIMIT .. ")")
            return false
        end
        C.profiles[name] = S.buildProfileSnapshot()
        C.activeProfile = name
        __VH.saveConfig()
        S.saveDirty = false
        if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
        if S.updateConfigStatus then pcall(S.updateConfigStatus) end
        __VH.toast((existed and "updated config: " or "saved config: ") .. name)
        return true
    end

    function S.loadProfile(rawName)
        local name = S.cleanProfileName(rawName)
        local snap = name and C.profiles and C.profiles[name]
        if type(snap) ~= "table" then
            __VH.toast("config not found: " .. tostring(rawName))
            return false
        end
        resetCurrentSettings()
        for k, def in pairs(DEFAULTS) do
            if not S.PROFILE_META[k] and snap[k] ~= nil and type(snap[k]) == type(def) then
                C[k] = S.copySettingValue(snap[k])
            end
        end
        C.blacklist = S.sanitizeBlacklist(C.blacklist)
        C.binds = C.binds or {}
        C.bindModes = C.bindModes or {}
        C.activeProfile = name
        S.rebuildBlacklistIndex()
        applyConfigToWidgets()
        refreshAllFeatures()
        __VH.saveConfig()
        S.saveDirty = false
        if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
        __VH.toast("loaded config: " .. name)
        return true
    end

    function S.renameProfile(rawOld, rawNew)
        local oldName = S.cleanProfileName(rawOld)
        local newName = S.cleanProfileName(rawNew)
        if not (oldName and C.profiles and C.profiles[oldName]) then
            __VH.toast("config not found: " .. tostring(rawOld))
            return false
        end
        if not newName then __VH.toast("type a new config name first") return false end
        if newName == oldName then __VH.toast("config name unchanged") return false end
        if C.profiles[newName] then __VH.toast("config already exists: " .. newName) return false end
        C.profiles[newName] = C.profiles[oldName]
        C.profiles[oldName] = nil
        if C.activeProfile == oldName then C.activeProfile = newName end
        __VH.saveConfig()
        S.saveDirty = false
        if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
        if S.updateConfigStatus then pcall(S.updateConfigStatus) end
        __VH.toast("renamed config: " .. oldName .. " -> " .. newName)
        return true
    end

    function S.deleteProfile(rawName)
        local name = S.cleanProfileName(rawName)
        if not (name and C.profiles and C.profiles[name]) then
            __VH.toast("config not found: " .. tostring(rawName))
            return false
        end
        C.profiles[name] = nil
        if C.activeProfile == name then C.activeProfile = "" end
        __VH.saveConfig()
        S.saveDirty = false
        if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
        if S.updateConfigStatus then pcall(S.updateConfigStatus) end
        __VH.toast("deleted config: " .. name)
        return true
    end

    local BUILTIN_PRESETS = {
        Legit = {
            aimbot = false, autoKill = false, triggerBot = false, wallbang = false, rapidFire = false,
            autoSwitch = true, ignoreCivilians = true, visibleOnly = true, teamCheck = false,
            aimbotMode = "Camera", aimbotPart = "Head", aimbotSmooth = 0.35, autoReload = true, nospread = true,
            resolver = true, resolverMode = "Hybrid", resolverPrediction = 0.1,
            esp = true, playerEsp = true, civilianEsp = false, boxEsp = true, cornerBoxes = true,
            healthBar = true, armorEsp = true, hpTextEsp = true, nameEsp = true, roleEsp = true,
            distEsp = true, weaponEsp = true, bagEsp = true, skeletonEsp = false, chams = false,
            chamsThroughWalls = false, tracerEsp = false, headDot = false, offscreenEsp = true,
            vehicleEsp = false, lootEsp = true, spinbot = false, fly = false, noclip = false,
            speedEnabled = false, jumpEnabled = false, infiniteJump = false, carFly = false,
            fullbright = false, fpsBoost = false, autoLoot = false, autoSell = false,
            showFov = true, shotsToKill = true,
        },
        Rage = {
            aimbot = true, aimbotMode = "Ragebot", aimbotAutoFire = true, aimbotPart = "Head", aimbotFov = 360,
            autoKill = true, autoKillRange = 450, targetPriority = "Smart", wallbang = true, rapidFire = true,
            nospread = true, autoReload = true, autoSwitch = true, triggerBot = false, ignoreCivilians = true,
            resolver = true, resolverMode = "Hybrid", resolverPrediction = 0.14,
            visibleOnly = false, teamCheck = false, esp = true, playerEsp = true, civilianEsp = true,
            boxEsp = true, cornerBoxes = true, healthBar = true, armorEsp = true, hpTextEsp = true,
            nameEsp = true, roleEsp = true, distEsp = true, weaponEsp = true, bagEsp = true,
            skeletonEsp = true, chams = true, chamsThroughWalls = true, tracerEsp = true, headDot = true,
            offscreenEsp = true, vehicleEsp = true, lootEsp = true, spinbot = false, fly = false,
            noclip = false, speedEnabled = false, jumpEnabled = false, infiniteJump = false,
            carFly = false, fullbright = true, fpsBoost = true, autoLoot = true, autoSell = false,
            showFov = true, shotsToKill = true, hitSound = true, killSound = true,
        },
    }
    local function applyProfile(name)
        local p = BUILTIN_PRESETS[name]
        if not p then return end
        __VH.releaseAllHolds()
        for k, v in pairs(p) do
            if DEFAULTS[k] ~= nil and type(DEFAULTS[k]) == type(v) then
                C[k] = S.copySettingValue(v)
            end
        end
        C.activeProfile = ""
        applyConfigToWidgets()
        refreshAllFeatures()
        S.saveDirty = true
        __VH.saveConfig()
        S.saveDirty = false
        if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
        __VH.toast("preset applied: " .. name .. " (unsaved - save as a named config)")
    end

    local function exportConfigToClipboard()
        if not (setclipboard and HttpService) then __VH.toast("clipboard export unavailable") return end
        local ok, encoded = pcall(function() return HttpService:JSONEncode(C) end)
        if not (ok and type(encoded) == "string") then __VH.toast("config encode failed") return end
        local okSet = pcall(setclipboard, encoded)
        if okSet then
            __VH.toast("config copied to clipboard (" .. tostring(#encoded) .. " chars)")
        else
            __VH.toast("clipboard copy failed")
        end
    end

    local function importConfigFromClipboard()
        if not (getclipboard and HttpService) then __VH.toast("clipboard import unavailable") return end
        local okGet, text = pcall(getclipboard)
        if not (okGet and type(text) == "string" and #text > 0) then __VH.toast("clipboard is empty") return end
        local okDec, data = pcall(function() return HttpService:JSONDecode(text) end)
        if not (okDec and type(data) == "table") then __VH.toast("clipboard does not contain a config") return end
        __VH.releaseAllHolds()
        S.applyConfigData(data)
        applyConfigToWidgets()
        refreshAllFeatures()
        S.saveDirty = true
        __VH.saveConfig()
        S.saveDirty = false
        if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
        __VH.toast("config imported from clipboard")
    end

    local configPage = buildSpecPage("CONFIG", {
        { "section", "Config Menu" },
        { "menubind" },
        { "button", "Save Config To Disk", "SAVE CONFIG", function()
            __VH.saveConfig()
            S.saveDirty = false
            __VH.toast("config saved to " .. CONFIG_FILE)
        end },
        { "button", "Load Config From Disk (current state)", "LOAD CONFIG", function()
            __VH.loadConfig()
            applyConfigToWidgets()
            refreshAllFeatures()
            S.saveDirty = false
            if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
            __VH.toast("config loaded from disk")
        end },
        { "button", "Reset Current Settings To Defaults (saved configs stay)", "RESET CONFIG", function()
            local keptProfiles = S.copySettingValue(C.profiles or {})
            local keptActive = C.activeProfile or ""
            resetCurrentSettings()
            C.profiles = keptProfiles
            C.activeProfile = keptActive
            S.capturingBind = nil
            S.capturingMenu = false
            S.capturingPanic = false
            applyConfigToWidgets()
            refreshAllFeatures()
            __VH.saveConfig()
            S.saveDirty = false
            if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
            __VH.toast("current settings reset to defaults")
        end },
        { "button", "Clear Every Key / Mouse Bind", "CLEAR BINDS", function()
            __VH.releaseAllHolds()
            C.binds = {}
            C.bindModes = {}
            S.capturingBind = nil
            S.capturingMenu = false
            S.capturingPanic = false
            __VH.refreshBindsUI()
            updateConfigStatus()
            S.saveDirty = true
            __VH.saveConfig()
            __VH.toast("all binds cleared")
        end },
        { "toggle", "autoSaveConfig", "Auto-Save Changes (config file)" },
        { "section", "Quick Presets (Unsaved)" },
        { "button", "Legit preset: camera aim, subtle ESP, no auto kill", "APPLY LEGIT", function() applyProfile("Legit") end },
        { "button", "Rage preset: ragebot, auto kill, wallbang, rapid fire", "APPLY RAGE", function() applyProfile("Rage") end },
        { "section", "Config Transfer" },
        { "button", "Copy the whole config to the clipboard as JSON", "EXPORT CONFIG", exportConfigToClipboard },
        { "button", "Load a config JSON from the clipboard", "IMPORT CONFIG", importConfigFromClipboard },
        { "section", "Sounds (51 Shared Presets)" },
        { "toggle", "hitSound", "Hit Sound (confirmed hit)" },
        { "dropdown", "hitSoundName", "Hit Sound Preset", S.SOUND.names },
        { "button", "Preview Hit Sound", "TEST HIT", function() S.SOUND.previewHit() end },
        { "toggle", "killSound", "Kill Sound (your kill)" },
        { "dropdown", "killSoundName", "Kill Sound Preset", S.SOUND.names },
        { "button", "Preview Kill Sound", "TEST KILL", function() S.SOUND.previewKill() end },
        { "toggle", "headshotSound", "Headshot Sound (HitConfirm Head)" },
        { "dropdown", "headshotSoundName", "Headshot Preset", S.SOUND.names },
        { "toggle", "armorSound", "Armor Hit / Break Sound" },
        { "dropdown", "armorSoundName", "Armor Preset", S.SOUND.names },
        { "toggle", "downSound", "Down Sound (Result = Down)" },
        { "dropdown", "downSoundName", "Down Preset", S.SOUND.names },
        { "toggle", "streakSound", "Kill Streak Sound (Streak 2+)" },
        { "dropdown", "streakSoundName", "Streak Preset", S.SOUND.names },
        { "toggle", "vehicleSound", "Vehicle Wreck Sound (Vehicle + Wreck)" },
        { "dropdown", "vehicleSoundName", "Vehicle Preset", S.SOUND.names },
        { "slider", "soundVolume", "Master Sound Volume", 0, 3, 0.05 },
        { "info", "Each preset fetches its real recorded WAV from the VANTA repo (sounds/<name>.wav) into a custom asset through writefile + getcustomasset; rust is the Rust headshot clip, triple t is the tung tung tung sahur drum knock, and all 51 presets are different recordings. If the executor lacks either or the download fails, it renders the built-in synth fallback and, failing that, pitches builtin rbxasset sounds per preset. Unused preset WAVs are deleted when you switch, and every cue shares the same 51-name catalog. HitConfirm supplies Head, Broke/Armor, Result and Vehicle; KillFeed plus the Streak attribute supplies streak cues." },
        { "section", "Performance" },
        { "toggle", "fpsBoost", "FPS Boost (Gray Walls)" },
        { "info", "Turns every map wall and part flat gray with SmoothPlastic and strips wall decals/textures while on. Toggle off to restore the original look." },
        { "section", "World & Camera" },
        { "toggle", "fullbright", "Fullbright" },
        { "slider", "fov", "Camera FOV Override", 50, 120, 1 },
        { "section", "Current State" },
    })
    local configScroll = configPage:FindFirstChild("List")
    if configScroll then
        local profilePanel = inst("Frame", {
            Name = "SavedConfigsPanel",
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            LayoutOrder = 5,
        }, configScroll)
        local panelLayout = Instance.new("UIListLayout")
        panelLayout.Padding = UDim.new(0, 8)
        panelLayout.SortOrder = Enum.SortOrder.LayoutOrder
        panelLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
        panelLayout.Parent = profilePanel

        addSection(profilePanel, 1, "Saved Configs")

        local nameRow = makeRow(profilePanel, 2, 52)
        local nameBox = inst("TextBox", {
            Name = "ProfileNameBox",
            Size = UDim2.new(1, -194, 0, 28),
            Position = UDim2.new(0, 14, 0.5, -14),
            BackgroundColor3 = THEME.field,
            BorderSizePixel = 0,
            Text = "",
            PlaceholderText = "Config name (e.g. TDM Rage, Legit Farm)",
            PlaceholderColor3 = Color3.fromRGB(95, 102, 120),
            Font = Enum.Font.Code,
            TextSize = 12,
            TextColor3 = THEME.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            ClearTextOnFocus = false,
        }, nameRow)
        local namePad = Instance.new("UIPadding")
        namePad.PaddingLeft = UDim.new(0, 8)
        namePad.PaddingRight = UDim.new(0, 8)
        namePad.Parent = nameBox
        addCorner(nameBox, 6)
        addStroke(nameBox, THEME.line, 1, 0.1)
        local saveBtn = inst("TextButton", {
            Name = "ProfileSaveButton",
            Size = UDim2.new(0, 150, 0, 28),
            Position = UDim2.new(1, -164, 0.5, -14),
            BackgroundColor3 = Color3.fromRGB(50, 24, 32),
            BorderSizePixel = 0,
            Text = "SAVE AS CONFIG",
            Font = Enum.Font.GothamBold,
            TextSize = 10,
            TextColor3 = THEME.accent,
            AutoButtonColor = false,
        }, nameRow)
        addCorner(saveBtn, 6)
        addStroke(saveBtn, THEME.accent, 1, 0.55)
        saveBtn.MouseEnter:Connect(function() saveBtn.BackgroundColor3 = Color3.fromRGB(64, 28, 38) end)
        saveBtn.MouseLeave:Connect(function() saveBtn.BackgroundColor3 = Color3.fromRGB(50, 24, 32) end)
        saveBtn.MouseButton1Click:Connect(function()
            if S.saveProfile(nameBox.Text) then nameBox.Text = "" end
        end)
        nameBox.FocusLost:Connect(function(enterPressed)
            if enterPressed and nameBox.Text ~= "" then
                if S.saveProfile(nameBox.Text) then nameBox.Text = "" end
            end
        end)

        local rowsHost = inst("Frame", {
            Name = "ProfileRows",
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            LayoutOrder = 3,
        }, profilePanel)
        local rowsLayout = Instance.new("UIListLayout")
        rowsLayout.Padding = UDim.new(0, 6)
        rowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
        rowsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
        rowsLayout.Parent = rowsHost

        local countLabel = addInfo(profilePanel, 4, "")

        S.profileUI = {
            panel = profilePanel,
            nameBox = nameBox,
            rowsHost = rowsHost,
            rowsLayout = rowsLayout,
            countLabel = countLabel,
        }

        function S.refreshProfilesUI()
            local pui = S.profileUI
            if not (pui and pui.rowsHost) then return end
            for _, child in ipairs(pui.rowsHost:GetChildren()) do
                if child ~= pui.rowsLayout then
                    pcall(function() child:Destroy() end)
                end
            end
            local names = S.listProfileNames()
            if pui.countLabel then
                local activeName = (C.activeProfile ~= "" and C.activeProfile) or "custom / unsaved"
                pui.countLabel.Text = tostring(#names) .. " / " .. tostring(S.PROFILE_LIMIT)
                    .. " saved configs. Active: " .. activeName
                    .. ". Type a name above and press SAVE AS CONFIG to capture every feature, slider, dropdown, sound, bind and blacklist."
                    .. " Edit a row name and press RENAME to rename it, LOAD to apply it, DELETE to remove it."
            end
            if #names == 0 then
                inst("TextLabel", {
                    Name = "ProfileEmptyState",
                    Size = UDim2.new(1, 0, 0, 34),
                    BackgroundTransparency = 1,
                    LayoutOrder = 1,
                    Text = "  No saved configs yet. Type a name above and press SAVE AS CONFIG.",
                    Font = Enum.Font.Gotham,
                    TextSize = 11,
                    TextColor3 = THEME.muted,
                    TextXAlignment = Enum.TextXAlignment.Left,
                }, pui.rowsHost)
                return
            end
            local function profileBtn(parent, text, xOff, w, style)
                local bg, fg, stroke, trans
                if style == "load" then
                    bg, fg, stroke, trans = Color3.fromRGB(50, 24, 32), THEME.accent, THEME.accent, 0.55
                elseif style == "delete" then
                    bg, fg, stroke, trans = Color3.fromRGB(42, 20, 26), THEME.danger, THEME.danger, 0.35
                else
                    bg, fg, stroke, trans = THEME.field, THEME.text, THEME.line, 0.1
                end
                local btn = inst("TextButton", {
                    Name = "Profile" .. text .. "Button",
                    Size = UDim2.new(0, w, 0, 28),
                    Position = UDim2.new(1, xOff, 0.5, -14),
                    BackgroundColor3 = bg,
                    BorderSizePixel = 0,
                    Text = text,
                    Font = Enum.Font.GothamBold,
                    TextSize = 9,
                    TextColor3 = fg,
                    AutoButtonColor = false,
                    ZIndex = 5,
                }, parent)
                addCorner(btn, 5)
                addStroke(btn, stroke, 1, trans)
                btn.MouseEnter:Connect(function()
                    if style == "load" then btn.BackgroundColor3 = Color3.fromRGB(64, 28, 38)
                    elseif style == "delete" then btn.BackgroundColor3 = Color3.fromRGB(58, 24, 32)
                    else btn.BackgroundColor3 = THEME.rowHi end
                end)
                btn.MouseLeave:Connect(function()
                    btn.BackgroundColor3 = bg
                end)
                return btn
            end
            for idx, name in ipairs(names) do
                local active = (C.activeProfile == name)
                local row = inst("Frame", {
                    Name = "ProfileRow_" .. tostring(idx),
                    Size = UDim2.new(1, 0, 0, 46),
                    BackgroundColor3 = active and THEME.rowHi or THEME.row,
                    BorderSizePixel = 0,
                    LayoutOrder = idx,
                }, pui.rowsHost)
                addCorner(row, 6)
                if active then addStroke(row, THEME.accent, 1, 0.35) end
                local dot = inst("Frame", {
                    Name = "ActiveDot",
                    Size = UDim2.new(0, 8, 0, 8),
                    Position = UDim2.new(0, 9, 0.5, -4),
                    BackgroundColor3 = active and THEME.accent or THEME.line,
                    BorderSizePixel = 0,
                }, row)
                addCorner(dot, 4)
                local box = inst("TextBox", {
                    Name = "ProfileName_" .. tostring(idx),
                    Size = UDim2.new(1, -258, 0, 26),
                    Position = UDim2.new(0, 22, 0.5, -13),
                    BackgroundColor3 = THEME.field,
                    BorderSizePixel = 0,
                    Text = name,
                    Font = Enum.Font.Code,
                    TextSize = 12,
                    TextColor3 = active and THEME.accent or THEME.text,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    ClearTextOnFocus = false,
                    ZIndex = 4,
                }, row)
                local boxPad = Instance.new("UIPadding")
                boxPad.PaddingLeft = UDim.new(0, 8)
                boxPad.PaddingRight = UDim.new(0, 8)
                boxPad.Parent = box
                addCorner(box, 5)
                addStroke(box, active and THEME.accent or THEME.line, 1, active and 0.25 or 0.1)
                local loadBtn = profileBtn(row, "LOAD", -244, 68, "load")
                local renameBtn = profileBtn(row, "RENAME", -168, 80, "neutral")
                local deleteBtn = profileBtn(row, "DELETE", -82, 68, "delete")
                loadBtn.MouseButton1Click:Connect(function()
                    S.loadProfile(name)
                end)
                renameBtn.MouseButton1Click:Connect(function()
                    S.renameProfile(name, box.Text)
                end)
                deleteBtn.MouseButton1Click:Connect(function()
                    S.deleteProfile(name)
                end)
            end
        end
        S.refreshProfilesUI()

        ui.configStatus = addInfo(configScroll, 9000, "checking config...")
    end
    updateConfigStatus()

    -- global menu bind + feature key/mouse binds (toggle or hold)
    local function cancelCaptures()
        local was = S.capturingBind ~= nil or S.capturingMenu or S.capturingPanic
        S.capturingBind = nil
        S.capturingMenu = false
        S.capturingPanic = false
        if was then __VH.refreshBindsUI() end
    end

    local function toggleMenu()
        main.Visible = not main.Visible
        if not main.Visible then
            S.capturingBind = nil
            S.capturingMenu = false
            __VH.refreshBindsUI()
            if ui.closePopup then ui.closePopup() end
        end
    end

    -- ============================================================
    -- MOBILE / TOUCH CONTROLS (floating menu button, fly, quick toggles)
    -- ============================================================
    if IS_TOUCH then
        local hudParent = gui.Parent or gui
        local mobileHud = inst("ScreenGui", {
            Name = "OllieHubMobile",
            ResetOnSpawn = false,
            IgnoreGuiInset = true,
            DisplayOrder = 2147483646,
            ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        }, hudParent)
        pcall(function() if __VH.protect then __VH.protect(mobileHud) end end)
        ui.mobileHud = mobileHud

        -- Draggable floating menu button. Tap (small move, short press) toggles
        -- the main window; drag moves it anywhere on screen.
        local menuBtn = inst("TextButton", {
            Name = "MobileMenuButton",
            Size = UDim2.new(0, 58, 0, 58),
            Position = UDim2.new(0, 14, 0, 86),
            BackgroundColor3 = THEME.accent,
            BackgroundTransparency = 0.05,
            Text = "RR",
            TextColor3 = THEME.text,
            TextSize = 18,
            Font = Enum.Font.GothamBold,
            AutoButtonColor = true,
            ZIndex = 20,
        }, mobileHud)
        addCorner(menuBtn, 29)
        addStroke(menuBtn, THEME.line, 1, 0.1)
        local mDragging, mDragStart, mStartPos, mStartT = false, nil, nil, 0
        menuBtn.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
                mDragging = true
                mDragStart = input.Position
                mStartPos = menuBtn.Position
                mStartT = tick()
                input.Changed:Connect(function()
                    if input.UserInputState == Enum.UserInputState.End then
                        if mDragging and mDragStart then
                            local moved = (input.Position - mDragStart).Magnitude
                            if moved < 10 and tick() - mStartT < 0.45 then
                                toggleMenu()
                            end
                        end
                        mDragging = false
                    end
                end)
            end
        end)
        menuBtn.InputChanged:Connect(function(input)
            if mDragging and mDragStart and (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseMovement) then
                local delta = input.Position - mDragStart
                menuBtn.Position = UDim2.new(
                    mStartPos.X.Scale, mStartPos.X.Offset + delta.X,
                    mStartPos.Y.Scale, mStartPos.Y.Offset + delta.Y
                )
            end
        end)
        ui.mobileMenuButton = menuBtn

        -- quick toggle pill (FLY / NC / AIM): instant toggle, colored when on
        local function makeQuickToggle(label, feature, xoff, yoff)
            local btn = inst("TextButton", {
                Name = "TouchToggle_" .. tostring(feature),
                Size = UDim2.new(0, 54, 0, 34),
                Position = UDim2.new(1, xoff, 0, yoff),
                BackgroundColor3 = THEME.row,
                BackgroundTransparency = 0.05,
                Text = label,
                TextColor3 = THEME.text,
                TextSize = 12,
                Font = Enum.Font.GothamBold,
                AutoButtonColor = true,
                ZIndex = 20,
            }, mobileHud)
            addCorner(btn, 10)
            addStroke(btn, THEME.line, 1, 0.15)
            local function refresh()
                local on = C[feature] == true
                btn.BackgroundColor3 = on and THEME.accent or THEME.row
                btn.BackgroundTransparency = on and 0.05 or 0.25
            end
            refresh()
            table.insert(S.bindRefreshers, refresh)
            btn.Activated:Connect(function()
                __VH.setFeatureState(feature, not (C[feature] == true))
                refresh()
            end)
            return btn
        end
        makeQuickToggle("AIM", "aimbot", -72, 86)
        makeQuickToggle("AK", "autoKill", -132, 86)
        makeQuickToggle("FLY", "fly", -72, 126)
        makeQuickToggle("NC", "noclip", -132, 126)
        makeQuickToggle("LOOT", "autoLoot", -72, 166)

        -- EMO touch button: opens the emote wheel (same as pressing H)
        local emoBtn = inst("TextButton", {
            Name = "TouchToggle_Emote",
            Size = UDim2.new(0, 54, 0, 34),
            Position = UDim2.new(1, -132, 0, 166),
            BackgroundColor3 = THEME.row,
            BackgroundTransparency = 0.05,
            Text = "EMO",
            TextColor3 = THEME.text,
            TextSize = 12,
            Font = Enum.Font.GothamBold,
            AutoButtonColor = true,
            ZIndex = 20,
        }, mobileHud)
        addCorner(emoBtn, 10)
        addStroke(emoBtn, THEME.line, 1, 0.15)
        emoBtn.Activated:Connect(function()
            if S.toggleEmoteWheel then pcall(S.toggleEmoteWheel) end
        end)
        ui.mobileEmoteButton = emoBtn

        -- hold buttons: fly up / fly down set S.touchVertical for getMoveKeys.
        local function recomputeTouchVertical()
            local v = 0
            if S.touchUp then v = v + 1 end
            if S.touchDown then v = v - 1 end
            S.touchVertical = v
        end
        local function makeHoldButton(text, yoff, flag)
            local btn = inst("TextButton", {
                Name = "TouchHold_" .. tostring(flag),
                Size = UDim2.new(0, 54, 0, 46),
                Position = UDim2.new(1, -14, 1, yoff),
                BackgroundColor3 = THEME.row,
                BackgroundTransparency = 0.1,
                Text = text,
                TextColor3 = THEME.text,
                TextSize = 20,
                Font = Enum.Font.GothamBold,
                AutoButtonColor = false,
                ZIndex = 20,
            }, mobileHud)
            addCorner(btn, 12)
            addStroke(btn, THEME.line, 1, 0.15)
            local heldInput = nil
            local function press(input)
                if heldInput ~= nil then return end
                heldInput = input
                S[flag] = true
                recomputeTouchVertical()
                btn.BackgroundColor3 = THEME.accent
                btn.BackgroundTransparency = 0.05
            end
            local function release(input)
                if heldInput == nil or (input ~= nil and input ~= heldInput) then return end
                heldInput = nil
                S[flag] = false
                recomputeTouchVertical()
                btn.BackgroundColor3 = THEME.row
                btn.BackgroundTransparency = 0.1
            end
            btn.InputBegan:Connect(function(input)
                if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
                    press(input)
                end
            end)
            btn.InputEnded:Connect(function(input) release(input) end)
            __VH.trackConn(UserInputService.InputEnded:Connect(function(input)
                if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
                    release(input)
                end
            end))
            return btn
        end
        makeHoldButton("UP", -150, "touchUp")
        makeHoldButton("DN", -100, "touchDown")

        S.touchVertical = S.touchVertical or 0
        ui.mobileEnabled = true
    end

    __VH.trackConn(UserInputService.InputBegan:Connect(function(input, processed)
        if S.capturingMenu then
            if tick() < (S.menuCaptureReadyAt or 0) then return end
            if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Escape then
                S.capturingMenu = false
                __VH.refreshBindsUI()
                __VH.toast("menu bind cancelled")
                return
            end
            local name = __VH.inputToMenuBindName(input)
            if not name then return end
            C.menuBind = name
            C.binds = C.binds or {}
            for feature, bind in pairs(C.binds) do
                if bind == name then C.binds[feature] = nil end
            end
            if C.panicBind == name then C.panicBind = "" end
            S.capturingMenu = false
            __VH.refreshBindsUI()
            S.saveDirty = true
            __VH.saveConfig()
            if S.updateConfigStatus then pcall(S.updateConfigStatus) end
            __VH.toast("menu key: " .. __VH.bindLabel(name))
            return
        end
        if S.capturingPanic then
            if tick() < (S.panicCaptureReadyAt or 0) then return end
            if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Escape then
                S.capturingPanic = false
                __VH.refreshBindsUI()
                __VH.toast("panic bind cancelled")
                return
            end
            local name = __VH.inputToMenuBindName(input)
            if not name then return end
            if name == (C.menuBind or "Key:RightShift") then
                __VH.toast("panic key cannot be the menu key")
                return
            end
            C.panicBind = name
            S.capturingPanic = false
            __VH.refreshBindsUI()
            S.saveDirty = true
            __VH.saveConfig()
            if S.updateConfigStatus then pcall(S.updateConfigStatus) end
            __VH.toast("panic key: " .. __VH.bindLabel(name))
            return
        end
        if S.capturingBind then
            if tick() < (S.bindCaptureReadyAt or 0) then return end
            local key = S.capturingBind
            if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Escape then
                S.capturingBind = nil
                __VH.refreshBindsUI()
                __VH.toast("bind cancelled")
                return
            end
            local name = __VH.inputToBindName(input)
            if not name then return end
            C.binds = C.binds or {}
            local displaced = {}
            for feature, bind in pairs(C.binds) do
                if feature ~= key and bind == name and __VH.isBindableKey(feature) then
                    C.binds[feature] = nil
                    displaced[#displaced + 1] = tostring(BIND_LABELS[feature] or feature)
                end
            end
            if C.panicBind == name then
                C.panicBind = ""
                displaced[#displaced + 1] = "Panic Key"
            end
            C.binds[key] = name
            C.bindModes = C.bindModes or {}
            C.bindModes[key] = "toggle"
            S.capturingBind = nil
            __VH.refreshBindsUI()
            S.saveDirty = true
            __VH.saveConfig()
            if S.updateConfigStatus then pcall(S.updateConfigStatus) end
            local msg = tostring(BIND_LABELS[key] or key) .. " bound to " .. __VH.bindLabel(name) .. " (INSTANT)"
            if #displaced > 0 then msg = msg .. " - unbound " .. table.concat(displaced, ", ") end
            __VH.toast(msg)
            return
        end
        if processed then return end
        if UserInputService:GetFocusedTextBox() then return end
        if type(C.panicBind) == "string" and C.panicBind ~= "" and __VH.inputToMenuBindName(input) == C.panicBind then
            __VH.releaseAllHolds()
            for _, key in ipairs(BINDABLE_KEYS) do
                if C[key] then __VH.setFeatureState(key, false, true, true) end
            end
            if ui.closePopup then ui.closePopup() end
            main.Visible = false
            S.saveDirty = true
            __VH.saveConfig()
            S.saveDirty = false
            __VH.toast("PANIC - every feature off")
            return
        end
        if __VH.inputToMenuBindName(input) == (C.menuBind or "Key:RightShift") then
            toggleMenu()
            return
        end
        local press = __VH.inputToBindName(input)
        if not press then return end
        for feature, bind in pairs(C.binds or {}) do
            if bind == press and __VH.isBindableKey(feature) then
                local widget = S.widgets and S.widgets[feature]
                local current = C[feature]
                if widget and widget.get then current = widget.get() end
                -- instant bind: one press flips the feature and it stays there
                __VH.setFeatureState(feature, not current)
            end
        end
    end))

    __VH.trackConn(UserInputService.InputEnded:Connect(function(input)
        -- instant binds do not restore anything on key release
    end))

    if UserInputService.WindowFocusReleased then
        __VH.trackConn(UserInputService.WindowFocusReleased:Connect(function()
            __VH.releaseAllHolds()
            cancelCaptures()
        end))
    end

    -- initial feature state and previews
    S.applyConfigToWidgets()
    refreshAllFeatures()
    selectTab("COMBAT")
    ui.initialized = true
    __VH.toast(RR_NAME .. " " .. RR_VERSION .. " ready. " .. __VH.bindLabel(C.menuBind or "Key:RightShift") .. " toggles menu.")
end
-- ============================================================
-- BOOT
-- ============================================================
local bootOk, bootErr = pcall(__VH.buildUI)
if not bootOk then
    warn("[VANTA] UI error: " .. tostring(bootErr))
end

-- ============================================================
-- FORTNITE-STYLE EMOTES (H key / touch EMO button)
-- Real character animation: procedural R6/R15 joint poses driven every
-- frame through Motor6D C0 (plus Humanoid:PlayEmote and a game emote
-- remote when the game exposes one). Not an overlay or a text label.
-- ============================================================
local EMOTES = {
    { id = "takethel", name = "Take the L" },
    { id = "floss", name = "Floss" },
    { id = "orangejustice", name = "Orange Justice" },
    { id = "bestmates", name = "Best Mates" },
    { id = "electroshuffle", name = "Electro Shuffle" },
    { id = "fresh", name = "Fresh" },
    { id = "reanimated", name = "Reanimated" },
    { id = "ridethepony", name = "Ride the Pony" },
    { id = "defaultdance", name = "Default Dance" },
    { id = "hype", name = "Hype" },
    { id = "twist", name = "Twist" },
    { id = "laughitup", name = "Laugh It Up" },
    { id = "whip", name = "Whip" },
    { id = "worm", name = "The Worm" },
    { id = "macarena", name = "Macarena" },
    { id = "groovejam", name = "Groove Jam" },
}
S.EMOTES = EMOTES

local EMOTE_POSES = {}

function __VH.emoteGetJoint(char, names)
    for _, nm in ipairs(names) do
        local ok, j = pcall(function() return char:FindFirstChild(nm, true) end)
        if ok and j and j:IsA("Motor6D") then return j end
    end
    return nil
end

function __VH.emoteBuildRig(char)
    local rig = { joints = {}, list = {}, char = char, r15 = char:FindFirstChild("UpperTorso") ~= nil }
    local function add(key, names)
        local j = __VH.emoteGetJoint(char, names)
        if j then
            rig.joints[key] = j
            rig.list[#rig.list + 1] = { j = j, c0 = j.C0 }
        end
    end
    add("Root", { "Root", "RootJoint", "Root Joint" })
    add("Waist", { "Waist" })
    add("Neck", { "Neck" })
    add("RShoulder", { "RightShoulder", "Right Shoulder" })
    add("LShoulder", { "LeftShoulder", "Left Shoulder" })
    add("RElbow", { "RightElbow" })
    add("LElbow", { "LeftElbow" })
    add("RWrist", { "RightWrist" })
    add("LWrist", { "LeftWrist" })
    add("RHip", { "RightHip", "Right Hip" })
    add("LHip", { "LeftHip", "Left Hip" })
    add("RKnee", { "RightKnee" })
    add("LKnee", { "LeftKnee" })
    add("RAnkle", { "RightAnkle" })
    add("LAnkle", { "LeftAnkle" })
    rig.rot = function(key, rx, ry, rz, px, py, pz)
        local j = rig.joints[key]
        if not j then return end
        local c0 = nil
        for _, e in ipairs(rig.list) do
            if e.j == j then c0 = e.c0 break end
        end
        if not c0 then return end
        local cf = CFrame.new(px or 0, py or 0, pz or 0) * CFrame.Angles(rx or 0, ry or 0, rz or 0)
        pcall(function() j.C0 = c0 * cf end)
    end
    return rig
end

EMOTE_POSES.takethel = function(rig, t)
    local s = math.sin(t * 6)
    local step = math.max(0, s)
    rig.rot("Root", 0, s * 0.28, 0, 0, math.abs(math.sin(t * 6)) * 0.25, 0)
    rig.rot("Waist", 0, -s * 0.22, 0.1)
    rig.rot("Neck", 0.12 + math.sin(t * 12) * 0.07, 0, 0)
    rig.rot("RShoulder", -1.85, 0.25, -1.05 + s * 0.14)
    rig.rot("RElbow", 0, 0, -1.7)
    rig.rot("LShoulder", 0.25, 0, 0.95)
    rig.rot("LElbow", 0, 0, -1.55)
    rig.rot("RHip", -step * 0.55, 0, 0)
    rig.rot("RKnee", step * 0.75, 0, 0)
    rig.rot("LHip", (1 - step) * 0.35, 0, 0)
    rig.rot("LKnee", (1 - step) * 0.5, 0, 0)
end

EMOTE_POSES.floss = function(rig, t)
    local s = math.sin(t * 9)
    local sw = math.sin(t * 9)
    rig.rot("Root", 0, sw * 0.35, 0, sw * 0.6, math.abs(math.cos(t * 9)) * 0.18, 0)
    rig.rot("Waist", 0, -sw * 0.55, sw * 0.16)
    rig.rot("Neck", 0, sw * 0.35, 0)
    rig.rot("RShoulder", 0, sw * 0.8, -0.35 - sw * 1.15)
    rig.rot("RElbow", 0, 0, -0.45)
    rig.rot("LShoulder", 0, sw * 0.8, 0.35 - sw * 1.15)
    rig.rot("LElbow", 0, 0, 0.45)
    rig.rot("RHip", sw * 0.25, 0, 0)
    rig.rot("LHip", -sw * 0.25, 0, 0)
    rig.rot("RKnee", math.abs(sw) * 0.4, 0, 0)
    rig.rot("LKnee", math.abs(sw) * 0.4, 0, 0)
end

EMOTE_POSES.orangejustice = function(rig, t)
    local f = math.sin(t * 12)
    local c = math.cos(t * 12)
    rig.rot("Root", 0, f * 0.25, 0, 0, math.abs(f) * 0.38, 0)
    rig.rot("Waist", f * 0.15, -f * 0.4, c * 0.2)
    rig.rot("Neck", math.sin(t * 24) * 0.12, 0, 0)
    rig.rot("RShoulder", -0.4 + f * 0.7, 0, -1.4 - c * 0.6)
    rig.rot("RElbow", 0, 0, -1.2 + f * 0.5)
    rig.rot("LShoulder", -0.4 - f * 0.7, 0, 1.4 - c * 0.6)
    rig.rot("LElbow", 0, 0, 1.2 + f * 0.5)
    rig.rot("RHip", -math.abs(c) * 0.75, 0, 0)
    rig.rot("RKnee", math.abs(c) * 1.1, 0, 0)
    rig.rot("LHip", -math.abs(f) * 0.55, 0, 0)
    rig.rot("LKnee", math.abs(f) * 0.85, 0, 0)
end

EMOTE_POSES.bestmates = function(rig, t)
    local s = math.sin(t * 6)
    local c = math.cos(t * 6)
    rig.rot("Root", 0, s * 0.2, s * 0.08, s * 0.4, 0, 0)
    rig.rot("Waist", 0, -s * 0.2, s * 0.12)
    rig.rot("Neck", 0, -s * 0.2, 0.08)
    rig.rot("RShoulder", -0.7, 0.45, -0.95 + s * 0.15)
    rig.rot("RElbow", 0, 0, -1.45)
    rig.rot("LShoulder", -0.7, -0.45, 0.95 - s * 0.15)
    rig.rot("LElbow", 0, 0, 1.45)
    rig.rot("RHip", s * 0.35, 0, 0)
    rig.rot("LHip", -s * 0.35, 0, 0)
    rig.rot("RKnee", math.abs(c) * 0.55, 0, 0)
    rig.rot("LKnee", math.abs(c) * 0.55, 0, 0)
end

EMOTE_POSES.electroshuffle = function(rig, t)
    local s = math.sin(t * 16)
    local c = math.cos(t * 16)
    local run = math.sin(t * 8)
    rig.rot("Root", 0, 0.35 + run * 0.12, 0, 0, math.abs(run) * 0.2, 0)
    rig.rot("Waist", 0.1, run * 0.35, -0.08)
    rig.rot("Neck", 0.1, -run * 0.25, 0)
    rig.rot("RShoulder", -0.2 + s * 0.4, 0, -0.9 - s * 0.5)
    rig.rot("RElbow", 0, 0, -1.25 - c * 0.35)
    rig.rot("LShoulder", -0.2 - s * 0.4, 0, 0.9 - s * 0.5)
    rig.rot("LElbow", 0, 0, 1.25 + c * 0.35)
    rig.rot("RHip", -0.8 + run * 0.7, 0, 0)
    rig.rot("RKnee", 0.5 + math.abs(run) * 0.8, 0, 0)
    rig.rot("LHip", -0.35 - run * 0.6, 0, 0)
    rig.rot("LKnee", 0.4 + math.abs(run) * 0.6, 0, 0)
end

EMOTE_POSES.fresh = function(rig, t)
    local s = math.sin(t * 7)
    local c = math.cos(t * 7)
    rig.rot("Root", 0, s * 0.18, 0, s * 0.45, math.abs(c) * 0.22, 0)
    rig.rot("Waist", 0, -s * 0.15, 0)
    rig.rot("Neck", 0.08, s * 0.4, 0)
    -- arms crossed in front of chest, alternating shoulder pop
    rig.rot("RShoulder", -1.15 + c * 0.1, 0.9, -0.35)
    rig.rot("RElbow", 0, 0, -1.85)
    rig.rot("LShoulder", -1.15 - c * 0.1, -0.9, 0.35)
    rig.rot("LElbow", 0, 0, 1.85)
    rig.rot("RHip", -math.abs(s) * 0.45, 0, 0)
    rig.rot("RKnee", math.abs(s) * 0.75, 0, 0)
    rig.rot("LHip", 0.18, 0, 0)
    rig.rot("LKnee", 0.18, 0, 0)
end

EMOTE_POSES.reanimated = function(rig, t)
    local j = math.sin(t * 22)
    local j2 = math.sin(t * 17 + 1.3)
    rig.rot("Root", j * 0.04, j2 * 0.12, j * 0.05, 0, math.abs(j) * 0.12, 0)
    rig.rot("Waist", j2 * 0.12, j * 0.22, j2 * 0.12)
    rig.rot("Neck", j * 0.25, j2 * 0.35, j * 0.2)
    rig.rot("RShoulder", -0.5 + j * 0.9, 0.4, -1.2 + j2 * 0.7)
    rig.rot("RElbow", 0, 0, -1.1 + j * 0.7)
    rig.rot("LShoulder", -0.5 + j2 * 0.9, -0.4, 1.2 + j * 0.7)
    rig.rot("LElbow", 0, 0, 1.1 + j2 * 0.7)
    rig.rot("RHip", -0.35 + j * 0.5, 0, 0)
    rig.rot("RKnee", 0.6 + j2 * 0.5, 0, 0)
    rig.rot("LHip", -0.35 - j * 0.5, 0, 0)
    rig.rot("LKnee", 0.6 - j2 * 0.5, 0, 0)
end

EMOTE_POSES.ridethepony = function(rig, t)
    local g = math.sin(t * 10)
    local c = math.cos(t * 10)
    rig.rot("Root", 0.18, 0, 0, 0, math.abs(g) * 0.32, 0)
    rig.rot("Waist", 0.35 + g * 0.12, 0, 0)
    rig.rot("Neck", -0.25, 0, 0)
    rig.rot("RShoulder", -1.45 + g * 0.25, 0.25, -0.55)
    rig.rot("RElbow", 0, 0, -0.9)
    rig.rot("LShoulder", -1.45 + g * 0.25, -0.25, 0.55)
    rig.rot("LElbow", 0, 0, 0.9)
    rig.rot("RHip", -0.85 - g * 0.45, 0, 0)
    rig.rot("RKnee", 1.0 + g * 0.4, 0, 0)
    rig.rot("LHip", -0.85 + g * 0.45, 0, 0)
    rig.rot("LKnee", 1.0 - g * 0.4, 0, 0)
    if rig.r15 then rig.rot("RAnkle", -0.25 * c, 0, 0) end
end

EMOTE_POSES.defaultdance = function(rig, t)
    local s = math.sin(t * 8)
    local c = math.cos(t * 8)
    local bounce = math.abs(math.sin(t * 16))
    rig.rot("Root", 0, s * 0.18, 0, 0, bounce * 0.28, 0)
    rig.rot("Waist", 0.12 + bounce * 0.1, -s * 0.2, 0.08)
    rig.rot("Neck", 0.1 + bounce * 0.06, s * 0.15, 0)
    rig.rot("RShoulder", -1.2 + s * 0.45, 0, -0.85 - c * 0.3)
    rig.rot("RElbow", 0, 0, -1.45 + s * 0.35)
    rig.rot("LShoulder", -1.2 - s * 0.45, 0, 0.85 - c * 0.3)
    rig.rot("LElbow", 0, 0, 1.45 - s * 0.35)
    rig.rot("RHip", -bounce * 0.5, 0, 0)
    rig.rot("RKnee", bounce * 0.85, 0, 0)
    rig.rot("LHip", -bounce * 0.5, 0, 0)
    rig.rot("LKnee", bounce * 0.85, 0, 0)
end

EMOTE_POSES.hype = function(rig, t)
    local s = math.sin(t * 11)
    local c = math.cos(t * 11)
    rig.rot("Root", 0, 0, 0, 0, math.abs(math.sin(t * 11)) * 0.45, 0)
    rig.rot("Waist", -0.15, s * 0.25, 0)
    rig.rot("Neck", -0.2, 0, 0)
    rig.rot("RShoulder", -2.7 + s * 0.35, 0.2, -0.45)
    rig.rot("RElbow", 0, 0, -0.35 - c * 0.3)
    rig.rot("LShoulder", -2.7 - s * 0.35, -0.2, 0.45)
    rig.rot("LElbow", 0, 0, 0.35 - c * 0.3)
    rig.rot("RHip", -math.abs(s) * 0.4, 0, 0)
    rig.rot("RKnee", math.abs(s) * 0.65, 0, 0)
    rig.rot("LHip", -math.abs(c) * 0.4, 0, 0)
    rig.rot("LKnee", math.abs(c) * 0.65, 0, 0)
end

EMOTE_POSES.twist = function(rig, t)
    local s = math.sin(t * 9)
    local c = math.cos(t * 9)
    rig.rot("Root", 0, s * 0.55, 0, c * 0.25, math.abs(s) * 0.2, 0)
    rig.rot("Waist", 0, -s * 0.7, 0)
    rig.rot("Neck", 0, s * 0.5, 0)
    rig.rot("RShoulder", 0, 0, -1.15 + s * 0.3)
    rig.rot("RElbow", 0, 0, -0.55)
    rig.rot("LShoulder", 0, 0, 1.15 - s * 0.3)
    rig.rot("LElbow", 0, 0, 0.55)
    rig.rot("RHip", s * 0.25, 0, 0)
    rig.rot("LHip", -s * 0.25, 0, 0)
    rig.rot("RKnee", math.abs(c) * 0.5, 0, 0)
    rig.rot("LKnee", math.abs(c) * 0.5, 0, 0)
end

EMOTE_POSES.laughitup = function(rig, t)
    local s = math.sin(t * 14)
    local c = math.cos(t * 14)
    rig.rot("Root", 0.18, 0, 0, 0, math.abs(math.sin(t * 14)) * 0.14, 0)
    rig.rot("Waist", -0.25 + s * 0.08, 0, 0)
    rig.rot("Neck", -0.35 + s * 0.12, 0, 0)
    rig.rot("RShoulder", -0.9 + s * 0.25, 0.45, -0.25)
    rig.rot("RElbow", 0, 0, -1.5 - c * 0.25)
    rig.rot("LShoulder", -0.9 - s * 0.25, -0.45, 0.25)
    rig.rot("LElbow", 0, 0, 1.5 + c * 0.25)
    rig.rot("RHip", -0.18, 0, 0)
    rig.rot("LHip", -0.18, 0, 0)
    rig.rot("RKnee", 0.32 + math.abs(c) * 0.18, 0, 0)
    rig.rot("LKnee", 0.32 + math.abs(s) * 0.18, 0, 0)
end

EMOTE_POSES.whip = function(rig, t)
    local s = math.sin(t * 7)
    local c = math.cos(t * 7)
    rig.rot("Root", 0, s * 0.35, c * 0.16, s * 0.22, math.abs(c) * 0.12, 0)
    rig.rot("Waist", 0, -s * 0.25, c * 0.25)
    rig.rot("Neck", 0, s * 0.2, -c * 0.15)
    rig.rot("RShoulder", -2.6, 0.3, -0.45 + s * 0.3)
    rig.rot("RElbow", 0, 0, -0.25)
    rig.rot("LShoulder", 0.3, 0, 0.55 + c * 0.2)
    rig.rot("LElbow", 0, 0, 0.85)
    rig.rot("RHip", -0.18 - s * 0.25, 0, 0)
    rig.rot("LHip", -0.18 + s * 0.25, 0, 0)
    rig.rot("RKnee", 0.25, 0, 0)
    rig.rot("LKnee", 0.25, 0, 0)
end

EMOTE_POSES.worm = function(rig, t)
    local w = math.sin(t * 8)
    local w2 = math.sin(t * 8 + 1.2)
    rig.rot("Root", 1.15 + w * 0.12, 0, 0, 0, 0.6 + w * 0.12, 0)
    rig.rot("Waist", -0.55 + w2 * 0.25, 0, 0)
    rig.rot("Neck", -0.45 - w * 0.2, 0, 0)
    rig.rot("RShoulder", -2.2 + w * 0.5, 0.2, -0.8)
    rig.rot("RElbow", 0, 0, -0.35 + w2 * 0.3)
    rig.rot("LShoulder", -2.2 - w * 0.5, -0.2, 0.8)
    rig.rot("LElbow", 0, 0, 0.35 + w * 0.3)
    rig.rot("RHip", -0.35 + w * 0.45, 0, 0)
    rig.rot("RKnee", 0.5 + w2 * 0.3, 0, 0)
    rig.rot("LHip", -0.35 - w * 0.45, 0, 0)
    rig.rot("LKnee", 0.5 - w2 * 0.3, 0, 0)
end

EMOTE_POSES.macarena = function(rig, t)
    local phase = (t % 3.2) / 3.2
    local rx, lx, ry, ly, rz, lz = 0, 0, 0, 0, -0.9, 0.9
    if phase < 0.25 then
        -- hands on head
        rx, lx, rz, lz = -2.4, -2.4, -0.85, 0.85
    elseif phase < 0.5 then
        -- hands on hips
        rx, lx, rz, lz = -0.45, -0.45, -1.2, 1.2
        ry, ly = 0.9, -0.9
    elseif phase < 0.75 then
        -- arms out to the side, alternating
        rz, lz = -1.5, 1.5
        ry, ly = 0.35 + math.sin(t * 10) * 0.25, -0.35 - math.sin(t * 10) * 0.25
    else
        -- hands on hips again
        rx, lx, rz, lz = -0.45, -0.45, -1.2, 1.2
        ry, ly = 0.9, -0.9
    end
    local sway = math.sin(t * 6)
    rig.rot("Root", 0, sway * 0.22, 0, sway * 0.35, math.abs(sway) * 0.12, 0)
    rig.rot("Waist", 0, -sway * 0.25, sway * 0.12)
    rig.rot("Neck", 0.05, sway * 0.25, 0)
    rig.rot("RShoulder", rx, ry, rz)
    rig.rot("RElbow", 0, 0, -1.35)
    rig.rot("LShoulder", lx, ly, lz)
    rig.rot("LElbow", 0, 0, 1.35)
    rig.rot("RHip", -math.abs(sway) * 0.3, 0, 0)
    rig.rot("RKnee", math.abs(sway) * 0.5, 0, 0)
    rig.rot("LHip", -math.abs(sway) * 0.3, 0, 0)
    rig.rot("LKnee", math.abs(sway) * 0.5, 0, 0)
end

EMOTE_POSES.groovejam = function(rig, t)
    local s = math.sin(t * 8)
    local c = math.cos(t * 8)
    rig.rot("Root", 0, s * 0.25, 0, s * 0.4, math.abs(c) * 0.22, 0)
    rig.rot("Waist", 0, -s * 0.3, c * 0.12)
    rig.rot("Neck", 0.1, s * 0.25, 0)
    if c >= 0 then
        rig.rot("RShoulder", -2.35, 0.35, -0.55)
        rig.rot("RElbow", 0, 0, -0.15)
        rig.rot("LShoulder", -0.4, -0.2, 0.95)
        rig.rot("LElbow", 0, 0, 1.25)
    else
        rig.rot("LShoulder", -2.35, -0.35, 0.55)
        rig.rot("LElbow", 0, 0, 0.15)
        rig.rot("RShoulder", -0.4, 0.2, -0.95)
        rig.rot("RElbow", 0, 0, -1.25)
    end
    rig.rot("RHip", -math.abs(s) * 0.45, 0, 0)
    rig.rot("RKnee", math.abs(s) * 0.72, 0, 0)
    rig.rot("LHip", -math.abs(c) * 0.35, 0, 0)
    rig.rot("LKnee", math.abs(c) * 0.55, 0, 0)
end

function __VH.findEmoteRemote()
    if S.emoteRemoteCache and S.emoteRemoteCache.Parent then return S.emoteRemoteCache end
    local ok, found = pcall(function()
        local remotes = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage
        for _, d in ipairs(remotes:GetDescendants()) do
            if (d:IsA("RemoteEvent") or d:IsA("RemoteFunction")) then
                local low = string.lower(d.Name)
                if string.find(low, "emote", 1, true) then return d end
            end
        end
        return nil
    end)
    if ok and found then S.emoteRemoteCache = found end
    return ok and found or nil
end

function __VH.emoteRestoreRig()
    local rig = S.emoteRig
    if rig then
        for _, e in ipairs(rig.list) do
            pcall(function() e.j.C0 = e.c0 end)
        end
    end
    S.emoteRig = nil
end

function __VH.emoteStop(silent)
    if not S.emoteActive then return end
    S.emoteActive = nil
    __VH.emoteRestoreRig()
    if S.emoteRefreshButtons then pcall(S.emoteRefreshButtons) end
    if S.emoteSetStatus then pcall(S.emoteSetStatus, "emote stopped") end
end
S.emoteStop = __VH.emoteStop

function __VH.emotePlay(indexOrId)
    local entry = nil
    local index = nil
    if type(indexOrId) == "number" then
        index = indexOrId
        entry = EMOTES[index]
    elseif type(indexOrId) == "string" then
        for i, e in ipairs(EMOTES) do
            if e.id == indexOrId or e.name == indexOrId then entry = e index = i break end
        end
    end
    if not entry then return false end
    local char, hum, root = __VH.getChar()
    if not (char and hum and root) or hum.Health <= 0 then return false end
    if S.emoteActive and S.emoteActive.id == entry.id then
        __VH.emoteStop()
        return true
    end
    __VH.emoteStop(true)
    local rig = __VH.emoteBuildRig(char)
    if #rig.list == 0 then
        if S.emoteSetStatus then pcall(S.emoteSetStatus, "emote rig unavailable") end
        return false
    end
    S.emoteRig = rig
    S.emoteActive = { id = entry.id, name = entry.name, index = index, t = 0, startedAt = tick(), char = char }
    -- non-visual side: fire the game's emote remote / Humanoid:PlayEmote when
    -- available so the emote goes through the game's own system too
    local sent = false
    local remote = __VH.findEmoteRemote()
    if remote then
        sent = pcall(function()
            if remote:IsA("RemoteEvent") then remote:FireServer(entry.name)
            else remote:InvokeServer(entry.name) end
        end)
    end
    pcall(function()
        if type(hum.PlayEmote) == "function" then hum:PlayEmote(entry.name) end
    end)
    if S.emoteSetStatus then
        pcall(S.emoteSetStatus, entry.name .. (sent and "  [server emote sent]" or "  [rig animation]"))
    end
    if S.emoteRefreshButtons then pcall(S.emoteRefreshButtons) end
    return true
end
S.emotePlay = __VH.emotePlay

function __VH.emoteStep(dt)
    local active = S.emoteActive
    if not active then return end
    local char, hum, root = __VH.getChar()
    if not (char and hum and root) or char ~= active.char or hum.Health <= 0 or hum.Sit then
        __VH.emoteStop(true)
        return
    end
    local move, vertical = __VH.getMoveKeys()
    if move.Magnitude > 0.08 or math.abs(tonumber(vertical) or 0) > 0.5 or S.mouse1Down then
        __VH.emoteStop(true)
        return
    end
    if not S.emoteRig or S.emoteRig.char ~= char then S.emoteRig = __VH.emoteBuildRig(char) end
    local rig = S.emoteRig
    active.t = (active.t or 0) + dt
    for _, e in ipairs(rig.list) do pcall(function() e.j.C0 = e.c0 end) end
    local fn = EMOTE_POSES[active.id]
    if fn then pcall(fn, rig, active.t) end
end
S.emoteStep = __VH.emoteStep

local EMOTE_KEY_MAP = {
    [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3,
    [Enum.KeyCode.Four] = 4, [Enum.KeyCode.Five] = 5, [Enum.KeyCode.Six] = 6,
    [Enum.KeyCode.Seven] = 7, [Enum.KeyCode.Eight] = 8, [Enum.KeyCode.Nine] = 9,
}

function S.buildEmoteWheel()
    if S.emoteWheel and S.emoteWheel.gui and S.emoteWheel.gui.Parent then return S.emoteWheel end
    local ui = S.ui
    local parent = (ui and ui.gui and (ui.gui.Parent or ui.gui)) or game:GetService("CoreGui")
    local gui = Instance.new("ScreenGui")
    gui.Name = "OllieEmoteWheel"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 2147483645
    gui.Parent = parent
    local panel = Instance.new("Frame")
    panel.Name = "EmotePanel"
    panel.AnchorPoint = Vector2.new(0.5, 0.5)
    panel.Position = UDim2.new(0.5, 0, 0.5, 0)
    panel.Size = UDim2.new(0, 560, 0, 360)
    panel.BackgroundColor3 = Color3.fromRGB(15, 17, 24)
    panel.BorderSizePixel = 0
    panel.Visible = false
    panel.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = panel
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(168, 85, 247)
    stroke.Thickness = 1.5
    stroke.Transparency = 0.25
    stroke.Parent = panel
    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -24, 0, 28)
    title.Position = UDim2.new(0, 14, 0, 10)
    title.BackgroundTransparency = 1
    title.Text = "EMOTES  —  press H to close  —  click one or press 1-9"
    title.TextColor3 = Color3.fromRGB(240, 244, 255)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Font = Enum.Font.GothamBold
    title.TextSize = 16
    title.Parent = panel
    local status = Instance.new("TextLabel")
    status.Name = "Status"
    status.Size = UDim2.new(1, -24, 0, 20)
    status.Position = UDim2.new(0, 14, 1, -28)
    status.BackgroundTransparency = 1
    status.Text = "idle"
    status.TextColor3 = Color3.fromRGB(170, 178, 200)
    status.TextXAlignment = Enum.TextXAlignment.Left
    status.Font = Enum.Font.Code
    status.TextSize = 13
    status.Parent = panel
    local buttons = {}
    local function refresh()
        for i, b in ipairs(buttons) do
            local e = EMOTES[i]
            local active = S.emoteActive and S.emoteActive.id == e.id
            b.BackgroundColor3 = active and Color3.fromRGB(168, 85, 247) or Color3.fromRGB(28, 31, 44)
            b.TextColor3 = active and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(220, 226, 240)
            b.Text = tostring(i) .. "  " .. e.name .. (active and "   [ON]" or "")
        end
    end
    for i, e in ipairs(EMOTES) do
        local col = (i - 1) % 4
        local row = math.floor((i - 1) / 4)
        local btn = Instance.new("TextButton")
        btn.Name = "Emote_" .. e.id
        btn.Size = UDim2.new(0, 128, 0, 52)
        btn.Position = UDim2.new(0, 14 + col * 134, 0, 48 + row * 60)
        btn.BackgroundColor3 = Color3.fromRGB(28, 31, 44)
        btn.BorderSizePixel = 0
        btn.Text = tostring(i) .. "  " .. e.name
        btn.TextColor3 = Color3.fromRGB(220, 226, 240)
        btn.Font = Enum.Font.GothamMedium
        btn.TextSize = 13
        btn.Parent = panel
        local bc = Instance.new("UICorner")
        bc.CornerRadius = UDim.new(0, 7)
        bc.Parent = btn
        btn.Activated:Connect(function()
            __VH.emotePlay(i)
            refresh()
            if S.emoteWheel then S.emoteWheel.panel.Visible = false S.emoteWheel.visible = false end
        end)
        buttons[i] = btn
    end
    S.emoteRefreshButtons = refresh
    S.emoteSetStatus = function(txt) status.Text = tostring(txt) end
    S.emoteWheel = { gui = gui, panel = panel, buttons = buttons, visible = false, refresh = refresh }
    refresh()
    return S.emoteWheel
end

function S.toggleEmoteWheel(force)
    local wheel = S.emoteWheel
    if not (wheel and wheel.gui and wheel.gui.Parent) then
        wheel = S.buildEmoteWheel()
    end
    if not wheel then return end
    local show = force
    if show == nil then show = not wheel.visible end
    wheel.visible = show == true
    wheel.panel.Visible = wheel.visible
    if wheel.visible and wheel.refresh then pcall(wheel.refresh) end
end

S.handleEmoteKey = function(input)
    if not input then return end
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    local kc = input.KeyCode
    if kc == Enum.KeyCode.H then
        S.toggleEmoteWheel()
        return true
    end
    if kc == Enum.KeyCode.Escape and S.emoteWheel and S.emoteWheel.visible then
        S.toggleEmoteWheel(false)
        return true
    end
    if S.emoteWheel and S.emoteWheel.visible then
        local n = EMOTE_KEY_MAP[kc]
        if n and EMOTES[n] then
            __VH.emotePlay(n)
            if S.emoteWheel.refresh then pcall(S.emoteWheel.refresh) end
            S.toggleEmoteWheel(false)
            return true
        end
    end
    return false
end

-- ============================================================
-- COMBAT LOG HUD (hit / miss lines, fades after ~6s)
-- ============================================================
function S.buildCombatLogHud()
    if S.logHud and S.logHud.gui and S.logHud.gui.Parent then return S.logHud end
    local ui = S.ui
    local parent = (ui and ui.gui and (ui.gui.Parent or ui.gui)) or game:GetService("CoreGui")
    local gui = Instance.new("ScreenGui")
    gui.Name = "OllieCombatLog"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 2147483644
    gui.Parent = parent
    local frame = Instance.new("Frame")
    frame.Name = "LogList"
    frame.AnchorPoint = Vector2.new(1, 0)
    frame.Position = UDim2.new(1, -14, 0, 84)
    frame.Size = UDim2.new(0, 380, 0, 180)
    frame.BackgroundTransparency = 1
    frame.Parent = gui
    local layout = Instance.new("UIListLayout")
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
    layout.VerticalAlignment = Enum.VerticalAlignment.Top
    layout.Padding = UDim.new(0, 3)
    layout.Parent = frame
    local rows = {}
    for i = 1, 7 do
        local row = Instance.new("Frame")
        row.Name = "LogRow" .. tostring(i)
        row.Size = UDim2.new(1, 0, 0, 21)
        row.BackgroundColor3 = Color3.fromRGB(8, 10, 16)
        row.BackgroundTransparency = 0.35
        row.BorderSizePixel = 0
        row.LayoutOrder = i
        row.Visible = false
        row.Parent = frame
        local rc = Instance.new("UICorner")
        rc.CornerRadius = UDim.new(0, 5)
        rc.Parent = row
        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(1, -12, 1, 0)
        label.Position = UDim2.new(0, 6, 0, 0)
        label.BackgroundTransparency = 1
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.Font = Enum.Font.Code
        label.TextSize = 13
        label.TextColor3 = Color3.fromRGB(120, 255, 170)
        label.Text = ""
        label.Parent = row
        rows[i] = { row = row, label = label }
    end
    S.logHud = { gui = gui, frame = frame, rows = rows }
    S.updateCombatLogHud = function(now)
        now = now or tick()
        local hud = S.logHud
        if not hud then return end
        local shown = 0
        local entries = S.logEntries or {}
        for i = #entries, 1, -1 do
            local e = entries[i]
            local age = now - (tonumber(e.at) or 0)
            if age >= 0 and age < 6.5 then
                shown = shown + 1
                local r = hud.rows[shown]
                if r then
                    local alpha = __VH.clamp((age - 5) / 1.5, 0, 1)
                    if alpha >= 0.99 then
                        r.row.Visible = false
                    else
                        r.row.Visible = true
                        local prefix = e.kind == "HIT" and "HIT   " or "MISS  "
                        r.label.Text = prefix .. e.text
                        r.label.TextColor3 = e.kind == "HIT" and Color3.fromRGB(120, 255, 170) or Color3.fromRGB(255, 165, 120)
                        r.label.TextTransparency = alpha
                        r.row.BackgroundTransparency = 0.3 + 0.65 * alpha
                    end
                end
                if shown >= #hud.rows then break end
            end
        end
        for i = shown + 1, #hud.rows do
            hud.rows[i].row.Visible = false
        end
    end
    return S.logHud
end

function __VH.startRuntime()
    local lastConfigStatus = 0
    local lastWorldCheck = 0

    pcall(function() if S.buildCombatLogHud then S.buildCombatLogHud() end end)
    pcall(function() if S.buildEmoteWheel then S.buildEmoteWheel() end end)
    pcall(function() if S.updateMainScale then S.updateMainScale() end end)

    -- Emote keys: H toggles the emote wheel, 1-9 play while it is open,
    -- Escape closes the wheel.
    __VH.trackConn(UserInputService.InputBegan:Connect(function(input, processed)
        if processed then return end
        if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
        if UserInputService:GetFocusedTextBox() then return end
        if S.handleEmoteKey then pcall(S.handleEmoteKey, input) end
    end))

    -- Track the whole Workspace prompt/seat set: uncapped initial scan plus
    -- incremental descendant events so interiors like the Jewelry store stay covered.
    __VH.safeCall("worldScan", __VH.refreshWorldScan)
    if Workspace.DescendantAdded then
        __VH.trackConn(Workspace.DescendantAdded:Connect(function(d)
            __VH.safeCall("worldAdded", S.worldDescendantAdded, d)
            __VH.safeCall("fpsAdded", S.fpsDescendantAdded, d)
        end))
    end
    if Workspace.DescendantRemoving then
        __VH.trackConn(Workspace.DescendantRemoving:Connect(function(d)
            __VH.safeCall("worldRemoving", S.worldDescendantRemoving, d)
        end))
    end

    -- Push carries hit confirmation (hit sound) and the kill feed (kill sound
    -- when the local player is credited).
    local pushRemote = __VH.rrRemote("Push")
    if pushRemote and pushRemote.OnClientEvent then
        __VH.trackConn(pushRemote.OnClientEvent:Connect(function(kind, payload, ...)
            if kind == "HitConfirm" then
                if type(payload) == "table" then
                    if payload.Victim ~= LP then
                        if S.rageNoteHit then pcall(S.rageNoteHit, payload) end
                        local amt = tonumber(payload.Amount) or 0
                        if amt > 0 then
                            S.SOUND.playHit()
                            if payload.Head then S.SOUND.playExtra("headshot") end
                            if payload.Broke or (tonumber(payload.Armor) or 0) > 0 then
                                S.SOUND.playExtra("armor")
                            end
                            if payload.Result == "Down" then S.SOUND.playExtra("down") end
                            if payload.Vehicle and payload.Result == "Wreck" then
                                S.SOUND.playExtra("vehicle")
                            end
                        end
                    end
                end
            elseif kind == "KillFeed" then
                if type(payload) == "table" then
                    if S.rageNoteKill then pcall(S.rageNoteKill, payload) end
                    local killer = payload.Killer
                    local victim = payload.Victim
                    local mine = (killer == LP.Name) or (killer == LP)
                        or (payload.KillerName ~= nil and payload.KillerName == LP.Name)
                    local notSelf = (victim ~= LP.Name) and (victim ~= LP)
                    if mine and notSelf then
                        S.SOUND.playKill()
                        local okStreak, streak = pcall(function()
                            return tonumber(LP:GetAttribute("Streak")) or 0
                        end)
                        if okStreak and streak >= 2 then S.SOUND.playExtra("streak") end
                    end
                end
            end
        end))
    end

    -- FireFx broadcasts every shot with the shooter as first argument. Anyone
    -- seen firing is marked Criminal for that life (Police still resolves Police).
    local fireFxRemote = __VH.rrRemote("FireFx")
    if fireFxRemote and fireFxRemote.OnClientEvent then
        __VH.trackConn(fireFxRemote.OnClientEvent:Connect(function(shooter, weaponId, ...)
            ROLE_PROBE.onFireFx(shooter, weaponId)
        end))
    end

    __VH.trackConn(UserInputService.InputBegan:Connect(function(input, processed)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            if S.ui and S.ui.main and S.ui.main.Visible then
                S.mouse1Down = false
                return
            end
            S.mouse1Down = true
        elseif IS_TOUCH and input.UserInputType == Enum.UserInputType.Touch then
            -- mobile: remember where the finger landed; a short still tap fires
            -- one aim/trigger pulse on release, drags stay camera movement
            if processed then return end
            if S.ui and S.ui.main and S.ui.main.Visible then return end
            S.touchTap = { input = input, pos = input.Position, t = tick() }
        end
    end))
    __VH.trackConn(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            S.mouse1Down = false
        elseif IS_TOUCH and input.UserInputType == Enum.UserInputType.Touch then
            local tap = S.touchTap
            if tap and tap.input == input then
                S.touchTap = nil
                local moved = (input.Position - tap.pos).Magnitude
                if moved < 14 and tick() - tap.t < 0.32 then
                    S.mouse1Down = true
                    local stamp = tick()
                    S.touchFireStamp = stamp
                    task.delay(0.12, function()
                        if S.touchFireStamp == stamp then S.mouse1Down = false end
                    end)
                end
            end
        end
    end))

    __VH.trackConn(LP.CharacterAdded:Connect(function()
        task.wait(0.35)
        if S.unloaded then return end
        __VH.safeCall("respawn-char", function()
            if C.spinbot then
                local _, hum = __VH.getChar()
                if hum then pcall(function() hum.AutoRotate = false end) end
            end
        end)
    end))

    -- autosave while settings are dirty
    task.spawn(function()
        while not S.unloaded do
            task.wait(1)
            if S.unloaded then break end
            local now = tick()
            if C.autoSaveConfig and S.saveDirty and now - lastConfigStatus > 1.5 then
                lastConfigStatus = now
                __VH.safeCall("autosave", __VH.saveConfig)
                S.saveDirty = false
            end
        end
    end)

    -- Camera/Ragebot aim runs after the default camera update.
    if RunService.BindToRenderStep then
        pcall(function()
            if RunService.UnbindFromRenderStep then
                RunService:UnbindFromRenderStep("olliE_AimCamera")
            end
            RunService:BindToRenderStep("olliE_AimCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
                __VH.safeCall("aimCamera", __VH.applyAimCamera, dt)
            end)
        end)
    end

    -- Silent aim + No Spread intercept the native ROB RUSH Fire remote.
    pcall(function()
        if not __VH.installFireHook() then S.fireHookInstalled = false end
    end)

    __VH.trackConn(RunService.RenderStepped:Connect(function(dt)
        if S.unloaded then return end
        if dt > 0.25 then dt = 0.05 end
        local now = tick()
        Cam = Workspace.CurrentCamera or Cam

        if Cam and C.fov then
            local wantFov = __VH.clamp(tonumber(C.fov) or 70, 50, 120)
            if math.abs((tonumber(Cam.FieldOfView) or 70) - wantFov) > 0.05 then
                __VH.safeCall("fovOverride", function()
                    Cam.FieldOfView = wantFov
                end)
            end
        end

        if S.updateMainScale then __VH.safeCall("uiScale", S.updateMainScale) end
        if S.ui and S.ui.fpsTag then
            S._fpsFrames = (S._fpsFrames or 0) + 1
            S._fpsTime = (S._fpsTime or 0) + dt
            if S._fpsTime >= 0.5 then
                local fps = math.floor(S._fpsFrames / S._fpsTime + 0.5)
                S.ui.fpsTag.Text = tostring(fps) .. " FPS"
                S.ui.fpsTag.TextColor3 = fps >= 50 and S.theme.good or (fps >= 30 and S.theme.accent2 or S.theme.danger)
                S._fpsFrames = 0
                S._fpsTime = 0
            end
        end
        __VH.safeCall("movement", __VH.movementRuntime, dt)
        __VH.safeCall("carFly", __VH.carFlyRuntime, dt)
        __VH.safeCall("customCharacter", S.customCharacterStep, dt)
        __VH.safeCall("gunColor", S.gunColorStep, dt)
        __VH.safeCall("emote", S.emoteStep, dt)
        __VH.safeCall("aimbot", __VH.runAimbot, dt)
        __VH.safeCall("autoKill", __VH.autoKillStep, dt)
        __VH.safeCall("autoReload", __VH.autoReloadStep)
        __VH.safeCall("esp", __VH.updateESP)
        __VH.safeCall("fovCircle", __VH.updateAimbotFovCircle)
        __VH.safeCall("autoLoot", __VH.autoLootStep, now)
        __VH.safeCall("autoSell", __VH.autoSellStep, now)
        __VH.safeCall("shotLog", S.flushShotLog, now)
        __VH.safeCall("combatLog", S.updateCombatLogHud, now)

        if S.stepPreviews then
            __VH.safeCall("previews", S.stepPreviews, dt)
        end

        -- if the world was empty at boot, retry the full scan occasionally
        if now - lastWorldCheck >= 8 then
            lastWorldCheck = now
            if #(S.prompts or {}) == 0 and #(S.seats or {}) == 0 then
                __VH.safeCall("worldScanRetry", __VH.refreshWorldScan)
            end
        end

        if S.ui and S.ui.tickTargets then
            local page = S.ui.pages and S.ui.pages["TARGETS"]
            if page and page.Visible then __VH.safeCall("targetsTick", S.ui.tickTargets) end
        end
    end))
end

-- ============================================================
-- TEARDOWN (re-execution / unload)
-- ============================================================
function __VH.teardown()
    if S.unloaded then return end
    S.unloaded = true
    if ENV and ENV.olliE_Cleanup == __VH.teardown then ENV.olliE_Cleanup = nil end
    if ENV and type(ENV.olliE_Debug) == "table" and ENV.olliE_Debug.S == S then ENV.olliE_Debug = nil end

    pcall(function() __VH.releaseAllHolds() end)
    pcall(function() if S.uninstallFireHook then S.uninstallFireHook() end end)
    pcall(function() if S.SOUND and S.SOUND.cleanup then S.SOUND.cleanup() end end)
    pcall(function() if S.emoteStop then S.emoteStop(true) end end)
    pcall(function()
        if S.emoteWheel and S.emoteWheel.gui then S.emoteWheel.gui:Destroy() end
        S.emoteWheel = nil
        S.emoteRefreshButtons = nil
        S.emoteSetStatus = nil
        if S.logHud and S.logHud.gui then S.logHud.gui:Destroy() end
        S.logHud = nil
        S.updateCombatLogHud = nil
    end)
    pcall(function() S.resolverState = {} end)
    pcall(function() S.profileUI = nil end)

    -- hand the character back to the game's movement controller
    pcall(function()
        local _, hum, root = __VH.getChar()
        if S.spinWasOn then
            if hum then pcall(function() hum.AutoRotate = true end) end
            S.spinWasOn = false
        end
        if S.speedWasOn then
            if hum then pcall(function() hum.WalkSpeed = tonumber(S.speedOriginal) or 16 end) end
            S.speedWasOn = false
        end
        if S.jumpWasOn then
            local orig = S.jumpOriginal or {}
            if hum then
                pcall(function()
                    hum.UseJumpPower = orig.useJumpPower == true
                    hum.JumpPower = tonumber(orig.jumpPower) or 50
                    if orig.jumpHeight then hum.JumpHeight = orig.jumpHeight end
                end)
            end
            S.jumpWasOn = false
        end
        if S.noclipActive then
            __VH.setNoclip(false)
            S.noclipActive = false
        end
        if S.flyActive and root then
            pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
        end
        S.flyActive = false
        S.carFlyActive = false
        S.lastInfJump = nil
        S.speedApplied = nil
        S.jumpApplied = nil
    end)

    -- restore world look
    pcall(function()
        local L = Lighting
        local o = S.lightingOrig
        if o then
            L.Brightness = o.Brightness
            L.ClockTime = o.ClockTime
            L.Ambient = o.Ambient
            L.OutdoorAmbient = o.OutdoorAmbient
            L.FogEnd = o.FogEnd
            L.GlobalShadows = o.GlobalShadows
            L.ExposureCompensation = o.ExposureCompensation
        end
    end)
    pcall(function() S.fpsRestore() end)

    -- release chams highlights and every drawing object
    pcall(function()
        for _, entry in pairs(S.chamsPool or {}) do S.destroyPlayerChams(entry) end
        S.chamsPool = {}
        for _, entry in pairs(S.espPool or {}) do __VH.destroyPlayerEsp(entry) end
        for _, entry in pairs(S.vehicleEsp or {}) do __VH.destroyVehicleEsp(entry) end
        for _, obj in pairs(S.lootEsp or {}) do __VH.removeObj(obj) end
        if S.fovCircle then __VH.removeObj(S.fovCircle) end
        S.espPool = {}
        S.esp = {}
        S.vehicleEsp = {}
        S.lootEsp = {}
        S.fovCircle = nil
    end)

    S.mouse1Down = false
    S.touchTap = nil
    S.touchVertical = 0
    S.touchUp = false
    S.touchDown = false
    S.aimTarget = nil
    S.silentAimTarget = nil
    S.autoKillTarget = nil
    if S.AK then S.AK.target = nil end
    pcall(function() if S.clearCustomCharacter then S.clearCustomCharacter() end end)
    pcall(function() if __VH.ccDestroyLayer then __VH.ccDestroyLayer() end end)
    pcall(function() if S.clearGunColor then S.clearGunColor() end end)
    S.rageShots = {}
    S.promptHolds = {}
    pcall(function() if S.hideFenceWaypoint then S.hideFenceWaypoint() end end)
    pcall(function()
        for _, k in ipairs({ "chevA", "chevB", "tip", "label", "dist" }) do
            local o = S.fenceWp and S.fenceWp[k]
            if o then o:Remove() end
        end
        if S.fenceWp then S.fenceWp = { ready = false } end
    end)
    S.lastAimFire = nil

    pcall(function()
        if RunService.UnbindFromRenderStep then
            RunService:UnbindFromRenderStep("olliE_AimCamera")
        end
    end)
    for _, conn in ipairs(S.conns or {}) do
        pcall(function() conn:Disconnect() end)
    end
    S.conns = {}

    pcall(function()
        if S.ui then
            if S.ui.closePopup then S.ui.closePopup() end
            if S.ui.gui then S.ui.gui:Destroy() end
            S.ui.gui = nil
            S.ui.main = nil
            S.ui.pages = {}
            S.ui.tabButtons = {}
            S.ui.tickTargets = nil
            S.ui.configStatus = nil
            S.ui.status = nil
        end
    end)
    S.widgets = {}
    S.bindRefreshers = {}
end
S.teardown = __VH.teardown
if ENV then
    ENV.olliE_Cleanup = __VH.teardown
    if ENV.olliE_Expose then ENV.olliE_Debug = { S = S, C = C } end
end

if bootOk then
    local rtOk, rtErr = pcall(__VH.startRuntime)
    if not rtOk then
        warn("[VANTA] runtime error: " .. tostring(rtErr))
    end
end
__VH.toast("VANTA loaded. " .. __VH.bindLabel(C.menuBind or "Key:RightShift") .. " toggles the menu.")
