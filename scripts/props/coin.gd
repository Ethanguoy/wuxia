extends Area2D
## 铜钱：玩家走上去即可拾取。

var _taken := false

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	var tw := create_tween().set_loops()
	tw.tween_property(sprite, "position:y", -3.0, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(sprite, "position:y", 0.0, 0.6).set_trans(Tween.TRANS_SINE)


func _on_body_entered(body: Node) -> void:
	if _taken or not body.is_in_group("player"):
		return
	_taken = true
	Game.add_coin()
	Audio.play_sfx("coin", -8.0)
	if is_instance_valid(Game.hud):
		Game.hud.float_text("铜钱 +1", global_position + Vector2(0, -18))
	var tw := create_tween().set_parallel(true)
	tw.tween_property(sprite, "position:y", -16.0, 0.3)
	tw.tween_property(sprite, "modulate:a", 0.0, 0.3)
	tw.chain().tween_callback(queue_free)
