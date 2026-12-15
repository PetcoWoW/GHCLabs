-- GHCLabs: the switchboard. Every feature that can be parked is a line here, and the tabs are a list here, so
-- cutting, moving or bringing something back is a one-line change and a /reload. A parked feature's code stays
-- in the addon, its pages and buttons hide and its events stop.
local ADDON, FT = ...
local L = FT.L

FT.FEATURES = {
    -- the loot system
    stars = false,       -- officers star items (gold / silver) ahead of time. Off: every purple is in line, the rest rolls
    classTags = false,   -- class and spec chips on items. Off: the advisor reads the item's stats and armour itself
    wishlist = false,    -- "I want it". Off: the advisor reads the gear people wear
    fairness = false,    -- the advisor asking officers about a house rule that keeps costing one group
    learnHint = false,   -- the advisor's "you keep changing my calls" line in Settings
    rolloff = true,      -- close calls: the two closest roll Need, everyone else passes
    mug = true,          -- (Update 19, Jay Dec 15) the mug in the corner: the game's loot frames stay vanilla (no wing, no
                         -- loot window by itself, no Roll / Pass bar); officers open the card from it, one raid warning
    tankFirst = false,   -- (Update 2: off) a spell item went to the tanks first; now tanks like Sarge join the casters' pool
    lines = false,       -- the old role lines (a spot in line, front first). Off: the score decides; Me shows your points
    -- raid nights
    softres = false,     -- (Update 15) off: they were only for the 40, which runs its own loot system outside GHCLabs
    disenchant = true,   -- an item everyone passed goes to the raid's enchanter
    raidRoles = true,    -- enchanter, skinner, gatherer, crafter on the roster
    mats = true,         -- raid mats tracked, and who they go to
    bank = true,         -- the guild bank (Loot › Guild bank, everyone)
    officerForAll = false, -- (v1.11, the guild test) officers only again; true: everyone can look (view only)
    -- the advisor's numbers
    closeCall = 3,       -- score points: two scores this close roll off
    inLine = 3,          -- only the top this many in line are in play
}

-- a switch: FT.Feature("stars")
function FT.Feature(key) return FT.FEATURES[key] == true end

-- the tabs, in order, and the pages inside each one (a page key, the button's words). Move a page by moving
-- its line; a page that's on no tab is parked (FT.LAYOUT.parked), still there, reachable from the code.
FT.LAYOUT = {
    -- (Update 11) one job per tab: Me (your score), Raid (the raiders, tonight and every drop; the key stays "loot"),
    -- Rules (how it works and where you stand), Officer. (Update 16) the Leaderboard is parked (Jay, Dec 11: rare specs
    -- and hard bosses skew it, and it ranks friends against each other); add "board" back here to bring it back
    tabs = { "me", "loot", "rules", "officer" },
    labels = { me = L["Me"], loot = L["Raid"], board = L["Leaderboard"], rules = L["Rules"], officer = L["Officer"] },
    hosts = {
        me = { { "home", L["Me"] }, { "bis", L["BiS"] }, { "talents", L["Talents"] } },
        -- (v1.10) the guild bank is everyone's now: Loot › Guild bank (its raid mats view stays officers-only)
        loot = { { "raiders", L["Raiders"] }, { "mine", L["My loot"] }, { "history", L["Past nights"] }, { "bank", L["Guild bank"] } },
        officer = { { "oroster", L["Roster"] }, { "people", L["People"] } },
    },
    -- a page that needs a switch on (off: it leaves its tab)
    needs = { bank = "bank" },
    -- parked pages, and the tab that stays lit if code opens one
    parked = { table = "officer", oraiders = "officer", profile = "me", next = "loot", prep = "officer",
        tonight = "loot", bring = "me" },
}
