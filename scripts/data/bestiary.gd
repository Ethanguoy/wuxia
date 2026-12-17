class_name Bestiary
extends RefCounted
## 敌人图鉴与遭遇 (encounter) 组装。
## 战斗面板只认 encounter 字典, 不关心对面是村中恶徒还是荒野野兽, 所以两张地图共用一套战斗。
##
## encounter = {
##     "title": 开场白, "bg": 战斗背景, "music": 战斗音乐,
##     "enemies": [make_enemy() 的结果, ...],
##     "exp": 全队各得的经验, "coins": 铜钱,       # 由本文件按敌人累加
## }
##
## 数值都在 SPECIES 里: hp / atk / spd 是 1 级的值, 每升一级按 g_hp / g_atk / g_spd 成长。
## 数值是用 tools/ 下的模拟脚本按"同级必胜、低一级吃力、低两级多半输"调出来的, 改之前先跑一遍模拟。
##
## 加一种新野兽: SPECIES 里加物种, WILD_KINDS 里加一行 (物种 / 编队 / 地图上的表现),
## 再往 data/wild_spawns.txt 里添据点。改完跑一遍 tools/dev/check_scripts.gd, 漏配的字段会被列出来。

const BG_ARENA := "res://assets/art/backgrounds/arena_bg.png"
const BG_WILD := "res://assets/art/backgrounds/wild_battle_bg.png"
const MARKS := ["甲", "乙", "丙", "丁", "戊"]
## 一场战斗每边最多站几个人 (超过的会被丢弃)
const MAX_PACK := 6
## 单项数值上限: 坏数据不至于把界面或计算撑爆
const STAT_CAP := 9999
## 敌人没配立绘时用这张
const FALLBACK_ART := "bandit_a"

## 物种模板
const SPECIES := {
	# ---- 人类 ----
	"bandit_boss": {
		"name": "恶徒头目", "short": "头目", "art": "bandit_boss", "scale": 0.6,
		"hp": 95, "atk": 18, "mp": 40, "spd": 11,
		"skill": "恶虎扑食", "mul": 1.6, "chance": 0.3, "cost": 20,
		"g_hp": 24, "g_atk": 6, "g_spd": 2, "exp": 15, "coins": 5,
	},
	"bandit": {
		"name": "恶徒喽啰", "short": "喽啰", "art": "bandit_a", "scale": 0.56,
		"hp": 62, "atk": 13, "mp": 0, "spd": 8,
		"skill": "", "mul": 1.0, "chance": 0.0, "cost": 0,
		"g_hp": 18, "g_atk": 5, "g_spd": 1, "exp": 15, "coins": 5,
	},
	# ---- 荒野 ----
	"wolf": {
		"name": "山狼", "short": "山狼", "art": "wolf", "scale": 0.42,
		"hp": 52, "atk": 13, "mp": 0, "spd": 15,
		"skill": "", "mul": 1.0, "chance": 0.0, "cost": 0,
		"g_hp": 13, "g_atk": 2.5, "g_spd": 1, "exp": 9, "coins": 3,
	},
	"boar": {
		"name": "野猪", "short": "野猪", "art": "boar", "scale": 0.46,
		"hp": 92, "atk": 15, "mp": 20, "spd": 7,
		"skill": "蛮冲", "mul": 1.5, "chance": 0.25, "cost": 20,
		"g_hp": 24, "g_atk": 3, "g_spd": 1, "exp": 16, "coins": 6,
	},
	"snake": {
		"name": "毒蛇", "short": "毒蛇", "art": "snake", "scale": 0.42,
		"hp": 58, "atk": 19, "mp": 20, "spd": 18,
		"skill": "毒牙", "mul": 1.6, "chance": 0.35, "cost": 20,
		"g_hp": 14, "g_atk": 3.5, "g_spd": 1.5, "exp": 18, "coins": 7,
	},
	"bear": {
		"name": "黑熊", "short": "黑熊", "art": "bear", "scale": 0.62,
		"hp": 360, "atk": 32, "mp": 60, "spd": 9,
		"skill": "熊掌拍击", "mul": 1.6, "chance": 0.4, "cost": 20,
		"g_hp": 60, "g_atk": 6, "g_spd": 1, "exp": 60, "coins": 30,
	},
	"tiger": {
		"name": "白虎", "short": "白虎", "art": "tiger", "scale": 0.36,
		"hp": 460, "atk": 27, "mp": 80, "spd": 16,
		"skill": "虎啸", "mul": 1.7, "chance": 0.45, "cost": 20,
		"g_hp": 90, "g_atk": 5, "g_spd": 1.5, "exp": 120, "coins": 70,
	},
}

## 喽啰轮流用的立绘
const MINION_ART := ["bandit_a", "bandit_b", "bandit_c", "bandit_d", "bandit_e"]

## 荒野据点: 种类 -> 物种 / 编队 / 开场白 / 地图上显示的名字 / 地图上的表现
##   pack = "swarm"  杂兵数量 = 队伍人数
##        = "leader" 头目 (leader) + 喽啰 (species), 总人数 = 队伍人数
##        = "solo"   固定一只
##   aggro 警觉范围 / roam 游荡半径 / respawn 重生秒数 / speed 游荡速度 / chase 追击速度 (像素, 秒)
const WILD_KINDS := {
	"wolf": {"species": "wolf", "pack": "swarm", "title": "狼群围了上来！", "label": "山狼", "art": "wolf",
			"aggro": 150.0, "roam": 120.0, "respawn": 22.0, "speed": 34.0, "chase": 70.0},
	"boar": {"species": "boar", "pack": "swarm", "title": "野猪红着眼冲了过来！", "label": "野猪", "art": "boar",
			"aggro": 130.0, "roam": 90.0, "respawn": 25.0, "speed": 26.0, "chase": 60.0},
	"snake": {"species": "snake", "pack": "swarm", "title": "草丛里窜出几条毒蛇！", "label": "毒蛇", "art": "snake",
			"aggro": 110.0, "roam": 70.0, "respawn": 25.0, "speed": 22.0, "chase": 64.0},
	"bandit": {"species": "bandit", "leader": "bandit_boss", "pack": "leader", "title": "山贼从林子里跳了出来！",
			"label": "山贼", "art": "bandit_boss",
			"aggro": 140.0, "roam": 60.0, "respawn": 40.0, "speed": 28.0, "chase": 66.0},
	"bear": {"species": "bear", "pack": "solo", "title": "一头黑熊挡住了去路！", "label": "黑熊", "art": "bear",
			"aggro": 150.0, "roam": 70.0, "respawn": 60.0, "speed": 22.0, "chase": 56.0},
	"tiger": {"species": "tiger", "pack": "solo", "title": "白虎一声长啸，震得山林发抖！", "label": "白虎", "art": "tiger",
			"aggro": 190.0, "roam": 80.0, "respawn": 90.0, "speed": 30.0, "chase": 78.0},
}


## 按物种与等级生成一名敌人 (战斗面板直接照着这些字段建角色)。
## 物种不存在时返回空字典并报错, 调用方应当跳过。
static func make_enemy(species: String, level: int, suffix := "", art := "") -> Dictionary:
	if not SPECIES.has(species):
		push_error("[Bestiary] 没有这个物种: %s" % species)
		return {}
	var t: Dictionary = SPECIES[species]
	var n := maxi(1, level)
	var max_hp := maxi(1, int(round(_num(t.get("hp"), 1.0) + _num(t.get("g_hp"), 0.0) * (n - 1))))
	var mp := maxi(0, int(round(_num(t.get("mp"), 0.0))))
	return {
		"side": "enemy",
		"name": str(t.get("name", species)) + suffix,
		"short": str(t.get("short", species)) + suffix,
		"art": art if art != "" else str(t.get("art", FALLBACK_ART)),
		"scale": _num(t.get("scale"), 0.56),
		"flip": true,
		"level": n,
		"hp": max_hp, "max_hp": max_hp,
		"atk": maxi(0, int(round(_num(t.get("atk"), 1.0) + _num(t.get("g_atk"), 0.0) * (n - 1)))),
		"mp": mp, "max_mp": mp,
		"spd": maxi(1, int(round(_num(t.get("spd"), 1.0) + _num(t.get("g_spd"), 0.0) * (n - 1)))),
		"skill_name": str(t.get("skill", "")), "skill_kind": "damage", "skill_mul": _num(t.get("mul"), 1.0),
		"skill_chance": _num(t.get("chance"), 0.0), "skill_cost": int(round(_num(t.get("cost"), 0.0))),
		"exp": maxi(0, int(round(_num(t.get("exp"), 0.0)))),
		"coins": maxi(0, int(round(_num(t.get("coins"), 0.0)))),
	}


## 把一组敌人包成 encounter, 并累加奖励; 组装失败的敌人 (空字典) 直接跳过
static func _wrap(title: String, bg: String, enemies: Array) -> Dictionary:
	var list: Array = []
	var exp_sum := 0
	var coin_sum := 0
	for e: Variant in enemies:
		if typeof(e) != TYPE_DICTIONARY or (e as Dictionary).is_empty():
			continue
		var d: Dictionary = e
		list.append(d)
		exp_sum += maxi(0, int(round(_num(d.get("exp"), 0.0))))
		coin_sum += maxi(0, int(round(_num(d.get("coins"), 0.0))))
	return {"title": title, "bg": bg, "music": "battle", "enemies": list, "exp": exp_sum, "coins": coin_sum}


## 村中恶徒: tier 是已经清掉的据点数 (第 n 处是 n 级), count = 队伍人数
static func bandit_ambush(tier: int, count: int) -> Dictionary:
	var lv := maxi(0, tier) + 1
	var n := clampi(count, 1, MAX_PACK)
	var enemies: Array = [make_enemy("bandit_boss", lv)]
	for i in range(1, n):
		enemies.append(make_enemy("bandit", lv, MARKS[(i - 1) % MARKS.size()], MINION_ART[(i - 1) % MINION_ART.size()]))
	return _wrap("恶徒拦住了去路！", BG_ARENA, enemies)


## 荒野据点: 编队见 WILD_KINDS 的 pack 字段; 种类不存在时返回空字典
static func wild_pack(kind: String, level: int, party_size: int) -> Dictionary:
	if not WILD_KINDS.has(kind):
		push_error("[Bestiary] 没有这种荒野据点: %s" % kind)
		return {}
	var k: Dictionary = WILD_KINDS[kind]
	var species := str(k.get("species", ""))
	var n := clampi(party_size, 1, MAX_PACK)
	var enemies: Array = []
	match str(k.get("pack", "swarm")):
		"leader":
			enemies.append(make_enemy(str(k.get("leader", "")), level))
			for i in range(1, n):
				enemies.append(make_enemy(species, level, MARKS[(i - 1) % MARKS.size()],
						MINION_ART[(i + 2) % MINION_ART.size()]))
		"solo":
			enemies.append(make_enemy(species, level))
		_:
			for i in n:
				enemies.append(make_enemy(species, level, MARKS[i % MARKS.size()] if n > 1 else ""))
	return _wrap(str(k.get("title", "遭遇敌人！")), BG_WILD, enemies)


## 把一份 encounter 收拾成战斗面板能安全使用的形状: 数值夹到合理范围, 坏条目剔除。
## 一个有效敌人都不剩时返回空字典 —— 调用方应当放弃这场战斗。
static func sanitize_encounter(enc: Dictionary) -> Dictionary:
	var raw: Variant = enc.get("enemies", [])
	if typeof(raw) != TYPE_ARRAY:
		return {}
	var list: Array = []
	var exp_sum := 0
	var coin_sum := 0
	for e: Variant in raw:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var d := _sanitize_enemy(e)
		if d.is_empty():
			continue
		list.append(d)
		exp_sum += int(d["exp"])
		coin_sum += int(d["coins"])
	if list.is_empty():
		return {}
	var bg := str(enc.get("bg", ""))
	if not ResourceLoader.exists(bg):
		bg = BG_ARENA
	return {"title": str(enc.get("title", "遭遇敌人！")), "bg": bg, "music": str(enc.get("music", "battle")),
			"enemies": list, "exp": maxi(0, _int_or(enc.get("exp"), exp_sum)),
			"coins": maxi(0, _int_or(enc.get("coins"), coin_sum))}


static func is_valid_encounter(enc: Dictionary) -> bool:
	return not sanitize_encounter(enc).is_empty()


## 敌人必须有大于 0 的 max_hp, 否则视为坏条目 (返回空字典)
static func _sanitize_enemy(e: Dictionary) -> Dictionary:
	if not _is_num(e.get("max_hp")) or _num(e.get("max_hp"), 0.0) < 1.0:
		return {}
	var max_hp := clampi(int(round(_num(e.get("max_hp"), 1.0))), 1, STAT_CAP)
	var max_mp := clampi(int(round(_num(e.get("max_mp"), 0.0))), 0, STAT_CAP)
	var flip: Variant = e.get("flip", true)
	return {
		"side": "enemy",
		"name": str(e.get("name", "敌人")),
		"short": str(e.get("short", e.get("name", "敌人"))),
		"art": str(e.get("art", FALLBACK_ART)),
		"scale": clampf(_num(e.get("scale"), 0.56), 0.1, 1.5),
		"flip": flip if typeof(flip) == TYPE_BOOL else true,
		"level": clampi(int(round(_num(e.get("level"), 1.0))), 1, 99),
		"max_hp": max_hp, "hp": clampi(int(round(_num(e.get("hp"), float(max_hp)))), 1, max_hp),
		"atk": clampi(int(round(_num(e.get("atk"), 1.0))), 0, STAT_CAP),
		"max_mp": max_mp, "mp": clampi(int(round(_num(e.get("mp"), float(max_mp)))), 0, max_mp),
		"spd": clampi(int(round(_num(e.get("spd"), 1.0))), 1, STAT_CAP),
		"skill_name": str(e.get("skill_name", "")),
		"skill_kind": str(e.get("skill_kind", "damage")),
		"skill_mul": clampf(_num(e.get("skill_mul"), 1.0), 0.0, 10.0),
		"skill_chance": clampf(_num(e.get("skill_chance"), 0.0), 0.0, 1.0),
		"skill_cost": clampi(int(round(_num(e.get("skill_cost"), 0.0))), 0, STAT_CAP),
		"exp": clampi(int(round(_num(e.get("exp"), 0.0))), 0, 999999),
		"coins": clampi(int(round(_num(e.get("coins"), 0.0))), 0, 999999),
	}


## 检查物种与荒野据点表有没有配错; 返回问题清单 (空 = 没问题)
static func validate() -> Array[String]:
	var bad: Array[String] = []
	var num_keys := ["hp", "atk", "mp", "spd", "g_hp", "g_atk", "g_spd", "exp", "coins", "mul", "chance", "cost", "scale"]
	for id: String in SPECIES:
		var t: Dictionary = SPECIES[id]
		for k: String in ["name", "short", "art", "skill"]:
			if typeof(t.get(k)) != TYPE_STRING:
				bad.append("SPECIES[%s] 缺字段或类型不对: %s" % [id, k])
		for k: String in num_keys:
			if not _is_num(t.get(k)):
				bad.append("SPECIES[%s] 的 %s 必须是数字" % [id, k])
		if _is_num(t.get("hp")) and float(t["hp"]) < 1.0:
			bad.append("SPECIES[%s] 的 hp 必须 >= 1" % id)
		if _is_num(t.get("spd")) and float(t["spd"]) < 1.0:
			bad.append("SPECIES[%s] 的 spd 必须 >= 1" % id)
		if _is_num(t.get("chance")) and (float(t["chance"]) < 0.0 or float(t["chance"]) > 1.0):
			bad.append("SPECIES[%s] 的 chance 必须在 0~1 之间" % id)
		var art_id := str(t.get("art", ""))
		for k: String in ["portrait", "sprite"]:
			var path := Game.art(art_id, k)
			if art_id == "" or not ResourceLoader.exists(path):
				bad.append("SPECIES[%s] 的 %s 贴图不存在: %s" % [id, k, path])
	for i in MINION_ART.size():
		var path := Game.art(str(MINION_ART[i]), "portrait")
		if not ResourceLoader.exists(path):
			bad.append("MINION_ART[%d] 的立绘不存在: %s" % [i, path])
	for kind: String in WILD_KINDS:
		var k: Dictionary = WILD_KINDS[kind]
		if not SPECIES.has(str(k.get("species", ""))):
			bad.append("WILD_KINDS[%s] 指向不存在的物种: %s" % [kind, str(k.get("species", ""))])
		var pack := str(k.get("pack", ""))
		if not ["swarm", "leader", "solo"].has(pack):
			bad.append("WILD_KINDS[%s] 的 pack 只能是 swarm / leader / solo" % kind)
		elif pack == "leader" and not SPECIES.has(str(k.get("leader", ""))):
			bad.append("WILD_KINDS[%s] 的 leader 指向不存在的物种: %s" % [kind, str(k.get("leader", ""))])
		for key: String in ["title", "label", "art"]:
			if typeof(k.get(key)) != TYPE_STRING or str(k[key]) == "":
				bad.append("WILD_KINDS[%s] 缺字段或类型不对: %s" % [kind, key])
		var map_art := Game.art(str(k.get("art", "")), "sprite")
		if not ResourceLoader.exists(map_art):
			bad.append("WILD_KINDS[%s] 的地图小人贴图不存在: %s" % [kind, map_art])
		for key: String in ["aggro", "roam", "respawn", "speed", "chase"]:
			if not _is_num(k.get(key)) or float(k[key]) < 0.0:
				bad.append("WILD_KINDS[%s] 的 %s 必须是非负数字" % [kind, key])
	for bg: String in [BG_ARENA, BG_WILD]:
		if not ResourceLoader.exists(bg):
			bad.append("战斗背景不存在: " + bg)
	return bad


static func _is_num(v: Variant) -> bool:
	return (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and not is_nan(v) and not is_inf(v)


static func _num(v: Variant, fallback: float) -> float:
	return float(v) if _is_num(v) else fallback


static func _int_or(v: Variant, fallback: int) -> int:
	return int(v) if _is_num(v) else fallback
