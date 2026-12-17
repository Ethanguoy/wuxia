class_name Player
extends CharacterBody2D
## 玩家：WASD 移动 + 鼠标点击寻路 + J 挥剑, 共用同一套碰撞与动画。
## 与恶徒的战斗是回合制的, 由村庄脚本在靠近时触发, 这里不做实时攻击。
## 美术: assets/art/characters/hero/ 下 4 方向的 walk / idle / attack 帧条 (Jianghu 素材包)。

const INTERACT_RANGE := 58.0
const ATTACK_RANGE := 54.0
const ATTACK_COOLDOWN := 0.42
const ATTACK_LOCK := 0.28           ## 出剑后这么多秒内不能移动 (之后动作还在播但已经能走)
const SCALE := 1.5                 ## 像素小人放大 1.5 倍 (2x 窗口下正好 3 个屏幕像素 / 点)
const CELL := 40                   ## walk / idle 帧条每格 40x40
const ATTACK_CELL := 72            ## attack 帧条每格 72x72
const FOOT := Vector2(20, 38)      ## 脚底在 40 格里的位置
const ATTACK_FOOT := Vector2(36, 58)
const FRAMES := {"walk": 6, "idle": 4, "attack": 10}
const FPS := {"walk": 9.0, "idle": 5.0, "attack": 14.0}

enum Anim { IDLE, WALK, ATTACK }
const ANIM_NAMES := ["idle", "walk", "attack"]   ## 与 Anim 枚举一一对应

@export var speed := 108.0        ## 键盘移动速度
@export var click_speed := 150.0  ## 点击寻路时的移动速度

var nav: Pathfinder
var trail := PackedVector2Array()   ## 最近走过的位置 (队友跟在后面用)
var path := PackedVector2Array()
var path_index := 0
var facing := Vector2.UP
var pending_target: Interactable = null

var _tex := {}
var _anim: int = Anim.IDLE
var _anim_time := 0.0
var _attack_dir := "south"
var _step_time := 0.0
var _stuck_time := 0.0
var _repath_count := 0
var _goal := Vector2.ZERO
var _attack_cd := 0.0
var _base_pos := Vector2.ZERO

@onready var sprite: Sprite2D = $Sprite
@onready var slash: Sprite2D = $Slash


func _ready() -> void:
	add_to_group("player")
	for anim in FRAMES:
		_tex[anim] = {}
		for d in ["south", "east", "north", "west"]:
			var path := "res://assets/art/characters/hero/%s_%s.png" % [anim, d]
			if not ResourceLoader.exists(path):
				push_error("[Player] 缺少主角帧条: " + path)
			_tex[anim][d] = load(path) if ResourceLoader.exists(path) else null
	sprite.scale = Vector2(SCALE, SCALE)
	_base_pos = _foot_offset(CELL, FOOT)
	sprite.position = _base_pos
	_apply_frame(Anim.IDLE, _dir_name(), 0)


## 让脚底落在节点原点上: 帧条居中后, 脚底比中心低 (foot.y - cell/2) 像素
func _foot_offset(cell: int, foot: Vector2) -> Vector2:
	return Vector2(0, -(foot.y - cell * 0.5) * SCALE)


func is_following_path() -> bool:
	return path_index < path.size()


func stop() -> void:
	path = PackedVector2Array()
	path_index = 0
	pending_target = null


## 走到世界坐标 world_pos; target 不为空时到达后自动与它交互
func walk_to(world_pos: Vector2, target: Interactable = null) -> bool:
	if nav == null:
		return false
	var pts := nav.find_path(global_position, world_pos, target != null)
	if pts.is_empty():
		return false
	path = nav.smooth(pts)
	pending_target = target
	_goal = world_pos
	_stuck_time = 0.0
	_repath_count = 0
	if path.size() < 2:
		# 起点和终点落在同一格里
		if nav.is_free_world(world_pos):
			path.append(world_pos)      # 补上精确落点, 走到头再触发到达
		elif target != null:
			_arrive()                   # 已经站在最近的可站位置, 直接交互
			return true
	path_index = 1
	return true


func _physics_process(delta: float) -> void:
	_attack_cd = maxf(0.0, _attack_cd - delta)
	var input := Vector2.ZERO
	if not Game.input_locked:
		input = Input.get_vector("move_left", "move_right", "move_up", "move_down")

	var attacking := _anim == Anim.ATTACK and _anim_time < ATTACK_LOCK   ## 出剑前段站定, 之后可以继续走
	if input.length() > 0.15 and not attacking:
		# 键盘输入优先, 打断寻路
		if is_following_path() or pending_target != null:
			stop()
		velocity = input.normalized() * speed
		facing = input.normalized()
	elif is_following_path() and not Game.input_locked and not attacking:
		_follow_path(delta)
	else:
		velocity = Vector2.ZERO
		if Game.input_locked and is_following_path():
			stop()

	move_and_slide()
	_record_trail()
	_update_animation(delta)


## 记录走过的轨迹: 每移动 4 像素记一个点, 最多留 90 个
func _record_trail() -> void:
	if trail.is_empty() or trail[trail.size() - 1].distance_to(global_position) >= 4.0:
		trail.append(global_position)
		if trail.size() > 90:
			trail.remove_at(0)


## 轨迹上落后 dist 像素的位置 (轨迹不够长时返回最早的那个点)
func get_trail_point(dist: float) -> Vector2:
	if trail.is_empty():
		return global_position
	var acc := 0.0
	for i in range(trail.size() - 1, 0, -1):
		var seg := trail[i].distance_to(trail[i - 1])
		if acc + seg >= dist and seg > 0.0:
			# 在这一段上按比例取点 (传送造成的长线段也不会一下跳回老远的位置)
			return trail[i].lerp(trail[i - 1], (dist - acc) / seg)
		acc += seg
	return trail[0]


func _follow_path(delta: float) -> void:
	var to := path[path_index] - global_position
	if to.length() <= maxf(2.5, click_speed * delta):
		path_index += 1
		velocity = Vector2.ZERO
		if path_index >= path.size():
			_arrive()
	else:
		velocity = to.normalized() * click_speed
		facing = velocity.normalized()
	_check_stuck(delta)


## 按 E / 空格: 与最近的可交互物互动
func try_interact() -> void:
	if Game.input_locked:
		return
	var best: Interactable = null
	var best_d := INTERACT_RANGE
	for n in get_tree().get_nodes_in_group("interactable"):
		var it := n as Interactable      # 组里混进别的节点也不会出错
		if it == null:
			continue
		var d := global_position.distance_to(it.global_position)
		if d < best_d:
			best_d = d
			best = it
	if best != null:
		stop()
		best.interact(self)


## 按 J: 挥剑, 命中前方范围内的木人桩 (与恶徒的战斗是回合制的)
func try_attack() -> bool:
	if Game.input_locked or _attack_cd > 0.0:
		return false
	_attack_cd = ATTACK_COOLDOWN
	swing()
	Audio.play_sfx("swing", -6.0, randf_range(0.95, 1.1))
	var hit_any := false
	for n in get_tree().get_nodes_in_group("dummy"):
		var d := n as Node2D
		if d != null and _in_front(d.global_position) and d.has_method("hit"):
			if d.hit(self, false):
				hit_any = true
	return hit_any


func _in_front(world_pos: Vector2) -> bool:
	var d := world_pos - global_position
	var dist := d.length()
	if dist > ATTACK_RANGE:
		return false
	if dist < 16.0:
		return true
	return d.normalized().dot(facing) > -0.2


## 重整旗鼓: 回到指定位置
func revive(world_pos: Vector2) -> void:
	stop()
	global_position = world_pos
	velocity = Vector2.ZERO
	_anim = Anim.IDLE
	sprite.modulate = Color.WHITE


func face_to(world_pos: Vector2) -> void:
	var d := world_pos - global_position
	if d.length() > 0.1:
		facing = d.normalized()
		_update_animation(0.0)


## 挥剑: 播放出剑帧条 + 剑光
func swing() -> void:
	_anim = Anim.ATTACK
	_anim_time = 0.0
	_attack_dir = _dir_name()
	_apply_frame(Anim.ATTACK, _attack_dir, 0)
	slash.visible = true
	slash.position = Vector2(0, -18) + facing * 20.0
	slash.rotation = facing.angle() + PI * 0.5
	slash.scale = Vector2(0.7, 0.7)
	slash.modulate.a = 1.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(slash, "scale", Vector2(1.35, 1.35), 0.18)
	tw.tween_property(slash, "modulate:a", 0.0, 0.2)
	tw.chain().tween_callback(func() -> void: slash.visible = false)
	# 身体向前一探 (出剑帧条的脚底位置与站立帧条不同)
	var base := _foot_offset(ATTACK_CELL, ATTACK_FOOT)
	var tw2 := create_tween()
	tw2.tween_property(sprite, "position", base + facing * 6.0, 0.06)
	tw2.tween_property(sprite, "position", base, 0.12)


func _arrive() -> void:
	var t := pending_target
	pending_target = null
	if t != null and is_instance_valid(t):
		if global_position.distance_to(t.global_position) <= INTERACT_RANGE + 26.0:
			t.interact(self)


## 被卡住时重新寻路, 多次失败则停下
func _check_stuck(delta: float) -> void:
	if get_real_velocity().length() < click_speed * 0.25:
		_stuck_time += delta
		if _stuck_time > 0.35:
			_stuck_time = 0.0
			_repath_count += 1
			# 已经贴到目标旁边却走不动: 就地触发交互
			if pending_target != null and is_instance_valid(pending_target) \
					and global_position.distance_to(pending_target.global_position) <= INTERACT_RANGE + 26.0:
				_arrive()
				return
			if _repath_count > 3 or nav == null:
				stop()
			else:
				walk_to(_goal, pending_target)
	else:
		_stuck_time = 0.0


func _dir_name() -> String:
	if absf(facing.x) > absf(facing.y):
		return "east" if facing.x > 0.0 else "west"
	return "south" if facing.y > 0.0 else "north"


## 选取当前方向的帧: 出剑时锁住出剑方向, 走路 / 站立按朝向切换帧条
func _update_animation(delta: float) -> void:
	var moving := velocity.length() > 5.0
	if _anim == Anim.ATTACK:
		_anim_time += delta
		var f := int(_anim_time * FPS["attack"])
		if f >= FRAMES["attack"]:
			_anim = Anim.WALK if moving else Anim.IDLE
			_anim_time = 0.0
			sprite.position = _base_pos
		else:
			_apply_frame(Anim.ATTACK, _attack_dir, f)
			return
	var dir := _dir_name()
	if moving:
		if _anim != Anim.WALK:
			_anim = Anim.WALK
			_anim_time = 0.0
		_anim_time += delta
		_apply_frame(Anim.WALK, dir, int(_anim_time * FPS["walk"]) % FRAMES["walk"])
		_step_time += delta
		if _step_time > 0.28:
			_step_time = 0.0
			Audio.play_sfx("step", -15.0, randf_range(0.9, 1.15))
	else:
		if _anim != Anim.IDLE:
			_anim = Anim.IDLE
			_anim_time = 0.0
		_anim_time += delta
		_apply_frame(Anim.IDLE, dir, int(_anim_time * FPS["idle"]) % FRAMES["idle"])


func _apply_frame(anim: int, dir: String, frame: int) -> void:
	var key: String = ANIM_NAMES[anim]
	var tex: Texture2D = _tex[key][dir]
	if sprite.texture != tex:
		sprite.texture = tex
		sprite.hframes = FRAMES[key]
		sprite.vframes = 1
		# 出剑帧条的格子更大, 脚底位置也不一样, 换帧条时重新对齐脚底
		sprite.position = _foot_offset(ATTACK_CELL if anim == Anim.ATTACK else CELL,
				ATTACK_FOOT if anim == Anim.ATTACK else FOOT)
	sprite.frame = frame
