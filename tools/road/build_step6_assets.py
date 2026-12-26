"""Extract, normalize, rescale, and optimize Step 6 road detail GLBs via Blender CLI.

Sources (read-only):
  - assets/props_env/prop_road_signs.glb (191 meshes, 14,236 tris, tiny raw scale 0.234m tall)
  - assets/props_env/env_modular_roads_pack.glb (12 meshes, 1,461 tris, tiny raw scale 0.379m wide)
  - assets/props_env/env_road_section.glb (3 meshes, 120 tris, real scale 4.19-12.57m)

Outputs (into assets/props_world/step6/, git-ignored):
  - sign_stop.glb, sign_yield.glb, sign_winding.glb, sign_ped_crossing.glb,
    sign_speed_35.glb, sign_palm_ave.glb (3.0m galvanized pole + UV-mapped atlas plate, Y=0, +Z forward)
  - service_road_short.glb, service_road_med.glb, service_road_wide.glb (extracted from env_road_section.glb)
  - modular_service_straight.glb, modular_driveway_l.glb, modular_driveway_t.glb (from env_modular_roads_pack.glb)
  - step6_assets_manifest.json (poly counts, dimensions, forward/up axes, provenance)

Run:
  "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python tools/road/build_step6_assets.py
"""
from __future__ import annotations

import json
import math
import struct
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

REPO_ROOT = Path(r"C:\Dev\Neon-theft-auto")
SRC_DIR = REPO_ROOT / "assets" / "props_env"
TEX_DIR = REPO_ROOT / "assets" / "textures" / "road_step6"
OUT_DIR = REPO_ROOT / "assets" / "props_world" / "step6"


def _strip_jpeg_app_markers(data: bytes) -> tuple[bytes, int]:
    """Losslessly strip APP1 (0xFFE1), APP2 (0xFFE2 ICC), and COM (0xFFFE) segments from JPEG bytes.

    Godot 4.7's libjpeg-turbo rejects embedded JPEGs carrying APP2 ICC profiles.
    """
    if not data.startswith(b"\xff\xd8"):
        return data, 0
    out = bytearray(b"\xff\xd8")
    i = 2
    removed = 0
    n = len(data)
    while i + 1 < n and data[i] == 0xFF:
        m = data[i + 1]
        if m == 0xDA:  # Start Of Scan — copy remainder verbatim
            out.extend(data[i:])
            return bytes(out), removed
        if m in (0x01, 0xD0, 0xD1, 0xD2, 0xD3, 0xD4, 0xD5, 0xD6, 0xD7, 0xD8, 0xD9):
            out.extend(data[i:i + 2])
            i += 2
            continue
        if i + 4 > n:
            break
        seg_len = struct.unpack_from(">H", data, i + 2)[0]
        seg_end = i + 2 + seg_len
        if seg_end > n:
            break
        if m in (0xE1, 0xE2, 0xFE):
            removed += 1
        else:
            out.extend(data[i:seg_end])
        i = seg_end
    out.extend(data[i:])
    return bytes(out), removed


def _sanitize_glb_jpegs(glb_path: Path) -> int:
    """Rebuild GLB BIN/JSON chunks if any embedded JPEG carries APP1/APP2/COM markers."""
    raw = glb_path.read_bytes()
    if len(raw) < 28 or raw[:4] != b"glTF":
        return 0
    json_len, json_type = struct.unpack_from("<II", raw, 12)
    if json_type != 0x4E4F534A:  # 'JSON'
        return 0
    doc = json.loads(raw[20:20 + json_len].decode("utf-8"))
    bin_hdr = 20 + json_len
    bin_len, bin_type = struct.unpack_from("<II", raw, bin_hdr)
    if bin_type != 0x004E4942:  # 'BIN\0'
        return 0
    bin_data = raw[bin_hdr + 8:bin_hdr + 8 + bin_len]

    bv_targets: dict[int, bytes] = {}
    total_removed = 0
    for im in doc.get("images", []):
        if im.get("mimeType") != "image/jpeg" or "bufferView" not in im:
            continue
        bv_idx = int(im["bufferView"])
        bv = doc["bufferViews"][bv_idx]
        off = int(bv.get("byteOffset", 0))
        ln = int(bv["byteLength"])
        cleaned, rem = _strip_jpeg_app_markers(bin_data[off:off + ln])
        if rem > 0:
            bv_targets[bv_idx] = cleaned
            total_removed += rem
    if total_removed == 0:
        return 0

    new_bin = bytearray()
    for idx, bv in enumerate(doc.get("bufferViews", [])):
        if len(new_bin) % 4 != 0:
            new_bin.extend(b"\x00" * (4 - (len(new_bin) % 4)))
        if idx in bv_targets:
            chunk = bv_targets[idx]
        else:
            off = int(bv.get("byteOffset", 0))
            ln = int(bv["byteLength"])
            chunk = bin_data[off:off + ln]
        bv["byteOffset"] = len(new_bin)
        bv["byteLength"] = len(chunk)
        new_bin.extend(chunk)
    if len(new_bin) % 4 != 0:
        new_bin.extend(b"\x00" * (4 - (len(new_bin) % 4)))
    doc["buffers"][0]["byteLength"] = len(new_bin)

    json_bytes = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    if len(json_bytes) % 4 != 0:
        json_bytes += b" " * (4 - (len(json_bytes) % 4))
    total_len = 12 + 8 + len(json_bytes) + 8 + len(new_bin)
    out = bytearray()
    out.extend(struct.pack("<III", 0x46546C67, 2, total_len))
    out.extend(struct.pack("<II", len(json_bytes), 0x4E4F534A))
    out.extend(json_bytes)
    out.extend(struct.pack("<II", len(new_bin), 0x004E4942))
    out.extend(new_bin)
    glb_path.write_bytes(bytes(out))
    return total_removed


def _clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _world_bounds(objs: list[bpy.types.Object]) -> tuple[Vector, Vector]:
    pts: list[Vector] = []
    for o in objs:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            pts.append(o.matrix_world @ Vector(c))
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx


def _tri_count(objs: list[bpy.types.Object]) -> int:
    total = 0
    for o in objs:
        if o.type != "MESH":
            continue
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
    return total


def _make_pbr_mat(name: str, folder: Path, metallic: float = 0.0, rough: float = 0.85) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = rough
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    alb_p = folder / "albedo.png"
    if alb_p.exists():
        img = bpy.data.images.load(str(alb_p))
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    rgh_p = folder / "roughness.png"
    if rgh_p.exists():
        img = bpy.data.images.load(str(rgh_p))
        img.colorspace_settings.name = "Non-Color"
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Roughness"])
    nrm_p = folder / "normal.png"
    if nrm_p.exists():
        img = bpy.data.images.load(str(nrm_p))
        img.colorspace_settings.name = "Non-Color"
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tex.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def _make_sign_atlas_mat(atlas_path: Path) -> bpy.types.Material:
    mat = bpy.data.materials.new(name="Step6_RoadSignsAtlas")
    mat.use_nodes = True
    mat.blend_method = "CLIP" if hasattr(mat, "blend_method") else "HASHED"
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.42
    bsdf.inputs["Metallic"].default_value = 0.18
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    img = bpy.data.images.load(str(atlas_path))
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    return mat


def _make_light_mat(name: str, color: tuple[float, float, float, float], metallic: float = 0.0, rough: float = 0.5) -> bpy.types.Material:
    """Create a lightweight named material (no embedded image bloat — Godot binds shared cached Step 6 PBR/atlas)."""
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = color
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = rough
    return mat


def _build_sign_mesh(
    key: str,
    uv_rect: dict[str, float],
    shape: str,
    plate_w: float,
    plate_h: float,
    pole_h: float,
    _atlas_path: Path,
    _pole_dir: Path,
) -> dict:
    """Create a clean, game-ready sign post + sign plate mesh (Y=0 bottom, +Z forward in Godot / -Y in Blender)."""
    _clear_scene()
    pole_mat = _make_light_mat("Step6_GalvanizedPole", (0.62, 0.65, 0.68, 1.0), metallic=0.72, rough=0.44)
    sign_mat = _make_light_mat("Step6_RoadSignsAtlas", (0.95, 0.95, 0.95, 1.0), metallic=0.14, rough=0.42)

    # 1. Galvanized steel post (Blender Z-up -> Godot Y-up; Blender -Y -> Godot +Z forward).
    bm = bmesh.new()
    pole_r = 0.036
    post_top = pole_h + plate_h * 0.22 if shape != "street_blade" else pole_h + 0.08
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=10,
        radius1=pole_r,
        radius2=pole_r,
        depth=post_top,
        matrix=Matrix.Translation((0.0, 0.04, post_top * 0.5)),
    )
    # Concrete anchor collar at ground base (0.0m .. 0.18m).
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=10,
        radius1=pole_r * 2.1,
        radius2=pole_r * 1.9,
        depth=0.18,
        matrix=Matrix.Translation((0.0, 0.04, 0.09)),
    )
    # Small mounting bracket clamp behind plate.
    bmesh.ops.create_cube(
        bm,
        size=1.0,
        matrix=Matrix.Translation((0.0, 0.02, pole_h)) @ Matrix.Diagonal((0.12, 0.05, 0.08, 1.0)),
    )
    # UV box-project pole.
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        n = f.normal
        for loop in f.loops:
            co = loop.vert.co
            if abs(n.z) > 0.7:
                loop[uv_layer].uv = (co.x * 2.0, co.y * 2.0)
            else:
                ang = math.atan2(co.y - 0.04, co.x)
                loop[uv_layer].uv = (ang / (2.0 * math.pi) + 0.5, co.z * 0.55)
    pole_me = bpy.data.meshes.new(f"Pole_{key}")
    bm.to_mesh(pole_me)
    bm.free()
    pole_obj = bpy.data.objects.new(f"Pole_{key}", pole_me)
    pole_obj.data.materials.append(pole_mat)
    bpy.context.collection.objects.link(pole_obj)

    # 2. Plate outline (exact silhouette matching the atlas sign).
    u0, v0, u1, v1 = uv_rect["u0"], uv_rect["v0"], uv_rect["u1"], uv_rect["v1"]
    hw, hh = plate_w * 0.5, plate_h * 0.5
    if shape == "octagon":
        c = 0.2929  # regular octagon chamfer
        ring = [
            (-hw, -hh * (1 - 2 * c)), (-hw, hh * (1 - 2 * c)),
            (-hw * (1 - 2 * c), hh), (hw * (1 - 2 * c), hh),
            (hw, hh * (1 - 2 * c)), (hw, -hh * (1 - 2 * c)),
            (hw * (1 - 2 * c), -hh), (-hw * (1 - 2 * c), -hh),
        ]
    elif shape == "triangle":
        ring = [(-hw, hh), (hw, hh), (0.0, -hh)]
    elif shape == "diamond":
        ring = [(0.0, hh), (hw, 0.0), (0.0, -hh), (-hw, 0.0)]
    else:
        ring = [(-hw, -hh), (hw, -hh), (hw, hh), (-hw, hh)]

    # Build thick metal backing plate (0.012m thick) using galvanized metal.
    back_bm = bmesh.new()
    y_front = -0.008
    y_back = 0.006
    fv = [back_bm.verts.new((px, y_front, pole_h + pz)) for px, pz in ring]
    bv = [back_bm.verts.new((px, y_back, pole_h + pz)) for px, pz in ring]
    back_bm.faces.new(list(reversed(bv)))
    n = len(ring)
    for i in range(n):
        j = (i + 1) % n
        back_bm.faces.new([fv[i], fv[j], bv[j], bv[i]])
    back_uv = back_bm.loops.layers.uv.new("UVMap")
    for f in back_bm.faces:
        for loop in f.loops:
            co = loop.vert.co
            loop[back_uv].uv = ((co.x / max(plate_w, 0.1)) + 0.5, ((co.z - pole_h) / max(plate_h, 0.1)) + 0.5)
    back_me = bpy.data.meshes.new(f"PlateBack_{key}")
    back_bm.to_mesh(back_me)
    back_bm.free()
    back_obj = bpy.data.objects.new(f"PlateBack_{key}", back_me)
    back_obj.data.materials.append(pole_mat)
    bpy.context.collection.objects.link(back_obj)

    # Front atlas face quad (exact bounding rect mapped to atlas slot, alpha clip gives crisp rounded corners & bolts).
    # In glTF/Godot V=0 is image top, whereas Blender UV V=1 is image top.
    face_bm = bmesh.new()
    y_art = -0.010
    p_bl = face_bm.verts.new((-hw, y_art, pole_h - hh))
    p_br = face_bm.verts.new((hw, y_art, pole_h - hh))
    p_tr = face_bm.verts.new((hw, y_art, pole_h + hh))
    p_tl = face_bm.verts.new((-hw, y_art, pole_h + hh))
    # Face normal pointing -Y in Blender (= +Z forward in Godot after glTF Y-up export).
    f = face_bm.faces.new([p_bl, p_br, p_tr, p_tl])
    fuv = face_bm.loops.layers.uv.new("UVMap")
    uvs = [
        (u0, 1.0 - v1),  # bottom-left
        (u1, 1.0 - v1),  # bottom-right
        (u1, 1.0 - v0),  # top-right
        (u0, 1.0 - v0),  # top-left
    ]
    for loop, uv in zip(f.loops, uvs):
        loop[fuv].uv = uv
    face_me = bpy.data.meshes.new(f"PlateFront_{key}")
    face_bm.to_mesh(face_me)
    face_bm.free()
    face_obj = bpy.data.objects.new(f"PlateFront_{key}", face_me)
    face_obj.data.materials.append(sign_mat)
    bpy.context.collection.objects.link(face_obj)

    out_path = OUT_DIR / f"sign_{key}.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        use_selection=False,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
    )
    objs = [pole_obj, back_obj, face_obj]
    mn, mx = _world_bounds(objs)
    sz = mx - mn
    tris = _tri_count(objs)
    print(f"EXPORT {out_path.name}: tris={tris} size_godot=({sz.x:.3f}, {sz.z:.3f}, {sz.y:.3f})m")
    return {
        "file": f"assets/props_world/step6/sign_{key}.glb",
        "source": "procedural_pole + road_signs_atlas (Step 6 Banana 3) + galvanized_sign_pole (Step 6 Banana 3)",
        "tris": tris,
        "dimensions_m_godot": {"x": round(sz.x, 3), "y_up": round(sz.z, 3), "z_fwd": round(sz.y, 3)},
        "forward_axis": "+Z",
        "up_axis": "+Y",
        "grounded_y": 0.0,
    }


def _export_env_road_sections() -> list[dict]:
    """Extract and optimize the 3 curbed service/driveway sections from env_road_section.glb."""
    src = SRC_DIR / "env_road_section.glb"
    mapping = [
        ("Plane__0", "service_road_short.glb"),
        ("Plane.001__0", "service_road_med.glb"),
        ("Plane.002__0", "service_road_wide.glb"),
    ]
    results: list[dict] = []
    for obj_name, out_name in mapping:
        _clear_scene()
        bpy.ops.import_scene.gltf(filepath=str(src))
        target = bpy.data.objects.get(obj_name)
        if target is None:
            print(f"WARN: missing {obj_name} in {src.name}")
            continue
        # Remove everything except target.
        for o in list(bpy.data.objects):
            if o != target:
                bpy.data.objects.remove(o, do_unlink=True)
        bpy.ops.object.select_all(action="DESELECT")
        target.select_set(True)
        bpy.context.view_layer.objects.active = target
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        mn, mx = _world_bounds([target])
        cx, cy = (mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5
        offset = Vector((-cx, -cy, -mn.z))
        target.location = offset
        bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
        # Swap materials to keep clean 1K-friendly PBR (service_road_concrete or downscaled original).
        # Downscale any 2048+ embedded image to 1024 for VRAM budget.
        for img in bpy.data.images:
            if img.size[0] > 1024 or img.size[1] > 1024:
                img.scale(1024, 1024)
        out_path = OUT_DIR / out_name
        bpy.ops.export_scene.gltf(
            filepath=str(out_path),
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_apply=True,
            export_materials="EXPORT",
            export_texcoords=True,
            export_normals=True,
        )
        stripped = _sanitize_glb_jpegs(out_path)
        mn2, mx2 = _world_bounds([target])
        sz = mx2 - mn2
        tris = _tri_count([target])
        print(f"EXPORT {out_name}: tris={tris} size_godot=({sz.x:.3f}, {sz.z:.3f}, {sz.y:.3f})m stripped_markers={stripped}")
        results.append({
            "file": f"assets/props_world/step6/{out_name}",
            "source": f"assets/props_env/env_road_section.glb::{obj_name}",
            "tris": tris,
            "dimensions_m_godot": {"x": round(sz.x, 3), "y_up": round(sz.z, 3), "z_fwd": round(sz.y, 3)},
            "forward_axis": "+Z",
            "up_axis": "+Y",
            "grounded_y": 0.0,
            "license_note": "No license.txt alongside assets/props_env/env_road_section.glb (unrecorded)",
        })
    return results


def _export_modular_roads() -> list[dict]:
    """Extract & rescale useful service/driveway road pieces from env_modular_roads_pack.glb."""
    src = SRC_DIR / "env_modular_roads_pack.glb"
    # Raw single-road width is 0.379m; scaling by 16.0 makes ~6.06m single-lane/service road width.
    SCALE = 16.0
    groups = [
        (["Road_1X_Straight_City_Road_mat_0"], "modular_service_straight.glb"),
        (["Road_L_Intersection_City_Road_mat_0", "Road_L_Intersection_City_Intersection_mat_0"], "modular_driveway_l.glb"),
        (["Road_T_Intersection_City_Road_mat_0", "Road_T_Intersection_City_Intersection_mat_0"], "modular_driveway_t.glb"),
    ]
    results: list[dict] = []
    for obj_names, out_name in groups:
        _clear_scene()
        bpy.ops.import_scene.gltf(filepath=str(src))
        keep: list[bpy.types.Object] = []
        for n in obj_names:
            o = bpy.data.objects.get(n)
            if o is not None:
                keep.append(o)
        if not keep:
            print(f"WARN: missing {obj_names} in {src.name}")
            continue
        for o in list(bpy.data.objects):
            if o not in keep:
                bpy.data.objects.remove(o, do_unlink=True)
        bpy.ops.object.select_all(action="DESELECT")
        for o in keep:
            o.select_set(True)
        bpy.context.view_layer.objects.active = keep[0]
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        mn, mx = _world_bounds(keep)
        cx, cy = (mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5
        for o in keep:
            o.location = Vector((-cx, -cy, -mn.z))
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
            o.scale = Vector((SCALE, SCALE, SCALE))
            bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        out_path = OUT_DIR / out_name
        bpy.ops.export_scene.gltf(
            filepath=str(out_path),
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_apply=True,
            export_materials="EXPORT",
            export_texcoords=True,
            export_normals=True,
        )
        stripped = _sanitize_glb_jpegs(out_path)
        mn2, mx2 = _world_bounds(keep)
        sz = mx2 - mn2
        tris = _tri_count(keep)
        print(f"EXPORT {out_name}: tris={tris} size_godot=({sz.x:.3f}, {sz.z:.3f}, {sz.y:.3f})m stripped_markers={stripped}")
        results.append({
            "file": f"assets/props_world/step6/{out_name}",
            "source": f"assets/props_env/env_modular_roads_pack.glb::{obj_names} (scaled {SCALE}x)",
            "tris": tris,
            "dimensions_m_godot": {"x": round(sz.x, 3), "y_up": round(sz.z, 3), "z_fwd": round(sz.y, 3)},
            "forward_axis": "+Z",
            "up_axis": "+Y",
            "grounded_y": 0.0,
            "license_note": "No license.txt alongside assets/props_env/env_modular_roads_pack.glb (unrecorded)",
        })
    return results


def _audit_source_road_signs() -> dict:
    """Record exact inspection metrics of assets/props_env/prop_road_signs.glb (read-only audit)."""
    src = SRC_DIR / "prop_road_signs.glb"
    _clear_scene()
    bpy.ops.import_scene.gltf(filepath=str(src))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    mn, mx = _world_bounds(meshes)
    sz = mx - mn
    tris = _tri_count(meshes)
    return {
        "source": "assets/props_env/prop_road_signs.glb",
        "meshes": len(meshes),
        "tris": tris,
        "raw_size_m": {"x": round(sz.x, 3), "y_depth": round(sz.y, 3), "z_up": round(sz.z, 3)},
        "note": "Tiny-scale 191-mesh display sheet (Clean/Dirty halves, 0.234m tall) with 2K textures; replaced at runtime by atlas-mapped 3.0m real-scale sign_*.glb posts using Step 6 Banana 3 textures to save ~20MB VRAM and ensure readable signage.",
        "license_note": "No license.txt alongside assets/props_env/prop_road_signs.glb (unrecorded)",
    }


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    atlas_json = TEX_DIR / "road_signs_atlas.json"
    atlas_png = TEX_DIR / "road_signs_atlas.png"
    pole_dir = TEX_DIR / "galvanized_sign_pole"
    if not atlas_json.exists() or not atlas_png.exists():
        raise SystemExit(f"Run build_step6_textures.py first (missing {atlas_json})")
    with open(atlas_json, "r", encoding="utf-8") as f:
        uv_map = json.load(f)

    manifest: dict = {
        "step": 6,
        "description": "Step 6 Road Details — optimized GLBs & provenance manifest",
        "source_audits": {},
        "assets": [],
    }
    manifest["source_audits"]["prop_road_signs"] = _audit_source_road_signs()

    sign_specs = [
        # (key, shape, width_m, height_m, pole_center_y_m)
        ("stop", "octagon", 0.78, 0.78, 2.45),
        ("yield", "triangle", 0.88, 0.78, 2.42),
        ("winding_road", "diamond", 0.76, 0.76, 2.45),
        ("ped_crossing", "diamond", 0.76, 0.76, 2.45),
        ("speed_limit_35", "rect", 0.62, 0.78, 2.45),
        ("palm_ave", "street_blade", 1.12, 0.35, 3.05),
    ]
    for key, shape, pw, ph, py in sign_specs:
        manifest["assets"].append(
            _build_sign_mesh(key, uv_map[key], shape, pw, ph, py, atlas_png, pole_dir)
        )

    manifest["assets"].extend(_export_env_road_sections())
    manifest["assets"].extend(_export_modular_roads())

    out_manifest = OUT_DIR / "step6_assets_manifest.json"
    with open(out_manifest, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print(f"MANIFEST WRITTEN: {out_manifest} ({len(manifest['assets'])} assets)")


if __name__ == "__main__":
    main()
