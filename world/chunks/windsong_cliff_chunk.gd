class_name WindsongCliffChunk
extends Node2D
## 乐高区块 1：「风鸣悬崖」（30x18 瓦片 = 960x576，东侧沿断崖石阶入谷）

const CliffPass := preload("res://world/common/cliff_pass.gd")
const PineGrove := preload("res://world/common/pine_grove.gd")
const TILE_SIZE: int = 32
const GRID_COLS: int = 30
const GRID_ROWS: int = 18

const TRAINING_DUMMY_SCENE: PackedScene = preload("res://entities/props/training_dummy.tscn")
const CUTTABLE_BUSH_SCENE: PackedScene = preload("res://entities/props/cuttable_bush.tscn")
const VISTA_STELE_SCENE: PackedScene = preload("res://entities/props/vista_stele.tscn")
const TREASURE_CHEST_SCENE: PackedScene = preload("res://entities/props/treasure_chest.tscn")
const COMMON_HERB_CHEST_DATA: ChestData = preload("res://data/chests/common_herb_chest.tres")

@onready var ground_layer: Node2D = $GroundLayer
@onready var boundaries: StaticBody2D = $Boundaries
@onready var entities_layer: Node2D = $Entities


func _ready() -> void:
	_build_ground()
	_build_boundaries()
	CliffPass.build(ground_layer, boundaries, false)
	_populate_props()
	_build_region_trigger()


func _build_ground() -> void:
	for row in range(GRID_ROWS):
		for col in range(GRID_COLS):
			var tile := Sprite2D.new()
			tile.centered = false
			tile.position = Vector2(col * TILE_SIZE, row * TILE_SIZE)
			if _is_dirt_path_tile(col, row):
				tile.texture = PixelArtFactory.get_dirt_tile((col * 7 + row * 13) % 3)
			else:
				var hv: int = (col * 31 + row * 17) % 9
				var variant: int = 0
				if hv == 1 or hv == 4:
					variant = 1
				elif hv == 2:
					variant = 2
				elif hv == 6:
					variant = 3
				tile.texture = PixelArtFactory.get_grass_tile(variant)
				if col >= 29 or (col >= 25 and row >= 8):
					tile.modulate = CliffPass.VALLEY_GRASS
			ground_layer.add_child(tile)


func _is_dirt_path_tile(col: int, row: int) -> bool:
	# 出生点古道 -> 观景石碑 -> 练功空地 -> 东行折向南阶（最后一段由 CliffPass 圆角土路接管）
	if row >= 4 and row <= 6 and col >= 4 and col <= 11:
		return true
	if col >= 11 and col <= 13 and row >= 2 and row <= 6:
		return true
	if row >= 5 and row <= 7 and col >= 12 and col <= 20:
		return true
	if col >= 17 and col <= 20 and row >= 4 and row <= 8:
		return true
	return false


func _build_boundaries() -> void:
	var w: float = float(GRID_COLS * TILE_SIZE)
	var h: float = float(GRID_ROWS * TILE_SIZE)
	# 北悬崖空气墙、南边界、西边界（东侧由 CliffPass 封边）
	_add_wall(Vector2(w * 0.5, -8.0), Vector2(w + 32.0, 32.0))
	preload("res://world/common/harbor_terrace.gd").sealed_cliff(ground_layer)
	_add_wall(Vector2(w * 0.5, h + 40), Vector2(w, 96))
	_add_wall(Vector2(-16.0, h * 0.5), Vector2(32.0, h + 64.0))


func _add_wall(center: Vector2, rect_size: Vector2) -> void:
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect_size
	cs.shape = shape
	cs.position = center
	boundaries.add_child(cs)


func _populate_props() -> void:
	# 1. 第 1 座风灵传送碑 + 崖畔观海长椅（按 E 小憩切换昼夜 & 刷新野外小怪草丛）
	var stele := VISTA_STELE_SCENE.instantiate() as VistaStele
	stele.vista_id = "windsong_cliff"
	stele.stele_title = "风鸣悬崖 · 观景高坡"
	stele.area_title = "风鸣悬崖 · 观景高坡"
	stele.area_subtitle = "无缝东行 → 松林溪谷"
	stele.position = Vector2(416, 62)
	entities_layer.add_child(stele)
	_spawn_vista_bench(Vector2(296, 136))

	# 2. 古道旁普通补给宝箱（方案 C 秒捡）
	var chest := TREASURE_CHEST_SCENE.instantiate() as TreasureChest
	chest.chest_id = "cliff_herb_01"
	chest.chest_data = COMMON_HERB_CHEST_DATA
	chest.position = Vector2(738, 122)
	entities_layer.add_child(chest)

	# 3. 东行路标牌（纯视觉指路，无需切图）
	var sign_spr := Sprite2D.new()
	sign_spr.texture = PixelArtFactory.get_portal_signpost(true)
	sign_spr.position = Vector2(818, 117)
	entities_layer.add_child(sign_spr)

	# 4. 两只训练木桩
	for pos in [Vector2(560, 174), Vector2(624, 216)]:
		var dummy := TRAINING_DUMMY_SCENE.instantiate() as TrainingDummy
		dummy.position = pos
		entities_layer.add_child(dummy)

	# 5. 可割野花草丛
	var bush_positions := [
		Vector2(308, 96), Vector2(342, 114), Vector2(476, 104),
		Vector2(506, 258), Vector2(538, 272), Vector2(676, 113),
		Vector2(204, 242), Vector2(744, 290),
	]
	for pos in bush_positions:
		var bush := CUTTABLE_BUSH_SCENE.instantiate() as CuttableBush
		bush.position = pos
		entities_layer.add_child(bush)

	# 6. 松树林（小脚底碰撞，支持全岛统一 Y-Sort）
	var tree_positions := [
		Vector2(92, 86), Vector2(148, 118), Vector2(84, 230),
		Vector2(118, 356), Vector2(786, 108), Vector2(682, 472), Vector2(738, 392),
	]
	var grove := PineGrove.new()
	add_child(grove)
	for pos in tree_positions:
		grove.plant(entities_layer, pos)

	# 南翼内凹处已经是谷底，与溪谷西南林团错行衔接。
	for pos: Vector2 in [
		Vector2(851, 395), Vector2(940, 391), Vector2(896, 433),
		Vector2(846, 493), Vector2(946, 505), Vector2(894, 552),
	]:
		var patch := Sprite2D.new()
		patch.texture = PixelArtFactory.get_forest_canopy_floor_patch()
		patch.position = pos - Vector2(0, 10)
		patch.z_index = 1
		ground_layer.add_child(patch)
		grove.plant(entities_layer, pos)

	# 7. 悬崖青苔石块
	for pos in [Vector2(278, 48), Vector2(492, 54), Vector2(704, 74), Vector2(354, 306),
		Vector2(783, 184), Vector2(786, 277), Vector2(922, 464), Vector2(844, 548)]:
		_spawn_rock(pos)


func _build_region_trigger() -> void:
	var area := Area2D.new()
	area.collision_layer = 0
	area.collision_mask = 2 # Player
	area.monitoring = true
	area.monitorable = false
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(float(GRID_COLS * TILE_SIZE) - 24.0, float(GRID_ROWS * TILE_SIZE))
	cs.shape = rect
	cs.position = Vector2(float(GRID_COLS * TILE_SIZE) * 0.5 - 12.0, float(GRID_ROWS * TILE_SIZE) * 0.5)
	area.add_child(cs)
	area.body_entered.connect(func(body: Node2D) -> void:
		if body is Player:
			EventBus.area_changed.emit("风鸣悬崖 · 观景高坡", "无缝东行 → 松林溪谷")
	)
	add_child(area)


func _spawn_rock(pos: Vector2) -> void:
	var body := StaticBody2D.new()
	body.add_to_group("pass_obstacle")
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0

	var shadow := Sprite2D.new()
	shadow.texture = PixelArtFactory.get_shadow_texture(30, 10)
	shadow.position = Vector2(0, 2)
	shadow.z_index = -1
	body.add_child(shadow)

	var spr := Sprite2D.new()
	spr.texture = PixelArtFactory.get_rock()
	spr.position = Vector2(0, -10)
	body.add_child(spr)

	var cs := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 10.0
	cs.shape = shape
	cs.position = Vector2(0, -4)
	body.add_child(cs)
	entities_layer.add_child(body)


func _spawn_vista_bench(pos: Vector2) -> void:
	var body := StaticBody2D.new()
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var shadow := Sprite2D.new()
	shadow.texture = PixelArtFactory.get_building_shadow_texture(36, 8)
	shadow.position = Vector2(0, 1)
	shadow.z_index = -1
	body.add_child(shadow)
	var spr := Sprite2D.new()
	spr.texture = PixelArtTown.get_bench_texture()
	spr.position = Vector2(0, -10)
	body.add_child(spr)
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(38, 12)
	cs.shape = shape
	cs.position = Vector2(0, -4)
	body.add_child(cs)
	var inter := Interactable.new()
	inter.prompt_text = "崖畔长椅 · 小憩切换昼夜"
	var ics := CollisionShape2D.new()
	var ish := CircleShape2D.new()
	ish.radius = 28.0
	ics.shape = ish
	inter.add_child(ics)
	inter.interacted.connect(func(_who: Node) -> void:
		GameState.open_bench_rest_dialogue("风鸣悬崖观海长椅")
	)
	body.add_child(inter)
	entities_layer.add_child(body)
