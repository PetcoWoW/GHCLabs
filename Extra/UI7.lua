-- GHCLabs: the Raid-Helper window (Officer, Roster) and the launch reset's question (v1.8).
--   Paste: the event's data straight in (or its link first: the window hands back the data link to open).
--   Names: only when there's someone new; each sign-up with the character it goes to. Build roster puts the
--   sign-ups in groups, shares it, and says it once in guild chat. From then on a paste builds it straight away.
local ADDON, FT = ...
local UI, L, D = FT.UI, FT.L, FT.Data
local Lab = FT.Lab
local RH, LR, R = FT.RaidHelper, FT.LaunchReset, FT.RaidRoster

local W = 460
local win

local RHWin = {}
FT.RHWin = RHWin

local function RaidLabel(key)
    local info = FT.Sample.raidInfo[key]
    return info and (info.name .. " (" .. info.size .. ")") or key
end

local function Done(res, key)
    local bits = { string.format(L["%s roster built from Raid-Helper: %d in groups"], RaidLabel(key), res.placed) }
    if #res.bench > 0 then bits[#bits + 1] = string.format(L["on the bench: %s"], table.concat(res.bench, ", ")) end
    if #res.out > 0 then bits[#bits + 1] = string.format(L["left out: %s"], table.concat(res.out, ", ")) end
    FT.Print(table.concat(bits, ". ") .. ". " .. L["Drag anyone to swap; every change is shared."])
end

-- who still needs an officer's look: no character, a guess, or a same-name match not saved yet
local function NeedsLook(rows)
    local n = 0
    for _, row in ipairs(rows) do if row.how ~= "link" then n = n + 1 end end
    return n
end

local function Build()
    local f = CreateFrame("Frame", "GHCLabsRaidHelper", UIParent, UI.EdgeTemplate())
    win = f
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetSize(W, 300)
    f:SetPoint("TOP", UIParent, "TOP", 0, -120)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    UI.Skin(f, "popup", "bg1")
    table.insert(UISpecialFrames, "GHCLabsRaidHelper")
    f.title = UI.Title(f, 16, "text")
    f.title:SetPoint("TOPLEFT", 16, -14)
    f.title:SetPoint("RIGHT", -36, 0)
    f.x = UI.CloseButton(f, function() f:Hide() end, 24)
    f.x:SetPoint("TOPRIGHT", -4, -4)
    f.sub = UI.Text(f, 12, "accent")
    f.lead = UI.Text(f, 12, "muted")
    -- the paste box: anything pasted is read at once (and not kept: a whole event is a lot of text to draw)
    f.box = CreateFrame("EditBox", nil, f)
    f.box:SetAutoFocus(false)
    if f.box.SetMultiLine then f.box:SetMultiLine(true) end
    if f.box.SetMaxLetters then f.box:SetMaxLetters(0) end
    if f.box.SetMaxBytes then f.box:SetMaxBytes(0) end
    f.box:SetFont(UI.FONT, UI.Size(12), "")
    f.box:SetTextColor(UI.RGB("text"))
    f.box:SetTextInsets(8, 8, 6, 6)
    if not UI.InputEdge(f.box) then UI.Fill(f.box, "bg2"); UI.Border(f.box, "line") end
    f.box.ph = UI.Text(f.box, 12, "dim")
    f.box.ph:SetPoint("TOPLEFT", 8, -8)
    f.box.ph:SetPoint("RIGHT", -8, 0)
    f.box.ph:SetText(L["Click here and paste (Ctrl+V)"])
    f.box:SetScript("OnEditFocusGained", function(self) self.ph:Hide() end)
    f.box:SetScript("OnEditFocusLost", function(self) self.ph:SetShown(self:GetText() == "") end)
    f.box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.box:SetScript("OnTextChanged", function(self, user)
        if not user then return end
        local text = self:GetText() or ""
        if #text < 6 then return end
        self:SetText("")
        self:ClearFocus()
        RHWin.Paste(text)
    end)
    -- the data link, ready to copy
    f.link = UI.Input(f, W - 32, 26, "", nil, nil)
    f.link:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    f.link:SetScript("OnTextChanged", function(self, user) if user and self.url then self:SetText(self.url); self:HighlightText() end end)
    f.note = UI.Text(f, 12, "text")
    -- the names
    f.scroll, f.content = UI.ScrollArea(f)
    f.rows = {}
    f.back = UI.Button(f, L["Back"], nil, 28, "default", function() RHWin.ev = nil; RHWin.Draw() end)
    f.back:FitText(28)
    f.go = UI.Button(f, L["Build roster"], nil, 28, "primary", function() RHWin.Build() end)
    f.go:FitText(32)
end

local function Row(i)
    local r = win.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, win.content)
    r.who = UI.Text(r, 12, "text")
    r.who:SetPoint("TOPLEFT", 0, -2)
    r.what = UI.Text(r, 11, "muted")
    r.what:SetPoint("TOPLEFT", r.who, "BOTTOMLEFT", 0, -2)
    r.pick = UI.Dropdown(r, 170, {}, function(v)
        local row = r.row
        if not row then return end
        row.pick = (v ~= "") and v or nil
        row.how = "pick"
        RHWin.Draw()
    end)
    r.pick:SetPoint("TOPRIGHT", 0, 0)
    r.who:SetPoint("RIGHT", r.pick, "LEFT", -10, 0)
    r.what:SetPoint("RIGHT", r.pick, "LEFT", -10, 0)
    win.rows[i] = r
    return r
end

local HOW = {
    link = function() return FT.C("dim", L["known"]) end,
    name = function() return FT.C("dim", L["same name"]) end,
    guess = function() return FT.C("gold", L["best guess: check it"]) end,
    pick = function() return FT.C("up", L["your pick"]) end,
}
local STATUS_WORD = { bench = L["benched in Raid-Helper"], late = L["late"], tentative = L["tentative"] }

function RHWin.Draw()
    local f = win
    if not f then return end
    local key = RHWin.key
    f.title:SetText(L["Paste from Raid-Helper"])
    local y = 14 + UI.Size(16) + 8
    f.sub:ClearAllPoints()
    f.sub:SetPoint("TOPLEFT", 16, -y)
    UI.FitBits(f.sub, string.format(L["Into: %s"], RaidLabel(key)))
    f.sub:SetWidth(W - 32)
    y = y + UI.Size(12) + 10
    f.lead:ClearAllPoints()
    f.lead:SetPoint("TOPLEFT", 16, -y)
    local ev = RHWin.ev
    if not ev then
        -- paste
        for _, r in ipairs(f.rows) do r:Hide() end
        f.scroll:Hide(); f.back:Hide(); f.go:Hide()
        local lead = L["In Raid-Helper, copy the event's web link and paste it below. We'll hand you its data link: open that in your browser, select all (Ctrl+A), copy, and paste it here. Next week, paste the data straight in."]
        y = y + UI.Wrap(f.lead, lead, W - 32) + 10
        f.box:ClearAllPoints()
        f.box:SetPoint("TOPLEFT", 16, -y)
        f.box:SetSize(W - 32, UI.ControlH(56))
        f.box:Show()
        f.box.ph:SetShown(f.box:GetText() == "")
        y = y + UI.ControlH(56) + 10
        if RHWin.url then
            f.link:ClearAllPoints()
            f.link:SetPoint("TOPLEFT", 16, -y)
            f.link:SetWidth(W - 32)
            f.link.url = RHWin.url
            f.link:SetValue(RHWin.url)
            f.link:Show()
            y = y + UI.ControlH(26) + 8
        else
            f.link:Hide()
        end
        f.note:ClearAllPoints()
        f.note:SetPoint("TOPLEFT", 16, -y)
        if RHWin.msg then
            y = y + UI.Wrap(f.note, RHWin.msg, W - 32) + 12
            f.note:Show()
        else
            f.note:SetText("")
            f.note:Hide()
        end
        f:SetHeight(y + 6)
        return
    end
    -- names
    f.box:Hide(); f.link:Hide(); f.note:Hide()
    local rows = RHWin.rows
    local need, bench = 0, 0
    for _, row in ipairs(rows) do
        if not row.pick or row.how == "guess" then need = need + 1 end
        if row.s.status == "bench" then bench = bench + 1 end
    end
    local lead = string.format(L["%d signed up."], #rows) .. " "
        .. (need > 0 and string.format(L["%d need a name from you."], need) or L["Every name has a character."]) .. " "
        .. L["Each pick is remembered and shared with the officers, so you only do this once a person."]
    y = y + UI.Wrap(f.lead, lead, W - 32) + 10
    local rowH = UI.ControlH(24) + 10
    local listH = math.min(#rows, 8) * rowH
    f.scroll:ClearAllPoints()
    f.scroll:SetPoint("TOPLEFT", 16, -y)
    f.scroll:SetSize(W - 32, listH)
    f.content:SetSize(W - 32, #rows * rowH)
    f.scroll:Show()
    for i, row in ipairs(rows) do
        local r = Row(i)
        r.row = row
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, -(i - 1) * rowH)
        r:SetSize(W - 32 - 6, rowH - 4)
        local class = row.s.class and ("|cff" .. (FT.CLASS_HEX[row.s.class] or "ffffff") .. (FT.Team.SpecName(row.s.slug) or row.s.class) .. "|r") or FT.C("dim", L["class unknown"])
        -- a fancy Discord name the game's font can't draw: its plain letters beside it
        UI.FitBits(r.who, row.s.name .. (row.s.name:find("[\128-\255]") and FT.C("dim", "  (" .. RH.Fold(row.s.name) .. ")") or ""))
        local extra = STATUS_WORD[row.s.status]
        local how = row.pick and HOW[row.how or "pick"]() or FT.C("orange", L["pick one"])
        UI.FitBits(r.what, class .. "  ·  " .. how .. (extra and ("  ·  " .. FT.C("muted", extra)) or ""))
        r.pick:SetOptions(RH.Options(row, RHWin.guild))
        if row.pick then r.pick:SetValue(row.pick) else r.pick.value = nil; r.pick.label:SetText(FT.C("dim", L["Pick a character"])) end
        r:Show()
    end
    for i = #rows + 1, #f.rows do f.rows[i]:Hide() end
    y = y + listH + 12
    f.go:ClearAllPoints()
    f.go:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -y)
    f.go:Show()
    f.back:ClearAllPoints()
    f.back:SetPoint("RIGHT", f.go, "LEFT", -8, 0)
    f.back:Show()
    f:SetHeight(y + UI.ControlH(28) + 16)
end

-- a paste: the event (build, or the names first), or its link (hand back the data link)
function RHWin.Paste(text)
    local ev, why, id = RH.Parse(text)
    RHWin.msg = nil
    if not ev then
        if why == "link" then
            RHWin.url = RH.DataLink(id)
            RHWin.msg = L["That's the event's link. Copy the data link above (it's selected: Ctrl+C), open it in your browser, select all (Ctrl+A), copy, and paste it in the box."]
        elseif why == "nosignups" then
            RHWin.msg = FT.C("orange", L["That event has no sign-ups yet."])
        else
            RHWin.msg = FT.C("orange", L["That doesn't look like Raid-Helper's event data. Open the data link, select all (Ctrl+A), copy, and paste here."])
        end
        RHWin.Draw()
        return false
    end
    RHWin.url = nil
    RHWin.guild = RH.Guild()
    RHWin.rows = RH.Match(ev, RHWin.guild)
    if NeedsLook(RHWin.rows) == 0 then
        RHWin.ev = ev
        return RHWin.Build()
    end
    RHWin.ev = ev
    RHWin.Draw()
    return true
end

function RHWin.Build()
    local ev, rows, key = RHWin.ev, RHWin.rows, RHWin.key
    if not (ev and rows) then return false end
    local res = RH.Apply(ev, rows, key)
    if not res then FT.Print(L["only officers can build the roster."]) return false end
    Done(res, key)
    RHWin.ev, RHWin.rows = nil, nil
    if win then win:Hide() end
    FT.Fire("FT_ROSTER_SET")
    if FT.RefreshAll then FT.RefreshAll() end
    return true
end

function RHWin.Show(key)
    if not Lab.Officer() then FT.Print(L["only officers can build the roster."]) return end
    if not win then Build() end
    RHWin.key = key or R.Key()
    RHWin.ev, RHWin.rows, RHWin.msg, RHWin.url = nil, nil, nil, nil
    win:SetScale(FT.S.scale or 1)
    RHWin.Draw()
    win:Show()
    win:Raise()
end
function RHWin.Frame() return win end

---------------------------------------------------------------------------
-- The launch reset's question
---------------------------------------------------------------------------
function LR.Ask()
    if not LR.Can() then FT.Print(L["only the guild's leaders can do the launch reset."]) return end
    local last = LR.When()
    UI.Confirm({
        title = L["Launch reset"],
        text = L["Clears loot history, waits, passes and test-session drops on every copy in the guild (offline ones when they log in). Specs, rosters, officers and settings stay. Once, before the first raid."]
            .. (last and ("\n\n" .. string.format(L["Last done %s."], date("%b %d, %H:%M", last))) or ""),
        ok = L["Reset every copy"],
        okStyle = "down",
        okDelay = 2,
        onOK = function()
            if LR.Run() then FT.Print(L["launch reset sent to the guild."]) end
            if FT.RefreshAll then FT.RefreshAll() end
        end,
    })
end

-- words the other /ghc handlers take, besides page names (anything else gets the list of commands)
local KNOWN = { reset = true, test = true, ["test off"] = true, ["test end"] = true, comms = true, msg = true,
    practice = true, talents = true, launchreset = true, ["launch reset"] = true, raidhelper = true, rh = true,
    record = true, ["record clear"] = true, version = true, v = true,
    combatlog = true, ["combatlog on"] = true, ["combatlog off"] = true }
local slash = SlashCmdList["GHCLABS"]
SlashCmdList["GHCLABS"] = function(msg)
    local m = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if m == "launchreset" or m == "launch reset" then LR.Ask() return end
    if m == "raidhelper" or m == "rh" then RHWin.Show() return end
    -- (v1.9) which version this copy is running (after an update: check it took)
    if m == "version" or m == "v" then FT.Print(string.format(L["version %s."], tostring(FT.VERSION))) return end
    -- (v1.9) /ghc look dark (or cozy, classic): the look, and a reload to show it
    local look = m:match("^look%s+(%a+)$") or (m == "dark" and "dark") or nil
    if look == "parch" or look == "parchment" or look == "cozyclassic" then look = "parchment" end
    if look then
        if look ~= "dark" and look ~= "cozy" and look ~= "classic" and look ~= "parchment" then FT.Print(L["looks: parchment (Cozy classic), cozy, classic or dark."]) return end
        FT.S.look = look
        if ReloadUI then ReloadUI() end
        return
    end
    local page = (FT.Pages and FT.Pages[m]) or (Lab.INSIDE and Lab.INSIDE[m]) or (Lab.MOVED and Lab.MOVED[m])
    if m ~= "" and not page and not KNOWN[m] and not m:find("^rec") and not m:find("^look") then
        FT.Print(L["commands: /ghc (open), /ghc record (start or stop recording), /ghc version, /ghc practice, /ghc look dark, /ghc reset (window back to the middle)."])
    end
    return slash(msg)
end

-- (v1.9) testers never found the looks: the first time the window opens, one chat line says where they are
local show = FT.Show
function FT.Show(...)
    if FT.S and not FT.S.lookTip then
        FT.S.lookTip = true
        FT.Print(L["tip: Settings (top right) changes the look: Cozy, Classic or Dark. Or type /ghc look dark."])
    end
    return show(...)
end
