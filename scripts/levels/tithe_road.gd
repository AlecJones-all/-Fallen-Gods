extends Node3D

## 第2关「什一税道·税卡」渲染版。
##
## 与灰盒（tithe_gate_graybox.gd）的关系：
##   · 布局仍是 data/levels/tithe_gate.json 的三区（村口道 / 卡口 / 收储院，48 m），
##     走位、遭遇、传送门坐标全部沿用，规格探针不用改。
##   · 灰盒里的 BoxMesh 构件在这里全部换成带材质分层的实体，门梁与悬笼换成新 GLB。
##   · 场地整体绕 Y 转 135°，把本地 +x 对齐相机前方；所有摆位都写本地坐标。
##
## 取景：正交 14 / 俯角 −36 / 朝向 45，全部写在 `tithe_camera.gd` 与 tscn 的
## `ortho_override` 里，本脚本不碰相机（与第 1/4 关一致）。

const SPEC_PATH := "res://data/levels/tithe_gate.json"
const ENEMY_SCENE: PackedScene = preload("res://scenes/enemies/enemy.tscn")
const GLB_SCENE := preload("res://scripts/art/glb_scene.gd")
const KIT_ART := preload("res://scripts/art/kit_art.gd")

const GATE_GLB := "res://art/environments/什一税道/骨拱门梁.glb"
const CAGE_GLB := "res://art/environments/什一税道/悬吊骸骨铁笼.glb"
const MODEL_GLB := "res://art/environments/什一税道/税卡组件群.glb"

## 新件都是"无缩放导出"（包络 0.2—1.2 m），倍率按 docs 里的规格反推：
## 骨拱门梁 0.74 m 高 → ×5.0 = 3.70 m；悬笼 1.03 m 高 → ×3.3 = 3.40 m（kit 规格 3.4）。
## 探针实测（tools/_tithe_arch_probe.gd）：×5 时 0.8—1.6 m 高度的净空只有 1.80 m，
## 且模型自身偏心 −0.30 m。×6 得到 2.16 m 净宽、4.44 m 总高（仍低于 4.5 m 开放门框上限）。
const GATE_SCALE := 6.0
const GATE_Z_OFFSET := 0.40
const CAGE_SCALE := 3.3
const MODEL_SCALE := 2.35

const ROAD_HALF := 4.0
const WORLD_YAW_DEG := 135.0

const WALL_H := 3.06
const BASE_H := 0.42
const COPING_H := 0.14
const WALL_T := 0.50
const PILLAR_STEP := 6.0

var _spec: Dictionary = {}
var _materials: Dictionary = {}
var _geometry: Node3D
var _world: Node3D
var _enemies_root: Node3D
var _lamps: Array[OmniLight3D] = []
var _cages: Array[Node3D] = []
var _scale_pans: Array[Node3D] = []
var _triggered: Dictionary = {}
var _alive: int = 0
var _wave: int = 0
var _clock := 0.0
var _exit_gate: Area3D
var _exit_bar: Node3D
var _exit_barrier: StaticBody3D


func _ready() -> void:
	_spec = _load_json(SPEC_PATH)
	_materials = _make_materials()

	_world = get_node_or_null("World") as Node3D
	if _world == null:
		_world = Node3D.new()
		_world.name = "World"
		add_child(_world)
	_world.rotation.y = deg_to_rad(WORLD_YAW_DEG)

	_geometry = Node3D.new()
	_geometry.name = "Geometry"
	_world.add_child(_geometry)
	_init_shapes()

	_update_road_uniforms()
	_build_ground()
	_build_walls()
	_build_checkpoints()
	_build_gate()
	_build_fences()
	_build_booth()
	_build_cages()
	_build_diorama()
	_build_props()
	_build_granaries()
	_build_street_dressing()
	_build_hoarding()
	_build_far_layer()
	_lights()
	_build_atmosphere()
	_place_player()
	_build_exit_gate()
	_lore()
	_build_encounters()
	_tune_hud()
	_flush_batches()
	print("[TitheRoad] 场景就绪：%d 个灯光，%d 个触发遭遇" % [_lamps.size(), _triggered.size()])


func _process(delta: float) -> void:
	_clock += delta
	# 悬笼摆动：一体网格（横梁+链+笼），只能整件摇，幅度压到 ±1.6°
	for i: int in _cages.size():
		var cage := _cages[i]
		if not is_instance_valid(cage):
			continue
		var phase := float(i) * 2.1
		cage.rotation.z = deg_to_rad(1.6) * sin(_clock * 0.55 + phase)
		cage.rotation.x = deg_to_rad(0.9) * sin(_clock * 0.41 + phase * 1.7)
	# 税秤：两个盘绕横杆中点交替升降（左沉右起），周期 4.6 s、幅度 5 cm。
	# "空着也在往下沉"——这是本关唯一会自己动的叙事物。
	for i: int in _scale_pans.size():
		var pan := _scale_pans[i]
		if not is_instance_valid(pan):
			continue
		pan.position.y = 1.62 + sin(_clock * 1.37) * 0.05 * (1.0 if i == 0 else -1.0)
	# 灯火：两个周期叠加，避免机械呼吸
	for i: int in _lamps.size():
		var lamp := _lamps[i]
		if not is_instance_valid(lamp):
			continue
		var base := float(lamp.get_meta(&"base_energy", 8.0))
		var p := float(i) * 1.9
		lamp.light_energy = base * (0.90 + 0.10 * sin(_clock * 6.7 + p) + 0.04 * sin(_clock * 15.3 + p * 2.3))


# ------------------------------------------------------------------ 数据与材质

func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("TitheRoad: 读不到 %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}


func _make_materials() -> Dictionary:
	var palette: Dictionary = KIT_ART.build()

	var road := ShaderMaterial.new()
	road.shader = load("res://assets/materials/tithe_road.gdshader")
	road.set_shader_parameter("road_tex", load("res://assets/materials/stone_crack_albedo.png"))
	road.set_shader_parameter("road_normal", load("res://assets/materials/stone_crack_normal.png"))
	palette["road"] = road

	var road_stone := road.duplicate() as ShaderMaterial
	road_stone.set_shader_parameter("stone_mix", 1.0)
	palette["road_stone"] = road_stone

	var wall := ShaderMaterial.new()
	wall.shader = load("res://assets/materials/tithe_wall.gdshader")
	# 0.205 是"靠 4.6 能量的灯硬拉"时代的底色：灯一撤，墙就塌成黑带。
	# 灰白墙的 albedo 应该在 0.4 上下，暗部交给光去压，不交给材质。
	wall.set_shader_parameter("wall_tint", Color(0.400, 0.392, 0.372))
	wall.set_shader_parameter("grime_amount", 0.62)
	wall.set_shader_parameter("wall_tex", load("res://assets/materials/plaster_albedo.png"))
	wall.set_shader_parameter("wall_normal", load("res://assets/materials/plaster_normal.png"))
	palette["wall"] = wall

	var wall_dark := wall.duplicate() as ShaderMaterial
	wall_dark.set_shader_parameter("wall_tint", Color(0.360, 0.352, 0.334))
	wall_dark.set_shader_parameter("peel_amount", 0.55)
	wall_dark.set_shader_parameter("block_amount", 0.9)
	palette["wall_old"] = wall_dark

	# 压顶与柱帽走独立实色：shader 分支在强光下会把 0.22 m 的薄板烧成白条，
	# 而且实色材质不参与三平面采样，draw call 更省。
	palette["coping"] = _solid(Color(0.262, 0.254, 0.238), 0.0, 0.94)


	var far := ShaderMaterial.new()
	far.shader = load("res://assets/materials/tithe_far.gdshader")
	palette["far"] = far

	# 道具只补三种平色，其余复用 kit 的烘焙材质，draw call 不额外涨。
	# 亮度跟墙体一起抬了一档：同一场光下面，木/布/袋不该比墙暗两档。
	palette["wood"] = _solid(Color(0.300, 0.228, 0.158), 0.0, 0.86)
	palette["wood_light"] = _solid(Color(0.395, 0.310, 0.216), 0.0, 0.82)
	palette["iron"] = _solid(Color(0.135, 0.130, 0.124), 0.62, 0.58)
	palette["bone"] = _solid(Color(0.560, 0.532, 0.468), 0.0, 0.76)
	palette["cloth"] = _solid(Color(0.245, 0.205, 0.162), 0.0, 0.94)
	palette["sack"] = _solid(Color(0.430, 0.372, 0.282), 0.0, 0.95)
	palette["blood"] = _solid(Color(0.190, 0.070, 0.056), 0.0, 0.70)
	palette["puddle"] = _solid(Color(0.095, 0.100, 0.105), 0.18, 0.08)
	palette["straw"] = _solid(Color(0.185, 0.158, 0.102), 0.0, 0.95)
	palette["bronze_ring"] = _solid(Color(0.300, 0.245, 0.170), 0.35, 0.42)

	# 横墙的"背面"正对镜头，是全画面最大的受光面；用与侧墙同一档灰会读成
	# 一块干净的大理石台。单独压一档、把脏污拉满，它才像"被人摸了一百年的墙"。
	var wall_check := wall_dark.duplicate() as ShaderMaterial
	wall_check.set_shader_parameter("wall_tint", Color(0.235, 0.229, 0.216))
	wall_check.set_shader_parameter("grime_amount", 1.0)
	wall_check.set_shader_parameter("peel_amount", 0.70)
	wall_check.set_shader_parameter("streak_amount", 0.70)
	palette["wall_check"] = wall_check
	return palette


func _solid(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material


func _mat(id: String) -> Material:
	return _materials.get(id, _materials.get("wall")) as Material


## 车辙的坐标要跟旋转后的 World 对齐，所以轴与原点以世界空间推给 shader。
func _update_road_uniforms() -> void:
	var basis := _world.transform.basis
	var axis := (basis * Vector3.RIGHT)
	var origin := _world.transform.origin
	for id: String in ["road", "road_stone"]:
		var material := _materials.get(id) as ShaderMaterial
		if material == null:
			continue
		material.set_shader_parameter("road_axis", Vector2(axis.x, axis.z).normalized())
		material.set_shader_parameter("road_origin", Vector2(origin.x, origin.z))


# ------------------------------------------------------------------ 基础构件
# 和第4关同一套做法：静态方块/圆柱/球体先进批次，最后一次性冲成 MultiMesh。
# 之前每个构件一个 MeshInstance3D，493 个物体 = 937 个 draw call；
# 批处理之后同一材质同一形状只留一个实例。

const SHAPE_BOX := "box"
const SHAPE_ROUND := "round"
const SHAPE_JEWEL := "jewel"

var _shapes: Dictionary = {}
var _batches: Dictionary = {}


func _init_shapes() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var round := CylinderMesh.new()
	round.radial_segments = 14
	round.rings = 1
	round.height = 1.0
	round.top_radius = 0.5
	round.bottom_radius = 0.5
	var jewel := SphereMesh.new()
	jewel.radial_segments = 14
	jewel.rings = 7
	jewel.radius = 0.5
	jewel.height = 1.0
	_shapes = {SHAPE_BOX: box, SHAPE_ROUND: round, SHAPE_JEWEL: jewel}


func _enqueue(shape: String, material: Material, xform: Transform3D) -> void:
	var key := "%s|%d" % [shape, material.get_instance_id()]
	if not _batches.has(key):
		_batches[key] = {"material": material, "shape": shape, "xforms": []}
	(_batches[key]["xforms"] as Array).append(xform)


## 静态构件进批次；需要挂到别的节点下（板车、担架这类会整体旋转的组）时仍建实例。
func _box(center: Vector3, size: Vector3, material: Material, parent: Node3D = null,
		basis: Basis = Basis.IDENTITY) -> MeshInstance3D:
	if parent == null and basis == Basis.IDENTITY:
		_enqueue(SHAPE_BOX, material, Transform3D(Basis.IDENTITY.scaled_local(size), center))
		return null
	if parent == null and basis != Basis.IDENTITY:
		_enqueue(SHAPE_BOX, material, Transform3D(basis.scaled_local(size), center))
		return null
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.material_override = material
	instance.transform = Transform3D(basis, center)
	parent.add_child(instance)
	return instance


func _cylinder(center: Vector3, radius: float, height: float, material: Material,
		parent: Node3D = null, top_radius := -1.0, basis := Basis.IDENTITY,
		scale_mul := Vector3.ONE) -> MeshInstance3D:
	var uniform := top_radius < 0.0 or is_equal_approx(top_radius, radius)
	if parent == null and uniform:
		var b := basis.scaled_local(Vector3(radius * 2.0, height, radius * 2.0) * scale_mul)
		_enqueue(SHAPE_ROUND, material, Transform3D(b, center))
		return null
	var instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.height = height
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.radial_segments = 14
	instance.mesh = mesh
	instance.material_override = material
	instance.position = center
	instance.basis = basis
	instance.scale = scale_mul
	(parent if parent != null else _geometry).add_child(instance)
	return instance


func _sphere(center: Vector3, scale: Vector3, material: Material) -> MeshInstance3D:
	_enqueue(SHAPE_JEWEL, material, Transform3D(Basis.IDENTITY.scaled_local(scale), center))
	return null


## 把批次冲成 MultiMesh：同一材质 + 同一形状 = 一个 draw call。
func _flush_batches() -> void:
	for key: String in _batches:
		var entry: Dictionary = _batches[key]
		var xforms: Array = entry["xforms"]
		if xforms.is_empty():
			continue
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = _shapes[String(entry["shape"])]
		multi.instance_count = xforms.size()
		for i: int in xforms.size():
			multi.set_instance_transform(i, xforms[i])
		var inst := MultiMeshInstance3D.new()
		inst.name = "%s_%d" % [String(entry["shape"]), _batches.keys().find(key)]
		inst.multimesh = multi
		inst.material_override = entry["material"]
		_geometry.add_child(inst)
	print("[TitheRoad] 批次 %d 组，覆盖 %d 个静态构件" % [_batches.size(), _count_batched()])


func _count_batched() -> int:
	var total := 0
	for key: String in _batches:
		total += (_batches[key]["xforms"] as Array).size()
	return total


func _collider(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	body.rotation.y = yaw
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_geometry.add_child(body)


# ------------------------------------------------------------------ 地面

func _build_ground() -> void:
	# 墙外荒野：没有它，整座关卡就是悬在黑底上的一只白盒子
	var outside := _box(Vector3(24.0, -0.10, 0.0), Vector3(150.0, 0.16, 120.0), _mat("far"), _geometry)
	outside.name = "OutsideGround"

	# 走道三段：村口道土路 / 卡口石板 / 收储院压实土
	# 注意 _slab 的第二个参数是"长度"，不是终点 x
	_slab(-8.0, 20.0, ROAD_HALF * 2.0, 0.020, _mat("road"))          # −8…12
	_slab(12.0, 12.0, ROAD_HALF * 2.0, 0.028, _mat("road_stone"))     # 12…24
	_slab(24.0, 24.0, ROAD_HALF * 2.0, 0.016, _mat("road"))           # 24…48

	# 两侧路肩：比路面低 2 cm，用泥地材质，作为"路缘"的暗带
	_slab(-8.0, 32.0, 3.0, 0.004, _mat("road"), ROAD_HALF)
	_slab(-8.0, 32.0, 3.0, 0.004, _mat("road"), -ROAD_HALF)
	_slab(24.0, 24.0, 5.0, 0.004, _mat("road"), ROAD_HALF)
	_slab(24.0, 24.0, 5.0, 0.004, _mat("road"), -ROAD_HALF)

	# 一整块地面碰撞，路面是平的，不需要逐块碰
	_collider(Vector3(22.0, -0.5, 0.0), Vector3(72.0, 1.0, 26.0))


## 从 x0 起、跨度 length、宽 width、顶面 top_y 的薄板；z 给的是中心偏移。
func _slab(x0: float, length: float, width: float, top_y: float, material: Material, z := 0.0) -> void:
	var thickness := 0.12
	var center := Vector3(x0 + length * 0.5, top_y - thickness * 0.5, z)
	_box(center, Vector3(length, thickness, width), material)


# ------------------------------------------------------------------ 墙

const NEAR_WALL_H := 1.90
const FAR_WALL_H := WALL_H


func _build_walls() -> void:
	# 近侧只做 1.9 m 矮墙：3 m 实墙贴在镜头这一侧，会把画面下缘压成一整块黑板。
	# 矮墙外面再接一层木围挡（_build_hoarding），下缘就不是空场也不是黑块。
	_wall_run(0.0, 24.0, 7.0, false, NEAR_WALL_H)
	_wall_run(24.0, 48.0, 9.0, false, NEAR_WALL_H)
	_wall_run(0.0, 24.0, -7.0, true, FAR_WALL_H)
	_wall_run(24.0, 48.0, -9.0, true, FAR_WALL_H)
	# 出口处的横向墙（x=24 处 z 由 7 变 9 的返墙）
	_wall_run_z(24.0, 7.0, 9.0)
	_wall_run_z(24.0, -9.0, -7.0)
	# 出生点身后不砌墙：正交相机停在 x≈-12，x=0 的背墙会横在镜头与玩家之间，
	# 在画面底部压成一整块黑板。改由墙外远景剪影收边。
	_wall_run_z(48.0, -9.0, 9.0, true)


## 沿 x 的一道墙。far_side 决定窗与缺口开在哪（只开远侧，近侧挡视线）。
func _wall_run(x0: float, x1: float, z: float, far_side := false, wall_h := WALL_H) -> void:
	var x := x0
	var seg := 0
	while x < x1 - 0.01:
		var length: float = minf(4.0, x1 - x)
		var cx := x + length * 0.5
		if far_side and _is_window(cx):
			_wall_window(cx, length, z)
		elif far_side and _is_breach(cx):
			_wall_breach(cx, length, z)
		else:
			_wall_segment(cx, length, z, wall_h, "wall" if far_side else "wall_old")
		# 等距壁柱在 2:1 宽屏下读作"一排白帽子"（docs/03 批 6 已否掉一次）。
		# 改成远侧隔段一根（8 m 间距），近侧不放：近侧靠墙脚碎石与杂物打碎。
		if far_side and seg % 2 == 0:
			_pillar(cx, z, wall_h + 0.22, "wall")
		seg += 1
		x += length


func _wall_run_z(x: float, z0: float, z1: float, with_door := false) -> void:
	var z := z0
	while z < z1 - 0.01:
		var length: float = minf(4.0, z1 - z)
		var cz := z + length * 0.5
		var size := Vector3(WALL_T, WALL_H, length)
		if with_door and absf(cz) < 1.8:
			# 端墙开门：只留门楣
			_box(Vector3(x, BASE_H + (WALL_H - BASE_H) * 0.5 + 0.9, cz),
				Vector3(WALL_T, WALL_H - 2.55, length), _mat("wall"))
			_box(Vector3(x, 2.9, cz), Vector3(WALL_T + 0.1, 0.2, length), _mat("coping"))
		else:
			_box(Vector3(x, BASE_H * 0.5, cz), Vector3(WALL_T + 0.08, BASE_H, length), _mat("wall_old"))
			_box(Vector3(x, BASE_H + (WALL_H - BASE_H) * 0.5, cz), size, _mat("wall"))
			_box(Vector3(x, WALL_H + COPING_H * 0.5, cz),
				Vector3(WALL_T + 0.16, COPING_H, length + 0.02), _mat("coping"))
		_collider(Vector3(x, WALL_H * 0.5, cz), Vector3(WALL_T + 0.1, WALL_H, length))
		if absf(cz) > 1.8 or not with_door:
			_pillar_z(x, cz, WALL_H + 0.22)
		z += length


func _wall_segment(cx: float, length: float, z: float, wall_h := WALL_H, body := "wall") -> void:
	# 沿 x 的墙：长度在 X，厚度在 Z。写反会变成横在路上的梳齿。
	_box(Vector3(cx, BASE_H * 0.5, z), Vector3(length, BASE_H, WALL_T + 0.08), _mat("wall_old"))
	_box(Vector3(cx, BASE_H + (wall_h - BASE_H) * 0.5, z), Vector3(length, wall_h - BASE_H, WALL_T), _mat(body))
	_box(Vector3(cx, wall_h + COPING_H * 0.5 - 0.02, z), Vector3(length + 0.02, COPING_H + 0.04, WALL_T + 0.16), _mat("coping"))
	_collider(Vector3(cx, wall_h * 0.5, z), Vector3(length, wall_h, WALL_T + 0.1))


## 窗洞：只做窗台 + 门楣 + 两侧墙垛，中间留空，透出墙外的远景。
func _wall_window(cx: float, length: float, z: float) -> void:
	var sill_y := 1.05
	var head_y := 2.34
	# 窗下：墙脚到窗台
	_box(Vector3(cx, BASE_H * 0.5, z), Vector3(length, BASE_H, WALL_T + 0.08), _mat("wall_old"))
	_box(Vector3(cx, BASE_H + (sill_y - BASE_H) * 0.5, z),
		Vector3(length, sill_y - BASE_H, WALL_T), _mat("wall"))
	# 窗上：门楣到墙顶（中间 1.29 m 全空，透出墙外远景）
	_box(Vector3(cx, head_y + (WALL_H - head_y) * 0.5, z),
		Vector3(length, WALL_H - head_y, WALL_T), _mat("wall"))
	_box(Vector3(cx, WALL_H + COPING_H * 0.5 - 0.02, z),
		Vector3(length + 0.02, COPING_H + 0.04, WALL_T + 0.16), _mat("coping"))
	# 窗台压石 + 竖向铁栅：正交俯视下这两层才是"窗"的读数
	_box(Vector3(cx, sill_y + 0.05, z), Vector3(length, 0.10, WALL_T + 0.14), _mat("coping"))
	for i: int in 3:
		var t := (float(i) + 0.5) / 3.0
		var bx := cx - length * 0.5 + length * t
		_box(Vector3(bx, (sill_y + head_y) * 0.5, z), Vector3(0.05, head_y - sill_y, 0.07), _mat("iron"))
	_box(Vector3(cx, (sill_y + head_y) * 0.5, z - 0.30), Vector3(length, 0.15, 0.05), _mat("iron"))
	_collider(Vector3(cx, WALL_H * 0.5, z), Vector3(length, WALL_H, WALL_T + 0.1))


## 缺口：墙塌到 0.9 m，缺口里堆骨与碎石，透视线但不透人（碰撞仍按全高拦）。
func _wall_breach(cx: float, length: float, z: float) -> void:
	_box(Vector3(cx, 0.45, z), Vector3(length, 0.90, WALL_T + 0.1), _mat("wall_old"))
	_collider(Vector3(cx, WALL_H * 0.5, z), Vector3(length, WALL_H, WALL_T + 0.1))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cx * 131.0) + 7
	for i: int in 5:
		var at := Vector3(cx + rng.randf_range(-length * 0.45, length * 0.45), 0.92,
			z + rng.randf_range(-0.18, 0.18))
		var size := Vector3(rng.randf_range(0.18, 0.46), rng.randf_range(0.10, 0.26),
			rng.randf_range(0.18, 0.40))
		_box(at, size, _mat("bone") if i % 2 == 0 else _mat("stone_crack"))


func _pillar(x: float, z: float, height: float, body := "wall_old") -> void:
	_box(Vector3(x, height * 0.5, z), Vector3(0.62, height, 0.60), _mat(body))
	_box(Vector3(x, height + 0.07, z), Vector3(0.74, 0.14, 0.72), _mat("coping"))


func _pillar_z(x: float, z: float, height: float) -> void:
	_box(Vector3(x, height * 0.5, z), Vector3(0.60, height, 0.62), _mat("wall_old"))
	_box(Vector3(x, height + 0.07, z), Vector3(0.72, 0.14, 0.74), _mat("coping"))


func _is_window(cx: float) -> bool:
	return (cx > 19.5 and cx < 23.5) or (cx > 33.5 and cx < 37.5)


func _is_breach(cx: float) -> bool:
	return (cx > 29.5 and cx < 33.5) or (cx > 39.5 and cx < 43.5)


# ------------------------------------------------------------------ 门梁（新模型）

func _build_gate() -> void:
	var gate := GLB_SCENE.place(_geometry, GATE_GLB, Vector3(12.0, 0.03, GATE_Z_OFFSET), 90.0, GATE_SCALE)
	if gate != null:
		gate.name = "BoneArch"
		_tint_glb(gate, Color(0.94, 0.95, 0.98), 0.86, true)
		print("[TitheRoad] 骨拱门梁已落位 ×%.2f" % GATE_SCALE)
	# 碰撞只做两根柱：门洞必须贯通，否则 4 m 通道作废
	_collider(Vector3(12.0, 2.0, GATE_Z_OFFSET + 1.53), Vector3(1.3, 4.0, 0.95))
	_collider(Vector3(12.0, 2.0, GATE_Z_OFFSET - 1.53), Vector3(1.3, 4.0, 0.95))

	# 抬起的栅门：两根斜靠的横杆，说明"卡口平时是关的，今天放你过"
	for i: int in 2:
		_box(Vector3(13.0, 2.40 + float(i) * 0.26, 0.0),
			Vector3(0.12, 0.12, 2.0), _mat("wood"), null, Basis(Vector3.RIGHT, deg_to_rad(8.0)))
	# 门梁上的铁箍与封条
	_box(Vector3(12.0, 3.30, GATE_Z_OFFSET), Vector3(1.9, 0.06, 0.06), _mat("iron"))
	_box(Vector3(12.0, 2.90, GATE_Z_OFFSET + 0.05), Vector3(0.42, 0.62, 0.03), _mat("cloth"),
		null, Basis(Vector3.BACK, deg_to_rad(-3.0)))


# ------------------------------------------------------------------ 栅栏

func _build_fences() -> void:
	# 8 m 路被挤到 4 m：入口侧收、出口侧放
	_fence_run(Vector2(8.2, 4.0), Vector2(11.4, 2.0))
	_fence_run(Vector2(9.6, -4.0), Vector2(11.4, -2.4))
	_fence_run(Vector2(12.6, 2.0), Vector2(16.2, 4.0))
	_fence_run(Vector2(12.6, -2.0), Vector2(16.2, -4.0))
	# 收储院里的两截断栅栏。原来第二截在 x=38.4—41.6，正好被第三道横墙
	# （x=40.5）从中穿过；挪到 35.0—38.0 才落在两道墙之间。
	_fence_run(Vector2(31.0, 5.2), Vector2(34.6, 5.2))
	_fence_run(Vector2(35.0, -6.2), Vector2(38.0, -6.2))


func _fence_run(a: Vector2, b: Vector2) -> void:
	var span := a.distance_to(b)
	var steps := maxi(2, int(round(span / 1.55)))
	for i: int in steps:
		var t0 := float(i) / float(steps)
		var t1 := float(i + 1) / float(steps)
		var p0 := a.lerp(b, t0)
		var p1 := a.lerp(b, t1)
		var mid := (p0 + p1) * 0.5
		var length := p0.distance_to(p1)
		var yaw := atan2(p1.y - p0.y, p1.x - p0.x)
		var basis := Basis(Vector3.UP, -yaw)
		# 两根横杆：上杆 1.02、下杆 0.52
		for h: float in [1.02, 0.62, 0.26]:
			_box(Vector3(mid.x, h, mid.y), Vector3(length, 0.13, 0.11), _mat("wood"), _geometry, basis)
		# 每段端头的木桩 + 铁箍
		_box(Vector3(p0.x, 0.62, p0.y), Vector3(0.17, 1.26, 0.17), _mat("wood_light"))
		_box(Vector3(p0.x, 1.14, p0.y), Vector3(0.21, 0.08, 0.21), _mat("iron"))
	_collider(Vector3((a.x + b.x) * 0.5, 0.65, (a.y + b.y) * 0.5),
		Vector3(absf(b.x - a.x) + 0.4, 1.3, absf(b.y - a.y) + 0.4))


# ------------------------------------------------------------------ 横向关卡

## 侧墙沿路铺，法线与视线平行，正交下永远是 0 px——画面上只剩一条墙顶压条。
## 真正能读出体积的只有"垂直于路"的面：法线沿 ±x，正对镜头，是完整矩形。
## 所以纵深不靠偏相机（偏 8° 会让按住 W 的人一路贴墙），靠三道横墙把 48 m
## 打成四个节拍。每道的门洞净宽 2.9 m，玩家沿中轴直走不会碰。
func _build_checkpoints() -> void:
	_checkpoint(20.5, 1.45, 1.75, false)   # 过卡口后的第一道矮闸
	_checkpoint(30.5, 1.60, 1.85, true)    # 收储院正中，唯一带过梁的
	_checkpoint(40.5, 1.30, 1.60, false)   # 院尾，塌得最狠的一道


func _checkpoint(x: float, h: float, door: float, lintel: bool) -> void:
	for side: float in [-1.0, 1.0]:
		var z_a := side * door
		var z_b := side * 7.0
		var mid := (z_a + z_b) * 0.5
		var length := absf(z_b - z_a)
		_box(Vector3(x, BASE_H * 0.5, mid), Vector3(WALL_T + 0.08, BASE_H, length), _mat("wall_check"))
		_box(Vector3(x, BASE_H + (h - BASE_H) * 0.5, mid), Vector3(WALL_T, h - BASE_H, length), _mat("wall_check"))
		_box(Vector3(x, h + COPING_H * 0.5 - 0.02, mid),
			Vector3(WALL_T + 0.16, COPING_H + 0.04, length), _mat("coping"))
		_collider(Vector3(x, h * 0.5, mid), Vector3(WALL_T + 0.1, h, length))
		# 门洞立柱：3.2 m，比侧墙高 0.14 m，是唯一高于墙线的东西，画面上读作门框
		var pz := z_a + side * 0.33
		_box(Vector3(x, 1.60, pz), Vector3(0.66, 3.20, 0.66), _mat("wall_check"))
		_box(Vector3(x, 3.27, pz), Vector3(0.82, 0.14, 0.82), _mat("coping"))
		_collider(Vector3(x, 1.60, pz), Vector3(0.70, 3.20, 0.70))
		# 墙脚一堆碎石：横墙落地不能是一条直线
		var rng := RandomNumberGenerator.new()
		rng.seed = int(x * 97.0) + int(side * 13.0) + 3
		for i: int in 4:
			_box(Vector3(x + rng.randf_range(-1.4, 1.4), rng.randf_range(0.05, 0.13),
				mid + rng.randf_range(-length * 0.40, length * 0.40)),
				Vector3(rng.randf_range(0.14, 0.34), rng.randf_range(0.08, 0.18),
					rng.randf_range(0.14, 0.30)), _mat("stone_crack"),
				null, Basis(Vector3.UP, rng.randf_range(0.0, 3.14)))
	if lintel:
		_box(Vector3(x, 3.02, 0.0), Vector3(0.46, 0.40, door * 2.0 + 0.9), _mat("wall"))
		_box(Vector3(x, 3.28, 0.0), Vector3(0.60, 0.10, door * 2.0 + 1.1), _mat("coping"))
		_collider(Vector3(x, 3.02, 0.0), Vector3(0.50, 0.90, door * 2.0 + 0.9))
		# 过梁下挂一盏，光只落在门洞地面上
		_lamp(Vector3(x, 2.05, 0.0), Color(1.0, 0.52, 0.20), 1.0, 2.5)
	# 门槛石：门洞处铺一条，横墙才不是"墙上开了个洞"
	_box(Vector3(x, 0.05, 0.0), Vector3(0.92, 0.10, door * 2.0), _mat("stone_crack"))


# ------------------------------------------------------------------ 税亭

func _build_booth() -> void:
	var bx := 16.0
	var bz := -5.0
	_box(Vector3(bx, 0.05, bz), Vector3(4.0, 0.10, 4.0), _mat("stone_crack"))
	# 后墙与两侧墙（朝 +z 开口）
	_box(Vector3(bx, 1.26, bz - 1.85), Vector3(4.0, 2.52, 0.30), _mat("wall_dark"))
	_box(Vector3(bx - 1.85, 1.18, bz), Vector3(0.30, 2.36, 3.7), _mat("wall_dark"))
	_box(Vector3(bx + 1.85, 1.18, bz), Vector3(0.30, 2.36, 3.7), _mat("wall_dark"))
	# 柜台：下方挡板 + 台面
	_box(Vector3(bx, 0.52, bz + 1.55), Vector3(3.5, 1.04, 0.16), _mat("wood"))
	_box(Vector3(bx, 1.08, bz + 1.45), Vector3(3.7, 0.09, 0.62), _mat("wood_dry"))
	# 单坡顶：只盖后 2.4 m，前 1.6 m 敞开，正交俯视能看见柜台与账册
	var roof_basis := Basis(Vector3.RIGHT, deg_to_rad(-13.0))
	_box(Vector3(bx, 2.74, bz - 1.00), Vector3(4.2, 0.08, 2.10), _mat("wood_dry"), _geometry, roof_basis)
	_box(Vector3(bx, 2.86, bz - 1.96), Vector3(4.2, 0.16, 0.10), _mat("wood_light"))   # 屋脊
	_box(Vector3(bx, 2.62, bz - 0.02), Vector3(4.2, 0.10, 0.10), _mat("wood"))         # 前檐梁
	for sx: float in [-1.78, 1.78]:
		_box(Vector3(bx + sx, 1.30, bz - 0.02), Vector3(0.14, 2.60, 0.14), _mat("wood"))
		_box(Vector3(bx + sx, 2.55, bz - 0.02), Vector3(0.22, 0.12, 0.22), _mat("iron"))
	# 亭内：书桌、账册板、印章、油灯
	_box(Vector3(bx + 0.35, 0.42, bz - 1.05), Vector3(1.9, 0.84, 1.0), _mat("wood"))
	_box(Vector3(bx + 0.35, 0.90, bz - 1.05), Vector3(2.0, 0.07, 1.1), _mat("wood_light"))
	_box(Vector3(bx - 0.15, 0.955, bz - 1.0), Vector3(0.62, 0.03, 0.44), _mat("cloth"),
		null, Basis(Vector3.UP, deg_to_rad(9.0)))
	_box(Vector3(bx + 0.85, 0.99, bz - 1.18), Vector3(0.11, 0.16, 0.11), _mat("iron"))
	_cylinder(Vector3(bx + 1.15, 1.06, bz - 0.86), 0.09, 0.06, _mat("iron"))
	# 亭外：称盘、桶
	_build_scale(Vector3(6.2, 0.0, -2.2))
	_barrel(Vector3(18.4, 0.0, -6.2))
	_barrel(Vector3(18.4, 0.0, -5.4))
	_barrel(Vector3(18.0, 1.22, -5.8))


## 双盘税秤：这是第2关的"称的不是重量"，也是本关唯一的叙事焦点。
## 原来 1.6 m 柱 + 1.75 m 横杆摆在 x=13.6 的路肩上，正交下只有几像素；
## 现在放大到 2.2 m、挪到路中偏右 x=10.2（不挡中轴），给一盏顶光，
## 两个秤盘做成独立节点，绕横杆中点缓慢交替升降——"空盘也在往下沉"。
func _build_scale(at: Vector3) -> void:
	_box(Vector3(at.x, 0.05, at.z), Vector3(1.75, 0.10, 1.25), _mat("stone_crack"))
	_box(Vector3(at.x, 0.16, at.z), Vector3(1.95, 0.12, 1.45), _mat("coping"))
	_cylinder(Vector3(at.x, 1.28, at.z), 0.14, 2.20, _mat("iron"))
	# 柱头的刻度牌：法线沿 ±x，正对来路，是画面上完整的一块矩形——
	# 没有它，2.2 m 的杆子在正交俯视下读作"路灯"。做小、做灰，别抢秤盘的形。
	_box(Vector3(at.x + 0.22, 1.62, at.z), Vector3(0.05, 0.92, 0.42), _mat("bone"))
	for i: int in 4:
		_box(Vector3(at.x + 0.26, 1.32 + float(i) * 0.19, at.z), Vector3(0.02, 0.015, 0.32), _mat("iron"))
	# 柱头与吊杆。**横杆沿本地 z**：相机沿本地 +x 看，本地 z 才是屏幕的水平方向；
	# 沿 x 铺的话两个盘在画面上会变成"柱子上下一串"，读不出天平。
	# 现实中秤也是横在路中间拦人过，这一改顺带把朝向改对了。
	_box(Vector3(at.x, 2.40, at.z), Vector3(0.18, 0.18, 2.55), _mat("iron"))
	_box(Vector3(at.x, 2.48, at.z), Vector3(0.40, 0.12, 0.40), _mat("iron"))
	_cylinder(Vector3(at.x, 2.64, at.z), 0.10, 0.24, _mat("iron"))
	for side: float in [-1.0, 1.0]:
		var pz := at.z + side * 1.05
		for i: int in 3:
			var t := (float(i) - 1.0) * 0.10
			_box(Vector3(at.x + t, 2.02, pz + t * 0.35), Vector3(0.03, 0.66, 0.03), _mat("iron"))
		var pan_root := Node3D.new()
		pan_root.name = "ScalePanL" if side < 0.0 else "ScalePanR"
		pan_root.position = Vector3(at.x, 1.62, pz)
		_geometry.add_child(pan_root)
		var pan := _cylinder(Vector3.ZERO, 0.46, 0.08, _mat("iron"), pan_root, 0.52)
		if pan != null:
			pan.position = Vector3.ZERO
		# 盘沿一圈浅色铁边（挂盘上，跟着一起动）：盘心是暗的，靠这一圈才读得出"盘"
		_cylinder(Vector3(0.0, 0.05, 0.0), 0.50, 0.03, _mat("coping"), pan_root, 0.54)
		# 盘里得有东西：左盘三袋税粮、右盘一块砝码。空盘在画面上只是"两个圆"，
		# 一轻一重才读得出这是"在称"。
		if side < 0.0:
			for k: int in 3:
				var bead := MeshInstance3D.new()
				var bm := SphereMesh.new()
				bm.radius = 0.15
				bm.height = 0.26
				bead.mesh = bm
				bead.material_override = _mat("sack")
				bead.position = Vector3(float(k - 1) * 0.18, 0.14, 0.0)
				pan_root.add_child(bead)
		else:
			var weight := MeshInstance3D.new()
			var wm := BoxMesh.new()
			wm.size = Vector3(0.22, 0.20, 0.18)
			weight.mesh = wm
			weight.material_override = _mat("iron")
			weight.position = Vector3(0.0, 0.13, 0.0)
			pan_root.add_child(weight)
		_scale_pans.append(pan_root)
	_collider(Vector3(at.x, 0.55, at.z), Vector3(1.95, 1.10, 1.45))
	# 秤盘下的地台阴影与散落的税物：空盘、几枚铜钱大小的铁片
	for i: int in 5:
		var a := TAU * float(i) / 5.0
		_box(Vector3(at.x + cos(a) * 0.55, 0.20, at.z + sin(a) * 0.42),
			Vector3(0.10, 0.03, 0.08), _mat("iron"), null, Basis(Vector3.UP, a))
	_lamp(Vector3(at.x, 2.95, at.z), Color(1.0, 0.60, 0.30), 1.4, 3.4)


func _barrel(at: Vector3) -> void:
	_cylinder(at + Vector3(0.0, 0.60, 0.0), 0.34, 1.20, _mat("wood"))
	_cylinder(at + Vector3(0.0, 0.24, 0.0), 0.355, 0.08, _mat("iron"))
	_cylinder(at + Vector3(0.0, 0.96, 0.0), 0.355, 0.08, _mat("iron"))


# ------------------------------------------------------------------ 悬笼（新模型）

## 第三件新模型（税卡组件群）只作微缩：它本身是 49.6 万面的连体场景，
## 拆件进关卡要减面；先按"征收处的样板税卡"摆在长桌上，读作教会自己做的模型。
func _build_diorama() -> void:
	var at := Vector3(27.6, 0.0, -6.3)
	# 长桌
	_box(at + Vector3(0.0, 0.44, 0.0), Vector3(2.9, 0.10, 2.2), _mat("wood"))
	for sx: float in [-1.32, 1.32]:
		for sz: float in [-0.95, 0.95]:
			_box(at + Vector3(sx, 0.22, sz), Vector3(0.12, 0.44, 0.12), _mat("wood"))
	var model := GLB_SCENE.place(_geometry, MODEL_GLB, at + Vector3(0.0, 0.49, 0.0), 24.0, MODEL_SCALE)
	if model == null:
		return
	model.name = "TitheModel"
	_tint_glb(model, Color(0.96, 0.95, 0.94), 0.84, true)
	# 模型四角的小木签：像刚标完价
	for i: int in 4:
		var t := float(i) * TAU / 4.0
		_box(at + Vector3(cos(t) * 1.30, 0.62, sin(t) * 1.02), Vector3(0.05, 0.24, 0.05), _mat("wood_light"))
	_lamp(at + Vector3(0.0, 2.10, 0.4), Color(1.0, 0.80, 0.52), 3.6, 4.6)
	print("[TitheRoad] 税卡组件群已落位 ×%.2f（微缩样板）" % MODEL_SCALE)


func _build_cages() -> void:
	var spots := [
		Vector3(7.4, 0.0, -5.6),
		Vector3(25.6, 0.0, -6.4),
		Vector3(35.2, 0.0, 6.9),
	]
	var proto := GLB_SCENE.load_node(CAGE_GLB)
	if proto == null:
		return
	_tint_glb(proto, Color(0.95, 0.93, 0.90), 0.80, true)
	for i: int in spots.size():
		var node: Node3D = proto if i == 0 else proto.duplicate()
		node.name = "BoneCage%d" % i
		node.scale = Vector3.ONE * CAGE_SCALE
		node.rotation_degrees = Vector3(0.0, 12.0 * float(i), 0.0)
		node.position = spots[i] + Vector3(0.0, 2.10, 0.0)
		_geometry.add_child(node)
		# 立两根柱子把模型的横梁接到地上，否则横梁是浮空的
		var basis := Basis(Vector3.UP, deg_to_rad(12.0 * float(i)))
		var half := 0.375 * CAGE_SCALE
		for sign: float in [-1.0, 1.0]:
			var offset := basis * Vector3(sign * half, 0.0, 0.0)
			_box(spots[i] + offset + Vector3(0.0, 2.10 + 3.34 * 0.5, 0.0),
				Vector3(0.16, 3.34, 0.16), _mat("wood"))
		_cages.append(node)
	# 第三只（近侧院墙边）不要柱子，靠墙挂
	print("[TitheRoad] 悬笼 ×%d 已落位" % spots.size())


# ------------------------------------------------------------------ 道具

func _build_props() -> void:
	# 板车：停在村口道近侧，车辕朝路
	var cart := Node3D.new()
	cart.name = "Cart"
	cart.position = Vector3(6.0, 0.0, 3.0)
	cart.rotation.y = deg_to_rad(-18.0)
	_geometry.add_child(cart)
	_box(Vector3(0.0, 0.62, 0.0), Vector3(2.6, 0.16, 1.25), _mat("wood"), cart)
	_box(Vector3(0.0, 0.90, -0.62), Vector3(2.6, 0.42, 0.08), _mat("wood_light"), cart)
	_box(Vector3(0.0, 0.90, 0.62), Vector3(2.6, 0.42, 0.08), _mat("wood_light"), cart)
	for sx: float in [-0.95, 0.95]:
		var wheel := _cylinder(Vector3(sx, 0.52, 0.70), 0.52, 0.10, _mat("wood"), cart)
		wheel.rotation.x = deg_to_rad(90.0)
	_box(Vector3(1.62, 0.72, 0.32), Vector3(0.9, 0.10, 0.10), _mat("wood"), cart)
	_box(Vector3(1.62, 0.72, -0.32), Vector3(0.9, 0.10, 0.10), _mat("wood"), cart)
	# 车上的麻袋
	_sphere(Vector3(5.9, 0.92, 3.0), Vector3(0.62, 0.46, 0.5), _mat("sack"))
	_sphere(Vector3(6.5, 0.90, 3.1), Vector3(0.5, 0.4, 0.44), _mat("sack"))

	# 粮袋堆（收储院近侧，只放 ≤1.2 m）
	for i: int in 4:
		var sx := 29.4 + float(i % 2) * 0.72
		var sz := 3.0 + float(i / 2) * 0.62
		_sphere(Vector3(sx, 0.26, sz), Vector3(0.66, 0.50, 0.5), _mat("sack"))

	# 担架与尸布
	var stretcher := Node3D.new()
	stretcher.position = Vector3(34.2, 0.0, -3.4)
	stretcher.rotation.y = deg_to_rad(24.0)
	_geometry.add_child(stretcher)
	for sz: float in [-0.34, 0.34]:
		_box(Vector3(0.0, 0.18, sz), Vector3(2.0, 0.07, 0.07), _mat("wood"), stretcher)
	_box(Vector3(0.0, 0.24, 0.0), Vector3(1.9, 0.04, 0.66), _mat("sack"), stretcher)

	# 界碑：里程与税则刻在同一块石头上
	_box(Vector3(5.4, 0.55, -4.5), Vector3(0.5, 1.10, 0.34), _mat("stone_crack"),
		null, Basis(Vector3.UP, deg_to_rad(-8.0)))
	_box(Vector3(5.4, 1.13, -4.5), Vector3(0.58, 0.08, 0.42), _mat("coping"))

	# 骨堆：卡口两侧堆前一天称过的"税基"
	var rng := RandomNumberGenerator.new()
	rng.seed = 8021
	for cluster: Vector3 in [Vector3(14.6, 0.0, 3.5), Vector3(12.6, 0.0, -3.3), Vector3(26.5, 0.0, -4.6)]:
		for i: int in 3:
			var at := cluster + Vector3(rng.randf_range(-0.45, 0.45), rng.randf_range(0.04, 0.16),
				rng.randf_range(-0.45, 0.45))
			var bone_basis := Basis.from_euler(Vector3(deg_to_rad(90.0), rng.randf_range(0.0, 3.1), 0.0))
			_cylinder(at, rng.randf_range(0.04, 0.062), rng.randf_range(0.26, 0.42),
				_mat("bone"), null, -1.0, bone_basis)

	# 干血：三片叠出来的不规则形，单片圆盘在这个曝光下就是一块黑饼
	for spot: Vector3 in [Vector3(13.4, 0.0, 0.9), Vector3(15.0, 0.0, -1.4), Vector3(21.5, 0.0, 1.8)]:
		for k: int in 3:
			var offset := Vector3(rng.randf_range(-0.32, 0.32), 0.0, rng.randf_range(-0.28, 0.28))
			_cylinder(spot + offset + Vector3(0.0, 0.032 + float(k) * 0.002, 0.0),
				0.30 + float(k) * 0.14, 0.010, _mat("blood"), null, -1.0,
				Basis(Vector3.UP, rng.randf_range(0.0, 3.1)), Vector3(1.25, 1.0, 0.8))


## 收储院的"收储"：粮囤、草垛、滚倒的空桶。
## 原来这一区只有三只笼子和两袋粮，24 m 见方的院子在正交下是一整块灰地。
func _build_granaries() -> void:
	for at: Vector3 in [Vector3(27.4, 0.0, 5.2), Vector3(29.6, 0.0, 6.1), Vector3(35.6, 0.0, -5.4)]:
		_granary(at, 1.05, 1.75)
	for at: Vector3 in [Vector3(33.4, 0.0, 4.6), Vector3(37.8, 0.0, 3.0)]:
		_stook(at)
	# 空桶滚倒在路肩：收储院该有散落的容器
	for at: Vector3 in [Vector3(31.8, 0.0, -4.2), Vector3(38.6, 0.0, -4.6)]:
		_cylinder(at + Vector3(0.0, 0.36, 0.0), 0.36, 0.74, _mat("wood"), null, -1.0,
			Basis(Vector3.BACK, deg_to_rad(90.0)))
		_collider(at + Vector3(0.0, 0.36, 0.0), Vector3(0.76, 0.74, 0.76))
	# 路中的税堆：三袋一垛 + 底下一块麻布。玩家左右 3 m 内一直空着，
	# 走位探针沿 z=0 直走，所以只能放在 ±3.4 以外。
	for spot: Vector3 in [Vector3(15.6, 0.0, 2.6), Vector3(24.8, 0.0, -2.9),
			Vector3(28.6, 0.0, 3.0), Vector3(43.4, 0.0, 2.8)]:
		_box(spot + Vector3(0.0, 0.03, 0.0), Vector3(1.55, 0.06, 1.15), _mat("cloth"))
		for i: int in 3:
			var off := Vector3(float(i - 1) * 0.44, 0.0, float(i % 2) * 0.34 - 0.17)
			_sphere(spot + off + Vector3(0.0, 0.27, 0.0), Vector3(0.46, 0.36, 0.40), _mat("sack"))
		_collider(spot + Vector3(0.0, 0.30, 0.0), Vector3(1.5, 0.6, 1.1))


func _granary(at: Vector3, r: float, h: float) -> void:
	_cylinder(at + Vector3(0.0, h * 0.5, 0.0), r, h, _mat("wall_old"))
	_cylinder(at + Vector3(0.0, h + 0.02, 0.0), r * 1.04, 0.12, _mat("wood"))
	# 草顶：上细下粗的锥筒。用 CylinderMesh 的 top_radius 做锥，避免多一种形状。
	_cylinder(at + Vector3(0.0, h + 0.60, 0.0), r * 1.06, 1.15, _mat("straw"), null, 0.08)
	_collider(at + Vector3(0.0, h * 0.5, 0.0), Vector3(r * 2.0, h, r * 2.0))


func _stook(at: Vector3) -> void:
	# 草垛：三捆绕轴摆开，正交俯视下是一团有纹理的浅色块
	for i: int in 3:
		var off := Basis(Vector3.UP, TAU * float(i) / 3.0) * Vector3(0.34, 0.0, 0.0)
		_cylinder(at + off + Vector3(0.0, 0.55, 0.0), 0.30, 1.10, _mat("straw"), null, -1.0,
			Basis(Vector3.RIGHT, deg_to_rad(8.0 * float(i - 1))))
	_collider(at + Vector3(0.0, 0.55, 0.0), Vector3(1.5, 1.1, 1.5))


# ------------------------------------------------------------------ 街面零碎

## 车辙水洼、散石、草束、墙上的火把与旗
func _build_street_dressing() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	for i: int in 16:
		var x := rng.randf_range(1.0, 47.0)
		var z := rng.randf_range(-3.4, 3.4)
		if false:
			pass
		else:
			_box(Vector3(x, 0.045, z),
				Vector3(rng.randf_range(0.10, 0.26), 0.05, rng.randf_range(0.10, 0.24)),
				_mat("stone_crack"), null, Basis(Vector3.UP, rng.randf_range(0.0, 3.1)))

	# 干草与碎石：正交俯视下路面全是同一块色，靠这些 10—30 cm 的碎件给尺度
	for i: int in 26:
		var gx := rng.randf_range(1.0, 47.0)
		var gz := rng.randf_range(-3.6, 3.6)
		if i % 3 == 0:
			_box(Vector3(gx, 0.038, gz), Vector3(rng.randf_range(0.22, 0.5), 0.02,
				rng.randf_range(0.05, 0.09)), _mat("straw"), null, Basis(Vector3.UP, rng.randf_range(0.0, 3.1)))
		elif i % 3 == 1:
			_box(Vector3(gx, 0.040, gz), Vector3(rng.randf_range(0.08, 0.20), 0.04,
				rng.randf_range(0.08, 0.18)), _mat("stone_crack"))
		else:
			_box(Vector3(gx, 0.042, gz), Vector3(rng.randf_range(0.03, 0.06), 0.06,
				rng.randf_range(0.03, 0.06)), _mat("bone"))

	# 墙脚：沿两侧撒碎石带。侧墙在画面上是一条深色带，"墙落地"这条线打碎了
	# 才读得出墙是立着的；它同时压住墙与地面之间那条生硬的接缝。
	for i: int in 44:
		var wx := rng.randf_range(0.5, 47.5)
		for side: float in [-1.0, 1.0]:
			var wz := side * rng.randf_range(6.05, 6.95)
			# 用压顶那档灰而不是 stone_crack：后者亮度 0.42，在主光下会变成
			# 一排白点，像往墙脚撒了糖霜。
			_box(Vector3(wx, 0.045, wz),
				Vector3(rng.randf_range(0.12, 0.36), rng.randf_range(0.05, 0.15),
					rng.randf_range(0.12, 0.32)), _mat("coping"),
				null, Basis(Vector3.UP, rng.randf_range(0.0, 3.14)))

	# 墙火把：远侧墙面，光源由 _lights 统一给
	for x: float in [4.0, 16.0, 28.0, 40.0]:
		_wall_torch(Vector3(x, 0.0, -6.70), 1.0)
	for x: float in [10.0, 34.0]:
		_wall_torch(Vector3(x, 0.0, 6.70), -1.0)

	# 教会挂旗：三处，垂直悬挂，正交俯视下是一条竖向色块，能当尺子
	for x: float in [9.0, 22.0, 31.0]:
		_box(Vector3(x, 2.10, -6.62), Vector3(0.62, 1.90, 0.05), _mat("cloth"),
			null, Basis(Vector3.BACK, deg_to_rad(rng.randf_range(-2.0, 2.0))))


func _wall_torch(at: Vector3, facing: float) -> void:
	_box(at + Vector3(0.0, 1.35, 0.0), Vector3(0.10, 1.5, 0.10), _mat("wood"))
	_box(at + Vector3(0.0, 2.12, facing * 0.10), Vector3(0.30, 0.10, 0.24), _mat("iron"))
	_box(at + Vector3(0.0, 2.34, facing * 0.10), Vector3(0.22, 0.34, 0.22), _flame_material())


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


func _flame_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.72, 0.38)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.58, 0.22)
	material.emission_energy_multiplier = 4.0
	return material


## 近墙外侧的木围挡：正交俯视下画面下缘是一条 2 m 高的深色墙，
## 加一层竖板围挡才有"路边工事"的层次，也能挡住墙外的空地。
func _build_hoarding() -> void:
	var z := 7.42
	var x := 1.0
	while x < 46.0:
		var wide: float = minf(3.4, 46.0 - x)
		_box(Vector3(x + wide * 0.5, 0.72, z), Vector3(wide - 0.06, 1.44, 0.14), _mat("wood_dry"))
		_box(Vector3(x + wide * 0.5, 1.50, z), Vector3(wide, 0.10, 0.20), _mat("wood_light"))
		_box(Vector3(x, 0.78, z), Vector3(0.18, 1.56, 0.22), _mat("wood"))
		_box(Vector3(x, 1.10, z), Vector3(0.22, 0.07, 0.26), _mat("iron"))
		x += wide


# ------------------------------------------------------------------ 远景

func _build_far_layer() -> void:
	# 墙外断墙：剪影用 far 材质，不参与光照
	var pieces := [
		[Vector3(-9.0, 0.0, -10.5), 6.0, 3.4, 1.0],
		[Vector3(-7.0, 0.0, 10.8), 5.0, 2.8, 1.0],
		[Vector3(-6.0, 0.0, -12.0), 7.0, 4.2, 1.2],
		[Vector3(6.0, 0.0, -14.5), 9.0, 3.0, 1.0],
		[Vector3(22.0, 0.0, -13.0), 8.0, 5.0, 1.4],
		[Vector3(38.0, 0.0, -12.5), 10.0, 3.6, 1.2],
		[Vector3(52.0, 0.0, -11.0), 6.0, 4.6, 1.2],
		[Vector3(2.0, 0.0, 13.0), 8.0, 3.4, 1.2],
		[Vector3(26.0, 0.0, 14.0), 9.0, 4.0, 1.2],
		[Vector3(44.0, 0.0, 12.5), 7.0, 3.2, 1.2],
	]
	for entry: Array in pieces:
		var at: Vector3 = entry[0]
		_box(at + Vector3(0.0, float(entry[2]) * 0.5, 0.0),
			Vector3(float(entry[1]), float(entry[2]), float(entry[3])), _mat("far"))
	# 远景骨拱残架：两根柱 + 一段斜梁，给 21:9 两端一点"建筑"而不是"色块"
	for at: Vector3 in [Vector3(-2.0, 0.0, -16.0), Vector3(30.0, 0.0, 16.0)]:
		for sign: float in [-1.0, 1.0]:
			_box(at + Vector3(sign * 2.2, 2.4, 0.0), Vector3(0.5, 4.8, 0.5), _mat("far"))
		_box(at + Vector3(0.0, 4.9, 0.0), Vector3(5.2, 0.4, 0.5), _mat("far"),
			null, Basis(Vector3.BACK, deg_to_rad(6.0)))
	# 背后的天幕：一块竖板，把"墙外"接到"天空"
	for bz: float in [-42.0, 42.0]:
		var back := MeshInstance3D.new()
		var plane := BoxMesh.new()
		plane.size = Vector3(150.0, 18.0, 0.2)
		back.mesh = plane
		back.material_override = _mat("far")
		back.position = Vector3(24.0, 6.0, bz)
		back.name = "Backdrop"
		_geometry.add_child(back)


# ------------------------------------------------------------------ 光

## 方向光与环境全部写在 tscn（`Sun` / `Fill` / `Rim` / `WorldEnvironment`），
## 脚本只管灯——与第 1 关 `_lights()` 同一分工，改光比只改一个文件。
func _lights() -> void:

	# 门洞原先在 y=2.55 挂了一盏 4.6 能量的灯，离骨拱只有 0.5—2 m，
	# 1/d² 衰减后局部强度到 8.8——整座拱被烤成金色。现在改成门柱脚下的火盆，
	# 骨拱交回天光照（这才是象牙白该有的读数）。
	_lamp(Vector3(11.2, 0.55, 2.55), Color(1.0, 0.45, 0.18), 1.8, 3.2)   # 门柱火盆
	_lamp(Vector3(16.0, 2.05, -5.0), Color(1.0, 0.62, 0.34), 2.4, 4.4)   # 税亭内
	_lamp(Vector3(5.0, 2.25, -6.5), Color(1.0, 0.55, 0.24), 2.0, 4.6)    # 村口火把
	_lamp(Vector3(10.0, 2.25, 6.5), Color(1.0, 0.55, 0.24), 1.8, 4.2)    # 近侧火把
	_lamp(Vector3(28.0, 2.20, -6.4), Color(1.0, 0.54, 0.22), 2.0, 4.8)   # 收储院远侧
	_lamp(Vector3(34.0, 2.25, 6.6), Color(1.0, 0.55, 0.24), 1.8, 4.4)    # 收储院近侧
	_lamp(Vector3(40.0, 2.20, -6.4), Color(1.0, 0.54, 0.22), 1.8, 4.4)
	_lamp(Vector3(45.2, 2.55, 0.0), Color(1.0, 0.62, 0.34), 1.5, 4.2)    # 出口门框


func _lamp(at: Vector3, color: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.6
	lamp.shadow_enabled = false
	lamp.position = at
	lamp.set_meta(&"base_energy", energy)
	_world.add_child(lamp)
	_lamps.append(lamp)


func _build_atmosphere() -> void:
	var ash := GPUParticles3D.new()
	ash.name = "Ash"
	ash.amount = 520
	ash.lifetime = 18.0
	ash.preprocess = 9.0
	ash.fixed_fps = 24
	ash.visibility_aabb = AABB(Vector3(-30.0, -6.0, -14.0), Vector3(60.0, 24.0, 28.0))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(28.0, 3.0, 9.0)
	process.direction = Vector3(0.0, -1.0, 0.0)
	process.spread = 24.0
	process.gravity = Vector3(0.14, -0.26, 0.05)
	process.initial_velocity_min = 0.08
	process.initial_velocity_max = 0.32
	process.scale_min = 0.5
	process.scale_max = 1.7
	process.color = Color(0.58, 0.55, 0.50, 0.50)
	ash.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	var flake := StandardMaterial3D.new()
	flake.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flake.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	flake.vertex_color_use_as_albedo = true
	flake.albedo_color = Color(0.62, 0.59, 0.54, 0.50)
	quad.material = flake
	ash.draw_pass_1 = quad
	ash.position = Vector3(24.0, 8.0, 0.0)
	_world.add_child(ash)
	_build_rain()


## 细雨：本关的签名。1400 条细长片，沿速度方向拉伸（`particle_flag_align_y`），
## 配合 `BILLBOARD_PARTICLES` 才会在正交视角下始终"正面朝相机、顺着落向拉长"；
## 只开 billboard 不开 align_y，得到的是满地乱飘的小方片。
## 发射盒只铺在相机看得见的高度（y 5.5—8.5），lifetime 设到刚好落地：
## 落到地面以下的粒子看不见，但照样占 GPU，不值得给。
func _build_rain() -> void:
	var rain := GPUParticles3D.new()
	rain.name = "Rain"
	rain.amount = 1600
	rain.lifetime = 0.62
	rain.preprocess = 0.5
	rain.fixed_fps = 60
	rain.visibility_aabb = AABB(Vector3(-34.0, -6.0, -18.0), Vector3(68.0, 22.0, 36.0))

	var drift := ParticleProcessMaterial.new()
	drift.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drift.emission_box_extents = Vector3(30.0, 1.5, 11.0)
	drift.direction = Vector3(0.12, -1.0, 0.06)
	drift.spread = 2.0
	drift.initial_velocity_min = 15.0
	drift.initial_velocity_max = 19.0
	drift.gravity = Vector3(0.8, -3.0, 0.4)
	drift.scale_min = 0.60
	drift.scale_max = 1.55
	drift.particle_flag_align_y = true
	drift.color = Color(0.74, 0.79, 0.90, 0.38)
	rain.process_material = drift

	var streak := QuadMesh.new()
	streak.size = Vector2(0.036, 0.58)
	var wet_air := StandardMaterial3D.new()
	wet_air.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wet_air.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet_air.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	wet_air.vertex_color_use_as_albedo = true
	wet_air.cull_mode = BaseMaterial3D.CULL_DISABLED
	wet_air.albedo_color = Color(0.74, 0.79, 0.90, 0.36)
	streak.material = wet_air
	rain.draw_pass_1 = streak
	rain.position = Vector3(24.0, 7.0, 0.0)
	_world.add_child(rain)


# ------------------------------------------------------------------ GLB 处理

## 新件的贴图是暖黄色，直接进场景会和白灰墙的冷调打架；这里统一降饱和 + 压高光。
func _tint_glb(root: Node3D, multiply: Color, roughness: float, cast_shadow: bool) -> void:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh.mesh == null:
			continue
		for i: int in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(i)
			if not (source is BaseMaterial3D):
				continue
			var material := (source as BaseMaterial3D).duplicate() as BaseMaterial3D
			material.albedo_color = Color(
				clampf(material.albedo_color.r * multiply.r, 0.0, 1.0),
				clampf(material.albedo_color.g * multiply.g, 0.0, 1.0),
				clampf(material.albedo_color.b * multiply.b, 0.0, 1.0),
				material.albedo_color.a)
			material.roughness = roughness
			material.metallic = minf(material.metallic, 0.25)
			mesh.set_surface_override_material(i, material)


# ------------------------------------------------------------------ 玩家 / 相机 / HUD

## 出生点写死在本地区域（World 转过 135°，坐标仍按本地读）。相机取景交给
## `tithe_camera.gd` + tscn 的 `ortho_override`，这里只把 rig 对齐到玩家一次。
func _place_player() -> void:
	var player := get_node_or_null("World/Player") as Node3D
	if player == null:
		player = get_node_or_null("Player") as Node3D
	if player != null:
		player.position = Vector3(7.0, 0.06, 0.0)
	var rig := get_node_or_null("CameraRig")
	if rig != null and rig.has_method(&"snap_to_target"):
		rig.call(&"snap_to_target")


func _tune_hud() -> void:
	add_to_group(&"dungeon")
	var hud := get_node_or_null("HUD")
	if hud == null:
		return
	var floor_anchor := hud.get_node_or_null("FloorAnchor") as CanvasItem
	if floor_anchor != null:
		floor_anchor.visible = true


func get_floor_number() -> int:
	return 2


func get_level_title() -> String:
	return "第 2 层 · 什一税道"


func get_objective_hint() -> String:
	return "过卡口 · 别让巡税队看清你流的血"


# ------------------------------------------------------------------ 出口与交互

## 出口与第 1/4 关同一套：`exit_gate.gd` 负责回关卡页，门闩横木拦住去路，
## 第二波清完才抬起来。原来那版是"走进去直接 change_scene"，
## 打完第二波什么都不发生——清场和开门之间没有因果关系，玩家读不出"打完了"。
func _build_exit_gate() -> void:
	var gate := Area3D.new()
	gate.name = "ExitGate"
	gate.collision_layer = 0
	gate.collision_mask = 2
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.6, 2.6, 2.4)
	shape.shape = box
	shape.position = Vector3(0.0, 1.3, 0.0)
	gate.add_child(shape)
	gate.position = Vector3(46.0, 0.0, 0.0)
	gate.set_script(preload("res://scripts/levels/exit_gate.gd"))
	gate.set("level_index", 2)
	gate.set("scene_title", "什一税道")
	_world.add_child(gate)
	_exit_gate = gate

	# 地台只留铜色印记。原先在圆心加了一块自发光圆盘，正交俯视下就是
	# 画面顶端正中的一个"橙色椭圆"，像一口井；出口的指引改由门洞里的一层
	# 光幕承担——从正面看到的是"门后透出来的光"，不是"地上画了个圈"。
	_cylinder(Vector3(46.0, 0.05, 0.0), 1.40, 0.05, _mat("coping"))
	_cylinder(Vector3(46.0, 0.085, 0.0), 1.05, 0.02, _mat("bronze_ring"))
	var halo := MeshInstance3D.new()
	halo.name = "ExitHalo"
	var plane := QuadMesh.new()
	plane.size = Vector2(2.4, 2.6)
	halo.mesh = plane
	var halo_mat := _glow(Color(0.92, 0.68, 0.42), 0.10)
	halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	halo_mat.albedo_color = Color(0.92, 0.68, 0.42, 0.22)
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo.material_override = halo_mat
	halo.position = Vector3(46.5, 1.45, 0.0)
	halo.rotation.y = deg_to_rad(-90.0)
	_world.add_child(halo)

	# 门闩：一根横木 + 一段碰撞，第二波清完自动抬起
	_exit_bar = Node3D.new()
	_exit_bar.name = "ExitBar"
	_exit_bar.position = Vector3(45.2, 1.30, 0.0)
	_world.add_child(_exit_bar)

	var beam := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.26, 0.30, 3.4)
	beam.mesh = mesh
	beam.material_override = _mat("wood")
	_exit_bar.add_child(beam)

	var cap := MeshInstance3D.new()
	var cap_mesh := BoxMesh.new()
	cap_mesh.size = Vector3(0.30, 0.06, 3.5)
	cap.mesh = cap_mesh
	cap.material_override = _mat("iron")
	cap.position = Vector3(0.0, 0.18, 0.0)
	_exit_bar.add_child(cap)

	_exit_barrier = StaticBody3D.new()
	_exit_barrier.name = "ExitBarrier"
	var barrier_shape := CollisionShape3D.new()
	var barrier_box := BoxShape3D.new()
	barrier_box.size = Vector3(0.5, 2.2, 3.6)
	barrier_shape.shape = barrier_box
	_exit_barrier.add_child(barrier_shape)
	_exit_barrier.position = Vector3(45.35, 1.10, 0.0)
	_world.add_child(_exit_barrier)


func _open_exit() -> void:
	if _exit_bar == null:
		print("[TitheRoad] 开门失败：门闩不存在")
		return
	print("[TitheRoad] 开门")
	var tween := create_tween()
	tween.tween_property(_exit_bar, "position:y", 3.6, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_drop_exit_bar)


func _drop_exit_bar() -> void:
	print("[TitheRoad] 门闩撤除")
	if _exit_bar != null:
		_exit_bar.queue_free()
		_exit_bar = null
	if _exit_barrier != null:
		_exit_barrier.queue_free()
		_exit_barrier = null


## 三处交互直连（第 4 关 `_lore_at` 的写法）。坐标与 `tithe_gate.json` 对齐，
## 文案写在这里——JSON 只回答"在哪"，不回答"说什么"。
func _lore() -> void:
	_lore_at("LoreLedger", Vector3(13.4, 0.0, -2.1), "翻看税册",
		"名字被写在册子上，后面跟一列数字。\n我的名字后面没有数字，只有一个空格。")
	_lore_at("LoreScale", Vector3(6.2, 0.0, -2.2), "站上秤",
		"秤盘空着也在往下沉。\n守秤的人不看刻度，只看我站上去时有没有影子。", 3.1)
	_lore_at("LoreCage", Vector3(29.5, 0.0, -2.5), "查看空笼",
		"笼底还有一块没干的印子，边上沾着几根头发。\n锁是新的，人是刚被拉走的。", 2.9)


func _lore_at(node_name: String, at: Vector3, title: String, body: String,
		label_height := 2.2) -> void:
	var area := Area3D.new()
	area.name = node_name
	area.position = at
	area.set_script(preload("res://scripts/levels/interactable.gd"))
	area.set("title", title)
	area.set("body", body)
	area.set("label_height", label_height)
	_world.add_child(area)


# ------------------------------------------------------------------ 遭遇

func _build_encounters() -> void:
	if OS.get_cmdline_user_args().has("nofight"):
		return
	_enemies_root = Node3D.new()
	_enemies_root.name = "Enemies"
	add_child(_enemies_root)
	var shots := Node3D.new()
	shots.name = "Projectiles"
	shots.add_to_group(&"projectile_root")
	add_child(shots)

	for entry: Variant in _spec.get("encounters", []):
		var enc: Dictionary = entry as Dictionary
		var trigger: Dictionary = enc.get("trigger", {})
		var at: Array = trigger.get("at", [0.0, 0.0, 0.0])
		var span: Array = trigger.get("span", [2.0, 0.0, 4.0])
		var area := Area3D.new()
		area.name = "Trigger_" + String(enc.get("id", ""))
		area.collision_layer = 0
		area.collision_mask = 2
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(maxf(float(span[0]), 0.5), 3.0, maxf(float(span[2]), 0.5))
		shape.shape = box
		area.add_child(shape)
		add_child(area)
		area.global_position = _world.transform * Vector3(float(at[0]), 1.0, float(at[2]))
		area.body_entered.connect(_on_encounter_trigger.bind(enc))


func _on_encounter_trigger(body: Node3D, enc: Dictionary) -> void:
	if body == null or not body.is_in_group(&"player"):
		return
	var id := String(enc.get("id", ""))
	if _triggered.has(id):
		return
	_triggered[id] = true
	_wave += 1
	var kinds: Array = enc.get("enemies", [])
	var spawns: Array = enc.get("spawns", [])
	var points: Array = []
	for i: int in kinds.size():
		var offset := Vector3.ZERO
		if i < spawns.size():
			var point: Array = spawns[i]
			offset = Vector3(float(point[0]), 0.08, float(point[1]))
		points.append(offset)
	_spawn_wave(points, kinds)
	print("[TitheRoad] 遭遇 %s：%d 名敌人" % [id, kinds.size()])


## 与第 4 关 `_spawn_wave` 同一形态：入参是本地坐标（World 转过 135°），
## `configure` 要世界坐标，所以在这里统一乘一次 `_world.transform`。
func _spawn_wave(points: Array, kinds: Array) -> void:
	if _enemies_root == null:
		_enemies_root = Node3D.new()
		_enemies_root.name = "Enemies"
		add_child(_enemies_root)
	for i: int in points.size():
		if i >= kinds.size():
			break
		var enemy := ENEMY_SCENE.instantiate() as Node3D
		if enemy == null:
			continue
		var local: Vector3 = points[i]
		enemy.call(&"configure", StringName(kinds[i]), 2, _world.transform * local)
		_enemies_root.add_child(enemy)
		_tone_enemy(enemy)
		if enemy.has_signal(&"died"):
			enemy.connect(&"died", _on_enemy_died)
		_alive += 1


func _on_enemy_died(_enemy: Node) -> void:
	_alive = maxi(_alive - 1, 0)
	if _alive == 0:
		print("[TitheRoad] 遭遇清除（第 %d 波）" % _wave)
		if _wave >= 2:
			_open_exit()


## 敌人外观色调：本关是阴天税道，不压会跳成一片亮色块。
func _tone_enemy(enemy: Node3D) -> void:
	var visual := enemy.get("_visual_node") as Node3D
	if visual == null:
		return
	for node: Node in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		for i: int in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(i)
			if not (source is BaseMaterial3D):
				continue
			var material := (source as BaseMaterial3D).duplicate() as BaseMaterial3D
			var c := material.albedo_color
			var gray := (c.r + c.g + c.b) / 3.0
			material.albedo_color = c.lerp(Color(gray, gray, gray, c.a), 0.42).darkened(0.22)
			material.emission_enabled = false
			mesh.set_surface_override_material(i, material)
