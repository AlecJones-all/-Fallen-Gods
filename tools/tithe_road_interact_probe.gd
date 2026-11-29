extends SceneTree
## 第2关渲染版交互探针：三处交互节点必须在、标题对、坐标落在可走路面内。
##
## 渲染版不再从 JSON 读文案（`_lore()` 直连），所以这里按节点名与标题校，
## 顺带挡住"改坐标忘了改文案"这一类错位。
##
## 用法: godot --headless --path . --script res://tools/tithe_road_interact_probe.gd

const SCENE := "res://scenes/levels/tithe_road.tscn"
const EXPECT := {
	"LoreLedger": ["翻看税册", 13.4, -2.1],
	"LoreScale": ["站上秤", 6.2, -2.2],
	"LoreCage": ["查看空笼", 29.5, -2.5],
}

var _f := 0
var _m: Node3D


func _initialize() -> void:
	_m = (load(SCENE) as PackedScene).instantiate() as Node3D
	get_root().add_child(_m)


func _process(_delta: float) -> bool:
	_f += 1
	if _f < 10:
		return false
	var ok := 0
	var fail: Array[String] = []
	for name_: String in EXPECT:
		var want: Array = EXPECT[name_]
		var node := _m.get_node_or_null("World/" + name_) as Node3D
		if node == null:
			fail.append("%s 缺失" % name_)
			continue
		var title := String(node.get("title"))
		if title != String(want[0]):
			fail.append("%s 标题 '%s' ≠ '%s'" % [name_, title, want[0]])
			continue
		var dx: float = absf(node.position.x - float(want[1]))
		var dz: float = absf(node.position.z - float(want[2]))
		if dx > 0.05 or dz > 0.05:
			fail.append("%s 坐标偏 (%.2f,%.2f)" % [name_, dx, dz])
			continue
		ok += 1
	print("INTERACT %d/%d" % [ok, EXPECT.size()])
	for line: String in fail:
		print("  FAIL ", line)
	return true
