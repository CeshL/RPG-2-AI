class_name UiNinePatchTheme
extends RefCounted
## 统一像素九宫格 UI 样式工厂（接入 res://assets/ui/*.png，缺图自动回退 StyleBoxFlat 零报错兜底）

const PANEL_MAIN_PATH: String = "res://assets/ui/ui_panel_main.png"
const PANEL_HUD_PATH: String = "res://assets/ui/ui_panel_hud.png"
const SLOT_NORMAL_PATH: String = "res://assets/ui/ui_slot_normal.png"
const SLOT_ACTIVE_PATH: String = "res://assets/ui/ui_slot_active.png"

const PANEL_MARGIN: float = 10.0
const SLOT_MARGIN: float = 6.0

static var _tex_cache: Dictionary[String, Texture2D] = {}


static func _load_texture(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	# 编辑器中移走 PNG 后可能仍有旧导入缓存。导出包则只需导入资源。
	if OS.has_feature("editor") and not FileAccess.file_exists(path):
		return null
	# 项目统一入口先检查 ResourceLoader.exists，再加载并校验 Texture2D。
	var texture := PixelArtFactory.load_first_or_fallback([path])
	if texture != null:
		_tex_cache[path] = texture
	return texture


static func _make_box(
	path: String, cut: float, content_margin: Vector2, modulate_color: Color,
	background: Color, border: Color
) -> StyleBox:
	var texture := _load_texture(path)
	var style: StyleBox
	if texture != null:
		var patch := StyleBoxTexture.new()
		patch.texture = texture
		patch.set_texture_margin_all(cut)
		patch.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		patch.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		patch.modulate_color = modulate_color
		style = patch
	else:
		var flat := StyleBoxFlat.new()
		flat.bg_color = background * modulate_color
		flat.border_color = border * modulate_color
		flat.set_border_width_all(2 if path == PANEL_MAIN_PATH else 1)
		flat.set_corner_radius_all(4)
		style = flat
	# 切边与布局独立，回退时也保持相同的可用内容区域。
	style.content_margin_left = content_margin.x
	style.content_margin_right = content_margin.x
	style.content_margin_top = content_margin.y
	style.content_margin_bottom = content_margin.y
	return style


# 主卡片的内边距由各自的 MarginContainer 控制，对话框左侧另留立绘位。
static func make_panel_main(
	content_margin: Vector2 = Vector2.ZERO, modulate_color: Color = Color.WHITE
) -> StyleBox:
	return _make_box(PANEL_MAIN_PATH, PANEL_MARGIN, content_margin, modulate_color,
		Color(0.09, 0.11, 0.16, 0.96), Color(0.88, 0.76, 0.50, 0.90))


static func make_panel_hud(
	content_margin: Vector2 = Vector2(10, 7), modulate_color: Color = Color.WHITE
) -> StyleBox:
	return _make_box(PANEL_HUD_PATH, PANEL_MARGIN, content_margin, modulate_color,
		Color(0.09, 0.12, 0.16, 0.82), Color(0.86, 0.76, 0.52, 0.72))


static func make_slot_normal(
	content_margin: Vector2 = Vector2(8, 4), modulate_color: Color = Color.WHITE
) -> StyleBox:
	return _make_box(SLOT_NORMAL_PATH, SLOT_MARGIN, content_margin, modulate_color,
		Color(0.11, 0.13, 0.18, 0.90), Color(0.62, 0.52, 0.36, 0.65))


static func make_slot_active(
	content_margin: Vector2 = Vector2(8, 4), modulate_color: Color = Color.WHITE
) -> StyleBox:
	return _make_box(SLOT_ACTIVE_PATH, SLOT_MARGIN, content_margin, modulate_color,
		Color(0.16, 0.25, 0.30, 0.96), Color(0.55, 0.90, 0.96, 0.92))


static func make_slot_disabled(
	content_margin: Vector2 = Vector2(8, 4), modulate_color: Color = Color.WHITE
) -> StyleBox:
	return make_slot_normal(content_margin, Color(0.72, 0.74, 0.78, 0.72) * modulate_color)


static func apply_panel_style(panel: PanelContainer, style: StyleBox) -> void:
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	panel.add_theme_stylebox_override("panel", style)


static func apply_button_styles(
	btn: Button, active_as_normal: bool = false, content_margin: Vector2 = Vector2(8, 4),
	normal_modulate: Color = Color.WHITE, hover_modulate: Color = Color.WHITE
) -> void:
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var normal := (
		make_slot_active(content_margin, normal_modulate) if active_as_normal
		else make_slot_normal(content_margin, normal_modulate)
	)
	var hover := make_slot_active(content_margin, hover_modulate)
	var pressed := make_slot_active(content_margin, hover_modulate * Color(0.90, 0.94, 0.96))
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("hover_pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("disabled", make_slot_disabled(content_margin))
