extends CameraRig
## 沉没大教堂实玩镜头。行为对齐第 4 关：围绕角色跟随，固定俯角与偏航，
## 并不画显示层 2（+X 外墙挂在那一层，防止出口耳房里镜头被墙挡住）。
## 俯角比第 4 关陡一度：浅水面反光要斜着看才出得来。

func _ready() -> void:
	super()
	_camera.set_cull_mask_value(2, false)
	rotation_degrees = Vector3(-40, 16, 0)
