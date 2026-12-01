#!/usr/bin/env python3
"""Each class's talent trees in the client's own order (row, then column), from MythicSim's engine
(github.com/sage3648/mythicsim-forever-engine, MIT). A sim build's string reads in this order, so the addon
can put every digit on the right talent by name instead of guessing from positions on screen.

Usage: python3 tools/sims/layouts.py /path/to/mythicsim-forever-engine   -> tools/sims/layouts.json
Classes the engine has no client layout for (priest, warlock) use the proto's field order and tree sizes.
"""
import json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "layouts.json")
CLASSES = ["druid", "hunter", "mage", "paladin", "priest", "rogue", "shaman", "warlock", "warrior"]
CALL = re.compile(r'(?:new_)?talent\(\s*"([a-z0-9_]+)"\s*,\s*"([^"]+)"\s*,\s*(\d+)\s*,?\s*\)')
BLOCK = re.compile(r'const\s+([A-Z0-9_]+)\s*:\s*&\[\w+\]\s*=\s*&\[(.*?)\];', re.S)
TREES = re.compile(r'const\s+(?:FOREVER_)?TREES\s*:\s*\[&\[\w+\];\s*3\]\s*=\s*\[(.*?)\];', re.S)
# (warrior picks its trees by rules: the Forever arm)
FOREVER_ARM = re.compile(r'Rules::Forever\s*=>\s*\[([A-Z0-9_,\s]+)\]')
SIZES = re.compile(r'TALENT_TREE_SIZES\s*:\s*\[usize;\s*3\]\s*=\s*\[(\d+),\s*(\d+),\s*(\d+)\]')


def rust_files(root, cls):
    out = []
    base = os.path.join(root, "src", "classes")
    if os.path.exists(os.path.join(base, cls + ".rs")):
        out.append(os.path.join(base, cls + ".rs"))
    for d, _, fs in os.walk(os.path.join(base, cls)):
        out += [os.path.join(d, f) for f in fs if f.endswith(".rs")]
    return out


def title(field):
    small = {"of", "the", "and", "to", "in"}
    words = field.split("_")
    return " ".join(w if (i and w in small) else w.capitalize() for i, w in enumerate(words))


def from_layout(root, cls):
    blocks, trees = {}, None
    for path in rust_files(root, cls):
        text = open(path).read()
        for name, body in BLOCK.findall(text):
            calls = CALL.findall(body)
            if calls:
                blocks[name] = [[n, int(m)] for _, n, m in calls]
        m = TREES.search(text) or FOREVER_ARM.search(text)
        if m:
            trees = [t.strip() for t in m.group(1).split(",") if t.strip()]
    if not trees:
        return None
    if not all(t in blocks for t in trees):
        raise SystemExit("%s: trees %s not all found (%s)" % (cls, trees, sorted(blocks)))
    return [blocks[t] for t in trees]


def from_proto(root, cls):
    sizes = None
    for path in rust_files(root, cls):
        m = SIZES.search(open(path).read())
        if m:
            sizes = [int(x) for x in m.groups()]
    if not sizes:
        return None
    schema = json.load(open(os.path.join(root, "data", "proto-schema.json")))["messages"]
    msg = schema.get("proto.%sTalents" % cls.capitalize())
    fields = msg["fields"]
    if isinstance(fields, dict):
        fields = [dict(v, name=k) for k, v in fields.items()]
    fields = sorted(fields, key=lambda f: f.get("number", 0))
    out, i = [], 0
    for size in sizes:
        tree = []
        for f in fields[i:i + size]:
            # ranks aren't in the proto: 1 for yes/no talents, else 0 (the game's own count is used)
            tree.append([title(f["name"]), 1 if f.get("kind") == "bool" else 0])
        out.append(tree)
        i += size
    return out


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "/home/claude/ext/ms"
    data = {}
    for cls in CLASSES:
        trees = from_layout(root, cls) or from_proto(root, cls)
        if not trees:
            print("no layout for", cls)
            continue
        data[cls.upper()] = trees
        print(cls, [len(t) for t in trees])
    json.dump(data, open(OUT, "w"), indent=1)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
