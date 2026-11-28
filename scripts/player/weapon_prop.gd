extends Node3D
## 一把武器的运行时载入壳。
##
## 项目本机的编辑器导入队列不工作（新建资源不生成 .import），所以武器 GLB 不靠导入缓存，
## 而是在 _ready 里用 GLTFDocument 直接读盘（见 scripts/art/glb_scene.gd）。
## 一个壳只负责：读哪个文件、缩多少、相对挂点怎么摆；显隐由 player_visual.gd 控制。

const GlbScene := preload("res://scripts/art/glb_scene.gd")

@export var glb_path: String = ""
@export var model_scale: float = 1.0
## 模型的哪个局部轴是"枪口/刃尖"，仅用于文档与校准脚本读取
@export var forward_axis: String = "z"
## 烬纹：整件材质的自发光（GLB 是单 mesh 单材质，没法只烧刃口）
@export var ember_color: Color = Color(0.55, 0.10, 0.08)
@export var ember_energy: float = 0.0:
	set(value):
		ember_energy = value
		_apply_ember()

var _child: Node3D


func _ready() -> void:
	if _child != null or glb_path.is_empty():
		return
	_child = GlbScene.load_node(glb_path)
	if _child == null:
		return
	_child.name = "Model"
	_child.scale = Vector3.ONE * model_scale
	add_child(_child)
	_apply_ember()


func get_model() -> Node3D:
	return _child


func _apply_ember() -> void:
	if _child == null:
		return
	for m in _child.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i) as StandardMaterial3D
			if src == null:
				continue
			var mat := src
			# 改动前先复制，避免把同一份材质改到其它武器头上
			if mi.get_surface_override_material(i) == null:
				mat = src.duplicate() as StandardMaterial3D
				mi.set_surface_override_material(i, mat)
			mat.emission_enabled = ember_energy > 0.0
			mat.emission = ember_color
			mat.emission_energy_multiplier = ember_energy
