extends SceneTree
## Bake the approved Asher mesh onto the shared combat rig, keeping the animation
## library and calibrated equipment sockets. Run headless from the project root.
const TEMPLATE := "res://scenes/player/rogue_knight_v2.tscn"
const SOURCE := "res://art/characters/阿舍尔/阿舍尔-游戏候选.glb"
const OUTPUT := "res://scenes/player/asher.scn"
const Glb := preload("res://scripts/art/glb_scene.gd")

# Anatomical pivots measured on the 1.90 m mesh (+Z forward, arms at the sides).
const CENTER := {"root":Vector3.ZERO, "Hips":Vector3(0,0.96,-0.012),
	"Spine":Vector3(0,1.12,-0.012), "Spine1":Vector3(0,1.29,-0.015),
	"Spine2":Vector3(0,1.47,-0.02), "Neck":Vector3(0,1.61,0),
	"Head":Vector3(0,1.67,0)}
const SIDE := {"Shoulder":Vector3(0.076,1.50,-0.022), "Arm":Vector3(0.212,1.49,-0.022),
	"ForeArm":Vector3(0.303,1.235,-0.025), "Hand":Vector3(0.339,0.995,0.018),
	"UpLeg":Vector3(0.119,0.94,-0.015), "Leg":Vector3(0.165,0.51,0.014),
	"Foot":Vector3(0.183,0.145,-0.031), "ToeBase":Vector3(0.19,0.044,0.115)}

var binds := {}
var lines := []
var bones: Skeleton3D

func _initialize() -> void:
	var rig := (load(TEMPLATE) as PackedScene).instantiate()
	rig.name = "Asher"
	bones = rig.get_node("Skeleton3D")
	for child in bones.get_children():
		if child is MeshInstance3D:
			child.free()
	var skin := _fit_skeleton()
	var source := Glb.load_node(SOURCE)
	if source == null:
		quit(1)
		return
	for item in source.find_children("*","MeshInstance3D",true,false):
		var mesh_node := item as MeshInstance3D
		var model_transform := Transform3D.IDENTITY
		var node: Node3D = mesh_node
		while node:
			model_transform = node.transform * model_transform
			node = node.get_parent() as Node3D
		var mesh := ArrayMesh.new()
		for surf in mesh_node.mesh.get_surface_count():
			var arrays := mesh_node.mesh.surface_get_arrays(surf)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var ids := PackedInt32Array()
			var weights := PackedFloat32Array()
			for i in vertices.size():
				vertices[i] = model_transform * vertices[i]
				normals[i] = (model_transform.basis.inverse().transposed()*normals[i]).normalized()
			var neighbours := _neighbours(vertices, arrays[Mesh.ARRAY_INDEX])
			var arm_region := _separate_sleeves(vertices, neighbours)
			for i in vertices.size():
				_weights(vertices[i], arm_region[i], ids, weights)
			for pass_index in 5:
				_smooth_weights(ids, weights, neighbours)
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_BONES] = ids
			arrays[Mesh.ARRAY_WEIGHTS] = weights
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(surf,_game_material(mesh_node.get_active_material(surf)))
		var body := MeshInstance3D.new()
		body.name = "AsherBody"
		body.mesh = mesh
		bones.add_child(body)
		body.skeleton = NodePath("..")
		body.skin = skin
		body.owner = rig
	source.free()
	for socket in ["SwordPivot","AxePivot","XbowPivot"]:
		var pivot := rig.find_child(socket,true,false) as Node3D
		pivot.scale *= 0.84320982
	# Only the pelvis has position keys. Shift their origin to the new rest hip.
	var animator := rig.get_node("AnimationPlayer") as AnimationPlayer
	for clip in animator.get_animation_list():
		var anim := animator.get_animation(clip)
		for track in anim.get_track_count():
			if anim.track_get_type(track) == Animation.TYPE_POSITION_3D and str(anim.track_get_path(track)).ends_with(":Hips"):
				for k in anim.track_get_key_count(track):
					anim.track_set_key_value(track,k,anim.track_get_key_value(track,k)+CENTER.Hips-Vector3(0,1,0.02))
	for clip in [&"idle", &"walk", &"run", &"strafe"]:
		_upright_locomotion(animator.get_animation(clip), clip)
	var scene := PackedScene.new()
	var err := scene.pack(rig)
	if err == OK:
		err = ResourceSaver.save(scene,OUTPUT,ResourceSaver.FLAG_COMPRESS)
	rig.free()
	print("Asher bake: ",error_string(err))
	quit(err)

# The donor's sword stance bends at the waist and counter-rotates the neck.
# Reduce that pitch together while preserving the original stride, twist and sway.
func _upright_locomotion(animation: Animation, clip: StringName) -> void:
	for track in animation.get_track_count():
		if animation.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var joint := str(animation.track_get_path(track)).get_slice(":", 1)
		if joint not in ["Spine", "Spine1", "Spine2", "Neck", "Head"]:
			continue
		for key in animation.track_get_key_count(track):
			var original: Quaternion = animation.track_get_key_value(track, key)
			var angles := original.get_euler()
			angles.x *= 0.20
			if joint == "Spine" and clip in [&"run", &"strafe"]:
				angles.x -= deg_to_rad(9.0)
			animation.track_set_key_value(track, key, Quaternion.from_euler(angles))

# Embed game-sized PBR maps so the packed scene is self-contained on export.
func _game_material(source: BaseMaterial3D) -> Material:
	var game := source.duplicate() as BaseMaterial3D
	var cache := {}
	for slot in [BaseMaterial3D.TEXTURE_ALBEDO, BaseMaterial3D.TEXTURE_NORMAL, BaseMaterial3D.TEXTURE_METALLIC, BaseMaterial3D.TEXTURE_ROUGHNESS, BaseMaterial3D.TEXTURE_AMBIENT_OCCLUSION]:
		var tex := source.get_texture(slot)
		if tex == null:
			continue
		if not cache.has(tex):
			var pixels := tex.get_image()
			if pixels.is_compressed():
				pixels.decompress()
			if maxi(pixels.get_width(),pixels.get_height())>2048:
				var scale_factor := 2048.0/maxi(pixels.get_width(),pixels.get_height())
				pixels.resize(roundi(pixels.get_width()*scale_factor),roundi(pixels.get_height()*scale_factor),Image.INTERPOLATE_LANCZOS)
			pixels.generate_mipmaps(slot == BaseMaterial3D.TEXTURE_NORMAL)
			var packed := PortableCompressedTexture2D.new()
			packed.set_keep_compressed_buffer(true)
			packed.create_from_image(pixels,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY,slot==BaseMaterial3D.TEXTURE_NORMAL,0.92)
			cache[tex] = packed
		game.set_texture(slot,cache[tex])
	return game

func _fit_skeleton() -> Skin:
	var neutral := CENTER.duplicate()
	for label: String in CENTER:
		binds[label] = Transform3D(Basis.IDENTITY,CENTER[label])
	for side: String in ["Left","Right"]:
		var sign_x := 1.0 if side=="Left" else -1.0
		for base: String in SIDE:
			var pos: Vector3 = SIDE[base]*Vector3(sign_x,1,1)
			var label := side+base
			neutral[label] = pos
			binds[label] = Transform3D(Basis.IDENTITY,pos)
		var anchor: Vector3 = neutral[side+"Arm"]
		for segment: Array in [["Arm","ForeArm"],["ForeArm","Hand"],["Hand","Fingers"]]:
			var label := side+str(segment[0])
			var pivot: Vector3 = binds[label].origin
			var end := Vector3(0.365*sign_x,0.86,0.065) if segment[1]=="Fingers" else Vector3(binds[side+str(segment[1])].origin)
			var basis := Basis(Quaternion(Vector3(sign_x,0,0),(end-pivot).normalized()))
			binds[label] = Transform3D(basis,pivot)
			neutral[label] = anchor
			anchor += Vector3(sign_x*pivot.distance_to(end),0,0)
			_segment(label,pivot,end,false)
		for pair: Array in [["UpLeg","Leg"],["Leg","Foot"],["Foot","ToeBase"]]:
			_segment(side+str(pair[0]),binds[side+str(pair[0])].origin,binds[side+str(pair[1])].origin,false)
		var toe: Vector3 = binds[side+"ToeBase"].origin
		_segment(side+"ToeBase",toe,toe+Vector3(0,0,0.06),false)
		_segment(side+"Shoulder",binds[side+"Shoulder"].origin,binds[side+"Arm"].origin,true)
	for pair: Array in [["Hips","Spine"],["Spine","Spine1"],["Spine1","Spine2"],["Spine2","Neck"],["Neck","Head"]]:
		_segment(pair[0],CENTER[pair[0]],CENTER[pair[1]],true)
	_segment("Head",CENTER.Head,Vector3(0,1.89,0.015),true)
	neutral["socket_weapon.R"] = Vector3(neutral.RightHand) + Vector3(-0.071,0,0)
	var skin := Skin.new()
	for i in bones.get_bone_count():
		var label := str(bones.get_bone_name(i))
		if neutral.has(label):
			var parent := bones.get_bone_parent(i)
			var origin := Vector3.ZERO if parent<0 else Vector3(neutral[str(bones.get_bone_name(parent))])
			bones.set_bone_rest(i,Transform3D(Basis.IDENTITY,neutral[label]-origin))
		bones.reset_bone_pose(i)
		var bind: Transform3D = binds.get(label,bones.get_bone_global_rest(i))
		skin.add_named_bind(label,bind.affine_inverse())
	return skin

func _segment(label: String, a: Vector3, b: Vector3, central: bool) -> void:
	lines.append([bones.find_bone(label),a,b,central,label])

# Weld UV seams for topology queries without changing the rendered vertices.
func _neighbours(points: PackedVector3Array, indices: PackedInt32Array) -> Array:
	var result := []
	var shared := {}
	for i in points.size():
		result.append({})
		var key := Vector3i((points[i]*100000).round())
		if shared.has(key):
			result[i][shared[key]] = true
			result[shared[key]][i] = true
		else:
			shared[key] = i
	for tri in range(0,indices.size(),3):
		for corner in 3:
			var a := indices[tri+corner]
			var b := indices[tri+(corner+1)%3]
			result[a][b] = true
			result[b][a] = true
	return result

# Below the armpits each sleeve and its hand form a separate connected island.
# Cloth winding around the torso must not stretch across to the weapon hand.
func _separate_sleeves(points: PackedVector3Array, graph: Array) -> PackedByteArray:
	var visited := PackedByteArray()
	var result := PackedByteArray()
	visited.resize(points.size())
	result.resize(points.size())
	for i in points.size():
		var p := points[i]
		if p.y>=1.32:
			result[i] = int(p.y<1.54 and absf(p.x)>lerpf(0.26,0.19,clampf((p.y-1.32)/0.21,0,1)))
			continue
		if visited[i]:
			continue
		var queue: Array[int] = [i]
		visited[i] = 1
		var mean_x := 0.0
		var k := 0
		while k < queue.size():
			var v := queue[k]
			k+=1
			mean_x += points[v].x
			for n: int in graph[v]:
				if not visited[n] and points[n].y<1.32:
					visited[n] = 1
					queue.append(n)
		if absf(mean_x/queue.size())>0.275:
			for v in queue:
				result[v] = 1
	return result

func _smooth_weights(ids: PackedInt32Array, weights: PackedFloat32Array, graph: Array) -> void:
	var old_ids := ids.duplicate()
	var old_weights := weights.duplicate()
	for v in graph.size():
		var scores := {}
		var neighbours: Dictionary = graph[v]
		for n: int in neighbours:
			for j in 4:
				var id := old_ids[n*4+j]
				scores[id] = scores.get(id,0.0) + old_weights[n*4+j]/neighbours.size()
		for j in 4:
			var id := old_ids[v*4+j]
			scores[id] = scores.get(id,0.0)+old_weights[v*4+j]
		var sorted := scores.keys()
		sorted.sort_custom(func(a,b): return scores[a]>scores[b])
		var total := 0.0
		for j in 4:
			var id: int = sorted[j] if j<sorted.size() else 0
			ids[v*4+j] = id
			weights[v*4+j] = scores[id] if j<sorted.size() else 0.0
			total += weights[v*4+j]
		for j in 4:
			weights[v*4+j] /= total

func _weights(p: Vector3, is_arm: bool, ids: PackedInt32Array, weights: PackedFloat32Array) -> void:
	var best: Array = []
	for line: Array in lines:
		var name_: String = line[4]
		var arm := name_.ends_with("Arm") or name_.ends_with("Hand")
		if (arm and not is_arm and p.y<1.44) or (not arm and is_arm and p.y<1.40):
			continue
		if name_.begins_with("Left") and p.x<0 or name_.begins_with("Right") and p.x>0:
			continue
		var point := Geometry3D.get_closest_point_to_segment(p,line[1],line[2])
		var d := p - point
		if line[3]:
			d.x *= 0.64
			d.z *= 0.68
		best.append([d.length_squared(),line[0]])
	best.sort()
	var total := 0.0
	var scores := PackedFloat32Array()
	for i in 4:
		var score := exp(-(best[i][0]-best[0][0])/0.0038) if i<best.size() else 0.0
		ids.append(best[i][1] if i<best.size() else 0)
		scores.append(score)
		total += score
	for score in scores:
		weights.append(score/total)

