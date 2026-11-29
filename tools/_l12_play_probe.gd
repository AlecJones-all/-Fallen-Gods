extends SceneTree
## 第 12 关试玩探针：演示波能不能放、清完出口开不开、死亡回不回检查点、
## 主路各段的地面高度对不对（门厅 → 中殿 → 穹庭 → 后殿台面 → 指挥台）。
##
## 用法: godot --path . --script res://tools/_l12_play_probe.gd
##
## 只是自动化走一遍流程，不替代手玩。任一项不通过都会标 FAIL。

const SCENE := "res://scenes/levels/scar_choir.tscn"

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
	await create_timer(1.4).timeout
	_runner = _scene.get_node_or_null("Encounters")
	if _runner == null:
		push_error("missing Encounters node")
		quit(2)
		return
	_check(_scene.get_node_or_null("HUD") != null, "HUD 已挂载")
	var gate := _scene.get_node_or_null("ExitGate") as Area3D
	_check(gate != null, "出口存在")
	_check(gate != null and not gate.monitoring, "出口在演示波清完前锁着")

	# —— 主路地面高度：A 门厅 / B 中殿 / C 穹庭 / 指挥台 / 后殿台面 ——
	var spots := [
		[Vector3(0, 0.06, 44.0), 0.0, "A 门厅地面"],
		[Vector3(0, 0.06, 20.0), 0.0, "B 中殿主道"],
		[Vector3(5, 0.06, -1.5), 0.0, "C 穹庭入口（避开指挥台斜坡）"],
		[Vector3(0, 0.06, -13.0), 0.0, "C 穹庭北侧"],
		[Vector3(0, 1.0, -42.5), 0.96, "E 后殿台面"],
		[Vector3(0, 0.56, -6.0), 0.56, "指挥台台面"],
		# 两条隐形斜坡的中段：传送上去让重力落稳，验证坡面真的可走
		[Vector3(0, 1.0, -26.5), 0.45, "后殿坡中段"],
		[Vector3(0, 1.0, -1.8), 0.25, "指挥台坡中段"],
	]
	for s: Array in spots:
		var target: Vector3 = s[0]
		_player.global_position = target
		await create_timer(0.9).timeout
		var pos := _player.global_position
		var want_y: float = s[1]
		_check(absf(pos.y - want_y) < 0.35, "%s 落地高度（期望 %.2f 实际 %.2f）" % [s[2], want_y, pos.y])

	# —— 斜坡剖面：射线确认"越往里走越高"，防倒扣回归 ——
	# （首次交付时两条坡 pitch 写反，探针只有传送测试没发现，实机楼梯上不去。）
	var space := get_root().world_3d.direct_space_state
	var slopes := [
		{"name": "后殿坡剖面", "zs": [-25.6, -26.3, -27.0, -27.7]},
		{"name": "指挥台坡剖面", "zs": [-1.2, -1.7, -2.2, -2.5]},
	]
	for slope: Dictionary in slopes:
		var prev := -0.05
		var ascending := true
		var heights := PackedStringArray()
		for z: float in slope["zs"]:
			var query := PhysicsRayQueryParameters3D.create(
				Vector3(0, 3.0, z), Vector3(0, -1.0, z))
			# 玩家可能正好站在剖面上，把它的碰撞体排除掉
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
		_check(ascending, "%s 单调升高（%s）" % [slope["name"], " → ".join(heights)])

	# —— 演示波：进穹庭触发区 → 5 只 ——
	_player.global_position = Vector3(0, 0.06, 2.0)
	await create_timer(1.2).timeout
	_check(_count() == 5, "演示波触发后 5 只（实际 %d）" % _count())
	_kill_all()
	await create_timer(2.0).timeout
	_check(String(_runner.call(&"state_of", "c")) == "cleared", "演示波清场标记 cleared")
	_check(gate != null and gate.monitoring, "清场后出口解锁")

	# —— 死亡 → 回检查点（穹庭入口 z 5）——
	_player.global_position = Vector3(0, 0.06, -12.0)
	await create_timer(0.8).timeout
	var hp_max: float = float(_player.call(&"get_max_hp"))
	_player.call(&"take_damage", 9999.0)
	await create_timer(2.2).timeout
	var pos := _player.global_position
	_check(not bool(_player.call(&"is_dead")), "死亡后已复活")
	_check(absf(pos.z - 5.0) < 2.5, "复活在穹庭检查点（实际 z %.1f）" % pos.z)
	_check(is_equal_approx(float(_player.call(&"get_current_hp")), hp_max), "复活满血")
	_check(String(_runner.call(&"state_of", "c")) == "cleared", "死亡没有重置已清的演示波")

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


func _kill_all() -> void:
	for e in get_nodes_in_group(&"enemies"):
		if e is CharacterBody3D and is_instance_valid(e) and not bool(e.call(&"is_dead")):
			e.call(&"take_damage", 99999.0)


func _check(ok: bool, label: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + label)
	if not ok:
		_fails.append(label)
