class_name UI
extends RefCounted
## 界面小工具：像素仙侠 UI 皮肤（XianxiaUI 素材包的九宫格与图标）+ 统一字体与配色。
## 面板 / 按钮 / 血条 / 头像框 / 滑杆都从这里拿, 想换皮只改这一个文件。
## 贴图都在 assets/art/ui/ 下: panels(面板) menu(横幅与八卦) slots(格子) bars(血条)
## buttons(图标按钮) cursor(指针) checkbox slider misc(铜钱 / 剑 / 印章 / 暗角)

const DIR := "res://assets/art/ui/"
const MISC := "res://assets/art/ui/misc/"

const INK := Color(0.27, 0.18, 0.13)       ## 羊皮纸上的正文色
const INK_SOFT := Color(0.50, 0.40, 0.30)  ## 次要说明
const SEAL_RED := Color(0.64, 0.16, 0.15)  ## 印章红
const PAPER := Color(0.97, 0.94, 0.86)     ## 亮底色 (深色面板上的字)
const GOLD := Color(0.95, 0.78, 0.38)      ## 金
const TEAL := Color(0.20, 0.49, 0.49)      ## 青玉
const DARK := Color(0.08, 0.07, 0.08, 0.86)

## 生命 / 法力 / 经验(倒计时) 条的颜色名 -> 填充贴图名
const BAR_KINDS := {"hp": "hp", "mp": "mp", "exp": "exp"}
const BAR_SIZES := [Vector2(96, 16), Vector2(64, 10), Vector2(624, 10)]

static var _font_title: Font
static var _font_body: Font
static var _cache := {}


static func tex(sub: String) -> Texture2D:
	if not _cache.has(sub):
		var path := DIR + sub
		if not ResourceLoader.exists(path):
			push_error("[UI] 缺少界面贴图: " + path)
			return null
		_cache[sub] = load(path)
	return _cache[sub]


static func font_title() -> Font:
	if _font_title == null:
		_font_title = load("res://assets/fonts/MaShanZheng-Regular.ttf")
	return _font_title


static func font_body() -> Font:
	if _font_body == null:
		_font_body = load("res://assets/fonts/LXGWWenKai-Regular.ttf")
	return _font_body


# =====================================================================
#  样式
# =====================================================================
## 九宫格贴图样式
static func nine(sub: String, margin: int, pad := 0, tint := Color.WHITE) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex(sub)
	sb.set_texture_margin_all(margin)
	sb.set_content_margin_all(pad)
	sb.modulate_color = tint
	return sb


## 羊皮纸面板 (对话框 / 提示 / 战报)
static func parchment(pad := 10, tint := Color.WHITE) -> StyleBoxTexture:
	return nine("panels/dialog_box.png", 12, pad, tint)


## 深色半透明面板 (压在战斗台等画面上时用)
static func panel(bg := DARK, border := GOLD, radius := 3, border_width := 1, pad := 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


# =====================================================================
#  文字
# =====================================================================
static func label(text: String, size := 14, color := INK, title := false, shadow := false) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font_title() if title else font_body())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if shadow:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
		l.add_theme_constant_override("shadow_offset_x", 1)
		l.add_theme_constant_override("shadow_offset_y", 1)
	return l


## 红底金字的小牌: 标题、说话人名字
static func plaque(text: String, size := 13, color := GOLD) -> Label:
	var l := label(text, size, color, true)
	l.add_theme_stylebox_override("normal", nine("panels/title_plaque.png", 6, 5))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


## 羊皮纸小标签: 交互提示、名字牌、提示条 (尺寸随文字伸缩)
static func chip(text: String, size := 12, color := INK) -> Label:
	var l := label(text, size, color)
	l.add_theme_stylebox_override("normal", parchment(5))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


# =====================================================================
#  控件
# =====================================================================
## 青玉按钮 (按下变红底)
static func button(text: String, size := 14, min_size := Vector2(116, 24)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_override("font", font_body())
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", PAPER)
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.97, 0.86))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.97, 0.86))
	b.add_theme_color_override("font_pressed_color", GOLD)
	b.add_theme_color_override("font_disabled_color", Color(0.92, 0.92, 0.88, 0.55))
	var normal := nine("panels/portrait_frame.png", 6, 5, Color(0.86, 0.86, 0.86))
	var hover := nine("panels/portrait_frame.png", 6, 5)
	var pressed := nine("panels/title_plaque.png", 6, 5)
	var disabled := nine("panels/portrait_frame.png", 6, 5, Color(0.6, 0.6, 0.6, 0.7))
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.pressed.connect(func() -> void: Audio.play_sfx("ui_click"))
	b.mouse_entered.connect(func() -> void: Audio.play_sfx("ui_move", -10.0))
	return b


## 羊皮纸按钮 (亮底上用: 主菜单), 文字用墨色
static func paper_button(text: String, size := 20, min_size := Vector2(150, 30), title := true) -> Button:
	var b := button(text, size, min_size)
	b.add_theme_font_override("font", font_title() if title else font_body())
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", SEAL_RED)
	b.add_theme_color_override("font_focus_color", SEAL_RED)
	b.add_theme_color_override("font_pressed_color", GOLD)
	var normal := parchment(6, Color(0.96, 0.94, 0.88, 0.92))
	var hover := parchment(6)
	var disabled := parchment(6, Color(0.8, 0.8, 0.8, 0.7))
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_stylebox_override("disabled", disabled)
	return b


## 图标按钮: kind 取 close / confirm / back, px 为放大倍数 (原图 16x16)
static func icon_button(kind: String, px := 2) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = tex("buttons/button_%s.png" % kind)
	b.texture_pressed = tex("buttons/button_%s_pressed.png" % kind)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.custom_minimum_size = Vector2(16, 16) * px
	b.pressed.connect(func() -> void: Audio.play_sfx("ui_click"))
	return b


## 血条 / 法力条 / 经验条。kind: hp / mp / exp; size 必须是 BAR_SIZES 之一
static func bar(kind: String, size := Vector2(96, 16)) -> TextureProgressBar:
	var b := TextureProgressBar.new()
	b.nine_patch_stretch = false
	b.fill_mode = TextureProgressBar.FILL_LEFT_TO_RIGHT
	var under := "bars/frame_%dx%d.png" % [size.x, size.y]
	var fill := "bars/fill_%s_%dx%d.png" % [BAR_KINDS.get(kind, kind), size.x, size.y]
	if not ResourceLoader.exists(DIR + under) or not ResourceLoader.exists(DIR + fill):
		push_error("[UI] 缺少血条贴图 (类型 %s, 尺寸 %s): 现有尺寸 %s" % [kind, str(size), str(BAR_SIZES)])
	b.texture_under = tex(under)
	b.texture_progress = tex(fill)
	b.texture_progress_offset = Vector2(maxf(1.0, roundf(size.x / 48.0)), maxf(2.0, roundf(size.y / 4.0)))
	b.custom_minimum_size = size
	b.size = size
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


## 头像框: 青玉边框 (36x36) 放大 px 倍, 里面贴头像 face (characters/faces 里的 96x96)
static func avatar(face: String, px := 2) -> Control:
	var frame := NinePatchRect.new()
	frame.texture = tex("panels/portrait_frame.png")
	frame.set_patch_margin(SIDE_LEFT, 6)
	frame.set_patch_margin(SIDE_TOP, 6)
	frame.set_patch_margin(SIDE_RIGHT, 6)
	frame.set_patch_margin(SIDE_BOTTOM, 6)
	frame.custom_minimum_size = Vector2(36, 36) * px
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner := Control.new()
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.offset_left = 6 * px
	inner.offset_top = 6 * px
	inner.offset_right = -6 * px
	inner.offset_bottom = -6 * px
	inner.clip_contents = true
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(inner)
	var pic := TextureRect.new()
	pic.texture = _picture(face, "头像")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(pic)
	return frame


## 物品格 (20x20 的木框格子), 用来放铜钱 / 剑这类小图标
static func slot(icon: String, px := 2) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", nine("slots/item_slot.png", 5, 5 * px))
	p.custom_minimum_size = Vector2(20, 20) * px
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := TextureRect.new()
	pic.texture = _picture(icon, "图标")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(pic)
	return p


## 读一张头像 / 图标; 文件缺失时报错并返回 null (框还在, 只是里面是空的)
static func _picture(path: String, what: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		push_error("[UI] 缺少%s: %s" % [what, path])
		return null
	return load(path)


## 八卦小图标 (15x15): 做属性行前的装饰, index 1-6
static func gem(index: int, px := 1) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex("menu/bagua_gem_%d.png" % clampi(index, 1, 6))
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(15, 15) * px
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## 音量滑杆 (像素轨道 + 圆钮)
static func slider(min_size := Vector2(160, 18)) -> HSlider:
	var s := HSlider.new()
	s.custom_minimum_size = min_size
	var track := nine("slider/slider_track.png", 2)
	# Slider 只把样式盒画成 "最小尺寸" 那么高, 而 StyleBoxTexture 的最小尺寸只看 content_margin,
	# 所以要显式给上下留白, 否则轨道高度为 0 看不见。
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	s.add_theme_stylebox_override("slider", track)
	for k in ["grabber_area", "grabber_area_highlight"]:
		var fill := nine("slider/slider_fill.png", 2)
		fill.content_margin_top = 3
		fill.content_margin_bottom = 3
		s.add_theme_stylebox_override(k, fill)
	s.add_theme_icon_override("grabber", tex("slider/slider_knob.png"))
	s.add_theme_icon_override("grabber_highlight", tex("slider/slider_knob_pressed.png"))
	s.add_theme_icon_override("grabber_disabled", tex("slider/slider_knob.png"))
	return s


## 像素勾选框开关 (全屏这类开关)
static func check_box(text: String, size := 14) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.add_theme_font_override("font", font_body())
	c.add_theme_font_size_override("font_size", size)
	c.add_theme_color_override("font_color", INK)
	c.add_theme_icon_override("checked", tex("checkbox/checkbox_on.png"))
	c.add_theme_icon_override("unchecked", tex("checkbox/checkbox_off.png"))
	return c


## 鼠标指针换成毛笔 (2 倍图, 640x360 视口在 2x 窗口里正好清晰)
static func use_brush_cursor() -> void:
	var cur := tex("cursor/cursor_2x.png")
	Input.set_custom_mouse_cursor(cur, Input.CURSOR_ARROW, Vector2(10, 4))
	Input.set_custom_mouse_cursor(cur, Input.CURSOR_POINTING_HAND, Vector2(10, 4))
