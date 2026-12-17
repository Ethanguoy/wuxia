class_name Bestiary
extends RefCounted
## 敌人图鉴与遭遇 (encounter) 组装。
## 战斗面板只认 encounter 字典, 不关心对面是村中恶徒、荒野野兽还是试炼塔里的高手, 所以所有地图共用一套战斗。
##
## encounter = {
##     "title": 开场白, "bg": 战斗背景, "music": 战斗音乐,
##     "enemies": [make_enemy() 的结果, ...],
##     "exp": 全队各得的经验, "coins": 铜钱,       # 由本文件按敌人累加
##     "drops": [{"id": 物品, "chance": 概率, "min": 1, "max": 1}, ...],   # 每只敌人各掷一次
## }
##
## 物种数值 (SPECIES): ref = 这些数值对应的等级, hp / atk / spd / def 是 ref 级的值,
## 实际数值 = 基础值 + 成长 (g_hp / g_atk / g_spd / g_def) × (等级 - ref)。老物种 ref = 1。
## 技能写在 skills 里 (格式同 Skills.DEFS, 多一个 chance = 法力够时放这一招的概率);
## 掉落写在 drops 里。头目 boss = true: 不重生, 对负面状态有抗性。
##
## 加一种新野兽: SPECIES 里加物种, WILD_KINDS 里加一行 (物种 / 编队 / 地图上的表现),
## 再往 data/<地图>_spawns.txt 里添据点。改完跑一遍 tools/dev/check_scripts.gd, 漏配的字段会被列出来。

const BG_ARENA := "res://assets/art/backgrounds/arena_bg.png"
const BG_WILD := "res://assets/art/backgrounds/wild_battle_bg.png"
const BG_FORT := "res://assets/art/backgrounds/fort_battle_bg.png"
const BG_SWAMP := "res://assets/art/backgrounds/swamp_battle_bg.png"
const BG_SNOW := "res://assets/art/backgrounds/snow_battle_bg.png"
const BG_MECH := "res://assets/art/backgrounds/mech_battle_bg.png"
const BG_TOWER := "res://assets/art/backgrounds/arena_bg.png"
const MARKS := ["甲", "乙", "丙", "丁", "戊"]
## 一场战斗每边最多站几个人 (超过的会被丢弃)
const MAX_PACK := 4
## 单项数值上限: 坏数据不至于把界面或计算撑爆
const STAT_CAP := 9999
## 敌人没配立绘时用这张
const FALLBACK_ART := "bandit_a"

## 物种模板
const SPECIES := {
	# ============================== 序章 / 苍狼岭 (老物种, ref = 1) ==============================
	"bandit_boss": {
		"name": "恶徒头目", "short": "头目", "art": "bandit_boss", "scale": 0.6,
		"hp": 95, "atk": 18, "mp": 40, "spd": 11, "def": 0,
		"skills": [{"name": "恶虎扑食", "kind": "damage", "mul": 1.6, "cost": 20, "chance": 0.3}],
		"g_hp": 24, "g_atk": 6, "g_spd": 2, "g_def": 0, "exp": 15, "coins": 5,
		"drops": [{"id": "qiang_hua_shi", "chance": 0.08}],
	},
	"bandit": {
		"name": "恶徒喽啰", "short": "喽啰", "art": "bandit_a", "scale": 0.56,
		"hp": 62, "atk": 13, "mp": 0, "spd": 8, "def": 0,
		"skills": [],
		"g_hp": 18, "g_atk": 5, "g_spd": 1, "g_def": 0, "exp": 15, "coins": 5,
		"drops": [],
	},
	"wolf": {
		"name": "山狼", "short": "山狼", "art": "wolf", "scale": 0.42,
		"hp": 52, "atk": 13, "mp": 0, "spd": 15, "def": 0,
		"skills": [],
		"g_hp": 13, "g_atk": 2.5, "g_spd": 1, "g_def": 0, "exp": 9, "coins": 3,
		"drops": [{"id": "lang_ya", "chance": 0.3}],
	},
	"boar": {
		"name": "野猪", "short": "野猪", "art": "boar", "scale": 0.46,
		"hp": 92, "atk": 15, "mp": 20, "spd": 7, "def": 0,
		"skills": [{"name": "蛮冲", "kind": "damage", "mul": 1.5, "cost": 20, "chance": 0.25}],
		"g_hp": 24, "g_atk": 3, "g_spd": 1, "g_def": 0, "exp": 16, "coins": 6,
		"drops": [{"id": "zhu_ya", "chance": 0.3}],
	},
	"snake": {
		"name": "毒蛇", "short": "毒蛇", "art": "snake", "scale": 0.42,
		"hp": 58, "atk": 19, "mp": 20, "spd": 18, "def": 0,
		"skills": [{"name": "毒牙", "kind": "damage", "mul": 1.6, "cost": 20, "chance": 0.35}],
		"g_hp": 14, "g_atk": 3.5, "g_spd": 1.5, "g_def": 0, "exp": 18, "coins": 7,
		"drops": [{"id": "she_dan", "chance": 0.35}],
	},
	"bear": {
		"name": "黑熊", "short": "黑熊", "art": "bear", "scale": 0.62,
		"hp": 360, "atk": 32, "mp": 60, "spd": 9, "def": 0,
		"skills": [{"name": "熊掌拍击", "kind": "damage", "mul": 1.6, "cost": 20, "chance": 0.4}],
		"g_hp": 60, "g_atk": 6, "g_spd": 1, "g_def": 0, "exp": 60, "coins": 30,
		"drops": [{"id": "xiong_dan", "chance": 0.6}, {"id": "qiang_hua_shi", "chance": 0.3}],
	},
	"tiger": {
		"name": "白虎", "short": "白虎", "art": "tiger", "scale": 0.36,
		"hp": 460, "atk": 27, "mp": 80, "spd": 16, "def": 0,
		"skills": [{"name": "虎啸", "kind": "damage", "mul": 1.7, "cost": 20, "chance": 0.45}],
		"g_hp": 90, "g_atk": 5, "g_spd": 1.5, "g_def": 0, "exp": 120, "coins": 70,
		"drops": [{"id": "hu_pi", "chance": 0.8}, {"id": "qiang_hua_shi", "chance": 0.5}],
	},
	# ============================== 黑风寨 ==============================
	"fz_minion": {
		"name": "山贼喽啰", "short": "喽啰", "art": "bandit_b", "scale": 0.56, "ref": 9,
		"hp": 230, "atk": 46, "mp": 0, "spd": 11, "def": 4, "skills": [],
		"g_hp": 22, "g_atk": 5, "g_spd": 1, "g_def": 0.6, "exp": 34, "coins": 16,
		"drops": [{"id": "shan_zei_ling", "chance": 0.35}, {"id": "qiang_hua_shi", "chance": 0.06}],
	},
	"fz_archer": {
		"name": "山贼弓手", "short": "弓手", "art": "fz_archer", "scale": 0.56, "ref": 9,
		"hp": 170, "atk": 54, "mp": 30, "spd": 17, "def": 2,
		"skills": [{"name": "连珠箭", "kind": "damage", "mul": 1.5, "cost": 15, "chance": 0.3}],
		"g_hp": 16, "g_atk": 6, "g_spd": 1.5, "g_def": 0.4, "exp": 38, "coins": 18,
		"drops": [{"id": "shan_zei_ling", "chance": 0.3}, {"id": "lang_ya", "chance": 0.2}],
	},
	"fz_dog": {
		"name": "恶犬", "short": "恶犬", "art": "fz_dog", "scale": 0.45, "ref": 8,
		"hp": 150, "atk": 44, "mp": 20, "spd": 19, "def": 0,
		"skills": [{"name": "撕咬", "kind": "damage", "mul": 1.4, "cost": 10, "chance": 0.3,
				"status": {"id": "def_down", "turns": 2, "power": 0.3, "chance": 0.6}}],
		"g_hp": 14, "g_atk": 5, "g_spd": 1.5, "g_def": 0, "exp": 30, "coins": 12,
		"drops": [{"id": "lang_ya", "chance": 0.25}],
	},
	"fz_shield": {
		"name": "刀盾兵", "short": "刀盾兵", "art": "fz_shield", "scale": 0.58, "ref": 10,
		"hp": 380, "atk": 44, "mp": 30, "spd": 8, "def": 16,
		"skills": [{"name": "盾击", "kind": "damage", "mul": 1.3, "cost": 15, "chance": 0.25,
				"status": {"id": "stun", "turns": 1, "power": 1.0, "chance": 0.3}}],
		"g_hp": 34, "g_atk": 5, "g_spd": 0.8, "g_def": 1.5, "exp": 46, "coins": 22,
		"drops": [{"id": "shan_zei_ling", "chance": 0.3}, {"id": "qiang_hua_shi", "chance": 0.12}],
	},
	"fz_cyclops": {
		"name": "独眼龙", "short": "独眼龙", "art": "fz_cyclops", "scale": 0.62, "ref": 10, "boss": true,
		"hp": 1500, "atk": 72, "mp": 120, "spd": 12, "def": 10,
		"skills": [{"name": "狂风刀", "kind": "damage", "mul": 1.8, "cost": 25, "chance": 0.4},
				{"name": "横扫", "kind": "damage", "mul": 0.9, "cost": 30, "chance": 0.25, "target": "all_enemy"}],
		"g_hp": 110, "g_atk": 7, "g_spd": 1, "g_def": 1, "exp": 260, "coins": 150,
		"drops": [{"id": "qiang_hua_shi", "chance": 1.0, "min": 1, "max": 2}, {"id": "dao_kuang", "chance": 0.15}],
	},
	"fz_chief": {
		"name": "黑风寨主·屠千钧", "short": "屠千钧", "art": "fz_chief", "scale": 0.68, "ref": 11, "boss": true,
		"hp": 3200, "atk": 92, "mp": 240, "spd": 14, "def": 14,
		"skills": [{"name": "裂地斩", "kind": "damage", "mul": 2.0, "cost": 30, "chance": 0.35},
				{"name": "旋风斩", "kind": "damage", "mul": 1.1, "cost": 35, "chance": 0.3, "target": "all_enemy"},
				{"name": "号令", "kind": "buff", "cost": 25, "chance": 0.15, "target": "all_ally",
				"status": {"id": "atk_up", "turns": 3, "power": 0.3, "chance": 1.0}}],
		"g_hp": 220, "g_atk": 9, "g_spd": 1, "g_def": 1.2, "exp": 600, "coins": 400,
		"drops": [{"id": "qiang_hua_shi", "chance": 1.0, "min": 2, "max": 3}, {"id": "gem_hp_1", "chance": 0.5}],
	},
	# ============================== 云梦泽 ==============================
	"sw_croc": {
		"name": "泽鳄", "short": "泽鳄", "art": "sw_croc", "scale": 0.5, "ref": 13,
		"hp": 420, "atk": 62, "mp": 30, "spd": 9, "def": 12,
		"skills": [{"name": "撕咬", "kind": "damage", "mul": 1.5, "cost": 20, "chance": 0.3}],
		"g_hp": 30, "g_atk": 5.5, "g_spd": 0.8, "g_def": 1, "exp": 50, "coins": 24,
		"drops": [{"id": "ze_lian", "chance": 0.25}, {"id": "qiang_hua_shi", "chance": 0.08}],
	},
	"sw_spider": {
		"name": "毒蛛", "short": "毒蛛", "art": "sw_spider", "scale": 0.45, "ref": 12,
		"hp": 250, "atk": 60, "mp": 40, "spd": 18, "def": 4,
		"skills": [{"name": "毒丝", "kind": "damage", "mul": 1.2, "cost": 15, "chance": 0.4,
				"status": {"id": "poison", "turns": 3, "power": 0.4, "chance": 0.8}}],
		"g_hp": 20, "g_atk": 5.5, "g_spd": 1.5, "g_def": 0.4, "exp": 48, "coins": 22,
		"drops": [{"id": "she_dan", "chance": 0.35}],
	},
	"sw_toad": {
		"name": "瘴气蛙", "short": "瘴气蛙", "art": "sw_toad", "scale": 0.45, "ref": 13,
		"hp": 300, "atk": 66, "mp": 60, "spd": 10, "def": 6,
		"skills": [{"name": "瘴气", "kind": "damage", "mul": 0.7, "cost": 25, "chance": 0.35, "target": "all_enemy",
				"status": {"id": "poison", "turns": 3, "power": 0.3, "chance": 0.8}}],
		"g_hp": 24, "g_atk": 6, "g_spd": 1, "g_def": 0.6, "exp": 54, "coins": 26,
		"drops": [{"id": "ze_lian", "chance": 0.25}, {"id": "qiang_hua_shi", "chance": 0.08}],
	},
	"sw_ghost": {
		"name": "水鬼", "short": "水鬼", "art": "sw_ghost", "scale": 0.52, "ref": 14,
		"hp": 310, "atk": 78, "mp": 40, "spd": 16, "def": 6,
		"skills": [{"name": "拖拽", "kind": "damage", "mul": 1.5, "cost": 20, "chance": 0.35,
				"status": {"id": "def_down", "turns": 2, "power": 0.3, "chance": 0.7}}],
		"g_hp": 24, "g_atk": 6.5, "g_spd": 1.2, "g_def": 0.6, "exp": 60, "coins": 28,
		"drops": [{"id": "yin_yang_fu", "chance": 0.15}, {"id": "qiang_hua_shi", "chance": 0.08}],
	},
	"sw_adept": {
		"name": "阴阳方士", "short": "方士", "art": "sw_adept", "scale": 0.56, "ref": 14,
		"hp": 290, "atk": 82, "mp": 90, "spd": 13, "def": 6,
		"skills": [{"name": "火符", "kind": "damage", "mul": 1.6, "cost": 20, "chance": 0.4},
				{"name": "迷雾", "kind": "debuff", "cost": 30, "chance": 0.2, "target": "all_enemy",
				"status": {"id": "atk_down", "turns": 3, "power": 0.25, "chance": 1.0}}],
		"g_hp": 22, "g_atk": 7, "g_spd": 1, "g_def": 0.6, "exp": 64, "coins": 30,
		"drops": [{"id": "yin_yang_fu", "chance": 0.4}, {"id": "gem_hp_1", "chance": 0.03}],
	},
	"sw_shaman": {
		"name": "巫祝", "short": "巫祝", "art": "sw_shaman", "scale": 0.56, "ref": 14,
		"hp": 280, "atk": 60, "mp": 100, "spd": 12, "def": 6,
		"skills": [{"name": "疗伤", "kind": "heal", "mul": 2.2, "cost": 25, "chance": 0.45, "target": "ally"},
				{"name": "诅咒", "kind": "debuff", "cost": 30, "chance": 0.2, "target": "all_enemy",
				"status": {"id": "atk_down", "turns": 3, "power": 0.2, "chance": 1.0}}],
		"g_hp": 22, "g_atk": 5, "g_spd": 1, "g_def": 0.6, "exp": 64, "coins": 30,
		"drops": [{"id": "yin_yang_fu", "chance": 0.4}, {"id": "gem_def_1", "chance": 0.03}],
	},
	"sw_priest": {
		"name": "祭酒·邹玄", "short": "邹玄", "art": "sw_priest", "scale": 0.66, "ref": 15, "boss": true,
		"hp": 5200, "atk": 120, "mp": 400, "spd": 15, "def": 18,
		"skills": [{"name": "阴阳逆乱", "kind": "damage", "mul": 1.2, "cost": 35, "chance": 0.3, "target": "all_enemy"},
				{"name": "噬魂", "kind": "damage", "mul": 2.0, "cost": 30, "chance": 0.3, "lifesteal": 0.5},
				{"name": "万符", "kind": "damage", "mul": 0.9, "cost": 40, "chance": 0.2, "target": "all_enemy",
				"status": {"id": "burn", "turns": 2, "power": 0.5, "chance": 0.8}}],
		"g_hp": 300, "g_atk": 11, "g_spd": 1, "g_def": 1.5, "exp": 1100, "coins": 700,
		"drops": [{"id": "qiang_hua_shi", "chance": 1.0, "min": 3, "max": 4}, {"id": "gem_def_1", "chance": 0.6}, {"id": "gem_atk_1", "chance": 0.4}],
	},
	# ============================== 太虚雪峰 ==============================
	"sn_wolf": {
		"name": "雪狼", "short": "雪狼", "art": "sn_wolf", "scale": 0.44, "ref": 16,
		"hp": 420, "atk": 88, "mp": 30, "spd": 19, "def": 8,
		"skills": [{"name": "扑咬", "kind": "damage", "mul": 1.5, "cost": 20, "chance": 0.3}],
		"g_hp": 28, "g_atk": 6.5, "g_spd": 1.2, "g_def": 0.6, "exp": 68, "coins": 32,
		"drops": [{"id": "lang_ya", "chance": 0.3}, {"id": "bing_hun", "chance": 0.25}, {"id": "xue_lian", "chance": 0.3}],
	},
	"sn_ape": {
		"name": "冰猿", "short": "冰猿", "art": "sn_ape", "scale": 0.64, "ref": 17,
		"hp": 780, "atk": 86, "mp": 40, "spd": 10, "def": 22,
		"skills": [{"name": "冰拳", "kind": "damage", "mul": 1.6, "cost": 20, "chance": 0.3,
				"status": {"id": "stun", "turns": 1, "power": 1.0, "chance": 0.25}}],
		"g_hp": 48, "g_atk": 6.5, "g_spd": 0.8, "g_def": 1.6, "exp": 84, "coins": 40,
		"drops": [{"id": "bing_hun", "chance": 0.35}, {"id": "qiang_hua_shi", "chance": 0.1}],
	},
	"sn_owl": {
		"name": "雪枭", "short": "雪枭", "art": "sn_owl", "scale": 0.42, "ref": 16,
		"hp": 340, "atk": 96, "mp": 60, "spd": 21, "def": 6,
		"skills": [{"name": "霜羽", "kind": "damage", "mul": 0.8, "cost": 25, "chance": 0.35, "target": "all_enemy"}],
		"g_hp": 24, "g_atk": 7, "g_spd": 1.4, "g_def": 0.5, "exp": 72, "coins": 34,
		"drops": [{"id": "bing_hun", "chance": 0.25}],
	},
	"sn_spirit": {
		"name": "冰魄灵", "short": "冰魄灵", "art": "sn_spirit", "scale": 0.5, "ref": 18,
		"hp": 400, "atk": 104, "mp": 90, "spd": 14, "def": 10,
		"skills": [{"name": "冰封", "kind": "damage", "mul": 1.3, "cost": 25, "chance": 0.35,
				"status": {"id": "stun", "turns": 1, "power": 1.0, "chance": 0.35}},
				{"name": "寒气", "kind": "debuff", "cost": 30, "chance": 0.2, "target": "all_enemy",
				"status": {"id": "atk_down", "turns": 3, "power": 0.25, "chance": 1.0}}],
		"g_hp": 28, "g_atk": 7.5, "g_spd": 1, "g_def": 0.8, "exp": 88, "coins": 42,
		"drops": [{"id": "bing_hun", "chance": 0.45}, {"id": "gem_spd_1", "chance": 0.03}],
	},
	"sn_rogue": {
		"name": "剑宗弃徒", "short": "弃徒", "art": "sn_rogue", "scale": 0.58, "ref": 18,
		"hp": 560, "atk": 116, "mp": 80, "spd": 18, "def": 12,
		"skills": [{"name": "寒霜剑", "kind": "damage", "mul": 1.9, "cost": 25, "chance": 0.4},
				{"name": "剑阵", "kind": "damage", "mul": 1.0, "cost": 35, "chance": 0.2, "target": "all_enemy"}],
		"g_hp": 36, "g_atk": 8, "g_spd": 1.2, "g_def": 0.9, "exp": 100, "coins": 48,
		"drops": [{"id": "qiang_hua_shi", "chance": 0.2}, {"id": "bing_hun", "chance": 0.2}],
	},
	"sn_demon": {
		"name": "雪域剑魔·冷千秋", "short": "冷千秋", "art": "sn_demon", "scale": 0.68, "ref": 19, "boss": true,
		"hp": 8000, "atk": 150, "mp": 500, "spd": 20, "def": 24,
		"skills": [{"name": "霜华乱舞", "kind": "damage", "mul": 1.3, "cost": 40, "chance": 0.3, "target": "all_enemy"},
				{"name": "一剑封喉", "kind": "damage", "mul": 2.4, "cost": 35, "chance": 0.3},
				{"name": "剑意", "kind": "buff", "cost": 30, "chance": 0.15, "target": "self",
				"status": {"id": "atk_up", "turns": 3, "power": 0.3, "chance": 1.0}}],
		"g_hp": 420, "g_atk": 12, "g_spd": 1, "g_def": 1.8, "exp": 1800, "coins": 1100,
		"drops": [{"id": "qiang_hua_shi", "chance": 1.0, "min": 5, "max": 6}, {"id": "gem_spd_1", "chance": 0.6}, {"id": "gem_atk_2", "chance": 0.3}],
	},
	# ============================== 机关城 ==============================
	"mc_dog": {
		"name": "机关犬", "short": "机关犬", "art": "mc_dog", "scale": 0.45, "ref": 20,
		"hp": 560, "atk": 118, "mp": 40, "spd": 20, "def": 14,
		"skills": [{"name": "撕咬", "kind": "damage", "mul": 1.5, "cost": 20, "chance": 0.3}],
		"g_hp": 34, "g_atk": 8, "g_spd": 1.2, "g_def": 1, "exp": 96, "coins": 46,
		"drops": [{"id": "ji_guan_chi", "chance": 0.35}],
	},
	"mc_yong": {
		"name": "机关俑", "short": "机关俑", "art": "mc_yong", "scale": 0.62, "ref": 21,
		"hp": 1050, "atk": 112, "mp": 40, "spd": 9, "def": 30,
		"skills": [{"name": "重拳", "kind": "damage", "mul": 1.6, "cost": 20, "chance": 0.3}],
		"g_hp": 56, "g_atk": 7.5, "g_spd": 0.8, "g_def": 2, "exp": 112, "coins": 54,
		"drops": [{"id": "ji_guan_chi", "chance": 0.4}, {"id": "qiang_hua_shi", "chance": 0.15}],
	},
	"mc_ballista": {
		"name": "机关弩", "short": "机关弩", "art": "mc_ballista", "scale": 0.5, "ref": 21,
		"hp": 620, "atk": 128, "mp": 90, "spd": 12, "def": 16,
		"skills": [{"name": "齐射", "kind": "damage", "mul": 0.85, "cost": 30, "chance": 0.35, "target": "all_enemy"}],
		"g_hp": 36, "g_atk": 8.5, "g_spd": 1, "g_def": 1.2, "exp": 116, "coins": 56,
		"drops": [{"id": "ji_guan_chi", "chance": 0.35}],
	},
	"mc_beast": {
		"name": "青铜兽", "short": "青铜兽", "art": "mc_beast", "scale": 0.66, "ref": 22, "boss": true,
		"hp": 1900, "atk": 140, "mp": 150, "spd": 14, "def": 26,
		"skills": [{"name": "冲撞", "kind": "damage", "mul": 1.8, "cost": 25, "chance": 0.4},
				{"name": "铜吼", "kind": "damage", "mul": 0.9, "cost": 35, "chance": 0.25, "target": "all_enemy",
				"status": {"id": "atk_down", "turns": 2, "power": 0.25, "chance": 0.8}}],
		"g_hp": 100, "g_atk": 10, "g_spd": 1, "g_def": 2, "exp": 240, "coins": 120,
		"drops": [{"id": "mo_he", "chance": 0.35}, {"id": "gem_def_1", "chance": 0.08}],
	},
	"mc_rogue": {
		"name": "墨家叛徒", "short": "叛徒", "art": "mc_rogue", "scale": 0.58, "ref": 22,
		"hp": 700, "atk": 150, "mp": 120, "spd": 16, "def": 16,
		"skills": [{"name": "机关刃", "kind": "damage", "mul": 1.8, "cost": 25, "chance": 0.4},
				{"name": "毒烟", "kind": "damage", "mul": 0.9, "cost": 35, "chance": 0.2, "target": "all_enemy",
				"status": {"id": "poison", "turns": 3, "power": 0.4, "chance": 0.8}}],
		"g_hp": 40, "g_atk": 10, "g_spd": 1, "g_def": 1.2, "exp": 124, "coins": 60,
		"drops": [{"id": "mo_he", "chance": 0.12}, {"id": "yin_yang_fu", "chance": 0.2}, {"id": "qiang_hua_shi", "chance": 0.12}],
	},
	"mc_giant": {
		"name": "机关巨子·玄机", "short": "玄机", "art": "mc_giant", "scale": 0.74, "ref": 23, "boss": true,
		"hp": 13000, "atk": 175, "mp": 700, "spd": 16, "def": 32,
		"skills": [{"name": "巨子之怒", "kind": "damage", "mul": 1.4, "cost": 45, "chance": 0.3, "target": "all_enemy"},
				{"name": "机关重锤", "kind": "damage", "mul": 2.4, "cost": 40, "chance": 0.3,
				"status": {"id": "stun", "turns": 1, "power": 1.0, "chance": 0.4}},
				{"name": "墨守", "kind": "heal", "mul": 2.0, "cost": 50, "chance": 0.15, "target": "self",
				"status": {"id": "def_up", "turns": 3, "power": 0.5, "chance": 1.0}},
				{"name": "万箭齐发", "kind": "damage", "mul": 1.1, "cost": 45, "chance": 0.2, "target": "all_enemy"}],
		"g_hp": 600, "g_atk": 14, "g_spd": 1, "g_def": 2.2, "exp": 3000, "coins": 2000,
		"drops": [{"id": "qiang_hua_shi", "chance": 1.0, "min": 6, "max": 8}, {"id": "gem_atk_2", "chance": 1.0}, {"id": "gem_hp_2", "chance": 1.0}],
	},
}

## 喽啰轮流用的立绘
const MINION_ART := ["bandit_a", "bandit_b", "bandit_c", "bandit_d", "bandit_e"]

## 野外据点: 种类 -> 物种 / 编队 / 开场白 / 地图上显示的名字 / 地图上的表现
##   pack = "swarm"  杂兵数量 = 队伍人数
##        = "leader" 头目 (leader) + 喽啰 (species), 总人数 = 队伍人数
##        = "solo"   固定一只
##        = "fixed"  按 list 里的物种固定编队 (头目战)
##   aggro 警觉范围 / roam 游荡半径 / respawn 重生秒数 (0 = 不重生) / speed 游荡速度 / chase 追击速度 (像素, 秒)
##   boss 为真时地图上名字前加"【头目】", 且不重生
const WILD_KINDS := {
	# ---- 苍狼岭 ----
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
	# ---- 黑风寨 ----
	"fz_minion": {"species": "fz_minion", "pack": "swarm", "title": "山贼喽啰挥着刀围了上来！", "label": "山贼喽啰", "art": "bandit_b",
			"bg": BG_FORT, "aggro": 140.0, "roam": 100.0, "respawn": 24.0, "speed": 30.0, "chase": 66.0},
	"fz_dog": {"species": "fz_dog", "pack": "swarm", "title": "几条恶犬龇着牙扑了过来！", "label": "恶犬", "art": "fz_dog",
			"bg": BG_FORT, "aggro": 160.0, "roam": 110.0, "respawn": 22.0, "speed": 36.0, "chase": 74.0},
	"fz_archer": {"species": "fz_archer", "pack": "swarm", "title": "树后闪出几名弓手！", "label": "山贼弓手", "art": "fz_archer",
			"bg": BG_FORT, "aggro": 170.0, "roam": 50.0, "respawn": 28.0, "speed": 24.0, "chase": 62.0},
	"fz_shield": {"species": "fz_shield", "pack": "swarm", "title": "刀盾兵结成阵势压了上来！", "label": "刀盾兵", "art": "fz_shield",
			"bg": BG_FORT, "aggro": 130.0, "roam": 70.0, "respawn": 32.0, "speed": 24.0, "chase": 58.0},
	"fz_cyclops": {"species": "fz_cyclops", "pack": "solo", "title": "独眼龙提着狂风刀拦在聚义厅前！", "label": "独眼龙", "art": "fz_cyclops",
			"bg": BG_FORT, "boss": true, "aggro": 180.0, "roam": 30.0, "respawn": 0.0, "speed": 20.0, "chase": 60.0},
	"fz_chief": {"species": "fz_chief", "pack": "fixed", "list": ["fz_chief", "fz_minion", "fz_archer"],
			"title": "黑风寨主屠千钧拍案而起！", "label": "屠千钧", "art": "fz_chief",
			"bg": BG_FORT, "boss": true, "aggro": 200.0, "roam": 20.0, "respawn": 0.0, "speed": 18.0, "chase": 58.0},
	# ---- 云梦泽 ----
	"sw_croc": {"species": "sw_croc", "pack": "swarm", "title": "泥水里爬出几条泽鳄！", "label": "泽鳄", "art": "sw_croc",
			"bg": BG_SWAMP, "aggro": 130.0, "roam": 80.0, "respawn": 26.0, "speed": 24.0, "chase": 60.0},
	"sw_spider": {"species": "sw_spider", "pack": "swarm", "title": "树丛里垂下一片毒蛛！", "label": "毒蛛", "art": "sw_spider",
			"bg": BG_SWAMP, "aggro": 160.0, "roam": 100.0, "respawn": 22.0, "speed": 34.0, "chase": 72.0},
	"sw_toad": {"species": "sw_toad", "pack": "swarm", "title": "几只瘴气蛙鼓着腮帮跳了出来！", "label": "瘴气蛙", "art": "sw_toad",
			"bg": BG_SWAMP, "aggro": 120.0, "roam": 70.0, "respawn": 26.0, "speed": 22.0, "chase": 58.0},
	"sw_ghost": {"species": "sw_ghost", "pack": "swarm", "title": "水面下浮出几个水鬼！", "label": "水鬼", "art": "sw_ghost",
			"bg": BG_SWAMP, "aggro": 170.0, "roam": 110.0, "respawn": 26.0, "speed": 30.0, "chase": 70.0},
	"sw_adept": {"species": "sw_adept", "leader": "sw_adept", "pack": "leader", "title": "阴阳方士带着水鬼拦住了去路！",
			"label": "阴阳方士", "art": "sw_adept",
			"bg": BG_SWAMP, "aggro": 150.0, "roam": 60.0, "respawn": 34.0, "speed": 26.0, "chase": 62.0},
	"sw_shaman": {"species": "sw_toad", "leader": "sw_shaman", "pack": "leader", "title": "巫祝摇着铃铛走了出来！",
			"label": "巫祝", "art": "sw_shaman",
			"bg": BG_SWAMP, "aggro": 140.0, "roam": 60.0, "respawn": 36.0, "speed": 24.0, "chase": 60.0},
	"sw_priest": {"species": "sw_priest", "pack": "fixed", "list": ["sw_priest", "sw_adept", "sw_shaman"],
			"title": "祭酒邹玄立于祭坛之上！", "label": "邹玄", "art": "sw_priest",
			"bg": BG_SWAMP, "boss": true, "aggro": 200.0, "roam": 20.0, "respawn": 0.0, "speed": 18.0, "chase": 58.0},
	# ---- 太虚雪峰 ----
	"sn_wolf": {"species": "sn_wolf", "pack": "swarm", "title": "雪狼群从雪雾中冲了出来！", "label": "雪狼", "art": "sn_wolf",
			"bg": BG_SNOW, "aggro": 170.0, "roam": 120.0, "respawn": 24.0, "speed": 36.0, "chase": 76.0},
	"sn_ape": {"species": "sn_wolf", "leader": "sn_ape", "pack": "leader", "title": "冰猿捶着胸口挡在雪道上！", "label": "冰猿", "art": "sn_ape",
			"bg": BG_SNOW, "aggro": 140.0, "roam": 80.0, "respawn": 30.0, "speed": 24.0, "chase": 60.0},
	"sn_owl": {"species": "sn_owl", "pack": "swarm", "title": "几只雪枭俯冲而下！", "label": "雪枭", "art": "sn_owl",
			"bg": BG_SNOW, "aggro": 180.0, "roam": 90.0, "respawn": 24.0, "speed": 32.0, "chase": 74.0},
	"sn_spirit": {"species": "sn_spirit", "pack": "swarm", "title": "冰魄灵从冰壁里钻了出来！", "label": "冰魄灵", "art": "sn_spirit",
			"bg": BG_SNOW, "aggro": 150.0, "roam": 90.0, "respawn": 28.0, "speed": 28.0, "chase": 66.0},
	"sn_rogue": {"species": "sn_wolf", "leader": "sn_rogue", "pack": "leader", "title": "剑宗弃徒冷笑着拔出了剑！", "label": "剑宗弃徒", "art": "sn_rogue",
			"bg": BG_SNOW, "aggro": 160.0, "roam": 60.0, "respawn": 34.0, "speed": 26.0, "chase": 64.0},
	"sn_demon": {"species": "sn_demon", "pack": "fixed", "list": ["sn_demon", "sn_rogue", "sn_spirit"],
			"title": "雪域剑魔冷千秋负手立于崖顶！", "label": "冷千秋", "art": "sn_demon",
			"bg": BG_SNOW, "boss": true, "aggro": 200.0, "roam": 20.0, "respawn": 0.0, "speed": 18.0, "chase": 58.0},
	# ---- 机关城 ----
	"mc_dog": {"species": "mc_dog", "pack": "swarm", "title": "机关犬咔嗒作响地冲了过来！", "label": "机关犬", "art": "mc_dog",
			"bg": BG_MECH, "aggro": 170.0, "roam": 100.0, "respawn": 24.0, "speed": 34.0, "chase": 74.0},
	"mc_yong": {"species": "mc_yong", "pack": "swarm", "title": "机关俑迈着沉重的步子围了上来！", "label": "机关俑", "art": "mc_yong",
			"bg": BG_MECH, "aggro": 130.0, "roam": 70.0, "respawn": 30.0, "speed": 22.0, "chase": 56.0},
	"mc_ballista": {"species": "mc_dog", "leader": "mc_ballista", "pack": "leader", "title": "机关弩转动绞盘，瞄准了你们！", "label": "机关弩", "art": "mc_ballista",
			"bg": BG_MECH, "aggro": 180.0, "roam": 30.0, "respawn": 34.0, "speed": 20.0, "chase": 58.0},
	"mc_beast": {"species": "mc_beast", "pack": "solo", "title": "青铜兽发出震耳的铜吼！", "label": "青铜兽", "art": "mc_beast",
			"bg": BG_MECH, "boss": true, "aggro": 180.0, "roam": 50.0, "respawn": 0.0, "speed": 22.0, "chase": 60.0},
	"mc_rogue": {"species": "mc_yong", "leader": "mc_rogue", "pack": "leader", "title": "墨家叛徒驱动机关俑拦住了去路！", "label": "墨家叛徒", "art": "mc_rogue",
			"bg": BG_MECH, "aggro": 150.0, "roam": 60.0, "respawn": 36.0, "speed": 26.0, "chase": 64.0},
	"mc_giant": {"species": "mc_giant", "pack": "fixed", "list": ["mc_giant", "mc_beast", "mc_rogue"],
			"title": "机关巨子玄机缓缓睁开了双眼！", "label": "玄机", "art": "mc_giant",
			"bg": BG_MECH, "boss": true, "aggro": 220.0, "roam": 10.0, "respawn": 0.0, "speed": 16.0, "chase": 54.0},
}


## 按物种与等级生成一名敌人 (战斗面板直接照着这些字段建角色)。
## 物种不存在时返回空字典并报错, 调用方应当跳过。
static func make_enemy(species: String, level: int, suffix := "", art := "") -> Dictionary:
	if not SPECIES.has(species):
		push_error("[Bestiary] 没有这个物种: %s" % species)
		return {}
	var t: Dictionary = SPECIES[species]
	var n := maxi(1, level)
	var d := n - maxi(1, int(t.get("ref", 1)))
	var max_hp := maxi(1, int(round(_num(t.get("hp"), 1.0) + _num(t.get("g_hp"), 0.0) * d)))
	var mp := maxi(0, int(round(_num(t.get("mp"), 0.0))))
	var skills: Array = []
	for s: Variant in (t.get("skills", []) as Array):
		if typeof(s) == TYPE_DICTIONARY:
			var sk := Skills.sanitize(s)
			sk["chance"] = clampf(_num((s as Dictionary).get("chance"), 0.3), 0.0, 1.0)
			skills.append(sk)
	return {
		"side": "enemy",
		"species": species,
		"boss": bool(t.get("boss", false)),
		"name": str(t.get("name", species)) + suffix,
		"short": str(t.get("short", species)) + suffix,
		"art": art if art != "" else str(t.get("art", FALLBACK_ART)),
		"scale": _num(t.get("scale"), 0.56),
		"flip": true,
		"level": n,
		"hp": max_hp, "max_hp": max_hp,
		"atk": maxi(0, int(round(_num(t.get("atk"), 1.0) + _num(t.get("g_atk"), 0.0) * d))),
		"def": maxi(0, int(round(_num(t.get("def"), 0.0) + _num(t.get("g_def"), 0.0) * d))),
		"mp": mp, "max_mp": mp,
		"spd": maxi(1, int(round(_num(t.get("spd"), 1.0) + _num(t.get("g_spd"), 0.0) * d))),
		"skills": skills,
		"drops": _clean_drops(t.get("drops", [])),
		"exp": maxi(0, int(round(_num(t.get("exp"), 0.0)))),
		"coins": maxi(0, int(round(_num(t.get("coins"), 0.0)))),
	}


static func _clean_drops(v: Variant) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	for d: Variant in (v as Array):
		if typeof(d) != TYPE_DICTIONARY:
			continue
		var id := str((d as Dictionary).get("id", ""))
		if Items.def(id).is_empty():
			continue
		var lo := maxi(1, int(_num((d as Dictionary).get("min"), 1.0)))
		out.append({"id": id, "chance": clampf(_num((d as Dictionary).get("chance"), 0.0), 0.0, 1.0),
				"min": lo, "max": maxi(lo, int(_num((d as Dictionary).get("max"), float(lo))))})
	return out


## 把一组敌人包成 encounter, 并累加奖励; 组装失败的敌人 (空字典) 直接跳过
static func _wrap(title: String, bg: String, enemies: Array, music := "battle") -> Dictionary:
	var list: Array = []
	var exp_sum := 0
	var coin_sum := 0
	var drops: Array = []
	for e: Variant in enemies:
		if typeof(e) != TYPE_DICTIONARY or (e as Dictionary).is_empty():
			continue
		var d: Dictionary = e
		list.append(d)
		exp_sum += maxi(0, int(round(_num(d.get("exp"), 0.0))))
		coin_sum += maxi(0, int(round(_num(d.get("coins"), 0.0))))
		drops.append_array(d.get("drops", []) as Array)
	return {"title": title, "bg": bg, "music": music, "enemies": list, "exp": exp_sum, "coins": coin_sum, "drops": drops}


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
		"fixed":
			var list: Array = k.get("list", [])
			for i in list.size():
				enemies.append(make_enemy(str(list[i]), level, MARKS[i] if i > 0 else ""))
		_:
			for i in n:
				enemies.append(make_enemy(species, level, MARKS[i % MARKS.size()] if n > 1 else ""))
	return _wrap(str(k.get("title", "遭遇敌人！")), str(k.get("bg", BG_WILD)), enemies)


## 按 [物种, 等级] 列表组一场遭遇 (试炼塔 / 擂台)
static func fixed_fight(title: String, bg: String, list: Array) -> Dictionary:
	var enemies: Array = []
	var seen := {}
	for e: Variant in list:
		if typeof(e) != TYPE_ARRAY or (e as Array).size() < 2:
			continue
		var sp := str((e as Array)[0])
		var n := int(seen.get(sp, 0))
		seen[sp] = n + 1
		enemies.append(make_enemy(sp, int((e as Array)[1]), MARKS[n] if n > 0 else ""))
	return _wrap(title, bg, enemies)


static func tower_fight(floor_index: int) -> Dictionary:
	if floor_index < 0 or floor_index >= Quests.TOWER.size():
		return {}
	var floor: Dictionary = Quests.TOWER[floor_index]
	return fixed_fight("试炼塔 · 第 %d 层" % (floor_index + 1), BG_TOWER, floor.get("enemies", []))


static func arena_fight(tier: int) -> Dictionary:
	if tier < 0 or tier >= Quests.ARENA.size():
		return {}
	var t: Dictionary = Quests.ARENA[tier]
	return fixed_fight("擂台 · %s" % str(t.get("name", "")), BG_ARENA, t.get("enemies", []))


## 把一份 encounter 收拾成战斗面板能安全使用的形状: 数值夹到合理范围, 坏条目剔除。
## 一个有效敌人都不剩时返回空字典 —— 调用方应当放弃这场战斗。
static func sanitize_encounter(enc: Dictionary) -> Dictionary:
	var raw: Variant = enc.get("enemies", [])
	if typeof(raw) != TYPE_ARRAY:
		return {}
	var list: Array = []
	var exp_sum := 0
	var coin_sum := 0
	var drops: Array = []
	for e: Variant in raw:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var d := _sanitize_enemy(e)
		if d.is_empty():
			continue
		list.append(d)
		exp_sum += int(d["exp"])
		coin_sum += int(d["coins"])
		drops.append_array(d["drops"])
	if list.is_empty():
		return {}
	var bg := str(enc.get("bg", ""))
	if not ResourceLoader.exists(bg):
		bg = BG_ARENA
	return {"title": str(enc.get("title", "遭遇敌人！")), "bg": bg, "music": str(enc.get("music", "battle")),
			"enemies": list, "exp": maxi(0, _int_or(enc.get("exp"), exp_sum)),
			"coins": maxi(0, _int_or(enc.get("coins"), coin_sum)), "drops": drops}


static func is_valid_encounter(enc: Dictionary) -> bool:
	return not sanitize_encounter(enc).is_empty()


## 敌人必须有大于 0 的 max_hp, 否则视为坏条目 (返回空字典)
static func _sanitize_enemy(e: Dictionary) -> Dictionary:
	if not _is_num(e.get("max_hp")) or _num(e.get("max_hp"), 0.0) < 1.0:
		return {}
	var max_hp := clampi(int(round(_num(e.get("max_hp"), 1.0))), 1, STAT_CAP)
	var max_mp := clampi(int(round(_num(e.get("max_mp"), 0.0))), 0, STAT_CAP)
	var flip: Variant = e.get("flip", true)
	var skills: Array = []
	for s: Variant in (e.get("skills", []) as Array):
		if typeof(s) == TYPE_DICTIONARY:
			var sk := Skills.sanitize(s)
			sk["chance"] = clampf(_num((s as Dictionary).get("chance"), 0.3), 0.0, 1.0)
			skills.append(sk)
	return {
		"side": "enemy",
		"species": str(e.get("species", "")),
		"boss": typeof(e.get("boss")) == TYPE_BOOL and bool(e["boss"]),
		"name": str(e.get("name", "敌人")),
		"short": str(e.get("short", e.get("name", "敌人"))),
		"art": str(e.get("art", FALLBACK_ART)),
		"scale": clampf(_num(e.get("scale"), 0.56), 0.1, 1.5),
		"flip": flip if typeof(flip) == TYPE_BOOL else true,
		"level": clampi(int(round(_num(e.get("level"), 1.0))), 1, 99),
		"max_hp": max_hp, "hp": clampi(int(round(_num(e.get("hp"), float(max_hp)))), 1, max_hp),
		"atk": clampi(int(round(_num(e.get("atk"), 1.0))), 0, STAT_CAP),
		"def": clampi(int(round(_num(e.get("def"), 0.0))), 0, STAT_CAP),
		"max_mp": max_mp, "mp": clampi(int(round(_num(e.get("mp"), float(max_mp)))), 0, max_mp),
		"spd": clampi(int(round(_num(e.get("spd"), 1.0))), 1, STAT_CAP),
		"skills": skills,
		"drops": _clean_drops(e.get("drops", [])),
		"exp": clampi(int(round(_num(e.get("exp"), 0.0))), 0, 999999),
		"coins": clampi(int(round(_num(e.get("coins"), 0.0))), 0, 999999),
	}


## 检查物种与荒野据点表有没有配错; 返回问题清单 (空 = 没问题)
static func validate() -> Array[String]:
	var bad: Array[String] = []
	var num_keys := ["hp", "atk", "mp", "spd", "def", "g_hp", "g_atk", "g_spd", "g_def", "exp", "coins", "scale"]
	for id: String in SPECIES:
		var t: Dictionary = SPECIES[id]
		for k: String in ["name", "short", "art"]:
			if typeof(t.get(k)) != TYPE_STRING:
				bad.append("SPECIES[%s] 缺字段或类型不对: %s" % [id, k])
		for k: String in num_keys:
			if not _is_num(t.get(k)):
				bad.append("SPECIES[%s] 的 %s 必须是数字" % [id, k])
		if _is_num(t.get("hp")) and float(t["hp"]) < 1.0:
			bad.append("SPECIES[%s] 的 hp 必须 >= 1" % id)
		if _is_num(t.get("spd")) and float(t["spd"]) < 1.0:
			bad.append("SPECIES[%s] 的 spd 必须 >= 1" % id)
		var skills: Variant = t.get("skills", [])
		if typeof(skills) != TYPE_ARRAY:
			bad.append("SPECIES[%s] 的 skills 必须是数组" % id)
		else:
			for s: Variant in (skills as Array):
				if typeof(s) != TYPE_DICTIONARY:
					bad.append("SPECIES[%s] 的 skills 里有非字典项" % id)
					continue
				var ch := _num((s as Dictionary).get("chance"), -1.0)
				if ch < 0.0 or ch > 1.0:
					bad.append("SPECIES[%s] 的技能「%s」chance 必须在 0~1 之间" % [id, str((s as Dictionary).get("name", ""))])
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
		if not ["swarm", "leader", "solo", "fixed"].has(pack):
			bad.append("WILD_KINDS[%s] 的 pack 只能是 swarm / leader / solo / fixed" % kind)
		elif pack == "leader" and not SPECIES.has(str(k.get("leader", ""))):
			bad.append("WILD_KINDS[%s] 的 leader 指向不存在的物种: %s" % [kind, str(k.get("leader", ""))])
		elif pack == "fixed":
			var list: Variant = k.get("list", [])
			if typeof(list) != TYPE_ARRAY or (list as Array).is_empty():
				bad.append("WILD_KINDS[%s] 的 fixed 编队缺 list" % kind)
			else:
				for sp: Variant in (list as Array):
					if not SPECIES.has(str(sp)):
						bad.append("WILD_KINDS[%s] 的 list 里有不存在的物种: %s" % [kind, str(sp)])
		for key: String in ["title", "label", "art"]:
			if typeof(k.get(key)) != TYPE_STRING or str(k[key]) == "":
				bad.append("WILD_KINDS[%s] 缺字段或类型不对: %s" % [kind, key])
		var map_art := Game.art(str(k.get("art", "")), "sprite")
		if not ResourceLoader.exists(map_art):
			bad.append("WILD_KINDS[%s] 的地图小人贴图不存在: %s" % [kind, map_art])
		for key: String in ["aggro", "roam", "respawn", "speed", "chase"]:
			if not _is_num(k.get(key)) or float(k[key]) < 0.0:
				bad.append("WILD_KINDS[%s] 的 %s 必须是非负数字" % [kind, key])
		var bg := str(k.get("bg", BG_WILD))
		if not ResourceLoader.exists(bg):
			bad.append("WILD_KINDS[%s] 的战斗背景不存在: %s" % [kind, bg])
	for bg: String in [BG_ARENA, BG_WILD, BG_FORT, BG_SWAMP, BG_SNOW, BG_MECH]:
		if not ResourceLoader.exists(bg):
			bad.append("战斗背景不存在: " + bg)
	return bad


static func _is_num(v: Variant) -> bool:
	return (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and not is_nan(v) and not is_inf(v)


static func _num(v: Variant, fallback: float) -> float:
	return float(v) if _is_num(v) else fallback


static func _int_or(v: Variant, fallback: int) -> int:
	return int(v) if _is_num(v) else fallback
