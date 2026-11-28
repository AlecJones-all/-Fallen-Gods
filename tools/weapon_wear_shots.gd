extends SceneTree
## 武器上身实拍：把 rogue_knight_v2 按 player.tscn 的装配方式（Visual 翻转 + 0.8432）摆好，
## 分别拍 idle / 瞄准 / 挥砍 / 实机俯角，用来标定握持角度与补偿量。
##
## 用法: godot --path . --resolution 1200x900 --script res://tools/weapon_wear_shots.gd
## 产物: art/previews/weapon_swap/wear_*.png

const SCENE := "res://scenes/player/rogue_knight_v2.tscn"
const OUT_DIR := "res://art/previews/weapon_swap"
const FONT := "res://assets/fonts/NotoSansSC-Regular.ttf"
const VISUAL_SCALE := 0.84320982

var _cam: Camera3D
var _label: Label3D
var _rig: Node3D
var _ap: AnimationPlayer
var _sword: Node3D
var _xbow: Node3D
var _axe: Node3D

var _frame := 0
var _i := 0
var _pending := false
var _wait := 0
var _shots: Array = []
var _saved: Array[String] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	# player.tscn 的装配：Visual 是 180° 翻转，模型挂在下面再乘 0.8432
	var flip := Node3D.new()
	flip.name = "Visual"
	flip.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)
	get_root().add_child(flip)

	_rig = (load(SCENE) as PackedScene).instantiate() as Node3D
	_rig.scale = Vector3.ONE * VISUAL_SCALE
	flip.add_child(_rig)

	_ap = _rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_sword = _rig.find_child("SwordPivot", true, false) as Node3D
	_xbow = _rig.find_child("Crossbow", true, false) as Node3D
	_axe = _rig.find_child("Axe", true, false) as Node3D

	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.near = 0.02
	_cam.far = 200.0
	_cam.current = true
	get_root().add_child(_cam)

	_label = Label3D.new()
	_label.font = load(FONT)
	_label.font_size = 40
	_label.pixel_size = 0.0016
	_label.modulate = Color(0.96, 0.93, 0.86)
	_label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_label.no_depth_test = true
	_label.render_priority = 10
	_cam.add_child(_label)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.105, 0.10, 0.093)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.70, 0.73, 0.79)
	env.ambient_light_energy = 1.0
	we.environment = env
	get_root().add_child(we)

	for l in [
		[Vector3(-30, -35, 0), 2.6, Color(1, 1, 1)],
		[Vector3(-10, 140, 0), 1.2, Color(1, 1, 1)],
		[Vector3(-160, 200, 0), 1.4, Color(0.92, 0.95, 1.0)],
	]:
		var dl := DirectionalLight3D.new()
		dl.rotation_degrees = l[0]
		dl.light_energy = l[1]
		dl.light_color = l[2]
		get_root().add_child(dl)


func _process(_d: float) -> bool:
	_frame += 1
	if _frame == 5:
		_shots = _build_shots()
	if _frame >= 8 and _i < _shots.size():
		if not _pending:
			_apply(_shots[_i])
			_pending = true
			_wait = 3
			return false
		_wait -= 1
		if _wait > 0:
			return false
		_save(_shots[_i])
		_pending = false
		_i += 1
		return false
	if _shots.size() > 0 and _saved.size() == _shots.size():
		print("done ", _saved.size())
		return true
	return false


func _build_shots() -> Array:
	var out := []
	# 三把武器 ×（待机 + 实机俯角）
	for w in ["sword", "xbow", "axe"]:
		out.append({"name": "wear_%s_idle" % w, "weapon": w, "clip": "idle", "t": 0.6,
			"yaw": 28.0, "pitch": -18.0, "size": 2.10, "cap": "%s · idle（近景标定）" % w})
		out.append({"name": "wear_%s_side" % w, "weapon": w, "clip": "idle", "t": 0.6,
			"yaw": 92.0, "pitch": -8.0, "size": 2.10, "cap": "%s · idle 侧面" % w})
	# 瞄准姿态只看弩
	out.append({"name": "wear_xbow_aim", "weapon": "xbow", "clip": "aim_xbow", "t": 0.0,
		"yaw": 0.0, "pitch": -6.0, "size": 1.90, "cap": "连弩 · aim_xbow 正前"})
	out.append({"name": "wear_xbow_aim_side", "weapon": "xbow", "clip": "aim_xbow", "t": 0.0,
		"yaw": 90.0, "pitch": -6.0, "size": 1.90, "cap": "连弩 · aim_xbow 侧面（读弩身轴线）"})
	# 挥砍中段
	out.append({"name": "wear_sword_swing", "weapon": "sword", "clip": "attack_blade", "t": 0.35,
		"yaw": 40.0, "pitch": -20.0, "size": 2.40, "cap": "长剑 · attack_blade 0.35s"})
	for ft in [0.10, 0.30, 0.50]:
		out.append({"name": "wear_axe_swing_%02d" % int(ft * 100), "weapon": "axe", "clip": "attack_axe", "t": ft,
			"yaw": 40.0, "pitch": -20.0, "size": 2.40, "cap": "斧 · attack_axe t=%.2fs" % ft})
	# 手部特写（读"握把到底在不在拳心"）
	for w in ["sword", "xbow", "axe"]:
		out.append({"name": "wear_%s_hand" % w, "weapon": w, "clip": "idle" if w != "xbow" else "aim_xbow",
			"t": 0.6 if w != "xbow" else 0.0, "yaw": 25.0, "pitch": -12.0, "size": 0.90,
			"cap": "%s 握持特写" % w, "hand": true})
	# 烬纹三档（只对剑）
	for spec in [[0.0, "off"], [0.18, "low"], [0.28, "mid"]]:
		out.append({"name": "ember_%s" % spec[1], "weapon": "sword", "clip": "idle", "t": 0.6,
			"yaw": 28.0, "pitch": -18.0, "size": 2.10, "ember": float(spec[0]),
			"cap": "长剑 烬纹 emission = %.2f" % float(spec[0])})
	out.append({"name": "ember_game_mid", "weapon": "sword", "clip": "idle", "t": 0.6,
		"yaw": 45.0, "pitch": -38.0, "size": 17.0, "ember": 0.35,
		"cap": "实机俯角 ortho 17 · 烬纹 0.35"})
	# 实机俯角（ortho 17 / 38°）
	out.append({"name": "wear_game_sword", "weapon": "sword", "clip": "idle", "t": 0.6,
		"yaw": 45.0, "pitch": -38.0, "size": 17.0, "cap": "实机俯角 ortho 17 · 长剑"})
	out.append({"name": "wear_game_xbow", "weapon": "xbow", "clip": "aim_xbow", "t": 0.0,
		"yaw": 45.0, "pitch": -38.0, "size": 17.0, "cap": "实机俯角 ortho 17 · 连弩"})
	out.append({"name": "wear_game_axe", "weapon": "axe", "clip": "idle", "t": 0.6,
		"yaw": 45.0, "pitch": -38.0, "size": 17.0, "cap": "实机俯角 ortho 17 · 斧"})
	return out


func _apply(s: Dictionary) -> void:
	var w := String(s["weapon"])
	_sword.visible = w == "sword"
	_xbow.visible = w == "xbow"
	_axe.visible = w == "axe"

	# 弩口位置标记（红点），用来确认 Muzzle 是否贴在弩身前端
	var muzzle := _xbow.find_child("Muzzle", true, false) as Node3D
	if muzzle != null:
		var dot := _xbow.find_child("MuzzleDot", false, false) as MeshInstance3D
		if dot == null:
			dot = MeshInstance3D.new()
			dot.name = "MuzzleDot"
			var sm := SphereMesh.new()
			sm.radius = 0.012
			sm.height = 0.024
			dot.mesh = sm
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(1, 0.15, 0.15)
			dot.material_override = mat
			muzzle.add_child(dot)
		dot.visible = w == "xbow"

	if s.has("ember"):
		var prop := _sword.find_child("Sword", true, false)
		if prop != null:
			prop.set("ember_energy", float(s["ember"]))

	var clip := String(s["clip"])
	if _ap.has_animation(clip):
		_ap.play(clip)
		_ap.seek(float(s["t"]), true)
		_ap.pause()

	var target := Vector3(0, 1.05 if float(s["size"]) < 5.0 else 1.0, 0)
	if bool(s.get("hand", false)):
		var holder: Node3D = _sword if w == "sword" else (_xbow if w == "xbow" else _axe)
		target = holder.global_position
	# Visual 做了 180° 翻转，模型朝 -Z：相机要绕到 +180° 才是正面
	var yaw := deg_to_rad(float(s["yaw"]) + 180.0)
	var pitch := deg_to_rad(float(s["pitch"]))
	var b := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	_cam.global_transform = Transform3D(b, target + b * Vector3(0, 0, 4.0))
	_cam.size = float(s["size"])
	_label.text = String(s["cap"])
	_label.pixel_size = float(s["size"]) * (0.00095 if float(s["size"]) < 5.0 else 0.0009)
	_label.position = Vector3(-float(s["size"]) * 0.42, float(s["size"]) * 0.46, -0.5)


func _save(s: Dictionary) -> void:
	var path := "%s/%s.png" % [OUT_DIR, s["name"]]
	get_root().get_texture().get_image().save_png(path)
	_saved.append(path)
	print("saved %s  cam.size=%.2f  cam.pos=%s" % [path.get_file(), _cam.size, str(_cam.global_position)])
