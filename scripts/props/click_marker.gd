extends Sprite2D
## 鼠标点击地面时的落点标记。

var _tw: Tween


func show_at(world_pos: Vector2) -> void:
	global_position = world_pos
	visible = true
	modulate.a = 1.0
	scale = Vector2(0.4, 0.4)
	if _tw != null:
		_tw.kill()
	_tw = create_tween().set_parallel(true)
	_tw.tween_property(self, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.tween_property(self, "modulate:a", 0.0, 0.5).set_delay(0.12)
	_tw.chain().tween_callback(func() -> void: visible = false)
