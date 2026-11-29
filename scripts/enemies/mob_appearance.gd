extends Node3D
## Use the original skinned mesh with animation retargeted to this model's bind pose.
@export var motion: AnimationLibrary

func _ready() -> void:
	var animator := find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	animator.stop()
	for library in animator.get_animation_library_list():
		animator.remove_animation_library(library)
	var skeleton := find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	skeleton.reset_bone_poses()
	animator.add_animation_library(&"", motion)
