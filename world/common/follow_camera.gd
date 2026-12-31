class_name FollowCamera
extends Camera2D
## 平滑像素相机：跟随主角 + 轻微鼠标前瞻 + 方向性打击震屏

@export var target_path: NodePath
@export var follow_speed: float = 8.5
@export var mouse_lookahead_max: float = 18.0

# 非零时，南翼从该凹角向右延伸。室内仍使用普通矩形边界。
var south_corner := Vector2.ZERO
var south_bottom := 0
var _map_bounds := Rect2()
var _target: Node2D = null
var _shake_intensity: float = 0.0
var _shake_duration: float = 0.0
var _shake_timer: float = 0.0
var _shake_dir: Vector2 = Vector2.ZERO
var _zoom_punch_timer: float = 0.0
var _zoom_punch_duration: float = 0.36


func _ready() -> void:
	# limit_* 可继续在场景里声明。关闭引擎的二次钳制，小房间由下方逐轴居中。
	limit_enabled = false
	get_viewport().size_changed.connect(_on_viewport_resized)
	if not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node2D
	if _target != null:
		global_position = _target.global_position
	EventBus.camera_shake_requested.connect(_on_shake_requested)
	EventBus.perfect_dodge_triggered.connect(_on_perfect_dodge_triggered)


func set_map_bounds(rect: Rect2) -> void:
	_map_bounds = rect


func _on_viewport_resized() -> void:
	_constrain_view()
	force_update_scroll()


func set_target(node: Node2D) -> void:
	_target = node
	if _target != null:
		global_position = _target.global_position


func snap_to_target() -> void:
	if _target != null and is_instance_valid(_target):
		global_position = _target.global_position + Vector2(0, -12)
		offset = Vector2.ZERO
		_constrain_view()
		reset_smoothing()
		force_update_scroll()


func _process(delta: float) -> void:
	if _target != null and is_instance_valid(_target):
		var look_offset := Vector2.ZERO
		if not GameState.is_modal_open:
			var mouse_delta := get_global_mouse_position() - _target.global_position
			look_offset = (mouse_delta * 0.08).limit_length(mouse_lookahead_max)
		var desired := _target.global_position + Vector2(0, -12) + look_offset
		global_position = global_position.lerp(desired, clampf(follow_speed * delta, 0.0, 1.0))

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var decay: float = _shake_timer / maxf(0.01, _shake_duration)
		var jitter := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake_intensity * decay
		var directional := _shake_dir * (_shake_intensity * 0.75 * decay)
		offset = jitter + directional
	else:
		offset = Vector2.ZERO

	# 极限闪避镜头微推拉（Zoom Punch），按真实时间平滑回弹绝不卡死
	if _zoom_punch_timer > 0.0:
		var real_dt: float = clampf(delta / maxf(0.05, Engine.time_scale), 0.0, 0.05)
		_zoom_punch_timer = maxf(0.0, _zoom_punch_timer - real_dt)
		var elapsed: float = _zoom_punch_duration - _zoom_punch_timer
		var z_val: float = 1.0
		if elapsed < 0.07:
			z_val = lerpf(1.0, 1.055, elapsed / 0.07)
		else:
			var back_t: float = clampf((elapsed - 0.07) / maxf(0.05, _zoom_punch_duration - 0.07), 0.0, 1.0)
			z_val = lerpf(1.055, 1.0, back_t * back_t * (3.0 - 2.0 * back_t))
		zoom = Vector2(z_val, z_val)
	elif not zoom.is_equal_approx(Vector2.ONE):
		zoom = Vector2.ONE
	_constrain_view()


func _constrain_view() -> void:
	# 按未推近时的视口留足余量，震屏 offset 也必须在可视域内。
	var half := (get_viewport_rect().size * 0.5).ceil()
	var bounds := _map_bounds
	if not bounds.has_area():
		bounds = Rect2(limit_left, limit_top, limit_right - limit_left, limit_bottom - limit_top)
	var lower := bounds.position
	var upper := bounds.end
	if south_bottom > 0 and is_instance_valid(_target):
		var pos := _target.global_position
		var south := pos.x >= south_corner.x and pos.y >= south_corner.y
		# 北岸从西向东时，画面左边完全越过凹角后才渐放下沿。
		# 南北通道远在过渡带以东，切换翼区时两套约束的结果相同。
		var clearance := global_position.x - half.x - south_corner.x
		var blend := 1.0 if south else smoothstep(0.0, 288.0, clearance)
		upper.y = floorf(lerpf(south_corner.y, float(south_bottom), blend))
		if upper.y > south_corner.y:
			lower.x = south_corner.x
	var low := lower + half
	var high := upper - half
	# expand 可能只在某一轴超过房间。先收敛成单点，再分别限制跟随和震屏。
	if low.x > high.x:
		low.x = (lower.x + upper.x) * 0.5
		high.x = low.x
	if low.y > high.y:
		low.y = (lower.y + upper.y) * 0.5
		high.y = low.y
	global_position = global_position.clamp(low, high)
	offset = (global_position + offset).clamp(low, high) - global_position


func _on_perfect_dodge_triggered(_world_pos: Vector2) -> void:
	_zoom_punch_timer = _zoom_punch_duration
	_on_shake_requested(1.9, 0.12, Vector2.ZERO)


func _on_shake_requested(intensity: float, duration: float, direction: Vector2) -> void:
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_duration = maxf(duration, 0.06)
	_shake_timer = _shake_duration
	_shake_dir = direction.normalized() if direction.length_squared() > 0.001 else Vector2.ZERO
