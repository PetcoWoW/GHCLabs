"""Pull every WoWSims Forever share link from a guide page, named by the heading or card it sits under."""
import json, re, sys, urllib.request

url, iters = sys.argv[1], int(sys.argv[2] or 10000)
alliance = len(sys.argv) > 3 and sys.argv[3].strip().lower() in ("1", "yes", "true")
html = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"}), timeout=60).read().decode("utf-8", "replace")
links, seen = [], set()
for m in re.finditer(r'wowsims\.com/forever/[a-z_]+/[a-z_]+/#([A-Za-z0-9+/=_-]+)', html):
    h = m.group(1)
    if h in seen:
        continue
    seen.add(h)
    before = re.sub(r"<[^>]+>", "\n", html[max(0, m.start() - 6000):m.start()])
    heads = [x.strip() for x in before.split("\n") if 3 < len(x.strip()) < 60 and re.search(r"(Weave|Turret|Melee|Hawk|BM|MM|SV|pet|Wolf)", x)]
    links.append({"name": heads[-1] if heads else f"link {len(links) + 1}", "hash": h})
print(f"{len(links)} links", file=sys.stderr)
ov = []
custom = len(sys.argv) > 4 and sys.argv[4].strip()
if custom:  # a ready-made list of overrides (JSON), run instead of the page's own builds
    ov = json.loads(custom)
    json.dump({"iterations": iters, "links": links, "overrides": ov, "skipBase": True}, sys.stdout)
    sys.exit(0)
if alliance:  # Alliance raid: no Horde totems, a race with no damage racial
    ov.append({"name": "Alliance", "race": "RaceNightElf",
               "raidBuffsOff": ["windfury_totem", "strength_of_earth_totem", "grace_of_air_totem"]})
json.dump({"iterations": iters, "links": links, "overrides": ov}, sys.stdout)
