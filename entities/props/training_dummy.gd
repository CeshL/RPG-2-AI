class_name TrainingDummy
extends CombatActor
## 可无限练习连招与蓄力重斩的木桩靶子（带受击闪白、摇摆弹回、血条与自动复位）

@onready var shadow: Sprite2D = $Shadow
@onready var visual_pivot: Node2D = $VisualPivot
@onready var sprite: Sprite2D = $VisualPivot/Sprite
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var hp_bar_bg: ColorRect = $HpBarBg
@onready var hp_bar_fill: ColorRect = $HpBarBg/HpBarFill

var _wobble_tween: Tween = null
var _flash_tween: Tween = null
var _combo_hits: int = 0
var _combo_reset_timer: float = 0.0


func _ready() -> void:
	faction = Faction.ENEMY
	max_hp = 120.0
	super._ready()

	shadow.texture = PixelArtFactory.get_shadow_texture(24, 8)
	sprite.texture = PixelArtFactory.get_training_dummy()
	hurtbox.set_actor(self)
	damaged.connect(_on_damaged)
	died.connect(_on_died)
	_update_hp_bar()


func _process(delta: float) -> void:
	if _combo_reset_timer > 0.0:
		_combo_reset_timer -= delta
		if _combo_reset_timer <= 0.0:
			_combo_hits = 0


func _on_damaged(damage: DamageData) -> void:
	_combo_hits += 1
	_combo_reset_timer = 1.6
	_update_hp_bar()

	# 飘字反馈
	var txt := "%d!" % int(round(damage.amount)) if damage.is_crit else "%d" % int(round(damage.amount))
	var col := Color("#ffd84d") if damage.is_crit else Color("#fff7e8")
	EventBus.floating_text_requested.emit(
		global_position + Vector2(randf_range(-6.0, 6.0), -44.0),
		txt,
		col,
		damage.is_crit
	)

	# 受击闪白
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	sprite.modulate = Color(2.6, 2.6, 2.6, 1.0)
	_flash_tween = create_tween()
	_flash_tween.tween_property(sprite, "modulate", Color.WHITE, 0.14)

	# 按击退方向大幅度受击摇晃并弹性回正
	if _wobble_tween != null and _wobble_tween.is_valid():
		_wobble_tween.kill()
	var dir_sign: float = 1.0 if damage.knockback_dir.x >= 0.0 else -1.0
	var tilt: float = dir_sign * (0.42 if damage.is_crit else 0.24)
	var nudge: Vector2 = damage.knockback_dir * (5.5 if damage.is_crit else 3.0)
	visual_pivot.rotation = tilt
	visual_pivot.position = nudge
	visual_pivot.scale = Vector2(1.16, 0.86)

	_wobble_tween = create_tween().set_parallel(true)
	_wobble_tween.tween_property(visual_pivot, "rotation", 0.0, 0.42).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_wobble_tween.tween_property(visual_pivot, "position", Vector2.ZERO, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_wobble_tween.tween_property(visual_pivot, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_died() -> void:
	EventBus.floating_text_requested.emit(global_position + Vector2(0, -56), "木桩击破! (%d连击)" % _combo_hits, Color("#7ef5b4"), true)
	hurtbox.invincible = true
	await get_tree().create_timer(1.1).timeout
	if not is_instance_valid(self):
		return
	is_dead = false
	current_hp = max_hp
	_combo_hits = 0
	hurtbox.invincible = false
	_update_hp_bar()
	visual_pivot.scale = Vector2(0.75, 1.25)
	var tw := create_tween()
	tw.tween_property(visual_pivot, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _update_hp_bar() -> void:
	var ratio: float = clampf(current_hp / maxf(1.0, max_hp), 0.0, 1.0)
	hp_bar_bg.visible = ratio < 0.999
	hp_bar_fill.size.x = 26.0 * ratio
