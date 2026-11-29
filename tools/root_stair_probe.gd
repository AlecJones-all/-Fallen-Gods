extends SceneTree
## 第 6 关 P0 验收探针：敌人能不能沿不可见斜坡走上阶梯。
##
## 用法: godot --path . --script res://tools/root_stair_probe.gd
##
## 玩家放在阶梯顶端，3 只 grunt 放在梯底，跑到第一只登顶或 40 s 超时。
## 判定用真实时钟而不是帧数——探针窗口的渲染帧率不等于物理帧率。

const SCENE := "res://scenes/levels/root_stair.tscn"
const ENEMY := "res://scenes/enemies/enemy.tscn"
const TOP_Z := 44.0
const TIMEOUT_MS := 40000

var _scene: Node3D
var _enemies: Array[Node3D] = []
var _start_ms := 0
var _next_report := 0.0
var _frames := 0


func _initialize() -> void:
	var packed := load(SCENE) as PackedScene
	_scene = packed.instantiate() as Node3D
	get_root().add_child(_scene)
	var player := _scene.get_node_or_null("Player") as Node3D
	if player != null:
		player.global_position = Vector3(0, 9.66, TOP_Z)
	var packed_enemy := load(ENEMY) as PackedScene
	for i in 3:
		var e := packed_enemy.instantiate() as Node3D
		_scene.add_child(e)
		e.call(&"configure", &"grunt", 6, Vector3(-3.0 + i * 3.0, 1.6, 10.0))
		_enemies.append(e)
	_start_ms = Time.get_ticks_msec()


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	var elapsed := (Time.get_ticks_msec() - _start_ms) / 1000.0
	if elapsed >= _next_report:
		var line := "t=%5.1fs" % elapsed
		for e in _enemies:
			if is_instance_valid(e):
				line += "  [y %.2f z %.1f]" % [e.global_position.y, e.global_position.z]
		print(line)
		_next_report += 4.0
	var best := -100.0
	var top_z := -100.0
	for e in _enemies:
		if is_instance_valid(e):
			best = maxf(best, e.global_position.y)
			top_z = maxf(top_z, e.global_position.z)
	if top_z > 36.5:
		print("PROBE OK 从梯底走到 A 厅地板（Z %.1f / y %.2f），用时 %.1f s" % [top_z, best, elapsed])
		quit()
		return true
	if elapsed > TIMEOUT_MS / 1000.0:
		print("PROBE FAIL 40 s 内没走上 A 厅，最远 Z=%.1f / y=%.2f（检查斜坡顶端与地板齐平）" % [top_z, best])
		quit()
		return true
	return false
