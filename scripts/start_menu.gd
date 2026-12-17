extends Control
## 启动界面：水墨背景 + 标题 + 菜单 + 序章。

const PROLOGUE := [
	"江湖路远，山水有相逢。",
	"青石村，一个不起眼的小村落。",
	"你的故事，从这里开始。",
]

var _mist: Array[TextureRect] = []
var _menu_box: VBoxContainer
var _settings: Control
var _prologue: Control
var _prologue_label: Label
var _prologue_index := -1
var _typing := false
var _in_prologue := false
var _starting := false
var _tw: Tween
var _confirm: ConfirmUI


func _ready() -> void:
	get_tree().paused = false
	Game.reset()
	Audio.play_ambient(false)
	Audio.play_music("menu")
	_build()
	_intro_animation()


func _process(delta: float) -> void:
	for i in _mist.size():
		var m := _mist[i]
		m.position.x -= delta * (7.0 + i * 4.0)
		if m.position.x < -m.size.x:
			m.position.x = 640.0


func _unhandled_input(event: InputEvent) -> void:
	if _in_prologue or _settings.visible or _starting or _confirm.is_open():
		return
	if event.is_action_pressed("ui_cancel"):
		_on_quit()


func _build() -> void:
	# 背景
	var bg := TextureRect.new()
	bg.texture = load("res://assets/art/backgrounds/menu_bg.png")
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# 流动的雾气
	for i in 2:
		var m := TextureRect.new()
		m.texture = load("res://assets/art/fx/mist.png")
		m.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		m.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		m.stretch_mode = TextureRect.STRETCH_SCALE
		m.size = Vector2(520, 180)
		m.position = Vector2(-60 + i * 300, 150 + i * 46)
		m.modulate = Color(1, 1, 1, 0.5)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(m)
		_mist.append(m)

	var vg := TextureRect.new()
	vg.texture = load(UI.MISC + "vignette.png")
	vg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	vg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vg.stretch_mode = TextureRect.STRETCH_SCALE
	vg.set_anchors_preset(Control.PRESET_FULL_RECT)
	vg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vg)

	# 标题
	var seal := TextureRect.new()
	seal.texture = load(UI.MISC + "icon.png")
	seal.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	seal.stretch_mode = TextureRect.STRETCH_SCALE
	seal.size = Vector2(30, 30)
	seal.position = Vector2(358, 62)
	seal.modulate.a = 0.92
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(seal)

	var title := UI.label("初入江湖", 76, UI.INK, true)
	title.name = "Title"
	title.position = Vector2(52, 44)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title)

	var sub := UI.label("—  青石村 · 序章  —", 15, UI.INK_SOFT)
	sub.name = "Subtitle"
	sub.position = Vector2(64, 132)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sub)

	# 菜单 (羊皮纸按钮): 有存档时多一项"继续游戏"
	_menu_box = VBoxContainer.new()
	_menu_box.position = Vector2(56, 176)
	_menu_box.add_theme_constant_override("separation", 5)
	add_child(_menu_box)
	var items := []
	if Game.has_save():
		items.append(["继续游戏", _on_continue])
	items.append(["开始游戏", _on_start])
	items.append(["游戏设置", _on_settings])
	items.append(["退出游戏", _on_quit])
	for item in items:
		var b := UI.paper_button(item[0], 21, Vector2(150, 30))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(item[1])
		_menu_box.add_child(b)
	_menu_box.get_child(0).grab_focus()

	var ver := UI.label("v0.3  ·  Godot 4", 11, Color(0.27, 0.18, 0.13, 0.7))
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ver.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ver.offset_right = -10
	ver.offset_bottom = -8
	ver.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ver)

	_build_settings()
	_build_prologue()
	_confirm = ConfirmUI.new()
	add_child(_confirm)


func _intro_animation() -> void:
	var title := find_child("Title", true, false) as Control
	var sub := find_child("Subtitle", true, false) as Control
	title.modulate.a = 0.0
	title.position.x = 40.0
	sub.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(title, "modulate:a", 1.0, 1.1)
	tw.parallel().tween_property(title, "position:x", 52.0, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(sub, "modulate:a", 1.0, 0.8)
	for i in _menu_box.get_child_count():
		var b := _menu_box.get_child(i) as Control
		b.modulate.a = 0.0
		tw.tween_property(b, "modulate:a", 1.0, 0.45)


func _build_settings() -> void:
	_settings = Control.new()
	_settings.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings.visible = false
	add_child(_settings)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.parchment(18))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var t := UI.plaque("游戏设置", 22)
	box.add_child(t)
	box.add_child(_slider_row("音乐音量", Audio.music_volume, func(v: float) -> void:
		Audio.set_music_volume(v)
		Game.save_settings()))
	box.add_child(_slider_row("音效音量", Audio.sfx_volume, func(v: float) -> void:
		Audio.set_sfx_volume(v)
		Game.save_settings()))
	var full := UI.check_box("全屏显示", 14)
	full.button_pressed = Game.is_fullscreen()
	full.toggled.connect(func(on: bool) -> void: Game.set_fullscreen(on))
	box.add_child(full)
	var back := UI.button("返回", 14, Vector2(110, 24))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func() -> void: _settings.visible = false)
	box.add_child(back)


func _slider_row(text: String, value: float, on_change: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l := UI.label(text, 14, UI.INK)
	l.custom_minimum_size = Vector2(64, 0)
	row.add_child(l)
	var s := UI.slider()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.value_changed.connect(on_change)
	row.add_child(s)
	return row


func _build_prologue() -> void:
	_prologue = Control.new()
	_prologue.set_anchors_preset(Control.PRESET_FULL_RECT)
	_prologue.visible = false
	add_child(_prologue)
	var black := ColorRect.new()
	black.color = Color(0.02, 0.02, 0.03, 1.0)
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_prologue.add_child(black)
	var img := TextureRect.new()
	img.texture = load("res://assets/art/backgrounds/prologue_bg.png")
	img.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.modulate = Color(0.62, 0.62, 0.66, 1.0)
	img.set_anchors_preset(Control.PRESET_FULL_RECT)
	_prologue.add_child(img)
	_prologue_label = UI.label("", 24, UI.PAPER, true, true)
	_prologue_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_prologue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prologue_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prologue.add_child(_prologue_label)
	var hint := UI.label("点击 / E 继续", 11, Color(0.85, 0.82, 0.74, 0.75), false, true)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.offset_right = -14
	hint.offset_bottom = -10
	_prologue.add_child(hint)


## 开始新游戏: 已有存档时先问一句 (新进度会覆盖旧存档)
func _on_start() -> void:
	if _starting or _in_prologue:
		return
	if Game.has_save():
		_confirm.open("已经有一份存档。\n开始新游戏会覆盖它，确定吗？", "重新开始", "取消", _begin_new)
		return
	_begin_new()


## 继续游戏: 读档后回到存档里记着的那张地图
func _on_continue() -> void:
	if _starting or _in_prologue:
		return
	if not Game.load_game():
		_confirm.open("这份存档读不出来（可能损坏了）。\n只能开始新游戏。", "知道了")
		return
	_starting = true
	Audio.play_sfx("ui_start", -2.0)
	Game.goto_scene(Game.scene)


func _begin_new() -> void:
	if _starting or _in_prologue:
		return
	Game.reset()
	_starting = true
	Audio.play_sfx("ui_start", -2.0)
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.6)
	await tw.finished
	# 菜单已经淡出, 恢复整屏透明度, 否则序章会跟着父节点一起透明
	modulate.a = 1.0
	_prologue.visible = true
	_prologue.modulate.a = 0.0
	var tw2 := create_tween()
	tw2.tween_property(_prologue, "modulate:a", 1.0, 0.8)
	_in_prologue = true
	_next_prologue_line()


func _on_settings() -> void:
	_settings.visible = true


func _on_quit() -> void:
	Game.quit_game()


func _next_prologue_line() -> void:
	_prologue_index += 1
	if _prologue_index >= PROLOGUE.size():
		Game.goto_scene(Game.SCENE_VILLAGE)
		return
	_prologue_label.text = PROLOGUE[_prologue_index]
	_prologue_label.visible_ratio = 0.0
	_typing = true
	if _tw != null:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(_prologue_label, "visible_ratio", 1.0, 1.3)
	_tw.tween_callback(func() -> void: _typing = false)


func _input(event: InputEvent) -> void:
	if not _in_prologue:
		return
	var go := false
	if event is InputEventMouseButton:
		go = (event as InputEventMouseButton).pressed
	elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		go = true
	if not go:
		return
	get_viewport().set_input_as_handled()
	if _typing:
		if _tw != null:
			_tw.kill()
		_prologue_label.visible_ratio = 1.0
		_typing = false
	else:
		_next_prologue_line()
