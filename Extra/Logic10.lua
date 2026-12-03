-- GHCLabs: the test mode. One button (or /ghc test) and every screen fills with the made-up raid: names, parses,
-- gear, bags, consumables, the roster, raid mats and the bank. Then play a scene - a gold drop, a close call, a
-- new item, three drops at once, a ready check, a boss kill, a new raider, a 10-man split - or a whole raid night
-- in about two minutes. Officers can switch between what officers and raiders see.
-- Sealed: nothing goes to the guild or the raid (raid chat lines print only for you), and End test puts every bit
-- of your real data back as it was (even after a /reload in the middle of one).
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data
local Team, Lab, Loot = FT.Team, FT.Lab, FT.Loot
local Calls, Auto, LW, Star = FT.Calls, FT.Auto, FT.LootWin, FT.StarIt

local Test = { on = false }
FT.Test = Test

local function Copy(t, seen)
    if type(t) ~= "table" then return t end
    seen = seen or {}
    if seen[t] then return seen[t] end
    local o = {}
    seen[t] = o
    for k, v in pairs(t) do o[Copy(k, seen)] = Copy(v, seen) end
    return o
end

-- what stays as it is (your settings, window places) and what the test may change and gets back
local KEEP = { settings = true, frame = true, lootPos = true, testSnap = true, told = true }

local function Snapshot()
    local s = {}
    for k, v in pairs(FT.db) do if not KEEP[k] then s[k] = Copy(v) end end
    return s
end

local function Restore(s)
    for k in pairs(FT.db) do if not KEEP[k] then FT.db[k] = nil end end
    for k, v in pairs(s) do FT.db[k] = v end
    FT.db.testSnap = nil
end

---------------------------------------------------------------------------
-- Sealed: no messages, no raid chat, the sample view
---------------------------------------------------------------------------
local send = Comm.Send
function Comm.Send(...)
    if Test.on then return end
    return send(...)
end
local say = Auto.Say
function Auto.Say(text, practice)
    if Test.on then
        if text then FT.Print(FT.C("orange", L["Test:"]) .. " " .. FT.C("muted", L["raid chat would say"]) .. " " .. text) end
        return
    end
    return say(text, practice)
end
local live = Team.Live
function Team.Live(...)
    if Test.on then return false end
    return live(...)
end

-- the sample book as it was (scenes add a raider, officers star items)
local book
local function SaveBook()
    local S = FT.Sample
    book = { lists = {}, players = {}, items = {}, wants = {} }
    for k, v in pairs(S.lists) do book.lists[k] = Copy(v) end
    for k, v in pairs(S.players) do book.players[k] = v end
    for id, it in pairs(S.items) do book.items[id] = { star = it.star, role = it.role, classes = it.classes } end
    for k, v in pairs(S.wants) do book.wants[k] = Copy(v) end
end
local function RestoreBook()
    if not book then return end
    local S = FT.Sample
    for k in pairs(S.lists) do S.lists[k] = nil end
    for k, v in pairs(book.lists) do S.lists[k] = v end
    for k in pairs(S.players) do if not book.players[k] then S.players[k] = nil end end
    for id, it in pairs(S.items) do
        local b = book.items[id]
        if b then it.star, it.role, it.classes = b.star, b.role, b.classes end
    end
    for k in pairs(S.wants) do S.wants[k] = nil end
    for k, v in pairs(book.wants) do S.wants[k] = v end
    book = nil
end

local token = 0
local function After(sec, fn)
    local my = token
    C_Timer.After(sec, function() if Test.on and token == my then fn() end end)
end

local function Refresh()
    Loot.dirty = true
    Team.Dirty()
    Team.Sync(true)
    if FT.RefreshAll then FT.RefreshAll() end
    FT.Fire("FT_TEST_CHANGED")
end

-- a full guild's worth of data for the squares the sample book doesn't fill, all inside FT.db (End test puts the
-- real data back): raid times, your spot before the last raid, the last raid's drops, the leaderboard's
-- highlights, the advisor's scorecard, two made officers, raid mats
local LAST_RAID = {
    { 19321, "Ironhide", "Amethrax" }, { 19325, "Thornak", "Amethrax" }, { 13142, "Brakk", "Amethrax" },
    { 272438, "Hexxa", "Khalith the Dreadspinner" }, { 226945, "Faithe", "Khalith the Dreadspinner" },
    { 13340, "Arrowyn", "Khalith the Dreadspinner" }, { 12590, "Shivv", "Deepscar Matriarch" },
    { 15063, "Nightshiv", "Deepscar Matriarch" }, { 22403, "Sparkwyn", "Deepscar Matriarch" },
    { 226829, "Kragg", "Ravus and Darlissa" }, { 19108, "Umbra", "Ravus and Darlissa" },
    { 13360, "Bloomz", "Elder Tangleclaw" }, { 6622, "Bladewyn", "Sonya Darkhallow" },
}
local function Fill()
    local now = FT.Time()
    local sh = FT.db.shared
    -- raid times: Tuesday and Thursday, 7 pm your time, Barrow Deeps
    sh.schedule = { ts = now, by = "Test", slots = { FT.Share.ToUTC(3, 19, 0), FT.Share.ToUTC(5, 19, 0) }, raid = L["Barrow Deeps"], size = 10 }
    -- two officers made in the addon
    sh.officers = { ts = now, names = { "Hexxa", "Mendi" } }
    -- your spot when you walked into the last raid: two further back
    Team.Sync(true)
    local pl = D.players[D.me] or {}
    local last = now - 6 * 86400
    if FT.Feature("lines") then FT.db.spot = { day = date("%Y-%m-%d", last), place = Lab.Place(D.me) + 2, role = pl.role }
    else FT.db.spot = { day = date("%Y-%m-%d", last), place = FT.Factors.Mine(D.me).total - 4, role = "points" } end
    -- the last raid's drops, and who got them (only these: your real ones come back with End test)
    FT.db.drops = {}
    for i, x in ipairs(LAST_RAID) do
        local t = last + i * 420
        local d = { kind = "raid", itemID = x[1], link = nil, winner = x[2], time = t, boss = L[x[3]], zone = L["Barrow Deeps"],
            rolls = { { name = x[2], state = 0, roll = 40 + (i * 7) % 59 } }, settled = true, noExpect = true, test = true,
            key = "test:last:" .. i, week = Loot.Week(t) }
        local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        local ok, _, lk = pcall(GetInfo, x[1])
        d.link = ok and lk or ("[" .. (FT.Item(x[1]) or ("#" .. x[1])) .. "]")
        Loot.Add(d)
    end
    -- your calls (Loot > My loot): every purple of the raids' loot you'd have been in the running for, scored
    -- as the addon scores it, over the last two raid weeks (the winner is the addon's pick)
    FT.db.explain = {}
    local n = 0
    local loot = {}
    for _, key in ipairs(D.raidOrder) do for _, boss in ipairs(FT.Sample.raidInfo[key].bosses or {}) do loot[#loot + 1] = boss end end
    for b, boss in ipairs(loot) do
        for j, id in ipairs(boss[2]) do
            local ok, rank = pcall(FT.Advisor.Rank, id)
            local top = ok and rank and rank[1]
            if top and not top.excluded then
                local mine
                for _, r in ipairs(rank) do if r.who == D.me then mine = r end end
                if mine and not mine.excluded then
                    n = n + 1
                    FT.db.explain[id] = { id = id, winner = top.who, winTotal = top.total, winPoints = top.points or {},
                        myTotal = mine.total, myPoints = mine.points or {}, t = last - (n % 2) * 7 * 86400 + b * 420 + j * 60 }
                end
            end
        end
    end
    -- the leaderboard's biggest upgrades this week
    FT.db.ups = { { t = now - 2 * 86400, who = "Hexxa", id = 272438, up = 31 }, { t = now - 2 * 86400, who = "Ironhide", id = 19321, up = 24 },
        { t = now - 86400, who = "Shivv", id = 12590, up = 19 } }
    -- the advisor's scorecard: officers kept 23 of its 25 calls
    FT.db.advStats = { agree = 23, changed = 2, recent = { false, false, true, false, false, false, false, false },
        notes = { { t = now - 6 * 86400, id = 19321, pick = "Brakk", who = "Ironhide", note = "Brakk is swapping to DPS" },
            { t = now - 13 * 86400, id = 6622, pick = "Kragg", who = "Bladewyn", note = "Kragg already has a better one" } } }
    -- raid mats looted, waiting to be handed over
    FT.db.mats = {}
    for i, m in ipairs({ { "Gutsnare", 12809, 2 }, { "Bloomz", 7076, 4 }, { "Brakk", 12360, 1 }, { "Totemz", 7078, 3 }, { "Kragg", 12803, 5 } }) do
        FT.Mats.Note(m[1], m[2], m[3], last + i * 300)
    end
    Loot.dirty = true
end
Test.Fill = Fill

-- your raid prep in test mode: your spec's list, two things short
local prepMine = FT.Prep.Mine
function FT.Prep.Mine(key)
    if not Test.on then return prepMine(key) end
    local p = D.players[D.me] or {}
    local out = { key = key or "bd", items = {} }
    for i, c in ipairs(FT.PREP.ForSpec(p.slug or "")) do
        local short = (i == 2 or i == 5)
        out.items[#out.items + 1] = { id = c.id, need = c.need, have = short and math.max(0, c.need - 2) or c.need, kind = c.kind }
    end
    local done = 0
    for _, it in ipairs(out.items) do if it.have >= it.need then done = done + 1 end end
    out.done, out.total = done, #out.items
    return out
end

function Test.CanStart()
    if InCombatLockdown and InCombatLockdown() then return false, L["Not during a fight."] end
    local _, kind = GetInstanceInfo and GetInstanceInfo()
    if kind == "raid" then return false, L["Not inside a raid: the real loot calls need the addon."] end
    return true
end

function Test.Start()
    if Test.on then return true end
    local ok, why = Test.CanStart()
    if not ok then FT.Print(why) return false end
    Test.snap = Snapshot()
    FT.db.testSnap = Test.snap
    Test.calls, Test.decided = Calls.list, Auto.decided
    Calls.list = {}
    Test.view = FT.state.tools
    SaveBook()
    Test.on = true
    token = token + 1
    LW.Clear()
    local ok, err = pcall(Fill)
    if not ok then geterrorhandler()(err) end
    Refresh()
    FT.Print(FT.C("orange", L["Test mode on."]) .. " " .. L["Made-up raiders on every screen. Nothing you do reaches anyone; End test puts everything back."])
    return true
end

function Test.Stop()
    if not Test.on then return end
    Test.on = false
    token = token + 1
    FT.Here.test = nil
    FT.Modes.testOpen = false
    Restore(Test.snap)
    Test.snap = nil
    Calls.list = Test.calls or {}
    for k in pairs(Auto.decided) do Auto.decided[k] = nil end
    for k, v in pairs(Test.decided or {}) do Auto.decided[k] = v end
    RestoreBook()
    FT.RaidRoster.ResetSample()
    LW.Clear()
    if FT.Officers.IsMe() and FT.SetView then FT.state.tools = Test.view ~= false end
    Refresh()
    FT.Print(L["Test mode off: everything is back as it was."])
end

function Test.Toggle() if Test.on then Test.Stop() else Test.Start() end end

-- a /reload in the middle of a test: the real data comes back first thing
FT.OnFirst("FT_DB_READY", function()
    if type(FT.db.testSnap) == "table" then Restore(FT.db.testSnap) end
end)

-- officers: what officers see, or what raiders see
function Test.SetView(v)
    if not FT.Officers.IsMe() then return end
    FT.SetView(v)
    FT.Fire("FT_TEST_CHANGED")
    FT.Fire("FT_LOOTWIN")
end

---------------------------------------------------------------------------
-- Made-up data for the squares the sample book doesn't fill
---------------------------------------------------------------------------
local function Hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
    return h
end

-- everyone's prep for the next raid (officers' board)
local board = FT.Prep.Board
function FT.Prep.Board(...)
    if D.live then return board(...) end
    local out = {}
    for name, p in pairs(D.players) do
        local items = FT.PREP.ForSpec(p.slug or "")
        local total = #items + 1
        local h = Hash(name .. "prep")
        local done = math.max(0, total - (h % 4 == 0 and 2 or (h % 3 == 0 and 1 or 0)))
        local missing = {}
        for i = done + 1, total do
            local it = items[i - 1] or items[1]
            if it then missing[#missing + 1] = { it.id, it.need or 1 } end
        end
        out[#out + 1] = { name = name, r = { ts = FT.Time() - 3600, key = "sample", done = done, total = total, missing = missing } }
    end
    table.sort(out, function(a, b)
        local ra, rb = a.r.done / a.r.total, b.r.done / b.r.total
        if ra ~= rb then return ra < rb end
        return a.name < b.name
    end)
    return out, "sample"
end

-- bags (an officer asked): their gear's next-best pieces and a few consumables
function FT.Bags.Sample(who)
    local g = FT.Advisor.Gear(who)
    local ids = {}
    for _, id in pairs(g and g.slots or {}) do if #ids < 8 then ids[#ids + 1] = id end end
    local p = D.players[who]
    for _, c in ipairs(FT.PREP.ForSpec(p and p.slug or "")) do if #ids < 14 then ids[#ids + 1] = c.id end end
    table.sort(ids)
    return { ts = FT.Time() - 1800, ids = ids, sample = true }
end

-- Now: a couple of made-up flags
FT.Now.Extra = function(Row)
    if D.live then return end
    local item = 19019
    Row({ act = true, text = string.format(L["%s won %s and isn't at the bottom of %s yet."], FT.Name("Bladewyn"), FT.ItemText(item), D.roleName.phys),
        sub = L["No officer's copy was in the raid to move them."],
        btns = { { L["To the bottom"], function() FT.Pages.olists.Move("Bladewyn", "phys", 999); FT.Print(L["Test: Bladewyn moved to the bottom."]); FT.Fire("FT_NOW_CHANGED") end } } })
end

---------------------------------------------------------------------------
-- The scenes
---------------------------------------------------------------------------
local function Say(text) FT.Print(FT.C("orange", L["Test:"]) .. " " .. text) end

local function Link(id)
    local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, _, lk = pcall(GetInfo, id)
    if ok and lk then return lk end
    return "[" .. (FT.Item(id) or ("#" .. id)) .. "]"
end

-- the sample book's items of a kind, sorted (gold: sure = the advisor is clear on it)
local function Items(kind, sure)
    local out = {}
    for id, it in pairs(FT.Sample.items) do
        if it.star == kind then
            if sure == nil then out[#out + 1] = id
            else
                local who, _, _, s = FT.Advisor.Pick(id)
                if who and (s and true or false) == sure then out[#out + 1] = id end
            end
        end
    end
    table.sort(out)
    return out
end

local used = {}
local function Fresh(list)
    for _, id in ipairs(list) do if not used[id] then used[id] = true return id end end
    for k in pairs(used) do used[k] = nil end
    return list[1]
end

-- an item nobody has starred: a stand-in raid's (Data/Extra2.lua)
local function NewItem()
    local ids = {}
    for _, r in pairs(FT.OLDLOOT or {}) do
        if type(r) == "table" and r.bosses then
            for _, b in ipairs(r.bosses) do for _, id in ipairs(b[3] or {}) do
                if Star.Undecided(id) and not FT.Sample.items[id] then ids[#ids + 1] = id end
            end end
        end
    end
    table.sort(ids)
    return Fresh(ids)
end

-- one drop: the record, the call (officers' advisor), the loot window
local function Drop(id, opts)
    if not id then return end
    opts = opts or {}
    local link = Link(id)
    local d = { practice = true, test = true, itemID = id, link = link, time = FT.Time(), boss = opts.boss or L["Test boss"],
        zone = L["Test"], rolls = {} }
    Loot.Add(d)
    if Lab.StarOf(id) then Calls.Open(id, link, true, { close = opts.close, group = opts.group }) end
    LW.Add(id, link, { test = true, ends = FT.Time() + (opts.secs or 60), group = opts.group })
    return d
end

local SCENES = {}
Test.SCENES = SCENES

function SCENES.gold()
    local id = Fresh(Items("GOLD", true))
    if not id then id = Fresh(Items("GOLD")) end
    Say(L["an epic drops. A clear pick goes out at once: officers see who and why, and can Change it until the roll ends; raiders see who should Need, or click Not for me."])
    Drop(id)
end

-- a close call: the two biggest upgrades are too close, so they roll off
function SCENES.close()
    local id = Fresh(Items("GOLD", true)) or Fresh(Items("GOLD"))
    Say(L["an epic two raiders gain almost the same from: it waits for an officer to pick. Nobody does: those two roll Need, everyone else passes."])
    FT.Advisor.testRoll = true
    Drop(id)
    After(2, function() FT.Advisor.testRoll = nil end)
end

function SCENES.silver()
    local id = Fresh(Items("SILVER"))
    Say(L["a blue drops: main spec roll. Nothing for officers to do."])
    Drop(id)
end

function SCENES.three()
    Say(L["three items drop off one boss: the loot window stacks them (1 of 3)."])
    Drop(Fresh(Items("GOLD", true)) or Fresh(Items("GOLD")))
    Drop(Fresh(Items("SILVER")))
    Drop(Fresh(Items("GOLD")))
end

-- nobody needs it: the raid's enchanter disenchants it
function SCENES.pass()
    local ids = {}
    for id, it in pairs(FT.Sample.items) do if it.star ~= "GOLD" then ids[#ids + 1] = id end end
    table.sort(ids)
    local id = Fresh(ids)
    Say(L["an item drops and everyone passes: the raid's enchanter (Officer, Roster, Raid role) is asked to disenchant it, and the Loot log writes it down."])
    local d = { practice = true, test = true, itemID = id, link = Link(id), time = FT.Time(), boss = L["Test boss"], zone = L["Test"], rolls = {}, allPassed = true }
    Loot.Add(d)
end

function SCENES.ready()
    local rows = FT.Prep.Board()
    local ready, short = 0, {}
    for _, b in ipairs(rows) do
        if b.r.done >= b.r.total then ready = ready + 1
        else short[#short + 1] = FT.Name(b.name, D.players[b.name] and D.players[b.name].class) .. FT.C("dim", string.format(" (%d of %d)", b.r.done, b.r.total)) end
    end
    Say(string.format(L["ready check. %d of %d came prepared."], ready, #rows) .. (#short > 0 and (" " .. L["Short:"] .. " " .. table.concat(short, ", ", 1, math.min(#short, 6))) or "") .. " " .. L["Nobody is told off; it quietly counts toward standing."])
    FT.Fire("FT_READY_CHANGED")
end

function SCENES.boss()
    local info = FT.Sample.raidInfo.bd
    local boss = info.bosses[1 + Hash(tostring(FT.Time())) % #info.bosses][1]
    local function Top(kind)
        local rows = FT.Board.Rows("bd", kind, boss)
        local t = {}
        for i = 1, math.min(3, #rows) do t[i] = FT.Name(rows[i].name) .. " " .. FT.Board.Text(rows[i].parse) end
        return table.concat(t, ", ")
    end
    Say(string.format(L["%s is down. Best damage: %s. Best healing: %s. The Leaderboard tab has it all."], boss, Top("dps"), Top("hps")))
end

-- two 10-man groups: each calls its own loot, only for who's in it
function SCENES.split()
    local R = FT.RaidRoster
    local function Set(k)
        local set = {}
        for _, n in ipairs(R.Members(k, "bd")) do set[n] = true end
        return set, R.Leads(k, "bd")
    end
    local g1, l1 = Set(1)
    Say(string.format(L["two 10-man groups. Group 1 (with %s) gets a drop: only its raiders are in line."], table.concat(l1, ", ")))
    FT.Here.test = g1
    Drop(Fresh(Items("GOLD", true)) or Fresh(Items("GOLD")), { group = 1 })
    After(8, function()
        local g2, l2 = Set(2)
        Say(string.format(L["Group 2 (with %s) gets one too: its own officer decides, from its own raiders. Gold won in either group sends you to the bottom of the shared list."], table.concat(l2, ", ")))
        FT.Here.test = g2
        Drop(Fresh(Items("GOLD")), { group = 2 })
        After(10, function() FT.Here.test = nil end)
    end)
end

-- a pug Onyxia: soft reserves instead of gold calls
function SCENES.pugs()
    local ids = Items("GOLD")
    local a, b = ids[1], ids[2]
    local list = {}
    if a then list[a] = { "Kragg", "Shivv" } end
    if b then list[b] = { "Hexxa" } end
    FT.db.softres = { ts = FT.Time(), list = list }
    FT.Fire("FT_SOFTRES_CHANGED")
    FT.Modes.testOpen = true
    Say(L["a pug raid (someone from outside the guild joined): no gold calls. Officers pasted softres.it's soft reserves; the loot window tells everyone who may roll."])
    if a then LW.Add(a, Link(a), { test = true, ends = FT.Time() + 40 }) end
    if b then LW.Add(b, Link(b), { test = true, ends = FT.Time() + 40 }) end
    After(30, function() FT.Modes.testOpen = false end)
end

function SCENES.fix()
    Say(L["when something goes wrong (a gold winner not at the bottom, gold on the wrong raider, mats not handed in), one line shows at the top of the Officer tab with a button to fix it. Nothing wrong: nothing shows."])
    if FT.Officers.IsMe() then FT.Show("oroster") end
end

function SCENES.mats()
    local list = FT.Mats.List()
    local ids = { 17010, 17011 }
    local who = { "Kragg", "Totemz" }
    for i = 1, 2 do list[#list + 1] = { t = FT.Time(), week = Loot.Week(), who = who[i], id = ids[i], n = i, zone = L["Test"] } end
    FT.Fire("FT_MATS_CHANGED")
    Say(L["two raiders loot crafting mats. They show on Officer, Bank, and on each raider's own profile until they hand them over."])
end

-- a whole raid night, about two and a half minutes
function Test.Night()
    if not Test.on and not Test.Start() then return end
    token = token + 1
    Say(L["a whole raid night. Watch the loot window and chat."])
    local steps = { { 1, "ready" }, { 8, "boss" }, { 12, "gold" }, { 70, "silver" }, { 80, "three" }, { 92, "pass" }, { 100, "mats" }, { 108, "split" }, { 132, "pugs" } }
    for _, s in ipairs(steps) do After(s[1], function() SCENES[s[2]]() end) end
    After(165, function()
        Say(L["that's the night. Loot, Past nights has every drop and the Loot log every decision. Leaving the raid, each raider gets one line:"])
        FT.Calls.NightLine(true)
    end)
end

-- every screen, one at a time, with a line on what it's for
local TOUR = {
    { "home", L["Me: your spot in line, what changed since last raid, the next raid, what to bring."] },
    { "bring", L["Me, Bring: what to bring, ticked off from your bags."] },
    { "bis", L["Me, BiS: your spec's best items."] },
    { "tonight", L["Loot, Tonight: on a raid night, every drop and who got it."] },
    { "history", L["Loot, Past nights: every drop and every decision."] },
    { "rules", L["Loot, Rules: the whole system in a few lines."] },
    { "lists", L["Raid, Lines: front of the line first. Win an epic, go to the back."] },
    { "roster", L["Raid, Roster: who's in which group for each raid."] },
    { "board", L["Leaderboard: this week's highlights and the best parses."] },
    { "oroster", L["Officer, Roster: set the groups. Suggest groups does it in one click."], true },
    { "people", L["Officer, People: who the officers are. Make officer is on every row."], true },
    { "bank", L["Loot, Guild bank: the gold, who gave, projects, the BoEs the guild sells, and the whole ledger."], false },
    { "settings", L["Settings: the look, text size, the loot window, and (officers) the advisor's recipe."] },
}
function Test.Tour()
    if not Test.on and not Test.Start() then return end
    token = token + 1
    local t = 0
    for _, step in ipairs(TOUR) do
        if not step[3] or Lab.Officer() then
            After(t, function() FT.Show(step[1]); Say(step[2]) end)
            t = t + 5
        end
    end
    After(t, function() Say(L["that's every screen. Play a scene, or End test."]) end)
end
Test.TOUR = TOUR

function Test.Play(scene)
    if not Test.on and not Test.Start() then return end
    if SCENES[scene] then SCENES[scene]() end
end

-- /ghc test
local slash = SlashCmdList["GHCLABS"]
SlashCmdList["GHCLABS"] = function(msg)
    local m = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if m == "test" then
        if FT.Show then FT.Show() end
        if FT.TestPanel then FT.TestPanel.Show() end
        return
    end
    if m == "test off" or m == "test end" then Test.Stop() return end
    if m == "comms" or m == "msg" then FT.MessageCheck.Show() return end
    if m == "practice" then FT.Practice.Set(not FT.Practice.on) return end
    if m == "talents" then if FT.Pages.talents and FT.Pages.talents.Report then FT.Pages.talents.Report() end return end
    return slash(msg)
end
