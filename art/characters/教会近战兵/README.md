# 教会近战兵（grunt）

> **状态**：已接入 · 带动画
> **职务**：通用近战杂兵（教会势力）
> **登场关卡**：02 税道、04 白洗礼拜堂、06 根须阶梯等全部 grunt 波次

---

## 模型

| 文件 | 三角面 | 骨骼 | 动画 |
|---|---|---|---|
| `教会近战兵.glb` | 7,404（body 5,936 + mask 1,468） | Mixamo 53 骨（标准 T-Pose） | idle / walk / run / attack / hit / death |

- 源件：`assets/anim_src/cultist-tpose/source/cultist1.fbx`（有蒙皮自建骨架，T-Pose）
- 绑骨：`tools/enemy_rig_build.py -- grunt`——权重按骨名映射转移到统一 Mixamo 骨架
- 动作：`tools/enemy_anim_build.py -- grunt`——重定向 `art/animations/巡税队_剑盾/` 剑盾包后烘焙
- 贴图：源件 `cultist-tpose/textures/`（body/mask 各 color+normal+roughness+AO），导出时降到 1024²

## 接入方式

- `data/tuning.json` enemies.grunt.model 指向本 GLB；波次可用 `visuals` 覆盖
- `scripts/enemies/enemy.gd` 运行时经 `scripts/art/glb_scene.gd` 直读 GLB（绕过导入缓存），AABB 贴合灰盒身高、状态机播动画

## 来源与授权

- 制作/生成方式：第三方资产（cultist-tpose）+ 项目内重绑定与动作重定向
- 是否含第三方 IP：**待核**
- Mixamo 动作：项目内使用（`art/animations/README.md` 合规口径），不随仓库分发原始 FBX

## 相关文档

- [人物与怪物制作规划](../../../docs/22_人物与怪物制作规划.md)
- [动作文件生产与打包计划](../../../docs/18_动作文件生产与打包计划.md)
