"""疫医萨姆 FBX -> GLB：修复贴图引用、接 Alpha、定标、归位、拍方位图、导出。

用法（Blender 5.3 后台）:
  blender.exe -b -P tools/fbx_to_glb.py -- <in.fbx> <out.glb> [tex_dir] [target_height] [yaw_deg] [views_dir] [export_anim]

说明:
- kaas.fbx 的贴图引用指向原作者工程绝对路径，Blender 里全是丢图状态；
  按 tex_dir 里现存的 JPG 手工接到两套材质上（albedo + opacity + selfillum 发光）。
- kaas.fbx 带 1 个动画栈（Armature|Take 001|BaseLayer，待机呼吸/重心微移循环）；
  export_anim=1 时随 GLB 导出（Godot 侧 AnimationPlayer 循环播放）。
- 蒙皮网格不做 transform_apply（会断蒙皮），缩放/旋转/位移全部留在节点上，
  对应 -游戏 件"节点带缩放"的既有约定。
- blend 用 HASHED（glTF 导出为 MASK），蕾丝/斗篷镂空走 alpha cutoff，Godot 深度干净。
"""

import bpy
import math
import os
import sys
from math import radians
from mathutils import Matrix, Vector

# 材质名 -> (albedo 文件, opacity 文件, selfillum 文件或空)；与疫医_萨姆/textures/ 一一对应
TEXMAP = {
    "07 - Default": ("Beauty_Texture.jpg", "Opacity_Sketchfab.jpg", "SelfIllum_PlagueDoctor.jpg"),
    "09 - Default": ("Tex_Soil.jpg", "Opacity_Soil.jpg", ""),
}


def _argv():
    if "--" in sys.argv:
        return sys.argv[sys.argv.index("--") + 1:]
    return []


def _load_image(path, srgb):
    img = bpy.data.images.load(path, check_existing=True)
    img.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
    return img


def _fix_materials(tex_dir):
    fixed = 0
    for mat in bpy.data.materials:
        spec = TEXMAP.get(mat.name)
        if spec is None or not mat.use_nodes:
            continue
        nodes = mat.node_tree.nodes
        links = mat.node_tree.links
        bsdf = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None:
            continue
        # FBX 导入留下的丢失贴图节点先清掉，避免 Workbench/导出器拾取到空图
        for n in [n for n in nodes if n.type == "TEX_IMAGE" and (n.image is None or not n.image.has_data)]:
            nodes.remove(n)
        albedo = _load_image(os.path.join(tex_dir, spec[0]), True)
        opacity = _load_image(os.path.join(tex_dir, spec[1]), False)
        n_albedo = nodes.new("ShaderNodeTexImage")
        n_albedo.image = albedo
        links.new(n_albedo.outputs["Color"], bsdf.inputs["Base Color"])
        nodes.active = n_albedo  # Workbench 纹理模式取 active 节点
        n_alpha = nodes.new("ShaderNodeTexImage")
        n_alpha.image = opacity
        links.new(n_alpha.outputs["Alpha"], bsdf.inputs["Alpha"])
        if spec[2]:
            # 提灯辉光罩：接自发光（glTF emissive → Godot emission）
            n_glow = nodes.new("ShaderNodeTexImage")
            n_glow.image = _load_image(os.path.join(tex_dir, spec[2]), True)
            links.new(n_glow.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = 1.0
        mat.blend_method = "HASHED"
        fixed += 1
        print("FIXMAT %s <- %s / %s / glow=%s" % (mat.name, spec[0], spec[1], spec[2] or "no"))
    print("MAT fixed=%d" % fixed)


def _prune_unused_slots(obj):
    me = obj.data
    usage = [0] * len(me.materials)
    for p in me.polygons:
        usage[p.material_index] += 1
    keep = [i for i, u in enumerate(usage) if u > 0]
    remap = {old: new for new, old in enumerate(keep)}
    for p in me.polygons:
        p.material_index = remap[p.material_index]
    mats = [me.materials[i] for i in keep]
    me.materials.clear()
    for m in mats:
        me.materials.append(m)
    print("SLOTS %d -> %d" % (len(usage), len(keep)))


def _bbox():
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    dg = bpy.context.evaluated_depsgraph_get()
    found = False
    for o in bpy.context.scene.objects:
        if o.type != "MESH":
            continue
        found = True
        ev = o.evaluated_get(dg)
        for c in ev.bound_box:
            w = ev.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, w))
            hi = Vector(map(max, hi, w))
    return (lo, hi) if found else None


def _render_views(views_dir, tag):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    scene.render.resolution_x = 800
    scene.render.resolution_y = 600
    lo, hi = _bbox()
    center = (lo + hi) / 2
    radius = max((hi - lo).length / 2, 0.01)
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
    offset0 = Vector((1.35, 0.0, 0.42)).normalized() * radius * 3.2
    # yaw 为相机绕 Z 的方位角：-90° 把 +X 机位转到 -Y，标签跟着实际机位走
    for label, yaw in [("+X", 0.0), ("-Y", -90.0), ("-X", 180.0), ("+Y", 90.0)]:
        cam.location = center + Matrix.Rotation(radians(yaw), 4, "Z") @ offset0
        scene.render.filepath = os.path.join(views_dir, "%s_from%s.png" % (tag, label))
        bpy.ops.render.render(write_still=True)
        print("WROTE", scene.render.filepath)


def main():
    args = _argv()
    if len(args) < 2:
        print("USAGE: -- <in.fbx> <out.glb> [tex_dir] [target_height] [yaw_deg] [views_dir]")
        return
    src, dst = args[0], args[1]
    tex_dir = args[2] if len(args) > 2 else ""
    target_h = float(args[3]) if len(args) > 3 else 1.78
    yaw_deg = float(args[4]) if len(args) > 4 else 0.0
    views_dir = args[5] if len(args) > 5 else ""
    export_anim = len(args) > 6 and args[6] == "1"

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=src)

    _fix_materials(tex_dir)

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for m in meshes:
        _prune_unused_slots(m)

    # 蒙皮网格：缩放/旋转只动骨架节点，不 apply
    roots = [o for o in bpy.context.scene.objects if o.parent is None]
    lo, hi = _bbox()
    height = hi.z - lo.z
    scale = target_h / max(height, 1e-6)
    for o in roots:
        o.scale = (o.scale[0] * scale,) * 3
    bpy.context.view_layer.update()
    if yaw_deg:
        for o in roots:
            o.matrix_world = Matrix.Rotation(radians(yaw_deg), 4, "Z") @ o.matrix_world
    bpy.context.view_layer.update()
    lo, hi = _bbox()
    delta = Vector((-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -lo.z))
    for o in roots:
        o.location = o.location + delta
    bpy.context.view_layer.update()
    lo, hi = _bbox()
    print("FIT height=%.3f scale=%.3f size=%s" % (
        hi.z - lo.z, scale, tuple(round(v, 3) for v in (hi - lo))))

    if export_anim:
        # FBX 的动画栈导出为 glTF animation：确保动作挂在骨架上
        actions = bpy.data.actions
        if actions:
            arm = next((o for o in bpy.context.scene.objects if o.type == "ARMATURE"), None)
            if arm is not None:
                if arm.animation_data is None:
                    arm.animation_data_create()
                if arm.animation_data.action is None:
                    arm.animation_data.action = actions[0]
                print("ANIM %s frames=%s" % (actions[0].name, tuple(actions[0].frame_range)))

    if views_dir:
        os.makedirs(views_dir, exist_ok=True)
        _render_views(views_dir, os.path.splitext(os.path.basename(dst))[0])

    bpy.ops.export_scene.gltf(
        filepath=dst,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_animations=export_anim,
    )
    print("WROTE", dst, os.path.getsize(dst) if os.path.exists(dst) else -1)


main()
