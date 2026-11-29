extends SceneTree
## 第 3 关战斗流程自动走查：锁门 → 波次 1 → 清场 → 波次 2 → 清场 → 门闩沉下。
## 用法: godot --headless --path . --script res://tools/market_flow.gd
##
## 替代人工实机走查的自动化部分：玩家用瞬移踩触发区，敌人用 take_damage 强杀；
## 验证 EncounterRunner 波次推进、门楼合拢+碰撞、门闩撤除三段流程。

const SCENE := "res://scenes/levels/gallows_market.tscn"

var _scene: Node
var _player: Node3D
var _runner: Node
var _stage := -1
var _wait := 0.0
var _fails: Array[String] = []
var _started := {"plaza": false, "yard": false}
var _cleared := {"plaza": false, "yard": false}


func _initialize() -> void:
	_scene = (load(SCENE) as PackedScene).instantiate()
	get_root().add_child(_scene)
	_player = _scene.get_node_or_null("Player") as Node3D


func _goto(at: Vector3) -> void:
	_player.global_position = at


func _kill_all(id: String) -> void:
	var count := 0
	for enemy in _runner._alive.get(id, []):
		if is_instance_valid(enemy) and not enemy.is_dead():
			enemy.take_damage(99999.0)
			count += 1
	print("KILLED ", id, " x", count)


func _alive(id: String) -> int:
	return _runner.alive_count(id)


func _fail(msg: String) -> void:
	_fails.append(msg)
	print("FAIL: ", msg)
	_finish()


func _finish() -> void:
	if _fails.is_empty():
		print("GALLOWS MARKET FLOW OK")
	else:
		for f in _fails:
			print("FLOW FAIL: ", f)
	quit(1 if not _fails.is_empty() else 0)


func _process(delta: float) -> bool:
	_wait -= delta
	match _stage:
		-1:  # 等关卡 _ready 建好 Encounters 再接信号
			_runner = _scene.get_node_or_null("Encounters")
			if _runner != null:
				_runner.encounter_started.connect(func(id: String) -> void: _started[id] = true)
				_runner.encounter_cleared.connect(func(id: String) -> void: _cleared[id] = true)
				_stage = 0
		0:  # 进广场触发区（顺带踩过锁门线）
			if _wait <= 0.0:
				_goto(Vector3(1.8, 0.42, 10.6))
				_stage = 1
				_wait = 5.0
		1:  # 等波次 1 刷满 4 只
			if _started.get("plaza"):
				if _alive("plaza") >= 4:
					print("WAVE1 spawned=4")
					_stage = 2
					_wait = 2.0
				elif _wait <= 0.0:
					_fail("波次 1 未刷满（alive=%d）" % _alive("plaza"))
			elif _wait <= 0.0:
				_fail("plaza 触发区未生效")
		2:  # 强杀波次 1，等清场
			if _wait <= 0.0:
				_kill_all("plaza")
				_stage = 3
				_wait = 5.0
		3:
			if _cleared.get("plaza"):
				print("WAVE1 cleared")
				_goto(Vector3(1.8, 0.42, -7.6))
				_stage = 4
				_wait = 5.0
			elif _wait <= 0.0:
				_fail("波次 1 未清场")
		4:  # 等波次 2 刷满 3 只
			if _started.get("yard"):
				if _alive("yard") >= 3:
					print("WAVE2 spawned=3")
					_stage = 5
					_wait = 2.0
				elif _wait <= 0.0:
					_fail("波次 2 未刷满（alive=%d）" % _alive("yard"))
			elif _wait <= 0.0:
				_fail("yard 触发区未生效")
		5:
			if _wait <= 0.0:
				_kill_all("yard")
				_stage = 6
				_wait = 5.0
		6:
			if _cleared.get("yard"):
				print("WAVE2 cleared")
				_stage = 7
				_wait = 3.0  # 门闩 Tween 0.7 s
			elif _wait <= 0.0:
				_fail("波次 2 未清场")
		7:  # 终检：门闩撤除 + 门楼已锁，随后触发绞架演出
			if _wait <= 0.0:
				if _scene.get("_exit_bar") != null:
					_fail("门闩未撤除")
				else:
					print("EXIT BAR dropped")
				if not _scene.get("_locked"):
					_fail("门楼未锁")
				else:
					print("FRONT DOOR locked")
				if _scene.get_node_or_null("ExitGate") == null:
					_fail("缺 ExitGate")
				_stage = 8
				_wait = 0.5
		8:  # 读"三道空绳圈"牌文 → 绳断梁歪演出
			if _wait <= 0.0:
				var noose := _scene.get_node_or_null("LoreNoose")
				if noose == null:
					_fail("缺 LoreNoose")
				else:
					noose.activated.emit()
					print("LORE triggered")
				_stage = 9
				_wait = 4.0
		9:  # 演出断言：梁歪到位、绳圈甩下停稳、一次性标志
			if _wait <= 0.0:
				if not _scene.get("_gallows_played"):
					_fail("绞架演出未触发")
				else:
					var beam: Node3D = _scene.get("_gallows_beam")
					var ropes: Array = _scene.get("_gallows_ropes")
					if beam == null or ropes.size() < 3:
						_fail("绞架分件缺失")
					else:
						print("GALLOWS beam_rot=%.3f rope_rot=%.3f" % [beam.rotation.z, ropes[1].rotation.z])
						if absf(beam.rotation.z - 0.02) > 0.01:
							_fail("横梁未歪到位")
						if absf(ropes[1].rotation.z + 0.80) > 0.1:
							_fail("绳圈未停稳")
				_finish()
	return false
