"""Builds the open umbrella walkers hold in the rain (assets/immersion/umbrella_open.glb).

  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup \
      -P tools/blender/build_umbrella.py -- <out.glb>

Metres, +Y up in the GLB, origin where the hand grips the handle. One mesh, one material,
colours in the vertices, so it is one draw.
"""
import math
import os
import sys

import bpy

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
SIDES, RINGS = 8, 4
RIM_R, RIM_Z, TOP_Z = 0.54, 0.74, 0.95
CLOTH, METAL, GRIP = (0.012, 0.014, 0.022, 1), (0.30, 0.31, 0.33, 1), (0.05, 0.022, 0.010, 1)

verts, faces, cols = [], [], []


def add(vs, fs, col):
    base = len(verts)
    verts.extend(vs)
    faces.extend([tuple(base + i for i in f) for f in fs])
    cols.extend([col] * len(fs))


def tube(path, r, col, n=6):
    """A tube along points in the XZ plane or up the Z axis."""
    vs, fs = [], []
    for k, p in enumerate(path):
        a, b = path[max(k - 1, 0)], path[min(k + 1, len(path) - 1)]
        d = (b[0] - a[0], b[2] - a[2])
        m = math.hypot(*d)
        side = (d[1] / m, -d[0] / m)  # across the path, in the XZ plane
        for i in range(n):
            t = 2 * math.pi * i / n
            vs.append((p[0] + side[0] * r * math.cos(t), p[1] + r * math.sin(t), p[2] + side[1] * r * math.cos(t)))
    for k in range(len(path) - 1):
        for i in range(n):
            j = (i + 1) % n
            fs.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    add(vs, fs, col)


# Canopy: eight panels, taut between the ribs so the rim curves in between them.
vs, fs = [(0, 0, TOP_Z)], []
for ring in range(1, RINGS + 1):
    u = ring / RINGS
    for i in range(SIDES * 2):
        t = math.pi * i / SIDES
        sag = 1.0 if i % 2 == 0 else math.cos(math.pi / SIDES) * (1.0 - 0.035 * u)
        r = RIM_R * math.sin(u * math.pi * 0.5) ** 0.9 * sag
        z = RIM_Z + (TOP_Z - RIM_Z) * math.cos(u * math.pi * 0.5) + (0.0 if i % 2 == 0 else 0.022 * u)
        vs.append((r * math.cos(t), r * math.sin(t), z))
n = SIDES * 2
for i in range(n):
    fs.append((0, 1 + i, 1 + (i + 1) % n))
for ring in range(RINGS - 1):
    a = 1 + ring * n
    for i in range(n):
        fs.append((a + i, a + n + i, a + n + (i + 1) % n, a + (i + 1) % n))
add(vs, fs, CLOTH)
# Stretchers under the canopy, the shaft with its tip, and the hooked handle.
for i in range(SIDES):
    t = 2 * math.pi * i / SIDES
    c, s = math.cos(t), math.sin(t)
    w = 0.004
    a, b = (0.012 * c, 0.012 * s, 0.66), (0.33 * c, 0.33 * s, 0.852)
    add([(a[0] - s * w, a[1] + c * w, a[2]), (a[0] + s * w, a[1] - c * w, a[2]),
         (b[0] + s * w, b[1] - c * w, b[2]), (b[0] - s * w, b[1] + c * w, b[2])], [(0, 1, 2, 3)], METAL)
tube([(0, 0, 0.05), (0, 0, 0.5), (0, 0, TOP_Z + 0.05)], 0.0075, METAL)
hook = [(0.035 - 0.035 * math.cos(a), 0, -0.10 - 0.035 * math.sin(a)) for a in [math.pi * k / 6 for k in range(7)]]
tube([(0, 0, 0.07), (0, 0, 0.0)] + hook + [(0.07, 0, -0.08)], 0.0125, GRIP)

me = bpy.data.meshes.new("umbrella_open")
me.from_pydata(verts, [], faces)
attr = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
for poly, col in zip(me.polygons, cols):
    poly.use_smooth = col != CLOTH
    for li in poly.loop_indices:
        attr.data[li].color = col
mat = bpy.data.materials.new("umbrella")
mat.use_nodes = True
mat.use_backface_culling = False
tree = mat.node_tree
bsdf = next(x for x in tree.nodes if x.type == "BSDF_PRINCIPLED")
bsdf.inputs["Roughness"].default_value = 0.55
vc = tree.nodes.new("ShaderNodeVertexColor")
vc.layer_name = "Color"
tree.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
me.materials.append(mat)
me.validate()
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
ob = bpy.data.objects.new("umbrella_open", me)
bpy.context.scene.collection.objects.link(ob)
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=True,
                          export_vertex_color="MATERIAL")
print("BUILT", OUT, sum(len(f) - 2 for f in faces), "triangles")
