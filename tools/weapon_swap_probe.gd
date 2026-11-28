extends Node
## 武器换装验收：三把武器能否切换、显隐是否正确、弩口是否从弩口出膛。
##
## 用法: godot --path . --resolution 900x700 --script res://tools/weapon_swap_probe.gd
##
## 用法: godot --path . res://tools/weapon_swap_probe.tscn
## （必须走场景方式，--script 模式下 autoload 不注册，player.gd 编译不过）

var _player: Node3D
var _f := 0
var _step := 0
var _fails: Array[String] = []


func _ready() -> void:
	_player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as Node3D
	add_child(_player)


func _process(_d: float) -> void:
	_f += 1
	if _f < 6:
		return
	if _step >= 3:
		_report()
		set_process(false)
		get_tree().quit()

	var want: String = ["SwordPivot", "Crossbow", "Axe"][_step]
	_player.call("select_weapon", _step)
	_step += 1

	var sword := _player.find_child("SwordPivot", true, false) as Node3D
	var xbow := _player.find_child("Crossbow", true, false) as Node3D
	var axe := _player.find_child("Axe", true, false) as Node3D
	var got := {"SwordPivot": sword.visible, "Crossbow": xbow.visible, "Axe": axe.visible}
	for key in got:
		var expect: bool = key == want
		if bool(got[key]) != expect:
			_fails.append("step%d %s visible=%s expect=%s" % [_step, key, got[key], expect])
	print("step %d weapon=%s  剑=%s 弩=%s 斧=%s" % [_step, want, got["SwordPivot"], got["Crossbow"], got["Axe"]])


func _report() -> void:
	# 弩口：aim_xbow 姿态下，Muzzle 应指向角色前方（-Z），且离弩身不远
	var muzzle := _player.find_child("Muzzle", true, false) as Node3D
	if muzzle == null:
		_fails.append("Muzzle missing")
	else:
		var fwd := -_player.global_transform.basis.z
		var d := muzzle.global_position - _player.global_position
		d.y = 0.0
		var dist := muzzle.global_position.distance_to(_player.global_position)
		print("muzzle 距角色原点=%.2fm  world=%s" % [dist, str(muzzle.global_position)])
		# 弩身轴线：模型自身 +Z 与角色前方的夹角
		var model := _player.find_child("Crossbow", true, false).find_child("Model", true, false) as Node3D
		if model != null:
			for c in model.get_children():
				var mi := c as MeshInstance3D
				if mi != null and mi.mesh != null:
					var axis: Vector3 = mi.global_transform.basis.z.normalized()
					print("弩身轴线与前方夹角=%.1f°" % rad_to_deg(fwd.angle_to(axis)))
					var box: AABB = mi.global_transform * mi.get_aabb()
					var front := box.position + Vector3(0, 0, box.size.z) if axis.z < 0 else box.position
					print("muzzle 到包围盒前缘距离=%.3fm" % muzzle.global_position.distance_to(Vector3(box.get_center().x, muzzle.global_position.y, box.position.z)))

	for nm in ["SwordPivot/Sword", "Crossbow/Model", "Axe/Model"]:
		var holder := _player.find_child(nm.split("/")[0], true, false) as Node3D
		var child := holder.get_node_or_null(nm.split("/")[1]) as Node3D
		if child == null:
			_fails.append(nm + " missing")
			continue
		var model := child.get_node_or_null("Model") as Node3D
		print("%-20s 装载=%s" % [nm, "OK" if model != null else "未载入"])

	print("FAILS=", _fails.size())
	for f in _fails:
		print("  ! ", f)
