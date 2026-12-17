class_name Maps
extends RefCounted
## 地图登记表: 地图 id -> 场景、标题、音乐、尺寸等。
## 新地图只要在这里登记, 再由 tools/gen_zones.py 生成 data/<id>_map.txt 与 data/zones/<id>.json,
## 用 Godot 跑一遍 tools/build_world.gd 生成瓦片场景与 scenes/<id>.tscn, 就能在游戏里传送过去。
##
## 字段:
##   scene  场景路径           title  地名 (HUD 顶部 / 世界地图)
##   music  背景音乐名 (Audio.MUSIC 的键)
##   size   地图尺寸 (格, 每格 32 像素)
##   solid  地图文件里代表"不可走"的字符 (在 FieldMap.SOLID_CHARS 之外追加的)
##   safe   安全区: 没有敌人, 世界地图上标绿
##   level  适合的等级范围 (世界地图上显示)
##   desc   世界地图上的一句话简介
##   bg     野外战斗的默认背景 (据点种类没有单独配 bg 时用)

const ORDER := ["village", "wild", "town", "fort", "swamp", "snow", "mech"]

const ZONES := {
	"village": {
		"scene": "res://scenes/village.tscn", "title": "青石村", "music": "village", "size": Vector2i(48, 36),
		"solid": "", "safe": true, "level": "1-3", "desc": "少年下山后的第一站。村北山道通往苍狼岭。",
	},
	"wild": {
		"scene": "res://scenes/wild.tscn", "title": "苍狼岭", "music": "wild", "size": Vector2i(56, 40),
		"solid": "", "safe": false, "level": "2-7", "desc": "野兽出没的山岭，越往北越凶。东口官道通往邯郸城。",
		"bg": "res://assets/art/backgrounds/wild_battle_bg.png",
	},
	"town": {
		"scene": "res://scenes/town.tscn", "title": "邯郸城", "music": "town", "size": Vector2i(60, 44),
		"solid": "WH", "safe": true, "level": "安全区", "desc": "赵国都城。商铺、悬赏榜、擂台与试炼塔都在这里。",
	},
	"fort": {
		"scene": "res://scenes/fort.tscn", "title": "黑风寨", "music": "fort", "size": Vector2i(56, 40),
		"solid": "VH", "safe": false, "level": "7-11", "desc": "盘踞东郊山口的山贼老巢。",
		"bg": "res://assets/art/backgrounds/fort_battle_bg.png",
	},
	"swamp": {
		"scene": "res://scenes/swamp.tscn", "title": "云梦泽", "music": "swamp", "size": Vector2i(56, 40),
		"solid": "aH", "safe": false, "level": "11-15", "desc": "毒物横行的千里泽国，阴阳家在此出没。",
		"bg": "res://assets/art/backgrounds/swamp_battle_bg.png",
	},
	"snow": {
		"scene": "res://scenes/snow.tscn", "title": "太虚雪峰", "music": "snow", "size": Vector2i(56, 40),
		"solid": "qH", "safe": false, "level": "15-19", "desc": "终年积雪的险峰，剑宗弃徒与剑魔盘踞于此。",
		"bg": "res://assets/art/backgrounds/snow_battle_bg.png",
	},
	"mech": {
		"scene": "res://scenes/mech.tscn", "title": "机关城", "music": "mech", "size": Vector2i(56, 40),
		"solid": "WvH", "safe": false, "level": "19-23", "desc": "墨家历代巨子营建的机关之城，如今落入叛徒手中。",
		"bg": "res://assets/art/backgrounds/mech_battle_bg.png",
	},
}


static func has(id: String) -> bool:
	return ZONES.has(id)


## 取地图定义; 不存在时返回空字典
static func def(id: String) -> Dictionary:
	return ZONES[id] if ZONES.has(id) else {}


static func scene_of(id: String) -> String:
	return str(def(id).get("scene", ""))


## 场景路径 -> 地图 id; 不是登记在册的场景时返回空串
static func id_of_scene(scene: String) -> String:
	for id: String in ZONES:
		if str(ZONES[id]["scene"]) == scene:
			return id
	return ""


static func title_of(id: String) -> String:
	return str(def(id).get("title", id))


static func size_of(id: String) -> Vector2i:
	return def(id).get("size", Vector2i(48, 36)) as Vector2i


static func is_safe(id: String) -> bool:
	return bool(def(id).get("safe", false))


static func solid_chars(id: String) -> String:
	return FieldMap.SOLID_CHARS + str(def(id).get("solid", ""))


## 数据表自检: 返回问题清单 (空 = 没问题)
static func validate() -> Array[String]:
	var bad: Array[String] = []
	for id: String in ZONES:
		var z: Dictionary = ZONES[id]
		for k: String in ["scene", "title", "music", "level", "desc"]:
			if typeof(z.get(k)) != TYPE_STRING or str(z[k]) == "":
				bad.append("地图 %s 缺字段或类型不对: %s" % [id, k])
		if str(z.get("scene", "")) != "" and not ResourceLoader.exists(str(z["scene"])):
			bad.append("地图 %s 的场景不存在: %s" % [id, str(z["scene"])])
		var size: Variant = z.get("size")
		if not (size is Vector2i) or (size as Vector2i).x < 8 or (size as Vector2i).y < 8:
			bad.append("地图 %s 的 size 不对" % id)
		var map_path := "res://data/%s_map.txt" % id
		if not FileAccess.file_exists(map_path):
			bad.append("地图 %s 缺少地图文件: %s" % [id, map_path])
		if id != "village" and id != "wild" and not FileAccess.file_exists("res://data/zones/%s.json" % id):
			bad.append("地图 %s 缺少布置文件: res://data/zones/%s.json" % [id, id])
	for id: String in ORDER:
		if not ZONES.has(id):
			bad.append("ORDER 里的地图不存在: " + id)
	return bad
