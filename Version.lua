-- GHCLabs: the version and build, written by the release (.github/workflows/release.yml) into the zip.
-- (Update 4.1) A /reload reads this file again; the .toc's Version and X-Build are only read when the game starts.
-- So an update that only changes files the game already knows needs a /reload, not a restart. In the repo it's
-- empty: Core.lua's numbers from the .toc stand.
local ADDON, FT = ...
