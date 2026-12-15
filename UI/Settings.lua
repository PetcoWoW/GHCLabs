-- GHCLabs: Settings. The look, the text size and the window, as in Wolf.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L

local P = {}
FT.Pages.settings = P

local PAD = 18

local function Row(p, y, label, hint)
    local t = UI.Text(p, 14, "text")
    t:SetPoint("TOPLEFT", PAD, y)
    t:SetText(label)
    local h = UI.Text(p, 12, "dim")
    h:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -4)
    h:SetText(hint or "")
    return t, h
end

function P.Build(p)
    local title = UI.Text(p, 17, "accent")
    title:SetPoint("TOPLEFT", PAD, -PAD)
    title:SetText(L["Settings"])

    local step = UI.RowH(56)
    local y = -PAD - 40
    Row(p, y, L["Look"], L["Cozy: warm leather. Cozy classic: the game's plain box, parchment to read. Classic: the game's stone frames. Dark: darker and flatter. Takes a reload."])
    P.look = UI.Segmented(p, { { "cozy", L["Cozy"] }, { "parchment", L["Cozy classic"] }, { "classic", L["Classic"] }, { "dark", L["Dark"] } }, function(v)
        FT.S.look = v
        P.reload:Show()
    end, 22)
    P.look:SetPoint("TOPLEFT", 360, y)

    y = y - step
    Row(p, y, L["Text size"], L["Bigger text everywhere. Takes a reload."])
    P.size = UI.Segmented(p, { { 0, L["Normal"] }, { 1, L["Larger"] }, { 2, L["Largest"] } }, function(v)
        FT.S.textSize = v
        P.reload:Show()
    end, 22)
    P.size:SetPoint("TOPLEFT", 360, y)

    y = y - step
    Row(p, y, L["Window"], L["Put it back in the middle of the screen (or type /ghc reset). Keys open it in one press."])
    local reset = UI.Button(p, L["Put it back"], nil, 22, "default", function() FT.ResetWindow() end)
    reset:FitText(26)
    reset:SetPoint("TOPLEFT", 360, y)
    -- (Update 5) one key in: set Shift-G and Ctrl-G where nothing else uses them
    P.keys = UI.Button(p, L["Set suggested keys"], nil, 22, "default", function()
        local set, skipped, combat = FT.Keys.Suggest()
        if combat then P.keysNote:SetText(L["Not in combat. Try again after the fight."]) return end
        local t = FT.Keys.Text()
        if skipped and #skipped > 0 then
            P.keysNote:SetText((t ~= "" and (t .. ". ") or "") .. table.concat(skipped, ", ") .. " " .. L["already does something; pick your own in Key Bindings > AddOns."])
        else P.keysNote:SetText(t ~= "" and t or L["Pick keys in Key Bindings > AddOns."]) end
    end)
    P.keys:FitText(26)
    P.keys:SetPoint("LEFT", reset, "RIGHT", 12, 0)
    P.keys:SetTip(L["Set suggested keys"], L["Shift-G opens GHC Labs, Ctrl-G opens Me. Only keys nothing else uses. Change them any time in the game's Key Bindings, under AddOns."])
    P.keysNote = UI.Text(p, 11, "dim")
    P.keysNote:SetPoint("LEFT", P.keys, "RIGHT", 10, 0)
    P.keysNote:SetWidth(300)
    P.keysNote:SetJustifyH("LEFT")

    -- the small loot window when items drop (Extra/UI5.lua)
    y = y - step
    Row(p, y, L["Loot rolls"], FT.Feature("mug") and L["The mug in the corner. Quiet in pugs."] or L["On the game's roll frame. Quiet in pugs."])
    P.lootWin = UI.Check(p, L["Show it"], function(on)
        FT.S.lootWin = on and true or false
        if not on then FT.LootWin.Clear() end
    end)
    P.lootWin:SetPoint("TOPLEFT", 360, y)
    local lwReset = UI.Button(p, L["Put it back"], nil, 22, "default", function()
        if FT.ResetLootWindow then FT.ResetLootWindow() else FT.db.lootPos = nil end
        -- (Update 19) the mug too
        if FT.Mug and FT.Mug.Reset then FT.Mug.Reset() end
    end)
    lwReset:FitText(26)
    -- (Update 14, Jay: controls floated off on their own) each row's controls follow one another from the same column
    lwReset:SetPoint("LEFT", P.lootWin, "RIGHT", 24, 0)
    -- (v1.10) how big it is, on the same row: raiders said it covered too much
    P.lootSize = UI.Segmented(p, { { 0.8, L["Small"] }, { 1, L["Normal"] }, { 1.15, L["Large"] } }, function(v)
        FT.S.lootSize = v
        if FT.LootWindow and FT.LootWindow.Frame() then FT.LootWindow.Draw() end
    end, 22)
    P.lootSize:SetPoint("LEFT", lwReset, "RIGHT", 12, 0)
    -- (Update 5) the answer sits on the game's roll frame; this brings the full window back on every roll
    P.lootFull = UI.Check(p, L["Full window on every roll too"], function(on) FT.S.lootFull = on or nil end)
    P.lootFull:SetPoint("TOPLEFT", P.lootWin, "BOTTOMLEFT", 0, -6)
    P.lootFull:SetTip(L["Full window on every roll too"], L["Off: the answer sits on the game's roll frame, and the full window opens when you click it (officers get it when the call is theirs to make)."])
    -- (Update 18) an officer's Call the raid (Extra/UI12.lua): its banner and its sound, on the same line
    P.callBanner = UI.Check(p, L["Raid call banner"], function(on) FT.S.callBanner = on and true or false end)
    P.callBanner:SetPoint("LEFT", P.lootFull, "RIGHT", 24, 0)
    P.callBanner:SetTip(L["Raid call banner"], L["When an officer calls the raid: a banner at the top with Coming, Late or Can't tonight. Off: a line in chat."])
    P.callSound = UI.Check(p, L["Its sound"], function(on) FT.S.callSound = on and true or false end)
    P.callSound:SetPoint("LEFT", P.callBanner, "RIGHT", 24, 0)
    P.callSound:SetTip(L["Its sound"], L["The ready-check sound when an officer calls the raid."])

    y = y - step
    P.tryLabel, P.tryHint = Row(p, y, L["Try it out"], L["Test mode: a made-up raid on every screen, and buttons that play loot drops and more. Nothing reaches anyone."])
    P.testBtn = UI.Button(p, L["Open test mode"], nil, 22, "primary", function() FT.TestPanel.Show() end)
    P.testBtn:FitText(26)
    P.testBtn:SetPoint("TOPLEFT", 360, y)
    P.sample = UI.Check(p, L["Show the sample raid"], function(on)
        FT.S.sample = on or nil
        FT.Team.Dirty()
    end)
    P.sample:SetPoint("LEFT", P.testBtn, "RIGHT", 24, 0)
    -- (Update 14, Jay: no made-up data) the sample raid is test mode's alone now
    P.sample:Hide()

    -- officers: the loot call in raid chat
    y = y - step
    P.callY = y
    P.callLabel, P.callHint = Row(p, y, L["Loot call"], L["Off unless you turn it on. Only for raids where everyone has GHCLabs: one officer's copy says in raid chat who an epic goes to."])
    P.call = UI.Check(p, L["Post the loot call in raid chat"], function(on) FT.S.raidChat = on or nil end)
    P.call:SetPoint("TOPLEFT", 360, y)

    -- what the addon sees: are you an officer, is the team live (a quick check that guild ranks are read)
    y = y - step
    Row(p, y, L["Status"], L["What GHCLabs sees right now."])
    P.status = UI.Text(p, 13, "text")
    P.status:SetPoint("TOPLEFT", 360, y + 2)
    P.status:SetPoint("RIGHT", -PAD, 0)
    P.status2 = UI.Text(p, 13, "muted")
    P.status2:SetPoint("TOPLEFT", P.status, "BOTTOMLEFT", 0, -4)
    P.status2:SetPoint("RIGHT", -PAD, 0)

    -- officers: the gold advisor decides (shared with the whole guild)
    y = y - step
    P.advLabel, P.advHint = Row(p, y, L["The advisor"], L["Officers: the addon picks who gets each epic. Off: the front of the line gets it."])
    P.adv = UI.Check(p, L["The addon picks who gets epics"], function(on) FT.Advisor.Set(on) end)
    P.adv:SetPoint("TOPLEFT", 360, y)
    P.advBtn = UI.Button(p, L["How the advisor decides"], nil, 22, "default", function() FT.Show("advisor") end)
    P.advBtn:FitText(26)
    P.advBtn:SetPoint("LEFT", P.adv, "RIGHT", 24, 0)

    -- (Update 3) festive touches: on by themselves Dec 1 to Jan 2 (Extra/Spare5.lua)
    y = y - step
    P.festY = y
    P.festLabel, P.festHint = Row(p, y, L["Festive touches"], L["A Santa hat, a candy-cane stripe and a little snow for Winter Veil. Auto: Dec 1 to Jan 2."])
    P.festive = UI.Segmented(p, { { "auto", L["Auto"] }, { "on", L["On"] }, { "off", L["Off"] } }, function(v)
        FT.S.festive = (v == "on") and true or ((v == "off") and false or nil)
        if FT.Festive then FT.Festive.Refresh(true) end
    end, 22)
    P.festive:SetPoint("TOPLEFT", 360, y)
    P.snow = UI.Check(p, L["Snow"], function(on)
        FT.S.snow = on and true or false
        if FT.Festive then FT.Festive.Refresh(true) end
    end)
    P.snow:SetPoint("TOPLEFT", 640, y)

    P.reload = UI.Button(p, L["Reload now"], nil, 26, "primary", function() ReloadUI() end)
    P.reload:FitText(30)
    P.reload:SetPoint("TOPRIGHT", -PAD, -PAD)
    P.reload:Hide()
    -- (Update 3) the launch reset lives here now (guild leaders, until it's done): once, before the first raid
    P.launch = UI.Button(p, L["Launch reset"], nil, 26, "default", function() FT.LaunchReset.Ask() end)
    P.launch:FitText(30)
    P.launch:SetPoint("TOPRIGHT", -PAD, -PAD - UI.ControlH(26) - 8)
    P.launch:SetTip(L["Launch reset"], L["Once, right before the first real raid: clears the test weeks (practice drops, test attendance) so everyone starts even."])
    P.launch:Hide()
    -- (Update 13) the raid item log (Extra/Spare13.lua): every item seen dropping in our raids, to copy out
    P.items = UI.Button(p, L["Raid item log"], nil, 26, "default", function() if FT.ItemBook then FT.ItemBook.Show() end end)
    P.items:FitText(30)
    P.items:SetPoint("TOPRIGHT", -PAD, -PAD)
    P.items:SetTip(L["Raid item log"], L["Every item seen dropping in our raids (Barrow Deeps, Hyjal Summit): what it is and which boss dropped it. Click to copy it all (/ghc items does too)."])
    P.items:Hide()

    local about = UI.Text(p, 13, "muted")
    P.about, P.page, P.step = about, p, step
    about:SetPoint("BOTTOMLEFT", PAD, PAD)
    about:SetPoint("RIGHT", -PAD, 0)
    about:SetJustifyV("BOTTOM")
    if about.SetWordWrap then about:SetWordWrap(true) end
    about:SetHeight(UI.RowH(50))
    about:SetText(L["GHCLabs writes down who runs it, every loot roll in your group and who won it, and who was at each boss kill. It talks to other copies with hidden addon messages (never during a fight), and only takes raid times, lines, the roster and prep from officers. It never types in raid chat unless an officer turns the loot call on. Loot, Rules explains it."])
end

function P.Show()
    if FT.ItemBook then
        local n, k = FT.ItemBook.Count()
        if P.items.SetLabel then P.items:SetLabel(string.format(L["Raid item log (%d)"], n)); P.items:FitText(30) end
        P.items:SetShown(FT.Officers.IsMe())
        -- top right (left of the reload button when that shows); the launch reset keeps its place under it
        P.items:ClearAllPoints()
        if P.reload:IsShown() then P.items:SetPoint("RIGHT", P.reload, "LEFT", -8, 0) else P.items:SetPoint("TOPRIGHT", -PAD, -PAD) end
    end
    -- (Update 14, Jay: treat it as a real launch) no button: each copy does the reset once by itself (Extra/Logic12.lua)
    P.launch:Hide()
    -- raiders don't have the officers' two rows: the festive row moves up into their place
    local fy = FT.Officers.IsMe() and P.festY or P.callY
    P.festLabel:ClearAllPoints(); P.festLabel:SetPoint("TOPLEFT", PAD, fy)
    P.festive:ClearAllPoints(); P.festive:SetPoint("TOPLEFT", 360, fy)
    P.snow:ClearAllPoints(); P.snow:SetPoint("LEFT", P.festive, "RIGHT", 24, 0)
    -- (Update 3) on a short window with big text, the paragraph at the bottom makes way for the last row
    local lastBottom = -fy + P.step
    local room = (P.page:GetHeight() or 600) - UI.RowH(50) - PAD * 2
    P.about:SetShown(lastBottom <= room)
    P.festive:SetValue(FT.S.festive == true and "on" or (FT.S.festive == false and "off" or "auto"))
    if P.snow.SetChecked then P.snow:SetChecked(FT.S.snow ~= false) end
    P.look:SetValue((FT.S.look == "dark" or FT.S.look == "classic" or FT.S.look == "parchment") and FT.S.look or "cozy")
    P.size:SetValue(tonumber(FT.S.textSize) or 0)
    P.lootSize:SetValue(tonumber(FT.S.lootSize) or 1)
    if P.sample.SetChecked then P.sample:SetChecked(FT.S.sample and true or false) end
    P.sample:Hide()
    local officer = FT.Officers.IsMe()
    -- (Update 7) raiders try a loot drop; officers get the whole test mode
    P.tryHint:SetText(officer and L["Test mode: a made-up raid on every screen, and buttons that play loot drops and more. Nothing reaches anyone."]
        or L["Play a made-up epic drop: the game's roll frame and what GHCLabs says about it. Nothing reaches anyone."])
    if P.testBtn.SetLabel then P.testBtn:SetLabel(officer and L["Open test mode"] or L["Try a loot drop"]) end
    P.call:SetShown(officer)
    P.callLabel:SetShown(officer)
    P.callHint:SetShown(officer)
    P.adv:SetShown(officer); P.advLabel:SetShown(officer); P.advHint:SetShown(officer); P.advBtn:SetShown(officer)
    if P.keysNote and FT.Keys then P.keysNote:SetText(FT.Keys.Text()) end
    if P.lootFull and P.lootFull.SetChecked then P.lootFull:SetChecked(FT.S.lootFull and true or false) end
    if P.lootWin.SetChecked then P.lootWin:SetChecked(FT.S.lootWin ~= false) end
    if P.callBanner and P.callBanner.SetChecked then P.callBanner:SetChecked(FT.S.callBanner ~= false) end
    if P.callSound and P.callSound.SetChecked then P.callSound:SetChecked(FT.S.callSound ~= false) end
    if P.adv.SetChecked then P.adv:SetChecked(FT.Advisor.On()) end
    if P.call.SetChecked then P.call:SetChecked(FT.S.raidChat and true or false) end
    -- the status
    local rankName
    if GetGuildInfo then
        local ok, guild, rn = pcall(GetGuildInfo, "player")
        if ok and guild then rankName = rn end
    end
    if officer then
        P.status:SetText(FT.C("up", L["You're an officer"]) .. FT.C("muted", rankName and ("  ·  " .. rankName) or ""))
    elseif rankName then
        P.status:SetText(L["You're a raider"] .. FT.C("muted", "  ·  " .. rankName))
    else
        P.status:SetText(FT.C("down", L["No guild rank read yet"]) .. FT.C("muted", "  ·  " .. L["officer tools need it"]))
    end
    local team
    if FT.S.sample then team = L["Showing the sample raid (your choice above)."]
    elseif FT.Data.live then team = L["The team is live: real lines."]
    else team = L["The sample raid, until an officer's copy starts the real lines."] end
    P.status2:SetText(team .. "  " .. string.format(L["%d raiders with GHCLabs."], FT.Roster.Count()))
end
