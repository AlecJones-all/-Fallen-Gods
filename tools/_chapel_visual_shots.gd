extends SceneTree
## 第 4 关模型实拍：推玩家触发两波，抓拍杂兵走路/攻击姿态，验证 GLB 外观与朝向。
##
## 用法: godot --path . --script res://tools/_chapel_visual_shots.gd

const SCENE := "res://scenes/levels/whitewash_chapel.tscn"
const OUT := "res://docs/baseline"

var _m: Node
var _player: Node3D
var _rig: Node3D
var _f := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_m = (load(SCENE) as PackedScene).instantiate()
	get_root().add_child(_m)
	_player = _m.get_node_or_null("Player") as Node3D
	_rig = _m.get_node_or_null("CameraRig") as Node3D
	print("player=", _player != null, " rig=", _rig != null)


func _shot(tag: String) -> void:
	var path := "%s/enemy_models_%s.png" % [OUT, tag]
	get_root().get_texture().get_image().save_png(path)
	print("saved ", path)


func _process(_d: float) -> bool:
	_f += 1
	# 30 帧后把玩家推进第一波触发线（z < 7.0），CameraRig 跟随
	if _f == 30:
		if _player != null:
			_player.position = Vector3(0.0, 0.1, 5.5)
		if _rig != null and _player != null:
			_rig.global_position = _player.global_position
	if _f == 200:
		_shot("wave1_walk")      # 敌人已出生并朝玩家走
	if _f == 330:
		_shot("wave1_fight")     # 进入攻击距离，前摇/攻击中
	if _f == 460:
		_shot("wave1_late")      # 混战
	if _f == 700:
		_shot("wave2")           # 第二波含 brute
		print("SHOTS DONE")
		return true
	return false
