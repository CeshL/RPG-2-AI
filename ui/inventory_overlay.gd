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
	card.add_theme_stylebox_override("panel", _make_style(Color(0.09, 0.11, 0.16, 0.97), Color(0.55, 0.86, 0.94, 0.85), 2))
	center.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 9)
	margin.add_theme_constant_override("margin_bottom", 9)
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
	mod_panel.add_theme_stylebox_override("panel", _make_style(Color(0.06, 0.14, 0.16, 0.92), Color(0.38, 0.85, 0.78, 0.65), 1))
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
	right_col.add_child(scroll)

	_equip_list_box = VBoxContainer.new()
	_equip_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_equip_list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_equip_list_box)

	var mat_panel := PanelContainer.new()
	mat_panel.add_theme_stylebox_override("panel", _make_style(Color(0.07, 0.09, 0.13, 0.94), Color(0.55, 0.62, 0.72, 0.5), 1))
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
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 30)
		btn.add_theme_font_size_override("font_size", 9)
		if item != null:
			btn.text = "[%s] %s  (点击卸下)" % [slot_label, item.display_name]
			btn.icon = PixelArtFactory.get_item_icon(item.icon_id)
			btn.expand_icon = true
			btn.add_theme_stylebox_override("normal", _make_style(Color(0.15, 0.22, 0.28, 0.95), Color("#ffd478"), 1))
			btn.pressed.connect(func() -> void:
				GameState.unequip_slot(slot_key)
				EventBus.toast_requested.emit("已卸下：%s" % item.display_name)
			)
		else:
			btn.text = "[%s] 未装备" % slot_label
			btn.disabled = true
			btn.add_theme_stylebox_override("disabled", _make_style(Color(0.09, 0.11, 0.15, 0.8), Color(0.36, 0.4, 0.48, 0.4), 1))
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
			var btn := Button.new()
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.custom_minimum_size = Vector2(0, 36)
			btn.add_theme_font_size_override("font_size", 8)
			var slot_txt: String = str(GameState.SLOT_LABELS.get(item.equip_slot, "装备"))
			btn.text = "%s [%s] %s\n%s" % [
				item.display_name,
				slot_txt,
				"★已穿戴" if eq else "(点击穿戴)",
				item.perk_text,
			]
			btn.icon = PixelArtFactory.get_item_icon(item.icon_id)
			btn.expand_icon = true
			var bg := Color(0.16, 0.26, 0.30, 0.96) if eq else Color(0.11, 0.14, 0.19, 0.92)
			var bd := Color("#7ef5ff") if eq else Color(0.45, 0.5, 0.58, 0.55)
			btn.add_theme_stylebox_override("normal", _make_style(bg, bd, 1))
			btn.pressed.connect(func() -> void:
				if eq:
					GameState.unequip_slot(item.equip_slot)
				else:
					GameState.equip_item(item.item_id)
					EventBus.toast_requested.emit("已穿戴：%s！" % item.display_name)
			)
			_equip_list_box.add_child(btn)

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


func _make_style(bg: Color, border: Color, bw: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = bw
	sb.border_width_right = bw
	sb.border_width_top = bw
	sb.border_width_bottom = bw
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb
