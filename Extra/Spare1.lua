-- GHCLabs (Update 2): practice in 5-man dungeons during the guild test (until Dec 17), on by itself. Blues and
-- epics that drop there show in the loot window as practice: the score's top 3, Why, and "roll as your group agrees".
-- Nobody is told an item is theirs; the game's own roll decides, as always in a dungeon. Leaving turns it off again.
-- /ghc practice still switches it by hand (off stays off until the next dungeon).
local ADDON, FT = ...
local L = FT.L

local DP = {}
FT.DungeonPractice = DP
DP.UNTIL = 1797465600   -- 2026-12-17 00:00 UTC, as the test recording

local function InDungeon()
    local ok, inside, kind = pcall(IsInInstance)
    return ok and inside and kind == "party"
end

function DP.Check()
    local P = FT.Practice
    if not P or (FT.Test and FT.Test.on) then return end
    local want = FT.Time() < DP.UNTIL and InDungeon()
    if want and not DP.active and not DP.skipped then
        if not P.on then
            DP.active = true
            P.on, P.minQ = true, 3
            FT.Print(L["practice is on in this dungeon: blues and epics show in the GHCLabs loot window. Roll as your group agrees."])
            FT.Fire("FT_LOOT_CHANGED")
        end
    elseif not want then
        DP.skipped = nil
        if DP.active then
            DP.active = nil
            P.on, P.minQ = false, nil
            FT.Fire("FT_LOOT_CHANGED")
        end
    end
end
FT.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(2, function() pcall(DP.Check) end) end)
FT.On("ZONE_CHANGED_NEW_AREA", function() pcall(DP.Check) end)

-- turned off by hand in the dungeon: it stays off until the next one
local set0 = FT.Practice.Set
function FT.Practice.Set(on)
    if DP.active and not on then DP.active, DP.skipped = nil, true; FT.Practice.minQ = nil end
    return set0(on)
end

-- a real roll in the dungeon: the window's entry is practice (the score's top 3 and Why, no call)
local add0 = FT.LootWin.Add
function FT.LootWin.Add(id, link, opts)
    if DP.active and opts and opts.rollID then opts.practice = true end
    return add0(id, link, opts)
end
