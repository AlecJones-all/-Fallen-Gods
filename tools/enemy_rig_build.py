# 敌人杂兵绑骨构建器：把三个杂兵源件统一绑到 Mixamo 53 骨架。
# 用法（仓库根目录）：
#   blender --background --factory-startup --python tools/enemy_rig_build.py -- grunt|shooter|brute [--dump-only]
# 产物：临时 rig .blend（供 enemy_anim_build.py 续用）+ 预览 PNG。
# 后续动作烘焙见 tools/enemy_anim_build.py。
#
# 方法（关键：绑定姿态必须与 Mixamo T-Pose 一致，否则动画双倍摆臂）：
#   1) 网格世界变换烘进顶点（矩阵归一，消除 FBX/GLB 导入矩阵差异）
#   2) Mixamo 骨架对齐到旧臂架骨骼包围盒（有旧骨架时）或网格包围盒（archer）
#   3) 旧骨架逐骨方向对齐到 Mixamo T-Pose（父先子后），网格按变形结果烘成 T 姿态
#   4) 权重按骨名映射转移（纯数据）或自动绑骨（archer），parent 到新骨架
import bpy
import sys
import os
import math
from mathutils import Vector, Matrix

REPO = r"D:\github\qoder高校创造力大赛"
TMP = r"C:\Users\zhiyuan\AppData\Local\Temp"
RIG_FBX = os.path.join(REPO, r"art\animations\巡税队_剑盾\sword_and_shield_idle.fbx")
ARCHER_GLB = os.path.join(TMP, r"archer_conv\archer_out.glb")
CULTIST_FBX = os.path.join(REPO, r"assets\anim_src\cultist-tpose\source\cultist1.fbx")
CULTIST_TEX = os.path.join(REPO, r"assets\anim_src\cultist-tpose\textures")
ZOMBIE_FBX = os.path.join(REPO, r"assets\anim_src\Skeletonzombie T Avelange.fbx")

# cultist 自建骨架 → Mixamo 骨名（4 指节末节并入第 3 节；chest 兼 Spine1/Spine2）
CULTIST_MAP = {
    "hips": ["Hips"], "spine": ["Spine"], "chest": ["Spine1", "Spine2"],
    "neck": ["Neck"], "head": ["Head"], "top": ["Head"],
    "L_shoulder": ["LeftShoulder"], "L_arm": ["LeftArm"], "L_elbow": ["LeftForeArm"], "L_wrist": ["LeftHand"],
    "R_shoulder": ["RightShoulder"], "R_arm": ["RightArm"], "R_elbow": ["RightForeArm"], "R_wrist": ["RightHand"],
    "L_leg": ["LeftUpLeg"], "L_knee": ["LeftLeg"], "L_ankle": ["LeftFoot"], "L_foot": ["LeftToeBase"],
    "R_leg": ["RightUpLeg"], "R_knee": ["RightLeg"], "R_ankle": ["RightFoot"], "R_foot": ["RightToeBase"],
}
for side, mside in (("L", "Left"), ("R", "Right")):
    for i in (1, 2, 3):
        CULTIST_MAP["%s_thumb%d" % (side, i)] = ["%sHandThumb%d" % (mside, i)]
    CULTIST_MAP["%s_thumb4" % side] = ["%sHandThumb3" % mside]
    for short, long in (("point", "Index"), ("middle", "Middle"), ("ring", "Ring"), ("pink", "Pinky")):
        for i in (1, 2, 3):
            CULTIST_MAP["%s_%s%d" % (side, short, i)] = ["%sHand%s%d" % (mside, long, i)]
        CULTIST_MAP["%s_%s4" % (side, short)] = ["%sHand%s3" % (mside, long)]

# 姿态匹配只在必要时做（旧骨架 rest 与 Mixamo T-Pose 不一致时），且只列需要转的骨。
# 方向度量用「子骨头位置 − 本骨头位置」（tail-head 在 Max 系资产里不可靠）。
# cultist 的 rest 已是标准 T-Pose（实测 L_arm=(1,0,0)），不需要匹配；zombie 用自带 Mixamo 骨架。
POSE_MATCH_BONES = {
    "cultist": [],
}

ENEMIES = {
    "grunt": dict(title="教会近战兵", source="cultist"),
    "shooter": dict(title="骷髅弓手", source="archer"),
    # zombie：源件自带 mixamorig: 标准骨架（73 骨、12.5k 面、蒙皮），改名即用，零权重转移
    "brute": dict(title="重装处刑兵", source="zombie", scale_to=2.30),
}


def vl():
    return bpy.context.scene.view_layers[0]


def set_active(ob):
    vl().objects.active = ob


def deselect_all():
    for ob in list(vl().objects):
        try:
            ob.select_set(False)
        except Exception:
            pass


def fbx_kwargs(**wanted):
    props = bpy.ops.import_scene.fbx.get_rna_type().properties.keys()
    return {k: v for k, v in wanted.items() if k in props}


def data_world_bbox(objs):
    """纯数据世界包围盒（v.co × matrix_world），不经过 depsgraph。
    （depsgraph 的 evaluated bound_box 在本构建下有陈旧缓存/垃圾值问题，全程不用。）"""
    bpy.context.view_layer.update()
    mins = Vector((1e9,) * 3)
    maxs = Vector((-1e9,) * 3)
    for ob in objs:
        mw = ob.matrix_world
        for v in ob.data.vertices:
            w = mw @ Vector(v.co)
            mins = Vector(map(min, mins, w))
            maxs = Vector(map(max, maxs, w))
    return mins, maxs


def armature_bbox(arm):
    bpy.context.view_layer.update()
    pts = []
    for pb in arm.pose.bones:
        pts.append(arm.matrix_world @ pb.head)
        pts.append(arm.matrix_world @ pb.tail)
    mins = Vector((min(p[i] for p in pts) for i in range(3)))
    maxs = Vector((max(p[i] for p in pts) for i in range(3)))
    return mins, maxs


def import_mixamo_rig():
    pre = set(bpy.data.objects)
    kwargs = fbx_kwargs(filepath=RIG_FBX, use_anim=False, import_animation=False)
    bpy.ops.import_scene.fbx(**kwargs)
    rigs = [ob for ob in bpy.data.objects if ob.type == "ARMATURE" and ob not in pre]
    assert len(rigs) == 1, "expected one new armature, got %d" % len(rigs)
    rig = rigs[0]
    # 关键：动作仍会挂在骨架上驱动姿态（覆盖 basis），必须先摘动作再清零，
    # 否则 rest 被 idle 姿势顶替，绑定/动画全错位
    if rig.animation_data is not None:
        rig.animation_data_clear()
    for act in list(bpy.data.actions):
        if act.users == 0:
            bpy.data.actions.remove(act)
    for pb in rig.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()
    return rig


def bake_world_transform(ob):
    """物体矩阵烘进顶点（矩阵归一 identity），保留顶点组。
    不用 transform_apply——5.3 后台模式下该操作符静默无效。"""
    bpy.context.view_layer.update()  # 父链刚导入时 matrix_world 可能未刷新
    if ob.data.users > 1:
        ob.data = ob.data.copy()
    mw = ob.matrix_world.copy()
    ob.data.transform(mw)
    ob.matrix_world = Matrix.Identity(4)
    ob.location = (0.0, 0.0, 0.0)
    ob.rotation_euler = (0.0, 0.0, 0.0)
    ob.scale = (1.0, 1.0, 1.0)


def reset_armature_pose(arm):
    """清动作、静音约束、姿态归零，确保真 rest。
    约束（undead 的 IK）会驱动 pb.matrix，不静音则读到的不是 rest。"""
    if arm.animation_data is not None:
        arm.animation_data_clear()
    for pb in arm.pose.bones:
        for c in pb.constraints:
            c.mute = True
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()


def strip_armature_modifiers(ob):
    for mod in list(ob.modifiers):
        if mod.type == "ARMATURE":
            ob.modifiers.remove(mod)


def align_rig(rig, ref_min, ref_max, head_factor):
    ref_h = ref_max.z - ref_min.z
    rmin, rmax = armature_bbox(rig)
    rig_h = rmax.z - rmin.z
    s = ref_h / (rig_h * head_factor)
    rig.scale = tuple(c * s for c in rig.scale)
    bpy.context.view_layer.update()
    rmin, rmax = armature_bbox(rig)
    rig.location.x += (ref_min.x + ref_max.x) * 0.5 - (rmin.x + rmax.x) * 0.5
    rig.location.y += (ref_min.y + ref_max.y) * 0.5 - (rmin.y + rmax.y) * 0.5
    rig.location.z += ref_min.z - rmin.z
    bpy.context.view_layer.update()
    rmin, rmax = armature_bbox(rig)
    print("  rig scaled x%.3f, bone bbox h=%.3f (ref h=%.3f)" % (
        s, rmax.z - rmin.z, ref_max.z - ref_min.z))


def bone_depth(arm, name):
    b = arm.pose.bones.get(name)
    d = 0
    while b is not None and b.parent is not None:
        d += 1
        b = b.parent
    return d


def match_rest_pose(old_arm, rig, mapping, match_bones):
    """把指定骨（及链上顺序）从旧 rest 姿态转到与 Mixamo T-Pose 同向。
    方向用「子骨头 − 本骨头」（解剖方向）；全程在旧骨架自身空间；父先子后。
    返回是否实际做了匹配。"""
    if not match_bones:
        return False
    for pc in old_arm.pose.bones:
        for c in pc.constraints:
            c.mute = True
    bpy.context.view_layer.update()
    inv_old_lin = old_arm.matrix_world.inverted().to_3x3()

    def child_dir(arm, pb):
        kids = pb.children
        if not kids:
            return None
        c = kids[0]
        d = (arm.matrix_world @ c.head) - (arm.matrix_world @ pb.head)
        return d.normalized() if d.length > 1e-6 else None

    dst_of = {}
    for src, dsts in mapping.items():
        if dsts:
            dst_of[src] = dsts[0]
    names = sorted([n for n in match_bones if old_arm.pose.bones.get(n)],
                   key=lambda n: bone_depth(old_arm, n))
    total_angle = 0.0
    turned = 0
    for name in names:
        pb = old_arm.pose.bones[name]
        mb = rig.pose.bones.get(dst_of.get(name, ""))
        if mb is None:
            continue
        d_old = child_dir(old_arm, pb)
        d_mix = child_dir(rig, mb)
        if d_old is None or d_mix is None:
            continue
        # 目标方向转进旧骨架自身空间
        d_mix_local = (inv_old_lin @ d_mix).normalized()
        q = d_old.rotation_difference(d_mix_local)
        if q.angle < math.radians(2.0):
            continue
        rot = Matrix.Translation(pb.head) @ q.to_matrix().to_4x4() @ Matrix.Translation(-pb.head)
        pb.matrix = rot @ pb.matrix
        turned += 1
        total_angle += math.degrees(q.angle)
        bpy.context.view_layer.update()  # 下一根骨的 head 依赖父骨新姿态
    bpy.context.view_layer.update()
    omin, omax = armature_bbox(old_arm)
    print("  pose-matched %d bones, avg %.1f deg, old_arm h=%.3f" % (
        turned, 0.0 if turned == 0 else total_angle / turned, omax.z - omin.z))
    return turned > 0


def bake_skinned_pose(ob, arm):
    """按当前骨架姿态手工计算蒙皮变形并烘进网格顶点（世界坐标）。
    v_out = Σ w·M_arm·(pose_B·rest_B⁻¹)·M_arm⁻¹·M_obj·v；随后矩阵归一、去修改器。
    （不用 to_mesh/evaluated——其输出空间语义在本版 Blender 下不可靠。）"""
    bpy.context.view_layer.update()
    M_arm = arm.matrix_world.copy()
    M_obj = ob.matrix_world.copy()
    pre = M_arm.inverted() @ M_obj  # 物体局部 → 骨架空间
    deltas = {}
    for pb in arm.pose.bones:
        rest = pb.bone.matrix_local.copy()
        try:
            deltas[pb.name] = pb.matrix.copy() @ rest.inverted()
        except ValueError:
            deltas[pb.name] = Matrix.Identity(4)
    vgroups = list(ob.vertex_groups)
    for v in ob.data.vertices:
        acc = Vector((0.0, 0.0, 0.0))
        total = 0.0
        v_local = pre @ v.co
        for g in v.groups:
            if g.group >= len(vgroups):
                continue
            D = deltas.get(vgroups[g.group].name)
            if D is None:
                continue
            acc += g.weight * (D @ v_local)
            total += g.weight
        if total <= 1e-6:
            acc = v_local  # 未绑定顶点保持原位
        else:
            acc = acc / total
        ob.data.vertices[v.index].co = M_arm @ acc
    ob.data.update()
    strip_armature_modifiers(ob)
    ob.matrix_world = Matrix.Identity(4)
    ob.location = (0.0, 0.0, 0.0)
    ob.rotation_euler = (0.0, 0.0, 0.0)
    ob.scale = (1.0, 1.0, 1.0)


def transfer_weights(mesh_obj, mapping, rig):
    me = mesh_obj.data
    rig_bones = set(b.name for b in rig.data.bones)
    src_groups = {}
    unmapped = []
    for g in list(mesh_obj.vertex_groups):
        if g.name in mapping:
            dsts = []
            for name in mapping[g.name]:
                vg = mesh_obj.vertex_groups.get(name)
                if vg is None:
                    vg = mesh_obj.vertex_groups.new(name=name)
                dsts.append(vg)
            src_groups[g.index] = dsts
        elif g.name in rig_bones:
            src_groups[g.index] = [mesh_obj.vertex_groups.get(g.name)]
        else:
            unmapped.append(g.name)
    if unmapped:
        print("  [warn] %s unmapped groups: %s" % (mesh_obj.name, ", ".join(unmapped)))
    for v in me.vertices:
        total = 0.0
        add = []
        for g in v.groups:
            dsts = src_groups.get(g.group)
            if dsts:
                add.append((g.weight, dsts))
                total += g.weight
        if total <= 0.0:
            continue
        for w, dsts in add:
            wn = w / total
            for vg in dsts:
                vg.add([v.index], wn, "REPLACE")
    for g in list(mesh_obj.vertex_groups):
        if g.name not in rig_bones:
            mesh_obj.vertex_groups.remove(g)
    print("  transferred %s" % mesh_obj.name)


def parent_to_rig(mesh_obj, rig):
    mesh_obj.parent = rig
    mesh_obj.matrix_parent_inverse = rig.matrix_world.inverted()
    mod = mesh_obj.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    mod.use_vertex_groups = True


def park_object(ob):
    vl().objects.active = None
    for coll in list(ob.users_collection):
        coll.objects.unlink(ob)
    ob.hide_render = True
    ob.hide_viewport = True
    deselect_all()


def build_cultist_materials(meshes):
    def make(name, color_img, normal_img, rough_img, ao_img):
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        nt = mat.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        color = nt.nodes.new("ShaderNodeTexImage")
        color.image = bpy.data.images.load(os.path.join(CULTIST_TEX, color_img), check_existing=True)
        color.location = (-700, 200)
        if ao_img:
            ao = nt.nodes.new("ShaderNodeTexImage")
            ao.image = bpy.data.images.load(os.path.join(CULTIST_TEX, ao_img), check_existing=True)
            ao.location = (-700, -80)
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.inputs["Factor"].default_value = 1.0
            mix.location = (-420, 200)
            nt.links.new(color.outputs["Color"], mix.inputs["A"])
            nt.links.new(ao.outputs["Color"], mix.inputs["B"])
            nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
        else:
            nt.links.new(color.outputs["Color"], bsdf.inputs["Base Color"])
        if rough_img:
            rough = nt.nodes.new("ShaderNodeTexImage")
            rough.image = bpy.data.images.load(os.path.join(CULTIST_TEX, rough_img), check_existing=True)
            rough.location = (-700, -380)
            nt.links.new(rough.outputs["Color"], bsdf.inputs["Roughness"])
        if normal_img:
            nrm = nt.nodes.new("ShaderNodeTexImage")
            nrm.image = bpy.data.images.load(os.path.join(CULTIST_TEX, normal_img), check_existing=True)
            nrm.location = (-700, -650)
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nm.location = (-420, -650)
            nt.links.new(nrm.outputs["Color"], nm.inputs["Color"])
            nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        return mat

    mats = {
        "body": make("cultist_body", "bodyColor.png", "bodyNormal.png", "bodyRoughness.png", "cultistAO.png"),
        "mask": make("cultist_mask", "maskColor.png", "maskNormal.png", "maskRoughness.png", None),
    }
    for ob in meshes:
        me = ob.data
        key = "mask" if "mask" in ob.name.lower() else "body"
        if len(me.materials) == 0:
            me.materials.append(mats[key])
        else:
            me.materials[0] = mats[key]


def build_source(key, cfg, rig):
    """返回 (mesh_objs, old_armature_or_None, extra_static_objs)。"""
    if cfg["source"] == "cultist":
        bpy.ops.import_scene.fbx(filepath=CULTIST_FBX)
        old_arm = next(ob for ob in bpy.data.objects
                       if ob.type == "ARMATURE" and ob != rig)
        # 只取绑定到旧骨架的网格（动作包 FBX 可能自带 Icosphere 之类杂物）
        meshes = [ob for ob in bpy.data.objects
                  if ob.type == "MESH" and ob.find_armature() == old_arm]
        reset_armature_pose(old_arm)
        build_cultist_materials(meshes)
        return meshes, old_arm, []
    if cfg["source"] == "archer":
        bpy.ops.import_scene.gltf(filepath=ARCHER_GLB)
        meshes = [ob for ob in bpy.data.objects if ob.type == "MESH"]
        # 源件数据固定 Y-up（身高 1.8m、持弓横跨 2.55m）。glTF 导入的 matrix_world
        # 在后台会话刷新不可靠，不读它——直接给数据烘固定的 rotX(90°)（Y→Z），
        # 断开父链并强制矩阵归零，保证确定性站立
        rot = Matrix.Rotation(-math.pi / 2.0, 4, "X")
        for ob in meshes:
            ob.data.transform(rot)
            ob.parent = None
            ob.matrix_world = Matrix.Identity(4)
            ob.location = (0.0, 0.0, 0.0)
            ob.rotation_euler = (0.0, 0.0, 0.0)
            ob.scale = (1.0, 1.0, 1.0)
        return meshes, None, []
    if cfg["source"] == "zombie":
        return build_zombie(cfg)
    raise ValueError(cfg["source"])


def build_zombie(cfg):
    """Skeletonzombie：自带 mixamorig: Mixamo 标准骨架的蒙皮模型。
    清动作→去前缀改名→骨架对象放大到目标身高，网格保持原绑定，零权重转移。
    返回 (meshes, rig, [])——rig 就是最终骨架。"""
    bpy.ops.import_scene.fbx(filepath=ZOMBIE_FBX)
    meshes = [ob for ob in bpy.data.objects if ob.type == "MESH"]
    rig = next(ob for ob in bpy.data.objects if ob.type == "ARMATURE")
    reset_armature_pose(rig)
    for b in rig.data.bones:
        b.name = b.name.replace("mixamorig:", "")
    for ob in meshes:
        for g in ob.vertex_groups:
            if "mixamorig:" in g.name:
                g.name = g.name.replace("mixamorig:", "")
    bpy.context.view_layer.update()
    if cfg.get("scale_to"):
        amin, amax = armature_bbox(rig)
        s = cfg["scale_to"] / (amax.z - amin.z)
        rig.scale = tuple(c * s for c in rig.scale)
        bpy.context.view_layer.update()
        amin, amax = armature_bbox(rig)
        print("  zombie scaled x%.3f -> h=%.2f" % (s, amax.z - amin.z))
    return meshes, rig, []


def render_preview(path, frame=None):
    sc = bpy.context.scene
    meshes = [ob for ob in sc.collection.objects if ob.type == "MESH"]
    for ob in meshes:
        ob.hide_render = False
    if frame is not None:
        mmin, mmax = frame
    else:
        mmin, mmax = data_world_bbox(meshes)
    world = bpy.data.worlds.new("W")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.05, 0.06, 1)
    sun = bpy.data.lights.new("Sun", "SUN")
    sun.energy = 3.0
    so = bpy.data.objects.new("Sun", sun)
    sc.collection.objects.link(so)
    so.rotation_euler = (math.radians(55), 0, math.radians(30))
    center = (mmin + mmax) * 0.5
    dims = mmax - mmin
    target = bpy.data.objects.new("CamTarget", None)
    sc.collection.objects.link(target)
    target.location = center
    cam = bpy.data.cameras.new("Cam")
    cam.type = "ORTHO"
    cam.ortho_scale = max(dims.x, dims.y, dims.z) * 1.45
    cam.clip_start = 0.05
    co = bpy.data.objects.new("Cam", cam)
    sc.collection.objects.link(co)
    co.location = (center.x + 2.2, center.y - 5.5, center.z + 2.8)
    constr = co.constraints.new("TRACK_TO")
    constr.target = target
    constr.track_axis = "TRACK_NEGATIVE_Z"
    constr.up_axis = "UP_Y"
    sc.camera = co
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x = 480
    sc.render.resolution_y = 480
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("PREVIEW:", path, "center=", tuple(round(c, 2) for c in center),
          "dims=", tuple(round(d, 2) for d in dims))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not argv:
        print("usage: -- grunt|shooter|brute [--dump-only]")
        return
    key = argv[0]
    dump_only = "--dump-only" in argv
    cfg = ENEMIES[key]
    title = cfg["title"]

    if cfg["source"] == "zombie":
        bpy.ops.wm.read_factory_settings(use_empty=True)
        meshes, rig, static = build_source(key, cfg, None)
        print("zombie rig:", rig.name, "bones=", len(rig.data.bones))
        print("meshes:", [ob.name for ob in meshes])
        frame = armature_bbox(rig)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        rig = import_mixamo_rig()
        meshes, old_arm, static = build_source(key, cfg, rig)
        print("mixamo rig:", rig.name, "bones=", len(rig.data.bones))
        print("meshes:", [ob.name for ob in meshes],
              "old_arm:", old_arm.name if old_arm else None)
        frame = None

    if dump_only:
        for ob in meshes:
            names = [g.name for g in ob.vertex_groups]
            print("GROUPS %s (%d): %s" % (ob.name, len(names), " | ".join(names)))
        return

    if cfg["source"] == "zombie":
        # zombie：网格已绑定到改名后的标准 Mixamo 骨架，直接收尾导出
        rig.name = title
        out_blend = os.path.join(TMP, "enemy_rig_%s.blend" % key)
        bpy.ops.wm.save_as_mainfile(filepath=out_blend)
        render_preview(os.path.join(TMP, "enemy_rig_%s.png" % key), frame)
        print("SAVED:", out_blend)
        return


    # 1) 网格矩阵归一（烘焙前是旧骨架静止姿态）
    for ob in meshes + static:
        bake_world_transform(ob)
    if old_arm:
        bpy.context.view_layer.update()
        ref_min, ref_max = armature_bbox(old_arm)
    else:
        ref_min, ref_max = data_world_bbox(meshes)

    # 2) 骨架对齐
    align_rig(rig, ref_min, ref_max, head_factor=1.0 if old_arm else 1.06)

    mapping = {"cultist": CULTIST_MAP}.get(cfg["source"])
    if mapping:
        # 3) 旧骨架修改器在矩阵归一后即无意义，先剥掉（避免双修改器与求值干扰）
        for ob in meshes:
            strip_armature_modifiers(ob)
        bpy.context.view_layer.update()
        bmin, bmax = data_world_bbox(meshes)
        print("  raw bind bbox h=%.3f dims=%s" % (
            bmax.z - bmin.z, tuple(round(d, 2) for d in (bmax - bmin))))
        # 仅当旧 rest 与 Mixamo T-Pose 不一致时（undead 手臂）做姿态匹配并烘蒙皮；
        # cultist 的 rest 本就是 T-Pose，直接转移权重（原始绑定顶点即绑定形状）
        matched = match_rest_pose(old_arm, rig, mapping, POSE_MATCH_BONES.get(cfg["source"], []))
        if matched:
            for ob in meshes:
                bake_skinned_pose(ob, old_arm)
        # 4) 权重转移（此时绑定姿态一致）
        for ob in meshes:
            transfer_weights(ob, mapping, rig)
        for ob in meshes:
            parent_to_rig(ob, rig)
        park_object(old_arm)
    else:
        # archer：自动权重（bone heat），失败顶点落到最近骨
        bpy.ops.object.select_all(action="DESELECT")
        for ob in meshes:
            ob.select_set(True)
        set_active(rig)
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
        rig_bones = set(b.name for b in rig.data.bones)
        for ob in meshes:
            bare = [v.index for v in ob.data.vertices
                    if not any(ob.vertex_groups[g.group].name in rig_bones for g in v.groups)]
            if bare:
                print("  [warn] %s: %d unassigned verts -> nearest bone" % (ob.name, len(bare)))
            for v in bare:
                wv = Vector(ob.data.vertices[v].co)
                best, bd = None, 1e9
                for pb in rig.pose.bones:
                    head = rig.matrix_world @ pb.head
                    seg = (rig.matrix_world @ pb.tail) - head
                    t = max(0.0, min(1.0, (wv - head).dot(seg) / max(seg.length_squared, 1e-9)))
                    d = (head + seg * t - wv).length
                    if d < bd:
                        bd, best = d, pb.name
                vg = ob.vertex_groups.get(best)
                if vg is None:
                    vg = ob.vertex_groups.new(name=best)
                vg.add([v], 1.0, "REPLACE")

    # 清走游离物体（Mixamo 叶骨标记、源件 ROOT、动作包杂物如 Icosphere），
    # 保持 GLB 只有骨架+网格
    keep = set([rig]) | set(meshes) | set(static)
    for ob in list(bpy.context.scene.collection.objects):
        if ob not in keep:
            for coll in list(ob.users_collection):
                coll.objects.unlink(ob)
            ob.hide_render = True

    rig.name = title
    out_blend = os.path.join(TMP, "enemy_rig_%s.blend" % key)
    bpy.ops.wm.save_as_mainfile(filepath=out_blend)
    render_preview(os.path.join(TMP, "enemy_rig_%s.png" % key), frame)
    print("SAVED:", out_blend)


if __name__ == "__main__":
    main()
