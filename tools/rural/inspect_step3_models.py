"""Headless Blender 5.3 inspector for Step 3 rural building GLBs."""
import json
import os
from pathlib import Path
import bpy

MODELS = [
    "building_rural_set.glb",
    "building_old_house.glb",
    "building_autumn_wooden_house.glb",
    "building_trailer_park.glb",
    "building_cars_barn.glb",
    "building_wooden_bridge_pack.glb",
]
GAME_ROOT = Path(__file__).resolve().parents[2]
BASE = GAME_ROOT / "assets" / "buildings"
OUT = GAME_ROOT.parent / "nta-look" / "Reports" / "Models" / "step3_model_inventory.json"


def world_bbox(obj):
    from mathutils import Vector
    pts = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    xs = [p.x for p in pts]
    ys = [p.y for p in pts]
    zs = [p.z for p in pts]
    return (
        [round(min(xs), 3), round(min(ys), 3), round(min(zs), 3)],
        [round(max(xs), 3), round(max(ys), 3), round(max(zs), 3)],
        [round(max(xs) - min(xs), 3), round(max(ys) - min(ys), 3), round(max(zs) - min(zs), 3)],
    )


def inspect_glb(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    path = os.path.join(BASE, name)
    if not os.path.exists(path):
        return {"file": name, "missing": True}
    bpy.ops.import_scene.gltf(filepath=path)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    total_tris = 0
    rows = []
    # Group by top-level parent or prefix
    prefixes = {}
    for o in meshes:
        tris = sum(max(0, len(p.vertices) - 2) for p in o.data.polygons)
        total_tris += tris
        bmin, bmax, size = world_bbox(o)
        parent = o.parent.name if o.parent else ""
        mats = [m.name for m in o.data.materials if m]
        rows.append({
            "name": o.name,
            "parent": parent,
            "tris": tris,
            "size": size,
            "min": bmin,
            "max": bmax,
            "mats": mats[:3],
        })
        p = o.name.split("_")[0] if "_" in o.name else o.name
        if o.name.startswith("Rural_"):
            parts = o.name.split("_")
            p = "_".join(parts[:3]) if len(parts) >= 3 else "_".join(parts[:2])
        prefixes.setdefault(p, {"count": 0, "tris": 0})
        prefixes[p]["count"] += 1
        prefixes[p]["tris"] += tris

    rows.sort(key=lambda r: r["tris"], reverse=True)
    return {
        "file": name,
        "size_mb": round(os.path.getsize(path) / (1024 * 1024), 2),
        "mesh_count": len(meshes),
        "total_tris": total_tris,
        "image_count": len(bpy.data.images),
        "mat_count": len(bpy.data.materials),
        "prefixes": dict(sorted(prefixes.items(), key=lambda kv: kv[1]["tris"], reverse=True)[:30]),
        "top_meshes": rows[:25],
    }


def main():
    results = {}
    for m in MODELS:
        print(f"Inspecting {m}...", flush=True)
        results[m] = inspect_glb(m)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(results, f, indent=2)
    print(f"WROTE {OUT}", flush=True)
    for k, v in results.items():
        if v.get("missing"):
            print(f"  {k}: MISSING")
        else:
            print(f"  {k}: {v['mesh_count']} meshes, {v['total_tris']:,} tris, {v['mat_count']} mats, {v['image_count']} imgs, {v['size_mb']} MB")


if __name__ == "__main__":
    main()
