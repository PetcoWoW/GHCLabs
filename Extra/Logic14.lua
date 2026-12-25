-- GHCLabs: tonight's wins, shared (v1.8). Every copy keeps its own loot history from what its own game shows, so a
-- copy that wasn't in the raid for a drop (an officer who stepped out, a disconnect) never knew who won it, and
-- could hand that raider a second epic later in the night. Found by the raid simulator (tools/test/raidsim.py).
--   The raid's lead copy says each win once on raid chat's hidden channel: W key, itemID, winner, time. A copy that
--   doesn't have it adds it (from an officer's copy only). A copy joining the raid asks (WQ), and every officer's
--   copy there whispers tonight's wins: the lead may have changed while they were out.
local ADDON, FT = ...
local Comm = FT.Comm
local Loot, Team = FT.Loot, FT.Team

local said = {}
local TONIGHT = 6 * 3600

local function Short(n) return FT.Roster.Short(n) end
local function WinLine(d) return table.concat({ "W", tostring(d.key), tostring(d.itemID), d.winner, tostring(d.time) }, "\t") end

-- does this copy already know this win (the same drop, or the same item to the same raider within 10 minutes)
local function Known(key, id, winner, t)
    for _, d in ipairs(FT.db and FT.db.drops or {}) do
        if d.key == key then return d end
        if d.itemID == id and d.winner == winner and math.abs((d.time or 0) - t) < 600 then return d end
    end
end

FT.On("FT_LOOT_CHANGED", function(d)
    if type(d) ~= "table" or not d.winner or d.practice or d.kind ~= "raid" or said[d.key] then return end
    if not (IsInRaid and IsInRaid()) or not Team.IsLead("raid") then return end
    if not FT.InLine(d.itemID, d.link) then return end
    said[d.key] = true
    Comm.Send(WinLine(d), "RAID")
end)

local function WHandler(f, sender)
    if not FT.Officers.Is(sender) then return end
    local key, id, winner, t = f[2], tonumber(f[3]), f[4], tonumber(f[5])
    if not (key and id and winner and winner ~= "" and t) then return end
    if Short(sender) == FT.Me() then return end
    -- (Update 21) the launch reset went; what it cleared stays cleared
    local lr = FT.db and FT.db.shared and FT.db.shared.launch and FT.db.shared.launch.ts
    if lr and t < lr then return end
    local d = Known(key, id, winner, t)
    if d then
        if not d.winner then d.winner = winner; Loot.Changed(d) end
        said[d.key] = true
        return
    end
    said[key] = true
    Loot.Add({ key = key, itemID = id, winner = winner, time = t, kind = "raid", rolls = {}, heard = Short(sender),
        zone = (GetInstanceInfo and select(1, GetInstanceInfo())) or nil })
end
Comm.On("W", WHandler)

-- joining the raid (or coming back to it): ask for tonight's wins (WQ); each officer's copy there whispers them
local wasIn = false
FT.On("GROUP_ROSTER_UPDATE", function()
    local now = (IsInRaid and IsInRaid()) and true or false
    if now and not wasIn then
        C_Timer.After(1, function() if IsInRaid() then Comm.Send("WQ\t" .. FT.Time(), "RAID") end end)
    end
    wasIn = now
end)
local lastSent = {}
Comm.On("WQ", function(f, sender, channel)
    if channel ~= "RAID" or not FT.Officers.IsMe() then return end
    local who = Short(sender)
    if who == FT.Me() or (lastSent[who] and FT.Time() - lastSent[who] < 10) then return end
    lastSent[who] = FT.Time()
    -- packed: as many wins to a message as fit (key,itemID,winner,time;...)
    local cur, len = {}, 0
    local function Flush()
        if #cur > 0 then Comm.Send("WB\t" .. table.concat(cur, ";"), "WHISPER", sender) end
        cur, len = {}, 0
    end
    for _, d in ipairs(Loot.Drops()) do
        if d.winner and FT.Time() - (d.time or 0) < TONIGHT and FT.InLine(d.itemID, d.link) then
            local it = table.concat({ tostring(d.key), tostring(d.itemID), d.winner, tostring(math.floor(d.time)) }, ",")
            if len + #it + 1 > 230 then Flush() end
            cur[#cur + 1] = it
            len = len + #it + 1
        end
    end
    Flush()
end)
Comm.On("WB", function(f, sender)
    for it in (f[2] or ""):gmatch("[^;]+") do
        local key, id, winner, t = it:match("^([^,]+),([^,]+),([^,]+),([^,]+)$")
        if key then WHandler({ "W", key, id, winner, t }, sender) end
    end
end)
