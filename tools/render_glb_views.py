"""给 GLB 拍四张方位图（+X/+Y/-X/-Y 各一张），用来确认模型的正面朝向。

用法（Blender 5.3 后台）:
  blender.exe -b -P tools/render_glb_views.py -- <in.glb> <out_dir>

输出 <out_dir>/<模型名>_from+X.png 等 4 张 800x600。Workbench 纹理着色，
不依赖灯光与 GPU，纯看几何朝向与贴图是否完好。
"""

import bpy
import os
import sys
from math import radians
from mathutils import Vector


def _argv():
    if "--" in sys.argv:
        return sys.argv[sys.argv.index("--") + 1:]
    return []


def main():
    args = _argv()
    if len(args) < 2:
        print("USAGE: -- <in.glb> <out_dir>")
        return
    src, out_dir = args[0], args[1]
    os.makedirs(out_dir, exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        print("NO MESH")
        return

    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for o in meshes:
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, w))
            hi = Vector(map(max, hi, w))
    center = (lo + hi) / 2
    radius = max((hi - lo).length / 2, 0.01)
    print("FIT center=%s radius=%.3f" % (tuple(round(v, 3) for v in center), radius))

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    scene.render.resolution_x = 800
    scene.render.resolution_y = 600
    scene.render.film_transparent = False

    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 40
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam

    target = bpy.data.objects.new("target", None)
    target.location = center
    scene.collection.objects.link(target)
    con = cam.constraints.new("TRACK_TO")
    con.target = target

    from mathutils import Matrix

    offset0 = Vector((1.35, 0.0, 0.42)).normalized() * radius * 3.2
    # yaw 为相机绕 Z 的方位角：-90° 把 +X 机位转到 -Y，标签跟着实际机位走
    for label, yaw in [("+X", 0.0), ("-Y", -90.0), ("-X", 180.0), ("+Y", 90.0)]:
        cam.location = center + Matrix.Rotation(radians(yaw), 4, "Z") @ offset0
        scene.render.filepath = os.path.join(
            out_dir, os.path.splitext(os.path.basename(src))[0] + "_from" + label + ".png")
        bpy.ops.render.render(write_still=True)
        print("WROTE", scene.render.filepath)


main()
