extends SceneTree
## 第2关实机取景：用关卡自带的相机（tithe_camera.gd：−36° / 45°、正交 14、v_offset 2.0），
## 只把玩家挪到给定本地 X（World 转过 135°），等跟随稳定后出单帧。
##
## 与 `tithe_road_review.gd` 的分工：review 是"指定机位单帧"，用来比构图；
## 这里是"实机取景"，用来验收玩家真正看到的画面。
##
## 用法:
##   godot --path . --script res://tools/tithe_road_play_shots.gd -- 1280 720 entry 3
##   godot --path . --script res://tools/tithe_road_play_shots.gd -- 1680 720 yard 35

const SCENE := "res://scenes/levels/tithe_road.tscn"
const OUT := "res://art/previews/tithe_road"

var _size := Vector2i(1280, 720)
var _tag := "play"
var _player_x := 3.0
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
		_player_x = float(args[3])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	DisplayServer.window_set_size(_size)
	_scene = (load(SCENE) as PackedScene).instantiate()
	get_root().add_child(_scene)
	_rig = _scene.get_node_or_null("CameraRig") as Node3D
	_player = _scene.get_node_or_null("World/Player") as Node3D


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		DisplayServer.window_set_size(_size)
		return false
	# 拨到目标位置，并撤掉触发区：一碰就刷怪，刷怪瞬间的自发光会把画面染橙
	if _frame == 4:
		for node: Node in _scene.get_children():
			if String(node.name).begins_with("Trigger_"):
				node.queue_free()
		var enemies := _scene.get_node_or_null("Enemies")
		if enemies != null:
			enemies.queue_free()
		if _player != null:
			_player.position = Vector3(_player_x, 0.06, 0.0)
			for node: Node in _player.find_children("*", "MeshInstance3D", true, false):
				if String(node.name) == "AimMarker":
					(node as MeshInstance3D).visible = false
		if _rig != null and _rig.has_method(&"snap_to_target"):
			_rig.call(&"snap_to_target")
		return false
	# 等 CameraRig 的 lerp 收敛（follow_speed 10，0.6 s 已到 99.8%）
	if _frame < 44:
		return false
	var view := get_root().get_visible_rect().size
	var path := "%s/%s_%dx%d.png" % [OUT, _tag, int(view.x), int(view.y)]
	var err := get_root().get_texture().get_image().save_png(path)
	print("TITHE ROAD PLAY ", path, " -> ", error_string(err))
	quit()
	return true
