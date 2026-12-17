extends Node
## 开发用自检 (新内容): 五张新地图逐张加载、截图, 走一遍面板与任务对话, 再打一场自动战斗。
## 运行: WUXIA_SHOTS=<截图目录> xvfb-run -a -s "-screen 0 1280x720x24" godot --audio-driver Dummy --path . res://tools/dev/zone_runner.tscn
## 无头模式 (--headless) 只跑断言不截图。退出码: 0 = 通过, 1 = 有失败, 2 = 超时。

const TIMEOUT := 420.0
const ZONES := ["town", "fort", "swamp", "snow", "mech"]
const BOSS := {"fort": "fz_chief", "swamp": "sw_priest", "snow": "sn_demon", "mech": "mc_giant"}

var _out: String = OS.get_environment("WUXIA_SHOTS")
var _fails: Array[String] = []
var _stage := "启动"
var _last_result := ""      ## lambda 抓不到局部变量, 战斗结果记在这里


func _ready() -> void:
	if _out == "":
		_out = OS.get_user_data_dir().path_join("shots_zones")
	DirAccess.make_dir_recursive_absolute(_out)
	_detach.call_deferred()


## 把自己挂到根节点下: 之后切换场景 (change_scene_to_file) 不会把这个驱动节点换掉
func _detach() -> void:
	var root := get_tree().root     # 先拿到根节点: 摘下来之后 get_tree() 就不可用了
	get_parent().remove_child(self)
	root.add_child(self)
	seed(20261217)
	Game.save_path = "user://zone_test_save.json"      # 用单独的存档文件, 不碰玩家的存档
	Game.reset()
	Game.delete_save()
	Game.in_game = true
	Game.set_stage(Game.Stage.DONE)
	for id: String in ["yan", "shen", "tie"]:
		Game.add_member(id, true)
	for m in Game.all_members():
		m.level = 14
		m.points = 0
	Game.add_item("jin_chuang", 12)
	Game.add_item("hui_qi", 6)
	Game.add_item("huan_hun", 2)
	Game.add_item("qiang_hua_shi", 8)
	Game.add_item("gem_atk_1", 4)
	Game.add_item("lang_ya", 5)
	Game.add_coins(3000)
	for gid: String in ["jian_bai", "leather", "wolf_charm", "jian_han", "chain"]:
		Game.add_gear(gid)
	Game.equip(Game.member("hero"), int(Game.gear[0]["uid"]))
	Game.equip(Game.member("hero"), int(Game.gear[1]["uid"]))
	Game.enhance(int(Game.gear[0]["uid"]))
	Game.socket_gem(int(Game.gear[0]["uid"]), 0, "gem_atk_1")
	for m in Game.all_members():
		Game.clamp_vitals(m)
		m.hp = Game.max_hp_of(m)
		m.mp = Game.max_mp_of(m)
	# 模拟"打完第一章"的中期存档: 苍狼岭主线全部完成, 之后的主线自动接上
	for qid: String in Quests.MAIN_ORDER:
		if qid == "m201":
			break
		Game.quests[qid] = {"state": Quests.Q_DONE, "count": 0}
	Game._auto_accept()
	for id: String in ZONES:
		Game.flags["map_" + id] = true
	_watchdog(TIMEOUT)
	_run()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true).timeout


func _shot(shot_name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, shot_name])
	print("[shot] ", shot_name)


func _watchdog(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout
	print("[result] 超时: 卡在 %s" % _stage)
	get_tree().quit(2)


func _check(check_name: String, ok: bool) -> void:
	print("[assert] %s: %s" % [check_name, "PASS" if ok else "FAIL"])
	if not ok:
		_fails.append(check_name)


func _tp(pos: Vector2) -> void:
	var p: Player = Game.field.player
	p.stop()
	p.global_position = pos
	await _wait(0.4)


func _npc(id: String) -> NPC:
	for n in get_tree().get_nodes_in_group("npc"):
		if (n as NPC).npc_id == id:
			return n as NPC
	return null


func _close_dialog() -> void:
	var d: DialogUI = Game.hud._dialog
	for i in 60:
		if not d.is_open():
			break
		d.advance()
		await _wait(0.05)


func _run() -> void:
	await _wait(0.3)
	for id: String in ZONES:
		_stage = "加载 " + id
		Game.goto_map(id, "start")
		await _wait(1.8)
		_check("%s: 场景加载" % id, is_instance_valid(Game.field) and Game.field.map_id() == id)
		var hud := Game.hud
		await _shot("%s_01_start" % id)
		# 面板
		_stage = id + " 面板"
		hud.open_bag("gear")
		await _wait(0.3)
		_check("%s: 行囊打开" % id, hud._bag.is_open() and get_tree().paused)
		await _shot("%s_02_bag" % id)
		hud._bag._set_tab("gem")
		await _wait(0.2)
		await _shot("%s_03_bag_gem" % id)
		hud.open_quests("main")
		await _wait(0.3)
		_check("%s: 任务打开" % id, hud._quests.is_open())
		await _shot("%s_04_quests" % id)
		hud.open_world_map()
		await _wait(0.3)
		await _shot("%s_05_map" % id)
		hud._close_panels()
		await _wait(0.2)
		_check("%s: 面板关闭后恢复" % id, not get_tree().paused)
		if id == "town":
			await _town(hud)
		else:
			await _field(id, hud)
	Game.delete_save()
	if _fails.is_empty():
		print("[result] 全部通过")
		get_tree().quit(0)
	else:
		print("[result] 失败 %d 项: %s" % [_fails.size(), ", ".join(_fails)])
		get_tree().quit(1)


func _town(hud: Hud) -> void:
	_stage = "邯郸城 对话"
	var npc := _npc("cheng_shou")
	_check("邯郸城: 找到城守", npc != null)
	if npc == null:
		return
	await _tp(npc.global_position + Vector2(0, 26))
	Game.field.player.try_interact()
	await _wait(0.4)
	await _shot("town_06_dialog")
	await _close_dialog()
	await _wait(0.5)
	_check("邯郸城: 见过城守后任务推进", Game.quest_state("m201") == Quests.Q_DONE and Game.quest_state("m202") == Quests.Q_ACTIVE)
	await _shot("town_07_after_talk")
	# 商店
	_stage = "邯郸城 商店"
	var yao := _npc("yao_shi")
	if yao != null:
		await _tp(yao.global_position + Vector2(0, 26))
		# 第一次见面: 药师有支线要托付; 领了任务再谈才是买药
		for i in 2:
			Game.field.player.try_interact()
			await _wait(0.3)
			await _close_dialog()
			await _wait(0.4)
		_check("邯郸城: 药师的商店打开", hud._shop.is_open())
		await _shot("town_08_shop")
		hud._shop.close()
	# 试炼塔
	_stage = "邯郸城 试炼塔"
	hud.open_tower()
	await _wait(0.3)
	await _shot("town_09_tower")
	hud._close_panels()
	hud.open_arena()
	await _wait(0.3)
	await _shot("town_10_arena")
	hud._close_panels()
	hud.open_quests("bounty")
	await _wait(0.3)
	await _shot("town_11_bounty")
	hud._close_panels()


func _field(id: String, hud: Hud) -> void:
	_stage = id + " 找头目"
	var boss: Monster = null
	var count := 0
	for n in get_tree().get_nodes_in_group("enemy"):
		var m := n as Monster
		if m == null:
			continue
		count += 1
		if m.kind == str(BOSS.get(id, "")):
			boss = m
	_check("%s: 野兽已摆放 (%d 只)" % [id, count], count > 0)
	if boss == null:
		return
	# 先拍一张地图中段, 再贴近头目开战
	var first: Monster = get_tree().get_nodes_in_group("enemy")[0] as Monster
	await _tp(first.global_position + Vector2(-70, 40))
	await _wait(0.3)
	await _shot("%s_06_field" % id)
	var free := Game.field.nav.nearest_free_near(boss.global_position + Vector2(-64, 0))
	await _tp(Game.field.nav.cell_to_world(free))
	_stage = id + " 战斗"
	var ui: BattleUI = hud._battle
	ui.rng_seed = 20261217
	for i in 80:
		if ui.is_open():
			break
		await _wait(0.1)
	_check("%s: 碰到头目开战" % id, ui.is_open())
	if not ui.is_open():
		return
	await _wait(1.0)
	await _shot("%s_07_battle_menu" % id)
	ui.set_auto(true)
	await _wait(1.6)
	await _shot("%s_08_battle_auto" % id)
	_last_result = ""
	ui.finished.connect(func(r: String, _i: Dictionary) -> void: _last_result = r, CONNECT_ONE_SHOT)
	Engine.time_scale = 3.0
	for i in 1200:
		if not ui.is_open():
			break
		await _wait(0.1)
	Engine.time_scale = 1.0
	_check("%s: 战斗结束" % id, not ui.is_open())
	print("[info] %s 头目战结果: %s (全队等级 %d)" % [id, _last_result, Game.max_level()])
	ui.set_auto(false)
	await _wait(0.8)
	await _shot("%s_09_after_battle" % id)
