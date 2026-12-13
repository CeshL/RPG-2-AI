class_name OreVein
extends CombatActor
## 可挥剑开采的发光蓝晶矿簇：走 CombatActor + Hurtbox（Layer 7），挖空后写入 world_flags 持久记忆

@export var ore_id: String = "valley_ore_vein_01"
@export var reward_item_id: String = "blue_crystal_ore"
@export var reward_count: int = 2

@onready var shadow: Sprite2D = $Shadow
@onready var sprite: Sprite2D = $Sprite
@onready var hurtbox: Hurtbox = $Hurtbox

var _depleted: bool = false
var _pulse: float = 0.0
var _shake_tween: Tween = null


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	faction = Faction.NEUTRAL
	max_hp = 22.0
	super._ready()

	shadow.texture = PixelArtFactory.get_shadow_texture(32, 10)
	_depleted = GameState.has_flag("ore_" + ore_id)
	sprite.texture = PixelArtTown.get_ore_vein_texture(_depleted)
	hurtbox.set_actor(self)
	hurtbox.invincible = _depleted
	damaged.connect(_on_mined_hit)
	died.connect(_on_ore_broken)


func _process(delta: float) -> void:
	if _depleted:
		return
	_pulse += delta * 3.0
	var g := 1.0 + sin(_pulse) * 0.08
	sprite.modulate = Color(g * 0.96, g * 1.04, g * 1.12, 1.0)


func _on_mined_hit(damage: DamageData) -> void:
	if _depleted:
		return
	sprite.modulate = Color(1.9, 2.2, 2.5, 1.0)
	_spawn_shards(3)
	EventBus.floating_text_requested.emit(
		global_position + Vector2(0, -30),
		"开采!",
		Color("#7ef5ff"),
		false
	)
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	sprite.position = Vector2(damage.knockback_dir.x * 3.0, -14.0)
	_shake_tween = create_tween()
	_shake_tween.tween_property(sprite, "position", Vector2(0, -14.0), 0.16).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _on_ore_broken() -> void:
	if _depleted:
		return
	_depleted = true
	hurtbox.invincible = true
	GameState.set_flag("ore_" + ore_id, true)
	sprite.texture = PixelArtTown.get_ore_vein_texture(true)
	sprite.modulate = Color.WHITE
	_spawn_shards(8)

	var item := GameState.get_item_data(reward_item_id)
	if item != null:
		GameState.add_item(item, reward_count)
		EventBus.floating_text_requested.emit(global_position + Vector2(0, -34), "+%d %s" % [reward_count, item.display_name], Color("#7ef5ff"), true)
		EventBus.toast_requested.emit("开采获得 %s ×%d（当前持有：%d）" % [item.display_name, reward_count, GameState.get_item_count(reward_item_id)])


func _spawn_shards(count: int) -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	for i in range(count):
		var sp := ColorRect.new()
		sp.size = Vector2(3, 3)
		sp.color = Color("#7ef5ff") if (i % 2 == 0) else Color("#d9ffff")
		sp.global_position = global_position + Vector2(randf_range(-6.0, 6.0), -16.0)
		parent_node.add_child(sp)
		var out := Vector2(randf_range(-24.0, 24.0), randf_range(-30.0, -8.0))
		var tw := sp.create_tween().set_parallel(true)
		tw.tween_property(sp, "position", sp.position + out, 0.38).set_ease(Tween.EASE_OUT)
		tw.tween_property(sp, "modulate:a", 0.0, 0.38)
		tw.chain().tween_callback(sp.queue_free)
