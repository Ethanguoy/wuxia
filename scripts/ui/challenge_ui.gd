class_name ChallengeUI
extends PanelBase
## 试炼塔 / 擂台：显示进度与奖励，点「挑战」后由 HUD 拉起战斗。

signal challenge(kind: String, index: int)

var _kind := "tower"
var _sel := 0
var _detail: VBoxContainer


func title() -> String:
	return "试炼塔"


func _build(body: VBoxContainer) -> void:
	_detail = VBoxContainer.new()
	_detail.custom_minimum_size = Vector2(430, 220)
	_detail.add_theme_constant_override("separation", 5)
	body.add_child(_detail)


func _on_open(arg: String) -> void:
	if arg != "":
		_kind = arg
		_sel = 0


func refresh() -> void:
	PanelBase.clear(_detail)
	if _kind == "tower":
		_title_label.text = "试炼塔"
		_detail_tower()
	else:
		_title_label.text = "擂台"
		_detail_arena()


func _reward_line(r: Dictionary) -> String:
	return QuestUI.reward_text(r)


func _detail_tower() -> void:
	var total := Quests.TOWER.size()
	var floor := Game.tower_floor
	_detail.add_child(UI.label("已闯到第 %d 层 / 共 %d 层" % [floor, total], 14, UI.INK, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	# 15 层分三行画成小格: 通关的涂实, 当前的描红
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	for i in total:
		var cell := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(2)
		sb.set_content_margin_all(0)
		if i < floor:
			sb.bg_color = UI.TEAL
		elif i == floor:
			sb.bg_color = UI.SEAL_RED
		else:
			sb.bg_color = Color(0, 0, 0, 0.08)
		cell.add_theme_stylebox_override("panel", sb)
		cell.custom_minimum_size = Vector2(40, 18)
		var l := UI.label("%d" % (i + 1), 10, UI.PAPER if i <= floor else UI.INK_SOFT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(l)
		grid.add_child(cell)
	row.add_child(grid)
	_detail.add_child(row)
	if floor >= total:
		_detail.add_child(PanelBase.wrap_label("塔顶已在脚下。回头可以再打擂台的三个对手。", 12, UI.TEAL, 400.0))
		return
	var f: Dictionary = Quests.TOWER[floor]
	_detail.add_child(UI.label("第 %d 层 · 适合 %d 级" % [floor + 1, _floor_level(f)], 12, UI.INK))
	_detail.add_child(PanelBase.wrap_label("对手：" + _enemy_text(f.get("enemies", [])), 11, UI.INK, 400.0))
	_detail.add_child(PanelBase.wrap_label("首通奖励：" + _reward_line(f.get("rewards", {})), 11, UI.INK_SOFT, 400.0))
	var b := UI.button("挑  战", 13, Vector2(120, 24))
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void: challenge.emit("tower", floor))
	_detail.add_child(b)


func _floor_level(f: Dictionary) -> int:
	var lv := 1
	for e: Variant in (f.get("enemies", []) as Array):
		if typeof(e) == TYPE_ARRAY and (e as Array).size() >= 2:
			lv = maxi(lv, int((e as Array)[1]))
	return lv


func _enemy_text(list: Array) -> String:
	var names: Array[String] = []
	for e: Variant in list:
		if typeof(e) == TYPE_ARRAY and (e as Array).size() >= 2:
			names.append("%s Lv.%d" % [str(Bestiary.SPECIES.get(str((e as Array)[0]), {}).get("name", (e as Array)[0])), int((e as Array)[1])])
	return "、".join(names)


func _detail_arena() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_detail.add_child(row)
	for i in Quests.ARENA.size():
		var t: Dictionary = Quests.ARENA[i]
		var b := UI.button("%s%s" % ["▶ " if i == _sel else "", str(t.get("name", ""))], 11, Vector2(110, 22))
		b.pressed.connect(func() -> void:
			_sel = i
			refresh())
		row.add_child(b)
	var t: Dictionary = Game.arena_tier_def(_sel)
	if t.is_empty():
		return
	var wins := int(Game.arena_wins.get(str(t.get("id", str(_sel))), 0))
	_detail.add_child(PanelBase.wrap_label("对手：" + _enemy_text(t.get("enemies", [])), 12, UI.INK, 400.0))
	_detail.add_child(UI.label("已胜 %d 场" % wins, 11, UI.TEAL if wins > 0 else UI.INK_SOFT))
	_detail.add_child(PanelBase.wrap_label(("首胜奖励：" if wins == 0 else "再胜奖励：") + _reward_line(t.get("rewards", {})), 11, UI.INK_SOFT, 400.0))
	var b := UI.button("挑  战", 13, Vector2(120, 24))
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void: challenge.emit("arena", _sel))
	_detail.add_child(b)
