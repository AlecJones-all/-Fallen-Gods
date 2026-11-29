extends SceneTree

const MODELS := [
	"res://art/environments/白洗礼拜堂/沉没大教堂中殿-v2.glb",
	"res://art/environments/白洗礼拜堂/唱诗班楼阳台-游戏.glb",
	"res://art/environments/白洗礼拜堂/悬挂圣徒铁笼-游戏.glb",
	"res://art/environments/白洗礼拜堂/主教祭坛-游戏.glb",
	"res://art/environments/白洗礼拜堂/记忆焚烧台-游戏.glb",
	"res://art/environments/白洗礼拜堂/双心跳祭龛-游戏.glb",
	"res://art/environments/白洗礼拜堂/大理石台座.glb",
	"res://art/characters/克莱门斯/克莱门斯.glb",
]

func _initialize() -> void:
	for src in MODELS:
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(ProjectSettings.globalize_path(src), st) != OK:
			print("FAIL ", src)
			continue
		var n := doc.generate_scene(st) as Node3D
		get_root().add_child(n)
		var box := _aabb(n)
		var tris := 0
		for c in n.find_children("*", "MeshInstance3D", true, false):
			var m := (c as MeshInstance3D).mesh
			if m != null:
				for s in m.get_surface_count():
					tris += m.surface_get_array_len(s) / 3
		print("PROBE %-30s X=%.2f Y=%.2f Z=%.2f min=(%.2f,%.2f,%.2f) tris=%d" % [
			src.get_file().get_basename(), box.size.x, box.size.y, box.size.z,
			box.position.x, box.position.y, box.position.z, tris])
		n.queue_free()
	quit()

func _aabb(node: Node) -> AABB:
	var out := AABB()
	var first := true
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh.mesh == null:
			continue
		mesh.force_update_transform()
		var local := mesh.global_transform * mesh.get_aabb()
		out = local if first else out.merge(local)
		first = false
	return out
