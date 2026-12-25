-- GHCLabs: Raiders (Update 21: the roster went with the comp planner): every raider who has logged in with GHCLabs
-- (real), with raid nights, items won, last seen, version; Next raid and Last raid beside it.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local D, Lab = FT.Data, FT.Lab

local P = {}
FT.Pages.raiders = P

local PAD, GAP = 14, 12

---------------------------------------------------------------------------
-- Everyone (real)
---------------------------------------------------------------------------
local EVERY_COLS = {
    { key = "name", title = L["Raider"], width = 180 },
    { key = "level", title = L["Level"], width = 56, justify = "RIGHT" },
    { key = "nights", title = L["Raid nights"], width = 96, justify = "RIGHT",
        tip = L["Nights they were at a boss kill with GHCLabs running somewhere in the raid."] },
    { key = "won", title = L["Items won"], width = 86, justify = "RIGHT" },
    { key = "seen", title = L["Last seen"], width = "fill" },
    { key = "ver", title = L["Version"], width = 120, justify = "RIGHT" },
}

local function Newest()
    local best
    for _, r in pairs(FT.db.roster) do
        if r.ver and r.ver ~= "dev" and (not best or FT.Roster.Newer(r.ver, best)) then best = r.ver end
    end
    return best
end

local nightsCache, newestCache
local function MakeEveryone(parent)
    local wrap = UI.Panel(parent, "bg1", "line")
    wrap.header = UI.Header(wrap, EVERY_COLS)
    wrap.header:SetPoint("TOPLEFT", 6, -6)
    wrap.header:SetPoint("TOPRIGHT", -6, -6)
    wrap.list = UI.List(wrap, {
        rowHeight = UI.RowH(30), cols = EVERY_COLS,
        update = function(row, name)
            local r = FT.db.roster[name]
            -- (Update 21) the made-up raid (test mode): its raiders fill the list, as every other screen
            if not r and FT.Test and FT.Test.on and D.players[name] then r = { class = D.players[name].class, level = 60, ver = FT.VERSION, sample = true } end
            r = r or {}
            local c = row.cells
            c.name:SetText(Lab.ClassIcon(r.class) .. FT.Name(name, r.class) .. (r.how == "me" and FT.C("dim", " " .. L["(you)"]) or ""))
            c.level:SetText(r.level and tostring(r.level) or "")
            local n = nightsCache and nightsCache[name]
            c.nights:SetText(n and tostring(n) or FT.C("dim", "0"))
            local won = FT.Loot.Won(name)
            c.won:SetText(won > 0 and tostring(won) or FT.C("dim", "0"))
            c.seen:SetText(r.sample and FT.C("dim", L["made-up raider"]) or r.how == "me" and L["you, now"] or (FT.Officers.Online(name) and FT.C("up", L["online now"]) or FT.AgoTime(r.seen)))
            local old = newestCache and r.ver and r.ver ~= "dev" and FT.Roster.Newer(newestCache, r.ver)
            c.ver:SetText(old and FT.C("down", r.ver .. " " .. L["(old)"]) or FT.C("muted", r.ver or "?"))
        end,
        isSelected = function(name) return (FT.db.roster[name] or {}).how == "me" end,
    })
    wrap.list:SetPoint("TOPLEFT", wrap.header, "BOTTOMLEFT", 0, -2)
    wrap.list:SetPoint("BOTTOMRIGHT", -6, 6)
    wrap.list:SetEmptyText(L["Nobody yet: raiders show up here as soon as they log in with GHCLabs."])
    return wrap
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
function P.Pick() P.Show() end

function P.Build(p)
    P.title = UI.Title(p, 20, "text")
    P.title:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
    P.sample = Lab.SampleTag(p)
    P.sample:SetPoint("LEFT", P.title, "RIGHT", 12, 0)
    P.lead = UI.Text(p, 13, "muted")
    P.lead:SetPoint("TOPLEFT", P.title, "BOTTOMLEFT", 0, -8)
    P.lead:SetPoint("RIGHT", -PAD, 0)

    P.every = MakeEveryone(p)
    P.every:SetPoint("TOPLEFT", P.lead, "BOTTOMLEFT", -2, -14)
    -- (Update 9) Next raid and Last raid (they were on Me): a column on the right
    local H = FT.Pages.home
    P.next, P.lastRaid = H.BuildRaidCards(p)
    local side = CreateFrame("Frame", nil, p)
    side:SetPoint("TOPRIGHT", -PAD, -PAD)
    side:SetPoint("BOTTOM", 0, PAD)
    side:SetWidth(UI.RowH(330))
    P.side = side
    P.next:ClearAllPoints(); P.next:SetPoint("TOPLEFT", side, "TOPLEFT"); P.next:SetPoint("RIGHT", side, "RIGHT"); P.next:SetHeight(UI.RowH(152))
    P.lastRaid:ClearAllPoints(); P.lastRaid:SetPoint("TOPLEFT", P.next, "BOTTOMLEFT", 0, -GAP); P.lastRaid:SetPoint("BOTTOMRIGHT", side, "BOTTOMRIGHT")
    P.every:SetPoint("BOTTOMRIGHT", side, "BOTTOMLEFT", -GAP, 0)
    P.lead:SetPoint("RIGHT", side, "LEFT", -GAP, 0)
end

function P.Show()
    P.sample:Hide()
    FT.Pages.home.ShowRaidCards()
    do
        P.title:SetText(L["Everyone"])
        local names = FT.Roster.List()
        if FT.Test and FT.Test.on then
            local seen = {}
            for _, n in ipairs(names) do seen[n] = true end
            local extra = {}
            for n in pairs(D.players) do if not seen[n] then extra[#extra + 1] = n end end
            table.sort(extra)
            for _, n in ipairs(extra) do names[#names + 1] = n end
        end
        local _, total = FT.Loot.Attendance()
        P.lead:SetText(string.format(L["%d online with GHCLabs right now  ·  raid nights out of the %d we've had with it"], FT.Roster.OnlineNow(), total))
        nightsCache = {}
        for _, a in ipairs((FT.Loot.Attendance())) do nightsCache[a.name] = a.nights end
        if FT.Test and FT.Test.on then for n, pl in pairs(D.players) do nightsCache[n] = nightsCache[n] or pl.att end end
        newestCache = Newest()
        P.every.list:SetItems(names, true)
    end
end

function P.Dirty() if P.every then P.every.list:Refresh() end end

FT.On("FT_ROSTER_CHANGED", function()
    if P.every and P.every:IsVisible() then P.Show() end
end)


