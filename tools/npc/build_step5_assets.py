"""Prepare Step 5 Blender assets: upright decimated acoustic guitar + 6 atlased distant crowd GLBs.

Run headless:
    blender --background --python tools/npc/build_step5_assets.py

Outputs (git-ignored binaries):
    C:\\Dev\\Neon-theft-auto\\assets\\props_world\\step5\\guitar_step5.glb
    C:\\Dev\\Neon-theft-auto\\assets\\props_world\\step5\\distant_crowd_0..5.glb
"""
from __future__ import annotations

import math
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

REPO = Path(r"C:\Dev\Neon-theft-auto")
IMMERSION = REPO / "assets" / "immersion"
WILDLIFE = REPO / "assets" / "wildlife"
TEX_NPC = REPO / "assets" / "textures" / "npc"
OUT_DIR = REPO / "assets" / "props_world" / "step5"


def _clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _world_bbox(obj: bpy.types.Object) -> tuple[Vector, Vector]:
    corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    mn = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
    mx = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
    return mn, mx


def _tri_count(obj: bpy.types.Object) -> int:
    deps = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(deps)
    mesh = ev.to_mesh()
    tris = sum(max(0, len(p.vertices) - 2) for p in mesh.polygons)
    ev.to_mesh_clear()
    return tris


def _make_pbr_material(name: str, albedo_path: Path, normal_path: Path | None = None, rough_path: Path | None = None, rough_val: float = 0.72) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_c = nt.nodes.new("ShaderNodeTexImage")
    tex_c.image = bpy.data.images.load(str(albedo_path), check_existing=True)
    tex_c.image.colorspace_settings.name = "sRGB"
    nt.links.new(tex_c.outputs["Color"], bsdf.inputs["Base Color"])

    if rough_path and rough_path.exists():
        tex_r = nt.nodes.new("ShaderNodeTexImage")
        tex_r.image = bpy.data.images.load(str(rough_path), check_existing=True)
        tex_r.image.colorspace_settings.name = "Non-Color"
        nt.links.new(tex_r.outputs["Color"], bsdf.inputs["Roughness"])
    else:
        bsdf.inputs["Roughness"].default_value = rough_val

    if normal_path and normal_path.exists():
        tex_n = nt.nodes.new("ShaderNodeTexImage")
        tex_n.image = bpy.data.images.load(str(normal_path), check_existing=True)
        tex_n.image.colorspace_settings.name = "Non-Color"
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = 0.75
        nt.links.new(tex_n.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    bsdf.inputs["Metallic"].default_value = 0.0
    return mat


def _mesh_bbox(obj: bpy.types.Object) -> tuple[Vector, Vector]:
    verts = obj.data.vertices
    mn = Vector((min(v.co.x for v in verts), min(v.co.y for v in verts), min(v.co.z for v in verts)))
    mx = Vector((max(v.co.x for v in verts), max(v.co.y for v in verts), max(v.co.z for v in verts)))
    return mn, mx


def build_guitar() -> None:
    _clear_scene()
    src = IMMERSION / "guitar.glb"
    bpy.ops.import_scene.gltf(filepath=str(src))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"No meshes in {src}")

    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = "GuitarStep5"
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Rotate so the longest axis stands upright along Blender +Z (glTF +Y).
    mn, mx = _mesh_bbox(obj)
    size = mx - mn
    if size.y >= size.x and size.y >= size.z:
        obj.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "X"))
    elif size.x >= size.y and size.x >= size.z:
        obj.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "Y"))

    # Ensure neck points UP (+Z): wider lower bout should be below midpoint.
    mn, mx = _mesh_bbox(obj)
    mid_z = (mn.z + mx.z) * 0.5
    low_x = [v.co.x for v in obj.data.vertices if v.co.z < mid_z]
    hi_x = [v.co.x for v in obj.data.vertices if v.co.z >= mid_z]
    low_y = [v.co.y for v in obj.data.vertices if v.co.z < mid_z]
    hi_y = [v.co.y for v in obj.data.vertices if v.co.z >= mid_z]
    low_span = max((max(low_x) - min(low_x)) if low_x else 0.0, (max(low_y) - min(low_y)) if low_y else 0.0)
    hi_span = max((max(hi_x) - min(hi_x)) if hi_x else 0.0, (max(hi_y) - min(hi_y)) if hi_y else 0.0)
    if hi_span > low_span:
        obj.data.transform(Matrix.Rotation(math.pi, 4, "X"))

    # Face flat front toward Blender -Y (glTF +Z) so player/busker holds front outward.
    mn, mx = _mesh_bbox(obj)
    size = mx - mn
    if size.x < size.y:
        obj.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "Z"))

    # Normalize max dimension to 1.0 m.
    mn, mx = _mesh_bbox(obj)
    size = mx - mn
    max_dim = max(0.001, size.x, size.y, size.z)
    scale_f = 1.0 / max_dim
    obj.data.transform(Matrix.Scale(scale_f, 4))

    # Center horizontally and put grip origin near the upper waist/body center (~0.36m above bottom).
    mn, mx = _mesh_bbox(obj)
    center_xy = Vector(((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mn.z + (mx.z - mn.z) * 0.36))
    obj.data.transform(Matrix.Translation(-center_xy))
    obj.data.update()

    # Decimate from ~12.8k tris to ~1.8k tris.
    tris_before = _tri_count(obj)
    target_tris = 1800
    if tris_before > target_tris:
        mod = obj.modifiers.new("Decimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = max(0.08, min(1.0, target_tris / float(tris_before)))
        bpy.ops.object.modifier_apply(modifier=mod.name)
    tris_after = _tri_count(obj)

    # Assign planar front/back UVs for acoustic_guitar_wood on body; keep dark wood on neck/headstock.
    wood_dir = TEX_NPC / "acoustic_guitar_wood"
    body_mat = _make_pbr_material(
        "GuitarBodyWood",
        wood_dir / "albedo.png",
        wood_dir / "normal.png",
        wood_dir / "roughness.png",
    )
    neck_mat = bpy.data.materials.new("GuitarNeckDark")
    neck_mat.use_nodes = True
    bsdf = neck_mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (0.09, 0.055, 0.035, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.45

    mesh = obj.data
    mesh.materials.clear()
    mesh.materials.append(body_mat)
    mesh.materials.append(neck_mat)

    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_layer = mesh.uv_layers.active.data
    mn, mx = _mesh_bbox(obj)
    span_x = max(0.001, mx.x - mn.x)
    body_top = mn.z + (mx.z - mn.z) * 0.49
    span_z = max(0.001, body_top - mn.z)

    for poly in mesh.polygons:
        if poly.center.z <= body_top:
            poly.material_index = 0
            for li in poly.loop_indices:
                v = mesh.vertices[mesh.loops[li].vertex_index].co
                u = max(0.02, min(0.98, (v.x - mn.x) / span_x))
                v_uv = max(0.02, min(0.98, (v.z - mn.z) / span_z))
                uv_layer[li].uv = (u, v_uv)
        else:
            poly.material_index = 1
            for li in poly.loop_indices:
                uv_layer[li].uv = (0.5, 0.5)

    out_path = OUT_DIR / "guitar_step5.glb"
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        use_selection=True,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
    )
    print(f"GUITAR: {tris_before} -> {tris_after} tris, size={tuple(round(x, 3) for x in (mx - mn))} -> {out_path}")


def build_distant_crowd() -> None:
    _clear_scene()
    src = WILDLIFE / "character_lowpoly_people.glb"
    atlas_path = TEX_NPC / "distant_crowd_atlas.png"
    if not atlas_path.exists():
        raise RuntimeError(f"Missing distant crowd atlas: {atlas_path}")

    bpy.ops.import_scene.gltf(filepath=str(src))
    target_names = [
        "01_person.003_01_person_0",
        "02_person.003_02_person_0",
        "03_person.003_03_person_0",
        "04_person.003_04_person_0",
        "05_person.003_05_person_0",
        "06_person.003_06_person_0",
    ]
    shared_mat = _make_pbr_material("DistantCrowdAtlas", atlas_path, rough_val=0.82)

    exported = 0
    for idx, tname in enumerate(target_names):
        obj = bpy.data.objects.get(tname)
        if obj is None or obj.type != "MESH":
            # Fallback: match prefix
            obj = next((o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith(f"0{idx+1}_person.003")), None)
        if obj is None:
            print(f"WARN: missing crowd mesh {tname}")
            continue

        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

        # Center horizontally, feet at Z=0 (glTF Y=0), normalize height to ~1.72m.
        mn, mx = _world_bbox(obj)
        offset = Vector(((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mn.z))
        for v in obj.data.vertices:
            v.co -= offset
        h = max(0.001, mx.z - mn.z)
        s = 1.72 / h
        if abs(s - 1.0) > 0.02:
            for v in obj.data.vertices:
                v.co *= s
        obj.location = (0.0, 0.0, 0.0)
        obj.data.update()

        # Mild decimation to ~900 tris for clean distant silhouettes.
        tris_before = _tri_count(obj)
        if tris_before > 950:
            mod = obj.modifiers.new("Decimate", type="DECIMATE")
            mod.decimate_type = "COLLAPSE"
            mod.ratio = 900.0 / float(tris_before)
            bpy.ops.object.modifier_apply(modifier=mod.name)
        tris_after = _tri_count(obj)

        # Remap UVs into the 3x2 atlas tile (Blender V=0 is bottom, PIL y=0 is top).
        col = idx % 3
        row = idx // 3
        u0 = col / 3.0
        v0 = (1 - row) / 2.0
        uv_layer = obj.data.uv_layers.active
        if uv_layer:
            pad_u = 2.0 / 1536.0
            pad_v = 2.0 / 1024.0
            for d in uv_layer.data:
                u = max(0.0, min(1.0, d.uv[0]))
                v = max(0.0, min(1.0, d.uv[1]))
                d.uv = (
                    u0 + pad_u + u * (1.0 / 3.0 - 2.0 * pad_u),
                    v0 + pad_v + v * (1.0 / 2.0 - 2.0 * pad_v),
                )

        obj.data.materials.clear()
        obj.data.materials.append(shared_mat)

        out_path = OUT_DIR / f"distant_crowd_{idx}.glb"
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.ops.export_scene.gltf(
            filepath=str(out_path),
            use_selection=True,
            export_format="GLB",
            export_yup=True,
            export_apply=True,
        )
        print(f"CROWD {idx}: {tname} {tris_before} -> {tris_after} tris, tile=({col},{row}) -> {out_path}")
        exported += 1

    if exported != 6:
        raise RuntimeError(f"Expected 6 distant crowd GLBs, exported {exported}")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    build_guitar()
    build_distant_crowd()
    print("DONE STEP 5 BLENDER ASSETS.")


if __name__ == "__main__":
    main()
