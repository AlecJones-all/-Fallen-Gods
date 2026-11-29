extends SceneTree
## 第12关 GLB 焦点件测绘：打印每件的原生 AABB（尺寸 / 最低点 / 面数估算）。
## 用法: godot --headless --path . --script res://tools/_l12_glb_probe.gd
##
## 这些 GLB 通过 GLTFDocument 直接读盘，不经过编辑器导入缓存。

const GlbScene := preload("res://scripts/art/glb_scene.gd")

const PIECES := {
	"领唱人": "res://art/characters/领唱人/领唱人.glb",
	"领唱人牵线扣": "res://art/characters/领唱人/领唱人-牵线扣.glb",
	"唱诗班楼阳台": "res://art/environments/白洗礼拜堂/唱诗班楼阳台-游戏.glb",
	"悬挂圣徒铁笼": "res://art/environments/白洗礼拜堂/悬挂圣徒铁笼-游戏.glb",
	"大理石台座": "res://art/environments/白洗礼拜堂/大理石台座.glb",
	"巨神血肉墙": "res://art/environments/根须阶梯/巨神血肉墙.glb",
	"主教祭坛": "res://art/environments/白洗礼拜堂/主教祭坛-游戏.glb",
}


func _init() -> void:
	print("=== L12 GLB PROBE BEGIN ===")
	for key: String in PIECES:
		_probe(key, PIECES[key])
	print("=== L12 GLB PROBE END ===")
	quit()


func _probe(name: String, path: String) -> void:
	var node := GlbScene.load_node(path)
	if node == null:
		print("[FAIL] %s" % name)
		return
	var aabb := _merged_aabb(node)
	if aabb.size == Vector3.ZERO:
		print("[EMPTY] %s" % name)
		return
	print("%-14s size=(%.2f, %.2f, %.2f)  min_y=%.3f  min=(%.2f, %.2f, %.2f)" % [
		name, aabb.size.x, aabb.size.y, aabb.size.z, aabb.position.y,
		aabb.position.x, aabb.position.y, aabb.position.z])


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
			var local := mi.get_aabb()
			var to_global := mi.global_transform if mi.is_inside_tree() else Transform3D()
			# 不在场景树里时手工拼父链变换
			if not mi.is_inside_tree():
				to_global = _relative_transform(mi, node)
			var world := to_global * local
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
