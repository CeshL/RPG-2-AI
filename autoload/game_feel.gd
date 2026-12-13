extends Node
## 打击感辅助单例：基于真实毫秒时钟处理不卡死的全局顿帧（Hitstop）与极限闪避「一顿一慢」子弹时间

var _hitstop_end_msec: int = 0
var _hitstop_scale: float = 0.06
var _slowmo_end_msec: int = 0
var _slowmo_scale: float = 0.36


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func trigger_hitstop(duration: float, time_scale: float = 0.06) -> void:
	if duration <= 0.0:
		return
	var now: int = Time.get_ticks_msec()
	var target_end: int = now + int(duration * 1000.0)
	if now < _hitstop_end_msec:
		_hitstop_scale = minf(_hitstop_scale, time_scale)
	else:
		_hitstop_scale = time_scale
	_hitstop_end_msec = maxi(_hitstop_end_msec, target_end)
	Engine.time_scale = _hitstop_scale


func trigger_perfect_dodge_slowmo(freeze_sec: float = 0.05, slowmo_sec: float = 0.34, slow_scale: float = 0.36) -> void:
	var now: int = Time.get_ticks_msec()
	var freeze_end: int = now + int(freeze_sec * 1000.0)
	var slow_end: int = freeze_end + int(slowmo_sec * 1000.0)
	_hitstop_scale = 0.05
	_hitstop_end_msec = maxi(_hitstop_end_msec, freeze_end)
	_slowmo_scale = slow_scale
	_slowmo_end_msec = maxi(_slowmo_end_msec, slow_end)
	Engine.time_scale = _hitstop_scale


func is_slowmo_active() -> bool:
	var now: int = Time.get_ticks_msec()
	return now >= _hitstop_end_msec and now < _slowmo_end_msec


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_msec()
	if now < _hitstop_end_msec:
		Engine.time_scale = _hitstop_scale
	elif now < _slowmo_end_msec:
		var remain_sec: float = float(_slowmo_end_msec - now) / 1000.0
		if remain_sec < 0.10:
			var t: float = clampf(1.0 - (remain_sec / 0.10), 0.0, 1.0)
			Engine.time_scale = lerpf(_slowmo_scale, 1.0, t)
		else:
			Engine.time_scale = _slowmo_scale
	else:
		if not is_equal_approx(Engine.time_scale, 1.0):
			Engine.time_scale = 1.0
