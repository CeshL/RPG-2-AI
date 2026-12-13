class_name TestHud
extends CanvasLayer
## 主界面 HUD 总控：血/耐/蓄力条、地名浮标、右上角轻任务追踪、交互提示、Toast、
## 观景弹窗、方案 C 稀有展示卡、立绘对话、红炉打造台与 Tab 四槽装备栏

@onready var root_control: Control = $Root
@onready var hp_value_label: Label = $Root/TopLeftPanel/VBox/HpHeader/HpValueLabel
@onready var hp_fill: ColorRect = $Root/TopLeftPanel/VBox/HpBarBg/HpBarFill
@onready var stamina_fill: ColorRect = $Root/TopLeftPanel/VBox/StaminaBarBg/StaminaBarFill
@onready var state_label: Label = $Root/TopLeftPanel/VBox/StateLabel
@onready var charge_bar_bg: ColorRect = $Root/TopLeftPanel/VBox/ChargeBarBg
@onready var charge_bar_fill: ColorRect = $Root/TopLeftPanel/VBox/ChargeBarBg/ChargeBarFill

@onready var interact_pill: PanelContainer = $Root/InteractPill
@onready var interact_label: Label = $Root/InteractPill/InteractLabel
@onready var toast_pill: PanelContainer = $Root/ToastPill
@onready var toast_label: Label = $Root/ToastPill/ToastLabel

@onready var area_name_label: Label = $Root/TopRightBadge/VBox/AreaName
@onready var spec_hint_label: Label = $Root/TopRightBadge/VBox/SpecHint
@onready var area_banner: PanelContainer = $Root/AreaBanner
@onready var area_banner_title: Label = $Root/AreaBanner/VBox/BannerTitle
@onready var area_banner_sub: Label = $Root/AreaBanner/VBox/BannerSub
@onready var dodge_flash_rect: ColorRect = $Root/DodgeFlashRect

@onready var vista_overlay: Control = $Root/VistaOverlay
@onready var vista_image: TextureRect = $Root/VistaOverlay/CenterBox/Card/Margin/VBox/VistaImage
@onready var vista_title: Label = $Root/VistaOverlay/CenterBox/Card/Margin/VBox/TitleRow/VistaTitle
@onready var vista_subtitle: Label = $Root/VistaOverlay/CenterBox/Card/Margin/VBox/TitleRow/VistaSubtitle
@onready var vista_desc: Label = $Root/VistaOverlay/CenterBox/Card/Margin/VBox/VistaDesc

@onready var item_overlay: Control = $Root/ItemShowcaseOverlay
@onready var item_icon: TextureRect = $Root/ItemShowcaseOverlay/CenterBox/Card/Margin/VBox/HeaderRow/IconFrame/ItemIcon
@onready var item_name_label: Label = $Root/ItemShowcaseOverlay/CenterBox/Card/Margin/VBox/HeaderRow/TitleCol/ItemName
@onready var item_badge_label: Label = $Root/ItemShowcaseOverlay/CenterBox/Card/Margin/VBox/HeaderRow/TitleCol/ItemBadge
@onready var item_perk_label: Label = $Root/ItemShowcaseOverlay/CenterBox/Card/Margin/VBox/PerkLabel
@onready var item_desc_label: Label = $Root/ItemShowcaseOverlay/CenterBox/Card/Margin/VBox/DescLabel

var _dialogue_overlay: DialogueOverlay = null
var _forge_overlay: ForgeOverlay = null
var _inventory_overlay: InventoryOverlay = null
var _pause_overlay: PauseSaveOverlay = null
var _quest_badge: PanelContainer = null
var _quest_title_label: Label = null
var _quest_detail_label: Label = null
var _potion_badge: PanelContainer = null
var _potion_count_label: Label = null
var _last_potion_count: int = -1

var _boss_bar_panel: PanelContainer = null
var _boss_name_label: Label = null
var _boss_hp_text_label: Label = null
var _boss_hp_fill: ColorRect = null
var _boss_lag_fill: ColorRect = null
var _active_boss_id: String = ""
var _boss_target_ratio: float = 1.0
var _boss_lag_ratio: float = 1.0

var _toast_tween: Tween = null
var _vista_tween: Tween = null
var _item_tween: Tween = null
var _banner_tween: Tween = null
var _dodge_flash_timer: float = 0.0
var _current_area_title: String = ""
var _current_area_sub: String = "无缝东行 → 松林溪谷 → 月牙港镇"
var _vista_open_time_msec: int = 0
var _item_open_time_msec: int = 0


func _ready() -> void:
	vista_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vista_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	item_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	item_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vista_overlay.visible = false
	item_overlay.visible = false
	interact_pill.visible = false
	toast_pill.visible = false
	charge_bar_bg.visible = false
	area_banner.visible = false

	_mount_step_a_overlays()
	_build_quest_tracker_badge()
	_build_potion_badge()
	_build_boss_bar()

	EventBus.player_stats_changed.connect(_on_player_stats_changed)
	EventBus.player_state_changed.connect(_on_player_state_changed)
	EventBus.interact_prompt_changed.connect(_on_interact_prompt_changed)
	EventBus.toast_requested.connect(_on_toast_requested)
	EventBus.vista_opened.connect(_on_vista_opened)
	EventBus.area_changed.connect(_on_area_changed)
	EventBus.item_showcase_opened.connect(_on_item_showcase_opened)
	EventBus.perfect_dodge_triggered.connect(_on_perfect_dodge_triggered)
	EventBus.boss_engaged.connect(_on_boss_engaged)
	EventBus.boss_hp_updated.connect(_on_boss_hp_updated)
	EventBus.boss_bar_hidden.connect(_on_boss_bar_hidden)
	EventBus.time_of_day_changed.connect(_on_time_of_day_changed)
	EventBus.quest_updated.connect(func(_q: String, _s: String) -> void: _refresh_quest_badge())
	EventBus.inventory_changed.connect(func(_inv: Dictionary) -> void:
		_refresh_quest_badge()
		_refresh_potion_badge()
	)
	EventBus.equipment_changed.connect(func(_eq: Dictionary) -> void: _refresh_quest_badge())
	_refresh_quest_badge()
	_refresh_potion_badge()


func _mount_step_a_overlays() -> void:
	# 挂载立绘对话、红炉打造台与 Tab 装备栏，并将稀有展示卡与观景窗保持在最顶层
	_dialogue_overlay = DialogueOverlay.new()
	_dialogue_overlay.name = "DialogueOverlay"
	root_control.add_child(_dialogue_overlay)

	_forge_overlay = ForgeOverlay.new()
	_forge_overlay.name = "ForgeOverlay"
	root_control.add_child(_forge_overlay)

	_inventory_overlay = InventoryOverlay.new()
	_inventory_overlay.name = "InventoryOverlay"
	root_control.add_child(_inventory_overlay)

	_pause_overlay = PauseSaveOverlay.new()
	_pause_overlay.name = "PauseSaveOverlay"
	root_control.add_child(_pause_overlay)

	root_control.move_child(vista_overlay, root_control.get_child_count() - 1)
	root_control.move_child(item_overlay, root_control.get_child_count() - 1)


func _build_quest_tracker_badge() -> void:
	_quest_badge = PanelContainer.new()
	_quest_badge.visible = false
	_quest_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_badge.anchor_left = 1.0
	_quest_badge.anchor_right = 1.0
	_quest_badge.offset_left = -224.0
	_quest_badge.offset_right = -10.0
	_quest_badge.offset_top = 48.0
	_quest_badge.offset_bottom = 84.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.12, 0.16, 0.8)
	sb.border_color = Color(0.95, 0.78, 0.42, 0.65)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	_quest_badge.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	_quest_badge.add_child(v)

	_quest_title_label = Label.new()
	_quest_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_quest_title_label.add_theme_font_size_override("font_size", 9)
	_quest_title_label.add_theme_color_override("font_color", Color("#ffe082"))
	v.add_child(_quest_title_label)

	_quest_detail_label = Label.new()
	_quest_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_quest_detail_label.add_theme_font_size_override("font_size", 8)
	_quest_detail_label.add_theme_color_override("font_color", Color("#d8e6f0"))
	v.add_child(_quest_detail_label)

	root_control.add_child(_quest_badge)
	root_control.move_child(_quest_badge, 4)


func _refresh_quest_badge() -> void:
	if _quest_badge == null:
		return
	var hint := GameState.get_active_quest_hint()
	var show_badge: bool = bool(hint.get("visible", false))
	_quest_badge.visible = show_badge
	if show_badge:
		_quest_title_label.text = str(hint.get("title", ""))
		_quest_detail_label.text = str(hint.get("detail", ""))
		var ready_flag: bool = bool(hint.get("ready", false))
		_quest_detail_label.add_theme_color_override("font_color", Color("#94ffcf") if ready_flag else Color("#d8e6f0"))


func _build_potion_badge() -> void:
	_potion_badge = PanelContainer.new()
	_potion_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_potion_badge.offset_left = 10.0
	_potion_badge.offset_top = 82.0
	_potion_badge.offset_right = 128.0
	_potion_badge.offset_bottom = 108.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.12, 0.16, 0.80)
	sb.border_color = Color(0.88, 0.44, 0.42, 0.68)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 6.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	_potion_badge.add_theme_stylebox_override("panel", sb)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	_potion_badge.add_child(h)

	var icon := TextureRect.new()
	icon.texture = PixelArtFactory.get_item_icon("healing_potion")
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(18, 18)
	h.add_child(icon)

	_potion_count_label = Label.new()
	_potion_count_label.add_theme_font_size_override("font_size", 9)
	_potion_count_label.add_theme_color_override("font_color", Color("#ffece6"))
	_potion_count_label.text = "[F] 回春药 ×3"
	h.add_child(_potion_count_label)

	root_control.add_child(_potion_badge)
	root_control.move_child(_potion_badge, 4)


func _refresh_potion_badge() -> void:
	if _potion_count_label == null:
		return
	var cnt: int = GameState.get_item_count("healing_potion")
	_potion_count_label.text = "[F] 回春药 ×%d" % cnt
	_potion_count_label.add_theme_color_override("font_color", Color("#ffece6") if cnt > 0 else Color("#a67676"))
	if _last_potion_count >= 0 and cnt != _last_potion_count and _potion_badge != null:
		_potion_badge.scale = Vector2(1.10, 1.10)
		var tw := create_tween()
		tw.tween_property(_potion_badge, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_last_potion_count = cnt


func _build_boss_bar() -> void:
	_boss_bar_panel = PanelContainer.new()
	_boss_bar_panel.visible = false
	_boss_bar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_bar_panel.anchor_left = 0.5
	_boss_bar_panel.anchor_right = 0.5
	_boss_bar_panel.offset_left = -132.0
	_boss_bar_panel.offset_right = 132.0
	_boss_bar_panel.offset_top = 10.0
	_boss_bar_panel.offset_bottom = 46.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.13, 0.88)
	sb.border_color = Color(0.92, 0.68, 0.36, 0.85)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 6.0
	_boss_bar_panel.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	_boss_bar_panel.add_child(v)

	var header := HBoxContainer.new()
	v.add_child(header)

	_boss_name_label = Label.new()
	_boss_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boss_name_label.add_theme_font_size_override("font_size", 9)
	_boss_name_label.add_theme_color_override("font_color", Color("#ffe6a3"))
	header.add_child(_boss_name_label)

	_boss_hp_text_label = Label.new()
	_boss_hp_text_label.add_theme_font_size_override("font_size", 8)
	_boss_hp_text_label.add_theme_color_override("font_color", Color("#e8d9c5"))
	header.add_child(_boss_hp_text_label)

	var bar_bg := ColorRect.new()
	bar_bg.custom_minimum_size = Vector2(244, 8)
	bar_bg.color = Color(0.14, 0.12, 0.15, 0.96)
	v.add_child(bar_bg)

	_boss_lag_fill = ColorRect.new()
	_boss_lag_fill.position = Vector2(1, 1)
	_boss_lag_fill.size = Vector2(242, 6)
	_boss_lag_fill.color = Color(0.98, 0.92, 0.78, 0.9)
	bar_bg.add_child(_boss_lag_fill)

	_boss_hp_fill = ColorRect.new()
	_boss_hp_fill.position = Vector2(1, 1)
	_boss_hp_fill.size = Vector2(242, 6)
	_boss_hp_fill.color = Color(0.86, 0.25, 0.24, 1.0)
	bar_bg.add_child(_boss_hp_fill)

	root_control.add_child(_boss_bar_panel)
	root_control.move_child(_boss_bar_panel, 5)


func _on_boss_engaged(boss_id: String, boss_title: String, current_hp: float, max_hp: float, is_enraged: bool) -> void:
	_active_boss_id = boss_id
	var ratio: float = clampf(current_hp / maxf(1.0, max_hp), 0.0, 1.0)
	_boss_target_ratio = ratio
	_boss_lag_ratio = ratio
	_apply_boss_bar_visual(boss_title, current_hp, max_hp, is_enraged)
	_boss_bar_panel.visible = true
	_boss_bar_panel.modulate.a = 0.0
	_update_toast_offset_for_boss_bar(true)
	var tw := create_tween()
	tw.tween_property(_boss_bar_panel, "modulate:a", 1.0, 0.25)


func _on_boss_hp_updated(boss_id: String, current_hp: float, max_hp: float, is_enraged: bool) -> void:
	if not _active_boss_id.is_empty() and boss_id != _active_boss_id:
		return
	var title_base := "古林守卫 · 苍苔树精"
	_boss_target_ratio = clampf(current_hp / maxf(1.0, max_hp), 0.0, 1.0)
	if _boss_lag_ratio < _boss_target_ratio:
		_boss_lag_ratio = _boss_target_ratio
	_apply_boss_bar_visual(title_base, current_hp, max_hp, is_enraged)


func _on_boss_bar_hidden(boss_id: String) -> void:
	if not _active_boss_id.is_empty() and boss_id != _active_boss_id:
		return
	_active_boss_id = ""
	if _boss_bar_panel != null and _boss_bar_panel.visible:
		var tw := create_tween()
		tw.tween_property(_boss_bar_panel, "modulate:a", 0.0, 0.24)
		tw.tween_callback(func() -> void:
			if _active_boss_id.is_empty():
				_boss_bar_panel.visible = false
				_update_toast_offset_for_boss_bar(false)
		)


func _apply_boss_bar_visual(boss_title: String, current_hp: float, max_hp: float, is_enraged: bool) -> void:
	if _boss_name_label == null:
		return
	if is_enraged:
		_boss_name_label.text = "🔥 %s [狂暴]" % boss_title
		_boss_name_label.add_theme_color_override("font_color", Color("#ff9852"))
		_boss_hp_fill.color = Color(0.95, 0.36, 0.16, 1.0)
	else:
		_boss_name_label.text = "🌳 %s" % boss_title
		_boss_name_label.add_theme_color_override("font_color", Color("#ffe6a3"))
		_boss_hp_fill.color = Color(0.86, 0.25, 0.24, 1.0)
	_boss_hp_text_label.text = "%d / %d" % [int(ceil(current_hp)), int(round(max_hp))]
	_boss_hp_fill.size.x = 242.0 * _boss_target_ratio
	_boss_lag_fill.size.x = 242.0 * _boss_lag_ratio


func _update_toast_offset_for_boss_bar(boss_visible: bool) -> void:
	if toast_pill == null:
		return
	if boss_visible:
		toast_pill.offset_top = 50.0
		toast_pill.offset_bottom = 72.0
	else:
		toast_pill.offset_top = 12.0
		toast_pill.offset_bottom = 34.0


func _process(delta: float) -> void:
	var real_dt: float = clampf(delta / maxf(0.05, Engine.time_scale), 0.0, 0.05)
	if _dodge_flash_timer > 0.0:
		_dodge_flash_timer = maxf(0.0, _dodge_flash_timer - real_dt)
		var ratio: float = _dodge_flash_timer / 0.34
		dodge_flash_rect.color.a = 0.15 * ratio
	elif dodge_flash_rect.color.a > 0.001:
		dodge_flash_rect.color.a = 0.0

	if _boss_bar_panel != null and _boss_bar_panel.visible and _boss_lag_ratio > _boss_target_ratio:
		_boss_lag_ratio = move_toward(_boss_lag_ratio, _boss_target_ratio, real_dt * 0.42)
		_boss_lag_fill.size.x = 242.0 * _boss_lag_ratio

	if GameState.is_modal_open and interact_pill.visible:
		interact_pill.visible = false


func _on_perfect_dodge_triggered(_world_pos: Vector2) -> void:
	_dodge_flash_timer = 0.34
	dodge_flash_rect.color.a = 0.15


func _input(event: InputEvent) -> void:
	# 1. 最高优先级：方案 C 稀有获得展示卡
	if item_overlay.visible:
		if Time.get_ticks_msec() - _item_open_time_msec < 180:
			return
		var close_item: bool = (
			event.is_action_pressed("interact")
			or event.is_action_pressed("pause")
			or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed)
		)
		if close_item:
			_close_item_showcase()
			get_viewport().set_input_as_handled()
		return

	# 2. 观景远眺弹窗
	if vista_overlay.visible:
		if Time.get_ticks_msec() - _vista_open_time_msec < 180:
			return
		var should_close: bool = (
			event.is_action_pressed("interact")
			or event.is_action_pressed("pause")
			or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed)
		)
		if should_close:
			_close_vista()
			get_viewport().set_input_as_handled()
		return

	# 3. Tab 开关四槽装备与行囊面板（当无其他弹窗阻挡时开启）
	if event.is_action_pressed("toggle_menu") and _inventory_overlay != null:
		if not _inventory_overlay.visible and not GameState.is_input_locked():
			_inventory_overlay.open_panel()
			get_viewport().set_input_as_handled()
		return

	# 4. Esc 呼出暂停与 3 槽位本地 JSON 存档菜单（带 150ms 关窗防穿透保护，绝不在关其他弹窗同帧套娃弹起）
	if event.is_action_pressed("pause") and _pause_overlay != null:
		if not _pause_overlay.visible and not GameState.is_input_locked() and not GameState.was_modal_closed_recently(150):
			_pause_overlay.open_panel()
			get_viewport().set_input_as_handled()


func _on_player_stats_changed(hp: float, max_hp: float, stamina: float, max_stamina: float) -> void:
	var hp_ratio: float = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	var st_ratio: float = clampf(stamina / maxf(1.0, max_stamina), 0.0, 1.0)
	hp_fill.size.x = 122.0 * hp_ratio
	stamina_fill.size.x = 122.0 * st_ratio
	var cur_hp_int: int = int(ceil(hp)) if hp > 0.0 else 0
	var max_hp_int: int = maxi(1, int(round(max_hp)))
	hp_value_label.text = "%d / %d" % [cur_hp_int, max_hp_int]
	hp_value_label.add_theme_color_override("font_color", Color("#ff7b7b") if hp_ratio <= 0.30 else Color("#fff2ea"))


func _on_player_state_changed(state_text: String, charge_ratio: float) -> void:
	state_label.text = "状态：%s" % state_text
	if charge_ratio > 0.001:
		charge_bar_bg.visible = true
		charge_bar_fill.size.x = 122.0 * clampf(charge_ratio, 0.0, 1.0)
		charge_bar_fill.color = Color("#ffe066") if charge_ratio >= 1.0 else Color("#f29d4b")
	else:
		charge_bar_bg.visible = false


func _on_interact_prompt_changed(is_visible: bool, prompt_text: String, _world_pos: Vector2) -> void:
	interact_pill.visible = is_visible and not GameState.is_modal_open
	if is_visible:
		interact_label.text = "[E] %s" % prompt_text


func _on_area_changed(area_title: String, area_subtitle: String) -> void:
	area_name_label.text = area_title
	_current_area_sub = area_subtitle
	spec_hint_label.text = "%s | %s" % [GameState.get_time_label(), area_subtitle]
	if area_title == _current_area_title:
		return
	var first_init: bool = _current_area_title.is_empty()
	_current_area_title = area_title
	if first_init:
		return

	area_banner_title.text = "— %s —" % area_title
	area_banner_sub.text = area_subtitle
	area_banner.visible = true
	area_banner.modulate.a = 0.0
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_property(area_banner, "modulate:a", 1.0, 0.35)
	_banner_tween.tween_interval(1.6)
	_banner_tween.tween_property(area_banner, "modulate:a", 0.0, 0.55)
	_banner_tween.tween_callback(func() -> void: area_banner.visible = false)


func _on_time_of_day_changed(_period_id: String, period_label: String) -> void:
	spec_hint_label.text = "%s | %s" % [period_label, _current_area_sub]


func _on_toast_requested(message: String) -> void:
	toast_label.text = message
	toast_pill.visible = true
	toast_pill.modulate.a = 1.0
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.0)
	_toast_tween.tween_property(toast_pill, "modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(func() -> void: toast_pill.visible = false)


func _on_vista_opened(vista_id: String, title: String, subtitle: String, description: String, image_path: String) -> void:
	vista_title.text = title
	vista_subtitle.text = subtitle
	vista_desc.text = description
	var vista_paths: Array = [
		"res://assets/vistas/%s.png" % vista_id,
		"res://assets/vistas/%s.webp" % vista_id,
		"res://assets/vistas/%s.jpg" % vista_id,
		image_path,
	]
	for raw_path in vista_paths:
		var path := str(raw_path)
		if not path.is_empty() and ResourceLoader.exists(path):
			var tex := ResourceLoader.load(path)
			if tex is Texture2D:
				vista_image.texture = tex as Texture2D
				break

	interact_pill.visible = false
	vista_overlay.visible = true
	vista_overlay.modulate.a = 0.0
	_vista_open_time_msec = Time.get_ticks_msec()

	if _vista_tween != null and _vista_tween.is_valid():
		_vista_tween.kill()
	_vista_tween = create_tween()
	_vista_tween.tween_property(vista_overlay, "modulate:a", 1.0, 0.28)


func _close_vista() -> void:
	if _vista_tween != null and _vista_tween.is_valid():
		_vista_tween.kill()
	_vista_tween = create_tween()
	_vista_tween.tween_property(vista_overlay, "modulate:a", 0.0, 0.2)
	_vista_tween.tween_callback(func() -> void:
		vista_overlay.visible = false
		EventBus.vista_closed.emit()
	)


func _on_item_showcase_opened(item: ItemData, count: int) -> void:
	if item == null:
		return
	item_icon.texture = PixelArtFactory.get_item_icon(item.icon_id)
	item_name_label.text = "%s ×%d" % [item.display_name, count] if count > 1 else item.display_name
	item_badge_label.text = "★ 稀有获得"
	item_perk_label.text = item.perk_text
	item_desc_label.text = item.description

	interact_pill.visible = false
	item_overlay.visible = true
	item_overlay.modulate.a = 0.0
	_item_open_time_msec = Time.get_ticks_msec()

	if _item_tween != null and _item_tween.is_valid():
		_item_tween.kill()
	_item_tween = create_tween()
	_item_tween.tween_property(item_overlay, "modulate:a", 1.0, 0.22)


func _close_item_showcase() -> void:
	if _item_tween != null and _item_tween.is_valid():
		_item_tween.kill()
	_item_tween = create_tween()
	_item_tween.tween_property(item_overlay, "modulate:a", 0.0, 0.16)
	_item_tween.tween_callback(func() -> void:
		item_overlay.visible = false
		EventBus.item_showcase_closed.emit()
	)
