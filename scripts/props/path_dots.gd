extends Node2D
## 把玩家当前的寻路路线画成一串小圆点。

var player: Player


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if player == null or not player.is_following_path():
		return
	var prev := player.global_position
	for i in range(player.path_index, player.path.size()):
		var p := player.path[i]
		var seg := p - prev
		var n := int(seg.length() / 14.0)
		for k in range(1, n + 1):
			draw_circle(prev + seg * (float(k) / float(n)), 1.6, Color(1, 0.96, 0.78, 0.7))
		prev = p
	draw_circle(prev, 3.0, Color(1, 0.96, 0.78, 0.9))
