class_name WindWaveProjectile
extends Area2D
## 词条 ①「蓄力风刃剑气」投射物：可穿透多名敌人、飞越水面、带青白风粒拖尾并按 Hurtbox 去重

@onready var sprite: Sprite2D = $Sprite

var _direction: Vector2 = Vector2.RIGHT
var _speed: float = 268.0
var _damage: DamageData = null
var _lifetime: float = 0.62
var _max_lifetime: float = 0.62
var _pierce_left: int = 4
var _hit_hurtboxes: Array[Area2D] = []
var _trail_timer: float = 0.0
var _expired: bool = false


func setup(dir: Vector2, damage: DamageData, speed: float = 268.0, lifetime: float = 0.62, pierce_count: int = 4) -> void:
	_direction = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	_damage = damage
	_speed = speed
	_lifetime = maxf(0.18, lifetime)
	_max_lifetime = _lifetime
	_pierce_left = pierce_count
	rotation = _direction.angle()


func _ready() -> void:
	collision_layer = 8   # Layer 4: player_hitbox
	collision_mask = 65   # Layer 1 (world) + Layer 7 (enemy_hurtbox)
	monitoring = true
	monitorable = false

	sprite.texture = PixelArtFactory.get_wind_wave_texture()
	scale = Vector2(0.84, 0.84)

	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _expired:
		return
	global_position += _direction * _speed * delta
	_lifetime -= delta
	var progress: float = 1.0 - clampf(_lifetime / maxf(0.05, _max_lifetime), 0.0, 1.0)
	var cur_scale: float = lerpf(0.84, 1.32, progress)
	scale = Vector2(cur_scale, cur_scale)
	if _lifetime < 0.16:
		modulate.a = clampf(_lifetime / 0.16, 0.0, 1.0)

	if _lifetime <= 0.0:
		_expired = true
		queue_free()
		return

	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.028
		_spawn_wind_spark()


func _on_area_entered(area: Area2D) -> void:
	if _expired or _damage == null:
		return
	if area in _hit_hurtboxes:
		return
	if area is Hurtbox:
		var hurtbox := area as Hurtbox
		if hurtbox.receive_hit(_damage):
			_hit_hurtboxes.append(area)
			GameFeel.trigger_hitstop(_damage.hitstop_duration)
			EventBus.camera_shake_requested.emit(_damage.shake_intensity, 0.12, _direction)
			_spawn_hit_burst()
			if _pierce_left > 0:
				_pierce_left -= 1
			else:
				_expired = true
				queue_free()


func _on_body_entered(body: Node2D) -> void:
	if _expired:
		return
	if body != null and body.is_in_group("water_barrier"):
		return
	_expired = true
	_spawn_hit_burst()
	queue_free()


func _spawn_wind_spark() -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var spark := ColorRect.new()
	spark.size = Vector2(5, 2)
	spark.color = Color(0.62, 0.98, 1.0, 0.78)
	var perp := Vector2(-_direction.y, _direction.x)
	spark.global_position = global_position - _direction * 6.0 + perp * randf_range(-14.0, 14.0)
	spark.rotation = rotation
	parent_node.add_child(spark)
	var tw := spark.create_tween()
	tw.tween_property(spark, "modulate:a", 0.0, 0.18)
	tw.tween_callback(spark.queue_free)


func _spawn_hit_burst() -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	for i in range(6):
		var p := ColorRect.new()
		p.size = Vector2(3, 2)
		p.color = Color("#9ef7ff") if (i % 2 == 0) else Color("#ffffff")
		p.global_position = global_position + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))
		parent_node.add_child(p)
		var out_dir := _direction.rotated(randf_range(-1.4, 1.4)) * randf_range(12.0, 28.0)
		var tw := p.create_tween().set_parallel(true)
		tw.tween_property(p, "position", p.position + out_dir, 0.2).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "modulate:a", 0.0, 0.2)
		tw.chain().tween_callback(p.queue_free)
