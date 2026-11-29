extends SceneTree
## 第 13 关性能基线：站在法庭（最重的机位），统计 10 s 的 FPS、三角面与 draw call。
##
## 用法: godot --path . --resolution 1600x900 --script res://tools/empty_seat_fps.gd

const SCENE := "res://scenes/levels/empty_seat.tscn"

var _scene: Node3D
var _frames := 0
var _elapsed := 0.0
var _fps: Array[float] = []
var _tris: Array[float] = []
var _draws: Array[float] = []


func _initialize() -> void:
	_scene = (load(SCENE) as PackedScene).instantiate() as Node3D
	get_root().add_child(_scene)
	var player := _scene.get_node_or_null("Player") as Node3D
	if player != null:
		player.global_position = Vector3(0, -0.72, 0.0)
	print("FPS viewport=", get_root().get_visible_rect().size)


func _process(delta: float) -> bool:
	_frames += 1
	_elapsed += delta
	if _elapsed > 2.0:
		_fps.append(Engine.get_frames_per_second())
		_tris.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		_draws.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	if _elapsed > 12.0:
		print("FPS avg=%.1f min=%.1f | tris avg=%.1fK max=%.1fK | draws avg=%.0f max=%.0f | samples=%d" % [
			_avg(_fps), _min(_fps), _avg(_tris) / 1000.0, _max(_tris) / 1000.0,
			_avg(_draws), _max(_draws), _fps.size()])
		quit()
		return true
	return false


func _avg(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for v in values:
		total += v
	return total / float(values.size())


func _min(values: Array[float]) -> float:
	var best := 999999.0
	for v in values:
		best = minf(best, v)
	return best if not values.is_empty() else 0.0


func _max(values: Array[float]) -> float:
	var best := 0.0
	for v in values:
		best = maxf(best, v)
	return best
