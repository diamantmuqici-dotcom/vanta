-- VANTA loader
-- Drop the raw URL of RobRunner.lua into URLS after publishing it.
-- Local test URL is last so this file still runs on the bench.

local URLS = {
    "https://raw.githubusercontent.com/diamantmuqici-dotcom/vanta/main/RobRunner.lua",
    "https://cdn.jsdelivr.net/gh/diamantmuqici-dotcom/vanta@1c54b0e/RobRunner.lua",
    "https://files.catbox.moe/hkx4ih.lua",
    "http://127.0.0.1:8787/RobRunner.lua",
}

local source, used = nil, nil
for _, url in ipairs(URLS) do
    local ok, body = pcall(function()
        return game:HttpGet(url, true)
    end)
    if ok and type(body) == "string" and #body > 1000 and body:find("ROB RUNNER", 1, true) then
        source, used = body, url
        break
    end
end

if not source then
    error("VANTA loader: every mirror failed. publish RobRunner.lua and update URLS.")
end

local chunk, compileErr = loadstring(source, "=VANTA")
if not chunk then
    error("VANTA loader: compile failed: " .. tostring(compileErr))
end

chunk()
