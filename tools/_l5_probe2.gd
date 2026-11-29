extends SceneTree

func _initialize() -> void:
	var src := "res://art/environments/白洗礼拜堂/沉没大教堂中殿-v2.glb"
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(src), st)
	var n := doc.generate_scene(st) as Node3D
	get_root().add_child(n)
	_dump(n, 0)
	n.force_update_transform()
	print("ROOT scale=", n.scale, " pos=", n.position)
	quit()

func _dump(node: Node, depth: int) -> void:
	var pad := "  ".repeat(depth)
	if node is Node3D:
		var n3 := node as Node3D
		n3.force_update_transform()
		print("%s%s [%s] scale=%s pos=%s" % [pad, node.name, node.get_class(), str(n3.scale), str(n3.position)])
		if node is MeshInstance3D:
			var m := node as MeshInstance3D
			if m.mesh != null:
				var g := m.global_transform * m.get_aabb()
				print("%s   aabb size=%s min=%s surf=%d" % [pad, str(g.size), str(g.position), m.mesh.get_surface_count()])
	else:
		print("%s%s [%s]" % [pad, node.name, node.get_class()])
	for c in node.get_children():
		_dump(c, depth + 1)
