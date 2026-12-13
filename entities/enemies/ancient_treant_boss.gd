class_name AncientTreantBoss
extends CombatActor
## 古林守卫 · 苍苔树精小 Boss（多招式霸体状态机 + 半血狂暴 + 顶部专属血条 + 方案 C 稀有首杀奖励）
## 严守 5 条物理铁律：MOTION_MODE_FLOATING、独立返巢态 RETURN_HOME、前摇首帧转好 SlamPivot、红圈宽于真判定箱、全招复用 Hitbox 支持极限闪避

signal boss_purified()

enum BossState {
	DORMANT,
	INTRO_ROAR,
	CHASE,
	TELEGRAPH_SLAM,
	ATTACK_SLAM,
	TELEGRAPH_ROOTS,
	TELEGRAPH_NOVA,
	ATTACK_NOVA,
	RECOVERY,
	RETURN_HOME,
	DEAD,
}

const BOSS_ID: String = "ancient_treant"
const BOSS_TITLE: String = "古林守卫 · 苍苔树精"
const AGGRO_RANGE: float = 146.0
const LEASH_RANGE: float = 235.0
const SLEEP_RANGE_SQ: float = 520.0 * 520.0
const SLAM_VISUAL_RADIUS: float = 39.5 # 实际 SlamShape 半径 34.0（宽 5.5px）
const NOVA_VISUAL_RADIUS: float = 67.5 # 实际 NovaShape 半径 62.0（宽 5.5px）

@export var is_trial_rematch: bool = false

@onready var shadow: Sprite2D = $Shadow
@onready var visual_pivot: Node2D = $VisualPivot
@onready var sprite: Sprite2D = $VisualPivot/Sprite
@onready var alert_label: Label = $VisualPivot/AlertLabel
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var slam_pivot: Node2D = $SlamPivot
@onready var slam_hitbox: Hitbox = $SlamPivot/SlamHitbox
@onready var nova_hitbox: Hitbox = $NovaHitbox

var boss_state: BossState = BossState.DORMANT
var _home_pos: Vector2 = Vector2.ZERO
var _state_timer: float = 0.0
var _telegraph_total: float = 0.62
var _attack_cooldown_timer: float = 0.45
var _attack_dir: Vector2 = Vector2.DOWN
var _is_enraged: bool = false
var _pending_enrage_nova: bool = false
var _last_move_id: String = ""
var _same_move_streak: int = 0
var _flash_timer: float = 0.0
var _squash_scale: Vector2 = Vector2.ONE
var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _knockback_vel: Vector2 = Vector2.ZERO
var _player_ref: Player = null
var _active_spikes: Array[TreantRootSpike] = []
var _pending_spike_spawns: Array[Dictionary] = []


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	faction = Faction.ENEMY
	max_hp = 380.0
	super._ready()

	_home_pos = global_position
	shadow.texture = PixelArtFactory.get_shadow_texture(56, 18)
	alert_label.visible = false
	hurtbox.set_actor(self)
	damaged.connect(_on_damaged)
	died.connect(_on_died)
	_refresh_sprite()


func _physics_process(delta: float) -> void:
	if boss_state == BossState.DEAD:
		return

	if GameState.is_input_locked():
		velocity = Vector2.ZERO
		slam_hitbox.end_swing()
		nova_hitbox.end_swing()
		return

	if _attack_cooldown_timer > 0.0:
		_attack_cooldown_timer = maxf(0.0, _attack_cooldown_timer - delta)
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
	if _knockback_vel.length_squared() > 1.0:
		_knockback_vel = _knockback_vel.move_toward(Vector2.ZERO, 680.0 * delta)
	else:
		_knockback_vel = Vector2.ZERO

	_tick_pending_spikes(delta)
	_find_player_if_needed()

	# 远距离休眠护栏：未接战且主角远离祭坛时直接零开销休眠
	if boss_state == BossState.DORMANT and _player_ref != null and is_instance_valid(_player_ref):
		if global_position.distance_squared_to(_player_ref.global_position) > SLEEP_RANGE_SQ:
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
	var player_alive: bool = _player_ref != null and is_instance_valid(_player_ref) and not _player_ref.is_dead
	var to_player := (_player_ref.global_position - global_position) if player_alive else Vector2.ZERO
	var dist_to_player: float = to_player.length() if player_alive else INF
	var home_dist: float = global_position.distance_to(_home_pos)

	match boss_state:
		BossState.DORMANT:
			velocity = Vector2.ZERO
			if player_alive and dist_to_player <= AGGRO_RANGE:
				_enter_intro_roar()

		BossState.INTRO_ROAR:
			velocity = Vector2.ZERO
			_state_timer -= delta
			if _state_timer <= 0.0:
				alert_label.visible = false
				boss_state = BossState.CHASE
				_attack_cooldown_timer = 0.35

		BossState.CHASE:
			if not player_alive or home_dist > LEASH_RANGE or dist_to_player > 290.0:
				_enter_return_home()
				return

			if _pending_enrage_nova:
				_pending_enrage_nova = false
				_start_nova_telegraph()
				return

			if _attack_cooldown_timer <= 0.0 and dist_to_player <= 195.0:
				_pick_and_start_move(to_player, dist_to_player)
				return

			var move_spd: float = 62.0 if _is_enraged else 46.0
			if dist_to_player > 42.0:
				var move_dir := to_player.normalized()
				velocity = move_dir * move_spd + _knockback_vel
				if absf(move_dir.x) > 0.08:
					sprite.flip_h = move_dir.x < 0.0
			else:
				velocity = _knockback_vel
			move_and_slide()

		BossState.TELEGRAPH_SLAM:
			velocity = _knockback_vel * 0.4
			move_and_slide()
			_state_timer -= delta
			queue_redraw()
			if _state_timer <= 0.0:
				alert_label.visible = false
				boss_state = BossState.ATTACK_SLAM
				_state_timer = 0.22
				slam_pivot.rotation = _attack_dir.angle()
				var dmg_val: float = 25.0 if _is_enraged else 22.0
				var dmg := DamageData.create(dmg_val, _attack_dir, 195.0, false, 0.06, 5.2, faction, self)
				slam_hitbox.begin_swing(dmg)
				velocity = _attack_dir * 55.0
				_squash_scale = Vector2(1.24, 0.78)
				EventBus.camera_shake_requested.emit(4.2, 0.18, _attack_dir)
				_spawn_ground_dust(global_position + _attack_dir * 26.0, 6)
				queue_redraw()

		BossState.ATTACK_SLAM:
			_state_timer -= delta
			velocity = velocity.move_toward(Vector2.ZERO, 420.0 * delta)
			move_and_slide()
			if _state_timer <= 0.08:
				slam_hitbox.end_swing()
			if _state_timer <= 0.0:
				slam_hitbox.end_swing()
				_enter_recovery(0.40 if _is_enraged else 0.52, 0.72 if _is_enraged else 0.98)

		BossState.TELEGRAPH_ROOTS:
			velocity = _knockback_vel * 0.3
			move_and_slide()
			_state_timer -= delta
			queue_redraw()
			if _state_timer <= 0.0:
				alert_label.visible = false
				var aim := to_player.normalized() if (player_alive and to_player.length_squared() > 1.0) else _attack_dir
				_enter_recovery(0.46 if _is_enraged else 0.58, 0.88 if _is_enraged else 1.15)
				_queue_root_spike_volley(aim)
				EventBus.camera_shake_requested.emit(3.0, 0.15, Vector2.DOWN)
				_squash_scale = Vector2(1.18, 0.84)
				queue_redraw()

		BossState.TELEGRAPH_NOVA:
			velocity = _knockback_vel * 0.25
			move_and_slide()
			_state_timer -= delta
			queue_redraw()
			if _state_timer <= 0.0:
				alert_label.visible = false
				boss_state = BossState.ATTACK_NOVA
				_state_timer = 0.24
				var nova_dmg_val: float = 28.0 if _is_enraged else 24.0
				var push_dir := to_player.normalized() if (player_alive and to_player.length_squared() > 1.0) else Vector2.DOWN
				var dmg := DamageData.create(nova_dmg_val, push_dir, 230.0, true, 0.075, 5.8, faction, self)
				nova_hitbox.begin_swing(dmg)
				_squash_scale = Vector2(1.28, 0.76)
				EventBus.camera_shake_requested.emit(5.8, 0.24, Vector2.ZERO)
				_spawn_ground_dust(global_position, 10)
				if _is_enraged:
					_queue_outer_ring_spikes()
				queue_redraw()

		BossState.ATTACK_NOVA:
			_state_timer -= delta
			velocity = Vector2.ZERO
			if _state_timer <= 0.09:
				nova_hitbox.end_swing()
			if _state_timer <= 0.0:
				nova_hitbox.end_swing()
				_enter_recovery(0.55 if _is_enraged else 0.68, 0.95 if _is_enraged else 1.25)

		BossState.RECOVERY:
			_state_timer -= delta
			velocity = _knockback_vel * 0.45
			move_and_slide()
			if _state_timer <= 0.0:
				boss_state = BossState.CHASE

		BossState.RETURN_HOME:
			alert_label.visible = false
			var to_home := _home_pos - global_position
			if to_home.length() <= 20.0:
				global_position = _home_pos
				velocity = Vector2.ZERO
				current_hp = max_hp
				_is_enraged = false
				_pending_enrage_nova = false
				_last_move_id = ""
				_same_move_streak = 0
				boss_state = BossState.DORMANT
				_refresh_sprite()
				return
			velocity = to_home.normalized() * 88.0
			if absf(velocity.x) > 4.0:
				sprite.flip_h = velocity.x < 0.0
			move_and_slide()


func _enter_intro_roar() -> void:
	boss_state = BossState.INTRO_ROAR
	_state_timer = 0.60
	alert_label.visible = true
	_squash_scale = Vector2(1.22, 0.82)
	EventBus.camera_shake_requested.emit(4.5, 0.26, Vector2.ZERO)
	EventBus.floating_text_requested.emit(global_position + Vector2(0, -78), "古林守卫苏醒!", Color("#ffe066"), true)
	EventBus.boss_engaged.emit(BOSS_ID, BOSS_TITLE, current_hp, max_hp, _is_enraged)


func _enter_return_home() -> void:
	slam_hitbox.end_swing()
	nova_hitbox.end_swing()
	_clear_all_hazards()
	boss_state = BossState.RETURN_HOME
	queue_redraw()
	EventBus.boss_bar_hidden.emit(BOSS_ID)


func _enter_recovery(rec_time: float, next_cd: float) -> void:
	boss_state = BossState.RECOVERY
	_state_timer = rec_time
	_attack_cooldown_timer = next_cd


func _pick_and_start_move(to_player: Vector2, dist: float) -> void:
	var aim := to_player.normalized() if to_player.length_squared() > 1.0 else Vector2.DOWN
	var weights := {"slam": 0.0, "roots": 0.0, "nova": 0.0}

	if dist <= 72.0:
		weights["slam"] = 55.0
		weights["nova"] = 35.0 if _is_enraged else 20.0
		weights["roots"] = 18.0
	else:
		weights["roots"] = 62.0
		weights["slam"] = 24.0 if dist <= 105.0 else 0.0
		weights["nova"] = 20.0 if (_is_enraged and dist <= 92.0) else 0.0

	# 防连续三次出同一招的权重衰减
	if _same_move_streak >= 2 and weights.has(_last_move_id):
		weights[_last_move_id] = 0.0
	elif _same_move_streak == 1 and weights.has(_last_move_id):
		weights[_last_move_id] *= 0.45

	var total_w: float = weights["slam"] + weights["roots"] + weights["nova"]
	var chosen := "roots"
	if total_w > 0.01:
		var roll := randf() * total_w
		if roll < weights["slam"]:
			chosen = "slam"
		elif roll < weights["slam"] + weights["roots"]:
			chosen = "roots"
		else:
			chosen = "nova"
	elif dist <= 72.0:
		chosen = "slam"

	if chosen == _last_move_id:
		_same_move_streak += 1
	else:
		_last_move_id = chosen
		_same_move_streak = 1

	match chosen:
		"slam":
			_start_slam_telegraph(aim)
		"nova":
			_start_nova_telegraph()
		_:
			_start_roots_telegraph(aim)


func _start_slam_telegraph(aim: Vector2) -> void:
	_attack_dir = aim
	sprite.flip_h = _attack_dir.x < 0.0
	# 铁律：进入 TELEGRAPH 第 1 帧提前转好 SlamPivot，让物理服务器同步重叠缓存
	slam_pivot.rotation = _attack_dir.angle()
	boss_state = BossState.TELEGRAPH_SLAM
	_telegraph_total = 0.48 if _is_enraged else 0.62
	_state_timer = _telegraph_total
	alert_label.visible = true
	_squash_scale = Vector2(0.88, 1.18)
	queue_redraw()


func _start_roots_telegraph(aim: Vector2) -> void:
	_attack_dir = aim
	sprite.flip_h = _attack_dir.x < 0.0
	boss_state = BossState.TELEGRAPH_ROOTS
	_telegraph_total = 0.34 if _is_enraged else 0.42
	_state_timer = _telegraph_total
	alert_label.visible = true
	_squash_scale = Vector2(1.15, 0.88)
	queue_redraw()


func _start_nova_telegraph() -> void:
	boss_state = BossState.TELEGRAPH_NOVA
	_telegraph_total = 0.68 if _is_enraged else 0.78
	_state_timer = _telegraph_total
	alert_label.visible = true
	_squash_scale = Vector2(0.86, 1.22)
	EventBus.floating_text_requested.emit(global_position + Vector2(0, -76), "古林震怒!", Color("#ff9248"), true)
	queue_redraw()


func _queue_root_spike_volley(aim: Vector2) -> void:
	var angles: Array[float] = []
	if _is_enraged:
		angles.append(-deg_to_rad(18.0))
		angles.append(0.0)
		angles.append(deg_to_rad(18.0))
	else:
		angles.append(0.0)
	var warn_t: float = 0.46 if _is_enraged else 0.54
	var dmg_val: float = 18.0 if _is_enraged else 15.0
	for ang in angles:
		var line_dir := aim.rotated(ang)
		for step in range(4):
			var spawn_pos := global_position + line_dir * (48.0 + float(step) * 34.0)
			_pending_spike_spawns.append({
				"delay": float(step) * 0.09,
				"pos": spawn_pos,
				"warn": warn_t,
				"dmg": dmg_val,
			})


func _queue_outer_ring_spikes() -> void:
	for i in range(6):
		var ang: float = (TAU / 6.0) * float(i) + 0.25
		var spawn_pos := global_position + Vector2.RIGHT.rotated(ang) * 90.0
		_pending_spike_spawns.append({
			"delay": 0.22,
			"pos": spawn_pos,
			"warn": 0.50,
			"dmg": 17.0,
		})


func _tick_pending_spikes(delta: float) -> void:
	for j in range(_active_spikes.size() - 1, -1, -1):
		if not is_instance_valid(_active_spikes[j]):
			_active_spikes.remove_at(j)
	if _pending_spike_spawns.is_empty():
		return
	var parent_node := get_parent()
	if parent_node == null:
		_pending_spike_spawns.clear()
		return
	for i in range(_pending_spike_spawns.size() - 1, -1, -1):
		var entry: Dictionary = _pending_spike_spawns[i]
		entry["delay"] = float(entry["delay"]) - delta
		if float(entry["delay"]) <= 0.0:
			var spike := TreantRootSpike.new()
			spike.setup(float(entry["dmg"]), float(entry["warn"]), _is_enraged, self)
			parent_node.add_child(spike)
			spike.global_position = entry["pos"] as Vector2
			_active_spikes.append(spike)
			_pending_spike_spawns.remove_at(i)


func _clear_all_hazards() -> void:
	_pending_spike_spawns.clear()
	for spike in _active_spikes:
		if is_instance_valid(spike):
			spike.cancel_hazard()
	_active_spikes.clear()


func _on_damaged(damage: DamageData) -> void:
	_flash_timer = 0.12
	_squash_scale = Vector2(1.10, 0.91)
	# Boss 拥有高霸体与 84% 击退抗性：受击不打断蓄力招式，保持回合制博弈张力
	_knockback_vel = damage.knockback_dir * (damage.knockback_force * 0.16)

	if boss_state == BossState.DORMANT:
		_enter_intro_roar()

	if not _is_enraged and current_hp > 0.0 and current_hp <= max_hp * 0.5:
		_is_enraged = true
		_pending_enrage_nova = true
		EventBus.camera_shake_requested.emit(4.8, 0.25, Vector2.ZERO)
		EventBus.floating_text_requested.emit(global_position + Vector2(0, -82), "古林震怒·狂暴!", Color("#ff884d"), true)

	EventBus.boss_hp_updated.emit(BOSS_ID, current_hp, max_hp, _is_enraged)

	var txt := "%d!" % int(round(damage.amount)) if damage.is_crit else "%d" % int(round(damage.amount))
	var col := Color("#ffd84d") if damage.is_crit else Color("#fff7e8")
	EventBus.floating_text_requested.emit(
		global_position + Vector2(randf_range(-10.0, 10.0), -64.0),
		txt,
		col,
		damage.is_crit
	)


func _on_died() -> void:
	boss_state = BossState.DEAD
	slam_hitbox.end_swing()
	nova_hitbox.end_swing()
	_clear_all_hazards()
	hurtbox.invincible = true
	alert_label.visible = false
	collision_layer = 0
	queue_redraw()

	GameFeel.trigger_hitstop(0.11)
	EventBus.camera_shake_requested.emit(6.0, 0.30, Vector2.ZERO)
	EventBus.boss_hp_updated.emit(BOSS_ID, 0.0, max_hp, _is_enraged)
	EventBus.floating_text_requested.emit(global_position + Vector2(0, -74), "古林守卫已净化!", Color("#8affc1"), true)
	_spawn_defeat_burst()

	var tw := create_tween().set_parallel(true)
	tw.tween_property(visual_pivot, "scale", Vector2(1.25, 0.25), 0.45)
	tw.tween_property(sprite, "modulate:a", 0.0, 0.45)
	tw.tween_property(shadow, "modulate:a", 0.0, 0.45)
	tw.chain().tween_callback(_finalize_defeat)


func _finalize_defeat() -> void:
	EventBus.boss_bar_hidden.emit(BOSS_ID)
	boss_purified.emit()

	if not is_trial_rematch and not GameState.has_flag("boss_ancient_treant_defeated"):
		GameState.set_flag("boss_ancient_treant_defeated", true)
		GameState.add_item_by_id("healing_potion", 2, false)
		var ring := GameState.get_item_data("treant_heart_ring")
		if ring != null:
			GameState.add_item(ring, 1, true)
			EventBus.item_showcase_opened.emit(ring, 1)
		EventBus.toast_requested.emit("净化苍苔树精！获赠【古树之心指环】与松露回春药剂 ×2")
	else:
		GameState.add_item_by_id("healing_potion", 1, false)
		GameState.add_item_by_id("blue_crystal_ore", 1, false)
		EventBus.toast_requested.emit("再次通过古林试炼！获得 松露回春药剂 ×1、松林蓝晶矿 ×1")

	queue_free()


func _update_visuals(delta: float) -> void:
	_squash_scale = _squash_scale.lerp(Vector2.ONE, clampf(delta * 10.0, 0.0, 1.0))
	visual_pivot.scale = _squash_scale

	if _flash_timer > 0.0:
		sprite.modulate = Color(2.4, 2.4, 2.4, 1.0)
	elif boss_state == BossState.TELEGRAPH_SLAM or boss_state == BossState.TELEGRAPH_NOVA or boss_state == BossState.TELEGRAPH_ROOTS:
		var pulse := 1.0 + sin(Time.get_ticks_msec() * 0.032) * 0.22
		sprite.modulate = Color(1.32 * pulse, 0.88, 0.82, 1.0)
	elif _is_enraged:
		sprite.modulate = Color(1.12, 0.94, 0.90, 1.0)
	else:
		sprite.modulate = Color.WHITE

	var fps: float = 6.5 if velocity.length() > 14.0 else 2.4
	_anim_timer += delta * fps
	if _anim_timer >= 1.0:
		_anim_timer = 0.0
		_anim_frame = (_anim_frame + 1) % 4
	_refresh_sprite()


func _refresh_sprite() -> void:
	var pose := "idle"
	match boss_state:
		BossState.DORMANT:
			pose = "dormant"
		BossState.TELEGRAPH_SLAM:
			pose = "telegraph_slam"
		BossState.ATTACK_SLAM:
			pose = "attack_slam"
		BossState.TELEGRAPH_ROOTS, BossState.TELEGRAPH_NOVA, BossState.ATTACK_NOVA, BossState.INTRO_ROAR:
			pose = "cast"
		_:
			if velocity.length() > 14.0:
				pose = "walk"
	sprite.texture = PixelArtBoss.get_treant_boss_frame(pose, _anim_frame, _is_enraged)


func _spawn_ground_dust(world_pos: Vector2, count: int) -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	for i in range(count):
		var puff := Sprite2D.new()
		puff.texture = PixelArtFactory.get_dust_puff()
		var ang: float = (TAU / float(maxi(1, count))) * float(i)
		puff.scale = Vector2(0.85, 0.85)
		parent_node.add_child(puff)
		puff.global_position = world_pos + Vector2.RIGHT.rotated(ang) * randf_range(8.0, 22.0)
		var tw := puff.create_tween().set_parallel(true)
		tw.tween_property(puff, "position", puff.position + Vector2.RIGHT.rotated(ang) * 18.0 + Vector2(0, -6.0), 0.32)
		tw.tween_property(puff, "modulate:a", 0.0, 0.32)
		tw.chain().tween_callback(puff.queue_free)


func _spawn_defeat_burst() -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var colors: Array[Color] = [Color("#8affc1"), Color("#ffe066"), Color("#72c462"), Color("#9ef7ff")]
	for i in range(14):
		var p := ColorRect.new()
		p.size = Vector2(4, 4)
		p.color = colors[i % colors.size()]
		parent_node.add_child(p)
		p.global_position = global_position + Vector2(randf_range(-18.0, 18.0), randf_range(-52.0, -10.0))
		var drift := Vector2(randf_range(-42.0, 42.0), randf_range(-48.0, 12.0))
		var tw := p.create_tween().set_parallel(true)
		tw.tween_property(p, "position", p.position + drift, 0.52).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "modulate:a", 0.0, 0.52)
		tw.chain().tween_callback(p.queue_free)


func _draw() -> void:
	if boss_state == BossState.TELEGRAPH_SLAM:
		var progress: float = clampf(1.0 - (_state_timer / maxf(0.1, _telegraph_total)), 0.0, 1.0)
		var strike_center: Vector2 = _attack_dir * 28.0 + Vector2(0.0, -10.0)
		draw_circle(strike_center, SLAM_VISUAL_RADIUS, Color(0.95, 0.22, 0.18, 0.18))
		draw_circle(strike_center, SLAM_VISUAL_RADIUS * progress, Color(1.0, 0.32, 0.22, 0.38))
		draw_arc(strike_center, SLAM_VISUAL_RADIUS, 0.0, TAU, 32, Color(1.0, 0.48, 0.32, 0.92), 1.8)
	elif boss_state == BossState.TELEGRAPH_NOVA:
		var progress: float = clampf(1.0 - (_state_timer / maxf(0.1, _telegraph_total)), 0.0, 1.0)
		var center := Vector2(0.0, -10.0)
		draw_circle(center, NOVA_VISUAL_RADIUS, Color(0.98, 0.22, 0.18, 0.16))
		draw_circle(center, NOVA_VISUAL_RADIUS * progress, Color(1.0, 0.34, 0.20, 0.36))
		draw_arc(center, NOVA_VISUAL_RADIUS, 0.0, TAU, 40, Color(1.0, 0.52, 0.28, 0.95), 2.0)
		draw_arc(center, NOVA_VISUAL_RADIUS * 0.55, 0.0, TAU, 28, Color(1.0, 0.80, 0.35, 0.65), 1.2)
	elif boss_state == BossState.TELEGRAPH_ROOTS:
		var progress: float = clampf(1.0 - (_state_timer / maxf(0.1, _telegraph_total)), 0.0, 1.0)
		var r: float = lerpf(16.0, 34.0, progress)
		draw_arc(Vector2(0.0, -4.0), r, 0.0, TAU, 24, Color(1.0, 0.62, 0.26, 0.85 * (1.0 - progress * 0.4)), 1.6)
