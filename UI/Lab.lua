-- GHCLabs: the window. Wolf's classic frame (the game's dialog edge, round portrait, red X, the game's tabs on the
-- header line), six tabs (Home, Who's next, Raiders, Loot, BiS, Rules) and Settings. Everyone is a raider; the
-- top two guild ranks are officers (Live/Officers.lua) and get "Officer tools" in the header, which they can switch
-- off to see what raiders see.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local D = FT.Data

-- the star colours, in both looks
for _, look in pairs(UI.LOOKS) do
    look.gold = { 0.910, 0.725, 0.137 }
    look.silver = { 0.753, 0.776, 0.800 }
end
for _, look in pairs(UI.LOOKS) do look.orange = { 1, 0.604, 0.180 } end

local Lab = {}
FT.Lab = Lab
FT.Pages = FT.Pages or {}
-- officer tools on (for officers)
FT.state = { tools = true }

-- the tabs and the pages inside them come from the switchboard (Data/Extra3.lua: FT.LAYOUT)
local LAYOUT = FT.LAYOUT
local ORDER = LAYOUT.tabs
local LABELS = { settings = L["Settings"] }
for k, v in pairs(LAYOUT.labels) do LABELS[k] = v end
-- the pages that live inside another one
local INSIDE = { lists = "raiders", roster = "raiders", everyone = "raiders" }
for host, subs in pairs(LAYOUT.hosts) do for _, s in ipairs(subs) do INSIDE[s[1]] = host end end
-- older names for pages that moved
local MOVED = { calls = "oroster", week = "oroster", olists = "oroster", now = "oroster", gear = "home" }
-- pages of their own (parked ones too), and the tab that stays lit for them
local PARENT = { advisor = "settings" }
for k, host in pairs(LAYOUT.parked or {}) do PARENT[k] = host end
local OFFICER_ONLY = { advisor = true }
for k, host in pairs(PARENT) do if host == "officer" then OFFICER_ONLY[k] = true end end
Lab.INSIDE = INSIDE
Lab.MOVED = MOVED
local W, H = 1120, 700

local win, content, nav, gear, toolsCheck
local pages = {}
local current, lastPage

---------------------------------------------------------------------------
-- Shared pieces the pages use
---------------------------------------------------------------------------
-- an officer with their tools on (the guild rank decides; nobody else can switch it on)
function Lab.Officer() return FT.Officers.IsMe() and FT.state.tools ~= false end
-- who can open the Officer tab: officers with their tools on, and (while the officerForAll switch is on) everyone
-- else to look. Every button that changes something still asks Lab.Officer(), so raiders only look.
function Lab.SeeOfficer() return Lab.Officer() or (FT.Feature("officerForAll") and not FT.Officers.IsMe()) end
function Lab.ViewOnly() return Lab.SeeOfficer() and not Lab.Officer() end

---------------------------------------------------------------------------
-- Stars: a big star (the game's raid-marker star; silver = the same star greyed), a glow on the item's icon, and
-- a line in the game's own item tooltip
---------------------------------------------------------------------------
local STAR_TEX = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"
FT.STAR_TEX = STAR_TEX
local STAR_RGB = { GOLD = { 1, 0.82, 0.15 }, SILVER = { 0.80, 0.83, 0.87 } }

-- a star's kind for any item: the sample book's, else what officers set on a real item
function Lab.StarOf(id)
    local it = D.items[id]
    if it then return (it.star ~= "NONE") and it.star or nil, it.role end
    return FT.Share.Star(id)
end

-- what a star means, for its tooltip (hover any star)
function Lab.StarTip(owner, kind)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if kind == "GOLD" and not FT.Feature("lines") then
        GameTooltip:AddLine("|T" .. STAR_TEX .. ":16|t " .. FT.C("gold", L["Scored"]))
        GameTooltip:AddLine(L["Everyone it's for (the specs whose BiS gear carries its stats) is scored out of 100. The highest score gets it."], 1, 1, 1, true)
    elseif kind == "GOLD" then
        GameTooltip:AddLine("|T" .. STAR_TEX .. ":16|t " .. FT.C("gold", L["In line"]))
        GameTooltip:AddLine(L["Whoever near the front of the line gains most gets it, then goes to the back."], 1, 1, 1, true)
    else
        GameTooltip:AddLine(L["Main spec roll"])
    end
    GameTooltip:Show()
end

function Lab.Star(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size or 20, size or 20)
    local t = f:CreateTexture(nil, "OVERLAY")
    t:SetAllPoints()
    t:SetTexture(STAR_TEX)
    f.tex = t
    f:EnableMouse(true)
    -- clicks still reach the row underneath, hovering still shows what the star means. (v1.12) Not with
    -- SetPropagateMouseClicks: the game blocks it in combat (opening the window mid-fight raised ADDON_ACTION_BLOCKED)
    if f.SetMouseClickEnabled then f:SetMouseClickEnabled(false)
    elseif f.SetPropagateMouseClicks and not (InCombatLockdown and InCombatLockdown()) then pcall(f.SetPropagateMouseClicks, f, true) end
    f:SetScript("OnEnter", function(self) if self.kind then Lab.StarTip(self, self.kind) end end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function f:SetStar(kind)
        if kind ~= "GOLD" and kind ~= "SILVER" then self.kind = nil; self:Hide() return end
        self.kind = kind
        if t.SetDesaturated then t:SetDesaturated(kind == "SILVER") end
        local c = STAR_RGB[kind]
        t:SetVertexColor(c[1], c[2], c[3])
        self:Show()
    end
    f:Hide()
    return f
end

-- a raider's class icon and name in their class colour
local CLASS_ICON = "Interface\\Icons\\ClassIcon_"
function Lab.ClassIcon(class, size)
    if not class or class == "" then return "" end
    return "|T" .. CLASS_ICON .. class:sub(1, 1) .. class:sub(2):lower() .. ":" .. (size or 14) .. ":" .. (size or 14) .. "|t "
end
function Lab.Who(who)
    local p = D.players[who]
    return Lab.ClassIcon(p and p.class) .. FT.Name(who, p and p.class)
end

-- where an item stands on a spec's BiS lists (best place over every phase; an officer's pick counts as the best)
local bisIndex, picksDone
local function BiSIndex()
    if not bisIndex then
        bisIndex = {}
        for slug, phases in pairs(FT.BiSData and FT.BiSData.lists or {}) do
            local idx = {}
            for _, slots in pairs(phases) do
                for _, g in pairs(slots) do
                    for r, e in ipairs(g) do
                        if not idx[e[1]] or r < idx[e[1]] then idx[e[1]] = r end
                    end
                end
            end
            bisIndex[slug] = idx
        end
    end
    if not picksDone then
        picksDone = true
        for key, p in pairs(FT.db and FT.db.shared.picks or {}) do
            local slug = key:match("^(.-)|")
            if slug and p.id and bisIndex[slug] then bisIndex[slug][p.id] = 1 end
        end
    end
    return bisIndex
end
FT.On("FT_SHARED_CHANGED", function(kind) if kind == "picks" then bisIndex, picksDone = nil, nil end end)

function Lab.BiSRank(slug, id)
    local idx = BiSIndex()[slug or ""]
    return idx and idx[id]
end

-- " BiS" or " #2 BiS" after a raider's name: the item is on their spec's list
function Lab.BiSTag(who, id)
    local p = D.players[who]
    local r = p and Lab.BiSRank(p.slug, id)
    if not r or r > 3 then return "" end
    if r == 1 then return "  " .. FT.C("up", L["BiS"]) end
    return "  " .. FT.C("muted", string.format(L["#%d BiS"], r))
end

-- a gold or silver glow around an item's icon (UI.Icon)
function Lab.Glow(icon, kind)
    if not icon.glow then
        icon.glow = icon:CreateTexture(nil, "BACKGROUND", nil, -1)
        icon.glow:SetPoint("TOPLEFT", -3, 3)
        icon.glow:SetPoint("BOTTOMRIGHT", 3, -3)
        icon.glow:SetColorTexture(1, 1, 1, 1)
    end
    local c = STAR_RGB[kind or ""]
    if c then
        icon.glow:SetVertexColor(c[1], c[2], c[3], 0.9)
        icon.glow:Show()
    else
        icon.glow:Hide()
    end
end

-- "GOLD" / "SILVER" in their colours (an empty string for no star)
function Lab.StarWord(kind)
    if kind == "GOLD" then return FT.C("gold", L["GOLD"]) end
    if kind == "SILVER" then return FT.C("silver", L["SILVER"]) end
    return ""
end

-- who's next for an item, in a line or two: "Next in line: Shivv, then you" and "If you take it: #4 -> #7"
-- your score on a purple, kept for 30 seconds (tooltips ask often)
local scoreCache = {}
function Lab.MyScore(id)
    local c = scoreCache[id]
    if c and GetTime() - c.t < 30 then return c.mine, c.place, c.n end
    local ok, rank = pcall(FT.Advisor.Rank, id)
    local mine, place, n = nil, nil, 0
    if ok and rank then
        for _, r in ipairs(rank) do
            if not r.excluded then n = n + 1 end
            if r.who == D.me then mine = r; if not r.excluded then place = n end end
        end
    end
    scoreCache[id] = { t = GetTime(), mine = mine, place = place, n = n }
    return mine, place, n
end
function Lab.Lineup(id)
    local kind, role = Lab.StarOf(id)
    local out = {}
    if kind == "GOLD" and not FT.Feature("lines") then
        -- the score: officers see the addon's pick; everyone sees their own score on it
        if FT.Advisor and FT.Advisor.On() and Lab.Officer() then
            local who, why = FT.Advisor.Pick(id)
            if who then out[#out + 1] = string.format(L["The addon picks %s: %s"], Lab.Who(who), why) end
        end
        local mine = Lab.MyScore(id)
        if mine and mine.excluded then out[#out + 1] = FT.C("dim", string.format(L["You: out (%s)"], mine.excluded))
        elseif mine and mine.total then out[#out + 1] = string.format(L["Your score on it: %s of 100"], tostring(mine.total)) end
        return out
    end
    if kind == "GOLD" and D.lists[role or ""] then
        local names = {}
        for i, o in ipairs(Lab.GoldOrder(id)) do
            if i > 3 then break end
            names[#names + 1] = ((o.who == D.me) and L["you"] or Lab.Who(o.who)) .. Lab.BiSTag(o.who, id)
        end
        local advisor = FT.Advisor and FT.Advisor.On()
        if advisor and Lab.Officer() then
            local who, why = FT.Advisor.Pick(id)
            if who then out[#out + 1] = string.format(L["The addon picks %s: %s"], Lab.Who(who), why) end
        end
        if #names > 0 then
            out[#out + 1] = (advisor and L["Wanted by, in list order:"] or L["Next in line:"]) .. " " .. names[1] .. (#names > 1 and (", " .. L["then"] .. " " .. table.concat(names, ", ", 2)) or "")
        else
            out[#out + 1] = L["Nobody has marked it yet."]
        end
        local me = D.players[D.me]
        if me and me.role == role then
            local place, n = Lab.Place(D.me), #(D.lists[role] or {})
            if FT.Feature("lines") and place > 0 and place < n then out[#out + 1] = string.format(L["If you take it: #%d to #%d on %s"], place, n, D.roleName[role]) end
        end
    elseif kind == "SILVER" then
        local ms = {}
        for _, r in ipairs(Lab.SortRolls((D.tonight.rolls or {})[id])) do
            if r[2] == "MS" then ms[#ms + 1] = ((r[1] == D.me) and L["you"] or Lab.Who(r[1])) .. Lab.BiSTag(r[1], id) end
        end
        if #ms > 0 then out[#out + 1] = L["Rolling main spec:"] .. " " .. table.concat(ms, ", ") end
    end
    return out
end

-- (v1.12) in a party (not a raid): whose top 5 BiS this piece of gear is, you included. Their spec comes from
-- GHCLabs (their hello, or yours); someone without it isn't guessed at. Asked a lot, so kept for a few seconds.
local partyCache = {}
function Lab.PartyBiS(id)
    if not (id and IsInGroup and IsInGroup() and not (IsInRaid and IsInRaid())) then return nil end
    -- (2.1) only real gear: armour or weapons, uncommon or better, that goes in a slot (no quest items, junk, bags)
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not info then return nil end
    local ok, _, _, _, equip, _, classID = pcall(info, id)
    if not ok or (classID ~= 2 and classID ~= 4) then return nil end
    if type(equip) ~= "string" or equip == "" or equip == "INVTYPE_NON_EQUIP" or equip == "INVTYPE_NON_EQUIP_IGNORE"
        or equip == "INVTYPE_BAG" or equip == "INVTYPE_AMMO" or equip == "INVTYPE_TABARD" or equip == "INVTYPE_BODY" then return nil end
    local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    if type(q) == "number" and q < 2 then return nil end
    local names = { FT.Me() }
    for i = 1, 4 do
        local n = UnitName and UnitName("party" .. i)
        if type(n) == "string" and not (issecretvalue and issecretvalue(n)) then names[#names + 1] = n end
    end
    local key = id .. "|" .. table.concat(names, ",")
    local c = partyCache[key]
    if c and GetTime() - c.t < 5 then return c.hits, c.known end
    local hits, known = {}, 0
    for _, who in ipairs(names) do
        local slug = FT.Team and FT.Team.SpecOf and FT.Team.SpecOf(who)
        if slug then
            known = known + 1
            local r = Lab.BiSRank(slug, id)
            if r and r <= 5 then hits[#hits + 1] = { who = who, r = r } end
        end
    end
    table.sort(hits, function(a, b) return a.r < b.r end)
    partyCache[key] = { t = GetTime(), hits = hits, known = known }
    return hits, known
end
local function PartyLine(tt, id)
    local hits, known = Lab.PartyBiS(id)
    -- (2.1) only when it's someone's: no line on everything else
    if not hits or known == 0 or #hits == 0 then return end
    local bits = {}
    for _, h in ipairs(hits) do bits[#bits + 1] = ((h.who == FT.Me()) and L["you"] or FT.Name(h.who)) .. FT.C("muted", " #" .. h.r) end
    tt:AddLine(FT.C("up", L["Party BiS:"]) .. " " .. table.concat(bits, ", "), 0.85, 0.85, 0.85, true)
end

-- the line in the game's item tooltip: hover a starred item anywhere (the roll window, bags, chat) to see it
local function TipLine(tt, id)
    if not id then return end
    pcall(PartyLine, tt, id)
    if FT.Team then FT.Team.Sync() end
    local kind, role = Lab.StarOf(id)
    if not kind then return end
    if kind == "GOLD" then
        tt:AddLine("|T" .. STAR_TEX .. ":14|t " .. FT.C("gold", L["Gold item"]) .. (role and FT.C("muted", "  ·  " .. string.format(L["%s list"], D.roleName[role] or role)) or ""))
    else
        tt:AddLine(FT.C("silver", L["Silver item"]) .. FT.C("muted", "  ·  " .. L["a roll, or the officers' call"]))
    end
    for _, line in ipairs(Lab.Lineup(id)) do tt:AddLine(line, 0.85, 0.85, 0.85, true) end
end
FT.On("PLAYER_LOGIN", function()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
            if tt == GameTooltip or tt == ItemRefTooltip then pcall(TipLine, tt, data and data.id) end
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetItem", function(tt)
            local _, link = tt:GetItem()
            pcall(TipLine, tt, link and tonumber(link:match("item:(%d+)")))
        end)
    end
end)

-- a small "SAMPLE" tag for screens that still show made-up data
local samples = {}
function Lab.SampleTag(parent)
    local b = UI.Badge(parent, 70, 20)
    b:Set("NONE", L["SAMPLE"])
    UI.SetTexColor(b.bg, "orange", 0.25)
    UI.SetTextColor(b.text, "orange")
    b:EnableMouse(true)
    b:SetScript("OnEnter", function(self) UI.TipText(self, L["Sample data"], L["Made-up raiders and items: how the star system will look. Real data replaces it once the star system starts."]) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- the live team hides every sample tag
    local setShown = b.SetShown
    function b:SetShown(v) self.want = v and true or false; setShown(self, self.want and not D.live) end
    b.want = true
    b:SetShown(true)
    samples[#samples + 1] = b
    return b
end
FT.On("FT_VIEW_CHANGED", function() for _, b in ipairs(samples) do b:SetShown(b.want) end end)

-- a star badge: GOLD, SILVER or ROLL (no star), or a raider's answer (MAIN SPEC, OFF SPEC, PASS)
function Lab.Badge(parent, w, h)
    return UI.Badge(parent, w or 64, h or 20)
end

-- an item's tooltip: its name, slot, star, whose list and how often it has dropped
function Lab.ItemTip(owner, id, extra)
    local it = D.items[id]
    if not it then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(FT.ItemText(id))
    GameTooltip:AddLine(it.slot or "", 1, 1, 1)
    GameTooltip:AddLine(" ")
    local star = it.star == "GOLD" and FT.C("gold", L["Gold item"]) or (it.star == "SILVER" and FT.C("silver", L["Silver item"]) or L["No star: main spec over off spec roll"])
    GameTooltip:AddLine(star, 1, 1, 1)
    if it.star == "GOLD" then
        GameTooltip:AddLine(string.format(L["Goes down the %s list. Whoever takes it drops to the bottom."], D.roleName[it.role or ""] or L["its role"]), 0.75, 0.78, 0.82, true)
    elseif it.star == "SILVER" then
        GameTooltip:AddLine(L["A roll, unless the officers give it to someone."], 0.75, 0.78, 0.82, true)
    end
    for _, line in ipairs(Lab.Lineup(id)) do GameTooltip:AddLine(line, 0.92, 0.9, 0.85, true) end
    GameTooltip:AddDoubleLine(L["Seen drop"], it.seen > 0 and string.format(L["%d times"], it.seen) or L["not yet"], 0.87, 0.75, 0.42, 1, 1, 1)
    if extra then GameTooltip:AddLine(extra, 0.75, 0.78, 0.82, true) end
    local wanters = FT.Week and FT.Week.Wanters(id) or {}
    if #wanters > 0 then
        local w = {}
        for i, n in ipairs(wanters) do if i <= 6 then w[#w + 1] = Lab.Who(n) end end
        GameTooltip:AddLine(L["Wanted by:"] .. " " .. table.concat(w, ", ") .. (#wanters > 6 and (" +" .. (#wanters - 6)) or ""), 0.92, 0.9, 0.85, true)
    end
    if not D.live then GameTooltip:AddLine(L["Sample raid: the real one fills in as it drops."], 0.58, 0.55, 0.5, true) end
    GameTooltip:Show()
end

-- a raider's tooltip: role, spec, list place, gold they have, last item, attendance
function Lab.PlayerTip(owner, who)
    local p = D.players[who]
    if not p then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(Lab.Who(who))
    GameTooltip:AddLine((p.spec ~= "" and (p.spec .. "  ·  ") or "") .. (D.roleName[p.role] or ""), 1, 1, 1)
    GameTooltip:AddLine(" ")
    local place = Lab.Place(who)
    if FT.Feature("lines") then GameTooltip:AddDoubleLine(L["Place on the list"], place > 0 and ("#" .. place .. " " .. L["of"] .. " " .. #(D.lists[p.role] or {})) or L["not on a list yet"], 0.87, 0.75, 0.42, 1, 1, 1) end
    local gold = p.gold or {}
    if #gold == 0 then
        GameTooltip:AddDoubleLine(L["Gold items"], L["none yet"], 0.87, 0.75, 0.42, 1, 1, 1)
    else
        for i, g in ipairs(gold) do
            GameTooltip:AddDoubleLine(i == 1 and L["Gold items"] or " ", FT.ItemText(g[1]), 0.87, 0.75, 0.42, 1, 1, 1)
            GameTooltip:AddDoubleLine(" ", g[2], 1, 1, 1, 0.6, 0.6, 0.6)
        end
    end
    GameTooltip:AddDoubleLine(L["Last item"], p.last and (FT.ItemText(p.last[1]) .. "  " .. FT.Ago(p.last[2])) or L["nothing yet"], 0.87, 0.75, 0.42, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["Raids"], string.format(L["%d of %d"], p.att, D.raids), 0.87, 0.75, 0.42, 1, 1, 1)
    GameTooltip:Show()
end

-- where a raider stands on their role list
function Lab.Place(who)
    local p = D.players[who]
    for i, n in ipairs(p and D.lists[p.role] or {}) do if n == who then return i end end
    return 0
end

-- a gold item: those who marked it, in list order (the first one gets it)
function Lab.GoldOrder(id)
    local it = D.items[id]
    local out = {}
    for i, who in ipairs(it and D.lists[it.role or ""] or {}) do
        if not Lab.Eligible or Lab.Eligible(who, id) then
            for _, w in ipairs(D.wants[who] or {}) do
                if w == id then out[#out + 1] = { who = who, place = i } end
            end
        end
    end
    return out
end

-- a roll: main spec beats off spec, then the higher number
function Lab.SortRolls(rolls)
    local out = {}
    for _, r in ipairs(rolls or {}) do
        if r[2] ~= "PASS" then out[#out + 1] = r end
    end
    table.sort(out, function(a, b)
        if a[2] ~= b[2] then return a[2] == "MS" end
        return a[3] > b[3]
    end)
    return out
end

-- a copy box (exports, links): addons can't open the browser or write files
local copyBox
function Lab.ShowCopy(title, text, hint)
    if not copyBox then
        copyBox = CreateFrame("Frame", "GHCLabsCopy", UIParent, UI.EdgeTemplate())
        copyBox:SetSize(560, 128)
        copyBox:SetPoint("CENTER", 0, 120)
        copyBox:SetFrameStrata("DIALOG")
        copyBox:EnableMouse(true)
        UI.Skin(copyBox, "popup", "bg1")
        copyBox.title = UI.Text(copyBox, 14, "accent")
        copyBox.title:SetPoint("TOPLEFT", 16, -14)
        copyBox.title:SetPoint("RIGHT", -40, 0)
        copyBox.hint = UI.Text(copyBox, 12, "muted")
        copyBox.hint:SetPoint("TOPLEFT", copyBox.title, "BOTTOMLEFT", 0, -6)
        copyBox.hint:SetPoint("RIGHT", -16, 0)
        copyBox.edit = UI.Input(copyBox, 528, 24, "")
        copyBox.edit:SetPoint("BOTTOMLEFT", 16, 16)
        copyBox.edit:SetScript("OnEscapePressed", function() copyBox:Hide() end)
        local x = UI.CloseButton(copyBox, function() copyBox:Hide() end, 26)
        x:SetPoint("TOPRIGHT", -4, -4)
        table.insert(UISpecialFrames, "GHCLabsCopy")
    end
    copyBox.title:SetText(title or "")
    copyBox.hint:SetText(hint or L["Copy it (Ctrl+C) and paste it where you need it."])
    copyBox.edit:SetText(text or "")
    copyBox:Show()
    copyBox.edit:SetFocus()
    copyBox.edit:HighlightText()
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function SavePos()
    local point, _, relPoint, x, y = win:GetPoint(1)
    local p = FT.db.frame
    p.point, p.relPoint, p.x, p.y = point, relPoint, x, y
end

local function Place()
    local p = FT.db.frame
    win:ClearAllPoints()
    win:SetSize(W, H)
    if p.point then
        win:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)
    else
        win:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    end
end

function FT.ResetWindow() if win then Place() end end

local function Page(key)
    local p = pages[key]
    if p then return p end
    p = CreateFrame("Frame", nil, content)
    p:SetAllPoints()
    pages[key] = p
    local mod = FT.Pages[key]
    if mod and mod.Build then
        local ok, err = pcall(mod.Build, p)
        if not ok then geterrorhandler()(err) end
    end
    return p
end

function FT.SelectPage(key)
    key = MOVED[key] or key
    if key and INSIDE[key] then return FT.Show(key) end
    -- the Officer tab is for officers with their tools on
    if (key == "officer" or OFFICER_ONLY[key]) and not Lab.SeeOfficer() then key = "me" end
    if not FT.Pages[key] then key = "me" end
    current = key
    local lit = PARENT[key] or key
    if lit ~= "settings" then lastPage = key; if FT.S then FT.S.lastPage = key end end
    nav:SetValue(lit ~= "settings" and lit or nil)
    gear:SetActive(lit == "settings")
    if Lab.Status then Lab.Status() end
    local p = Page(key)
    for k, pg in pairs(pages) do pg:SetShown(k == key) end
    local mod = FT.Pages[key]
    if mod and mod.Show then
        local ok, err = pcall(mod.Show, p)
        if not ok then geterrorhandler()(err) end
    end
end

-- every page again (after the officer tools switch)
function FT.RefreshAll()
    for k, p in pairs(pages) do
        local mod = FT.Pages[k]
        if mod and mod.Show and p:IsShown() then pcall(mod.Show, p) end
        if mod and mod.Dirty then mod.Dirty() end
    end
end

-- officers: "officer" turns the tools on, "raider" shows what raiders see (nobody else gets the tools)
function FT.SetView(v)
    FT.state.tools = (v == "officer")
    if toolsCheck and toolsCheck.SetChecked then toolsCheck:SetChecked(FT.state.tools) end
    if Lab.ShowTools then Lab.ShowTools() end
    FT.RefreshAll()
end

local function ShowTools()
    if toolsCheck then toolsCheck:SetShown(FT.Officers.IsMe()) end
    if Lab.HeaderButtons then Lab.HeaderButtons() end
    -- the Officer tab: officers with their tools on (it's the last tab, so nothing moves)
    for _, b in ipairs(nav and nav.tabs or {}) do
        if b.key == "officer" then b:SetShown(Lab.SeeOfficer()) end
    end
    if (current == "officer" or OFFICER_ONLY[current or ""]) and not Lab.SeeOfficer() then FT.SelectPage("me") end
end
Lab.ShowTools = ShowTools

local function Build()
    win = CreateFrame("Frame", "GHCLabsFrame", UIParent, UI.EdgeTemplate())
    win:SetFrameStrata("HIGH")
    win:SetToplevel(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetScale(FT.S.scale or 1)
    Place()
    UI.Skin(win, "window", "bg0")
    table.insert(UISpecialFrames, "GHCLabsFrame")

    -- header: portrait, the name, the five tabs; View as, Settings and the X on the right
    local header = CreateFrame("Frame", nil, win)
    header:SetPoint("TOPLEFT", UI.INSET, -UI.INSET)
    header:SetPoint("TOPRIGHT", -UI.INSET, -UI.INSET)
    header:SetHeight(48)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() win:StartMoving() end)
    header:SetScript("OnDragStop", function() win:StopMovingOrSizing(); SavePos() end)
    local hl = UI.HLine(header, "line")
    hl:SetPoint("BOTTOMLEFT")
    hl:SetPoint("BOTTOMRIGHT")

    local parch = UI.Parch()
    local logo
    if parch then
        -- (Update 4) Cozy classic: the crest breaks out of the window's top left corner, like the character sheet's
        -- portrait
        logo = UI.Portrait(win, 46, FT.LOGO)
        logo:SetFrameLevel(win:GetFrameLevel() + 30)
        logo:SetPoint("TOPLEFT", win, "TOPLEFT", -14, 14)
    else
        logo = UI.Classic() and UI.Portrait(header, 22, FT.LOGO) or UI.Icon(header, 24)
        logo:SetPoint("LEFT", UI.Classic() and 10 or 14, 0)
    end
    logo:SetIcon(FT.LOGO)
    local brand = UI.Text(header, 15, "accent")
    if parch then brand:SetPoint("LEFT", header, "LEFT", 54, 0)
    else brand:SetPoint("LEFT", logo, "RIGHT", UI.Classic() and 18 or 10, 0) end
    brand:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", UI.Size(18), "")
    brand:SetText("GHC")
    local lab = UI.Text(header, 11, "dim")
    lab:SetPoint("LEFT", brand, "RIGHT", 5, -1)
    lab:SetText(L["LABS"])
    -- (Update 3) the festive touches hang off these (Extra/Spare5.lua)
    Lab.header, Lab.logo, Lab.headerLine = header, logo, hl

    local items = {}
    for _, key in ipairs(ORDER) do items[#items + 1] = { key, LABELS[key] } end
    nav = UI.NavTabs(header, items, function(key) FT.SelectPage(key) end)
    nav:SetPoint("LEFT", lab, "RIGHT", 22, 0)
    -- the crest stands over the window's corner: keep it on screen
    if parch and win.SetClampRectInsets then pcall(win.SetClampRectInsets, win, -16, 0, 16, 0) end

    local close = UI.CloseButton(header, function() win:Hide() end)
    close:SetPoint("RIGHT", UI.Classic() and -4 or -8, 0)
    gear = UI.Button(header, L["Settings"], nil, 22, "default", function()
        if current == "settings" then FT.SelectPage(lastPage or "me") else FT.SelectPage("settings") end
    end)
    gear:FitText(22)
    gear:SetPoint("RIGHT", close, "LEFT", -8, 0)
    gear:SetTip(L["Settings"], L["The look (Cozy classic, Cozy, Classic or Dark), text size, and the loot window."])
    -- the test mode (Extra/Logic10.lua): made-up raiders everywhere, nothing reaches anyone
    local testBtn = UI.Button(header, L["Test"], nil, 22, "default", function() if FT.TestPanel then FT.TestPanel.Show() end end)
    testBtn:FitText(22)
    testBtn:SetPoint("RIGHT", gear, "LEFT", -8, 0)
    testBtn:SetTip(L["Test mode"], L["Every screen fills with a made-up raid, and buttons play loot drops, a ready check, a boss kill and more. Nothing reaches the guild or the raid."])
    Lab.testBtn = testBtn
    -- (v1.11, the guild test) one click to tell the officers something (Extra/UI10.lua)
    local fbBtn = UI.Button(header, L["Feedback"], nil, 22, "default", function() if FT.Feedback then FT.Feedback.Ask() end end)
    fbBtn:FitText(22)
    fbBtn:SetPoint("RIGHT", testBtn, "LEFT", -8, 0)
    fbBtn:SetTip(L["Feedback"], L["Tell the officers what's broken, confusing or missing. One line is plenty."])
    Lab.fbBtn = fbBtn
    -- (Update 3) the Test button is for officers again (it stays while test mode runs); Feedback takes its place
    -- (Update 14, Jay: Test for everyone) raiders get the small version (a few loot drops: the roll frame, the GHC line,
    -- the call; Extra/UI6.lua), officers the whole suite
    function Lab.HeaderButtons()
        local show = true
        testBtn:SetShown(show)
        if Lab.Officer() then testBtn:SetTip(L["Test mode"], L["Every screen fills with a made-up raid, and buttons play loot drops, a ready check, a boss kill and more. Nothing reaches the guild or the raid."])
        else testBtn:SetTip(L["Try a loot drop"], L["Watch a few made-up epics drop: the roll window, the GHC line on it and the call, when you win and when you don't. Nothing reaches anyone."]) end
        fbBtn:ClearAllPoints()
        if show then fbBtn:SetPoint("RIGHT", testBtn, "LEFT", -8, 0) else fbBtn:SetPoint("RIGHT", gear, "LEFT", -8, 0) end
    end
    Lab.HeaderButtons()
    -- officers only: their tools, on by default; off shows what raiders see
    toolsCheck = UI.Check(header, L["Officer tools"], function(on) FT.SetView(on and "officer" or "raider") end)
    toolsCheck:SetPoint("RIGHT", fbBtn, "LEFT", -14, 0)
    if toolsCheck.SetChecked then toolsCheck:SetChecked(FT.state.tools) end
    ShowTools()

    -- status line: what this is
    local status = CreateFrame("Frame", nil, win)
    status:SetPoint("BOTTOMLEFT", UI.INSET, UI.INSET)
    status:SetPoint("BOTTOMRIGHT", -UI.INSET, UI.INSET)
    status:SetHeight(UI.RowH(22))
    local sl = UI.HLine(status, "line")
    sl:SetPoint("TOPLEFT")
    sl:SetPoint("TOPRIGHT")
    local left = UI.Text(status, 11, "dim")
    left:SetPoint("LEFT", 12, 0)
    Lab.statusLeft = left
    left:SetText(L["Get Some Help's loot addon. Screens marked SAMPLE use made-up raiders."])
    local function Status()
        if FT.Test and FT.Test.on then
            left:SetText(FT.C("orange", L["TEST MODE"]) .. "  ·  " .. L["Made-up raiders; nothing reaches anyone. End it on the Test panel."])
            return
        end
        if Lab.ViewOnly() and (current == "officer" or OFFICER_ONLY[current or ""]) then
            left:SetText(FT.C("gold", L["VIEW ONLY"]) .. "  ·  " .. L["Open to everyone for now; only officers can change things here."])
            return
        end
        left:SetText(D.live and L["Get Some Help's loot addon. Loot, Rules: how it works."]
            or L["Get Some Help's loot addon. Screens marked SAMPLE use made-up raiders."])
    end
    Lab.Status = Status
    FT.On("FT_VIEW_CHANGED", Status)
    FT.On("FT_TEST_CHANGED", Status)
    local right = UI.Text(status, 11, "dim", "RIGHT")
    right:SetPoint("RIGHT", -12, 0)
    right:SetText("/ghc  ·  " .. tostring(FT.VERSION))

    -- (Update 5) when it was last closed: back where you were, or Me after 30 minutes away
    win:HookScript("OnHide", function() Lab.hiddenAt = FT.Time(); if FT.S then FT.S.lastSeen = FT.Time() end end)

    content = CreateFrame("Frame", nil, win)
    content:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -1)
    content:SetPoint("BOTTOMRIGHT", status, "TOPRIGHT", 0, 0)
    win:Hide()
end

function FT.Show(key)
    if not FT.db then return end
    if not win then Build() end
    win:Show()
    win:Raise()
    ShowTools()
    key = key and MOVED[key] or key
    local host = key and INSIDE[key]
    if (host == "officer" or OFFICER_ONLY[key or ""]) and not Lab.SeeOfficer() then FT.SelectPage("me") return end
    if host then
        FT.SelectPage(host)
        local mod = FT.Pages[host]
        if mod and mod.Pick then mod.Pick(key) end
        return
    end
    FT.SelectPage(key or Lab.StartPage())
end

-- (Update 5) where it opens: the tab you left, unless you've been away 30 minutes or more (then Me)
local AWAY = 30 * 60
function Lab.StartPage()
    local seen = Lab.hiddenAt or (FT.S and FT.S.lastSeen)
    if seen and FT.Time() - seen >= AWAY then return "me" end
    local key = current or (FT.S and FT.S.lastPage) or "me"
    if not FT.Pages[key] then key = "me" end
    if (key == "officer" or OFFICER_ONLY[key]) and not Lab.SeeOfficer() then key = "me" end
    return key
end
function Lab.Current() return current end

-- (Update 5) the window is built quietly a few seconds after login (never in combat), so the first open
-- in the raid doesn't hitch
function Lab.Prebuild()
    if not FT.db or win then return end
    if InCombatLockdown and InCombatLockdown() then return end
    Build()
    local ok, err = pcall(FT.SelectPage, Lab.StartPage())
    if not ok then geterrorhandler()(err) end
end
FT.On("PLAYER_LOGIN", function()
    C_Timer.After(4, function() pcall(Lab.Prebuild) end)
end)
FT.On("PLAYER_REGEN_ENABLED", function() if not win then C_Timer.After(2, function() pcall(Lab.Prebuild) end) end end)

function FT.Toggle(key)
    if win and win:IsShown() and not key then win:Hide() else FT.Show(key) end
end

-- once, the first time: a line in chat saying how to open it (never a pop-up)
FT.On("PLAYER_LOGIN", function()
    if FT.db and not FT.db.told then
        FT.db.told = true
        FT.Print(L["Get Some Help's loot addon is on: type /ghc to open it."])
    end
end)

-- a guild rank change: the tools follow
FT.On("FT_RANKS_CHANGED", function()
    if win and win:IsShown() then ShowTools(); FT.RefreshAll() end
end)

-- any item's tooltip: the game's own (by link, else by ID), then a line or two of ours
function Lab.ItemTip(owner, id, link, extra, extra2)
    if not (id or link) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local ok = false
    if link and GameTooltip.SetHyperlink then ok = pcall(GameTooltip.SetHyperlink, GameTooltip, link) end
    if not ok and id and GameTooltip.SetItemByID then ok = pcall(GameTooltip.SetItemByID, GameTooltip, id) end
    if not ok and id then pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. id) end
    if extra then GameTooltip:AddLine(" "); GameTooltip:AddLine(extra, 0.87, 0.75, 0.42, true) end
    if extra2 then GameTooltip:AddLine(extra2, 0.75, 0.78, 0.82, true) end
    GameTooltip:Show()
end
