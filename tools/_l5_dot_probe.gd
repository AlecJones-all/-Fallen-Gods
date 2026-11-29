extends SceneTree
## 诊断：找出第5关截图里那个橙色圆点是谁画的。
## 打印 root 下所有 autoload 画布层、可见 Control、以及橙色/发光的网格。

var _scene: Node
var _frame := 0


func _initialize() -> void:
	_scene = (load("res://scenes/levels/sunken_cathedral.tscn") as PackedScene).instantiate()
	get_root().add_child(_scene)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 30:
		return false
	print("== root children beyond scene ==")
	for child in get_root().get_children():
		if child == _scene or child is Window == false and child.name == get_root().name:
			continue
		print("  ", child.name, " [", child.get_class(), "]")
	print("== visible controls ==")
	for control in _all_controls(get_root()):
		if control.visible and control.get_global_rect().size != Vector2.ZERO:
			print("  ", control.get_path(), " rect=", control.get_global_rect())
	print("== orange-ish meshes ==")
	for mi in _scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi as MeshInstance3D
		var mat := mesh.get_active_material(0)
		if mat is BaseMaterial3D == false:
			continue
		var bm := mat as BaseMaterial3D
		var c := bm.albedo_color
		if c.r > 0.7 and c.g > 0.25 and c.g < 0.6 and c.b < 0.3:
			print("  ", mesh.get_path(), " albedo=", c, " xform=", mesh.global_position)
	quit()
	return true


func _all_controls(node: Node) -> Array:
	var out: Array = []
	if node is Control:
		out.append(node)
	for child in node.get_children():
		out.append_array(_all_controls(child))
	return out
