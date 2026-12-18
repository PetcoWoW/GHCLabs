-- GHCLabs: loot night's small jobs (Update 20: the calls, the list moves and the mistake catcher are gone with the
-- mug; on master loot the roll card decides, on group loot the game's own Need / Greed):
--   Trades: an item you were given goes to someone else; your copy tells the raid and the guild, and History
--   follows it.
--   Practice: a practice drop (a real item, made-up rolls) shows on your own screen only (the mug's advice and one
--   line saying who took it), and practice mode records non-raid drops too, marked as practice and kept out of the
--   real history.
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data
local Team, Lab, Loot = FT.Team, FT.Lab, FT.Loot

local Auto = {}
FT.Auto = Auto
local Practice = { on = false }
FT.Practice = Practice

local function Me() return FT.Me() end
local function Short(n) return FT.Roster.Short(n) end

local function LinkOf(id, link)
    if link then return link end
    local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, _, lk = pcall(GetInfo, id)
    if ok and lk then return lk end
    return "[" .. (FT.Item(id) or ("#" .. tostring(id))) .. "]"
end
Auto.LinkOf = LinkOf

-- (Update 20) a line for your own chat, practising. The real raid chat lines are the roll card's (its raid warning
-- and its result line, Extra/Logic21.lua) and nothing else.
function Auto.Say(text, practice)
    if text and practice then FT.Print(FT.C("muted", L["Practice, only you see this:"]) .. " " .. text) end
end

-- a practice drop's winner: what it means for them, in your own chat
FT.On("FT_LOOT_CHANGED", function(d)
    if not (d and d.itemID and d.practice and d.winner) or d.practiceSaid then return end
    d.practiceSaid = true
    local small = d.winUp and d.winUp > 0 and d.winUp < FT.Score.SMALL
    Auto.Say(string.format(small and L["%s takes it: a small upgrade, so their Waiting halves."] or L["%s takes it: their Waiting starts again."], d.winner), true)
end)

---------------------------------------------------------------------------
-- Trades: an item you were given goes to someone else; your copy tells the raid and the guild
---------------------------------------------------------------------------
local trade
local function Snap()
    if not trade or not GetTradePlayerItemLink then return end
    trade.items = {}
    for i = 1, 6 do
        local ok, link = pcall(GetTradePlayerItemLink, i)
        local id = ok and Loot.ItemID(link)
        if id then trade.items[#trade.items + 1] = id end
    end
end
FT.On("TRADE_SHOW", function() trade = { who = FT.Roster.UnitKey("NPC"), items = {} } end)
FT.On("TRADE_PLAYER_ITEM_CHANGED", Snap)
FT.On("TRADE_ACCEPT_UPDATE", Snap)

-- someone gave an item away: the drop's new owner
local function Traded(from, itemID, to)
    if not (from and itemID and to) then return end
    local all = Loot.AllDrops()
    for i = #all, math.max(1, #all - 60), -1 do
        local d = all[i]
        if d.itemID == itemID and d.winner == from and FT.Time() - (d.time or 0) < 3 * 3600 then
            d.winner, d.tradedFrom, d.settled = to, from, nil
            d.how = d.how or "trade"
            Loot.Changed(d)
            return d
        end
    end
end
Auto.Traded = Traded

FT.On("UI_INFO_MESSAGE", function(_, msg)
    if not trade or msg ~= ERR_TRADE_COMPLETE then return end
    local t = trade
    trade = nil
    if not t.who then return end
    for _, id in ipairs(t.items or {}) do
        if Traded(Me(), id, t.who) then
            local text = table.concat({ "X", tostring(FT.Time()), tostring(id), t.who }, "\t")
            Comm.Send(text, "RAID")
            Comm.Send(text, "GUILD")
        end
    end
end)
FT.On("TRADE_CLOSED", function() C_Timer.After(1, function() trade = nil end) end)

Comm.On("X", function(f, sender)
    local id, to = tonumber(f[3]), f[4]
    if id and to and to ~= "" then Traded(Short(sender), id, to) end
end)

---------------------------------------------------------------------------
-- Practice
---------------------------------------------------------------------------
function Practice.Set(on)
    Practice.on = on and true or false
    -- (Update 20) the Tonight page and its Clear practice button went: turning practice off clears its drops
    if not Practice.on and FT.Loot.ClearPractice then FT.Loot.ClearPractice() end
    FT.Print(Practice.on and L["practice mode on: drops anywhere are recorded (marked as practice), and greens and blues count as epics. /ghc practice again to stop."] or L["practice mode off: its drops are cleared."])
    FT.Fire("FT_LOOT_CHANGED")
end

local function Pick(t) return t[math.random(#t)] end

-- an item to drop: something from a raid's loot table, else one from your spec's BiS
local function PracticeItem()
    local any = {}
    for _, k in ipairs(D.raidOrder) do
        for _, b in ipairs(D.raidInfo[k] and D.raidInfo[k].bosses or {}) do for _, id in ipairs(b[2]) do any[#any + 1] = id end end
    end
    if #any > 0 then return Pick(any) end
    local lists = FT.BiSData and FT.BiSData.lists[Team.MySpec() or ""]
    local ph = lists and lists[FT.BiSData.phases[1]]
    local ids = {}
    for _, slot in ipairs(FT.BiSData and FT.BiSData.slots or {}) do
        local g = ph and ph[slot]
        if g and g[1] then ids[#ids + 1] = g[1][1] end
    end
    return #ids > 0 and Pick(ids) or nil
end

function Practice.Drop()
    Team.Sync()
    local id = PracticeItem()
    if not id then FT.Print(L["practice: no item to drop."]) return end
    -- who's there: the raiders in the view, five of them besides you
    local names = {}
    for name in pairs(D.players) do if name ~= D.me then names[#names + 1] = name end end
    table.sort(names)
    local rolls, used = {}, {}
    local function Roll(name, state) if not used[name] then used[name] = true; rolls[#rolls + 1] = { name = name, state = state, roll = math.random(1, 100), class = D.players[name] and D.players[name].class } end end
    for _ = 1, 5 do if #names > 0 then Roll(Pick(names), math.random() < 0.6 and "MS" or "OS") end end
    local best
    for _, r in ipairs(rolls) do
        if r.state ~= "PASS" and (not best or (r.state == "MS" and best.state ~= "MS") or (r.state == best.state and r.roll > best.roll)) then best = r end
    end
    if best then best.winner = true end
    local link = LinkOf(id)
    local d = { practice = true, itemID = id, link = link, time = FT.Time(), boss = L["Practice"], zone = L["Practice"], rolls = rolls,
        winner = best and best.name }
    Loot.Add(d)
    return d
end
