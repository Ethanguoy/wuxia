class_name WorldMapUI
extends PanelBase
## 世界地图：列出所有地图，查看介绍，已开通的可以直接传送。

var _sel := ""
var _list: VBoxContainer
var _detail: VBoxContainer


func title() -> String:
	return "天下舆图"


func _build(body: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	var sc := PanelBase.scroll(Vector2(170, 240))
	_list = sc[1]
	row.add_child(sc[0])
	_detail = VBoxContainer.new()
	_detail.custom_minimum_size = Vector2(350, 240)
	_detail.add_theme_constant_override("separation", 5)
	row.add_child(_detail)


func _on_open(_arg: String) -> void:
	_sel = Game.map_id


func refresh() -> void:
	PanelBase.clear(_list)
	PanelBase.clear(_detail)
	if not Maps.has(_sel):
		_sel = Game.map_id
	for id: String in Maps.ORDER:
		var open := Game.map_unlocked(id)
		var b := UI.button("%s%s%s" % ["▶ " if id == _sel else "   ", Maps.title_of(id), "" if open else "（未开通）"],
				11, Vector2(164, 22))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func() -> void:
			_sel = id
			refresh())
		_list.add_child(b)
	var z := Maps.def(_sel)
	var open := Game.map_unlocked(_sel)
	_detail.add_child(UI.label(Maps.title_of(_sel), 16, UI.SEAL_RED, true))
	var lv := str(z.get("level", ""))
	# 等级写的是"7-11"这样的数字才加"适合…级"; 写"安全区"之类的文字就直接显示
	var fit := " · 适合 %s 级" % lv if lv.is_valid_int() or lv.contains("-") else ""
	_detail.add_child(UI.label(("安全区" if bool(z.get("safe", false)) else "野外") + fit, 11, UI.INK_SOFT))
	_detail.add_child(PanelBase.wrap_label(str(z.get("desc", "")), 12, UI.INK, 330.0))
	if open:
		var go := UI.button("传送" if _sel != Game.map_id else "你在这里", 12, Vector2(110, 24))
		go.disabled = _sel == Game.map_id
		go.pressed.connect(_go)
		_detail.add_child(go)
	else:
		_detail.add_child(PanelBase.wrap_label("还没开通：推进主线后会解锁。", 11, UI.SEAL_RED, 330.0))


func _go() -> void:
	var id := _sel
	close_panel()
	Audio.play_sfx("ui_start", -4.0)
	Game.goto_map(id, "start")
