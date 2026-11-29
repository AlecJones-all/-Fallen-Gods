extends SceneTree
# 第7关「髓林」资产转换：FBX 源件 → 自包含 GLB → art/environments/髓林/
# 用法: godot --headless --path . --script res://tools/_l7_convert.gd
# 树件来自北境植被包（无贴图，骨白质感由关卡脚本调材质）；
# 骨岩与污染草带贴图随 GLB 内嵌；食梦狼保留骨骼与动画栈。

const OUT_DIR := "D:/github/qoder高校创造力大赛/art/environments/髓林"

const PACK_B := "res://assets/anim_src/FBX-20261126T044716Z-1-001/FBX/"
const PACK_A := "res://assets/anim_src/FBX-20261126T044552Z-1-001/FBX/"

const JOBS := [
	{"src": PACK_B + "Tree_1.fbx", "out": "髓骨树-01-游戏.glb"},
	{"src": PACK_B + "Tree_2.fbx", "out": "髓骨树-02-游戏.glb"},
	{"src": PACK_B + "Tree_3.fbx", "out": "髓骨树-03-游戏.glb"},
	{"src": PACK_B + "Tree_4.fbx", "out": "髓骨树-04-游戏.glb"},
	{"src": PACK_B + "Tree_5.fbx", "out": "髓骨树-05-游戏.glb"},
	{"src": PACK_B + "Tree_6.fbx", "out": "髓骨树-06-游戏.glb"},
	{"src": PACK_B + "Tree_8.fbx", "out": "髓骨树-07-游戏.glb"},
	{"src": PACK_B + "Tree_10.fbx", "out": "髓骨树-08-游戏.glb"},
	{"src": PACK_B + "DeadTree_1.fbx", "out": "枯树-01-游戏.glb"},
	{"src": PACK_B + "DeadTree_2.fbx", "out": "枯树-02-游戏.glb"},
	{"src": PACK_B + "DeadTree_4.fbx", "out": "枯树-03-游戏.glb"},
	{"src": PACK_B + "DeadTree_6.fbx", "out": "枯树-04-游戏.glb"},
	{"src": PACK_B + "Birch_1.fbx", "out": "白桦-01-游戏.glb"},
	{"src": PACK_B + "Birch_4.fbx", "out": "白桦-02-游戏.glb"},
	{"src": PACK_B + "DeadBirch_1.fbx", "out": "枯桦-01-游戏.glb"},
	{"src": PACK_B + "DeadBirch_3.fbx", "out": "枯桦-02-游戏.glb"},
	{"src": PACK_A + "Bush_1x1.fbx", "out": "灌木-散叶-游戏.glb"},
	{"src": PACK_A + "Bush_2x2.fbx", "out": "灌木-阔叶-游戏.glb"},
	{"src": PACK_A + "Bush_Round.fbx", "out": "灌木-圆冠-游戏.glb"},
	{"src": PACK_A + "Grass.fbx", "out": "草丛-游戏.glb"},
	{"src": "res://assets/anim_src/realtime-grass/source/FInal.fbx", "out": "草簇-污染-游戏.glb",
		"texdir": "res://assets/anim_src/realtime-grass/textures/", "suffix": "", "maxsize": 1024,
		"texmap": {"Plate1": "Plate1", "Plate2": "Plate2", "Plate3": "Plate3", "Material": "TopSeamless"}},
	{"src": "res://assets/anim_src/bone-rock-collection-1/source/BoneRockCollection1-sketchfab.fbx", "out": "骨岩-群-游戏.glb",
		"texdir": "res://assets/anim_src/bone-rock-collection-1/textures/", "suffix": "_BaseColor", "maxsize": 1024,
		"texmap": {"FlatRocks1To3": "FlatRocks1To3", "Pillars1and2": "SinglePillars1and2",
			"SmallRocks1To6": "SmallRocks1To6", "BigArchTop": "BigArchTop", "BigArchBottom": "BigArchBottom_uv"}},
	{"src": "res://assets/anim_src/warcraft-dire-wolf/source/WolfFinal.fbx", "out": "食梦狼.glb",
		"yaw_deg": 180.0},
]


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var doc := GLTFDocument.new()
	for job in JOBS:
		_convert(doc, job, OUT_DIR + "/" + job["out"])
	quit()


func _convert(doc: GLTFDocument, job: Dictionary, out_path: String) -> void:
	var src: String = job["src"]
	var packed := load(src) as PackedScene
	if packed == null:
		print("[FAIL] load ", src)
		return
	var node := packed.instantiate()
	if job.has("yaw_deg"):
		# 烘焙朝向：glTF 惯例资产面朝 +Z，游戏侧 look_at 以 −Z 为前向，转半圈。
		node.rotation_degrees = Vector3(0.0, float(job["yaw_deg"]), 0.0)
	if job.has("texdir"):
		_link_textures(node, job["texdir"], job["suffix"], job["texmap"], int(job.get("maxsize", 1024)))
	var state := GLTFState.new()
	var err := doc.append_from_scene(node, state)
	if err != OK:
		print("[FAIL] append ", src, " -> ", error_string(err))
		node.free()
		return
	var buf := doc.generate_buffer(state)
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		print("[FAIL] write ", out_path)
		node.free()
		return
	f.store_buffer(buf)
	f.close()
	_report(node, out_path, buf.size())
	node.free()


## FBX 导入后贴图路径丢了，按材质名手动挂回 BaseColor（压到 maxsize 控制 GLB 体积）。
func _link_textures(root: Node, texdir: String, suffix: String, texmap: Dictionary, maxsize: int) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		var mesh := mi.get_mesh()
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var m := mi.get_active_material(i)
			if not (m is BaseMaterial3D):
				continue
			var bm := m as BaseMaterial3D
			if not texmap.has(bm.resource_name):
				continue
			var base: String = texmap[bm.resource_name]
			var p := texdir + base + suffix + ".png"
			if not ResourceLoader.exists(p):
				print("[WARN] no texture ", p)
				continue
			bm.albedo_texture = _resized_tex(p, maxsize)
			bm.roughness = 0.85
			bm.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX


func _resized_tex(path: String, maxsize: int) -> ImageTexture:
	var tex := load(path) as Texture2D
	var img := tex.get_image()
	img.decompress()
	if img.get_width() > maxsize or img.get_height() > maxsize:
		var aspect := float(img.get_width()) / float(img.get_height())
		var w := maxsize
		var h := maxsize
		if aspect > 1.0:
			h = int(maxsize / aspect)
		else:
			w = int(maxsize * aspect)
		img.resize(w, h, Image.INTERPOLATE_LANCZOS)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _report(node: Node, out_path: String, bytes: int) -> void:
	var tris := 0
	var aabb := AABB()
	var first := true
	var mats := {}
	var anims: Array[String] = []
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is MeshInstance3D:
			var mesh := (n as MeshInstance3D).get_mesh()
			if mesh == null:
				continue
			tris += mesh.get_faces().size() / 3
			var xf: Transform3D = _global_xf(node, n)
			var box := xf * mesh.get_aabb()
			aabb = box if first else aabb.merge(box)
			first = false
			for i in mesh.get_surface_count():
				var m := mesh.surface_get_material(i)
				if m is BaseMaterial3D:
					var bm := m as BaseMaterial3D
					var key := bm.resource_name if bm.resource_name != "" else "mat%d" % i
					mats[key] = ("tex" if bm.albedo_texture != null else bm.albedo_color.to_html(false))
		elif n is AnimationPlayer:
			var ap := n as AnimationPlayer
			for lib_name in ap.get_animation_library_list():
				var lib := ap.get_animation_library(lib_name)
				for anim_name in lib.get_animation_list():
					anims.append(anim_name)
	var s := "%s tris=%d size=%.2fx%.2fx%.2f bytes=%d" % [out_path.get_file(), tris,
		aabb.size.x, aabb.size.y, aabb.size.z, bytes]
	var ml: Array[String] = []
	for k in mats:
		ml.append("%s=%s" % [k, mats[k]])
	if not anims.is_empty():
		ml.append("anims[%d]=%s" % [anims.size(), ",".join(anims)])
	print("[OK] ", s, " mats={", ", ".join(ml), "}")


func _global_xf(root: Node, n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var chain: Array[Node] = []
	var cur: Node = n
	while cur != root and cur is Node3D:
		chain.append(cur)
		cur = cur.get_parent()
	chain.reverse()
	for c in chain:
		xf = (xf * (c as Node3D).transform)
	return xf
