extends Node
## 开发用：自动跑一遍 启动界面 -> 序章 -> 新手村主线，并截图。
## 运行: godot --path . res://tools/dev/shot_runner.tscn
## 截图输出到环境变量 WUXIA_SHOTS 指定的目录 (没设就放 user://shots/)
## 无头模式 (--headless) 下不截图, 只在日志里打印每一步的结果; 超过 300 秒会自己退出。

const TIMEOUT := 300.0

var _out: String = OS.get_environment("WUXIA_SHOTS")

var _menu: Control
var _village: Node2D


func _ready() -> void:
	if _out == "":
		_out = OS.get_user_data_dir().path_join("shots")
	DirAccess.make_dir_recursive_absolute(_out)
	Game.save_path = "user://shot_test_save.json"      # 用单独的存档文件, 不碰玩家的存档
	_menu = (load("res://scenes/start_menu.tscn") as PackedScene).instantiate()
	add_child(_menu)
	_watchdog(TIMEOUT)
	_run()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true).timeout


func _shot(shot_name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return      # 无头模式没有画面, frame_post_draw 永远不会触发
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, shot_name])
	print("[shot] ", shot_name)


## 总时限: 卡住了也会自己退出
func _watchdog(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout
	print("[test] 超时: 超过 %d 秒还没跑完" % int(sec))
	get_tree().quit(2)


func _close_dialog() -> void:
	var d: DialogUI = Game.hud._dialog
	for i in 30:
		if not d.is_open():
			break
		d.advance()
		await _wait(0.05)


func _tp(pos: Vector2) -> void:
	var p: Player = _village.player
	p.stop()
	p.global_position = pos
	await _wait(0.5)


func _run() -> void:
	# ---------- 启动界面 ----------
	await _wait(3.8)
	await _shot("01_menu")
	_menu._on_settings()
	await _wait(0.3)
	await _shot("02_settings")
	_menu._settings.visible = false
	# 先伪造一份存档, 这样"开始游戏"会先弹覆盖确认 (顺便截一张确认框)
	Game.in_game = true
	Game.checkpoint()
	Game.in_game = false
	_menu._on_start()
	await _wait(0.4)
	if _menu._confirm.is_open():
		await _shot("02b_confirm_overwrite")
		_menu._confirm._answer(true)
	await _wait(2.2)
	await _shot("03_prologue")
	_menu.queue_free()
	await _wait(0.1)

	# ---------- 新手村 ----------
	_village = (load("res://scenes/village.tscn") as PackedScene).instantiate()
	add_child(_village)
	await _wait(1.3)
	await _shot("04_gate")
	var p: Player = _village.player

	# 点击寻路: 牌坊 -> 广场
	_village.click_at(Vector2(448, 610))
	await _wait(0.7)
	await _shot("05_path")
	for i in 80:
		if not p.is_following_path():
			break
		await _wait(0.1)
	print("[test] 点击寻路到达: ", p.global_position.distance_to(Vector2(448, 610)) < 8.0, " pos=", p.global_position)
	await _wait(0.3)
	await _shot("06_plaza")

	# WASD
	var before := p.global_position
	Input.action_press("move_left")
	await _wait(0.6)
	Input.action_release("move_left")
	await _wait(0.2)
	print("[test] WASD 向左移动: ", p.global_position.x < before.x - 30.0, " dx=", p.global_position.x - before.x)
	Input.action_press("move_down")
	await _wait(0.5)
	Input.action_release("move_down")
	await _wait(0.2)
	print("[test] WASD 向下被水井挡住: ", p.global_position.distance_to(before) < 90.0, " pos=", p.global_position)

	# 村长
	_village.click_at(Vector2(440, 340))
	for i in 120:
		if Game.input_locked:
			break
		await _wait(0.1)
	await _wait(1.6)
	await _shot("07_elder_dialog")
	await _close_dialog()
	print("[test] 主线阶段: ", Game.stage, " ", Game.quest_text())

	# 铁匠
	await _tp(Vector2(330, 640))
	_village.click_at(Vector2(300, 575))
	for i in 80:
		if Game.input_locked:
			break
		await _wait(0.1)
	await _wait(1.2)
	await _close_dialog()
	print("[test] 主线阶段: ", Game.stage, " 佩剑=", Game.has_sword)
	await _wait(0.4)
	await _shot("08_smith")

	# 过桥去练武场 (验证跨溪寻路)
	_village.click_at(Vector2(1240, 560))
	await _wait(1.0)
	await _shot("09_bridge")
	for i in 200:
		if not p.is_following_path():
			break
		await _wait(0.1)
	print("[test] 跨溪寻路到达练武场: ", p.global_position.distance_to(Vector2(1240, 560)) < 8.0, " pos=", p.global_position)
	await _wait(0.4)
	await _shot("10_training")

	# 同格点击: 站在原地附近点击, 也应走到精确落点
	var same := p.global_position + Vector2(10, 6)
	_village.click_at(same)
	for i in 40:
		if not p.is_following_path():
			break
		await _wait(0.05)
	print("[test] 同格点击走到落点: ", p.global_position.distance_to(same) < 3.0, " pos=", p.global_position)

	# 教头
	_village.click_at(Vector2(1168, 625))
	for i in 80:
		if Game.input_locked:
			break
		await _wait(0.1)
	await _wait(1.2)
	await _close_dialog()
	print("[test] 主线阶段: ", Game.stage, " ", Game.quest_text())

	# 木人桩 x5
	await _tp(Vector2(1200, 500))
	for i in 5:
		_village.click_at(Vector2(1200, 440))
		for i2 in 60:
			if not p.is_following_path():
				break
			await _wait(0.05)
		await _wait(0.35)
		if i == 0:
			await _shot("11_dummy_hit")
		await _wait(0.3)
	print("[test] 木人桩计数: ", Game.dummies_hit, " 阶段=", Game.stage, " ", Game.quest_text())
	await _close_dialog()

	# 复命
	await _tp(Vector2(1180, 600))
	_village.click_at(Vector2(1168, 625))
	for i in 80:
		if Game.input_locked:
			break
		await _wait(0.1)
	await _wait(1.2)
	await _close_dialog()
	await _wait(1.2)
	await _shot("12_quest_done")
	print("[test] 主线阶段: ", Game.stage, " ", Game.quest_text())

	# 铜钱
	await _tp(Vector2(304, 800))
	await _wait(0.5)
	print("[test] 铜钱: ", Game.coins)

	# 暂停菜单
	var hud = _village.hud
	hud._pause.toggle()
	await _wait(0.3)
	await _shot("13_pause")
	hud._pause.toggle()

	# 全景
	var cam := p.get_node("Camera") as Camera2D
	cam.limit_left = -2000
	cam.limit_top = -2000
	cam.limit_right = 4000
	cam.limit_bottom = 4000
	cam.zoom = Vector2(0.5, 0.5)
	await _tp(Vector2(768, 576))
	await _wait(0.6)
	await _shot("14_overview")

	# 其他地点 (恢复相机边界, 与实际游戏一致)
	cam.zoom = Vector2.ONE
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = 1536
	cam.limit_bottom = 1152
	for item in [["15_elder_house", Vector2(448, 420)], ["16_farm", Vector2(230, 300)],
			["17_bamboo", Vector2(820, 300)], ["18_pond", Vector2(1280, 800)],
			["19_west", Vector2(240, 600)], ["20_south", Vector2(448, 880)]]:
		await _tp(item[1])
		await _wait(0.5)
		await _shot(item[0])

	# 暂停菜单 -> 返回标题
	hud._pause.toggle()
	await _wait(0.2)
	# 本测试脚本自己就是"当前场景", 先解除, 否则切换场景时会被一起释放;
	# 旧场景在正式流程里会随切换自动释放, 这里手动释放以保持一致。
	get_tree().current_scene = null
	for b in hud._pause.find_children("*", "Button", true, false):
		if (b as Button).text == "返回标题":
			(b as Button).pressed.emit()
	await _wait(0.4)
	if hud._confirm.is_open():
		await _shot("20b_confirm_back")
		hud._confirm._answer(true)
	await _wait(0.8)
	if is_instance_valid(_village):
		_village.queue_free()
	await _wait(1.6)
	await _shot("21_back_to_menu")
	var cs := get_tree().current_scene
	print("[test] 返回标题: ", cs != null and cs.name == "StartMenu")

	print("[done]")
	Game.delete_save()
	Game.quit_game()
