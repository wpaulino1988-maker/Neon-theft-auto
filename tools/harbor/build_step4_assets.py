"""Extract modular industrial pipes and cargo props from source kits into assets/props_world/step4/.

Source GLBs in assets/props_env/ are never modified.
Forklifts are NOT extracted (vehicle work remains on HOLD).
"""
from __future__ import annotations

import os
import bpy
from mathutils import Vector

SRC_DIR = r"C:\Dev\Neon-theft-auto\assets\props_env"
OUT_DIR = r"C:\Dev\Neon-theft-auto\assets\props_world\step4"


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


def export_part(src_glb: str, prefix: str, out_name: str) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC_DIR, src_glb))
    matched = [
        o for o in bpy.data.objects
        if o.type == "MESH" and (o.name == prefix or o.name.startswith(prefix))
    ]
    if not matched:
        print(f"SKIP {out_name}: no match for {prefix}", flush=True)
        return

    # Guard: exact match preferred when prefix could match multiple numbered pieces
    exact = [o for o in matched if o.name == prefix]
    if exact:
        matched = exact

    bmin, bmax = world_bbox(matched)
    size = bmax - bmin
    center = (bmin + bmax) * 0.5

    root = bpy.data.objects.new(os.path.splitext(out_name)[0], None)
    bpy.context.collection.objects.link(root)
    bpy.ops.object.select_all(action="DESELECT")

    for o in matched:
        mw = o.matrix_world.copy()
        o.parent = root
        o.matrix_world = mw
        o.location.x -= center.x
        o.location.y -= center.y
        o.location.z -= bmin.z
        o.select_set(True)

    root.select_set(True)
    bpy.context.view_layer.objects.active = root

    out_path = os.path.join(OUT_DIR, out_name)
    bpy.ops.export_scene.gltf(filepath=out_path, use_selection=True, export_format="GLB")
    mb = os.path.getsize(out_path) / (1024 * 1024)
    print(f"EXPORT {out_name:24s}: {count_tris(matched):5,d} tris, {len(matched)} mesh(es), size={[round(v,2) for v in size]}, {mb:.2f} MB", flush=True)


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    pipes = [
        ("ind_pipe_medium_01_long_inst_001", "pipe_med_long.glb"),
        ("ind_pipe_medium_01_corner_01_inst_001", "pipe_med_corner.glb"),
        ("ind_pipe_medium_01_valve_01_inst_001", "pipe_med_valve.glb"),
        ("ind_pipe_medium_01_frame_01_inst_001", "pipe_med_frame.glb"),
        ("ind_pipe_large_01_long_01_inst_001", "pipe_large_long.glb"),
        ("ind_pipe_large_01_valve_01_inst_001", "pipe_large_valve.glb"),
    ]
    for pref, out_n in pipes:
        export_part("prop_industrial_modular_pipes.glb", pref, out_n)

    cargo = [
        ("ind_wooden_crates_01_tarp", "cargo_tarp_stack_1.glb"),
        ("ind_wooden_crates_04_tarp", "cargo_tarp_stack_2.glb"),
        ("ind_crate_03_closed", "cargo_crate_closed.glb"),
        ("ind_metal_crate_01", "cargo_metal_crate.glb"),
        ("ind_barrel_01", "cargo_barrel_1.glb"),
        ("ind_barrel_02", "cargo_barrel_2.glb"),
    ]
    for pref, out_n in cargo:
        export_part("prop_cargo_asset_set.glb", pref, out_n)
    print("DONE.", flush=True)


if __name__ == "__main__":
    main()
