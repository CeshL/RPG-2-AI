class_name CuttableBush
extends CombatActor
## 可挥剑割开的野花草丛：爆开落叶像素粒子 + 几秒后重生便于测试

@export var regrow_delay: float = 8.0

@onready var sprite: Sprite2D = $Sprite
@onready var hurtbox: Hurtbox = $Hurtbox

var _is_cut: bool = false


func _ready() -> void:
	faction = Faction.NEUTRAL
	max_hp = 1.0
	super._ready()
	sprite.texture = PixelArtFactory.get_cuttable_bush(false)
	hurtbox.set_actor(self)
	damaged.connect(_on_cut)


func _on_cut(damage: DamageData) -> void:
	if _is_cut:
		return
	_is_cut = true
	hurtbox.invincible = true
	sprite.texture = PixelArtFactory.get_cuttable_bush(true)
	_spawn_leaf_burst(damage.knockback_dir)

	if randf() < 0.45:
		GameState.add_item_by_id("pine_herb", 1, false)
		EventBus.floating_text_requested.emit(global_position + Vector2(0, -22), "+1 松林草药", Color("#a9f28d"), false)

	await get_tree().create_timer(regrow_delay).timeout
	if not is_instance_valid(self):
		return
	_is_cut = false
	is_dead = false
	current_hp = max_hp
	hurtbox.invincible = false
	sprite.texture = PixelArtFactory.get_cuttable_bush(false)
	sprite.scale = Vector2(0.5, 0.5)
	var tw := create_tween()
	tw.tween_property(sprite, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _spawn_leaf_burst(push_dir: Vector2) -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var colors := [Color("#569151"), Color("#7db562"), Color("#f7f2d0"), Color("#f2c75c")]
	for i in range(6):
		var leaf := ColorRect.new()
		leaf.size = Vector2(3, 3)
		leaf.color = colors[i % colors.size()]
		parent_node.add_child(leaf)
		leaf.global_position = global_position + Vector2(randf_range(-6.0, 6.0), randf_range(-14.0, -4.0))

		var drift := (push_dir * randf_range(12.0, 26.0)) + Vector2(randf_range(-14.0, 14.0), randf_range(-20.0, -6.0))
		var tw := leaf.create_tween().set_parallel(true)
		tw.tween_property(leaf, "position", leaf.position + drift, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(leaf, "modulate:a", 0.0, 0.38)
		tw.chain().tween_callback(leaf.queue_free)
