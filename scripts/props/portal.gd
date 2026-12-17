class_name Portal
extends Interactable
## 传送口：村北山道口通往荒野"苍狼岭", 荒野南口的营地回到青石村。
## require_wild 为真时, 主线没完成会先拦下来说明。脚下的光环每帧重画。

@export var to_map := ""            ## 目的地地图 id (新地图用; 留空则走老字段 target_scene)
@export var to_spawn := ""          ## 目的地地图上的出生点名 (留空 = 默认出生点)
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
	add_to_group("portal")
	if to_map == "" and target_scene != "":
		to_map = Maps.id_of_scene(target_scene)     # 老场景只写了场景路径, 这里补出地图 id
	_prompt = prompt_open
	prompt = _prompt
	if texture_path != "" and ResourceLoader.exists(texture_path):
		sprite.texture = load(texture_path)
		sprite.offset = Vector2(0, -sprite.texture.get_height() * 0.5)
	stand_offset = Vector2(0, 30)
	click_rect = Rect2(-22, -44, 44, 60)


func _process(delta: float) -> void:
	_t += delta
	var want := prompt_open if _is_open() else prompt_locked
	if want != _prompt:
		_prompt = want
		prompt = want
	queue_redraw()


func _draw() -> void:
	var open := _is_open()
	var a := 0.45 + 0.25 * sin(_t * 3.0)
	var col := Color(0.45, 0.85, 0.8, a) if open else Color(0.75, 0.72, 0.66, 0.3)
	draw_set_transform(Vector2(0, 12), 0.0, Vector2(1.0, 0.45))
	draw_arc(Vector2.ZERO, 20.0, 0.0, TAU, 28, col, 2.5)
	draw_arc(Vector2.ZERO, 13.0, 0.0, TAU, 24, Color(col.r, col.g, col.b, col.a * 0.6), 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 这条路现在通不通
func _is_open() -> bool:
	if to_map != "":
		return Game.map_unlocked(to_map)
	return not require_wild or Game.wild_unlocked()


func interact(_player: Node) -> void:
	if to_map != "":
		if _is_open():
			Audio.play_sfx("ui_start", -4.0)
			Game.goto_map(to_map, to_spawn)
		elif is_instance_valid(Game.hud):
			var lines := locked_lines if not locked_lines.is_empty() else PackedStringArray(["这条路还没开通。"])
			Game.hud.open_dialog(Array(lines), title)
		return
	if target_scene == "":
		return
	if require_wild and not Game.wild_unlocked():
		if is_instance_valid(Game.hud):
			Game.hud.open_dialog(locked_lines, title)
		return
	Audio.play_sfx("ui_start", -4.0)
	Game.goto_scene(target_scene)
