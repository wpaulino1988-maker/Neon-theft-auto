"""Builds the four repaired cars from Will's own library: bodies, the Maybach's wheels, badge pictures, light copies.

    python tools/vehicles/four_cars.py "<...>/Raw Game 3D models/vehicles/cars" [--blender=<blender.exe>] [--keep=<folder>] [--check]

Needs Pillow and numpy (like make_badges.py) and Blender. The models are other artists' work, so they are never in the
repo: this makes them again from the originals. Nothing in the game changes until all four bodies have come out right.
The default --keep folder is on mounted Google Drive. A second run preserves the first copy.
--check only verifies that the originals are available. Import twice afterwards.
"""
import json
import os
import shutil
import struct
import subprocess
import sys

from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from mounted_backup import mounted_backup_path
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
# car: triangles of the original, triangles to end on, what recut_car.py has to know
CARS = {
    "toyota_hilux": (895653, 59999, ["--paint=primary"]),
    "bmw_m3_e30": (89901, 59999, ["--paint=BMW_E30_M3_PAINT", "--glow=BMW_E30_M3_TAILLIGHT_REFLECTOR=0.6", "--glass=BMW_E30_M3_LENS=0.7", "--pictures=1024"]),
    "tesla_model_3": (567753, 60000, ["--paint=primary"]),
    "mercedes_maybach_2022": (2254309, 59964, ["--paint=Car_Paint_With_Flakes"]),
}
SPOKES = {"mercedes_maybach_2022": 43241}  # left in the body once its spokes are in the wheels
NEAR = 0.01        # another Blender cuts a few triangles more or less



def triangles(path):
    with open(path, "rb") as fh:
        head = fh.read(20)
        j = json.loads(fh.read(struct.unpack("<I", head[12:16])[0]))
    used = [n["mesh"] for n in j["nodes"] if "mesh" in n]
    return sum(j["accessors"][p["indices"] if "indices" in p else p["attributes"]["POSITION"]]["count"] // 3 for m in used for p in j["meshes"][m]["primitives"])


def stop(why):
    print("FOUR CARS: STOPPED, " + why)
    sys.exit(1)


def run(cmd, log):
    with open(log, "w") as fh:
        return subprocess.call(cmd, stdout=fh, stderr=subprocess.STDOUT, cwd=ROOT) == 0


def save(dst, keep):
    """Copies a file of the game to the keep folder, unless one is there from before."""
    old = mounted_backup_path(os.path.join(keep, os.path.relpath(dst, ROOT)))
    if os.path.exists(dst) and not os.path.exists(old):
        os.makedirs(os.path.dirname(old), exist_ok=True)
        shutil.copy2(dst, old)


def put(src, dst, keep):
    save(dst, keep)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copy2(src, dst)


def main(library, blender, keep, only_check):
    for car, (many, _, _) in CARS.items():
        src = os.path.join(library, car, "body.glb")
        if not os.path.exists(src):
            stop("no original: " + src)
        n = triangles(src)
        print("original %-22s %d triangles" % (car, n))
        if n != many:
            stop("%s should have %d triangles: this isn't the file the repair was made with" % (car, many))
    if only_check:
        return print("FOUR CARS: the originals are all here")
    keep = mounted_backup_path(keep)
    work = tempfile.mkdtemp(prefix="four_cars_")
    tool = lambda name: os.path.join(ROOT, "tools", "blender", name)
    in_blender = [blender, "-b", "--factory-startup", "-P"] if blender else [sys.executable]
    end = ["--"] if blender else []
    stock = os.path.join(ROOT, "assets/vehicles/wheels/stock")
    for car, (_, goal, args) in CARS.items():
        out = os.path.join(work, car, "body.glb")
        os.makedirs(os.path.dirname(out))
        ok = run(in_blender + [tool("recut_car.py")] + end + [os.path.join(library, car, "body.glb"), out, "60000"] + args, out + ".log")
        if not ok or not os.path.exists(out):
            stop("%s wasn't cut, see %s.log" % (car, out))
        if car in SPOKES:
            wheels = os.path.join(keep, "assets/vehicles/wheels/stock", car)  # a second run: the ones without spokes
            wheels = wheels if os.path.isdir(wheels) else os.path.join(stock, car)
            if not run([sys.executable, tool("wheel_spokes.py"), out, wheels, car, "--wheels=" + os.path.join(work, car, "wheels")], out + ".spokes.log"):
                stop("%s: its spokes weren't moved, see %s.spokes.log" % (car, out))
            goal = SPOKES[car]
        n = triangles(out)
        print("body     %-22s %d triangles, should be %d" % (car, n, goal))
        if abs(n - goal) > NEAR * goal:
            stop("%s came out wrong; the game hasn't been changed" % car)
    for car in CARS:
        home = os.path.join(ROOT, "assets/vehicles/cars", car)
        for f in os.listdir(home):  # pictures the import took out of the old body
            if f.startswith("body_") and not f.endswith(".import"):
                save(os.path.join(home, f), keep)
                os.remove(os.path.join(home, f))
        put(os.path.join(work, car, "body.glb"), os.path.join(home, "body.glb"), keep)
        if car in SPOKES:
            for f in os.listdir(os.path.join(work, car, "wheels")):
                put(os.path.join(work, car, "wheels", f), os.path.join(stock, car, f), keep)
    table = os.path.join(ROOT, "assets/vehicles/badges/vehicle_badges.json")
    with open(table, "rb") as fh:
        before = fh.read()
    if not run([sys.executable, os.path.join(ROOT, "tools/vehicles/make_badges.py")], os.path.join(work, "badges.log")):
        stop("the badge pictures weren't made, see " + os.path.join(work, "badges.log"))
    with open(table, "rb") as fh:
        print("badges   pictures made, the table is", "the same" if fh.read().split() == before.split() else "NEW: keep this one, it fits these bodies")
    with open(os.path.join(ROOT, "assets/vehicles/vehicle_catalog.json"), encoding="utf-8-sig") as fh:
        cat = json.load(fh)
    wheel = {v["id"]: v["wheel_sockets"]["RL"]["stock_glb"].replace("res://", "") for v in cat.get("vehicles", cat) if v["id"] in CARS}
    light = os.path.join(work, "light")
    traffic = os.path.join(ROOT, "assets/vehicles/traffic")
    for car in CARS:
        was = os.path.join(keep, "assets/vehicles/cars", car, "body.glb")
        ok = run(in_blender + [tool("make_traffic_cars.py")] + end + [os.path.join(ROOT, "assets/vehicles/cars", car, "body.glb"), os.path.join(ROOT, wheel[car]), light, car, "--was=" + was],
                 os.path.join(work, car, "light.log"))
        made = [f for f in os.listdir(light) if f.startswith(car)] if os.path.isdir(light) else []
        if not ok or len([f for f in made if f.endswith(".glb")]) != 4:
            stop("no light copy of %s, see %s" % (car, os.path.join(work, car, "light.log")))
        for f in made:
            put(os.path.join(light, f), os.path.join(traffic, f), keep)
        print("light    %-22s %d triangles near, %d far" % (car, triangles(os.path.join(light, car + ".glb")), triangles(os.path.join(light, car + "_far.glb"))))
    print("FOUR CARS: 4 made, 0 failed. The files that were there before: " + keep)


if __name__ == "__main__":
    a = [x for x in sys.argv[1:] if not x.startswith("--")]
    opt = dict((x[2:].split("=", 1) + [""])[:2] for x in sys.argv[1:] if x.startswith("--"))
    if len(a) != 1:
        stop("say where the originals are")
    main(a[0], opt.get("blender", ""), opt.get("keep", "G:/My Drive/Neon-theft-auto-backups/before-four-cars"), "check" in opt)
