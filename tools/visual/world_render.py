"""Desenha o mapa exportado pelo simulador (tools/sim/views.luau) no Blender/Cycles, como o Roblox desenharia: mesmas peças, cores e luzes.
blender -b -P tools/visual/world_render.py -- mapa.json pasta [indices "0,1"] [planta] [--samples 40]"""
import bpy, json, sys, math, os
from mathutils import Matrix, Vector
a = sys.argv[sys.argv.index("--") + 1:]
data = json.load(open(a[0])); out = a[1]; os.makedirs(out, exist_ok=True)
pick = [int(x) for x in a[2].split(",")] if len(a) > 2 and a[2] not in ("planta", "todos") else range(len(data["views"]))
plan = "planta" in a
samples = int(a[a.index("--samples") + 1]) if "--samples" in a else 40
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
# Roblox (Y para cima) -> Blender (Z para cima)
AX = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
def mat(c):
    return AX @ Matrix(((c[3], c[4], c[5], c[0]), (c[6], c[7], c[8], c[1]), (c[9], c[10], c[11], c[2]), (0, 0, 0, 1)))
def lin(v):
    v = max(0.0, min(1.0, v))
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
MATS = {}
ROUGH = {"Metal": (0.45, 0.75), "DiamondPlate": (0.4, 0.8), "CorrodedMetal": (0.8, 0.4), "Glass": (0.05, 0), "SmoothPlastic": (0.5, 0), "Marble": (0.3, 0), "Granite": (0.45, 0), "Wood": (0.6, 0), "WoodPlanks": (0.7, 0)}
GRAIN = {"Concrete": (3, 0.25), "Brick": (6, 0.3), "Wood": (4, 0.3), "WoodPlanks": (4, 0.35), "CorrodedMetal": (5, 0.7), "Fabric": (30, 0.18), "Marble": (2, 0.2), "Granite": (24, 0.3), "Slate": (5, 0.3), "Ground": (6, 0.5), "Sand": (14, 0.2), "Cardboard": (12, 0.15), "Leather": (16, 0.2), "Metal": (3, 0.12), "Plaster": (3, 0.12), "CeramicTiles": (2, 0.08), "Cobblestone": (4, 0.4), "Limestone": (4, 0.25), "Pavement": (6, 0.3)}
def material(p):
    key = (p["mat"], tuple(p["col"]), round(p["tr"], 2), round(p["refl"], 2))
    if key in MATS: return MATS[key]
    m = bpy.data.materials.new(p["mat"]); m.use_nodes = True
    n = m.node_tree.nodes; l = m.node_tree.links; b = n["Principled BSDF"]
    col = [lin(x) for x in p["col"]] + [1]
    r, metal = ROUGH.get(p["mat"], (0.85, 0))
    b.inputs["Roughness"].default_value = r; b.inputs["Metallic"].default_value = metal
    b.inputs["Base Color"].default_value = col
    if p["mat"] == "Neon":
        b.inputs["Emission Color"].default_value = col; b.inputs["Emission Strength"].default_value = 2.2; b.inputs["Base Color"].default_value = (0, 0, 0, 1)
    elif p["mat"] in GRAIN:
        scale, amt = GRAIN[p["mat"]]
        tc = n.new("ShaderNodeNewGeometry"); ns = n.new("ShaderNodeTexNoise"); ns.inputs["Scale"].default_value = scale * 0.25; ns.inputs["Detail"].default_value = 6
        l.new(tc.outputs["Position"], ns.inputs["Vector"])
        mx = n.new("ShaderNodeMix"); mx.data_type = "RGBA"; mx.inputs[6].default_value = [c * (1 - amt) for c in col[:3]] + [1]; mx.inputs[7].default_value = [min(1, c * (1 + amt)) for c in col[:3]] + [1]
        l.new(ns.outputs["Fac"], mx.inputs[0]); l.new(mx.outputs[2], b.inputs["Base Color"])
    if p["tr"] > 0.01: b.inputs["Alpha"].default_value = 1 - p["tr"]
    MATS[key] = m; return m
CUBE = [(-.5, -.5, -.5), (.5, -.5, -.5), (.5, .5, -.5), (-.5, .5, -.5), (-.5, -.5, .5), (.5, -.5, .5), (.5, .5, .5), (-.5, .5, .5)]
CF = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (0, 4, 7, 3)]
def cyl(n=14):
    v = [(s, .5 * math.cos(2 * math.pi * i / n), .5 * math.sin(2 * math.pi * i / n)) for s in (-.5, .5) for i in range(n)]
    f = [tuple(range(n))[::-1], tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    return v, f
def ball(u=12, w=8):
    v = [(0, .5, 0)]
    for j in range(1, w):
        t = math.pi * j / w
        for i in range(u): p = 2 * math.pi * i / u; v.append((.5 * math.sin(t) * math.cos(p), .5 * math.cos(t), .5 * math.sin(t) * math.sin(p)))
    v.append((0, -.5, 0)); f = []
    for i in range(u): f.append((0, 1 + (i + 1) % u, 1 + i))
    for j in range(w - 2):
        for i in range(u): a0 = 1 + j * u + i; b0 = 1 + j * u + (i + 1) % u; f.append((a0, b0, b0 + u, a0 + u))
    last = len(v) - 1; s = 1 + (w - 2) * u
    for i in range(u): f.append((last, s + i, s + (i + 1) % u))
    return v, f
WEDGE = ([(-.5, -.5, -.5), (.5, -.5, -.5), (.5, -.5, .5), (-.5, -.5, .5), (-.5, .5, .5), (.5, .5, .5)], [(0, 1, 2, 3), (3, 2, 5, 4), (0, 4, 5, 1), (0, 3, 4), (1, 5, 2)])
SH = {"Block": (CUBE, CF), "Cylinder": cyl(), "Ball": ball(), "Wedge": WEDGE}
import re, base64
import numpy as np
SCULPT = {}
def sculpt(kind):
    if kind not in SCULPT:
        path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../src/client/Creatures/Meshes", kind + ".luau"); SCULPT[kind] = {}
        if os.path.exists(path):
            for name, sc_, p_, c_, i_ in re.findall(r'\["([^"]+)"\] = \{.*?scale = ([\d.e-]+),.*?positions = "([^"]*)".*?colors = "([^"]*)".*?indices = "([^"]*)"', open(path).read(), re.S):
                v = np.frombuffer(base64.b64decode(p_), "<i2").reshape(-1, 3) * (float(sc_) / 32767); v = v - (v.min(0) + v.max(0)) / 2
                SCULPT[kind][name] = (v, np.frombuffer(base64.b64decode(c_), "u1").reshape(-1, 3) / 255, np.frombuffer(base64.b64decode(i_), "<u2").reshape(-1, 3))
    return SCULPT[kind]
SKIN = None
def creature(p):
    global SKIN
    if ".CriaturasVisiveis." not in p["path"] or p["c"] != "MeshPart": return False
    piece = sculpt(p["path"].split(".")[-1]).get(p["name"])
    if not piece: return False
    v, c, f = piece; span = np.maximum(v.max(0) - v.min(0), .05); v = v * (np.array(p["size"]) / span)
    me = bpy.data.meshes.new("k"); me.from_pydata(v.tolist(), [], f.tolist()); me.polygons.foreach_set("use_smooth", [True] * len(f))
    lin_ = np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4); a_ = me.color_attributes.new("Cor", "FLOAT_COLOR", "POINT"); a_.data.foreach_set("color", np.c_[lin_, np.ones(len(c))].astype(np.float32).ravel())
    if not SKIN:
        SKIN = bpy.data.materials.new("k"); SKIN.use_nodes = True; nt = SKIN.node_tree; at = nt.nodes.new("ShaderNodeVertexColor"); at.layer_name = "Cor"; nt.links.new(at.outputs[0], nt.nodes["Principled BSDF"].inputs["Base Color"]); nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = .75
    me.materials.append(SKIN); ob = bpy.data.objects.new("k", me); ob.matrix_world = mat(p["cf"]); sc.collection.objects.link(ob); return True
def build(parts, name, coll=None):
    parts = [p for p in parts if not creature(p)]
    for p in parts:
        if p.get("ltm"): p["tr"] = 1 - (1 - p["tr"]) * (1 - p["ltm"])
    groups = {}
    for p in parts: groups.setdefault(id(material(p)), (material(p), []))[1].append(p)
    for m, ps in groups.values():
        V, F, smooth = [], [], []
        for p in ps:
            shape = "Ball" if p.get("mesh") == "Sphere" else p["s"]
            vs, fs = SH.get(shape, SH["Block"]); M = mat(p["cf"]); s = p["size"]; o = len(V)
            V += [M @ Vector((x * s[0], y * s[1], z * s[2])) for x, y, z in vs]; F += [tuple(o + i for i in f) for f in fs]; smooth += [shape == "Ball" or (shape == "Cylinder" and len(f) == 4) for f in fs]
        me = bpy.data.meshes.new(name); me.from_pydata(V, [], F); me.polygons.foreach_set("use_smooth", smooth); me.materials.append(m)
        ob = bpy.data.objects.new(name, me); sc.collection.objects.link(ob)
parts = data["parts"]
FONT = {}
def texts(near):
    for t in data["texts"]:
        c = t["cf"]
        if near and (Vector((c[0], c[1], c[2])) - near).length > 55: continue
        s = t["size"]; face = t["face"]
        w, h, off, rot = {"Front": (s[0], s[1], (0, 0, -s[2] / 2 - .012), Matrix.Rotation(math.pi, 4, "Y")), "Back": (s[0], s[1], (0, 0, s[2] / 2 + .012), Matrix()), "Top": (s[0], s[2], (0, s[1] / 2 + .012, 0), Matrix.Rotation(-math.pi / 2, 4, "X")), "Left": (s[2], s[1], (-s[0] / 2 - .012, 0, 0), Matrix.Rotation(-math.pi / 2, 4, "Y")), "Right": (s[2], s[1], (s[0] / 2 + .012, 0, 0), Matrix.Rotation(math.pi / 2, 4, "Y"))}.get(face, (0, 0, 0, None))
        if not rot: continue
        lines = t["text"].split("\n"); longest = max(len(x) for x in lines) or 1
        size = t.get("scale") or min(h * .8 / len(lines), w * .95 / longest * 1.9)
        cu = bpy.data.curves.new("t", "FONT"); cu.body = t["text"]; cu.size = size; cu.align_x = "CENTER"; cu.align_y = "CENTER"
        m = bpy.data.materials.new("t"); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = [lin(x) for x in t["col"]] + [1]; cu.materials.append(m)
        ob = bpy.data.objects.new("t", cu); ob.matrix_world = mat(c) @ Matrix.Translation(off) @ rot; sc.collection.objects.link(ob)
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = samples; sc.cycles.use_denoising = True; sc.cycles.max_bounces = 2; sc.cycles.transparent_max_bounces = 8
sc.render.resolution_x, sc.render.resolution_y = [int(x) for x in os.environ.get("RES", "960x540").split("x")]
sc.view_settings.view_transform = "AgX"
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; bg = w.node_tree.nodes["Background"]
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam; cam.data.sensor_fit = "VERTICAL"
if plan:
    build([p for p in parts if p["cf"][1] - p["size"][1] / 2 < 9.5 and "Forro" not in p["name"]], "m")
    xs = [p["cf"][0] for p in parts]; zs = [p["cf"][2] for p in parts]; cx, cz = (min(xs) + max(xs)) / 2, (min(zs) + max(zs)) / 2
    cam.data.type = "ORTHO"; cam.data.sensor_fit = "AUTO"; cam.data.ortho_scale = max(xs) - min(xs) + 14; cam.data.clip_end = 1000
    cam.matrix_world = AX @ Matrix.Translation((cx, 300, cz)) @ Matrix.Rotation(-math.pi / 2, 4, "X")
    sc.render.resolution_x = 1600; sc.render.resolution_y = int(1600 * (max(zs) - min(zs) + 14) / (max(xs) - min(xs) + 14))
    bg.inputs[0].default_value = (1, 1, 1, 1); bg.inputs[1].default_value = 0.8
    sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); sun.data.energy = 2.2; sun.rotation_euler = (.5, .35, 0); sc.collection.objects.link(sun)
    sc.render.filepath = os.path.join(out, "planta.png"); bpy.ops.render.render(write_still=True); sys.exit()
for i in pick:
    v = data["views"][i]
    for o in list(sc.collection.objects):
        if o is not cam: bpy.data.objects.remove(o)
    eye = Vector(v["eye"]); E = AX @ eye.to_4d(); T = AX @ Vector(v.get("target", (0, 0, 0))).to_4d()
    build([p for p in parts if (Vector(p["cf"][:3]) - eye).length - max(p["size"]) / 2 < 75 and not (".Vitima" not in p["path"] and "Workspace.Bento" in p["path"]) and not ("Workspace.Ana" in p["path"])], "m"); texts(eye)
    if v.get("cam"): cam.matrix_world = mat(v["cam"])
    else: cam.location = E.to_3d(); cam.rotation_euler = (T.to_3d() - E.to_3d()).to_track_quat("-Z", "Y").to_euler()
    cam.data.angle = math.radians(v.get("fov", 72)); cam.data.clip_end = 400; cam.data.clip_start = 0.05
    am = v["ambient"]; bg.inputs[0].default_value = (0, 0, 0, 1); bg.inputs[1].default_value = 0
    # o ambiente do Roblox atravessa parede: aqui é uma luz sem sombra junto da câmera
    f = bpy.data.objects.new("amb", bpy.data.lights.new("amb", "SUN")); f.data.use_shadow = False
    for q, e in ((Vector((0, 0, -1)), 1.6), (Vector((0, 0, 1)), 1.0), (Vector((1, .3, 0)), 0.9), (Vector((-1, .2, 0)), 0.9), (Vector((.2, 1, 0)), 0.9), (Vector((.1, -1, 0)), 0.9)):
        f = bpy.data.objects.new("amb", bpy.data.lights.new("amb", "SUN")); f.data.color = [lin(x) for x in am]; f.data.energy = e * 2.4; f.data.use_shadow = False; f.rotation_euler = q.to_track_quat("-Z", "Y").to_euler(); sc.collection.objects.link(f)
    for L in v["lights"]:
        M = mat(L["cf"]); face = {"Bottom": (0, -1, 0), "Top": (0, 1, 0), "Front": (0, 0, -1), "Back": (0, 0, 1), "Left": (-1, 0, 0), "Right": (1, 0, 0)}[L["face"]]
        d = (M.to_3x3() @ Vector(face)).normalized(); s = L["size"]; half = abs(face[0]) * s[0] / 2 + abs(face[1]) * s[1] / 2 + abs(face[2]) * s[2] / 2
        e = L["brightness"] * L["range"] ** 1.35 * 5.5
        if L["type"] == "PointLight": q = bpy.data.lights.new("l", "POINT"); q.energy = e; q.shadow_soft_size = 0.4; pos = M.translation
        elif L["type"] == "SpotLight": q = bpy.data.lights.new("l", "SPOT"); q.energy = e * 1.6; q.spot_size = math.radians(min(L["angle"], 175)); q.spot_blend = 0.6; q.shadow_soft_size = 0.2; pos = M.translation + d * (half + 0.05)
        else:
            q = bpy.data.lights.new("l", "AREA"); q.energy = e * 1.2; q.shape = "RECTANGLE"; q.size = max(0.4, s[0]); q.size_y = max(0.4, s[2] if abs(face[1]) else s[1]); pos = M.translation + d * (half + 0.05)
        q.color = [lin(x) for x in L["col"]]
        o = bpy.data.objects.new("l", q); o.location = pos; o.rotation_euler = d.to_track_quat("-Z", "Y").to_euler(); sc.collection.objects.link(o)
    sc.view_settings.exposure = v["exposure"] + 0.3
    sc.render.filepath = os.path.join(out, f'{i:02d}_{v["name"]}.png'); bpy.ops.render.render(write_still=True)
