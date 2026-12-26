"""Build decimated, real-scale, game-ready GLBs for Step 10 Hidden Locations.

Run headless:
    blender --background --python tools/hidden/build_step10_assets.py

Inputs (read-only originals, never overwritten):
    assets/buildings/building_abandoned_tunnel_road.glb   (392,594 tris raw)
    assets/buildings/building_shipwreck_hideout.glb       (253,029 tris raw)
    assets/buildings/scene_lakeside_exterior.glb          (849,963 tris raw)
    assets/buildings/step3/barn_restoration.glb           (14,000 tris — reused in-place, verified only)

Outputs (git-ignored binaries):
    assets/buildings/step10/abandoned_tunnel.glb
    assets/buildings/step10/shipwreck_hideout.glb
    assets/buildings/step10/lakeside_ruin.glb
"""
from __future__ import annotations

import json
import math
import os
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

REPO = Path(r"C:\Dev\Neon-theft-auto")
SRC_BUILDINGS = REPO / "assets" / "buildings"
TEX_STEP10 = REPO / "assets" / "textures" / "hidden_step10"
OUT_DIR = SRC_BUILDINGS / "step10"


def _clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _tri_count_objs(objs: list[bpy.types.Object]) -> int:
    deps = bpy.context.evaluated_depsgraph_get()
    total = 0
    for o in objs:
        if o.type != "MESH":
            continue
        ev = o.evaluated_get(deps)
        me = ev.to_mesh()
        total += sum(max(0, len(p.vertices) - 2) for p in me.polygons)
        ev.to_mesh_clear()
    return total


def _world_bbox_objs(objs: list[bpy.types.Object]) -> tuple[Vector, Vector]:
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        if o.type != "MESH" or len(o.data.vertices) == 0:
            continue
        mw = o.matrix_world
        for v in o.data.vertices:
            wc = mw @ v.co
            mn.x = min(mn.x, wc.x)
            mn.y = min(mn.y, wc.y)
            mn.z = min(mn.z, wc.z)
            mx.x = max(mx.x, wc.x)
            mx.y = max(mx.y, wc.y)
            mx.z = max(mx.z, wc.z)
    return mn, mx


def _downscale_images(max_dim: int = 1024) -> int:
    resized = 0
    for img in bpy.data.images:
        w, h = img.size[0], img.size[1]
        if w <= 0 or h <= 0:
            continue
        if max(w, h) > max_dim:
            scale = max_dim / float(max(w, h))
            nw = max(64, int(round(w * scale)))
            nh = max(64, int(round(h * scale)))
            img.scale(nw, nh)
            img.pack()
            resized += 1
    return resized


def _decimate_obj(obj: bpy.types.Object, target_tris: int) -> None:
    cur = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
    if cur <= target_tris or cur < 64:
        return
    mod = obj.modifiers.new("Decimate", type="DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = max(0.015, min(0.98, target_tris / float(cur)))
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def _crop_mesh_box(obj: bpy.types.Object, mn_xyz: tuple[float, float, float], mx_xyz: tuple[float, float, float]) -> int:
    """Keep only faces whose world-space center lies inside [mn_xyz, mx_xyz]. Returns remaining poly count."""
    mw = obj.matrix_world
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    to_del = []
    for f in bm.faces:
        c = mw @ f.calc_center_median()
        if not (mn_xyz[0] <= c.x <= mx_xyz[0] and mn_xyz[1] <= c.y <= mx_xyz[1] and mn_xyz[2] <= c.z <= mx_xyz[2]):
            to_del.append(f)
    if to_del:
        bmesh.ops.delete(bm, geom=to_del, context="FACES")
    loose_v = [v for v in bm.verts if not v.link_faces]
    if loose_v:
        bmesh.ops.delete(bm, geom=loose_v, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    return len(obj.data.polygons)


def _apply_world_transform_all(objs: list[bpy.types.Object]) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    if objs:
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def _make_pbr_mat(name: str, sub_dir: str, rough_val: float = 0.78, metal_val: float = 0.0, normal_str: float = 0.75) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    d = TEX_STEP10 / sub_dir
    alb = d / "albedo.png"
    rgh = d / "roughness.png"
    nrm = d / "normal.png"
    if alb.exists():
        tc = nt.nodes.new("ShaderNodeTexImage")
        tc.image = bpy.data.images.load(str(alb), check_existing=True)
        tc.image.colorspace_settings.name = "sRGB"
        nt.links.new(tc.outputs["Color"], bsdf.inputs["Base Color"])
    if rgh.exists():
        tr = nt.nodes.new("ShaderNodeTexImage")
        tr.image = bpy.data.images.load(str(rgh), check_existing=True)
        tr.image.colorspace_settings.name = "Non-Color"
        nt.links.new(tr.outputs["Color"], bsdf.inputs["Roughness"])
    else:
        bsdf.inputs["Roughness"].default_value = rough_val
    if nrm.exists():
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = bpy.data.images.load(str(nrm), check_existing=True)
        tn.image.colorspace_settings.name = "Non-Color"
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = normal_str
        nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Metallic"].default_value = metal_val
    return mat


def _set_material_roughness_clamp(rough_min: float = 0.58) -> None:
    """Keep photogrammetry/legacy baseColor materials grounded without plastic sheen."""
    for m in bpy.data.materials:
        if not m.use_nodes:
            continue
        for n in m.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                if not n.inputs["Roughness"].is_linked:
                    n.inputs["Roughness"].default_value = max(rough_min, n.inputs["Roughness"].default_value)


def _strip_jpeg_app_markers(data: bytes) -> tuple[bytes, int]:
    """Strip APP1..APP15 (incl. APP2 ICC profile rejected by Godot 4.7 libjpeg-turbo) & COM segments."""
    if len(data) < 4 or data[0:2] != b"\xff\xd8":
        return data, 0
    out = bytearray(b"\xff\xd8")
    i = 2
    stripped = 0
    n = len(data)
    while i < n:
        if data[i] != 0xFF:
            out.extend(data[i:])
            break
        while i < n and data[i] == 0xFF:
            i += 1
        if i >= n:
            break
        marker = data[i]
        i += 1
        if marker == 0xD9:  # EOI
            out.extend(b"\xff\xd9")
            break
        if marker == 0xDA:  # SOS: copy header + entropy-coded scan to EOI
            if i + 2 > n:
                break
            seg_len = int.from_bytes(data[i:i + 2], "big")
            out.extend(bytes([0xFF, marker]))
            out.extend(data[i:])
            break
        if marker in (0x01,) or 0xD0 <= marker <= 0xD7:
            out.extend(bytes([0xFF, marker]))
            continue
        if i + 2 > n:
            break
        seg_len = int.from_bytes(data[i:i + 2], "big")
        if 0xE1 <= marker <= 0xEF or marker == 0xFE:
            stripped += 1
            i += seg_len
            continue
        out.extend(bytes([0xFF, marker]))
        out.extend(data[i:i + seg_len])
        i += seg_len
    return bytes(out), stripped


def _strip_glb_jpeg_metadata(glb_path: Path) -> tuple[int, int]:
    """Rewrite a GLB in-place stripping APP1..APP15/COM markers from embedded JPEGs (4-byte aligned)."""
    import struct

    raw = glb_path.read_bytes()
    if raw[:4] != b"glTF":
        raise RuntimeError(f"Not a GLB file: {glb_path}")
    version, _total_len = struct.unpack_from("<II", raw, 4)
    pos = 12
    json_bytes = b""
    bin_bytes = b""
    while pos < len(raw):
        clen, ctype = struct.unpack_from("<II", raw, pos)
        cdata = raw[pos + 8:pos + 8 + clen]
        if ctype == 0x4E4F534A:  # JSON
            json_bytes = cdata
        elif ctype == 0x004E4942:  # BIN
            bin_bytes = cdata
        pos += 8 + clen

    gltf = json.loads(json_bytes.decode("utf-8").rstrip(" \x00"))
    bvs = gltf.get("bufferViews", [])
    imgs = gltf.get("images", [])
    jpg_bv_indices = {
        img["bufferView"]
        for img in imgs
        if img.get("mimeType") == "image/jpeg" and "bufferView" in img
    }
    if not jpg_bv_indices:
        return 0, 0

    new_bin = bytearray()
    total_stripped = 0
    touched_imgs = 0
    for idx, bv in enumerate(bvs):
        boff = int(bv.get("byteOffset", 0))
        blen = int(bv["byteLength"])
        chunk = bin_bytes[boff:boff + blen]
        if idx in jpg_bv_indices:
            clean, st = _strip_jpeg_app_markers(chunk)
            if st > 0:
                total_stripped += st
                touched_imgs += 1
            chunk = clean
        # Align each bufferView to 4 bytes
        pad = (-len(new_bin)) % 4
        if pad:
            new_bin.extend(b"\x00" * pad)
        bv["byteOffset"] = len(new_bin)
        bv["byteLength"] = len(chunk)
        new_bin.extend(chunk)
    tail_pad = (-len(new_bin)) % 4
    if tail_pad:
        new_bin.extend(b"\x00" * tail_pad)

    if gltf.get("buffers"):
        gltf["buffers"][0]["byteLength"] = len(new_bin)

    new_json = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    j_pad = (-len(new_json)) % 4
    if j_pad:
        new_json += b" " * j_pad

    total_len = 12 + 8 + len(new_json) + 8 + len(new_bin)
    out = bytearray()
    out.extend(struct.pack("<4sII", b"glTF", version, total_len))
    out.extend(struct.pack("<II", len(new_json), 0x4E4F534A))
    out.extend(new_json)
    out.extend(struct.pack("<II", len(new_bin), 0x004E4942))
    out.extend(new_bin)
    glb_path.write_bytes(bytes(out))
    return touched_imgs, total_stripped


def _remove_unused_materials_and_images() -> None:
    used_mats = set()
    for o in bpy.data.objects:
        if o.type == "MESH":
            for slot in o.material_slots:
                if slot.material:
                    used_mats.add(slot.material)
    for m in list(bpy.data.materials):
        if m not in used_mats:
            bpy.data.materials.remove(m)
    used_imgs = set()
    for m in bpy.data.materials:
        if m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image:
                    used_imgs.add(n.image)
    for img in list(bpy.data.images):
        if img not in used_imgs:
            bpy.data.images.remove(img)


def build_abandoned_tunnel() -> dict:
    """Keep the snow-free +Y stone arch portal + retaining walls + ~36m dark interior tube.

    Real-scale target: arch portal ~24m wide (incl. embankments), ~11.5m tall, ~42m deep.
    Portal faces Blender -Y (glTF +Z) so placing at yaw points the tunnel mouth cleanly outward.
    """
    _clear_scene()
    src = SRC_BUILDINGS / "building_abandoned_tunnel_road.glb"
    bpy.ops.import_scene.gltf(filepath=str(src))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    tris_raw = _tri_count_objs(meshes)
    _apply_world_transform_all(meshes)

    # Crop to the clean, snow-free +Y portal + ~0.72 raw depth behind it (1.36 .. 2.09).
    y_min_keep = 1.36
    kept: list[bpy.types.Object] = []
    for o in list(meshes):
        rem = _crop_mesh_box(o, (-10.0, y_min_keep, -10.0), (10.0, 2.20, 10.0))
        if rem == 0:
            bpy.data.objects.remove(o, do_unlink=True)
        else:
            kept.append(o)

    # Rotate 180 deg around Z so the +Y stone portal faces Blender -Y (glTF +Z).
    rot_m = Matrix.Rotation(math.pi, 4, "Z")
    for o in kept:
        o.data.transform(rot_m)

    # Rescale uniformly so raw height 0.191 -> ~11.5m (roadway width ~8.5m, portal span ~24m).
    scale_f = 60.0
    for o in kept:
        o.data.transform(Matrix.Scale(scale_f, 4))
        o.data.update()

    mn, mx = _world_bbox_objs(kept)
    # Measure inside road floor near the portal entrance (front quarter along Y).
    front_y = mn.y
    floor_zs = []
    for o in kept:
        for v in o.data.vertices:
            if front_y + 8.0 < v.co.y < front_y + 24.0 and abs(v.co.x) < 2.5:
                floor_zs.append(v.co.z)
    if floor_zs:
        floor_zs.sort()
        road_z = floor_zs[min(len(floor_zs) - 1, max(0, int(len(floor_zs) * 0.15)))]
    else:
        road_z = mn.z + 1.0
    center_x = (mn.x + mx.x) * 0.5
    # Put portal approach edge at glTF +Z=12m (Blender -Y=-12m), stone portal ~glTF Z=0, tube back ~Z=-31m.
    shift = Vector((-center_x, -front_y - 12.0, -road_z))
    for o in kept:
        o.data.transform(Matrix.Translation(shift))
        o.data.update()

    # Join all UDIM sub-meshes and weld seam vertices BEFORE decimating so UDIM boundaries
    # stay 100% watertight with zero cracks across the roadway, arch, and embankments!
    bpy.ops.object.select_all(action="DESELECT")
    for o in kept:
        o.select_set(True)
    bpy.context.view_layer.objects.active = kept[0]
    if len(kept) > 1:
        bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = "AbandonedTunnelMesh"
    bm = bmesh.new()
    bm.from_mesh(joined.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.04)

    # Strip outer photogrammetry dirt embankments and all baked dead-stick tree trunks/branches,
    # keeping ONLY the stone masonry portal (Blender Y ~ 8..11, Z <= 5.48), sloped stone wing
    # retaining walls (Y ~ -3..8, |X| <= 5.45), front roadway, and 31m dark interior bore.
    def _outside_masonry_envelope(co: Vector) -> bool:
        if abs(co.x) > 5.55 or co.z > 5.50 or co.y < -2.60:
            return True
        # Strip scanned roadway rubble & floor mounds so our clean concrete roadway is 100% clear
        if co.y < 7.60 and abs(co.x) < 3.30 and co.z < 2.20:
            return True
        if co.y >= 7.60 and abs(co.x) < 1.78 and co.z < 1.10:
            return True
        if co.y < 8.15:
            wing_cap_z = max(0.82, 0.82 + (co.y + 3.2) * 0.415)
            if co.z > wing_cap_z:
                return True
        elif co.y > 12.2:
            if abs(co.x) > 4.20 or co.z > 4.60:
                return True
        return False

    del_faces = [
        f for f in bm.faces
        if all(_outside_masonry_envelope(v.co) for v in f.verts)
        or any(abs(v.co.x) > 5.85 or v.co.z > 5.68 or v.co.y < -2.80 for v in f.verts)
        or any((v.co.y < 7.40 and abs(v.co.x) < 3.10 and v.co.z < 2.00) for v in f.verts)
        or any((v.co.y >= 7.40 and abs(v.co.x) < 1.62 and v.co.z < 0.95) for v in f.verts)
    ]
    if del_faces:
        bmesh.ops.delete(bm, geom=del_faces, context="FACES")
    loose_verts = [v for v in bm.verts if len(v.link_faces) == 0]
    if loose_verts:
        bmesh.ops.delete(bm, geom=loose_verts, context="VERTS")

    bm.to_mesh(joined.data)
    bm.free()
    joined.data.update()
    kept = [joined]

    # Decimate the welded masonry-only mesh smoothly toward ~18,000 tris (keeps portal stonework sharp).
    tris_cropped = _tri_count_objs(kept)
    target_total = 18000
    if tris_cropped > target_total:
        _decimate_obj(joined, target_total)

    # Add a dark concrete interior back-wall cap at the far end of the tube so no daylight leaks through.
    mn2, mx2 = _world_bbox_objs(kept)
    cap_y = mx2.y - 1.5
    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(0.0, cap_y, 2.1))
    cap = bpy.context.active_object
    cap.name = "TunnelInteriorCap"
    cap.scale = (8.4, 5.2, 1.0)
    cap.rotation_euler = (math.pi * 0.5, 0.0, 0.0)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    dark_mat = bpy.data.materials.new("TunnelDarkCap")
    dark_mat.use_nodes = True
    bsdf = dark_mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (0.025, 0.028, 0.030, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.96
    cap.data.materials.append(dark_mat)
    kept.append(cap)

    _set_material_roughness_clamp(0.65)
    for m in bpy.data.materials:
        m.use_backface_culling = False
    _remove_unused_materials_and_images()
    resized = _downscale_images(1024)

    tris_out = _tri_count_objs(kept)
    mn_f, mx_f = _world_bbox_objs(kept)
    sz_f = mx_f - mn_f

    out_path = OUT_DIR / "abandoned_tunnel.glb"
    bpy.ops.object.select_all(action="DESELECT")
    for o in kept:
        o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        use_selection=True,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_image_format="JPEG",
        export_jpeg_quality=86,
    )
    _strip_glb_jpeg_metadata(out_path)
    info = {
        "asset": "abandoned_tunnel.glb",
        "source": "building_abandoned_tunnel_road.glb",
        "tris_raw": tris_raw,
        "tris_cropped": tris_cropped,
        "tris_out": tris_out,
        "size_m_blender_xyz": [round(v, 2) for v in sz_f],
        "size_m_godot_xyz": [round(sz_f.x, 2), round(sz_f.z, 2), round(sz_f.y, 2)],
        "bbox_min_godot": [round(mn_f.x, 2), round(mn_f.z, 2), round(-mx_f.y, 2)],
        "bbox_max_godot": [round(mx_f.x, 2), round(mx_f.z, 2), round(-mn_f.y, 2)],
        "textures_downscaled_to_1024": resized,
        "file_mb": round(out_path.stat().st_size / (1024 * 1024), 2),
    }
    print("TUNNEL:", json.dumps(info))
    return info


def build_shipwreck_hideout() -> dict:
    """Decimate & rescale the wooden shipwreck deckhouse hideout to real human scale (~13.2 x 12.7 x 8.5m)."""
    _clear_scene()
    src = SRC_BUILDINGS / "building_shipwreck_hideout.glb"
    bpy.ops.import_scene.gltf(filepath=str(src))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    tris_raw = _tri_count_objs(meshes)
    _apply_world_transform_all(meshes)

    scale_f = 6.0
    for o in meshes:
        o.data.transform(Matrix.Scale(scale_f, 4))
        o.data.update()

    # Center XY, place lowest plank deck at Z=0 (glTF Y=0).
    mn, mx = _world_bbox_objs(meshes)
    shift = Vector((-(mn.x + mx.x) * 0.5, -(mn.y + mx.y) * 0.5, -mn.z))
    for o in meshes:
        o.data.transform(Matrix.Translation(shift))
        o.data.update()

    # Proportional decimation toward ~26,000 tris while sparing low-poly sail/plank meshes.
    target_total = 26000
    heavy = [o for o in meshes if sum(max(0, len(p.vertices) - 2) for p in o.data.polygons) > 1500]
    light_tris = sum(sum(max(0, len(p.vertices) - 2) for p in o.data.polygons) for o in meshes if o not in heavy)
    heavy_tris = sum(sum(max(0, len(p.vertices) - 2) for p in o.data.polygons) for o in heavy)
    budget = max(8000, target_total - light_tris)
    if heavy_tris > budget:
        ratio = budget / float(heavy_tris)
        for o in heavy:
            cur = sum(max(0, len(p.vertices) - 2) for p in o.data.polygons)
            _decimate_obj(o, max(400, int(round(cur * ratio))))

    _set_material_roughness_clamp(0.72)
    _remove_unused_materials_and_images()
    resized = _downscale_images(1024)

    tris_out = _tri_count_objs(meshes)
    mn_f, mx_f = _world_bbox_objs(meshes)
    sz_f = mx_f - mn_f

    out_path = OUT_DIR / "shipwreck_hideout.glb"
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        use_selection=True,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_image_format="JPEG",
        export_jpeg_quality=86,
    )
    _strip_glb_jpeg_metadata(out_path)
    info = {
        "asset": "shipwreck_hideout.glb",
        "source": "building_shipwreck_hideout.glb",
        "tris_raw": tris_raw,
        "tris_out": tris_out,
        "size_m_blender_xyz": [round(v, 2) for v in sz_f],
        "size_m_godot_xyz": [round(sz_f.x, 2), round(sz_f.z, 2), round(sz_f.y, 2)],
        "bbox_min_godot": [round(mn_f.x, 2), round(mn_f.z, 2), round(-mx_f.y, 2)],
        "bbox_max_godot": [round(mx_f.x, 2), round(mx_f.z, 2), round(-mn_f.y, 2)],
        "textures_downscaled_to_1024": resized,
        "file_mb": round(out_path.stat().st_size / (1024 * 1024), 2),
    }
    print("SHIPWRECK:", json.dumps(info))
    return info


def build_lakeside_ruin() -> dict:
    """Extract the clean hero stone ruin, driftwood log, and wooden rowboat as separate grounded GLBs.

    Drops the opaque blue-sky-card trees, snowy alpine backdrop, skydome, duplicate water planes,
    and scattered floating Icosphere boulders (Step 10 places clean grounded shore boulders individually
    at exact terrain height in GDScript so nothing ever floats or shows zebra UVs).
    """
    _clear_scene()
    src = SRC_BUILDINGS / "scene_lakeside_exterior.glb"
    bpy.ops.import_scene.gltf(filepath=str(src))
    all_meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    tris_raw = _tri_count_objs(all_meshes)
    _apply_world_transform_all(all_meshes)

    scale_f = 115.0
    ruin_objs = [o for o in all_meshes if o.name in ("Cube_0", "Cube_1")]
    boat_objs = [o for o in all_meshes if o.name.startswith("barque") or o.name == "Cube.003_0"]
    log_objs = [o for o in all_meshes if o.name == "Plane.008_0"]

    for o in list(all_meshes):
        if o not in ruin_objs and o not in boat_objs and o not in log_objs:
            bpy.data.objects.remove(o, do_unlink=True)

    _set_material_roughness_clamp(0.80)
    _remove_unused_materials_and_images()
    resized = _downscale_images(1024)

    def _export_group(objs: list[bpy.types.Object], out_name: str, extra_scale: float = 1.0, dec_to: int = 0) -> dict:
        mn, mx = _world_bbox_objs(objs)
        origin = Vector(((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mn.z))
        s = scale_f * extra_scale
        for o in objs:
            o.data.transform(Matrix.Translation(-origin))
            o.data.transform(Matrix.Scale(s, 4))
            o.data.update()
            if dec_to > 0:
                cur = sum(max(0, len(p.vertices) - 2) for p in o.data.polygons)
                if cur > dec_to:
                    _decimate_obj(o, dec_to)
        mn2, mx2 = _world_bbox_objs(objs)
        sz2 = mx2 - mn2
        out_path = OUT_DIR / out_name
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.ops.export_scene.gltf(
            filepath=str(out_path),
            use_selection=True,
            export_format="GLB",
            export_yup=True,
            export_apply=True,
            export_image_format="JPEG",
            export_jpeg_quality=86,
        )
        _strip_glb_jpeg_metadata(out_path)
        return {
            "asset": out_name,
            "tris": _tri_count_objs(objs),
            "size_m_godot_xyz": [round(sz2.x, 2), round(sz2.z, 2), round(sz2.y, 2)],
            "bbox_min_godot": [round(mn2.x, 2), round(mn2.z, 2), round(-mx2.y, 2)],
            "file_mb": round(out_path.stat().st_size / (1024 * 1024), 2),
        }

    # Export each piece centered at its own base (y=0) so GDScript grounds each one exactly!
    ruin_info = _export_group(ruin_objs, "lakeside_ruin.glb", 1.0, 0)
    boat_info = _export_group(boat_objs, "lakeside_rowboat.glb", 1.15, 1200) if boat_objs else {}
    log_info = _export_group(log_objs, "lakeside_driftwood.glb", 0.90, 2200) if log_objs else {}

    info = {
        "asset": "lakeside_ruin.glb (+ rowboat & driftwood)",
        "source": "scene_lakeside_exterior.glb",
        "tris_raw": tris_raw,
        "tris_out": ruin_info["tris"] + boat_info.get("tris", 0) + log_info.get("tris", 0),
        "ruin": ruin_info,
        "rowboat": boat_info,
        "driftwood": log_info,
        "textures_downscaled_to_1024": resized,
        "file_mb": ruin_info["file_mb"],
    }
    print("LAKESIDE:", json.dumps(info))
    return info


def verify_barn() -> dict:
    _clear_scene()
    src = SRC_BUILDINGS / "step3" / "barn_restoration.glb"
    if not src.exists():
        raise FileNotFoundError(f"Missing reused barn GLB: {src}")
    bpy.ops.import_scene.gltf(filepath=str(src))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    tris = _tri_count_objs(meshes)
    mn, mx = _world_bbox_objs(meshes)
    sz = mx - mn
    info = {
        "asset": "step3/barn_restoration.glb (reused in-place)",
        "tris": tris,
        "size_m_godot_xyz": [round(sz.x, 2), round(sz.z, 2), round(sz.y, 2)],
        "bbox_min_godot": [round(mn.x, 2), round(mn.z, 2), round(-mx.y, 2)],
        "bbox_max_godot": [round(mx.x, 2), round(mx.z, 2), round(-mn.y, 2)],
    }
    print("BARN:", json.dumps(info))
    return info


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    only_tunnel = "--only-tunnel" in sys.argv
    report_path = OUT_DIR / "step10_asset_report.json"
    if only_tunnel and report_path.exists():
        with open(report_path, "r", encoding="utf-8") as f:
            report = json.load(f)
        report["abandoned_tunnel"] = build_abandoned_tunnel()
    else:
        report = {
            "abandoned_tunnel": build_abandoned_tunnel(),
            "shipwreck_hideout": build_shipwreck_hideout(),
            "lakeside_ruin": build_lakeside_ruin(),
            "restored_barn": verify_barn(),
        }
    with open(report_path, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)
    print(f"REPORT: {report_path}")
    print("DONE STEP 10 BLENDER ASSETS.")


if __name__ == "__main__":
    main()
