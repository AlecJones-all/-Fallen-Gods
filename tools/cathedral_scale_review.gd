extends SceneTree
## 第 5 关体量走查：单机位、单帧，按给定分辨率出图。
##
## 用法:
##   godot --path . --script res://tools/cathedral_scale_review.gd -- 1280 720 1280x720_wide 4 40
## 参数依次为：宽 高 标签 玩家Z 正交大小 是否剖视(0/1)。缺省 = 1280 720 16x9 4 38 0。

const SCENE := "res://scenes/levels/sunken_cathedral.tscn"
const OUT := "res://art/previews/sunken_cathedral"

var _size := Vector2i(1280, 720)
var _tag := "16x9"
var _player_z := 4.0
var _ortho := 38.0
var _reveal := false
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
		_reveal = int(args[5]) != 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	DisplayServer.window_set_size(_size)
	var packed := load(SCENE) as PackedScene
	if packed == null:
		push_error("missing " + SCENE)
		quit(2)
		return
	_scene = packed.instantiate()
	get_root().add_child(_scene)
	_rig = _scene.get_node_or_null("CameraRig") as Node3D
	_player = _scene.get_node_or_null("Player") as Node3D
	if _rig != null:
		_rig.set_physics_process(false)
	if _player != null:
		_player.global_position = Vector3(0.0, 0.06, _player_z)
		for node in _player.find_children("*", "MeshInstance3D", true, false):
			if node.name == "AimMarker":
				node.visible = false


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		DisplayServer.window_set_size(_size)
		return false
	if _frame == 6:
		if _reveal:
			var walls := _scene.get_node_or_null("WallRoot")
			if walls != null:
				walls.visible = false
			else:
				push_warning("WallRoot missing, reveal skipped")
		if _rig != null:
			_rig.rotation_degrees = Vector3(-40, 16, 0)
			_rig.set("_base_ortho_size", _ortho)
			_rig.call("_update_projection")
		if _rig != null and _player != null:
			_rig.global_position = _player.global_position + Vector3(0.0, 1.0, 0.0)
			if _rig.has_method("snap_to_target"):
				_rig.call("snap_to_target")
		return false
	if _frame < 30:
		return false
	var view := get_root().get_visible_rect().size
	var cam: Camera3D = _rig.get_node_or_null("Camera3D") if _rig != null else null
	if cam != null:
		print("CAM ortho=", cam.projection == Camera3D.PROJECTION_ORTHOGONAL, " size=", cam.size,
			" pos=", cam.global_position, " view=", view)
	var path := "%s/%s_%dx%d.png" % [OUT, _tag, int(view.x), int(view.y)]
	var err := get_root().get_texture().get_image().save_png(path)
	print("CATHEDRAL REVIEW ", path, " -> ", error_string(err))
	quit()
	return true
