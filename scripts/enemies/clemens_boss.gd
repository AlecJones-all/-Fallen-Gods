extends "res://scripts/enemies/boss.gd"
## 第 5 关 Boss：灰烬主教克莱门斯。
## 数值读 tuning 的 enemies.boss_clemens；战斗流程全部继承 boss.gd：
## 预警环重踏 = 祭坛前的震怒践踏，环形弹幕 = 「灰烬集」，66%/33% 两段提速。
## 这里只换皮：程序化躯干 → 克莱门斯 GLB。GLB 无骨骼无动画，
## 用一口很轻的「呼吸」代替待机——原点在模型中心（y −0.95~+0.95），
## 出厂正面朝 +X，挂进 boss.gd 模型根时要垫高并转正 −Z 朝向。

const CLEMENS_GLB := "res://art/characters/克莱门斯/克莱门斯.glb"
const GlbScene := preload("res://scripts/art/glb_scene.gd")

## 原模型 1.90 m 高；放大 2.0 倍后约 3.8 m，站在祭坛阶前压得住场地。
const MODEL_SCALE := 2.0
## 原点在模型中心，脚底在 y −0.95：放大后要垫回 0.95 × 2.0。
const MODEL_FOOT_LIFT := 0.95
## GLB 出厂正面朝 +X，转 90° 让它对着 look_at 的 −Z 前方。
const MODEL_YAW_DEG := 90.0

var _clemens: Node3D
var _holder: Node3D
var _overlay: StandardMaterial3D
var _clock := 0.0


func _read_tuning() -> void:
	var enemies: Dictionary = Tuning.section("enemies")
	var block: Dictionary = enemies.get("boss_clemens", enemies.get("boss", {}))
	var scaling: Dictionary = enemies.get("scaling", {})
	var floor_steps := float(_floor_number - 1)
	var hp_scale := 1.0 + float(scaling.get("hp_per_floor", 0.16)) * floor_steps
	var damage_scale := 1.0 + float(scaling.get("damage_per_floor", 0.10)) * floor_steps

	_display_name = String(block.get("name", "灰烬主教克莱门斯"))
	_max_hp = float(block.get("hp", 820.0)) * hp_scale
	_damage = float(block.get("damage", 16.0)) * damage_scale
	_speed = float(block.get("speed", 2.7))
	_radius = float(block.get("radius", 1.1))
	_height = float(block.get("height", 3.6))
	_knockback_resist = float(block.get("knockback_resist", 0.95))

	_slam_range = float(block.get("slam_range", 4.2))
	_slam_radius = float(block.get("slam_radius", 6.8))
	_slam_windup = float(block.get("slam_windup", 0.7))
	_slam_cooldown = float(block.get("slam_cooldown", 2.6))
	_volley_interval = float(block.get("volley_interval", 4.6))
	_volley_windup_sec = maxf(float(block.get("volley_windup_sec", 0.6)), 0.01)
	_volley_count = maxi(int(block.get("volley_count", 10)), 1)
	_projectile_speed = float(block.get("projectile_speed", 10.0))
	_phase_two_ratio = clampf(float(block.get("phase_two", 0.66)), 0.05, 0.95)
	_phase_three_ratio = clampf(float(block.get("phase_three", 0.33)), 0.05, 0.95)


func _build_visuals() -> void:
	# 父类先建好碰撞体 / 模型根 / 相位光环 / 预警环，再换掉程序化躯干。
	super()
	_body_mesh.visible = false
	_facing.visible = false
	for child in _model.get_children():
		if child.name.begins_with("Spike"):
			child.visible = false
	_holder = Node3D.new()
	_holder.name = "ClemensHolder"
	_model.add_child(_holder)
	_clemens = GlbScene.load_node(CLEMENS_GLB)
	if _clemens != null:
		_clemens.name = "ClemensModel"
		_clemens.scale = Vector3.ONE * MODEL_SCALE
		_clemens.rotation_degrees = Vector3(0.0, MODEL_YAW_DEG, 0.0)
		_clemens.position = Vector3(0.0, MODEL_FOOT_LIFT * MODEL_SCALE, 0.0)
		_holder.add_child(_clemens)
	_apply_overlay()


func _apply_overlay() -> void:
	# 灰烬晕：压到 0.10——太重会把长袍贴图整个盖成紫块（同第 7 关狼的口径）。
	_overlay = StandardMaterial3D.new()
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.albedo_color = Color(0.52, 0.42, 0.62, 0.10)
	_overlay.emission_enabled = true
	_overlay.emission = Color(0.52, 0.42, 0.62)
	_overlay.emission_energy_multiplier = 0.0
	_overlay.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _clemens != null:
		for mi in _clemens.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_overlay = _overlay


func _physics_process(delta: float) -> void:
	super(delta)
	# 无骨骼，用一口很轻的「呼吸」代替待机动画：长袍微微起伏。
	_clock += delta
	if _holder != null:
		_holder.position.y = sin(_clock * 1.1) * 0.045


func _update_appearance() -> void:
	if _overlay == null:
		return
	# 镜像父类的相位色：受击白闪 > 前摇橙闪 > 按相位晕染（低相位更暗紫）。
	if _flash_left > 0.0:
		_overlay.emission = FLASH_COLOR
		_overlay.emission_energy_multiplier = 1.8
	elif _state != State.CHASE:
		_overlay.emission = WINDUP_COLOR
		_overlay.emission_energy_multiplier = 0.5
	else:
		_overlay.emission = _phase_color()
		_overlay.emission_energy_multiplier = 0.06 + 0.05 * float(_phase - 1)
