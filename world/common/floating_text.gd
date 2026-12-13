class_name FloatingText
extends Node2D
## 打击飘字组件（支持普通伤害与暴击放大强调）

var _label: Label = null


static func spawn(parent_node: Node, world_pos: Vector2, text: String, color: Color, is_crit: bool = false) -> void:
	var ft := FloatingText.new()
	ft.global_position = world_pos
	ft.z_index = 40
	parent_node.add_child(ft)
	ft.setup(text, color, is_crit)


func setup(text: String, color: Color, is_crit: bool) -> void:
	_label = Label.new()
	_label.text = text
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = Vector2(-48, -12)
	_label.custom_minimum_size = Vector2(96, 20)
	_label.add_theme_font_size_override("font_size", 14 if is_crit else 10)
	_label.add_theme_color_override("font_color", color)
	_label.add_theme_color_override("font_outline_color", Color("#171921"))
	_label.add_theme_constant_override("outline_size", 3)
	add_child(_label)

	scale = Vector2(1.45, 1.45) if is_crit else Vector2(0.85, 0.85)
	var rise: float = 28.0 if is_crit else 20.0
	var dur: float = 0.72 if is_crit else 0.56

	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "position:y", position.y - rise, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 0.0, dur * 0.45).set_delay(dur * 0.55)
	tw.chain().tween_callback(queue_free)
