# Rig and animate the static immersion birds and the bee (Blender 5.x, headless).
#   blender -b --factory-startup -P tools/blender/rig_birds.py -- <in_dir> <out_dir> [species,...]
# <in_dir> holds the static installed GLBs (backup: Desktop/Raw Game 3D models/OG Models/
# Immersion-20261220/installed-static-20261220). Each output GLB gets an Armature, smooth
# position-based skin weights (flat-shaded meshes stay closed) and these clips:
#   bee: Hover | bird: Fly, Glide | pigeon: Fly, Glide | gull: Idle, Peck, Fly
#   pelican: Idle, Fly | owl: Idle, Fly
# Every model is turned to face Blender -Y, which is Godot +Z (model front).
import bpy, sys, math
from mathutils import Vector, Matrix, Quaternion

FPS = 30


def smooth(e0, e1, x):
	t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
	return t * t * (3.0 - 2.0 * t)


def load(path):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=path)
	sc = bpy.context.scene
	sc.render.fps = FPS
	meshes = [o for o in sc.objects if o.type == 'MESH']
	# Bake the pack's normalising root scale into the meshes, then drop the empties.
	for o in meshes:
		mw = o.matrix_world.copy()
		o.parent = None
		o.matrix_world = mw
	for o in [o for o in sc.objects if o.type == 'EMPTY']:
		bpy.data.objects.remove(o)
	bpy.ops.object.select_all(action='DESELECT')
	for o in meshes:
		o.select_set(True)
	bpy.context.view_layer.objects.active = meshes[0]
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	return meshes


def turn(meshes, rot: Matrix):
	for o in meshes:
		o.data.transform(rot.to_4x4())
		o.data.update()


def ground(meshes, lift=0.0):
	zmin = min((o.matrix_world @ v.co).z for o in meshes for v in o.data.vertices)
	for o in meshes:
		o.data.transform(Matrix.Translation((0, 0, lift - zmin)))


def bounds(meshes):
	ps = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
	return Vector([min(p[i] for p in ps) for i in range(3)]), Vector([max(p[i] for p in ps) for i in range(3)])


def make_armature(name, bones):
	"""bones: list of (name, head, tail, parent_name)."""
	arm = bpy.data.armatures.new(name)
	ob = bpy.data.objects.new(name, arm)
	bpy.context.scene.collection.objects.link(ob)
	bpy.context.view_layer.objects.active = ob
	bpy.ops.object.mode_set(mode='EDIT')
	for bn, h, t, par in bones:
		eb = arm.edit_bones.new(bn)
		eb.head = Vector(h)
		eb.tail = Vector(t)
		eb.roll = 0.0
		if par:
			eb.parent = arm.edit_bones[par]
	bpy.ops.object.mode_set(mode='OBJECT')
	return ob


def skin(meshes, arm_ob, weigh):
	"""weigh(co) -> {bone: weight}; whatever is left goes to 'body'."""
	names = [b.name for b in arm_ob.data.bones]
	for o in meshes:
		for n in names:
			if n not in o.vertex_groups:
				o.vertex_groups.new(name=n)
		for v in o.data.vertices:
			co = o.matrix_world @ v.co
			ws = {k: w for k, w in weigh(co, o).items() if w > 1e-4}
			total = sum(ws.values())
			if total > 1.0:
				ws = {k: w / total for k, w in ws.items()}
				total = 1.0
			if total < 1.0:
				ws["body"] = ws.get("body", 0.0) + 1.0 - total
			for k, w in ws.items():
				o.vertex_groups[k].add([v.index], w, 'REPLACE')
		o.parent = arm_ob
		mod = o.modifiers.new("Armature", 'ARMATURE')
		mod.object = arm_ob


def local_q(pb, axis, angle):
	"""Rotation about a world-space axis, expressed in the pose bone's local frame."""
	rest = pb.bone.matrix_local.to_3x3()
	r = Matrix.Rotation(angle, 3, Vector(axis))
	return (rest.inverted() @ r @ rest).to_quaternion()


def key(arm_ob, action_name, frames, length):
	"""frames: {frame: {bone: (rot: [(axis, angle)...], loc: Vector|None, scale: Vector|None)}}"""
	act = bpy.data.actions.new(action_name)
	act.use_fake_user = True
	ad = arm_ob.animation_data or arm_ob.animation_data_create()
	ad.action = act
	for pb in arm_ob.pose.bones:
		pb.rotation_mode = 'QUATERNION'
	for f in sorted(frames):
		for pb in arm_ob.pose.bones:
			pb.rotation_quaternion = Quaternion()
			pb.location = Vector()
			pb.scale = Vector((1, 1, 1))
		for bn, spec in frames[f].items():
			pb = arm_ob.pose.bones[bn]
			q = Quaternion()
			for axis, ang in spec.get("rot", []):
				q = local_q(pb, axis, ang) @ q
			pb.rotation_quaternion = q
			if "loc" in spec:
				rest = pb.bone.matrix_local.to_3x3()
				pb.location = rest.inverted() @ Vector(spec["loc"])
			if "scale" in spec:
				pb.scale = Vector(spec["scale"])
		for pb in arm_ob.pose.bones:
			pb.keyframe_insert("rotation_quaternion", frame=f)
			pb.keyframe_insert("location", frame=f)
			pb.keyframe_insert("scale", frame=f)
	act.frame_range = (min(frames), length)
	track = ad.nla_tracks.new()
	track.name = action_name
	track.strips.new(action_name, int(min(frames)), act)
	ad.action = None
	return act


def cycle(n, length, fn):
	"""n evenly spaced keys over a looping clip; fn(phase 0..1) -> bone spec. Last key == first."""
	out = {}
	for i in range(n + 1):
		ph = (i % n) / n
		out[1 + round(i * (length - 1) / n)] = fn(ph)
	return out


def export(out_path):
	bpy.ops.object.select_all(action='SELECT')
	bpy.ops.export_scene.gltf(filepath=out_path, export_format='GLB', export_animation_mode='NLA_TRACKS',
		export_skins=True, export_yup=True, export_apply=False, export_force_sampling=True,
		export_frame_step=1)


S = math.sin
X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)


def flap_spec(ph, amp, lift, tip_lag=0.18, tip_amp=0.7, sides=("L", "R"), suffix=""):
	"""Spread-wing flap. Wing bones point along +X (L) / -X (R); flapping rotates about world Y."""
	a = lift + amp * S(ph * math.tau)
	t = tip_amp * amp * S((ph - tip_lag) * math.tau)
	spec = {}
	for side in sides:
		sgn = 1.0 if side == "L" else -1.0
		spec["wing_in_%s%s" % (side, suffix)] = {"rot": [(Y, -sgn * a)]}
		spec["wing_out_%s%s" % (side, suffix)] = {"rot": [(Y, -sgn * t)]}
	return spec


# ---------------------------------------------------------------- bee
def bee(meshes):
	turn(meshes, Matrix.Rotation(-math.pi / 2, 3, 'Z'))  # head +X -> -Y
	ground(meshes)
	wings = [o for o in meshes if any(m and m.name.startswith("mat24") for m in o.data.materials)]
	mn, mx = bounds([o for o in meshes if o not in wings])
	c = (mn + mx) / 2
	hinge = {}
	for w in wings:
		wm, wx = bounds([w])
		side = "L" if (wm.x + wx.x) / 2 > c.x else "R"
		# hinge: the wing's corner nearest the body centre line
		root_x = wm.x if side == "L" else wx.x
		hinge[side] = (w, Vector((root_x, (wm.y + wx.y) / 2, (wm.z + wx.z) / 2)), wx.x - wm.x)
	bones = [("body", (c.x, mx.y, c.z), (c.x, mn.y, c.z), None)]
	for side, (w, h, span) in hinge.items():
		sgn = 1 if side == "L" else -1
		bones.append(("wing_%s" % side, tuple(h), tuple(h + Vector((sgn * span, 0, 0))), "body"))
	arm = make_armature("Armature", bones)
	skin(meshes, arm, lambda co, o: ({"wing_L": 1.0} if o is hinge["L"][0] else {"wing_R": 1.0} if o is hinge["R"][0] else {}))
	# 15 part meshes -> one skinned mesh with 3 surfaces (fewer draw calls).
	bpy.ops.object.select_all(action='DESELECT')
	for o in meshes:
		o.select_set(True)
	bpy.context.view_layer.objects.active = [o for o in meshes if o not in wings][0]
	bpy.ops.object.join()

	def hover(ph):
		a = math.radians(55) * S(ph * math.tau)
		return {"wing_L": {"rot": [(Y, -a), (Z, math.radians(10) * S(ph * math.tau + 1.0))]},
				"wing_R": {"rot": [(Y, a), (Z, -math.radians(10) * S(ph * math.tau + 1.0))]},
				"body": {"loc": (0, 0, 0.002 * S(ph * math.tau * 0.25))}}
	# 4-key wing beat repeated: one 0.4 s clip holds 4 beats and one slow body bob.
	frames = {}
	length = 13
	for i in range(13):
		ph = (i % 3) / 3.0
		spec = hover(ph)
		spec["body"] = {"loc": (0, 0, 0.003 * S(i / 12 * math.tau)), "rot": [(Y, math.radians(4) * S(i / 12 * math.tau))]}
		frames[1 + i] = spec
	key(arm, "Hover", frames, length)


# ---------------------------------------------------------------- songbird (spread-wing flight pose)
def bird(meshes):
	# Modelled standing on its side: wings along Z, back along -Y. Level it, head +X -> -Y.
	turn(meshes, Matrix.Rotation(math.pi / 2, 3, 'X'))
	turn(meshes, Matrix.Rotation(-math.pi / 2, 3, 'Z'))
	mn, mx = bounds(meshes)
	for o in meshes:
		o.data.transform(Matrix.Translation(-(mn + mx) / 2))
	ground(meshes)
	mn, mx = bounds(meshes)
	c = (mn + mx) / 2
	half = (mx.x - mn.x) / 2
	sh = 0.12 * half   # shoulder offset from centre line
	el = 0.55 * half   # wrist
	bones = [("body", (c.x, c.y - 0.2 * (mx.y - mn.y), c.z), (c.x, c.y + 0.25 * (mx.y - mn.y), c.z), None),
			 ("tail", (c.x, c.y + 0.25 * (mx.y - mn.y), c.z), (c.x, mx.y, c.z), "body")]
	for side, sgn in (("L", 1), ("R", -1)):
		bones += [("wing_in_%s" % side, (c.x + sgn * sh, c.y, c.z), (c.x + sgn * el, c.y, c.z), "body"),
				  ("wing_out_%s" % side, (c.x + sgn * el, c.y, c.z), (c.x + sgn * half, c.y, c.z), "wing_in_%s" % side)]
	arm = make_armature("Armature", bones)
	ty = c.y + 0.25 * (mx.y - mn.y)

	def weigh(co, o):
		d = abs(co.x - c.x)
		side = "L" if co.x > c.x else "R"
		w_in = smooth(sh * 0.6, sh * 2.2, d)
		w_out = smooth(el * 0.85, el * 1.15, d)
		w = {"wing_in_%s" % side: w_in * (1 - w_out), "wing_out_%s" % side: w_out}
		w["tail"] = (1 - w_in) * smooth(ty - 0.05 * half, ty + 0.15 * half, co.y)
		return w
	skin(meshes, arm, weigh)
	# The model's wings are already spread: lift = 0 keeps the rest pose as the mid-beat.
	key(arm, "Fly", cycle(8, 11, lambda ph: dict(flap_spec(ph, math.radians(42), 0.0),
			body={"loc": (0, 0, -0.006 * S(ph * math.tau))}, tail={"rot": [(X, math.radians(6) * S(ph * math.tau + 0.5))]})), 11)
	key(arm, "Glide", cycle(4, 61, lambda ph: dict(flap_spec(ph, math.radians(4), math.radians(-4)),
			body={"rot": [(Y, math.radians(5) * S(ph * math.tau))]})), 61)


# ---------------------------------------------------------------- pigeon flock (3 birds, wings raised)
def merge_flat_materials(o, name, roughness):
	"""Untextured multi-material mesh -> one material fed by vertex colours (one draw call)."""
	me = o.data
	cols = []
	for m in me.materials:
		b = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
		cols.append(tuple(b.inputs["Base Color"].default_value) if b else (0.5, 0.5, 0.5, 1.0))
	attr = me.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER')
	for p in me.polygons:
		c = cols[p.material_index]
		for li in p.loop_indices:
			attr.data[li].color = c
		p.material_index = 0
	mat = bpy.data.materials.new(name)
	mat.use_nodes = True
	b = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
	vc = mat.node_tree.nodes.new("ShaderNodeVertexColor")
	vc.layer_name = "Col"
	mat.node_tree.links.new(vc.outputs["Color"], b.inputs["Base Color"])
	b.inputs["Roughness"].default_value = roughness
	me.materials.clear()
	me.materials.append(mat)


def pigeon(meshes):
	merge_flat_materials(meshes[0], "pigeon", 0.82)
	turn(meshes, Matrix.Rotation(math.pi / 2, 3, 'Z'))  # heads -X -> -Y; birds now line up along Y
	ground(meshes)
	mn, mx = bounds(meshes)
	cx = (mn.x + mx.x) / 2
	length = (mx.y - mn.y) / 3.0
	centres = [mn.y + length * (i + 0.5) for i in range(3)]
	half = (mx.x - mn.x) / 2
	zc = mn.z + 0.35 * (mx.z - mn.z)
	sh, el = 0.10 * half, 0.5 * half
	bones = [("body", (cx, mn.y, zc), (cx, mx.y, zc), None)]
	for i, yc in enumerate(centres):
		bones.append(("b%d" % i, (cx, yc - 0.3 * length, zc), (cx, yc + 0.1 * length, zc), "body"))
		for side, sgn in (("L", 1), ("R", -1)):
			bones += [("wing_in_%s%d" % (side, i), (cx + sgn * sh, yc - 0.05 * length, zc), (cx + sgn * el, yc - 0.05 * length, zc), "b%d" % i),
					  ("wing_out_%s%d" % (side, i), (cx + sgn * el, yc - 0.05 * length, zc), (cx + sgn * half, yc - 0.05 * length, zc), "wing_in_%s%d" % (side, i))]
	arm = make_armature("Armature", bones)

	def weigh(co, o):
		i = min(range(3), key=lambda k: abs(co.y - centres[k]))
		d = abs(co.x - cx)
		side = "L" if co.x > cx else "R"
		w_in = smooth(sh * 0.5, sh * 2.0, d)
		w_out = smooth(el * 0.8, el * 1.2, d)
		return {"b%d" % i: 1.0 - w_in, "wing_in_%s%d" % (side, i): w_in * (1 - w_out), "wing_out_%s%d" % (side, i): w_out}
	skin(meshes, arm, weigh)

	def fly(ph, amp, lift, bob):
		spec = {}
		for i in range(3):
			p = ph + i * 0.27
			spec.update(flap_spec(p, amp, lift, suffix=str(i)))
			spec["b%d" % i] = {"loc": (0, 0, bob * S(p * math.tau + 1.6))}
		return spec
	# Rest pose has wings raised; centre the beat below it.
	key(arm, "Fly", cycle(8, 9, lambda ph: fly(ph, math.radians(40), math.radians(-25), 0.03 * length)), 9)
	key(arm, "Glide", cycle(4, 61, lambda ph: fly(ph, math.radians(3), math.radians(-38), 0.01 * length)), 61)


# ---------------------------------------------------------------- perched birds with folded wings
# Points are fractions of the bounding box: x of half-width, y from front (-Y, 0) to back (1),
# z from feet (0) to top (1). The folded wing lies on the body side from shoulder to tip; for
# flight it swings out (about Z), stretches along its length and flaps (about Y).
FOLDED = {
	"gull": dict(head=(0.0, 0.17, 0.83), head_r=0.17, neck=(0.0, 0.28, 0.62), beak_y=0.12, beak_z=0.70,
				shoulder=(0.45, 0.36, 0.68), tip=(0.45, 0.95, 0.52), wing_x=(0.25, 0.70), wing_z=(0.38, 0.50),
				tail_y=0.78, stretch=2.4, clips=("Idle", "Peck", "Fly")),
	"pelican": dict(head=(0.0, 0.30, 0.86), head_r=0.13, neck=(0.0, 0.40, 0.55), beak_y=0.30, beak_z=0.45,
				shoulder=(0.45, 0.42, 0.52), tip=(0.45, 0.97, 0.32), wing_x=(0.30, 0.75), wing_z=(0.22, 0.34),
				tail_y=0.85, stretch=2.6, clips=("Idle", "Fly")),
	"owl": dict(head=(0.0, 0.45, 0.80), head_r=0.22, neck=(0.0, 0.50, 0.64), beak_y=0.0, beak_z=2.0,
				shoulder=(0.70, 0.50, 0.64), tip=(0.62, 0.80, 0.18), wing_x=(0.50, 0.85), wing_z=(0.12, 0.22),
				tail_y=0.80, stretch=2.2, clips=("Idle", "Fly")),
}


def folded(meshes, cfg):
	ground(meshes)
	mn, mx = bounds(meshes)
	cx = (mn.x + mx.x) / 2
	hw = (mx.x - mn.x) / 2
	L = mx.y - mn.y
	H = mx.z - mn.z

	def P(f, sgn=1.0):
		return Vector((cx + sgn * f[0] * hw, mn.y + f[1] * L, mn.z + f[2] * H))
	head, neck = P(cfg["head"]), P(cfg["neck"])
	hr = cfg["head_r"] * max(L, H)
	tail_y = mn.y + cfg["tail_y"] * L
	body_c = Vector((cx, mn.y + 0.55 * L, mn.z + 0.45 * H))
	bones = [("body", tuple(body_c), tuple(body_c + Vector((0, 0, 0.3 * H))), None),
			 ("neck", tuple(neck), tuple(head), "body"),
			 ("tail", (cx, tail_y, mn.z + cfg["tip"][2] * H), (cx, mx.y, mn.z + cfg["tip"][2] * H), "body")]
	for side, sgn in (("L", 1.0), ("R", -1.0)):
		bones.append(("wing_%s" % side, tuple(P(cfg["shoulder"], sgn)), tuple(P(cfg["tip"], sgn)), "body"))
	arm = make_armature("Armature", bones)
	sh, tp = P(cfg["shoulder"]), P(cfg["tip"])
	wx0, wx1 = cfg["wing_x"]
	wz0, wz1 = cfg["wing_z"]

	def weigh(co, o):
		ax = abs(co.x - cx) / hw
		side = "L" if co.x > cx else "R"
		t = (co.y - sh.y) / (tp.y - sh.y)
		zf = (co.z - mn.z) / H
		w_wing = smooth(wx0, wx1, ax) * smooth(wz0, wz1, zf) * smooth(-0.15, 0.2, t)
		d = (co - head).length
		w_head = max(1.0 - smooth(hr * 0.75, hr * 1.35, d),
					 smooth(mn.y + (cfg["beak_y"] + 0.05) * L, mn.y + (cfg["beak_y"] - 0.02) * L, co.y) * smooth(cfg["beak_z"] - 0.05, cfg["beak_z"] + 0.03, zf))
		w_tail = smooth(tail_y - 0.05 * L, tail_y + 0.08 * L, co.y) * (1.0 - w_wing)
		w_head *= (1.0 - w_wing)
		return {"wing_%s" % side: w_wing, "neck": w_head, "tail": w_tail * (1.0 - w_head)}
	skin(meshes, arm, weigh)
	R = math.radians

	def idle(i, n):
		ph = i / n
		look = R(38) * smooth(0.10, 0.22, ph) * (1 - smooth(0.36, 0.48, ph)) - R(32) * smooth(0.58, 0.70, ph) * (1 - smooth(0.84, 0.96, ph))
		breath = 1.0 + 0.018 * S(ph * math.tau * 3)
		return {"neck": {"rot": [(Z, look), (X, R(6) * S(ph * math.tau * 2))]},
				"body": {"scale": (breath, 1.0, breath)},
				"tail": {"rot": [(Z, R(10) * S(ph * math.tau * 4) * smooth(0.45, 0.5, ph) * (1 - smooth(0.55, 0.6, ph)))]}}
	key(arm, "Idle", {1 + i * 4: idle(i, 30) for i in range(31)}, 121)
	if "Peck" in cfg["clips"]:
		def peck(ph):
			down = smooth(0.0, 0.25, ph) * (1 - smooth(0.75, 1.0, ph))
			jab = 0.25 * S(ph * math.tau * 3) * down
			return {"neck": {"rot": [(X, R(55) * (down + jab))]}, "body": {"rot": [(X, R(12) * down)]}}
		key(arm, "Peck", {1 + i * 3: peck(i / 12) for i in range(13)}, 37)
	stretch = cfg["stretch"]

	def fly(ph):
		a = R(38) * S(ph * math.tau)
		spec = {"body": {"rot": [(X, R(4) * S(ph * math.tau + 1.2))], "loc": (0, 0, 0.02 * H * S(ph * math.tau + 1.6))},
				"neck": {"rot": [(X, R(8))]}, "tail": {"rot": [(X, -R(8))]}}
		for side, sgn in (("L", 1.0), ("R", -1.0)):
			# Swing the folded wing out to the side, then beat it about the body axis.
			spec["wing_%s" % side] = {"rot": [(Z, -sgn * R(82)), (Y, -sgn * a)], "scale": (1.0, stretch, 1.0)}
		return spec
	key(arm, "Fly", cycle(8, 17, fly), 17)


SPECIES = {"bee": bee, "bird": bird, "pigeon": pigeon}
for _sp, _cfg in FOLDED.items():
	SPECIES[_sp] = (lambda c: (lambda ms: folded(ms, c)))(_cfg)

if __name__ == "__main__":
	argv = sys.argv[sys.argv.index("--") + 1:]
	in_dir, out_dir = argv[0], argv[1]
	only = argv[2].split(",") if len(argv) > 2 else list(SPECIES)
	for sp in only:
		ms = load("%s/%s.glb" % (in_dir, sp))
		SPECIES[sp](ms)
		export("%s/%s.glb" % (out_dir, sp))
		print("RIGGED", sp, [a.name for a in bpy.data.actions])
