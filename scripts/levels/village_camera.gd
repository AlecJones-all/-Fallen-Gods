extends CameraRig
## 第 1 关镜头。对齐第 4 关 `chapel_camera.gd` 的写法：
## 先 super()，再关掉玩家层（层 2）的剔除掩码，最后定死本关的俯角与朝向。
##
## 较浅的俯角让焦宅立面和人物轮廓更清晰，保留原先斜穿焦街的朝向。

func _ready() -> void:
	super()
	_camera.set_cull_mask_value(2, false)
	rotation_degrees = Vector3(-40.0, 22.0, 0.0)
