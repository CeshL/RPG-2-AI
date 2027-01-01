class_name Player
extends CombatActor
## 红斗篷旅人主角控制器（手操动作核心）
## 已打通：八向移动 / 2D 伪 Z 轴跳跃 / Left Shift 翻滚无缝衔接疾跑（专属疾跑姿态） / 鼠标侧键纯翻滚 /
## 鼠标左键三连击 + 长按蓄力重斩 / 鼠标右键拉弓蓄力射击 / 受击无敌帧与击退 / E 键通用交互

enum ActionState {
	LOCOMOTION,
	DODGE,
	CHARGING,
	ATTACK,
	AIMING_RANGED,
	DRINKING,
}

const ARROW_SCENE: PackedScene = preload("res://entities/projectiles/arrow_projectile.tscn")
const WIND_WAVE_SCENE: PackedScene = preload("res://entities/projectiles/wind_wave_projectile.tscn")
const DEFAULT_BOW_DATA: RangedWeaponData = preload("res://data/weapons/starter_shortbow.tres")

@export_group("移动与跳跃")
@export var move_speed: float = 112.0
@export var sprint_speed: float = 176.0
@export var acceleration: float = 950.0
@export var friction: float = 920.0
@export var jump_impulse: float = 195.0
@export var z_gravity: float = 640.0

@export_group("翻滚与耐力")
@export var dodge_speed: float = 258.0
@export var dodge_duration: float = 0.28
@export var dodge_invincible_duration: float = 0.26
@export var dodge_cooldown: float = 0.14
@export var max_stamina: float = 100.0
@export var dodge_stamina_cost: float = 15.0
@export var sprint_stamina_per_sec: float = 9.5
@export var stamina_regen_per_sec: float = 38.0
@export var stamina_regen_delay: float = 0.35

@export_group("极限闪避与反击")
@export var perfect_dodge_buff_duration: float = 1.8
@export var perfect_dodge_freeze_sec: float = 0.05
@export var perfect_dodge_slowmo_sec: float = 0.34
@export var perfect_dodge_slowmo_scale: float = 0.36
@export var perfect_dodge_stamina_refund: float = 16.0

@export_group("近战连招与蓄力")
@export var charge_enter_threshold: float = 0.16
@export var full_charge_duration: float = 0.55
@export var combo_reset_window: float = 0.52

@export_group("副手远程（.tres 数据驱动）")
@export var ranged_weapon: RangedWeaponData = DEFAULT_BOW_DATA

@export_group("快捷消耗品喝药")
@export var drink_duration: float = 0.55
@export var drink_move_speed_mult: float = 0.38

@onready var ground_shadow: Sprite2D = $GroundShadow
@onready var visual_pivot: Node2D = $VisualPivot
@onready var sprite: Sprite2D = $VisualPivot/Sprite
@onready var charge_ring: Sprite2D = $VisualPivot/ChargeRing
@onready var weapon_pivot: Node2D = $WeaponPivot
@onready var slash_sprite: Sprite2D = $WeaponPivot/SlashSprite
@onready var melee_hitbox: Hitbox = $WeaponPivot/MeleeHitbox
@onready var melee_hitbox_shape: CollisionShape2D = $WeaponPivot/MeleeHitbox/HitboxShape
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var interaction_detector: Area2D = $InteractionDetector

var state: ActionState = ActionState.LOCOMOTION
var facing_dir: Vector2 = Vector2.DOWN
var facing_cardinal: String = "down"
var facing_flip_h: bool = false

# 2D 伪 Z 轴跳跃状态
var z_height: float = 0.0
var z_velocity: float = 0.0
var _jump_buffer_timer: float = 0.0
var _squash_scale: Vector2 = Vector2.ONE

# 耐力与翻滚/疾跑衔接
var stamina: float = 100.0
var _stamina_regen_wait: float = 0.0
var _stamina_exhausted: bool = false
var _is_sprinting: bool = false
var _dodge_timer: float = 0.0
var _dodge_cooldown_timer: float = 0.0
var _dodge_dir: Vector2 = Vector2.DOWN
var _dodge_allow_sprint_chain: bool = false
var _dodge_buffer_timer: float = 0.0
var _dodge_buffer_sprint_chain: bool = false
var _perfect_dodge_flash_timer: float = 0.0
var _perfect_dodge_buff_timer: float = 0.0
var _perfect_dodge_cooldown: float = 0.0
var _dodge_sparkle_timer: float = 0.0
var _afterimage_timer: float = 0.0
var _sprint_dust_timer: float = 0.0
var _sprint_streak_timer: float = 0.0
var _is_dodge_invincible: bool = false

# 副手远程弓箭状态
var _ranged_hold_time: float = 0.0
var _ranged_full_flash_triggered: bool = false
var _ranged_cooldown_timer: float = 0.0
var _ranged_aim_dir: Vector2 = Vector2.DOWN

# 快捷喝药状态（方案 B：慢走举瓶，读条满帧才扣药，可随时翻滚打断）
var _drink_timer: float = 0.0

# 受击与击退状态
var _hurt_invuln_timer: float = 0.0
var _hurt_flash_timer: float = 0.0
var _hurt_knockback_velocity: Vector2 = Vector2.ZERO
var _move_velocity: Vector2 = Vector2.ZERO
var _charm_heal_accum: float = 0.0
var _combat_mods: Dictionary = {}

# 攻击与蓄力状态
var _attack_held: bool = false
var _attack_hold_time: float = 0.0
var _charge_flash_triggered: bool = false
var _combo_step: int = 0
var _combo_window_timer: float = 0.0
var _combo_buffered: bool = false
var _attack_timer: float = 0.0
var _attack_total_duration: float = 0.22
var _attack_active_start: float = 0.04
var _attack_active_end: float = 0.14
var _attack_hitbox_started: bool = false
var _attack_aim_dir: Vector2 = Vector2.DOWN
var _attack_lunge_velocity: Vector2 = Vector2.ZERO
var _pending_damage: DamageData = null
var _slash_tween: Tween = null

# 动画与交互
var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _walking := false
var _nearby_interactables: Array[Interactable] = []
var _active_interactable: Interactable = null
var _active_prompt_text: String = ""


func _ready() -> void:
	# 2D 俯视角必须设为 FLOATING，禁用横版移动平台黏附与弹射物理
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	# 优先于所有敌怪与敌方 Hitbox 执行物理帧，确保压哨按 Shift 翻滚永远优先于受击判定
	process_physics_priority = -10
	add_to_group("player")
	faction = Faction.PLAYER
	max_hp = 100.0
	super._ready()
	if GameState.player_hp_cache > 0.0:
		current_hp = clampf(GameState.player_hp_cache, 1.0, max_hp)
	stamina = max_stamina
	if ranged_weapon == null:
		ranged_weapon = DEFAULT_BOW_DATA

	ground_shadow.texture = PixelArtFactory.get_shadow_texture(26, 9)
	charge_ring.texture = PixelArtFactory.get_charge_ring()
	charge_ring.visible = false
	slash_sprite.visible = false

	hurtbox.set_actor(self)
	hurtbox.dodged.connect(_on_hurtbox_dodged)
	damaged.connect(_on_player_damaged)
	died.connect(_on_player_died)
	melee_hitbox.hit_landed.connect(_on_melee_hit_landed)
	interaction_detector.area_entered.connect(_on_interactable_entered)
	interaction_detector.area_exited.connect(_on_interactable_exited)
	EventBus.equipment_changed.connect(_on_equipment_changed)
	_combat_mods = GameState.get_combat_modifiers()

	_refresh_sprite_frame()
	_emit_hud_state()


func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_input_locked():
		return

	if event.is_action_pressed("interact"):
		if _active_interactable != null and is_instance_valid(_active_interactable):
			_active_interactable.trigger_interact(self)
			get_viewport().set_input_as_handled()
			return

	# 预埋键位提示（方便验证尚未开放的快捷键）
	if event.is_action_pressed("skill_1"):
		EventBus.toast_requested.emit("主动技能 1（Q）键位已就绪")
	elif event.is_action_pressed("skill_2"):
		EventBus.toast_requested.emit("主动技能 2（R）键位已就绪")
	elif event.is_action_pressed("toggle_map"):
		EventBus.toast_requested.emit("岛屿地图（M）键位已就绪")


func _physics_process(delta: float) -> void:
	if GameState.is_input_locked() or is_dead:
		_move_velocity = Vector2.ZERO
		_hurt_knockback_velocity = Vector2.ZERO
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
		move_and_slide()
		_reset_attack_hold_if_needed()
		_cancel_ranged_aim_if_needed()
		_cancel_drinking_if_needed(false)
		hurtbox.is_dodge_evading = false
		hurtbox.invincible = true
		return

	# 极限闪避慢动作期间主角保持更高敏捷度（怪慢动作、你灵巧如风）
	var actor_dt: float = clampf(delta * (1.75 if GameFeel.is_slowmo_active() else 1.0), 0.0, 0.035)
	_update_timers(actor_dt)
	_handle_inputs(actor_dt)
	_update_state_machine(actor_dt)
	_update_pseudo_z_jump(actor_dt)
	_update_stamina(actor_dt)
	_update_equipment_passives(actor_dt)
	hurtbox.is_dodge_evading = _is_dodge_invincible
	hurtbox.invincible = _is_dodge_invincible or (_hurt_invuln_timer > 0.0)
	_update_interactables()
	_update_visuals(actor_dt)
	_emit_hud_state()


func _update_timers(delta: float) -> void:
	if _dodge_cooldown_timer > 0.0:
		_dodge_cooldown_timer = maxf(0.0, _dodge_cooldown_timer - delta)
	if _dodge_buffer_timer > 0.0:
		_dodge_buffer_timer = maxf(0.0, _dodge_buffer_timer - delta)
	if _perfect_dodge_flash_timer > 0.0:
		_perfect_dodge_flash_timer = maxf(0.0, _perfect_dodge_flash_timer - delta)
	if _perfect_dodge_buff_timer > 0.0:
		_perfect_dodge_buff_timer = maxf(0.0, _perfect_dodge_buff_timer - delta)
	if _perfect_dodge_cooldown > 0.0:
		_perfect_dodge_cooldown = maxf(0.0, _perfect_dodge_cooldown - delta)
	if _jump_buffer_timer > 0.0:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)
	if _ranged_cooldown_timer > 0.0:
		_ranged_cooldown_timer = maxf(0.0, _ranged_cooldown_timer - delta)
	if _hurt_invuln_timer > 0.0:
		_hurt_invuln_timer = maxf(0.0, _hurt_invuln_timer - delta)
	if _hurt_flash_timer > 0.0:
		_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	if _hurt_knockback_velocity.length_squared() > 1.0:
		_hurt_knockback_velocity = _hurt_knockback_velocity.move_toward(Vector2.ZERO, 920.0 * delta)
	else:
		_hurt_knockback_velocity = Vector2.ZERO
	if _combo_window_timer > 0.0:
		_combo_window_timer = maxf(0.0, _combo_window_timer - delta)
		if _combo_window_timer <= 0.0 and state != ActionState.ATTACK:
			_combo_step = 0


func _handle_inputs(delta: float) -> void:
	var move_input := Input.get_vector("move_left", "move_right", "move_up", "move_down")

	# 跳跃输入缓冲
	if Input.is_action_just_pressed("jump"):
		_jump_buffer_timer = 0.12

	# 翻滚触发（带 0.12s 输入缓冲，可瞬间取消攻击后摇、蓄力与拉弓）
	if Input.is_action_just_pressed("dodge_sprint"):
		_dodge_buffer_timer = 0.12
		_dodge_buffer_sprint_chain = true
	elif Input.is_action_just_pressed("dodge_only"):
		_dodge_buffer_timer = 0.12
		_dodge_buffer_sprint_chain = false

	if _dodge_buffer_timer > 0.0:
		if _try_start_dodge(move_input, _dodge_buffer_sprint_chain):
			_dodge_buffer_timer = 0.0
			return

	# 极限闪避触发的「瞬发满蓄反击」（2.8 秒内点左键直接劈出必暴击重斩，点右键直接秒射满弓贯穿箭；滚到一半也可随时出手！）
	if _perfect_dodge_buff_timer > 0.0:
		var can_counter: bool = (
			state == ActionState.LOCOMOTION
			or (state == ActionState.DODGE and (_get_effective_dodge_duration() - _dodge_timer) >= 0.08)
		)
		if can_counter:
			if Input.is_action_just_pressed("attack_melee"):
				_perfect_dodge_buff_timer = 0.0
				_exit_dodge_cleanly()
				_attack_held = false
				_attack_hold_time = 0.0
				_start_charged_heavy_attack(true)
				return
			elif Input.is_action_just_pressed("attack_ranged"):
				_perfect_dodge_buff_timer = 0.0
				_exit_dodge_cleanly()
				_fire_ranged_arrow(true)
				return

	# 快捷喝药（F 键：方案 B 慢走举瓶，满血/空药不进硬直，读条满帧才扣药，全程允许翻滚打断）
	if Input.is_action_just_pressed("use_potion"):
		if _try_start_drink_potion():
			return

	if state == ActionState.DRINKING:
		return

	# 副手远程弓箭：按住右键拉弓瞄准，松手发射（允许翻滚随时打断）
	if state == ActionState.LOCOMOTION and not _attack_held and _ranged_cooldown_timer <= 0.0:
		if Input.is_action_pressed("attack_ranged"):
			_enter_ranged_aim_state()
			return

	if state == ActionState.AIMING_RANGED:
		if Input.is_action_pressed("attack_ranged"):
			_ranged_hold_time += delta
			if not _ranged_full_flash_triggered and _get_ranged_charge_ratio() >= 1.0:
				_ranged_full_flash_triggered = true
				EventBus.floating_text_requested.emit(global_position + Vector2(0, -44), "满弓!", Color("#7ef5ff"), false)
				_squash_scale = Vector2(1.12, 0.9)
		else:
			_fire_ranged_arrow()
		return

	# 近战攻击：轻点三连击 / 长按蓄力重斩
	if Input.is_action_just_pressed("attack_melee"):
		if state == ActionState.ATTACK:
			_combo_buffered = true
			_attack_held = true
			_attack_hold_time = 0.0
		elif state == ActionState.LOCOMOTION:
			_attack_held = true
			_attack_hold_time = 0.0
			_charge_flash_triggered = false

	if _attack_held:
		if Input.is_action_pressed("attack_melee"):
			if state == ActionState.LOCOMOTION:
				_attack_hold_time += delta
				if _attack_hold_time >= charge_enter_threshold:
					_enter_charging_state()
			elif state == ActionState.CHARGING:
				_attack_hold_time += delta
				if not _charge_flash_triggered and _get_charge_ratio() >= 1.0:
					_charge_flash_triggered = true
					_spawn_charge_ready_flash()
		else:
			# 松开鼠标左键
			var was_charging: bool = state == ActionState.CHARGING
			var charge_ratio: float = _get_charge_ratio()
			_attack_held = false
			if was_charging:
				if charge_ratio >= 1.0:
					_start_charged_heavy_attack()
				else:
					_start_next_combo_attack()
			elif state == ActionState.LOCOMOTION:
				_start_next_combo_attack()


func _update_state_machine(delta: float) -> void:
	var move_input := Input.get_vector("move_left", "move_right", "move_up", "move_down")

	match state:
		ActionState.LOCOMOTION:
			var wants_sprint: bool = (
				_is_sprinting
				and Input.is_action_pressed("dodge_sprint")
				and move_input.length_squared() > 0.01
				and not _stamina_exhausted
			)
			# 若处于按住 Shift 移动状态且之前是从翻滚衔接或按住继续跑，保持疾跑
			if wants_sprint:
				var sprint_cost: float = sprint_stamina_per_sec * _get_stamina_cost_mult()
				stamina = maxf(0.0, stamina - sprint_cost * delta)
				_stamina_regen_wait = stamina_regen_delay
				if stamina <= 0.1:
					_stamina_exhausted = true
					_is_sprinting = false
					wants_sprint = false
			else:
				_is_sprinting = false

			var target_speed: float = sprint_speed if wants_sprint else move_speed
			if move_input.length_squared() > 0.01:
				_move_velocity = _move_velocity.move_toward(move_input.normalized() * target_speed, acceleration * delta)
				_update_facing(move_input)
				if wants_sprint and z_height <= 0.5:
					_sprint_dust_timer -= delta
					if _sprint_dust_timer <= 0.0:
						_sprint_dust_timer = 0.09
						_spawn_dust_puff(global_position - move_input.normalized() * 6.0 + Vector2(0, 2), 0.78)
					_sprint_streak_timer -= delta
					if _sprint_streak_timer <= 0.0:
						_sprint_streak_timer = 0.08
						_spawn_sprint_streak(move_input.normalized())
			else:
				_move_velocity = _move_velocity.move_toward(Vector2.ZERO, friction * delta)
			# 独立叠加移动速度与击退速度（绝不 += 进持久化 velocity 导致指数弹飞）
			velocity = _move_velocity + _hurt_knockback_velocity
			move_and_slide()

		ActionState.DODGE:
			_dodge_timer -= delta
			var eff_dodge_speed: float = dodge_speed + float(_combat_mods.get("dodge_speed_bonus", 0.0))
			var eff_dodge_dur: float = _get_effective_dodge_duration()
			var eff_inv_dur: float = dodge_invincible_duration + float(_combat_mods.get("dodge_duration_bonus", 0.0))
			velocity = _dodge_dir * eff_dodge_speed
			move_and_slide()

			# 无敌帧窗口
			var elapsed: float = eff_dodge_dur - _dodge_timer
			_is_dodge_invincible = elapsed <= eff_inv_dur

			# 青蓝色残影
			_afterimage_timer -= delta
			if _afterimage_timer <= 0.0:
				_afterimage_timer = 0.045
				_spawn_afterimage()

			if _dodge_timer <= 0.0:
				_is_dodge_invincible = false
				hurtbox.is_dodge_evading = false
				set_collision_mask_value(3, true) # 翻滚结束恢复与敌怪实体阻挡
				state = ActionState.LOCOMOTION
				# 核心体验：Left Shift 翻滚结束若仍按住，无缝衔接疾跑；鼠标侧键纯翻滚永不衔接疾跑
				if _dodge_allow_sprint_chain and Input.is_action_pressed("dodge_sprint") and not _stamina_exhausted:
					_is_sprinting = true
				else:
					_is_sprinting = false
				_dodge_allow_sprint_chain = false

		ActionState.CHARGING:
			_is_sprinting = false
			var aim_dir := _get_aim_direction()
			_update_facing(aim_dir)
			# 蓄力时允许缓慢垫步微调走位
			if move_input.length_squared() > 0.01:
				_move_velocity = _move_velocity.move_toward(move_input.normalized() * (move_speed * 0.34), acceleration * 0.6 * delta)
			else:
				_move_velocity = _move_velocity.move_toward(Vector2.ZERO, friction * delta)
			velocity = _move_velocity + _hurt_knockback_velocity
			move_and_slide()

		ActionState.AIMING_RANGED:
			_is_sprinting = false
			_ranged_aim_dir = _get_aim_direction()
			_update_facing(_ranged_aim_dir)
			var mult: float = ranged_weapon.move_speed_multiplier if ranged_weapon != null else 0.48
			if move_input.length_squared() > 0.01:
				_move_velocity = _move_velocity.move_toward(move_input.normalized() * (move_speed * mult), acceleration * 0.75 * delta)
			else:
				_move_velocity = _move_velocity.move_toward(Vector2.ZERO, friction * delta)
			velocity = _move_velocity + _hurt_knockback_velocity
			move_and_slide()
			queue_redraw()

		ActionState.DRINKING:
			_is_sprinting = false
			if move_input.length_squared() > 0.01:
				_move_velocity = _move_velocity.move_toward(move_input.normalized() * (move_speed * drink_move_speed_mult), acceleration * 0.7 * delta)
				_update_facing(move_input)
			else:
				_move_velocity = _move_velocity.move_toward(Vector2.ZERO, friction * delta)
			velocity = _move_velocity + _hurt_knockback_velocity
			move_and_slide()

			_drink_timer += delta
			if _drink_timer >= drink_duration:
				_finish_drink_potion()

		ActionState.ATTACK:
			_is_sprinting = false
			_attack_timer += delta
			_attack_lunge_velocity = _attack_lunge_velocity.move_toward(Vector2.ZERO, 900.0 * delta)
			velocity = _attack_lunge_velocity
			move_and_slide()

			if not _attack_hitbox_started and _attack_timer >= _attack_active_start:
				_attack_hitbox_started = true
				if _pending_damage != null:
					melee_hitbox.begin_swing(_pending_damage)

			if _attack_hitbox_started and _attack_timer >= _attack_active_end:
				melee_hitbox.end_swing()

			if _attack_timer >= _attack_total_duration:
				melee_hitbox.end_swing()
				state = ActionState.LOCOMOTION
				if _combo_buffered:
					_combo_buffered = false
					if Input.is_action_pressed("attack_melee"):
						_attack_held = true
						_attack_hold_time = 0.0
						_start_next_combo_attack()
					else:
						_attack_held = false
						_start_next_combo_attack()


func _update_pseudo_z_jump(delta: float) -> void:
	# 允许在站立/移动/疾跑时起跳（落地瞬间也吃输入缓冲）
	if _jump_buffer_timer > 0.0 and z_height <= 0.01 and state == ActionState.LOCOMOTION:
		_jump_buffer_timer = 0.0
		z_velocity = jump_impulse
		_squash_scale = Vector2(0.84, 1.20)
		_spawn_dust_puff(global_position + Vector2(0, 2), 1.0)

	if z_height > 0.0 or z_velocity > 0.0:
		var was_airborne: bool = z_height > 0.0
		z_height += z_velocity * delta
		z_velocity -= z_gravity * delta
		if z_height <= 0.0:
			z_height = 0.0
			z_velocity = 0.0
			if was_airborne:
				_squash_scale = Vector2(1.20, 0.82)
				_spawn_dust_puff(global_position + Vector2(0, 2), 0.9)


func _update_stamina(delta: float) -> void:
	if _stamina_regen_wait > 0.0:
		_stamina_regen_wait = maxf(0.0, _stamina_regen_wait - delta)
		return
	if state != ActionState.DODGE and not _is_sprinting:
		stamina = minf(max_stamina, stamina + stamina_regen_per_sec * delta)
		if _stamina_exhausted and stamina >= 15.0:
			_stamina_exhausted = false


func _update_equipment_passives(delta: float) -> void:
	# 纯数据驱动装备被动：任何带 hp_regen_per_sec 词条的装备自动生效
	var hp_regen: float = float(_combat_mods.get("hp_regen_per_sec", 0.0))
	if hp_regen > 0.0 and current_hp < max_hp and not is_dead:
		_charm_heal_accum += delta
		if _charm_heal_accum >= 1.0:
			_charm_heal_accum = 0.0
			heal(hp_regen)


func _on_equipment_changed(_slots: Dictionary) -> void:
	_combat_mods = GameState.get_combat_modifiers()
	queue_redraw()


func _get_stamina_cost_mult() -> float:
	return clampf(float(_combat_mods.get("stamina_cost_multiplier", 1.0)), 0.25, 2.0)


func _get_effective_dodge_duration() -> float:
	return dodge_duration + float(_combat_mods.get("dodge_duration_bonus", 0.0))


func _get_effective_perfect_dodge_window() -> float:
	return perfect_dodge_buff_duration + float(_combat_mods.get("perfect_dodge_window_bonus", 0.0))


func _try_start_dodge(move_input: Vector2, allow_sprint_chain: bool) -> bool:
	if state == ActionState.DODGE:
		return false
	if z_height > 2.0:
		return false
	var eff_cost: float = dodge_stamina_cost * _get_stamina_cost_mult()
	if _dodge_cooldown_timer > 0.0 or stamina < eff_cost or _stamina_exhausted:
		return false

	# 翻滚可以瞬间取消攻击/蓄力/拉弓/喝药后摇（喝药中途翻滚绝不白扣药）
	melee_hitbox.end_swing()
	_reset_attack_hold_if_needed()
	_cancel_ranged_aim_if_needed()
	_cancel_drinking_if_needed(true)
	_combo_buffered = false

	stamina = maxf(0.0, stamina - eff_cost)
	_stamina_regen_wait = stamina_regen_delay
	if stamina <= 0.1:
		_stamina_exhausted = true

	var eff_dur: float = _get_effective_dodge_duration()
	_dodge_dir = move_input.normalized() if move_input.length_squared() > 0.01 else facing_dir
	_update_facing(_dodge_dir)
	_move_velocity = Vector2.ZERO
	_hurt_knockback_velocity = Vector2.ZERO
	_dodge_timer = eff_dur
	_dodge_cooldown_timer = eff_dur + dodge_cooldown
	_dodge_allow_sprint_chain = allow_sprint_chain
	_afterimage_timer = 0.0
	_is_dodge_invincible = true
	# 首帧立刻生效无敌并暂时关闭对 Layer 3 敌怪的身体碰撞，允许丝滑穿怪闪避不被卡住
	hurtbox.is_dodge_evading = true
	hurtbox.invincible = true
	set_collision_mask_value(3, false)
	state = ActionState.DODGE
	# 同一物理帧内状态机会先生成残影，再走常规视觉更新。
	_refresh_sprite_frame()
	_squash_scale = Vector2(1.18, 0.86)
	_spawn_dust_puff(global_position + Vector2(0, 2), 1.0)
	if float(_combat_mods.get("dodge_speed_bonus", 0.0)) > 1.0:
		_spawn_wind_sparkle()
		_spawn_wind_sparkle()
	return true


func _exit_dodge_cleanly() -> void:
	if state == ActionState.DODGE:
		_is_dodge_invincible = false
		hurtbox.is_dodge_evading = false
		set_collision_mask_value(3, true)
		state = ActionState.LOCOMOTION


func _enter_ranged_aim_state() -> void:
	state = ActionState.AIMING_RANGED
	_is_sprinting = false
	_ranged_hold_time = 0.0
	_ranged_full_flash_triggered = false
	_ranged_aim_dir = _get_aim_direction()
	_update_facing(_ranged_aim_dir)
	queue_redraw()


func _cancel_ranged_aim_if_needed() -> void:
	if state == ActionState.AIMING_RANGED:
		state = ActionState.LOCOMOTION
		_ranged_hold_time = 0.0
		_ranged_full_flash_triggered = false
		queue_redraw()


func _try_start_drink_potion() -> bool:
	if state != ActionState.LOCOMOTION or _attack_held or z_height > 1.0:
		return false
	# 护栏 1：满血防误触，绝不进入慢走硬直也不扣药
	if current_hp >= max_hp - 0.05:
		EventBus.toast_requested.emit("生命已满，无需饮用药剂")
		return false
	# 护栏 2：空药提示，不进硬直
	if GameState.get_item_count("healing_potion") <= 0:
		EventBus.toast_requested.emit("松露回春药剂已耗尽！（可在港镇玛尔塔杂货摊调配补给）")
		return false
	state = ActionState.DRINKING
	_is_sprinting = false
	_drink_timer = 0.0
	_squash_scale = Vector2(0.92, 1.08)
	return true


func _cancel_drinking_if_needed(by_dodge: bool = false) -> void:
	if state == ActionState.DRINKING:
		state = ActionState.LOCOMOTION
		_drink_timer = 0.0
		if by_dodge:
			EventBus.floating_text_requested.emit(global_position + Vector2(0, -44), "翻滚打断!", Color("#9ef7ff"), false)


func _finish_drink_potion() -> void:
	_drink_timer = 0.0
	state = ActionState.LOCOMOTION
	var p_item := GameState.get_item_data("healing_potion")
	var heal_amt: float = p_item.heal_amount if (p_item != null and p_item.heal_amount > 0.0) else 45.0
	# 读条满帧喝进肚子才扣药并回血
	if GameState.consume_item("healing_potion", 1):
		var before_hp: float = current_hp
		heal(heal_amt)
		GameState.player_hp_cache = current_hp
		var gained: int = maxi(1, int(round(current_hp - before_hp)))
		_squash_scale = Vector2(0.90, 1.16)
		EventBus.floating_text_requested.emit(global_position + Vector2(0, -46), "+%d HP" % gained, Color("#7dff9b"), true)
		_spawn_heal_sparkles()


func _spawn_heal_sparkles() -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	for i in range(6):
		var sp := ColorRect.new()
		sp.size = Vector2(3, 3) if (i % 2 == 0) else Vector2(2, 2)
		sp.color = Color("#7dff9b") if (i % 2 == 0) else Color("#ffe98a")
		parent_node.add_child(sp)
		sp.global_position = global_position + Vector2(randf_range(-12.0, 12.0), randf_range(-26.0, -4.0))
		var tw := sp.create_tween().set_parallel(true)
		tw.tween_property(sp, "position", sp.position + Vector2(randf_range(-6.0, 6.0), -20.0), 0.36)
		tw.tween_property(sp, "modulate:a", 0.0, 0.36)
		tw.chain().tween_callback(sp.queue_free)


func _get_ranged_charge_ratio() -> float:
	if state != ActionState.AIMING_RANGED:
		return 0.0
	var dur: float = ranged_weapon.charge_time if ranged_weapon != null else 0.45
	return clampf(_ranged_hold_time / maxf(0.1, dur), 0.0, 1.0)


func _fire_ranged_arrow(force_full_charge: bool = false) -> void:
	var bow := ranged_weapon if ranged_weapon != null else DEFAULT_BOW_DATA
	var ratio := 1.0 if force_full_charge else _get_ranged_charge_ratio()
	var is_full := force_full_charge or ratio >= 1.0
	var aim := _get_aim_direction()
	_update_facing(aim)

	state = ActionState.LOCOMOTION
	_ranged_hold_time = 0.0
	_ranged_full_flash_triggered = false
	_ranged_cooldown_timer = 0.22
	queue_redraw()

	if not force_full_charge and stamina >= bow.stamina_cost:
		stamina = maxf(0.0, stamina - bow.stamina_cost * _get_stamina_cost_mult())
		_stamina_regen_wait = stamina_regen_delay

	var ranged_bonus: float = float(_combat_mods.get("ranged_damage_bonus", 0.0))
	var dmg_val: float = (bow.charged_damage if is_full else bow.quick_damage) + ranged_bonus
	var spd: float = bow.charged_arrow_speed if is_full else bow.arrow_speed
	var kb: float = bow.charged_knockback_force if is_full else bow.knockback_force
	var hitstop: float = 0.065 if force_full_charge else (0.055 if is_full else 0.025)
	var shake: float = 3.8 if force_full_charge else (3.2 if is_full else 1.4)
	var pierce: int = 2 if force_full_charge else (1 if (is_full and bow.pierce_on_charge) else 0)

	# 词条 ②「扇形三连矢」：满弓射击或极限反击瞬发箭时，自动按纯数据字段齐射多支扇形箭！
	var shot_count: int = maxi(1, int(_combat_mods.get("ranged_multishot_count", 1))) if is_full else 1
	var spread_rad: float = deg_to_rad(float(_combat_mods.get("ranged_spread_degrees", 12.0)))
	var parent_node := get_parent()
	if parent_node != null:
		for i in range(shot_count):
			var offset_idx: float = float(i) - float(shot_count - 1) * 0.5
			var shot_dir: Vector2 = aim.rotated(offset_idx * spread_rad)
			var shot_dmg_val: float = dmg_val if (shot_count == 1 or absf(offset_idx) < 0.01) else (dmg_val * 0.82)
			var dmg_data := DamageData.create(shot_dmg_val, shot_dir, kb, is_full, hitstop, shake, faction, self)
			var arrow := ARROW_SCENE.instantiate() as ArrowProjectile
			arrow.global_position = global_position + Vector2(0, -16 - z_height) + shot_dir * 12.0
			arrow.setup(shot_dir, spd, dmg_data, bow.max_lifetime, is_full, pierce)
			parent_node.add_child(arrow)

	if force_full_charge:
		var counter_label := "瞬发三连贯风箭!" if shot_count >= 3 else "瞬发贯风箭!"
		EventBus.floating_text_requested.emit(global_position + Vector2(0, -48), counter_label, Color("#7ef5ff"), true)
	elif shot_count >= 3:
		EventBus.floating_text_requested.emit(global_position + Vector2(0, -44), "三连齐射!", Color("#7ef5ff"), false)

	_squash_scale = Vector2(0.88, 1.12)
	_spawn_dust_puff(global_position + Vector2(0, -14) + aim * 10.0, 0.55)


func _draw() -> void:
	if state != ActionState.AIMING_RANGED:
		return
	var origin := Vector2(0, -16 - z_height)
	var ratio := _get_ranged_charge_ratio()
	var is_full := ratio >= 1.0
	var line_len: float = lerpf(42.0, 96.0, ratio)
	var col := Color(0.55, 0.96, 1.0, 0.92) if is_full else Color(1.0, 0.96, 0.80, 0.62)

	# 像素点状引导准星线
	for i in range(1, 7):
		var t: float = float(i) / 6.0
		var pt := origin + _ranged_aim_dir * (14.0 + line_len * t)
		var r: float = 2.0 if (i == 6 and is_full) else 1.2
		draw_circle(pt, r, col)

	# 佩戴扇形三连矢词条且蓄力过半时，显示两侧淡青扇形预览虚线
	var multi_cnt: int = maxi(1, int(_combat_mods.get("ranged_multishot_count", 1)))
	if multi_cnt >= 3 and ratio >= 0.45:
		var spread_rad: float = deg_to_rad(float(_combat_mods.get("ranged_spread_degrees", 12.0)))
		var side_col := Color(0.55, 0.96, 1.0, 0.72 if is_full else 0.32)
		for side in [-1.0, 1.0]:
			var s_dir := _ranged_aim_dir.rotated(side * spread_rad)
			for j in range(1, 5):
				var st: float = float(j) / 4.0
				var spt := origin + s_dir * (14.0 + line_len * 0.78 * st)
				draw_circle(spt, 1.3 if is_full else 1.0, side_col)

	# 末端准星环
	var tip := origin + _ranged_aim_dir * (14.0 + line_len)
	var ring_r: float = lerpf(7.5, 4.0, ratio)
	draw_arc(tip, ring_r, 0.0, TAU, 16, col, 1.3)


func _enter_charging_state() -> void:
	state = ActionState.CHARGING
	_is_sprinting = false
	_charge_flash_triggered = false


func _get_charge_ratio() -> float:
	if state != ActionState.CHARGING:
		return 0.0
	var charge_elapsed: float = maxf(0.0, _attack_hold_time - charge_enter_threshold)
	return clampf(charge_elapsed / maxf(0.05, full_charge_duration - charge_enter_threshold), 0.0, 1.0)


func _start_next_combo_attack() -> void:
	_combo_step = (_combo_step % 3) + 1
	_combo_window_timer = combo_reset_window
	var aim := _get_aim_direction()
	_update_facing(aim)

	var bonus: float = float(_combat_mods.get("melee_damage_bonus", 0.0))
	match _combo_step:
		1:
			_begin_melee_swing(aim, 10.0 + bonus, 88.0, false, 0.035, 1.8, 0.21, 0.03, 0.13, 125.0, "light", false, Vector2(36, 30))
		2:
			_begin_melee_swing(aim, 12.0 + bonus, 95.0, false, 0.04, 2.1, 0.21, 0.03, 0.13, 138.0, "light", true, Vector2(38, 32))
		_:
			_begin_melee_swing(aim, 18.0 + bonus, 155.0, false, 0.06, 3.4, 0.29, 0.04, 0.17, 175.0, "heavy", false, Vector2(46, 42))


func _start_charged_heavy_attack(is_dodge_counter: bool = false) -> void:
	_combo_step = 0
	_combo_window_timer = 0.0
	var aim := _get_aim_direction()
	_update_facing(aim)
	var bonus: float = float(_combat_mods.get("charged_damage_bonus", 0.0))
	var total_dmg: float = (36.0 if is_dodge_counter else 32.0) + bonus
	var lunge: float = 265.0 if is_dodge_counter else 225.0
	var dur: float = 0.28 if is_dodge_counter else 0.34
	_begin_melee_swing(aim, total_dmg, 245.0, true, 0.09, 5.6, dur, 0.02, 0.19, lunge, "charged", false, Vector2(62, 58))

	# 词条 ①「蓄力风刃剑气」：满蓄重斩与极限闪避反击斩自动向前射出穿透青白风刃波！
	if bool(_combat_mods.get("charged_wind_wave", false)):
		_spawn_charged_wind_wave(aim, 24.0 + bonus * 0.6)

	if is_dodge_counter:
		slash_sprite.modulate = Color(0.65, 0.98, 1.0, 1.0)
		_spawn_afterimage()
		EventBus.floating_text_requested.emit(global_position + Vector2(0, -48), "疾风反击斩!", Color("#7ef5ff"), true)


func _spawn_charged_wind_wave(aim: Vector2, wave_dmg: float) -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var wave := WIND_WAVE_SCENE.instantiate() as WindWaveProjectile
	wave.global_position = global_position + Vector2(0, -16 - z_height) + aim * 20.0
	var dmg_data := DamageData.create(wave_dmg, aim, 165.0, true, 0.045, 2.6, faction, self)
	wave.setup(aim, dmg_data, 275.0, 0.62, 4)
	parent_node.add_child(wave)
	EventBus.floating_text_requested.emit(global_position + Vector2(0, -42), "风刃波!", Color("#9ef7ff"), false)


func _begin_melee_swing(
	aim: Vector2,
	dmg_amount: float,
	kb_force: float,
	is_crit: bool,
	hitstop: float,
	shake: float,
	total_dur: float,
	active_start: float,
	active_end: float,
	lunge_speed: float,
	slash_style: String,
	flip_arc: bool,
	box_size: Vector2
) -> void:
	state = ActionState.ATTACK
	_move_velocity = Vector2.ZERO
	_attack_aim_dir = aim
	_attack_timer = 0.0
	_attack_total_duration = total_dur
	_attack_active_start = active_start
	_attack_active_end = active_end
	_attack_hitbox_started = false
	_attack_lunge_velocity = aim * lunge_speed
	_squash_scale = Vector2(1.16, 0.88)

	_pending_damage = DamageData.create(
		dmg_amount,
		aim,
		kb_force,
		is_crit,
		hitstop,
		shake,
		faction,
		self
	)

	weapon_pivot.position = Vector2(0, -14 - z_height)
	weapon_pivot.rotation = aim.angle()

	if melee_hitbox_shape.shape is RectangleShape2D:
		var rect_shape := melee_hitbox_shape.shape as RectangleShape2D
		rect_shape.size = box_size
	melee_hitbox_shape.position = Vector2(box_size.x * 0.45 + 6.0, 0.0)

	_play_slash_vfx(slash_style, flip_arc, active_end - active_start + 0.05)


func _play_slash_vfx(style: String, flip_v: bool, duration: float) -> void:
	if _slash_tween != null and _slash_tween.is_valid():
		_slash_tween.kill()

	slash_sprite.texture = PixelArtFactory.get_slash_arc(style)
	slash_sprite.flip_v = flip_v
	slash_sprite.visible = true
	slash_sprite.position = Vector2(24.0 if style == "charged" else 18.0, 0.0)
	slash_sprite.modulate = Color(1, 1, 1, 1)
	slash_sprite.scale = Vector2(0.72, 0.72)

	var sweep_start: float = -0.35 if not flip_v else 0.35
	var sweep_end: float = 0.25 if not flip_v else -0.25
	slash_sprite.rotation = sweep_start

	_slash_tween = create_tween().set_parallel(true)
	_slash_tween.tween_property(slash_sprite, "scale", Vector2(1.12, 1.12), duration * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_slash_tween.tween_property(slash_sprite, "rotation", sweep_end, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slash_tween.tween_property(slash_sprite, "modulate:a", 0.0, duration).set_delay(duration * 0.35)
	_slash_tween.chain().tween_callback(func() -> void: slash_sprite.visible = false)


func _on_melee_hit_landed(_hurtbox: Area2D, damage: DamageData) -> void:
	GameFeel.trigger_hitstop(damage.hitstop_duration)
	EventBus.camera_shake_requested.emit(damage.shake_intensity, 0.14, damage.knockback_dir)


func _get_aim_direction() -> Vector2:
	var mouse_world := get_global_mouse_position()
	var diff := mouse_world - (global_position + Vector2(0, -14))
	if diff.length_squared() < 4.0:
		return facing_dir
	return diff.normalized()


func _update_facing(dir: Vector2) -> void:
	if dir.length_squared() < 0.001:
		return
	facing_dir = dir.normalized()
	if absf(facing_dir.x) > absf(facing_dir.y) * 0.9:
		facing_cardinal = "side"
		facing_flip_h = facing_dir.x < 0.0
	elif facing_dir.y < 0.0:
		facing_cardinal = "up"
		facing_flip_h = false
	else:
		facing_cardinal = "down"
		facing_flip_h = false


func _update_visuals(delta: float) -> void:
	# 伪 Z 轴抬升与落地弹性恢复
	_squash_scale = _squash_scale.lerp(Vector2.ONE, clampf(delta * 14.0, 0.0, 1.0))
	var jitter := Vector2.ZERO
	if state == ActionState.CHARGING:
		var ratio := _get_charge_ratio()
		var amp: float = 0.6 + ratio * 1.1
		jitter = Vector2(randf_range(-amp, amp), randf_range(-amp, amp))
		charge_ring.visible = true
		charge_ring.position = Vector2(0, -16)
		charge_ring.rotation += delta * (3.0 + ratio * 5.0)
		var ring_scale := lerpf(1.25, 0.72, ratio)
		charge_ring.scale = Vector2(ring_scale, ring_scale)
		charge_ring.modulate = Color(1.0, 0.96, 0.72, 0.95) if ratio >= 1.0 else Color(1.0, 0.85, 0.55, 0.45 + ratio * 0.4)
		sprite.modulate = Color(1.0 + ratio * 0.45, 1.0 + ratio * 0.3, 1.0 - ratio * 0.1, 1.0)
	elif state == ActionState.DRINKING:
		var drink_ratio: float = clampf(_drink_timer / maxf(0.1, drink_duration), 0.0, 1.0)
		charge_ring.visible = true
		charge_ring.position = Vector2(0, -16)
		charge_ring.rotation += delta * 4.2
		var drink_ring_s := lerpf(1.22, 0.72, drink_ratio)
		charge_ring.scale = Vector2(drink_ring_s, drink_ring_s)
		charge_ring.modulate = Color(0.45, 0.98, 0.66, 0.55 + drink_ratio * 0.38)
		sprite.modulate = Color(0.95, 1.08 + drink_ratio * 0.14, 0.96, 1.0)
	else:
		if _perfect_dodge_buff_timer > 0.0:
			charge_ring.visible = true
			charge_ring.position = Vector2(0, -16)
			charge_ring.rotation -= delta * 6.5
			var pulse_s := 0.96 + sin(Time.get_ticks_msec() * 0.018) * 0.10
			charge_ring.scale = Vector2(pulse_s, pulse_s)
			charge_ring.modulate = Color(0.55, 0.96, 1.0, 0.85)
			_dodge_sparkle_timer -= delta
			if _dodge_sparkle_timer <= 0.0:
				_dodge_sparkle_timer = 0.11
				_spawn_wind_sparkle()
		else:
			charge_ring.visible = false

		if _hurt_flash_timer > 0.0:
			sprite.modulate = Color(2.4, 1.2, 1.2, 1.0)
		elif _perfect_dodge_flash_timer > 0.0:
			sprite.modulate = Color(0.75, 1.75, 2.0, 1.0)
		elif _hurt_invuln_timer > 0.0:
			var blink := 0.45 if (int(Time.get_ticks_msec() / 70) % 2 == 0) else 1.0
			sprite.modulate = Color(1.0, 0.92, 0.92, blink)
		elif state == ActionState.DODGE:
			sprite.modulate = Color(0.82, 0.96, 1.0, 0.9)
		elif _perfect_dodge_buff_timer > 0.0:
			sprite.modulate = Color(0.95, 1.12, 1.18, 1.0)
		else:
			sprite.modulate = Color.WHITE

	# 疾跑动态微前倾角（左右跑向顺着跑向压低前倾，极具速度感）
	var target_tilt: float = 0.0
	if state == ActionState.LOCOMOTION and _is_sprinting and velocity.length() > 16.0:
		target_tilt = clampf(velocity.x / maxf(1.0, sprint_speed), -1.0, 1.0) * 0.12
	visual_pivot.rotation = lerpf(visual_pivot.rotation, target_tilt, clampf(delta * 14.0, 0.0, 1.0))

	visual_pivot.position = Vector2(0.0, -z_height) + jitter
	visual_pivot.scale = _squash_scale

	# 地面阴影随跳跃高度缩小淡化
	var h_factor: float = clampf(z_height / 42.0, 0.0, 1.0)
	ground_shadow.scale = Vector2.ONE * lerpf(1.0, 0.58, h_factor)
	ground_shadow.modulate.a = lerpf(1.0, 0.45, h_factor)

	# 按碰撞后的实际速度走拍。起停清相位，连续换帧保留余量。
	var speed := get_real_velocity().length()
	var walking := state == ActionState.LOCOMOTION and speed > 8.0
	var gait_changed := walking != _walking
	if gait_changed:
		_walking = walking
		_anim_timer = 0.0
		_anim_frame = 0
	if walking and z_height <= 1.0:
		var walk_ratio := clampf(speed / maxf(1.0, move_speed), 0.55, 1.0)
		var fps := 13.5 if _is_sprinting else 7.6 * walk_ratio
		_anim_timer += delta * fps
		if _anim_timer >= 1.0:
			_anim_timer -= 1.0
			_anim_frame = (_anim_frame + 1) % 4
	elif state == ActionState.LOCOMOTION and not walking and not gait_changed:
		_anim_timer += delta * 2.2
		if _anim_timer >= 1.0:
			_anim_timer -= 1.0
			_anim_frame = (_anim_frame + 1) % 2
	elif state == ActionState.DRINKING:
		_anim_timer += delta * (5.5 if speed > 6.0 else 3.0)
		if _anim_timer >= 1.0:
			_anim_timer = 0.0
			_anim_frame = (_anim_frame + 1) % 2

	_refresh_sprite_frame()


func _refresh_sprite_frame() -> void:
	var pose := "idle"
	if state == ActionState.DODGE:
		pose = "roll"
	elif state == ActionState.ATTACK:
		pose = "attack"
	elif state == ActionState.AIMING_RANGED:
		pose = "aim"
	elif state == ActionState.DRINKING:
		pose = "drink"
	elif _walking and _is_sprinting:
		pose = "sprint"
	elif _walking:
		pose = "walk"

	sprite.texture = PixelArtFactory.get_player_frame(facing_cardinal, pose, _anim_frame)
	sprite.flip_h = facing_flip_h
	# 垂直步行（down/up）跨步帧（walk_0 / walk_2）整数下沉 1px，与水平侧走（49/50/49/50）保持一致的上下起伏感
	var walk_bob_y: float = 0.0
	if pose == "walk" and z_height <= 1.0 and facing_cardinal != "side" and (_anim_frame == 0 or _anim_frame == 2):
		walk_bob_y = 1.0
	sprite.offset = Vector2(0.0, walk_bob_y)


func _spawn_sprint_streak(move_dir: Vector2) -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var streak := Sprite2D.new()
	streak.texture = PixelArtFactory.get_speed_streak()
	streak.global_position = global_position - move_dir * 10.0 + Vector2(randf_range(-5.0, 5.0), randf_range(-24.0, -8.0))
	streak.rotation = move_dir.angle()
	streak.modulate = Color(0.92, 0.98, 1.0, 0.58)
	parent_node.add_child(streak)
	var tw := streak.create_tween().set_parallel(true)
	tw.tween_property(streak, "position", streak.position - move_dir * 14.0, 0.16)
	tw.tween_property(streak, "modulate:a", 0.0, 0.16)
	tw.chain().tween_callback(streak.queue_free)


func _on_hurtbox_dodged(_damage: DamageData) -> void:
	if _perfect_dodge_cooldown > 0.0:
		return
	# 极限闪避爽感全套：快门定格 + 慢动作子弹时间 + 脚下扩散冲击环 + 镜头推拉 + 瞬发满蓄反击充能（受疾风滑步斗篷延长！）
	_perfect_dodge_cooldown = 0.25
	_perfect_dodge_buff_timer = _get_effective_perfect_dodge_window()
	_perfect_dodge_flash_timer = 0.26
	stamina = minf(max_stamina, stamina + perfect_dodge_stamina_refund)
	_stamina_exhausted = false
	_squash_scale = Vector2(1.24, 0.82)
	_spawn_afterimage()
	_spawn_dodge_shockwave()
	GameFeel.trigger_perfect_dodge_slowmo(perfect_dodge_freeze_sec, perfect_dodge_slowmo_sec, perfect_dodge_slowmo_scale)
	EventBus.perfect_dodge_triggered.emit(global_position)
	EventBus.floating_text_requested.emit(global_position + Vector2(0, -48), "极限闪避!", Color("#7ef5ff"), true)


func _spawn_dodge_shockwave() -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var ring := Sprite2D.new()
	ring.texture = PixelArtFactory.get_charge_ring()
	ring.global_position = global_position + Vector2(0, -14)
	ring.scale = Vector2(0.45, 0.45)
	ring.modulate = Color(0.62, 0.98, 1.0, 0.95)
	ring.z_index = 6
	parent_node.add_child(ring)

	var tw := ring.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector2(2.35, 2.35), 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "modulate:a", 0.0, 0.26)
	tw.chain().tween_callback(ring.queue_free)


func _spawn_wind_sparkle() -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var sp := ColorRect.new()
	sp.size = Vector2(2, 2)
	sp.color = Color(0.62, 0.98, 1.0, 0.85)
	sp.global_position = global_position + Vector2(randf_range(-12.0, 12.0), randf_range(-28.0, -6.0))
	parent_node.add_child(sp)
	var tw := sp.create_tween().set_parallel(true)
	tw.tween_property(sp, "position", sp.position + Vector2(randf_range(-8.0, 8.0), -14.0), 0.28)
	tw.tween_property(sp, "modulate:a", 0.0, 0.28)
	tw.chain().tween_callback(sp.queue_free)


func _on_player_damaged(damage: DamageData) -> void:
	_hurt_invuln_timer = 0.65
	_hurt_flash_timer = 0.14
	_move_velocity = Vector2.ZERO
	_hurt_knockback_velocity = damage.knockback_dir * clampf(damage.knockback_force * 0.85, 65.0, 125.0)
	_squash_scale = Vector2(1.18, 0.84)
	_cancel_ranged_aim_if_needed()
	_reset_attack_hold_if_needed()
	_cancel_drinking_if_needed(false)
	GameFeel.trigger_hitstop(maxf(0.04, damage.hitstop_duration))
	EventBus.camera_shake_requested.emit(maxf(3.0, damage.shake_intensity), 0.16, damage.knockback_dir)
	EventBus.floating_text_requested.emit(
		global_position + Vector2(0, -44),
		"-%d" % int(round(damage.amount)),
		Color("#ff6b6b"),
		true
	)


func _on_player_died() -> void:
	melee_hitbox.end_swing()
	_cancel_ranged_aim_if_needed()
	_reset_attack_hold_if_needed()
	_cancel_drinking_if_needed(false)
	EventBus.toast_requested.emit("生命耗尽，暖风将你送回了悬崖营地…")
	await get_tree().create_timer(0.85).timeout
	if not is_instance_valid(self):
		return
	GameState.player_hp_cache = max_hp
	SceneTransition.change_scene("res://world/island_overworld.tscn", "default", max_hp)


func _spawn_afterimage() -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = sprite.texture
	ghost.flip_h = sprite.flip_h
	ghost.offset = sprite.offset
	ghost.modulate = Color(0.45, 0.88, 1.0, 0.55)
	ghost.z_index = z_index - 1
	parent_node.add_child(ghost)
	ghost.global_position = sprite.global_position

	var tw := ghost.create_tween()
	tw.tween_property(ghost, "modulate:a", 0.0, 0.22)
	tw.tween_callback(ghost.queue_free)


func _spawn_dust_puff(world_pos: Vector2, puff_scale: float = 1.0) -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var puff := Sprite2D.new()
	puff.texture = PixelArtFactory.get_dust_puff()
	puff.global_position = world_pos + Vector2(randf_range(-4.0, 4.0), randf_range(-2.0, 2.0))
	puff.scale = Vector2.ONE * puff_scale * 0.65
	puff.modulate = Color(1.0, 0.98, 0.92, 0.72)
	parent_node.add_child(puff)

	var tw := puff.create_tween().set_parallel(true)
	tw.tween_property(puff, "position", puff.position + Vector2(randf_range(-6.0, 6.0), -6.0), 0.26)
	tw.tween_property(puff, "scale", Vector2.ONE * puff_scale * 1.25, 0.26)
	tw.tween_property(puff, "modulate:a", 0.0, 0.26)
	tw.chain().tween_callback(puff.queue_free)


func _spawn_charge_ready_flash() -> void:
	EventBus.floating_text_requested.emit(global_position + Vector2(0, -44), "蓄力完成!", Color("#ffe066"), false)
	_squash_scale = Vector2(1.16, 0.86)


func _reset_attack_hold_if_needed() -> void:
	_attack_held = false
	_attack_hold_time = 0.0
	if state == ActionState.CHARGING:
		state = ActionState.LOCOMOTION


func _on_interactable_entered(area: Area2D) -> void:
	if area is Interactable:
		var item := area as Interactable
		if item not in _nearby_interactables:
			_nearby_interactables.append(item)


func _on_interactable_exited(area: Area2D) -> void:
	if area is Interactable:
		_nearby_interactables.erase(area)


func _update_interactables() -> void:
	var best: Interactable = null
	var best_dist_sq: float = INF
	for item in _nearby_interactables:
		if not is_instance_valid(item) or not item.enabled:
			continue
		var d_sq := global_position.distance_squared_to(item.global_position)
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best = item

	if best != _active_interactable or (_active_interactable != null and _active_interactable.prompt_text != _active_prompt_text):
		_active_interactable = best
		if _active_interactable != null:
			_active_prompt_text = _active_interactable.prompt_text
			EventBus.interact_prompt_changed.emit(true, _active_prompt_text, _active_interactable.get_prompt_world_position())
		else:
			_active_prompt_text = ""
			EventBus.interact_prompt_changed.emit(false, "", Vector2.ZERO)


func teleport_to(world_pos: Vector2) -> void:
	melee_hitbox.end_swing()
	_cancel_ranged_aim_if_needed()
	_reset_attack_hold_if_needed()
	_cancel_drinking_if_needed(false)
	state = ActionState.LOCOMOTION
	_move_velocity = Vector2.ZERO
	_hurt_knockback_velocity = Vector2.ZERO
	velocity = Vector2.ZERO
	z_height = 0.0
	z_velocity = 0.0
	_is_sprinting = false
	_is_dodge_invincible = false
	facing_dir = Vector2.DOWN
	facing_cardinal = "down"
	facing_flip_h = false
	global_position = world_pos
	_walking = false
	_anim_frame = 0
	_anim_timer = 0.0
	_refresh_sprite_frame()


func _emit_hud_state() -> void:
	EventBus.player_stats_changed.emit(current_hp, max_hp, stamina, max_stamina)
	var label := "待机"
	var charge_val: float = _get_charge_ratio()
	if state == ActionState.DODGE:
		label = "翻滚（无敌帧）"
	elif state == ActionState.CHARGING:
		label = "蓄力已满 · 松手重斩!" if charge_val >= 1.0 else "蓄力中..."
	elif state == ActionState.AIMING_RANGED:
		charge_val = _get_ranged_charge_ratio()
		label = "满弓 · 松手贯风箭!" if charge_val >= 1.0 else "拉弓瞄准中..."
	elif state == ActionState.DRINKING:
		charge_val = clampf(_drink_timer / maxf(0.1, drink_duration), 0.0, 1.0)
		label = "举瓶饮药中... (Shift可打断)"
	elif state == ActionState.ATTACK:
		label = "蓄力重斩!" if (_pending_damage != null and _pending_damage.is_crit) else ("近战 %d 段斩" % _combo_step)
	elif z_height > 1.0:
		label = "跳跃（伪 Z 轴）"
	elif _perfect_dodge_buff_timer > 0.0:
		label = "反击就绪! 点左/右键秒放大招"
		charge_val = clampf(_perfect_dodge_buff_timer / maxf(0.1, _get_effective_perfect_dodge_window()), 0.0, 1.0)
	elif _is_sprinting:
		label = "疾跑中"
	elif velocity.length() > 8.0:
		label = "行走"
	EventBus.player_state_changed.emit(label, charge_val)
