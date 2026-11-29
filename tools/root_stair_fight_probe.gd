extends SceneTree
## 第 6 关 P1 验收：波次能不能放、清完能不能推进、死亡能不能回检查点、出口是不是锁着。
##
## 用法: godot --path . --script res://tools/root_stair_fight_probe.gd
##
## 只是自动化走一遍流程，不替代手玩。任一项不通过都会在输出里标 FAIL。

const SCENE := "res://scenes/levels/root_stair.tscn"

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
	await create_timer(1.2).timeout
	_runner = _scene.get_node_or_null("Encounters")
	if _runner == null:
		push_error("missing Encounters node")
		quit(2)
		return
	_check(_scene.get_node_or_null("HUD") != null, "HUD 已挂载")
	_check(_scene.get_node_or_null("ExitGate") != null, "出口存在")
	var gate := _scene.get_node_or_null("ExitGate") as Area3D
	_check(gate != null and not gate.monitoring, "出口在 E 未清前锁着")

	# —— B1：进触发区 → 3 只 grunt ——
	_player.global_position = Vector3(0, _stair_y(33.0), 33.0)
	await create_timer(1.0).timeout
	_check(_count() == 3, "B1 触发后刷出 3 只（实际 %d）" % _count())
	_kill_all()
	await create_timer(1.6).timeout
	_check(String(_runner.call(&"state_of", "b1")) == "cleared", "B1 清场后标记 cleared")

	# —— C：三波顺序推进 ——
	_player.global_position = Vector3(0, 0.06, 7.0)
	await create_timer(1.0).timeout
	_check(_count() == 5, "C 第 1 波 5 只（实际 %d）" % _count())
	_kill_all()
	await create_timer(2.0).timeout
	_check(_count() == 6, "C 第 2 波 6 只（实际 %d）" % _count())
	_kill_all()
	await create_timer(2.0).timeout
	_check(_count() == 6, "C 第 3 波 6 只（实际 %d）" % _count())
	_kill_all()
	await create_timer(2.0).timeout
	_check(String(_runner.call(&"state_of", "c")) == "cleared", "C 三波打完标记 cleared")

	# —— 中庭根结：掐掉一根 → 心跳停 ——
	var c_knots := _scene.find_children("Knot_C*", "", true, false)
	_check(c_knots.size() == 2, "中庭有 2 根心跳根结（实际 %d）" % c_knots.size())
	if not c_knots.is_empty():
		c_knots[0].call(&"take_damage", 99999.0)
		await create_timer(0.5).timeout
		# 拆结后 0.28 s 的收缩 Tween 会 queue_free，所以"已死"也可能是"已释放"
		_check(not is_instance_valid(c_knots[0]) or bool(c_knots[0].call(&"is_dead")),
			"根结被近战/弩的伤害接口打掉")
		_check(float(_scene.get("_pulse_pause_until")) > 0.0, "掐结后心跳被按住 20 s")

	# —— 死亡 → 回最近检查点（C 入口 z 6.4）——
	var hp_max: float = float(_player.call(&"get_max_hp"))
	_player.call(&"take_damage", 9999.0)
	await create_timer(2.2).timeout
	var pos := _player.global_position
	_check(not bool(_player.call(&"is_dead")), "死亡后已复活")
	_check(absf(pos.z - 6.4) < 1.5 and absf(pos.y - 0.12) < 0.6,
		"复活在 C 检查点（实际 z %.1f y %.2f）" % [pos.z, pos.y])
	_check(is_equal_approx(float(_player.call(&"get_current_hp")), hp_max), "复活满血")

	# —— 已清遭遇不复活，未打遭遇仍是 idle ——
	_check(String(_runner.call(&"state_of", "c")) == "cleared", "死亡没有重置已清的 C")
	_check(String(_runner.call(&"state_of", "d")) == "idle", "未打的 D 仍是 idle")

	# —— D → E：打完门厅那一场，出口解锁 ——
	_player.global_position = Vector3(0, 0.06, -17.5)
	await create_timer(1.2).timeout
	_check(_count() == 5, "D 第 1 波 5 只（实际 %d）" % _count())
	_kill_all()
	await create_timer(2.2).timeout
	_check(_count() == 3, "D 第 2 波 3 只（实际 %d）" % _count())
	_kill_all()
	await create_timer(2.2).timeout
	_check(String(_runner.call(&"state_of", "d")) == "cleared", "D 两波打完标记 cleared")

	_player.global_position = Vector3(0, -1.54, -35.0)
	await create_timer(1.2).timeout
	_check(_count() == 5, "E 第 1 波 5 只（实际 %d）" % _count())
	_kill_all()
	await create_timer(2.2).timeout
	_check(_count() == 4, "E 第 2 波 4 只（实际 %d）" % _count())
	_kill_all()
	await create_timer(2.2).timeout
	_check(String(_runner.call(&"state_of", "e")) == "cleared", "E 清场")
	_check(gate != null and not gate.monitoring, "只清场不拆结时门仍锁")
	var e_knots := _scene.find_children("Knot_E*", "", true, false)
	_check(e_knots.size() == 3, "门厅有 3 个根结（实际 %d）" % e_knots.size())
	for k in e_knots:
		if is_instance_valid(k):
			k.call(&"take_damage", 99999.0)
	await create_timer(0.6).timeout
	_check(gate != null and gate.monitoring, "3 结全拆后门开")

	# —— 塌坑：掉下去扣 8 血并弹回坑沿 ——
	await create_timer(1.4).timeout
	var hp_before: float = float(_player.call(&"get_current_hp"))
	_player.global_position = Vector3(0, 1.2, -4.0)
	await create_timer(1.0).timeout
	var after := _player.global_position
	var outside: bool = absf(after.x) > 7.4 or after.z > -0.4 or after.z < -7.6
	_check(outside, "掉坑后弹回坑沿（实际 x %.1f z %.1f）" % [after.x, after.z])
	_check(float(_player.call(&"get_current_hp")) < hp_before, "掉坑扣血（%.0f → %.0f）" % [
		hp_before, float(_player.call(&"get_current_hp"))])

	print("PROBE fails=", _fails.size())
	for f in _fails:
		print("  FAIL ", f)
	print("PROBE verdict=", "OK" if _fails.is_empty() else "FAIL")
	quit()


func _count() -> int:
	var n := 0
	for e in get_nodes_in_group(&"enemies"):
		# 根结也挂在 enemies 组里（为了能被近战打到），但不算波次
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


func _stair_y(z: float) -> float:
	var t: float = clampf((36.0 - z) / 28.0, 0.0, 1.0)
	return 9.6 - t * 9.6 + 0.06
