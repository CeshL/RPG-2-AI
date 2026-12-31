extends CanvasLayer
## 全局跨图淡入淡出过渡管理器（配合 GameState.next_spawn_id 与 is_transitioning 操作锁）

var _fade_rect: ColorRect = null


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.05, 0.07, 0.10, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_fade_rect)


func change_scene(target_scene_path: String, spawn_id: String = "default", preserve_hp: float = -1.0) -> void:
	if GameState.is_transitioning:
		return
	if target_scene_path.is_empty() or not ResourceLoader.exists(target_scene_path):
		push_warning("SceneTransition: 目标场景不存在 -> %s" % target_scene_path)
		return

	GameState.is_transitioning = true
	GameState.next_spawn_id = spawn_id
	if preserve_hp > 0.0:
		GameState.player_hp_cache = preserve_hp

	# 淡入黑幕
	var fade_in := create_tween()
	fade_in.tween_property(_fade_rect, "color:a", 1.0, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await fade_in.finished

	var err := get_tree().change_scene_to_file(target_scene_path)
	if err != OK:
		push_error("SceneTransition: 切换场景失败 (%d) -> %s" % [err, target_scene_path])

	await get_tree().process_frame
	await get_tree().process_frame

	# 淡出黑幕
	var fade_out := create_tween()
	fade_out.tween_property(_fade_rect, "color:a", 0.0, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await fade_out.finished

	GameState.is_transitioning = false


func fade_and_execute(
	mid_callback: Callable,
	fade_color: Color = Color(0.05, 0.11, 0.16, 0.0),
	fade_in_sec: float = 0.20,
	fade_out_sec: float = 0.26
) -> void:
	if GameState.is_transitioning:
		return
	GameState.is_transitioning = true
	_fade_rect.color = Color(fade_color.r, fade_color.g, fade_color.b, 0.0)

	var fade_in := create_tween()
	fade_in.tween_property(_fade_rect, "color:a", 1.0, fade_in_sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await fade_in.finished

	if mid_callback.is_valid():
		mid_callback.call()

	await get_tree().physics_frame
	await get_tree().physics_frame

	var fade_out := create_tween()
	fade_out.tween_property(_fade_rect, "color:a", 0.0, fade_out_sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await fade_out.finished

	_fade_rect.color = Color(0.05, 0.07, 0.10, 0.0)
	GameState.is_transitioning = false
