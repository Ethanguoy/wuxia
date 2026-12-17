class_name Dummy
extends Interactable
## 木人桩：主线进行到"击打木人桩"后, 按 E 互动或用 J 挥剑命中都会播放受击反馈并计数。

var _busy := false

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	super._ready()
	add_to_group("dummy")
	prompt = "击打"


func interact(player: Node) -> void:
	if _busy:
		return
	if Game.stage < Game.Stage.HIT_DUMMY:
		if is_instance_valid(Game.hud):
			Game.hud.open_dialog(["木人桩纹丝不动。先去问问秦教头吧。"], "木人桩")
		return
	hit(player, true)


## 被打中。play_swing 为假时由玩家自己的挥剑表现负责 (J 攻击), 这里只播受击反馈。
func hit(player: Node, play_swing := true) -> bool:
	if _busy:
		return false
	if Game.stage < Game.Stage.HIT_DUMMY:
		if is_instance_valid(Game.hud):
			Game.hud.float_text("纹丝不动", global_position + Vector2(0, -66), Color(0.85, 0.85, 0.85))
		return false
	_busy = true
	var p := player as Player
	if p != null:
		p.face_to(global_position)
		if play_swing:
			p.swing()
			Audio.play_sfx("swing", -8.0, randf_range(0.95, 1.1))
	Audio.play_sfx("hit", -3.0, randf_range(0.92, 1.08))
	var tw := create_tween()
	tw.tween_property(sprite, "position:x", 3.0, 0.03)
	tw.tween_property(sprite, "position:x", -3.0, 0.04)
	tw.tween_property(sprite, "position:x", 2.0, 0.04)
	tw.tween_property(sprite, "position:x", 0.0, 0.04)
	tw.tween_callback(func() -> void: _busy = false)
	if is_instance_valid(Game.hud):
		Game.hud.float_text("砰！", global_position + Vector2(0, -66))
	Game.hit_dummy()
	return true
