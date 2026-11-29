extends CameraRig
## 绞架市集镜头。铅灰阴雨的正交跟随，机位略高于第 4 关，
## 让绞架横梁和远景屋排在画面里压出层次。

func _ready() -> void:
	super()
	rotation_degrees = Vector3(-40, 18, 0)
