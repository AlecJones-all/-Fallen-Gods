extends SceneTree
## 握持角度标定：按"骨骼实际姿态"解出武器的局部旋转，只打印不写场景。
##
## 目的：新 GLB 的朝向/原点与原程序化件不同，手填欧拉角靠猜。这里直接解：
##   目标世界基 B = (X = up × forward, Y = up, Z = forward)
##   局部旋转 R = P.basis⁻¹ · B        （P = 挂点的世界基）
##   握点补偿 position = -R · (grip · scale)
## 解完把 R 的欧拉角抄进 tools/build_weapon_pack.gd 的 PACK 表。
##
## 用法: godot --headless --path . --script res://tools/calibrate_weapons.gd

const SCENE := "res://scenes/player/rogue_knight_v2.tscn"
const VISUAL_SCALE := 0.84320982

## 武器 -> [挂点名, 姿态片段, 时间, 模型局部 +Y 是"长轴"还是 +Z 是"枪口"]
const TARGETS := [
	["SwordPivot", "idle", 0.6, "y"],      # 剑：局部 +Y = 刃向上
	["Crossbow", "aim_xbow", 0.0, "z"],    # 弩：局部 +Z = 枪口
	["Axe", "idle", 0.6, "y"],             # 斧：局部 +Y = 柄/头向上
]

var _flip: Node3D
var _rig: Node3D
var _ap: AnimationPlayer


var _f := 0
var _target := 0
var _stage := 0
var _wait := 0


func _process(_d: float) -> bool:
	# 骨骼姿态要等 Skeleton3D 更新一帧后才生效，所以逐帧推进
	_f += 1
	if _f < 4:
		return false
	if _target >= TARGETS.size():
		return true
	var spec: Array = TARGETS[_target]
	if _stage == 0:
		if _ap.has_animation(String(spec[1])):
			_ap.play(String(spec[1]))
			_ap.seek(float(spec[2]), true)
			_ap.pause()
		_stage = 1
		_wait = 4
		return false
	_wait -= 1
	if _wait > 0:
		return false
	_solve(spec)
	_stage = 0
	_target += 1
	return false


func _solve(spec: Array) -> void:
	var forward := Vector3(0, 0, -1)
	var up := Vector3(0, 1, 0)
	var b := Basis(up.cross(forward).normalized(), up, forward)
	var node_name := String(spec[0])
	var parent := _rig.find_child(node_name, true, false) as Node3D
	if parent == null:
		print("MISSING ", node_name)
		return
	var pb := parent.global_transform.basis.orthonormalized()
	var r := pb.inverse() * b
	print("%s clip=%s t=%.2f" % [node_name, spec[1], spec[2]])
	print("   euler_deg=%s" % str(r.get_euler() * 180.0 / PI))
	print("   global_pos=%s" % str(parent.global_position))


func _init() -> void:
	_flip = Node3D.new()
	_flip.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)
	get_root().add_child(_flip)

	_rig = (load(SCENE) as PackedScene).instantiate() as Node3D
	_rig.scale = Vector3.ONE * VISUAL_SCALE
	_flip.add_child(_rig)
	_ap = _rig.find_child("AnimationPlayer", true, false) as AnimationPlayer

	# 姿态逐帧推进放在 _process 里（_init 阶段骨骼挂点还没更新）


