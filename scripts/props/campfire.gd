class_name Campfire
extends Interactable
## 营地篝火：在旁边歇息可以回满全队的气血与法力, 并写入存档。火焰是代码画的, 不需要贴图。

var _t := 0.0


func _ready() -> void:
	super._ready()
	prompt = "在篝火旁歇息"
	stand_offset = Vector2(0, 36)
	click_rect = Rect2(-18, -30, 36, 40)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	# 一圈石头
	for i in 8:
		var a := TAU * i / 8.0
		draw_circle(Vector2(cos(a) * 11.0, sin(a) * 4.5 + 1.0), 3.0, Color(0.42, 0.40, 0.38))
	# 柴火
	draw_line(Vector2(-9, 0), Vector2(9, -4), Color(0.33, 0.21, 0.12), 3.0)
	draw_line(Vector2(-9, -4), Vector2(9, 0), Color(0.42, 0.27, 0.14), 3.0)
	# 三层火焰, 随时间跳动
	var f := sin(_t * 11.0) * 1.4 + sin(_t * 7.3) * 1.0
	draw_colored_polygon(_flame(Vector2(0, -2), 8.0 + f * 0.5, 19.0 + f), Color(0.88, 0.24, 0.1, 0.88))
	draw_colored_polygon(_flame(Vector2(0, -2), 5.5 + f * 0.2, 13.0 - f * 0.6), Color(1.0, 0.58, 0.14, 0.95))
	draw_colored_polygon(_flame(Vector2(0, -2), 3.0, 7.0 + f * 0.4), Color(1.0, 0.92, 0.55, 0.95))


func _flame(base: Vector2, half: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([
		base + Vector2(-half, 0), base + Vector2(-half * 0.6, -h * 0.45),
		base + Vector2(-half * 0.15, -h * 0.8), base + Vector2(0, -h),
		base + Vector2(half * 0.2, -h * 0.75), base + Vector2(half * 0.65, -h * 0.4),
		base + Vector2(half, 0), base + Vector2(0, 2.0)])


func interact(player: Node) -> void:
	Game.full_restore()
	Game.checkpoint()
	Audio.play_sfx("quest", -6.0)
	if is_instance_valid(Game.hud):
		var p := (player as Node2D).global_position if player is Node2D else global_position
		Game.hud.float_text("气血、法力全满 · 进度已保存", p + Vector2(0, -56), Color(0.55, 1.0, 0.6))
		Game.hud.show_toast("在篝火旁歇息了一会儿，全队恢复如初")
