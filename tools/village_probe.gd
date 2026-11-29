extends SceneTree
## 第 1 关探针：地面连续 / 侧墙碰撞 / 村口合拢门 / 出口 / 交互点。
##
## 用法: godot --headless --path . --script res://tools/village_probe.gd
## 检查项：
##   1. 三条纵线（x = 0 / ±5）从 z=40 到 z=−30 每 1 m 向下打射线，不允许打空；
##   2. 相邻采样点的地面高差 ≤ 0.25 m（本关全平，出现台阶就是几何错了）；
##   3. 左右两侧各有碰撞（街沿的墙 / 连排屋的碰撞盒），街段与院子段都查；
##   4. 村口合拢门：开场碰撞关闭，玩家越过 z<18.2 后合拢并启用碰撞；
##   5. 出口 Area3D 覆盖门洞，payload 指向第 2 关；
##   6. 两个交互点（摇篮 / 石井）存在。

const SCENE := "res://scenes/levels/burning_village.tscn"

var _scene: Node3D
var _frame := 0
var _done := false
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
	if _done or _frame < 3:
		return false
	_done = true
	# 不能在 _process 里 await 再 return true：返回 true 会立刻退出，
	# 后面的合拢门检查根本跑不到。这里只把异步流程踢起来。
	_run()
	return false


func _run() -> void:
	_ground_lines()
	_side_walls()
	_exit()
	_lore()
	await _front_gate()

	if _fails.is_empty():
		print("BURNING VILLAGE PROBE OK")
	else:
		for f in _fails:
			print("FAIL: ", f)
	quit(1 if not _fails.is_empty() else 0)


func _ground_lines() -> void:
	var space := _scene.get_world_3d().direct_space_state
	for x: float in [0.0, -5.0, 5.0]:
		var misses := 0
		var max_step := 0.0
		var prev := 999.0
		for i in 71:
			var z := 40.0 - float(i)
			var hit := _ray(space, Vector3(x, 6.0, z), Vector3(x, -2.0, z))
			if hit.is_empty():
				misses += 1
				continue
			var y: float = hit["position"].y
			if prev < 900.0:
				max_step = maxf(max_step, absf(y - prev))
			prev = y
		print("LINE x=%d misses=%d max_step=%.3f" % [int(x), misses, max_step])
		if misses > 0:
			_fails.append("x=%d 地面有 %d 处打空" % [int(x), misses])
		if max_step > 0.25:
			_fails.append("x=%d 地面高差 %.2f m" % [int(x), max_step])


func _side_walls() -> void:
	var space := _scene.get_world_3d().direct_space_state
	# 从街心往外打：起点不能落在墙体内部，否则 intersect_ray 不算命中
	for z: float in [8.0, -12.0]:
		for side: float in [-1.0, 1.0]:
			var wall := _ray(space, Vector3(side * 5.0, 1.0, z), Vector3(side * 12.0, 1.0, z))
			if wall.is_empty():
				_fails.append("侧墙 side=%d z=%d 没有碰撞" % [int(side), int(z)])
			else:
				print("WALL side=%d z=%d hit=%.2f" % [int(side), int(z), float(wall["position"].x)])


func _front_gate() -> void:
	var blocker := _scene.get_node_or_null("FrontGateBlocker") as StaticBody3D
	if blocker == null:
		_fails.append("缺 FrontGateBlocker")
		return
	var shape := blocker.get_child(0) as CollisionShape3D
	var sealed_before: bool = not shape.disabled
	var player := _scene.get_node_or_null("Player") as Node3D
	if player == null:
		_fails.append("缺 Player")
		return
	# 合拢依赖 _process 里的 Z 判定，等约 2 s 再看
	player.global_position = Vector3(0.0, 0.06, 16.0)
	for i in 130:
		await process_frame
	var sealed_after: bool = not shape.disabled
	print("FRONT GATE sealed=%s -> %s" % [str(sealed_before), str(sealed_after)])
	if sealed_before:
		_fails.append("村口合拢门开场就已经有碰撞")
	if not sealed_after:
		_fails.append("进村后村口没有合拢")


func _exit() -> void:
	var gate := _scene.get_node_or_null("ExitGate") as Area3D
	if gate == null:
		_fails.append("缺 ExitGate")
		return
	var shape := gate.get_node_or_null("Collision") as CollisionShape3D
	var box := shape.shape as BoxShape3D if shape != null else null
	print("EXIT level_index=%s shape=%s door=%s" % [
		gate.get("level_index"), box.size if box != null else "none",
		str(_scene.get_node_or_null("ExitHingeL") != null)])
	if box == null or box.size.x < 3.0:
		_fails.append("出口覆盖不足")
	if _scene.get_node_or_null("ExitHingeL") == null:
		_fails.append("缺出口门扇")
	if int(gate.get("level_index")) != 1:
		_fails.append("出口 level_index 应为 1（第 2 关）")


func _lore() -> void:
	for n in ["CradleRead", "WellRead"]:
		if _scene.get_node_or_null(n) == null:
			_fails.append("缺交互点 " + n)


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1
	return space.intersect_ray(query)
