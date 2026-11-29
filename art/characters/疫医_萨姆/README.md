# 疫医_萨姆

萨姆（剥制师，第 3 关剧情角色）的游戏模型。由 `source/kaas.fbx`（948 KB，1 骨架 + 1 蒙皮网格，
1 个动画栈）转换产出 [`疫医萨姆.glb`](疫医萨姆.glb)，2026-11-29 入库并进入第 3 关场景。

## 转换记录

- 管线：`tools/fbx_to_glb.py`（Blender 5.3 后台）→ `tools/repack_glb_tex.py`（贴图重编码 PNG）。
- FBX 内的贴图引用指向原作者工程绝对路径（全部丢图），按 `../疫医_萨姆/textures/`（本目录
  上层的参考目录）现存 JPG 手工接线：
  - `07 - Default`：albedo = `Beauty_Texture.jpg`，alpha = `Opacity_Sketchfab.jpg`（合成进一张
    导出贴图，alphaMode=BLEND），emissive = `SelfIllum_PlagueDoctor.jpg`（提灯辉光罩）
  - `09 - Default`（soil）：源模面数上未被任何面引用，转换时随空材质槽一并剔除（10 槽 → 2 槽）
- 动画：FBX 自带 `Armature|Take 001|BaseLayer`（1–101 帧，待机呼吸/重心微移循环）随 GLB 导出
  （135 通道），第 3 关进场景即 LOOP_LINEAR 循环播放。
- 蒙皮网格不做 transform_apply，缩放/旋转留在节点上（`-游戏` 件"节点带缩放"约定）。

## 游戏件规格

| 项 | 值 |
|---|---|
| 三角面 | 6,205（未减面，源模本来就低） |
| 身高 | 1.79 m（目标 1.78，按包络实测） |
| 底面 | y=0，XY 居中 |
| 正面 | +X（转换时烘 yaw +90°） |
| 贴图 | 2 × 1024² PNG（albedo+opacity 合成 / selfillum 发光罩） |
| 动画 | 1 条待机循环（135 通道，glTF animation） |
| 体积 | 3.61 MB |

## 落位

第 3 关 `scripts/levels/gallows_market.gd`：萨姆持杖提灯立于行刑后场工作台旁
（−1.55, −0.06, −15.7），yaw −75°（面向来路、略偏向工作台），脚下沉 6 cm 隐藏雕像底座圆盘；
进场景即播放待机循环（`_play_idle`，`market_probe.gd` 有 `SAM idle_playing` 断言），
提灯自发光由 emissive 贴图驱动。交互走旁边的"临终之言收集簿" lore 点。

## 待办（P1）

- 剧情三态动作（持械逼近 / 收手 / 炉边翻账簿，见 docs/22）：FBX 只有这一个待机栈，
  需 Mixamo 动作库重定向，走 `tools/mixamo_pipeline.py` 流水线。

## 许可

同 `art/references/角色与怪物/疫医_萨姆/README.md`：仓库内未见可确认的许可文件，
公开发布前须回原下载来源（Sketchfab plague-doctor）补登记许可与作者署名。
