class_name GoldenWindmillChunk
extends "res://world/common/island_district.gd"

var rotors: Array[Sprite2D] = []
var wheat_rows: Array[Sprite2D] = []
var harvest_frame := 0


static func announce() -> void:
	EventBus.area_changed.emit("金穗风车台地", "北循溪谷 | 西行听涛古石林 | 东抵渔人巷与海风崖道")


func _ready() -> void:
	for row in 33:
		for col in 36:
			var pos := Vector2(col * 32 + 16, row * 32 + 16)
			var v := (row * 7 + col * 11) % 3
			var land := PixelArtFactory.get_grass_tile(v)
			var tint := Color(1.38, 1.14, 0.93).lerp(Color.WHITE, maxf(0, 1 - row * 0.24))
			if col < 5:
				tint = Color(0.75, 0.96, 1.38).lerp(tint, col * 0.2)
			var canal := col in [16, 17, 18]
			var pool := col in range(14, 21) and row in range(23, 27)
			var crossing := row in range(7, 11) or row in range(17, 21)
			if (canal and row < 26) or pool:
				land = PixelArtFactory.get_stream_tile(v)
				tint = Color(0.88, 1.22, 1.06) if row > 1 else Color.WHITE
				if crossing:
					sprite(bridge, PixelArtTown.get_pier_plank_tile(), pos)
			elif _road(col, row):
				land = PixelArtFactory.get_dirt_tile(v)
				tint = Color(1.09, 1.08, 0.97)
			sprite(ground, land, pos).modulate = tint
			if not canal and not pool and not _road(col, row) and (row * 13 + col * 31 + row * col) % 9 == 0:
				sprite(ground, Art.texture("buttercups", art.blossoms.bind(false)), pos)
	# 与谷底南界已有碰撞重合，缺口只留给水渠和东岸小径。
	for bank in [Rect2i(0, 0, 512, 16), Rect2i(736, 0, 416, 16)]:
		for x in range(bank.position.x, bank.end.x, 96):
			var rail := sprite(entities, Art.texture("field_fence", art.fence), Vector2(x, bank.end.y))
			rail.centered = false
			rail.offset.y = -32
			rail.region_enabled = true
			rail.region_rect = Rect2(0, 0, mini(96, bank.end.x - x), 32)
	for rect in [Rect2(512, 0, 96, 224), Rect2(512, 352, 96, 192),
			Rect2(512, 672, 96, 64), Rect2(448, 736, 224, 128)]:
		shape(water, rect)
	for y in [224, 352, 544, 672]:
		for x in [512, 608]:
			sprite(bridge, PixelArtFactory.get_rock(), Vector2(x, y))
	for x in range(464, 672, 32):
		breaker(Vector2(x, 857))
	coast(1152, false)
	for field in [Rect2i(44, 42, 384, 128), Rect2i(80, 367, 384, 144),
			Rect2i(73, 707, 288, 176), Rect2i(778, 48, 288, 144),
			Rect2i(798, 391, 288, 112), Rect2i(866, 683, 192, 128)]:
		_field(field)
	for p in [Vector2(276, 278), Vector2(953, 610)]:
		var mill := prop(Art.texture("timber_windmill", art.tower.bind(false)), p, Vector2(94, 46))
		var rotor := sprite(mill, Art.texture("linen_sails", art.sails), Vector2(0, -118))
		rotors.append(rotor)
		glow(p + Vector2(-14, -85), 0.7)
	cottage(Vector2(125, 295), 1, Color(1.08, 1.0, 0.87))
	prop(Art.texture("wheat_granary", art.granary), Vector2(397, 307), Vector2(106, 40))
	for x in [361, 432]:
		glow(Vector2(x, 252), 0.7)
	for p in [Vector2(72, 338), Vector2(178, 335), Vector2(425, 382), Vector2(773, 793), Vector2(1094, 619)]:
		prop(Art.texture("bound_hay", art.hay), p, Vector2(54, 27))
	for p in [Vector2(134, 534), Vector2(230, 534), Vector2(326, 534),
			Vector2(848, 213), Vector2(944, 213), Vector2(336, 897), Vector2(962, 832)]:
		prop(Art.texture("field_fence", art.fence), p, Vector2(94, 8))
	prop(PixelArtTown.get_bench_texture(), Vector2(688, 908), Vector2(38, 12))
	region(Vector2(1152, 1056), announce)


func _road(col: int, row: int) -> bool:
	# 林间直道沿渠东岸南下，环过蓄水池东缘接入崖道。
	return (col in range(19, 23) and row < 22) or (row in range(7, 11) and col >= 13) \
		or (row in range(17, 21) and col < 25) or (col in range(10, 13) and row in range(10, 17)) \
		or (col in range(22, 26) and row in range(20, 30)) or (row in range(27, 31) and col >= 25)


func _field(rect: Rect2i) -> void:
	for y in range(0, rect.size.y, 16):
		for x in range(0, rect.size.x, 96):
			var v := (x + y * 7) % 5
			var tex := Art.texture("ripe_wheat_%d" % v, _wheat.bind(v))
			var row := sprite(ground, tex, Vector2(rect.position + Vector2i(x + 48, y + 7)))
			wheat_rows.append(row)


func _wheat(v: int) -> Texture2D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 405 + v
	var image := PixelArtFactory._make_img(100, 30)
	image.fill_rect(Rect2i(0, 12, 100, 18), Color("#c58a32"))
	for i in 145:
		var x := rng.randi_range(1, 96)
		var y := rng.randi_range(1, 17)
		var c := Color("#f3b638").lerp(Color("#fff396"), rng.randf())
		image.fill_rect(Rect2i(x, y, 1, 13), Color("#ffcd4a"))
		image.fill_rect(Rect2i(x, y + 2, 3, 4), c)
		image.fill_rect(Rect2i(x + 1, y, 2, 3), c.lightened(0.23))
		image.fill_rect(Rect2i(x - 1, y + 7, 2, 2), Color("#e39b33"))
	return ImageTexture.create_from_image(image)


func _process(delta: float) -> void:
	super(delta)
	for i in rotors.size():
		rotors[i].rotation = phase * 0.27 + i * 0.6
	var frame := int(phase * 9)
	if frame != harvest_frame:
		harvest_frame = frame
		for row in wheat_rows:
			var breeze := sin(phase * 2.3 - row.position.x * 0.014 + row.position.y * 0.037)
			row.offset.x = roundf(breeze * 2)
			row.modulate = Color.WHITE * (1.0 + breeze * 0.07)
