class_name PortalZone
extends Area2D
## 跨区域路口触发器：检测 Layer 2 玩家走入后，通过 SceneTransition 平滑淡入淡出切图
## 内置 0.7s 入场冷却防出生在路口时来回弹跳

@export var target_scene_path: String = ""
@export var target_spawn_id: String = "default"
@export var portal_label: String = "前往下一区域"
@export var pointing_right: bool = true
@export var trigger_size: Vector2 = Vector2(28, 84)

var _grace_timer: float = 0.7
var _triggered: bool = false
var _bob_time: float = 0.0
var _arrow_label: Label = null


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2 # Layer 2: player
	monitoring = true
	monitorable = false

	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = trigger_size
	cs.shape = rect
	add_child(cs)

	# 路标木牌
	var sign_spr := Sprite2D.new()
	sign_spr.texture = PixelArtFactory.get_portal_signpost(pointing_right)
	sign_spr.position = Vector2(-18.0 if pointing_right else 18.0, -34.0)
	add_child(sign_spr)

	# 路口方向浮标文字
	_arrow_label = Label.new()
	_arrow_label.text = ("%s →" % portal_label) if pointing_right else ("← %s" % portal_label)
	_arrow_label.add_theme_font_size_override("font_size", 9)
	_arrow_label.add_theme_color_override("font_color", Color("#fff4c4"))
	_arrow_label.add_theme_color_override("font_outline_color", Color(0.08, 0.1, 0.14, 0.92))
	_arrow_label.add_theme_constant_override("outline_size", 3)
	_arrow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arrow_label.position = Vector2(-58.0, -60.0)
	_arrow_label.custom_minimum_size = Vector2(116.0, 16.0)
	add_child(_arrow_label)

	# 地面微光引导条
	var glow := ColorRect.new()
	glow.size = Vector2(trigger_size.x, trigger_size.y)
	glow.position = -trigger_size * 0.5
	glow.color = Color(0.98, 0.92, 0.62, 0.14)
	glow.z_index = -2
	add_child(glow)

	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if _grace_timer > 0.0:
		_grace_timer = maxf(0.0, _grace_timer - delta)
	_bob_time += delta * 2.8
	if _arrow_label != null:
		_arrow_label.position.y = -60.0 + sin(_bob_time) * 2.5


func _on_body_entered(body: Node2D) -> void:
	if _triggered or _grace_timer > 0.0 or GameState.is_input_locked():
		return
	if body is Player:
		_triggered = true
		var p := body as Player
		SceneTransition.change_scene(target_scene_path, target_spawn_id, p.current_hp)
