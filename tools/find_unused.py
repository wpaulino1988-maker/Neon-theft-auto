#!/usr/bin/env python3
"""List files that nothing names, and files that are there twice. Read only: it never changes a thing.

It starts at project.godot and follows every path, class name and uid from file to file. Paths that the
code builds while it runs ("res://assets/immersion/%s.glb", DIR + name) are followed too: such a file
counts as named only when a text that the game reads also holds its name. Every art file gets one answer:

  game         the game names it, or it belongs to a model that the game names
  by name      the game reads this folder and a text it reads holds the name. Nearly always used
  budget art   a full-size model for which a ready-made .res in assets/vehicles/budget is loaded instead
  check        the game can build this path, but no text holds the name. Look before you judge
  tests, tools, docs   only a test, a tool or a page names it
  nobody       nothing names it
  old picture  it sits beside its model, but the model no longer holds a picture of that name

"nobody" is a strong hint and no proof. Search for the name once more before you move anything.
In a copy without the art it goes by the .import records, and sizes are unknown there.

Usage, from anywhere:
    python tools/find_unused.py                       short summary
    python tools/find_unused.py --out PATH            the full list too, tab-separated, outside the game folder
"""
import argparse, collections, hashlib, json, os, re, struct, sys, time
from urllib.parse import unquote

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SKIP = {".git", ".godot", ".venv", "venv", "__pycache__", "build", "android", "export_templates", "node_modules",
	"_gemini_bridge", "_audio_inbox", "_texture_inbox", ".staging_raw_vehicles"}
TEXT = {".gd", ".tscn", ".tres", ".gdshader", ".gdshaderinc", ".json", ".cfg", ".godot", ".tsv", ".csv", ".txt",
	".gltf", ".py", ".js", ".cjs", ".ps1", ".cmd", ".sh", ".md", ".html", ".rs"}
IMPORTED = {".png", ".jpg", ".jpeg", ".webp", ".svg", ".exr", ".hdr", ".tga", ".bmp", ".glb", ".gltf", ".fbx",
	".blend", ".wav", ".ogg", ".mp3", ".ttf", ".otf", ".woff", ".woff2"}
PICTURES = {".png", ".jpg", ".jpeg", ".webp"}
PAPERS = {".md", ".txt"}  # licences and credits stay with their art and are never "unused"
BUDGET = "assets/vehicles/budget/"
# Folders of which only a list names the files (vehicle_catalog.json). A like-sounding word is no proof there.
LISTED = ("assets/vehicles/cars/", "assets/vehicles/wheels/stock/")
# Lists of which the game reads only some rows. modules/combat/weapon_db.gd skips all but these.
ROWS = {"assets/weapons/INDEX.tsv": "\textra_firearms\t"}

QUOTED = re.compile(r'"((?:[^"\\\n]|\\.)*)"|\'((?:[^\'\\\n]|\\.)*)\'')
CONST = re.compile(r'\b(?:const|var)\s+(\w+)\s*(?::\s*\w*\s*)?:?=\s*((?:"[^"\n]*"|\w+)(?:\s*\+\s*(?:"[^"\n]*"|\w+))*)\s*(?:#.*)?$', re.M)
JOINED = re.compile(r'\b([A-Z][A-Z0-9_]+)\s*\+\s*"([^"\n]*)"')
HOLE = re.compile(r'%[-+0-9.]*[sdif]|\{[^}/]*\}')
WORD = re.compile(r'[^\W_][\w.-]*|_[\w.-]+')
CLASS = re.compile(r'^class_name\s+(\w+)', re.M)
UID = re.compile(r'uid://\w+')
MENTION = re.compile(r'(?:res://)?((?:assets|core|data|docs|modules|prefabs|scenes|scripts|shaders|standalone_models|tests|tools|ui)[/\\][\w./\\-]+)')


def walk(root):
	"""Every file with its size, by path from the root with forward slashes."""
	files, todo = {}, [root]
	while todo:
		folder = todo.pop()
		try:
			entries = list(os.scandir(folder))
		except OSError:
			continue
		if folder != root and any(e.name == ".gdignore" for e in entries):
			continue  # Godot doesn't look in here either
		for e in entries:
			if e.is_symlink() or e.name.startswith(".") and folder == root and e.is_file():
				continue
			if e.is_dir():
				if e.name not in SKIP and not (e.name == "models" and folder.endswith("voice_sidecar")):
					todo.append(e.path)
			else:
				files[os.path.relpath(e.path, root).replace(os.sep, "/")] = e.stat().st_size
	return files


def read(root, path):
	with open(os.path.join(root, path), encoding="utf-8-sig", errors="replace") as f:
		return f.read()


def glb_json(root, path):
	"""The description inside a .glb, without reading the model itself. None when it can't be read."""
	try:
		with open(os.path.join(root, path), "rb") as f:
			head = f.read(20)
			if head[:4] != b"glTF":
				return None
			return json.loads(f.read(struct.unpack("<I", head[12:16])[0]))
	except (OSError, ValueError, struct.error):
		return None


def folded(text):
	"""Constants that are put together from others in the same file: STOCK := ROOT + "wheels/stock/"."""
	known = {}
	for name, expr in CONST.findall(text):
		out = ""
		for part in re.findall(r'"([^"\n]*)"|(\w+)', expr):
			if part[1] and part[1] not in known:
				out = None
				break
			out += known[part[1]] if part[1] else part[0]
		if out:
			known[name] = out
	return known


class Scan:
	def __init__(self, root):
		self.root = root
		self.disk = walk(root)
		self.items = set()  # sources: a file with an .import record counts even when only the record is here
		for p in self.disk:
			if p.endswith(".import"):
				self.items.add(p[:-7])
			elif not p.endswith(".uid"):
				self.items.add(p)
		self.folders = collections.defaultdict(list)
		for p in self.items:
			self.folders[p.rpartition("/")[0]].append(p)
		self.folder_names = set()
		for d in list(self.folders):
			while d:
				self.folder_names.add(d)
				d = d.rpartition("/")[0]
		self.by_class, self.by_uid, self.text = {}, {}, {}
		for p in self.items:
			ext = os.path.splitext(p)[1].lower()
			if p in self.disk and (ext in TEXT or p.endswith("project.godot")) and self.disk[p] < 30_000_000:
				t = self.text[p] = read(root, p)
				if ext == ".gd":
					for c in CLASS.findall(t):
						self.by_class[c] = p
				elif ext in (".tscn", ".tres"):
					m = UID.search(t.partition("\n")[0])
					if m:
						self.by_uid[m.group()] = p
			for side in (".import", ".uid"):
				if p + side in self.disk:
					m = UID.search(read(root, p + side)[:600])
					if m:
						self.by_uid[m.group()] = p
		self.owner, self.stale = self.pictures()
		self.user, self.why, self.words, self.dirs, self.holes = {}, {}, set(), set(), set()

	@staticmethod
	def beside(g, folder):
		"""The files that a .gltf or .glb keeps outside itself."""
		return [os.path.normpath(folder + "/" + unquote(i["uri"])).replace(os.sep, "/")
			for i in g.get("images", []) + g.get("buffers", []) if i.get("uri", "data:")[:5] != "data:"]

	def pictures(self):
		"""Godot lays the pictures of body.glb beside it as body_<name>.png. Which model does each belong to?"""
		owner, stale, inside, beside = {}, set(), {}, set()
		plain = lambda s: re.sub(r"[\W_]", "", s).lower()
		for folder, paths in self.folders.items():
			stems = {os.path.splitext(p)[0]: p for p in paths if p.endswith(".glb")}
			for p in paths if stems else ():
				if os.path.splitext(p)[1].lower() not in PICTURES:
					continue
				stem = os.path.splitext(p)[0]
				cut = stem.rfind("_")
				while cut > len(folder) and stem[:cut] not in stems:
					cut = stem.rfind("_", 0, cut)
				if cut <= len(folder):
					continue
				model = owner[p] = stems[stem[:cut]]
				if model not in self.disk:
					continue
				if model not in inside:
					g = glb_json(self.root, model)
					inside[model] = None if g is None else [plain(i.get("name") or str(n)) for n, i in enumerate(g.get("images", []))]
					beside.update(self.beside(g or {}, folder))
				names, own = inside[model], plain(stem[cut + 1:])
				if names is not None and p not in beside and not any(n and own.startswith(n) or own == n for n in names):
					stale.add(p)
		return owner, stale

	def hit(self, path, who, todo, why=""):
		if path in self.items and path not in self.user:
			self.user[path] = who
			self.why[path] = why
			todo.append(path)

	def links(self, path, who, todo):
		"""Mark all that this file names."""
		t, ext, here = self.text.get(path), os.path.splitext(path)[1].lower(), path.rpartition("/")[0]
		if path.endswith(".glb"):
			for p in self.beside(glb_json(self.root, path) or {} if path in self.disk else {}, here):
				self.hit(p, who, todo, path)
			if path.startswith(LISTED):  # vehicle_budget.gd swaps the model for its ready-made one
				self.hit(BUDGET + path[len("assets/vehicles/"):-4] + ".res", who, todo, path)
		if path + ".import" in self.disk:
			for m in re.findall(r'"res://((?!\.godot/)[^"]+)"', read(self.root, path + ".import")):
				self.hit(m, who, todo, path)
		if t is None:
			return
		if who == "game" and path in ROWS:
			t = "\n".join(line for line in t.splitlines() if ROWS[path] in line)
		if ext == ".gltf":
			try:
				g = json.loads(t)
			except ValueError:
				return
			for p in self.beside(g, here):
				self.hit(p, who, todo, path)
			return
		strings = [a or b for a, b in QUOTED.findall(t)] if ext not in (".tsv", ".md", ".txt", ".csv") else re.split(r"[\t\n,]", t)
		if ext == ".gd":
			consts = folded(t)
			strings += consts.values()
			strings += [consts[a] + b for a, b in JOINED.findall(t) if a in consts]
			for w in set(re.findall(r"\b[A-Z]\w*", t)):
				if w in self.by_class:
					self.hit(self.by_class[w], who, todo, path)
		for m in MENTION.findall(t):
			self.hit(m.replace("\\", "/").rstrip("."), who, todo, path)
		for u in UID.findall(t):
			if u in self.by_uid:
				self.hit(self.by_uid[u], who, todo, path)
		for s in strings:
			s = s.strip().replace("\\\\", "/").replace("\\", "/")
			if not s or len(s) > 300:
				continue
			full = s.partition("res://")[2] if "res://" in s else s
			self.hit(full, who, todo, path)
			if "/" in full or "." in full:
				self.hit(os.path.normpath(here + "/" + full).replace(os.sep, "/"), who, todo, path)
			if full.strip("/") in self.folder_names and "/" in full:
				self.dirs.add(full.strip("/"))
			if HOLE.search(full) and "/" in full and full.split("/")[0] in self.folder_names:
				self.holes.add(full)
			for w in WORD.findall(HOLE.sub(" ", s)):
				self.words.add(w)
				self.words.add(w.rpartition(".")[0])
			self.words.update(re.split(r"[/\s]", full))

	def named(self, path, start):
		"""Do the texts read so far hold every part of the path after `start`?"""
		parts = path[len(start):].strip("/").split("/")
		parts[-1:] = [parts[-1]] if parts[-1] in self.words else [os.path.splitext(parts[-1])[0]]
		return all(self.is_word(p) for p in parts)

	def is_word(self, s):
		if s in self.words:
			return True
		bare = re.sub(r"([_-]?\d+)+$", "", s)  # radio_ad_03_01: the numbers are counted up in code
		if len(bare) > 2 and bare in self.words:
			return True
		return any(t[:m.start()] in self.words and (t[m.start():] in self.words or t[m.end():] in self.words)
			for t in {s, bare} for m in re.finditer("[_-]", t))

	def follow(self, starts, who):
		todo = []
		for s in starts:
			self.hit(s, who, todo)
		maybe = {}
		while True:
			while todo:
				self.links(todo.pop(), who, todo)
			for p, model in self.owner.items():  # pictures go with their model
				if p not in self.stale and self.user.get(model) == who:
					self.hit(p, who, todo, model)
			shapes = [(h, re.compile("".join("[^/]*" if HOLE.fullmatch(x) else re.escape(x) for x in re.split("(" + HOLE.pattern + ")", h)))) for h in self.holes]
			for p in self.items:
				if p in self.user or p in self.owner and p not in self.stale or p.startswith(LISTED) or p.endswith((".gd", ".tscn")) and who == "game":
					continue
				up = p.rpartition("/")[0]
				while up:
					if up in self.dirs:
						maybe[p] = up + "/"
						if self.named(p, up):
							self.hit(p, who, todo, "by name in " + up)
						break
					up = up.rpartition("/")[0]
				if p in self.user:
					continue
				for h, shape in shapes:
					if shape.fullmatch(p):
						maybe[p] = h
						if self.named(p, HOLE.split(h)[0].rpartition("/")[0]):
							self.hit(p, who, todo, "by name in " + h)
						break
			if not todo:
				return maybe

	def run(self):
		maybe = self.follow(["project.godot", "export_presets.cfg"], "game")
		self.may_be_built = {p: h for p, h in maybe.items() if p not in self.user}
		self.words, self.dirs, self.holes = set(), set(), set()
		self.follow([p for p in self.items if p.startswith("tests/")], "tests")
		self.follow([p for p in self.items if p.startswith(("tools/", "standalone_models/"))], "tools")
		pages = [p for p in self.items if (p.startswith("docs/") or "/" not in p) and not p.endswith("INDEX.tsv")]
		todo = []
		for p in pages:
			self.hit(p, "docs", todo)
			self.links(p, "docs", todo)

	def answer(self, p):
		if p in self.stale and self.user.get(p) != "game":
			return "old picture"
		who = self.user.get(p, "nobody")
		if who == "game":
			if p.startswith(LISTED) and p.endswith(".glb") and BUDGET + p[len("assets/vehicles/"):-4] + ".res" in self.disk:
				return "budget art"  # its pictures stay "game": the .res may still use them
			return "by name" if self.why.get(self.owner.get(p, p), "").startswith("by name") else "game"
		if p in self.may_be_built or self.owner.get(p) in self.may_be_built:
			return "check"
		return who


def doubles(root, disk):
	"""Files with the same content. Only files of equal size are read."""
	sizes = collections.defaultdict(list)
	for p, n in disk.items():
		if n > 255 and not p.endswith((".import", ".uid")):
			sizes[n].append(p)
	out = []
	for n, paths in sizes.items():
		if len(paths) < 2:
			continue
		same = collections.defaultdict(list)
		for p in paths:
			h = hashlib.blake2b(digest_size=16)
			try:
				with open(os.path.join(root, p), "rb") as f:
					while block := f.read(1 << 20):
						h.update(block)
			except OSError:
				continue
			same[h.digest()].append(p)
		out += [(n, sorted(g)) for g in same.values() if len(g) > 1]
	return sorted(out, key=lambda g: -g[0] * (len(g[1]) - 1))


def mb(n):
	return "%.1f MB" % (n / 1e6)


def main():
	ap = argparse.ArgumentParser(description="List files that nothing names, and files that are there twice. Read only.")
	ap.add_argument("--root", default=ROOT, help="game folder (default: the one this script is in)")
	ap.add_argument("--out", help="write the full list to this new file, outside the game folder")
	a = ap.parse_args()
	root = os.path.abspath(a.root)
	if not os.path.isfile(os.path.join(root, "project.godot")):
		sys.exit("No project.godot in " + root)
	if a.out:
		out = os.path.abspath(a.out)
		if os.path.exists(out):
			sys.exit("Stopped: that file exists already, choose a new name.")
		if os.path.normcase(os.path.realpath(out)).startswith(os.path.normcase(os.path.realpath(root)) + os.sep):
			sys.exit("Stopped: choose a place outside the game folder, so that nothing in it changes.")
	t0 = time.time()
	s = Scan(root)
	s.run()
	art = [p for p in s.items if p.startswith("assets/") or os.path.splitext(p)[1].lower() in IMPORTED]
	art = [p for p in art if os.path.splitext(p)[1].lower() not in PAPERS]
	other = [p for p in s.items if p.startswith(("core/", "modules/", "scripts/", "scenes/", "prefabs/", "shaders/", "ui/", "data/", "addons/"))
		and p not in set(art) and os.path.splitext(p)[1].lower() not in PAPERS]
	twice = doubles(root, s.disk)
	lost = sorted(p[:-7] for p in s.disk if p.endswith(".import") and p[:-7] not in s.disk)
	bare = sorted(p for p in s.disk if os.path.splitext(p)[1].lower() in IMPORTED and p + ".import" not in s.disk)
	lone = sorted(p for p in s.disk if p.endswith(".uid") and p[:-4] not in s.disk)
	groups = collections.defaultdict(list)
	for p in art:
		groups[s.answer(p)].append(p)
	size = lambda ps: sum(s.disk.get(p, 0) for p in ps)

	print("%d files, %s, read in %.0f s. Nothing was changed." % (len(s.disk), mb(sum(s.disk.values())), time.time() - t0))
	here = sum(p in s.disk for p in art)
	if here < len(art) * 0.9:
		print("NOTE: only %d of %d art files are in this copy, so sizes and doubles are far too low." % (here, len(art)))
	print("\nArt and imported files, by who names them")
	for k in ["game", "by name", "budget art", "check", "tests", "tools", "docs", "nobody", "old picture"]:
		print("  %-12s %6d files  %10s" % (k, len(groups[k]), mb(size(groups[k]))))
	idle = [p for p in other if s.answer(p) not in ("game", "by name")]
	print("Scripts, scenes, shaders and data outside assets/ that the game doesn't name: %d, %s" % (len(idle), mb(size(idle))))
	beside = sum(n for n, g in twice for p in g[1:] if p in s.owner)
	print("Doubles by content: %d groups, %s more than once" % (len(twice), mb(sum(n * (len(g) - 1) for n, g in twice))))
	ready = sum(p.startswith("assets/") and p.endswith((".res", ".scn")) for p in s.disk)
	if beside:
		print("  %s of that are pictures beside their own model: Godot writes those again, so only a new model file helps" % mb(beside))
	print("Import records without their file: %d.  Files without an import record: %d.  .uid without script: %d" % (len(lost), len(bare), len(lone)))
	if ready:
		print("%d ready-made .res files can't be read by this script. A picture that only they use shows up as nobody." % ready)
	by_folder = collections.Counter()
	count = collections.Counter()
	for k in ["nobody", "old picture", "docs", "tools", "tests", "check"]:
		for p in groups[k]:
			by_folder[(k, p.rpartition("/")[0])] += s.disk.get(p, 0)
			count[(k, p.rpartition("/")[0])] += 1
	print("\nLargest folders not named by the game")
	for (k, d), n in sorted(by_folder.items(), key=lambda x: (-x[1], -count[x[0]], x[0]))[:15]:
		print("  %10s %5d files  %-11s %s" % (mb(n), count[(k, d)], k, d))
	if not a.out:
		print("\nAdd --out PATH for the full list.")
		return
	rows = ["answer\tbytes\tpath\tnote"]
	for k in ["nobody", "old picture", "docs", "tools", "tests", "check", "by name", "budget art"]:
		for p in sorted(groups[k], key=lambda p: (-s.disk.get(p, 0), p)):
			note = "picture of " + s.owner[p] if p in s.owner else s.may_be_built.get(p) or s.why.get(p, "")
			rows.append("%s\t%s\t%s\t%s" % (k, s.disk.get(p, "?"), p, note))
	rows += ["code: %s\t%s\t%s\t" % (s.answer(p), s.disk.get(p, "?"), p) for p in sorted(idle)]
	for n, g in twice:
		rows += ["double\t%d\t%s\tsame as %s" % (n, p, g[0]) for p in g[1:]]
	rows += ["record without file\t?\t%s\t" % p for p in lost]
	rows += ["file without record\t%d\t%s\t" % (s.disk[p], p) for p in bare]
	rows += ["uid without script\t%d\t%s\t" % (s.disk[p], p) for p in lone]
	with open(out, "x", encoding="utf-8", newline="\n") as f:
		f.write("\n".join(rows) + "\n")
	print("\nFull list: %d rows in %s" % (len(rows) - 1, out))


if __name__ == "__main__":
	if hasattr(sys.stdout, "reconfigure"):
		sys.stdout.reconfigure(errors="replace")
	main()
