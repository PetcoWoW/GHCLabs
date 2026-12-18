-- GHCLabs: the switchboard. Every feature that can be parked is a line here, and the tabs are a list here, so
-- cutting, moving or bringing something back is a one-line change and a /reload. A parked feature's code stays
-- in the addon, its pages and buttons hide and its events stop.
local ADDON, FT = ...
local L = FT.L

FT.FEATURES = {
    -- (Update 20) the switches for the stars, class tags, wishlists, the fairness nudge, the learn hint, close-call
    -- roll-offs, tank-first, the role lines, soft reserves, officers-for-all and the mug itself went with what they
    -- switched: every purple is in line, master loot goes through the mug, group loot gets its advice.
    disenchant = true,   -- an item everyone passed goes to the raid's enchanter
    raidRoles = true,    -- enchanter, skinner, gatherer, crafter on the roster
    mats = true,         -- raid mats tracked, and who they go to
    bank = true,         -- the guild bank (Raid › Guild bank, everyone)
}

-- a switch: FT.Feature("mats")
function FT.Feature(key) return FT.FEATURES[key] == true end

-- the tabs, in order, and the pages inside each one (a page key, the button's words). Move a page by moving
-- its line; a page that's on no tab is parked (FT.LAYOUT.parked), still there, reachable from the code.
FT.LAYOUT = {
    -- (Update 11) one job per tab: Me (your score), Raid (the raiders, tonight and every drop; the key stays "loot"),
    -- Rules (how it works and where you stand), Officer. (Update 20) the Loot table is on Raid; the Leaderboard went
    tabs = { "me", "loot", "rules", "officer" },
    labels = { me = L["Me"], loot = L["Raid"], rules = L["Rules"], officer = L["Officer"] },
    hosts = {
        me = { { "home", L["Me"] }, { "bis", L["BiS"] }, { "talents", L["Talents"] } },
        -- (v1.10) the guild bank is everyone's now: Loot › Guild bank (its raid mats view stays officers-only)
        loot = { { "raiders", L["Raiders"] }, { "table", L["Loot table"] }, { "mine", L["My loot"] }, { "history", L["Past nights"] },
            { "bank", L["Guild bank"] } },
        officer = { { "oroster", L["Roster"] }, { "people", L["People"] } },
    },
    -- a page that needs a switch on (off: it leaves its tab)
    needs = { bank = "bank" },
    -- parked pages, and the tab that stays lit if code opens one
    -- (Update 20: the old ones went) the raider card opens from a name; Raid prep from Me's "The full list"
    parked = { oraiders = "officer", prep = "me" },
}
