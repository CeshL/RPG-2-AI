class_name BlacksmithInterior
extends Node2D
## 独立室内场景：「红炉铁匠铺」（走 SceneTransition 淡入淡出进出，空间比例与氛围独立于室外大世界）
## 内含：大胡子铁匠巴尔多（三段式寻矿任务状态机 + 128x160 透明底破框立绘分支对话）、动态红炉火光、红炉铁砧快捷打造与出门地毯

const TILE_SIZE: int = 32
const ROOM_COLS: int = 16
const ROOM_ROWS: int = 11
const ROOM_ORIGIN: Vector2 = Vector2(64, 4)

const TOWN_NPC_SCENE: PackedScene = preload("res://entities/npcs/town_npc.tscn")
const DOOR_PORTAL_SCENE: PackedScene = preload("res://entities/props/door_portal.tscn")

@onready var room_floor: Node2D = $RoomFloor
@onready var room_walls: StaticBody2D = $RoomWalls
@onready var entities_layer: Node2D = $Entities
@onready var player: Player = $Entities/Player
@onready var camera: FollowCamera = $FollowCamera
@onready var effects_layer: Node2D = $EffectsLayer

var _furnace_sprite: Sprite2D = null
var _furnace_glow: ColorRect = null
var _blacksmith_npc: TownNpc = null
var _anvil_interactable: Interactable = null
var _fire_timer: float = 0.0
var _fire_frame: int = 0
var _ember_timer: float = 0.0


func _ready() -> void:
	_build_room_geometry()
	_populate_interior()

	if GameState.has_custom_spawn_pos:
		player.global_position = GameState.consume_custom_spawn_pos()
	else:
		player.global_position = ROOM_ORIGIN + Vector2(ROOM_COLS * TILE_SIZE * 0.5, ROOM_ROWS * TILE_SIZE - 58.0)
	player.facing_dir = Vector2.UP
	player.facing_cardinal = "up"
	GameState.next_spawn_id = "default"

	camera.set_target(player)
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = 640
	camera.limit_bottom = 360
	camera.global_position = Vector2(320, 180)
	camera.reset_smoothing()

	EventBus.floating_text_requested.connect(_on_floating_text_requested)
	EventBus.quest_updated.connect(_on_quest_or_inventory_changed)
	EventBus.inventory_changed.connect(_on_inventory_changed)
	_refresh_furnace_and_markers()

	EventBus.area_changed.emit("红炉铁匠铺 · 室内工坊", "与铁匠巴尔多交谈 | 按 E 推门回月牙港镇")
	if not GameState.pending_toast_message.is_empty():
		var msg := GameState.pending_toast_message
		GameState.pending_toast_message = ""
		EventBus.toast_requested.emit(msg)


func _process(delta: float) -> void:
	var lit: bool = GameState.get_quest_stage("blacksmith_ore") == "completed"
	_fire_timer += delta
	if _fire_timer >= (0.24 if lit else 0.55):
		_fire_timer = 0.0
		_fire_frame = (_fire_frame + 1) % 2
		if _furnace_sprite != null:
			_furnace_sprite.texture = PixelArtTown.get_red_furnace_frame(lit, _fire_frame)
		if _furnace_glow != null:
			_furnace_glow.color.a = (0.16 if _fire_frame == 0 else 0.11) if lit else 0.04

	if lit:
		_ember_timer -= delta
		if _ember_timer <= 0.0:
			_ember_timer = 0.28
			_spawn_forge_ember()


func _build_room_geometry() -> void:
	# 室内外深暖背景底板
	var bg := ColorRect.new()
	bg.position = Vector2(-64, -64)
	bg.size = Vector2(768, 488)
	bg.color = Color("#171214")
	room_floor.add_child(bg)

	for row in range(ROOM_ROWS):
		for col in range(ROOM_COLS):
			var tile := Sprite2D.new()
			tile.centered = false
			tile.position = ROOM_ORIGIN + Vector2(col * TILE_SIZE, row * TILE_SIZE)
			if row <= 1:
				tile.texture = PixelArtTown.get_interior_wall_tile()
			else:
				tile.texture = PixelArtTown.get_interior_floor_tile((col + row) % 2)
			room_floor.add_child(tile)

	# 铺在屋子中央的温暖红金织毯
	var rug := ColorRect.new()
	rug.position = ROOM_ORIGIN + Vector2(168, 176)
	rug.size = Vector2(176, 86)
	rug.color = Color("#6e302a")
	room_floor.add_child(rug)
	var rug_in := ColorRect.new()
	rug_in.position = ROOM_ORIGIN + Vector2(176, 184)
	rug_in.size = Vector2(160, 70)
	rug_in.color = Color("#8f3f33")
	room_floor.add_child(rug_in)

	# 柔和暖炉地光
	_furnace_glow = ColorRect.new()
	_furnace_glow.position = ROOM_ORIGIN + Vector2(160, 64)
	_furnace_glow.size = Vector2(192, 130)
	_furnace_glow.color = Color(1.0, 0.56, 0.22, 0.06)
	_furnace_glow.z_index = -5
	room_floor.add_child(_furnace_glow)

	# 四周房间物理墙壁
	var w: float = float(ROOM_COLS * TILE_SIZE)
	var h: float = float(ROOM_ROWS * TILE_SIZE)
	_add_wall(ROOM_ORIGIN + Vector2(w * 0.5, 48.0), Vector2(w + 32.0, 96.0))
	_add_wall(ROOM_ORIGIN + Vector2(w * 0.5, h + 10.0), Vector2(w + 32.0, 28.0))
	_add_wall(ROOM_ORIGIN + Vector2(-10.0, h * 0.5), Vector2(28.0, h + 32.0))
	_add_wall(ROOM_ORIGIN + Vector2(w + 10.0, h * 0.5), Vector2(28.0, h + 32.0))


func _add_wall(center: Vector2, rect_size: Vector2) -> void:
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect_size
	cs.shape = shape
	cs.position = center
	room_walls.add_child(cs)


func _populate_interior() -> void:
	# 1. 北墙中央红炉壁炉
	var furnace_body := StaticBody2D.new()
	furnace_body.position = ROOM_ORIGIN + Vector2(256, 108)
	furnace_body.collision_layer = 1
	furnace_body.collision_mask = 0
	_furnace_sprite = Sprite2D.new()
	_furnace_sprite.texture = PixelArtTown.get_red_furnace_frame(false, 0)
	_furnace_sprite.position = Vector2(0, -30)
	furnace_body.add_child(_furnace_sprite)
	var f_cs := CollisionShape2D.new()
	var f_rect := RectangleShape2D.new()
	f_rect.size = Vector2(68, 28)
	f_cs.shape = f_rect
	f_cs.position = Vector2(0, -10)
	furnace_body.add_child(f_cs)
	entities_layer.add_child(furnace_body)

	# 2. 左右武器展示架
	for rack_x in [116.0, 396.0]:
		var rack := StaticBody2D.new()
		rack.position = ROOM_ORIGIN + Vector2(rack_x, 114)
		rack.collision_layer = 1
		rack.collision_mask = 0
		var rspr := Sprite2D.new()
		rspr.texture = PixelArtTown.get_weapon_rack_texture()
		rspr.position = Vector2(0, -20)
		rack.add_child(rspr)
		var rcs := CollisionShape2D.new()
		var rsh := RectangleShape2D.new()
		rsh.size = Vector2(52, 18)
		rcs.shape = rsh
		rcs.position = Vector2(0, -6)
		rack.add_child(rcs)
		entities_layer.add_child(rack)

	# 3. 铁砧工作台（任务完成后按 E 一键直达打造台！）
	var anvil := StaticBody2D.new()
	anvil.position = ROOM_ORIGIN + Vector2(328, 178)
	anvil.collision_layer = 1
	anvil.collision_mask = 0
	var a_shadow := Sprite2D.new()
	a_shadow.texture = PixelArtFactory.get_shadow_texture(36, 12)
	a_shadow.position = Vector2(0, 3)
	a_shadow.z_index = -1
	anvil.add_child(a_shadow)
	var a_spr := Sprite2D.new()
	a_spr.texture = PixelArtTown.get_anvil_texture()
	a_spr.position = Vector2(0, -14)
	anvil.add_child(a_spr)
	var a_cs := CollisionShape2D.new()
	var a_sh := RectangleShape2D.new()
	a_sh.size = Vector2(34, 18)
	a_cs.shape = a_sh
	a_cs.position = Vector2(0, -6)
	anvil.add_child(a_cs)
	_anvil_interactable = Interactable.new()
	_anvil_interactable.prompt_text = "红炉铁砧 · 打开打造台"
	var ai_cs := CollisionShape2D.new()
	var ai_sh := CircleShape2D.new()
	ai_sh.radius = 28.0
	ai_cs.shape = ai_sh
	_anvil_interactable.add_child(ai_cs)
	_anvil_interactable.interacted.connect(_on_anvil_interacted)
	anvil.add_child(_anvil_interactable)
	entities_layer.add_child(anvil)

	# 4. 大胡子铁匠「巴尔多」（三段式支线任务与打造核心 NPC）
	_blacksmith_npc = TOWN_NPC_SCENE.instantiate() as TownNpc
	_blacksmith_npc.npc_id = "blacksmith"
	_blacksmith_npc.portrait_id = "blacksmith"
	_blacksmith_npc.display_name = "铁匠巴尔多"
	_blacksmith_npc.prompt_prefix = "对话 / 锻造"
	_blacksmith_npc.position = ROOM_ORIGIN + Vector2(248, 168)
	_blacksmith_npc.set_talk_handler(_on_blacksmith_talked)
	entities_layer.add_child(_blacksmith_npc)

	# 5. 南侧推门返回月牙港镇（落在铁匠铺门前石阶 harbor_blacksmith_door）
	var exit_door := DOOR_PORTAL_SCENE.instantiate() as DoorPortal
	exit_door.position = ROOM_ORIGIN + Vector2(ROOM_COLS * TILE_SIZE * 0.5, ROOM_ROWS * TILE_SIZE - 16.0)
	exit_door.target_scene_path = "res://world/island_overworld.tscn"
	exit_door.target_spawn_id = "harbor_blacksmith_door"
	exit_door.door_prompt = "推门离开 · 返回月牙港镇"
	exit_door.show_mat = true
	entities_layer.add_child(exit_door)


func _on_anvil_interacted(_who: Node) -> void:
	if GameState.get_quest_stage("blacksmith_ore") != "completed":
		EventBus.toast_requested.emit("红炉还没燃旺！先和旁边的铁匠巴尔多聊聊重燃炉火吧。")
		return
	EventBus.forge_opened.emit(GameState.get_forge_recipes())


func _on_blacksmith_talked(_npc: TownNpc) -> void:
	var stage: String = GameState.get_quest_stage("blacksmith_ore")
	var ore_count: int = GameState.get_item_count("blue_crystal_ore")

	match stage:
		"not_started":
			var choices: Array = []
			if ore_count >= 3:
				choices.append({
					"label": "我包里正好有 3 块蓝晶矿，这就交给你！（立刻完成）",
					"action": _complete_ore_quest,
				})
			choices.append({
				"label": "没问题，我去帮你找 3 块松林蓝晶矿！",
				"action": _accept_ore_quest,
			})
			choices.append({
				"label": "我先在铺子里四处转转",
				"action": _noop,
			})
			EventBus.dialogue_requested.emit({
				"speaker": "红炉铁匠 · 巴尔多",
				"portrait_id": "blacksmith",
				"lines": [
					{
						"text": "哈哈哈！好久没见到穿着红斗篷、眼神这么亮堂的旅人推门进来了！我是月牙港镇的铁匠巴尔多。",
						"expression": "laugh",
					},
					{
						"text": "本来想给你露一手锻造三大词条神装的绝活——可你也瞧见了，这口红炉缺了「松林蓝晶矿」，火苗都快闷灭了。",
						"expression": "worried",
					},
					"帮老头子带 3 块松林蓝晶矿回来重燃红炉吧！镇口路边和松林溪谷石拱桥边就有发光蓝晶矿簇，挥剑砍几下就能开采。",
				],
				"choices": choices,
			})

		"in_progress":
			if ore_count >= 3:
				EventBus.dialogue_requested.emit({
					"speaker": "红炉铁匠 · 巴尔多",
					"portrait_id": "blacksmith",
					"lines": [
						{
							"text": "嚯！你背包里蓝光直闪——带够 3 块松林蓝晶矿啦！",
							"expression": "surprised",
						},
						{
							"text": "快倒进炉膛里，让老头子给你瞧瞧什么叫月牙港镇第一红炉！",
							"expression": "laugh",
						},
					],
					"choices": [
						{
							"label": "⚒ 交付 3 块蓝晶矿，重燃红炉！",
							"action": _complete_ore_quest,
						},
						{
							"label": "先留着，稍后再来",
							"action": _noop,
						},
					],
				})
			else:
				var need: int = maxi(1, 3 - ore_count)
				EventBus.dialogue_requested.emit({
					"speaker": "红炉铁匠 · 巴尔多",
					"portrait_id": "blacksmith",
					"lines": [
						{
							"text": "嗯，现在包里有 %d 块松林蓝晶矿，还差 %d 块就能让红炉轰地烧起来啦。" % [ore_count, need],
							"expression": "worried",
						},
						"出镇往西走，镇口树旁和松林溪谷的蓝光晶簇都可以直接挥剑开采，宝箱里也能翻到不少！",
					],
					"choices": [
						{
							"label": "好，我这就去采矿！",
							"action": _noop,
						},
					],
				})

		_:
			# 任务已完成：常驻锻造台入口 + 世界观闲聊分支
			EventBus.dialogue_requested.emit({
				"speaker": "红炉铁匠 · 巴尔多",
				"portrait_id": "blacksmith",
				"lines": [
					{
						"text": "呼——听听这熊熊炉火的咆哮声！说吧小旅人，今天想打造哪一件手感质变神装？",
						"expression": "laugh",
					},
				],
				"choices": [
					{
						"label": "⚒ 打开红炉打造台（蓄力风刃 / 三连弓 / 疾风斗篷）",
						"action": _open_forge_ui,
					},
					{
						"label": "聊聊松林深处和神殿的近况",
						"action": _show_lore_dialogue,
					},
					{
						"label": "下次再来",
						"action": _noop,
					},
				],
			})


func _noop() -> void:
	pass


func _accept_ore_quest() -> void:
	GameState.set_quest_stage("blacksmith_ore", "in_progress")
	EventBus.toast_requested.emit("已接取支线【重燃红炉】：收集 3 块松林蓝晶矿")


func _open_forge_ui() -> void:
	EventBus.forge_opened.emit(GameState.get_forge_recipes())


func _show_lore_dialogue() -> void:
	EventBus.dialogue_requested.emit({
		"speaker": "红炉铁匠 · 巴尔多",
		"portrait_id": "blacksmith",
		"lines": [
			{
				"text": "前两天采药回来的镇民说，松林溪谷深处的古老树精守护者也被星陨神殿的共鸣吵醒了。",
				"expression": "serious",
			},
			"等你在我这儿把「风鸣裂空剑」「潮汐三连猎弓」和「疾风滑步斗篷」全打造齐，按 Tab 穿满身，再去和大家伙过过招才叫痛快！",
		],
		"choices": [],
	})


func _complete_ore_quest() -> void:
	var was_first_meet: bool = GameState.get_quest_stage("blacksmith_ore") == "not_started"
	if not GameState.consume_item("blue_crystal_ore", 3):
		return
	GameState.set_quest_stage("blacksmith_ore", "completed")
	# 豪爽铁匠开炉谢礼：回赠 4 块精炼蓝晶矿 + 2 棵松林草药，方便制作人畅快打齐三件神装！
	GameState.add_item_by_id("blue_crystal_ore", 4)
	GameState.add_item_by_id("pine_herb", 2)
	EventBus.camera_shake_requested.emit(4.2, 0.28, Vector2.UP)
	EventBus.floating_text_requested.emit(ROOM_ORIGIN + Vector2(256, 74), "红炉重燃!", Color("#ffae42"), true)
	EventBus.toast_requested.emit("支线【重燃红炉】完成！巴尔多赠你开炉谢礼：蓝晶矿 ×4、松林草药 ×2")
	_refresh_furnace_and_markers()

	var complete_lines: Array = []
	if was_first_meet:
		complete_lines.append({
			"text": "嚯——！？你包里居然早就备齐 3 块松林蓝晶矿啦，小旅人可真有两下子！",
			"expression": "surprised",
		})
	complete_lines.append({
		"text": "轰——！！哈哈哈，对味了，就是这股滚烫的蓝晶烈火！",
		"expression": "laugh",
	})
	complete_lines.append(
		"老头子绝不白占你便宜！炉底刚淬出的 4 块精炼蓝晶矿和 2 棵压箱底草药你收好，现在就上铁砧把三大神装打出来试试手吧！"
	)

	EventBus.dialogue_requested.emit({
		"speaker": "红炉铁匠 · 巴尔多",
		"portrait_id": "blacksmith",
		"lines": complete_lines,
		"choices": [
			{
				"label": "⚒ 立刻打开红炉打造台！",
				"action": _open_forge_ui,
			},
			{
				"label": "谢啦大叔，我稍后打造",
				"action": _noop,
			},
		],
	})


func _on_quest_or_inventory_changed(_a: Variant = null, _b: Variant = null) -> void:
	_refresh_furnace_and_markers()


func _on_inventory_changed(_inv: Dictionary) -> void:
	_refresh_furnace_and_markers()


func _refresh_furnace_and_markers() -> void:
	var stage: String = GameState.get_quest_stage("blacksmith_ore")
	var lit: bool = stage == "completed"
	if _furnace_sprite != null:
		_furnace_sprite.texture = PixelArtTown.get_red_furnace_frame(lit, _fire_frame)
	if _blacksmith_npc != null:
		if stage == "not_started":
			_blacksmith_npc.set_overhead_marker("!", Color("#ffe066"))
		elif stage == "in_progress":
			if GameState.get_item_count("blue_crystal_ore") >= 3:
				_blacksmith_npc.set_overhead_marker("?", Color("#7ef5ff"))
			else:
				_blacksmith_npc.set_overhead_marker("…", Color("#b8c4d0"))
		else:
			_blacksmith_npc.set_overhead_marker("⚒", Color("#ffae42"))
	if _anvil_interactable != null:
		_anvil_interactable.prompt_text = "红炉铁砧 · 打造词条装备" if lit else "红炉铁砧（需先重燃炉火）"


func _spawn_forge_ember() -> void:
	var p := ColorRect.new()
	p.size = Vector2(2, 2)
	p.color = Color("#ffdf78") if (randi() % 2 == 0) else Color("#ff7e36")
	p.position = ROOM_ORIGIN + Vector2(256 + randf_range(-16.0, 16.0), 96.0)
	effects_layer.add_child(p)
	var tw := p.create_tween().set_parallel(true)
	tw.tween_property(p, "position", p.position + Vector2(randf_range(-12.0, 12.0), randf_range(-34.0, -18.0)), 0.72)
	tw.tween_property(p, "modulate:a", 0.0, 0.72)
	tw.chain().tween_callback(p.queue_free)


func _on_floating_text_requested(world_pos: Vector2, text: String, color: Color, is_crit: bool) -> void:
	FloatingText.spawn(effects_layer, world_pos, text, color, is_crit)
