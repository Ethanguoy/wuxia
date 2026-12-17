class_name Quests
extends RefCounted
## 任务表：主线 (MAIN_ORDER 按顺序解锁)、支线、悬赏、试炼塔、擂台。
##
## 任务字段:
##   name       任务名
##   main       是否主线 (主线按 MAIN_ORDER 的顺序解锁, 前面的没完成后面的不会出现)
##   auto       解锁后自动接下 (不用找人领); 否则要去找 giver 领 (giver 会说 intro 台词)
##   type       talk 找 NPC / kill 击杀 / collect 收集 / reach 到达地图 / flag 剧情标记 / level 达到等级
##   target     目标 (NPC id / 物种 id / 物品 id / 地图 id / 标记名); count 需要几个 (talk/reach 恒为 1)
##   objective  HUD 上显示的一句话目标
##   offer_hint 还没接的时候 HUD 显示的提示 (缺省为"去找某某领取任务")
##   turn_in    完成后找谁复命; complete 复命时对方说的话
##              缺省或空: 自动接取的任务达成即自动完成; 找人领的任务 (auto 为假) 回去找 giver 复命
##   giver      发任务的人 (auto 的任务没有); intro 领任务时对方说的话
##   min_level  全队最高等级不到这个数时任务不出现
##   requires   前置任务 id 列表
##   rewards    {coins, exp, items: {id: 数量}, gear: [id...], join: 队友 id, unlock: [地图 id...], flags: [标记...]}
## 改完跑 tools/dev/check_scripts.gd, 指向不存在的东西会被列出来。

const Q_NONE := 0
const Q_ACTIVE := 1
const Q_READY := 2
const Q_DONE := 3

## 任务里提到的 NPC 的名字 (提示文字用)
const NPC_NAMES := {
	"elder": "村长白老", "smith": "铁匠石猛", "trainer": "秦教头", "hunter": "猎户老周", "child": "小石头",
	"yan": "燕小七", "shen": "沈青衣", "tie": "铁山", "mo": "墨离", "ye": "夜无声",
	"cheng_shou": "城守赵烈", "mo_xin": "墨家使者墨辛", "yao_shi": "回春堂药师", "bing_qi": "神兵阁掌柜",
	"bao_shi": "宝石斋掌柜", "tie_jiang": "铁匠欧冶", "zhang_gui": "客栈掌柜", "ta_shi": "守塔人",
	"lei_tai": "擂台教头", "shuo_shi": "说书人", "xiao_er": "酒肆伙计",
}

const DEFS := {
	# ================================================================ 第一章 · 苍狼岭
	"m101": {"name": "初探苍狼岭", "main": true, "auto": true, "type": "reach", "target": "wild",
			"objective": "从村北山道前往苍狼岭",
			"rewards": {"coins": 30, "exp": 20, "items": {"jin_chuang": 2}}},
	"m102": {"name": "狼患", "main": true, "auto": true, "type": "kill", "target": "wolf", "count": 6,
			"objective": "击退草甸上的山狼",
			"rewards": {"coins": 60, "exp": 60, "items": {"jin_chuang": 3, "hui_qi": 2}}},
	"m103": {"name": "猎户的行头", "main": true, "auto": true, "type": "collect", "target": "lang_ya", "count": 4,
			"objective": "收集狼牙交给猎户老周", "turn_in": "hunter",
			"complete": ["好家伙，这几颗牙又尖又亮，正合用。", "这件皮甲你拿去，苍狼岭深处的东西爪子可利着呢。"],
			"rewards": {"coins": 80, "exp": 100, "gear": ["leather"]}},
	"m104": {"name": "密林猪踪", "main": true, "auto": true, "type": "kill", "target": "boar", "count": 5,
			"objective": "击退西侧密林里的野猪",
			"rewards": {"coins": 100, "exp": 140, "gear": ["wolf_charm"]}},
	"m105": {"name": "溪谷蛇影", "main": true, "auto": true, "type": "kill", "target": "snake", "count": 5,
			"objective": "击退东侧溪谷里的毒蛇",
			"rewards": {"coins": 120, "exp": 180, "items": {"hui_qi": 4, "qing_xin": 2}}},
	"m106": {"name": "山贼营地", "main": true, "auto": true, "type": "kill", "target": "bandit_boss", "count": 3,
			"objective": "击溃西北山贼营地的三伙山贼",
			"rewards": {"coins": 160, "exp": 240, "items": {"qiang_hua_shi": 3}}},
	"m107": {"name": "熊穴", "main": true, "auto": true, "type": "kill", "target": "bear", "count": 1,
			"objective": "击退北面熊穴里的黑熊", "min_level": 5,
			"rewards": {"coins": 180, "exp": 320, "gear": ["jian_bai"]}},
	"m108": {"name": "白虎之啸", "main": true, "auto": true, "type": "kill", "target": "tiger", "count": 1,
			"objective": "击退虎啸崖上的白虎", "min_level": 6,
			"rewards": {"coins": 300, "exp": 520, "items": {"gem_atk_1": 1}, "unlock": ["town"]}},
	"m109": {"name": "邯郸城", "main": true, "auto": true, "type": "reach", "target": "town",
			"objective": "从苍狼岭东口沿官道前往邯郸城",
			"rewards": {"coins": 100, "exp": 100}},
	# ================================================================ 第二章 · 邯郸城 / 黑风寨
	"m201": {"name": "城守有请", "main": true, "auto": true, "type": "talk", "target": "cheng_shou",
			"objective": "去邯郸城府衙找城守赵烈",
			"complete": ["少侠来得正好。", "黑风寨的贼人占了东边山口，商队已经月余不敢过路了。",
					"你若能替邯郸除去这伙贼人，城中必有重谢。", "东门外的山道通往黑风寨，出发前先去酒肆见一个人。"],
			"rewards": {"coins": 150, "exp": 200, "unlock": ["fort"]}},
	"m202": {"name": "酒肆里的汉子", "main": true, "auto": true, "type": "talk", "target": "tie",
			"objective": "去城南酒肆找铁山",
			"complete": ["城守让你来的？哼，那帮毛贼我早想会会了。", "我叫铁山，练的是挨打的功夫。",
					"打架我在行，带路吧——有我在，休想碰我身后的人。"],
			"rewards": {"join": "tie", "items": {"jin_chuang": 5}}},
	"m203": {"name": "黑风寨前哨", "main": true, "auto": true, "type": "kill", "target": "fz_minion", "count": 8,
			"objective": "击退黑风寨的喽啰", "min_level": 7,
			"rewards": {"coins": 220, "exp": 420, "items": {"hui_qi": 3}}},
	"m204": {"name": "寨中恶犬", "main": true, "auto": true, "type": "kill", "target": "fz_dog", "count": 5,
			"objective": "击退黑风寨的恶犬", "min_level": 7,
			"rewards": {"coins": 180, "exp": 380, "items": {"qing_xin": 3}}},
	"m205": {"name": "冷箭难防", "main": true, "auto": true, "type": "kill", "target": "fz_archer", "count": 5,
			"objective": "击退黑风寨的弓手", "min_level": 8,
			"rewards": {"coins": 220, "exp": 440, "items": {"qiang_hua_shi": 2}}},
	"m206": {"name": "向城守复命", "main": true, "auto": true, "type": "talk", "target": "cheng_shou",
			"objective": "回邯郸城向城守赵烈复命", "min_level": 8,
			"complete": ["前哨已经清干净了？好！", "这领锁子甲是军中制式，赏你了。",
					"不过寨中还有硬骨头：刀盾兵结阵难破，独眼龙是寨主的左膀右臂。", "量力而行，活着回来。"],
			"rewards": {"coins": 300, "exp": 500, "gear": ["chain"]}},
	"m207": {"name": "刀盾之阵", "main": true, "auto": true, "type": "kill", "target": "fz_shield", "count": 4,
			"objective": "击破黑风寨的刀盾兵", "min_level": 9,
			"rewards": {"coins": 260, "exp": 560, "items": {"ji_feng": 2}}},
	"m208": {"name": "独眼龙", "main": true, "auto": true, "type": "kill", "target": "fz_cyclops", "count": 1,
			"objective": "击败黑风寨二当家独眼龙", "min_level": 9,
			"rewards": {"coins": 400, "exp": 800, "gear": ["dao_kuang"], "items": {"qiang_hua_shi": 3}}},
	"m209": {"name": "黑风寨主", "main": true, "auto": true, "type": "kill", "target": "fz_chief", "count": 1,
			"objective": "击败黑风寨主屠千钧", "min_level": 10,
			"rewards": {"coins": 700, "exp": 1400, "items": {"gem_hp_1": 1, "qiang_hua_shi": 4}}},
	"m210": {"name": "庆功", "main": true, "auto": true, "type": "talk", "target": "cheng_shou",
			"objective": "回邯郸城向城守赵烈报喜", "min_level": 10,
			"complete": ["屠千钧伏诛，黑风寨散了！邯郸百姓都记着你的恩情。", "墨家行馆的墨辛先生正在找你，似乎有要事相商。"],
			"rewards": {"coins": 500, "exp": 800, "items": {"huan_hun": 2}}},
	# ================================================================ 第三章 · 云梦泽
	"m301": {"name": "墨家使者", "main": true, "auto": true, "type": "talk", "target": "mo_xin",
			"objective": "去邯郸城墨家行馆找墨辛", "min_level": 10,
			"complete": ["少侠在黑风寨的事，墨某听说了。", "实不相瞒：阴阳家的人最近在云梦泽聚集，四处搜罗某种东西。",
					"我墨家不愿坐视，奈何分身乏术。", "西门外便是云梦泽，泽中多毒物，请务必小心。"],
			"rewards": {"coins": 300, "exp": 600, "unlock": ["swamp"]}},
	"m302": {"name": "泽中鳄鱼", "main": true, "auto": true, "type": "kill", "target": "sw_croc", "count": 6,
			"objective": "击退云梦泽的泽鳄", "min_level": 11,
			"rewards": {"coins": 320, "exp": 760, "items": {"qing_xin": 4}}},
	"m303": {"name": "蛛网", "main": true, "auto": true, "type": "kill", "target": "sw_spider", "count": 6,
			"objective": "击退云梦泽的毒蛛", "min_level": 11,
			"rewards": {"coins": 320, "exp": 760, "items": {"qiang_hua_shi": 3}}},
	"m304": {"name": "瘴气", "main": true, "auto": true, "type": "kill", "target": "sw_toad", "count": 5,
			"objective": "击退云梦泽的瘴气蛙", "min_level": 12,
			"rewards": {"coins": 360, "exp": 860, "gear": ["serpent_robe"]}},
	"m305": {"name": "琴师墨离", "main": true, "auto": true, "type": "talk", "target": "mo",
			"objective": "去云梦泽营地找墨离", "min_level": 12,
			"complete": ["你就是墨辛叔说的那位少侠？", "我叫墨离，一把琴，一曲烈焰。", "这泽里的方士交给我来对付——群攻的事，我最拿手。"],
			"rewards": {"join": "mo", "items": {"hui_qi": 5}}},
	"m306": {"name": "水鬼", "main": true, "auto": true, "type": "kill", "target": "sw_ghost", "count": 5,
			"objective": "击退云梦泽的水鬼", "min_level": 13,
			"rewards": {"coins": 420, "exp": 1000, "items": {"huan_hun": 2}}},
	"m307": {"name": "阴阳方士", "main": true, "auto": true, "type": "kill", "target": "sw_adept", "count": 5,
			"objective": "击退云梦泽的阴阳方士", "min_level": 13,
			"rewards": {"coins": 460, "exp": 1100, "items": {"qiang_hua_shi": 4}}},
	"m308": {"name": "巫祝", "main": true, "auto": true, "type": "kill", "target": "sw_shaman", "count": 3,
			"objective": "击退云梦泽的巫祝", "min_level": 14,
			"rewards": {"coins": 460, "exp": 1100, "gear": ["yin_yang_pendant"]}},
	"m309": {"name": "祭酒邹玄", "main": true, "auto": true, "type": "kill", "target": "sw_priest", "count": 1,
			"objective": "击败阴阳家祭酒邹玄", "min_level": 14,
			"rewards": {"coins": 1000, "exp": 2200, "items": {"gem_def_1": 1, "qiang_hua_shi": 5}}},
	"m310": {"name": "回报墨辛", "main": true, "auto": true, "type": "talk", "target": "mo_xin",
			"objective": "回邯郸城向墨辛复命", "min_level": 14,
			"complete": ["邹玄竟败了……阴阳家所图不小。", "他们找的是太虚雪峰上的'寒髓'，据说能令机关通灵。",
					"墨家巨子已经去了太虚雪峰，却至今没有消息。", "北门外的山路通往雪峰，拜托了。"],
			"rewards": {"coins": 700, "exp": 1500, "unlock": ["snow"]}},
	# ================================================================ 第四章 · 太虚雪峰
	"m401": {"name": "雪峰之路", "main": true, "auto": true, "type": "reach", "target": "snow",
			"objective": "从邯郸城北门前往太虚雪峰", "min_level": 14,
			"rewards": {"coins": 300, "exp": 700}},
	"m402": {"name": "雪狼", "main": true, "auto": true, "type": "kill", "target": "sn_wolf", "count": 6,
			"objective": "击退太虚雪峰的雪狼", "min_level": 15,
			"rewards": {"coins": 520, "exp": 1300, "items": {"qiang_hua_shi": 3}}},
	"m403": {"name": "冰猿", "main": true, "auto": true, "type": "kill", "target": "sn_ape", "count": 4,
			"objective": "击退太虚雪峰的冰猿", "min_level": 15,
			"rewards": {"coins": 560, "exp": 1400, "gear": ["fox_fur"]}},
	"m404": {"name": "雪枭", "main": true, "auto": true, "type": "kill", "target": "sn_owl", "count": 5,
			"objective": "击退太虚雪峰的雪枭", "min_level": 16,
			"rewards": {"coins": 560, "exp": 1400, "items": {"huan_hun": 3}}},
	"m405": {"name": "夜无声", "main": true, "auto": true, "type": "talk", "target": "ye",
			"objective": "去太虚雪峰营地找夜无声", "min_level": 16,
			"complete": ["……你身上有血腥味，也有侠气。", "我追踪阴阳家的人到这里，路上顺手救了几名墨家弟子。",
					"雪峰深处有个剑魔，剑气伤人于无形——毒，我也会用。"],
			"rewards": {"join": "ye", "items": {"qing_xin": 5}}},
	"m406": {"name": "冰魄灵", "main": true, "auto": true, "type": "kill", "target": "sn_spirit", "count": 5,
			"objective": "击退太虚雪峰的冰魄灵", "min_level": 17,
			"rewards": {"coins": 640, "exp": 1700, "items": {"qiang_hua_shi": 4}}},
	"m407": {"name": "剑宗弃徒", "main": true, "auto": true, "type": "kill", "target": "sn_rogue", "count": 4,
			"objective": "击退太虚雪峰的剑宗弃徒", "min_level": 17,
			"rewards": {"coins": 700, "exp": 1800, "gear": ["sword_frost"]}},
	"m408": {"name": "雪域剑魔", "main": true, "auto": true, "type": "kill", "target": "sn_demon", "count": 1,
			"objective": "击败雪域剑魔冷千秋", "min_level": 18,
			"rewards": {"coins": 1500, "exp": 3200, "items": {"gem_spd_1": 1, "qiang_hua_shi": 6}}},
	"m409": {"name": "墨辛的推断", "main": true, "auto": true, "type": "talk", "target": "mo_xin",
			"objective": "回邯郸城向墨辛复命", "min_level": 18,
			"complete": ["巨子被剑魔困在雪峰，伤势已无大碍。", "阴阳家盗走的寒髓，最终被送进了机关城。",
					"墨家内部有人叛变，机关城已经落入他们手中。", "这是机关城的令符。城中的机关兽认令不认人——你要多加小心。"],
			"rewards": {"coins": 1000, "exp": 2400, "unlock": ["mech"]}},
	# ================================================================ 终章 · 机关城
	"m501": {"name": "机关城", "main": true, "auto": true, "type": "reach", "target": "mech",
			"objective": "从邯郸城墨家行馆后的密道前往机关城", "min_level": 18,
			"rewards": {"coins": 500, "exp": 1200}},
	"m502": {"name": "机关犬", "main": true, "auto": true, "type": "kill", "target": "mc_dog", "count": 6,
			"objective": "击毁机关城外围的机关犬", "min_level": 19,
			"rewards": {"coins": 800, "exp": 2100, "items": {"qiang_hua_shi": 4}}},
	"m503": {"name": "机关俑", "main": true, "auto": true, "type": "kill", "target": "mc_yong", "count": 5,
			"objective": "击毁机关城中的机关俑", "min_level": 19,
			"rewards": {"coins": 860, "exp": 2200, "gear": ["mech_armor"]}},
	"m504": {"name": "机关弩", "main": true, "auto": true, "type": "kill", "target": "mc_ballista", "count": 5,
			"objective": "击毁机关城中的机关弩", "min_level": 20,
			"rewards": {"coins": 900, "exp": 2300, "items": {"huan_hun": 4}}},
	"m505": {"name": "青铜兽", "main": true, "auto": true, "type": "kill", "target": "mc_beast", "count": 2,
			"objective": "击毁机关城的青铜兽", "min_level": 20,
			"rewards": {"coins": 1100, "exp": 2800, "items": {"gem_atk_2": 1}}},
	"m506": {"name": "墨家叛徒", "main": true, "auto": true, "type": "kill", "target": "mc_rogue", "count": 5,
			"objective": "击退墨家叛徒", "min_level": 21,
			"rewards": {"coins": 1100, "exp": 2900, "gear": ["sword_mohist"]}},
	"m507": {"name": "机关巨子", "main": true, "auto": true, "type": "kill", "target": "mc_giant", "count": 1,
			"objective": "击败机关巨子玄机", "min_level": 22,
			"rewards": {"coins": 3000, "exp": 6000, "items": {"gem_atk_3": 1, "gem_hp_3": 1}}},
	"m508": {"name": "天下", "main": true, "auto": true, "type": "talk", "target": "mo_xin",
			"objective": "回邯郸城向墨辛复命", "min_level": 22,
			"complete": ["机关城保住了，巨子也平安归来。", "阴阳家经此一役，短时间内不敢再动。",
					"至于你——从青石村走到邯郸城，这一路的名字，江湖会记住的。", "往后试炼塔、擂台、悬赏榜，都随时欢迎你。"],
			"rewards": {"coins": 2000, "exp": 4000, "gear": ["mo_token"], "flags": ["ending"]}},
	# ================================================================ 支线 (找 NPC 领)
	"s001": {"name": "药师的委托", "auto": false, "giver": "yao_shi", "type": "collect", "target": "she_dan", "count": 5,
			"requires": ["m105"], "objective": "为回春堂药师收集蛇胆",
			"intro": ["少侠留步。我这回春堂缺几味药引，苍狼岭溪谷的蛇胆最好。", "你若顺手采到五枚，我必有谢礼。"],
			"complete": ["好新鲜的蛇胆！这是答应你的丹药。"],
			"rewards": {"coins": 150, "exp": 200, "items": {"hui_qi": 5}}},
	"s002": {"name": "铁匠的强化石", "auto": false, "giver": "tie_jiang", "type": "collect", "target": "lang_ya", "count": 6,
			"requires": ["m102"], "objective": "为铁匠欧冶收集狼牙",
			"intro": ["强化装备要用强化石，可我这儿矿石不够了。", "你去弄六颗狼牙来，我拿它跟行商换石头。"],
			"complete": ["不错不错，这几颗够换一批强化石了。", "装备的强化和宝石镶嵌，在行囊里就能做。"],
			"rewards": {"exp": 250, "items": {"qiang_hua_shi": 4}}},
	"s003": {"name": "宝石商的货物", "auto": false, "giver": "bao_shi", "type": "kill", "target": "fz_minion", "count": 5,
			"requires": ["m203"], "objective": "替宝石斋掌柜击退黑风寨喽啰",
			"intro": ["黑风寨的贼人抢了我一车宝石原石！", "你若能教训他们一番，这颗青玉就归你了。"],
			"complete": ["原石追回来一些，这颗青玉请收下。"],
			"rewards": {"coins": 200, "exp": 400, "items": {"gem_hp_1": 1}}},
	"s004": {"name": "客栈的食材", "auto": false, "giver": "zhang_gui", "type": "kill", "target": "boar", "count": 6,
			"requires": ["m104"], "objective": "替客栈掌柜击退野猪",
			"intro": ["小店招牌菜是野猪肉，可猎户说林子里野猪闹得凶。", "客官若能清掉几头，小店感激不尽。"],
			"complete": ["这下够用半个月了！客官往后住店，算我的。"],
			"rewards": {"coins": 220, "exp": 260, "items": {"huan_hun": 2}}},
	"s005": {"name": "说书人的素材", "auto": false, "giver": "shuo_shi", "type": "kill", "target": "bandit_boss", "count": 2,
			"requires": ["m106"], "objective": "替说书人击溃山贼",
			"intro": ["话说这苍狼岭上，有一伙山贼……", "小老儿想听个新鲜的：少侠去会会他们，回来讲给我听如何？"],
			"complete": ["好！好！这段'少侠夜闯山贼营'，明日就开讲！"],
			"rewards": {"coins": 260, "exp": 300, "items": {"gem_spd_1": 1}}},
	"s006": {"name": "守塔人的考验", "auto": false, "giver": "ta_shi", "type": "flag", "target": "tower_3", "count": 1,
			"requires": ["m109"], "objective": "通过试炼塔第三层",
			"intro": ["试炼塔共十五层，每层都是江湖上有名的凶徒恶兽。", "先登上三层给我看看，这几块强化石就是你的。"],
			"complete": ["三层？有点意思。拿去吧。"],
			"rewards": {"coins": 400, "exp": 500, "items": {"qiang_hua_shi": 5, "gem_def_1": 1}}},
	"s007": {"name": "擂台教头的邀约", "auto": false, "giver": "lei_tai", "type": "flag", "target": "arena_1", "count": 1,
			"requires": ["m109"], "objective": "在擂台赢下第一档",
			"intro": ["邯郸城的擂台，三档高手坐镇。", "打赢第一档'江湖新秀'，我亲自给你发彩头。"],
			"complete": ["漂亮！第一档拿下了。"],
			"rewards": {"coins": 600, "exp": 600, "items": {"gem_atk_1": 1}}},
	"s008": {"name": "城守的军备", "auto": false, "giver": "cheng_shou", "type": "collect", "target": "yin_yang_fu", "count": 6,
			"requires": ["m307"], "objective": "为城守收集阴阳符",
			"intro": ["阴阳家的符能驱瘴避毒，我想多备些发给守城的兵卒。", "有劳少侠从方士身上取六张来。"],
			"complete": ["有了这些符，城里就不怕瘴气了。"],
			"rewards": {"coins": 900, "exp": 1500, "gear": ["chain"]}},
	"s009": {"name": "药师的雪莲", "auto": false, "giver": "yao_shi", "type": "collect", "target": "xue_lian", "count": 5,
			"requires": ["m402"], "objective": "为回春堂药师收集雪莲",
			"intro": ["太虚雪峰的雪莲是救命良药，可雪狼守着，采药人不敢去。", "少侠若能采来五朵，回春堂上下都记你的情。"],
			"complete": ["五朵雪莲，朵朵饱满！"],
			"rewards": {"coins": 1200, "exp": 2000, "items": {"huan_hun": 5}}},
	"s010": {"name": "墨辛的机关零件", "auto": false, "giver": "mo_xin", "type": "collect", "target": "ji_guan_chi", "count": 8,
			"requires": ["m502"], "objective": "为墨辛收集机关齿轮",
			"intro": ["机关城里的齿轮是墨家机密，外流不得。", "击毁机关兽时请把它们带回来，别让阴阳家得了去。"],
			"complete": ["一个不少。墨家欠你一个人情。"],
			"rewards": {"coins": 1600, "exp": 3000, "gear": ["halberd_mech"]}},
}

## 主线顺序
const MAIN_ORDER := [
	"m101", "m102", "m103", "m104", "m105", "m106", "m107", "m108", "m109",
	"m201", "m202", "m203", "m204", "m205", "m206", "m207", "m208", "m209", "m210",
	"m301", "m302", "m303", "m304", "m305", "m306", "m307", "m308", "m309", "m310",
	"m401", "m402", "m403", "m404", "m405", "m406", "m407", "m408", "m409",
	"m501", "m502", "m503", "m504", "m505", "m506", "m507", "m508",
]

## 悬赏 (可重复): 击杀某物种 count 个, 找悬赏榜领赏
const BOUNTIES := [
	{"id": "b_wolf", "name": "狼患", "species": "wolf", "count": 8, "map": "wild", "rewards": {"coins": 120, "exp": 150, "items": {"lang_ya": 2}}},
	{"id": "b_boar", "name": "野猪", "species": "boar", "count": 6, "map": "wild", "rewards": {"coins": 150, "exp": 180, "items": {"jin_chuang": 3}}},
	{"id": "b_snake", "name": "毒蛇", "species": "snake", "count": 6, "map": "wild", "rewards": {"coins": 180, "exp": 220, "items": {"hui_qi": 2}}},
	{"id": "b_minion", "name": "山贼", "species": "fz_minion", "count": 10, "map": "fort", "rewards": {"coins": 320, "exp": 480, "items": {"qiang_hua_shi": 1}}},
	{"id": "b_croc", "name": "泽鳄", "species": "sw_croc", "count": 8, "map": "swamp", "rewards": {"coins": 480, "exp": 760, "items": {"qiang_hua_shi": 2}}},
	{"id": "b_wolf2", "name": "雪狼", "species": "sn_wolf", "count": 8, "map": "snow", "rewards": {"coins": 760, "exp": 1200, "items": {"qiang_hua_shi": 2}}},
	{"id": "b_yong", "name": "机关俑", "species": "mc_yong", "count": 8, "map": "mech", "rewards": {"coins": 1100, "exp": 1800, "items": {"qiang_hua_shi": 3}}},
]

## 试炼塔: 每层 enemies = [[物种, 等级], ...], rewards 为首通奖励
const TOWER := [
	{"enemies": [["wolf", 3], ["wolf", 3], ["wolf", 3]], "rewards": {"coins": 80, "exp": 80, "items": {"jin_chuang": 3}}},
	{"enemies": [["boar", 4], ["boar", 4], ["boar", 4]], "rewards": {"coins": 100, "exp": 120, "items": {"hui_qi": 3}}},
	{"enemies": [["snake", 5], ["snake", 5], ["bandit_boss", 5]], "rewards": {"coins": 150, "exp": 180, "items": {"qiang_hua_shi": 2}}},
	{"enemies": [["bear", 6], ["wolf", 6], ["wolf", 6]], "rewards": {"coins": 200, "exp": 260, "gear": ["jian_bai"]}},
	{"enemies": [["tiger", 7], ["boar", 7], ["boar", 7]], "rewards": {"coins": 260, "exp": 340, "items": {"gem_atk_1": 1}}},
	{"enemies": [["fz_minion", 8], ["fz_minion", 8], ["fz_minion", 8], ["fz_minion", 8]], "rewards": {"coins": 320, "exp": 460, "items": {"qiang_hua_shi": 3}}},
	{"enemies": [["fz_dog", 9], ["fz_dog", 9], ["fz_archer", 9], ["fz_archer", 9]], "rewards": {"coins": 380, "exp": 560, "gear": ["rattan"]}},
	{"enemies": [["fz_shield", 10], ["fz_shield", 10], ["fz_cyclops", 10]], "rewards": {"coins": 480, "exp": 760, "items": {"gem_def_1": 1}}},
	{"enemies": [["fz_chief", 11], ["fz_minion", 11], ["fz_archer", 11]], "rewards": {"coins": 700, "exp": 1100, "gear": ["jian_han"]}},
	{"enemies": [["sw_croc", 13], ["sw_croc", 13], ["sw_spider", 13], ["sw_adept", 13]], "rewards": {"coins": 800, "exp": 1400, "items": {"qiang_hua_shi": 4}}},
	{"enemies": [["sw_shaman", 14], ["sw_adept", 14], ["sw_adept", 14], ["sw_ghost", 14]], "rewards": {"coins": 900, "exp": 1600, "gear": ["qin_mo"]}},
	{"enemies": [["sw_priest", 15], ["sw_toad", 15], ["sw_toad", 15]], "rewards": {"coins": 1200, "exp": 2200, "items": {"gem_hp_2": 1}}},
	{"enemies": [["sn_wolf", 17], ["sn_wolf", 17], ["sn_spirit", 17], ["sn_spirit", 17]], "rewards": {"coins": 1300, "exp": 2500, "items": {"qiang_hua_shi": 5}}},
	{"enemies": [["sn_rogue", 18], ["sn_rogue", 18], ["sn_owl", 18], ["sn_ape", 18]], "rewards": {"coins": 1500, "exp": 3000, "gear": ["ice_bead"]}},
	{"enemies": [["sn_demon", 19], ["sn_spirit", 19], ["sn_spirit", 19]], "rewards": {"coins": 2500, "exp": 5000, "items": {"gem_atk_3": 1}}},
]

## 擂台: 三档高手, 首胜给大奖, 之后每次只给四分之一的铜钱
const ARENA := [
	{"id": "a1", "name": "江湖新秀", "enemies": [["bandit_boss", 8], ["fz_archer", 8], ["fz_dog", 8]],
			"rewards": {"coins": 400, "exp": 500, "items": {"gem_def_1": 1}}},
	{"id": "a2", "name": "成名高手", "enemies": [["fz_cyclops", 13], ["sw_adept", 13], ["sw_shaman", 13], ["sw_spider", 13]],
			"rewards": {"coins": 1000, "exp": 1500, "items": {"gem_hp_2": 1}}},
	{"id": "a3", "name": "一代宗师", "enemies": [["sn_demon", 22], ["mc_beast", 22], ["mc_rogue", 22]],
			"rewards": {"coins": 2400, "exp": 4000, "items": {"gem_spd_3": 1}}},
]


static func has(id: String) -> bool:
	return DEFS.has(id)


## 取任务定义; 不存在时返回空字典
static func def(id: String) -> Dictionary:
	return DEFS[id] if DEFS.has(id) else {}


static func npc_name(id: String) -> String:
	return str(NPC_NAMES.get(id, id))


static func is_main(id: String) -> bool:
	return bool(def(id).get("main", false))


## 数据表自检: 返回问题清单 (空 = 没问题)
static func validate() -> Array[String]:
	var bad: Array[String] = []
	var types := ["talk", "kill", "collect", "reach", "flag", "level"]
	for id: String in DEFS:
		var q: Dictionary = DEFS[id]
		if typeof(q.get("name")) != TYPE_STRING or str(q["name"]) == "":
			bad.append("任务 %s 缺 name" % id)
		var t := str(q.get("type", ""))
		if not types.has(t):
			bad.append("任务 %s 的 type 不认识: %s" % [id, t])
			continue
		if typeof(q.get("target")) != TYPE_STRING or str(q["target"]) == "":
			bad.append("任务 %s 缺 target" % id)
		elif t == "kill" and not Bestiary.SPECIES.has(str(q["target"])) and str(q["target"]) != "any":
			bad.append("任务 %s 指向不存在的物种: %s" % [id, str(q["target"])])
		elif t == "collect" and not Items.has(str(q["target"])):
			bad.append("任务 %s 指向不存在的物品: %s" % [id, str(q["target"])])
		elif t == "reach" and not Maps.has(str(q["target"])):
			bad.append("任务 %s 指向不存在的地图: %s" % [id, str(q["target"])])
		elif t == "talk" and not NPC_NAMES.has(str(q["target"])):
			bad.append("任务 %s 指向没有名字的 NPC: %s" % [id, str(q["target"])])
		if t != "talk" and t != "reach" and (not (q.get("count") is int) or int(q["count"]) < 1):
			bad.append("任务 %s 的 count 必须是正整数" % id)
		if not bool(q.get("auto", false)) and (typeof(q.get("giver")) != TYPE_STRING or str(q["giver"]) == ""):
			bad.append("任务 %s 不是自动接取, 必须有 giver" % id)
		for k: String in ["giver", "turn_in"]:
			if typeof(q.get(k)) == TYPE_STRING and str(q[k]) != "" and not NPC_NAMES.has(str(q[k])):
				bad.append("任务 %s 的 %s 指向没有名字的 NPC: %s" % [id, k, str(q[k])])
		for req: String in (q.get("requires", []) as Array):
			if not DEFS.has(str(req)):
				bad.append("任务 %s 的前置不存在: %s" % [id, str(req)])
		var r: Variant = q.get("rewards", {})
		if typeof(r) != TYPE_DICTIONARY:
			bad.append("任务 %s 的 rewards 必须是字典" % id)
			continue
		for item_id: String in ((r as Dictionary).get("items", {}) as Dictionary):
			if not Items.has(item_id):
				bad.append("任务 %s 的奖励物品不存在: %s" % [id, item_id])
		for gid: String in ((r as Dictionary).get("gear", []) as Array):
			if str(Items.def(str(gid)).get("type", "")) != "gear":
				bad.append("任务 %s 的奖励装备不存在: %s" % [id, str(gid)])
		var join := str((r as Dictionary).get("join", ""))
		if join != "" and not Game.ROSTER.has(join):
			bad.append("任务 %s 的奖励队友不存在: %s" % [id, join])
		for mid: String in ((r as Dictionary).get("unlock", []) as Array):
			if not Maps.has(str(mid)):
				bad.append("任务 %s 要解锁的地图不存在: %s" % [id, str(mid)])
	# 收集类任务的物品必须有地方能拿到: 敌人掉落、任务/悬赏/塔/擂台奖励或商店货架
	var sources := {}
	for sp: String in Bestiary.SPECIES:
		for d: Variant in ((Bestiary.SPECIES[sp] as Dictionary).get("drops", []) as Array):
			if typeof(d) == TYPE_DICTIONARY:
				sources[str((d as Dictionary).get("id", ""))] = true
	for other: String in DEFS:
		for item_id: String in (((DEFS[other] as Dictionary).get("rewards", {}) as Dictionary).get("items", {}) as Dictionary):
			sources[item_id] = true
	for list: Array in [BOUNTIES, TOWER, ARENA]:
		for e: Variant in list:
			for item_id: String in (((e as Dictionary).get("rewards", {}) as Dictionary).get("items", {}) as Dictionary):
				sources[item_id] = true
	for shop_id: String in Items.SHOPS:
		for gid: String in ((Items.SHOPS[shop_id] as Dictionary).get("goods", []) as Array):
			sources[gid] = true
	for id: String in DEFS:
		var q: Dictionary = DEFS[id]
		if str(q.get("type", "")) == "collect" and not sources.has(str(q.get("target", ""))):
			bad.append("任务 %s 要收集的 %s 没有任何来源 (敌人掉落 / 奖励 / 商店都没有)" % [id, str(q.get("target", ""))])
	var seen := {}
	for id: String in MAIN_ORDER:
		if not DEFS.has(id):
			bad.append("MAIN_ORDER 里的任务不存在: " + id)
		elif not bool((DEFS[id] as Dictionary).get("main", false)):
			bad.append("MAIN_ORDER 里的 %s 没有标成 main" % id)
		seen[id] = true
	for id: String in DEFS:
		if bool((DEFS[id] as Dictionary).get("main", false)) and not seen.has(id):
			bad.append("主线任务 %s 没有排进 MAIN_ORDER" % id)
	var b_ids := {}
	for b: Dictionary in BOUNTIES:
		var id := str(b.get("id", ""))
		if b_ids.has(id):
			bad.append("悬赏 id 重复: " + id)
		b_ids[id] = true
		if not Bestiary.SPECIES.has(str(b.get("species", ""))):
			bad.append("悬赏 %s 指向不存在的物种: %s" % [id, str(b.get("species", ""))])
		if not Maps.has(str(b.get("map", ""))):
			bad.append("悬赏 %s 指向不存在的地图: %s" % [id, str(b.get("map", ""))])
		if not (b.get("count") is int) or int(b["count"]) < 1:
			bad.append("悬赏 %s 的 count 必须是正整数" % id)
	if TOWER.is_empty():
		bad.append("试炼塔至少要有一层")
	for i in TOWER.size():
		var floor: Dictionary = TOWER[i]
		if typeof(floor.get("enemies")) != TYPE_ARRAY or (floor["enemies"] as Array).is_empty():
			bad.append("试炼塔第 %d 层没有敌人" % (i + 1))
			continue
		for e: Variant in (floor["enemies"] as Array):
			if typeof(e) != TYPE_ARRAY or (e as Array).size() < 2 or not Bestiary.SPECIES.has(str((e as Array)[0])):
				bad.append("试炼塔第 %d 层有敌人配错了" % (i + 1))
	var a_ids := {}
	for i in ARENA.size():
		var a: Dictionary = ARENA[i]
		var id := str(a.get("id", ""))
		if id == "" or a_ids.has(id):
			bad.append("擂台第 %d 档的 id 为空或重复" % (i + 1))
		a_ids[id] = true
		for e: Variant in (a.get("enemies", []) as Array):
			if typeof(e) != TYPE_ARRAY or (e as Array).size() < 2 or not Bestiary.SPECIES.has(str((e as Array)[0])):
				bad.append("擂台第 %d 档有敌人配错了" % (i + 1))
	return bad
