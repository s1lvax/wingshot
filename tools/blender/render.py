# Blender: render the file's own camera and lights with Cycles on the CPU. Args after "--": out.png [scale%] [samples]
import bpy, sys
a = sys.argv[sys.argv.index('--') + 1:]
s = bpy.context.scene
s.render.engine = 'CYCLES'
s.cycles.device = 'CPU'
s.cycles.samples = int(a[2]) if len(a) > 2 else 96
s.cycles.use_denoising = True
s.render.resolution_percentage = int(a[1]) if len(a) > 1 else 60
s.render.image_settings.file_format = 'PNG'
s.render.filepath = a[0]
s.frame_set(1)
bpy.ops.render.render(write_still=True)
