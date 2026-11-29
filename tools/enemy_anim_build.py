# 敌人杂兵动作烘焙：把 art/animations/ 的 Mixamo 动作包烘焙到统一骨架并导出带动画 GLB。
# 前置：tools/enemy_rig_build.py 已生成 TMP/enemy_rig_<key>.blend。
# 用法（仓库根目录）：
#   blender --background --factory-startup --python tools/enemy_anim_build.py -- grunt|shooter|brute
# 产物：art/characters/<角色>/<角色>.glb（含 idle/walk/run/attack/hit/death 动作）+ 预览 PNG。
#
# 方法：逐段导入 Mixamo 动作 FBX（纯动作、骨名与统一骨架一致）→ 摘取 action →
#       赋给目标骨架 → nla.bake 视觉烘焙 → 改名 → 清理临时骨架 → ACTIONS 模式导出 GLB。
import bpy
import sys
import os
import math
from mathutils import Vector

REPO = r"D:\github\qoder高校创造力大赛"
TMP = r"C:\Users\zhiyuan\AppData\Local\Temp"
ANIM = os.path.join(REPO, r"art\animations")

# 每个杂兵的动作表：clip 名 → 源 FBX（相对 art/animations/）
CLIPS = {
    "grunt": [
        ("idle", r"巡税队_剑盾\sword_and_shield_idle.fbx"),
        ("walk", r"巡税队_剑盾\sword_and_shield_walk.fbx"),
        ("run", r"巡税队_剑盾\sword_and_shield_run.fbx"),
        ("attack", r"巡税队_剑盾\sword_and_shield_attack.fbx"),
        ("hit", r"巡税队_剑盾\sword_and_shield_impact_2.fbx"),
        ("death", r"巡税队_剑盾\sword_and_shield_death.fbx"),
    ],
    "shooter": [
        ("idle", r"巡税队_长弓\standing_idle_01.fbx"),
        ("walk", r"巡税队_长弓\standing_walk_forward.fbx"),
        ("run", r"巡税队_长弓\standing_run_forward.fbx"),
        ("attack", r"巡税队_长弓\standing_draw_arrow.fbx"),
        ("hit", r"巡税队_长弓\standing_react_small_from_front.fbx"),
        ("death", r"巡税队_长弓\standing_death_backward_01.fbx"),
    ],
    "brute": [
        ("idle", r"巡税队_剑盾\sword_and_shield_idle.fbx"),
        ("walk", r"巡税队_剑盾\sword_and_shield_walk.fbx"),
        ("attack", r"巡税队_剑盾\sword_and_shield_attack_1.fbx"),
        ("hit", r"巡税队_剑盾\sword_and_shield_impact_2.fbx"),
        ("death", r"巡税队_剑盾\sword_and_shield_death_1.fbx"),
    ],
}

ENEMY_TITLE = {
    "grunt": "教会近战兵",
    "shooter": "骷髅弓手",
    "brute": "重装处刑兵",
}


def vl():
    return bpy.context.scene.view_layers[0]


def deselect_all():
    for ob in list(vl().objects):
        try:
            ob.select_set(False)
        except Exception:
            pass


def fbx_kwargs(**wanted):
    props = bpy.ops.import_scene.fbx.get_rna_type().properties.keys()
    return {k: v for k, v in wanted.items() if k in props}


def gltf_kwargs(**wanted):
    props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    return {k: v for k, v in wanted.items() if k in props}


def bake_clip(rig, src_path, clip_name):
    """导入动作 FBX，把动作烘焙到 rig 上，返回烘焙后的 action。"""
    pre_objects = set(bpy.data.objects)
    kwargs = fbx_kwargs(filepath=src_path, use_anim=True, import_animation=True)
    kwargs.pop("use_anim", None)  # 与 rig 导入相反，这里就要动画
    bpy.ops.import_scene.fbx(**kwargs)
    new_objects = [ob for ob in bpy.data.objects if ob not in pre_objects]
    src_rigs = [ob for ob in new_objects if ob.type == "ARMATURE"]
    assert src_rigs, "no armature imported from %s" % src_path
    src_rig = src_rigs[0]
    src_action = src_rig.animation_data.action if src_rig.animation_data else None
    assert src_action is not None, "no action in %s" % src_path

    # 赋给目标骨架（骨名一致，fcurve 路径通用）
    if rig.animation_data is None:
        rig.animation_data_create()
    rig.animation_data.action = src_action

    # 姿态模式全选后视觉烘焙
    deselect_all()
    vl().objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.select_all(action="SELECT")
    frame_start = int(src_action.frame_range[0])
    frame_end = int(math.ceil(src_action.frame_range[1]))
    bpy.ops.nla.bake(frame_start=frame_start, frame_end=frame_end,
                     only_selected=False, visual_keying=True,
                     clear_constraints=False, use_current_action=True,
                     bake_types={"POSE"})
    baked = rig.animation_data.action
    assert baked is not None, "bake produced no action for %s" % clip_name
    baked.name = clip_name
    baked.use_fake_user = True

    # 摘掉动作引用，临时骨架/物体移出场景（后台 remove 有悬空 base 问题）
    rig.animation_data.action = None
    for ob in new_objects:
        for coll in list(ob.users_collection):
            coll.objects.unlink(ob)
        ob.hide_render = True
        ob.hide_viewport = True
    deselect_all()
    ncurves = -1
    try:
        ncurves = len(baked.fcurves)
    except AttributeError:  # 5.x slotted actions
        try:
            ncurves = 0
            for layer in baked.layers:
                for strip in layer.strips:
                    for slot in strip.channelbags:
                        ncurves += len(slot.channelbag.fcurves)
        except Exception:
            ncurves = -1
    print("  baked %-8s frames %d-%d (%.2fs) fcurves=%d" % (
        clip_name, frame_start, frame_end, (frame_end - frame_start) / 24.0, ncurves))
    return baked


def render_preview(path):
    sc = bpy.context.scene
    meshes = [ob for ob in sc.collection.objects if ob.type == "MESH"]
    mn = None
    mx = None
    for ob in meshes:
        for c in ob.bound_box:
            w = ob.matrix_world @ Vector(c)
            mn = w if mn is None else Vector(map(min, mn, w))
            mx = w if mx is None else Vector(map(max, mx, w))
    center = (mn + mx) * 0.5
    dims = mx - mn
    world = bpy.data.worlds.new("PW")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.05, 0.06, 1)
    sun = bpy.data.lights.new("PSun", "SUN")
    sun.energy = 3.0
    so = bpy.data.objects.new("PSun", sun)
    sc.collection.objects.link(so)
    so.rotation_euler = (math.radians(55), 0, math.radians(30))
    target = bpy.data.objects.new("PT", None)
    sc.collection.objects.link(target)
    target.location = center
    cam = bpy.data.cameras.new("PCam")
    cam.type = "ORTHO"
    cam.ortho_scale = max(max(dims), 0.5) * 1.45
    co = bpy.data.objects.new("PCam", cam)
    sc.collection.objects.link(co)
    co.location = (center.x + 2.2, center.y - 5.5, center.z + 2.8)
    constr = co.constraints.new("TRACK_TO")
    constr.target = target
    sc.camera = co
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x = 480
    sc.render.resolution_y = 480
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not argv:
        print("usage: -- grunt|shooter|brute")
        return
    key = argv[0]
    title = ENEMY_TITLE[key]
    rig_blend = os.path.join(TMP, "enemy_rig_%s.blend" % key)

    bpy.ops.wm.open_mainfile(filepath=rig_blend)
    rig = bpy.data.objects.get(title)
    assert rig is not None and rig.type == "ARMATURE", "rig %s not found in %s" % (title, rig_blend)

    for clip_name, rel in CLIPS[key]:
        bake_clip(rig, os.path.join(ANIM, rel), clip_name)

    # 清理非本表动作（如 zombie 源件残留的 Armature|mixamo.com|Layer0）
    wanted = set(name for name, _ in CLIPS[key])
    for act in list(bpy.data.actions):
        if act.name not in wanted:
            bpy.data.actions.remove(act)

    # 摘掉 active action，保留 NLA stash（glTF 导出器依赖 NLA/骨架上的动作才有得导）
    if rig.animation_data is not None:
        rig.animation_data.action = None

    # 贴图降采样：>1024 的缩到 1024（等距战斗距离下足够，控制 GLB 体积）
    for img in bpy.data.images:
        if img.size[0] > 1024 or img.size[1] > 1024:
            img.scale(1024, 1024)
            print("  texture scaled: %s -> %dx%d" % (img.name, img.size[0], img.size[1]))

    # 导出：ACTIONS 模式，每个 action 一个动画片段
    out_dir = os.path.join(REPO, "art", "characters", title)
    os.makedirs(out_dir, exist_ok=True)
    out_glb = os.path.join(out_dir, "%s.glb" % title)
    kwargs = gltf_kwargs(
        filepath=out_glb, export_format="GLB",
        export_animations=True, export_animation_mode="ACTIONS",
        export_anim_single_armature=True, export_yup=True,
        export_skins=True, export_materials="EXPORT",
        export_apply=False, export_drag_and_drop=False)
    bpy.ops.export_scene.gltf(**kwargs)
    print("EXPORTED:", out_glb, "actions:",
          [a.name for a in bpy.data.actions if a.users or a.use_fake_user])
    print("GLB size: %.1f KB" % (os.path.getsize(out_glb) / 1024.0))

    # 预览：摆到 walk 中帧渲染
    walk = bpy.data.actions.get("walk")
    if walk:
        rig.animation_data_create()
        rig.animation_data.action = walk
        sc = bpy.context.scene
        sc.frame_set(int(walk.frame_range[0] + (walk.frame_range[1] - walk.frame_range[0]) * 0.5))
        render_preview(os.path.join(TMP, "enemy_anim_%s.png" % key))
        print("PREVIEW:", os.path.join(TMP, "enemy_anim_%s.png" % key))


main()
