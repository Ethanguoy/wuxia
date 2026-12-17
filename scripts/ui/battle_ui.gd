class_name BattleUI
extends Control
## 回合制战斗面板：玩家碰到地图上的敌人后弹出 (村中恶徒与荒野野兽共用)。
## - 每个回合按"速度"从高到低依次出招
## - 轮到队友时, 屏幕下方弹出指令条: 普通攻击 / 武技 / 金创药 / 投降
##   (鼠标点按钮, 或数字键 1-4, 或手柄方向键 + A; 选目标时方向键切换、回车确认、Esc 取消)
## - 每回合 30 秒操作时间, 超时自动普通攻击
## - 点别的角色会在底部战报栏显示它的属性
## 角色用立绘 (assets/art/characters/portraits), 面板用像素仙侠皮肤 (UI)。
## 敌人的数值在 scripts/data/bestiary.gd, 队友的数值在 scripts/autoload/game.gd。

signal finished(result: String, info: Dictionary)   ## win / lose / surrender
signal _choice_made               ## 内部: 玩家已经做出选择 (或战斗被打断)

const TURN_TIME := 30.0
const MP_COST := 20              ## 武技消耗的法力
const MP_GAIN := 6               ## 普通攻击回复的法力
const TALISMAN_USES := 1         ## 每场战斗每人能用几次金创药 (存量全队共用)
const TALISMAN_PCT := 0.4        ## 金创药回复的最大生命比例
const ATK_VAR := 0.1             ## 伤害浮动 ±10%
const FOCUS_CHANCE := 0.5        ## 敌人有多大概率集火气血比例最低的队友
const ALLY_SCALE := 0.56         ## 队友立绘 (统一 220 高) 的显示倍率
## 每边最多站几个人: 1-3 人用下面三格固定站位, 4-6 人分前后两排
const MAX_PER_SIDE := 6

## 站位 (640x360 逻辑坐标, 脚底位置): 中间一个靠前, 两边靠后。
## 横向间距 86 > 血条宽度 84, 所以谁的血条也不会压到旁边的人身上。
const ALLY_SLOTS := [Vector2(252, 210), Vector2(166, 234), Vector2(80, 210)]
const ENEMY_SLOTS := [Vector2(368, 210), Vector2(472, 236), Vector2(576, 210)]
const CMD_Y := 268.0             ## 指令条的纵坐标 (前排血条之下, 战报栏之上)
const CMD_SIZE := Vector2(124, 22)


## 场上的一名战斗者 (队友或敌人)
class Fighter extends RefCounted:
	var side := "ally"            ## ally / enemy
	var member: Game.Member       ## 队友对应的队伍成员 (敌人为空)
	var name := ""
	var short := ""               ## 出手顺序里显示的短名
	var art := ""                 ## 立绘名 (assets/art/characters/portraits/<art>.png)
	var scale := 0.56            ## 立绘显示倍率 (立绘统一 220 高)
	var flip := false            ## 敌人左右翻转以示对面
	var level := 1
	var hp := 1
	var max_hp := 1
	var atk := 1
	var mp := 0
	var max_mp := 0
	var spd := 1
	var skill_name := ""
	var skill_kind := "damage"
	var skill_mul := 1.9
	var skill_chance := 0.0       ## 敌人放武技的概率
	var skill_cost := 0
	var items := 1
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


var _fighters: Array[Fighter] = []
var _order: Array[Fighter] = []
var _targets: Array[Fighter] = []
var _target_index := 0
var _actor: Fighter = null
var _enc := {}
var _run_id := 0               ## 每开一场战斗 +1, 用来让上一场残留的协程自行退出
var _round := 0
var _phase := "over"           ## over / busy / await 等玩家重开指令 / menu 指令条 / target 选目标
var _time_left := TURN_TIME
var _pending := ""
var _choice: Dictionary = {}
var _pulse := 0.0

## 战斗里的随机数 (伤害浮动、敌人选目标、是否放武技) 走独立的随机源:
## 音效音高之类的花活再怎么加也不会改变战斗结果, 自检脚本因此稳定可复现。
## rng_seed 非 0 时每场战斗都用这个种子 (自检脚本会设); 平时为 0, 每场战斗重新随机。
static var rng_seed := 0
var rng := RandomNumberGenerator.new()

var _bg: TextureRect
var _field: Control
var _fx: Control
var _title: Label
var _order_box: HBoxContainer
var _timer_label: Label
var _timer_bar: TextureProgressBar
var _log: Label
var _hint: Label
var _info: Label
var _cmd: Control
var _cmd_buttons: Array[Button] = []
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


func is_open() -> bool:
	return visible


## 打开战斗: enc 是 Bestiary 组装好的遭遇 (敌人列表 / 背景 / 奖励)。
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
	_time_left = TURN_TIME
	visible = true
	modulate.a = 0.0
	_bg.texture = _load_tex(str(clean["bg"]), Bestiary.BG_ARENA)
	_clear_field()
	_build_fighters(clean)
	_refresh_all()
	var enemies: Array = clean["enemies"]
	_say("%s  %d 对 %d。" % [str(clean["title"]), _alive_side("ally").size(), enemies.size()])
	_set_hint("按速度先后出招 · 每回合限时 %d 秒 · 数字键 1-4 或手柄选招式" % int(TURN_TIME))
	Audio.play_sfx("encounter", -3.0)
	Audio.play_music("battle")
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
				await _enemy_act(f)
			f.acted = true
			if not _ok(id):
				return
			if _alive_side("enemy").is_empty():
				await _win(id)
				return
			if _alive_side("ally").is_empty():
				await _lose(id)
				return


## 等待玩家为 f 做出选择 (招式 + 目标), 超时自动普通攻击
func _player_turn(f: Fighter, id: int) -> Dictionary:
	_phase = "menu"
	_time_left = TURN_TIME
	_choice = {}
	_refresh_timer()
	_say("第 %d 回合 · 轮到 %s（速度 %d）。" % [_round, f.name, f.spd])
	_open_menu()
	while _choice.is_empty() and _ok(id):
		await _choice_made
	_close_menu()
	_targets.clear()
	_phase = "busy"
	return _choice


func _perform(f: Fighter, c: Dictionary) -> void:
	var kind := str(c.get("kind", "attack"))
	var t: Fighter = c.get("target")
	if t == null or not t.alive:
		t = _fallback_target(f, kind)
	if t == null:
		return
	var auto: bool = c.get("auto", false)
	var prefix := "（超时自动出招）" if auto else ""
	if kind == "attack":
		_say("%s%s挺剑直刺 %s。" % [prefix, f.name, t.name])
		await _lunge(f, t, 1.0)
		Audio.play_sfx("swing", -6.0, randf_range(0.95, 1.1))
		Audio.play_sfx("hit", -3.0, randf_range(0.92, 1.08))
		f.mp = mini(f.max_mp, f.mp + MP_GAIN)
		_damage(t, _roll(f.atk))
	elif kind == "skill":
		f.mp -= MP_COST
		if f.skill_kind == "heal":
			_say("%s%s施展「%s」，为 %s 疗伤。" % [prefix, f.name, f.skill_name, t.name])
			await _hop(f)
			Audio.play_sfx("coin", -8.0)
			_heal(t, _roll(f.atk * f.skill_mul))
		else:
			_say("%s%s使出「%s」！" % [prefix, f.name, f.skill_name])
			await _lunge(f, t, 1.6)
			Audio.play_sfx("swing", -3.0, randf_range(1.15, 1.3))
			Audio.play_sfx("hit", -1.0, randf_range(0.8, 0.9))
			_damage(t, _roll(f.atk * f.skill_mul))
	else:
		f.items -= 1
		Game.items = maxi(0, Game.items - 1)
		Game.items_changed.emit(Game.items)
		_say("%s%s取出「金创药」，%s 服下。" % [prefix, f.name, t.name])
		await _hop(f)
		Audio.play_sfx("coin", -8.0)
		_heal(t, int(round(t.max_hp * TALISMAN_PCT)))
	_refresh_all()
	await _delay(0.45)


## 选好的目标已经倒下 (或没传) 时临时找一个: 治疗 / 用药给自己这边, 其余打对面
func _fallback_target(f: Fighter, kind: String) -> Fighter:
	var own := kind == "talisman" or (kind == "skill" and f.skill_kind == "heal")
	var pool := _alive_side("ally" if own else "enemy")
	if pool.is_empty():
		return null
	return f if (own and pool.has(f)) else pool[0]


## 敌人出招: 一半概率打气血比例最低的队友, 法力够时按概率放武技
func _enemy_act(f: Fighter) -> void:
	var pool := _alive_side("ally")
	if pool.is_empty():
		return
	var t: Fighter = pool[rng.randi() % pool.size()]
	if rng.randf() < FOCUS_CHANCE:
		for a in pool:
			if float(a.hp) / a.max_hp < float(t.hp) / t.max_hp:
				t = a
	var heavy := f.max_mp > 0 and f.skill_name != "" and f.mp >= f.skill_cost and rng.randf() < f.skill_chance
	if heavy:
		f.mp -= f.skill_cost
		_say("%s 使出「%s」，直取 %s！" % [f.name, f.skill_name, t.name])
	else:
		_say("%s 扑向 %s。" % [f.name, t.name])
	await _lunge(f, t, 1.0 if not heavy else 1.5)
	Audio.play_sfx("hit", -4.0, randf_range(0.8, 0.9))
	_damage(t, _roll(f.atk * (f.skill_mul if heavy else 1.0)))
	_refresh_all()
	await _delay(0.5)


func _win(id: int) -> void:
	_phase = "over"
	_show_mark(null)
	# 先把战斗中的气血 / 法力写回队伍, 再结算奖励与调息 (否则会被 _close 里的同步覆盖)
	_sync_members()
	var info := Game.grant_reward(int(_enc.get("exp", 0)), int(_enc.get("coins", 0)))
	Game.rest_after_battle()
	Audio.play_sfx("victory", -2.0)
	var lines: Array[String] = ["全队经验 +%d    铜钱 +%d" % [info["exp"], info["coins"]]]
	for u: String in info["ups"]:
		lines.append(u)
	lines.append("全队调息，回复 %d%% 气血" % int(round(Game.REST_PCT * 100.0)))
	_show_banner("胜  利", lines)
	_say("对手尽数倒地！")
	await _delay(2.4)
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
	if _phase == "await" or _phase == "menu" or _phase == "target":
		_time_left = maxf(0.0, _time_left - delta)
		_refresh_timer()
		if _time_left <= 0.0 and _choice.is_empty():
			_timeout()
	if _mark != null and _mark.visible:
		_mark.position.y = maxf(46.0, _mark_home.y - _mark_h - 32.0) + sin(_pulse * 6.0) * 3.0
	_fx.queue_redraw()


func _timeout() -> void:
	var pool := _alive_side("enemy")
	if pool.is_empty():
		# 对面已经没人了却还在等玩家出招: 不让战斗卡在这儿, 直接收场
		_close("surrender", {})
		return
	_choice = {"kind": "attack", "target": pool[rng.randi() % pool.size()], "auto": true}
	_choice_made.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	# 选目标阶段: 方向键换目标, 回车确认, Esc 取消 (键鼠手柄通用)
	if _phase == "target":
		if _targets.is_empty():
			_back_to_menu()
			return
		if event.is_action_pressed("ui_accept"):
			_commit(_targets[_target_index])
		elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("cancel"):
			_back_to_menu()
		elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up"):
			_cycle_target(-1)
		elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down"):
			_cycle_target(1)
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		if _phase == "menu" or _phase == "await":
			match k.physical_keycode:
				KEY_1:
					_pick("attack")
				KEY_2:
					_pick("skill")
				KEY_3:
					_pick("talisman")
				KEY_4:
					_pick("surrender")
				_:
					if _phase == "await" and event.is_action_pressed("ui_accept"):
						_open_menu()
		return
	if _phase == "await" and event.is_action_pressed("ui_accept"):
		_open_menu()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		if _phase == "target":
			_back_to_menu()
		elif _phase == "menu":
			_close_menu()
			_phase = "await"
		return
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var f := _fighter_at(mb.position)
	if _phase == "target":
		if f != null and _targets.has(f):
			_commit(f)
		else:
			_back_to_menu()
		return
	if _phase != "await" and _phase != "menu":
		return
	if f == null:
		_show_info(null)
		if _phase == "menu":
			_close_menu()
			_phase = "await"
		return
	if f == _actor and f.side == "ally":
		_show_info(null)
		_open_menu()
	else:
		_show_info(f)


## 选中招式: 不需要目标的直接执行, 需要目标的进入选目标状态
func _pick(kind: String) -> void:
	if _phase == "await":
		_open_menu()
	if _phase != "menu" or _actor == null:
		return
	var f := _actor
	if kind == "skill" and f.mp < MP_COST:
		_say("法力不足，使不出武技。先用普通攻击攒法力。")
		return
	if kind == "talisman" and (f.items <= 0 or Game.items <= 0):
		_say("金创药已经用完了。")
		return
	if kind == "surrender":
		_choice = {"kind": "surrender"}
		_choice_made.emit()
		return
	var pool: Array[Fighter] = []
	if kind == "talisman" or (kind == "skill" and f.skill_kind == "heal"):
		pool = _alive_side("ally")
	else:
		pool = _alive_side("enemy")
	if pool.is_empty():
		_say("没有可选的目标。")
		return          # 指令条保持打开, 不会卡死在"什么都没选"的状态
	_close_menu()
	_show_info(null)
	_pending = kind
	if pool.size() == 1:
		_commit(pool[0])
		return
	_targets = pool
	_target_index = 0
	_phase = "target"
	_say("%s：%s 准备出招，点一个目标。" % [f.name, _kind_name(kind)])
	_set_hint("点击发光的目标确认 · 方向键切换 · 回车确认 · Esc / 右键取消")


func _commit(t: Fighter) -> void:
	if t == null:
		return
	_choice = {"kind": _pending, "target": t}
	_targets.clear()
	_choice_made.emit()


func _cycle_target(step: int) -> void:
	if _targets.is_empty():
		return
	_target_index = posmod(_target_index + step, _targets.size())
	_say("%s：%s → %s" % [_actor.name, _kind_name(_pending), _targets[_target_index].name])


func _back_to_menu() -> void:
	_targets.clear()
	if _actor != null:
		_open_menu()
	else:
		_phase = "await"


func _kind_name(kind: String) -> String:
	match kind:
		"attack":
			return "普通攻击"
		"skill":
			return "武技「%s」" % _actor.skill_name
		"talisman":
			return "金创药"
	return kind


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
		m.mp = m.max_mp
		var f := Fighter.new()
		f.side = "ally"
		f.member = m
		f.name = m.name
		f.short = m.name
		f.art = m.id
		f.level = m.level
		f.hp = m.hp
		f.max_hp = m.max_hp
		f.atk = Game.atk_of(m)
		f.mp = m.mp
		f.max_mp = m.max_mp
		f.spd = m.spd
		f.skill_name = m.skill_name
		f.skill_kind = m.skill_kind
		f.skill_mul = m.skill_mul
		f.items = TALISMAN_USES
		f.scale = ALLY_SCALE
		f.home = _slot(ALLY_SLOTS, i, ally_count)
		list.append(f)
	for e in enemy_count:
		var d: Dictionary = enemies[e]
		var f := Fighter.new()
		f.side = "enemy"
		f.name = str(d.get("name", "敌人"))
		f.short = str(d.get("short", f.name))
		f.art = str(d.get("art", Bestiary.FALLBACK_ART))
		f.scale = float(d.get("scale", ALLY_SCALE))
		f.flip = bool(d.get("flip", true))
		f.level = int(d.get("level", 1))
		f.max_hp = maxi(1, int(d.get("max_hp", 1)))
		f.hp = clampi(int(d.get("hp", f.max_hp)), 1, f.max_hp)
		f.atk = maxi(0, int(d.get("atk", 1)))
		f.max_mp = maxi(0, int(d.get("max_mp", 0)))
		f.mp = clampi(int(d.get("mp", f.max_mp)), 0, f.max_mp)
		f.spd = maxi(1, int(d.get("spd", 1)))
		f.skill_name = str(d.get("skill_name", ""))
		f.skill_kind = str(d.get("skill_kind", "damage"))
		f.skill_mul = float(d.get("skill_mul", 1.0))
		f.skill_chance = float(d.get("skill_chance", 0.0))
		f.skill_cost = int(d.get("skill_cost", 0))
		f.home = _slot(ENEMY_SLOTS, e, enemy_count)
		list.append(f)
	# 靠前 (y 大) 的后画, 站在前面的人才会盖住后面的人
	list.sort_custom(func(a: Fighter, b: Fighter) -> bool: return a.home.y < b.home.y)
	for f in list:
		_make_fighter(f)
		_fighters.append(f)


## 第 i 个人的站位: 1-3 人用固定三格; 4-6 人分前后两排 (后排站高一点), 横向按人数均分
static func _slot(slots: Array, i: int, count: int) -> Vector2:
	var a: Vector2 = slots[0]
	var b: Vector2 = slots[slots.size() - 1]
	if count <= slots.size():
		return slots[i]
	var per_row := ceili(float(count) / 2.0)
	var row := floori(float(i) / per_row)
	var in_row := per_row if row == 0 else count - per_row
	var left := minf(a.x, b.x)
	var right := maxf(a.x, b.x)
	var t := 0.5 if in_row <= 1 else float(i % per_row) / float(in_row - 1)
	return Vector2(lerpf(left, right, t), a.y - 14.0 if row == 0 else b.y + 6.0)


## 按速度排序: 速度高的先出招, 相同则队友优先
func _build_order() -> void:
	_order.clear()
	for f in _fighters:
		f.acted = false
		if f.alive:
			_order.append(f)
	_order.sort_custom(func(a: Fighter, b: Fighter) -> bool:
		if a.spd != b.spd:
			return a.spd > b.spd
		return a.side == "ally" and b.side != "ally")


func _alive_side(side: String) -> Array[Fighter]:
	var out: Array[Fighter] = []
	for f in _fighters:
		if f.alive and f.side == side:
			out.append(f)
	return out


func _roll(v: float) -> int:
	return maxi(1, int(round(v * rng.randf_range(1.0 - ATK_VAR, 1.0 + ATK_VAR))))


func _damage(t: Fighter, dmg: int) -> void:
	t.hp = maxi(0, t.hp - dmg)
	_pop_number(t, "-%d" % dmg, Color(0.85, 0.2, 0.15) if t.side == "enemy" else Color(0.75, 0.12, 0.1))
	_flash(t)
	if t.hp <= 0:
		t.alive = false
		Audio.play_sfx("hit", -6.0, 0.6)
		_fall(t)
	_refresh_fighter(t)


func _heal(t: Fighter, amount: int) -> void:
	var before := t.hp
	t.hp = mini(t.max_hp, t.hp + amount)
	_pop_number(t, "+%d" % (t.hp - before), Color(0.15, 0.6, 0.3))
	_refresh_fighter(t)


func _sync_members() -> void:
	for f in _fighters:
		if f.member != null:
			f.member.hp = maxi(1, f.hp) if f.alive else 1
			f.member.mp = f.mp


# =====================================================================
#  表现
# =====================================================================
func _delay(sec: float) -> void:
	await get_tree().create_timer(sec, true).timeout


## 冲到目标面前再退回来
func _lunge(f: Fighter, t: Fighter, power: float) -> void:
	var base := f.root.position
	var to := t.root.position - base
	var reach := maxf(0.0, to.length() - (f.width + t.width) * 0.5 - 14.0)
	var tw := create_tween()
	tw.tween_property(f.root, "position", base + to.normalized() * reach, 0.08 + 0.03 * power)
	tw.tween_property(f.root, "position", base, 0.14)
	await tw.finished


## 原地一跃 (施法 / 用药)
func _hop(f: Fighter) -> void:
	var base := f.root.position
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
			"武力 %d" % f.atk, "速度 %d" % f.spd]
	if f.max_mp > 0:
		parts.append("法力 %d/%d" % [f.mp, f.max_mp])
	if f.skill_name != "":
		parts.append("武技「%s」" % f.skill_name)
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
		f.member.mp = f.mp


func _refresh_order() -> void:
	for c in _order_box.get_children():
		_order_box.remove_child(c)
		c.queue_free()
	for f in _order:
		if not f.alive:
			continue
		var cur := f == _actor
		var chip := UI.chip(f.short, 9, UI.SEAL_RED if cur else UI.INK)
		chip.custom_minimum_size = Vector2(52, 14)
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


## 指令条: 四个招式按钮固定在屏幕下方 (不会盖住任何角色)
func _open_menu() -> void:
	if _actor == null:
		return
	_phase = "menu"
	var f := _actor
	var texts := ["1 普通攻击", "2 武技·%s" % f.skill_name,
			"3 金创药×%d" % Game.items, "4 投降"]
	for i in _cmd_buttons.size():
		var b := _cmd_buttons[i]
		b.text = texts[i]
		b.disabled = (i == 1 and f.mp < MP_COST) or (i == 2 and (f.items <= 0 or Game.items <= 0))
		b.visible = true
	_cmd.visible = true
	_cmd_buttons[0].grab_focus()
	_say("%s 准备出招，选哪一招？" % f.name)
	_set_hint("点按钮，或按 1 2 3 4 · 点别的角色看属性 · 右键 / Esc 收起")


func _close_menu() -> void:
	_cmd.visible = false
	for b in _cmd_buttons:
		b.visible = false
	if get_viewport() != null:
		get_viewport().gui_release_focus()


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

	# 顶栏: 回合牌匾 / 出手顺序 / 倒计时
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
	head.add_theme_constant_override("separation", 6)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(head)
	_title = UI.plaque("第 1 回合", 12)
	head.add_child(_title)
	var sep := UI.label("出手顺序", 10, Color(0.9, 0.86, 0.76))
	head.add_child(sep)
	_order_box = HBoxContainer.new()
	_order_box.add_theme_constant_override("separation", 3)
	_order_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_order_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_order_box)
	_timer_label = UI.label("剩余 30 秒", 12, UI.PAPER)
	head.add_child(_timer_label)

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

	# 指令条
	_cmd = Control.new()
	_cmd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cmd.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cmd.visible = false
	add_child(_cmd)
	var kinds := ["attack", "skill", "talisman", "surrender"]
	var gap := 6.0
	var x0 := (640.0 - (CMD_SIZE.x * kinds.size() + gap * (kinds.size() - 1))) * 0.5
	for i in kinds.size():
		var b := UI.button("", 11, CMD_SIZE)
		b.size = CMD_SIZE
		b.position = Vector2(x0 + i * (CMD_SIZE.x + gap), CMD_Y)
		b.visible = false
		var kind: String = kinds[i]
		b.pressed.connect(func() -> void: _pick(kind))
		_cmd.add_child(b)
		_cmd_buttons.append(b)
	for i in _cmd_buttons.size():
		_cmd_buttons[i].focus_neighbor_left = _cmd_buttons[posmod(i - 1, _cmd_buttons.size())].get_path()
		_cmd_buttons[i].focus_neighbor_right = _cmd_buttons[posmod(i + 1, _cmd_buttons.size())].get_path()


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
	nm.position = Vector2(-nm.size.x * 0.5, -f.height - 20.0)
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
