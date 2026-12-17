extends Node
## 自动通关机器人：从新游戏一路打主线到结局（可选顺路做支线）。
## 用途：验证任务链走得通、数值不卡死，并估算游戏时长。
##
## 运行：godot --headless --path . res://tools/dev/story_bot.tscn -- --speed=4 --side=1
##   --speed=N   引擎时间倍率（默认 4；统计的是"游戏内时间"，与倍率无关）
##   --side=1    顺路做支线
##   --out=路径  报告写到哪个文件（默认 user://story_bot_report.json）
##   --from=主线id  跳过前面的主线, 从这条主线开始跑 (之前的主线算完成, 队伍等级取它的门槛)
##   --verbose   打印每一步的决定
##
## 机器人是瞬移的，所以跑路时间按寻路距离另行估算后加上去。
## 退出码：0 = 打到结局；1 = 卡住或没打完；2 = 超时。

const MAX_STEPS := 8000
const WALK_SPEED := 150.0          ## 点击寻路的移动速度 (player.click_speed)
const IDLE_LIMIT := 600            ## 连续这么多步（每步 0.5 秒）没事可做就算卡住
const TIMEOUT := 3000.0            ## 真实时间上限（秒）
## 自动加点：按顺序循环
const BUILD := {
	"hero": ["atk", "atk", "spd", "hp"],
	"yan": ["atk", "atk", "spd", "hp"],
	"shen": ["mp", "mp", "hp", "atk"],
	"tie": ["hp", "hp", "atk"],
	"mo": ["atk", "spd", "hp", "atk"],
	"ye": ["atk", "atk", "spd", "hp"],
}
## 地图之间的路（走传送口）
const ROUTES := {
	"village": {"wild": "wild"},
	"wild": {"village": "village", "town": "town"},
	"town": {"wild": "wild", "fort": "fort", "swamp": "swamp", "snow": "snow", "mech": "mech"},
	"fort": {"town": "town"},
	"swamp": {"town": "town"},
	"snow": {"town": "town"},
	"mech": {"town": "town"},
}
## 练级点（越靠后越适合高等级）
const HUNT_GROUNDS := ["wild", "fort", "swamp", "snow", "mech"]

var _speed := 4.0
var _side := false
var _out := "user://story_bot_report.json"
var _game_time := 0.0            ## 游戏内时间（秒）
var _walk_time := 0.0            ## 估算的跑路时间（秒）
var _steps := 0
var _idle := 0
var _misses := 0                 ## 贴近了野兽却没开战的次数
var _battles := 0
var _wins := 0
var _losses := 0
var _battle_start := 0.0
var _battle_time := 0.0
var _hud_seen: Node = null
var _battle_hooked := false
var _last_main := ""
var _quest_started := 0.0
var _quest_log: Array = []       ## [任务 id, 名字, 用时(秒), 当时等级]
var _drop_index := {}            ## 物品 -> 掉落它的物种
var _stuck_why := ""
var _result := "未完成"
var _verbose := false
var _from := ""                   ## 从哪条主线开始 (见 --from)
const PARTY_PRIORITY := ["hero", "shen", "tie", "mo", "ye", "yan"]   ## 满 4 人上阵时谁先上


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--speed="):
			_speed = maxf(1.0, float(a.get_slice("=", 1)))
		elif a.begins_with("--side="):
			_side = a.get_slice("=", 1) == "1"
		elif a.begins_with("--out="):
			_out = a.get_slice("=", 1)
		elif a.begins_with("--from="):
			_from = a.get_slice("=", 1)
		elif a == "--verbose":
			_verbose = true
	for sp: String in Bestiary.SPECIES:
		for d: Variant in ((Bestiary.SPECIES[sp] as Dictionary).get("drops", []) as Array):
			if typeof(d) == TYPE_DICTIONARY:
				var id := str((d as Dictionary).get("id", ""))
				if not _drop_index.has(id):
					_drop_index[id] = []
				(_drop_index[id] as Array).append(sp)
	_detach.call_deferred()


## 把自己挂到根节点下：之后切换场景不会把这个驱动节点换掉
func _detach() -> void:
	var root := get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	seed(20261217)
	Engine.time_scale = _speed
	_watchdog()
	_run()


func _process(delta: float) -> void:
	_game_time += delta


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true).timeout


func _watchdog() -> void:
	await get_tree().create_timer(TIMEOUT, true, false, true).timeout
	_stuck_why = "超时（真实时间 %d 秒）" % int(TIMEOUT)
	_report()
	get_tree().quit(2)


# =====================================================================
#  主循环
# =====================================================================
func _run() -> void:
	Game.save_path = "user://story_bot_save.json"      # 用单独的存档文件, 不碰玩家的存档
	Game.reset()
	Game.delete_save()
	Game.in_game = true
	if _from != "":
		_setup_midgame()
		Game.goto_map("town")
	else:
		Game.goto_scene(Game.SCENE_VILLAGE)
	await _wait(1.0)
	while _steps < MAX_STEPS:
		_steps += 1
		await _settle()
		if not is_instance_valid(Game.field) or not is_instance_valid(Game.hud):
			await _wait(0.3)
			continue
		if _verbose:
			print("[dbg] settle 返回")
		_housekeeping()
		if _verbose:
			print("[dbg] housekeeping 完成")
		var act := _decide()
		var kind := str(act.get("t", "idle"))
		if kind == "end":
			_result = "通关"
			break
		if kind == "idle":
			_idle += 1
			if _verbose and _idle % 20 == 1:
				print("[idle] %s" % str(act.get("why", "")))
			if _idle > IDLE_LIMIT:
				_stuck_why = str(act.get("why", "没事可做"))
				break
			# 野兽倒下后, 玩家站在它老窝旁边它是不会重生的: 干等的时候挪到离野兽最远的空地
			if _idle % 30 == 1:
				_move_away_from_dead()
			await _wait(0.5)
			continue
		_idle = 0
		if _verbose:
			print("[step] %s  %s" % [Game.field.map_id(), str(act)])
		await _do(act)
	if _result == "未完成" and _stuck_why == "":
		_stuck_why = "步数用完"
	_report()
	Game.delete_save()
	get_tree().quit(0 if _result == "通关" else 1)


## 等画面"安静"下来：没有切换、没有对话、没有战斗、没有力竭面板
func _settle() -> void:
	if _verbose:
		print("[dbg] settle 进入")
	for i in 4000:
		if _verbose and i % 100 == 99:
			print("[settle] 等了 %d 轮: 切换=%s 力竭=%s 对话=%s 战斗=%s 暂停=%s" % [
				i + 1, Game._switching, Game.hud._defeat_open if is_instance_valid(Game.hud) else "?",
				Game.hud._dialog.is_open() if is_instance_valid(Game.hud) else "?",
				Game.hud._battle.is_open() if is_instance_valid(Game.hud) else "?", get_tree().paused])
		if not is_instance_valid(Game.hud) or not is_instance_valid(Game.field):
			await _wait(0.1)
			continue
		var hud := Game.hud
		if hud != _hud_seen:
			_hud_seen = hud
			_battle_hooked = false
		if Game._switching:
			await _wait(0.1)
			continue
		if hud._defeat_open:
			var retry := hud.find_child("RetryButton", true, false) as Button
			if retry != null:
				retry.pressed.emit()
			await _wait(0.3)
			continue
		if hud._dialog.is_open():
			hud._dialog.advance()
			await _wait(0.06)
			continue
		var ui: BattleUI = hud._battle
		if ui.is_open():
			if not _battle_hooked:
				_battle_hooked = true
				_battles += 1
				_battle_start = _game_time
				ui.finished.connect(_on_battle, CONNECT_ONE_SHOT)
			ui.set_auto(true)
			Engine.time_scale = _speed
			await _wait(0.2)
			continue
		_battle_hooked = false
		if get_tree().paused:
			await _wait(0.1)
			continue
		return


func _on_battle(result: String, _info: Dictionary) -> void:
	_battle_hooked = false
	_battle_time += _game_time - _battle_start
	if result == "win":
		_wins += 1
	else:
		_losses += 1
	print("[battle] 第 %d 场 %s  %s  等级 %d  地图 %s  用时 %.0f 秒" % [
		_battles, "胜" if result == "win" else "负", _enc_title(), Game.max_level(),
		Game.field.map_id() if is_instance_valid(Game.field) else "?", _game_time - _battle_start])


func _enc_title() -> String:
	var ui := Game.hud._battle if is_instance_valid(Game.hud) else null
	return str(ui._enc.get("title", "")) if ui != null else ""


# =====================================================================
#  决策：下一步做什么
# =====================================================================
func _decide() -> Dictionary:
	var map: String = Game.field.map_id()
	_track_main()
	# ---- 序章（新手村）----
	if Game.stage < Game.Stage.DONE:
		match Game.stage:
			Game.Stage.MEET_ELDER:
				return {"t": "talk", "id": "elder"}
			Game.Stage.MEET_SMITH:
				return {"t": "talk", "id": "smith"}
			Game.Stage.MEET_TRAINER, Game.Stage.DUMMY_DONE, Game.Stage.REPORT:
				return {"t": "talk", "id": "trainer"}
			Game.Stage.HIT_DUMMY:
				return {"t": "dummy"}
			Game.Stage.CLEAR_BANDITS:
				var r := _recruit_act()
				return r if not r.is_empty() else {"t": "fight_any"}
	if map == "village":
		var r := _recruit_act()
		if not r.is_empty():
			return r
	var main_act := _main_act()
	if _side:
		var s := _side_act(main_act)
		if not s.is_empty():
			return s
	return main_act


func _main_act() -> Dictionary:
	var qid := Game.current_main()
	if qid == "" or Game.has_flag("ending"):
		return {"t": "end"}
	var q := Quests.def(qid)
	var st := Game.quest_state(qid)
	if st == Quests.Q_NONE:
		return _grind_act(qid)
	if st == Quests.Q_READY:
		var who := str(q.get("turn_in", ""))
		if who != "":
			return _goto_npc(who)
	match str(q.get("type", "")):
		"talk":
			return _goto_npc(str(q.get("target", "")))
		"kill":
			return _hunt(str(q.get("target", "")))
		"reach":
			return _travel(str(q.get("target", "")))
		"collect":
			return _collect(str(q.get("target", "")), int(q.get("count", 1)))
		"level":
			return _grind_act(qid)
	return {"t": "idle", "why": "主线 %s 的类型 %s 机器人不会做" % [qid, str(q.get("type", ""))]}


## 支线：能接就接、能交就交、目标在本图就顺手打；主线下一步也是赶路时，绕路去做
func _side_act(main_act: Dictionary) -> Dictionary:
	var map: String = Game.field.map_id()
	for id: String in Quests.DEFS:
		var q := Quests.def(id)
		if bool(q.get("main", false)):
			continue
		var st := Game.quest_state(id)
		var giver := str(q.get("giver", ""))
		if st == Quests.Q_NONE and giver != "" and Game.quest_available(id) and _npc(giver) != null:
			return {"t": "talk", "id": giver}
		if st == Quests.Q_READY:
			var who := str(q.get("turn_in", giver))
			if who != "" and _npc(who) != null:
				return {"t": "talk", "id": who}
		if st != Quests.Q_ACTIVE:
			continue
		var act := {}
		match str(q.get("type", "")):
			"kill":
				act = _hunt(str(q.get("target", "")))
			"collect":
				act = _collect(str(q.get("target", "")), int(q.get("count", 1)))
		if act.is_empty() or str(act.get("t", "")) == "idle":
			continue
		if str(act["t"]) == "fight" or str(main_act.get("t", "")) == "travel":
			return act
	return {}


func _recruit_act() -> Dictionary:
	for id: String in ["yan", "shen"]:
		if not Game.has_member(id) and _npc(id) != null:
			return {"t": "talk", "id": id}
	return {}


func _goto_npc(id: String) -> Dictionary:
	if _npc(id) != null:
		return {"t": "talk", "id": id}
	var dest := Game.zone_of_target("npc", id)
	if dest != "" and dest != Game.field.map_id():
		return _travel(dest)
	return {"t": "idle", "why": "找不到 NPC " + id}


func _hunt(species: String) -> Dictionary:
	var mob := _pick_mob([species])
	if mob != null:
		return {"t": "fight", "mob": mob}
	var dest := Game.zone_of_target("mob", species)
	if dest != "" and dest != Game.field.map_id():
		return _travel(dest)
	return {"t": "idle", "why": "等 %s 重生" % species}


func _collect(item: String, need: int) -> Dictionary:
	if Game.item_count(item) >= need:
		return {"t": "idle", "why": "%s 够了但任务没刷新" % item}
	var list: Array = _drop_index.get(item, [])
	var mob := _pick_mob(list)
	if mob != null:
		return {"t": "fight", "mob": mob}
	for sp: Variant in list:
		var dest := Game.zone_of_target("mob", str(sp))
		if dest != "" and dest != Game.field.map_id():
			return _travel(dest)
	return {"t": "idle", "why": "不知道 %s 哪里掉" % item}


## 等级不够接下一条主线：找野兽练级
func _grind_act(qid: String) -> Dictionary:
	var need := int(Quests.def(qid).get("min_level", 0))
	if Game.max_level() >= need:
		return {"t": "idle", "why": "等级够了但 %s 没接上" % qid}
	var map: String = Game.field.map_id()
	var mob := _pick_mob([], true)
	if mob != null:
		return {"t": "fight", "mob": mob}
	for i in range(HUNT_GROUNDS.size() - 1, -1, -1):
		var id: String = HUNT_GROUNDS[i]
		if Game.map_unlocked(id):
			return _travel(id)
	return {"t": "idle", "why": "没地方练级"}


func _travel(dest: String) -> Dictionary:
	if dest == Game.field.map_id():
		return {"t": "idle", "why": "已经在 %s, 但到达任务没完成" % dest}
	var hop := _next_hop(Game.field.map_id(), dest)
	if hop == "":
		return {"t": "idle", "why": "没有路去 " + dest}
	for n in get_tree().get_nodes_in_group("portal"):
		var p := n as Portal
		if p != null and p.to_map == hop:
			return {"t": "portal", "node": p}
	return {"t": "idle", "why": "地图 %s 上没有去 %s 的传送口" % [Game.field.map_id(), hop]}


## 从 from 到 to 的下一跳（广度优先）
func _next_hop(from: String, to: String) -> String:
	if from == to:
		return ""
	var prev := {from: ""}
	var queue: Array[String] = [from]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for nxt: String in (ROUTES.get(cur, {}) as Dictionary):
			if prev.has(nxt):
				continue
			prev[nxt] = cur
			if nxt == to:
				var step := to
				while prev[step] != from:
					step = prev[step]
				return step
			queue.append(nxt)
	return ""


# =====================================================================
#  执行
# =====================================================================
func _do(act: Dictionary) -> void:
	var field: FieldMap = Game.field
	var player: Player = field.player
	match str(act.get("t", "")):
		"talk":
			var npc := _npc(str(act.get("id", "")))
			if npc == null:
				return
			await _goto(npc.global_position + Vector2(0, 26))
			npc.interact(player)
			await _wait(0.3)
		"portal":
			var p: Portal = act.get("node")
			if not is_instance_valid(p):
				return
			await _goto(p.global_position + Vector2(0, 30))
			p.interact(player)
			await _wait(0.5)
		"fight", "fight_any":
			var mob: Mob = act.get("mob")
			if str(act["t"]) == "fight_any":
				mob = _pick_mob([])
			if mob == null or not is_instance_valid(mob) or mob.is_dead:
				return
			await _goto(mob.global_position + Vector2(0, 12))
			var opened := false
			for i in 40:
				if Game.hud._battle.is_open():
					opened = true
					break
				await _wait(0.1)
			if opened:
				_misses = 0
			else:
				# 贴上去却没开战（多半是这只野兽刚打完还没"重新警戒"）：走远一点再来
				_misses += 1
				if _misses >= 3:
					_misses = 0
					player.stop()
					player.global_position = field.nav.cell_to_world(field.nav.nearest_free(Vector2i(2, 2)))
					await _wait(0.5)
		"dummy":
			var best: Node2D = null
			var best_d := INF
			for n in get_tree().get_nodes_in_group("dummy"):
				var d := n as Node2D
				if d != null and d.global_position.distance_to(player.global_position) < best_d:
					best_d = d.global_position.distance_to(player.global_position)
					best = d
			if best == null:
				return
			await _goto(best.global_position + Vector2(0, 30))
			player.try_attack()
			await _wait(0.5)


## 瞬移到目标旁边；按寻路距离记一笔跑路时间
func _goto(pos: Vector2) -> void:
	var field: FieldMap = Game.field
	var player: Player = field.player
	var path := field.nav.find_path(player.global_position, pos)
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	_walk_time += length / WALK_SPEED
	player.stop()
	player.global_position = field.nav.cell_to_world(field.nav.nearest_free_near(pos))
	await _wait(0.15)


## 挪到离所有"倒下的野兽的老窝"最远的空地 (野兽只在玩家离老窝 140 像素以外时才重生)
func _move_away_from_dead() -> void:
	var field: FieldMap = Game.field
	var dead: Array[Vector2] = []
	for n in get_tree().get_nodes_in_group("enemy"):
		var m := n as Mob
		if m != null:
			dead.append(m.home)
	if dead.is_empty():
		return
	var best := Vector2i(-1, -1)
	var best_d := -1.0
	for y in range(1, field.map_size.y - 1):
		for x in range(1, field.map_size.x - 1):
			var c := Vector2i(x, y)
			if field.nav.is_solid(c):
				continue
			var p := field.nav.cell_to_world(c)
			var d := INF
			for h in dead:
				d = minf(d, p.distance_to(h))
			if d > best_d:
				best_d = d
				best = c
	if best.x >= 0:
		field.player.stop()
		field.player.global_position = field.nav.cell_to_world(best)


func _npc(id: String) -> NPC:
	for n in get_tree().get_nodes_in_group("npc"):
		var npc := n as NPC
		if npc != null and npc.npc_id == id:
			return npc
	return null


## 找一只活着的野兽；species 不为空时只找这些物种；lowest 为真时挑等级最低的
func _pick_mob(species: Array, lowest := false) -> Mob:
	var player: Player = Game.field.player
	var best: Mob = null
	var best_key := INF
	for n in get_tree().get_nodes_in_group("enemy"):
		var m := n as Mob
		if m == null or m.is_dead:
			continue
		if not species.is_empty() and not species.has(m.species()):
			continue
		var key := float((m as Monster).level) * 100000.0 if lowest else 0.0
		key += player.global_position.distance_to(m.global_position)
		if key < best_key:
			best_key = key
			best = m
	return best


# =====================================================================
#  日常：加点 / 换装备 / 吃药 / 补给
# =====================================================================
func _setup_midgame() -> void:
	# 跳到主线 _from 之前：之前的主线全部算完成，队伍等级取这条任务的门槛，
	# 之前主线给的装备/物品/铜钱/队友/地图也照发，用来单独验证后面几章。
	var idx := Quests.MAIN_ORDER.find(_from)
	if idx < 0:
		push_error("[bot] 没有这条主线: " + _from)
		return
	Game.stage = Game.Stage.DONE
	Game.add_member("yan", true)
	Game.add_member("shen", true)
	var lv := 1
	for i in idx:
		var qid: String = Quests.MAIN_ORDER[i]
		var q := Quests.def(qid)
		Game.quests[qid] = {"state": Quests.Q_DONE, "count": int(q.get("count", 1))}
		lv = maxi(lv, int(q.get("min_level", 1)))
		var r: Dictionary = q.get("rewards", {})
		for item_id: String in (r.get("items", {}) as Dictionary):
			Game.inv[item_id] = int(Game.inv.get(item_id, 0)) + int((r["items"] as Dictionary)[item_id])
		for gid: String in (r.get("gear", []) as Array):
			Game.add_gear(gid)
		var join := str(r.get("join", ""))
		if join != "":
			Game.add_member(join, true)
		for mid: String in (r.get("unlock", []) as Array):
			Game.flags["map_" + mid] = true
		for fl: String in (r.get("flags", []) as Array):
			Game.flags[fl] = true
		Game.coins += int(r.get("coins", 0))
	Game.flags["map_town"] = true
	lv = maxi(lv, int(Quests.def(_from).get("min_level", 1)))
	for m in Game.all_members():
		var d := lv - m.level
		if d > 0:
			m.level = lv
			m.points += d * 2
			m.xp = 0
	Game.full_restore()
	Game._auto_accept()
	print("[bot] 从 %s 开始：之前的主线 %d 条算完成，队伍等级 %d" % [_from, idx, lv])


func _pick_party() -> void:
	# 满 4 人上阵：按 PARTY_PRIORITY 挑人，其余放后备
	var want: Array = []
	for id: String in PARTY_PRIORITY:
		if Game.has_member(id) and want.size() < Game.MAX_ACTIVE:
			want.append(id)
	var same := want.size() == Game.party.size()
	if same:
		for m in Game.party:
			if not want.has(m.id):
				same = false
	if same:
		return
	for m: Game.Member in Game.party.duplicate():
		if not want.has(m.id):
			Game.set_active(m.id, false)
	for id: String in want:
		var on := false
		for m in Game.party:
			if m.id == id:
				on = true
		if not on:
			Game.set_active(id, true)


func _housekeeping() -> void:
	Game._auto_accept()
	_pick_party()
	for m in Game.all_members():
		var plan: Array = BUILD.get(m.id, ["atk", "hp"])
		var i := 0
		while m.points > 0 and i < 200:
			Game.allocate(m, str(plan[i % plan.size()]))
			i += 1
	_auto_equip()
	for m in Game.party:
		if m.hp < Game.max_hp_of(m) * 0.55 and Game.item_count("jin_chuang") > 0:
			Game.use_item_on(m, "jin_chuang")
		if m.mp < Game.max_mp_of(m) * 0.3 and Game.item_count("hui_qi") > 0:
			Game.use_item_on(m, "hui_qi")
	if Game.field.map_id() == "town":
		while Game.item_count("jin_chuang") < 12 and Game.coins >= Game.price_of("jin_chuang"):
			Game.buy("jin_chuang")
		while Game.item_count("hui_qi") < 6 and Game.coins >= Game.price_of("hui_qi"):
			Game.buy("hui_qi")


func _auto_equip() -> void:
	for m in Game.party:
		for slot: String in Items.SLOTS:
			var best_uid := -1
			var best_score := -INF
			for g: Variant in Game.gear:
				if typeof(g) != TYPE_DICTIONARY:
					continue
				var uid := int((g as Dictionary).get("uid", -1))
				if str(Items.def(str((g as Dictionary).get("id", ""))).get("slot", "")) != slot:
					continue
				var w := Game.wearer_of(uid)
				if w != null and w != m:
					continue
				var score := _score(g)
				if score > best_score:
					best_score = score
					best_uid = uid
			if best_uid >= 0 and int(m.equip.get(slot, -1)) != best_uid:
				Game.equip(m, best_uid)


func _score(g: Dictionary) -> float:
	var s := 0.0
	for k: String in Items.instance_stats(g):
		match k:
			"atk": s += float(Items.instance_stats(g)[k]) * 3.0
			"def": s += float(Items.instance_stats(g)[k]) * 2.0
			"hp": s += float(Items.instance_stats(g)[k]) * 0.25
			"spd": s += float(Items.instance_stats(g)[k]) * 1.5
			"mp": s += float(Items.instance_stats(g)[k]) * 0.2
			"crit": s += float(Items.instance_stats(g)[k]) * 1.0
	return s


# =====================================================================
#  记录与报告
# =====================================================================
func _track_main() -> void:
	var qid := Game.current_main()
	if qid == _last_main:
		return
	if _last_main != "":
		var name := str(Quests.def(_last_main).get("name", _last_main))
		var used := _game_time - _quest_started
		_quest_log.append([_last_main, name, snappedf(used, 0.1), Game.max_level()])
		print("[quest] %s %s 完成  用时 %.0f 秒  等级 %d" % [_last_main, name, used, Game.max_level()])
	_last_main = qid
	_quest_started = _game_time


func _report() -> void:
	_track_main()
	var party := ""
	for m in Game.party:
		party += "%s Lv.%d  " % [m.name, m.level]
	var total := _game_time + _walk_time
	print("========== 自动通关报告 ==========")
	print("结果: %s%s" % [_result, ("（" + _stuck_why + "）") if _stuck_why != "" else ""])
	print("游戏内时间: %.1f 分钟（其中战斗 %.1f 分钟），估算跑路 %.1f 分钟，合计约 %.1f 分钟" % [
		_game_time / 60.0, _battle_time / 60.0, _walk_time / 60.0, total / 60.0])
	print("战斗 %d 场：胜 %d，负 %d" % [_battles, _wins, _losses])
	print("完成主线 %d 条；队伍：%s；铜钱 %d" % [_quest_log.size(), party, Game.coins])
	if _stuck_why != "" and is_instance_valid(Game.field):
		var qid := Game.current_main()
		print("卡住时: 地图 %s，阶段 %d，主线 %s（状态 %d）%s" % [
			Game.field.map_id(), Game.stage, qid, Game.quest_state(qid), Game.quest_objective(qid)])
	var f := FileAccess.open(_out, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({
			"result": _result, "stuck": _stuck_why, "game_minutes": _game_time / 60.0,
			"walk_minutes": _walk_time / 60.0, "battle_minutes": _battle_time / 60.0,
			"battles": _battles, "wins": _wins, "losses": _losses,
			"quests": _quest_log, "steps": _steps,
		}, "  "))
		f.close()
		print("报告已写到 ", _out)
