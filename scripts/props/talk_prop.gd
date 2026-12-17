class_name TalkProp
extends Interactable
## 会说话的物件：告示牌、水井、路牌等。贴图和碰撞体在场景里按需设置。

@export var texture_path := ""
@export var lines: PackedStringArray = []
@export var collision_size := Vector2(32, 6)
@export var collision_offset := Vector2(0, -3)
@export var heal := false       ## 看完后让全队回满气血与法力 (水井)
@export var service := ""       ## 看完后打开的功能: bounty 悬赏榜 / tower 试炼塔 / arena 擂台

@onready var sprite: Sprite2D = $Sprite
@onready var shape: CollisionShape2D = $Collision


func _ready() -> void:
	super._ready()
	if texture_path != "":
		sprite.texture = load(texture_path)
		if sprite.texture != null:
			sprite.offset = Vector2(0, -sprite.texture.get_height() * 0.5)
	var rect := RectangleShape2D.new()
	rect.size = collision_size
	shape.shape = rect
	shape.position = collision_offset


func interact(player: Node) -> void:
	if not is_instance_valid(Game.hud):
		return
	if heal:
		Game.after_dialog = _drink.bind(player)
	elif service != "":
		Game.after_dialog = _service
	Game.hud.open_dialog(Array(lines))


func _service() -> void:
	if not is_instance_valid(Game.hud):
		return
	match service:
		"bounty":
			Game.hud.open_quests("bounty")
		"tower":
			Game.hud.open_tower()
		"arena":
			Game.hud.open_arena()


func _drink(player: Node) -> void:
	var need := false
	for m in Game.party:
		if m.hp < m.max_hp or m.mp < m.max_mp:
			need = true
	Game.full_restore()
	Audio.play_sfx("quest", -6.0)
	if not is_instance_valid(Game.hud):
		return
	if need:
		var p := (player as Node2D).global_position if player is Node2D else global_position
		Game.hud.float_text("气血、法力全满", p + Vector2(0, -56), Color(0.55, 1.0, 0.6))
		Game.hud.show_toast("喝了几口井水，全队恢复如初")
	else:
		Game.hud.show_toast("井水清甜，精神一振")
