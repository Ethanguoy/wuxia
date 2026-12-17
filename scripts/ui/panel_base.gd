class_name PanelBase
extends Control
## 全屏弹出的功能面板的底座: 半透明暗底 + 居中的羊皮纸 + 牌匾标题 + 关闭按钮。
## 打开时暂停场景 (地图上的野兽、主角都不动), 关闭时恢复。
## 子类实现: title() / _build(body) / _on_open(arg) / refresh()

var _paused_tree := false
var _body: VBoxContainer
var _title_label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_frame()


func _build_frame() -> void:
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
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	panel.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	_title_label = UI.plaque(title(), 17)
	head.add_child(_title_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(spacer)
	var close := UI.button("关闭", 11, Vector2(52, 20))
	close.pressed.connect(close_panel)
	head.add_child(close)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 5)
	col.add_child(_body)
	_build(_body)


## 面板标题
func title() -> String:
	return "面板"


## 搭内容 (只调用一次)
func _build(_body: VBoxContainer) -> void:
	pass


## 打开时带的参数 (比如要显示哪个分页)
func _on_open(_arg: String) -> void:
	pass


## 每次打开 / 数据变化时刷新内容
func refresh() -> void:
	pass


func is_open() -> bool:
	return visible


func open_panel(arg := "") -> void:
	if visible:
		return
	visible = true
	_paused_tree = not get_tree().paused
	get_tree().paused = true
	Audio.play_sfx("ui_click", -4.0)
	_on_open(arg)
	refresh()


func close_panel() -> void:
	if not visible:
		return
	visible = false
	Audio.play_sfx("ui_click", -6.0)
	if _paused_tree:
		get_tree().paused = false
	_paused_tree = false


func toggle() -> void:
	if visible:
		close_panel()
	else:
		open_panel()


# ---------------------------------------------------------------------
#  给子类用的小工具
# ---------------------------------------------------------------------
## 清掉一个容器里的所有子节点 (列表刷新前调用)
static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


## 一个可滚动的列表区域
static func scroll(min_size: Vector2) -> Array:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = min_size
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 3)
	sc.add_child(list)
	return [sc, list]


## 一排分页标签; 返回 [HBoxContainer, 当前选中页的回调]. on_pick(tab_id)
static func tabs(ids: Array, names: Array, on_pick: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	for i in ids.size():
		var b := UI.button(str(names[i]), 11, Vector2(54, 20))
		b.pressed.connect(on_pick.bind(str(ids[i])))
		row.add_child(b)
	return row


## 物品图标: 一个带品质色边框的小方块, 中间是物品的字 (剑 / 甲 / 丹 / 材 / 宝)
static func item_icon(id: String, px := 18) -> PanelContainer:
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	var col := Items.rarity_color(id) if Items.type_of(id) == "gear" else Color(0.45, 0.38, 0.30)
	sb.bg_color = Color(col.r * 0.28, col.g * 0.28, col.b * 0.28, 0.95)
	sb.border_color = col.lightened(0.25)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.set_content_margin_all(0)
	box.add_theme_stylebox_override("panel", sb)
	box.custom_minimum_size = Vector2(px, px)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var g := UI.label(Items.glyph_of(id), 11, Color(1.0, 0.96, 0.86), true)
	g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(g)
	return box


## 一行说明文字, 超过宽度自动折行
static func wrap_label(text: String, size := 11, color := UI.INK, width := 190.0) -> Label:
	var l := UI.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	return l
