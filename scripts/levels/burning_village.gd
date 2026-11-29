extends Node3D
## 第 1 关：焚村（三视角教学关，节点 01「焚村／摇篮／调换之夜」）
##
## Z 轴单向推进，总长 74 m（+42 村口 → −32 村尾）：
##   A 村口雪道 (+42…+20, 19.2 m 宽)：烧断栅栏（中间 4.2 m 破口）、炉婆小屋、门楼、谷仓
##   B 焦街     (+20…−2, 15 m 宽)：连排焦宅（`village_houses.gd`）+ 石井 + 板车 + 塌棚
##   C 摇篮院   (−2…−20, 19.2 m 宽)：半塌屋架下的摇篮，全关唯一焦点
##   D 龙迹村尾 (−20…−32, 18 m 宽)：龙焰焦沟、龙骨肋、出口木门
##
## 结构对齐第 4 关（白洗礼拜堂），只换美术风格：
##   `@export graybox` → `_make_material/_piece/_flush_batches/_solid` → 分区构建
##   → `_lights()` → `_build_exit_gate()` → `_lore()` → `_flush_batches()`
##   重复构件拆独立 builder（对应第 4 关的 `chapel_arcades.gd`）。
##
## 五条硬规则（都是踩出来的）：
## 1. **远高近矮**：机位在 (+X,+Z)，远侧（−X）是 5—9 m 的连排屋，近侧（+X）
##    只做 1.1—2.3 m 的塌墙与雪堆。48° 俯角下近侧每高 1 m 吃掉约 0.9 m 街面。
## 2. **街宽 15 m**：32/24 m 在正交 13 下整片是空雪地，角色像站在广场中央。
## 3. **雪靠材质盖**：按世界法线自动积雪（`village_wall.gdshader`），
##    不叠白板——每个盒子顶上一片白，整屏都是漂浮的白平板。
## 4. 本关地面**全平**（y=0），不做台阶，教程关不引入抬阶碰撞。
## 5. 火光全用 OmniLight（正交下 SpotLight 不出光），energy 按 1/d² 给；
##    主光**必须和相机同一侧**（相机 yaw 22 → 主光 yaw 20），否则每面墙都在背光里。

const FLAME := preload("res://assets/materials/chapel_embers.gdshader")
const GROUND := preload("res://assets/materials/village_ground.gdshader")
const WALL := preload("res://assets/materials/village_wall.gdshader")
const FAR := preload("res://assets/materials/village_far.gdshader")
const TEX_PLASTER := preload("res://assets/materials/plaster_albedo.png")
const TEX_WOOD := preload("res://assets/materials/wood_dry_albedo.png")
const TEX_STONE := preload("res://assets/materials/stone_crack_albedo.png")
const Interactable := preload("res://scripts/levels/interactable.gd")
const ENEMY_SCENE := preload("res://scenes/enemies/enemy.tscn")
## 用 preload 而不是 class_name：本机编辑器导入队列不工作，全局类缓存不会更新。
const GlbScene := preload("res://scripts/art/glb_scene.gd")
const Houses := preload("res://scripts/levels/village_houses.gd")

const MODEL_DIR := "res://art/environments/焚村/"
const GLB_CRADLE := MODEL_DIR + "摇篮.glb"
const GLB_BARREL := MODEL_DIR + "木桶.glb"
const GLB_FENCE := MODEL_DIR + "木质栅栏段.glb"

# —— 分区 ——
const Z_BACK := 42.0      ## 出生点背后的收口
const Z_GATE := 20.0      ## 村口栅栏线
const Z_STREET := -2.0    ## 焦街与摇篮院的分界
const Z_YARD := -20.0     ## 摇篮院与村尾的分界
const Z_TAIL := -32.0     ## 可走尽头
const Z_FAR := -48.0      ## 不可走的远景地
const HALF_A := 9.6       ## 村口半宽
const HALF_B := 7.5       ## 焦街半宽（街宽 15 m）
const HALF_C := 9.6       ## 摇篮院半宽
const HALF_D := 9.0       ## 村尾半宽
const HALF_GROUND := 26.0 ## 铺地半宽：21:9 视宽 34.1 m，地面必须比可走区宽
const SPAWN := Vector3(0.0, 0.05, 24.0)
const CRADLE := Vector3(-3.4, 0.0, -12.4)

## 材质表：同一支 `village_wall.gdshader`，靠参数区分石 / 木 / 屋顶 / 骨。
const SURFACES := {
	"stone": {"tex": TEX_PLASTER, "scale": 0.30, "snow": 0.58, "amount": 0.78, "rough": 0.94, "grime": 0.50, "soot": 0.0, "streak": 0.0},
	"stone_dark": {"tex": TEX_STONE, "scale": 0.34, "snow": 0.62, "amount": 0.34, "rough": 0.96, "grime": 0.62, "soot": 0.20, "streak": 0.25},
	"char": {"tex": TEX_WOOD, "scale": 0.55, "snow": 0.62, "amount": 0.40, "rough": 0.97, "grime": 0.55, "soot": 0.55, "streak": 0.60},
	"char_wood": {"tex": TEX_WOOD, "scale": 0.42, "snow": 0.56, "amount": 0.55, "rough": 0.94, "grime": 0.50, "soot": 0.45, "streak": 0.55},
	"wood": {"tex": TEX_WOOD, "scale": 0.38, "snow": 0.58, "amount": 0.62, "rough": 0.90, "grime": 0.35, "soot": 0.10, "streak": 0.18},
	"roof": {"tex": TEX_WOOD, "scale": 0.30, "snow": 0.42, "amount": 0.85, "rough": 0.90, "grime": 0.25, "soot": 0.45, "streak": 0.15, "level": 0.26},
	"drift": {"tex": null, "scale": 0.4, "snow": 0.0, "rough": 0.86, "grime": 0.10, "soot": 0.0, "streak": 0.0},
	"bone": {"tex": null, "scale": 0.4, "snow": 0.62, "rough": 0.80, "grime": 0.45, "soot": 0.15, "streak": 0.30},
	"cloth": {"tex": null, "scale": 0.4, "snow": 0.68, "rough": 0.86, "grime": 0.30, "soot": 0.20, "streak": 0.10},
}

@export var graybox := false

var palette := {}
var shapes := {}
var batches := {}
var _fires: Array[Dictionary] = []
var _clock := 0.0
var _flame_mat: ShaderMaterial
var _player: Node3D
var _wave := 0
var _alive := 0
var _exit_gate: Area3D
var _exit_bar: Node3D
var _exit_barrier: StaticBody3D
var _exit_doors: Array[Node3D] = []
var _front_doors: Array[Node3D] = []
var _front_blocker: StaticBody3D
var _front_sealed := false


func get_floor_number() -> int:
	return 1


func get_level_title() -> String:
	return "第 1 层 · 焚村"


func get_objective_hint() -> String:
	return "沿焦街走到摇篮院 · 看一眼摇篮"


func _ready() -> void:
	add_to_group(&"dungeon")
	_player = get_tree().get_first_node_in_group(&"player")

	var sphere := SphereMesh.new()
	sphere.radial_segments = 16
	sphere.rings = 8
	shapes = {
		"box": BoxMesh.new(),
		"cyl": _cylinder_mesh(),
		"sphere": sphere,
		"rib": _rib_mesh(),
	}
	_materials()

	_ground()
	_gate_yard()
	_street()
	_props()
	_street_debris()
	_cradle_yard()
	_tail()
	if not graybox:
		_hero_props()
	_outside_ruins()
	_far_backdrop()
	_build_front_gate()
	_lights()
	_build_exit_gate()
	_lore()
	_limits()
	_flush_batches()


func _process(delta: float) -> void:
	# 火光呼吸：五处不同相位，幅度 ±12%，俯视下才像"在烧"而不是频闪。
	_clock += delta
	for f in _fires:
		var light: OmniLight3D = f["light"]
		if is_instance_valid(light):
			light.light_energy = float(f["energy"]) * (1.0 + 0.12 * sin(_clock * 2.3 + float(f["phase"])))
	if _player != null and is_instance_valid(_player):
		var z := _player.global_position.z
		if not _front_sealed and z < 18.2:
			_lock_front_gate()
		_update_waves(z)


# —— 网格与材质 ——

func _cylinder_mesh() -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 12
	mesh.rings = 1
	mesh.height = 1.0
	mesh.top_radius = 0.5
	mesh.bottom_radius = 0.5
	return mesh


## 龙骨肋：一圈环，绕 X 转 90° 后埋一半在地里，露出来就是一根巨肋。
func _rib_mesh() -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.86
	mesh.outer_radius = 1.0
	mesh.rings = 36
	mesh.ring_segments = 10
	return mesh


## 与第 4 关同名同签名：石 / 木 / 屋顶 / 远景 / 自发光全部从这里出。
func _make_material(key: String, color: String, metal := 0.0, glow := 0.0) -> void:
	if glow > 0.0:
		palette[key] = _emissive(color, glow)
		return
	if key == "ground":
		palette[key] = _ground_material()
		return
	if key == "far":
		palette[key] = _far_material()
		return
	if key == "iron":
		var iron := StandardMaterial3D.new()
		iron.albedo_color = Color(color)
		iron.metallic = 0.7
		iron.roughness = 0.55
		palette[key] = iron
		return
	var cfg: Dictionary = SURFACES.get(key, {})
	var mat := ShaderMaterial.new()
	mat.shader = WALL
	mat.set_shader_parameter("tint", Color(color))
	mat.set_shader_parameter("graybox", 1.0 if graybox else 0.0)
	mat.set_shader_parameter("base_roughness", float(cfg.get("rough", 0.92)))
	mat.set_shader_parameter("snow_start", float(cfg.get("snow", 0.55)))
	mat.set_shader_parameter("snow_amount", float(cfg.get("amount", 1.0)))
	mat.set_shader_parameter("soot", float(cfg.get("soot", 0.0)))
	mat.set_shader_parameter("streak", float(cfg.get("streak", 0.0)))
	mat.set_shader_parameter("grime", float(cfg.get("grime", 0.5)))
	mat.set_shader_parameter("snow_level", float(cfg.get("level", 1.0)))
	var tex: Texture2D = cfg.get("tex", null)
	if tex != null:
		mat.set_shader_parameter("albedo_tex", tex)
		mat.set_shader_parameter("tex_mix", 1.0)
		mat.set_shader_parameter("tex_scale", float(cfg.get("scale", 0.4)))
	palette[key] = mat


func _materials() -> void:
	# 地面独走一支：雪 / 村道 / 焦土 / 炭粒 / 余烬全刷在里面，一次 draw call。
	_make_material("ground", "#ffffff")
	_make_material("far", "#ffffff")
	# 石头：白灰 + 冷灰两种；焦木：墙、梁、板三档炭化程度。
	# 全部按"线性反照率"给，不是取色器里的视觉效果——灯光 1.0 + 环境 0.4 下，
	# 0.55 的灰会被推到 0.75 以上，所以墙要压到 0.30 附近才读得成灰石。
	_make_material("stone", "#3f3d44")
	_make_material("stone_dark", "#2a2930")
	_make_material("char", "#1f1c20")
	_make_material("char_wood", "#3a2b21")
	_make_material("wood", "#3e3125")
	_make_material("roof", "#1b1815")
	_make_material("drift", "#57616f")
	_make_material("cloth", "#a89a86")
	_make_material("bone", "#6f6859")
	_make_material("iron", "#1d2126")
	_make_material("ember", "#ff5a1e", 0.0, 2.0)
	_make_material("window", "#ffb15a", 0.0, 1.5)

	# 火舌：与第 4 关同一支着色器（`chapel_embers`），只是几何尺寸减半
	_flame_mat = ShaderMaterial.new()
	_flame_mat.shader = FLAME


func _ground_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GROUND
	mat.set_shader_parameter("lane_half", 4.2)
	mat.set_shader_parameter("clear_center", Vector2(CRADLE.x, CRADLE.z))
	mat.set_shader_parameter("clear_radius", 2.5)
	mat.set_shader_parameter("graybox", 1.0 if graybox else 0.0)
	return mat


func _far_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FAR
	mat.set_shader_parameter("graybox", 1.0 if graybox else 0.0)
	return mat


func _emissive(color: String, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.emission_enabled = true
	mat.emission = Color(color)
	mat.emission_energy_multiplier = energy
	mat.roughness = 1.0
	return mat


# —— 地面 ——

## 路面碎屑：第 2 关的结论——"地面空"不是着色器不够细，是地面上没有"事件"。
## 只放 28 件，且以焦木碎屑为主：上一轮刚把街心碎石从 6 减到 3（近侧做减法），
## 这里再撒 64 块石头会把那个决定推翻。碎屑的作用是给尺度，不是给料。
func _street_debris() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 911
	for i: int in 28:
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * rng.randf_range(3.2, 5.6)
		var z := rng.randf_range(-28.0, 40.0)
		var yaw := rng.randf_range(0.0, 360.0)
		var kind := rng.randi_range(0, 9)
		if kind < 2:
			_piece("box", "stone_dark", Vector3(x, 0.06, z),
				Vector3(rng.randf_range(0.10, 0.28), rng.randf_range(0.05, 0.12),
					rng.randf_range(0.10, 0.24)),
				Vector3(0.0, yaw, rng.randf_range(-6.0, 6.0)))
		elif kind < 6:
			_piece("box", "char_wood", Vector3(x, 0.05, z),
				Vector3(rng.randf_range(0.24, 0.62), 0.035, rng.randf_range(0.04, 0.07)),
				Vector3(0.0, yaw, 0.0))
		elif kind < 9:
			_piece("box", "drift", Vector3(x, 0.09, z),
				Vector3(rng.randf_range(0.34, 0.78), rng.randf_range(0.10, 0.17),
					rng.randf_range(0.28, 0.60)), Vector3(0.0, yaw, 0.0))
		else:
			_piece("box", "stone", Vector3(x, 0.055, z),
				Vector3(rng.randf_range(0.08, 0.16), 0.05, rng.randf_range(0.08, 0.15)),
				Vector3(0.0, yaw, 0.0))


func _ground() -> void:
	# 一整块铺地：可走区只有中间一条，两侧留给 21:9 与远景残屋。
	# 雪 / 焦土 / 村道 / 余烬裂缝全部由 `village_ground.gdshader` 按世界坐标画，
	# 这里只留一张平面——薄片 overlay 的直边在正交下太明显。
	var plane := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(HALF_GROUND * 2.0, absf(Z_BACK - Z_FAR))
	plane.mesh = mesh
	plane.material_override = palette["ground"]
	plane.position = Vector3(0.0, 0.0, (Z_BACK + Z_FAR) * 0.5)
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plane)
	_solid(Vector3(0.0, -0.25, (Z_BACK + Z_FAR) * 0.5),
		Vector3(HALF_GROUND * 2.0, 0.5, absf(Z_BACK - Z_FAR)))


# —— A 村口雪道 ——

func _gate_yard() -> void:
	# 远侧（−X）：石墙分两段，中间让出炉婆小屋——小屋的外墙就是院墙
	_wall(-1.0, HALF_A + 0.5, Z_GATE, 23.8, 4.6, "stone_dark")
	_wall(-1.0, HALF_A + 0.5, 29.2, Z_BACK, 4.6, "stone_dark")

	# 炉婆小屋：只留一扇亮窗当"村里还有人"的信号
	var hut := Vector3(-12.2, 0.0, 26.5)
	_block("char_wood", hut + Vector3(0.0, 1.8, 0.0), Vector3(4.8, 3.6, 5.0))
	_gable(hut, 4.8, 3.6, 5.0, 1.35)
	_chimney(hut + Vector3(-1.5, 4.1, 1.6), 1.7)
	# 亮窗 + 门 + 门前的柴垛（都朝街的 +X 面）
	_window_lit(hut + Vector3(2.42, 2.0, 0.8), 0.86, 0.84)
	_box("char", hut + Vector3(2.42, 1.0, -1.35), Vector3(0.06, 2.0, 1.0))
	_woodpile(hut + Vector3(3.05, 0.0, 1.9), 2.0)

	# 近侧（+X）：谷仓把村口右半边撑起来，其余是低石墙
	_wall(1.0, HALF_A + 0.5, Z_GATE, 31.0, 1.7, "stone")
	var barn := Vector3(12.4, 0.0, 36.0)
	_block("char_wood", barn + Vector3(0.0, 1.8, 0.0), Vector3(5.4, 3.6, 6.4))
	_gable(barn, 5.4, 3.6, 6.4, 1.45)
	# 谷仓大门：一块深色门洞 + 门楣 + 斜靠的门板
	_box("char", barn + Vector3(-2.72, 1.4, 0.4), Vector3(0.06, 2.8, 2.2))
	_box("wood", barn + Vector3(-2.76, 2.92, 0.4), Vector3(0.14, 0.2, 2.6))
	_box("wood", barn + Vector3(-2.30, 1.05, -1.1), Vector3(0.10, 2.1, 1.05), Vector3(0.0, 0.0, 9.0))
	_chimney(barn + Vector3(1.3, 4.2, -1.4), 1.5)

	# 门楼石塔：立在栅栏破口旁边，给第一帧一个纵向的锚点。
	# 用方墩不用圆柱——圆柱在俯视下读成一座水塔。
	_block("stone_dark", Vector3(7.4, 2.8, 24.8), Vector3(2.4, 5.6, 2.4))
	_box("stone", Vector3(7.4, 5.72, 24.8), Vector3(2.9, 0.24, 2.9))
	# 木顶
	for side: float in [-1.0, 1.0]:
		_box("roof", Vector3(7.4 + side * 0.75, 6.25, 24.8), Vector3(1.95, 0.18, 3.1),
			Vector3(0.0, 0.0, -side * 26.0))
	# 钟：铁钟 + 木横梁
	_box("wood", Vector3(6.35, 4.75, 24.8), Vector3(1.1, 0.22, 0.22))
	_piece("cyl", "iron", Vector3(5.9, 4.25, 24.8), Vector3(0.62, 0.72, 0.62))
	_piece("cyl", "iron", Vector3(5.9, 4.66, 24.8), Vector3(0.24, 0.14, 0.24))

	# 背后的收口
	_block("stone_dark", Vector3(0.0, 2.0, Z_BACK + 0.3), Vector3(HALF_GROUND * 2.0, 4.0, 0.6))

	# 烧断的栅栏：z=22，中间 4.2 m 是破口。两根横杆 + 三根桩，
	# 实心板读起来是墙不是栅栏（第二版的教训）。
	var fence_z := Z_GATE + 2.0
	var xs: Array[float] = [-8.6, -6.3, -4.0, 2.3, 4.6, 6.9]
	for i in xs.size():
		var x := xs[i]
		if i == 1 or i == 4:
			# 烧歪的一段：横杆斜着插进雪里
			for y: float in [0.52, 1.02]:
				_box("char_wood", Vector3(x, y, fence_z), Vector3(2.3, 0.13, 0.1),
					Vector3(0.0, 0.0, 12.0 if i == 1 else -12.0))
			for px: float in [-1.05, 0.0, 1.05]:
				_box("char_wood", Vector3(x + px, 0.58, fence_z), Vector3(0.12, 1.16, 0.12),
					Vector3(0.0, 0.0, 12.0 if i == 1 else -12.0))
			continue
		if i == 2:
			# 烧断的一段：整段倒在雪里
			_box("char_wood", Vector3(x, 0.14, fence_z + 0.7), Vector3(2.3, 0.12, 0.1),
				Vector3(82.0, 8.0, 0.0))
			continue
		# 完好的段用 `木质栅栏段.glb` ×2.3（0.19 × 0.56 × 1.0 → 0.43 × 1.29 × 2.3），
		# 模型长边是 Z，转 90° 才沿街铺
		_glb(GLB_FENCE, Vector3(x, 0.0, fence_z), 90.0, 2.3, "Fence%d" % i)
	for x: float in [-9.8, -0.2, 7.6]:
		_box("char_wood", Vector3(x, 0.9, fence_z), Vector3(0.28, 1.9, 0.28),
			Vector3(0.0, 0.0, -8.0 if x > 0.0 else 8.0))
	# 破口两侧不放雪堆：4 m 长、0.9 m 深的压扁球在这个机位下是一条白色刀片，
	# 比不放更难看。雪量交给地面 shader，栅栏脚下只留压顶石。
	# 进村第一眼的两件陈设：一辆扣在雪里的板车、两只烧黑的木箱
	_overturned_cart(Vector3(4.9, 0.0, 27.4))
	_box("char_wood", Vector3(-5.6, 0.34, 23.4), Vector3(1.1, 0.68, 0.8), Vector3(0.0, 22.0, 0.0))
	_box("char_wood", Vector3(-4.9, 0.28, 24.6), Vector3(0.9, 0.56, 0.7), Vector3(0.0, -14.0, 0.0))
	# 破口两根门柱：进村的门槛要有"柱"，不然 4 m 缺口读不出来
	for side: float in [-1.0, 1.0]:
		_box("char_wood", Vector3(side * 2.35, 1.25, 21.6), Vector3(0.30, 2.5, 0.30))
		_drift(Vector3(side * 2.35, 2.5, 21.6), Vector3(0.46, 0.14, 0.46))


# —— B 焦街 ——

func _street() -> void:
	# 远侧（−X）：连排焦宅交给独立 builder（三层立面 + 屋顶天际线）。
	var houses := Houses.new()
	houses.name = "StreetHouses"
	add_child(houses)
	houses.build(palette)
	# 屋后不再单独垫一层"第二排屋顶"：连排屋改成山墙朝街、进深 5.6 m 之后，
	# 它们的山墙三角 + 烟囱本身就把天际线撑起来了；再在 x≈−11 加一排体量
	# 只会埋进房子内部，而且那些坡面同样正对镜头、又是一片白。

	# 近侧（+X）：不是七个孤立方块，而是一道连续的塌墙——
	# 光一道 0.6 m 厚的矮墙挡不住画面右三分之一，墙外还要有体积，
	# 但又不能高过 3 m：48° 俯角下每高 1 m 就吃掉 0.9 m 街面。
	# 连续墙，不是一排方块：四段首尾相接（错缝 3 cm，不共面），高度逐段变化。
	# 第一版每段之间留 0.32 的缝、每段顶上都压一条雪脊，远看就是一条白色传送带。
	var heights: Array[float] = [1.25, 1.65, 1.30, 2.15, 1.45]
	var z_top := Z_GATE - 0.4
	var span := (z_top - (Z_STREET + 0.4)) / float(heights.size())
	for k in heights.size():
		var h: float = heights[k]
		var zc := z_top - span * (float(k) + 0.5)
		_box("stone_dark", Vector3(HALF_B + 0.53 + float(k) * 0.012, h * 0.5, zc),
			Vector3(0.95, h, span + 0.06), Vector3(0.0, float(k) * 2.0, 0.0))
		_solid(Vector3(HALF_B + 0.53, h * 0.5, zc), Vector3(0.95, h, span + 0.06))
		# 墙顶不再压雪脊：1.15 m 宽的压扁球在斜视下就是一块白色圆牌，
		# 五段排下来像一串白盘子。雪只留在地面上。
	# 塌棚（贴墙，不占街面）
	_shed(Vector3(10.2, 0.0, 5.0))
	# 近侧只保留"一道墙 + 一间棚 + 一件斜靠的门板"。
	# 半塌屋整栋删掉：它的两片屋面在 48° 下就是两块 3 m 见方的白板，
	# 越加越读不出是什么（docs/28 待办第 3 条：这一侧要做减法）。
	_box("wood", Vector3(8.35, 0.9, 3.4), Vector3(0.12, 1.9, 1.0), Vector3(0.0, 0.0, 17.0))

	# 石井：井圈 + 暗水面 + 两根绞架柱 + 雪帽
	_piece("cyl", "stone", Vector3(2.8, 0.45, 15.0), Vector3(2.6, 0.9, 2.6))
	_piece("cyl", "char", Vector3(2.8, 0.91, 15.0), Vector3(1.9, 0.06, 1.9))
	_drift(Vector3(2.8, 0.9, 14.2), Vector3(1.9, 0.2, 0.9))
	for side: float in [-1.0, 1.0]:
		_box("char_wood", Vector3(2.8 + side * 1.02, 1.5, 15.0), Vector3(0.24, 2.2, 0.24))
	_box("char_wood", Vector3(2.8, 2.52, 15.0), Vector3(2.4, 0.22, 0.22))
	# 井绳 + 吊桶
	_box("wood", Vector3(2.8, 1.55, 15.0), Vector3(0.06, 1.9, 0.06))
	_piece("cyl", "wood", Vector3(2.8, 0.62, 15.0), Vector3(0.46, 0.5, 0.46))

	# 木桶：GLB ×1（0.66 × 1.0 × 0.65，底面 y=0）。一只立着，一只倒在雪里。
	_glb(GLB_BARREL, Vector3(5.6, 0.0, 18.2), 24.0, 1.0, "BarrelStanding")
	_piece("cyl", "wood", Vector3(4.4, 0.34, 19.2), Vector3(0.66, 0.68, 0.66),
		Vector3(90.0, 22.0, 0.0))

	# 街心碎石：确定性摆放（不用 randf，渲染才可复跑）
	var rubble: Array[Vector3] = [
		Vector3(-6.2, 0.30, 16.4), Vector3(6.0, 0.26, 14.2),
		Vector3(-6.4, 0.24, 1.2),
	]
	for p: Vector3 in rubble:
		var s := 0.8 + fmod(absf(p.x * 0.37 + p.z * 0.11), 1.0)
		_box("stone_dark", p, Vector3(s * 1.5, s * 0.9, s * 1.2), Vector3(0.0, p.x * 7.0, 0.0))


# —— 街面陈设（决定"有人住过"的密度） ——

func _props() -> void:
	# 翻倒的板车：车身 + 两只轮子 + 断辕
	_box("char_wood", Vector3(3.6, 0.62, 8.6), Vector3(2.4, 0.24, 1.4), Vector3(0.0, 26.0, 0.0))
	_box("char_wood", Vector3(3.6, 0.42, 8.6), Vector3(2.0, 0.4, 0.16), Vector3(0.0, 26.0, 0.0))
	_piece("rib", "char_wood", Vector3(2.6, 0.5, 9.6), Vector3(0.55, 0.55, 0.55))
	_piece("rib", "char_wood", Vector3(4.6, 0.5, 7.6), Vector3(0.55, 0.55, 0.55))
	_box("char_wood", Vector3(5.4, 0.16, 9.9), Vector3(0.14, 0.14, 2.2), Vector3(0.0, 42.0, 0.0))

	# 村口木牌
	_box("char_wood", Vector3(-2.6, 1.0, 21.3), Vector3(0.26, 2.0, 0.26))
	_box("char_wood", Vector3(-2.6, 1.75, 21.3), Vector3(1.5, 0.55, 0.1), Vector3(0.0, 0.0, 6.0))

	# 吊锅架：三脚 + 横梁 + 铁锅，给街心一个 1.8 m 的竖向小件
	var tripod := Vector3(-5.2, 0.0, 11.6)
	for k in 3:
		var a := TAU * float(k) / 3.0
		_box("char_wood", tripod + Vector3(cos(a) * 0.62, 0.9, sin(a) * 0.62),
			Vector3(0.13, 1.9, 0.13), Vector3(0.0, 0.0, 10.0))
	_box("char_wood", tripod + Vector3(0.0, 1.78, 0.0), Vector3(1.5, 0.14, 0.14),
		Vector3(0.0, 34.0, 0.0))
	_piece("cyl", "iron", tripod + Vector3(0.0, 1.28, 0.0), Vector3(0.62, 0.42, 0.62))

	# 烧焦的招牌：一根挑梁 + 一块吊牌（暗红漆面只剩一角）
	_box("char_wood", Vector3(-7.15, 2.6, 18.4), Vector3(0.16, 2.6, 0.16))
	_box("char_wood", Vector3(-6.6, 3.5, 18.4), Vector3(1.2, 0.14, 0.14), Vector3(0.0, 0.0, 8.0))
	_box("wood", Vector3(-6.1, 3.02, 18.4), Vector3(0.9, 0.62, 0.06), Vector3(0.0, 0.0, -12.0))

	# 倒下的门板与半埋的车轮
	_box("wood", Vector3(4.8, 0.09, 2.2), Vector3(1.1, 0.12, 2.1), Vector3(0.0, 18.0, 0.0))
	_piece("rib", "char_wood", Vector3(-3.4, 0.24, 17.6), Vector3(0.8, 0.8, 0.45),
		Vector3(84.0, 0.0, 0.0))

	# 街沿的柴垛（沿街码放）
	_woodpile(Vector3(-6.3, 0.0, 3.2), 1.8)


## 扣在雪里的板车：两个轮子朝上，车厢斜插进雪。
func _overturned_cart(at: Vector3) -> void:
	_box("char_wood", at + Vector3(0.0, 0.30, 0.0), Vector3(2.3, 0.22, 1.3), Vector3(0.0, 16.0, 12.0))
	for side: float in [-1.0, 1.0]:
		_piece("rib", "char_wood", at + Vector3(side * 1.05, 0.34, 0.55),
			Vector3(0.66, 0.66, 0.24), Vector3(58.0, float(side) * 8.0, 26.0))
	_box("char_wood", at + Vector3(0.2, 0.18, 1.0), Vector3(0.12, 0.12, 1.5), Vector3(0.0, 30.0, 4.0))
	_drift(at + Vector3(-0.6, 0.0, -0.7), Vector3(1.8, 0.26, 1.0))


## 双坡屋顶。ridge 高度由调用方给，两片斜板角度按半宽算，长度略超出檐口。
## 每片斜板再沿 Z 拆成三块、留 12 cm 缝：整片 6 m 长的雪板在俯视下就是一块白纸，
## 拆开之后缝隙是暗线，屋面才有"一片片瓦/板"的读法。
func _gable(at: Vector3, w: float, h: float, d: float, rise: float) -> void:
	var ang := rad_to_deg(atan(rise / (w * 0.5)))
	var length := sqrt(pow(w * 0.5 + 0.35, 2.0) + rise * rise)
	var planks := 3
	for side: float in [-1.0, 1.0]:
		for k in planks:
			var span := (d + 0.5) / float(planks)
			var z := -d * 0.5 + span * (float(k) + 0.5)
			_box("roof", at + Vector3(side * w * 0.25, h + rise * 0.5, z),
				Vector3(length, 0.20, span - 0.14), Vector3(0.0, 0.0, -side * ang))
	_box("wood", at + Vector3(0.0, h + rise + 0.06, 0.0), Vector3(0.26, 0.14, d + 0.5))


func _chimney(at: Vector3, h: float) -> void:
	_box("stone_dark", at + Vector3(0.0, h * 0.5, 0.0), Vector3(0.66, h, 0.66))
	_box("stone", at + Vector3(0.0, h + 0.08, 0.0), Vector3(0.84, 0.16, 0.84))


func _window_lit(at: Vector3, h: float, w: float) -> void:
	# 窗洞框 + 亮窗片。窗洞片贴在墙外 3 cm、亮片再凸 4 cm、窗框再凸 4 cm，
	# 三层完全错开——同层贴合会在正交斜视下压成一条闪动的亮边。
	_box("char", at + Vector3(0.03, 0.0, 0.0), Vector3(0.05, h, w))
	_box("window", at + Vector3(0.07, 0.0, 0.0), Vector3(0.02, h - 0.16, w - 0.16))
	for side: float in [-1.0, 1.0]:
		_box("wood", at + Vector3(0.11, side * (h * 0.5 + 0.07), 0.0), Vector3(0.10, 0.14, w + 0.24))
		_box("wood", at + Vector3(0.11, 0.0, side * (w * 0.5 + 0.07)), Vector3(0.10, h + 0.12, 0.14))
	_box("wood", at + Vector3(0.12, 0.0, 0.0), Vector3(0.06, 0.07, w))


## 柴垛：垫木 + 三层码放，木料沿街（Z）而不是横跨街道。
## 第一版是五根横木悬空叠着、每根顶上都吃雪，俯视下读成一架梯子。
func _woodpile(at: Vector3, length: float) -> void:
	_box("char_wood", at + Vector3(0.0, 0.07, 0.0), Vector3(0.9, 0.14, length + 0.3))
	var rows := [3, 2, 1]
	for row in rows.size():
		var count: int = rows[row]
		for k in count:
			var x := -0.28 + float(k) * 0.28
			_piece("cyl", "char_wood", at + Vector3(x, 0.34 + float(row) * 0.3, 0.0),
				Vector3(0.28, length, 0.28), Vector3(90.0, 0.0, 0.0))


## 近侧的塌棚：两根立柱 + 一片斜靠在墙脚上的屋面。
## 第一版是 4.4×4.6 的整片屋顶，顶面吃雪后就是一块横在街边的大白板；
## 现在进深收到 1.9 m、倾角 30°，只占墙脚一条，把街道让出来。
func _shed(at: Vector3) -> void:
	_box("char_wood", at + Vector3(-0.9, 1.15, -1.9), Vector3(0.26, 2.3, 0.26))
	_box("char_wood", at + Vector3(-0.9, 0.55, 1.7), Vector3(0.26, 1.1, 0.26))
	_box("char", at + Vector3(-0.55, 1.95, -0.1), Vector3(1.9, 0.18, 4.2), Vector3(0.0, 0.0, 30.0))
	_box("char_wood", at + Vector3(-0.3, 0.09, 2.5), Vector3(2.0, 0.14, 0.8), Vector3(0.0, 18.0, 0.0))


# —— C 摇篮院 ——

func _cradle_yard() -> void:
	# 远侧（−X）7.2 m 焦石墙：龙焰灼痕就刷在这面墙上
	_wall(-1.0, HALF_C + 0.5, Z_YARD, Z_STREET, 7.2, "char")
	# 扶壁：每 4 m 一道，正交下才能读出这面墙有多高
	for k in 4:
		_box("char", Vector3(-HALF_C - 0.05, 3.0, Z_STREET - 2.0 - float(k) * 4.4),
			Vector3(0.9, 6.0, 0.7))
	# 龙焰灼痕：三段不等宽的近黑板，压出"从上面烧下来"的形状
	_box("char", Vector3(-10.02, 4.6, -11.6), Vector3(0.06, 4.4, 5.4))
	_box("char", Vector3(-10.02, 2.6, -11.6), Vector3(0.07, 3.0, 2.4))
	_box("char", Vector3(-10.02, 5.4, -8.6), Vector3(0.06, 2.6, 1.6))

	# 近侧（+X）：一栋烧塌的宅子占住院子的右半边
	_wall(1.0, HALF_C + 0.5, -10.0, Z_STREET, 1.8, "char_wood")
	var ruin := Vector3(13.0, 0.0, -15.4)
	_block("char_wood", ruin + Vector3(0.0, 2.0, 0.0), Vector3(5.2, 4.0, 7.6))
	_gable(ruin, 5.2, 4.0, 7.6, 1.2)
	# 街口收窄：两栋房子的墙角把街挤进院子
	_block("char_wood", Vector3(11.0, 1.8, -3.6), Vector3(3.4, 3.6, 3.4))
	_block("char_wood", Vector3(-11.0, 2.3, -3.6), Vector3(3.4, 4.6, 3.4))

	# 摇篮：院子正中偏左，全关唯一焦点。GLB ×1.85（0.65×0.64×1.02 → 1.20×1.18×1.89）。
	# 用 1.4 倍时在正交 13 下只有 43×67 px，读不出是个摇篮；焦点件要按第 4 关
	# 祭坛的口径放大（那里也是 ×1.5 起）。
	_glb(GLB_CRADLE, CRADLE, 18.0, 1.85, "Cradle")

	# 半塌屋架：四柱三梁 + 一片还挂着、一片已经塌到地上
	for p: Vector3 in [
		Vector3(-6.3, 0.0, -9.4), Vector3(-0.7, 0.0, -9.4),
		Vector3(-6.3, 0.0, -15.4), Vector3(-0.7, 0.0, -15.4),
	]:
		_box("char_wood", p + Vector3(0.0, 1.4, 0.0), Vector3(0.28, 2.8, 0.28))
	_box("char_wood", Vector3(-6.3, 2.82, -12.4), Vector3(0.28, 0.28, 6.4))
	_box("char_wood", Vector3(-0.7, 2.82, -12.4), Vector3(0.28, 0.28, 6.4))
	_box("char_wood", Vector3(-3.5, 2.96, -15.4), Vector3(5.9, 0.28, 0.28))
	# 还挂着的半片屋面：拆成四条板、每条角度差 2°，板缝是暗线。
	# 一整块 2.8×6.2 的斜面在这个机位下读成一张桌子，只有拆板 + 露椽才像塌屋架。
	for k in 4:
		var z := -15.2 + float(k) * 1.5
		_box("roof", Vector3(-5.6, 2.42 + float(k % 2) * 0.03, z),
			Vector3(2.8, 0.14, 1.36), Vector3(0.0, 0.0, 22.0 - float(k) * 2.0))
	for k in 5:
		var z := -15.0 + float(k) * 1.25
		_box("char", Vector3(-5.6, 2.24, z), Vector3(3.0, 0.10, 0.12), Vector3(0.0, 0.0, 22.0))
	# 塌到地上的另一片
	_box("roof", Vector3(2.6, 0.36, -17.2), Vector3(2.2, 0.16, 3.6), Vector3(0.0, 16.0, 12.0))
	# 屋架上还挂着的椽子
	for k in 4:
		_box("char", Vector3(-5.2 + float(k) * 0.55, 2.30, -10.2),
			Vector3(0.12, 0.12, 3.4), Vector3(0.0, 0.0, 22.0))

	# 院子零碎：断梁成十字、破车轮、碎石
	_box("char_wood", Vector3(3.4, 0.2, -16.4), Vector3(0.26, 0.26, 4.2), Vector3(0.0, 34.0, 0.0))
	_box("char_wood", Vector3(4.4, 0.34, -15.0), Vector3(0.24, 0.24, 3.6), Vector3(0.0, -28.0, 0.0))
	_piece("rib", "char_wood", Vector3(5.8, 0.05, -17.6), Vector3(0.62, 0.62, 0.62))
	for p: Vector3 in [
		Vector3(-8.2, 0.22, -6.4), Vector3(8.2, 0.24, -8.6), Vector3(-8.6, 0.28, -16.0),
	]:
		_box("stone_dark", p, Vector3(1.4, 0.9, 1.1), Vector3(0.0, p.z * 5.0, 0.0))


# —— D 龙迹村尾 ——

func _tail() -> void:
	# 远侧拆成三个断墩：村尾不该再有一道完整的墙
	for k in 3:
		var z := -22.0 - float(k) * 4.0
		var h := 4.6 - float(k) * 0.9
		_box("char", Vector3(-HALF_D, h * 0.5, z), Vector3(0.7, h, 3.4))
		_drift(Vector3(-HALF_D, h, z), Vector3(0.9, 0.24, 3.0))
	_wall(1.0, HALF_D + 0.4, Z_TAIL, Z_YARD, 1.2, "char_wood")

	# 出口门框：两根石墩 + 门楣 + 两扇木门（清场后自己打开）
	for side: float in [-1.0, 1.0]:
		_block("stone_dark", Vector3(side * 2.3, 1.8, -30.6), Vector3(0.9, 3.6, 0.9))
		_drift(Vector3(side * 2.3, 3.6, -30.6), Vector3(1.1, 0.2, 1.1))
	_block("stone_dark", Vector3(0.0, 3.86, -30.6), Vector3(5.6, 0.6, 0.95))
	_build_exit_door()

	# 龙焰焦沟：不再用两块矮盒做"残坡"——0.32 m 高的盒子顶面吃雪，
	# 俯视就是两条白色柏油路。焦沟交给地面 shader 的 trench，这里只摆炭块与树桩。
	for k in 6:
		var z := -24.4 - float(k) * 1.3
		var x := -3.6 + fmod(float(k) * 2.7, 7.2)
		_box("char", Vector3(x, 0.14 + fmod(float(k) * 0.6, 0.3), z),
			Vector3(1.2, 0.3, 0.9), Vector3(0.0, float(k) * 37.0, 0.0))
	for p: Vector3 in [Vector3(-3.2, 0.0, -25.4), Vector3(3.6, 0.0, -23.8)]:
		_piece("cyl", "char_wood", p + Vector3(0.0, 0.55, 0.0), Vector3(0.55, 1.1, 0.55))
		_piece("cyl", "char", p + Vector3(0.0, 1.2, 0.0), Vector3(0.3, 0.5, 0.3),
			Vector3(0.0, 0.0, 14.0))

	# 龙骨肋：四根，半径 4.2，绕 X 转 90° 后埋一半——露出来是一道从地里拱起的弧
	for k in 4:
		var z := -33.6 - float(k) * 1.9
		var s := 4.2 - float(k) * 0.25
		_piece("rib", "bone", Vector3(0.0, -0.3, z), Vector3(s, s, s),
			Vector3(90.0 + float(k) * 2.0, float(k) * 7.0, 0.0))
	# 两根断在地上、半埋的肋
	for p: Vector3 in [Vector3(-3.6, 0.0, -34.6), Vector3(3.9, 0.0, -36.0)]:
		_piece("rib", "bone", p + Vector3(0.0, 0.12, 0.0), Vector3(2.4, 2.4, 2.4),
			Vector3(90.0, 0.0, 0.0))

	# 村尾碎石收边：挡住玩家往远景走
	for k in 5:
		var x := -7.6 + float(k) * 3.8
		_box("stone_dark", Vector3(x, 0.5, Z_TAIL - 0.6), Vector3(3.0, 1.2, 1.6),
			Vector3(0.0, float(k) * 11.0, 0.0))


# —— 墙外远景（不可走） ——

func _outside_ruins() -> void:
	# 21:9 视宽 34 m，可走区只有 15—19 m：墙外必须还有东西，否则两侧是空雪。
	# 这一层是"雾里的村子"，只吃 `village_far`，不投影。
	var rows: Array[Vector3] = [
		Vector3(-15.0, 0.0, 30.0), Vector3(-17.5, 0.0, 16.0), Vector3(-14.5, 0.0, 2.0),
		Vector3(-17.0, 0.0, -12.0), Vector3(-14.0, 0.0, -26.0),
		Vector3(15.5, 0.0, 26.0), Vector3(18.0, 0.0, 11.0), Vector3(15.0, 0.0, -4.0),
		Vector3(17.5, 0.0, -18.0), Vector3(14.5, 0.0, -28.0),
		Vector3(-20.0, 0.0, 22.0), Vector3(20.5, 0.0, 3.0), Vector3(-19.0, 0.0, -6.0),
	]
	for k in rows.size():
		var p := rows[k]
		var w := 4.0 + fmod(float(k) * 1.7, 3.2)
		var h := 3.6 + fmod(float(k) * 2.3, 5.2)
		_box("far", p + Vector3(0.0, h * 0.5, 0.0), Vector3(w, h, w * 0.8),
			Vector3(0.0, float(k) * 23.0, 0.0))
		# 每栋补一根屋脊/烟囱的剪影，屋群才不是一排等高方块
		_box("far", p + Vector3(0.0, h + 0.55, 0.0), Vector3(w * 0.55, 1.1, w * 0.55),
			Vector3(0.0, float(k) * 23.0, 0.0))


func _far_backdrop() -> void:
	var stumps: Array[Vector3] = [
		Vector3(-13.0, 5.5, -42.0), Vector3(-4.0, 4.2, -40.0),
		Vector3(4.5, 6.5, -43.0), Vector3(12.0, 4.8, -41.0),
	]
	for k in stumps.size():
		var p := stumps[k]
		var w := 4.6 - float(k) * 0.4
		_box("far", p, Vector3(w, p.y * 2.0, w))
	# 更远一层：把 −Z 的黑补成"雾里的村子"
	_box("far", Vector3(-20.0, 7.0, -46.0), Vector3(12.0, 14.0, 3.0))
	_box("far", Vector3(19.0, 6.0, -46.0), Vector3(14.0, 12.0, 3.0))


# —— 村口合拢门（进门后回不去，对应第 4 关的正门逻辑） ——

func _build_front_gate() -> void:
	var z := 21.4
	for side: float in [-1.0, 1.0]:
		_block("stone_dark", Vector3(side * 2.55, 1.35, z), Vector3(0.5, 2.7, 0.5))
		var hinge := Node3D.new()
		hinge.name = "FrontHingeL" if side < 0.0 else "FrontHingeR"
		hinge.position = Vector3(side * 2.3, 0.0, z)
		add_child(hinge)
		var leaf := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(2.28, 1.55, 0.12)
		leaf.mesh = mesh
		leaf.material_override = palette["char_wood"]
		leaf.position = Vector3(-side * 1.14, 0.85, 0.0)
		hinge.add_child(leaf)
		# 两道铁箍
		for y: float in [0.30, 1.34]:
			var band := MeshInstance3D.new()
			var band_mesh := BoxMesh.new()
			band_mesh.size = Vector3(2.28, 0.10, 0.05)
			band.mesh = band_mesh
			band.material_override = palette["iron"]
			band.position = Vector3(-side * 1.14, y, 0.08)
			hinge.add_child(band)
		# 开着：向外张 104°
		hinge.rotation.y = -side * deg_to_rad(104.0)
		_front_doors.append(hinge)

	_front_blocker = StaticBody3D.new()
	_front_blocker.name = "FrontGateBlocker"
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.6, 1.7, 0.34)
	collider.shape = box
	collider.disabled = true
	_front_blocker.add_child(collider)
	_front_blocker.position = Vector3(0.0, 0.85, z)
	add_child(_front_blocker)


func _lock_front_gate() -> void:
	_front_sealed = true
	var tween := create_tween()
	tween.set_parallel(true)
	for hinge in _front_doors:
		tween.tween_property(hinge, "rotation:y", 0.0, 0.85).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(_seal_front_gate)


func _seal_front_gate() -> void:
	for child in _front_blocker.get_children():
		(child as CollisionShape3D).disabled = false


# —— 光与火 ——

## 方向光写在 tscn 里（与第 4 关一致：`ClerestoryLight` / `NaveBounce` 都是节点），
## 脚本只管火光。主光**必须和相机同一侧**（yaw 20° vs 相机 22°）：
## `DirectionalLight3D` 沿自身 −Z 打光，给 205° 会让每面墙都背光。
func _lights() -> void:
	_fire("FireStreet", Vector3(-6.2, 0.0, 6.4), 7.0, 11.0, Color("#ff6a2a"), 1.0)
	_fire("FireHut", Vector3(-4.1, 0.0, 21.0), 4.2, 7.5, Color("#ff8a3c"), 0.7)
	_fire("FireYard", Vector3(-8.2, 0.0, -16.4), 2.8, 5.5, Color("#ff5a1e"), 0.55)
	_fire("FireTail", Vector3(-3.2, 0.0, -29.5), 5.0, 8.0, Color("#ff8536"), 0.7)
	# 摇篮焦点：小范围暖光，只烤亮布包与护栏，不铺满院子
	_fire("CradleKey", Vector3(CRADLE.x + 0.9, 0.0, CRADLE.z + 1.1), 6.2, 6.5,
		Color("#ffb066"), 0.45, false)

	# 两盏挂灯：门楼与井架各一盏，给夜景两个 1 m 级的小暖点
	_hanging_lamp(Vector3(6.05, 4.62, 24.8), 1.1, 4.2)
	_hanging_lamp(Vector3(2.8, 2.40, 15.0), 0.9, 3.6)


func _fire(named: String, at: Vector3, energy: float, range_: float, color: Color,
		size: float, with_flames := true) -> void:
	var light := OmniLight3D.new()
	light.name = named + "Light"
	light.position = Vector3(at.x, 1.1 * size, at.z)
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_
	light.omni_attenuation = 1.6
	add_child(light)
	_fires.append({"light": light, "energy": energy, "phase": float(_fires.size()) * 1.7})

	if not with_flames:
		# 焦点只给一片低矮的余烬，不做火舌
		_piece("sphere", "ember", at + Vector3(0.0, 0.04, 0.0),
			Vector3(0.9 * size, 0.12, 0.9 * size))
		return

	# 石圈：七块半埋的石头围一圈，火才有"烧在地上"的底座
	for k in 7:
		var a := TAU * float(k) / 7.0 + 0.4
		_piece("box", "stone_dark", at + Vector3(cos(a) * 0.88 * size, 0.10, sin(a) * 0.88 * size),
			Vector3(0.42, 0.30, 0.34), Vector3(0.0, rad_to_deg(a) * 3.0, 6.0))
	# 炭床：压扁到 12 cm，只在石圈里露出一点
	_piece("sphere", "char", at + Vector3(0.0, 0.02, 0.0),
		Vector3(1.30 * size, 0.24, 1.30 * size))
	# 三根斜插的柴
	for k in 3:
		var a := TAU * float(k) / 3.0 + 0.9
		_piece("cyl", "char_wood", at + Vector3(cos(a) * 0.35, 0.42, sin(a) * 0.35),
			Vector3(0.16, 1.1, 0.16), Vector3(64.0, rad_to_deg(a), 0.0))

	if _flame_mat == null:
		return
	# 火舌：五片小片围一圈 + 中间一片，高度 0.55—0.9，比老版的 1.5 m 矮一半
	var sheet := SphereMesh.new()
	sheet.radial_segments = 12
	sheet.rings = 8
	for k in 6:
		var flame := MeshInstance3D.new()
		flame.mesh = sheet
		flame.material_override = _flame_mat
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := TAU * float(k) / 5.0
		var radius := 0.42 * size if k < 5 else 0.0
		var h := 0.50 + 0.34 * (0.5 + 0.5 * cos(3.0 * a)) if k < 5 else 0.72
		flame.position = at + Vector3(cos(a) * radius, 0.30 + h * 0.42, sin(a) * radius)
		flame.scale = Vector3(0.34 * size, h * size, 0.34 * size)
		add_child(flame)


func _hanging_lamp(at: Vector3, energy: float, range_: float) -> void:
	# `at` 是挂点：铁钩往下 0.85 m，灯罩挂在下端
	_box("iron", at + Vector3(0.0, -0.42, 0.0), Vector3(0.05, 0.84, 0.05))
	var lamp := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radial_segments = 12
	mesh.rings = 6
	mesh.radius = 0.16
	mesh.height = 0.3
	lamp.mesh = mesh
	lamp.material_override = palette["ember"]
	lamp.position = at + Vector3(0.0, -0.95, 0.0)
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lamp)
	var light := OmniLight3D.new()
	light.position = at + Vector3(0.0, -0.98, 0.0)
	light.light_color = Color("#ffb266")
	light.light_energy = energy
	light.omni_range = range_
	light.omni_attenuation = 1.6
	add_child(light)


# —— 战斗 / 出口 / 交互（结构与第 4 关一致） ——

## 教程关只有两小波：第一波在焦街教"打"，第二波在摇篮院教"打完才开门"。
## 敌人楼层号给 1，血量与伤害走 tuning 的最低档。
func _update_waves(z: float) -> void:
	if _wave == 0 and z < 14.0:
		_wave = 1
		_spawn_wave([Vector3(2.6, 0.0, 10.0), Vector3(-2.8, 0.0, 6.4)], ["grunt", "grunt"])
	elif _wave == 1 and _alive == 0 and z < -6.0:
		_wave = 2
		_spawn_wave([Vector3(-2.0, 0.0, -16.0), Vector3(4.2, 0.0, -15.0)], ["grunt", "shooter"])


func _spawn_wave(points: Array, kinds: Array) -> void:
	for i in points.size():
		var enemy := ENEMY_SCENE.instantiate() as Node3D
		if enemy == null:
			continue
		enemy.call(&"configure", StringName(kinds[i]), 1, points[i])
		add_child(enemy)
		if enemy.has_signal(&"died"):
			enemy.connect(&"died", _on_enemy_died)
		_alive += 1


func _on_enemy_died(_enemy: Node) -> void:
	_alive = maxi(_alive - 1, 0)
	if _alive == 0 and _wave >= 2:
		_open_exit()


func _open_exit() -> void:
	# 门闩抬起 + 两扇门向外打开，然后撤掉碰撞。第 4 关用单根横木，
	# 这里多一步开门——村尾那两扇门是玩家唯一能看到"门在动"的地方。
	for door in _exit_doors:
		var tween := create_tween()
		tween.tween_property(door, "rotation:y", deg_to_rad(104.0 if door.name == "ExitHingeL" else -104.0),
			0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _exit_bar == null:
		return
	var t := create_tween()
	t.tween_property(_exit_bar, "position:y", 3.4, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_callback(_drop_exit_bar)


func _drop_exit_bar() -> void:
	if _exit_bar != null:
		_exit_bar.queue_free()
		_exit_bar = null
	if _exit_barrier != null:
		_exit_barrier.queue_free()
		_exit_barrier = null


func _build_exit_door() -> void:
	# 两扇木门，初始关着（挡住出口）；清场后由 `_open_exit()` 转开。
	for side: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.name = "ExitHingeL" if side < 0.0 else "ExitHingeR"
		hinge.position = Vector3(side * 1.85, 0.0, -30.75)
		add_child(hinge)
		var leaf := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(1.82, 2.2, 0.14)
		leaf.mesh = mesh
		leaf.material_override = palette["wood"]
		leaf.position = Vector3(-side * 0.91, 1.10, 0.0)
		hinge.add_child(leaf)
		for y: float in [0.35, 1.85]:
			var band := MeshInstance3D.new()
			var band_mesh := BoxMesh.new()
			band_mesh.size = Vector3(1.82, 0.09, 0.06)
			band.mesh = band_mesh
			band.material_override = palette["iron"]
			band.position = Vector3(-side * 0.91, y, 0.09)
			hinge.add_child(band)
		_exit_doors.append(hinge)


func _build_exit_gate() -> void:
	var gate := Area3D.new()
	gate.name = "ExitGate"
	gate.position = Vector3(0.0, 1.2, -31.2)
	gate.collision_layer = 0
	gate.collision_mask = 2
	var shape := CollisionShape3D.new()
	shape.name = "Collision"
	var box := BoxShape3D.new()
	box.size = Vector3(3.2, 2.4, 1.4)
	shape.shape = box
	gate.add_child(shape)
	gate.set_script(preload("res://scripts/levels/exit_gate.gd"))
	gate.set("level_index", 1)
	gate.set("scene_title", "什一税道")
	add_child(gate)
	_exit_gate = gate

	# 门闩：一根横木 + 一段碰撞，第二波清完自动升起
	_exit_bar = Node3D.new()
	_exit_bar.name = "ExitBar"
	_exit_bar.position = Vector3(0.0, 1.35, -30.6)
	add_child(_exit_bar)

	var beam := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(4.2, 0.26, 0.28)
	beam.mesh = mesh
	beam.material_override = palette["char_wood"]
	_exit_bar.add_child(beam)

	var cap := MeshInstance3D.new()
	var cap_mesh := BoxMesh.new()
	cap_mesh.size = Vector3(4.3, 0.05, 0.32)
	cap.mesh = cap_mesh
	cap.material_override = palette["iron"]
	cap.position = Vector3(0.0, 0.15, 0.0)
	_exit_bar.add_child(cap)

	_exit_barrier = StaticBody3D.new()
	var barrier_shape := CollisionShape3D.new()
	var barrier_box := BoxShape3D.new()
	barrier_box.size = Vector3(4.2, 2.4, 0.5)
	barrier_shape.shape = barrier_box
	_exit_barrier.add_child(barrier_shape)
	_exit_barrier.position = Vector3(0.0, 1.2, -30.6)
	add_child(_exit_barrier)


func _lore() -> void:
	_lore_at("CradleRead", Vector3(CRADLE.x, 0.4, CRADLE.z + 1.2), "摇篮",
		"摇篮里只剩一方被布巾裹着的空。\n火不是从这里起的——木栏没烧透，只是被烟熏黑了。")
	_lore_at("WellRead", Vector3(2.8, 0.4, 15.0), "石井",
		"井绳还在，桶不见了。\n井水深得看不见底，喊一声，回音比应该的慢半拍。")


func _lore_at(node_name: String, at: Vector3, title: String, body: String) -> void:
	var area := Area3D.new()
	area.name = node_name
	area.position = at
	area.set_script(Interactable)
	area.set("title", title)
	area.set("body", body)
	add_child(area)


# —— 边界 ——

func _limits() -> void:
	# 村尾可走尽头
	_solid(Vector3(0.0, 2.0, Z_TAIL - 1.4), Vector3(HALF_GROUND * 2.0, 4.0, 0.8))
	# 兜底：四道不可见墙。墙面本身都有碰撞，但只要有一处缝隙玩家就会走进远景，
	# 教程关不值得为了 4 个碰撞体去赌这件事。
	for side: float in [-1.0, 1.0]:
		_solid(Vector3(side * (HALF_GROUND - 0.5), 3.0, (Z_BACK + Z_FAR) * 0.5),
			Vector3(0.6, 6.0, absf(Z_FAR - Z_BACK)))
	_solid(Vector3(0.0, 3.0, Z_FAR + 0.5), Vector3(HALF_GROUND * 2.0, 6.0, 0.6))


# —— 建体工具 ——

## 载入 GLB，并把"包围盒中心"对到 `at`、底面落到 `at.y`。
## GLTFDocument 生成的根节点原点基本都在边角（四件都是），直接按 position 摆会错半间房。
func _glb(path: String, at: Vector3, yaw_deg: float, s: float, name_: String) -> Node3D:
	var node := GlbScene.load_node(path)
	if node == null:
		push_error("焚村：载入失败 " + path)
		return null
	node.name = name_
	node.scale = Vector3.ONE * s
	node.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)

	var box := AABB()
	var first := true
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		box = mi.get_aabb() if first else box.merge(mi.get_aabb())
		first = false
	var rot := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var center := Vector3(box.get_center().x * s, 0.0, box.get_center().z * s)
	var offset := rot * center
	node.position = Vector3(at.x - offset.x, at.y - box.position.y * s, at.z - offset.z)
	add_child(node)

	# 百万面件一律不投影：正交点光源阴影重算一次就是几十毫秒
	if s >= 2.0:
		for child in node.find_children("*", "GeometryInstance3D", true, false):
			(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## 英雄件的收尾：摇篮那一圈要把"全关最亮的一点"做实。
func _hero_props() -> void:
	# 布包：摇篮内那块被布巾裹着的空。模型只有布垫，包裹要自己补。
	_piece("sphere", "cloth", CRADLE + Vector3(0.0, 0.86, 0.0), Vector3(0.66, 0.38, 0.56))
	_piece("sphere", "cloth", CRADLE + Vector3(0.12, 1.04, -0.06), Vector3(0.38, 0.24, 0.34))
	# 断裂的摇杆：摇篮一边的弧木断在地上
	_piece("cyl", "wood", CRADLE + Vector3(0.0, 0.12, 1.16), Vector3(0.11, 1.0, 0.11),
		Vector3(0.0, 0.0, 78.0))
	# 三支蜡烛：给焦点一个更暖的小核心
	for k in 3:
		var a := TAU * float(k) / 3.0 + 0.6
		var p := CRADLE + Vector3(cos(a) * 0.78, 0.0, sin(a) * 0.78)
		_piece("cyl", "bone", p + Vector3(0.0, 0.07, 0.0), Vector3(0.07, 0.14, 0.07))
		_piece("sphere", "ember", p + Vector3(0.0, 0.18, 0.0), Vector3(0.05, 0.09, 0.05))


func _drift(at: Vector3, size: Vector3) -> void:
	# 雪堆：压扁的球 + 随世界位置的相位，堆与堆之间不重复。
	# 高度再乘 0.62——40° 俯角下圆球会读成"雪做的巨石"，只有扁到 1:8 才像风堆的雪垄。
	_piece("sphere", "drift", at + Vector3(0.0, size.y * 0.10, 0.0),
		Vector3(size.x, size.y * 0.42, size.z), Vector3(0.0, at.x * 37.0 + at.z * 11.0, 0.0))


func _wall(side: float, x: float, z0: float, z1: float, height: float, finish: String) -> void:
	var depth := absf(z1 - z0)
	var at := Vector3(side * x, height * 0.5, (z0 + z1) * 0.5)
	_box(finish, at, Vector3(0.7, height, depth))
	# 压顶：一条窄压边，正交下这道阴影是"墙有厚度"的唯一证据。
	# 顶上不再铺雪脊——每一段墙顶压一条白，远看就是一条白色传送带。
	_box("stone" if finish != "char" else "char", Vector3(side * x, height + 0.06, at.z),
		Vector3(0.70, 0.12, depth))
	_solid(at, Vector3(0.7, height, depth))


func _block(finish: String, at: Vector3, size: Vector3) -> void:
	_box(finish, at, size)
	_solid(at, size)


func _solid(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	body.position = at
	add_child(body)


## 盒子统一走 MultiMesh 批处理。雪由材质按法线盖（`village_wall.gdshader`），
## 这里不再叠白板——第一版那么做，整屏都是漂浮的白色平板。
func _box(finish: String, at: Vector3, size: Vector3, rot_deg := Vector3.ZERO) -> void:
	var basis := Basis.from_euler(rot_deg * (PI / 180.0)) * Basis.IDENTITY.scaled(size)
	_batch("box", finish, Transform3D(basis, at))


func _piece(kind: String, finish: String, at: Vector3, size: Vector3,
		rot_deg := Vector3.ZERO) -> void:
	var basis := Basis.from_euler(rot_deg * (PI / 180.0)) * Basis.IDENTITY.scaled(size)
	_batch(kind, finish, Transform3D(basis, at))


func _batch(kind: String, finish: String, xf: Transform3D) -> void:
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
		if parts[1] == "far" or parts[1] == "ember":
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		instances += transforms.size()
	print("BURNING VILLAGE batches=", batches.size(), " instances=", instances)
