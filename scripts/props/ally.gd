class_name Ally
extends Node2D
## 入队后的队友：在村子里跟在玩家身后走, 不参与寻路与碰撞。
## 跟的是玩家走过的轨迹, 所以不会穿墙。
## 小人是素材库立绘缩成的 (见 Figure), 走路时上下颠簸并按方向左右翻转。

const FOLLOW_SPEED := 150.0

var member_id := ""
var index := 1              ## 在队伍里排第几 (决定落后玩家多远)
var nav: Pathfinder

var _path := PackedVector2Array()
var _pi := 0
var _repath := 0.0
var _anim := 0.0
var _facing := Vector2.DOWN
var _base := Vector2.ZERO

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	add_to_group("ally")
	Figure.setup(sprite, member_id)
	_base = sprite.position


func _physics_process(delta: float) -> void:
	var p := get_tree().get_first_node_in_group("player") as Player
	if p == null:
		return
	var target := p.get_trail_point(index * 26.0)
	var to := target - global_position
	var d := to.length()
	_repath -= delta
	var moving := false
	if d > 90.0:
		# 离得太远 (刚入队 / 玩家被传送): 寻路追过去
		if _repath <= 0.0 and nav != null:
			_repath = 0.5
			var pts := nav.find_path(global_position, target)
			_path = nav.smooth(pts) if pts.size() > 1 else PackedVector2Array()
			_pi = 1
	else:
		_path = PackedVector2Array()
		_pi = 0
	if _pi < _path.size():
		var wp := _path[_pi] - global_position
		if wp.length() < 4.0:
			_pi += 1
		else:
			_step(wp.normalized(), FOLLOW_SPEED * 1.25, delta)
			moving = true
	elif d > 2.5:
		_step(to.normalized(), minf(d / delta, FOLLOW_SPEED), delta)
		moving = true
	_animate(delta, moving)


func _step(dir: Vector2, speed: float, delta: float) -> void:
	global_position += dir * speed * delta
	_facing = dir


func _animate(delta: float, moving: bool) -> void:
	Figure.face(sprite, _facing)
	if moving:
		_anim += delta
	Figure.breathe(sprite, _base, _anim, moving)


## 重整旗鼓后直接站到玩家身边
func snap_to(world_pos: Vector2) -> void:
	global_position = world_pos
	_path = PackedVector2Array()
	_pi = 0
