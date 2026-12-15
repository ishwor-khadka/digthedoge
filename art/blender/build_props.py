"""Dig Doge prop + terrain texture generator (Blender 5.x, Cycles).

Models every level piece (crate, boulder, glass bar, plank, spikes, seesaw
pivot, bolt, saw blade, heart) and renders it front-on with an orthographic
camera into assets/sprites/props/. Also renders seamless soil / tunnel /
bedrock textures into assets/sprites/terrain/.

Units: 1 Blender unit = 10 game px. Each sprite's frame equals the size the
game draws it at, so prop.gd can map textures 1:1 onto its rects.
Stretchable pieces (glass, plank, spike base) are rendered as nine-patch
strips: prop.gd stretches only the middle.

Run inside Blender:
    exec(open(".../art/blender/build_props.py").read()); render_all("<project dir>")
"""
import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Matrix

PX = 10.0  # game px per unit


def srgb(h):
    h = h.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return tuple(out)


def reset(w_units, h_units, px_per_unit, samples=128):
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.curves, bpy.data.lights, bpy.data.cameras,
                 bpy.data.hair_curves):
        for d in list(coll):
            if d.users == 0:
                coll.remove(d)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "GPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.cycles.film_transparent_glass = True
    sc.render.resolution_x = max(4, round(w_units * px_per_unit))
    sc.render.resolution_y = max(4, round(h_units * px_per_unit))
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "Medium High Contrast"
    cd = bpy.data.cameras.new("Cam")
    cd.type = "ORTHO"
    cd.ortho_scale = max(w_units, h_units)
    cam = bpy.data.objects.new("Cam", cd)
    cam.location = (0, -50, 0)
    cam.rotation_euler = (math.radians(90), 0, 0)
    cd.clip_end = 200
    sc.collection.objects.link(cam)
    sc.camera = cam

    def light(name, loc, energy, size, color=(1, 1, 1)):
        ld = bpy.data.lights.new(name, "AREA")
        ld.energy = energy
        ld.size = size
        ld.color = color
        ob = bpy.data.objects.new(name, ld)
        ob.location = loc
        ob.rotation_euler = (Vector((0, 0, 0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(ob)

    s = max(w_units, h_units)
    light("Key", (-1.2 * s, -1.6 * s, 1.4 * s), 55 * s * s, 1.0 * s, (1.0, 0.95, 0.88))
    light("Fill", (1.4 * s, -1.6 * s, 0.2 * s), 16 * s * s, 1.4 * s, (0.85, 0.9, 1.0))
    light("Rim", (0.5 * s, 1.5 * s, 1.4 * s), 30 * s * s, 1.0 * s)
    world = bpy.data.worlds.get("PropWorld") or bpy.data.worlds.new("PropWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.5, 0.45, 0.4, 1)
    bg.inputs["Strength"].default_value = 0.35
    sc.world = world


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def smooth_all(ob):
    for p in ob.data.polygons:
        p.use_smooth = True


def new_mat(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    return m, m.node_tree, m.node_tree.nodes["Principled BSDF"]


def plain(name, color, rough=0.5, metal=0.0, coat=0.0):
    m, nt, b = new_mat(name)
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Coat Weight"].default_value = coat
    return m


def add_bump(m, height_socket, strength, distance=0.1):
    nt = m.node_tree
    bp = nt.nodes.new("ShaderNodeBump")
    bp.inputs["Strength"].default_value = strength
    bp.inputs["Distance"].default_value = distance
    nt.links.new(height_socket, bp.inputs["Height"])
    nt.links.new(bp.outputs["Normal"], nt.nodes["Principled BSDF"].inputs["Normal"])


def wood(name, light="c8925a", dark="8a5a32", grain_scale=1.0, worn=0.0):
    """Procedural wood: stretched wave rings + noise, with grain bump."""
    m, nt, b = new_mat(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (0.25 * grain_scale, 2.5 * grain_scale, 2.5 * grain_scale)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 1.5
    nz.inputs["Detail"].default_value = 4
    nt.links.new(mp.outputs[0], nz.inputs["Vector"])
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.wave_type = "RINGS"
    wave.rings_direction = "X"
    wave.inputs["Scale"].default_value = 1.2
    wave.inputs["Distortion"].default_value = 6.0
    wave.inputs["Detail"].default_value = 3
    nt.links.new(mp.outputs[0], wave.inputs["Vector"])
    fine = nt.nodes.new("ShaderNodeTexNoise")
    fine.inputs["Scale"].default_value = 40.0
    fine.inputs["Detail"].default_value = 8
    nt.links.new(mp.outputs[0], fine.inputs["Vector"])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "FLOAT"
    mix.inputs["Factor"].default_value = 0.35
    nt.links.new(wave.outputs["Fac"], mix.inputs[2])
    nt.links.new(fine.outputs["Fac"], mix.inputs[3])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (*srgb(dark), 1)
    ramp.color_ramp.elements[1].color = (*srgb(light), 1)
    ramp.color_ramp.elements[0].position = 0.2
    ramp.color_ramp.elements[1].position = 0.85
    nt.links.new(mix.outputs[0], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.62
    add_bump(m, mix.outputs[0], 0.25, 0.05)
    return m


def stone(name, base="8e8e86", dark="5d5c57", scale=1.0):
    m, nt, b = new_mat(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    n1 = nt.nodes.new("ShaderNodeTexNoise")
    n1.inputs["Scale"].default_value = 1.2 * scale
    n1.inputs["Detail"].default_value = 10
    n1.inputs["Roughness"].default_value = 0.65
    nt.links.new(tc.outputs["Object"], n1.inputs["Vector"])
    vor = nt.nodes.new("ShaderNodeTexVoronoi")
    vor.inputs["Scale"].default_value = 3.0 * scale
    nt.links.new(tc.outputs["Object"], vor.inputs["Vector"])
    speck = nt.nodes.new("ShaderNodeTexNoise")
    speck.inputs["Scale"].default_value = 30 * scale
    speck.inputs["Detail"].default_value = 2
    nt.links.new(tc.outputs["Object"], speck.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (*srgb(dark), 1)
    ramp.color_ramp.elements[1].color = (*srgb(base), 1)
    ramp.color_ramp.elements[0].position = 0.3
    ramp.color_ramp.elements[1].position = 0.7
    add = nt.nodes.new("ShaderNodeMath")
    add.operation = "MULTIPLY_ADD"
    nt.links.new(speck.outputs["Fac"], add.inputs[0])
    add.inputs[1].default_value = 0.4
    nt.links.new(n1.outputs["Fac"], add.inputs[2])
    nt.links.new(add.outputs[0], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.8
    h = nt.nodes.new("ShaderNodeMath")
    h.operation = "ADD"
    nt.links.new(n1.outputs["Fac"], h.inputs[0])
    nt.links.new(vor.outputs["Distance"], h.inputs[1])
    add_bump(m, h.outputs[0], 0.6, 0.2)
    return m


def brushed_metal(name, color="b8bec6", rough=0.32, aniso_scale=60.0):
    m, nt, b = new_mat(name)
    b.inputs["Base Color"].default_value = (*srgb(color), 1)
    b.inputs["Metallic"].default_value = 1.0
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (aniso_scale * 0.02, aniso_scale, aniso_scale)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 2.0
    nz.inputs["Detail"].default_value = 6
    nt.links.new(mp.outputs[0], nz.inputs["Vector"])
    r = nt.nodes.new("ShaderNodeMapRange")
    r.inputs["To Min"].default_value = rough * 0.7
    r.inputs["To Max"].default_value = rough * 1.3
    nt.links.new(nz.outputs["Fac"], r.inputs["Value"])
    nt.links.new(r.outputs[0], b.inputs["Roughness"])
    add_bump(m, nz.outputs["Fac"], 0.08, 0.02)
    return m


def glass(name, tint="a9dcf5"):
    m, nt, b = new_mat(name)
    b.inputs["Base Color"].default_value = (*srgb(tint), 1)
    # Solid frosted-glass look (prop.gd draws it slightly translucent), so
    # bars stay readable against dark tunnels.
    b.inputs["Roughness"].default_value = 0.12
    b.inputs["Coat Weight"].default_value = 1.0
    b.inputs["Subsurface Weight"].default_value = 0.4
    b.inputs["Subsurface Radius"].default_value = (0.6, 0.8, 1.0)
    b.inputs["IOR"].default_value = 1.45
    return m


def beveled_box(name, size, bevel, segs=4, loc=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = size
    bpy.ops.object.transform_apply(scale=True)
    mod = ob.modifiers.new("bev", "BEVEL")
    mod.width = bevel
    mod.segments = segs
    mod.limit_method = "NONE"
    smooth_all(ob)
    ob.data.shade_smooth()
    return ob


def save(path, samples=None):
    sc = bpy.context.scene
    if samples:
        sc.cycles.samples = samples
    os.makedirs(os.path.dirname(path), exist_ok=True)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


# --------------------------------------------------------------------------
# props (dimensions in game px / 10)

def crate():
    """52x52 wooden crate: frame boards, X brace, nails."""
    reset(5.2, 5.2, 24)
    planks = wood("Planks", "c99a63", "8c5d35")
    frame = wood("Frame", "b07c48", "6e4424", 1.3)
    nail = brushed_metal("Nail", "8d8f93", 0.45)
    s = 5.2
    beveled_box("Back", (s * 0.9, 0.4, s * 0.9), 0.05, loc=(0, 0.45, 0)).data.materials.append(planks)
    # horizontal planks with gaps
    for i in range(4):
        z = -s * 0.36 + i * s * 0.24
        b = beveled_box("Plank", (s * 0.9, 0.35, s * 0.21), 0.05, loc=(0, 0.0, z))
        b.data.materials.append(planks)
        b.rotation_euler.y = random.uniform(-0.01, 0.01)
    bw = s * 0.15
    for x, z, w, h in [(0, s / 2 - bw / 2, s, bw), (0, -s / 2 + bw / 2, s, bw),
                       (-s / 2 + bw / 2, 0, bw, s - 2 * bw), (s / 2 - bw / 2, 0, bw, s - 2 * bw)]:
        b = beveled_box("Frame", (w, 0.5, h), 0.07, loc=(x, -0.18, z))
        b.data.materials.append(frame)
    inner = s - 2 * bw
    diag = math.hypot(inner, inner)
    for sgn in (-1, 1):
        b = beveled_box("Brace", (diag * 0.98, 0.42, bw * 0.85), 0.06, loc=(0, -0.12 - (0.02 if sgn > 0 else 0), 0))
        b.rotation_euler.y = sgn * math.radians(45)
        b.data.materials.append(frame)
    for x in (-1, 1):
        for z in (-1, 1):
            bpy.ops.mesh.primitive_uv_sphere_add(radius=0.11, location=(x * (s / 2 - bw / 2), -0.45, z * (s / 2 - bw / 2)))
            n = bpy.context.active_object
            n.scale.y = 0.4
            smooth_all(n)
            n.data.materials.append(nail)


def boulder(seed=3):
    """Round rock, radius 24 (frame 48x48)."""
    reset(5.0, 5.0, 40)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=6, radius=2.25)
    ob = bpy.context.active_object
    tex = bpy.data.textures.new("RockDisp", "VORONOI")
    tex.noise_scale = 1.1
    tex.distance_metric = "DISTANCE"
    d = ob.modifiers.new("disp", "DISPLACE")
    d.texture = tex
    d.strength = -0.25
    tex2 = bpy.data.textures.new("RockDisp2", "CLOUDS")
    tex2.noise_scale = 0.5
    tex2.noise_depth = 4
    d2 = ob.modifiers.new("disp2", "DISPLACE")
    d2.texture = tex2
    d2.strength = 0.18
    ob.scale = (1.0, 0.8, 0.96)
    ob.rotation_euler = (0.3 * seed, 0.7 * seed, 0.2)
    smooth_all(ob)
    ob.data.materials.append(stone("Rock", "9a9a8e", "5a5a52"))
    return ob


def bar_strip(kind):
    """Nine-patch strip, 256x20 game px (glass) or 256x16 (plank), 2x render."""
    if kind == "glass":
        reset(25.6, 2.0, 20, samples=192)
        g = beveled_box("Glass", (25.6, 1.4, 2.0), 0.5, 6)
        g.data.materials.append(glass("Glass"))
    else:
        reset(25.6, 1.6, 20)
        p = beveled_box("Plank", (25.6, 1.4, 1.6), 0.18, 3)
        p.data.materials.append(wood("PlankWood", "c48a52", "84552f", 0.7))


def spike():
    """One steel spike, 24 wide x 28 tall (tip at top), 4x render."""
    reset(2.4, 2.8, 40)
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=1.05, radius2=0.0, depth=2.7, location=(0, 0, -0.05))
    c = bpy.context.active_object
    c.rotation_euler.z = math.radians(30)
    mod = c.modifiers.new("bev", "BEVEL")
    mod.width = 0.04
    mod.segments = 2
    mod.limit_method = "ANGLE"
    c.data.materials.append(brushed_metal("Steel", "c9ccd2", 0.22))
    # rusty-red tip band so spikes read as dangerous at a glance
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=0.33, radius2=0.0, depth=0.85, location=(0, -0.0, 0.88))
    t = bpy.context.active_object
    t.rotation_euler.z = math.radians(30)
    t.scale = (1.04, 1.04, 1.0)
    t.data.materials.append(plain("Tip", srgb("c8283c"), rough=0.35, metal=0.6))


def spike_base():
    """Steel base plate strip, 256x14, 2x render."""
    reset(25.6, 1.4, 20)
    b = beveled_box("Base", (25.6, 1.6, 1.4), 0.2, 3)
    b.data.materials.append(brushed_metal("Plate", "7e848c", 0.38))
    m = plain("Rivet", srgb("aeb3ba"), rough=0.3, metal=1.0)
    for i in range(16):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.18, location=(-12.0 + i * 1.6, -0.75, 0))
        r = bpy.context.active_object
        r.scale.y = 0.5
        smooth_all(r)
        r.data.materials.append(m)


def pivot():
    """Seesaw stand: triangle apex at (0,0), base 48 wide at y=+42 (frame 48x44)."""
    reset(4.8, 4.4, 30)
    bm = bmesh.new()
    pts = [(0, 0.0 + 2.2 - 0.2), (-2.35, 2.2 - 4.3), (2.35, 2.2 - 4.3)]
    vs = [bm.verts.new((x, -0.5, z)) for x, z in pts] + [bm.verts.new((x, 0.5, z)) for x, z in pts]
    bm.faces.new((vs[0], vs[1], vs[2]))
    bm.faces.new((vs[5], vs[4], vs[3]))
    for i in range(3):
        j = (i + 1) % 3
        bm.faces.new((vs[i], vs[i + 3], vs[j + 3], vs[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("Pivot")
    bm.to_mesh(me)
    ob = link(bpy.data.objects.new("Pivot", me))
    mod = ob.modifiers.new("bev", "BEVEL")
    mod.width = 0.15
    mod.segments = 4
    ob.data.materials.append(brushed_metal("Iron", "6f7780", 0.45))
    # darker inset panel, same triangle shrunk toward its centroid
    cz = sum(z for _, z in pts) / 3
    bm = bmesh.new()
    ivs = [bm.verts.new((x * 0.5, -0.56, cz + (z - cz) * 0.5)) for x, z in pts]
    bm.faces.new(ivs)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("Inset")
    bm.to_mesh(me)
    ins = link(bpy.data.objects.new("Inset", me))
    if ins.data.polygons[0].normal.y > 0:
        ins.data.flip_normals()
    ins.data.materials.append(plain("Inset", srgb("3c4148"), rough=0.6, metal=0.8))


def bolt():
    """Hex bolt head, radius 8 (frame 16x16), 6x render."""
    reset(1.7, 1.7, 60)
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=0.82, depth=0.2, location=(0, 0.1, 0),
                                        rotation=(math.radians(90), 0, 0))
    w = bpy.context.active_object
    smooth_all(w)
    w.data.materials.append(brushed_metal("Washer", "a7adb5", 0.3))
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.6, depth=0.35, location=(0, -0.15, 0),
                                        rotation=(math.radians(90), 0, 0))
    h = bpy.context.active_object
    mod = h.modifiers.new("bev", "BEVEL")
    mod.width = 0.06
    mod.segments = 3
    h.data.materials.append(brushed_metal("Hex", "c5cad1", 0.25))


def saw():
    """Circular saw blade, outer radius 28 (frame 56x56), 4x render."""
    reset(5.8, 5.8, 40, samples=160)
    bm = bmesh.new()
    teeth = 24
    outline = []
    for i in range(teeth):
        a0 = 2 * math.pi * i / teeth
        a1 = a0 + 2 * math.pi / teeth * 0.72
        outline.append((math.cos(a0) * 2.25, math.sin(a0) * 2.25))
        outline.append((math.cos(a1) * 2.85, math.sin(a1) * 2.85))
        a2 = a0 + 2 * math.pi / teeth * 0.82
        outline.append((math.cos(a2) * 2.3, math.sin(a2) * 2.3))
    top = [bm.verts.new((x, -0.08, z)) for x, z in outline]
    bot = [bm.verts.new((x, 0.08, z)) for x, z in outline]
    bm.faces.new(top)
    bm.faces.new(list(reversed(bot)))
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((top[i], bot[i], bot[j], top[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("Blade")
    bm.to_mesh(me)
    blade = link(bpy.data.objects.new("Blade", me))
    # radial brushed steel
    m, nt, b = new_mat("BladeSteel")
    b.inputs["Base Color"].default_value = (*srgb("d3d7dd"), 1)
    b.inputs["Metallic"].default_value = 1.0
    tc = nt.nodes.new("ShaderNodeTexCoord")
    grad = nt.nodes.new("ShaderNodeTexGradient")
    grad.gradient_type = "RADIAL"
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    comb = nt.nodes.new("ShaderNodeCombineXYZ")
    nt.links.new(tc.outputs["Object"], sep.inputs[0])
    nt.links.new(sep.outputs["X"], comb.inputs["X"])
    nt.links.new(sep.outputs["Z"], comb.inputs["Y"])
    nt.links.new(comb.outputs[0], grad.inputs["Vector"])
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 3.0
    nz.inputs["Detail"].default_value = 8
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (300, 1, 1)
    nt.links.new(grad.outputs["Fac"], mp.inputs["Vector"])
    nt.links.new(mp.outputs[0], nz.inputs["Vector"])
    rr = nt.nodes.new("ShaderNodeMapRange")
    rr.inputs["To Min"].default_value = 0.12
    rr.inputs["To Max"].default_value = 0.32
    nt.links.new(nz.outputs["Fac"], rr.inputs["Value"])
    nt.links.new(rr.outputs[0], b.inputs["Roughness"])
    add_bump(m, nz.outputs["Fac"], 0.1, 0.02)
    blade.data.materials.append(m)
    # painted red hub with warning ring + arbor hole
    bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=1.5, depth=0.22, location=(0, 0, 0),
                                        rotation=(math.radians(90), 0, 0))
    hub = bpy.context.active_object
    mod = hub.modifiers.new("bev", "BEVEL")
    mod.width = 0.05
    mod.segments = 3
    hub.data.materials.append(plain("HubPaint", srgb("d6402c"), rough=0.35, coat=0.6))
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=0.55, depth=0.3, location=(0, 0, 0),
                                        rotation=(math.radians(90), 0, 0))
    nut = bpy.context.active_object
    nut.data.materials.append(brushed_metal("Nut", "9aa0a8", 0.3))
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.22, depth=0.4, location=(0, -0.02, 0),
                                        rotation=(math.radians(90), 0, 0))
    bpy.context.active_object.data.materials.append(plain("Hole", (0.01, 0.01, 0.01), rough=0.8))
    # gullet slots (dark) for detail
    for i in range(6):
        a = 2 * math.pi * i / 6
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.12, depth=0.2,
                                            location=(math.cos(a) * 1.95, -0.02, math.sin(a) * 1.95),
                                            rotation=(math.radians(90), 0, 0))
        bpy.context.active_object.data.materials.append(plain("Slot", (0.02, 0.02, 0.02), rough=0.8))


def heart():
    """Glossy 3D heart, 128px square (prop.gd scales it)."""
    reset(3.4, 3.4, 38)
    bm = bmesh.new()
    pts = []
    for i in range(96):
        t = 2 * math.pi * i / 96
        x = 16 * math.sin(t) ** 3
        z = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x / 17.0 * 1.5, 0, (z + 2.5) / 17.0 * 1.5))
    vs = [bm.verts.new(p) for p in pts]
    f = bm.faces.new(vs)
    bmesh.ops.triangulate(bm, faces=[f])
    me = bpy.data.meshes.new("Heart")
    bm.to_mesh(me)
    ob = link(bpy.data.objects.new("Heart", me))
    so = ob.modifiers.new("solid", "SOLIDIFY")
    so.thickness = 0.5
    so.offset = 0
    ob.modifiers.new("rem", "REMESH").voxel_size = 0.03
    sm = ob.modifiers.new("smooth", "CORRECTIVE_SMOOTH")
    sm.iterations = 30
    sm.scale = 1.0
    inf = ob.modifiers.new("inflate", "CAST")
    inf.factor = 0.35
    inf.use_z = False
    inf.use_x = False
    smooth_all(ob)
    m = plain("Love", srgb("ec4899"), rough=0.15, coat=1.0)
    m.node_tree.nodes["Principled BSDF"].inputs["Subsurface Weight"].default_value = 0.2
    ob.data.materials.append(m)


# --------------------------------------------------------------------------
# terrain textures: seamless via 4D noise on a torus (cos/sin of u and v)

def _torus_coords(nt, scale):
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["UV"], sep.inputs[0])
    out = []
    for comp in ("X", "Y"):
        ang = nt.nodes.new("ShaderNodeMath")
        ang.operation = "MULTIPLY"
        ang.inputs[1].default_value = 2 * math.pi
        nt.links.new(sep.outputs[comp], ang.inputs[0])
        for fn in ("COSINE", "SINE"):
            f = nt.nodes.new("ShaderNodeMath")
            f.operation = fn
            nt.links.new(ang.outputs[0], f.inputs[0])
            s = nt.nodes.new("ShaderNodeMath")
            s.operation = "MULTIPLY"
            s.inputs[1].default_value = scale
            nt.links.new(f.outputs[0], s.inputs[0])
            out.append(s.outputs[0])
    v = nt.nodes.new("ShaderNodeCombineXYZ")
    nt.links.new(out[0], v.inputs["X"])
    nt.links.new(out[1], v.inputs["Y"])
    nt.links.new(out[2], v.inputs["Z"])
    return v.outputs[0], out[3]


def _noise4(nt, vec, w, scale, detail=6, rough=0.55):
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.noise_dimensions = "4D"
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    n.inputs["Roughness"].default_value = rough
    nt.links.new(vec, n.inputs["Vector"])
    nt.links.new(w, n.inputs["W"])
    return n.outputs["Fac"]


def _voronoi4(nt, vec, w, scale, feature="F1"):
    v = nt.nodes.new("ShaderNodeTexVoronoi")
    v.voronoi_dimensions = "4D"
    v.feature = feature
    v.inputs["Scale"].default_value = scale
    nt.links.new(vec, v.inputs["Vector"])
    nt.links.new(w, v.inputs["W"])
    return v


def terrain_tile(kind, size_px=512):
    """Seamless 512px tile. kind: soil | tunnel | bedrock."""
    reset(10, 10, size_px / 10.0, samples=64)
    sc = bpy.context.scene
    sc.render.film_transparent = False
    bpy.ops.mesh.primitive_plane_add(size=10, location=(0, 0, 0), rotation=(math.radians(90), 0, 0))
    plane = bpy.context.active_object
    m, nt, b = new_mat("Ground")
    vec, w = _torus_coords(nt, 1.0)
    b.inputs["Roughness"].default_value = 0.95
    if kind in ("soil", "tunnel"):
        big = _noise4(nt, vec, w, 1.4, 6)
        fine = _noise4(nt, vec, w, 9.0, 8, 0.7)
        warp = nt.nodes.new("ShaderNodeTexNoise")
        warp.noise_dimensions = "4D"
        warp.inputs["Scale"].default_value = 4.0
        nt.links.new(vec, warp.inputs["Vector"])
        nt.links.new(w, warp.inputs["W"])
        wsub = nt.nodes.new("ShaderNodeVectorMath")
        wsub.operation = "MULTIPLY_ADD"
        nt.links.new(warp.outputs["Color"], wsub.inputs[0])
        wsub.inputs[1].default_value = (0.35, 0.35, 0.35)
        nt.links.new(vec, wsub.inputs[2])
        pebbles = _voronoi4(nt, wsub.outputs[0], w, 3.2)
        peb_mask = nt.nodes.new("ShaderNodeMapRange")
        peb_mask.inputs["From Min"].default_value = 0.37
        peb_mask.inputs["From Max"].default_value = 0.3
        nt.links.new(pebbles.outputs["Distance"], peb_mask.inputs["Value"])
        grit = _voronoi4(nt, vec, w, 26.0)
        grit_mask = nt.nodes.new("ShaderNodeMapRange")
        grit_mask.inputs["From Min"].default_value = 0.4
        grit_mask.inputs["From Max"].default_value = 0.3
        nt.links.new(grit.outputs["Distance"], grit_mask.inputs["Value"])
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        if kind == "soil":
            c0, c1 = srgb("6b4126"), srgb("b27a4c")
        else:
            c0, c1 = srgb("26150c"), srgb("4a2c1a")
        ramp.color_ramp.elements[0].color = (*c0, 1)
        ramp.color_ramp.elements[1].color = (*c1, 1)
        mixv = nt.nodes.new("ShaderNodeMath")
        mixv.operation = "MULTIPLY_ADD"
        nt.links.new(fine, mixv.inputs[0])
        mixv.inputs[1].default_value = 0.45
        nt.links.new(big, mixv.inputs[2])
        sub = nt.nodes.new("ShaderNodeMath")
        sub.operation = "SUBTRACT"
        nt.links.new(mixv.outputs[0], sub.inputs[0])
        sub.inputs[1].default_value = 0.2
        nt.links.new(sub.outputs[0], ramp.inputs["Fac"])
        # pebbles: greyish stones tinted by their cell color
        pc = nt.nodes.new("ShaderNodeMix")
        pc.data_type = "RGBA"
        pc.blend_type = "MIX"
        nt.links.new(peb_mask.outputs[0], pc.inputs["Factor"])
        nt.links.new(ramp.outputs["Color"], pc.inputs["A"])
        stone_col = nt.nodes.new("ShaderNodeMix")
        stone_col.data_type = "RGBA"
        stone_col.inputs["Factor"].default_value = 0.55
        stone_col.inputs["A"].default_value = (*srgb("8a7a68" if kind == "soil" else "3a2c22"), 1)
        psep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(pebbles.outputs["Color"], psep.inputs[0])
        ptone = nt.nodes.new("ShaderNodeValToRGB")
        ptone.color_ramp.elements[0].color = (*srgb("5e5048" if kind == "soil" else "2a211c"), 1)
        ptone.color_ramp.elements[1].color = (*srgb("b8a896" if kind == "soil" else "5a4a3e"), 1)
        nt.links.new(psep.outputs[0], ptone.inputs["Fac"])
        nt.links.new(ptone.outputs["Color"], stone_col.inputs["B"])
        nt.links.new(stone_col.outputs[2], pc.inputs["B"])
        gc = nt.nodes.new("ShaderNodeMix")
        gc.data_type = "RGBA"
        gc.blend_type = "MULTIPLY"
        gm = nt.nodes.new("ShaderNodeMath")
        gm.operation = "MULTIPLY"
        gm.inputs[1].default_value = 0.5
        nt.links.new(grit_mask.outputs[0], gm.inputs[0])
        nt.links.new(gm.outputs[0], gc.inputs["Factor"])
        nt.links.new(pc.outputs[2], gc.inputs["A"])
        gc.inputs["B"].default_value = (0.55, 0.5, 0.45, 1)
        nt.links.new(gc.outputs[2], b.inputs["Base Color"])
        h = nt.nodes.new("ShaderNodeMath")
        h.operation = "MULTIPLY_ADD"
        nt.links.new(peb_mask.outputs[0], h.inputs[0])
        h.inputs[1].default_value = 0.6
        nt.links.new(fine, h.inputs[2])
        add_bump(m, h.outputs[0], 0.7 if kind == "soil" else 0.4, 0.15)
    else:  # bedrock: packed cool cobbles with dark mortar
        cob = _voronoi4(nt, vec, w, 2.2, "DISTANCE_TO_EDGE")
        cell = _voronoi4(nt, vec, w, 2.2)
        fine = _noise4(nt, vec, w, 12.0, 8, 0.7)
        edge = nt.nodes.new("ShaderNodeMapRange")
        edge.inputs["From Min"].default_value = 0.0
        edge.inputs["From Max"].default_value = 0.09
        nt.links.new(cob.outputs["Distance"], edge.inputs["Value"])
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].color = (*srgb("4e4e58"), 1)
        ramp.color_ramp.elements[1].color = (*srgb("8c8c96"), 1)
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(cell.outputs["Color"], sep.inputs[0])
        mv = nt.nodes.new("ShaderNodeMath")
        mv.operation = "MULTIPLY_ADD"
        nt.links.new(fine, mv.inputs[0])
        mv.inputs[1].default_value = 0.35
        nt.links.new(sep.outputs[0], mv.inputs[2])
        nt.links.new(mv.outputs[0], ramp.inputs["Fac"])
        mortar = nt.nodes.new("ShaderNodeMix")
        mortar.data_type = "RGBA"
        nt.links.new(edge.outputs[0], mortar.inputs["Factor"])
        mortar.inputs["A"].default_value = (*srgb("1e1a1c"), 1)
        nt.links.new(ramp.outputs["Color"], mortar.inputs["B"])
        nt.links.new(mortar.outputs[2], b.inputs["Base Color"])
        h = nt.nodes.new("ShaderNodeMath")
        h.operation = "MULTIPLY_ADD"
        nt.links.new(fine, h.inputs[0])
        h.inputs[1].default_value = 0.15
        nt.links.new(edge.outputs[0], h.inputs[2])
        add_bump(m, h.outputs[0], 0.9, 0.3)
        b.inputs["Roughness"].default_value = 0.75
    plane.data.materials.append(m)
    # flat, even top-left light so the tile stays seamless
    for ob in list(bpy.data.objects):
        if ob.type == "LIGHT":
            bpy.data.objects.remove(ob, do_unlink=True)
    sd = bpy.data.lights.new("Sun", "SUN")
    sd.energy = 3.2
    sd.angle = math.radians(8)
    sun = link(bpy.data.objects.new("Sun", sd))
    sun.rotation_euler = (Vector((0, 0, 0)) - Vector((-1, -1.4, 1.2))).to_track_quat("-Z", "Y").to_euler()
    sc.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.35


def render_all(project_dir, only=None):
    props = os.path.join(project_dir, "assets", "sprites", "props")
    terr = os.path.join(project_dir, "assets", "sprites", "terrain")
    jobs = [
        ("crate", crate, props), ("boulder", boulder, props), ("glass", lambda: bar_strip("glass"), props),
        ("plank", lambda: bar_strip("plank"), props), ("spike", spike, props), ("spike_base", spike_base, props),
        ("pivot", pivot, props), ("bolt", bolt, props), ("saw", saw, props), ("heart", heart, props),
        ("soil", lambda: terrain_tile("soil"), terr), ("tunnel", lambda: terrain_tile("tunnel"), terr),
        ("bedrock", lambda: terrain_tile("bedrock"), terr),
    ]
    for name, fn, folder in jobs:
        if only and name not in only:
            continue
        random.seed(7)
        fn()
        save(os.path.join(folder, name + ".png"))
