"""Bakes free motion files into one small file the game can play on any of its bodies.

Run: python3 bake_body_motions.py <clips.json> <out.json> [clip ...]   (needs Blender's Python package, 5.3)
Every segment of the body is stored as how far it is turned from the street people's rest pose, in the
game's axes (x left, y up, z front), so the same clip fits every skeleton. Hips are in leg lengths.
"""
import bpy, sys, os, json, math, base64
import numpy as np

SEG = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head",
       "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l", "clavicle_r", "upperarm_r", "lowerarm_r", "hand_r",
       "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]
KEY_FPS = 20.0
# Rest pose of the street people (work/models/people/BONES.md): joint places, metres.
REST = {"pelvis": (0, .895, 0), "clavicle_l": (.073, 1.459, -.024), "upperarm_l": (.210, 1.428, -.025), "lowerarm_l": (.416, 1.230, -.019),
        "hand_l": (.588, 1.046, .081), "middle_01_l": (.646, .977, .111), "index_01_l": (.638, .981, .133), "pinky_01_l": (.640, .973, .068),
        "thigh_l": (.088, .895, 0), "calf_l": (.109, .497, .016), "foot_l": (.117, .102, -.015), "ball_l": (.151, .002, .119), "thumb_01_l": (.589, 1.027, .119)}
for k in list(REST):
    if k.endswith("_l"):
        x, y, z = REST[k]; REST[k[:-1] + "r"] = (-x, y, z)
CHILD = {"clavicle": "upperarm", "upperarm": "lowerarm", "lowerarm": "hand", "hand": "middle_01", "thigh": "calf", "calf": "foot", "foot": "ball"}

CMU = {"pelvis": "Hips", "spine_01": "LowerBack", "spine_02": "Spine", "spine_03": "Spine1", "neck_01": "Neck", "head": "Head"}
RB = {"pelvis": "Bip01 Pelvis", "spine_01": "Bip01 Spine", "spine_02": "Bip01 Spine1", "spine_03": "Bip01 Spine2", "neck_01": "Bip01 Neck", "head": "Bip01 Head"}
for s, L, R in (("l", "Left", "L"), ("r", "Right", "R")):
    for a, c, r in (("clavicle", "Shoulder", "Clavicle"), ("upperarm", "Arm", "UpperArm"), ("lowerarm", "ForeArm", "Forearm"), ("hand", "Hand", "Hand"),
                    ("thigh", "UpLeg", "Thigh"), ("calf", "Leg", "Calf"), ("foot", "Foot", "Foot"), ("ball", "ToeBase", "Toe0"), ("middle_01", "HandIndex1", "Finger2"),
                    ("index_01", "", "Finger1"), ("pinky_01", "", "Finger4"), ("thumb_01", "", "Finger0")):
        if c:
            CMU["%s_%s" % (a, s)] = L + c
        RB["%s_%s" % (a, s)] = "Bip01 %s %s" % (R, r)
    CMU["thumb_01_" + s] = R + "Thumb"

G = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], float) # Blender axes to the game's


def rot_between(a, b):
    a = a / np.linalg.norm(a); b = b / np.linalg.norm(b); v = np.cross(a, b); c = float(a @ b)
    if c < -.9999:
        o = np.eye(3)[np.argmin(np.abs(a))]; ax = np.cross(a, o); ax /= np.linalg.norm(ax); return 2 * np.outer(ax, ax) - np.eye(3)
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]]); return np.eye(3) + k + k @ k / (1 + c)


def frame(d, side):
    d = d / np.linalg.norm(d); s = side - d * (side @ d); s /= np.linalg.norm(s); return np.stack([d, s, np.cross(d, s)], 1)


def ortho(m):
    u, _, v = np.linalg.svd(m); return u @ np.diag([1, 1, np.linalg.det(u @ v)]) @ v


def quat(m):
    t = np.trace(m)
    if t > 0:
        s = math.sqrt(t + 1) * 2; q = [(m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s, (m[1, 0] - m[0, 1]) / s, s / 4]
    else:
        i = int(np.argmax(np.diag(m))); j, k = (i + 1) % 3, (i + 2) % 3
        s = math.sqrt(max(m[i, i] - m[j, j] - m[k, k] + 1, 1e-12)) * 2; q = [0, 0, 0, 0]
        q[i] = s / 4; q[j] = (m[j, i] + m[i, j]) / s; q[k] = (m[k, i] + m[i, k]) / s; q[3] = (m[k, j] - m[j, k]) / s
    return np.array(q) / np.linalg.norm(q)


def qmat(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True); ext = path.lower().rsplit(".", 1)[1]
    if ext == "bvh":
        bpy.ops.import_anim.bvh(filepath=path, global_scale=1.0, frame_start=0, use_fps_scale=False, update_scene_fps=False, update_scene_duration=True); return CMU, 120.0
    if ext in ("glb", "gltf"):
        bpy.context.scene.render.fps = 30; bpy.ops.import_scene.gltf(filepath=path); return {b: b for b in list(RB) + ["head"]}, 30.0
    bpy.ops.import_scene.fbx(filepath=path, automatic_bone_orientation=False); return RB, float(bpy.context.scene.render.fps)


def sample(path, action=""):
    """World turn and place of every segment, frame by frame, and at rest."""
    names, fps = load(path)
    arm = max((o for o in bpy.data.objects if o.type == "ARMATURE"), key=lambda o: len(o.data.bones)); sc = bpy.context.scene
    if action:
        act = next(a for a in bpy.data.actions if a.name.startswith(action)); arm.animation_data.action = act
        if hasattr(arm.animation_data, "action_slot") and act.slots:
            arm.animation_data.action_slot = act.slots[0]
    act = arm.animation_data.action; f0, f1 = (int(round(v)) for v in act.frame_range)
    have = {k: v for k, v in names.items() if v in arm.data.bones}
    M = arm.matrix_world.to_3x3().normalized()
    bvh = names is CMU
    def grab():
        r, p = {}, {}
        for k, b in have.items():
            m = arm.matrix_world @ arm.pose.bones[b].matrix; r[k] = np.array(m.to_3x3().normalized()); p[k] = G @ np.array(m.translation)
        return r, p
    if bvh: # the first frame is the T pose everything is measured from
        sc.frame_set(f0); rr, rp = grab(); f0 += 1
    else:
        rr = {k: np.array((M @ arm.data.bones[b].matrix_local.to_3x3()).normalized()) for k, b in have.items()}; rp = {k: G @ np.array(arm.matrix_world @ arm.data.bones[b].head_local) for k, b in have.items()}
    step = fps / KEY_FPS; n = int((f1 - f0) / step) + 1; rot = {k: [] for k in SEG if k in have}; hip = []; pos = {k: [] for k in have}
    for i in range(n):
        f = f0 + i * step; sc.frame_set(int(f), subframe=f - int(f)); r, p = grab()
        for k in rot:
            rot[k].append(G @ r[k] @ rr[k].T @ G.T)
        hip.append((p["thigh_l"] + p["thigh_r"]) / 2)
        for k in pos:
            pos[k].append(p[k])
    return rot, np.array(hip), rp, {k: np.array(v) for k, v in pos.items()}


def aligned(rot, rp):
    """From 'turned from the file's own rest pose' to 'turned from the street people's rest pose'."""
    out = {}
    for k in SEG:
        base, side = (k[:-2], k[-2:]) if k[-2:] in ("_l", "_r") else (k, "")
        if k not in rot:
            out[k] = None; continue
        A = np.eye(3); ch = CHILD.get(base, "") + side
        if side and ch in rp and ch in REST and np.linalg.norm(rp[ch] - rp[k]) > 1e-4:
            ds, dt = rp[ch] - rp[k], np.array(REST[ch]) - np.array(REST[k])
            knuckle = None
            if base in ("lowerarm", "hand"):
                if "index_01" + side in rp and "pinky_01" + side in rp:
                    knuckle = (rp["index_01" + side] - rp["pinky_01" + side], np.array(REST["index_01" + side]) - np.array(REST["pinky_01" + side]))
                elif "thumb_01" + side in rp and np.linalg.norm(rp["thumb_01" + side] - rp["hand" + side]) > 1e-4:
                    knuckle = (np.array([0, 0, 1.0]), np.array(REST["index_01" + side]) - np.array(REST["pinky_01" + side])) # T pose, palms down: thumbs to the front
            A = frame(ds, knuckle[0]) @ frame(dt, knuckle[1]).T if knuckle else rot_between(dt, ds)
        out[k] = [ortho(m @ A) for m in rot[k]]
    for k, p in (("spine_01", "pelvis"), ("spine_02", "spine_01"), ("spine_03", "spine_02"), ("neck_01", "spine_03"), ("head", "neck_01"), ("clavicle_l", "spine_03"), ("clavicle_r", "spine_03")):
        if out[k] is None:
            out[k] = out[p]
    return out


def turn_all(rot, hip, m):
    return {k: [m @ r for r in v] for k, v in rot.items()}, hip @ m.T


def bake(spec, root):
    path = os.path.join(root, spec["file"]); rot, hip, rp, _ = sample(path, spec.get("action", ""))
    rot = aligned(rot, rp); n = len(hip); a = int(spec.get("from", 0) * KEY_FPS); b = min(n - 1, int(round(spec.get("to", 1e9) * KEY_FPS)))
    # Hip height, standing: from the leg's own bones, since some files don't begin on the floor.
    long = lambda p, s: np.linalg.norm(np.subtract(p["thigh" + s], p["calf" + s])) + np.linalg.norm(np.subtract(p["calf" + s], p["foot" + s]))
    leg = (long(rp, "_l") + long(rp, "_r")) / 2 * REST["thigh_l"][1] / long(REST, "_l")
    hip = hip / leg
    q = np.array([[quat(rot[k][i]) for k in SEG] for i in range(a, b + 1)]); h = hip[a:b + 1].copy()
    if spec.get("reverse"):
        q = q[::-1].copy(); h = h[::-1].copy()
    if spec.get("anchor"): # one end is the lying or sitting pose: that body points along +z with its hips on the spot
        e = -1 if spec["anchor"] == "end" else 0; f = qmat(q[e, 0])[:, 1 if spec.get("lying", True) else 2]; ang = math.atan2(f[0], f[2])
    elif spec.get("yaw") == "auto": # turn the clip so the body's length or its front points along +z
        f = np.mean([qmat(x)[:, 1] if spec.get("lying") else qmat(x)[:, 2] for x in q[:, 0]], 0); ang = math.atan2(f[0], f[2])
    else:
        ang = -math.radians(float(spec.get("yaw", 0)))
    if ang:
        c, s = math.cos(-ang), math.sin(-ang); m = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
        q = np.array([[quat(m @ qmat(x)) for x in row] for row in q]); h = h @ m.T
    if spec.get("pitch"): # tips the whole body, for swimmers captured with their legs hanging
        r = math.radians(float(spec["pitch"])); c, s = math.cos(r), math.sin(r); m = np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
        q = np.array([[quat(m @ qmat(x)) for x in row] for row in q])
    if spec.get("raise"): # lying back in a chair: the body above the hips comes up, bit by bit along the spine
        part = {"spine_01": .4, "spine_02": .75, "pelvis": 0, "thigh_l": 0, "calf_l": 0, "foot_l": 0, "thigh_r": 0, "calf_r": 0, "foot_r": 0}
        for j, k in enumerate(SEG):
            r = -math.radians(float(spec["raise"]) * part.get(k, 1)); c, s = math.cos(r), math.sin(r); m = np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
            q[:, j] = np.array([quat(m @ qmat(x)) for x in q[:, j]])
    if spec.get("pong"): # there and back again, for a body that lies almost still
        q = np.concatenate([q, q[-2:0:-1]]); h = np.concatenate([h, h[-2:0:-1]])
    path = None
    if spec.get("path"): # a climb: the way up and forward is kept apart, 0 to 1, so the game can fit it to any ledge
        a = h[0].copy(); b = h[-1].copy(); path = np.stack([(h[:, 2] - a[2]) / (b[2] - a[2]), (h[:, 1] - a[1]) / (b[1] - a[1])], 1); h[:, 1] = .98; h[:, 2] = 0
    if "hip_y" in spec:
        h[:, 1] += float(spec["hip_y"]) - h[:, 1].mean()
    h[:, [0, 2]] -= h[:, [0, 2]].mean(0) if spec.get("loop", True) else h[-1 if spec.get("anchor") == "end" else 0, [0, 2]]
    if spec.get("loop", True) and spec.get("travel", True): # take the steady travel out, keep the sway
        t = np.linspace(0, 1, len(h)); d = h[-1] - h[0]; h[:, 0] -= d[0] * (t - .5); h[:, 2] -= d[2] * (t - .5)
    for j in range(q.shape[1]): # one side of the quaternion sphere, so blending never goes the long way
        for i in range(1, len(q)):
            if q[i, j] @ q[i - 1, j] < 0:
                q[i, j] *= -1
    w = int(spec.get("seam", .3) * KEY_FPS)
    if spec.get("loop", True) and w > 0 and len(q) > 2 * w: # the end melts into the start
        for i in range(w):
            k = (i + 1) / (w + 1); e = len(q) - w + i; k = k * k * (3 - 2 * k); s = np.where((q[e] * q[0]).sum(1, keepdims=True) < 0, -1, 1)
            q[e] = q[e] * (1 - k) + s * q[0] * k; h[e] = h[e] * (1 - k) + h[0] * k
        q /= np.linalg.norm(q, axis=2, keepdims=True)
    return q, h, path


def step(spec, root):
    """A start, a stop or a turn on foot. The way of the hips over the ground and the turn are kept apart, key by key,
    so the game moves the walker by exactly what the feet do. spread: how far the left foot is in front of the right."""
    rot, hip, rp, pos = sample(os.path.join(root, spec["file"])); rot = aligned(rot, rp); leg = rp["thigh_l"][1]
    a = int(spec.get("from", 0) * KEY_FPS); b = min(len(hip) - 1, int(round(spec.get("to", 1e9) * KEY_FPS)))
    q = np.array([[qmat(quat(rot[k][i])) for k in SEG] for i in range(a, b + 1)]); h = hip[a:b + 1] / leg
    feet = (pos["foot_l"][a:b + 1] - pos["foot_r"][a:b + 1]) / leg
    if spec.get("mirror"): # the same move led by the other foot, or to the other side
        m = np.diag([-1.0, 1, 1]); other = [SEG.index(k[:-1] + {"l": "r", "r": "l"}[k[-1]]) if k[-2:] in ("_l", "_r") else i for i, k in enumerate(SEG)]
        q = m @ q[:, other] @ m; h = h * [-1, 1, 1]; feet = -feet * [-1, 1, 1]
    yaw = np.unwrap([math.atan2(x[0, 2], x[2, 2]) for x in q[:, 0]]); yaw -= yaw[0]
    if spec.get("turn"): # the hips sway while they turn: the walker turns evenly to the full angle
        w = 5; pad = np.concatenate([np.full(w, yaw[0]), yaw, np.full(w, yaw[-1])]); yaw = np.convolve(pad, np.ones(2 * w + 1) / (2 * w + 1), "valid")
        yaw = np.maximum.accumulate(yaw * np.sign(spec["turn"])); yaw = (yaw - yaw[0]) / (yaw[-1] - yaw[0]) * math.radians(spec["turn"])
    else:
        yaw = np.zeros(len(yaw))
    way = [[round(float(p[0] - h[0, 0]), 4), round(float(p[2] - h[0, 2]), 4), round(float(y), 4)] for p, y in zip(h, yaw)]; spread = []
    for i, y in enumerate(yaw):
        c, s = math.cos(-y), math.sin(-y); m = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]); q[i] = m @ q[i]; spread.append(round(float((m @ feet[i])[2]), 4))
    h = h * [0, 1, 0]; out = np.array([[quat(x) for x in row] for row in q])
    for j in range(out.shape[1]):
        for i in range(1, len(out)):
            if out[i, j] @ out[i - 1, j] < 0:
                out[i, j] *= -1
    return out, h, way, spread


def gait(spec, root):
    """One full stride of a walk as a loop, its length, and how far the left foot is in front; in leg lengths.
    A file ends a part of a key before the stride begins again: that gap is closed, not melted, so no foot slides."""
    q, h, _ = bake({**spec, "loop": False}, root); _, hip, rp, pos = sample(os.path.join(root, spec["file"])); leg = rp["thigh_l"][1]
    n = len(q); spread = (pos["foot_l"] - pos["foot_r"])[:, 2] / leg; pace = (h[1, 2] - h[0, 2] + h[-1, 2] - h[-2, 2]) / 2
    gap = max(0.0, (spread[0] - spread[-1]) / (spread[1] - spread[0])); stride = h[-1, 2] - h[0, 2] + pace * gap; over = n - 1 + gap
    q = np.concatenate([q, q[:1] * np.where((q[-1] * q[0]).sum(1, keepdims=True) < 0, -1, 1)]); h = np.concatenate([h, h[:1] + [0, 0, stride]]); spread = np.append(spread, spread[0])
    at = np.append(np.arange(n), over); new = np.linspace(0, over, n)
    fit = lambda v: np.stack([np.interp(new, at, v[:, c]) for c in range(v.shape[1])], 1)
    q = fit(q.reshape(n + 1, -1)).reshape(n, -1, 4); q /= np.linalg.norm(q, axis=2, keepdims=True); h = fit(h)
    h[:, 2] -= stride * new / over; h[:, [0, 2]] -= h[:, [0, 2]].mean(0)
    return q, h, float(stride), [round(float(x), 4) for x in np.interp(new, at, spread)]


def main():
    spec = json.load(open(sys.argv[1])); out = sys.argv[2]; only = sys.argv[3:]; root = spec["root"]
    done = json.load(open(out)) if os.path.exists(out) and only else {"segments": SEG, "fps": KEY_FPS, "rest": {k: [round(float(x), 4) for x in v] for k, v in REST.items()}, "clips": {}}
    for name, s in spec["clips"].items():
        if only and name not in only:
            continue
        spread = None; stride = None
        try:
            if s.get("step"):
                q, h, path, spread = step(s, root)
            elif s.get("gait"):
                q, h, stride, spread = gait(s, root); path = None
            else:
                q, h, path = bake(s, root)
                if s.get("mirror"):
                    q = q[:, [SEG.index(k[:-1] + {"l": "r", "r": "l"}[k[-1]]) if k[-2:] in ("_l", "_r") else i for i, k in enumerate(SEG)]] * [1, -1, -1, 1]; h = h * [-1, 1, 1]
        except Exception as e:
            print("FAILED", name, repr(e)); continue
        done["clips"][name] = {"loop": s.get("loop", True), "keys": len(q), "source": s.get("credit", ""),
                               "turns": base64.b64encode(np.round(np.clip(q, -1, 1) * 32767).astype("<i2").tobytes()).decode(),
                               "hips": base64.b64encode(np.round(np.clip(h, -8, 8) * 4095).astype("<i2").tobytes()).decode()}
        if stride is not None:
            done["clips"][name].update({"stride": round(stride, 4), "spread": spread})
        elif spread is not None:
            done["clips"][name].update({"loop": False, "way": path, "spread": spread})
        elif path is not None:
            done["clips"][name]["path"] = [[round(float(x), 3) for x in p] for p in path]
        print("CLIP %-18s %4d keys  hips y %.2f..%.2f" % (name, len(q), h[:, 1].min(), h[:, 1].max()))
    json.dump(done, open(out, "w"), indent=0)
    print("WROTE", out, os.path.getsize(out) // 1024, "KB,", len(done["clips"]), "clips")


if __name__ == "__main__":
    main()
