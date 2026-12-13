class_name CrystalSwitch
extends CombatActor
## 远程共鸣水晶机关：可被副手弓箭（或近战）击中激活，永久写入 GameState.world_flags 并触发局部信号降下机关桥

signal activated(switch_id: String)

@export var switch_id: String = "pine_valley_bridge"

@onready var shadow: Sprite2D = $Shadow
@onready var sprite: Sprite2D = $Sprite
@onready var hurtbox: Hurtbox = $Hurtbox

var is_activated: bool = false
var _pulse: float = 0.0


func _ready() -> void:
	faction = Faction.NEUTRAL
	max_hp = 9999.0
	super._ready()

	shadow.texture = PixelArtFactory.get_shadow_texture(22, 8)
	is_activated = GameState.has_flag("switch_" + switch_id)
	sprite.texture = PixelArtFactory.get_crystal_switch_texture(is_activated)
	hurtbox.set_actor(self)
	hurtbox.invincible = is_activated
	damaged.connect(_on_struck)


func _process(delta: float) -> void:
	_pulse += delta
	sprite.position.y = -20.0 + sin(_pulse * (4.0 if is_activated else 2.2)) * 1.8
	if is_activated:
		var g := 1.05 + sin(_pulse * 5.0) * 0.1
		sprite.modulate = Color(g, g * 1.05, g * 1.12, 1.0)


func _on_struck(_damage: DamageData) -> void:
	if is_activated:
		return
	is_activated = true
	hurtbox.invincible = true
	GameState.set_flag("switch_" + switch_id, true)
	sprite.texture = PixelArtFactory.get_crystal_switch_texture(true)
	sprite.scale = Vector2(1.26, 0.8)
	var tw := create_tween()
	tw.tween_property(sprite, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

	EventBus.floating_text_requested.emit(global_position + Vector2(0, -40), "共鸣水晶激活!", Color("#7ef5ff"), true)
	EventBus.toast_requested.emit("远处传来了机关木桥缓缓降下的轰鸣声！")
	EventBus.camera_shake_requested.emit(3.6, 0.25, Vector2.DOWN)
	emit_signal("activated", switch_id)
