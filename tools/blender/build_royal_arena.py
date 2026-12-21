"""
v1.4-A — Blender Cycles "Royal Arena" Chess Scene Builder & Preview Renderer.
Builds a museum-grade, eye-friendly luxury 8x10 Chess Conquest arena using
the existing Poly Haven CC0 Staunton GLB pieces and studio HDRI, saves
tools/blender/royal_arena.blend, and renders 3 Cycles preview PNGs into
tools/blender/previews/.

Usage:
    blender --background --python tools/blender/build_royal_arena.py
"""

import json
import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
PIECES_DIR = os.path.join(PROJECT_ROOT, "assets", "3d", "pieces")
HDRI_PATH = os.path.join(PROJECT_ROOT, "assets", "3d", "env", "studio_small_09_1k.hdr")
ARENA_DIR = os.path.join(PROJECT_ROOT, "assets", "3d", "arena")
GLB_OUT = os.path.join(ARENA_DIR, "royal_arena_board.glb")
METRICS_OUT = os.path.join(ARENA_DIR, "arena_metrics.json")
BLEND_OUT = os.path.join(SCRIPT_DIR, "royal_arena.blend")
PREVIEWS_DIR = os.path.join(SCRIPT_DIR, "previews")

BOARD_W = 8
BOARD_H = 10
TILE_SIZE = 1.0
TILE_GAP = 0.008  # 0.992 tile width -> ~0.004 bevel/grout per edge
TILE_HEIGHT = 0.08

# Exact game coordinates from scripts/core/game_types.gd & board_state.gd
POWER_STAR_COORDS = {(2, 4), (4, 5), (6, 5)}
ALPHA_KING_COORD = (4, 0)
BRAVO_KING_COORD = (4, 9)

# Showcase layout: back row (Q/B/K/R) + central showcase pieces near 3-star & 2-star tiles
SHOWCASE_PIECES = [
    # Alpha (y = 0, facing +Y)
    ("knight", "alpha", (0, 0), 0.0),
    ("bishop", "alpha", (2, 0), 0.0),
    ("king", "alpha", (4, 0), 0.0),
    ("rook", "alpha", (7, 0), 0.0),
    ("queen", "alpha", (3, 4), 0.0),
    ("knight", "alpha", (5, 3), 0.0),
    # Bravo (y = 9, facing -Y)
    ("knight", "bravo", (0, 9), math.pi),
    ("bishop", "bravo", (2, 9), math.pi),
    ("king", "bravo", (4, 9), math.pi),
    ("rook", "bravo", (7, 9), math.pi),
    ("queen", "bravo", (4, 6), math.pi),
    ("bishop", "bravo", (3, 5), math.pi),
]


def hex_to_linear(hex_str: str) -> tuple:
    h = hex_str.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))

    def srgb_to_lin(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return (srgb_to_lin(r), srgb_to_lin(g), srgb_to_lin(b), 1.0)


def tile_world_xy(x: int, y: int) -> tuple:
    return ((x - (BOARD_W - 1) * 0.5) * TILE_SIZE, (y - (BOARD_H - 1) * 0.5) * TILE_SIZE)


def is_light_tile(x: int, y: int) -> bool:
    return (x + y) % 2 == 1


def get_or_create_collection(name: str, parent=None):
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    if parent is None:
        bpy.context.scene.collection.children.link(col)
    else:
        parent.children.link(col)
    return col


def link_to_collection(obj, col):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)


def set_bsdf_input(bsdf, name: str, value):
    if name in bsdf.inputs:
        bsdf.inputs[name].default_value = value


# ---------------------------------------------------------------------------
# Procedural Luxury Materials (Eye-friendly, zero pure-white/pure-black clip)
# ---------------------------------------------------------------------------

def make_table_material():
    mat = bpy.data.materials.new("Mat_Tabletop_Anthracite")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 38.0
    noise.inputs["Detail"].default_value = 8.0
    noise.inputs["Roughness"].default_value = 0.65
    nt.links.new(tex_coord.outputs["Object"], noise.inputs["Vector"])

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.25
    ramp.color_ramp.elements[0].color = hex_to_linear("#14161B")
    ramp.color_ramp.elements[1].position = 0.78
    ramp.color_ramp.elements[1].color = hex_to_linear("#1B1E25")
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])

    rough_map = nt.nodes.new("ShaderNodeMapRange")
    rough_map.inputs["From Min"].default_value = 0.0
    rough_map.inputs["From Max"].default_value = 1.0
    rough_map.inputs["To Min"].default_value = 0.79
    rough_map.inputs["To Max"].default_value = 0.87
    nt.links.new(noise.outputs["Fac"], rough_map.inputs["Value"])
    nt.links.new(rough_map.outputs["Result"], bsdf.inputs["Roughness"])

    set_bsdf_input(bsdf, "Specular IOR Level", 0.24)

    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.025
    bump.inputs["Distance"].default_value = 0.002
    nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_walnut_material():
    """Straight-grain dark American walnut (#36251A), no wavy rings."""
    mat = bpy.data.materials.new("Mat_Walnut_Frame")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (1.6, 22.0, 2.0)  # Stretched straight grain
    nt.links.new(tex_coord.outputs["Object"], mapping.inputs["Vector"])

    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 6.5
    noise.inputs["Detail"].default_value = 10.0
    noise.inputs["Roughness"].default_value = 0.58
    nt.links.new(mapping.outputs["Vector"], noise.inputs["Vector"])

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.28
    ramp.color_ramp.elements[0].color = hex_to_linear("#261911")
    ramp.color_ramp.elements[1].position = 0.74
    ramp.color_ramp.elements[1].color = hex_to_linear("#3C291D")
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])

    rough_map = nt.nodes.new("ShaderNodeMapRange")
    rough_map.inputs["To Min"].default_value = 0.48
    rough_map.inputs["To Max"].default_value = 0.56
    nt.links.new(noise.outputs["Fac"], rough_map.inputs["Value"])
    nt.links.new(rough_map.outputs["Result"], bsdf.inputs["Roughness"])

    set_bsdf_input(bsdf, "Specular IOR Level", 0.42)

    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.035
    bump.inputs["Distance"].default_value = 0.002
    nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_metal_material(name: str, hex_col: str, roughness: float = 0.28, metallic: float = 0.92):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (24.0, 2.0, 2.0)  # Subtle brushed anisotropy
    nt.links.new(tex_coord.outputs["Object"], mapping.inputs["Vector"])

    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 12.0
    noise.inputs["Detail"].default_value = 6.0
    nt.links.new(mapping.outputs["Vector"], noise.inputs["Vector"])

    set_bsdf_input(bsdf, "Base Color", hex_to_linear(hex_col))
    set_bsdf_input(bsdf, "Metallic", metallic)

    rough_map = nt.nodes.new("ShaderNodeMapRange")
    rough_map.inputs["To Min"].default_value = max(0.12, roughness - 0.04)
    rough_map.inputs["To Max"].default_value = min(0.60, roughness + 0.04)
    nt.links.new(noise.outputs["Fac"], rough_map.inputs["Value"])
    nt.links.new(rough_map.outputs["Result"], bsdf.inputs["Roughness"])
    return mat


def make_marble_tile_material(name: str, col_a: str, col_b: str, rough_min: float, rough_max: float, specular_ior: float = 0.44):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")

    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 3.2
    noise.inputs["Detail"].default_value = 8.0
    noise.inputs["Roughness"].default_value = 0.55
    noise.inputs["Distortion"].default_value = 0.45
    nt.links.new(tex_coord.outputs["Object"], noise.inputs["Vector"])

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.30
    ramp.color_ramp.elements[0].color = hex_to_linear(col_a)
    ramp.color_ramp.elements[1].position = 0.72
    ramp.color_ramp.elements[1].color = hex_to_linear(col_b)
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])

    rough_map = nt.nodes.new("ShaderNodeMapRange")
    rough_map.inputs["To Min"].default_value = rough_min
    rough_map.inputs["To Max"].default_value = rough_max
    nt.links.new(noise.outputs["Fac"], rough_map.inputs["Value"])
    nt.links.new(rough_map.outputs["Result"], bsdf.inputs["Roughness"])

    set_bsdf_input(bsdf, "Specular IOR Level", specular_ior)

    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.022
    bump.inputs["Distance"].default_value = 0.0015
    nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_piece_stone_material(name: str, col_dark: str, col_mid: str):
    """Sculptural honed lacquer-stone material for Alpha Sapphire & Bravo Oxblood."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 5.5
    noise.inputs["Detail"].default_value = 7.0
    noise.inputs["Roughness"].default_value = 0.52
    noise.inputs["Distortion"].default_value = 0.25
    nt.links.new(tex_coord.outputs["Object"], noise.inputs["Vector"])

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.30
    ramp.color_ramp.elements[0].color = hex_to_linear(col_dark)
    ramp.color_ramp.elements[1].position = 0.72
    ramp.color_ramp.elements[1].color = hex_to_linear(col_mid)
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])

    rough_map = nt.nodes.new("ShaderNodeMapRange")
    rough_map.inputs["To Min"].default_value = 0.28
    rough_map.inputs["To Max"].default_value = 0.37
    nt.links.new(noise.outputs["Fac"], rough_map.inputs["Value"])
    nt.links.new(rough_map.outputs["Result"], bsdf.inputs["Roughness"])

    set_bsdf_input(bsdf, "Specular IOR Level", 0.52)
    set_bsdf_input(bsdf, "Coat Weight", 0.35)
    set_bsdf_input(bsdf, "Coat Roughness", 0.18)

    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.015
    bump.inputs["Distance"].default_value = 0.001
    nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_felt_material(name: str, hex_col: str):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, "Base Color", hex_to_linear(hex_col))
    set_bsdf_input(bsdf, "Roughness", 0.92)
    set_bsdf_input(bsdf, "Specular IOR Level", 0.12)
    return mat


# ---------------------------------------------------------------------------
# Geometry Builders
# ---------------------------------------------------------------------------

def add_bevel_modifier(obj, width: float, segments: int = 3):
    bev = obj.modifiers.new(name="Bevel", type="BEVEL")
    bev.width = width
    bev.segments = segments
    bev.limit_method = "ANGLE"
    bev.angle_limit = math.radians(30.0)


def create_box(name: str, size_xyz: tuple, center_xyz: tuple, mat, col, bevel_w: float = 0.0):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size_xyz, verts=bm.verts)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    obj.location = center_xyz
    obj.data.materials.append(mat)
    link_to_collection(obj, col)
    if bevel_w > 0.0:
        add_bevel_modifier(obj, bevel_w, segments=3)
    return obj


def create_frame_ring(name: str, inner_w: float, inner_h: float, outer_w: float, outer_h: float, z_bot: float, z_top: float, mat, col, bevel_w: float = 0.0):
    """Builds a clean mitered rectangular ring using 4 extruded quads or 1 bmesh."""
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm = bmesh.new()

    ix, iy = inner_w * 0.5, inner_h * 0.5
    ox, oy = outer_w * 0.5, outer_h * 0.5

    # 8 vertices on z_bot, 4 strips
    iv_b = [bm.verts.new((-ix, -iy, z_bot)), bm.verts.new((ix, -iy, z_bot)), bm.verts.new((ix, iy, z_bot)), bm.verts.new((-ix, iy, z_bot))]
    ov_b = [bm.verts.new((-ox, -oy, z_bot)), bm.verts.new((ox, -oy, z_bot)), bm.verts.new((ox, oy, z_bot)), bm.verts.new((-ox, oy, z_bot))]
    for i in range(4):
        j = (i + 1) % 4
        bm.faces.new((ov_b[i], ov_b[j], iv_b[j], iv_b[i]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    res = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
    extruded_verts = [e for e in res["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=extruded_verts, vec=(0.0, 0.0, z_top - z_bot))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat)
    link_to_collection(obj, col)
    if bevel_w > 0.0:
        add_bevel_modifier(obj, bevel_w, segments=3)
    return obj


def create_star_inlay(name: str, cx: float, cy: float, r_outer: float, r_inner: float, z_bot: float, z_top: float, mat, col):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm = bmesh.new()

    center_v = bm.verts.new((0.0, 0.0, z_bot))
    ring_verts = []
    for i in range(10):
        ang = math.pi * 0.5 + i * (math.pi / 5.0)
        r = r_outer if i % 2 == 0 else r_inner
        ring_verts.append(bm.verts.new((r * math.cos(ang), r * math.sin(ang), z_bot)))

    for i in range(10):
        j = (i + 1) % 10
        bm.faces.new((center_v, ring_verts[i], ring_verts[j]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    res = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
    extruded_verts = [e for e in res["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=extruded_verts, vec=(0.0, 0.0, z_top - z_bot))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    obj.location = (cx, cy, 0.0)
    obj.data.materials.append(mat)
    link_to_collection(obj, col)
    add_bevel_modifier(obj, 0.0012, segments=2)
    return obj


def create_corner_accents_2star(name: str, cx: float, cy: float, mat, col):
    """Creates 4 tiny, refined antique-brass corner L-ticks on a 2-star dark tile."""
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm = bmesh.new()
    offset = 0.40
    arm = 0.085
    thick = 0.014
    z0, z1 = 0.0, 0.0022

    for sx in (-1, 1):
        for sy in (-1, 1):
            # Horizontal tick
            c1 = bm.verts.new((sx * (offset - arm * 0.5), sy * (offset - thick * 0.5), 0.0))
            del c1
            res1 = bmesh.ops.create_cube(bm, size=1.0)
            bmesh.ops.scale(bm, vec=(arm, thick, z1 - z0), verts=res1["verts"])
            bmesh.ops.translate(bm, vec=(sx * (offset - arm * 0.5), sy * (offset - thick * 0.5), (z0 + z1) * 0.5), verts=res1["verts"])
            # Vertical tick
            res2 = bmesh.ops.create_cube(bm, size=1.0)
            bmesh.ops.scale(bm, vec=(thick, arm, z1 - z0), verts=res2["verts"])
            bmesh.ops.translate(bm, vec=(sx * (offset - thick * 0.5), sy * (offset - arm * 0.5), (z0 + z1) * 0.5), verts=res2["verts"])

    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = (cx, cy, 0.0)
    obj.data.materials.append(mat)
    link_to_collection(obj, col)
    return obj


def import_piece_templates(col_templates):
    templates = {}
    for role in ("pawn", "rook", "knight", "bishop", "queen", "king"):
        glb_path = os.path.join(PIECES_DIR, f"{role}.glb")
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=glb_path)
        imported = [o for o in set(bpy.data.objects) - before if o.type == "MESH"]
        if not imported:
            raise RuntimeError(f"Failed to import mesh from {glb_path}")
        src_obj = imported[0]
        src_obj.name = f"Template_{role}"
        link_to_collection(src_obj, col_templates)

        # Clean transform, apply smooth shading + edge split for crisp Staunton carvings
        bpy.context.view_layer.objects.active = src_obj
        src_obj.select_set(True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        src_obj.select_set(False)

        mesh = src_obj.data
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        mesh.update()

        es = src_obj.modifiers.new("EdgeSplit", "EDGE_SPLIT")
        es.split_angle = math.radians(38.0)

        # Measure base radius for collar/felt
        xs = [v.co.x for v in mesh.vertices]
        ys = [v.co.y for v in mesh.vertices]
        base_r = max(max(xs) - min(xs), max(ys) - min(ys)) * 0.5

        src_obj.hide_render = True
        src_obj.hide_viewport = True
        templates[role] = (src_obj, base_r)
    return templates


def place_piece_instance(
    idx: int,
    role: str,
    team: str,
    coord: tuple,
    yaw_rad: float,
    templates: dict,
    materials: dict,
    col_pieces,
):
    src_obj, base_r = templates[role]
    cx, cy = tile_world_xy(coord[0], coord[1])
    piece_scale = 1.36
    z_lift = 0.020  # Sits cleanly atop felt pad & metallic collar

    # Duplicate mesh object
    piece_obj = src_obj.copy()
    piece_obj.data = src_obj.data.copy()
    piece_obj.name = f"Piece_{team}_{role}_{coord[0]}_{coord[1]}_{idx}"
    piece_obj.hide_render = False
    piece_obj.hide_viewport = False
    piece_obj.scale = (piece_scale, piece_scale, piece_scale)
    piece_obj.rotation_euler = Euler((0.0, 0.0, yaw_rad), "XYZ")
    piece_obj.location = (cx, cy, z_lift)
    piece_obj.data.materials.clear()
    piece_obj.data.materials.append(materials[f"piece_{team}"])
    link_to_collection(piece_obj, col_pieces)

    # Felt pad at y=0 (z=0..0.012) + brushed metallic collar ring (z=0.012..0.036)
    collar_r = base_r * piece_scale * 0.99
    felt_r = collar_r * 0.97

    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=felt_r, depth=0.012, location=(cx, cy, 0.006))
    felt = bpy.context.active_object
    felt.name = f"{piece_obj.name}_Felt"
    felt.data.materials.append(materials["felt"])
    link_to_collection(felt, col_pieces)

    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=collar_r, depth=0.024, location=(cx, cy, 0.024))
    collar = bpy.context.active_object
    collar.name = f"{piece_obj.name}_Collar"
    collar.data.polygons.foreach_set("use_smooth", [True] * len(collar.data.polygons))
    collar.data.materials.append(materials[f"collar_{team}"])
    add_bevel_modifier(collar, 0.004, segments=2)
    link_to_collection(collar, col_pieces)


# ---------------------------------------------------------------------------
# Lighting, World, Camera & Cycles Setup
# ---------------------------------------------------------------------------

def setup_world_and_lighting(col_lights):
    sc = bpy.context.scene
    world = bpy.data.worlds.new("RoyalStudioWorld")
    sc.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

    if os.path.exists(HDRI_PATH):
        env = nt.nodes.new("ShaderNodeTexEnvironment")
        env.image = bpy.data.images.load(HDRI_PATH)
        tex_coord = nt.nodes.new("ShaderNodeTexCoord")
        mapping = nt.nodes.new("ShaderNodeMapping")
        mapping.inputs["Rotation"].default_value = (0.0, 0.0, math.radians(35.0))
        nt.links.new(tex_coord.outputs["Generated"], mapping.inputs["Vector"])
        nt.links.new(mapping.outputs["Vector"], env.inputs["Vector"])
        nt.links.new(env.outputs["Color"], bg.inputs["Color"])
        bg.inputs["Strength"].default_value = 0.22
    else:
        bg.inputs["Color"].default_value = hex_to_linear("#161922")
        bg.inputs["Strength"].default_value = 0.35

    def add_area_softbox(name: str, loc: tuple, target: tuple, size_x: float, size_y: float, energy: float, color_rgb: tuple):
        ldata = bpy.data.lights.new(name=name, type="AREA")
        ldata.shape = "RECTANGLE"
        ldata.size = size_x
        ldata.size_y = size_y
        ldata.energy = energy
        ldata.color = color_rgb
        lobj = bpy.data.objects.new(name, ldata)
        lobj.location = loc
        direction = Vector(target) - Vector(loc)
        lobj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        link_to_collection(lobj, col_lights)
        return lobj

    # 1. Main Warm Key Softbox (~5200K) from front-left-top
    add_area_softbox(
        "Light_Key_WarmSoftbox",
        loc=(-7.5, -7.2, 8.8),
        target=(0.0, 0.0, 0.2),
        size_x=7.0,
        size_y=5.5,
        energy=950.0,
        color_rgb=(1.0, 0.955, 0.895),
    )

    # 2. Cool Rim / Edge Softbox (~7000K) from back-right-top to carve silhouettes on dark tiles
    add_area_softbox(
        "Light_Rim_CoolSoftbox",
        loc=(6.8, 7.6, 5.4),
        target=(0.0, 0.5, 0.35),
        size_x=6.5,
        size_y=3.5,
        energy=720.0,
        color_rgb=(0.84, 0.91, 1.0),
    )

    # 3. Gentle Front-Right Fill Softbox (preserves shadow depth without crushing blacks)
    add_area_softbox(
        "Light_Fill_Soft",
        loc=(7.8, -6.0, 5.2),
        target=(0.0, -0.5, 0.2),
        size_x=6.0,
        size_y=4.5,
        energy=220.0,
        color_rgb=(0.94, 0.96, 1.0),
    )


def configure_cycles_and_color():
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"

    # Prefer GPU if available, otherwise CPU
    prefs = bpy.context.preferences.addons.get("cycles")
    device_set = False
    if prefs is not None:
        cprefs = prefs.preferences
        for compute_type in ("OPTIX", "CUDA", "HIP", "ONEAPI"):
            try:
                cprefs.compute_device_type = compute_type
                cprefs.get_devices()
                if any(d.type != "CPU" for d in cprefs.devices):
                    for d in cprefs.devices:
                        d.use = True
                    sc.cycles.device = "GPU"
                    device_set = True
                    break
            except Exception:
                pass
    if not device_set:
        sc.cycles.device = "CPU"

    sc.cycles.samples = 72
    sc.cycles.use_adaptive_sampling = True
    sc.cycles.adaptive_threshold = 0.018
    sc.cycles.use_denoising = True
    sc.cycles.denoiser = "OPENIMAGEDENOISE"
    sc.cycles.max_bounces = 8
    sc.cycles.diffuse_bounces = 3
    sc.cycles.glossy_bounces = 4
    sc.cycles.transmission_bounces = 4

    # Color Management: AgX preferred, fallback cleanly
    try:
        sc.view_settings.view_transform = "AgX"
    except Exception:
        try:
            sc.view_settings.view_transform = "Filmic"
        except Exception:
            pass
    for look_name in ("AgX - Medium High Contrast", "Medium High Contrast", "None"):
        try:
            sc.view_settings.look = look_name
            break
        except Exception:
            continue
    sc.view_settings.exposure = -0.10
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"


def create_aimed_camera(name: str, loc: tuple, target: tuple, lens_mm: float, col, dof_fstop: float = 0.0):
    cdata = bpy.data.cameras.new(name)
    cdata.lens = lens_mm
    cdata.sensor_width = 36.0
    cdata.clip_start = 0.1
    cdata.clip_end = 100.0
    if dof_fstop > 0.0:
        cdata.dof.use_dof = True
        cdata.dof.focus_distance = (Vector(target) - Vector(loc)).length
        cdata.dof.aperture_fstop = dof_fstop

    cobj = bpy.data.objects.new(name, cdata)
    cobj.location = loc
    direction = Vector(target) - Vector(loc)
    cobj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    link_to_collection(cobj, col)
    return cobj


def build_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)

    col_env = get_or_create_collection("Environment")
    col_board = get_or_create_collection("Board")
    col_inlays = get_or_create_collection("Board_Inlays")
    col_pieces = get_or_create_collection("Pieces")
    col_templates = get_or_create_collection("Piece_Templates")
    col_lights = get_or_create_collection("Lights")
    col_cams = get_or_create_collection("Cameras")

    materials = {
        "table": make_table_material(),
        "walnut": make_walnut_material(),
        "brass": make_metal_material("Mat_Champagne_Brass", "#C4A466", roughness=0.28, metallic=0.92),
        "brass_dark_tile": make_metal_material("Mat_Champagne_Brass_DarkTile", "#E2C37F", roughness=0.23, metallic=0.92),
        "bronze_2star": make_metal_material("Mat_Antique_Bronze_2Star", "#A88B56", roughness=0.33, metallic=0.86),
        "tile_light": make_marble_tile_material("Mat_Marble_Travertine", "#C4B7A1", "#D6CBB8", 0.44, 0.56, specular_ior=0.34),
        "tile_dark": make_marble_tile_material("Mat_Marble_Slate", "#262E39", "#343E4C", 0.36, 0.48, specular_ior=0.40),
        "grout": make_felt_material("Mat_Grout_Bed", "#15181F"),
        "king_alpha": make_piece_stone_material("Mat_King_Inlay_Alpha", "#204A87", "#2F65B0"),
        "king_bravo": make_piece_stone_material("Mat_King_Inlay_Bravo", "#7D2331", "#9D3141"),
        "piece_alpha": make_piece_stone_material("Mat_Piece_Alpha_Sapphire", "#23508E", "#336EC0"),
        "piece_bravo": make_piece_stone_material("Mat_Piece_Bravo_Oxblood", "#882234", "#AE3246"),
        "collar_alpha": make_metal_material("Mat_Collar_Platinum", "#DCE4F0", roughness=0.24, metallic=0.94),
        "collar_bravo": make_metal_material("Mat_Collar_ChampagneGold", "#E4C16E", roughness=0.26, metallic=0.92),
        "felt": make_felt_material("Mat_Felt_Pad", "#141519"),
    }

    # 1. Calm Matte Anthracite Tabletop (surrounds entire frame)
    table_obj = create_box(
        "Tabletop_Anthracite",
        size_xyz=(72.0, 72.0, 0.20),
        center_xyz=(0.0, 0.0, -0.28),
        mat=materials["table"],
        col=col_env,
    )

    # 2. Dark Grout Bed under tiles
    create_box(
        "Board_Grout_Bed",
        size_xyz=(BOARD_W * TILE_SIZE + 0.02, BOARD_H * TILE_SIZE + 0.02, 0.14),
        center_xyz=(0.0, 0.0, -0.09),
        mat=materials["grout"],
        col=col_board,
    )

    # 3. Brushed Champagne-Brass inner trim around the 8x10 playing surface
    brass_w = 0.065
    create_frame_ring(
        "Board_Brass_Trim",
        inner_w=BOARD_W * TILE_SIZE + 0.004,
        inner_h=BOARD_H * TILE_SIZE + 0.004,
        outer_w=BOARD_W * TILE_SIZE + brass_w * 2.0,
        outer_h=BOARD_H * TILE_SIZE + brass_w * 2.0,
        z_bot=-0.04,
        z_top=0.008,
        mat=materials["brass"],
        col=col_board,
        bevel_w=0.004,
    )

    # 4. Dark American Walnut luxury beveled outer frame
    walnut_w = 0.56
    inner_walnut_w = BOARD_W * TILE_SIZE + brass_w * 2.0
    inner_walnut_h = BOARD_H * TILE_SIZE + brass_w * 2.0
    create_frame_ring(
        "Board_Walnut_Frame",
        inner_w=inner_walnut_w,
        inner_h=inner_walnut_h,
        outer_w=inner_walnut_w + walnut_w * 2.0,
        outer_h=inner_walnut_h + walnut_w * 2.0,
        z_bot=-0.18,
        z_top=0.022,
        mat=materials["walnut"],
        col=col_board,
        bevel_w=0.026,
    )

    # 5. 80 Individual Beveled Marble Tiles + Special Inlays
    tile_w = TILE_SIZE - TILE_GAP
    light_tiles = []
    dark_tiles = []
    inlays_2star = []
    for y in range(BOARD_H):
        for x in range(BOARD_W):
            cx, cy = tile_world_xy(x, y)
            light = is_light_tile(x, y)
            t_mat = materials["tile_light"] if light else materials["tile_dark"]
            t_obj = create_box(
                f"Tile_{x}_{y}",
                size_xyz=(tile_w, tile_w, TILE_HEIGHT),
                center_xyz=(cx, cy, -TILE_HEIGHT * 0.5),
                mat=t_mat,
                col=col_board,
                bevel_w=0.0055,
            )
            if light:
                light_tiles.append(t_obj)
            else:
                dark_tiles.append(t_obj)

            if (x, y) in POWER_STAR_COORDS:
                # Thin brushed-brass inner border + sharp 5-pointed brass star inlay
                star_mat = materials["brass_dark_tile"] if not light else materials["brass"]
                ring_obj = create_frame_ring(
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
                create_star_inlay(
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
                k_ring = create_frame_ring(
                    "Inlay_King_Alpha",
                    inner_w=0.79,
                    inner_h=0.79,
                    outer_w=0.87,
                    outer_h=0.87,
                    z_bot=0.0,
                    z_top=0.0022,
                    mat=materials["king_alpha"],
                    col=col_inlays,
                    bevel_w=0.0012,
                )
                k_ring.location = (cx, cy, 0.0)
            elif (x, y) == BRAVO_KING_COORD:
                k_ring = create_frame_ring(
                    "Inlay_King_Bravo",
                    inner_w=0.79,
                    inner_h=0.79,
                    outer_w=0.87,
                    outer_h=0.87,
                    z_bot=0.0,
                    z_top=0.0022,
                    mat=materials["king_bravo"],
                    col=col_inlays,
                    bevel_w=0.0012,
                )
                k_ring.location = (cx, cy, 0.0)
            elif not light:
                # 2-star dark chess tiles: subtle antique-bronze corner L-ticks
                acc = create_corner_accents_2star(f"Inlay_2Star_{x}_{y}", cx, cy, materials["bronze_2star"], col_inlays)
                inlays_2star.append(acc)

    # 6. Import GLB Staunton Pieces & Place Showcase Layout
    templates = import_piece_templates(col_templates)
    for idx, (role, team, coord, yaw) in enumerate(SHOWCASE_PIECES):
        place_piece_instance(idx, role, team, coord, yaw, templates, materials, col_pieces)

    # 7. Studio HDRI + 3-Point Softbox Lighting + Cycles Config
    setup_world_and_lighting(col_lights)
    configure_cycles_and_color()

    # 8. Cameras for 3 Previews
    cam_game = create_aimed_camera(
        "Cam_GameAngle",
        loc=(0.0, -12.3, 10.5),  # ~40.5 deg elevation, fits full board+walnut frame (~88-92% width)
        target=(0.0, -0.10, 0.0),
        lens_mm=42.0,
        col=col_cams,
    )
    cam_hero = create_aimed_camera(
        "Cam_HeroCloseup",
        loc=(3.65, -1.15, 2.38),  # ~22 deg low cinematic angle showing full 3-star inlay + facing pieces
        target=(-0.10, 0.48, 0.34),
        lens_mm=56.0,
        col=col_cams,
        dof_fstop=4.0,
    )
    cam_read = create_aimed_camera(
        "Cam_HighReadability",
        loc=(0.0, -9.6, 12.3),  # ~52 deg high-angle readability check
        target=(0.0, 0.0, 0.0),
        lens_mm=43.0,
        col=col_cams,
    )

    sc = bpy.context.scene
    sc.camera = cam_game

    export_only = "--export-only" in sys.argv

    if not export_only:
        # Render all 3 previews before baking/joining if requested
        os.makedirs(PREVIEWS_DIR, exist_ok=True)
        renders = [
            (cam_game, 960, 1200, os.path.join(PREVIEWS_DIR, "preview_game_angle.png")),
            (cam_hero, 1280, 800, os.path.join(PREVIEWS_DIR, "preview_hero_closeup.png")),
            (cam_read, 960, 1200, os.path.join(PREVIEWS_DIR, "preview_high_readability.png")),
        ]
        for cam, w, h, out_path in renders:
            sc.camera = cam
            sc.render.resolution_x = w
            sc.render.resolution_y = h
            sc.render.resolution_percentage = 100
            sc.render.filepath = out_path
            print(f"[RoyalArena] Rendering {out_path} ({w}x{h})...")
            bpy.ops.render.render(write_still=True)

    # Optimize, Bake & Export royal_arena_board.glb + arena_metrics.json
    prepare_bake_and_export_arena(
        col_env=col_env,
        col_board=col_board,
        col_inlays=col_inlays,
        light_tiles=light_tiles,
        dark_tiles=dark_tiles,
        inlays_2star=inlays_2star,
        table_obj=table_obj,
        materials=materials,
    )

    # Save .blend file
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print(f"[RoyalArena] Saved blend file: {BLEND_OUT}")


def apply_modifiers_and_join(objs: list, joined_name: str, col):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        for mod in list(obj.modifiers):
            bpy.ops.object.modifier_apply(modifier=mod.name)
        obj.select_set(False)

    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = joined_name
    link_to_collection(joined, col)
    bpy.ops.object.select_all(action="DESELECT")
    return joined


def apply_all_modifiers_in_collections(collections: list):
    bpy.ops.object.select_all(action="DESELECT")
    for col in collections:
        for obj in list(col.objects):
            if obj.type == "MESH" and len(obj.modifiers) > 0:
                bpy.context.view_layer.objects.active = obj
                obj.select_set(True)
                for mod in list(obj.modifiers):
                    bpy.ops.object.modifier_apply(modifier=mod.name)
                obj.select_set(False)


def smart_uv_unwrap(obj):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)


def make_bake_image(name: str, size_px: int, colorspace: str = "sRGB"):
    img = bpy.data.images.new(name=name, width=size_px, height=size_px, alpha=False, float_buffer=False)
    img.colorspace_settings.name = colorspace
    return img


def bake_pass_to_image(obj, img, bake_type: str, samples: int, margin: int = 6):
    sc = bpy.context.scene
    mat = obj.data.materials[0]
    nt = mat.node_tree
    tex_node = nt.nodes.new("ShaderNodeTexImage")
    tex_node.name = "__BakeTarget__"
    tex_node.image = img
    nt.nodes.active = tex_node

    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)

    sc.cycles.samples = samples
    sc.cycles.use_denoising = (samples > 1)
    sc.render.bake.margin = margin
    sc.render.bake.use_selected_to_active = False
    sc.render.bake.use_clear = True

    if bake_type == "DIFFUSE":
        sc.render.bake.use_pass_direct = False
        sc.render.bake.use_pass_indirect = False
        sc.render.bake.use_pass_color = True
        bpy.ops.object.bake(type="DIFFUSE")
    elif bake_type == "AO":
        bpy.ops.object.bake(type="AO")
    elif bake_type == "ROUGHNESS":
        bpy.ops.object.bake(type="ROUGHNESS")
    elif bake_type == "NORMAL":
        sc.render.bake.normal_space = "TANGENT"
        bpy.ops.object.bake(type="NORMAL")

    nt.nodes.remove(tex_node)
    obj.select_set(False)


def multiply_ao_into_albedo(albedo_img, ao_img, ao_strength: float):
    if ao_strength <= 0.0:
        return
    alb_px = list(albedo_img.pixels)
    ao_px = list(ao_img.pixels)
    inv_s = 1.0 - ao_strength
    n = len(alb_px)
    for i in range(0, n, 4):
        factor = inv_s + ao_strength * ao_px[i]
        alb_px[i] = min(1.0, max(0.0, alb_px[i] * factor))
        alb_px[i + 1] = min(1.0, max(0.0, alb_px[i + 1] * factor))
        alb_px[i + 2] = min(1.0, max(0.0, alb_px[i + 2] * factor))
    albedo_img.pixels[:] = alb_px
    albedo_img.update()


def bake_object_pbr(obj, base_name: str, size_px: int, ao_strength: float = 0.30, bake_normal: bool = True, specular_ior: float = 0.42):
    print(f"[RoyalArena] Baking {base_name} ({size_px}px)...")
    smart_uv_unwrap(obj)

    img_albedo = make_bake_image(f"{base_name}_albedo", size_px, "sRGB")
    bake_pass_to_image(obj, img_albedo, "DIFFUSE", samples=1, margin=6)

    if ao_strength > 0.0:
        img_ao = make_bake_image(f"{base_name}_ao_tmp", size_px, "Non-Color")
        bake_pass_to_image(obj, img_ao, "AO", samples=16, margin=6)
        multiply_ao_into_albedo(img_albedo, img_ao, ao_strength)
        bpy.data.images.remove(img_ao)

    img_rough = make_bake_image(f"{base_name}_roughness", size_px, "Non-Color")
    bake_pass_to_image(obj, img_rough, "ROUGHNESS", samples=1, margin=6)

    img_normal = None
    if bake_normal:
        img_normal = make_bake_image(f"{base_name}_normal", size_px, "Non-Color")
        bake_pass_to_image(obj, img_normal, "NORMAL", samples=1, margin=6)

    # Pack baked images into .blend and replace material with clean image-only Principled BSDF
    img_albedo.pack()
    img_rough.pack()
    if img_normal is not None:
        img_normal.pack()

    mat = bpy.data.materials.new(f"Mat_Baked_{base_name}")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    set_bsdf_input(bsdf, "Specular IOR Level", specular_ior)

    tex_alb = nt.nodes.new("ShaderNodeTexImage")
    tex_alb.image = img_albedo
    nt.links.new(tex_alb.outputs["Color"], bsdf.inputs["Base Color"])

    tex_rgh = nt.nodes.new("ShaderNodeTexImage")
    tex_rgh.image = img_rough
    nt.links.new(tex_rgh.outputs["Color"], bsdf.inputs["Roughness"])

    if img_normal is not None:
        tex_nrm = nt.nodes.new("ShaderNodeTexImage")
        tex_nrm.image = img_normal
        nrm_map = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tex_nrm.outputs["Color"], nrm_map.inputs["Color"])
        nt.links.new(nrm_map.outputs["Normal"], bsdf.inputs["Normal"])

    obj.data.materials.clear()
    obj.data.materials.append(mat)


def simplify_material_to_scalar(mat, hex_col: str, metallic: float, roughness: float):
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    set_bsdf_input(bsdf, "Base Color", hex_to_linear(hex_col))
    set_bsdf_input(bsdf, "Metallic", metallic)
    set_bsdf_input(bsdf, "Roughness", roughness)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])


def write_arena_metrics():
    os.makedirs(ARENA_DIR, exist_ok=True)
    tile_centers = {}
    for y in range(BOARD_H):
        for x in range(BOARD_W):
            bx, by = tile_world_xy(x, y)
            # Blender (bx, by, bz) -> Godot Y-up (gx = bx, gy = bz, gz = -by)
            tile_centers[f"{x},{y}"] = [round(bx, 6), 0.0, round(-by, 6)]

    walnut_outer_half_x = (BOARD_W * TILE_SIZE) * 0.5 + 0.065 + 0.56
    walnut_outer_half_z = (BOARD_H * TILE_SIZE) * 0.5 + 0.065 + 0.56

    metrics = {
        "version": 1,
        "coordinate_system": "godot_y_up",
        "board_width": BOARD_W,
        "board_height": BOARD_H,
        "tile_size": TILE_SIZE,
        "tile_gap": TILE_GAP,
        "tile_height": TILE_HEIGHT,
        "board_top_y": 0.0,
        "piece_base_y": 0.0,
        "board_min_x": -BOARD_W * TILE_SIZE * 0.5,
        "board_max_x": BOARD_W * TILE_SIZE * 0.5,
        "board_min_z": -BOARD_H * TILE_SIZE * 0.5,
        "board_max_z": BOARD_H * TILE_SIZE * 0.5,
        "frame_outer_half_x": round(walnut_outer_half_x, 4),
        "frame_outer_half_z": round(walnut_outer_half_z, 4),
        "tile_centers": tile_centers,
        "camera_default": {
            "pitch_deg": 40.5,
            "fov_deg": 35.0,
            "target": [0.0, 0.0, 0.10],
        },
    }
    with open(METRICS_OUT, "w", encoding="utf-8") as f:
        json.dump(metrics, f, indent=2)
    print(f"[RoyalArena] Wrote metrics: {METRICS_OUT}")


def prepare_bake_and_export_arena(col_env, col_board, col_inlays, light_tiles, dark_tiles, inlays_2star, table_obj, materials):
    apply_all_modifiers_in_collections([col_env, col_board, col_inlays])

    tiles_light_obj = apply_modifiers_and_join(light_tiles, "Board_Tiles_Light", col_board)
    tiles_dark_obj = apply_modifiers_and_join(dark_tiles, "Board_Tiles_Dark", col_board)
    if inlays_2star:
        apply_modifiers_and_join(inlays_2star, "Inlays_2Star_All", col_inlays)

    walnut_obj = bpy.data.objects.get("Board_Walnut_Frame")

    bake_object_pbr(tiles_light_obj, "tiles_light", size_px=1024, ao_strength=0.28, bake_normal=True, specular_ior=0.34)
    bake_object_pbr(tiles_dark_obj, "tiles_dark", size_px=1024, ao_strength=0.26, bake_normal=True, specular_ior=0.40)
    if walnut_obj is not None:
        bake_object_pbr(walnut_obj, "walnut_frame", size_px=1024, ao_strength=0.32, bake_normal=True, specular_ior=0.42)
    if table_obj is not None:
        bake_object_pbr(table_obj, "tabletop", size_px=512, ao_strength=0.0, bake_normal=False, specular_ior=0.24)

    # Keep metallic/inlay/grout materials as clean scalar PBR for crisp IBL reflections in Godot
    simplify_material_to_scalar(materials["brass"], "#C4A466", metallic=0.92, roughness=0.28)
    simplify_material_to_scalar(materials["brass_dark_tile"], "#E2C37F", metallic=0.92, roughness=0.23)
    simplify_material_to_scalar(materials["bronze_2star"], "#A88B56", metallic=0.86, roughness=0.33)
    simplify_material_to_scalar(materials["grout"], "#15181F", metallic=0.0, roughness=0.90)
    simplify_material_to_scalar(materials["king_alpha"], "#2558A8", metallic=0.18, roughness=0.28)
    simplify_material_to_scalar(materials["king_bravo"], "#9C2639", metallic=0.18, roughness=0.28)

    # Select only Environment, Board, and Board_Inlays for GLB export
    os.makedirs(ARENA_DIR, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for col in (col_env, col_board, col_inlays):
        for obj in col.objects:
            if obj.type == "MESH":
                obj.select_set(True)

    bpy.ops.export_scene.gltf(
        filepath=GLB_OUT,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
    )
    bpy.ops.object.select_all(action="DESELECT")
    print(f"[RoyalArena] Exported GLB: {GLB_OUT}")

    write_arena_metrics()


if __name__ == "__main__":
    build_scene()
