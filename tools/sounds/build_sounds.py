"""Cuts, levels and installs the free real recordings (look-plan/audio.md). Nothing to install:
Blender's own Python does it.

  blender -b --factory-startup -P build_sounds.py -- --src <downloads> --out <built>
  blender -b --factory-startup -P build_sounds.py -- --out <built> --install <game> --backup <folder> [--dry-run]
  blender -b --factory-startup -P build_sounds.py -- --undo <game> --backup <folder>

sound_cuts.tsv says what to cut from which recording. An empty start or length is found here:
a loop takes the steadiest stretch, a shot takes the loudest event, and the same recording again
takes the next loudest. An `even` loop has its swell levelled out first. `low` takes out wind and rumble below that many Hz. Building never touches the
game. Installing keeps every file it replaces in the backup folder, and undo puts them back."""
import argparse, csv, glob, json, os, shutil, sys

import numpy as np

from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from mounted_backup import mounted_backup_path


HERE = os.path.dirname(os.path.abspath(__file__))
RATE = 44100
# Will's own vehicle recordings: they stay, whatever a list says.
KEEP = {"vehicles/" + n for n in (
    "bike_cruiser_loop bike_scooter_loop bike_sport_loop boat_diesel_loop boat_outboard_loop car_exotic_loop "
    "car_sports_loop car_stock_loop car_truck_diesel_loop car_turbo_loop car_v8_muscle_loop exhaust_pop_01 exhaust_pop_02 "
    "heli_rotor_loop plane_jet_loop plane_prop_loop turbo_bov_01 turbo_bov_02 turbo_spool_loop").split()}
FOLDERS = ("sfx", "world", "vehicles", "weather")
LICENCES = {
    "cc0": "CC0", "pd": "public domain",
    "by": "CC BY (Creative Commons Attribution, its text is on the page), cut and levelled",
}


def table(path):
    with open(path, encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader((l for l in f if l.strip() and not l.startswith("#")), delimiter="\t"))


def read_sound(folder):
    import aud
    names = sorted(n for n in os.listdir(folder) if n.lower().endswith((".ogg", ".mp3", ".wav", ".flac")))
    names.sort(key=lambda n: "-lq." in n)  # the better copy first
    snd = aud.Sound(os.path.join(folder, names[0]))
    data = np.array(snd.data(), dtype=np.float64)
    return data[:, None] if data.ndim == 1 else data[:, :2], snd.specs[0]


def at_our_rate(data, rate):
    if int(rate) != RATE:
        n = int(len(data) * RATE / rate)
        at = np.arange(n) * rate / RATE
        if rate > RATE:  # take out what the lower rate can't hold
            spec = np.fft.rfft(data, axis=0)
            spec[int(len(spec) * RATE / rate * 0.98):] = 0
            data = np.fft.irfft(spec, len(data), axis=0)
        data = np.stack([np.interp(at, np.arange(len(data)), c) for c in data.T], axis=1)
    return data


def write_sound(path, data):
    import aud
    os.makedirs(os.path.dirname(path), exist_ok=True)
    snd = aud.Sound.buffer(np.ascontiguousarray(data, dtype=np.float32), RATE)
    snd.write(path, RATE, data.shape[1], aud.FORMAT_FLOAT32, aud.CONTAINER_OGG, aud.CODEC_VORBIS, 96000 * data.shape[1] + 32000, 4096)


def heard(data):
    """The sound as the ear weighs it (ITU-R BS.1770): less bass, a little more treble."""
    f = np.maximum(np.fft.rfftfreq(len(data), 1.0 / RATE), 1e-6)
    low = (f / 38.0) ** 2 / np.sqrt((1 - (f / 38.0) ** 2) ** 2 + (2 * f / 38.0) ** 2)
    shelf = 10 ** (4.0 / 20 / (1 + (1681.0 / f) ** 2.5))
    return np.fft.irfft(np.fft.rfft(data, axis=0) * (low * shelf)[:, None], len(data), axis=0)


def levels(data, step):
    """Loudness in dB of each stretch of `step` samples."""
    n = max(1, len(data) // step)
    cut = heard(data)[:n * step]
    if len(cut) < n * step:
        cut = np.pad(cut, ((0, n * step - len(cut)), (0, 0)))
    return 10 * np.log10(np.mean(cut.reshape(n, step, -1) ** 2, axis=1).sum(axis=1) + 1e-12) - 0.691


def loudness(data):
    lv = levels(data, min(int(0.1 * RATE), len(data)))
    lv = lv[lv > lv.max() - 20]
    return 10 * np.log10(np.mean(10 ** (lv / 10)))


def steadiest(data, length):
    step = int(0.1 * RATE)
    lv, n = levels(data, step), max(1, int(length / step))
    if len(lv) <= n:
        return 0
    usual = np.median(lv[lv > lv.max() - 40])
    best = min(range(len(lv) - n + 1), key=lambda i: np.ptp(lv[i:i + n]) + 2 * np.std(lv[i:i + n]) + 0.5 * abs(np.mean(lv[i:i + n]) - usual))
    return best * step


def edge(lv, top, way, floor, wait):
    """Where the event around `top` begins (way -1) or ends (way 1): in silence, or in the dip before the next one."""
    i = deep = top
    while 0 <= i + way < len(lv):
        ahead = lv[max(0, i - wait):i] if way < 0 else lv[i + 1:i + 1 + wait]
        if ahead.max() <= floor:
            return i
        i += way
        if lv[i] < lv[deep]:
            deep = i
        elif lv[deep] < lv[top] - 12 and lv[i] > lv[deep] + 10:
            return deep
    return i


def event(data, start, length, take=0):
    """Start and length of the loudest event (take 1: the next loudest, and so on), or of what follows a given start."""
    step = 220
    lv = levels(data, step)
    if start is not None:
        if length is None:
            s = start // step
            top = s + int(np.argmax(lv[s:]))
            length = (edge(lv, top, 1, max(lv[top] - 45, np.percentile(lv, 10) + 3), 16) + 4) * step - start
        return start, length
    quiet, free = np.percentile(lv, 10), lv.copy()
    for k in range(take + 1):
        top = int(np.argmax(free))
        if k and free[top] < max(lv.max() - 24, quiet + 8):
            raise ValueError("only %d separate sounds in this recording" % k)
        a = edge(lv, top, -1, max(lv[top] - 38, quiet + 6), 8)
        b = edge(lv, top, 1, max(lv[top] - 45, quiet + 3), 16)
        free[max(0, a - 12):b + 12] = -200
    start = max(0, a * step - 220)
    return start, length or (b + 4) * step - start


def cut_loop(data, start, length):
    blend = min(int(0.35 * RATE), length // 3)
    slack = int(0.03 * RATE)
    if start is None:
        start = steadiest(data, length + blend + slack)
    length = min(length, len(data) - start - blend - slack)
    if length < blend * 2:
        raise ValueError("too short for a loop")
    seg = data[start:start + length + blend + slack]
    # Move the end a little so the note at the end meets the note at the start.
    head = seg[:blend].mean(axis=1)
    like, reach = -2.0, length
    for d in range(-slack, slack, 4):
        tail = seg[length + d:length + d + blend].mean(axis=1)
        c = float(np.dot(head[::4], tail[::4]) / (np.linalg.norm(head[::4]) * np.linalg.norm(tail[::4]) + 1e-9))
        if c > like:
            like, reach = c, length + d
    up = np.linspace(0, 1, blend)[:, None]
    # Alike sounds add up straight, unlike ones by power, so the join is as loud as the rest.
    mix = np.sqrt(up ** 2 + (1 - up) ** 2 + 2 * max(0.0, like) * up * (1 - up))
    out = seg[:reach].copy()
    out[:blend] = (seg[:blend] * up + seg[reach:reach + blend] * (1 - up)) / mix
    return out


def level_out(data):
    """Takes the swell out of a sound that passes by, so a stretch of it can loop."""
    n = int(0.15 * RATE)
    power = np.concatenate([[0.0], np.cumsum(np.mean(data ** 2, axis=1))])
    at = np.arange(len(data))
    a, b = np.maximum(0, at - n // 2), np.minimum(len(data), at + n // 2)
    return data / np.sqrt((power[b] - power[a]) / (b - a) + 1e-10)[:, None] * 0.1


def cut_shot(data, start, length, take=0):
    given = length is not None
    start, length = event(data, start, length, take)
    out = data[start:start + length].copy()
    if len(out) < 200:
        raise ValueError("nothing there")
    a, b = min(88, len(out) // 4), min(int(0.06 * RATE), len(out) // 3)
    if given and len(out) > RATE:  # cut out of something longer: fade it, don't stop it
        b = min(int(1.5 * RATE), len(out) // 4)
    out[:a] *= np.linspace(0, 1, a)[:, None]
    out[-b:] *= np.linspace(1, 0, b)[:, None] ** 2
    return out


def without_rumble(data, low):
    """Takes out wind and rumble below `low` Hz, softly."""
    f = np.fft.rfftfreq(len(data), 1.0 / RATE)
    keep = 1 / np.sqrt(1 + (low / np.maximum(f, 1e-6)) ** 8)
    return np.fft.irfft(np.fft.rfft(data, axis=0) * keep[:, None], len(data), axis=0)


LAST = {}  # the recording read last: several sounds often come from one


def build_one(row, src, out, take=0):
    folder = os.path.join(src, row["source"])
    if not os.path.isdir(folder):
        raise ValueError("recording %s is not here" % row["source"])
    if folder not in LAST:
        LAST.clear()
        LAST[folder] = read_sound(folder)
    data, rate = LAST[folder]
    num = lambda k: int(float(row[k]) * RATE) if (row.get(k) or "").strip() else None
    start, length = num("start"), num("length")
    if start is not None and length:  # the rest of a long recording isn't needed
        first = max(0, start - RATE)
        data = data[int(first * rate / RATE):int((start + length + 2 * RATE) * rate / RATE)]
        start -= first
    data = at_our_rate(data, rate)
    if len(data) < 400 or np.max(np.abs(data)) < 1e-3:
        raise ValueError("the recording is silent")
    if int(row["channels"] or 1) == 1:
        data = data.mean(axis=1, keepdims=True)
    data = data - data.mean(axis=0)
    if num("low"):
        data = without_rumble(data, float(row["low"]))
    if row["kind"] == "even":
        data = level_out(data)
    if row["kind"] in ("loop", "even"):
        cut = cut_loop(data, start, length or 6 * RATE)
    else:
        cut = cut_shot(data, start, length, take)
    gain = 10 ** ((float(row["level"] or -20) - loudness(cut)) / 20)
    top = np.max(np.abs(cut)) * gain
    if top > 0.84:  # round off the few tallest peaks, never clip
        over = np.abs(cut * gain)
        soft = np.where(over > 0.6, 0.6 + 0.25 * np.tanh((over - 0.6) / 0.25), over)
        cut = np.sign(cut) * soft
    else:
        cut = cut * gain
    write_sound(os.path.join(out, row["file"] + ".ogg"), cut)
    return len(cut) / RATE


def build(a):
    rows = every = table(a.cuts)
    lists = [a.sources] if a.sources else glob.glob(os.path.join(HERE, "sound_sources*.tsv"))
    sources = {r["id"]: r for path in lists for r in table(path)}
    if a.only:
        rows = [r for r in rows if any(o in r["file"] for o in a.only.split(","))]
    made, takes = 0, {}
    for row in sorted(rows, key=lambda r: r["source"]):
        if row["file"].split("/")[0] not in FOLDERS or ".." in row["file"]:
            raise SystemExit("not a sound folder: " + row["file"])
        try:
            same = (row["file"].rsplit("_", 1)[0], row["source"], bool((row["start"] or "").strip()))
            takes[same] = takes.get(same, -1) + 1  # the same recording again without a start: its next event
            print("made    %-34s %5.1f s" % (row["file"], build_one(row, a.src, a.out, takes[same])))
            made += 1
        except Exception as e:
            print("MISSING %-34s %s" % (row["file"], e))
    done = {}  # everything that lies there, also from an earlier run: a maker's name never drops out
    for row in every:
        if os.path.isfile(os.path.join(a.out, row["file"] + ".ogg")):
            done.setdefault(row["source"], []).append(row["file"])
    lines = ["# Recordings in the game", "", "Real recordings, cut and levelled by tools/sounds/build_sounds.py. CC BY means the maker's name must stay here.", ""]
    for sid in sorted(done):
        s = sources[sid]
        lines.append("- **%s**: *%s* by %s, %s, %s" % (", ".join(done[sid]), s["title"], s["author"], LICENCES[s["licence"]], s["page"]))
    os.makedirs(a.out, exist_ok=True)
    with open(os.path.join(a.out, "CREDITS_recordings.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print("SOUNDS BUILT: %d of %d, in %s" % (made, len(rows), a.out))


def game_audio(game):
    if not os.path.isfile(os.path.join(game, "project.godot")):
        raise SystemExit("not the game folder: " + game)
    return os.path.join(game, "assets", "audio")


def add_credits(old, new):
    """The makers in the game's list stay: a source both lists have gets all its files, a new one is added."""
    rows = {}
    for line in old.splitlines() + new.splitlines():
        if line.startswith("- **") and "**: " in line:
            files, rest = line[4:].split("**: ", 1)
            have = rows.setdefault(rest, [])
            have += [n for n in files.split(", ") if n not in have]
    other = [l for l in (old or new).splitlines() if not (l.startswith("- **") and "**: " in l)]
    return "\n".join(other + ["- **%s**: %s" % (", ".join(v), k) for k, v in rows.items()]) + "\n"


def install(a):
    to, note = game_audio(a.install), os.path.join(a.backup, "installed.json") if a.dry_run else mounted_backup_path(os.path.join(a.backup, "installed.json"))
    seen = json.load(open(note)) if os.path.isfile(note) else {}
    names = ["CREDITS_recordings.md"]
    for d in FOLDERS:
        p = os.path.join(a.out, d)
        names += [d + "/" + n for n in sorted(os.listdir(p)) if n.endswith(".ogg")] if os.path.isdir(p) else []
    count = 0
    for name in names:
        new, old = os.path.join(a.out, name), os.path.join(to, name)
        if name[:-4] in KEEP and os.path.isfile(old):
            print("kept    %s (Will's own)" % name)
            continue
        credits = name.endswith(".md") and os.path.isfile(old)
        print("%s %s" % ("add to " if credits else "replace" if os.path.isfile(old) else "add    ", name))
        count += 1
        if a.dry_run:
            continue
        if name not in seen:  # only the first time: later runs would back up our own file
            seen[name] = os.path.isfile(old)
            if seen[name]:
                backup_file = mounted_backup_path(os.path.join(a.backup, name))
                os.makedirs(os.path.dirname(backup_file), exist_ok=True)
                shutil.copy2(old, backup_file)
            os.makedirs(a.backup, exist_ok=True)
            json.dump(seen, open(note, "w"), indent=1)
        os.makedirs(os.path.dirname(old), exist_ok=True)
        if credits:
            with open(old, encoding="utf-8") as f, open(new, encoding="utf-8") as g:
                text = add_credits(f.read(), g.read())
            with open(old, "w", encoding="utf-8") as f:
                f.write(text)
            continue
        shutil.copy2(new, old)
    print("SOUNDS %s: %d files" % ("THAT WOULD GO IN" if a.dry_run else "INSTALLED", count))


def undo(a):
    to, note = game_audio(a.undo), mounted_backup_path(os.path.join(a.backup, "installed.json"))
    if not os.path.isfile(note):
        raise SystemExit("no backup in " + a.backup)
    seen = json.load(open(note))
    for name, was_there in seen.items():
        old = os.path.join(to, name)
        if was_there:
            shutil.copy2(mounted_backup_path(os.path.join(a.backup, name)), old)
        elif os.path.isfile(old):
            os.remove(old)
    os.replace(note, note + ".undone")
    print("SOUNDS UNDONE: %d files as they were" % len(seen))


def main():
    p = argparse.ArgumentParser()
    for k in ("src", "out", "only", "install", "undo", "backup"):
        p.add_argument("--" + k)
    p.add_argument("--cuts", default=os.path.join(HERE, "sound_cuts.tsv"))
    p.add_argument("--sources", help="one list instead of every sound_sources*.tsv beside this script")
    p.add_argument("--dry-run", action="store_true")
    a = p.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])
    if (a.install or a.undo) and not a.backup:
        p.error("--backup is needed")
    if a.undo and a.dry_run:
        p.error("--dry-run cannot be used with --undo")
    if (a.install or a.undo) and not a.dry_run:
        a.backup = mounted_backup_path(a.backup)
    if a.undo:
        undo(a)
    elif a.install:
        install(a)
    else:
        try:
            import aud  # noqa: F401
        except ImportError:
            import bpy  # noqa: F401 (the cloud's copy of Blender loads aud with it)
        build(a)


if __name__ == "__main__":
    try:
        main()
    except SystemExit as e:  # Blender ends with 0 whatever happens inside a script
        if e.code not in (None, 0):
            print("SOUNDS STOPPED:", e.code)
            sys.stdout.flush()
            os._exit(1)
