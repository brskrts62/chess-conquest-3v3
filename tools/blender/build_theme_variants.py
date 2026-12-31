"""
v1.6-A — Blender Cycles 4-Theme Chess Arena GLB Generator.
Generates 4 original, 100% procedural PBR 8x10 Chess Conquest boards into
assets/3d/themes/<theme_id>_board.glb with exact arena_metrics.json alignment
and lightweight 512px baked textures optimized for WebGL2 60 FPS.

Usage:
    blender --background --python tools/blender/build_theme_variants.py
"""

import math
import os
import sys
import bpy
import bmesh

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
THEMES_DIR = os.path.join(PROJECT_ROOT, "assets", "3d", "themes")

BOARD_W = 8
BOARD_H = 8
TILE_SIZE = 1.0
TILE_GAP = 0.008
TILE_HEIGHT = 0.08

POWER_STAR_COORDS = {(3, 3), (4, 4)}
CENTER_2STAR_COORDS = {(4, 3), (3, 4)}
ALPHA_KING_COORD = (4, 0)
BRAVO_KING_COORD = (4, 7)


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
# Procedural Material Builders
# ---------------------------------------------------------------------------

def make_table_material(col_a: str, col_b: str):
    mat = bpy.data.materials.new("Mat_Tabletop")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 34.0
    noise.inputs["Detail"].default_value = 6.0
    noise.inputs["Roughness"].default_value = 0.65
    nt.links.new(tex_coord.outputs["Object"], noise.inputs["Vector"])

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.25
    ramp.color_ramp.elements[0].color = hex_to_linear(col_a)
    ramp.color_ramp.elements[1].position = 0.78
    ramp.color_ramp.elements[1].color = hex_to_linear(col_b)
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])

    rough_map = nt.nodes.new("ShaderNodeMapRange")
    rough_map.inputs["To Min"].default_value = 0.38
    rough_map.inputs["To Max"].default_value = 0.50
    nt.links.new(noise.outputs["Fac"], rough_map.inputs["Value"])
    nt.links.new(rough_map.outputs["Result"], bsdf.inputs["Roughness"])
    set_bsdf_input(bsdf, "Specular IOR Level", 0.34)
    return mat


def make_wood_material(name: str, col_a: str, col_b: str, rough_min: float, rough_max: float, grain_scale=(1.6, 22.0, 2.0), bump_str: float = 0.032):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = grain_scale
    nt.links.new(tex_coord.outputs["Object"], mapping.inputs["Vector"])

    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 6.5
    noise.inputs["Detail"].default_value = 10.0
    noise.inputs["Roughness"].default_value = 0.58
    noise.inputs["Distortion"].default_value = 0.25
    nt.links.new(mapping.outputs["Vector"], noise.inputs["Vector"])

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.26
    ramp.color_ramp.elements[0].color = hex_to_linear(col_a)
    ramp.color_ramp.elements[1].position = 0.76
    ramp.color_ramp.elements[1].color = hex_to_linear(col_b)
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])

    rough_map = nt.nodes.new("ShaderNodeMapRange")
    rough_map.inputs["To Min"].default_value = rough_min
    rough_map.inputs["To Max"].default_value = rough_max
    nt.links.new(noise.outputs["Fac"], rough_map.inputs["Value"])
    nt.links.new(rough_map.outputs["Result"], bsdf.inputs["Roughness"])
    set_bsdf_input(bsdf, "Specular IOR Level", 0.44)

    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = bump_str
    bump.inputs["Distance"].default_value = 0.002
    nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_marble_material(name: str, col_a: str, col_b: str, rough_min: float, rough_max: float, specular_ior: float = 0.42, veined: bool = False, vein_col: str = "#ECE6DA"):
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
    noise.inputs["Roughness"].default_value = 0.56
    noise.inputs["Distortion"].default_value = 0.55 if not veined else 1.4
    nt.links.new(tex_coord.outputs["Object"], noise.inputs["Vector"])

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.28
    ramp.color_ramp.elements[0].color = hex_to_linear(col_a)
    ramp.color_ramp.elements[1].position = 0.74
    ramp.color_ramp.elements[1].color = hex_to_linear(col_b)
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])

    if veined:
        # Organic, sparse Calacatta / Nero Marquina marble veins (no zebra bands)
        vein_noise = nt.nodes.new("ShaderNodeTexNoise")
        vein_noise.inputs["Scale"].default_value = 0.85
        vein_noise.inputs["Detail"].default_value = 8.0
        vein_noise.inputs["Roughness"].default_value = 0.62
        vein_noise.inputs["Distortion"].default_value = 2.6
        nt.links.new(tex_coord.outputs["Object"], vein_noise.inputs["Vector"])

        sub_node = nt.nodes.new("ShaderNodeMath")
        sub_node.operation = "SUBTRACT"
        sub_node.inputs[1].default_value = 0.5
        nt.links.new(vein_noise.outputs["Fac"], sub_node.inputs[0])

        abs_node = nt.nodes.new("ShaderNodeMath")
        abs_node.operation = "ABSOLUTE"
        nt.links.new(sub_node.outputs["Value"], abs_node.inputs[0])

        inv_ramp = nt.nodes.new("ShaderNodeValToRGB")
        inv_ramp.color_ramp.elements[0].position = 0.0
        inv_ramp.color_ramp.elements[0].color = (0.32, 0.32, 0.32, 1.0)
        inv_ramp.color_ramp.elements[1].position = 0.045
        inv_ramp.color_ramp.elements[1].color = (0.0, 0.0, 0.0, 1.0)
        nt.links.new(abs_node.outputs["Value"], inv_ramp.inputs["Fac"])

        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.inputs[7].default_value = hex_to_linear(vein_col)
        nt.links.new(inv_ramp.outputs["Color"], mix.inputs[0])
        nt.links.new(ramp.outputs["Color"], mix.inputs[6])
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    else:
        nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])

    rough_map = nt.nodes.new("ShaderNodeMapRange")
    rough_map.inputs["To Min"].default_value = rough_min
    rough_map.inputs["To Max"].default_value = rough_max
    nt.links.new(noise.outputs["Fac"], rough_map.inputs["Value"])
    nt.links.new(rough_map.outputs["Result"], bsdf.inputs["Roughness"])
    set_bsdf_input(bsdf, "Specular IOR Level", specular_ior)

    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.024
    bump.inputs["Distance"].default_value = 0.0015
    nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_crystal_tile_material(name: str, col_a: str, col_b: str, rough_min: float, rough_max: float):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 18.0
    noise.inputs["Detail"].default_value = 5.0
    noise.inputs["Roughness"].default_value = 0.45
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
    set_bsdf_input(bsdf, "Specular IOR Level", 0.65)
    return mat


def make_scalar_material(name: str, hex_col: str, metallic: float = 0.0, roughness: float = 0.5):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    set_bsdf_input(bsdf, "Base Color", hex_to_linear(hex_col))
    set_bsdf_input(bsdf, "Metallic", metallic)
    set_bsdf_input(bsdf, "Roughness", roughness)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


# ---------------------------------------------------------------------------
# Geometry Helpers (Exact match to build_royal_arena.py / arena_metrics.json)
# ---------------------------------------------------------------------------

def create_studio_tabletop(col_env, table_mat):
    """Creates a beveled luxury studio table slab beneath the board plus a recessed dark floor."""
    table_obj = create_box(
        "Tabletop_Studio",
        size_xyz=(22.0, 22.0, 0.44),
        center_xyz=(0.0, 0.0, -0.40),
        mat=table_mat,
        col=col_env,
        bevel_w=0.08,
    )
    floor_mat = make_scalar_material("Mat_Studio_Floor", "#0C0B0A", metallic=0.0, roughness=0.90)
    create_box(
        "Studio_Floor",
        size_xyz=(72.0, 72.0, 0.20),
        center_xyz=(0.0, 0.0, -0.72),
        mat=floor_mat,
        col=col_env,
    )
    return table_obj


def add_bevel_modifier(obj, width: float, segments: int = 2):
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
        add_bevel_modifier(obj, bevel_w, segments=2)
    return obj


def create_frame_ring(name: str, inner_w: float, inner_h: float, outer_w: float, outer_h: float, z_bot: float, z_top: float, mat, col, bevel_w: float = 0.0):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm = bmesh.new()
    ix, iy = inner_w * 0.5, inner_h * 0.5
    ox, oy = outer_w * 0.5, outer_h * 0.5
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
        add_bevel_modifier(obj, bevel_w, segments=2)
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
    add_bevel_modifier(obj, 0.001, segments=1)
    return obj


def create_corner_accents_2star(name: str, cx: float, cy: float, mat, col):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm = bmesh.new()
    offset = 0.40
    arm = 0.085
    thick = 0.014
    z0, z1 = 0.0, 0.0022
    for sx in (-1, 1):
        for sy in (-1, 1):
            res1 = bmesh.ops.create_cube(bm, size=1.0)
            bmesh.ops.scale(bm, vec=(arm, thick, z1 - z0), verts=res1["verts"])
            bmesh.ops.translate(bm, vec=(sx * (offset - arm * 0.5), sy * (offset - thick * 0.5), (z0 + z1) * 0.5), verts=res1["verts"])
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


# ---------------------------------------------------------------------------
# Baking & Export Helpers
# ---------------------------------------------------------------------------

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
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.005)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)


def make_bake_image(name: str, size_px: int, colorspace: str = "sRGB"):
    img = bpy.data.images.new(name=name, width=size_px, height=size_px, alpha=False, float_buffer=False)
    img.colorspace_settings.name = colorspace
    return img


def bake_pass_to_image(obj, img, bake_type: str, samples: int, margin: int = 4):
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


def bake_object_pbr(obj, base_name: str, size_px: int, ao_strength: float = 0.25, bake_normal: bool = True, specular_ior: float = 0.42):
    print(f"[ThemeBuilder] Baking {base_name} ({size_px}px)...")
    smart_uv_unwrap(obj)

    img_albedo = make_bake_image(f"{base_name}_albedo", size_px, "sRGB")
    bake_pass_to_image(obj, img_albedo, "DIFFUSE", samples=1, margin=4)

    if ao_strength > 0.0:
        img_ao = make_bake_image(f"{base_name}_ao_tmp", size_px, "Non-Color")
        bake_pass_to_image(obj, img_ao, "AO", samples=8, margin=4)
        multiply_ao_into_albedo(img_albedo, img_ao, ao_strength)
        bpy.data.images.remove(img_ao)

    img_rough = make_bake_image(f"{base_name}_roughness", size_px, "Non-Color")
    bake_pass_to_image(obj, img_rough, "ROUGHNESS", samples=1, margin=4)

    img_normal = None
    if bake_normal:
        img_normal = make_bake_image(f"{base_name}_normal", size_px, "Non-Color")
        bake_pass_to_image(obj, img_normal, "NORMAL", samples=1, margin=4)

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


# ---------------------------------------------------------------------------
# Theme Definitions
# ---------------------------------------------------------------------------

def build_theme_materials(theme_id: str) -> dict:
    if theme_id == "royal_gold":
        return {
            "table": make_table_material("#14161D", "#1B1E26"),
            "frame": make_wood_material("Mat_Frame_Mahogany", "#2B1410", "#452119", 0.42, 0.52, bump_str=0.03),
            "trim": make_scalar_material("Mat_Trim_RoyalGold", "#D8B35E", metallic=0.92, roughness=0.26),
            "trim_dark_tile": make_scalar_material("Mat_Trim_RoyalGold_DarkTile", "#E8C97A", metallic=0.92, roughness=0.22),
            "bronze_2star": make_scalar_material("Mat_2Star_RoyalGold", "#B69354", metallic=0.86, roughness=0.32),
            "tile_light": make_marble_material("Mat_TileLight_Ivory", "#D2C6B2", "#E2D9C6", 0.48, 0.60, specular_ior=0.32),
            "tile_dark": make_marble_material("Mat_TileDark_Slate", "#232833", "#343D4C", 0.38, 0.50, specular_ior=0.40),
            "grout": make_scalar_material("Mat_Grout_RoyalGold", "#15181F", metallic=0.0, roughness=0.90),
            "king_alpha": make_scalar_material("Mat_King_Alpha", "#2558A8", metallic=0.22, roughness=0.28),
            "king_bravo": make_scalar_material("Mat_King_Bravo", "#9C2639", metallic=0.22, roughness=0.28),
            "spec_light": 0.32,
            "spec_dark": 0.40,
            "spec_frame": 0.44,
        }
    elif theme_id == "veined_marble":
        return {
            "table": make_table_material("#131518", "#1A1D21"),
            "frame": make_marble_material("Mat_Frame_WeatheredStone", "#46433E", "#5E5952", 0.58, 0.72, specular_ior=0.34, veined=True, vein_col="#8A8378"),
            "trim": make_scalar_material("Mat_Trim_AntiqueBronze", "#A68E68", metallic=0.84, roughness=0.34),
            "trim_dark_tile": make_scalar_material("Mat_Trim_MarbleStar", "#C8B48E", metallic=0.86, roughness=0.30),
            "bronze_2star": make_scalar_material("Mat_2Star_Marble", "#9A8460", metallic=0.82, roughness=0.36),
            "tile_light": make_marble_material("Mat_TileLight_Travertine", "#CBBBA2", "#DCD0BB", 0.42, 0.54, specular_ior=0.38, veined=True, vein_col="#9B8669"),
            "tile_dark": make_marble_material("Mat_TileDark_Charcoal", "#1D2027", "#2B303A", 0.32, 0.44, specular_ior=0.46, veined=True, vein_col="#B9B2A6"),
            "grout": make_scalar_material("Mat_Grout_Marble", "#14161A", metallic=0.0, roughness=0.90),
            "king_alpha": make_scalar_material("Mat_King_Alpha", "#2B62B8", metallic=0.20, roughness=0.30),
            "king_bravo": make_scalar_material("Mat_King_Bravo", "#A62B3E", metallic=0.20, roughness=0.30),
            "spec_light": 0.38,
            "spec_dark": 0.46,
            "spec_frame": 0.34,
        }
    elif theme_id == "classic_walnut":
        return {
            "table": make_table_material("#141210", "#1C1815"),
            "frame": make_wood_material("Mat_Frame_VarnishedWalnut", "#361E12", "#522F1C", 0.30, 0.40, grain_scale=(1.4, 24.0, 2.0), bump_str=0.028),
            "trim": make_scalar_material("Mat_Trim_ClassicBrass", "#C8A45C", metallic=0.88, roughness=0.28),
            "trim_dark_tile": make_scalar_material("Mat_Trim_ClassicStar", "#DFBE76", metallic=0.90, roughness=0.24),
            "bronze_2star": make_scalar_material("Mat_2Star_Classic", "#A98A4E", metallic=0.82, roughness=0.34),
            "tile_light": make_wood_material("Mat_TileLight_HoneyOak", "#C99B60", "#DBAE74", 0.32, 0.42, grain_scale=(18.0, 2.2, 2.0), bump_str=0.022),
            "tile_dark": make_wood_material("Mat_TileDark_DarkWalnut", "#472B1B", "#613C27", 0.30, 0.40, grain_scale=(2.2, 18.0, 2.0), bump_str=0.024),
            "grout": make_scalar_material("Mat_Grout_Classic", "#1A120D", metallic=0.0, roughness=0.86),
            "king_alpha": make_scalar_material("Mat_King_Alpha", "#2558A8", metallic=0.18, roughness=0.28),
            "king_bravo": make_scalar_material("Mat_King_Bravo", "#9C2639", metallic=0.18, roughness=0.28),
            "spec_light": 0.44,
            "spec_dark": 0.46,
            "spec_frame": 0.48,
        }
    elif theme_id == "crystal_glass":
        return {
            "table": make_table_material("#0D121A", "#131A26"),
            "frame": make_marble_material("Mat_Frame_ObsidianSlate", "#141923", "#1F2736", 0.24, 0.34, specular_ior=0.56),
            "trim": make_scalar_material("Mat_Trim_CrystalGold", "#E4BE64", metallic=0.94, roughness=0.20),
            "trim_dark_tile": make_scalar_material("Mat_Trim_CrystalStar", "#F0CE78", metallic=0.94, roughness=0.18),
            "bronze_2star": make_scalar_material("Mat_2Star_Crystal", "#D2AE5C", metallic=0.90, roughness=0.24),
            "tile_light": make_crystal_tile_material("Mat_TileLight_FrostedGlass", "#BDCEE0", "#D3E2F0", 0.22, 0.32),
            "tile_dark": make_crystal_tile_material("Mat_TileDark_SmokedGlass", "#192230", "#253246", 0.16, 0.24),
            "grout": make_scalar_material("Mat_Grout_Crystal", "#0E141E", metallic=0.0, roughness=0.45),
            "king_alpha": make_scalar_material("Mat_King_Alpha", "#387EE0", metallic=0.28, roughness=0.20),
            "king_bravo": make_scalar_material("Mat_King_Bravo", "#B82F48", metallic=0.28, roughness=0.20),
            "spec_light": 0.62,
            "spec_dark": 0.68,
            "spec_frame": 0.56,
        }
    else:
        raise ValueError(f"Unknown theme_id: {theme_id}")


def build_and_export_theme(theme_id: str):
    print(f"\n[ThemeBuilder] === Building theme: {theme_id} ===")
    bpy.ops.wm.read_factory_settings(use_empty=True)

    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"

    col_env = get_or_create_collection("Environment")
    col_board = get_or_create_collection("Board")
    col_inlays = get_or_create_collection("Board_Inlays")

    materials = build_theme_materials(theme_id)

    table_obj = create_studio_tabletop(col_env, materials["table"])

    create_box(
        "Board_Grout_Bed",
        size_xyz=(BOARD_W * TILE_SIZE + 0.02, BOARD_H * TILE_SIZE + 0.02, 0.14),
        center_xyz=(0.0, 0.0, -0.09),
        mat=materials["grout"],
        col=col_board,
    )

    brass_w = 0.065
    create_frame_ring(
        "Board_Brass_Trim",
        inner_w=BOARD_W * TILE_SIZE + 0.004,
        inner_h=BOARD_H * TILE_SIZE + 0.004,
        outer_w=BOARD_W * TILE_SIZE + brass_w * 2.0,
        outer_h=BOARD_H * TILE_SIZE + brass_w * 2.0,
        z_bot=-0.04,
        z_top=0.008,
        mat=materials["trim"],
        col=col_board,
        bevel_w=0.004,
    )

    walnut_w = 0.56
    inner_walnut_w = BOARD_W * TILE_SIZE + brass_w * 2.0
    inner_walnut_h = BOARD_H * TILE_SIZE + brass_w * 2.0
    frame_obj = create_frame_ring(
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
                bevel_w=0.005,
            )
            if light:
                light_tiles.append(t_obj)
            else:
                dark_tiles.append(t_obj)

            if (x, y) in POWER_STAR_COORDS:
                star_mat = materials["trim_dark_tile"] if not light else materials["trim"]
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
                    bevel_w=0.001,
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
                    bevel_w=0.001,
                )
                k_ring.location = (cx, cy, 0.0)
            elif not light or (x, y) in CENTER_2STAR_COORDS:
                acc = create_corner_accents_2star(f"Inlay_2Star_{x}_{y}", cx, cy, materials["bronze_2star"], col_inlays)
                inlays_2star.append(acc)

    apply_all_modifiers_in_collections([col_env, col_board, col_inlays])

    tiles_light_obj = apply_modifiers_and_join(light_tiles, "Board_Tiles_Light", col_board)
    tiles_dark_obj = apply_modifiers_and_join(dark_tiles, "Board_Tiles_Dark", col_board)
    if inlays_2star:
        apply_modifiers_and_join(inlays_2star, "Inlays_2Star_All", col_inlays)

    bake_object_pbr(tiles_light_obj, f"{theme_id}_tiles_light", size_px=512, ao_strength=0.22, bake_normal=True, specular_ior=materials["spec_light"])
    bake_object_pbr(tiles_dark_obj, f"{theme_id}_tiles_dark", size_px=512, ao_strength=0.20, bake_normal=True, specular_ior=materials["spec_dark"])
    bake_object_pbr(frame_obj, f"{theme_id}_frame", size_px=512, ao_strength=0.26, bake_normal=True, specular_ior=materials["spec_frame"])
    bake_object_pbr(table_obj, f"{theme_id}_tabletop", size_px=256, ao_strength=0.0, bake_normal=False, specular_ior=0.24)

    os.makedirs(THEMES_DIR, exist_ok=True)
    out_glb = os.path.join(THEMES_DIR, f"{theme_id}_board.glb")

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
    size_kb = os.path.getsize(out_glb) / 1024.0
    print(f"[ThemeBuilder] Exported {out_glb} ({size_kb:.1f} KB)")


def main():
    themes = ["royal_gold", "veined_marble", "classic_walnut", "crystal_glass"]
    for t_id in themes:
        build_and_export_theme(t_id)
    print("[ThemeBuilder] All 4 themes exported successfully.")


if __name__ == "__main__":
    main()
