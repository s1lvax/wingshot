# Blender: describe a .blend (objects, meshes, materials, cameras, lights, animation). Run with:
#   blender -b --factory-startup --disable-autoexec file.blend --python inspect.py
import bpy, json
from mathutils import Vector
s = bpy.context.scene
out = {'file': bpy.data.filepath, 'engine': s.render.engine, 'res': [s.render.resolution_x, s.render.resolution_y],
       'unit': [s.unit_settings.system, s.unit_settings.scale_length], 'frames': [s.frame_start, s.frame_end],
       'camera': s.camera.name if s.camera else None, 'collections': [c.name for c in bpy.data.collections],
       'images': [(i.name, i.size[0], i.size[1], i.source) for i in bpy.data.images],
       'actions': [a.name for a in bpy.data.actions], 'texts': [t.name for t in bpy.data.texts],
       'world': bpy.data.worlds[0].name if bpy.data.worlds else None}
objs = []
lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
dg = bpy.context.evaluated_depsgraph_get()
tris_total = 0
for o in s.objects:
    e = {'name': o.name, 'type': o.type, 'parent': o.parent.name if o.parent else None,
         'loc': [round(v, 4) for v in o.matrix_world.translation], 'hide': o.hide_render,
         'coll': [c.name for c in o.users_collection]}
    if o.type == 'MESH':
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        e['verts'] = len(me.vertices); e['tris'] = len(me.loop_triangles)
        tris_total += e['tris']
        e['mods'] = [m.type for m in o.modifiers]
        e['mats'] = [m.material.name if m.material else None for m in o.material_slots]
        e['uv'] = [u.name for u in o.data.uv_layers]
        e['smooth'] = any(p.use_smooth for p in o.data.polygons)
        for c in ev.bound_box:
            w = ev.matrix_world @ Vector(c)
            for i in range(3):
                lo[i] = min(lo[i], w[i]); hi[i] = max(hi[i], w[i])
        e['dim'] = [round(v, 4) for v in o.dimensions]
        ev.to_mesh_clear()
    elif o.type == 'LIGHT':
        e['light'] = [o.data.type, round(o.data.energy, 2), [round(c, 3) for c in o.data.color]]
    elif o.type == 'CAMERA':
        e['lens'] = round(o.data.lens, 2)
    objs.append(e)
out['objects'] = objs
out['bbox'] = [[round(v, 4) for v in lo], [round(v, 4) for v in hi]]
out['tris_total'] = tris_total
mats = []
for m in bpy.data.materials:
    e = {'name': m.name, 'users': m.users, 'nodes': []}
    if m.use_nodes:
        for n in m.node_tree.nodes:
            e['nodes'].append(n.bl_idname)
            if n.bl_idname == 'ShaderNodeBsdfPrincipled':
                p = {}
                for i in n.inputs:
                    if i.is_linked:
                        p[i.name] = 'LINKED:' + i.links[0].from_node.bl_idname
                    elif hasattr(i, 'default_value'):
                        v = i.default_value
                        try: v = [round(x, 4) for x in v]
                        except TypeError: v = round(v, 4) if isinstance(v, float) else v
                        if i.name in ('Base Color', 'Metallic', 'Roughness', 'IOR', 'Alpha', 'Coat Weight', 'Coat Roughness', 'Emission Color', 'Emission Strength', 'Specular IOR Level', 'Specular Tint', 'Sheen Weight', 'Anisotropic', 'Transmission Weight', 'Normal'):
                            p[i.name] = v
                e['principled'] = p
    mats.append(e)
out['materials'] = mats
print('JSON_BEGIN' + json.dumps(out) + 'JSON_END')
