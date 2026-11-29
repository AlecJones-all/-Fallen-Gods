extends SceneTree
## 第 6 关 P1 战斗状态走查：把人放进触发区，等怪刷出来再出单帧。
##
## 用法:
##   godot --path . --script res://tools/root_stair_fight_shot.gd -- 1280 720 c_fight 7 0 20
##   参数：宽 高 标签 玩家Z 玩家X 正交

const SCENE := "res://scenes/levels/root_stair.tscn"
const OUT := "res://art/previews/root_stair"

var _size := Vector2i(1280, 720)
var _tag := "fight"
var _player_z := 7.0
var _player_x := 0.0
var _ortho := 20.0
var _post_z := 0.0
var _scene: Node3D
var _rig: Node3D
var _player: Node3D
var _frames := 0
var _spawned_at := -1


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
		_post_z = float(args[6])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_scene = (load(SCENE) as PackedScene).instantiate() as Node3D
	get_root().add_child(_scene)
	_rig = _scene.get_node_or_null("CameraRig") as Node3D
	_player = _scene.get_node_or_null("Player") as Node3D
	if _rig != null:
		_rig.set_physics_process(false)
	if _player != null:
		var y: float = 0.06
		if _player_z >= 36.0:
			y = 9.66
		elif _player_z > 8.0:
			y = 9.6 - (36.0 - _player_z) * (9.6 / 28.0) + 0.06
		elif _player_z <= -34.0:
			y = -1.54
		_player.global_position = Vector3(_player_x, y, _player_z)
		for node in _player.find_children("*", "MeshInstance3D", true, false):
			if node.name == "AimMarker":
				node.visible = false


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 3 and _rig != null and _player != null:
		_rig.rotation_degrees = Vector3(-40, 18, 0)
		_rig.set("_base_ortho_size", _ortho)
		_rig.call("_update_projection")
		_rig.global_position = _player.global_position + Vector3(0.0, 1.0, 0.0)
		if _rig.has_method("snap_to_target"):
			_rig.call("snap_to_target")
		return false
	if _spawned_at < 0 and _frames > 20:
		var n := get_nodes_in_group(&"enemies").size()
		if n > 0:
			_spawned_at = _frames
			if not is_zero_approx(_post_z) and _player != null:
				_player.global_position = Vector3(_player_x, 0.06, _post_z)
			print("SPAWNED ", n, " at frame ", _frames, " post_z=", _post_z)
	if _spawned_at > 0 and _frames >= _spawned_at + 80:
		var view := get_root().get_visible_rect().size
		var path := "%s/p1_%s_%dx%d.png" % [OUT, _tag, int(view.x), int(view.y)]
		var err := get_root().get_texture().get_image().save_png(path)
		print("FIGHT SHOT ", path, " -> ", error_string(err), " enemies=", get_nodes_in_group(&"enemies").size())
		quit()
		return true
	if _frames > 400:
		print("FIGHT SHOT timeout, enemies=", get_nodes_in_group(&"enemies").size())
		quit()
		return true
	return false
