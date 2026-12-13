class_name TreasureChest
extends StaticBody2D
## 通用探索宝箱（严格遵守 .tres 只读 + GameState.world_flags 按唯一 chest_id 持久记忆 + 方案 C 分级混合反馈）

@export var chest_id: String = "cliff_supply_01"
@export var chest_data: ChestData

@onready var shadow: Sprite2D = $Shadow
@onready var sprite: Sprite2D = $Sprite
@onready var interactable: Interactable = $Interactable

var _opened: bool = false
var _pulse_time: float = 0.0


func _ready() -> void:
	shadow.texture = PixelArtFactory.get_shadow_texture(28, 9)
	_opened = GameState.has_flag("chest_" + chest_id)
	var is_rare: bool = chest_data != null and chest_data.is_rare_chest
	sprite.texture = PixelArtFactory.get_chest_texture(_opened, is_rare)
	interactable.prompt_text = "打开珍贵宝箱" if is_rare else "打开补给宝箱"
	interactable.enabled = not _opened
	interactable.interacted.connect(_on_interacted)


func _process(delta: float) -> void:
	if _opened:
		return
	if chest_data != null and chest_data.is_rare_chest:
		_pulse_time += delta
		var g := 1.0 + sin(_pulse_time * 3.4) * 0.09
		sprite.modulate = Color(g, g * 1.02, g * 0.94, 1.0)


func _on_interacted(_interactor: Node) -> void:
	if _opened:
		return
	_opened = true
	interactable.enabled = false
	GameState.set_flag("chest_" + chest_id, true)

	var is_rare: bool = chest_data != null and chest_data.is_rare_chest
	sprite.texture = PixelArtFactory.get_chest_texture(true, is_rare)
	sprite.modulate = Color.WHITE

	# 开箱弹跳动效与光尘
	sprite.scale = Vector2(1.22, 0.78)
	var tw := create_tween()
	tw.tween_property(sprite, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_spawn_open_sparkles(is_rare)

	if chest_data == null or chest_data.reward_item == null:
		EventBus.toast_requested.emit("箱子里空空如也……")
		return

	var item: ItemData = chest_data.reward_item
	var cnt: int = maxi(1, chest_data.reward_count)
	GameState.add_item(item, cnt)

	# 制作人拍板方案 C（分级混合流）：
	# 普通素材秒捡飘 Toast + 飘字不打断跑图；稀有装备/道具弹出居中展示卡并锁操作
	if item.is_rare:
		EventBus.floating_text_requested.emit(global_position + Vector2(0, -34), "获得稀有：%s!" % item.display_name, Color("#ffe066"), true)
		EventBus.item_showcase_opened.emit(item, cnt)
	else:
		EventBus.floating_text_requested.emit(global_position + Vector2(0, -30), "+%d %s" % [cnt, item.display_name], Color("#a9f28d"), false)
		EventBus.toast_requested.emit("获得 %s ×%d（已存入背包）" % [item.display_name, cnt])


func _spawn_open_sparkles(is_rare: bool) -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var col := Color("#ffe066") if is_rare else Color("#aef2cb")
	var count := 9 if is_rare else 5
	for i in range(count):
		var sp := ColorRect.new()
		sp.size = Vector2(3, 3) if is_rare else Vector2(2, 2)
		sp.color = col
		sp.global_position = global_position + Vector2(randf_range(-8.0, 8.0), -14.0)
		parent_node.add_child(sp)
		var drift := Vector2(randf_range(-20.0, 20.0), randf_range(-34.0, -14.0))
		var tw := sp.create_tween().set_parallel(true)
		tw.tween_property(sp, "position", sp.position + drift, 0.48).set_ease(Tween.EASE_OUT)
		tw.tween_property(sp, "modulate:a", 0.0, 0.48)
		tw.chain().tween_callback(sp.queue_free)
