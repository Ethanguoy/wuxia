extends Sprite2D
## 灯笼/炉火的柔光: 轻微闪烁。

var _t := 0.0
var _base := 0.5


func _ready() -> void:
	_base = modulate.a
	_t = randf() * 10.0


func _process(delta: float) -> void:
	_t += delta
	modulate.a = _base * (0.88 + 0.12 * sin(_t * 3.1) * sin(_t * 1.3))
