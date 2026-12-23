-- ROB RUNNER | VANTA
-- Lua / Roblox executor script. No key system.
-- right shift toggles the menu. ESP tab is now VISUALS.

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

-- Re-execution guard: a previous copy of the hub keeps its cleanup closure on
-- getgenv(). Run it before the new copy builds anything so the old loop,
-- connections, drawings and GUI are gone before the bench comes back up.
if ENV and type(ENV.olliE_Cleanup) == "function" then
    local okPrev, errPrev = pcall(ENV.olliE_Cleanup)
    if not okPrev then warn("[olliE] previous cleanup: " .. tostring(errPrev)) end
end
if ENV then ENV.olliE_Cleanup = nil end

local function safe(fn, ...)
    local args = { ... }
    return pcall(function()
        return fn(table.unpack(args))
    end)
end

local function protect(gui)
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

local function safeCall(name, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        S.errors = S.errors or {}
        local n = (S.errors[name] or 0) + 1
        S.errors[name] = n
        if n <= 3 then
            warn("[olliE] " .. tostring(name) .. ": " .. tostring(err))
        end
    end
    return ok
end
S.safeCall = safeCall

S.conns = S.conns or {}
local function trackConn(conn)
    if conn then table.insert(S.conns, conn) end
    return conn
end
S.trackConn = trackConn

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
    autoSwitch = true,
    rapidFire = false,
    nospread = true,
    triggerBot = false,
    autoKill = false,
    autoKillRange = 180,
    targetPriority = "Smart",
    resolver = true,
    resolverMode = "Hybrid",
    resolverPrediction = 0.12,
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
    lootEsp = true,
    espMaxDist = 600,
    -- movement
    spinbot = false,
    spinSpeed = 360,
    speedEnabled = false,
    walkSpeed = 16,
    jumpEnabled = false,
    jumpPower = 50,
    noclip = false,
    infiniteJump = false,
    fly = false,
    flySpeed = 20,
    -- vehicle
    carFly = false,
    carFlySpeed = 30,
    carFlyVertical = 12,
    voidProtect = true,
    -- loot
    autoLoot = false,
    autoSell = false,
    autoSellMin = 0,
    lootFilter = "Quest, Key, Bomb",
    lootRange = 12,
    -- sounds (50 real recorded presets shared by every cue, fetched lazily)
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
                                bm[feature] = mode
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

local CONFIG_FILE = "robrunner_ollie_config.json"
local RR_NAME = "VANTA"
local RR_VERSION = "3.0.0"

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
                        clean[feature] = mode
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

local function loadConfig()
    if not (isfile and readfile and isfile(CONFIG_FILE)) then return end
    local ok, data = pcall(function()
        return HttpService:JSONDecode(readfile(CONFIG_FILE))
    end)
    if ok and type(data) == "table" then S.applyConfigData(data) end
end
local function saveConfig()
    if not (writefile and HttpService) then return end
    pcall(function()
        writefile(CONFIG_FILE, HttpService:JSONEncode(C))
    end)
end
loadConfig()
C.blacklist = S.sanitizeBlacklist(C.blacklist)
C.profiles = S.sanitizeProfiles(C.profiles)
C.activeProfile = S.cleanProfileName(C.activeProfile) or ""
S.rebuildBlacklistIndex()

-- ============================================================
-- UTILITY
-- ============================================================
local function rgb(r, g, b, a)
    return Color3.fromRGB(r or 255, g or 255, b or 255), a or 1
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function lower(s)
    return tostring(s or ""):lower()
end

local function containsAny(s, words)
    s = lower(s)
    for _, w in ipairs(words) do
        if s:find(w, 1, true) then return true end
    end
    return false
end

local function round(n)
    return math.floor(n + 0.5)
end

local function formatNumber(n)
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
    return clamp(value, 0, 50)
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

local function splitFilter(str)
    local out = {}
    for part in string.gmatch(tostring(str or ""), "[^,]+") do
        local trimmed = part:match("^%s*(.-)%s*$")
        if trimmed ~= "" then table.insert(out, lower(trimmed)) end
    end
    return out
end

local function isFilteredLoot(name)
    local n = lower(name)
    for _, f in ipairs(splitFilter(C.lootFilter)) do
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

local function lootAttr(obj, name)
    if not obj then return nil end
    local ok, v = pcall(function() return obj:GetAttribute(name) end)
    if ok then return v end
    return nil
end

-- The harbor Fence NPC lives at CitySites.Fence. Anything under that model is
-- a panel prompt, never a loot pickup.
local function isFencePanelPath(obj)
    local node = obj
    local depth = 0
    while node and depth < 12 do
        local okN, n = pcall(function() return node.Name end)
        if okN and type(n) == "string" and lower(n) == "fence" then
            local okP, p = pcall(function() return node.Parent end)
            if okP and p then
                local okPN, pn = pcall(function() return p.Name end)
                if okPN and type(pn) == "string" and lower(pn) == "citysites" then return true end
            end
        end
        local okPar, par = pcall(function() return node.Parent end)
        node = okPar and par or nil
        depth = depth + 1
    end
    return false
end

-- A prompt is loot if ROB RUNNER tags it (Loot attribute or Loot_* name) or
-- its text reads like a pickup. Server-disabled prompts and panel prompts
-- (Fence, stores, wardrobe, ...) are rejected before any positive tag is read.
local function promptIsLoot(prompt, parent)
    if not prompt then return false end
    if not parent then
        local okPar, par = pcall(function() return prompt.Parent end)
        parent = okPar and par or nil
    end
    if lootAttr(prompt, "ServerEnabled") == false or lootAttr(parent, "ServerEnabled") == false then return false end
    local kind = lootAttr(prompt, "Kind")
    if kind == nil then kind = lootAttr(parent, "Kind") end
    if kind == "Panel" then return false end
    if lootAttr(prompt, "Panel") ~= nil or lootAttr(parent, "Panel") ~= nil then return false end
    if lootAttr(prompt, "Carry") == "Any" or lootAttr(parent, "Carry") == "Any" then return false end
    if isFencePanelPath(parent) or isFencePanelPath(prompt) then return false end
    if lootAttr(prompt, "Loot") ~= nil or lootAttr(parent, "Loot") ~= nil then return true end
    local pname = lower(prompt.Name) .. " " .. lower(parent and parent.Name or "")
    if pname:find("loot", 1, true) then return true end
    local label = tostring(prompt.ObjectText or "") .. " " .. tostring(prompt.ActionText or "") .. " " .. tostring(parent and parent.Name or "")
    return containsAny(label, LOOT_WORDS)
end
S.promptIsLoot = promptIsLoot

local function hasWaterWord(inst)
    if not inst then return false end
    local n = lower(inst.Name)
    return n:find("water", 1, true) or n:find("void", 1, true) or n:find("river", 1, true)
        or n:find("ocean", 1, true) or n:find("sea", 1, true)
end

local function isWaterHit(hit)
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
    return hasWaterWord(hit.Instance)
end

local function getChar()
    local c = LP.Character
    if not c then return nil end
    local h = c:FindFirstChildOfClass("Humanoid")
    local r = c:FindFirstChild("HumanoidRootPart")
    if not (h and r) then return nil end
    return c, h, r
end

local function getRoot(plr)
    local c = plr.Character
    if not c then return nil end
    local h = c:FindFirstChildOfClass("Humanoid")
    local r = c:FindFirstChild("HumanoidRootPart")
    if not (h and r) then return nil end
    return r, h, c
end

local function worldToScreen(pos)
    if not Cam then return nil, false end
    local sp, on = Cam:WorldToViewportPoint(pos)
    return sp, on and sp.Z > 0
end

local function getLastNumber(str)
    local s = tostring(str or "")
    local id = s:match("bundles/(%d+)") or s:match("catalog/(%d+)") or s:match("asset/(%d+)")
    if id then return id end
    local last = nil
    for n in string.gmatch(s, "%d+") do
        last = n
    end
    return last
end

local function toast(msg)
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
    saveConfig()
    S.refreshBlacklistViews()
    toast("blacklisted " .. tostring(plr.DisplayName or plr.Name or id))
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
    saveConfig()
    S.refreshBlacklistViews()
    toast("removed from blacklist")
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
    saveConfig()
    S.refreshBlacklistViews()
    toast("blacklist cleared")
end

-- ============================================================
-- KEY / MOUSE BINDS
-- ============================================================
local RESERVED_BINDS = { Escape = true }
local BIND_LABELS = {
    aimbot = "Aimbot", triggerBot = "Trigger Bot", autoReload = "Auto Reload",
    rapidFire = "Rapid Fire", nospread = "No Spread (Noscopes)",
    aimbotAutoFire = "Aimbot Auto Fire", wallbang = "Wallbang", visibleOnly = "Visible Only",
    ignoreCivilians = "Ignore Civilians",
    autoKill = "Auto Kill", fpsBoost = "FPS Boost (Gray Walls)", shotsToKill = "Shots To Kill",
    showFov = "Show Aimbot FOV",
    esp = "Master ESP", playerEsp = "Player ESP", civilianEsp = "Civilian ESP", boxEsp = "Full Box",
    cornerBoxes = "Corner Boxes", healthBar = "Health Bar", nameEsp = "Player Name",
    roleEsp = "Role Tag (Police / Civilian / Criminal)",
    distEsp = "Distance", weaponEsp = "Weapon Icon", tracerEsp = "Tracers",
    chams = "Chams (Highlight)", chamsThroughWalls = "Chams Through Walls",
    skeletonEsp = "Skeleton ESP", armorEsp = "Armor ESP (Bar + Value)",
    hpTextEsp = "Health Text (HP)", bagEsp = "Bag Value ESP",
    headDot = "Head Dot", offscreenEsp = "Offscreen Arrows",
    vehicleEsp = "Car ESP", lootEsp = "Loot ESP",
    spinbot = "Spinbot", fly = "Character Fly", speedEnabled = "Custom Walk Speed",
    jumpEnabled = "Custom Jump Power", infiniteJump = "Infinite Jump", noclip = "Noclip",
    carFly = "Car Fly", voidProtect = "Void & Water Protection",
    autoLoot = "Auto Loot", autoSell = "Auto Sell (Fence)", fullbright = "Fullbright", teamCheck = "Team Check",
    autoSwitch = "Auto Switch (Empty Mag)", resolver = "Resolver (Predict Target)",
    hitSound = "Hit Sound", killSound = "Kill Sound",
    headshotSound = "Headshot Sound", armorSound = "Armor Hit / Break Sound",
    downSound = "Down Sound", streakSound = "Kill Streak Sound", vehicleSound = "Vehicle Hit / Wreck Sound",
}
local BINDABLE_KEYS = {
    "aimbot", "triggerBot", "autoReload", "autoSwitch", "rapidFire", "nospread", "aimbotAutoFire", "wallbang", "visibleOnly",
    "ignoreCivilians", "autoKill", "resolver", "fpsBoost", "shotsToKill", "showFov", "teamCheck",
    "esp", "playerEsp", "civilianEsp", "boxEsp", "cornerBoxes", "healthBar", "nameEsp", "roleEsp",
    "distEsp", "weaponEsp", "tracerEsp",
    "chams", "chamsThroughWalls", "skeletonEsp", "armorEsp", "hpTextEsp", "bagEsp", "headDot", "offscreenEsp",
    "vehicleEsp", "lootEsp",
    "spinbot", "fly", "speedEnabled", "jumpEnabled", "infiniteJump", "noclip",
    "carFly", "voidProtect",
    "autoLoot", "autoSell", "fullbright",
    "hitSound", "killSound",
    "headshotSound", "armorSound", "downSound", "streakSound", "vehicleSound",
}
local BINDABLE_SET = {}
for _, k in ipairs(BINDABLE_KEYS) do BINDABLE_SET[k] = true end

local function inputToMenuBindName(input)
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

local function inputToBindName(input)
    local name = inputToMenuBindName(input)
    if not name then return nil end
    if name:sub(1, 4) == "Key:" then
        local keyName = name:sub(5)
        if RESERVED_BINDS[keyName] then return nil end
        if (C.menuBind or "Key:RightShift") == name then return nil end
    end
    return name
end

local function bindLabel(bind)
    if not bind or bind == "" then return "UNBOUND" end
    bind = tostring(bind)
    if bind:sub(1, 4) == "Key:" then return string.upper(bind:sub(5)) end
    if bind == "MouseButton1" then return "MOUSE 1" end
    if bind == "MouseButton2" then return "MOUSE 2" end
    if bind == "MouseButton3" then return "MOUSE 3" end
    return string.upper(bind)
end

local function isBindableKey(key)
    return type(key) == "string" and BINDABLE_SET[key] == true and type(DEFAULTS[key]) == "boolean"
end

local function bindModeOf(key)
    local mode = C.bindModes and C.bindModes[key]
    return mode == "hold" and "hold" or "toggle"
end

S.bindRefreshers = S.bindRefreshers or {}
S.holdRestore = S.holdRestore or {}
S.capturingBind = nil
S.capturingMenu = false
S.capturingPanic = false

local function addBindRefresher(fn)
    table.insert(S.bindRefreshers, fn)
    pcall(fn)
    return fn
end
S.addBindRefresher = addBindRefresher

local function refreshBindsUI()
    for _, fn in ipairs(S.bindRefreshers or {}) do pcall(fn) end
end
S.refreshBindsUI = refreshBindsUI

local function beginBindCapture(key)
    if S.capturingBind == key then
        S.capturingBind = nil
        refreshBindsUI()
        toast("bind cancelled")
        return
    end
    S.capturingBind = key
    S.capturingMenu = false
    S.capturingPanic = false
    S.bindCaptureReadyAt = tick() + 0.2
    refreshBindsUI()
    toast("press a key or mouse button for " .. tostring(BIND_LABELS[key] or key) .. " (ESC cancels)")
end

local function beginMenuBindCapture()
    if S.capturingMenu then
        S.capturingMenu = false
        refreshBindsUI()
        toast("menu bind cancelled")
        return
    end
    S.capturingMenu = true
    S.capturingBind = nil
    S.capturingPanic = false
    S.menuCaptureReadyAt = tick() + 0.2
    refreshBindsUI()
    toast("press a key or mouse button for the menu (ESC cancels)")
end

local function beginPanicBindCapture()
    if S.capturingPanic then
        S.capturingPanic = false
        refreshBindsUI()
        toast("panic bind cancelled")
        return
    end
    S.capturingPanic = true
    S.capturingBind = nil
    S.capturingMenu = false
    S.panicCaptureReadyAt = tick() + 0.2
    refreshBindsUI()
    toast("press a key or mouse button for the panic key (ESC cancels)")
end

local function setFeatureState(key, value, quiet, noSave)
    if not isBindableKey(key) then return false end
    C[key] = value and true or false
    local widget = S.widgets and S.widgets[key]
    if widget and widget.set then pcall(widget.set, C[key]) end
    if S.onUIChange then pcall(S.onUIChange, key, C[key]) end
    if not noSave then S.saveDirty = true end
    if not quiet then
        toast(tostring(BIND_LABELS[key] or key) .. "  " .. (C[key] and "ON" or "OFF"))
    end
    return true
end

local function releaseAllHolds()
    local released = false
    for feature, prev in pairs(S.holdRestore or {}) do
        S.holdRestore[feature] = nil
        setFeatureState(feature, prev, true, true)
        released = true
    end
    return released
end
S.releaseAllHolds = releaseAllHolds

-- ============================================================
-- DRAWING POOL
-- ============================================================
local function newObj(kind)
    if not DRAW then return {} end
    local ok, obj = pcall(DRAW.new, kind)
    if ok then return obj end
    return {}
end

local function removeObj(obj)
    if not obj then return end
    pcall(function() obj:Remove() end)
end

local function showObj(obj, visible)
    if not obj then return end
    obj.Visible = visible and true or false
end

local function setColor(obj, col)
    if not obj then return end
    obj.Color = col
end

-- ============================================================
-- ROLE DETECTION (ROB RUNNER: Police / Civilian / Criminal)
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
local function roleFromText(text)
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
local function roleFromColorName(name)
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
local function roleFromRGB(r, g, b)
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return nil end
    local maxc = math.max(r, g, b)
    local minc = math.min(r, g, b)
    if maxc < 0.08 then return nil end
    if maxc - minc < 0.12 then return "Civilian" end
    if b > r * 1.2 and b >= g * 1.05 then return "Police" end
    if r > b * 1.2 and r >= g * 1.05 then return "Criminal" end
    return nil
end
local function roleFromValue(v)
    if type(v) == "string" then return roleFromText(v) end
    if type(v) == "table" or type(v) == "userdata" then
        local ok, name = pcall(function() return v.Name end)
        if ok and type(name) == "string" then return roleFromText(name) end
    end
    return nil
end
local function looksLikeRoleKey(key)
    if ROLE_SCAN_KEYS[key] then return true end
    return string.find(key, "role", 1, true) ~= nil or string.find(key, "team", 1, true) ~= nil
        or string.find(key, "class", 1, true) ~= nil or string.find(key, "job", 1, true) ~= nil
        or string.find(key, "side", 1, true) ~= nil
end
local function scanRoleAttributes(obj)
    if not obj then return nil end
    local ok, attrs = pcall(function() return obj:GetAttributes() end)
    if not (ok and type(attrs) == "table") then return nil end
    local fallback = nil
    for k, v in pairs(attrs) do
        local key = string.gsub(string.lower(tostring(k)), "[^%a]", "")
        local role = nil
        if type(v) == "boolean" then
            if v == true then role = roleFromText(key) end
        elseif type(v) == "number" then
            role = nil
        else
            role = roleFromValue(v)
        end
        if role then
            if looksLikeRoleKey(key) then return role end
            fallback = fallback or role
        end
    end
    return fallback
end
local function scanRoleValues(obj)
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
                local role = roleFromValue(v)
                if role then
                    if looksLikeRoleKey(key) then return role end
                    fallback = fallback or role
                end
            end
        elseif cls == "BoolValue" then
            local okVal, v = pcall(function() return d.Value end)
            if okVal and v == true then
                local role = roleFromText(key)
                if role then return role end
            end
        end
    end
    return fallback
end
local function roleFromTeam(plr, nameOnly)
    local okTeam, team = pcall(function() return plr.Team end)
    if okTeam and team then
        local okName, name = pcall(function() return team.Name end)
        if okName and type(name) == "string" then
            local role = roleFromText(name)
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
                    local role = roleFromColorName(cn)
                    if role then return role end
                end
                local okC, c = pcall(function() return tc.Color end)
                if okC and type(c) == "table" then
                    local role = roleFromRGB(c.R, c.G, c.B)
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
            local role = roleFromColorName(cn)
            if role then return role end
        end
        local okC, c = pcall(function() return tc.Color end)
        if okC and type(c) == "table" then
            local role = roleFromRGB(c.R, c.G, c.B)
            if role then return role end
        end
    end
    return nil
end
local function roleFromBodyColors(char)
    if not char then return nil end
    local bc = char:FindFirstChildOfClass("BodyColors")
    if not bc then return nil end
    local ok, c = pcall(function() return bc.TorsoColor3 end)
    if ok and type(c) == "table" then
        local role = roleFromRGB(c.R, c.G, c.B)
        if role then return role end
    end
    local okB, b = pcall(function() return bc.TorsoColor end)
    if okB and b then
        local okN, n = pcall(function() return b.Name end)
        if okN then
            local role = roleFromColorName(n)
            if role then return role end
        end
        local okC, col = pcall(function() return b.Color end)
        if okC and type(col) == "table" then
            return roleFromRGB(col.R, col.G, col.B)
        end
    end
    return nil
end
S.roleCache = setmetatable({}, { __mode = "k" })
-- Shooter evidence: the server broadcasts FireFx with the shooter as the first
-- argument. Anyone seen firing is Criminal for that life; everyone else stays
-- Civilian until they fire (or is Police when their team/role says Police).
S.roleShots = setmetatable({}, { __mode = "k" })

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
    S.roleShots[plr] = { char = char, at = tick(), weapon = weaponId }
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

function ROLE_PROBE.onFireFx(shooter, weaponId)
    local plr = nil
    if typeof(shooter) == "Instance" then
        if shooter:IsA("Player") then
            plr = shooter
        elseif shooter:IsA("Model") then
            local okP, p = pcall(function() return Players:GetPlayerFromCharacter(shooter) end)
            if okP then plr = p end
            if not plr then
                local owner = ROLE_PROBE.attr(shooter, "Owner")
                if owner ~= nil then
                    local okU, p2 = pcall(function() return Players:GetPlayerByUserId(tonumber(owner) or -1) end)
                    if okU then plr = p2 end
                end
            end
        end
    end
    if plr and plr ~= LP then
        return ROLE_PROBE.markShooter(plr, weaponId)
    end
    return false
end

local function getPlayerRole(plr)
    if not plr then return "Civilian" end
    local char = plr.Character
    local now = tick()
    local cached = S.roleCache[plr]
    if cached and now - cached.t < 0.35 and cached.char == char then return cached.role end
    local role = nil
    -- 1. Police team/role always resolves Police, even inside a safe zone or
    --    while firing.
    local attrRole = scanRoleAttributes(plr) or scanRoleValues(plr)
    if not attrRole then
        local ls = plr:FindFirstChild("leaderstats")
        if ls then attrRole = scanRoleValues(ls) end
    end
    if not attrRole and char then
        attrRole = scanRoleAttributes(char) or scanRoleValues(char)
    end
    local okTeamVal, teamVal = pcall(function() return plr.Team end)
    local hasTeam = okTeamVal and teamVal ~= nil
    local isPolice = (attrRole == "Police")
    if not isPolice and hasTeam then
        isPolice = (roleFromTeam(plr, true) == "Police")
    end
    if isPolice then
        role = "Police"
    elseif ROLE_PROBE.isShooter(plr, char) then
        -- 2. Seen shooting (FireFx broadcast) => Criminal.
        role = "Criminal"
    else
        -- 3. No shot seen => Civilian.
        role = "Civilian"
    end
    S.roleCache[plr] = { role = role, t = now, char = char }
    return role
end
S.getPlayerRole = getPlayerRole
S.ROLE_STYLE = ROLE_STYLE

-- ============================================================
-- CUSTOM HIT / KILL SOUNDS (50 real recorded presets, shared catalog)
-- ============================================================
local function initSoundModule()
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
            return BUILTIN_LAND, clamp(f1 / 180, 0.5, 1.8)
        end
        return BUILTIN_SLIDER, clamp(f1 / 1800, 0.8, 3.2)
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
        local vol = clamp(tonumber(C.soundVolume) or 1, 0, 3)
        local ok = pcall(function()
            voice.SoundId = url
            voice.Volume = clamp(vol * (tonumber(spec.vol) or 0.85), 0, 5)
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
initSoundModule()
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

local function newPlayerEsp()
    local t = {
        box = newObj("Square"),
        name = newObj("Text"),
        safeTag = newObj("Text"),
        info = newObj("Text"),
        dist = newObj("Text"),
        hpBg = newObj("Square"),
        hpBar = newObj("Square"),
        armorBg = newObj("Square"),
        armorBar = newObj("Square"),
        hpText = newObj("Text"),
        armorText = newObj("Text"),
        bagText = newObj("Text"),
        tracer = newObj("Line"),
        iconBg = newObj("Square"),
        icon = newObj("Text"),
        headDot = newObj("Circle"),
        arrow = newObj("Square"),
        arrowLine = newObj("Line"),
        arrowText = newObj("Text"),
        corners = {},
        skeleton = {},
    }
    for i = 1, 8 do
        t.corners[i] = newObj("Line")
    end
    for i = 1, S.skeletonLineCount do
        local line = newObj("Line")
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

local function destroyPlayerEsp(t)
    if not t then return end
    removeObj(t.box)
    removeObj(t.name)
    removeObj(t.info)
    removeObj(t.dist)
    removeObj(t.hpBg)
    removeObj(t.hpBar)
    removeObj(t.armorBg)
    removeObj(t.armorBar)
    removeObj(t.hpText)
    removeObj(t.armorText)
    removeObj(t.safeTag)
    removeObj(t.bagText)
    removeObj(t.tracer)
    removeObj(t.iconBg)
    removeObj(t.icon)
    removeObj(t.headDot)
    removeObj(t.arrow)
    removeObj(t.arrowLine)
    removeObj(t.arrowText)
    for _, c in pairs(t.corners) do removeObj(c) end
    for _, line in pairs(t.skeleton or {}) do removeObj(line) end
end

local function hidePlayerEsp(t)
    if not t then return end
    showObj(t.box, false)
    showObj(t.name, false)
    showObj(t.safeTag, false)
    showObj(t.info, false)
    showObj(t.dist, false)
    showObj(t.hpBg, false)
    showObj(t.hpBar, false)
    showObj(t.armorBg, false)
    showObj(t.armorBar, false)
    showObj(t.hpText, false)
    showObj(t.armorText, false)
    showObj(t.bagText, false)
    showObj(t.tracer, false)
    showObj(t.iconBg, false)
    showObj(t.icon, false)
    showObj(t.headDot, false)
    showObj(t.arrow, false)
    showObj(t.arrowLine, false)
    showObj(t.arrowText, false)
    for _, c in pairs(t.corners) do showObj(c, false) end
    for _, line in pairs(t.skeleton or {}) do showObj(line, false) end
end

local function newVehicleEsp()
    return {
        box = newObj("Square"),
        name = newObj("Text"),
        dist = newObj("Text"),
        corner = {
            newObj("Line"), newObj("Line"), newObj("Line"), newObj("Line"),
            newObj("Line"), newObj("Line"), newObj("Line"), newObj("Line"),
        },
    }
end

local function hideVehicleEsp(t)
    if not t then return end
    showObj(t.box, false)
    showObj(t.name, false)
    showObj(t.dist, false)
    for _, c in pairs(t.corner or {}) do showObj(c, false) end
end

local function destroyVehicleEsp(t)
    if not t then return end
    removeObj(t.box)
    removeObj(t.name)
    removeObj(t.dist)
    for _, c in pairs(t.corner or {}) do removeObj(c) end
end
-- ============================================================
-- WORLD SCAN (ALL WORKSPACE PROMPTS + VEHICLE SEATS)
-- ============================================================
local function worldAddPrompt(prompt)
    if not prompt then return end
    S.promptSet = S.promptSet or {}
    S.prompts = S.prompts or {}
    if not S.promptSet[prompt] then
        S.promptSet[prompt] = true
        table.insert(S.prompts, prompt)
    end
end

local function worldRemovePrompt(prompt)
    if not prompt then return end
    if S.promptSet then S.promptSet[prompt] = nil end
    local list = S.prompts
    if list then
        local idx = table.find(list, prompt)
        if idx then table.remove(list, idx) end
    end
end

local function worldAddSeat(seat)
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

local function worldRemoveSeat(seat)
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

local function refreshWorldScan()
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
            worldAddSeat(d)
        elseif d:IsA("ProximityPrompt") then
            worldAddPrompt(d)
        end
    end
    S.lastScan = tick()
    S.lastScanCount = count
end
S.refreshWorldScan = refreshWorldScan

function S.worldDescendantAdded(d)
    if not d then return end
    local okP, isP = pcall(function() return d:IsA("ProximityPrompt") end)
    if okP and isP then
        worldAddPrompt(d)
        return
    end
    local okS, isS = pcall(function() return d:IsA("VehicleSeat") end)
    if okS and isS then
        worldAddSeat(d)
    end
end

function S.worldDescendantRemoving(d)
    if not d then return end
    local okP, isP = pcall(function() return d:IsA("ProximityPrompt") end)
    if okP and isP then
        worldRemovePrompt(d)
        return
    end
    local okS, isS = pcall(function() return d:IsA("VehicleSeat") end)
    if okS and isS then
        worldRemoveSeat(d)
    end
end

-- ============================================================
-- ROB RUNNER ADAPTER (STORE / WEAPONS / STATS / REMOTES)
-- ============================================================
local fireproximityprompt = (ENV and ENV.fireproximityprompt) or fireproximityprompt

local function rrFindChildPath(root, names)
    local node = root
    for _, name in ipairs(names) do
        if not node then return nil end
        local ok, child = pcall(function() return node:FindFirstChild(name) end)
        node = ok and child or nil
    end
    return node
end

local function rrStore()
    if S.rrStore then return S.rrStore end
    local now = tick()
    if S.rrStoreRetry and now < S.rrStoreRetry then return nil end
    S.rrStoreRetry = now + 2
    local node = rrFindChildPath(LP, { "PlayerScripts", "Client", "Store" })
    if not node then return nil end
    local ok, store = pcall(require, node)
    if ok and type(store) == "table" and type(store.Get) == "function" then
        S.rrStore = store
        return store
    end
    return nil
end

local function rrWeapons()
    if S.rrWeapons then return S.rrWeapons end
    local now = tick()
    if S.rrWeaponsRetry and now < S.rrWeaponsRetry then return nil end
    S.rrWeaponsRetry = now + 2
    local node = rrFindChildPath(ReplicatedStorage, { "Shared", "Config", "Weapons" })
    if not node then return nil end
    local ok, mod = pcall(require, node)
    if ok and type(mod) == "table" and type(mod.Get) == "function" then
        S.rrWeapons = mod
        return mod
    end
    return nil
end

local function rrWeaponStats()
    if S.rrWeaponStats then return S.rrWeaponStats end
    local now = tick()
    if S.rrWeaponStatsRetry and now < S.rrWeaponStatsRetry then return nil end
    S.rrWeaponStatsRetry = now + 2
    local node = rrFindChildPath(ReplicatedStorage, { "Shared", "Combat", "WeaponStats" })
    if not node then return nil end
    local ok, mod = pcall(require, node)
    if ok and type(mod) == "table" and type(mod.Compute) == "function" then
        S.rrWeaponStats = mod
        return mod
    end
    return nil
end

local function rrRemote(name)
    if S.rrRemotes and S.rrRemotes[name] then return S.rrRemotes[name] end
    S.rrRemoteCache = S.rrRemoteCache or {}
    local cached = S.rrRemoteCache[name]
    if cached and cached.Parent then return cached end
    local remotes = rrFindChildPath(ReplicatedStorage, { "Remotes" })
    if not remotes then return nil end
    local ok, remote = pcall(function() return remotes:FindFirstChild(name) end)
    if ok and remote then
        S.rrRemoteCache[name] = remote
        return remote
    end
    return nil
end

local function rrWeaponsGet(id)
    if id == nil then return nil end
    local weapons = rrWeapons()
    if not weapons then return nil end
    local ok, def = pcall(weapons.Get, tostring(id))
    if ok and type(def) == "table" then return def end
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

local function weaponInfoFromId(id)
    if id == nil or id == "" then return nil end
    local def = rrWeaponsGet(id)
    local name, cls, dmg, pellets
    if def then
        name = tostring(def.Name or def.Id or id)
        cls = tostring(def.Class or "Weapon")
        dmg = tonumber(def.Damage) or 25
        pellets = tonumber(def.Pellets) or 1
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

local function getPlayerWeaponInfo(plr)
    local char = plr and plr.Character
    if not char then return nil end
    local id = nil
    local okAttr, attr = pcall(function() return char:GetAttribute("Weapon") end)
    if okAttr and type(attr) == "string" and attr ~= "" then id = attr end
    if not id then
        local okA, attrs = pcall(function() return plr:GetAttributes() end)
        if okA and type(attrs) == "table" then
            for k, v in pairs(attrs) do
                local lk = lower(tostring(k))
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
                local lk = lower(tostring(k))
                if type(v) == "string" and v ~= "" and (lk == "weapon" or lk == "gun" or lk == "weaponid") then
                    id = v
                    break
                end
            end
        end
    end
    if not id then return nil end
    return weaponInfoFromId(id)
end

local function shotsFor(health, info, armor)
    local dmg = (info and info.damage) or 25
    if dmg <= 0 then dmg = 25 end
    local total = (tonumber(health) or 100) + math.max(tonumber(armor) or 0, 0)
    return math.max(1, math.ceil(total / dmg))
end

local function getAimPoint(char)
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
    if dt < 0.008 then return end
    local delta = basePos - st.lastPos
    local speed = delta.Magnitude / dt
    if speed > 250 then
        -- teleport or respawn jump: reset history instead of learning it
        st.vel = rrZeroVec()
        st.samples = 0
    else
        local raw = delta / dt
        if (st.samples or 0) < 1 then
            st.vel = raw
        else
            st.vel = st.vel:Lerp(raw, 0.45)
        end
        st.samples = math.min((st.samples or 0) + 1, 60)
    end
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
        return clamp(ping * 0.5, 0, 0.12)
    end
    return 0
end

function S.resolveAimPosition(char, part, basePos)
    if not (C.resolver and part and basePos) then return basePos end
    local now = os.clock()
    if now - (S.resolverPruneAt or 0) > 5 then
        S.resolverPruneAt = now
        for p in pairs(S.resolverState) do
            if not p.Parent then S.resolverState[p] = nil end
        end
    end
    local st = S.resolverState[part]
    if not st then
        st = { lastPos = basePos, lastT = now, vel = rrZeroVec(), samples = 0 }
        S.resolverState[part] = st
    end
    rrSampleTargetVelocity(st, basePos, now)
    local vel = rrComputeResolverVelocity(char, part, st)
    local maxSpeed = 120
    local mag = vel.Magnitude
    if mag > maxSpeed then vel = vel.Unit * maxSpeed end
    local lead = clamp(tonumber(C.resolverPrediction) or 0.12, 0, 0.35) + rrPingLeadSeconds()
    lead = clamp(lead, 0, 0.45)
    local offset = vel * lead
    if offset.Magnitude < 0.05 then return basePos end
    return basePos + offset
end
S.rrIsVec = rrIsVec
end

local function rrEquipped()
    local store = rrStore()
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
    local def = rrWeaponsGet(pocket.Id)
    if not def then return nil end
    local stats = nil
    local statsMod = rrWeaponStats()
    if statsMod then
        local okS, s = pcall(statsMod.Compute, pocket.Id, pocket.Attachments or {}, pocket.Level or 0)
        if okS and type(s) == "table" then stats = s end
    end
    return pocket, slot, def, stats
end

local function rrIsReloading(store, now)
    if not store then return false end
    local ok, reloading = pcall(store.Get, "Reloading")
    if ok and type(reloading) == "table" then
        local untilT = tonumber(reloading.Until) or 0
        if untilT > now then return true end
    end
    return false
end

local function rrOriginFor(char)
    local head = char and char:FindFirstChild("Head")
    if not head then return nil end
    return head.Position + Vector3.new(0, -0.1, 0)
end

local function rrRaycastParams()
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

local function rrBuildHits(origin, def, stats, targetChar, aimPos, wallbang, aimPart)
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
    local targetPart = nil
    if targetChar then
        if aimPart and aimPart.Parent then targetPart = aimPart end
        if not targetPart then
            targetPart = getAimPoint(targetChar) or targetChar:FindFirstChild("Head") or targetChar:FindFirstChild("HumanoidRootPart")
        end
    end
    local params = rrRaycastParams()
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
        local aimedAtTarget = false
        if targetChar and targetPart then
            if hitInst then
                local okDesc, desc = pcall(function() return hitInst:IsDescendantOf(targetChar) end)
                aimedAtTarget = (hitInst == targetChar) or (okDesc == true and desc == true) or hitInst == targetPart
            end
            if wallbang and not aimedAtTarget then
                hitInst = targetPart
                hitPos = aimPos
            end
        end
        hits[i] = { Direction = dir, Position = hitPos, Hit = hitInst }
    end
    return hits
end

-- Equip another loaded weapon instead of waiting out the server reload timer.
-- Only fires the game's own Equip remote; the server stays authoritative.
local function rrSwitchOnEmpty(pocket, slot)
    if not C.autoSwitch then return false end
    local store = rrStore()
    if not store then return false end
    local inv = nil
    local okInv, invRes = pcall(store.Get, "Inventory")
    if okInv then inv = invRes end
    if not (type(inv) == "table" and type(inv.Pockets) == "table") then return false end
    local bestSlot, bestMag = nil, 0
    for k, p in pairs(inv.Pockets) do
        if tostring(k) ~= tostring(slot) and type(p) == "table" and p.Kind == "Weapon" then
            local def = rrWeaponsGet(p.Id)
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
    local equipRemote = rrRemote("Equip")
    if not equipRemote then return false end
    local okEq = pcall(function() equipRemote:FireServer(bestSlot) end)
    if not okEq then return false end
    S.rrSwitchBusyUntil = now + 0.45
    S.lastAutoSwitch = now
    return true
end
S.rrSwitchOnEmpty = rrSwitchOnEmpty

local function rrRequestReload()
    local store = rrStore()
    if not store then return false end
    local pocket, slot, def, stats = rrEquipped()
    if not (pocket and slot and def) or def.Melee then return false end
    local now = os.clock()
    -- Auto reload only when the magazine is completely empty (0 rounds).
    if (tonumber(pocket.Mag) or 0) > 0 then return false end
    -- Empty mag: swap to another loaded weapon first when Auto Switch is on.
    if rrSwitchOnEmpty(pocket, slot) then return true end
    if (tonumber(pocket.Reserve) or 0) <= 0 then return false end
    if rrIsReloading(store, now) then return false end
    if now < (S.rrReloadBusyUntil or 0) then return false end
    local reloadRemote = rrRemote("Reload")
    if not reloadRemote then return false end
    local ok = pcall(function() reloadRemote:FireServer(slot) end)
    if not ok then return false end
    local reloadTime = (stats and tonumber(stats.ReloadTime)) or tonumber(def.ReloadTime) or 2
    S.rrReloadBusyUntil = now + math.max(reloadTime, 0.5)
    S.lastReloadRequest = now
    return true
end

local function rrFireAt(targetChar, aimPos, opts)
    opts = opts or {}
    local store = rrStore()
    local pocket, slot, def, stats = rrEquipped()
    if not (store and pocket and slot and def) then return false, "no_weapon" end
    if def.Melee then return false, "melee" end
    local now = os.clock()
    local interval = (stats and tonumber(stats.FireInterval)) or (60 / math.max(tonumber(def.RPM) or 600, 1))
    interval = math.max(tonumber(interval) or 0.1, 0.045)
    if C.rapidFire or opts.rapid then interval = 0.03 end
    if now - (S.rrLastFire or -1e9) < interval then return false, "rate" end
    if rrIsReloading(store, now) then return false, "reloading" end
    local mag = tonumber(pocket.Mag) or 0
    if mag <= 0 then
        if C.autoReload then rrRequestReload() end
        return false, "empty"
    end
    if not (targetChar and aimPos) then return false, "no_target" end
    local targetPlr = Players:GetPlayerFromCharacter(targetChar)
    if targetPlr and S.isBlacklisted(targetPlr) then return false, "blacklisted" end
    local char = LP.Character
    local origin = rrOriginFor(char)
    if not origin then return false, "no_origin" end
    local fireRemote = rrRemote("Fire")
    if not fireRemote then return false, "no_remote" end
    local wallbang = opts.wallbang
    if wallbang == nil then wallbang = C.wallbang end
    local hits = rrBuildHits(origin, def, stats, targetChar, aimPos, wallbang, opts.aimPart)
    -- A blacklisted player is never damaged by any shot this hub sends.
    S.stripBlacklistedHits(origin, hits)
    -- S.rrOwnFire tells the silent-aim namecall hook this shot is already aimed;
    -- native controller shots leave it false so the hook can redirect them.
    S.rrOwnFire = true
    local okFire = pcall(function()
        fireRemote:FireServer(slot, origin, hits, { Sliding = false, Airborne = false })
    end)
    S.rrOwnFire = false
    if not okFire then return false, "fire_error" end
    S.rrLastFire = now
    -- mirror the native controller's local prediction; server pushes authoritative ammo
    pcall(function() pocket.Mag = math.max(0, mag - 1) end)
    if (tonumber(pocket.Mag) or 0) <= 0 and C.autoReload then
        rrRequestReload()
    end
    return true, "fired"
end

local function autoReloadStep()
    if not C.autoReload then return end
    local now = os.clock()
    if now - (S.lastAutoReloadTick or 0) < 0.12 then return end
    S.lastAutoReloadTick = now
    if now < (S.rrReloadBusyUntil or 0) then return end
    rrRequestReload()
end

S.rrFireAt = rrFireAt
S.rrRequestReload = rrRequestReload
S.autoReloadStep = autoReloadStep
S.getPlayerWeaponInfo = getPlayerWeaponInfo
S.shotsFor = shotsFor
S.weaponInfoFromId = weaponInfoFromId

-- ============================================================
-- RAYCASTS, VEHICLE HELPERS
-- ============================================================
local function rayParams(ignore)
    local p = RaycastParams.new()
    p.FilterType = Enum.RaycastFilterType.Exclude
    p.FilterDescendantsInstances = ignore or {}
    p.IgnoreWater = false
    return p
end

local function groundHit(pos, ignore, up, down)
    local params = rayParams(ignore)
    return Workspace:Raycast(pos + Vector3.new(0, up or 30, 0), Vector3.new(0, -(down or 90), 0), params)
end

local function hasLineOfSight(fromPos, toPos, ignore)
    local params = rayParams(ignore)
    local dir = toPos - fromPos
    if dir.Magnitude < 0.1 then return true end
    local hit = Workspace:Raycast(fromPos, dir, params)
    return hit == nil
end

local function vehicleFromSeat(seat)
    if not (seat and seat:IsA("BasePart")) then return nil end
    local model = seat:FindFirstAncestorOfClass("Model")
    if model then return model end
    if seat.Parent and seat.Parent:IsA("Model") then return seat.Parent end
    return nil
end

local function getSeatedVehicle()
    local char, hum = getChar()
    if not (char and hum) then return nil end
    local seat = hum.SeatPart
    if not (seat and seat:IsA("BasePart")) then return nil end
    if not (seat:IsA("VehicleSeat") or seat:IsA("Seat")) then return nil end
    local vehicle = vehicleFromSeat(seat)
    if not vehicle then return nil end
    return vehicle, seat, char, hum
end

-- ============================================================
-- TARGET SELECTION / AIMBOT / TRIGGER BOT
-- ============================================================
local function attrIsGreenZone(obj)
    if not obj then return false end
    local ok, z = pcall(function() return obj:GetAttribute("Zone") end)
    if ok and z == "Green" then return true end
    local okF, zf = pcall(function() return obj.Zone end)
    return okF and zf == "Green"
end

-- Safezone guard is always on and has no toggle: anyone in a Green zone is
-- never returned by validTarget, so aimbot, trigger bot, auto kill and ESP
-- all leave safezoned players alone.
local function isSafezonePlayer(plr, char)
    if attrIsGreenZone(plr) then return true end
    if char == nil then
        local okC, c = pcall(function() return plr and plr.Character end)
        if okC and c then char = c end
    end
    return attrIsGreenZone(char)
end
S.isSafezonePlayer = isSafezonePlayer

local function validTarget(plr, ignoreSafezone)
    if plr == LP then return false end
    local char = plr.Character
    if not char then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")
    local head = char:FindFirstChild("Head")
    if not (hum and root and head and hum.Health > 0) then return false end
    if not ignoreSafezone and isSafezonePlayer(plr, char) then return false end
    if C.teamCheck and plr.Team and LP.Team and plr.Team == LP.Team then return false end
    return true, char, hum, root, head
end

local function skipCivilian(plr)
    return C.ignoreCivilians and getPlayerRole(plr) == "Civilian"
end
S.skipCivilian = skipCivilian

-- One gun gate for aimbot, trigger bot, auto kill and the silent hook: no
-- weapon in hand means no targeting and no fire requests.
local function rrGunReady()
    local pocket, slot, def, stats = rrEquipped()
    if pocket and slot and def and not def.Melee then
        return true, pocket, slot, def, stats
    end
    return false, nil, nil, nil, nil
end
S.rrGunReady = rrGunReady

-- ============================================================
-- FIRE REMOTE HOOK: SILENT AIM REDIRECT + NO SPREAD
-- ============================================================
-- ROB RUNNER's projectile-free weapon controller fires by calling
-- Remotes.Fire:FireServer(slot, origin, hits, state). The hook intercepts that
-- native call (never our own rrFireAt call) and either points the hits at the
-- Silent aim target or rebuilds them along the exact view-center ray with zero
-- random spread, which is what makes unscoped noscopes land on the crosshair.
local function rrViewAimRay()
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

local function rrNoSpreadHits(origin, def, stats)
    local camOrigin, camDir = rrViewAimRay()
    if not (camOrigin and camDir) or not origin then return nil end
    local range = (stats and tonumber(stats.Range)) or tonumber(def.Range) or 300
    local pellets = tonumber(def.Pellets) or 1
    if stats and type(stats.Weapon) == "table" and stats.Weapon.Pellets then
        pellets = tonumber(stats.Weapon.Pellets) or pellets
    end
    pellets = math.floor(pellets)
    if pellets < 1 then pellets = 1 end
    local params = rrRaycastParams()
    local char, hum = getChar()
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
        local store = rrStore()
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
S.rrNoSpreadHits = rrNoSpreadHits

local function rrSilentTargetNow()
    if not (C.aimbot and (C.aimbotMode or "Camera") == "Silent") then return nil end
    local target = S.silentAimTarget
    if not target or not target.plr then return nil end
    local plr = target.plr
    local ok, tchar, thum, troot, thead = validTarget(plr)
    if not ok or not tchar then return nil end
    if skipCivilian(plr) or S.isBlacklisted(plr) then return nil end
    local part = getAimPoint(tchar) or thead or tchar:FindFirstChild("Head")
    if not (part and part.Parent) then return nil end
    local aimPos = S.resolveAimPosition(tchar, part, part.Position)
    return { plr = plr, char = tchar, hum = thum, root = troot, head = thead, part = part, pos = aimPos }
end
S.rrSilentTargetNow = rrSilentTargetNow

local function rrRewriteFireArgs(args, argc)
    if argc < 3 or args[2] == nil then return nil end
    local origin = args[2]
    local pocket, slot, def, stats = rrEquipped()
    if not (pocket and slot and def and not def.Melee) then return nil end
    local target = rrSilentTargetNow()
    if target then
        local part = target.part
        args[3] = rrBuildHits(origin, def, stats, target.char, target.pos or part.Position, C.wallbang, part)
        S.lastAimFire = tick()
        S.lastAimTarget = target.plr
        S.lastShotMode = "silent"
        return "silent"
    end
    if C.nospread then
        local hits = rrNoSpreadHits(origin, def, stats)
        if hits then
            args[3] = hits
            S.lastShotMode = "nospread"
            return "nospread"
        end
    end
    return nil
end
S.rrRewriteFireArgs = rrRewriteFireArgs

local function installFireHook()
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
        local fireRemote = rrRemote("Fire")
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
            local mode = rrRewriteFireArgs(args, argc)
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
S.installFireHook = installFireHook

local function uninstallFireHook()
    if not S.fireHookInstalled then return end
    S.fireHookInstalled = false
    if S.origNamecall and type(hookmetamethod) == "function" then
        pcall(hookmetamethod, game, "__namecall", S.origNamecall)
    end
    S.namecallHook = nil
    S.origNamecall = nil
end
S.uninstallFireHook = uninstallFireHook

local function nearestTarget(maxDist)
    local char, hum, root = getChar()
    if not root then return nil end
    local best, bestD = nil, maxDist or 100000
    for _, plr in ipairs(Players:GetPlayers()) do
        local ok, tchar, thum, troot, thead = validTarget(plr)
        if ok and not skipCivilian(plr) and not S.isBlacklisted(plr) then
            local d = (troot.Position - root.Position).Magnitude
            if d <= bestD then
                best = { plr = plr, char = tchar, hum = thum, root = troot, head = thead, dist = d }
                bestD = d
            end
        end
    end
    return best
end

local function getAimbotTarget()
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
        local ok, tchar, thum, troot, thead = validTarget(plr)
        if ok and not skipCivilian(plr) and not S.isBlacklisted(plr) then
            local part = getAimPoint(tchar) or thead
            local basePos = part.Position
            local aimPos = S.resolveAimPosition(tchar, part, basePos)
            local dir = aimPos - camPos
            local hiddenByWall = false
            if C.visibleOnly then
                hiddenByWall = not hasLineOfSight(camPos, basePos, { LP.Character, tchar })
            end
            if dir.Magnitude > 0.1 and dir.Magnitude <= 900 and not hiddenByWall then
                local ang = math.deg(math.acos(clamp(look:Dot(dir.Unit), -1, 1)))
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

local function getTriggerTarget()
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
            local okRay, rh = pcall(function() return Workspace:Raycast(origin, dir * 500, rrRaycastParams()) end)
            if okRay and rh and rh.Instance then
                local okModel, model = pcall(function() return rh.Instance:FindFirstAncestorOfClass("Model") end)
                if okModel and model then plr = Players:GetPlayerFromCharacter(model) end
            end
        end
    end
    if not plr or plr == LP then return nil end
    local ok, tchar, thum, troot, thead = validTarget(plr)
    if not ok then return nil end
    if skipCivilian(plr) or S.isBlacklisted(plr) then return nil end
    local part = getAimPoint(tchar) or thead
    local basePos = part.Position
    local aimPos = S.resolveAimPosition(tchar, part, basePos)
    if C.visibleOnly then
        local cam = Workspace.CurrentCamera or Cam
        local from = (cam and cam.CFrame.Position) or (troot.Position + Vector3.new(0, 2, 0))
        if not hasLineOfSight(from, basePos, { LP.Character, tchar }) then return nil end
    end
    return { plr = plr, char = tchar, hum = thum, root = troot, head = thead, part = part, pos = aimPos }
end

local function aimCameraAt(cam, pos, smooth, dt)
    if not (cam and pos) then return false end
    local cur = cam.CFrame
    local want = CFrame.lookAt(cur.Position, pos)
    local alpha = clamp(tonumber(smooth) or 1, 0.02, 1)
    if alpha >= 0.999 then
        cam.CFrame = want
    else
        local frameAlpha = 1 - (1 - alpha) ^ math.max((tonumber(dt) or 0.016) * 60, 0.2)
        cam.CFrame = cur:Lerp(want, clamp(frameAlpha, 0, 1))
    end
    return true
end

-- Runs after the game camera update (Camera priority + 1) so Camera/Ragebot
-- aiming is not overwritten by Roblox camera scripts.
local function applyAimCamera(dt)
    if not C.aimbot then return end
    local mode = C.aimbotMode or "Camera"
    if mode ~= "Camera" and mode ~= "Ragebot" then return end
    if not rrGunReady() then
        S.aimTarget = nil
        return
    end
    local target = S.aimTarget
    if not target or not target.char or not target.char.Parent then return end
    if target.plr and (isSafezonePlayer(target.plr, target.char) or skipCivilian(target.plr) or S.isBlacklisted(target.plr)) then
        S.aimTarget = nil
        return
    end
    local cam = Workspace.CurrentCamera or Cam
    if not cam then return end
    local part = getAimPoint(target.char) or target.head
    if not part then return end
    target.pos = S.resolveAimPosition(target.char, part, part.Position)
    local smooth = mode == "Ragebot" and 1 or C.aimbotSmooth
    pcall(aimCameraAt, cam, target.pos, smooth, dt or 0.016)
end
S.applyAimCamera = applyAimCamera

local function runAimbot(dt)
    if not (C.aimbot or C.triggerBot) then
        S.aimTarget = nil
        S.silentAimTarget = nil
        return
    end
    -- no gun in hand => no aimbot, no camera snap, no fire request
    if not rrGunReady() then
        S.aimTarget = nil
        S.silentAimTarget = nil
        return
    end
    local char, hum, root = getChar()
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
    if akTarget and akTarget.plr and (isSafezonePlayer(akTarget.plr, akTarget.char) or skipCivilian(akTarget.plr) or S.isBlacklisted(akTarget.plr)) then
        akTarget = nil
    end
    if akTarget then
        local akPart = (akTarget.part and akTarget.part.Parent) and akTarget.part
            or getAimPoint(akTarget.char) or akTarget.head
        local akBase = akPart and akPart.Position or akTarget.pos
        local aimPos = akPart and S.resolveAimPosition(akTarget.char, akPart, akBase) or akBase
        akTarget.part = akPart
        akTarget.pos = aimPos
        if C.aimbot and (mode == "Ragebot" or mode == "Camera") then
            S.aimTarget = akTarget
            if mode == "Ragebot" then
                pcall(aimCameraAt, cam, aimPos, 1, dt)
            else
                pcall(aimCameraAt, cam, aimPos, C.aimbotSmooth, dt)
            end
        end
        S.silentAimTarget = (C.aimbot and mode == "Silent") and akTarget or nil
        return
    end

    local target = nil
    if C.aimbot then target = getAimbotTarget() end
    local triggerTarget = nil
    if C.triggerBot then triggerTarget = getTriggerTarget() end
    local fireTarget = target
    if triggerTarget and (not fireTarget or triggerTarget.plr == fireTarget.plr) then
        fireTarget = triggerTarget
    end
    if not fireTarget then
        S.aimTarget = nil
        S.silentAimTarget = nil
        return
    end
    if fireTarget.plr and (S.isBlacklisted(fireTarget.plr) or skipCivilian(fireTarget.plr)) then
        S.aimTarget = nil
        S.silentAimTarget = nil
        return
    end
    local firePart = (fireTarget.part and fireTarget.part.Parent) and fireTarget.part
        or getAimPoint(fireTarget.char) or fireTarget.head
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
            pcall(aimCameraAt, cam, aimPos, 1, dt)
        else
            pcall(aimCameraAt, cam, aimPos, C.aimbotSmooth, dt)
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
        local fired, reason = rrFireAt(fireTarget.char, aimPos, { wallbang = C.wallbang })
        if fired then
            S.lastAimFire = tick()
            S.lastAimTarget = fireTarget.plr
        elseif reason == "empty" and C.autoReload then
            rrRequestReload()
        end
    end
end

-- ============================================================
-- LOOT AND AUTO KILL
-- ============================================================
local AK = { target = nil }
S.AK = AK

local function firePrompt(prompt)
    if not (prompt and prompt.Parent) then return false end
    local fpp = fireproximityprompt or (ENV and ENV.fireproximityprompt)
    if fpp then
        local okCall, res = pcall(fpp, prompt)
        if okCall and res ~= false then return true end
    end
    -- fallback: hold the prompt for its own HoldDuration, then release it
    local now = tick()
    S.promptHolds = S.promptHolds or {}
    local pending = S.promptHolds[prompt]
    if pending and now < pending.untilT then return false end
    local hold = tonumber(prompt.HoldDuration) or 0
    if hold < 0.05 then hold = 0.05 end
    local okBegin = pcall(function()
        if prompt.InputHoldBegin then prompt:InputHoldBegin() end
    end)
    if not okBegin then return false end
    local token = {}
    S.promptHolds[prompt] = { untilT = now + hold + 0.05, token = token }
    local function release()
        local cur = S.promptHolds and S.promptHolds[prompt]
        if cur and cur.token == token then
            S.promptHolds[prompt] = nil
            pcall(function()
                if prompt and prompt.Parent and prompt.InputHoldEnd then prompt:InputHoldEnd() end
            end)
        end
    end
    if task and task.delay then
        task.delay(hold, release)
    else
        release()
    end
    return true
end

local LOOT_PROMPT_COOLDOWN = 1.0
local LOOT_SAFE_RANGE = 12
local LOOT_MAX_PER_STEP = 2
S.lootNext = S.lootNext or setmetatable({}, { __mode = "k" })
S.LOOT_SAFE_RANGE = LOOT_SAFE_RANGE

local function collectPromptsAround(point, radius, respectFilter)
    if not point then return 0 end
    local count = 0
    local prompts = S.prompts or {}
    local now = tick()
    local reach = clamp(tonumber(radius) or 0, 0, LOOT_SAFE_RANGE)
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
                if promptIsLoot(prompt, parent) and not (respectFilter and isFilteredLoot(label)) then
                    if now >= (S.lootNext[prompt] or 0) then
                        S.lootNext[prompt] = now + LOOT_PROMPT_COOLDOWN
                        if firePrompt(prompt) then count = count + 1 end
                    end
                end
            end
        end
    end
    return count
end

local function autoLootStep(now)
    if not C.autoLoot then return end
    if now - (S.lastAutoLoot or 0) < 0.35 then return end
    S.lastAutoLoot = now
    local char, hum, root = getChar()
    if not root then return end
    if #(S.prompts or {}) == 0 then return end
    collectPromptsAround(root.Position, tonumber(C.lootRange) or LOOT_SAFE_RANGE, true)
end

-- ============================================================
-- AUTO SELL (FENCE)
-- ============================================================
local AUTOSELL_RANGE = 18
local AUTOSELL_INTERVAL = 1.2
local AUTOSELL_FAIL_INTERVAL = 3.0
local FENCE_SCAN_INTERVAL = 2.0
S.fencePoints = S.fencePoints or {}
S.fenceScanAt = 0

local function isVector3Like(v)
    if type(v) ~= "table" and type(v) ~= "userdata" then return false end
    local okX, x = pcall(function() return v.X end)
    local okY, y = pcall(function() return v.Y end)
    local okZ, z = pcall(function() return v.Z end)
    return okX and okY and okZ and type(x) == "number" and type(y) == "number" and type(z) == "number"
end

local function collectFencePoints()
    local points = {}
    local function add(p)
        if not isVector3Like(p) then return end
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
                local okP, p = pcall(function()
                    if obj:IsA("BasePart") then return obj.Position end
                    local rootPart = obj:FindFirstChild("HumanoidRootPart")
                    if rootPart and rootPart:IsA("BasePart") then return rootPart.Position end
                    return nil
                end)
                if okP then add(p) end
            end
        end
    end
    -- a streamed-in Fence panel prompt marks the NPC position too
    for _, prompt in ipairs(S.prompts or {}) do
        local okP, p = pcall(function()
            if prompt:GetAttribute("Kind") == "Panel" and prompt:GetAttribute("Panel") == "Fence" then
                local parent = prompt.Parent
                if parent and parent:IsA("BasePart") then return parent.Position end
            end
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
                if c.Name == "Fence" then
                    local rootPart = c:FindFirstChild("HumanoidRootPart", true)
                    if rootPart and rootPart:IsA("BasePart") then add(rootPart.Position) end
                    local okPivot, pivot = pcall(function() return c:GetPivot() end)
                    if okPivot and pivot then add(pivot.Position) end
                end
            end
        end
    end
    return points
end

local function getFencePoints(now)
    now = now or tick()
    if not S.fencePoints or #S.fencePoints == 0 or now - (S.fenceScanAt or 0) >= FENCE_SCAN_INTERVAL then
        S.fencePoints = collectFencePoints()
        S.fenceScanAt = now
    end
    return S.fencePoints
end
S.getFencePoints = getFencePoints

local function nearestFenceDistance(pos, now)
    local best, bestD = nil, nil
    for _, p in ipairs(getFencePoints(now)) do
        local okD, d = pcall(function() return (p - pos).Magnitude end)
        if okD and d and (not bestD or d < bestD) then
            best, bestD = p, d
        end
    end
    return bestD, best
end

local function storeBagCount(store)
    if not store then return 0 end
    local ok, bag = pcall(store.Get, "Bag")
    if not ok then return 0 end
    if type(bag) == "number" then return bag end
    if type(bag) == "table" then
        local n = 0
        for _ in pairs(bag) do n = n + 1 end
        return n
    end
    return 0
end

local function autoSellStep(now)
    if not C.autoSell then return end
    now = now or tick()
    if now < (S.autoSellNextAt or 0) then return end
    local char, hum, root = getChar()
    if not (char and hum and root) or hum.Health <= 0 then return end
    local dist = nearestFenceDistance(root.Position, now)
    if not dist or dist > AUTOSELL_RANGE then return end
    local store = rrStore()
    if storeBagCount(store) <= 0 then return end
    local minSell = tonumber(C.autoSellMin) or 0
    if minSell > 0 then
        local okBag, bagVal = pcall(function() return S.getPlayerBagValue(LP) end)
        if okBag and (tonumber(bagVal) or 0) < minSell then return end
    end
    local action = rrRemote("Action")
    if not action then return end
    S.autoSellNextAt = now + AUTOSELL_FAIL_INTERVAL
    local ok, res = pcall(function() return action:InvokeServer("Fence.Sell") end)
    local okInfo, info = pcall(function() return action:InvokeServer("Fence.Info") end)
    if okInfo and type(info) == "table" then S.fenceInfo = info end
    if not ok then
        S.autoSellLast = { ok = false, err = tostring(res), at = now }
        return
    end
    if type(res) == "table" and res.ok then
        S.autoSellNextAt = now + AUTOSELL_INTERVAL
        S.autoSellLast = { ok = true, earned = tonumber(res.earned) or 0, table = res.table and true or false, at = now }
        local earned = tostring(S.autoSellLast.earned)
        if res.table then
            toast("auto sell: +$" .. earned .. " (cash on the fence table)")
        else
            toast("auto sell: +$" .. earned)
        end
    else
        local err = type(res) == "table" and res.err or nil
        S.autoSellLast = { ok = false, err = err or "failed", at = now }
    end
end
S.autoSellStep = autoSellStep

-- Auto Kill target selection is built to win aimbot duels: it ignores the
-- camera FOV and visibleOnly, always aims at the head, and scores threats by
-- distance + remaining health + whether the target is already looking at us.
-- C.targetPriority swaps the score for Nearest / Lowest HP / Highest Bag /
-- Shooter / Locked while keeping the priority-lock override and hysteresis.
local function getAutoKillTarget()
    local range = tonumber(C.autoKillRange) or 180
    local _, _, lroot = getChar()
    if not lroot then return nil end
    local lpos = lroot.Position
    local priority = S.priorityTarget
    local list = {}
    if priority then table.insert(list, priority) end
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= priority and p ~= LP then table.insert(list, p) end
    end
    local prevPlr = S.AK and S.AK.target or nil
    local prevScore = nil
    local best, bestPlr, bestScore = nil, nil, math.huge
    for _, plr in ipairs(list) do
        local isPriority = plr == priority
        local ok, tchar, thum, troot, thead = validTarget(plr)
        if ok and not S.isBlacklisted(plr) and (isPriority or not skipCivilian(plr)) then
            local delta = troot.Position - lpos
            local d = delta.Magnitude
            if isPriority or d <= range then
                local part = tchar:FindFirstChild("Head") or getAimPoint(tchar) or thead
                local hpPct = clamp((tonumber(thum.Health) or 0) / math.max(tonumber(thum.MaxHealth) or 100, 1), 0, 1)
                local facing = false
                if d > 0.1 and d < 160 then
                    local look = troot.CFrame and troot.CFrame.LookVector
                    if look then
                        local okDot, dot = pcall(function() return look:Dot((-delta).Unit) end)
                        facing = (okDot and dot or 0) > 0.55
                    end
                end
                local mode = C.targetPriority or "Smart"
                local score
                if isPriority then
                    score = -1000
                elseif mode == "Locked" then
                    score = math.huge
                elseif mode == "Nearest" then
                    score = d
                elseif mode == "Lowest HP" then
                    score = hpPct * 1000 + d * 0.01
                elseif mode == "Highest Bag" then
                    local bagVal = 0
                    local okBag, bv = pcall(function() return S.getPlayerBagValue(plr) end)
                    if okBag then bagVal = tonumber(bv) or 0 end
                    score = -bagVal + d * 0.001
                elseif mode == "Shooter" then
                    local isShooter = false
                    if ROLE_PROBE and ROLE_PROBE.isShooter then
                        local okS, sv = pcall(ROLE_PROBE.isShooter, plr, tchar)
                        isShooter = okS and sv == true
                    end
                    score = (isShooter and 0 or 100000) + d + hpPct * 10
                else
                    score = d + hpPct * 10 - (facing and 12 or 0)
                end
                if plr == prevPlr then prevScore = score end
                if score < bestScore then
                    bestScore = score
                    bestPlr = plr
                    best = {
                        plr = plr, char = tchar, hum = thum, root = troot, head = thead,
                        part = part, dist = d, pos = part.Position, score = score,
                    }
                end
            end
        end
    end
    -- small hysteresis keeps a live target instead of flipping every frame
    if best and prevPlr and prevPlr ~= bestPlr and prevScore and prevScore <= bestScore + 8 then
        local ok, tchar, thum, troot, thead = validTarget(prevPlr)
        if ok and not skipCivilian(prevPlr) and not S.isBlacklisted(prevPlr) then
            local d = (troot.Position - lpos).Magnitude
            if d <= range then
                local part = tchar:FindFirstChild("Head") or getAimPoint(tchar) or thead
                return {
                    plr = prevPlr, char = tchar, hum = thum, root = troot, head = thead,
                    part = part, dist = d, pos = part.Position, score = prevScore,
                }
            end
        end
    end
    return best
end

local function autoKillStep(dt)
    if not C.autoKill then
        AK.target = nil
        S.autoKillTarget = nil
        return
    end
    if not rrGunReady() then
        AK.target = nil
        S.autoKillTarget = nil
        return
    end
    local char, hum, root = getChar()
    if not (char and hum and root) or hum.Health <= 0 then
        AK.target = nil
        S.autoKillTarget = nil
        return
    end
    local target = getAutoKillTarget()
    if not target then
        AK.target = nil
        S.autoKillTarget = nil
        return
    end
    if target.plr and S.isBlacklisted(target.plr) then
        AK.target = nil
        S.autoKillTarget = nil
        return
    end
    AK.target = target.plr
    S.autoKillTarget = target
    local aimPart = target.part or target.char:FindFirstChild("Head") or getAimPoint(target.char) or target.head
    local aimBase = aimPart and aimPart.Position or target.pos
    local aimPos = aimPart and S.resolveAimPosition(target.char, aimPart, aimBase) or aimBase
    target.part = aimPart
    target.pos = aimPos
    -- strongest shot the client can send: head, through walls, fastest gate
    local fired, reason = rrFireAt(target.char, aimPos, { wallbang = true, rapid = true, aimPart = aimPart })
    if fired then
        S.lastAimFire = tick()
        S.lastAimTarget = target.plr
    elseif reason == "empty" and C.autoReload then
        rrRequestReload()
    end
end

S.runAimbot = runAimbot
S.autoKillStep = autoKillStep
S.autoLootStep = autoLootStep
S.collectPromptsAround = collectPromptsAround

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

local function setNoclip(enabled)
    local char = getChar()
    if not char then return end
    if enabled then
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("BasePart") then
                if S.noclipOriginal[d] == nil then S.noclipOriginal[d] = d.CanCollide end
                if d.CanCollide then pcall(function() d.CanCollide = false end) end
            end
        end
        S.noclipChar = char
    else
        for part, orig in pairs(S.noclipOriginal) do
            if part and part.Parent then
                pcall(function() part.CanCollide = orig end)
            end
        end
        S.noclipOriginal = setmetatable({}, { __mode = "k" })
        S.noclipChar = nil
    end
end

local function getMoveKeys()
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
    return move, vertical
end

local function movementRuntime(dt)
    local char, hum, root = getChar()
    if char and hum and root then
        -- spinbot: absolute yaw lock works while walking, sprinting and jumping
        if C.spinbot and hum.Health > 0 and not hum.Sit then
            if not S.spinWasOn then
                S.spinWasOn = true
                local lv = root.CFrame.LookVector
                S.spinAngle = math.atan2(-(lv.X or 0), -(lv.Z or -1))
            end
            pcall(function() hum.AutoRotate = false end)
            local speed = clamp(tonumber(C.spinSpeed) or MOVEMENT_SAFE.spinSpeed, 90, MOVEMENT_SAFE.spinSpeed)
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
            local want = clamp(tonumber(C.walkSpeed) or 16, 8, MOVEMENT_SAFE.walkSpeed)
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
            local wantJ = clamp(tonumber(C.jumpPower) or 50, 20, MOVEMENT_SAFE.jumpPower)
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

    -- noclip: keep every character part non-colliding while armed
    if C.noclip then
        setNoclip(true)
        S.noclipActive = true
    elseif S.noclipActive then
        setNoclip(false)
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
        local move, vertical = getMoveKeys()
        local speed = clamp(tonumber(C.flySpeed) or FLY_STEALTH_CAP, 4, FLY_STEALTH_CAP)
        local flat = Vector3.new(move.X, 0, move.Z)
        if flat.Magnitude > 1 then flat = flat.Unit end
        local verticalRate = speed * 0.5
        local drive = flat * speed + Vector3.new(0, (tonumber(vertical) or 0) * verticalRate, 0)
        -- cancel one gravity step so hover holds and the drive stays responsive
        local grav = tonumber(Workspace.Gravity) or 196.2
        local vel = drive + Vector3.new(0, grav * dt, 0)
        if vel.Magnitude > FLY_STEALTH_CAP then
            vel = vel.Unit * FLY_STEALTH_CAP
        end
        root.AssemblyLinearVelocity = vel
        root.AssemblyAngularVelocity = Vector3.zero
    elseif S.flyActive then
        S.flyActive = false
    end
end

local function carFlyRuntime(dt)
    if not C.carFly then
        S.carFlyActive = false
        return
    end
    local vehicle, seat, char, hum = getSeatedVehicle()
    if not (vehicle and seat) then
        S.carFlyActive = false
        return
    end
    if UserInputService:GetFocusedTextBox() then return end
    local anchor = vehicle.PrimaryPart or seat
    if not anchor then return end
    S.carFlyActive = true
    local move, vertical = getMoveKeys()
    if move.Magnitude < 0.01 and vertical == 0 then
        -- no keys: let the car settle with normal physics instead of freezing
        -- or teleporting the model, which movement audits treat as flight.
        return
    end
    local speed = clamp(tonumber(C.carFlySpeed) or MOVEMENT_SAFE.carFlySpeed, 5, MOVEMENT_SAFE.carFlySpeed)
    local vSpeed = clamp(tonumber(C.carFlyVertical) or MOVEMENT_SAFE.carFlyVertical, 2, MOVEMENT_SAFE.carFlyVertical)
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
                local hit = groundHit(nextPos, { vehicle, LP.Character }, 55, 170)
                if hit and isWaterHit(hit) and nextPos.Y < hit.Position.Y + 4 and drive.Y <= 0 then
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

trackConn(UserInputService.JumpRequest:Connect(function()
    if C.spinbot then
        local _, hum = getChar()
        if hum then pcall(function() hum.AutoRotate = false end) end
    end
    if not C.infiniteJump then return end
    local char, hum, root = getChar()
    if root and hum and hum.Health > 0 and not hum.Sit then
        local now = tick()
        if now - (S.lastInfJump or -1e9) < MOVEMENT_SAFE.jumpCooldown then return end
        S.lastInfJump = now
        local vel = root.AssemblyLinearVelocity
        local cap = clamp(tonumber(C.jumpPower) or 50, 50, MOVEMENT_SAFE.jumpPower)
        local y = math.min(math.max(tonumber(vel.Y) or 0, cap), MOVEMENT_SAFE.jumpPower)
        root.AssemblyLinearVelocity = Vector3.new(vel.X, y, vel.Z)
    end
end))

-- ============================================================
-- LIGHTING, FULLBRIGHT
-- ============================================================
local function updateLighting()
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
local function setCornerLines(t, x, y, w, h, seg, color, visible)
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
        hi.FillTransparency = isPriority and 0.35 or 0.5
        hi.OutlineColor = Color3.fromRGB(255, 255, 255)
        hi.OutlineTransparency = 0.08
        hi.DepthMode = C.chamsThroughWalls and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
    end)
end

function S.updateSkeleton(entry, cam, char, color)
    local lines = entry.skeleton
    if not lines then return end
    if not C.skeletonEsp then
        for _, line in ipairs(lines) do showObj(line, false) end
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
            showObj(line, false)
        end
    end
end

local function updatePlayerESP(cam)
    if not cam then return end
    local vp = cam.ViewportSize
    local chamsOn = C.esp and C.playerEsp and C.chams
    if not chamsOn then
        for _, e in pairs(S.chamsPool) do S.hidePlayerChams(e) end
    end
    if not (C.esp and C.playerEsp) then
        for _, t in pairs(S.espPool) do hidePlayerEsp(t) end
        return
    end
    local camPos = cam.CFrame.Position
    local maxDist = tonumber(C.espMaxDist) or 600
    local priority = S.priorityTarget
    local chamsSeen = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        -- ESP still shows safezone players tagged Civilian (hidden only when
        -- Civilian ESP is off); targeting paths keep the always-on guard.
        local ok, tchar, thum, troot, thead = validTarget(plr, true)
        local role = ok and getPlayerRole(plr) or nil
        if ok and role == "Civilian" and not C.civilianEsp then ok = false end
        if not ok then
            local t = S.espPool[plr]
            if t then hidePlayerEsp(t) end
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

            -- chams: world-space Highlight over the whole character, role colored
            if chamsOn and inRange then
                chamsSeen[plr] = true
                S.applyPlayerChams(plr, tchar, roleCol, isPriority)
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
                w = clamp(bh * 0.54, 10, 460)
                h = clamp(bh, 10, 700)
                x = (topSP.X + bottomSP.X) * 0.5 - w * 0.5
                y = math.min(topSP.Y, bottomSP.Y)
                if x + w < -80 or x > vp.X + 80 or y + h < -80 or y > vp.Y + 80 then
                    doShow = false
                end
            end
            local showArrow = inRange and not doShow and C.offscreenEsp
            if not doShow and not showArrow then
                if entry then hidePlayerEsp(entry) end
            else
                if not entry then
                    entry = newPlayerEsp()
                    S.espPool[plr] = entry
                end
                if not doShow then
                    hidePlayerEsp(entry)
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
                        entry.arrowText.Text = tostring(round(dist)) .. "m"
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
                    setCornerLines(entry, x, y, w, h, seg, col, C.cornerBoxes)

                    -- health bar: 5px dark track with a 3px fill inset so low HP stays readable
                    local hpPct = clamp((thum.Health or 0) / math.max(thum.MaxHealth or 100, 1), 0, 1)
                    if entry.hpBg and entry.hpBar then
                        local hpx = x - 9
                        entry.hpBg.Position = Vector2.new(hpx, y)
                        entry.hpBg.Size = Vector2.new(5, h)
                        entry.hpBg.Color = Color3.fromRGB(10, 11, 15)
                        entry.hpBg.Transparency = 0.2
                        entry.hpBg.Visible = C.healthBar and true or false
                        entry.hpBar.Position = Vector2.new(hpx + 1, y + h * (1 - hpPct))
                        entry.hpBar.Size = Vector2.new(3, math.max(h * hpPct, 1))
                        entry.hpBar.Color = Color3.fromRGB(round(255 * (1 - hpPct)), round(220 * hpPct), 55)
                        entry.hpBar.Visible = C.healthBar and true or false
                    end
                    -- armor bar (character Armor attribute, max 50)
                    local armor = S.getPlayerArmor(plr, tchar)
                    local armorPct = clamp(armor / 50, 0, 1)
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
                        entry.dist.Text = tostring(round(dist)) .. "m"
                        entry.dist.Position = Vector2.new(cx, y + h + 2)
                        entry.dist.Color = Color3.fromRGB(225, 228, 238)
                        entry.dist.Visible = C.distEsp and true or false
                    end

                    -- weapon icon + shots to kill (replicated character Weapon attribute)
                    local textY = y + h + 16
                    local info = getPlayerWeaponInfo(plr)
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
                            local shots = shotsFor(thum.Health, info, armor)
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
                            entry.hpText.Text = "HP " .. tostring(round(thum.Health or 0))
                            entry.hpText.Position = Vector2.new(armShow and (cx - 30) or cx, textY)
                            entry.hpText.Color = Color3.fromRGB(140, 235, 140)
                            entry.hpText.Visible = true
                        else
                            entry.hpText.Visible = false
                        end
                    end
                    if entry.armorText then
                        if armShow then
                            entry.armorText.Text = "AR " .. tostring(round(armor))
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
                            entry.bagText.Text = "$" .. formatNumber(bagValue)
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
                                entry.headDot.Radius = clamp(w * 0.10, 2.5, 6)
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
            destroyPlayerEsp(t)
            S.espPool[plr] = nil
        end
    end
end

local function updateVehicleESP(cam)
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
                            entry = newVehicleEsp()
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
                        entry.box.Position = Vector2.new(minX, minY)
                        entry.box.Size = Vector2.new(maxX - minX, maxY - minY)
                        entry.box.Color = col
                        entry.box.Visible = true
                        local seg = math.min(maxX - minX, maxY - minY) * 0.22
                        setCornerLines(
                            { corner = entry.corner }, minX, minY, maxX - minX, maxY - minY,
                            seg, col, true
                        )
                        local label = vehicle:GetAttribute("VehicleName") or vehicle:GetAttribute("Name")
                        if type(label) ~= "string" or label == "" then label = vehicle.Name end
                        if label == "Model" or label == "Vehicle" or label == "" then label = "CAR" end
                        entry.name.Text = string.upper(tostring(label))
                        entry.name.Position = Vector2.new((minX + maxX) * 0.5, minY - 16)
                        entry.name.Color = col
                        entry.name.Visible = true
                        entry.dist.Text = tostring(round(dist)) .. "m"
                        entry.dist.Position = Vector2.new((minX + maxX) * 0.5, maxY + 2)
                        entry.dist.Color = Color3.fromRGB(240, 235, 225)
                        entry.dist.Visible = true
                    else
                        local entry = S.vehicleEsp[vehicle]
                        if entry then hideVehicleEsp(entry) end
                    end
                end
            end
        end
    else
        for _, entry in pairs(S.vehicleEsp) do hideVehicleEsp(entry) end
    end
    for vehicle, entry in pairs(S.vehicleEsp) do
        if not active[vehicle] then hideVehicleEsp(entry) end
        if not vehicle.Parent then
            destroyVehicleEsp(entry)
            S.vehicleEsp[vehicle] = nil
        end
    end
end

local function updateLootESP(cam)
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
                        if promptIsLoot(prompt, parent) and not isFilteredLoot(label) then
                            local sp = cam:WorldToViewportPoint(pos + Vector3.new(0, 1.2, 0))
                            if sp.Z > 0.1 then
                                local vp = cam.ViewportSize
                                if sp.X > -40 and sp.X < vp.X + 40 and sp.Y > -40 and sp.Y < vp.Y + 40 then
                                    seen = seen + 1
                                    active[prompt] = true
                                    local obj = S.lootEsp[prompt]
                                    if not obj then
                                        obj = newObj("Text")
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
                                    local extra = "  ·  " .. tostring(round(dist)) .. "m"
                                    local okVal, val = pcall(function()
                                        return tonumber(parent:GetAttribute("Value") or parent:GetAttribute("Price") or prompt:GetAttribute("Value"))
                                    end)
                                    if okVal and val and val > 0 then
                                        extra = extra .. "  $" .. formatNumber(val)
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
            showObj(obj, false)
        end
        if not prompt.Parent then
            removeObj(obj)
            S.lootEsp[prompt] = nil
        end
    end
end

local function updateESP()
    local cam = Workspace.CurrentCamera
    if not cam then return end
    updatePlayerESP(cam)
    updateVehicleESP(cam)
    updateLootESP(cam)
end

local function updateAimbotFovCircle()
    if not S.fovCircle then
        local obj = newObj("Circle")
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
    local angle = clamp(tonumber(C.aimbotFov) or 160, 1, 359)
    local camFov = clamp(tonumber(cam.FieldOfView) or 70, 1, 179)
    local radius = math.tan(math.rad(angle * 0.5)) / math.max(math.tan(math.rad(camFov * 0.5)), 0.001) * (vp.Y * 0.5)
    radius = clamp(radius, 4, math.max(vp.X, vp.Y) * 1.25)
    pcall(function()
        circle.Position = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
        circle.Radius = radius
        circle.Visible = true
    end)
end
S.updateAimbotFovCircle = updateAimbotFovCircle
-- ============================================================
-- UI LIBRARY AND MENU
-- ============================================================
local function buildUI()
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
    protect(gui)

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
        Text = "ROB RUNNER  //  EXTERNAL HUB  //  NO KEY",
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
        Text = bindLabel(C.menuBind or "Key:RightShift") .. "  MENU",
        Font = Enum.Font.Code,
        TextSize = 10,
        TextColor3 = THEME.text,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextYAlignment = Enum.TextYAlignment.Center,
    }, hintPill)
    addBindRefresher(function()
        hintLabel.Text = bindLabel(C.menuBind or "Key:RightShift") .. "  MENU"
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
    trackConn(UserInputService.InputChanged:Connect(function(input)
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
        Size = UDim2.new(1, -240, 1, 0),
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
    inst("TextLabel", {
        Name = "VersionTag",
        Size = UDim2.new(0, 220, 1, 0),
        Position = UDim2.new(1, -232, 0, 0),
        BackgroundTransparency = 1,
        Text = RR_NAME .. "  v" .. RR_VERSION .. "  //  ROB RUNNER",
        Font = Enum.Font.Code,
        TextSize = 10,
        TextColor3 = THEME.muted,
        TextXAlignment = Enum.TextXAlignment.Right,
    }, statusBar)
    inst("TextLabel", {
        Size = UDim2.new(0, 180, 1, 0),
        Position = UDim2.new(1, -196, 0, 0),
        BackgroundTransparency = 1,
        Text = "",
        Font = Enum.Font.Code,
        TextSize = 10,
        Visible = false,
    }, statusBar)

    -- tabs
    local TABS = { "COMBAT", "VISUALS", "MOVEMENT", "VEHICLE", "LOOT", "TARGETS", "BLACKLIST", "PREVIEW", "BINDS", "CONFIG" }
    local TAB_DESCS = {
        COMBAT = "aimbot, trigger bot, auto kill, auto switch and sounds",
        VISUALS = "player esp, chams, skeleton, vehicles and loot",
        MOVEMENT = "spinbot, stealth fly, speed, jump power and noclip",
        VEHICLE = "car fly and void & water protection",
        LOOT = "auto loot, range, item filter and fence auto sell",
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
            Size = UDim2.new(1, -16, 0, 32),
            Position = UDim2.new(0, 8, 0, 30 + (i - 1) * 34),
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

    local function selectTab(name)
        if ui.closePopup then ui.closePopup() end
        for tabName, page in pairs(ui.pages) do
            page.Visible = (tabName == name)
        end
        for tabName, entry in pairs(ui.tabButtons) do
            local active = (tabName == name)
            entry.button.BackgroundColor3 = active and THEME.row or THEME.sidebar
            entry.button.TextColor3 = active and THEME.text or THEME.muted
            entry.indicator.Visible = active
            if entry.dot then entry.dot.BackgroundColor3 = active and THEME.accent or THEME.muted end
        end
        ui.activeTab = name
        ui.headerTitle.Text = name
        ui.headerSub.Text = TAB_DESCS[name] or ""
        if name == "TARGETS" and S.refreshTargets then task.spawn(S.refreshTargets) end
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
        px = clamp(px, 4, math.max(4, vp.X - 214))
        py = clamp(py, 4, math.max(4, vp.Y - popupH - 4))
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
            updateLighting()
        elseif key == "fpsBoost" then
            if value then S.fpsApply() else S.fpsRestore() end
        elseif key == "spinbot" and not value then
            local _, h = getChar()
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
        elseif key == "esp" or key == "playerEsp" or key == "boxEsp" or key == "cornerBoxes"
            or key == "healthBar" or key == "armorEsp" or key == "hpTextEsp" or key == "skeletonEsp"
            or key == "chams" or key == "chamsThroughWalls" or key == "bagEsp" or key == "headDot" or key == "offscreenEsp"
            or key == "nameEsp" or key == "roleEsp" or key == "distEsp" or key == "weaponEsp"
            or key == "shotsToKill" or key == "tracerEsp" then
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
            Text = "TOGGLE",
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
            local mode = bindModeOf(key)
            if S.capturingBind == key then
                keyBtn.Text = "PRESS KEY..."
                keyBtn.TextColor3 = THEME.accent
                keyBtn.BackgroundColor3 = THEME.rowHi
            else
                keyBtn.Text = bindLabel(bind)
                keyBtn.TextColor3 = bound and THEME.accent or THEME.muted
                keyBtn.BackgroundColor3 = THEME.field
            end
            modeBtn.Text = string.upper(mode)
            modeBtn.TextColor3 = bound and (mode == "hold" and THEME.accent2 or THEME.accent) or THEME.muted
        end
        addBindRefresher(refresh)
        keyBtn.MouseEnter:Connect(function()
            if S.capturingBind ~= key then keyBtn.BackgroundColor3 = THEME.rowHi end
        end)
        keyBtn.MouseLeave:Connect(function()
            if S.capturingBind ~= key then keyBtn.BackgroundColor3 = THEME.field end
        end)
        keyBtn.MouseButton1Click:Connect(function()
            beginBindCapture(key)
        end)
        modeBtn.MouseButton1Click:Connect(function()
            C.bindModes = C.bindModes or {}
            local nextMode = bindModeOf(key) == "hold" and "toggle" or "hold"
            C.bindModes[key] = nextMode
            if nextMode == "toggle" and S.holdRestore[key] ~= nil then
                local prev = S.holdRestore[key]
                S.holdRestore[key] = nil
                setFeatureState(key, prev, true, true)
            end
            S.saveDirty = true
            saveConfig()
            refreshBindsUI()
            if S.updateConfigStatus then pcall(S.updateConfigStatus) end
            toast(tostring(BIND_LABELS[key] or key) .. " bind: " .. string.upper(nextMode))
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
            Text = "MENU: " .. bindLabel(C.menuBind or "Key:RightShift"),
            Font = Enum.Font.Code,
            TextSize = 11,
            TextColor3 = THEME.accent2,
            AutoButtonColor = false,
            ZIndex = 12,
        }, row)
        addCorner(btn, 6)
        addStroke(btn, THEME.accent2, 1, 0.25)
        addBindRefresher(function()
            if S.capturingMenu then
                btn.Text = "PRESS A KEY..."
                btn.TextColor3 = THEME.accent
                btn.BackgroundColor3 = THEME.rowHi
            else
                btn.Text = "MENU: " .. bindLabel(C.menuBind or "Key:RightShift")
                btn.TextColor3 = THEME.accent2
                btn.BackgroundColor3 = THEME.field
            end
        end)
        btn.MouseButton1Click:Connect(function()
            beginMenuBindCapture()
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
        addBindRefresher(function()
            local bind = C.panicBind
            local bound = type(bind) == "string" and bind ~= ""
            if S.capturingPanic then
                btn.Text = "PRESS A KEY..."
                btn.TextColor3 = THEME.accent
                btn.BackgroundColor3 = THEME.rowHi
            else
                btn.Text = "PANIC: " .. (bound and bindLabel(bind) or "UNBOUND")
                btn.TextColor3 = bound and THEME.danger or THEME.muted
                btn.BackgroundColor3 = THEME.field
            end
        end)
        btn.MouseButton1Click:Connect(function()
            beginPanicBindCapture()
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
        local function setVisual(v)
            if v then
                track.BackgroundColor3 = THEME.accent
                knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
                knob.Position = UDim2.new(1, -17, 0.5, -7)
            else
                track.BackgroundColor3 = Color3.fromRGB(40, 44, 58)
                knob.BackgroundColor3 = Color3.fromRGB(214, 219, 232)
                knob.Position = UDim2.new(0, 3, 0.5, -7)
            end
        end
        setVisual(C[key] and true or false)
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
        if isBindableKey(key) then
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
            if stepV >= 1 then return tostring(round(v)) end
            return string.format("%.2f", v)
        end
        local widget
        local function setValue(v, fire)
            v = tonumber(v) or minV
            v = clamp(v, minV, maxV)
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
            local rel = clamp((posX - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
            local raw = minV + (maxV - minV) * rel
            raw = minV + math.floor((raw - minV) / stepV + 0.5) * stepV
            raw = clamp(raw, minV, maxV)
            if raw ~= C[key] then setValue(raw, true) end
        end
        hit.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                setFromInput(input.Position.X)
            end
        end)
        trackConn(UserInputService.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                setFromInput(input.Position.X)
            end
        end))
        trackConn(UserInputService.InputEnded:Connect(function(input)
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
            if not ok then toast("action failed: " .. tostring(err)) end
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
        { "toggle", "wallbang", "Wallbang (shoot targets through walls)" },
        { "toggle", "triggerBot", "Trigger Bot" },
        { "toggle", "autoReload", "Auto Reload (0 rounds)" },
        { "toggle", "autoSwitch", "Auto Switch Weapon On Empty Mag" },
        { "toggle", "rapidFire", "Rapid Fire" },
        { "toggle", "nospread", "No Spread (Noscopes)" },
        { "toggle", "teamCheck", "Team Check (skip teammates)" },
        { "info", "No gun in hand means no aimbot, trigger bot, auto kill or auto switch. Camera aims the view and Ragebot snaps it; Silent keeps the camera still and redirects ROB RUNNER's own Fire remote shots onto the target while holding Mouse1 (Auto Fire lets it fire itself). Auto Reload sends Reload only at 0 rounds; Auto Switch fires Equip for another loaded weapon instead of waiting out the reload timer. No Spread rebuilds every native Fire ray along the exact view-center line with zero cone, so unscoped noscopes and hipfire land on the crosshair. Visible Only skips targets behind walls. Ignore Civilians skips anyone who has not fired since spawning (FireFx shooter rule) across aimbot, trigger bot and auto kill. Team Check skips everyone on your own team for aimbot, trigger bot and auto kill. Wallbang sends target-part hits through cover. Trigger Bot fires on whoever is under your mouse or crosshair. Rapid Fire drops the fire-interval gate to a 0.03s floor. Anyone in a Green safezone is always skipped." },
        { "section", "Resolver" },
        { "toggle", "resolver", "Resolver (Lead Moving Targets)" },
        { "dropdown", "resolverMode", "Resolver Mode", { "Hybrid", "Velocity", "Delta", "MoveDir", "LookVector", "Zero" } },
        { "slider", "resolverPrediction", "Lead Time (s)", 0, 0.3, 0.01 },
        { "info", "Resolver predicts where the target will be when the shot lands and leads aimbot, silent aim, trigger bot and auto kill by velocity x lead time, plus half your ping capped at 0.12s. Hybrid samples actual movement so a spoofed high velocity cannot drag the aim point off target; Velocity uses AssemblyLinearVelocity; Delta uses smoothed position change; MoveDir uses Humanoid.MoveDirection x WalkSpeed; LookVector leads along the root facing; Zero is a stationary hold for desync/anti-aim targets. Teleport jumps reset history instead of being learned. Lead Time 0.12s is the default; tune up for fast targets or high ping." },
        { "section", "Auto Kill" },
        { "toggle", "autoKill", "Auto Kill", true },
        { "slider", "autoKillRange", "Target Range", 30, 1000, 5 },
        { "dropdown", "targetPriority", "Target Priority", { "Smart", "Nearest", "Lowest HP", "Highest Bag", "Shooter", "Locked" } },
        { "info", "Auto Kill always aims for the head, fires through walls at the fastest 0.03s gate, ignores camera FOV and visibleOnly and keeps a live lock instead of flipping every frame. Resolver leads the head point while targets move. Smart scores people facing you or low on health first; Nearest, Lowest HP, Highest Bag, Shooter (Criminal who fired) and Locked (priority target only) swap the score. Shots To Kill counts armor as extra health." },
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
        { "toggle", "chams", "Chams (Highlight)" },
        { "toggle", "chamsThroughWalls", "Chams Through Walls" },
        { "toggle", "skeletonEsp", "Skeleton ESP" },
        { "info", "Chams paints a Highlight over each valid player in their role color (Police blue, Civilian gray, Criminal red) with a white outline; Chams Through Walls keeps it visible behind cover. Skeleton ESP draws joint lines for R15 and R6 rigs. Armor ESP reads the character Armor attribute (max 50) as a blue bar plus AR value; Health Text adds the numeric HP; Bag Value shows carried cash; Head Dot marks the head; Offscreen Arrows point at in-range players outside the viewport in role colors. Anyone in a Green safezone gets a [ SAFE ZONE ] tag above their name." },
        { "section", "World" },
        { "toggle", "vehicleEsp", "Car ESP" },
        { "toggle", "lootEsp", "Loot / Prompt ESP" },
        { "slider", "espMaxDist", "Max ESP Distance", 50, 2000, 10 },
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
        { "slider", "flySpeed", "Fly Speed (Stealth Cap 20)", 8, 20, 1 },
        { "toggle", "speedEnabled", "Custom Walk Speed" },
        { "slider", "walkSpeed", "Walk Speed (Safe Cap 24)", 8, 24, 1 },
        { "toggle", "jumpEnabled", "Custom Jump Power" },
        { "slider", "jumpPower", "Jump Power (Safe Cap 60)", 20, 60, 2 },
        { "toggle", "infiniteJump", "Infinite Jump (Capped + Cooldown)" },
        { "toggle", "noclip", "Noclip (High Risk)" },
        { "section", "Controls" },
        { "info", "Movement safety guard clamps every active preset to plausible limits: Walk Speed 24, Jump Power 60, Fly 20 total, Spin 360 deg/s, Car Fly 30/12, Infinite Jump 60 with a 0.30s cooldown. Character fly uses W A S D, Space to rise, LeftControl (or C) to descend and velocity-only motion (no PlatformStand, no CFrame teleport). Car fly drives the seated vehicle with AssemblyLinearVelocity only, no PivotTo teleport; keys drive, release lets the car settle, and Void Protect refuses downward water/void pushes. Noclip still toggles CanCollide on character parts, which servers with strict movement audits may treat as an exploit, so keep it off on monitored servers. Controls are read even while the menu is open unless a text box is focused." },
    })

    buildSpecPage("VEHICLE", {
        { "section", "Car Fly" },
        { "toggle", "carFly", "Car Fly (sit in any car)", true },
        { "slider", "carFlySpeed", "Car Fly Speed (Safe Cap 30)", 10, 30, 1 },
        { "slider", "carFlyVertical", "Car Fly Vertical Speed (Cap 12)", 4, 12, 1 },
        { "toggle", "voidProtect", "Void & Water Protection" },
        { "info", "Car Fly velocity-drives the seated vehicle with camera-relative WASD, Space to rise, LeftControl/C to descend. No PivotTo or CFrame teleport; releasing keys lets normal vehicle physics settle. Caps: horizontal 30, vertical 12. Protection refuses downward movement into water and blocks downward commands below the map." },
    })

    buildSpecPage("LOOT", {
        { "toggle", "autoLoot", "Auto Loot Nearby (Safe Reach)" },
        { "slider", "lootRange", "Loot Range (Safe Cap 12)", 2, 12, 1 },
        { "textbox", "lootFilter", "Never Pick Up / Loot Filter", "comma separated: Quest, Key, Bomb" },
        { "toggle", "autoSell", "Auto Sell Bag at Fence" },
        { "slider", "autoSellMin", "Auto Sell Min Bag Value", 0, 5000, 50 },
        { "info", "Auto Loot tracks every ProximityPrompt in Workspace, including interior sites like the Jewelry store, fires enabled loot prompts within the 12-stud safe reach and inside each prompt's own MaxActivationDistance, max two prompts per pass, and throttles each prompt. Panel prompts (Fence, shops, wardrobe) and ServerEnabled=false prompts are never fired. Auto Sell calls Fence.Sell and refreshes Fence.Info only while you stand within 18 studs of the harbor Fence with a non-empty bag worth at least Min Bag Value (0 = sell anything); it does not move your character." },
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
                toast("blacklisted players cannot be priority targets")
                return
            end
            if S.priorityTarget == plr then
                S.priorityTarget = nil
                toast("priority target cleared")
            else
                S.priorityTarget = plr
                toast("priority target: " .. plr.Name)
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
        local listRole = getPlayerRole(plr)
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
        local pct = clamp(hp / maxHp, 0, 1)
        rec.hpFill.Size = UDim2.new(pct, 0, 1, 0)
        rec.hpFill.BackgroundColor3 = Color3.fromRGB(round(255 * (1 - pct)), round(220 * pct), 60)
        rec.hpText.Text = tostring(round(hp))
        local armor = S.getPlayerArmor(plr, char)
        if rec.armorText then
            rec.armorText.Text = armor > 0 and ("A" .. tostring(round(armor))) or ""
        end

        local dist = -1
        local proot = char and char:FindFirstChild("HumanoidRootPart")
        if lroot and proot then dist = (proot.Position - lroot.Position).Magnitude end
        rec.dist.Text = dist >= 0 and (tostring(round(dist)) .. "m") or "--"

        rec.bag.Text = "$" .. formatNumber(estimateBagValue(plr))

        local info = getPlayerWeaponInfo(plr)
        rec.iconText.Text = info and info.code or "--"
        rec.weaponLabel.Text = info and info.name or "UNARMED"
        rec.weaponSub.Text = info and ((info.class or "Weapon") .. "  " .. tostring(round(info.singleDamage)) .. " dmg") or "no weapon equipped"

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

        local _, _, lroot = getChar()
        local list = {}
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LP then table.insert(list, plr) end
        end
        local priority = S.priorityTarget
        table.sort(list, function(a, b)
            if a == priority then return true end
            if b == priority then return false end
            return lower(a.Name) < lower(b.Name)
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
        table.sort(list, function(a, b) return lower(a.Name) < lower(b.Name) end)
        if #list == 0 then
            toast("no other players in this server")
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
            toast("pick a player first")
            return
        end
        if S.isBlacklisted(plr) then
            toast(plr.Name .. " is already blacklisted")
            return
        end
        S.addBlacklist(plr)
    end)
    addButtonRow(blacklistScroll, nextBlacklistOrder(), "Wipe every blacklisted user", "CLEAR BLACKLIST", function()
        if not (C.blacklist and #C.blacklist > 0) then
            toast("blacklist is empty")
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
            local an = lower(a.name or "")
            local bn = lower(b.name or "")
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
        Size = UDim2.new(0, 4, 0, round(bh * 0.62)),
        Position = UDim2.new(0, bx - 8, 0, by + bh - round(bh * 0.62)),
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
        Size = UDim2.new(0, 4, 0, round(bh * 0.5)),
        Position = UDim2.new(0, bx - 14, 0, by + bh - round(bh * 0.5)),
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
            "aimbot", "triggerBot", "autoReload", "autoSwitch", "rapidFire", "nospread", "aimbotAutoFire", "wallbang", "visibleOnly",
            "ignoreCivilians", "autoKill", "resolver", "fpsBoost", "shotsToKill", "showFov", "teamCheck",
        } },
        { "VISUALS", {
            "esp", "playerEsp", "civilianEsp", "boxEsp", "cornerBoxes", "healthBar", "armorEsp", "hpTextEsp",
            "nameEsp", "roleEsp", "distEsp", "weaponEsp", "bagEsp", "tracerEsp",
            "chams", "chamsThroughWalls", "skeletonEsp", "headDot", "offscreenEsp",
            "vehicleEsp", "lootEsp",
        } },
        { "MOVEMENT", { "spinbot", "fly", "speedEnabled", "jumpEnabled", "infiniteJump", "noclip" } },
        { "VEHICLE", { "carFly", "voidProtect" } },
        { "SOUNDS", { "hitSound", "killSound", "headshotSound", "armorSound", "downSound", "streakSound", "vehicleSound" } },
        { "LOOT / MISC", { "autoLoot", "autoSell", "fullbright" } },
    }

    addInfo(bindsScroll, nextBindOrder(), "Every feature row has its own bind chip right next to its toggle. Click the key chip, press a keyboard key or mouse button, then click the TOGGLE / HOLD chip to switch mode. HOLD = active only while held. ESC cancels. Left click, RightShift while used as menu key, and Escape are reserved. Binding a key that another feature already uses unbinds the old feature so one key never fires two things.")
    makeMenuBindRow(bindsScroll, nextBindOrder())
    makePanicBindRow(bindsScroll, nextBindOrder())

    addButtonRow(bindsScroll, nextBindOrder(), "Clear Every Key / Mouse Bind", "CLEAR ALL BINDS", function()
        C.binds = {}
        C.bindModes = {}
        S.capturingBind = nil
        S.capturingMenu = false
        refreshBindsUI()
        S.saveDirty = true
        saveConfig()
        toast("all binds cleared")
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
    refreshBindsUI()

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
        local panicText = (type(C.panicBind) == "string" and C.panicBind ~= "") and bindLabel(C.panicBind) or "none"
        local profileText = (C.activeProfile ~= "" and C.activeProfile) or "custom"
        local profileCount = 0
        for _ in pairs(C.profiles or {}) do profileCount = profileCount + 1 end
        ui.configStatus.Text = string.format(
            "%s v%s  //  CONFIG: %s  //  ACTIVE FEATURES (%d): %s\nBINDS: %d / %d    MENU KEY: %s    PANIC KEY: %s    EXECUTOR: %s\nCONFIG FILE: %s    AUTO-SAVE: %s    SAVED CONFIGS: %d",
            RR_NAME, RR_VERSION, profileText, #active, activeText, bindCount, #BINDABLE_KEYS,
            bindLabel(C.menuBind or "Key:RightShift"), panicText, capText,
            CONFIG_FILE, C.autoSaveConfig and "ON" or "OFF", profileCount
        )
    end
    S.updateConfigStatus = updateConfigStatus

    local function refreshAllFeatures()
        if C.fpsBoost then S.fpsApply() else S.fpsRestore() end
        updateLighting()
        local cam = Workspace.CurrentCamera
        if cam then
            pcall(function() cam.FieldOfView = tonumber(C.fov) or 70 end)
        end
        if S.refreshPreviews then S.refreshPreviews() end
        refreshBindsUI()
        updateConfigStatus()
    end
    S.refreshAllFeatures = refreshAllFeatures

    local function applyConfigToWidgets()
        for key, widget in pairs(S.widgets) do
            if widget.set then pcall(widget.set, C[key]) end
        end
        refreshBindsUI()
        updateConfigStatus()
    end
    S.applyConfigToWidgets = applyConfigToWidgets

    local function resetCurrentSettings()
        releaseAllHolds()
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
        if not name then toast("type a config name first") return false end
        C.profiles = C.profiles or {}
        local count = 0
        for _ in pairs(C.profiles) do count = count + 1 end
        local existed = C.profiles[name] ~= nil
        if not existed and count >= S.PROFILE_LIMIT then
            toast("config limit reached (" .. S.PROFILE_LIMIT .. ")")
            return false
        end
        C.profiles[name] = S.buildProfileSnapshot()
        C.activeProfile = name
        saveConfig()
        S.saveDirty = false
        if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
        if S.updateConfigStatus then pcall(S.updateConfigStatus) end
        toast((existed and "updated config: " or "saved config: ") .. name)
        return true
    end

    function S.loadProfile(rawName)
        local name = S.cleanProfileName(rawName)
        local snap = name and C.profiles and C.profiles[name]
        if type(snap) ~= "table" then
            toast("config not found: " .. tostring(rawName))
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
        saveConfig()
        S.saveDirty = false
        if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
        toast("loaded config: " .. name)
        return true
    end

    function S.renameProfile(rawOld, rawNew)
        local oldName = S.cleanProfileName(rawOld)
        local newName = S.cleanProfileName(rawNew)
        if not (oldName and C.profiles and C.profiles[oldName]) then
            toast("config not found: " .. tostring(rawOld))
            return false
        end
        if not newName then toast("type a new config name first") return false end
        if newName == oldName then toast("config name unchanged") return false end
        if C.profiles[newName] then toast("config already exists: " .. newName) return false end
        C.profiles[newName] = C.profiles[oldName]
        C.profiles[oldName] = nil
        if C.activeProfile == oldName then C.activeProfile = newName end
        saveConfig()
        S.saveDirty = false
        if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
        if S.updateConfigStatus then pcall(S.updateConfigStatus) end
        toast("renamed config: " .. oldName .. " -> " .. newName)
        return true
    end

    function S.deleteProfile(rawName)
        local name = S.cleanProfileName(rawName)
        if not (name and C.profiles and C.profiles[name]) then
            toast("config not found: " .. tostring(rawName))
            return false
        end
        C.profiles[name] = nil
        if C.activeProfile == name then C.activeProfile = "" end
        saveConfig()
        S.saveDirty = false
        if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
        if S.updateConfigStatus then pcall(S.updateConfigStatus) end
        toast("deleted config: " .. name)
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
        releaseAllHolds()
        for k, v in pairs(p) do
            if DEFAULTS[k] ~= nil and type(DEFAULTS[k]) == type(v) then
                C[k] = S.copySettingValue(v)
            end
        end
        C.activeProfile = ""
        applyConfigToWidgets()
        refreshAllFeatures()
        S.saveDirty = true
        saveConfig()
        S.saveDirty = false
        if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
        toast("preset applied: " .. name .. " (unsaved - save as a named config)")
    end

    local function exportConfigToClipboard()
        if not (setclipboard and HttpService) then toast("clipboard export unavailable") return end
        local ok, encoded = pcall(function() return HttpService:JSONEncode(C) end)
        if not (ok and type(encoded) == "string") then toast("config encode failed") return end
        local okSet = pcall(setclipboard, encoded)
        if okSet then
            toast("config copied to clipboard (" .. tostring(#encoded) .. " chars)")
        else
            toast("clipboard copy failed")
        end
    end

    local function importConfigFromClipboard()
        if not (getclipboard and HttpService) then toast("clipboard import unavailable") return end
        local okGet, text = pcall(getclipboard)
        if not (okGet and type(text) == "string" and #text > 0) then toast("clipboard is empty") return end
        local okDec, data = pcall(function() return HttpService:JSONDecode(text) end)
        if not (okDec and type(data) == "table") then toast("clipboard does not contain a config") return end
        releaseAllHolds()
        S.applyConfigData(data)
        applyConfigToWidgets()
        refreshAllFeatures()
        S.saveDirty = true
        saveConfig()
        S.saveDirty = false
        if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
        toast("config imported from clipboard")
    end

    local configPage = buildSpecPage("CONFIG", {
        { "section", "Config Menu" },
        { "menubind" },
        { "button", "Save Config To Disk", "SAVE CONFIG", function()
            saveConfig()
            S.saveDirty = false
            toast("config saved to " .. CONFIG_FILE)
        end },
        { "button", "Load Config From Disk (current state)", "LOAD CONFIG", function()
            loadConfig()
            applyConfigToWidgets()
            refreshAllFeatures()
            S.saveDirty = false
            if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
            toast("config loaded from disk")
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
            saveConfig()
            S.saveDirty = false
            if S.refreshProfilesUI then pcall(S.refreshProfilesUI) end
            toast("current settings reset to defaults")
        end },
        { "button", "Clear Every Key / Mouse Bind", "CLEAR BINDS", function()
            releaseAllHolds()
            C.binds = {}
            C.bindModes = {}
            S.capturingBind = nil
            S.capturingMenu = false
            S.capturingPanic = false
            refreshBindsUI()
            updateConfigStatus()
            S.saveDirty = true
            saveConfig()
            toast("all binds cleared")
        end },
        { "toggle", "autoSaveConfig", "Auto-Save Changes (config file)" },
        { "section", "Quick Presets (Unsaved)" },
        { "button", "Legit preset: camera aim, subtle ESP, no auto kill", "APPLY LEGIT", function() applyProfile("Legit") end },
        { "button", "Rage preset: ragebot, auto kill, wallbang, rapid fire", "APPLY RAGE", function() applyProfile("Rage") end },
        { "section", "Config Transfer" },
        { "button", "Copy the whole config to the clipboard as JSON", "EXPORT CONFIG", exportConfigToClipboard },
        { "button", "Load a config JSON from the clipboard", "IMPORT CONFIG", importConfigFromClipboard },
        { "section", "Sounds (50 Shared Presets)" },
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
        { "info", "Each preset fetches its real recorded WAV from the VANTA repo (sounds/<name>.wav) into a custom asset through writefile + getcustomasset; rust is the Rust headshot clip, and all 50 presets are different recordings. If the executor lacks either or the download fails, it renders the built-in synth fallback and, failing that, pitches builtin rbxasset sounds per preset. Unused preset WAVs are deleted when you switch, and every cue shares the same 50-name catalog. HitConfirm supplies Head, Broke/Armor, Result and Vehicle; KillFeed plus the Streak attribute supplies streak cues." },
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
        if was then refreshBindsUI() end
    end

    local function toggleMenu()
        main.Visible = not main.Visible
        if not main.Visible then
            S.capturingBind = nil
            S.capturingMenu = false
            refreshBindsUI()
            if ui.closePopup then ui.closePopup() end
        end
    end

    trackConn(UserInputService.InputBegan:Connect(function(input, processed)
        if S.capturingMenu then
            if tick() < (S.menuCaptureReadyAt or 0) then return end
            if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Escape then
                S.capturingMenu = false
                refreshBindsUI()
                toast("menu bind cancelled")
                return
            end
            local name = inputToMenuBindName(input)
            if not name then return end
            C.menuBind = name
            C.binds = C.binds or {}
            for feature, bind in pairs(C.binds) do
                if bind == name then C.binds[feature] = nil end
            end
            if C.panicBind == name then C.panicBind = "" end
            S.capturingMenu = false
            refreshBindsUI()
            S.saveDirty = true
            saveConfig()
            if S.updateConfigStatus then pcall(S.updateConfigStatus) end
            toast("menu key: " .. bindLabel(name))
            return
        end
        if S.capturingPanic then
            if tick() < (S.panicCaptureReadyAt or 0) then return end
            if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Escape then
                S.capturingPanic = false
                refreshBindsUI()
                toast("panic bind cancelled")
                return
            end
            local name = inputToMenuBindName(input)
            if not name then return end
            if name == (C.menuBind or "Key:RightShift") then
                toast("panic key cannot be the menu key")
                return
            end
            C.panicBind = name
            S.capturingPanic = false
            refreshBindsUI()
            S.saveDirty = true
            saveConfig()
            if S.updateConfigStatus then pcall(S.updateConfigStatus) end
            toast("panic key: " .. bindLabel(name))
            return
        end
        if S.capturingBind then
            if tick() < (S.bindCaptureReadyAt or 0) then return end
            local key = S.capturingBind
            if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Escape then
                S.capturingBind = nil
                refreshBindsUI()
                toast("bind cancelled")
                return
            end
            local name = inputToBindName(input)
            if not name then return end
            C.binds = C.binds or {}
            local displaced = {}
            for feature, bind in pairs(C.binds) do
                if feature ~= key and bind == name and isBindableKey(feature) then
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
            if C.bindModes[key] == nil then C.bindModes[key] = "toggle" end
            S.capturingBind = nil
            refreshBindsUI()
            S.saveDirty = true
            saveConfig()
            if S.updateConfigStatus then pcall(S.updateConfigStatus) end
            local msg = tostring(BIND_LABELS[key] or key) .. " bound to " .. bindLabel(name) .. " (" .. string.upper(bindModeOf(key)) .. ")"
            if #displaced > 0 then msg = msg .. " - unbound " .. table.concat(displaced, ", ") end
            toast(msg)
            return
        end
        if processed then return end
        if UserInputService:GetFocusedTextBox() then return end
        if type(C.panicBind) == "string" and C.panicBind ~= "" and inputToMenuBindName(input) == C.panicBind then
            releaseAllHolds()
            for _, key in ipairs(BINDABLE_KEYS) do
                if C[key] then setFeatureState(key, false, true, true) end
            end
            if ui.closePopup then ui.closePopup() end
            main.Visible = false
            S.saveDirty = true
            saveConfig()
            S.saveDirty = false
            toast("PANIC - every feature off")
            return
        end
        if inputToMenuBindName(input) == (C.menuBind or "Key:RightShift") then
            toggleMenu()
            return
        end
        local press = inputToBindName(input)
        if not press then return end
        for feature, bind in pairs(C.binds or {}) do
            if bind == press and isBindableKey(feature) then
                local widget = S.widgets and S.widgets[feature]
                local current = C[feature]
                if widget and widget.get then current = widget.get() end
                if bindModeOf(feature) == "hold" then
                    if S.holdRestore[feature] == nil then
                        S.holdRestore[feature] = current and true or false
                        if not current then setFeatureState(feature, true, true, true) end
                    end
                else
                    setFeatureState(feature, not current)
                end
            end
        end
    end))

    trackConn(UserInputService.InputEnded:Connect(function(input)
        local released = inputToMenuBindName(input)
        if not released then return end
        for feature, bind in pairs(C.binds or {}) do
            if bind == released and isBindableKey(feature) and bindModeOf(feature) == "hold" then
                local prev = S.holdRestore[feature]
                if prev ~= nil then
                    S.holdRestore[feature] = nil
                    setFeatureState(feature, prev, true, true)
                end
            end
        end
    end))

    if UserInputService.WindowFocusReleased then
        trackConn(UserInputService.WindowFocusReleased:Connect(function()
            releaseAllHolds()
            cancelCaptures()
        end))
    end

    -- initial feature state and previews
    S.applyConfigToWidgets()
    refreshAllFeatures()
    selectTab("COMBAT")
    ui.initialized = true
    toast(RR_NAME .. " " .. RR_VERSION .. " ready. " .. bindLabel(C.menuBind or "Key:RightShift") .. " toggles menu.")
end
-- ============================================================
-- BOOT
-- ============================================================
local bootOk, bootErr = pcall(buildUI)
if not bootOk then
    warn("[olliE] UI error: " .. tostring(bootErr))
end

local function startRuntime()
    local lastConfigStatus = 0
    local lastWorldCheck = 0

    -- Track the whole Workspace prompt/seat set: uncapped initial scan plus
    -- incremental descendant events so interiors like the Jewelry store stay covered.
    safeCall("worldScan", refreshWorldScan)
    if Workspace.DescendantAdded then
        trackConn(Workspace.DescendantAdded:Connect(function(d)
            safeCall("worldAdded", S.worldDescendantAdded, d)
            safeCall("fpsAdded", S.fpsDescendantAdded, d)
        end))
    end
    if Workspace.DescendantRemoving then
        trackConn(Workspace.DescendantRemoving:Connect(function(d)
            safeCall("worldRemoving", S.worldDescendantRemoving, d)
        end))
    end

    -- Push carries hit confirmation (hit sound) and the kill feed (kill sound
    -- when the local player is credited).
    local pushRemote = rrRemote("Push")
    if pushRemote and pushRemote.OnClientEvent then
        trackConn(pushRemote.OnClientEvent:Connect(function(kind, payload, ...)
            if kind == "HitConfirm" then
                if type(payload) == "table" and payload.Victim ~= LP then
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
            elseif kind == "KillFeed" then
                if type(payload) == "table" then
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
    local fireFxRemote = rrRemote("FireFx")
    if fireFxRemote and fireFxRemote.OnClientEvent then
        trackConn(fireFxRemote.OnClientEvent:Connect(function(shooter, weaponId, ...)
            ROLE_PROBE.onFireFx(shooter, weaponId)
        end))
    end

    trackConn(UserInputService.InputBegan:Connect(function(input, processed)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
        if S.ui and S.ui.main and S.ui.main.Visible then
            S.mouse1Down = false
            return
        end
        S.mouse1Down = true
    end))
    trackConn(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            S.mouse1Down = false
        end
    end))

    trackConn(LP.CharacterAdded:Connect(function()
        task.wait(0.35)
        if S.unloaded then return end
        safeCall("respawn-char", function()
            if C.spinbot then
                local _, hum = getChar()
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
                safeCall("autosave", saveConfig)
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
                safeCall("aimCamera", applyAimCamera, dt)
            end)
        end)
    end

    -- Silent aim + No Spread intercept the native ROB RUNNER Fire remote.
    pcall(function()
        if not installFireHook() then S.fireHookInstalled = false end
    end)

    trackConn(RunService.RenderStepped:Connect(function(dt)
        if S.unloaded then return end
        if dt > 0.25 then dt = 0.05 end
        local now = tick()
        Cam = Workspace.CurrentCamera or Cam

        if Cam and C.fov then
            local wantFov = clamp(tonumber(C.fov) or 70, 50, 120)
            if math.abs((tonumber(Cam.FieldOfView) or 70) - wantFov) > 0.05 then
                safeCall("fovOverride", function()
                    Cam.FieldOfView = wantFov
                end)
            end
        end

        safeCall("movement", movementRuntime, dt)
        safeCall("carFly", carFlyRuntime, dt)
        safeCall("aimbot", runAimbot, dt)
        safeCall("autoKill", autoKillStep, dt)
        safeCall("autoReload", autoReloadStep)
        safeCall("esp", updateESP)
        safeCall("fovCircle", updateAimbotFovCircle)
        safeCall("autoLoot", autoLootStep, now)
        safeCall("autoSell", autoSellStep, now)

        if S.stepPreviews then
            safeCall("previews", S.stepPreviews, dt)
        end

        -- if the world was empty at boot, retry the full scan occasionally
        if now - lastWorldCheck >= 8 then
            lastWorldCheck = now
            if #(S.prompts or {}) == 0 and #(S.seats or {}) == 0 then
                safeCall("worldScanRetry", refreshWorldScan)
            end
        end

        if S.ui and S.ui.tickTargets then
            local page = S.ui.pages and S.ui.pages["TARGETS"]
            if page and page.Visible then safeCall("targetsTick", S.ui.tickTargets) end
        end
    end))
end

-- ============================================================
-- TEARDOWN (re-execution / unload)
-- ============================================================
local function teardown()
    if S.unloaded then return end
    S.unloaded = true
    if ENV and ENV.olliE_Cleanup == teardown then ENV.olliE_Cleanup = nil end
    if ENV and type(ENV.olliE_Debug) == "table" and ENV.olliE_Debug.S == S then ENV.olliE_Debug = nil end

    pcall(function() releaseAllHolds() end)
    pcall(function() if S.uninstallFireHook then S.uninstallFireHook() end end)
    pcall(function() if S.SOUND and S.SOUND.cleanup then S.SOUND.cleanup() end end)
    pcall(function() S.resolverState = {} end)
    pcall(function() S.profileUI = nil end)

    -- hand the character back to the game's movement controller
    pcall(function()
        local _, hum, root = getChar()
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
            setNoclip(false)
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
        for _, entry in pairs(S.espPool or {}) do destroyPlayerEsp(entry) end
        for _, entry in pairs(S.vehicleEsp or {}) do destroyVehicleEsp(entry) end
        for _, obj in pairs(S.lootEsp or {}) do removeObj(obj) end
        if S.fovCircle then removeObj(S.fovCircle) end
        S.espPool = {}
        S.esp = {}
        S.vehicleEsp = {}
        S.lootEsp = {}
        S.fovCircle = nil
    end)

    S.mouse1Down = false
    S.aimTarget = nil
    S.silentAimTarget = nil
    S.autoKillTarget = nil
    if S.AK then S.AK.target = nil end
    S.promptHolds = {}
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
S.teardown = teardown
if ENV then
    ENV.olliE_Cleanup = teardown
    if ENV.olliE_Expose then ENV.olliE_Debug = { S = S, C = C } end
end

if bootOk then
    local rtOk, rtErr = pcall(startRuntime)
    if not rtOk then
        warn("[olliE] runtime error: " .. tostring(rtErr))
    end
end
toast("VANTA loaded. " .. bindLabel(C.menuBind or "Key:RightShift") .. " toggles the menu.")
