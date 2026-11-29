# 武器（阿舍尔 · 长剑 / 连弩 / 斧）

> **状态**：三件游戏版均由阿舍尔装配（`scenes/player/asher.scn`），经共享玩家场景进入各关卡，可 1/2/3 键与滚轮切换。
> **口径**：Meshy 生成的高模只留本地，入库的是 `-游戏` 减面版；贴图统一 1024 PNG。

---

## 资产表

| 文件 | 大小 | 三角面 | 贴图 | 说明 |
|---|---|---|---|---|
| `one_handed_sword.glb` | 8.1 MB | 4,871 | 3×2048 | 生成源件，**不入库** |
| `one_handed_sword-游戏.glb` | 4.7 MB | 4,871 | 3×1024 | 入库版（未减面，只降贴图） |
| `one_handed_axe.glb` | 11.6 MB | 5,072 | 3×2048 | 生成源件，**不入库** |
| `one_handed_axe-游戏.glb` | 7.1 MB | 5,072 | 3×1024 | 入库版 |
| `连弩.glb` | 68.3 MB | 1,996,260 | 3×4096 | 生成源件，**不入库** |
| `连弩-游戏.glb` | 3.6 MB | **14,000** | 3×1024 | 入库版（减面 0.7%） |

实测尺寸（原始，米）：剑 0.20×0.95×0.05、斧 0.29×0.70×0.10、连弩 0.76×0.28×1.19。
三者原点都**不在手心**：剑在柄底上方 17.5 cm、斧在柄底上方 12.9 cm、连弩在扳机护圈附近。

## 生成方式

Meshy 图生 3D。连弩是"连发弩步枪"造型：木托在 -Z、弩臂与箭在 +Z、握把居中。

## 处理流水线（本机可复现）

```bash
# 1) 减面 + 贴图降采样（Blender 5.3；无减面需求时 target 给大值，比例自动封顶 1.0）
blender.exe -b -P tools/decimate_glb.py -- assets/art/weapons/连弩.glb assets/art/weapons/连弩-游戏.glb 14000 1024

# 2) 贴图重打包成 PNG（Blender 5.3 导出器没有 PNG 选项，且它输出的部分 JPEG
#    Godot 的 libjpeg-turbo 解不出来，必须过这一步）
python tools/repack_glb_tex.py assets/art/weapons/连弩-游戏.glb assets/art/weapons/连弩-游戏.glb 1024
```

## 接入方式

武器是运行时载入的（本机编辑器导入队列不工作，不依赖 `.import`）：

- `scripts/player/weapon_prop.gd`：一个壳，负责"读哪个 GLB、缩多少"。
- `tools/build_weapon_pack.gd`：更新骨架模板 `rogue_knight_v2.tscn` 的挂件，之后运行 `tools/build_asher_player.gd` 重建阿舍尔装配（自动备份到 `dist/_backup/`）。参数集中在文件顶部的 `PACK` 表。
- `tools/calibrate_weapons.gd`：解出"局部 +Y 朝上、+Z 朝前方"的握持旋转，结果抄回 `PACK`。
- `tools/merge_clips.gd`：从动画包合入 `attack_axe` / `charge_hold_axe`。
- 烬纹自发光由 `EMBER` 表控制（剑 0.20，其余 0）；改数重跑 `build_weapon_pack.gd` 即生效。

握点补偿的算法：`position = -R · (grip · scale)`，`grip` 是"手心应落在模型空间的哪一点"。

## 与旧版的差别

- 旧剑是 `Rogue Knight.fbx` 里蒙皮到右手的 `Cube_009`（1.95 m、自带绿色辉光）。新版改成挂件，旧网格只关 `visible`，蒙皮/动画一个字节没动，随时可回退。
- 旧连弩是代码拼的 25 件（0.50 m / 1,588 面），新版是 0.58 m / 14,000 面单件。
- 斧以前在场景里但没接进切换（`WEAPON_COUNT=2`），这次一并接成第 3 把。
- **代价**：新件是单 mesh 单材质，没法像程序化件那样按件控制材质，烬纹只能整件处理。
