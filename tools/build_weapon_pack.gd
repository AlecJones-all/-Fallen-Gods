extends SceneTree
## 把三把新武器装进 rogue_knight_v2.tscn（只碰武器节点，不碰骨骼与动画）。
##
## 用法: godot --headless --path . --script res://tools/build_weapon_pack.gd
##
## 做法：
##   1. 备份原 tscn 到 dist/_backup/
##   2. 剑：Cube_009 只改 visible=false（蒙皮权重一个字节不动，随时可回退），新增 SwordPivot/Sword
##   3. 连弩：清掉程序化 25 件，保留 Muzzle，新增 Model（运行时读 GLB）
##   4. 斧：清掉程序化 15 件，新增 Model
## 参数（缩放/位移/旋转）集中在下面 PACK 表里，改数重跑即可。

const SCENE := "res://scenes/player/rogue_knight_v2.tscn"
const BACKUP_DIR := "res://dist/_backup"
const PROP_SCRIPT := "res://scripts/player/weapon_prop.gd"

const SWORD_GLB := "res://assets/art/weapons/one_handed_sword-游戏.glb"
const XBOW_GLB := "res://assets/art/weapons/连弩-游戏.glb"
const AXE_GLB := "res://assets/art/weapons/one_handed_axe-游戏.glb"

## name -> [glb, 缩放, 握点(模型空间), 旋转(度)]
## 旋转由 tools/calibrate_weapons.gd 解出（"局部 +Y 朝上、+Z 朝角色前方"）；
## 握点是"手心应该落在模型的哪个点"，装配时换算成 position = -R · (grip · scale)。
## 烬纹自发光强度（0 = 关）。只开在剑上：旧剑的绿色辉光曾是暗场里的视觉锚点
const EMBER := {
	"Sword": 0.20,
	"Crossbow": 0.0,
	"Axe": 0.0,
}

const PACK := {
	"Sword": [SWORD_GLB, 1.00, Vector3(0, 0.09, 0), Vector3(-21.46, -73.47, -105.93)],
	"Crossbow": [XBOW_GLB, 0.4886, Vector3(0, -0.01, -0.05), Vector3(0.04, -0.03, 168.62)],
	"Axe": [AXE_GLB, 1.28, Vector3(0, 0.14, 0), Vector3(-15.35, -112.29, -9.73)],
}


func _init() -> void:
	var packed: PackedScene = load(SCENE)
	var root := packed.instantiate()
	get_root().add_child(root)

	var attach := root.find_child("WeaponAttachment", true, false) as Node3D
	if attach == null:
		push_error("WeaponAttachment not found")
		quit()
		return

	_backup()

	# 1) 剑：隐藏蒙皮剑，另挂一把
	var cube := root.find_child("Cube_009", true, false) as MeshInstance3D
	if cube != null:
		cube.visible = false
	var sword_pivot := attach.get_node_or_null("SwordPivot") as Node3D
	if sword_pivot == null:
		sword_pivot = Node3D.new()
		sword_pivot.name = "SwordPivot"
		attach.add_child(sword_pivot)
		sword_pivot.owner = root
	_fill(sword_pivot, "Sword", root)

	# 2) 连弩：清件留 Muzzle
	var xbow := root.find_child("Crossbow", true, false) as Node3D
	if xbow != null:
		var muzzle := xbow.get_node_or_null("Muzzle") as Node3D
		for c in xbow.get_children():
			if c != muzzle:
				xbow.remove_child(c)
				c.free()
		xbow.position = Vector3.ZERO
		xbow.visible = false
		_fill(xbow, "Model", root)
		if muzzle == null:
			muzzle = Marker3D.new()
			muzzle.name = "Muzzle"
			xbow.add_child(muzzle)
			muzzle.owner = root
		# 弩口标到新模型的实际出膛点（模型空间 z 最大端、膛线高度）
		var xb_spec: Array = PACK["Crossbow"]
		var prop := xbow.get_node_or_null("Model") as Node3D
		var muzzle_local := Vector3(0, 0.137, 0.594) * float(xb_spec[1])
		if prop != null:
			muzzle.position = prop.position + prop.basis * muzzle_local
		else:
			muzzle.position = muzzle_local

	# 3) 斧
	var axe := root.find_child("Axe", true, false) as Node3D
	if axe != null:
		for c in axe.get_children():
			axe.remove_child(c)
			c.free()
		axe.position = Vector3.ZERO
		axe.scale = Vector3.ONE
		axe.visible = false
		_fill(axe, "Model", root)

	var out := PackedScene.new()
	var err := out.pack(root)
	if err != OK:
		push_error("pack failed %d" % err)
		quit()
		return
	err = ResourceSaver.save(out, SCENE)
	print("SAVED %s err=%d" % [SCENE, err])
	_print_state(root)
	quit()


func _fill(parent: Node3D, node_name: String, owner_root: Node) -> void:
	var key := "Crossbow" if parent.name == "Crossbow" else ("Axe" if parent.name == "Axe" else "Sword")
	var spec: Array = PACK[key]
	var existing := parent.get_node_or_null(node_name) as Node3D
	if existing != null:
		parent.remove_child(existing)
		existing.free()
	var prop := Node3D.new()
	prop.name = node_name
	prop.set_script(load(PROP_SCRIPT))
	prop.set("glb_path", String(spec[0]))
	prop.set("model_scale", float(spec[1]))
	prop.set("ember_energy", float(EMBER.get(key, 0.0)))
	prop.rotation_degrees = spec[3]
	# 手心落在握点上：把握点从模型空间转到挂点空间再反向平移
	prop.position = -(prop.basis * (Vector3(spec[2]) * float(spec[1])))
	parent.add_child(prop)
	prop.owner = owner_root


func _backup() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BACKUP_DIR))
	var t := Time.get_time_dict_from_system()
	var stamp := "%02d%02d%02d" % [t.hour, t.minute, t.second]
	var dst := "%s/rogue_knight_v2.%s.tscn" % [BACKUP_DIR, stamp]
	var err := DirAccess.copy_absolute(ProjectSettings.globalize_path(SCENE), ProjectSettings.globalize_path(dst))
	print("BACKUP %s err=%d" % [dst, err])


func _print_state(root: Node) -> void:
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null:
		print("clips=", ap.get_animation_list().size(), " ", ap.get_animation_list())
	for nm in ["SwordPivot/Sword", "Crossbow/Model", "Axe/Model", "Crossbow/Muzzle"]:
		var n := root.find_child(nm.get_file(), true, false)
		print("node %-18s %s" % [nm, "OK" if n != null else "MISSING"])
	var cube := root.find_child("Cube_009", true, false) as MeshInstance3D
	print("Cube_009 visible=", cube.visible if cube != null else "?")
