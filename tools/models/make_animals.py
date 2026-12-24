"""Five Rocketbox animals (Microsoft, MIT licence) at their true size, with an idle clip made here.

    python3 tools/models/make_animals.py <folder with the Rocketbox .glb files> <out folder>

The files keep the names the game already loads, so nothing else has to change:
  wildlife_chicken_rigged, wildlife_duck_animated, cow, sheep, pug (now a beagle).
Each has one looping clip, "idle", 8 seconds: head down to eat or drink, up again, a look to each side,
tail, ears and breath. Feet never move, so nothing slides. The beagle also has "walk", half a second of trot,
because the game walks it on a lead (PedDog). Needs the free bpy package.
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

SRC, OUT = sys.argv[1], sys.argv[2]
FPS, LONG = 24, 192
# file, name in the game, real height in metres (top of the head), neck chain, how far the head goes down (degrees over the chain),
# pecks (birds), tail bones, wag, material roughness
ANIMALS = [
    ("Bird_Chicken_Brown_01", "wildlife_chicken_rigged", ["Neck1", "Neck2", "Head"], (62, 34, 8), 4, ["Tail"], 6),
    ("Bird_Duck_Male_01", "wildlife_duck_animated", ["Neck1", "Neck2", "Neck3", "Head"], (30, 26, 22, 6), 1, ["Tail"], 16),
    ("Cow_Brown_01", "cow", ["Neck", "Neck1", "Neck2", "Head"], (40, 30, 14, -34), 0, ["Tail", "Tail1", "Tail2", "Tail3"], 16),
    ("Sheep_White_01", "sheep", ["Neck", "Neck1", "Head"], (52, 34, -40), 0, ["Tail"], 14),
    ("Dog_Beagle_01", "pug", ["Neck1", "Neck2", "Head"], (16, 14, 6), 0, ["Tail", "Tail1", "Tail2"], 26),
]


def ease(t, a, b):
    t = min(1.0, max(0.0, (t - a) / (b - a)))
    return t * t * (3 - 2 * t)


STRIDE = 12  # frames of one trot, half a second: right for a dog beside someone on foot


def walk(arm, pre, turn, key, idle):
    """The beagle on its lead: a trot, two opposite legs at a time, the body as low as its lowest foot asks."""
    act = bpy.data.actions.new("walk")
    arm.animation_data.action = act
    for b in arm.pose.bones:
        b.rotation_mode = "QUATERNION"
        b.matrix_basis = Matrix()
    mesh = [o for o in bpy.data.objects if o.type == "MESH"]
    root = arm.pose.bones[0]
    up = arm.matrix_world.to_3x3().inverted() @ Vector((0, 0, 1))
    up = root.bone.matrix_local.to_3x3().inverted() @ up
    for f in range(0, STRIDE + 1):
        a = f / STRIDE * math.pi * 2
        root.location = (0, 0, 0)
        for front, side, off in ((1, "L", 0), (0, "R", 0), (1, "R", math.pi), (0, "L", math.pi)):
            swing, lift = math.cos(a + off), max(0.0, -math.sin(a + off))  # the foot is off the ground while it goes forward
            upper, lower, foot = ("UpperArm", "Forearm", "Hand") if front else ("Thigh", "Calf", "Foot")
            reach = -24 if front else -22
            key(f"{side} {upper}", f, turn(pre + f"{side} {upper}", "X", reach * swing + (14 if front else -16) * lift))
            key(f"{side} {lower}", f, turn(pre + f"{side} {lower}", "X", (-46 if front else 44) * lift))
            key(f"{side} {foot}", f, turn(pre + f"{side} {foot}", "X", (-30 if front else -26) * lift))
        key("Neck2", f, turn(pre + "Neck2", "X", 3.0 * math.sin(a * 2)))
        for i, b in enumerate(("Tail", "Tail1", "Tail2")):
            key(b, f, turn(pre + b, "Z", (8 + 7 * i) * math.sin(a - i * 0.7)))
        bpy.context.scene.frame_set(f)
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        low = min((o.evaluated_get(dg).matrix_world @ v.co).z for o in mesh for v in o.evaluated_get(dg).data.vertices)
        root.location = up * -low
        root.keyframe_insert("location", frame=f)
    for action in (idle, act):  # both go into the file under their own names
        track = arm.animation_data.nla_tracks.new()
        track.name = action.name
        track.mute = True
        track.strips.new(action.name, 0, action).name = action.name
    arm.animation_data.action = None
    for b in arm.pose.bones:
        b.matrix_basis = Matrix()
    arm.animation_data.action = idle


def make(file, name, neck, down, pecks, tail, wag):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = FPS
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, file + ".glb"))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for o in [o for o in bpy.data.objects if o.name.startswith("Icosphere")]:
        bpy.data.objects.remove(o)
    pre = arm.data.bones[0].name.split(" ")[0] + " "
    world = arm.matrix_world.to_3x3().normalized()

    def turn(bone, axis, angle):  # a turn about one of the world's axes, as the bone's own pose
        rest = arm.data.bones[bone].matrix_local.to_3x3().normalized()
        r = world.inverted() @ Matrix.Rotation(math.radians(angle), 3, axis) @ world
        return (rest.inverted() @ r @ rest).to_quaternion()
    for m in bpy.data.materials:
        if m.node_tree:
            for n in m.node_tree.nodes:
                if n.type == "BSDF_PRINCIPLED":
                    n.inputs["Roughness"].default_value = 0.85
    act = bpy.data.actions.new("idle")
    arm.animation_data_create()
    arm.animation_data.action = act
    used = set()

    def key(bone, frame, q):
        b = arm.pose.bones.get(pre + bone)
        if b is None:
            return
        b.rotation_mode = "QUATERNION"
        b.rotation_quaternion = q
        b.keyframe_insert("rotation_quaternion", frame=frame)
        used.add(bone)
    ears = [b.name[len(pre):] for b in arm.data.bones if "Ear" in b.name]
    for f in range(0, LONG + 1, 6):
        t = f / LONG
        if name == "pug":  # looks about, sniffs once
            low = ease(t, 0.55, 0.65) * (1 - ease(t, 0.78, 0.88))
        else:
            low = ease(t, 0.06, 0.17) * (1 - ease(t, 0.55, 0.66))
        if pecks:
            low *= 0.82 + 0.18 * abs(math.sin(t * math.pi * 2 * pecks * 2))
        elif low > 0.95:
            low += 0.035 * math.sin(t * math.pi * 2 * 7)
        look = 24 * (ease(t, 0.70, 0.75) * (1 - ease(t, 0.82, 0.87)) - ease(t, 0.86, 0.90) * (1 - ease(t, 0.95, 0.99)))
        if name == "pug":
            look = 30 * (ease(t, 0.05, 0.11) * (1 - ease(t, 0.22, 0.28)) - ease(t, 0.30, 0.36) * (1 - ease(t, 0.46, 0.52)))
        breath = math.sin(t * math.pi * 2 * 3)
        for i, b in enumerate(neck):
            q = turn(pre + b, "X", down[i] * low + breath * 0.6)
            if i >= len(neck) - 2:
                q = turn(pre + b, "Z", look * 0.5) @ q
            key(b, f, q)
        # the front legs hang from the neck in these skeletons, so they are put back where they stood
        bpy.context.view_layer.update()
        for b in arm.pose.bones:
            if "Clavicle" in b.name and b.parent and b.parent.name in [pre + n for n in neck]:
                b.rotation_mode = "QUATERNION"
                b.matrix = b.bone.matrix_local.copy()
                b.keyframe_insert("rotation_quaternion", frame=f)
                b.keyframe_insert("location", frame=f)
        for i, b in enumerate(tail):
            key(b, f, turn(pre + b, "Z", wag * (0.5 + 0.35 * i) * math.sin(t * math.pi * 2 * (8 if name == "pug" else 3) - i * 0.7) * (0.4 + 0.6 * abs(math.sin(t * math.pi * 2)))))
        for i, b in enumerate(ears):
            key(b, f, turn(pre + b, "Y", (7 if i else -7) * max(0.0, math.sin(t * math.pi * 2 * 4 + i * 2.2)) ** 6))
    if name == "pug":
        walk(arm, pre, turn, key, act)
    bpy.context.scene.frame_start, bpy.context.scene.frame_end = 0, LONG
    mesh = [o for o in bpy.data.objects if o.type == "MESH"]
    size = [max(o.dimensions[i] for o in mesh) for i in range(3)]
    out = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_image_format="JPEG", export_jpeg_quality=88, export_animations=True, export_animation_mode="ACTIONS",
                              export_force_sampling=False, export_optimize_animation_size=True)
    low_z = []
    legs = [b for b in arm.pose.bones if "Foot" in b.name or "Hand" in b.name]
    bpy.context.scene.frame_set(0)
    stood = {b.name: b.head.copy() for b in legs}
    for f in range(0, LONG, 3):  # no foot moves
        bpy.context.scene.frame_set(f)
        for b in legs:
            slid = (arm.matrix_world.to_3x3() @ (b.head - stood[b.name])).length
            assert slid < 0.02, (name, b.name, f, slid)
    assert legs, (name, "no feet found")
    for f in (0, 30, 60, 90):  # nothing goes under the ground
        bpy.context.scene.frame_set(f)
        dg = bpy.context.evaluated_depsgraph_get()
        for o in mesh:
            e = o.evaluated_get(dg)
            low_z.append(min((e.matrix_world @ v.co).z for v in e.data.vertices))
    print("ANIMAL %-26s %4d triangles, %.2f m long, %.2f high, lowest point %.3f, %d KB" % (name, sum(len(p.vertices) - 2 for o in mesh for p in o.data.polygons), size[0], size[2], min(low_z), os.path.getsize(out) // 1024))


for a in ANIMALS:
    make(*a)
