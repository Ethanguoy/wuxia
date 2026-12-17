extends FieldMap
## 苍狼岭：野外刷怪地图。野兽四处游荡, 玩家靠近会追上来 (跑得比玩家慢, 能甩掉);
## 打赢得经验与铜钱, 击倒的野兽过一阵子在原地重生, 可以反复刷。打不过就回营地篝火歇息。
## 地图数据: data/wild_map.txt (由 tools/gen_wild.py 生成), 据点: data/wild_spawns.txt,
## 敌人数值、编队与地图表现 (立绘 / 警觉范围 / 游荡半径 / 重生秒数 / 速度): scripts/data/bestiary.gd。

const MAP_SIZE := Vector2i(56, 40)
const MONSTER_SCENE := preload("res://scenes/props/monster.tscn")
const SPAWN_FILE := "res://data/wild_spawns.txt"
## 区域名与范围 (格坐标): 走进去时顶部提示一下
const ZONES := [
	["营地", Rect2i(23, 30, 11, 8)],
	["草甸", Rect2i(2, 25, 52, 13)],
	["密林", Rect2i(2, 11, 22, 14)],
	["溪谷", Rect2i(35, 11, 19, 14)],
	["山贼营地", Rect2i(2, 2, 20, 9)],
	["熊穴", Rect2i(22, 2, 18, 9)],
	["虎啸崖", Rect2i(40, 2, 14, 9)],
]

var _zone := "营地"
var _spawns: Array = []          ## [种类, 等级, 格x, 格y]


func _init() -> void:
	map_size = MAP_SIZE
	music = "wild"


func map_file() -> String:
	return "res://data/wild_map.txt"


func area_title() -> String:
	return "苍狼岭"


func hint_text() -> String:
	return "靠近野兽自动开战  ·  打不过就回营地篝火歇息  ·  野兽过一阵会在原地重生"


func defeat_text() -> String:
	return "全队力竭，被抬回了营地。\n气血已恢复，野兽还在老地方等你。"


func _on_ready() -> void:
	_read_spawns()
	for s in _spawns:
		_spawn_monster(s[0], int(s[1]), s[2], s[3])


func _process(delta: float) -> void:
	super._process(delta)
	if Game.input_locked or get_tree().paused:
		return
	var c := nav.world_to_cell(player.global_position)
	for z in ZONES:
		if (z[1] as Rect2i).has_point(c):
			if _zone != z[0]:
				_zone = z[0]
				hud.show_toast("— %s —" % _zone)
			break


func _make_encounter(m: Mob) -> Dictionary:
	# 杂兵数量 = 队伍人数, 所以这里要在开战那一刻才组装
	var mon := m as Monster
	if mon == null:
		push_error("[Wild] 这不是荒野里的敌人: " + str(m))
		return {}
	return Bestiary.wild_pack(mon.kind, mon.level, Game.party.size())


func _on_battle_won(_mob: Mob, _info: Dictionary) -> void:
	Game.kills += 1
	Game.quest_changed.emit()
	Game.checkpoint()


func quest_target() -> Variant:
	return null


func _read_spawns() -> void:
	_spawns.clear()
	var f := FileAccess.open(SPAWN_FILE, FileAccess.READ)
	if f == null:
		push_warning("读不到荒野据点表: " + SPAWN_FILE)
		return
	var line_no := 0
	for raw in f.get_as_text().split("\n"):
		line_no += 1
		var line := raw.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		var p := line.split(" ", false)
		var ok := p.size() >= 4 and Bestiary.WILD_KINDS.has(p[0]) and p[1].is_valid_int() \
				and p[2].is_valid_int() and p[3].is_valid_int()
		if not ok:
			push_warning("%s 第 %d 行格式不对 (应为: 种类 等级 格x 格y), 已跳过: %s" % [SPAWN_FILE, line_no, line])
			continue
		_spawns.append([p[0], int(p[1]), int(p[2]), int(p[3])])


func _spawn_monster(kind: String, level: int, cx: int, cy: int) -> void:
	var k: Dictionary = Bestiary.WILD_KINDS[kind]
	var cell := Vector2i(cx, cy)
	if not nav.is_in_bounds(cell) or nav.is_solid(cell):
		push_warning("%s: 据点 %s Lv.%d (%d, %d) 不在空地上, 已挪到最近的空地" % [SPAWN_FILE, kind, level, cx, cy])
	var m: Monster = MONSTER_SCENE.instantiate()
	m.kind = kind
	m.level = level
	m.art_id = str(k["art"])
	m.roam = true
	m.roam_radius = float(k["roam"])
	m.aggro_range = float(k["aggro"])
	m.move_speed = float(k["speed"])
	m.chase_speed = float(k["chase"])
	m.respawn_delay = float(k["respawn"])
	m.tag = "%s Lv.%d" % [str(k["label"]), level]
	m.encounter = Bestiary.wild_pack(kind, level, Game.party.size())
	m.position = nav.cell_to_world(nav.nearest_free(cell))
	m.nav = nav
	world.add_child(m)
