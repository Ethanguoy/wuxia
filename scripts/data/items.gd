class_name Items
extends RefCounted
## 物品表：丹药（消耗品）、材料、宝石、装备，以及各家商店的货架。
## 背包里只存 id 与数量；装备另有一份"实例"（强化等级 + 镶嵌的宝石），在 Game.gear 里。
##
## 装备字段: type="gear", slot=weapon/armor/charm, rarity=1..5 (凡品→绝品),
##           atk/def/hp/mp/spd/crit 为 1 级基础属性 (可缺省), price 售价, sell 回收价。
## 丹药字段: type="consumable", use={kind: heal/mp/revive/status/cleanse, ...}。
## 宝石字段: type="gem", stat + value。
## 改完跑 tools/dev/check_scripts.gd, 配错的字段会被列出来。

const RARITY_NAMES := ["凡品", "良品", "上品", "珍品", "绝品"]
const RARITY_COLORS := [Color(0.50, 0.40, 0.30), Color(0.16, 0.47, 0.42), Color(0.18, 0.34, 0.72),
		Color(0.55, 0.24, 0.68), Color(0.82, 0.50, 0.08)]
const SLOTS := ["weapon", "armor", "charm"]
const SLOT_NAMES := {"weapon": "武器", "armor": "衣甲", "charm": "饰品"}
const SLOT_GLYPH := {"weapon": "剑", "armor": "甲", "charm": "饰"}
const STAT_KEYS := ["atk", "def", "hp", "mp", "spd", "crit"]
const STAT_NAMES := {"atk": "武力", "def": "防御", "hp": "生命", "mp": "法力", "spd": "速度", "crit": "暴击"}
const TYPE_NAMES := {"consumable": "丹药", "material": "材料", "gem": "宝石", "gear": "装备"}
const TYPE_GLYPH := {"consumable": "丹", "material": "材", "gem": "宝", "gear": "兵"}

const MAX_PLUS := 10             ## 强化上限
const PLUS_STEP := 0.1           ## 每级强化: 基础属性 +10%
const SOCKETS := [0, 1, 1, 2, 2] ## 各品质可镶嵌的宝石孔数
const ENHANCE_STONE := "qiang_hua_shi"
const ENHANCE_BASE := 40         ## 强化费用 = 基础价 × 品质 × (等级+1)
const GEM_MERGE := 3             ## 同种宝石几颗合成一颗高一阶的

const DEFS := {
	# ------------------------------------------------------------------ 丹药
	"jin_chuang": {"name": "金创药", "type": "consumable", "price": 15, "glyph": "药",
			"desc": "回复四成气血", "use": {"kind": "heal", "pct": 0.4}},
	"hui_qi": {"name": "回气丹", "type": "consumable", "price": 25, "glyph": "丹",
			"desc": "回复四成法力", "use": {"kind": "mp", "pct": 0.4}},
	"huan_hun": {"name": "还魂丹", "type": "consumable", "price": 90, "glyph": "魂",
			"desc": "救起倒地的同伴，并回复一半气血", "use": {"kind": "revive", "pct": 0.5}},
	"ji_feng": {"name": "疾风散", "type": "consumable", "price": 40, "glyph": "散",
			"desc": "战斗中使一人速度提升三回合", "use": {"kind": "status", "status": {"id": "spd_up", "turns": 3, "power": 0.3}}},
	"qing_xin": {"name": "清心散", "type": "consumable", "price": 30, "glyph": "清",
			"desc": "解除一人身上的中毒、灼烧与眩晕", "use": {"kind": "cleanse"}},
	# ------------------------------------------------------------------ 材料
	"lang_ya": {"name": "狼牙", "type": "material", "price": 6, "glyph": "牙", "desc": "山狼的尖牙，猎户收得起价"},
	"zhu_ya": {"name": "獠牙", "type": "material", "price": 9, "glyph": "牙", "desc": "野猪的獠牙，坚硬如铁"},
	"she_dan": {"name": "蛇胆", "type": "material", "price": 12, "glyph": "胆", "desc": "入药的上好蛇胆"},
	"xiong_dan": {"name": "熊胆", "type": "material", "price": 30, "glyph": "胆", "desc": "名贵药材"},
	"hu_pi": {"name": "白虎皮", "type": "material", "price": 80, "glyph": "皮", "desc": "白虎身上最值钱的东西"},
	"shan_zei_ling": {"name": "山贼腰牌", "type": "material", "price": 14, "glyph": "牌", "desc": "黑风寨喽啰的腰牌"},
	"qiang_hua_shi": {"name": "强化石", "type": "material", "price": 40, "glyph": "石", "desc": "强化装备要用到的石头"},
	"yin_yang_fu": {"name": "阴阳符", "type": "material", "price": 22, "glyph": "符", "desc": "阴阳家方士画的符"},
	"ze_lian": {"name": "泽莲", "type": "material", "price": 26, "glyph": "莲", "desc": "云梦泽里的野莲"},
	"xue_lian": {"name": "雪莲", "type": "material", "price": 40, "glyph": "莲", "desc": "太虚雪峰绝壁上的雪莲"},
	"bing_hun": {"name": "冰魄", "type": "material", "price": 36, "glyph": "魄", "desc": "雪峰野兽体内凝成的冰晶"},
	"ji_guan_chi": {"name": "机关齿轮", "type": "material", "price": 44, "glyph": "齿", "desc": "机关城里的铜齿轮"},
	"mo_he": {"name": "墨核", "type": "material", "price": 90, "glyph": "核", "desc": "驱动机关兽的核心"},
	# ------------------------------------------------------------------ 宝石 (每种属性三阶)
	"gem_atk_1": {"name": "赤曜石·一阶", "type": "gem", "stat": "atk", "value": 3, "price": 120, "glyph": "攻", "desc": "镶嵌后武力 +3"},
	"gem_atk_2": {"name": "赤曜石·二阶", "type": "gem", "stat": "atk", "value": 6, "price": 420, "glyph": "攻", "desc": "镶嵌后武力 +6"},
	"gem_atk_3": {"name": "赤曜石·三阶", "type": "gem", "stat": "atk", "value": 10, "price": 1500, "glyph": "攻", "desc": "镶嵌后武力 +10"},
	"gem_def_1": {"name": "玄铁石·一阶", "type": "gem", "stat": "def", "value": 3, "price": 120, "glyph": "防", "desc": "镶嵌后防御 +3"},
	"gem_def_2": {"name": "玄铁石·二阶", "type": "gem", "stat": "def", "value": 6, "price": 420, "glyph": "防", "desc": "镶嵌后防御 +6"},
	"gem_def_3": {"name": "玄铁石·三阶", "type": "gem", "stat": "def", "value": 10, "price": 1500, "glyph": "防", "desc": "镶嵌后防御 +10"},
	"gem_hp_1": {"name": "青玉·一阶", "type": "gem", "stat": "hp", "value": 40, "price": 120, "glyph": "命", "desc": "镶嵌后生命 +40"},
	"gem_hp_2": {"name": "青玉·二阶", "type": "gem", "stat": "hp", "value": 80, "price": 420, "glyph": "命", "desc": "镶嵌后生命 +80"},
	"gem_hp_3": {"name": "青玉·三阶", "type": "gem", "stat": "hp", "value": 140, "price": 1500, "glyph": "命", "desc": "镶嵌后生命 +140"},
	"gem_spd_1": {"name": "流云石·一阶", "type": "gem", "stat": "spd", "value": 2, "price": 150, "glyph": "速", "desc": "镶嵌后速度 +2"},
	"gem_spd_2": {"name": "流云石·二阶", "type": "gem", "stat": "spd", "value": 4, "price": 520, "glyph": "速", "desc": "镶嵌后速度 +4"},
	"gem_spd_3": {"name": "流云石·三阶", "type": "gem", "stat": "spd", "value": 7, "price": 1800, "glyph": "速", "desc": "镶嵌后速度 +7"},
	# ------------------------------------------------------------------ 装备：序章 / 苍狼岭
	"sword_qingfeng": {"name": "青锋剑", "type": "gear", "slot": "weapon", "rarity": 1, "atk": 4, "price": 60, "glyph": "剑",
			"desc": "石猛打的剑，钢口极好"},
	"dao_tie": {"name": "铁刀", "type": "gear", "slot": "weapon", "rarity": 1, "atk": 3, "price": 40, "glyph": "刀",
			"desc": "寻常的防身铁刀"},
	"jian_bai": {"name": "白露剑", "type": "gear", "slot": "weapon", "rarity": 2, "atk": 8, "price": 260, "glyph": "剑",
			"desc": "剑身如白露般清亮"},
	"cloth": {"name": "粗布衣", "type": "gear", "slot": "armor", "rarity": 1, "hp": 20, "def": 1, "price": 40, "glyph": "衣",
			"desc": "结实的粗布衣"},
	"leather": {"name": "皮甲", "type": "gear", "slot": "armor", "rarity": 2, "hp": 50, "def": 3, "price": 240, "glyph": "甲",
			"desc": "鞣过的硬皮甲"},
	"jade_pendant": {"name": "青玉佩", "type": "gear", "slot": "charm", "rarity": 1, "mp": 10, "price": 50, "glyph": "佩",
			"desc": "温润的青玉佩"},
	"wolf_charm": {"name": "狼牙坠", "type": "gear", "slot": "charm", "rarity": 2, "spd": 2, "crit": 3, "price": 220, "glyph": "坠",
			"desc": "狼牙穿成的坠子，带着野性"},
	# ------------------------------------------------------------------ 装备：黑风寨
	"dao_kuang": {"name": "狂风刀", "type": "gear", "slot": "weapon", "rarity": 2, "atk": 12, "spd": 1, "price": 520, "glyph": "刀",
			"desc": "山贼头目用的刀，劈砍如风"},
	"jian_han": {"name": "寒铁剑", "type": "gear", "slot": "weapon", "rarity": 3, "atk": 17, "price": 1100, "glyph": "剑",
			"desc": "寒铁所铸，触手生凉"},
	"rattan": {"name": "藤甲", "type": "gear", "slot": "armor", "rarity": 2, "hp": 80, "def": 5, "price": 480, "glyph": "甲",
			"desc": "油浸藤条编成，刀箭难入"},
	"chain": {"name": "锁子甲", "type": "gear", "slot": "armor", "rarity": 3, "hp": 120, "def": 8, "price": 1000, "glyph": "甲",
			"desc": "铁环相扣的锁子甲"},
	"bronze_mirror": {"name": "护心铜镜", "type": "gear", "slot": "charm", "rarity": 3, "hp": 60, "def": 4, "price": 900, "glyph": "镜",
			"desc": "护在胸口的铜镜"},
	"bell": {"name": "清音铃", "type": "gear", "slot": "charm", "rarity": 2, "mp": 30, "price": 420, "glyph": "铃",
			"desc": "铃声清越，凝神静气"},
	# ------------------------------------------------------------------ 装备：云梦泽
	"qin_mo": {"name": "墨玉琴", "type": "gear", "slot": "weapon", "rarity": 3, "atk": 19, "mp": 30, "price": 1600, "glyph": "琴",
			"desc": "墨玉为面，音色沉厚"},
	"dagger_venom": {"name": "淬毒匕", "type": "gear", "slot": "weapon", "rarity": 3, "atk": 17, "spd": 3, "price": 1500, "glyph": "匕",
			"desc": "刃上淬了云梦泽的蛇毒"},
	"serpent_robe": {"name": "蛇鳞袍", "type": "gear", "slot": "armor", "rarity": 3, "hp": 160, "def": 10, "spd": 1, "price": 1400, "glyph": "袍",
			"desc": "蛇鳞缝制的长袍"},
	"taoist_robe": {"name": "阴阳道袍", "type": "gear", "slot": "armor", "rarity": 2, "hp": 130, "mp": 40, "price": 900, "glyph": "袍",
			"desc": "方士常穿的道袍"},
	"yin_yang_pendant": {"name": "阴阳佩", "type": "gear", "slot": "charm", "rarity": 3, "mp": 40, "crit": 4, "price": 1300, "glyph": "佩",
			"desc": "一半黑一半白的玉佩"},
	# ------------------------------------------------------------------ 装备：太虚雪峰
	"sword_frost": {"name": "霜华剑", "type": "gear", "slot": "weapon", "rarity": 4, "atk": 28, "spd": 2, "price": 3200, "glyph": "剑",
			"desc": "剑光如霜，出鞘生寒"},
	"blade_snow": {"name": "雪魄刀", "type": "gear", "slot": "weapon", "rarity": 4, "atk": 30, "price": 3400, "glyph": "刀",
			"desc": "刀身通透，映雪生辉"},
	"fox_fur": {"name": "雪狐裘", "type": "gear", "slot": "armor", "rarity": 4, "hp": 230, "def": 13, "mp": 20, "price": 3000, "glyph": "裘",
			"desc": "雪狐皮缝的裘衣，轻暖异常"},
	"ice_bead": {"name": "冰魄珠", "type": "gear", "slot": "charm", "rarity": 4, "crit": 6, "spd": 4, "price": 2800, "glyph": "珠",
			"desc": "冰魄磨成的珠子"},
	# ------------------------------------------------------------------ 装备：机关城
	"sword_mohist": {"name": "墨枢剑", "type": "gear", "slot": "weapon", "rarity": 5, "atk": 40, "mp": 30, "price": 7000, "glyph": "剑",
			"desc": "墨家巨子传下的剑，剑脊藏有机关"},
	"halberd_mech": {"name": "机关戟", "type": "gear", "slot": "weapon", "rarity": 5, "atk": 44, "price": 7500, "glyph": "戟",
			"desc": "戟刃能随机关弹出"},
	"mech_armor": {"name": "机关甲", "type": "gear", "slot": "armor", "rarity": 5, "hp": 340, "def": 18, "price": 6800, "glyph": "甲",
			"desc": "墨家机关术造的甲胄"},
	"mo_token": {"name": "墨家矩令", "type": "gear", "slot": "charm", "rarity": 5, "atk": 8, "hp": 100, "crit": 5, "price": 6500, "glyph": "令",
			"desc": "墨家弟子信物，见令如见巨子"},
}

## 商店货架: 店名 -> {title, goods}。goods 里 "@" 开头的 id 是老货架里的永久强化 (磨刀石等)。
const SHOPS := {
	"smith": {"title": "铁匠铺", "goods": ["jin_chuang", "@atk", "@hp", "@spd"]},
	"hunter": {"title": "猎户行囊", "goods": ["jin_chuang", "hui_qi", "dao_tie", "cloth"]},
	"drug": {"title": "回春堂", "goods": ["jin_chuang", "hui_qi", "huan_hun", "ji_feng", "qing_xin"]},
	"gear": {"title": "神兵阁", "goods": ["jian_bai", "leather", "wolf_charm", "jian_han", "chain", "bronze_mirror"]},
	"gem": {"title": "宝石斋", "goods": ["qiang_hua_shi", "gem_atk_1", "gem_def_1", "gem_hp_1", "gem_spd_1"]},
}
## 回收价 = 售价的一半 (材料与宝石按售价的 40%)
const SELL_RATE := {"consumable": 0.5, "material": 0.4, "gem": 0.4, "gear": 0.5}
## 旧存档 / 旧代码里的金创药 id
const ALIASES := {"talisman": "jin_chuang"}


static func has(id: String) -> bool:
	return DEFS.has(id)


## 取物品定义; 不存在时返回空字典
static func def(id: String) -> Dictionary:
	if DEFS.has(id):
		return DEFS[id]
	if ALIASES.has(id):
		return DEFS[ALIASES[id]]
	return {}


static func name_of(id: String) -> String:
	return str(def(id).get("name", id))


static func type_of(id: String) -> String:
	return str(def(id).get("type", ""))


static func rarity_of(id: String) -> int:
	return clampi(int(def(id).get("rarity", 1)), 1, RARITY_NAMES.size())


static func rarity_color(id: String) -> Color:
	return RARITY_COLORS[rarity_of(id) - 1]


static func glyph_of(id: String) -> String:
	var d := def(id)
	return str(d.get("glyph", TYPE_GLYPH.get(str(d.get("type", "")), "物")))


static func sockets_of(id: String) -> int:
	return SOCKETS[rarity_of(id) - 1] if type_of(id) == "gear" else 0


static func sell_price(id: String) -> int:
	var d := def(id)
	if d.is_empty():
		return 0
	return maxi(1, int(round(float(d.get("price", 0)) * float(SELL_RATE.get(type_of(id), 0.5)))))


## 装备在强化 +plus 时的某项属性 (不含宝石)
static func gear_stat(id: String, key: String, plus: int) -> int:
	var base := float(def(id).get(key, 0))
	if base == 0.0:
		return 0
	return int(round(base * (1.0 + PLUS_STEP * clampi(plus, 0, MAX_PLUS))))


## 强化到下一级要花多少铜钱 / 强化石
static func enhance_cost(id: String, plus: int) -> Dictionary:
	var lv := clampi(plus, 0, MAX_PLUS)
	return {"coins": ENHANCE_BASE * rarity_of(id) * (lv + 1), "stones": 1 + lv / 2}


## 某颗宝石的下一阶 id (三阶没有下一阶, 返回空字符串)
static func gem_next(id: String) -> String:
	var d := def(id)
	if str(d.get("type", "")) != "gem" or not id.ends_with("_1") and not id.ends_with("_2"):
		return ""
	return id.substr(0, id.length() - 1) + str(int(id[-1]) + 1)


## 一行属性说明, 例如 "武力 +12  生命 +50"
static func stat_text(stats: Dictionary) -> String:
	var parts: Array[String] = []
	for k: String in STAT_KEYS:
		var v := int(stats.get(k, 0))
		if v != 0:
			parts.append("%s %s%d" % [STAT_NAMES[k], "+" if v > 0 else "", v])
	return "  ".join(parts)


## 装备实例 (Game.gear 里的一条) 的属性合计: 强化后的基础属性 + 镶嵌的宝石
static func instance_stats(inst: Dictionary) -> Dictionary:
	var out := {}
	var id := str(inst.get("id", ""))
	var plus := int(inst.get("plus", 0))
	for k: String in STAT_KEYS:
		var v := gear_stat(id, k, plus)
		var gems: Variant = inst.get("gems", [])
		if typeof(gems) == TYPE_ARRAY:
			for g: Variant in (gems as Array):
				var gd := def(str(g))
				if str(gd.get("stat", "")) == k:
					v += int(gd.get("value", 0))
		if v != 0:
			out[k] = v
	return out


## 数据表自检: 返回问题清单 (空 = 没问题)
static func validate() -> Array[String]:
	var bad: Array[String] = []
	for id: String in DEFS:
		var d: Dictionary = DEFS[id]
		var t := str(d.get("type", ""))
		if typeof(d.get("name")) != TYPE_STRING or str(d["name"]) == "":
			bad.append("DEFS[%s] 缺 name" % id)
		if not ["consumable", "material", "gem", "gear"].has(t):
			bad.append("DEFS[%s] 的 type 不认识: %s" % [id, t])
			continue
		if not (d.get("price") is int or d.get("price") is float) or float(d["price"]) < 0.0:
			bad.append("DEFS[%s] 的 price 必须是非负数字" % id)
		match t:
			"consumable":
				var u: Variant = d.get("use")
				if typeof(u) != TYPE_DICTIONARY or not ["heal", "mp", "revive", "status", "cleanse"].has(str((u as Dictionary).get("kind", ""))):
					bad.append("DEFS[%s] 的 use.kind 必须是 heal/mp/revive/status/cleanse" % id)
			"gem":
				if not STAT_KEYS.has(str(d.get("stat", ""))) or not (d.get("value") is int or d.get("value") is float):
					bad.append("DEFS[%s] 的宝石要有 stat 与 value" % id)
			"gear":
				if not SLOTS.has(str(d.get("slot", ""))):
					bad.append("DEFS[%s] 的 slot 必须是 weapon/armor/charm" % id)
				var r := int(d.get("rarity", 0))
				if r < 1 or r > RARITY_NAMES.size():
					bad.append("DEFS[%s] 的 rarity 必须在 1~%d" % [id, RARITY_NAMES.size()])
				if not d.has("atk") and not d.has("def") and not d.has("hp") and not d.has("mp") \
						and not d.has("spd") and not d.has("crit"):
					bad.append("DEFS[%s] 没有任何属性" % id)
				for k: String in STAT_KEYS:
					if d.has(k) and not (d[k] is int or d[k] is float):
						bad.append("DEFS[%s] 的 %s 必须是数字" % [id, k])
	if not DEFS.has(ENHANCE_STONE):
		bad.append("缺少强化石: " + ENHANCE_STONE)
	for sid: String in SHOPS:
		for gid: String in (SHOPS[sid]["goods"] as Array):
			if not gid.begins_with("@") and not DEFS.has(gid):
				bad.append("SHOPS[%s] 卖的东西不存在: %s" % [sid, gid])
	return bad
