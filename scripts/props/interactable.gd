class_name Interactable
extends StaticBody2D
## 可交互物基类：NPC、木人桩、告示牌、水井等。
## 玩家按 E 或鼠标点击它时, 会先走到 stand_offset 指定的位置再触发 interact()。

@export var prompt := "交谈"
@export var stand_offset := Vector2(0, 46)          ## 玩家站立点 (相对本节点; 立绘小人有 52px 高, 站太近会盖住 NPC)
@export var click_rect := Rect2(-18, -52, 36, 54)   ## 鼠标点击判定区域 (相对本节点)


func _ready() -> void:
	add_to_group("interactable")


func get_stand_point() -> Vector2:
	return global_position + stand_offset


func contains_point(world_pos: Vector2) -> bool:
	return click_rect.has_point(world_pos - global_position)


func interact(_player: Node) -> void:
	pass
