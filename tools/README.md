# tools/ — 角色骨骼化流水线

原素材 `assets/characters/rogue_knight/Rogue Knight.fbx` 是**无骨架的静态网格**（Godot 导入后 `Skeleton3D` 数量为 0）。
这里用 Godot 自身把静态网格加工成带骨架、蒙皮和动画的场景，全程可脚本复现，不依赖 Blender / Mixamo。

## 环境资产管线（2026-11-29 扩充，第 3 关绞架市集启用）

Meshy 高模 / 外来 FBX → 关卡可用的 `-游戏` 件，四步走（第 4 关同款约定：米制定标、Y-up、
底面 y=0、正面 +X、贴图 ≤2048、源件不动）：

```bash
# 1. 朝向确认：给 GLB 拍 +X/−Y/−X/+Y 四方位图（决定要不要烘 yaw）
blender -b -P tools/render_glb_views.py -- <in.glb> <out_dir>

# 2. 减面 + 贴图降采样 + 可选缩放/朝向烘焙 + 归位（Blender 5.3 后台）
#    新增可选参数：[scale]（建议倍率烘进文件）[yaw_deg]（正面转到 +X）
blender -b -P tools/decimate_glb.py -- <in.glb> <out.glb> [target_tris] [tex_size] [scale] [yaw_deg]

# 3. FBX → GLB（丢图自动按 textures/ 目录接线，蒙皮网格不 apply，留节点缩放）
blender -b -P tools/fbx_to_glb.py -- <in.fbx> <out.glb> [tex_dir] [target_height] [yaw_deg] [views_dir] [export_anim]

# 3b. 按面片质心分桶拆件（多部件演出用，如绞架 → 柱/梁/绳圈×3）
blender -b -P tools/split_gallows.py -- <in.glb> <out.glb>

# 4. 贴图重打包为 Godot 可稳定解码的 PNG（Blender 5.3 导出的部分 JPEG Godot 解不出来）
py tools/repack_glb_tex.py <in.glb> <out.glb> [tex_size]
```

实例：第 3 关 4 件场景道具 + 萨姆角色，记录见 `art/environments/绞架市集/README.md`、
`art/characters/疫医_萨姆/README.md`。

## 三主角装配流水线（2026-11-29 新增）

阿舍尔、林野、雀共用同一玩家代码与节点契约（docs/20《装配路线与节点契约》），两条生成路线：

```bash
# 阿舍尔：减面模型烘焙蒙皮到共享 36 骨战斗骨架（headless 可跑）
godot --headless --path . --script res://tools/build_asher_player.gd        # → scenes/player/asher.scn

# 林野 / 雀：保留各自 Mixamo 绑定骨架
godot --headless --path . --script res://tools/build_hero_animations.gd     # → appearances/*_motion.res（12 段重定向）
godot --headless --path . --script res://tools/build_hero_player.gd         # → appearances/linye.scn / wren.scn
godot --path . --script res://tools/calibrate_hero_weapons.gd -- linye      # 窗口模式！解九组武器旋转 → dist/hero_grips.json + 七姿态截图
godot --path . --script res://tools/calibrate_hero_weapons.gd -- wren
# 改了 hero_grips.json 或 PACK 表后重跑 build_hero_player.gd 让标定值生效

# 雀的游戏模型（源 FBX 自带 Mixamo 绑定，无需上传回件）：
#   mixamo_pipeline.py convert FBX → GLB；decimate_glb.py（Blender）减面/降采样；repack_glb_tex.py 重打包 PNG
```

验收 / 冒烟：

```bash
godot --headless --path . --script res://tools/_hero_asset_probe.gd    # 装配前摸底：骨架/动画/单位/身高
godot --headless --path . --script res://tools/_hero_visual_probe.gd   # 装配契约断言（节点/12段/武器载入/挂骨）
godot --path . res://tools/_hero_swap_probe.tscn                       # 实机换装 9 组断言 + 截图 art/previews/hero_swap/
```

要点与坑（详见 docs/19 §25）：重定向用**子骨方向匹配**（纯增量会叠加 A-pose 静止角，纯世界旋转会把骨架拧躺平）；林野骨架厘米单位，`PalmSocket.scale` 补偿 ×100 否则武器缩成 7.5 mm；标定与换装探针必须窗口模式（headless 下 BoneAttachment3D 世界变换不更新、`_ready` 里的 GLB 载入也不触发）。换装配置在 `data/tuning.json` 的 `player.appearance` / `player.appearances`，开发期 F4 循环三人。

## 执行顺序（顺序不可颠倒，后一步覆盖前一步的产物）

```bash
cd <项目根目录>

# 1. 建骨架 + 蒙皮权重（会覆盖 rogue_knight_rigged.tscn）
godot --headless --path . --script res://tools/build_rig.gd

# 2. 生成动画库（覆盖上一步的同一文件，追加动画）
godot --headless --path . --script res://tools/build_anims.gd

# 3. 数值校验：各片段脚底高度 / 步幅 / 髋部范围
godot --path . --script res://tools/check_pose.gd

# 4. 渲染预览
godot --path . --resolution 620x820 --script res://tools/preview_rig.gd -- out.png walk 0.25 30 6.0
godot --path . --resolution 960x600 --script res://tools/preview_game.gd -- out.png walk
```

> 参数说明：`-- <输出文件> <片段名> <时间秒> <相机偏航角> <相机距离>`。
> `--resolution` 必须放在 `--` **之前**，否则会被当成用户参数忽略。

## 骨架结构

```
root
└─ hips ─┬─ spine ─ chest ─┬─ neck ─ head
         │                 ├─ clavicle.L/R ─ upper_arm ─ forearm ─ hand
         │                 └─ weapon_sword           （背后大剑，100% 刚性绑定）
         ├─ thigh.L/R ─ shin ─ foot ─ toe
         ├─ weapon_dagger.L/R                        （腰间双匕首，100% 刚性绑定）
```

- 所有骨骼的**静止 Basis 都是单位矩阵**，因此骨骼局部旋转轴与世界轴对齐（+X 正方向 = 肢体向后摆，+Z = 模型正面）。
  这让动画可以用简单欧拉角直接写，不必处理骨骼朝向。
- 权重算法：到骨段的距离的 4 次方反比取前 4 个影响，再做 3 轮邻接平滑。
- 裙摆/披风：离腿段 > 0.135 的腰部以下顶点绑 `hips` 0.82 + 同侧 `thigh` 0.18，避免被双腿撕成两片。
- 武器不参与自由蒙皮，三件武器各自 100% 绑在专用骨上，所以在动画里可以被单独移动。

## 调参入口

- 关节点位置：`build_rig.gd` 里 `bones.append([...])` 与 `_segs.append([...])` 两处**必须同步改**。
- 动画幅度/节奏：`build_anims.gd` 里的 `_pose_idle / _pose_walk / _pose_run / _attack_keys`。
- 改完必须重跑 build_rig → build_anims，并用 check_pose 确认脚底仍在 y≈0。

## 已知限制

- 长裙摆与小腿会互相穿插：裙摆只做刚性摆动，没有布料模拟。
- 动画步频是固定的：walk 片段对应约 0.87 m/s、run 约 1.8 m/s 的地面速度。
  `player_visual.gd` 用 `speed / 基准速度` 缩放播放速率并封顶，所以实际移速越高脚底打滑越明显
  （当前 `move_speed = 5.5` 已属快速冲刺，打滑约 3 倍）。要减轻打滑就把 `data/tuning.json`
  里的 `player.move_speed` 调到 2.5~3.0。
