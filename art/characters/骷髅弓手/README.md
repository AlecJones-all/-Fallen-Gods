# 骷髅弓手（shooter）

> **状态**：已接入 · 带动画
> **职务**：通用远程杂兵（教会势力）
> **登场关卡**：02 税道、04 白洗礼拜堂、06 根须阶梯等全部 shooter 波次

---

## 模型

| 文件 | 三角面 | 骨骼 | 动画 |
|---|---|---|---|
| `骷髅弓手.glb` | 4,254（Body_0 3,849 + Body_1 405） | Mixamo 53 骨（标准 T-Pose） | idle / walk / run / attack（拉弓）/ hit / death |

- 源件：`assets/anim_src/monster--skeleton--archer--vari01-kings-raid/`（ASCII FBX + 1024 贴图，**无骨骼**）
- 中转：源件 ASCII FBX 经 Godot ufbx 导入转 GLB（`archer_conv` 临时工程）
- 绑骨：`tools/enemy_rig_build.py -- shooter`——自动权重（bone heat）绑到统一 Mixamo 骨架，失败顶点按最近骨兜底
- 动作：`tools/enemy_anim_build.py -- shooter`——重定向 `art/animations/巡税队_长弓/` 长弓包后烘焙

## 接入方式

- `data/tuning.json` enemies.shooter.model 指向本 GLB；波次可用 `visuals` 覆盖
- 源件高约 1.8 m（持弓横跨 2.55 m），AABB 贴合到灰盒身高 1.55 m

## 来源与授权

- 制作/生成方式：第三方资产（kings-raid 骷髅弓手）+ 项目内自动绑骨与动作重定向
- 是否含第三方 IP：**待核**（Kings Raid 系资产，公开仓库前需核对再分发条款）
- Mixamo 动作：项目内使用，不随仓库分发原始 FBX

## 相关文档

- [人物与怪物制作规划](../../../docs/22_人物与怪物制作规划.md)
- [十五关资产完成度对照](../../../docs/23_十五关资产完成度对照.md)
