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
const START_ITEMS := 3          ## 开局自带的金创药
const SCENE_MENU := "res://scenes/start_menu.tscn"
const SCENE_VILLAGE := "res://scenes/village.tscn"
const SCENE_WILD := "res://scenes/wild.tscn"
const SAVE_PATH := "user://save.json"
const SETTINGS_PATH := "user://settings.cfg"
const SAVE_VERSION := 1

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

## 商店货架: 铁匠铺和猎户都卖这几样。id 为 talisman 的是消耗品, 其余是永久强化 (每买一次涨价)
const GOODS := [
	{"id": "talisman", "name": "金创药", "desc": "战斗中服用，回复四成气血", "price": 15},
	{"id": "atk", "name": "磨刀石", "desc": "全队武力 +2（永久）", "price": 50},
	{"id": "hp", "name": "护心镜", "desc": "全队生命 +15（永久）", "price": 50},
	{"id": "spd", "name": "轻身草鞋", "desc": "全队速度 +1（永久）", "price": 40},
]
const GOOD_GROWTH := 0.5        ## 永久强化每买一次, 价格 +50%
const GOOD_EFFECT := {"atk": ["atk", 2], "hp": ["max_hp", 15], "spd": ["spd", 1]}


## 角色美术路径: kind 取 portrait / sprite / face
static func art(id: String, kind := "sprite") -> String:
	var sub: String = {"portrait": "portraits", "sprite": "sprites", "face": "faces"}[kind]
	return "%s/%s/%s.png" % [CHAR_DIR, sub, id]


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
var upgrades := {"atk": 0, "hp": 0, "spd": 0}   ## 永久强化买了多少次
var party: Array[Member] = []
var input_locked := false        ## 对话、过场期间锁定移动
var in_game := false             ## 在村庄 / 荒野里时才允许存档
var hud: Node = null             ## 当前场景的 HUD
var field: Node = null           ## 当前的地图 (FieldMap), HUD 用它找任务目标的位置
var after_dialog: Callable = Callable()
var debug_enabled := false       ## WUXIA_DEBUG=1 时开启调试快捷键 (F9 直达荒野)
var scene := SCENE_VILLAGE       ## 读档后回到哪张地图 (存档里记着)
var save_path := SAVE_PATH       ## 自检脚本 (WUXIA_SHOTS) 会换成单独的文件, 不碰玩家的存档


func _ready() -> void:
	# 关窗口时先停掉声音再退出, 避免退出瞬间音频资源仍被占用
	get_tree().auto_accept_quit = false
	UI.use_brush_cursor()
	debug_enabled = OS.get_environment("WUXIA_DEBUG") == "1"
	if OS.get_environment("WUXIA_SHOTS") != "":
		save_path = "user://save_selftest.json"
	load_settings()
	reset()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()


## 退出游戏 (先停声音, 留两帧给音频线程收尾)
func quit_game() -> void:
	Audio.stop_all()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit()


func reset() -> void:
	stage = Stage.MEET_ELDER
	dummies_hit = 0
	bandits_killed = 0
	coins = 0
	items = START_ITEMS
	has_sword = false
	kills = 0
	upgrades = {"atk": 0, "hp": 0, "spd": 0}
	input_locked = false
	in_game = false
	after_dialog = Callable()
	party.clear()
	add_member("hero", false)


## 主角 (队伍第 1 人)
func hero() -> Member:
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


## 按模板新建一名成员; silent 为假时会播提示并存档
func add_member(id: String, silent := true) -> Member:
	if has_member(id) or not ROSTER.has(id):
		return member(id)
	var t: Dictionary = ROSTER[id]
	var m := Member.new()
	m.id = id
	m.name = t["name"]
	m.max_hp = t["hp"]
	m.hp = m.max_hp
	m.atk = t["atk"]
	m.max_mp = t["mp"]
	m.mp = m.max_mp
	m.spd = t["spd"]
	m.skill_name = t["skill"]
	m.skill_kind = t["kind"]
	m.skill_mul = t["mul"]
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
	bandits_killed += 1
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
	stage = s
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
	if is_instance_valid(hud) and hud.has_method("show_toast"):
		hud.show_toast(text)


# =====================================================================
#  商店
# =====================================================================
func good(id: String) -> Dictionary:
	for g: Dictionary in GOODS:
		if g["id"] == id:
			return g
	return {}


## 当前价格: 永久强化每买一次涨 50% (取整到 5)
func price_of(id: String) -> int:
	var g := good(id)
	if g.is_empty():
		return 9999
	var base := int(g["price"])
	if not GOOD_EFFECT.has(id):
		return base
	var n := int(upgrades.get(id, 0))
	return int(round(base * (1.0 + GOOD_GROWTH * n) / 5.0)) * 5


## 买一样东西。返回 {"ok": bool, "reason": 失败原因}
func buy(id: String) -> Dictionary:
	var g := good(id)
	if g.is_empty():
		return {"ok": false, "reason": "没有这样东西"}
	var price := price_of(id)
	if coins < price:
		return {"ok": false, "reason": "铜钱不够"}
	coins -= price
	if id == "talisman":
		items += 1
		items_changed.emit(items)
	else:
		var eff: Array = GOOD_EFFECT[id]
		for m in party:
			m.set(eff[0], int(m.get(eff[0])) + int(eff[1]))
			if eff[0] == "max_hp":
				m.hp += int(eff[1])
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


func delete_save() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))


## 写入存档 (只在村庄 / 荒野里才会真的写, 标题界面不会)
func checkpoint() -> bool:
	if not in_game:
		return false
	var cs := get_tree().current_scene
	var where := SCENE_VILLAGE
	if cs != null and cs.scene_file_path == SCENE_WILD:
		where = SCENE_WILD
	scene = where
	var data := {"version": SAVE_VERSION, "scene": where, "stage": stage, "dummies_hit": dummies_hit,
			"bandits_killed": bandits_killed, "coins": coins, "items": items, "has_sword": has_sword,
			"kills": kills, "upgrades": upgrades, "party": []}
	for m in party:
		data["party"].append(m.to_dict())
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true


## 读档; 成功返回 true。存档损坏或版本不对时返回 false (并保留原文件不动)
func load_game() -> bool:
	if not has_save():
		return false
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = parsed
	if int(d.get("version", 0)) != SAVE_VERSION:
		return false
	reset()
	scene = SCENE_WILD if str(d.get("scene", "")) == SCENE_WILD else SCENE_VILLAGE
	stage = int(d.get("stage", Stage.MEET_ELDER))
	dummies_hit = int(d.get("dummies_hit", 0))
	bandits_killed = int(d.get("bandits_killed", 0))
	coins = int(d.get("coins", 0))
	items = int(d.get("items", START_ITEMS))
	has_sword = bool(d.get("has_sword", false))
	kills = int(d.get("kills", 0))
	var up: Variant = d.get("upgrades", {})
	if typeof(up) == TYPE_DICTIONARY:
		for k: String in ["atk", "hp", "spd"]:
			upgrades[k] = int(up.get(k, 0))
	var saved: Variant = d.get("party", [])
	if typeof(saved) == TYPE_ARRAY:
		for e: Variant in saved:
			if typeof(e) != TYPE_DICTIONARY:
				continue
			var m := add_member(str(e.get("id", "")), true)
			if m == null:
				continue
			m.level = clampi(int(e.get("level", 1)), 1, MAX_LEVEL)
			m.xp = int(e.get("xp", 0))
			m.max_hp = int(e.get("max_hp", m.max_hp))
			m.hp = clampi(int(e.get("hp", m.max_hp)), 1, m.max_hp)
			m.atk = int(e.get("atk", m.atk))
			m.max_mp = int(e.get("max_mp", m.max_mp))
			m.mp = clampi(int(e.get("mp", m.max_mp)), 0, m.max_mp)
			m.spd = int(e.get("spd", m.spd))
			m.points = int(e.get("points", 0))
	return true


# =====================================================================
#  设置 (音量 / 全屏), 存在 user://settings.cfg
# =====================================================================
func load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(SETTINGS_PATH) != OK:
		return
	Audio.set_music_volume(float(c.get_value("audio", "music", Audio.music_volume)))
	Audio.set_sfx_volume(float(c.get_value("audio", "sfx", Audio.sfx_volume)))
	# 跑自检脚本 (WUXIA_SHOTS) 时不动窗口模式, 免得截图与窗口尺寸对不上
	if OS.get_environment("WUXIA_SHOTS") == "":
		set_fullscreen(bool(c.get_value("video", "fullscreen", false)), false)


func save_settings() -> void:
	var c := ConfigFile.new()
	c.set_value("audio", "music", Audio.music_volume)
	c.set_value("audio", "sfx", Audio.sfx_volume)
	c.set_value("video", "fullscreen", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	c.save(SETTINGS_PATH)


func set_fullscreen(on: bool, persist := true) -> void:
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want:
		DisplayServer.window_set_mode(want)
	if persist:
		save_settings()


func is_fullscreen() -> bool:
	return DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN


# =====================================================================
#  场景切换
# =====================================================================
## 淡出 -> 切换场景 -> 淡入
func goto_scene(path: String) -> void:
	input_locked = true
	checkpoint()
	var layer := CanvasLayer.new()
	layer.layer = 100
	var rect := ColorRect.new()
	rect.color = Color(0, 0, 0, 0)
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	get_tree().root.add_child(layer)
	var tw := create_tween()
	tw.tween_property(rect, "color:a", 1.0, 0.45)
	await tw.finished
	get_tree().paused = false
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	tw = create_tween()
	tw.tween_property(rect, "color:a", 0.0, 0.5)
	await tw.finished
	layer.queue_free()
	# 场景切换期间锁输入, 淡入结束后必须解锁, 否则新场景里 WASD / 点击全部失效
	input_locked = false
