class_name NPC
extends Interactable
## 村民：靠近时会转身看向玩家, 对话内容由 npc_id 和主线进度决定。
## 小人贴图是素材库立绘缩成的 (见 Figure), 头像与立绘用于对话框和战斗面板。

@export var npc_id := "elder"
@export var display_name := "村民"
@export_enum("下:0", "上:1", "左:2", "右:3") var face_dir := 0
@export var chatter: PackedStringArray = []   ## 没事找他时说的话 (轮着说); 留空则用内置的
@export var service := ""                     ## 提供的服务; 留空则按 npc_id 自动判断 (见 SERVICES)

## 谁提供什么服务
const SERVICES := {
	"smith": "shop:smith", "hunter": "shop:hunter", "yao_shi": "shop:drug", "bing_qi": "shop:gear",
	"bao_shi": "shop:gem", "tie_jiang": "forge", "zhang_gui": "inn", "ta_shi": "tower", "lei_tai": "arena",
}
## 序章里由旧阶段机管着台词的 NPC
const PROLOGUE_IDS := ["elder", "smith", "trainer", "yan", "shen", "child"]
## 序章之后, 没有任务时说的话
const IDLE_LINES := {
	"elder": ["村北的山道已经通了，往北穿过竹林就是苍狼岭。", "山里野兽多，出发前记得去铁匠那里备些金创药。"],
	"smith": ["剑要常磨，人要常练。", "看看有什么趁手的东西？"],
	"hunter": ["这苍狼岭的野兽，过一阵子就会重新聚起来，够你练手的。", "打到的铜钱可以在老朽这儿换丹药和行头。打不过就回营地烤烤火。"],
	"trainer": ["江湖路远，莫忘初心。", "苍狼岭的野兽越往深处越凶，先在草甸上拿山狼练手，再往北去。"],
	"yan": ["听说苍狼岭深处的白虎啸声能传十里，我早就想会会它了。"],
	"shen": ["山里的毒蛇最是难缠，被咬一口可不是闹着玩的。多备些金创药。"],
	"child": ["大哥哥，你也是来学武功的吗？", "秦教头可凶了，上回我偷懒，被他罚站了一个时辰。", "听说北边的竹林里，一到晚上就有萤火虫。"],
	"tie_jiang": ["好钢要千锤百炼，装备也一样。", "强化、镶嵌都在行囊里办，带够强化石和铜钱就行。"],
	"zhang_gui": ["客官里边请！", "小店虽小，被褥干净。歇歇脚，伤势就好得快。"],
	"ta_shi": ["试炼塔十五层，越往上越凶。", "量力而行，败了也不丢人。"],
	"lei_tai": ["邯郸城的擂台，立着就没输过。", "三档对手，一档比一档狠。"],
	"yao_shi": ["救命的丹药，害人的毒草，我都分得清。", "看看需要什么药？"],
	"bing_qi": ["刀剑无眼，趁手的兵器能救命。", "神兵阁的东西，件件都拿得出手。"],
	"bao_shi": ["宝石虽小，镶对了地方能顶半件装备。", "三颗同阶的能合成一颗高一阶的。"],
	"xiao_er": ["客官喝点什么？", "店里消息最灵，想听什么只管问。"],
	"shuo_shi": ["话说这邯郸城里，最近最热闹的事……", "客官且听下回分解。"],
	"cheng_shou": ["邯郸城有我在，乱不了。"],
	"mo_xin": ["墨家讲的是兼爱非攻，可如今……唉。"],
	"tie": ["……喝酒。", "屠千钧那厮，欠我一条命。"],
	"mo": ["机关之术，本为利民。"],
	"ye": ["……"],
}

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
	if not is_instance_valid(Game.hud):
		return
	if Game.stage < Game.Stage.DONE and PROLOGUE_IDS.has(npc_id):
		Game.hud.open_dialog(get_lines(), display_name, Game.art(npc_id, "face"))
		return
	# 序章之后: 先看任务 (复命 / 任务目标 / 领任务), 再看服务, 最后闲聊
	var plan := _plan()
	Game.hud.open_dialog(plan["lines"], display_name, Game.art(npc_id, "face"))
	var after: Callable = plan["after"]
	if after.is_valid():
		Game.after_dialog = after


## 这场对话说什么、说完做什么。返回 {"lines": [...], "after": Callable}
func _plan() -> Dictionary:
	var q := _quest_here()
	if not q.is_empty():
		return q
	return _service_plan()


func _quest_here() -> Dictionary:
	for id: String in Quests.DEFS:
		var q: Dictionary = Quests.DEFS[id]
		var state := Game.quest_state(id)
		if state == Quests.Q_READY and _is_turn_in(q):
			return {"lines": Array(q.get("complete", [])), "after": _turn_in.bind(id)}
		if state == Quests.Q_ACTIVE and str(q.get("type", "")) == "talk" and str(q.get("target", "")) == npc_id:
			return {"lines": Array(q.get("complete", [])), "after": _talk_done.bind(id)}
		if state == Quests.Q_NONE and str(q.get("giver", "")) == npc_id and Game.quest_available(id):
			var lines := Array(q.get("intro", []))
			var actions: Array[Callable] = [Game.accept_quest.bind(id)]
			# 任务就是"跟发任务的人说话": 介绍完当场完成
			if str(q.get("type", "")) == "talk" and str(q.get("target", "")) == npc_id:
				lines.append_array(q.get("complete", []))
				actions.append(_talk_done.bind(id))
			return {"lines": lines, "after": _run.bind(actions)}
	return {}


func _is_turn_in(q: Dictionary) -> bool:
	var turn_in := str(q.get("turn_in", ""))
	if turn_in != "":
		return turn_in == npc_id
	# 没写复命人: 做完自动交付; 实在没交付的 (任务类型不是对话) 就算给发任务的人
	return str(q.get("type", "")) != "talk" and str(q.get("giver", "")) == npc_id


func _turn_in(id: String) -> void:
	var res := Game.turn_in_quest(id)
	if bool(res.get("ok", false)) and is_instance_valid(Game.hud):
		Game.hud.show_reward(res)


func _talk_done(id: String) -> void:
	Game.quest_event("talk", npc_id)
	var q: Dictionary = Quests.DEFS.get(id, {})
	if Game.quest_state(id) == Quests.Q_READY and str(q.get("turn_in", "")) == npc_id:
		_turn_in(id)


func _run(actions: Array[Callable]) -> void:
	for a in actions:
		a.call()


func _service_plan() -> Dictionary:
	var svc := service if service != "" else str(SERVICES.get(npc_id, ""))
	var idle := chatter if not chatter.is_empty() else PackedStringArray(IDLE_LINES.get(npc_id, ["……"]))
	var lines: Array = [idle[_child_index % idle.size()]]
	_child_index += 1
	match svc:
		"inn":
			return {"lines": lines, "after": _rest}
		"forge":
			return {"lines": lines, "after": _open_bag}
		"tower":
			return {"lines": lines, "after": _open_tower}
		"arena":
			return {"lines": lines, "after": _open_arena}
	if svc.begins_with("shop:"):
		return {"lines": lines, "after": _open_shop_by_id.bind(svc.trim_prefix("shop:"))}
	return {"lines": lines, "after": Callable()}


func _rest() -> void:
	var need := false
	for m in Game.party:
		if m.hp < Game.max_hp_of(m) or m.mp < Game.max_mp_of(m):
			need = true
	Game.full_restore()
	Game.checkpoint()
	Audio.play_sfx("quest", -6.0)
	if is_instance_valid(Game.hud):
		Game.hud.show_toast("歇了一觉，全队恢复如初（已存档）" if need else "歇了一会儿，精神不错（已存档）")


func _open_bag() -> void:
	if is_instance_valid(Game.hud):
		Game.hud.open_bag("gear")


func _open_tower() -> void:
	if is_instance_valid(Game.hud):
		Game.hud.open_tower()


func _open_arena() -> void:
	if is_instance_valid(Game.hud):
		Game.hud.open_arena()


func _open_shop_by_id(shop_id: String) -> void:
	if is_instance_valid(Game.hud):
		Game.hud.open_shop(Game.shop_title(shop_id), shop_id)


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
	_open_shop_by_id("hunter" if title.contains("猎户") else "smith")


func _dir_of(v: Vector2) -> int:
	if absf(v.x) > absf(v.y):
		return 3 if v.x > 0.0 else 2
	return 0 if v.y > 0.0 else 1


func _set_dir(d: int) -> void:
	# 0 下 / 1 上 保持正面; 2 左 / 3 右 翻转立绘
	if d == 2 or d == 3:
		sprite.flip_h = d == 2
