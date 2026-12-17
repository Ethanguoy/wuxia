extends Node
## 全局单例：主线进度、队伍与角色属性、存档读档、商店、设置、场景切换（带淡入淡出）

signal quest_changed
signal coins_changed(count: int)
signal party_changed
signal items_changed(count: int)

enum Stage { MEET_ELDER, MEET_SMITH, MEET_TRAINER, HIT_DUMMY, DUMMY_DONE, CLEAR_BANDITS, REPORT, DONE }

const DUMMY_TARGET := 5
const BANDIT_TARGET := 3        ## 要击退的恶徒据点数
const POINTS_PER_LEVEL := 2     ## 每升一级得到的可分配点
const GAIN_HP := 20             ## 1 点加在"生命"上: 最大生命 +20
const GAIN_ATK := 3             ## 1 点加在"武力"上: 武力 +3
const GAIN_MP := 10             ## 1 点加在"法力"上: 最大法力 +10
const GAIN_SPD := 2             ## 1 点加在"速度"上: 速度 +2
const REST_PCT := 0.25          ## 每场战斗胜利后回复的最大生命比例
const SWORD_ATK := 4            ## 佩上青锋剑后主角多出来的武力
const MAX_LEVEL := 10           ## 等级上限
const MAX_PARTY := 6            ## 队伍人数上限 (战斗面板每边最多站 6 个)
const STAT_CAP := 9999          ## 读档时单项属性的上限, 坏档里的天文数字会被夹回来
const COUNT_CAP := 999999       ## 铜钱 / 击倒数之类的计数上限
const START_ITEMS := 3          ## 开局自带的金创药
const SCENE_MENU := "res://scenes/start_menu.tscn"
const SCENE_VILLAGE := "res://scenes/village.tscn"
const SCENE_WILD := "res://scenes/wild.tscn"
const SAVE_PATH := "user://save.json"
const SETTINGS_PATH := "user://settings.cfg"
const SAVE_VERSION := 1
const SAVE_BACKUP_SUFFIX := ".bak"   ## 上一份存档: 主存档写坏时从这里读回来
const SAVE_TEMP_SUFFIX := ".tmp"     ## 写入中的临时文件

const CHAR_DIR := "res://assets/art/characters"

## 场上所有角色的美术 (由 tools/import_assets.py / tools/import_monsters.py 生成):
## portrait 战斗立绘 / sprite 地图小人 / face 头像
const CHARACTERS := {
	"hero": {"portrait": "hero", "sprite": "hero", "face": "hero"},
	"yan": {"portrait": "yan", "sprite": "yan", "face": "yan"},
	"shen": {"portrait": "shen", "sprite": "shen", "face": "shen"},
	"elder": {"portrait": "elder", "sprite": "elder", "face": "elder"},
	"smith": {"portrait": "smith", "sprite": "smith", "face": "smith"},
	"trainer": {"portrait": "trainer", "sprite": "trainer", "face": "trainer"},
	"child": {"portrait": "child", "sprite": "child", "face": "child"},
	"hunter": {"portrait": "hunter", "sprite": "hunter", "face": "hunter"},
	"bandit_boss": {"portrait": "bandit_boss", "sprite": "bandit_boss", "face": "bandit_boss"},
	"bandit_a": {"portrait": "bandit_a", "sprite": "bandit_a", "face": "bandit_a"},
	"bandit_b": {"portrait": "bandit_b", "sprite": "bandit_b", "face": "bandit_b"},
	"bandit_c": {"portrait": "bandit_c", "sprite": "bandit_c", "face": "bandit_c"},
	"bandit_d": {"portrait": "bandit_d", "sprite": "bandit_d", "face": "bandit_d"},
	"bandit_e": {"portrait": "bandit_e", "sprite": "bandit_e", "face": "bandit_e"},
	# 荒野野兽 (没有头像)
	"wolf": {"portrait": "wolf", "sprite": "wolf"},
	"boar": {"portrait": "boar", "sprite": "boar"},
	"snake": {"portrait": "snake", "sprite": "snake"},
	"bear": {"portrait": "bear", "sprite": "bear"},
	"tiger": {"portrait": "tiger", "sprite": "tiger"},
}

## 可入队的角色模板 (战斗面板按这些数值建角色)
const ROSTER := {
	"hero": {"name": "少侠",
			"hp": 100, "atk": 16, "mp": 60, "spd": 12,
			"skill": "破风一剑", "kind": "damage", "mul": 1.9},
	"yan": {"name": "燕小七",
			"hp": 80, "atk": 16, "mp": 40, "spd": 18,
			"skill": "疾风刺", "kind": "damage", "mul": 2.0},
	"shen": {"name": "沈青衣",
			"hp": 70, "atk": 12, "mp": 80, "spd": 14,
			"skill": "回春诀", "kind": "heal", "mul": 2.6},
}

## 商店货架: 铁匠铺和猎户都卖这几样。
##   kind = "item"    消耗品, 买一次库存 +1, 不涨价 (战斗里只认金创药这一种)
##   kind = "upgrade" 永久强化, 全队生效, 每买一次涨价; effect = [角色属性名, 增量]
const GOODS := [
	{"id": "talisman", "kind": "item", "name": "金创药", "desc": "战斗中服用，回复四成气血", "price": 15},
	{"id": "atk", "kind": "upgrade", "effect": ["atk", 2], "name": "磨刀石", "desc": "全队武力 +2（永久）", "price": 50},
	{"id": "hp", "kind": "upgrade", "effect": ["max_hp", 15], "name": "护心镜", "desc": "全队生命 +15（永久）", "price": 50},
	{"id": "spd", "kind": "upgrade", "effect": ["spd", 1], "name": "轻身草鞋", "desc": "全队速度 +1（永久）", "price": 40},
]
const GOOD_GROWTH := 0.5        ## 永久强化每买一次, 价格 +50%
const ITEM_ID := "talisman"     ## 战斗里能用的消耗品 (金创药) 在货架上的 id
## 永久强化允许改的角色属性 (Member 的字段名)
const UPGRADE_STATS := ["max_hp", "atk", "spd", "max_mp"]

const ART_DIRS := {"portrait": "portraits", "sprite": "sprites", "face": "faces"}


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


## 队伍成员：生命 / 武力 / 法力 / 速度 四项属性 + 等级与可分配点
## 实际出手的武力要问 atk_of() (佩剑会额外加武力), 面板和战斗都走这个函数。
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
	var skill_kind := "damage"  ## damage 伤害 / heal 治疗
	var skill_mul := 1.9

	func exp_needed() -> int:
		return 30 * level

	func to_dict() -> Dictionary:
		return {"id": id, "level": level, "xp": xp, "max_hp": max_hp, "hp": hp, "atk": atk,
				"max_mp": max_mp, "mp": mp, "spd": spd, "points": points}


var stage: int = Stage.MEET_ELDER
var dummies_hit := 0
var bandits_killed := 0        ## 已击退的恶徒据点数
var coins := 0
var items := START_ITEMS       ## 金创药存量 (全队共用)
var has_sword := false
var kills := 0                 ## 荒野里击退的野兽 / 山贼数
var upgrades := {}             ## 永久强化买了多少次 (货架上每样强化一件)
var party: Array[Member] = []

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

var in_game := false             ## 在村庄 / 荒野里时才允许存档
var hud: Hud = null              ## 当前场景的 HUD
var field: FieldMap = null       ## 当前的地图, HUD 用它找任务目标的位置
var after_dialog: Callable = Callable()
var debug_enabled := false       ## WUXIA_DEBUG=1 时开启调试快捷键 (F9 直达荒野)
var scene := SCENE_VILLAGE       ## 读档后回到哪张地图 (存档里记着)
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
		for msg in Bestiary.validate():
			push_warning("[Bestiary] " + msg)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()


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
	items = START_ITEMS
	has_sword = false
	kills = 0
	upgrades = _empty_upgrades()
	clear_input_locks()
	in_game = false
	after_dialog = Callable()
	party.clear()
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
#  队伍
# =====================================================================
## 主角 (队伍第 1 人)
func hero() -> Member:
	if party.is_empty():
		add_member("hero")
	return party[0]


func member(id: String) -> Member:
	for m in party:
		if m.id == id:
			return m
	return null


func has_member(id: String) -> bool:
	return member(id) != null


## 实际出手的武力: 主角佩上青锋剑后 +SWORD_ATK
func atk_of(m: Member) -> int:
	if m == null:
		return 0
	return m.atk + (SWORD_ATK if m.id == "hero" and has_sword else 0)


## 按模板新建一名成员; silent 为假时会播提示并存档。
## 角色表里没有这个人、或队伍已满时返回 null (并报错), 不会崩。
func add_member(id: String, silent := true) -> Member:
	if has_member(id):
		return member(id)
	if not ROSTER.has(id):
		push_error("[Game] 角色表里没有这个人: %s" % id)
		return null
	if party.size() >= MAX_PARTY:
		push_warning("[Game] 队伍已满 (%d 人), %s 没能入队" % [MAX_PARTY, id])
		return null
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
	party.append(m)
	if not silent:
		party_changed.emit()
		checkpoint()
	return m


## 全队气血、法力回满
func full_restore() -> void:
	for m in party:
		m.hp = m.max_hp
		m.mp = m.max_mp
	party_changed.emit()


## 一场战斗胜利后调息: 回复一部分气血, 法力回满
func rest_after_battle() -> void:
	for m in party:
		m.hp = mini(m.max_hp, m.hp + int(round(m.max_hp * REST_PCT)))
		m.mp = m.max_mp
	party_changed.emit()


## 全队各得一份经验, 返回升级提示 (没有升级则为空)
func add_exp_all(amount: int) -> Array[String]:
	var ups: Array[String] = []
	for m in party:
		m.xp += amount
		while m.level < MAX_LEVEL and m.xp >= m.exp_needed():
			m.xp -= m.exp_needed()
			m.level += 1
			m.points += POINTS_PER_LEVEL
			m.hp = m.max_hp
			m.mp = m.max_mp
			ups.append("%s 升至 %d 级，获得 %d 点可分配点" % [m.name, m.level, POINTS_PER_LEVEL])
		if m.level >= MAX_LEVEL:
			m.xp = 0
	party_changed.emit()
	if not ups.is_empty():
		Audio.play_sfx("quest", -6.0)
	return ups


## 队伍里还没分配的属性点总数
func unspent_points() -> int:
	var n := 0
	for m in party:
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


## 战斗胜利结算: 铜钱 + 全队经验。返回 {"exp":..., "coins":..., "ups":[升级提示...]}
func grant_reward(exp_gain: int, coin_gain: int) -> Dictionary:
	add_coins(coin_gain)
	var ups := add_exp_all(exp_gain)
	return {"exp": exp_gain, "coins": coin_gain, "ups": ups}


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


func quest_text() -> String:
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
		Stage.DONE:
			if kills > 0:
				return "苍狼岭历练 · 已击退 %d 伙野兽" % kills
			return "从村北山道前往苍狼岭历练"
	return ""


func set_stage(s: int) -> void:
	stage = clampi(s, Stage.MEET_ELDER, Stage.DONE)
	quest_changed.emit()
	checkpoint()


func add_coins(n: int) -> void:
	coins += n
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


## 当前价格: 永久强化每买一次涨 50% (取整到 5)
func price_of(id: String) -> int:
	var g := good(id)
	if g.is_empty():
		return 9999
	var base := int(g.get("price", 0))
	if not is_upgrade(id):
		return base
	var n := int(upgrades.get(id, 0))
	return int(round(base * (1.0 + GOOD_GROWTH * n) / 5.0)) * 5


## 买一样东西。返回 {"ok": bool, "reason": 失败原因}
func buy(id: String) -> Dictionary:
	var g := good(id)
	if g.is_empty():
		return {"ok": false, "reason": "没有这样东西"}
	var kind := str(g.get("kind", ""))
	var eff: Variant = g.get("effect", [])
	var ok_item := kind == "item"
	var ok_upgrade := kind == "upgrade" and typeof(eff) == TYPE_ARRAY and (eff as Array).size() >= 2 \
			and UPGRADE_STATS.has(str(eff[0])) and _is_num(eff[1])
	if not ok_item and not ok_upgrade:
		push_error("[Game] 商品 %s 的类型或效果配错了, 没法卖" % id)
		return {"ok": false, "reason": "这样东西暂时买不了"}
	var price := price_of(id)
	if coins < price:
		return {"ok": false, "reason": "铜钱不够"}
	coins -= price
	if ok_item:
		items += 1
		items_changed.emit(items)
	else:
		var stat := str(eff[0])
		var gain := int(eff[1])
		for m in party:
			m.set(stat, int(m.get(stat)) + gain)
			if stat == "max_hp":
				m.hp += gain
		upgrades[id] = int(upgrades.get(id, 0)) + 1
		party_changed.emit()
	coins_changed.emit(coins)
	Audio.play_sfx("buy", -4.0)
	checkpoint()
	return {"ok": true, "reason": ""}


# =====================================================================
#  存档
# =====================================================================
func has_save() -> bool:
	return FileAccess.file_exists(save_path)


## 删掉存档 (连同备份和残留的临时文件)
func delete_save() -> void:
	for suffix: String in ["", SAVE_BACKUP_SUFFIX, SAVE_TEMP_SUFFIX]:
		_remove_file(save_path + suffix)


## 写入存档 (只在村庄 / 荒野里才会真的写, 标题界面不会)。
## 先写临时文件并回读校验, 再把旧存档留作备份, 最后换上新文件:
## 中途断电或写盘失败也不会丢掉上一份好存档。
func checkpoint() -> bool:
	if not in_game:
		return false
	return _write_save(_save_data())


## 当前所在的地图 (读档后回到这里)
func _current_map_scene() -> String:
	var n: Node = field if is_instance_valid(field) else get_tree().current_scene
	if n != null and n.scene_file_path == SCENE_WILD:
		return SCENE_WILD
	return SCENE_VILLAGE


func _save_data() -> Dictionary:
	if is_instance_valid(field):
		scene = _current_map_scene()      # 不在地图里 (标题界面) 时保留 scene 里记着的地图
	var list: Array = []
	for m in party:
		list.append(m.to_dict())
	return {"version": SAVE_VERSION, "scene": scene, "stage": stage, "dummies_hit": dummies_hit,
			"bandits_killed": bandits_killed, "coins": coins, "items": items, "has_sword": has_sword,
			"kills": kills, "upgrades": upgrades.duplicate(), "party": list}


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
## 以后存档格式变了, 在 match 里按版本一步一升级 (例如给新字段补默认值)。
func _migrate(d: Dictionary, from_version: int) -> Dictionary:
	var out := d.duplicate(true)
	var v := from_version
	while v < SAVE_VERSION:
		match v:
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


## 把存档里的值写进内存。坏值一律夹回合理范围, 不认识的成员直接跳过。
func _apply_save(d: Dictionary) -> void:
	reset()
	stage = clampi(_int_or(d.get("stage"), Stage.MEET_ELDER), Stage.MEET_ELDER, Stage.DONE)
	# 主线没完成就去不了荒野: 存档里即使记着荒野, 也退回村庄
	scene = SCENE_WILD if str(d.get("scene", "")) == SCENE_WILD and stage >= Stage.DONE else SCENE_VILLAGE
	dummies_hit = clampi(_int_or(d.get("dummies_hit"), 0), 0, DUMMY_TARGET)
	bandits_killed = clampi(_int_or(d.get("bandits_killed"), 0), 0, BANDIT_TARGET)
	coins = clampi(_int_or(d.get("coins"), 0), 0, COUNT_CAP)
	items = clampi(_int_or(d.get("items"), START_ITEMS), 0, COUNT_CAP)
	has_sword = typeof(d.get("has_sword")) == TYPE_BOOL and bool(d["has_sword"])
	kills = clampi(_int_or(d.get("kills"), 0), 0, COUNT_CAP)
	var up: Variant = d.get("upgrades", {})
	if typeof(up) == TYPE_DICTIONARY:
		for id in upgrade_ids():
			upgrades[id] = clampi(_int_or((up as Dictionary).get(id), 0), 0, COUNT_CAP)
	var saved: Variant = d.get("party", [])
	if typeof(saved) == TYPE_ARRAY:
		for e: Variant in saved:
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
			m.hp = clampi(_int_or(ed.get("hp"), m.max_hp), 1, m.max_hp)
			m.atk = clampi(_int_or(ed.get("atk"), m.atk), 0, STAT_CAP)
			m.max_mp = clampi(_int_or(ed.get("max_mp"), m.max_mp), 0, STAT_CAP)
			m.mp = clampi(_int_or(ed.get("mp"), m.max_mp), 0, m.max_mp)
			m.spd = clampi(_int_or(ed.get("spd"), m.spd), 1, STAT_CAP)
			m.points = clampi(_int_or(ed.get("points"), 0), 0, MAX_LEVEL * POINTS_PER_LEVEL)
	if stage == Stage.CLEAR_BANDITS and bandits_killed >= BANDIT_TARGET:
		stage = Stage.REPORT        # 清剿阶段却已经清够了: 直接推到复命, 免得任务卡住
	party_changed.emit()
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
## 检查角色 / 美术 / 商店 / 场景有没有配错; 返回问题清单 (空 = 没问题)。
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
		if not ["damage", "heal"].has(str(t.get("kind", ""))):
			bad.append("ROSTER[%s] 的 kind 只能是 damage 或 heal" % id)
		if not _is_num(t.get("mul")) or float(t["mul"]) <= 0.0:
			bad.append("ROSTER[%s] 的 mul 必须是正数" % id)
		for k: String in ["portrait", "sprite", "face"]:
			var path := art(id, k)
			if not ResourceLoader.exists(path):
				bad.append("ROSTER[%s] 的 %s 贴图不存在: %s" % [id, k, path])
	for id: String in CHARACTERS:
		var kinds: Variant = CHARACTERS[id]
		if typeof(kinds) != TYPE_DICTIONARY:
			bad.append("CHARACTERS[%s] 必须是字典" % id)
			continue
		for k: String in kinds:
			var path := art(id, k)
			if not ResourceLoader.exists(path):
				bad.append("CHARACTERS[%s] 的 %s 贴图不存在: %s" % [id, k, path])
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
				bad.append("GOODS[%s]: 消耗品只能是 %s (战斗里只认这一种)" % [id, ITEM_ID])
		elif kind == "upgrade":
			var eff: Variant = g.get("effect")
			if typeof(eff) != TYPE_ARRAY or (eff as Array).size() != 2 \
					or not UPGRADE_STATS.has(str(eff[0])) or not _is_num(eff[1]) or float(eff[1]) <= 0.0:
				bad.append("GOODS[%s] 的 effect 应为 [属性, 正数增量], 属性取 %s 之一" % [id, str(UPGRADE_STATS)])
		else:
			bad.append("GOODS[%s] 的 kind 只能是 item 或 upgrade" % id)
	for p: String in [SCENE_MENU, SCENE_VILLAGE, SCENE_WILD]:
		if not (ResourceLoader.load(p) is PackedScene):
			bad.append("场景不存在或加载失败: " + p)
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
	# 已经站在新地图里了: 把"读档后回哪张地图"更新过来 (标题界面不会写)
	checkpoint()


static func is_valid_scene(path: String) -> bool:
	if path == "" or not ResourceLoader.exists(path):
		return false
	return ResourceLoader.load(path) is PackedScene
