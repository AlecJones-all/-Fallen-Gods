extends SceneTree
## 验证第5关流程：进殿锁门 → 第一波教卫 → 清空后 Boss 克莱门斯 → 讨伐落闩。

var _scene: Node
var _frame := 0


func _initialize() -> void:
	_scene = (load("res://scenes/levels/sunken_cathedral.tscn") as PackedScene).instantiate()
	get_root().add_child(_scene)


func _enemies() -> Array:
	var out: Array = []
	for child in _scene.get_children():
		if child.is_in_group(&"enemies"):
			out.append(child)
	return out


func _bosses() -> Array:
	var out: Array = []
	for child in _scene.get_children():
		if child.is_in_group(&"boss"):
			out.append(child)
	return out


func _process(_delta: float) -> bool:
	_frame += 1
	var player := _scene.get_node_or_null("Player") as Node3D
	if _frame == 5:
		var lore := 0
		for child in _scene.get_children():
			if child.name.begins_with("Lore"):
				lore += 1
		print("STEP0 lore=", lore, " gate=", _scene.get_node_or_null("ExitGate") != null,
			" bar=", _scene.get_node_or_null("ExitBar") != null)
	if _frame == 10:
		player.global_position = Vector3(0.0, 0.06, 3.0)
	if _frame == 70:
		print("STEP1 wave=", _scene.get("_wave"), " alive=", _scene.get("_alive"),
			" enemies=", _enemies().size())
		for e in _enemies():
			e.call(&"take_damage", 9999.0)
	if _frame == 130:
		player.global_position = Vector3(0.0, 0.06, -8.0)
	if _frame == 190:
		var bosses := _bosses()
		var boss_name := ""
		var boss_hp := -1.0
		if bosses.size() > 0:
			boss_name = String(bosses[0].call(&"get_display_name"))
			boss_hp = float(bosses[0].call(&"get_current_hp"))
		print("STEP2 wave=", _scene.get("_wave"), " bosses=", bosses.size(),
			" name=", boss_name, " hp=", boss_hp)
		for b in bosses:
			b.call(&"take_damage", 99999.0)
	if _frame == 320:
		print("STEP3 wave=", _scene.get("_wave"),
			" bar_gone=", _scene.get("_exit_bar") == null,
			" barrier_gone=", _scene.get("_exit_barrier") == null,
			" boss_freed=", _bosses().size() == 0)
		quit()
	return false
