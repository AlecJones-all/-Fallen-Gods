extends Node3D
## 第 8 关：腺海 —— P0 灰盒
##
## 由岸入海，Z 轴单向推进：
##   A 落潮石阶 (+56…+42, y 2.6 → 0，26 宽，两侧是 2.6 m 高的台肩)
##   B 腺滩     (+42…+14, y 0)
##   C 潮水中庭 (+14…−14, y 0；两侧 13 m 以外是 5° 漫坡的潮间带)
##   D 对饮礁台 (−14…−30, 升到 +0.8，18 宽，三面被水包围)
##   E 深海腺柱林 (−30…−96, 不可走，海面 −0.3 上下呼吸 ±0.25)
## 总长 152 m、可走约 2,500 ㎡。
##
## 三条 P0 约定（都是第 4/6 关踩过的坑，这里直接照做）：
## 1. 视觉踏步**不做碰撞**，整段用不可见斜坡当可行走面。CharacterBody3D 没有抬阶逻辑，
##    0.3 m 踏步就挡住单位；斜坡两端必须严格齐平，多铺 0.2 m 会在顶端翘出一道坎。
## 2. 岸线是**程序化连续网格**，不是摆 GLB。岸缘地形件单块只有 0.42×0.96 m，
##    上一版试玩按 6× 每 6 m 摆一块，每块实际只有 2.5 m 宽 → 岸线是断续礁块。
##    GLB 留到 P1 当接缝装饰。
## 3. 水面是一整块平面，深浅靠 shader 的离岸距离分层，不靠深度缓冲（正交相机下没意义）。

@export var graybox := false
## 走查时把潮位钉死（0 = 低潮 / 1 = 高潮，负值 = 正常呼吸）。
@export var tide_freeze := -1.0

const SEA_SHADER := preload("res://assets/materials/gland_sea_surface.gdshader")
const SHORE_SHADER := preload("res://assets/materials/gland_shore.gdshader")
const FLESH_SHADER := preload("res://assets/materials/gland_flesh.gdshader")
const FAR_SHADER := preload("res://assets/materials/gland_far.gdshader")
## 用 preload 而不是 class_name：本机编辑器导入队列不工作，全局类缓存不会更新。
const GlbScene := preload("res://scripts/art/glb_scene.gd")
const Interactable := preload("res://scripts/levels/interactable.gd")
const GLB_TIDE_NODE := "res://assets/art/levels/gland_sea/answer_tide_node.glb"
const GLB_SHORE_ROCK := "res://art/environments/腺海岸线/骨膜岩石.glb"
const GLB_GLAND := "res://art/environments/腺海岸线/腺体组织.glb"
const SAND_TEX := "res://art/environments/腺海岸线/腺海岸线地面.png"

# —— 分区尺寸 ——
const HALF_A := 13.0
const HALF_SHOULDER := 32.0
const HALF_D := 9.0
const SHELF_IN := 11.0
const SHELF_Y := -0.95
const Z_A_FRONT := 56.0
const Z_A_LANDING := 52.0
const Z_A_BACK := 42.0
const Z_BACK_APRON := 63.0
const Z_B_BACK := 14.0
const Z_C_BACK := -14.0
const Z_D_RAMP := -17.5
const Z_D_BACK := -30.0
const Z_SEA_BACK := -96.0
const Y_A := 2.6
const Y_D := 0.8
const STEP_RISE := 0.2
const BANK_DROP := 3.4

const TIDE_LOW := -0.55
const TIDE_HIGH := -0.03
const TIDE_PERIOD := 20.0
const ORTHO := 27.0

var palette := {}
var batches := {}
var shapes := {}
var _water: MeshInstance3D
var _water_mat: ShaderMaterial
var _clock := 0.0
var _liquid_mat: StandardMaterial3D
var _shore_mat: ShaderMaterial
var _liquids: Array[MeshInstance3D] = []
var _coin: MeshInstance3D
var _drink_word: Area3D
var _drink_t := -1.0


func get_floor_number() -> int:
	return 8


func get_level_title() -> String:
	return "第 8 层 · 腺海"


func get_objective_hint() -> String:
	return "沿海岸走到礁台 · 与海对饮"


func _ready() -> void:
	add_to_group(&"dungeon")
	var rig := get_node_or_null("CameraRig")
	if rig != null:
		rig.set("ortho_override", ORTHO)
		# 45° 斜看：岸线的两条斜边 + 礁台的中轴才会在画面里交叉，
		# 正对着看（yaw 0）会把 34 m 宽的滩面压成一条横带。
		rig.rotation_degrees = Vector3(-44, 26, 0)

	shapes = {"box": BoxMesh.new(), "boulder": _boulder_mesh(), "column": _column_mesh()}
	_materials()

	_grounds()
	_beach()
	_reef()
	_banks()
	_details()
	_sea()
	_far_columns()
	_lights()
	_hero_props()
	_limits()
	_flush()


func _process(delta: float) -> void:
	_clock += delta
	var tide: float
	if tide_freeze >= 0.0:
		tide = clampf(tide_freeze, 0.0, 1.0)
	else:
		tide = 0.5 - 0.5 * cos(fmod(_clock / TIDE_PERIOD, 1.0) * TAU)
	var level := lerpf(TIDE_LOW, TIDE_HIGH, tide)
	if _water != null:
		_water.position.y = level
	# 湿沙带跟着水位爬：这是"潮水在动"唯一能被看见的地方
	if _shore_mat != null:
		_shore_mat.set_shader_parameter("wet_level", level)
	if _water_mat != null:
		_water_mat.set_shader_parameter("tide", tide)
	# 对饮台的"饮"：两盏液面与心跳同拍，海那一侧慢半拍
	var pulse := 0.5 + 0.5 * sin(_clock * TAU / 12.0)
	if _liquid_mat != null:
		_liquid_mat.emission_energy_multiplier = 0.55 + pulse * 1.15
	# 腺体的"呼吸"交给 gland_flesh.gdshader 沿法线做；
	# 之前用整体缩放，整块肉在抖，像贴纸被人推了一下。
	if _drink_t >= 0.0:
		_tick_drink(delta)


# —— 网格与材质 ——

func _boulder_mesh() -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 9
	mesh.rings = 5
	mesh.radius = 0.5
	mesh.height = 1.0
	return mesh


## 远景腺柱：上细下粗的锥柱，顶端不封盖（封盖在俯视下会被顶光打成白斑）。
func _column_mesh() -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 9
	mesh.rings = 1
	mesh.height = 1.0
	mesh.top_radius = 0.34
	mesh.bottom_radius = 1.0
	mesh.cap_top = false
	mesh.cap_bottom = true
	return mesh


func _materials() -> void:
	var sand := _image_texture(SAND_TEX)
	# 源贴图整体偏洋红。颜色是**乘在贴图上**的，贴图本身亮度只有 0.3—0.6，
	# 所以基色要给到接近白，靠色相偏移压饱和，靠亮度留住细节。
	_shore_mat = ShaderMaterial.new()
	_shore_mat.shader = SHORE_SHADER
	_shore_mat.set_shader_parameter("sand_tex", sand)
	_shore_mat.set_shader_parameter("tint", Color("#e4dcec"))
	_shore_mat.set_shader_parameter("tex_scale", 0.4)
	_shore_mat.set_shader_parameter("wet_band", 0.35)
	palette["sand"] = _shore_mat
	palette["wet"] = _standard("wet", "#4d505f", sand, 0.26, 0.085)
	# 崖面**不**用滩面那套着色器：崖壁整段沉在水下，`wet` 恒为 1，
	# 整面会被压成一条黑带，岸线的厚度就丢了。这里回到三平面沙 + 双面。
	var bank := _standard("bank", "#8f8a98", sand, 0.78, 0.3)
	bank.cull_mode = BaseMaterial3D.CULL_DISABLED
	palette["step"] = _standard("step", "#cfc7dc", sand, 0.86, 0.4)
	var riser := _standard("riser", "#332b38", null, 1.0)
	riser.cull_mode = BaseMaterial3D.CULL_DISABLED
	palette["rock"] = _standard("rock", "#6b6474", sand, 0.86, 0.2)
	palette["dark"] = _standard("dark", "#151a24", null, 1.0)
	var far := ShaderMaterial.new()
	far.shader = FAR_SHADER
	palette["far"] = far


func _standard(key: String, color: String, texture: Texture2D, roughness := 0.9,
		uv_scale := 0.1) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.roughness = roughness
	mat.metallic = 0.0
	if texture != null:
		mat.albedo_texture = texture
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE * uv_scale
	palette[key] = mat
	return mat


## 本机编辑器导入队列不工作，贴图一律绕过 `load()` 直接读文件。
func _image_texture(path: String) -> Texture2D:
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	if image == null or image.is_empty():
		push_error("腺海：读不到贴图 " + path)
		return null
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


# —— 台肩与石阶 ——

func _grounds() -> void:
	_flat(HALF_A, Z_A_LANDING, Z_A_FRONT, Y_A, "sand")
	# 行走面是一条不可见的斜坡；可见的踏步是实心叠块。
	# 上一版把踏步做成压在斜坡上的薄板，两者几乎共面，40° 俯角下整段阶梯读成一片平板。
	_ramp_z(Z_A_LANDING, Y_A, Z_A_BACK, 0.0, HALF_A, "sand", false)
	_stairs_visual()

	# 两侧台肩 + 背后收口：石阶是从 2.6 m 高的台地里切下去的一条槽，
	# 不是一块悬空的板。这是第一帧的全部内容。
	for side: float in [-1.0, 1.0]:
		_flat_between(HALF_A, HALF_SHOULDER, side, Z_A_BACK, Z_A_FRONT, Y_A, "sand")
	_flat(HALF_SHOULDER, Z_A_FRONT, Z_BACK_APRON, Y_A, "sand")

	# 槽壁：挡人，同时让"切下去"这件事看得见
	for side: float in [-1.0, 1.0]:
		_piece("box", "bank", Vector3(side * (HALF_A + 0.2), Y_A + 0.45, (Z_A_BACK + Z_A_FRONT) * 0.5),
			Vector3(0.4, 0.9, Z_A_FRONT - Z_A_BACK))
		_solid(Vector3(side * (HALF_A + 0.2), Y_A + 0.45, (Z_A_BACK + Z_A_FRONT) * 0.5),
			Vector3(0.4, 0.9, Z_A_FRONT - Z_A_BACK))


func _stairs_visual() -> void:
	var steps := int(round(Y_A / STEP_RISE))
	var tread: float = (Z_A_LANDING - Z_A_BACK) / float(steps)
	var tv := PackedVector3Array()
	var tn := PackedVector3Array()
	var ti := PackedInt32Array()
	var rv := PackedVector3Array()
	var rn := PackedVector3Array()
	var ri := PackedInt32Array()
	var sv := PackedVector3Array()
	var sn := PackedVector3Array()
	var si := PackedInt32Array()
	for i in steps:
		var z_hi: float = Z_A_LANDING - float(i) * tread
		var z_lo: float = z_hi - tread
		var y: float = Y_A - float(i) * STEP_RISE
		# 踏面
		var b := tv.size()
		tv.append(Vector3(-HALF_A, y, z_hi))
		tv.append(Vector3(HALF_A, y, z_hi))
		tv.append(Vector3(-HALF_A, y, z_lo))
		tv.append(Vector3(HALF_A, y, z_lo))
		for k in 4:
			tn.append(Vector3.UP)
		ti.append_array(PackedInt32Array([b, b + 2, b + 1, b + 1, b + 2, b + 3]))
		# 接触影：平铺在踏面后缘的一条暗带。
		# 竖直踢面在 40—90° 俯视下投影面积接近零，上一版做了整面黑色踢面，
		# 从计划视图和游戏镜头里都完全看不见——必须用**平铺的**暗带才读得出来
		# （第 6 关的 6 cm 接触影就是这个道理）。
		var c := rv.size()
		rv.append(Vector3(-HALF_A, y + 0.004, z_lo))
		rv.append(Vector3(HALF_A, y + 0.004, z_lo))
		rv.append(Vector3(-HALF_A, y + 0.004, z_lo + 0.10))
		rv.append(Vector3(HALF_A, y + 0.004, z_lo + 0.10))
		for k in 4:
			rn.append(Vector3.UP)
		ri.append_array(PackedInt32Array([c, c + 2, c + 1, c + 1, c + 2, c + 3]))
		# 踢面：留给低机位，竖直面在 20° 以下才看得到
		var d := sv.size()
		sv.append(Vector3(-HALF_A, y, z_lo))
		sv.append(Vector3(HALF_A, y, z_lo))
		sv.append(Vector3(-HALF_A, y - STEP_RISE, z_lo))
		sv.append(Vector3(HALF_A, y - STEP_RISE, z_lo))
		for k in 4:
			sn.append(Vector3.BACK)
		si.append_array(PackedInt32Array([d, d + 1, d + 2, d + 1, d + 3, d + 2]))

	# 两个面：0 = 踏面（沙），1 = 踢面（近黑）
	var stair := MeshInstance3D.new()
	stair.name = "Stairs"
	stair.mesh = _three_surface(tv, tn, ti, rv, rn, ri, sv, sn, si)
	# 必须先挂 mesh 再设 surface override：mesh 为空时 surface 列表还是空的。
	stair.set_surface_override_material(0, palette["step"])
	stair.set_surface_override_material(1, palette["riser"])
	stair.set_surface_override_material(2, palette["riser"])
	add_child(stair)


# —— 岸线：程序化连续面 ——

## 岸缘半宽随 Z 起伏：两条不同周期的正弦叠加，避免一眼看出"波浪是画的"。
func _shore_w(z: float) -> float:
	return 14.8 + 1.6 * sin(z * 0.41 + 0.7) + 0.8 * sin(z * 0.17 - 1.9)


func _beach() -> void:
	var z0 := Z_A_BACK
	var z1 := Z_C_BACK
	var rows := 96
	var cols := 24
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	for r in rows + 1:
		var z := lerpf(z0, z1, float(r) / float(rows))
		var w := _shore_w(z)
		for c in cols + 1:
			var t := -1.0 + 2.0 * float(c) / float(cols)
			var x := t * w
			var y := 0.0
			var n := Vector3.UP
			if absf(x) > SHELF_IN:
				# 潮间带：从 0 线性落到 −0.35。漫坡而不是台阶——0.35 m 的竖直落差
				# 会直接把玩家挡在滩面上，潮间带就变成"看得见走不进去"。
				var k := (absf(x) - SHELF_IN) / maxf(w - SHELF_IN, 0.01)
				y = SHELF_Y * k
				var slope := SHELF_Y / maxf(w - SHELF_IN, 0.01)
				n = Vector3(-slope * signf(x), 1.0, 0.0).normalized()
			verts.append(Vector3(x, y, z))
			normals.append(n)
			uvs.append(Vector2(x * 0.12, z * 0.12))

	for r in rows:
		for c in cols:
			var a := r * (cols + 1) + c
			var b := a + 1
			var d := a + cols + 1
			var e := d + 1
			# Godot 的正面是**顺时针**：a→d（−Z）再 a→b（+X）。
			# 上一版按逆时针铺，整块滩面被背面剔除，画面里只剩悬空的石头。
			indices.append_array(PackedInt32Array([a, d, b, b, d, e]))

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var inst := MeshInstance3D.new()
	inst.name = "Beach"
	inst.mesh = mesh
	inst.material_override = palette["sand"]
	add_child(inst)
	_ground_solid(mesh)


## 岸壁：沿同一条岸线往下落 3.4 m，纯视觉（挡人的是 `_limits()` 的隐形墙）。
func _banks() -> void:
	var z0 := Z_A_BACK
	var z1 := Z_C_BACK
	var rows := 96
	for side: float in [-1.0, 1.0]:
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var indices := PackedInt32Array()
		for r in rows + 1:
			var z := lerpf(z0, z1, float(r) / float(rows))
			var x := side * _shore_w(z)
			verts.append(Vector3(x, SHELF_Y, z))
			verts.append(Vector3(x, SHELF_Y - BANK_DROP, z))
			normals.append(Vector3(side, 0.0, 0.0))
			normals.append(Vector3(side, 0.0, 0.0))
		for r in rows:
			var a := r * 2
			indices.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var inst := MeshInstance3D.new()
		inst.name = "Bank%s" % ("E" if side > 0.0 else "W")
		inst.mesh = mesh
		inst.material_override = palette["bank"]
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)

	# 台地到滩面的那道崖：Z = +42，被石阶槽切成左右两段
	for side: float in [-1.0, 1.0]:
		var mid := (HALF_A + HALF_SHOULDER) * 0.5 * side
		_piece("box", "bank", Vector3(mid, Y_A - (Y_A + 1.0) * 0.5, Z_A_BACK - 0.25),
			Vector3(HALF_SHOULDER - HALF_A, Y_A + 1.0, 0.5))


# —— 礁台 ——

## 礁台半宽：从滩口 10 m 收到海端 6.6 m，带一点起伏——直的礁台俯视下像一块跳板。
func _reef_w(z: float) -> float:
	var t := clampf((Z_C_BACK - z) / (Z_C_BACK - Z_D_BACK), 0.0, 1.0)
	return lerpf(10.0, 6.6, t) + 0.5 * sin(z * 0.7)


func _reef_y(z: float) -> float:
	if z <= Z_D_RAMP:
		return Y_D
	return Y_D * (Z_C_BACK - z) / (Z_C_BACK - Z_D_RAMP)


func _reef() -> void:
	# 礁台做成和滩面同一种网格（宽度随 Z 收窄），
	# 之前用"矩形平台 + 三面盒子"拼，接缝处会横出一块悬空的薄板。
	var rows := 40
	var cols := 6
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for r in rows + 1:
		var z := lerpf(Z_C_BACK, Z_D_BACK, float(r) / float(rows))
		var w := _reef_w(z)
		var y := _reef_y(z)
		for c in cols + 1:
			var t := -1.0 + 2.0 * float(c) / float(cols)
			verts.append(Vector3(t * w, y, z))
			normals.append(Vector3.UP)
			uvs.append(Vector2(t * w * 0.12, z * 0.12))
	for r in rows:
		for c in cols:
			var a := r * (cols + 1) + c
			var b := a + 1
			var d := a + cols + 1
			var e := d + 1
			indices.append_array(PackedInt32Array([a, d, b, b, d, e]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var inst := MeshInstance3D.new()
	inst.name = "Reef"
	inst.mesh = mesh
	inst.material_override = palette["sand"]
	add_child(inst)
	_ground_solid(mesh)

	# 礁阶：两级 0.4 m，纯视觉（行走面是网格本身）
	for i in 2:
		var z_edge: float = Z_C_BACK - float(i) * 0.9
		_piece("box", "step", Vector3(0.0, (float(i) + 1) * 0.4 - 0.5, z_edge - 0.45),
			Vector3(_reef_w(z_edge) * 1.9, 1.0, 0.86))

	# 三面崖：沿同一条收窄曲线落下去
	_reef_bank()


func _reef_bank() -> void:
	var rows := 40
	for side: float in [-1.0, 1.0]:
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var indices := PackedInt32Array()
		for r in rows + 1:
			var z := lerpf(Z_C_BACK, Z_D_BACK, float(r) / float(rows))
			var x := side * _reef_w(z)
			var y := _reef_y(z)
			verts.append(Vector3(x, y, z))
			verts.append(Vector3(x, y - BANK_DROP, z))
			normals.append(Vector3(side, 0.0, 0.0))
			normals.append(Vector3(side, 0.0, 0.0))
		for r in rows:
			var a := r * 2
			indices.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
		var inst := MeshInstance3D.new()
		inst.mesh = _mesh_from(verts, normals, indices)
		inst.material_override = palette["bank"]
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
	# 海端封口
	_piece("box", "bank", Vector3(0.0, Y_D - BANK_DROP * 0.5, Z_D_BACK - 0.2),
		Vector3(_reef_w(Z_D_BACK) * 2.0 + 0.6, BANK_DROP, 0.4))


func _three_surface(tv: PackedVector3Array, tn: PackedVector3Array, ti: PackedInt32Array,
		rv: PackedVector3Array, rn: PackedVector3Array, ri: PackedInt32Array,
		sv: PackedVector3Array, sn: PackedVector3Array, si: PackedInt32Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var a0 := []
	a0.resize(Mesh.ARRAY_MAX)
	a0[Mesh.ARRAY_VERTEX] = tv
	a0[Mesh.ARRAY_NORMAL] = tn
	a0[Mesh.ARRAY_INDEX] = ti
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a0)
	var a1 := []
	a1.resize(Mesh.ARRAY_MAX)
	a1[Mesh.ARRAY_VERTEX] = rv
	a1[Mesh.ARRAY_NORMAL] = rn
	a1[Mesh.ARRAY_INDEX] = ri
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a1)
	var a2 := []
	a2.resize(Mesh.ARRAY_MAX)
	a2[Mesh.ARRAY_VERTEX] = sv
	a2[Mesh.ARRAY_NORMAL] = sn
	a2[Mesh.ARRAY_INDEX] = si
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2)
	return mesh


func _mesh_from(verts: PackedVector3Array, normals: PackedVector3Array,
		indices: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	if normals.size() == verts.size():
		arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _details() -> void:
	# 占位球已在 P1 退役：骨膜岩石 / 腺体组织 GLB 落位后，
	# 再叠一层近黑的低面球只会在地面上打出一堆"洞"。
	# 这里留给 P2 的碎珊瑚与骨片。
	pass


# —— 海面 ——

func _sea() -> void:
	var sea := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	# 一块平面盖住两侧海湾 + 正前方 96 m 深海；陆地在上面，水只从边缘露出来。
	surface.size = Vector2(300.0, 210.0)
	surface.subdivide_width = 24
	surface.subdivide_depth = 24
	sea.mesh = surface
	sea.name = "Sea"
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = SEA_SHADER
	_water_mat.set_shader_parameter("shore_z", Z_D_BACK)
	_water_mat.set_shader_parameter("shore_x", SHELF_IN + 3.0)
	_water_mat.set_shader_parameter("shallow_band", 16.0)
	sea.material_override = _water_mat
	sea.position = Vector3(0.0, (TIDE_LOW + TIDE_HIGH) * 0.5, -35.0)
	add_child(sea)
	_water = sea


func _far_columns() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 88
	# 远景腺柱林：全部不可走，只负责"海没有尽头"。材质压到近黑，靠雾拉开层次。
	# 最近的柱子要压到 −34 起：正交 44° 俯角下，礁台端点的画面纵深只到约 −44，
	# 柱子全堆在 −42 以外，从对饮台上根本看不到"海没有尽头"。
	for i in 15:
		var x := rng.randf_range(-70.0, 70.0)
		var z := rng.randf_range(Z_D_BACK - 4.0, Z_SEA_BACK + 8.0)
		var h := rng.randf_range(20.0, 46.0)
		var r := rng.randf_range(2.6, 5.8)
		_piece_xf("column", "far", Transform3D(
			Basis.from_euler(Vector3(rng.randf_range(-0.08, 0.08), rng.randf_range(0.0, TAU),
				rng.randf_range(-0.08, 0.08))).scaled(Vector3(r, h, r)),
			Vector3(x, -1.4 + h * 0.5, z)))
	# 四根"点名"的柱子：手摆，位置卡在礁台端点的视野里（Z −36…−56、|X| 9—17）。
	# 随机柱堆得再密，只要都在画面外就等于没有；这四根才是"海没有尽头"的锚。
	# x, z, 高度, 半径
	for v: Vector4 in [Vector4(-19.0, -46.0, 24.0, 3.0), Vector4(17.0, -52.0, 30.0, 3.4),
			Vector4(-12.0, -60.0, 22.0, 2.8), Vector4(11.0, -68.0, 34.0, 3.6)]:
		_piece_xf("column", "far", Transform3D(
			Basis.from_euler(Vector3(0.04, v.x * 0.31, -0.03)).scaled(Vector3(v.w, v.z, v.w)),
			Vector3(v.x, -2.0 + v.z * 0.5, v.y)))

	# 漂浮器官：P1 换 GLB，这里先用低面球占位，确定天际线高度。
	for i in 7:
		var x := rng.randf_range(-44.0, 44.0)
		var z := rng.randf_range(Z_D_BACK - 10.0, Z_D_BACK - 52.0)
		var s := rng.randf_range(1.8, 3.6)
		_piece_xf("boulder", "far", Transform3D(
			Basis.from_euler(Vector3(0.2, rng.randf_range(0.0, TAU), 0.3)).scaled(
				Vector3(s, s * 0.72, s * 1.1)),
			Vector3(x, rng.randf_range(8.0, 20.0), z)))


# —— 英雄件：对饮台 ——

## 潮间带地面高度：把礁石压在水线上用。
func _shelf_y(x: float, z: float) -> float:
	var w := _shore_w(z)
	if absf(x) <= SHELF_IN:
		return 0.0
	return SHELF_Y * (absf(x) - SHELF_IN) / maxf(w - SHELF_IN, 0.01)


func _hero_props() -> void:
	var t0 := Time.get_ticks_msec()
	var node_proto := GlbScene.load_node(GLB_TIDE_NODE)
	var rock_proto := GlbScene.load_node(GLB_SHORE_ROCK)
	var gland_proto := GlbScene.load_node(GLB_GLAND)
	print("GLAND SEA glb load ", Time.get_ticks_msec() - t0, " ms")
	_drink_pair(node_proto)
	_shore_rocks(rock_proto)
	_shore_glands(gland_proto)
	# 原型用完就释放，副本是 duplicate() 出来的独立节点
	for proto in [node_proto, rock_proto, gland_proto]:
		if proto != null:
			proto.free()


## 对饮台：同一枚潮汐节点复制两枚对置。
## `answer_tide_node.glb` 本身是"祭坛盆（AltarBase）+ 腺体边缘（GlandRim）"一件东西，
## 所以"对饮"不是模型自带的，是这里两枚 + 两汪会发光的液面 + 中间那道缝做出来的。
func _drink_pair(proto: Node3D) -> void:
	if proto == null:
		return
	const PAIR_SCALE := 3.0
	# 一枚朝海、一枚朝岸，两枚一起再偏 20°：完全镜像会读成双胞胎，
	# 偏一点才有"一边在等回应"的意思。
	for spec: Vector2 in [Vector2(-23.8, 200.0), Vector2(-28.6, 20.0)]:
		var node := proto.duplicate() as Node3D
		node.name = "DrinkNode%d" % int(absf(spec.x) * 10.0)
		node.scale = Vector3.ONE * PAIR_SCALE
		node.rotation_degrees = Vector3(0.0, spec.y, 0.0)
		node.position = Vector3(0.0, Y_D, spec.x)
		add_child(node)

	# 液面：盆里两汪会发光的水。玩家一侧冷青，海一侧偏腺粉——
	# 全关唯一的高对比点就落在这两汪上，别的地方一律压暗。
	_liquid_mat = StandardMaterial3D.new()
	_liquid_mat.albedo_color = Color("#6fd8ca")
	_liquid_mat.emission_enabled = true
	_liquid_mat.emission = Color("#4fe0d0")
	_liquid_mat.emission_energy_multiplier = 1.1
	_liquid_mat.roughness = 0.16
	_liquid_mat.metallic = 0.0
	for i in 2:
		var disc := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.04
		cyl.bottom_radius = 0.98
		cyl.height = 0.05
		cyl.radial_segments = 24
		disc.mesh = cyl
		if i == 0:
			disc.material_override = _liquid_mat
		else:
			# 海那一侧偏腺粉：两汪水必须不是一个颜色，
			# 不然俯视下读成"一对摆件"，读不出"两边"。
			var rose := _liquid_mat.duplicate() as StandardMaterial3D
			rose.albedo_color = Color("#f7b2c2")
			rose.emission = Color("#e0728e")
			disc.material_override = rose
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.position = Vector3(0.0, Y_D + 1.26, -23.8 if i == 0 else -28.6)
		disc.set_meta("base_y", disc.position.y)
		_liquids.append(disc)
		add_child(disc)

	# 杯底那枚"你不认识的旧币"：一开始埋在液面下，饮尽才浮起来
	_coin = MeshInstance3D.new()
	var coin_mesh := CylinderMesh.new()
	coin_mesh.top_radius = 0.13
	coin_mesh.bottom_radius = 0.13
	coin_mesh.height = 0.045
	coin_mesh.radial_segments = 18
	_coin.mesh = coin_mesh
	var coin_mat := StandardMaterial3D.new()
	coin_mat.albedo_color = Color("#d8c38a")
	coin_mat.metallic = 0.55
	coin_mat.roughness = 0.34
	coin_mat.emission_enabled = true
	coin_mat.emission = Color("#b99a55")
	coin_mat.emission_energy_multiplier = 0.5
	_coin.material_override = coin_mat
	_coin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_coin.position = Vector3(0.0, Y_D + 1.02, -23.8)
	_coin.visible = false
	add_child(_coin)

	# 两盆之间的缝：交互点就放在这里，靠直觉也找得到
	var word := Area3D.new()
	word.set_script(Interactable)
	word.name = "DrinkWord"
	word.position = Vector3(0.0, Y_D, -26.2)
	word.set("title", "对饮")
	word.set("label_height", 3.6)
	word.set("body", "你把杯子递过去。海没有手，可杯子还是被推了回来，"
		+ "液面浮起一行字——「灯芯契约写在原初伤口里。」\n"
		+ "饮尽。杯底沉着一枚你不认识的旧币。")
	word.connect(&"activated", _on_drink)
	_drink_word = word
	add_child(word)

	_omni("DrinkTeal", Vector3(-2.0, Y_D + 2.2, -23.8), Color("#5fd8cc"), 9.0, 9.5)
	_omni("DrinkRose", Vector3(2.0, Y_D + 2.2, -28.6), Color("#d9748e"), 7.5, 8.5)


## 第一次按 E：液面开始下降，杯底旧币浮起；文本换成第二段答案。
func _on_drink() -> void:
	if _drink_t >= 0.0:
		return
	_drink_t = 0.0
	if _drink_word != null:
		_drink_word.set("body", "第二口就没有味道了。海只在第一次收费时说话——"
			+ "「门一直开着，只是你两手都满着。」\n"
			+ "旧币上的头像，你依然不认识，却觉得眼熟。")


## 饮的动画：液面下沉 13 cm、盆口微微内收，1.1 s 后旧币从杯底升起来。
func _tick_drink(delta: float) -> void:
	_drink_t = minf(_drink_t + delta, 4.0)
	var drop := clampf(_drink_t / 1.2, 0.0, 1.0)
	for disc in _liquids:
		disc.position.y = float(disc.get_meta("base_y", disc.position.y)) - 0.13 * drop
		var k := 1.0 - 0.12 * drop
		disc.scale = Vector3(k, 1.0, k)
	if _coin != null:
		var rise := clampf((_drink_t - 1.1) / 1.4, 0.0, 1.0)
		_coin.visible = rise > 0.0
		_coin.position.y = Y_D + 1.05 + 0.30 * rise
		(_coin.material_override as StandardMaterial3D).emission_energy_multiplier = 0.4 + 0.5 * rise


## 岸线上的礁石：摆在水线附近，"岸是硬的"这件事才有落点。
func _shore_rocks(proto: Node3D) -> void:
	if proto == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 4211
	for i in 13:
		var z := rng.randf_range(-12.0, 40.0)
		var w := _shore_w(z)
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var x: float = side * (w - rng.randf_range(0.5, 2.4))
		var s := rng.randf_range(2.4, 4.2)
		var node := proto.duplicate() as Node3D
		node.scale = Vector3.ONE * s
		node.rotation_degrees = Vector3(0.0, rng.randf_range(0.0, 360.0), 0.0)
		# 源件 min_y = −0.268，缩放多少就要补 0.268·s 才落在地面上
		node.position = Vector3(x, _shelf_y(x, z) + 0.268 * s, z)
		_flesh(node, Color(0.60, 0.56, 0.70), 0.12, 0.0)
		_shadow_off(node)
		add_child(node)


## 腺体组织：滩面上会呼吸的肉块，P2 换成着色器驱动的脉动。
func _shore_glands(proto: Node3D) -> void:
	if proto == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 907
	for i in 8:
		var z := rng.randf_range(-10.0, 34.0)
		var x := rng.randf_range(-9.0, 9.0)
		var s := rng.randf_range(2.2, 3.6)
		var node := proto.duplicate() as Node3D
		node.scale = Vector3.ONE * s
		node.rotation_degrees = Vector3(0.0, rng.randf_range(0.0, 360.0), 0.0)
		node.position = Vector3(x, 0.173 * s, z)
		_flesh(node, Color(0.78, 0.58, 0.66), 0.30, 0.022)
		_shadow_off(node)
		add_child(node)


## 源件贴图偏亮偏奶白，直接摆会和滩面脱节；换成 flesh 着色器：
## 压饱和、边缘自发光、腺体沿法线呼吸（骨件 breathe_amp = 0，不动）。
func _flesh(node: Node, tint: Color, rim: float, breathe: float) -> void:
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var inst := child as MeshInstance3D
		if inst.mesh == null:
			continue
		for surface in inst.mesh.get_surface_count():
			var source := inst.get_active_material(surface)
			if source is BaseMaterial3D and (source as BaseMaterial3D).albedo_texture != null:
				var mat := ShaderMaterial.new()
				mat.shader = FLESH_SHADER
				mat.set_shader_parameter("albedo_tex", (source as BaseMaterial3D).albedo_texture)
				mat.set_shader_parameter("tint", tint)
				mat.set_shader_parameter("rim_amount", rim)
				mat.set_shader_parameter("breathe_amp", breathe)
				inst.set_surface_override_material(surface, mat)
			elif source is BaseMaterial3D:
				var plain := (source as BaseMaterial3D).duplicate() as BaseMaterial3D
				plain.albedo_color *= tint
				inst.set_surface_override_material(surface, plain)


func _shadow_off(node: Node) -> void:
	for child in node.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# —— 灯光 ——

func _lights() -> void:
	# 天光：冷紫，只做方向感；海面的亮全靠自发光脉络。
	var key := DirectionalLight3D.new()
	key.name = "SkyGlow"
	key.rotation_degrees = Vector3(-58, 30, 0)
	key.light_color = Color("#b9a7d6")
	key.light_energy = 1.05
	key.shadow_enabled = true
	key.shadow_blur = 1.6
	key.directional_shadow_max_distance = 170.0
	add_child(key)

	var bounce := DirectionalLight3D.new()
	bounce.name = "SeaBounce"
	bounce.rotation_degrees = Vector3(-26, -150, 0)
	bounce.light_color = Color("#6f4f7a")
	bounce.light_energy = 0.42
	add_child(bounce)

	# OmniLight 才有效（本项目正交下 SpotLight 完全不出光）。1/d² 衰减，
	# 5 m 距离要 10 上下才读得出来，照搬第 4 关的 2—3 等于没灯。
	# 别把 omni 贴在水面 0.4 m 上：水面是镜面，会在地板上烧出一颗一颗的蛋。
	# 只留两盏：一盏压在礁台（全关的焦点），一盏在石阶口。
	# 滩面上再加补光会在水面烧出一片亮斑，俯视下像打了探照灯。
	# 礁台不另加补光：对饮台自己带两盏（DrinkTeal / DrinkRose），
	# 再加一盏就会把礁面烧成一片白，两汪液面反而不亮了。
	_omni("StairFill", Vector3(0.0, 4.4, 47.0), Color("#8f7fa8"), 7.0, 11.0)


func _omni(name_: String, at: Vector3, color: Color, energy: float, range_: float) -> void:
	var light := OmniLight3D.new()
	light.name = name_
	light.position = at
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_
	add_child(light)


# —— 边界 ——

func _limits() -> void:
	# 水边不让人下去。岸线是曲的，隐形墙也必须跟着曲：
	# 用一条竖直墙带 + 双面 trimesh 碰撞，比一排直盒子稳。
	# （直墙会留在岸线外面，玩家直接从滩边走进海里，然后一直往下掉。）
	_edge_wall(Z_A_BACK, Z_C_BACK, func(z: float) -> float: return _shore_w(z),
		func(_z: float) -> float: return SHELF_Y, 96)
	_edge_wall(Z_C_BACK, Z_D_BACK, func(z: float) -> float: return _reef_w(z),
		func(z: float) -> float: return _reef_y(z), 40)
	# 礁台海端
	_solid(Vector3(0.0, Y_D + 1.6, Z_D_BACK - 0.3), Vector3(_reef_w(Z_D_BACK) * 2.0 + 1.0, 4.0, 0.4))
	# 台地背后收口
	_solid(Vector3(0.0, Y_A + 1.6, Z_BACK_APRON + 0.4), Vector3(HALF_SHOULDER * 2.0, 4.0, 0.4))


func _edge_wall(z0: float, z1: float, width_fn: Callable, y_fn: Callable, rows: int) -> void:
	var height := 4.0
	for side: float in [-1.0, 1.0]:
		var verts := PackedVector3Array()
		var indices := PackedInt32Array()
		for r in rows + 1:
			var z := lerpf(z0, z1, float(r) / float(rows))
			var x := side * float(width_fn.call(z))
			var y := float(y_fn.call(z))
			verts.append(Vector3(x, y + 0.15, z))
			verts.append(Vector3(x, y + height, z))
		for r in rows:
			var a := r * 2
			indices.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
		var mesh := _mesh_from(verts, PackedVector3Array(), indices)
		var shape := mesh.create_trimesh_shape()
		shape.backface_collision = true
		var body := StaticBody3D.new()
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		add_child(body)



# —— 建体工具 ——

func _flat(x_half: float, z0: float, z1: float, y: float, finish: String) -> void:
	var inst := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = Vector2(x_half * 2.0, absf(z1 - z0))
	inst.mesh = surface
	inst.material_override = palette[finish]
	inst.position = Vector3(0.0, y, (z0 + z1) * 0.5)
	add_child(inst)
	_solid(Vector3(0.0, y - 0.25, (z0 + z1) * 0.5), Vector3(x_half * 2.0, 0.5, absf(z1 - z0)))


## 只在 x ∈ [inner, outer] 这一段铺的平面（台肩用）。
func _flat_between(inner: float, outer: float, side: float, z0: float, z1: float, y: float,
		finish: String) -> void:
	var width := outer - inner
	var inst := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = Vector2(width, absf(z1 - z0))
	inst.mesh = surface
	inst.material_override = palette[finish]
	inst.position = Vector3(side * (inner + width * 0.5), y, (z0 + z1) * 0.5)
	add_child(inst)
	_solid(Vector3(side * (inner + width * 0.5), y - 0.25, (z0 + z1) * 0.5),
		Vector3(width, 0.5, absf(z1 - z0)))


## 沿 Z 方向的斜坡。dy/dz = −tan(a)，所以绕 X 轴转 −atan(dy/dz)。
func _ramp_z(z0: float, y0: float, z1: float, y1: float, x_half: float, finish: String,
		render := true) -> void:
	var dz := z1 - z0
	var dy := y1 - y0
	if is_zero_approx(dz):
		return
	var basis := Basis(Vector3.RIGHT, -atan(dy / dz))
	var length := sqrt(dz * dz + dy * dy)
	var mid := Vector3(0.0, (y0 + y1) * 0.5, (z0 + z1) * 0.5)

	var inst := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = Vector2(x_half * 2.0, length)
	inst.mesh = surface
	inst.material_override = palette[finish]
	inst.transform = Transform3D(basis, mid)
	inst.visible = render
	add_child(inst)
	_ramp_solid(basis, mid, Vector3(x_half * 2.0, 0.5, length))


func _ramp_solid(basis: Basis, mid: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	# 碰撞盒沿斜坡法线往下压半个厚度，行走面才和可见面重合。
	body.transform = Transform3D(basis, mid - basis.y * 0.25)
	add_child(body)


## 三角网格地面：碰撞直接由网格生成，省得逐块摆盒子。
func _ground_solid(mesh: ArrayMesh) -> void:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = mesh.create_trimesh_shape()
	body.add_child(collider)
	add_child(body)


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


func _piece(kind: String, finish: String, at: Vector3, size: Vector3) -> void:
	var key := kind + "/" + finish
	if not batches.has(key):
		batches[key] = []
	batches[key].append(Transform3D(Basis.IDENTITY.scaled(size), at))


func _piece_xf(kind: String, finish: String, xf: Transform3D) -> void:
	var key := kind + "/" + finish
	if not batches.has(key):
		batches[key] = []
	batches[key].append(xf)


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
		if parts[1] == "far" or parts[1] == "bank":
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		instances += transforms.size()
	print("GLAND SEA batches=", batches.size(), " instances=", instances)
