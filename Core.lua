-- GHCLabs: Get Some Help's raid loot addon for WoW Forever, while its look is decided. Two kinds of data:
-- what it really sees (who runs GHCLabs, every loot roll and who won it, who was at each boss kill: Live/), and
-- sample raiders and items for the screens of the gold system that starts later (Data.lua). Its own saved data
-- (GHCLabsDB), its own /ghc.
local ADDON, FT = ...

local L = setmetatable({}, { __index = function(_, k) return k end })
FT.L = L

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
FT.VERSION = (GetMeta and GetMeta(ADDON, "Version")) or "dev"
-- (Update 2) one plain number for people (2, 2.1, 3...); the build stamp behind it tells copies of the same number
-- apart (the daily data robot releases keep the number), so "up to date" still knows
FT.BUILD = tonumber(GetMeta and GetMeta(ADDON, "X-Build") or "") or 0
FT.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\media\\"
-- the logo (Update 17): the game's own mug (INV_Drink_03), brightened and its dark border trimmed, as Wolf does its wolf
FT.LOGO = FT.MEDIA .. "logo"

-- (v1.10) now, by the game server's clock: a player whose computer clock is off by an hour would otherwise disagree
-- with everyone about "tonight", catch-ups, the launch reset and the bank's ledger
function FT.Time()
    if GetServerTime then
        local ok, t = pcall(GetServerTime)
        if ok and t then return t end
    end
    return time()
end

-- (Update 15) where we are, as GHCLabs sees it: the zone's name, its kind ("raid", "party", "none"...) and size.
-- GHCLabs is for the guild's 10- and 20-player raids: a raid for 40 runs its own loot system outside the addon, so
-- there it's "none" (nothing recorded, no loot calls, no prep checks).
function FT.Instance()
    if not GetInstanceInfo then return nil, "none" end
    local name, kind, _, _, size = GetInstanceInfo()
    if kind == "raid" and tonumber(size) and tonumber(size) >= 40 then return name, "none", size end
    return name, kind, size
end

-- (v1.10) who I am, the way every copy keys me: my first name, or "First Last" when someone else shares my first
-- name (Forever names are first + last: Live/Roster.lua)
function FT.Me()
    if FT.Roster and FT.Roster.Me then return FT.Roster.Me() end
    return (UnitName("player"))
end

---------------------------------------------------------------------------
-- Events: game events and our own ("FT_*") share one dispatcher
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}

function FT.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        if not event:find("^FT_") then pcall(eventFrame.RegisterEvent, eventFrame, event) end
    end
    table.insert(handlers[event], fn)
end

-- the same, but ahead of every handler already there (the live view rebuilds before the pages redraw)
function FT.OnFirst(event, fn)
    FT.On(event, function() end)
    table.insert(handlers[event], 1, fn)
end

-- (v1.11, the guild test) how long our own handlers take: a game event that keeps us busy past one frame goes into
-- the test summary (Extra/UI9.lua), so lag shows up in the files instead of in raiders' complaints
local depth = 0
-- (Update 2) the last few events, kept by name only: an error report carries them, so officers see what led up to it
local recent, rpos = {}, 0
FT.recentEvents = recent
function FT.RecentEvents(n)
    local out = {}
    for i = 0, (n or 8) - 1 do
        local e = recent[((rpos - 1 - i) % 12) + 1]
        if not e then break end
        out[#out + 1] = e
    end
    return out
end
function FT.Fire(event, ...)
    local list = handlers[event]
    if not list then return end
    rpos = rpos % 12 + 1
    recent[rpos] = event
    depth = depth + 1
    for i = 1, #list do
        local ok, err = pcall(list[i], ...)
        if not ok then
            if FT.Rec and FT.Rec.On() then pcall(FT.Rec.Error, event, err) end
            geterrorhandler()(err)
        end
    end
    depth = depth - 1
end

eventFrame:SetScript("OnEvent", function(_, event, ...) FT.Fire(event, ...) end)

-- the shared list widget asks for a search countdown on rows; the Lab never searches
FT.Scanner = {}
function FT.Scanner.LiveTick() return nil end

---------------------------------------------------------------------------
-- Colours and words
---------------------------------------------------------------------------
FT.HEX = {
    text = "eaecef", muted = "848e9c", dim = "5e6673", up = "0ecb81", down = "f6465d",
    accent = "f0b90b", blue = "3b82f6", purple = "a78bfa", orange = "ff9a2e", gold = "e8b923", silver = "c0c6cc",
    -- (Update 4) ink on parchment (UI/Theme.lua fills these in for the chosen look)
    ink = "eaecef", inkSoft = "848e9c", inkHead = "f0b90b", inkUp = "0ecb81", inkDown = "f6465d",
}

function FT.C(hex, s)
    return "|cff" .. (FT.HEX[hex] or hex) .. tostring(s) .. "|r"
end

-- the class colours (the game's own), for names
FT.CLASS_HEX = {
    WARRIOR = "c69b6d", PALADIN = "f48cba", HUNTER = "aad372", ROGUE = "fff468", PRIEST = "ffffff",
    SHAMAN = "0070dd", MAGE = "3fc7eb", WARLOCK = "8788ee", DRUID = "ff7c0a",
}

function FT.Name(who, class)
    local p = FT.Data and FT.Data.players[who]
    local r = FT.db and FT.db.roster and FT.db.roster[who]
    class = class or (p and p.class) or (r and r.class)
    if not class then return tostring(who) end
    return "|cff" .. (FT.CLASS_HEX[class] or "ffffff") .. tostring(who) .. "|r"
end

-- the badges' words and colours: the star an item carries, and what a raider answered
FT.SIGNAL_COLORS = { GOLD = "gold", SILVER = "silver", NONE = "dim", MS = "up", OS = "blue", PASS = "dim", WANT = "gold" }
local WORDS = { GOLD = "GOLD", SILVER = "SILVER", NONE = "ROLL", MS = "MAIN SPEC", OS = "OFF SPEC", PASS = "PASS", WANT = "WANTS IT" }
function FT.SignalText(kind) return WORDS[kind] or kind end

-- "3 days ago" / "today"
function FT.Ago(days)
    if not days then return "" end
    if days == 0 then return L["today"] end
    if days == 1 then return L["yesterday"] end
    if days < 14 then return string.format(L["%d days ago"], days) end
    return string.format(L["%d weeks ago"], math.floor(days / 7))
end

---------------------------------------------------------------------------
-- Items: the sample book (Data.lua) first (made up: the game is never asked about them), then the game's own
---------------------------------------------------------------------------
local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
function FT.Item(itemID)
    local d = FT.Data and FT.Data.items[itemID]
    if d and d.name and d.icon then return d.name, d.q or 4, d.icon, nil, nil end
    -- a stand-in item (Data/Extra2.lua): our name, the game's icon and quality when it knows the item
    if d and d.name then
        local q, icon
        if GetInfo then
            local ok, _, _, gq, _, _, _, _, _, _, ic = pcall(GetInfo, itemID)
            if ok then q, icon = gq, ic end
        end
        if not icon and GetItemInfoInstant then
            local ok, _, _, _, _, ic = pcall(GetItemInfoInstant, itemID)
            if ok then icon = ic end
        end
        return d.name, q or d.q or 4, icon, nil, nil
    end
    if not itemID then return nil end
    local name, link, quality, icon
    if GetInfo then
        local ok, n, lk, q, _, _, _, _, _, _, ic = pcall(GetInfo, itemID)
        if ok then name, link, quality, icon = n, lk, q, ic end
    end
    -- the BiS robot's book (Data/BiS.lua): the name, quality and icon before the game has loaded the item
    local b = FT.BiSData and FT.BiSData.items[itemID]
    if b then
        name = name or (b[1] ~= "" and b[1] or nil)
        quality = quality or b[2]
        icon = icon or (b[5] ~= "" and ("Interface\\Icons\\" .. b[5]) or nil)
    end
    if not icon and GetItemInfoInstant then
        local ok, _, _, _, _, ic = pcall(GetItemInfoInstant, itemID)
        if ok then icon = ic end
    end
    return name, quality, icon, nil, link
end

-- a real item from its link: the name in its quality colour, even before the game has loaded the item
function FT.LinkText(link)
    if not link then return "?" end
    local hex, name = tostring(link):match("|c(%x%x%x%x%x%x%x%x)|H.-|h%[(.-)%]|h")
    if name then return "|c" .. hex .. name .. "|r" end
    local id = tonumber(tostring(link):match("item:(%d+)"))
    return id and FT.ItemText(id) or tostring(link)
end

-- "5 min ago", "3 h ago", "2 days ago" from a time
function FT.AgoTime(t)
    if not t then return "" end
    local s = FT.Time() - t
    if s < 120 then return FT.L["just now"] end
    if s < 3600 then return string.format(FT.L["%d min ago"], math.floor(s / 60)) end
    if s < 86400 then return string.format(FT.L["%d h ago"], math.floor(s / 3600)) end
    return FT.Ago(math.floor(s / 86400))
end

function FT.QualityHex(q)
    if q == 2 then return "ff1eff00" end
    if q == 3 then return "ff0070dd" end
    if q == 4 then return "ffa335ee" end
    if q == 5 then return "ffff8000" end
    return "ffffffff"
end

-- items the game hadn't loaded when we drew them: when it has, the open page draws again (FT_ITEMS_LOADED)
local waiting, firing = {}, false
function FT.ItemText(itemID)
    local name, quality = FT.Item(itemID)
    if not name then
        if itemID then
            waiting[itemID] = true
            if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
        end
        return "|cff5e6673#" .. tostring(itemID) .. "|r"
    end
    return "|c" .. FT.QualityHex(quality) .. name .. "|r"
end

function FT.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cfff0b90bGHCLabs|r: " .. tostring(msg))
end

---------------------------------------------------------------------------
-- Saved data and start
---------------------------------------------------------------------------
local DEFAULTS = { look = "cozy", textSize = 0, font = "condensed", scale = 1 }

FT.On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    GHCLabsDB = type(GHCLabsDB) == "table" and GHCLabsDB or {}
    local db = GHCLabsDB
    db.settings = type(db.settings) == "table" and db.settings or {}
    for k, v in pairs(DEFAULTS) do
        if db.settings[k] == nil then db.settings[k] = v end
    end
    -- v0.4: everyone moves to the new cozy look once (the old default was classic)
    if not db.settings.cozyOnce then db.settings.cozyOnce = true; db.settings.look = "cozy" end
    -- Update 4: whoever is on Cozy (the old default) moves to Cozy classic once; Classic and Dark were picked, they stay
    if not db.settings.parchOnce then db.settings.parchOnce = true end
    -- Update 4.1: Cozy is the default again (Jay: the paper was too harsh); whoever Update 4 moved goes back, once.
    -- Cozy classic stays in Settings for whoever picks it after this.
    if not db.settings.cozyAgain then
        db.settings.cozyAgain = true
        if db.settings.look == "parchment" then db.settings.look = "cozy" end
    end
    db.frame = type(db.frame) == "table" and db.frame or {}
    -- what the addon has seen for real: who runs it, what dropped and who got it, who was at each kill
    db.roster = type(db.roster) == "table" and db.roster or {}
    db.drops = type(db.drops) == "table" and db.drops or {}
    db.kills = type(db.kills) == "table" and db.kills or {}
    -- what officers set and everyone shares: raid times, BiS picks (Live/Share.lua)
    db.shared = type(db.shared) == "table" and db.shared or {}
    db.shared.picks = type(db.shared.picks) == "table" and db.shared.picks or {}
    db.shared.stamp = tonumber(db.shared.stamp) or 0
    -- v0.5: the role lists (since Update 20 only who the raiders are) and each raid's resist target (officers), and
    -- everyone's prep (Extra/Logic1-2)
    db.shared.lists = type(db.shared.lists) == "table" and db.shared.lists or {}
    db.shared.prep = type(db.shared.prep) == "table" and db.shared.prep or {}
    db.ready = type(db.ready) == "table" and db.ready or {}
    -- v0.8: everyone's gear as their copy shares it (the gold advisor, Extra/Logic4)
    db.gear = type(db.gear) == "table" and db.gear or {}
    -- v0.9: the raid's memory (Extra/Logic5): boss-kill numbers, ready-check prep, bags an officer asked for
    db.perf = type(db.perf) == "table" and db.perf or {}
    db.prepLog = type(db.prepLog) == "table" and db.prepLog or {}
    db.bags = type(db.bags) == "table" and db.bags or {}
    -- v1.0: the officers, raiders the addon put on a list
    db.shared.officers = type(db.shared.officers) == "table" and db.shared.officers or { ts = 0, names = {} }
    db.placed = type(db.placed) == "table" and db.placed or {}
    -- (Update 20) what the features that went kept: gone from the saved file (the stars, wishlists, the calls' Why
    -- and scorecard, trades owed, soft reserves, the night pause, gold moves, the advisor's on/off, the leaderboard)
    db.wants, db.explain, db.owes, db.fair, db.softres, db.advStats, db.ups, db.pause = nil, nil, nil, nil, nil, nil, nil, nil
    db.shared.stars, db.shared.ops, db.shared.advisor, db.shared.softres = nil, nil, nil, nil
    -- (Update 21, Jay, Dec 24: delete what nobody uses) the guild bank, Raid mats, Raid-Helper's links, the comp
    -- planner's rosters and presets, the guild test's summary, feedback and error copies, the launch reset's notes
    db.bank, db.mats, db.feedback, db.rhSaid, db.testFrom = nil, nil, nil, nil, nil
    db.shared.bank, db.shared.matsTo, db.shared.presets, db.shared.rosters, db.shared.dlinks, db.shared.event = nil, nil, nil, nil, nil, nil
    -- (Update 21) and the loot score's weights, with the score
    db.shared.scoreWeights = nil
    GHCLabsDB.testlog = nil
    FT.db, FT.S = db, db.settings
    FT.Fire("FT_DB_READY")
end)

SLASH_GHCLABS1 = "/ghclabs"
SLASH_GHCLABS2 = "/ghc"
SlashCmdList["GHCLABS"] = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "reset" then
        if FT.db then FT.db.frame = {} end
        if FT.ResetWindow then FT.ResetWindow() end
        FT.Print(L["window put back in the middle."])
        return
    end
    if FT.Toggle then FT.Toggle(msg ~= "" and msg or nil) end
end

-- the game has loaded an item we drew as a number: draw the open page again (once, a moment later)
FT.On("GET_ITEM_INFO_RECEIVED", function(itemID)
    if not (itemID and waiting[itemID]) then return end
    waiting[itemID] = nil
    if firing then return end
    firing = true
    C_Timer.After(0.3, function() firing = false; FT.Fire("FT_ITEMS_LOADED") end)
end)
