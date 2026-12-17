class_name Bandit
extends Mob
## 村中恶徒：站在原地守着, 不游荡不追击。玩家靠近到触发距离时由村庄脚本拉起战斗。
## 小人是素材库里的盗匪立绘 (见 Figure), art_id 决定用哪一张 (头目 / 喽啰甲乙丙)。


func species() -> String:
	return "bandit_boss"
