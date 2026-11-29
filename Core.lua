-- GHCLabs: a mock-up of the Get Some Help raid loot addon for WoW Forever, with sample data only. It reads nothing
-- from the game's loot, your bags, the raid or other addons, and sends nothing: every raider, item and roll is built
-- in (Data.lua). Its own saved data (GHCLabsDB: the window's place, the look, the text size), its own /ghclabs.
local ADDON, FT = ...

local L = setmetatable({}, { __index = function(_, k) return k end })
FT.L = L

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
FT.VERSION = (GetMeta and GetMeta(ADDON, "Version")) or "dev"
FT.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\media\\"
-- the logo for now: the game's own treasure chest icon (nothing to ship)
FT.LOGO = "Interface\\Icons\\INV_Box_01"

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

function FT.Fire(event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], ...)
        if not ok then geterrorhandler()(err) end
    end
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
}

function FT.C(hex, s)
    return "|cff" .. (FT.HEX[hex] or hex) .. tostring(s) .. "|r"
end

-- the class colours (the game's own), for names
FT.CLASS_HEX = {
    WARRIOR = "c69b6d", PALADIN = "f48cba", HUNTER = "aad372", ROGUE = "fff468", PRIEST = "ffffff",
    SHAMAN = "0070dd", MAGE = "3fc7eb", WARLOCK = "8788ee", DRUID = "ff7c0a",
}

function FT.Name(who)
    local p = FT.Data and FT.Data.players[who]
    if not p then return tostring(who) end
    return "|cff" .. (FT.CLASS_HEX[p.class] or "ffffff") .. who .. "|r"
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
-- Items: the sample book (Data.lua). The items are made up, so the game is never asked about them.
---------------------------------------------------------------------------
function FT.Item(itemID)
    local d = FT.Data and FT.Data.items[itemID]
    if not d then return nil end
    return d.name, d.q or 4, d.icon, nil, nil
end

function FT.QualityHex(q)
    if q == 2 then return "ff1eff00" end
    if q == 3 then return "ff0070dd" end
    if q == 4 then return "ffa335ee" end
    if q == 5 then return "ffff8000" end
    return "ffffffff"
end

function FT.ItemText(itemID)
    local name, quality = FT.Item(itemID)
    if not name then return "|cff5e6673#" .. tostring(itemID) .. "|r" end
    return "|c" .. FT.QualityHex(quality) .. name .. "|r"
end

function FT.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cfff0b90bGHCLabs|r: " .. tostring(msg))
end

---------------------------------------------------------------------------
-- Saved data and start
---------------------------------------------------------------------------
local DEFAULTS = { look = "classic", textSize = 0, font = "condensed", scale = 1 }

FT.On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    GHCLabsDB = type(GHCLabsDB) == "table" and GHCLabsDB or {}
    local db = GHCLabsDB
    db.settings = type(db.settings) == "table" and db.settings or {}
    for k, v in pairs(DEFAULTS) do
        if db.settings[k] == nil then db.settings[k] = v end
    end
    db.frame = type(db.frame) == "table" and db.frame or {}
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
