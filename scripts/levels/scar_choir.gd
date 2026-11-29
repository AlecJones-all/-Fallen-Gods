extends Node3D
## 第 12 关：疤之唱诗班 —— 场景渲染版
##
## Z 轴自上而下：A 拆线门厅(+48…+36) → B 破席中殿(+36…+8) →
## C 牵线穹庭(+8…−20) → E 疤窗后殿(−28…−48, 台面 y 0.9)。
## D 高廊只放在远侧（−X），沿 B+C 外墙（Z +36…−16），抬升 3.6 m——
## 正交机位在 (+X, +Z)，近侧一律压矮，高体量只出现在远侧和远端。
## 总长 96 m、宽 44 m、可走约 2,900 ㎡。
##
## 两条约定（对齐 root_stair）：
## 1. 0.3 m 以上的坎都不靠踏步碰撞走：后殿台面与指挥台各配一条不可见斜坡。
## 2. 吊挂傀儡、座席、牵线全部 MultiMesh 静态；"活"的感觉由牵线流动光、
##    疤线脉动与脉动灯承担（12 s 呼吸周期，见 _process）。
##
## 剧情：领唱人是塞维林的傀儡（指挥台上），战中塞维林投影在后殿疤窗前现身
## （「我烧了村子，造了你。你是钥匙。恨我，但把门打开。」）。

@export var graybox := false
## 百万面原件开关：关掉只留程序化结构，用于低配/回归对比。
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
const BLOOD := preload("res://assets/materials/blood_dry_albedo.png")
const IRON := preload("res://assets/materials/iron_rust_albedo.png")
## 用 preload 而不是 class_name：本机编辑器导入队列不工作，全局类缓存不会更新。
const Runner := preload("res://scripts/levels/encounter_runner.gd")

# —— 渲染：着色器 ——
const FLOOR_SHADER := preload("res://assets/materials/scar_choir_floor.gdshader")
const WALL_SHADER := preload("res://assets/materials/scar_choir_wall.gdshader")
const STRING_SHADER := preload("res://assets/materials/scar_choir_string.gdshader")
const FAR_SHADER := preload("res://assets/materials/scar_choir_far.gdshader")
const PROJ_SHADER := preload("res://assets/materials/scar_choir_projection.gdshader")
const GlbScene := preload("res://scripts/art/glb_scene.gd")

const MODEL_DIR := "res://art/environments/白洗礼拜堂/"
const MODEL_LOFT := MODEL_DIR + "唱诗班楼阳台-游戏.glb"
const MODEL_CAGE := MODEL_DIR + "悬挂圣徒铁笼-游戏.glb"
const MODEL_PLINTH := MODEL_DIR + "大理石台座.glb"
const MODEL_FLESH := "res://art/environments/根须阶梯/巨神血肉墙.glb"
const MODEL_BOSS := "res://art/characters/领唱人/领唱人.glb"
const MODEL_PROJ := "res://art/environments/疤之唱诗班/塞维林投影-底模.glb"

# —— 分区尺寸 ——
const HALF_A := 22.0
const HALF_B := 22.0
const HALF_C := 18.0
const HALF_E := 18.0
const Z_A_FRONT := 48.0
const Z_A_BACK := 36.0
const Z_B_BACK := 8.0
const Z_C_BACK := -20.0
## 后殿台面前沿（C 的平地延伸到这里）
const Z_APSE := -28.0
const Z_E_BACK := -48.0
const Y_APSE := 0.9
const LOFT_Y := 3.6
const ORTHO := 20.0

# —— 指挥台与线架 ——
const DAIS_Z := -6.0
const DAIS_R := 3.4
const DAIS_H := 0.5
const RIG_Y := 10.8
const RIG_R := 7.0
const RIG_Z := DAIS_Z
## 吊点（细梁下沿）
const CEIL_Y := 13.0

var palette := {}
var shapes := {}
var batches := {}
var _clock := 0.0
var _runner: Node
var _gate_node: Area3D
var _e_cleared := false
var _floor_mat: ShaderMaterial
var _string_mat: ShaderMaterial
var _scar_mat: StandardMaterial3D
var _proj_mat: ShaderMaterial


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
	# 锥形段：裙摆上宽下窄。顶端不封盖（俯视会被顶光照成白斑）。
	var cone := CylinderMesh.new()
	cone.radial_segments = 12
	cone.rings = 1
	cone.height = 1.0
	cone.top_radius = 1.0
	cone.bottom_radius = 0.82
	cone.cap_top = false
	cone.cap_bottom = true
	shapes = {"box": BoxMesh.new(), "round": round_mesh, "jewel": jewel, "cone": cone}

	_materials()

	_gate_hall()
	_nave()
	_atrium()
	_galleries()
	_apse()
	_background()
	_hero_props()
	_lights()
	_exit_gate()
	if combat_enabled:
		_combat()
	_flush_batches()


func _process(delta: float) -> void:
	_clock += delta
	# 12 s 呼吸周期：疤线、牵线、脉动灯同步。这是全关唯一的"节拍器"，
	# 对齐领唱人的指挥拍——波次开始时由脚本把 flow 拉满（P1 接管）。
	var pulse := 0.5 + 0.5 * sin(_clock * TAU / 12.0)
	if _floor_mat != null:
		_floor_mat.set_shader_parameter("scar_glow", 0.05 + pulse * 0.11)
	if _string_mat != null:
		_string_mat.set_shader_parameter("flow", 0.28 + pulse * 0.42)
	if _scar_mat != null:
		_scar_mat.emission_energy_multiplier = 0.45 + pulse * 0.55
	for node in get_children():
		if node is OmniLight3D and node.name.begins_with("Pulse"):
			(node as OmniLight3D).light_energy = 0.40 + pulse * 0.90


## 材质三类：① 世界坐标着色器（地面/墙/牵线/远景/投影），② 三平面贴图，
## ③ 纯色自发光（疤带/金边/烛焰）。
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

	_string_mat = ShaderMaterial.new()
	_string_mat.shader = STRING_SHADER
	palette["thread"] = _string_mat

	var far := ShaderMaterial.new()
	far.shader = FAR_SHADER
	palette["far"] = far

	_proj_mat = ShaderMaterial.new()
	_proj_mat.shader = PROJ_SHADER
	# 投影材质不进批处理，hero 接入时作为 override 挂到每个网格上。

	_standard("ivory", "#cfc7b8", STONE, STONE_NORMAL, 0.62)
	_standard("ivory_dark", "#8f8678", STONE, null, 0.72)
	_standard("plinth", "#a8a094", STONE, STONE_NORMAL, 0.55)
	_standard("oak", "#6d5439", WOOD, null, 0.9)
	_standard("oak_seat", "#7d5f42", WOOD, null, 0.88)
	_standard("beam", "#7d5f42", WOOD, null, 0.85)
	_standard("rig", "#7a6a58", IRON, null, 0.5).metallic = 0.35
	_standard("cloth", "#b3a68f", CLOTH, null, 0.95)
	_standard("bone", "#ddd5c6", BONE, null, 0.6)
	_standard("joint", "#2a2220", null, null, 0.85)
	_standard("iron", "#9a8f85", IRON, null, 0.55).metallic = 0.4
	_standard("shadow", "#1a1817", null, null, 1.0)
	_standard("far_wall", "#3a332e", STONE, null, 0.9)
	_standard("outside", "#6a5c50", STONE, STONE_NORMAL, 0.92)
	_standard("gold", "#ffb761", null, null, 0.4, "#ffb761", 0.55)
	_scar_mat = _standard("scarline", "#6d1f18", BLOOD, null, 0.75, "#a02c22", 0.45)
	_standard("ember", "#ff6a4a", null, null, 0.5, "#ff6a4a", 0.4)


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


## 一根牵线/铁链/杆件：从 bottom 拉到 top，粗细 width。
## 牵线用世界 Y 流光 shader，斜线也能亮；铁链用 iron 材质。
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
		# 不投影的：牵线（0.05 m 细条投影全是噪声）、吊轨梁（大黑斜带）、
		# 远景、金边（自发光薄片）、接触影薄片。
		if parts[0] == "jewel" or parts[1] in ["thread", "beam", "rig", "far", "outside", "gold", "shadow"]:
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		instances += transforms.size()
	print("SCAR CHOIR batches=", batches.size(), " instances=", instances)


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


# —— A 拆线门厅（Z +48…+36）——

func _gate_hall() -> void:
	_floor(Vector3(0, 0, (Z_A_FRONT + Z_A_BACK) * 0.5), Vector2(HALF_A * 2.0, Z_A_FRONT - Z_A_BACK))
	_wall_z(-HALF_A, Z_A_BACK, Z_A_FRONT, 0, 9.0)
	_wall_z(HALF_A, Z_A_BACK, Z_A_FRONT, 0, 3.5)
	# 端墙：中央 4.4 m 门洞
	_wall_x(Z_A_FRONT, -HALF_A, -2.2, 0, 7.0)
	_wall_x(Z_A_FRONT, 2.2, HALF_A, 0, 7.0)
	_piece("box", "ivory_dark", Vector3(0, 4.7, Z_A_FRONT), Vector3(4.8, 4.6, 0.9))
	# 门楣下的断线梁：A 厅的"拆线"主题在这里讲——
	# 一根横梁下挂着 8 根被剪断的牵线，断口打着结。
	_piece("box", "beam", Vector3(0, 12.3, 42.0), Vector3(30.0, 0.3, 0.9))
	for i in 8:
		var x := -12.6 + i * 3.6
		var top := Vector3(x, 12.1, 42.0)
		var bottom := Vector3(x + sin(float(i) * 1.7) * 0.3, 7.2 + fmod(float(i) * 1.9, 3.4), 42.0)
		_string_piece(bottom, top, 0.055)
		_piece("jewel", "joint", bottom + Vector3(0, -0.12, 0), Vector3(0.26, 0.26, 0.26))
		# 断口上端也留一小截卷起的线头
		_piece("jewel", "joint", top + Vector3(0, -0.10, 0), Vector3(0.16, 0.16, 0.16))
	# 两座残破圣像座：半身像被拆走，只剩座子和一小段断柱
	for side in [-1.0, 1.0]:
		var at := Vector3(side * 7.0, 0, 44.5)
		_piece("round", "plinth", at + Vector3(0, 0.55, 0), Vector3(1.5, 1.1, 1.5))
		_piece("box", "plinth", at + Vector3(side * 0.1, 1.35, 0), Vector3(0.62, 0.5, 0.62), 0.12)
		_solid(at + Vector3(0, 0.8, 0), Vector3(1.5, 1.6, 1.5))
	# 门洞后的短通道
	for side in [-1.0, 1.0]:
		_wall_z(side * 2.4, Z_A_FRONT - 3.4, Z_A_FRONT, 0, 3.2, "wall", 0.6)
	_wall_x(Z_A_FRONT - 3.4, -2.4, 2.4, 0, 3.2)
	_floor(Vector3(0, 0, Z_A_FRONT - 1.7), Vector2(4.8, 3.4))


# —— B 破席中殿（Z +36…+8）——

func _nave() -> void:
	_floor(Vector3(0, 0, (Z_A_BACK + Z_B_BACK) * 0.5), Vector2(HALF_B * 2.0, Z_A_BACK - Z_B_BACK))
	# 侧墙：远侧高、近侧矮（正交机位在 +X）
	_wall_z(-HALF_B, Z_B_BACK, Z_A_BACK, 0, 13.0)
	_wall_z(HALF_B, Z_B_BACK, Z_A_BACK, 0, 4.2)
	# 远墙横肋带：13 m 的暗墙分三层，不然读成一块黑板
	for y in [3.2, 6.4, 9.6]:
		_piece("box", "ivory_dark", Vector3(-HALF_B + 0.1, y, (Z_B_BACK + Z_A_BACK) * 0.5),
			Vector3(0.5, 0.34, Z_A_BACK - Z_B_BACK))
	# 近侧檐墙顶的矮栏：4.2 m 墙上沿一道 0.9 m 栏板
	_piece("box", "ivory_dark", Vector3(HALF_B - 0.45, 4.55, (Z_B_BACK + Z_A_BACK) * 0.5),
		Vector3(0.5, 0.9, Z_A_BACK - Z_B_BACK))
	_choir_stalls()
	_hanging_choir()
	_macro_scars()
	_arcade()


## 唱诗座席：两侧各 3 排 × 5 席，朝向中轴。
func _choir_stalls() -> void:
	for side in [-1.0, 1.0]:
		for row in 3:
			var x: float = side * (6.2 + row * 4.4)
			# 朝向中轴：左排面向 +X，右排 yaw 180
			var xf := _yaw(Vector3(x, 0, 0), 0.0 if side < 0.0 else 180.0)
			for i in 5:
				var z := 30.0 - i * 3.5
				var local := Vector3(0, 0, z)
				# 本地系：背面在 −X，座深 0.9 沿 X，宽 1.7 沿 Z
				_place("box", "oak", xf, local + Vector3(-0.32, 0.93, 0), Vector3(0.95, 0.85, 0.14))
				_place("box", "oak_seat", xf, local + Vector3(0.13, 0.46, 0), Vector3(0.9, 0.10, 1.62))
				_place("box", "oak", xf, local + Vector3(0.10, 0.88, 0), Vector3(0.1, 0.62, 1.62))
				for pz in [-0.78, 0.78]:
					_place("box", "oak", xf, local + Vector3(0.02, 0.23, pz), Vector3(0.84, 0.46, 0.09))
				_solid(Vector3(x, 0.5, z), Vector3(1.0, 1.0, 1.8))
	# 掀翻在地长凳：散在中轴走道两侧，破旧感的关键
	for cfg in [Vector3(3.4, 33.0, 78.0), Vector3(-3.0, 24.5, 105.0), Vector3(2.6, 20.0, 88.0),
			Vector3(-2.8, 14.0, 96.0), Vector3(3.1, 10.5, 82.0)]:
		var xf := _yaw(Vector3(cfg.x, 0, cfg.y), cfg.z)
		_place("box", "oak_seat", xf, Vector3(0, 0.24, 0), Vector3(0.5, 0.14, 2.0))
		_place("box", "oak", xf, Vector3(0.18, 0.12, 0), Vector3(0.1, 0.24, 0.42))
		_place("box", "oak", xf, Vector3(-0.16, 0.10, 0.75), Vector3(0.1, 0.2, 0.4))
		_solid(Vector3(cfg.x, 0.25, cfg.y), Vector3(0.9, 0.5, 2.0), Vector3(0, cfg.z, 0))


## 吊挂傀儡：B 区两排 × 8 只 + C 区两墙 22 只。远侧挂得低（剪影），近侧挂得高（不挡视线）。
func _hanging_choir() -> void:
	# 吊轨梁：傀儡牵线的锚点，B 区两根（x ±8.2）、C 区两根（x ±17.1）
	# 用 "beam" 材质：浅色薄杆，不投影（投影会在地板上拉出大黑斜带）
	for side in [-1.0, 1.0]:
		_piece("box", "beam", Vector3(side * 8.2, CEIL_Y, 22.0), Vector3(0.5, 0.26, 24.0))
		_piece("box", "beam", Vector3(side * 17.1, CEIL_Y, -6.0), Vector3(0.5, 0.26, 30.0))
	for side in [-1.0, 1.0]:
		for i in 8:
			var z := 31.0 - i * 2.6
			var bottom: float = 3.9 if side < 0.0 else 6.2
			_puppet(Vector3(side * 8.2, CEIL_Y - 0.15, z), bottom,
				90.0 if side < 0.0 else 270.0, float(i) * 1.7 + side)


func _puppet(attach: Vector3, bottom_y: float, yaw_deg: float, seed_v: float) -> void:
	## 一只吊挂傀儡：头/躯干/裙摆/双臂，三根牵线（头顶 + 双手）。
	## 注意：_place 的位移是相对吊点 attach 的本地坐标，body 各件都按
	## (目标世界高度 − attach.y) 折算，否则会飘到天花板上头。
	var xf := _yaw(attach, yaw_deg)
	var y_b := bottom_y
	var rel := y_b - attach.y
	var yaw_rad := deg_to_rad(yaw_deg)
	# 裙摆：上宽下窄的锥台（世界坐标直摆）
	var skirt := Basis(Vector3.UP, yaw_rad).scaled_local(Vector3(0.36, 0.72, 0.36))
	_piece_local("cone", "bone", Transform3D(skirt, Vector3(attach.x, y_b + 0.36, attach.z)))
	_place("box", "bone", xf, Vector3(0, rel + 1.02, 0), Vector3(0.50, 0.60, 0.40))
	_place("box", "bone", xf, Vector3(0, rel + 1.36, 0), Vector3(0.56, 0.10, 0.30))
	_place("jewel", "bone", xf, Vector3(0, rel + 1.60, 0), Vector3(0.30, 0.36, 0.30))
	_place("box", "joint", xf, Vector3(0, rel + 1.26, 0), Vector3(0.36, 0.07, 0.4))
	# 双臂：向下外张 20°
	for s in [-1.0, 1.0]:
		_place("box", "bone", xf, Vector3(s * 0.42, rel + 1.10, 0.02),
			Vector3(0.09, 0.52, 0.09), s * 0.35)
		# 手部红结：牵线的绑点
		_place("jewel", "joint", xf, Vector3(s * 0.58, rel + 0.86, 0.02), Vector3(0.12, 0.12, 0.12))
	# 三根线：头顶一根、双手各一根，向上散到吊点
	var head_top := Vector3(attach.x, y_b + 1.80, attach.z)
	_string_piece(head_top, attach, 0.045)
	for s in [-1.0, 1.0]:
		# 手的世界坐标 = 吊点 + 偏航旋转后的本地偏移（手结是按本地系摆的）
		var hand_off := Basis(Vector3.UP, yaw_rad) * Vector3(s * 0.58, rel + 0.86, 0.02)
		var hand := attach + hand_off
		var spread := Basis(Vector3.UP, yaw_rad) * Vector3(s * 0.9, 0.4, 0.1)
		_string_piece(hand, attach + spread, 0.04)
	# 裙下一条破布（被挂在半空的"余料"）
	_place("box", "cloth", xf, Vector3(0.1, rel + 0.14, 0.0), Vector3(0.42, 0.44, 0.26), 0.2)


## 三道贯穿中殿的疤：贴地的发光带，折线走向，与地面 shader 的细疤呼应。
func _macro_scars() -> void:
	_scar_strip([Vector3(-17.0, 0.03, 34.0), Vector3(-6.0, 0.03, 29.0),
		Vector3(2.0, 0.03, 31.5), Vector3(15.0, 0.03, 25.0)])
	_scar_strip([Vector3(-14.0, 0.03, 17.0), Vector3(-2.0, 0.03, 12.0),
		Vector3(9.0, 0.03, 15.0), Vector3(18.0, 0.03, 9.5)])
	_scar_strip([Vector3(-10.0, 0.03, 3.0), Vector3(0.0, 0.03, -1.5),
		Vector3(11.0, 0.03, 2.5)])


func _scar_strip(points: Array) -> void:
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var d := b - a
		var length := Vector2(d.x, d.z).length()
		if length < 0.2:
			continue
		var yaw := atan2(-d.z, d.x)
		var xf := Transform3D(Basis(Vector3.UP, yaw), (a + b) * 0.5)
		_piece_local("box", "scarline", xf * Transform3D(
			Basis.from_scale(Vector3(length, 0.04, 0.30)), Vector3.ZERO))


## 列柱与楣梁：远侧全高 12.4 m + 楣梁连拱；近侧 4 m 矮柱。
func _arcade() -> void:
	for side in [-1.0, 1.0]:
		var near: bool = side > 0.0
		var h: float = 4.0 if near else 12.4
		for i in 4:
			var z := 32.5 - i * 7.0
			var at := Vector3(side * 21.0, h * 0.5, z)
			_piece("round", "ivory", at, Vector3(1.5, h, 1.5))
			_piece("box", "ivory_dark", Vector3(side * 21.0, h + 0.18, z), Vector3(1.9, 0.36, 1.9))
			_piece("round", "ivory_dark", Vector3(side * 21.0, 0.14, z), Vector3(1.9, 0.28, 1.9))
			_solid(Vector3(side * 21.0, h * 0.5, z), Vector3(1.6, h, 1.6))
			if not near and i < 3:
				# 楣梁：相邻柱顶之间的连梁（只有远侧有，近侧会挡视线）
				var mid_z := z - 3.5
				_piece("box", "ivory", Vector3(side * 21.0, 11.9, mid_z), Vector3(1.0, 0.9, 7.0))
		# 柱身上的一条竖疤：与墙面疤呼应
		if not near:
			for i in 2:
				var z := 29.0 - i * 14.0
				_piece("box", "scarline", Vector3(side * 21.0 - side * 0.78, 6.4, z),
					Vector3(0.06, 4.2, 0.3))


# —— C 牵线穹庭（Z +8…−20）——

func _atrium() -> void:
	_floor(Vector3(0, 0, (Z_B_BACK + Z_APSE) * 0.5), Vector2(HALF_C * 2.0, Z_B_BACK - Z_APSE))
	# 侧墙与 B 同高差
	_wall_z(-HALF_C, Z_APSE, Z_B_BACK, 0, 13.0)
	_wall_z(HALF_C, Z_APSE, Z_B_BACK, 0, 4.2)
	# B→C 肩墙：中殿比穹庭宽 4 m（±22 → ±18）
	for side in [-1.0, 1.0]:
		_wall_x(Z_B_BACK, side * HALF_C, side * HALF_B, 0, 13.0 if side < 0.0 else 4.2)
	# C→E 肩墙：穹庭与后殿同宽，只留 0.2 的厚度差做分界
	for side in [-1.0, 1.0]:
		_wall_x(Z_APSE, side * 15.6, side * HALF_C, 0, 1.1, "ivory_dark")
	_wall_puppets()
	_dais()
	_rig()
	_macro_scars_c()


## 穹庭两墙的傀儡阵：远侧 11 只挂得低，近侧 11 只挂得高。
func _wall_puppets() -> void:
	for side in [-1.0, 1.0]:
		for i in 11:
			var z := 6.0 - i * 2.4
			var bottom: float = 3.7 if side < 0.0 else 6.4
			_puppet(Vector3(side * 17.1, CEIL_Y - 0.15, z), bottom,
				90.0 if side < 0.0 else 270.0, float(i) * 2.3 + side * 5.0)


## 指挥台：圆形高台 + 前坡 + 四角烛台。领唱人 GLB 站在台上（hero 接入）。
func _dais() -> void:
	var at := Vector3(0, DAIS_H * 0.5, DAIS_Z)
	_piece("round", "ivory", at, Vector3(DAIS_R * 2.0, DAIS_H, DAIS_R * 2.0))
	_piece("round", "gold", Vector3(0, DAIS_H + 0.02, DAIS_Z), Vector3(DAIS_R * 2.0 + 0.3, 0.05, DAIS_R * 2.0 + 0.3))
	_piece("round", "ivory_dark", Vector3(0, 0.08, DAIS_Z), Vector3(DAIS_R * 2.0 + 0.8, 0.16, DAIS_R * 2.0 + 0.8))
	_solid(Vector3(0, DAIS_H * 0.5, DAIS_Z), Vector3(DAIS_R * 2.0, DAIS_H, DAIS_R * 2.0))
	# 前坡：南侧（+Z）不可见斜坡上台 + 3 级视觉踏步。
	# 正 pitch 才是"越往 −Z 越高"：−Z 端接到台面 0.5，+Z 端贴地。
	# （之前写成负 pitch，斜坡倒扣，玩家走到跟前是一堵 0.6 m 的隐形陡坎。）
	var front := DAIS_Z + DAIS_R
	for s in 3:
		var top: float = DAIS_H - (s + 1) * (DAIS_H / 3.0)
		var z := front + s * 0.5 + 0.25
		_piece("box", "plinth", Vector3(0, top - 0.05, z),
			Vector3(4.2, DAIS_H / 3.0, 0.5))
	var ramp_len := 1.6
	_solid(Vector3(0, DAIS_H * 0.5, front + ramp_len * 0.5),
		Vector3(4.2, 0.3, ramp_len), Vector3(rad_to_deg(atan(DAIS_H / ramp_len)), 0, 0))
	# 台面中心纹章疤：一小块 scarline 圆盘
	_piece("round", "scarline", Vector3(0, DAIS_H + 0.035, DAIS_Z), Vector3(2.2, 0.05, 2.2))
	# 四角烛台：烛台柱 + 金焰
	for k in 4:
		var a: float = TAU * float(k) / 4.0 + PI * 0.25
		var p := Vector3(cos(a) * 4.7, 0, DAIS_Z + sin(a) * 4.7)
		_piece("round", "ivory_dark", p + Vector3(0, 0.55, 0), Vector3(0.5, 1.1, 0.5))
		_piece("round", "ivory", p + Vector3(0, 1.16, 0), Vector3(0.66, 0.14, 0.66))
		_piece("jewel", "gold", p + Vector3(0, 1.32, 0), Vector3(0.22, 0.3, 0.22))
		_solid(p + Vector3(0, 0.6, 0), Vector3(0.5, 1.2, 0.5))


## 穹顶线架：全关的构图核心。中央枢纽 + 12 辐条 + 24 段外环，
## 4 根吊索挂到穹顶梁，4 根拉线斜下到指挥台边缘。
func _rig() -> void:
	var cy := RIG_Y
	var cz := RIG_Z
	# 穹顶梁：线架的悬挂点
	_piece("box", "beam", Vector3(0, CEIL_Y + 0.2, cz), Vector3(26.0, 0.3, 0.9))
	# 枢纽
	_piece("round", "rig", Vector3(0, cy, cz), Vector3(0.9, 0.5, 0.9))
	_piece("jewel", "scarline", Vector3(0, cy, cz), Vector3(0.30, 0.38, 0.30))
	for k in 12:
		var a: float = TAU * float(k) / 12.0
		# 辐条：从枢纽到外环（用 _string_piece 对齐任意方向，免得手算偏航）
		_string_piece(Vector3(cos(a) * 0.5, cy, cz + sin(a) * 0.5),
			Vector3(cos(a) * RIG_R, cy, cz + sin(a) * RIG_R), 0.11, "rig")
		# 外环：24 段弦线逼近圆
		var a2: float = TAU * (float(k) + 0.5) / 12.0
		var p1 := Vector3(cos(a) * RIG_R, cy, cz + sin(a) * RIG_R)
		var p2 := Vector3(cos(a2) * RIG_R, cy, cz + sin(a2) * RIG_R)
		_string_piece(p1, p2, 0.08, "rig")
		# 隔一根挂一根吊索（12 根中 6 根上到穹顶梁）
		if k % 2 == 0:
			_string_piece(Vector3(cos(a) * RIG_R, cy + 0.15, cz + sin(a) * RIG_R),
				Vector3(cos(a) * 6.0, CEIL_Y, cz + sin(a) * 6.0), 0.06, "thread")
		# 辐条外端向下拉线：接到 C 区两墙傀儡的上空（视觉上的"传导"）
		if k % 3 == 0:
			var drop_x := signf(cos(a)) * 17.0
			_string_piece(Vector3(cos(a) * RIG_R, cy - 0.1, cz + sin(a) * RIG_R),
				Vector3(drop_x, CEIL_Y - 0.2, cz + sin(a) * 9.0), 0.05)
	# 枢纽到指挥台的 4 根斜拉线
	for k in 4:
		var a: float = TAU * float(k) / 4.0 + PI * 0.25
		_string_piece(Vector3(cos(a) * (DAIS_R - 0.4), DAIS_H + 0.1, cz + sin(a) * (DAIS_R - 0.4)),
			Vector3(cos(a) * 0.5, cy - 0.3, cz + sin(a) * 0.5), 0.05)
	_solid(Vector3(0, cy, cz), Vector3(1.0, 0.5, 1.0))


func _string_frame(a: Vector3, b: Vector3, width: float, finish: String) -> void:
	_string_piece(a, b, width, finish)


func _macro_scars_c() -> void:
	_scar_strip([Vector3(-15.0, 0.03, 4.0), Vector3(-4.0, 0.03, -2.0),
		Vector3(6.0, 0.03, 1.0), Vector3(15.0, 0.03, -6.0)])
	_scar_strip([Vector3(-12.0, 0.03, -14.0), Vector3(-1.0, 0.03, -10.5),
		Vector3(10.0, 0.03, -13.0)])


# —— D 高廊（远侧 −X，Z +36…−16，抬升 3.6）——

func _galleries() -> void:
	# 廊板：跨 B 与 C 的远墙，座席排与穹庭傀儡的上方
	var slab_z := (Z_A_BACK + (-16.0)) * 0.5
	var slab_len := Z_A_BACK - (-16.0)
	_piece("box", "ivory", Vector3(-19.8, LOFT_Y - 0.225, slab_z), Vector3(4.0, 0.45, slab_len))
	_solid(Vector3(-19.8, LOFT_Y - 0.225, slab_z), Vector3(4.0, 0.45, slab_len))
	# 栏杆：立柱 + 扶手（与吊挂傀儡错开高度，不互相吃轮廓）
	var count := int(slab_len / 2.6)
	for i in count + 1:
		var z := Z_A_BACK - i * 2.6
		_piece("box", "ivory_dark", Vector3(-17.85, LOFT_Y + 0.45, z), Vector3(0.1, 0.9, 0.1))
	_piece("box", "ivory_dark", Vector3(-17.85, LOFT_Y + 0.92, slab_z), Vector3(0.09, 0.12, slab_len))
	# 廊下托架：每 7 m 一对牛腿，撑住廊板
	for i in 7:
		var z := 32.0 - i * 7.4
		_piece("box", "ivory_dark", Vector3(-19.0, 3.2, z), Vector3(2.6, 0.5, 0.8))
		_piece("box", "ivory_dark", Vector3(-20.6, 2.6, z), Vector3(0.5, 1.4, 0.7))


# —— E 疤窗后殿（Z −28…−48，台面 y 0.9）——

func _apse() -> void:
	# 台面 + 前沿
	_floor(Vector3(0, Y_APSE, (Z_APSE + Z_E_BACK) * 0.5), Vector2(HALF_E * 2.0, Z_APSE - Z_E_BACK))
	var front := Z_APSE
	# 平台沿口：三步台阶（视觉），斜坡碰撞在 C 平地一侧。
	# 正 pitch：−Z 端（台面）高 0.9，+Z 端贴 C 地面——之前负 pitch 是倒扣的，
	# 探针只传送了台面顶上，没走这段坡，所以漏掉了（实机"楼梯上不去"）。
	for s in 3:
		var top: float = Y_APSE - (s + 1) * 0.3
		_piece("box", "plinth", Vector3(0, top - 0.06, front + s * 1.0 + 0.5),
			Vector3(30.0, 0.3, 1.0))
	var ramp_len := 3.0
	_solid(Vector3(0, Y_APSE * 0.5, front + ramp_len * 0.5),
		Vector3(30.0, 0.4, ramp_len), Vector3(rad_to_deg(atan(Y_APSE / ramp_len)), 0, 0))
	# 台沿两侧封头
	for side in [-1.0, 1.0]:
		_piece("box", "plinth", Vector3(side * 16.6, Y_APSE * 0.5, front + 1.5),
			Vector3(2.8, Y_APSE, 3.0))
	# 侧墙（台上）
	_wall_z(-HALF_E, Z_E_BACK, Z_APSE, Y_APSE, 10.0)
	_wall_z(HALF_E, Z_E_BACK, Z_APSE, Y_APSE, 3.8)
	_apse_back_wall()
	_apse_stage()


## 疤窗：后墙被一道之字形裂口撕开，金光从缝里透进来。
## 后墙从台面 y 0.9 起砌；开口只有两个：之字疤缝（中轴）与出口门洞（x −12.5）。
## 每一带的墙体段手工做布尔减法，段与段不重叠（避免共面 Z-fighting）。
func _apse_back_wall() -> void:
	var z := Z_E_BACK
	# 各 y 带：疤缝中心/半宽（door x −14.1…−10.9 在 y 0.9…3.9 也要减掉）
	var bands := [
		{"y0": 0.9, "y1": 2.2, "cx": 0.0, "hw": 0.8, "door": true},
		{"y0": 2.2, "y1": 3.9, "cx": -1.0, "hw": 0.6, "door": true},
		{"y0": 3.9, "y1": 5.0, "cx": -1.0, "hw": 0.6, "door": false},
		{"y0": 5.0, "y1": 7.6, "cx": 0.8, "hw": 0.7, "door": false},
		{"y0": 7.6, "y1": 9.8, "cx": 0.0, "hw": 0.5, "door": false},
	]
	for b: Dictionary in bands:
		var y0: float = b["y0"]
		var y1: float = b["y1"]
		var cx: float = b["cx"]
		var hw: float = b["hw"]
		var door: bool = b["door"]
		# 门洞左段 [−18, −14.1]
		_wall_band(-HALF_E, -14.1, y0, y1, z)
		if door:
			# 门洞与疤缝之间：door 右沿 −10.9 → 疤缝左沿
			_wall_band(-10.9, cx - hw, y0, y1, z)
		else:
			# 第一个非门带正好是门楣位置：补上门楣段
			if y0 < 4.0:
				_wall_band(-14.1, -10.9, y0, y1, z)
			_wall_band(-10.9, cx - hw, y0, y1, z)
		# 疤缝右段
		_wall_band(cx + hw, HALF_E, y0, y1, z)
		# 裂口两侧的金边条（发光，从场内能看到缝的走向）
		for s in [-1.0, 1.0]:
			_piece("box", "gold", Vector3(cx + s * (hw + 0.07), (y0 + y1) * 0.5, z + 0.42),
				Vector3(0.14, y1 - y0, 0.14))
		# 缝体发光面：塞在开口里的金光板，让"光从缝里进来"成立
		_piece("box", "gold", Vector3(cx, (y0 + y1) * 0.5, z - 0.05),
			Vector3(hw * 2.0, (y1 - y0) * 0.94, 0.1))
	# 顶部封带
	_wall_band(-HALF_E, HALF_E, 9.8, 12.0, z)
	# 门楣金边
	_piece("box", "gold", Vector3(-12.5, 3.95, z + 0.42), Vector3(3.4, 0.14, 0.14))


## 后殿台面：投影台座 + 血肉墙焦点件 + 出口通道。
func _apse_stage() -> void:
	# 投影台座（GLB，hero 接入）所在的中轴小台
	_piece("round", "ivory_dark", Vector3(0, Y_APSE + 0.09, -42.0), Vector3(3.6, 0.18, 3.6))
	_solid(Vector3(0, Y_APSE + 0.09, -42.0), Vector3(3.6, 0.18, 3.6))
	# 出口通道
	for side in [-1.0, 1.0]:
		_wall_z(-12.5 + side * 1.9, Z_E_BACK - 3.4, Z_E_BACK, Y_APSE, 3.2, "wall", 0.6)
	_wall_x(Z_E_BACK - 3.4, -14.4, -10.6, Y_APSE, 3.2)
	_piece("box", "shadow", Vector3(-12.5, Y_APSE + 1.7, Z_E_BACK - 1.7), Vector3(3.8, 3.4, 3.4))
	_floor(Vector3(-12.5, Y_APSE, Z_E_BACK - 1.7), Vector2(3.8, 3.4), "floor")
	# 台面疤带：从疤窗下沿向台前延伸
	_scar_strip([Vector3(-2.5, Y_APSE + 0.03, -45.0), Vector3(1.5, Y_APSE + 0.03, -40.0),
		Vector3(-1.0, Y_APSE + 0.03, -34.0), Vector3(3.0, Y_APSE + 0.03, -30.0)])


# —— 背景 ——

func _background() -> void:
	var back := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(280.0, 120.0)
	back.mesh = quad
	back.material_override = palette["far"]
	back.position = Vector3(0, 34.0, -104.0)
	add_child(back)
	_add_exterior()


func _add_exterior() -> void:
	# 墙外场地台：近侧墙 3.5—4.2 m，越过墙顶要能看到"外面"，否则读成纸板
	_piece("box", "outside", Vector3(52.0, -0.6, -6.0), Vector3(68.0, 1.2, 160.0))
	_piece("box", "outside", Vector3(-52.0, -0.6, -6.0), Vector3(68.0, 1.2, 160.0))
	_piece("box", "outside", Vector3(0.0, -0.6, -92.0), Vector3(200.0, 1.2, 60.0))
	_piece("box", "outside", Vector3(0.0, -0.6, 58.0), Vector3(120.0, 1.0, 24.0))
	# 外场低矮岩堆：高度控制在 3—5 m
	for i in 12:
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := 36.0 - float(i / 2) * 13.0
		var x := side * (26.0 + fmod(float(i) * 4.1, 9.0))
		var h: float = 2.4 + fmod(float(i) * 1.7, 2.6)
		_piece("box", "outside", Vector3(x, -0.6 + h * 0.5, z),
			Vector3(5.0 + fmod(float(i), 3.0) * 2.0, h, 5.0 + fmod(float(i) * 1.9, 3.0)))
	# 后殿外的远山巨构：几块大体积，撑起疤窗上方的天际线
	for i in 5:
		var x := -44.0 + float(i) * 22.0
		_piece("box", "far", Vector3(x, 4.0, -86.0 - fmod(float(i) * 5.0, 12.0)),
			Vector3(14.0 + fmod(float(i) * 3.0, 6.0), 14.0 + fmod(float(i) * 4.0, 8.0), 10.0))


# —— 焦点件 ——

func _hero_props() -> void:
	if not hero_props:
		return
	var t0 := Time.get_ticks_msec()
	# 领唱人站在指挥台中央。先按"原点居中 1.9 m"给初值，再用实测 AABB 把
	# 脚底精确落到台面上——Mixamo 回件换成"脚底原点"或带骨骼的新件时不用改这里。
	var boss := GlbScene.place(self, MODEL_BOSS, Vector3(0, DAIS_H + 0.95, DAIS_Z), 180.0, 1.0)
	if boss != null:
		_ground_to(boss, DAIS_H)
		_silence_shadows(boss)
		_play_idle(boss)
	# 高廊阳台模块 ×4：沿远墙排开（原生 3(X)×4(Y)×6(Z)，转 90° 让栏杆朝场内）
	for i in 4:
		var loft := GlbScene.place(self, MODEL_LOFT, Vector3(-19.8, LOFT_Y, 29.0 - i * 6.0), 90.0, 1.0)
		if loft != null:
			_silence_shadows(loft)
	# 悬挂圣徒铁笼 ×2：中殿两笼，呼应第 5 关（x / 底高 / z / 偏航）
	for cfg: Array in [[-12.5, 5.7, 24.0, 25.0], [12.5, 5.9, 15.0, -20.0]]:
		var cage_x: float = cfg[0]
		var cage_y: float = cfg[1]
		var cage_z: float = cfg[2]
		var cage := GlbScene.place(self, MODEL_CAGE, Vector3(cage_x, cage_y, cage_z), cfg[3], 1.5)
		if cage != null:
			_silence_shadows(cage)
			# 笼顶吊链：从笼顶到穹顶梁
			var top_y: float = cage_y + 3.5 * 1.5
			_string_piece(Vector3(cage_x, top_y, cage_z), Vector3(cage_x, CEIL_Y + 0.2, cage_z), 0.07, "iron")
	# 巨神血肉墙 ×2：疤窗两翼（×8 → 5.3 m 高），两件同用 yaw 90 让脉管纹
	# 正面朝向机位。不能挡住 x −12.5 的出口门洞，所以收在 ±7.2。
	for side in [-1.0, 1.0]:
		var flesh := GlbScene.place(self, MODEL_FLESH, Vector3(side * 7.2, Y_APSE, -45.6),
			90.0, 8.0)
		if flesh != null:
			_silence_shadows(flesh)
	# 外角两根高柱：填补血肉墙让出的角，也给疤窗立框
	for side in [-1.0, 1.0]:
		var px: float = side * 15.2
		_piece("round", "ivory", Vector3(px, Y_APSE + 3.5, -45.0), Vector3(1.6, 7.0, 1.6))
		_piece("box", "ivory_dark", Vector3(px, Y_APSE + 7.1, -45.0), Vector3(2.0, 0.4, 2.0))
		_piece("box", "scarline", Vector3(px - side * 0.82, Y_APSE + 3.4, -45.0),
			Vector3(0.08, 3.6, 0.3))
		_solid(Vector3(px, Y_APSE + 3.5, -45.0), Vector3(1.6, 7.0, 1.6))
	# 大理石台座：塞维林投影的落点（原生 min_y −0.288，×2.4 后抬 0.69）
	var plinth := GlbScene.place(self, MODEL_PLINTH, Vector3(0, Y_APSE + 0.69, -42.0), 0.0, 2.4)
	if plinth != null:
		_silence_shadows(plinth)
	# 塞维林投影：半透明加色投影材质覆盖所有网格。
	# 底模实测 2.0 m 高、原点在脚底（min_y −0.02），×1.25 → 2.5 m，悬在台座上 3 cm。
	var proj := GlbScene.place(self, MODEL_PROJ, Vector3(0, Y_APSE + 0.72, -42.0), 180.0, 1.25)
	if proj != null:
		_apply_projection(proj)
	print("SCAR CHOIR hero props %.0f ms" % float(Time.get_ticks_msec() - t0))


## 把节点沿 Y 平移，让实测 AABB 的最低点正好落在 floor_y 上。
## GLB 原点约定不一（居中 / 脚底），换源件后不用手调 offset。
func _ground_to(node: Node3D, floor_y: float) -> void:
	var aabb := _merged_aabb(node)
	if aabb.size == Vector3.ZERO:
		return
	node.position.y += floor_y - aabb.position.y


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


## Mixamo 回件后 GLB 自带 AnimationPlayer：优先播 "idle"/"Idle"，
## 没有名字匹配就播第一段，循环播放。现在（无骨骼）静默跳过。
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


func _apply_projection(node: Node) -> void:
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		mi.material_override = _proj_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var root := node as GeometryInstance3D
	if root != null:
		root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _silence_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_silence_shadows(child)


func _lights() -> void:
	# 主光：疤窗方向的金光（从后殿上空打进来），补一场冷光反打
	var shaft := OmniLight3D.new()
	shaft.name = "ShaftTop"
	shaft.position = Vector3(0, 12.5, -44.0)
	shaft.light_color = Color("#ffd9a0")
	shaft.light_energy = 16.0
	shaft.omni_range = 32.0
	add_child(shaft)

	# 中殿冷光：座席排需要侧向光才读得出层次
	for at in [Vector3(-10.0, 9.5, 30.0), Vector3(10.0, 9.5, 30.0),
			Vector3(-10.0, 9.5, 15.0), Vector3(10.0, 9.5, 15.0)]:
		var fill := OmniLight3D.new()
		fill.name = "NaveFill"
		fill.position = at
		fill.light_color = Color("#c9d4da")
		fill.light_energy = 4.5
		fill.omni_range = 16.0
		add_child(fill)

	# A 厅门灯
	var lamp := OmniLight3D.new()
	lamp.name = "GateLamp"
	lamp.position = Vector3(0, 5.0, 42.0)
	lamp.light_color = Color("#ffcf9a")
	lamp.light_energy = 7.0
	lamp.omni_range = 13.0
	add_child(lamp)

	# 穹庭四盏脉动灯：指挥台四角（与 _process 的 Pulse 同步）
	for at in [Vector3(-6.5, 6.5, DAIS_Z + 5.5), Vector3(6.5, 6.5, DAIS_Z + 5.5),
			Vector3(-6.5, 6.5, DAIS_Z - 5.5), Vector3(6.5, 6.5, DAIS_Z - 5.5)]:
		var pulse := OmniLight3D.new()
		pulse.name = "PulseC"
		pulse.position = at
		pulse.light_color = Color("#ff7a58")
		pulse.light_energy = 1.0
		pulse.omni_range = 9.0
		add_child(pulse)

	# 线架枢纽灯：冷白，让"线架"在穹顶下读得出来
	var hub := OmniLight3D.new()
	hub.name = "RigHub"
	hub.position = Vector3(0, RIG_Y + 1.2, RIG_Z)
	hub.light_color = Color("#dfe6ea")
	hub.light_energy = 6.0
	hub.omni_range = 14.0
	add_child(hub)

	# 后殿疤窗金光：从缝里透出来照亮台面
	for at in [Vector3(-3.5, 6.0, -45.5), Vector3(3.5, 6.0, -45.5)]:
		var glow := OmniLight3D.new()
		glow.name = "ApseGlow"
		glow.position = at
		glow.light_color = Color("#ffca8a")
		glow.light_energy = 6.0
		glow.omni_range = 13.0
		add_child(glow)

	# 通道灯
	var door := OmniLight3D.new()
	door.name = "DoorGlow"
	door.position = Vector3(-12.5, Y_APSE + 2.4, Z_E_BACK - 1.2)
	door.light_color = Color("#ffb98a")
	door.light_energy = 4.0
	door.omni_range = 8.0
	add_child(door)


func _exit_gate() -> void:
	var gate := Area3D.new()
	_gate_node = gate
	gate.name = "ExitGate"
	gate.position = Vector3(-12.5, Y_APSE + 1.2, Z_E_BACK - 2.4)
	gate.set_script(preload("res://scripts/levels/exit_gate.gd"))
	gate.set("level_index", 11)
	gate.set("scene_title", "疤之唱诗班")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 2.4, 1.6)
	shape.shape = box
	gate.add_child(shape)
	add_child(gate)
	# 演示波清完之前出口不响应（完整 Boss 战另起任务）。
	gate.set("monitoring", false)


# —— 演示波次（渲染验收用；完整战斗设计另起任务） ——

func _combat() -> void:
	_runner = Runner.new()
	_runner.name = "Encounters"
	add_child(_runner)
	var player := get_node_or_null("Player") as Node3D
	_runner.setup(player, 11)
	_runner.add_checkpoint(Vector3(0, 0.06, 5.0), Vector3(28, 4, 3))
	_runner.encounter_cleared.connect(_on_encounter_cleared)

	_runner.add_encounter({
		"id": "c",
		"trigger": {"center": Vector3(0, 2.0, 2.0), "size": Vector3(30, 6, 4)},
		"waves": [{
			"kinds": ["grunt", "grunt", "grunt", "grunt", "shooter"],
			"spawns": [
				Vector3(-8.0, 0.0, -2.0), Vector3(8.0, 0.0, -2.0),
				Vector3(-11.0, 0.0, -9.0), Vector3(11.0, 0.0, -9.0),
				Vector3(0.0, 0.0, -13.5),
			],
		}],
	})


func _on_encounter_cleared(id: String) -> void:
	if id != "c" or _gate_node == null:
		return
	_e_cleared = true
	if not bool(_gate_node.get("monitoring")):
		_gate_node.set("monitoring", true)
		if palette.has("gold"):
			(palette["gold"] as StandardMaterial3D).emission_energy_multiplier = 1.3
