# Virote, run before astra.py: the two halves of its string become parts, each hung by its end on the cam, so that the
# game can stretch them from there to the carriage (ViewmodelRig._pull_string).
#   blender -b .. virote-carbon.blend --python tools/blender/virote_string.py --python tools/blender/astra.py -- ..
import bpy
from mathutils import Matrix

dg = bpy.context.evaluated_depsgraph_get()
for side in 'lr':
    o = bpy.data.objects['String_' + side]
    at = Matrix.Translation(bpy.data.objects['part_cam_' + side].matrix_world.translation)
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))      # as its hooks lay it
    me.transform(at.inverted() @ o.matrix_world)
    o.modifiers.clear()
    o.data = me
    o.matrix_world = at
    o.name = 'part_string_' + side
