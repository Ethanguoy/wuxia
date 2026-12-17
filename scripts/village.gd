extends FieldMap
## 新手村主场景：招募队友、生成恶徒、引导主线。寻路、点击、跟随、开战等公共逻辑在 FieldMap。

const MAP_SIZE := Vector2i(48, 36)
const NPC_SCENE := preload("res://scenes/props/npc.tscn")
const BANDIT_SCENE := preload("res://scenes/props/bandit.tscn")
## 可招募的队友: [id, 大致位置, 名字], 实际落点会吸附到最近的可走格
const RECRUITS := [["yan", Vector2(1240, 664), "燕小七"], ["shen", Vector2(1104, 768), "沈青衣"]]
## 恶徒的出生点 (村北): 三处相隔 180px 以上, 不会一进北边就连续触发三场
const BANDIT_SPOTS := [Vector2(640, 144), Vector2(820, 208), Vector2(1120, 260)]
## 恶徒用的立绘: 第 1 个是头目, 其余是喽啰
const BANDIT_ART := ["bandit_boss", "bandit_a", "bandit_b", "bandit_c"]

var _bandits: Array[Bandit] = []
var _recruits: Dictionary = {}      ## 还没入队的招募 NPC: id -> NPC


func _init() -> void:
	map_size = MAP_SIZE
	music = "village"


func map_file() -> String:
	return "res://data/village_map.txt"


func area_title() -> String:
	return "青石村"


func hint_text() -> String:
	return "靠近恶徒自动开战  ·  战斗前先去水井喝口水  ·  升级后按 C 加点"


func _on_ready() -> void:
	Game.quest_changed.connect(_on_quest_changed)
	_spawn_recruits()
	_spawn_bandits()


func _make_encounter(_mob: Mob) -> Dictionary:
	# 第 n 处据点是 n 级, 恶徒数量 = 队伍人数
	return Bestiary.bandit_ambush(Game.bandits_killed, Game.party.size())


func _on_battle_won(_mob: Mob, _info: Dictionary) -> void:
	Game.note_bandit_cleared()
	Game.checkpoint()


func _on_respawn() -> void:
	# 恶徒重新来过
	Game.bandits_killed = 0
	_spawn_bandits()


## 主线目标在哪儿 (给 HUD 的方向箭头用)
func quest_target() -> Variant:
	match Game.stage:
		Game.Stage.MEET_ELDER:
			return _npc_pos("elder")
		Game.Stage.MEET_SMITH:
			return _npc_pos("smith")
		Game.Stage.MEET_TRAINER, Game.Stage.DUMMY_DONE, Game.Stage.REPORT:
			return _npc_pos("trainer")
		Game.Stage.HIT_DUMMY:
			return _nearest_in_group("dummy")
		Game.Stage.CLEAR_BANDITS:
			return _nearest_in_group("enemy")
		Game.Stage.DONE:
			return _nearest_named("WildPortal")
	return null


func _npc_pos(id: String) -> Variant:
	for n in get_tree().get_nodes_in_group("npc"):
		var npc := n as NPC
		if npc != null and npc.npc_id == id:
			return npc.global_position + Vector2(0, -24)
	return null


func _nearest_in_group(group: String) -> Variant:
	var best: Node2D = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group(group):
		var node := n as Node2D
		if node == null:
			continue
		if group == "enemy":
			var mob := n as Mob
			if mob == null or mob.is_dead:
				continue
		var d := node.global_position.distance_squared_to(player.global_position)
		if d < best_d:
			best_d = d
			best = node
	return best.global_position + Vector2(0, -24) if best != null else null


func _nearest_named(node_name: String) -> Variant:
	var n := find_child(node_name, true, false) as Node2D
	return n.global_position + Vector2(0, -24) if n != null else null


## 按主线进度生成恶徒: 只有"击退恶徒"阶段才会出现, 已击退的不再补
func _spawn_bandits() -> void:
	for b in _bandits:
		if is_instance_valid(b):
			b.queue_free()
	_bandits.clear()
	if Game.stage < Game.Stage.CLEAR_BANDITS or Game.stage >= Game.Stage.DONE:
		return
	var remain := Game.BANDIT_TARGET - Game.bandits_killed
	for i in mini(remain, BANDIT_SPOTS.size()):
		var b: Bandit = BANDIT_SCENE.instantiate()
		b.art_id = BANDIT_ART[i % BANDIT_ART.size()]
		b.position = nav.cell_to_world(nav.nearest_free_near(BANDIT_SPOTS[i]))
		world.add_child(b)
		_bandits.append(b)


func _on_quest_changed() -> void:
	# 教头布置任务的那一刻才把恶徒放出来
	if Game.stage == Game.Stage.CLEAR_BANDITS and _bandits.is_empty() \
			and Game.bandits_killed < Game.BANDIT_TARGET:
		_spawn_bandits()


## 在村里放上还没入队的队友 (对话后入队)
func _spawn_recruits() -> void:
	for r in RECRUITS:
		var id: String = r[0]
		if Game.has_member(id) or _recruits.has(id):
			continue
		var n: NPC = NPC_SCENE.instantiate()
		n.npc_id = id
		n.display_name = r[2]
		n.face_dir = 0
		var cell := nav.nearest_free_near(r[1])
		n.position = nav.cell_to_world(cell)
		world.add_child(n)
		nav.block_cell(cell)
		_recruits[id] = n


## 队伍里的每个队友在场景里都有一个跟随者; 刚入队的招募 NPC 原地换成队友
func _sync_allies() -> void:
	for id: String in _recruits.keys():
		if not Game.has_member(id):
			continue
		var n: NPC = _recruits[id]
		_recruits.erase(id)
		var pos := n.global_position if is_instance_valid(n) else player.global_position
		if is_instance_valid(n):
			# NPC 走了, 它脚下那一格要还回去, 否则那里永远走不过去
			nav.unblock_cell(nav.world_to_cell(n.global_position))
			n.queue_free()
		_spawn_follower(id, pos)
	super._sync_allies()
