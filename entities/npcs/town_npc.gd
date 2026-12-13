class_name TownNpc
extends CharacterBody2D
## 通用城镇 NPC（严守俯视角 MOTION_MODE_FLOATING 铁律 + 局部信号 Interactable + 可选巡步闲逛 + 悬空任务浮标）

signal talked(npc: TownNpc)

@export var npc_id: String = "merchant"
@export var display_name: String = "玛尔塔大婶"
@export var portrait_id: String = "merchant"
@export var prompt_prefix: String = "交谈"
@export var patrol_offsets: Array[Vector2] = []
@export var walk_speed: float = 28.0
@export var pause_duration: float = 2.4

@onready var shadow: Sprite2D = $Shadow
@onready var sprite: Sprite2D = $Sprite
@onready var interactable: Interactable = $Interactable
@onready var marker_label: Label = $MarkerLabel
@onready var name_label: Label = $NameLabel

var _home_pos: Vector2 = Vector2.ZERO
var _patrol_idx: int = 0
var _pause_timer: float = 1.2
var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _bob_time: float = 0.0
var _custom_talk_handler: Callable = Callable()


func _ready() -> void:
	# 避坑铁律 1：俯视角所有活物一律 FLOATING，杜绝与玩家碰撞产生黏附或弹飞
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	_home_pos = position
	shadow.texture = PixelArtFactory.get_shadow_texture(24, 8)
	sprite.texture = PixelArtTown.get_npc_frame(npc_id, "idle", 0)
	name_label.text = display_name
	marker_label.visible = false

	interactable.prompt_text = "%s · %s" % [prompt_prefix, display_name]
	interactable.interacted.connect(_on_interacted)


func set_talk_handler(handler: Callable) -> void:
	_custom_talk_handler = handler


func set_overhead_marker(symbol: String, color: Color = Color("#ffe066")) -> void:
	if symbol.is_empty():
		marker_label.visible = false
	else:
		marker_label.text = symbol
		marker_label.add_theme_color_override("font_color", color)
		marker_label.visible = true


func _physics_process(delta: float) -> void:
	_bob_time += delta * 3.4
	if marker_label.visible:
		marker_label.position.y = -62.0 + sin(_bob_time) * 2.5

	if GameState.is_input_locked() or patrol_offsets.is_empty():
		velocity = Vector2.ZERO
		_update_anim(delta, false)
		return

	if _pause_timer > 0.0:
		_pause_timer -= delta
		velocity = Vector2.ZERO
		_update_anim(delta, false)
		return

	var target := _home_pos + patrol_offsets[_patrol_idx]
	var diff := target - position
	if diff.length() <= 4.0:
		_patrol_idx = (_patrol_idx + 1) % patrol_offsets.size()
		_pause_timer = pause_duration + randf_range(-0.5, 0.8)
		velocity = Vector2.ZERO
		_update_anim(delta, false)
		return

	var dir := diff.normalized()
	velocity = dir * walk_speed
	sprite.flip_h = dir.x < -0.1
	move_and_slide()
	if get_slide_collision_count() > 0:
		_patrol_idx = (_patrol_idx + 1) % patrol_offsets.size()
		_pause_timer = 1.4
	_update_anim(delta, true)


func _update_anim(delta: float, walking: bool) -> void:
	var fps: float = 5.0 if walking else 1.8
	_anim_timer += delta * fps
	if _anim_timer >= 1.0:
		_anim_timer = 0.0
		_anim_frame = (_anim_frame + 1) % 2
	sprite.texture = PixelArtTown.get_npc_frame(npc_id, "walk" if walking else "idle", _anim_frame)


func _on_interacted(interactor: Node) -> void:
	if interactor is Node2D:
		var dx: float = (interactor as Node2D).global_position.x - global_position.x
		if absf(dx) > 4.0:
			sprite.flip_h = dx < 0.0
	if _custom_talk_handler.is_valid():
		_custom_talk_handler.call(self)
	emit_signal("talked", self)
