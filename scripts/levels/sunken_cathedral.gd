extends Node3D
## 第 5 关：沉没大教堂（48 m × 40 m，大 Boss 场）
##
## A 步（体量版）：只做结构、地面、水面、天井与基础光，用来验体量和正交遮挡。
## 空间：入口门廊（Z +20 ~ +12）→ 中殿竞技场（Z +12 ~ −12，X ±12）→ 祭坛高台（Z −12 ~ −20）。
## 两侧各一列 10 m 高的中殿模块柱林（X ±18），中央 24 m 宽天井完全不封顶，
## 这样 −40° 正交俯视时柱林顶盖只遮住侧廊自身，不会盖到竞技场。
## 英雄道具（祭坛、铁笼、楼廊等）留到 B 步再接。

@export var graybox := false

const Glb := preload("res://scripts/art/glb_scene.gd")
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
const MODEL_BOSS := "res://art/characters/克莱门斯/克莱门斯.glb"

const HALF_W := 22.0
const Z_FRONT := 20.0
const Z_BACK := -20.0
const ARENA_HALF := 10.0
const Z_ARENA_F := 12.0
const Z_ARENA_B := -12.0
const WALL_TOP := 13.0
const APSE_H := 0.72
const APSE_HALF := 10.0
const ORTHO := 19.0

## 中殿模块：12(X) × 10(Y) × 8(Z) 米，底面 y=0，正面朝 +X。
## 两侧各 5 片铺满 Z；右列转 180° 让正面朝内，两列拱面都对着中殿。
const NAVE_LAYOUT := [
	[-16.0, -16.0, 0.0], [-16.0, -8.0, 0.0], [-16.0, 0.0, 0.0],
	[-16.0, 8.0, 0.0], [-16.0, 16.0, 0.0],
	[16.0, -16.0, 180.0], [16.0, -8.0, 180.0], [16.0, 0.0, 180.0],
	[16.0, 8.0, 180.0], [16.0, 16.0, 180.0],
]

var palette := {}
var shapes := {}
var batches := {}
var _proto := {}
var _wall_root: Node3D


func _ready() -> void:
	var rig := get_node_or_null("CameraRig")
	if rig != null:
		rig.set("ortho_override", ORTHO)
		rig.rotation_degrees = Vector3(-40, 16, 0)

	shapes = {"box": BoxMesh.new()}
	_make_material("chalk", "#8d8776")
	_make_material("slate", "#3d444a")
	_make_material("edge", "#a89e88")
	_make_material("oak", "#3f2a24")
	_make_material("apse", "#433f39")

	_floor()
	_water()
	_shell()
	_apse()
	_nave_modules()
	_arcade()
	_hero_props()
	_boss()
	_lights()
	_flush_batches()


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

func _piece(finish: String, at: Vector3, size: Vector3) -> void:
	var key := "box/" + finish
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
	# 整座内厅铺一层 4 cm 浅水：沉没感 + 给 Boss 预警环一块反光底。
	var plane := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(HALF_W * 2.0 - 4.0, Z_FRONT - Z_BACK - 4.0)
	plane.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.16, 0.26, 0.28, 0.34)
	mat.roughness = 0.02
	mat.metallic = 0.6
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
	var depth := Z_FRONT - Z_BACK
	for side in [-1.0, 1.0]:
		var x: float = side * HALF_W
		_wall(Vector3(x, 0.25, 0), Vector3(1.2, 0.5, depth), "slate")
		_wall(Vector3(x, 6.0, 0), Vector3(0.9, 11.0, depth), "chalk")
		_wall(Vector3(x, 11.65, 0), Vector3(1.4, 0.3, depth), "edge")
		_solid(Vector3(x, 5.75, 0), Vector3(1.2, 11.5, depth))

	# 后墙：比柱林更高，退成剪影挡穿帮。
	_wall(Vector3(0, 0.25, Z_BACK), Vector3(HALF_W * 2.0, 0.5, 1.2), "slate")
	_wall(Vector3(0, 6.75, Z_BACK), Vector3(HALF_W * 2.0, 12.5, 0.9), "apse")
	_wall(Vector3(0, 13.15, Z_BACK), Vector3(HALF_W * 2.0 + 0.4, 0.3, 1.4), "edge")
	_solid(Vector3(0, 6.5, Z_BACK), Vector3(HALF_W * 2.0, 13.0, 1.2))

	# 前墙：中央 12 m 门洞、门楣 7 m，玩家从南侧进。
	var door_half := 6.0
	var wing: float = HALF_W - door_half
	for side in [-1.0, 1.0]:
		var x: float = side * (door_half + wing * 0.5)
		_wall(Vector3(x, 0.25, Z_FRONT), Vector3(wing, 0.5, 1.2), "slate")
		_wall(Vector3(x, 3.75, Z_FRONT), Vector3(wing, 6.5, 0.9), "chalk")
		_wall(Vector3(x, 7.15, Z_FRONT), Vector3(wing, 0.3, 1.4), "edge")
		_solid(Vector3(x, 3.6, Z_FRONT), Vector3(wing, 7.2, 1.2))
	_wall(Vector3(0, 7.75, Z_FRONT), Vector3(door_half * 2.0, 1.5, 1.2), "chalk")
	_wall(Vector3(0, 8.65, Z_FRONT), Vector3(door_half * 2.0 + 0.4, 0.3, 1.4), "edge")
	_solid(Vector3(0, 7.75, Z_FRONT), Vector3(door_half * 2.0, 1.8, 1.2))

	# 门内侧两扇半开的木门（体量示意，B 步再挂开关）。
	for side in [-1.0, 1.0]:
		_piece("oak", Vector3(side * 5.6, 3.4, Z_FRONT - 0.55), Vector3(0.16, 6.8, 1.0))


func _wall(at: Vector3, size: Vector3, finish: String) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = shapes["box"]
	mi.scale = size
	mi.position = at
	mi.material_override = palette[finish]
	_wall_root.add_child(mi)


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
		# A 步：整片实心碰撞，先不让玩家钻进侧廊柱林。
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

	# 台座：祭坛前一对，兼作 B 步的仪式道具位置。
	for side in [-1.0, 1.0]:
		_place(MODEL_PLINTH, Vector3(side * 2.9, APSE_H, -13.6), 0.0, 1.6)

	# 二层楼廊：坐在 3.5 m 拱廊顶上，每侧 4 段 6 m，朝内。
	for side in [-1.0, 1.0]:
		for i in 4:
			_place(MODEL_LOFT, Vector3(side * 9.4, 3.52, -10.0 + i * 6.0),
					0.0 if side < 0.0 else 180.0, 1.0)

	# 悬笼：交错挂在 6.8 m，笼底压到玩家头顶上方，破纱幔切割视野。
	for i in 6:
		var x := -5.5 if i % 2 == 0 else 5.5
		_place(MODEL_CAGE, Vector3(x, 5.6, -10.0 + i * 4.0), 0.0, 1.5)


func _boss() -> void:
	# 克莱门斯 ×1.9 站在台阶前，脚下一圈 boss.gd 同款的预警环（slam_radius 6.8）。
	var boss := _instance(MODEL_BOSS)
	if boss != null:
		boss.name = "Clemens"
		boss.position = Vector3(0.0, 2.0, -4.5)
		boss.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		boss.scale = Vector3.ONE * 2.1
		add_child(boss)
		var halo := OmniLight3D.new()
		halo.position = Vector3(0.0, 2.9, -4.5)
		halo.light_color = Color("#c08cff")
		halo.light_energy = 6.0
		halo.omni_range = 5.0
		add_child(halo)
	_telegraph(Vector3(0.0, 0.0, -4.5), 7.6)


func _telegraph(at: Vector3, radius: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.34, 0.14, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var disc := MeshInstance3D.new()
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = radius
	disc_mesh.bottom_radius = radius
	disc_mesh.height = 0.002
	disc_mesh.radial_segments = 72
	disc.mesh = disc_mesh
	disc.position = Vector3(at.x, 0.05, at.z)
	var fill_mat := mat.duplicate() as StandardMaterial3D
	fill_mat.albedo_color = Color(1.0, 0.34, 0.14, 0.2)
	disc.material_override = fill_mat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.07
	torus.outer_radius = radius + 0.07
	torus.rings = 96
	torus.ring_segments = 8
	ring.mesh = torus
	ring.position = Vector3(at.x, 0.06, at.z)
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)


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


func _lights() -> void:
	# 天井主光：从破顶斜切下来，只照亮竞技场中段。
	var sun := DirectionalLight3D.new()
	sun.name = "Skylight"
	sun.rotation_degrees = Vector3(-58, 28, 0)
	sun.light_color = Color("#cfd9e6")
	sun.light_energy = 2.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)

	# 后殿暖光，把祭坛从暗里挖出来。
	for x: float in [-6.0, 6.0]:
		var apse := OmniLight3D.new()
		apse.position = Vector3(x, 3.4, -15.0)
		apse.light_color = Color("#ffb877")
		apse.light_energy = 16.0
		apse.omni_range = 13.0
		add_child(apse)

	# 火盆光：四只记忆焚烧台各配一盏，暖光贴着地面。
	for spot_at: Array in [[-7.2, APSE_H, -13.4], [7.2, APSE_H, -13.4], [-8.6, 0.0, -9.4], [8.6, 0.0, -9.4]]:
		var fire := OmniLight3D.new()
		fire.position = Vector3(float(spot_at[0]), float(spot_at[1]) + 1.35, float(spot_at[2]))
		fire.light_color = Color("#ff9b52")
		fire.light_energy = 7.0
		fire.omni_range = 6.0
		add_child(fire)

	# 祭坛顶光：把桌式祭坛从暗背景里挖出来。
	var altar_lamp := OmniLight3D.new()
	altar_lamp.position = Vector3(0.0, 5.2, -14.6)
	altar_lamp.light_color = Color("#ffc48a")
	altar_lamp.light_energy = 30.0
	altar_lamp.omni_range = 9.5
	altar_lamp.shadow_enabled = true
	add_child(altar_lamp)

	# 天井光斑：破顶正下方一盏大范围顶光，中央亮、四周退暗。
	var shaft := OmniLight3D.new()
	shaft.position = Vector3(0.0, 10.5, 1.5)
	shaft.light_color = Color("#cfdff0")
	shaft.light_energy = 84.0
	shaft.omni_range = 27.0
	shaft.shadow_enabled = true
	add_child(shaft)

	# 入口冷光，给门洞一点纵深层次。
	var entry := OmniLight3D.new()
	entry.position = Vector3(0, 3.2, 17.0)
	entry.light_color = Color("#9db3c8")
	entry.light_energy = 9.0
	entry.omni_range = 11.0
	add_child(entry)
