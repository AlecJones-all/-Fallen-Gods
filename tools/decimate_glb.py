"""把 Meshy 高模 GLB 降到游戏可用：合并网格 -> Decimate -> 贴图降采样 -> 导出 GLB。

用法（Blender 5.3 后台）:
  blender.exe -b -P tools/decimate_glb.py -- <in.glb> <out.glb> <target_tris> <tex_size>

例:
  blender.exe -b -P tools/decimate_glb.py -- assets/art/weapons/连弩.glb /tmp/x.glb 14000 1024

设计要点:
- 只对"目标三角面数"负责，比例由当前面数反算，不写死。
- 贴图用 image.scale() 原地缩，导出时由 glTF 导出器重新编码（JPEG 仍 JPEG）。
- 不修改原始文件；输出另存。
"""

import os
import sys

import bpy


def _argv():
    if "--" in sys.argv:
        return sys.argv[sys.argv.index("--") + 1:]
    return []


def main():
    args = _argv()
    if len(args) < 2:
        print("USAGE: -- <in.glb> <out.glb> [target_tris] [tex_size]")
        return
    src, dst = args[0], args[1]
    target = int(args[2]) if len(args) > 2 else 12000
    tex = int(args[3]) if len(args) > 3 else 1024

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        print("NO MESH")
        return

    # 合并成一个对象，方便统一减面
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active

    before = len(obj.data.polygons)
    tris_before = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    ratio = min(1.0, float(target) / max(1.0, float(tris_before)))

    mod = obj.modifiers.new("dec", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)

    tris_after = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    print("DECIMATE polys %d -> %d (tris %d -> %d, ratio %.4f)"
          % (before, len(obj.data.polygons), tris_before, tris_after, ratio))

    # 贴图降采样
    scaled = 0
    for img in bpy.data.images:
        w, h = img.size[0], img.size[1]
        if w > tex or h > tex:
            img.scale(min(w, tex), min(h, tex))
            scaled += 1
            print("TEX %s %dx%d -> %dx%d" % (img.name, w, h, img.size[0], img.size[1]))
    print("TEX scaled=%d" % scaled)

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=dst,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="AUTO",  # Blender 5.3 无 PNG 选项；贴图由 tools/repack_glb_tex.py 统一转 PNG
    )
    print("WROTE", dst, os.path.getsize(dst) if os.path.exists(dst) else -1)


main()
