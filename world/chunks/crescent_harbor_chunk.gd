class_name CrescentHarborChunk
extends Node2D
## 乐高区块 3：「月牙港镇」（风格 B · 热闹烟火海港集镇，46x18 瓦片 = 1472x576）
## 西侧完全敞开无缝接松林溪谷；含中心石板喷泉广场、红炉铁匠铺（可推门进独立室内）、海风酒馆、
## 港湾民居与杂货摊、临海木栈码头、第 2 座风灵传送碑与 3 位浮空模式走动闲聊镇民

const HarborTerrace := preload("res://world/common/harbor_terrace.gd")
const IslandArt := preload("res://world/common/island_art.gd")
const TILE_SIZE: int = 32
const GRID_COLS: int = 46
const GRID_ROWS: int = 18
const COTTAGE_POS := Vector2(936, 174)
const COTTAGE_LAMP := COTTAGE_POS + Vector2(15, -27)  # 画布左上 (-62, -110) + 灯芯 (77, 83)

const DOOR_PORTAL_SCENE: PackedScene = preload("res://entities/props/door_portal.tscn")
const TOWN_NPC_SCENE: PackedScene = preload("res://entities/npcs/town_npc.tscn")
const ORE_VEIN_SCENE: PackedScene = preload("res://entities/props/ore_vein.tscn")
const TREASURE_CHEST_SCENE: PackedScene = preload("res://entities/props/treasure_chest.tscn")
const VISTA_STELE_SCENE: PackedScene = preload("res://entities/props/vista_stele.tscn")
const COMMON_HERB_CHEST_DATA: ChestData = preload("res://data/chests/common_herb_chest.tres")

@onready var ground_layer: Node2D = $GroundLayer
@onready var boundaries: StaticBody2D = $Boundaries
@onready var water_barriers: StaticBody2D = $WaterBarriers
@onready var entities_layer: Node2D = $Entities

var _fountain_sprite: Sprite2D = null
var _fountain_timer: float = 0.0
var _fountain_frame: int = 0
var _water_tiles: Array[Sprite2D] = []
var _water_timer: float = 0.0
var _water_frame: int = 0
var _boat_sprite: Sprite2D = null
var _boat_base_y: float = 0.0
var _smoke_timer: float = 0.0
var _chimney_pos: Vector2 = Vector2(462, 43)
var _time_acc: float = 0.0
var _night_glows: Array[Sprite2D] = []
var _hai_npc: TownNpc = null
var _glow_material: CanvasItemMaterial = null
var _glow_texture: Texture2D = null


func _ready() -> void:
	water_barriers.add_to_group("water_barrier")
	_glow_material = CanvasItemMaterial.new()
	_glow_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow_texture = _create_warm_glow_texture()

	_build_ground()
	_build_boundaries()
	_populate_town()
	_build_region_trigger()
	EventBus.time_of_day_changed.connect(_on_time_of_day_changed)
	_refresh_night_lights()


func _process(delta: float) -> void:
	_time_acc += delta

	# 喷泉 4 帧丝滑水花循环
	_fountain_timer += delta
	if _fountain_timer >= 0.17:
		_fountain_timer = 0.0
		_fountain_frame = (_fountain_frame + 1) % 4
		if _fountain_sprite != null:
			_fountain_sprite.texture = PixelArtTown.get_fountain_frame(_fountain_frame)

	# 港口水面波光循环
	_water_timer += delta
	if _water_timer >= 0.38:
		_water_timer = 0.0
		_water_frame = (_water_frame + 1) % 9
		for i in range(_water_tiles.size()):
			var tile := _water_tiles[i]
			tile.texture = IslandArt.sea(int(tile.position.x / TILE_SIZE) - 36, _water_frame + i)

	# 港湾小渔船随海浪轻晃
	if _boat_sprite != null:
		_boat_sprite.position.y = _boat_base_y + sin(_time_acc * 2.1) * 2.4

	# 红炉铁匠铺烟囱飘出暖烟与微星（完成支线后烟火更旺）
	_smoke_timer -= delta
	if _smoke_timer <= 0.0:
		var lit: bool = GameState.get_quest_stage("blacksmith_ore") == "completed"
		_smoke_timer = 0.42 if lit else 0.95
		_spawn_chimney_puff(lit)

	# 傍晚/星夜路灯与屋窗暖光呼吸闪烁
	if GameState.is_dusk_or_night():
		var base_a: float = 0.88 if GameState.time_of_day == "night" else 0.52
		for i in range(_night_glows.size()):
			var g := _night_glows[i]
			g.modulate.a = base_a + sin(_time_acc * 3.0 + float(i) * 1.1) * 0.08


func _build_ground() -> void:
	for row in range(GRID_ROWS):
		for col in range(GRID_COLS):
			var tile := Sprite2D.new()
			tile.centered = false
			tile.position = Vector2(col * TILE_SIZE, row * TILE_SIZE)

			if row >= 16 and col >= 23 and col <= 27:
				tile.texture = PixelArtTown.get_cobble_tile(col % 3)
				ground_layer.add_child(tile)
			elif _is_harbor_water(col, row):
				tile.texture = IslandArt.sea(col - 36, _water_tiles.size())
				ground_layer.add_child(tile)
				_water_tiles.append(tile)
			elif _is_pier_deck(col, row):
				tile.texture = PixelArtTown.get_pier_plank_tile()
				ground_layer.add_child(tile)
			elif _is_plaza_cobble(col, row):
				tile.texture = PixelArtTown.get_cobble_tile((col * 7 + row * 13) % 3)
				ground_layer.add_child(tile)
			elif _is_entry_dirt_road(col, row):
				tile.texture = PixelArtFactory.get_dirt_tile((col * 11 + row * 5) % 3)
				ground_layer.add_child(tile)
			else:
				var hv: int = (col * 17 + row * 29) % 9
				var variant: int = 2 if hv == 2 else (3 if hv == 7 else (1 if hv == 4 else 0))
				tile.texture = PixelArtFactory.get_grass_tile(variant)
				var shade: float = lerpf(0.91, 1.0, clampf(float(col) / 4.0, 0.0, 1.0))
				tile.modulate = Color(shade, 0.99, shade, 1.0)
				ground_layer.add_child(tile)


func _is_harbor_water(col: int, row: int) -> bool:
	if col >= 36 and (row <= 5 or row >= 13):
		return true
	if col >= 43:
		return true
	return false


func _is_pier_deck(col: int, row: int) -> bool:
	return col >= 30 and col <= 42 and row >= 6 and row <= 12


func _is_plaza_cobble(col: int, row: int) -> bool:
	# 北街东端接木栈道，沿北岸延长商街。
	if col >= 30 and col <= 35 and row >= 4 and row <= 5:
		return true
	if col >= 8 and col <= 29 and row >= 4 and row <= 15:
		return true
	if col >= 6 and col <= 8 and row >= 10 and row <= 14:
		return true
	return false


func _is_entry_dirt_road(col: int, row: int) -> bool:
	return col >= 0 and col <= 7 and row >= 11 and row <= 13


func _build_boundaries() -> void:
	var w: float = float(GRID_COLS * TILE_SIZE)
	var h: float = float(GRID_ROWS * TILE_SIZE)

	# 西侧无缝接松林溪谷，南侧 23..27 列接下街渔人巷。
	_add_rect_collider(boundaries, Vector2(w * 0.5, -8.0), Vector2(w + 32.0, 32.0))
	HarborTerrace.build(ground_layer, boundaries)
	_add_rect_collider(boundaries, Vector2(w + 16.0, h * 0.5), Vector2(32.0, h + 64.0))

	# 东港海水区阻挡（water_barrier：挡脚步但允许箭矢与视线越过海面）
	_add_rect_collider(water_barriers, Vector2(41.0 * TILE_SIZE, 3.0 * TILE_SIZE), Vector2(10.0 * TILE_SIZE, 6.0 * TILE_SIZE))
	_add_rect_collider(water_barriers, Vector2(41.0 * TILE_SIZE, 15.5 * TILE_SIZE), Vector2(10.0 * TILE_SIZE, 5.0 * TILE_SIZE))
	_add_rect_collider(water_barriers, Vector2(44.5 * TILE_SIZE, 9.5 * TILE_SIZE), Vector2(3.0 * TILE_SIZE, 7.0 * TILE_SIZE))


func _add_rect_collider(parent_body: StaticBody2D, center: Vector2, rect_size: Vector2) -> void:
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect_size
	cs.shape = shape
	cs.position = center
	parent_body.add_child(cs)


func _populate_town() -> void:
	# 1. 北广场核心地标：红炉铁匠铺（可推门进入独立室内！）
	_spawn_building(
		PixelArtTown.get_blacksmith_building(),
		Vector2(416, 174),
		Vector2(0, -68),
		Vector2(138, 48),
		Vector2(0, -24),
		"⚒ 红炉铁匠铺",
		Vector2i(15, 140), 140
	)
	var bs_door := DOOR_PORTAL_SCENE.instantiate() as DoorPortal
	bs_door.position = Vector2(444, 186)
	bs_door.target_scene_path = "res://world/interiors/blacksmith_interior.tscn"
	bs_door.target_spawn_id = "from_harbor"
	bs_door.door_prompt = "推门进入 · 红炉铁匠铺"
	bs_door.show_mat = true
	entities_layer.add_child(bs_door)

	# 2. 北东侧：海风酒馆（热闹氛围装饰 + 门前互动台词）
	_spawn_building(
		PixelArtTown.get_tavern_building(),
		Vector2(746, 174),
		Vector2(0, -64),
		Vector2(124, 46),
		Vector2(0, -23),
		"🍺 海风酒馆",
		Vector2i(19, 134), 120
	)
	_spawn_flavor_interactable(
		Vector2(746, 186),
		"敲门 · 海风酒馆",
		func() -> void:
			EventBus.dialogue_requested.emit({
				"speaker": "酒馆老板娘（门内喊话）",
				"portrait_id": "merchant",
				"lines": [
					"哎呀，小旅人！海风酒馆正在准备晚市烤海鱼，稍晚才开门呢。",
					"隔壁「红炉铁匠铺」的巴尔多大叔正为蓝晶矿发愁，你快去推门找他聊聊，他打造词条神装的手艺全岛一绝！"
				],
				"choices": [],
			})
	)

	# 3. 北街东端红瓦民居 + 广场南侧两座热闹杂货摊
	_spawn_building(
		PixelArtTown.get_cottage_building(0),
		COTTAGE_POS,
		Vector2(0, -52),
		Vector2(94, 38),
		Vector2(0, -19),
		"",
		Vector2i(19, 110), 95
	)
	_spawn_building(
		PixelArtTown.get_market_stall(0),
		Vector2(598, 492),
		Vector2(0, -24),
		Vector2(62, 22),
		Vector2(0, -11),
		"",
		Vector2i(8, 54), 60, 8
	)
	_spawn_building(
		PixelArtTown.get_market_stall(1),
		Vector2(686, 492),
		Vector2(0, -24),
		Vector2(62, 22),
		Vector2(0, -11),
		"",
		Vector2i(8, 54), 60, 8
	)

	# 4. 中心石板广场：海风喷泉（动态水花）
	var fountain := StaticBody2D.new()
	fountain.position = Vector2(586, 318)
	fountain.collision_layer = 1
	fountain.collision_mask = 0
	var f_shadow := Sprite2D.new()
	f_shadow.texture = PixelArtFactory.get_fountain_shadow_texture(54, 16)
	f_shadow.position = Vector2(1, 1)
	f_shadow.z_index = -1
	fountain.add_child(f_shadow)
	_fountain_sprite = Sprite2D.new()
	_fountain_sprite.texture = PixelArtTown.get_fountain_frame(0)
	_fountain_sprite.position = Vector2(0, -22)
	fountain.add_child(_fountain_sprite)
	var f_cs := CollisionShape2D.new()
	var f_shape := CircleShape2D.new()
	f_shape.radius = 22.0
	f_cs.shape = f_shape
	f_cs.position = Vector2(0, -4)
	fountain.add_child(f_cs)
	entities_layer.add_child(fountain)

	# 5. 港口暖光路灯、建筑夜景暖窗光晕、海边观海长椅、停泊渔船
	for lamp_pos in [Vector2(314, 240), Vector2(538, 214), Vector2(852, 214), Vector2(968, 250), Vector2(968, 376)]:
		_spawn_lamp(lamp_pos)

	for win_pos in [Vector2(385, 139), Vector2(444, 152), Vector2(709, 140), Vector2(784, 140), COTTAGE_LAMP]:
		_spawn_night_glow_at(win_pos, 1.35)

	_spawn_building(PixelArtTown.get_cottage_building(1), Vector2(1080, 174),
		Vector2(0, -52), Vector2(94, 38), Vector2(0, -19), "潮汐旅舍", Vector2i(19, 110), 95)
	_spawn_night_glow_at(Vector2(1095, 147), 1.35)
	_spawn_lamp(Vector2(1346, 384))
	_spawn_bench(Vector2(1216, 356))
	_boat_sprite = Sprite2D.new()
	_boat_sprite.texture = PixelArtTown.get_harbor_boat()
	_boat_sprite.position = Vector2(1300, 138)
	_boat_base_y = 138.0
	entities_layer.add_child(_boat_sprite)

	# 6. 东侧木栈码头：第 2 座风灵传送碑（点亮后可与风鸣悬崖等区域双向快速传送）
	var harbor_vista := VISTA_STELE_SCENE.instantiate() as VistaStele
	harbor_vista.vista_id = "crescent_harbor"
	harbor_vista.stele_title = "月牙港镇 · 东码头"
	harbor_vista.area_title = "月牙港镇 · 上街广场"
	harbor_vista.area_subtitle = "推门进红炉铁匠铺 | 东端码头风灵传送碑"
	harbor_vista.position = to_local(GameState.WIND_STELE_DEFAULTS["crescent_harbor"].spawn_pos) - harbor_vista.arrival_offset
	entities_layer.add_child(harbor_vista)

	# 7. 镇口可开采蓝晶矿簇 ×2 + 广场角落草药补给箱（确保一趟就能造齐三大神装）
	_spawn_ore_vein("harbor_outskirt_ore_01", Vector2(138, 256))
	_spawn_ore_vein("harbor_outskirt_ore_02", Vector2(182, 488))
	var supply_chest := TREASURE_CHEST_SCENE.instantiate() as TreasureChest
	supply_chest.chest_id = "harbor_plaza_herbs"
	supply_chest.chest_data = COMMON_HERB_CHEST_DATA
	supply_chest.position = Vector2(912, 486)
	entities_layer.add_child(supply_chest)

	# 8. 西侧入镇绿篱松树与海港石块
	for pos in [Vector2(72, 118), Vector2(174, 108), Vector2(84, 514), Vector2(218, 536), Vector2(968, 516)]:
		_spawn_pine_tree(pos)

	# 9. 三位热闹烟火镇民（全员 MOTION_MODE_FLOATING + 走动闲逛 + 立绘对话）
	var signpost := Sprite2D.new()
	signpost.texture = PixelArtFactory.get_portal_signpost()
	signpost.position = Vector2(702, 532)
	entities_layer.add_child(signpost)
	var label := Label.new()
	label.text = "↓ 渔人巷"
	label.position = Vector2(-29, -29)
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_constant_override("outline_size", 3)
	signpost.add_child(label)
	_spawn_town_npcs()


func _spawn_town_npcs() -> void:
	# 镇民 1：杂货摊大婶玛尔塔
	var marta := TOWN_NPC_SCENE.instantiate() as TownNpc
	marta.npc_id = "merchant"
	marta.portrait_id = "merchant"
	marta.display_name = "玛尔塔大婶"
	marta.position = Vector2(602, 518)
	marta.patrol_offsets = [Vector2(0, 0), Vector2(56, 0)]
	marta.set_talk_handler(func(_n: TownNpc) -> void:
		var stage := GameState.get_quest_stage("blacksmith_ore")
		var herb_cnt: int = GameState.get_item_count("pine_herb")
		var pot_cnt: int = GameState.get_item_count("healing_potion")
		var lines: Array = []
		if stage == "completed":
			lines = [
				"听见红炉铁匠铺里当当当的打铁声了吗？巴尔多那老头精神头全回来了！",
				"听说松林溪谷东北边的古林祭坛最近有大树精苏醒了——出门试刀前，记得在我这儿调配几瓶「松露回春药剂」，按 F 就能慢走喝药保命呀！"
			]
		else:
			lines = [
				"欢迎来到月牙港镇呀，穿红斗篷的年轻旅人！集市今天可热闹了，北边那间冒红瓦烟囱的就是巴尔多的「红炉铁匠铺」。",
				"我这杂货摊也帮旅人用松林草药熬「松露回春药剂」（当前药剂：%d 瓶），需要补给尽管开口！" % pot_cnt
			]
		EventBus.dialogue_requested.emit({
			"speaker": "杂货摊 · 玛尔塔大婶",
			"portrait_id": "merchant",
			"lines": lines,
			"choices": [
				{
					"label": "🧪 用松林草药调配回春药剂（1 株草药 → 2 瓶，当前草药:%d）" % herb_cnt,
					"action": func() -> void:
						if GameState.consume_item("pine_herb", 1):
							GameState.add_item_by_id("healing_potion", 2, false)
							EventBus.toast_requested.emit("玛尔塔大婶为你熬好了 松露回春药剂 ×2！")
						else:
							EventBus.toast_requested.emit("身上的松林草药不够啦（挥剑割草丛或开草药箱可获得）"),
				},
				{
					"label": "💧 旅途救急补药（药剂不足 2 瓶时免费补至 2 瓶）",
					"action": func() -> void:
						var cur: int = GameState.get_item_count("healing_potion")
						if cur < 2:
							var need: int = 2 - cur
							GameState.add_item_by_id("healing_potion", need, false)
							EventBus.toast_requested.emit("玛尔塔大婶免费塞给你 %d 瓶救急药剂：「打树精可别空着药囊呀！」" % need)
						else:
							EventBus.toast_requested.emit("你的药囊里还有 %d 瓶松露回春药剂，够应付一阵啦！" % cur),
				},
				{
					"label": "再逛逛集市",
					"action": Callable(),
				},
			],
		})
	)
	entities_layer.add_child(marta)

	# 镇民 2：海港老渔夫阿海伯
	var hai := TOWN_NPC_SCENE.instantiate() as TownNpc
	hai.npc_id = "fisherman"
	hai.portrait_id = "fisherman"
	hai.display_name = "老渔夫阿海伯"
	hai.position = Vector2(1012, 298)
	hai.patrol_offsets = [Vector2(0, 0), Vector2(76, 18), Vector2(24, 54)]
	hai.set_talk_handler(_talk_to_hai)
	entities_layer.add_child(hai)
	_hai_npc = hai
	_update_hai_marker()
	EventBus.inventory_changed.connect(_on_inventory_changed_for_hai)
	EventBus.quest_updated.connect(_on_quest_updated_for_hai)

	# 镇民 3：广场见习水手小洛
	var luo := TOWN_NPC_SCENE.instantiate() as TownNpc
	luo.npc_id = "sailor"
	luo.portrait_id = "sailor"
	luo.display_name = "见习水手小洛"
	luo.position = Vector2(502, 356)
	luo.patrol_offsets = [Vector2(0, 0), Vector2(0, -76), Vector2(158, -76), Vector2(158, 0)]
	luo.set_talk_handler(func(_n: TownNpc) -> void:
		EventBus.dialogue_requested.emit({
			"speaker": "见习水手 · 小洛",
			"portrait_id": "sailor",
			"lines": [
				"哇！你的红斗篷在风里飘起来也太帅了吧！你是从风鸣悬崖那边一路杀过来的吗？",
				"小声告诉你：西边进镇路旁和溪谷石拱桥附近有发蓝光的「蓝晶矿簇」，挥剑砍两三下就能采出蓝晶矿，拿去红炉铁匠铺超抢手！"
			],
			"choices": [],
		})
	)
	entities_layer.add_child(luo)


func _on_inventory_changed_for_hai(_inventory: Dictionary) -> void:
	_update_hai_marker()


func _on_quest_updated_for_hai(quest_id: String, _stage: String) -> void:
	if quest_id == "fisherman_watch":
		_update_hai_marker()


func _update_hai_marker() -> void:
	if not is_instance_valid(_hai_npc):
		return
	var hai := _hai_npc
	var stage := GameState.get_quest_stage("fisherman_watch")
	if stage == "completed":
		hai.set_overhead_marker("")
	elif GameState.get_item_count("ah_hai_pocketwatch") > 0:
		hai.set_overhead_marker("?", Color("#88ffdb"))
	else:
		hai.set_overhead_marker("!" if stage == "not_started" else "…")


func _talk_to_hai(_npc: TownNpc) -> void:
	var stage := GameState.get_quest_stage("fisherman_watch")
	var lines: Array = []
	if stage == "completed":
		lines = ["你听，滴答、滴答……它又走起来了。夜里去断桥看看吧，海那边的白石神殿会发光。"]
	elif GameState.consume_item("ah_hai_pocketwatch", 1):
		GameState.set_quest_stage("fisherman_watch", "completed")
		GameState.add_item_by_id("tidal_glow_crystal", 2)
		GameState.add_item_by_id("healing_potion", 2)
		lines = [
			"这尾小鱼……是我闺女刻的！上回在古船边收网，它就从衣袋里滑了出去。多谢你啊，旅人。",
			"收下潮汐荧光晶 ×2 和回春药剂 ×2。再去西崖洞里采些晶石，红炉铁匠铺就能给你打把沧澜断潮剑！"
		]
	elif stage == "not_started":
		GameState.set_quest_stage("fisherman_watch", "in_progress")
		lines = ["我在南边浅海湾收网时弄丢了怀表。那是闺女送我的，上面刻着小鱼。", "从集市南口下石阶，沿东滩走到那艘百年古船，帮我在船头找找吧。"]
	else:
		lines = ["怀表大概卡在古船船头的礁石里。留神潮水里那些背着螺壳的小家伙！"]
	EventBus.dialogue_requested.emit({"speaker": "老渔夫 · 阿海伯", "portrait_id": "fisherman", "lines": lines, "choices": []})


func _build_region_trigger() -> void:
	var area := Area2D.new()
	area.collision_layer = 0
	area.collision_mask = 2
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
			EventBus.area_changed.emit("月牙港镇 · 上街广场", "推门进红炉铁匠铺 | 东端码头风灵传送碑")
	)
	add_child(area)


func _spawn_building(
	tex: Texture2D, pos: Vector2, spr_offset: Vector2, col_size: Vector2, col_offset: Vector2,
	sign_text: String, wall_start: Vector2i, wall_width: int, shadow_height: int = 10
) -> void:
	var body := StaticBody2D.new()
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0

	var shadow := Sprite2D.new()
	# wall_start 是图中墙基末行的首个实像素。左上角定位，避免奇数宽度产生半像素偏移。
	shadow.centered = false
	shadow.texture = PixelArtFactory.get_building_shadow_texture(wall_width, shadow_height)
	var wall_left := spr_offset - tex.get_size() * 0.5 + Vector2(wall_start)
	shadow.position = wall_left + Vector2(0, 1 - shadow_height * 0.5)
	shadow.z_index = -1
	body.add_child(shadow)

	var spr := Sprite2D.new()
	spr.texture = tex
	spr.position = spr_offset
	body.add_child(spr)

	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = col_size
	cs.shape = shape
	cs.position = col_offset
	body.add_child(cs)

	if not sign_text.is_empty():
		var lbl := Label.new()
		lbl.text = sign_text
		lbl.add_theme_font_size_override("font_size", 9)
		lbl.add_theme_color_override("font_color", Color("#ffe9a3"))
		lbl.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.08, 0.94))
		lbl.add_theme_constant_override("outline_size", 3)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.position = Vector2(-52, spr_offset.y - tex.get_height() * 0.5 - 12)
		lbl.custom_minimum_size = Vector2(104, 16)
		body.add_child(lbl)

	entities_layer.add_child(body)


func _spawn_flavor_interactable(pos: Vector2, prompt: String, callback: Callable) -> void:
	var inter := Interactable.new()
	inter.position = pos
	inter.prompt_text = prompt
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(36, 26)
	cs.shape = rect
	inter.add_child(cs)
	inter.interacted.connect(func(_who: Node) -> void: callback.call())
	entities_layer.add_child(inter)


func _spawn_lamp(pos: Vector2) -> void:
	var body := StaticBody2D.new()
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var spr := Sprite2D.new()
	spr.texture = PixelArtTown.get_lamp_post()
	spr.position = Vector2(0, -24)
	body.add_child(spr)
	var halo := Sprite2D.new()
	halo.texture = _glow_texture
	halo.material = _glow_material
	halo.position = Vector2(0, -38)
	halo.scale = Vector2(1.45, 1.45)
	halo.z_index = 4
	body.add_child(halo)
	_night_glows.append(halo)
	var cs := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 5.0
	cs.shape = shape
	cs.position = Vector2(0, -2)
	body.add_child(cs)
	entities_layer.add_child(body)


func _spawn_night_glow_at(pos: Vector2, glow_scale: float) -> void:
	var halo := Sprite2D.new()
	halo.texture = _glow_texture
	halo.material = _glow_material
	halo.position = pos
	halo.scale = Vector2(glow_scale, glow_scale)
	halo.z_index = 4
	entities_layer.add_child(halo)
	_night_glows.append(halo)


func _create_warm_glow_texture() -> Texture2D:
	var size := 48
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(24.0, 24.0)
	for y in range(size):
		for x in range(size):
			var d: float = (Vector2(x + 0.5, y + 0.5) - c).length() / 24.0
			if d < 1.0:
				var falloff: float = pow(1.0 - d, 2.0) * 0.58
				img.set_pixel(x, y, Color(1.0, 0.78, 0.36, falloff))
	return ImageTexture.create_from_image(img)


func _on_time_of_day_changed(_period_id: String, _period_label: String) -> void:
	_refresh_night_lights()


func _refresh_night_lights() -> void:
	var show_glow: bool = GameState.is_dusk_or_night()
	var a: float = 0.88 if GameState.time_of_day == "night" else (0.52 if GameState.time_of_day == "dusk" else 0.0)
	for g in _night_glows:
		g.visible = show_glow
		g.modulate.a = a


func _spawn_bench(pos: Vector2) -> void:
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
	inter.prompt_text = "观海长椅 · 小憩切换昼夜"
	var ics := CollisionShape2D.new()
	var ish := CircleShape2D.new()
	ish.radius = 28.0
	ics.shape = ish
	inter.add_child(ics)
	inter.interacted.connect(func(_who: Node) -> void:
		GameState.open_bench_rest_dialogue("东码头观海长椅")
	)
	body.add_child(inter)
	entities_layer.add_child(body)


func _spawn_ore_vein(id: String, pos: Vector2) -> void:
	var vein := ORE_VEIN_SCENE.instantiate() as OreVein
	vein.ore_id = id
	vein.position = pos
	entities_layer.add_child(vein)


func _spawn_pine_tree(pos: Vector2) -> void:
	var body := StaticBody2D.new()
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var shadow := Sprite2D.new()
	shadow.texture = PixelArtFactory.get_pine_shadow_texture()
	shadow.position = Vector2(0, -1)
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


func _spawn_chimney_puff(is_lit: bool) -> void:
	var puff := ColorRect.new()
	puff.size = Vector2(6, 6) if is_lit else Vector2(4, 4)
	puff.color = Color(1.0, 0.85, 0.65, 0.55) if is_lit else Color(0.88, 0.88, 0.90, 0.35)
	puff.position = _chimney_pos + Vector2(randf_range(-4.0, 4.0), 0.0)
	puff.z_index = 12
	entities_layer.add_child(puff)
	var tw := puff.create_tween().set_parallel(true)
	tw.tween_property(puff, "position", puff.position + Vector2(randf_range(10.0, 22.0), -28.0), 1.4)
	tw.tween_property(puff, "modulate:a", 0.0, 1.4)
	tw.chain().tween_callback(puff.queue_free)
