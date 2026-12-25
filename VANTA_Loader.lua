-- VANTA loader (multi-game)
-- Detects the current Roblox game, checks the supported list, and loads the
-- matching hub script from the first mirror that answers.
-- Supported:
--   ROB RUSH   -> RobRush.lua
--   ROB RUNNER -> RobRunner.lua
-- No key system. RightShift opens the menu once loaded.
-- Local test URL is last in every list so this file still runs on the bench.

local LOADER_VERSION = "2.0.0"

local GAMES = {
    {
        id = "robrush",
        name = "ROB RUSH",
        marker = "ROB RUSH | VANTA",
        placeIds = {
            [114707381191026] = true,
            [134478737307892] = true,
        },
        universeIds = {
            [10792841833] = true,
            [10778875696] = true,
        },
        urls = {
            "https://raw.githubusercontent.com/diamantmuqici-dotcom/vanta/main/RobRush.lua",
            "https://cdn.jsdelivr.net/gh/diamantmuqici-dotcom/vanta@main/RobRush.lua",
            "http://127.0.0.1:8787/RobRush.lua",
        },
    },
    {
        id = "robrunner",
        name = "ROB RUNNER",
        marker = "ROB RUNNER | VANTA",
        placeIds = {
            [139717965046492] = true,
        },
        universeIds = {
            [10779256961] = true,
        },
        urls = {
            "https://raw.githubusercontent.com/diamantmuqici-dotcom/vanta/main/RobRunner.lua",
            "https://cdn.jsdelivr.net/gh/diamantmuqici-dotcom/vanta@main/RobRunner.lua",
            "http://127.0.0.1:8787/RobRunner.lua",
        },
    },
}

local function getEnv()
    local ok, env = pcall(function() return getgenv and getgenv() end)
    return ok and type(env) == "table" and env or nil
end

local function trim(s)
    return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function findById(list, id)
    if id == nil then return nil end
    for _, game in ipairs(list) do
        if game.placeIds[id] or game.universeIds[id] then return game end
    end
    return nil
end

-- Name lookup is the fallback when a game gets a new start place or a new
-- universe. Place/Universe IDs stay the fast path; this covers re-uploads.
-- Both sources are tried because GetProductInfo can return a generic title
-- while the games API still carries the real experience name.
local function fetchGameNames()
    local names = {}
    local ok, info = pcall(function()
        return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId)
    end)
    if ok and type(info) == "table" and type(info.Name) == "string" and info.Name ~= "" then
        table.insert(names, info.Name)
    end
    local okHttp, body = pcall(function()
        return game:HttpGet("https://games.roblox.com/v1/games?universeIds=" .. tostring(game.GameId))
    end)
    if okHttp and type(body) == "string" then
        local okDecode, decoded = pcall(function()
            return game:GetService("HttpService"):JSONDecode(body)
        end)
        if okDecode and type(decoded) == "table" and type(decoded.data) == "table" then
            for _, entry in ipairs(decoded.data) do
                if type(entry) == "table" and type(entry.name) == "string" then
                    table.insert(names, entry.name)
                end
            end
        end
    end
    return names
end

local function matchByName(rawName)
    local name = string.upper(trim(rawName))
    if name == "" then return nil end
    -- check the longer title first so no future rename collides
    for _, game in ipairs(GAMES) do
        if game.id == "robrunner" and string.find(name, "ROB RUNNER", 1, true) then return game end
    end
    for _, game in ipairs(GAMES) do
        if game.id == "robrush" and string.find(name, "ROB RUSH", 1, true) then return game end
    end
    return nil
end

local function detectGame()
    local env = getEnv()
    local forced = env and env.VANTA_ForceGame
    if type(forced) == "string" then
        for _, game in ipairs(GAMES) do
            if game.id == forced or string.lower(game.name) == string.lower(forced) then return game, "forced" end
        end
    end
    local byPlace = findById(GAMES, tonumber(game.PlaceId))
    if byPlace then return byPlace, "place" end
    local byUniverse = findById(GAMES, tonumber(game.GameId))
    if byUniverse then return byUniverse, "universe" end
    for _, rawName in ipairs(fetchGameNames()) do
        local byName = matchByName(rawName)
        if byName then return byName, "name" end
    end
    return nil, "unsupported"
end

local function fmtId(id)
    local n = tonumber(id)
    if n then return string.format("%.0f", n) end
    return tostring(id)
end

local function supportedList()
    local out = {}
    for _, game in ipairs(GAMES) do
        local places = {}
        for id in pairs(game.placeIds) do table.insert(places, fmtId(id)) end
        table.sort(places)
        table.insert(out, game.name .. " (" .. table.concat(places, ", ") .. ")")
    end
    return table.concat(out, " | ")
end

local function fetchSource(entry)
    for _, url in ipairs(entry.urls) do
        local ok, body = pcall(function()
            return game:HttpGet(url, true)
        end)
        if ok and type(body) == "string" and #body > 1000 and body:find(entry.marker, 1, true) then
            return body, url
        end
    end
    return nil, nil
end

local function run(entry, reason)
    if not entry then return false end
    local source, used = fetchSource(entry)
    if not source then
        error("[VANTA] " .. entry.name .. ": every mirror failed. publish the script and update GAMES[" .. entry.id .. "].urls")
    end
    local env = getEnv()
    if env then
        env.VANTA_ActiveGame = {
            id = entry.id,
            name = entry.name,
            placeId = tonumber(game.PlaceId),
            universeId = tonumber(game.GameId),
            loadedFrom = used,
        }
    end
    print("[VANTA] detected " .. entry.name .. " (" .. tostring(reason or "auto") .. ") -> loading " .. tostring(used))
    local chunk, compileErr = loadstring(source, "=VANTA_" .. entry.id)
    if not chunk then
        error("[VANTA] " .. entry.name .. ": compile failed: " .. tostring(compileErr))
    end
    chunk()
    return true
end

local api = {
    version = LOADER_VERSION,
    games = GAMES,
    detect = detectGame,
    run = run,
    supported = supportedList,
}

local function notify(title, text)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = tostring(title),
            Text = tostring(text),
            Duration = 6,
        })
    end)
end

local env = getEnv()
if env then env.VANTA_Loader = api end

print("[VANTA] loader v" .. LOADER_VERSION .. " scanning place " .. fmtId(game.PlaceId) .. " / universe " .. fmtId(game.GameId))

local gameEntry, reason = detectGame()
if not gameEntry then
    local msg = "[VANTA] unsupported game (place " .. fmtId(game.PlaceId) .. ", universe " .. fmtId(game.GameId) .. "). Supported: " .. supportedList()
    print(msg)
    warn(msg)
    notify("VANTA", "Unsupported game. Supported: ROB RUSH, ROB RUNNER.")
    return api
end

run(gameEntry, reason)
return api
