extends SceneTree
## 第1关四件 GLB 的体检：节点数、包围盒、材质与贴图。
## 用法: godot --headless --path . --script res://tools/_village_glb_check.gd

const FILES := [
	"res://art/environments/焚村/摇篮.glb",
	"res://art/environments/焚村/焚村废墟建筑群.glb",
	"res://art/environments/焚村/木桶.glb",
	"res://art/environments/焚村/木质栅栏段.glb",
]


func _initialize() -> void:
	for path: String in FILES:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_file(ProjectSettings.globalize_path(path), state)
		if err != OK:
			print("FAIL ", path, " -> ", error_string(err))
			continue
		var root := doc.generate_scene(state)
		var meshes := 0
		var tris := 0
		var box := AABB()
		var first := true
		for n in root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			meshes += 1
			for s in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(s)
				var idx: Variant = arr[Mesh.ARRAY_INDEX]
				tris += (idx.size() / 3) if idx != null else arr[Mesh.ARRAY_VERTEX].size() / 3
			var b := mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		print("%s\n  nodes=%d meshes=%d tris=%d\n  aabb pos=%s size=%s\n  root_scale=%s" % [
			path, root.find_children("*", "Node3D", true, false).size(), meshes, tris,
			box.position, box.size, root.scale])
		# 材质与贴图
		for n in root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(s)
				if mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					var tex := bm.albedo_texture
					print("  mat albedo=%s tex=%s" % [bm.albedo_color, tex.get_size() if tex != null else "none"])
		root.free()
	quit()
