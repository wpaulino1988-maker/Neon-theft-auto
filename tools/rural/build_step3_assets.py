"""Simplify the 1M-tri barn scan and extract lightweight Step 3 wooden bridge & rural GLBs.

Source GLBs in assets/buildings/ are never modified.
Outputs go to assets/buildings/step3/ (git-ignored binaries).
"""
from __future__ import annotations

import os
import bpy
from mathutils import Vector

SRC_DIR = r"C:\Dev\Neon-theft-auto\assets\buildings"
OUT_DIR = r"C:\Dev\Neon-theft-auto\assets\buildings\step3"


def world_bbox(objs):
    pts = []
    for o in objs:
        for c in o.bound_box:
            pts.append(o.matrix_world @ Vector(c))
    xs = [p.x for p in pts]
    ys = [p.y for p in pts]
    zs = [p.z for p in pts]
    return Vector((min(xs), min(ys), min(zs))), Vector((max(xs), max(ys), max(zs)))


def count_tris(objs):
    return sum(sum(max(0, len(p.vertices) - 2) for p in o.data.polygons) for o in objs)


def _export_group(objs, out_name: str, target_max_horiz: float = 0.0) -> dict:
    bmin, bmax = world_bbox(objs)
    size = bmax - bmin
    center = (bmin + bmax) * 0.5
    scale = 1.0
    if target_max_horiz > 0.0:
        cur_horiz = max(size.x, size.y, 1e-5)
        scale = target_max_horiz / cur_horiz

    # Create a clean parent Empty at origin so multi-mesh pieces keep exact relative transforms
    root = bpy.data.objects.new(os.path.splitext(out_name)[0], None)
    bpy.context.collection.objects.link(root)
    bpy.ops.object.select_all(action="DESELECT")

    for o in objs:
        # Reparent preserving world transform
        mat_w = o.matrix_world.copy()
        o.parent = root
        o.matrix_world = mat_w
        o.location.x -= center.x
        o.location.y -= center.y
        o.location.z -= bmin.z
        o.select_set(True)

    root.scale = (scale, scale, scale)
    root.select_set(True)
    bpy.context.view_layer.objects.active = root
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    out_path = os.path.join(OUT_DIR, out_name)
    bpy.ops.export_scene.gltf(filepath=out_path, use_selection=True, export_format="GLB")
    mb = os.path.getsize(out_path) / (1024 * 1024)
    tris = count_tris(objs)
    scaled_size = [round(v * scale, 2) for v in size]
    print(f"EXPORT {out_name:28s}: {tris:6,d} tris, {len(objs)} meshes, size={scaled_size}, {mb:.2f} MB", flush=True)
    return {"name": out_name, "tris": tris, "size": scaled_size, "mb": round(mb, 2)}


def build_decimated_barn():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    src = os.path.join(SRC_DIR, "building_cars_barn.glb")
    bpy.ops.import_scene.gltf(filepath=src)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    before = count_tris(meshes)

    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    barn = bpy.context.view_layer.objects.active
    barn.name = "BarnRestoration"

    target_tris = 14000
    ratio = max(0.005, min(0.25, target_tris / max(before, 1)))
    mod = barn.modifiers.new(name="Decimate", type="DECIMATE")
    mod.ratio = ratio
    bpy.ops.object.modifier_apply(modifier=mod.name)

    after = count_tris([barn])
    bmin, bmax = world_bbox([barn])
    center = (bmin + bmax) * 0.5
    barn.location.x -= center.x
    barn.location.y -= center.y
    barn.location.z -= bmin.z
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # IMPORTANT: Do NOT call img.scale() in Blender 5.3 — it corrupts embedded JPEG buffers on glTF export.
    # Re-pack images cleanly or export PNG textures intact.
    for img in bpy.data.images:
        if img.file_format in ("JPEG", "JPG") and img.packed_file is None:
            continue
        print(f"  barn img: {img.name} size={tuple(img.size)} fmt={img.file_format} packed={img.packed_file is not None}", flush=True)

    out_path = os.path.join(OUT_DIR, "barn_restoration.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        use_selection=True,
        export_format="GLB",
        export_image_format="AUTO",
    )
    mb = os.path.getsize(out_path) / (1024 * 1024)
    print(f"BARN: {before:,} -> {after:,} tris (ratio={ratio:.4f}), {mb:.2f} MB -> {out_path}", flush=True)


def extract_bridge_section():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    src = os.path.join(SRC_DIR, "building_wooden_bridge_pack.glb")
    bpy.ops.import_scene.gltf(filepath=src)
    # Grab the clean 492-tri full-rail span and scale so deck is ~3.6 m wide (vehicle/foot trail width)
    target = bpy.data.objects.get("Wooden_bridge-material")
    if target is None:
        print("BRIDGE: Wooden_bridge-material not found", flush=True)
        return
    bmin, bmax = world_bbox([target])
    size = bmax - bmin
    # In Blender Z-up: X=1.26 (span), Y=2.35 (width), Z=4.41 (posts+arch)
    print(f"BRIDGE raw size: {[round(v,3) for v in size]}", flush=True)
    _export_group([target], "wooden_bridge_section.glb", target_max_horiz=0.0)


def extract_rural_kit_parts():
    specs = [
        ("Rural_Diner_2_", "rural_diner_2.glb", 12.5),
        ("Rural_QuonsetHut_1_", "rural_quonset_hut.glb", 14.0),
        ("Rural_StoreSmall_1_", "rural_store_small_1.glb", 9.0),
        ("Rural_StoreSmall_2_", "rural_store_small_2.glb", 8.5),
        ("Rural_WoodenBuilding_1_", "rural_wooden_cabin_1.glb", 9.5),
        ("Rural_WoodenBuilding_2_", "rural_wooden_shed_2.glb", 6.5),
    ]
    for prefix, out_name, target_w in specs:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        src = os.path.join(SRC_DIR, "building_rural_set.glb")
        bpy.ops.import_scene.gltf(filepath=src)
        matched = [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith(prefix)]
        if not matched:
            print(f"SKIP {prefix}: no meshes found", flush=True)
            continue
        _export_group(matched, out_name, target_max_horiz=target_w)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    build_decimated_barn()
    extract_bridge_section()
    extract_rural_kit_parts()
    print("DONE.", flush=True)


if __name__ == "__main__":
    main()
