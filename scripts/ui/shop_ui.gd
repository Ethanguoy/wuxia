class_name ShopUI
extends Control
## 商店面板：货架来自物品表 Items.SHOPS（铁匠铺 / 猎户行囊 / 回春堂 / 神兵阁 / 宝石斋）。

signal closed

var _shop_id := "smith"
var _title: Label
var _coin: Label
var _list: VBoxContainer
var _msg: Label
var _close: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()


func is_open() -> bool:
	return visible


func open(title := "杂货铺", shop_id := "smith") -> void:
	_shop_id = shop_id
	_title.text = title
	_msg.text = ""
	_msg.add_theme_color_override("font_color", UI.INK_SOFT)
	_refresh()
	visible = true


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		close()


func _refresh() -> void:
	_coin.text = str(Game.coins)
	PanelBase.clear(_list)
	var first := true
	for id: String in Game.shop_goods(_shop_id):
		var legacy := Game.is_upgrade(id)
		var name := str(Game.good(id).get("name", id)) if legacy else Items.name_of(id)
		var desc := str(Game.good(id).get("desc", "")) if legacy else str(Items.def(id).get("desc", ""))
		var price := Game.price_of(id)
		var owned := ""
		if legacy:
			owned = "  已购 %d" % int(Game.upgrades.get(id, 0))
		elif Items.type_of(id) != "gear":
			owned = "  现有 %d" % Game.item_count(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		if not legacy:
			row.add_child(PanelBase.item_icon(id, 18))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.custom_minimum_size = Vector2(196, 0)
		col.add_child(UI.label(name, 13, UI.INK, true))
		var dl := UI.label(desc, 10, UI.INK_SOFT)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(dl)
		row.add_child(col)
		var pl := UI.label("%d 铜钱%s" % [price, owned], 11, UI.SEAL_RED if Game.coins >= price else UI.INK_SOFT)
		pl.custom_minimum_size = Vector2(110, 0)
		row.add_child(pl)
		var b := UI.button("购买", 11, Vector2(60, 22))
		b.disabled = Game.coins < price
		b.pressed.connect(_buy.bind(id, name))
		row.add_child(b)
		_list.add_child(row)
		if first and not b.disabled:
			b.grab_focus.call_deferred()
			first = false


func _buy(id: String, name: String) -> void:
	var r := Game.buy(id)
	if bool(r.get("ok", false)):
		_msg.text = "买下了「%s」。" % name
		_msg.add_theme_color_override("font_color", UI.TEAL)
	else:
		_msg.text = str(r.get("reason", ""))
		_msg.add_theme_color_override("font_color", UI.SEAL_RED)
	_refresh()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.parchment(12))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	_title = UI.plaque("杂货铺", 18)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	head.add_child(UI.slot(UI.MISC + "coin.png", 1))
	_coin = UI.label("0", 13, UI.INK)
	head.add_child(_coin)

	var sc := PanelBase.scroll(Vector2(470, 196))
	_list = sc[1]
	_list.add_theme_constant_override("separation", 5)
	box.add_child(sc[0])

	_msg = UI.label("", 11, UI.INK_SOFT)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_msg)

	_close = UI.button("离开（Esc）", 12, Vector2(120, 22))
	_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close.pressed.connect(close)
	box.add_child(_close)
