"""A loose page with a separate, hinged dog-ear. Metres, origin on its crease."""
import bpy
import bell
from pathlib import Path

bpy.ops.wm.read_factory_settings(use_empty=True)
paper = bpy.data.materials.new('paper_F3ECDD')
paper.diffuse_color = (.9, .88, .75, 1)
pencil = bpy.data.materials.new('chalk_3E5268')
pencil.diffuse_color = (.07, .09, .13, 1)


def sheet(name, coords, material):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(coords, [], [list(range(len(coords)))])
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    mesh.materials.append(material)
    return obj


body = sheet('Worksheet', [(-.14,0,0),(-.14,-.31,0),(.14,-.31,0),(.14,0,0)],paper)
lines = []
for i in range(8):
    y = -.026 - .034 * i
    for x, w in [(-.115,.019),(-.089,.036),(-.047,.017),(-.021,.044),(.045,.06)]:
        lines.append(sheet('Print',[(x,y, .001),(x,y-.003,.001),(x+w,y-.003,.001),(x+w,y,.001)], pencil))
corner = sheet('Corner', [(-.14,0,0),(.14,0,0),(.14,.098,.016),(-.14,.098,.003)],paper)
bell.export('page', [body]+lines)
bell.export('pageTip',[corner])
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(Path(__file__).with_suffix('.blend')),compress=True)
