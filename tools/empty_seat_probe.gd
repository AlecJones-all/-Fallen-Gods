extends SceneTree
## 第 13 关「空席」验收探针：走行无卡点 + 审判两路（答错出波/全对开门）+ 出口锁。
##
## 用法: godot --path . --script res://tools/empty_seat_probe.gd
## 任一项不通过都会在输出里标 FAIL，最后打 PROBE verdict。

const SCENE := "res://scenes/levels/empty_seat.tscn"

var _scene: Node3D
var _player: Node3D
var _runner: Node
var _fails: Array[String] = []


func _initialize() -> void:
	_scene = (load(SCENE) as PackedScene).instantiate() as Node3D
	get_root().add_child(_scene)
	_player = _scene.get_node_or_null("Player") as Node3D
	_run()


func _check(ok: bool, what: String) -> void:
	if ok:
		print("ok ", what)
	else:
		print("FAIL ", what)
		_fails.append(what)


func _count() -> int:
	var n := 0
	for enemy in get_nodes_in_group(&"enemies"):
		if not bool(enemy.call(&"is_dead")):
			n += 1
	return n


func _kill_all() -> void:
	for enemy in get_nodes_in_group(&"enemies"):
		if not bool(enemy.call(&"is_dead")):
			enemy.call(&"take_damage", 99999.0, Vector3.ZERO, 0.0)


func _run() -> void:
	await create_timer(1.4).timeout
	_runner = _scene.get_node_or_null("Encounters")
	_check(_scene.get_node_or_null("HUD") != null, "HUD 已挂载")
	var gate := _scene.get_node_or_null("ExitGate") as Area3D
	_check(gate != null and not gate.monitoring, "审判未过前出口锁着")
	for id in ["q1", "q2", "q3"]:
		var trigger := _runner.find_child("Trigger_" + id, true, false) as Area3D
		_check(trigger != null and not trigger.monitoring,
			"%s 触发区已停用（答错才手动开波）" % id)

	# —— 走行：A → 桥 1 缓坡 → 甲岛 → 乙岛，隐形坡两端必须齐平 ——
	_player.global_position = Vector3(0, 0.2, 51.0)
	await create_timer(0.8).timeout
	_check(absf(_player.global_position.y) < 0.35, "A 渡口落地（y %.2f）" % _player.global_position.y)
	_player.global_position = Vector3(0, 0.2, 39.0)
	await create_timer(0.8).timeout
	var y_mid := _player.global_position.y
	_check(y_mid > -1.4 and y_mid < 0.3, "桥 1 缓坡中段可行走（y %.2f）" % y_mid)
	_player.global_position = Vector3(0, -0.6, 28.6)
	await create_timer(0.8).timeout
	_check(absf(_player.global_position.y + 0.72) < 0.3,
		"缓坡末端齐平甲岛地面（y %.2f）" % _player.global_position.y)
	_player.global_position = Vector3(2.5, -0.6, 17.0)
	await create_timer(0.8).timeout
	_check(absf(_player.global_position.x - 2.5) < 1.5 and _player.global_position.y > -1.5,
		"桥 2 错位段可走（x %.1f）" % _player.global_position.x)
	_player.global_position = Vector3(0, -0.6, 9.0)
	await create_timer(0.8).timeout
	_check(_player.global_position.y > -1.5, "乙岛进法庭（y %.2f）" % _player.global_position.y)

	# —— 殿门闸门：审判未过前挡住 ——
	_player.global_position = Vector3(0, -0.6, -9.4)
	await create_timer(0.8).timeout
	_check(_player.global_position.z > -10.6, "殿门拦住去路（z %.2f）" % _player.global_position.z)

	# —— 答错问一：出波 → 清场 → 石头复位 ——
	var named := _scene.get_node_or_null("Stone_Q1_named") as Area3D
	var empty := _scene.get_node_or_null("Stone_Q1_empty") as Area3D
	_check(named != null and empty != null, "问一两块应答石都在")
	_scene.call(&"_on_stone_chosen", named, 0)
	await create_timer(1.0).timeout
	_check(_count() == 4, "答错问一刷出 4 只（实际 %d）" % _count())
	_kill_all()
	await create_timer(1.6).timeout
	_check(String(_runner.call(&"state_of", "q1")) == "cleared", "q1 清场")
	await create_timer(1.0).timeout
	_check(not bool(named.get("answered")), "答错的石头 1.2 s 后复位可重选")

	# —— 三问全对：门房播动画、殿门滑开、出口解锁 ——
	var empty_stone: Area3D = null
	for i in 3:
		empty_stone = _scene.get_node_or_null("Stone_Q%d_empty" % (i + 1)) as Area3D
		_scene.call(&"_on_stone_chosen", empty_stone, i)
		await create_timer(0.3).timeout
	_check(int(_scene.get("_answered_right")) == 3, "三问全对（%d/3）" % int(_scene.get("_answered_right")))
	var keeper := _scene.get_node_or_null("Keeper") as Node3D
	var anims := keeper.find_children("*", "AnimationPlayer", true, false)
	_check(anims.size() > 0 and (anims[0] as AnimationPlayer).is_playing(),
		"门房播放「准予通行」动画")
	await create_timer(1.8).timeout
	_check(_scene.get("_facade_barrier") == null or not is_instance_valid(
		_scene.get("_facade_barrier") as Node), "殿门闸门已撤")
	_check(_scene.get("_home_barrier") == null or not is_instance_valid(
		_scene.get("_home_barrier") as Node), "门口隐形闸门已撤")
	_check(gate.monitoring, "审判通过后出口解锁")

	# —— 门房台基 / 王座台：坡端齐平、台面接得住（传送只能验表面，行走靠下面的敌人）——
	_player.global_position = Vector3(0, -0.55, -8.0)
	await create_timer(0.9).timeout
	_check(absf(_player.global_position.y - 0.4) < 0.35,
		"门房台基接住了玩家（y %.2f）" % _player.global_position.y)
	_player.global_position = Vector3(0, -0.55, -24.9)
	await create_timer(0.9).timeout
	_player.global_position = Vector3(0, -0.55, -29.0)
	await create_timer(0.9).timeout
	_check(absf(_player.global_position.y - 0.4) < 0.35,
		"王座台面接住了玩家（y %.2f）" % _player.global_position.y)

	# —— 整段 C→D 用一只 grunt 走通：法庭 → 台基坡 → 殿门 → 下坡 → 神殿 ——
	var walker := (load("res://scenes/enemies/enemy.tscn") as PackedScene).instantiate() as Node3D
	walker.call(&"configure", &"grunt", 13, Vector3(0, -0.64, -3.0))
	_scene.add_child(walker)
	walker.global_position = Vector3(0, -0.64, -3.0)
	_player.global_position = Vector3(0, -0.66, -14.5)
	await create_timer(9.0).timeout
	var epos: Vector3 = walker.global_position
	_check(epos.z < -12.0 and epos.y > -1.2,
		"敌人从法庭走台阶、过殿门、下坡进神殿（z %.1f y %.2f）" % [epos.z, epos.y])
	walker.call(&"take_damage", 99999.0)
	await create_timer(0.5).timeout

	# —— 露台：门内小室挡墙没挡路 ——
	_player.global_position = Vector3(0, -0.6, -12.5)
	await create_timer(0.8).timeout
	_player.global_position = Vector3(0, -0.6, -33.5)
	await create_timer(0.8).timeout
	_player.global_position = Vector3(0, -0.6, -44.5)
	await create_timer(0.8).timeout
	_check(_player.global_position.y > -1.5, "露台尽头可行走（y %.2f）" % _player.global_position.y)

	# —— 开门之后：走进门内小室不坠落、不出门洞范围（站 −46.9，避开出口闸门）——
	_player.global_position = Vector3(0, -0.55, -46.9)
	await create_timer(0.9).timeout
	var rpos := _player.global_position
	_check(rpos.y > -1.5, "门内小室地板接住了玩家（y %.2f）" % rpos.y)
	_check(rpos.z > -47.05 and rpos.z < -46.3, "玩家站在门洞内（z %.2f）" % rpos.z)

	# —— 死亡回最近检查点（D 殿门 z −11.5）——
	_player.call(&"take_damage", 9999.0)
	await create_timer(2.2).timeout
	var pos := _player.global_position
	_check(not bool(_player.call(&"is_dead")), "死亡后已复活")
	_check(absf(pos.z + 11.5) < 2.0, "复活在 D 检查点（z %.1f）" % pos.z)

	if _fails.is_empty():
		print("PROBE verdict=OK")
	else:
		print("PROBE verdict=FAIL (%d)" % _fails.size())
	quit()
