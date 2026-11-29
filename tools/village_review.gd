extends SceneTree
## 第 1 关 P0 走查：单机位、单帧。
##
## 用法:
##   godot --path . --script res://tools/village_review.gd -- 1280 720 a 31
##   参数：宽 高 标签 玩家Z [玩家X] [正交] [俯角] [yaw]
##   输出文件名直接用标签，例：`-- 1280 720 p1_a 24` → `p1_a_1280x720.png`
##   未指定取景参数时沿用关卡相机。
##   平面图：-- 1280 720 map -4 0 46 -89 0

const SCENE := "res://scenes/levels/burning_village.tscn"
const OUT := "res://art/previews/burning_village"

var _size := Vector2i(1280, 720)
var _tag := "16x9"
var _player_z := 24.0
var _player_x := 0.0
var _ortho := 0.0
var _pitch := NAN
var _yaw := NAN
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
		_player_x = float(args[4])
	if args.size() >= 6:
		_ortho = float(args[5])
	if args.size() >= 7:
		_pitch = float(args[6])
	if args.size() >= 8:
		_yaw = float(args[7])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	DisplayServer.window_set_size(_size)
	var packed := load(SCENE) as PackedScene
	if packed == null:
		push_error("missing " + SCENE)
		quit(2)
		return
	_scene = packed.instantiate()
	# 走查时关掉波次（与第 4 关 l4_play_shots 的做法一致：把 _wave 推到末态）
	_scene.set("_wave", 3)
	get_root().add_child(_scene)
	_rig = _scene.get_node_or_null("CameraRig") as Node3D
	_player = _scene.get_node_or_null("Player") as Node3D
	# 走查图不能带 HUD：左上血条和右下按键表会盖掉画面四角，正好是构图要判断的地方。
	var hud := _scene.get_node_or_null("HUD") as CanvasLayer
	if hud != null:
		hud.visible = false
	if _rig != null:
		_rig.set_physics_process(false)
	if _player != null:
		# 本关地面全平在 y=0（P0 约定），不存在需要按 Z 查高度的斜坡
		_player.global_position = Vector3(_player_x, 0.06, _player_z)
		for node in _player.find_children("*", "MeshInstance3D", true, false):
			if node.name == "AimMarker":
				node.visible = false


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		DisplayServer.window_set_size(_size)
		return false
	if _frame == 4:
		if _rig != null:
			if not is_nan(_pitch):
				_rig.rotation_degrees.x = _pitch
			if not is_nan(_yaw):
				_rig.rotation_degrees.y = _yaw
			if _ortho > 0.0:
				_rig.set("_base_ortho_size", _ortho)
				_rig.call("_update_projection")
			if _player != null:
				_rig.global_position = _player.global_position + Vector3(0.0, 1.0, 0.0)
				if _rig.has_method("snap_to_target"):
					_rig.call("snap_to_target")
		return false
	if _frame == 24 and _player != null:
		# idle 动作带根位移，二十几帧能把角色带走两三米；抓帧前钉回指定位置
		_player.global_position = Vector3(_player_x, 0.06, _player_z)
	if _frame < 26:
		return false
	var view := get_root().get_visible_rect().size
	var cam: Camera3D = _rig.get_node_or_null("Camera3D") if _rig != null else null
	if cam != null:
		print("CAM size=", cam.size, " pos=", cam.global_position, " view=", view)
	if _player != null:
		print("PLAYER pos=", _player.global_position)
	var path := "%s/%s_%dx%d.png" % [OUT, _tag, int(view.x), int(view.y)]
	var err := get_root().get_texture().get_image().save_png(path)
	print("BURNING VILLAGE REVIEW ", path, " -> ", error_string(err))
	quit()
	return true
