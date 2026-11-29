extends RefCounted
## Assemble the archer's separate bones, armour, quiver and bow as rigid skinned
## parts. The imported automatic weights bind pieces of the bow to the torso.
const CENTER := {"Hips":Vector3(0,0.95,0), "Spine":Vector3(0,1.08,0), "Spine1":Vector3(0,1.23,0),
	"Spine2":Vector3(0,1.38,0), "Neck":Vector3(0,1.47,0), "Head":Vector3(0,1.55,0)}
const LIMBS := {"Shoulder":Vector3(0.085,1.44,0), "Arm":Vector3(0.225,1.43,0),
	"ForeArm":Vector3(0.486,1.23,0), "Hand":Vector3(0.763,1.01,0.015),
	"UpLeg":Vector3(0.115,0.92,0), "Leg":Vector3(0.158,0.51,0), "Foot":Vector3(0.19,0.19,-0.035),
	"ToeBase":Vector3(0.19,0.048,0.09)}
var slots := {}
var skin := Skin.new()

func build(imported: Node3D, donor: Skeleton3D) -> Node3D:
	var root := Node3D.new()
	root.name = "SkeletonArcher"
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	root.add_child(skeleton)
	skeleton.owner = root
	var pivots := CENTER.duplicate()
	var neutral := CENTER.duplicate()
	var axes := {}
	for side: String in ["Left","Right"]:
		var sign_x := 1.0 if side == "Left" else -1.0
		for joint: String in LIMBS:
			pivots[side+joint] = LIMBS[joint] * Vector3(sign_x,1,1)
			neutral[side+joint] = pivots[side+joint]
		for pair: Array in [["Arm","ForeArm"],["ForeArm","Hand"]]:
			var a := side + String(pair[0])
			var b := side + String(pair[1])
			var delta: Vector3 = pivots[b]-pivots[a]
			axes[a] = Basis(Quaternion(Vector3(sign_x,0,0),delta.normalized()))
			neutral[b] = neutral[a] + Vector3(sign_x*delta.length(),0,0)
		axes[side+"Hand"] = axes[side+"ForeArm"]
	var poses: Array[Vector3] = []
	for i in donor.get_bone_count():
		var joint := donor.get_bone_name(i)
		var parent := donor.get_bone_parent(i)
		var parent_pos := Vector3.ZERO if parent < 0 else poses[parent]
		var rest: Vector3 = neutral.get(String(joint),parent_pos)
		skeleton.add_bone(joint)
		if parent >= 0:
			skeleton.set_bone_parent(i,parent)
		skeleton.set_bone_rest(i,Transform3D(Basis.IDENTITY,rest-parent_pos))
		skeleton.reset_bone_pose(i)
		poses.append(rest)
		slots[String(joint)] = i
		var bind := Transform3D(axes.get(String(joint),Basis.IDENTITY),pivots.get(String(joint),rest))
		skin.add_named_bind(joint,bind.affine_inverse())
	for source in imported.find_children("*","MeshInstance3D",true,false):
		var body := MeshInstance3D.new()
		body.name = source.name
		body.mesh = _rebind(source)
		skeleton.add_child(body)
		body.owner = root
		body.skin = skin
		body.skeleton = NodePath("..")
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	root.add_child(player)
	player.owner = root
	return root

func _rebind(source: MeshInstance3D) -> ArrayMesh:
	var sk := source.get_node(source.skeleton) as Skeleton3D
	var world := Transform3D.IDENTITY
	var n := source as Node3D
	while n:
		world = n.transform * world
		n = n.get_parent() as Node3D
	var binds: Array[Transform3D] = []
	for i in source.skin.get_bind_count():
		var bone := source.skin.get_bind_bone(i)
		if bone < 0:
			bone = sk.find_bone(source.skin.get_bind_name(i))
		binds.append(world * sk.get_bone_global_rest(bone) * source.skin.get_bind_pose(i))
	var mesh := ArrayMesh.new()
	for surface in source.mesh.get_surface_count():
		var a := source.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var tangents: PackedFloat32Array = a[Mesh.ARRAY_TANGENT] if a[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
		var ids: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		@warning_ignore("integer_division")
		var step := weights.size()/points.size()
		for i in points.size():
			var pos := Vector3.ZERO
			var normal := Vector3.ZERO
			var tangent := Vector3.ZERO
			for j in step:
				var w := weights[i*step+j]
				if w <= 0.0: continue
				var bind := binds[ids[i*step+j]]
				pos += (bind*points[i])*w
				normal += (bind.basis.inverse().transposed()*normals[i])*w
				if not tangents.is_empty():
					tangent += (bind.basis*Vector3(tangents[i*4],tangents[i*4+1],tangents[i*4+2]))*w
			points[i] = pos
			normals[i] = normal.normalized()
			if not tangents.is_empty():
				tangent = tangent.normalized()
				for ax in 3: tangents[i*4+ax] = tangent[ax]
		var joints := _part_joints(points,a[Mesh.ARRAY_INDEX])
		ids.resize(points.size()*4)
		weights.resize(ids.size())
		ids.fill(0)
		weights.fill(0.0)
		for i in points.size():
			ids[i*4] = slots[joints[i]]
			weights[i*4] = 1.0
		a[Mesh.ARRAY_VERTEX] = points
		a[Mesh.ARRAY_NORMAL] = normals
		if not tangents.is_empty(): a[Mesh.ARRAY_TANGENT] = tangents
		a[Mesh.ARRAY_BONES] = ids
		a[Mesh.ARRAY_WEIGHTS] = weights
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		mesh.surface_set_material(surface,source.get_active_material(surface))
	return mesh

func _part_joints(points: PackedVector3Array, indices: PackedInt32Array) -> PackedStringArray:
	var neighbours := {}
	var corners: Array[Vector3i] = []
	for p in points:
		var key := Vector3i((p*1000).round())
		corners.append(key)
		neighbours[key] = []
	for i in range(0,indices.size(),3):
		for j in 3:
			var a := corners[indices[i+j]]
			var b := corners[indices[i+(j+1)%3]]
			neighbours[a].append(b)
			neighbours[b].append(a)
	var members := {}
	var joints := PackedStringArray()
	for first: Vector3i in corners:
		if members.has(first): continue
		var part := joints.size()
		var box := AABB(Vector3(first)/1000.0,Vector3.ZERO)
		var stack := [first]
		members[first] = part
		while not stack.is_empty():
			var key: Vector3i = stack.pop_back()
			box = box.expand(Vector3(key)/1000.0)
			for next in neighbours[key]:
				if not members.has(next):
					members[next] = part
					stack.push_back(next)
		joints.append(_joint_for_part(box))
	var result := PackedStringArray()
	for c in corners: result.append(joints[members[c]])
	return result

func _joint_for_part(box: AABB) -> String:
	var p := box.get_center()
	var side := "Left" if p.x > 0.0 else "Right"
	var x := absf(p.x)
	# Back-mounted fletching and straps move with the ribs.
	if p.z < -0.10 and p.y > 1.2 and x < 0.35: return "Spine2"
	# The held arrow, string and bow tips stay rigid in the appropriate hand.
	if x > 0.72 or (x > 0.55 and (absf(p.z)>0.35 or box.size.z>0.8)): return side+"Hand"
	if p.y < 0.25: return side+"Foot"
	if p.y < 0.55: return side+"Leg"
	if box.size.x > 0.40 and p.y < 1.04: return "Hips"
	if p.y < 0.85: return side+"UpLeg"
	if x > 0.46: return side+"ForeArm"
	if x > 0.27 and p.y > 1.15: return side+"Arm"
	if x > 0.17 and p.y > 1.37: return side+"Shoulder"
	if p.y > 1.53: return "Head"
	if p.y > 1.24: return "Spine2"
	if p.y > 1.06: return "Spine1"
	return "Hips"

# The bow is held in the left hand. Orient the rigid bow stave vertically and
# draw the arrow with the right hand instead of inheriting a crossbow grip.
static func apply_bow_pose(animation: Animation, clip: String, path: NodePath) -> void:
	if clip not in ["idle","walk","run","attack"]: return
	var limbs := ["LeftArm","LeftForeArm","LeftHand","RightArm","RightForeArm","RightHand"]
	var collars := ["LeftShoulder","RightShoulder","Spine2","Spine1"]
	for track in range(animation.get_track_count()-1,-1,-1):
		var bone := String(animation.track_get_path(track)).get_slice(":",1)
		if bone in limbs or bone in collars:
			animation.remove_track(track)
	var tracks := {}
	for name in limbs + collars:
		tracks[name] = animation.add_track(Animation.TYPE_ROTATION_3D)
		animation.track_set_path(tracks[name],NodePath("%s:%s" % [path,name]))
	for name in collars:
		animation.rotation_track_insert_key(tracks[name],0.0,Quaternion.IDENTITY)
	var phases := [[0.0,0.0],[0.5,0.04],[1.0,0.0]]
	if clip == "attack":
		phases = [[0.0,0.0],[0.36,0.62],[0.67,1.0],[0.79,0.85],[1.0,0.0]]
	for phase: Array in phases:
		var draw := float(phase[1])
		var upper := [Vector3(0.18,-0.65,0.74).lerp(Vector3(-0.1,-0.06,0.99),draw).normalized(),
			Vector3(-0.86,-0.48,0.12).lerp(Vector3(-0.55,0.04,-0.83),draw).normalized()]
		var lower := [Vector3(-0.61,0.26,0.74).lerp(Vector3(-0.24,0.09,0.96),draw).normalized(),
			Vector3(0.91,0.31,0.27).lerp(Vector3(0.96,0.22,0.18),draw).normalized()]
		var wrists := []
		for i in 2:
			var x := 1.0 if i == 0 else -1.0
			wrists.append(LIMBS.Arm*Vector3(x,1,1) + upper[i]*LIMBS.Arm.distance_to(LIMBS.ForeArm) + lower[i]*LIMBS.Hand.distance_to(LIMBS.ForeArm))
		var shaft_dir := Vector3(wrists[0]-wrists[1]).normalized()
		for i in 2:
			var x := 1.0 if i == 0 else -1.0
			var side := "Left" if i == 0 else "Right"
			var arm := Quaternion(Vector3(x,0,0),upper[i])
			var forearm := Quaternion(Vector3(x,0,0),lower[i])
			var bind := Quaternion(Vector3(x,0,0),((LIMBS.Hand-LIMBS.ForeArm)*Vector3(x,1,1)).normalized())
			var grip := Quaternion(Vector3.RIGHT,deg_to_rad(-76)) if i == 0 else Quaternion(Vector3(-0.82,-0.57,0.12).normalized(),shaft_dir)
			var time := animation.length*float(phase[0])
			animation.rotation_track_insert_key(tracks[side+"Arm"],time,arm)
			animation.rotation_track_insert_key(tracks[side+"ForeArm"],time,arm.inverse()*forearm)
			animation.rotation_track_insert_key(tracks[side+"Hand"],time,forearm.inverse()*grip*bind)
