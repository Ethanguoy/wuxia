extends Node
## 开发用静态自检 (几秒钟, 不用开窗口):
##   1) 把 scripts/ tools/ scenes/ 下的脚本和场景全部加载一遍, 有解析 / 编译错误就列出来;
##   2) 校验角色 / 敌人 / 商店三张数据表 (Game.validate_data, Bestiary.validate)。
## 用法:  godot --headless --path . res://tools/dev/check_scripts.tscn
## 退出码: 0 = 没问题, 1 = 有问题
## (要做成场景而不是 --script, 是因为 --script 模式下自动加载的 Game / Audio 还没注册,
##  引用了它们的脚本会被误判成"编译失败")

const DIRS := ["res://scripts", "res://tools", "res://scenes"]


func _ready() -> void:
	var problems: Array[String] = []
	var files: Array[String] = []
	for dir: String in DIRS:
		_collect(dir, files)
	files.sort()
	var scripts := 0
	var scenes := 0
	for path: String in files:
		var res: Resource = ResourceLoader.load(path)
		if res == null:
			problems.append("加载失败: " + path)
		elif res is GDScript:
			scripts += 1
			if not (res as GDScript).can_instantiate():
				problems.append("脚本有解析错误: " + path)
		elif res is PackedScene:
			scenes += 1
			if not (res as PackedScene).can_instantiate():
				problems.append("场景有错误: " + path)
		else:
			problems.append("不是脚本或场景: " + path)
	print("[check] 已加载 %d 个脚本, %d 个场景" % [scripts, scenes])
	for msg in Game.validate_data():
		problems.append("[数据表] " + msg)
	for msg in Bestiary.validate():
		problems.append("[数据表] " + msg)
	for p in problems:
		print("[check] 问题: ", p)
	if problems.is_empty():
		print("[check] 通过")
		get_tree().quit(0)
	else:
		print("[check] 共 %d 个问题" % problems.size())
		get_tree().quit(1)


func _collect(dir_path: String, out: Array[String]) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	for sub: String in d.get_directories():
		if not sub.begins_with("."):
			_collect(dir_path.path_join(sub), out)
	for f: String in d.get_files():
		if f.ends_with(".gd") or f.ends_with(".tscn"):
			out.append(dir_path.path_join(f))
