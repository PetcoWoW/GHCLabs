-- GHCLabs (Update 18): Call the raid. Jay, Dec 12: "closer to raid time when I want to ping somebody, it pings
-- everybody that is on that roster who's in game". An officer types a line ("Hyjal in 15, invites going out") and
-- sends it; every copy of GHCLabs online in the guild (and the raid) shows it as a banner at the top of the screen,
-- with the ready-check sound and Coming / Late / Can't tonight. The answers come back to the officers.
--   Only an officer's Send ever brings it up: nothing automatic. Once every 5 minutes. Never in combat or a boss
--   fight (it waits for the fight to end). It fades after a minute if ignored. Raiders can turn the banner or the
--   sound off in Settings (the line still goes to their chat).
--   (The "no pop-ups, no sounds" rule is Wolf's, not GHCLabs': Jay, Dec 12.)
local ADDON, FT = ...
local UI, L, Comm = FT.UI, FT.L, FT.Comm

local RC = {}
FT.RaidCall = RC

RC.GAP = 300        -- seconds between two calls
RC.SHOW = 60        -- seconds the banner stays if ignored
RC.LATE = 300       -- a call older than this when the fight ends isn't shown
RC.ANSWERS = { "coming", "late", "no" }
local WORD = { coming = L["Coming"], late = L["Late"], no = L["Can't tonight"] }
local COLOR = { coming = "up", late = "accent", no = "down" }

local function Short(n) return FT.Roster and FT.Roster.Short and FT.Roster.Short(n) or n end

-- the calls an officer has seen: { id, text, by, t, answers = { who = "coming" } }
RC.calls = {}
RC.lastSent = nil
local function Find(id) for _, c in ipairs(RC.calls) do if c.id == id then return c end end end
function RC.Latest() return RC.calls[#RC.calls] end

-- how many others are online with GHCLabs (every copy answers a newcomer, so the count is the same everywhere)
function RC.Reach()
    return math.max(0, (FT.Roster.OnlineNow and FT.Roster.OnlineNow() or 1) - 1)
end
function RC.Wait()
    if not RC.lastSent then return 0 end
    return math.max(0, RC.GAP - (FT.Time() - RC.lastSent))
end

function RC.Send(text)
    text = (text or ""):gsub("[\t\n]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" or not FT.Officers.IsMe() then return false end
    if RC.Wait() > 0 then return false end
    if #text > 120 then text = text:sub(1, 120) end
    local id = tostring(math.floor(FT.Time())) .. tostring(math.random(10, 99))
    local c = { id = id, text = text, by = FT.Me(), t = FT.Time(), answers = {}, reach = RC.Reach() }
    RC.calls[#RC.calls + 1] = c
    RC.lastSent = FT.Time()
    local msg = table.concat({ "RC", id, text }, "\t")
    Comm.Send(msg, "GUILD")
    if IsInRaid and IsInRaid() then Comm.Send(msg, "RAID") end
    FT.Fire("FT_RAIDCALL")
    return true
end

-- a call heard: only from an officer, once
local pending
local function Busy()
    return (InCombatLockdown and InCombatLockdown()) or (IsEncounterInProgress and IsEncounterInProgress()) or false
end
function RC.Show(c)
    if Busy() then pending = c return end
    pending = nil
    if FT.Time() - (c.t or 0) > RC.LATE then return end
    if FT.S.callSound ~= false and PlaySound then
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960, "Master")
    end
    if FT.S.callBanner == false then
        FT.Print(FT.C("accent", string.format(L["%s: %s"], c.by, c.text)) .. "  " .. FT.C("muted", L["(type /ghc call to answer)"]))
        RC.heard = c
        FT.Fire("FT_RAIDCALL")
        return
    end
    RC.heard = c
    RC.DrawBanner()
end
Comm.On("RC", function(f, sender)
    local by = Short(sender)
    local id, text = f[2], f[3]
    if not (id and text) or not FT.Officers.Is(by) then return end
    if Find(id) or (RC.heard and RC.heard.id == id) then return end
    local c = { id = id, text = text, by = by, t = FT.Time(), answers = {} }
    if FT.Officers.IsMe() then RC.calls[#RC.calls + 1] = c; FT.Fire("FT_RAIDCALL") end
    if by == FT.Me() then return end
    RC.Show(c)
end)
FT.On("PLAYER_REGEN_ENABLED", function() if pending then RC.Show(pending) end end)
FT.On("ENCOUNTER_END", function() if pending then C_Timer.After(1, function() if pending then RC.Show(pending) end end) end end)

-- an answer: to the officers (the guild, and the raid for anyone outside it)
function RC.Answer(what)
    local c = RC.heard
    if not (c and WORD[what]) then return end
    c.mine = what
    local msg = table.concat({ "RA", c.id, what }, "\t")
    Comm.Send(msg, "GUILD")
    if IsInRaid and IsInRaid() then Comm.Send(msg, "RAID") end
    RC.HideBanner()
    FT.Fire("FT_RAIDCALL")
end
Comm.On("RA", function(f, sender)
    local c = Find(f[2])
    if not (c and WORD[f[3]]) then return end
    c.answers[Short(sender)] = f[3]
    FT.Fire("FT_RAIDCALL")
end)

-- the answers, for the officer's panel: { coming = { names }, late, no, quiet = { names }, offline = n }
function RC.Tally(c)
    local t = { coming = {}, late = {}, no = {}, quiet = {}, offline = 0 }
    if not c then return t end
    for who, a in pairs(c.answers) do t[a][#t[a] + 1] = who end
    -- no answer: the roster, online now with the addon, who haven't answered
    local online = FT.Officers.online and next(FT.Officers.online) ~= nil
    for who in pairs(FT.db and FT.db.roster or {}) do
        if who ~= c.by and not c.answers[who] then
            if FT.Roster.Heard and FT.Roster.Heard(who) and (not online or FT.Officers.Online(who)) then t.quiet[#t.quiet + 1] = who
            else t.offline = t.offline + 1 end
        end
    end
    for _, k in ipairs({ "coming", "late", "no", "quiet" }) do table.sort(t[k]) end
    return t
end

---------------------------------------------------------------------------
-- the banner (raiders)
---------------------------------------------------------------------------
local banner
local BW = 420
local function BuildBanner()
    banner = CreateFrame("Frame", "GHCLabsCall", UIParent, BackdropTemplateMixin and "BackdropTemplate" or UI.EdgeTemplate())
    banner:SetFrameStrata("DIALOG")
    banner:SetSize(BW, UI.RowH(84))
    banner:SetPoint("TOP", UIParent, "TOP", 0, -120)
    banner:SetScale(FT.S.scale or 1)
    banner:EnableMouse(true)
    if not (FT.RollWing and FT.RollWing.GameSkin and FT.RollWing.GameSkin(banner)) then UI.Skin(banner, "popup", "bg1") end
    banner.brand = UI.Text(banner, 11, "accent")
    banner.brand:SetPoint("TOPLEFT", 12, -10)
    banner.brand:SetText("GHCLabs")
    banner.x = UI.CloseButton(banner, function() RC.HideBanner() end, 22)
    banner.x:SetPoint("TOPRIGHT", -4, -4)
    banner.text = UI.Title(banner, 15, "accent")
    banner.text:SetPoint("TOPLEFT", banner.brand, "BOTTOMLEFT", 0, -6)
    banner.text:SetPoint("RIGHT", -12, 0)
    banner.btns = {}
    local bw = (BW - 24 - 12) / 3
    for i, k in ipairs(RC.ANSWERS) do
        local b = UI.Button(banner, WORD[k], bw, 28, "default", function() RC.Answer(k) end)
        UI.SetTextColor(b.label, COLOR[k])
        b:SetPoint("BOTTOMLEFT", 12 + (i - 1) * (bw + 6), 10)
        banner.btns[i] = b
    end
end
function RC.DrawBanner()
    local c = RC.heard
    if not c or c.mine then RC.HideBanner() return end
    if not banner then BuildBanner() end
    UI.FitBits(banner.text, string.format(L["%s: %s"], c.by, c.text))
    banner:Show()
    local id = c.id
    C_Timer.After(RC.SHOW, function() if RC.heard and RC.heard.id == id and banner then banner:Hide() end end)
end
function RC.HideBanner() if banner then banner:Hide() end end
RC.Banner = function() return banner end

---------------------------------------------------------------------------
-- the officer's panel (Officer, Roster: Call the raid)
---------------------------------------------------------------------------
local panel
local PW, PAD = 400, 12
local function BuildPanel()
    panel = CreateFrame("Frame", "GHCLabsCallPanel", UIParent, BackdropTemplateMixin and "BackdropTemplate" or UI.EdgeTemplate())
    panel:SetFrameStrata("DIALOG")
    panel:SetSize(PW, 260)
    panel:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
    panel:SetScale(FT.S.scale or 1)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    panel:SetClampedToScreen(true)
    UI.Skin(panel, "popup", "bg1")
    panel.title = UI.Title(panel, 15, "accent")
    panel.title:SetPoint("TOPLEFT", PAD, -PAD)
    panel.title:SetText(L["Call the raid"])
    panel.x = UI.CloseButton(panel, function() panel:Hide() end, 24)
    panel.x:SetPoint("TOPRIGHT", -4, -4)
    panel.reach = UI.Text(panel, 11, "muted", "RIGHT")
    panel.reach:SetPoint("RIGHT", panel.x, "LEFT", -8, 0)
    panel.send = UI.Button(panel, L["Send"], 90, 26, "primary", function()
        if RC.Send(panel.input:GetText()) then panel.input:SetText(""); panel.input:ClearFocus() end
        RC.DrawPanel()
    end)
    panel.send:SetPoint("TOPRIGHT", -PAD, -40)
    panel.input = UI.Input(panel, PW - 2 * PAD - 100, 26, L["Hyjal in 15, invites going out"], nil, function() panel.send.onClick() end)
    panel.input:SetPoint("TOPLEFT", PAD, -40)
    panel.input:SetMaxLetters(120)
    panel.note = UI.Text(panel, 11, "dim")
    panel.note:SetPoint("TOPLEFT", panel.input, "BOTTOMLEFT", 0, -6)
    panel.note:SetPoint("RIGHT", -PAD, 0)
    panel.head = UI.Text(panel, 12, "muted")
    panel.lines = {}
    for i, k in ipairs({ "coming", "late", "no", "quiet" }) do
        local t = UI.Text(panel, 12, "text")
        t:SetWidth(PW - 2 * PAD)
        panel.lines[i] = t
    end
end
function RC.DrawPanel()
    if not panel then BuildPanel() end
    local n = RC.Reach()
    panel.reach:SetText(string.format(L["Online with GHCLabs: %d"], n))
    panel.send:SetLabel(string.format(L["Send to %d"], n))
    local wait = RC.Wait()
    panel.send:SetUsable(wait == 0)
    UI.FitBits(panel.note, wait > 0 and string.format(L["Next call in %d:%02d (once every 5 minutes)."], math.floor(wait / 60), wait % 60)
        or L["A banner and the ready-check sound for everyone online with GHCLabs. Officers only."])
    local c = RC.Latest()
    local y = -40 - UI.ControlH(26) - 30
    if c then
        panel.head:ClearAllPoints()
        panel.head:SetPoint("TOPLEFT", PAD, y)
        panel.head:SetPoint("RIGHT", -PAD, 0)
        UI.FitBits(panel.head, string.format(L["Answers to \"%s\""], c.text))
        panel.head:Show()
        y = y - 20
        local t = RC.Tally(c)
        local words = {
            FT.C("up", string.format(L["Coming (%d)"], #t.coming)) .. "  " .. table.concat(t.coming, ", "),
            FT.C("accent", string.format(L["Late (%d)"], #t.late)) .. "  " .. table.concat(t.late, ", "),
            FT.C("down", string.format(L["Can't tonight (%d)"], #t.no)) .. "  " .. table.concat(t.no, ", "),
            FT.C("muted", string.format(L["No answer (%d)"], #t.quiet)) .. "  " .. table.concat(t.quiet, ", ")
                .. FT.C("dim", "  ·  " .. string.format(L["offline (%d)"], t.offline)),
        }
        for i, fs in ipairs(panel.lines) do
            local h = UI.Wrap(fs, words[i], PW - 2 * PAD)
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", PAD, y)
            fs:Show()
            y = y - h - 6
        end
    else
        panel.head:Hide()
        for _, fs in ipairs(panel.lines) do fs:Hide() end
    end
    panel:SetHeight(-y + PAD)
    panel:Show()
end
function RC.Open()
    if not FT.Officers.IsMe() then
        if RC.heard and not RC.heard.mine then RC.DrawBanner() else FT.Print(L["Only officers call the raid."]) end
        return
    end
    RC.DrawPanel()
end
RC.Panel = function() return panel end
FT.On("FT_RAIDCALL", function() if panel and panel:IsShown() then RC.DrawPanel() end end)
