class_name ShopUI
extends Control
## 商店面板：铁匠铺与猎户共用。货架在 Game.GOODS, 永久强化每买一次涨价。

signal closed

var _title: Label
var _coin: Label
var _list: VBoxContainer
var _msg: Label
var _buttons: Array[Button] = []
var _close: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()


func is_open() -> bool:
	return visible


func open(title := "杂货铺") -> void:
	_title.text = title
	_msg.text = "铜钱不够就先去荒野打几只野兽。"
	_msg.add_theme_color_override("font_color", UI.INK_SOFT)
	_refresh()
	visible = true
	if not _buttons.is_empty():
		_buttons[0].grab_focus()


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
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_buttons.clear()
	var first := true
	for g: Dictionary in Game.GOODS:
		var id := str(g.get("id", ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.custom_minimum_size = Vector2(220, 0)
		col.add_child(UI.label(str(g.get("name", id)), 14, UI.INK, true))
		col.add_child(UI.label(str(g.get("desc", "")), 10, UI.INK_SOFT))
		row.add_child(col)
		var price := Game.price_of(id)
		var owned := ""
		if Game.is_upgrade(id):
			owned = "  已购 %d" % int(Game.upgrades.get(id, 0))
		elif id == Game.ITEM_ID:
			owned = "  现有 %d" % Game.items
		var pl := UI.label("%d 铜钱%s" % [price, owned], 12, UI.SEAL_RED if Game.coins >= price else UI.INK_SOFT)
		pl.custom_minimum_size = Vector2(120, 0)
		row.add_child(pl)
		var b := UI.button("购买", 12, Vector2(64, 22))
		b.disabled = Game.coins < price
		b.pressed.connect(_buy.bind(id))
		row.add_child(b)
		_list.add_child(row)
		_buttons.append(b)
		if first and not b.disabled:
			b.grab_focus.call_deferred()
			first = false
	if first and not _buttons.is_empty():
		_buttons[0].grab_focus.call_deferred()


func _buy(id: String) -> void:
	var r := Game.buy(id)
	if bool(r.get("ok", false)):
		var g := Game.good(id)
		_msg.text = "买下了「%s」。" % str(g.get("name", ""))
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
	panel.add_theme_stylebox_override("panel", UI.parchment(14))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	panel.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	_title = UI.plaque("杂货铺", 20)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	head.add_child(UI.slot(UI.MISC + "coin.png", 1))
	_coin = UI.label("0", 14, UI.INK)
	head.add_child(_coin)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	box.add_child(_list)

	_msg = UI.label("", 11, UI.INK_SOFT)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_msg)

	_close = UI.button("离开（Esc）", 12, Vector2(120, 22))
	_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close.pressed.connect(close)
	box.add_child(_close)
