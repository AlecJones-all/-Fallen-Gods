extends SceneTree
## 第1关实机取景：用关卡自带的相机，
## 只把玩家挪到给定 Z，等 GLB 与相机跟随稳定后出单帧。
##
## 用法:
##   godot --path . --script res://tools/village_play_shots.gd -- 1280 720 gate 24
##   godot --path . --script res://tools/village_play_shots.gd -- 1680 720 street 10
##   godot --path . --script res://tools/village_play_shots.gd -- 1280 720 cradle -12 -2.2 hud
## 第 6 个参数给 `hud` 时保留顶栏与按键表，默认隐藏（构图判断要不带 UI）。
## 第 7 个参数给 `combat` 时保留关卡的遭遇触发。

const SCENE := "res://scenes/levels/burning_village.tscn"
const OUT := "res://art/previews/burning_village"

var _size := Vector2i(1280, 720)
var _tag := "play"
var _player_z := 12.0
var _player_x := 0.0
var _show_hud := false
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
		_show_hud = args[5] == "hud"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	DisplayServer.window_set_size(_size)
	_scene = (load(SCENE) as PackedScene).instantiate()
	if args.size() < 7 or args[6] != "combat":
		_scene.set("_wave", 3)
	get_root().add_child(_scene)
	_rig = _scene.get_node_or_null("CameraRig") as Node3D
	_player = _scene.get_node_or_null("Player") as Node3D
	if _player != null:
		for node in _player.find_children("*", "MeshInstance3D", true, false):
			if node.name == "AimMarker":
				node.visible = false
	var hud := _scene.get_node_or_null("HUD") as CanvasLayer
	if hud != null:
		hud.visible = _show_hud


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		DisplayServer.window_set_size(_size)
		# 取景图里不要出现"栅栏自己合拢"这一刻
		_scene.set("_front_sealed", true)
		return false
	if _frame == 4 and _player != null:
		_player.global_position = Vector3(_player_x, 0.06, _player_z)
		if _rig != null and _rig.has_method("snap_to_target"):
			_rig.call("snap_to_target")
		return false
	if _frame == 24 and _player != null:
		_player.global_position = Vector3(_player_x, 0.06, _player_z)
	if _frame < 40:
		return false
	var view := get_root().get_visible_rect().size
	var path := "%s/play_%s_%dx%d.png" % [OUT, _tag, int(view.x), int(view.y)]
	var err := get_root().get_texture().get_image().save_png(path)
	print("VILLAGE PLAY SHOT ", path, " -> ", error_string(err))
	quit()
	return true
