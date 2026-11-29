extends Node3D
## 第 13 关：空席 —— 谒见关（可避战）
##
## Z 轴自上而下：A 缄默渡口(+52…+40, y 0) → B 三岛浮桥(+40…+8, y −0.8) →
## C 门房法庭(+8…−10) → D 空席神殿(−10…−32) → E 回家之门露台(−32…−46)。
## 总长 98 m、最宽 36 m、可走约 2,400 ㎡。B 以后整场下沉 0.8 m，
## 唯一的高差走桥 1 的一条隐形缓坡（3.8°，远低于 floor_max_angle）。
##
## 画面语言：全场冷蓝紫灰，唯一暖色是回家之门门洞里的冻结除夕。
## 门房审判：三对应答石，答案永远在"空"的那块上；全对零战斗，答错出一波。
## 英雄件走运行时 GLB：`art/environments/空席/` 下的无贴图转换件，运行时调色。

@export var graybox := false
## 英雄件开关：关掉只留程序化结构，用于低配/回归对比。
@export var hero_props := true
## 走查/截图时关掉应答石与波次。
@export var combat_enabled := true

const Glb := preload("res://scripts/art/glb_scene.gd")
## 用 preload 而不是 class_name：本机编辑器导入队列不工作，全局类缓存不会更新。
const Runner := preload("res://scripts/levels/encounter_runner.gd")
const Interactable := preload("res://scripts/levels/interactable.gd")
const AnswerStone := preload("res://scripts/levels/answer_stone.gd")

const STONE := preload("res://assets/materials/stone_crack_albedo.png")
const STONE_NORMAL := preload("res://assets/materials/stone_crack_normal.png")
const PLASTER := preload("res://assets/materials/plaster_albedo.png")
const PLASTER_NORMAL := preload("res://assets/materials/plaster_normal.png")
const WOOD := preload("res://assets/materials/wood_dry_albedo.png")
const IRON := preload("res://assets/materials/iron_rust_albedo.png")
## Label3D 的默认字库没有 CJK，刻字/浮标都要显式给 Noto。
const CJK_FONT := preload("res://assets/fonts/NotoSansSC-Regular.ttf")

const MODEL_DIR := "res://art/environments/空席/"
const MODEL_ISLES := MODEL_DIR + "空席岛链-远景.glb"
const MODEL_THRONE := MODEL_DIR + "空席王座-游戏.glb"
const MODEL_GATE := MODEL_DIR + "回家之门-游戏.glb"
const MODEL_ARCH := MODEL_DIR + "龛门拱-游戏.glb"
const MODEL_DOOR := MODEL_DIR + "龛门木门-游戏.glb"
const MODEL_FRAME := MODEL_DIR + "龛门框-游戏.glb"
const MODEL_TABLE := MODEL_DIR + "除夕长桌-游戏.glb"
const MODEL_PLATE := MODEL_DIR + "餐盘-游戏.glb"
const MODEL_KNIFE := MODEL_DIR + "餐刀-游戏.glb"
const MODEL_FORK := MODEL_DIR + "餐叉-游戏.glb"
const MODEL_SPOON := MODEL_DIR + "餐匙-游戏.glb"
const MODEL_CHALICE := MODEL_DIR + "圣杯-游戏.glb"
const MODEL_CANDLE := MODEL_DIR + "蜡烛-游戏.glb"
const MODEL_SCROLL := MODEL_DIR + "契约卷轴-游戏.glb"
const MODEL_BANNER := MODEL_DIR + "纱幔旗-游戏.glb"
const KEEPER_GLB := "res://art/characters/空席门房/空席门房.glb"

# —— 分区尺寸 ——
const Z_A_FRONT := 52.0
const Z_A_BACK := 40.0
const HALF_A := 10.0
const Y_A := 0.0
const Y_LOW := -0.8
const BRIDGE1_Z0 := 40.0       # 桥 1（隐形缓坡段）
const BRIDGE1_Z1 := 28.0
const BRIDGE_HALF := 3.0
const ISLE_A_Z0 := 28.0        # 中继岛甲
const ISLE_A_Z1 := 20.0
const ISLE_A_X0 := -7.0
const ISLE_A_X1 := 7.0
const BRIDGE2_Z0 := 20.0       # 桥 2（X 0…5，向 +X 错位）
const BRIDGE2_Z1 := 14.0
const BRIDGE2_X0 := 0.0
const BRIDGE2_X1 := 5.0
const ISLE_B_Z0 := 14.0        # 中继岛乙
const ISLE_B_Z1 := 8.0
const ISLE_B_X0 := -4.0
const ISLE_B_X1 := 8.0
const Z_C_FRONT := 8.0         # 门房法庭
const Z_C_BACK := -10.0
const HALF_C := 17.0
const Z_D_BACK := -32.0        # 空席神殿
const HALF_D := 18.0
const Z_E_BACK := -46.0        # 回家之门露台
const HALF_E := 12.0
const DAIS_TOP := Y_LOW + 1.2  # 王座台面

const ORTHO := 20.0

var palette := {}
var shapes := {}
var batches := {}
var _clock := 0.0
var _runner: Node
var _player_node: Node3D
var _keeper: Node3D
var _keeper_anim: AnimationPlayer
var _keeper_word: Area3D
var _facade_doors: Array[Node3D] = []
var _facade_barrier: StaticBody3D
var _home_barrier: StaticBody3D
var _home_door: Node3D
var _home_seal: MeshInstance3D
var _warm_lights: Array[OmniLight3D] = []
var _warm_strip: MeshInstance3D
var _warm_level := 0.0
var _absence_light: OmniLight3D
var _stones: Array[Node] = []
var _answered_right := 0
var _passed := false
var _exit_node: Area3D


func _ready() -> void:
	_player_node = get_node_or_null("Player")
	var rig := get_node_or_null("CameraRig")
	if rig != null:
		rig.set("ortho_override", ORTHO)
		rig.rotation_degrees = Vector3(-40, 16, 0)

	var round_mesh := CylinderMesh.new()
	round_mesh.radial_segments = 20
	round_mesh.rings = 1
	round_mesh.height = 1.0
	# 岛根倒锥：宽顶（接岛底）收到细尖（没入雾海），顶封底不封。
	var cone := CylinderMesh.new()
	cone.radial_segments = 22
	cone.rings = 1
	cone.height = 1.0
	cone.top_radius = 1.0
	cone.bottom_radius = 0.07
	cone.cap_top = true
	cone.cap_bottom = false
	# 尖塔锥：方向相反，用来给远景岛顶加石柱簇。
	var spire := CylinderMesh.new()
	spire.radial_segments = 14
	spire.rings = 1
	spire.height = 1.0
	spire.top_radius = 0.08
	spire.bottom_radius = 1.0
	spire.cap_top = false
	spire.cap_bottom = true
	var jewel := SphereMesh.new()
	jewel.radial_segments = 14
	jewel.rings = 7
	shapes = {"box": BoxMesh.new(), "round": round_mesh, "cone": cone, "spire": spire,
		"jewel": jewel}

	_materials()
	_floors()
	_bridges()
	_court()
	_hall()
	_terrace()
	_backdrop()
	if not graybox:
		_lanterns()
	if hero_props:
		_hero_props()
	_lights()
	_judgment()
	if not graybox:
		_lore()
	_exit_gate()
	if combat_enabled:
		_combat()
	_flush_batches()


func _process(delta: float) -> void:
	_clock += delta
	# 缺席之光：极慢的呼吸（9 s 周期）——空位不是心跳，是一口气。
	if _absence_light != null:
		_absence_light.light_energy = 2.4 + sin(_clock * TAU / 9.0) * 0.4
	# 门内暖光与光带：审判通过后渐亮。
	if _warm_level < 1.0 and _passed:
		_warm_level = minf(_warm_level + delta * 0.7, 1.0)
		for light in _warm_lights:
			light.light_energy = 3.4 * _warm_level
		if _warm_strip != null:
			var mat := _warm_strip.material_override as StandardMaterial3D
			mat.emission_energy_multiplier = 1.0 * _warm_level
			mat.albedo_color.a = 0.45 * _warm_level


## 材质两类：三平面贴图（石/墙/木/铁）与纯色（雾/冰/自发光）。
func _materials() -> void:
	# 地面/墙的颜色按"目标反照率 / 贴图平均亮度"反推：贴图本身只有 0.3—0.6 亮度。
	_standard("stone", "#aeb5c6", STONE, STONE_NORMAL, 0.82)
	_standard("chalk", "#c4c9d4", PLASTER, PLASTER_NORMAL, 0.85)
	_standard("stone_dark", "#565d72", STONE, STONE_NORMAL, 0.9)
	_standard("slate", "#303749", null, null, 0.95)
	_standard("wood", "#6e5c48", WOOD, null, 0.9)
	_standard("gold", "#8a93ad", IRON, null, 0.5)
	(palette["gold"] as StandardMaterial3D).metallic = 0.5
	_standard("door_dark", "#241d1c", WOOD, null, 0.92)
	_standard("far", "#39405a", null, null, 1.0)
	_standard("void", "#0a0910", null, null, 0.95)
	_standard("mirror_black", "#050505", null, null, 1.0)
	_standard("parchment", "#c9b98f", null, null, 0.85)
	_standard("veil", "#d8cfc0", null, null, 0.7, "#e8b06a", 0.04)
	_standard("banner", "#8a94ac", null, null, 0.85, "#9fb0cc", 0.10)
	_standard("throne", "#b5b2a6", null, null, 0.55, "#dfe8f2", 0.03)
	_standard("absence", "#dfe8f2", null, null, 0.3, "#dfe8f2", 0.9)
	_standard("room_warm", "#2c221b", null, null, 0.9, "#ffb46a", 0.08)
	# 冰壳：冻结的除夕——半透明 + rim + 微青自发光，烛火是静止的。
	var ice := StandardMaterial3D.new()
	ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ice.albedo_color = Color(0.81, 0.9, 0.94, 0.55)
	ice.roughness = 0.24
	ice.rim_enabled = true
	ice.rim = 0.65
	ice.rim_tint = 0.2
	ice.emission_enabled = true
	ice.emission = Color("#7fb8c9")
	ice.emission_energy_multiplier = 0.12
	palette["ice"] = ice
	# 雾海板：横向大面片，几乎不透明，层层叠出虚空的深度。
	# 用不接收光照的 unshaded：受光会打出难看的斜亮带。
	var mist := StandardMaterial3D.new()
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.albedo_color = Color(0.13, 0.15, 0.22, 0.94)
	mist.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	palette["mist"] = mist
	# 门缝漏光带：全场唯一暖色投影。
	var strip := StandardMaterial3D.new()
	strip.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	strip.albedo_color = Color(1.0, 0.71, 0.42, 0.0)
	strip.emission_enabled = true
	strip.emission = Color("#ffb46a")
	strip.emission_energy_multiplier = 0.0
	strip.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	palette["warm_strip"] = strip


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


# —— 批处理积木 ——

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
		# 远景与雾海不投影：投影只会加 draw call，不会加信息。
		if parts[1] in ["far", "mist", "void", "warm_strip", "absence"]:
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		instances += transforms.size()
	print("EMPTY SEAT batches=", batches.size(), " instances=", instances)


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


func _floor(at: Vector3, size: Vector2, finish := "stone", collide := true) -> void:
	var inst := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = size
	inst.mesh = surface
	inst.material_override = palette[finish]
	inst.position = at
	add_child(inst)
	if collide:
		_solid(Vector3(at.x, at.y - 0.25, at.z), Vector3(size.x, 0.5, size.y))


## 岛底倒锥：宽顶接在岛底，尖头垂进雾海。
## 锥体网格半径 1（直径 2），实例 scale 直接给半径，别再乘 2。
func _island_underside(cx: float, cz: float, top_y: float, rx: float, rz: float, depth: float) -> void:
	_piece("cone", "slate", Vector3(cx, top_y - depth * 0.5, cz),
		Vector3(rx, depth, rz))


## 岛底垂坠的小石钟乳，破掉"一个光滑倒锥"的塑料感。
func _island_drips(cx: float, cz: float, top_y: float, rx: float, rz: float, count := 5, seed := 0.0) -> void:
	for i in count:
		var j := float(i)
		var x := cx + (sin(seed + j * 2.3) * 0.6 + 0.2) * rx * 0.9
		var z := cz + (cos(seed * 1.3 + j * 1.7) * 0.6 + 0.2) * rz * 0.9
		var depth := 6.0 + fmod(seed * 3.1 + j * 2.9, 6.0)
		_piece("cone", "slate", Vector3(x, top_y - depth * 0.5, z),
			Vector3(0.35 + fmod(j * 0.65, 0.4), depth, 0.35 + fmod(j * 0.45, 0.35)))


## 铁链矮栏：柱 + 一道横杆，拦住单位也拦住视线外溢。
func _rail(x0: float, x1: float, z: float, y: float, axis := "x", finish := "gold") -> void:
	var span := absf(x1 - x0)
	if axis == "x":
		var count := int(span / 3.0) + 1
		for i in count:
			var x: float = lerpf(x0, x1, float(i) / float(count - 1) if count > 1 else 0.5)
			_piece("round", finish, Vector3(x, y + 0.45, z), Vector3(0.13, 0.9, 0.13))
		_piece("box", finish, Vector3((x0 + x1) * 0.5, y + 0.88, z), Vector3(span, 0.07, 0.09))
	else:
		var count := int(span / 3.0) + 1
		for i in count:
			var z2: float = lerpf(x0, x1, float(i) / float(count - 1) if count > 1 else 0.5)
			_piece("round", finish, Vector3(z, y + 0.45, z2), Vector3(0.13, 0.9, 0.13))
		_piece("box", finish, Vector3(z, y + 0.88, (x0 + x1) * 0.5), Vector3(0.09, 0.07, span))


## 拱：在 X-Y 面（门洞拱，凸出 Z）或 Z-Y 面（贴墙扶壁拱，凸出 X）上摆一串段。
func _arc(plane: String, center: Vector3, radius: float, depth: float, segments: int,
		finish := "chalk") -> void:
	for i in segments:
		var t0 := PI * float(i) / float(segments)
		var t1 := PI * float(i + 1) / float(segments)
		var tm := (t0 + t1) * 0.5
		var seg_len := radius * (t1 - t0)
		var pos: Vector3
		var xf: Transform3D
		if plane == "xy":
			pos = center + Vector3(radius * cos(tm), radius * sin(tm), 0.0)
			# 局部 X 轴沿切线：(−sin, cos)，绕 Z 转 tm + 90°。
			xf = Transform3D(Basis(Vector3.BACK, tm + PI * 0.5).scaled_local(
				Vector3(seg_len + 0.12, 0.45, depth * 0.85)), pos)
		else:
			pos = center + Vector3(0.0, radius * sin(tm), radius * cos(tm))
			# 局部 Y 轴沿切线，绕 X 转 −tm。
			xf = Transform3D(Basis(Vector3.RIGHT, -tm).scaled_local(
				Vector3(depth * 0.85, seg_len + 0.12, 0.45)), pos)
		_piece_xf("box", finish, xf)


# —— A 缄默渡口 ——

func _floors() -> void:
	_floor(Vector3(0, Y_A, (Z_A_FRONT + Z_A_BACK) * 0.5), Vector2(HALF_A * 2.0, Z_A_FRONT - Z_A_BACK))
	_island_underside(0, (Z_A_FRONT + Z_A_BACK) * 0.5, Y_A - 0.5, HALF_A * 0.78, 4.6, 10.0)
	_island_drips(0, 46.0, Y_A - 0.5, HALF_A * 0.85, 4.6, 6, 3.1)
	# A 的边界：后墙矮、两侧界石 + 隐形拦墙。
	_piece("box", "stone_dark", Vector3(0, Y_A + 1.1, Z_A_FRONT + 0.4), Vector3(HALF_A * 2.0, 2.2, 0.8))
	_solid(Vector3(0, Y_A + 1.0, Z_A_FRONT + 0.4), Vector3(HALF_A * 2.0, 2.2, 0.8))
	for side in [-1.0, 1.0]:
		_solid(Vector3(side * (HALF_A + 0.3), Y_A + 1.0, (Z_A_FRONT + Z_A_BACK) * 0.5),
			Vector3(0.6, 2.0, Z_A_FRONT - Z_A_BACK))
		for i in 4:
			var z: float = 50.0 - float(i) * 3.2
			_piece("box", "stone_dark", Vector3(side * (HALF_A - 0.55), Y_A + 0.4, z),
				Vector3(0.9, 0.8, 0.9))
	# 系泊铁链：从灯笼柱垂进雾里，下端看不见。
	_piece("round", "gold", Vector3(7.6, Y_A - 6.0, 47.6), Vector3(0.12, 12.0, 0.12))


# —— B 三岛浮桥 ——

func _bridges() -> void:
	var mid_z := (BRIDGE1_Z0 + BRIDGE1_Z1) * 0.5
	# 桥 1：隐形缓坡是唯一可行走面（3.8°），4 块视觉桥板逐级下沉 0.2。
	var drop := Y_A - Y_LOW
	var span := BRIDGE1_Z0 - BRIDGE1_Z1
	var pitch := -rad_to_deg(atan(drop / span))
	_solid(Vector3(0, (Y_A + Y_LOW) * 0.5 - 0.2, mid_z), Vector3(BRIDGE_HALF * 2.0 + 0.6, 0.4, span),
		Vector3(pitch, 0, 0))
	for i in 4:
		var z0: float = BRIDGE1_Z0 - float(i) * 3.0
		var y_top: float = Y_A - (drop / 4.0) * (float(i) + 0.5)
		_piece("box", "stone", Vector3(0, y_top - 0.15, z0 - 1.5), Vector3(BRIDGE_HALF * 2.0, 0.3, 3.0))
		# 桥底导流锥，桥读作"从岛上生出来的"。
		_piece("cone", "slate", Vector3(0, y_top - 2.6, z0 - 1.5), Vector3(1.7, 4.4, 0.9))
	for side in [-1.0, 1.0]:
		_solid(Vector3(side * (BRIDGE_HALF + 0.3), Y_LOW + 0.9, mid_z),
			Vector3(0.6, 1.8, span))
		# axis="z"：前两个参数是 Z 范围，第三个参数才是固定的 X。
		_rail(BRIDGE1_Z1 + 0.4, BRIDGE1_Z0 - 0.4, side * (BRIDGE_HALF - 0.15), Y_LOW, "z")

	# 中继岛甲：空烛台 + 旗帜 ×2。
	var a_z := (ISLE_A_Z0 + ISLE_A_Z1) * 0.5
	_floor(Vector3(0, Y_LOW, a_z), Vector2(ISLE_A_X1 - ISLE_A_X0, ISLE_A_Z0 - ISLE_A_Z1))
	_island_underside(0, a_z, Y_LOW - 0.5, (ISLE_A_X1 - ISLE_A_X0) * 0.55, 3.6, 12.0)
	_island_drips(0, a_z, Y_LOW - 0.5, ISLE_A_X1, 3.5, 5, 7.7)
	for side in [-1.0, 1.0]:
		_solid(Vector3(side * (ISLE_A_X1 + 0.3), Y_LOW + 0.9, a_z), Vector3(0.6, 1.8, ISLE_A_Z0 - ISLE_A_Z1))
	# 前缘（Z 20）除桥 2 口（X 0…5）外拦住；两段墙的端头必须正好压在桥口边缘，
	# 压进去 0.3 m 进桥时会蹭隐形墙，留缝 0.3 m 岛角会漏人。
	_solid(Vector3((ISLE_A_X0 - 0.3) * 0.5, Y_LOW + 0.9, ISLE_A_Z1 - 0.3),
		Vector3(-ISLE_A_X0 + 0.3, 1.8, 0.6))
	_solid(Vector3((BRIDGE2_X1 + ISLE_A_X1 + 0.3) * 0.5, Y_LOW + 0.9, ISLE_A_Z1 - 0.3),
		Vector3(ISLE_A_X1 + 0.3 - BRIDGE2_X1, 1.8, 0.6))
	# 甲岛空烛台：三支白烛，一根火苗都没有——"空"的第一次出现。
	_piece("round", "stone_dark", Vector3(-3.0, Y_LOW + 0.7, 24.0), Vector3(0.5, 1.4, 0.5))
	_piece("box", "stone_dark", Vector3(-3.0, Y_LOW + 1.5, 24.0), Vector3(1.5, 0.14, 1.5))
	for i in 3:
		var dx := -0.45 + float(i) * 0.45
		_piece("box", "parchment", Vector3(-3.0 + dx, Y_LOW + 1.72, 24.0), Vector3(0.16, 0.3, 0.16))

	# 桥 2：平桥板，向 +X 错位。
	var b_z := (BRIDGE2_Z0 + BRIDGE2_Z1) * 0.5
	var bx := (BRIDGE2_X0 + BRIDGE2_X1) * 0.5
	_floor(Vector3(bx, Y_LOW, b_z), Vector2(BRIDGE2_X1 - BRIDGE2_X0, BRIDGE2_Z0 - BRIDGE2_Z1))
	_piece("cone", "slate", Vector3(bx, Y_LOW - 2.4, b_z), Vector3(1.6, 3.8, 2.6))
	# 边墙/栏杆必须压在桥的 actual 边缘（X 0 与 X 5），装到桥中间两侧就会漏人。
	_solid(Vector3(BRIDGE2_X0 - 0.3, Y_LOW + 0.9, b_z), Vector3(0.6, 1.8, BRIDGE2_Z0 - BRIDGE2_Z1))
	_solid(Vector3(BRIDGE2_X1 + 0.3, Y_LOW + 0.9, b_z), Vector3(0.6, 1.8, BRIDGE2_Z0 - BRIDGE2_Z1))
	_rail(BRIDGE2_Z1 + 0.3, BRIDGE2_Z0 - 0.3, BRIDGE2_X0 + 0.15, Y_LOW, "z")
	_rail(BRIDGE2_Z1 + 0.3, BRIDGE2_Z0 - 0.3, BRIDGE2_X1 - 0.15, Y_LOW, "z")

	# 中继岛乙：界碑 + 正对神殿正面的第一次远眺。
	var c_z := (ISLE_B_Z0 + ISLE_B_Z1) * 0.5
	var cbx := (ISLE_B_X0 + ISLE_B_X1) * 0.5
	_floor(Vector3(cbx, Y_LOW, c_z), Vector2(ISLE_B_X1 - ISLE_B_X0, ISLE_B_Z0 - ISLE_B_Z1))
	_island_underside(cbx, c_z, Y_LOW - 0.5, (ISLE_B_X1 - ISLE_B_X0) * 0.5, 3.4, 11.0)
	_island_drips(cbx, c_z, Y_LOW - 0.5, (ISLE_B_X1 - ISLE_B_X0) * 0.5, 3.3, 4, 5.2)
	for side in [-1.0, 1.0]:
		_solid(Vector3(cbx + side * ((ISLE_B_X1 - ISLE_B_X0) * 0.5 + 0.3), Y_LOW + 0.9, c_z),
			Vector3(0.6, 1.8, ISLE_B_Z0 - ISLE_B_Z1))
	_piece("box", "stone_dark", Vector3(6.0, Y_LOW + 1.1, 11.5), Vector3(1.3, 2.2, 0.42))
	_piece("box", "stone", Vector3(6.0, Y_LOW + 2.3, 11.5), Vector3(1.5, 0.18, 0.6))
	_solid(Vector3(6.0, Y_LOW + 1.1, 11.5), Vector3(1.3, 2.2, 0.5))
	# 界碑刻字：Noto 才有 CJK 字形。
	var stele_text := Label3D.new()
	stele_text.font = CJK_FONT
	stele_text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	stele_text.font_size = 40
	stele_text.pixel_size = 0.005
	stele_text.outline_size = 8
	stele_text.outline_modulate = Color(0.02, 0.02, 0.04, 0.9)
	stele_text.modulate = Color(0.72, 0.68, 0.58)
	stele_text.position = Vector3(6.0, Y_LOW + 1.55, 11.75)
	stele_text.text = "此门不归\n币冕管"
	add_child(stele_text)


# —— C 门房法庭 ——

func _court() -> void:
	var cz := (Z_C_FRONT + Z_C_BACK) * 0.5
	_floor(Vector3(0, Y_LOW, cz), Vector2(HALF_C * 2.0, Z_C_FRONT - Z_C_BACK))
	_island_underside(0, cz, Y_LOW - 0.5, HALF_C * 0.92, 8.6, 20.0)
	_island_drips(0, cz, Y_LOW - 0.5, HALF_C, 8.5, 8, 11.3)
	# 两侧：−X 远侧高墙（把"法庭"圈进体量里），+X 近侧矮栏。
	_piece("box", "chalk", Vector3(-HALF_C - 0.6, Y_LOW + 3.6, cz), Vector3(1.2, 8.8, Z_C_FRONT - Z_C_BACK))
	_solid(Vector3(-HALF_C - 0.6, Y_LOW + 3.6, cz), Vector3(1.2, 8.8, Z_C_FRONT - Z_C_BACK))
	_piece("box", "chalk", Vector3(HALF_C + 0.6, Y_LOW + 0.7, cz), Vector3(1.2, 3.0, Z_C_FRONT - Z_C_BACK))
	_solid(Vector3(HALF_C + 0.6, Y_LOW + 0.7, cz), Vector3(1.2, 3.0, Z_C_FRONT - Z_C_BACK))
	# 后缘（Z 8）：除岛乙口（X −4…8）外拦住，端头正好压在岛乙口边缘。
	_solid(Vector3((ISLE_B_X0 - HALF_C - 0.3) * 0.5, Y_LOW + 0.9, Z_C_FRONT + 0.3),
		Vector3(ISLE_B_X0 + HALF_C + 0.3, 1.8, 0.6))
	_solid(Vector3((ISLE_B_X1 + HALF_C + 0.3) * 0.5, Y_LOW + 0.9, Z_C_FRONT + 0.3),
		Vector3(HALF_C + 0.3 - ISLE_B_X1, 1.8, 0.6))
	# 六张空石椅：椅面 + 靠背 + 前腿，两列各三张，全空。
	for side in [-1.0, 1.0]:
		for i in 3:
			var z: float = -1.0 - float(i) * 2.6
			var x: float = side * 12.5
			var yaw: float = 90.0 * side
			_piece("box", "stone_dark", Vector3(x, Y_LOW + 0.22, z), Vector3(1.0, 0.44, 0.9))
			_piece_xf("box", "stone_dark", Transform3D(
				Basis(Vector3.BACK, deg_to_rad(yaw)).scaled_local(Vector3(0.24, 1.0, 1.0)),
				Vector3(x + side * 0.42, Y_LOW + 0.72, z)))
			_piece("box", "stone_dark", Vector3(x, Y_LOW + 0.1, z + 0.3), Vector3(0.22, 0.2, 0.24))
			_piece("box", "stone_dark", Vector3(x, Y_LOW + 0.1, z - 0.3), Vector3(0.22, 0.2, 0.24))
	# 殿门前的台基与三级踏步：CharacterBody3D 没有抬阶逻辑（第 6 关结论），
	# 全部高差靠两条隐形坡：法庭侧上行（+pitch）、神殿侧下行（−pitch），回程也能爬回来。
	_piece("box", "stone", Vector3(0, Y_LOW + 0.6, -8.0), Vector3(9.0, 1.2, 4.0))
	_piece("box", "stone", Vector3(0, Y_LOW + 0.45, -5.25), Vector3(9.0, 0.9, 0.9))
	_piece("box", "stone", Vector3(0, Y_LOW + 0.3, -4.35), Vector3(9.0, 0.6, 0.9))
	_piece("box", "stone", Vector3(0, Y_LOW + 0.15, -3.45), Vector3(9.0, 0.3, 0.9))
	_solid(Vector3(0, Y_LOW + 0.6, -8.0), Vector3(9.0, 1.2, 4.0))
	var cr_len := 3.0
	var cr_pitch := rad_to_deg(atan(1.2 / cr_len))
	_solid(Vector3(0, Y_LOW + 0.4, -4.5), Vector3(9.0, 0.4, sqrt(cr_len * cr_len + 1.44)),
		Vector3(cr_pitch, 0, 0))
	var hr_len := 3.2
	var hr_pitch := -rad_to_deg(atan(1.2 / hr_len))
	_solid(Vector3(0, Y_LOW + 0.4, -11.6), Vector3(9.0, 0.4, sqrt(hr_len * hr_len + 1.44)),
		Vector3(hr_pitch, 0, 0))
	# 神殿侧的视觉踏步（无碰撞，坡才是可行走面）。
	_piece("box", "stone", Vector3(0, Y_LOW + 0.45, -10.45), Vector3(7.0, 0.9, 0.9))
	_piece("box", "stone", Vector3(0, Y_LOW + 0.3, -11.35), Vector3(7.0, 0.6, 0.9))
	_piece("box", "stone", Vector3(0, Y_LOW + 0.15, -12.25), Vector3(7.0, 0.3, 0.9))
	# 殿门立面（Z −10）：两段墙 + 门楣，中开 6 m 门洞。
	var wall_h := 11.0
	_piece("box", "chalk", Vector3(-10.0, Y_LOW + wall_h * 0.5, Z_C_BACK - 0.6),
		Vector3(14.0, wall_h, 1.2))
	_piece("box", "chalk", Vector3(10.0, Y_LOW + wall_h * 0.5, Z_C_BACK - 0.6),
		Vector3(14.0, wall_h, 1.2))
	_piece("box", "chalk", Vector3(0, Y_LOW + 8.2, Z_C_BACK - 0.6), Vector3(6.8, 5.6, 1.2))
	_solid(Vector3(-10.0, Y_LOW + wall_h * 0.5, Z_C_BACK - 0.6), Vector3(14.0, wall_h, 1.2))
	_solid(Vector3(10.0, Y_LOW + wall_h * 0.5, Z_C_BACK - 0.6), Vector3(14.0, wall_h, 1.2))
	_solid(Vector3(0, Y_LOW + 8.2, Z_C_BACK - 0.6), Vector3(6.8, 5.6, 1.2))
	# 门洞圆拱：9 段，跨度 6.8，起拱 5.2。
	_arc("xy", Vector3(0, Y_LOW + 5.2, Z_C_BACK - 0.6), 3.4, 1.3, 9, "chalk")
	# 两扇深色门板：审判通过后左右滑开。
	for side in [-1.0, 1.0]:
		var door := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.7, 6.2, 0.26)
		door.mesh = box
		door.material_override = palette["door_dark"]
		door.position = Vector3(side * 0.86, Y_LOW + 2.3, Z_C_BACK - 0.55)
		add_child(door)
		_facade_doors.append(door)
	# 门洞隐形闸门：审判未过前拦住。
	_facade_barrier = StaticBody3D.new()
	var barrier_shape := CollisionShape3D.new()
	var barrier_box := BoxShape3D.new()
	# 门洞 6.8 m 宽（X ±3.4），闸门盖满整洞。
	barrier_box.size = Vector3(7.0, 6.4, 0.8)
	barrier_shape.shape = barrier_box
	_facade_barrier.add_child(barrier_shape)
	_facade_barrier.position = Vector3(0, Y_LOW + 2.4, Z_C_BACK)
	add_child(_facade_barrier)


# —— D 空席神殿 ——

func _hall() -> void:
	var hz := (Z_C_BACK + Z_D_BACK) * 0.5
	_floor(Vector3(0, Y_LOW, hz), Vector2(HALF_D * 2.0, Z_C_BACK - Z_D_BACK))
	_island_underside(0, hz, Y_LOW - 0.5, HALF_D * 0.94, 10.6, 22.0)
	_island_drips(0, hz, Y_LOW - 0.5, HALF_D, 10.5, 9, 2.6)
	# 两侧墙：−X 远侧 12 m 高、+X 近侧 5 m（近矮远高，保住场地可读）。
	_piece("box", "chalk", Vector3(-HALF_D - 0.6, Y_LOW + 6.0, hz), Vector3(1.2, 12.0, Z_C_BACK - Z_D_BACK))
	_solid(Vector3(-HALF_D - 0.6, Y_LOW + 6.0, hz), Vector3(1.2, 12.0, Z_C_BACK - Z_D_BACK))
	_piece("box", "chalk", Vector3(HALF_D + 0.6, Y_LOW + 2.5, hz), Vector3(1.2, 5.0, Z_C_BACK - Z_D_BACK))
	_solid(Vector3(HALF_D + 0.6, Y_LOW + 2.5, hz), Vector3(1.2, 5.0, Z_C_BACK - Z_D_BACK))
	# 两列柱：X ±13.5，各 6 根，柱头柱脚。
	for side in [-1.0, 1.0]:
		for i in 6:
			var z: float = -12.5 - float(i) * 3.5
			_piece("round", "chalk", Vector3(side * 13.5, Y_LOW + 4.75, z), Vector3(1.1, 9.5, 1.1))
			_piece("box", "stone_dark", Vector3(side * 13.5, Y_LOW + 9.7, z), Vector3(1.7, 0.5, 1.7))
			_piece("box", "stone_dark", Vector3(side * 13.5, Y_LOW + 0.15, z), Vector3(1.6, 0.3, 1.6))
			_solid(Vector3(side * 13.5, Y_LOW + 4.75, z), Vector3(1.2, 9.5, 1.2))
	# 远墙贴壁扶壁拱：只凸进场 0.8 m，绝不横跨（第 6 关的教训）。
	for z in [-14.5, -19.5, -24.5, -29.5]:
		_arc("zy", Vector3(-HALF_D + 0.55, Y_LOW + 3.4, z), 2.2, 0.8, 7, "stone_dark")
	# 后墙（Z −32）：中开 5.2 m 门洞通露台，左右各留一个龛位。
	var back_h := 11.0
	_piece("box", "chalk", Vector3(-10.3, Y_LOW + back_h * 0.5, Z_D_BACK - 0.6),
		Vector3(15.4, back_h, 1.2))
	_piece("box", "chalk", Vector3(10.3, Y_LOW + back_h * 0.5, Z_D_BACK - 0.6),
		Vector3(15.4, back_h, 1.2))
	_piece("box", "chalk", Vector3(0, Y_LOW + 7.4, Z_D_BACK - 0.6), Vector3(5.2, 7.2, 1.2))
	_solid(Vector3(-10.3, Y_LOW + back_h * 0.5, Z_D_BACK - 0.6), Vector3(15.4, back_h, 1.2))
	_solid(Vector3(10.3, Y_LOW + back_h * 0.5, Z_D_BACK - 0.6), Vector3(15.4, back_h, 1.2))
	_solid(Vector3(0, Y_LOW + 7.4, Z_D_BACK - 0.6), Vector3(5.2, 7.2, 1.2))
	# 空镜壁：真镜框 + 纯黑镜面（roughness 1 / metallic 0——一面不反光的镜）。
	# 必须凸出墙面（墙面在 Z −32.0），埋进墙体就什么也看不见。
	_piece("box", "stone_dark", Vector3(-8.0, Y_LOW + 1.9, Z_D_BACK), Vector3(2.6, 3.8, 0.3))
	_piece("box", "mirror_black", Vector3(-8.0, Y_LOW + 1.9, Z_D_BACK - 0.02), Vector3(2.0, 3.0, 0.14))
	# 王座台：台面正好压在 DAIS_TOP（+1.2）上，三级视觉踏步 + 一条法庭侧隐形坡，
	# 坡两端与台面/地面严格齐平（错 0.27 m 就会变成一道坎，第 6 关的教训）。
	_piece("box", "stone", Vector3(0, Y_LOW + 0.6, -29.0), Vector3(10.0, 1.2, 5.6))
	_piece("box", "stone", Vector3(0, Y_LOW + 0.45, -25.75), Vector3(10.0, 0.9, 0.9))
	_piece("box", "stone", Vector3(0, Y_LOW + 0.3, -24.85), Vector3(10.0, 0.6, 0.9))
	_piece("box", "stone", Vector3(0, Y_LOW + 0.15, -23.95), Vector3(10.0, 0.3, 0.9))
	_solid(Vector3(0, Y_LOW + 0.6, -29.0), Vector3(10.0, 1.2, 5.6))
	var tr_len := 3.0
	var tr_pitch := rad_to_deg(atan(1.2 / tr_len))
	_solid(Vector3(0, Y_LOW + 0.4, -24.7), Vector3(10.0, 0.4, sqrt(tr_len * tr_len + 1.44)),
		Vector3(tr_pitch, 0, 0))
	# 缺席之光：王座上空 8 m 的细冷光柱。
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.radial_segments = 20
	cyl.rings = 1
	cyl.height = 8.0
	cyl.top_radius = 0.45
	cyl.bottom_radius = 0.65
	beam.mesh = cyl
	beam.material_override = palette["absence"]
	# 自发光柱开透明，让"光"读作体积而不是一根白柱。
	var beam_mat := palette["absence"] as StandardMaterial3D
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.albedo_color = Color(0.87, 0.91, 0.95, 0.07)
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam.position = Vector3(0, Y_LOW + 6.4, -29.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)


# —— E 回家之门露台 ——

func _terrace() -> void:
	var tz := (Z_D_BACK + Z_E_BACK) * 0.5
	_floor(Vector3(0, Y_LOW, tz), Vector2(HALF_E * 2.0, Z_D_BACK - Z_E_BACK))
	_island_underside(0, tz, Y_LOW - 0.5, HALF_E * 0.92, 5.5, 15.0)
	_island_drips(0, tz, Y_LOW - 0.5, HALF_E, 5.4, 5, 9.4)
	for side in [-1.0, 1.0]:
		_piece("box", "stone_dark", Vector3(side * (HALF_E + 0.3), Y_LOW + 0.6, tz),
			Vector3(0.6, 1.2, Z_D_BACK - Z_E_BACK))
		_solid(Vector3(side * (HALF_E + 0.3), Y_LOW + 0.6, tz), Vector3(0.6, 1.2, Z_D_BACK - Z_E_BACK))
		_rail(Z_D_BACK - 0.5, Z_E_BACK + 0.5, side * (HALF_E - 0.2), Y_LOW, "z")
	# 露台尽端立面（Z −46）：中开 3.8 m 门洞，回家之门立在门洞里。
	var wall_h := 9.0
	_piece("box", "chalk", Vector3(-7.1, Y_LOW + wall_h * 0.5, Z_E_BACK - 0.6),
		Vector3(9.8, wall_h, 1.2))
	_piece("box", "chalk", Vector3(7.1, Y_LOW + wall_h * 0.5, Z_E_BACK - 0.6),
		Vector3(9.8, wall_h, 1.2))
	_piece("box", "chalk", Vector3(0, Y_LOW + 6.9, Z_E_BACK - 0.6), Vector3(4.4, 4.2, 1.2))
	_solid(Vector3(-7.1, Y_LOW + wall_h * 0.5, Z_E_BACK - 0.6), Vector3(9.8, wall_h, 1.2))
	_solid(Vector3(7.1, Y_LOW + wall_h * 0.5, Z_E_BACK - 0.6), Vector3(9.8, wall_h, 1.2))
	_solid(Vector3(0, Y_LOW + 6.9, Z_E_BACK - 0.6), Vector3(4.4, 4.2, 1.2))
	_arc("xy", Vector3(0, Y_LOW + 4.0, Z_E_BACK - 0.6), 2.2, 1.3, 8, "chalk")
	# 封门板：GLB 门叶盖不满 4.4 m 门洞，审判前用这块深色板把缝堵死，
	# 过审判滑进墙袋（x +5.2，完全让出门洞）——门开的那一下才露出暖光。
	_home_seal = MeshInstance3D.new()
	var seal := BoxMesh.new()
	seal.size = Vector3(4.8, 5.7, 0.2)
	_home_seal.mesh = seal
	_home_seal.material_override = palette["door_dark"]
	_home_seal.position = Vector3(0, Y_LOW + 2.05, Z_E_BACK - 1.0)
	add_child(_home_seal)
	# 立面壁柱 ×4 + 门两侧旗杆，破掉大平墙。
	for x in [-4.6, -2.4, 2.4, 4.6]:
		_piece("box", "stone_dark", Vector3(x, Y_LOW + 3.2, Z_E_BACK - 0.15), Vector3(0.7, 8.0, 0.5))
	# 露台界石 ×4。
	for sx in [-9.0, 9.0]:
		for sz in [-34.5, -44.0]:
			_piece("box", "stone_dark", Vector3(sx, Y_LOW + 0.55, sz), Vector3(0.9, 1.1, 0.9))
	# 门内小室：冻结的除夕。地板必须带碰撞、且延伸进门洞隧道（Z −45.4）以下，
	# 否则玩家跨过门槛那 1.2 m 会踩空掉进虚空。
	_floor(Vector3(0, Y_LOW, -48.3), Vector2(4.6, 5.8), "room_warm")
	_piece("box", "room_warm", Vector3(-2.5, Y_LOW + 2.0, -48.6), Vector3(0.6, 4.0, 5.2))
	_piece("box", "room_warm", Vector3(2.5, Y_LOW + 2.0, -48.6), Vector3(0.6, 4.0, 5.2))
	_piece("box", "room_warm", Vector3(0, Y_LOW + 2.0, -51.4), Vector3(5.6, 4.0, 0.6))
	_piece("box", "room_warm", Vector3(0, Y_LOW + 4.2, -48.8), Vector3(5.6, 0.5, 5.8))
	_solid(Vector3(-2.5, Y_LOW + 2.0, -48.6), Vector3(0.6, 4.0, 5.2))
	_solid(Vector3(2.5, Y_LOW + 2.0, -48.6), Vector3(0.6, 4.0, 5.2))
	_solid(Vector3(0, Y_LOW + 2.0, -51.4), Vector3(5.6, 4.0, 0.6))
	# 门口的隐形闸门：审判未过前挡在门洞。
	# （单独一堵，与殿门闸门分开——两扇门的解锁时机不同。）
	var home_barrier := StaticBody3D.new()
	var hb_shape := CollisionShape3D.new()
	var hb_box := BoxShape3D.new()
	# 门洞 4.4 m 宽，闸门必须盖满整洞（4.8），贴边才挤不过去。
	hb_box.size = Vector3(4.8, 5.4, 0.8)
	hb_shape.shape = hb_box
	home_barrier.add_child(hb_shape)
	home_barrier.position = Vector3(0, Y_LOW + 1.9, Z_E_BACK)
	home_barrier.name = "HomeDoorBarrier"
	add_child(home_barrier)
	_home_barrier = home_barrier


# —— 远景：雾海 + 程序化岛群 + 岛链真模剪影 ——

func _backdrop() -> void:
	# 雾海四层。
	for y in [-7.0, -15.0, -25.0, -37.0]:
		var panel := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(340, 340)
		panel.mesh = plane
		panel.material_override = palette["mist"]
		panel.position = Vector3(0, y, 0)
		panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(panel)
	# 程序化剪影岛群：绕行走链两侧与首尾散开，顶面都压在雾层之下。
	for i in 14:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var x: float = side * (32.0 + fmod(float(i) * 13.7, 56.0))
		var z: float = 58.0 - float(i) * 10.5 + fmod(float(i) * 7.3, 9.0)
		if i == 3:
			z = 74.0  # A 渡口正前方那座：第一眼看见
		var y_top: float = -4.0 - fmod(float(i) * 4.3, 10.0)
		var w: float = 7.0 + fmod(float(i) * 3.1, 9.0)
		var d: float = 5.0 + fmod(float(i) * 2.3, 7.0)
		_piece("box", "far", Vector3(x, y_top, z), Vector3(w, 1.4, d))
		_piece("cone", "far", Vector3(x, y_top - 0.7 - (5.0 + fmod(float(i) * 2.9, 9.0)) * 0.5, z),
			Vector3(w * 0.42, 5.0 + fmod(float(i) * 2.9, 9.0), d * 0.42))
		if i % 3 == 0:
			_piece("spire", "far", Vector3(x + w * 0.2, y_top + 1.8, z),
				Vector3(0.6, 3.6, 0.6))


func _hero_props() -> void:
	# 远景岛链真模 ×3：放大 11—14 倍当剪影，统一压成远灰色。
	for spec in [
		{"at": Vector3(-42, -8.0, 66), "s": 12.0, "yaw": 25.0},
		{"at": Vector3(46, -13.0, -58), "s": 13.0, "yaw": -140.0},
		{"at": Vector3(-54, -5.0, -86), "s": 11.0, "yaw": 80.0},
	]:
		var isles := Glb.place(self, MODEL_ISLES, spec["at"], spec["yaw"], spec["s"])
		if isles != null:
			isles.name = "IslesFar"
			_tint(isles, palette["far"])
			for mi in isles.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 空席王座：D 中轴台面上，放大 1.4 倍 ≈ 5.2 m。
	var throne := Glb.place(self, MODEL_THRONE, Vector3(0, DAIS_TOP, -29.2), -90.0, 1.4)
	if throne != null:
		throne.name = "VacantThrone"
		_tint(throne, palette["throne"])

	# 回家之门：露台尽端门洞，放大 1.75 倍 ≈ 4.0 × 5.6 m——必须盖满 3.8 m 门洞，
	# 小了会在门四周漏出屋内景，审判未过就能偷看。
	_home_door = Glb.place(self, MODEL_GATE, Vector3(0, Y_LOW, Z_E_BACK - 0.55), -90.0, 1.75)
	if _home_door != null:
		_home_door.name = "HomeDoor"

	if graybox:
		return

	# 档案龛：左墙两龛（契约/档案，木门关着）+ 后墙纱幔龛（不装门，遗物外露）。
	for spec in [
		{"at": Vector3(-17.7, Y_LOW, -14.0), "yaw": 90.0, "door": true},
		{"at": Vector3(-17.7, Y_LOW, -24.0), "yaw": 90.0, "door": true},
		{"at": Vector3(8.0, Y_LOW, -31.75), "yaw": 0.0, "door": false},
	]:
		var frame := Glb.place(self, MODEL_FRAME, spec["at"], spec["yaw"], 1.2)
		if frame != null:
			frame.name = "NicheFrame"
			_tint(frame, palette["wood"])
		if bool(spec["door"]):
			var door := Glb.place(self, MODEL_DOOR, spec["at"], spec["yaw"], 1.2)
			if door != null:
				door.name = "NicheDoor"
				_tint(door, palette["door_dark"])

	# 契约卷轴 ×3：龛前石座上，蜡封正本。
	_piece("box", "stone_dark", Vector3(-16.9, Y_LOW + 0.4, -14.0), Vector3(1.3, 0.8, 1.5))
	_piece("box", "stone_dark", Vector3(-16.9, Y_LOW + 0.4, -24.0), Vector3(1.3, 0.8, 1.5))
	for spec in [
		{"at": Vector3(-16.9, Y_LOW + 0.95, -13.7), "yaw": 90.0},
		{"at": Vector3(-16.9, Y_LOW + 0.95, -14.3), "yaw": 96.0},
		{"at": Vector3(-16.9, Y_LOW + 0.95, -23.7), "yaw": 84.0},
	]:
		var scroll := Glb.place(self, MODEL_SCROLL, spec["at"], spec["yaw"], 3.0)
		if scroll != null:
			scroll.name = "ContractScroll"
			_tint(scroll, palette["parchment"])

	# 莉薇娅的纱幔：暗龛腔前挂着一幅象牙白纱幔，微暖光。
	_piece("box", "void", Vector3(8.0, Y_LOW + 1.55, -31.9), Vector3(2.2, 3.1, 0.25))
	var veil := Glb.place(self, MODEL_BANNER, Vector3(8.0, Y_LOW + 0.75, -31.35), 0.0, 1.2)
	if veil != null:
		veil.name = "LiviaVeil"
		_tint(veil, palette["veil"])

	# 桥上旗帜 ×10：甲岛 2、桥 1 两侧 4、桥 2 两侧 2、乙岛 2。
	var banner_spots := [
		Vector3(-2.4, Y_LOW, 26.2), Vector3(2.4, Y_LOW, 21.8),
		Vector3(-2.55, Y_LOW, 36.0), Vector3(2.55, Y_LOW, 32.0),
		Vector3(-2.55, Y_LOW, 29.5), Vector3(2.55, Y_LOW, 38.5),
		Vector3(0.45, Y_LOW, 18.5), Vector3(4.55, Y_LOW, 15.5),
		Vector3(-3.0, Y_LOW, 12.6), Vector3(7.0, Y_LOW, 9.6),
	]
	for i in banner_spots.size():
		var at: Vector3 = banner_spots[i]
		var post := Glb.place(self, MODEL_BANNER, at, 0.0, 1.5)
		if post != null:
			post.name = "BridgeBanner%d" % i
			_tint(post, palette["banner"])

	# 冻结的除夕：长桌 + 四位餐具 + 两只圣杯 + 两支蜡烛，全部冰壳。
	var table := Glb.place(self, MODEL_TABLE, Vector3(0, Y_LOW + 0.06, -48.6), -90.0, 1.1)
	if table != null:
		table.name = "FrozenTable"
		_tint(table, palette["ice"])
	var seat_offset := [-0.72, 0.72]
	for i in 4:
		var px: float = seat_offset[i % 2]
		var pz: float = -49.35 + float(i / 2) * 1.4
		var plate := Glb.place(self, MODEL_PLATE, Vector3(px, Y_LOW + 0.96, pz), 0.0, 1.1)
		if plate != null:
			plate.name = "FrozenPlate%d" % i
			_tint(plate, palette["ice"])
		var knife := Glb.place(self, MODEL_KNIFE,
			Vector3(px + 0.22, Y_LOW + 0.96, pz - 0.14), -90.0, 1.0)
		var fork := Glb.place(self, MODEL_FORK,
			Vector3(px - 0.22, Y_LOW + 0.96, pz - 0.14), -90.0, 1.0)
		if knife != null:
			_tint(knife, palette["ice"])
		if fork != null:
			_tint(fork, palette["ice"])
	for i in 2:
		var cx := -0.34 if i == 0 else 0.34
		var chalice := Glb.place(self, MODEL_CHALICE, Vector3(cx, Y_LOW + 0.96, -49.0), 0.0, 1.0)
		if chalice != null:
			chalice.name = "FrozenChalice%d" % i
			_tint(chalice, palette["ice"])
	for i in 2:
		var cx := -1.0 if i == 0 else 1.0
		var candle := Glb.place(self, MODEL_CANDLE, Vector3(cx, Y_LOW + 0.96, -48.5), 0.0, 1.6)
		if candle != null:
			candle.name = "FrozenCandle%d" % i
			_tint(candle, palette["ice"])
		# 冻结的火苗：静止的发光泪滴——冻结的世界里连火都不动。
		_piece("jewel", "absence", Vector3(cx, Y_LOW + 1.32, -48.5), Vector3(0.09, 0.16, 0.09))


func _tint(node: Node3D, mat: Material) -> void:
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat


# —— 灯光 ——

func _lights() -> void:
	# 冷白月光：全场主光，从 +Z 上方打进（机位同侧，影子往深处拖）。
	var moon := get_node_or_null("MoonLight") as DirectionalLight3D
	if moon == null:
		moon = DirectionalLight3D.new()
		moon.rotation_degrees = Vector3(-55, 22, 0)
		add_child(moon)
	# 渡口灯笼：冷光，唯一"人味"。
	var lantern := OmniLight3D.new()
	lantern.name = "LanternCold"
	lantern.position = Vector3(7.6, Y_A + 2.7, 47.6)
	lantern.light_color = Color("#7f93b8")
	lantern.light_energy = 5.0
	lantern.omni_range = 11.0
	add_child(lantern)
	# 缺席之光：打在空王座上的那束。
	_absence_light = OmniLight3D.new()
	_absence_light.name = "Absence"
	_absence_light.position = Vector3(0, DAIS_TOP + 5.4, -29.0)
	_absence_light.light_color = Color("#dfe8f2")
	_absence_light.light_energy = 1.7
	_absence_light.omni_range = 12.0
	add_child(_absence_light)
	# 档案龛三盏微光：琥珀（契约）/ 冷白（档案）/ 暖白（纱幔）。
	var niche_specs := [
		{"at": Vector3(-15.8, Y_LOW + 1.8, -14.0), "c": "#c9a25c", "e": 2.6, "r": 5.0},
		{"at": Vector3(-15.8, Y_LOW + 1.8, -24.0), "c": "#9fb0cc", "e": 2.2, "r": 5.0},
		{"at": Vector3(8.0, Y_LOW + 2.2, -30.9), "c": "#e8c9a0", "e": 2.6, "r": 5.0},
	]
	for spec in niche_specs:
		var light := OmniLight3D.new()
		light.name = "NicheLight"
		light.position = spec["at"]
		light.light_color = Color(spec["c"])
		light.light_energy = spec["e"]
		light.omni_range = spec["r"]
		add_child(light)
	# 门内暖光 ×2 + 光带：审判通过前不亮。
	for x in [-0.9, 0.9]:
		var warm := OmniLight3D.new()
		warm.name = "HomeWarm"
		warm.position = Vector3(x, Y_LOW + 1.9, -48.6)
		warm.light_color = Color("#ffb46a")
		warm.light_energy = 0.0
		warm.omni_range = 6.5
		add_child(warm)
		_warm_lights.append(warm)
	_warm_strip = MeshInstance3D.new()
	var strip_plane := PlaneMesh.new()
	strip_plane.size = Vector2(1.7, 8.5)
	_warm_strip.mesh = strip_plane
	_warm_strip.material_override = palette["warm_strip"]
	_warm_strip.position = Vector3(0, Y_LOW + 0.03, -42.6)
	_warm_strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_warm_strip)
	# 中庭两盏补光：石椅与应答石需要侧光才读得出。
	for at in [Vector3(-9.0, Y_LOW + 3.4, 2.0), Vector3(9.0, Y_LOW + 3.4, -5.0)]:
		var fill := OmniLight3D.new()
		fill.name = "CourtFill"
		fill.position = at
		fill.light_color = Color("#8fa0c0")
		fill.light_energy = 3.2
		fill.omni_range = 13.0
		add_child(fill)
	# 浮桥段补光：甲乙两岛 + 桥 1 中段 + 露台，冷蓝、低能量，只负责"看得见"。
	var fills := [
		{"at": Vector3(0, Y_LOW + 3.0, 24.0), "e": 2.6, "r": 11.0},
		{"at": Vector3(2.0, Y_LOW + 3.0, 11.0), "e": 2.2, "r": 9.0},
		{"at": Vector3(0, Y_LOW + 3.4, 34.0), "e": 1.8, "r": 10.0},
		{"at": Vector3(0, Y_LOW + 3.6, -40.0), "e": 2.8, "r": 12.0},
	]
	for spec in fills:
		var isle := OmniLight3D.new()
		isle.name = "IsleFill"
		isle.position = spec["at"]
		isle.light_color = Color("#8fa0c0")
		isle.light_energy = spec["e"]
		isle.omni_range = spec["r"]
		add_child(isle)


func _lanterns() -> void:
	# 渡口灯笼的实体：柱 + 灯头（冷光罩）。
	_piece("round", "gold", Vector3(7.6, Y_A + 1.35, 47.6), Vector3(0.2, 2.7, 0.2))
	_piece("box", "absence", Vector3(7.6, Y_A + 2.8, 47.6), Vector3(0.4, 0.5, 0.4))
	# 桥与岛的旗杆已在 hero_props 里随旗摆放，这里补旗杆底座。
	for at in [Vector3(-2.4, Y_LOW, 26.2), Vector3(2.4, Y_LOW, 21.8), Vector3(-2.55, Y_LOW, 36.0),
			Vector3(2.55, Y_LOW, 32.0), Vector3(-2.55, Y_LOW, 29.5), Vector3(2.55, Y_LOW, 38.5),
			Vector3(0.45, Y_LOW, 18.5), Vector3(4.55, Y_LOW, 15.5), Vector3(-3.0, Y_LOW, 12.6),
			Vector3(7.0, Y_LOW, 9.6)]:
		_piece("round", "gold", Vector3(at.x, Y_LOW + 1.6, at.z), Vector3(0.16, 3.2, 0.16))
		_solid(Vector3(at.x, Y_LOW + 0.8, at.z), Vector3(0.4, 1.6, 0.4))


# —— 门房审判 ——

const QUESTIONS := [
	"问一。「你带着几个名字进门？」两块应答石——选空的那块。",
	"问二。「你在旧世界欠了谁？」空着的手，不欠账。",
	"问三。「你想从空席带走什么？」空席不给出，也不收回。",
	"「门开着。空着的手，才推得动。」",
]

func _judgment() -> void:
	if not combat_enabled and not graybox:
		pass  # 走查时也摆门房，只是不接战斗
	# 门房：立在台基上正对来路（台面 y = Y_LOW + 1.2）。
	_keeper = Glb.place(self, KEEPER_GLB, Vector3(0, Y_LOW + 1.25, -8.0), -90.0, 1.0)
	if _keeper != null:
		_keeper.name = "Keeper"
		var players := _keeper.find_children("*", "AnimationPlayer", true, false)
		if players.size() > 0:
			_keeper_anim = players[0] as AnimationPlayer
	# 门房的话：一个交互点，文本随审判进度换。
	_keeper_word = Area3D.new()
	_keeper_word.set_script(Interactable)
	_keeper_word.position = Vector3(0, Y_LOW + 1.2, -8.0)
	_keeper_word.set("title", "门房")
	_keeper_word.set("body", QUESTIONS[0])
	add_child(_keeper_word)
	if not combat_enabled:
		return
	# 三对应答石：左刻名、右留空。
	var stone_specs := [
		{"z": 3.5, "carved": "万民之名"},
		{"z": 0.5, "carved": "一枚旧币"},
		{"z": -2.5, "carved": "圣油与账册"},
	]
	for i in stone_specs.size():
		var spec: Dictionary = stone_specs[i]
		for side in [-1.0, 1.0]:
			var x: float = side * 5.0
			var is_empty: bool = side > 0.0
			var stone := Area3D.new()
			stone.set_script(AnswerStone)
			stone.position = Vector3(x, Y_LOW, spec["z"])
			stone.set("is_empty", is_empty)
			stone.set("carved", "" if is_empty else spec["carved"])
			stone.name = "Stone_Q%d_%s" % [i + 1, "empty" if is_empty else "named"]
			add_child(stone)
			stone.connect(&"chosen", _on_stone_chosen.bind(i))
			_stones.append(stone)
			# 石头本体：批处理的碑体。
			_piece("box", "stone_dark", Vector3(x, Y_LOW + 0.8, spec["z"]),
				Vector3(1.2, 1.6, 0.55))
			_piece("box", "stone", Vector3(x, Y_LOW + 1.68, spec["z"]),
				Vector3(1.4, 0.16, 0.75))
			_solid(Vector3(x, Y_LOW + 0.8, spec["z"]), Vector3(1.2, 1.6, 0.6))


func _on_stone_chosen(stone: Area3D, index: int) -> void:
	if _passed:
		return
	if bool(stone.get("is_empty")):
		stone.call(&"light_up")
		_answered_right += 1
		# 答完问一报问二、答完问二报问三、答完问三报收尾——索引跟住已答数。
		if _keeper_word != null:
			_keeper_word.set("body", QUESTIONS[minf(_answered_right, QUESTIONS.size() - 1)])
		if _answered_right >= 3:
			_pass_judgment()
	else:
		stone.call(&"mark_wrong")
		Audio.play(&"room_clear")
		# 只在 idle 时手动开波：_run 没有 idle 守卫，重复答错会重入协程重复刷怪。
		if _runner != null and String(_runner.call(&"state_of", "q%d" % (index + 1))) == "idle":
			_runner.call(&"_run", "q%d" % (index + 1))
		# 答错不锁死：1.2 s 后石头复位，可以再选。
		get_tree().create_timer(1.2).timeout.connect(func() -> void:
			if is_instance_valid(stone):
				stone.call(&"reset_choice"))


func _pass_judgment() -> void:
	if _passed:
		return
	_passed = true
	Audio.play(&"portal_unlock")
	if _keeper_anim != null:
		var anim := _keeper_anim.get_animation("Judgement_GrantPassage")
		if anim != null:
			anim.loop_mode = Animation.LOOP_NONE
			_keeper_anim.play("Judgement_GrantPassage")
	# 殿门左右滑开 + 撤闸。
	for i in _facade_doors.size():
		var door := _facade_doors[i]
		var side: float = -1.0 if i == 0 else 1.0
		var tween := create_tween()
		tween.tween_property(door, "position:x", door.position.x + side * 1.9, 1.4) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if _facade_barrier != null:
		_facade_barrier.queue_free()
		_facade_barrier = null
	# E 区门口的隐形闸门也要撤——门板滑开只是视觉，这堵墙才是真正挡路的。
	if _home_barrier != null and is_instance_valid(_home_barrier):
		_home_barrier.queue_free()
		_home_barrier = null
	# 回家之门滑进墙里（套门，平移开门），封门板随行——必须滑过门洞边缘（X 2.2）。
	if _home_door != null:
		var home_tween := create_tween()
		home_tween.tween_interval(0.6)
		home_tween.tween_property(_home_door, "position:x", 5.2, 1.8) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if _home_seal != null:
		var seal_tween := create_tween()
		seal_tween.tween_interval(0.6)
		seal_tween.tween_property(_home_seal, "position:x", 5.25, 1.8) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if _exit_node != null:
		_exit_node.set("monitoring", true)


# —— 档案交互 ——

func _lore() -> void:
	_lore_at("LoreContract", Vector3(-15.6, Y_LOW, -14.0), "灯芯契约原件",
		"卖身契的正本压在龛里，蜡封完好。担保人一栏空着——本该写着灰穗村。\n有人抽走了担保，抽走的那页还留着一道新鲜的折痕。")
	_lore_at("LoreNames", Vector3(-15.6, Y_LOW, -24.0), "烧掉两次名字",
		"档案记着一个名字：第一次烧，是成为不焚者；第二次烧，是付名契的账。\n两次的火漆印来自同一个印钮——帷母的。")
	_lore_at("LoreVeil", Vector3(8.0, Y_LOW, -30.6), "莉薇娅的纱幔",
		"叠得整整齐齐的旧纱幔，边缘绣着一圈细密的村庄地图。\n每一轮的路线都绣在里面——她一直记得每一轮。\n「别救我」的真正意思，是怕他替她上灯座。")
	_lore_at("LoreMirror", Vector3(-8.0, Y_LOW, -31.4), "空镜壁",
		"一面镶着真银框的镜子。镜面是黑的，照不出任何东西。\n你翻遍自己的记忆，也找不到任何一面镜子。\n——空席不收名字，也不退回影子。")
	_lore_at("LoreStele", Vector3(6.0, Y_LOW, 11.5), "界碑",
		"碑上只刻一行小字：「此门不归币冕管。」\n币冕在第 2 关说过：有一扇门不归我管。就是这扇。")
	_lore_at("LoreCandelabrum", Vector3(-3.0, Y_LOW, 24.0), "无火烛台",
		"三支白烛，一支也没有点。\n空席的殿里不点灯——光只给空出来的位置。")


func _lore_at(node_name: String, at: Vector3, title: String, body: String) -> void:
	var area := Area3D.new()
	area.name = node_name
	area.position = at
	area.set_script(Interactable)
	area.set("title", title)
	area.set("body", body)
	add_child(area)


# —— 出口与战斗 ——

func _exit_gate() -> void:
	var gate := Area3D.new()
	_exit_node = gate
	gate.name = "ExitGate"
	gate.position = Vector3(0, Y_LOW + 1.0, -47.8)
	gate.set_script(preload("res://scripts/levels/exit_gate.gd"))
	gate.set("level_index", 12)
	gate.set("scene_title", "空席")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.4, 2.6, 1.4)
	shape.shape = box
	gate.add_child(shape)
	add_child(gate)
	# 审判未过前出口不响应；过审判由 _pass_judgment 打开。
	gate.set("monitoring", false)


func _combat() -> void:
	_runner = Runner.new()
	_runner.name = "Encounters"
	add_child(_runner)
	_runner.setup(get_node_or_null("Player") as Node3D, 13)
	_runner.add_checkpoint(Vector3(0, Y_A + 0.06, 50.0), Vector3(16, 5, 5))
	_runner.add_checkpoint(Vector3(0, Y_LOW + 0.06, 5.5), Vector3(24, 4, 3))
	_runner.add_checkpoint(Vector3(0, Y_LOW + 0.06, -11.5), Vector3(20, 4, 3))
	# 答错才出怪：三个遭遇的触发区摆好后立即闭嘴（monitoring 关掉），
	# 由应答石手动 _run()。
	_runner.add_encounter({
		"id": "q1",
		"trigger": {"center": Vector3(0, Y_A + 30.0, 50.0), "size": Vector3(4, 4, 4)},
		"waves": [{
			"kinds": ["grunt", "grunt", "grunt", "grunt"],
			"spawns": [
				Vector3(-14.0, Y_LOW, -2.0), Vector3(14.0, Y_LOW, -2.0),
				Vector3(-14.0, Y_LOW, -6.0), Vector3(14.0, Y_LOW, -6.0),
			],
		}],
	})
	_runner.add_encounter({
		"id": "q2",
		"trigger": {"center": Vector3(0, Y_A + 30.0, 50.0), "size": Vector3(4, 4, 4)},
		"waves": [{
			"kinds": ["grunt", "grunt", "grunt", "shooter", "shooter"],
			"spawns": [
				Vector3(-13.0, Y_LOW, -4.0), Vector3(0.0, Y_LOW, -6.5), Vector3(13.0, Y_LOW, -4.0),
				Vector3(-15.5, Y_LOW, -7.0), Vector3(15.5, Y_LOW, -7.0),
			],
		}],
	})
	_runner.add_encounter({
		"id": "q3",
		"trigger": {"center": Vector3(0, Y_A + 30.0, 50.0), "size": Vector3(4, 4, 4)},
		"waves": [{
			"kinds": ["brute", "grunt", "grunt", "grunt"],
			"spawns": [
				Vector3(0.0, Y_LOW, -7.0), Vector3(-12.0, Y_LOW, -3.0),
				Vector3(12.0, Y_LOW, -3.0), Vector3(0.0, Y_LOW, 5.5),
			],
		}],
	})
	for id in ["q1", "q2", "q3"]:
		var trigger := _runner.find_child("Trigger_" + id, true, false) as Area3D
		if trigger != null:
			trigger.monitoring = false
