class_name Figure
extends RefCounted
## 立绘小人的通用显示逻辑：素材库里的 256x256 全身立绘已由 tools/import_assets.py
## 缩成 104px 高的地图小人 (assets/art/characters/sprites/), 这里负责贴图、脚底对齐、
## 呼吸起伏和左右翻转。NPC / 队友 / 恶徒共用。

const SCALE := 0.5   ## 图片是显示尺寸的 2 倍, 2x 窗口下正好 1:1 清晰


## 给 Sprite2D 换上某个角色的小人贴图, 返回显示高度 (像素)
static func setup(sprite: Sprite2D, art_id: String) -> float:
	var tex: Texture2D = load(Game.art(art_id, "sprite"))
	sprite.texture = tex
	sprite.hframes = 1
	sprite.vframes = 1
	sprite.frame = 0
	sprite.scale = Vector2(SCALE, SCALE)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.position = Vector2(0, -tex.get_height() * SCALE * 0.5)
	return tex.get_height() * SCALE


static func height(art_id: String) -> float:
	var tex: Texture2D = load(Game.art(art_id, "sprite"))
	return tex.get_height() * SCALE


## 原地呼吸 (站着) 或上下颠簸 + 轻微摇摆 (走路)
static func breathe(sprite: Sprite2D, base: Vector2, t: float, moving: bool) -> void:
	if moving:
		sprite.position.y = base.y - absf(sin(t * 9.0)) * 3.0
		sprite.rotation = sin(t * 9.0) * 0.04
	else:
		sprite.position.y = base.y + sin(t * 2.2) * 0.8
		sprite.rotation = 0.0


## 立绘都是正面像, 只能靠左右翻转表示朝向
static func face(sprite: Sprite2D, dir: Vector2) -> void:
	if absf(dir.x) > 0.1:
		sprite.flip_h = dir.x < 0.0
