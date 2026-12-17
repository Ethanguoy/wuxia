class_name Monster
extends Mob
## 荒野里的野兽与山贼：四处游荡, 玩家靠近会追上来 (跑得比玩家慢, 所以能甩掉);
## 被击倒后过 respawn_delay 秒在出生点重生, 可以反复刷。
## 种类、等级和编队由荒野脚本 (scripts/wild.gd) 设置, 数值在 scripts/data/bestiary.gd;
## 也可以在场景里直接放一个 Monster, 在检查器里填种类和等级。

## 据点种类 (Bestiary.WILD_KINDS 的键) 与等级
@export var kind := "wolf"
@export var level := 1


## 这种据点对应任务里的哪个物种 (头目编队算头目, 固定编队算第一个)
func species() -> String:
	var k: Dictionary = Bestiary.WILD_KINDS.get(kind, {})
	match str(k.get("pack", "swarm")):
		"leader":
			return str(k.get("leader", ""))
		"fixed":
			var list: Array = k.get("list", [])
			return str(list[0]) if not list.is_empty() else ""
	return str(k.get("species", ""))
