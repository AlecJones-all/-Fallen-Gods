extends Node3D
## 第 7 关：髓林 —— 渲染版
##
## Z 轴自北向南：A 林缘(46…38) → B 髓骨林道(38…14) → C 回声空地(14…−6) →
## D 污染密林(−6…−26) → E 兽穴(−26…−44)。总长 90 m、最宽 28 m，Y 全程 0（平林）。
##
## 美术分工：
## - 树群（16 个变体）、灌木、草丛 → MultiMesh 批处理，材质在加载时按表面名重调；
## - 骨岩-群（带贴图）、污染草簇（带贴图）→ 运行时 GLB，各摆 2 处（第二处 duplicate）；
## - 梦境兽形小怪 / 食梦狼 Boss → 同一份食梦狼 GLB，缩放与辉光区分（scripts/enemies/）；
## - 「旧世界回声」演出 → marrow_echo.gdshader 半透明记忆团，无独立模型（docs/24 口径）。
##
## 走廊约定：B/D 有蜿蜒林道（lane_b / lane_d），树群只落在道外；整图不可见边界墙。

@export var hero_props := true
## 走查/截图时可以关掉战斗，否则触发区会在机位旁刷怪。
@export var combat_enabled := true

const GlbScene := preload("res://scripts/art/glb_scene.gd")
const Runner := preload("res://scripts/levels/encounter_runner.gd")
const Interactable := preload("res://scripts/levels/interactable.gd")
## 梦境兽形小怪：复用 enemy.gd 的 visuals 换装（波次 "visuals" 指定狼 GLB），
## 缩放由 tuning 的 height 对齐，无需独立脚本。
const WOLF_VISUAL := MODEL_DIR + "食梦狼.glb"
const BOSS_SCENE := preload("res://scenes/enemies/marrow_wolf_boss.tscn")

const BONE := preload("res://assets/materials/bone_albedo.png")
const PLASTER := preload("res://assets/materials/plaster_albedo.png")
const FAR_SHADER := preload("res://assets/materials/root_stair_far.gdshader")
const VEINS_SHADER := preload("res://assets/materials/root_stair_veins.gdshader")
const ECHO_SHADER := preload("res://assets/materials/marrow_echo.gdshader")

const MODEL_DIR := "res://art/environments/髓林/"
const ROCK_GLB := MODEL_DIR + "骨岩-群-游戏.glb"
const GRASS_PATCH_GLB := MODEL_DIR + "草簇-污染-游戏.glb"

# —— 分区尺寸（Y 全程 0） ——
const Z_FRONT := 46.0
const Z_BACK := -44.0
const HALF_X := 14.0
## 走廊 B：z 14…38 的林道中心线（振幅 3.5 的半正弦）。
## 走廊 D：z −26…−6 的林道中心线（振幅 3.0，反相）。

const ORTHO := 20.0
const ECHO_SHRINE := Vector3(-3.5, 0.0, 3.0)
const BOSS_SPAWN := Vector3(0.0, 0.1, -38.0)

# —— 树变体表：glb → 目标高度 / 材质归属 ——
# 活树目标高刻意压到 7 m 级：冠幅 ~4 m，45° 俯视下才不会把走廊盖成绿屋顶。
const TREE_VARIANTS := [
	{"glb": "髓骨树-01-游戏.glb", "h": 6.5, "bark": "bark_bone", "leaf": "leaf_sage"},
	{"glb": "髓骨树-02-游戏.glb", "h": 7.0, "bark": "bark_bone", "leaf": "leaf_sage"},
	{"glb": "髓骨树-03-游戏.glb", "h": 7.5, "bark": "bark_bone", "leaf": "leaf_sage"},
	{"glb": "髓骨树-04-游戏.glb", "h": 7.0, "bark": "bark_bone", "leaf": "leaf_sage"},
	{"glb": "髓骨树-05-游戏.glb", "h": 7.5, "bark": "bark_bone", "leaf": "leaf_sage"},
	{"glb": "髓骨树-06-游戏.glb", "h": 7.5, "bark": "bark_bone", "leaf": "leaf_sage"},
	{"glb": "髓骨树-07-游戏.glb", "h": 6.5, "bark": "bark_bone", "leaf": "leaf_sage"},
	{"glb": "髓骨树-08-游戏.glb", "h": 5.5, "bark": "bark_bone", "leaf": "leaf_sage"},
	{"glb": "枯树-01-游戏.glb", "h": 7.5, "bark": "bark_dead"},
	{"glb": "枯树-02-游戏.glb", "h": 7.0, "bark": "bark_dead"},
	{"glb": "枯树-03-游戏.glb", "h": 7.5, "bark": "bark_dead"},
	{"glb": "枯树-04-游戏.glb", "h": 8.5, "bark": "bark_dead"},
	{"glb": "白桦-01-游戏.glb", "h": 8.5, "bark": "bark_birch", "leaf": "leaf_sage"},
	{"glb": "白桦-02-游戏.glb", "h": 9.0, "bark": "bark_birch", "leaf": "leaf_sage"},
	{"glb": "枯桦-01-游戏.glb", "h": 9.0, "bark": "bark_birch"},
	{"glb": "枯桦-02-游戏.glb", "h": 9.0, "bark": "bark_birch"},
]
const BUSH_VARIANTS := [
	{"glb": "灌木-散叶-游戏.glb", "h": 1.2, "leaf": "leaf_bush"},
	{"glb": "灌木-阔叶-游戏.glb", "h": 1.6, "leaf": "leaf_bush"},
	{"glb": "灌木-圆冠-游戏.glb", "h": 0.8, "leaf": "leaf_bush"},
]
const GRASS_VARIANTS := [
	{"glb": "草丛-游戏.glb", "h": 1.0, "leaf": "grass_tuft"},
]

var palette := {}
var shapes := {}
var batches := {}
var _clock := 0.0
var _runner: Node
var _gate_node: Area3D
var _boss_node: Node3D
var _boss_spawned := false
var _veins_mat: ShaderMaterial
var _echo_mats: Array[ShaderMaterial] = []
var _warm_lamp: OmniLight3D
var _variant_meshes: Array[Dictionary] = []
var _tree_places: Array[Array] = []
var _bush_places: Array[Array] = []
var _grass_places: Array[Array] = []
var _log_places: Array[Dictionary] = []


func _ready() -> void:
	var rig := get_node_or_null("CameraRig")
	if rig != null:
		rig.set("ortho_override", ORTHO)
		rig.rotation_degrees = Vector3(-40, 18, 0)

	# 锥形段：顶端半径 1、底端 0.86，关掉顶盖（盖面在俯视下会读成白斑）。
	var cone := CylinderMesh.new()
	cone.radial_segments = 10
	cone.rings = 1
	cone.height = 1.0
	cone.top_radius = 1.0
	cone.bottom_radius = 0.86
	cone.cap_top = false
	cone.cap_bottom = true
	var round_mesh := CylinderMesh.new()
	round_mesh.radial_segments = 18
	round_mesh.rings = 1
	round_mesh.height = 1.0
	var jewel := SphereMesh.new()
	jewel.radial_segments = 14
	jewel.rings = 8
	shapes = {"box": BoxMesh.new(), "round": round_mesh, "cone": cone, "jewel": jewel}

	_materials()

	_floors()
	_forest_variants()
	_zone_a()
	_zone_b()
	_zone_c()
	_zone_d()
	_zone_e()
	_forest_wall()
	_lane_arches()
	_understory()
	_build_forest()
	_backdrop()
	if hero_props:
		_hero_props()
	_lights()
	_lore()
	_exit_gate()
	if combat_enabled:
		_combat()
	_flush_batches()


func _process(delta: float) -> void:
	_clock += delta
	# 污染脉搏：9 s 一轮，只推发光与灯光，不扣血。
	var pulse := 0.5 + 0.5 * sin(_clock * TAU / 9.0)
	if _veins_mat != null:
		_veins_mat.set_shader_parameter("glow", 0.10 + pulse * 0.16)
	for mat in _echo_mats:
		mat.set_shader_parameter("intensity", 0.9 + pulse * 0.45)
	if _warm_lamp != null:
		_warm_lamp.light_energy = 2.0 + pulse * 0.7
	for node in get_children():
		if node is OmniLight3D and node.name.begins_with("PulseD"):
			(node as OmniLight3D).light_energy = 0.6 + pulse * 1.0


## 材质两类：① 三平面贴图（地面，世界坐标平铺）；② 纯色（树皮/叶冠/骨件）。
func _materials() -> void:
	_standard("ground", "#d8d0bd", PLASTER, null, 0.94, "", 0.0, 0.35)
	_standard("ground_dark", "#a59d8d", BONE, null, 0.96, "", 0.0, 0.4)
	_standard("path", "#e8e0cf", PLASTER, null, 0.88, "", 0.0, 0.5)
	_standard("shadow", "#221e1a", null, null, 1.0)
	_standard("void", "#0b0d0c", null, null, 1.0)
	_standard("bone", "#e4ddd2", BONE, null, 0.65)
	_standard("root_wood", "#a89c8c", null, null, 0.95)
	# 树皮与叶冠：GLB 无贴图，颜色就是全部质感。骨白树皮 + 灰绿病叶。
	_standard("bark_bone", "#c8bfae", null, null, 0.88)
	_standard("bark_dead", "#9d9182", null, null, 0.92)
	_standard("bark_birch", "#e6e2d8", null, null, 0.85)
	_standard("leaf_sage", "#5c7263", null, null, 0.9)
	_standard("leaf_bush", "#4c5f52", null, null, 0.9)
	_standard("grass_tuft", "#43573f", null, null, 0.9)
	# 孢子珠：林间发光的小圆珠，读作"梦的萤火"（对应第4关烛台节奏的点光）。
	_standard("spore", "#9fe8d0", null, null, 0.4, "#7fd8c0", 0.9)

	# 污染脉膜（D 区地面补丁）：复用第 6 关的静脉 shader，换成青绿梦污染配色。
	_veins_mat = ShaderMaterial.new()
	_veins_mat.shader = VEINS_SHADER
	_veins_mat.set_shader_parameter("flesh_base", Color("#17241e"))
	_veins_mat.set_shader_parameter("flesh_dark", Color("#080d0b"))
	_veins_mat.set_shader_parameter("vein_color", Color("#58c9a0"))
	_veins_mat.set_shader_parameter("vein_width", 0.012)
	_veins_mat.set_shader_parameter("glow", 0.14)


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
		if parts[0] == "cone":
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		instances += transforms.size()
	print("MARROW FOREST batches=", batches.size(), " instances=", instances)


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


func _floor(at: Vector3, size: Vector2, finish := "ground") -> void:
	var inst := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = size
	inst.mesh = surface
	inst.material_override = palette[finish]
	inst.position = at
	add_child(inst)


# —— 地面与边界 ——

func _floors() -> void:
	# 视觉地板按分区铺；碰撞用一整块（全程平地，没有坑洞）。
	_floor(Vector3(0, 0, 42.0), Vector2(22.0, 8.0))
	_floor(Vector3(0, 0, 26.0), Vector2(24.0, 24.0))
	_floor(Vector3(0, 0, 4.0), Vector2(28.0, 20.0))
	_floor(Vector3(0, 0, -16.0), Vector2(24.0, 20.0), "ground_dark")
	_floor(Vector3(0, 0, -35.0), Vector2(26.0, 18.0), "ground_dark")
	_solid(Vector3(0, -0.25, 1.0), Vector3(30.0, 0.5, Z_FRONT - Z_BACK))
	# 不可见边界：两侧 + 前后。树墙只是视觉，挡人靠这四面。
	_solid(Vector3(-HALF_X - 0.5, 2.0, 1.0), Vector3(1.0, 4.0, Z_FRONT - Z_BACK))
	_solid(Vector3(HALF_X + 0.5, 2.0, 1.0), Vector3(1.0, 4.0, Z_FRONT - Z_BACK))
	_solid(Vector3(0, 2.0, Z_FRONT + 0.5), Vector3(30.0, 4.0, 1.0))
	_solid(Vector3(0, 2.0, Z_BACK - 0.5), Vector3(30.0, 4.0, 1.0))
	# 底层林床：铺到边界外一圈，保证俯视画幅里没有露黑的地板断口（对齐第4关的"整幅填满"）。
	_floor(Vector3(0, -0.05, 1.0), Vector2(96.0, 150.0), "ground")


## 走廊 B 的林道中心线（z 14…38）。
func lane_b(z: float) -> float:
	return 3.5 * sin((z - 14.0) / 24.0 * PI)


## 走廊 D 的林道中心线（z −26…−6），反相错开 B 的弯向。
func lane_d(z: float) -> float:
	return 3.0 * sin((z + 26.0) / 20.0 * PI)


# —— 森林变体加载与批渲染 ——

func _forest_variants() -> void:
	for variant: Dictionary in TREE_VARIANTS:
		_variant_meshes.append(_load_mesh_variant(variant))
		_tree_places.append([])
	for variant: Dictionary in BUSH_VARIANTS:
		_variant_meshes.append(_load_mesh_variant(variant))
		_bush_places.append([])
	for variant: Dictionary in GRASS_VARIANTS:
		_variant_meshes.append(_load_mesh_variant(variant))
		_grass_places.append([])


## 加载一个树/灌木变体：取最大网格，按表面名换材质，返回归一化比例。
func _load_mesh_variant(variant: Dictionary) -> Dictionary:
	var node := GlbScene.load_node(MODEL_DIR + String(variant["glb"]))
	var result := {"mesh": null, "norm": 1.0}
	if node == null:
		return result
	var best_mesh: Mesh = null
	var best_size := 0.0
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).get_mesh()
		if mesh == null:
			continue
		var size := mesh.get_aabb().size.y
		if size > best_size:
			best_size = size
			best_mesh = mesh
	if best_mesh == null:
		node.free()
		return result
	var bark_key := String(variant.get("bark", ""))
	var leaf_key := String(variant.get("leaf", ""))
	for s in best_mesh.get_surface_count():
		var src := best_mesh.surface_get_material(s)
		var surf_name := src.resource_name if src != null else ""
		var assigned: Material = null
		if surf_name.contains("Leaves") or surf_name.contains("Green"):
			assigned = palette.get(leaf_key, null) if leaf_key != "" else null
		elif surf_name.contains("Bark"):
			assigned = palette.get(bark_key, null) if bark_key != "" else null
		if assigned != null:
			best_mesh.surface_set_material(s, assigned)
	# GLB 把 FBX 的厘米单位放在节点缩放里：网格局部 AABB 只有几厘米，
	# 实例化后靠节点缩放才是米制。MultiMesh 只乘网格局部坐标，
	# 所以实例缩放必须自己补上这段：norm = 目标高 / 网格局部高（可达数百）。
	var norm: float = float(variant.get("h", 8.0)) / maxf(best_size, 0.001)
	result["mesh"] = best_mesh
	result["norm"] = norm
	node.free()
	return result


## 摆一棵树：记录 MultiMesh 变换 + 树干碰撞（单一 StaticBody 承载全部圆柱）。
## 归一化后树的可视高度 ≈ variant.h × jitter，树干半径按高度比例给。
## scale_range：近镜头一侧传 (0.7, 0.9)——45° 俯视下树高几乎全投影进画面，
## 近侧高树会变成横穿画面的斜管（近矮远高，同 root_stair 的墙规则）。
func _place_tree(idx: int, at: Vector3, rng: RandomNumberGenerator, trunk_body: StaticBody3D,
		scale_range := Vector2(0.85, 1.25), lean_deg := 0.0, lean_yaw := 0.0) -> void:
	var norm: float = _variant_meshes[idx]["norm"]
	var jitter: float = rng.randf_range(scale_range.x, scale_range.y)
	var s: float = norm * jitter
	var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU))
	if lean_deg != 0.0:
		# 道廊拱门用：树身朝 lean_yaw 方向倾倒，两两相对就搭成过街的冠拱。
		var lean_dir := Vector3(sin(lean_yaw), 0.0, cos(lean_yaw))
		basis = basis.rotated(Vector3.UP.cross(lean_dir), deg_to_rad(lean_deg))
	var xf := Transform3D(basis.scaled_local(Vector3.ONE * s), at)
	_tree_places[idx].append(xf)
	var height: float = float(TREE_VARIANTS[idx].get("h", 8.0)) * jitter
	var radius: float = clampf(height * 0.055, 0.24, 0.7)
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 3.2
	collider.shape = shape
	collider.position = at + Vector3(0, 1.6, 0)
	trunk_body.add_child(collider)


## 摆一棵灌木/草丛：local_idx 是该组内变体序号，base 是它在总变体表里的偏移。
func _place_small(local_idx: int, base: int, places: Array, at: Vector3,
		rng: RandomNumberGenerator, s_min := 0.8, s_max := 1.35) -> void:
	var norm: float = _variant_meshes[base + local_idx]["norm"]
	var s: float = norm * rng.randf_range(s_min, s_max)
	places[local_idx].append(Transform3D(
		Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled_local(Vector3.ONE * s), at))


## 用变体表挑一个树。通用池：紧冠活树 62% / 白桦 18% / 细身枯树 20%。
## 宽枝的枯桦（枝展 7 m）只配远景，任何近景池都不收——45° 俯视下斜枝会缠满画面。
func _pick_any(rng: RandomNumberGenerator) -> int:
	var roll := rng.randf()
	if roll < 0.72:
		return rng.randi_range(0, 7)
	return rng.randi_range(12, 13)


## 拱门专用：细身枯树（branch 直立感强，两两相对才读得出"门"）。
func _pick_arch(rng: RandomNumberGenerator) -> int:
	return rng.randi_range(8, 11)


func _build_forest() -> void:
	_flush_variant(_tree_places, 0, TREE_VARIANTS.size(), "Trees", true)
	_flush_variant(_bush_places, TREE_VARIANTS.size(), BUSH_VARIANTS.size(), "Bush", false)
	_flush_variant(_grass_places, TREE_VARIANTS.size() + BUSH_VARIANTS.size(),
		GRASS_VARIANTS.size(), "Grass", false)
	_flush_logs()


## 倒木量少、带独立碰撞，不值得进 MultiMesh：逐棵摆 MeshInstance3D。
func _flush_logs() -> void:
	for i in _log_places.size():
		var log_data: Dictionary = _log_places[i]
		var mesh: Mesh = _variant_meshes[int(log_data["idx"])]["mesh"]
		if mesh == null:
			continue
		var inst := MeshInstance3D.new()
		inst.name = "Log%02d" % i
		inst.mesh = mesh
		inst.transform = log_data["xf"]
		add_child(inst)


func _flush_variant(places: Array, base: int, count: int, prefix: String, shadows: bool) -> void:
	for i in count:
		var list: Array = places[i]
		if list.is_empty() or _variant_meshes[base + i]["mesh"] == null:
			continue
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = _variant_meshes[base + i]["mesh"]
		multi.instance_count = list.size()
		for k in list.size():
			multi.set_instance_transform(k, list[k])
		var inst := MultiMeshInstance3D.new()
		inst.name = "%s%02d" % [prefix, i]
		inst.multimesh = multi
		if not shadows:
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)


# —— 分区 ——

func _zone_a() -> void:
	# 林缘：两排树夹出 12 m 入口，两侧骨柱当门垛，身后是雾（不可见墙在 _floors）。
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261129
	var trunks := _trunk_body()
	for i in 12:
		var z: float = 37.0 + float(i % 4) * 3.0 + rng.randf_range(-0.8, 0.8)
		for side in [-1.0, 1.0]:
			var x: float = side * rng.randf_range(5.5, 11.0)
			var near: bool = side > 0.0
			_place_tree(_pick_any(rng), Vector3(x, 0.0, z), rng, trunks,
				Vector2(0.72, 0.92) if near else Vector2(0.85, 1.25))
	for at in [Vector3(-5.2, 0, 45.0), Vector3(5.2, 0, 45.0)]:
		_piece("round", "bone", at + Vector3(0, 1.3, 0), Vector3(1.1, 2.6, 1.1))
		_piece("round", "root_wood", at + Vector3(0, 0.12, 0), Vector3(1.5, 0.24, 1.5))
		_solid(at, Vector3(1.2, 2.8, 1.2))
	_scatter_undergrowth(rng, 37.0, 46.0, 8.0, trunks)


func _zone_b() -> void:
	# 髓骨林道：半正弦林道，两侧密树（|x−lane|>5 才种），道面铺浅色土路。
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261130
	var trunks := _trunk_body()
	var z := 14.0
	while z <= 38.0:
		var lane := lane_b(z)
		var x := -13.0
		while x <= 13.0:
			var jx := x + rng.randf_range(-1.3, 1.3)
			var jz := z + rng.randf_range(-1.6, 1.6)
			var off := absf(jx - lane_b(jz))
			# 6.5 m 内不种；近镜头（+X）一侧只种无冠枯树并压矮，远侧 11 m 外才放活树。
			if off > 7.5 and rng.randf() < 0.72:
				var near: bool = jx > lane_b(jz)
				var idx: int = _pick_any(rng)
				_place_tree(idx, Vector3(jx, 0.0, jz), rng, trunks,
					Vector2(0.7, 0.9) if near else Vector2(0.85, 1.25))
			x += 4.5
		z += 4.5
	# 土路条：沿中心线 4.6 m 宽，浅一档的地面色。
	var pz := 14.5
	while pz <= 38.0:
		_piece("box", "path", Vector3(lane_b(pz), 0.02, pz), Vector3(4.6, 0.04, 2.6))
		pz += 2.6
	_ground_roots(rng, 14.0, 38.0, lane_b, 10)
	_scatter_undergrowth(rng, 14.0, 38.0, 5.2, trunks)


func _zone_c() -> void:
	# 回声空地：中央留白（遭遇战场地），西北角骨岩拱门，中央偏西是回声祭坛。
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261131
	var trunks := _trunk_body()
	var z := -6.0
	while z <= 14.0:
		var x := -13.5
		while x <= 13.5:
			var jx := x + rng.randf_range(-1.2, 1.2)
			var jz := z + rng.randf_range(-1.4, 1.4)
			var in_clearing: bool = absf(jx) < 10.5 and jz > -4.0 and jz < 11.0
			var at_edge: bool = absf(jx) < 12.5 and jz > -5.0 and jz < 12.0
			if not in_clearing and rng.randf() < 0.55:
				var near: bool = jx > 2.0
				_place_tree(_pick_any(rng), Vector3(jx, 0.0, jz), rng, trunks,
					Vector2(0.72, 0.92) if near else Vector2(0.85, 1.25))
			x += 4.2
		z += 4.2
	# 祭坛：骨盘座 + 两团回声（大小双团，错相位）。
	var shrine := ECHO_SHRINE
	_piece("round", "bone", shrine + Vector3(0, 0.22, 0), Vector3(2.6, 0.44, 2.6))
	_piece("round", "shadow", shrine + Vector3(0, 0.03, 0), Vector3(4.6, 0.06, 4.6))
	_echo_orb(shrine + Vector3(0, 2.3, 0), 1.15, 2.6, 0.5)
	_echo_orb(Vector3(3.2, 1.7, -1.8), 0.62, 1.8, 0.85)
	_ground_roots(rng, -6.0, 14.0, func(zz: float) -> float: return 0.0, 6)
	_scatter_undergrowth(rng, -6.0, 14.0, 9.5, trunks)


func _zone_d() -> void:
	# 污染密林：最密的一段，青绿脉膜地面 + 脉搏灯；狼群遭遇在这里。
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261132
	var trunks := _trunk_body()
	var z := -26.0
	while z <= -6.0:
		var x := -12.5
		while x <= 12.5:
			var jx := x + rng.randf_range(-1.0, 1.0)
			var jz := z + rng.randf_range(-1.2, 1.2)
			var off := absf(jx - lane_d(jz))
			if off > 6.5 and rng.randf() < 0.85:
				var near: bool = jx > lane_d(jz)
				_place_tree(_pick_any(rng), Vector3(jx, 0.0, jz), rng, trunks,
					Vector2(0.7, 0.9) if near else Vector2(0.85, 1.25))
			x += 3.4
		z += 3.4
	var pz := -25.0
	while pz <= -6.0:
		_piece("box", "path", Vector3(lane_d(pz), 0.02, pz), Vector3(4.2, 0.04, 2.4))
		pz += 2.4
	# 污染脉膜：三块 8—9 m 补丁，压在道侧，带随机转角避免读成方格。
	for i in 3:
		var patch: Vector3 = [Vector3(-8.5, 0.02, -12.0), Vector3(7.5, 0.02, -19.0),
			Vector3(0.0, 0.02, -24.0)][i]
		var size: float = 8.0 + 1.2 * float(i % 2)
		var mem := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(size, size)
		mem.mesh = plane
		var mat := _veins_mat.duplicate() as ShaderMaterial
		mat.set_shader_parameter("repeat_scale", Vector2(size * 0.4, size * 0.4))
		mem.material_override = mat
		mem.position = patch
		mem.rotation_degrees = Vector3(0, [18.0, -24.0, 9.0][i], 0)
		add_child(mem)
	_ground_roots(rng, -26.0, -6.0, lane_d, 12)
	_scatter_undergrowth(rng, -26.0, -6.0, 4.4, trunks)


func _zone_e() -> void:
	# 兽穴：Boss 场地半径 11.5 m 留空，四周树环 + 断骨柱；穴底一块脉膜。
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261133
	var trunks := _trunk_body()
	var z := -44.0
	while z <= -26.0:
		var x := -13.0
		while x <= 13.0:
			var jx := x + rng.randf_range(-1.0, 1.0)
			var jz := z + rng.randf_range(-1.0, 1.0)
			var dist := Vector2(jx, jz).distance_to(Vector2(BOSS_SPAWN.x, -35.0))
			# 兽穴留空半径 14：Boss 场地上空不许有树冠压顶。
			if dist > 14.0 and rng.randf() < 0.6:
				var near: bool = jx > 3.0
				_place_tree(_pick_any(rng), Vector3(jx, 0.0, jz), rng, trunks,
					Vector2(0.72, 0.92) if near else Vector2(0.75, 1.0))
			x += 3.4
		z += 3.4
	# 场地骨环：5 根断骨柱围一圈（避开门与 Boss 位）。
	var angles := [-2.4, -1.2, 0.6, 1.8, 2.9]
	for i in angles.size():
		var a: float = angles[i]
		var at := Vector3(cos(a) * 10.4, 0.0, -35.0 + sin(a) * 10.4)
		var h: float = 1.6 + fmod(float(i) * 0.9, 1.8)
		_piece("round", "bone", at + Vector3(0, h * 0.5, 0), Vector3(0.9, h, 0.9))
		_piece("round", "root_wood", at + Vector3(0, 0.1, 0), Vector3(1.3, 0.2, 1.3))
		_solid(at, Vector3(1.0, h + 0.2, 1.0))
	# 兽穴中心的暗盘：Boss 战的反光底（压小一档，不然读成黑洞）。
	_piece("round", "shadow", Vector3(0, 0.03, -35.0), Vector3(8.0, 0.06, 8.0))
	_scatter_undergrowth(rng, -44.0, -26.0, 12.0, trunks)


## 外围林墙：边界之外再铺 2—3 排密树，把俯视画幅的四个边缘全部填成"更远的林"。
## 远侧（−X / −Z）高而密，近侧（+X）矮——同 root_stair 的近矮远高规则。
## 全部落在不可见墙外，不给碰撞。选树走 _pick_any（活树为主），枯树只做点缀。
func _forest_wall() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261134
	var dummy := StaticBody3D.new()  # 林墙不参与碰撞，塞进一个不上树的哑 body
	for i in 2:
		var z := -46.0
		while z <= 48.0:
			var x: float = -(16.5 + float(i) * 5.0) + rng.randf_range(-1.4, 1.4)
			if rng.randf() < 0.85:
				_place_tree(_pick_any(rng), Vector3(x, 0.0, z), rng, dummy,
					Vector2(0.8, 1.05))
			z += 3.6
	for i in 2:
		var z := -46.0
		while z <= 48.0:
			var x: float = 16.5 + float(i) * 4.6 + rng.randf_range(-1.4, 1.4)
			if rng.randf() < 0.8:
				_place_tree(_pick_any(rng), Vector3(x, 0.0, z), rng, dummy,
					Vector2(0.6, 0.85))
			z += 3.6
	# 穴后（−Z 远端）：三层密树顶到画幅上缘，兽穴读作"林中的洞"。
	var zz := -46.5
	while zz >= -58.0:
		var x := -28.0
		while x <= 28.0:
			if rng.randf() < 0.85:
				_place_tree(_pick_any(rng), Vector3(
					x + rng.randf_range(-1.2, 1.2), 0.0, zz + rng.randf_range(-1.0, 1.0)),
					rng, dummy, Vector2(0.8, 1.05))
			x += 3.4
		zz -= 3.4
	# 林缘（+Z 近端）：矮树垫在画幅下缘，但压得更矮更远——出生点上空不压冠。
	zz = 50.5
	while zz <= 58.0:
		var x := -26.0
		while x <= 26.0:
			if rng.randf() < 0.6:
				_place_tree(_pick_any(rng), Vector3(
					x + rng.randf_range(-1.2, 1.2), 0.0, zz + rng.randf_range(-1.0, 1.0)),
					rng, dummy, Vector2(0.5, 0.7))
			x += 3.4
		zz += 3.2


## 道廊拱门：B/D 走廊每隔一段，两棵枯树向中间倾成冠拱——
## 对应第4关柱廊的节奏感，给走廊一个"门"的读法，不挡视线不挡路。
func _lane_arches() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261135
	var trunks := _trunk_body()
	var gates := []
	for z in [18.0, 26.0, 34.0]:
		gates.append({"lane": lane_b(z), "z": z})
	for z in [-10.0, -18.0]:
		gates.append({"lane": lane_d(z), "z": z})
	for g: Dictionary in gates:
		var lane: float = g["lane"]
		var z: float = g["z"]
		for side in [-1.0, 1.0]:
			var at := Vector3(lane + side * 2.9, 0.0, z + rng.randf_range(-0.6, 0.6))
			# 朝走廊中线倾 14°，两树冠在 5—6 m 高交拢。
			_place_tree(_pick_arch(rng), at, rng, trunks,
				Vector2(0.6, 0.75), 14.0, atan2(-side, 0.0) + PI * 0.5)
	# 拱下挂两粒孢子珠，夜里是"过街的灯"。
	_piece("jewel", "spore", Vector3(gates[0]["lane"], 3.4, gates[0]["z"]), Vector3(0.28, 0.28, 0.28))
	_piece("jewel", "spore", Vector3(gates[3]["lane"], 3.4, gates[3]["z"]), Vector3(0.28, 0.28, 0.28))


## 下层杂物：倒木、树桩、骨屑、孢子珠、蕨丛——把地面空隙填满（第4关的座椅层）。
func _understory() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261136
	var trunks := _trunk_body()
	# 倒木：只用最瘦的枯树-01 横躺（别的枯树连枝带杈躺一地，读成垃圾堆），
	# 贴边界摆放当"家具"，带碰撞。
	for i in 4:
		var z: float = rng.randf_range(-42.0, 44.0)
		var x: float = rng.randf_range(9.5, 13.0) * (1.0 if rng.randf() < 0.5 else -1.0)
		if _near_lane(x, z, 6.5) or _in_boss_arena(x, z, 13.5):
			continue
		var idx := 8
		var norm: float = _variant_meshes[idx]["norm"]
		var jitter: float = rng.randf_range(0.4, 0.55)
		var s: float = norm * jitter
		var yaw := rng.randf_range(0.0, TAU)
		# 先把树放倒（绕 X 转 90°），再绕全局 Y 转向——顺序反了 yaw 会失效。
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5 - 0.12)
		_log_places.append({"idx": idx,
			"xf": Transform3D(basis.scaled_local(Vector3.ONE * s),
				Vector3(x, 0.45 * jitter, z))})
		_solid(Vector3(x, 0.32, z), Vector3(1.3, 0.9, 4.8 * jitter),
			Vector3(0.0, rad_to_deg(yaw), 0.0))
	# 树桩：断骨柱的矮版，14 根散在道边。
	for i in 14:
		var z: float = rng.randf_range(-42.0, 44.0)
		var x: float = rng.randf_range(-HALF_X + 0.8, HALF_X - 0.8)
		if _near_lane(x, z, 4.0) or _in_boss_arena(x, z, 12.5):
			continue
		var h: float = rng.randf_range(0.5, 1.0)
		var r: float = rng.randf_range(0.32, 0.5)
		_piece("round", "bark_bone", Vector3(x, h * 0.5, z), Vector3(r * 2.0, h, r * 2.0))
		_piece("round", "bone", Vector3(x, h + 0.02, z), Vector3(r * 2.1, 0.08, r * 2.1))
		_solid(Vector3(x, h * 0.5, z), Vector3(r * 2.0, h, r * 2.0))
	# 骨屑：细碎骨片散在林床上，读作"这林子本来就是骨头的"。
	for i in 34:
		var z: float = rng.randf_range(-56.0, 56.0)
		var x: float = rng.randf_range(-30.0, 30.0)
		var r: float = rng.randf_range(0.10, 0.30)
		_piece("round", "bone", Vector3(x, 0.04, z), Vector3(r * 2.0, 0.07, r * 2.6))
	# 孢子珠：发光小圆球，靠近树影密一点。
	for i in 26:
		var z: float = rng.randf_range(-44.0, 46.0)
		var x: float = rng.randf_range(-HALF_X + 0.5, HALF_X - 0.5)
		var h: float = rng.randf_range(0.18, 0.55)
		var r: float = rng.randf_range(0.10, 0.2)
		_piece("jewel", "spore", Vector3(x, h, z), Vector3(r, r * 1.4, r))
	# 蕨丛：灌木-散叶缩小当地面蕨，B/D 边缘密铺。
	for i in 46:
		var z: float = rng.randf_range(-25.0, 37.0)
		var x: float = rng.randf_range(-HALF_X + 0.6, HALF_X - 0.6)
		if _near_lane(x, z, 3.4) or _in_boss_arena(x, z, 12.0):
			continue
		_place_small(rng.randi_range(0, BUSH_VARIANTS.size() - 1), TREE_VARIANTS.size(),
			_bush_places, Vector3(x, 0.0, z), rng, 0.35, 0.65)


func _in_boss_arena(x: float, z: float, margin: float) -> bool:
	return Vector2(x, z).distance_to(Vector2(BOSS_SPAWN.x, -35.0)) < margin


func _trunk_body() -> StaticBody3D:
	var body := get_node_or_null("TreeTrunks") as StaticBody3D
	if body == null:
		body = StaticBody3D.new()
		body.name = "TreeTrunks"
		add_child(body)
	return body


## 落在地面的横倒根须：锥形段串成一条带侧摆的弧，比"杆"更像根。
func _ground_roots(rng: RandomNumberGenerator, z0: float, z1: float, lane: Callable, count: int) -> void:
	for i in count:
		var z: float = rng.randf_range(z0, z1)
		var x: float = float(lane.call(z)) + (rng.randf_range(1.6, 4.8) * (1.0 if rng.randf() < 0.5 else -1.0))
		var dir := rng.randf_range(0.0, TAU)
		var length := rng.randf_range(1.4, 2.6)
		var r := rng.randf_range(0.09, 0.16)
		var wobble := rng.randf_range(0.5, 1.2)
		var phase := rng.randf_range(0.0, TAU)
		var steps := 6
		var prev := Vector3(x, 0.10, z)
		for s in steps:
			var t := (float(s) + 1.0) / float(steps)
			var p := Vector3(
				x + cos(dir) * length * t + sin(t * 5.1 + phase) * wobble * 0.25,
				0.10 + sin(t * 3.7 + phase) * 0.05,
				z + sin(dir) * length * t + cos(t * 4.3 + phase) * wobble * 0.25)
			_piece_xf("cone", "root_wood", Transform3D(
				Basis(_seg_basis(prev, p)).scaled_local(Vector3(r, prev.distance_to(p), r)),
				(prev + p) * 0.5))
			prev = p


func _seg_basis(a: Vector3, b: Vector3) -> Basis:
	var dir := (b - a).normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	return Basis(dir.cross(up).normalized(), dir, up.cross(dir).normalized())


## 灌木与草丛：贴着树影撒，避开盘的走廊与空地。
func _scatter_undergrowth(rng: RandomNumberGenerator, z0: float, z1: float, keep: float,
		trunks: StaticBody3D) -> void:
	for i in 40:
		var z: float = rng.randf_range(z0, z1)
		var x: float = rng.randf_range(-HALF_X + 0.8, HALF_X - 0.8)
		if _near_lane(x, z, keep) or _in_boss_arena(x, z, 12.0):
			continue
		_place_small(rng.randi_range(0, BUSH_VARIANTS.size() - 1), TREE_VARIANTS.size(),
			_bush_places, Vector3(x, 0.0, z), rng)
	for i in 80:
		var z: float = rng.randf_range(z0, z1)
		var x: float = rng.randf_range(-HALF_X + 0.5, HALF_X - 0.5)
		if _near_lane(x, z, 3.2) or _in_boss_arena(x, z, 12.0):
			continue
		_place_small(0, TREE_VARIANTS.size() + BUSH_VARIANTS.size(), _grass_places,
			Vector3(x, 0.0, z), rng, 0.6, 1.2)


func _near_lane(x: float, z: float, keep: float) -> bool:
	if z >= 14.0 and z <= 38.0:
		if absf(x - lane_b(z)) < keep:
			return true
	if z >= -26.0 and z <= -6.0:
		if absf(x - lane_d(z)) < keep:
			return true
	if z >= -6.0 and z <= 14.0 and absf(x) < 8.0:
		return true  # C 区空地
	return false


## 「旧世界回声」：半透明记忆团（marrow_echo shader 球），带一个错相位小团。
func _echo_orb(at: Vector3, radius: float, wisp_scale: float, seed_phase: float) -> void:
	var orb_index := _echo_mats.size()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 28
	mesh.rings = 14
	var mat := ShaderMaterial.new()
	mat.shader = ECHO_SHADER
	mat.set_shader_parameter("wisp_scale", wisp_scale)
	mat.set_shader_parameter("intensity", 1.0)
	mat.set_shader_parameter("rim_power", 1.8)
	mat.set_shader_parameter("film_amount", 0.8)
	mat.set_shader_parameter("core_amount", 0.6)
	# 撕裂相位：shader 里用 TIME，无法直接 offset，就用 scale 差异错开节奏。
	mat.set_shader_parameter("flow_speed", 0.45 + seed_phase * 0.3)
	var inst := MeshInstance3D.new()
	# 名字必须唯一：同名兄弟会被引擎改成 "@EchoOrb@2"，find_children("EchoOrb*") 就漏检。
	inst.name = "EchoOrb%d" % orb_index
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = at
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	_echo_mats.append(mat)


func _backdrop() -> void:
	# 穴后的渐变背板：树影之上有一层"更远的林"。只能放在 −Z 远端——
	# 放在镜头（+Z）一侧会把整个画面挡住。
	var far_mat := ShaderMaterial.new()
	far_mat.shader = FAR_SHADER
	var back := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(220.0, 70.0)
	back.mesh = quad
	back.material_override = far_mat
	back.position = Vector3(0, 24.0, -62.0)
	back.rotation_degrees = Vector3(0, 180, 0)
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(back)


func _hero_props() -> void:
	var t0 := Time.get_ticks_msec()
	# 骨岩-群 ×2：C 区西北角的骨拱地标 + E 兽穴右后方的骨壁。第二件 duplicate 复用网格。
	var rock := GlbScene.load_node(ROCK_GLB)
	if rock != null:
		rock.name = "BoneRockC"
		rock.scale = Vector3.ONE * 0.5
		rock.rotation_degrees = Vector3(0, 210, 0)
		rock.position = Vector3(-11.0, 0.0, -2.0)
		add_child(rock)
		_silence_shadows(rock)
		var rock2 := rock.duplicate() as Node3D
		rock2.name = "BoneRockE"
		rock2.scale = Vector3.ONE * 0.55
		rock2.rotation_degrees = Vector3(0, 140, 0)
		rock2.position = Vector3(8.0, 0.0, -41.0)
		add_child(rock2)
		_silence_shadows(rock2)
		# 岩群碰撞：两块占位盒盖住主体，别让单位穿模。
		_solid(Vector3(-11.0, 1.5, -2.0), Vector3(9.0, 3.0, 9.0))
		_solid(Vector3(8.0, 1.5, -41.0), Vector3(9.0, 3.0, 9.0))
	# 污染草簇 ×2：带贴图的草地补丁，压在 C/D 的边缘读作"污染蔓延过来"。
	# 源件贴图偏暗，albedo_color 是乘在贴图上的，抬高到 1.5 提亮。
	var patch := GlbScene.load_node(GRASS_PATCH_GLB)
	if patch != null:
		for mi in patch.find_children("*", "MeshInstance3D", true, false):
			for s in (mi as MeshInstance3D).get_mesh().get_surface_count():
				var m := (mi as MeshInstance3D).get_active_material(s)
				if m is BaseMaterial3D:
					(m as BaseMaterial3D).albedo_color = Color(1.8, 1.75, 1.55)
		patch.name = "GrassPatchC"
		patch.scale = Vector3.ONE * 0.5
		patch.rotation_degrees = Vector3(0, 30, 0)
		patch.position = Vector3(8.0, 0.0, 9.0)
		add_child(patch)
		_silence_shadows(patch)
		var patch2 := patch.duplicate() as Node3D
		patch2.name = "GrassPatchD"
		patch2.scale = Vector3.ONE * 0.42
		patch2.rotation_degrees = Vector3(0, 200, 0)
		patch2.position = Vector3(-7.0, 0.0, -14.0)
		add_child(patch2)
		_silence_shadows(patch2)
	print("MARROW FOREST hero props %.0f ms" % float(Time.get_ticks_msec() - t0))


func _silence_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_silence_shadows(child)


func _lights() -> void:
	# C 区回声祭坛的暖灯：全关唯一"人味"，从回声里漏出来的家中灯光。
	var lamp := OmniLight3D.new()
	lamp.name = "EchoWarm"
	lamp.position = ECHO_SHRINE + Vector3(0, 2.3, 0)
	lamp.light_color = Color("#ffb26b")
	lamp.light_energy = 2.4
	lamp.omni_range = 8.0
	add_child(lamp)
	_warm_lamp = lamp

	# B 林道两盏冷光：树影里读得出路。
	for at in [Vector3(lane_b(28.0), 4.0, 28.0), Vector3(lane_b(20.0), 4.0, 20.0)]:
		var fill := OmniLight3D.new()
		fill.name = "LaneFill"
		fill.position = at
		fill.light_color = Color("#9fb8a8")
		fill.light_energy = 2.4
		fill.omni_range = 14.0
		add_child(fill)

	# C/D 的污染青光：脉膜与病叶的辉光来源。
	for at in [Vector3(-8.5, 3.0, -12.0), Vector3(7.5, 3.0, -19.0), Vector3(0, 3.0, -24.0)]:
		var pulse := OmniLight3D.new()
		pulse.name = "PulseD"
		pulse.position = at
		pulse.light_color = Color("#5ec9a2")
		pulse.light_energy = 1.2
		pulse.omni_range = 10.0
		add_child(pulse)
	for at in [Vector3(3.2, 2.0, -1.8), Vector3(-6.0, 3.4, 8.0)]:
		var cyan := OmniLight3D.new()
		cyan.name = "EchoCyan"
		cyan.position = at
		cyan.light_color = Color("#79c9b0")
		cyan.light_energy = 1.5
		cyan.omni_range = 9.0
		add_child(cyan)

	# E 兽穴：三盏苍白顶光罩住 Boss 场 + 门后暖光。
	for x in [-6.0, 0.0, 6.0]:
		var den := OmniLight3D.new()
		den.name = "DenFill"
		den.position = Vector3(x, 5.0, -35.0 + absf(x) * 0.6)
		den.light_color = Color("#c9d4c8")
		den.light_energy = 2.6
		den.omni_range = 12.0
		add_child(den)
	var door := OmniLight3D.new()
	door.name = "DoorGlow"
	door.position = Vector3(0, 2.2, Z_BACK + 1.4)
	door.light_color = Color("#ffb98a")
	door.light_energy = 3.0
	door.omni_range = 7.0
	add_child(door)


func _exit_gate() -> void:
	var gate := Area3D.new()
	_gate_node = gate
	gate.name = "ExitGate"
	gate.position = Vector3(0, 1.0, Z_BACK + 1.2)
	gate.set_script(preload("res://scripts/levels/exit_gate.gd"))
	gate.set("level_index", 6)
	gate.set("scene_title", "髓林")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.6, 2.4, 1.6)
	shape.shape = box
	gate.add_child(shape)
	add_child(gate)
	# Boss 死前不响应；探针（combat_enabled=false）里直接放行。
	gate.set("monitoring", not combat_enabled)


# —— 战斗 ——

func _combat() -> void:
	_runner = Runner.new()
	_runner.name = "Encounters"
	add_child(_runner)
	_runner.setup(get_node_or_null("Player") as Node3D, 7)
	_runner.add_checkpoint(Vector3(0, 0.06, 44.0), Vector3(18, 5, 5))
	_runner.add_checkpoint(Vector3(lane_b(16.0), 0.06, 16.0), Vector3(24, 4, 3))
	_runner.add_checkpoint(Vector3(0.5, 0.06, -4.0), Vector3(26, 4, 3))
	_runner.add_checkpoint(Vector3(lane_d(-24.0), 0.06, -24.0), Vector3(22, 4, 3))

	_runner.add_encounter({
		"id": "b1",
		"trigger": {"center": Vector3(0, 1.5, 31.0), "size": Vector3(20, 6, 4)},
		"waves": [{
			"kinds": ["grunt", "grunt", "grunt"],
			"spawns": [
				Vector3(lane_b(34.0) - 2.0, 0.03, 34.0),
				Vector3(lane_b(32.0) + 0.5, 0.03, 32.0),
				Vector3(lane_b(30.0) + 2.2, 0.03, 30.0),
			],
		}],
	})
	_runner.add_encounter({
		"id": "c",
		"trigger": {"center": Vector3(0, 1.5, 7.0), "size": Vector3(26, 6, 4)},
		"waves": [
			{
				"kinds": ["grunt", "grunt", "grunt", "shooter", "shooter"],
				"spawns": [
					Vector3(-8.0, 0.03, 2.0), Vector3(8.0, 0.03, 2.0), Vector3(0.0, 0.03, 5.0),
					Vector3(-10.0, 0.03, -2.0), Vector3(10.0, 0.03, -2.0),
				],
			},
			{
				"kinds": ["grunt", "grunt", "shooter", "shooter"],
				"affix": "shielded",
				"spawns": [
					Vector3(-7.0, 0.03, -3.5), Vector3(7.0, 0.03, -3.5),
					Vector3(-9.0, 0.03, 0.0), Vector3(9.0, 0.03, 0.0),
				],
			},
		],
	})
	# 狼群：梦境兽形（食梦狼 GLB ×0.55）。
	_runner.add_encounter({
		"id": "d1",
		"trigger": {"center": Vector3(0, 1.5, -9.0), "size": Vector3(22, 6, 3.5)},
		"waves": [{
			"kinds": ["beast", "beast", "beast", "beast"],
			"visuals": [WOLF_VISUAL],
			"spawns": [
				Vector3(lane_d(-10.0) - 2.5, 0.03, -10.0),
				Vector3(lane_d(-12.5) + 2.5, 0.03, -12.5),
				Vector3(lane_d(-15.0) - 2.0, 0.03, -15.0),
				Vector3(lane_d(-17.5) + 2.0, 0.03, -17.5),
			],
		}],
	})
	_runner.add_encounter({
		"id": "d2",
		"trigger": {"center": Vector3(0, 1.5, -19.0), "size": Vector3(22, 6, 3.5)},
		"waves": [
			{
				"kinds": ["beast", "beast", "grunt", "grunt"],
				"visuals": [WOLF_VISUAL],
				"spawns": [
					Vector3(lane_d(-20.0) - 2.5, 0.03, -20.0),
					Vector3(lane_d(-21.5) + 2.5, 0.03, -21.5),
					Vector3(-6.0, 0.03, -19.0), Vector3(6.0, 0.03, -19.0),
				],
			},
			{
				"kinds": ["beast", "beast", "shooter", "shooter"],
				"visuals": [WOLF_VISUAL],
				"affix": "enraged",
				"spawns": [
					Vector3(lane_d(-23.0), 0.03, -23.0),
					Vector3(lane_d(-24.5) + 3.0, 0.03, -24.5),
					Vector3(-7.0, 0.03, -22.0), Vector3(7.0, 0.03, -22.0),
				],
			},
		],
	})
	_boss_trigger()


## Boss 不走 EncounterRunner（单场、有专属演出）：自己的触发区 + 食梦狼。
func _boss_trigger() -> void:
	var area := Area3D.new()
	area.name = "BossTrigger"
	area.collision_layer = 0
	area.collision_mask = 2
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(24, 6, 3.5)
	shape.shape = box
	area.add_child(shape)
	area.position = Vector3(0, 1.5, -29.5)
	area.body_entered.connect(_on_boss_trigger)
	add_child(area)


func _on_boss_trigger(body: Node3D) -> void:
	if _boss_spawned or body == null or not body.is_in_group(&"player"):
		return
	_boss_spawned = true
	var boss := BOSS_SCENE.instantiate() as Node3D
	if boss == null:
		return
	_boss_node = boss
	boss.call(&"configure", 7, BOSS_SPAWN)
	add_child(boss)
	if boss.has_signal(&"died"):
		boss.connect(&"died", _on_boss_died)


## Boss 死：回声从狼尸里升起来（吐出它吞下的最后一个旧世界），然后开门。
func _on_boss_died(_boss: Node) -> void:
	Audio.play(&"room_clear")
	_echo_orb(BOSS_SPAWN + Vector3(0, 2.2, 0), 2.0, 3.0, 0.6)
	var lamp := OmniLight3D.new()
	lamp.name = "ReleaseWarm"
	lamp.position = BOSS_SPAWN + Vector3(0, 2.2, 0)
	lamp.light_color = Color("#ffc98a")
	lamp.light_energy = 5.0
	lamp.omni_range = 12.0
	add_child(lamp)
	var tween := create_tween()
	tween.tween_property(lamp, "light_energy", 1.2, 4.0)
	if _gate_node != null:
		_gate_node.set("monitoring", true)
	Audio.play(&"portal_unlock")


# —— 剧情交互 ——

func _lore() -> void:
	_lore_at("LoreEcho", Vector3(-1.8, 0, 4.4), "吐出的回声",
		"狼把吃下的记忆吐了出来：一截旧世界的街巷，一盏还亮着的家中灯。\n\n它不嚼——它只是收着。收得太多了，就吐一团出来，好腾出肚子。")
	_lore_at("LoreTrail", Vector3(lane_b(24.0) + 4.0, 0, 24.0), "狼径",
		"树干上有并排的爪痕，齐胸高，四道一组。\n\n从这里往北的树影里，能数出七条并行的兽径——它们迁过群。")
	_lore_at("LoreLetter", Vector3(-4.5, 0, -33.0), "穴中的家书",
		"狼穴的垫草里压着一页没烧完的信，纸角有牙印。\n\n「……灶上留着你的那份。」只有这一行读得清。\n\n它吐出来的回声里，那盏灯的形状和信里写的灶火一模一样。")


func _lore_at(node_name: String, at: Vector3, title: String, body: String) -> void:
	var area := Area3D.new()
	area.name = node_name
	area.position = at
	area.set_script(Interactable)
	area.set("title", title)
	area.set("body", body)
	add_child(area)
