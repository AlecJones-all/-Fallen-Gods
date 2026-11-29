extends Area3D
## 门房审判的应答石：靠近按 E 做出选择，发出 chosen 信号后不能再按。
## 石头本体是关卡脚本的批处理网格；本脚本只带交互浮标、刻字与一颗会亮的"石芯"。
##
## 空席的规则只有一条：选空的那块。答对石芯亮起，答错石芯熄灭交给关卡出波。

signal chosen(stone: Area3D)

const RADIUS := 2.6
## Label3D 默认字库没有 CJK，刻字与浮标统一用 Noto。
const CJK_FONT := preload("res://assets/fonts/NotoSansSC-Regular.ttf")

@export var is_empty := false          # 空石 = 正确答案
@export var carved := ""               # 刻名石上的字（空石不刻）
@export var label_height := 2.0

var answered := false
var _near := false
var _mark: Label3D
var _core: MeshInstance3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2  # player
	monitoring = true

	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS
	shape.shape = sphere
	shape.position = Vector3(0.0, 1.0, 0.0)
	add_child(shape)

	_mark = Label3D.new()
	_mark.font = CJK_FONT
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.no_depth_test = true
	_mark.font_size = 64
	_mark.pixel_size = 0.0075
	_mark.outline_size = 14
	_mark.outline_modulate = Color(0.04, 0.05, 0.09, 0.95)
	_mark.modulate = Color(0.78, 0.84, 0.95)
	_mark.position = Vector3(0.0, label_height, 0.0)
	_mark.text = "E 选择"
	_mark.visible = false
	add_child(_mark)

	# 刻名石的石面字：不面向玩家也可以读，靠 billboard 拉平。
	if not carved.is_empty():
		var face := Label3D.new()
		face.font = CJK_FONT
		face.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		face.font_size = 52
		face.pixel_size = 0.0062
		face.outline_size = 10
		face.outline_modulate = Color(0.02, 0.02, 0.03, 0.9)
		face.modulate = Color(0.62, 0.58, 0.5)
		face.position = Vector3(0.0, 1.05, 0.0)
		face.text = carved
		add_child(face)

	# 石芯：答对亮起的可读反馈。
	var core := SphereMesh.new()
	core.radial_segments = 14
	core.rings = 7
	core.radius = 0.14
	core.height = 0.28
	_core = MeshInstance3D.new()
	_core.mesh = core
	_core.position = Vector3(0.0, 1.16, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#2a2e3c")
	mat.roughness = 0.6
	_core.material_override = mat
	add_child(_core)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(node: Node3D) -> void:
	if node.is_in_group(&"player"):
		_near = true
		if not answered:
			_mark.visible = true


func _on_body_exited(node: Node3D) -> void:
	if node.is_in_group(&"player"):
		_near = false
		_mark.visible = false


func _input(event: InputEvent) -> void:
	if not _near or answered or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if key.keycode != KEY_E or not key.pressed or key.echo:
		return
	answered = true
	_mark.visible = false
	get_viewport().set_input_as_handled()
	chosen.emit(self)


## 答对：石芯亮起冷白。
func light_up() -> void:
	var mat := _core.material_override as StandardMaterial3D
	mat.albedo_color = Color("#dfe8f2")
	mat.emission_enabled = true
	mat.emission = Color("#dfe8f2")
	mat.emission_energy_multiplier = 0.9


## 答错：石芯发暗红，石头"拒收"这次回答。
func mark_wrong() -> void:
	var mat := _core.material_override as StandardMaterial3D
	mat.albedo_color = Color("#5a2320")
	mat.emission_enabled = true
	mat.emission = Color("#8a3a30")
	mat.emission_energy_multiplier = 0.35


## 石头的问题已随波次作废，重置回未答状态（死亡重来的口子）。
func reset_choice() -> void:
	answered = false
	var mat := _core.material_override as StandardMaterial3D
	mat.albedo_color = Color("#2a2e3c")
	mat.emission_enabled = false
