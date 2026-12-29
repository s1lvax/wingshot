# Blender: orthographic study views of a weapon .blend with its own lights (plus an even sky so no side is black).
#   blender -b --factory-startup --disable-autoexec file.blend --python views.py -- out_dir [views] [width] [samples]
# views: comma list of left,right,top,bottom,front,rear,3q,3qr or "all". The weapon is expected to lie along X
# (muzzle at -X, up +Z) as the Shrike files do.
import bpy, sys, math, os
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index('--') + 1:]
out_dir = a[0]
want = (a[1] if len(a) > 1 else 'all').split(',')
width = int(a[2]) if len(a) > 2 else 1600
samples = int(a[3]) if len(a) > 3 else 24
s = bpy.context.scene
os.makedirs(out_dir, exist_ok=True)

lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
for o in s.objects:
    if o.type == 'MESH' and not o.hide_render:
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            for i in range(3):
                lo[i] = min(lo[i], w[i]); hi[i] = max(hi[i], w[i])
mid, size = (lo + hi) / 2, hi - lo

DIRS = {  # camera position direction, up vector, (horizontal extent, vertical extent) picked from the bounds
    'left': ((0, -1, 0), (0, 0, 1), (size.x, size.z)), 'right': ((0, 1, 0), (0, 0, 1), (size.x, size.z)),
    'top': ((0, 0, 1), (0, 1, 0), (size.x, size.y)), 'bottom': ((0, 0, -1), (0, -1, 0), (size.x, size.y)),
    'front': ((-1, 0, 0), (0, 0, 1), (size.y, size.z)), 'rear': ((1, 0, 0), (0, 0, 1), (size.y, size.z)),
    '3q': ((-0.62, -0.7, 0.36), (0, 0, 1), (size.x, size.x * 0.62)), '3qr': ((0.62, 0.7, 0.36), (0, 0, 1), (size.x, size.x * 0.62)),
}
if want == ['all']:
    want = list(DIRS)

s.render.engine = 'CYCLES'
s.cycles.device = 'CPU'
s.cycles.samples = samples
s.cycles.use_denoising = True
s.render.film_transparent = True
s.render.image_settings.file_format = 'PNG'
s.render.resolution_percentage = 100
if s.world and s.world.use_nodes:
    bg = s.world.node_tree.nodes.get('Background')
    if bg:
        bg.inputs['Strength'].default_value = 1.1

cam_data = bpy.data.cameras.new('study')
cam_data.type = 'ORTHO'
cam = bpy.data.objects.new('study', cam_data)
s.collection.objects.link(cam)
s.camera = cam
for name in want:
    d, up, (ex, ey) = DIRS[name]
    d = Vector(d).normalized()
    z = d
    x = Vector(up).cross(z).normalized()
    y = z.cross(x)
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = mid + d * (size.length * 2 + 5)
    cam.matrix_world = m
    pad = 1.08
    cam_data.ortho_scale = ex * pad
    cam_data.clip_end = 1000
    s.render.resolution_x = width
    s.render.resolution_y = max(64, int(width * (ey / ex)))
    if s.render.resolution_y > width * 1.2:  # a tall view: fit the height instead
        s.render.resolution_y = int(width * 1.2)
        cam_data.ortho_scale = ey * pad * (s.render.resolution_x / s.render.resolution_y)
    s.render.filepath = os.path.join(out_dir, name + '.png')
    bpy.ops.render.render(write_still=True)
    print('view', name, s.render.resolution_x, s.render.resolution_y)
