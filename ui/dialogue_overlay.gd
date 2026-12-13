class_name DialogueOverlay
extends Control
## 经典 JRPG 底部半透明木石框 + 方案 B 透明底破框半身立绘对话框：支持 128x160 透明像素半身立绘、打字机逐字显示、键盘/鼠标分支选项与防穿透吃键

const PORTRAIT_SLOT_LEFT: float = -282.0
const PORTRAIT_SLOT_WIDTH: float = 132.0
const PORTRAIT_MAX_HEIGHT: float = 168.0
const PORTRAIT_BASE_BOTTOM: float = -14.0

var _panel: PanelContainer = null
var _portrait_rect: TextureRect = null
var _portrait_tween: Tween = null
var _last_portrait_id: String = ""
var _last_portrait_key: String = ""
var _speaker_label: Label = null
var _body_label: Label = null
var _continue_label: Label = null
var _choices_box: VBoxContainer = null

var _default_speaker: String = "镇民"
var _default_portrait_id: String = "merchant"
var _default_expression: String = ""
var _lines: Array = []
var _line_idx: int = 0
var _choices: Array = []
var _selected_choice: int = 0
var _choice_buttons: Array[Button] = []
var _char_progress: float = 0.0
var _open_time_msec: int = 0
var _showing_choices: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	EventBus.dialogue_requested.connect(_on_dialogue_requested)


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.04, 0.07, 0.34)
	add_child(dim)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	# 锁死底边贴紧屏底：选项过多超出默认高度时改为向上生长，杜绝底框掉出屏幕与立绘底边悬空错位
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.custom_minimum_size = Vector2(572.0, 114.0)
	_reset_panel_bounds()
	_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.09, 0.11, 0.15, 0.95), Color(0.86, 0.76, 0.52, 0.88), 2))
	add_child(_panel)

	var margin := MarginContainer.new()
	# 左侧预留 142px 供方案 B 透明底破框半身立绘站位（头顶破出对话框上沿，底边对齐内下沿防悬空）
	margin.add_theme_constant_override("margin_left", 142)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	_panel.add_child(margin)

	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 3)
	margin.add_child(right_col)

	_speaker_label = Label.new()
	_speaker_label.add_theme_font_size_override("font_size", 11)
	_speaker_label.add_theme_color_override("font_color", Color("#ffe082"))
	right_col.add_child(_speaker_label)

	_body_label = Label.new()
	_body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.add_theme_font_size_override("font_size", 9)
	_body_label.add_theme_color_override("font_color", Color("#f2f4f0"))
	right_col.add_child(_body_label)

	_choices_box = VBoxContainer.new()
	_choices_box.visible = false
	_choices_box.add_theme_constant_override("separation", 2)
	right_col.add_child(_choices_box)

	_continue_label = Label.new()
	_continue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_continue_label.add_theme_font_size_override("font_size", 8)
	_continue_label.add_theme_color_override("font_color", Color("#8ad4e8"))
	_continue_label.text = "[E / 点击 继续 ▶]"
	right_col.add_child(_continue_label)

	# 方案 B 透明底破框半身立绘：独立叠在对话框左侧前景，底边紧贴对话框底沿，头肩破出上边框
	_portrait_rect = TextureRect.new()
	_portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_portrait_rect.anchor_left = 0.5
	_portrait_rect.anchor_right = 0.5
	_portrait_rect.anchor_top = 1.0
	_portrait_rect.anchor_bottom = 1.0
	add_child(_portrait_rect)


func _reset_panel_bounds() -> void:
	if _panel == null:
		return
	_panel.offset_left = -286.0
	_panel.offset_right = 286.0
	_panel.offset_bottom = -12.0
	_panel.offset_top = -126.0


func _layout_portrait(tex: Texture2D, animate_entrance: bool) -> void:
	if tex == null:
		_portrait_rect.visible = false
		return
	_portrait_rect.visible = true
	var tex_size := tex.get_size()
	var tw: float = maxf(1.0, tex_size.x)
	var th: float = maxf(1.0, tex_size.y)
	var scale_factor: float = 1.0
	if tw > PORTRAIT_SLOT_WIDTH or th > PORTRAIT_MAX_HEIGHT:
		scale_factor = minf(PORTRAIT_SLOT_WIDTH / tw, PORTRAIT_MAX_HEIGHT / th)
	elif tw < 96.0 and th < 120.0:
		scale_factor = minf(128.0 / tw, 160.0 / th)
	var disp_w: float = roundf(tw * scale_factor)
	var disp_h: float = roundf(th * scale_factor)
	var target_left: float = roundf(PORTRAIT_SLOT_LEFT + (PORTRAIT_SLOT_WIDTH - disp_w) * 0.5)
	var target_top: float = roundf(PORTRAIT_BASE_BOTTOM - disp_h)

	if _portrait_tween != null and _portrait_tween.is_valid():
		_portrait_tween.kill()
		_portrait_tween = null

	_portrait_rect.offset_top = target_top
	_portrait_rect.offset_bottom = PORTRAIT_BASE_BOTTOM

	if animate_entrance:
		_portrait_rect.offset_left = target_left - 8.0
		_portrait_rect.offset_right = target_left - 8.0 + disp_w
		_portrait_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
		_portrait_tween = create_tween()
		_portrait_tween.set_parallel(true)
		_portrait_tween.tween_property(_portrait_rect, "offset_left", target_left, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_portrait_tween.tween_property(_portrait_rect, "offset_right", target_left + disp_w, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_portrait_tween.tween_property(_portrait_rect, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_portrait_rect.offset_left = target_left
		_portrait_rect.offset_right = target_left + disp_w
		_portrait_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)


func _on_dialogue_requested(payload: Dictionary) -> void:
	_default_speaker = str(payload.get("speaker", "镇民"))
	_default_portrait_id = str(payload.get("portrait_id", "merchant"))
	_default_expression = str(payload.get("expression", ""))
	_lines = payload.get("lines", [])
	if _lines.is_empty():
		_lines = ["……"]
	_choices = payload.get("choices", [])
	_line_idx = 0
	_selected_choice = 0
	_showing_choices = false
	_open_time_msec = Time.get_ticks_msec()

	visible = true
	_show_current_line()


func _parse_line(raw_line: Variant) -> Dictionary:
	if raw_line is Dictionary:
		var entry := raw_line as Dictionary
		var spk: String = str(entry.get("speaker", "")).strip_edges()
		if spk.is_empty():
			spk = _default_speaker
		var pid: String = str(entry.get("portrait_id", "")).strip_edges()
		if pid.is_empty():
			pid = _default_portrait_id
		var expr: String = str(entry.get("expression", _default_expression)).strip_edges()
		return {
			"text": str(entry.get("text", "……")),
			"speaker": spk,
			"portrait_id": pid,
			"expression": expr,
		}
	return {
		"text": str(raw_line),
		"speaker": _default_speaker,
		"portrait_id": _default_portrait_id,
		"expression": _default_expression,
	}


func _apply_line_portrait(pid: String, expr: String) -> void:
	var norm_expr: String = expr.strip_edges().to_lower()
	if norm_expr == "default" or norm_expr == "neutral":
		norm_expr = ""
	var portrait_key: String = "%s:%s" % [pid, norm_expr]
	if portrait_key == _last_portrait_key and _portrait_rect.texture != null:
		return
	var tex := PixelArtTown.get_npc_portrait(pid, norm_expr)
	# 首句登场或切换不同角色时播放滑入动画；同一角色逐句切换表情时原地无缝换图（0px 漂移）
	var need_entrance: bool = _last_portrait_id.is_empty() or (pid != _last_portrait_id)
	_last_portrait_id = pid
	_last_portrait_key = portrait_key
	_portrait_rect.texture = tex
	_layout_portrait(tex, need_entrance)


func _show_current_line() -> void:
	var line_data := _parse_line(_lines[_line_idx])
	_speaker_label.text = str(line_data["speaker"])
	_apply_line_portrait(str(line_data["portrait_id"]), str(line_data["expression"]))
	_choices_box.visible = false
	for child in _choices_box.get_children():
		_choices_box.remove_child(child)
		child.queue_free()
	_choice_buttons.clear()
	_showing_choices = false
	_continue_label.visible = true
	_reset_panel_bounds()
	_body_label.text = str(line_data["text"])
	_body_label.visible_characters = 0
	_char_progress = 0.0


func _process(delta: float) -> void:
	if not visible:
		return
	var full_len: int = _body_label.text.length()
	if _body_label.visible_characters < full_len:
		var real_dt: float = clampf(delta / maxf(0.05, Engine.time_scale), 0.0, 0.05)
		_char_progress += real_dt * 46.0
		_body_label.visible_characters = mini(full_len, int(_char_progress))
		if _body_label.visible_characters >= full_len:
			_on_line_finished()


func _on_line_finished() -> void:
	var is_last: bool = (_line_idx >= _lines.size() - 1)
	if is_last and not _choices.is_empty():
		_show_choices()
	else:
		_continue_label.text = "[E / 点击 结束]" if is_last else "[E / 点击 下一句 ▶]"


func _show_choices() -> void:
	_showing_choices = true
	_continue_label.visible = false
	for child in _choices_box.get_children():
		_choices_box.remove_child(child)
		child.queue_free()
	_choice_buttons.clear()

	for i in range(_choices.size()):
		var choice: Dictionary = _choices[i]
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 9)
		btn.text = "  %s" % str(choice.get("label", "继续"))
		btn.pressed.connect(func() -> void: _pick_choice(i))
		_choices_box.add_child(btn)
		_choice_buttons.append(btn)

	_selected_choice = 0
	_choices_box.visible = true
	_refresh_choice_highlight()


func _refresh_choice_highlight() -> void:
	for i in range(_choice_buttons.size()):
		var btn := _choice_buttons[i]
		var raw_label: String = str(_choices[i].get("label", "继续"))
		if i == _selected_choice:
			btn.text = "▶ %s" % raw_label
			btn.add_theme_stylebox_override("normal", _make_box_style(Color(0.22, 0.32, 0.42, 0.96), Color("#ffe082"), 1, 2.0))
			btn.add_theme_color_override("font_color", Color("#fff6cc"))
		else:
			btn.text = "  %s" % raw_label
			btn.add_theme_stylebox_override("normal", _make_box_style(Color(0.12, 0.15, 0.20, 0.9), Color(0.5, 0.56, 0.64, 0.5), 1, 2.0))
			btn.add_theme_color_override("font_color", Color("#dce3eb"))
		btn.add_theme_stylebox_override("hover", _make_box_style(Color(0.24, 0.36, 0.46, 0.98), Color("#ffe082"), 1, 2.0))


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if GameState.is_modal_active("item_showcase") or GameState.is_modal_active("forge"):
		return
	if Time.get_ticks_msec() - _open_time_msec < 160:
		if event.is_action_pressed("interact") or event.is_action_pressed("pause"):
			get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("pause"):
		_close_dialogue()
		get_viewport().set_input_as_handled()
		return

	if _showing_choices:
		if event.is_action_pressed("move_up") or event.is_action_pressed("ui_up"):
			_selected_choice = (_selected_choice - 1 + _choices.size()) % _choices.size()
			_refresh_choice_highlight()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("move_down") or event.is_action_pressed("ui_down"):
			_selected_choice = (_selected_choice + 1) % _choices.size()
			_refresh_choice_highlight()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("interact") or event.is_action_pressed("jump") or event.is_action_pressed("ui_accept"):
			_pick_choice(_selected_choice)
			get_viewport().set_input_as_handled()
		return

	var advance: bool = (
		event.is_action_pressed("interact")
		or event.is_action_pressed("jump")
		or event.is_action_pressed("ui_accept")
		or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT)
	)
	if advance:
		get_viewport().set_input_as_handled()
		if _body_label.visible_characters < _body_label.text.length():
			_body_label.visible_characters = _body_label.text.length()
			_on_line_finished()
		elif _line_idx < _lines.size() - 1:
			_line_idx += 1
			_show_current_line()
		else:
			_close_dialogue()


func _pick_choice(index: int) -> void:
	if index < 0 or index >= _choices.size():
		_close_dialogue()
		return
	var action: Variant = _choices[index].get("action", null)
	# 先干净关闭自身并释放弹窗锁，再执行分支回调（避免连续弹新对话或打造台时锁状态错乱）
	_close_dialogue()
	if action is Callable and (action as Callable).is_valid():
		(action as Callable).call()


func _close_dialogue() -> void:
	if not visible:
		return
	if _portrait_tween != null and _portrait_tween.is_valid():
		_portrait_tween.kill()
		_portrait_tween = null
	_last_portrait_id = ""
	_last_portrait_key = ""
	visible = false
	_showing_choices = false
	EventBus.dialogue_closed.emit()


func _make_box_style(bg: Color, border: Color, bw: int = 1, v_margin: float = 3.0) -> StyleBoxFlat:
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
	sb.content_margin_top = v_margin
	sb.content_margin_bottom = v_margin
	return sb
