extends SceneTree
## 第 7 关 Boss 走查截图：把玩家送进 Boss 触发区，等食梦狼刷出来后拍照。
##
## 用法: godot --path . --script res://tools/marrow_forest_boss_shot.gd -- 1280 720 标签 等待帧 [正交]

const SCENE := "res://scenes/levels/marrow_forest.tscn"
const OUT := "res://art/previews/髓林"

var _size := Vector2i(1280, 720)
var _tag := "boss"
var _wait := 200
var _ortho := 16.0
var _frame := 0
var _scene: Node
var _rig: Node3D
var _player: Node3D
var _boss: Node3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2:
		_size = Vector2i(int(args[0]), int(args[1]))
	if args.size() >= 3:
		_tag = args[2]
	if args.size() >= 4:
		_wait = int(args[3])
	if args.size() >= 5:
		_ortho = float(args[4])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	DisplayServer.window_set_size(_size)
	var packed := load(SCENE) as PackedScene
	_scene = packed.instantiate()
	get_root().add_child(_scene)
	_rig = _scene.get_node_or_null("CameraRig") as Node3D
	_player = _scene.get_node_or_null("Player") as Node3D


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 4 and _rig != null and _player != null:
		_rig.set("_base_ortho_size", _ortho)
		_rig.call("_update_projection")
		# 直接落进触发区：Boss 应在一两帧内刷出。
		_player.global_position = Vector3(0, 0.06, -30.0)
		_rig.global_position = _player.global_position + Vector3(0.0, 1.0, 0.0)
		if _rig.has_method("snap_to_target"):
			_rig.call("snap_to_target")
		return false
	if _frame == 20 and _boss == null:
		_boss = _scene.get_node_or_null("MarrowWolfBoss") as Node3D
		if _boss != null:
			print("BOSS SPAWNED hp=", _boss.call(&"get_current_hp"))
		else:
			print("BOSS NOT SPAWNED (检查 BossTrigger)")
	if _frame < _wait:
		return false
	var view := get_root().get_visible_rect().size
	var path := "%s/l7_%s_%dx%d.png" % [OUT, _tag, int(view.x), int(view.y)]
	var err := get_root().get_texture().get_image().save_png(path)
	print("L7 SHOT ", path, " -> ", error_string(err))
	if _boss != null and is_instance_valid(_boss):
		print("BOSS at ", _boss.global_position, " hp=", _boss.call(&"get_current_hp"))
	quit()
	return true
