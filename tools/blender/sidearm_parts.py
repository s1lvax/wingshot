# Cuts the Fagulha's battery out of the frame as a part of its own, so that a reload can take it out and put another in:
# the designer drew it in one piece with the hinge and the two rails it lies on. And lights what is amber on it (coils,
# battery, gauge), which he left dark. Run before astra.py, in the same Blender:
#   blender -b --factory-startup --disable-autoexec fagulha-<finish>.blend --python tools/blender/sidearm_parts.py --python tools/blender/astra.py -- --id fagulha ..
import bpy, bmesh
from mathutils import Vector

AXIS = (0.0114, 0.0397)                               # the battery's own axis: right, up (it lies along the barrel)
o = next(q for q in bpy.context.scene.objects if q.type == 'MESH' and 'Amber reservoir' in q.name)
bm = bmesh.new()
bm.from_mesh(o.data)
seen, core = set(), []
for v in bm.verts:
    if v in seen:
        continue
    seen.add(v)
    island, todo = [], [v]
    while todo:
        a = todo.pop()
        island.append(a)
        for e in a.link_edges:
            b = e.other_vert(a)
            if b not in seen:
                seen.add(b)
                todo.append(b)
    at = [o.matrix_world @ a.co for a in island]
    mid = [(min(p[i] for p in at) + max(p[i] for p in at)) / 2 for i in range(3)]
    if abs(mid[1] - AXIS[0]) < 0.001 and abs(mid[2] - AXIS[1]) < 0.001:
        core += island
assert 500 < len(core) < 620, len(core)               # six turned pieces of 96 points
where = Vector((sum((o.matrix_world @ v.co).x for v in core) / len(core), *AXIS))
keep = set(core)
far = [v for v in bm.verts if v not in keep]
part = o.copy()
part.data = o.data.copy()
b2 = bm.copy()
b2.verts.ensure_lookup_table()
bm.verts.ensure_lookup_table()
bmesh.ops.delete(b2, geom=[b2.verts[v.index] for v in far], context='VERTS')
bmesh.ops.delete(bm, geom=core, context='VERTS')
to = o.matrix_world.copy()
to.translation = where
b2.transform(to.inverted() @ o.matrix_world)
b2.to_mesh(part.data)
bm.to_mesh(o.data)
part.name = 'part_core'
part['motion'] = 'Slide Y 0 to +0.060 m out of the well, once the cell is open'
o.users_collection[0].objects.link(part)
part.matrix_world = to
bpy.context.view_layer.update()
print('SPLIT part_core', len(part.data.vertices), 'left in the frame', len(o.data.vertices), 'at', [round(q, 5) for q in where])

shine = bpy.data.materials['Amber coil'].node_tree.nodes['Principled BSDF'].inputs
shine['Emission Color'].default_value = (1.0, 0.30, 0.03, 1.0)
shine['Emission Strength'].default_value = 1.0
