class_name AbyssalCrabBoss
extends CombatActor

enum BossState { DORMANT, CHASE, TELEGRAPH, ATTACK, RECOVERY, RETURN_HOME, DEAD }
enum Move { SLAM, VOLLEY, NOVA }

const BOSS_ID := "abyssal_crab"
const BOSS_TITLE := "深海守卫 · 幽蓝巨钳蟹"
const DEFEATED := "boss_abyssal_crab_defeated"

@onready var sprite: Sprite2D = $VisualPivot/Sprite
@onready var pivot: Node2D = $AttackPivot
@onready var slam: Hitbox = $AttackPivot/SlamHitbox
@onready var nova: Hitbox = $NovaHitbox
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var alert: Label = $VisualPivot/AlertLabel

var arena := Rect2(32, 32, 832, 288)
var boss_state := BossState.DORMANT
var _home: Vector2
var _player: Player
var _move_velocity := Vector2.ZERO
var _hurt_knockback_velocity := Vector2.ZERO
var _time := 0.0
var _windup := 0.0
var _aim := Vector2.DOWN
var _move := Move.SLAM
var _last_move := -1
var _same_move_streak := 0
var _is_enraged := false
var _pending_nova := false
var _flash := 0.0
var _anim := 0.0
var _bubbles: Array[CrabBubbleProjectile] = []


func _ready() -> void:
	motion_mode = MOTION_MODE_FLOATING
	faction = Faction.ENEMY
	max_hp = 460
	super._ready()
	_home = global_position
	_player = get_tree().get_first_node_in_group("player") as Player
	$Shadow.texture = PixelArtFactory.get_shadow_texture(72, 18)
	damaged.connect(_on_damaged)
	died.connect(_on_died)
	_visuals(0)


func _physics_process(delta: float) -> void:
	if GameState.is_input_locked():
		velocity = Vector2.ZERO
		slam.end_swing()
		nova.end_swing()
		return
	if is_dead or not is_instance_valid(_player):
		return
	var target := _player.global_position
	var diff := target - global_position
	var in_arena := arena.has_point(target) and not _player.is_dead
	_move_velocity = Vector2.ZERO
	_time -= delta
	if not in_arena and boss_state != BossState.DORMANT and boss_state != BossState.RETURN_HOME:
		_disengage()
	match boss_state:
		BossState.DORMANT:
			if in_arena:
				_engage()
		BossState.CHASE:
			if _pending_nova:
				_pending_nova = false
				_telegraph(Move.NOVA, diff)
			else:
				var attacking := _time <= 0 and _select_move(diff)
				if not attacking and diff.length() > 48:
					_move_velocity = diff.normalized() * (95 if _is_enraged else 68)
		BossState.TELEGRAPH:
			if _time <= 0:
				_strike()
		BossState.ATTACK:
			if _time <= 0:
				slam.end_swing()
				nova.end_swing()
				boss_state = BossState.RECOVERY
				_time = 0.72 if _move == Move.NOVA else (0.5 if _is_enraged else 0.62)
		BossState.RECOVERY:
			if _time <= 0:
				boss_state = BossState.CHASE
				_time = 0.26
		BossState.RETURN_HOME:
			if global_position.distance_to(_home) <= 4:
				current_hp = max_hp
				_is_enraged = false
				_pending_nova = false
				_last_move = -1
				_same_move_streak = 0
				hurtbox.invincible = false
				boss_state = BossState.DORMANT
			else:
				_move_velocity = global_position.direction_to(_home) * 132
	_hurt_knockback_velocity = _hurt_knockback_velocity.move_toward(Vector2.ZERO, 250 * delta)
	velocity = _move_velocity + _hurt_knockback_velocity
	move_and_slide()
	global_position = global_position.clamp(arena.position + Vector2(20, 24), arena.end - Vector2(20, 12))
	_visuals(delta)


func _engage() -> void:
	boss_state = BossState.CHASE
	_time = 0.55
	EventBus.boss_engaged.emit(BOSS_ID, BOSS_TITLE, current_hp, max_hp, _is_enraged)


func _disengage() -> void:
	boss_state = BossState.RETURN_HOME
	hurtbox.invincible = true
	slam.end_swing()
	nova.end_swing()
	for bubble in _bubbles:
		if is_instance_valid(bubble):
			bubble.burst()
	_bubbles.clear()
	EventBus.boss_bar_hidden.emit(BOSS_ID)


func _select_move(diff: Vector2) -> bool:
	var dist := diff.length()
	var weights := PackedFloat32Array([0, 1, 0])
	if dist < 44:
		weights = PackedFloat32Array([42, 8, 50])
	elif dist < 74:
		weights = PackedFloat32Array([58, 22, 20])
	elif dist < 90:
		weights = PackedFloat32Array([0, 70, 30])
	if _last_move >= 0:
		weights[_last_move] *= 0.45 if _same_move_streak == 1 else 0.0
	var total := weights[0] + weights[1] + weights[2]
	if total <= 0:
		return false # 远距连射两次后必须追近
	var roll := randf() * total
	for i in weights.size():
		roll -= weights[i]
		if roll < 0:
			_telegraph(i as Move, diff)
			return true
	return false


func _telegraph(move: Move, diff: Vector2) -> void:
	_same_move_streak = _same_move_streak + 1 if _last_move == move else 1
	_last_move = move
	_move = move
	_aim = diff.normalized() if not diff.is_zero_approx() else Vector2.DOWN
	pivot.rotation = _aim.angle()
	boss_state = BossState.TELEGRAPH
	_windup = [0.62, 0.54, 0.86][move]
	_time = _windup
	queue_redraw()


func _strike() -> void:
	boss_state = BossState.ATTACK
	_time = 0.16
	match _move:
		Move.SLAM:
			slam.begin_swing(DamageData.create(26, _aim, 185, true, 0.08, 4, faction, self))
			EventBus.camera_shake_requested.emit(3.5, 0.16, _aim)
		Move.VOLLEY:
			var width := 2 if _is_enraged else 1
			for i in range(-width, width + 1):
				_bubble(_aim.rotated(i * 0.245), 180)
		Move.NOVA:
			nova.begin_swing(DamageData.create(29, _aim, 225, true, 0.09, 5, faction, self))
			EventBus.camera_shake_requested.emit(4.0, 0.22, Vector2.ZERO)
			if _is_enraged:
				for i in 6:
					_bubble(Vector2.RIGHT.rotated(i * TAU / 6), 92)


func _bubble(direction: Vector2, speed: float) -> void:
	var bubble := CrabBubbleProjectile.new()
	get_parent().add_child(bubble)
	bubble.global_position = global_position + Vector2(0, -16) + direction * 22
	bubble.arena = arena
	bubble.launch(self, direction, speed)
	_bubbles.append(bubble)
	bubble.tree_exiting.connect(func() -> void: _bubbles.erase(bubble))


func apply_damage(damage: DamageData) -> bool:
	if is_dead or boss_state == BossState.RETURN_HOME or not is_instance_valid(_player):
		return false
	if not arena.has_point(_player.global_position):
		return false
	if boss_state == BossState.TELEGRAPH and _move == Move.NOVA:
		EventBus.floating_text_requested.emit(global_position + Vector2(0, -82), "铁壳减伤", Color("#92dcff"), false)
		# 范围伤害包可能被多个目标共用，减伤只作用于本体。
		damage = DamageData.create(damage.amount * 0.5, damage.knockback_dir, damage.knockback_force,
			damage.is_crit, damage.hitstop_duration, damage.shake_intensity, damage.source_faction, damage.attacker)
	return super.apply_damage(damage)


func _on_damaged(damage: DamageData) -> void:
	_flash = 0.11
	_hurt_knockback_velocity = damage.knockback_dir * damage.knockback_force * 0.14
	if boss_state == BossState.DORMANT:
		_engage()
	if not _is_enraged and current_hp > 0 and current_hp < max_hp * 0.5:
		_is_enraged = true
		_pending_nova = true
		EventBus.floating_text_requested.emit(global_position + Vector2(0, -90), "怒潮涌动！", Color("#ffa763"), true)
	EventBus.boss_hp_updated.emit(BOSS_ID, current_hp, max_hp, _is_enraged)
	EventBus.floating_text_requested.emit(global_position + Vector2(0, -62), str(roundi(damage.amount)), Color.WHITE, damage.is_crit)


func _on_died() -> void:
	_disengage()
	boss_state = BossState.DEAD
	EventBus.camera_shake_requested.emit(5, 0.28, Vector2.DOWN)
	if not GameState.has_flag(DEFEATED):
		GameState.set_flag(DEFEATED)
		var ring := GameState.get_item_data("abyssal_pearl_ring")
		GameState.add_item(ring)
		EventBus.item_showcase_opened.emit(ring, 1)
	else:
		EventBus.toast_requested.emit("深海试炼完成，海螺柱已恢复共鸣。")
	queue_free()


func _visuals(delta: float) -> void:
	_anim += delta
	_flash -= delta
	var pose := "walk" if not _move_velocity.is_zero_approx() else "idle"
	alert.visible = boss_state == BossState.TELEGRAPH
	if alert.visible:
		pose = "shell" if _move == Move.NOVA else "telegraph"
	elif boss_state == BossState.ATTACK:
		pose = "attack"
	sprite.texture = PixelArtFactory.get_crab_frame(pose, int(_anim * 7) % 4, true)
	sprite.modulate = Color(1.45, 0.7, 0.85) if _is_enraged else Color.WHITE
	if _flash > 0:
		sprite.modulate = Color(4, 4, 4)
	queue_redraw()


func _draw() -> void:
	if boss_state != BossState.TELEGRAPH and boss_state != BossState.ATTACK:
		return
	var center := pivot.position
	if _move == Move.VOLLEY:
		var width := 2 if _is_enraged else 1
		for i in range(-width, width + 1):
			draw_line(center, center + _aim.rotated(i * 0.245) * 130, Color("#ff917992"), 2)
		return
	var shape := $NovaHitbox/NovaShape as CollisionShape2D
	if _move == Move.SLAM:
		shape = $AttackPivot/SlamHitbox/SlamShape
	center = to_local(shape.global_position)
	var radius := (shape.shape as CircleShape2D).radius + 5
	if boss_state == BossState.TELEGRAPH:
		draw_circle(center, radius, Color("#ff455444"))
		draw_arc(center, radius, 0, TAU, 64, Color("#ff6860"), 2)
		draw_arc(center, radius * (1 - _time / _windup), 0, TAU, 64, Color("#ffcf95"), 2)
	else:
		draw_arc(center, radius * (1 - _time / 0.16), 0, TAU, 64, Color("#78ffff"), 6)
