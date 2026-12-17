class_name BattleUI
extends Control
## 回合制战斗面板（2.0）：玩家碰到地图上的敌人后弹出，村中恶徒、荒野野兽、试炼塔、擂台共用。
## - 每个回合按"速度"从高到低依次出招
## - 轮到队友时屏幕下方弹出指令条：攻击 / 武技 / 丹药 / 防御 / 投降
##   （鼠标点按钮，或数字键；选目标时方向键切换、回车确认、Esc / 右键返回）
## - 每回合限时 30 秒，超时按"自动"出招；右上角可以开自动战斗和二倍速
## - 状态效果（中毒 / 灼烧 / 眩晕 / 鼓舞 / 挫志 / 固守 / 破甲 / 疾风 / 嘲讽 / 护盾 / 回春）见 Skills.STATUS
## - 伤害 = 武力 × 倍率 × 100 / (100 + 防御)，上下浮动 10%，暴击 ×1.5；防御姿态受伤减半
## 数值表：敌人 Bestiary，队友 Game，武技 Skills，丹药 Items。

signal finished(result: String, info: Dictionary)   ## win / lose / surrender
signal _choice_made               ## 内部: 玩家已经做出选择 (或战斗被打断)

const TURN_TIME := 30.0
const MP_GAIN := 6               ## 普通攻击回复的法力
const GUARD_MP := 0.10           ## 防御回复的法力比例
const ATK_VAR := 0.1             ## 伤害浮动 ±10%
const CRIT_MUL := 1.5
const FOCUS_CHANCE := 0.5        ## 敌人有多大概率集火气血比例最低的队友
const TAUNT_CHANCE := 0.75       ## 有嘲讽时敌人单体攻击落在嘲讽者身上的概率
const ALLY_SCALE := 0.56         ## 队友立绘 (统一 220 高) 的显示倍率
const MAX_PER_SIDE := 4
const CMD_Y := 268.0             ## 指令条的纵坐标 (前排血条之下, 战报栏之上)
const CMD_SIZE := Vector2(100, 22)

## 站位 (640x360 逻辑坐标, 脚底位置): 前排三人, 第四人站后排
const ALLY_SLOTS := [Vector2(248, 216), Vector2(160, 238), Vector2(72, 216), Vector2(118, 192)]
const ENEMY_SLOTS := [Vector2(392, 216), Vector2(480, 238), Vector2(568, 216), Vector2(522, 192)]


## 场上的一名战斗者 (队友或敌人)
class Fighter extends RefCounted:
	var side := "ally"            ## ally / enemy
	var member: Game.Member       ## 队友对应的队伍成员 (敌人为空)
	var name := ""
	var short := ""               ## 出手顺序里显示的短名
	var art := ""                 ## 立绘名 (assets/art/characters/portraits/<art>.png)
	var species := ""             ## 敌人的物种 id (任务与悬赏按它计数)
	var boss := false
	var scale := 0.56             ## 立绘显示倍率 (立绘统一 220 高)
	var flip := false             ## 敌人左右翻转以示对面
	var level := 1
	var hp := 1
	var max_hp := 1
	var atk := 1
	var def := 0
	var mp := 0
	var max_mp := 0
	var spd := 1
	var crit := 0                 ## 暴击率 (百分比)
	var skills: Array[Dictionary] = []
	var statuses: Array[Dictionary] = []   ## [{id, turns, power}]
	var shield := 0               ## 护盾还能抵消多少伤害
	var guarding := false         ## 防御姿态: 到自己下次出手前受伤减半
	var alive := true
	var acted := false
	var home := Vector2.ZERO
	var height := 100.0           ## 立绘显示高度
	var width := 60.0             ## 立绘显示宽度
	var root: Node2D
	var sprite: Sprite2D
	var hp_bar: TextureProgressBar
	var mp_bar: TextureProgressBar
	var hp_label: Label
	var name_label: Label
	var status_box: HBoxContainer


var _fighters: Array[Fighter] = []
var _order: Array[Fighter] = []
var _targets: Array[Fighter] = []
var _target_index := 0
var _actor: Fighter = null
var _enc := {}
var _run_id := 0               ## 每开一场战斗 +1, 用来让上一场残留的协程自行退出
var _round := 0
var _phase := "over"           ## over / busy / menu 指令条 / target 选目标
var _time_left := TURN_TIME
var _pending := {}             ## 选目标阶段: 选好目标后要提交的指令
var _pending_level := ""       ## 选目标时按 Esc 回到哪一级 ("" / skill / item)
var _choice := {}
var _pulse := 0.0
var _auto := false             ## 自动战斗
var _speed := false            ## 二倍速
var rng := RandomNumberGenerator.new()
var rng_seed := 0              ## 非 0 时战斗随机数固定 (测试用)

var _bg: TextureRect
var _field: Control
var _fx: Control
var _title: Label
var _order_box: HBoxContainer
var _timer_label: Label
var _timer_bar: TextureProgressBar
var _auto_btn: Button
var _speed_btn: Button
var _log: Label
var _hint: Label
var _info: Label
var _cmd: Control
var _cmd_row: HBoxContainer
var _cmd_options: Array[Dictionary] = []
var _mark: Label
var _mark_home := Vector2.ZERO
var _mark_h := 100.0
var _banner: Control


func _ready() -> void:
	# 战斗期间整个场景树是暂停的, 面板自己必须继续运行
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func is_open() -> bool:
	return visible


## 自动战斗开关 (测试与外部也能调)
func set_auto(on: bool) -> void:
	_auto = on
	_refresh_toggles()


## 打开战斗: enc 是 Bestiary 组装好的遭遇 (敌人列表 / 背景 / 奖励 / 掉落)。
## 数据无效 (没有一个能打的敌人) 或队伍是空的时拒绝打开并返回 false。
func open(enc: Dictionary) -> bool:
	var clean := Bestiary.sanitize_encounter(enc)
	if clean.is_empty() or Game.party.is_empty():
		push_error("[BattleUI] 遭遇数据无效, 战斗不会开始: " + str(enc))
		return false
	if rng_seed != 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	_enc = clean
	_run_id += 1
	_round = 0
	_phase = "busy"
	_actor = null
	_choice = {}
	_pending = {}
	_time_left = TURN_TIME
	visible = true
	modulate.a = 0.0
	Engine.time_scale = 2.0 if _speed else 1.0
	_bg.texture = _load_tex(str(clean["bg"]), Bestiary.BG_ARENA)
	_clear_field()
	_build_fighters(clean)
	_refresh_toggles()
	_refresh_all()
	var enemies: Array = clean["enemies"]
	_say("%s  %d 对 %d。" % [str(clean["title"]), _alive_side("ally").size(), enemies.size()])
	_set_hint("按速度先后出招 · 每回合限时 %d 秒 · 数字键选指令 · A 自动 / F 二倍速" % int(TURN_TIME))
	Audio.play_sfx("encounter", -3.0)
	Audio.play_music(str(clean.get("music", "battle")))
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.3)
	_run_battle(_run_id)
	return true


## 读一张贴图; 主路径没有就退到备用路径, 都没有则返回 null
func _load_tex(path: String, fallback := "") -> Texture2D:
	if path != "" and ResourceLoader.exists(path):
		return load(path)
	if fallback != "" and ResourceLoader.exists(fallback):
		return load(fallback)
	return null


# =====================================================================
#  流程
# =====================================================================
## 这场战斗 (id) 是否还在进行
func _ok(id: int) -> bool:
	return is_inside_tree() and visible and id == _run_id


func _run_battle(id: int) -> void:
	await _delay(0.5)
	if not _ok(id):
		return
	while _ok(id):
		_round += 1
		_build_order()
		for f in _order:
			if not _ok(id):
				return
			if not f.alive:
				continue
			_actor = f
			_refresh_order()
			_show_mark(f)
			f.guarding = false
			if not await _start_turn(f, id):
				# 状态伤害倒了 / 被眩晕: 检查一下是否已经分出胜负
				if not _ok(id):
					return
				if await _check_end(id):
					return
				f.acted = true
				continue
			if f.side == "ally":
				var c := await _player_turn(f, id)
				var kind := str(c.get("kind", "abort"))
				if not _ok(id) or kind == "abort" or kind == "":
					return
				if kind == "surrender":
					_say("%s 抱拳认输，全队退出战圈。" % f.name)
					await _delay(0.7)
					if _ok(id):
						_close("surrender", {})
					return
				await _perform(f, c)
			else:
				await _perform(f, _enemy_choice(f))
			f.acted = true
			if not _ok(id):
				return
			if await _check_end(id):
				return


## 一方全灭就结算; 返回 true 表示战斗已结束
func _check_end(id: int) -> bool:
	if _alive_side("enemy").is_empty():
		await _win(id)
		return true
	if _alive_side("ally").is_empty():
		await _lose(id)
		return true
	return false


## 回合开始: 结算状态 (中毒 / 灼烧 / 回春), 被眩晕就跳过。返回 false = 这回合出不了招
func _start_turn(f: Fighter, id: int) -> bool:
	var dots: Array[Dictionary] = []
	var stunned := false
	for s: Dictionary in f.statuses:
		match str(s["id"]):
			"poison", "burn":
				dots.append(s)
			"regen":
				dots.append(s)
			"stun":
				stunned = true
	for s in dots:
		if not f.alive:
			break
		var power := float(s["power"])
		if str(s["id"]) == "regen":
			_heal(f, maxi(1, int(round(f.max_hp * power))))
		else:
			var name := str(Skills.STATUS[str(s["id"])]["name"])
			_say("%s %s发作，损失气血。" % [f.name, name])
			_damage(f, maxi(1, int(round(f.max_hp * power))), false)
			await _delay(0.35)
			if not _ok(id):
				return false
	_tick_statuses(f)
	if not f.alive:
		return false
	if stunned:
		_say("%s 眩晕未消，动弹不得。" % f.name)
		_pop_number(f, "眩晕", Color(0.8, 0.66, 0.12))
		await _delay(0.5)
		return false
	return true


func _tick_statuses(f: Fighter) -> void:
	var left: Array[Dictionary] = []
	for s: Dictionary in f.statuses:
		s["turns"] = int(s["turns"]) - 1
		if int(s["turns"]) > 0:
			left.append(s)
		elif str(s["id"]) == "shield":
			f.shield = 0
	f.statuses = left
	_refresh_fighter(f)


## 等待玩家为 f 做出选择 (招式 + 目标), 超时按自动出招
func _player_turn(f: Fighter, id: int) -> Dictionary:
	_phase = "await"
	_time_left = TURN_TIME
	_choice = {}
	_refresh_timer()
	if _auto:
		_say("第 %d 回合 · %s 自动出招。" % [_round, f.name])
		await _delay(0.25)
		if not _ok(id):
			return {"kind": "abort"}
		return _auto_choice(f)
	_say("第 %d 回合 · 轮到 %s（速度 %d）。" % [_round, f.name, _eff_spd(f)])
	_open_main()
	while _choice.is_empty() and _ok(id):
		await _choice_made
	_close_menu()
	_targets.clear()
	_phase = "busy"
	return _choice


# =====================================================================
#  出招
# =====================================================================
func _perform(f: Fighter, c: Dictionary) -> void:
	var kind := str(c.get("kind", "attack"))
	var auto: bool = c.get("auto", false)
	var prefix := "（自动）" if auto else ""
	if kind == "guard":
		f.guarding = true
		var gain := int(round(f.max_mp * GUARD_MP))
		f.mp = mini(f.max_mp, f.mp + gain)
		_say("%s%s凝神守御：到下次出手前受伤减半，法力回复 %d。" % [prefix, f.name, gain])
		await _hop(f)
	elif kind == "item":
		await _use_item(f, str(c.get("item", "")), c.get("target") as Fighter, prefix)
	elif kind == "attack":
		var t := _pick_target(c.get("target") as Fighter, "enemy", f)
		if t == null:
			return
		_say("%s%s挺剑直刺 %s。" % [prefix, f.name, t.name])
		await _lunge(f, t, 1.0)
		Audio.play_sfx("swing", -6.0, randf_range(0.95, 1.1))
		Audio.play_sfx("hit", -3.0, randf_range(0.92, 1.08))
		f.mp = mini(f.max_mp, f.mp + MP_GAIN)
		_hit(f, t, 1.0, true)
	else:
		await _cast(f, c.get("skill", {}), c.get("target") as Fighter, prefix)
	_refresh_all()
	await _delay(0.45)


func _cast(f: Fighter, sk: Dictionary, target: Fighter, prefix: String) -> void:
	var cost := int(sk.get("cost", 0))
	f.mp = maxi(0, f.mp - cost)
	var sname := str(sk.get("name", "武技"))
	var stype := str(sk.get("target", "enemy"))
	var skind := str(sk.get("kind", "damage"))
	var mul := float(sk.get("mul", 1.0))
	var targets: Array[Fighter] = []
	match stype:
		"all_enemy":
			targets = _alive_side("enemy")
		"all_ally":
			targets = _alive_side("ally")
		"self":
			targets = [f]
		"dead_ally":
			var d := _pick_target(target, "dead_ally", f)
			if d != null:
				targets = [d]
		_:
			var one := _pick_target(target, "enemy" if stype == "enemy" else "ally", f)
			if one != null:
				targets = [one]
	if targets.is_empty():
		_say("%s 的「%s」没有目标。" % [f.name, sname])
		return
	var names := targets[0].name if targets.size() == 1 else ("%d 个目标" % targets.size())
	match skind:
		"damage":
			_say("%s%s使出「%s」，攻向 %s！" % [prefix, f.name, sname, names])
			if stype == "enemy":
				await _lunge(f, targets[0], 1.6)
				Audio.play_sfx("swing", -3.0, randf_range(1.15, 1.3))
				Audio.play_sfx("hit", -1.0, randf_range(0.8, 0.9))
			else:
				await _hop(f)
				Audio.play_sfx("swing", -3.0, randf_range(1.15, 1.3))
			var total := 0
			var hits := int(sk.get("hits", 1))
			for t in targets:
				for h in hits:
					if not t.alive:
						break
					total += _hit(f, t, mul, bool(sk.get("crit", false)))
				if t.alive:
					_try_status(t, sk.get("status", {}))
			var steal := float(sk.get("lifesteal", 0.0))
			if steal > 0.0 and total > 0 and f.alive:
				_heal(f, maxi(1, int(round(total * steal))))
		"heal":
			_say("%s%s施展「%s」，为 %s 疗伤。" % [prefix, f.name, sname, names])
			await _hop(f)
			Audio.play_sfx("coin", -8.0)
			for t in targets:
				_heal(t, _roll(_eff_atk(f) * mul))
		"mp":
			_say("%s%s施展「%s」，%s 法力回复。" % [prefix, f.name, sname, names])
			await _hop(f)
			for t in targets:
				var before := t.mp
				t.mp = mini(t.max_mp, t.mp + int(round(t.max_mp * mul)))
				_pop_number(t, "法力 +%d" % (t.mp - before), Color(0.2, 0.45, 0.85))
		"revive":
			_say("%s%s施展「%s」，唤起 %s！" % [prefix, f.name, sname, names])
			await _hop(f)
			for t in targets:
				_revive(t, mul)
		_:   # buff / debuff
			_say("%s%s施展「%s」。" % [prefix, f.name, sname])
			await _hop(f)
			for t in targets:
				_try_status(t, sk.get("status", {}))
	_try_status(f, sk.get("status_self", {}))


func _use_item(f: Fighter, id: String, target: Fighter, prefix: String) -> void:
	var u: Dictionary = Items.def(id).get("use", {})
	var ukind := str(u.get("kind", ""))
	var t := _pick_target(target, "dead_ally" if ukind == "revive" else "ally", f)
	if t == null or Game.item_count(id) <= 0:
		_say("%s 的丹药没能用上。" % f.name)
		return
	Game.remove_item(id, 1)
	_say("%s%s取出「%s」，%s 服下。" % [prefix, f.name, Items.name_of(id), t.name])
	await _hop(f)
	Audio.play_sfx("coin", -8.0)
	var pct := float(u.get("pct", 0.0))
	match ukind:
		"heal":
			_heal(t, int(round(t.max_hp * pct)))
		"mp":
			var before := t.mp
			t.mp = mini(t.max_mp, t.mp + int(round(t.max_mp * pct)))
			_pop_number(t, "法力 +%d" % (t.mp - before), Color(0.2, 0.45, 0.85))
		"revive":
			_revive(t, pct)
		"status":
			_try_status(t, u.get("status", {}))
		"cleanse":
			var left: Array[Dictionary] = []
			for s: Dictionary in t.statuses:
				if not bool(Skills.STATUS[str(s["id"])].get("bad", false)):
					left.append(s)
			t.statuses = left
			_pop_number(t, "净化", Color(0.3, 0.7, 0.7))
	_refresh_fighter(t)


## 目标没了 / 没传时临时找一个: 治疗给自己这边, 攻击打对面
func _pick_target(want: Fighter, kind: String, f: Fighter) -> Fighter:
	if want != null:
		if kind == "dead_ally" and not want.alive and want.side == "ally":
			return want
		if kind == "ally" and want.alive and want.side == "ally":
			return want
		if kind == "enemy" and want.alive and want.side == "enemy":
			return want
	match kind:
		"dead_ally":
			for a in _fighters:
				if a.side == "ally" and not a.alive:
					return a
			return null
		"ally":
			var pool := _alive_side("ally")
			if pool.is_empty():
				return null
			return f if pool.has(f) else pool[0]
	var foes := _alive_side("enemy")
	return foes[0] if not foes.is_empty() else null


## 打一下: 返回实际扣掉的气血
func _hit(attacker: Fighter, t: Fighter, mul: float, can_crit: bool) -> int:
	var raw := _eff_atk(attacker) * mul * rng.randf_range(1.0 - ATK_VAR, 1.0 + ATK_VAR)
	var dmg := int(round(raw * 100.0 / (100.0 + _eff_def(t))))
	var crit := can_crit and rng.randi_range(1, 100) <= attacker.crit
	if crit:
		dmg = int(round(dmg * CRIT_MUL))
	if t.guarding:
		dmg = int(round(dmg * 0.5))
	var absorbed := mini(t.shield, dmg)
	t.shield -= absorbed
	dmg -= absorbed
	if absorbed > 0:
		_pop_number(t, "挡下 %d" % absorbed, Color(0.35, 0.55, 0.8))
	_damage(t, dmg, crit)
	return dmg


## 尝试给 t 挂一个状态; 成功返回 true
func _try_status(t: Fighter, st: Dictionary) -> bool:
	if st.is_empty() or not t.alive:
		return false
	var id := str(st.get("id", ""))
	var def: Dictionary = Skills.STATUS.get(id, {})
	if def.is_empty():
		return false
	var chance := float(st.get("chance", 1.0))
	if bool(def.get("bad", false)) and t.boss:
		chance *= Skills.BOSS_RESIST
	if rng.randf() > chance:
		_pop_number(t, "抵抗", Color(0.5, 0.5, 0.5))
		return false
	var turns := int(st.get("turns", 1))
	var power := float(st.get("power", 0.0))
	if id == "shield":
		t.shield += maxi(1, int(round(t.max_hp * power)))
	for s: Dictionary in t.statuses:
		if str(s["id"]) == id:
			s["turns"] = maxi(int(s["turns"]), turns)
			s["power"] = maxf(float(s["power"]), power)
			_pop_number(t, str(def["name"]), def["color"])
			_refresh_fighter(t)
			return true
	t.statuses.append({"id": id, "turns": turns, "power": power})
	_pop_number(t, str(def["name"]), def["color"])
	_refresh_fighter(t)
	return true


# =====================================================================
#  敌方与自动战斗的决策
# =====================================================================
func _enemy_choice(f: Fighter) -> Dictionary:
	var pool := _alive_side("ally")
	if pool.is_empty():
		return {"kind": "attack"}
	# 1) 救人 / 增益优先
	for sk: Dictionary in f.skills:
		if f.mp < int(sk.get("cost", 0)) or rng.randf() > float(sk.get("chance", 0.3)):
			continue
		var skind := str(sk.get("kind", "damage"))
		var stype := str(sk.get("target", "enemy"))
		if skind == "heal" and stype == "ally" and _lowest(pool).hp * 100 < _lowest(pool).max_hp * 55:
			return {"kind": "skill", "skill": sk, "target": _lowest(pool)}
		if skind == "revive":
			var dead := _pick_target(null, "dead_ally", f)
			if dead != null:
				return {"kind": "skill", "skill": sk, "target": dead}
		if skind == "buff" and not _has_status(f, str((sk.get("status", {}) as Dictionary).get("id", ""))):
			return {"kind": "skill", "skill": sk}
	# 2) 攻击: 有嘲讽先打嘲讽的; 一半概率集火最虚的
	var t: Fighter = pool[rng.randi() % pool.size()]
	var taunters: Array[Fighter] = []
	for a in pool:
		if _has_status(a, "taunt"):
			taunters.append(a)
	if not taunters.is_empty() and rng.randf() < TAUNT_CHANCE:
		t = taunters[rng.randi() % taunters.size()]
	elif rng.randf() < FOCUS_CHANCE:
		t = _lowest(pool)
	# 3) 有法力就按概率放武技 (群攻 / 单体 / 减益)
	var usable: Array[Dictionary] = []
	for sk: Dictionary in f.skills:
		if f.mp >= int(sk.get("cost", 0)) and rng.randf() <= float(sk.get("chance", 0.3)):
			usable.append(sk)
	if usable.is_empty():
		return {"kind": "attack", "target": t}
	var sk: Dictionary = usable[rng.randi() % usable.size()]
	return {"kind": "skill", "skill": sk, "target": t}


## 队友自动出招: 复活 → 治疗 → 丹药 → 增益 → 群攻 → 最强单体 → 普攻
func _auto_choice(f: Fighter) -> Dictionary:
	var foes := _alive_side("enemy")
	var friends := _alive_side("ally")
	if foes.is_empty() or friends.is_empty():
		return {"kind": "attack", "auto": true}
	var weak := _lowest(friends)
	for id: String in ["huan_hun"]:
		if Game.item_count(id) > 0:
			var dead := _pick_target(null, "dead_ally", f)
			if dead != null:
				return {"kind": "item", "item": id, "target": dead, "auto": true}
	var heal: Dictionary = {}
	var buff: Dictionary = {}
	var best: Dictionary = {}
	var sweep: Dictionary = {}
	for sk: Dictionary in f.skills:
		if f.mp < int(sk.get("cost", 0)):
			continue
		match str(sk.get("kind", "damage")):
			"heal":
				if heal.is_empty() or float(sk.get("mul", 0.0)) > float(heal.get("mul", 0.0)):
					heal = sk
			"buff":
				if buff.is_empty() and not _has_status(f, str((sk.get("status", {}) as Dictionary).get("id", ""))):
					buff = sk
			"damage":
				if str(sk.get("target", "")) == "all_enemy" and foes.size() >= 3:
					if sweep.is_empty() or float(sk.get("mul", 0.0)) > float(sweep.get("mul", 0.0)):
						sweep = sk
				elif best.is_empty() or float(sk.get("mul", 0.0)) > float(best.get("mul", 0.0)):
					best = sk
	var weak_ratio := float(weak.hp) / float(weak.max_hp)
	if not heal.is_empty() and weak_ratio < 0.45:
		return {"kind": "skill", "skill": heal, "target": weak, "auto": true}
	if weak_ratio < 0.3 and Game.item_count("jin_chuang") > 0:
		return {"kind": "item", "item": "jin_chuang", "target": weak, "auto": true}
	if not buff.is_empty() and f.mp >= int(buff.get("cost", 0)) + 10:
		return {"kind": "skill", "skill": buff, "auto": true}
	if not sweep.is_empty():
		return {"kind": "skill", "skill": sweep, "auto": true}
	var boss_alive := false
	for e in foes:
		boss_alive = boss_alive or e.boss
	if not best.is_empty() and (boss_alive or f.mp * 2 >= f.max_mp):
		return {"kind": "skill", "skill": best, "target": _weakest_foe(foes), "auto": true}
	return {"kind": "attack", "target": _weakest_foe(foes), "auto": true}


func _lowest(pool: Array[Fighter]) -> Fighter:
	var best := pool[0]
	for a in pool:
		if float(a.hp) / float(a.max_hp) < float(best.hp) / float(best.max_hp):
			best = a
	return best


func _weakest_foe(foes: Array[Fighter]) -> Fighter:
	var best := foes[0]
	for e in foes:
		if e.hp < best.hp:
			best = e
	return best


# =====================================================================
#  结算
# =====================================================================
func _win(id: int) -> void:
	_phase = "over"
	_show_mark(null)
	# 先把战斗中的气血 / 法力写回队伍, 再结算奖励与调息 (否则会被 _close 里的同步覆盖)
	_sync_members()
	var kills: Array[String] = []
	for e: Variant in (_enc.get("enemies", []) as Array):
		var sp := str((e as Dictionary).get("species", ""))
		if sp != "":
			kills.append(sp)
	var info := Game.grant_reward(int(_enc.get("exp", 0)), int(_enc.get("coins", 0)), _enc.get("drops", []))
	for sp in kills:
		Game.quest_event("kill", sp)
	Game.rest_after_battle()
	Audio.play_sfx("victory", -2.0)
	var lines: Array[String] = ["全队经验 +%d    铜钱 +%d" % [info["exp"], info["coins"]]]
	for u: String in info["ups"]:
		lines.append(u)
	for d: String in info["drops"]:
		lines.append("获得 " + d)
	lines.append("全队调息，回复 %d%% 气血" % int(round(Game.REST_PCT * 100.0)))
	_show_banner("胜  利", lines)
	_say("对手尽数倒地！")
	await _delay(1.8 + 0.3 * lines.size())
	if _ok(id):
		_close("win", info)


func _lose(id: int) -> void:
	_phase = "over"
	_show_mark(null)
	Audio.play_sfx("defeat", -2.0)
	_say("全队气血耗尽，败下阵来……")
	await _delay(1.1)
	if _ok(id):
		_close("lose", {})


func _close(result: String, info: Dictionary) -> void:
	_phase = "over"
	Engine.time_scale = 1.0
	if result != "win":
		_sync_members()
	Game.party_changed.emit()
	visible = false
	_choice_made.emit()
	finished.emit(result, info)


# =====================================================================
#  输入
# =====================================================================
func _process(delta: float) -> void:
	if not visible:
		return
	_pulse += delta
	if _phase == "menu" or _phase == "target":
		_time_left = maxf(0.0, _time_left - delta)
		_refresh_timer()
		if _time_left <= 0.0 and _choice.is_empty():
			_timeout()
	if _mark != null and _mark.visible:
		_mark.position.y = maxf(46.0, _mark_home.y - _mark_h - 32.0) + sin(_pulse * 6.0) * 3.0
	_fx.queue_redraw()


func _timeout() -> void:
	if _actor == null:
		return
	if _alive_side("enemy").is_empty():
		# 对面已经没人了却还在等玩家出招: 不让战斗卡在这儿, 直接收场
		_close("surrender", {})
		return
	_choice = _auto_choice(_actor)
	_choice["auto"] = true
	_choice_made.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	# 选目标阶段: 方向键换目标, 回车确认, Esc 返回
	if _phase == "target":
		if _targets.is_empty():
			_back()
			return
		if event.is_action_pressed("ui_accept"):
			_commit(_targets[_target_index])
		elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("cancel"):
			_back()
		elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up"):
			_cycle_target(-1)
		elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down"):
			_cycle_target(1)
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.physical_keycode == KEY_A:
		set_auto(not _auto)
		return
	if k.physical_keycode == KEY_F:
		_speed = not _speed
		Engine.time_scale = 2.0 if _speed else 1.0
		_refresh_toggles()
		return
	if _phase != "menu":
		return
	var n := -1
	match k.physical_keycode:
		KEY_1: n = 0
		KEY_2: n = 1
		KEY_3: n = 2
		KEY_4: n = 3
		KEY_5: n = 4
		KEY_6: n = 5
	if n >= 0 and n < _cmd_options.size():
		_press_option(n)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		if _phase == "target":
			_back()
		return
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var f := _fighter_at(mb.position)
	if _phase == "target":
		if f != null and _targets.has(f):
			_commit(f)
		else:
			_back()
		return
	if f != null and not (f == _actor and _phase == "menu"):
		_show_info(f)
	else:
		_show_info(null)


# ---------------------------------------------------------------------
#  指令条
# ---------------------------------------------------------------------
func _open_main() -> void:
	if _actor == null:
		return
	_phase = "menu"
	var f := _actor
	_set_cmd([
		{"label": "1 攻击", "desc": "普通攻击，回复 %d 点法力" % MP_GAIN, "call": _pick.bind("attack")},
		{"label": "2 武技", "desc": "消耗法力施展武技", "call": _pick.bind("skill"), "off": f.skills.is_empty()},
		{"label": "3 丹药", "desc": "服用背包里的丹药", "call": _pick.bind("item")},
		{"label": "4 防御", "desc": "到下次出手前受伤减半，并回复一成法力", "call": _pick.bind("guard")},
		{"label": "5 投降", "desc": "认输，全队退出战圈", "call": _pick.bind("surrender")},
	])
	_say("%s 准备出招，选哪一招？" % f.name)
	_set_hint("点按钮，或按数字键 · 点别的角色看属性 · A 自动 / F 二倍速")


func _open_skills() -> void:
	var f := _actor
	var opts: Array[Dictionary] = []
	for sk: Dictionary in f.skills:
		var cost := int(sk.get("cost", 0))
		opts.append({"label": "%d %s" % [opts.size() + 1, str(sk.get("name", ""))],
				"desc": "%s（耗蓝 %d）%s" % [str(sk.get("desc", "")), cost, " · 法力不足" if f.mp < cost else ""],
				"call": _choose_skill.bind(sk), "off": f.mp < cost})
	opts.append({"label": "返回", "desc": "回到上一层", "call": _open_main})
	_phase = "menu"
	_set_cmd(opts)
	_say("%s：选一招武技。" % f.name)


func _open_items() -> void:
	var opts: Array[Dictionary] = []
	for id: String in Game.inv:
		if Items.type_of(id) != "consumable" or Game.item_count(id) <= 0:
			continue
		opts.append({"label": "%d %s×%d" % [opts.size() + 1, Items.name_of(id), Game.item_count(id)],
				"desc": str(Items.def(id).get("desc", "")), "call": _choose_item.bind(id)})
	opts.append({"label": "返回", "desc": "回到上一层", "call": _open_main})
	_phase = "menu"
	_set_cmd(opts)
	_say("用哪一样丹药？")


func _set_cmd(options: Array[Dictionary]) -> void:
	_cmd_options = options
	for c in _cmd_row.get_children():
		_cmd_row.remove_child(c)
		c.queue_free()
	var n := options.size()
	_cmd_row.position = Vector2((640.0 - (CMD_SIZE.x * n + 6.0 * (n - 1))) * 0.5, CMD_Y)
	var first: Button = null
	for i in n:
		var o := options[i]
		var b := UI.button(str(o["label"]), 11, CMD_SIZE)
		b.size = CMD_SIZE
		b.disabled = bool(o.get("off", false))
		var desc := str(o.get("desc", ""))
		b.pressed.connect(_press_option.bind(i))
		b.focus_entered.connect(_set_hint.bind(desc))
		b.mouse_entered.connect(_set_hint.bind(desc))
		_cmd_row.add_child(b)
		if first == null and not b.disabled:
			first = b
	if first != null:
		first.grab_focus.call_deferred()
	_cmd.visible = true


func _press_option(i: int) -> void:
	if _phase != "menu" or i < 0 or i >= _cmd_options.size():
		return
	if bool(_cmd_options[i].get("off", false)):
		_say("现在用不了这一招。")
		return
	var call: Callable = _cmd_options[i]["call"]
	if call.is_valid():
		call.call()


func _close_menu() -> void:
	_cmd.visible = false
	_cmd_options = []
	if get_viewport() != null:
		get_viewport().gui_release_focus()


## 选中招式: 不需要目标的直接执行, 需要目标的进入选目标状态
func _pick(kind: String) -> void:
	if _phase != "menu" or _actor == null:
		return
	match kind:
		"attack":
			_begin_target(_alive_side("enemy"), {"kind": "attack"}, "")
		"skill":
			if _actor.skills.is_empty():
				_say("%s 还没学会武技。" % _actor.name)
			else:
				_open_skills()
		"item":
			_open_items()
		"guard":
			_commit_choice({"kind": "guard"})
		"surrender":
			_commit_choice({"kind": "surrender"})


func _choose_skill(sk: Dictionary) -> void:
	if _phase != "menu":
		return
	var stype := str(sk.get("target", "enemy"))
	var pool: Array[Fighter] = []
	match stype:
		"enemy":
			pool = _alive_side("enemy")
		"all_enemy":
			_commit_choice({"kind": "skill", "skill": sk})
			return
		"ally":
			pool = _alive_side("ally")
		"all_ally", "self":
			_commit_choice({"kind": "skill", "skill": sk})
			return
		"dead_ally":
			for a in _fighters:
				if a.side == "ally" and not a.alive:
					pool.append(a)
			if pool.is_empty():
				_say("没有倒下的同伴。")
				return
	_begin_target(pool, {"kind": "skill", "skill": sk}, "skill")


func _choose_item(id: String) -> void:
	if _phase != "menu":
		return
	var pool := _alive_side("ally")
	if str(Items.def(id).get("use", {}).get("kind", "")) == "revive":
		pool = []
		for a in _fighters:
			if a.side == "ally" and not a.alive:
				pool.append(a)
		if pool.is_empty():
			_say("没有倒下的同伴。")
			return
	_begin_target(pool, {"kind": "item", "item": id}, "item")


func _begin_target(pool: Array[Fighter], choice: Dictionary, level: String) -> void:
	if pool.is_empty():
		_say("没有可选的目标。")
		return          # 指令条保持打开, 不会卡死在"什么都没选"的状态
	_pending = choice
	_pending_level = level
	_show_info(null)
	if pool.size() == 1:
		_commit(pool[0])
		return
	_close_menu()
	_targets = pool
	_target_index = 0
	_phase = "target"
	var what := _pending_text(choice)
	_say("%s：%s，点一个目标。" % [_actor.name, what])
	_set_hint("点击发光的目标确认 · 方向键切换 · 回车确认 · Esc / 右键返回")


func _pending_text(c: Dictionary) -> String:
	match str(c.get("kind", "")):
		"attack":
			return "普通攻击"
		"skill":
			return "「%s」" % str((c.get("skill", {}) as Dictionary).get("name", "武技"))
		"item":
			return Items.name_of(str(c.get("item", "")))
	return ""


func _commit(t: Fighter) -> void:
	if t == null:
		return
	_pending["target"] = t
	_commit_choice(_pending)


func _commit_choice(c: Dictionary) -> void:
	_choice = c
	_pending = {}
	_targets.clear()
	_choice_made.emit()


func _cycle_target(step: int) -> void:
	if _targets.is_empty():
		return
	_target_index = posmod(_target_index + step, _targets.size())
	_say("%s：%s → %s" % [_actor.name, _pending_text(_pending), _targets[_target_index].name])


## 选目标时返回上一层
func _back() -> void:
	_targets.clear()
	_pending = {}
	match _pending_level:
		"skill":
			_open_skills()
		"item":
			_open_items()
		_:
			_open_main()


# =====================================================================
#  战斗者与数值
# =====================================================================
func _build_fighters(enc: Dictionary) -> void:
	var list: Array[Fighter] = []
	var allies: Array = Game.party
	var enemies: Array = enc.get("enemies", [])
	var ally_count := mini(allies.size(), MAX_PER_SIDE)
	var enemy_count := mini(enemies.size(), MAX_PER_SIDE)
	if allies.size() > MAX_PER_SIDE or enemies.size() > MAX_PER_SIDE:
		push_warning("[BattleUI] 一边最多站 %d 人, 多出来的不会上场" % MAX_PER_SIDE)
	for i in ally_count:
		var m: Game.Member = allies[i]
		var f := Fighter.new()
		f.side = "ally"
		f.member = m
		f.name = m.name
		f.short = m.name
		f.art = m.id
		f.level = m.level
		f.hp = clampi(m.hp, 1, Game.max_hp_of(m))
		f.max_hp = Game.max_hp_of(m)
		f.atk = Game.atk_of(m)
		f.def = Game.def_of(m)
		f.mp = clampi(m.mp, 0, Game.max_mp_of(m))
		f.max_mp = Game.max_mp_of(m)
		f.spd = Game.spd_of(m)
		f.crit = Game.crit_of(m)
		f.skills = Game.skills_of(m)
		f.scale = ALLY_SCALE
		f.home = ALLY_SLOTS[i]
		list.append(f)
	for e in enemy_count:
		var d: Dictionary = enemies[e]
		var f := Fighter.new()
		f.side = "enemy"
		f.name = str(d.get("name", "敌人"))
		f.short = str(d.get("short", f.name))
		f.art = str(d.get("art", Bestiary.FALLBACK_ART))
		f.species = str(d.get("species", ""))
		f.boss = bool(d.get("boss", false))
		f.scale = float(d.get("scale", ALLY_SCALE))
		f.flip = bool(d.get("flip", true))
		f.level = int(d.get("level", 1))
		f.max_hp = maxi(1, int(d.get("max_hp", 1)))
		f.hp = clampi(int(d.get("hp", f.max_hp)), 1, f.max_hp)
		f.atk = maxi(0, int(d.get("atk", 1)))
		f.def = maxi(0, int(d.get("def", 0)))
		f.max_mp = maxi(0, int(d.get("max_mp", 0)))
		f.mp = clampi(int(d.get("mp", f.max_mp)), 0, f.max_mp)
		f.spd = maxi(1, int(d.get("spd", 1)))
		for sk: Variant in (d.get("skills", []) as Array):
			if typeof(sk) == TYPE_DICTIONARY:
				f.skills.append(Skills.sanitize(sk))
		f.home = ENEMY_SLOTS[e]
		list.append(f)
	# 靠前 (y 大) 的后画, 站在前面的人才会盖住后面的人
	list.sort_custom(func(a: Fighter, b: Fighter) -> bool: return a.home.y < b.home.y)
	for f in list:
		_make_fighter(f)
		_fighters.append(f)


## 按速度排序: 速度高的先出招, 相同则队友优先
func _build_order() -> void:
	_order.clear()
	for f in _fighters:
		f.acted = false
		if f.alive:
			_order.append(f)
	_order.sort_custom(func(a: Fighter, b: Fighter) -> bool:
		var sa := _eff_spd(a)
		var sb := _eff_spd(b)
		if sa != sb:
			return sa > sb
		return a.side == "ally" and b.side != "ally")


func _alive_side(side: String) -> Array[Fighter]:
	var out: Array[Fighter] = []
	for f in _fighters:
		if f.alive and f.side == side:
			out.append(f)
	return out


func _roll(v: float) -> int:
	return maxi(1, int(round(v * rng.randf_range(1.0 - ATK_VAR, 1.0 + ATK_VAR))))


func _has_status(f: Fighter, id: String) -> bool:
	if id == "":
		return false
	for s: Dictionary in f.statuses:
		if str(s["id"]) == id:
			return true
	return false


func _eff_atk(f: Fighter) -> float:
	var v := float(f.atk)
	for s: Dictionary in f.statuses:
		match str(s["id"]):
			"atk_up":
				v *= 1.0 + float(s["power"])
			"atk_down":
				v *= maxf(0.2, 1.0 - float(s["power"]))
	return maxf(1.0, v)


func _eff_def(f: Fighter) -> float:
	var v := float(f.def)
	for s: Dictionary in f.statuses:
		match str(s["id"]):
			"def_up":
				v *= 1.0 + float(s["power"])
			"def_down":
				v *= maxf(0.2, 1.0 - float(s["power"]))
	return maxf(0.0, v)


func _eff_spd(f: Fighter) -> int:
	var v := float(f.spd)
	for s: Dictionary in f.statuses:
		if str(s["id"]) == "spd_up":
			v *= 1.0 + float(s["power"])
	return maxi(1, int(round(v)))


func _damage(t: Fighter, dmg: int, crit: bool) -> void:
	t.hp = maxi(0, t.hp - dmg)
	_pop_number(t, ("暴击 -%d" if crit else "-%d") % dmg, Color(0.85, 0.2, 0.15) if t.side == "enemy" else Color(0.75, 0.12, 0.1))
	_flash(t)
	if t.hp <= 0:
		t.alive = false
		t.statuses.clear()
		t.shield = 0
		t.guarding = false
		Audio.play_sfx("hit", -6.0, 0.6)
		_fall(t)
	_refresh_fighter(t)


func _heal(t: Fighter, amount: int) -> void:
	var before := t.hp
	t.hp = mini(t.max_hp, t.hp + maxi(0, amount))
	_pop_number(t, "+%d" % (t.hp - before), Color(0.15, 0.6, 0.3))
	_refresh_fighter(t)


func _revive(t: Fighter, pct: float) -> void:
	if t.alive:
		return
	t.alive = true
	t.statuses.clear()
	t.hp = clampi(int(round(t.max_hp * pct)), 1, t.max_hp)
	t.root.position = t.home
	var tw := create_tween().set_parallel(true)
	tw.tween_property(t.sprite, "rotation", 0.0, 0.2)
	tw.tween_property(t.sprite, "modulate", Color.WHITE, 0.2)
	t.name_label.modulate.a = 1.0
	t.hp_bar.modulate.a = 1.0
	_pop_number(t, "苏醒", Color(0.2, 0.6, 0.4))
	_refresh_fighter(t)


func _sync_members() -> void:
	for f in _fighters:
		if f.member != null:
			f.member.hp = maxi(1, f.hp)
			f.member.mp = clampi(f.mp, 0, f.max_mp)


# =====================================================================
#  表现
# =====================================================================
func _delay(sec: float) -> void:
	await get_tree().create_timer(sec, true).timeout


## 冲到目标面前再退回来
func _lunge(f: Fighter, t: Fighter, power: float) -> void:
	var base := f.home
	var to := t.root.position - base
	var reach := maxf(0.0, to.length() - (f.width + t.width) * 0.5 - 14.0)
	var tw := create_tween()
	tw.tween_property(f.root, "position", base + to.normalized() * reach, 0.08 + 0.03 * power)
	tw.tween_property(f.root, "position", base, 0.14)
	await tw.finished


## 原地一跃 (施法 / 用药)
func _hop(f: Fighter) -> void:
	var base := f.home
	var tw := create_tween()
	tw.tween_property(f.root, "position", base + Vector2(0, -10), 0.09)
	tw.tween_property(f.root, "position", base, 0.12)
	await tw.finished


func _flash(t: Fighter) -> void:
	t.sprite.modulate = Color(1.0, 0.45, 0.4)
	var tw := create_tween()
	tw.tween_interval(0.14)
	tw.tween_callback(func() -> void:
		if is_instance_valid(t.sprite):
			t.sprite.modulate = Color.WHITE)


func _fall(t: Fighter) -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(t.sprite, "rotation", PI * 0.5 * (1.0 if t.side == "ally" else -1.0), 0.25)
	tw.tween_property(t.sprite, "modulate", Color(0.45, 0.42, 0.42, 0.5), 0.25)
	if t.name_label != null:
		t.name_label.modulate.a = 0.4
	if t.hp_bar != null:
		t.hp_bar.modulate.a = 0.4
	_refresh_status(t)


func _pop_number(t: Fighter, text: String, color: Color) -> void:
	var l := UI.label(text, 15, color, true, true)
	l.add_theme_color_override("font_shadow_color", Color(1, 1, 1, 0.8))
	_field.add_child(l)
	l.position = t.home + Vector2(-18, -t.height - 14.0)
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 18.0, 0.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.25)
	tw.chain().tween_callback(l.queue_free)


func _say(text: String) -> void:
	_log.text = text


func _set_hint(text: String) -> void:
	_hint.text = text


## 底部战报栏里显示某个角色的属性 (f 为空则清空)
func _show_info(f: Fighter) -> void:
	if f == null:
		_info.text = ""
		return
	var parts: Array[String] = ["【%s Lv.%d】" % [f.name, f.level], "生命 %d/%d" % [f.hp, f.max_hp],
			"武力 %d" % int(round(_eff_atk(f))), "防御 %d" % int(round(_eff_def(f))), "速度 %d" % _eff_spd(f)]
	if f.max_mp > 0:
		parts.append("法力 %d/%d" % [f.mp, f.max_mp])
	for s: Dictionary in f.statuses:
		parts.append("%s(%d)" % [str(Skills.STATUS[str(s["id"])]["name"]), int(s["turns"])])
	if f.shield > 0:
		parts.append("护盾 %d" % f.shield)
	_info.text = "  ".join(parts)


func _show_mark(f: Fighter) -> void:
	if f == null or not f.alive:
		_mark.visible = false
		return
	_mark.visible = true
	_mark_home = f.home
	_mark_h = f.height
	_mark.position = Vector2(f.home.x - 8, maxf(46.0, f.home.y - f.height - 32.0))


# =====================================================================
#  界面刷新
# =====================================================================
func _refresh_all() -> void:
	for f in _fighters:
		_refresh_fighter(f)
	_refresh_order()
	_refresh_timer()
	if _actor != null and _actor.alive:
		_show_mark(_actor)


func _refresh_fighter(f: Fighter) -> void:
	f.hp_bar.max_value = f.max_hp
	f.hp_bar.value = f.hp
	f.hp_label.text = str(f.hp)
	if f.mp_bar != null:
		f.mp_bar.max_value = f.max_mp
		f.mp_bar.value = f.mp
	if f.member != null:
		f.member.hp = maxi(1, f.hp)
		f.member.mp = clampi(f.mp, 0, f.max_mp)
	_refresh_status(f)


func _refresh_status(f: Fighter) -> void:
	if f.status_box == null:
		return
	for c in f.status_box.get_children():
		f.status_box.remove_child(c)
		c.queue_free()
	if not f.alive:
		return
	for s: Dictionary in f.statuses:
		var def: Dictionary = Skills.STATUS[str(s["id"])]
		var chip := UI.label(str(def["glyph"]), 9, def["color"], true, true)
		chip.add_theme_color_override("font_shadow_color", Color(1, 1, 1, 0.9))
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		f.status_box.add_child(chip)
	if f.guarding:
		var g := UI.label("守", 9, Color(0.2, 0.4, 0.75), true, true)
		g.add_theme_color_override("font_shadow_color", Color(1, 1, 1, 0.9))
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		f.status_box.add_child(g)


func _refresh_order() -> void:
	for c in _order_box.get_children():
		_order_box.remove_child(c)
		c.queue_free()
	for f in _order:
		if not f.alive:
			continue
		var cur := f == _actor
		var chip := UI.chip(f.short, 9, UI.SEAL_RED if cur else UI.INK)
		chip.custom_minimum_size = Vector2(42, 14)
		chip.clip_text = true
		chip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if f.side == "enemy":
			chip.add_theme_stylebox_override("normal", UI.parchment(4, Color(0.9, 0.82, 0.78)))
		if f.acted and not cur:
			chip.modulate.a = 0.45
		_order_box.add_child(chip)
	_title.text = "第 %d 回合" % maxi(1, _round)


func _refresh_timer() -> void:
	var left := int(ceil(_time_left))
	_timer_label.text = "剩余 %d 秒" % left
	_timer_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5) if left <= 5 else UI.PAPER)
	_timer_bar.max_value = TURN_TIME
	_timer_bar.value = _time_left


func _refresh_toggles() -> void:
	if _auto_btn != null:
		_auto_btn.text = "自动：开" if _auto else "自动：关"
		_auto_btn.modulate = Color(1.0, 0.92, 0.6) if _auto else Color(0.8, 0.8, 0.8)
	if _speed_btn != null:
		_speed_btn.text = "速度 ×2" if _speed else "速度 ×1"
		_speed_btn.modulate = Color(1.0, 0.92, 0.6) if _speed else Color(0.8, 0.8, 0.8)


func _show_banner(title: String, lines: Array[String]) -> void:
	if is_instance_valid(_banner):
		_banner.queue_free()
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.parchment(16))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	col.add_child(UI.plaque(title, 30))
	for l in lines:
		var lab := UI.label(l, 12, UI.INK)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(lab)
	_field.add_child(center)
	_banner = center
	center.modulate.a = 0.0
	var tw := center.create_tween()
	tw.tween_property(center, "modulate:a", 1.0, 0.3)


func _clear_field() -> void:
	for c in _field.get_children():
		c.queue_free()
	_fighters.clear()
	_order.clear()
	_targets.clear()
	_banner = null
	_mark.visible = false
	_close_menu()
	_info.text = ""


func _fighter_at(pos: Vector2) -> Fighter:
	var best: Fighter = null
	var best_d := INF
	for f in _fighters:
		var r := Rect2(f.home + Vector2(-f.width * 0.5, -f.height), Vector2(f.width, f.height + 10.0))
		if r.has_point(pos) and f.home.distance_squared_to(pos) < best_d:
			best = f
			best_d = f.home.distance_squared_to(pos)
	return best


## 画脚下的光圈: 当前出招者 (金)、可选目标 (红 / 绿), 键盘选中的目标再加一个箭头
func _on_fx_draw() -> void:
	if _actor != null and _actor.alive and _phase != "over":
		_ellipse(_actor.home, maxf(30.0, _actor.width * 0.42), Color(1.0, 0.86, 0.45, 0.9), 2.0)
	if _phase == "target":
		var a := 0.55 + 0.35 * sin(_pulse * 7.0)
		for i in _targets.size():
			var t := _targets[i]
			if not t.alive:
				continue
			var col := Color(1.0, 0.4, 0.35, a) if t.side == "enemy" else Color(0.5, 1.0, 0.6, a)
			var rx := maxf(32.0, t.width * 0.46)
			_ellipse(t.home, rx, col, 3.0 if i == _target_index else 1.5)
			if i == _target_index:
				var tip := t.home + Vector2(0, -t.height - 26.0)
				_fx.draw_colored_polygon(PackedVector2Array([tip + Vector2(-7, -10), tip + Vector2(7, -10), tip]),
						Color(1.0, 0.92, 0.6, 0.95))


func _ellipse(center: Vector2, rx: float, color: Color, width: float) -> void:
	_fx.draw_set_transform(center, 0.0, Vector2(1.0, 0.36))
	_fx.draw_arc(Vector2.ZERO, rx, 0.0, TAU, 32, color, width)
	_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# =====================================================================
#  搭建
# =====================================================================
func _build() -> void:
	_bg = TextureRect.new()
	_bg.texture = _load_tex(Bestiary.BG_ARENA)
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_bg)

	# 上下压暗, 让顶栏和战报更清楚
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.2, 0.72, 1.0])
	grad.colors = PackedColorArray([Color(0, 0, 0, 0.6), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.55)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 8
	gt.height = 360
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var shade := TextureRect.new()
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	_field = Control.new()
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_field)

	_fx = Control.new()
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx.draw.connect(_on_fx_draw)
	add_child(_fx)

	# 顶栏: 回合牌匾 / 出手顺序 / 自动与倍速 / 倒计时
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", UI.panel(Color(0.06, 0.06, 0.08, 0.7), Color(0.78, 0.66, 0.42, 0.6), 0, 1, 4))
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 0
	top.offset_right = 0
	top.offset_top = 0
	top.offset_bottom = 32
	add_child(top)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(head)
	_title = UI.plaque("第 1 回合", 12)
	head.add_child(_title)
	head.add_child(UI.label("出手顺序", 10, Color(0.9, 0.86, 0.76)))
	_order_box = HBoxContainer.new()
	_order_box.add_theme_constant_override("separation", 3)
	_order_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_order_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_order_box)
	_auto_btn = UI.button("自动：关", 10, Vector2(62, 18))
	_auto_btn.focus_mode = Control.FOCUS_NONE
	_auto_btn.pressed.connect(func() -> void: set_auto(not _auto))
	head.add_child(_auto_btn)
	_speed_btn = UI.button("速度 ×1", 10, Vector2(58, 18))
	_speed_btn.focus_mode = Control.FOCUS_NONE
	_speed_btn.pressed.connect(func() -> void:
		_speed = not _speed
		Engine.time_scale = 2.0 if _speed else 1.0
		_refresh_toggles())
	head.add_child(_speed_btn)
	# 倒计时放在倒计时条上 (顶栏站满 8 个人时放不下)
	_timer_label = UI.label("剩余 30 秒", 9, UI.PAPER, false, true)
	_timer_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_timer_label.offset_left = -84
	_timer_label.offset_right = -10
	_timer_label.offset_top = 32
	_timer_label.offset_bottom = 46
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_timer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_timer_label)

	# 回合倒计时条 (经验条贴图当金色填充)
	_timer_bar = UI.bar("exp", Vector2(624, 10))
	_timer_bar.position = Vector2(8, 34)
	add_child(_timer_bar)

	# 底部战报 (羊皮纸): 战报 / 操作提示 / 角色属性
	var bottom := PanelContainer.new()
	bottom.add_theme_stylebox_override("panel", UI.parchment(7))
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 8
	bottom.offset_right = -8
	bottom.offset_top = -62
	bottom.offset_bottom = -6
	add_child(bottom)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(col)
	_log = UI.label("", 13, UI.INK)
	_log.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_log)
	_hint = UI.label("", 10, UI.INK_SOFT)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_hint)
	_info = UI.label("", 11, UI.TEAL)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_info)

	# 出招标记
	_mark = UI.label("▼", 14, UI.SEAL_RED, false, true)
	_mark.add_theme_color_override("font_shadow_color", Color(1, 1, 1, 0.8))
	_mark.visible = false
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark_home = Vector2.ZERO
	add_child(_mark)

	# 指令条 (按钮在出招时按当前选项重建)
	_cmd = Control.new()
	_cmd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cmd.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cmd.visible = false
	add_child(_cmd)
	_cmd_row = HBoxContainer.new()
	_cmd_row.add_theme_constant_override("separation", 6)
	_cmd_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cmd.add_child(_cmd_row)


## 立绘小人: 脚底站在 home 上
func _make_fighter(f: Fighter) -> void:
	var root := Node2D.new()
	root.position = f.home
	_field.add_child(root)
	f.root = root

	var tex := _load_tex(Game.art(f.art, "portrait"), Game.art(Bestiary.FALLBACK_ART, "portrait"))
	var scale := f.scale
	if tex == null:
		push_error("[BattleUI] 找不到立绘: " + f.art)
		f.height = 100.0 * scale
		f.width = 60.0 * scale
	else:
		f.height = tex.get_height() * scale
		f.width = tex.get_width() * scale

	var shadow := Sprite2D.new()
	shadow.texture = load("res://assets/art/fx/shadow.png")
	shadow.scale = Vector2(clampf(f.width / 44.0, 1.4, 3.4), 1.5)
	shadow.position = Vector2(0, -1)
	root.add_child(shadow)

	# 立绘背后垫一层深色剪影: 浅色立绘 (雪狼、冰猿) 在浅色背景上也能分得清
	if tex != null:
		var halo := Sprite2D.new()
		halo.texture = tex
		halo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		halo.scale = Vector2(scale * 1.05, scale * 1.05)
		halo.flip_h = f.flip
		halo.modulate = Color(0.05, 0.04, 0.03, 0.4)
		halo.position = Vector2(3, -f.height * 0.5 + 2)
		root.add_child(halo)

	var s := Sprite2D.new()
	s.texture = tex
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	s.scale = Vector2(scale, scale)
	s.flip_h = f.flip
	s.position = Vector2(0, -f.height * 0.5)
	root.add_child(s)
	f.sprite = s

	# 头顶名字 (羊皮纸小牌)
	var nm := UI.chip(f.name, 10, UI.SEAL_RED if f.side == "enemy" else UI.INK)
	nm.reset_size()
	# 个头特别高的 (头目) 名字牌别顶进顶栏
	nm.position = Vector2(-nm.size.x * 0.5, maxf(-f.height - 20.0, 50.0 - f.home.y))
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(nm)
	f.name_label = nm

	# 脚下气血 / 法力
	f.hp_bar = UI.bar("hp", Vector2(64, 10))
	f.hp_bar.position = Vector2(-44, 6)
	root.add_child(f.hp_bar)
	f.hp_label = UI.label(str(f.hp), 9, UI.PAPER, false, true)
	f.hp_label.position = Vector2(23, 5)
	f.hp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(f.hp_label)
	if f.max_mp > 0:
		f.mp_bar = UI.bar("mp", Vector2(64, 10))
		f.mp_bar.position = Vector2(-44, 19)
		root.add_child(f.mp_bar)
	# 状态图标 (血条下面)
	f.status_box = HBoxContainer.new()
	f.status_box.add_theme_constant_override("separation", 2)
	f.status_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f.status_box.position = Vector2(-44, 32 if f.max_mp > 0 else 19)
	root.add_child(f.status_box)
