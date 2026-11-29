extends SceneTree
# P0 减面模型一次性验证探针（运行时 GLTF 解析，不依赖导入系统；用后可删）
# 用法: godot --headless --path . --script res://tools/_p0_probe.gd

func _init() -> void:
	var ok := true
	var paths := OS.get_environment("PROBE_GLB_LIST").split(";")
	if paths.is_empty() or (paths.size() == 1 and paths[0].is_empty()):
		paths = PackedStringArray([
			"res://art/characters/阿舍尔/阿舍尔-游戏候选.glb",
			"res://art/characters/克莱门斯/克莱门斯.glb",
			"res://art/characters/莉薇娅/莉薇娅-游戏候选.glb",
		])
	for path in paths:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var t0 := Time.get_ticks_msec()
		var err := doc.append_from_file(path, state)
		if err != OK:
			print("[FAIL] parse ", path, " err=", err)
			ok = false
			continue
		var root := doc.generate_scene(state)
		var acc := {"meshes": 0, "tris": 0, "mats": {}, "min": Vector3(1e9, 1e9, 1e9), "max": Vector3(-1e9, -1e9, -1e9)}
		_scan(root, acc)
		var ms := Time.get_ticks_msec() - t0
		print("[OK] ", path, "  (%d ms)" % ms)
		print("     meshes=", acc.meshes, " tris=", acc.tris, " mats=", acc.mats.keys())
		print("     aabb min=", acc.min, " max=", acc.max)
		root.free()
	if ok:
		quit(0)
	else:
		quit(1)

func _scan(n: Node, acc: Dictionary) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var m := mi.mesh
		if m:
			acc.meshes += 1
			acc.tris += m.get_faces().size() / 3
			var xf := mi.transform
			var ab := xf * m.get_aabb()
			for corner in [ab.position, ab.position + ab.size,
					Vector3(ab.end.x, ab.position.y, ab.position.z),
					Vector3(ab.position.x, ab.end.y, ab.position.z),
					Vector3(ab.position.x, ab.position.y, ab.end.z),
					Vector3(ab.end.x, ab.end.y, ab.position.z),
					Vector3(ab.end.x, ab.position.y, ab.end.z),
					Vector3(ab.position.x, ab.end.y, ab.end.z)]:
				var w: Vector3 = xf * corner
				acc.min = acc.min.min(w)
				acc.max = acc.max.max(w)
		for i in m.get_surface_count():
			var mat := m.surface_get_material(i)
			if mat:
				acc.mats[mat.resource_name] = true
	for c in n.get_children():
		_scan(c, acc)
