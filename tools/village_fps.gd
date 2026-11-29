extends SceneTree
## 第 1 关性能基线：实机取景（关卡自带相机）跑 10 s，统计 FPS 与图元数量。
## 用法: godot --path . --resolution 1280x720 --script res://tools/village_fps.gd -- [玩家Z]
## 默认站在焦街 z=8（物件最密的一段），给第二个参数可换机位。

const SCENE := "res://scenes/levels/burning_village.tscn"

var _scene: Node
var _frame := 0
var _time := 0.0
var _samples: Array[float] = []
var _z := 8.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		_z = float(args[0])
	_scene = (load(SCENE) as PackedScene).instantiate()
	get_root().add_child(_scene)
	print("FPS viewport=", get_root().get_visible_rect().size)


func _process(delta: float) -> bool:
	_frame += 1
	_time += delta
	if _frame == 4:
		var player := _scene.get_node_or_null("Player") as Node3D
		var rig := _scene.get_node_or_null("CameraRig") as Node3D
		_scene.set("_wave", 3)
		if player != null:
			player.global_position = Vector3(0.0, 0.06, _z)
		if rig != null and player != null:
			rig.global_position = player.global_position + Vector3(0.0, 1.0, 0.0)
			if rig.has_method("snap_to_target"):
				rig.call("snap_to_target")
	if _time > 1.5:
		_samples.append(Engine.get_frames_per_second())
	if _time > 10.0:
		var total := 0.0
		var worst := 9999.0
		for s: float in _samples:
			total += s
			worst = minf(worst, s)
		print("FPS avg=%.1f min=%.1f samples=%d primitives=%d draw_calls=%d" % [
			total / float(maxi(_samples.size(), 1)), worst, _samples.size(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		quit()
		return true
	return false
