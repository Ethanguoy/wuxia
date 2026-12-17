class_name QuestUI
extends PanelBase
## 任务面板：主线 / 支线 / 悬赏三页。任务按"进行中 → 可领取 → 最近完成"排列，可以设成追踪。

const TABS := [["main", "主线"], ["side", "支线"], ["bounty", "悬赏"]]

var _tab := "main"
var _sel := ""
var _list: VBoxContainer
var _detail: VBoxContainer
var _msg: Label


func title() -> String:
	return "任  务"


func _build(body: VBoxContainer) -> void:
	body.add_child(PanelBase.tabs(TABS.map(func(t: Array) -> String: return str(t[0])), TABS.map(func(t: Array) -> String: return str(t[1])), _set_tab))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	var sc := PanelBase.scroll(Vector2(226, 232))
	_list = sc[1]
	row.add_child(sc[0])
	_detail = VBoxContainer.new()
	_detail.custom_minimum_size = Vector2(306, 232)
	_detail.add_theme_constant_override("separation", 4)
	row.add_child(_detail)
	_msg = UI.label("", 11, UI.INK_SOFT)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_msg)
	Game.quests_changed.connect(func() -> void:
		if visible:
			refresh())


func _on_open(arg: String) -> void:
	if arg != "":
		_tab = arg
		_sel = ""


func _set_tab(tab: String) -> void:
	_tab = tab
	_sel = ""
	_msg.text = ""
	refresh()


func refresh() -> void:
	PanelBase.clear(_list)
	PanelBase.clear(_detail)
	match _tab:
		"bounty":
			_list_bounties()
			_detail_bounty()
		_:
			_list_quests()
			_detail_quest()


# ---------------------------------------------------------------------
#  主线 / 支线
# ---------------------------------------------------------------------
func _quest_ids() -> Array[String]:
	var active: Array[String] = []
	var open: Array[String] = []
	var done: Array[String] = []
	for id: String in Quests.DEFS:
		var q: Dictionary = Quests.DEFS[id]
		if bool(q.get("main", false)) != (_tab == "main"):
			continue
		match Game.quest_state(id):
			Quests.Q_ACTIVE, Quests.Q_READY:
				active.append(id)
			Quests.Q_NONE:
				if Game.quest_available(id):
					open.append(id)
			Quests.Q_DONE:
				done.append(id)
	# 已完成的只留最近 3 个
	var tail: Array[String] = []
	for i in range(maxi(0, done.size() - 3), done.size()):
		tail.append(done[i])
	active.append_array(open)
	active.append_array(tail)
	return active


func _row(text: String, key: String, color: Color) -> void:
	var b := Button.new()
	b.text = ("▶ " if _sel == key else "   ") + text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(218, 20)
	b.add_theme_font_override("font", UI.font_body())
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", UI.SEAL_RED)
	b.add_theme_color_override("font_focus_color", color)
	b.add_theme_color_override("font_pressed_color", UI.SEAL_RED)
	b.add_theme_stylebox_override("normal", UI.panel(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0))
	b.add_theme_stylebox_override("hover", UI.panel(Color(0.6, 0.45, 0.25, 0.16), Color(0.6, 0.45, 0.25, 0.4), 2, 1, 2))
	b.add_theme_stylebox_override("focus", UI.panel(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0))
	b.add_theme_stylebox_override("pressed", UI.panel(Color(0.6, 0.45, 0.25, 0.26), Color(0.6, 0.45, 0.25, 0.6), 2, 1, 2))
	b.pressed.connect(func() -> void:
		Audio.play_sfx("ui_click", -6.0)
		_sel = key
		refresh())
	_list.add_child(b)


func _list_quests() -> void:
	var ids := _quest_ids()
	var shown_done := 0
	for id in ids:
		var st := Game.quest_state(id)
		var name := str(Quests.DEFS[id].get("name", id))
		match st:
			Quests.Q_ACTIVE:
				_row(name, id, UI.INK)
			Quests.Q_READY:
				_row(name + "（可复命）", id, UI.TEAL)
			Quests.Q_NONE:
				_row("？ " + name, id, UI.INK_SOFT)
			Quests.Q_DONE:
				_row("✓ " + name, id, UI.INK_SOFT)
				shown_done += 1
	if shown_done > 0:
		_list.add_child(UI.label("以上是最近完成的任务", 10, UI.INK_SOFT))
	if ids.is_empty():
		_list.add_child(UI.label("（眼下没有任务）", 11, UI.INK_SOFT))


func _detail_quest() -> void:
	if not Quests.has(_sel):
		_detail.add_child(UI.label("选一个任务看看。", 11, UI.INK_SOFT))
		_detail.add_child(PanelBase.wrap_label("主线任务按顺序推进，支线任务随时可接。左上角显示的是追踪中的任务。", 10, UI.INK_SOFT, 290.0))
		return
	var q := Quests.def(_sel)
	var st := Game.quest_state(_sel)
	_detail.add_child(UI.label(str(q.get("name", _sel)), 15, UI.SEAL_RED, true))
	var who := str(q.get("giver", ""))
	if who != "":
		_detail.add_child(UI.label("%s · %s" % ["主线" if bool(q.get("main", false)) else "支线", Quests.npc_name(who)], 10, UI.INK_SOFT))
	match st:
		Quests.Q_NONE:
			_detail.add_child(PanelBase.wrap_label("去找%s" % Quests.npc_name(who), 11, UI.INK, 290.0))
		Quests.Q_ACTIVE:
			_detail.add_child(PanelBase.wrap_label("目标：" + Game.quest_objective(_sel), 12, UI.INK, 290.0))
		Quests.Q_READY:
			_detail.add_child(PanelBase.wrap_label("目标：" + Game.quest_objective(_sel), 12, UI.TEAL, 290.0))
		Quests.Q_DONE:
			_detail.add_child(UI.label("已完成", 12, UI.INK_SOFT))
	_detail.add_child(UI.label("奖励", 11, UI.INK_SOFT))
	_detail.add_child(PanelBase.wrap_label(reward_text(q.get("rewards", {})), 11, UI.INK, 290.0))
	if st == Quests.Q_ACTIVE or st == Quests.Q_READY:
		var tracking := Game.tracked == _sel
		var b := UI.button("追踪中" if tracking else "追踪这个任务", 11, Vector2(120, 20))
		b.disabled = tracking
		b.pressed.connect(func() -> void:
			Game.tracked = _sel
			Game.quests_changed.emit()
			refresh())
		_detail.add_child(b)


## 把奖励表写成一行字
static func reward_text(r: Dictionary) -> String:
	var parts: Array[String] = []
	if int(r.get("coins", 0)) > 0:
		parts.append("铜钱 %d" % int(r["coins"]))
	if int(r.get("exp", 0)) > 0:
		parts.append("全队经验 %d" % int(r["exp"]))
	var items: Dictionary = r.get("items", {})
	for id: String in items:
		parts.append("%s ×%d" % [Items.name_of(id), int(items[id])])
	for gid: Variant in (r.get("gear", []) as Array):
		parts.append("「%s」" % Items.name_of(str(gid)))
	var join := str(r.get("join", ""))
	if join != "":
		parts.append("%s 加入" % str((Game.ROSTER.get(join, {}) as Dictionary).get("name", join)))
	var unlock: Variant = r.get("unlock", [])
	if typeof(unlock) == TYPE_STRING and str(unlock) != "":
		unlock = [unlock]
	if typeof(unlock) == TYPE_ARRAY:
		for mid: Variant in (unlock as Array):
			parts.append("开通%s" % Maps.title_of(str(mid)))
	return "、".join(parts) if not parts.is_empty() else "无"


# ---------------------------------------------------------------------
#  悬赏
# ---------------------------------------------------------------------
func _list_bounties() -> void:
	for b: Dictionary in Quests.BOUNTIES:
		var id := str(b.get("id", ""))
		var n := int(Game.bounties.get(id, 0))
		var need := int(b.get("count", 1))
		var done := n >= need
		_row("%s  %d / %d%s" % [str(b.get("name", id)), mini(n, need), need, "  可领赏" if done else ""], id,
				UI.TEAL if done else UI.INK)


func _detail_bounty() -> void:
	var b := Game.bounty_def(_sel)
	if b.is_empty():
		_detail.add_child(UI.label("选一张悬赏。", 11, UI.INK_SOFT))
		_detail.add_child(PanelBase.wrap_label("悬赏在邯郸城的悬赏榜上接（其实随时都能看）。猎够了数就能领赏，领完进度清零，可以反复做。", 10, UI.INK_SOFT, 290.0))
		return
	var n := int(Game.bounties.get(_sel, 0))
	var need := int(b.get("count", 1))
	_detail.add_child(UI.label(str(b.get("name", "")), 15, UI.SEAL_RED, true))
	_detail.add_child(UI.label("地点：%s" % Maps.title_of(str(b.get("map", ""))), 11, UI.INK_SOFT))
	_detail.add_child(UI.label("进度：%d / %d" % [mini(n, need), need], 12, UI.INK))
	_detail.add_child(UI.label("奖励", 11, UI.INK_SOFT))
	_detail.add_child(PanelBase.wrap_label(reward_text(b.get("rewards", {})), 11, UI.INK, 290.0))
	var btn := UI.button("领赏", 11, Vector2(90, 20))
	btn.disabled = n < need
	btn.pressed.connect(func() -> void:
		var r := Game.claim_bounty(_sel)
		if bool(r.get("ok", false)):
			_msg.text = "领到了：" + "、".join(r.get("lines", []))
			Audio.play_sfx("quest", -6.0)
		refresh())
	_detail.add_child(btn)
