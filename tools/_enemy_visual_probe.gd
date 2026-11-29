extends SceneTree
## 敌人模型/动画冒烟测试：三类 enemy 实例化 → GLB 是否挂上、动画是否在播。
##
## 用法: godot --path . --script res://tools/_enemy_visual_probe.gd

var _fails: Array[String] = []


func _initialize() -> void:
	_run()


func _check(ok: bool, label: String) -> void:
	print(("  OK  " if ok else "  FAIL ") + label)
	if not ok:
		_fails.append(label)


func _run() -> void:
	var enemy_scene := load("res://scenes/enemies/enemy.tscn") as PackedScene
	_check(enemy_scene != null, "enemy.tscn 加载")
	var kinds := ["grunt", "shooter", "brute"]
	for kind in kinds:
		var enemy := enemy_scene.instantiate() as Node3D
		get_root().add_child(enemy)
		enemy.call(&"configure", StringName(kind), 4, Vector3.ZERO)
		await create_timer(0.5).timeout
		var visual: Node3D = enemy.get("_visual_node")
		_check(visual != null, "%s: _visual_node 已挂载" % kind)
		if visual == null:
			enemy.queue_free()
			continue
		var names := PackedStringArray()
		for c in visual.get_children():
			names.append(String(c.name))
		print("    visual children: ", names)
		var found_ap: AnimationPlayer = null
		for n in visual.find_children("*", "AnimationPlayer", true, false):
			found_ap = n as AnimationPlayer
			break
		_check(found_ap != null, "%s: AnimationPlayer 存在" % kind)
		if found_ap != null:
			var list := found_ap.get_animation_list()
			print("    clips: ", list)
			for clip in ["idle", "walk", "attack", "death"]:
				_check(list.has(clip), "%s: clip %s 存在" % [kind, clip])
			var playing := found_ap.current_animation
			print("    playing: ", playing)
			_check(playing != "", "%s: 正在播放动画" % kind)
		var body: MeshInstance3D = enemy.get("_body_mesh")
		if body != null:
			_check(not body.visible, "%s: 灰盒胶囊已隐藏" % kind)
		enemy.queue_free()
		await create_timer(0.1).timeout

	await _check_wave_override(enemy_scene)

	print("")
	if _fails.is_empty():
		print("ALL PASS")
		quit(0)
	else:
		print("FAILURES: ", _fails)
		quit(1)

func _check_wave_override(enemy_scene: PackedScene) -> void:
	const WOLF := "res://art/environments/髓林/食梦狼.glb"
	var enemy := enemy_scene.instantiate() as Node3D
	enemy.call(&"configure", &"grunt", 7, Vector3.ZERO)
	enemy.call(&"set_visual", WOLF)
	root.add_child(enemy)
	var visual: Node3D = enemy.get("_visual_node")
	_check(visual != null and enemy.get("_visual_path") == WOLF, "入树前指定的狼外观生效")
	enemy.call(&"configure", &"shooter", 7, Vector3.ZERO)
	_check(visual == enemy.get("_visual_node"), "重复配置保留关卡模型实例")
	var animator := enemy.get("_anim_player") as AnimationPlayer
	if animator != null:
		var expected := {&"idle": "Wolf|Wolf_Stand", &"walk": "Wolf|Wolf_Run", &"attack": "Wolf|Wolf_Attack", &"death": "Wolf|Wolf_Death"}
		for action in expected:
			enemy.call(&"_play_anim", action)
			_check(animator.current_animation == expected[action], "狼动作 %s 已映射" % action)
	_check(animator != null, "狼动画控制器存在")
	enemy.call(&"set_visual", "")
	_check(enemy.get("_visual_path") == enemy.get("_model_path"), "清除覆盖后使用当前兵种模型")
	_check(not visual.is_inside_tree(), "旧模型已从画面移除")
	enemy.queue_free()
	await process_frame
