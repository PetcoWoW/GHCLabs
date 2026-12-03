-- GHCLabs: the guild bank, first version. When an officer opens the guild bank, their copy reads every tab they
-- can see (items, counts, the gold) and the bank's log, and shares the contents with the other officers only (the
-- officer channel). A raider depositing raid mats in the bank counts as handing them over (Extra/Logic9, Raid
-- mats). (v1.10) Everyone reads it and sees it now, shared with the guild: Extra/Logic17.
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data
local Mats = FT.Mats

local Bank = {}
FT.Bank = Bank

local function Me() return FT.Me() end
local SLOTS = 98

-- db.bank = { ts, by, money, tabs = { { name, items = { [id] = count } } } }
function Bank.Get()
    if not D.live then return Bank.Sample() end
    return FT.db and FT.db.bank
end

---------------------------------------------------------------------------
-- Reading the bank (your copy, the bank open)
---------------------------------------------------------------------------
local open, readSoon = false, false
local lastSig, lastSent = nil, 0

local function Read()
    if not (open and GetNumGuildBankTabs and GetGuildBankItemLink) then return end
    local tabs = {}
    for tab = 1, GetNumGuildBankTabs() do
        local name, _, viewable = GetGuildBankTabInfo(tab)
        if viewable then
            local items = {}
            for slot = 1, SLOTS do
                local link = GetGuildBankItemLink(tab, slot)
                local id = link and FT.Loot.ItemID(link)
                if id then
                    local _, count = GetGuildBankItemInfo(tab, slot)
                    items[id] = (items[id] or 0) + (tonumber(count) or 1)
                end
            end
            tabs[#tabs + 1] = { name = name or (L["Tab"] .. " " .. tab), items = items }
        end
    end
    local money = GetGuildBankMoney and GetGuildBankMoney() or 0
    -- (v1.10) everyone reads it now; a raider may see fewer tabs than an officer, so a recent officer's read stays
    local cur = FT.db.bank
    if not FT.Officers.IsMe() and cur and cur.byOfficer and FT.Time() - (cur.ts or 0) < 12 * 3600 then
        cur.money = money
        FT.Fire("FT_BANK_CHANGED")
        return
    end
    FT.db.bank = { ts = FT.Time(), by = Me(), money = money, tabs = tabs, byOfficer = FT.Officers.IsMe() or nil }
    FT.Fire("FT_BANK_CHANGED")
    Bank.Share()
end

-- the log: deposits of raid mats by whoever holds them
local function ReadLog()
    if not (open and GetNumGuildBankTabs and GetNumGuildBankTransactions and GetGuildBankTransaction) then return end
    local changed = false
    for tab = 1, GetNumGuildBankTabs() do
        for i = 1, GetNumGuildBankTransactions(tab) do
            local kind, name, link, count, _, _, y, m, d, h = GetGuildBankTransaction(tab, i)
            local id = link and FT.Loot.ItemID(link)
            if kind == "deposit" and name and id and Mats.Is(id) then
                local ago = ((((y or 0) * 12 + (m or 0)) * 30 + (d or 0)) * 24 + (h or 0)) * 3600
                local t = FT.Time() - ago
                for _, x in ipairs(FT.db.mats) do
                    if x.who == FT.Roster.Short(name) and x.id == id and not x.given and x.t <= t + 3600 then
                        x.given = { to = "bank", t = t }
                        changed = true
                    end
                end
            end
        end
    end
    if changed then FT.Fire("FT_MATS_CHANGED") end
end

local function Soon()
    if readSoon then return end
    readSoon = true
    C_Timer.After(1, function() readSoon = false; Read(); ReadLog() end)
end

local function Opened()
    open = true
    if GetNumGuildBankTabs and QueryGuildBankTab then
        for tab = 1, GetNumGuildBankTabs() do
            pcall(QueryGuildBankTab, tab)
            if QueryGuildBankLog then pcall(QueryGuildBankLog, tab) end
        end
    end
    Soon()
end
local function Closed() open = false end

FT.On("GUILDBANKFRAME_OPENED", Opened)
FT.On("GUILDBANKFRAME_CLOSED", Closed)
-- the newer client's way of saying so (10 = the guild banker)
FT.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind) if kind == 10 then Opened() end end)
FT.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind) if kind == 10 then Closed() end end)
FT.On("GUILDBANKBAGSLOTS_CHANGED", function() if open then Soon() end end)
FT.On("GUILDBANKLOG_UPDATE", function() if open then Soon() end end)

---------------------------------------------------------------------------
-- Sharing with the officers: U ts money tab tabs part parts name id:n,id:n
---------------------------------------------------------------------------
function Bank.Share()
    local b = FT.db.bank
    if not b then return end
    local sig = {}
    for _, t in ipairs(b.tabs) do
        local ids = {}
        for id, n in pairs(t.items) do ids[#ids + 1] = id .. ":" .. n end
        table.sort(ids)
        t.ids = ids
        sig[#sig + 1] = table.concat(ids, ",")
    end
    local s = table.concat(sig, "|") .. "|" .. tostring(b.money)
    if s == lastSig or FT.Time() - lastSent < 60 then return end
    lastSig, lastSent = s, FT.Time()
    for ti, t in ipairs(b.tabs) do
        local parts, cur, len = {}, {}, 0
        for _, v in ipairs(t.ids) do
            if len + #v + 1 > 170 and #cur > 0 then parts[#parts + 1] = cur; cur, len = {}, 0 end
            cur[#cur + 1] = v
            len = len + #v + 1
        end
        if #cur > 0 or #parts == 0 then parts[#parts + 1] = cur end
        for pi, part in ipairs(parts) do
            Comm.Send(table.concat({ "U", tostring(b.ts), tostring(b.money or 0), tostring(ti), tostring(#b.tabs), tostring(pi), tostring(#parts),
                (t.name or ""):gsub("[\t|]", " "), table.concat(part, ",") }, "\t"), "GUILD")
        end
    end
end

local pending
Comm.On("U", function(f, sender)
    -- (v1.10) everyone hears it; a non-officer's read only fills in when there's no recent officer's
    local fromOfficer = FT.Officers.Is(FT.Roster.Short(sender))
    local now = FT.db.bank
    if not fromOfficer and now and now.byOfficer and FT.Time() - (now.ts or 0) < 12 * 3600 then return end
    local ts, money, ti, tabs, pi, parts = tonumber(f[2]), tonumber(f[3]), tonumber(f[4]), tonumber(f[5]), tonumber(f[6]), tonumber(f[7])
    if not (ts and ti and tabs and pi and parts) then return end
    local cur = FT.db.bank
    if cur and cur.ts >= ts then return end
    if not pending or pending.ts ~= ts then pending = { ts = ts, money = money, tabs = {}, need = 0, got = 0 } end
    local t = pending.tabs[ti]
    if not t then t = { name = f[8], items = {}, parts = parts, got = {} }; pending.tabs[ti] = t; pending.need = pending.need + parts end
    if t.got[pi] then return end
    t.got[pi] = true
    pending.got = pending.got + 1
    for id, n in (f[9] or ""):gmatch("(%d+):(%d+)") do t.items[tonumber(id)] = tonumber(n) end
    local all = 0
    for i = 1, tabs do if pending.tabs[i] then all = all + 1 end end
    if all < tabs or pending.got < pending.need then return end
    local out = {}
    for i = 1, tabs do out[i] = { name = pending.tabs[i].name, items = pending.tabs[i].items } end
    FT.db.bank = { ts = ts, by = FT.Roster.Short(sender), money = pending.money or 0, tabs = out, byOfficer = fromOfficer or nil }
    pending = nil
    FT.Fire("FT_BANK_CHANGED")
end)

---------------------------------------------------------------------------
-- For the Bank page
---------------------------------------------------------------------------
-- rows for one tab (or every tab): { id, n, tab }, most first
function Bank.Rows(tabIndex)
    local b = Bank.Get()
    local out = {}
    for i, t in ipairs(b and b.tabs or {}) do
        if not tabIndex or tabIndex == i then
            for id, n in pairs(t.items) do out[#out + 1] = { id = id, n = n, tab = t.name } end
        end
    end
    table.sort(out, function(a, b2)
        if a.n ~= b2.n then return a.n > b2.n end
        return a.id < b2.id
    end)
    return out
end

-- the sample raid's bank: made up
local sample
function Bank.Sample()
    if sample then return sample end
    local cons, mats = {}, {}
    for _, c in ipairs(FT.PREP.consumables or {}) do
        if #cons < 14 then cons[c[1] or c.id] = 5 + ((c[1] or c.id or 0) % 17) end
    end
    for _, id in ipairs({ 17010, 17011, 11382, 12360, 12803, 7078, 7076, 12364 }) do mats[id] = 2 + id % 9 end
    sample = { ts = FT.Time() - 5 * 3600, by = "Sarge", money = 48230000, sample = true,
        tabs = { { name = L["Raid consumables"], items = cons }, { name = L["Raid mats"], items = mats } } }
    return sample
end
