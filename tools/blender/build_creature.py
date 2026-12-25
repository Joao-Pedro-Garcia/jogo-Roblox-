"""Constrói uma criatura: esculpe por SDF, reduz, pinta por vértice, grava a malha compacta (Luau), GLB, .blend e um render.
blender -b -P tools/blender/build_creature.py -- surdina rigs.json [--no-render]"""
import base64, json, math, os, sys
import bpy, numpy as np
from mathutils import Matrix, Vector
here = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, here); root = os.path.dirname(os.path.dirname(here))
import creatures_a, creatures_b
a = sys.argv[sys.argv.index("--") + 1:]; kind = a[0]; rigs = json.load(open(a[1])); rig = rigs[kind]
segs = getattr(creatures_a, kind, None) or getattr(creatures_b, kind); segs = segs()
AX = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
def mat(c): return Matrix(((c[3], c[4], c[5], c[0]), (c[6], c[7], c[8], c[1]), (c[9], c[10], c[11], c[2]), (0, 0, 0, 1)))
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
jointof = {s["name"]: s for s in rig["segments"]}; missing = [n for n in jointof if n not in segs]; extra = [n for n in segs if n not in jointof]
lua, total, objs = [], 0, []
b64 = lambda x: base64.b64encode(x.tobytes()).decode()
m = bpy.data.materials.new("pele"); m.use_nodes = True; nt = m.node_tree; at = nt.nodes.new("ShaderNodeVertexColor"); at.layer_name = "Cor"; nt.links.new(at.outputs[0], nt.nodes["Principled BSDF"].inputs["Base Color"]); nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = .78
for name, s in segs.items():
    if name in extra: continue
    V, Q = s.mesh()
    me = bpy.data.meshes.new(name); me.from_pydata(V.tolist(), [], Q.tolist()); ob = bpy.data.objects.new(name, me); sc.collection.objects.link(ob); bpy.context.view_layer.objects.active = ob
    t = ob.modifiers.new("t", "TRIANGULATE"); d = ob.modifiers.new("d", "DECIMATE"); d.ratio = min(1, s.tris / (len(Q) * 2)); d.use_collapse_triangulate = True
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    v = np.empty(len(ev.vertices) * 3, np.float32); ev.vertices.foreach_get("co", v); v = v.reshape(-1, 3)
    f = np.array([p.vertices[:] for p in ev.polygons if len(p.vertices) == 3], np.int64)
    f = f[np.unique(np.sort(f, 1), axis=0, return_index=True)[1]]  # face dobrada pela redução
    N, C = s.shade(v, True); P = s.place(v)
    # sentido das faces: anti-horário visto de fora
    n = np.cross(P[f[:, 1]] - P[f[:, 0]], P[f[:, 2]] - P[f[:, 0]]); wrong = (n * N[f].mean(1)).sum(1) < 0
    if wrong.mean() > .5: f = f[:, ::-1]
    scale = float(np.abs(P).max()); j = jointof[name]; total += len(f)
    lua.append(f'\t\t["{name}"] = {{\n\t\t\tjoint = "{j["joint"]}",\n\t\t\toffset = {{ 0, 0, 0 }},\n\t\t\tscale = {scale:.6g},\n\t\t\tmaterial = "{j["material"]}",\n\t\t\tpositions = "{b64(np.round(P / scale * 32767).astype("<i2"))}",\n\t\t\tnormals = "{b64(np.round(N * 127).astype("i1"))}",\n\t\t\tcolors = "{b64(np.round(C * 255).astype("u1"))}",\n\t\t\tindices = "{b64(f.astype("<u2"))}",\n\t\t}},')
    bpy.data.objects.remove(ob); me = bpy.data.meshes.new(name); me.from_pydata(P.tolist(), [], f.tolist()); me.polygons.foreach_set("use_smooth", [True] * len(f)); me.normals_split_custom_set_from_vertices(N.tolist())
    ca = me.color_attributes.new("Cor", "FLOAT_COLOR", "POINT"); lin = np.where(C <= .04045, C / 12.92, ((C + .055) / 1.055) ** 2.4); ca.data.foreach_set("color", np.c_[lin, np.ones(len(C))].astype(np.float32).ravel()); me.materials.append(m)
    ob = bpy.data.objects.new(name, me); ob["junta"] = j["joint"]; sc.collection.objects.link(ob); objs.append((ob, j["joint"]))
out = f'{root}/src/client/Creatures/Meshes/{rig["file"]}.luau'
open(out, "w").write("--!strict\n-- GERADO por tools/blender/build_creature.py a partir de tools/blender/creatures_*.py. Não editar à mão.\nreturn {\n\tversion = 1,\n\tsegments = {\n" + "\n".join(lua) + "\n\t},\n} :: any\n")
print(f"MALHA {kind}: {len(segs)} segmentos, {total} triangulos, {os.path.getsize(out) // 1024} KB, sem malha: {missing}, a mais: {extra}")
os.makedirs(f"{root}/assets/criaturas", exist_ok=True)
for ob, j in objs: ob.matrix_world = AX @ mat(rig["rest"][j])
bpy.ops.export_scene.gltf(filepath=f'{root}/assets/criaturas/{rig["file"]}.glb', export_format="GLB", export_animations=False)
for ob, j in objs: ob.matrix_world = AX @ mat(rig["pose"][j])
# palco: chão, parede e duas luzes de corredor
root_z = rig["pose"]["root"][2]
bb = [ob.matrix_world @ Vector(c) for ob, _ in objs for c in ob.bound_box]; lo = Vector([min(p[i] for p in bb) for i in range(3)]); hi = Vector([max(p[i] for p in bb) for i in range(3)]); mid = (lo + hi) / 2; h = max(hi.z - lo.z, (hi.x - lo.x) * .8)
def plane(size, loc, rot, col):
    q = bpy.data.meshes.new("p"); q.from_pydata([(-size, -size, 0), (size, -size, 0), (size, size, 0), (-size, size, 0)], [], [(0, 1, 2, 3)]); mm = bpy.data.materials.new("p"); mm.use_nodes = True; mm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*col, 1); q.materials.append(mm); o = bpy.data.objects.new("palco", q); o.location = loc; o.rotation_euler = rot; sc.collection.objects.link(o)
plane(60, (mid.x, mid.y, 0), (0, 0, 0), (.09, .085, .07)); plane(60, (mid.x, lo.y - 5, 0), (math.pi / 2, 0, 0), (.13, .13, .10))
def light(loc, e, size, col):
    q = bpy.data.lights.new("l", "AREA"); q.energy = e; q.size = size; q.color = col; o = bpy.data.objects.new("l", q); o.location = loc; o.rotation_euler = (mid - Vector(loc)).to_track_quat("-Z", "Y").to_euler(); sc.collection.objects.link(o)
light((mid.x - h * .55, mid.y + h * .8, hi.z + h * .45), h * h * 11, 2, (1, .83, .6)); light((mid.x + h * .9, mid.y - h * .3, mid.z + h * .3), h * h * 7, 1.5, (.55, .75, .85)); light((mid.x, mid.y + h * 1.6, mid.z), h * h * 1.6, 4, (1, .95, .85))
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); cam.data.angle = math.radians(38); sc.collection.objects.link(cam); sc.camera = cam; dist = h * 1.75
cam.location = (mid.x - dist * .42, mid.y + dist, mid.z * .92); cam.rotation_euler = (mid - cam.location).to_track_quat("-Z", "Y").to_euler()
sc.render.engine = "CYCLES"; sc.cycles.samples = 24; sc.cycles.use_denoising = True; sc.cycles.max_bounces = 2; sc.render.resolution_x, sc.render.resolution_y = 640, 760; w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.02, .025, .025, 1)
bpy.context.preferences.filepaths.save_version = 0; bpy.ops.wm.save_as_mainfile(filepath=f'{root}/assets/criaturas/{rig["file"]}.blend', compress=True)
if "--no-render" not in a:
    sc.render.filepath = f'/tmp/r/criatura_{kind}.png'; bpy.ops.render.render(write_still=True)
