class_name Monster
extends Mob
## 荒野里的野兽与山贼：四处游荡, 玩家靠近会追上来 (跑得比玩家慢, 所以能甩掉);
## 被击倒后过 respawn_delay 秒在出生点重生, 可以反复刷。
## 种类、等级和编队由荒野脚本 (scripts/wild.gd) 设置, 数值在 scripts/data/bestiary.gd。
