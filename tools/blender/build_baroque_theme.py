"""
v1.6-B — Blender Cycles "Sculpted Baroque" (Oymalı Barok) 3D Theme Generator.
Builds from scratch (100% original procedural bmesh + PBR shaders):
  1. assets/3d/themes/sculpted_baroque/sculpted_baroque_board.glb
     - 8x10 board matching arena_metrics.json exactly
     - Dark walnut frame + brushed gold Baroque corner scroll/medallion ornaments
     - Veined warm ivory marble & dark obsidian/slate marble tiles + 3-star inlays
  2. 6 custom sculpted Baroque chess piece .glb files:
     pawn.glb, rook.glb, knight.glb, bishop.glb, queen.glb, king.glb
     - Fluted & gently spiral-twisted baroque columns, relief collars, sharp Staunton-inspired silhouettes

Usage:
    blender --background --python tools/blender/build_baroque_theme.py
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Matrix

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import build_theme_variants as btv

PROJECT_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
BAROQUE_DIR = os.path.join(PROJECT_ROOT, "assets", "3d", "themes", "sculpted_baroque")

BOARD_W = btv.BOARD_W
BOARD_H = btv.BOARD_H
TILE_SIZE = btv.TILE_SIZE
TILE_GAP = btv.TILE_GAP
TILE_HEIGHT = btv.TILE_HEIGHT
POWER_STAR_COORDS = btv.POWER_STAR_COORDS
ALPHA_KING_COORD = btv.ALPHA_KING_COORD
BRAVO_KING_COORD = btv.BRAVO_KING_COORD


# ---------------------------------------------------------------------------
# Baroque Board Ornaments & Export
# ---------------------------------------------------------------------------

def create_baroque_corner_ornaments(col_board, mat_gold):
    """Creates sculpted brushed-gold Baroque corner scroll/medallion plates on the 4 frame corners."""
    mesh = bpy.data.meshes.new("Board_Baroque_Corners_Mesh")
    bm = bmesh.new()

    inner_x = (BOARD_W * TILE_SIZE) * 0.5 + 0.065
    inner_y = (BOARD_H * TILE_SIZE) * 0.5 + 0.065
    outer_x = inner_x + 0.56
    outer_y = inner_y + 0.56
    z0 = 0.022
    z1 = 0.036

    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            # L-shaped corner filigree bracket
            arm_len = 0.72
            arm_w = 0.14
            cx_h = sx * (outer_x - arm_len * 0.5 - 0.06)
            cy_h = sy * (outer_y - arm_w * 0.5 - 0.10)
            r1 = bmesh.ops.create_cube(bm, size=1.0)
            bmesh.ops.scale(bm, vec=(arm_len, arm_w, z1 - z0), verts=r1["verts"])
            bmesh.ops.translate(bm, vec=(cx_h, cy_h, (z0 + z1) * 0.5), verts=r1["verts"])

            cx_v = sx * (outer_x - arm_w * 0.5 - 0.10)
            cy_v = sy * (outer_y - arm_len * 0.5 - 0.06)
            r2 = bmesh.ops.create_cube(bm, size=1.0)
            bmesh.ops.scale(bm, vec=(arm_w, arm_len, z1 - z0), verts=r2["verts"])
            bmesh.ops.translate(bm, vec=(cx_v, cy_v, (z0 + z1) * 0.5), verts=r2["verts"])

            # Corner stepped baroque medallion boss
            med_x = sx * (outer_x - 0.24)
            med_y = sy * (outer_y - 0.24)
            bmesh.ops.create_cone(
                bm,
                cap_ends=True,
                cap_tris=False,
                segments=16,
                radius1=0.19,
                radius2=0.14,
                depth=0.022,
                matrix=Matrix.Translation((med_x, med_y, z0 + 0.011)),
            )
            bmesh.ops.create_cone(
                bm,
                cap_ends=True,
                cap_tris=False,
                segments=12,
                radius1=0.085,
                radius2=0.055,
                depth=0.018,
                matrix=Matrix.Translation((med_x, med_y, z0 + 0.026)),
            )

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new("Board_Baroque_Corners", mesh)
    obj.data.materials.append(mat_gold)
    btv.link_to_collection(obj, col_board)
    btv.add_bevel_modifier(obj, 0.004, segments=1)
    return obj


def build_baroque_board():
    print("\n[BaroqueBuilder] === Building sculpted_baroque_board.glb ===")
    bpy.ops.wm.read_factory_settings(use_empty=True)

    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"

    col_env = btv.get_or_create_collection("Environment")
    col_board = btv.get_or_create_collection("Board")
    col_inlays = btv.get_or_create_collection("Board_Inlays")

    materials = {
        "table": btv.make_table_material("#121012", "#1A171B"),
        "frame": btv.make_wood_material("Mat_Frame_BaroqueWalnut", "#29160D", "#422416", 0.34, 0.44, grain_scale=(1.5, 22.0, 2.0), bump_str=0.032),
        "trim": btv.make_scalar_material("Mat_Trim_BaroqueGold", "#DFB95E", metallic=0.92, roughness=0.24),
        "trim_dark_tile": btv.make_scalar_material("Mat_Trim_BaroqueGold_DarkTile", "#ECCB76", metallic=0.92, roughness=0.20),
        "bronze_2star": btv.make_scalar_material("Mat_2Star_Baroque", "#C49E4E", metallic=0.86, roughness=0.30),
        "tile_light": btv.make_marble_material("Mat_TileLight_BaroqueIvory", "#D1C1AA", "#E2D5BF", 0.40, 0.52, specular_ior=0.38, veined=True, vein_col="#9C8768"),
        "tile_dark": btv.make_marble_material("Mat_TileDark_BaroqueObsidian", "#1A1D26", "#272C38", 0.30, 0.42, specular_ior=0.46, veined=True, vein_col="#B8A98A"),
        "grout": btv.make_scalar_material("Mat_Grout_Baroque", "#121318", metallic=0.0, roughness=0.88),
        "king_alpha": btv.make_scalar_material("Mat_King_Alpha", "#2860B8", metallic=0.22, roughness=0.26),
        "king_bravo": btv.make_scalar_material("Mat_King_Bravo", "#A4283E", metallic=0.22, roughness=0.26),
    }

    table_obj = btv.create_studio_tabletop(col_env, materials["table"])

    btv.create_box(
        "Board_Grout_Bed",
        size_xyz=(BOARD_W * TILE_SIZE + 0.02, BOARD_H * TILE_SIZE + 0.02, 0.14),
        center_xyz=(0.0, 0.0, -0.09),
        mat=materials["grout"],
        col=col_board,
    )

    brass_w = 0.065
    btv.create_frame_ring(
        "Board_Brass_Trim",
        inner_w=BOARD_W * TILE_SIZE + 0.004,
        inner_h=BOARD_H * TILE_SIZE + 0.004,
        outer_w=BOARD_W * TILE_SIZE + brass_w * 2.0,
        outer_h=BOARD_H * TILE_SIZE + brass_w * 2.0,
        z_bot=-0.04,
        z_top=0.009,
        mat=materials["trim"],
        col=col_board,
        bevel_w=0.004,
    )

    walnut_w = 0.56
    inner_walnut_w = BOARD_W * TILE_SIZE + brass_w * 2.0
    inner_walnut_h = BOARD_H * TILE_SIZE + brass_w * 2.0
    frame_obj = btv.create_frame_ring(
        "Board_Walnut_Frame",
        inner_w=inner_walnut_w,
        inner_h=inner_walnut_h,
        outer_w=inner_walnut_w + walnut_w * 2.0,
        outer_h=inner_walnut_h + walnut_w * 2.0,
        z_bot=-0.18,
        z_top=0.022,
        mat=materials["frame"],
        col=col_board,
        bevel_w=0.024,
    )

    create_baroque_corner_ornaments(col_board, materials["trim"])

    tile_w = TILE_SIZE - TILE_GAP
    light_tiles = []
    dark_tiles = []
    inlays_2star = []

    for y in range(BOARD_H):
        for x in range(BOARD_W):
            cx, cy = btv.tile_world_xy(x, y)
            light = btv.is_light_tile(x, y)
            t_mat = materials["tile_light"] if light else materials["tile_dark"]
            t_obj = btv.create_box(
                f"Tile_{x}_{y}",
                size_xyz=(tile_w, tile_w, TILE_HEIGHT),
                center_xyz=(cx, cy, -TILE_HEIGHT * 0.5),
                mat=t_mat,
                col=col_board,
                bevel_w=0.005,
            )
            if light:
                light_tiles.append(t_obj)
            else:
                dark_tiles.append(t_obj)

            if (x, y) in POWER_STAR_COORDS:
                star_mat = materials["trim_dark_tile"] if not light else materials["trim"]
                ring_obj = btv.create_frame_ring(
                    f"Inlay_3Star_Frame_{x}_{y}",
                    inner_w=0.80,
                    inner_h=0.80,
                    outer_w=0.848,
                    outer_h=0.848,
                    z_bot=0.0,
                    z_top=0.0022,
                    mat=star_mat,
                    col=col_inlays,
                    bevel_w=0.001,
                )
                ring_obj.location = (cx, cy, 0.0)
                btv.create_star_inlay(
                    f"Inlay_3Star_Star_{x}_{y}",
                    cx=cx,
                    cy=cy,
                    r_outer=0.25,
                    r_inner=0.098,
                    z_bot=0.0,
                    z_top=0.0028,
                    mat=star_mat,
                    col=col_inlays,
                )
            elif (x, y) == ALPHA_KING_COORD:
                k_ring = btv.create_frame_ring(
                    "Inlay_King_Alpha",
                    inner_w=0.79,
                    inner_h=0.79,
                    outer_w=0.87,
                    outer_h=0.87,
                    z_bot=0.0,
                    z_top=0.0022,
                    mat=materials["king_alpha"],
                    col=col_inlays,
                    bevel_w=0.001,
                )
                k_ring.location = (cx, cy, 0.0)
            elif (x, y) == BRAVO_KING_COORD:
                k_ring = btv.create_frame_ring(
                    "Inlay_King_Bravo",
                    inner_w=0.79,
                    inner_h=0.79,
                    outer_w=0.87,
                    outer_h=0.87,
                    z_bot=0.0,
                    z_top=0.0022,
                    mat=materials["king_bravo"],
                    col=col_inlays,
                    bevel_w=0.001,
                )
                k_ring.location = (cx, cy, 0.0)
            elif not light or (x, y) in btv.CENTER_2STAR_COORDS:
                acc = btv.create_corner_accents_2star(f"Inlay_2Star_{x}_{y}", cx, cy, materials["bronze_2star"], col_inlays)
                inlays_2star.append(acc)

    btv.apply_all_modifiers_in_collections([col_env, col_board, col_inlays])

    tiles_light_obj = btv.apply_modifiers_and_join(light_tiles, "Board_Tiles_Light", col_board)
    tiles_dark_obj = btv.apply_modifiers_and_join(dark_tiles, "Board_Tiles_Dark", col_board)
    if inlays_2star:
        btv.apply_modifiers_and_join(inlays_2star, "Inlays_2Star_All", col_inlays)

    btv.bake_object_pbr(tiles_light_obj, "baroque_tiles_light", size_px=512, ao_strength=0.22, bake_normal=True, specular_ior=0.38)
    btv.bake_object_pbr(tiles_dark_obj, "baroque_tiles_dark", size_px=512, ao_strength=0.20, bake_normal=True, specular_ior=0.46)
    btv.bake_object_pbr(frame_obj, "baroque_frame", size_px=512, ao_strength=0.26, bake_normal=True, specular_ior=0.44)
    btv.bake_object_pbr(table_obj, "baroque_tabletop", size_px=256, ao_strength=0.0, bake_normal=False, specular_ior=0.24)

    os.makedirs(BAROQUE_DIR, exist_ok=True)
    out_glb = os.path.join(BAROQUE_DIR, "sculpted_baroque_board.glb")

    bpy.ops.object.select_all(action="DESELECT")
    for col in (col_env, col_board, col_inlays):
        for obj in col.objects:
            if obj.type == "MESH":
                obj.select_set(True)

    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
    )
    bpy.ops.object.select_all(action="DESELECT")
    print(f"[BaroqueBuilder] Exported {out_glb} ({os.path.getsize(out_glb)/1024.0:.1f} KB)")


# ---------------------------------------------------------------------------
# Sculpted Baroque Chess Pieces (6 Original Procedural Meshes)
# ---------------------------------------------------------------------------

def add_fluted_lathe(bm, profile: list, segments: int = 32, flute_freq: int = 12, flute_amp: float = 0.0, twist_rad: float = 0.0, flute_z_range: tuple = (0.10, 0.50)):
    """Revolves a (radius, z) profile with optional baroque fluting & spiral twist."""
    rings = []
    z_min, z_max = flute_z_range
    for r, z in profile:
        if r <= 1e-5:
            rings.append(("CAP", bm.verts.new((0.0, 0.0, z))))
            continue
        ring_verts = []
        # Smoothly fade fluting in/out over the column range
        flute_w = 0.0
        if flute_amp > 0.0 and z_min < z < z_max:
            t = (z - z_min) / max(1e-4, (z_max - z_min))
            flute_w = math.sin(t * math.pi)
        twist_offset = twist_rad * ((z - z_min) / max(1e-4, (z_max - z_min))) if z > z_min else 0.0
        for s in range(segments):
            ang = (s / segments) * 2.0 * math.pi
            mod_r = r + flute_amp * flute_w * math.cos(flute_freq * (ang - twist_offset))
            ring_verts.append(bm.verts.new((mod_r * math.cos(ang), mod_r * math.sin(ang), z)))
        rings.append(("RING", ring_verts))

    for idx in range(len(rings) - 1):
        t0, d0 = rings[idx]
        t1, d1 = rings[idx + 1]
        if t0 == "CAP" and t1 == "RING":
            for s in range(segments):
                ns = (s + 1) % segments
                bm.faces.new((d0, d1[ns], d1[s]))
        elif t0 == "RING" and t1 == "CAP":
            for s in range(segments):
                ns = (s + 1) % segments
                bm.faces.new((d0[s], d0[ns], d1))
        elif t0 == "RING" and t1 == "RING":
            for s in range(segments):
                ns = (s + 1) % segments
                bm.faces.new((d0[s], d0[ns], d1[ns], d1[s]))


def finalize_and_export_piece(bm, name: str):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(f"Baroque_{name}_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()

    obj = bpy.data.objects.new(f"Baroque_{name.capitalize()}", mesh)
    bpy.context.scene.collection.objects.link(obj)
    es = obj.modifiers.new("EdgeSplit", "EDGE_SPLIT")
    es.split_angle = math.radians(38.0)

    os.makedirs(BAROQUE_DIR, exist_ok=True)
    out_glb = os.path.join(BAROQUE_DIR, f"{name}.glb")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="NONE",
        export_normals=True,
    )
    print(f"[BaroqueBuilder] Exported {name}.glb ({len(mesh.vertices)} verts, {os.path.getsize(out_glb)/1024.0:.1f} KB)")


def build_baroque_pawn():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm = bmesh.new()
    profile = [
        (0.0, 0.0), (0.215, 0.0), (0.220, 0.035), (0.195, 0.065),
        (0.205, 0.085), (0.155, 0.115), (0.125, 0.200), (0.092, 0.310),
        (0.132, 0.335), (0.082, 0.365), (0.095, 0.415), (0.118, 0.475),
        (0.105, 0.525), (0.065, 0.560), (0.0, 0.580),
    ]
    add_fluted_lathe(bm, profile, segments=32, flute_freq=10, flute_amp=0.011, twist_rad=0.45, flute_z_range=(0.11, 0.32))
    finalize_and_export_piece(bm, "pawn")


def build_baroque_rook():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm = bmesh.new()
    profile = [
        (0.0, 0.0), (0.250, 0.0), (0.255, 0.042), (0.225, 0.078),
        (0.235, 0.105), (0.180, 0.135), (0.158, 0.260), (0.142, 0.410),
        (0.175, 0.440), (0.152, 0.465), (0.192, 0.525), (0.195, 0.585),
        (0.130, 0.585), (0.130, 0.540), (0.0, 0.540),
    ]
    add_fluted_lathe(bm, profile, segments=36, flute_freq=12, flute_amp=0.012, twist_rad=0.55, flute_z_range=(0.13, 0.43))

    # 6 sculpted baroque battlements (merlons) around the top rim
    num_merlons = 6
    for i in range(num_merlons):
        ang = (i / num_merlons) * 2.0 * math.pi
        r_mid = 0.165
        mx, my = r_mid * math.cos(ang), r_mid * math.sin(ang)
        res = bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=(0.068, 0.088, 0.098), verts=res["verts"])
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Vector((0, 0, 1)).rotation_difference(Vector((0, 0, 1))).to_matrix(), verts=res["verts"])
        # Rotate around Z by ang
        ca, sa = math.cos(ang), math.sin(ang)
        for v in res["verts"]:
            vx, vy = v.co.x, v.co.y
            v.co.x = vx * ca - vy * sa + mx
            v.co.y = vx * sa + vy * ca + my
            v.co.z += 0.630

    finalize_and_export_piece(bm, "rook")


def build_baroque_bishop():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm = bmesh.new()
    profile = [
        (0.0, 0.0), (0.245, 0.0), (0.250, 0.042), (0.220, 0.075),
        (0.230, 0.100), (0.168, 0.135), (0.140, 0.270), (0.102, 0.430),
        (0.155, 0.460), (0.096, 0.495), (0.142, 0.590), (0.148, 0.665),
        (0.108, 0.745), (0.048, 0.790), (0.064, 0.815), (0.036, 0.840), (0.0, 0.850),
    ]
    add_fluted_lathe(bm, profile, segments=32, flute_freq=12, flute_amp=0.012, twist_rad=0.60, flute_z_range=(0.13, 0.44))
    finalize_and_export_piece(bm, "bishop")


def build_baroque_queen():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm = bmesh.new()
    profile = [
        (0.0, 0.0), (0.280, 0.0), (0.285, 0.045), (0.252, 0.085),
        (0.264, 0.115), (0.192, 0.155), (0.158, 0.320), (0.115, 0.540),
        (0.175, 0.575), (0.110, 0.610), (0.145, 0.710), (0.205, 0.820),
        (0.155, 0.845), (0.105, 0.885), (0.055, 0.920), (0.065, 0.945), (0.0, 0.965),
    ]
    add_fluted_lathe(bm, profile, segments=36, flute_freq=14, flute_amp=0.013, twist_rad=0.70, flute_z_range=(0.15, 0.56))

    # 8 sculpted royal coronet pearls/spikes around Queen's crown
    for i in range(8):
        ang = (i / 8.0) * 2.0 * math.pi
        r_c = 0.185
        bmesh.ops.create_icosphere(
            bm,
            subdivisions=1,
            radius=0.036,
            matrix=Matrix.Translation((r_c * math.cos(ang), r_c * math.sin(ang), 0.855)),
        )

    finalize_and_export_piece(bm, "queen")


def build_baroque_king():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm = bmesh.new()
    profile = [
        (0.0, 0.0), (0.300, 0.0), (0.305, 0.048), (0.270, 0.090),
        (0.282, 0.125), (0.205, 0.165), (0.172, 0.360), (0.128, 0.600),
        (0.190, 0.635), (0.122, 0.670), (0.165, 0.725), (0.125, 0.760),
        (0.205, 0.890), (0.160, 0.935), (0.070, 0.965), (0.0, 0.975),
    ]
    add_fluted_lathe(bm, profile, segments=36, flute_freq=14, flute_amp=0.014, twist_rad=0.75, flute_z_range=(0.16, 0.62))

    # Sculpted imperial cross finial on King's crown
    r_v = bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(0.044, 0.044, 0.135), verts=r_v["verts"])
    bmesh.ops.translate(bm, vec=(0.0, 0.0, 1.032), verts=r_v["verts"])

    r_h = bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(0.118, 0.042, 0.040), verts=r_h["verts"])
    bmesh.ops.translate(bm, vec=(0.0, 0.0, 1.048), verts=r_h["verts"])

    finalize_and_export_piece(bm, "king")


def build_baroque_knight():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm = bmesh.new()
    # Fluted baroque pedestal base
    pedestal_profile = [
        (0.0, 0.0), (0.250, 0.0), (0.255, 0.042), (0.222, 0.078),
        (0.232, 0.105), (0.175, 0.140), (0.155, 0.235), (0.185, 0.265),
        (0.145, 0.295), (0.0, 0.305),
    ]
    add_fluted_lathe(bm, pedestal_profile, segments=32, flute_freq=12, flute_amp=0.011, twist_rad=0.35, flute_z_range=(0.13, 0.24))

    # Sculpted horse neck & head (facing +Y in Blender -> +Z in Godot Y-up)
    # Cross-section slices along (y, z, rx, ry, tilt_x)
    slices = [
        (0.00, 0.28, 0.145, 0.155),
        (-0.02, 0.37, 0.125, 0.145),
        (-0.04, 0.47, 0.108, 0.135),
        (-0.02, 0.57, 0.095, 0.128),
        (0.03, 0.65, 0.088, 0.122),
        (0.11, 0.64, 0.074, 0.100),
        (0.19, 0.59, 0.056, 0.072),
        (0.24, 0.55, 0.042, 0.052),
    ]
    segs = 18
    neck_rings = []
    for cy, cz, rx, ry in slices:
        ring = []
        for s in range(segs):
            ang = (s / segs) * 2.0 * math.pi
            # Pinch back crest for sculpted mane ridge
            px = rx * math.cos(ang)
            py = cy + ry * math.sin(ang)
            if math.sin(ang) < -0.5:
                py -= 0.022
            ring.append(bm.verts.new((px, py, cz)))
        neck_rings.append(ring)

    # Cap bottom & muzzle tip
    bot_c = bm.verts.new((0.0, 0.0, 0.28))
    tip_c = bm.verts.new((0.0, 0.255, 0.54))
    for s in range(segs):
        ns = (s + 1) % segs
        bm.faces.new((bot_c, neck_rings[0][ns], neck_rings[0][s]))
        bm.faces.new((neck_rings[-1][s], neck_rings[-1][ns], tip_c))
    for i in range(len(neck_rings) - 1):
        r0, r1 = neck_rings[i], neck_rings[i + 1]
        for s in range(segs):
            ns = (s + 1) % segs
            bm.faces.new((r0[s], r0[ns], r1[ns], r1[s]))

    # Two pointed ears + baroque crest ridge
    for sx in (-0.048, 0.048):
        bmesh.ops.create_cone(
            bm,
            cap_ends=True,
            cap_tris=False,
            segments=8,
            radius1=0.028,
            radius2=0.006,
            depth=0.095,
            matrix=Matrix.Translation((sx, 0.015, 0.725)),
        )

    # Ridged baroque mane spines along the back of the neck
    for mz, my in [(0.36, -0.155), (0.44, -0.175), (0.52, -0.160), (0.60, -0.115)]:
        res = bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=(0.036, 0.055, 0.052), verts=res["verts"])
        bmesh.ops.translate(bm, vec=(0.0, my, mz), verts=res["verts"])

    finalize_and_export_piece(bm, "knight")


def main():
    build_baroque_board()
    if "--board-only" in sys.argv:
        print("[BaroqueBuilder] Exported sculpted_baroque_board.glb (--board-only).")
        return
    build_baroque_pawn()
    build_baroque_rook()
    build_baroque_bishop()
    build_baroque_knight()
    build_baroque_queen()
    build_baroque_king()
    print("[BaroqueBuilder] All 7 Sculpted Baroque assets exported successfully.")


if __name__ == "__main__":
    main()
