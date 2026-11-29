extends SceneTree
## 第 9 关战斗走查：触发档案廊遭遇，拍模型小怪（静默法官 GLB）实战画面。
##
## 用法: godot --path . --script res://tools/_l9_mobshot.gd

const SCENE := "res://scenes/levels/thread_court.tscn"
const OUT := "res://art/previews/线之法庭"

var _frame := 0
var _scene: Node
var _rig: Node3D
var _player: Node3D


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var packed := load(SCENE) as PackedScene
	_scene = packed.instantiate()
	# 战斗开着：档案廊触发区会刷出挂模型的小怪
	get_root().add_child(_scene)
	_rig = _scene.get_node_or_null("CameraRig") as Node3D
	_player = _scene.get_node_or_null("Player") as Node3D


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		DisplayServer.window_set_size(Vector2i(1280, 720))
		return false
	if _frame == 4:
		if _rig != null:
			_rig.rotation_degrees = Vector3(-40, 18, 0)
		if _rig != null and _player != null:
			# 站进档案廊触发带（z 12…16）
			_player.global_position = Vector3(0, 0.06, 13.0)
			_rig.global_position = _player.global_position + Vector3(0.0, 1.0, 0.0)
			if _rig.has_method("snap_to_target"):
				_rig.call("snap_to_target")
		return false
	if _frame < 150:
		return false
	var view := get_root().get_visible_rect().size
	var path := "%s/l9_mobs_%dx%d.png" % [OUT, int(view.x), int(view.y)]
	var err := get_root().get_texture().get_image().save_png(path)
	print("L9 MOBS ", path, " -> ", error_string(err))
	quit()
	return true
