class_name SeaBreezeCliffChunk
extends TidalMap

const PineGrove := preload("res://world/common/pine_grove.gd")
const IslandArt := preload("res://world/common/island_art.gd")
const CAVE := "res://world/dungeons/sea_cave_dungeon.tscn"

var _foam: Array[Sprite2D] = []
var _mouth_light: Sprite2D
var _watch: Interactable
var _spark: Sprite2D
var _splash_cd := 0.0
var _player: Player


static func announce() -> void:
	var area: Dictionary = GameState.WIND_STELE_DEFAULTS["sea_breeze_cliff"]
	EventBus.area_changed.emit(area.area_title, area.area_subtitle)


func _ready() -> void:
	_build_coast()
	_build_cape()
	_build_wreck()
	for pos in [Vector2(742, 180), Vector2(910, 390), Vector2(674, 410)]:
		hermit(pos)
	var region := Area2D.new()
	region.collision_layer = 0
	region.collision_mask = 2
	region.position = Vector2(736, 296)
	_rectangle(region, Vector2(1472, 560))
	region.body_entered.connect(func(body: Node2D) -> void:
		if body is Player:
			announce()
	)
	add_child(region)


func _process(delta: float) -> void:
	super(delta)
	_mouth_light.modulate.a *= 1.0 if GameState.is_dusk_or_night() else 0.34
	for i in _foam.size():
		var wave := _foam[i]
		var phase := _phase * 2 + i * 0.43
		wave.position.x = _shore(wave.position.y) + 8 * sin(phase) + i % 3 * 3
		wave.modulate.a = 0.44 + 0.4 * cos(phase)
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
		return
	var feet := to_local(_player.global_position)
	_splash_cd -= delta
	if feet.y > 0 and feet.x > _shore(feet.y) and _player.velocity.length() > 20 and _splash_cd <= 0:
		_splash_cd = 0.12
		for side in [-1, 1]:
			var drop := picture(entities, PixelArtFactory.get_dust_puff(), feet)
			drop.modulate = Color("#afffff")
			var tween := drop.create_tween().set_parallel()
			tween.tween_property(drop, "position", feet + Vector2(12 * side, -6), 0.28)
			tween.tween_property(drop, "modulate:a", 0.0, 0.28)
			tween.chain().tween_callback(drop.queue_free)


func _shore(y: float) -> float:
	return 840 + 34 * cos(y * 0.019) - maxf(y - 440, 0) * 0.72 + 110 * exp(-y / 44)


func _build_coast() -> void:
	# 港镇的 HarborTerrace 跨过接缝，统一绘制并阻挡北口两翼。
	block(Rect2(0, 0, 124, 376))
	block(Rect2(0, 504, 124, 72))
	block(Rect2(1024, 0, 448, 576), true)
	block(Rect2(0, 562, 1472, 18), true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 475
	for row in 18:
		for col in 46:
			var pos := Vector2(col * 32 + 16, row * 32 + 16)
			# 延长外海不改变旧陆地的随机序列。
			var variant := rng.randi_range(0, 2) if col < 40 else 0
			var tex := PixelArtFactory.get_grass_tile(variant)
			if col >= 32:
				tex = IslandArt.sea(col - 32, col * 5 + row * 7)
			elif pos.x < 524 and absf(pos.y - (440 - maxf(0, pos.x - 144) * 0.35)) < 64:
				tex = PixelArtFactory.get_dirt_tile(variant)
			elif (col >= 20 and row > 2) or (absf(pos.x - (816 - pos.y * 1.8)) < 55 and row < 12):
				tex = PixelArtFactory.get_dirt_tile(variant)
			picture(ground, tex, pos)
	# 逐条扫描线勾出弧形沙岸、翡翠水带和礁湖边缘。
	var beach := Node2D.new()
	ground.add_child(beach)
	beach.draw.connect(_paint_beach.bind(beach))
	for i in 48:
		var wave := picture(ground, PixelArtFactory.get_dust_puff(), Vector2(0, i * 12 + 5))
		_foam.append(wave)
	var ridge := PixelArtFactory._get_cached("east_facing_limestone", _limestone_texture)
	picture(ground, ridge, Vector2(72, 288))
	for y in [36, 128, 151, 260, 366, 516, 533]:
		picture(ground, PixelArtFactory.get_rock(), Vector2(rng.randi_range(99, 113), y))
	var grove := PineGrove.new()
	add_child(grove)
	for pos in [Vector2(185, 123), Vector2(249, 100), Vector2(285, 174), Vector2(544, 114),
			Vector2(186, 244), Vector2(326, 470), Vector2(236, 523), Vector2(507, 524), Vector2(570, 485)]:
		grove.plant(entities, pos)
	for pos in [Vector2(242, 219), Vector2(268, 231), Vector2(464, 88), Vector2(392, 374), Vector2(443, 414), Vector2(545, 347)]:
		var bush := preload("res://entities/props/cuttable_bush.tscn").instantiate() as Node2D
		bush.position = pos
		entities.add_child(bush)


# 从西向东依次为草甸顶、石灰岩断面、崖脚阴影。洞口附近向西凹进。
func _limestone_texture() -> Texture2D:
	var custom := PixelArtFactory.load_first_or_fallback(["res://assets/tiles/east_facing_limestone.png"])
	if custom != null:
		return custom
	var img := PixelArtFactory._make_img(144, 576)
	var rng := RandomNumberGenerator.new()
	rng.seed = 829
	var palette := [Color("#d8d0af"), Color("#b4ae99"), Color("#908e87"), Color("#706f73"), Color("#505463")]
	var foot := 122
	var lip := 38
	var seam := 0
	var split := 0
	for y in 576:
		if y >= 376 and y < 504:
			for i in 3:
				var x := rng.randi_range(0, 135)
				var edge := mini(y - 376, 503 - y)
				if edge < 4 + (x % 11) or rng.randf() < 0.09:
					img.fill_rect(Rect2i(x, y, 6, 1), Color("#a58b69") if i == 0 else Color("#e1ce9c"))
			continue
		if y % 4 == 0:
			var recess := maxi(0, 30 - int(absi(315 - y) * 0.5))
			foot = 120 + roundi(4 * sin(y * 0.062)) - recess + rng.randi_range(-2, 2)
			lip = 39 + roundi(10 * sin(y * 0.036) + 4 * cos(y * 0.117)) - int(recess * 0.45)
		if y >= seam:
			seam = y + rng.randi_range(12, 28)
			split = rng.randi_range(16, 47)
		img.fill_rect(Rect2i(0, y, foot + 10, 1), Color("#24374460"))
		img.fill_rect(Rect2i(0, y, lip, 1), Color("#729257"))
		for x in range(lip, foot):
			var d := x - lip
			var remaining := foot - x
			var layer := clampi(int(5.0 * d / (foot - lip)), 0, 4)
			var edge := seam - y + int(d * 0.12) - 4
			var crack := d - split + int((seam - y) * 0.24)
			if edge == 0 or crack == 0 or remaining < 2:
				layer = 4
			elif edge in [1, 2] or crack == 1 or d < 3:
				layer = maxi(0, layer - 2)
			elif d % 15 < 2 or rng.randf() < 0.035:
				layer = mini(4, layer + 1)
			img.set_pixel(x, y, palette[layer])
		var fringe := lip + rng.randi_range(-2, 2)
		img.fill_rect(Rect2i(fringe - 6, y, 6, 1), Color("#aec86c"))
		img.fill_rect(Rect2i(fringe, y, 3, 1), Color("#435d46"))
		for i in 3:
			img.set_pixel(rng.randi_range(0, lip - 7), y, Color("#98b965"))
	return ImageTexture.create_from_image(img)


func _paint_beach(layer: Node2D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 248
	for y in range(0, 576, 4):
		var shore := roundf(_shore(y))
		var sand := roundf(632 + 17 * sin(y * 0.04) + 100 * exp(-y / 39))
		layer.draw_rect(Rect2(sand, y, shore - sand, 4), Color("#f1d18b"))
		layer.draw_rect(Rect2(shore - 16, y, 24, 4), Color("#ffe7ae"))
		layer.draw_rect(Rect2(shore, y, 1024 - shore, 4), Color("#48cabc"))
		layer.draw_rect(Rect2(shore, y, 23, 4), Color("#83e2c8"))
		var reef := roundf(990 + 15 * sin(y * 0.04))
		layer.draw_rect(Rect2(reef, y, 1024 - reef, 4), Color("#309caf"))
		layer.draw_rect(Rect2(shore + rng.randi_range(-6, 4), y, rng.randi_range(4, 18), 4), Color("#ceffdf"))
		for j in 3:
			var grain := rng.randf_range(sand, shore - 16)
			layer.draw_rect(Rect2(roundf(grain), y + j, rng.randi_range(1, 5), 1), Color("#dfb474"))
			var ripple := rng.randf_range(shore + 10, 1024)
			layer.draw_rect(Rect2(roundf(ripple), y + j, rng.randi_range(3, 19), 1), Color("#afffe078") if j == 1 else Color("#16999360"))
	# 南端低崖在断桥下方收进浅水，接续台地南海面。
	for x in range(0, 1024, 4):
		var lip := 562 + roundi(2 * sin(x * 0.08))
		if x < 712:
			layer.draw_rect(Rect2(x, lip - 2, 4, 9), Color("#626579"))
			layer.draw_rect(Rect2(x, lip - 2, 4, 2), Color("#cec398"))
		layer.draw_rect(Rect2(x, lip + 5, 4, 576 - lip - 5), Color("#309caf"))
		if x % 36 < 28:
			layer.draw_rect(Rect2(x, lip + 5, 4, 2), Color("#b8f4dc"))
	for i in 35:
		var pos := Vector2(rng.randi_range(664, 790), rng.randi_range(16, 566))
		if pos.x < _shore(pos.y) - 10:
			layer.draw_rect(Rect2(pos, Vector2(6, 3)), Color("#cf9873"))
			layer.draw_rect(Rect2(pos - Vector2(0, 1), Vector2(4, 2)), Color("#ffedcb"))


func _build_cape() -> void:
	var stele := preload("res://entities/props/vista_stele.tscn").instantiate() as VistaStele
	var info: Dictionary = GameState.WIND_STELE_DEFAULTS["sea_breeze_cliff"]
	stele.vista_id = info.id
	stele.stele_title = info.title
	stele.area_title = info.area_title
	stele.area_subtitle = info.area_subtitle
	stele.position = to_local(info.spawn_pos) - stele.arrival_offset
	entities.add_child(stele)
	picture(entities, PixelArtTown.get_bench_texture(), Vector2(574, 255))
	block(Rect2(555, 259, 38, 12))
	interaction(Vector2(574, 266), "观海长椅 · 小憩切换昼夜", func(_who: Node) -> void:
		GameState.open_bench_rest_dialogue("望海岬观海长椅")
	)
	picture(ground, arch_texture("tidal_cave_mouth"), Vector2(152, 310))
	block(Rect2(114, 274, 90, 70))
	_mouth_light = glow(Vector2(156, 328), 68)
	door(Vector2(160, 354), "进入退潮海蚀洞口", CAVE)
	for i in 12:
		if i == 8 or i == 9:
			continue
		var slab := picture(ground, PixelArtFactory.get_stone_bridge_tile(), Vector2(702 + i * 32, 488 + i * 6))
		slab.modulate = Color(1.35, 1.35, 1.38)
	picture(entities, PixelArtBoss.get_altar_totem(false), Vector2(735, 451))
	interaction(Vector2(735, 477), "辨读断桥铭文", func(_who: Node) -> void:
		EventBus.dialogue_requested.emit({"speaker": "白石断桥 · 残铭", "lines": ["……踏月影向东南，待海潮尽退。白石神殿的钟声，将为归人指路。"], "choices": []})
	)


func _build_wreck() -> void:
	for pos in [Vector2(824, 261), Vector2(985, 282), Vector2(969, 218), Vector2(864, 334)]:
		picture(ground, PixelArtFactory.get_rock(), pos)
	var hull := block(Rect2(821, 254, 152, 40))
	hull.rotation = -0.23
	var wreck := PixelArtFactory.load_first_or_fallback(["res://assets/sprites/props/century_wreck.png"], _wreck_texture)
	# 只旋转物理轮廓。船体的倾角直接画进原生像素图。
	picture(ground, wreck, Vector2(889, 239))
	if not GameState.has_flag("wreck_pocketwatch_taken"):
		_watch = interaction(Vector2(984, 262), "拾取船头闪光的怀表", _take_watch)
		picture(_watch, _watch_texture(), Vector2(0, -9))
		_spark = glow(Vector2(984, 252), 32, Color("#ffc35d"))
		_spark.z_index = -1


func _watch_texture() -> Texture2D:
	var custom := PixelArtFactory.load_first_or_fallback(["res://assets/sprites/props/ah_hai_pocketwatch.png"])
	if custom != null:
		return custom
	var img := PixelArtFactory._make_img(18, 20)
	var bronze := Color("#8b482a")
	var gold := Color("#ffbf47")
	PixelArtFactory._ellipse(img, 9, 4, 3, 3, gold)
	PixelArtFactory._ellipse(img, 9, 4, 1, 1, Color.TRANSPARENT)
	PixelArtFactory._ellipse(img, 9, 12, 7, 7, bronze)
	PixelArtFactory._ellipse(img, 9, 11, 7, 6, gold)
	PixelArtFactory._ellipse(img, 9, 11, 5, 5, Color("#fff2bb"))
	img.fill_rect(Rect2i(8, 7, 1, 5), bronze)
	img.fill_rect(Rect2i(8, 11, 4, 1), bronze)
	img.set_pixel(8, 11, Color("#bd4435"))
	img.fill_rect(Rect2i(4, 7, 3, 1), Color.WHITE)
	PixelArtFactory._outline_image(img, Color("#38253a"))
	return ImageTexture.create_from_image(img)


func _take_watch(_who: Node) -> void:
	if GameState.has_flag("wreck_pocketwatch_taken"):
		return
	GameState.set_flag("wreck_pocketwatch_taken")
	_watch.enabled = false
	_watch.hide()
	_spark.hide()
	var item := GameState.get_item_data("ah_hai_pocketwatch")
	GameState.add_item(item)
	EventBus.item_showcase_opened.emit(item, 1)


func _wreck_texture() -> Texture2D:
	var img := PixelArtFactory._make_img(200, 132)
	for y in range(12, 86):
		PixelArtFactory._rect(img, 77 + int(y * 0.2), y, 7, 1, Color("#623a30"))
		if y < 64:
			var fringe := (y % 13) * 2 if y > 47 else 0
			PixelArtFactory._rect(img, 88 + int(y * 0.2), y, y - fringe, 1, Color("#efd7a0"))
	PixelArtFactory._rect(img, 54, 26, 89, 5, Color("#845035"))
	for x in range(6, 194):
		var depth := int(42 * sin(PI * (x - 6) / 188.0))
		var top := 65 + int(depth * 0.3) + (14 if x > 103 and x < 121 else 0)
		PixelArtFactory._rect(img, x, top, 1, 5, Color("#e1a55f"))
		for y in range(top + 5, 80 + depth):
			var col := Color("#593631") if y % 8 < 2 else Color("#995332")
			PixelArtFactory._px(img, x, y, col)
	for i in 5:
		PixelArtFactory._ellipse(img, 41 + i * 27, 92, 5, 5, Color("#302439"))
		PixelArtFactory._rect(img, 38 + i * 27, 100, 3, i * 3, Color("#367969"))
	var ship := PixelArtFactory._make_img(200, 176)
	for x in 200:
		var offset_y := 22 + roundi((100 - x) * 0.22)
		ship.blit_rect(img, Rect2i(x, 0, 1, 132), Vector2i(x, offset_y))
	PixelArtFactory._outline_image(ship, Color("#38283a"))
	return ImageTexture.create_from_image(ship)
