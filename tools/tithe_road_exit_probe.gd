extends SceneTree
## 第2关出口探针：第二波清场后，门闩必须抬起、碰撞必须消失。
##
## 不复用真实战斗（敌人会追着玩家跑，结果不稳定）：直接刷一波、逐个打死，
## 验的是"清场 → 开门"这条连线，以及门闩与碰撞体是否都撤干净。
##
## 用法: godot --headless --path . --script res://tools/tithe_road_exit_probe.gd

const SCENE := "res://scenes/levels/tithe_road.tscn"

var _f := 0
var _m: Node3D
var _bar_before := false
var _killed := false


func _initialize() -> void:
	_m = (load(SCENE) as PackedScene).instantiate() as Node3D
	get_root().add_child(_m)


func _process(_delta: float) -> bool:
	_f += 1
	if _f == 5:
		_bar_before = _m.get_node_or_null("World/ExitBar") != null
		_m.set("_wave", 2)
		_m.call(&"_spawn_wave", [Vector3(40.0, 0.08, 0.0)], ["grunt"])
		print("EXIT 清场前门闩=%s，刷 1 名敌人" % _bar_before)
		return false
	if _f == 30 and not _killed:
		_killed = true
		var killed := 0
		var root := _m.get_node_or_null("Enemies")
		if root != null:
			for enemy: Node in root.get_children():
				if enemy.has_method(&"take_damage"):
					enemy.call(&"take_damage", 9999.0)
					killed += 1
		print("EXIT 击杀 %d 名" % killed)
		return false
	if _f == 240:
		var bar := _m.get_node_or_null("World/ExitBar")
		var barrier := _m.get_node_or_null("World/ExitBarrier")
		print("EXIT 清场后门闩=%s 碰撞=%s" % [bar, barrier])
		var ok := _bar_before and bar == null and barrier == null
		print("EXIT %s" % ("OK" if ok else "FAIL"))
		return true
	return false
