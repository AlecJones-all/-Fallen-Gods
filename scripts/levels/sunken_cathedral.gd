extends Node3D
## 第 5 关：沉没大教堂（48 m × 40 m，Boss 场）
##
## 入口中庭（Z +20 ~ +12）→ 中殿竞技场（Z +12 ~ −12，X ±10）→ 祭坛高台（Z −12 ~ −20）。
## 流程对齐第 4 关：进门大门合拢锁死 → 第一波教卫 → 清空后 Boss「灰烬主教克莱门斯」
## 立于祭坛阶前 → 讨伐后落闩开侧门，走进耳房出口回关卡页。
## +X 外墙挂显示层 2：实玩跟随镜头不画它——出口耳房贴着 +X 墙，玩家走过去时
## 这面 13 m 高墙正好横在镜头与玩家之间；俯视走查与巡视相机仍可见。
## 英雄道具走运行时 GLB：`art/environments/白洗礼拜堂/` 下的 `-游戏` 件。

@export var graybox := false

const Glb := preload("res://scripts/art/glb_scene.gd")
const ENEMY_SCENE := preload("res://scenes/enemies/enemy.tscn")
const BOSS_SCENE := preload("res://scenes/enemies/clemens_boss.tscn")
const PAVEMENT := preload("res://assets/materials/sunken_floor.gdshader")
const STONE := preload("res://assets/materials/stone_crack_albedo.png")
const PLASTER := preload("res://assets/materials/plaster_albedo.png")

const MODEL_DIR := "res://art/environments/白洗礼拜堂/"
const MODEL_NAVE := MODEL_DIR + "沉没大教堂中殿-v2.glb"
const MODEL_ARCADE := "res://assets/environment/chapel_nave_module.glb"
const MODEL_ALTAR := MODEL_DIR + "主教祭坛-游戏.glb"
const MODEL_SHRINE := MODEL_DIR + "双心跳祭龛-游戏.glb"
const MODEL_BRAZIER := MODEL_DIR + "记忆焚烧台-游戏.glb"
const MODEL_LOFT := MODEL_DIR + "唱诗班楼阳台-游戏.glb"
const MODEL_CAGE := MODEL_DIR + "悬挂圣徒铁笼-游戏.glb"
const MODEL_PLINTH := MODEL_DIR + "大理石台座.glb"

const FLOOR_NUMBER := 5
const LEVEL_INDEX := 4
const LEVEL_TITLE := "沉没大教堂"

const HALF_W := 22.0
const Z_FRONT := 20.0
const Z_BACK := -20.0
const ARENA_HALF := 10.0
const Z_ARENA_F := 12.0
const Z_ARENA_B := -12.0
const APSE_H := 0.72
const APSE_HALF := 10.0
## 正门门洞半宽 6 m（A 步原样），门扇各 5.7 m，铰链贴在墙垛内侧。
const PORTAL_HALF := 6.0
const DOOR_LEAF_W := 5.7
const EXIT_Z := -16.5

## 中殿模块：12(X) × 10(Y) × 8(Z) 米，底面 y=0，正面朝 +X。
## 两侧各 5 片铺满 Z；右列转 180° 让正面朝内，两列拱面都对着中殿。
## +X 的 z=−16 一片不摆：那里改成通往侧门出口的耳房。
const NAVE_LAYOUT := [
	[-16.0, -16.0, 0.0], [-16.0, -8.0, 0.0], [-16.0, 0.0, 0.0],
	[-16.0, 8.0, 0.0], [-16.0, 16.0, 0.0],
	[16.0, -8.0, 180.0], [16.0, 0.0, 180.0], [16.0, 8.0, 180.0], [16.0, 16.0, 180.0],
]

var palette := {}
var shapes := {}
var batches := {}
var _proto := {}
var _wall_root: Node3D
var _doors: Array[Node3D] = []
var _door_body: StaticBody3D
var _player: Node3D
var _locked := false
var _wave := 0
var _alive := 0
var _exit_gate: Area3D
var _exit_bar: Node3D
var _exit_barrier: StaticBody3D
var _altar_lamp: OmniLight3D
var _brazier_lights: Array[OmniLight3D] = []
var _clock := 0.0


func _ready() -> void:
	_player = get_tree().get_first_node_in_group(&"player")
	var drum := CylinderMesh.new()
	drum.radial_segments = 20
	drum.rings = 1
	shapes = {"box": BoxMesh.new(), "drum": drum}
	_make_material("chalk", "#8d8776")
	_make_material("slate", "#3d444a")
	_make_material("edge", "#a89e88")
	_make_material("oak", "#3f2a24")
	_make_material("apse", "#433f39")
	_make_material("bronze", "#aa8451", 0.52)

	_floor()
	_water()
	_shell()
	_outshore_fill()
	_apse()
	_nave_modules()
	_arcade()
	_hero_props()
	_lights()
	_build_front_door()
	_build_exit_gate()
	_lore()
	_flush_batches()


func _process(delta: float) -> void:
	_clock += delta
	if _altar_lamp != null:
		_altar_lamp.light_energy = 16.0 + sin(_clock * 1.7) * 2.0
	for i in _brazier_lights.size():
		var flicker := sin(_clock * 7.3 + i * 1.7) * 0.8 + sin(_clock * 3.1 + i) * 0.5
		_brazier_lights[i].light_energy = 7.0 + flicker
	if _player != null and is_instance_valid(_player):
		if not _locked and _player.global_position.z < Z_ARENA_F - 0.4:
			_lock_front_door()
		_update_waves(_player.global_position.z)


# ------------------------------------------------------------------ materials

func _make_material(key: String, color: String, metal := 0.0, glow := 0.0) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.metallic = metal
	mat.roughness = 0.78 - metal * 0.35
	if key == "chalk":
		mat.albedo_texture = PLASTER
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE * 0.35
	if key == "slate":
		mat.albedo_texture = STONE
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE * 0.4
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = Color(color)
		mat.emission_energy_multiplier = glow
	palette[key] = mat


# ------------------------------------------------------------------ batching

func _piece(finish: String, at: Vector3, size: Vector3, shape := "box") -> void:
	var key := shape + "/" + finish
	if not batches.has(key):
		batches[key] = []
	batches[key].append(Transform3D(Basis.IDENTITY.scaled(size), at))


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


# ------------------------------------------------------------------ geometry

func _floor() -> void:
	var pavement := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = Vector2(HALF_W * 2.0, Z_FRONT - Z_BACK)
	pavement.mesh = surface
	var mat := ShaderMaterial.new()
	mat.shader = PAVEMENT
	mat.set_shader_parameter("stone_tex", STONE)
	mat.set_shader_parameter("wet_amount", 0.55 if graybox else 0.72)
	pavement.material_override = mat
	pavement.position = Vector3(0, 0.012, 0)
	add_child(pavement)
	_solid(Vector3(0, -0.25, 0), Vector3(HALF_W * 2.0, 0.5, Z_FRONT - Z_BACK))


func _water() -> void:
	# 4 cm 浅水铺满内厅，并往外多铺一圈：大教堂整座泡在暗水里，
	# 外围的水面接住雾色，消掉墙外的虚空（俯视和低机位都看得到）。
	var plane := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(116.0, 104.0)
	plane.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.08, 0.14, 0.17, 0.55)
	mat.roughness = 0.3
	mat.metallic = 0.3
	mat.metallic_specular = 0.15
	plane.material_override = mat
	plane.position = Vector3(0, 0.042, 0)
	plane.name = "FloodWater"
	add_child(plane)


func _shell() -> void:
	# 外壳单独挂 WallRoot，走查工具可以整体隐藏它做剖视出图。
	_wall_root = Node3D.new()
	_wall_root.name = "WallRoot"
	add_child(_wall_root)

	# 分层叠放：基座 0–0.5 / 墙身 0.5–11.5 / 压顶 11.5–11.8。
	# +X 一侧挂显示层 2：实玩跟随镜头不画它，出口耳房走到墙边不被挡；
	# 它只铺到耳房北缘（z=−12），−20~−12 的一段由 _build_exit_gate 留洞重建。
	var depth := Z_FRONT - Z_BACK
	for side in [-1.0, 1.0]:
		var x: float = side * HALF_W
		var layer := 2 if side > 0.0 else 1
		var z_mid := 0.0
		var z_len := depth
		if side > 0.0:
			z_mid = (Z_FRONT + Z_ARENA_B) * 0.5
			z_len = Z_FRONT - Z_ARENA_B
		_wall(Vector3(x, 0.25, z_mid), Vector3(1.2, 0.5, z_len), "slate", layer)
		_wall(Vector3(x, 6.0, z_mid), Vector3(0.9, 11.0, z_len), "chalk", layer)
		_wall(Vector3(x, 11.65, z_mid), Vector3(1.4, 0.3, z_len), "edge", layer)
		_solid(Vector3(x, 5.75, z_mid), Vector3(1.2, 11.5, z_len))

	# 后墙：比柱林更高，退成剪影挡穿帮。
	_wall(Vector3(0, 0.25, Z_BACK), Vector3(HALF_W * 2.0, 0.5, 1.2), "slate")
	_wall(Vector3(0, 6.75, Z_BACK), Vector3(HALF_W * 2.0, 12.5, 0.9), "apse")
	_wall(Vector3(0, 13.15, Z_BACK), Vector3(HALF_W * 2.0 + 0.4, 0.3, 1.4), "edge")
	_solid(Vector3(0, 6.5, Z_BACK), Vector3(HALF_W * 2.0, 13.0, 1.2))

	# 前墙：中央 12 m 门洞、门楣 7 m，玩家从南侧进。
	var wing: float = HALF_W - PORTAL_HALF
	for side in [-1.0, 1.0]:
		var x: float = side * (PORTAL_HALF + wing * 0.5)
		_wall(Vector3(x, 0.25, Z_FRONT), Vector3(wing, 0.5, 1.2), "slate")
		_wall(Vector3(x, 3.75, Z_FRONT), Vector3(wing, 6.5, 0.9), "chalk")
		_wall(Vector3(x, 7.15, Z_FRONT), Vector3(wing, 0.3, 1.4), "edge")
		_solid(Vector3(x, 3.6, Z_FRONT), Vector3(wing, 7.2, 1.2))
	_wall(Vector3(0, 6.8, Z_FRONT), Vector3(PORTAL_HALF * 2.0, 0.4, 0.9), "chalk")
	_wall(Vector3(0, 7.75, Z_FRONT), Vector3(PORTAL_HALF * 2.0, 1.5, 1.2), "chalk")
	_wall(Vector3(0, 8.65, Z_FRONT), Vector3(PORTAL_HALF * 2.0 + 0.4, 0.3, 1.4), "edge")
	_solid(Vector3(0, 7.75, Z_FRONT), Vector3(PORTAL_HALF * 2.0, 1.8, 1.2))
	# 两扇大门由 _build_front_door 挂铰链，进门后合拢锁死。


func _wall(at: Vector3, size: Vector3, finish: String, layer := 1) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = shapes["box"]
	mi.scale = size
	mi.position = at
	mi.material_override = palette[finish]
	mi.layers = 1 << (layer - 1)
	_wall_root.add_child(mi)


func _outshore_fill() -> void:
	# 墙外一圈塌柱与断石：泡在水里退成更远的废墟群，接住墙外的虚空。
	# 出口耳房外（x 22~27, z −18~−15）不放，给侧门通道留出干净背景。
	if graybox:
		return
	var spots := [
		Vector3(-28, 0, -14), Vector3(-31, 0, -4), Vector3(-27, 0, 6), Vector3(-30, 0, 15),
		Vector3(-26, 0, 22), Vector3(27, 0, 2), Vector3(30, 0, 10), Vector3(29, 0, -24),
		Vector3(-16, 0, 25), Vector3(0, 0, 27), Vector3(14, 0, 25), Vector3(8, 0, 29),
		Vector3(-10, 0, -26), Vector3(4, 0, -27), Vector3(18, 0, -25), Vector3(-20, 0, -24),
	]
	for i in spots.size():
		var at: Vector3 = spots[i]
		var h := 0.9 + 1.5 * absf(sin(float(i) * 2.7))
		var r := 0.75 + 0.3 * absf(cos(float(i) * 1.9))
		_piece("apse" if i % 3 == 0 else "slate",
				at + Vector3(0, h * 0.5, 0), Vector3(r * 2.0, h, r * 2.0), "drum")
		_piece("edge" if i % 2 == 0 else "slate",
				at + Vector3(r + 1.4, 0.14, 0.6 if i % 2 == 0 else -0.6),
				Vector3(2.6 + 1.2 * absf(sin(float(i))), 0.28, 0.9))


func _apse() -> void:
	# 祭坛高台 0.72 m + 三级踏步，每级 0.24 且沿 Z 拼接不重叠。
	_piece("apse", Vector3(0, APSE_H * 0.5, (Z_ARENA_B + Z_BACK) * 0.5),
			Vector3(APSE_HALF * 2.0, APSE_H, Z_ARENA_B - Z_BACK))
	_solid(Vector3(0, APSE_H * 0.5, (Z_ARENA_B + Z_BACK) * 0.5),
			Vector3(APSE_HALF * 2.0, APSE_H, Z_ARENA_B - Z_BACK))

	var steps := [
		[0.48, 0.6, -11.7],
		[0.24, 0.6, -11.1],
	]
	for step: Array in steps:
		var h: float = step[0]
		var d: float = step[1]
		var z: float = step[2]
		_piece("edge", Vector3(0, h * 0.5, z), Vector3(APSE_HALF * 2.0 + 0.4, h, d))
		_solid(Vector3(0, h * 0.5, z), Vector3(APSE_HALF * 2.0 + 0.4, h, d))


func _nave_modules() -> void:
	# 每件只载入一次，其余用 duplicate 共享 Mesh，避免 10 次 GLTF 解析。
	for spot: Array in NAVE_LAYOUT:
		var node := _instance(MODEL_NAVE)
		if node == null:
			continue
		node.position = Vector3(spot[0], 0.0, spot[1])
		node.rotation_degrees = Vector3(0.0, spot[2], 0.0)
		add_child(node)
		# 整片实心碰撞，不让玩家钻进侧廊柱林。
		_solid(Vector3(spot[0], 1.5, spot[1]), Vector3(12.0, 3.0, 8.0))


func _arcade() -> void:
	# 3.5 m 连续拱廊墙压在柱林内边界，把碎柱串成"低侧廊 + 高柱林"两层剖面。
	for side in [-1.0, 1.0]:
		for i in 3:
			var node := _instance(MODEL_ARCADE)
			if node == null:
				continue
			node.position = Vector3(side * ARENA_HALF, 0.0, -8.4 + i * 8.4)
			add_child(node)
			for panel in node.find_children("*", "MeshInstance3D", true, false):
				(panel as MeshInstance3D).material_override = palette["chalk"]


# ------------------------------------------------------------------ front door

func _build_front_door() -> void:
	# 12 m 门洞配两扇 5.7 m 实木大门：开局向内敞开、贴住两侧墙垛；
	# 玩家越线后由 _process 判定合拢（对齐第 4 关的门锁行为）。
	var oak := palette["oak"] as StandardMaterial3D
	var bronze := palette["bronze"] as StandardMaterial3D
	for side in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.name = "DoorHingeL" if side < 0.0 else "DoorHingeR"
		hinge.position = Vector3(side * PORTAL_HALF, 0.0, Z_FRONT - 0.35)
		add_child(hinge)
		var leaf := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(DOOR_LEAF_W, 6.6, 0.24)
		leaf.mesh = mesh
		leaf.material_override = oak
		leaf.position = Vector3(-side * DOOR_LEAF_W * 0.5, 3.3, 0.0)
		hinge.add_child(leaf)
		for band_y: float in [1.15, 3.3, 5.45]:
			var band := MeshInstance3D.new()
			var band_mesh := BoxMesh.new()
			band_mesh.size = Vector3(DOOR_LEAF_W - 0.15, 0.22, 0.34)
			band.mesh = band_mesh
			band.material_override = bronze
			band.position = Vector3(-side * DOOR_LEAF_W * 0.5, band_y, 0.0)
			hinge.add_child(band)
		var handle := MeshInstance3D.new()
		var handle_mesh := BoxMesh.new()
		handle_mesh.size = Vector3(0.10, 1.0, 0.10)
		handle.mesh = handle_mesh
		handle.material_override = bronze
		handle.position = Vector3(-side * (DOOR_LEAF_W - 0.35), 3.3, 0.20)
		hinge.add_child(handle)
		hinge.rotation.y = -side * deg_to_rad(104.0)
		_doors.append(hinge)
	# 关门后才启用的门洞碰撞
	_door_body = StaticBody3D.new()
	_door_body.name = "DoorBlocker"
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(PORTAL_HALF * 2.0, 2.2, 0.30)
	collider.shape = box
	_door_body.add_child(collider)
	_door_body.position = Vector3(0.0, 1.10, Z_FRONT - 0.35)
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
		tween.tween_property(hinge, "rotation:y", 0.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(_seal_doorway)


func _seal_doorway() -> void:
	for shape in _door_body.get_children():
		(shape as CollisionShape3D).disabled = false


# ------------------------------------------------------------------ combat

func _update_waves(z: float) -> void:
	if _wave == 0 and z < 7.0:
		_wave = 1
		_spawn_wave(
			[Vector3(-4.2, 0.0, 4.6), Vector3(4.2, 0.0, 4.6), Vector3(-4.2, 0.0, -4.6), Vector3(4.2, 0.0, -4.6)],
			["grunt", "grunt", "grunt", "shooter"])
	elif _wave == 1 and _alive == 0 and z < -5.0:
		_wave = 2
		_spawn_boss()


func _spawn_wave(points: Array, kinds: Array) -> void:
	for i in points.size():
		var enemy := ENEMY_SCENE.instantiate() as Node3D
		if enemy == null:
			continue
		enemy.call(&"configure", StringName(kinds[i]), FLOOR_NUMBER, points[i])
		add_child(enemy)
		if enemy.has_signal(&"died"):
			enemy.connect(&"died", _on_enemy_died)
		_alive += 1


func _spawn_boss() -> void:
	var boss := BOSS_SCENE.instantiate() as Node3D
	if boss == null:
		return
	boss.call(&"configure", FLOOR_NUMBER, Vector3(0.0, 0.06, -5.0))
	add_child(boss)
	if boss.has_signal(&"died"):
		boss.connect(&"died", _on_boss_died)


func _on_enemy_died(_enemy: Node) -> void:
	_alive = maxi(_alive - 1, 0)


func _on_boss_died(_boss: Node) -> void:
	Audio.play(&"room_clear")
	_open_exit()


# ------------------------------------------------------------------ exit

func _build_exit_gate() -> void:
	# +X 墙耳房侧门（对齐第 4 关的后殿侧门出口）：门洞 2.4 m、半开木门、
	# 门外的短通道，出口 Area 放在通道里；清场前由门闩挡住。
	var x := HALF_W
	# 墙体留洞：近段 −15.3~−11.9（北端多搭 0.1 进长墙，防共面闪烁），
	# 远段 −20~−17.7，门洞 −17.7~−15.3。
	for segment: Array in [[-15.3, -11.9], [-17.7, Z_BACK]]:
		var z0: float = segment[0]
		var z1: float = segment[1]
		var mid := (z0 + z1) * 0.5
		var seg_len := absf(z0 - z1)
		_wall(Vector3(x, 0.25, mid), Vector3(1.2, 0.5, seg_len), "slate", 2)
		_wall(Vector3(x, 6.0, mid), Vector3(0.9, 11.0, seg_len), "chalk", 2)
		_wall(Vector3(x, 11.65, mid), Vector3(1.4, 0.3, seg_len), "edge", 2)
		_solid(Vector3(x, 5.75, mid), Vector3(1.2, 11.5, seg_len))
	# 门楣与两扇半开的木门
	_wall(Vector3(x, 2.50, EXIT_Z), Vector3(0.9, 1.0, 2.40), "chalk", 2)
	_solid(Vector3(x, 3.0, EXIT_Z), Vector3(1.2, 1.00, 2.40))
	_piece("oak", Vector3(x - 0.55, 1.15, EXIT_Z - 0.95), Vector3(0.12, 2.20, 1.10))
	_piece("oak", Vector3(x - 0.55, 1.15, EXIT_Z + 0.95), Vector3(0.12, 2.20, 1.10))
	# 门外的短通道
	_piece("slate", Vector3(x + 1.6, 0.11, EXIT_Z), Vector3(3.2, 0.22, 2.6))
	_piece("chalk", Vector3(x + 3.2, 1.98, EXIT_Z), Vector3(0.64, 3.00, 2.6))
	_solid(Vector3(x + 3.2, 1.75, EXIT_Z), Vector3(0.64, 3.50, 2.6))
	for side in [-1.0, 1.0]:
		_piece("chalk", Vector3(x + 1.6, 1.98, EXIT_Z + side * 1.3), Vector3(3.2, 3.00, 0.5))
		_solid(Vector3(x + 1.6, 1.75, EXIT_Z + side * 1.3), Vector3(3.2, 3.50, 0.5))
	var hall := OmniLight3D.new()
	hall.position = Vector3(x + 1.6, 2.4, EXIT_Z)
	hall.light_color = Color("#9db3c8")
	hall.light_energy = 5.0
	hall.omni_range = 7.0
	add_child(hall)

	var gate := Area3D.new()
	gate.name = "ExitGate"
	gate.position = Vector3(x + 1.6, 1.0, EXIT_Z)
	gate.collision_layer = 0
	gate.collision_mask = 2
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 2.4, 2.2)
	shape.shape = box
	gate.add_child(shape)
	gate.set_script(preload("res://scripts/levels/exit_gate.gd"))
	gate.set("level_index", LEVEL_INDEX)
	gate.set("scene_title", LEVEL_TITLE)
	add_child(gate)
	_exit_gate = gate
	# 门闩：一根横木 + 一段碰撞，清场后自动撤掉
	_exit_bar = Node3D.new()
	_exit_bar.name = "ExitBar"
	_exit_bar.position = Vector3(x - 0.35, 1.30, EXIT_Z)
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
	_exit_barrier.position = Vector3(x - 0.45, 1.10, EXIT_Z)
	add_child(_exit_barrier)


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


# ------------------------------------------------------------------ props

func _hero_props() -> void:
	# 主祭坛 ×2.5：桌式带出檐，转过 90° 让正面朝玩家。
	_place(MODEL_ALTAR, Vector3(0.0, APSE_H, -16.0), 90.0, 2.5)
	# 双心跳祭龛分列祭坛左右，脉动光由 双心跳祭龛.gd 驱动。
	for side in [-1.0, 1.0]:
		var shrine := Node3D.new()
		shrine.name = "Shrine%s" % ("L" if side < 0.0 else "R")
		shrine.position = Vector3(side * 4.0, APSE_H, -17.8)
		add_child(shrine)
		var model := _place(MODEL_SHRINE, Vector3.ZERO, 0.0, 1.7)
		if model != null:
			remove_child(model)
			shrine.add_child(model)
		var heartbeat := Node3D.new()
		heartbeat.set_script(load("res://双心跳祭龛.gd"))
		var upper := OmniLight3D.new()
		upper.name = "UpperHeartbeatLight"
		upper.position = Vector3(0.0, 1.55, 0.6)
		upper.light_color = Color(0.72, 0.84, 1.0, 1.0)
		upper.omni_range = 1.3
		var lower := OmniLight3D.new()
		lower.name = "LowerHeartbeatLight"
		lower.position = Vector3(0.0, 0.8, 0.6)
		lower.light_color = Color(1.0, 0.66, 0.5, 1.0)
		lower.omni_range = 1.3
		heartbeat.add_child(upper)
		heartbeat.add_child(lower)
		shrine.add_child(heartbeat)

	# 火盆：台面两只照亮祭坛背墙，台阶下两只给玩家参照。
	for x: float in [-7.2, 7.2]:
		_place(MODEL_BRAZIER, Vector3(x, APSE_H, -13.4), 0.0, 1.15)
	for x: float in [-8.6, 8.6]:
		_place(MODEL_BRAZIER, Vector3(x, 0.0, -9.4), 0.0, 1.35)

	# 台座：祭坛前一对，分列供烛与契文的位置。
	for side in [-1.0, 1.0]:
		_place(MODEL_PLINTH, Vector3(side * 2.9, APSE_H, -13.6), 0.0, 1.6)

	# 二层楼廊：坐在 3.5 m 拱廊顶上，每侧 4 段 6 m，朝内。
	for side in [-1.0, 1.0]:
		for i in 4:
			_place(MODEL_LOFT, Vector3(side * 9.4, 3.52, -10.0 + i * 6.0),
					0.0 if side < 0.0 else 180.0, 1.0)

	# 悬笼：交错挂在 6.8 m，笼底压到玩家头顶上方，破纱幔切割视野。
	for i in 6:
		var cage_x := -5.5 if i % 2 == 0 else 5.5
		_place(MODEL_CAGE, Vector3(cage_x, 5.6, -10.0 + i * 4.0), 0.0, 1.5)


func _place(path: String, at: Vector3, yaw: float, factor: float) -> Node3D:
	var node := _instance(path)
	if node == null:
		return null
	node.position = at
	node.rotation_degrees = Vector3(0.0, yaw, 0.0)
	node.scale = Vector3.ONE * factor
	add_child(node)
	return node


func _instance(path: String) -> Node3D:
	if not _proto.has(path):
		_proto[path] = Glb.load_node(path)
	var proto: Node3D = _proto[path]
	if proto == null:
		return null
	return proto.duplicate() as Node3D


# ------------------------------------------------------------------ lights

func _lights() -> void:
	# 天井主光：从破顶斜切下来，只照亮竞技场中段。
	var sun := DirectionalLight3D.new()
	sun.name = "Skylight"
	sun.rotation_degrees = Vector3(-58, 28, 0)
	sun.light_color = Color("#c9d5e2")
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)

	# 后殿暖光，把祭坛从暗里挖出来。
	for x: float in [-6.0, 6.0]:
		var apse := OmniLight3D.new()
		apse.position = Vector3(x, 3.4, -15.0)
		apse.light_color = Color("#ffb877")
		apse.light_energy = 9.5
		apse.omni_range = 12.0
		add_child(apse)

	# 火盆光：四只记忆焚烧台各配一盏，暖光贴着地面。
	for spot_at: Array in [[-7.2, APSE_H, -13.4], [7.2, APSE_H, -13.4], [-8.6, 0.0, -9.4], [8.6, 0.0, -9.4]]:
		var fire := OmniLight3D.new()
		fire.position = Vector3(float(spot_at[0]), float(spot_at[1]) + 1.35, float(spot_at[2]))
		fire.light_color = Color("#ff9b52")
		fire.light_energy = 7.0
		fire.omni_range = 6.0
		add_child(fire)
		_brazier_lights.append(fire)

	# 祭坛顶光：把桌式祭坛从暗背景里挖出来。
	var altar_lamp := OmniLight3D.new()
	altar_lamp.position = Vector3(0.0, 5.2, -14.6)
	altar_lamp.light_color = Color("#ffc48a")
	altar_lamp.light_energy = 16.0
	altar_lamp.omni_range = 9.5
	altar_lamp.shadow_enabled = true
	add_child(altar_lamp)
	_altar_lamp = altar_lamp

	# 天井光斑：破顶正下方一盏大范围顶光，中央亮、四周退暗。
	var shaft := OmniLight3D.new()
	shaft.position = Vector3(0.0, 10.5, 1.5)
	shaft.light_color = Color("#cfdff0")
	shaft.light_energy = 42.0
	shaft.omni_range = 27.0
	shaft.shadow_enabled = true
	add_child(shaft)

	# 入口冷光，给门洞一点纵深层次。
	var entry := OmniLight3D.new()
	entry.position = Vector3(0, 3.2, 17.0)
	entry.light_color = Color("#9db3c8")
	entry.light_energy = 6.5
	entry.omni_range = 11.0
	add_child(entry)


# ------------------------------------------------------------------ lore

func _lore() -> void:
	_lore_at("LoreCage", Vector3(-5.5, 0.3, -6.0), "悬挂圣徒铁笼",
		"笼子悬在水面之上，锁却是新的。\n\n里面没有人。看守换了一代又一代，谁也没说过里面关过谁。\n\n只有铁条内侧一道很旧的刻痕：别救我。")
	_lore_at("LoreAltar", Vector3(0.0, APSE_H, -13.2), "主教祭坛",
		"蜡泪积了好几层，最底下那层已经变成石头。\n\n晋升仪式每年都办，圣油按桶计数。\n\n水线停在柱子第三块砖的位置——大教堂不是建在水里的，是水自己漫上来的。")


func _lore_at(node_name: String, at: Vector3, title: String, body: String) -> void:
	var area := Area3D.new()
	area.name = node_name
	area.position = at
	area.set_script(preload("res://scripts/levels/interactable.gd"))
	area.set("title", title)
	area.set("body", body)
	add_child(area)
