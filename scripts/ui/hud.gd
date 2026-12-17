class_name Hud
extends CanvasLayer
## 地图 HUD（像素仙侠皮肤）：主线目标与方向箭头、右下角队伍头像与气血 / 法力条、底部居中的功能选项条、
## 铜钱与金创药、交互提示、对话框、队伍面板、暂停菜单、战斗面板、商店、确认框、力竭面板。
## 面板 / 按钮 / 血条 / 头像框的样式都来自 scripts/ui/ui.gd (UI)。


## 任务方向箭头: 目标在画面内时悬在目标头顶, 在画面外时贴在屏幕边缘指向它
class QuestArrow extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(18, 14)
		size = Vector2(18, 14)
		pivot_offset = Vector2(9, 7)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_colored_polygon(PackedVector2Array([Vector2(17, 7), Vector2(2, 1), Vector2(6, 7), Vector2(2, 13)]),
				Color(0.96, 0.78, 0.36))
		draw_polyline(PackedVector2Array([Vector2(17, 7), Vector2(2, 1), Vector2(6, 7), Vector2(2, 13), Vector2(17, 7)]),
				Color(0.27, 0.18, 0.13), 1.2)


## 功能选项条上的小图标: 用字符画逐像素画出来 (# 墨色, o 点缀色), 1 格 = 1 像素, 放大后和像素 UI 皮肤一样锐利
class PixelIcon extends Control:
	var _rows: PackedStringArray
	var _main: Color
	var _accent: Color

	func _init(rows: Array, main := UI.INK, accent := UI.SEAL_RED) -> void:
		_rows = PackedStringArray(rows)
		_main = main
		_accent = accent
		custom_minimum_size = Vector2(_rows[0].length(), _rows.size())
		size = custom_minimum_size
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for y in _rows.size():
			var row := _rows[y]
			for x in row.length():
				var c := row[x]
				if c == "#":
					draw_rect(Rect2(x, y, 1, 1), _main)
				elif c == "o":
					draw_rect(Rect2(x, y, 1, 1), _accent)


## 图标字符画 (14 列)
const ICON_BAG := ["..##########..", ".#oooooooooo#.", ".#o#oooooo#o#.", ".#oooooooooo#.", ".#o#oooooo#o#.",
	".#oooooooooo#.", ".#o#oooooo#o#.", ".#oooooooooo#.", "..##########..", "..............", "..............", ".............."]
const ICON_QUEST := ["..##########..", ".#oooooooooo#.", ".#oo####oooo#.", ".#oooooooooo#.", ".#oooo####oo#.",
	".#oooooooooo#.", ".#oo####oooo#.", ".#oooooooooo#.", "..##########..", "..............", "..............", ".............."]
const ICON_MAP := ["..##########..", ".#oooo##oooo#.", ".#ooo####ooo#.", ".#oo######oo#.", ".#ooo####ooo#.",
	".#oooo##oooo#.", ".#oo######oo#.", ".#oooooooooo#.", "..##########..", "..............", "..............", ".............."]
const ICON_PARTY := ["..............", "...###..###...", "..#####.#####.", "..#####.#####.", "...###..###...",
		"..............", ".....####.....", "....######....", "...########...", "...########...", ".............."]
const ICON_HERO := ["......##......", ".....####.....", "....######....", "....######....", "....##oo##....",
		".....####.....", "..............", "...########...", "..##########..", "..##########..", "..##########..", ".............."]
const ICON_TALK := ["..##########..", ".############.", ".############.", ".#oo##oo##oo#.", ".############.",
		".############.", "..##########..", "....###.......", "...###........", ".............."]
const ICON_MENU := ["..............", ".##.#########.", "..............", ".##.#########.", "..............",
		".##.#########.", ".............."]
const ICON_MOVE := ["......##......", ".....####.....", "......##......", "......##......", ".##...##...##.",
		"####.####.####", ".##...##...##.", "......##......", "......##......", ".....####.....", "......##......", ".............."]
const ICON_MOUSE := ["...#######....", "..##oooo###...", "..#oooooo##...", "..#oooooo##...", "..########....",
		"..########....", "..########....", "..########....", "...######.....", ".............."]


var _root: Control
var _player: Player
var _quest_label: Label
var _coin_label: Label
var _item_label: Label
var _sword_box: Control
var _party_box: VBoxContainer
var _bars: Array = []              ## [成员, 气血条, 法力条], 定时同步数值用
var _sync_t := 0.0
var _funcbar: Control
var _points_label: Label
var _prompt: Label
var _prompt_text := ""
var _toast: Label
var _toast_tw: Tween
var _area_title: Label
var _hint: Label
var _arrow: QuestArrow
var _float_layer: Control
var _dialog: DialogUI
var _pause: PauseMenu
var _battle: BattleUI
var _party: PartyUI
var _bag: BagUI
var _quests: QuestUI
var _world_map: WorldMapUI
var _challenge: ChallengeUI
var _panels: Array[PanelBase] = []   ## 队伍 / 行囊 / 任务 / 舆图 / 试炼: 同时只开一个
var _shop: ShopUI
var _confirm: ConfirmUI
var _defeat_open := false
var _t := 0.0


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	Game.hud = self
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_root = root
	_float_layer = Control.new()
	_float_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_float_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_float_layer)
	_build_status(root)
	_build_coins(root)
	_build_party(root)
	_build_prompt(root)
	_build_toast(root)
	_build_area_title(root)
	_build_hint(root)
	_build_funcbar(root)
	_arrow = QuestArrow.new()
	_arrow.visible = false
	root.add_child(_arrow)
	_dialog = DialogUI.new()
	root.add_child(_dialog)
	_pause = PauseMenu.new()
	root.add_child(_pause)
	_battle = BattleUI.new()
	root.add_child(_battle)
	_party = PartyUI.new()
	root.add_child(_party)
	_bag = BagUI.new()
	root.add_child(_bag)
	_quests = QuestUI.new()
	root.add_child(_quests)
	_world_map = WorldMapUI.new()
	root.add_child(_world_map)
	_challenge = ChallengeUI.new()
	root.add_child(_challenge)
	_challenge.challenge.connect(_on_challenge)
	_panels = [_party, _bag, _quests, _world_map, _challenge]
	_shop = ShopUI.new()
	root.add_child(_shop)
	_shop.closed.connect(func() -> void: Game.unlock_input("shop"))
	_confirm = ConfirmUI.new()
	root.add_child(_confirm)
	# 功能选项条压在暂停菜单和队伍面板的遮罩之上 (面板开着时也能点它关掉), 但仍在商店 / 确认框之下
	root.move_child(_funcbar, _shop.get_index())
	Game.quest_changed.connect(_refresh_quest)
	Game.coins_changed.connect(func(n: int) -> void: _coin_label.text = str(n))
	Game.items_changed.connect(func(n: int) -> void: _item_label.text = "×%d" % n)
	Game.party_changed.connect(_refresh_party)
	_refresh_quest()
	_refresh_party()
	_item_label.text = "×%d" % Game.items


func bind(player: Player) -> void:
	_player = player
	_coin_label.text = str(Game.coins)
	_item_label.text = "×%d" % Game.items
	_sword_box.visible = Game.has_sword
	_refresh_quest()
	_refresh_party()


func open_dialog(lines: Array, speaker := "", face := "") -> void:
	_dialog.open(lines, speaker, face)


## 打开回合制战斗面板 (enc 是 Bestiary 组装好的遭遇), 返回它以便外部连接 finished 信号;
## 遭遇数据无效时面板拒绝打开, 返回 null, 地图应当当作"这场仗没打起来"处理
func open_battle(enc: Dictionary) -> BattleUI:
	if not _battle.open(enc):
		return null
	return _battle


## 打开商店 (对话结束后由 NPC 调用)
func open_shop(title := "杂货铺", shop_id := "smith") -> void:
	Game.lock_input("shop")
	_shop.open(title, shop_id)


## 行囊 (B): tab 取 gear / consumable / material / gem
func open_bag(tab := "gear") -> void:
	if _menus_blocked():
		return
	_show_panel(_bag, tab)


## 任务 (Q): tab 取 main / side / bounty
func open_quests(tab := "main") -> void:
	if _menus_blocked():
		return
	_show_panel(_quests, tab)


## 天下舆图 (M): 传送
func open_world_map() -> void:
	if _menus_blocked():
		return
	_show_panel(_world_map)


func open_tower() -> void:
	if _menus_blocked():
		return
	_show_panel(_challenge, "tower")


func open_arena() -> void:
	if _menus_blocked():
		return
	_show_panel(_challenge, "arena")


func _show_panel(p: PanelBase, arg := "") -> void:
	for other in _panels:
		if other != p:
			other.close_panel()
	if p.is_open():
		p.close_panel()
	else:
		p.open_panel(arg)


func _panel_open() -> bool:
	for p in _panels:
		if p.is_open():
			return true
	return false


func _close_panels() -> void:
	for p in _panels:
		p.close_panel()


## 试炼塔 / 擂台: 关掉面板, 拉起战斗
func _on_challenge(kind: String, index: int) -> void:
	var enc := Game.tower_encounter() if kind == "tower" else Game.arena_encounter(index)
	if enc.is_empty():
		show_toast("这里已经没有对手了")
		return
	_close_panels()
	if is_instance_valid(Game.field):
		Game.field.start_extra_battle(enc, _on_challenge_done.bind(kind))


func _on_challenge_done(result: String, _info: Dictionary, kind: String) -> void:
	var lines: Array = []
	if result == "win":
		lines.append_array(Game.tower_win() if kind == "tower" else Game.arena_win(_challenge._sel))
	else:
		lines.append("胜败乃兵家常事，整顿好再来。")
	show_reward({"name": "试炼塔" if kind == "tower" else "擂台", "lines": lines})
	_show_panel(_challenge, kind)


## 结算横幅: {"name": 标题, "lines": [...]} 或任务交付的结果
func show_reward(res: Dictionary) -> void:
	var lines: Array = []
	lines.append_array(res.get("lines", []))
	if int(res.get("coins", 0)) > 0:
		lines.append("铜钱 +%d" % int(res["coins"]))
	if int(res.get("exp", 0)) > 0:
		lines.append("全队经验 +%d" % int(res["exp"]))
	lines.append_array(res.get("ups", []))
	var items: Dictionary = res.get("items", {})
	for id: String in items:
		lines.append("%s ×%d" % [Items.name_of(id), int(items[id])])
	for gid: Variant in (res.get("gear", []) as Array):
		lines.append("获得装备「%s」" % Items.name_of(str(gid)))
	var join := str(res.get("join", ""))
	if join != "":
		lines.append("%s 加入队伍！" % str((Game.ROSTER.get(join, {}) as Dictionary).get("name", join)))
	for mid: Variant in (res.get("unlocked", []) as Array):
		lines.append("新地图开通：%s" % Maps.title_of(str(mid)))
	if lines.is_empty():
		return
	_banner("任务完成", str(res.get("name", "")), lines)


func _banner(title: String, subtitle: String, lines: Array) -> void:
	Audio.play_sfx("quest", -3.0)
	var box := Control.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(box)
	# 放在对话框和暂停菜单之下, 暂停时不会被横幅盖住
	_root.move_child(box, _dialog.get_index())
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.parchment(18))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	col.add_child(UI.plaque(title, 30))
	if subtitle != "":
		var s := UI.label(subtitle, 15, UI.INK)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(s)
	for line: Variant in lines.slice(0, 7):
		var l := UI.label(str(line), 12, UI.INK)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(l)
	box.modulate.a = 0.0
	var tw := box.create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 0.5)
	tw.tween_interval(2.2 + 0.35 * lines.size())
	tw.tween_property(box, "modulate:a", 0.0, 0.8)
	tw.tween_callback(box.queue_free)


## 弹出确认框
func confirm(text: String, yes_text := "确定", no_text := "取消", on_yes := Callable(), on_no := Callable()) -> void:
	_confirm.open(text, yes_text, no_text, on_yes, on_no)


func is_party_open() -> bool:
	return _party.visible


func is_battle_open() -> bool:
	return _battle.is_open()


func is_dialog_open() -> bool:
	return _dialog.is_open()


func is_shop_open() -> bool:
	return _shop.is_open()


## 底部提示条 (进入地图时显示, 十几秒后淡出)
func set_hint(text: String) -> void:
	_hint.text = text
	_hint.modulate.a = 1.0 if text != "" else 0.0


## 场景刚进入时的大标题, 例如"青石村"
func show_area_title(text: String) -> void:
	_area_title.text = text
	_area_title.modulate.a = 0.0
	_area_title.position.y = 30.0
	var tw := create_tween()
	tw.tween_property(_area_title, "modulate:a", 1.0, 0.8)
	tw.parallel().tween_property(_area_title, "position:y", 20.0, 0.8).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(1.6)
	tw.tween_property(_area_title, "modulate:a", 0.0, 0.9)
	# 操作提示稍后淡出
	var tw2 := create_tween()
	tw2.tween_interval(14.0)
	tw2.tween_property(_hint, "modulate:a", 0.0, 1.5)


func show_toast(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	if _toast_tw != null:
		_toast_tw.kill()
	_toast_tw = create_tween()
	_toast_tw.tween_interval(2.6)
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.6)


## 在世界坐标处飘起一行小字
func float_text(text: String, world_pos: Vector2, color := Color(0.95, 0.78, 0.38)) -> void:
	var l := UI.label(text, 15, color, true, true)
	_float_layer.add_child(l)
	var sp := get_viewport().get_canvas_transform() * world_pos
	l.position = sp - Vector2(30, 10)
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 24.0, 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.25)
	tw.chain().tween_callback(l.queue_free)


func quest_complete() -> void:
	_banner("任务完成", "初入江湖 · 序章 完", ["村北山道已通，苍狼岭的野兽正等着你"])


func show_defeat(on_retry: Callable, text := "胜败乃兵家常事，重整旗鼓再来。") -> void:
	if _defeat_open:
		return
	_defeat_open = true
	var box := Control.new()
	box.name = "DefeatPanel"
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(box)
	var dim := ColorRect.new()
	dim.color = Color(0.28, 0.03, 0.03, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.parchment(18))
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	var t := UI.plaque("力  竭", 30)
	col.add_child(t)
	var s := UI.label(text, 13, UI.INK)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(s)
	var b := UI.button("重整旗鼓", 14, Vector2(140, 26))
	b.name = "RetryButton"
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void:
		_defeat_open = false
		box.queue_free()
		if on_retry.is_valid():
			on_retry.call())
	col.add_child(b)
	b.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if _defeat_open or _battle.is_open() or _shop.is_open() or _confirm.is_open():
		return
	var key := _menu_key(event)
	if key == "":
		return
	var panel := _panel_for_key(key)
	if _panel_open():
		# 面板开着: 再按一次它的键或 Esc 关闭, 按别的面板键切换过去
		if key == "cancel" or panel == null or panel.is_open():
			_close_panels()
		else:
			_show_panel(panel)
		get_viewport().set_input_as_handled()
		return
	if _dialog.is_open():
		return
	if panel != null:
		_show_panel(panel)
		get_viewport().set_input_as_handled()
	elif key == "cancel":
		_pause.toggle()
		get_viewport().set_input_as_handled()


## 这次按键对应哪个功能: party / bag / quests / map / cancel; 不是功能键则返回 ""
func _menu_key(event: InputEvent) -> String:
	if event.is_action_pressed("party"):
		return "party"
	if event.is_action_pressed("cancel"):
		return "cancel"
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo:
		match k.physical_keycode:
			KEY_B:
				return "bag"
			KEY_Q:
				return "quests"
			KEY_M:
				return "map"
	return ""


func _panel_for_key(key: String) -> PanelBase:
	match key:
		"party":
			return _party
		"bag":
			return _bag
		"quests":
			return _quests
		"map":
			return _world_map
	return null


func _process(delta: float) -> void:
	_t += delta
	# 对话框打开时收起底部的操作提示与功能选项条
	_hint.visible = not _dialog.is_open() and _hint.text != ""
	_funcbar.visible = not _dialog.is_open() and not _battle.is_open()
	# 气血 / 法力条定时同步 (战斗、喝井水、歇息之后数值才变, 没必要每帧刷)
	_sync_t += delta
	if _sync_t >= 0.25:
		_sync_t = 0.0
		for e in _bars:
			var m: Game.Member = e[0]
			var hp: TextureProgressBar = e[1]
			var mp: TextureProgressBar = e[2]
			hp.max_value = Game.max_hp_of(m)
			hp.value = m.hp
			mp.max_value = Game.max_mp_of(m)
			mp.value = m.mp
	if not is_instance_valid(_player):
		return
	var text := ""
	if not Game.input_locked and not get_tree().paused:
		var best: Interactable = null
		var best_d := Player.INTERACT_RANGE
		for n in get_tree().get_nodes_in_group("interactable"):
			var it := n as Interactable      # 组里混进别的节点也不会出错
			if it == null:
				continue
			var d := _player.global_position.distance_to(it.global_position)
			if d < best_d:
				best_d = d
				best = it
		if best != null:
			text = "E  %s" % best.prompt
	if text != _prompt_text:
		_prompt_text = text
		_prompt.text = text
		_prompt.modulate.a = 1.0 if text != "" else 0.0
	_update_arrow()


## 任务方向箭头: 目标在画面内就悬在目标头顶, 在画面外就贴在屏幕边缘指向它
func _update_arrow() -> void:
	var show_arrow := false
	if is_instance_valid(Game.field) and not _battle.is_open() and not _dialog.is_open() \
			and not _shop.is_open() and not _confirm.is_open() and not _pause.visible \
			and not _panel_open() and not _defeat_open and not get_tree().paused:
		var t: Variant = Game.field.quest_target()
		if t is Vector2:
			var sp: Vector2 = get_viewport().get_canvas_transform() * (t as Vector2)
			# 按视口尺寸算, 不写死 640x360: 以后改分辨率箭头照样贴边
			var view := get_viewport().get_visible_rect().size
			var center := view * 0.5
			if Rect2(Vector2(24, 24), view - Vector2(48, 48)).has_point(sp):
				_arrow.rotation = -PI * 0.5
				_arrow.position = sp + Vector2(-9, -16 + sin(_t * 5.0) * 3.0)
			else:
				var dir := (sp - center).normalized()
				var k := minf((view.x * 0.5 - 24.0) / maxf(absf(dir.x), 0.0001),
						(view.y * 0.5 - 24.0) / maxf(absf(dir.y), 0.0001))
				_arrow.position = center + dir * k - Vector2(9, 7)
				_arrow.rotation = dir.angle()
			show_arrow = true
	_arrow.visible = show_arrow


func _refresh_quest() -> void:
	_quest_label.text = Game.quest_text()
	if is_instance_valid(_sword_box):
		_sword_box.visible = Game.has_sword


## 右下角队伍栏: 每个成员一行 (头像 + 气血条 + 法力条), 详细属性在队伍面板 (C) 里看
func _refresh_party() -> void:
	if not is_instance_valid(_party_box):
		return
	for c in _party_box.get_children():
		_party_box.remove_child(c)
		c.queue_free()
	_bars.clear()
	for m in Game.party:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(UI.avatar(Game.art(m.id, "face"), 1))
		var bars := VBoxContainer.new()
		bars.add_theme_constant_override("separation", 1)
		bars.alignment = BoxContainer.ALIGNMENT_CENTER
		bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var hp := UI.bar("hp", Vector2(64, 10))
		hp.max_value = Game.max_hp_of(m)
		hp.value = m.hp
		bars.add_child(hp)
		var mp := UI.bar("mp", Vector2(64, 10))
		mp.max_value = Game.max_mp_of(m)
		mp.value = m.mp
		bars.add_child(mp)
		row.add_child(bars)
		_party_box.add_child(row)
		_bars.append([m, hp, mp])
	var left := Game.unspent_points()
	_points_label.text = "可加点 %d" % left
	_points_label.visible = left > 0


## 左上角: 主线目标
func _build_status(root: Control) -> void:
	var col := VBoxContainer.new()
	col.position = Vector2(8, 8)
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(col)

	var quest := PanelContainer.new()
	quest.add_theme_stylebox_override("panel", UI.parchment(7))
	quest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(quest)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(head)
	head.add_child(UI.gem(1))
	head.add_child(UI.label("主线", 13, UI.SEAL_RED, true))
	_quest_label = UI.label("", 12, UI.INK)
	box.add_child(_quest_label)


## 右下角: 队伍头像 + 气血 / 法力条 (有可分配点时上面多一行提示)
func _build_party(root: Control) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.parchment(5))
	panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -8
	panel.offset_bottom = -8
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	_points_label = UI.label("", 10, UI.SEAL_RED)
	_points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_points_label.visible = false
	col.add_child(_points_label)
	_party_box = VBoxContainer.new()
	_party_box.add_theme_constant_override("separation", 3)
	_party_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_party_box)


## 右上角: 铜钱 / 金创药 / 青锋剑
func _build_coins(root: Control) -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -8
	panel.offset_top = 8
	panel.add_theme_stylebox_override("panel", UI.parchment(6))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	box.add_child(row)
	row.add_child(UI.slot(UI.MISC + "coin.png", 1))
	_coin_label = UI.label("0", 14, UI.INK)
	row.add_child(_coin_label)
	var items := HBoxContainer.new()
	items.add_theme_constant_override("separation", 5)
	box.add_child(items)
	items.add_child(UI.slot(UI.MISC + "icon.png", 1))
	items.add_child(UI.label("金创药", 11, UI.INK))
	_item_label = UI.label("×0", 11, UI.SEAL_RED)
	items.add_child(_item_label)
	_sword_box = HBoxContainer.new()
	_sword_box.add_theme_constant_override("separation", 5)
	_sword_box.visible = false
	box.add_child(_sword_box)
	_sword_box.add_child(UI.slot(UI.MISC + "sword.png", 1))
	_sword_box.add_child(UI.label("青锋剑", 11, UI.INK))


func _build_prompt(root: Control) -> void:
	_prompt = UI.chip("", 12, UI.INK)
	_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt.offset_top = -40
	_prompt.offset_bottom = -40
	_prompt.modulate.a = 0.0
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_prompt)


func _build_toast(root: Control) -> void:
	_toast = UI.plaque("", 12)
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = 8
	_toast.modulate.a = 0.0
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_toast)


func _build_area_title(root: Control) -> void:
	_area_title = UI.label("", 40, UI.INK, true)
	_area_title.add_theme_color_override("font_shadow_color", Color(1, 1, 1, 0.75))
	_area_title.add_theme_constant_override("shadow_offset_x", 1)
	_area_title.add_theme_constant_override("shadow_offset_y", 1)
	_area_title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_area_title.offset_top = 20
	_area_title.offset_bottom = 72
	_area_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_area_title.modulate.a = 0.0
	_area_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_area_title)


## 进入地图时的一句提示: 居中显示在功能选项条上方, 十几秒后淡出
func _build_hint(root: Control) -> void:
	_hint = UI.chip("", 10, UI.INK)
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.offset_top = -68
	_hint.offset_bottom = -68
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hint)


## 底部居中的功能选项条: [图标] 按键。带动作的可以点, 移动与寻路只作提示。
func _build_funcbar(root: Control) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.parchment(4))
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_bottom = -8
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)
	_funcbar = panel
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	_add_func(row, ICON_PARTY, "C", _act_party)
	_add_func(row, ICON_BAG, "B", _act_bag)
	_add_func(row, ICON_QUEST, "Q", _act_quests)
	_add_func(row, ICON_MAP, "M", _act_map)
	_add_func(row, ICON_HERO, "J", _act_attack)
	_add_func(row, ICON_TALK, "E", _act_interact)
	_add_func(row, ICON_MENU, "Esc", _act_menu)
	_add_func(row, ICON_MOVE, "WASD", Callable())
	_add_func(row, ICON_MOUSE, "左键", Callable())


func _add_func(row: HBoxContainer, icon: Array, key: String, action: Callable) -> void:
	var item := PanelContainer.new()
	item.add_theme_stylebox_override("panel", _func_style(false))
	item.mouse_filter = Control.MOUSE_FILTER_STOP if action.is_valid() else Control.MOUSE_FILTER_IGNORE
	if action.is_valid():
		item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		item.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
					and (ev as InputEventMouseButton).pressed:
				action.call())
		item.mouse_entered.connect(func() -> void: item.add_theme_stylebox_override("panel", _func_style(true)))
		item.mouse_exited.connect(func() -> void: item.add_theme_stylebox_override("panel", _func_style(false)))
	row.add_child(item)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_child(box)
	box.add_child(PixelIcon.new(icon))
	# 键帽: 深色小圆角底 + 亮色字
	var cap := UI.label(key, 10, UI.PAPER)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.27, 0.18, 0.13, 0.94)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 3
	sb.content_margin_right = 3
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	cap.add_theme_stylebox_override("normal", sb)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(cap)


func _func_style(hover: bool) -> StyleBox:
	if not hover:
		var empty := StyleBoxEmpty.new()
		empty.set_content_margin_all(2)
		return empty
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.80, 0.45, 0.55)
	sb.border_color = UI.GOLD
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.set_content_margin_all(2)
	return sb


func _menus_blocked() -> bool:
	return _defeat_open or _battle.is_open() or _shop.is_open() or _confirm.is_open() or _dialog.is_open()


func _act_panel(p: PanelBase) -> void:
	if _menus_blocked():
		return
	Audio.play_sfx("ui_click", -4.0)
	if _pause.visible:
		_pause.toggle()
	_show_panel(p)


func _act_party() -> void:
	_act_panel(_party)


func _act_bag() -> void:
	_act_panel(_bag)


func _act_quests() -> void:
	_act_panel(_quests)


func _act_map() -> void:
	_act_panel(_world_map)


func _act_menu() -> void:
	if _menus_blocked():
		return
	Audio.play_sfx("ui_click", -4.0)
	if _panel_open():
		_close_panels()
	else:
		_pause.toggle()


func _act_interact() -> void:
	if not is_instance_valid(_player) or Game.input_locked or get_tree().paused:
		return
	_player.try_interact()


func _act_attack() -> void:
	if not is_instance_valid(_player) or Game.input_locked or get_tree().paused:
		return
	_player.try_attack()
