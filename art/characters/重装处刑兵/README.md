# 重装处刑兵（brute）

> **状态**：已接入 · 带动画
> **职务**：重装近战杂兵（主教势力高压单位）
> **登场关卡**：04 白洗礼拜堂第二波、06 根须阶梯等全部 brute 波次

---

## 模型

| 文件 | 三角面 | 骨骼 | 动画 |
|---|---|---|---|
| `重装处刑兵.glb` | 12,486 | Mixamo 73 骨（含指骨，标准 T-Pose） | idle / walk / attack / hit / death |

- 源件：`assets/anim_src/Skeletonzombie T Avelange.fbx`——**自带 mixamorig: 标准 Mixamo 骨架与蒙皮**，骨骼/顶点组去前缀改名后零权重转移直用
- 备选源件已核查并否决：`cursed-undead-soldier-rig`（单位制混乱，bind 与骨架错位 2.26×）、`flesh-golem`（蟹形怪物不符）、`bulky-knight` 等（无骨架高模）
- 动作：`tools/enemy_anim_build.py -- brute`——重定向 `art/animations/巡税队_剑盾/` 剑盾包后烘焙
- 贴图：源件内嵌，导出时降到 1024²

## 接入方式

- `data/tuning.json` enemies.brute.model 指向本 GLB；波次可用 `visuals` 覆盖
- 源件 rest 高约 2.14 m，骨架对象放大到 2.30 m，AABB 贴合灰盒身高 2.4 m

## 来源与授权

- 制作/生成方式：第三方资产（Skeletonzombie，Mixamo 骨架）+ 项目内改名与动作重定向
- 是否含第三方 IP：**待核**
- Mixamo 动作：项目内使用，不随仓库分发原始 FBX

## 相关文档

- [人物与怪物制作规划](../../../docs/22_人物与怪物制作规划.md)
- [十五关资产完成度对照](../../../docs/23_十五关资产完成度对照.md)
