extends SceneTree

func _initialize() -> void:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path("res://art/characters/克莱门斯/克莱门斯.glb"), st)
	var n := doc.generate_scene(st) as Node3D
	print("ROOT scale=", n.scale, " pos=", n.position)
	for c in n.get_children():
		if c is Node3D:
			print("  ", c.name, " scale=", (c as Node3D).scale, " pos=", (c as Node3D).position)
			for g in c.get_children():
				if g is Node3D:
					print("    ", g.name, " scale=", (g as Node3D).scale)
	quit()
