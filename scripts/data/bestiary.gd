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

const BG_ARENA := "res://assets/art/backgrounds/arena_bg.png"
const BG_WILD := "res://assets/art/backgrounds/wild_battle_bg.png"
const MARKS := ["甲", "乙", "丙", "丁", "戊"]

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

## 荒野据点: 种类 -> [物种, 开场白, 地图上显示的名字]
const WILD_KINDS := {
	"wolf": ["wolf", "狼群围了上来！", "山狼"],
	"boar": ["boar", "野猪红着眼冲了过来！", "野猪"],
	"snake": ["snake", "草丛里窜出几条毒蛇！", "毒蛇"],
	"bandit": ["bandit", "山贼从林子里跳了出来！", "山贼"],
	"bear": ["bear", "一头黑熊挡住了去路！", "黑熊"],
	"tiger": ["tiger", "白虎一声长啸，震得山林发抖！", "白虎"],
}


## 按物种与等级生成一名敌人 (战斗面板直接照着这些字段建角色)
static func make_enemy(species: String, level: int, suffix := "", art := "") -> Dictionary:
	var t: Dictionary = SPECIES[species]
	var n := maxi(1, level)
	var max_hp := int(round(t["hp"] + t["g_hp"] * (n - 1)))
	var mp := int(t["mp"])
	return {
		"side": "enemy",
		"name": t["name"] + suffix,
		"short": t["short"] + suffix,
		"art": art if art != "" else t["art"],
		"scale": t["scale"],
		"flip": true,
		"level": n,
		"hp": max_hp, "max_hp": max_hp,
		"atk": int(round(t["atk"] + t["g_atk"] * (n - 1))),
		"mp": mp, "max_mp": mp,
		"spd": int(round(t["spd"] + t["g_spd"] * (n - 1))),
		"skill_name": t["skill"], "skill_kind": "damage", "skill_mul": t["mul"],
		"skill_chance": t["chance"], "skill_cost": t["cost"],
		"exp": t["exp"], "coins": t["coins"],
	}


## 把一组敌人包成 encounter, 并累加奖励
static func _wrap(title: String, bg: String, enemies: Array) -> Dictionary:
	var exp_sum := 0
	var coin_sum := 0
	for e: Dictionary in enemies:
		exp_sum += int(e["exp"])
		coin_sum += int(e["coins"])
	return {"title": title, "bg": bg, "music": "battle", "enemies": enemies, "exp": exp_sum, "coins": coin_sum}


## 村中恶徒: tier 是已经清掉的据点数 (第 n 处是 n 级), count = 队伍人数
static func bandit_ambush(tier: int, count: int) -> Dictionary:
	var lv := maxi(0, tier) + 1
	var enemies: Array = [make_enemy("bandit_boss", lv)]
	for i in range(1, maxi(1, count)):
		enemies.append(make_enemy("bandit", lv, MARKS[(i - 1) % MARKS.size()], MINION_ART[(i - 1) % MINION_ART.size()]))
	return _wrap("恶徒拦住了去路！", BG_ARENA, enemies)


## 荒野据点: 杂兵数量 = 队伍人数; 山贼 = 头目 + 喽啰; 黑熊 / 白虎固定一只
static func wild_pack(kind: String, level: int, party_size: int) -> Dictionary:
	var k: Array = WILD_KINDS.get(kind, WILD_KINDS["wolf"])
	var n := maxi(1, party_size)
	var enemies: Array = []
	match kind:
		"bandit":
			enemies.append(make_enemy("bandit_boss", level))
			for i in range(1, n):
				enemies.append(make_enemy("bandit", level, MARKS[(i - 1) % MARKS.size()],
						MINION_ART[(i + 2) % MINION_ART.size()]))
		"bear", "tiger":
			enemies.append(make_enemy(kind, level))
		_:
			for i in n:
				enemies.append(make_enemy(k[0], level, MARKS[i % MARKS.size()] if n > 1 else ""))
	return _wrap(k[1], BG_WILD, enemies)
