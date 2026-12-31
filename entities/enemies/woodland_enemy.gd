class_name WoodlandEnemy
extends CombatActor
## 通用林地敌怪控制器（.tres 数据驱动，支持苔藓史莱姆与林地哥布林两种生态与攻击节奏）
## 遵循 8 层物理规范：Body=Layer3, Hurtbox=Layer7, AttackHitbox=Layer6↔Layer5

enum AiState {
	PATROL,
	CHASE,
	RETURN_HOME,
	TELEGRAPH,
	ATTACK,
	HURT,
	DEAD,
}

@export var enemy_data: EnemyData

@onready var shadow: Sprite2D = $Shadow
@onready var visual_pivot: Node2D = $VisualPivot
@onready var sprite: Sprite2D = $VisualPivot/Sprite
@onready var alert_label: Label = $VisualPivot/AlertLabel
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var attack_hitbox: Hitbox = $AttackPivot/AttackHitbox
@onready var attack_pivot: Node2D = $AttackPivot
@onready var hp_bar_bg: ColorRect = $HpBarBg
@onready var hp_bar_fill: ColorRect = $HpBarBg/HpBarFill

var ai_state: AiState = AiState.PATROL
var _home_pos: Vector2 = Vector2.ZERO
var _patrol_target: Vector2 = Vector2.ZERO
var _patrol_wait: float = 0.8
var _state_timer: float = 0.0
var _telegraph_total: float = 0.56
var _attack_cooldown_timer: float = 0.0
var _attack_dir: Vector2 = Vector2.RIGHT
var _knockback_vel: Vector2 = Vector2.ZERO
var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _flash_timer: float = 0.0
var _squash_scale: Vector2 = Vector2.ONE
var _player_ref: Player = null


func _ready() -> void:
	# 2D 俯视角必须设为 FLOATING，彻底消除移动平台黏附与互相弹飞
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	faction = Faction.ENEMY
	if enemy_data != null:
		max_hp = enemy_data.max_hp
	super._ready()

	_home_pos = global_position
	_patrol_target = _home_pos
	shadow.texture = PixelArtFactory.get_shadow_texture(24, 8)
	alert_label.visible = false
	hurtbox.set_actor(self)
	damaged.connect(_on_damaged)
	died.connect(_on_died)
	_update_hp_bar()
	_refresh_sprite()


func _physics_process(delta: float) -> void:
	if ai_state == AiState.DEAD:
		return

	# 玩家看弹窗或切图期间暂停怪物进攻，防止读卡时被偷袭
	if GameState.is_input_locked():
		velocity = Vector2.ZERO
		attack_hitbox.end_swing()
		return

	if _attack_cooldown_timer > 0.0:
		_attack_cooldown_timer = maxf(0.0, _attack_cooldown_timer - delta)
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)

	_find_player_if_needed()
	# 整岛无缝大地图性能护栏：离主角超过 460px 时自动休眠，不浪费 CPU
	if _player_ref != null and is_instance_valid(_player_ref):
		if global_position.distance_squared_to(_player_ref.global_position) > 460.0 * 460.0:
			velocity = Vector2.ZERO
			attack_hitbox.end_swing()
			alert_label.visible = false
			return

	_update_ai(delta)
	_update_visuals(delta)


func _find_player_if_needed() -> void:
	if _player_ref != null and is_instance_valid(_player_ref):
		return
	var list := get_tree().get_nodes_in_group("player")
	if not list.is_empty() and list[0] is Player:
		_player_ref = list[0] as Player


func _update_ai(delta: float) -> void:
	var spd: float = enemy_data.move_speed if enemy_data != null else 56.0
	var chase_r: float = enemy_data.chase_range if enemy_data != null else 155.0
	var atk_r: float = enemy_data.attack_range if enemy_data != null else 36.0
	var windup: float = enemy_data.attack_windup if enemy_data != null else 0.45
	var atk_cd: float = enemy_data.attack_cooldown if enemy_data != null else 1.0
	var is_slime: bool = enemy_data == null or enemy_data.enemy_type == "slime"

	var dist_to_player: float = INF
	var to_player: Vector2 = Vector2.ZERO
	if _player_ref != null and is_instance_valid(_player_ref) and not _player_ref.is_dead:
		to_player = _player_ref.global_position - global_position
		dist_to_player = to_player.length()

	match ai_state:
		AiState.PATROL:
			alert_label.visible = false
			var home_dist_patrol: float = global_position.distance_to(_home_pos)
			if home_dist_patrol > 240.0:
				ai_state = AiState.RETURN_HOME
				return
			if dist_to_player <= chase_r:
				ai_state = AiState.CHASE
				return
			if _patrol_wait > 0.0:
				_patrol_wait -= delta
				velocity = velocity.move_toward(Vector2.ZERO, 300.0 * delta)
			else:
				var diff := _patrol_target - global_position
				if diff.length() < 8.0:
					_patrol_wait = randf_range(0.8, 1.8)
					_patrol_target = _home_pos + Vector2(randf_range(-44.0, 44.0), randf_range(-34.0, 34.0))
				else:
					velocity = diff.normalized() * (spd * 0.55)
					sprite.flip_h = velocity.x < 0.0
			move_and_slide()

		AiState.RETURN_HOME:
			# 独立脱战返巢状态：避免与 PATROL/CHASE 互相来回切换导致原地僵直死循环
			alert_label.visible = false
			var to_home := _home_pos - global_position
			var home_dist := to_home.length()
			if home_dist <= 28.0:
				ai_state = AiState.PATROL
				_patrol_wait = 0.6
				return
			if home_dist <= 130.0 and dist_to_player <= chase_r * 0.85:
				ai_state = AiState.CHASE
				return
			velocity = velocity.move_toward(to_home.normalized() * (spd * 1.15), 420.0 * delta)
			if absf(velocity.x) > 4.0:
				sprite.flip_h = velocity.x < 0.0
			move_and_slide()

		AiState.CHASE:
			alert_label.visible = false
			if global_position.distance_to(_home_pos) > 290.0:
				ai_state = AiState.RETURN_HOME
				return
			if dist_to_player > chase_r * 1.45:
				ai_state = AiState.PATROL
				_patrol_target = _home_pos
				return
			if dist_to_player <= atk_r and _attack_cooldown_timer <= 0.0:
				_attack_dir = to_player.normalized() if to_player.length_squared() > 0.01 else Vector2.RIGHT
				sprite.flip_h = _attack_dir.x < 0.0
				# 关键！进入前摇瞬间立刻旋转 AttackPivot，让物理服务器提前 30+ 帧同步新朝向，
				# 杜绝出招首帧 get_overlapping_areas() 读到旧朝向（默认朝右=+X）造成“背后幽灵挨打”！
				attack_pivot.rotation = _attack_dir.angle()
				ai_state = AiState.TELEGRAPH
				_telegraph_total = maxf(0.2, windup)
				_state_timer = _telegraph_total
				alert_label.visible = true
				_squash_scale = Vector2(1.25, 0.78)
				queue_redraw()
				return
			# 冷却中若贴得过近保持轻距不硬挤重叠
			if dist_to_player < 20.0:
				velocity = velocity.move_toward(Vector2.ZERO, 420.0 * delta)
			else:
				var move_dir := to_player.normalized() if to_player.length_squared() > 0.01 else Vector2.ZERO
				velocity = velocity.move_toward(move_dir * spd, 420.0 * delta)
				if absf(move_dir.x) > 0.08:
					sprite.flip_h = move_dir.x < 0.0
			move_and_slide()

		AiState.TELEGRAPH:
			# 明显受击前摇警告（地面红圈充能预警 + 闪红 + 叹号，进度满瞬间出招，方便玩家精准按 Shift 闪避）
			velocity = velocity.move_toward(Vector2.ZERO, 500.0 * delta)
			move_and_slide()
			_state_timer -= delta
			queue_redraw()
			if _state_timer <= 0.0:
				alert_label.visible = false
				ai_state = AiState.ATTACK
				_state_timer = 0.22 if is_slime else 0.19
				attack_pivot.rotation = _attack_dir.angle()
				var dmg_val: float = enemy_data.attack_damage if enemy_data != null else 10.0
				var dmg := DamageData.create(dmg_val, _attack_dir, 145.0, false, 0.045, 3.2, faction, self)
				attack_hitbox.begin_swing(dmg)
				# 适度前扑速度，确保实际打击区完全落在地面红圈预警范围内
				velocity = _attack_dir * (95.0 if is_slime else 65.0)
				_squash_scale = Vector2(0.84, 1.24) if is_slime else Vector2(1.18, 0.88)
				queue_redraw()

		AiState.ATTACK:
			_state_timer -= delta
			velocity = velocity.move_toward(Vector2.ZERO, 480.0 * delta)
			move_and_slide()
			if _state_timer <= 0.09:
				attack_hitbox.end_swing()
			if _state_timer <= 0.0:
				attack_hitbox.end_swing()
				_attack_cooldown_timer = atk_cd
				ai_state = AiState.CHASE

		AiState.HURT:
			_state_timer -= delta
			_knockback_vel = _knockback_vel.move_toward(Vector2.ZERO, 820.0 * delta)
			velocity = _knockback_vel
			move_and_slide()
			if _state_timer <= 0.0:
				_knockback_vel = Vector2.ZERO
				if global_position.distance_to(_home_pos) > 290.0:
					ai_state = AiState.RETURN_HOME
				else:
					ai_state = AiState.CHASE


func _update_visuals(delta: float) -> void:
	_squash_scale = _squash_scale.lerp(Vector2.ONE, clampf(delta * 12.0, 0.0, 1.0))
	visual_pivot.scale = _squash_scale

	if _flash_timer > 0.0:
		sprite.modulate = Color(2.5, 2.5, 2.5, 1.0)
	elif ai_state == AiState.TELEGRAPH:
		var pulse := 1.0 + sin(Time.get_ticks_msec() * 0.035) * 0.25
		sprite.modulate = Color(1.35 * pulse, 0.85, 0.85, 1.0)
	else:
		sprite.modulate = Color.WHITE

	var fps: float = 8.0 if velocity.length() > 14.0 else 3.0
	_anim_timer += delta * fps
	if _anim_timer >= 1.0:
		_anim_timer = 0.0
		_anim_frame = (_anim_frame + 1) % 4
	_refresh_sprite()


func _refresh_sprite() -> void:
	var is_slime: bool = enemy_data == null or enemy_data.enemy_type == "slime"
	var pose := "idle"
	if ai_state == AiState.TELEGRAPH:
		pose = "telegraph"
	elif ai_state == AiState.ATTACK:
		pose = "attack"
	elif velocity.length() > 12.0:
		pose = "walk"

	if is_slime:
		sprite.texture = PixelArtFactory.get_slime_frame(pose, _anim_frame)
	elif enemy_data.enemy_type == "crab":
		sprite.texture = PixelArtFactory.get_crab_frame(pose, _anim_frame)
	else:
		sprite.texture = PixelArtFactory.get_goblin_frame(pose, _anim_frame)


func _on_damaged(damage: DamageData) -> void:
	_update_hp_bar()
	_flash_timer = 0.14
	attack_hitbox.end_swing()
	alert_label.visible = false

	var kb_resist: float = enemy_data.knockback_resistance if enemy_data != null else 0.0
	_knockback_vel = damage.knockback_dir * (damage.knockback_force * (1.0 - kb_resist))
	_squash_scale = Vector2(1.22, 0.80)
	ai_state = AiState.HURT
	_state_timer = 0.19
	queue_redraw()

	var txt := "%d!" % int(round(damage.amount)) if damage.is_crit else "%d" % int(round(damage.amount))
	var col := Color("#ffd84d") if damage.is_crit else Color("#fff7e8")
	EventBus.floating_text_requested.emit(
		global_position + Vector2(randf_range(-6.0, 6.0), -34.0),
		txt,
		col,
		damage.is_crit
	)


func _on_died() -> void:
	ai_state = AiState.DEAD
	attack_hitbox.end_swing()
	hurtbox.invincible = true
	alert_label.visible = false
	queue_redraw()
	hp_bar_bg.visible = false
	collision_layer = 0

	# 掉落结算（走方案 C 普通素材秒捡入包）
	if enemy_data != null and enemy_data.drop_item != null and randf() <= enemy_data.drop_chance:
		var drop: ItemData = enemy_data.drop_item
		GameState.add_item(drop, 1)
		EventBus.floating_text_requested.emit(global_position + Vector2(0, -40), "+1 %s" % drop.display_name, Color("#a9f28d"), false)
		EventBus.toast_requested.emit("击败%s，获得 %s ×1" % [enemy_data.display_name, drop.display_name])

	_spawn_defeat_burst()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(visual_pivot, "scale", Vector2(1.3, 0.2), 0.24)
	tw.tween_property(sprite, "modulate:a", 0.0, 0.24)
	tw.tween_property(shadow, "modulate:a", 0.0, 0.24)
	tw.chain().tween_callback(queue_free)


func _spawn_defeat_burst() -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var col := Color("#7ce07a") if (enemy_data == null or enemy_data.enemy_type == "slime") else Color("#d9a46c")
	for i in range(7):
		var p := ColorRect.new()
		p.size = Vector2(3, 3)
		p.color = col
		parent_node.add_child(p)
		p.global_position = global_position + Vector2(0, -14)
		var drift := Vector2(randf_range(-24.0, 24.0), randf_range(-28.0, 6.0))
		var tw := p.create_tween().set_parallel(true)
		tw.tween_property(p, "position", p.position + drift, 0.34).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "modulate:a", 0.0, 0.34)
		tw.chain().tween_callback(p.queue_free)


func _draw() -> void:
	if ai_state != AiState.TELEGRAPH:
		return
	# 地面红圈充能攻击预警：与 AttackPivot(0,-10) + AtkShape(20,0,r=14) 严格对齐（视觉圈略宽于实际判定箱，绝不阴玩家）
	var progress: float = clampf(1.0 - (_state_timer / maxf(0.1, _telegraph_total)), 0.0, 1.0)
	var strike_center: Vector2 = _attack_dir * 22.0 + Vector2(0.0, -10.0)
	var max_r: float = 17.5
	draw_circle(strike_center, max_r, Color(0.95, 0.22, 0.20, 0.18))
	draw_circle(strike_center, max_r * progress, Color(1.0, 0.32, 0.24, 0.38))
	draw_arc(strike_center, max_r, 0.0, TAU, 24, Color(1.0, 0.45, 0.35, 0.88), 1.4)


func _update_hp_bar() -> void:
	var ratio: float = clampf(current_hp / maxf(1.0, max_hp), 0.0, 1.0)
	hp_bar_bg.visible = ratio < 0.999 and not is_dead
	hp_bar_fill.size.x = 24.0 * ratio
