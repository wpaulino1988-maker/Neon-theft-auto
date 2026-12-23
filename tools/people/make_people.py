"""Builds the game's people on a machine that has Blender (5.x) and git. Run it from the game's folder:

    blender -b --python-exit-code 1 --python tools/people/make_people.py -- C:/Dev/rocketbox-src [name ...]

Fetches the source people it needs from Microsoft Rocketbox (MIT licence, one fixed version) into the folder you
name, which must lie outside the game, and writes assets/characters/people/<name>.glb. Bodies that exist are kept:
name one to build it again. Nothing is installed.
"""
import glob, json, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
SOURCE = "https://github.com/microsoft/Microsoft-Rocketbox.git"; VERSION = "0943055db6ec570bcef9f2c8b41c9e5467c808f9"
UNIFORM = ["Police_Male_01", "Police_Male_04", "Police_Male_06"]
KEEPER = ["Female_Adult_12", "Security_Female_01"]
KEEP = re.compile(r"_(color|normal)(_[a-z]+)?\.tga$")


def git(root, *a, **k):
    return subprocess.run(["git", "-C", root, *a], check=True, text=True, **k)


def fetch(root, people):
    os.makedirs(root, exist_ok=True)
    if not os.path.isdir(os.path.join(root, ".git")):
        git(root, "init", "-q"); git(root, "remote", "add", "origin", SOURCE); git(root, "config", "core.longpaths", "true")
    git(root, "fetch", "-q", "--depth", "1", "--filter=blob:none", "origin", VERSION)
    tree = git(root, "ls-tree", "-r", "--name-only", VERSION, "Assets/Avatars", capture_output=True).stdout.split("\n")
    want = [f for f in tree if f.count("/") > 4 and f.split("/")[3] in people and ("/Export/" in f and f.endswith(f.split("/")[3] + ".fbx") or f.endswith(".tga") and KEEP.search(f))]
    want = [f for f in want if not os.path.exists(os.path.join(root, f))]
    for i in range(0, len(want), 60):
        git(root, "checkout", "-q", VERSION, "--", *want[i:i + 60])
    print("source: %d files fetched, %d people" % (len(want), len(people)))


def main():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    root = os.path.abspath(a[0]); only = a[1:]; out = os.environ.get("PEOPLE_OUT", os.path.join(HERE, "..", "..", "assets", "characters", "people"))
    jobs = {}
    for f in ("cops.json", "walkers.json", "beach.json", "workers.json", "keepers.json"):
        if os.path.exists(os.path.join(HERE, f)):
            with open(os.path.join(HERE, f)) as h:
                jobs.update(json.load(h))
    todo = only or [n for n in jobs if not os.path.exists(os.path.join(out, n + ".glb"))]
    need = {p for n in todo for p in (jobs[n]["body"], jobs[n].get("head", jobs[n]["body"]))}
    if any(jobs[n].get("uniform") for n in todo):
        need |= set(UNIFORM)
    if any(jobs[n].get("keeper") for n in todo):
        need |= set(KEEPER)
    if any(jobs[n].get("keeper") or jobs[n].get("old") for n in todo):
        need.add("Male_Adult_03") # an older face, for its lines
    fetch(root, need)
    import build_people
    os.makedirs(out, exist_ok=True); bad = []
    for n in todo:
        info = build_people.build(root, n, jobs[n], out)
        if info["bones"] != 42 or not 1200 <= info["far"] <= 3000 or info["body"] > 12000:
            bad.append(n)
    have = [n for n in jobs if os.path.exists(os.path.join(out, n + ".glb"))]
    print("PEOPLE %d of %d built%s" % (len(have), len(jobs), ", wrong: " + ", ".join(bad) if bad else ""))
    if bad or len(have) < len(jobs) and not only:
        raise SystemExit(1)


main()
