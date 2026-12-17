class_name NPC
extends Interactable
## 村民：靠近时会转身看向玩家, 对话内容由 npc_id 和主线进度决定。
## 小人贴图是素材库立绘缩成的 (见 Figure), 头像与立绘用于对话框和战斗面板。

@export var npc_id := "elder"
@export var display_name := "村民"
@export_enum("下:0", "上:1", "左:2", "右:3") var face_dir := 0

var _home_facing := 0
var _child_index := 0
var _t := randf() * 10.0
var _base := Vector2.ZERO

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	super._ready()
	add_to_group("npc")
	_home_facing = face_dir
	Figure.setup(sprite, npc_id)
	_base = sprite.position
	_set_dir(face_dir)


func _process(delta: float) -> void:
	_t += delta
	Figure.breathe(sprite, _base, _t, false)
	var p := get_tree().get_first_node_in_group("player") as Node2D
	if p == null or Game.input_locked:
		return
	var d := p.global_position - global_position
	_set_dir(_dir_of(d) if d.length() < 110.0 else _home_facing)


func interact(player: Node) -> void:
	_set_dir(_dir_of(player.global_position - global_position))
	if is_instance_valid(Game.hud):
		Game.hud.open_dialog(get_lines(), display_name, Game.art(npc_id, "face"))


func get_lines() -> Array:
	match npc_id:
		"elder":
			match Game.stage:
				Game.Stage.MEET_ELDER:
					Game.after_dialog = func() -> void:
						Game.set_stage(Game.Stage.MEET_SMITH)
						Game.toast("新目标：去铁匠铺找石猛")
					return [
						"少侠远道而来，路上辛苦了。",
						"老朽是这青石村的村长，村里人都叫我白老。",
						"你既为习武而来，先去村西的铁匠铺找石猛，领一把趁手的剑吧。",
						"沿着石板路往西，过了水井便是。",
					]
				Game.Stage.MEET_SMITH:
					return ["铁匠铺在村子西边，过了水井往左便是。"]
				Game.Stage.DONE:
					return [
						"村北的山道已经通了，往北穿过竹林就是苍狼岭。",
						"山里野兽多，出发前记得去铁匠那里备些金创药。",
					]
				_:
					return ["村子东边过石桥就是练武场，秦教头武功了得。"]
		"smith":
			if Game.stage < Game.Stage.MEET_SMITH:
				return ["要打铁？先去见过村长吧，他有事找你。"]
			if Game.stage == Game.Stage.MEET_SMITH:
				Game.after_dialog = func() -> void:
					Game.has_sword = true
					Game.set_stage(Game.Stage.MEET_TRAINER)
					Game.toast("获得【青锋剑】")
					Audio.play_sfx("quest", -6.0)
				return [
					"村长让你来的？哈哈，那老头子总算给村里寻了个年轻人。",
					"这把青锋剑是我去年打的，钢口极好，送你了。",
					"想练剑，就去东边过石桥，找练武场的秦教头。",
					"以后想磨刀、添置护具，攒了铜钱就来找我。",
				]
			Game.after_dialog = _open_shop.bind("铁匠铺")
			return ["剑要常磨，人要常练。", "看看有什么趁手的东西？"]
		"hunter":
			Game.after_dialog = _open_shop.bind("猎户行囊")
			return [
				"哟，就是你清了村里的恶徒吧？果然英雄出少年。",
				"这苍狼岭的野兽，过一阵子就会重新聚起来，够你练手的。",
				"打到的铜钱可以在老朽这儿换丹药和行头。打不过就回营地烤烤火。",
			]
		"trainer":
			if Game.stage < Game.Stage.MEET_TRAINER:
				return ["嗯？你是……先去见过村长和铁匠再来找我。"]
			if Game.stage == Game.Stage.MEET_TRAINER:
				Game.after_dialog = func() -> void:
					Game.dummies_hit = 0
					Game.set_stage(Game.Stage.HIT_DUMMY)
					Game.toast("新目标：击打木人桩")
				return [
					"你就是新来的少侠？嗯，根骨不错。",
					"我是秦山。练武之人，根基最重要。",
					"去，把场上的木人桩打满五下，让我看看你的力道。",
				]
			if Game.stage == Game.Stage.HIT_DUMMY:
				return ["木人桩就在场上，打满五下再来找我。"]
			if Game.stage == Game.Stage.DUMMY_DONE:
				Game.after_dialog = func() -> void:
					Game.bandits_killed = 0
					Game.set_stage(Game.Stage.CLEAR_BANDITS)
					Game.toast("新目标：击退村北竹林的恶徒")
				return [
					"好！出剑干脆，已有三成火候。",
					"这本《吐纳心法》你拿去，好生修习。",
					"不过眼下有桩事：村北竹林里来了三伙恶徒，时常惊扰村民。",
					"你去将他们击退，也好试试身手。练武场上的燕小七和池塘边的沈青衣都愿意帮忙，去问问他们。",
				]
			if Game.stage == Game.Stage.CLEAR_BANDITS:
				return ["恶徒就在村北的竹林里，三处都清干净再回来见我。人多力量大，去问问燕小七和沈青衣。"]
			if Game.stage == Game.Stage.REPORT:
				Game.after_dialog = func() -> void:
					Game.set_stage(Game.Stage.DONE)
					if is_instance_valid(Game.hud):
						Game.hud.quest_complete()
				return [
					"好！恶徒尽数击退，毫不慌乱。",
					"从今日起，你便是江湖中人了。",
					"村北的山道通往苍狼岭，山中野兽出没，正是历练的好去处。",
				]
			return [
				"江湖路远，莫忘初心。",
				"苍狼岭的野兽越往深处越凶，先在草甸上拿山狼练手，再往北去。",
			]
		"yan":
			if Game.has_member("yan"):
				if Game.stage >= Game.Stage.DONE:
					return ["听说苍狼岭深处的白虎啸声能传十里，我早就想会会它了。"]
				return ["我就在你身后，动手的时候招呼一声。"]
			Game.after_dialog = func() -> void:
				Game.add_member("yan", false)
				Game.toast("燕小七 加入队伍！按 C 查看队伍与加点")
				Audio.play_sfx("quest", -6.0)
			return [
				"你就是新来的少侠？我叫燕小七，在练武场学剑。",
				"听说村北竹林来了恶徒，算我一个，我跟你一起去！",
				"我出剑快，论速度，村里还没人比得过我。",
			]
		"shen":
			if Game.has_member("shen"):
				if Game.stage >= Game.Stage.DONE:
					return ["山里的毒蛇最是难缠，被咬一口可不是闹着玩的。多备些金创药。"]
				return ["我就在你身后，谁受了伤就交给我。"]
			Game.after_dialog = func() -> void:
				Game.add_member("shen", false)
				Game.toast("沈青衣 加入队伍！按 C 查看队伍与加点")
				Audio.play_sfx("quest", -6.0)
			return [
				"我是沈青衣，来村里采药的。",
				"恶徒惊扰村民，我也想出份力。我会「回春诀」，能给大家治伤。",
				"让我入队吧，丹药管够。",
			]
		"child":
			var lines := [
				"大哥哥，你也是来学武功的吗？",
				"秦教头可凶了，上回我偷懒，被他罚站了一个时辰。",
				"听说北边的竹林里，一到晚上就有萤火虫。",
				"井水可甜了，我每天都来打水。",
				"村口的牌坊上有字，你看见了吗？",
			]
			var line: String = lines[_child_index % lines.size()]
			_child_index += 1
			return [line]
	return ["……"]


## 对话结束后打开商店
func _open_shop(title: String) -> void:
	if is_instance_valid(Game.hud) and Game.hud.has_method("open_shop"):
		Game.hud.open_shop(title)


func _dir_of(v: Vector2) -> int:
	if absf(v.x) > absf(v.y):
		return 3 if v.x > 0.0 else 2
	return 0 if v.y > 0.0 else 1


func _set_dir(d: int) -> void:
	# 0 下 / 1 上 保持正面; 2 左 / 3 右 翻转立绘
	if d == 2 or d == 3:
		sprite.flip_h = d == 2
