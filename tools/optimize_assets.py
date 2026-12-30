"""Reusable Blender 5.3 headless asset optimizer for Neon-theft-auto.

Usage:
  blender.exe --background --python tools/optimize_assets.py
  blender.exe --background --python tools/optimize_assets.py -- --mode=vehicles --only=mclaren_f1_1993
  blender.exe --background --python tools/optimize_assets.py -- --mode=wheels --limit=2
  blender.exe --background --python tools/optimize_assets.py -- --mode=sky
  blender.exe --background --python tools/optimize_assets.py -- --mode=all
"""

import json
import os
import sys
import tempfile
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
CATALOG_PATH = REPO_ROOT / "assets" / "vehicles" / "vehicle_catalog.json"
STOCK_WHEELS_DIR = REPO_ROOT / "assets" / "vehicles" / "wheels" / "stock"
SKY_FILES = [
    REPO_ROOT / "assets" / "textures" / "sky" / "coastal_day_4k.exr",
    REPO_ROOT / "assets" / "textures" / "sky" / "coastal_night_4k.exr",
]

VEHICLE_DECIMATE_TRIGGER_TRIS = 55000
VEHICLE_TARGET_TRIS = 38000
VEHICLE_MIN_RATIO = 0.03
VEHICLE_MAX_TEX = 1024
VEHICLE_BIG_TEX_TRIGGER_MB = 10.0

WHEEL_TRIGGER_MB = 2.0
WHEEL_TARGET_TRIS = 3500
WHEEL_MIN_RATIO = 0.04
WHEEL_MAX_TEX = 512

SKY_TARGET_W = 2048
SKY_TARGET_H = 1024

PROTECTED_KEYWORDS = (
    "glass", "window", "windo", "lamp", "light", "signal",
    "mirror", "plate", "brakelight", "taillight", "turn",
)


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    opts = {"mode": "all", "only": "", "limit": 0, "dry_run": False}
    for a in argv:
        if a.startswith("--mode="):
            opts["mode"] = a.split("=", 1)[1].strip().lower()
        elif a.startswith("--only="):
            opts["only"] = a.split("=", 1)[1].strip()
        elif a.startswith("--limit="):
            opts["limit"] = int(a.split("=", 1)[1].strip())
        elif a == "--dry-run":
            opts["dry_run"] = True
    return opts


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_mesh_objects():
    return [o for o in bpy.data.objects if o.type == "MESH" and o.data is not None]


def count_tris(mesh_objs):
    total = 0
    for o in mesh_objs:
        me = o.data
        total += sum(max(0, len(p.vertices) - 2) for p in me.polygons)
    return total


def obj_bbox(o):
    mn = Vector((1e18, 1e18, 1e18))
    mx = Vector((-1e18, -1e18, -1e18))
    mw = o.matrix_world
    for corner in o.bound_box:
        wc = mw @ Vector(corner)
        mn.x = min(mn.x, wc.x)
        mn.y = min(mn.y, wc.y)
        mn.z = min(mn.z, wc.z)
        mx.x = max(mx.x, wc.x)
        mx.y = max(mx.y, wc.y)
        mx.z = max(mx.z, wc.z)
    return mn, mx


def world_bbox(mesh_objs):
    mn = Vector((1e18, 1e18, 1e18))
    mx = Vector((-1e18, -1e18, -1e18))
    found = False
    for o in mesh_objs:
        omn, omx = obj_bbox(o)
        mn.x = min(mn.x, omn.x)
        mn.y = min(mn.y, omn.y)
        mn.z = min(mn.z, omn.z)
        mx.x = max(mx.x, omx.x)
        mx.y = max(mx.y, omx.y)
        mx.z = max(mx.z, omx.z)
        found = True
    if not found:
        return Vector((0, 0, 0)), Vector((0, 0, 0))
    return mn, mx


def bake_world_transforms_static(mesh_objs):
    for o in mesh_objs:
        if any(m.type == "ARMATURE" for m in o.modifiers):
            continue
        if o.data.shape_keys is not None:
            continue
        if o.data.users > 1:
            o.data = o.data.copy()
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
        if mw != Matrix.Identity(4):
            o.data.transform(mw)
            if mw.determinant() < 0.0:
                bm = bmesh.new()
                bm.from_mesh(o.data)
                bmesh.ops.reverse_faces(bm, faces=bm.faces)
                bm.to_mesh(o.data)
                bm.free()
            o.data.update()


def is_transparent_mat(mat):
    if mat is None:
        return False
    nm = mat.name.lower()
    if "glass" in nm or "window" in nm or "windo" in nm:
        return True
    if getattr(mat, "blend_method", "") == "BLEND":
        return True
    if mat.node_tree is not None:
        for n in mat.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                alpha_in = n.inputs.get("Alpha")
                if alpha_in is not None:
                    if alpha_in.is_linked:
                        return True
                    if float(alpha_in.default_value) < 0.99:
                        return True
                for trans_name in ("Transmission Weight", "Transmission"):
                    t_in = n.inputs.get(trans_name)
                    if t_in is not None and float(t_in.default_value) > 0.1:
                        return True
    return False


def is_transparent_obj(obj):
    if any(k in obj.name.lower() for k in ("glass", "window", "windo")):
        return True
    mats = [m for m in obj.data.materials if m is not None]
    if not mats:
        return False
    return all(is_transparent_mat(m) for m in mats)


def is_protected_detail(obj, tri_count):
    if tri_count > 1500:
        return False
    name_l = obj.name.lower()
    if any(k in name_l for k in PROTECTED_KEYWORDS):
        return True
    for m in obj.data.materials:
        if m is not None and any(k in m.name.lower() for k in PROTECTED_KEYWORDS):
            return True
    return False


def _strip_jpeg_icc(raw_bytes):
    """Strip APP2 ICC_PROFILE markers rejected by Godot 4.7 libjpeg-turbo."""
    if not raw_bytes.startswith(b"\xff\xd8"):
        return raw_bytes, 0
    out = bytearray(raw_bytes[:2])
    i = 2
    removed = 0
    while i + 4 <= len(raw_bytes):
        if raw_bytes[i] != 0xFF:
            out.extend(raw_bytes[i:])
            break
        m = raw_bytes[i : i + 2]
        if m == b"\xff\xda" or m == b"\xff\xd9":
            out.extend(raw_bytes[i:])
            break
        ln = int.from_bytes(raw_bytes[i + 2 : i + 4], "big")
        end = i + 2 + ln
        if end > len(raw_bytes):
            out.extend(raw_bytes[i:])
            break
        if m == b"\xff\xe2" and b"ICC_PROFILE" in raw_bytes[i + 4 : min(i + 20, end)]:
            removed += 1
        else:
            out.extend(raw_bytes[i:end])
        i = end
    return (bytes(out), removed) if removed else (raw_bytes, 0)


def _strip_glb_icc_profiles(glb_path):
    """Losslessly remove APP2 ICC_PROFILE markers from embedded JPEGs in a GLB."""
    import struct
    data = glb_path.read_bytes()
    if len(data) < 20 or data[:4] != b"glTF":
        return 0
    version, _ = struct.unpack_from("<II", data, 4)
    json_len, _ = struct.unpack_from("<II", data, 12)
    j = json.loads(data[20 : 20 + json_len].decode("utf-8"))
    bin_off = 20 + json_len
    if bin_off + 8 > len(data):
        return 0
    blen, btype = struct.unpack_from("<II", data, bin_off)
    if btype != 0x004E4942:
        return 0
    bin_data = data[bin_off + 8 : bin_off + 8 + blen]
    bvs = j.get("bufferViews", [])
    jpeg_bvs = {img["bufferView"] for img in j.get("images", []) if img.get("mimeType") == "image/jpeg" and "bufferView" in img}
    if not jpeg_bvs:
        return 0
    replacements = {}
    total_rem = 0
    for bv_idx in jpeg_bvs:
        bv = bvs[bv_idx]
        off = bv.get("byteOffset", 0)
        ln = bv["byteLength"]
        cleaned, rem = _strip_jpeg_icc(bin_data[off : off + ln])
        if rem:
            replacements[bv_idx] = cleaned
            total_rem += rem
    if not total_rem:
        return 0
    new_bin = bytearray(bin_data)
    for bv_idx, cleaned in replacements.items():
        while len(new_bin) % 4 != 0:
            new_bin.append(0)
        bvs[bv_idx]["byteOffset"] = len(new_bin)
        bvs[bv_idx]["byteLength"] = len(cleaned)
        new_bin.extend(cleaned)
    while len(new_bin) % 4 != 0:
        new_bin.append(0)
    if j.get("buffers"):
        j["buffers"][0]["byteLength"] = len(new_bin)
    json_bytes = json.dumps(j, separators=(",", ":")).encode("utf-8")
    while len(json_bytes) % 4 != 0:
        json_bytes += b" "
    total_len = 12 + 8 + len(json_bytes) + 8 + len(new_bin)
    out = bytearray()
    out.extend(struct.pack("<III", 0x46546C67, version, total_len))
    out.extend(struct.pack("<II", len(json_bytes), 0x4E4F534A))
    out.extend(json_bytes)
    out.extend(struct.pack("<II", len(new_bin), 0x004E4942))
    out.extend(new_bin)
    glb_path.write_bytes(out)
    return total_rem


def _save_and_repack_image(img, out_path, file_format, cs_name):
    img.filepath_raw = str(out_path)
    img.file_format = file_format
    img.save()
    out_p = Path(out_path)
    if not out_p.exists() or out_p.stat().st_size == 0:
        return False
    if file_format == "JPEG":
        cleaned, rem = _strip_jpeg_icc(out_p.read_bytes())
        if rem:
            out_p.write_bytes(cleaned)
    if img.packed_file is not None:
        img.unpack(method="REMOVE")
    img.filepath = str(out_path)
    img.reload()
    img.colorspace_settings.name = cs_name
    img.pack()
    return img.size[0] > 0 and img.size[1] > 0


def downscale_images(max_dim, tmp_dir):
    """Resize oversized embedded/file images and write clean temp files before glTF export."""
    resized = 0
    for idx, img in enumerate(list(bpy.data.images)):
        if img.source != "FILE":
            continue
        w, h = int(img.size[0]), int(img.size[1])
        if w <= 0 or h <= 0:
            continue
        if w <= max_dim and h <= max_dim:
            continue
        if w >= h:
            nw = max_dim
            nh = max(1, int(round(h * (max_dim / float(w)))))
        else:
            nh = max_dim
            nw = max(1, int(round(w * (max_dim / float(h)))))

        cs_name = img.colorspace_settings.name
        is_color = cs_name == "sRGB"
        orig_name = img.name
        img.scale(nw, nh)
        has_alpha = False
        try:
            # Fast numpy alpha check AFTER downscale (tiny buffer!)
            if is_color and img.channels >= 4:
                import numpy as np
                px = img.pixels
                n_floats = len(px)
                if n_floats > 0:
                    arr = np.empty(n_floats, dtype=np.float32)
                    px.foreach_get(arr)
                    has_alpha = bool((arr[3::4] < 0.99).any())
        except Exception:
            has_alpha = True
        use_jpg = is_color and not has_alpha
        ext = ".jpg" if use_jpg else ".png"
        fmt = "JPEG" if use_jpg else "PNG"
        out_path = Path(tmp_dir) / f"opt_tex_{idx}{ext}"
        try:
            # Preserve exact colorspace; write raw resized pixels via temp file
            scene = bpy.context.scene
            old_q = scene.render.image_settings.quality
            scene.render.image_settings.quality = 88
            ok = _save_and_repack_image(img, out_path, fmt, cs_name)
            scene.render.image_settings.quality = old_q
            if ok:
                resized += 1
            else:
                print(f"  [WARN] image repack failed for {orig_name} ({w}x{h}->{nw}x{nh})")
        except Exception as e:
            print(f"  [WARN] image scale failed for {orig_name} ({w}x{h}): {e}")
    return resized


def decimate_objects(mesh_objs, target_tris, min_ratio, protect_small=True):
    per_obj_tris = [(o, sum(max(0, len(p.vertices) - 2) for p in o.data.polygons)) for o in mesh_objs]
    total_before = sum(t for _, t in per_obj_tris)
    if total_before <= target_tris:
        return total_before, total_before

    protected_tris = 0
    dec_candidates = []
    for o, t in per_obj_tris:
        if t < 40:
            protected_tris += t
            continue
        if protect_small and is_protected_detail(o, t):
            protected_tris += t
            continue
        dec_candidates.append((o, t))

    # If protected details alone eat > 35% of budget, only protect glass/windows
    if protected_tris > int(target_tris * 0.35):
        protected_tris = 0
        dec_candidates = []
        for o, t in per_obj_tris:
            if t < 40 or (protect_small and is_transparent_obj(o) and t < 1500):
                protected_tris += t
            else:
                dec_candidates.append((o, t))

    dec_total = sum(t for _, t in dec_candidates)
    if dec_total <= 0:
        return total_before, total_before

    rem_budget = max(int(target_tris * 0.45), target_tris - protected_tris)
    base_ratio = max(min_ratio, min(1.0, rem_budget / float(dec_total)))

    for o, t in dec_candidates:
        if t < 120 or base_ratio >= 0.98:
            continue
        omn_b, omx_b = obj_bbox(o)
        backup_me = o.data.copy()
        mod = o.modifiers.new(name="OptDecimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = base_ratio
        mod.use_collapse_triangulate = True
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        reverted = False
        try:
            bpy.ops.object.modifier_apply(modifier=mod.name)
            bpy.context.view_layer.update()
            omn_a, omx_a = obj_bbox(o)
            # Revert if decimation caused a vertex spike expanding bbox by > 5cm
            expand = max(
                omn_b.x - omn_a.x, omn_b.y - omn_a.y, omn_b.z - omn_a.z,
                omx_a.x - omx_b.x, omx_a.y - omx_b.y, omx_a.z - omx_b.z,
            )
            if expand > 0.05 or len(o.data.polygons) == 0:
                reverted = True
        except Exception as e:
            print(f"  [WARN] decimate failed on {o.name}: {e}")
            if mod.name in o.modifiers:
                o.modifiers.remove(mod)
            reverted = True

        if reverted:
            old_me = o.data
            o.data = backup_me
            bpy.data.meshes.remove(old_me)
        else:
            bpy.data.meshes.remove(backup_me)

    total_after = count_tris(mesh_objs)
    return total_before, total_after


def join_group(objs, group_name):
    valid = [o for o in objs if o.name in bpy.data.objects and o.type == "MESH" and len(o.data.polygons) > 0]
    if not valid:
        return None
    if len(valid) == 1:
        valid[0].name = group_name
        return valid[0]
    bpy.ops.object.select_all(action="DESELECT")
    for o in valid:
        o.select_set(True)
    bpy.context.view_layer.objects.active = valid[0]
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = group_name
    return joined


def remove_empty_objects():
    for o in list(bpy.data.objects):
        if o.type in ("EMPTY", "CAMERA", "LIGHT"):
            if len(o.children) == 0:
                bpy.data.objects.remove(o, do_unlink=True)


def export_glb(tmp_path):
    bpy.ops.export_scene.gltf(
        filepath=str(tmp_path),
        export_format="GLB",
        export_image_format="AUTO",
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_yup=True,
        export_apply=False,
        export_cameras=False,
        export_lights=False,
        export_unused_images=False,
        export_unused_textures=False,
        export_image_quality=85,
    )


def optimize_glb(glb_path, target_tris, min_ratio, max_tex, do_decimate, split_transparent, dry_run=False):
    orig_mb = glb_path.stat().st_size / (1024.0 * 1024.0)
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=str(glb_path))
    # Baking world transforms and joining meshes would destroy the working
    # axle pivots and let the legacy loader attach a second set of tyres.
    if any(o.name in {"Wheel_F", "Wheel_R"} for o in bpy.context.scene.objects):
        print(f"  [SKIP] Embedded wheel assembly in {glb_path}")
        return None
    mesh_objs = get_mesh_objects()
    if not mesh_objs:
        print(f"  [SKIP] No meshes in {glb_path.name}")
        return None

    has_armature = any(any(m.type == "ARMATURE" for m in o.modifiers) for o in mesh_objs)
    if has_armature:
        print(f"  [SKIP] Skinned armature mesh in {glb_path.name}")
        return None

    tris_before = count_tris(mesh_objs)
    meshes_before = len(mesh_objs)
    mn_before, mx_before = world_bbox(mesh_objs)
    center_before = (mn_before + mx_before) * 0.5
    size_before = mx_before - mn_before

    if dry_run:
        return {
            "mb_before": orig_mb, "mb_after": orig_mb,
            "tris_before": tris_before, "tris_after": tris_before,
            "meshes_before": meshes_before, "meshes_after": meshes_before,
            "tex_resized": 0, "skipped": False,
        }

    bake_world_transforms_static(mesh_objs)

    if do_decimate and tris_before > target_tris:
        decimate_objects(mesh_objs, target_tris, min_ratio, protect_small=split_transparent)

    # Remove degenerate 0-face meshes before joining
    for o in list(mesh_objs):
        if o.name in bpy.data.objects and len(o.data.polygons) == 0:
            bpy.data.objects.remove(o, do_unlink=True)
    mesh_objs = get_mesh_objects()

    if split_transparent:
        trans_objs = [o for o in mesh_objs if is_transparent_obj(o)]
        opaque_objs = [o for o in mesh_objs if not is_transparent_obj(o)]
        if opaque_objs:
            join_group(opaque_objs, "Body_Opaque")
        if trans_objs:
            join_group(trans_objs, "Body_Transparent")
    else:
        join_group(mesh_objs, "WheelMesh")

    remove_empty_objects()

    with tempfile.TemporaryDirectory(prefix="nta_opt_") as tmp_dir:
        tex_resized = downscale_images(max_tex, tmp_dir)

        mesh_objs_after = get_mesh_objects()
        tris_after = count_tris(mesh_objs_after)
        meshes_after = len(mesh_objs_after)
        mn_after, mx_after = world_bbox(mesh_objs_after)
        center_after = (mn_after + mx_after) * 0.5
        size_after = mx_after - mn_after
        center_shift = (center_after - center_before).length
        size_shift = (size_after - size_before).length

        if tris_after <= 0 or (tris_before > 100 and tris_after < tris_before * 0.005):
            print(f"  [ABORT] {glb_path.name}: lost >99% geometry ({tris_before} -> {tris_after})")
            return None
        if center_shift > 0.08 or size_shift > 0.20:
            print(f"  [ABORT] {glb_path.name}: bbox shift too large (center={center_shift:.4f}m size={size_shift:.4f}m)")
            return None

        tmp_path = glb_path.with_suffix(".tmp.glb")
        if tmp_path.exists():
            tmp_path.unlink()
        export_glb(tmp_path)

    if not tmp_path.exists() or tmp_path.stat().st_size < 100:
        print(f"  [ABORT] {glb_path.name}: export failed or empty")
        if tmp_path.exists():
            tmp_path.unlink()
        return None

    _strip_glb_icc_profiles(tmp_path)
    new_mb = tmp_path.stat().st_size / (1024.0 * 1024.0)
    os.replace(str(tmp_path), str(glb_path))
    return {
        "mb_before": orig_mb, "mb_after": new_mb,
        "tris_before": tris_before, "tris_after": tris_after,
        "meshes_before": meshes_before, "meshes_after": meshes_after,
        "tex_resized": tex_resized, "center_shift": center_shift, "skipped": False,
    }


def optimize_vehicles(opts):
    with open(CATALOG_PATH, "r", encoding="utf-8") as f:
        catalog = json.load(f)

    vehicles = catalog.get("vehicles", [])
    done = 0
    changed_catalog = False
    print(f"=== VEHICLES ({len(vehicles)} in catalog) ===")
    for v in vehicles:
        vid = v.get("id", "")
        if opts["only"] and vid != opts["only"]:
            continue
        rel = v.get("body_glb", "").replace("res://", "")
        glb_path = REPO_ROOT / rel
        if not glb_path.exists():
            continue
        cat_tris = int(v.get("tri_count", 0))
        orig_mb = glb_path.stat().st_size / (1024.0 * 1024.0)
        needs_decimate = cat_tris > VEHICLE_DECIMATE_TRIGGER_TRIS
        needs_tex_only = (not needs_decimate) and (orig_mb > VEHICLE_BIG_TEX_TRIGGER_MB)
        if not opts["only"] and not needs_decimate and not needs_tex_only:
            continue
        if opts["limit"] and done >= opts["limit"]:
            break

        tag = "DECIMATE+TEX" if needs_decimate else "TEX-ONLY"
        print(f"[{tag}] {vid} (cat_tris={cat_tris:,}, {orig_mb:.2f} MB)...")
        res = optimize_glb(
            glb_path=glb_path,
            target_tris=VEHICLE_TARGET_TRIS,
            min_ratio=VEHICLE_MIN_RATIO,
            max_tex=VEHICLE_MAX_TEX,
            do_decimate=needs_decimate,
            split_transparent=True,
            dry_run=opts["dry_run"],
        )
        if res is None:
            print(f"  -> SKIPPED {vid}")
            continue
        print(
            f"  -> {vid}: {res['mb_before']:.2f}MB->{res['mb_after']:.2f}MB | "
            f"tris {res['tris_before']:,}->{res['tris_after']:,} | "
            f"meshes {res['meshes_before']}->{res['meshes_after']} | "
            f"tex_resized={res['tex_resized']} | shift={res.get('center_shift', 0.0):.4f}m"
        )
        if not opts["dry_run"] and (needs_decimate or res["tris_after"] != cat_tris):
            v["tri_count"] = int(res["tris_after"])
            changed_catalog = True
        done += 1

    if changed_catalog and not opts["dry_run"]:
        tmp_cat = CATALOG_PATH.with_suffix(".tmp.json")
        with open(tmp_cat, "w", encoding="utf-8") as f:
            json.dump(catalog, f, indent=2)
        os.replace(str(tmp_cat), str(CATALOG_PATH))
        print(f"Updated tri_count in {CATALOG_PATH.name}")


def optimize_wheels(opts):
    if not STOCK_WHEELS_DIR.exists():
        return
    all_wheels = sorted(STOCK_WHEELS_DIR.rglob("*.glb"))
    done = 0
    print(f"=== STOCK WHEELS ({len(all_wheels)} found) ===")
    for wp in all_wheels:
        if opts["only"] and opts["only"].replace("\\", "/") not in wp.as_posix():
            continue
        orig_mb = wp.stat().st_size / (1024.0 * 1024.0)
        if not opts["only"] and orig_mb <= WHEEL_TRIGGER_MB:
            continue
        if opts["limit"] and done >= opts["limit"]:
            break
        rel = wp.relative_to(REPO_ROOT)
        print(f"[WHEEL] {rel} ({orig_mb:.2f} MB)...")
        res = optimize_glb(
            glb_path=wp,
            target_tris=WHEEL_TARGET_TRIS,
            min_ratio=WHEEL_MIN_RATIO,
            max_tex=WHEEL_MAX_TEX,
            do_decimate=True,
            split_transparent=False,
            dry_run=opts["dry_run"],
        )
        if res is None:
            print(f"  -> SKIPPED {rel}")
            continue
        print(
            f"  -> {rel}: {res['mb_before']:.2f}MB->{res['mb_after']:.2f}MB | "
            f"tris {res['tris_before']:,}->{res['tris_after']:,} | "
            f"meshes {res['meshes_before']}->{res['meshes_after']} | "
            f"tex_resized={res['tex_resized']} | shift={res.get('center_shift', 0.0):.4f}m"
        )
        done += 1


def optimize_sky(opts):
    print("=== SKY EXRs ===")
    for p in SKY_FILES:
        if opts["only"] and opts["only"] not in p.name:
            continue
        if not p.exists():
            print(f"  [SKIP] Missing {p}")
            continue
        orig_mb = p.stat().st_size / (1024.0 * 1024.0)
        clear_scene()
        img = bpy.data.images.load(str(p), check_existing=False)
        w, h = img.size[0], img.size[1]
        if w <= SKY_TARGET_W and h <= SKY_TARGET_H:
            print(f"  [SKIP] {p.name} already {w}x{h} ({orig_mb:.2f} MB)")
            continue
        if opts["dry_run"]:
            print(f"  [DRY] {p.name}: {w}x{h} ({orig_mb:.2f} MB) -> {SKY_TARGET_W}x{SKY_TARGET_H}")
            continue

        # Preserve linear HDR float pixels
        img.scale(SKY_TARGET_W, SKY_TARGET_H)
        scene = bpy.context.scene
        scene.view_settings.view_transform = "Raw"
        scene.view_settings.look = "None"
        scene.view_settings.exposure = 0.0
        scene.view_settings.gamma = 1.0
        iset = scene.render.image_settings
        iset.file_format = "OPEN_EXR"
        iset.color_mode = "RGB"
        iset.color_depth = "16"
        iset.exr_codec = "ZIP"

        tmp_path = p.with_suffix(".tmp.exr")
        if tmp_path.exists():
            tmp_path.unlink()
        img.save_render(filepath=str(tmp_path), scene=scene)
        if not tmp_path.exists() or tmp_path.stat().st_size < 1000:
            print(f"  [ABORT] {p.name}: failed to write EXR")
            continue
        new_mb = tmp_path.stat().st_size / (1024.0 * 1024.0)
        os.replace(str(tmp_path), str(p))
        print(f"  -> {p.name}: {w}x{h} ({orig_mb:.2f} MB) -> {SKY_TARGET_W}x{SKY_TARGET_H} ({new_mb:.2f} MB) half-float ZIP")


def main():
    opts = parse_args()
    mode = opts["mode"]
    print(f"optimize_assets.py mode={mode} only={opts['only']!r} limit={opts['limit']} dry_run={opts['dry_run']}")
    if mode in ("all", "sky"):
        optimize_sky(opts)
    if mode in ("all", "vehicles"):
        optimize_vehicles(opts)
    if mode in ("all", "wheels"):
        optimize_wheels(opts)
    print("DONE optimize_assets.py")


if __name__ == "__main__":
    main()
