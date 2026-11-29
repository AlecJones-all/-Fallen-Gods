extends SceneTree
## 诊断：蓟相 GLB 落位后的实际世界包围盒与节点树。

const SCENE := "res://scenes/levels/thread_court.tscn"


func _initialize() -> void:
	var packed := load(SCENE) as PackedScene
	var scene := packed.instantiate()
	scene.set("combat_enabled", false)
	get_root().add_child(scene)
	await create_timer(1.0).timeout
	for child in scene.get_children():
		if child is Node3D and not (child is MultiMeshInstance3D) and child.name != "Player" \
				and child.name != "CameraRig" and not child.name.begins_with("Exit"):
			var aabb := _merged(child)
			print("%s | pos=%s | aabb=%s" % [child.name, child.position, aabb])
	quit()


func _merged(node: Node3D) -> AABB:
	var merged := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var xf := Transform3D()
			var cur: Node = n
			while cur != null and cur != node:
				if cur is Node3D:
					xf = (cur as Node3D).transform * xf
				cur = cur.get_parent()
			var world := xf * (n as MeshInstance3D).get_aabb()
			if first:
				merged = world
				first = false
			else:
				merged = merged.merge(world)
	return merged
