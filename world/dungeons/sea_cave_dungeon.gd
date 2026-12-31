extends TidalMap
## 幽蓝海蚀洞窟。独立于室外 CanvasModulate，北厅祭坛、南厅双晶机关。

const RIVER := Rect2(672, 352, 112, 256)
const ALTAR := Vector2(448, 176)
const GATE_FLAG := "sea_cave_gate_opened"

@onready var player: Player = $Entities/Player
@onready var camera: FollowCamera = $FollowCamera

var _gate: StaticBody2D
var _gate_art: Sprite2D
var _totem: Interactable
var _totem_light: Sprite2D
var _boss: AbyssalCrabBoss


func _ready() -> void:
	if GameState.has_custom_spawn_pos:
		player.global_position = GameState.consume_custom_spawn_pos()
	GameState.next_spawn_id = "default"
	camera.snap_to_target()
	_build_cavern()
	_build_puzzle()
	_build_supplies()
	EventBus.floating_text_requested.connect(_show_text)
	EventBus.area_changed.emit("幽蓝海蚀洞窟", "东西双晶共鸣 | 北厅深海祭坛")
	if not GameState.pending_toast_message.is_empty():
		EventBus.toast_requested.emit(GameState.pending_toast_message)
		GameState.pending_toast_message = ""


func _show_text(pos: Vector2, message: String, tint: Color, crit: bool) -> void:
	FloatingText.spawn($Effects, pos, message, tint, crit)


func _build_cavern() -> void:
	ground.draw.connect(_paint_cavern)
	for wall in [Rect2(0, 0, 896, 32), Rect2(0, 608, 896, 32),
			Rect2(0, 0, 32, 640), Rect2(864, 0, 32, 640),
			Rect2(32, 320, 368, 32), Rect2(496, 320, 368, 32)]:
		block(wall)
	block(RIVER, true)
	picture(ground, coastal_steps(true), Vector2(448, 608))
	door(Vector2(448, 598), "沿石阶返回海风崖道", "res://world/island_overworld.tscn", "sea_cave_entrance")
	for pos in [Vector2(65, 128), Vector2(202, 301), Vector2(293, 62), Vector2(624, 50),
			Vector2(813, 245), Vector2(555, 364), Vector2(68, 586), Vector2(285, 600), Vector2(839, 581)]:
		glow(pos, 96, Color("#429eff") if pos.x < 400 else Color("#36e5d9"))


func _paint_cavern() -> void:
	ground.draw_rect(Rect2(-1280, -720, 3456, 2080), Color("#0b1025"))
	ground.draw_rect(Rect2(32, 32, 832, 576), Color("#1d3653"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 270
	for y in range(32, 608, 16):
		for x in range(32, 864, 32):
			var stone := Color("#264261").lerp(Color("#172d49"), rng.randf())
			ground.draw_rect(Rect2(x, y, 31, 15), stone)
			ground.draw_rect(Rect2(x + 5, y, rng.randi_range(4, 22), 1), stone.lightened(0.09))
	for y in range(352, 608, 3):
		var x := 384 + roundi(36 * sin(y * 0.042))
		var bank := rng.randi_range(2, 12)
		ground.draw_rect(Rect2(x - bank, y, 116 + bank * 2, 3), Color("#245572"))
		ground.draw_rect(Rect2(x, y, 116, 3), Color("#19677c"))
		ground.draw_rect(Rect2(x + rng.randi_range(2, 86), y, rng.randi_range(4, 26), 1), Color("#46b8bc99"))
	ground.draw_rect(RIVER, Color("#070f28"))
	for i in 62:
		ground.draw_rect(Rect2(rng.randi_range(676, 753), 352 + i * 4, rng.randi_range(6, 27), 1), Color("#143f65"))
		for side in [-1, 1]:
			var bank: int = 728 + side * 56
			var lip := rng.randi_range(2, 12)
			ground.draw_rect(Rect2(bank - lip, 352 + i * 4, lip * 2, 5), Color("#14456b"))
			ground.draw_rect(Rect2(bank - lip, 352 + i * 4, lip, 2), Color("#3099ae"))
	for x in range(0, 896, 32):
		for y in [0, 320, 608]:
			if y == 320 and x >= 400 - 16 and x <= 480:
				continue
			var top: int = y - rng.randi_range(2, 14)
			ground.draw_rect(Rect2(x, top, 32, y + 32 - top), Color("#111b35"))
			ground.draw_rect(Rect2(x + 1, top, 29, 10), Color("#374b72"))
			ground.draw_rect(Rect2(x + 4, top, 21, 2), Color("#568295"))
	for x in [32, 496]:
		ground.draw_rect(Rect2(x, 320, 368, 32), Color("#0b122866"))
	ground.draw_circle(ALTAR, 135, Color("#172843"))
	for r in [133, 116, 88, 36]:
		ground.draw_arc(ALTAR, r, 0, TAU, 80, Color("#398499"), 2)
	for i in 16:
		var dir := Vector2.RIGHT.rotated(TAU * i / 16)
		ground.draw_line(ALTAR + dir * 88, ALTAR + dir * 116, Color("#365176"), 3)
		ground.draw_circle(ALTAR + dir * 125, 3, Color("#82e2de"))
	for halo in _lights:
		for i in range(-2, 3):
			var tip := halo.position + Vector2(i * 4, absi(i) * 4)
			ground.draw_line(halo.position + Vector2(0, 20), tip, Color("#389bb2"), 4)
			ground.draw_circle(tip, 2, Color("#a8ffff"))
		for j in 7:
			var dot := halo.position + Vector2(rng.randi_range(-18, 18), rng.randi_range(-30, 4))
			ground.draw_circle(dot, rng.randi_range(1, 2), Color("#7efbff88"))


func _build_puzzle() -> void:
	_gate = block(Rect2(400, 320, 96, 32))
	_gate_art = picture(ground, arch_texture("tidal_gate_closed"), Vector2(448, 312))
	for side in ["west", "east"]:
		var crystal := preload("res://entities/props/crystal_switch.tscn").instantiate() as CrystalSwitch
		crystal.switch_id = "sea_cave_crystal_" + side
		crystal.activation_message = ""
		crystal.position = Vector2(145, 459) if side == "west" else Vector2(822, 470)
		crystal.activated.connect(_on_crystal)
		entities.add_child(crystal)
	var hint := interaction(Vector2(622, 475), "辨读潮汐刻痕", func(_who: Node) -> void:
		EventBus.toast_requested.emit("西晶听剑鸣，东晶应弦声。朝暗河对岸的水晶射箭。")
	)
	picture(hint, PixelArtFactory.get_portal_signpost(), Vector2(0, -14))
	_totem = interaction(Vector2(448, 66), "吹响海螺 · 重战幽蓝巨钳蟹", _rematch)
	picture(_totem, PixelArtBoss.get_altar_totem(true), Vector2(0, -26))
	_totem_light = glow(Vector2(448, 36), 50)
	_totem_light.z_index = -1
	_set_totem(false)
	if GameState.has_flag(GATE_FLAG) or _resonating():
		_open_gate(false)


func _resonating() -> bool:
	return GameState.has_flag("switch_sea_cave_crystal_west") and GameState.has_flag("switch_sea_cave_crystal_east")


func _on_crystal(_id: String) -> void:
	if not _resonating():
		EventBus.toast_requested.emit("潮汐共鸣 (1/2) · 西岸挥剑，东岸隔河射晶")
	elif not GameState.has_flag(GATE_FLAG):
		_open_gate(true)


func _open_gate(animate: bool) -> void:
	GameState.set_flag(GATE_FLAG)
	for shape in _gate.get_children():
		if shape is CollisionShape2D:
			shape.set_deferred("disabled", true)
	if animate:
		EventBus.toast_requested.emit("潮汐共鸣 (2/2) · 北厅符文石门降下了！")
		# 固定石拱，闸面按整像素下沉并在地平线裁切。
		var slab := picture(ground, _gate_art.texture, _gate_art.position)
		slab.centered = false
		slab.position -= slab.texture.get_size() * 0.5
		slab.region_enabled = true
		var bounds := Rect2(slab.position, slab.texture.get_size())
		_lower_slab(0, slab, bounds)
		var tw := slab.create_tween()
		tw.tween_method(_lower_slab.bind(slab, bounds), 0.0, bounds.size.y, 0.4)
		tw.tween_callback(slab.queue_free)
	_gate_art.texture = arch_texture("tidal_gate_open")
	_gate_art.z_index = 1
	if GameState.has_flag(AbyssalCrabBoss.DEFEATED):
		_set_totem(true)
	else:
		_spawn_boss.call_deferred()


func _lower_slab(distance: float, slab: Sprite2D, bounds: Rect2) -> void:
	var shift := roundf(distance)
	slab.position.y = bounds.position.y + shift
	slab.visible = shift < bounds.size.y
	slab.region_rect = Rect2(0, 0, bounds.size.x, maxf(1, bounds.size.y - shift))


func _set_totem(active: bool) -> void:
	_totem.enabled = active
	_totem.visible = active
	_totem_light.visible = active


func _rematch(_who: Node) -> void:
	if _totem.enabled and not is_instance_valid(_boss):
		_set_totem(false)
		_spawn_boss()


func _spawn_boss() -> void:
	_boss = preload("res://entities/enemies/abyssal_crab_boss.tscn").instantiate() as AbyssalCrabBoss
	_boss.position = ALTAR
	if player.position.distance_to(ALTAR) < 58:
		_boss.position.x += 100
	_boss.died.connect(_set_totem.bind(true))
	entities.add_child(_boss)


func _build_supplies() -> void:
	var veins := [Vector2(76, 396), Vector2(288, 382), Vector2(611, 570)]
	for i in veins.size():
		var vein := preload("res://entities/props/ore_vein.tscn").instantiate() as OreVein
		vein.ore_id = "sea_cave_tidal_%d" % i
		vein.reward_item_id = "tidal_glow_crystal"
		vein.reward_count = 2
		vein.position = veins[i]
		vein.modulate = Color("#7bffdf")
		entities.add_child(vein)
	var chest := preload("res://entities/props/treasure_chest.tscn").instantiate() as TreasureChest
	chest.chest_id = "sea_cave_supplies"
	chest.chest_data = preload("res://data/chests/common_potion_chest.tres")
	chest.position = Vector2(121, 561)
	entities.add_child(chest)
	hermit(Vector2(227, 509))
	hermit(Vector2(547, 426))
