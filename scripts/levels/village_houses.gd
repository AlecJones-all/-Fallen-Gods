extends Node3D
## 焦街远侧（−X）的连排焦宅：山墙朝街 + 三层立面。
##
## 为什么要单独一个文件：第 4 关把柱、拱、台阶这类"重复构件"放在
## `chapel_arcades.gd` 里，主脚本只负责分区与光。第 1 关的连排屋同样是一组
## 重复构件（石基 / 木板墙 / 腰线 / 窗洞 / 山墙 / 屋顶 / 烟囱），
## 堆在主脚本里会把"哪里是街、哪里是院子"读不出来。
##
## **为什么是山墙朝街**（本轮返工的核心）：
## 第一版把屋脊沿街摆（脊沿 Z），坡面正对 (+X,+Z) 的机位。48° 俯角下这块
## 3.8×6 m 的坡面几乎完全摊开——染色测试里整条街的左三分之一全是"屋顶"，
## 读起来像一叠靠墙立的胶合板。改成**屋脊垂直于街（沿 X）、山墙朝街**之后：
## 坡面法线朝 ±Z，与视线夹角变小、被强烈透视压缩，立面让位给山墙三角，
## 一排高低错落的三角才是"村舍"。
##
## 口径：
## - 街面（山墙面）在 x = −7.5，进深 5.6 m 往 −X；
## - 石基 0—0.72 / 一层 0.72—3.0 / 腰线 / 二层 3.0—檐口（二层往街挑 0.16）；
## - 屋顶两片斜板（脊沿 X），出檐在街面外 0.3 m，坡面按 X 拆三条板；
## - 破败度 0 完整 / 1 塌一角 / 2 只剩残墙 + 焦梁。
## 所有构件按 网格·材质 合批；碰撞每栋一个盒体。

const INNER_X := -7.5
const DEPTH := 5.6          ## 进深（往 −X）
const GROUND_H := 2.3
const BAND_H := 0.18
const BASE_H := 0.72

var palette: Dictionary
var shapes := {}
var groups := {}


func build(materials: Dictionary) -> void:
	palette = materials
	shapes["box"] = BoxMesh.new()
	# 山墙三角：PrismMesh 的三角截面在 XY、沿 Z 挤出，绕 Y 转 90° 后
	# 底面宽度落到 Z、厚度落到 X，正好是一面朝街的山墙。
	shapes["prism"] = PrismMesh.new()
	# z_center, width（沿街）, floors, eave, ruin
	_house(16.4, 3.5, 2, 4.7, 0)
	_house(12.6, 3.3, 2, 5.1, 0)
	_house(9.0, 3.4, 1, 3.2, 1)
	_house(5.5, 3.4, 2, 4.4, 1)
	_house(1.9, 3.3, 2, 5.3, 0)
	_house(-1.6, 3.2, 2, 4.6, 2)
	_flush()


func _house(z_mid: float, width: float, floors: int, eave: float, ruin: int) -> void:
	var front := INNER_X
	var back := front - DEPTH
	var half := width * 0.5 + 0.15
	var rise := clampf(half * 0.72, 1.0, 1.5)

	# —— 石基：往街面凸 0.06，把房子"按"在地上 ——
	_slab("stone_dark", front + 0.06, DEPTH + 0.1, 0.0, BASE_H, z_mid, width + 0.10)
	# —— 一层 ——
	var ground_top := BASE_H + GROUND_H
	_wall("char_wood", front - 0.05, BASE_H, ground_top, z_mid, width, 1 if ruin < 2 else 0)

	# —— 腰线 + 二层（往街挑 0.16）——
	var upper_face := front + 0.16
	var upper_top := eave
	if floors >= 2:
		_slab("wood", front + 0.10, DEPTH, ground_top, ground_top + BAND_H, z_mid, width + 0.14)
		if ruin == 2:
			_wall("char_wood", upper_face, ground_top + BAND_H, ground_top + BAND_H + 1.0,
				z_mid, width, 2)
			upper_top = ground_top + BAND_H + 1.0
		else:
			_wall("char_wood", upper_face, ground_top + BAND_H, upper_top, z_mid, width, 1)

	# —— 窗与门（都开在山墙面）——
	var bays := 2 if width < 3.6 else 3
	for i in bays:
		var z := z_mid - width * 0.5 + width * (float(i) + 0.5) / float(bays)
		if i == 0:
			_doorway(front - 0.05, z, minf(1.0, width * 0.3), 2.0)
			continue
		if ruin >= 2 and i == bays - 1:
			continue
		_window(front - 0.05, BASE_H + 0.55, BASE_H + 1.55, z, 0.72)
	if floors >= 2 and ruin < 2:
		var wy0 := ground_top + 0.52
		var wy1 := minf(upper_top - 0.22, wy0 + 0.92)
		for i in 2:
			var z := z_mid - width * 0.22 + float(i) * width * 0.44
			_window(upper_face, wy0, wy1, z, 0.62)

	# —— 山墙三角 + 屋顶 ——
	if ruin < 2:
		_gable_end(upper_face + 0.02, eave, z_mid, width + 0.30, rise)
		_roof(z_mid, half, eave, rise, ruin == 1)
		# 山墙檐口的一道压边：**只做街面这一窄条**。
		# 第一版写成沿进深 6.2 m 的整块水平板，顶面吃满雪，
		# 六栋叠起来就是六块 6×4 m 的白板——这正是"胶合板墙"的元凶。
		_slab("wood", front + 0.30, 0.52, eave - 0.07, eave + 0.05, z_mid, width + 0.34)
	else:
		# 塌掉的顶：一根斜搭在墙头的檩条 + 两段焦梁
		_piece("box", "char", Vector3(front - 0.4, eave - 0.2, z_mid),
			Vector3(2.6, 0.16, 0.14), Vector3(0.0, 0.0, -22.0))
		_piece("box", "char", Vector3(front - 1.4, eave + 0.15, z_mid + 0.7),
			Vector3(2.2, 0.14, 0.13), Vector3(0.0, 0.0, 14.0))

	# —— 烟囱：落在后坡上，给天际线一个 1.5 m 的凸起 ——
	if ruin == 0:
		var cz := z_mid - width * 0.24
		_piece("box", "stone_dark", Vector3(back + 1.1, eave + rise * 0.75, cz),
			Vector3(0.58, 1.7, 0.58))
		_piece("box", "stone_dark", Vector3(back + 1.1, eave + rise * 0.75 + 0.92, cz),
			Vector3(0.74, 0.16, 0.74))

	# —— 墙脚：碎砖 + 半埋的梁 ——
	for i in 2:
		var z := z_mid - width * 0.28 + float(i) * width * 0.56
		_piece("box", "stone_dark", Vector3(front + 0.5, 0.09, z),
			Vector3(0.9, 0.18, 0.6), Vector3(0.0, float(i) * 31.0, 0.0))

	# 整栋一个碰撞盒
	_solid(Vector3((front + back) * 0.5, eave * 0.5, z_mid),
		Vector3(front - back + 0.1, eave, width))


## 山墙三角：正对街面的一块实心三角，顶上接屋脊。
func _gable_end(face: float, eave: float, z_mid: float, base: float, rise: float) -> void:
	_piece("prism", "char_wood", Vector3(face, eave + rise * 0.5, z_mid),
		Vector3(base, rise, 0.26), Vector3(0.0, 90.0, 0.0))
	# 三角底边的一道横木，把山墙和二层墙面分开
	_piece("box", "wood", Vector3(face + 0.10, eave + 0.05, z_mid),
		Vector3(0.12, 0.12, base))


## 屋脊沿 X：两片坡面朝 ±Z。
##
## **这里算错过一次，值得记下来**：朝 +Z 的坡面法线是 (0, cosα, sinα)，
## 与"到相机的方向"点乘 = 0.74cosα + 0.63sinα，在 α≈40° 时取到 0.97——
## 也就是说坡面几乎正对镜头，投影面积**满值**。换成山墙朝街之后屋顶占比
## 反而从 0.66 涨到 0.97。结论：这个机位下不管怎么摆，坡面都会摊开。
##
## 真正的解法是不让它是一整片雪面：**按烧穿处理**——每片坡只留中间几条板、
## 其余留空露椽，配深色炭木，读成"烧掉一半的屋顶"，而不是一张白纸。
func _roof(z_mid: float, half: float, eave: float, rise: float, broken: bool) -> void:
	var ang := rad_to_deg(atan(rise / half))
	var slope := sqrt(half * half + rise * rise)
	var length := DEPTH + 0.6
	var seed := int(round(z_mid * 3.0))
	for side: float in [-1.0, 1.0]:
		if broken and side < 0.0:
			continue
		for k in 3:
			# 每片坡留 1—2 条板：烧穿的洞口按 z 位置确定性错开，渲染可复跑
			if k != 1 and (seed + k + int(side)) % 3 != 0:
				continue
			var span := length / 3.0
			var x := (INNER_X - DEPTH * 0.5) - length * 0.5 + span * (float(k) + 0.5)
			_piece("box", "roof", Vector3(x, eave + rise * 0.5, z_mid + side * half * 0.5),
				Vector3(span - 0.16, 0.18, slope), Vector3(side * ang, 0.0, 0.0))
		# 椽条：拆掉板之后露出来的骨架，是"烧穿"的唯一证据
		for r in 4:
			var t := (float(r) + 0.5) / 4.0
			_piece("box", "char", Vector3(INNER_X - DEPTH * 0.5 - length * 0.42 + length * 0.84 * t,
				eave + rise * 0.52, z_mid + side * half * 0.5),
				Vector3(0.12, 0.10, slope), Vector3(side * ang, 0.0, 0.0))
	_piece("box", "char", Vector3(INNER_X - DEPTH * 0.5, eave + rise + 0.05, z_mid),
		Vector3(length, 0.14, 0.26))
	if broken:
		_piece("box", "char", Vector3(INNER_X - 1.2, 0.5, z_mid + half + 1.2),
			Vector3(2.6, 0.16, 2.2), Vector3(22.0, 0.0, 0.0))


## mode: 0 完整 / 1 两段（一侧矮一截）/ 2 三段中间塌空
func _wall(finish: String, face: float, y0: float, y1: float, z_mid: float,
		width: float, mode: int) -> void:
	var h := y1 - y0
	if mode == 0:
		_slab(finish, face, 0.9, y0, y1, z_mid, width)
		return
	if mode == 1:
		var seg := width * 0.58
		_slab(finish, face, 0.9, y0, y1, z_mid + (width - seg) * 0.5, seg)
		var rest := width - seg - 0.20
		_slab(finish, face, 0.9, y0, y0 + h * 0.74, z_mid - (width - rest) * 0.5, rest)
		return
	var third := (width - 0.4) / 3.0
	for i in 3:
		if i == 1:
			continue
		var z := z_mid + width * 0.5 - third * (float(i) + 0.5) - 0.2 * float(i)
		_slab(finish, face, 0.9, y0, y0 + h * (1.0 if i == 0 else 0.6), z, third)


func _window(face: float, y0: float, y1: float, z: float, width: float) -> void:
	# 洞：贴墙外 2 cm 的近黑片；只留上楣与窗台（四边框在斜视下会变成四条凸出的细条）。
	_piece("box", "char", Vector3(face + 0.02, (y0 + y1) * 0.5, z),
		Vector3(0.07, y1 - y0, width))
	var t := 0.12
	_piece("box", "wood", Vector3(face + 0.06, y1 + t * 0.5, z), Vector3(0.13, t, width + 0.30))
	_piece("box", "wood", Vector3(face + 0.06, y0 - t * 0.5, z), Vector3(0.19, t, width + 0.36))


func _doorway(face: float, z: float, width: float, height: float) -> void:
	_piece("box", "char", Vector3(face + 0.02, height * 0.5, z), Vector3(0.07, height, width))
	_piece("box", "wood", Vector3(face + 0.07, height + 0.10, z), Vector3(0.15, 0.20, width + 0.36))
	# 半开的门扇：斜 24°，是"有人跑掉了"的唯一信号
	_piece("box", "wood", Vector3(face + 0.38, 0.98, z - width * 0.26),
		Vector3(0.66, 1.90, 0.09), Vector3(0.0, 24.0, 0.0))
	_piece("box", "stone_dark", Vector3(face + 0.26, 0.06, z), Vector3(0.60, 0.12, width))


## x 是街面那一面，depth 往 −X 长。
func _slab(finish: String, face: float, depth: float, y0: float, y1: float,
		z_mid: float, width: float) -> void:
	_piece("box", finish, Vector3(face - depth * 0.5, (y0 + y1) * 0.5, z_mid),
		Vector3(depth, y1 - y0, width))


func _piece(kind: String, finish: String, at: Vector3, size: Vector3,
		rot_deg := Vector3.ZERO) -> void:
	var basis := Basis.from_euler(rot_deg * (PI / 180.0)) * Basis.IDENTITY.scaled(size)
	var key := kind + "/" + finish
	if not groups.has(key):
		groups[key] = []
	groups[key].append(Transform3D(basis, at))


func _solid(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	body.position = at
	add_child(body)


func _flush() -> void:
	var count := 0
	for key: String in groups:
		var parts := key.split("/")
		var transforms: Array = groups[key]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = shapes[parts[0]]
		multi.instance_count = transforms.size()
		for i in transforms.size():
			multi.set_instance_transform(i, transforms[i])
		var inst := MultiMeshInstance3D.new()
		inst.name = "House_" + parts[1]
		inst.multimesh = multi
		inst.material_override = palette[parts[1]]
		# 屋面与炭木细件不投影：一片坡面进阴影图重算一次就是几十毫秒，
		# 而它们在画面里只是几条窄带，投影几乎看不出来。
		if parts[1] == "roof" or parts[1] == "char":
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		count += transforms.size()
	print("VILLAGE HOUSES instances=", count)
