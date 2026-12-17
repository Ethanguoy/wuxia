class_name Portal
extends Interactable
## 传送口：村北山道口通往荒野"苍狼岭", 荒野南口的营地回到青石村。
## require_wild 为真时, 主线没完成会先拦下来说明。脚下的光环每帧重画。

@export var target_scene := ""
@export var require_wild := false
@export var title := "山道口"
@export var prompt_open := "前往"
@export var prompt_locked := "查看"
@export var locked_lines: PackedStringArray = []
@export var texture_path := "res://assets/art/props/signpost.png"

var _t := 0.0
var _prompt := ""

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	super._ready()
	_prompt = prompt_open
	prompt = _prompt
	if texture_path != "" and ResourceLoader.exists(texture_path):
		sprite.texture = load(texture_path)
		sprite.offset = Vector2(0, -sprite.texture.get_height() * 0.5)
	stand_offset = Vector2(0, 30)
	click_rect = Rect2(-22, -44, 44, 60)


func _process(delta: float) -> void:
	_t += delta
	var want := prompt_open if (not require_wild or Game.wild_unlocked()) else prompt_locked
	if want != _prompt:
		_prompt = want
		prompt = want
	queue_redraw()


func _draw() -> void:
	var open := not require_wild or Game.wild_unlocked()
	var a := 0.45 + 0.25 * sin(_t * 3.0)
	var col := Color(0.45, 0.85, 0.8, a) if open else Color(0.75, 0.72, 0.66, 0.3)
	draw_set_transform(Vector2(0, 12), 0.0, Vector2(1.0, 0.45))
	draw_arc(Vector2.ZERO, 20.0, 0.0, TAU, 28, col, 2.5)
	draw_arc(Vector2.ZERO, 13.0, 0.0, TAU, 24, Color(col.r, col.g, col.b, col.a * 0.6), 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func interact(_player: Node) -> void:
	if target_scene == "":
		return
	if require_wild and not Game.wild_unlocked():
		if is_instance_valid(Game.hud):
			Game.hud.open_dialog(locked_lines, title)
		return
	Audio.play_sfx("ui_start", -4.0)
	Game.goto_scene(target_scene)
