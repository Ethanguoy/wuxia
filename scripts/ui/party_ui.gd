class_name PartyUI
extends PanelBase
## 队伍面板：左侧是全队名单（阵上 / 待命），右侧是选中角色的属性、加点、武技、装备与上阵调整。

const ATTRS := [["hp", "生命"], ["atk", "武力"], ["mp", "法力"], ["spd", "速度"]]

var _sel := "hero"
var _list: VBoxContainer
var _detail: VBoxContainer


func title() -> String:
	return "队  伍"


func _build(body: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	var sc := PanelBase.scroll(Vector2(160, 252))
	_list = sc[1]
	row.add_child(sc[0])
	_detail = VBoxContainer.new()
	_detail.custom_minimum_size = Vector2(368, 252)
	_detail.add_theme_constant_override("separation", 4)
	row.add_child(_detail)
	Game.party_changed.connect(func() -> void:
		if visible:
			refresh())


func refresh() -> void:
	PanelBase.clear(_list)
	PanelBase.clear(_detail)
	var m := Game.member(_sel)
	if m == null:
		_sel = "hero"
		m = Game.member("hero")
	if m == null:
		return
	for who in Game.all_members():
		var on := Game.party.has(who)
		var b := UI.button("%s%s Lv.%d %s" % ["▶" if who.id == _sel else "  ", who.name, who.level, "阵上" if on else "待命"],
				11, Vector2(152, 22))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_pick.bind(who.id))
		_list.add_child(b)
	_build_detail(m)


func _pick(id: String) -> void:
	_sel = id
	refresh()


func _build_detail(m: Game.Member) -> void:
	# 头像 + 名字 / 等级 / 经验
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	_detail.add_child(head)
	head.add_child(UI.avatar(Game.art(m.id, "face"), 1))
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", 0)
	who.add_child(UI.label("%s  Lv.%d" % [m.name, m.level], 15, UI.SEAL_RED, true))
	var exp_text := "已满级" if m.level >= Game.MAX_LEVEL else "经验 %d / %d" % [m.exp, m.exp_needed()]
	who.add_child(UI.label(exp_text, 11, UI.INK_SOFT))
	head.add_child(who)

	# 属性 (有可加点时多出 + 号)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 2)
	_detail.add_child(grid)
	var entries := [
		["生命", "%d / %d" % [m.hp, Game.max_hp_of(m)], "hp"],
		["法力", "%d / %d" % [m.mp, Game.max_mp_of(m)], "mp"],
		["武力", str(Game.atk_of(m)), "atk"],
		["防御", str(Game.def_of(m)), ""],
		["速度", str(Game.spd_of(m)), "spd"],
		["暴击", "%d%%" % Game.crit_of(m), ""],
	]
	for e: Array in entries:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 3)
		cell.add_child(UI.label(str(e[0]), 11, UI.INK_SOFT))
		cell.add_child(UI.label(str(e[1]), 12, UI.INK))
		if str(e[2]) != "" and m.points > 0:
			var plus := UI.button("+", 11, Vector2(18, 16))
			plus.pressed.connect(_add_point.bind(m, str(e[2])))
			cell.add_child(plus)
		grid.add_child(cell)
	if m.points > 0:
		_detail.add_child(UI.label("有 %d 点可以加" % m.points, 11, UI.TEAL))

	# 装备
	var gear_row := HBoxContainer.new()
	gear_row.add_theme_constant_override("separation", 6)
	_detail.add_child(gear_row)
	for slot: String in Items.SLOTS:
		var uid := int(m.equip.get(slot, 0))
		var inst := Game.gear_by_uid(uid)
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 3)
		cell.add_child(UI.label(str(Items.SLOT_NAMES[slot]), 10, UI.INK_SOFT))
		if inst.is_empty():
			cell.add_child(UI.label("空", 11, UI.INK_SOFT))
		else:
			var gid := str(inst["id"])
			cell.add_child(PanelBase.item_icon(gid, 16))
			var plus := int(inst.get("plus", 0))
			cell.add_child(UI.label(Items.name_of(gid) + ("+%d" % plus if plus > 0 else ""), 11, Items.rarity_color(gid)))
		gear_row.add_child(cell)
	var bag := UI.button("行囊", 10, Vector2(44, 18))
	bag.pressed.connect(func() -> void:
		if is_instance_valid(Game.hud):
			Game.hud.open_bag("gear"))
	gear_row.add_child(bag)

	# 武技
	_detail.add_child(UI.label("武技", 12, UI.SEAL_RED, true))
	var learned := Game.skills_of(m)
	if learned.is_empty():
		_detail.add_child(UI.label("（还没学会武技）", 10, UI.INK_SOFT))
	for s: Dictionary in learned:
		var cost := int(s.get("cost", 0))
		var line := "%s%s  %s" % [str(s.get("name", "")), "（耗蓝 %d）" % cost if cost > 0 else "", str(s.get("desc", ""))]
		_detail.add_child(PanelBase.wrap_label(line, 10, UI.INK, 360.0))
	var nxt := Skills.next_learn(m.id, m.level)
	if not nxt.is_empty():
		_detail.add_child(UI.label("下一招：%d 级学会「%s」" % [int(nxt["level"]), str(nxt["name"])], 10, UI.INK_SOFT))

	# 上阵调整
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 6)
	acts.alignment = BoxContainer.ALIGNMENT_CENTER
	_detail.add_child(acts)
	var on := Game.party.has(m)
	var toggle := UI.button("下阵" if on else "上阵", 11, Vector2(64, 20))
	toggle.disabled = (m.id == "hero") or (not on and Game.party.size() >= Game.MAX_ACTIVE)
	toggle.pressed.connect(_set_active.bind(m.id, not on))
	acts.add_child(toggle)
	var up := UI.button("前移", 11, Vector2(64, 20))
	up.disabled = not on or Game.party[0] == m
	up.pressed.connect(_move.bind(m.id, -1))
	acts.add_child(up)
	var down := UI.button("后移", 11, Vector2(64, 20))
	down.disabled = not on or Game.party[Game.party.size() - 1] == m
	down.pressed.connect(_move.bind(m.id, 1))
	acts.add_child(down)
	acts.add_child(UI.label("阵上最多 %d 人，排在前面的是队长" % Game.MAX_ACTIVE, 10, UI.INK_SOFT))


func _add_point(m: Game.Member, attr: String) -> void:
	Game.allocate(m, attr)
	refresh()


func _set_active(id: String, on: bool) -> void:
	if not Game.set_active(id, on):
		Audio.play_sfx("ui_move", -4.0)
	refresh()


func _move(id: String, delta: int) -> void:
	Game.move_in_party(id, delta)
	refresh()
