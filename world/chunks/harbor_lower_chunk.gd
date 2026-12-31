class_name HarborLowerChunk
extends "res://world/common/island_district.gd"

var boats: Array[Sprite2D] = []


static func announce() -> void:
	EventBus.area_changed.emit("月牙港镇 · 下街渔人巷", "西门通金穗台地 | 北上广场 | 南下浅海湾")


func _ready() -> void:
	# 每段栈桥的最外列同时决定海水碰撞，南端收至崖道浅滩。
	for row in 15:
		var shore := 36 if row < 10 else (34 if row < 12 else 32)
		var end := 42 if row in range(6, 10) else shore
		shape(water, Rect2(end * 32, row * 32, (46 - end) * 32, 32))
		breaker(Vector2(end * 32 + 8, row * 32 + 16), true)
		for col in 46:
			var pos := Vector2(col * 32 + 16, row * 32 + 16)
			var v := (col + row * 7) % 3
			var tile := PixelArtTown.get_cobble_tile(v)
			if col >= end:
				tile = Art.sea(col - shore, col * 5 + row * 7)
			elif col >= shore - 3 or (row in [5, 11] and col >= 28):
				tile = PixelArtTown.get_pier_plank_tile()
			elif col < 4 and row >= 7 and row < 11:
				tile = PixelArtFactory.get_dirt_tile(v)
			elif col < 3 or (col < 21 and row in [1, 2, 12, 13]):
				tile = PixelArtFactory.get_grass_tile(v)
			var slab := sprite(ground, tile, pos)
			if col < shore - 3 and (row in [6, 11] or col in [22, 28]):
				slab.modulate = Color(0.84, 0.87, 0.92)
	Terrace.build(ground, walls, true)
	# 西墙门洞 y=224..352，墙脚与台地土路相接。
	for wall in [Rect2(0, 24, 32, 200), Rect2(0, 352, 32, 104)]:
		shape(walls, wall)
		for y in range(wall.position.y, wall.end.y, 48):
			var stone := sprite(ground, PixelArtTown.get_harbor_seawall_tile(), Vector2(0, y))
			stone.centered = false
			stone.region_enabled = true
			stone.region_rect = Rect2(0, 0, 32, minf(48, wall.end.y - y))
	var signpost := prop(PixelArtFactory.get_portal_signpost(false), Vector2(60, 209), Vector2(12, 8))
	var label := Label.new()
	label.text = "← 金穗台地"
	label.position = Vector2(-30, -44)
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_constant_override("outline_size", 3)
	signpost.add_child(label)
	for p in [Vector2(160, 166), Vector2(470, 188), Vector2(264, 420)]:
		cottage(p, 0, Color(1, 0.95, 0.89))
	for p in [Vector2(305, 185), Vector2(973, 157), Vector2(536, 432)]:
		cottage(p, 1, Color(0.83, 0.97, 1.09))
	for p in [Vector2(642, 195), Vector2(957, 342), Vector2(124, 397)]:
		prop(Art.texture("drying_net", art.pier_prop.bind(true)), p, Vector2(104, 10))
	for p in [Vector2(397, 376), Vector2(671, 398), Vector2(1020, 234)]:
		var stall := prop(PixelArtTown.get_market_stall(1), p, Vector2(62, 22), 6)
		sprite(stall, Art.texture("fish_box", art.fish), Vector2(0, -11))
	prop(Art.texture("boat_cradle", art.pier_prop.bind(false)), Vector2(1200, 270), Vector2(108, 28))
	for p in [Vector2(1220, 151), Vector2(1346, 96), Vector2(1246, 366), Vector2(1150, 422)]:
		boats.append(sprite(bridge, PixelArtTown.get_harbor_boat(), p))
	for p in [Vector2(58, 383), Vector2(363, 215), Vector2(707, 126), Vector2(915, 410),
			Vector2(1094, 178), Vector2(1310, 299), Vector2(615, 434)]:
		prop(PixelArtTown.get_lamp_post(), p, Vector2(10, 8))
		glow(p + Vector2(0, -38))
	region(Vector2(1472, 480), announce)


func _process(delta: float) -> void:
	super(delta)
	for i in boats.size():
		boats[i].position.y = [151, 96, 366, 422][i] + roundi(2 * sin(phase * 2 + i))
