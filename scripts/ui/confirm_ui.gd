class_name ConfirmUI
extends Control
## 确认框：返回标题、覆盖存档这类"点了就回不去"的操作先问一句。
## 键盘 / 手柄默认选中"取消", Esc 也算取消。

signal closed

var _text: Label
var _yes: Button
var _no: Button
var _on_yes := Callable()
var _on_no := Callable()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()


func is_open() -> bool:
	return visible


## on_yes / on_no 可以为空; 任何一个被触发后都会先关闭面板
func open(text: String, yes_text := "确定", no_text := "取消", on_yes := Callable(), on_no := Callable()) -> void:
	_text.text = text
	_yes.text = yes_text
	_no.text = no_text
	_on_yes = on_yes
	_on_no = on_no
	visible = true
	_no.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		_answer(false)


func _answer(yes: bool) -> void:
	if not visible:
		return
	visible = false
	var cb := _on_yes if yes else _on_no
	_on_yes = Callable()
	_on_no = Callable()
	closed.emit()
	if cb.is_valid():
		cb.call()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.parchment(16))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_text = UI.label("", 14, UI.INK)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.custom_minimum_size = Vector2(240, 0)
	box.add_child(_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_yes = UI.button("确定", 13, Vector2(96, 24))
	_yes.pressed.connect(func() -> void: _answer(true))
	row.add_child(_yes)
	_no = UI.button("取消", 13, Vector2(96, 24))
	_no.pressed.connect(func() -> void: _answer(false))
	row.add_child(_no)
