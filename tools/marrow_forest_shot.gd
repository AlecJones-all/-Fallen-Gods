extends SceneTree
## 第 7 关走查截图：单机位、单帧。
##
## 用法:
##   godot --path . --script res://tools/marrow_forest_shot.gd -- 1280 720 标签 玩家Z [正交] [玩家X] [俯角]
##   示例: godot --path . --script res://tools/marrow_forest_shot.gd -- 1280 720 nave 20

const SCENE := "res://scenes/levels/marrow_forest.tscn"
const OUT := "res://art/previews/髓林"

var _size := Vector2i(1280, 720)
var _tag := "shot"
var _player_z := 20.0
var _player_x := 0.0
var _ortho := 20.0
var _pitch := -40.0
var _frame := 0
var _scene: Node
var _rig: Node3D
var _player: Node3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2:
		_size = Vector2i(int(args[0]), int(args[1]))
	if args.size() >= 3:
		_tag = args[2]
	if args.size() >= 4:
		_player_z = float(args[3])
	if args.size() >= 5:
		_ortho = float(args[4])
	if args.size() >= 6:
		_player_x = float(args[5])
	if args.size() >= 7:
		_pitch = float(args[6])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	DisplayServer.window_set_size(_size)
	var packed := load(SCENE) as PackedScene
	if packed == null:
		push_error("missing " + SCENE)
		quit(2)
		return
	_scene = packed.instantiate()
	_scene.set("combat_enabled", false)
	get_root().add_child(_scene)
	# 走查只拍场景：把波次管理器摘掉，否则触发区会在机位附近刷怪。
	var encounters := _scene.get_node_or_null("Encounters")
	if encounters != null:
		encounters.free()
	_rig = _scene.get_node_or_null("CameraRig") as Node3D
	_player = _scene.get_node_or_null("Player") as Node3D


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		DisplayServer.window_set_size(_size)
		return false
	if _frame == 4:
		if _rig != null:
			_rig.rotation_degrees = Vector3(_pitch, 18, 0)
			if _ortho > 0.0:
				_rig.set("_base_ortho_size", _ortho)
				_rig.call("_update_projection")
		if _rig != null and _player != null:
			_player.global_position = Vector3(_player_x, 0.06, _player_z)
			_rig.global_position = _player.global_position + Vector3(0.0, 1.0, 0.0)
			if _rig.has_method("snap_to_target"):
				_rig.call("snap_to_target")
		if _player != null:
			for node in _player.find_children("*", "MeshInstance3D", true, false):
				if node.name == "AimMarker":
					node.visible = false
		return false
	if _frame < 26:
		return false
	var view := get_root().get_visible_rect().size
	var path := "%s/l7_%s_%dx%d.png" % [OUT, _tag, int(view.x), int(view.y)]
	var err := get_root().get_texture().get_image().save_png(path)
	print("L7 SHOT ", path, " -> ", error_string(err))
	quit()
	return true
