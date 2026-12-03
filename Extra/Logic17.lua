-- GHCLabs: (v1.10) the guild bank, for everyone. Guild banks are new to Classic players, and a guild runs on one:
-- BoE drops get sold for gold, the gold buys raiders' potions, and when one raider is picked for something big
-- (Hand of Ragnaros) the whole guild chips in. Everyone sees it all; only officers change things.
--   - The ledger: every deposit and withdrawal, gold and items. The game keeps only the last 25 per tab (Guild
--     Vault), so every copy that opens the bank reads the log and keeps it for good, and shares what's new.
--   - Donations: who gave what, items valued at the auction price (Wolf when it shares one, else Auctionator or
--     TSM) or the vendor price.
--   - BoEs: the guild sells them by default. The call names the guild's banker ("the guild sells it"); it then
--     shows as dropped, banked, sold. Officers can give a BoE to raiders instead, item by item.
--   - Projects: a goal (gold and items) for someone; deposits of those count toward it, with who chipped in.
--   - Spending: officers say what a withdrawal was for.
--   - Export: the ledger as a spreadsheet, or a short summary for Discord.
-- (The game only picks up new files in the TOC after a full restart; this file was kept empty for that.)
local ADDON, FT = ...
local Comm, L = FT.Comm, FT.L
local Bank = FT.Bank

local function Me() return FT.Me() end
local function Short(n) return FT.Roster.Short(n) end
-- the sample raid's bank (made up), for the sample view
local sampleDB
local function Sample()
    if sampleDB then return sampleDB, sampleDB.shared.bank end
    local now = FT.Time()
    local log = {}
    local function Add(ago, who, kind, id, n, gold, value) log[#log + 1] = { t = now - ago * 3600, who = who, kind = kind, id = id, n = n, gold = gold, value = value, tab = id and 1 or 9 } end
    Add(300, "Sarge", "deposit", nil, nil, 2500000)
    Add(260, "Kragg", "deposit", 12360, 4, nil, 1800000)
    Add(200, "Mendi", "deposit", 13444, 20, nil, 900000)
    Add(150, "Jay", "withdraw", nil, nil, 1200000)
    Add(120, "Shivv", "deposit", nil, nil, 500000)
    Add(90, "Totemz", "deposit", 17010, 2, nil, 2400000)
    Add(40, "Vexx", "deposit", 12360, 1, nil, 450000)
    Add(12, "Sarge", "deposit", nil, nil, 9800000)
    for _, e in ipairs(log) do e.key = table.concat({ e.who, e.kind, tostring(e.id or 0), tostring(e.t) }, "|") end
    local notes = { [log[4].key] = L["potions for Hyjal"] }
    sampleDB = { bankLog = log, bankMoney = { { t = now - 28 * 86400, money = 31000000 }, { t = now - 3600, money = 48230000 } },
        bankSales = { { id = 18832, t = now - 5 * 86400, day = 0, holder = "Sarge", state = "sold", gold = 18500000 }, { id = 19019, t = now - 86400, day = 1, holder = "Sarge", state = "banked" } },
        shared = { bank = { boe = "guild", items = {}, notes = notes, projects = { s1 = { id = "s1", name = L["Sulfuras"], who = "Kragg", gold = 5000000, items = { [17010] = 8 }, start = now - 20 * 86400 } } } } }
    return sampleDB, sampleDB.shared.bank
end
local function DB()
    if FT.Data and not FT.Data.live then return Sample() end
    local db = FT.db
    db.bankLog = db.bankLog or {}
    db.bankMoney = db.bankMoney or {}
    db.bankSales = db.bankSales or {}
    db.shared = db.shared or {}
    db.shared.bank = db.shared.bank or { boe = "guild", items = {}, projects = {}, notes = {} }
    local s = db.shared.bank
    s.items, s.projects, s.notes = s.items or {}, s.projects or {}, s.notes or {}
    return db, s
end
Bank.DB = DB

---------------------------------------------------------------------------
-- What an item is worth: the auction price when a price addon shares one, else the vendor price (copper, each)
---------------------------------------------------------------------------
function Bank.Price(id)
    if not id then return 0 end
    -- Wolf, when it offers a hook (WolfAPI.Price)
    local W = _G.WolfAPI
    if W and W.Price then
        local ok, p = pcall(W.Price, id)
        if ok and tonumber(p) and p > 0 then return math.floor(p), "auction" end
    end
    local A = _G.Auctionator
    if A and A.API and A.API.v1 and A.API.v1.GetAuctionPriceByItemID then
        local ok, p = pcall(A.API.v1.GetAuctionPriceByItemID, "GHCLabs", id)
        if ok and tonumber(p) and p > 0 then return math.floor(p), "auction" end
    end
    local T = _G.TSM_API
    if T and T.GetCustomPriceValue then
        local ok, p = pcall(T.GetCustomPriceValue, "dbmarket", "i:" .. id)
        if ok and tonumber(p) and p > 0 then return math.floor(p), "auction" end
    end
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, _, _, _, _, _, _, _, _, _, _, sell = pcall(f, id)
    return ok and tonumber(sell) or 0, "vendor"
end

---------------------------------------------------------------------------
-- BoEs: who decides, and the guild's banker
---------------------------------------------------------------------------
function Bank.IsBoE(id)
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, _, _, q, _, _, _, _, _, _, _, _, _, _, bind = pcall(f, id)
    return ok and bind == 2 and (tonumber(q) or 0) >= 3
end
-- "guild" (the guild sells it) or "raid" (it goes to raiders like any other item)
function Bank.PolicyOf(id)
    local _, s = DB()
    return s.items[id] or s.boe or "guild"
end
function Bank.GuildItem(id)
    return FT.db ~= nil and Bank.IsBoE(id) and Bank.PolicyOf(id) == "guild"
end
-- the guild's banker: who officers named, else the officer running the raid
function Bank.Banker()
    local _, s = DB()
    if s.banker and s.banker ~= "" then return s.banker end
    return (FT.Team.Lead and FT.Team.Lead("raid")) or Me()
end

local function Stamp() return FT.Time() end
function Bank.SetPolicy(id, policy)
    if not FT.Officers.IsMe() then return end
    local _, s = DB()
    local ts = Stamp()
    if id then s.items[id] = policy else s.boe = policy end
    Comm.Send(table.concat({ "BP", tostring(ts), tostring(id or 0), policy }, "\t"), "GUILD")
    FT.Fire("FT_BANK_CHANGED")
end
Comm.On("BP", function(f, sender)
    if not FT.Officers.Is(Short(sender)) then return end
    local id, policy = tonumber(f[3]), f[4]
    if policy ~= "guild" and policy ~= "raid" then return end
    local _, s = DB()
    if id and id > 0 then s.items[id] = policy else s.boe = policy end
    FT.Fire("FT_BANK_CHANGED")
end)
function Bank.SetBanker(name)
    if not FT.Officers.IsMe() then return end
    local _, s = DB()
    s.banker = (name and name ~= "") and Short(name) or nil
    Comm.Send(table.concat({ "BB", tostring(Stamp()), s.banker or "" }, "\t"), "GUILD")
    FT.Fire("FT_BANK_CHANGED")
end
Comm.On("BB", function(f, sender)
    if not FT.Officers.Is(Short(sender)) then return end
    local _, s = DB()
    s.banker = (f[3] and f[3] ~= "") and f[3] or nil
    FT.Fire("FT_BANK_CHANGED")
end)

---------------------------------------------------------------------------
-- The call: a BoE the guild sells names the banker, and goes on the sales list
---------------------------------------------------------------------------
local function DayOf(t) return math.floor((t or FT.Time()) / 86400) end
function Bank.SaleDropped(id, link, practice)
    if practice or not id then return end
    local db = DB()
    local day = DayOf()
    for _, x in ipairs(db.bankSales) do if x.id == id and x.day == day then return end end
    db.bankSales[#db.bankSales + 1] = { id = id, link = link, t = FT.Time(), day = day, holder = Bank.Banker(), state = "dropped" }
    while #db.bankSales > 200 do table.remove(db.bankSales, 1) end
    FT.Fire("FT_BANK_CHANGED")
end
local Calls = FT.Calls
local baseOpen = Calls.Open
function Calls.Open(id, link, practice, opts)
    if id and Bank.GuildItem(id) and not (FT.Modes and FT.Modes.Open() and not practice) then
        if Calls.Find(id) and not practice then return end
        local e = { id = id, link = link, kind = "GUILD", t = FT.Time(), practice = practice, group = opts and opts.group }
        Calls.list[#Calls.list + 1] = e
        Calls.Finish(e, Bank.Banker(), "guild", Me())
        Bank.SaleDropped(id, link, practice)
        return e
    end
    return baseOpen(id, link, practice, opts)
end
local baseText = FT.Auto.DecisionText
function FT.Auto.DecisionText(id, link, who, how, wait)
    if how == "guild" and who then
        return string.format(L["GHC: %s is a BoE: the guild sells it. %s needs, everyone else passes."], link or FT.ItemText(id), who)
    end
    return baseText(id, link, who, how, wait)
end
-- a raider's K for a guild item records it as a sale too
Comm.On("K", function(f)
    if f[5] == "guild" then Bank.SaleDropped(tonumber(f[3])) end
end)
-- an officer: sold for this much (gold, copper)
function Bank.MarkSold(sale, copper)
    if not (FT.Officers.IsMe() and sale) then return end
    sale.state, sale.gold, sale.soldAt = "sold", copper, FT.Time()
    Comm.Send(table.concat({ "BX", tostring(sale.id), tostring(sale.day), tostring(copper or 0) }, "\t"), "GUILD")
    FT.Fire("FT_BANK_CHANGED")
end
Comm.On("BX", function(f, sender)
    if not FT.Officers.Is(Short(sender)) then return end
    local id, day, gold = tonumber(f[2]), tonumber(f[3]), tonumber(f[4])
    local db = DB()
    local found
    for _, x in ipairs(db.bankSales) do if x.id == id and x.day == day then found = x end end
    if not found then
        found = { id = id, day = day, t = (day or 0) * 86400, state = "dropped" }
        db.bankSales[#db.bankSales + 1] = found
    end
    found.state, found.gold, found.soldAt = "sold", gold, FT.Time()
    FT.Fire("FT_BANK_CHANGED")
end)

---------------------------------------------------------------------------
-- The ledger: read from the game's log whenever this copy has the bank open, kept for good, shared
-- db.bankLog = { { t, who, kind, id, n, gold, tab, value, key }, ... } oldest first
---------------------------------------------------------------------------
local MONEY_TAB = (MAX_GUILDBANK_TABS or 8) + 1
local function KeyOf(e) return table.concat({ e.who or "", e.kind or "", tostring(e.id or 0), tostring(e.n or 0), tostring(e.gold or 0), tostring(e.tab or 0), tostring(math.floor((e.t or 0) / 3600)) }, "|") end
-- the same entry read by two copies (the game says "3 hours ago", not when): same who, kind, item, count, gold and
-- tab within 2 hours, and not already matched in this read
local function Same(a, b) return a.who == b.who and a.kind == b.kind and (a.id or 0) == (b.id or 0) and (a.n or 0) == (b.n or 0)
    and (a.gold or 0) == (b.gold or 0) and (a.tab or 0) == (b.tab or 0) and math.abs((a.t or 0) - (b.t or 0)) <= 7200 end
-- add entries, merging ones we have: returns the new ones
local function Merge(list)
    local db = DB()
    local log = db.bankLog
    local used, added = {}, {}
    for _, e in ipairs(list) do
        local match
        for i = #log, math.max(1, #log - 400), -1 do
            local x = log[i]
            if not used[x] and Same(x, e) then match = x break end
            if (x.t or 0) < (e.t or 0) - 3 * 86400 then break end
        end
        if match then used[match] = true
        else
            e.key = e.key or KeyOf(e)
            log[#log + 1] = e
            used[e] = true
            added[#added + 1] = e
        end
    end
    if #added > 0 then
        table.sort(log, function(a, b) return (a.t or 0) < (b.t or 0) end)
        while #log > 3000 do table.remove(log, 1) end
        Bank.Settle()
        FT.Fire("FT_BANK_CHANGED")
    end
    return added
end
Bank.Merge = Merge

local function Ago(y, m, d, h) return ((((y or 0) * 12 + (m or 0)) * 30 + (d or 0)) * 24 + (h or 0)) * 3600 end
function Bank.ReadLog()
    if not (GetNumGuildBankTabs and GetNumGuildBankTransactions and GetGuildBankTransaction) then return end
    local now = FT.Time()
    local list = {}
    for tab = 1, GetNumGuildBankTabs() do
        for i = 1, GetNumGuildBankTransactions(tab) or 0 do
            local ok, kind, name, link, count, _, _, y, m, d, h = pcall(GetGuildBankTransaction, tab, i)
            local id = ok and link and FT.Loot.ItemID(link)
            if ok and name and kind and id then
                local n = tonumber(count) or 1
                local e = { t = now - Ago(y, m, d, h), who = Short(name), kind = kind == "withdraw" and "withdraw" or kind, id = id, n = n, tab = tab }
                if kind == "deposit" then e.value = Bank.Price(id) * n end
                list[#list + 1] = e
            end
        end
    end
    if GetNumGuildBankMoneyTransactions and GetGuildBankMoneyTransaction then
        for i = 1, GetNumGuildBankMoneyTransactions() or 0 do
            local ok, kind, name, amount, y, m, d, h = pcall(GetGuildBankMoneyTransaction, i)
            if ok and kind and amount then
                list[#list + 1] = { t = now - Ago(y, m, d, h), who = name and Short(name) or "?", kind = kind, gold = tonumber(amount) or 0, tab = MONEY_TAB }
            end
        end
    end
    local added = Merge(list)
    Bank.ShareEntries(added)
end

-- BL: entries, ";" between them, each "t,who,kind,id,n,gold,tab,value"
local function Pack(e) return table.concat({ tostring(e.t or 0), (e.who or ""):gsub("[,;\t]", " "), e.kind or "", tostring(e.id or 0), tostring(e.n or 0), tostring(e.gold or 0), tostring(e.tab or 0), tostring(e.value or 0) }, ",") end
local function Unpack(s)
    local t, who, kind, id, n, gold, tab, value = s:match("^(%d+),([^,]*),([^,]*),(%d+),(%d+),(%d+),(%d+),(%d+)$")
    if not t then return nil end
    id = tonumber(id)
    return { t = tonumber(t), who = who, kind = kind, id = id > 0 and id or nil, n = tonumber(n), gold = tonumber(gold), tab = tonumber(tab), value = tonumber(value) }
end
function Bank.ShareEntries(list, channel, target)
    local batch = {}
    local function Flush()
        if #batch > 0 then Comm.Send("BL\t" .. table.concat(batch, ";"), channel or "GUILD", target) end
        batch = {}
    end
    for i = 1, math.min(#list, 150) do
        batch[#batch + 1] = Pack(list[i])
        if #batch >= 12 then Flush() end
    end
    Flush()
end
Comm.On("BL", function(f, sender)
    if Short(sender) == Me() then return end
    local list = {}
    for part in (f[2] or ""):gmatch("[^;]+") do
        local e = Unpack(part)
        if e then list[#list + 1] = e end
    end
    Merge(list)
end)
-- catching up: a copy says how far its ledger goes; the officer running the guild answers with what's newer
local function Latest() local log = DB().bankLog return log[#log] and log[#log].t or 0 end
FT.On("PLAYER_LOGIN", function()
    C_Timer.After(45, function() if FT.db then Comm.Send(table.concat({ "BH", tostring(#DB().bankLog), tostring(Latest()) }, "\t"), "GUILD") end end)
end)
Comm.On("BH", function(f, sender)
    local who = Short(sender)
    if who == Me() or not FT.Officers.IsMe() then return end
    if FT.Team.Lead and FT.Team.Lead("guild") ~= Me() then return end
    local since = tonumber(f[3]) or 0
    local out = {}
    for _, e in ipairs(DB().bankLog) do if (e.t or 0) > since + 7200 then out[#out + 1] = e end end
    if #out > 0 then
        local from = math.max(1, #out - 149)
        local cut = {}
        for i = from, #out do cut[#cut + 1] = out[i] end
        Bank.ShareEntries(cut, "WHISPER", who)
    end
end)

---------------------------------------------------------------------------
-- Gold over time, and sales that reached the bank
---------------------------------------------------------------------------
function Bank.NoteMoney(t, money)
    local db = DB()
    local list = db.bankMoney
    local last = list[#list]
    if last and t - last.t < 6 * 3600 then last.t, last.money = t, money
    else list[#list + 1] = { t = t, money = money } end
    while #list > 180 do table.remove(list, 1) end
end
-- a BoE the guild sold: banked once it's deposited after it dropped
function Bank.Settle()
    local db = DB()
    for _, s in ipairs(db.bankSales) do
        if s.state == "dropped" then
            for _, e in ipairs(db.bankLog) do
                if e.kind == "deposit" and e.id == s.id and (e.t or 0) >= (s.t or 0) - 3600 then s.state, s.bankedAt = "banked", e.t break end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Donations and spending
---------------------------------------------------------------------------
-- who gave the most (gold plus what their items are worth) in the last `days` (nil: ever): { who, gold, value, items }
function Bank.Donors(days)
    local since = days and (FT.Time() - days * 86400) or 0
    local by = {}
    for _, e in ipairs(DB().bankLog) do
        if e.kind == "deposit" and (e.t or 0) >= since and e.who and e.who ~= "?" then
            local d = by[e.who] or { who = e.who, gold = 0, value = 0, items = 0 }
            by[e.who] = d
            if e.id then d.value, d.items = d.value + (e.value or 0), d.items + (e.n or 1) else d.gold = d.gold + (e.gold or 0) end
        end
    end
    local out = {}
    for _, d in pairs(by) do d.total = d.gold + d.value; out[#out + 1] = d end
    table.sort(out, function(a, b) if a.total ~= b.total then return a.total > b.total end return a.who < b.who end)
    return out
end
-- an officer's word on what a withdrawal was for
function Bank.NoteOf(e) local _, s = DB() return e and e.key and s.notes[e.key] end
function Bank.SetNote(e, text)
    if not (FT.Officers.IsMe() and e) then return end
    local _, s = DB()
    text = (text or ""):gsub("[\t]", " "):sub(1, 80)
    s.notes[e.key] = text ~= "" and text or nil
    Comm.Send(table.concat({ "BN", e.who or "", e.kind or "", tostring(e.id or 0), tostring(e.n or 0), tostring(e.gold or 0), tostring(e.t or 0), text }, "\t"), "GUILD")
    FT.Fire("FT_BANK_CHANGED")
end
Comm.On("BN", function(f, sender)
    if not FT.Officers.Is(Short(sender)) or Short(sender) == Me() then return end
    local probe = { who = f[2], kind = f[3], id = tonumber(f[4]), n = tonumber(f[5]), gold = tonumber(f[6]), t = tonumber(f[7]) }
    if probe.id == 0 then probe.id = nil end
    local db, s = DB()
    for i = #db.bankLog, 1, -1 do
        local x = db.bankLog[i]
        if x.who == probe.who and x.kind == probe.kind and (x.id or 0) == (probe.id or 0) and (x.n or 0) == (probe.n or 0)
            and (x.gold or 0) == (probe.gold or 0) and math.abs((x.t or 0) - (probe.t or 0)) <= 7200 then
            s.notes[x.key] = (f[8] and f[8] ~= "") and f[8] or nil
            FT.Fire("FT_BANK_CHANGED")
            return
        end
    end
end)

---------------------------------------------------------------------------
-- Projects: { id, name, who (for), gold (copper), items = { [id] = n }, start, done, ts, by }
---------------------------------------------------------------------------
local function PackItems(items)
    local out = {}
    for id, n in pairs(items or {}) do out[#out + 1] = id .. ":" .. n end
    table.sort(out)
    return table.concat(out, ",")
end
function Bank.SaveProject(p)
    if not (FT.Officers.IsMe() and p) then return end
    local _, s = DB()
    p.id = p.id or (tostring(FT.Time()) .. math.random(10, 99))
    p.ts, p.by, p.start = FT.Time(), Me(), p.start or FT.Time()
    s.projects[p.id] = p
    Comm.Send(table.concat({ "BJ", tostring(p.ts), p.id, (p.name or ""):gsub("\t", " "), p.who or "", tostring(p.gold or 0), PackItems(p.items),
        tostring(p.start or 0), tostring(p.done or 0), p.by or "" }, "\t"), "GUILD")
    FT.Fire("FT_BANK_CHANGED")
    return p
end
Comm.On("BJ", function(f, sender)
    if not FT.Officers.Is(Short(sender)) or Short(sender) == Me() then return end
    local _, s = DB()
    local ts, id = tonumber(f[2]), f[3]
    if not (ts and id) then return end
    local cur = s.projects[id]
    if cur and (cur.ts or 0) >= ts then return end
    local items = {}
    for i, n in (f[7] or ""):gmatch("(%d+):(%d+)") do items[tonumber(i)] = tonumber(n) end
    local done = tonumber(f[9]) or 0
    s.projects[id] = { id = id, ts = ts, name = f[4], who = f[5] ~= "" and f[5] or nil, gold = tonumber(f[6]) or 0, items = items,
        start = tonumber(f[8]) or ts, done = done > 0 and done or nil, by = f[10] }
    FT.Fire("FT_BANK_CHANGED")
end)
-- how far along: { gold = copper in, items = { [id] = n in }, share = 0..1, givers = { { who, what } } }
function Bank.Progress(p)
    local out = { gold = 0, items = {}, givers = {} }
    local by = {}
    local need, have = 0, 0
    for _, e in ipairs(DB().bankLog) do
        if e.kind == "deposit" and (e.t or 0) >= (p.start or 0) - 3600 and (not p.done or (e.t or 0) <= p.done) then
            local counted = false
            if e.id and p.items and p.items[e.id] then out.items[e.id] = (out.items[e.id] or 0) + (e.n or 1); counted = true
            elseif not e.id and (p.gold or 0) > 0 then out.gold = out.gold + (e.gold or 0); counted = true end
            if counted and e.who then by[e.who] = (by[e.who] or 0) + (e.id and (e.value or 0) or (e.gold or 0)) end
        end
    end
    if (p.gold or 0) > 0 then need, have = need + 1, have + math.min(1, out.gold / p.gold) end
    for id, n in pairs(p.items or {}) do need, have = need + 1, have + math.min(1, (out.items[id] or 0) / n) end
    out.share = need > 0 and have / need or 0
    for who, v in pairs(by) do out.givers[#out.givers + 1] = { who = who, v = v } end
    table.sort(out.givers, function(a, b) return a.v > b.v end)
    return out
end
function Bank.Projects(all)
    local _, s = DB()
    local out = {}
    for _, p in pairs(s.projects) do if all or not p.done then out[#out + 1] = p end end
    table.sort(out, function(a, b) return (a.start or 0) > (b.start or 0) end)
    return out
end

---------------------------------------------------------------------------
-- Export: the ledger for a spreadsheet (comma-separated), or a short summary for Discord
---------------------------------------------------------------------------
local function Gold(c) return string.format("%d", math.floor((c or 0) / 10000)) end
function Bank.ExportCSV()
    local lines = { "date,who,what,item,count,gold,value (gold),note" }
    for _, e in ipairs(DB().bankLog) do
        local item = e.id and (FT.ItemText(e.id) or tostring(e.id)):gsub(",", " ") or ""
        lines[#lines + 1] = table.concat({ date("%Y-%m-%d %H:00", e.t or 0), e.who or "", e.kind or "", item, tostring(e.n or ""),
            e.gold and Gold(e.gold) or "", e.value and Gold(e.value) or "", (Bank.NoteOf(e) or ""):gsub(",", " ") }, ",")
    end
    return table.concat(lines, "\n")
end
function Bank.ExportDiscord()
    local b = Bank.Get()
    local lines = { string.format("**Get Some Help guild bank** (%s)", date("%b %d")) }
    if b then lines[#lines + 1] = string.format("Gold: %sg", Gold(b.money)) end
    local donors = Bank.Donors(30)
    if #donors > 0 then
        lines[#lines + 1] = "**Top donors, last 30 days**"
        for i = 1, math.min(5, #donors) do lines[#lines + 1] = string.format("%d. %s: %sg", i, donors[i].who, Gold(donors[i].total)) end
    end
    for _, p in ipairs(Bank.Projects()) do
        local pr = Bank.Progress(p)
        lines[#lines + 1] = string.format("**%s**%s: %d%% there", p.name or "Project", p.who and (" for " .. p.who) or "", math.floor(pr.share * 100 + 0.5))
    end
    local sold = 0
    for _, s in ipairs(DB().bankSales) do if s.state == "sold" and (s.soldAt or 0) > FT.Time() - 30 * 86400 then sold = sold + (s.gold or 0) end end
    if sold > 0 then lines[#lines + 1] = string.format("BoEs sold for the guild, last 30 days: %sg", Gold(sold)) end
    return table.concat(lines, "\n")
end

---------------------------------------------------------------------------
-- Everyone reads the bank now (Extra/Logic11 read it for officers only): the log on every open, the contents
-- shared with the guild, gold noted for the chart
---------------------------------------------------------------------------
local function Opened()
    if GetNumGuildBankTabs and QueryGuildBankLog then
        for tab = 1, GetNumGuildBankTabs() do pcall(QueryGuildBankLog, tab) end
        pcall(QueryGuildBankLog, MONEY_TAB)
    end
    C_Timer.After(2, Bank.ReadLog)
end
FT.On("GUILDBANKFRAME_OPENED", Opened)
FT.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind) if kind == 10 then Opened() end end)
local logSoon
FT.On("GUILDBANKLOG_UPDATE", function()
    if logSoon then return end
    logSoon = true
    C_Timer.After(1.5, function() logSoon = false; Bank.ReadLog() end)
end)
FT.On("FT_BANK_CHANGED", function()
    local b = FT.db and FT.db.bank
    if b and b.ts and b.money then Bank.NoteMoney(b.ts, b.money) end
end)
