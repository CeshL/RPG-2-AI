class_name PineValleyChunk
extends Node2D
## 乐高区块 2：「松林溪谷与石拱桥」（36x18 瓦片 = 1152x576，西侧完全敞开无缝接风鸣悬崖）
## 含清澈溪流、南部石拱桥、北部射箭水晶机关木桥、方案 C 普通/稀有宝箱与首批 2 种林地小怪

const TILE_SIZE: int = 32
const GRID_COLS: int = 36
const GRID_ROWS: int = 18
const STREAM_COL_START: int = 16
const STREAM_COL_END: int = 18

const CUTTABLE_BUSH_SCENE: PackedScene = preload("res://entities/props/cuttable_bush.tscn")
const TREASURE_CHEST_SCENE: PackedScene = preload("res://entities/props/treasure_chest.tscn")
const CRYSTAL_SWITCH_SCENE: PackedScene = preload("res://entities/props/crystal_switch.tscn")
const WOODLAND_ENEMY_SCENE: PackedScene = preload("res://entities/enemies/woodland_enemy.tscn")
const ORE_VEIN_SCENE: PackedScene = preload("res://entities/props/ore_vein.tscn")
const ANCIENT_TREANT_BOSS_SCENE: PackedScene = preload("res://entities/enemies/ancient_treant_boss.tscn")

const COMMON_ORE_CHEST_DATA: ChestData = preload("res://data/chests/common_ore_chest.tres")
const COMMON_POTION_CHEST_DATA: ChestData = preload("res://data/chests/common_potion_chest.tres")
const RARE_CHARM_CHEST_DATA: ChestData = preload("res://data/chests/rare_charm_chest.tres")
const RARE_BLADE_CHEST_DATA: ChestData = preload("res://data/chests/rare_blade_chest.tres")
const MOSS_SLIME_DATA: EnemyData = preload("res://data/enemies/moss_slime.tres")
const FOREST_GOBLIN_DATA: EnemyData = preload("res://data/enemies/forest_goblin.tres")

@onready var ground_layer: Node2D = $GroundLayer
@onready var bridge_layer: Node2D = $BridgeLayer
@onready var boundaries: StaticBody2D = $Boundaries
@onready var water_barriers: StaticBody2D = $WaterBarriers
@onready var drawbridge_blocker: StaticBody2D = $DrawbridgeBlocker
@onready var entities_layer: Node2D = $Entities

var _stream_tiles: Array[Sprite2D] = []
var _drawbridge_tiles: Array[Sprite2D] = []
var _drawbridge_col_shape: CollisionShape2D = null
var _stream_anim_timer: float = 0.0
var _stream_frame: int = 0
var _altar_dais_sprite: Sprite2D = null
var _altar_totem_sprite: Sprite2D = null
var _altar_interactable: Interactable = null
var _active_boss: AncientTreantBoss = null


func _ready() -> void:
	water_barriers.add_to_group("water_barrier")
	drawbridge_blocker.add_to_group("water_barrier")

	_build_ground_and_stream()
	_build_bridges()
	_build_boundaries()
	_populate_content()
	_build_region_trigger()


func _process(delta: float) -> void:
	_stream_anim_timer += delta
	if _stream_anim_timer >= 0.32:
		_stream_anim_timer = 0.0
		_stream_frame = (_stream_frame + 1) % 3
		for i in range(_stream_tiles.size()):
			_stream_tiles[i].texture = PixelArtFactory.get_stream_tile((_stream_frame + i) % 3)


func _build_ground_and_stream() -> void:
	for row in range(GRID_ROWS):
		for col in range(GRID_COLS):
			var tile := Sprite2D.new()
			tile.centered = false
			tile.position = Vector2(col * TILE_SIZE, row * TILE_SIZE)

			if col >= STREAM_COL_START and col <= STREAM_COL_END:
				tile.texture = PixelArtFactory.get_stream_tile((row + col) % 3)
				ground_layer.add_child(tile)
				_stream_tiles.append(tile)
			elif _is_valley_path(col, row):
				tile.texture = PixelArtFactory.get_dirt_tile((col * 11 + row * 7) % 3)
				ground_layer.add_child(tile)
			else:
				var hv: int = (col * 23 + row * 19) % 9
				var variant: int = 0
				if hv == 1 or hv == 5:
					variant = 1
				elif hv == 2:
					variant = 2
				elif hv == 7:
					variant = 3
				tile.texture = PixelArtFactory.get_grass_tile(variant)
				# 靠西前 2 列渐进过渡色调，让草地无缝融入风鸣悬崖
				var shade: float = lerpf(0.98, 0.91, clampf(float(col) / 3.0, 0.0, 1.0))
				tile.modulate = Color(shade, 0.98, shade, 1.0)
				ground_layer.add_child(tile)


func _is_valley_path(col: int, row: int) -> bool:
	# 西侧 rows 5..7 与风鸣悬崖东行古道像素级严丝合缝拼接！
	if row >= 5 and row <= 7 and col >= 0 and col <= 11:
		return true
	# 北分支（西岸通往木桥观望水晶）
	if col >= 9 and col <= 11 and row >= 3 and row <= 7:
		return true
	if row >= 3 and row <= 5 and col >= 10 and col <= 15:
		return true
	# 南分支（通向南部石拱桥、东林空地并无缝贯通东侧月牙港镇）
	if col >= 8 and col <= 11 and row >= 7 and row <= 13:
		return true
	if row >= 11 and row <= 13 and col >= 9 and col <= 35:
		return true
	# 东岸北高台小径（降木桥直取古树护符并通往古林祭坛）
	if row >= 3 and row <= 5 and col >= 19 and col <= 27:
		return true
	# 东林南北贯通路（南接港镇主干道，北入东北「古林祭坛」树精 Boss 试炼场）
	if col >= 27 and col <= 29 and row >= 4 and row <= 12:
		return true
	return false


func _build_bridges() -> void:
	# 1. 南部石拱桥（rows 11..13, cols 16..18）
	for row in range(11, 14):
		for col in range(STREAM_COL_START, STREAM_COL_END + 1):
			var sp := Sprite2D.new()
			sp.centered = false
			sp.position = Vector2(col * TILE_SIZE, row * TILE_SIZE)
			sp.texture = PixelArtFactory.get_stone_bridge_tile()
			bridge_layer.add_child(sp)

	# 2. 北部机关木桥（rows 3..5, cols 16..18）
	var lowered: bool = GameState.has_flag("switch_pine_valley_bridge")
	for row in range(3, 6):
		for col in range(STREAM_COL_START, STREAM_COL_END + 1):
			var sp := Sprite2D.new()
			sp.centered = false
			sp.position = Vector2(col * TILE_SIZE, row * TILE_SIZE)
			sp.texture = PixelArtFactory.get_wooden_bridge_tile(lowered)
			bridge_layer.add_child(sp)
			_drawbridge_tiles.append(sp)

	_drawbridge_col_shape = CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(float(3 * TILE_SIZE), float(3 * TILE_SIZE))
	_drawbridge_col_shape.shape = rect
	_drawbridge_col_shape.position = Vector2(float(STREAM_COL_START * TILE_SIZE) + 48.0, 3.0 * TILE_SIZE + 48.0)
	_drawbridge_col_shape.disabled = lowered
	drawbridge_blocker.add_child(_drawbridge_col_shape)


func _build_boundaries() -> void:
	var w: float = float(GRID_COLS * TILE_SIZE)
	var h: float = float(GRID_ROWS * TILE_SIZE)

	# 北、南两面围墙（西侧无缝接风鸣悬崖，东侧完全敞开无缝接月牙港镇！）
	_add_rect_collider(boundaries, Vector2(w * 0.5, -8.0), Vector2(w + 32.0, 32.0))
	_add_rect_collider(boundaries, Vector2(w * 0.5, h + 8.0), Vector2(w + 32.0, 32.0))

	# 溪流水面阻挡（water_barrier 组：挡脚步不挡箭矢）
	var stream_cx: float = float(STREAM_COL_START * TILE_SIZE) + 48.0
	var stream_w: float = float(3 * TILE_SIZE)
	# 北段 rows 0..2
	_add_rect_collider(water_barriers, Vector2(stream_cx, 48.0), Vector2(stream_w, 96.0))
	# 中段 rows 6..10
	_add_rect_collider(water_barriers, Vector2(stream_cx, 272.0), Vector2(stream_w, 160.0))
	# 南段 rows 14..17
	_add_rect_collider(water_barriers, Vector2(stream_cx, 512.0), Vector2(stream_w, 128.0))


func _add_rect_collider(parent_body: StaticBody2D, center: Vector2, rect_size: Vector2) -> void:
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect_size
	cs.shape = shape
	cs.position = center
	parent_body.add_child(cs)


func _populate_content() -> void:
	# 1. 对岸共鸣水晶机关（隔溪用右键拉弓射中降下北木桥）
	var crystal := CRYSTAL_SWITCH_SCENE.instantiate() as CrystalSwitch
	crystal.switch_id = "pine_valley_bridge"
	crystal.position = Vector2(648, 144)
	crystal.activated.connect(_on_bridge_crystal_activated)
	entities_layer.add_child(crystal)

	# 2. 三个方案 C 数据驱动宝箱 + 古林祭坛南口药水补给箱
	_spawn_chest("valley_ore_01", COMMON_ORE_CHEST_DATA, Vector2(396, 134))
	_spawn_chest("valley_rare_charm", RARE_CHARM_CHEST_DATA, Vector2(706, 128))
	_spawn_chest("valley_rare_blade", RARE_BLADE_CHEST_DATA, Vector2(732, 336))
	_spawn_chest("valley_altar_potions", COMMON_POTION_CHEST_DATA, Vector2(802, 312))

	# 2.2 东北「古林祭坛」Boss 试炼场地台、警示木牌、重战图腾与苍苔树精小 Boss
	_build_ancient_grove_altar()

	# 2.5 发光蓝晶矿簇（挥剑开采，为铁匠铺打造三大神装备足矿石）
	_spawn_ore_vein("valley_ore_vein_01", Vector2(464, 320))
	_spawn_ore_vein("valley_ore_vein_02", Vector2(1082, 324))

	# 东路口指路木牌（指向无缝衔接的月牙港镇）
	var signpost := Sprite2D.new()
	signpost.texture = PixelArtFactory.get_portal_signpost(true)
	signpost.position = Vector2(1118, 338)
	entities_layer.add_child(signpost)
	var sign_lbl := Label.new()
	sign_lbl.text = "月牙港镇 →"
	sign_lbl.add_theme_font_size_override("font_size", 8)
	sign_lbl.add_theme_color_override("font_color", Color("#fff4c4"))
	sign_lbl.add_theme_color_override("font_outline_color", Color(0.08, 0.1, 0.14, 0.92))
	sign_lbl.add_theme_constant_override("outline_size", 3)
	sign_lbl.position = Vector2(1084, 304)
	entities_layer.add_child(sign_lbl)

	# 3. 首批 2 种林地小怪（远离东北祭坛避免与 Boss 战混战，远离视野自动休眠省性能）
	_spawn_enemy(MOSS_SLIME_DATA, Vector2(364, 382))
	_spawn_enemy(MOSS_SLIME_DATA, Vector2(686, 438))
	_spawn_enemy(FOREST_GOBLIN_DATA, Vector2(782, 412))
	_spawn_enemy(FOREST_GOBLIN_DATA, Vector2(968, 442))

	# 4. 可割草丛
	var bush_positions := [
		Vector2(178, 136), Vector2(218, 256), Vector2(444, 296),
		Vector2(666, 236), Vector2(716, 286), Vector2(886, 336),
		Vector2(986, 328), Vector2(328, 484),
	]
	for pos in bush_positions:
		var bush := CUTTABLE_BUSH_SCENE.instantiate() as CuttableBush
		bush.position = pos
		entities_layer.add_child(bush)

	# 5. 松林 Y-Sort 树木布局（东北角环抱成 340x230 宽敞古林祭坛空地）
	var tree_positions := [
		Vector2(76, 86), Vector2(182, 74), Vector2(292, 68), Vector2(442, 66),
		Vector2(88, 356), Vector2(168, 456), Vector2(288, 512), Vector2(448, 502),
		Vector2(664, 68), Vector2(752, 58), Vector2(1088, 66), Vector2(1118, 168),
		Vector2(1112, 276), Vector2(1062, 506), Vector2(886, 518), Vector2(692, 522),
		Vector2(246, 368), Vector2(736, 244),
	]
	for pos in tree_positions:
		_spawn_pine_tree(pos)

	# 6. 溪畔青苔石块
	for pos in [Vector2(476, 244), Vector2(486, 476), Vector2(642, 314), Vector2(758, 198), Vector2(972, 482)]:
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
	cs.position = Vector2(float(GRID_COLS * TILE_SIZE) * 0.5 + 12.0, float(GRID_ROWS * TILE_SIZE) * 0.5)
	area.add_child(cs)
	area.body_entered.connect(func(body: Node2D) -> void:
		if body is Player:
			EventBus.area_changed.emit("松林溪谷 · 石拱桥", "西返悬崖 | 东行无缝抵月牙港镇")
	)
	add_child(area)


func _spawn_chest(id: String, data: ChestData, pos: Vector2) -> void:
	var chest := TREASURE_CHEST_SCENE.instantiate() as TreasureChest
	chest.chest_id = id
	chest.chest_data = data
	chest.position = pos
	entities_layer.add_child(chest)


func _spawn_enemy(data: EnemyData, pos: Vector2) -> void:
	var enemy := WOODLAND_ENEMY_SCENE.instantiate() as WoodlandEnemy
	enemy.enemy_data = data
	enemy.position = pos
	entities_layer.add_child(enemy)


func _spawn_ore_vein(id: String, pos: Vector2) -> void:
	var vein := ORE_VEIN_SCENE.instantiate() as OreVein
	vein.ore_id = id
	vein.position = pos
	entities_layer.add_child(vein)


func _build_ancient_grove_altar() -> void:
	var purified: bool = GameState.has_flag("boss_ancient_treant_defeated")

	# 1. 古林祭坛中央石台地砖（铺于 bridge_layer，不挡脚底）
	_altar_dais_sprite = Sprite2D.new()
	_altar_dais_sprite.texture = PixelArtBoss.get_ancient_altar_dais(purified)
	_altar_dais_sprite.position = Vector2(936, 172)
	bridge_layer.add_child(_altar_dais_sprite)

	# 2. 祭坛南入口强敌警示木牌（引导玩家主动步入试炼场，绝不误拦港镇主路）
	var warn_post := Sprite2D.new()
	warn_post.texture = PixelArtFactory.get_portal_signpost(false)
	warn_post.position = Vector2(842, 308)
	entities_layer.add_child(warn_post)
	var warn_lbl := Label.new()
	warn_lbl.text = "↑ 古林祭坛（强敌）"
	warn_lbl.add_theme_font_size_override("font_size", 8)
	warn_lbl.add_theme_color_override("font_color", Color("#ffb37a"))
	warn_lbl.add_theme_color_override("font_outline_color", Color(0.12, 0.08, 0.08, 0.94))
	warn_lbl.add_theme_constant_override("outline_size", 3)
	warn_lbl.position = Vector2(812, 276)
	entities_layer.add_child(warn_lbl)

	# 3. 祭坛北沿共鸣石柱（Boss 净化后激活，允许制作人随时按 E 唤醒残影试刀）
	var totem := StaticBody2D.new()
	totem.position = Vector2(936, 94)
	totem.collision_layer = 1
	totem.collision_mask = 0

	var t_shadow := Sprite2D.new()
	t_shadow.texture = PixelArtFactory.get_shadow_texture(36, 12)
	t_shadow.position = Vector2(0, 2)
	t_shadow.z_index = -1
	totem.add_child(t_shadow)

	_altar_totem_sprite = Sprite2D.new()
	_altar_totem_sprite.texture = PixelArtBoss.get_altar_totem(purified)
	_altar_totem_sprite.position = Vector2(0, -26)
	totem.add_child(_altar_totem_sprite)

	var t_col := CollisionShape2D.new()
	var t_shape := CircleShape2D.new()
	t_shape.radius = 12.0
	t_col.shape = t_shape
	t_col.position = Vector2(0, -4)
	totem.add_child(t_col)

	_altar_interactable = Interactable.new()
	_altar_interactable.prompt_text = "唤醒古林残影（重温树精 Boss 战）"
	_altar_interactable.enabled = purified
	var i_col := CollisionShape2D.new()
	var i_shape := CircleShape2D.new()
	i_shape.radius = 28.0
	i_col.shape = i_shape
	_altar_interactable.add_child(i_col)
	_altar_interactable.interacted.connect(_on_altar_totem_interacted)
	totem.add_child(_altar_interactable)
	entities_layer.add_child(totem)

	# 4. 首次未净化时默认驻守古林守卫 · 苍苔树精
	if not purified:
		_spawn_treant_boss(false)


func _spawn_treant_boss(is_rematch: bool) -> void:
	if _active_boss != null and is_instance_valid(_active_boss):
		return
	var boss := ANCIENT_TREANT_BOSS_SCENE.instantiate() as AncientTreantBoss
	boss.position = Vector2(936, 172)
	boss.is_trial_rematch = is_rematch
	boss.boss_purified.connect(_on_treant_boss_purified)
	entities_layer.add_child(boss)
	_active_boss = boss
	if _altar_interactable != null:
		_altar_interactable.enabled = false


func _on_treant_boss_purified() -> void:
	_active_boss = null
	if _altar_dais_sprite != null:
		_altar_dais_sprite.texture = PixelArtBoss.get_ancient_altar_dais(true)
	if _altar_totem_sprite != null:
		_altar_totem_sprite.texture = PixelArtBoss.get_altar_totem(true)
	if _altar_interactable != null:
		_altar_interactable.enabled = true


func _on_altar_totem_interacted(_interactor: Node) -> void:
	if _active_boss != null and is_instance_valid(_active_boss):
		return
	EventBus.dialogue_requested.emit({
		"speaker": "古林共鸣石柱",
		"portrait_id": "fisherman",
		"lines": [
			"青碧符文在古石间缓缓流淌。触碰石柱可再次唤醒「古林守卫 · 苍苔树精」的残影，检验你的神装与闪避身法。"
		],
		"choices": [
			{
				"label": "⚔ 唤醒古林残影（再次挑战苍苔树精）",
				"action": func() -> void:
					_spawn_treant_boss(true)
					EventBus.toast_requested.emit("古林残影已凝聚，苍苔树精再次苏醒！"),
			},
			{
				"label": "让祭坛保持宁静",
				"action": Callable(),
			},
		],
	})


func _on_bridge_crystal_activated(_switch_id: String) -> void:
	for sp in _drawbridge_tiles:
		sp.texture = PixelArtFactory.get_wooden_bridge_tile(true)
		sp.modulate = Color(1.4, 1.4, 1.2, 0.0)
		var tw := create_tween()
		tw.tween_property(sp, "modulate", Color.WHITE, 0.45)
	if _drawbridge_col_shape != null:
		_drawbridge_col_shape.set_deferred("disabled", true)


func _spawn_pine_tree(pos: Vector2) -> void:
	var body := StaticBody2D.new()
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0

	var shadow := Sprite2D.new()
	shadow.texture = PixelArtFactory.get_shadow_texture(42, 14)
	shadow.position = Vector2(0, 2)
	shadow.z_index = -1
	body.add_child(shadow)

	var spr := Sprite2D.new()
	spr.texture = PixelArtFactory.get_pine_tree()
	spr.position = Vector2(0, -34)
	body.add_child(spr)

	var cs := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 9.0
	cs.shape = shape
	cs.position = Vector2(0, -4)
	body.add_child(cs)
	entities_layer.add_child(body)


func _spawn_rock(pos: Vector2) -> void:
	var body := StaticBody2D.new()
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
