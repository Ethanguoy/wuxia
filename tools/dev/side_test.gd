extends Node
## 开发用：支线任务的完整流程测试（接任务 → 达成目标 → 复命 → 领奖励）。
## 运行：godot --headless --path . res://tools/dev/side_test.tscn
## 不打怪、不跑图：目标用"直接给物品 / 直接记击杀 / 真的通关一层塔和一次擂台"达成，
## 验证的是 NPC 的接任务与复命、任务状态流转、奖励发放这些逻辑本身。
## 用单独的存档文件，不碰玩家存档。全部通过时退出码为 0。

const SIDE_IDS := ["s001", "s002", "s003", "s004", "s005", "s006", "s007", "s008", "s009", "s010"]

var _fail := 0
var _pass := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Engine.time_scale = 6.0
	_detach.call_deferred()


## 把自己挂到根节点下：之后切换场景不会把这个驱动节点换掉
func _detach() -> void:
	var root := get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	get_tree().create_timer(150.0, true, false, true).timeout.connect(func() -> void:
		print("[side_test] 超时")
		get_tree().quit(2))
	_run()


func _check(what: String, ok: bool) -> void:
	if ok:
		_pass += 1
	else:
		_fail += 1
		print("[side_test] 失败: ", what)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true).timeout


## 等场景切换结束、对话框说完
func _settle() -> void:
	for i in 600:
		if not is_instance_valid(Game.hud) or not is_instance_valid(Game.field) or Game._switching:
			await _wait(0.1)
			continue
		if Game.hud._dialog.is_open():
			Game.hud._dialog.advance()
			await _wait(0.08)
			continue
		return
	push_error("[side_test] 等不到画面安静下来")


func _npc(id: String) -> NPC:
	for n in get_tree().get_nodes_in_group("npc"):
		var npc := n as NPC
		if npc != null and npc.npc_id == id:
			return npc
	return null


## 站到 NPC 面前跟他说一次话（把话说完）
func _talk(id: String) -> void:
	var npc := _npc(id)
	if npc == null:
		return
	var field: FieldMap = Game.field
	var want := npc.global_position + Vector2(0, 26)
	field.player.stop()
	field.player.global_position = field.nav.cell_to_world(field.nav.nearest_free(field.nav.world_to_cell(want)))
	await _wait(0.1)
	npc.interact(field.player)
	await _wait(0.2)
	await _settle()
	await _wait(0.2)


func _run() -> void:
	Game.save_path = "user://side_test.json"
	Game.delete_save()
	Game.reset()
	Game.in_game = true
	Game.stage = Game.Stage.DONE
	for id: String in ["yan", "shen", "tie", "mo", "ye"]:
		Game.add_member(id, true)
	for m in Game.all_members():
		m.level = 25
		m.points = 0
	Game.coins = 1000
	for qid: String in Quests.MAIN_ORDER:          # 主线全部算完成, 让支线都够条件
		Game.quests[qid] = {"state": Quests.Q_DONE, "count": 1}
	for mid: String in ["town", "fort", "swamp", "snow", "mech"]:
		Game.flags["map_" + mid] = true
	Game._auto_accept()
	Game.goto_map("town")
	await _wait(1.0)
	await _settle()

	for qid: String in SIDE_IDS:
		var q := Quests.def(qid)
		var name := str(q.get("name", qid))
		var giver := str(q.get("giver", ""))
		_check("%s 有定义" % qid, not q.is_empty())
		if q.is_empty():
			continue
		_check("%s 发任务的人在本图: %s" % [qid, giver], _npc(giver) != null)
		if Game.quest_state(qid) == Quests.Q_NONE:
			_check("%s 够条件接取" % qid, Game.quest_available(qid))
			await _talk(giver)
		else:
			# 同一个 NPC 连着发两个任务时, 后一个会在前一次对话里顺手接下
			_check("%s 已经在之前的对话里接下" % qid, Game.quest_state(qid) == Quests.Q_ACTIVE)
		_check("%s 领到任务" % qid, Game.quest_state(qid) == Quests.Q_ACTIVE)
		if Game.quest_state(qid) != Quests.Q_ACTIVE:
			continue

		# 达成目标
		var target := str(q.get("target", ""))
		var count := int(q.get("count", 1))
		var coins_before := Game.coins
		var gear_before := Game.gear.size()
		match str(q.get("type", "")):
			"collect":
				Game.add_item(target, count, true)
			"kill":
				Game.quest_event("kill", target, count)
			"flag":
				if target == "tower_3":
					Game.tower_floor = 2
					Game.tower_win()                 # 真的通关第 3 层
				elif target == "arena_1":
					Game.arena_win(0)                # 真的赢下第一档
				else:
					Game.quest_event("flag", target)
		_check("%s 目标达成后待复命" % qid, Game.quest_state(qid) == Quests.Q_READY)

		await _talk(giver)
		_check("%s 复命后完成" % qid, Game.quest_state(qid) == Quests.Q_DONE)
		var r: Dictionary = q.get("rewards", {})
		_check("%s 铜钱到账" % qid, Game.coins == coins_before + int(r.get("coins", 0)) + _side_coin_gain(qid))
		for item_id: String in (r.get("items", {}) as Dictionary):
			_check("%s 奖励物品到账: %s" % [qid, item_id], Game.item_count(item_id) >= int((r["items"] as Dictionary)[item_id]))
		_check("%s 奖励装备到账" % qid, Game.gear.size() == gear_before + (r.get("gear", []) as Array).size())
		if str(q.get("type", "")) == "collect":
			_check("%s 收集物被收走" % qid, Game.item_count(target) == 0)
		print("[side_test] %s %s 通过" % [qid, name])

	Game.delete_save()
	print("[side_test] 通过 %d 项，失败 %d 项" % [_pass, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


## 试炼塔第 3 层 / 擂台第一档通关时本身也发铜钱
func _side_coin_gain(qid: String) -> int:
	if qid == "s006":
		return int(((Quests.TOWER[2] as Dictionary).get("rewards", {}) as Dictionary).get("coins", 0))
	if qid == "s007":
		return int(((Quests.ARENA[0] as Dictionary).get("rewards", {}) as Dictionary).get("coins", 0))
	return 0
