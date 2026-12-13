class_name Hitbox
extends Area2D
## 通用攻击判定区：单次挥砍内自动去重，避免一刀命中同一目标多帧

signal hit_landed(hurtbox: Area2D, damage: DamageData)

var _swing_active: bool = false
var _current_damage: DamageData = null
var _hit_hurtboxes: Array[Area2D] = []


func _ready() -> void:
	monitoring = true
	monitorable = false
	area_entered.connect(_on_area_entered)


func begin_swing(damage: DamageData) -> void:
	_current_damage = damage
	_hit_hurtboxes.clear()
	_swing_active = true
	_scan_overlaps()


func end_swing() -> void:
	_swing_active = false
	_current_damage = null
	_hit_hurtboxes.clear()


func _physics_process(_delta: float) -> void:
	if _swing_active:
		_scan_overlaps()


func _on_area_entered(area: Area2D) -> void:
	if _swing_active:
		_try_hit_area(area)


func _scan_overlaps() -> void:
	for area in get_overlapping_areas():
		_try_hit_area(area)


func _try_hit_area(area: Area2D) -> void:
	if not _swing_active or _current_damage == null:
		return
	if area in _hit_hurtboxes:
		return
	if area is Hurtbox:
		var hurtbox := area as Hurtbox
		# 若目标正处于翻滚无敌帧，立刻把本次挥击记入去重名单并触发「闪避成功」，防止后续尾帧补刀
		if hurtbox.is_dodge_evading and hurtbox.can_hostile_hit(_current_damage):
			_hit_hurtboxes.append(area)
			hurtbox.notify_dodged(_current_damage)
			return
		if hurtbox.receive_hit(_current_damage):
			_hit_hurtboxes.append(area)
			emit_signal("hit_landed", hurtbox, _current_damage)
