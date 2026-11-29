# art/animations · 筛选动作库

> 建立时间：2026-11-29 · 来源：外部 Mixamo 动作库（`1-全套动作库带预览`，本地路径见执行记录）
> 定位：按**项目角色/单位**筛过的有用动作源件。与 `assets/anim_src/`（第三方整包、不整理）分工：整库在那边，这边只放"确定要用"的件。

## 一、合规口径（与 docs/18 §六、`.gitignore` 一致）

| 项 | 判定 |
|---|---|
| 原始 Mixamo FBX（本目录所有 `.fbx`） | **本地保留，不进 git**（`.gitignore` 已排除，同 `assets/anim_src` 口径）。Mixamo 允许项目内使用，但不允许再分发动作文件本身 |
| 派生产物（重定向到项目骨架后的 `.tres` / `.glb`） | 可进 git。玩家侧产物进 `dist/anim_pack_v1/`，角色侧产物进各自 `art/characters/<角色>/` |
| 本 README | 进 git，是原始 FBX 不在仓库时唯一的"库内有什么"清单 |

## 二、目录结构与清单

FBX 保持 Mixamo 原始文件名（个别加了 `female_` 前缀防混淆，见 NPC 节）。全部为 Mixamo 骨架源件，按 docs/22 §五 "人形分自建骨架与 Mixamo 骨架两条导出路径" 用作重定向输入。

### 玩家补充/（7 段）— 阿舍尔（rogue_knight 19 段包之外）

| 文件 | 用途 | 来源 |
|---|---|---|
| `Standing_Jump.fbx` | 原地跳 | Magic_Locomotion_Pack |
| `Standing_Jump_Running.fbx` | 助跑跳 | Magic_Locomotion_Pack |
| `Standing_Walk_Back.fbx` | 后退走 | Magic_Locomotion_Pack |
| `sword_and_shield_block.fbx` | 格挡 | Pro_Sword_And_Shield_Pack |
| `sword_and_shield_block_idle.fbx` | 格挡保持 | Pro_Sword_And_Shield_Pack |
| `sword_and_shield_attack_2.fbx` | 连击二段（横砍变体） | Pro_Sword_And_Shield_Pack |
| `sword_and_shield_attack_3.fbx` | 连击三段 | Pro_Sword_And_Shield_Pack |

### 巡税队_剑盾/（18 段）— 第 2 关巡税队近战兵（`cultist1.fbx` T-Pose，绑定后重定向）

| 文件 | 用途 |
|---|---|
| `sword_and_shield_idle / walk / run / strafe / turn / 180_turn` | 移动基础组 |
| `sword_and_shield_attack / attack_1 / attack_2 / attack_3` | 四连击 |
| `sword_and_shield_slash / slash_1` | 挥砍变体 |
| `sword_and_shield_block / block_idle` | 格挡 |
| `sword_and_shield_death / death_1` | 退场 |
| `sword_and_shield_kick` | 贴身踢 |
| `sword_and_shield_impact_2` | 受击 |

### 巡税队_长弓/（21 段）— 第 2 关骷髅弓手（无骨骼，绑定后重定向）

| 文件 | 用途 |
|---|---|
| `standing_idle_01 / unarmed_idle_01` | 持弓 / 未拔弓待机 |
| `standing_walk_forward / walk_back / run_forward / run_back` | 移动 |
| `standing_turn_90_left / right` | 转向 |
| `standing_draw_arrow / equip_bow / disarm_bow` | 拔箭 / 持弓 / 收弓 |
| `standing_aim_overdraw / aim_recoil / aim_walk_forward` | 满弓 / 放箭 / 瞄准走 |
| `standing_block / dodge_backward` | 防御 / 后撤闪避 |
| `standing_react_small_from_front / react_small_from_headshot` | 受击 |
| `standing_death_backward_01 / death_forward_01` | 退场 |
| `standing_melee_punch` | 近身拳 |

### 怪物_僵尸系/（11 段）— 眠者之影、梦境兽形（docs/22 §四）

`zombie_idle / walk / run / attack / biting / neck_bite / scream / crawl / death / dying` + `running_crawl`（Scary_Zombie_Pack 全套核心）。

### 怪物_异形系/（17 段）— 苏醒之心、欧玻洛斯、空席（Creature_Pack）

`mutant_breathing_idle / idle / idle_1 / walking / run / roaring / punch / swiping / jump_attack / jumping / dying / right_turn_45 / right_turn_90` + `jump_attack / left_turn_45`。

### Boss_剧情动作/（21 段）— 剧情节点专用（docs/22 主表）

| 文件 | 目标角色 | 对应剧情需求 |
|---|---|---|
| `kneel.fbx`、`kneeling_idle.fbx`、`praying.fbx` | **克莱门斯**（05 大Boss，P0） | 跪向铁笼（06 提示词）、布道 |
| `threatening.fbx`、`talking.fbx`、`pointing_gesture.fbx` | 克莱门斯 / 空席门房 | 战斗威吓 / 布道手势 |
| `looking_through_files_low.fbx`、`writing.fbx`、`pick_up_item.fbx`、`standing_idle_02_looking.fbx` | **萨姆**（03，P0） | 读账簿 / 登记 / 收针 |
| `banging_fist.fbx`、`button_pushing.fbx`、`sad_idle.fbx`、`joyful_jump.fbx`、`falling_from_losing_balance.fbx` | **蓟相**（09） | 拍桌代盖章 / 印章按压 / 免债崩溃 / 失序 |
| `quick_formal_bow.fbx`、`quick_informal_bow.fbx`、`pointing.fbx` | **赫恩**（停战折角） | 鞠躬 / 折角指向 |
| `beckoning.fbx`、`insult.fbx` | **领唱人**（12） | 指挥式招引 / 受控反差 |
| `dismissing_gesture.fbx` | **空席门房**（13） | 非战斗通行分支"让路" |

> 库内没有：指挥（orchestra conducting）、盖章、收卷（scroll）、做饭。蓟相盖章用 `button_pushing` + `banging_fist` 替代；如需原味动作日后上 Mixamo 官网补。

### NPC_生活动作/（18 段）— 炉婆、绣工、玛拉、莉薇娅、雀等

| 文件 | 用途 |
|---|---|
| `female_idle / female_walk / female_run / female_jump / female_strafe_left / female_strafe_right / female_turn_left / female_turn_right` | 女性行走基础组（Female_Locomotion_Pack，**这 8 个加了前缀**，原名 `idle / walking / running / jump / left_strafe / right_strafe / left_turn / right_turn`） |
| `picking_up_object / receive / carrying` | **炉婆**递食三步：拿取 → 递给 → 携带 |
| `sitting_idle / sitting_talking / talking / standing_clap / fist_pump` | NPC 炉边 / 对话 / 庆祝 |
| `looking_around / nervously_look_around` | NPC 环视 / 不安 |

## 三、后续流程（不在本目录内做）

1. 绑定：无骨骼的 GLB 先按 docs/23 逐条补绑定（克莱门斯/蓟相/赫恩/领唱人是 P0 前列）。
2. 重定向：从本目录选源件 → 导出到对应骨架 → 产物放角色目录或 `dist/anim_pack_v1`，产物入 git、本目录不入。
3. 生成时沿用 docs/18 的自检口径（轨道数、循环接缝、原地化、无 NaN）。

## 四、来源与许可

- 动作：Mixamo（Adobe，免费可商用）。原始 FBX 本地保留、不进仓库、不单独再分发；派生数据按 docs/18 §六 判定可分发。
- 复制自外部库 `D:\AA工具包\wm动作库角色模型moxion\动作库角色模型moxion\1-全套动作库带预览`（复制不移动，原库未改动）。
- 执行记录：2026-11-29 复制 111 个 FBX（约 54 MB），`.gitignore` 同日加排除规则。
