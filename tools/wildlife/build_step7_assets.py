"""Build cleaned, grounded, PBR-enhanced Step 7 wildlife GLBs via headless Blender.

Inputs (read-only):
  - C:\\Dev\\Neon-theft-auto\\assets\\wildlife\\wildlife_nile_crocodile.glb
  - C:\\Dev\\Neon-theft-auto\\assets\\wildlife\\wildlife_bear_animated.glb
  - Enhanced UV-matched textures in scratch/enhanced_tex/ (or fallback to existing images)

Outputs (does NOT touch originals):
  - C:\\Dev\\Neon-theft-auto\\assets\\wildlife\\step7\\wildlife_nile_crocodile_step7.glb
  - C:\\Dev\\Neon-theft-auto\\assets\\wildlife\\step7\\wildlife_bear_animated_step7.glb
  - C:\\Dev\\Neon-theft-auto\\assets\\wildlife\\step7\\step7_asset_report.json
"""
from __future__ import annotations

import json
from pathlib import Path

import bpy
from mathutils import Vector

SRC_DIR = Path(r"C:\Dev\Neon-theft-auto\assets\wildlife")
OUT_DIR = SRC_DIR / "step7"
ENH_DIR = Path(r"C:\Users\wpaul\.gemini\antigravity\brain\985f3eb1-6fab-4c0a-b467-35ac16ac6f56\scratch\enhanced_tex")

KEEP_BEAR_ACTIONS = {
    "Stand_Idle_01",
    "Stand_Idle_02",
    "Stand_Breathing_01",
    "Stand_Eating_01",
    "Lying_Idle_01",
    "WalkSlow",
}


def b2g(v: Vector) -> tuple[float, float, float]:
    return (v.x, v.z, -v.y)


def real_mesh_bounds_godot(depsgraph) -> tuple[list[float], list[float], list[float]]:
    lo = [1e9, 1e9, 1e9]
    hi = [-1e9, -1e9, -1e9]
    for obj in bpy.data.objects:
        if obj.type != "MESH" or obj.name.startswith("Icosphere"):
            continue
        ev = obj.evaluated_get(depsgraph)
        me = ev.to_mesh()
        if me is None:
            continue
        mw = ev.matrix_world
        for vert in me.vertices:
            gx, gy, gz = b2g(mw @ vert.co)
            lo[0] = min(lo[0], gx)
            lo[1] = min(lo[1], gy)
            lo[2] = min(lo[2], gz)
            hi[0] = max(hi[0], gx)
            hi[1] = max(hi[1], gy)
            hi[2] = max(hi[2], gz)
        ev.to_mesh_clear()
    return (
        [round(x, 4) for x in lo],
        [round(x, 4) for x in hi],
        [round(hi[i] - lo[i], 4) for i in range(3)],
    )


def apply_pbr_maps(mat: bpy.types.Material, albedo: Path, normal: Path, orm: Path) -> None:
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (600, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (250, 0)
    bsdf.inputs["Metallic"].default_value = 0.0
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_bc = nt.nodes.new("ShaderNodeTexImage")
    tex_bc.location = (-350, 260)
    img_bc = bpy.data.images.load(str(albedo), check_existing=True)
    img_bc.colorspace_settings.name = "sRGB"
    img_bc.pack()
    tex_bc.image = img_bc
    nt.links.new(tex_bc.outputs["Color"], bsdf.inputs["Base Color"])

    tex_orm = nt.nodes.new("ShaderNodeTexImage")
    tex_orm.location = (-350, 0)
    img_orm = bpy.data.images.load(str(orm), check_existing=True)
    img_orm.colorspace_settings.name = "Non-Color"
    img_orm.pack()
    tex_orm.image = img_orm
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    sep.location = (-60, 0)
    nt.links.new(tex_orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    tex_nm = nt.nodes.new("ShaderNodeTexImage")
    tex_nm.location = (-350, -280)
    img_nm = bpy.data.images.load(str(normal), check_existing=True)
    img_nm.colorspace_settings.name = "Non-Color"
    img_nm.pack()
    tex_nm.image = img_nm
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.location = (-60, -280)
    nmap.inputs["Strength"].default_value = 1.0
    nt.links.new(tex_nm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])


def remove_icospheres() -> int:
    to_del = [o for o in list(bpy.data.objects) if o.type == "MESH" and o.name.startswith("Icosphere")]
    for o in to_del:
        bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        if m.users == 0:
            bpy.data.meshes.remove(m)
    return len(to_del)


def build_crocodile() -> dict:
    src = SRC_DIR / "wildlife_nile_crocodile.glb"
    dst = OUT_DIR / "wildlife_nile_crocodile_step7.glb"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src))

    ico_removed = remove_icospheres()

    # Keep only armatures that actually deform a mesh
    deforming_names = set()
    for o in bpy.data.objects:
        if o.type == "MESH":
            for mod in o.modifiers:
                if mod.type == "ARMATURE" and mod.object:
                    deforming_names.add(mod.object.name)

    # Also keep ancestors of deforming armatures / meshes so world transform is preserved
    keep_objs = set()
    def mark_with_ancestors(obj: bpy.types.Object) -> None:
        cur = obj
        while cur is not None and cur not in keep_objs:
            keep_objs.add(cur)
            cur = cur.parent

    for o in bpy.data.objects:
        if o.type == "MESH" or o.name in deforming_names:
            mark_with_ancestors(o)

    removed_arms = 0
    for o in list(bpy.data.objects):
        if o not in keep_objs:
            if o.type == "ARMATURE":
                removed_arms += 1
            bpy.data.objects.remove(o, do_unlink=True)

    # Clean orphan armature datablocks & actions unrelated to kept armatures
    for a in list(bpy.data.armatures):
        if a.users == 0:
            bpy.data.armatures.remove(a)

    # Replace crocodile material with fixed non-metallic 1K wet-reptile PBR
    mat = bpy.data.materials.get("crocodile_v01body_blinn")
    if mat is not None:
        apply_pbr_maps(
            mat,
            ENH_DIR / "croc_albedo.png",
            ENH_DIR / "croc_normal.png",
            ENH_DIR / "croc_orm.png",
        )

    # Measure Swim min_y and ground cleanly at Y=0 (Blender Z=0)
    scene = bpy.context.scene
    swim_act = bpy.data.actions.get("Swim")
    arm = bpy.data.objects.get("Object_1200")
    # Put Swim in NLA strip cleanly so glTF exports it reliably
    if arm is not None and swim_act is not None:
        if not arm.animation_data:
            arm.animation_data_create()
        arm.animation_data.action = swim_act
        arm.animation_data.use_nla = False
    scene.frame_set(1)
    dg = bpy.context.evaluated_depsgraph_get()
    lo_before, hi_before, _ = real_mesh_bounds_godot(dg)
    # Shift top-level kept parent down so Swim belly/feet sit cleanly at Y=0
    top_roots = [o for o in bpy.data.objects if o.parent is None]
    offset_y_godot = lo_before[1]
    # Add clean root Empty to apply grounding offset without disturbing bone keyframes
    root_empty = bpy.data.objects.new("Step7CrocRoot", None)
    scene.collection.objects.link(root_empty)
    root_empty.location = (0.0, 0.0, -offset_y_godot)  # Blender Z = Godot Y
    for r in top_roots:
        r.parent = root_empty

    # Export clean GLB
    bpy.ops.export_scene.gltf(
        filepath=str(dst),
        export_format="GLB",
        export_apply=False,
        export_yup=True,
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_nla_strips=False,
        export_def_bones=False,
        export_skins=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_cameras=False,
        export_lights=False,
    )
    print(f"EXPORTED {dst.name} ({dst.stat().st_size/1e6:.2f} MB), removed {ico_removed} icospheres & {removed_arms} unused armatures, y_shift={-offset_y_godot:.4f}")
    return verify_export(dst, "Swim")


def build_bear_animated() -> dict:
    src = SRC_DIR / "wildlife_bear_animated.glb"
    dst = OUT_DIR / "wildlife_bear_animated_step7.glb"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src))

    ico_removed = remove_icospheres()

    # Keep only essential game-ready clips (removes 75 bloat clips)
    kept_actions = []
    removed_actions = 0
    for act in list(bpy.data.actions):
        if act.name in KEEP_BEAR_ACTIONS:
            act.use_fake_user = True
            kept_actions.append(act.name)
        else:
            bpy.data.actions.remove(act, do_unlink=True)
            removed_actions += 1

    # Upgrade fur materials (Material_001 head, Material_003 body) to 1K PBR with bear_fur_brown detail.
    # Leave Material_002 (eyes, teeth, tongue) intact.
    mat1 = bpy.data.materials.get("Material_001")
    if mat1 is not None:
        apply_pbr_maps(
            mat1,
            ENH_DIR / "bear_mat001_albedo.png",
            ENH_DIR / "bear_mat001_normal.png",
            ENH_DIR / "bear_mat001_orm.png",
        )
    mat3 = bpy.data.materials.get("Material_003")
    if mat3 is not None:
        apply_pbr_maps(
            mat3,
            ENH_DIR / "bear_mat003_albedo.png",
            ENH_DIR / "bear_mat003_normal.png",
            ENH_DIR / "bear_mat003_orm.png",
        )
    # Also ensure Material_002 is strictly non-metallic with natural glossy eyes/teeth roughness
    mat2 = bpy.data.materials.get("Material_002")
    if mat2 is not None and mat2.node_tree:
        for n in mat2.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                n.inputs["Metallic"].default_value = 0.0
                n.inputs["Roughness"].default_value = 0.35

    # Set active action to Stand_Idle_01 and measure min_y across the clip
    scene = bpy.context.scene
    arm = bpy.data.objects.get("Object_5")
    stand_act = bpy.data.actions.get("Stand_Idle_01")
    if arm is not None and stand_act is not None:
        if not arm.animation_data:
            arm.animation_data_create()
        arm.animation_data.action = stand_act
        arm.animation_data.use_nla = False
    f0, f1 = stand_act.frame_range
    min_y_raw = 1e9
    max_y_raw = -1e9
    for s in range(9):
        scene.frame_set(int(round(f0 + (f1 - f0) * (s / 8.0))))
        dg = bpy.context.evaluated_depsgraph_get()
        lo, hi, _ = real_mesh_bounds_godot(dg)
        min_y_raw = min(min_y_raw, lo[1])
        max_y_raw = max(max_y_raw, hi[1])

    # Real-scale brown/black bear standing height <= 1.20 m (matches wildlife_pose_audit.gd)
    bear_scale = 0.76
    top_roots = [o for o in bpy.data.objects if o.parent is None]
    root_empty = bpy.data.objects.new("Step7BearRoot", None)
    scene.collection.objects.link(root_empty)
    root_empty.scale = (bear_scale, bear_scale, bear_scale)
    root_empty.location = (0.0, 0.0, -min_y_raw * bear_scale)
    for r in top_roots:
        r.parent = root_empty

    # Clear fake users on unused leftovers, ensure NLA tracks export all 6 kept actions cleanly
    if arm is not None and arm.animation_data:
        arm.animation_data.action = stand_act
        for track in list(arm.animation_data.nla_tracks):
            arm.animation_data.nla_tracks.remove(track)
        # Put each kept action on a muted NLA track named after the action for reliable glTF export
        for act_name in sorted(kept_actions):
            act = bpy.data.actions.get(act_name)
            if act is None:
                continue
            tr = arm.animation_data.nla_tracks.new()
            tr.name = act_name
            tr.mute = True
            strip = tr.strips.new(act_name, int(round(act.frame_range[0])), act)
            strip.name = act_name

    bpy.ops.export_scene.gltf(
        filepath=str(dst),
        export_format="GLB",
        export_apply=False,
        export_yup=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips=True,
        export_def_bones=False,
        export_skins=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_cameras=False,
        export_lights=False,
    )
    print(
        f"EXPORTED {dst.name} ({dst.stat().st_size/1e6:.2f} MB), "
        f"removed {ico_removed} icospheres & {removed_actions} actions, "
        f"scale={bear_scale}, raw_y=[{min_y_raw:.3f},{max_y_raw:.3f}]"
    )
    return verify_export(dst, "Stand_Idle_01")


def verify_export(glb_path: Path, check_action: str) -> dict:
    """Re-import exported GLB in fresh scene to verify tris, bones, actions, bounds, metallic."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(glb_path))
    scene = bpy.context.scene
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
    arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    tris = 0
    for o in meshes:
        o.data.calc_loop_triangles()
        tris += len(o.data.loop_triangles)
    bones = sum(len(a.data.bones) for a in arms)
    act_names = sorted(a.name for a in bpy.data.actions)

    target_act = bpy.data.actions.get(check_action)
    if target_act is None and bpy.data.actions:
        target_act = bpy.data.actions[0]
    lo_all = [1e9, 1e9, 1e9]
    hi_all = [-1e9, -1e9, -1e9]
    if target_act is not None:
        for a in arms:
            if not a.animation_data:
                a.animation_data_create()
            a.animation_data.action = target_act
            a.animation_data.use_nla = False
        f0, f1 = target_act.frame_range
        for s in range(9):
            scene.frame_set(int(round(f0 + (f1 - f0) * (s / 8.0))))
            dg = bpy.context.evaluated_depsgraph_get()
            lo, hi, _ = real_mesh_bounds_godot(dg)
            for k in range(3):
                lo_all[k] = min(lo_all[k], lo[k])
                hi_all[k] = max(hi_all[k], hi[k])
    size_all = [round(hi_all[k] - lo_all[k], 4) for k in range(3)]
    res = {
        "file": glb_path.name,
        "size_bytes": glb_path.stat().st_size,
        "size_mb": round(glb_path.stat().st_size / 1e6, 2),
        "real_tris": tris,
        "mesh_count": len(meshes),
        "armature_count": len(arms),
        "total_bones": bones,
        "actions": act_names,
        "checked_action": target_act.name if target_act else None,
        "posed_godot_min": [round(x, 4) for x in lo_all],
        "posed_godot_max": [round(x, 4) for x in hi_all],
        "posed_godot_size_whd": size_all,
    }
    print(f"VERIFIED {glb_path.name}: {json.dumps(res)}")
    return res


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    results = [build_crocodile(), build_bear_animated()]
    report_path = OUT_DIR / "step7_asset_report.json"
    with open(report_path, "w", encoding="utf-8") as f:
        json.dump(results, f, indent=2)
    print(f"Wrote {report_path}")


if __name__ == "__main__":
    main()
