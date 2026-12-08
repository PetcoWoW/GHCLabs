#!/usr/bin/env bash
# Every check: bash tools/test/run.sh. Installs luaparse and lupa the first time. Exit 1 if anything failed.
cd "$(dirname "$0")/../.." || exit 1
T=$(mktemp -d)
npm ls --prefix "$T/n" luaparse >/dev/null 2>&1 || npm i --silent --prefix "$T/n" luaparse >/dev/null 2>&1
export NODE_PATH="$T/n/node_modules"
python3 -c "import lupa" 2>/dev/null || pip install -q lupa --break-system-packages >/dev/null 2>&1 || pip install -q lupa >/dev/null 2>&1
fail=0
line() { printf '%-28s %s\n' "$1" "$2"; }
node tools/test/luacheck.js . >"$T/lc.txt" 2>&1 && line "lua syntax" ok || { line "lua syntax" FAIL; cat "$T/lc.txt"; fail=1; }
node tools/test/audit.js . >"$T/au.txt" 2>&1 && line "audit" ok || { line "audit" FAIL; tail -5 "$T/au.txt"; fail=1; }
# the loot score against its fairness targets (tools/sim: a season of raids through the real scoring code)
python3 tools/sim/run.py . --runs 1000 --quiet >"$T/sim.txt" 2>&1 && line "fairness simulator" ok || { line "fairness simulator" FAIL; tail -12 "$T/sim.txt"; fail=1; }
# both looks, every text size: no errors, no overlapping or cut text, no step over its time budget
for look in parchment cozy classic dark; do for t in 0 1 2; do
  shots=""; [[ $look == parchment && $t == 0 ]] && shots="$T/shots.json"
  GHC_SHOTS=$shots GHC_LOOK=$look GHC_TEXT=$t python3 tools/test/labtest.py . >"$T/lt.txt" 2>&1
  e=$(grep -E "errors, " "$T/lt.txt" | tail -1); l=$(grep -E "^layout:" "$T/lt.txt" | tail -1); s=$(grep -E "^time:" "$T/lt.txt" | tail -1)
  if [[ "$e" == "0 errors, 0 distinct" && "$l" == *"0 overlapping text pairs, 0 texts"* && "$s" == "time: 0 steps"* ]]; then line "load test $look, text $t" ok
  else line "load test $look, text $t" FAIL; grep -E "^ERROR|^(OVERLAP|CUT|SPILL|OUT)|MS OVER" "$T/lt.txt" | head -25; fail=1; fi
done; done
# three copies talking to each other (an officer, two raiders): a whole loot night, message by message
GHC_REC_OUT="$T/rec.lua" python3 tools/test/duo.py . >"$T/duo.txt" 2>&1 && line "three copies talking" ok || { line "three copies talking" FAIL; grep -E "FAIL|Error|error" "$T/duo.txt" | head -20; fail=1; }
# the officer's /ghc record of that night, played back (a real recording: python3 tools/test/replay.py GHCLabs.lua)
python3 tools/test/replay.py "$T/rec.lua" . >"$T/rp.txt" 2>&1 && line "recording played back" ok || { line "recording played back" FAIL; tail -15 "$T/rp.txt"; fail=1; }
# a raid of 12 copies over whole nights: late and lost messages, people dropping, officers leaving mid-roll
python3 tools/test/raidsim.py . --nights 2 --seed 7 >"$T/rs.txt" 2>&1 && line "raid simulator (2 nights)" ok || { line "raid simulator (2 nights)" FAIL; grep -E "FAIL|rror" "$T/rs.txt" | head -20; fail=1; }
python3 tools/test/raidsim.py . --forty --nights 2 --seed 3 >"$T/rs40.txt" 2>&1 && line "onyxia simulator (40, pugs)" ok || { line "onyxia simulator (40, pugs)" FAIL; grep -E "FAIL|rror" "$T/rs40.txt" | head -20; fail=1; }
# dead space: how much of each main screen is empty once filled (tools/test/shots.py; draw them with it too)
python3 -c "import PIL" 2>/dev/null || pip install -q pillow --break-system-packages >/dev/null 2>&1 || pip install -q pillow >/dev/null 2>&1
python3 tools/test/shots.py --check "$T/shots.json" >"$T/dead.txt" 2>&1 && line "dead space (35% at most)" ok || { line "dead space (35% at most)" FAIL; cat "$T/dead.txt"; fail=1; }
rm -rf "$T"
[[ $fail == 0 ]] && echo "ALL GOOD" || echo "SOMETHING FAILED"
exit $fail
