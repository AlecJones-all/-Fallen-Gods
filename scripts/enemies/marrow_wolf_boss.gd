extends "res://scripts/enemies/boss.gd"
## 第 7 关 Boss：食梦狼。
## 数值读 tuning 的 enemies.boss_dream_wolf；战斗流程全部继承 boss.gd：
## 冲撞预警环 = 狼的扑击重踏，环形弹幕 = 「吐出旧世界回声」，66%/33% 两段提速。
## 这里只换皮：程序化躯干 → 食梦狼 GLB（1.35 倍），并在吐回声时露出嘴边的回声膜。

const WOLF_GLB := "res://art/environments/髓林/食梦狼.glb"
const GlbScene := preload("res://scripts/art/glb_scene.gd")
const ECHO_SHADER := preload("res://assets/materials/marrow_echo.gdshader")

## 相对原模型（1.28×2.11×3.10 m）的放大倍率：约 4.2 m 长、2.9 m 高。
## GLB 出厂已烘焙 180° 偏航（−Z 朝前，与 look_at 约定一致），摆放不用再转。
const MODEL_SCALE := 1.35

const ANIM_IDLE := "Wolf|Wolf_Stand"
const ANIM_RUN := "Wolf|Wolf_Run"
const ANIM_SLAM := "Wolf|Wolf_Attack"
const ANIM_VOLLEY := "Wolf|Wolf_Attack2"

var _wolf: Node3D
var _anim: AnimationPlayer
var _overlay: StandardMaterial3D
var _echo_sprite: MeshInstance3D
var _echo_material: ShaderMaterial
var _current_anim := ""


func _read_tuning() -> void:
	var enemies: Dictionary = Tuning.section("enemies")
	var block: Dictionary = enemies.get("boss_dream_wolf", enemies.get("boss", {}))
	var scaling: Dictionary = enemies.get("scaling", {})
	var floor_steps := float(_floor_number - 1)
	var hp_scale := 1.0 + float(scaling.get("hp_per_floor", 0.16)) * floor_steps
	var damage_scale := 1.0 + float(scaling.get("damage_per_floor", 0.10)) * floor_steps

	_display_name = String(block.get("name", "食梦狼"))
	_max_hp = float(block.get("hp", 800.0)) * hp_scale
	_damage = float(block.get("damage", 14.0)) * damage_scale
	_speed = float(block.get("speed", 3.4))
	_radius = float(block.get("radius", 0.9))
	_height = float(block.get("height", 2.4))
	_knockback_resist = float(block.get("knockback_resist", 0.9))

	_slam_range = float(block.get("slam_range", 3.2))
	_slam_radius = float(block.get("slam_radius", 4.4))
	_slam_windup = float(block.get("slam_windup", 0.6))
	_slam_cooldown = float(block.get("slam_cooldown", 2.2))
	_volley_interval = float(block.get("volley_interval", 4.2))
	_volley_windup_sec = maxf(float(block.get("volley_windup_sec", 0.7)), 0.01)
	_volley_count = maxi(int(block.get("volley_count", 8)), 1)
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
	_wolf = GlbScene.load_node(WOLF_GLB)
	if _wolf != null:
		_wolf.name = "WolfModel"
		_wolf.scale = Vector3.ONE * MODEL_SCALE
		_model.add_child(_wolf)
		_anim = _wolf.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_apply_overlay()
	_build_echo_sprite()


func _apply_overlay() -> void:
	_overlay = StandardMaterial3D.new()
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# 梦境晕：压到 0.10——太重会把狼贴图整个盖成紫块。
	_overlay.albedo_color = Color(0.55, 0.42, 0.66, 0.10)
	_overlay.emission_enabled = true
	_overlay.emission = Color(0.55, 0.42, 0.66)
	_overlay.emission_energy_multiplier = 0.0
	_overlay.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _wolf != null:
		for mi in _wolf.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_overlay = _overlay


## 嘴边的「旧世界回声」：吐回声（弹幕前摇）时才可见的半透明记忆团。
func _build_echo_sprite() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.55
	mesh.height = 1.1
	mesh.radial_segments = 24
	mesh.rings = 12
	_echo_material = ShaderMaterial.new()
	_echo_material.shader = ECHO_SHADER
	_echo_material.set_shader_parameter("intensity", 1.3)
	_echo_material.set_shader_parameter("rim_power", 1.6)
	_echo_sprite = MeshInstance3D.new()
	_echo_sprite.name = "EchoSpit"
	_echo_sprite.mesh = mesh
	_echo_sprite.material_override = _echo_material
	_echo_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_echo_sprite.position = Vector3(0.0, _height * 0.62, -MODEL_SCALE * 1.55)
	_echo_sprite.visible = false
	_model.add_child(_echo_sprite)


func _apply_geometry() -> void:
	super()
	# 狼形碰撞：矮而长（1.35 倍后约 2.85 m 高 / 4.19 m 长），卡在模型包裹盒内。
	var shape := _collision.shape as CapsuleShape3D
	shape.radius = maxf(_radius, 0.5)
	shape.height = maxf(_height, shape.radius * 2.0)


func _physics_process(delta: float) -> void:
	super(delta)
	_update_wolf_anim()
	if _echo_sprite != null:
		_echo_sprite.visible = _state == State.VOLLEY


## 动画选择：吐回声 > 扑击重踏 > 奔跑 > 待机。死亡走父类的爆散+缩没。
func _update_wolf_anim() -> void:
	if _anim == null or _dead:
		return
	var next := ANIM_IDLE
	match _state:
		State.SLAM:
			next = ANIM_SLAM
		State.VOLLEY:
			next = ANIM_VOLLEY
		_:
			if Vector3(velocity.x, 0.0, velocity.z).length() > 0.6:
				next = ANIM_RUN
	if next == _current_anim:
		return
	_current_anim = next
	if _anim.has_animation(next):
		_anim.play(next, 0.2)


func _update_appearance() -> void:
	super()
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
