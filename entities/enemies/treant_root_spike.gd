class_name TreantRootSpike
extends Node2D
## 古林树精专属「地脉荆棘突刺」两段式陷阱：
## 1) 地面裂纹与充能预警环（visual_r = 18.5，比真判定箱宽 4px）
## 2) 破土弹出尖刺并开启标准 Hitbox（Layer 6 ↔ Layer 5，天然支持极限闪避子弹时间与去重防尾刀）

enum Phase {
	WARN,
	ERUPT,
	FADE,
}

const VISUAL_WARN_RADIUS: float = 18.5
const HITBOX_RADIUS: float = 14.5

var _phase: Phase = Phase.WARN
var _timer: float = 0.52
var _warn_total: float = 0.52
var _damage_amount: float = 16.0
var _enraged: bool = false
var _source_actor: CombatActor = null
var _sprite: Sprite2D = null
var _hitbox: Hitbox = null


func setup(damage_amount: float, warn_time: float, is_enraged: bool, source_actor: CombatActor) -> void:
	_damage_amount = damage_amount
	_warn_total = maxf(0.24, warn_time)
	_timer = _warn_total
	_enraged = is_enraged
	_source_actor = source_actor


func _ready() -> void:
	z_index = 0
	_sprite = Sprite2D.new()
	_sprite.texture = PixelArtBoss.get_root_spike_texture(false, _enraged)
	_sprite.position = Vector2(0, -16)
	add_child(_sprite)

	_hitbox = Hitbox.new()
	_hitbox.collision_layer = 32 # Layer 6 enemy_hitbox
	_hitbox.collision_mask = 16  # Layer 5 player_hurtbox
	var shape_node := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = HITBOX_RADIUS
	shape_node.shape = circle
	shape_node.position = Vector2(0, -6)
	_hitbox.add_child(shape_node)
	add_child(_hitbox)


func _physics_process(delta: float) -> void:
	if GameState.is_input_locked():
		return

	match _phase:
		Phase.WARN:
			_timer -= delta
			queue_redraw()
			if _timer <= 0.0:
				_enter_erupt()
		Phase.ERUPT:
			_timer -= delta
			if _timer <= 0.05:
				_hitbox.end_swing()
			if _timer <= 0.0:
				_hitbox.end_swing()
				_phase = Phase.FADE
				_timer = 0.22
		Phase.FADE:
			_timer -= delta
			var a: float = clampf(_timer / 0.22, 0.0, 1.0)
			if _sprite != null:
				_sprite.modulate.a = a
				_sprite.scale.y = lerpf(0.35, 1.0, a)
			if _timer <= 0.0:
				queue_free()


func _enter_erupt() -> void:
	_phase = Phase.ERUPT
	_timer = 0.20
	queue_redraw()

	if _sprite != null:
		_sprite.texture = PixelArtBoss.get_root_spike_texture(true, _enraged)
		_sprite.scale = Vector2(1.25, 0.45)
		var tw := create_tween()
		tw.tween_property(_sprite, "scale", Vector2(1.0, 1.05), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var kb_dir := Vector2.UP
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty() and players[0] is Node2D:
		var diff := (players[0] as Node2D).global_position - global_position
		if diff.length_squared() > 1.0:
			kb_dir = diff.normalized()

	var dmg := DamageData.create(_damage_amount, kb_dir, 135.0, false, 0.045, 3.2, CombatActor.Faction.ENEMY, _source_actor)
	_hitbox.begin_swing(dmg)


func cancel_hazard() -> void:
	if _hitbox != null:
		_hitbox.end_swing()
	_phase = Phase.FADE
	_timer = minf(_timer, 0.14)
	queue_redraw()


func _draw() -> void:
	if _phase != Phase.WARN:
		return
	var progress: float = clampf(1.0 - (_timer / maxf(0.1, _warn_total)), 0.0, 1.0)
	var center := Vector2(0.0, -6.0)
	var outer_col := Color(1.0, 0.38, 0.24, 0.90) if _enraged else Color(0.96, 0.56, 0.26, 0.88)
	var fill_col := Color(1.0, 0.26, 0.18, 0.40) if _enraged else Color(0.95, 0.36, 0.22, 0.36)
	draw_circle(center, VISUAL_WARN_RADIUS, Color(0.92, 0.24, 0.20, 0.16))
	draw_circle(center, VISUAL_WARN_RADIUS * progress, fill_col)
	draw_arc(center, VISUAL_WARN_RADIUS, 0.0, TAU, 24, outer_col, 1.4)
