class_name PartyUI
extends Control
## 队伍面板（羊皮纸 + 头像框）：查看全队属性, 把升级得到的点数加到 生命 / 武力 / 法力 / 速度 上。

const ATTRS := [["hp", "生命"], ["atk", "武力"], ["mp", "法力"], ["spd", "速度"]]

var _list: VBoxContainer
var _paused_tree := false      ## 树是不是被这个面板暂停的 (关面板时只解除自己造成的暂停)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()


func toggle() -> void:
	visible = not visible
	if visible:
		_paused_tree = not get_tree().paused
		get_tree().paused = true
		Audio.play_sfx("ui_click", -4.0)
		refresh()
	elif _paused_tree:
		get_tree().paused = false
		_paused_tree = false


func refresh() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	for m in Game.party:
		_list.add_child(_member_card(m))


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.parchment(14))
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	panel.add_child(col)

	# 标题行: 牌匾 + 右上角关闭按钮
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	var title := UI.plaque("队  伍", 18)
	head.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(spacer)
	var close_x := UI.icon_button("close", 2)
	close_x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_x.pressed.connect(toggle)
	head.add_child(close_x)

	var sub := UI.label("每升一级得 %d 点可分配点 · 每点：生命 +%d　武力 +%d　法力 +%d　速度 +%d" % [
			Game.POINTS_PER_LEVEL, Game.GAIN_HP, Game.GAIN_ATK, Game.GAIN_MP, Game.GAIN_SPD], 10, UI.INK_SOFT)
	col.add_child(sub)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	col.add_child(_list)

	var hint := UI.label("按 C 或点右上角 ✕ 关闭", 10, UI.INK_SOFT)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)


func _member_card(m: Game.Member) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.nine("slots/item_slot.png", 5, 6))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	# 头像框
	row.add_child(UI.avatar(Game.art(m.id, "face"), 2))

	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.custom_minimum_size = Vector2(150, 0)
	row.add_child(info)
	var nm := HBoxContainer.new()
	nm.add_theme_constant_override("separation", 6)
	info.add_child(nm)
	nm.add_child(UI.label("%s  Lv.%d" % [m.name, m.level], 13, UI.SEAL_RED, true))
	var xp := UI.label("经验 %d / %d" % [m.xp, m.exp_needed()], 10, UI.INK_SOFT)
	xp.size_flags_vertical = Control.SIZE_SHRINK_END
	nm.add_child(xp)
	info.add_child(UI.label("武技  %s" % m.skill_name, 11, UI.TEAL))
	var pts := UI.label("可分配点  %d" % m.points, 11, UI.SEAL_RED if m.points > 0 else UI.INK_SOFT)
	pts.name = "Points"
	info.add_child(pts)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 3)
	row.add_child(grid)
	for a in ATTRS:
		var key: String = a[0]
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 4)
		cell.custom_minimum_size = Vector2(126, 0)
		cell.add_child(UI.gem(1 + ATTRS.find(a), 1))
		var text := ""
		match key:
			"hp":
				text = "生命  %d / %d" % [m.hp, m.max_hp]
			"atk":
				text = "武力  %d" % Game.atk_of(m)
				if m.id == "hero" and Game.has_sword:
					text += "（含青锋剑 +%d）" % Game.SWORD_ATK
			"mp":
				text = "法力  %d / %d" % [m.mp, m.max_mp]
			"spd":
				text = "速度  %d" % m.spd
		var l := UI.label(text, 11, UI.INK)
		l.custom_minimum_size = Vector2(84, 0)
		cell.add_child(l)
		var plus := UI.button("+", 12, Vector2(22, 20))
		plus.name = "Plus_%s_%s" % [m.id, key]
		plus.disabled = m.points <= 0
		plus.pressed.connect(func() -> void:
			Game.allocate(m, key)
			Audio.play_sfx("coin", -10.0)
			refresh())
		cell.add_child(plus)
		grid.add_child(cell)
	return card
