extends SceneTree
## 第 9 关试玩探针：演示遭遇能不能放、模型小怪挂没挂上、清完门闩落不落、
## 死亡回不回检查点、主路各段的地面高度对不对。
##
## 用法: godot --path . --script res://tools/_l9_probe.gd
##
## 只是自动化走一遍流程，不替代手玩。任一项不通过都会标 FAIL。

const SCENE := "res://scenes/levels/thread_court.tscn"

var _scene: Node3D
var _player: Node3D
var _runner: Node
var _fails: Array[String] = []


func _initialize() -> void:
	_scene = (load(SCENE) as PackedScene).instantiate() as Node3D
	get_root().add_child(_scene)
	_player = _scene.get_node_or_null("Player") as Node3D
	_run()


func _run() -> void:
	await create_timer(1.6).timeout
	_runner = _scene.get_node_or_null("Encounters")
	if _runner == null:
		push_error("missing Encounters node")
		quit(2)
		return
	_check(_scene.get_node_or_null("HUD") != null, "HUD 已挂载")
	var gate := _scene.get_node_or_null("ExitGate") as Area3D
	_check(gate != null, "出口存在")
	_check(gate != null and not gate.monitoring, "出口在护卫波清完前锁着")
	_check(_scene.get_node_or_null("ExitBar") != null, "门闩横杆存在")
	var lore_count := 0
	for child in _scene.get_children():
		if String(child.name).begins_with("Lore"):
			lore_count += 1
	_check(lore_count == 4, "档案交互点 ×4（实际 %d）" % lore_count)

	# —— 遭遇一（档案廊）：4 只、挂模型 ——
	_player.global_position = Vector3(0, 0.06, 14.0)
	await create_timer(1.6).timeout
	var count := _count()
	_check(count == 4, "档案廊遭遇触发后 4 只（实际 %d）" % count)
	var visual_ok := _visuals_attached()
	_check(visual_ok, "小怪已挂模型外观（胶囊隐藏）")
	_kill_all()
	await create_timer(2.2).timeout
	_check(String(_runner.call(&"state_of", "archive")) == "cleared", "档案廊遭遇 cleared")

	# —— 遭遇二（大厅，两波）：先 5 后 4 ——
	_player.global_position = Vector3(0, 0.06, -2.0)
	await create_timer(1.6).timeout
	_check(_count() == 5, "大厅第一波 5 只（实际 %d）" % _count())
	_kill_all()
	await create_timer(1.6).timeout
	_check(_count() == 4, "大厅第二波 4 只（实际 %d）" % _count())
	_kill_all()
	await create_timer(2.2).timeout
	_check(String(_runner.call(&"state_of", "court")) == "cleared", "大厅遭遇 cleared")
	_check(gate != null and not gate.monitoring, "大厅清完出口仍锁着（还差护卫波）")

	# —— 遭遇三（法台护卫）：5 只，清完开门落闩 ——
	_player.global_position = Vector3(0, 1.4, -15.0)
	await create_timer(1.8).timeout
	_check(_count() == 5, "护卫波 5 只（实际 %d）" % _count())
	_kill_all()
	await create_timer(2.4).timeout
	_check(String(_runner.call(&"state_of", "dais")) == "cleared", "护卫波 cleared")
	_check(gate != null and gate.monitoring, "清场后出口解锁")
	_check(_scene.get_node_or_null("ExitBar") == null, "门闩横杆已撤除")

	# —— 主路地面高度（三场遭遇已清，走位不会再触发波次）：——
	# A 门厅 / B 档案廊 / 检查点2 / C 大厅南沿 / 大厅北段 / 法台坡中段 / 法台 / 后堂
	var spots := [
		[Vector3(0, 0.06, 34.0), 0.0, "A 门厅地面"],
		[Vector3(0, 0.06, 20.0), 0.0, "B 档案廊主道"],
		[Vector3(0, 0.06, 4.0), 0.0, "C 入口检查点"],
		[Vector3(6, 0.06, 1.5), 0.0, "C 大厅南沿"],
		[Vector3(0, 0.06, -10.0), 0.0, "C 大厅北段"],
		[Vector3(0, 1.0, -14.6), 0.72, "法台坡中段"],
		[Vector3(0, 1.4, -20.0), 1.35, "法台台面"],
		[Vector3(-3.0, 1.4, -31.5), 1.35, "E 后堂地面"],
	]
	for s: Array in spots:
		var target: Vector3 = s[0]
		_player.global_position = target
		await create_timer(0.9).timeout
		var pos := _player.global_position
		var want_y: float = s[1]
		_check(absf(pos.y - want_y) < 0.35, "%s 落地高度（期望 %.2f 实际 %.2f）" % [s[2], want_y, pos.y])

	# —— 斜坡剖面：射线确认"越往里走越高"，防倒扣回归 ——
	var space := get_root().world_3d.direct_space_state
	var prev := -0.05
	var ascending := true
	var heights := PackedStringArray()
	for z: float in [-13.2, -14.0, -14.8, -15.6]:
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(0, 3.0, z), Vector3(0, -1.0, z))
		if _player is CollisionObject3D:
			query.exclude = [_player.get_rid()]
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			ascending = false
			heights.append("miss")
			continue
		var h: float = (hit["position"] as Vector3).y
		heights.append("%.2f" % h)
		if h < prev - 0.02:
			ascending = false
		prev = h
	_check(ascending, "法台坡剖面单调升高（%s）" % " → ".join(heights))

	# —— 死亡 → 回检查点（C 入口 z 4）——
	_player.global_position = Vector3(0, 1.4, -20.0)
	await create_timer(0.8).timeout
	var hp_max: float = float(_player.call(&"get_max_hp"))
	_player.call(&"take_damage", 9999.0)
	await create_timer(2.2).timeout
	var pos := _player.global_position
	_check(not bool(_player.call(&"is_dead")), "死亡后已复活")
	_check(absf(pos.z - 4.0) < 2.5, "复活在 C 入口检查点（实际 z %.1f）" % pos.z)
	_check(is_equal_approx(float(_player.call(&"get_current_hp")), hp_max), "复活满血")
	_check(String(_runner.call(&"state_of", "dais")) == "cleared", "死亡没有重置已清的遭遇")

	print("PROBE fails=", _fails.size())
	for f in _fails:
		print("  FAIL ", f)
	print("PROBE verdict=", "OK" if _fails.is_empty() else "FAIL")
	quit()


func _count() -> int:
	var n := 0
	for e in get_nodes_in_group(&"enemies"):
		if e is CharacterBody3D and is_instance_valid(e) and not bool(e.call(&"is_dead")):
			n += 1
	return n


func _visuals_attached() -> bool:
	var any := false
	for e in get_nodes_in_group(&"enemies"):
		if e is CharacterBody3D and is_instance_valid(e):
			var node: Variant = e.get("_visual_node")
			var path: Variant = e.get("_visual_path")
			if node != null and String(path).contains(".glb"):
				any = true
	return any


func _kill_all() -> void:
	for e in get_nodes_in_group(&"enemies"):
		if e is CharacterBody3D and is_instance_valid(e) and not bool(e.call(&"is_dead")):
			e.call(&"take_damage", 99999.0)


func _check(ok: bool, label: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + label)
	if not ok:
		_fails.append(label)
