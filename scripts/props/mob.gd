class_name Mob
extends CharacterBody2D
## 地图上的敌人：村中恶徒 (站着不动) 与荒野野兽 (四处游荡、看见玩家会追) 的共同基类。
## 玩家靠近到触发距离时, 由地图脚本 (FieldMap) 拉起回合制战斗; 战斗内容放在 encounter 里。
## 小人贴图见 Figure, art_id 决定用哪一张 (人物与野兽都在 assets/art/characters/sprites/)。

@export var art_id := "bandit_a"
@export var roam := false             ## 会不会四处游荡
@export var roam_radius := 110.0      ## 游荡范围 (以出生点为圆心)
@export var aggro_range := 0.0        ## 玩家进入这个距离就追过来 (0 = 不追)
@export var move_speed := 30.0
@export var chase_speed := 62.0       ## 比玩家键盘移动 (108) 慢, 所以跑得掉
@export var respawn_delay := 0.0      ## 被击倒后过这么多秒在出生点重生 (0 = 不重生)
@export var tag := ""                 ## 头顶显示的名字, 留空则不显示

var encounter := {}                   ## Bestiary 组装好的遭遇
var is_dead := false
var armed := true        ## 玩家投降后暂时不再触发战斗, 走远一点才会重新"上膛"
var nav: Pathfinder
var home := Vector2.ZERO

var _t := randf() * 10.0
var _base := Vector2.ZERO
var _click_rect := Rect2(-16, -52, 32, 56)
var _tag_label: Label
var _path := PackedVector2Array()
var _pi := 0
var _think := 0.0
var _repath := 0.0
var _chasing := false
var _moving := false
var _respawn_left := 0.0

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	add_to_group("enemy")
	home = position
	var h := Figure.setup(sprite, art_id)
	_base = sprite.position
	_click_rect = Rect2(-h * 0.3, -h, h * 0.6, h + 4.0)
	if tag != "":
		_tag_label = UI.chip(tag, 9, UI.SEAL_RED)
		_tag_label.reset_size()
		_tag_label.position = Vector2(-_tag_label.size.x * 0.5, -h - 15.0)
		_tag_label.modulate.a = 0.9
		_tag_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_tag_label)


## 鼠标点击判定 (相对本节点)
func contains_point(world_pos: Vector2) -> bool:
	return _click_rect.has_point(world_pos - global_position)


## 任务里用来统计的物种 id (任务箭头按它找人); 子类按据点种类给出
func species() -> String:
	return ""


func _process(delta: float) -> void:
	if is_dead:
		if _respawn_left > 0.0:
			_respawn_left -= delta
			if _respawn_left <= 0.0 and not _player_near(home, 140.0):
				respawn()
		return
	_t += delta
	Figure.breathe(sprite, _base, _t, _moving)
	if _moving:
		return
	var p := get_tree().get_first_node_in_group("player") as Node2D
	if p == null:
		return
	var d := p.global_position - global_position
	if d.length() < 120.0:
		Figure.face(sprite, d)


## 游荡与追击 (只在 roam 为真时生效)
func _physics_process(delta: float) -> void:
	if is_dead or not roam or Game.input_locked:
		_moving = false
		return
	_think -= delta
	_repath -= delta
	var p := get_tree().get_first_node_in_group("player") as Node2D
	var dist := INF
	if p != null:
		dist = p.global_position.distance_to(global_position)
	_chasing = armed and aggro_range > 0.0 and dist < aggro_range
	if _chasing:
		if _repath <= 0.0:
			_repath = 0.4
			_set_path(p.global_position)
		_walk(delta, chase_speed)
		return
	# 追丢了: 走回出生点附近再接着游荡
	if global_position.distance_to(home) > roam_radius * 1.3:
		if _repath <= 0.0:
			_repath = 1.0
			_set_path(home)
		_walk(delta, move_speed * 1.5)
		return
	if _pi >= _path.size() and _think <= 0.0:
		_think = randf_range(2.0, 5.0)
		var ang := randf() * TAU
		_set_path(home + Vector2(cos(ang), sin(ang)) * randf_range(20.0, roam_radius))
	_walk(delta, move_speed)


func _set_path(target: Vector2) -> void:
	_path = PackedVector2Array()
	_pi = 0
	if nav == null:
		return
	var pts := nav.find_path(global_position, target)
	if pts.size() > 1:
		_path = nav.smooth(pts)
		_pi = 1


func _walk(delta: float, speed: float) -> void:
	_moving = false
	if _pi >= _path.size():
		return
	var wp := _path[_pi] - global_position
	if wp.length() < 3.0:
		_pi += 1
		return
	var dir := wp.normalized()
	global_position += dir * speed * delta
	Figure.face(sprite, dir)
	_moving = true


func _player_near(world_pos: Vector2, radius: float) -> bool:
	var p := get_tree().get_first_node_in_group("player") as Node2D
	return p != null and p.global_position.distance_to(world_pos) < radius


## 战斗胜利后倒地消失 (respawn_delay > 0 时过一会儿在出生点重生)
func die() -> void:
	is_dead = true
	armed = true
	_chasing = false
	_moving = false
	_path = PackedVector2Array()
	remove_from_group("enemy")
	var tw := create_tween().set_parallel(true)
	tw.tween_property(sprite, "modulate:a", 0.0, 0.4)
	tw.tween_property(sprite, "position:y", sprite.position.y + 6.0, 0.4)
	if respawn_delay > 0.0:
		tw.chain().tween_callback(func() -> void:
			visible = false
			_respawn_left = respawn_delay)
	else:
		tw.chain().tween_callback(queue_free)


func respawn() -> void:
	is_dead = false
	armed = true
	_respawn_left = 0.0
	position = home
	_path = PackedVector2Array()
	_pi = 0
	_think = randf_range(1.0, 3.0)      # 重生后先站一会儿再开始游荡 (不会一冒头就溜达走)
	_chasing = false
	_moving = false
	sprite.position = _base
	sprite.modulate.a = 0.0
	visible = true
	add_to_group("enemy")
	var tw := create_tween()
	tw.tween_property(sprite, "modulate:a", 1.0, 0.5)


## 玩家投降: 短时间内不再开战, 也不追
func restore() -> void:
	armed = false
	_chasing = false
