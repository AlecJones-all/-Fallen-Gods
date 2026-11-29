extends SceneTree
## 第 8 关 P0 验收探针：地面碰撞是否连续。
##
## 用法: godot --path . --script res://tools/gland_sea_probe.gd
##
## 沿三条纵线（中轴、x=±8）从落潮石阶一路打到礁台海端，每 0.5 m 向下打一条射线：
##   1. 打不到地面 = 有洞（玩家会掉下去）
##   2. 相邻两点高差 > 0.3 m = 有坎（CharacterBody3D 爬不上去）
## 只用物理查询，不依赖敌人寻路，几秒就能跑完。

const SCENE := "res://scenes/levels/gland_sea.tscn"
const Z_FROM := 58.0
const Z_TO := -29.0
const STEP := 0.5
const MAX_STEP := 0.30

var _scene: Node3D
var _frames := 0


func _initialize() -> void:
	var packed := load(SCENE) as PackedScene
	_scene = packed.instantiate() as Node3D
	get_root().add_child(_scene)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 4:
		return false
	var space := _scene.get_world_3d().direct_space_state
	var fails := 0
	# x=±8 只查到 z=−14：礁台从 10 m 半宽收到 6.6 m，再往外本来就是水面，
	# 那里打不到地面不算缺陷。
	for lane: Vector2 in [Vector2(0.0, Z_TO), Vector2(-5.0, Z_TO), Vector2(5.0, Z_TO),
			Vector2(-8.0, -14.0), Vector2(8.0, -14.0)]:
		var prev := -999.0
		var worst := 0.0
		var worst_z := 0.0
		var misses := 0
		var z := Z_FROM
		while z >= lane.y:
			var from := Vector3(lane.x, 12.0, z)
			var to := Vector3(lane.x, -6.0, z)
			var query := PhysicsRayQueryParameters3D.create(from, to)
			query.collision_mask = 1
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				misses += 1
				prev = -999.0
			else:
				var y: float = hit.position.y
				if prev > -900.0 and absf(y - prev) > worst:
					worst = absf(y - prev)
					worst_z = z
				prev = y
			z -= STEP
		var verdict := "OK"
		if misses > 0 or worst > MAX_STEP:
			verdict = "FAIL"
			fails += 1
		print("LANE x=%5.1f  misses=%2d  max_step=%.3f m @ z=%.1f  %s" % [
			lane.x, misses, worst, worst_z, verdict])
	print("GLAND SEA PROBE ", "FAIL" if fails > 0 else "OK")
	quit()
	return true
