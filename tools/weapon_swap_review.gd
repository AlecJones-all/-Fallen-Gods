extends SceneTree
## 武器换代第 0 步：新 GLB 的 1:1 对比出图（只读，不改任何场景）
## 用法: godot --path . --resolution 1400x800 --script res://tools/weapon_swap_review.gd
## 产物: art/previews/weapon_swap/*.png

const CHARACTER := "res://scenes/player/rogue_knight_v2.tscn"
const OUT_DIR := "res://art/previews/weapon_swap"
const FONT := "res://assets/fonts/NotoSansSC-Regular.ttf"

const SWORD := "res://assets/art/weapons/one_handed_sword.glb"
const AXE := "res://assets/art/weapons/one_handed_axe.glb"
const XBOW := "res://assets/art/weapons/连弩.glb"
const XBOW_LP := "res://assets/art/weapons/连弩-游戏.glb"
const ASHER := "res://art/characters/阿舍尔/阿舍尔-游戏候选.glb"

## 新弩目标总长（m）。决策：0.50—0.55，现取 0.52
const XBOW_TARGET := 0.52
## 三件武器都按"原点落在手心高度"摆放，才能读 1:1 手感
const HAND_Y := 0.90

var _cam: Camera3D
var _label: Label3D
var _stage: Node3D

var _sword: Node3D
var _axe: Node3D
var _xbow: Node3D
var _asher: Node3D
var _knight: Node3D
var _markers: Array[Node3D] = []
var _xbow_variants: Array[Node3D] = []
var _xbow_lp: Node3D
var _i2 := 0

var _frame := 0
var _i := 0
var _pending := false
var _shots: Array = []
var _saved: Array[String] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	_stage = Node3D.new()
	get_root().add_child(_stage)

	_knight = (load(CHARACTER) as PackedScene).instantiate() as Node3D
	_stage.add_child(_knight)
	var ap := _knight.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null and ap.has_animation("idle"):
		ap.play("idle")
		ap.seek(0.6, true)
		ap.pause()
	# 旧的三把武器全藏起来（剑是蒙皮件 Cube_009，也要藏）
	for n: Node in _knight.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.name == "Cube_009":
			mi.visible = false
			continue
		var p: Node = mi.get_parent()
		while p != null:
			if p.name in ["Crossbow", "Axe"]:
				break
			p = p.get_parent()
		if p != null and p.name in ["Crossbow", "Axe"]:
			mi.visible = false

	_sword = _load_glb(SWORD)
	_axe = _load_glb(AXE)
	_xbow = _load_glb(XBOW)
	_asher = _load_glb(ASHER)

	var xb := _aabb(_xbow)
	_xbow.scale = Vector3.ONE * (XBOW_TARGET / xb.size.z)

	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.near = 0.02
	_cam.far = 200.0
	_cam.current = true
	get_root().add_child(_cam)

	_label = Label3D.new()
	_label.font = load(FONT)
	_label.font_size = 40
	_label.pixel_size = 0.0016
	_label.modulate = Color(0.96, 0.93, 0.86)
	_label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_label.no_depth_test = true
	_label.render_priority = 10
	_cam.add_child(_label)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.105, 0.10, 0.093)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.70, 0.73, 0.79)
	env.ambient_light_energy = 1.0
	we.environment = env
	get_root().add_child(we)

	for l in [
		[Vector3(-30, -35, 0), 2.6, Color(1, 1, 1)],
		[Vector3(-10, 140, 0), 1.2, Color(1, 1, 1)],
		[Vector3(-160, 200, 0), 1.4, Color(0.92, 0.95, 1.0)],
	]:
		var dl := DirectionalLight3D.new()
		dl.rotation_degrees = l[0]
		dl.light_energy = l[1]
		dl.light_color = l[2]
		get_root().add_child(dl)


func _process(_d: float) -> bool:
	_frame += 1
	if _frame == 4:
		_place()
	if _frame == 7:
		_shots = _build_shots()
	if _frame >= 10 and _i < _shots.size():
		if not _pending:
			_apply(_shots[_i])
			_pending = true
			return false
		_save(_shots[_i])
		_pending = false
		_i += 1
		return false
	if _shots.size() > 0 and _saved.size() == _shots.size():
		print("done ", _saved.size(), " shots")
		return true
	return false


## 摆位：人台在原点，阿舍尔在左，三件武器按"原点=手心高度"排开
func _place() -> void:
	_knight.position = Vector3(0, 0, 0)

	for spec in [[_sword, 0.80], [_axe, 1.25], [_xbow, 1.80]]:
		var n: Node3D = spec[0]
		_stage.add_child(n)
		n.position = Vector3(float(spec[1]), HAND_Y, 0)
		_add_origin_marker(n.position)

	_stage.add_child(_asher)
	_asher.position = Vector3(-1.10, 0.0, 0)

	# 减面版对照（同尺寸并排：上=原 199 万面，下=减面 1.4 万面）
	_xbow_lp = _load_glb(XBOW_LP)
	var lp_len := _aabb(_xbow_lp).size.z
	_xbow_lp.scale = Vector3.ONE * (0.58 / lp_len)
	_xbow_lp.position = Vector3(1.70, HAND_Y + 0.18, -0.10)
	_stage.add_child(_xbow_lp)

	# 弩的缩放候选：同一模型三份，仅缩放不同
	var base_len := _aabb(_xbow).size.z
	_i2 = 0
	for target in [0.50, 0.58, 0.66]:
		var c := _xbow.duplicate() as Node3D
		c.scale = Vector3.ONE * (float(target) / base_len)
		c.position = Vector3(0.95, HAND_Y + 0.10, -0.60 + 0.62 * _i2)
		_stage.add_child(c)
		_xbow_variants.append(c)
		_i2 += 1


func _add_origin_marker(at: Vector3) -> void:
	var dot := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.012
	sm.height = 0.024
	dot.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 0.2, 0.2)
	dot.material_override = mat
	dot.position = at
	_stage.add_child(dot)
	_markers.append(dot)
	for ax in [Vector3(0.08, 0, 0), Vector3(0, 0.08, 0), Vector3(0, 0, 0.08)]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.008, 0.008, 0.008) + ax.abs() * 0.6
		bar.mesh = bm
		var m2 := StandardMaterial3D.new()
		m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m2.albedo_color = Color(0.2, 1, 0.35) if ax.y > 0 else (Color(0.3, 0.6, 1) if ax.z > 0 else Color(1, 0.85, 0.2))
		bar.material_override = m2
		bar.position = at + ax * 0.5
		_stage.add_child(bar)
		_markers.append(bar)


func _build_shots() -> Array:
	var shots := []
	var all := [_knight, _sword, _axe, _xbow, _asher]

	shots.append({"name": "a_row_front", "show": all, "mark": true, "yaw": 0.0, "pitch": -5.0, "size": 2.30,
		"cap": "1:1 排排站 · 左 新版阿舍尔 1.90m ｜ 中 现用 Rogue Knight 1.86m ｜ 右 新剑/新斧/新弩(%.2fm)" % XBOW_TARGET})
	shots.append({"name": "a_row_side", "show": all, "mark": true, "yaw": 90.0, "pitch": -5.0, "size": 2.30,
		"cap": "同一排侧面 · 读厚度与刃向"})

	for spec in [["b_sword", _sword, 1.10], ["b_axe", _axe, 0.95], ["c_xbow", _xbow, 0.80]]:
		var n: Node3D = spec[1]
		shots.append({"name": String(spec[0]) + "_front", "show": [n], "mark": true, "target": _world_center(n),
			"yaw": 0.0, "pitch": -3.0, "size": float(spec[2]), "cap": "%s 正前 · 红点=模型原点(手心位置)" % n.name})
		shots.append({"name": String(spec[0]) + "_side", "show": [n], "mark": true, "target": _world_center(n),
			"yaw": 90.0, "pitch": -3.0, "size": float(spec[2]), "cap": "%s 正侧 · 红点=模型原点" % n.name})

	shots.append({"name": "c_xbow_top", "show": [_xbow], "mark": true, "target": _world_center(_xbow),
		"yaw": 0.0, "pitch": -85.0, "size": 0.80, "cap": "新弩俯视 · 蓝轴=+Z（项目约定弩口朝 -Z）"})

	shots.append({"name": "d_asher_vs_knight", "show": [_asher, _knight], "mark": false,
		"target": Vector3(-0.55, 0.95, 0), "yaw": 0.0, "pitch": -3.0, "size": 2.15,
		"cap": "左 新版阿舍尔 1.90m ｜ 右 现用 Rogue Knight 1.86m"})
	shots.append({"name": "d_asher_side", "show": [_asher, _knight], "mark": false,
		"target": Vector3(-0.55, 0.95, 0), "yaw": 90.0, "pitch": -3.0, "size": 2.15,
		"cap": "同上侧面 · 读朝向与体量"})

	# 弩的三种缩放（0.50 / 0.58 / 0.66 m）并排，配人台定尺寸
	shots.append({"name": "f_xbow_decim", "show": [_xbow_lp, _xbow], "mark": false,
		"target": Vector3(1.70, 0.99, -0.10), "yaw": 86.0, "pitch": -10.0, "size": 0.95,
		"cap": "上 原模 199 万面 ｜ 下 减面 1.4 万面（同 0.58m）"})
	shots.append({"name": "g_xbow_decim_close", "show": [_xbow_lp], "mark": false,
		"target": _world_center(_xbow_lp), "yaw": 60.0, "pitch": -22.0, "size": 0.62,
		"cap": "减面版近景 · 看有没有骨架化/破面"})
	shots.append({"name": "e_xbow_scale", "show": [_knight] + _xbow_variants, "mark": false,
		"target": Vector3(0.95, 0.95, 0.02), "yaw": 88.0, "pitch": -14.0, "size": 2.00,
		"cap": "新弩三档（上→下）：0.50m / 0.58m / 0.66m · 决策待定"})
	return shots


func _apply(s: Dictionary) -> void:
	for n in [_knight, _sword, _axe, _xbow, _asher, _xbow_lp]:
		(n as Node3D).visible = (s["show"] as Array).has(n)
	for n in _xbow_variants:
		n.visible = (s["show"] as Array).has(n)
	for m in _markers:
		m.visible = bool(s["mark"])

	var target: Vector3 = s["target"] if s.has("target") else _combined_center(s["show"])
	var yaw := deg_to_rad(float(s["yaw"]))
	var pitch := deg_to_rad(float(s["pitch"]))
	var b := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	_cam.global_transform = Transform3D(b, target + b * Vector3(0, 0, 3.0))
	_cam.size = float(s["size"])
	_label.text = String(s["cap"])
	_label.pixel_size = float(s["size"]) * 0.00092
	_label.position = Vector3(-float(s["size"]) * 0.86, float(s["size"]) * 0.48, -0.5)


func _save(s: Dictionary) -> void:
	var path := "%s/%s.png" % [OUT_DIR, s["name"]]
	get_root().get_texture().get_image().save_png(path)
	_saved.append(path)
	print("saved ", path)


func _load_glb(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(path), st)
	if err != OK:
		push_error("load fail " + path)
		return Node3D.new()
	var scene := doc.generate_scene(st) as Node3D
	scene.name = path.get_file().get_basename()
	return scene


## 世界空间包围盒（含摆位）
func _world_box(n: Node3D) -> AABB:
	return _box(n, true)


## 局部包围盒（不含摆位，用于缩放换算）
func _aabb(n: Node3D) -> AABB:
	return _box(n, false)


func _box(n: Node3D, include_root: bool) -> AABB:
	var box := AABB()
	var first := true
	for m: Node in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var b: AABB = _chain(n, mi, include_root) * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _world_center(n: Node3D) -> Vector3:
	return n.transform * _aabb(n).get_center()


func _combined_center(nodes: Array) -> Vector3:
	var box := AABB()
	var first := true
	for n in nodes:
		var b := _world_box(n as Node3D)
		box = b if first else box.merge(b)
		first = false
	return box.get_center()


## 未入树时 global_transform 无效，手动沿父链累乘
func _chain(root: Node, leaf: Node3D, include_root: bool) -> Transform3D:
	var xf := Transform3D()
	var n: Node = leaf
	while n != null:
		var n3 := n as Node3D
		if n3 != null:
			xf = n3.transform * xf
		if n == root:
			break
		n = n.get_parent()
	if not include_root:
		var r3 := root as Node3D
		if r3 != null:
			xf = r3.transform.affine_inverse() * xf
	return xf
