-- GHCLabs: what the loot window, the Officer tab's Now page and Raid mats read.
--   The loot window: a starred item drops in a raid (or, for officers, an item nobody has starred yet), and a
--   small window shows it - officers get the advisor's pick with Approve and Change (or Gold / Silver / None for
--   a new item); raiders get the rule in plain words and their own place. It goes when the roll ends.
--   Now: everything that needs an officer right now, with its buttons on it; empty means nothing does.
--   Raid mats: every crafting material looted in a raid is written down (who has it, how many); officers say once
--   per kind where it goes (a crafter, the guild bank); handing it over in a trade marks it given.
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data
local Team, Lab, Loot, Share = FT.Team, FT.Lab, FT.Loot, FT.Share
local Classes, Calls, Auto, Advisor = FT.Classes, FT.Calls, FT.Auto, FT.Advisor

local function Me() return UnitName("player") end

local function Quality(id)
    local _, q = FT.Item(id)
    if q then return q end
    if FT.OLDLOOT and FT.OLDLOOT.names[id] then return 4 end
    return nil
end

---------------------------------------------------------------------------
-- Starring an item in one click (the loot window, Now): the suggested list and classes; an officer can change
-- them on the Loot table
---------------------------------------------------------------------------
local Star = {}
FT.StarIt = Star

-- kind GOLD / SILVER / NONE; role and classes default to the suggestions
function Star.Set(id, kind, role, classes)
    if not id then return false end
    if kind == "GOLD" then
        role = role or (FT.Week.Suggest(id) == "GOLD" and select(2, FT.Week.Suggest(id))) or Classes.SuggestRole(id)
        if classes == nil then classes = Classes.Suggest(id, role) end
    end
    local book = not D.live and FT.Sample.items[id]
    if book then
        -- the sample raid's book: only here
        book.star, book.role, book.classes = kind, role or book.role, kind == "GOLD" and (Classes.Parse(classes) or false) or nil
        Team.Dirty()
        FT.Fire("FT_SHARED_CHANGED", "stars", id)
        return true
    end
    if not Share.SetStar(id, kind, role, classes and Classes.Join(classes) or nil) then return false end
    Team.Dirty()
    return true
end

-- a new star on an item that just dropped: its call opens (the lead's copy, or a practice/test one)
function Star.AndCall(id, kind, link, practice)
    if not Star.Set(id, kind) then return end
    Team.Sync(true)
    if kind == "NONE" then return end
    if practice or Team.IsLead("raid") then Calls.Open(id, link, practice) end
    FT.Fire("FT_LOOTWIN")
end

-- an item nobody has decided on: no star, no "none", not in the sample book
function Star.Undecided(id)
    if not id or Share.Decided(id) then return false end
    local book = not D.live and FT.Sample.items[id]
    if book and book.star then return false end
    return true
end

---------------------------------------------------------------------------
-- The loot window's model
---------------------------------------------------------------------------
local LW = { list = {} }
FT.LootWin = LW

local function Changed() FT.Fire("FT_LOOTWIN") end

function LW.On() return not (FT.S and FT.S.lootWin == false) end

-- an item drops: opts = { rollID, ends (time), practice, test, group }
function LW.Add(id, link, opts)
    opts = opts or {}
    if not (id and LW.On()) then return end
    Team.Sync()
    local kind = Lab.StarOf(id)
    if not kind and not (FT.Officers.IsMe() and Star.Undecided(id) and (Quality(id) or 0) >= 4) then return end
    for _, e in ipairs(LW.list) do
        if (opts.rollID and e.rollID == opts.rollID) then return end
    end
    local e = { id = id, link = link, t = time(), ends = opts.ends or (time() + 60), rollID = opts.rollID,
        practice = opts.practice, test = opts.test, group = opts.group }
    LW.list[#LW.list + 1] = e
    LW.current = #LW.list
    Changed()
    return e
end

function LW.Remove(e)
    for i = #LW.list, 1, -1 do if LW.list[i] == e then table.remove(LW.list, i) end end
    LW.current = math.min(LW.current or 1, #LW.list)
    Changed()
end

function LW.Clear() LW.list = {}; LW.current = 0; Changed() end

-- the one showing (1 of n)
function LW.Shown()
    local n = #LW.list
    if n == 0 then return nil, 0, 0 end
    local i = math.max(1, math.min(LW.current or n, n))
    return LW.list[i], i, n
end
function LW.Step(d) LW.current = math.max(1, math.min(#LW.list, (LW.current or 1) + d)); Changed() end

C_Timer.NewTicker(1, function()
    if #LW.list == 0 then return end
    local gone = false
    for i = #LW.list, 1, -1 do
        if time() > (LW.list[i].ends or 0) then table.remove(LW.list, i); gone = true end
    end
    if gone then LW.current = math.min(LW.current or 1, #LW.list); Changed() end
end)

-- the game's roll window opens: the loot window too (raid drops; practice mode lets the rest through)
FT.On("START_LOOT_ROLL", function(rollID, rollTime)
    if not Loot.Recording() then return end
    local ok, link = pcall(GetLootRollItemLink, rollID)
    if not ok or not link then return end
    local secs = (tonumber(rollTime) or 60000) / 1000
    LW.Add(Loot.ItemID(link), link, { rollID = rollID, ends = time() + secs + 2 })
end)
FT.On("CANCEL_LOOT_ROLL", function(rollID)
    for _, e in ipairs(LW.list) do if e.rollID == rollID then e.ends = math.min(e.ends, time() + 4) end end
end)
-- master loot: the officer opening the boss sees it too
FT.On("LOOT_READY", function()
    if not (Loot.MasterLoot() and Loot.Recording() and FT.Officers.IsMe() and GetNumLootItems) then return end
    for slot = 1, GetNumLootItems() do
        local ok, link = pcall(GetLootSlotLink, slot)
        local id = ok and Loot.ItemID(link)
        if id then
            local dup = false
            for _, e in ipairs(LW.list) do if e.id == id and time() - e.t < 120 then dup = true end end
            if not dup then LW.Add(id, link, { ends = time() + 90 }) end
        end
    end
end)
FT.On("FT_CALLS_CHANGED", Changed)
FT.On("FT_SHARED_CHANGED", function(kind) if kind == "stars" and #LW.list > 0 then Changed() end end)

-- a practice drop shows it too
local practiceDrop = FT.Practice.Drop
function FT.Practice.Drop(...)
    local d = practiceDrop(...)
    if d and d.itemID then LW.Add(d.itemID, d.link, { practice = true, ends = time() + 45 }) end
    return d
end

-- what officers see: { kind, call, pick, why, sure, waiting, left, held, who, next = { {who, score}, ... } }
function LW.OfficerView(e)
    local kind, role = Lab.StarOf(e.id)
    local v = { kind = kind, role = role, classes = Classes.Of(e.id) }
    if kind ~= "GOLD" then return v end
    local call = Calls.Find(e.id)
    v.call = call
    local who, why, rank, sure = Advisor.Pick(e.id)
    if call then
        v.pick, v.sure = call.pick or who, call.sure
        v.why = call.why or why
        v.waiting = call.status == "waiting"
        v.held = call.held
        v.left = call.deadline and math.max(0, call.deadline - time()) or nil
        v.who = call.status == "called" and call.who or nil
    else
        v.pick, v.why, v.sure = who, why, sure
        local d = Auto.decided[e.id]
        if d and time() - d.t < 3 * 3600 then v.who = d.who end
    end
    v.next = {}
    for _, r in ipairs(rank or {}) do
        if #v.next >= 2 then break end
        if r.who ~= v.pick and not r.excluded then v.next[#v.next + 1] = r end
    end
    return v
end

local function Ord(n)
    if n == 1 then return L["1st"] elseif n == 2 then return L["2nd"] elseif n == 3 then return L["3rd"] end
    return string.format(L["%dth"], n)
end
LW.Ord = Ord

-- what raiders see: { kind, state = "going" / "deciding" / "roll" / "nobody", who, line, mine }
function LW.RaiderView(e)
    local id, me = e.id, D.me
    local kind = Lab.StarOf(id)
    local v = { kind = kind, classes = Classes.Of(id) }
    if kind == "GOLD" then
        local call = Calls.Find(id)
        local d = Auto.decided[id]
        if d and time() - d.t < 3 * 3600 then v.who = d.who end
        if not v.who and call and call.status == "called" then v.who = call.who end
        if not v.who and call and call.status == "waiting" then v.state = "deciding" end
        if not v.who and not v.state then v.who = Auto.Expect(id) end
        if v.who then
            v.state = "going"
            v.line = string.format(L["%s needs, everyone else passes"], v.who)
        elseif v.state == "deciding" then
            v.line = L["The officers are making the call: give it a few seconds."]
        else
            v.state = "nobody"
            v.line = L["Nobody on its list can take it: main spec roll."]
        end
        -- your own line
        if v.who == me then
            v.mine = FT.C("up", L["It's yours: Need on it."])
        elseif not Classes.Fits(me, id) then
            v.mine = string.format(L["It's for %s this time."], Classes.Words(v.classes))
        else
            local _, _, rank = Advisor.Pick(id)
            local pos, n = nil, 0
            for _, r in ipairs(rank or {}) do
                if not r.excluded then
                    n = n + 1
                    if r.who == me then
                        pos = n
                        local up = r.reasons and r.reasons[1]
                        v.mine = string.format(L["You're %s in line"], Ord(n)) .. (up and ("  ·  " .. up) or "")
                    end
                elseif r.who == me then
                    v.mine = string.format(L["Not for you this time: %s"], r.reasons[1] or "")
                end
            end
            if not v.mine then v.mine = L["You're not in line for it."] end
        end
    elseif kind == "SILVER" then
        v.state = "roll"
        v.line = L["Silver: everyone who wants it rolls, main spec first."]
        v.mine = Team.IsWanted(me, id) and L["You marked it: roll Need if it's main spec for you."] or L["Roll Need if it's main spec for you."]
    else
        v.state = "roll"
        v.line = L["No star: main spec over off spec."]
    end
    return v
end

---------------------------------------------------------------------------
-- Raid mats: db.mats = { { t, week, who, id, n, zone, given } }; shared.matsTo[id] = { ts, to, by }
---------------------------------------------------------------------------
local Mats = {}
FT.Mats = Mats

-- crafting materials (the game's Tradeskill and Reagent kinds)
function Mats.Is(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (f and id) then return false end
    local ok, _, _, _, _, _, classID = pcall(f, id)
    return ok and (classID == 7 or classID == 5) or false
end

local function MatsTo() return FT.db.shared.matsTo end

-- where a kind of mat goes: a name, "bank", or nil (not said yet)
function Mats.To(id)
    local m = MatsTo()[id]
    return m and m.to
end

local function SendTo(id, channel, target)
    local m = MatsTo()[id]
    if m then Comm.Send(table.concat({ "N", tostring(m.ts), tostring(id), m.to or "" }, "\t"), channel, target) end
end

local SAMPLE_TO
function Mats.SetTo(id, to)
    if not D.live and SAMPLE_TO then SAMPLE_TO[id] = (to and to ~= "") and to or nil; FT.Fire("FT_MATS_CHANGED") return true end
    if not (id and FT.Officers.IsMe()) then return false end
    local cur = MatsTo()[id]
    local ts = math.max(time(), (cur and cur.ts or 0) + 1)
    MatsTo()[id] = { ts = ts, to = (to and to ~= "") and to or nil, by = Me() }
    if ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = ts end
    SendTo(id, "GUILD")
    FT.Fire("FT_MATS_CHANGED")
    return true
end

Comm.On("N", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts, id = tonumber(f[2]), tonumber(f[3])
    if not (ts and id) then return end
    local cur = MatsTo()[id]
    if cur and cur.ts >= ts then return end
    MatsTo()[id] = { ts = ts, to = (f[4] and f[4] ~= "") and f[4] or nil, by = FT.Roster.Short(sender) }
    FT.Fire("FT_MATS_CHANGED")
end)

local catchMore = Team.CatchUpMore
function Team.CatchUpMore(name, theirStamp)
    if catchMore then catchMore(name, theirStamp) end
    for id, m in pairs(MatsTo()) do if m.ts > theirStamp then SendTo(id, "WHISPER", name) end end
end

-- one mat looted
function Mats.Note(who, id, n, t)
    local list = FT.db.mats
    t = t or time()
    -- the same line heard twice (two copies sending it)
    for i = #list, math.max(1, #list - 20), -1 do
        local m = list[i]
        if m.who == who and m.id == id and math.abs(m.t - t) <= 2 and m.n == n then return end
    end
    local zone = GetInstanceInfo and GetInstanceInfo() or nil
    list[#list + 1] = { t = t, week = Loot.Week(t), who = who, id = id, n = n or 1, zone = zone }
    while #list > 600 do table.remove(list, 1) end
    FT.Fire("FT_MATS_CHANGED")
end

-- the loot lines: "Kragg receives loot: [Lava Core]x2." (each copy writes down what its own raid loots)
local pats
FT.On("CHAT_MSG_LOOT", function(msg)
    if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
    if not (FT.db and Loot.Recording()) then return end
    if not pats then
        pats = {}
        for _, g in ipairs({ "LOOT_ITEM_MULTIPLE", "LOOT_ITEM" }) do
            if type(_G[g]) == "string" then pats[#pats + 1] = { c = Loot.Compile(_G[g]) } end
        end
        for _, g in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF" }) do
            if type(_G[g]) == "string" then pats[#pats + 1] = { c = Loot.Compile(_G[g]), me = true } end
        end
    end
    for _, def in ipairs(pats) do
        local caps = { msg:match(def.c.pat) }
        if #caps > 0 then
            local a = {}
            for k, i in ipairs(def.c.order) do a[i] = caps[k] end
            local who = def.me and Me() or a[1]
            local link = def.me and a[1] or a[2]
            local n = tonumber(def.me and a[2] or a[3]) or 1
            local id = Loot.ItemID(link)
            if id and who and Mats.Is(id) then Mats.Note(FT.Roster.Short(who), id, n) end
            return
        end
    end
end)

-- given: a trade from the holder to where it goes
local traded = Auto.Traded
function Auto.Traded(from, itemID, to)
    local d = traded(from, itemID, to)
    if Mats.Is(itemID) then
        for _, m in ipairs(FT.db.mats) do
            if m.who == from and m.id == itemID and not m.given and time() - m.t < 14 * 86400 then
                m.given = { to = to, t = time() }
            end
        end
        FT.Fire("FT_MATS_CHANGED")
    end
    return d
end

-- officers mark it given by hand (the guild bank, or a trade the addon didn't see)
function Mats.MarkGiven(who, id)
    for _, m in ipairs(Mats.List()) do
        if m.who == who and m.id == id and not m.given then m.given = { to = Mats.Where(id) or "bank", t = time(), by = Me() } end
    end
    FT.Fire("FT_MATS_CHANGED")
end

-- the sample raid's mats: made up, the same every time
local SAMPLE_MATS = { { "Kragg", 17010, 2 }, { "Shivv", 17011, 1 }, { "Mendi", 17010, 1 }, { "Hexxa", 11382, 3 },
    { "Brakk", 17011, 2 }, { "Arrowyn", 17010, 1, true } }
local sampleMats
local function SampleMats()
    if sampleMats then return sampleMats end
    sampleMats = {}
    local t = time() - 2 * 86400
    for i, m in ipairs(SAMPLE_MATS) do
        sampleMats[i] = { t = t + i * 400, week = Loot.Week(t), who = m[1], id = m[2], n = m[3], zone = L["Barrow Deeps"],
            given = m[4] and { to = "Sarge", t = t + 3600 } or nil }
    end
    return sampleMats
end
SAMPLE_TO = { [17010] = "Sarge", [17011] = "Sarge", [11382] = "bank" }

function Mats.List() if D.live then return FT.db.mats end return SampleMats() end
function Mats.Where(id) if D.live then return Mats.To(id) end return SAMPLE_TO[id] end

-- by holder and kind: { who, id, n, given (all given), last, to }
function Mats.Rows(who)
    local by, order = {}, {}
    for _, m in ipairs(Mats.List()) do
        if (not who or m.who == who) and time() - m.t < 21 * 86400 then
            local key = m.who .. ":" .. m.id
            local r = by[key]
            if not r then r = { who = m.who, id = m.id, n = 0, owed = 0, last = m.t }; by[key] = r; order[#order + 1] = key end
            r.n = r.n + m.n
            if not m.given then r.owed = r.owed + m.n end
            r.last = math.max(r.last, m.t)
        end
    end
    local out = {}
    for _, k in ipairs(order) do
        local r = by[k]
        r.to = Mats.Where(r.id)
        out[#out + 1] = r
    end
    table.sort(out, function(a, b)
        if (a.owed > 0) ~= (b.owed > 0) then return a.owed > 0 end
        if a.last ~= b.last then return a.last > b.last end
        return a.who < b.who
    end)
    return out
end

-- "Sarge" or "the guild bank"
function Mats.ToText(to)
    if not to then return FT.C("dim", L["not set yet"]) end
    if to == "bank" then return L["the guild bank"] end
    return FT.Name(to)
end

---------------------------------------------------------------------------
-- Now: what needs an officer. rows: { head } or { text, sub, id, kind, btns = { { label, fn, style } }, act }
---------------------------------------------------------------------------
local Now = {}
FT.Now = Now

local function Undecided()
    local out, seen = {}, {}
    local all = Loot.AllDrops()
    for i = #all, math.max(1, #all - 200), -1 do
        local d = all[i]
        local recent = time() - (d.time or 0) < 14 * 86400
        local count = (not d.practice) or (FT.Test and FT.Test.on) or (d.practice and time() - (d.time or 0) < 8 * 3600)
        if d.itemID and recent and count and not seen[d.itemID] and Star.Undecided(d.itemID) and not Mats.Is(d.itemID) and (Quality(d.itemID) or 0) >= 4 then
            seen[d.itemID] = true
            out[#out + 1] = d
        end
    end
    return out
end
Now.Undecided = Undecided

function Now.Rows()
    local rows, acts = {}, 0
    local function Head(t) rows[#rows + 1] = { head = t } end
    local function Row(r) rows[#rows + 1] = r; if r.act then acts = acts + 1 end end
    Team.Sync()
    Head(L["Needs you"])
    -- close calls
    for i = #Calls.list, 1, -1 do
        local e = Calls.list[i]
        if e.status == "waiting" and time() - e.t < 3 * 3600 then
            local left = e.deadline and math.max(0, e.deadline - time())
            Row({ act = true, id = e.id, kind = e.kind, call = e,
                text = FT.ItemText(e.id) .. "  " .. FT.C("muted", "->") .. "  " .. (e.pick and Lab.Who(e.pick) or "?"),
                sub = (e.held and FT.C("gold", L["Held for you"]) or FT.C("gold", string.format(L["Close call  ·  %d s left"], left or 0)))
                    .. (e.group and ("  ·  " .. string.format(L["Group %d"], e.group)) or "") .. (e.why and ("  ·  " .. e.why) or ""),
                btns = {
                    { L["Approve"], function() Calls.Approve(e.id, e.pick) end, "primary" },
                    { L["Change"], function(self) FT.Pages.calls.PickMenu(self, e.id) end },
                    not e.held and { L["Hold"], function() Calls.Hold(e.id) end } or nil,
                } })
        end
    end
    -- new items: star them in one click
    for _, d in ipairs(Undecided()) do
        local sk = FT.Week.Suggest(d.itemID)
        local wanted = #FT.Week.Wanters(d.itemID)
        Row({ act = true, id = d.itemID,
            text = L["New item:"] .. " " .. FT.ItemText(d.itemID),
            sub = L["Not starred yet"] .. (d.boss and ("  ·  " .. d.boss) or "") .. (wanted > 0 and ("  ·  " .. string.format(L["%d want it"], wanted)) or "")
                .. (sk and ("  ·  " .. L["suggest"] .. " " .. Lab.StarWord(sk)) or ""),
            btns = {
                { L["Gold"], function() Star.Set(d.itemID, "GOLD") end, sk == "GOLD" and "primary" or nil },
                { L["Silver"], function() Star.Set(d.itemID, "SILVER") end, sk == "SILVER" and "primary" or nil },
                { L["None"], function() Star.Set(d.itemID, "NONE") end },
            } })
    end
    -- raiders the addon put on a list
    local names = {}
    for name, p in pairs(FT.db.placed or {}) do
        if not p.ok and time() - p.t < 14 * 86400 then names[#names + 1] = name end
    end
    table.sort(names)
    for _, name in ipairs(names) do
        local p = FT.db.placed[name]
        Row({ act = true, who = name,
            text = L["New raider:"] .. " " .. Lab.Who(name),
            sub = string.format(L["Put at the bottom of %s"], D.roleName[p.role] or p.role or "?"),
            btns = {
                { L["OK"], function() p.ok = true; FT.Fire("FT_NOW_CHANGED") end, "primary" },
                { L["Move"], function() p.ok = true; FT.OpenRaider(name) end },
            } })
    end
    -- mats still not handed over from a past raid week
    local owed = {}
    for _, r in ipairs(Mats.Rows()) do
        if r.owed > 0 and Loot.Week(r.last) < Loot.Week() and r.to then owed[#owed + 1] = r end
    end
    for _, r in ipairs(owed) do
        Row({ act = true, id = r.id,
            text = string.format(L["%s still has %d %s"], Lab.Who(r.who), r.owed, FT.ItemText(r.id)),
            sub = string.format(L["It goes to %s."], Mats.ToText(r.to)),
            btns = { { L["Given"], function() Mats.MarkGiven(r.who, r.id) end } } })
    end
    -- the week's flags (a gold item on the wrong raider, a winner not at the bottom, a spec on another list)
    local inNeeds, info = false, {}
    for _, r in ipairs(FT.Week.Rows()) do
        if r.head then
            inNeeds = r.head == L["Needs an officer"]
            if not inNeeds then info[#info + 1] = r end
        elseif inNeeds then
            if r.fix then
                Row({ act = true, text = r.text, sub = r.sub, btns = { { r.fix[1], r.fix[2] } } })
            end
        else
            info[#info + 1] = r
        end
    end
    if Now.Extra then Now.Extra(Row) end
    if acts == 0 then Row({ text = FT.C("dim", L["Nothing needs you. The addon is handling it."]) }) end
    -- tonight's calls
    local called = {}
    for i = #Calls.list, 1, -1 do
        local e = Calls.list[i]
        if e.status == "called" and time() - e.t < 8 * 3600 then called[#called + 1] = e end
    end
    if #called > 0 then
        Head(L["Called tonight"])
        for _, e in ipairs(called) do
            local how = e.how == "officer" and L["by an officer"] or e.how == "auto" and L["by the advisor, after the wait"] or L["by the advisor"]
            Row({ id = e.id, kind = e.kind, call = e,
                text = FT.ItemText(e.id) .. "  " .. FT.C("muted", "->") .. "  " .. (e.who and Lab.Who(e.who) or FT.C("muted", L["main spec roll"])),
                sub = (e.who and how or (e.kind == "SILVER" and L["Silver: main spec roll"] or L["Nobody it's an upgrade for"]))
                    .. (e.group and ("  ·  " .. string.format(L["Group %d"], e.group)) or "") .. (e.practice and ("  ·  " .. L["practice"]) or ""),
                btns = e.kind == "GOLD" and { { L["Change"], function(self) FT.Pages.calls.PickMenu(self, e.id) end } } or nil })
        end
    end
    -- the week, for reading
    for _, r in ipairs(info) do
        if r.head then Head(r.head) else Row({ text = r.text, sub = r.sub, btns = r.fix and { { r.fix[1], r.fix[2] } } or nil }) end
    end
    return rows, acts
end

-- how many things need an officer (the tab's number; cheap: no week rows)
function Now.Count()
    local n = 0
    for _, e in ipairs(Calls.list) do if e.status == "waiting" and time() - e.t < 3 * 3600 then n = n + 1 end end
    n = n + #Undecided()
    for _, p in pairs(FT.db.placed or {}) do if not p.ok and time() - p.t < 14 * 86400 then n = n + 1 end end
    return n
end

for _, ev in ipairs({ "FT_CALLS_CHANGED", "FT_SHARED_CHANGED", "FT_LOOT_CHANGED", "FT_PLACED", "FT_MATS_CHANGED" }) do
    FT.On(ev, function() FT.Fire("FT_NOW_CHANGED") end)
end

FT.OnFirst("FT_DB_READY", function()
    FT.db.mats = type(FT.db.mats) == "table" and FT.db.mats or {}
    FT.db.shared.matsTo = type(FT.db.shared.matsTo) == "table" and FT.db.shared.matsTo or {}
end)
