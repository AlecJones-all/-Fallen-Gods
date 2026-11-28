extends SceneTree
## 验证正门锁死：玩家越过前庭线后两扇门合拢、门洞碰撞启用。

var _scene: Node
var _frame := 0


func _initialize() -> void:
	_scene = (load("res://scenes/levels/whitewash_chapel.tscn") as PackedScene).instantiate()
	get_root().add_child(_scene)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 4:
		var player := _scene.get_node_or_null("Player") as Node3D
		player.global_position = Vector3(0.0, 0.06, 0.0)
	if _frame == 300:
		var left := _scene.get_node_or_null("DoorHingeL") as Node3D
		var right := _scene.get_node_or_null("DoorHingeR") as Node3D
		var blocker := _scene.get_node_or_null("DoorBlocker") as StaticBody3D
		var shape := blocker.get_child(0) as CollisionShape3D if blocker != null else null
		print("DOOR left_deg=", rad_to_deg(left.rotation.y) if left else "none",
			" right_deg=", rad_to_deg(right.rotation.y) if right else "none",
			" blocker_disabled=", shape.disabled if shape != null else "none")
		quit()
	return false
