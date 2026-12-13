class_name FollowCamera
extends Camera2D
## 平滑像素相机：跟随主角 + 轻微鼠标前瞻 + 方向性打击震屏

@export var target_path: NodePath
@export var follow_speed: float = 8.5
@export var mouse_lookahead_max: float = 18.0

var _target: Node2D = null
var _shake_intensity: float = 0.0
var _shake_duration: float = 0.0
var _shake_timer: float = 0.0
var _shake_dir: Vector2 = Vector2.ZERO
var _zoom_punch_timer: float = 0.0
var _zoom_punch_duration: float = 0.36


func _ready() -> void:
	if not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node2D
	if _target != null:
		global_position = _target.global_position
	EventBus.camera_shake_requested.connect(_on_shake_requested)
	EventBus.perfect_dodge_triggered.connect(_on_perfect_dodge_triggered)


func set_target(node: Node2D) -> void:
	_target = node
	if _target != null:
		global_position = _target.global_position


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


func _on_perfect_dodge_triggered(_world_pos: Vector2) -> void:
	_zoom_punch_timer = _zoom_punch_duration
	_on_shake_requested(1.9, 0.12, Vector2.ZERO)


func _on_shake_requested(intensity: float, duration: float, direction: Vector2) -> void:
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_duration = maxf(duration, 0.06)
	_shake_timer = _shake_duration
	_shake_dir = direction.normalized() if direction.length_squared() > 0.001 else Vector2.ZERO
