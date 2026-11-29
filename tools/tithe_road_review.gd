extends SceneTree
## 第2关「什一税道」走查：单机位、单帧、不出怪。
##
## 用法：
##   godot --path . --script res://tools/tithe_road_review.gd -- 1280 720 16x9_a 7 14 -36
##   参数：宽 高 标签 玩家X（局部） 正交 俯角 [hud=0] [flat]
##
## 注意：所有场景操作都必须放在 _process 里做。_initialize 阶段场景虽然已经
## add_child，但 Geometry 还没生成（_ready 未跑），在那边设机位/换材质全是空操作。

const SCENE := "res://scenes/levels/tithe_road.tscn"
const OUT := "res://art/previews/tithe_road"

var _size := Vector2i(1280, 720)
var _tag := "16x9"
var _player_x := 7.0
var _ortho := 14.0
var _pitch := -36.0
var _show_hud := false
var _flat := false
var _frame := 0
var _scene: Node
var _rig: Node3D
var _player: Node3D
var _applied := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2:
		_size = Vector2i(int(args[0]), int(args[1]))
	if args.size() >= 3:
		_tag = args[2]
	if args.size() >= 4:
		_player_x = float(args[3])
	if args.size() >= 5:
		_ortho = float(args[4])
	if args.size() >= 6:
		_pitch = float(args[5])
	if args.size() >= 7:
		_show_hud = args[6] == "1"
	if args.size() >= 8:
		_flat = args[7] == "flat"

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	DisplayServer.window_set_size(_size)
	var packed := load(SCENE) as PackedScene
	if packed == null:
		push_error("missing " + SCENE)
		quit(2)
		return
	_scene = packed.instantiate()
	get_root().add_child(_scene)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		DisplayServer.window_set_size(_size)
		return false
	# 等场景 _ready 完成（Geometry 建好）再动相机与材质
	if _frame == 5 and not _applied:
		_applied = true
		_apply()
		return false
	if _frame < 26:
		return false
	var view := get_root().get_visible_rect().size
	var path := "%s/%s_%dx%d.png" % [OUT, _tag, int(view.x), int(view.y)]
	var err := get_root().get_texture().get_image().save_png(path)
	print("TITHE ROAD REVIEW ", path, " -> ", error_string(err))
	quit()
	return true


func _apply() -> void:
	# 走查不出怪：触发区一碰就刷，刷怪瞬间的自发光球会把画面染橙
	for node: Node in _scene.get_children():
		if String(node.name).begins_with("Trigger_"):
			node.queue_free()
	var enemies := _scene.get_node_or_null("Enemies")
	if enemies != null:
		enemies.queue_free()

	var hud := _scene.get_node_or_null("HUD") as CanvasLayer
	if hud != null:
		hud.visible = _show_hud
		hud.layer = 5 if _show_hud else -5

	_rig = _scene.get_node_or_null("CameraRig") as Node3D
	_player = _scene.get_node_or_null("World/Player") as Node3D
	if _player != null:
		_player.position = Vector3(_player_x, 0.06, 0.0)
		for node: Node in _player.find_children("*", "MeshInstance3D", true, false):
			if String(node.name) == "AimMarker":
				(node as MeshInstance3D).visible = false
	if _rig != null:
		_rig.set_physics_process(false)
		_rig.rotation_degrees = Vector3(_pitch, 45.0, 0.0)
		_rig.set("_base_ortho_size", _ortho)
		var cam := _rig.get_node_or_null("Camera3D") as Camera3D
		if cam != null:
			cam.size = _ortho
		if _player != null:
			_rig.global_position = _player.global_position + Vector3(0.0, 1.0, 0.0)

	if _flat:
		var flat := StandardMaterial3D.new()
		flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flat.albedo_color = Color(0.65, 0.65, 0.65)
		var count := 0
		for node: Node in _scene.find_children("*", "MeshInstance3D", true, false):
			(node as MeshInstance3D).material_override = flat
			count += 1
		var sun := _scene.get_node_or_null("Sun") as DirectionalLight3D
		if sun != null:
			sun.shadow_enabled = false
		print("FLAT MODE meshes=", count)
	var total := _scene.find_children("*", "MeshInstance3D", true, false).size()
	print("MESH COUNT ", total, " player_x=", _player_x, " ortho=", _ortho)
