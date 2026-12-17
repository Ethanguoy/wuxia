class_name PauseMenu
extends Control
## Esc 暂停菜单：继续 / 保存进度 / 返回标题（先确认）/ 退出。

var _note: Label
var _note_tw: Tween
var _paused_tree := false      ## 树是不是被这个菜单暂停的 (关菜单时只解除自己造成的暂停)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 已经在树内, 必须连同偏移一起设置, 否则尺寸为 0
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()


func toggle() -> void:
	visible = not visible
	if visible:
		_paused_tree = not get_tree().paused
		get_tree().paused = true
		Audio.play_sfx("ui_click", -4.0)
		_note.modulate.a = 0.0
		var b := find_child("ResumeButton", true, false) as Button
		if b != null:
			b.grab_focus()
	elif _paused_tree:
		get_tree().paused = false
		_paused_tree = false


func _on_save() -> void:
	var ok := Game.checkpoint()
	_note.text = "进度已保存" if ok else "现在不能保存"
	_note.modulate.a = 1.0
	if ok:
		Audio.play_sfx("quest", -8.0)
	if _note_tw != null:
		_note_tw.kill()
	_note_tw = create_tween()
	_note_tw.tween_interval(1.8)
	_note_tw.tween_property(_note, "modulate:a", 0.0, 0.6)


func _on_back() -> void:
	if not is_instance_valid(Game.hud) or not Game.hud.has_method("confirm"):
		_leave()
		return
	Game.hud.confirm("回到标题界面？\n当前进度已经保存。", "回标题", "继续游戏", _leave)


func _leave() -> void:
	visible = false
	get_tree().paused = false
	Game.goto_scene(Game.SCENE_MENU)


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.parchment(20))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var title := UI.plaque("暂  停", 24)
	box.add_child(title)

	var resume := UI.button("继续游戏", 14, Vector2(140, 26))
	resume.name = "ResumeButton"
	resume.pressed.connect(toggle)
	box.add_child(resume)

	var save := UI.button("保存进度", 14, Vector2(140, 26))
	save.pressed.connect(_on_save)
	box.add_child(save)

	var back := UI.button("返回标题", 14, Vector2(140, 26))
	back.pressed.connect(_on_back)
	box.add_child(back)

	var quit := UI.button("退出游戏", 14, Vector2(140, 26))
	quit.pressed.connect(func() -> void: Game.quit_game())
	box.add_child(quit)

	_note = UI.label("", 11, UI.TEAL)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.modulate.a = 0.0
	box.add_child(_note)
