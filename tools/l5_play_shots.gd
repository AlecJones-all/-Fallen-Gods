extends SceneTree
## 第5关实机取景：使用关卡自带的跟随镜头，
## 只把玩家挪到给定 Z，等 GLB 与相机跟随稳定后出单帧。
##
## 用法:
##   godot --path . --script res://tools/l5_play_shots.gd -- 1280 720 entry 15
##   godot --path . --script res://tools/l5_play_shots.gd -- 1280 720 boss -6
##   godot --path . --script res://tools/l5_play_shots.gd -- 1280 720 altar -11
##   godot --path . --script res://tools/l5_play_shots.gd -- 1280 720 overhead 0 overhead

const SCENE := "res://scenes/levels/sunken_cathedral.tscn"
const OUT := "res://art/previews/sunken_cathedral"

var _size := Vector2i(1280, 720)
var _tag := "play"
var _player_z := 5.0
var _view := "game"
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
		_view = args[4]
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
		_scene.set("_wave", 3)
		_scene.set("_locked", true)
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
		if _view == "overhead":
			inspection.projection = Camera3D.PROJECTION_ORTHOGONAL
			inspection.size = 56
			inspection.set_cull_mask_value(2, false)
			inspection.position = Vector3(0, 70, -0.5)
			inspection.rotation_degrees = Vector3(-90, 0, 0)
		else:
			inspection.fov = 57
			var reverse := _view == "reverse"
			inspection.position = Vector3(3.4, 5, -18) if reverse else Vector3(-2, 6, 19)
			inspection.look_at(Vector3(0, 1.7, 4) if reverse else Vector3(0, 2, -8))
		inspection.current = true
	if _frame < 60:
		return false
	var view := get_root().get_visible_rect().size
	var path := "%s/play_%s_%dx%d.png" % [OUT, _tag, int(view.x), int(view.y)]
	var err := get_root().get_texture().get_image().save_png(path)
	print("PLAY SHOT ", path, " -> ", error_string(err), " view=", view)
	quit()
	return true
