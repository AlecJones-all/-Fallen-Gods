extends Node3D
## 第 9 关：线之法庭 —— 场景渲染版
##
## Z 轴自上而下：A 候审门厅(+38…+26) → B 档案廊(+26…+8) →
## C 审判大厅(+8…−16) → D 高席法台(−16…−28, 台面 y 1.35) → E 判卷后堂(−28…−36)。
## 正交机位在 (+X, +Z)，近侧一律压矮（3.5—4.2 m），高体量只出现在远侧（−X）和远端。
## 总长 74 m、最宽 30 m、可走约 2,000 ㎡。
##
## 视觉签名是「线」：金色债务线，不是血线。穹顶织机架吊下 12 根悬线，
## 两条主契线落到原告/被告印记，一条名契线一直拉到法台的盖章台；
## 地面 shader 里嵌着被擦了一半的金墨刻线。全关一个 12 s 呼吸周期。
##
## 两条约定（对齐 root_stair / scar_choir）：
## 1. 0.3 m 以上的坎不靠踏步碰撞：法台前沿配一条不可见斜坡（正 pitch）。
## 2. 吊线、线架、刻线全部 MultiMesh 静态；"活"由流光 shader 与脉动灯承担。
##
## 剧情：反转 A 舞台。烬裔查灯芯契约副本（档案廊），蓟相在高席后出示
## 卖身契——担保人一栏空着。免债/讨债的完整分支战斗另起任务。

@export var graybox := false
## GLB 焦点件开关：关掉只留程序化结构，用于低配/回归对比。
@export var hero_props := true
## 走查/截图时可以关掉波次，否则触发区会在机位旁边刷怪。
@export var combat_enabled := true

const STONE := preload("res://assets/materials/stone_crack_albedo.png")
const STONE_NORMAL := preload("res://assets/materials/stone_crack_normal.png")
const PLASTER := preload("res://assets/materials/plaster_albedo.png")
const PLASTER_NORMAL := preload("res://assets/materials/plaster_normal.png")
const BONE := preload("res://assets/materials/bone_albedo.png")
const WOOD := preload("res://assets/materials/wood_dry_albedo.png")
const CLOTH := preload("res://assets/materials/cloth_rot_albedo.png")
const IRON := preload("res://assets/materials/iron_rust_albedo.png")
## 用 preload 而不是 class_name：本机编辑器导入队列不工作，全局类缓存不会更新。
const Runner := preload("res://scripts/levels/encounter_runner.gd")

# —— 渲染：着色器 ——
const FLOOR_SHADER := preload("res://assets/materials/thread_court_floor.gdshader")
const WALL_SHADER := preload("res://assets/materials/thread_court_wall.gdshader")
const LINE_SHADER := preload("res://assets/materials/thread_court_line.gdshader")
const FAR_SHADER := preload("res://assets/materials/thread_court_far.gdshader")
const GlbScene := preload("res://scripts/art/glb_scene.gd")

## 小怪模型：全库唯一带骨骼+动画的法庭系角色（24 骨 + 1 动画栈）。
const MODEL_MOB := "res://art/characters/静默法官/静默法官.glb"
const MODEL_BOSS := "res://art/characters/蓟相/蓟相.glb"
const MODEL_DIR := "res://art/environments/空席/"
const MODEL_REGISTER := "res://art/characters/静默法官/静默法官-名册.glb"
const MODEL_SCROLL := MODEL_DIR + "契约卷轴-游戏.glb"
const MODEL_BANNER := MODEL_DIR + "纱幔旗-游戏.glb"
const MODEL_FRAME := MODEL_DIR + "龛门框-游戏.glb"
const MODEL_ARCH := MODEL_DIR + "龛门拱-游戏.glb"
const MODEL_DOOR := MODEL_DIR + "龛门木门-游戏.glb"
const MODEL_CANDLE := MODEL_DIR + "蜡烛-游戏.glb"
const MODEL_ISLES := MODEL_DIR + "空席岛链-远景.glb"

## 内容规格对齐第 4 关：动态火焰复用礼拜堂的余烬 shader（火焰不分派系），
## 剧情交互复用通用 interactable（按 E 读档）。
const EMBERS := preload("res://assets/materials/chapel_embers.gdshader")
const Interactable := preload("res://scripts/levels/interactable.gd")

# —— 分区尺寸 ——
const HALF_A := 11.0
const HALF_B := 13.0
const HALF_C := 15.0
const HALF_E := 8.0
const Z_A_FRONT := 38.0
const Z_A_BACK := 26.0
const Z_B_BACK := 8.0
## 法台前沿（C 的平地到这里）
const Z_DAIS := -16.0
const Z_D_BACK := -28.0
const Z_E_BACK := -36.0
const Y_DAIS := 1.35
const ORTHO := 20.0

# —— 织机线架（C 区穹顶）——
const RIG_Y := 10.0
const RIG_Z := -4.0
const RIG_RX := 9.0
const RIG_RZ := 5.0
## 吊点（天花板梁下沿）
const CEIL_Y := 12.2

# —— 法台陈设 ——
const DESK_Z := -24.5
const BOSS_Z := -26.6
const SEAL_X := 2.8
const SEAL_Z := -25.2
const EXIT_X := 5.0

var palette := {}
var shapes := {}
var batches := {}
var _clock := 0.0
var _runner: Node
var _gate_node: Area3D
var _unlocked := false
var _exit_bar: Node3D
var _exit_barrier: StaticBody3D
var _floor_mat: ShaderMaterial
var _line_mat: ShaderMaterial
var _gold_mat: StandardMaterial3D


func _ready() -> void:
	var rig := get_node_or_null("CameraRig")
	if rig != null:
		rig.set("ortho_override", ORTHO)
		rig.rotation_degrees = Vector3(-40, 18, 0)

	var round_mesh := CylinderMesh.new()
	round_mesh.radial_segments = 16
	round_mesh.rings = 1
	round_mesh.height = 1.0
	var jewel := SphereMesh.new()
	jewel.radial_segments = 12
	jewel.rings = 6
	jewel.height = 2.0
	jewel.radius = 1.0
	shapes = {"box": BoxMesh.new(), "round": round_mesh, "jewel": jewel}

	_materials()

	_vestibule()
	_archive()
	_court()
	_dais_zone()
	_chapter()
	_background()
	_hero_props()
	_lore_stations()
	_lights()
	_exit_gate()
	if combat_enabled:
		_combat()
	_flush_batches()


func _process(delta: float) -> void:
	_clock += delta
	# 12 s 呼吸周期：金刻线、债务线流光、脉动灯同步。这是全关唯一的"节拍器"。
	var pulse := 0.5 + 0.5 * sin(_clock * TAU / 12.0)
	if _floor_mat != null:
		_floor_mat.set_shader_parameter("etch_glow", 0.10 + pulse * 0.20)
	if _line_mat != null:
		_line_mat.set_shader_parameter("flow", 0.28 + pulse * 0.42)
	if _gold_mat != null:
		# 出口解锁后金边整体提亮一档（判决已下，法庭的灯全开）
		_gold_mat.emission_energy_multiplier = (0.45 + pulse * 0.45) * (1.8 if _unlocked else 1.0)
	for node in get_children():
		if node is OmniLight3D and node.name.begins_with("Pulse"):
			(node as OmniLight3D).light_energy = 0.40 + pulse * 0.90
		elif node is OmniLight3D and node.name.begins_with("Flicker"):
			# 焚契火钵：火焰频率与余烬 shader 的相位不同步，闪起来才"活"
			(node as OmniLight3D).light_energy = 2.4 + 0.9 * abs(sin(_clock * 6.3) * sin(_clock * 2.7))


## 材质三类：① 世界坐标着色器（地面/墙/债务线/远景），② 三平面贴图，
## ③ 纯色自发光（金边/印泥/烛焰）。
func _materials() -> void:
	_floor_mat = ShaderMaterial.new()
	_floor_mat.shader = FLOOR_SHADER
	_floor_mat.set_shader_parameter("stone_tex", STONE)
	_floor_mat.set_shader_parameter("stone_normal", STONE_NORMAL)
	palette["floor"] = _floor_mat

	var wall := ShaderMaterial.new()
	wall.shader = WALL_SHADER
	wall.set_shader_parameter("wall_tex", PLASTER)
	wall.set_shader_parameter("wall_normal", PLASTER_NORMAL)
	palette["wall"] = wall

	_line_mat = ShaderMaterial.new()
	_line_mat.shader = LINE_SHADER
	palette["thread"] = _line_mat

	var far := ShaderMaterial.new()
	far.shader = FAR_SHADER
	palette["far"] = far

	_standard("bone", "#d9d4c4", STONE, STONE_NORMAL, 0.62)
	_standard("bone_dark", "#948c7a", STONE, null, 0.72)
	_standard("plinth", "#aca392", STONE, STONE_NORMAL, 0.55)
	_standard("oak", "#77654a", WOOD, null, 0.9)
	_standard("oak_seat", "#86714f", WOOD, null, 0.88)
	_standard("beam", "#a8916e", null, null, 0.85)
	_standard("rig", "#a8b0a4", null, null, 0.5).metallic = 0.15
	_standard("cloth", "#a9b39a", CLOTH, null, 0.95)
	_standard("moss", "#48584a", CLOTH, null, 0.92)
	_standard("bone_lit", "#ddd6c6", BONE, null, 0.6)
	_standard("joint", "#2a2a24", null, null, 0.85)
	_standard("iron", "#8e8a80", IRON, null, 0.55).metallic = 0.4
	_standard("shadow", "#171a17", null, null, 1.0)
	_standard("far_wall", "#37402f", STONE, null, 0.9)
	_standard("outside", "#5c6152", STONE, STONE_NORMAL, 0.92)
	_gold_mat = _standard("gold", "#ffb761", null, null, 0.4, "#ffb761", 0.55)
	_standard("ring", "#d9a552", null, null, 0.5, "#e0a844", 0.22)
	# —— 玫瑰窗与仪式件（对齐第 4 关的内容密度，色板保持本关苔绿+金） ——
	_standard("lead", "#343c41", null, null, 0.45).metallic = 0.35
	_standard("glass_moss", "#4a7a6e", null, null, 0.2, "#6fae9a", 0.30)
	_standard("glass_gold", "#c98a2e", null, null, 0.2, "#ffb761", 0.40)
	_standard("bronze", "#aa8451", null, null, 0.42).metallic = 0.52
	_standard("coal", "#331c17", null, null, 0.95)
	var flame := ShaderMaterial.new()
	flame.shader = EMBERS
	palette["flame"] = flame
	_standard("seal", "#b8452e", null, null, 0.6, "#d85a38", 0.25)
	# 地面宏观金刻线：与 shader 刻线同色系、更粗，走向可控
	_standard("etchline", "#9a7c2a", null, null, 0.55, "#b8903a", 0.26)


func _standard(key: String, color: String, texture: Texture2D = null, normal_texture: Texture2D = null,
		roughness := 0.9, glow_color := "", glow := 0.0, uv_scale := 0.4) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.roughness = roughness
	mat.metallic = 0.0
	if texture != null:
		mat.albedo_texture = texture
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE * uv_scale
	if normal_texture != null:
		mat.normal_enabled = true
		mat.normal_texture = normal_texture
		mat.normal_scale = 0.8
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = Color(glow_color if glow_color != "" else color)
		mat.emission_energy_multiplier = glow
	palette[key] = mat
	return mat


func _piece(kind: String, finish: String, at: Vector3, size: Vector3, angle := 0.0) -> void:
	var key := kind + "/" + finish
	if not batches.has(key):
		batches[key] = []
	batches[key].append(Transform3D(Basis(Vector3.BACK, angle).scaled_local(size), at))


func _piece_local(kind: String, finish: String, xf: Transform3D) -> void:
	var key := kind + "/" + finish
	if not batches.has(key):
		batches[key] = []
	batches[key].append(xf)


## 在 xf（通常只含平移+偏航）的本地系里摆一件带尺寸的盒子/柱。
func _place(kind: String, finish: String, xf: Transform3D, local_pos: Vector3, size: Vector3,
		local_angle := 0.0) -> void:
	var basis := Basis(Vector3.BACK, local_angle).scaled_local(size)
	_piece_local(kind, finish, xf * Transform3D(basis, local_pos))


func _yaw(at: Vector3, yaw_deg := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), at)


## 一根债务线/横梁/杆件：从 bottom 拉到 top，粗细 width。
## 债务线用世界 Y 流光 shader，斜线也能亮；线架用 rig 材质。
func _string_piece(bottom: Vector3, top: Vector3, width := 0.05, finish := "thread") -> void:
	var dir := top - bottom
	var length := dir.length()
	if length < 0.05:
		return
	var axis := dir / length
	var x := axis.cross(Vector3.UP)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := axis.cross(x).normalized()
	_piece_local("box", finish, Transform3D(Basis(x * width, axis * length, z * width),
		(top + bottom) * 0.5))


func _flush_batches() -> void:
	var instances := 0
	for key: String in batches:
		var parts := key.split("/")
		var transforms: Array = batches[key]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = shapes[parts[0]]
		multi.instance_count = transforms.size()
		for i in transforms.size():
			multi.set_instance_transform(i, transforms[i])
		var inst := MultiMeshInstance3D.new()
		inst.name = key.replace("/", "_")
		inst.multimesh = multi
		inst.material_override = palette[parts[1]]
		# 不投影的：债务线（0.05 m 细条投影全是噪声）、吊轨梁（大黑斜带）、
		# 线架细杆、远景、金边（自发光薄片）、接触影薄片、金刻线。
		if parts[0] == "jewel" or parts[1] in ["thread", "beam", "rig", "far", "outside", "gold", "shadow", "etchline", "flame"]:
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		instances += transforms.size()
	print("THREAD COURT batches=", batches.size(), " instances=", instances)


func _solid(at: Vector3, size: Vector3, rot_deg := Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	body.position = at
	body.rotation_degrees = rot_deg
	add_child(body)


func _floor(at: Vector3, size: Vector2, finish := "floor", collide := true) -> void:
	var inst := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = size
	inst.mesh = surface
	inst.material_override = palette[finish]
	inst.position = at
	add_child(inst)
	if collide:
		_solid(Vector3(at.x, at.y - 0.25, at.z), Vector3(size.x, 0.5, size.y))


func _wall_band(x0: float, x1: float, y0: float, y1: float, z: float, finish := "wall",
		thickness := 0.8, collide := true) -> void:
	if absf(x1 - x0) < 0.05 or absf(y1 - y0) < 0.05:
		return
	var mid_x := (x0 + x1) * 0.5
	var mid_y := (y0 + y1) * 0.5
	_piece("box", finish, Vector3(mid_x, mid_y, z), Vector3(absf(x1 - x0), y1 - y0, thickness))
	if collide:
		_solid(Vector3(mid_x, mid_y, z), Vector3(absf(x1 - x0), y1 - y0, thickness + 0.1))


func _wall_z(x: float, z0: float, z1: float, y_base: float, height: float,
		finish := "wall", thickness := 0.8) -> void:
	var mid := (z0 + z1) * 0.5
	var length := absf(z1 - z0)
	_piece("box", finish, Vector3(x, y_base + height * 0.5, mid), Vector3(thickness, height, length))
	_solid(Vector3(x, y_base + height * 0.5, mid), Vector3(thickness + 0.1, height, length))


func _wall_x(z: float, x0: float, x1: float, y_base: float, height: float,
		finish := "wall", thickness := 0.8) -> void:
	var mid := (x0 + x1) * 0.5
	var length := absf(x1 - x0)
	if length < 0.05:
		return
	_piece("box", finish, Vector3(mid, y_base + height * 0.5, z), Vector3(length, height, thickness))
	_solid(Vector3(mid, y_base + height * 0.5, z), Vector3(length, height, thickness + 0.1))


## 候审长椅：座面 + 背板 + 两端腿。本地系：背面在 −X，座深 0.9 沿 X，长 1.7 沿 Z。
func _bench(xf: Transform3D, local: Vector3, with_back := true) -> void:
	_place("box", "oak_seat", xf, local + Vector3(0.13, 0.46, 0), Vector3(0.9, 0.10, 1.62))
	if with_back:
		_place("box", "oak", xf, local + Vector3(-0.30, 0.80, 0), Vector3(0.14, 0.72, 1.62))
		_place("box", "oak", xf, local + Vector3(-0.34, 1.22, 0), Vector3(0.10, 0.30, 1.62))
	for pz in [-0.72, 0.72]:
		_place("box", "oak", xf, local + Vector3(0.02, 0.23, pz), Vector3(0.80, 0.46, 0.09))
	var center := xf * (local + Vector3(0.0, 0.5, 0))
	var yaw := xf.basis.get_euler().y
	_solid(center, Vector3(1.0, 1.0, 1.8), Vector3(0, rad_to_deg(yaw), 0))


## 地面宏观金刻线：贴地的发光折线，与地面 shader 的细刻线呼应。
func _macro_etch(points: Array, finish := "etchline") -> void:
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var d := b - a
		var length := Vector2(d.x, d.z).length()
		if length < 0.2:
			continue
		var yaw := atan2(-d.z, d.x)
		var xf := Transform3D(Basis(Vector3.UP, yaw), (a + b) * 0.5)
		_piece_local("box", finish, xf * Transform3D(
			Basis.from_scale(Vector3(length, 0.02, 0.15)), Vector3.ZERO))


# —— A 候审门厅（Z +38…+26）——

func _vestibule() -> void:
	_floor(Vector3(0, 0, (Z_A_FRONT + Z_A_BACK) * 0.5), Vector2(HALF_A * 2.0, Z_A_FRONT - Z_A_BACK))
	_wall_z(-HALF_A, Z_A_BACK, Z_A_FRONT, 0, 9.0)
	_wall_z(HALF_A, Z_A_BACK, Z_A_FRONT, 0, 3.5)
	# 端墙：中央 4.4 m 门洞
	_wall_x(Z_A_FRONT, -HALF_A, -2.2, 0, 7.0)
	_wall_x(Z_A_FRONT, 2.2, HALF_A, 0, 7.0)
	_piece("box", "bone_dark", Vector3(0, 4.7, Z_A_FRONT), Vector3(4.8, 4.6, 0.9))
	# 门楣下的断线梁：候审者的"号线"被剪断——A 厅的入场叙事
	_piece("box", "beam", Vector3(0, 10.8, 32.0), Vector3(24.0, 0.22, 0.7))
	for i in 6:
		var x := -8.0 + i * 3.2
		var top := Vector3(x, 10.6, 32.0)
		var bottom := Vector3(x + sin(float(i) * 1.7) * 0.3, 6.0 + fmod(float(i) * 1.9, 3.0), 32.0)
		_string_piece(bottom, top, 0.05)
		_piece("jewel", "joint", bottom + Vector3(0, -0.12, 0), Vector3(0.24, 0.24, 0.24))
		_piece("jewel", "joint", top + Vector3(0, -0.10, 0), Vector3(0.15, 0.15, 0.15))
	# 候审长椅：远墙两排（面向场内）+ 掀翻在地的一条
	for i in 3:
		_bench(_yaw(Vector3(-9.4, 0, 35.5 - i * 3.6), 0.0), Vector3.ZERO)
	for cfg in [Vector3(3.2, 33.5, 84.0), Vector3(-2.5, 28.5, 96.0)]:
		var xf := _yaw(Vector3(cfg.x, 0, cfg.y), cfg.z)
		_place("box", "oak_seat", xf, Vector3(0, 0.24, 0), Vector3(0.5, 0.14, 2.0))
		_place("box", "oak", xf, Vector3(0.18, 0.12, 0), Vector3(0.1, 0.24, 0.42))
		_place("box", "oak", xf, Vector3(-0.16, 0.10, 0.75), Vector3(0.1, 0.2, 0.4))
		_solid(Vector3(cfg.x, 0.25, cfg.y), Vector3(0.9, 0.5, 2.0), Vector3(0, cfg.z, 0))
	# 门洞后的短通道
	for side in [-1.0, 1.0]:
		_wall_z(side * 2.4, Z_A_FRONT - 3.4, Z_A_FRONT, 0, 3.2, "wall", 0.6)
	_wall_x(Z_A_FRONT - 3.4, -2.4, 2.4, 0, 3.2)
	_floor(Vector3(0, 0, Z_A_FRONT - 1.7), Vector2(4.8, 3.4))
	_front_door()
	# A→B 肩墙：档案廊比门厅宽（±11 → ±13）
	for side in [-1.0, 1.0]:
		_wall_x(Z_A_BACK, side * HALF_A, side * HALF_B, 0, 9.0 if side < 0.0 else 3.5)


# —— B 档案廊（Z +26…+8）——

func _archive() -> void:
	_floor(Vector3(0, 0, (Z_A_BACK + Z_B_BACK) * 0.5), Vector2(HALF_B * 2.0, Z_A_BACK - Z_B_BACK))
	_wall_z(-HALF_B, Z_B_BACK, Z_A_BACK, 0, 12.5)
	_wall_z(HALF_B, Z_B_BACK, Z_A_BACK, 0, 4.2)
	# 天花板两根吊线梁：档案龛与名册台的债务线都从这里往下
	for z in [22.0, 12.0]:
		_piece("box", "beam", Vector3(0, CEIL_Y, z), Vector3(22.0, 0.22, 0.7))
	# 名册台：书记官的桌子，桌面摆名册 GLB（hero 接入）
	_register_desk(Vector3(-4.5, 0, 14.0))
	# 档案龛：远墙 5 个一排（近墙龛会被 4.2 m 近墙挡进机位死角），每龛一根金线上到梁
	for i in 5:
		var niche_z := 23.0 - i * 3.0
		_archived_scroll(Vector3(-12.3, 0, niche_z), 90.0, 22.0 if niche_z > 17.0 else 12.0)
	# 候审队列长椅：两排留在中道两侧
	_bench(_yaw(Vector3(-3.0, 0, 23.5), 90.0), Vector3.ZERO)
	_bench(_yaw(Vector3(3.0, 0, 20.5), 90.0), Vector3.ZERO)
	# 宏观金刻线：从档案廊写向大厅
	_macro_etch([Vector3(-8.0, 0.03, 24.0), Vector3(-2.0, 0.03, 19.0), Vector3(4.0, 0.03, 20.5)])
	_macro_etch([Vector3(7.0, 0.03, 22.0), Vector3(1.0, 0.03, 15.0), Vector3(-4.0, 0.03, 11.0)])


## 名册台：桌身程序化 + 桌面 lamp。名册 GLB 在 _hero_props 落位。
func _register_desk(at: Vector3) -> void:
	var xf := _yaw(at, 0.0)
	_place("box", "oak", xf, Vector3(0, 0.50, 0), Vector3(0.9, 1.00, 2.0))
	_place("box", "oak_seat", xf, Vector3(0.12, 1.06, 0), Vector3(1.4, 0.12, 2.2))
	_place("box", "oak", xf, Vector3(-0.5, 0.62, 0), Vector3(0.1, 0.7, 1.9))
	_solid(at + Vector3(0, 0.55, 0), Vector3(1.5, 1.1, 2.2))
	# 台上一盏档案灯：灯柱 + 金焰
	_place("round", "bone_dark", xf, Vector3(-0.4, 1.22, 0.7), Vector3(0.16, 0.3, 0.16))
	_place("jewel", "gold", xf, Vector3(-0.4, 1.44, 0.7), Vector3(0.12, 0.18, 0.12))


## 档案龛：龛座 + 背板 + 顶檐，金线从龛顶上到天花板梁。
func _archived_scroll(at: Vector3, yaw_deg: float, beam_z: float) -> void:
	var xf := _yaw(Vector3(at.x, 0, at.z), yaw_deg)
	_place("box", "bone_dark", xf, Vector3(-0.18, 1.15, 0), Vector3(0.24, 2.3, 1.7))
	_place("box", "plinth", xf, Vector3(0.28, 0.42, 0), Vector3(0.72, 0.84, 1.5))
	_place("box", "bone_dark", xf, Vector3(0.20, 1.72, 0), Vector3(0.66, 0.14, 1.7))
	_solid(Vector3(at.x + 0.1, 0.6, at.z), Vector3(0.9, 1.2, 1.7), Vector3(0, yaw_deg, 0))
	# 金线：龛顶 → 天花板梁（amber 债务线）
	var line_x := at.x - signf(at.x) * 0.2
	_string_piece(Vector3(line_x, 1.9, at.z), Vector3(line_x * 0.55, CEIL_Y - 0.1, beam_z), 0.04)


# —— C 审判大厅（Z +8…−16）——

func _court() -> void:
	_floor(Vector3(0, 0, (Z_B_BACK + Z_DAIS) * 0.5), Vector2(HALF_C * 2.0, Z_B_BACK - Z_DAIS))
	_wall_z(-HALF_C, Z_DAIS, Z_B_BACK, 0, 12.5)
	_wall_z(HALF_C, Z_DAIS, Z_B_BACK, 0, 4.2)
	# B→C 肩墙：档案廊比大厅窄（±13 → ±15）
	for side in [-1.0, 1.0]:
		_wall_x(Z_B_BACK, side * HALF_C, side * HALF_B, 0, 12.5 if side < 0.0 else 4.2)
	_arcade()
	_loom_rig()
	_stance_circles()
	_party_stands()
	_macro_etch([Vector3(-11.0, 0.03, 4.0), Vector3(-3.0, 0.03, 0.0), Vector3(6.0, 0.03, 2.0), Vector3(12.0, 0.03, -5.0)])
	_macro_etch([Vector3(-8.0, 0.03, -9.0), Vector3(1.0, 0.03, -6.0), Vector3(10.0, 0.03, -9.5)])


## 列柱与拱券：远侧全高 11.5 m，柱间石拱券（楔块半圆）+ 楣梁；近侧矮柱列
## （4 m，不挡视线）。中庭后墙正中开判决玫瑰窗（放射状债务线铅条）。
func _arcade() -> void:
	for i in 4:
		var z := 5.0 - i * 5.4
		var at := Vector3(-13.4, 5.75, z)
		_piece("round", "bone", at, Vector3(1.5, 11.5, 1.5))
		_piece("box", "bone_dark", Vector3(-13.4, 11.68, z), Vector3(1.9, 0.36, 1.9))
		_piece("round", "bone_dark", Vector3(-13.4, 0.14, z), Vector3(1.9, 0.28, 1.9))
		_solid(Vector3(-13.4, 5.75, z), Vector3(1.6, 11.5, 1.6))
		if i < 3:
			# 楣梁：相邻柱顶之间的连梁
			var mid_z := z - 2.7
			_piece("box", "bone", Vector3(-13.4, 11.1, mid_z), Vector3(1.0, 0.9, 6.4))
			_stone_arch(Vector3(-13.4, 9.7, mid_z), 2.0, 0.5, 9)
	# 近侧矮柱列：贴墙壁柱 + 小拱（在 4.2 m 视线以下，给近景一个节奏）
	for i in 4:
		var z := 5.0 - i * 5.4
		_piece("round", "bone", Vector3(13.5, 1.9, z), Vector3(1.0, 3.8, 1.0))
		_piece("box", "bone_dark", Vector3(13.5, 3.9, z), Vector3(1.3, 0.24, 1.3))
		_solid(Vector3(13.5, 1.9, z), Vector3(1.1, 3.8, 1.1))
		if i < 3:
			_stone_arch(Vector3(13.5, 2.6, z - 2.7), 1.2, 0.35, 7)
	# 柱间两幅苔绿垂毯：法庭的"徽记布"（程序化布片）
	for z in [3.4, -6.6]:
		_piece("box", "moss", Vector3(-13.0, 6.2, z), Vector3(0.14, 4.6, 1.7))
		_piece("box", "gold", Vector3(-12.9, 7.4, z), Vector3(0.1, 0.5, 0.9))
	_rose_window()


## 石拱券：在 X=const 的竖直平面里排一圈楔块（半圆，拱脚落在 ±radius）。
func _stone_arch(center: Vector3, radius: float, thickness: float, segments: int) -> void:
	for i in segments:
		var t := -PI * 0.5 + PI * float(i) / float(segments - 1)
		var radial := Vector3(0, cos(t), sin(t))
		var tangent := Vector3(0, -sin(t), cos(t))
		var pos := center + radial * radius
		var seg_len := PI * radius / float(segments - 1) * 1.12
		_piece_local("box", "bone", Transform3D(
			Basis(Vector3(thickness, 0, 0), tangent * seg_len, radial * 0.42), pos))


## 判决玫瑰窗：中庭后墙的构图焦点。外环苔蓝玻璃 + 放射铅条（债务线意象），
## 内环金玻璃，中央金印。窗心一点冷绿光照进大厅。
func _rose_window() -> void:
	var center := Vector3(-14.52, 7.6, RIG_Z)
	# 外环：18 段铅条 + 苔蓝玻璃嵌块（竖直平面 Y-Z，贴远墙）
	var radius := 2.3
	var segments := 18
	for i in segments:
		var a := TAU * float(i) / float(segments)
		var radial := Vector3(0, cos(a), sin(a))
		var tangent := Vector3(0, -sin(a), cos(a))
		var pos := center + radial * radius
		_piece_local("box", "lead", Transform3D(
			Basis(Vector3(0.10, 0, 0), tangent * 0.72, radial * 0.16), pos))
		var glass_pos := center + radial * (radius - 0.52)
		_piece_local("box", "glass_moss", Transform3D(
			Basis(Vector3(0.08, 0, 0), tangent * 0.62, radial * 0.86), glass_pos))
	# 内环：12 段金玻璃
	for i in 12:
		var a := TAU * float(i) / 12.0
		var radial := Vector3(0, cos(a), sin(a))
		var tangent := Vector3(0, -sin(a), cos(a))
		var pos := center + radial * 1.05
		_piece_local("box", "glass_gold", Transform3D(
			Basis(Vector3(0.08, 0, 0), tangent * 0.42, radial * 0.60), pos))
		# 放射铅条：从外环拉到内环（债务线汇入中央印）
		var lead_pos := center + radial * ((radius + 1.05) * 0.5)
		_piece_local("box", "lead", Transform3D(
			Basis(Vector3(0.09, 0, 0), tangent * 0.10, radial * 1.15), lead_pos))
	# 中央金印 + 窗台
	_piece("jewel", "gold", center, Vector3(0.5, 0.5, 0.5))
	_piece("box", "bone_dark", Vector3(-14.5, 4.6, RIG_Z), Vector3(0.5, 0.9, 5.6))
	# 窗光：苔蓝冷光从窗心渗进大厅
	var glow := OmniLight3D.new()
	glow.name = "RoseGlow"
	glow.position = Vector3(-13.2, 7.6, RIG_Z)
	glow.light_color = Color("#7fc0a8")
	glow.light_energy = 5.0
	glow.omni_range = 12.0
	add_child(glow)


## 原告/被告席：印记旁各一张矮桌，摆卷宗与烛台（战斗中双方"当事人"的位置）。
func _party_stands() -> void:
	for side in [-1.0, 1.0]:
		var at := Vector3(side * 7.8, 0.0, -2.0)
		var xf := _yaw(at, 90.0)
		_place("box", "oak", xf, Vector3(0, 0.44, 0), Vector3(0.7, 0.88, 1.7))
		_place("box", "oak_seat", xf, Vector3(0, 0.94, 0), Vector3(1.0, 0.10, 1.9))
		_solid(at, Vector3(1.2, 1.0, 2.0))
		_candles(Vector3(side * 7.8, 0.99, -1.1), 3, 0.16, false)


## 烛台簇（第 4 关同款做法，色板换本关骨白+金）：高低错落的蜡 + 火苗 jewel，
## 可选一盏近距离暖光。
func _candles(at: Vector3, count: int, radius: float, with_light := true) -> void:
	for i in count:
		var a := TAU * float(i) / float(count) + 0.4
		var r := radius * (0.55 + 0.45 * float(i % 2))
		var h := 0.09 + 0.05 * float(i % 3)
		var p := at + Vector3(cos(a) * r, 0.0, sin(a) * r)
		_piece("round", "bone_lit", p + Vector3(0.0, h * 0.5, 0.0), Vector3(0.055, h, 0.055))
		_piece("jewel", "gold", p + Vector3(0.0, h + 0.035, 0.0), Vector3(0.022, 0.055, 0.022))
	if with_light:
		var light := OmniLight3D.new()
		light.position = at + Vector3(0.0, 0.30, 0.0)
		light.light_color = Color("#ffb46a")
		light.light_energy = 0.85
		light.omni_range = 3.4
		add_child(light)


## 焚契火钵：败诉/免债的契约在此焚毁。青铜三足钵 + 余烬火焰（动态 shader）
## + 一盏闪烁的暖光（_process 里以 Flicker 前缀驱动）。
func _brazier(at: Vector3) -> void:
	var xf := _yaw(at, 0.0)
	for i in 3:
		var a := TAU * float(i) / 3.0
		_place("box", "lead", xf, Vector3(cos(a) * 0.3, 0.35, sin(a) * 0.3),
			Vector3(0.09, 0.7, 0.09), rad_to_deg(a))
	_place("round", "bronze", xf, Vector3(0, 0.78, 0), Vector3(0.95, 0.24, 0.95))
	_place("round", "coal", xf, Vector3(0, 0.88, 0), Vector3(0.72, 0.10, 0.72))
	_solid(at + Vector3(0, 0.5, 0), Vector3(0.9, 1.0, 0.9))
	# 火焰：圆台网格 + 余烬 shader（blend_add，模型底部对齐钵口）
	_piece("round", "flame", xf * Vector3(0, 1.28, 0), Vector3(0.55, 0.85, 0.55))
	var light := OmniLight3D.new()
	light.name = "Flicker"
	light.position = at + Vector3(0, 1.5, 0)
	light.light_color = Color("#ff9a4a")
	light.light_energy = 3.0
	light.omni_range = 7.0
	add_child(light)


## 三个身份的档案交互点 + 空印（按 E 读档，走通用 interactable）。
## 内容依据：故事线 04 节点 9（烬裔查灯芯契约副本 / 林野查穿越档案 / 雀线名契对质）。
func _lore_stations() -> void:
	_lore_at("LoreWick", Vector3(-11.6, 0.5, 23.0), "灯芯契约·副本",
		"卖身契的副本摊开在龛里。担保人一栏是空的——本该写着灰穗村。\n有人把那一行整行抽走了，纸边还留着新的裁口。")
	_lore_at("LoreSummons", Vector3(-11.6, 0.5, 17.0), "长期委托·第 0001 号",
		"「寻一个没被新世界写过的人。」落款是一万年前的空席。\n中介栏只按着一枚旧币的印。你的名字，是后来才添上去的。")
	_lore_at("LoreNameContract", Vector3(-11.6, 0.5, 11.0), "名契·原件（封存）",
		"条款全文只有一行：她的心跳系在他的心上，他死她死。\n七年温柔掺着自救。卷尾有一行小字：……她没告诉你？")
	_lore_at("LoreSeal", Vector3(SEAL_X + 1.7, Y_DAIS + 0.5, SEAL_Z + 1.3), "空印",
		"蓟相的印从未盖在他自己想要的判决上。\n印面朝下扣在台边，边缘被摩挲得发亮。")


func _lore_at(node_name: String, at: Vector3, title: String, body: String) -> void:
	var area := Area3D.new()
	area.name = node_name
	area.position = at
	area.set_script(Interactable)
	area.set("title", title)
	area.set("body", body)
	add_child(area)


## 前庭双开门：龛门木门 GLB 一对，虚掩着（玩家从门里进来，门是叙事的起点）。
func _front_door() -> void:
	for side in [-1.0, 1.0]:
		var door := GlbScene.place(self, MODEL_DOOR,
			Vector3(side * 0.95, 0.0, Z_A_FRONT - 0.55), -side * 24.0, 1.5)
		if door != null:
			_ground_to(door, 0.0)
			_silence_shadows(door)


## 高席天篷：两柱与华板顶上的一块顶板 + 金脊 + 顶饰，把蓟相的席位封成"龛"。
func _canopy() -> void:
	var top_y := Y_DAIS + 7.7
	_piece("box", "bone", Vector3(0, top_y, BOSS_Z + 0.4), Vector3(6.6, 0.28, 3.4))
	_piece("box", "gold", Vector3(0, top_y + 0.17, BOSS_Z + 0.4), Vector3(6.8, 0.06, 0.24))
	_piece("jewel", "gold", Vector3(0, top_y + 0.34, BOSS_Z + 0.4), Vector3(0.3, 0.42, 0.3))
	_solid(Vector3(0, top_y, BOSS_Z + 0.4), Vector3(6.6, 0.3, 3.4))


## 判卷格架：E 区远墙一排封存格（每格一格卷宗的龛），给后堂一个"归档"的读法。
func _pigeonholes() -> void:
	for row in 3:
		for col in 5:
			var at := Vector3(-7.45, Y_DAIS + 1.35 + row * 0.95, -33.4 + col * 1.1)
			_piece("box", "oak", at, Vector3(0.34, 0.78, 0.92))
			_piece("box", "bone_lit", at + Vector3(0.02, 0.0, 0.0), Vector3(0.30, 0.10, 0.80))
			_piece("box", "gold", at + Vector3(0.06, 0.30, 0.0), Vector3(0.24, 0.05, 0.14))


## 穹顶织机架：全关的构图核心。矩形线框 + 12 根悬线（线头挂小卷轴）
## + 4 根吊索 + 两条主契线落到原告/被告印记 + 一条名契线拉到法台盖章台。
func _loom_rig() -> void:
	var cy := RIG_Y
	var cz := RIG_Z
	# 两根天花板吊梁
	for z in [cz + RIG_RZ, cz - RIG_RZ]:
		_piece("box", "beam", Vector3(0, CEIL_Y, z), Vector3(26.0, 0.22, 0.7))
	# 线框：两根长轨 + 三根横梁
	for z in [cz + RIG_RZ, cz - RIG_RZ]:
		_string_piece(Vector3(-RIG_RX, cy, z), Vector3(RIG_RX, cy, z), 0.13, "rig")
	for z in [cz + RIG_RZ, cz, cz - RIG_RZ]:
		_string_piece(Vector3(-RIG_RX, cy, z), Vector3(RIG_RX, cy, z), 0.10, "rig")
	# 中央枢纽（线框与名契线的交汇）
	_piece("round", "rig", Vector3(0, cy, cz), Vector3(0.8, 0.45, 0.8))
	_piece("jewel", "gold", Vector3(0, cy, cz), Vector3(0.28, 0.36, 0.28))
	_solid(Vector3(0, cy, cz), Vector3(0.9, 0.45, 0.9))
	# 4 根吊索到天花板梁
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_string_piece(Vector3(sx * RIG_RX, cy, cz + sz * RIG_RZ),
				Vector3(sx * RIG_RX * 0.5, CEIL_Y, cz + sz * RIG_RZ), 0.06, "rig")
	# 12 根悬线：两排各 6 根，线头一个小卷轴 + 打结
	for i in 12:
		var x := -8.0 + float(i % 6) * 3.2
		var z: float = cz - 3.4 + floor(float(i) / 6.0) * 4.6
		var bottom := Vector3(x, 3.3 + fmod(float(i) * 1.3, 0.6), z)
		_string_piece(bottom, Vector3(x, cy, z), 0.045)
		_piece("box", "bone_lit", bottom + Vector3(0, -0.20, 0), Vector3(0.20, 0.36, 0.20))
		_piece("jewel", "joint", bottom + Vector3(0, 0.06, 0), Vector3(0.14, 0.14, 0.14))


## 原告/被告印记：地面金环 + 一根主契线从线框拉下来。
func _stance_circles() -> void:
	for side in [-1.0, 1.0]:
		var at := Vector3(side * 5.0, 0.0, -2.0)
		_piece("round", "ring", at + Vector3(0, 0.035, 0), Vector3(2.6, 0.04, 2.6))
		_piece("round", "bone_dark", at + Vector3(0, 0.05, 0), Vector3(2.05, 0.05, 2.05))
		_piece("round", "ring", at + Vector3(0, 0.065, 0), Vector3(1.5, 0.04, 1.5))
		_piece("jewel", "ring", at + Vector3(0, 0.10, 0), Vector3(0.26, 0.14, 0.26))
		# 主契线：线框中梁 → 印记边缘
		_string_piece(Vector3(side * 5.0, RIG_Y - 0.1, cz_nearest()),
			Vector3(side * 6.1, 0.15, -1.2), 0.05)


func cz_nearest() -> float:
	return RIG_Z + RIG_RZ * 0.6


# —— D 高席法台（Z −16…−28，台面 y 1.35）——

func _dais_zone() -> void:
	# 台面
	_floor(Vector3(0, Y_DAIS, (Z_DAIS + Z_D_BACK) * 0.5), Vector2(HALF_C * 2.0, Z_DAIS - Z_D_BACK))
	var front := Z_DAIS
	# 平台沿口：三步台阶（视觉），斜坡碰撞在 C 平地一侧。
	# 正 pitch：−Z 端（台面）高 1.35，+Z 端贴 C 地面——倒扣即不可走（见 docs/26）。
	for s in 3:
		var top: float = Y_DAIS - (s + 1) * (Y_DAIS / 3.0)
		_piece("box", "plinth", Vector3(0, top - 0.06, front + s * 1.0 + 0.5),
			Vector3(10.0, Y_DAIS / 3.0, 1.0))
	var ramp_len := 3.0
	# 薄坡板：顶面正好贴住理想坡面（厚箱的顶面会比坡面高出半板厚，
	# 玩家在坡中段会被抬高约 0.2 m——探针实测 0.98 vs 理想 0.72）。
	var ramp_thick := 0.12
	var ramp_pitch := atan(Y_DAIS / ramp_len)
	_solid(Vector3(0, Y_DAIS * 0.5 - ramp_thick * 0.5 * cos(ramp_pitch),
		front + ramp_len * 0.5), Vector3(10.0, ramp_thick, ramp_len),
		Vector3(rad_to_deg(ramp_pitch), 0, 0))
	# 台沿两侧封头（台阶两侧的立面）
	for side in [-1.0, 1.0]:
		_piece("box", "plinth", Vector3(side * 12.5, Y_DAIS * 0.5, front + 1.5),
			Vector3(5.0, Y_DAIS, 3.0))
	# 台沿立面：台阶两侧补齐（中央由视觉台阶遮住）
	for side in [-1.0, 1.0]:
		_wall_band(side * 5.0, side * 15.0, 0, Y_DAIS, front)
	# 侧墙（台上）
	_wall_z(-HALF_C, Z_D_BACK, Z_DAIS, Y_DAIS, 9.5)
	_wall_z(HALF_C, Z_D_BACK, Z_DAIS, Y_DAIS, 3.6)
	# 法官案台：横贯的厚案桌，蓟相立于案后（hero 接入）
	_judge_desk()
	# 盖章台：名契线的落点
	_seal_pedestal(Vector3(SEAL_X, Y_DAIS, SEAL_Z))
	# 两根高柱 + 高背华板：给蓟相立框
	for side in [-1.0, 1.0]:
		var px: float = side * 6.4
		_piece("round", "bone", Vector3(px, Y_DAIS + 3.6, BOSS_Z + 0.6), Vector3(1.4, 7.2, 1.4))
		_piece("box", "bone_dark", Vector3(px, Y_DAIS + 7.32, BOSS_Z + 0.6), Vector3(1.8, 0.36, 1.8))
		_solid(Vector3(px, Y_DAIS + 3.6, BOSS_Z + 0.6), Vector3(1.5, 7.2, 1.5))
	# 高背华板：蓟相身后的竖板（5.2 宽 × 5.6 高），顶沿一条金边
	_piece("box", "bone_dark", Vector3(0, Y_DAIS + 2.8, BOSS_Z - 1.1), Vector3(5.2, 5.6, 0.4))
	_piece("box", "gold", Vector3(0, Y_DAIS + 5.66, BOSS_Z - 1.1), Vector3(5.4, 0.12, 0.3))
	# 华板两角的债务线：上到织机架
	for side in [-1.0, 1.0]:
		_string_piece(Vector3(side * 2.4, Y_DAIS + 5.6, BOSS_Z - 1.0),
			Vector3(side * 6.0, RIG_Y, RIG_Z - 2.0), 0.05)
	# E→D 肩墙
	for side in [-1.0, 1.0]:
		_wall_x(Z_D_BACK, side * HALF_E, side * HALF_C, Y_DAIS, 1.1, "bone_dark")
	# 天篷 + 焚契火钵 + 案台两端的烛台
	_canopy()
	_brazier(Vector3(SEAL_X + 1.7, Y_DAIS, SEAL_Z + 1.5))
	_candles(Vector3(-2.6, Y_DAIS + 1.12, DESK_Z), 4, 0.18)
	_candles(Vector3(2.6, Y_DAIS + 1.12, DESK_Z), 4, 0.18)
	# 台面宏观金刻线
	_macro_etch([Vector3(-9.0, Y_DAIS + 0.03, -18.0), Vector3(-1.0, Y_DAIS + 0.03, -21.0),
		Vector3(7.0, Y_DAIS + 0.03, -19.5)])


## 法官案台：厚案桌 + 前挡板，桌面高度约 1.05（台上）。
func _judge_desk() -> void:
	var xf := _yaw(Vector3(0, Y_DAIS, DESK_Z), 0.0)
	_place("box", "oak", xf, Vector3(0, 0.50, 0), Vector3(4.6, 1.00, 1.0))
	_place("box", "oak_seat", xf, Vector3(0, 1.06, 0), Vector3(4.9, 0.12, 1.2))
	_place("box", "gold", xf, Vector3(0, 1.14, 0.35), Vector3(4.9, 0.05, 0.5))
	_solid(Vector3(0, Y_DAIS + 0.5, DESK_Z), Vector3(4.9, 1.1, 1.3))


## 盖章台：短柱 + 金印。名契线从织机枢纽一直拉到这里。
func _seal_pedestal(at: Vector3) -> void:
	var xf := _yaw(at, 0.0)
	_place("round", "bone_dark", xf, Vector3(0, 0.45, 0), Vector3(0.9, 0.9, 0.9))
	_place("round", "plinth", xf, Vector3(0, 0.98, 0), Vector3(1.1, 0.14, 1.1))
	_place("jewel", "seal", xf, Vector3(0, 1.16, 0), Vector3(0.34, 0.22, 0.34))
	_solid(at + Vector3(0, 0.5, 0), Vector3(1.0, 1.0, 1.0))
	# 名契线：枢纽 → 盖章台（全关最长的一根线，剧情就是它）
	_string_piece(Vector3(0, RIG_Y - 0.2, RIG_Z), Vector3(SEAL_X, Y_DAIS + 1.3, SEAL_Z), 0.06)


# —— E 判卷后堂（Z −28…−36，台面 y 1.35）——

func _chapter() -> void:
	_floor(Vector3(0, Y_DAIS, (Z_D_BACK + Z_E_BACK) * 0.5), Vector2(HALF_E * 2.0, Z_D_BACK - Z_E_BACK))
	_wall_z(-HALF_E, Z_E_BACK, Z_D_BACK, Y_DAIS, 8.0)
	_wall_z(HALF_E, Z_E_BACK, Z_D_BACK, Y_DAIS, 3.4)
	_chapter_back_wall()
	# 出口通道（门洞外的短廊，通到关卡外）
	for side in [-1.0, 1.0]:
		_wall_z(EXIT_X + side * 1.3, Z_E_BACK - 3.4, Z_E_BACK, Y_DAIS, 3.2, "wall", 0.6)
	_wall_x(Z_E_BACK - 3.4, EXIT_X - 1.3, EXIT_X + 1.3, Y_DAIS, 3.2)
	_piece("box", "shadow", Vector3(EXIT_X, Y_DAIS + 1.6, Z_E_BACK - 1.7), Vector3(2.8, 3.2, 3.4))
	_floor(Vector3(EXIT_X, Y_DAIS, Z_E_BACK - 1.7), Vector2(2.8, 3.4), "floor")
	# 两座判卷封蜡台：出口前的仪式感
	for cfg: Array in [[-4.0, -32.5], [-1.0, -33.5]]:
		var at := Vector3(cfg[0], Y_DAIS, cfg[1])
		_place("round", "bone_dark", _yaw(at, 0.0), Vector3(0, 0.55, 0), Vector3(0.8, 1.1, 0.8))
		_place("jewel", "seal", _yaw(at, 0.0), Vector3(0, 1.22, 0), Vector3(0.26, 0.18, 0.26))
		_solid(at + Vector3(0, 0.55, 0), Vector3(0.8, 1.1, 0.8))
		_candles(at + Vector3(0.8, 1.12, 0.2), 3, 0.14)
	# 判卷格架：远墙归档龛
	_pigeonholes()


## 后墙：只开一个口——出口门洞（x 3.9…6.1，高 3.6，配龛门框 GLB 的拱形比例）。
func _chapter_back_wall() -> void:
	var z := Z_E_BACK
	# 门洞带（y 1.35…4.95）：门洞左段 + 右段
	_wall_band(-HALF_E, EXIT_X - 1.1, Y_DAIS, Y_DAIS + 3.6, z)
	_wall_band(EXIT_X + 1.1, HALF_E, Y_DAIS, Y_DAIS + 3.6, z)
	# 门楣带
	_wall_band(-HALF_E, HALF_E, Y_DAIS + 3.6, Y_DAIS + 4.8, z)
	# 上部封带
	_wall_band(-HALF_E, HALF_E, Y_DAIS + 4.8, Y_DAIS + 8.0, z)
	# 门楣金边
	_piece("box", "gold", Vector3(EXIT_X, Y_DAIS + 4.88, z + 0.42), Vector3(2.8, 0.14, 0.14))


# —— 背景 ——

func _background() -> void:
	var back := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(260.0, 110.0)
	back.mesh = quad
	back.material_override = palette["far"]
	back.position = Vector3(0, 30.0, -96.0)
	add_child(back)
	_add_exterior()


func _add_exterior() -> void:
	# 墙外场地台：近侧墙 3.4—4.2 m，越过墙顶要能看到"外面"，否则读成纸板
	_piece("box", "outside", Vector3(46.0, -0.6, 0.0), Vector3(62.0, 1.2, 130.0))
	_piece("box", "outside", Vector3(-46.0, -0.6, 0.0), Vector3(62.0, 1.2, 130.0))
	_piece("box", "outside", Vector3(0.0, -0.6, -80.0), Vector3(180.0, 1.2, 55.0))
	_piece("box", "outside", Vector3(0.0, -0.6, 50.0), Vector3(110.0, 1.0, 24.0))
	# 外场低矮岩堆：高度控制在 3—5 m
	for i in 12:
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := 26.0 - float(i / 2) * 12.0
		var x := side * (24.0 + fmod(float(i) * 4.1, 8.0))
		var h: float = 2.4 + fmod(float(i) * 1.7, 2.6)
		_piece("box", "outside", Vector3(x, -0.6 + h * 0.5, z),
			Vector3(5.0 + fmod(float(i), 3.0) * 2.0, h, 5.0 + fmod(float(i) * 1.9, 3.0)))
	# 后方远山巨构：几块大体积撑起天际线
	for i in 5:
		var x := -40.0 + float(i) * 20.0
		_piece("box", "far", Vector3(x, 4.0, -84.0 - fmod(float(i) * 5.0, 12.0)),
			Vector3(14.0 + fmod(float(i) * 3.0, 6.0), 14.0 + fmod(float(i) * 4.0, 8.0), 10.0))


# —— 焦点件 ——

func _hero_props() -> void:
	if not hero_props:
		return
	var t0 := Time.get_ticks_msec()
	# 蓟相站在法官案台后。先按"原点居中"给初值，再用实测 AABB 把脚底精确落到
	# 台面上并打印尺寸——换源件/调比例只看探针输出，不用手调 offset。
	var boss := GlbScene.place(self, MODEL_BOSS, Vector3(0, Y_DAIS + 0.9, BOSS_Z), 0.0, 1.3)
	if boss != null:
		_ground_to(boss, Y_DAIS)
		var aabb := _merged_aabb(boss)
		print("THREAD COURT boss aabb=", aabb)
		_silence_shadows(boss)
		_play_idle(boss)
	# 名册：书记官桌面上（B 区名册台）
	var register := GlbScene.place(self, MODEL_REGISTER, Vector3(-4.5, 1.12, 14.0), 0.0, 1.25)
	if register != null:
		_ground_to(register, 1.12)
		_silence_shadows(register)
	# 名册台与原/被告席桌的 GLB 蜡烛（原生约 0.3 m，×1.6）
	for cfg: Array in [[-4.2, 1.12, 13.0, 0.0], [-7.8, 0.99, -2.9, 0.0],
			[7.8, 0.99, -1.1, 180.0]]:
		var candle := GlbScene.place(self, MODEL_CANDLE,
			Vector3(cfg[0], cfg[1], cfg[2]), cfg[3], 1.6)
		if candle != null:
			_ground_to(candle, cfg[1])
			_silence_shadows(candle)
	# 契约卷轴 ×5：远墙档案龛（龛座面 y 0.84）。源件只有 24 cm 长，×3 才读得出来
	for i in 5:
		var scroll := GlbScene.place(self, MODEL_SCROLL, Vector3(-11.85, 0.86, 23.0 - i * 3.0), 90.0, 3.0)
		if scroll != null:
			_ground_to(scroll, 0.86)
			_silence_shadows(scroll)
	# 法官案台上的两份卷宗
	for cfg: Array in [[-1.2, 0.0], [1.0, 12.0]]:
		var doc := GlbScene.place(self, MODEL_SCROLL, Vector3(cfg[0], Y_DAIS + 1.12, DESK_Z + 0.1), cfg[1], 2.2)
		if doc != null:
			_ground_to(doc, Y_DAIS + 1.12)
			_silence_shadows(doc)
	# 纱幔旗 ×2：A 区远墙
	for i in 2:
		var banner := GlbScene.place(self, MODEL_BANNER, Vector3(-10.15, 0.9, 34.0 - i * 4.5), 90.0, 1.2)
		if banner != null:
			_ground_to(banner, 0.9)
			_silence_shadows(banner)
	# 龛门拱：A 区入口门洞（门楣下）；龛门框：E 区出口门洞
	var arch := GlbScene.place(self, MODEL_ARCH, Vector3(0, 0, Z_A_FRONT - 0.6), 0.0, 1.25)
	if arch != null:
		_ground_to(arch, 0.0)
		_silence_shadows(arch)
	var frame := GlbScene.place(self, MODEL_FRAME, Vector3(EXIT_X, Y_DAIS, Z_E_BACK + 0.15), 0.0, 2.2)
	if frame != null:
		_ground_to(frame, Y_DAIS)
		_silence_shadows(frame)
	# 悬浮岛链：仙灵法庭悬在空中的远景剪影。源件是 1.4 m 微缩沙盘（与第 12 关
	# 剧场厅同款陷阱），×30 才是 40 m 级的远景岛链。
	var isles := GlbScene.place(self, MODEL_ISLES, Vector3(0, -8.0, -76.0), 0.0, 30.0)
	if isles != null:
		_silence_shadows(isles)
	print("THREAD COURT hero props %.0f ms" % float(Time.get_ticks_msec() - t0))


## 把节点沿 Y 平移，让实测 AABB 的最低点正好落在 floor_y 上。
## AABB 是根节点本地坐标——必须乘上节点缩放，否则带缩放的件会悬空。
func _ground_to(node: Node3D, floor_y: float) -> void:
	var aabb := _merged_aabb(node)
	if aabb.size == Vector3.ZERO:
		return
	node.position.y += floor_y - node.position.y - aabb.position.y * node.scale.y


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


## GLB 自带 AnimationPlayer：优先播 "idle"/"Idle"，没有名字匹配就播第一段，
## 循环播放。无骨骼的件静默跳过。
func _play_idle(node: Node3D) -> void:
	for found in node.find_children("*", "AnimationPlayer", true, false):
		var ap := found as AnimationPlayer
		var names := ap.get_animation_list()
		if names.is_empty():
			continue
		var pick := names[0]
		for n in names:
			if n.to_lower().contains("idle"):
				pick = n
				break
		var anim := ap.get_animation(pick)
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR
		ap.play(pick)
		return


func _silence_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_silence_shadows(child)


func _lights() -> void:
	# 主光：法台上空的金光（华板与蓟相的剪影从后往前打）
	var shaft := OmniLight3D.new()
	shaft.name = "ShaftTop"
	shaft.position = Vector3(0, 11.5, -25.0)
	shaft.light_color = Color("#ffd9a0")
	shaft.light_energy = 16.0
	shaft.omni_range = 30.0
	add_child(shaft)

	# 大厅冷光：中道两侧的月色补光
	for at in [Vector3(-8.0, 9.0, 22.0), Vector3(8.0, 9.0, 22.0),
			Vector3(-9.0, 9.5, -6.0), Vector3(9.0, 9.5, -6.0)]:
		var fill := OmniLight3D.new()
		fill.name = "HallFill"
		fill.position = at
		fill.light_color = Color("#ccd6cc")
		fill.light_energy = 4.5
		fill.omni_range = 16.0
		add_child(fill)

	# 印记四盏脉动灯：原告/被告两侧（与 _process 的 Pulse 同步）
	for at in [Vector3(-5.0, 4.2, -2.0), Vector3(5.0, 4.2, -2.0),
			Vector3(-5.0, 4.2, -12.0), Vector3(5.0, 4.2, -12.0)]:
		var pulse := OmniLight3D.new()
		pulse.name = "PulseC"
		pulse.position = at
		pulse.light_color = Color("#ffc98a")
		pulse.light_energy = 1.0
		pulse.omni_range = 8.0
		add_child(pulse)

	# 织机枢纽灯：冷白，让线架在穹顶下读得出来
	var hub := OmniLight3D.new()
	hub.name = "RigHub"
	hub.position = Vector3(0, RIG_Y + 1.3, RIG_Z)
	hub.light_color = Color("#e8eee4")
	hub.light_energy = 6.0
	hub.omni_range = 13.0
	add_child(hub)

	# A 厅门灯
	var lamp := OmniLight3D.new()
	lamp.name = "GateLamp"
	lamp.position = Vector3(0, 5.0, 34.0)
	lamp.light_color = Color("#ffcf9a")
	lamp.light_energy = 6.0
	lamp.omni_range = 11.0
	add_child(lamp)

	# 档案灯：名册台上方
	var desk := OmniLight3D.new()
	desk.name = "ArchiveLamp"
	desk.position = Vector3(-4.5, 4.6, 14.0)
	desk.light_color = Color("#ffcf9a")
	desk.light_energy = 8.0
	desk.omni_range = 12.0
	add_child(desk)

	# 法台案灯：蓟相的案卷
	var bench := OmniLight3D.new()
	bench.name = "BenchGlow"
	bench.position = Vector3(0, 5.2, -23.5)
	bench.light_color = Color("#ffd9a0")
	bench.light_energy = 2.2
	bench.omni_range = 12.0
	add_child(bench)

	# 出口通道灯
	var door := OmniLight3D.new()
	door.name = "DoorGlow"
	door.position = Vector3(EXIT_X, Y_DAIS + 2.6, -34.6)
	door.light_color = Color("#ffca8a")
	door.light_energy = 4.0
	door.omni_range = 8.0
	add_child(door)


func _exit_gate() -> void:
	var gate := Area3D.new()
	_gate_node = gate
	gate.name = "ExitGate"
	gate.position = Vector3(EXIT_X, Y_DAIS + 1.2, Z_E_BACK - 2.4)
	gate.set_script(preload("res://scripts/levels/exit_gate.gd"))
	gate.set("level_index", 8)
	gate.set("scene_title", "线之法庭")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 2.4, 1.6)
	shape.shape = box
	gate.add_child(shape)
	add_child(gate)
	# 演示波清完之前出口不响应（完整讨债/免债分支战斗另起任务）。
	gate.set("monitoring", false)
	_build_exit_bar()


## 门闩横杆：橡木横梁 + 青铜压条 + 实体碰撞。清完法台护卫波后坠落撤除
## （第 4 关同款门闩做法）。
func _build_exit_bar() -> void:
	var bar_y := Y_DAIS + 1.30
	_exit_bar = Node3D.new()
	_exit_bar.name = "ExitBar"
	_exit_bar.position = Vector3(EXIT_X, bar_y, Z_E_BACK - 2.2)
	add_child(_exit_bar)
	var beam := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2.7, 0.30, 0.26)
	beam.mesh = mesh
	beam.material_override = palette["oak"]
	_exit_bar.add_child(beam)
	var cap := MeshInstance3D.new()
	var cap_mesh := BoxMesh.new()
	cap_mesh.size = Vector3(2.8, 0.06, 0.30)
	cap.mesh = cap_mesh
	cap.material_override = palette["bronze"]
	cap.position = Vector3(0.0, 0.18, 0.0)
	_exit_bar.add_child(cap)
	_exit_barrier = StaticBody3D.new()
	var barrier_shape := CollisionShape3D.new()
	var barrier_box := BoxShape3D.new()
	barrier_box.size = Vector3(2.9, 2.2, 0.5)
	barrier_shape.shape = barrier_box
	_exit_barrier.add_child(barrier_shape)
	_exit_barrier.position = Vector3(EXIT_X, Y_DAIS + 1.10, Z_E_BACK - 2.2)
	add_child(_exit_barrier)


## 判决已下：横杆坠落（0.7 s）后连同碰撞一起撤掉。
func _open_exit() -> void:
	if _exit_bar == null:
		return
	var tween := create_tween()
	tween.tween_property(_exit_bar, "position:y", _exit_bar.position.y - 1.7, 0.7) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(_drop_exit_bar)


func _drop_exit_bar() -> void:
	if _exit_bar != null:
		_exit_bar.queue_free()
		_exit_bar = null
	if _exit_barrier != null:
		_exit_barrier.queue_free()
		_exit_barrier = null


# —— 演示遭遇（渲染验收用；完整讨债/免债分支另起任务） ——

func _combat() -> void:
	_runner = Runner.new()
	_runner.name = "Encounters"
	add_child(_runner)
	var player := get_node_or_null("Player") as Node3D
	_runner.setup(player, 8)
	_runner.add_checkpoint(Vector3(0, 0.06, 20.0), Vector3(24, 4, 3))
	_runner.add_checkpoint(Vector3(0, 0.06, 4.0), Vector3(26, 4, 3))
	_runner.encounter_cleared.connect(_on_encounter_cleared)

	# 一、档案廊执法官（B 区）
	_runner.add_encounter({
		"id": "archive",
		"trigger": {"center": Vector3(0, 2.0, 14.0), "size": Vector3(24, 6, 4)},
		"waves": [{
			"kinds": ["grunt", "grunt", "grunt", "shooter"],
			"spawns": [
				Vector3(-6.0, 0.0, 10.0), Vector3(6.0, 0.0, 10.0),
				Vector3(-8.0, 0.0, 6.0), Vector3(0.0, 0.0, 7.5),
			],
			"visuals": [MODEL_MOB],
		}],
	})

	# 二、审判大厅开庭（C 区，两波）
	_runner.add_encounter({
		"id": "court",
		"trigger": {"center": Vector3(0, 2.0, -2.0), "size": Vector3(28, 6, 4)},
		"waves": [{
			"kinds": ["grunt", "grunt", "grunt", "shooter", "grunt"],
			"spawns": [
				Vector3(-7.0, 0.0, -6.0), Vector3(7.0, 0.0, -6.0),
				Vector3(-10.0, 0.0, -11.0), Vector3(10.0, 0.0, -11.0), Vector3(0.0, 0.0, -8.0),
			],
			"visuals": [MODEL_MOB],
		}, {
			"kinds": ["grunt", "brute", "shooter", "shooter"],
			"spawns": [
				Vector3(-6.0, 0.0, -12.0), Vector3(6.0, 0.0, -12.0),
				Vector3(-9.0, 0.0, -13.0), Vector3(9.0, 0.0, -13.0),
			],
			"visuals": [MODEL_MOB],
		}],
	})

	# 三、法台护卫（D 区，清完开出口）
	_runner.add_encounter({
		"id": "dais",
		"trigger": {"center": Vector3(0, 2.6, -14.5), "size": Vector3(26, 6, 4)},
		"waves": [{
			"kinds": ["brute", "grunt", "grunt", "shooter", "shooter"],
			"spawns": [
				Vector3(-5.0, Y_DAIS, -19.0), Vector3(5.0, Y_DAIS, -19.0),
				Vector3(-7.0, Y_DAIS, -22.0), Vector3(7.0, Y_DAIS, -22.0),
				Vector3(0.0, Y_DAIS, -21.0),
			],
			"visuals": [MODEL_MOB],
		}],
	})


func _on_encounter_cleared(id: String) -> void:
	if id != "dais" or _gate_node == null:
		return
	if not bool(_gate_node.get("monitoring")):
		_gate_node.set("monitoring", true)
		_unlocked = true
		_open_exit()
