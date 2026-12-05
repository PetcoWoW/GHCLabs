# Saves the raw pages the data robots read (wowtbc.gg's WoW Forever BiS, class guides and talents; MythicSim's
# stat priority, BiS and talent pages) into a folder, so the readers can be built and checked against the real
# thing. Run by .github/workflows/meta-raw.yml (by hand), which keeps them on the meta-raw branch.
#   python3 tools/meta/snapshot.py OUTDIR
import json, os, re, sys, time, urllib.request

OUT = sys.argv[1] if len(sys.argv) > 1 else "meta-raw"
UA = {"User-Agent": "GHCLabs-data-robot (github.com/PetcoWoW/GHCLabs)"}
TBC = "https://wowtbc.gg"
MS = "https://mythicsim.com"


def get(url):
    for attempt in range(3):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=30) as r:
                return r.status, r.read().decode("utf-8", "replace")
        except Exception as e:  # noqa: BLE001
            code = getattr(e, "code", None)
            if code == 404:
                return 404, ""
            print("  retry", url, e)
            time.sleep(3 * (attempt + 1))
    return 0, ""


def save(url, name):
    code, body = get(url)
    path = os.path.join(OUT, name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(body)
    print(code, len(body), url)
    return body


seen = set()


def crawl(start_pages, pattern, to_url, to_name, limit=120):
    """save each start page, then every page its links match (one level)"""
    found = []
    for url, name in start_pages:
        body = save(url, name)
        for m in re.findall(pattern, body):
            if m not in found:
                found.append(m)
    for m in found[:limit]:
        if m in seen:
            continue
        seen.add(m)
        save(to_url(m), to_name(m))
        time.sleep(0.5)
    return found


os.makedirs(OUT, exist_ok=True)
# wowtbc.gg (Gatsby: every page has its data at /page-data/<path>/page-data.json)
PD = TBC + "/page-data{}page-data.json"
for section in ("class-guides", "talent-calculator", "bis-list"):
    crawl([(PD.format(f"/warcraftforever/{section}/"), f"wowtbc/{section}/index.json"),
           (f"{TBC}/warcraftforever/{section}/", f"wowtbc/{section}/index.html")],
          rf"(/warcraftforever/{section}/[a-z0-9-]+(?:/[a-z0-9-]+)?/)",
          lambda p: PD.format(p), lambda p: "wowtbc" + p.rstrip("/") + ".json")
save(f"{TBC}/warcraftforever/", "wowtbc/home.html")
save(PD.format("/warcraftforever/"), "wowtbc/home.json")
# MythicSim (Next.js: the data is in the page's HTML)
for section in ("stat-priority", "bis", "talents"):
    crawl([(f"{MS}/wow-forever/{section}", f"mythicsim/{section}/index.html")],
          rf'href="(/wow-forever/{section}/[a-z0-9-]+)"',
          lambda p: MS + p, lambda p: "mythicsim" + p.replace("/wow-forever", "") + ".html")
save(f"{MS}/wow-forever", "mythicsim/home.html")
with open(os.path.join(OUT, "fetched.txt"), "w") as f:
    f.write(time.strftime("%Y-%m-%d %H:%M UTC", time.gmtime()) + "\n")
