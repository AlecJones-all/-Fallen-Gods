extends SceneTree
## 第 3 关 P0 探针：地面连续性 + 关键碰撞 + 出口。
##
## 用法: godot --headless --path . --script res://tools/market_probe.gd
## 检查项：
##   1. 三条纵线（x = −3 / 0 / 6）向下打射线不许打空（中线在萨姆工作台前止步，
##      工作台是合法障碍物，由第 3 项单独验证）；相邻采样高差 ≤ 0.25 m；
##   2. 关键障碍物（绞架双柱 / 两列摊位 / 工作台 / 两只收容笼 / 四面围栏）
##      在体心高度向内打射线必须命中；
##   3. 出口 Area3D 存在、level_index=2、覆盖 ≥ 2 m。

const SCENE := "res://scenes/levels/gallows_market.tscn"

var _scene: Node3D
var _frame := 0
var _fails: Array[String] = []


func _initialize() -> void:
	var packed := load(SCENE) as PackedScene
	if packed == null:
		push_error("missing " + SCENE)
		quit(2)
		return
	_scene = packed.instantiate() as Node3D
	get_root().add_child(_scene)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 3:
		return false
	var space := _scene.get_world_3d().direct_space_state

	# 1：纵线连续性（起点高 6 m，终点 −2 m）。高差只统计地面点（y < 0.5），
	# 绞架立柱、摊位、工作台这类合法障碍物的顶面不算地面台阶。
	for line: Array in [[-3.0, 22.0, -22.0], [0.0, 22.0, -14.0], [6.0, 22.0, -22.0]]:
		var misses := 0
		var max_step := 0.0
		var prev := 999.0
		var steps := int(line[1] - line[2])
		for i in steps + 1:
			var z: float = line[1] - float(i)
			var hit := _ray(space, Vector3(line[0], 6.0, z), Vector3(line[0], -2.0, z))
			if hit.is_empty():
				misses += 1
				continue
			var y: float = hit["position"].y
			if y >= 0.5:
				continue
			if prev < 900.0:
				max_step = maxf(max_step, absf(y - prev))
			prev = y
		print("LINE x=%d misses=%d max_step=%.3f" % [int(line[0]), misses, max_step])
		if misses > 0:
			_fails.append("x=%d 地面有 %d 处打空" % [int(line[0]), misses])
		if max_step > 0.25:
			_fails.append("x=%d 地面高差 %.2f m" % [int(line[0]), max_step])

	# 2：关键碰撞体（沿各自的内法线方向打向体心，必须命中）
	var solids: Array = [
		["gallows_post_L", Vector3(-2.95, 1.7, 3.0), Vector3(1, 0, 0)],
		["gallows_post_R", Vector3(2.95, 1.7, 3.0), Vector3(-1, 0, 0)],
		["stall_L", Vector3(-10.2, 1.1, 1.5), Vector3(1, 0, 0)],
		["stall_R", Vector3(10.2, 1.1, 1.5), Vector3(-1, 0, 0)],
		["bench", Vector3(0.5, 1.1, -17.0), Vector3(0, 0, 1)],
		["cage_plaza", Vector3(-13.8, 1.3, -1.5), Vector3(1, 0, 0)],
		["cage_yard", Vector3(7.8, 1.3, -19.5), Vector3(-1, 0, 0)],
		["fence_far", Vector3(-17.0, 1.2, 7.0), Vector3(1, 0, 0)],
		["fence_back", Vector3(0.0, 1.1, -22.0), Vector3(0, 0, 1)],
		["fence_gate", Vector3(9.5, 1.0, 22.0), Vector3(0, 0, -1)],
	]
	for solid: Array in solids:
		var center: Vector3 = solid[1]
		var from: Vector3 = center + (solid[2] as Vector3) * 3.0
		var hit := _ray(space, from, center)
		var ok := not hit.is_empty()
		print("SOLID %s hit=%s" % [solid[0], ok])
		if not ok:
			_fails.append("%s 没有碰撞" % solid[0])

	# 3：出口
	var gate := _scene.get_node_or_null("ExitGate") as Area3D
	if gate == null:
		_fails.append("缺 ExitGate")
	else:
		var box: BoxShape3D = null
		for child in gate.get_children():
			if child is CollisionShape3D:
				box = child.shape as BoxShape3D
		var index := int(gate.get("level_index"))
		print("EXIT level_index=%d size=%s" % [index, box.size if box != null else "none"])
		if index != 2:
			_fails.append("ExitGate level_index 应为 2，实际 %d" % index)
		if box == null or box.size.z < 2.0:
			_fails.append("出口覆盖不足")

	# 4：遭遇触发区与波次管理器
	var runner := _scene.get_node_or_null("Encounters")
	print("ENCOUNTERS node=%s" % str(runner != null))
	if runner == null:
		_fails.append("缺 EncounterRunner")
	for trigger: String in ["Trigger_plaza", "Trigger_yard"]:
		var area := _scene.get_node_or_null("Encounters/" + trigger) as Area3D
		print("TRIGGER %s found=%s" % [trigger, str(area != null)])
		if area == null:
			_fails.append("缺触发区 " + trigger)

	# 5：萨姆待机动画在播
	var sam := _scene.get_node_or_null("Sam")
	var anim_ok := false
	if sam != null:
		for player in sam.find_children("*", "AnimationPlayer", true, false):
			var anim_player := player as AnimationPlayer
			if anim_player.get_animation_list().size() > 0 and anim_player.is_playing():
				anim_ok = true
	print("SAM idle_playing=%s" % str(anim_ok))
	if not anim_ok:
		_fails.append("萨姆待机动画未播放")

	# 6：绞架分件齐整（演出 rig 依赖）
	var gallows := _scene.get_node_or_null("Gallows")
	var missing: Array[String] = []
	if gallows == null:
		missing.append("Gallows")
	else:
		for part_name: String in ["beam", "rope_1", "rope_2", "rope_3"]:
			if gallows.find_children(part_name, "MeshInstance3D", true, false).is_empty():
				missing.append(part_name)
	print("GALLOWS parts_missing=%s" % str(missing))
	if not missing.is_empty():
		_fails.append("绞架分件缺 " + ", ".join(missing))

	if _fails.is_empty():
		print("GALLOWS MARKET PROBE OK")
	else:
		for f in _fails:
			print("FAIL: ", f)
	quit(1 if not _fails.is_empty() else 0)
	return true


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	return space.intersect_ray(query)
