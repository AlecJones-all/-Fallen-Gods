extends SceneTree
## 第 7 关「髓林」验收探针。
##
## 用法: godot --path . --script res://tools/marrow_forest_probe.gd
##
## 检查：结构完整性（树群批处理 / 碰撞 / 道具 / 灯光 / 触发区）、可走性（射线探地）、
## 梦境兽形与食梦狼 Boss 能否实例化并受击、帧率与渲染负载。全过打 PROBE OK。

const SCENE := "res://scenes/levels/marrow_forest.tscn"
const ENEMY := "res://scenes/enemies/enemy.tscn"
const WOLF_VISUAL := "res://art/environments/髓林/食梦狼.glb"
const BOSS := "res://scenes/enemies/marrow_wolf_boss.tscn"
const FLOOR_POINTS := [
	Vector3(0, 5, 44.0), Vector3(3.5, 5, 26.0), Vector3(0, 5, 4.0),
	Vector3(3.0, 5, -16.0), Vector3(0, 5, -35.0),
]
const FPS_FRAMES := 150

var _frame := 0
var _scene: Node3D
var _pass := 0
var _fail := 0
var _beast: Node3D
var _boss: Node3D
var _phase := "structure"
var _fps_start_ms := 0


func _initialize() -> void:
	var packed := load(SCENE) as PackedScene
	if packed == null:
		print("PROBE FAIL 场景加载失败")
		quit(2)
		return
	_scene = packed.instantiate() as Node3D
	get_root().add_child(_scene)


func _check(name: String, ok: bool, detail := "") -> void:
	if ok:
		_pass += 1
		print("  [PASS] ", name, ("  " + detail if detail != "" else ""))
	else:
		_fail += 1
		print("  [FAIL] ", name, ("  " + detail if detail != "" else ""))


func _process(_delta: float) -> bool:
	_frame += 1
	match _phase:
		"structure":
			if _frame >= 6:
				_check_structure()
				_phase = "walkable"
		"walkable":
			if _frame >= 10:
				_check_walkable()
				_phase = "beast"
				_spawn_beast()
		"beast":
			if _frame >= 40:
				_check_beast()
				_phase = "boss"
				_spawn_boss()
		"boss":
			if _frame >= 90:
				_check_boss()
				_phase = "fps"
				_fps_start_ms = Time.get_ticks_msec()
		"fps":
			if _frame >= 90 + FPS_FRAMES:
				_check_fps()
				_finish()
				return true
	return false


func _check_structure() -> void:
	print("—— 结构 ——")
	var player := _scene.get_node_or_null("Player")
	_check("玩家出生点", player != null)
	var trunks := _scene.get_node_or_null("TreeTrunks") as StaticBody3D
	var trunk_count := 0
	if trunks != null:
		trunk_count = trunks.get_child_count()
	_check("树干碰撞", trunk_count >= 80, "%d 根" % trunk_count)
	var trees := 0
	var tree_instances := 0
	for node in _scene.get_children():
		if node is MultiMeshInstance3D and String(node.name).begins_with("Trees"):
			trees += 1
			tree_instances += (node as MultiMeshInstance3D).multimesh.instance_count
	_check("树变体批处理", trees >= 12, "%d 变体 / %d 棵" % [trees, tree_instances])
	for prop in ["BoneRockC", "BoneRockE", "GrassPatchC", "GrassPatchD"]:
		_check("道具 " + prop, _scene.get_node_or_null(prop) != null)
	var orbs := _scene.find_children("EchoOrb*", "MeshInstance3D", true, false)
	_check("回声团", orbs.size() >= 2, "%d 团" % orbs.size())
	var gate := _scene.get_node_or_null("ExitGate") as Area3D
	_check("出口门", gate != null)
	_check("Boss 前出口锁定", gate != null and not bool(gate.get("monitoring")))
	var runner := _scene.get_node_or_null("Encounters")
	var triggers := 0
	if runner != null:
		triggers = runner.find_children("Trigger_*", "Area3D", true, false).size()
	_check("遭遇触发区", triggers >= 4, "%d 场" % triggers)
	_check("Boss 触发区", _scene.get_node_or_null("BossTrigger") != null)
	var lights := 0
	for node in _scene.get_children():
		if node is Light3D:
			lights += 1
	_check("灯光", lights >= 10, "%d 盏" % lights)


func _check_walkable() -> void:
	print("—— 可走性（射线探地）——")
	var space := get_root().world_3d.direct_space_state
	var player := _scene.get_node_or_null("Player") as Node3D
	var exclude: Array[RID] = []
	if player != null:
		exclude.append(player.get_rid())
	for point: Vector3 in FLOOR_POINTS:
		var query := PhysicsRayQueryParameters3D.create(point, point + Vector3(0, -12, 0))
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		var ok := not hit.is_empty() and absf(hit.position.y) < 0.6
		_check("地面 @ (%.0f, %.0f)" % [point.x, point.z], ok,
			"" if ok else "y=%.2f" % (hit.position.y if not hit.is_empty() else NAN))


func _spawn_beast() -> void:
	var packed := load(ENEMY) as PackedScene
	_beast = packed.instantiate() as Node3D
	_beast.call(&"configure", &"beast", 7, Vector3(3.0, 0.06, 20.0))
	_beast.call(&"set_visual", WOLF_VISUAL)
	_scene.add_child(_beast)


func _check_beast() -> void:
	print("—— 梦境兽形（enemy + visuals 换装）——")
	var alive := is_instance_valid(_beast)
	_check("兽形存活", alive)
	if not alive:
		return
	var wolf: Node = _beast.get("_visual_node")
	_check("狼模型挂载", wolf != null)
	_check("敌人分组", _beast.is_in_group(&"enemies"))
	var hp0: float = _beast.call(&"get_current_hp")
	_beast.call(&"take_damage", 5.0)
	var hp1: float = _beast.call(&"get_current_hp")
	_check("受击掉血", hp1 < hp0, "%.0f→%.0f" % [hp0, hp1])
	_beast.queue_free()


func _spawn_boss() -> void:
	var packed := load(BOSS) as PackedScene
	_boss = packed.instantiate() as Node3D
	_boss.call(&"configure", 7, Vector3(0, 0.1, -30.0))
	_scene.add_child(_boss)


func _check_boss() -> void:
	print("—— 食梦狼 Boss ——")
	var alive := is_instance_valid(_boss)
	_check("Boss 存活", alive)
	if not alive:
		return
	_check("Boss 分组（HUD 血条）", _boss.is_in_group(&"boss"))
	var display: String = _boss.call(&"get_display_name")
	_check("名字 = 食梦狼", display == "食梦狼", display)
	var wolf: Node = _boss.get("_wolf")
	_check("狼模型挂载", wolf != null)
	var anim: Node = _boss.get("_anim")
	_check("动画栈可用", anim != null and (anim as AnimationPlayer).get_animation_list().size() >= 6)
	var hp0: float = _boss.call(&"get_max_hp")
	_check("Boss 血量已按层缩放", hp0 > 700.0, "%.0f" % hp0)
	_boss.queue_free()


func _check_fps() -> void:
	print("—— 帧率与负载 ——")
	var elapsed := float(Time.get_ticks_msec() - _fps_start_ms) / 1000.0
	var fps := FPS_FRAMES / maxf(elapsed, 0.001)
	var draw_calls := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_check("帧率", fps >= 60.0, "%.0f fps（探针窗口）" % fps)
	print("  draw_calls=%d primitives=%d" % [draw_calls, prims])


func _finish() -> void:
	print("PROBE RESULT pass=%d fail=%d" % [_pass, _fail])
	if _fail == 0:
		print("PROBE OK 髓林全部验收项通过")
	else:
		print("PROBE FAIL 有未通过项，见 [FAIL] 行")
	quit(0 if _fail == 0 else 1)
