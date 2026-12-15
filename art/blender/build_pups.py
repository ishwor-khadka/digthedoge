"""Dig Doge pup sprite generator (Blender 5.x, Cycles).

Builds a realistic furry puppy head for every breed in scripts/palette.gd,
for the boy and girl (bow) variant and for each mood (normal, love, dizzy),
and renders front-on transparent PNG sprites into the Godot project at
assets/sprites/pups/<breed>_<boy|girl>_<mood>.png.

Units: the head sphere has radius 1 (= `radius` in DogeFace). The camera is
orthographic, looking along +Y, framing [-1.6, 1.6] on X and Z, so a 256px
render maps 1 unit to 80px.

Run inside Blender:  exec(open(".../art/blender/build_pups.py").read())
then call render_all("<project dir>")  (or build_pup(...) to preview one).
"""
import bpy
import bmesh
import math
import random
import numpy as np
from mathutils import Vector, Matrix

RES = 256
FRAME = 3.2  # ortho scale; 1 unit = RES / FRAME px

SKINS = [
    {"name": "shiba", "fur": "f0a03c", "mask": "fff3df", "ear": "ffc9a8", "ears": "pointy", "style": "shiba", "tag": "e63946"},
    {"name": "beagle", "fur": "f6e2c4", "mask": "fffaf0", "ear": "9a5a32", "ears": "floppy", "style": "patch", "tag": "3d9df2"},
    {"name": "rottie", "fur": "2e2b35", "mask": "d9955a", "ear": "1f1c25", "ears": "floppy", "style": "tan", "tag": "f2b632"},
    {"name": "cocoa", "fur": "7a4529", "mask": "f2d3b3", "ear": "5c321d", "ears": "floppy", "style": "plain", "tag": "3fb56b"},
    {"name": "husky", "fur": "8e99a6", "mask": "f7f9fb", "ear": "f2b8c6", "ears": "pointy", "style": "husky", "tag": "9b6bff"},
    {"name": "samoyed", "fur": "fbf7f0", "mask": "ffffff", "ear": "ffc6d3", "ears": "fluffy", "style": "plain", "tag": "16b8b0"},
]
MOODS = ["normal", "love", "dizzy"]

EYE_R = 0.165
EYE_X = 0.36
EYE_Z = 0.0
NOSE = Vector((0.0, -1.06, -0.2))


def srgb(h):
    """Hex sRGB -> linear RGB tuple."""
    h = h.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return np.array(out)


# --------------------------------------------------------------------------
# scene

def reset_scene():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.hair_curves, bpy.data.curves,
                 bpy.data.lights, bpy.data.cameras):
        for d in list(coll):
            if d.users == 0:
                coll.remove(d)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "GPU"
    sc.cycles.samples = 96
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.render.resolution_x = RES
    sc.render.resolution_y = RES
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "Medium High Contrast"
    sc.render.hair_type = "STRAND"

    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = FRAME
    cam = bpy.data.objects.new("Cam", cam_data)
    cam.location = (0, -10, 0)
    cam.rotation_euler = (math.radians(90), 0, 0)
    sc.collection.objects.link(cam)
    sc.camera = cam

    def light(name, kind, loc, energy, size, color=(1, 1, 1)):
        ld = bpy.data.lights.new(name, kind)
        ld.energy = energy
        ld.color = color
        if kind == "AREA":
            ld.size = size
        ob = bpy.data.objects.new(name, ld)
        ob.location = loc
        d = Vector((0, 0, 0)) - Vector(loc)
        ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(ob)

    light("Key", "AREA", (-3.5, -5, 4), 900, 3.0, (1.0, 0.95, 0.88))
    light("Fill", "AREA", (4, -5, 0.5), 260, 4.0, (0.85, 0.9, 1.0))
    light("Rim", "AREA", (1.5, 4, 4), 700, 3.0, (1.0, 0.92, 0.82))
    world = bpy.data.worlds.get("PupWorld") or bpy.data.worlds.new("PupWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.55, 0.5, 0.45, 1)
    bg.inputs["Strength"].default_value = 0.7
    sc.world = world


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def mesh_obj(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    return link(bpy.data.objects.new(name, me))


def uv_sphere(name, loc, scale, segs=48, rings=32, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    m = (Matrix.Translation(loc) @ Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y")
         @ Matrix.Rotation(rot[0], 4, "X") @ Matrix.Diagonal((*scale, 1)))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    return mesh_obj(name, bm)


# --------------------------------------------------------------------------
# materials

def principled(name, color, rough=0.5, coat=0.0, sss=0.0, metal=0.0, sheen=0.0, attr=None, spec=0.5):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Specular IOR Level"].default_value = spec
    if sss:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = (0.3, 0.12, 0.08)
        b.inputs["Subsurface Scale"].default_value = 0.08
    if sheen:
        b.inputs["Sheen Weight"].default_value = sheen
    if attr:
        a = nt.nodes.new("ShaderNodeAttribute")
        a.attribute_name = attr
        nt.links.new(a.outputs["Color"], b.inputs["Base Color"])
    return m


def bump(mat, scale, strength, detail=6.0, voronoi=False):
    nt = mat.node_tree
    b = nt.nodes["Principled BSDF"]
    if voronoi:
        t = nt.nodes.new("ShaderNodeTexVoronoi")
        t.inputs["Scale"].default_value = scale
        out = t.outputs["Distance"]
    else:
        t = nt.nodes.new("ShaderNodeTexNoise")
        t.inputs["Scale"].default_value = scale
        t.inputs["Detail"].default_value = detail
        out = t.outputs["Fac"]
    bp = nt.nodes.new("ShaderNodeBump")
    bp.inputs["Strength"].default_value = strength
    nt.links.new(out, bp.inputs["Height"])
    nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    return mat


def hair_material():
    m = bpy.data.materials.new("Fur")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(n)
    h = nt.nodes.new("ShaderNodeBsdfHairPrincipled")
    h.parametrization = "COLOR"
    h.inputs["Roughness"].default_value = 0.42
    h.inputs["Radial Roughness"].default_value = 0.6
    h.inputs["Coat"].default_value = 0.15
    a = nt.nodes.new("ShaderNodeAttribute")
    a.attribute_name = "fur_col"
    nt.links.new(a.outputs["Color"], h.inputs["Color"])
    nt.links.new(h.outputs[0], nt.nodes["Material Output"].inputs["Surface"])
    return m


def eye_material(iris_hex="3a2414"):
    """Object-space eye: black pupil, brown iris with radial streaks, dark
    sclera rim. The eye looks along the object's -Y axis."""
    m = bpy.data.materials.new("Eye")
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.05
    b.inputs["Coat Weight"].default_value = 1.0
    b.inputs["Coat Roughness"].default_value = 0.02
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sep.inputs[0])
    # radial distance from the -Y axis
    comb = nt.nodes.new("ShaderNodeCombineXYZ")
    nt.links.new(sep.outputs["X"], comb.inputs["X"])
    nt.links.new(sep.outputs["Z"], comb.inputs["Y"])
    ln = nt.nodes.new("ShaderNodeVectorMath")
    ln.operation = "LENGTH"
    nt.links.new(comb.outputs[0], ln.inputs[0])
    streak = nt.nodes.new("ShaderNodeTexNoise")
    streak.inputs["Scale"].default_value = 18.0
    nt.links.new(tc.outputs["Object"], streak.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    iris = srgb(iris_hex)
    els[0].position = 0.0
    els[0].color = (0.004, 0.003, 0.003, 1)
    els[1].position = 0.34
    els[1].color = (0.006, 0.004, 0.003, 1)
    e = els.new(0.4); e.color = (*(iris * 1.6), 1)
    e = els.new(0.62); e.color = (*(iris * 0.8), 1)
    e = els.new(0.8); e.color = (0.02, 0.012, 0.008, 1)
    e = els.new(1.0); e.color = (0.03, 0.02, 0.015, 1)
    mix = nt.nodes.new("ShaderNodeMath")
    mix.operation = "MULTIPLY_ADD"
    nt.links.new(streak.outputs["Fac"], mix.inputs[0])
    mix.inputs[1].default_value = 0.06
    nt.links.new(ln.outputs["Value"], mix.inputs[2])
    div = nt.nodes.new("ShaderNodeMath")
    div.operation = "DIVIDE"
    nt.links.new(mix.outputs[0], div.inputs[0])
    div.inputs[1].default_value = EYE_R
    nt.links.new(div.outputs[0], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], b.inputs["Base Color"])
    return m


# --------------------------------------------------------------------------
# coat markings

def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def disc(x, z, cx, cz, r, soft=0.07):
    d = np.sqrt((x - cx) ** 2 + (z - cz) ** 2)
    return 1.0 - smooth(r - soft, r + soft, d)


def coat_color(skin, part, p, jitter):
    """Per-point linear RGB for the coat. p: (N,3) positions."""
    fur = srgb(skin["fur"])
    mask = srgb(skin["mask"])
    ear = srgb(skin["ear"])
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    front = smooth(-0.1, -0.5, y)  # 1 on the face, 0 on the back of the head
    w = np.zeros(len(p))  # weight of mask color
    base = np.tile(fur, (len(p), 1))
    st = skin["style"]
    if part == "muzzle":
        w[:] = 1.0 if st != "patch" else 0.95
        if st == "plain" and skin["name"] == "cocoa":
            w = 0.75 * smooth(-0.05, -0.35, z + 0.2) + 0.25
    elif part == "ear":
        if skin["ears"] == "floppy":
            base[:] = ear
    elif part == "head":
        if st == "shiba":
            w = np.maximum(smooth(-0.12, -0.3, z) * front,
                           np.maximum(disc(x, z, 0.4, -0.2, 0.24), disc(x, z, -0.4, -0.2, 0.24)) * front)
            w = np.maximum(w, (disc(x, z, 0.3, 0.36, 0.08, 0.04) + disc(x, z, -0.3, 0.36, 0.08, 0.04)) * front)
        elif st == "patch":
            brown = np.maximum(disc(x, z, 0.38, 0.03, 0.3), smooth(0.45, 0.62, z))
            brown = np.maximum(brown, smooth(-0.1, 0.35, y))  # back of head
            blaze = disc(x, z * 0.35, 0.0, 0.12, 0.12, 0.05) * front
            brown = brown * (1 - blaze)
            base = base * (1 - brown[:, None]) + ear * brown[:, None]
            w = smooth(-0.05, -0.25, z) * front * 0.8
        elif st == "tan":
            w = (disc(x, z, 0.3, 0.26, 0.1, 0.04) + disc(x, z, -0.3, 0.26, 0.1, 0.04)) * front
            w = np.maximum(w, smooth(-0.3, -0.5, z) * front)
            w = np.maximum(w, (disc(x, z, 0.24, -0.36, 0.26) + disc(x, z, -0.24, -0.36, 0.26)) * front)
        elif st == "husky":
            w = np.maximum(smooth(0.1, -0.08, z) * front,
                           np.maximum(disc(x, z, 0.36, 0.0, 0.3), disc(x, z, -0.36, 0.0, 0.3)) * front)
            w = np.maximum(w, (disc(x, z, 0.24, 0.32, 0.12, 0.05) + disc(x, z, -0.24, 0.32, 0.12, 0.05)) * front)
            stripe = (1 - smooth(0.08, 0.16, np.abs(x))) * smooth(-0.05, 0.12, z)
            w = w * (1 - stripe)
            dark = smooth(0.35, 0.95, z) * 0.45  # darker saddle on the crown
            base = base * (1 - dark[:, None])
        else:  # plain
            w = smooth(-0.2, -0.45, z) * front * 0.6
    elif part == "inner_ear":
        base[:] = ear
    w = np.clip(w, 0, 1)
    col = base * (1 - w[:, None]) + mask * w[:, None]
    return np.clip(col * jitter[:, None], 0, 1)


# --------------------------------------------------------------------------
# geometry

def sample_surface(ob, count, rng):
    """Area-uniform random points + normals on an object's evaluated mesh."""
    dg = bpy.context.evaluated_depsgraph_get()
    me = ob.evaluated_get(dg).to_mesh()
    me.calc_loop_triangles()
    nv = len(me.vertices)
    co = np.empty(nv * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    mw = np.array(ob.matrix_world)
    co = co @ mw[:3, :3].T + mw[:3, 3]
    tris = np.empty(len(me.loop_triangles) * 3, dtype=np.int64)
    me.loop_triangles.foreach_get("vertices", tris)
    tris = tris.reshape(-1, 3)
    ob.evaluated_get(dg).to_mesh_clear()
    a, b, c = co[tris[:, 0]], co[tris[:, 1]], co[tris[:, 2]]
    cr = np.cross(b - a, c - a)
    area = np.linalg.norm(cr, axis=1)
    nrm = cr / np.maximum(area[:, None], 1e-9)
    pick = rng.choice(len(tris), size=count, p=area / area.sum())
    u = rng.random(count)
    v = rng.random(count)
    flip = u + v > 1
    u[flip], v[flip] = 1 - u[flip], 1 - v[flip]
    pts = a[pick] + (b[pick] - a[pick]) * u[:, None] + (c[pick] - a[pick]) * v[:, None]
    return pts, nrm[pick]


def normalize(v):
    return v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-9)


class Fur:
    """Accumulates strands and builds one hair-curves object."""
    SEG = 5

    def __init__(self):
        self.pos = []
        self.rad = []
        self.col = []

    def grow(self, roots, normals, comb, length, root_r, colors, rng, lift=0.55, droop=0.25):
        n = len(roots)
        if n == 0:
            return
        comb = normalize(comb - normals * np.sum(comb * normals, axis=1, keepdims=True))
        d = normalize(normals * lift + comb * (1 - lift) + rng.normal(0, 0.12, (n, 3)))
        L = length * rng.uniform(0.7, 1.15, n)
        t = np.linspace(0, 1, self.SEG)
        g = np.array([0, 0, -1.0])
        pts = (roots[:, None, :] + d[:, None, :] * (L[:, None, None] * t[None, :, None])
               + g * (droop * L[:, None, None] * (t[None, :, None] ** 2)))
        # sink roots slightly so no gap shows at the skin
        pts -= normals[:, None, :] * 0.006
        self.pos.append(pts.reshape(-1, 3))
        r = root_r * (1 - 0.8 * t)
        self.rad.append(np.tile(r, n))
        tip = 1.0 + 0.08 * rng.random(n)
        self.col.append(np.clip(colors * tip[:, None], 0, 1))

    def build(self, mat):
        pos = np.concatenate(self.pos)
        rad = np.concatenate(self.rad)
        col = np.concatenate(self.col)
        n = len(col)
        cu = bpy.data.hair_curves.new("Fur")
        cu.add_curves([self.SEG] * n)
        cu.position_data.foreach_set("vector", pos.astype(np.float32).ravel())
        ra = cu.attributes.get("radius") or cu.attributes.new("radius", "FLOAT", "POINT")
        ra.data.foreach_set("value", rad.astype(np.float32))
        ca = cu.attributes.new("fur_col", "FLOAT_COLOR", "CURVE")
        rgba = np.concatenate([col, np.ones((n, 1))], axis=1).astype(np.float32)
        ca.data.foreach_set("color", rgba.ravel())
        cu.materials.append(mat)
        return link(bpy.data.objects.new("Fur", cu))


def vertex_colors(ob, skin, part):
    me = ob.data
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    mw = np.array(ob.matrix_world)
    co = co @ mw[:3, :3].T + mw[:3, 3]
    col = coat_color(skin, part, co, np.ones(len(co))) * 0.55
    a = me.color_attributes.new("skin_col", "FLOAT_COLOR", "POINT")
    a.data.foreach_set("color", np.concatenate([col, np.ones((len(co), 1))], 1).astype(np.float32).ravel())


def ear_mesh(name, side, kind):
    """Pointy / fluffy ear: a thick curved triangle leaf. Returns (outer, inner)."""
    bm = bmesh.new()
    rows, cols = 10, 9
    grid = []
    for i in range(rows + 1):
        t = i / rows  # 0 base .. 1 tip
        if kind == "fluffy":
            half = 0.36 * (1 - t ** 1.6) ** 0.8
        else:
            half = 0.36 * (1 - t) ** 0.95
        row = []
        for j in range(cols + 1):
            s = j / cols * 2 - 1
            x = s * max(half, 0.008)
            zz = t * (0.62 if kind == "fluffy" else 0.78)
            cup = 0.1 * (1 - s * s) * (1 - t * 0.6)  # cupped toward the front
            row.append(bm.verts.new((x, cup, zz)))
        grid.append(row)
    for i in range(rows):
        for j in range(cols):
            bm.faces.new((grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]))
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.07)
    m = (Matrix.Translation((0.58 * side, -0.08, 0.6)) @ Matrix.Rotation(-0.5 * side, 4, "Y")
         @ Matrix.Rotation(-0.25, 4, "X"))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    outer = mesh_obj(name, bm)
    mod = outer.modifiers.new("sub", "SUBSURF")
    mod.levels = mod.render_levels = 1
    # pink inner ear: a smaller leaf just in front of the cup
    bm = bmesh.new()
    grid = []
    for i in range(rows + 1):
        t = i / rows
        half = (0.18 * (1 - t ** 1.6) ** 0.8) if kind == "fluffy" else 0.25 * (1 - t) ** 0.95
        row = []
        for j in range(cols + 1):
            s = j / cols * 2 - 1
            row.append(bm.verts.new((s * max(half, 0.005), 0.1 * (1 - s * s) * (1 - t * 0.6) - 0.045,
                                     0.06 + t * (0.48 if kind == "fluffy" else 0.62))))
        grid.append(row)
    for i in range(rows):
        for j in range(cols):
            bm.faces.new((grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    inner = mesh_obj(name + "In", bm)
    return outer, inner


def floppy_ear(name, side):
    ob = uv_sphere(name, Vector((0.86 * side, -0.32, -0.1)), (0.26, 0.09, 0.5), 32, 24,
                   rot=(0.25, 0.4 * side, -0.3 * side))
    return ob


def eye_rig(side, mood, rng):
    """Eye sphere + dark rim + eyelids (closure per mood)."""
    objs = []
    c = Vector((EYE_X * side, -0.83, EYE_Z))
    eye = uv_sphere("Eye", Vector((0, 0, 0)), (EYE_R, EYE_R, EYE_R), 48, 32)
    eye.location = c
    look = Vector((0, 0, 0))
    if mood == "dizzy":
        # eyes roll in different directions
        eye.rotation_euler = (math.radians(24 if side > 0 else -22), 0, math.radians(26 * side))
    else:
        eye.rotation_euler = (math.radians(-4), 0, math.radians(-6 * side))
    objs.append(eye)

    bpy.ops.mesh.primitive_torus_add(major_radius=EYE_R * 0.97, minor_radius=0.018,
                                     major_segments=48, minor_segments=12,
                                     location=c + Vector((0, -0.045, 0)), rotation=(math.radians(90), 0, 0))
    rim = bpy.context.active_object
    rim.name = "EyeRim"
    rim.hide_render = mood == "love"
    for p in rim.data.polygons:
        p.use_smooth = True
    objs.append(rim)

    closure = {"normal": 0.08, "love": 1.0, "dizzy": 0.55}[mood]
    # Upper lid: spherical cap around +Z whose edge sweeps down over the eye.
    edge = math.radians(40 + closure * 72)  # polar angle of the lid edge
    lid_tilt = 12.0 if mood == "dizzy" else -3.0
    lid = lid_cap("LidUp", c, EYE_R * 1.08, edge, Vector((0, 0, 1)), side, smile=(mood == "love"), tilt_deg=lid_tilt)
    objs.append(lid)
    if mood != "normal":
        # dark lash line where the upper lid meets the eye
        tilt = Matrix.Rotation(math.radians(10), 4, "X") if mood == "love" else Matrix.Rotation(math.radians(lid_tilt * side), 4, "Y")
        pts = []
        for k in range(13):
            if mood == "love":
                # happy closed eye: an upward arc across the lid
                u = k / 12 * 2 - 1
                x = u * EYE_R * 0.95
                z = c.z - 0.045 + 0.075 * (1 - u * u)
                y = c.y - math.sqrt(max(0.0, (EYE_R * 1.1) ** 2 - x * x - (z - c.z) ** 2))
                pts.append((c.x + x, y, z))
                continue
            ph = math.pi + math.pi * k / 12  # front half (local -Y)
            r = EYE_R * 1.09
            loc = Vector((math.sin(edge) * math.cos(ph), math.sin(edge) * math.sin(ph), math.cos(edge))) * r
            pts.append(tuple(c + (tilt @ loc.to_4d()).to_3d()))
        objs.append(curve_tube("Lash", pts, 0.016, None))
    low_edge = math.radians(48 + (0.25 if mood == "love" else 0.0) * 60)
    lid2 = lid_cap("LidLow", c, EYE_R * 1.07, low_edge, Vector((0, 0, -1)), side, smile=False)
    objs.append(lid2)
    return objs


def lid_cap(name, c, r, edge, axis, side, smile, tilt_deg=0.0):
    bm = bmesh.new()
    segs, rings = 48, 16
    verts = []
    for i in range(rings + 1):
        th = edge * i / rings
        row = []
        for j in range(segs):
            ph = 2 * math.pi * j / segs
            local = Vector((math.sin(th) * math.cos(ph), math.sin(th) * math.sin(ph), math.cos(th)))
            # happy closed eyes: lid edge curves up at the corners
            if smile and i == rings:
                pass
            row.append(local)
        verts.append(row)
    vv = [[bm.verts.new(v) for v in row] for row in verts]
    for i in range(rings):
        for j in range(segs):
            a, b = vv[i][j], vv[i][(j + 1) % segs]
            c2, d = vv[i + 1][(j + 1) % segs], vv[i + 1][j]
            bm.faces.new((a, d, c2, b))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    rot = Vector((0, 0, 1)).rotation_difference(axis).to_matrix().to_4x4()
    tilt = Matrix.Rotation(math.radians(tilt_deg * side) if axis.z > 0 else 0, 4, "Y")
    if smile:
        tilt = Matrix.Rotation(math.radians(10), 4, "X")
    bmesh.ops.transform(bm, matrix=Matrix.Translation(c) @ tilt @ rot @ Matrix.Diagonal((r, r, r, 1)),
                        verts=bm.verts)
    return mesh_obj(name, bm)


def ray_y(objs, x, z):
    """Front-most surface Y at (x, z) among objs (evaluated)."""
    dg = bpy.context.evaluated_depsgraph_get()
    best = None
    for ob in objs:
        inv = ob.matrix_world.inverted()
        o = inv @ Vector((x, -5, z))
        d = (inv.to_3x3() @ Vector((0, 1, 0))).normalized()
        hit, loc, nrm, idx = ob.evaluated_get(dg).ray_cast(o, d)
        if hit:
            y = (ob.matrix_world @ loc).y
            best = y if best is None else min(best, y)
    return best


def curve_tube(name, pts, radius, mat):
    cd = bpy.data.curves.new(name, "CURVE")
    cd.dimensions = "3D"
    cd.bevel_depth = radius
    cd.bevel_resolution = 4
    sp = cd.splines.new("NURBS")
    sp.points.add(len(pts) - 1)
    for p, q in zip(sp.points, pts):
        p.co = (*q, 1)
    sp.use_endpoint_u = True
    sp.order_u = 3
    if mat:
        cd.materials.append(mat)
    return link(bpy.data.objects.new(name, cd))


# --------------------------------------------------------------------------
# pup

def build_pup(skin_i, girl=False, mood="normal", seed=None, density=1.0):
    reset_scene()
    skin = SKINS[skin_i]
    rng = np.random.default_rng(seed if seed is not None else 1000 + skin_i)
    random.seed(skin_i)

    skin_mat = principled("Skin", (0.2, 0.15, 0.12), rough=0.7, sss=0.2, attr="skin_col")
    nose_mat = bump(principled("Nose", (0.012, 0.01, 0.01), rough=0.28, coat=0.4), 90, 0.5, voronoi=True)
    rim_mat = principled("Rim", (0.012, 0.009, 0.008), rough=0.75, spec=0.2)
    pink = principled("Pink", tuple(srgb(skin["ear"]) * 0.55), rough=0.55, sss=0.4)
    tongue_mat = bump(principled("Tongue", tuple(srgb("e06a7c")), rough=0.32, sss=0.5, coat=0.3), 40, 0.15)
    mouth_mat = principled("Mouth", (0.03, 0.008, 0.01), rough=0.5)
    tag_col = srgb(skin["tag"])
    collar_mat = bump(principled("Collar", tuple(tag_col * 0.8), rough=0.55, sheen=0.4), 60, 0.2)
    tag_mat = principled("Tag", tuple(tag_col), rough=0.18, coat=1.0)
    metal = principled("Metal", (0.9, 0.72, 0.38), rough=0.25, metal=1.0)
    fur_mat = hair_material()

    # Head: sphere, cheeks a touch wider low, crown slightly flatter.
    head = uv_sphere("Head", Vector((0, 0, 0)), (1.0, 0.95, 0.94), 64, 48)
    for v in head.data.vertices:
        if v.co.z < 0:
            v.co.x *= 1 + 0.08 * (-v.co.z)
    muzzle = uv_sphere("Muzzle", Vector((0, -0.66, -0.3)), (0.4, 0.36, 0.29), 48, 32)
    for v in muzzle.data.vertices:  # flatter underside
        if v.co.z < -0.3:
            v.co.z = -0.3 + (v.co.z + 0.3) * 0.7
    for o in (head, muzzle):
        o.data.materials.append(skin_mat)
        vertex_colors(o, skin, "head" if o is head else "muzzle")

    nose = uv_sphere("Nose", NOSE, (0.15, 0.1, 0.1), 48, 32)
    for v in nose.data.vertices:  # rounded triangle: narrower at the bottom
        if v.co.z < NOSE.z:
            k = 1 - 0.55 * min(1, (NOSE.z - v.co.z) / 0.1)
            v.co.x *= k
    nose.data.materials.append(nose_mat)

    eyes = []
    for side in (-1, 1):
        for o in eye_rig(side, mood, rng):
            eyes.append(o)
    eye_mat = eye_material()
    for o in eyes:
        if o.name.startswith("EyeRim") or o.name.startswith("Lash"):
            o.data.materials.append(rim_mat)
        elif o.name.startswith("Lid"):
            o.data.materials.append(skin_mat)
            vertex_colors(o, skin, "head")
        elif o.type == "MESH":
            o.data.materials.append(eye_mat)

    # Ears
    ear_objs = []
    inner_objs = []
    if skin["ears"] == "floppy":
        for side in (-1, 1):
            e = floppy_ear("Ear", side)
            e.data.materials.append(skin_mat)
            vertex_colors(e, skin, "ear")
            ear_objs.append(e)
    else:
        for side in (-1, 1):
            o, i = ear_mesh("Ear", side, skin["ears"])
            o.data.materials.append(skin_mat)
            vertex_colors(o, skin, "head")
            i.data.materials.append(pink)
            ear_objs.append(o)
            inner_objs.append(i)

    # Mouth line under the nose (and an open mouth + tongue for love / dizzy).
    surf = [muzzle, head]
    mouth_pts = []
    for x, z in [(-0.24, -0.46), (-0.15, -0.44), (-0.07, -0.42), (0.0, -0.38), (0.07, -0.42),
                 (0.15, -0.44), (0.24, -0.46)]:
        y = ray_y(surf, x, z)
        mouth_pts.append((x, y - 0.012, z))
    philtrum = [(0, ray_y(surf, 0, -0.29) - 0.012, -0.29), (0, ray_y(surf, 0, -0.38) - 0.012, -0.38)]
    tube_r = 0.014
    curve_tube("Mouth", mouth_pts, tube_r, mouth_mat)
    curve_tube("Philtrum", philtrum, tube_r * 0.8, mouth_mat)
    extras = []
    if mood in ("love", "dizzy"):
        ox = 0.0 if mood == "love" else 0.07
        tg = uv_sphere("Tongue", Vector((ox, ray_y(surf, ox, -0.5) - 0.02, -0.53)), (0.11, 0.05, 0.14), 32, 24,
                       rot=(0.25, 0, 0.18 if mood == "dizzy" else 0))
        tg.data.materials.append(tongue_mat)
        extras.append(tg)
        groove = curve_tube("Groove", [(ox, ray_y([tg], ox, -0.47) - 0.004, -0.47),
                                       (ox + (0.02 if mood == "dizzy" else 0), ray_y([tg], ox, -0.6) - 0.004, -0.6)],
                            0.008, principled("Groove", tuple(srgb("b84a5c")), rough=0.4))

    # Collar band (only the front under the chin shows) + tag.
    bpy.ops.mesh.primitive_torus_add(major_radius=0.6, minor_radius=0.085, major_segments=64, minor_segments=16,
                                     location=(0, 0.0, -0.78), rotation=(math.radians(-14), 0, 0))
    collar = bpy.context.active_object
    collar.scale = (1.0, 1.0, 0.6)
    for p in collar.data.polygons:
        p.use_smooth = True
    collar.data.materials.append(collar_mat)
    tag_y = -0.82
    bpy.ops.mesh.primitive_torus_add(major_radius=0.05, minor_radius=0.014, location=(0, tag_y + 0.02, -0.8),
                                     rotation=(0, math.radians(90), 0))
    ring = bpy.context.active_object
    ring.data.materials.append(metal)
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=0.15, depth=0.04, location=(0, tag_y, -0.95),
                                        rotation=(math.radians(90), 0, 0))
    tag = bpy.context.active_object
    bev = tag.modifiers.new("bev", "BEVEL")
    bev.width = 0.015
    bev.segments = 3
    tag.data.materials.append(metal)
    tag.data.materials.append(tag_mat)
    for p in tag.data.polygons:
        if p.normal.y < -0.9:
            p.material_index = 1
        p.use_smooth = p.normal.y > -0.9
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=0.115, depth=0.01, location=(0, tag_y - 0.021, -0.95),
                                        rotation=(math.radians(90), 0, 0))
    enamel = bpy.context.active_object
    enamel.data.materials.append(tag_mat)

    if girl:
        build_bow(Vector((0.5, -0.38, 0.8)))

    # ---- fur ----------------------------------------------------------------
    fluffy = skin["ears"] == "fluffy"
    husky = skin["style"] == "husky"
    head_len = 0.2 if fluffy else (0.12 if husky else 0.085)
    fur = Fur()
    avoid = [(Vector((EYE_X * s, -0.83, EYE_Z)), EYE_R + 0.025) for s in (-1, 1)]
    avoid.append((NOSE, 0.14))

    def keep(pts, extra=()):
        ok = np.ones(len(pts), bool)
        for c, r in list(avoid) + list(extra):
            ok &= np.linalg.norm(pts - np.array(c), axis=1) > r
        return ok

    def from_nose(pts):
        return pts - np.array(NOSE) + np.array([0, 0, 0.6])

    n_head = int(52000 * density)
    pts, nrm = sample_surface(head, n_head, rng)
    # skip roots hidden inside the muzzle
    inside = (((pts[:, 0]) / 0.4) ** 2 + ((pts[:, 1] + 0.66) / 0.36) ** 2 + ((pts[:, 2] + 0.3) / 0.29) ** 2) < 0.92
    ok = keep(pts) & ~inside
    pts, nrm = pts[ok], nrm[ok]
    face = np.clip(-pts[:, 1], 0, 1) * np.clip(1 - np.abs(pts[:, 2]), 0, 1)
    length = head_len * (1 - 0.55 * face)
    jit = rng.uniform(0.9, 1.08, len(pts))
    cols = coat_color(skin, "head", pts, jit)
    comb = from_nose(pts)
    # Strand lengths vary per root, so grow in a few length bands.
    for lo, hi in [(0, 0.35), (0.35, 0.7), (0.7, 1.01)]:
        sel = (face >= lo) & (face < hi)
        fur.grow(pts[sel], nrm[sel], comb[sel], float(np.mean(length[sel])) if sel.any() else 0.05,
                 0.0065, cols[sel], rng, lift=0.42 if fluffy else 0.3, droop=0.35 if fluffy else 0.15)

    pts, nrm = sample_surface(muzzle, int(9000 * density), rng)
    near_mouth = np.array(mouth_pts)
    ok = keep(pts, [(Vector(m), 0.035) for m in mouth_pts] + [(Vector(p), 0.03) for p in philtrum])
    ok &= pts[:, 1] < -0.45  # back half is inside the head
    pts, nrm = pts[ok], nrm[ok]
    cols = coat_color(skin, "muzzle", pts, rng.uniform(0.92, 1.06, len(pts)))
    fur.grow(pts, nrm, from_nose(pts), 0.035 if not fluffy else 0.06, 0.0045, cols, rng, lift=0.25, droop=0.1)

    for e in ear_objs:
        pts, nrm = sample_surface(e, int((9000 if skin["ears"] != "floppy" else 7000) * density), rng)
        if skin["ears"] != "floppy":
            # fur only on the back of the leaf and the rim; inner pink stays visible
            ok = nrm[:, 1] > -0.35
            pts, nrm = pts[ok], nrm[ok]
            comb = np.tile([0, 0, 1.0], (len(pts), 1))
            cols = coat_color(skin, "head", pts, rng.uniform(0.9, 1.06, len(pts)))
            if skin["style"] == "husky":
                cols = cols * 0.7
            fur.grow(pts, nrm, comb, head_len * 0.9, 0.006, cols, rng, lift=0.45, droop=0.0)
        else:
            comb = np.tile([0, 0, -1.0], (len(pts), 1))
            cols = coat_color(skin, "ear", pts, rng.uniform(0.9, 1.06, len(pts)))
            fur.grow(pts, nrm, comb, 0.06, 0.005, cols, rng, lift=0.2, droop=0.2)
    for e in inner_objs:
        # sparse light tufts along the inner ear
        pts, nrm = sample_surface(e, int(1500 * density), rng)
        nrm = -np.abs(nrm) * np.array([0, 1, 0]) + nrm * np.array([1, 0, 1])
        cols = np.tile(srgb(skin["mask"]), (len(pts), 1)) * 0.95
        fur.grow(pts, normalize(nrm), np.tile([0, 0, 1.0], (len(pts), 1)), 0.09 if fluffy else 0.06, 0.003,
                 cols, rng, lift=0.4, droop=0.0)

    # brows / eyelid fur: tiny strands on the upper lids
    for o in eyes:
        if o.name.startswith("LidUp"):
            pts, nrm = sample_surface(o, int(2600 * density), rng)
            ok = pts[:, 1] < -0.8  # only the visible front of the lid
            pts, nrm = pts[ok], nrm[ok]
            cols = coat_color(skin, "head", pts, rng.uniform(0.9, 1.05, len(pts)))
            fur.grow(pts, nrm, np.tile([0, 0, 1.0], (len(pts), 1)), 0.03, 0.0035, cols, rng, lift=0.35, droop=0.0)

    fur.build(fur_mat)
    return skin


def build_bow(c):
    satin = bump(principled("Satin", tuple(srgb("ff4f8b")), rough=0.5, sheen=1.0), 120, 0.08)
    dark = principled("SatinDark", tuple(srgb("c42a64")), rough=0.35, sheen=0.5)
    for side in (-1, 1):
        loop = uv_sphere("BowLoop", c + Vector((0.2 * side, -0.02, 0.02)), (0.22, 0.05, 0.14), 32, 24,
                         rot=(0, -0.35 * side, 0.0))
        # pinch toward the knot
        for v in loop.data.vertices:
            dx = abs(v.co.x - c.x)
            k = 0.35 + 0.65 * min(1, dx / 0.3)
            v.co.z = c.z + 0.02 + (v.co.z - c.z - 0.02) * k
        loop.data.materials.append(satin)
        tail = uv_sphere("BowTail", c + Vector((0.08 * side, -0.01, -0.13)), (0.05, 0.03, 0.12), 24, 16,
                         rot=(0, 0.45 * side, 0))
        tail.data.materials.append(dark)
    knot = uv_sphere("BowKnot", c + Vector((0, -0.06, 0.01)), (0.075, 0.06, 0.08), 32, 24)
    knot.data.materials.append(satin)


def render_to(path, samples=None):
    sc = bpy.context.scene
    if samples:
        sc.cycles.samples = samples
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def render_all(project_dir, samples=96, only=None):
    import os
    out = os.path.join(project_dir, "assets", "sprites", "pups")
    os.makedirs(out, exist_ok=True)
    for i, s in enumerate(SKINS):
        if only is not None and i not in only:
            continue
        for girl in (False, True):
            for mood in MOODS:
                build_pup(i, girl, mood)
                render_to(os.path.join(out, "%s_%s_%s.png" % (s["name"], "girl" if girl else "boy", mood)), samples)
