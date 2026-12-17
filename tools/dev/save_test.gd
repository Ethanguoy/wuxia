extends Node
## 开发用：存档 / 读档的往返与容错测试（不碰玩家存档，用单独的文件）。
## 运行：godot --headless --path . res://tools/dev/save_test.tscn
## 覆盖：正常往返、坏档从备份恢复、v1 旧档升级、离谱数值与不认识的成员被夹回/跳过、比当前新的版本不读。
## 全部通过时退出码为 0。

var _fail := 0
var _pass := 0


func _ready() -> void:
	_run()
	print("[save_test] 通过 %d 项，失败 %d 项" % [_pass, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _check(what: String, ok: bool) -> void:
	if ok:
		_pass += 1
	else:
		_fail += 1
		print("[save_test] 失败: ", what)


func _snap() -> Dictionary:
	var p: Array = []
	for m in Game.party:
		p.append(m.to_dict())
	var r: Array = []
	for m in Game.reserve:
		r.append(m.to_dict())
	return {
		"party": JSON.stringify(p), "reserve": JSON.stringify(r),
		"inv": JSON.stringify(Game.inv), "gear": JSON.stringify(Game.gear),
		"quests": JSON.stringify(Game.quests), "flags": JSON.stringify(Game.flags),
		"bounties": JSON.stringify(Game.bounties), "tower": Game.tower_floor,
		"arena": JSON.stringify(Game.arena_wins), "coins": Game.coins, "stage": Game.stage,
		"tracked": Game.tracked, "map": Game.map_id, "scene": Game.scene,
	}


func _write_raw(text: String) -> void:
	var f := FileAccess.open(Game.save_path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _run() -> void:
	Game.save_path = "user://save_test.json"
	Game.delete_save()

	# ---------- 1. 正常往返 ----------
	Game.reset()
	Game.in_game = true
	Game.stage = Game.Stage.DONE
	Game.add_member("yan", true)
	Game.add_member("shen", true)
	Game.add_member("tie", true)
	Game.add_member("mo", true)          # 上阵已满 4 人, 应该进后备
	Game.coins = 1234
	Game.add_item("lang_ya", 7, true)
	Game.add_item("gem_atk_1", 2, true)
	var sword := Game.add_gear("jian_bai", 3)
	Game.equip(Game.member("hero"), int(sword["uid"]))
	var armor := Game.add_gear("leather")
	Game.equip(Game.member("tie"), int(armor["uid"]))
	Game.socket_gem(int(sword["uid"]), 0, "gem_atk_1")
	Game.quests["m101"] = {"state": Quests.Q_DONE, "count": 1}
	Game.quests["m102"] = {"state": Quests.Q_ACTIVE, "count": 3}
	Game.flags["map_town"] = true
	Game.bounties["b_wolf"] = 3
	Game.tower_floor = 4
	Game.arena_wins = {str(Game.arena_tier_def(0).get("id", "0")): 2}
	Game.tracked = "m102"
	Game.map_id = "town"
	Game.scene = Maps.scene_of("town")
	Game.full_restore()
	Game._auto_accept()
	_check("上阵 4 人", Game.party.size() == 4)
	_check("墨离在后备", Game.reserve.size() == 1 and Game.reserve[0].id == "mo")
	var before := _snap()
	_check("存档写入", Game.checkpoint())
	Game.reset()
	_check("读档", Game.load_game())
	var after := _snap()
	for k: String in before:
		_check("往返一致: " + k, JSON.stringify(before[k]) == JSON.stringify(after[k]))
		if JSON.stringify(before[k]) != JSON.stringify(after[k]):
			print("  存: ", before[k])
			print("  读: ", after[k])

	# ---------- 2. 主存档写坏 → 从备份恢复 ----------
	Game.in_game = true
	Game.coins = 4321
	_check("第二次存档", Game.checkpoint())       # 备份里现在是上一份 (铜钱 1234)
	_write_raw("{坏掉的存档")
	Game.reset()
	_check("坏档后读档成功", Game.load_game())
	_check("拿到的是备份里的铜钱", Game.coins == 1234)
	_check("坏档被备份扶正", FileAccess.get_file_as_string(Game.save_path).begins_with("{"))

	# ---------- 3. v1 旧档升级 ----------
	Game.delete_save()
	_write_raw(JSON.stringify({
		"version": 1, "scene": Game.SCENE_VILLAGE, "stage": 7, "dummies_hit": 5, "bandits_killed": 3,
		"coins": 88, "items": 6, "has_sword": true, "kills": 10, "upgrades": {},
		"party": [{"id": "hero", "level": 4, "xp": 10, "max_hp": 120, "hp": 100, "atk": 20,
				"max_mp": 40, "mp": 30, "spd": 12, "points": 2}],
		"reserve": [],
	}))
	Game.reset()
	_check("v1 旧档能读", Game.load_game())
	_check("v1 阶段保留", Game.stage == Game.Stage.DONE)
	_check("v1 铜钱保留", Game.coins == 88)
	_check("v1 金创药换算进背包", Game.item_count("jin_chuang") == 6)
	_check("v1 主角等级保留", Game.member("hero").level == 4)
	_check("v1 佩剑还在", Game.has_sword)
	_check("v1 回到村庄", Game.map_id == "village")

	# ---------- 4. 离谱数值与不认识的成员 ----------
	Game.delete_save()
	_write_raw(JSON.stringify({
		"version": 2, "scene": "res://scenes/nope.tscn", "map": "atlantis", "stage": 99, "coins": -5,
		"party": [{"id": "hero", "level": 999, "hp": -3, "atk": "abc", "equip": {"weapon": 77}},
				{"id": "ghost", "level": 5}],
		"reserve": [],
		"gear": [{"id": "jian_bai", "plus": 99, "gems": ["gem_atk_1", "nope"]}, {"id": "not_gear"}],
		"inv": {"jin_chuang": -4, "nope": 3, "hui_qi": 2},
		"quests": {"m101": {"state": 9, "count": -1}, "zzz": {"state": 1}},
		"flags": {"map_town": true, "map_mech": false},
		"tower_floor": 999,
	}))
	Game.reset()
	_check("坏数据也能读", Game.load_game())
	_check("阶段夹回上限", Game.stage == Game.Stage.DONE)
	_check("铜钱不为负", Game.coins == 0)
	_check("等级夹回上限", Game.member("hero").level == Game.MAX_LEVEL)
	_check("气血不为负", Game.member("hero").hp >= 1)
	_check("不认识的成员被跳过", Game.all_members().size() == 1)
	_check("不认识的装备被跳过", Game.gear.size() == 1)
	_check("强化等级夹回上限", int(Game.gear[0]["plus"]) == Items.MAX_PLUS)
	_check("不认识的宝石变成空孔", (Game.gear[0]["gems"] as Array) == ["gem_atk_1", ""])
	_check("对不上号的装备被卸下", Game.member("hero").equip.is_empty())
	_check("不认识的物品被跳过", Game.item_count("hui_qi") == 2 and Game.item_count("jin_chuang") == 0)
	_check("不存在的任务被跳过", Game.quests.has("m101") and not Game.quests.has("zzz")
			and Game.quest_state("m101") == Quests.Q_DONE)
	_check("假地图标记被忽略", Game.has_flag("map_town") and not Game.has_flag("map_mech"))
	_check("塔层夹回上限", Game.tower_floor == Quests.TOWER.size())
	_check("未知地图退回村庄", Game.map_id == "village")

	# ---------- 5. 比当前新的版本不读 ----------
	Game.delete_save()
	_write_raw('{"version": 99}')
	Game.reset()
	_check("新版本存档不读", not Game.load_game())
	_check("新版本存档没被改写", FileAccess.get_file_as_string(Game.save_path) == '{"version": 99}')

	Game.save_path = "user://save_test.json"
	Game.delete_save()
