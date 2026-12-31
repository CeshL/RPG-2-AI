class_name CrabBubbleProjectile
extends Hitbox
## 标准 Hitbox 统一处理命中和翻滚销账。水泡接触一次便破裂。

var arena: Rect2
var _velocity := Vector2.ZERO
var _life := 3.2


func _ready() -> void:
	collision_layer = 32
	collision_mask = 16
	var cs := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 8
	cs.shape = circle
	add_child(cs)
	super._ready()
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	z_index = 3


func launch(source: CombatActor, direction: Vector2, speed: float) -> void:
	_velocity = direction * speed
	begin_swing(DamageData.create(15, direction, 95, false, 0.04, 2.0, source.faction, source))


func _physics_process(delta: float) -> void:
	if GameState.is_input_locked():
		return
	_life -= delta
	if _life <= 0 or not arena.has_point(global_position):
		burst()
		return
	global_position += _velocity * delta
	super._physics_process(delta)


func _try_hit_area(area: Area2D) -> void:
	if GameState.is_input_locked() or is_queued_for_deletion():
		return
	super._try_hit_area(area)
	if area in _hit_hurtboxes:
		burst()


func burst() -> void:
	end_swing()
	queue_free()


func _draw() -> void:
	draw_circle(Vector2.ZERO, 14, Color("#2477ff38"))
	draw_circle(Vector2.ZERO, 8, Color("#2989dda0"))
	draw_arc(Vector2.ZERO, 8, 0, TAU, 20, Color("#7dfcff"), 2)
	draw_circle(Vector2(-3, -3), 2, Color.WHITE)
