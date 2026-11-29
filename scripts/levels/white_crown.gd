extends Node3D
## 第 10 关：白冕殿 —— P0 灰盒（设计见 docs/30）
##
## Z 轴自上而下：A 雪庭(+26…+14, 30 宽) → B 殿廊(+14…−6, 24 宽, 列柱) →
## C 主殿(−6…−30, 30 宽, 台阶抬升 0.4)。总纵深 52 m + 前庭，可走约 1,900 ㎡。
##
## P0 约定（第 4/6/8 关踩过的坑直接照做）：
## 1. 视觉台阶不做碰撞，整段用不可见斜坡当可行走面，斜坡两端严格齐平。
## 2. 近侧墙矮（3.4—3.6 m）、远侧墙高（6—9 m）——正交下近高墙按 h/tan(38°)
##    盖住身后的地面。
## 3. 鹿像/王座/神殿全部占位（柱体/盒体），P2 换 GLB。

@export var graybox := false
## P1 接战斗后默认 true；走查时关掉。
@export var combat_enabled := false

const STONE := preload("res://assets/materials/stone_crack_albedo.png")
const STONE_NORMAL := preload("res://assets/materials/stone_crack_normal.png")
const PLASTER := preload("res://assets/materials/plaster_albedo.png")
const PLASTER_NORMAL := preload("res://assets/materials/plaster_normal.png")
const SNOW_SHADER := preload("res://assets/materials/village_snow.gdshader")

# —— 分区尺寸 ——
const HALF_A := 15.0
const HALF_B := 12.0
const HALF_C := 15.0
const Z_A_FRONT := 26.0
const Z_A_BACK := 14.0
const Z_B_BACK := -6.0
const Z_C_BACK := -30.0
const Y_C := 0.4
const STEP_RISE := 0.2
const DOOR_HALF := 3.0

const ORTHO := 16.0

var palette := {}
var shapes := {}
var batches := {}


func get_floor_number() -> int:
	return 10


func get_level_title() -> String:
	return "第 10 层 · 白冕殿"


func get_objective_hint() -> String:
	return "神战赫恩 · 可停手可弑神"


func _ready() -> void:
	add_to_group(&"dungeon")
	var rig := get_node_or_null("CameraRig")
	if rig != null:
		rig.set("ortho_override", ORTHO)
		rig.rotation_degrees = Vector3(-38, 18, 0)

	shapes = {"box": BoxMesh.new(), "column": CylinderMesh.new()}
	var col := shapes["column"] as CylinderMesh
	col.top_radius = 1.0
	col.bottom_radius = 1.0
	col.height = 1.0
	col.radial_segments = 14

	_materials()
	_grounds()
	_walls()
	_colonnade()
	_placeholder_monuments()
	_lights()
	_exit_gate()
	_flush()


# —— 材质 ——

func _materials() -> void:
	# 雪庭：村雪着色器，base_color 换成冷灰石——朝上的面自动盖雪。
	var snow := ShaderMaterial.new()
	snow.shader = SNOW_SHADER
	snow.set_shader_parameter("base_color", Color("#343947"))
	palette["snow"] = snow
	# 殿内白石地面：比 L6 的 slate 亮两档，托玩家剪影。
	palette["pavement"] = _standard("pavement", "#d5d0de", STONE, STONE_NORMAL, 0.62)
	# 台阶踏面比地面再亮一档
	palette["step"] = _standard("step", "#eae4f0", STONE, STONE_NORMAL, 0.6)
	palette["riser"] = _standard("riser", "#3a3540", null, null, 1.0)
	# 白石墙：plaster 三平面，冷白偏紫
	palette["chalk"] = _standard("chalk", "#e3dced", PLASTER, PLASTER_NORMAL, 0.72)
	# 暖内壁（烛光侧的墙裙）
	palette["warm"] = _standard("warm", "#c9b8a8", PLASTER, PLASTER_NORMAL, 0.8)
	palette["riser"].cull_mode = BaseMaterial3D.CULL_DISABLED
	palette["dark"] = _standard("dark", "#191a22", null, null, 1.0)


func _standard(key: String, color: String, texture: Texture2D, normal: Texture2D,
		roughness := 0.9, uv_scale := 0.4) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.roughness = roughness
	if texture != null:
		mat.albedo_texture = texture
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE * uv_scale
	if normal != null:
		mat.normal_enabled = true
		mat.normal_texture = normal
		mat.normal_scale = 0.7
	palette[key] = mat
	return mat


# —— 地面 ——

func _grounds() -> void:
	_floor_quad(Vector3(0, 0.0, (Z_A_FRONT + Z_A_BACK) * 0.5),
		Vector2(HALF_A * 2.0, Z_A_FRONT - Z_A_BACK), "snow")
	# 雪庭外的三向雪坡：近侧护墙矮，越过墙顶要看到雪原，不能是黑底
	_floor_quad(Vector3(0, -0.05, Z_A_FRONT + 7.0), Vector2(64.0, 16.0), "snow")
	_floor_quad(Vector3(21.0, -0.05, 20.0), Vector2(14.0, 14.0), "snow")
	_floor_quad(Vector3(-21.0, -0.05, 20.0), Vector2(14.0, 14.0), "snow")
	# 殿廊/主殿近侧的殿外雪原：近墙只有 3.4—3.6 m，越过墙顶的视野必须落在雪上
	_floor_quad(Vector3(21.0, -0.05, 4.0), Vector2(14.0, 48.0), "snow")
	_floor_quad(Vector3(-21.0, -0.05, 4.0), Vector2(14.0, 48.0), "snow")
	# 殿廊 + 主殿的石面
	_floor_quad(Vector3(0, 0.0, (Z_A_BACK + Z_B_BACK) * 0.5),
		Vector2(HALF_B * 2.0, Z_A_BACK - Z_B_BACK), "pavement")
	_floor_quad(Vector3(0, Y_C, (Z_B_BACK + Z_C_BACK) * 0.5),
		Vector2(HALF_C * 2.0, Z_B_BACK - Z_C_BACK), "pavement")
	_solid(Vector3(0, Y_C - 0.25, (Z_B_BACK + Z_C_BACK) * 0.5),
		Vector3(HALF_C * 2.0, 0.5, Z_B_BACK - Z_C_BACK))
	_solid(Vector3(0, -0.25, (Z_A_BACK + Z_B_BACK) * 0.5),
		Vector3(HALF_B * 2.0, 0.5, Z_A_BACK - Z_B_BACK))
	_solid(Vector3(0, -0.25, (Z_A_FRONT + Z_A_BACK) * 0.5),
		Vector3(HALF_A * 2.0, 0.5, Z_A_FRONT - Z_A_BACK))


## 雪地用的贴地 quad（无碰撞时是装饰，主地面单独 _solid）
func _floor_quad(at: Vector3, size: Vector2, finish: String) -> void:
	var inst := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = size
	inst.mesh = surface
	inst.material_override = palette[finish]
	inst.position = at
	add_child(inst)


# —— 墙（近矮远高） ——

func _walls() -> void:
	# A 雪庭：殿前墙（玩家背后，可以高——它是"来路"的立面）
	_wall_x(Z_A_FRONT, -HALF_A, HALF_A, 0.0, 6.0)
	_wall_z(HALF_A, Z_A_BACK, Z_A_FRONT, 0.0, 3.6)
	_wall_z(-HALF_A, Z_A_BACK, Z_A_FRONT, 0.0, 6.0)
	# 殿门立面（z 14，中央 6 m 门洞）：白石门框 + 檐口，读作"进殿"
	_wall_x(Z_A_BACK, -HALF_A, -DOOR_HALF, 0.0, 7.0)
	_wall_x(Z_A_BACK, DOOR_HALF, HALF_A, 0.0, 7.0)
	_piece("box", "chalk", Vector3(0, 6.0, Z_A_BACK), Vector3(DOOR_HALF * 2.0, 1.6, 0.9))
	_solid(Vector3(0, 6.0, Z_A_BACK), Vector3(DOOR_HALF * 2.0, 1.6, 0.9))
	# B 殿廊：近矮远高
	_wall_z(HALF_B, Z_B_BACK, Z_A_BACK, 0.0, 3.4)
	_wall_z(-HALF_B, Z_B_BACK, Z_A_BACK, 0.0, 7.0)
	# B→C 分隔墙：中央 6 m 门洞 + 檐口，台阶从洞里下去
	_wall_x(Z_B_BACK, -HALF_B, -DOOR_HALF, 0.0, 5.0)
	_wall_x(Z_B_BACK, DOOR_HALF, HALF_B, 0.0, 5.0)
	_piece("box", "chalk", Vector3(0, 4.2, Z_B_BACK), Vector3(DOOR_HALF * 2.0, 1.4, 0.9))
	_solid(Vector3(0, 4.2, Z_B_BACK), Vector3(DOOR_HALF * 2.0, 1.4, 0.9))
	# C 主殿：近矮远高；远墙留给 P2 的神殿原件端景（先整面 chalk）
	_wall_z(HALF_C, Z_C_BACK, Z_B_BACK, Y_C, 3.6)
	_wall_z(-HALF_C, Z_C_BACK, Z_B_BACK, Y_C, 9.0)
	_wall_x(Z_C_BACK, -HALF_C, -2.2, Y_C, 9.0)
	_wall_x(Z_C_BACK, 2.2, HALF_C, Y_C, 9.0)
	_piece("box", "chalk", Vector3(0, Y_C + 5.4, Z_C_BACK), Vector3(5.0, 2.4, 0.9))
	_solid(Vector3(0, Y_C + 5.4, Z_C_BACK), Vector3(5.0, 2.4, 0.9))
	# 洞里两级台阶（视觉）+ 不可见斜坡（唯一可行走面，两端严格齐平）
	for s in 2:
		var top := Y_C - float(s + 1) * STEP_RISE
		_piece("box", "step", Vector3(0, top - 0.1, Z_B_BACK - 0.4 - float(s) * 0.8),
			Vector3(DOOR_HALF * 2.0 - 0.6, 0.2, 0.8))
		_piece("box", "riser", Vector3(0, top + 0.005, Z_B_BACK - 0.4 - float(s) * 0.8 + 0.36),
			Vector3(DOOR_HALF * 2.0 - 0.6, 0.02, 0.12))
	_solid(Vector3(0, Y_C * 0.5 - 0.1, Z_B_BACK - 0.8),
		Vector3(DOOR_HALF * 2.0, 0.4, 1.7),
		Vector3(-rad_to_deg(atan(Y_C / 1.6)), 0, 0))


func _wall_x(z: float, x0: float, x1: float, y_base: float, height: float) -> void:
	var mid: float = (x0 + x1) * 0.5
	var length: float = absf(x1 - x0)
	if length < 0.05:
		return
	_piece("box", "chalk", Vector3(mid, y_base + height * 0.5, z),
		Vector3(length, height, 0.8))
	_solid(Vector3(mid, y_base + height * 0.5, z), Vector3(length, height, 0.9))


func _wall_z(x: float, z0: float, z1: float, y_base: float, height: float) -> void:
	var mid: float = (z0 + z1) * 0.5
	var length: float = absf(z1 - z0)
	_piece("box", "chalk", Vector3(x, y_base + height * 0.5, mid),
		Vector3(0.8, height, length))
	_solid(Vector3(x, y_base + height * 0.5, mid), Vector3(0.9, height, length))


# —— 列柱与碑像 ——

func _colonnade() -> void:
	# 殿廊两列：柱身 + 柱础 + 柱头；近侧 5 根挡不了地面（细柱投影已关）
	for i in 5:
		var z: float = 10.0 - float(i) * 3.5
		for side: float in [-1.0, 1.0]:
			var x: float = side * 9.0
			_piece("column", "chalk", Vector3(x, 3.4, z), Vector3(1.5, 6.8, 1.5))
			_piece("box", "chalk", Vector3(x, 0.25, z), Vector3(2.0, 0.5, 2.0))
			_piece("box", "chalk", Vector3(x, 7.0, z), Vector3(2.0, 0.4, 2.0))
	# 柱廊顶的横梁：把两侧柱子连成"廊"，俯视下读出进深
	for side in [-1.0, 1.0]:
		_piece("box", "chalk", Vector3(side * 9.0, 7.3, (Z_A_BACK + Z_B_BACK) * 0.5),
			Vector3(1.4, 0.6, Z_A_BACK - Z_B_BACK))


func _placeholder_monuments() -> void:
	# 鹿像占位（P2 换 Statue_Stag GLB）：A 雪庭 4 尊对称 + 主殿阶前 2 尊大像
	for at: Vector3 in [Vector3(-9, 0, 24.5), Vector3(9, 0, 24.5),
			Vector3(-9, 0, 20.5), Vector3(9, 0, 20.5)]:
		_piece("column", "chalk", Vector3(at.x, 1.1, at.z), Vector3(0.9, 2.2, 0.9))
		_piece("box", "chalk", Vector3(at.x, 0.2, at.z), Vector3(1.4, 0.4, 1.4))
	for at: Vector3 in [Vector3(-4, Y_C, -26.5), Vector3(4, Y_C, -26.5)]:
		_piece("column", "chalk", Vector3(at.x, Y_C + 1.75, at.z), Vector3(1.2, 3.5, 1.2))
		_piece("box", "chalk", Vector3(at.x, Y_C + 0.2, at.z), Vector3(1.8, 0.4, 1.8))
	# 王座占位（P2 换 Throne GLB + 鹿角靠背程序化叠加件）
	_piece("box", "chalk", Vector3(0, Y_C + 0.9, -28.4), Vector3(1.7, 1.8, 1.0))
	_piece("box", "chalk", Vector3(0, Y_C + 2.0, -28.7), Vector3(1.7, 1.6, 0.5))
	_solid(Vector3(0, Y_C + 1.0, -28.5), Vector3(2.0, 2.4, 1.2))


# —— 灯（2 方向 + 5 omni） ——

func _lights() -> void:
	# 雪光：冷、高仰角、投长影，雪庭的体量全靠它
	var snow := DirectionalLight3D.new()
	snow.name = "SnowKey"
	snow.rotation_degrees = Vector3(-46, -32, 0)
	snow.light_color = Color("#e8eef6")
	snow.light_energy = 1.0
	snow.shadow_enabled = true
	snow.shadow_blur = 1.4
	snow.directional_shadow_max_distance = 90.0
	add_child(snow)
	# 殿内暖光：从殿深处（−z 高处）照回来，照亮镜头看得见的 +x/+z 面
	var hall := DirectionalLight3D.new()
	hall.name = "HallWarm"
	hall.rotation_degrees = Vector3(40, 160, 0)
	hall.light_color = Color("#ffe3bd")
	hall.light_energy = 0.32
	hall.shadow_enabled = false
	add_child(hall)

	_omni("CourtFill", Vector3(0, 5.0, 20.0), Color("#b9c6d8"), 6.0, 14.0)
	_omni("NaveFill", Vector3(0, 4.5, 4.0), Color("#ffe0b8"), 5.0, 13.0)
	_omni("SanctumFill", Vector3(0, 6.0, -16.0), Color("#ffe0b8"), 6.0, 16.0)
	_omni("ThroneGlow", Vector3(0, Y_C + 2.5, -27.5), Color("#ffd9a8"), 3.0, 7.0)
	_omni("DoorTeal", Vector3(0, Y_C + 2.0, -29.0), Color("#9fd8c8"), 2.5, 6.0)


func _omni(name_: String, at: Vector3, color: Color, energy: float, range_: float) -> void:
	var light := OmniLight3D.new()
	light.name = name_
	light.position = at
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_
	add_child(light)


func _exit_gate() -> void:
	var gate := Area3D.new()
	gate.name = "ExitGate"
	gate.position = Vector3(0, Y_C + 1.0, Z_C_BACK - 1.6)
	gate.set_script(preload("res://scripts/levels/exit_gate.gd"))
	gate.set("level_index", 9)
	gate.set("scene_title", "白冕殿")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.6, 2.4, 1.6)
	shape.shape = box
	gate.add_child(shape)
	add_child(gate)
	# 神战未结算前出口锁着（P1 由停手/弑神分支打开）
	gate.set("monitoring", false)


# —— 批处理 ——

func _piece(kind: String, finish: String, at: Vector3, size: Vector3) -> void:
	var key := kind + "/" + finish
	if not batches.has(key):
		batches[key] = []
	batches[key].append(Transform3D(Basis.IDENTITY.scaled(size), at))


func _flush() -> void:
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
		if parts[0] == "column":
			# 细柱在正交下会打出黑条纹（L6 的教训）
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		instances += transforms.size()
	print("WHITE CROWN batches=", batches.size(), " instances=", instances)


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
