class_name ArrowProjectile
extends Area2D
## 副手弓箭投射物：走 Layer 4 (player_hitbox) ↔ Layer 7 (enemy_hurtbox) + Layer 1 (world)，
## 自动遵循 DamageData 与 Faction 阵营校验，飞行超时自动销毁防内存泄漏

@onready var sprite: Sprite2D = $Sprite

var _direction: Vector2 = Vector2.RIGHT
var _speed: float = 340.0
var _damage: DamageData = null
var _lifetime: float = 1.4
var _pierce_left: int = 0
var _is_charged: bool = false
var _hit_hurtboxes: Array[Area2D] = []
var _trail_timer: float = 0.0
var _expired: bool = false


func setup(dir: Vector2, speed: float, damage: DamageData, lifetime: float, charged: bool, pierce_count: int = 0) -> void:
	_direction = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	_speed = speed
	_damage = damage
	_lifetime = maxf(0.15, lifetime)
	_is_charged = charged
	_pierce_left = pierce_count
	rotation = _direction.angle()


func _ready() -> void:
	collision_layer = 8   # Layer 4: player_hitbox
	collision_mask = 65   # Layer 1 (world) + Layer 7 (enemy_hurtbox)
	monitoring = true
	monitorable = false

	sprite.texture = PixelArtFactory.get_arrow_texture(_is_charged)
	if _is_charged:
		sprite.scale = Vector2(1.15, 1.15)
		sprite.modulate = Color(1.15, 1.1, 0.95, 1.0)

	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _expired:
		return
	global_position += _direction * _speed * delta
	_lifetime -= delta
	if _lifetime <= 0.0:
		_expired = true
		queue_free()
		return

	if _is_charged:
		_trail_timer -= delta
		if _trail_timer <= 0.0:
			_trail_timer = 0.032
			_spawn_trail_spark()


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
	# 低矮水面/沟壑阻挡脚步但不挡飞过上空的箭矢
	if body != null and body.is_in_group("water_barrier"):
		return
	_expired = true
	_spawn_hit_burst()
	queue_free()


func _spawn_trail_spark() -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var spark := ColorRect.new()
	spark.size = Vector2(4, 2)
	spark.color = Color(0.55, 0.96, 1.0, 0.78)
	spark.global_position = global_position - _direction * 6.0 + Vector2(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0))
	spark.rotation = rotation
	parent_node.add_child(spark)
	var tw := spark.create_tween()
	tw.tween_property(spark, "modulate:a", 0.0, 0.16)
	tw.tween_callback(spark.queue_free)


func _spawn_hit_burst() -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var col := Color("#ffe98a") if _is_charged else Color("#e6f4ff")
	for i in range(4):
		var p := ColorRect.new()
		p.size = Vector2(2, 2)
		p.color = col
		p.global_position = global_position
		parent_node.add_child(p)
		var out_dir := (-_direction).rotated(randf_range(-1.1, 1.1)) * randf_range(10.0, 22.0)
		var tw := p.create_tween().set_parallel(true)
		tw.tween_property(p, "position", p.position + out_dir, 0.18).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "modulate:a", 0.0, 0.18)
		tw.chain().tween_callback(p.queue_free)
