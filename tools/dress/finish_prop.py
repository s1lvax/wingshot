"""Finishes a Tripo export for the game. Blender 4.5:
  blender -b --factory-startup --python tools/dress/finish_prop.py -- in.glb out.glb [--long 3.0 | --height 2.3]
      [--yaw 90] [--tris 12000] [--tex 1024] [--tint r,g,b,amount]
      [--suffix _a | --only text | --exclude a,b] [--keep-islands 1]
Joins the parts, scales to real size (longest horizontal side or height, metres), puts the pivot at the middle of
the foot, drops loose bits, reduces to a triangle budget, resizes the textures and writes a plain GLB
(no mesh compression, no quantisation) that Godot reads."""
import bpy, sys, math
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
src, dst = argv[0], argv[1]
opt = {}
i = 2
while i < len(argv):
    opt[argv[i].lstrip("-")] = argv[i + 1]
    i += 2

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
# sets that come as several objects side by side: keep the ones asked for
if "suffix" in opt:
    meshes = [o for o in meshes if o.name.endswith(opt["suffix"])]
if "only" in opt:
    meshes = [o for o in meshes if opt["only"] in o.name]
if "exclude" in opt:
    meshes = [o for o in meshes if not any(x in o.name for x in opt["exclude"].split(","))]
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
    bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for o in list(bpy.context.scene.objects):
    if o != ob:
        bpy.data.objects.remove(o)

# loose bits: keep islands that hold at least 1.5% of the faces
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.00001)
bpy.ops.object.mode_set(mode="OBJECT")
import bmesh
bm = bmesh.new()
bm.from_mesh(ob.data)
bm.verts.ensure_lookup_table()
seen = set()
islands = []
for v in bm.verts:
    if v.index in seen:
        continue
    stack, isl = [v], []
    seen.add(v.index)
    while stack:
        c = stack.pop()
        isl.append(c)
        for e in c.link_edges:
            o2 = e.other_vert(c)
            if o2.index not in seen:
                seen.add(o2.index)
                stack.append(o2)
    islands.append(isl)
total = len(bm.verts)
drop = [v for isl in islands if len(isl) < total * 0.015 for v in isl]
if "keep-islands" in opt:
    drop = []
if drop and len(drop) < total * 0.2:
    bmesh.ops.delete(bm, geom=drop, context="VERTS")
    print("dropped loose verts:", len(drop))
bm.to_mesh(ob.data)
bm.free()

ob.rotation_mode = "XYZ"   # glTF objects arrive in quaternion mode, where the euler fields do nothing
if "pitch" in opt:   # lay a standing thing down
    ob.rotation_euler[0] = math.radians(float(opt["pitch"]))
    bpy.ops.object.transform_apply(rotation=True)
if "yaw" in opt:
    ob.rotation_euler[2] = math.radians(float(opt["yaw"]))
    bpy.ops.object.transform_apply(rotation=True)

def bounds():
    cs = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    mn = Vector((min(c.x for c in cs), min(c.y for c in cs), min(c.z for c in cs)))
    mx = Vector((max(c.x for c in cs), max(c.y for c in cs), max(c.z for c in cs)))
    return mn, mx

mn, mx = bounds()
size = mx - mn
if "long" in opt:
    s = float(opt["long"]) / max(size.x, size.y)
elif "height" in opt:
    s = float(opt["height"]) / size.z
else:
    s = 1.0
ob.scale = (s, s, s)
bpy.ops.object.transform_apply(scale=True)
mn, mx = bounds()
ob.location = (-(mn.x + mx.x) / 2, -(mn.y + mx.y) / 2, -mn.z)
bpy.ops.object.transform_apply(location=True)

tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
if "tris" in opt and tris > int(opt["tris"]):
    m = ob.modifiers.new("dec", "DECIMATE")
    m.ratio = int(opt["tris"]) / tris
    bpy.ops.object.modifier_apply(modifier="dec")

if "tex" in opt:
    t = int(opt["tex"])
    for im in bpy.data.images:
        if im.size[0] > t:
            im.scale(t, t)

if "tint" in opt:
    r, g, b, amt = [float(x) for x in opt["tint"].split(",")]
    for mat in ob.data.materials:
        if mat and mat.use_nodes:
            bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf and bsdf.inputs["Base Color"].is_linked:
                link = bsdf.inputs["Base Color"].links[0]
                mix = mat.node_tree.nodes.new("ShaderNodeMix")
                mix.data_type = "RGBA"
                mix.blend_type = "MULTIPLY"
                mix.inputs[0].default_value = amt
                mat.node_tree.links.new(link.from_socket, mix.inputs[6])
                mix.inputs[7].default_value = (r, g, b, 1)
                mat.node_tree.links.new(mix.outputs[2], bsdf.inputs["Base Color"])

mn, mx = bounds()
print("FINISHED size x=%.2f y=%.2f z=%.2f tris=%d" % (mx.x - mn.x, mx.y - mn.y, mx.z - mn.z, sum(len(p.vertices) - 2 for p in ob.data.polygons)))
ob.name = "prop"
bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_image_format="JPEG", export_jpeg_quality=88,
    export_draco_mesh_compression_enable=False, export_apply=True, export_yup=True)
