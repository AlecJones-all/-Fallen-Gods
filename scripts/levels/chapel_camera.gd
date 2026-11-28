extends CameraRig
## 中殿靠近画面中心。移动到侧廊或后殿时才逐渐带动取景。

func _ready() -> void:
	super()
	_camera.set_cull_mask_value(2,false)
	rotation_degrees = Vector3(-56, 0, 0)

func snap_to_target() -> void:
	super()
	_compose()

func _physics_process(delta: float) -> void:
	super(delta)
	_compose()

func _compose() -> void:
	global_position.x = clampf(global_position.x, -7.5, 7.5)
	global_position.z = clampf(global_position.z, -7.0, 1.0)

