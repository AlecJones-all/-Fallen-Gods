extends Node3D
## 第 3 关：绞架市集（34 m × 44 m 露天刑场市集）
##
## 市门（+22）→ 市集广场（+22 ~ −8，绞架居中、摊位两列）→ 行刑后场（−8 ~ −22，
## 萨姆工作台 + 收容笼 + 出口窄巷）。铅灰阴雨雾风格，其余规格对齐第 4 关白洗礼拜堂。
## 英雄道具走运行时 GLB：`art/environments/绞架市集/` 的 -游戏 件 + `art/characters/疫医_萨姆/`。
## 后场右侧木栅栏开一道窄口，清场后进门即返回关卡页（本关终点）。

@export var graybox := false

const Glb := preload("res://scripts/art/glb_scene.gd")
const EncounterRunner := preload("res://scripts/levels/encounter_runner.gd")
const GROUND := preload("res://assets/materials/market_ground.gdshader")
const TIMBER := preload("res://assets/materials/market_timber.gdshader")
const ASHLAR := preload("res://assets/materials/chapel_ashlar.gdshader")
const FLAME := preload("res://assets/materials/chapel_embers.gdshader")
const WOOD := preload("res://assets/materials/wood_dry_albedo.png")

const MODEL_DIR := "res://art/environments/绞架市集/"
const MODEL_GALLOWS := MODEL_DIR + "木制绞架-分件.glb"
const MODEL_STALL := MODEL_DIR + "木制摊位-游戏.glb"
const MODEL_CAGE := MODEL_DIR + "铁笼骷髅-游戏.glb"
const MODEL_NEEDLE := MODEL_DIR + "空心针-游戏.glb"
const MODEL_SAM := "res://art/characters/疫医_萨姆/疫医萨姆.glb"
const MODEL_HUT := "res://art/environments/苔石小屋/苔石小屋-游戏.glb"
const MODEL_TOWER := "res://art/environments/石瞭望塔/石瞭望塔-游戏.glb"

const HALF_W := 17.0
const Z_GATE := 22.0
const Z_YARD := -8.0
const Z_BACK := -22.0
const BACK_HALF := 11.0
const GATE_HALF := 2.0
const Z_DOOR_LOCK := 17.5

var palette := {}
var shapes := {}
var batches := {}
var _flame_mat: ShaderMaterial
var _doors: Array[Node3D] = []
var _door_body: StaticBody3D
var _brazier_lights: Array[OmniLight3D] = []
var _player: Node3D
var _runner: Node3D
var _locked := false
var _exit_bar: Node3D
var _exit_barrier: StaticBody3D
var _clock := 0.0
var _gallows_beam: Node3D
var _gallows_ropes: Array[Node3D] = []
var _gallows_played := false
var _gallows_top_light: OmniLight3D
var _rain: GPUParticles3D

@export var rain_enabled := true


func _ready() -> void:
	_player = get_tree().get_first_node_in_group(&"player")
	var round_mesh := CylinderMesh.new()
	round_mesh.radial_segments = 24
	round_mesh.rings = 1
	round_mesh.height = 1.0
	var jewel := SphereMesh.new()
	jewel.radial_segments = 16
	jewel.rings = 6
	shapes = {"box": BoxMesh.new(), "round": round_mesh, "jewel": jewel}
	_make_material("timber", "#4a382c")
	_make_material("timber_dark", "#2b241e")
	_make_material("stone", "#565b5e")
	_make_material("stone_dark", "#46494c")
	_make_material("oak", "#5d4237")
	_make_material("iron", "#3a3d40", 0.6)
	_make_material("rust", "#5e3f2e", 0.2)
	_make_material("rope", "#8a7358")
	_make_material("straw", "#6e6242")
	_make_material("cloth", "#453f38")
	_make_material("pale", "#7a7060")
	_make_material("lamp", "#ffb46a", 0.0, 0.9)
	_make_material("ember", "#ff7a30", 0.0, 1.3)
	_make_material("coal", "#221a15")
	_make_material("water", "#1d2a30")

	_floor()
	_fence()
	_gatehouse()
	_plaza()
	_stalls()
	_backyard()
	_backdrop()
	_lights()
	_build_exit_gate()
	_lore()
	_start_encounters()
	_flush_batches()
	if rain_enabled and not graybox:
		_build_rain()


func _process(delta: float) -> void:
	_clock += delta
	for i in _brazier_lights.size():
		var light := _brazier_lights[i]
		light.light_energy = 1.45 + sin(_clock * 7.3 + i * 1.7) * 0.12 + sin(_clock * 3.1 + i) * 0.08
	if _player != null and is_instance_valid(_player):
		if not _locked and _player.global_position.z < Z_DOOR_LOCK:
			_lock_front_door()
		if _rain != null:
			# 雨幕跟随玩家（世界坐标粒子，移动时不拖尾）
			_rain.global_position = _player.global_position + Vector3(0, 10, 0)


func _build_rain() -> void:
	# 阴雨毛毛雨：细雨丝粒子幕，微斜落速拉长；纹理用垂直渐隐渐变，无需贴图文件
	var rain := GPUParticles3D.new()
	rain.name = "Rain"
	rain.amount = 1200
	rain.lifetime = 1.5
	rain.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22, 0.5, 26)
	pm.direction = Vector3(0.05, -1, 0.09)
	pm.spread = 1.0
	pm.initial_velocity_min = 11.0
	pm.initial_velocity_max = 13.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.7
	pm.scale_max = 1.5
	pm.particle_flag_align_y = true
	rain.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.022, 0.42)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = Color(0.56, 0.63, 0.70, 0.38)
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	tex.width = 4
	tex.height = 64
	mat.albedo_texture = tex
	quad.material = mat
	rain.draw_pass_1 = quad
	rain.position = Vector3(0, 10, 0)
	add_child(rain)
	_rain = rain


func _make_material(key: String, color: String, metal := 0.0, glow := 0.0) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.metallic = metal
	mat.roughness = 0.82 - metal * 0.4
	# 木质与石料走专属 shader：板条/砖缝按世界坐标展开，色相由 tint 传
	if key in ["timber", "timber_dark"]:
		var wood := ShaderMaterial.new()
		wood.shader = TIMBER
		wood.set_shader_parameter("wood_tint", Color(color))
		palette[key] = wood
		return
	if key in ["stone", "stone_dark"]:
		var stone := ShaderMaterial.new()
		stone.shader = ASHLAR
		stone.set_shader_parameter("stone_tint", Color(color))
		palette[key] = stone
		return
	if key == "oak":
		mat.albedo_texture = WOOD
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3.ONE * 0.75
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = Color(color)
		mat.emission_energy_multiplier = glow
	palette[key] = mat


func _piece(kind: String, finish: String, at: Vector3, size: Vector3, angle := 0.0) -> void:
	var key := kind + "/" + finish
	if not batches.has(key):
		batches[key] = []
	batches[key].append(Transform3D(Basis(Vector3.BACK, angle).scaled_local(size), at))


func _flush_batches() -> void:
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
		add_child(inst)


func _solid(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	body.position = at
	add_child(body)


func _floor() -> void:
	# 铺装三段：外围泥地 / 市集广场 34×30 / 行刑后场 22×14，首尾相接不重叠
	# （共面重叠会闪）；shader 用世界坐标，接缝纹理自然连续。
	_pavement(Vector2(120, 96), Vector3(0, -1.52, 0))
	_pavement(Vector2(HALF_W * 2.0, Z_GATE - Z_YARD), Vector3(0, 0, (Z_GATE + Z_YARD) * 0.5))
	_pavement(Vector2(BACK_HALF * 2.0, Z_YARD - Z_BACK), Vector3(0, 0, (Z_YARD + Z_BACK) * 0.5))
	_solid(Vector3(0, -0.25, 0), Vector3(HALF_W * 2.0 + 0.8, 0.5, Z_GATE - Z_BACK + 0.8))
	# 门内一道垫石压住入口第一眼的空
	_piece("box", "stone", Vector3(0, 0.045, Z_GATE - 0.7), Vector3(4.2, 0.09, 1.1))


func _pavement(size: Vector2, at: Vector3) -> void:
	var pavement := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = size
	pavement.mesh = surface
	pavement.position = at
	var mat := ShaderMaterial.new()
	mat.shader = GROUND
	mat.set_shader_parameter("graybox", graybox)
	pavement.material_override = mat
	add_child(pavement)


func _fence() -> void:
	# 围栏圈边：左（−X，远侧）高 2.3、右（+X，近侧）矮 1.5——远高近矮。
	_fence_run(Vector3(-HALF_W, 0, (Z_GATE + Z_YARD) * 0.5), Z_GATE - Z_YARD, 2.3)
	_fence_run(Vector3(-BACK_HALF, 0, (Z_YARD + Z_BACK) * 0.5), Z_YARD - Z_BACK, 2.1)
	_fence_run(Vector3(HALF_W, 0, (Z_GATE + Z_YARD) * 0.5), Z_GATE - Z_YARD, 1.5)
	# 右墙后段给出口巷让出 2.4 m 门洞（z −17.7 ~ −15.3）
	_fence_run(Vector3(BACK_HALF, 0, (Z_YARD + (-15.3)) * 0.5), Z_YARD - (-15.3), 1.8)
	_fence_run(Vector3(BACK_HALF, 0, ((-17.7) + Z_BACK) * 0.5), (-17.7) - Z_BACK, 1.8)
	_fence_line(Vector3(-BACK_HALF, 0, Z_BACK), Vector3(BACK_HALF, 0, Z_BACK), 2.1)
	_fence_line(Vector3(-HALF_W, 0, Z_GATE), Vector3(-GATE_HALF, 0, Z_GATE), 1.9)
	_fence_line(Vector3(GATE_HALF, 0, Z_GATE), Vector3(HALF_W, 0, Z_GATE), 1.9)
	# 围栏碰撞：整条细盒
	_solid(Vector3(-HALF_W, 1.2, (Z_GATE + Z_YARD) * 0.5), Vector3(0.5, 2.4, Z_GATE - Z_YARD))
	_solid(Vector3(-BACK_HALF, 1.1, (Z_YARD + Z_BACK) * 0.5), Vector3(0.5, 2.2, Z_YARD - Z_BACK))
	_solid(Vector3(HALF_W, 0.8, (Z_GATE + Z_YARD) * 0.5), Vector3(0.5, 1.6, Z_GATE - Z_YARD))
	_solid(Vector3(BACK_HALF, 0.95, (-15.3 + Z_YARD) * 0.5), Vector3(0.5, 1.9, Z_YARD - (-15.3)))
	_solid(Vector3(BACK_HALF, 0.95, (-17.7 + Z_BACK) * 0.5), Vector3(0.5, 1.9, (-17.7) - Z_BACK))
	_solid(Vector3(0, 1.1, Z_BACK), Vector3(BACK_HALF * 2.0, 2.2, 0.5))
	_solid(Vector3((HALF_W + GATE_HALF) * 0.5, 1.0, Z_GATE), Vector3(HALF_W - GATE_HALF, 2.0, 0.5))
	_solid(Vector3(-(HALF_W + GATE_HALF) * 0.5, 1.0, Z_GATE), Vector3(HALF_W - GATE_HALF, 2.0, 0.5))
	# 出口巷外的两段短栅栏
	_fence_line(Vector3(BACK_HALF, 0, -15.3), Vector3(BACK_HALF + 2.6, 0, -15.3), 1.8)
	_fence_line(Vector3(BACK_HALF, 0, -17.7), Vector3(BACK_HALF + 2.6, 0, -17.7), 1.8)
	_solid(Vector3(BACK_HALF + 1.3, 0.95, -15.3), Vector3(2.6, 1.9, 0.4))
	_solid(Vector3(BACK_HALF + 1.3, 0.95, -17.7), Vector3(2.6, 1.9, 0.4))


func _fence_run(origin: Vector3, length: float, height: float) -> void:
	# 沿 Z 的一段直栅栏：立柱 + 两道横栏，origin 为段中心
	var count := maxi(int(length / 2.2) + 1, 2)
	var mid := (length - 1.0) * 0.5
	for i in count:
		var z: float = origin.z - mid + (float(i) / float(count - 1)) * (length - 1.0)
		_piece("box", "timber", Vector3(origin.x, height * 0.5, z), Vector3(0.20, height, 0.20))
	for y: float in [height * 0.36, height * 0.78]:
		_piece("box", "timber", Vector3(origin.x - 0.02 * signf(origin.x), y, origin.z),
			Vector3(0.10, 0.09, length))


func _fence_line(from: Vector3, to: Vector3, height: float) -> void:
	# 任意两点的直栅栏（沿 X 或 Z 轴）
	var span := to - from
	var length := absf(span.x) + absf(span.z)
	var mid := (from + to) * 0.5
	var count := maxi(int(length / 2.2) + 1, 2)
	for i in count:
		var t := float(i) / float(count - 1)
		var p := from + span * t
		_piece("box", "timber", Vector3(p.x, height * 0.5, p.z), Vector3(0.20, height, 0.20))
	for y: float in [height * 0.36, height * 0.78]:
		if absf(span.z) > absf(span.x):
			_piece("box", "timber", Vector3(mid.x, y, mid.z), Vector3(0.10, 0.09, length))
		else:
			_piece("box", "timber", Vector3(mid.x, y, mid.z), Vector3(length, 0.09, 0.10))


func _gatehouse() -> void:
	# 市门：石垫 + 双木柱 + 横梁 + 挑檐 + 挂灯；门洞 4 m
	for side in [-1.0, 1.0]:
		var x: float = side * (GATE_HALF + 0.55)
		_piece("box", "stone", Vector3(x, 0.13, Z_GATE), Vector3(1.2, 0.26, 1.2))
		_piece("box", "timber", Vector3(x, 1.85, Z_GATE), Vector3(0.9, 3.18, 0.9))
		_solid(Vector3(x, 1.7, Z_GATE), Vector3(1.0, 3.4, 1.0))
	_piece("box", "timber", Vector3(0, 3.52, Z_GATE), Vector3(GATE_HALF * 2.0 + 2.3, 0.38, 0.72))
	_piece("box", "coal", Vector3(0, 3.76, Z_GATE), Vector3(GATE_HALF * 2.0 + 2.7, 0.10, 1.35))
	_piece("jewel", "lamp", Vector3(0, 3.05, Z_GATE - 0.2), Vector3(0.14, 0.22, 0.14))
	_build_front_door()


func _build_front_door() -> void:
	# 两扇门做成可绕铰链旋转的实体，进门后由 _process 判定并合拢。
	var oak := palette["oak"] as StandardMaterial3D
	var iron := palette["iron"] as StandardMaterial3D
	for side in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.name = "DoorHingeL" if side < 0.0 else "DoorHingeR"
		hinge.position = Vector3(side * GATE_HALF, 0.0, Z_GATE - 0.16)
		add_child(hinge)
		var leaf := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(GATE_HALF * 2.0 - 0.08, 2.50, 0.14)
		leaf.mesh = mesh
		leaf.material_override = oak
		leaf.position = Vector3(-side * (GATE_HALF - 0.04), 1.25, 0.0)
		hinge.add_child(leaf)
		for bar: float in [0.62, 1.9]:
			var brace := MeshInstance3D.new()
			var bmesh := BoxMesh.new()
			bmesh.size = Vector3(GATE_HALF * 2.0 - 0.3, 0.10, 0.05)
			brace.mesh = bmesh
			brace.material_override = iron
			brace.position = Vector3(-side * (GATE_HALF - 0.04), bar, 0.09)
			hinge.add_child(brace)
		hinge.rotation.y = -side * deg_to_rad(100.0)
		_doors.append(hinge)
	# 关门后才启用的门洞碰撞
	_door_body = StaticBody3D.new()
	_door_body.name = "DoorBlocker"
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(GATE_HALF * 2.0 + 0.1, 2.5, 0.30)
	collider.shape = box
	_door_body.add_child(collider)
	_door_body.position = Vector3(0.0, 1.25, Z_GATE - 0.16)
	_door_body.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_door_body)
	_door_body.process_mode = Node.PROCESS_MODE_INHERIT
	for shape in _door_body.get_children():
		(shape as CollisionShape3D).disabled = true


func _lock_front_door() -> void:
	_locked = true
	var tween := create_tween()
	tween.set_parallel(true)
	for hinge in _doors:
		tween.tween_property(hinge, "rotation:y", 0.0, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(_seal_doorway)


func _seal_doorway() -> void:
	for shape in _door_body.get_children():
		(shape as CollisionShape3D).disabled = false


func _plaza() -> void:
	# 绞架居中主景 + 石垫 + 井 + 两只火盆 + 摊位间杂物
	_place_gallows(Vector3(0, 0.0, 3.0))
	_piece("box", "stone", Vector3(0, 0.035, 3.0), Vector3(7.6, 0.07, 4.6))
	# 源模无碰撞：两根立柱各补一只盒体
	for side in [-1.0, 1.0]:
		_solid(Vector3(side * 2.95, 1.7, 3.0), Vector3(1.35, 3.4, 1.35))
	_brazier(Vector3(-8.6, 0, 2.5))
	_brazier(Vector3(8.6, 0, 2.5))
	_well(Vector3(-7.5, 0, 14.5))
	_clutter(Vector3(8.2, 0, 8.2), 0)
	_clutter(Vector3(-8.4, 0, 6.0), 1)
	_clutter(Vector3(8.6, 0, -0.2), 2)
	_clutter(Vector3(-8.0, 0, -4.4), 3)
	_clutter(Vector3(6.8, 0, -6.2), 1)
	_clutter(Vector3(-6.5, 0, 11.5), 2)


func _place_gallows(at: Vector3) -> void:
	# 分件载入：柱/梁/三道绳圈各自成节点，供"绳断梁歪"演出（见 _gallows_performance）
	var gallows := Glb.load_node(MODEL_GALLOWS)
	if gallows == null:
		return
	gallows.name = "Gallows"
	gallows.position = at
	add_child(gallows)
	_gallows_beam = _find_part(gallows, "beam")
	if _gallows_beam == null:
		return
	for rope_name in ["rope_1", "rope_2", "rope_3"]:
		var rope := _find_part(gallows, rope_name)
		if rope == null:
			continue
		rope.reparent(_gallows_beam)  # 梁动绳随（保持全局变换）
		_gallows_ropes.append(rope)


func _find_part(root: Node, part_name: String) -> Node3D:
	for child in root.find_children(part_name, "MeshInstance3D", true, false):
		return child as Node3D
	return null


func _gallows_performance() -> void:
	# 一次性演出（读"三道空绳圈"牌文触发）：中间那道绳圈脱扣甩下、来回摆两下停住，
	# 横梁跟着歪沉一截，绞架顶灯闪两下——市集给读者的一记冷幽默。
	if _gallows_played or _gallows_beam == null or _gallows_ropes.size() < 3:
		return
	_gallows_played = true
	var snap := _gallows_ropes[1]
	var tween := create_tween()
	tween.tween_property(snap, "rotation:z", -1.85, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(snap, "rotation:z", -0.62, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(snap, "rotation:z", -1.05, 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(snap, "rotation:z", -0.74, 0.36).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(snap, "rotation:z", -0.80, 0.30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var beam_tween := create_tween()
	beam_tween.tween_interval(0.3)
	beam_tween.tween_property(_gallows_beam, "rotation:z", 0.02, 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	beam_tween.parallel().tween_property(_gallows_beam, "position:y", _gallows_beam.position.y - 0.03, 1.1) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if _gallows_top_light != null:
		var light_tween := create_tween()
		light_tween.tween_property(_gallows_top_light, "light_energy", 1.35, 0.18)
		light_tween.tween_property(_gallows_top_light, "light_energy", 0.45, 0.26)
		light_tween.tween_property(_gallows_top_light, "light_energy", 0.75, 0.6)


func _stalls() -> void:
	# 摊位两列夹出 16—18 m 可走街宽；油灯每摊一盏
	for side: float in [-1, 1]:
		for z: float in [9.5, 1.5, -5.5]:
			Glb.place(self, MODEL_STALL, Vector3(side * 10.2, 0, z), 90.0 if side > 0 else -90.0, 1.0)
			_solid(Vector3(side * 10.2, 1.1, z), Vector3(2.7, 2.2, 2.0))
			var lamp_x := side * (10.2 - 1.15)
			_piece("jewel", "lamp", Vector3(lamp_x, 1.95, z + 0.2), Vector3(0.09, 0.15, 0.09))
			var light := OmniLight3D.new()
			light.position = Vector3(lamp_x, 1.9, z + 0.2)
			light.light_color = Color("#ffb46a")
			light.light_energy = 0.72
			light.omni_range = 4.2
			add_child(light)


func _backyard() -> void:
	# 萨姆工作台（摊位件转朝 +Z）+ 萨姆 + 空心针 + 两只收容笼 + 火盆
	Glb.place(self, MODEL_STALL, Vector3(0.5, 0, -17.0), -90.0, 1.0)
	_solid(Vector3(0.5, 1.1, -17.0), Vector3(2.0, 2.2, 2.7))
	var sam := Glb.place(self, MODEL_SAM, Vector3(-1.55, -0.06, -15.7), -75.0, 1.0)
	if sam != null:
		sam.name = "Sam"
		_play_idle(sam)
	_solid(Vector3(-1.55, 0.6, -15.7), Vector3(0.8, 1.2, 0.8))
	# 空心针搁在工作台台面上，高度取台面实测比例（柜台约 1.2 m）
	Glb.place(self, MODEL_NEEDLE, Vector3(0.9, 1.24, -16.15), -20.0, 1.0)
	Glb.place(self, MODEL_CAGE, Vector3(-13.8, 0, -1.5), 15.0, 1.0)
	_solid(Vector3(-13.8, 1.3, -1.5), Vector3(1.4, 2.6, 1.2))
	Glb.place(self, MODEL_CAGE, Vector3(7.8, 0, -19.5), -15.0, 1.0)
	_solid(Vector3(7.8, 1.3, -19.5), Vector3(1.4, 2.6, 1.2))
	_brazier(Vector3(4.8, 0, -14.2))
	_clutter(Vector3(-9.0, 0, -12.0), 0)
	_clutter(Vector3(9.5, 0, -10.5), 2)
	_clutter(Vector3(-4.2, 0, -20.6), 1)


func _backdrop() -> void:
	# 远景剪影：CC-BY 石件（苔石小屋/石瞭望塔，署名见 art/environments/README.md）
	# 压 -X 与 -Z 两排，雾里读体量；塔居 -X 排正中当 8m 地标。幡杆插缝。
	var huts: Array = [
		[Vector3(-20.5, 0, 16), -0.10, 1.05],
		[Vector3(-20.5, 0, 7.5), 0.06, 0.95],
		[Vector3(-20.5, 0, -9), 0.12, 1.08],
		[Vector3(-20.5, 0, -18), -0.06, 1.0],
		[Vector3(-7, 0, -25.5), 0.08, 1.06],
		[Vector3(1.5, 0, -25.5), -0.12, 0.94],
		[Vector3(9, 0, -25.5), 0.05, 1.02],
	]
	for hut: Array in huts:
		Glb.place(self, MODEL_HUT, hut[0], rad_to_deg(hut[1]), hut[2])
	Glb.place(self, MODEL_TOWER, Vector3(-21, 0, -2.5), 12.0, 1.0)
	_banner(Vector3(-16.15, 0, 16), 0.0)
	_banner(Vector3(-16.15, 0, 4), 0.0)
	_banner(Vector3(-16.15, 0, -6), 0.0)
	_banner(Vector3(-10.3, 0, -20.4), -90.0)
	_banner(Vector3(9.9, 0, -20.4), 90.0)


func _play_idle(sam: Node) -> void:
	# GLB 自带待机栈（1–101 帧呼吸/重心微移循环），进场景即循环播放
	for player in sam.find_children("*", "AnimationPlayer", true, false):
		var anim_player := player as AnimationPlayer
		var anims := anim_player.get_animation_list()
		if anims.is_empty():
			continue
		anim_player.get_animation(anims[0]).loop_mode = Animation.LOOP_LINEAR
		anim_player.play(anims[0])
		return


func _banner(at: Vector3, yaw_deg: float) -> void:
	# 幡：木杆 + 斜挑臂 + 一面深色布幡，指向 yaw 方向
	var dir := Vector3(cos(deg_to_rad(yaw_deg)), 0, -sin(deg_to_rad(yaw_deg)))
	_piece("round", "timber", at + Vector3(0, 2.2, 0), Vector3(0.10, 4.4, 0.10))
	_piece("box", "timber", at + Vector3(0, 4.05, 0) + dir * 0.45, Vector3(0.9, 0.07, 0.07), yaw_deg)
	_piece("box", "cloth", at + Vector3(0, 3.25, 0) + dir * 0.82, Vector3(0.68, 1.5, 0.04), yaw_deg)


func _well(at: Vector3) -> void:
	# 井：八段石圈 + 暗水面 + 双柱小顶
	for i in 8:
		var a := TAU * float(i) / 8.0
		var p := at + Vector3(cos(a) * 0.85, 0.28, sin(a) * 0.85)
		_piece("box", "stone", p, Vector3(0.44, 0.56, 0.30), a)
	_piece("round", "water", at + Vector3(0, 0.52, 0), Vector3(0.74, 0.04, 0.74))
	for side in [-1.0, 1.0]:
		_piece("box", "timber", at + Vector3(side * 0.75, 0.95, 0), Vector3(0.14, 1.9, 0.14))
	_piece("box", "timber", at + Vector3(0, 1.95, 0), Vector3(1.75, 0.12, 0.16))
	_piece("box", "coal", at + Vector3(0, 2.14, 0), Vector3(2.15, 0.10, 1.15))
	_solid(at + Vector3(0, 0.5, 0), Vector3(1.8, 1.0, 1.8))


func _clutter(at: Vector3, kind: int) -> void:
	# 摊位间杂物三套：货箱堆 / 草垛 / 木桶对
	if kind == 0:
		_piece("box", "pale", at + Vector3(0, 0.36, 0), Vector3(0.72, 0.72, 0.72), 0.2)
		_piece("box", "timber", at + Vector3(0.1, 1.02, 0.05), Vector3(0.58, 0.58, 0.58), 0.5)
		_piece("box", "pale", at + Vector3(0.62, 0.30, 0.55), Vector3(0.60, 0.60, 0.60), -0.3)
		_solid(at + Vector3(0.3, 0.5, 0.3), Vector3(1.5, 1.4, 1.5))
	elif kind == 1:
		_piece("round", "straw", at + Vector3(0, 0.24, 0), Vector3(1.25, 0.48, 1.25), 0.4)
		_piece("round", "straw", at + Vector3(0.15, 0.48, 0.1), Vector3(0.85, 0.38, 0.85), 1.1)
		_solid(at + Vector3(0, 0.35, 0), Vector3(1.4, 0.7, 1.4))
	else:
		_piece("round", "timber", at + Vector3(-0.35, 0.44, 0), Vector3(0.55, 0.88, 0.55), 0)
		_piece("round", "rust", at + Vector3(0.38, 0.42, 0.1), Vector3(0.5, 0.84, 0.5), 0)
		_solid(at + Vector3(0, 0.45, 0), Vector3(1.3, 0.9, 1.1))


func _brazier(at: Vector3) -> void:
	# 铁架火盆：三足 + 盆圈 + 炭堆 + 火苗，火焰片复用 chapel_embers
	for i in 3:
		var a := TAU * float(i) / 3.0
		_piece("round", "iron", at + Vector3(cos(a) * 0.42, 0.30, sin(a) * 0.42), Vector3(0.10, 0.60, 0.10))
	for band: Array in [[0.62, 0.16, 0.92, "iron"], [0.78, 0.13, 0.98, "rust"], [0.88, 0.06, 0.86, "coal"]]:
		_piece("round", band[3], at + Vector3(0, float(band[0]), 0), Vector3(band[2], band[1], band[2]))
	for i in 14:
		var a := i * 2.13
		var r := 0.34 * sqrt(float(i) / 14.0)
		_piece("jewel", "ember" if i % 3 == 0 else "coal", at + Vector3(cos(a) * r, 0.92, sin(a) * r), Vector3(0.22, 0.12, 0.18))
	_solid(at + Vector3(0, 0.45, 0), Vector3(1.15, 0.9, 1.15))
	if _flame_mat == null:
		_flame_mat = ShaderMaterial.new()
		_flame_mat.shader = FLAME
	var sheet := SphereMesh.new()
	sheet.radial_segments = 16
	sheet.rings = 10
	for i in 6:
		var flame := MeshInstance3D.new()
		flame.mesh = sheet
		flame.material_override = _flame_mat
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := TAU * i / 5
		var radius := 0.30 if i < 5 else 0.0
		var h := 0.52 + 0.30 * (0.5 + 0.5 * cos(3.0 * a)) if i < 5 else 0.95
		flame.position = at + Vector3(cos(a) * radius, 0.98 + h / 2, sin(a) * radius)
		flame.scale = Vector3(0.5, h, 0.42)
		flame.rotation.y = a
		add_child(flame)
	var light := OmniLight3D.new()
	light.position = at + Vector3(0, 1.5, 0)
	light.light_color = Color("#ff9b52")
	light.light_energy = 1.45
	light.omni_range = 6.5
	add_child(light)
	_brazier_lights.append(light)


func _lights() -> void:
	# 工作台前的暖补光：铅灰天光下萨姆和空心针正面全靠这一盏读得清
	var bench := OmniLight3D.new()
	bench.name = "BenchKey"
	bench.position = Vector3(0.5, 2.6, -15.2)
	bench.light_color = Color("#ffc48f")
	bench.light_energy = 0.85
	bench.omni_range = 6.0
	add_child(bench)
	# 绞架顶的一盏冷光：阴雨天里让横梁和绳圈从雾里立出来
	var top := OmniLight3D.new()
	top.name = "GallowsTop"
	top.position = Vector3(0, 4.6, 3.0)
	top.light_color = Color("#9fb2c8")
	top.light_energy = 0.75
	top.omni_range = 9.0
	add_child(top)
	_gallows_top_light = top


func _start_encounters() -> void:
	_runner = EncounterRunner.new()
	_runner.name = "Encounters"
	add_child(_runner)
	_runner.setup(_player, 3)
	_runner.add_checkpoint(Vector3(0, 1.0, 19), Vector3(26, 6, 4))
	_runner.add_encounter({
		"id": "plaza",
		"trigger": {"center": Vector3(0, 3, 10.5), "size": Vector3(26, 6, 4)},
		"waves": [{
			"kinds": ["grunt", "grunt", "grunt", "shooter"],
			"spawns": [Vector3(-6, 0, 1), Vector3(6, 0, 1), Vector3(-3.5, 0, -5), Vector3(3.5, 0, -5)],
		}],
	})
	_runner.add_encounter({
		"id": "yard",
		"trigger": {"center": Vector3(0, 3, -7.5), "size": Vector3(22, 6, 4)},
		"waves": [{
			"kinds": ["brute", "grunt", "shooter"],
			"spawns": [Vector3(-6, 0, -13), Vector3(6, 0, -13), Vector3(0, 0, -19.5)],
		}],
	})
	_runner.encounter_cleared.connect(_on_encounter_cleared)


func _on_encounter_cleared(id: String) -> void:
	if id == "yard":
		_open_exit()


func _open_exit() -> void:
	if _exit_bar == null:
		return
	var tween := create_tween()
	tween.tween_property(_exit_bar, "position:y", -1.7, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(_drop_exit_bar)


func _drop_exit_bar() -> void:
	if _exit_bar != null:
		_exit_bar.queue_free()
		_exit_bar = null
	if _exit_barrier != null:
		_exit_barrier.queue_free()
		_exit_barrier = null


func _lore() -> void:
	var noose := _lore_at("LoreNoose", Vector3(0, 0.5, 5.4), "三道空绳圈",
		"绞架下今天没有人。三道空绳圈在风里轻轻晃，\n木牌上的名字每周换一次，绳圈从来不换。")
	noose.activated.connect(_gallows_performance)  # 第一次读到牌文：绳断梁歪（一次性）
	_lore_at("LoreLedger", Vector3(1.7, 1.25, -16.1), "临终之言收集簿",
		"萨姆把每个死者的最后一句话记进账簿，教会按条付钱。\n他说这是善举。他说这话时没有看你的眼睛。")


func _lore_at(node_name: String, at: Vector3, title: String, body: String) -> Area3D:
	var area := Area3D.new()
	area.name = node_name
	area.position = at
	area.set_script(preload("res://scripts/levels/interactable.gd"))
	area.set("title", title)
	area.set("body", body)
	add_child(area)
	return area


func _build_exit_gate() -> void:
	var gate := Area3D.new()
	gate.name = "ExitGate"
	gate.position = Vector3(BACK_HALF + 1.6, 1.0, -16.5)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 2.4, 2.2)
	shape.shape = box
	gate.add_child(shape)
	gate.set_script(preload("res://scripts/levels/exit_gate.gd"))
	gate.set("level_index", 2)
	gate.set("scene_title", "绞架市集")
	add_child(gate)
	# 门闩：一根横木 + 一段碰撞，清场后自动撤掉
	_exit_bar = Node3D.new()
	_exit_bar.name = "ExitBar"
	_exit_bar.position = Vector3(BACK_HALF + 0.25, 1.30, -16.5)
	add_child(_exit_bar)
	var beam := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.26, 0.30, 3.0)
	beam.mesh = mesh
	beam.material_override = palette["oak"]
	_exit_bar.add_child(beam)
	var iron_cap := MeshInstance3D.new()
	var cap_mesh := BoxMesh.new()
	cap_mesh.size = Vector3(0.30, 0.06, 3.1)
	iron_cap.mesh = cap_mesh
	iron_cap.material_override = palette["iron"]
	iron_cap.position = Vector3(0.0, 0.18, 0.0)
	_exit_bar.add_child(iron_cap)
	_exit_barrier = StaticBody3D.new()
	var barrier_shape := CollisionShape3D.new()
	var barrier_box := BoxShape3D.new()
	barrier_box.size = Vector3(0.5, 2.2, 2.6)
	barrier_shape.shape = barrier_box
	_exit_barrier.add_child(barrier_shape)
	_exit_barrier.position = Vector3(BACK_HALF + 0.3, 1.10, -16.5)
	add_child(_exit_barrier)
