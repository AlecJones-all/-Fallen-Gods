extends SceneTree
## 第12关素材转换：把编辑器已导入的 FBX 场景经 GLTFDocument 转存为 GLB，
## 供关卡脚本用 glb_scene.gd 直接读盘（绕开本机不可靠的导入队列）。
##
## 用法:
##   godot --headless --path . --script res://tools/_l12_convert.gd
##
## 输出:
##   art/environments/疤之唱诗班/塞维林投影-底模.glb   （剥离材质，投影用 shader 覆盖）
##   art/environments/疤之唱诗班/剧场厅试摆.glb        （保留材质，试摆评估用）

const OUT_DIR := "res://art/environments/疤之唱诗班/"

const JOBS := [
	{
		"src": "res://assets/anim_src/cosmic-warlock/source/Cosmic Warlock/Cosmic Warlock.fbx",
		"out": OUT_DIR + "塞维林投影-底模.glb",
		"strip": true,
	},
	{
		"src": "res://assets/anim_src/scene-de-spectacle/source/SceneLOW.fbx",
		"out": OUT_DIR + "剧场厅试摆.glb",
		"strip": false,
	},
]


func _init() -> void:
	print("=== L12 CONVERT BEGIN ===")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for job: Dictionary in JOBS:
		_convert(job)
	print("=== L12 CONVERT END ===")
	quit()


func _convert(job: Dictionary) -> void:
	var src: String = job["src"]
	var out: String = job["out"]
	var ps := load(src) as PackedScene
	if ps == null:
		print("[FAIL] 无法加载: %s" % src)
		return
	var inst := ps.instantiate()
	if inst == null:
		print("[FAIL] 实例化失败: %s" % src)
		return
	if bool(job["strip"]):
		_strip_materials(inst)
	var aabb := _merged_aabb(inst)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(inst, state)
	if err != OK:
		print("[FAIL] append_from_scene(%d): %s" % [err, src])
		inst.free()
		return
	err = doc.write_to_filesystem(state, ProjectSettings.globalize_path(out))
	if err != OK:
		print("[FAIL] write_to_filesystem(%d): %s" % [err, out])
		inst.free()
		return
	var f := FileAccess.open(ProjectSettings.globalize_path(out), FileAccess.READ)
	var size_mb := (f.get_length() if f != null else 0) / 1048576.0
	print("[OK] %s -> %s | aabb=(%.2f, %.2f, %.2f) min_y=%.3f | %.1f MB" % [
		src.get_file(), out.get_file(), aabb.size.x, aabb.size.y, aabb.size.z,
		aabb.position.y, size_mb])
	inst.free()


func _strip_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var mesh := mi.mesh
		if mesh != null:
			for i in mesh.get_surface_count():
				mesh.surface_set_material(i, null)
		mi.material_override = null
	for child in node.get_children():
		_strip_materials(child)


func _merged_aabb(node: Node3D) -> AABB:
	var merged := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var world := _relative_transform(mi, node) * mi.get_aabb()
			if first:
				merged = world
				first = false
			else:
				merged = merged.merge(world)
	return merged


func _relative_transform(n: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D()
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
