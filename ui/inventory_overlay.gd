class_name InventoryOverlay
extends Control
## Tab 键旅人行囊与四槽装备穿戴面板：展示主武器/副手弓/斗篷/饰品四槽、实时词条总览、已解锁装备一键穿卸与采集素材

var _slots_box: VBoxContainer = null
var _mods_summary_label: Label = null
var _equip_list_box: VBoxContainer = null
var _materials_box: HBoxContainer = null
var _open_time_msec: int = 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	EventBus.inventory_changed.connect(func(_inv: Dictionary) -> void:
		if visible:
			_refresh()
	)
	EventBus.equipment_changed.connect(func(_eq: Dictionary) -> void:
		if visible:
			_refresh()
	)


func open_panel() -> void:
	if visible:
		return
	_open_time_msec = Time.get_ticks_msec()
	visible = true
	EventBus.inventory_panel_opened.emit()
	_refresh()


func close_panel() -> void:
	if not visible:
		return
	visible = false
	EventBus.inventory_panel_closed.emit()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.04, 0.05, 0.08, 0.72)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(548, 286)
	UiNinePatchTheme.apply_panel_style(card, UiNinePatchTheme.make_panel_main())
	center.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	card.add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 7)
	margin.add_child(root_v)

	# 顶部标题栏
	var header := HBoxContainer.new()
	root_v.add_child(header)

	var title := Label.new()
	title.text = "🎒 旅人行囊与四槽装备栏（纯数据词条实时生效）"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color("#ffe082"))
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "✕ 关闭 [Tab / Esc]"
	close_btn.add_theme_font_size_override("font_size", 8)
	UiNinePatchTheme.apply_button_styles(close_btn, false, Vector2(8, 3))
	close_btn.pressed.connect(close_panel)
	header.add_child(close_btn)

	# 左右双栏
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	root_v.add_child(body)

	# 左栏：已穿戴四槽 + 生效词条总览
	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(236, 0)
	left_col.add_theme_constant_override("separation", 6)
	body.add_child(left_col)

	var slot_hdr := Label.new()
	slot_hdr.text = "当前穿戴槽位（点击可卸下）"
	slot_hdr.add_theme_font_size_override("font_size", 9)
	slot_hdr.add_theme_color_override("font_color", Color("#8ad4e8"))
	left_col.add_child(slot_hdr)

	_slots_box = VBoxContainer.new()
	_slots_box.add_theme_constant_override("separation", 4)
	left_col.add_child(_slots_box)

	var mod_panel := PanelContainer.new()
	mod_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UiNinePatchTheme.apply_panel_style(mod_panel, UiNinePatchTheme.make_slot_normal(Vector2(8, 6), Color(0.86, 1.0, 0.98, 1.0)))
	left_col.add_child(mod_panel)

	_mods_summary_label = Label.new()
	_mods_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mods_summary_label.add_theme_font_size_override("font_size", 8)
	_mods_summary_label.add_theme_color_override("font_color", Color("#94ffdf"))
	mod_panel.add_child(_mods_summary_label)

	# 右栏：已解锁装备库（点击穿卸） + 素材栏
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 6)
	body.add_child(right_col)

	var eq_hdr := Label.new()
	eq_hdr.text = "装备库（点击切换穿戴）"
	eq_hdr.add_theme_font_size_override("font_size", 9)
	eq_hdr.add_theme_color_override("font_color", Color("#ffd478"))
	right_col.add_child(eq_hdr)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_col.add_child(scroll)

	_equip_list_box = VBoxContainer.new()
	_equip_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_equip_list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_equip_list_box)

	var mat_panel := PanelContainer.new()
	UiNinePatchTheme.apply_panel_style(mat_panel, UiNinePatchTheme.make_slot_normal(Vector2(8, 5)))
	right_col.add_child(mat_panel)

	_materials_box = HBoxContainer.new()
	_materials_box.add_theme_constant_override("separation", 12)
	mat_panel.add_child(_materials_box)


func _refresh() -> void:
	# 1. 四大装备槽
	for child in _slots_box.get_children():
		child.queue_free()

	for slot_key in ["weapon", "ranged", "cloak", "accessory"]:
		var slot_label: String = str(GameState.SLOT_LABELS.get(slot_key, slot_key))
		var item := GameState.get_equipped_item(slot_key)
		if item != null:
			var card := _make_icon_card_button(
				PixelArtFactory.get_item_icon(item.icon_id),
				Vector2(22, 22),
				"[%s] %s  (点击卸下)" % [slot_label, item.display_name],
				"",
				9,
				Color("#f4f8fc"),
				Color("#b8d8e6"),
				UiNinePatchTheme.make_slot_active(),
				UiNinePatchTheme.make_slot_active(Vector2(8, 4), Color(0.95, 1.0, 1.0, 1.0)),
				30.0,
				func() -> void:
					GameState.unequip_slot(slot_key)
					EventBus.toast_requested.emit("已卸下：%s" % item.display_name)
			)
			_slots_box.add_child(card)
		else:
			var btn := Button.new()
			btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.custom_minimum_size = Vector2(0, 30)
			btn.add_theme_font_size_override("font_size", 9)
			btn.text = "[%s] 未装备" % slot_label
			btn.disabled = true
			btn.add_theme_stylebox_override("disabled", UiNinePatchTheme.make_slot_disabled())
			_slots_box.add_child(btn)

	# 2. 生效词条总览（直接从 GameState.get_combat_modifiers() 纯数据生成！）
	var mods := GameState.get_combat_modifiers()
	var lines: Array[String] = ["✦ 当前生效词条汇总："]
	if float(mods["melee_damage_bonus"]) > 0.0 or float(mods["charged_damage_bonus"]) > 0.0:
		lines.append("• 近战轻击 +%d / 蓄力重斩 +%d" % [int(mods["melee_damage_bonus"]), int(mods["charged_damage_bonus"])])
	if bool(mods["charged_wind_wave"]):
		lines.append("• 满蓄重斩与反击斩射出【穿透青白风刃波】")
	if int(mods["ranged_multishot_count"]) >= 3:
		lines.append("• 满弓射击升级为【扇形三连齐射】(+%d 伤)" % int(mods["ranged_damage_bonus"]))
	if float(mods["stamina_cost_multiplier"]) < 0.99:
		var pct := int(round((1.0 - float(mods["stamina_cost_multiplier"])) * 100.0))
		lines.append("• 翻滚增距 | 翻滚/疾跑耗耐 -%d%% | 反击窗 +%.1fs" % [pct, float(mods["perfect_dodge_window_bonus"])])
	if float(mods["hp_regen_per_sec"]) > 0.0:
		lines.append("• 生命持续恢复 +%.0f HP/秒" % float(mods["hp_regen_per_sec"]))
	if lines.size() == 1:
		lines.append("（尚未穿戴词条装备，快去松林溪谷开箱或红炉铁匠铺打造！）")
	_mods_summary_label.text = "\n".join(lines)

	# 3. 已解锁装备库
	for child in _equip_list_box.get_children():
		child.queue_free()

	if GameState.unlocked_equipment.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "暂无已获得装备。\n探索松林溪谷宝箱，或在月牙港镇红炉铁匠铺打造三大神装！"
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override("font_size", 8)
		empty_lbl.add_theme_color_override("font_color", Color("#9aa8b8"))
		_equip_list_box.add_child(empty_lbl)
	else:
		for item_id in GameState.unlocked_equipment:
			var item := GameState.get_item_data(item_id)
			if item == null:
				continue
			var eq := GameState.is_item_equipped(item_id)
			var slot_txt: String = str(GameState.SLOT_LABELS.get(item.equip_slot, "装备"))
			var title_txt := "%s [%s] %s" % [
				item.display_name,
				slot_txt,
				"★已穿戴" if eq else "(点击穿戴)",
			]
			var normal_sb: StyleBox = UiNinePatchTheme.make_slot_active() if eq else UiNinePatchTheme.make_slot_normal()
			var hover_sb: StyleBox = UiNinePatchTheme.make_slot_active()
			var card := _make_icon_card_button(
				PixelArtFactory.get_item_icon(item.icon_id),
				Vector2(28, 28),
				title_txt,
				item.perk_text,
				8,
				Color("#fff3c4") if eq else Color("#f0f6fa"),
				Color("#c5e8f0") if eq else Color("#a8b8c8"),
				normal_sb,
				hover_sb,
				40.0,
				func() -> void:
					if eq:
						GameState.unequip_slot(item.equip_slot)
					else:
						GameState.equip_item(item.item_id)
						EventBus.toast_requested.emit("已穿戴：%s！" % item.display_name)
			)
			_equip_list_box.add_child(card)

	# 4. 采集素材栏
	for child in _materials_box.get_children():
		child.queue_free()

	for mat_id in ["healing_potion", "blue_crystal_ore", "pine_herb"]:
		var item := GameState.get_item_data(mat_id)
		var cnt: int = GameState.get_item_count(mat_id)
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		var ic := TextureRect.new()
		ic.texture = PixelArtFactory.get_item_icon(mat_id)
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(20, 20)
		chip.add_child(ic)
		var lbl := Label.new()
		lbl.text = "%s ×%d" % [item.display_name if item != null else mat_id, cnt]
		lbl.add_theme_font_size_override("font_size", 9)
		lbl.add_theme_color_override("font_color", Color("#e8f4fa"))
		chip.add_child(lbl)
		_materials_box.add_child(chip)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if Time.get_ticks_msec() - _open_time_msec < 150:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("toggle_menu"):
		close_panel()
		get_viewport().set_input_as_handled()


func _make_icon_card_button(
	icon_tex: Texture2D,
	icon_size: Vector2,
	title_text: String,
	subtitle_text: String,
	font_size: int,
	title_color: Color,
	subtitle_color: Color,
	normal_style: StyleBox,
	hover_style: StyleBox,
	min_height: float,
	on_pressed: Callable
) -> PanelContainer:
	var wrapper := PanelContainer.new()
	wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrapper.custom_minimum_size = Vector2(0, min_height)
	wrapper.add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	var btn := Button.new()
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.add_theme_stylebox_override("normal", normal_style)
	btn.add_theme_stylebox_override("hover", hover_style)
	btn.add_theme_stylebox_override("pressed", hover_style)
	btn.add_theme_stylebox_override("hover_pressed", hover_style)
	btn.add_theme_stylebox_override("focus", hover_style)
	btn.pressed.connect(on_pressed)
	wrapper.add_child(btn)

	var content_margin := MarginContainer.new()
	content_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content_margin.add_theme_constant_override("margin_left", 6)
	content_margin.add_theme_constant_override("margin_right", 6)
	content_margin.add_theme_constant_override("margin_top", 4)
	content_margin.add_theme_constant_override("margin_bottom", 4)
	wrapper.add_child(content_margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	content_margin.add_child(row)

	var ic := TextureRect.new()
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.texture = icon_tex
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = icon_size
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)

	var text_col := VBoxContainer.new()
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_col.add_theme_constant_override("separation", 1)
	row.add_child(text_col)

	var title_lbl := Label.new()
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.text = title_text
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.add_theme_font_size_override("font_size", font_size)
	title_lbl.add_theme_color_override("font_color", title_color)
	text_col.add_child(title_lbl)

	if not subtitle_text.is_empty():
		var sub_lbl := Label.new()
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sub_lbl.text = subtitle_text
		sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub_lbl.add_theme_font_size_override("font_size", maxi(7, font_size - 1))
		sub_lbl.add_theme_color_override("font_color", subtitle_color)
		text_col.add_child(sub_lbl)

	return wrapper
