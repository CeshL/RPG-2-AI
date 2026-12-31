extends RefCounted
## 坐标相对月牙港。两翼从上街延伸到下街，再落到南滩，中央留完整五列石阶。

const CliffPass := preload("res://world/common/cliff_pass.gd")
const STAIRS := Rect2(736, 552, 160, 48)
const SHORE_X := 1152
const MORTAR := Color("#414652")
const SHADE := Color("#646773")
const LIMESTONE := Color("#aea99c")
const SUNLIT := Color("#eee2c1")


static func build(ground: Node2D, walls: StaticBody2D, lower := false) -> void:
	var height := 480 if lower else 576
	var shore := 1024 if lower else SHORE_X
	var stairs := Rect2(STAIRS.position.x, height - 24, STAIRS.size.x, STAIRS.size.y)
	var west := Rect2(0, stairs.position.y, stairs.position.x, stairs.size.y)
	var east := Rect2(stairs.end.x, stairs.position.y, shore - stairs.end.x, stairs.size.y)
	for side: Rect2 in [west, east]:
		var collision := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = side.size
		collision.shape = shape
		collision.position = side.get_center()
		walls.add_child(collision)
		var width := int(side.size.x)
		var key := "harbor_terrace_%d" % width
		var tex := PixelArtFactory._get_cached(key, _wall_texture.bind(width, int(side.size.y)))
		_stamp(ground, tex, side.position)
	_stamp(ground, TidalMap.coastal_steps(false), stairs.position)
	# 只检查新增台壁附近的旧档，沿用山道的脚底形状检测，留在原区块一侧。
	if GameState.has_custom_spawn_pos:
		var pos := walls.to_local(GameState.custom_spawn_pos)
		if west.grow(12).has_point(pos) or east.grow(12).has_point(pos):
			var bounds := Rect2(0, 0 if pos.y < height else height, 1472, height if pos.y < height else (576 if lower else 480))
			walls.get_tree().physics_frame.connect(CliffPass._check_spawn.bind(walls, bounds), Object.CONNECT_ONE_SHOT)


static func sealed_cliff(ground: Node2D) -> void:
	for tier in 2:
		_stamp(ground, PixelArtFactory._get_cached("south_cliff_960", _wall_texture.bind(960, 48)), Vector2(0, 568 + tier * 48))
	_stamp(ground, TidalMap.coastal_steps(false), Vector2(176, 568))


static func _stamp(ground: Node2D, tex: Texture2D, pos: Vector2) -> void:
	var sprite := Sprite2D.new()
	sprite.position = pos
	sprite.centered = false
	sprite.texture = tex
	sprite.z_index = 1 # 盖住南侧地砖和浪花，仍在角色与树木下方。
	ground.add_child(sprite)


static func _wall_texture(width: int, height: int) -> Texture2D:
	var custom := PixelArtFactory.load_first_or_fallback(["res://assets/tiles/terrace_%d.png" % width])
	if custom != null:
		return custom
	var img := PixelArtFactory._make_img(width, height + 7)
	var rng := RandomNumberGenerator.new()
	rng.seed = 312 + width
	img.fill_rect(Rect2i(0, 0, width, height), MORTAR)
	img.fill_rect(Rect2i(0, height, width, 6), Color("#18243740"))
	img.fill_rect(Rect2i(0, height, width, 3), Color("#18243775"))
	# 错缝砌石，向崖脚过渡至冷灰阴面。
	for row in 4:
		var y := 10 + row * 9
		var x := 0
		while x < width:
			var span := rng.randi_range(22, 37)
			if x == 0 and row % 2 == 1:
				span = 13
			if width - x - span < 10:
				span = width - x
			var color := LIMESTONE.lerp(SHADE, row * 0.15 + rng.randf_range(0, 0.22))
			_stone(img, Rect2i(x, y, span, 9), color)
			img.fill_rect(Rect2i(x + rng.randi_range(2, span - 5), y + 3, 3, 1), color.lightened(0.1))
			x += span
	# 顶部条石上沿受光，下沿投下窄阴影。
	img.fill_rect(Rect2i(0, 9, width, 4), Color("#27293772"))
	for x in range(0, width, 32):
		_stone(img, Rect2i(x, 0, 32, 9), Color("#d1c8af"))
		img.fill_rect(Rect2i(x + 1, 1, 30, 2), SUNLIT)
		if rng.randf() < 0.45:
			var tuft := x + rng.randi_range(4, 23)
			for i in 6:
				img.fill_rect(Rect2i(tuft + i, 0, 1, rng.randi_range(2, 7)), Color("#71804c"))
				img.set_pixel(tuft + i, 0, Color("#a7b960"))
	for x in range(88, width - 40, 128):
		_pillar(img, x)
	for x in [0, width - 20]:
		_pillar(img, x)
	return ImageTexture.create_from_image(img)


static func _stone(img: Image, rect: Rect2i, tint: Color) -> void:
	img.fill_rect(rect, MORTAR)
	img.fill_rect(rect.grow_side(SIDE_RIGHT, -1).grow_side(SIDE_BOTTOM, -1), tint)
	var top := Rect2i(rect.position + Vector2i(1, 0), Vector2i(rect.size.x - 2, 1))
	img.fill_rect(top, tint.lightened(0.23))
	top.position.y += rect.size.y - 2
	img.fill_rect(top, tint.darkened(0.22))


static func _pillar(img: Image, x: int) -> void:
	img.fill_rect(Rect2i(x, 4, 20, 46), Color("#20233375"))
	for i in 3:
		_stone(img, Rect2i(x + 2, 10 + 10 * i, 16, 10), LIMESTONE.darkened(0.1 * i))
	_stone(img, Rect2i(x, 40, 20, 8), Color("#868782"))
	_stone(img, Rect2i(x, 0, 20, 10), Color("#c7bda8"))
	img.fill_rect(Rect2i(x + 1, 1, 18, 3), SUNLIT)
	img.fill_rect(Rect2i(x + 2, 10, 16, 2), Color("#4c464680"))
