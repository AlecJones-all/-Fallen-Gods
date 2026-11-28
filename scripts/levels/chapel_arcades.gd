extends Node3D
## 礼拜堂的柱、拱、台阶和庭院共用网格。重复构件按材质与网格合批。

var finishes: Dictionary
var meshes := {}
var groups := {}

func build(materials: Dictionary) -> void:
	finishes = materials
	meshes["block"] = BoxMesh.new()
	var drum := CylinderMesh.new()
	drum.radial_segments = 40
	drum.rings = 1
	drum.height = 1.0
	meshes["drum"] = drum
	var sphere := SphereMesh.new()
	sphere.radial_segments = 12
	sphere.rings = 6
	meshes["leaf"] = sphere
	# 在每个开间重复同一个带三层石肋的尖拱。
	for side: float in [-1.0, 1.0]:
		for i in 5:
			var z := -14.0 + i * 7.0
			var at := Vector3(side * 9.6, 0, z)
			_pier(at, 4.2)
			if i % 2 == 0:
				_banner(at + Vector3(side * 0.85, 2.8, 0.42))
		# 台地之外仍有完整回廊和低一层的庭院。
		_pad(Vector3(side*32,-1.46,0),Vector3(5.8,0.21,85),"cornice")
		_pad(Vector3(side*32,-1.35,0),Vector3(5.4,0.14,85),"cypress")
		for i in 9:
			var z := -32.0 + 8.0 * i
			var at := Vector3(side * 27.0, -1.1, z)
			_pier(at, 2.7)
			if i < 8:
				_arch(at + Vector3(0, 2.7, 4), PI / 2, 8.0)
			for offset: float in [0.0, 4.0]:
				_cypress(Vector3(side * (31.2 + 0.6 * sin(z)), -1.3, z+offset), 1.0 + 0.14*cos(z+offset))
		for z: float in [-29.0, 24.5]:
			for i in 3:
				var at := Vector3(side * (13 + i * 7), -1.2, z)
				_pier(at, 3.1)
				if i < 2:
					_arch(at + Vector3(side * 3.5,3.1,0), 0.0, 7.0)
		for z: float in [17.5, -23.8]:
			_pad(Vector3(side * 16, -0.82, z), Vector3(7, 0.9, 5), "cornice")
			_pad(Vector3(side * 16, -0.34, z), Vector3(6.56,0.09,4.56),"leaf_tip")
			for j in 45:
				var angle := 2.4*j
				var r := sqrt((j+0.5)/45.0)
				var pos := Vector3(side*16 + 2.99*cos(angle)*r,-0.26,z+1.98*sin(angle)*r)
				_put("leaf","cypress",pos,Vector3(0.57,0.27,0.48))
				if j%3 == 0:
					_put("leaf","edge",pos+Vector3.UP*0.14,Vector3(0.19,0.09,0.16))
			for i in 3:
				_cypress(Vector3(side*(13.8 + 2.2*i), -0.36, z), 0.84 + 0.16*sin(float(i)+z))
	# 半圆圣坛背墙，石肋和水平线脚沿同一圆弧转折。
	var center := Vector3(0, 0, -15.4)
	var segments := 18
	var radius := 7.8
	for i in segments:
		var a := PI * (float(i)+0.5) / segments
		var pivot := center + Vector3(cos(a), 0, -sin(a))*radius
		var tangent := PI/2 + a
		var width := 2*radius*tan(PI/(2*segments))
		for layer: Array in [[0.36,0.72,0.94,"cornice"],[3.32,5.2,0.68,"chalk"],[6.08,0.32,0.94,"edge"],[6.34,0.20,1.08,"cornice"]]:
			_put("block",layer[3],pivot+Vector3.UP*float(layer[0]),Vector3(width+0.04,layer[1],layer[2]),Basis(Vector3.UP,tangent))
		if i%3 == 1:
			_pier(pivot - (pivot-center).normalized()*0.45, 4.8)
	# 宽台阶在前后两个焦点呼应。
	for i in 5:
		var d := 1.0 - i * 0.065
		_put("drum","cornice" if i%2 == 0 else "edge",Vector3(0,0.03+i*0.068,-16.8),Vector3(17*d,0.12,12*d))
	for i in 7:
		_put("drum","chalk" if i%2 else "cornice",Vector3(0,-1.40+i*0.20,18.0),Vector3(18.0-i*0.9,0.23,13.0-i*1.15))
	_rose(Vector3(0,6.6,-22.75))
	_flush()
	# 第二层是剖切线以上的屋架。低机位看见完整拱顶，高机位透过屋面看中殿。
	_vault()
	_flush(2)

func _put(shape: String, finish: String, at: Vector3, size: Vector3, axes := Basis.IDENTITY) -> void:
	var key := shape + "/" + finish
	if not groups.has(key):
		groups[key] = []
	groups[key].append(Transform3D(axes.scaled_local(size),at))

func _pad(at: Vector3, size: Vector3, finish: String) -> void:
	_put("block",finish,at,size)

func _pier(at: Vector3, height: float) -> void:
	for band: Array in [[0.14,0.28,1.82],[0.34,0.12,1.66],[0.54,0.28,1.48],[0.76,0.14,1.52]]:
		_put("drum","cornice",at+Vector3.UP*float(band[0]),Vector3(band[2],band[1],band[2]))
	_put("drum","chalk",at+Vector3.UP*(height/2),Vector3(1.16,height,1.16))
	for i in 8:
		var a := TAU*i/8
		var pos := at + Vector3(cos(a),0,sin(a))*0.54
		_put("drum","chalk",pos+Vector3.UP*(height/2),Vector3(0.32,height-0.14,0.32))
	for offset: float in [-0.35,-0.12,0.08]:
		var dia := 1.68+offset
		_put("drum","edge",at+Vector3.UP*(height+offset),Vector3(dia,0.16,dia))

func _arch(at: Vector3, yaw: float, span: float) -> void:
	var axes := Basis(Vector3.UP,yaw)
	# 两段圆弧在拱顶相交。用切向石块逐段砌筑，外侧附两道较细的石线脚。
	for side: float in [-1.0,1.0]:
		var radius := span*0.69
		var end_angle := acos(1.0-span/(2.0*radius))
		for i in 13:
			var angle := end_angle*(i+0.5)/13
			var center := Vector3(side*(span/2-radius*(1-cos(angle))),radius*sin(angle),0)
			var orientation := axes * Basis(Vector3.BACK,side*angle)
			var length := radius*end_angle/13
			_put("block","chalk" if i%4 else "cornice",at+axes*center,Vector3(0.52,length+0.028,0.73),orientation)
			for face: float in [-0.39,0.39]:
				_put("block","edge",at+axes*(center+Vector3(0,0,face)),Vector3(0.20,length+0.025,0.11),orientation)

func _banner(at: Vector3) -> void:
	_pad(at+Vector3.UP*1.05,Vector3(1.05,0.07,0.12),"bronze")
	for i in 7:
		var u := float(i)/6
		var h := 1.85 + 0.48*(1-absf(2*u-1))
		_pad(at+Vector3((u-0.5)*0.84,1.0-h/2,0.05*sin(2*TAU*u)),Vector3(0.15,h,0.07),"velvet")
	_pad(at+Vector3(0,0.28,0.11),Vector3(0.07,0.8,0.04),"bronze")

func _cypress(at: Vector3, scale_factor: float) -> void:
	for i in 9:
		var angle := i*2.4
		var y := 0.60 + i*0.34
		var w := (1.12 - 0.072*i)*scale_factor
		var offset := Vector3(cos(angle)*w*0.20,y*scale_factor,sin(angle)*w*0.20)
		_put("leaf","cypress" if i%3 else "leaf_tip",at+offset,Vector3(w,1.72*scale_factor,w))

func _rose(at: Vector3) -> void:
	var vertical := Basis(Vector3.RIGHT,PI/2)
	for rim: Array in [[3.85,0,"cornice"],[3.59,0.09,"edge"],[3.38,0.16,"bronze"],[3.21,0.21,"amber"]]:
		_put("drum",rim[2],at+Vector3.BACK*float(rim[1]),Vector3(rim[0],0.14,rim[0]),vertical)
	for i in 12:
		var a := TAU*i/12
		var axes := Basis(Vector3.BACK,a)
		_put("block","lead",at+axes*Vector3(0,0.79,0.33),Vector3(0.06,1.58,0.05),axes)
		for sign_x: float in [-1,1]:
			var branch := axes*Basis(Vector3.BACK,sign_x*0.46)
			_put("block","bronze",at+axes*Vector3(sign_x*0.15,1.15,0.34),Vector3(0.045,0.64,0.05),branch)
	_put("drum","bronze",at+Vector3.BACK*0.35,Vector3(0.54,0.07,0.54),vertical)

func _vault() -> void:
	var sections := 24
	var half_width := 10.0
	# 椭圆筒拱，两端山墙封口；拱腹按 24 面分段，以压边隐藏纵缝。
	for i in sections:
		var a := PI*i/sections
		var b := PI*(i+1)/sections
		var p := Vector2(half_width*cos(a), 6.2+11.2*sin(a))
		var q := Vector2(half_width*cos(b), 6.2+11.2*sin(b))
		var m := (p+q)*0.5
		var basis := Basis(Vector3.BACK,(q-p).angle())
		_put("block","vault",Vector3(m.x,m.y,-1.0),Vector3(p.distance_to(q)+0.045,0.52,49),basis)
		for z: float in [-21,-14,-7,0,7,14,21]:
			_put("block","cornice",Vector3(m.x,m.y-0.21,z),Vector3(p.distance_to(q)+0.06,0.30,0.31),basis)
	for side: float in [-1,1]:
		_pad(Vector3(side*24,6,0),Vector3(1.3,15,52),"vault")
		for z: float in [-21,-14,-7,0,7,14,21]:
			_put("drum","chalk",Vector3(side*9.6,5.46,z),Vector3(1.13,2.70,1.13))
			_put("drum","edge",Vector3(side*9.6,6.73,z),Vector3(1.48,0.28,1.48))
	for z: float in [-24.2,22.5]:
		_pad(Vector3(0,8.4,z),Vector3(49,21,0.85),"vault")
		for x: float in [-18,-12,-6,0,6,12,18]:
			_pier(Vector3(x,0,z-signf(z)*0.5),6.2)
			if x<18:
				_arch(Vector3(x+3,6.2,z-signf(z)*0.5),0.0,6.0)

func _flush(layer := 1) -> void:
	for key: String in groups:
		var parts := key.split("/")
		var copies := MultiMesh.new()
		copies.transform_format = MultiMesh.TRANSFORM_3D
		copies.mesh = meshes[parts[0]]
		copies.instance_count = groups[key].size()
		for i in copies.instance_count:
			copies.set_instance_transform(i,groups[key][i])
		var batch := MultiMeshInstance3D.new()
		batch.layers = layer
		if layer == 2:
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.multimesh = copies
		batch.material_override = finishes[parts[1]]
		add_child(batch)
	groups.clear()

