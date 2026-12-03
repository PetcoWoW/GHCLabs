-- GHCLabs: bags, for officers. An officer opening a raider's page can ask that raider's copy for its bags (to
-- sort out loot and trades). The copy answers officers only, by whisper, and only when asked. The Rules page
-- says so.
local ADDON, FT = ...
local Comm, L = FT.Comm, FT.L

local Bags = {}
FT.Bags = Bags

local function MyBags()
    local ids, seen = {}, {}
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemID) then return ids end
    for b = 0, 4 do
        for i = 1, (C_Container.GetContainerNumSlots(b) or 0) do
            local id = C_Container.GetContainerItemID(b, i)
            if id and not seen[id] then seen[id] = true; ids[#ids + 1] = id end
        end
    end
    return ids
end
Bags.Mine = MyBags

function Bags.Ask(name)
    if not (name and FT.Officers.IsMe()) then return end
    Comm.Send("Y\treq", "WHISPER", name)
end

local pending = {}
Comm.On("Y", function(f, sender)
    local who = FT.Roster.Short(sender)
    if f[2] == "req" then
        if not FT.Officers.Is(sender) then return end
        local ids = MyBags()
        local ts = tostring(FT.Time())
        local parts, cur = {}, {}
        for _, id in ipairs(ids) do
            cur[#cur + 1] = tostring(id)
            if #cur >= 30 then parts[#parts + 1] = cur; cur = {} end
        end
        if #cur > 0 or #parts == 0 then parts[#parts + 1] = cur end
        for i, part in ipairs(parts) do
            Comm.Send(table.concat({ "Y", ts, tostring(i), tostring(#parts), table.concat(part, ",") }, "\t"), "WHISPER", sender)
        end
        return
    end
    -- an answer: only officers keep it
    if not FT.Officers.IsMe() then return end
    local ts, part, count = tonumber(f[2]), tonumber(f[3]), tonumber(f[4])
    if not (ts and part and count) then return end
    local p = pending[who]
    if not p or p.ts ~= ts then p = { ts = ts, got = {}, n = 0 }; pending[who] = p end
    if not p.got[part] then
        p.got[part] = {}
        for n in (f[5] or ""):gmatch("%d+") do p.got[part][#p.got[part] + 1] = tonumber(n) end
        p.n = p.n + 1
    end
    if p.n < count then return end
    local ids = {}
    for i = 1, count do for _, n in ipairs(p.got[i] or {}) do ids[#ids + 1] = n end end
    pending[who] = nil
    FT.db.bags[who] = { ts = ts, ids = ids }
    FT.Fire("FT_BAGS_CHANGED", who)
end)
