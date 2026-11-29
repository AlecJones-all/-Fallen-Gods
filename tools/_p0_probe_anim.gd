extends SceneTree
# 异形绑定验证探针 v2：挂树后实播动画，采样骨骼位移 + 动画轨道数据抽查
# 用法: godot --headless --path . --script res://tools/_p0_probe_anim.gd  (PROBE_GLB 可覆盖目标)

var _doc: GLTFDocument
var _state: GLTFState
var _root: Node
var _step := 0

func _init() -> void:
	var path := OS.get_environment("PROBE_GLB")
	if path.is_empty():
		path = "C:/Users/zhiyuan/AppData/Local/Temp/p0_tools/heart_rig_final.glb"
	_doc = GLTFDocument.new()
	_state = GLTFState.new()
	var err := _doc.append_from_file(path, _state)
	if err != OK:
		print("[FAIL] parse err=", err)
		quit(1)
		return
	_root = _doc.generate_scene(_state)
	process_frame.connect(_tick)
	_step = 0

func _tick() -> void:
	_step += 1
	if _step == 1:
		root.add_child(_root)
		return
	if _step == 2:
		var skel: Skeleton3D = _find(_root, "Skeleton3D") as Skeleton3D
		var ap: AnimationPlayer = _find(_root, "AnimationPlayer") as AnimationPlayer
		if skel == null:
			print("[FAIL] no Skeleton3D")
			quit(1)
			return
		print("bones=", skel.get_bone_count())
		var mi := _find(_root, "MeshInstance3D") as MeshInstance3D
		if mi:
			print("rest_mesh_aabb=", mi.get_aabb())
		if ap == null:
			print("[WARN] 无 AnimationPlayer（仅骨架验证）")
			quit(0)
			return
		print("anim_list=", ap.get_animation_list())
		var anim_name := ap.get_animation_list()[0]
		var a := ap.get_animation(anim_name)
		# 轨道数据抽查（不经播放，直接插值采样）
		for t in a.get_track_count():
			var tp := str(a.track_get_path(t))
			if tp.contains("Hips") and a.track_get_type(t) == Animation.TYPE_POSITION_3D:
				var v0: Vector3 = a.position_track_interpolate(t, 0.0)
				var v1: Vector3 = a.position_track_interpolate(t, a.length * 0.5)
				print("Hips轨道 y: t0=", v0.y, " tmid=", v1.y, " Δ=", snappedf(absf(v1.y - v0.y), 0.0001))
		var hips := skel.find_bone("Hips")
		var head := skel.find_bone("Head")
		var p0 := skel.get_bone_global_pose(hips)
		var h0 := skel.get_bone_global_pose(head)
		ap.play(anim_name)
		ap.advance(a.length * 0.5)
		var p1 := skel.get_bone_global_pose(hips)
		var h1 := skel.get_bone_global_pose(head)
		print("实播 hips 位移=", snappedf(p0.origin.distance_to(p1.origin), 0.0001), "m  head 位移=", snappedf(h0.origin.distance_to(h1.origin), 0.0001), "m")
		print("[OK] probe done")
		quit(0)

func _find(n: Node, klass: String) -> Node:
	if n.get_class() == klass:
		return n
	for c in n.get_children():
		var r := _find(c, klass)
		if r:
			return r
	return null
