extends SceneTree
## 验证第4关流程：进殿关门 → 第一波 → 第二波 → 清场开门。

var _scene: Node
var _frame := 0
var _phase := 0


func _initialize() -> void:
	_scene = (load("res://scenes/levels/whitewash_chapel.tscn") as PackedScene).instantiate()
	get_root().add_child(_scene)


func _enemies() -> Array:
	var out: Array = []
	for child in _scene.get_children():
		if child.is_in_group(&"enemies"):
			out.append(child)
	return out


func _process(_delta: float) -> bool:
	_frame += 1
	var player := _scene.get_node_or_null("Player") as Node3D
	if _frame == 5:
		var lore := 0
		var gate := _scene.get_node_or_null("ExitGate")
		for child in _scene.get_children():
			if child.name.begins_with("Lore"):
				lore += 1
		var names: Array = []
		for child in _scene.get_children():
			names.append(child.name)
		print("STEP0 lore=", lore, " children=", names)
	if _frame == 10:
		player.global_position = Vector3(0.0, 0.06, 3.0)
	if _frame == 60:
		print("STEP1 wave=", _scene.get("_wave"), " alive=", _scene.get("_alive"), " enemies=", _enemies().size())
		for e in _enemies():
			e.call(&"take_damage", 9999.0)
	if _frame == 120:
		player.global_position = Vector3(0.0, 0.06, -8.0)
	if _frame == 180:
		print("STEP2 wave=", _scene.get("_wave"), " alive=", _scene.get("_alive"), " enemies=", _enemies().size())
		for e in _enemies():
			e.call(&"take_damage", 9999.0)
	if _frame == 420:
		var gate := _scene.get_node_or_null("ExitGate")
		print("STEP3 wave=", _scene.get("_wave"), " alive=", _scene.get("_alive"),
			" gate_monitoring=", gate.monitoring if gate else "none",
			" bar_gone=", _scene.get_node_or_null("ExitBar") == null,
			" barrier_gone=", _scene.get_node_or_null("StaticBody3D") == null)
		quit()
	return false
