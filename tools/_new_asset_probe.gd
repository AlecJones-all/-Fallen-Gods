extends SceneTree
## 探测新生成的武器与阿舍尔模型：包围盒、三角面、骨骼、动画、材质。
## 用法: godot --headless --path . --script res://tools/_new_asset_probe.gd

const FILES := [
	"res://assets/art/weapons/one_handed_sword-游戏.glb",
	"res://assets/art/weapons/one_handed_axe-游戏.glb",
	"res://assets/art/weapons/连弩-游戏.glb",
	"res://art/characters/阿舍尔/阿舍尔-游戏候选.glb",
]


func _init() -> void:
	for path in FILES:
		print("---- ", path.get_file(), " ----")
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var t0 := Time.get_ticks_msec()
		var err := doc.append_from_file(ProjectSettings.globalize_path(path), state)
		if err != OK:
			print("FAIL err=", err)
			continue
		var scene := doc.generate_scene(state)
		var load_ms := Time.get_ticks_msec() - t0
		var box := _aabb(scene)
		print("  load=%dms size=(%.3f, %.3f, %.3f) min=(%.3f, %.3f, %.3f)"
			% [load_ms, box.size.x, box.size.y, box.size.z, box.position.x, box.position.y, box.position.z])
		print("  root_scale=", _root_scale(scene))

		var tris := 0
		var meshes := scene.find_children("*", "MeshInstance3D", true, false)
		var mats := {}
		for m in meshes:
			var mi := m as MeshInstance3D
			if mi.mesh == null:
				continue
			for s in mi.mesh.get_surface_count():
				var arrays := mi.mesh.surface_get_arrays(s)
				var idx = arrays[Mesh.ARRAY_INDEX]
				if idx != null and idx.size() > 0:
					tris += idx.size() / 3
				else:
					var verts = arrays[Mesh.ARRAY_VERTEX]
					if verts != null:
						tris += verts.size() / 3
				var mat := mi.get_active_material(s)
				if mat != null:
					mats[mat.resource_name if mat.resource_name != "" else str(mat.get_instance_id())] = true
		print("  meshes=%d tris=%d materials=%d %s" % [meshes.size(), tris, mats.size(), mats.keys()])

		var skels := scene.find_children("*", "Skeleton3D", true, false)
		print("  skeletons=%d" % skels.size())
		for sk in skels:
			var s3 := sk as Skeleton3D
			print("    bones=%d names[0..4]=%s" % [s3.get_bone_count(), _bone_names(s3)])
		var aps := scene.find_children("*", "AnimationPlayer", true, false)
		print("  anim_players=%d" % aps.size())
		for ap in aps:
			print("    clips=", (ap as AnimationPlayer).get_animation_list())
		print("  node_tree_top=", _child_names(scene))
		scene.free()
	quit()


func _root_scale(node: Node) -> String:
	var n3 := node as Node3D
	if n3 == null:
		return "?"
	return str(n3.scale)


func _bone_names(s3: Skeleton3D) -> String:
	var out := []
	for i in mini(5, s3.get_bone_count()):
		out.append(s3.get_bone_name(i))
	return str(out)


func _child_names(node: Node) -> String:
	var out := []
	for c in node.get_children():
		out.append("%s(%s)" % [c.name, c.get_class()])
	return str(out)


func _aabb(node: Node) -> AABB:
	var out := AABB()
	var first := true
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh.mesh == null:
			continue
		var local := _chain(node, mesh) * mesh.get_aabb()
		if first:
			out = local
			first = false
		else:
			out = out.merge(local)
	return out


## 未入树时 global_transform 无效，手动沿父链累乘局部变换
func _chain(root: Node, leaf: Node3D) -> Transform3D:
	var xf := Transform3D()
	var n: Node = leaf
	while n != null and n != root:
		var n3 := n as Node3D
		if n3 != null:
			xf = n3.transform * xf
		n = n.get_parent()
	return xf
