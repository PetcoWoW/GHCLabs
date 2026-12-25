-- GHCLabs: the Officer tab's pages (People, and the raider card), the test panel and the message check.
--   (Update 21, Jay, Dec 24: delete what nobody uses) the roster and comp planner, Raid-Helper, Raid mats and the
--   guild bank went. Call the raid moved to People.
local ADDON, FT = ...
local UI, L, D = FT.UI, FT.L, FT.Data
local Lab, Team = FT.Lab, FT.Team
local R, Test = FT.RaidRoster, FT.Test

local PAD, GAP = 14, 12
local function TS() return tonumber(FT.S and FT.S.textSize) or 0 end

local function Head(p, title)
    local t = UI.Title(p, 20, "text")
    t:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
    t:SetText(title)
    local lead = UI.Text(p, 13, "muted")
    lead:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -8)
    lead:SetPoint("RIGHT", -PAD, 0)
    return t, lead
end

---------------------------------------------------------------------------
-- Officer: Raiders (Update 20: the role lines are gone) - everyone by role, and the one picked's card, gear and bags.
-- A raider's name anywhere opens it (FT.OpenRaider).
---------------------------------------------------------------------------
local OR = {}
FT.Pages.oraiders = OR

function OR.Build(p)
    OR.title, OR.lead = Head(p, L["Raiders"])
    OR.left = CreateFrame("Frame", nil, p)
    OR.left:SetPoint("TOPLEFT", OR.lead, "BOTTOMLEFT", -2, -14)
    OR.left:SetPoint("BOTTOMLEFT", PAD, PAD)
    OR.left:SetWidth(330)
    OR.list = UI.List(OR.left, {
        rowHeight = UI.RowH(28),
        setup = function(row)
            row.word = UI.Text(row, 12, "muted", "RIGHT")
            row.word:SetPoint("RIGHT", -10, 0)
            row.word:SetWidth(UI.Size(12) * 6)
            row.text = UI.Text(row, 14, "text")
            row.text:SetPoint("LEFT", 10, 0)
            row.text:SetPoint("RIGHT", row.word, "LEFT", -6, 0)
        end,
        update = function(row, r)
            if r.head then
                row.word:SetText("")
                row.text:SetText(FT.C("accent", string.upper(r.head)))
                return
            end
            row.text:SetText(Lab.Who(r.name))
            local word = (r.word or ""):gsub(" " .. L["standing"] .. "$", "")
            row.word:SetText(word)
        end,
        onClick = function(r) if r.name then OR.selected = r.name; OR.Show() end end,
        isSelected = function(r) return r.name ~= nil and r.name == OR.selected end,
        onEnter = function(row, r) if r.name then Lab.PlayerTip(row, r.name) end end,
    })
    OR.list:SetPoint("TOPLEFT")
    OR.list:SetPoint("BOTTOMRIGHT")
    OR.card = FT.Profile.New(p)
    OR.card:SetPoint("TOPLEFT", OR.left, "TOPRIGHT", GAP, 0)
    OR.card:SetPoint("BOTTOMRIGHT", -PAD, PAD)
end

function OR.Show()
    OR.lead:SetText(L["Every raider by role. Click one: their card, gear and bags."])
    local by = {}
    for name, pl in pairs(D.players) do
        local role = pl.role or "none"
        by[role] = by[role] or {}
        table.insert(by[role], name)
    end
    local rows = {}
    local order = {}
    for _, r in ipairs(D.roles) do order[#order + 1] = { r.key, D.roleName[r.key] } end
    order[#order + 1] = { "none", L["No spec yet"] }
    for _, o in ipairs(order) do
        local names = by[o[1]]
        if names and #names > 0 then
            table.sort(names)
            rows[#rows + 1] = { head = o[2] }
            for _, n in ipairs(names) do rows[#rows + 1] = { name = n, word = FT.Memory.Standing(n).word } end
        end
    end
    OR.list:SetItems(rows, true)
    if not OR.selected or not D.players[OR.selected] then
        for _, r in ipairs(rows) do if r.name then OR.selected = r.name break end end
    end
    local name = OR.selected
    if name then FT.Profile.Fill(OR.card, name, name ~= D.me) end
end
FT.On("FT_BAGS_CHANGED", function() if OR.card and OR.card:IsVisible() then OR.Show() end end)

-- a raider's card, from anywhere (officers)
function FT.OpenRaider(who)
    OR.selected = who
    FT.Show("oraiders")
end

---------------------------------------------------------------------------
-- The test panel
---------------------------------------------------------------------------
local TP = {}
FT.TestPanel = TP
local panel

-- (Update 7) raiders get the loot drops only; officers get everything
local RAIDER_SCENES = { gold = true, three = true, group = true }
local SCENES = {
    { "gold", L["An epic drops"] }, { "three", L["3 drops at once"] }, { "group", L["Group loot drop"] },
    { "pass", L["Everyone passes"] }, { "ready", L["Ready check"] }, { "split", L["Two 10-man groups"] },
    { "fix", L["Something to fix"] },
}

local function BuildPanel()
    panel = CreateFrame("Frame", "GHCLabsTest", UIParent, UI.EdgeTemplate())
    panel:SetFrameStrata("HIGH")
    panel:SetToplevel(true)
    panel:SetSize(330, 100)
    panel:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -40, -160)
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    panel:SetScale(FT.S.scale or 1)
    UI.Skin(panel, "popup", "bg1")
    table.insert(UISpecialFrames, "GHCLabsTest")
    panel.title = UI.Title(panel, 16, "text")
    panel.title:SetPoint("TOPLEFT", 16, -14)
    panel.title:SetText(L["Test"])
    panel.titleFor = function(officer) panel.title:SetText(officer and L["Test"] or L["Try a loot drop"]) end
    panel.x = UI.CloseButton(panel, function() panel:Hide() end, 24)
    panel.x:SetPoint("TOPRIGHT", -4, -4)
    panel.tag = UI.Text(panel, 11, "orange", "RIGHT")
    panel.tag:SetPoint("RIGHT", panel.x, "LEFT", -6, 0)
    panel.tag:SetText(L["Only you see this"])
    panel.view = UI.Segmented(panel, { { "officer", L["See as officer"] }, { "raider", L["See as raider"] } }, function(v) Test.SetView(v) end, 28)
    panel.night = UI.Button(panel, L["Play a full raid night"], 298, 34, "primary", function() Test.Night() end)
    -- the one thing here that does reach people: a line to every copy in the guild, to check messages get through
    panel.msg = UI.Button(panel, L["Message check (reaches the guild)"], 298, 30, "default", function() FT.MessageCheck.Show() end)
    panel.tour = UI.Button(panel, L["Show me every screen"], 298, 30, "default", function() Test.Tour() end)
    panel.btns = {}
    for i, s in ipairs(SCENES) do
        panel.btns[i] = UI.Button(panel, s[2], 145, 30, "default", function() Test.Play(s[1]) end)
    end
    panel.note = UI.Text(panel, 11, "dim")
    panel.stop = UI.Button(panel, L["End test"], 298, 30, "default", function() Test.Stop(); TP.Draw() end)
end

function TP.Draw()
    if not panel then return end
    local y = 14 + UI.Size(16) + 14
    local officer = FT.Officers.IsMe()
    panel.titleFor(officer)
    panel.view:SetShown(officer)
    if officer then
        panel.view:ClearAllPoints()
        panel.view:SetPoint("TOPLEFT", 16, -y)
        panel.view:SetValue(FT.state.tools ~= false and "officer" or "raider")
        y = y + 28 + 10
    end
    panel.night:SetShown(officer)
    panel.tour:SetShown(officer)
    panel.msg:SetShown(officer)
    if officer then
        panel.night:ClearAllPoints()
        panel.night:SetPoint("TOPLEFT", 16, -y)
        y = y + 34 + 8
        panel.tour:ClearAllPoints()
        panel.tour:SetPoint("TOPLEFT", 16, -y)
        y = y + 30 + 8
        panel.msg:ClearAllPoints()
        panel.msg:SetPoint("TOPLEFT", 16, -y)
        y = y + 30 + 10
    end
    local n = 0
    for i, b in ipairs(panel.btns) do
        local show = officer or RAIDER_SCENES[SCENES[i][1]]
        b:SetShown(show and true or false)
        if show then
            n = n + 1
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 16 + ((n - 1) % 2) * 153, -(y + math.floor((n - 1) / 2) * 36))
        end
    end
    y = y + math.ceil(n / 2) * 36 + 6
    panel.note:ClearAllPoints()
    panel.note:SetPoint("TOPLEFT", 16, -y)
    local h = UI.Wrap(panel.note, not officer and L["Try a loot drop: you'll see the game's roll frame and what GHCLabs says about it. Nothing reaches anyone."]
        or (Test.on and L["Test mode is on: made-up raiders on every screen. Nothing reaches the guild or the raid."])
        or L["Any button starts test mode: made-up raiders on every screen, nothing reaches anyone."], 298)
    y = y + h + 10
    panel.stop:ClearAllPoints()
    panel.stop:SetPoint("TOPLEFT", 16, -y)
    panel.stop:SetShown(Test.on)
    if Test.on then y = y + 30 end
    panel:SetHeight(y + 16)
end

function TP.Show()
    if not panel then BuildPanel() end
    if not Test.on then Test.Start() end
    TP.Draw()
    panel:Show()
    panel:Raise()
end
function TP.Frame() return panel end
FT.On("FT_TEST_CHANGED", function() if panel and panel:IsShown() then TP.Draw() end end)

---------------------------------------------------------------------------
-- The message check: type a line, every GHCLabs copy in the guild gets it (a chat line on their screen) and
-- answers, so you see whose copy heard it. "Who has GHCLabs?" asks every copy to answer with its version.
-- Hidden addon messages, like everything else; it works in test mode too (it's meant to reach people).
---------------------------------------------------------------------------
local MC = {}
FT.MessageCheck = MC
local mcFrame
local log = {}         -- newest first: { t = time, text = line }
local sentAt = {}      -- id -> GetTime() when it went out
local heard = {}       -- id -> { names in order }
local function Short(n) return FT.Roster.Short(tostring(n or "")) end
local function Me() return FT.Me() end
local function Clean(text) return (tostring(text or ""):gsub("[\t|]", " "):gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 180)) end
local function Where()
    if IsInGuild and IsInGuild() then return "GUILD" end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
end
local function Log(text)
    table.insert(log, 1, { t = FT.Time(), text = text })
    while #log > 12 do table.remove(log) end
    if mcFrame and mcFrame:IsShown() then MC.Draw() end
end
local function NewID() return string.format("%s%d", Me() or "?", math.floor((GetTime() or 0) * 1000) % 1000000) end

function MC.Send(text)
    text = Clean(text)
    local ch = Where()
    if text == "" then return end
    if not ch then Log(FT.C("orange", L["Not in a guild or group: nobody to send to."])) return end
    local id = NewID()
    sentAt[id], heard[id] = GetTime(), {}
    FT.Comm.Raw(table.concat({ "CT", id, text }, "\t"), ch)
    local held = FT.Comm.Held()
    Log(FT.C("gold", L["You"]) .. ": " .. text .. "  " .. FT.C("dim", held and L["(waits for combat to end)"] or string.format(L["(sent to %s)"], ch:lower())))
end

function MC.Ping()
    local ch = Where()
    if not ch then Log(FT.C("orange", L["Not in a guild or group: nobody to ask."])) return end
    local id = NewID()
    sentAt[id], heard[id] = GetTime(), {}
    FT.Comm.Raw("CP\t" .. id, ch)
    Log(FT.C("gold", L["You"]) .. ": " .. FT.C("muted", L["who has GHCLabs? (answers come in below)"]))
end

-- someone's line: show it, and tell them it got here
FT.Comm.On("CT", function(f, sender)
    local who = Short(sender)
    if who == Me() then
        local id = f[2]
        if id and heard[id] and not heard[id].echo then heard[id].echo = true; Log(FT.C("dim", L["Your line went out: the game handed it back."])) end
        return
    end
    local text = Clean(f[3])
    if text == "" then return end
    FT.Print(FT.C("orange", L["Message check"]) .. "  " .. FT.Name(who) .. ": " .. text)
    Log(FT.Name(who) .. ": " .. text)
    FT.Comm.Raw("CA\t" .. tostring(f[2] or ""), "WHISPER", sender)
end)
-- "got it"
FT.Comm.On("CA", function(f, sender)
    local id, who = f[2], Short(sender)
    if not (id and heard[id]) or who == Me() then return end
    table.insert(heard[id], who)
    Log(FT.C("up", L["Got it"]) .. ": " .. FT.Name(who) .. FT.C("dim", string.format("  %.1fs", GetTime() - (sentAt[id] or GetTime()))))
end)
-- "who has GHCLabs?": every copy answers with its version
FT.Comm.On("CP", function(f, sender)
    if Short(sender) == Me() then return end
    FT.Comm.Raw("CQ\t" .. tostring(f[2] or "") .. "\t" .. tostring(FT.VERSION), "WHISPER", sender)
end)
FT.Comm.On("CQ", function(f, sender)
    local id, who = f[2], Short(sender)
    if not (id and heard[id]) then return end
    table.insert(heard[id], who)
    local v = tostring(f[3] or "?")
    local same = v == tostring(FT.VERSION)
    Log(FT.C("up", L["Has it"]) .. ": " .. FT.Name(who) .. "  " .. FT.C(same and "dim" or "gold", same and v or (v .. "  " .. L["(not your version)"]))
        .. FT.C("dim", string.format("  %.1fs", GetTime() - (sentAt[id] or GetTime()))))
end)

local function BuildMC()
    mcFrame = CreateFrame("Frame", "GHCLabsMessageCheck", UIParent, UI.EdgeTemplate())
    local f = mcFrame
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetSize(380, 300)
    f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -390, -160)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:SetScale(FT.S.scale or 1)
    UI.Skin(f, "popup", "bg1")
    table.insert(UISpecialFrames, "GHCLabsMessageCheck")
    f.title = UI.Title(f, 16, "text")
    f.title:SetPoint("TOPLEFT", 16, -14)
    f.title:SetText(L["Message check"])
    f.x = UI.CloseButton(f, function() f:Hide() end, 24)
    f.x:SetPoint("TOPRIGHT", -4, -4)
    f.lead = UI.Text(f, 12, "muted")
    f.box = UI.Input(f, 260, 26, L["Type a line for the guild's copies"], nil, function(text) MC.Send(text); f.box:SetValue("") end)
    f.send = UI.Button(f, L["Send"], 74, 26, "primary", function() MC.Send(f.box:GetText()); f.box:SetValue("") end)
    f.ping = UI.Button(f, L["Who has GHCLabs?"], 348, 28, "default", function() MC.Ping() end)
    f.lines = {}
    for i = 1, 12 do f.lines[i] = UI.Text(f, 12, "text") end
    f.empty = UI.Text(f, 12, "dim")
end

function MC.Draw()
    local f = mcFrame
    if not f then return end
    local W = 348
    local y = 14 + UI.Size(16) + 10
    f.lead:ClearAllPoints()
    f.lead:SetPoint("TOPLEFT", 16, -y)
    y = y + UI.Wrap(f.lead, L["Sends a hidden line to every GHCLabs copy in the guild. It shows in their chat, and each copy answers, so you see whose copy heard it."], W) + 10
    f.box:ClearAllPoints()
    f.box:SetPoint("TOPLEFT", 16, -y)
    f.box:SetWidth(W - 74 - 8)
    f.send:ClearAllPoints()
    f.send:SetPoint("LEFT", f.box, "RIGHT", 8, 0)
    y = y + UI.ControlH(26) + 8
    f.ping:ClearAllPoints()
    f.ping:SetPoint("TOPLEFT", 16, -y)
    y = y + UI.ControlH(28) + 12
    local lh = UI.Size(12) + 6
    f.empty:ClearAllPoints()
    f.empty:SetPoint("TOPLEFT", 16, -y)
    f.empty:SetText(#log == 0 and L["Nothing yet. Send a line, or ask who has GHCLabs."] or "")
    for i, fs in ipairs(f.lines) do
        local e = log[i]
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", 16, -(y + (i - 1) * lh))
        fs:SetWidth(W)
        if e then UI.FitBits(fs, FT.C("dim", date("%H:%M", e.t)) .. "  " .. e.text) else fs:SetText("") end
    end
    y = y + math.max(1, #log) * lh + 12
    f:SetHeight(y)
end

function MC.Show()
    if not mcFrame then BuildMC() end
    MC.Draw()
    mcFrame:Show()
    mcFrame:Raise()
end
function MC.Frame() return mcFrame end

---------------------------------------------------------------------------
-- Officer: People. Who the officers are (the guild's leaders always; anyone a leader makes one), and everyone
-- else: their line, attendance, whether they have GHCLabs. Leaders: Make officer on any row.
---------------------------------------------------------------------------
local PE = {}
FT.Pages.people = PE

local function Everyone()
    local seen, out = {}, {}
    local function Add(n) if n and not seen[n] then seen[n] = true; out[#out + 1] = n end end
    for n in pairs(D.players or {}) do Add(n) end
    for _, n in ipairs(FT.Roster.List()) do Add(n) end
    for _, o in ipairs(FT.Officers.List()) do Add(o.name) end
    table.sort(out)
    return out
end

-- (Update 3) People, simpler (Jay: too busy): one line of counts, filters, one clean line per raider, and a side
-- panel with everything for whoever you click (spec and Unlock, raid jobs incl. main tank and off-tank, Make
-- officer, attendance, waiting, enchants, passes, version).
local filter, picked = "all", nil
local function Status(n)
    if not (FT.db.roster[n] or n == D.me) then return L["no GHCLabs"], "down" end
    if D.live and FT.Ready then
        local x = FT.Ready.Of(n)
        if not x.current then return L["needs: update"], "gold" end
        if not x.spec then return L["needs: spec"], "gold" end
        if not x.locked then return L["needs: spec lock"], "gold" end
        if x.ench and x.enchOf and x.enchOf > 0 and x.ench < x.enchOf then return L["needs: enchants"], "gold" end
        return L["ready"], "up"
    end
    local spec, locked = Team.SpecOf(n)
    if not spec then return L["needs: spec"], "gold" end
    if not locked then return L["needs: spec lock"], "gold" end
    return L["ready"], "up"
end
local function Tags(n)
    local t = {}
    if Team.IsCore and Team.IsCore(n) then t[#t + 1] = FT.C("up", L["core"]) end
    local roles = R.Roles(n)
    for _, r0 in ipairs(R.ROLES) do if roles[r0[1]] then t[#t + 1] = r0[2] end end
    if FT.Officers.IsLeader(n) then t[#t + 1] = L["guild leader"] elseif FT.Officers.Is(n) then t[#t + 1] = L["Officer"] end
    return t
end
local function IsTank(n)
    local roles = R.Roles(n)
    return roles.maintank or roles.offtank or R.RoleOf(n) == "tank"
end

function PE.Build(p)
    PE.title, PE.lead = Head(p, L["People"])
    PE.copy = UI.Button(p, L["Copy for Discord"], nil, 24, "default", function()
        Lab.ShowCopy(L["Who still needs what"], FT.Ready.Discord(), L["Copy it, then paste it in Discord."])
    end)
    PE.copy:FitText(26)
    PE.copy:SetPoint("TOPRIGHT", -PAD, -PAD)
    PE.recap = UI.Button(p, L["Night recap"], nil, 24, "default", function() FT.Recap.Show() end)
    PE.recap:FitText(26)
    PE.recap:SetPoint("RIGHT", PE.copy, "LEFT", -8, 0)
    -- (Update 21) Call the raid (it was on Roster): a banner for everyone online with GHCLabs (Extra/UI12.lua)
    PE.call = UI.Button(p, L["Call the raid"], nil, 24, "primary", function() FT.RaidCall.Open() end)
    PE.call:FitText(26)
    PE.call:SetTip(L["Call the raid"], L["A banner with the ready-check sound for everyone online with GHCLabs: Coming, Late or Can't tonight. Officers only, once every 5 minutes."])
    PE.call:SetPoint("RIGHT", PE.recap, "LEFT", -8, 0)
    PE.lead:SetPoint("RIGHT", PE.call, "LEFT", -12, 0)
    -- the counts: click to copy who still needs what (and errors, feedback) for Discord
    PE.errs = CreateFrame("Button", nil, p)
    PE.errs:SetPoint("TOPLEFT", PE.lead, "BOTTOMLEFT", 0, -10)
    PE.errs:SetPoint("RIGHT", -PAD, 0)
    PE.errs:SetHeight(UI.RowH(18))
    PE.errs.text = UI.Text(PE.errs, 14, "text")
    PE.errs.text:SetPoint("LEFT")
    PE.errs.text:SetPoint("RIGHT")
    PE.errs:SetScript("OnClick", function() Lab.ShowCopy(L["Who still needs what"], FT.Ready.Discord(), L["Copy it, then paste it in Discord."]) end)
    -- the filters, and the longest dry spells beside them
    PE.filter = UI.Segmented(p, { { "all", L["All"] }, { "needs", L["Needs something"] }, { "tanks", L["Tanks"] }, { "officers", L["Officers"] } },
        function(v) filter = v; PE.Show() end, 22)
    PE.filter:SetPoint("TOPLEFT", PE.errs, "BOTTOMLEFT", 0, -10)
    PE.dry = UI.Text(p, 12, "muted", "RIGHT")
    PE.dry:SetPoint("LEFT", PE.filter, "RIGHT", 16, 0)
    PE.dry:SetPoint("RIGHT", -PAD, 0)
    -- the side panel: whoever you clicked
    local sd = UI.Panel(p, "bg2", "line")
    PE.side = sd
    sd:SetWidth(UI.Size(14) * 22)
    -- below the filters, on the right (the counts line runs the page's width)
    sd:SetPoint("TOPRIGHT", PE.errs, "BOTTOMRIGHT", 0, -(UI.ControlH(22) + 20))
    sd:SetPoint("BOTTOM", 0, PAD)
    sd.name = UI.Title(sd, 16, "text")
    sd.name:SetPoint("TOPLEFT", 14, -12)
    sd.name:SetPoint("RIGHT", -14, 0)
    sd.spec = UI.Text(sd, 13, "muted")
    sd.spec:SetPoint("TOPLEFT", sd.name, "BOTTOMLEFT", 0, -4)
    sd.spec:SetPoint("RIGHT", -14, 0)
    sd.unlock = UI.Button(sd, L["Unlock spec"], nil, 22, "default", function()
        if picked and Team.UnlockSpec(picked) then FT.Print(string.format(L["%s's spec is unlocked: they can pick again."], picked)) end
        PE.Show()
    end)
    sd.unlock:FitText(24)
    sd.unlock:SetPoint("TOPLEFT", sd.spec, "BOTTOMLEFT", 0, -8)
    -- (Update 21, Jay Dec 24) core raider: rolls before raiders who aren't, when the officers tagged anyone
    sd.core = UI.Check(sd, L["Core raider: rolls first"], function(on) if picked then Team.SetCore(picked, on and true or false); PE.Show() end end)
    sd.core:SetTip(L["Core raider"], L["On a roll, core raiders go first: someone not core rolls only when no core raider is on the list. Tag nobody and the rule does nothing."])
    sd.jobsTitle = UI.Text(sd, 12, "accent")
    sd.jobsTitle:SetPoint("TOPLEFT", sd.unlock, "BOTTOMLEFT", 0, -12)
    sd.jobsTitle:SetText(L["Raid jobs"])
    sd.jobs = {}
    for i, r0 in ipairs(R.ROLES) do
        local c = UI.Check(sd, r0[2], function(on) if picked then R.SetRole(picked, r0[1], on and true or false); PE.Show() end end)
        c.key = r0[1]
        sd.jobs[i] = c
    end
    sd.facts = UI.Text(sd, 13, "text")
    sd.officer = UI.Button(sd, "", nil, 24, "default")
    sd.officer:SetPoint("BOTTOMLEFT", 14, 12)
    sd.officer:SetPoint("BOTTOMRIGHT", -14, 12)
    -- the list: one line each
    PE.list = UI.List(p, {
        rowHeight = UI.RowH(30),
        setup = function(row)
            row.status = UI.Text(row, 12, "up", "RIGHT")
            row.status:SetPoint("RIGHT", -10, 0)
            row.status:SetWidth(UI.Size(12) * 10)
            row.word = UI.Text(row, 12, "muted")
            row.word:SetPoint("LEFT", 10 + UI.Size(14) * 8, 0)
            row.word:SetWidth(UI.Size(12) * 15)
            row.text = UI.Text(row, 14, "text")
            row.text:SetPoint("LEFT", 10, 0)
            row.text:SetPoint("RIGHT", row.word, "LEFT", -6, 0)
            row.tags = UI.Text(row, 12, "accent")
            row.tags:SetPoint("LEFT", row.word, "RIGHT", 6, 0)
            row.tags:SetPoint("RIGHT", row.status, "LEFT", -8, 0)
            row.sel = UI.Tex(row, "BACKGROUND", "sel", 0.10)
            row.sel:SetAllPoints()
        end,
        update = function(row, n)
            row.who = n
            UI.FitBits(row.text, Lab.Who(n))
            local spec, locked = Team.SpecOf(n)
            UI.FitBits(row.word, spec and ((Team.SpecName(spec) or spec) .. (locked and FT.C("up", " " .. L["locked"]) or FT.C("gold", " " .. L["not locked"]))) or FT.C("dim", L["no spec yet"]))
            UI.FitBits(row.tags, table.concat(Tags(n), " · "))
            local st, col = Status(n)
            UI.FitBits(row.status, FT.C(col, st))
            row.sel:SetShown(n == picked)
        end,
        onClick = function(n) picked = n; PE.Show() end,
        onEnter = function(row, n) Lab.PlayerTip(row, n) end,
    })
    PE.list:SetPoint("TOPLEFT", PE.filter, "BOTTOMLEFT", -8, -10)
    PE.list:SetPoint("BOTTOMRIGHT", sd, "BOTTOMLEFT", -10, 0)
end

-- the side panel for one raider
function PE.Side(n)
    local sd = PE.side
    if not n then sd:Hide() return end
    sd:Show()
    local Off = FT.Officers
    local leader, officer = Off.IsLeader(n), Off.Is(n)
    local p0 = D.players[n] or {}
    UI.FitBits(sd.name, Lab.Who(n))
    local spec, locked = Team.SpecOf(n)
    UI.FitBits(sd.spec, spec and ((Team.SpecName(spec) or spec) .. "  ·  " .. (locked and FT.C("up", L["locked"]) or FT.C("gold", L["not locked"]))) or FT.C("dim", L["no spec yet"]))
    local isOff = Lab.Officer()
    sd.unlock:SetShown(isOff and locked == true)
    -- raid jobs, two columns
    local roles = R.Roles(n)
    local colW = (sd:GetWidth() or 300) / 2 - 14
    local top = sd.unlock:IsShown() and sd.unlock or sd.spec
    sd.core:ClearAllPoints()
    sd.core:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -8)
    sd.core:SetShown(isOff and true or false)
    if sd.core.SetChecked then sd.core:SetChecked(Team.IsCore(n)) end
    if isOff then top = sd.core end
    sd.jobsTitle:ClearAllPoints()
    sd.jobsTitle:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -12)
    local showJobs = isOff and FT.Feature("raidRoles")
    sd.jobsTitle:SetShown(showJobs and true or false)
    local y = 0
    for i, c in ipairs(sd.jobs) do
        c:ClearAllPoints()
        local col, rowI = (i - 1) % 2, math.floor((i - 1) / 2)
        c:SetPoint("TOPLEFT", sd.jobsTitle, "BOTTOMLEFT", col * colW, -6 - rowI * UI.RowH(22))
        if c.SetChecked then c:SetChecked(roles[c.key] and true or false) end
        c:SetShown(showJobs and true or false)
        y = rowI
    end
    -- the facts
    local att = string.format(L["%d of %d raids"], math.min(p0.att or 0, D.raids or 1), math.max(1, D.raids or 1))
    local m = FT.Factors.Mine and FT.Factors.Mine(n)
    local lines = {
        FT.C("muted", L["Attendance"]) .. "  " .. att,
        FT.C("muted", L["Roll bonus"]) .. "  " .. (m and string.format(L["+%d prepared, +%d gear"], FT.Score.PREP, m.gear or 0) or "-"),
    }
    if D.live and FT.Ready and (FT.db.roster[n] or n == D.me) then
        local x = FT.Ready.Of(n)
        if x.ench and x.enchOf and x.enchOf > 0 then
            lines[#lines + 1] = FT.C("muted", L["Enchants"]) .. "  " .. string.format(L["%s of %d"], (x.ench % 1 == 0) and tostring(x.ench) or string.format("%.1f", x.ench), x.enchOf)
        end
        lines[#lines + 1] = FT.C("muted", L["GHCLabs"]) .. "  " .. (x.current and FT.C("up", tostring(x.ver or "?") .. ", " .. L["up to date"]) or FT.C("gold", tostring(x.ver or "?") .. ", " .. L["old version"]))
    elseif not (FT.db.roster[n] or n == D.me) then
        lines[#lines + 1] = FT.C("down", L["no GHCLabs"])
    end
    sd.facts:ClearAllPoints()
    if showJobs then sd.facts:SetPoint("TOPLEFT", sd.jobsTitle, "BOTTOMLEFT", 0, -12 - (y + 1) * UI.RowH(22))
    else sd.facts:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -12) end
    UI.Wrap(sd.facts, table.concat(lines, "\n"), (sd:GetWidth() or 300) - 28)
    -- officers: the guild's leaders make them
    local canSet = Off.IsLeaderMe() and not leader
    sd.officer:SetShown(canSet)
    if canSet then
        sd.officer:SetLabel(officer and L["Remove officer"] or L["Make officer"])
        sd.officer.onClick = function()
            Off.Set(n, not officer)
            FT.Print(string.format(officer and L["%s is no longer an officer."] or L["%s is now an officer."], n))
            PE.Show()
        end
    end
end

function PE.Select(n) picked = n; PE.Show() end

function PE.Show()
    PE.lead:SetText(L["Click someone: their spec, raid jobs, passes and more are on the right."])
    local all = Everyone()
    -- the counts
    local ready, have, old = 0, 0, 0
    local shown = {}
    -- (Update 14, Jay: counts don't help) who to nudge, by name, grouped by what they need
    local nudge, order = {}, { L["needs: update"], L["needs: spec"], L["needs: spec lock"], L["needs: enchants"], L["no GHCLabs"] }
    for _, n in ipairs(all) do
        local st = Status(n)
        if st ~= L["no GHCLabs"] then have = have + 1 end
        if st == L["ready"] then ready = ready + 1 end
        if st == L["needs: update"] then old = old + 1 end
        if st ~= L["ready"] then nudge[st] = nudge[st] or {}; table.insert(nudge[st], n) end
        local keep = filter == "all" or (filter == "needs" and st ~= L["ready"]) or (filter == "tanks" and IsTank(n))
            or (filter == "officers" and FT.Officers.Is(n))
        if keep then shown[#shown + 1] = n end
    end
    local errs = FT.Ready.Errors()
    local fbs = FT.Feedback and FT.Feedback.List() or {}
    local NUDGE = { [L["needs: update"]] = L["Update"], [L["needs: spec"]] = L["Pick a spec"], [L["needs: spec lock"]] = L["Lock spec"],
        [L["needs: enchants"]] = L["Enchants"], [L["no GHCLabs"]] = L["No GHCLabs"] }
    local bits = {}
    for _, st in ipairs(order) do
        local list = nudge[st]
        if list and #list > 0 then
            table.sort(list)
            local names = #list > 4 and (table.concat(list, ", ", 1, 4) .. string.format(L[" +%d"], #list - 4)) or table.concat(list, ", ")
            bits[#bits + 1] = FT.C("gold", NUDGE[st] .. ":") .. " " .. names
        end
    end
    if #bits == 0 then bits[1] = FT.C("up", L["Everyone's ready."]) end
    -- error reports and feedback only when there are some, and only as a count to copy
    if #errs + #fbs > 0 then bits[#bits + 1] = FT.C("muted", string.format(L["%d reports to copy"], #errs + #fbs)) end
    UI.FitBits(PE.errs.text, table.concat(bits, "  ·  "))
    PE.filter:SetValue(filter)
    local low = FT.Factors.LeastReady and FT.Factors.LeastReady(3) or {}
    local db = {}
    for i, r in ipairs(low) do db[#db + 1] = FT.Name(r.who) .. FT.C("muted", " +" .. tostring(r.gear)) end
    UI.FitBits(PE.dry, FT.C("muted", L["Smallest gear bonus:"]) .. " " .. (#db > 0 and table.concat(db, "  ·  ") or FT.C("dim", L["nobody yet"])))
    if picked then
        local still = false
        for _, n in ipairs(shown) do if n == picked then still = true end end
        if not still then picked = nil end
    end
    picked = picked or shown[1]
    PE.list:SetItems(shown, true)
    PE.Side(picked)
end
FT.On("FT_RANKS_CHANGED", function() if PE.list and PE.list:IsVisible() then PE.Show() end end)
FT.On("FT_ERRORS", function() if PE.list and PE.list:IsVisible() then PE.Show() end end)

-- someone new says hello: a leader's copy tells them who the officers are
local catchOfficers = Team.CatchUpMore
function Team.CatchUpMore(name, theirStamp)
    if catchOfficers then catchOfficers(name, theirStamp) end
    local o = FT.db.shared.officers
    if FT.Officers.IsLeaderMe() and o and (o.ts or 0) > (theirStamp or 0) then FT.Officers.Send("WHISPER", name) end
end
