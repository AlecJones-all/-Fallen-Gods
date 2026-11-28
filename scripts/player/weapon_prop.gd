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


func get_model() -> Node3D:
	return _child
