#!/usr/bin/env python3
"""Stand-in art for a clone without the real files, so the tests build whole people and buildings.

Why: art isn't in Git. Without it `Human.build_model` and three buildings stop halfway with a script
error, so every test that boots the city tested half a city and still said PASS.

Makes: people (from the skeletons that are in Git, with a simple body), the player Kit47 and DadMain
(boxes on the 23 bones and with the clips that scripts/human.gd and the tests look up; their poses are
made up, so nothing about looks can be judged on them) and the few models whose loading is not guarded,
as plain boxes. It never touches a file that exists, and does nothing when real art is
there (Will's PC). The stand-ins are ignored by Git like all art. Tests of the art itself still say
"no art" and skip, because they look for other files.

Usage: python3 tools/cloud_art.py [--remove]   (from the repo root, before the first --import)
"""
import base64, json, math, os, random, struct, sys, zlib

MARK = ".cloud_art.json"  # what this script made, so --remove takes away only that
BOXES = {  # path: size in metres
	"assets/props_world/coastal_bush.glb": (1.4, 1.1, 1.4),
	"assets/props_world/palm_tree_tall.glb": (4.0, 9.0, 4.0),
	"assets/immersion/vending.glb": (1.0, 1.9, 0.9),
}
STORY = "assets/characters/story"  # Human.STORY_DIRS: folder: (scale of the body, its own clip)
STORY_KINDS = {"Kit47": (1.0, "Mayday_Line"), "DadMain": (1.04, "Glasses_Off")}
STORY_TIERS = ["play", "dialogue", "far"]
# bone: (parent, where it is at rest, box low corner, box high corner), metres, +X left, +Z forward, arms out.
# The ankle is 137 mm above the sole and the boot ends 208 mm ahead of it, as foot_ik.gd measured on Kit.
HIP_Y = 0.92
BONES = {
	"root": (None, (0, 0, 0), None, None),
	"hips": ("root", (0, 0.96, 0), (-0.16, -0.10, -0.10), (0.16, 0.10, 0.10)),
	"spine": ("hips", (0, 1.08, 0), (-0.15, 0, -0.10), (0.15, 0.16, 0.10)),
	"chest": ("spine", (0, 1.24, 0), (-0.18, 0, -0.11), (0.18, 0.22, 0.11)),
	"neck": ("chest", (0, 1.47, 0), (-0.05, 0, -0.05), (0.05, 0.09, 0.05)),
	"head": ("neck", (0, 1.55, 0.01), (-0.08, 0, -0.10), (0.08, 0.23, 0.10)),
	"Socket_Head": ("head", (0, 1.78, 0.01), None, None),
}
for _s, _x in (("l", 1), ("r", -1)):
	def _box(a, b, x=_x):
		return ((a[0], a[1], a[2]), (b[0], b[1], b[2])) if x > 0 else ((-b[0], a[1], a[2]), (-a[0], b[1], b[2]))
	BONES.update({
		"clavicle_" + _s: ("chest", (0.04 * _x, 1.42, 0), *_box((0, -0.04, -0.05), (0.13, 0.04, 0.05))),
		"upperarm_" + _s: ("clavicle_" + _s, (0.18 * _x, 1.42, 0), *_box((0, -0.05, -0.05), (0.28, 0.05, 0.05))),
		"lowerarm_" + _s: ("upperarm_" + _s, (0.46 * _x, 1.42, 0), *_box((0, -0.04, -0.04), (0.25, 0.04, 0.04))),
		"hand_" + _s: ("lowerarm_" + _s, (0.71 * _x, 1.42, 0), *_box((0, -0.02, -0.045), (0.18, 0.02, 0.045))),
		"Socket_Hand_" + _s.upper(): ("hand_" + _s, (0.79 * _x, 1.42, 0), None, None),
		"thigh_" + _s: ("hips", (0.095 * _x, HIP_Y, 0), (-0.075, -0.41, -0.08), (0.075, 0, 0.08)),
		"calf_" + _s: ("thigh_" + _s, (0.095 * _x, 0.51, 0), (-0.055, -0.373, -0.06), (0.055, 0, 0.06)),
		"foot_" + _s: ("calf_" + _s, (0.095 * _x, 0.137, 0), (-0.05, -0.137, -0.07), (0.05, 0, 0.208)),
	})
REAL = ["assets/vehicles", "assets/props_world", "assets/characters"]

JPEG = base64.b64decode(  # 8 x 8 grey
	"/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDABsSFBcUERsXFhceHBsgKEIrKCUlKFE6PTBCYFVlZF9VXVtqeJmBanGQc1tdhbWGkJ6jq62rZ4C8yb"
	"qmx5moq6T/wAALCAAIAAgBAREA/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIh"
	"MUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhI"
	"WGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/9oACAEBAAA/AJ6/"
	"/9k=")


def png(size=4, grey=150):
	raw = b"".join(b"\x00" + bytes([grey, grey, grey]) * size for _ in range(size))
	def chunk(t, d):
		return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
	return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b"")


def body_bin(g):
	"""Fills a glTF buffer so that every mesh is a cloud of small triangles inside its real box."""
	buf = bytearray(g["buffers"][0]["byteLength"])
	rnd = random.Random(7)
	kinds = {}
	for m in g.get("meshes", []):
		for p in m["primitives"]:
			for k, a in p["attributes"].items():
				kinds[a] = k
			if "indices" in p:
				kinds[p["indices"]] = "INDEX:%d" % g["accessors"][p["attributes"]["POSITION"]]["count"]
	for s in g.get("skins", []):
		if "inverseBindMatrices" in s:
			kinds[s["inverseBindMatrices"]] = "IBM"
	for an in g.get("animations", []):
		for sm in an["samplers"]:
			kinds[sm["input"]] = "TIME"
			kinds[sm["output"]] = "KEYS"
	size = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
	fmt = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}
	for i, a in enumerate(g["accessors"]):
		if "bufferView" not in a:
			continue
		v = g["bufferViews"][a["bufferView"]]
		n, f = size[a["type"]], fmt[a["componentType"]]
		step = v.get("byteStride") or n * struct.calcsize(f)
		at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
		kind = kinds.get(i, "")
		count = a["count"]
		top = {"B": 255, "H": 65535}.get(f, 1)
		for e in range(count):
			if kind == "POSITION":
				if e % 3 == 0:
					c = [rnd.uniform(lo, hi) for lo, hi in zip(a["min"], a["max"])]
				x = [min(hi, max(lo, c[j] + rnd.uniform(-0.03, 0.03) * (hi - lo))) for j, (lo, hi) in enumerate(zip(a["min"], a["max"]))]
			elif kind == "NORMAL":
				x = [0.0, 1.0, 0.0]
			elif kind == "TANGENT":
				x = [1.0, 0.0, 0.0, 1.0]
			elif kind.startswith("WEIGHTS"):
				x = [top if kind.endswith("0") else 0, 0, 0, 0]
			elif kind.startswith("INDEX"):
				x = [e % int(kind[6:])]
			elif kind == "IBM":
				x = [1.0 if j % 5 == 0 else 0.0 for j in range(16)]
			elif kind == "TIME":
				lo, hi = a.get("min", [0.0])[0], a.get("max", [1.0])[0]
				x = [lo + (hi - lo) * e / max(1, count - 1)]
			elif kind == "KEYS" and n == 4:
				x = [0.0, 0.0, 0.0, 1.0]
			elif kind.startswith("COLOR"):
				x = [top] * n
			else:
				x = [0] * n
			struct.pack_into("<%d%s" % (n, f), buf, at + e * step, *x)
	return bytes(buf)


def box_glb(w, h, d):
	v, idx = [], []
	for ax in range(3):
		for sgn in (-1, 1):
			nrm = [0, 0, 0]; nrm[ax] = sgn
			a, b = [k for k in range(3) if k != ax]
			base = len(v)
			for p, q in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
				c = [0, 0, 0]; c[ax] = sgn; c[a] = p; c[b] = q
				v.append((c[0] * w / 2, (c[1] + 1) * h / 2, c[2] * d / 2, *nrm, (p + 1) / 2, (q + 1) / 2))
			idx += [base, base + 1, base + 2, base, base + 2, base + 3]
	vb = b"".join(struct.pack("<8f", *x) for x in v); ib = struct.pack("<%dH" % len(idx), *idx)
	j = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": "StandIn"}],
		"meshes": [{"name": "StandIn", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}]}],
		"materials": [{"name": "StandIn", "pbrMetallicRoughness": {"baseColorFactor": [0.5, 0.5, 0.5, 1]}}],
		"bufferViews": [{"buffer": 0, "byteLength": len(vb), "byteStride": 32, "target": 34962}, {"buffer": 0, "byteOffset": len(vb), "byteLength": len(ib), "target": 34963}],
		"accessors": [{"bufferView": 0, "componentType": 5126, "count": len(v), "type": "VEC3", "min": [-w / 2, 0, -d / 2], "max": [w / 2, h, d / 2]},
			{"bufferView": 0, "byteOffset": 12, "componentType": 5126, "count": len(v), "type": "VEC3"},
			{"bufferView": 0, "byteOffset": 24, "componentType": 5126, "count": len(v), "type": "VEC2"},
			{"bufferView": 1, "componentType": 5123, "count": len(idx), "type": "SCALAR"}]}
	return glb(j, vb + ib)


def glb(j, bb):
	j["buffers"] = [{"byteLength": len(bb)}]
	js = json.dumps(j).encode(); js += b" " * (-len(js) % 4); bb += b"\0" * (-len(bb) % 4)
	return struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(bb)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(bb), 0x004E4942) + bb


def qmul(a, b):
	ax, ay, az, aw = a; bx, by, bz, bw = b
	return (aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz)


def story_pose(clip, u):
	"""One moment (0..1) of a clip: turns about X (forward is minus) per bone, and the height of the hip joints."""
	sw = math.sin(u * math.tau)
	thigh, knee, foot, arm, elbow, lean, hip = [0.0, 0.0], [0.02, 0.02], [0.0, 0.0], [0.0, 0.0], [-0.15, -0.15], 0.0, HIP_Y
	if clip in ("Walk", "Run"):
		a, hip = (0.5, HIP_Y - 0.03) if clip == "Walk" else (0.8, HIP_Y - 0.06)
		thigh, arm = [-a * sw, a * sw], [a * 0.7 * sw, -a * 0.7 * sw]
		knee = [0.1 + a * max(0.0, math.cos(u * math.tau)), 0.1 + a * max(0.0, -math.cos(u * math.tau))]
		elbow, lean = [-0.3 - a, -0.3 - a], 0.15 * a
	elif clip == "Crouch":
		thigh, knee, foot, lean, hip = [-1.0, -1.0], [1.6, 1.6], [-0.6, -0.6], 0.3, 0.60
	elif clip == "Sit":
		thigh, knee, arm, elbow, hip = [-1.45, -1.45], [1.2, 1.2], [-0.8, -0.8], [-0.4, -0.4], 0.45
	elif clip == "Ride_Scooter":  # BikeVehicle.RIDE_HIP
		thigh, knee, foot, arm, elbow, hip = [-1.2, -1.2], [1.3, 1.3], [-0.1, -0.1], [-0.9, -0.9], [-0.3, -0.3], 0.656
	else:
		lean = 0.01 * sw  # breathing
	turn = {"spine": lean, "chest": lean * 0.5, "neck": 0.0, "head": -lean + (0.2 * sw if "_" in clip else 0.0)}
	for i, s in enumerate("lr"):
		turn.update({"thigh_" + s: thigh[i], "calf_" + s: knee[i], "foot_" + s: foot[i], "upperarm_" + s: arm[i], "lowerarm_" + s: elbow[i]})
	return turn, hip


def story_glb(scale, own_clip):
	"""A body of boxes, each on one bone, with every clip the game asks for."""
	names = list(BONES)
	buf, views, accs = bytearray(), [], []
	def add(fmt, kind, comp, rows, target=None, minmax=False):
		buf.extend(b"\0" * (-len(buf) % 4))
		data = b"".join(struct.pack("<" + fmt, *r) for r in rows)
		views.append({"buffer": 0, "byteOffset": len(buf), "byteLength": len(data)} | ({"target": target} if target else {}))
		accs.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(rows), "type": kind}
			| ({"min": [min(c) for c in zip(*rows)], "max": [max(c) for c in zip(*rows)]} if minmax else {}))
		buf.extend(data)
		return len(accs) - 1
	f32 = lambda x: struct.unpack("<f", struct.pack("<f", x))[0]
	pos, nrm, uv, joints, weights, idx, nodes = [], [], [], [], [], [], []
	for b, (parent, at, lo, hi) in BONES.items():
		up = BONES[parent][1] if parent else (0, 0, 0)
		kids = [names.index(k) for k in names if BONES[k][0] == b]
		nodes.append({"name": b, "translation": [(at[i] - up[i]) * scale for i in range(3)]} | ({"children": kids} if kids else {}))
		if lo is None:
			continue
		for ax in range(3):
			for sgn in (0, 1):
				p, q = [k for k in range(3) if k != ax]
				first = len(pos)
				for s, t in ((0, 0), (1, 0), (1, 1), (0, 1)):
					c = [0, 0, 0]; c[ax] = (lo, hi)[sgn][ax]; c[p] = (lo, hi)[s][p]; c[q] = (lo, hi)[t][q]
					n = [0, 0, 0]; n[ax] = sgn * 2 - 1
					pos.append([f32((at[i] + c[i]) * scale) for i in range(3)]); nrm.append(n); uv.append((s, t))
					joints.append((names.index(b), 0, 0, 0)); weights.append((1, 0, 0, 0))
				# glTF fronts are counter-clockwise; p x q points along +ax except for Y.
				quad = (0, 1, 2, 0, 2, 3) if (sgn == 1) != (ax == 1) else (0, 2, 1, 0, 3, 2)
				idx += [(first + k,) for k in quad]
	prim = {"attributes": {"POSITION": add("3f", "VEC3", 5126, pos, 34962, True), "NORMAL": add("3f", "VEC3", 5126, nrm, 34962),
		"TEXCOORD_0": add("2f", "VEC2", 5126, uv, 34962), "JOINTS_0": add("4B", "VEC4", 5121, joints, 34962),
		"WEIGHTS_0": add("4f", "VEC4", 5126, weights, 34962)}, "indices": add("H", "SCALAR", 5123, idx, 34963), "material": 0}
	ibm = add("16f", "MAT4", 5126, [(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, *[-c * scale for c in BONES[b][1]], 1) for b in names])
	anims = []
	for clip, length in {"Idle_Look": 4.0, "Walk": 1.0, "Run": 0.7, "Crouch": 1.0, "Sit": 1.0, "Ride_Scooter": 1.0, own_clip: 2.0}.items():
		keys = 17
		at = [k / (keys - 1) for k in range(keys)]
		time = add("f", "SCALAR", 5126, [(f32(u * length),) for u in at], None, True)
		poses = [story_pose(clip, u) for u in at]
		a = {"name": clip, "samplers": [], "channels": []}
		def track(bone, path, out):
			a["samplers"].append({"input": time, "output": out, "interpolation": "LINEAR"})
			a["channels"].append({"sampler": len(a["samplers"]) - 1, "target": {"node": names.index(bone), "path": path}})
		for b in poses[0][0]:
			rows = []
			for turn, _ in poses:
				x = turn[b] + 0.004  # never exactly at rest: the importer drops such tracks, and the last pose would stay
				q = (math.sin(x / 2), 0.0, 0.0, math.cos(x / 2))
				if b.startswith("upperarm"):
					z = -1.4 if b.endswith("l") else 1.4  # the arms hang
					q = qmul(q, (0.0, 0.0, math.sin(z / 2), math.cos(z / 2)))
				elif b.startswith("lowerarm"):  # bend about the hanging arm's own side axis
					z = 1.4 if b.endswith("l") else -1.4
					q = qmul(qmul((0.0, 0.0, math.sin(z / 2), math.cos(z / 2)), q), (0.0, 0.0, -math.sin(z / 2), math.cos(z / 2)))
				rows.append(q)
			track(b, "rotation", add("4f", "VEC4", 5126, rows))
		lift = BONES["hips"][1][1] - HIP_Y
		track("hips", "translation", add("3f", "VEC3", 5126, [(0, (hip + lift) * scale, 0.001) for _, hip in poses]))
		anims.append(a)
	mesh, top = len(nodes), len(nodes) + 1
	nodes += [{"name": "Body", "mesh": 0, "skin": 0}, {"name": "Armature", "children": [0, mesh]}]
	return glb({"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [top]}], "nodes": nodes,
		"meshes": [{"name": "Body", "primitives": [prim]}], "skins": [{"joints": list(range(len(names))), "skeleton": 0, "inverseBindMatrices": ibm}],
		"materials": [{"name": "StandIn", "pbrMetallicRoughness": {"baseColorFactor": [0.5, 0.5, 0.5, 1]}}],
		"animations": anims, "bufferViews": views, "accessors": accs}, bytes(buf))


def main():
	made = json.load(open(MARK)) if os.path.exists(MARK) else []
	if "--remove" in sys.argv:
		for p in made:
			if os.path.exists(p):
				os.remove(p)
		if made:
			os.remove(MARK)
		print("cloud_art: removed %d stand-ins" % len(made))
		return
	real = [os.path.join(r, f) for top in REAL for r, _, fs in os.walk(top) for f in fs if f.endswith((".glb", ".bin"))]
	if [p for p in real if p.replace(os.sep, "/") not in made]:
		print("cloud_art: real art is here, nothing made")
		return
	def write(p, data):
		if not os.path.exists(p):
			os.makedirs(os.path.dirname(p), exist_ok=True)
			open(p, "wb").write(data)
			made.append(p)
	for r, _, fs in os.walk("assets/characters"):
		for f in fs:
			if f.endswith(".gltf"):
				g = json.load(open(os.path.join(r, f), encoding="utf-8"))
				if not g.get("buffers"):
					continue
				write(os.path.join(r, g["buffers"][0]["uri"]).replace(os.sep, "/"), body_bin(g))
				for im in g.get("images", []):
					if "uri" in im:
						write(os.path.join(r, im["uri"]).replace(os.sep, "/"), png() if im["uri"].endswith(".png") else JPEG)
	for folder, (scale, own_clip) in STORY_KINDS.items():
		for tier in STORY_TIERS:
			write("%s/%s/%s.glb" % (STORY, folder, tier), story_glb(scale, own_clip))
	for p, s in BOXES.items():
		write(p, box_glb(*s))
	json.dump(made, open(MARK, "w"))
	print("cloud_art: %d stand-ins made" % len(made))


main()
