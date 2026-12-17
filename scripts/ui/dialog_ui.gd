class_name DialogUI
extends Control
## 底部对话框（羊皮纸 + 头像框）：逐字显示, E / 空格 / 鼠标左键 推进。

signal closed

const CHAR_TIME := 0.035

var _lines: Array = []
var _index := 0
var _typing := false
var _open := false
var _tw: Tween
var _blink := 0.0

var _panel: PanelContainer
var _tag: Label
var _face: Control
var _face_box: Control
var _text: RichTextLabel
var _hint: Label


func _ready() -> void:
	# 已经在树内, 必须连同偏移一起设置, 否则尺寸为 0
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build()


func is_open() -> bool:
	return _open


func open(lines: Array, speaker := "", face := "") -> void:
	if lines.is_empty():
		# 没有台词就不弹对话框了, 但"说完之后要做的事"照常执行
		Game.run_after_dialog()
		return
	if _open:
		# 上一段话还没说完就来了新的: 直接顶掉, 不重复上锁
		if _tw != null:
			_tw.kill()
	else:
		Game.lock_input("dialog")
	_lines = lines
	_index = 0
	_open = true
	visible = true
	_tag.text = speaker
	_tag.visible = speaker != ""
	if is_instance_valid(_face):
		_face.queue_free()
		_face = null
	_face_box.visible = face != ""
	if face != "":
		_face = UI.avatar(face, 2)
		_face_box.add_child(_face)
	_show_line()


func advance() -> void:
	if not _open:
		return
	if _typing:
		if _tw != null:
			_tw.kill()
		_text.visible_ratio = 1.0
		_typing = false
		return
	_index += 1
	if _index >= _lines.size():
		close()
	else:
		_show_line()


func close() -> void:
	if not _open:
		return      # 已经关过了: 不重复触发"说完之后要做的事"
	_open = false
	visible = false
	if _tw != null:
		_tw.kill()
		_tw = null
	_typing = false
	Game.unlock_input("dialog")
	closed.emit()
	Game.run_after_dialog()


func _process(delta: float) -> void:
	if _open and not _typing:
		_blink += delta
		_hint.modulate.a = 0.45 + 0.55 * absf(sin(_blink * 3.0))
	else:
		_hint.modulate.a = 0.0


func _input(event: InputEvent) -> void:
	if not _open:
		return
	var go := false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		go = mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed
	elif event.is_action_pressed("interact"):
		go = true
	if go:
		advance()
		get_viewport().set_input_as_handled()


func _show_line() -> void:
	_text.text = str(_lines[_index])
	_text.visible_ratio = 0.0
	_typing = true
	Audio.play_sfx("talk", -12.0, randf_range(0.92, 1.08))
	if _tw != null:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(_text, "visible_ratio", 1.0, maxf(0.25, _text.get_total_character_count() * CHAR_TIME))
	_tw.tween_callback(func() -> void: _typing = false)


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_panel.offset_left = 20
	_panel.offset_right = -20
	_panel.offset_top = -100
	_panel.offset_bottom = -8
	_panel.add_theme_stylebox_override("panel", UI.parchment(12))
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(row)

	# 说话人头像 (64x64 青玉框)
	_face_box = Control.new()
	_face_box.custom_minimum_size = Vector2(64, 64)
	_face_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_face_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_face_box)

	_text = RichTextLabel.new()
	_text.bbcode_enabled = false
	_text.scroll_active = false
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_override("normal_font", UI.font_body())
	_text.add_theme_font_size_override("normal_font_size", 15)
	_text.add_theme_color_override("default_color", UI.INK)
	row.add_child(_text)

	# 名字牌: 红底金字, 压在对话框左上角
	_tag = UI.plaque("", 13)
	_tag.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_tag.offset_left = 36
	_tag.offset_top = -114
	_tag.offset_bottom = -86
	add_child(_tag)

	# 继续提示
	_hint = UI.label("E / 点击 继续 ▼", 10, UI.INK_SOFT)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.offset_right = -34
	_hint.offset_left = -140
	_hint.offset_top = -26
	_hint.offset_bottom = -12
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)
