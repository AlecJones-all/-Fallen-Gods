extends StaticBody3D
## 可破坏的"根结"：能被近战与弩打掉，不参与波次计数。
##
## 为什么长这样：
## - `player.gd::_do_melee()` 只遍历 `enemies` 组，并且强制要求子节点叫
##   `CollisionShape3D` 且形状是 **CapsuleShape3D**（它直接 `as CapsuleShape3D` 取 radius），
##   所以这里的碰撞体必须叫这个名字、必须是胶囊。
## - 弩弹的 mask 是 `world | enemies`，所以 layer 用 4（和敌人同一层）才打得到。
## - `take_damage` 写成 4 个默认参数，兼容近战的 (dmg, dir, knock) 与弩的 (dmg, pos)。

signal broken(node: Node3D)

@export var max_hp := 120.0
@export var radius := 0.8
@export var glow := Color("#ff6a4a")

var _hp := 0.0
var _dead := false
var _body: MeshInstance3D
var _light: OmniLight3D
var _struts: Node3D


func _ready() -> void:
	collision_layer = 4
	collision_mask = 0
	_hp = max_hp
	# 近战按组找人，只能借 enemies 组；波次计数在自己那边按实例走，不受影响。
	add_to_group(&"enemies")


## 由关卡在 add_child 之后调用，搭出球体 + 六根根须 + 一点自发光。
func build() -> void:
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = radius * 2.4
	shape.shape = capsule
	shape.position = Vector3(0, radius * 0.2, 0)
	add_child(shape)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#5c2224")
	mat.emission_enabled = true
	mat.emission = glow
	mat.emission_energy_multiplier = 0.5
	mat.roughness = 0.7

	_body = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 16
	sphere.rings = 8
	_body.mesh = sphere
	_body.material_override = mat
	add_child(_body)

	_struts = Node3D.new()
	add_child(_struts)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var strut := MeshInstance3D.new()
		var tube := CylinderMesh.new()
		tube.top_radius = 0.10
		tube.bottom_radius = 0.13
		tube.height = radius * 1.9
		strut.mesh = tube
		var root_mat := StandardMaterial3D.new()
		root_mat.albedo_color = Color("#33261f")
		root_mat.roughness = 0.95
		strut.material_override = root_mat
		strut.position = Vector3(cos(a) * radius * 0.9, 0, sin(a) * radius * 0.9)
		strut.rotation = Vector3(deg_to_rad(18) * sin(a), 0, deg_to_rad(18) * cos(a))
		_struts.add_child(strut)

	_light = OmniLight3D.new()
	_light.light_color = glow
	_light.light_energy = 0.9
	_light.omni_range = 3.2
	add_child(_light)


func _process(delta: float) -> void:
	if _dead or _light == null:
		return
	# 自身也随心跳搏动，和关卡的 12 s 周期对齐
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU / 12.0)
	_light.light_energy = 0.55 + pulse * 0.7


func take_damage(amount: float, _where := Vector3.ZERO, _knock := 0.0, _ranged := false) -> void:
	if _dead or amount <= 0.0:
		return
	_hp = maxf(_hp - amount, 0.0)
	Audio.play_at(&"enemy_hit", global_position)
	Juice.damage_number(global_position + Vector3.UP * 0.5, amount, Color(1.0, 0.86, 0.45))
	if _body != null:
		var tween := create_tween()
		_body.scale = Vector3.ONE * 1.18
		tween.tween_property(_body, "scale", Vector3.ONE, 0.12)
	if _hp <= 0.0:
		_break()


func is_dead() -> bool:
	return _dead


func get_current_hp() -> float:
	return _hp


func _break() -> void:
	_dead = true
	Audio.play_at(&"enemy_die", global_position)
	Audio.play_at(&"door_open", global_position)
	if _light != null:
		_light.light_energy = 0.0
	broken.emit(self)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3.ONE * 0.05, 0.28)
	tween.tween_callback(queue_free)
