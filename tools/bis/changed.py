"""Which specs' lists changed in Data/BiS.lua since the last commit (the data robot's note to Jay): prints the specs,
space separated, and the phases when they changed. Usage: python3 tools/bis/changed.py"""
import re
import subprocess

PATH = "Data/BiS.lua"


def blocks(text):
    """{spec: its lines} for every top-level spec block (lists and enchants both: '    ["slug"] = {' ... )"""
    out, cur = {}, None
    for line in text.splitlines():
        m = re.match(r'^    \["([a-z-]+)"\] = \{', line)
        if m:
            cur = m.group(1)
            out.setdefault(cur, [])
        elif re.match(r"^  [a-z]", line) or line.startswith("}"):
            cur = None
        if cur:
            out[cur].append(line)
    return out


def phases(text):
    m = re.search(r"phases = \{([^}]*)\}", text)
    return m.group(1).strip() if m else ""


def main():
    old = subprocess.run(["git", "show", "HEAD:" + PATH], capture_output=True, text=True).stdout
    new = open(PATH, encoding="utf-8").read()
    a, b = blocks(old), blocks(new)
    changed = sorted(s for s in set(a) | set(b) if a.get(s) != b.get(s))
    note = " ".join(changed)
    if phases(old) != phases(new):
        note += (" | " if note else "") + "phases now: " + phases(new)
    print(note)


if __name__ == "__main__":
    main()
