class_name Zone
extends FieldMap
## 通用地图: 邯郸城 / 黑风寨 / 云梦泽 / 太虚雪峰 / 机关城。
## 场景里只有: Map (瓦片, 由 tools/build_world.gd 生成)、World/Player、Effects、HUD;
## 地图上的东西 (道具、NPC、传送口、野兽、灯光) 都在运行时按 data/zones/<id>.json 摆出来。
##
## 布置文件 (由 tools/gen_zones.py 生成):
##   points    出生点 {名字: [格x, 格y]}; 传送过来时按 Portal.to_spawn 找, 找不到用 "start"
##   props     [{kind, x, y}]  道具 (res://scenes/props/<kind>.tscn), 位置是像素
##   signs     [{x, y, texture, lines}]  告示牌之类的可读物件
##   npcs      [{id, name, x, y, face, lines}]
##   portals   [{to, spawn, x, y, title, prompt, locked}]
##   monsters  [{kind, level, cx, cy}]  据点种类见 Bestiary.WILD_KINDS
##   areas     [[名字, 格x, 格y, 宽, 高]]  走进去时提示区域名
##   glows     [[x, y, 缩放, [r, g, b, a]]]  灯光
##   hint / defeat  进入地图的提示 / 力竭面板上的一句话

@export var zone_id := ""

const NPC_SCENE := preload("res://scenes/props/npc.tscn")
const MONSTER_SCENE := preload("res://scenes/props/monster.tscn")
const PORTAL_SCENE := preload("res://scenes/props/portal.tscn")
const GLOW_SCENE := preload("res://scenes/props/glow.tscn")
const TALK_SCENE := preload("res://scenes/props/talk_prop.tscn")
const PROP_DIR := "res://scenes/props/"

var _data: Dictionary = {}
var _areas: Array = []
var _area_name := ""


func _ready() -> void:
	_load_data()
	if _data.is_empty():
		push_error("[Zone] 读不到地图布置, 场景无法运行: " + zone_id)
		return
	map_size = Maps.size_of(zone_id)
	music = str(Maps.def(zone_id).get("music", "village"))
	solid_chars = Maps.solid_chars(zone_id)
	# 道具与 NPC 会挡住寻路, 必须在 FieldMap 建导航网格之前摆好
	var w := get_node_or_null("World") as Node2D
	if w != null:
		for p: Variant in _data.get("props", []):
			_add_prop(w, p)
		for s: Variant in _data.get("signs", []):
			_add_sign(w, s)
		for n: Variant in _data.get("npcs", []):
			_add_npc(w, n)
		_place_player(w)
	super._ready()


func _load_data() -> void:
	var path := "res://data/zones/%s.json" % zone_id
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) == TYPE_DICTIONARY:
		_data = parsed
		_areas = _data.get("areas", [])


func map_file() -> String:
	return "res://data/%s_map.txt" % zone_id


func area_title() -> String:
	return Maps.title_of(zone_id)


func hint_text() -> String:
	return str(_data.get("hint", ""))


func defeat_text() -> String:
	return str(_data.get("defeat", "全队力竭，被抬回了营地。\n气血已恢复，敌人还在老地方等你。"))


func _on_ready() -> void:
	var w := world
	for p: Variant in _data.get("portals", []):
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = p
		var portal: Portal = PORTAL_SCENE.instantiate()
		portal.to_map = str(d.get("to", ""))
		portal.to_spawn = str(d.get("spawn", ""))
		portal.title = str(d.get("title", "路口"))
		portal.prompt_open = str(d.get("prompt", "前往"))
		portal.prompt_locked = "查看"
		var locked := str(d.get("locked", ""))
		if locked != "":
			portal.locked_lines = PackedStringArray([locked])
		portal.position = Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))
		w.add_child(portal)
	for m: Variant in _data.get("monsters", []):
		if typeof(m) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = m
		_spawn_monster(str(d.get("kind", "")), int(d.get("level", 1)), int(d.get("cx", 0)), int(d.get("cy", 0)))
	var overhead := Node2D.new()
	overhead.name = "Overhead"
	overhead.z_index = 20
	add_child(overhead)
	for g: Variant in _data.get("glows", []):
		if typeof(g) != TYPE_ARRAY or (g as Array).size() < 4:
			continue
		var a: Array = g
		var glow: Node2D = GLOW_SCENE.instantiate()
		glow.position = Vector2(float(a[0]), float(a[1]))
		var sc := float(a[2])
		glow.scale = Vector2(sc, sc)
		var c: Array = a[3] if typeof(a[3]) == TYPE_ARRAY else [1.0, 0.72, 0.42, 0.55]
		glow.modulate = Color(float(c[0]), float(c[1]), float(c[2]), float(c[3]))
		overhead.add_child(glow)
	Game.pending_spawn = ""


func _process(delta: float) -> void:
	super._process(delta)
	if Game.input_locked or get_tree().paused or _areas.is_empty():
		return
	var c := nav.world_to_cell(player.global_position)
	for z: Variant in _areas:
		if typeof(z) != TYPE_ARRAY or (z as Array).size() < 5:
			continue
		var a: Array = z
		if Rect2i(int(a[1]), int(a[2]), int(a[3]), int(a[4])).has_point(c):
			if _area_name != str(a[0]):
				_area_name = str(a[0])
				hud.show_toast("— %s —" % _area_name)
			break


func _make_encounter(m: Mob) -> Dictionary:
	# 杂兵数量 = 队伍人数, 所以这里要在开战那一刻才组装
	var mon := m as Monster
	if mon == null:
		push_error("[Zone] 这不是地图上的野兽: " + str(m))
		return {}
	return Bestiary.wild_pack(mon.kind, mon.level, Game.party.size())


func _on_battle_won(_mob: Mob, _info: Dictionary) -> void:
	Game.kills += 1
	Game.checkpoint()


# ---------------------------------------------------------------------
#  摆放
# ---------------------------------------------------------------------
func _place_player(w: Node2D) -> void:
	var player := w.get_node_or_null("Player") as Node2D
	if player == null:
		return
	var points: Dictionary = _data.get("points", {})
	var want := Game.pending_spawn if points.has(Game.pending_spawn) else "start"
	var cell: Array = points.get(want, points.get("start", []))
	if typeof(cell) != TYPE_ARRAY or (cell as Array).size() < 2:
		return
	player.position = Vector2((float(cell[0]) + 0.5) * Pathfinder.CELL, (float(cell[1]) + 0.5) * Pathfinder.CELL)


func _add_prop(w: Node2D, p: Variant) -> void:
	if typeof(p) != TYPE_DICTIONARY:
		return
	var d: Dictionary = p
	var kind := str(d.get("kind", ""))
	var path := PROP_DIR + kind + ".tscn"
	if kind == "" or not ResourceLoader.exists(path):
		push_warning("[Zone] %s: 没有这个道具: %s" % [zone_id, kind])
		return
	var node := (load(path) as PackedScene).instantiate() as Node2D
	node.position = Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))
	w.add_child(node)


func _add_sign(w: Node2D, s: Variant) -> void:
	if typeof(s) != TYPE_DICTIONARY:
		return
	var d: Dictionary = s
	var sign_node: TalkProp = TALK_SCENE.instantiate()
	sign_node.texture_path = str(d.get("texture", "res://assets/art/props/signpost.png"))
	sign_node.lines = PackedStringArray(d.get("lines", []))
	sign_node.prompt = str(d.get("prompt", "查看"))
	sign_node.service = str(d.get("service", ""))
	sign_node.position = Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))
	w.add_child(sign_node)


func _add_npc(w: Node2D, n: Variant) -> void:
	if typeof(n) != TYPE_DICTIONARY:
		return
	var d: Dictionary = n
	var id := str(d.get("id", ""))
	# 已经入队的伙伴不再出现在地图上 (他会跟在队伍里)
	if id == "" or (Game.has_member(id) and id != "hero"):
		return
	var npc: NPC = NPC_SCENE.instantiate()
	npc.npc_id = id
	npc.display_name = str(d.get("name", id))
	npc.face_dir = int(d.get("face", 0))
	npc.chatter = PackedStringArray(d.get("lines", []))
	npc.position = Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))
	w.add_child(npc)


func _spawn_monster(kind: String, level: int, cx: int, cy: int) -> void:
	if not Bestiary.WILD_KINDS.has(kind):
		push_warning("[Zone] %s: 没有这种据点: %s" % [zone_id, kind])
		return
	var k: Dictionary = Bestiary.WILD_KINDS[kind]
	var cell := Vector2i(cx, cy)
	if not nav.is_in_bounds(cell) or nav.is_solid(cell):
		push_warning("[Zone] %s: 据点 %s Lv.%d (%d, %d) 不在空地上, 已挪到最近的空地" % [zone_id, kind, level, cx, cy])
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
	var label := str(k["label"])
	m.tag = ("【头目】%s Lv.%d" if bool(k.get("boss", false)) else "%s Lv.%d") % [label, level]
	m.encounter = Bestiary.wild_pack(kind, level, Game.party.size())
	m.position = nav.cell_to_world(nav.nearest_free(cell))
	m.nav = nav
	world.add_child(m)
