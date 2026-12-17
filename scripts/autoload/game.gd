extends Node
## 全局单例：主线进度、队伍与角色属性、背包与装备、任务、存档读档、商店、设置、场景切换（带淡入淡出）。
## 数据表都在 scripts/data/ 下: 物品 Items / 技能 Skills / 任务 Quests / 地图 Maps / 敌人 Bestiary。

signal quest_changed
signal coins_changed(count: int)
signal party_changed
signal items_changed(count: int)
signal inv_changed                 ## 背包里任何东西的数量变了
signal quests_changed              ## 任务状态或进度变了

enum Stage { MEET_ELDER, MEET_SMITH, MEET_TRAINER, HIT_DUMMY, DUMMY_DONE, CLEAR_BANDITS, REPORT, DONE }

const DUMMY_TARGET := 5
const BANDIT_TARGET := 3        ## 要击退的恶徒据点数
const POINTS_PER_LEVEL := 2     ## 每升一级得到的可分配点
const GAIN_HP := 20             ## 1 点加在"生命"上: 最大生命 +20
const GAIN_ATK := 3             ## 1 点加在"武力"上: 武力 +3
const GAIN_MP := 10             ## 1 点加在"法力"上: 最大法力 +10
const GAIN_SPD := 2             ## 1 点加在"速度"上: 速度 +2
const REST_PCT := 0.25          ## 每场战斗胜利后回复的最大生命比例
const SWORD_ATK := 4            ## 青锋剑的武力 (现在作为装备实例发放, 保留给旧代码显示用)
const MAX_LEVEL := 30           ## 等级上限
const MAX_PARTY := 6            ## 全队人数上限 (上阵 + 后备)
const MAX_ACTIVE := 4           ## 同时上阵的人数上限 (战斗面板每边最多站 4 个)
const STAT_CAP := 9999          ## 读档时单项属性的上限, 坏档里的天文数字会被夹回来
const COUNT_CAP := 999999       ## 铜钱 / 击倒数之类的计数上限
const START_ITEMS := 3          ## 开局自带的金创药
const SCENE_MENU := "res://scenes/start_menu.tscn"
const SCENE_VILLAGE := "res://scenes/village.tscn"
const SCENE_WILD := "res://scenes/wild.tscn"
const SAVE_PATH := "user://save.json"
const SETTINGS_PATH := "user://settings.cfg"
const SAVE_VERSION := 2
const SAVE_BACKUP_SUFFIX := ".bak"   ## 上一份存档: 主存档写坏时从这里读回来
const SAVE_TEMP_SUFFIX := ".tmp"     ## 写入中的临时文件

const CHAR_DIR := "res://assets/art/characters"
const ART_DIRS := {"portrait": "portraits", "sprite": "sprites", "face": "faces"}

## 可入队的角色模板。技能在 Skills.LEARN 里按等级学, 这里的 skill/kind/mul 只是第一个技能 (旧代码用)。
const ROSTER := {
	"hero": {"name": "少侠", "hp": 100, "atk": 16, "mp": 60, "spd": 12,
			"skill": "破风一剑", "kind": "damage", "mul": 1.9},
	"yan": {"name": "燕小七", "hp": 80, "atk": 16, "mp": 40, "spd": 18,
			"skill": "疾风刺", "kind": "damage", "mul": 2.0},
	"shen": {"name": "沈青衣", "hp": 70, "atk": 12, "mp": 80, "spd": 14,
			"skill": "回春诀", "kind": "heal", "mul": 2.6},
	"tie": {"name": "铁山", "hp": 140, "atk": 11, "mp": 30, "spd": 8,
			"skill": "铁布衫", "kind": "buff", "mul": 1.0},
	"mo": {"name": "墨离", "hp": 72, "atk": 17, "mp": 90, "spd": 13,
			"skill": "烈焰曲", "kind": "damage", "mul": 1.05},
	"ye": {"name": "夜无声", "hp": 82, "atk": 15, "mp": 60, "spd": 17,
			"skill": "蚀骨钉", "kind": "damage", "mul": 1.3},
}

## 老货架 (铁匠铺 / 猎户): 金创药与三样永久强化, 强化每买一次涨价。新商店 (Items.SHOPS) 卖的是物品表里的东西。
##   kind = "item"    消耗品, 买一次库存 +1, 不涨价
##   kind = "upgrade" 永久强化, 全队生效, 每买一次涨价; effect = [角色属性名, 增量]
const GOODS := [
	{"id": "talisman", "kind": "item", "name": "金创药", "desc": "战斗中服用，回复四成气血", "price": 15},
	{"id": "atk", "kind": "upgrade", "effect": ["atk", 2], "name": "磨刀石", "desc": "全队武力 +2（永久）", "price": 50},
	{"id": "hp", "kind": "upgrade", "effect": ["max_hp", 15], "name": "护心镜", "desc": "全队生命 +15（永久）", "price": 50},
	{"id": "spd", "kind": "upgrade", "effect": ["spd", 1], "name": "轻身草鞋", "desc": "全队速度 +1（永久）", "price": 40},
]
const GOOD_GROWTH := 0.5        ## 永久强化每买一次, 价格 +50%
const ITEM_ID := "talisman"     ## 金创药在老货架上的 id
## 永久强化允许改的角色属性 (Member 的字段名)
const UPGRADE_STATS := ["max_hp", "atk", "spd", "max_mp"]


## 角色美术路径: kind 取 portrait / sprite / face; 类型不对时返回空字符串 (并报错)
static func art(id: String, kind := "sprite") -> String:
	var sub: String = ART_DIRS.get(kind, "")
	if sub == "":
		push_error("[Game] 未知的美术类型: %s" % kind)
		return ""
	return "%s/%s/%s.png" % [CHAR_DIR, sub, id]


## 是不是能安全转成数字的值 (存档、配置、数据表里的坏值靠它挡住)
static func _is_num(v: Variant) -> bool:
	return (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and not is_nan(v) and not is_inf(v)


## 把存档里的值转成整数: 数字原样取整, 数字字符串也认, 其余一律用默认值
static func _int_or(v: Variant, fallback: int) -> int:
	if _is_num(v):
		return int(v)
	if typeof(v) == TYPE_STRING and (v as String).is_valid_int():
		return int(v)
	return fallback


## 队伍成员：生命 / 武力 / 法力 / 速度 四项属性 + 等级与可分配点 + 身上的装备。
## 面板和战斗里的实际数值要问 max_hp_of() / atk_of() / def_of() / max_mp_of() / spd_of() (含装备)。
class Member extends RefCounted:
	var id := ""
	var name := ""
	var level := 1
	var xp := 0
	var max_hp := 100
	var hp := 100
	var atk := 20
	var max_mp := 60
	var mp := 60
	var spd := 12
	var points := 0            ## 还没分配的属性点
	var skill_name := ""
	var skill_kind := "damage"  ## damage 伤害 / heal 治疗 / buff 增益 ...
	var skill_mul := 1.9
	var equip := {}            ## 部位 (weapon/armor/charm) -> 装备实例的 uid

	func exp_needed() -> int:
		# 35 × 等级^1.8：按自动通关机器人实测的各章经验收入标定，
		# 让队伍等级大致跟上地图等级 (苍狼岭 2-7 / 黑风寨 7-11 / 云梦泽 11-15 / 雪峰 15-19 / 机关城 19-23)。
		# 老曲线 (30 × 等级) 太缓, 通关时队伍会高出十几级, 战斗毫无压力。
		return int(round(35.0 * pow(float(level), 1.8)))

	func to_dict() -> Dictionary:
		return {"id": id, "level": level, "xp": xp, "max_hp": max_hp, "hp": hp, "atk": atk,
				"max_mp": max_mp, "mp": mp, "spd": spd, "points": points, "equip": equip.duplicate()}


var stage: int = Stage.MEET_ELDER
var dummies_hit := 0
var bandits_killed := 0        ## 已击退的恶徒据点数
var coins := 0
var has_sword := false         ## 序章里领到青锋剑 (同时会得到一件青锋剑装备)
var kills := 0                 ## 荒野里击退的野兽 / 山贼数
var upgrades := {}             ## 永久强化买了多少次 (老货架上每样强化一件)
var party: Array[Member] = []  ## 上阵的成员 (最多 MAX_ACTIVE 人)
var reserve: Array[Member] = []  ## 后备成员 (同样分经验)
var inv := {}                  ## 物品 id -> 数量
var gear: Array = []           ## 装备实例 [{uid, id, plus, gems:[宝石 id...]}]
var next_uid := 1
var quests := {}               ## 任务 id -> {state, count}
var flags := {}                ## 剧情标记与已解锁地图 (map_<id>)
var bounties := {}             ## 悬赏 id -> 已完成数 (当前这一轮)
var tower_floor := 0           ## 试炼塔已通关的层数
var arena_wins := {}           ## 擂台档位 id -> 胜场数
var tracked := ""              ## HUD 追踪的任务 id (空 = 跟着主线)
var playtime := 0.0            ## 游戏内时间 (秒, 暂停与战斗中不计)

## 金创药存量 (全队共用)。旧代码里的 Game.items 现在就是背包里的金创药。
var items: int:
	get:
		return item_count("jin_chuang")
	set(value):
		inv["jin_chuang"] = clampi(_int_or(value, 0), 0, COUNT_CAP)

## 输入锁: 对话 / 商店 / 战斗 / 场景切换各自持有一把, 全部放手后玩家才能移动和点击。
## 新代码请用 lock_input() / unlock_input(); 直接给 input_locked 赋值仍然有效
## (true = 加一把无名锁, false = 全部解开)。
var _input_locks: Dictionary = {}
var input_locked: bool:
	get:
		return not _input_locks.is_empty()
	set(value):
		if value:
			_input_locks["_"] = true
		else:
			_input_locks.clear()

var in_game := false             ## 在地图里时才允许存档
var hud: Hud = null              ## 当前场景的 HUD
var field: FieldMap = null       ## 当前的地图, HUD 用它找任务目标的位置
var after_dialog: Callable = Callable()
var debug_enabled := false       ## WUXIA_DEBUG=1 时开启调试快捷键
var scene := SCENE_VILLAGE       ## 读档后回到哪张地图的场景路径 (存档里记着)
var map_id := "village"          ## 读档后回到哪张地图
var pending_spawn := ""          ## 传送口指定的下张地图出生点
var save_path := SAVE_PATH       ## 自检脚本 (WUXIA_SHOTS) 会换成单独的文件, 不碰玩家的存档
var _switching := false          ## 场景切换进行中 (连点两下只切一次)


func _ready() -> void:
	# 关窗口时先停掉声音再退出, 避免退出瞬间音频资源仍被占用
	get_tree().auto_accept_quit = false
	UI.use_brush_cursor()
	debug_enabled = OS.get_environment("WUXIA_DEBUG") == "1"
	if OS.get_environment("WUXIA_SHOTS") != "":
		save_path = "user://save_selftest.json"
	load_settings()
	reset()
	if debug_enabled:
		for msg in validate_data():
			push_warning("[Game] " + msg)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()


func _process(delta: float) -> void:
	if in_game and not get_tree().paused:
		playtime += delta


## 退出游戏 (先停声音, 留两帧给音频线程收尾)
func quit_game() -> void:
	Audio.stop_all()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit()


## 回到开局状态 (只改内存, 不碰存档文件)
func reset() -> void:
	stage = Stage.MEET_ELDER
	dummies_hit = 0
	bandits_killed = 0
	coins = 0
	has_sword = false
	kills = 0
	upgrades = _empty_upgrades()
	clear_input_locks()
	in_game = false
	after_dialog = Callable()
	party.clear()
	reserve.clear()
	inv = {"jin_chuang": START_ITEMS}
	gear.clear()
	next_uid = 1
	quests = {}
	flags = {}
	bounties = {}
	tower_floor = 0
	arena_wins = {}
	tracked = ""
	playtime = 0.0
	scene = SCENE_VILLAGE
	map_id = "village"
	pending_spawn = ""
	add_member("hero", true)


func _empty_upgrades() -> Dictionary:
	var out := {}
	for id in upgrade_ids():
		out[id] = 0
	return out


# =====================================================================
#  输入锁
# =====================================================================
func lock_input(token: String) -> void:
	_input_locks[token] = true


func unlock_input(token: String) -> void:
	_input_locks.erase(token)


## 解开所有输入锁; keep 指定的这一把留着 (例如场景切换还没淡入完)
func clear_input_locks(keep := "") -> void:
	if keep != "" and _input_locks.has(keep):
		_input_locks = {keep: true}
	else:
		_input_locks.clear()


# =====================================================================
#  队伍与编成
# =====================================================================
## 主角 (队伍第 1 人)
func hero() -> Member:
	if party.is_empty():
		var m := member("hero")
		if m == null:
			m = add_member("hero")
		elif not party.has(m):
			reserve.erase(m)
			party.push_front(m)
	return party[0]


## 全队成员 (上阵 + 后备)
func all_members() -> Array[Member]:
	var out: Array[Member] = []
	out.append_array(party)
	out.append_array(reserve)
	return out


func member(id: String) -> Member:
	for m in party:
		if m.id == id:
			return m
	for m in reserve:
		if m.id == id:
			return m
	return null


func has_member(id: String) -> bool:
	return member(id) != null


## 按模板新建一名成员 (不进队伍)
func _make_member(id: String) -> Member:
	var t: Dictionary = ROSTER[id]
	var m := Member.new()
	m.id = id
	m.name = str(t.get("name", id))
	m.max_hp = maxi(1, int(t.get("hp", 1)))
	m.hp = m.max_hp
	m.atk = maxi(0, int(t.get("atk", 0)))
	m.max_mp = maxi(0, int(t.get("mp", 0)))
	m.mp = m.max_mp
	m.spd = maxi(1, int(t.get("spd", 1)))
	m.skill_name = str(t.get("skill", ""))
	m.skill_kind = str(t.get("kind", "damage"))
	m.skill_mul = float(t.get("mul", 1.0))
	return m


## 招一个人入队: 上阵满了就进后备。角色表里没有这个人时返回 null (并报错), 不会崩。
## silent 为假时会播提示、通知界面并存档。
func add_member(id: String, silent := true) -> Member:
	if has_member(id):
		return member(id)
	if not ROSTER.has(id):
		push_error("[Game] 角色表里没有这个人: %s" % id)
		return null
	if all_members().size() >= MAX_PARTY:
		push_warning("[Game] 全队已满 (%d 人), %s 没能入队" % [MAX_PARTY, id])
		return null
	var m := _make_member(id)
	if party.size() < MAX_ACTIVE:
		party.append(m)
	else:
		reserve.append(m)
	if not silent:
		party_changed.emit()
		checkpoint()
	return m


## 上阵 / 下阵。主角必须留在阵上; 下阵后队伍至少留一人。
func set_active(id: String, on: bool) -> bool:
	var m := member(id)
	if m == null or (id == "hero" and not on):
		return false
	if on and party.has(m):
		return true
	if not on and not party.has(m):
		return true
	if not on and party.size() <= 1:
		return false
	if on and party.size() >= MAX_ACTIVE:
		return false
	party.erase(m)
	reserve.erase(m)
	if on:
		party.append(m)
	else:
		reserve.append(m)
	party_changed.emit()
	return true


## 在阵上把某人往前 (delta = -1) 或往后 (delta = 1) 挪一位
func move_in_party(id: String, delta: int) -> bool:
	var i := -1
	for k in party.size():
		if party[k].id == id:
			i = k
	if i < 0:
		return false
	var j := clampi(i + delta, 0, party.size() - 1)
	if j == i:
		return false
	var m := party[i]
	party.remove_at(i)
	party.insert(j, m)
	party_changed.emit()
	return true


## 把气血 / 法力夹回当前上限之内 (换了装备之后上限会变)
func clamp_vitals(m: Member) -> void:
	if m == null:
		return
	m.hp = clampi(m.hp, 1, maxi(1, max_hp_of(m)))
	m.mp = clampi(m.mp, 0, maxi(0, max_mp_of(m)))


## 全队气血、法力回满
func full_restore() -> void:
	for m in all_members():
		m.hp = max_hp_of(m)
		m.mp = max_mp_of(m)
	party_changed.emit()


## 一场战斗胜利后调息: 上阵的人回复一部分气血, 全队法力回满
func rest_after_battle() -> void:
	for m in party:
		m.hp = mini(max_hp_of(m), m.hp + int(round(max_hp_of(m) * REST_PCT)))
	for m in all_members():
		m.mp = max_mp_of(m)
	party_changed.emit()


## 全队各得一份经验, 返回升级提示 (没有升级则为空)
func add_exp_all(amount: int) -> Array[String]:
	var ups: Array[String] = []
	if amount <= 0:
		return ups
	for m in all_members():
		m.xp = mini(m.xp + amount, COUNT_CAP)
		while m.level < MAX_LEVEL and m.xp >= m.exp_needed():
			m.xp -= m.exp_needed()
			m.level += 1
			m.points += POINTS_PER_LEVEL
			m.hp = max_hp_of(m)
			m.mp = max_mp_of(m)
			var line := "%s 升至 %d 级，获得 %d 点可分配点" % [m.name, m.level, POINTS_PER_LEVEL]
			var nxt := Skills.next_learn(m.id, m.level - 1)
			if not nxt.is_empty() and int(nxt["level"]) == m.level:
				line += "，领悟「%s」" % str(nxt["name"])
			ups.append(line)
		if m.level >= MAX_LEVEL:
			m.xp = 0
	party_changed.emit()
	if not ups.is_empty():
		Audio.play_sfx("quest", -6.0)
		_auto_accept()      # 有等级门槛的主线: 升到门槛就接上, 不用等下次交任务或换地图
	return ups


## 全队最高的等级
func max_level() -> int:
	var lv := 1
	for m in all_members():
		lv = maxi(lv, m.level)
	return lv


## 全队还没分配的属性点总数
func unspent_points() -> int:
	var n := 0
	for m in all_members():
		n += m.points
	return n


## 分配 1 点属性: attr 取 "hp" / "atk" / "mp" / "spd"
func allocate(m: Member, attr: String) -> bool:
	if m == null or m.points <= 0:
		return false
	match attr:
		"hp":
			m.max_hp += GAIN_HP
			m.hp += GAIN_HP
		"atk":
			m.atk += GAIN_ATK
		"mp":
			m.max_mp += GAIN_MP
			m.mp += GAIN_MP
		"spd":
			m.spd += GAIN_SPD
		_:
			return false
	m.points -= 1
	party_changed.emit()
	return true


## 某成员已学会的技能 (按学会先后)
func skills_of(m: Member) -> Array[Dictionary]:
	if m == null:
		return []
	return Skills.learned(m.id, m.level)


# =====================================================================
#  装备与属性
# =====================================================================
func gear_by_uid(uid: int) -> Dictionary:
	for g: Variant in gear:
		if typeof(g) == TYPE_DICTIONARY and int((g as Dictionary).get("uid", -1)) == uid:
			return g
	return {}


## 装备这件装备的人 (没有则返回 null)
func wearer_of(uid: int) -> Member:
	for m in all_members():
		for slot: String in m.equip:
			if int(m.equip[slot]) == uid:
				return m
	return null


## 新增一件装备实例, 返回它 (id 不存在时返回空字典)
func add_gear(id: String, plus := 0) -> Dictionary:
	if str(Items.def(id).get("type", "")) != "gear":
		push_error("[Game] 没有这件装备: %s" % id)
		return {}
	var inst := {"uid": next_uid, "id": id, "plus": clampi(plus, 0, Items.MAX_PLUS), "gems": []}
	next_uid += 1
	gear.append(inst)
	inv_changed.emit()
	return inst


## 销毁一件装备 (穿在身上的会先脱下来)
func remove_gear(uid: int) -> bool:
	var inst := gear_by_uid(uid)
	if inst.is_empty():
		return false
	var w := wearer_of(uid)
	if w != null:
		w.equip.erase(str(Items.def(str(inst["id"])).get("slot", "")))
		gear.erase(inst)
		clamp_vitals(w)
		party_changed.emit()
	else:
		gear.erase(inst)
	inv_changed.emit()
	return true


## 穿上装备: 别人正穿着的会先脱下来; 换装后气血法力不超过新上限
func equip(m: Member, uid: int) -> bool:
	var inst := gear_by_uid(uid)
	if m == null or inst.is_empty():
		return false
	var slot := str(Items.def(str(inst["id"])).get("slot", ""))
	if slot == "":
		return false
	var other := wearer_of(uid)
	if other != null:
		other.equip.erase(slot)
		clamp_vitals(other)
	m.equip[slot] = uid
	clamp_vitals(m)
	party_changed.emit()
	return true


func unequip(m: Member, slot: String) -> bool:
	if m == null or not m.equip.has(slot):
		return false
	m.equip.erase(slot)
	clamp_vitals(m)
	party_changed.emit()
	return true


## 身上装备 (含强化与宝石) 给某项属性带来的加成
func equip_bonus(m: Member, key: String) -> int:
	if m == null:
		return 0
	var total := 0
	for slot: String in m.equip:
		var inst := gear_by_uid(int(m.equip[slot]))
		if not inst.is_empty():
			total += int(Items.instance_stats(inst).get(key, 0))
	return total


func max_hp_of(m: Member) -> int:
	return m.max_hp + equip_bonus(m, "hp") if m != null else 1


## 实际出手的武力 (含装备)
func atk_of(m: Member) -> int:
	return m.atk + equip_bonus(m, "atk") if m != null else 0


func def_of(m: Member) -> int:
	return equip_bonus(m, "def") if m != null else 0


func max_mp_of(m: Member) -> int:
	return m.max_mp + equip_bonus(m, "mp") if m != null else 0


func spd_of(m: Member) -> int:
	return maxi(1, m.spd + equip_bonus(m, "spd")) if m != null else 1


## 暴击率 (百分比)
func crit_of(m: Member) -> int:
	return clampi(equip_bonus(m, "crit"), 0, 60) if m != null else 0


## 序章里石猛送剑: 标志位 + 一件青锋剑直接穿上
func grant_sword() -> void:
	has_sword = true
	if str(Items.def("sword_qingfeng").get("slot", "")) == "weapon" and not hero().equip.has("weapon"):
		var inst := add_gear("sword_qingfeng")
		if not inst.is_empty():
			equip(hero(), int(inst["uid"]))


## 强化一件装备到下一级。返回 {"ok": bool, "reason": 失败原因}
func enhance(uid: int) -> Dictionary:
	var inst := gear_by_uid(uid)
	if inst.is_empty():
		return {"ok": false, "reason": "没有这件装备"}
	var plus := int(inst.get("plus", 0))
	if plus >= Items.MAX_PLUS:
		return {"ok": false, "reason": "已经强化到顶了"}
	var cost := Items.enhance_cost(str(inst["id"]), plus)
	if coins < int(cost["coins"]):
		return {"ok": false, "reason": "铜钱不够（需要 %d）" % int(cost["coins"])}
	if item_count(Items.ENHANCE_STONE) < int(cost["stones"]):
		return {"ok": false, "reason": "强化石不够（需要 %d）" % int(cost["stones"])}
	coins -= int(cost["coins"])
	remove_item(Items.ENHANCE_STONE, int(cost["stones"]), true)
	inst["plus"] = plus + 1
	var w := wearer_of(uid)
	if w != null:
		clamp_vitals(w)
	coins_changed.emit(coins)
	inv_changed.emit()
	party_changed.emit()
	Audio.play_sfx("buy", -4.0)
	return {"ok": true, "reason": ""}


## 把一颗宝石镶进装备的第 index 个孔 (孔里有宝石会先取下来)。返回 {"ok", "reason"}
func socket_gem(uid: int, index: int, gem_id: String) -> Dictionary:
	var inst := gear_by_uid(uid)
	var gd := Items.def(gem_id)
	if inst.is_empty() or str(gd.get("type", "")) != "gem":
		return {"ok": false, "reason": "没有这件装备或这颗宝石"}
	if index < 0 or index >= Items.sockets_of(str(inst["id"])):
		return {"ok": false, "reason": "这个孔位镶不了"}
	if item_count(gem_id) <= 0:
		return {"ok": false, "reason": "背包里没有这颗宝石"}
	var gems: Array = inst["gems"]
	while gems.size() <= index:
		gems.append("")
	if str(gems[index]) != "":
		add_item(str(gems[index]), 1, true)
	remove_item(gem_id, 1, true)
	gems[index] = gem_id
	inst["gems"] = gems
	var w := wearer_of(uid)
	if w != null:
		clamp_vitals(w)
	inv_changed.emit()
	party_changed.emit()
	Audio.play_sfx("coin", -4.0)
	return {"ok": true, "reason": ""}


## 取下第 index 个孔里的宝石放回背包
func unsocket_gem(uid: int, index: int) -> Dictionary:
	var inst := gear_by_uid(uid)
	if inst.is_empty():
		return {"ok": false, "reason": "没有这件装备"}
	var gems: Array = inst.get("gems", [])
	if index < 0 or index >= gems.size() or str(gems[index]) == "":
		return {"ok": false, "reason": "这个孔里没有宝石"}
	add_item(str(gems[index]), 1, true)
	gems[index] = ""
	inst["gems"] = gems
	var w := wearer_of(uid)
	if w != null:
		clamp_vitals(w)
	inv_changed.emit()
	party_changed.emit()
	return {"ok": true, "reason": ""}


## 三颗同种宝石合成一颗高一阶的。返回 {"ok", "reason", "id": 新宝石}
func merge_gems(gem_id: String) -> Dictionary:
	var nxt := Items.gem_next(gem_id)
	if nxt == "":
		return {"ok": false, "reason": "这种宝石已经到顶了"}
	if item_count(gem_id) < Items.GEM_MERGE:
		return {"ok": false, "reason": "要 %d 颗才能合成" % Items.GEM_MERGE}
	remove_item(gem_id, Items.GEM_MERGE, true)
	add_item(nxt, 1)
	Audio.play_sfx("quest", -6.0)
	return {"ok": true, "reason": "", "id": nxt}


# =====================================================================
#  背包
# =====================================================================
## 旧 id 换成现在的 (talisman → jin_chuang)
static func real_id(id: String) -> String:
	return str(Items.ALIASES.get(id, id))


func item_count(id: String) -> int:
	return clampi(_int_or(inv.get(real_id(id)), 0), 0, COUNT_CAP)


## 往背包里加东西。id 不存在时返回 false。
func add_item(id: String, n := 1, silent := false) -> bool:
	id = real_id(id)
	if n <= 0 or Items.def(id).is_empty():
		push_error("[Game] 没有这样东西: %s" % id)
		return false
	inv[id] = mini(COUNT_CAP, item_count(id) + n)
	# 收集类任务要跟着物品数量刷新; 战斗掉落是静默入包的, 之前只在非静默时才刷新, 收集任务会永远卡住
	quest_event("collect", id, n)
	if not silent:
		inv_changed.emit()
		if id == "jin_chuang":
			items_changed.emit(items)
	return true


func remove_item(id: String, n := 1, silent := false) -> bool:
	id = real_id(id)
	if n <= 0 or item_count(id) < n:
		return false
	inv[id] = item_count(id) - n
	if not silent:
		inv_changed.emit()
		if id == "jin_chuang":
			items_changed.emit(items)
		quest_event("collect", id, -n)
	return true


## 卖掉背包里的丹药 / 材料 / 宝石, 换铜钱
func sell_item(id: String, n := 1) -> Dictionary:
	if n <= 0 or item_count(id) < n:
		return {"ok": false, "reason": "背包里没有这么多"}
	if str(Items.def(id).get("type", "")) == "gear":
		return {"ok": false, "reason": "装备要在行囊里单独出售"}
	remove_item(id, n, true)
	add_coins(Items.sell_price(id) * n)
	inv_changed.emit()
	if id == "jin_chuang":
		items_changed.emit(items)
	Audio.play_sfx("coin", -4.0)
	return {"ok": true, "reason": ""}


## 卖掉一件装备 (穿在身上的不行)
func sell_gear(uid: int) -> Dictionary:
	var inst := gear_by_uid(uid)
	if inst.is_empty():
		return {"ok": false, "reason": "没有这件装备"}
	if wearer_of(uid) != null:
		return {"ok": false, "reason": "先把它脱下来"}
	var value := int(round(Items.sell_price(str(inst["id"])) * (1.0 + 0.3 * int(inst.get("plus", 0)))))
	for g: Variant in (inst.get("gems", []) as Array):
		if str(g) != "":
			value += Items.sell_price(str(g))
	gear.erase(inst)
	add_coins(value)
	inv_changed.emit()
	Audio.play_sfx("coin", -4.0)
	return {"ok": true, "reason": "", "coins": value}


## 在地图里直接吃药 (不进战斗): 回复气血 / 法力
func use_item_on(m: Member, id: String) -> Dictionary:
	var u: Dictionary = Items.def(id).get("use", {})
	var kind := str(u.get("kind", ""))
	if m == null or (kind != "heal" and kind != "mp"):
		return {"ok": false, "reason": "这样东西现在用不了"}
	if item_count(id) <= 0:
		return {"ok": false, "reason": "背包里没有"}
	var pct := float(u.get("pct", 0.0))
	if kind == "heal":
		var cap := max_hp_of(m)
		if m.hp >= cap:
			return {"ok": false, "reason": "%s 的气血是满的" % m.name}
		m.hp = mini(cap, m.hp + int(round(cap * pct)))
	else:
		var cap_mp := max_mp_of(m)
		if m.mp >= cap_mp:
			return {"ok": false, "reason": "%s 的法力是满的" % m.name}
		m.mp = mini(cap_mp, m.mp + int(round(cap_mp * pct)))
	remove_item(id, 1)
	party_changed.emit()
	Audio.play_sfx("coin", -8.0)
	return {"ok": true, "reason": ""}


# =====================================================================
#  战斗结算
# =====================================================================
## 战斗胜利结算: 铜钱 + 全队经验 + 掉落。
## drops: [{"id": 物品, "chance": 概率, "min": 1, "max": 1}] (min/max 可缺省)
## 返回 {"exp", "coins", "ups": [升级提示], "drops": ["狼牙 ×2", ...]}
func grant_reward(exp_gain: int, coin_gain: int, drops: Array = []) -> Dictionary:
	var gained: Array[String] = []
	var before_jinchuang := item_count("jin_chuang")
	for d: Variant in drops:
		if typeof(d) != TYPE_DICTIONARY:
			continue
		var id := str((d as Dictionary).get("id", ""))
		if Items.def(id).is_empty() or randf() > float((d as Dictionary).get("chance", 0.0)):
			continue
		var lo := maxi(1, _int_or((d as Dictionary).get("min"), 1))
		var hi := maxi(lo, _int_or((d as Dictionary).get("max"), lo))
		var n := randi_range(lo, hi)
		if add_item(id, n, true):
			gained.append("%s ×%d" % [Items.name_of(id), n])
	if not gained.is_empty():
		inv_changed.emit()
		if item_count("jin_chuang") != before_jinchuang:
			items_changed.emit(items)
	add_coins(coin_gain)
	var ups := add_exp_all(exp_gain)
	return {"exp": exp_gain, "coins": coin_gain, "ups": ups, "drops": gained}


# =====================================================================
#  序章 (老的主线阶段机, 保持旧存档兼容)
# =====================================================================
## 村中恶徒据点被清掉一处; 满三处进入复命阶段
func note_bandit_cleared() -> void:
	bandits_killed = mini(bandits_killed + 1, BANDIT_TARGET)
	if bandits_killed >= BANDIT_TARGET and stage == Stage.CLEAR_BANDITS:
		stage = Stage.REPORT
		toast("恶徒已清除，回去向秦教头复命")
	quest_changed.emit()


## 主线完成后才开放荒野
func wild_unlocked() -> bool:
	return stage >= Stage.DONE


func set_stage(s: int) -> void:
	stage = clampi(s, Stage.MEET_ELDER, Stage.DONE)
	if stage == Stage.DONE:
		_auto_accept()
		_auto_turn_in()
	quest_changed.emit()
	checkpoint()


func add_coins(n: int) -> void:
	coins = clampi(coins + n, 0, COUNT_CAP)
	coins_changed.emit(coins)


func add_coin() -> void:
	add_coins(1)


func hit_dummy() -> void:
	if stage != Stage.HIT_DUMMY:
		return
	dummies_hit += 1
	if dummies_hit >= DUMMY_TARGET:
		stage = Stage.DUMMY_DONE
		toast("木人桩已打满，回去向秦教头复命")
	quest_changed.emit()


func run_after_dialog() -> void:
	if after_dialog.is_valid():
		var c := after_dialog
		after_dialog = Callable()
		c.call()


func toast(text: String) -> void:
	if is_instance_valid(hud):
		hud.show_toast(text)


# =====================================================================
#  任务
# =====================================================================
func quest_state(id: String) -> int:
	var q: Variant = quests.get(id, {})
	return _int_or((q as Dictionary).get("state"), Quests.Q_NONE) if typeof(q) == TYPE_DICTIONARY else Quests.Q_NONE


func quest_count(id: String) -> int:
	var q: Variant = quests.get(id, {})
	return clampi(_int_or((q as Dictionary).get("count"), 0), 0, COUNT_CAP) if typeof(q) == TYPE_DICTIONARY else 0


## 任务的前置都完成了吗 (主线只看顺序: 排在它前面的主线都完成了才算)
func quest_available(id: String) -> bool:
	var q := Quests.def(id)
	if q.is_empty() or quest_state(id) != Quests.Q_NONE:
		return false
	if int(q.get("min_level", 0)) > max_level():
		return false
	for req: String in (q.get("requires", []) as Array):
		if quest_state(str(req)) != Quests.Q_DONE:
			return false
	if bool(q.get("main", false)):
		for mid: String in Quests.MAIN_ORDER:
			if mid == id:
				break
			if quest_state(mid) != Quests.Q_DONE:
				return false
	return true


## 接受任务 (已经接过或还没解锁时返回 false)
func accept_quest(id: String) -> bool:
	if not quest_available(id):
		return false
	quests[id] = {"state": Quests.Q_ACTIVE, "count": 0}
	if not _refresh_quest(id):
		toast("接受任务：%s" % str(Quests.def(id).get("name", id)))
	_auto_turn_in()
	quests_changed.emit()
	quest_changed.emit()
	return true


## 任务目标达成了吗
func quest_satisfied(id: String) -> bool:
	var q := Quests.def(id)
	if q.is_empty():
		return false
	var need := maxi(1, int(q.get("count", 1)))
	match str(q.get("type", "")):
		"kill", "flag":
			return quest_count(id) >= need
		"collect":
			return item_count(str(q.get("target", ""))) >= need
		"talk", "reach":
			return quest_count(id) >= 1
		"level":
			return max_level() >= need
	return false


## 刷新任务状态; 这一下刚好达成时返回 true
func _refresh_quest(id: String) -> bool:
	if quest_state(id) == Quests.Q_ACTIVE and quest_satisfied(id):
		quests[id]["state"] = Quests.Q_READY
		var q := Quests.def(id)
		var who := str(q.get("turn_in", ""))
		if who != "":
			toast("任务完成：%s，去找%s" % [str(q.get("name", id)), Quests.npc_name(who)])
		return true
	return false


## 达成即完成的任务 (没有指定复命对象的) 直接发奖励; 奖励又触发新的任务时接着处理
func _auto_turn_in() -> void:
	for _i in 8:
		var id := ""
		for qid: String in quests:
			if quest_state(qid) != Quests.Q_READY:
				continue
			var q := Quests.def(qid)
			# 自动接取的任务达成即完成; 找人领的任务 (支线) 要回去找发任务的人复命, 对方有台词
			if str(q.get("turn_in", "")) == "" and (bool(q.get("auto", false)) or str(q.get("giver", "")) == ""):
				id = qid
				break
		if id == "":
			return
		turn_in_quest(id)


## 任务事件: kind 取 kill / collect / talk / reach / flag, key 是物种、物品、NPC、地图或标记名。
## 击杀任务里 target 写 "any" 的任何敌人都算。
func quest_event(kind: String, key: String, n := 1) -> void:
	var changed := false
	for id: String in Quests.DEFS:
		if quest_state(id) != Quests.Q_ACTIVE:
			continue
		var q: Dictionary = Quests.DEFS[id]
		if str(q.get("type", "")) != kind:
			continue
		var target := str(q.get("target", ""))
		if kind == "collect":
			if target == key:
				_refresh_quest(id)
				changed = true
			continue
		if n <= 0 or (target != key and not (kind == "kill" and target == "any")):
			continue
		quests[id]["count"] = clampi(quest_count(id) + n, 0, COUNT_CAP)
		_refresh_quest(id)
		changed = true
	if kind == "kill":
		changed = _bounty_event(key) or changed
	if kind == "flag" and not flags.has(key):
		flags[key] = true
		changed = true
	if changed:
		_auto_turn_in()
		quests_changed.emit()
		quest_changed.emit()


## 交付任务并发奖励。返回 {"ok", "reason", "name", "coins", "exp", "ups", "items", "gear", "join", "unlocked"}
func turn_in_quest(id: String) -> Dictionary:
	var q := Quests.def(id)
	if q.is_empty() or quest_state(id) != Quests.Q_READY:
		return {"ok": false, "reason": "任务还没完成"}
	if str(q.get("type", "")) == "collect":
		remove_item(str(q.get("target", "")), maxi(1, int(q.get("count", 1))), true)
		inv_changed.emit()
		if str(q.get("target", "")) == "jin_chuang":
			items_changed.emit(items)
	quests[id]["state"] = Quests.Q_DONE
	var r: Dictionary = q.get("rewards", {})
	var got_items := {}
	var got_gear: Array[String] = []
	var joined := ""
	var unlocked: Array[String] = []
	for item_id: String in (r.get("items", {}) as Dictionary):
		var n := int((r["items"] as Dictionary)[item_id])
		if add_item(item_id, n, true):
			got_items[item_id] = n
	for gid: String in (r.get("gear", []) as Array):
		if not add_gear(str(gid)).is_empty():
			got_gear.append(str(gid))
	var join_id := str(r.get("join", ""))
	if join_id != "" and add_member(join_id) != null:
		joined = join_id
	for mid: String in (r.get("unlock", []) as Array):
		flags["map_" + str(mid)] = true
		unlocked.append(str(mid))
	for fname: String in (r.get("flags", []) as Array):
		flags[str(fname)] = true
	var coins_gain := int(r.get("coins", 0))
	add_coins(coins_gain)
	var exp_gain := int(r.get("exp", 0))
	var ups := add_exp_all(exp_gain)
	if not got_items.is_empty():
		inv_changed.emit()
		items_changed.emit(items)
	if not got_gear.is_empty() or joined != "":
		party_changed.emit()
	_auto_accept()
	_auto_turn_in()
	quests_changed.emit()
	quest_changed.emit()
	Audio.play_sfx("quest", -3.0)
	checkpoint()
	return {"ok": true, "reason": "", "name": str(q.get("name", id)), "coins": coins_gain, "exp": exp_gain,
			"ups": ups, "items": got_items, "gear": got_gear, "join": joined, "unlocked": unlocked}


## 不需要找人领的任务 (auto = true) 一解锁就自动接下
func _auto_accept() -> void:
	for id: String in Quests.DEFS:
		if bool((Quests.DEFS[id] as Dictionary).get("auto", false)) and quest_available(id):
			quests[id] = {"state": Quests.Q_ACTIVE, "count": 0}
			_refresh_quest(id)
	_auto_turn_in()


## 当前主线任务 (第一条没完成的主线; 全部完成返回空字符串)
func current_main() -> String:
	for id: String in Quests.MAIN_ORDER:
		if quest_state(id) != Quests.Q_DONE:
			return id
	return ""


## HUD 追踪的任务: 玩家指定的 (还在进行) 或主线
func tracked_quest() -> String:
	if tracked != "" and quest_state(tracked) in [Quests.Q_ACTIVE, Quests.Q_READY]:
		return tracked
	return current_main()


## 任务的一句话目标 (带进度)
func quest_objective(id: String) -> String:
	var q := Quests.def(id)
	if q.is_empty():
		return ""
	var st := quest_state(id)
	if st == Quests.Q_NONE:
		var need_lv := int(q.get("min_level", 0))
		if need_lv > max_level():
			return "%s（需 %d 级）" % [str(q.get("objective", "")), need_lv]
		return str(q.get("offer_hint", "去找%s领取任务" % Quests.npc_name(str(q.get("giver", "")))))
	var need := maxi(1, int(q.get("count", 1)))
	var text := str(q.get("objective", ""))
	match str(q.get("type", "")):
		"kill":
			return "%s（%d / %d）" % [text, mini(quest_count(id), need), need]
		"collect":
			return "%s（%d / %d）" % [text, mini(item_count(str(q.get("target", ""))), need), need]
		"level":
			return "%s（%d / %d）" % [text, max_level(), need]
	if st == Quests.Q_READY:
		var who := str(q.get("turn_in", q.get("giver", "")))
		return "回去找%s复命" % Quests.npc_name(who) if who != "" else text
	return text


## HUD 左上角显示的任务文字
func quest_text() -> String:
	if stage < Stage.DONE:
		match stage:
			Stage.MEET_ELDER:
				return "与村长白老交谈"
			Stage.MEET_SMITH:
				return "去村子西边的铁匠铺，找铁匠石猛"
			Stage.MEET_TRAINER:
				return "过石桥，去东边练武场找秦教头"
			Stage.HIT_DUMMY:
				return "击打木人桩（%d / %d）" % [dummies_hit, DUMMY_TARGET]
			Stage.DUMMY_DONE:
				return "回去向秦教头复命"
			Stage.CLEAR_BANDITS:
				return "清剿村北竹林的恶徒（%d / %d）" % [bandits_killed, BANDIT_TARGET]
			Stage.REPORT:
				return "回去向秦教头复命"
	var id := tracked_quest()
	if id == "":
		return "江湖路远，四处走走"
	return "%s\n%s" % [str(Quests.def(id).get("name", id)), quest_objective(id)]


## 追踪任务在地图上的目标: {"kind": npc / mob / portal / "", "id": ...} (HUD 的方向箭头用)
func quest_target() -> Dictionary:
	var id := tracked_quest()
	var q := Quests.def(id)
	if q.is_empty() or quest_state(id) == Quests.Q_NONE:
		return {}
	if quest_state(id) == Quests.Q_READY:
		var who := str(q.get("turn_in", ""))
		if who == "" and str(q.get("type", "")) != "talk":
			who = str(q.get("giver", ""))      # 支线没写复命人: 回去找发任务的人
		return {"kind": "npc", "id": who} if who != "" else {}
	match str(q.get("type", "")):
		"talk":
			return {"kind": "npc", "id": str(q.get("target", ""))}
		"kill":
			return {"kind": "mob", "id": str(q.get("target", ""))}
		"reach":
			return {"kind": "portal", "id": str(q.get("target", ""))}
	return {}


# =====================================================================
#  地图索引: 某种敌人 / 某个 NPC 在哪张地图上 (任务箭头用)
# =====================================================================
var _zone_index: Dictionary = {}


func _index_zones() -> void:
	if not _zone_index.is_empty():
		return
	var mobs := {}
	var npcs := {}
	for id: String in Maps.ORDER:
		var path := "res://data/zones/%s.json" % id
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		for m: Variant in ((parsed as Dictionary).get("monsters", []) as Array):
			if typeof(m) != TYPE_DICTIONARY:
				continue
			var k: Dictionary = Bestiary.WILD_KINDS.get(str((m as Dictionary).get("kind", "")), {})
			for sp: String in [str(k.get("species", "")), str(k.get("leader", ""))]:
				if sp != "" and not mobs.has(sp):
					mobs[sp] = id
			for sp: String in (k.get("list", []) as Array):
				if not mobs.has(str(sp)):
					mobs[str(sp)] = id
		for n: Variant in ((parsed as Dictionary).get("npcs", []) as Array):
			if typeof(n) == TYPE_DICTIONARY and not npcs.has(str((n as Dictionary).get("id", ""))):
				npcs[str((n as Dictionary).get("id", ""))] = id
	# 两张老地图的据点与 NPC
	for kind: String in ["wolf", "boar", "snake", "bandit", "bear", "tiger"]:
		var k: Dictionary = Bestiary.WILD_KINDS[kind]
		for sp: String in [str(k.get("species", "")), str(k.get("leader", ""))]:
			if sp != "" and not mobs.has(sp):
				mobs[sp] = "wild"
	for npc_id: String in ["elder", "smith", "trainer", "child", "yan", "shen"]:
		npcs[npc_id] = "village"
	npcs["hunter"] = "wild"
	_zone_index = {"mob": mobs, "npc": npcs}


## 任务目标 (kind = mob / npc / portal, id) 所在的地图; 找不到返回空串
func zone_of_target(kind: String, id: String) -> String:
	_index_zones()
	if kind == "portal":
		return id if Maps.has(id) else ""
	return str((_zone_index.get(kind, {}) as Dictionary).get(id, ""))


func set_flag(name: String) -> void:
	if name != "" and not flags.has(name):
		flags[name] = true
		quests_changed.emit()


func has_flag(name: String) -> bool:
	return bool(flags.get(name, false))


# =====================================================================
#  悬赏 / 试炼塔 / 擂台
# =====================================================================
func bounty_def(id: String) -> Dictionary:
	for b: Dictionary in Quests.BOUNTIES:
		if str(b.get("id", "")) == id:
			return b
	return {}


func _bounty_event(species: String) -> bool:
	var changed := false
	for b: Dictionary in Quests.BOUNTIES:
		var id := str(b.get("id", ""))
		if str(b.get("species", "")) != species or bounty_done(id):
			continue
		bounties[id] = int(bounties.get(id, 0)) + 1
		changed = true
		if bounty_done(id):
			toast("悬赏完成：%s，回邯郸城悬赏榜领赏" % str(b.get("name", id)))
	return changed


func bounty_done(id: String) -> bool:
	var b := bounty_def(id)
	return not b.is_empty() and int(bounties.get(id, 0)) >= int(b.get("count", 1))


## 领悬赏奖励 (可重复做, 领完进度清零)。返回 {"ok", "reason", "lines": 奖励说明}
func claim_bounty(id: String) -> Dictionary:
	var b := bounty_def(id)
	if b.is_empty() or not bounty_done(id):
		return {"ok": false, "reason": "悬赏还没完成", "lines": []}
	bounties[id] = 0
	var lines := _grant_loot(b.get("rewards", {}))
	quests_changed.emit()
	checkpoint()
	return {"ok": true, "reason": "", "lines": lines}


## 发放一份奖励表 {coins, exp, items, gear}; 返回给人看的说明行
func _grant_loot(r: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var coins_gain := int(r.get("coins", 0))
	if coins_gain > 0:
		add_coins(coins_gain)
		lines.append("铜钱 +%d" % coins_gain)
	var exp_gain := int(r.get("exp", 0))
	if exp_gain > 0:
		lines.append("全队经验 +%d" % exp_gain)
		for u: String in add_exp_all(exp_gain):
			lines.append(u)
	for item_id: String in (r.get("items", {}) as Dictionary):
		var n := int((r["items"] as Dictionary)[item_id])
		if add_item(item_id, n, true):
			lines.append("%s ×%d" % [Items.name_of(item_id), n])
	for gid: String in (r.get("gear", []) as Array):
		if not add_gear(str(gid)).is_empty():
			lines.append("获得装备「%s」" % Items.name_of(str(gid)))
	if not (r.get("items", {}) as Dictionary).is_empty() or not (r.get("gear", []) as Array).is_empty():
		inv_changed.emit()
		items_changed.emit(items)
	return lines


## 试炼塔下一层的遭遇 (塔顶之后返回空字典)
func tower_encounter() -> Dictionary:
	if tower_floor >= Quests.TOWER.size():
		return {}
	return Bestiary.tower_fight(tower_floor)


## 打赢一层: 发首通奖励并记进度。返回奖励说明行
func tower_win() -> Array[String]:
	if tower_floor >= Quests.TOWER.size():
		return ["试炼塔已经登顶！"]
	var floor: Dictionary = Quests.TOWER[tower_floor]
	tower_floor += 1
	quest_event("flag", "tower_%d" % tower_floor)      # 支线"守塔人的考验"要的是第 3 层的标记
	var lines := _grant_loot(floor.get("rewards", {}))
	lines.push_front("试炼塔第 %d 层通关！" % tower_floor)
	quests_changed.emit()
	checkpoint()
	return lines


## 擂台某一档的遭遇 (tier 越界返回空字典)
func arena_encounter(tier: int) -> Dictionary:
	if tier < 0 or tier >= Quests.ARENA.size():
		return {}
	return Bestiary.arena_fight(tier)


func arena_tier_def(tier: int) -> Dictionary:
	return Quests.ARENA[tier] if tier >= 0 and tier < Quests.ARENA.size() else {}


## 擂台获胜: 首次给大奖, 之后每次只给铜钱。返回奖励说明行
func arena_win(tier: int) -> Array[String]:
	var t := arena_tier_def(tier)
	if t.is_empty():
		return []
	var id := str(t.get("id", str(tier)))
	var wins := int(arena_wins.get(id, 0))
	arena_wins[id] = wins + 1
	quest_event("flag", "arena_%d" % (tier + 1))       # 支线"擂台教头的邀约"要的是第 1 档的标记
	var lines := _grant_loot(t.get("rewards", {}) if wins == 0 else {"coins": int(round(float((t.get("rewards", {}) as Dictionary).get("coins", 0)) / 4.0))})
	lines.push_front("擂台第 %d 档获胜%s" % [tier + 1, "（首胜）" if wins == 0 else ""])
	quests_changed.emit()
	checkpoint()
	return lines


# =====================================================================
#  商店
# =====================================================================
func good(id: String) -> Dictionary:
	for g: Dictionary in GOODS:
		if str(g.get("id", "")) == id:
			return g
	return {}


## 货架上的永久强化 id
func upgrade_ids() -> Array[String]:
	var out: Array[String] = []
	for g: Dictionary in GOODS:
		if str(g.get("kind", "")) == "upgrade":
			out.append(str(g.get("id", "")))
	return out


func is_upgrade(id: String) -> bool:
	return str(good(id).get("kind", "")) == "upgrade"


## 一家店卖什么 (id 列表; 永久强化是 "atk"/"hp"/"spd" 这样的老 id)
func shop_goods(shop_id: String) -> Array[String]:
	var out: Array[String] = []
	var s: Variant = Items.SHOPS.get(shop_id, {})
	if typeof(s) != TYPE_DICTIONARY:
		return out
	for g: String in ((s as Dictionary).get("goods", []) as Array):
		out.append(str(g).trim_prefix("@"))
	return out


func shop_title(shop_id: String) -> String:
	return str((Items.SHOPS.get(shop_id, {}) as Dictionary).get("title", "杂货铺"))


## 当前价格: 永久强化每买一次涨 50% (取整到 5), 其余按物品表的售价
func price_of(id: String) -> int:
	if is_upgrade(id):
		var base := int(good(id).get("price", 0))
		return int(round(base * (1.0 + GOOD_GROWTH * int(upgrades.get(id, 0))) / 5.0)) * 5
	return int(Items.def(id).get("price", 9999))


## 买一样东西 (老货架的 id 或物品表里的 id)。返回 {"ok": bool, "reason": 失败原因}
func buy(id: String) -> Dictionary:
	var g := good(id)
	var item := Items.def(id)
	if g.is_empty() and item.is_empty():
		return {"ok": false, "reason": "没有这样东西"}
	var price := price_of(id)
	if coins < price:
		return {"ok": false, "reason": "铜钱不够"}
	if not g.is_empty():
		var kind := str(g.get("kind", ""))
		var eff: Variant = g.get("effect", [])
		if kind == "item":
			add_item("jin_chuang", 1)
		elif kind == "upgrade" and typeof(eff) == TYPE_ARRAY and (eff as Array).size() >= 2 \
				and UPGRADE_STATS.has(str(eff[0])) and _is_num(eff[1]):
			var stat := str(eff[0])
			var gain := int(eff[1])
			for m in all_members():
				m.set(stat, int(m.get(stat)) + gain)
				if stat == "max_hp":
					m.hp += gain
			upgrades[id] = int(upgrades.get(id, 0)) + 1
			party_changed.emit()
		else:
			push_error("[Game] 商品 %s 的类型或效果配错了, 没法卖" % id)
			return {"ok": false, "reason": "这样东西暂时买不了"}
	else:
		if not add_item(id, 1):
			return {"ok": false, "reason": "这样东西暂时买不了"}
	coins -= price
	coins_changed.emit(coins)
	Audio.play_sfx("buy", -4.0)
	checkpoint()
	return {"ok": true, "reason": ""}


# =====================================================================
#  地图
# =====================================================================
func map_unlocked(id: String) -> bool:
	if id == "village":
		return true
	if id == "wild":
		return wild_unlocked()
	return has_flag("map_" + id)


## 传送到某张地图的某个出生点 (spawn 留空 = 默认出生点)
func goto_map(id: String, spawn := "") -> void:
	if not Maps.has(id):
		push_error("[Game] 没有这张地图: " + id)
		toast("前面的路暂时走不通。")
		return
	if not map_unlocked(id):
		toast("这条路还没开通。")
		return
	pending_spawn = spawn
	goto_scene(Maps.scene_of(id))


# =====================================================================
#  存档
# =====================================================================
func has_save() -> bool:
	return FileAccess.file_exists(save_path)


## 删掉存档 (连同备份和残留的临时文件)
func delete_save() -> void:
	for suffix: String in ["", SAVE_BACKUP_SUFFIX, SAVE_TEMP_SUFFIX]:
		_remove_file(save_path + suffix)


## 写入存档 (只在地图里才会真的写, 标题界面不会)。
## 先写临时文件并回读校验, 再把旧存档留作备份, 最后换上新文件:
## 中途断电或写盘失败也不会丢掉上一份好存档。
func checkpoint() -> bool:
	if not in_game:
		return false
	return _write_save(_save_data())


func _save_data() -> Dictionary:
	if is_instance_valid(field) and field.scene_file_path != "":
		scene = field.scene_file_path      # 不在地图里 (标题界面) 时保留 scene 里记着的地图
		var mid := Maps.id_of_scene(scene)
		if mid != "":
			map_id = mid
	var list: Array = []
	for m in party:
		list.append(m.to_dict())
	var back: Array = []
	for m in reserve:
		back.append(m.to_dict())
	return {"version": SAVE_VERSION, "scene": scene, "map": map_id, "stage": stage, "dummies_hit": dummies_hit,
			"bandits_killed": bandits_killed, "coins": coins, "items": items, "has_sword": has_sword,
			"kills": kills, "upgrades": upgrades.duplicate(), "party": list, "reserve": back,
			"inv": inv.duplicate(), "gear": gear.duplicate(true), "next_uid": next_uid,
			"quests": quests.duplicate(true), "flags": flags.duplicate(), "bounties": bounties.duplicate(),
			"tower_floor": tower_floor, "arena_wins": arena_wins.duplicate(), "tracked": tracked,
			"playtime": playtime}


## keep_backup 为真时不把现有主存档挪成备份 (用备份修复主存档时用, 免得把好备份换成坏档)
func _write_save(data: Dictionary, keep_backup := false) -> bool:
	var text := JSON.stringify(data, "\t")
	var tmp := save_path + SAVE_TEMP_SUFFIX
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("[Game] 存档写不进去: %s (错误码 %d)" % [tmp, FileAccess.get_open_error()])
		return false
	f.store_string(text)
	f.close()
	var check := FileAccess.open(tmp, FileAccess.READ)
	if check == null or check.get_as_text() != text:
		push_error("[Game] 存档写入后校验失败, 保留原存档")
		_remove_file(tmp)
		return false
	check.close()
	var bak := save_path + SAVE_BACKUP_SUFFIX
	if not keep_backup and FileAccess.file_exists(save_path):
		_remove_file(bak)
		if not _rename_file(save_path, bak):
			push_warning("[Game] 旧存档没能留作备份")
	if not _rename_file(tmp, save_path):
		push_error("[Game] 存档替换失败")
		_remove_file(tmp)
		if FileAccess.file_exists(bak) and not FileAccess.file_exists(save_path):
			_rename_file(bak, save_path)      # 尽量把备份扶回去
		return false
	return true


func _remove_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return true
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK


func _rename_file(from: String, to: String) -> bool:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to)) == OK


## 读一个存档文件。返回 {"data": 字典} / {"newer": true} (版本比当前新) / {} (没有或读不了)
func _read_save(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("[Game] 存档打不开: " + path)
		return {}
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("[Game] 存档不是合法的 JSON: " + path)
		return {}
	var d: Dictionary = parsed
	var v := _int_or(d.get("version"), 0)
	if v == SAVE_VERSION:
		return {"data": d}
	if v < 1 or v > SAVE_VERSION:
		push_warning("[Game] 存档版本不对 (%d, 当前 %d): %s" % [v, SAVE_VERSION, path])
		return {"newer": v > SAVE_VERSION}
	var upgraded := _migrate(d, v)
	if upgraded.is_empty():
		push_warning("[Game] 旧版存档 (%d) 升级失败: %s" % [v, path])
	return {"data": upgraded}


## 把旧版存档升级到当前版本; 升级不了时返回空字典 (原文件保持不动)。
func _migrate(d: Dictionary, from_version: int) -> Dictionary:
	var out := d.duplicate(true)
	var v := from_version
	while v < SAVE_VERSION:
		match v:
			1:
				# v1 只有金创药存量; 新字段用默认值, 缺的部分由 _apply_save 补齐
				out["inv"] = {"jin_chuang": _int_or(out.get("items"), START_ITEMS)}
				out["map"] = Maps.id_of_scene(str(out.get("scene", SCENE_VILLAGE)))
			_:
				return {}
		v += 1
	out["version"] = SAVE_VERSION
	return out


## 读档; 成功返回 true。
## 主存档损坏时自动改读备份; 两份都坏了、版本太新或内容不合法时返回 false (原文件保持不动)。
func load_game() -> bool:
	var main := _read_save(save_path)
	if bool(main.get("newer", false)):
		return false                      # 比当前版本新的存档: 不读, 也不覆盖
	var d: Dictionary = main.get("data", {})
	var from_backup := false
	if d.is_empty():
		var backup := _read_save(save_path + SAVE_BACKUP_SUFFIX)
		if bool(backup.get("newer", false)):
			return false
		d = backup.get("data", {})
		from_backup = not d.is_empty()
	if d.is_empty():
		return false
	var was_in_game := in_game
	_apply_save(d)
	in_game = was_in_game            # 读档只换数据, 不改变"现在在不在地图里"
	if from_backup:
		_write_save(_save_data(), true)   # 把备份扶正, 免得下次再读到坏档
	return true


func _load_members(saved: Variant) -> void:
	if typeof(saved) != TYPE_ARRAY:
		return
	for e: Variant in (saved as Array):
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var ed: Dictionary = e
		var id := str(ed.get("id", ""))
		if not ROSTER.has(id):
			push_warning("[Game] 存档里有不认识的成员, 已跳过: " + id)
			continue
		var m := add_member(id, true)
		if m == null:
			continue
		m.level = clampi(_int_or(ed.get("level"), 1), 1, MAX_LEVEL)
		m.xp = clampi(_int_or(ed.get("xp"), 0), 0, maxi(0, m.exp_needed() - 1))
		m.max_hp = clampi(_int_or(ed.get("max_hp"), m.max_hp), 1, STAT_CAP)
		# 气血法力先只夹一个宽松的上限: 装备要等下面读进来才对得上号,
		# 按"裸装上限"夹的话, 穿加血装备满血存档的人读档会凭空掉血
		m.hp = clampi(_int_or(ed.get("hp"), m.max_hp), 1, STAT_CAP)
		m.atk = clampi(_int_or(ed.get("atk"), m.atk), 0, STAT_CAP)
		m.max_mp = clampi(_int_or(ed.get("max_mp"), m.max_mp), 0, STAT_CAP)
		m.mp = clampi(_int_or(ed.get("mp"), m.max_mp), 0, STAT_CAP)
		m.spd = clampi(_int_or(ed.get("spd"), m.spd), 1, STAT_CAP)
		m.points = clampi(_int_or(ed.get("points"), 0), 0, MAX_LEVEL * POINTS_PER_LEVEL)
		var eq: Variant = ed.get("equip", {})
		if typeof(eq) == TYPE_DICTIONARY:
			for slot: String in (eq as Dictionary):
				if Items.SLOTS.has(slot):
					m.equip[slot] = _int_or((eq as Dictionary)[slot], -1)


## 把存档里的值写进内存。坏值一律夹回合理范围, 不认识的成员直接跳过。
func _apply_save(d: Dictionary) -> void:
	reset()
	stage = clampi(_int_or(d.get("stage"), Stage.MEET_ELDER), Stage.MEET_ELDER, Stage.DONE)
	dummies_hit = clampi(_int_or(d.get("dummies_hit"), 0), 0, DUMMY_TARGET)
	bandits_killed = clampi(_int_or(d.get("bandits_killed"), 0), 0, BANDIT_TARGET)
	coins = clampi(_int_or(d.get("coins"), 0), 0, COUNT_CAP)
	kills = clampi(_int_or(d.get("kills"), 0), 0, COUNT_CAP)
	var up: Variant = d.get("upgrades", {})
	if typeof(up) == TYPE_DICTIONARY:
		for id in upgrade_ids():
			upgrades[id] = clampi(_int_or((up as Dictionary).get(id), 0), 0, COUNT_CAP)
	_load_members(d.get("party", []))
	_load_members(d.get("reserve", []))
	# 装备: 先读实例, 再把成员身上的 uid 对上号 (读不到的装备丢掉)
	var saved_gear: Variant = d.get("gear", [])
	if typeof(saved_gear) == TYPE_ARRAY:
		for g: Variant in (saved_gear as Array):
			if typeof(g) != TYPE_DICTIONARY:
				continue
			var gd: Dictionary = g
			var gid := str(gd.get("id", ""))
			if str(Items.def(gid).get("type", "")) != "gear":
				continue
			var gems: Array = []
			for gem: Variant in (gd.get("gems", []) as Array):
				gems.append(str(gem) if str(Items.def(str(gem)).get("type", "")) == "gem" else "")
			gear.append({"uid": next_uid, "id": gid, "plus": clampi(_int_or(gd.get("plus"), 0), 0, Items.MAX_PLUS), "gems": gems})
			next_uid += 1
	for m in all_members():
		for slot: String in m.equip.keys():
			if gear_by_uid(int(m.equip[slot])).is_empty():
				m.equip.erase(slot)
		clamp_vitals(m)        # 装备对上了, 现在按"算上装备的上限"夹气血法力
	var saved_inv: Variant = d.get("inv", {})
	inv = {}
	if typeof(saved_inv) == TYPE_DICTIONARY:
		for item_id: String in (saved_inv as Dictionary):
			if Items.has(item_id):
				inv[item_id] = clampi(_int_or((saved_inv as Dictionary)[item_id], 0), 0, COUNT_CAP)
	if not inv.has("jin_chuang"):
		inv["jin_chuang"] = clampi(_int_or(d.get("items"), START_ITEMS), 0, COUNT_CAP)
	has_sword = typeof(d.get("has_sword")) == TYPE_BOOL and bool(d["has_sword"])
	if has_sword:
		grant_sword()
	var saved_quests: Variant = d.get("quests", {})
	quests = {}
	if typeof(saved_quests) == TYPE_DICTIONARY:
		for qid: String in (saved_quests as Dictionary):
			var qs: Variant = (saved_quests as Dictionary)[qid]
			if Quests.has(qid) and typeof(qs) == TYPE_DICTIONARY:
				quests[qid] = {"state": clampi(_int_or((qs as Dictionary).get("state"), 0), 0, Quests.Q_DONE),
						"count": clampi(_int_or((qs as Dictionary).get("count"), 0), 0, COUNT_CAP)}
	var saved_flags: Variant = d.get("flags", {})
	flags = {}
	if typeof(saved_flags) == TYPE_DICTIONARY:
		for fname: String in (saved_flags as Dictionary):
			if bool((saved_flags as Dictionary)[fname]):
				flags[fname] = true
	var saved_bounties: Variant = d.get("bounties", {})
	bounties = {}
	if typeof(saved_bounties) == TYPE_DICTIONARY:
		for bid: String in (saved_bounties as Dictionary):
			if not bounty_def(bid).is_empty():
				bounties[bid] = clampi(_int_or((saved_bounties as Dictionary)[bid], 0), 0, COUNT_CAP)
	tower_floor = clampi(_int_or(d.get("tower_floor"), 0), 0, Quests.TOWER.size())
	var saved_arena: Variant = d.get("arena_wins", {})
	arena_wins = {}
	if typeof(saved_arena) == TYPE_DICTIONARY:
		for aid: String in (saved_arena as Dictionary):
			arena_wins[aid] = clampi(_int_or((saved_arena as Dictionary)[aid], 0), 0, COUNT_CAP)
	tracked = str(d.get("tracked", ""))
	if not Quests.has(tracked):
		tracked = ""
	playtime = clampf(float(d.get("playtime", 0.0)) if _is_num(d.get("playtime")) else 0.0, 0.0, 1.0e9)
	# 读档后回哪张地图: 记着的地图不存在或还没解锁就退回村庄
	var want := str(d.get("map", ""))
	if want == "" or not Maps.has(want):
		want = Maps.id_of_scene(str(d.get("scene", SCENE_VILLAGE)))
	if want == "" or not map_unlocked(want):
		want = "village"
	map_id = want
	scene = Maps.scene_of(want)
	if stage == Stage.CLEAR_BANDITS and bandits_killed >= BANDIT_TARGET:
		stage = Stage.REPORT        # 清剿阶段却已经清够了: 直接推到复命, 免得任务卡住
	party_changed.emit()
	inv_changed.emit()
	items_changed.emit(items)
	coins_changed.emit(coins)
	_auto_accept()
	_auto_turn_in()
	quests_changed.emit()
	quest_changed.emit()


# =====================================================================
#  设置 (音量 / 全屏), 存在 user://settings.cfg
# =====================================================================
func load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(SETTINGS_PATH) != OK:
		return
	var music: Variant = c.get_value("audio", "music", Audio.music_volume)
	if _is_num(music):
		Audio.set_music_volume(float(music))
	var sfx: Variant = c.get_value("audio", "sfx", Audio.sfx_volume)
	if _is_num(sfx):
		Audio.set_sfx_volume(float(sfx))
	# 跑自检脚本 (WUXIA_SHOTS) 时不动窗口模式, 免得截图与窗口尺寸对不上
	if OS.get_environment("WUXIA_SHOTS") == "":
		var full: Variant = c.get_value("video", "fullscreen", false)
		if typeof(full) == TYPE_BOOL:
			set_fullscreen(bool(full), false)


func save_settings() -> void:
	var c := ConfigFile.new()
	c.set_value("audio", "music", Audio.music_volume)
	c.set_value("audio", "sfx", Audio.sfx_volume)
	c.set_value("video", "fullscreen", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	if c.save(SETTINGS_PATH) != OK:
		push_warning("[Game] 设置没能保存: " + SETTINGS_PATH)


func set_fullscreen(on: bool, persist := true) -> void:
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want:
		DisplayServer.window_set_mode(want)
	if persist:
		save_settings()


func is_fullscreen() -> bool:
	return DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN


# =====================================================================
#  数据表自检
# =====================================================================
## 检查角色 / 美术 / 商店 / 场景 / 各数据表有没有配错; 返回问题清单 (空 = 没问题)。
## 自检脚本 tools/dev/check_scripts.gd 会调用它, 调试模式下启动时也会打印。
func validate_data() -> Array[String]:
	var bad: Array[String] = []
	if not ROSTER.has("hero"):
		bad.append("ROSTER 里必须有主角 hero")
	for id: String in ROSTER:
		var t: Dictionary = ROSTER[id]
		if typeof(t.get("name")) != TYPE_STRING or str(t["name"]) == "":
			bad.append("ROSTER[%s] 缺 name" % id)
		for k: String in ["hp", "atk", "mp", "spd"]:
			if not _is_num(t.get(k)) or float(t[k]) < 0.0:
				bad.append("ROSTER[%s] 的 %s 必须是非负数字" % [id, k])
		if _is_num(t.get("hp")) and float(t["hp"]) < 1.0:
			bad.append("ROSTER[%s] 的 hp 必须 >= 1" % id)
		if _is_num(t.get("spd")) and float(t["spd"]) < 1.0:
			bad.append("ROSTER[%s] 的 spd 必须 >= 1" % id)
		if not Skills.KINDS.has(str(t.get("kind", ""))):
			bad.append("ROSTER[%s] 的 kind 不认识: %s" % [id, str(t.get("kind", ""))])
		if not _is_num(t.get("mul")) or float(t["mul"]) <= 0.0:
			bad.append("ROSTER[%s] 的 mul 必须是正数" % id)
		if not Skills.LEARN.has(id):
			bad.append("ROSTER[%s] 没有学技能表 Skills.LEARN" % id)
		for k: String in ["portrait", "sprite", "face"]:
			var path := art(id, k)
			if not ResourceLoader.exists(path):
				bad.append("ROSTER[%s] 的 %s 贴图不存在: %s" % [id, k, path])
	var seen := {}
	for g: Dictionary in GOODS:
		var id := str(g.get("id", ""))
		if id == "":
			bad.append("GOODS 里有商品没有 id")
			continue
		if seen.has(id):
			bad.append("GOODS 里的 id 重复: " + id)
		seen[id] = true
		for k: String in ["name", "desc"]:
			if typeof(g.get(k)) != TYPE_STRING:
				bad.append("GOODS[%s] 缺字段或类型不对: %s" % [id, k])
		if not _is_num(g.get("price")) or float(g["price"]) < 0.0:
			bad.append("GOODS[%s] 的 price 必须是非负数字" % id)
		var kind := str(g.get("kind", ""))
		if kind == "item":
			if id != ITEM_ID:
				bad.append("GOODS[%s]: 消耗品只能是 %s (老货架只认这一种)" % [id, ITEM_ID])
		elif kind == "upgrade":
			var eff: Variant = g.get("effect")
			if typeof(eff) != TYPE_ARRAY or (eff as Array).size() != 2 \
					or not UPGRADE_STATS.has(str(eff[0])) or not _is_num(eff[1]) or float(eff[1]) <= 0.0:
				bad.append("GOODS[%s] 的 effect 应为 [属性, 正数增量], 属性取 %s 之一" % [id, str(UPGRADE_STATS)])
		else:
			bad.append("GOODS[%s] 的 kind 只能是 item 或 upgrade" % id)
	bad.append_array(Items.validate())
	bad.append_array(Skills.validate())
	bad.append_array(Quests.validate())
	bad.append_array(Maps.validate())
	bad.append_array(Bestiary.validate())
	return bad


# =====================================================================
#  场景切换
# =====================================================================
## 淡出 -> 切换场景 -> 淡入。路径不存在、正在切换时直接忽略 (不会把游戏卡在黑屏上)。
func goto_scene(path: String) -> void:
	if _switching:
		return
	if not is_valid_scene(path):
		push_error("[Game] 场景不存在或不是场景文件: " + path)
		toast("前面的路暂时走不通。")
		return
	_switching = true
	lock_input("scene")
	after_dialog = Callable()         # 上一张地图里没说完的话, 别带到下一张地图去执行
	checkpoint()
	var layer := CanvasLayer.new()
	layer.layer = 100
	var rect := ColorRect.new()
	rect.color = Color(0, 0, 0, 0)
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	get_tree().root.add_child(layer)
	# 淡出淡入不受暂停影响: 否则淡出途中打开暂停菜单, 场景就永远切不过去了
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(rect, "color:a", 1.0, 0.45)
	await tw.finished
	get_tree().paused = false
	var err := get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	if err != OK:
		push_error("[Game] 场景切换失败 (%d): %s" % [err, path])
		layer.queue_free()
		_switching = false
		unlock_input("scene")
		return
	tw = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(rect, "color:a", 0.0, 0.5)
	await tw.finished
	layer.queue_free()
	_switching = false
	# 只放掉"场景切换"这一把锁: 淡入期间若已经弹出对话框 / 商店, 输入继续锁着
	unlock_input("scene")
	# 已经站在新张地图里了: 把"读档后回哪张地图"更新过来 (标题界面不会写)
	checkpoint()


static func is_valid_scene(path: String) -> bool:
	if path == "" or not ResourceLoader.exists(path):
		return false
	return ResourceLoader.load(path) is PackedScene
