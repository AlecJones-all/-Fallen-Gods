extends Node3D
## 第 4 关：白洗礼拜堂（42 m × 37.6 m 三进式大厅）
##
## 前庭（+12.6 ~ +18）→ 中殿 + 双侧廊（−12.6 ~ +12.6）→ 后殿圣坛（−19.6 ~ −12.6）。
## 英雄道具走运行时 GLB：`art/environments/白洗礼拜堂/` 下的新模型。
## 后殿右墙开一道侧门，进门即返回关卡页（本关终点）。

@export var graybox := false

const Glb := preload("res://scripts/art/glb_scene.gd")
const ENEMY_SCENE := preload("res://scenes/enemies/enemy.tscn")
const PAVEMENT := preload("res://assets/materials/chapel_pavement.gdshader")
const STONE := preload("res://assets/materials/stone_crack_albedo.png")
const WOOD := preload("res://assets/materials/wood_dry_albedo.png")

const MODEL_DIR := "res://art/environments/白洗礼拜堂/"
const MODEL_ALTAR := MODEL_DIR + "主教祭坛-游戏.glb"
const MODEL_SHRINE := MODEL_DIR + "双心跳祭龛-游戏.glb"
const MODEL_BRAZIER := MODEL_DIR + "记忆焚烧台-游戏.glb"
const MODEL_LOFT := MODEL_DIR + "唱诗班楼阳台-游戏.glb"
const MODEL_CAGE := MODEL_DIR + "悬挂圣徒铁笼-游戏.glb"
const MODEL_ARCADE := MODEL_DIR + "沉没大教堂中殿-v2.glb"
const MODEL_PLINTH := MODEL_DIR + "大理石台座.glb"

const HALF_W := 21.0
const Z_FRONT := 18.0
const Z_BACK := -19.6
const Z_NARTHEX := 12.6
const Z_CHANCEL := -12.6
const NARTHEX_HALF := 10.0
const APSE_HALF := 14.0
const Arcades := preload("res://scripts/levels/chapel_arcades.gd")
const FLAME := preload("res://assets/materials/chapel_embers.gdshader")

var palette := {}
var shapes := {}
var batches := {}
var _doors: Array[Node3D] = []
var _door_body: StaticBody3D
var _player: Node3D
var _locked := false
var _wave := 0
var _alive := 0
var _exit_gate: Area3D
var _exit_bar: Node3D
var _exit_barrier: StaticBody3D
var _brazier_light: OmniLight3D
var _altar_light: OmniLight3D
var _clock := 0.0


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
	_make_material("chalk", "#e5dfd5")
	_make_material("edge", "#e8dfcc")
	_make_material("cornice", "#b1a998")
	_make_material("slate", "#424b50")
	_make_material("apse", "#1b1916")
	_make_material("oak", "#5d4237")
	_make_material("bronze", "#aa8451", 0.52)
	_make_material("velvet", "#4d2028")
	_make_material("lead", "#343c41", 0.35)
	_make_material("amber", "#ffc878", 0.18, 0.9)
	_make_material("cypress", "#334139")
	_make_material("leaf_tip", "#414e3b")
	_make_material("coal", "#331c17")
	_make_material("vault", "#918885")
	_make_material("blue", "#507887", 0.10, 0.33)
	_make_material("ruby", "#a74e49", 0.10, 0.42)

	_floor()
	_outer_shell()
	_narthex()
	_colonnades()
	var architecture := Arcades.new()
	architecture.name = "StoneArcades"
	add_child(architecture)
	architecture.build(palette)
	_chancel()
	if not graybox:
		_baptismal_font(Vector3(-6.4, 0, 14.4))
		_votives()
		_hero_props()
	_lights()
	_build_exit_gate()
	_lore()
	_flush_batches()


func _process(delta: float) -> void:
	_clock += delta
	if _brazier_light != null:
		_brazier_light.light_energy = 1.55 + sin(_clock * 7.3) * 0.12 + sin(_clock * 3.1) * 0.08
	if _altar_light != null:
		_altar_light.light_energy = 1.85 + sin(_clock * 1.7) * 0.16
	if _player != null and is_instance_valid(_player):
		if not _locked and _player.global_position.z < Z_NARTHEX - 0.4:
			_lock_front_door()
		_update_waves(_player.global_position.z)


func _make_material(key: String, color: String, metal := 0.0, glow := 0.0) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.metallic = metal
	mat.roughness = 0.76 - metal * 0.35
	if key in ["chalk", "edge", "cornice", "slate", "vault"]:
		var stone_material := ShaderMaterial.new()
		stone_material.shader = preload("res://assets/materials/chapel_ashlar.gdshader")
		stone_material.set_shader_parameter("stone_tint", Color(color))
		palette[key] = stone_material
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
	# 铺装按三段实际平面铺：中殿 42×25.2 / 前庭 20×5.4 / 后殿 28×7。三块首尾相接、
	# 互不重叠（共面重叠会闪），shader 用世界坐标，接缝处纹理自然连续。
	# 一整块 46×42 的平面会在墙外留出同款铺装，前庭两侧那两块"多余地面"
	# 俯视下像礼拜堂旁边铺了停车场。
	_pavement(Vector2(154, 116), Vector3(0,-1.52,0))
	_pavement(Vector2(HALF_W * 2.0, Z_NARTHEX - Z_CHANCEL), Vector3(0, 0, (Z_NARTHEX + Z_CHANCEL) * 0.5))
	_pavement(Vector2(NARTHEX_HALF * 2.0, Z_FRONT - Z_NARTHEX), Vector3(0, 0, (Z_FRONT + Z_NARTHEX) * 0.5))
	_pavement(Vector2(APSE_HALF * 2.0, Z_CHANCEL - Z_BACK), Vector3(0, 0, (Z_CHANCEL + Z_BACK) * 0.5))
	_solid(Vector3(0, -0.25, 0), Vector3(46, 0.5, 42))
	# 仪道不再铺深色薄板：石板纹理、铜嵌线与窗色光斑全部由 shader 按中轴排布，
	# 之前那条 9 m 宽的 slate 板会把整条走道压成一条看不出材质的暗河。
	# 只留门槛石与门内一道铜条，压住入口第一眼的空。
	_piece("box", "slate", Vector3(0, 0.035, Z_FRONT - 0.55), Vector3(3.6, 0.07, 0.60))
	_piece("box", "bronze", Vector3(0, 0.075, Z_FRONT - 0.24), Vector3(3.6, 0.02, 0.06))


func _pavement(size: Vector2, at: Vector3) -> void:
	var pavement := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = size
	pavement.mesh = surface
	pavement.position = at
	var mat := ShaderMaterial.new()
	mat.shader = PAVEMENT
	mat.set_shader_parameter("worn_stone", STONE)
	mat.set_shader_parameter("graybox", graybox)
	pavement.material_override = mat
	add_child(pavement)


func _outer_shell() -> void:
	# 分层叠放：基座 0–0.48 / 墙身 0.48–3.48 / 压顶 3.48–3.62，段间不留重叠。
	var wall_len := Z_NARTHEX - Z_BACK
	var wall_mid := (Z_NARTHEX + Z_BACK) * 0.5
	for side in [-1.0, 1.0]:
		var x: float = side * HALF_W
		_piece("box", "slate", Vector3(x, 0.24, wall_mid), Vector3(0.90, 0.48, wall_len))
		_piece("box", "chalk", Vector3(x, 1.98, wall_mid), Vector3(0.72, 3.00, wall_len))
		_piece("box", "cornice", Vector3(x, 3.55, wall_mid), Vector3(0.90, 0.14, wall_len))
		_solid(Vector3(x, 1.75, wall_mid), Vector3(0.90, 3.50, wall_len))
		for i in 8:
			var z: float = Z_NARTHEX - 1.6 - i * 4.2
			_piece("box", "chalk", Vector3(x - side * 0.42, 1.98, z), Vector3(0.62, 3.00, 0.90))
			if i < 7:
				_piece("box", "lead", Vector3(x - side * 0.40, 2.35, z + 2.1), Vector3(0.06, 1.50, 1.40))
				_piece("box", "blue", Vector3(x - side * 0.455, 2.35, z + 2.1), Vector3(0.02, 1.34, 1.24))
	for side: float in [-1,1]:
		_cross_wall(side, Z_NARTHEX, NARTHEX_HALF)
		_cross_wall(side, Z_CHANCEL, APSE_HALF)
	# 后殿两侧墙（右墙开侧门）
	var apse_len := Z_CHANCEL - Z_BACK
	var apse_mid := (Z_CHANCEL + Z_BACK) * 0.5
	for side in [-1.0, 1.0]:
		var x: float = side * APSE_HALF
		if side > 0.0:
			# z 从 −19.6 到 −17.7 与 −15.3 到 −12.6，中间 2.4 m 门洞
			var near_len := Z_CHANCEL - (-15.3)
			_piece("box", "slate", Vector3(x, 0.24, (-15.3 + Z_CHANCEL) * 0.5), Vector3(0.80, 0.48, near_len))
			_piece("box", "chalk", Vector3(x, 1.98, (-15.3 + Z_CHANCEL) * 0.5), Vector3(0.64, 3.00, near_len))
			_piece("box", "cornice", Vector3(x, 3.55, (-15.3 + Z_CHANCEL) * 0.5), Vector3(0.80, 0.14, near_len))
			_solid(Vector3(x, 1.75, (-15.3 + Z_CHANCEL) * 0.5), Vector3(0.80, 3.50, near_len))
			var far_len := -17.7 - Z_BACK
			_piece("box", "slate", Vector3(x, 0.24, (-17.7 + Z_BACK) * 0.5), Vector3(0.80, 0.48, far_len))
			_piece("box", "chalk", Vector3(x, 1.98, (-17.7 + Z_BACK) * 0.5), Vector3(0.64, 3.00, far_len))
			_piece("box", "cornice", Vector3(x, 3.55, (-17.7 + Z_BACK) * 0.5), Vector3(0.80, 0.14, far_len))
			_solid(Vector3(x, 1.75, (-17.7 + Z_BACK) * 0.5), Vector3(0.80, 3.50, far_len))
			# 门楣与两扇半开的木门
			_piece("box", "chalk", Vector3(x, 2.50, -16.5), Vector3(0.64, 0.60, 2.40))
			_solid(Vector3(x, 3.0, -16.5), Vector3(0.80, 1.00, 2.40))
			_piece("box", "oak", Vector3(x - side * 0.55, 1.15, -17.45), Vector3(0.12, 2.20, 1.10))
			_piece("box", "oak", Vector3(x - side * 0.55, 1.15, -15.55), Vector3(0.12, 2.20, 1.10))
		else:
			_piece("box", "slate", Vector3(x, 0.24, apse_mid), Vector3(0.80, 0.48, apse_len))
			_piece("box", "chalk", Vector3(x, 1.98, apse_mid), Vector3(0.64, 3.00, apse_len))
			_piece("box", "cornice", Vector3(x, 3.55, apse_mid), Vector3(0.80, 0.14, apse_len))
			_solid(Vector3(x, 1.75, apse_mid), Vector3(0.80, 3.50, apse_len))
	# 通行边界沿台后收口，中央后墙由圆弧圣坛承接。


	_solid(Vector3(0, 2.60, Z_BACK), Vector3(APSE_HALF * 2.0, 5.20, 0.90))
	# 侧门外的短通道
	_piece("box", "slate", Vector3(14.0 + 1.6, 0.11, -16.5), Vector3(3.2, 0.22, 2.6))
	_piece("box", "chalk", Vector3(14.0 + 3.2, 1.98, -16.5), Vector3(0.64, 3.00, 2.6))
	_piece("box", "chalk", Vector3(14.0 + 1.6, 1.98, -17.8), Vector3(3.2, 3.00, 0.5))
	_solid(Vector3(14.0 + 1.6, 1.75, -17.8), Vector3(3.2, 3.50, 0.5))
	_piece("box", "chalk", Vector3(14.0 + 1.6, 1.98, -15.2), Vector3(3.2, 3.00, 0.5))
	_solid(Vector3(14.0 + 1.6, 1.75, -15.2), Vector3(3.2, 3.50, 0.5))


func _cross_wall(side: float, z: float, start: float) -> void:
	var span := HALF_W - start
	var x := side * (start + span * 0.5)
	_piece("box", "slate", Vector3(x,0.24,z), Vector3(span,0.48,0.90))
	_piece("box", "chalk", Vector3(x,1.98,z), Vector3(span,3,0.72))
	_piece("box", "cornice", Vector3(x,3.55,z), Vector3(span,0.14,0.90))
	_solid(Vector3(x,1.75,z), Vector3(span,3.5,0.90))


func _narthex() -> void:
	# 前庭层高更低：基座 0–0.40 / 墙身 0.40–2.70 / 压顶 2.70–2.82。
	var depth := Z_FRONT - Z_NARTHEX
	var mid := (Z_FRONT + Z_NARTHEX) * 0.5
	for side in [-1.0, 1.0]:
		var x: float = side * NARTHEX_HALF
		_piece("box", "slate", Vector3(x, 0.20, mid), Vector3(0.80, 0.40, depth))
		_piece("box", "chalk", Vector3(x, 1.55, mid), Vector3(0.62, 2.30, depth))
		_piece("box", "cornice", Vector3(x, 2.76, mid), Vector3(0.78, 0.12, depth))
		_solid(Vector3(x, 1.40, mid), Vector3(0.80, 2.80, depth))
	var door_half := 1.6
	var wing: float = NARTHEX_HALF - door_half
	for side in [-1.0, 1.0]:
		var x: float = side * (door_half + wing * 0.5)
		_piece("box", "slate", Vector3(x, 0.20, Z_FRONT), Vector3(wing, 0.40, 0.80))
		_piece("box", "chalk", Vector3(x, 1.55, Z_FRONT), Vector3(wing, 2.30, 0.62))
		_piece("box", "cornice", Vector3(x, 2.76, Z_FRONT), Vector3(wing, 0.12, 0.78))
		_solid(Vector3(x, 1.40, Z_FRONT), Vector3(wing, 2.80, 0.90))
	_piece("box", "chalk", Vector3(0, 2.48, Z_FRONT), Vector3(door_half * 2.0, 0.50, 0.62))
	_piece("box", "cornice", Vector3(0, 2.82, Z_FRONT), Vector3(door_half * 2.0 + 0.40, 0.16, 0.78))
	_solid(Vector3(0, 2.50, Z_FRONT), Vector3(door_half * 2.0, 0.90, 0.90))
	_build_front_door()
	for x: float in [-7.2, 7.2]:
		_piece("box", "oak", Vector3(x, 0.44, 15.4), Vector3(3.40, 0.14, 0.60))
		_piece("box", "oak", Vector3(x, 0.72, 15.68), Vector3(3.40, 0.50, 0.12))
		_piece("box", "bronze", Vector3(x, 1.00, 15.68), Vector3(3.40, 0.06, 0.14))
		_solid(Vector3(x, 0.45, 15.4), Vector3(3.40, 0.90, 0.70))


func _build_front_door() -> void:
	# 两扇门做成可绕铰链旋转的实体，进门后由 _process 判定并合拢。
	var oak := palette["oak"] as StandardMaterial3D
	var bronze := palette["bronze"] as StandardMaterial3D
	for side in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.name = "DoorHingeL" if side < 0.0 else "DoorHingeR"
		hinge.position = Vector3(side * 1.6, 0.0, Z_FRONT - 0.16)
		add_child(hinge)
		var leaf := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(1.58, 2.20, 0.12)
		leaf.mesh = mesh
		leaf.material_override = oak
		leaf.position = Vector3(-side * 0.79, 1.10, 0.0)
		hinge.add_child(leaf)
		var handle := MeshInstance3D.new()
		var hmesh := BoxMesh.new()
		hmesh.size = Vector3(0.08, 0.50, 0.08)
		handle.mesh = hmesh
		handle.material_override = bronze
		handle.position = Vector3(-side * 1.52, 1.05, 0.10)
		hinge.add_child(handle)
		hinge.rotation.y = -side * deg_to_rad(96.0)
		_doors.append(hinge)
	# 关门后才启用的门洞碰撞
	_door_body = StaticBody3D.new()
	_door_body.name = "DoorBlocker"
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.2, 2.2, 0.30)
	collider.shape = box
	_door_body.add_child(collider)
	_door_body.position = Vector3(0.0, 1.10, Z_FRONT - 0.16)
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


func _colonnades() -> void:
	# 一个有石雕、尖拱和旧灰浆的模型同时构成中殿和外院。地台沉到铺装以下。
	var master := Glb.load_node(MODEL_ARCADE)
	if master == null:
		return
	for part in master.find_children("*","MeshInstance3D",true,false):
		var relief := part as MeshInstance3D
		var original := relief.get_active_material(0) as BaseMaterial3D
		if original and original.albedo_texture and original.normal_texture:
			var wash := ShaderMaterial.new()
			wash.shader = preload("res://assets/materials/chapel_whitewash.gdshader")
			wash.set_shader_parameter("relief_colour",original.albedo_texture)
			wash.set_shader_parameter("relief_normal",original.normal_texture)
			relief.material_override = wash
	for side: float in [-1,1]:
		for z: float in [-12.2, 0.0, 12.2]:
			var at := Vector3(side*(9.9 if z == 0 else 8.4),-1.25,z)
			_arcade_copy(master,at,PI if side > 0 else 0.0,Vector3(0.90,0.86,1.0))
		for z: float in [-24,-12,0,12,24]:
			_arcade_copy(master,Vector3(side*19.0,-1.17,z),PI if side>0 else 0.0,Vector3(0.85,0.71,1))
		for z: float in [-30,-18,-6,6,18,30]:
			_arcade_copy(master,Vector3(side*37.0,-1.8,z),PI if side>0 else 0.0,Vector3(0.85,0.65,1))
		for i in 3:
			var angle := (i+0.5)*PI/6
			var radial := Vector3(side*cos(angle),0,-sin(angle))
			var pos := Vector3(0,-0.44,-15.4)+radial*6.86
			var inward := -radial
			_arcade_copy(master,pos,atan2(-inward.z,inward.x),Vector3(0.36,0.66,0.34))
	master.free()


func _arcade_copy(master: Node3D, at: Vector3, yaw: float, size: Vector3) -> void:
	var copy := master.duplicate() as Node3D
	copy.transform = Transform3D(Basis(Vector3.UP,yaw).scaled_local(size),at)
	add_child(copy)


func _chancel() -> void:
	# 用连续坡面承托视觉台阶，角色沿台前或侧边都能登台。
	var points := PackedVector3Array()
	for i in 40:
		var a := TAU*i/40
		var rim := Vector3(8.5*cos(a),0,6.0*sin(a))
		points.append(rim + Vector3(0,-0.05,-16.8))
		points.append(rim*0.73 + Vector3(0,0.36,-16.8))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var platform := StaticBody3D.new()
	platform.add_child(collision)
	add_child(platform)
	_piece("box", "velvet", Vector3(0, 0.38, -15.5), Vector3(2.4, 0.025, 4.6))
	for side: float in [-1,1]:
		_piece("box","bronze",Vector3(side*1.15,0.40,-15.5),Vector3(0.055,0.012,4.6))
		for z: float in [-14.0,-7.0,0.0,7.0,14.0]:
			_solid(Vector3(side*9.6,1.1,z),Vector3(1.5,2.2,1.5))
	# 外门前的露台止于第一组台阶，防止从玩家区域踏出碰撞地面。
	_solid(Vector3(0,0.82,20.7),Vector3(7,1.8,0.44))
	for side: float in [-1,1]:
		_solid(Vector3(2.2*side,0.82,19.3),Vector3(0.4,1.8,2.9))


func _baptismal_font(at: Vector3) -> void:
	# 洗礼堂总得有一个洗礼盆。八角形石座 + 清水 + 铜沿，放在前庭左手边。
	_piece("round", "slate", at + Vector3(0, 0.20, 0), Vector3(1.02, 0.40, 1.02))
	_piece("round", "chalk", at + Vector3(0, 0.58, 0), Vector3(1.30, 0.36, 1.30))
	# 水面要压在盆口之上一点点才看得见：整只盆是实心圆柱，没有内腔可挖。
	_piece("round", "blue", at + Vector3(0, 0.775, 0), Vector3(1.10, 0.03, 1.10))
	# 铜盆沿用八段短块围一圈，不做整片圆盘——整片会把水面盖死。
	for i in 8:
		var a := TAU * float(i) / 8.0
		var p := at + Vector3(cos(a) * 0.60, 0.0, sin(a) * 0.60)
		_piece("box", "bronze", Vector3(p.x, 0.775, p.z), Vector3(0.30, 0.07, 0.10), a)
	# 盆沿上的四支残烛
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.8
		var p := at + Vector3(cos(a) * 0.42, 0.79, sin(a) * 0.42)
		_piece("round", "chalk", p + Vector3(0, 0.06, 0), Vector3(0.055, 0.12, 0.055))
		_piece("jewel", "amber", p + Vector3(0, 0.14, 0), Vector3(0.024, 0.055, 0.024))
	_solid(at + Vector3(0, 0.45, 0), Vector3(1.35, 0.90, 1.35))
	var light := OmniLight3D.new()
	light.position = at + Vector3(0.0, 1.25, 0.0)
	light.light_color = Color("#9fc4d8")
	light.light_energy = 0.7
	light.omni_range = 3.2
	add_child(light)


func _votives() -> void:
	for x: float in [-19.2, 19.2]:
		for z: float in [-9.6, -4.8, 0.0, 4.8, 9.6]:
			_piece("round", "slate", Vector3(x, 0.12, z), Vector3(0.7, 0.24, 0.7))
			_piece("round", "bronze", Vector3(x, 0.62, z), Vector3(0.14, 0.86, 0.14))
			_piece("round", "lead", Vector3(x, 1.08, z), Vector3(0.78, 0.1, 0.78))
			for i in 5:
				var a := TAU * i / 5.0
				var stem := Vector3(x + cos(a) * 0.24, 1.24, z + sin(a) * 0.24)
				_piece("round", "edge", stem, Vector3(0.07, 0.2, 0.07))
				_piece("jewel", "amber", stem + Vector3.UP * 0.14, Vector3(0.05, 0.11, 0.05))
			var light := OmniLight3D.new()
			light.position = Vector3(x, 1.75, z)
			light.light_color = Color("#ffc183")
			light.light_energy = 0.95
			light.omni_range = 4.8
			add_child(light)


func _hero_props() -> void:
	_piece("box","velvet",Vector3(0,0.034,15.6),Vector3(3.1,0.036,4.1))
	for side: float in [-1,1]:
		_piece("box","bronze",Vector3(side*1.44,0.056,15.6),Vector3(0.045,0.01,4.1))
	_fire_bowl()
	Glb.place(self, MODEL_BRAZIER, Vector3(-12.4, 0, -6.3), 90.0, 1.0)
	Glb.place(self, MODEL_ALTAR, Vector3(0, 0.34, -15.4), 90.0, 1.5)
	for side in [-1.0, 1.0]:
		var plinth := Glb.place(self, MODEL_PLINTH, Vector3(side * 3.9, 0.62, -16.0), 0.0, 1.15)
		# 台座上的一小簇蜡烛：台区两侧各一枚暖色落点，正对祭坛的暗石不塌。
		# 高度取实测算出的台座顶面，避免模型节点缩放后蜡烛陷进石头里。
		var top := _top_of(plinth) if plinth != null else 1.20
		_candles(Vector3(side * 3.9, top + 0.01, -16.0), 5, 0.30)
	var shrine := Node3D.new()
	shrine.name = "Shrine"
	shrine.position = Vector3(0, 0.34, -17.7)
	add_child(shrine)
	var model := Glb.load_node(MODEL_SHRINE)
	if model != null:
		shrine.add_child(model)
	var heartbeat := Node3D.new()
	heartbeat.name = "Heartbeat"
	heartbeat.set_script(load("res://双心跳祭龛.gd"))
	var upper := OmniLight3D.new()
	upper.name = "UpperHeartbeatLight"
	upper.position = Vector3(0, 1.42, 0.55)
	upper.light_color = Color(0.72, 0.84, 1, 1)
	upper.omni_range = 1.1
	var lower := OmniLight3D.new()
	lower.name = "LowerHeartbeatLight"
	lower.position = Vector3(0, 0.72, 0.55)
	lower.light_color = Color(1, 0.66, 0.50, 1)
	lower.omni_range = 1.1
	heartbeat.add_child(upper)
	heartbeat.add_child(lower)
	shrine.add_child(heartbeat)
	var cage := Glb.place(self, MODEL_CAGE, Vector3(12.5, 1.75, -6.3), 0.0, 1.0)
	if cage != null:
		cage.name = "HangingCage"
	for side: float in [-1,1]:
		Glb.place(self, MODEL_LOFT, Vector3(side*18.6, 0, -10.3), 90.0, 0.94)


func _fire_bowl() -> void:
	for i in 23:
		var a := i * 2.40
		var r := 0.97 * sqrt(float(i)/23)
		_piece("jewel","coal" if i%4 else "amber",Vector3(cos(a)*r,0.94,sin(a)*r),Vector3(0.33,0.17,0.26))
	for foot: float in [-1,1]:
		for end: float in [-1,1]:
			_piece("round","bronze",Vector3(foot*0.97,0.27,end*0.70),Vector3(0.28,0.54,0.28))
	for band: Array in [[0.20,0.24,1.4,"slate"],[0.42,0.27,1.7,"bronze"],[0.63,0.23,2.15,"lead"],[0.79,0.16,2.50,"bronze"],[0.88,0.06,2.29,"coal"]]:
		_piece("round",band[3],Vector3.UP*float(band[0]),Vector3(band[2],band[1],band[2]))
	_solid(Vector3(0,0.46,0),Vector3(1.7,0.92,1.7))
	var material := ShaderMaterial.new()
	material.shader = FLAME
	var sheet := SphereMesh.new()
	sheet.radial_segments = 16
	sheet.rings = 10
	for i in 9:
		var flame := MeshInstance3D.new()
		flame.mesh = sheet
		flame.material_override = material
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := TAU * i/8
		var radius := 0.65 if i < 8 else 0.0
		var h := 0.77 + 0.53 * (0.5 + 0.5*cos(3.0*a)) if i < 8 else 1.78
		flame.position = Vector3(cos(a)*radius,0.89+h/2,sin(a)*radius)
		flame.scale = Vector3(0.72,h,0.66)
		flame.rotation.y = a
		add_child(flame)


func _top_of(node: Node3D) -> float:
	# 运行时加载的 GLB 在根节点带自己的缩放，只取 mesh 局部 AABB 会算错；
	# 这里乘上 global_transform，拿真正的世界坐标顶面高度。
	if node == null or not node.is_inside_tree():
		return 0.0
	var top := -1e9
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh.mesh == null:
			continue
		var box: AABB = mesh.global_transform * mesh.mesh.get_aabb()
		top = maxf(top, box.end.y)
	return top if top > -1e8 else 0.0


func _candles(at: Vector3, count: int, radius: float, with_light := true) -> void:
	# 一簇高低错落的白蜡 + 琥珀色火苗，用来给深色石材一个近距离暖点。
	for i in count:
		var a := TAU * float(i) / float(count) + 0.4
		var r := radius * (0.55 + 0.45 * float(i % 2))
		var h := 0.09 + 0.05 * float(i % 3)
		var p := at + Vector3(cos(a) * r, 0.0, sin(a) * r)
		_piece("round", "chalk", p + Vector3(0.0, h * 0.5, 0.0), Vector3(0.055, h, 0.055))
		_piece("jewel", "amber", p + Vector3(0.0, h + 0.035, 0.0), Vector3(0.022, 0.055, 0.022))
	if with_light:
		var light := OmniLight3D.new()
		light.position = at + Vector3(0.0, 0.30, 0.0)
		light.light_color = Color("#ffb46a")
		light.light_energy = 0.85
		light.omni_range = 3.4
		add_child(light)


func _lights() -> void:
	var altar := OmniLight3D.new()
	altar.name = "AltarLantern"
	altar.position = Vector3(0, 3.6, -15.4)
	altar.light_color = Color("#ffb877")
	altar.light_energy = 1.85
	altar.omni_range = 13.0
	add_child(altar)
	_altar_light = altar

	# 祭坛正前方的低位补光：祭坛是深灰石，只靠高处那盏时正面全黑，
	# 从这个机位看只剩一团影子，读不出桌面和蜡泪。
	var key := OmniLight3D.new()
	key.name = "AltarKey"
	key.position = Vector3(0, 2.45, -14.15)
	key.light_color = Color("#ffc48f")
	key.light_energy = 0.84
	key.omni_range = 5.6
	add_child(key)

	var brazier := OmniLight3D.new()
	brazier.name = "BrazierLight"
	brazier.position = Vector3(0, 1.5, 0.0)
	brazier.light_color = Color("#ff9b52")
	brazier.light_energy = 1.55
	brazier.omni_range = 7.0
	add_child(brazier)
	_brazier_light = brazier

	var narthex := OmniLight3D.new()
	narthex.position = Vector3(0, 2.6, 15.4)
	narthex.light_color = Color("#c9d7e8")
	narthex.light_energy = 1.2
	narthex.omni_range = 7.5
	add_child(narthex)

	# 台区补光往前挪：原来贴在 Z −17 上，把后殿端墙打成一块发黄的板；
	# 现在照台面与两侧拱廊基座，端墙留给暗部。
	for side in [-1.0, 1.0]:
		var apse := OmniLight3D.new()
		apse.position = Vector3(side * 6.6, 2.7, -14.6)
		apse.light_color = Color("#ffc98f")
		apse.light_energy = 2.1
		apse.omni_range = 8.0
		add_child(apse)


func _update_waves(z: float) -> void:
	if _wave == 0 and z < 7.0:
		_wave = 1
		_spawn_wave(
			[Vector3(-3.6, 0.0, 5.4), Vector3(3.6, 0.0, 5.4), Vector3(-3.6, 0.0, -5.4), Vector3(3.6, 0.0, -5.4)],
			["grunt", "grunt", "grunt", "shooter"])
	elif _wave == 1 and _alive == 0 and z < -6.0:
		_wave = 2
		_spawn_wave(
			[Vector3(-7.0, 0.0, -10.4), Vector3(7.0, 0.0, -10.4), Vector3(0.0, 0.0, -10.9)],
			["brute", "grunt", "shooter"])


func _spawn_wave(points: Array, kinds: Array) -> void:
	for i in points.size():
		var enemy := ENEMY_SCENE.instantiate() as Node3D
		if enemy == null:
			continue
		enemy.call(&"configure", StringName(kinds[i]), 4, points[i])
		add_child(enemy)
		if enemy.has_signal(&"died"):
			enemy.connect(&"died", _on_enemy_died)
		_alive += 1


func _on_enemy_died(_enemy: Node) -> void:
	_alive = maxi(_alive - 1, 0)
	if _alive == 0 and _wave >= 2:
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
	_lore_at("LoreBrazier", Vector3(0.0, 0.5, 0.0), "记忆焚烧台",
		"把名字写在纸片上，投进火里。教会说这样罪就烧干净了。\n可灰烬里还剩下半个字。")
	_lore_at("LoreShrine", Vector3(1.8, 0.5, -16.9), "双心跳祭龛",
		"门缝里有两种节奏，一种快，一种慢。\n靠得足够近，能听出它们不是同一个人的。")


func _lore_at(node_name: String, at: Vector3, title: String, body: String) -> void:
	var area := Area3D.new()
	area.name = node_name
	area.position = at
	area.set_script(preload("res://scripts/levels/interactable.gd"))
	area.set("title", title)
	area.set("body", body)
	add_child(area)


func _build_exit_gate() -> void:
	var gate := Area3D.new()
	gate.name = "ExitGate"
	gate.position = Vector3(15.6, 1.0, -16.5)
	gate.collision_layer = 0
	gate.collision_mask = 2
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 2.4, 2.2)
	shape.shape = box
	gate.add_child(shape)
	gate.set_script(preload("res://scripts/levels/exit_gate.gd"))
	add_child(gate)
	_exit_gate = gate
	# 门闩：一根横木 + 一段碰撞，清场后自动撤掉
	_exit_bar = Node3D.new()
	_exit_bar.name = "ExitBar"
	_exit_bar.position = Vector3(13.80, 1.30, -16.5)
	add_child(_exit_bar)
	var beam := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.26, 0.30, 3.0)
	beam.mesh = mesh
	beam.material_override = palette["oak"]
	_exit_bar.add_child(beam)
	var bronze_cap := MeshInstance3D.new()
	var cap_mesh := BoxMesh.new()
	cap_mesh.size = Vector3(0.30, 0.06, 3.1)
	bronze_cap.mesh = cap_mesh
	bronze_cap.material_override = palette["bronze"]
	bronze_cap.position = Vector3(0.0, 0.18, 0.0)
	_exit_bar.add_child(bronze_cap)
	_exit_barrier = StaticBody3D.new()
	var barrier_shape := CollisionShape3D.new()
	var barrier_box := BoxShape3D.new()
	barrier_box.size = Vector3(0.5, 2.2, 2.6)
	barrier_shape.shape = barrier_box
	_exit_barrier.add_child(barrier_shape)
	_exit_barrier.position = Vector3(13.95, 1.10, -16.5)
	add_child(_exit_barrier)
