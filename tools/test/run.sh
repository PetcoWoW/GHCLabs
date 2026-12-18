#!/usr/bin/env bash
# Every check: bash tools/test/run.sh. Installs luaparse and lupa the first time. Exit 1 if anything failed.
# The checks run side by side, as many at once as the machine has cores (GHC_JOBS=1 runs them one by one).
cd "$(dirname "$0")/../.." || exit 1
T=$(mktemp -d)
npm ls --prefix "$T/n" luaparse >/dev/null 2>&1 || npm i --silent --prefix "$T/n" luaparse >/dev/null 2>&1
export NODE_PATH="$T/n/node_modules"
python3 -c "import lupa" 2>/dev/null || pip install -q lupa --break-system-packages >/dev/null 2>&1 || pip install -q lupa >/dev/null 2>&1
python3 -c "import PIL" 2>/dev/null || pip install -q pillow --break-system-packages >/dev/null 2>&1 || pip install -q pillow >/dev/null 2>&1
export T
mkdir -p "$T/r"
J=${GHC_JOBS:-$(nproc 2>/dev/null || echo 2)}

# each check writes its line (and what failed) to $T/r/<order>.txt; they're printed in order at the end
line() { printf '%-28s %s\n' "$1" "$2"; }
lint()  { node tools/test/luacheck.js . >"$T/lc.txt" 2>&1 && line "lua syntax" ok || { line "lua syntax" FAIL; cat "$T/lc.txt"; }; }
audit() { node tools/test/audit.js . >"$T/au.txt" 2>&1 && line "audit" ok || { line "audit" FAIL; tail -5 "$T/au.txt"; }; }
# (Update 20) every robot step parses as bash (an apostrophe in "${x:-...}" stopped the data robot for three days)
flows() { python3 tools/test/workflows.py >"$T/wf.txt" 2>&1 && line "robot workflows" ok || { line "robot workflows" FAIL; cat "$T/wf.txt"; }; }
# the loot score against its fairness targets (tools/sim: a season of raids through the real scoring code)
fair()  { python3 tools/sim/run.py . --runs 1000 --quiet >"$T/sim.txt" 2>&1 && line "fairness simulator" ok || { line "fairness simulator" FAIL; tail -12 "$T/sim.txt"; }; }
# every look, every text size: no errors, no overlapping or cut text, no step over its time budget
lab() {
  local look=$1 t=$2 out="$T/lt-$1-$2.txt" shots=""
  [[ $look == parchment && $t == 0 ]] && shots="$T/shots.json"
  GHC_SHOTS=$shots GHC_LOOK=$look GHC_TEXT=$t python3 tools/test/labtest.py . >"$out" 2>&1
  local e l s
  e=$(grep -E "errors, " "$out" | tail -1); l=$(grep -E "^layout:" "$out" | tail -1); s=$(grep -E "^time:" "$out" | tail -1)
  if [[ "$e" == "0 errors, 0 distinct" && "$l" == *"0 overlapping text pairs, 0 texts"* && "$s" == "time: 0 steps"* ]]; then line "load test $look, text $t" ok
  else line "load test $look, text $t" FAIL; grep -E "^ERROR|^(OVERLAP|CUT|SPILL|OUT)|MS OVER" "$out" | head -25
    # (nothing above: the test itself stopped; show how it ended)
    grep -qE "^ERROR|^(OVERLAP|CUT|SPILL|OUT)|MS OVER" "$out" || tail -12 "$out"; fi
}
# three copies talking to each other (an officer, two raiders): a whole loot night, message by message; then the
# officer's /ghc record of that night, played back (a real recording: python3 tools/test/replay.py GHCLabs.lua)
duo() {
  GHC_REC_OUT="$T/rec.lua" python3 tools/test/duo.py . >"$T/duo.txt" 2>&1 && line "three copies talking" ok || { line "three copies talking" FAIL; grep -E "FAIL|Error|error" "$T/duo.txt" | head -20; }
  python3 tools/test/replay.py "$T/rec.lua" . >"$T/rp.txt" 2>&1 && line "recording played back" ok || { line "recording played back" FAIL; tail -15 "$T/rp.txt"; }
}
# a raid of 12 copies over whole nights: late and lost messages, people dropping, officers leaving mid-roll
raid()   { python3 tools/test/raidsim.py . --nights 2 --seed 7 >"$T/rs.txt" 2>&1 && line "raid simulator (2 nights)" ok || { line "raid simulator (2 nights)" FAIL; grep -E "FAIL|rror" "$T/rs.txt" | head -20; }; }
# (Update 15) the fit engine on a 40-man Naxxramas season it never learned from (tools/fit/naxx.py)
naxx()   { python3 tools/fit/naxx.py --quiet >"$T/naxx.txt" 2>&1 && line "naxx season (fit engine)" ok || { line "naxx season (fit engine)" FAIL; cat "$T/naxx.txt"; }; }
export -f line lint audit flows fair lab duo raid naxx

# the slowest first, so the cores stay busy to the end
{
  echo "03 fair"; echo "17 raid"
  n=4; for look in parchment cozy classic dark; do for t in 0 1 2; do printf '%02d lab %s %s\n' $n $look $t; n=$((n + 1)); done; done
  echo "16 duo"; echo "01 lint"; echo "02 audit"; echo "18 flows"; echo "19 naxx"
} | xargs -P "$J" -L 1 bash -c '"$@" > "$T/r/$0.txt" 2>&1'

# dead space: how much of each main screen is empty once filled (tools/test/shots.py; draw them with it too)
{ python3 tools/test/shots.py --check "$T/shots.json" >"$T/dead.txt" 2>&1 && line "dead space (35% at most)" ok || { line "dead space (35% at most)" FAIL; cat "$T/dead.txt"; }; } > "$T/r/99.txt"

cat "$T"/r/*.txt
fail=0
grep -q " FAIL$" "$T"/r/*.txt && fail=1
rm -rf "$T"
[[ $fail == 0 ]] && echo "ALL GOOD" || echo "SOMETHING FAILED"
exit $fail
