extends CameraRig
## 第 2 关镜头。对齐第 4 关 `chapel_camera.gd` 的写法：
## 先 super()，再关掉玩家层（层 2）的剔除掩码，最后定死本关的俯角与朝向。
##
## 与第 4 关的差别只在数值：
##   · 正交 14 写在 tscn 的 `ortho_override`（税道 48 m，比礼拜堂长）
##   · 俯角 −36° 比第 4 关浅一档，4.4 m 的骨拱门梁才不会把路面压掉
##   · 朝向 45° 与 `tithe_road.gd` 的 WORLD_YAW_DEG=135 配平——世界转 135°、
##     相机转 45°，两者相加 180°，相机正好沿本地 +x（来路方向）看。
##
## 这里不再重写跟随：CameraRig 原生跟随照旧，只在相机上加一个竖直偏移。
##
## 为什么第 4 关不需要、第 2 关需要：礼拜堂是三进式大厅，玩家四周都有建筑；
## 税道是单向推进，玩家居中时下半屏全是"已经走过"的空路（实测约占 40%）。
## `v_offset` 是相机参数、不碰 CameraRig 的跟随与震屏，是这条链路上最省的一刀。
const V_OFFSET := 2.0

func _ready() -> void:
	super()
	_camera.set_cull_mask_value(2, false)
	# 正交相机下 v_offset 的单位是米：正值把画面内容下压，看得更远。
	_camera.v_offset = V_OFFSET
	rotation_degrees = Vector3(-36.0, 45.0, 0.0)
