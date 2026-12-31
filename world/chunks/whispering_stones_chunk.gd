class_name WhisperingStonesChunk
extends "res://world/common/island_district.gd"

const CENTER := Vector2(498, 465)
var mist: Array[Sprite2D] = []


static func announce() -> void:
	EventBus.area_changed.emit("听涛古石林 · 旧灯塔岬", "雾池环列古石 | 西南旧灯塔 | 东行金穗风车台地")


func _ready() -> void:
	for row in 33:
		for col in 30:
			var p := Vector2(col * 32 + 16, row * 32 + 16)
			var v := (row * 11 + col * 5) % 3
			var delta_p := p - CENTER
			var radius := (delta_p * Vector2(1, 1.34)).length()
			var road := (col >= 21 and row in range(17, 21)) or absf(radius - 292) < 46 \
				or (col in [7, 8, 9] and row < 11) or (row in [21, 22, 23] and col in range(9, 16))
			var tile := PixelArtFactory.get_dirt_tile(v) if road else PixelArtFactory.get_grass_tile(v)
			var tint := Color(0.73, 0.92, 1.13) if road else Color(0.75, 0.96, 1.38)
			if radius < 225:
				tint = tint.darkened(0.13)
			if col > 26 and road:
				tint = tint.lerp(Color(1.09, 1.08, 0.97), (col - 26) / 3.0)
			sprite(ground, tile, p).modulate = tint
			if not road and radius > 180 and p.x > 150 and row in range(4, 28) and (row * 11 + col * 7 + col * row) % 8 == 1:
				sprite(ground, Art.texture("sea_aster", art.blossoms.bind(true)), p)
	coast(960, false)
	coast(960, true)
	# 封门对正上方高崖的断梯，脚下只铺旧阶，不挂交互。
	sprite(bridge, TidalMap.coastal_steps(false), Vector2(256, 104))
	prop(Art.texture("sealed_pass", _gate), Vector2(256, 89), Vector2(106, 12))
	_pool()
	for i in 11:
		var angle := TAU * i / 11
		var p := CENTER + Vector2(cos(angle) * 205, sin(angle) * 152).round()
		var v := (i * 7) % 4
		prop(Art.texture("rune_column_%d" % v, art.stone.bind(v)), p, Vector2(40, 19))
	# 海角石台与朝南石阶，露出灯塔脚下的阴影与拱门。
	for col in range(6, 13):
		for row in range(23, 27):
			sprite(ground, PixelArtTown.get_cobble_tile(col % 3), Vector2(col * 32 + 16, row * 32 + 16))
		sprite(ground, PixelArtTown.get_harbor_seawall_tile(), Vector2(col * 32 + 16, 876))
	sprite(bridge, TidalMap.coastal_steps(false), Vector2(304, 876))
	for x in [192, 384]:
		shape(walls, Rect2(x, 860, 32, 32))
	prop(Art.texture("cape_lighthouse", art.tower.bind(true)), Vector2(304, 836), Vector2(96, 54))
	glow(Vector2(304, 626), 1.75)
	for p in [Vector2(67, 218), Vector2(122, 196), Vector2(163, 226), Vector2(92, 451),
			Vector2(58, 664), Vector2(139, 694), Vector2(177, 724), Vector2(450, 922),
			Vector2(534, 966), Vector2(654, 902), Vector2(703, 917), Vector2(829, 960),
			Vector2(734, 176), Vector2(786, 150), Vector2(698, 198), Vector2(599, 837)]:
		var kind := int(p.x) % 3
		prop(Art.texture("basalt_%d" % kind, art.stone.bind(kind, true)), p, Vector2(42, 15))
	region(Vector2(960, 1056), announce)


func _pool() -> void:
	sprite(ground, Art.texture("mist_pool", _pool_texture), CENTER)
	for x in range(-128, 128, 16):
		var h := roundf(78 * sqrt(1.0 - pow((x + 8) / 128.0, 2)))
		shape(water, Rect2(CENTER + Vector2(x, -h), Vector2(16, h * 2)))
	for i in 6:
		var wisp := sprite(bridge, Art.texture("sea_mist", _mist_texture),
			CENTER + Vector2(i % 3 * 104 - 104, -66 + i * 22))
		mist.append(wisp)


func _pool_texture() -> Texture2D:
	art.start(300, 200)
	for r in range(146, 0, -2):
		var c := Color("#5e776b") if r > 136 else Color("#b9c7a2")
		if r <= 130:
			c = Color("#305e77").lerp(Color("#83d9c7"), pow(r / 130.0, 3))
		art.oval(150, 100, r, roundi(r * 0.61), c)
	for i in 98:
		var p := Vector2.from_angle(i * 2.4) * art.rng.randf_range(0, 117)
		art.bar(150 + int(p.x), 100 + int(p.y * 0.60), 2 + i % 12, 1, Color("#92d7cf"))
	return ImageTexture.create_from_image(art.img)


func _mist_texture() -> Texture2D:
	art.start(196, 40)
	for i in 18:
		art.oval(art.rng.randi_range(40, 155), art.rng.randi_range(12, 28),
			art.rng.randi_range(21, 39), 4 + i % 6, Color("#ccefe7"))
	return ImageTexture.create_from_image(art.img)


func _gate() -> Texture2D:
	art.start(112, 82)
	art.oval(56, 44, 49, 40, Art.INK)
	for x in range(14, 102, 12):
		art.beam(x, 32, 12, 48)
	for i in 13:
		var a := PI + i * PI / 12
		var x := 56 + roundi(46 * cos(a))
		var y := 47 + roundi(36 * sin(a))
		art.bar(x - 8, y - 8, 17, 16, Art.INK)
		art.bar(x - 7, y - 7, 15, 13, Color("#88928b"))
	for x in [4, 90]:
		art.bar(x, 48, 18, 33, Color("#576779"))
	for y in [47, 67]:
		art.bar(21, y, 70, 5, Art.INK)
	art.oval(56, 57, 9, 9, Art.HONEY)
	art.oval(56, 57, 5, 5, Art.INK)
	return art.finish()


func _process(delta: float) -> void:
	super(delta)
	for i in mist.size():
		mist[i].offset.x = roundf(26 * sin(phase * 0.36 + i))
		mist[i].modulate.a = 0.17 + 0.08 * sin(phase * 0.75 + i)
