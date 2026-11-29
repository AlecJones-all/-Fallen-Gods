extends SceneTree

# 第2关走位探针：按住 W 从出生点走到出口，检查门洞与栅栏是否挡人。
# 灰盒版用的是 tithe_gate_graybox.tscn，这里指向渲染版。
# 门闩自 P0 起拦在 x≈45.35，第二波清完才抬起来；探针先替玩家清场，
# 验的是"门开之后整条路通"，门闩本身的拦截由 _check_bar 单独断言。
const SCENE := "res://scenes/levels/tithe_road.tscn"
const GOAL := 45.6
const LIMIT_SEC := 25.0

var _f := 0
var _t := 0.0
var _m: Node
var _player: Node3D
var _max_x := 0.0
var _last_x := 0.0
var _stuck := 0.0
var _done := false
var _at_gate := false
var _bar_seen := false


func _initialize() -> void:
	_m = (load(SCENE) as PackedScene).instantiate()
	get_root().add_child(_m)
	_player = _m.get_node_or_null("World/Player") as Node3D


func _physics_process(delta: float) -> bool:
	_f += 1
	if _f < 8 or _done:
		return _done
	if _f == 8:
		_check_bar()
		if _m.has_method(&"_open_exit"):
			_m.set("_wave", 2)
			_m.call(&"_open_exit")
		Input.action_press("move_forward")
	if _player == null:
		print("WALK FAIL: no player")
		return true
	_t += delta
	var pos := _player.position
	var x := pos.x
	if x > _max_x:
		_max_x = x
	# 过门洞时把横向位置打出来，卡住才知道卡在哪一侧
	if not _at_gate and x > 11.5 and x < 12.8:
		_at_gate = true
		print("WALK 过门：x=%.2f z=%.2f" % [x, pos.z])
	if absf(x - _last_x) < 0.002:
		_stuck += delta
	else:
		_stuck = 0.0
	_last_x = x
	if x >= GOAL:
		Input.action_release("move_forward")
		print("WALK OK  到达 x=%.1f，用时 %.1fs，z=%.2f" % [x, _t, pos.z])
		_done = true
		return true
	if _stuck > 3.0:
		Input.action_release("move_forward")
		print("WALK FAIL 卡在 x=%.2f z=%.2f（%.1fs 没动）" % [x, pos.z, _stuck])
		_done = true
		return true
	if _t > LIMIT_SEC:
		Input.action_release("move_forward")
		print("WALK FAIL 超时，最远 x=%.1f，z=%.2f" % [_max_x, pos.z])
		_done = true
		return true
	return false


## 清场前门闩必须在：横木挂在 World 下、碰撞体单独一段。
func _check_bar() -> void:
	var bar := _m.get_node_or_null("World/ExitBar") as Node3D
	var barrier := _m.get_node_or_null("World/ExitBarrier")
	_bar_seen = bar != null and barrier != null
	if _bar_seen:
		print("BAR OK  门闩在 x=%.2f" % bar.position.x)
	else:
		print("BAR FAIL 门闩缺失（横木 %s / 碰撞 %s）" % [bar, barrier])
