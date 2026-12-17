class_name FieldMap
extends Node2D
## 野外地图的共同底座：新手村 (village.gd) 与荒野 (wild.gd) 都继承它。
## 负责寻路网格、鼠标点击寻路、队友跟随、敌人触发回合制战斗、相机与氛围,
## 具体地图只需要提供: 地图文件、尺寸、音乐、敌人与遭遇、任务目标位置。

const SOLID_CHARS := "wFoDSRP"      ## 地图文件里代表"不可走"的字符
const HOLD_INTERVAL := 0.12
const BATTLE_RANGE := 56.0          ## 玩家靠近到这个距离就开战
const BATTLE_REARM := 110.0         ## 投降后要退到这么远, 敌人才会再次开战
const ALLY_SCENE := preload("res://scenes/props/ally.tscn")
const CLICK_FX_DIR := "res://assets/art/ui/cursor/click_effect_frame%d.png"

var nav := Pathfinder.new()
var map_size := Vector2i(48, 36)
var music := "village"              ## 战斗结束后回到这首曲子
var solid_chars := SOLID_CHARS      ## 地图文件里代表"不可走"的字符 (新地图可以追加)
var world: Node2D

var _hold := 0.0
var _battle: Mob = null
var _followers: Dictionary = {}     ## 已入队的队友: id -> Ally
var _grace := 0.0
var _spawn := Vector2.ZERO
var _click_frames: Array[Texture2D] = []

@onready var player: Player = $World/Player
@onready var path_dots: Node2D = $Effects/PathDots
@onready var click_marker: Sprite2D = $Effects/ClickMarker
@onready var hud: Hud = $HUD


func _ready() -> void:
	world = get_node_or_null("World") as Node2D
	if player == null or hud == null or path_dots == null or click_marker == null or world == null:
		push_error("[FieldMap] 场景结构不对: 需要 World/Player、Effects/PathDots、Effects/ClickMarker 和 HUD")
		set_process(false)
		set_physics_process(false)
		set_process_unhandled_input(false)
		return
	# 兜底: 上个场景遗留的输入锁 (对话 / 商店 / 战斗) 全部解开;
	# 场景切换自己的那一把要等淡入结束才放, 所以留着
	Game.clear_input_locks("scene")
	Game.in_game = true
	Game.field = self
	for i in range(1, 7):
		var path := CLICK_FX_DIR % i
		if ResourceLoader.exists(path):
			_click_frames.append(load(path))
	_build_nav()
	player.nav = nav
	path_dots.player = player
	_setup_camera()
	_make_petals()
	Audio.play_music(music)
	Audio.play_ambient(true)
	hud.bind(player)
	hud.show_area_title(area_title())
	hud.set_hint(hint_text())
	Game.party_changed.connect(_sync_allies)
	_spawn = player.global_position
	_sync_allies()
	_on_ready()
	# "到达某张地图"类的主线: 每张地图都要触发 (老地图苍狼岭之前漏了, 第一条主线会卡住)
	Game.quest_event("reach", map_id())
	Game.quest_changed.emit()
	if Game.debug_enabled:
		_debug_banner()


func _exit_tree() -> void:
	if Game.field == self:
		Game.field = null


# ---------------------------------------------------------------------
#  子类要提供的东西
# ---------------------------------------------------------------------
func map_file() -> String:
	return ""


## 屏幕上方出现的地名
func area_title() -> String:
	return ""


## 进入地图时底部提示条里的一句话
func hint_text() -> String:
	return ""


## 地图准备好之后调用 (生成敌人、连接任务信号等)
func _on_ready() -> void:
	pass


## 遭遇: 默认用敌人自带的 encounter
func _make_encounter(_mob: Mob) -> Dictionary:
	return {}


## 打赢了 (mob 是被打倒的敌人, info 是 BattleUI 给出的结算)
func _on_battle_won(_mob: Mob, _info: Dictionary) -> void:
	pass


## 全队力竭后重整旗鼓时, 子类要重置的东西
func _on_respawn() -> void:
	pass


## 力竭面板上的一句话
func defeat_text() -> String:
	return "胜败乃兵家常事，重整旗鼓再来。"


## 任务目标在世界里的位置 (给 HUD 画方向箭头用); 没有目标时返回 null。
## 默认实现: 按任务目标 (NPC / 敌人 / 传送口) 找最近的一个; 目标不在这张图上时,
## 指向通往它所在地图的传送口。
func quest_target() -> Variant:
	if Game.stage < Game.Stage.DONE:
		return null
	var t := Game.quest_target()
	var kind := str(t.get("kind", ""))
	var id := str(t.get("id", ""))
	var found: Variant = _find_target(kind, id)
	if found != null:
		return found
	var dest := Game.zone_of_target(kind, id)
	if dest != "" and dest != map_id():
		return _find_target("portal", dest)
	return null


## 这张地图的 id (village / wild / town / ...)
func map_id() -> String:
	return Maps.id_of_scene(scene_file_path)


## 在地图上找任务目标: 返回它的位置 (目标头顶), 找不到返回 null
func _find_target(kind: String, id: String) -> Variant:
	var best: Node2D = null
	var best_d := INF
	var pool: Array = []
	match kind:
		"npc":
			pool = get_tree().get_nodes_in_group("npc")
		"mob":
			pool = get_tree().get_nodes_in_group("enemy")
		"portal":
			pool = get_tree().get_nodes_in_group("portal")
	for n in pool:
		var node := n as Node2D
		if node == null:
			continue
		if kind == "npc" and (n as NPC).npc_id != id:
			continue
		if kind == "mob" and ((n as Mob).is_dead or (n as Mob).species() != id):
			continue
		if kind == "portal" and (n as Portal).to_map != id:
			continue
		var d := player.global_position.distance_to(node.global_position)
		if d < best_d:
			best_d = d
			best = node
	return best.global_position + Vector2(0, -44) if best != null else null


## 不靠地图上的敌人也能开战 (试炼塔 / 擂台): 打完调用 on_done(result, info)
func start_extra_battle(enc: Dictionary, on_done: Callable) -> void:
	if _battle != null or Game.input_locked:
		return
	Game.lock_input("battle")
	get_tree().paused = true
	var ui: BattleUI = hud.open_battle(enc)
	if ui == null:
		Game.unlock_input("battle")
		get_tree().paused = false
		return
	ui.finished.connect(func(result: String, info: Dictionary) -> void:
		Game.unlock_input("battle")
		get_tree().paused = false
		_grace = 1.5
		Audio.play_music(music)
		if on_done.is_valid():
			on_done.call(result, info), CONNECT_ONE_SHOT)


# ---------------------------------------------------------------------
#  输入
# ---------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		player.try_interact()
		return
	if event.is_action_pressed("attack"):
		player.try_attack()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_hold = HOLD_INTERVAL
				click_at(get_global_mouse_position())
			else:
				_hold = 0.0
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			player.stop()
	elif Game.debug_enabled and event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.physical_keycode == KEY_F9:
			_debug_skip_to_wild()


func _process(delta: float) -> void:
	# 按住左键拖动时持续更新目的地
	if _hold > 0.0:
		_hold -= delta
		if _hold <= 0.0 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Game.input_locked:
			_hold = HOLD_INTERVAL
			click_at(get_global_mouse_position(), true)


## 靠近敌人就自动开战
func _physics_process(delta: float) -> void:
	if _grace > 0.0:
		_grace -= delta
	if _battle != null or Game.input_locked or get_tree().paused:
		return
	for n in get_tree().get_nodes_in_group("enemy"):
		var m := n as Mob
		if m == null or m.is_dead:
			continue
		var d := player.global_position.distance_to(m.global_position)
		if not m.armed:
			if d > BATTLE_REARM:
				m.armed = true
			continue
		if d <= BATTLE_RANGE and _grace <= 0.0:
			_start_battle(m)
			return


## 鼠标点击世界坐标: 点到敌人则走到它面前 (靠近即开战), 点到可交互物则走过去交互, 否则寻路到该点
func click_at(world_pos: Vector2, dragging := false) -> void:
	if Game.input_locked:
		return
	if not dragging:
		_spawn_click_fx(world_pos)
	var enemy := _enemy_at(world_pos)
	if enemy != null:
		if not dragging:
			click_marker.show_at(enemy.global_position)
		player.walk_to(enemy.global_position)
		return
	var target := _interactable_at(world_pos)
	if target != null:
		if not dragging:
			click_marker.show_at(target.get_stand_point())
		player.walk_to(target.get_stand_point(), target)
		return
	if player.walk_to(world_pos) and not dragging and player.path.size() >= 2:
		click_marker.show_at(player.path[player.path.size() - 1])


func _interactable_at(world_pos: Vector2) -> Interactable:
	for n in get_tree().get_nodes_in_group("interactable"):
		var it := n as Interactable
		if it != null and it.contains_point(world_pos):
			return it
	return null


func _enemy_at(world_pos: Vector2) -> Mob:
	for n in get_tree().get_nodes_in_group("enemy"):
		var m := n as Mob
		if m != null and not m.is_dead and m.contains_point(world_pos):
			return m
	return null


## 点击处的墨点动画 (UI 素材包的 6 帧点击特效)
func _spawn_click_fx(world_pos: Vector2) -> void:
	if _click_frames.is_empty():
		return
	var s := Sprite2D.new()
	s.texture = _click_frames[0]
	s.scale = Vector2(1.5, 1.5)
	s.z_index = 40
	world.add_child(s)
	s.global_position = world_pos
	var tw := create_tween()
	for i in range(1, _click_frames.size()):
		tw.tween_interval(0.045)
		tw.tween_callback(func() -> void: s.texture = _click_frames[i])
	tw.tween_callback(s.queue_free)


# ---------------------------------------------------------------------
#  战斗
# ---------------------------------------------------------------------
func _start_battle(m: Mob) -> void:
	var enc := _make_encounter(m)
	m.encounter = enc
	_battle = m
	player.stop()
	Game.lock_input("battle")
	get_tree().paused = true
	var ui: BattleUI = hud.open_battle(enc)
	if ui == null:
		# 遭遇数据无效, 战斗面板拒绝打开: 恢复原状, 并让这个敌人暂时不再触发
		_battle = null
		Game.unlock_input("battle")
		get_tree().paused = false
		m.armed = false
		return
	ui.finished.connect(_on_battle_finished, CONNECT_ONE_SHOT)


func _on_battle_finished(result: String, info: Dictionary) -> void:
	var m := _battle
	_battle = null
	Game.unlock_input("battle")
	if result == "lose":
		get_tree().paused = true
		hud.show_defeat(respawn, defeat_text())
		return
	get_tree().paused = false
	_grace = 1.5
	Audio.play_music(music)
	if result == "win":
		if is_instance_valid(m):
			m.die()
		_on_battle_won(m if is_instance_valid(m) else null, info)
	elif is_instance_valid(m):
		m.restore()


## 力竭后重整旗鼓: 回出生点、全队气血回满
func respawn() -> void:
	get_tree().paused = false
	Game.full_restore()
	Game.unlock_input("battle")
	Audio.play_music(music)
	player.revive(_spawn)
	player.trail.clear()
	_snap_followers()
	_on_respawn()
	Game.party_changed.emit()
	Game.quest_changed.emit()


# ---------------------------------------------------------------------
#  队友跟随
# ---------------------------------------------------------------------
func _sync_allies() -> void:
	for m in Game.party:
		if m.id == "hero" or _followers.has(m.id):
			continue
		_spawn_follower(m.id, player.global_position + Vector2(-26.0 * Game.party.find(m), 8.0))


func _spawn_follower(id: String, pos: Vector2) -> void:
	var a: Ally = ALLY_SCENE.instantiate()
	a.member_id = id
	a.index = maxi(1, Game.party.find(Game.member(id)))
	a.nav = nav
	a.position = pos
	world.add_child(a)
	_followers[id] = a


func _snap_followers() -> void:
	var i := 1
	for id: String in _followers:
		var a: Ally = _followers[id]
		if is_instance_valid(a):
			a.snap_to(_spawn + Vector2(-26.0 * i, 8.0))
		i += 1


# ---------------------------------------------------------------------
#  寻路网格 = 地图上的不可走格 + 场景里所有静态碰撞体 + NPC 脚下
# ---------------------------------------------------------------------
func _build_nav() -> void:
	var solid := {}
	var f := FileAccess.open(map_file(), FileAccess.READ)
	if f == null:
		push_error("[FieldMap] 读不到地图文件: " + map_file())
	else:
		var row := 0
		for line in f.get_as_text().split("\n"):
			line = line.strip_edges()
			if line == "" or line.begins_with("#"):
				continue
			if row >= map_size.y:
				push_warning("[FieldMap] %s 的行数比地图尺寸 (%d 行) 多, 多出来的行被忽略" % [map_file(), map_size.y])
				break
			if line.length() != map_size.x:
				push_warning("[FieldMap] %s 第 %d 行有 %d 格, 应为 %d 格" % [map_file(), row + 1, line.length(), map_size.x])
			for x in mini(line.length(), map_size.x):
				if solid_chars.contains(line[x]):
					solid[Vector2i(x, row)] = true
			row += 1
		if row != map_size.y:
			push_warning("[FieldMap] %s 只有 %d 行, 地图尺寸是 %d 行" % [map_file(), row, map_size.y])
	for node in world.get_children():
		if node.is_in_group("npc"):
			solid[_cell_of(node.global_position)] = true
		if node is StaticBody2D:
			var shape := node.get_node_or_null("Collision") as CollisionShape2D
			if shape != null and shape.shape != null:
				_mark_rect(solid, shape.global_transform * shape.shape.get_rect())
	nav.setup(map_size, solid)


func _mark_rect(solid: Dictionary, r: Rect2) -> void:
	var cell := float(Pathfinder.CELL)
	var x0 := clampi(int(floor(r.position.x / cell)), 0, map_size.x - 1)
	var y0 := clampi(int(floor(r.position.y / cell)), 0, map_size.y - 1)
	var x1 := clampi(int(floor((r.end.x - 0.01) / cell)), 0, map_size.x - 1)
	var y1 := clampi(int(floor((r.end.y - 0.01) / cell)), 0, map_size.y - 1)
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var ix := minf(r.end.x, (cx + 1) * cell) - maxf(r.position.x, cx * cell)
			var iy := minf(r.end.y, (cy + 1) * cell) - maxf(r.position.y, cy * cell)
			if ix > 0.0 and iy > 0.0 and ix * iy >= 0.4 * cell * cell:
				solid[Vector2i(cx, cy)] = true


func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(floor(p.x / Pathfinder.CELL)), 0, map_size.x - 1),
			clampi(int(floor(p.y / Pathfinder.CELL)), 0, map_size.y - 1))


func _setup_camera() -> void:
	var cam := player.get_node_or_null("Camera") as Camera2D
	if cam == null:
		return
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = map_size.x * Pathfinder.CELL
	cam.limit_bottom = map_size.y * Pathfinder.CELL
	cam.reset_smoothing()


## 飘落的花瓣 (跟随相机)
func _make_petals() -> void:
	var cam := player.get_node_or_null("Camera") as Camera2D
	if cam == null:
		return
	var p := CPUParticles2D.new()
	p.z_index = 30
	p.amount = 22
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.local_coords = false
	p.texture = load("res://assets/art/fx/petal_0.png")
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(380, 220)
	p.direction = Vector2(-0.5, 1.0)
	p.spread = 20.0
	p.gravity = Vector2(-3.0, 6.0)
	p.initial_velocity_min = 10.0
	p.initial_velocity_max = 24.0
	p.angular_velocity_min = -120.0
	p.angular_velocity_max = 120.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.2
	p.color = Color(1, 1, 1, 0.85)
	cam.add_child(p)


# ---------------------------------------------------------------------
#  调试 (环境变量 WUXIA_DEBUG=1): F9 直接跳到荒野
# ---------------------------------------------------------------------
func _debug_skip_to_wild() -> void:
	Game.stage = Game.Stage.DONE
	Game.add_member("yan")
	Game.add_member("shen")
	Game.full_restore()
	Game.checkpoint()
	Game.goto_scene(Game.SCENE_WILD)


func _debug_banner() -> void:
	var l := UI.label("调试模式：F9 直达荒野", 10, Color(1, 0.9, 0.6), false, true)
	l.position = Vector2(8, 350)
	l.z_index = 100
	hud.add_child(l)
