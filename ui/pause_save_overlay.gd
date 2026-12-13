class_name PauseSaveOverlay
extends Control
## Esc 暂停菜单与 3 槽位本地 JSON 存档/读档面板（user://save_slot_1..3.json）
## 严格接入 GameState._active_modals 实名防漏锁，支持 160ms 防抖与关窗防穿透吃键

var _status_label: Label = null
var _slots_box: VBoxContainer = null
var _new_game_btn: Button = null
var _confirm_new_game: bool = false
var _open_time_msec: int = 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


func open_panel() -> void:
	if visible:
		return
	_open_time_msec = Time.get_ticks_msec()
	_confirm_new_game = false
	visible = true
	EventBus.pause_panel_opened.emit()
	_refresh()


func close_panel() -> void:
	if not visible:
		return
	_confirm_new_game = false
	visible = false
	EventBus.pause_panel_closed.emit()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.04, 0.08, 0.74)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(544, 294)
	card.add_theme_stylebox_override("panel", _make_style(Color(0.09, 0.11, 0.16, 0.97), Color(0.90, 0.78, 0.50, 0.88), 2))
	center.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	card.add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	margin.add_child(root_v)

	# 顶部标题与继续按钮
	var header := HBoxContainer.new()
	root_v.add_child(header)

	var title := Label.new()
	title.text = "⏸ 旅途暂歇 · 昼夜记录与 3 槽本地存档"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color("#ffe082"))
	header.add_child(title)

	var resume_btn := Button.new()
	resume_btn.text = "▶ 继续冒险 [Esc]"
	resume_btn.add_theme_font_size_override("font_size", 8)
	resume_btn.add_theme_stylebox_override("normal", _make_style(Color(0.16, 0.28, 0.34, 0.95), Color("#7ef5ff"), 1))
	resume_btn.pressed.connect(close_panel)
	header.add_child(resume_btn)

	# 当前旅途状态摘要条
	var status_panel := PanelContainer.new()
	status_panel.add_theme_stylebox_override("panel", _make_style(Color(0.06, 0.12, 0.15, 0.92), Color(0.45, 0.72, 0.82, 0.55), 1))
	root_v.add_child(status_panel)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 8)
	_status_label.add_theme_color_override("font_color", Color("#d8f3fc"))
	status_panel.add_child(_status_label)

	# 3 个独立 JSON 存档槽位列表
	_slots_box = VBoxContainer.new()
	_slots_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_slots_box.add_theme_constant_override("separation", 6)
	root_v.add_child(_slots_box)

	# 底部提示与两步防误触「重开新旅程」按钮
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	root_v.add_child(footer)

	var tip := Label.new()
	tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip.add_theme_font_size_override("font_size", 8)
	tip.add_theme_color_override("font_color", Color("#93a4b5"))
	tip.text = "本地存档：user://save_slot_1..3.json（持久化坐标/血量/背包/神装/昼夜与全部世界旗标）"
	footer.add_child(tip)

	_new_game_btn = Button.new()
	_new_game_btn.text = "🔄 重开新旅程"
	_new_game_btn.add_theme_font_size_override("font_size", 8)
	_new_game_btn.pressed.connect(_on_new_game_pressed)
	footer.add_child(_new_game_btn)


func _refresh() -> void:
	# 1. 更新当前旅途摘要
	var hp_txt := "100/100"
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty() and players[0] is Player:
		var p := players[0] as Player
		hp_txt = "%d/%d" % [int(ceil(p.current_hp)) if p.current_hp > 0.0 else 0, int(round(p.max_hp))]
	var boss_txt := "已净化苍苔树精" if GameState.has_flag("boss_ancient_treant_defeated") else "古林树精待讨伐"
	_status_label.text = "当前：%s  |  %s  |  HP %s  |  回春药 ×%d  |  已获装备 %d 件  |  %s" % [
		GameState.current_area_title,
		GameState.get_time_label(),
		hp_txt,
		GameState.get_item_count("healing_potion"),
		GameState.unlocked_equipment.size(),
		boss_txt,
	]

	# 2. 重建 3 个存档槽位行
	for child in _slots_box.get_children():
		child.queue_free()

	for slot_idx in range(1, GameState.SAVE_SLOT_COUNT + 1):
		var meta := GameState.get_save_slot_summary(slot_idx)
		var exists: bool = bool(meta.get("exists", false))

		var row_panel := PanelContainer.new()
		row_panel.add_theme_stylebox_override(
			"panel",
			_make_style(
				Color(0.11, 0.14, 0.20, 0.94) if exists else Color(0.08, 0.10, 0.14, 0.86),
				Color(0.76, 0.68, 0.48, 0.65) if exists else Color(0.36, 0.42, 0.50, 0.45),
				1
			)
		)
		_slots_box.add_child(row_panel)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		row_panel.add_child(hbox)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 2)
		hbox.add_child(info_v)

		var line1 := Label.new()
		line1.add_theme_font_size_override("font_size", 9)
		var line2 := Label.new()
		line2.add_theme_font_size_override("font_size", 8)

		if exists:
			line1.text = "存档槽 %d  ·  %s   [%s]" % [slot_idx, str(meta["area_name"]), str(meta["time_label"])]
			line1.add_theme_color_override("font_color", Color("#fff2cc"))
			var pur_txt := "★树精已净化" if bool(meta["boss_purified"]) else "探索中"
			line2.text = "HP %d/%d  |  已获装备 %d 件  |  %s  |  保存于 %s" % [
				int(meta["player_hp"]),
				int(meta["player_max_hp"]),
				int(meta["equip_count"]),
				pur_txt,
				str(meta["saved_at"]),
			]
			line2.add_theme_color_override("font_color", Color("#b4cadb"))
		else:
			line1.text = "存档槽 %d  ·  [ 空白记录 ]" % slot_idx
			line1.add_theme_color_override("font_color", Color("#8a99a8"))
			line2.text = "尚未写入任何冒险痕迹，点击右侧按钮立即封存当前进度。"
			line2.add_theme_color_override("font_color", Color("#6a7785"))

		info_v.add_child(line1)
		info_v.add_child(line2)

		var cur_slot: int = slot_idx
		var save_btn := Button.new()
		save_btn.text = "💾 覆盖保存" if exists else "💾 写入存档"
		save_btn.custom_minimum_size = Vector2(82, 28)
		save_btn.add_theme_font_size_override("font_size", 8)
		save_btn.add_theme_stylebox_override("normal", _make_style(Color(0.18, 0.30, 0.22, 0.95), Color("#7dff9b"), 1))
		save_btn.pressed.connect(func() -> void: _on_save_slot(cur_slot))
		hbox.add_child(save_btn)

		var load_btn := Button.new()
		load_btn.text = "📂 读取存档"
		load_btn.custom_minimum_size = Vector2(78, 28)
		load_btn.add_theme_font_size_override("font_size", 8)
		load_btn.disabled = not exists
		if exists:
			load_btn.add_theme_stylebox_override("normal", _make_style(Color(0.18, 0.24, 0.36, 0.95), Color("#7ef5ff"), 1))
		load_btn.pressed.connect(func() -> void: _on_load_slot(cur_slot))
		hbox.add_child(load_btn)

	_refresh_new_game_btn()


func _refresh_new_game_btn() -> void:
	if _new_game_btn == null:
		return
	if _confirm_new_game:
		_new_game_btn.text = "⚠ 再点一次确认重开新档"
		_new_game_btn.add_theme_stylebox_override("normal", _make_style(Color(0.45, 0.14, 0.14, 0.96), Color("#ff7b7b"), 1))
	else:
		_new_game_btn.text = "🔄 重开新旅程"
		_new_game_btn.add_theme_stylebox_override("normal", _make_style(Color(0.16, 0.14, 0.18, 0.92), Color(0.62, 0.48, 0.48, 0.65), 1))


func _on_save_slot(slot_idx: int) -> void:
	if GameState.save_game_to_slot(slot_idx):
		EventBus.toast_requested.emit("已成功保存至 存档槽 %d！" % slot_idx)
		_refresh()
	else:
		EventBus.toast_requested.emit("存档写入失败，请检查磁盘权限")


func _on_load_slot(slot_idx: int) -> void:
	# 必须先关闭弹窗释放 _active_modals["pause"] 锁，再执行读档切图
	close_panel()
	if not GameState.load_game_from_slot(slot_idx):
		EventBus.toast_requested.emit("读取存档槽 %d 失败（档案为空或已损坏）" % slot_idx)


func _on_new_game_pressed() -> void:
	if not _confirm_new_game:
		_confirm_new_game = true
		_refresh_new_game_btn()
		return
	close_panel()
	GameState.start_new_game()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if Time.get_ticks_msec() - _open_time_msec < 160:
		if event.is_action_pressed("pause"):
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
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
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	return sb
