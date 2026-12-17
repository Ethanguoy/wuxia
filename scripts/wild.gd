extends FieldMap
## 苍狼岭：野外刷怪地图。野兽四处游荡, 玩家靠近会追上来 (跑得比玩家慢, 能甩掉);
## 打赢得经验与铜钱, 击倒的野兽过一阵子在原地重生, 可以反复刷。打不过就回营地篝火歇息。
## 地图数据: data/wild_map.txt (由 tools/gen_wild.py 生成), 据点: data/wild_spawns.txt,
## 敌人数值与编队: scripts/data/bestiary.gd。

const MAP_SIZE := Vector2i(56, 40)
const MONSTER_SCENE := preload("res://scenes/props/monster.tscn")
const SPAWN_FILE := "res://data/wild_spawns.txt"
## 各类据点的地图表现: 立绘 / 追击距离 / 游荡半径 / 重生秒数 / 游荡速度 / 追击速度
const KINDS := {
	"wolf": {"art": "wolf", "aggro": 150.0, "roam": 120.0, "respawn": 22.0, "speed": 34.0, "chase": 70.0},
	"boar": {"art": "boar", "aggro": 130.0, "roam": 90.0, "respawn": 25.0, "speed": 26.0, "chase": 60.0},
	"snake": {"art": "snake", "aggro": 110.0, "roam": 70.0, "respawn": 25.0, "speed": 22.0, "chase": 64.0},
	"bandit": {"art": "bandit_boss", "aggro": 140.0, "roam": 60.0, "respawn": 40.0, "speed": 28.0, "chase": 66.0},
	"bear": {"art": "bear", "aggro": 150.0, "roam": 70.0, "respawn": 60.0, "speed": 22.0, "chase": 56.0},
	"tiger": {"art": "tiger", "aggro": 190.0, "roam": 80.0, "respawn": 90.0, "speed": 30.0, "chase": 78.0},
}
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
	return Bestiary.wild_pack(str(m.get_meta("kind", "wolf")), int(m.get_meta("level", 1)), Game.party.size())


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
	for line in f.get_as_text().split("\n"):
		line = line.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		var p := line.split(" ", false)
		if p.size() < 4 or not KINDS.has(p[0]):
			continue
		_spawns.append([p[0], int(p[1]), int(p[2]), int(p[3])])


func _spawn_monster(kind: String, level: int, cx: int, cy: int) -> void:
	var k: Dictionary = KINDS[kind]
	var m: Monster = MONSTER_SCENE.instantiate()
	m.art_id = k["art"]
	m.roam = true
	m.roam_radius = k["roam"]
	m.aggro_range = k["aggro"]
	m.move_speed = k["speed"]
	m.chase_speed = k["chase"]
	m.respawn_delay = k["respawn"]
	m.tag = "%s Lv.%d" % [Bestiary.WILD_KINDS[kind][2], level]
	m.set_meta("kind", kind)
	m.set_meta("level", level)
	m.encounter = Bestiary.wild_pack(kind, level, Game.party.size())
	m.position = nav.cell_to_world(nav.nearest_free(Vector2i(cx, cy)))
	m.nav = nav
	world.add_child(m)
