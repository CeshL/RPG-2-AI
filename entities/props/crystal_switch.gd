class_name CrystalSwitch
extends CombatActor
## 远程共鸣水晶机关：可被副手弓箭（或近战）击中激活，永久写入 GameState.world_flags 并触发局部信号降下机关桥

signal activated(switch_id: String)

@export var switch_id: String = "pine_valley_bridge"
@export var activation_message := "远处传来了机关木桥缓缓降下的轰鸣声！"

@onready var shadow: Sprite2D = $Shadow
@onready var pedestal_sprite: Sprite2D = $PedestalSprite
@onready var sprite: Sprite2D = $Sprite
@onready var hurtbox: Hurtbox = $Hurtbox

var is_activated: bool = false
var _pulse: float = 0.0
var _has_split_layers: bool = false


func _ready() -> void:
	faction = Faction.NEUTRAL
	max_hp = 9999.0
	super._ready()

	shadow.texture = PixelArtFactory.get_building_shadow_texture(24, 6)
	is_activated = GameState.has_flag("switch_" + switch_id)
	var ped_tex := PixelArtFactory.get_crystal_switch_pedestal_texture()
	var gem_tex := PixelArtFactory.get_crystal_switch_gem_texture(is_activated)
	_has_split_layers = ped_tex != null and gem_tex != null
	if _has_split_layers:
		pedestal_sprite.texture = ped_tex
		pedestal_sprite.visible = true
		sprite.texture = gem_tex
		sprite.position.y = -22.5
	else:
		pedestal_sprite.visible = false
		sprite.texture = PixelArtFactory.get_crystal_switch_texture(is_activated)
	hurtbox.set_actor(self)
	hurtbox.invincible = is_activated
	damaged.connect(_on_struck)


func _process(delta: float) -> void:
	_pulse += delta
	if _has_split_layers:
		# 石座钉地不动，仅上方菱形水晶在石槽上方 -1px..-4px 优雅悬空缓浮
		sprite.position.y = -22.5 + sin(_pulse * (3.4 if is_activated else 2.0)) * 1.5
	else:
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
	if _has_split_layers:
		var lit_gem := PixelArtFactory.get_crystal_switch_gem_texture(true)
		sprite.texture = lit_gem if lit_gem != null else PixelArtFactory.get_crystal_switch_texture(true)
	else:
		sprite.texture = PixelArtFactory.get_crystal_switch_texture(true)
	sprite.scale = Vector2(1.26, 0.8)
	var tw := create_tween()
	tw.tween_property(sprite, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

	EventBus.floating_text_requested.emit(global_position + Vector2(0, -40), "共鸣水晶激活!", Color("#7ef5ff"), true)
	if not activation_message.is_empty():
		EventBus.toast_requested.emit(activation_message)
	EventBus.camera_shake_requested.emit(3.6, 0.25, Vector2.DOWN)
	emit_signal("activated", switch_id)
