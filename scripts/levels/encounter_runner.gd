extends Node3D
## 通用波次管理器（第 6 关 P1 首次使用，第 7—15 关可直接复用）
##
## 只负责四件事：
## 1. 进触发区按顺序放波次，一波清完再放下一波；
## 2. 记住哪些遭遇已经清过，死亡重来时不再重复；
## 3. 玩家死亡后把人送回最近检查点，并只重置"正在打"的那一场；
## 4. 给全场敌人一个速度倍率（心跳、闸门这类场景节奏用）。
##
## 关卡侧用法：
##   var runner := EncounterRunner.new()
##   add_child(runner)
##   runner.setup(player, 6)
##   runner.add_checkpoint(Vector3(0, 9.66, 44), Vector3(16, 6, 6))
##   runner.add_encounter({
##       "id": "b1",
##       "trigger": {"center": Vector3(0, 5, 32), "size": Vector3(22, 6, 4)},
##       "waves": [{"kinds": ["grunt", "grunt", "grunt"], "spawns": [Vector3(...), ...]}],
##   })
##   runner.encounter_cleared.connect(_on_cleared)

signal encounter_started(id: String)
signal encounter_cleared(id: String)
signal wave_started(id: String, index: int, total: int)
signal player_respawned

const ENEMY_SCENE := preload("res://scenes/enemies/enemy.tscn")
const RESPAWN_DELAY := 0.9
const WAVE_GAP := 0.8
const POLL_SEC := 0.1
const SPAWN_LIFT := 0.06

var _player: Node3D
var _floor_number := 1
var _spawn_root: Node3D
var _specs: Dictionary = {}
var _triggers: Dictionary = {}
var _state: Dictionary = {}
var _alive: Dictionary = {}
var _token: Dictionary = {}
var _checkpoints: Array[Dictionary] = []
var _checkpoint := Vector3.ZERO
var _respawning := false
var _speed_mult := 1.0


func setup(player: Node3D, floor_number: int, spawn_root: Node3D = null) -> void:
	_player = player
	_floor_number = floor_number
	_spawn_root = spawn_root if spawn_root != null else self
	if _player != null and _player.has_signal(&"died") and not _player.is_connected(&"died", _on_player_died):
		_player.connect(&"died", _on_player_died)


func add_checkpoint(center: Vector3, size: Vector3) -> void:
	var index := _checkpoints.size()
	_checkpoints.append({"center": center})
	if index == 0:
		_checkpoint = center
	var area := Area3D.new()
	area.name = "Checkpoint%d" % index
	area.collision_layer = 0
	area.collision_mask = 2
	area.monitoring = true
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	area.add_child(shape)
	area.position = center
	area.body_entered.connect(_on_checkpoint.bind(center))
	add_child(area)


func add_encounter(spec: Dictionary) -> void:
	var id := String(spec.get("id", ""))
	if id.is_empty():
		push_warning("encounter without id ignored")
		return
	_specs[id] = spec
	_state[id] = &"idle"
	_alive[id] = []
	var trigger: Dictionary = spec.get("trigger", {})
	var center: Vector3 = trigger.get("center", Vector3.ZERO)
	var size: Vector3 = trigger.get("size", Vector3(20, 6, 3))
	var area := Area3D.new()
	area.name = "Trigger_" + id
	area.collision_layer = 0
	area.collision_mask = 2
	area.monitoring = true
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	area.add_child(shape)
	area.position = center
	area.body_entered.connect(_on_trigger.bind(id))
	add_child(area)
	_triggers[id] = area


func state_of(id: String) -> String:
	return String(_state.get(id, &""))


func is_cleared(id: String) -> bool:
	return _state.get(id, &"") == &"cleared"


func alive_count(id: String) -> int:
	var list: Array = _alive.get(id, [])
	var count := 0
	for enemy in list:
		if is_instance_valid(enemy) and not _is_dead_enemy(enemy):
			count += 1
	return count


## 0.0 以上；1.0 是正常速度。心跳期由关卡调高、结束后调回。
func set_speed_multiplier(value: float) -> void:
	_speed_mult = maxf(value, 0.0)
	for id: String in _alive.keys():
		for enemy in _alive[id]:
			if is_instance_valid(enemy) and enemy.has_method(&"set_speed_multiplier"):
				enemy.call(&"set_speed_multiplier", _speed_mult)


# —— 触发与波次 ——

func _on_checkpoint(body: Node3D, center: Vector3) -> void:
	if body == null or not body.is_in_group(&"player"):
		return
	_checkpoint = center


func _on_trigger(body: Node3D, id: String) -> void:
	if body == null or not body.is_in_group(&"player"):
		return
	if _state.get(id, &"idle") != &"idle":
		return
	_run(id)


func _run(id: String) -> void:
	var spec: Dictionary = _specs[id]
	_state[id] = &"running"
	var run_token := int(_token.get(id, 0)) + 1
	_token[id] = run_token
	encounter_started.emit(id)
	var waves: Array = spec.get("waves", [])
	for i in waves.size():
		if int(_token.get(id, 0)) != run_token:
			return
		wave_started.emit(id, i, waves.size())
		_spawn_wave(id, waves[i] as Dictionary)
		await _wait_cleared(id, run_token)
		if int(_token.get(id, 0)) != run_token:
			return
		if i < waves.size() - 1:
			await get_tree().create_timer(WAVE_GAP).timeout
	_state[id] = &"cleared"
	encounter_cleared.emit(id)


func _spawn_wave(id: String, wave: Dictionary) -> void:
	var kinds: Array = wave.get("kinds", [])
	var affix := StringName(String(wave.get("affix", "")))
	var spawns: Array = wave.get("spawns", [])
	## 可选 "visuals"：GLB 路径数组，按序循环分配给本波每个敌人
	## （第 9 关起用法：一条路径让整波小怪共用同一模型）。
	var visuals: Array = wave.get("visuals", [])
	var list: Array = _alive.get(id, [])
	# 波次可带 "scene" 指定自定义敌人场景（如第7关的梦境兽形）；
	# 未指定时用默认人形怪，兼容旧关卡。
	var wave_scene: PackedScene = ENEMY_SCENE
	var scene_path := String(wave.get("scene", ""))
	if not scene_path.is_empty():
		wave_scene = load(scene_path) as PackedScene
	for i in kinds.size():
		var at: Vector3 = spawns[i] if i < spawns.size() else spawns[spawns.size() - 1]
		var enemy := wave_scene.instantiate() as Node3D
		if enemy == null:
			continue
		enemy.call(&"configure", StringName(String(kinds[i])), _floor_number, at + Vector3.UP * SPAWN_LIFT)
		if not visuals.is_empty():
			var visual := String(visuals[i % visuals.size()])
			if not visual.is_empty() and enemy.has_method(&"set_visual"):
				enemy.call(&"set_visual", visual)
		_spawn_root.add_child(enemy)
		enemy.global_position = at + Vector3.UP * SPAWN_LIFT
		if not affix.is_empty() and enemy.has_method(&"apply_affix"):
			enemy.call(&"apply_affix", affix)
		if enemy.has_method(&"set_speed_multiplier"):
			enemy.call(&"set_speed_multiplier", _speed_mult)
		list.append(enemy)
	_alive[id] = list


func _wait_cleared(id: String, run_token: int) -> void:
	while int(_token.get(id, 0)) == run_token and alive_count(id) > 0:
		await get_tree().create_timer(POLL_SEC).timeout


func _is_dead_enemy(enemy: Node) -> bool:
	if enemy.has_method(&"is_dead"):
		return bool(enemy.call(&"is_dead"))
	return false


# —— 死亡与重置 ——

func _on_player_died() -> void:
	if _respawning:
		return
	_respawning = true
	await get_tree().create_timer(RESPAWN_DELAY).timeout
	_reset_running()
	if is_instance_valid(_player) and _player.has_method(&"revive"):
		_player.call(&"revive", _checkpoint + Vector3.UP * 0.06, 1.0)
	player_respawned.emit()
	_respawning = false


## 只重置正在进行的遭遇：清掉残余敌人、状态回 idle、作废旧的协程令牌。
## 已经清过的遭遇保持 cleared，不复活。
func _reset_running() -> void:
	for id: String in _state.keys():
		if _state[id] != &"running":
			continue
		_token[id] = int(_token.get(id, 0)) + 1
		for enemy in _alive.get(id, []):
			if is_instance_valid(enemy):
				enemy.queue_free()
		_alive[id] = []
		_state[id] = &"idle"
