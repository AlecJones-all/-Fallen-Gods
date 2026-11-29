extends Node3D
## 第 6 关：根须阶梯 —— P0 灰盒
##
## Z 轴自上而下：A 落口厅(+46…+36, y 9.6) → B 大阶梯(+36…+8, 降 9.6) →
## C 肋骨中庭(+8…−16) → D 脉管回廊(−16…−34) → E 心室门厅(−34…−46, y −1.6)。
## 总长 92 m、最宽 36 m、可走约 2,536 ㎡。
##
## 两条 P0 约定（P1 会替换）：
## 1. 视觉踏步**不做碰撞**，整段台阶用一条不可见斜坡当可行走面。CharacterBody3D 没有抬阶
##    逻辑（`enemy.gd` / `player.gd` 都是 `move_and_slide` + 重力），0.3 m 踏步会直接挡住单位。
## 2. 中庭塌坑用"根须膜"封住：同高度碰撞 + 半透明面。P1 换成掉落伤害 + 边缘回弹。
##
## 美术件全部是程序化批处理；第 6 关三件百万面 GLB 留到 P2，只当焦点件。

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
const BLOOD := preload("res://assets/materials/blood_dry_albedo.png")
const IRON := preload("res://assets/materials/iron_rust_albedo.png")
## 用 preload 而不是 class_name：本机编辑器导入队列不工作，全局类缓存不会更新。
const Runner := preload("res://scripts/levels/encounter_runner.gd")
const Breakable := preload("res://scripts/levels/breakable.gd")

# —— 渲染 P2：着色器 ——
const FLOOR_SHADER := preload("res://assets/materials/root_stair_floor.gdshader")
const WALL_SHADER := preload("res://assets/materials/root_stair_wall.gdshader")
const VEINS_SHADER := preload("res://assets/materials/root_stair_veins.gdshader")
const SHAFT_SHADER := preload("res://assets/materials/root_stair_shaft.gdshader")
const FAR_SHADER := preload("res://assets/materials/root_stair_far.gdshader")
const GlbScene := preload("res://scripts/art/glb_scene.gd")
const ARCH_GLB := "res://art/environments/根须阶梯/根须缠绕件-拱门台阶.glb"
const FLESH_GLB := "res://art/environments/根须阶梯/巨神血肉墙.glb"
const CAGE_GLB := "res://art/environments/白洗礼拜堂/悬挂圣徒铁笼-游戏.glb"

# —— 分区尺寸 ——
const HALF_A := 10.0
const HALF_B := 13.0
const HALF_C := 18.0
const HALF_D := 12.0
const HALF_E := 13.0
const Z_A_FRONT := 46.0
const Z_A_BACK := 36.0
const Z_B_BACK := 8.0
const Z_C_BACK := -16.0
const Z_D_BACK := -34.0
const Z_E_BACK := -46.0
const Y_A := 9.6
const Y_C := 0.0
const Y_E := -1.6

# —— 阶梯：8 跑 × (1.5 平台 + 4 × 0.5 踏步)，每跑降 1.2 ——
const RUNS := 8
const RUN_DEPTH := 3.5
const PLATFORM_DEPTH := 1.5
const STEPS_PER_RUN := 4
const STEP_DEPTH := 0.5
const RISER := 0.3
## 24 m 宽踏步 + 两侧各 0.55 m 护墙，正好填到 ±12.55 的梯井内壁。
const STAIR_HALF := 12.0

# —— 中庭塌坑 ——
const PIT_HALF_X := 7.0
const PIT_Z0 := -7.5
const PIT_Z1 := -0.5
const PIT_DEPTH := 6.0

# —— 回廊 ——
const CORRIDOR_INNER_X := 4.0
const LINK_Z := [-20.0, -29.0]

const ORTHO := 20.0

var palette := {}
var shapes := {}
var batches := {}
var _clock := 0.0
var _runner: Node
var _gate_node: Area3D
var _pulse_mult := 1.0
var _player_node: Node3D
var _c_knots: Array[Node] = []
var _e_knots: Array[Node] = []
var _pulse_pause_until := 0.0
var _e_cleared := false
var _floor_mat: ShaderMaterial
var _membrane_mat: ShaderMaterial
var _flesh_mat: StandardMaterial3D


func _ready() -> void:
	var rig := get_node_or_null("CameraRig")
	if rig != null:
		rig.set("ortho_override", ORTHO)
		rig.rotation_degrees = Vector3(-40, 18, 0)

	var round_mesh := CylinderMesh.new()
	round_mesh.radial_segments = 20
	round_mesh.rings = 1
	round_mesh.height = 1.0
	var jewel := SphereMesh.new()
	jewel.radial_segments = 14
	jewel.rings = 8
	# 锥形段：顶端半径 1、底端 0.62，串起来就是一根自然收缩的根须。
	# 必须关掉两端封盖：每段一个圆盖会在地面留下"竹节"状的白环。
	var cone := CylinderMesh.new()
	cone.radial_segments = 12
	cone.rings = 1
	cone.height = 1.0
	cone.top_radius = 1.0
	cone.bottom_radius = 0.86
	# 顶端不封盖、且保持背面剔除：封盖是朝上的平面，在俯视下会被顶光照成一块白斑；
	# 不封盖时从管口看到的是"背后被剔除"的暗洞，反而像断口。
	cone.cap_top = false
	cone.cap_bottom = true
	shapes = {"box": BoxMesh.new(), "round": round_mesh, "jewel": jewel, "cone": cone}

	_materials()

	_floors()
	_stairs()
	_walls()
	_atrium()
	_corridors()
	_gate_hall()
	_background()
	_hero_props()
	_lights()
	_exit_gate()
	if combat_enabled:
		_combat()
	_pit_hazard()
	_flush_batches()


func _process(delta: float) -> void:
	_clock += delta
	# 心跳：每 12 s 一次，前 4 s 敌人提速 15%。只推速度，不改伤害。
	# 掐掉中庭的根结可以把心跳按住 20 s，这是全关唯一的"节奏控制权"。
	var paused := _clock < _pulse_pause_until
	var want_mult: float = 1.15 if (not paused and fmod(_clock, 12.0) < 4.0) else 1.0
	if not is_equal_approx(want_mult, _pulse_mult):
		_pulse_mult = want_mult
		if _runner != null:
			_runner.set_speed_multiplier(_pulse_mult)
	# 心跳：全场 12 s 一个周期，只影响发光与灯光，不扣血。
	var pulse := 0.5 + 0.5 * sin(_clock * TAU / 12.0)
	if _flesh_mat != null:
		_flesh_mat.emission_energy_multiplier = 0.06 + pulse * 0.14
	if _floor_mat != null:
		_floor_mat.set_shader_parameter("vein_glow", 0.05 + pulse * 0.11)
	if _membrane_mat != null:
		_membrane_mat.set_shader_parameter("glow", 0.10 + pulse * 0.20)
	if palette.has("ember"):
		(palette["ember"] as StandardMaterial3D).emission_energy_multiplier = 0.40 + pulse * 0.35
	for node in get_children():
		if node is OmniLight3D and node.name.begins_with("Pulse"):
			(node as OmniLight3D).light_energy = 0.55 + pulse * 1.05


## 材质分三类：① 世界坐标着色器（地面/墙），② 三平面贴图（石/骨/木/血），③ 纯色自发光（脉口）。
func _materials() -> void:
	_floor_mat = ShaderMaterial.new()
	_floor_mat.shader = FLOOR_SHADER
	_floor_mat.set_shader_parameter("stone_tex", STONE)
	_floor_mat.set_shader_parameter("stone_normal", STONE_NORMAL)
	_floor_mat.set_shader_parameter("vein_amount", 0.30)
	_floor_mat.set_shader_parameter("vein_color", Color("#ff6a4a"))
	palette["slate"] = _floor_mat

	var wall := ShaderMaterial.new()
	wall.shader = WALL_SHADER
	wall.set_shader_parameter("wall_tex", PLASTER)
	wall.set_shader_parameter("wall_normal", PLASTER_NORMAL)
	palette["chalk"] = wall

	# 台阶：不用错缝石板，避免 0.5 m 一踏出现半条缝。
	# 注意：`albedo_color` 是**乘在贴图上**的，贴图本身只有 0.3—0.6 的亮度，
	# 所以这里的颜色要按 "目标反照率 / 贴图平均亮度" 反推，否则整片会黑掉。
	_standard("step", "#7a756e", STONE, STONE_NORMAL, 0.7)
	_standard("nosing", "#8a8375", STONE, null, 0.6)
	_standard("apse", "#54504c", STONE, STONE_NORMAL, 0.8)
	_standard("bone", "#e8e3e0", BONE, null, 0.6)
	_standard("rib", "#b3a38f", BONE, null, 0.65)
	_standard("root", "#938d87", WOOD, null, 0.98)
	_standard("root_dark", "#8a817c", WOOD, null, 0.98)
	_standard("shadow", "#1a1817", null, null, 1.0)
	_standard("far", "#3a332e", STONE, null, 0.9)
	_standard("outside", "#6a5c50", STONE, STONE_NORMAL, 0.92)
	_standard("iron", "#b9b4ad", IRON, null, 0.55).metallic = 0.65
	_flesh_mat = _standard("flesh", "#ffbab3", BLOOD, null, 0.45, "#ff5a3c", 0.10)
	_standard("ember", "#ff6a4a", null, null, 0.5, "#ff6a4a", 0.55)
	_standard("cold", "#9fb6c4", null, null, 0.4, "#9fb6c4", 0.20)
	_standard("void", "#0b0809", null, null, 0.95)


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


func _piece_xf(kind: String, finish: String, xf: Transform3D) -> void:
	var key := kind + "/" + finish
	if not batches.has(key):
		batches[key] = []
	batches[key].append(xf)


## 一段锥形根须：a 在上（粗）、b 在下（细）。锥体网格顶端半径 1、底端 0.62，
## 段与段之间用 0.84 的收缩比接起来，整体就是一根自然变细的根。
func _root_segment(a: Vector3, b: Vector3, radius: float, finish := "root") -> void:
	var dir := a - b
	var length := dir.length()
	if length < 0.02:
		return
	var axis := dir / length
	var x := axis.cross(Vector3.UP)
	if x.length() < 0.01:
		x = axis.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(axis).normalized()
	_piece_xf("cone", finish, Transform3D(Basis(x * radius, axis * length, z * radius), (a + b) * 0.5))


## 一根带弯曲、逐段收缩的垂根。
func _root_strand(top: Vector3, bottom: Vector3, r_top: float, segments := 7,
		bend := 0.0, phase := 0.0, finish := "root", sag := 0.0) -> void:
	var span := bottom - top
	var side := Vector3(span.z, 0.0, -span.x)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var prev := top
	var r := r_top
	for i in segments:
		var t := (float(i) + 1.0) / float(segments)
		var p := top + span * t
		p += side * (sin(t * PI) * bend)
		p += Vector3(sin(t * 4.3 + phase), 0.0, cos(t * 3.1 + phase)) * bend * 0.35
		p.y -= sin(t * PI) * sag
		_root_segment(prev, p, r, finish)
		prev = p
		# 0.86 正好等于锥体网格自身的收缩比：段与段之间没有台阶，不会有"竹节"环。
		r *= 0.86


## 一簇垂根：count 根主根 + 1 根中段分叉。比起等径圆柱，"一簇"才是根须的读法。
func _root_bundle(top: Vector3, bottom: Vector3, r_top: float, count := 4, seed := 0.0) -> void:
	for i in count:
		var j := float(i)
		var off := Vector3(sin(seed + j * 2.1), 0.0, cos(seed * 1.7 + j * 2.6)) * (0.24 + 0.16 * j)
		var low := bottom + Vector3(sin(seed + j * 1.3) * 1.6, 0.0, cos(seed * 1.1 + j) * 1.6)
		_root_strand(top + off, low, r_top * (0.62 + 0.16 * j), 6, 0.45 + 0.18 * j, seed + j * 1.9)
		if i == 0:
			var mid := top.lerp(low, 0.58)
			var fork := low + Vector3(sin(seed) * 2.6, 1.6, cos(seed) * 2.6)
			_root_strand(mid, fork, r_top * 0.42, 4, 0.16, seed + 3.0)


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
		# 不投影的三类：根须（细柱会打出黑条纹）、远景（不需要）、
		# 台阶的沿口/接触影（1—2 cm 的薄片，投影只增加 draw call 不增加信息）。
		if parts[0] == "cone" or parts[1] in ["far", "outside", "nosing", "shadow"]:
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		instances += transforms.size()
	print("ROOT STAIR batches=", batches.size(), " instances=", instances)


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


func _floor(at: Vector3, size: Vector2, finish := "slate", collide := true) -> void:
	var inst := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = size
	inst.mesh = surface
	inst.material_override = palette[finish]
	inst.position = at
	add_child(inst)
	if collide:
		_solid(Vector3(at.x, at.y - 0.25, at.z), Vector3(size.x, 0.5, size.y))


# —— A 落口厅 / B 大阶梯 / C 中庭 / D 回廊 / E 门厅的地面 ——

func _floors() -> void:
	_floor(Vector3(0, Y_A, (Z_A_FRONT + Z_A_BACK) * 0.5), Vector2(HALF_A * 2.0, Z_A_FRONT - Z_A_BACK))
	# 中庭：绕开塌坑拼四块地板，洞才看得见。
	var north: float = (Z_B_BACK + PIT_Z1) * 0.5
	_floor(Vector3(0, Y_C, north), Vector2(HALF_C * 2.0, Z_B_BACK - PIT_Z1), "slate", false)
	var south: float = (PIT_Z0 + Z_C_BACK) * 0.5
	_floor(Vector3(0, Y_C, south), Vector2(HALF_C * 2.0, PIT_Z0 - Z_C_BACK), "slate", false)
	for side in [-1.0, 1.0]:
		_floor(Vector3(side * (PIT_HALF_X + HALF_C) * 0.5, Y_C, (PIT_Z0 + PIT_Z1) * 0.5),
			Vector2(HALF_C - PIT_HALF_X, PIT_Z1 - PIT_Z0), "slate", false)
	# 碰撞：塌坑位置必须真的是洞，绕开它铺四块；坑底再补一块兜底。
	_solid(Vector3(0, Y_C - 0.25, (Z_B_BACK + PIT_Z1) * 0.5),
		Vector3(HALF_C * 2.0, 0.5, Z_B_BACK - PIT_Z1))
	_solid(Vector3(0, Y_C - 0.25, (PIT_Z0 + Z_C_BACK) * 0.5),
		Vector3(HALF_C * 2.0, 0.5, PIT_Z0 - Z_C_BACK))
	for side in [-1.0, 1.0]:
		_solid(Vector3(side * (PIT_HALF_X + HALF_C) * 0.5, Y_C - 0.25, (PIT_Z0 + PIT_Z1) * 0.5),
			Vector3(HALF_C - PIT_HALF_X, 0.5, PIT_Z1 - PIT_Z0))
	_solid(Vector3(0, -PIT_DEPTH - 0.25, (PIT_Z0 + PIT_Z1) * 0.5),
		Vector3(PIT_HALF_X * 2.0, 0.5, PIT_Z1 - PIT_Z0))
	_floor(Vector3(0, Y_C, (Z_C_BACK + Z_D_BACK) * 0.5), Vector2(HALF_D * 2.0, Z_C_BACK - Z_D_BACK))
	_floor(Vector3(0, Y_E, (Z_D_BACK + Z_E_BACK) * 0.5), Vector2(HALF_E * 2.0, Z_D_BACK - Z_E_BACK))
	# 塌坑内的暗底与四壁：让洞看起来有深度，P0 不可进入。
	_floor(Vector3(0, -PIT_DEPTH, (PIT_Z0 + PIT_Z1) * 0.5), Vector2(PIT_HALF_X * 2.0, PIT_Z1 - PIT_Z0), "void", false)
	for side in [-1.0, 1.0]:
		_piece("box", "flesh", Vector3(side * PIT_HALF_X, -PIT_DEPTH * 0.5, (PIT_Z0 + PIT_Z1) * 0.5),
			Vector3(0.4, PIT_DEPTH, PIT_Z1 - PIT_Z0))
	_piece("box", "flesh", Vector3(0, -PIT_DEPTH * 0.5, PIT_Z0), Vector3(PIT_HALF_X * 2.0, PIT_DEPTH, 0.4))
	_piece("box", "flesh", Vector3(0, -PIT_DEPTH * 0.5, PIT_Z1), Vector3(PIT_HALF_X * 2.0, PIT_DEPTH, 0.4))


func _stairs() -> void:
	var run_len: float = Z_A_BACK - Z_B_BACK
	var drop: float = Y_A - Y_C
	# 视觉踏步：无碰撞，拼成 8 跑。
	for i in RUNS:
		var z_start: float = Z_A_BACK - i * RUN_DEPTH
		var y_top: float = Y_A - i * RISER * STEPS_PER_RUN
		_piece("box", "step", Vector3(0, y_top - 0.15, z_start - PLATFORM_DEPTH * 0.5),
			Vector3(STAIR_HALF * 2.0, 0.3, PLATFORM_DEPTH))
		# 平台前缘只留 6 cm 浅色沿口：原来 12 cm 的 rib 条在顶视下像一道白漆线。
		_piece("box", "nosing", Vector3(0, y_top + 0.006, z_start - PLATFORM_DEPTH + 0.03),
			Vector3(STAIR_HALF * 2.0 - 0.4, 0.012, 0.06))
		for s in STEPS_PER_RUN:
			var step_top: float = y_top - (s + 1) * RISER
			var z_centre: float = z_start - PLATFORM_DEPTH - STEP_DEPTH * (s + 0.5)
			_piece("box", "step", Vector3(0, step_top - 0.15, z_centre),
				Vector3(STAIR_HALF * 2.0, 0.3, STEP_DEPTH))
			# 踏面前沿：一条浅色沿口 + 一道近黑立面。两者一起才有"踏"的亮度台阶，
			# 只有暗面会糊成斜坡，只有浅线会像画了白漆。
			_piece("box", "nosing", Vector3(0, step_top + 0.010, z_centre - STEP_DEPTH * 0.5 + 0.03),
				Vector3(STAIR_HALF * 2.0 - 0.2, 0.020, 0.06))
			_piece("box", "shadow", Vector3(0, step_top - RISER * 0.5, z_centre - STEP_DEPTH * 0.5 - 0.03),
				Vector3(STAIR_HALF * 2.0 - 0.02, RISER - 0.02, 0.06))
			# 踏面后缘的接触影：40° 俯视下立面只有 0.23 m，单靠它读不出台阶，
			# 再加一条 0.12 m 的暗带把"级"加宽到 0.35 m 的视觉厚度。
			_piece("box", "shadow", Vector3(0, step_top + 0.004, z_centre + STEP_DEPTH * 0.5 - 0.03),
				Vector3(STAIR_HALF * 2.0 - 0.2, 0.008, 0.06))
		# 两侧护墙：填掉踏步端头的锯齿，也给"下行"一个可读的边界。
		for side in [-1.0, 1.0]:
			var at := Vector3(side * (STAIR_HALF + 0.28), y_top - 0.55, z_start - RUN_DEPTH * 0.5)
			_piece("box", "apse", at, Vector3(0.56, 1.35, RUN_DEPTH))
			_piece("box", "bone", at + Vector3(0, 0.73, 0), Vector3(0.66, 0.1, RUN_DEPTH))
			_solid(at + Vector3(0, 0.1, 0), Vector3(0.56, 1.35, RUN_DEPTH))
	# 不可见斜坡：唯一的可行走面（19°，低于 floor_max_angle 45°）。
	var pitch: float = -rad_to_deg(atan(drop / run_len))
	# 斜坡两端必须正好落在 (Z 36, y 9.6) 与 (Z 8, y 0)，多铺 0.4 m 会在顶端翘出
	# 0.27 m 的坎，单位就走不上上层地板。
	var span: float = sqrt(run_len * run_len + drop * drop)
	_solid(Vector3(0, (Y_A + Y_C) * 0.5 - 0.2, (Z_A_BACK + Z_B_BACK) * 0.5),
		Vector3(STAIR_HALF * 2.0, 0.4, span), Vector3(pitch, 0, 0))
	# 竖井壁：−X 侧 38 m 拉到井口，+X 侧只砌 4 m 护墙。
	# 正交机位固定在 (+X, +Z)，近侧高墙会按 h/tan(40°) 的比例盖住地面——近矮远高是硬规则。
	for side in [-1.0, 1.0]:
		var h: float = 38.0 if side < 0.0 else 4.0
		var base_y: float = 0.0
		var centre_y: float = base_y + h * 0.5
		_piece("box", "chalk", Vector3(side * HALF_B, centre_y, (Z_A_BACK + Z_B_BACK) * 0.5),
			Vector3(0.9, h, run_len))
		_solid(Vector3(side * HALF_B, centre_y, (Z_A_BACK + Z_B_BACK) * 0.5),
			Vector3(1.0, h, run_len))
		if side < 0.0:
			# 井口内收的第二层，制造"越往上越窄"
			_piece("box", "apse", Vector3(side * (HALF_B - 1.6), 26.0, (Z_A_BACK + Z_B_BACK) * 0.5),
				Vector3(0.9, 24.0, run_len))
	# 竖井垂根：12 簇，只挂在阶梯上半段（Z ≥ 27）。挂到下半段会正对中庭机位，
	# 在 40° 正交下变成一排挡住战场黑杆。
	for i in 8:
		# 只挂在两侧（中轴 12 m 留空），否则 24 根垂根会把整段阶梯挡成黑森林。
		var x: float = (-10.8 if i % 2 == 0 else 10.8) * (1.0 if i < 4 else 0.62)
		var z: float = Z_A_BACK - 3.0 - float(i % 4) * 5.5 - float(i / 4) * 2.8
		var local_y: float = Y_A - clampf((Z_A_BACK - z) / run_len, 0.0, 1.0) * drop
		var top_y: float = local_y + 17.0 + fmod(float(i) * 2.7, 8.0)
		var bottom_y: float = local_y + 4.4 + fmod(float(i) * 1.3, 2.2)
		_root_bundle(Vector3(x, top_y, z), Vector3(x, bottom_y, z),
			0.40 + fmod(float(i) * 0.07, 0.14), 5, float(i) * 1.7)


func _walls() -> void:
	# 墙体高度按"近矮远高"分配：−X / −Z 是远侧，可以高；+X / +Z 是近侧，压到 3.5—4 m。
	# A 落口厅
	_wall_z(-HALF_A, Z_A_BACK, Z_A_FRONT, Y_A, 9.0)
	_wall_z(HALF_A, Z_A_BACK, Z_A_FRONT, Y_A, 3.5)
	_wall_x(Z_A_FRONT, -HALF_A, HALF_A, Y_A, 3.5)
	# C 中庭
	_wall_z(-HALF_C, Z_C_BACK, Z_B_BACK, Y_C, 11.0)
	_wall_z(HALF_C, Z_C_BACK, Z_B_BACK, Y_C, 3.8)
	# B→C 肩墙（中庭比阶梯宽 5 m）：+Z 是近侧
	for side in [-1.0, 1.0]:
		_wall_x(Z_B_BACK, side * HALF_B, side * HALF_C, Y_C, 3.8 if side > 0.0 else 9.0)
	# C→D 肩墙：−Z 是远侧
	for side in [-1.0, 1.0]:
		_wall_x(Z_C_BACK, side * HALF_D, side * HALF_C, Y_C, 8.0)
	# D 回廊：外墙 + 两道内墙（Z −20 / −29 各留 2.4 m 横连口）
	_wall_z(-HALF_D, Z_D_BACK, Z_C_BACK, Y_C, 7.0)
	_wall_z(HALF_D, Z_D_BACK, Z_C_BACK, Y_C, 3.5)
	for inner in [-CORRIDOR_INNER_X, CORRIDOR_INNER_X]:
		var h: float = 3.0 if inner > 0.0 else 4.0
		_wall_z(inner, -18.8, Z_C_BACK, Y_C, h, "chalk", 0.9)
		_wall_z(inner, -27.8, -21.2, Y_C, h, "chalk", 0.9)
		_wall_z(inner, Z_D_BACK, -30.2, Y_C, h, "chalk", 0.9)
	# E 门厅
	_wall_z(-HALF_E, Z_E_BACK, Z_D_BACK, Y_E, 10.0)
	_wall_z(HALF_E, Z_E_BACK, Z_D_BACK, Y_E, 3.8)
	# D→E 的两侧封头（回廊比门厅窄 1 m）
	for side in [-1.0, 1.0]:
		_wall_x(Z_D_BACK, side * HALF_D, side * HALF_E, Y_E, 8.0)
	# D→E 的下行：4 m 跑、降 1.6 m（22°），踏步同样只做视觉
	for s in 4:
		var top: float = Y_C - (s + 1) * 0.4
		var z: float = Z_D_BACK - 0.5 - s * 1.0
		_piece("box", "slate", Vector3(0, top - 0.2, z), Vector3(HALF_E * 2.0, 0.4, 1.0))
	_solid(Vector3(0, (Y_C + Y_E) * 0.5 - 0.2, Z_D_BACK - 2.0),
		Vector3(HALF_E * 2.0, 0.4, 4.4), Vector3(-rad_to_deg(atan(1.6 / 4.0)), 0, 0))


func _wall_z(x: float, z0: float, z1: float, y_base: float, height: float,
		finish := "chalk", thickness := 0.8) -> void:
	var mid: float = (z0 + z1) * 0.5
	var length: float = absf(z1 - z0)
	_piece("box", finish, Vector3(x, y_base + height * 0.5, mid), Vector3(thickness, height, length))
	_solid(Vector3(x, y_base + height * 0.5, mid), Vector3(thickness + 0.1, height, length))


func _wall_x(z: float, x0: float, x1: float, y_base: float, height: float,
		finish := "chalk", thickness := 0.8) -> void:
	var mid: float = (x0 + x1) * 0.5
	var length: float = absf(x1 - x0)
	if length < 0.05:
		return
	_piece("box", finish, Vector3(mid, y_base + height * 0.5, z), Vector3(length, height, thickness))
	_solid(Vector3(mid, y_base + height * 0.5, z), Vector3(length, height, thickness + 0.1))


func _atrium() -> void:
	var pit_mid_z: float = (PIT_Z0 + PIT_Z1) * 0.5
	# 肋骨的画法：不做横跨场地的顶拱（正交相机会把整片战场盖住），
	# 改成两种——① 每侧 6 根"贴墙上升"的扶壁肋，只向场内凸 0.9 m；
	# ② 远端（Z −16）两道断口拱肋，从墙角拱起到 x ±3 就断，门洞正好从断口里露出来。
	for z_rib in [6.0, 2.0, -2.0, -6.0, -10.0, -14.0]:
		for side in [-1.0, 1.0]:
			if side > 0.0:
				continue
			var prev := Vector3.ZERO
			for i in 9:
				var t: float = float(i) / 8.0
				var x: float = side * (HALF_C - 0.9 * sin(t * PI * 0.5))
				var p := Vector3(x, 6.4 * (1.0 - cos(t * PI * 0.5)), z_rib)
				if i > 0:
					var mid := (prev + p) * 0.5
					var d := p - prev
					_piece("box", "rib", mid, Vector3(d.length() + 0.16, 0.6 - 0.08 * t, 0.74),
						atan2(d.y, d.x))
				prev = p
			# 肋根：贴地的加厚基座
			_piece("box", "root", Vector3(side * (HALF_C - 0.35), 0.22, z_rib), Vector3(1.5, 0.44, 1.1))
	# 远墙的横向肋带：把 11 m 高的暗墙分成几层，否则整面读成一块黑板
	for y in [3.0, 5.6, 8.2]:
		_piece("box", "rib", Vector3(-HALF_C + 0.1, y, (Z_B_BACK + Z_C_BACK) * 0.5),
			Vector3(0.5, 0.34, Z_B_BACK - Z_C_BACK))
	# 远墙的垂根：贴着墙往下爬，只在墙脚散开，不挡战场
	for i in 7:
		var x: float = -16.0 + i * 5.3
		var z: float = Z_C_BACK + 0.7
		_root_bundle(Vector3(x, 10.6, z), Vector3(x + sin(float(i)) * 0.8, 0.1, z + 0.5),
			0.30 + 0.05 * fmod(float(i), 3.0), 3, float(i) * 2.3)
	# 场内掩体：断口不平的骨柱 + 柱脚缠根。原来是白光圆柱加一个黑盖子，像路障。
	for at in [Vector2(-8.5, 3.5), Vector2(8.5, 3.5), Vector2(-8.5, -12.0), Vector2(8.5, -12.0)]:
		var base := Vector3(at.x, 0.0, at.y)
		_piece("round", "bone", base + Vector3(0, 1.55, 0), Vector3(1.42, 3.1, 1.42))
		_piece("round", "apse", base + Vector3(0.10, 3.16, -0.05), Vector3(1.24, 0.36, 1.24), 0.14)
		_piece("round", "rib", base + Vector3(0.02, 3.30, 0.02), Vector3(1.02, 0.16, 1.02), -0.08)
		_piece("round", "root", base + Vector3(0, 0.20, 0), Vector3(1.85, 0.40, 1.85))
		for k in 3:
			var a: float = TAU * float(k) / 3.0 + at.x
			_root_strand(base + Vector3(cos(a) * 0.55, 1.15, sin(a) * 0.55),
				base + Vector3(cos(a) * 1.95, 0.05, sin(a) * 1.95), 0.19, 5, 0.10, a)
	# 中轴走道：塌坑南北各一段，别盖住坑口
	_piece("box", "apse", Vector3(0, 0.02, (Z_B_BACK + PIT_Z1) * 0.5),
		Vector3(5.0, 0.04, Z_B_BACK - PIT_Z1))
	_piece("box", "apse", Vector3(0, 0.02, (PIT_Z0 + Z_C_BACK) * 0.5),
		Vector3(5.0, 0.04, PIT_Z0 - Z_C_BACK))
	# 远端断口拱肋（Z −16）：两道半拱，中间 6 m 断开
	for side in [-1.0, 1.0]:
		var prev := Vector3.ZERO
		for i in 7:
			var t: float = float(i) / 6.0
			var x: float = side * lerpf(HALF_D, 3.0, t)
			var p := Vector3(x, 0.6 + 7.0 * sin(t * PI * 0.5), Z_C_BACK + 0.4)
			if i > 0:
				var mid := (prev + p) * 0.5
				var d := p - prev
				_piece("box", "rib", mid, Vector3(d.length() + 0.16, 0.7, 0.8), atan2(d.y, d.x))
			prev = p
		_piece("box", "root", Vector3(side * 3.1, 7.7, Z_C_BACK + 0.4), Vector3(0.6, 0.7, 0.85))

	# —— 塌坑：撕开的坑沿 ——
	# 原来只有四根平直木条压边，配一块和地面同高的红膜，读作"红毯"。
	var rim_len_z: float = PIT_Z1 - PIT_Z0
	for side in [-1.0, 1.0]:
		for i in 7:
			var z: float = PIT_Z0 + rim_len_z * (float(i) + 0.5) / 7.0
			var w: float = rim_len_z / 7.0 * 0.94
			var lip: float = 0.10 + 0.05 * sin(float(i) * 2.3 + side)
			_piece("box", "apse", Vector3(side * (PIT_HALF_X - 0.16), lip * 0.5, z),
				Vector3(0.48, lip, w))
			_piece("box", "root", Vector3(side * (PIT_HALF_X + 0.18), 0.06, z),
				Vector3(0.40, 0.12, w * 1.02))
	for side in [-1.0, 1.0]:
		var z_edge: float = PIT_Z0 if side < 0.0 else PIT_Z1
		for i in 9:
			var x: float = -PIT_HALF_X + PIT_HALF_X * 2.0 * (float(i) + 0.5) / 9.0
			var w: float = PIT_HALF_X * 2.0 / 9.0 * 0.94
			_piece("box", "apse", Vector3(x, 0.07, z_edge - side * 0.16), Vector3(w, 0.14, 0.5))

	# 坑里的断肋与垂根：让洞有内部结构，而不是一块黑板
	for side in [-1.0, 1.0]:
		_piece("box", "bone", Vector3(side * (PIT_HALF_X - 1.6), -1.7, pit_mid_z + 1.1),
			Vector3(3.0, 0.55, 0.5), 0.55)
		_piece("box", "bone", Vector3(side * (PIT_HALF_X - 1.9), -3.4, pit_mid_z - 1.4),
			Vector3(2.6, 0.45, 0.45), -0.48)
	# 坑沿垂下的三根长根：斜着搭进坑里，不要垂直立柱（垂直会读成一圈栏杆）
	for i in 3:
		var x: float = -4.6 + i * 4.6
		_root_strand(Vector3(x, 0.15, PIT_Z1 - 0.4), Vector3(x + 1.5, -4.8, PIT_Z0 + 2.4),
			0.16, 7, 0.45, float(i), "root", 0.35)
	# 坑底根须膜：沉到地面以下 2.4 m，深红近黑，只靠细脉发光
	var membrane := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(PIT_HALF_X * 2.0, PIT_Z1 - PIT_Z0)
	membrane.mesh = plane
	_membrane_mat = ShaderMaterial.new()
	_membrane_mat.shader = VEINS_SHADER
	_membrane_mat.set_shader_parameter("repeat_scale", Vector2(PIT_HALF_X * 2.0 * 0.34, (PIT_Z1 - PIT_Z0) * 0.34))
	_membrane_mat.set_shader_parameter("flesh_base", Color("#3d0b0c"))
	_membrane_mat.set_shader_parameter("flesh_dark", Color("#0a0304"))
	_membrane_mat.set_shader_parameter("vein_width", 0.014)
	_membrane_mat.set_shader_parameter("glow", 0.16)
	membrane.material_override = _membrane_mat
	membrane.position = Vector3(0, -2.4, pit_mid_z)
	add_child(membrane)
	# 两座根须桥：一束弯曲的根跨过坑，不再是一块木板
	for x in [-5.0, 5.0]:
		for i in 7:
			var off: float = (float(i) - 3.0) * 0.26
			_root_strand(Vector3(x + off, 0.20, PIT_Z1 + 0.6),
				Vector3(x + off * 1.15, 0.12, PIT_Z0 - 0.6), 0.17, 6, 0.10, float(i), "root", 0.16)
		_solid(Vector3(x, -0.12, pit_mid_z), Vector3(1.8, 0.3, PIT_Z1 - PIT_Z0 + 1.4))
	# 中庭两根"心跳根结"：掐掉任一根，心跳停 20 s
	for i in 2:
		var side: float = -1.0 if i == 0 else 1.0
		_c_knots.append(_make_knot(Vector3(side * 17.0, 1.45, -1.0), false, i))
	# 6 个脉口：地面上的暗红圆盘（P1 换成破膜刷怪）
	for at in [Vector2(-15, 5), Vector2(15, 5), Vector2(-15, -13), Vector2(15, -13),
			Vector2(-17.2, -4), Vector2(17.2, -4)]:
		_piece("round", "ember", Vector3(at.x, 0.03, at.y), Vector3(1.9, 0.06, 1.9))
		_piece("round", "flesh", Vector3(at.x, 0.06, at.y), Vector3(1.1, 0.06, 1.1))


func _corridors() -> void:
	# 中道两道脉动闸门：P0 只放半透明的"闭合面"做视觉占位，不做伤害与碰撞。
	for z in [-18.5, -25.5]:
		_piece("box", "flesh", Vector3(0, 2.0, z), Vector3(CORRIDOR_INNER_X * 2.0, 4.0, 0.18))
	# 侧道高台：射手位，1.2 m 高、3 m 长
	for side in [-1.0, 1.0]:
		_piece("box", "apse", Vector3(side * 8.0, 0.6, -22.0), Vector3(4.0, 1.2, 3.0))
		_solid(Vector3(side * 8.0, 0.6, -22.0), Vector3(4.0, 1.2, 3.0))
		_piece("round", "root", Vector3(side * 8.0, 1.2, -22.0), Vector3(3.6, 0.12, 2.6))


func _gate_hall() -> void:
	# 端墙：中央 4.4 m 门洞，三个根结压在墙面上（中间的正好锁住门）
	_wall_x(Z_E_BACK, -HALF_E, -2.2, Y_E, 7.0)
	_wall_x(Z_E_BACK, 2.2, HALF_E, Y_E, 7.0)
	_piece("box", "apse", Vector3(0, Y_E + 4.7, Z_E_BACK), Vector3(4.8, 4.6, 0.9))
	_solid(Vector3(0, Y_E + 5.0, Z_E_BACK), Vector3(4.8, 4.0, 0.9))
	var gate_knots := [-8.0, 0.0, 8.0]
	for i in gate_knots.size():
		var x: float = gate_knots[i]
		var knot_y: float = 2.7 if absf(x) > 0.1 else 2.55
		_e_knots.append(_make_knot(Vector3(x, knot_y, Z_E_BACK + 0.85), true, i))
	# 门后的短通道
	for side in [-1.0, 1.0]:
		_wall_z(side * 2.4, Z_E_BACK - 3.4, Z_E_BACK, Y_E, 3.2, "chalk", 0.6)
	_wall_x(Z_E_BACK - 3.4, -2.4, 2.4, Y_E, 3.2)
	_floor(Vector3(0, Y_E, Z_E_BACK - 1.7), Vector2(4.8, 3.4))


func _hero_props() -> void:
	if not hero_props:
		return
	var t0 := Time.get_ticks_msec()
	# 两件百万面原件只当焦点件用（见 docs/25 第五节）：
	# 拱门台阶放在大阶梯底部当"进入中庭"的门槛，血肉墙收门厅端墙的左角。
	# 原件只有 0.65—0.75 m 高、节点上无缩放，所以摆放时必须 ×4。
	var arch := GlbScene.place(self, ARCH_GLB, Vector3(0.0, 0.02, 7.2), 180.0, 4.2)
	if arch != null:
		_silence_shadows(arch)
	var flesh := GlbScene.place(self, FLESH_GLB, Vector3(-9.2, Y_E, Z_E_BACK + 0.4), 0.0, 6.5)
	if flesh != null:
		_silence_shadows(flesh)
	# 落口吊笼：不是装饰，是尺度参照——3.5 m 的笼子挂在头顶，才知道竖井有多高。
	var cage := GlbScene.place(self, CAGE_GLB, Vector3(5.8, Y_A + 3.2, 38.6), 25.0, 1.7)
	if cage != null:
		_silence_shadows(cage)
	_piece("round", "iron", Vector3(5.8, Y_A + 13.4, 38.6), Vector3(0.14, 17.0, 0.14))
	print("ROOT STAIR hero props %.0f ms" % float(Time.get_ticks_msec() - t0))


func _silence_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_silence_shadows(child)


func _background() -> void:
	# 背板：远处巨构原来用 `void` 色（和背景同色 = 根本看不见），
	# 现在换成一条竖直渐变的背板，肋骨才有对比的底。
	var back := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(280.0, 120.0)
	back.mesh = quad
	var far_mat := ShaderMaterial.new()
	far_mat.shader = FAR_SHADER
	back.material_override = far_mat
	back.position = Vector3(0, 34.0, -104.0)
	add_child(back)
	_add_exterior()
	# 墙外的不可走巨构：两侧巨肋 + 远处垂根，只负责"大"。
	for side in [-1.0, 1.0]:
		for i in 4:
			var z: float = 2.0 - i * 7.0
			var prev := Vector3.ZERO
			for k in 7:
				var t: float = float(k) / 6.0
				var x: float = side * (HALF_C + 6.0 + t * 22.0)
				var p := Vector3(x, 10.0 + 20.0 * (1.0 - (1.0 - t) * (1.0 - t)), z)
				if k > 0:
					var d := p - prev
					_piece("box", "far", (prev + p) * 0.5, Vector3(d.length() + 0.2, 1.4, 2.4),
						atan2(d.y, d.x))
				prev = p
	# 巨根：从井口高度垂到墙外地面，上半段越过墙顶，读作"这个空间长在某个东西体内"
	for i in 10:
		var x: float = -46.0 + float(i) * 10.5
		_root_strand(Vector3(x, 34.0, -19.0 - fmod(float(i) * 7.0, 26.0)),
			Vector3(x + sin(float(i)) * 4.0, -6.0, -17.0 - fmod(float(i) * 5.0, 22.0)),
			1.5, 7, 1.1, float(i))


func _add_exterior() -> void:
	# 墙外的空洞：不是"没有东西"，而是近侧墙只有 3.5—4 m，越过墙顶就看到了背景色。
	# 处理办法是给每个区的外侧补一块**同高度的外场地台**，台上再堆低矮岩体。
	# 台面必须低于墙顶，否则会按 h/tan(40°) 反盖住场内地面。
	# C / D 外场地台（y ≈ −0.6，比 3.8 m 护墙低 4.4 m）
	_piece("box", "outside", Vector3(52.0, -0.6, -20.0), Vector3(68.0, 1.2, 200.0))
	_piece("box", "outside", Vector3(-52.0, -0.6, -20.0), Vector3(68.0, 1.2, 200.0))
	_piece("box", "outside", Vector3(0.0, -0.6, -96.0), Vector3(200.0, 1.2, 72.0))
	# A 落口厅的外场地台（y ≈ 9.0，与 9.6 的地面差 0.6 m）
	_piece("box", "outside", Vector3(0.0, 9.0, 60.0), Vector3(120.0, 1.0, 28.0))
	_piece("box", "outside", Vector3(26.0, 9.0, 41.0), Vector3(32.0, 1.0, 10.0))
	# 大阶梯 +X 侧外场地台（跟到梯段中段的 3.4 m）
	_piece("box", "outside", Vector3(27.0, 3.4, 22.0), Vector3(28.0, 1.0, 28.0))
	# 外场岩堆：只堆在台面上，高度控制在 3—5 m，破掉"平板"的读法
	for i in 14:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var z: float = 40.0 - float(i / 2) * 14.0
		var x: float = side * (24.0 + fmod(float(i) * 4.3, 10.0))
		var h: float = 2.4 + fmod(float(i) * 1.9, 2.8)
		_piece("box", "outside", Vector3(x, -0.6 + h * 0.5, z),
			Vector3(5.0 + fmod(float(i), 3.0) * 2.0, h, 5.0 + fmod(float(i) * 1.7, 3.0)))
	for i in 6:
		var x: float = -34.0 + float(i) * 13.6
		_piece("box", "outside", Vector3(x, 9.0 + 1.4, 54.0 + fmod(float(i) * 3.1, 8.0)),
			Vector3(6.0 + fmod(float(i), 2.0) * 3.0, 3.4, 6.0))
	# 落口两侧的近处岩堆：它们落在 A 厅的取景边缘，专门用来把"外面"填实
	for i in 6:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		_piece("box", "outside", Vector3(side * (16.0 + fmod(float(i) * 5.1, 12.0)),
			9.0 + 1.5, 47.0 + fmod(float(i) * 2.7, 8.0)),
			Vector3(5.0 + fmod(float(i), 3.0) * 2.0, 3.0, 4.5 + fmod(float(i) * 1.3, 3.0)))
	# 外场几根倒下的巨根：压在岩堆上，让"外面"也有尺度
	for i in 5:
		var z: float = 30.0 - i * 15.0
		_root_strand(Vector3(20.0, 0.6, z + 3.0), Vector3(56.0, -0.4, z - 5.0),
			0.9, 8, 1.4, float(i), "root_dark", 0.7)


func _lights() -> void:
	var top := OmniLight3D.new()
	top.name = "ShaftTop"
	top.position = Vector3(0, Y_A + 14.0, 32.0)
	top.light_color = Color("#cfe0ea")
	# 点光按 1/d² 衰减：14 m 高的天光，能量必须到两位数才照得亮落口。
	top.light_energy = 26.0
	top.omni_range = 30.0
	add_child(top)

	# 光柱：加色锥体在正交俯视下会读成一块半透明雾墙（0.035 强度仍然抢戏），
	# 所以不做体积光。竖井的"有光"由落口光斑 + 顶光承担，墙外的空洞由 _add_exterior() 填。

	# 阶梯的两盏冷光：踏步需要侧向光才读得出层次
	for at in [Vector3(0, 17.0, 28.0), Vector3(0, 10.0, 16.0)]:
		var step_light := OmniLight3D.new()
		step_light.name = "StairFill"
		step_light.position = at
		step_light.light_color = Color("#b9ceda")
		step_light.light_energy = 2.2
		step_light.omni_range = 18.0
		add_child(step_light)

	for at in [Vector2(-13, 4), Vector2(13, 4), Vector2(-13, -12), Vector2(13, -12)]:
		var pulse := OmniLight3D.new()
		pulse.name = "PulseC"
		pulse.position = Vector3(at.x, 3.2, at.y)
		pulse.light_color = Color("#ff7a58")
		pulse.light_energy = 2.6
		pulse.omni_range = 11.0
		add_child(pulse)

	# 塌坑内的红光：洞的深度一半靠这盏灯
	var pit := OmniLight3D.new()
	pit.name = "PitGlow"
	pit.position = Vector3(0, -2.2, (PIT_Z0 + PIT_Z1) * 0.5)
	pit.light_color = Color("#ff5a3a")
	pit.light_energy = 1.8
	pit.omni_range = 6.5
	add_child(pit)

	for at in [Vector3(-6.0, 4.0, -25.0), Vector3(6.0, 4.0, -25.0)]:
		var corr := OmniLight3D.new()
		corr.name = "CorridorFill"
		corr.position = at
		corr.light_color = Color("#e0a882")
		corr.light_energy = 6.0
		corr.omni_range = 12.0
		add_child(corr)

	for x in [-8.0, 0.0, 8.0]:
		var knot := OmniLight3D.new()
		knot.name = "KnotLight"
		knot.position = Vector3(x, Y_E + 3.2, Z_E_BACK + 1.6)
		knot.light_color = Color("#ff8a5c")
		knot.light_energy = 4.0
		knot.omni_range = 5.5
		add_child(knot)

	var door := OmniLight3D.new()
	door.name = "DoorGlow"
	door.position = Vector3(0, Y_E + 2.4, Z_E_BACK - 1.2)
	door.light_color = Color("#ffb98a")
	door.light_energy = 4.0
	door.omni_range = 8.0
	add_child(door)


func _exit_gate() -> void:
	var gate := Area3D.new()
	_gate_node = gate
	gate.name = "ExitGate"
	gate.position = Vector3(0, Y_E + 1.0, Z_E_BACK - 2.6)
	gate.set_script(preload("res://scripts/levels/exit_gate.gd"))
	gate.set("level_index", 5)
	gate.set("scene_title", "根须阶梯")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.6, 2.4, 1.6)
	shape.shape = box
	gate.add_child(shape)
	add_child(gate)
	# 门厅那场没打完之前，出口不响应；打完由 EncounterRunner 的 cleared 打开。
	gate.set("monitoring", false)


# —— P1 战斗：波次、检查点、心跳 ——

## 阶梯面的高度（8 ≤ z ≤ 36），用来把刷怪点放到台阶上而不是悬空。
func _stair_y(z: float) -> float:
	var t: float = clampf((Z_A_BACK - z) / (Z_A_BACK - Z_B_BACK), 0.0, 1.0)
	return Y_A - t * (Y_A - Y_C)


func _combat() -> void:
	_player_node = get_node_or_null("Player") as Node3D
	_runner = Runner.new()
	_runner.name = "Encounters"
	add_child(_runner)
	var player := get_node_or_null("Player") as Node3D
	_runner.setup(player, 6)
	_runner.add_checkpoint(Vector3(0, Y_A + 0.06, 44.0), Vector3(16, 5, 5))
	_runner.add_checkpoint(Vector3(0, Y_C + 0.06, 6.4), Vector3(30, 4, 3))
	_runner.add_checkpoint(Vector3(0, Y_C + 0.06, -32.0), Vector3(22, 4, 3))
	_runner.encounter_cleared.connect(_on_encounter_cleared)

	_runner.add_encounter({
		"id": "b1",
		"trigger": {"center": Vector3(0, _stair_y(32.0) + 2.0, 32.0), "size": Vector3(24, 7, 4)},
		"waves": [{
			"kinds": ["grunt", "grunt", "grunt"],
			"spawns": [
				Vector3(-6.0, _stair_y(34.0), 34.0),
				Vector3(0.0, _stair_y(34.5), 34.5),
				Vector3(6.0, _stair_y(34.0), 34.0),
			],
		}],
	})
	_runner.add_encounter({
		"id": "b2",
		"trigger": {"center": Vector3(0, _stair_y(22.0) + 2.0, 22.0), "size": Vector3(24, 7, 4)},
		"waves": [{
			"kinds": ["grunt", "grunt", "grunt", "shooter", "shooter"],
			"spawns": [
				Vector3(-7.0, _stair_y(24.0), 24.0),
				Vector3(0.0, _stair_y(24.5), 24.5),
				Vector3(7.0, _stair_y(24.0), 24.0),
				Vector3(-9.0, _stair_y(19.0), 19.0),
				Vector3(9.0, _stair_y(19.0), 19.0),
			],
		}],
	})
	_runner.add_encounter({
		"id": "b3",
		"trigger": {"center": Vector3(0, _stair_y(12.0) + 2.0, 12.0), "size": Vector3(24, 7, 4)},
		"waves": [{
			"kinds": ["brute", "grunt", "grunt"],
			"spawns": [
				Vector3(0.0, _stair_y(13.0), 13.0),
				Vector3(-8.0, _stair_y(14.0), 14.0),
				Vector3(8.0, _stair_y(14.0), 14.0),
			],
		}],
	})
	_runner.add_encounter({
		"id": "c",
		"trigger": {"center": Vector3(0, Y_C + 2.0, 7.0), "size": Vector3(36, 6, 4)},
		"waves": [
			{
				"kinds": ["grunt", "grunt", "grunt", "grunt", "grunt"],
				"spawns": [
					Vector3(-15.0, Y_C, 3.0), Vector3(15.0, Y_C, 3.0),
					Vector3(-15.0, Y_C, -12.0), Vector3(15.0, Y_C, -12.0),
					Vector3(0.0, Y_C, -14.0),
				],
			},
			{
				"kinds": ["grunt", "grunt", "grunt", "shooter", "shooter", "brute"],
				"affix": "shielded",
				"spawns": [
					Vector3(-13.0, Y_C, -1.0), Vector3(13.0, Y_C, -1.0), Vector3(0.0, Y_C, -2.5),
					Vector3(-16.0, Y_C, -8.0), Vector3(16.0, Y_C, -8.0),
					Vector3(0.0, Y_C, -13.0),
				],
			},
			{
				"kinds": ["brute", "brute", "grunt", "grunt", "grunt", "shooter"],
				"affix": "enraged",
				"spawns": [
					Vector3(-10.0, Y_C, -13.0), Vector3(10.0, Y_C, -13.0),
					Vector3(-15.0, Y_C, -6.0), Vector3(15.0, Y_C, -6.0), Vector3(0.0, Y_C, -14.0),
					Vector3(0.0, Y_C, -9.0),
				],
			},
		],
	})
	_runner.add_encounter({
		"id": "d",
		"trigger": {"center": Vector3(0, Y_C + 2.0, -17.5), "size": Vector3(22, 6, 3)},
		"waves": [
			{
				"kinds": ["grunt", "grunt", "grunt", "shooter", "shooter"],
				"spawns": [
					Vector3(-8.0, Y_C, -20.0), Vector3(0.0, Y_C, -20.0), Vector3(8.0, Y_C, -20.0),
					Vector3(-8.0, Y_C + 1.26, -22.0), Vector3(8.0, Y_C + 1.26, -22.0),
				],
			},
			{
				"kinds": ["brute", "grunt", "grunt"],
				"spawns": [
					Vector3(0.0, Y_C, -28.0), Vector3(-8.0, Y_C, -29.0), Vector3(8.0, Y_C, -29.0),
				],
			},
		],
	})
	_runner.add_encounter({
		"id": "e",
		"trigger": {"center": Vector3(0, Y_E + 2.0, -35.0), "size": Vector3(24, 6, 3)},
		"waves": [
			{
				"kinds": ["brute", "brute", "grunt", "grunt", "grunt"],
				"affix": "shielded",
				"spawns": [
					Vector3(-7.0, Y_E, -39.0), Vector3(7.0, Y_E, -39.0),
					Vector3(-10.0, Y_E, -41.0), Vector3(10.0, Y_E, -41.0), Vector3(0.0, Y_E, -42.0),
				],
			},
			{
				"kinds": ["brute", "brute", "shooter", "shooter"],
				"affix": "enraged",
				"spawns": [
					Vector3(-6.0, Y_E, -40.0), Vector3(6.0, Y_E, -40.0),
					Vector3(-10.0, Y_E, -44.0), Vector3(10.0, Y_E, -44.0),
				],
			},
		],
	})


func _on_encounter_cleared(id: String) -> void:
	if id != "e":
		return
	_e_cleared = true
	_update_gate()


# —— P2：根结与塌坑 ——

func _make_knot(at: Vector3, is_gate: bool, index := 0) -> Node3D:
	var knot := Breakable.new() as Node3D
	# 名字必须唯一：同名兄弟会被引擎改成 "@Knot_C@2"，用 find_children("Knot_C*") 就漏检。
	knot.name = ("Knot_E%d" if is_gate else "Knot_C%d") % index
	knot.position = at
	add_child(knot)
	knot.call(&"build")
	knot.connect(&"broken", _on_knot_broken)
	return knot


func _on_knot_broken(knot: Node3D) -> void:
	if _c_knots.has(knot):
		_pulse_pause_until = maxf(_pulse_pause_until, _clock + 20.0)
		Audio.play(&"room_clear")
		return
	_update_gate()


## 门要开，必须两件事都成立：门厅清场 + 三个根结全拆。
## 只清场不拆结 / 只拆结不清场 都不开门，避免玩家直接跑过去跳过战斗。
func _update_gate() -> void:
	if not _e_cleared or _gate_node == null:
		return
	for knot in _e_knots:
		if is_instance_valid(knot) and not bool(knot.call(&"is_dead")):
			return
	if bool(_gate_node.get("monitoring")):
		return
	_gate_node.set("monitoring", true)
	Audio.play(&"portal_unlock")
	if palette.has("ember"):
		(palette["ember"] as StandardMaterial3D).emission_energy_multiplier = 1.3


func _pit_hazard() -> void:
	var area := Area3D.new()
	area.name = "PitHazard"
	area.collision_layer = 0
	area.collision_mask = 2 | 4
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# 顶面压在桥面以下 0.3 m：站在桥上不会误触，掉下去才会。
	box.size = Vector3(PIT_HALF_X * 2.0, 4.4, PIT_Z1 - PIT_Z0)
	shape.shape = box
	area.add_child(shape)
	area.position = Vector3(0, -2.5, (PIT_Z0 + PIT_Z1) * 0.5)
	area.body_entered.connect(_on_pit_entered)
	add_child(area)


func _on_pit_entered(body: Node3D) -> void:
	if body == null or not body.has_method(&"take_damage"):
		return
	# 敌人掉坑按"玩家在哪一侧"弹回去，否则它会反复往坑里走、波次永远清不完。
	var anchor: Vector3 = body.global_position
	if _player_node != null and body != _player_node:
		anchor = _player_node.global_position
	var target := _rim_point(anchor)
	body.call(&"take_damage", 8.0)
	if body is CharacterBody3D:
		(body as CharacterBody3D).velocity = Vector3.ZERO
	body.global_position = target + Vector3.UP * 0.08


func _rim_point(anchor: Vector3) -> Vector3:
	var clamped_z := clampf(anchor.z, PIT_Z0 + 0.6, PIT_Z1 - 0.6)
	var clamped_x := clampf(anchor.x, -PIT_HALF_X + 0.6, PIT_HALF_X - 0.6)
	var candidates: Array[Vector3] = [
		Vector3(clamped_x, Y_C, PIT_Z1 + 0.9),
		Vector3(clamped_x, Y_C, PIT_Z0 - 0.9),
		Vector3(-PIT_HALF_X - 0.9, Y_C, clamped_z),
		Vector3(PIT_HALF_X + 0.9, Y_C, clamped_z),
	]
	var best: Vector3 = candidates[0]
	var best_d := INF
	for c in candidates:
		var d := c.distance_squared_to(anchor)
		if d < best_d:
			best_d = d
			best = c
	return best
