class_name Skills
extends RefCounted
## 技能表与状态效果。队友按等级学技能 (LEARN), 敌人与头目的技能直接写在 Bestiary.SPECIES 里。
##
## 技能字段:
##   kind    damage 伤害 / heal 治疗 / mp 回气 / buff 增益 / debuff 减益 / revive 复活
##   mul     武力倍率 (伤害、治疗用); hits 连击数 (默认 1)
##   cost    法力消耗
##   target  enemy / all_enemy / ally / all_ally / self / dead_ally
##   status  命中后给目标上的状态 {id, turns, power, chance}; status_self 给自己的
##   crit    为真则必定暴击 (暴击 ×1.5); lifesteal 吸血比例
## 状态实例: {id, turns, power, src} —— power 的含义随状态而定 (见 STATUS)。

const STATUS := {
	"poison": {"name": "中毒", "glyph": "毒", "bad": true, "color": Color(0.25, 0.62, 0.25)},
	"burn": {"name": "灼烧", "glyph": "灼", "bad": true, "color": Color(0.90, 0.45, 0.12)},
	"stun": {"name": "眩晕", "glyph": "晕", "bad": true, "color": Color(0.80, 0.66, 0.12)},
	"atk_up": {"name": "鼓舞", "glyph": "攻↑", "bad": false, "color": Color(0.78, 0.22, 0.18)},
	"atk_down": {"name": "挫志", "glyph": "攻↓", "bad": true, "color": Color(0.52, 0.30, 0.62)},
	"def_up": {"name": "固守", "glyph": "防↑", "bad": false, "color": Color(0.20, 0.40, 0.75)},
	"def_down": {"name": "破甲", "glyph": "防↓", "bad": true, "color": Color(0.45, 0.42, 0.40)},
	"spd_up": {"name": "疾风", "glyph": "速↑", "bad": false, "color": Color(0.12, 0.60, 0.62)},
	"taunt": {"name": "嘲讽", "glyph": "嘲", "bad": false, "color": Color(0.80, 0.55, 0.10)},
	"shield": {"name": "护盾", "glyph": "盾", "bad": false, "color": Color(0.35, 0.55, 0.80)},
	"regen": {"name": "回春", "glyph": "愈", "bad": false, "color": Color(0.20, 0.62, 0.40)},
}
## 状态效果说明 (队伍面板与战斗里悬停时显示)
const STATUS_HELP := {
	"poison": "每回合损失气血", "burn": "每回合损失气血", "stun": "无法出招",
	"atk_up": "武力提升", "atk_down": "武力降低", "def_up": "防御提升", "def_down": "防御降低",
	"spd_up": "速度提升", "taunt": "敌人的攻击大多落在自己身上", "shield": "抵消一定伤害", "regen": "每回合回复气血",
}
## 头目对负面状态的抗性: 眩晕 / 中毒 / 灼烧 / 减益的命中率乘这个系数
const BOSS_RESIST := 0.5

const DEFS := {
	# ------------------------------------------------------------ 少侠 (剑侠·单体爆发)
	"po_feng": {"name": "破风一剑", "kind": "damage", "mul": 1.9, "cost": 20, "target": "enemy",
			"desc": "凌厉的一剑，造成 190% 伤害"},
	"jian_qi": {"name": "剑气斩", "kind": "damage", "mul": 2.3, "cost": 30, "target": "enemy",
			"status": {"id": "def_down", "turns": 3, "power": 0.3, "chance": 0.8},
			"desc": "剑气外放，230% 伤害并大概率破甲三回合"},
	"yan_gui": {"name": "燕归来", "kind": "damage", "mul": 0.95, "hits": 3, "cost": 40, "target": "enemy",
			"desc": "连环三剑，每剑 95% 伤害"},
	"wan_jian": {"name": "万剑归宗", "kind": "damage", "mul": 1.25, "cost": 55, "target": "all_enemy",
			"desc": "剑影漫天，对全体敌人造成 125% 伤害"},
	# ------------------------------------------------------------ 燕小七 (疾风·高速毒刺)
	"ji_feng": {"name": "疾风刺", "kind": "damage", "mul": 2.0, "cost": 20, "target": "enemy",
			"desc": "快如疾风的一刺，造成 200% 伤害"},
	"du_ren": {"name": "毒刃", "kind": "damage", "mul": 1.3, "cost": 25, "target": "enemy",
			"status": {"id": "poison", "turns": 3, "power": 0.5, "chance": 0.9},
			"desc": "130% 伤害并使目标中毒三回合"},
	"ying_xi": {"name": "影袭", "kind": "damage", "mul": 1.6, "cost": 35, "target": "enemy", "crit": true,
			"desc": "从影子中出手，必定暴击"},
	"liu_xing": {"name": "流星赶月", "kind": "damage", "mul": 1.5, "hits": 2, "cost": 45, "target": "enemy",
			"desc": "连刺两下，每下 150% 伤害"},
	# ------------------------------------------------------------ 沈青衣 (天音·治疗增益)
	"hui_chun": {"name": "回春诀", "kind": "heal", "mul": 2.6, "cost": 20, "target": "ally",
			"desc": "为一名同伴回复大量气血"},
	"qing_xin": {"name": "清心普善", "kind": "heal", "mul": 1.3, "cost": 35, "target": "all_ally",
			"desc": "为全队回复气血"},
	"gu_wu": {"name": "鼓舞", "kind": "buff", "cost": 30, "target": "all_ally",
			"status": {"id": "atk_up", "turns": 3, "power": 0.25, "chance": 1.0},
			"desc": "全队武力提升三回合"},
	"ku_mu": {"name": "枯木逢春", "kind": "heal", "mul": 2.2, "cost": 60, "target": "all_ally",
			"desc": "为全队回复大量气血"},
	# ------------------------------------------------------------ 铁山 (遁甲·肉盾嘲讽)
	"tie_bu": {"name": "铁布衫", "kind": "buff", "cost": 15, "target": "self",
			"status": {"id": "def_up", "turns": 3, "power": 0.6, "chance": 1.0},
			"desc": "自己防御大幅提升三回合"},
	"zhen_di": {"name": "震地", "kind": "damage", "mul": 0.8, "cost": 30, "target": "all_enemy",
			"status": {"id": "stun", "turns": 1, "power": 1.0, "chance": 0.3},
			"desc": "震击地面，全体 80% 伤害并有概率眩晕"},
	"tiao_xin": {"name": "挑衅", "kind": "buff", "cost": 20, "target": "self",
			"status": {"id": "taunt", "turns": 3, "power": 0.8, "chance": 1.0},
			"status_self": {"id": "def_up", "turns": 3, "power": 0.3, "chance": 1.0},
			"desc": "吸引敌人的攻击，并提升自身防御"},
	"jin_zhong": {"name": "金钟罩", "kind": "buff", "cost": 45, "target": "all_ally",
			"status": {"id": "shield", "turns": 3, "power": 1.5, "chance": 1.0},
			"desc": "为全队撑起护盾，抵消伤害"},
	# ------------------------------------------------------------ 墨离 (琴魔·群攻)
	"lie_yan": {"name": "烈焰曲", "kind": "damage", "mul": 1.05, "cost": 30, "target": "all_enemy",
			"desc": "琴音化火，对全体敌人造成 105% 伤害"},
	"po_zhen": {"name": "破阵乐", "kind": "damage", "mul": 1.2, "cost": 40, "target": "all_enemy",
			"status": {"id": "burn", "turns": 2, "power": 0.4, "chance": 0.6},
			"desc": "杀伐之音，全体 120% 伤害并有概率灼烧"},
	"yu_yin": {"name": "余音绕梁", "kind": "mp", "mul": 0.3, "cost": 20, "target": "all_ally",
			"desc": "为全队回复三成法力"},
	"shi_mian": {"name": "十面埋伏", "kind": "damage", "mul": 2.0, "cost": 70, "target": "all_enemy",
			"desc": "琴音如千军合围，对全体敌人造成 200% 伤害"},
	# ------------------------------------------------------------ 夜无声 (幽冥·毒控)
	"shi_gu": {"name": "蚀骨钉", "kind": "damage", "mul": 1.3, "cost": 20, "target": "enemy",
			"status": {"id": "poison", "turns": 3, "power": 0.6, "chance": 1.0},
			"desc": "130% 伤害并使目标中毒三回合"},
	"mi_wu": {"name": "迷雾", "kind": "debuff", "cost": 30, "target": "all_enemy",
			"status": {"id": "atk_down", "turns": 3, "power": 0.25, "chance": 0.85},
			"desc": "毒雾弥漫，敌方全体武力降低三回合"},
	"duo_hun": {"name": "夺魂", "kind": "damage", "mul": 2.0, "cost": 40, "target": "enemy", "lifesteal": 0.5,
			"desc": "200% 伤害，并将一半伤害转为自身气血"},
	"wan_du": {"name": "万毒噬心", "kind": "damage", "mul": 0.9, "cost": 55, "target": "all_enemy",
			"status": {"id": "poison", "turns": 3, "power": 0.5, "chance": 0.8},
			"desc": "全体 90% 伤害并大概率中毒"},
}

## 队友学技能的等级: 成员 id -> [[等级, 技能 id], ...]
const LEARN := {
	"hero": [[1, "po_feng"], [6, "jian_qi"], [12, "yan_gui"], [18, "wan_jian"]],
	"yan": [[1, "ji_feng"], [5, "du_ren"], [10, "ying_xi"], [16, "liu_xing"]],
	"shen": [[1, "hui_chun"], [7, "qing_xin"], [12, "gu_wu"], [18, "ku_mu"]],
	"tie": [[1, "tie_bu"], [5, "zhen_di"], [10, "tiao_xin"], [15, "jin_zhong"]],
	"mo": [[1, "lie_yan"], [8, "po_zhen"], [13, "yu_yin"], [19, "shi_mian"]],
	"ye": [[1, "shi_gu"], [6, "mi_wu"], [11, "duo_hun"], [17, "wan_du"]],
}

const TARGETS := ["enemy", "all_enemy", "ally", "all_ally", "self", "dead_ally"]
const KINDS := ["damage", "heal", "mp", "buff", "debuff", "revive"]


## 某个成员在 level 级时已学会的技能 (按学会先后), 每项是带 id 的技能字典
static func learned(member_id: String, level: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var table: Variant = LEARN.get(member_id, [])
	if typeof(table) != TYPE_ARRAY:
		return out
	for e: Variant in (table as Array):
		if typeof(e) != TYPE_ARRAY or (e as Array).size() < 2:
			continue
		var need := int(e[0])
		var id := str(e[1])
		if need <= level and DEFS.has(id):
			var d: Dictionary = (DEFS[id] as Dictionary).duplicate()
			d["id"] = id
			out.append(d)
	return out


## 下一个要学的技能 (没有则返回空字典): {"level": 等级, "id": 技能 id, "name": 名字}
static func next_learn(member_id: String, level: int) -> Dictionary:
	var table: Variant = LEARN.get(member_id, [])
	if typeof(table) != TYPE_ARRAY:
		return {}
	for e: Variant in (table as Array):
		if typeof(e) == TYPE_ARRAY and (e as Array).size() >= 2 and int(e[0]) > level and DEFS.has(str(e[1])):
			return {"level": int(e[0]), "id": str(e[1]), "name": str(DEFS[str(e[1])]["name"])}
	return {}


## 把技能字典收拾成战斗里能安全使用的形状 (缺省值补齐、数值夹到合理范围)
static func sanitize(skill: Dictionary) -> Dictionary:
	var kind := str(skill.get("kind", "damage"))
	if not KINDS.has(kind):
		kind = "damage"
	var target := str(skill.get("target", "enemy"))
	if not TARGETS.has(target):
		target = "enemy"
	return {
		"id": str(skill.get("id", "")),
		"name": str(skill.get("name", "招式")),
		"kind": kind,
		"mul": clampf(_num(skill.get("mul"), 1.0), 0.0, 20.0),
		"hits": clampi(_int(skill.get("hits"), 1), 1, 8),
		"cost": clampi(_int(skill.get("cost"), 0), 0, 999),
		"target": target,
		"status": _clean_status(skill.get("status")),
		"status_self": _clean_status(skill.get("status_self")),
		"crit": typeof(skill.get("crit")) == TYPE_BOOL and bool(skill["crit"]),
		"lifesteal": clampf(_num(skill.get("lifesteal"), 0.0), 0.0, 1.0),
		"chance": clampf(_num(skill.get("chance"), 1.0), 0.0, 1.0),
		"desc": str(skill.get("desc", "")),
	}


static func _clean_status(v: Variant) -> Dictionary:
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = v
	var id := str(d.get("id", ""))
	if not STATUS.has(id):
		return {}
	return {"id": id, "turns": clampi(_int(d.get("turns"), 1), 1, 9),
			"power": clampf(_num(d.get("power"), 0.0), 0.0, 10.0),
			"chance": clampf(_num(d.get("chance"), 1.0), 0.0, 1.0)}


static func _num(v: Variant, fallback: float) -> float:
	if (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and not is_nan(v) and not is_inf(v):
		return float(v)
	return fallback


static func _int(v: Variant, fallback: int) -> int:
	return int(v) if (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and not is_nan(v) and not is_inf(v) else fallback


## 数据表自检: 返回问题清单 (空 = 没问题)
static func validate() -> Array[String]:
	var bad: Array[String] = []
	for id: String in DEFS:
		var d: Dictionary = DEFS[id]
		if typeof(d.get("name")) != TYPE_STRING or str(d["name"]) == "":
			bad.append("SKILLS[%s] 缺 name" % id)
		if not KINDS.has(str(d.get("kind", ""))):
			bad.append("SKILLS[%s] 的 kind 不认识: %s" % [id, str(d.get("kind", ""))])
		if not TARGETS.has(str(d.get("target", ""))):
			bad.append("SKILLS[%s] 的 target 不认识: %s" % [id, str(d.get("target", ""))])
		if not (d.get("cost") is int or d.get("cost") is float) or float(d["cost"]) < 0.0:
			bad.append("SKILLS[%s] 的 cost 必须是非负数字" % id)
		if str(d.get("kind", "")) in ["damage", "heal", "mp"]:
			if not (d.get("mul") is int or d.get("mul") is float) or float(d["mul"]) <= 0.0:
				bad.append("SKILLS[%s] 的 mul 必须是正数" % id)
		for k: String in ["status", "status_self"]:
			var st: Variant = d.get(k, {})
			if typeof(st) != TYPE_DICTIONARY:
				bad.append("SKILLS[%s] 的 %s 必须是字典" % [id, k])
			elif not (st as Dictionary).is_empty() and not STATUS.has(str((st as Dictionary).get("id", ""))):
				bad.append("SKILLS[%s] 的 %s 指向不认识的状态: %s" % [id, k, str((st as Dictionary).get("id", ""))])
	for mid: String in LEARN:
		var table: Variant = LEARN[mid]
		if typeof(table) != TYPE_ARRAY or (table as Array).is_empty():
			bad.append("LEARN[%s] 必须是非空数组" % mid)
			continue
		if int((table as Array)[0][0]) != 1:
			bad.append("LEARN[%s] 的第一个技能必须在 1 级就会" % mid)
		for e: Variant in (table as Array):
			var sid := str((e as Array)[1])
			if not DEFS.has(sid):
				bad.append("LEARN[%s] 指向不存在的技能: %s" % [mid, sid])
	return bad
