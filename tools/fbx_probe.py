"""FBX 内容探针：打印骨架/网格/材质/贴图引用/包络，供转 GLB 前决策。

用法（Blender 5.3 后台）:
  blender.exe -b -P tools/fbx_probe.py -- <in.fbx> [tex_dir]
"""

import bpy
import os
import sys
from mathutils import Vector


def _argv():
    if "--" in sys.argv:
        return sys.argv[sys.argv.index("--") + 1:]
    return []


def main():
    args = _argv()
    if not args:
        print("USAGE: -- <in.fbx> [tex_dir]")
        return
    src = args[0]
    tex_dir = args[1] if len(args) > 1 else ""

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=src)

    print("=== OBJECTS ===")
    for o in bpy.context.scene.objects:
        print("OBJ type=%s name=%s scale=%s" % (o.type, o.name, tuple(round(v, 3) for v in o.scale)))

    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    dg = bpy.context.evaluated_depsgraph_get()
    for o in bpy.context.scene.objects:
        if o.type != "MESH":
            continue
        ev = o.evaluated_get(dg)
        for c in ev.bound_box:
            w = ev.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, w))
            hi = Vector(map(max, hi, w))
    print("BBOX min=%s max=%s size=%s" % (
        tuple(round(v, 3) for v in lo), tuple(round(v, 3) for v in hi),
        tuple(round(v, 3) for v in (hi - lo))))

    print("=== MATERIALS / IMAGES ===")
    for m in bpy.data.materials:
        print("MAT %s blend=%s" % (m.name, m.blend_method))
        if not m.use_nodes:
            continue
        for n in m.node_tree.nodes:
            if n.type == "TEX_IMAGE" and n.image:
                fp = bpy.path.abspath(n.image.filepath) if n.image.filepath else ""
                exists = os.path.exists(fp) if fp else False
                print("  IMG name=%s size=%s file=%s exists=%s" % (
                    n.image.name, tuple(n.image.size), fp, exists))
    print("=== UNREFERENCED TEXTURES IN DIR ===")
    if tex_dir and os.path.isdir(tex_dir):
        for f in sorted(os.listdir(tex_dir)):
            print("  DIRFILE %s" % f)


main()
