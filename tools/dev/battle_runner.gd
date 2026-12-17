extends Node
## 开发用自检：新手村主线 + 回合制战斗 + 存档/商店 + 荒野"苍狼岭"刷怪地图, 并截图。
## 运行: 设好 WUXIA_SHOTS=<截图目录> 后  godot --path . res://tools/dev/battle_runner.tscn
##       (无头模式 --headless 下不截图, 只跑断言)
## 存档写到 user://save_selftest.json (不碰玩家的存档), 跑完会删掉。
## 随机数固定了种子, 所以每一步的胜负是确定的。
## 退出码: 0 = 全部通过, 1 = 有失败项, 2 = 超时 (卡在某一步)。

const FAST := 4.0   ## 快进战斗时的引擎时间倍率
const TIMEOUT := 600.0   ## 整套自检的总时限 (秒, 真实时间)

var _out: String = OS.get_environment("WUXIA_SHOTS")
var _map: Node2D
var _fails: Array[String] = []
var _stage := "启动"      ## 跑到哪一步了 (超时时打印出来, 方便定位)


func _ready() -> void:
	if _out == "":
		_out = OS.get_user_data_dir().path_join("shots_battle")
	DirAccess.make_dir_recursive_absolute(_out)
	seed(20261116)
	BattleUI.rng_seed = 20261116     # 战斗里的随机数也固定: 每场战斗的结果都可复现
	Game.reset()
	Game.delete_save()
	_map = (load("res://scenes/village.tscn") as PackedScene).instantiate()
	add_child(_map)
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


## 总时限: 哪一步卡住了也会自己退出并报失败, 不会一直占着机器
func _watchdog(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout
	print("[result] 超时: 自检超过 %d 秒还没跑完, 卡在: %s" % [int(sec), _stage])
	get_tree().quit(2)


func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _kind_of(m: Mob) -> String:
	return (m as Monster).kind if m is Monster else ""


func _key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)


func _tap(code: Key) -> void:
	_key(code, true)
	await _wait(0.08)
	_key(code, false)
	await _wait(0.05)


## 真实鼠标点击。pos 是逻辑坐标 (640x360); 注入的事件按窗口像素算, 所以要过一遍视口到窗口的变换
## (窗口模式是 2 倍放大; 无头模式的窗口只有 64x64, 还带上下留边, 只乘缩放会点偏)
func _click(pos: Vector2) -> void:
	var xf := get_viewport().get_final_transform()
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = xf * pos
		e.global_position = xf * pos
		Input.parse_input_event(e)
		await _wait(0.06)


func _check(check_name: String, ok: bool) -> void:
	print("[assert] %s: %s" % [check_name, "PASS" if ok else "FAIL"])
	if not ok:
		_fails.append(check_name)


func _close_dialog() -> void:
	var d: DialogUI = Game.hud._dialog
	for i in 40:
		if not d.is_open():
			break
		d.advance()
		await _wait(0.05)


func _tp(pos: Vector2) -> void:
	var p: Player = _map.player
	p.stop()
	p.global_position = pos
	await _wait(0.4)


func _ui() -> BattleUI:
	return _map.hud._battle


func _enemies() -> Array[Mob]:
	var out: Array[Mob] = []
	for n in get_tree().get_nodes_in_group("enemy"):
		var m := n as Mob
		if m != null and not m.is_dead:
			out.append(m)
	return out


func _nearest_enemy() -> Mob:
	var p: Player = _map.player
	var best: Mob = null
	var best_d := INF
	for m in _enemies():
		var d := p.global_position.distance_to(m.global_position)
		if d < best_d:
			best_d = d
			best = m
	return best


func _enemies_of(ui: BattleUI) -> Array[BattleUI.Fighter]:
	var out: Array[BattleUI.Fighter] = []
	for f in ui._fighters:
		if f.side == "enemy":
			out.append(f)
	return out


## 走到最近的敌人身边, 等战斗弹出
func _approach() -> Mob:
	var m := _nearest_enemy()
	if m == null:
		return null
	await _tp(m.global_position + Vector2(0, 36))
	for i in 40:
		if _ui().is_open():
			break
		await _wait(0.1)
	return m


## 等到轮到某个队友出招 (指令条出现) 或战斗结束
func _wait_turn(max_t := 14.0) -> void:
	var t := 0.0
	while t < max_t:
		var ui := _ui()
		if not ui.is_open() or (ui._phase == "menu" and ui._actor != null and ui._actor.side == "ally"):
			break
		await _wait(0.1)
		t += 0.1


## 快进: 有法力放武技 (奶妈在有人半血以下时回春), 否则普攻; 集火气血最少的敌人, 打到分出胜负
func _fight(max_actions := 160) -> void:
	var guard := 0
	Engine.time_scale = FAST
	while _ui().is_open() and guard < max_actions:
		await _wait_turn()
		var ui := _ui()
		if not ui.is_open():
			break
		var f := ui._actor
		var kind := "attack"
		if f.skill_kind == "heal":
			for a in ui._fighters:
				if a.side == "ally" and a.alive and a.hp * 2 < a.max_hp and f.mp >= BattleUI.MP_COST:
					kind = "skill"
		elif f.mp >= BattleUI.MP_COST:
			kind = "skill"
		ui._pick(kind)
		if ui._phase == "target":
			var best: BattleUI.Fighter = ui._targets[0]
			for t in ui._targets:
				if kind == "skill" and f.skill_kind == "heal":
					if float(t.hp) / t.max_hp < float(best.hp) / best.max_hp:
						best = t
				elif t.hp < best.hp:
					best = t
			ui._commit(best)
		guard += 1
		await _wait(0.2)
	Engine.time_scale = 1.0
	print("[fight] 行动 ", guard, " 次, 击退 ", Game.bandits_killed, ", 战败面板 ", _map.hud._defeat_open)


func _recruit(id: String) -> void:
	var n: NPC = _map._recruits.get(id)
	if n == null:
		return
	await _tp(n.get_stand_point())
	n.interact(_map.player)
	await _wait(0.5)
	await _close_dialog()
	await _wait(0.5)


func _press_retry() -> void:
	var retry := _map.hud.find_child("RetryButton", true, false) as Button
	if retry != null:
		retry.pressed.emit()
	await _wait(0.8)


## 去水井喝水 (回满全队)。check 为 true 时先把主角打残, 顺便验证井水确实能回血
func _drink_well(check := false) -> void:
	var well: Interactable = _map.get_node_or_null("World/Well1")
	if well == null:
		return
	if check:
		Game.hero().hp = 1
	await _tp(well.get_stand_point())
	well.interact(_map.player)
	await _wait(0.4)
	await _close_dialog()
	await _wait(0.4)
	if check:
		var full := true
		for m in Game.party:
			if m.hp != m.max_hp or m.mp != m.max_mp:
				full = false
		_check("喝井水后全队回满", full)


## 触发场景切换 (自检脚本自己不能被换掉, 所以先把"当前场景"让出来, 旧地图手动释放)
func _leave(do: Callable) -> void:
	var old := _map
	get_tree().current_scene = null
	do.call()
	await _wait(0.7)
	if is_instance_valid(old):
		old.queue_free()
	await _wait(1.4)
	_map = get_tree().current_scene


func _run() -> void:
	var p: Player = _map.player
	await _wait(1.0)
	await _shot("b01_village")
	_stage = "鲁棒性用例"
	await _run_robustness()

	# ================= 新手村: 主线推进到"清剿恶徒" =================
	_stage = "新手村主线"
	_check("任务箭头指向画面外的村长", _map.hud._arrow.visible)
	Game.stage = Game.Stage.HIT_DUMMY
	Game.dummies_hit = 0
	Game.quest_changed.emit()
	var dummy: Node2D = _map.get_node("World/Dummy1")
	await _tp(dummy.global_position + Vector2(0, 30))
	for i in 5:
		await _tap(KEY_J)
		await _wait(0.45)
	_check("木人桩计数到 5", Game.dummies_hit == 5)
	var trainer: NPC = _map.get_node("World/Trainer")
	await _tp(trainer.get_stand_point())
	trainer.interact(p)
	await _wait(0.5)
	await _close_dialog()
	await _wait(0.3)
	_check("教头布置后进入清剿阶段", Game.stage == Game.Stage.CLEAR_BANDITS)
	_check("生成 3 处恶徒", _map._bandits.size() == 3)
	var min_gap := INF
	for i in _map._bandits.size():
		for j in range(i + 1, _map._bandits.size()):
			min_gap = minf(min_gap, _map._bandits[i].global_position.distance_to(_map._bandits[j].global_position))
	_check("三处恶徒相隔 150px 以上", min_gap >= 150.0)
	_check("队伍只有主角一人", Game.party.size() == 1)

	# ================= 第一处: 单人开战 =================
	_stage = "第一处战斗"
	await _approach()
	var ui := _ui()
	_check("靠近恶徒自动开战", ui.is_open() and get_tree().paused)
	_check("单人队伍只有 1 个敌人", ui._fighters.size() == 2 and _enemies_of(ui).size() == 1)
	await _wait(0.8)
	_check("按速度排序, 最快的先出招", ui._order.size() == 2 and ui._order[0].spd >= ui._order[1].spd)
	await _wait_turn()
	_check("轮到队友时指令条自动展开", ui._phase == "menu" and ui._cmd.visible and ui._cmd_buttons.size() == 4)
	_check("回合限时 30 秒", ui._time_left > 28.0 and ui._time_left <= BattleUI.TURN_TIME)
	var actor := ui._actor
	var enemy: BattleUI.Fighter = _enemies_of(ui)[0]
	await _click(enemy.home + Vector2(0, -40))
	_check("点敌人显示属性", ui._info.text.contains(enemy.name) and ui._info.text.contains("武力"))
	await _shot("b02_battle_solo")
	var ehp := enemy.hp
	actor.mp = 10
	await _tap(KEY_1)
	_check("只有 1 个敌人时直接出手", ui._phase != "menu" and ui._phase != "target")
	await _wait(1.2)
	_check("普攻打掉敌人气血", enemy.hp < ehp)
	_check("普攻回复 6 法力", actor.mp == 10 + BattleUI.MP_GAIN)
	# 刚才为了验证回蓝把法力压低了, 这里补回来再继续 (否则后面几回合会打得很吃力)
	actor.mp = actor.max_mp
	ui._refresh_fighter(actor)
	await _fight()
	await _wait(0.8)
	_check("单人击退第 1 处", Game.bandits_killed == 1)
	_check("铜钱 = 5", Game.coins == 5)
	_check("经验 = 15", Game.hero().xp == 15)
	_check("战斗结束后恢复行动", not get_tree().paused and not Game.input_locked)

	# ================= 招募两名队友 =================
	var yan_cell: Vector2i = _map.nav.world_to_cell(_map._recruits["yan"].global_position)
	await _recruit("yan")
	_check("燕小七入队", Game.has_member("yan") and Game.party.size() == 2)
	_check("燕小七在场景里跟随", _map._followers.has("yan"))
	_check("队友入队后原位置恢复可走", not _map.nav.is_solid(yan_cell))
	await _recruit("shen")
	_check("沈青衣入队", Game.has_member("shen") and Game.party.size() == 3)
	await _tp(Vector2(700, 560))
	await _wait(4.0)
	var far := 0.0
	for id: String in _map._followers:
		var a: Ally = _map._followers[id]
		far = maxf(far, a.global_position.distance_to(p.global_position))
	_check("队友跟在玩家身后", far < 110.0)
	await _shot("b03_party_follow")

	# ================= 第二处: 3 人队伍对 3 个敌人 =================
	_stage = "第二处战斗"
	# 下面几回合是演示 (选目标 / 吃金创药 / 超时), 会白白浪费出手; 先临时把全队气血上限调高, 免得演示到一半打输
	var hp_backup: Array = []
	for m in Game.party:
		hp_backup.append([m, m.max_hp])
		m.max_hp *= 3
		m.hp = m.max_hp
	await _wait(0.6)
	await _approach()
	ui = _ui()
	_check("三人队伍有 3 个敌人", ui.is_open() and _enemies_of(ui).size() == 3 and ui._fighters.size() == 6)
	await _wait(0.8)
	var sorted := true
	for i in range(1, ui._order.size()):
		if ui._order[i - 1].spd < ui._order[i].spd:
			sorted = false
	_check("六人按速度从高到低排序", sorted and ui._order.size() == 6)
	var min_dx := INF
	for f in ui._fighters:
		for g in ui._fighters:
			if f.side == g.side and f != g:
				min_dx = minf(min_dx, absf(f.home.x - g.home.x))
	_check("同排间距不小于血条宽度", min_dx >= 84.0)

	# 纯键盘: 数字键选招式 -> 方向键选目标 -> 回车确认
	await _wait_turn()
	actor = ui._actor
	var mp0 := actor.mp
	var targets := _enemies_of(ui)
	var hp0 := targets[1].hp
	await _tap(KEY_2)
	_check("按 2 进入选目标, 指令条收起", ui._phase == "target" and not ui._cmd.visible)
	await _tap(KEY_RIGHT)
	_check("方向键切换目标", ui._target_index == 1)
	await _shot("b04_battle_target")
	await _tap(KEY_ENTER)
	await _wait(1.4)
	_check("回车确认后武技命中", actor.mp == mp0 - BattleUI.MP_COST and (targets[1].hp < hp0 or not targets[1].alive))

	# Esc 取消选目标, 回到指令条
	await _wait_turn()
	if ui.is_open():
		await _tap(KEY_2)
		var was_target := ui._phase == "target"
		await _tap(KEY_ESCAPE)
		_check("Esc 取消选目标回到指令条", was_target and ui._phase == "menu" and ui._cmd.visible)
		await _tap(KEY_1)
		if ui._phase == "target":
			await _click(_enemies_of(ui)[0].home + Vector2(0, -40))
		await _wait(1.2)

	# 金创药: 全队共用, 每人每场 1 次
	await _wait_turn()
	if ui.is_open():
		actor = ui._actor
		actor.hp = maxi(1, actor.hp - 30)
		ui._refresh_all()
		var before := actor.hp
		var items0 := Game.items
		await _tap(KEY_3)
		if ui._phase == "target":
			await _click(actor.home + Vector2(0, -40))
		var healed := false
		for i in 14:
			await _wait(0.1)
			if actor.hp > before:
				healed = true
				break
		_check("金创药回复气血", healed)
		_check("金创药全队共用", Game.items == items0 - 1 and actor.items == 0)

	# 超时自动出招
	await _wait_turn()
	if ui.is_open() and ui._phase == "menu":
		var total := 0
		for f in _enemies_of(ui):
			total += f.hp
		ui._time_left = 0.3
		await _wait(1.8)
		var total2 := 0
		for f in _enemies_of(ui):
			total2 += f.hp
		_check("超时自动普通攻击", total2 < total or not ui.is_open())
	await _fight()
	await _wait(0.8)
	for e in hp_backup:
		var mem: Game.Member = e[0]
		mem.max_hp = e[1]
		mem.hp = mini(mem.hp, mem.max_hp)
	_check("三人击退第 2 处", Game.bandits_killed == 2)
	var rested := true
	for m in Game.party:
		if m.mp != m.max_mp:
			rested = false
	_check("胜利后法力回满", rested)
	_check("全队各得 45 经验 (升 2 级后余 30)", Game.hero().xp == 30)
	_check("主角升到 2 级", Game.hero().level == 2)
	_check("升级得到 2 个可分配点", Game.hero().points == 2 and Game.unspent_points() == 6)

	# ================= 队伍面板: 加点 =================
	_stage = "队伍面板"
	await _tp(Vector2(700, 560))
	await _tap(KEY_C)
	await _wait(0.4)
	_check("按 C 打开队伍面板", _map.hud.is_party_open() and get_tree().paused)
	await _shot("b05_party_panel")
	var atk0 := Game.hero().atk
	var plus := _map.hud._party.find_child("Plus_hero_atk", true, false) as Button
	_check("队伍面板有加点按钮", plus != null and not plus.disabled)
	if plus != null:
		plus.pressed.emit()
	await _wait(0.2)
	_check("加 1 点武力 +3", Game.hero().atk == atk0 + Game.GAIN_ATK)
	# 把剩下的点数也加完 (真实玩家不会留着 5 点不加; 每次按完面板会重建, 所以要重新找按钮)
	var guard_pts := 0
	while Game.unspent_points() > 0 and guard_pts < 20:
		for id: String in ["hero", "yan", "shen"]:
			for attr: String in ["atk", "hp"]:
				if Game.unspent_points() <= 0:
					break
				var btn := _map.hud._party.find_child("Plus_%s_%s" % [id, attr], true, false) as Button
				if btn != null and not btn.disabled:
					btn.pressed.emit()
		guard_pts += 1
	_check("点数加完后无可分配点", Game.unspent_points() == 0)
	await _tap(KEY_C)
	await _wait(0.3)
	_check("再按 C 关闭队伍面板", not _map.hud.is_party_open() and not get_tree().paused)

	# ================= 底部功能选项条: 图标可以直接点 =================
	var func_row: Node = _map.hud._funcbar.get_child(0)
	var party_item := func_row.get_child(0) as Control
	await _click(party_item.get_global_rect().get_center())
	await _wait(0.3)
	_check("点功能条的队伍图标打开队伍面板", _map.hud.is_party_open())
	await _click(party_item.get_global_rect().get_center())
	await _wait(0.3)
	_check("再点一次关闭队伍面板", not _map.hud.is_party_open() and not get_tree().paused)
	var menu_item := func_row.get_child(3) as Control
	await _click(menu_item.get_global_rect().get_center())
	await _wait(0.3)
	_check("点功能条的菜单图标打开暂停菜单", _map.hud._pause.visible and get_tree().paused)
	_map.hud._pause.toggle()
	await _wait(0.3)
	_check("暂停菜单可以关闭", not _map.hud._pause.visible and not get_tree().paused)
	_check("队伍栏在右下角", (_map.hud._party_box.get_global_rect().get_center().x > 480.0
			and _map.hud._party_box.get_global_rect().get_center().y > 250.0))
	_check("功能条水平居中", absf(_map.hud._funcbar.get_global_rect().get_center().x - 320.0) < 2.0)

	# ================= 投降 =================
	await _wait(0.8)
	var b := await _approach()
	ui = _ui()
	_check("第三处开战", ui.is_open())
	await _wait_turn()
	await _tap(KEY_4)
	await _wait(2.0)
	_check("投降后战斗结束", not ui.is_open() and not get_tree().paused)
	_check("投降不计击退", Game.bandits_killed == 2)
	_check("投降后恶徒仍在", is_instance_valid(b) and not b.is_dead)
	await _wait(1.6)
	_check("贴在一起不会立刻再战", not ui.is_open())
	await _tp(b.global_position + Vector2(0, 170))
	await _wait(0.4)
	b = await _approach()
	_check("走远再靠近会重新开战", ui.is_open())

	# ================= 判负 -> 力竭 -> 重整旗鼓 =================
	for f in ui._fighters:
		if f.side == "ally":
			f.hp = 1
			f.member.hp = 1
	ui._refresh_all()
	await _fight(20)
	await _wait(0.3)
	_check("全队气血归零后判负", not ui.is_open())
	await _wait(0.6)
	await _shot("b06_defeat")
	await _press_retry()
	var full := true
	for m in Game.party:
		if m.hp != m.max_hp or m.mp != m.max_mp:
			full = false
	_check("重开后全队回满", full)
	_check("重开后恶徒重新出现", _map._bandits.size() == 3 and Game.bandits_killed == 0)
	_check("重开后回到出生点", p.global_position.distance_to(_map._spawn) < 40.0)

	# ================= 三人打赢三处, 复命 =================
	for n in 3:
		await _wait(1.3)
		await _drink_well(n == 0)
		if await _approach() == null:
			break
		await _fight()
		await _wait(0.8)
	_check("击退 3 处恶徒", Game.bandits_killed == 3)
	_check("进入复命阶段", Game.stage == Game.Stage.REPORT)
	await _tp(trainer.get_stand_point())
	trainer.interact(p)
	await _wait(0.5)
	await _close_dialog()
	await _wait(1.2)
	_check("主线完成", Game.stage == Game.Stage.DONE and Game.wild_unlocked())
	await _shot("b07_quest_complete")

	# ================= 存档 / 读档 =================
	Game.coins = 123
	Game.has_sword = true   # 自检跳过了铁匠, 这里手动佩上剑, 顺便验证读档能还原它
	var saved_items := Game.items
	var saved_level := Game.hero().level
	_check("写入存档", Game.checkpoint() and Game.has_save())
	Game.coins = 0
	Game.items = 0
	Game.has_sword = false
	Game.stage = Game.Stage.MEET_ELDER
	_check("读档成功", Game.load_game())
	_check("读档还原进度与队伍", Game.coins == 123 and Game.items == saved_items and Game.stage == Game.Stage.DONE
			and Game.party.size() == 3 and Game.hero().level == saved_level and Game.has_sword)
	_check("读档后回到村庄", Game.scene == Game.SCENE_VILLAGE)

	# ================= 商店 =================
	_stage = "商店"
	var smith: NPC = _map.get_node("World/Smith")
	await _tp(smith.get_stand_point())
	smith.interact(p)
	await _wait(0.4)
	await _close_dialog()
	await _wait(0.4)
	_check("铁匠对话后打开商店", _map.hud.is_shop_open() and Game.input_locked)
	Game.coins = 200
	_map.hud._shop._refresh()
	var shop: ShopUI = _map.hud._shop
	var items_before := Game.items
	shop._buttons[0].pressed.emit()
	_check("买金创药", Game.items == items_before + 1 and Game.coins == 185)
	var hero_atk := Game.hero().atk
	shop._buttons[1].pressed.emit()
	_check("买磨刀石: 全队武力 +2", Game.hero().atk == hero_atk + 2 and Game.coins == 135)
	_check("永久强化买一次涨一次价", Game.price_of("atk") == 75)
	await _wait(0.3)
	await _shot("b08_shop")
	await _tap(KEY_ESCAPE)
	await _wait(0.3)
	_check("Esc 关闭商店并恢复输入", not _map.hud.is_shop_open() and not Game.input_locked)

	# ================= 村北山道口 -> 荒野 =================
	_stage = "山道口传送"
	var portal: Portal = _map.get_node("World/WildPortal")
	await _tp(portal.get_stand_point())
	await _wait(0.5)
	await _shot("b09_portal")
	await _leave(portal.interact.bind(p))
	_check("山道口传送到苍狼岭", _map != null and _map.name == "Wild")
	if _map == null or _map.name != "Wild":
		_finish()
		return
	_run_wild()


func _run_wild() -> void:
	_stage = "荒野"
	var p: Player = _map.player
	var hud = _map.hud
	await _wait(1.0)
	await _shot("w01_wild_camp")
	var mobs := _enemies()
	_check("荒野生成了全部据点", mobs.size() == 21)
	var all_meta := true
	for m in mobs:
		if _kind_of(m) == "" or (m as Monster).level < 1 or m.encounter.is_empty():
			all_meta = false
	_check("每个据点都带种类与等级", all_meta)
	_check("地图尺寸 56x40", _map.map_size == Vector2i(56, 40))
	var before: Array[Vector2] = []
	for m in mobs:
		before.append(m.global_position)
	await _wait(5.0)
	var moved := 0
	for i in mobs.size():
		if mobs[i].global_position.distance_to(before[i]) > 4.0:
			moved += 1
	_check("野兽会四处游荡", moved >= 3)
	await _shot("w02_wild_meadow")

	# ---- 靠近山狼: 追击 -> 开战 ----
	_stage = "狼群"
	var wolf: Mob = null
	var best := INF
	for m in _enemies():
		if _kind_of(m) == "wolf":
			var d := m.global_position.distance_to(p.global_position)
			if d < best:
				best = d
				wolf = m
	await _tp(wolf.global_position + Vector2(0, 120))
	await _wait(0.3)
	_check("靠近时山狼会追过来", wolf._chasing)
	for i in 40:
		if _ui().is_open():
			break
		await _wait(0.1)
	var ui := _ui()
	_check("追上后开战", ui.is_open())
	_check("杂兵数量 = 队伍人数", ui.is_open() and _enemies_of(ui).size() == 3)
	_check("用的是荒野战斗背景", ui.is_open() and ui._bg.texture.resource_path == Bestiary.BG_WILD)
	await _wait(0.9)
	await _shot("w03_wolf_battle")
	var coins0 := Game.coins
	var kills0 := Game.kills
	await _fight()
	await _wait(0.8)
	_check("击退狼群: 击倒数 +1", Game.kills == kills0 + 1)
	_check("狼群掉落 3 x 3 铜钱", Game.coins == coins0 + 9)
	_check("被击倒的野兽倒地消失", is_instance_valid(wolf) and wolf.is_dead and not wolf.is_in_group("enemy"))
	await _wait(0.8)
	_check("倒地后不再显示", is_instance_valid(wolf) and not wolf.visible)

	# ---- 重生 ----
	_stage = "重生"
	await _tp(_map._spawn)
	wolf._respawn_left = 0.1
	await _wait(0.6)
	_check("过一阵子在出生点重生", is_instance_valid(wolf) and not wolf.is_dead and wolf.visible
			and wolf.global_position.distance_to(wolf.home) < 2.0 and wolf.is_in_group("enemy"))

	# ---- 越级挑战白虎: 力竭 -> 回营地 ----
	_stage = "白虎"
	var tiger: Mob = null
	for m in _enemies():
		if _kind_of(m) == "tiger":
			tiger = m
	await _tp(tiger.global_position + Vector2(0, 36))
	for i in 40:
		if _ui().is_open():
			break
		await _wait(0.1)
	ui = _ui()
	_check("白虎开战", ui.is_open() and _enemies_of(ui).size() == 1)
	await _wait(0.9)
	await _shot("w04_tiger_battle")
	for f in ui._fighters:
		if f.side == "ally":
			f.hp = 1
			f.member.hp = 1
	ui._refresh_all()
	await _fight(20)
	await _wait(0.4)
	_check("打不过白虎, 全队力竭", not ui.is_open() and hud._defeat_open)
	await _wait(0.4)
	await _shot("w05_wild_defeat")
	await _press_retry()
	var full := true
	for m in Game.party:
		if m.hp != m.max_hp or m.mp != m.max_mp:
			full = false
	_check("力竭后回营地并回满", full and p.global_position.distance_to(_map._spawn) < 40.0 and not get_tree().paused)
	_check("没有损失击倒数", Game.kills == kills0 + 1)

	# ---- 营地: 篝火 / 猎户 ----
	_stage = "营地"
	var fire: Campfire = _map.get_node("World/Campfire")
	await _tp(fire.get_stand_point())
	await _wait(0.6)
	await _shot("w06_campfire")
	Game.hero().hp = 1
	fire.interact(p)
	await _wait(0.3)
	_check("篝火回满全队并存档", Game.hero().hp == Game.hero().max_hp and Game.has_save())
	var hunter: NPC = _map.get_node("World/Hunter")
	await _tp(hunter.get_stand_point())
	hunter.interact(p)
	await _wait(0.4)
	await _close_dialog()
	await _wait(0.4)
	_check("猎户对话后打开商店", hud.is_shop_open())
	await _shot("w07_hunter_shop")
	await _tap(KEY_ESCAPE)
	await _wait(0.3)
	_check("关闭商店后恢复输入", not hud.is_shop_open() and not Game.input_locked)

	# ---- 存档记着在荒野, 回村 ----
	_stage = "回村"
	_check("存档记着当前地图", Game.checkpoint() and Game.scene == Game.SCENE_WILD)
	var back: Portal = _map.get_node("World/Portal")
	await _tp(back.get_stand_point())
	await _leave(back.interact.bind(p))
	_check("营地传送口回到青石村", _map != null and _map.name == "Village")
	_finish()


## 鲁棒性用例: 故意喂坏数据 / 坏存档, 确认游戏不会崩、不会卡死、不会把玩家锁在输入锁里。
## 这些用例会触发报错日志, 所以临时关掉引擎的错误打印; 跑完把状态恢复成开局。
func _run_robustness() -> void:
	var quiet := Engine.print_error_messages
	Engine.print_error_messages = false
	# ---- 数据表 ----
	_check("角色 / 商店 / 场景数据自检通过", Game.validate_data().is_empty())
	_check("敌人 / 据点数据自检通过", Bestiary.validate().is_empty())
	# ---- 输入锁 ----
	Game.clear_input_locks()
	Game.lock_input("a")
	Game.lock_input("b")
	Game.unlock_input("a")
	_check("输入锁按令牌各自计数", Game.input_locked)
	Game.unlock_input("b")
	_check("全部放手后恢复输入", not Game.input_locked)
	# ---- 敌人数据 ----
	_check("未知物种不会崩", Bestiary.make_enemy("不存在的物种", 1).is_empty())
	_check("未知据点不会崩", Bestiary.wild_pack("不存在的据点", 1, 3).is_empty())
	_check("空遭遇被判定为无效", not Bestiary.is_valid_encounter({}))
	var dirty := {"title": 123, "bg": "res://没有这张图.png", "exp": -10, "enemies": [
			{"max_hp": 999999, "hp": -5, "atk": "abc", "spd": -3, "level": 9999}, "垃圾条目", {"max_hp": 0}]}
	var clean := Bestiary.sanitize_encounter(dirty)
	var e0: Dictionary = clean["enemies"][0] if not clean.is_empty() else {}
	_check("坏遭遇被修正成一份合法遭遇", Bestiary.is_valid_encounter(clean) and (clean["enemies"] as Array).size() == 1
			and int(e0.get("max_hp", 0)) == Bestiary.STAT_CAP and int(e0.get("hp", 0)) >= 1
			and int(e0.get("spd", 0)) >= 1 and str(clean["bg"]) == Bestiary.BG_ARENA)
	_check("编队人数有上限", (Bestiary.wild_pack("wolf", 1, 99)["enemies"] as Array).size() == Bestiary.MAX_PACK)
	# ---- 战斗面板 ----
	var was_paused := get_tree().paused
	_check("战斗面板拒绝无效遭遇", not _map.hud._battle.open({}) and not _map.hud._battle.is_open())
	_check("拒绝后不暂停、不锁输入", get_tree().paused == was_paused and not Game.input_locked)
	# ---- 商店 / 队伍 / 美术 ----
	_check("买不存在的东西会失败而不是崩", not bool(Game.buy("不存在").get("ok", true)) and Game.coins == 0)
	_check("不存在的队友入队返回空", Game.add_member("不存在的人") == null and Game.party.size() == 1)
	_check("非法美术种类不会崩", Game.art("hero", "不存在") == "")
	# ---- 寻路 ----
	_check("越界的格子会夹回地图内", _map.nav.is_in_bounds(_map.nav.nearest_free(Vector2i(-50, -50)))
			and _map.nav.is_in_bounds(_map.nav.nearest_free(Vector2i(9999, 9999))))
	_check("没初始化过的寻路器不出错", Pathfinder.new().find_path(Vector2.ZERO, Vector2(100, 100)).is_empty())
	# ---- 场景切换 ----
	Game.goto_scene("res://scenes/没有这个场景.tscn")
	await _wait(0.2)
	_check("切换到不存在的场景被拒绝且不锁输入", not Game.input_locked and is_instance_valid(_map))
	# ---- 存档 ----
	var path := Game.save_path
	var bak := path + Game.SAVE_BACKUP_SUFFIX
	var tmp := path + Game.SAVE_TEMP_SUFFIX
	Game.coins = 77
	Game.checkpoint()
	Game.coins = 88
	Game.checkpoint()
	_check("存档写入后留有备份、不留临时文件", FileAccess.file_exists(path) and FileAccess.file_exists(bak)
			and not FileAccess.file_exists(tmp))
	_write_text(path, "{ 这不是 JSON")
	_check("主存档损坏时自动改读备份", Game.load_game() and Game.coins == 77)
	var healed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check("读备份后把备份扶正为主存档", typeof(healed) == TYPE_DICTIONARY
			and int((healed as Dictionary).get("coins", -1)) == 77 and FileAccess.file_exists(bak))
	Game.in_game = true
	Game.coins = 66
	Game.checkpoint()        # 再存一次, 让备份里也有一份好档
	_write_text(path, "{ 也不是 JSON")
	_write_text(bak, "[1, 2, 3]")
	_check("两份都坏了: 读档失败且原文件保留", not Game.load_game()
			and FileAccess.get_file_as_string(path) == "{ 也不是 JSON")
	Game.in_game = true
	Game.coins = 55
	Game.checkpoint()
	var newer := FileAccess.get_file_as_string(path).replace("\"version\": %d" % Game.SAVE_VERSION,
			"\"version\": %d" % (Game.SAVE_VERSION + 1))
	_write_text(path, newer)
	_write_text(bak, newer)
	Game.coins = 0
	_check("版本更新的存档被拒绝且不被覆盖", not Game.load_game() and Game.coins == 0
			and FileAccess.get_file_as_string(path) == newer)
	var bad := {"version": Game.SAVE_VERSION, "scene": Game.SCENE_WILD, "stage": 999, "coins": -50, "items": 1e12,
			"party": [{"id": "hero", "level": 999, "max_hp": -5, "hp": 999999, "atk": "abc", "spd": 0},
					{"id": "查无此人", "level": 3}, "垃圾"],
			"upgrades": {"atk": -3}}
	_write_text(path, JSON.stringify(bad))
	var ok := Game.load_game()
	var h := Game.hero()
	_check("坏数值的存档能读且被夹回范围", ok and Game.stage == Game.Stage.DONE and Game.coins == 0
			and Game.items == Game.COUNT_CAP and Game.party.size() == 1 and h.level == Game.MAX_LEVEL
			and h.max_hp == 1 and h.hp == 1 and h.spd == 1 and int(Game.upgrades.get("atk", -1)) == 0
			and Game.scene == Game.SCENE_WILD)
	# ---- 收尾: 恢复成开局状态 ----
	Game.reset()
	Game.in_game = true
	Game.delete_save()
	Engine.print_error_messages = quiet


func _finish() -> void:
	Game.delete_save()
	print("[result] 失败项: ", _fails if not _fails.is_empty() else "无")
	get_tree().quit(1 if not _fails.is_empty() else 0)
