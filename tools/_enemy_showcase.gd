extends SceneTree
## 敌人模型特写展示：三只并排，先朝远处假玩家走，再逼近触发攻击前摇，抓拍正面。
##
## 用法: godot --path . --script res://tools/_enemy_showcase.gd

var _f := 0
var _enemies: Array[Node3D] = []
var _fake: Node3D


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/baseline"))
	var root := get_root()

	# 地面（带碰撞，敌人需要站立面）+ 平行光
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.35, 0.33, 0.30)
	ground.material_override = gm
	root.add_child(ground)
	var floor_body := StaticBody3D.new()
	var floor_col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30, 0.2, 30)
	floor_col.shape = box
	floor_col.position = Vector3(0, -0.1, 0)
	floor_body.add_child(floor_col)
	root.add_child(floor_body)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -28, 0)
	sun.light_energy = 1.4
	root.add_child(sun)
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.08, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.55)
	env.ambient_light_energy = 0.7
	world_env.environment = env
	root.add_child(world_env)

	# 假玩家（进 "player" 组即可被索敌）
	_fake = Node3D.new()
	_fake.add_to_group("player")
	root.add_child(_fake)
	_fake.position = Vector3(0, 0, -6.0)

	# 三只敌人
	var enemy_scene := load("res://scenes/enemies/enemy.tscn") as PackedScene
	var kinds := ["grunt", "shooter", "brute"]
	var xs := [-2.2, 0.0, 2.2]
	for i in kinds.size():
		var e := enemy_scene.instantiate() as Node3D
		root.add_child(e)
		e.call(&"configure", StringName(kinds[i]), 4, Vector3(xs[i], 0.05, 0.0))
		_enemies.append(e)

	# 相机：侧机位，看行进与攻击的侧面剪影
	var cam := Camera3D.new()
	cam.position = Vector3(5.6, 1.8, -2.2)
	cam.look_at_from_position(cam.position, Vector3(0, 1.0, -1.2), Vector3.UP)
	root.add_child(cam)
	cam.make_current()


func _shot(tag: String) -> void:
	var path := "res://docs/baseline/enemy_showcase_%s.png" % tag
	get_root().get_texture().get_image().save_png(path)
	print("saved ", path)


func _process(_d: float) -> bool:
	_f += 1
	if _f == 150:
		_shot("walk")           # 朝 -Z 走路中
	if _f == 151:
		_fake.position = Vector3(0, 0, -1.6)   # 逼近触发攻击前摇
	if _f == 190:
		_shot("attack")         # 前摇/攻击中
	if _f == 260:
		_shot("attack2")
	if _f == 300:
		print("SHOWCASE DONE")
		return true
	return false
