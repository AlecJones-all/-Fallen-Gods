extends SceneTree
## 把动画包里的片段合进玩家场景的 AnimationPlayer（只加不缺的，已有片段不动）。
##
## 用法: godot --headless --path . --script res://tools/merge_clips.gd -- attack_axe charge_hold_axe
## 不带参数时合并下面 DEFAULT_CLIPS。

const SCENE := "res://scenes/player/rogue_knight_v2.tscn"
const PACK := "res://dist/anim_pack_v1/rogue_knight_anims.tres"
const DEFAULT_CLIPS := ["attack_axe", "charge_hold_axe"]

const BACKUP_DIR := "res://dist/_backup"


func _init() -> void:
	var clips := DEFAULT_CLIPS
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		clips = []
		for a in args:
			clips.append(String(a))

	var pack: AnimationLibrary = load(PACK)
	if pack == null:
		push_error("动画包缺失")
		quit(1)
		return

	var root: Node3D = (load(SCENE) as PackedScene).instantiate() as Node3D
	get_root().add_child(root)
	var ap: AnimationPlayer = root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		push_error("找不到 AnimationPlayer")
		quit(1)
		return

	var lib: AnimationLibrary = ap.get_animation_library("")
	if lib == null:
		lib = AnimationLibrary.new()
		ap.add_animation_library("", lib)

	_backup()

	for c in clips:
		if not pack.has_animation(c):
			print("SKIP 包里没有 ", c)
			continue
		if lib.has_animation(c):
			lib.remove_animation(c)
		lib.add_animation(c, pack.get_animation(c).duplicate(true))
		print("ADD ", c, " len=%.2f" % pack.get_animation(c).length)

	print("动画数 = %d %s" % [ap.get_animation_list().size(), ap.get_animation_list()])
	var packed := PackedScene.new()
	print("pack=", packed.pack(root), " save=", ResourceSaver.save(packed, SCENE))
	quit(0)


func _backup() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BACKUP_DIR))
	var t := Time.get_time_dict_from_system()
	var dst := "%s/rogue_knight_v2.%02d%02d%02d.tscn" % [BACKUP_DIR, t.hour, t.minute, t.second]
	print("BACKUP ", dst, " err=", DirAccess.copy_absolute(
		ProjectSettings.globalize_path(SCENE), ProjectSettings.globalize_path(dst)))
