extends CameraRig
## 灰盒祭台镜头。屋架留给低机位观察，实玩镜头围绕角色跟随。

func _ready() -> void:
	super()
	_camera.set_cull_mask_value(2, false)
	rotation_degrees = Vector3(-38, 16, 0)
