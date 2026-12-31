class_name ForgeOverlay
extends Control
## 红炉铁匠铺装备打造面板：纯读取 ForgeRecipeData .tres 卡片，支持三大词条神装打造、一键装备与方案 C 稀有展示卡联动

var _recipes: Array[ForgeRecipeData] = []
var _selected_idx: int = 0
var _open_time_msec: int = 0

var _materials_label: Label = null
var _recipe_list_box: VBoxContainer = null
var _detail_icon: TextureRect = null
var _detail_name: Label = null
var _detail_slot: Label = null
var _detail_perk: Label = null
var _detail_desc: Label = null
var _cost_label: Label = null
var _craft_button: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	EventBus.forge_opened.connect(_on_forge_opened)
	EventBus.inventory_changed.connect(func(_inv: Dictionary) -> void:
		if visible:
			_refresh_all()
	)
	EventBus.equipment_changed.connect(func(_eq: Dictionary) -> void:
		if visible:
			_refresh_all()
	)


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.04, 0.04, 0.06, 0.72)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(534, 276)
	UiNinePatchTheme.apply_panel_style(card, UiNinePatchTheme.make_panel_main())
	center.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	card.add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	margin.add_child(root_v)

	# 顶部标题与素材持有量
	var header := HBoxContainer.new()
	root_v.add_child(header)

	var title := Label.new()
	title.text = "⚒ 红炉铁匠铺 · 手感质变词条打造台"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color("#ffd478"))
	header.add_child(title)

	_materials_label = Label.new()
	_materials_label.add_theme_font_size_override("font_size", 9)
	_materials_label.add_theme_color_override("font_color", Color("#8ef2ff"))
	header.add_child(_materials_label)

	var close_btn := Button.new()
	close_btn.text = "✕ 关闭 [Esc]"
	close_btn.add_theme_font_size_override("font_size", 8)
	UiNinePatchTheme.apply_button_styles(close_btn, false, Vector2(8, 3))
	close_btn.pressed.connect(_close_forge)
	header.add_child(close_btn)

	# 主体左右双栏
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	root_v.add_child(body)

	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(204, 0)
	UiNinePatchTheme.apply_panel_style(left_panel, UiNinePatchTheme.make_slot_normal(Vector2.ZERO))
	body.add_child(left_panel)

	var left_margin := MarginContainer.new()
	left_margin.add_theme_constant_override("margin_left", 6)
	left_margin.add_theme_constant_override("margin_right", 6)
	left_margin.add_theme_constant_override("margin_top", 6)
	left_margin.add_theme_constant_override("margin_bottom", 6)
	left_panel.add_child(left_margin)

	_recipe_list_box = VBoxContainer.new()
	_recipe_list_box.add_theme_constant_override("separation", 6)
	left_margin.add_child(_recipe_list_box)

	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiNinePatchTheme.apply_panel_style(right_panel, UiNinePatchTheme.make_slot_normal(Vector2.ZERO))
	body.add_child(right_panel)

	var right_margin := MarginContainer.new()
	right_margin.add_theme_constant_override("margin_left", 10)
	right_margin.add_theme_constant_override("margin_right", 10)
	right_margin.add_theme_constant_override("margin_top", 8)
	right_margin.add_theme_constant_override("margin_bottom", 8)
	right_panel.add_child(right_margin)

	var right_v := VBoxContainer.new()
	right_v.add_theme_constant_override("separation", 6)
	right_margin.add_child(right_v)

	var top_item := HBoxContainer.new()
	top_item.add_theme_constant_override("separation", 10)
	right_v.add_child(top_item)

	var icon_box := PanelContainer.new()
	icon_box.custom_minimum_size = Vector2(48, 48)
	UiNinePatchTheme.apply_panel_style(icon_box, UiNinePatchTheme.make_slot_active(Vector2(4, 4)))
	top_item.add_child(icon_box)

	_detail_icon = TextureRect.new()
	_detail_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_detail_icon.custom_minimum_size = Vector2(40, 40)
	icon_box.add_child(_detail_icon)

	var name_col := VBoxContainer.new()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.alignment = BoxContainer.ALIGNMENT_CENTER
	top_item.add_child(name_col)

	_detail_slot = Label.new()
	_detail_slot.add_theme_font_size_override("font_size", 8)
	_detail_slot.add_theme_color_override("font_color", Color("#ffd478"))
	name_col.add_child(_detail_slot)

	_detail_name = Label.new()
	_detail_name.add_theme_font_size_override("font_size", 13)
	_detail_name.add_theme_color_override("font_color", Color("#faf6e8"))
	name_col.add_child(_detail_name)

	var perk_panel := PanelContainer.new()
	UiNinePatchTheme.apply_panel_style(perk_panel, UiNinePatchTheme.make_slot_normal(Vector2(8, 5), Color(0.86, 1.0, 0.98, 1.0)))
	right_v.add_child(perk_panel)

	_detail_perk = Label.new()
	_detail_perk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_perk.add_theme_font_size_override("font_size", 9)
	_detail_perk.add_theme_color_override("font_color", Color("#80ffd4"))
	perk_panel.add_child(_detail_perk)

	_detail_desc = Label.new()
	_detail_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.add_theme_font_size_override("font_size", 8)
	_detail_desc.add_theme_color_override("font_color", Color("#cbd4de"))
	right_v.add_child(_detail_desc)

	_cost_label = Label.new()
	_cost_label.add_theme_font_size_override("font_size", 9)
	right_v.add_child(_cost_label)

	_craft_button = Button.new()
	_craft_button.custom_minimum_size = Vector2(0, 28)
	_craft_button.add_theme_font_size_override("font_size", 10)
	UiNinePatchTheme.apply_button_styles(_craft_button, true, Vector2(10, 5))
	_craft_button.pressed.connect(_on_craft_pressed)
	right_v.add_child(_craft_button)


func _on_forge_opened(recipes: Array) -> void:
	_recipes.clear()
	for r in recipes:
		if r is ForgeRecipeData:
			_recipes.append(r as ForgeRecipeData)
	_selected_idx = 0
	_open_time_msec = Time.get_ticks_msec()
	visible = true
	_refresh_all()


func _refresh_all() -> void:
	_materials_label.text = "蓝晶矿 ×%d  |  草药 ×%d  " % [
		GameState.get_item_count("blue_crystal_ore"),
		GameState.get_item_count("pine_herb"),
	]

	for child in _recipe_list_box.get_children():
		child.queue_free()

	for i in range(_recipes.size()):
		var recipe := _recipes[i]
		if recipe.result_item == null:
			continue
		var item := recipe.result_item
		var owned: bool = GameState.has_equipment(item.item_id)
		var equipped: bool = GameState.is_item_equipped(item.item_id)
		var craftable: bool = GameState.can_craft_recipe(recipe)

		var status_txt := "★ 已穿戴" if equipped else ("✓ 已打造" if owned else ("⚒ 可打造" if craftable else "缺素材"))
		var is_sel := (i == _selected_idx)
		var normal_sb: StyleBox = UiNinePatchTheme.make_slot_active() if is_sel else UiNinePatchTheme.make_slot_normal()
		var hover_sb: StyleBox = UiNinePatchTheme.make_slot_active()
		var card := _make_recipe_card_button(
			PixelArtFactory.get_item_icon(item.icon_id),
			item.display_name,
			"[%s]" % status_txt,
			is_sel,
			normal_sb,
			hover_sb,
			func() -> void:
				_selected_idx = i
				_refresh_all()
		)
		_recipe_list_box.add_child(card)

	_refresh_detail()


func _refresh_detail() -> void:
	if _recipes.is_empty() or _selected_idx >= _recipes.size():
		return
	var recipe := _recipes[_selected_idx]
	var item := recipe.result_item
	if item == null:
		return

	_detail_icon.texture = PixelArtFactory.get_item_icon(item.icon_id)
	var slot_name: String = str(GameState.SLOT_LABELS.get(item.equip_slot, "装备"))
	_detail_slot.text = "槽位：%s · 红炉传家配方" % slot_name
	_detail_name.text = item.display_name
	_detail_perk.text = "✦ %s" % item.perk_text
	_detail_desc.text = item.description

	var owned: bool = GameState.has_equipment(item.item_id)
	var equipped: bool = GameState.is_item_equipped(item.item_id)
	var cost_parts: Array[String] = []
	var all_enough := true

	if not recipe.cost_item_1_id.is_empty() and recipe.cost_item_1_count > 0:
		var c1 := GameState.get_item_data(recipe.cost_item_1_id)
		var have1: int = GameState.get_item_count(recipe.cost_item_1_id)
		if have1 < recipe.cost_item_1_count:
			all_enough = false
		var n1 := c1.display_name if c1 != null else recipe.cost_item_1_id
		cost_parts.append("%s %d/%d" % [n1, have1, recipe.cost_item_1_count])

	if not recipe.cost_item_2_id.is_empty() and recipe.cost_item_2_count > 0:
		var c2 := GameState.get_item_data(recipe.cost_item_2_id)
		var have2: int = GameState.get_item_count(recipe.cost_item_2_id)
		if have2 < recipe.cost_item_2_count:
			all_enough = false
		var n2 := c2.display_name if c2 != null else recipe.cost_item_2_id
		cost_parts.append("%s %d/%d" % [n2, have2, recipe.cost_item_2_count])

	if owned:
		_cost_label.text = "打造状态：已收录进旅人装备库（按 Tab 可随时切换）"
		_cost_label.add_theme_color_override("font_color", Color("#ffe082"))
		if equipped:
			_craft_button.disabled = true
			_craft_button.text = "★ 当前已穿戴生效中"
		else:
			_craft_button.disabled = false
			_craft_button.text = "✓ 立即穿戴此装备"
	else:
		_cost_label.text = "所需材料：" + "   |   ".join(cost_parts)
		_cost_label.add_theme_color_override("font_color", Color("#94f2a8") if all_enough else Color("#ff8a80"))
		_craft_button.disabled = not all_enough
		_craft_button.text = "⚒ 立即锻造并自动穿戴！" if all_enough else "素材不足（溪谷与镇口发光矿簇可挥剑采集）"
	UiNinePatchTheme.apply_button_styles(_craft_button, not _craft_button.disabled, Vector2(10, 5))


func _on_craft_pressed() -> void:
	if _recipes.is_empty() or _selected_idx >= _recipes.size():
		return
	var recipe := _recipes[_selected_idx]
	var item := recipe.result_item
	if item == null:
		return

	if GameState.has_equipment(item.item_id):
		GameState.equip_item(item.item_id)
		EventBus.toast_requested.emit("已穿戴：%s！" % item.display_name)
		_refresh_all()
		return

	if GameState.craft_recipe(recipe):
		EventBus.toast_requested.emit("锻造成功！已自动装备【%s】" % item.display_name)
		# 方案 C 稀有展示卡直接浮在打造台上方，关掉卡片后继续打造下一件！
		EventBus.item_showcase_opened.emit(item, 1)
		_refresh_all()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if GameState.is_modal_active("item_showcase"):
		return
	if Time.get_ticks_msec() - _open_time_msec < 160:
		return
	if event.is_action_pressed("pause"):
		_close_forge()
		get_viewport().set_input_as_handled()


func _close_forge() -> void:
	if not visible:
		return
	visible = false
	EventBus.forge_closed.emit()


func _make_recipe_card_button(
	icon_tex: Texture2D,
	item_name: String,
	status_text: String,
	is_selected: bool,
	normal_style: StyleBox,
	hover_style: StyleBox,
	on_pressed: Callable
) -> PanelContainer:
	var wrapper := PanelContainer.new()
	wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrapper.custom_minimum_size = Vector2(0, 38)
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
	ic.custom_minimum_size = Vector2(26, 26)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)

	var text_col := VBoxContainer.new()
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_col.add_theme_constant_override("separation", 1)
	row.add_child(text_col)

	var name_lbl := Label.new()
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.text = item_name
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.add_theme_font_size_override("font_size", 9)
	name_lbl.add_theme_color_override("font_color", Color("#fff2c2") if is_selected else Color("#edf4fa"))
	text_col.add_child(name_lbl)

	var status_lbl := Label.new()
	status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_lbl.text = status_text
	status_lbl.add_theme_font_size_override("font_size", 8)
	status_lbl.add_theme_color_override("font_color", Color("#9be8ff") if is_selected else Color("#9db0c4"))
	text_col.add_child(status_lbl)

	return wrapper
