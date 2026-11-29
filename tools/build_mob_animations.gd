extends SceneTree
## Retarget the combat rig's motions in rest space, preserving each mob's limb lengths.
const OUTFIT := "res://scenes/enemies/appearances/"
const ArcherSkin := preload("res://tools/archer_skin.gd")
const DONOR := "res://scenes/player/rogue_knight_v2.tscn"
const SOURCES := {"grunt":"教会近战兵", "shooter":"骷髅弓手", "brute":"重装处刑兵"}

func _initialize() -> void:
	var donor := (load(DONOR) as PackedScene).instantiate()
	var animator := donor.get_node("AnimationPlayer") as AnimationPlayer
	var source := donor.get_node("Skeleton3D") as Skeleton3D
	var result := OK
	for role: String in SOURCES:
		var model := (load("res://art/characters/%s/%s.glb" % [SOURCES[role], SOURCES[role]]) as PackedScene).instantiate()
		if role == "shooter":
			var fitted := ArcherSkin.new().build(model,source)
			model.free()
			model = fitted
			var body := PackedScene.new()
			result = body.pack(model)
			if result == OK:
				result = ResourceSaver.save(body,OUTFIT+"shooter_body.scn",ResourceSaver.FLAG_COMPRESS)
			if result != OK:
				model.free()
				break
		var target := model.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
		var player := model.find_children("*","AnimationPlayer",true,false)[0] as AnimationPlayer
		var parent := player.get_node(player.root_node)
		var target_path := parent.get_path_to(target)
		var map := {"idle":"idle", "walk":"walk", "run":"run", "attack":"attack_blade", "hit":"hit", "death":"death"}
		if role == "shooter":
			map["idle"] = "aim_xbow"
			map["walk"] = "aim_walk"
			map["attack"] = "fire_xbow"
		elif role == "brute":
			map["attack"] = "attack_axe"
		var lib := AnimationLibrary.new()
		for clip: String in map:
			var anim := _retarget(animator.get_animation(map[clip]), source, target, target_path, role, clip)
			anim.loop_mode = Animation.LOOP_LINEAR if clip in ["idle","walk","run"] else Animation.LOOP_NONE
			if role == "shooter":
				ArcherSkin.apply_bow_pose(anim,clip,target_path)
			lib.add_animation(clip, anim)
		result = ResourceSaver.save(lib, OUTFIT + role + "_motion.res", ResourceSaver.FLAG_COMPRESS)
		model.free()
		if result != OK:
			break
	donor.free()
	quit(result)

func _basis_to_world(node: Node3D) -> Basis:
	var transform := node.basis
	var ancestor := node.get_parent() as Node3D
	while ancestor:
		transform = ancestor.basis * transform
		ancestor = ancestor.get_parent() as Node3D
	return transform

func _retarget(original: Animation, source: Skeleton3D, target: Skeleton3D, target_path: NodePath, role: String, clip: String) -> Animation:
	var animation := Animation.new()
	animation.length = original.length
	var source_world := _basis_to_world(source)
	var target_world := _basis_to_world(target)
	for track in original.get_track_count():
		var joint := String(original.track_get_path(track)).get_slice(":",1)
		var src := source.find_bone(joint)
		var dst := target.find_bone(joint)
		if src < 0 or dst < 0:
			continue
		var kind := original.track_get_type(track)
		if kind != Animation.TYPE_ROTATION_3D and not (kind == Animation.TYPE_POSITION_3D and joint == "Hips"):
			continue
		var new_track := animation.add_track(kind)
		animation.track_set_path(new_track, NodePath("%s:%s" % [target_path,joint]))
		var src_rest := source.get_bone_rest(src)
		var dst_rest := target.get_bone_rest(dst)
		var from_basis := (source_world * source.get_bone_global_rest(src).basis).orthonormalized()
		var to_basis := (target_world * target.get_bone_global_rest(dst).basis).orthonormalized()
		var correction := (to_basis.inverse() * from_basis).get_rotation_quaternion()
		var pelvis_ratio := (target_world * target.get_bone_global_rest(dst).origin).length() / maxf((source_world * source.get_bone_global_rest(src).origin).length(),0.01)
		for key in original.track_get_key_count(track):
			var time := original.track_get_key_time(track,key)
			if kind == Animation.TYPE_ROTATION_3D:
				var rotation: Quaternion = original.track_get_key_value(track,key)
				var local_delta := src_rest.basis.get_rotation_quaternion().inverse() * rotation
				if role != "shooter" and clip in ["idle","walk","run"] and (joint.ends_with("Arm") or joint.ends_with("Hand")):
					var amount := 0.48 if role == "grunt" else 0.65
					local_delta = Quaternion.IDENTITY.slerp(local_delta,amount)
				var fitted := dst_rest.basis.get_rotation_quaternion() * correction * local_delta * correction.inverse()
				animation.rotation_track_insert_key(new_track,time,fitted.normalized())
			else:
				var displacement: Vector3 = original.track_get_key_value(track,key) - src_rest.origin
				var parent := target.get_bone_parent(dst)
				var dst_parent := target_world if parent < 0 else target_world * target.get_bone_global_rest(parent).basis
				var translation := dst_rest.origin + dst_parent.inverse() * (source_world * displacement) * pelvis_ratio
				animation.position_track_insert_key(new_track,time,translation)
	return animation
