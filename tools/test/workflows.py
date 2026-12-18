"""Every `run:` step in .github/workflows parses as bash (bash -n). An apostrophe inside "${x:-...}" broke the data
robot twice (Update 15, Update 19: it failed every run for three days). Usage: python3 tools/test/workflows.py"""
import glob
import os
import subprocess
import sys
import tempfile

import yaml

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
bad = 0
for f in sorted(glob.glob(os.path.join(ROOT, ".github", "workflows", "*.yml"))):
    d = yaml.safe_load(open(f, encoding="utf-8"))
    for jname, job in (d.get("jobs") or {}).items():
        for st in job.get("steps") or []:
            if "run" not in st:
                continue
            # GitHub fills ${{ ... }} in before bash sees it
            src = st["run"].replace("${{", "X{{")
            with tempfile.NamedTemporaryFile("w", suffix=".sh", delete=False) as t:
                t.write(src)
            r = subprocess.run(["bash", "-n", t.name], capture_output=True, text=True)
            os.unlink(t.name)
            if r.returncode:
                bad += 1
                print("%s / %s / %s: %s" % (os.path.basename(f), jname, st.get("name", "?"), r.stderr.strip().splitlines()[-1]))
print("workflow steps: %s" % ("all parse" if not bad else "%d broken" % bad))
sys.exit(1 if bad else 0)
