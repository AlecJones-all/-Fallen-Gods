extends SceneTree
## 第3关实机取景：使用关卡自带的相机，只把玩家挪到给定 Z，
## 等 GLB 与相机跟随稳定后出单帧。inspection 视角自带取景位。
##
## 用法:
##   godot --path . --script res://tools/l3_play_shots.gd -- 1280 720 game 5
##   godot --path . --script res://tools/l3_play_shots.gd -- 1680 720 overhead 5
##   godot --path . --script res://tools/l3_play_shots.gd -- 1280 720 bench 5
## 视角: game / overhead / wide / reverse / bench / gallows

const SCENE := "res://scenes/levels/gallows_market.tscn"
const OUT := "res://art/previews/gallows_market"

var _size := Vector2i(1280, 720)
var _tag := "game"
var _player_z := 5.0
var _view := "game"
var _frame := 0
var _shot_frame := 60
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
		_view = args[4]
	if _view == "snap_mid":
		_shot_frame = 80
	elif _view == "snap_end":
		_shot_frame = 200
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	DisplayServer.window_set_size(_size)
	_scene = (load(SCENE) as PackedScene).instantiate()
	get_root().add_child(_scene)
	_rig = _scene.get_node_or_null("CameraRig") as Node3D
	_player = _scene.get_node_or_null("Player") as Node3D


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		_player.global_position = Vector3(1.8, 0.42, _player_z)
		DisplayServer.window_set_size(_size)
		return false
	if _frame == 4:
		if _rig != null and _player != null:
			if _rig.has_method("snap_to_target"):
				_rig.call("snap_to_target")
		return false
	if _frame == 6 and _view != "game":
		var inspection := Camera3D.new()
		_scene.add_child(inspection)
		match _view:
			"overhead":
				inspection.projection = Camera3D.PROJECTION_ORTHOGONAL
				inspection.size = 62
				inspection.position = Vector3(0, 70, 0)
				inspection.rotation_degrees = Vector3(-90, 0, 0)
			"wide":
				inspection.fov = 57
				inspection.position = Vector3(15, 9.5, 26)
				inspection.look_at(Vector3(0, 1.6, -2))
			"reverse":
				inspection.fov = 57
				inspection.position = Vector3(4, 5.5, -21)
				inspection.look_at(Vector3(0, 2.2, 6))
			"bench":
				inspection.fov = 50
				inspection.position = Vector3(3.4, 2.3, -13.2)
				inspection.look_at(Vector3(-0.3, 1.3, -16.8))
			"gallows":
				inspection.fov = 50
				inspection.position = Vector3(8.5, 3.4, 11.5)
				inspection.look_at(Vector3(0, 2.4, 3))
			"snap_mid", "snap_end":
				inspection.fov = 50
				inspection.position = Vector3(7.5, 3.2, 9.8)
				inspection.look_at(Vector3(0, 2.6, 3))
		inspection.current = true
	if _frame == 8 and _view.begins_with("snap"):
		_scene.call("_gallows_performance")  # 绳断梁歪演出：帧 8 触发，按 _shot_frame 出片
	if _frame < _shot_frame:
		return false
	var view := get_root().get_visible_rect().size
	var path := "%s/play_%s_%dx%d.png" % [OUT, _tag, int(view.x), int(view.y)]
	var err := get_root().get_texture().get_image().save_png(path)
	print("PLAY SHOT ", path, " -> ", error_string(err), " view=", view)
	quit()
	return true
