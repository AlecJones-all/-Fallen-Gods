"""把木制绞架 -游戏 件按面片质心分桶拆成 6 个命名部件，导出分件 GLB。

用法（Blender 5.3 后台）:
  blender.exe -b -P tools/split_gallows.py -- <in.glb> <out.glb>

产出节点: post_l / post_r / beam / rope_1 / rope_2 / rope_3
- 源模（含 Meshy 风化裂纹）按连通分量拆会碎成 2 万+ 片，不可用；改为在 30k 面的
  -游戏 件上按面片质心分桶（坐标带按 2048 探针实测：柱带 |x|>=2.28、梁体 z>=3.0、
  斜撑带 1.7<=|x|<2.28、绳圈带 |x|<1.7 悬挂在 z 1.3..3.0 按 x 三段分绳）。
- 单材质文件：复制成 6 个槽按桶写 material_index，separate(type='MATERIAL') 干净分离。
- 绳圈原点设顶端挂点（运行时绕挂点摆动），柱/梁原点取包围盒中心；装配关系不变。
"""

import bpy
import os
import sys
from mathutils import Matrix, Vector

BAND_NAMES = ["post_l", "post_r", "beam", "rope_1", "rope_2", "rope_3"]


def _argv():
    if "--" in sys.argv:
        return sys.argv[sys.argv.index("--") + 1:]
    return []


def _bbox(obj):
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for c in obj.bound_box:
        w = obj.matrix_world @ Vector(c)
        lo = Vector(map(min, lo, w))
        hi = Vector(map(max, hi, w))
    return lo, hi


def _band(c: Vector) -> int:
    # 面片质心 -> 桶序号（坐标为已烘焙 ×6 的米制值）
    if abs(c.x) >= 2.28:
        return 0 if c.x < 0 else 1  # post_l / post_r
    if c.z >= 3.0 or (c.z >= 1.5 and abs(c.x) >= 1.7):
        return 2  # beam（含梁体、绑绳、斜撑内侧）
    if abs(c.y) >= 0.35 or c.z < 1.3:
        # 地面散石等余件就近归柱
        return 0 if c.x < 0 else 1
    if c.x <= -0.75:
        return 3  # rope_1
    if c.x < 0.75:
        return 4  # rope_2
    return 5  # rope_3


def _origin_to_center(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.origin_set(type="ORIGIN_GEOMETRY", center="BOUNDS")


def _origin_to_rope_top(obj):
    # 原点先移到包围盒中心，再上移到顶缘挂点，供运行时绕挂点摆动
    _origin_to_center(obj)
    lo, hi = _bbox(obj)
    center = (lo + hi) / 2
    top = Vector((center.x, center.y, hi.z))
    obj.data.transform(Matrix.Translation(center - top))
    obj.location = top


def main():
    args = _argv()
    if len(args) < 2:
        print("USAGE: -- <in.glb> <out.glb>")
        return
    src, dst = args[0], args[1]

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    obj = next((o for o in bpy.context.scene.objects if o.type == "MESH"), None)
    if obj is None:
        print("NO MESH")
        return
    me = obj.data
    if len(me.materials) != 1:
        print("WARN materials=%d（分桶假定单材质）" % len(me.materials))
    while len(me.materials) < 6:
        me.materials.append(me.materials[0])

    counts = [0] * 6
    for p in me.polygons:
        idx = _band(p.center)
        p.material_index = idx
        counts[idx] += 1
    print("BANDS", dict(zip(BAND_NAMES, counts)))

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.separate(type="MATERIAL")
    bpy.ops.object.mode_set(mode="OBJECT")
    parts = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    # separate(type='MATERIAL') 会重编槽位（新对象都只剩 1 个槽），按包围盒几何特征改名
    for o in parts:
        lo, hi = _bbox(o)
        size = hi - lo
        cx = (lo.x + hi.x) / 2
        if size.x > 3.0:
            o.name = "beam"
        elif abs(cx) >= 2.2:
            o.name = "post_r" if cx > 0 else "post_l"
        else:
            o.name = "rope_1" if cx < -0.75 else ("rope_2" if cx < 0.75 else "rope_3")
    print("PARTS", sorted(o.name for o in parts))
    if len(parts) != 6 or sorted(o.name for o in parts) != sorted(BAND_NAMES):
        print("ERROR band rename mismatch")
        return

    for o in parts:
        if o.name.startswith("rope"):
            _origin_to_rope_top(o)
        else:
            _origin_to_center(o)
        lo, hi = _bbox(o)
        print("FIT %s %.2f x %.2f x %.2f origin_at=%s" % (
            o.name, (hi - lo).x, (hi - lo).z, (hi - lo).y, tuple(round(v, 2) for v in o.location)))

    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=dst,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    print("WROTE", dst, os.path.getsize(dst) if os.path.exists(dst) else -1)


main()
