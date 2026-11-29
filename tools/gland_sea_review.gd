extends SceneTree
## 第 8 关 P0 走查：单机位、单帧。
##
## 用法:
##   godot --path . --script res://tools/gland_sea_review.gd -- 1280 720 a 50 24
##   参数：宽 高 标签 玩家Z 正交 [X] [俯角] [潮位]
##   俯角默认 −44（与关卡一致），潮位默认 0.72（接近高潮，岸线才进画面）。

const SCENE := "res://scenes/levels/gland_sea.tscn"
const OUT := "res://art/previews/gland_sea"

var _size := Vector2i(1280, 720)
var _tag := "16x9"
var _player_z := 50.0
var _player_x := 0.0
var _ortho := 22.0
var _pitch := -44.0
var _tide := 0.72
var _yaw := 26.0
var _drink := false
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
	if args.size() >= 8:
		_tide = float(args[7])
	if args.size() >= 9:
		_yaw = float(args[8])
	if args.size() >= 10:
		_drink = args[9] == "drink"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	DisplayServer.window_set_size(_size)
	var packed := load(SCENE) as PackedScene
	if packed == null:
		push_error("missing " + SCENE)
		quit(2)
		return
	_scene = packed.instantiate()
	_scene.set("tide_freeze", _tide)
	get_root().add_child(_scene)
	_rig = _scene.get_node_or_null("CameraRig") as Node3D
	_player = _scene.get_node_or_null("Player") as Node3D
	if _rig != null:
		_rig.set_physics_process(false)
	if _player != null:
		_player.global_position = Vector3(_player_x, _ground_y(_player_z) + 0.06, _player_z)
		for node in _player.find_children("*", "MeshInstance3D", true, false):
			if node.name == "AimMarker":
				node.visible = false


## 地面高度：与 gland_sea.gd 的分区常量保持一致。
func _ground_y(z: float) -> float:
	if z >= 52.0:
		return 2.6
	if z >= 42.0:
		return 2.6 * (z - 42.0) / 10.0
	if z >= -14.0:
		return 0.0
	if z >= -17.5:
		return 0.8 * (1.0 - (z + 17.5) / 3.5)
	return 0.8


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		DisplayServer.window_set_size(_size)
		return false
	if _frame == 4:
		if _rig != null:
			_rig.rotation_degrees = Vector3(_pitch, _yaw, 0)
			if _ortho > 0.0:
				_rig.set("_base_ortho_size", _ortho)
				_rig.call("_update_projection")
			if _player != null:
				_rig.global_position = _player.global_position + Vector3(0.0, 1.0, 0.0)
				if _rig.has_method("snap_to_target"):
					_rig.call("snap_to_target")
		return false
	if _drink and _frame == 8:
		# 直接把"饮"推到 3 s 后的状态：液面已降、旧币已浮起
		_scene.call("_on_drink")
		_scene.call("_tick_drink", 3.0)
		_drink = false
	if _frame < 26:
		return false
	var view := get_root().get_visible_rect().size
	var cam: Camera3D = _rig.get_node_or_null("Camera3D") if _rig != null else null
	if cam != null:
		print("CAM size=", cam.size, " pos=", cam.global_position, " view=", view)
	if _player != null:
		print("PLAYER pos=", _player.global_position)
	var path := "%s/p0_%s_%dx%d.png" % [OUT, _tag, int(view.x), int(view.y)]
	var err := get_root().get_texture().get_image().save_png(path)
	print("GLAND SEA REVIEW ", path, " -> ", error_string(err))
	quit()
	return true
