class_name BagUI
extends PanelBase
## 行囊面板：装备（穿 / 强化 / 镶嵌 / 出售）、丹药（使用）、材料（出售）、宝石（合成 / 出售）。

const TABS := [["gear", "装备"], ["consumable", "丹药"], ["material", "材料"], ["gem", "宝石"]]

var _tab := "gear"
var _sel := ""          ## 装备页: 装备 uid 的字符串; 其余页: 物品 id
var _who := "hero"      ## 装备给谁 / 丹药给谁
var _list: VBoxContainer
var _detail: VBoxContainer
var _msg: Label
var _coins: Label
var _pick_gem := -1     ## 正在给第几个孔挑宝石 (-1 = 没在挑)


func title() -> String:
	return "行  囊"


func _build(body: VBoxContainer) -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	body.add_child(top)
	top.add_child(PanelBase.tabs(TABS.map(func(t: Array) -> String: return str(t[0])), TABS.map(func(t: Array) -> String: return str(t[1])), _set_tab))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)
	top.add_child(UI.slot(UI.MISC + "coin.png", 1))
	_coins = UI.label("0", 12, UI.INK)
	top.add_child(_coins)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	var sc := PanelBase.scroll(Vector2(214, 226))
	_list = sc[1]
	row.add_child(sc[0])
	_detail = VBoxContainer.new()
	_detail.custom_minimum_size = Vector2(318, 226)
	_detail.add_theme_constant_override("separation", 4)
	row.add_child(_detail)

	_msg = UI.label("", 11, UI.INK_SOFT)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_msg)

	Game.inv_changed.connect(func() -> void:
		if visible:
			refresh())


func _on_open(arg: String) -> void:
	if arg != "":
		_tab = arg
		_sel = ""
		_pick_gem = -1


func _set_tab(tab: String) -> void:
	_tab = tab
	_sel = ""
	_pick_gem = -1
	_say("", false)
	refresh()


func _say(text: String, bad: bool) -> void:
	_msg.text = text
	_msg.add_theme_color_override("font_color", UI.SEAL_RED if bad else UI.TEAL)


func refresh() -> void:
	PanelBase.clear(_list)
	PanelBase.clear(_detail)
	_coins.text = str(Game.coins)
	match _tab:
		"gear":
			_list_gear()
			_detail_gear()
		"consumable":
			_list_items("consumable")
			_detail_consumable()
		"material":
			_list_items("material")
			_detail_sellable("material")
		"gem":
			_list_items("gem")
			_detail_gem()


# ---------------------------------------------------------------------
#  列表
# ---------------------------------------------------------------------
func _row_button(id: String, text: String, key: String, color := UI.INK) -> void:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(206, 22)
	b.add_theme_font_override("font", UI.font_body())
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", UI.SEAL_RED)
	b.add_theme_color_override("font_focus_color", UI.SEAL_RED)
	b.add_theme_color_override("font_pressed_color", UI.SEAL_RED)
	b.add_theme_stylebox_override("normal", UI.panel(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0))
	b.add_theme_stylebox_override("hover", UI.panel(Color(0.6, 0.45, 0.25, 0.16), Color(0.6, 0.45, 0.25, 0.4), 2, 1, 2))
	b.add_theme_stylebox_override("focus", UI.panel(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0))
	b.add_theme_stylebox_override("pressed", UI.panel(Color(0.6, 0.45, 0.25, 0.26), Color(0.6, 0.45, 0.25, 0.6), 2, 1, 2))
	b.pressed.connect(func() -> void:
		Audio.play_sfx("ui_click", -6.0)
		_sel = key
		_pick_gem = -1
		refresh())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(PanelBase.item_icon(id, 16))
	var mark := UI.label("▶" if _sel == key else " ", 10, UI.SEAL_RED)
	row.add_child(mark)
	row.add_child(b)
	_list.add_child(row)


func _list_gear() -> void:
	if Game.gear.is_empty():
		_list.add_child(UI.label("（还没有装备）", 11, UI.INK_SOFT))
	for g: Dictionary in Game.gear:
		var id := str(g["id"])
		var plus := int(g.get("plus", 0))
		var w := Game.wearer_of(int(g["uid"]))
		var text := "%s%s%s" % [Items.name_of(id), "+%d" % plus if plus > 0 else "", "  [%s]" % w.name if w != null else ""]
		_row_button(id, text, str(int(g["uid"])), Items.rarity_color(id))


func _list_items(type: String) -> void:
	var n := 0
	for id: String in Game.inv:
		if Items.type_of(id) != type or Game.item_count(id) <= 0:
			continue
		_row_button(id, "%s  ×%d" % [Items.name_of(id), Game.item_count(id)], id)
		n += 1
	if n == 0:
		_list.add_child(UI.label("（这一类还没有东西）", 11, UI.INK_SOFT))


# ---------------------------------------------------------------------
#  详情
# ---------------------------------------------------------------------
func _member_picker() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(UI.label("给", 11, UI.INK_SOFT))
	if Game.member(_who) == null or not Game.party.has(Game.member(_who)):
		_who = "hero"
	for m in Game.party:
		var b := UI.button("%s%s" % ["▶" if m.id == _who else "", m.name], 10, Vector2(54, 18))
		b.pressed.connect(func() -> void:
			_who = m.id
			refresh())
		row.add_child(b)
	_detail.add_child(row)


func _act(text: String, fn: Callable, enabled := true, width := 70.0) -> Button:
	var b := UI.button(text, 11, Vector2(width, 20))
	b.disabled = not enabled
	b.pressed.connect(fn)
	return b


func _detail_gear() -> void:
	var inst := Game.gear_by_uid(int(_sel)) if _sel != "" else {}
	if inst.is_empty():
		_detail.add_child(UI.label("选一件装备，看看怎么穿戴、强化、镶嵌。", 11, UI.INK_SOFT))
		_detail.add_child(PanelBase.wrap_label("强化需要强化石和铜钱，装备越稀有越贵。宝石要先在「宝石」页攒够，再镶进空孔里。", 10, UI.INK_SOFT, 300.0))
		return
	var uid := int(inst["uid"])
	var id := str(inst["id"])
	var plus := int(inst.get("plus", 0))
	var w := Game.wearer_of(uid)
	_detail.add_child(UI.label("%s%s   %s · %s" % [Items.name_of(id), "+%d" % plus if plus > 0 else "",
			str(Items.RARITY_NAMES[Items.rarity_of(id)]), str(Items.SLOT_NAMES.get(str(Items.def(id).get("slot", "")), ""))], 14, Items.rarity_color(id), true))
	_detail.add_child(UI.label(Items.stat_text(Items.instance_stats(inst)), 12, UI.INK))
	_detail.add_child(PanelBase.wrap_label(str(Items.def(id).get("desc", "")), 10, UI.INK_SOFT, 300.0))
	_detail.add_child(UI.label("现在：%s" % (w.name + " 穿着" if w != null else "没人穿"), 11, UI.INK_SOFT))

	# 强化
	var cost := Items.enhance_cost(id, plus)
	var can := plus < Items.MAX_PLUS and Game.coins >= int(cost["coins"]) and Game.item_count(Items.ENHANCE_STONE) >= int(cost["stones"])
	var erow := HBoxContainer.new()
	erow.add_theme_constant_override("separation", 6)
	erow.add_child(_act("强化 +%d" % (plus + 1), _enhance.bind(uid), can))
	erow.add_child(UI.label("铜钱 %d · 强化石 %d（现有 %d）" % [int(cost["coins"]), int(cost["stones"]), Game.item_count(Items.ENHANCE_STONE)],
			10, UI.INK if can else UI.SEAL_RED))
	_detail.add_child(erow)

	# 宝石孔
	var gems: Array = inst.get("gems", [])
	var sockets := Items.sockets_of(id)
	if sockets > 0:
		var srow := HBoxContainer.new()
		srow.add_theme_constant_override("separation", 4)
		srow.add_child(UI.label("宝石孔", 10, UI.INK_SOFT))
		for i in sockets:
			var g := str(gems[i]) if i < gems.size() else ""
			var label := Items.name_of(g) if g != "" else "空孔"
			srow.add_child(_act(label, _socket_click.bind(uid, i, g), true, 62.0 if g != "" else 44.0))
		_detail.add_child(srow)
		if _pick_gem >= 0:
			var pick := HBoxContainer.new()
			pick.add_theme_constant_override("separation", 4)
			var any := false
			for gid: String in Game.inv:
				if Items.type_of(gid) == "gem" and Game.item_count(gid) > 0:
					pick.add_child(_act("%s ×%d" % [Items.name_of(gid), Game.item_count(gid)], _socket_put.bind(uid, _pick_gem, gid), true, 84.0))
					any = true
			if not any:
				pick.add_child(UI.label("背包里没有宝石（宝石斋有卖）", 10, UI.SEAL_RED))
			_detail.add_child(pick)
		elif plus >= 0:
			_detail.add_child(UI.label("点空孔可以镶宝石，点已有的宝石可以取下来。", 10, UI.INK_SOFT))

	# 穿戴 / 出售
	_member_picker()
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 6)
	var target := Game.member(_who)
	if w == null:
		arow.add_child(_act("装备给 %s" % (target.name if target != null else ""), _equip.bind(uid), target != null, 96.0))
	else:
		arow.add_child(_act("卸下", _unequip.bind(w, str(Items.def(id).get("slot", ""))), true, 64.0))
	var price := int(round(Items.sell_price(id) * (1.0 + 0.3 * plus)))
	arow.add_child(_act("出售 (%d)" % price, _sell_gear.bind(uid), w == null, 96.0))
	_detail.add_child(arow)


func _detail_consumable() -> void:
	if not Items.has(_sel) or Game.item_count(_sel) <= 0:
		_detail.add_child(UI.label("选一样丹药。", 11, UI.INK_SOFT))
		_detail.add_child(PanelBase.wrap_label("丹药在地图上可以直接吃（回气血、回法力）；战斗中能用的会更多，包括复活和清状态。", 10, UI.INK_SOFT, 300.0))
		return
	var u: Dictionary = Items.def(_sel).get("use", {})
	var kind := str(u.get("kind", ""))
	_detail.add_child(UI.label("%s   ×%d" % [Items.name_of(_sel), Game.item_count(_sel)], 14, UI.INK, true))
	_detail.add_child(PanelBase.wrap_label(str(Items.def(_sel).get("desc", "")), 11, UI.INK, 300.0))
	_member_picker()
	var m := Game.member(_who)
	var usable := m != null and (kind == "heal" or kind == "mp")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(_act("给 %s 使用" % (m.name if m != null else ""), _use.bind(m), usable, 110.0))
	row.add_child(_act("出售 1 个 (%d)" % Items.sell_price(_sel), _sell.bind(_sel, 1), true, 110.0))
	_detail.add_child(row)
	if not usable:
		_detail.add_child(UI.label("这种丹药只能在战斗中用。", 10, UI.INK_SOFT))


func _detail_sellable(type: String) -> void:
	if not Items.has(_sel) or Game.item_count(_sel) <= 0:
		_detail.add_child(UI.label("选一样材料。", 11, UI.INK_SOFT))
		_detail.add_child(PanelBase.wrap_label("材料是打怪掉的，可以卖钱；强化石在「装备」页强化时用。", 10, UI.INK_SOFT, 300.0))
		return
	var n := Game.item_count(_sel)
	_detail.add_child(UI.label("%s   ×%d" % [Items.name_of(_sel), n], 14, UI.INK, true))
	_detail.add_child(PanelBase.wrap_label(str(Items.def(_sel).get("desc", "")), 11, UI.INK, 300.0))
	if type == "material":
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.add_child(_act("出售 1 个 (%d)" % Items.sell_price(_sel), _sell.bind(_sel, 1), true, 110.0))
		row.add_child(_act("全部出售 (%d)" % (Items.sell_price(_sel) * n), _sell.bind(_sel, n), n > 1, 130.0))
		_detail.add_child(row)


func _detail_gem() -> void:
	if not Items.has(_sel) or Game.item_count(_sel) <= 0:
		_detail.add_child(UI.label("选一颗宝石。", 11, UI.INK_SOFT))
		_detail.add_child(PanelBase.wrap_label("宝石在「装备」页镶进装备的孔里。%d 颗同阶的可以合成一颗高一阶的。" % Items.GEM_MERGE, 10, UI.INK_SOFT, 300.0))
		return
	var n := Game.item_count(_sel)
	_detail.add_child(UI.label("%s   ×%d" % [Items.name_of(_sel), n], 14, UI.INK, true))
	_detail.add_child(UI.label(Items.stat_text({"%s" % str(Items.def(_sel).get("stat", "")): int(Items.def(_sel).get("value", 0))}), 12, UI.TEAL))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var nxt := Items.gem_next(_sel)
	row.add_child(_act("合成 → %s" % (Items.name_of(nxt) if nxt != "" else "已到顶"), _merge.bind(_sel), nxt != "" and n >= Items.GEM_MERGE, 150.0))
	row.add_child(_act("出售 (%d)" % Items.sell_price(_sel), _sell.bind(_sel, 1), true, 90.0))
	_detail.add_child(row)
	_detail.add_child(UI.label("合成需要 %d 颗，现在有 %d 颗。" % [Items.GEM_MERGE, n], 10, UI.INK_SOFT))


# ---------------------------------------------------------------------
#  操作
# ---------------------------------------------------------------------
func _result(r: Dictionary, ok_text: String) -> void:
	_say(ok_text if bool(r.get("ok", false)) else str(r.get("reason", "操作失败")), not bool(r.get("ok", false)))
	refresh()


func _enhance(uid: int) -> void:
	_result(Game.enhance(uid), "强化成功！")


func _socket_click(uid: int, index: int, gem: String) -> void:
	if gem != "":
		_result(Game.unsocket_gem(uid, index), "宝石取下来了。")
	else:
		_pick_gem = -1 if _pick_gem == index else index
		refresh()


func _socket_put(uid: int, index: int, gem_id: String) -> void:
	_pick_gem = -1
	_result(Game.socket_gem(uid, index, gem_id), "镶好了。")


func _equip(uid: int) -> void:
	if Game.equip(Game.member(_who), uid):
		_say("装备好了。", false)
	else:
		_say("装备不了。", true)
	refresh()


func _unequip(m: Game.Member, slot: String) -> void:
	Game.unequip(m, slot)
	_say("卸下来了。", false)
	refresh()


func _sell_gear(uid: int) -> void:
	var r := Game.sell_gear(uid)
	_sel = ""
	_result(r, "卖掉了，得到 %d 铜钱。" % int(r.get("coins", 0)))


func _sell(id: String, n: int) -> void:
	_result(Game.sell_item(id, n), "卖掉了。")


func _use(m: Game.Member) -> void:
	_result(Game.use_item_on(m, _sel), "用掉了。")


func _merge(id: String) -> void:
	_result(Game.merge_gems(id), "合成好了！")
