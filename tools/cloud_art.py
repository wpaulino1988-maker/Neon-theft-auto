#!/usr/bin/env python3
"""Stand-in art for a clone without the real files, so the tests build whole people and buildings.

Why: art isn't in Git. Without it `Human.build_model` and three buildings stop halfway with a script
error, so every test that boots the city tested half a city and still said PASS.

Makes: people (from the skeletons that are in Git, with a simple body) and the few models whose loading
is not guarded, as plain boxes. It never touches a file that exists, and does nothing when real art is
there (Will's PC). The stand-ins are ignored by Git like all art. Tests of the art itself still say
"no art" and skip, because they look for other files.

Usage: python3 tools/cloud_art.py [--remove]   (from the repo root, before the first --import)
"""
import base64, json, os, random, struct, sys, zlib

MARK = ".cloud_art.json"  # what this script made, so --remove takes away only that
BOXES = {  # path: size in metres
	"assets/props_world/coastal_bush.glb": (1.4, 1.1, 1.4),
	"assets/props_world/palm_tree_tall.glb": (4.0, 9.0, 4.0),
	"assets/immersion/vending.glb": (1.0, 1.9, 0.9),
}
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
		"buffers": [{"byteLength": len(vb) + len(ib)}],
		"bufferViews": [{"buffer": 0, "byteLength": len(vb), "byteStride": 32, "target": 34962}, {"buffer": 0, "byteOffset": len(vb), "byteLength": len(ib), "target": 34963}],
		"accessors": [{"bufferView": 0, "componentType": 5126, "count": len(v), "type": "VEC3", "min": [-w / 2, 0, -d / 2], "max": [w / 2, h, d / 2]},
			{"bufferView": 0, "byteOffset": 12, "componentType": 5126, "count": len(v), "type": "VEC3"},
			{"bufferView": 0, "byteOffset": 24, "componentType": 5126, "count": len(v), "type": "VEC2"},
			{"bufferView": 1, "componentType": 5123, "count": len(idx), "type": "SCALAR"}]}
	js = json.dumps(j).encode(); js += b" " * (-len(js) % 4); bb = vb + ib; bb += b"\0" * (-len(bb) % 4)
	return struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(bb)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(bb), 0x004E4942) + bb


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
	for p, s in BOXES.items():
		write(p, box_glb(*s))
	json.dump(made, open(MARK, "w"))
	print("cloud_art: %d stand-ins made" % len(made))


main()
