class_name PixelArtTown
extends RefCounted
## 月牙港镇（风格 B 热闹海港集镇）、红炉铁匠铺室内、NPC 行走帧与 128x160 透明底破框半身立绘占位图模块
## 所有关键视觉资产均走 PixelArtFactory.load_or_fallback()，未来放入真实 AI 像素 PNG 即可零代码换皮

static var _cache: Dictionary = {}


static func _get_cached(key: String, builder: Callable) -> Texture2D:
	if _cache.has(key):
		return _cache[key] as Texture2D
	var tex: Texture2D = builder.call()
	_cache[key] = tex
	return tex


static func _make_img(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


static func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for py in range(y, y + h):
		for px in range(x, x + w):
			_px(img, px, py, c)


static func _ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	var min_x: int = int(floor(cx - rx))
	var max_x: int = int(ceil(cx + rx))
	var min_y: int = int(floor(cy - ry))
	var max_y: int = int(ceil(cy + ry))
	for py in range(min_y, max_y + 1):
		for px in range(min_x, max_x + 1):
			var dx: float = (float(px) + 0.5 - cx) / rx
			var dy: float = (float(py) + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				_px(img, px, py, c)


static func _outline(img: Image, col: Color) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var copy := img.duplicate() as Image
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for y in range(h):
		for x in range(w):
			if copy.get_pixel(x, y).a > 0.05:
				continue
			for d in dirs:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h:
					if copy.get_pixel(nx, ny).a > 0.5:
						img.set_pixel(x, y, col)
						break


# -----------------------------------------------------------------------------
# 战斗特效与地砖（风刃波 / 石板广场 / 木栈道 / 室内木地板与石墙）
# -----------------------------------------------------------------------------
static func get_wind_wave_texture() -> Texture2D:
	return _get_cached("wind_wave", func() -> Texture2D:
		var img := _make_img(36, 52)
		var center := Vector2(12.0, 26.0)
		for y in range(52):
			for x in range(36):
				var v := Vector2(x + 0.5, y + 0.5) - center
				var dist := v.length()
				var ang := atan2(v.y, v.x)
				if absf(ang) > 1.25:
					continue
				var taper := 1.0 - pow(absf(ang) / 1.25, 1.7)
				var outer_r := 21.0
				var inner_r := lerpf(outer_r - 2.0, 11.5, taper)
				if dist >= inner_r and dist <= outer_r:
					var t := (dist - inner_r) / maxf(1.0, outer_r - inner_r)
					var col := Color("#39b8d9")
					if t > 0.72:
						col = Color("#f2ffff")
					elif t > 0.36:
						col = Color("#8ef6ff")
					col.a = clampf(taper * 1.15, 0.25, 1.0)
					img.set_pixel(x, y, col)
		return ImageTexture.create_from_image(img)
	)


static func get_cobble_tile(variant: int = 0) -> Texture2D:
	var v: int = variant % 3
	return _get_cached("cobble_%d" % v, func() -> Texture2D:
		var custom := PixelArtFactory.load_first_or_fallback([
			"res://assets/tiles/cobble_%d.png" % v,
			"res://assets/tiles/cobble.png",
		])
		if custom != null:
			return custom
		var img := _make_img(32, 32)
		img.fill(Color("#c4bca9"))
		var mortar := Color("#918a7b")
		var stone_a := Color("#d8d1be")
		var stone_b := Color("#cfc6b0")
		var stone_hi := Color("#e8e2d1")
		var rows := [[0, 10], [11, 10], [22, 10]]
		for r_idx in range(rows.size()):
			var ry: int = rows[r_idx][0]
			var rh: int = rows[r_idx][1]
			var offset: int = (r_idx * 7 + variant * 5) % 14
			_rect(img, 0, ry + rh - 1, 32, 1, mortar)
			for c in range(-1, 3):
				var sx: int = c * 14 + offset
				var col := stone_a if ((c + r_idx + variant) % 2 == 0) else stone_b
				_rect(img, sx + 1, ry + 1, 12, rh - 2, col)
				_rect(img, sx + 1, ry + 1, 11, 2, stone_hi)
				_rect(img, sx, ry, 1, rh, mortar)
		return ImageTexture.create_from_image(img)
	)


static func get_pier_plank_tile() -> Texture2D:
	return _get_cached("pier_plank", func() -> Texture2D:
		var custom := PixelArtFactory.load_or_fallback("res://assets/tiles/pier_plank.png")
		if custom != null:
			return custom
		var img := _make_img(32, 32)
		img.fill(Color("#946a46"))
		for y in range(0, 32, 8):
			_rect(img, 0, y, 32, 6, Color("#a87b53") if (y % 16 == 0) else Color("#9a6e48"))
			_rect(img, 0, y, 32, 1, Color("#bf9269"))
			_rect(img, 0, y + 6, 32, 2, Color("#63422b"))
			_px(img, 4, y + 3, Color("#4a3324"))
			_px(img, 27, y + 3, Color("#4a3324"))
		return ImageTexture.create_from_image(img)
	)


static func get_harbor_seawall_tile() -> Texture2D:
	return _get_cached("harbor_seawall", func() -> Texture2D:
		var custom := PixelArtFactory.load_or_fallback("res://assets/tiles/harbor_seawall.png")
		if custom != null:
			return custom
		var img := _make_img(32, 48)
		_rect(img, 0, 0, 32, 6, Color("#dfd8c5"))
		_rect(img, 0, 6, 32, 3, Color("#a39c8c"))
		_rect(img, 0, 9, 32, 39, Color("#7d8590"))
		for y in range(9, 45, 9):
			_rect(img, 0, y, 32, 1, Color("#565e69"))
			for x in range((y % 18) / 2, 32, 16):
				_rect(img, x, y, 1, 9, Color("#565e69"))
				_rect(img, x + 2, y + 2, 10, 4, Color("#969fa8"))
		return ImageTexture.create_from_image(img)
	)


static func get_interior_floor_tile(variant: int = 0) -> Texture2D:
	var v: int = variant % 2
	return _get_cached("int_floor_%d" % v, func() -> Texture2D:
		var custom := PixelArtFactory.load_first_or_fallback([
			"res://assets/tiles/interior_floor_%d.png" % v,
			"res://assets/tiles/interior_floor.png",
		])
		if custom != null:
			return custom
		var img := _make_img(32, 32)
		var base := Color("#6b4a35") if (variant % 2 == 0) else Color("#634430")
		img.fill(base)
		for y in range(0, 32, 8):
			_rect(img, 0, y, 32, 1, Color("#7e5940"))
			_rect(img, 0, y + 7, 32, 1, Color("#4a3122"))
			var joint: int = ((y * 5 + variant * 11) % 24) + 4
			_rect(img, joint, y, 1, 8, Color("#4a3122"))
		return ImageTexture.create_from_image(img)
	)


static func get_interior_wall_tile() -> Texture2D:
	return _get_cached("int_wall", func() -> Texture2D:
		var custom := PixelArtFactory.load_or_fallback("res://assets/tiles/interior_wall.png")
		if custom != null:
			return custom
		var img := _make_img(32, 32)
		img.fill(Color("#473d3d"))
		_rect(img, 0, 0, 32, 5, Color("#634b3b"))
		_rect(img, 0, 26, 32, 6, Color("#594132"))
		for y in [6, 16]:
			_rect(img, 2, y, 13, 8, Color("#5c5252"))
			_rect(img, 17, y, 13, 8, Color("#544b4b"))
		return ImageTexture.create_from_image(img)
	)


# -----------------------------------------------------------------------------
# 港口建筑（独立 3/4 俯视单图，支持 AI PNG 无缝替换）
# -----------------------------------------------------------------------------
static func get_blacksmith_building() -> Texture2D:
	return _get_cached("bldg_blacksmith", func() -> Texture2D:
		return PixelArtFactory.load_or_fallback("res://assets/sprites/buildings/blacksmith_shop.png", func() -> Texture2D:
			var img := _make_img(168, 148)
			var outline := Color("#231c24")
			var roof_main := Color("#b84b3e")
			var roof_hi := Color("#d96b59")
			var roof_dark := Color("#802d28")
			var wall := Color("#cfc7b8")
			var wall_shade := Color("#a89f90")
			var stone := Color("#747b85")
			var timber := Color("#66442f")
			var glow := Color("#ffae42")

			# 粗壮石烟囱 + 红炉火气
			_rect(img, 122, 10, 24, 58, stone)
			_rect(img, 122, 10, 8, 56, Color("#969fa8"))
			_rect(img, 118, 6, 32, 8, Color("#5b626b"))
			_ellipse(img, 134, 4, 8, 3, Color(0.92, 0.92, 0.94, 0.65))

			# 红瓦斜坡屋顶
			for i in range(44):
				var pad: int = maxi(0, 22 - i / 2)
				var ry: int = 24 + i
				_rect(img, 10 + pad, ry, 148 - pad * 2, 1, roof_main if (i % 6 < 4) else roof_dark)
			_rect(img, 32, 24, 104, 6, roof_hi)
			_rect(img, 10, 66, 148, 6, roof_dark)
			_rect(img, 10, 72, 148, 4, timber)

			# 石砌墙身与木梁（底边在 y=140）
			_rect(img, 18, 76, 132, 64, wall)
			_rect(img, 18, 122, 132, 18, stone)
			_rect(img, 18, 76, 10, 64, timber)
			_rect(img, 140, 76, 10, 64, timber)
			_rect(img, 78, 76, 8, 64, timber)
			_rect(img, 18, 116, 132, 6, wall_shade)

			# 左侧发光红炉大窗
			_rect(img, 34, 90, 32, 24, timber)
			_rect(img, 37, 93, 26, 18, glow)
			_rect(img, 42, 98, 16, 10, Color("#fff09c"))
			_rect(img, 49, 93, 2, 18, timber)
			_rect(img, 37, 101, 26, 2, timber)

			# 右侧拱形大门（可推门进入！）
			_rect(img, 96, 94, 34, 46, Color("#3b261d"))
			_rect(img, 99, 98, 28, 42, Color("#5c3a28"))
			_rect(img, 112, 98, 2, 42, Color("#3b261d"))
			_rect(img, 108, 118, 3, 3, Color("#f2cf66"))
			_rect(img, 115, 118, 3, 3, Color("#f2cf66"))
			# 门头红炉铁锤招牌
			_rect(img, 92, 80, 42, 12, Color("#4a3022"))
			_rect(img, 95, 83, 36, 6, Color("#f0be65"))
			_rect(img, 105, 85, 16, 2, Color("#6b3b24"))

			# 门前石台阶
			_rect(img, 92, 140, 42, 6, Color("#9ca4ad"))
			_rect(img, 94, 140, 38, 2, Color("#cfd6dc"))

			_outline(img, outline)
			return ImageTexture.create_from_image(img)
		)
	)


static func get_tavern_building() -> Texture2D:
	return _get_cached("bldg_tavern", func() -> Texture2D:
		return PixelArtFactory.load_or_fallback("res://assets/sprites/buildings/sea_breeze_tavern.png", func() -> Texture2D:
			var img := _make_img(156, 140)
			var outline := Color("#231c24")
			var roof := Color("#466f8c")
			var roof_hi := Color("#6694b5")
			var roof_dark := Color("#2e4d66")
			var wall := Color("#ede3cf")
			var timber := Color("#6e4c35")

			# 海蓝瓦斜顶
			for i in range(42):
				var pad: int = maxi(0, 20 - i / 2)
				_rect(img, 10 + pad, 22 + i, 136 - pad * 2, 1, roof if (i % 6 < 4) else roof_dark)
			_rect(img, 30, 22, 96, 6, roof_hi)
			_rect(img, 10, 64, 136, 5, roof_dark)

			# 白墙木构酒馆主体
			_rect(img, 18, 69, 120, 65, wall)
			_rect(img, 18, 69, 8, 65, timber)
			_rect(img, 130, 69, 8, 65, timber)
			_rect(img, 18, 98, 120, 5, timber)
			_rect(img, 18, 124, 120, 10, Color("#888f96"))

			# 两扇暖光木窗
			for wx in [32, 102]:
				_rect(img, wx, 80, 22, 16, timber)
				_rect(img, wx + 3, 83, 16, 10, Color("#ffd478"))
				_rect(img, wx + 10, 83, 2, 10, timber)

			# 中央酒馆木门与红白条纹遮阳篷
			_rect(img, 64, 103, 28, 31, Color("#593927"))
			_rect(img, 66, 105, 24, 29, Color("#785038"))
			for s in range(6):
				_rect(img, 58 + s * 7, 94, 7, 10, Color("#d45748") if (s % 2 == 0) else Color("#f5ecd8"))
			_rect(img, 60, 134, 36, 4, Color("#a8b0b8"))

			_outline(img, outline)
			return ImageTexture.create_from_image(img)
		)
	)


static func get_cottage_building(variant: int = 0) -> Texture2D:
	return _get_cached("bldg_cottage_%d" % variant, func() -> Texture2D:
		return PixelArtFactory.load_first_or_fallback([
			"res://assets/sprites/buildings/harbor_cottage_%d.png" % variant,
			"res://assets/sprites/buildings/harbor_cottage.png",
		], func() -> Texture2D:
			var img := _make_img(124, 116)
			var outline := Color("#231c24")
			var roof := Color("#c75d46") if (variant == 0) else Color("#b86b42")
			var roof_dark := roof.darkened(0.26)
			var wall := Color("#ece4d3")
			var timber := Color("#6e4c36")

			for i in range(34):
				var pad: int = maxi(0, 18 - i / 2)
				_rect(img, 10 + pad, 20 + i, 104 - pad * 2, 1, roof if (i % 5 < 3) else roof_dark)
			_rect(img, 10, 54, 104, 5, roof_dark)
			_rect(img, 18, 59, 88, 51, wall)
			_rect(img, 18, 100, 88, 10, Color("#899199"))
			_rect(img, 18, 59, 6, 51, timber)
			_rect(img, 100, 59, 6, 51, timber)
			# 门与花窗
			_rect(img, 32, 76, 22, 34, Color("#6e4830"))
			_rect(img, 68, 74, 24, 18, timber)
			_rect(img, 71, 77, 18, 12, Color("#98d4eb"))
			_rect(img, 68, 92, 24, 5, Color("#569151"))
			_rect(img, 72, 91, 3, 3, Color("#f2c75c"))
			_rect(img, 82, 91, 3, 3, Color("#ef7b68"))
			_outline(img, outline)
			return ImageTexture.create_from_image(img)
		)
	)


static func get_market_stall(style: int = 0) -> Texture2D:
	return _get_cached("market_stall_%d" % style, func() -> Texture2D:
		var custom := PixelArtFactory.load_first_or_fallback([
			"res://assets/sprites/buildings/market_stall_%d.png" % style,
			"res://assets/sprites/buildings/market_stall.png",
		])
		if custom != null:
			return custom
		var img := _make_img(76, 60)
		var outline := Color("#231c24")
		var stripe_a := Color("#d9574a") if (style == 0) else Color("#3e88b5")
		var stripe_b := Color("#f5ebd6")
		var wood := Color("#8a5c38")
		var wood_hi := Color("#b37f54")

		# 木立柱与货台
		_rect(img, 10, 22, 4, 32, wood)
		_rect(img, 62, 22, 4, 32, wood)
		_rect(img, 8, 36, 60, 18, wood)
		_rect(img, 8, 36, 60, 4, wood_hi)
		# 货品（水果 / 鱼筐 / 草药瓶）
		if style == 0:
			_ellipse(img, 22, 33, 6, 4, Color("#ef6b56"))
			_ellipse(img, 38, 33, 6, 4, Color("#f2c957"))
			_ellipse(img, 54, 33, 6, 4, Color("#73c462"))
		else:
			_rect(img, 16, 29, 14, 7, Color("#74c7eb"))
			_rect(img, 34, 28, 10, 8, Color("#e8b85b"))
			_rect(img, 48, 29, 12, 7, Color("#94e0c2"))
		# 条纹遮阳篷
		for s in range(8):
			_rect(img, 6 + s * 8, 10, 8, 14, stripe_a if (s % 2 == 0) else stripe_b)
		_rect(img, 6, 22, 64, 3, stripe_a.darkened(0.2))

		_outline(img, outline)
		return ImageTexture.create_from_image(img)
	)


# -----------------------------------------------------------------------------
# 广场喷泉 / 蓝晶矿簇 / 路灯 / 渔船 / 室内红炉与铁砧
# -----------------------------------------------------------------------------
static func get_fountain_frame(frame_idx: int = 0) -> Texture2D:
	var f: int = frame_idx % 4
	return _get_cached("fountain_%d" % f, func() -> Texture2D:
		var custom := PixelArtFactory.load_first_or_fallback([
			"res://assets/sprites/props/fountain_%d.png" % f,
			"res://assets/sprites/props/fountain_%d.png" % (f % 2),
			"res://assets/sprites/props/fountain.png",
		])
		if custom != null:
			return custom
		var img := _make_img(76, 68)
		var outline := Color("#232b36")
		var stone_dark := Color("#768291")
		var stone_mid := Color("#a8b2bd")
		var stone_hi := Color("#d7dfe6")
		var water := Color("#5bb8e6")
		var foam := Color("#dffaff")

		# 外圈水池
		_ellipse(img, 38, 46, 32, 16, stone_dark)
		_ellipse(img, 38, 43, 30, 14, stone_hi)
		_ellipse(img, 38, 44, 25, 11, water)
		# 中央立柱与托盘
		_rect(img, 33, 24, 10, 22, stone_mid)
		_ellipse(img, 38, 25, 13, 5, stone_hi)
		_ellipse(img, 38, 25, 10, 3, water)
		_rect(img, 36, 15, 4, 10, stone_hi)

		# 动态水柱与水花
		var shift: int = 0 if (frame_idx % 2 == 0) else 2
		_rect(img, 36, 8 + shift, 4, 9, foam)
		_rect(img, 30 - shift, 12, 6, 3, foam)
		_rect(img, 40 + shift, 12, 6, 3, foam)
		_rect(img, 26, 26 + shift, 3, 14, Color(0.84, 0.97, 1.0, 0.85))
		_rect(img, 47, 26 + (2 - shift), 3, 14, Color(0.84, 0.97, 1.0, 0.85))
		_ellipse(img, 26, 44, 4 + shift * 0.5, 2, foam)
		_ellipse(img, 48, 44, 4 + (2 - shift) * 0.5, 2, foam)

		_outline(img, outline)
		return ImageTexture.create_from_image(img)
	)


static func get_ore_vein_texture(depleted: bool = false) -> Texture2D:
	return _get_cached("ore_vein_%s" % str(depleted), func() -> Texture2D:
		var custom := PixelArtFactory.load_or_fallback("res://assets/sprites/props/ore_vein_depleted.png" if depleted else "res://assets/sprites/props/ore_vein.png")
		if custom != null:
			return custom
		var img := _make_img(42, 40)
		var outline := Color("#1f2733")
		# 岩石基座
		_ellipse(img, 21, 28, 15, 9, Color("#687380"))
		_ellipse(img, 19, 25, 12, 7, Color("#8c98a6"))
		if not depleted:
			# 发光蓝晶矿簇晶柱
			_rect(img, 18, 6, 6, 20, Color("#49d2ff"))
			_rect(img, 19, 8, 2, 13, Color("#e4ffff"))
			_rect(img, 11, 13, 6, 14, Color("#2f9acc"))
			_rect(img, 12, 15, 2, 8, Color("#99f2ff"))
			_rect(img, 25, 11, 6, 15, Color("#68e8ff"))
			_rect(img, 26, 13, 2, 9, Color("#e4ffff"))
			_rect(img, 15, 4, 2, 2, Color("#fff5a8"))
			_rect(img, 29, 8, 2, 2, Color("#fff5a8"))
		else:
			_rect(img, 14, 22, 4, 3, Color("#497b96"))
			_rect(img, 23, 23, 5, 3, Color("#497b96"))
		_outline(img, outline)
		return ImageTexture.create_from_image(img)
	)


static func get_lamp_post() -> Texture2D:
	return _get_cached("harbor_lamp", func() -> Texture2D:
		var custom := PixelArtFactory.load_or_fallback("res://assets/sprites/props/harbor_lamp.png")
		if custom != null:
			return custom
		var img := _make_img(24, 56)
		var iron := Color("#3b434f")
		_rect(img, 9, 46, 6, 6, iron)
		_rect(img, 11, 16, 2, 32, iron)
		_rect(img, 8, 14, 8, 3, iron)
		_rect(img, 9, 6, 6, 8, Color("#ffdf78"))
		_rect(img, 10, 8, 4, 4, Color("#fff8d4"))
		_rect(img, 8, 4, 8, 3, iron)
		_outline(img, Color("#1e2229"))
		return ImageTexture.create_from_image(img)
	)


static func get_harbor_boat() -> Texture2D:
	return _get_cached("harbor_boat", func() -> Texture2D:
		var custom := PixelArtFactory.load_or_fallback("res://assets/sprites/props/harbor_boat.png")
		if custom != null:
			return custom
		var img := _make_img(76, 38)
		_ellipse(img, 38, 22, 30, 11, Color("#784d30"))
		_ellipse(img, 38, 20, 26, 8, Color("#a16e47"))
		_ellipse(img, 38, 20, 21, 6, Color("#5c3a24"))
		_rect(img, 26, 16, 4, 9, Color("#c7976b"))
		_rect(img, 46, 16, 4, 9, Color("#c7976b"))
		_rect(img, 10, 19, 6, 4, Color("#d9574a"))
		_outline(img, Color("#231c24"))
		return ImageTexture.create_from_image(img)
	)


static func get_bench_texture() -> Texture2D:
	return _get_cached("harbor_bench", func() -> Texture2D:
		var custom := PixelArtFactory.load_or_fallback("res://assets/sprites/props/bench.png")
		if custom != null:
			return custom
		var img := _make_img(48, 28)
		var wood := Color("#9c6b43")
		var hi := Color("#bf8b5c")
		var iron := Color("#3b434f")
		_rect(img, 6, 7, 36, 6, hi)
		_rect(img, 6, 14, 36, 5, wood)
		_rect(img, 8, 12, 3, 13, iron)
		_rect(img, 37, 12, 3, 13, iron)
		_outline(img, Color("#231c24"))
		return ImageTexture.create_from_image(img)
	)


static func get_red_furnace_frame(lit: bool, frame_idx: int = 0) -> Texture2D:
	var f: int = (frame_idx % 3) if lit else (frame_idx % 2)
	return _get_cached("red_furnace_%s_%d" % [str(lit), f], func() -> Texture2D:
		var st := "lit" if lit else "dim"
		var custom := PixelArtFactory.load_first_or_fallback([
			"res://assets/sprites/interiors/red_furnace_%s_%d.png" % [st, f],
			"res://assets/sprites/interiors/red_furnace_%s_%d.png" % [st, f % 2],
			"res://assets/sprites/interiors/red_furnace_%s.png" % st,
		])
		if custom != null:
			return custom
		var img := _make_img(80, 74)
		var stone := Color("#666c75")
		var stone_hi := Color("#8a919c")
		var stone_dark := Color("#454a52")
		_rect(img, 10, 14, 60, 56, stone)
		_rect(img, 10, 14, 60, 8, stone_hi)
		_rect(img, 22, 4, 36, 14, stone_dark)
		_rect(img, 22, 34, 36, 30, Color("#241918"))
		if lit:
			var f_h: int = 22 if (frame_idx % 2 == 0) else 18
			_ellipse(img, 40, 54, 15, 10, Color("#e8532a"))
			_ellipse(img, 40, 54 - f_h * 0.25, 11, f_h * 0.45, Color("#ff9e36"))
			_ellipse(img, 40, 55, 6, 6, Color("#fff29c"))
			_rect(img, 16, 48, 4, 3, Color("#ffae42"))
			_rect(img, 60, 44, 4, 3, Color("#ffae42"))
		else:
			_ellipse(img, 40, 58, 12, 5, Color("#592b24"))
			_rect(img, 35, 57, 4, 2, Color("#c74c2c"))
			_rect(img, 43, 56, 3, 2, Color("#d96a36"))
		_outline(img, Color("#1f191c"))
		return ImageTexture.create_from_image(img)
	)


static func get_anvil_texture() -> Texture2D:
	return _get_cached("forge_anvil", func() -> Texture2D:
		var custom := PixelArtFactory.load_or_fallback("res://assets/sprites/interiors/forge_anvil.png")
		if custom != null:
			return custom
		var img := _make_img(44, 36)
		# 木墩
		_rect(img, 12, 20, 20, 13, Color("#784d30"))
		_rect(img, 14, 20, 6, 12, Color("#996542"))
		# 铁砧
		_rect(img, 6, 11, 30, 6, Color("#596370"))
		_rect(img, 10, 10, 22, 3, Color("#9aa6b5"))
		_rect(img, 14, 17, 16, 5, Color("#414954"))
		_outline(img, Color("#1c2026"))
		return ImageTexture.create_from_image(img)
	)


static func get_weapon_rack_texture() -> Texture2D:
	return _get_cached("weapon_rack", func() -> Texture2D:
		var custom := PixelArtFactory.load_or_fallback("res://assets/sprites/interiors/weapon_rack.png")
		if custom != null:
			return custom
		var img := _make_img(56, 48)
		var wood := Color("#7a5034")
		_rect(img, 6, 8, 44, 5, wood)
		_rect(img, 6, 36, 44, 5, wood)
		_rect(img, 10, 8, 4, 34, wood)
		_rect(img, 42, 8, 4, 34, wood)
		# 陈列长剑与蓝晶短弓
		_rect(img, 18, 12, 3, 24, Color("#d4e6f7"))
		_rect(img, 15, 29, 9, 2, Color("#f2cf66"))
		_rect(img, 28, 10, 4, 26, Color("#7ef5ff"))
		_rect(img, 25, 30, 10, 2, Color("#f2cf66"))
		_rect(img, 37, 14, 2, 20, Color("#b8824f"))
		_outline(img, Color("#1f1a1d"))
		return ImageTexture.create_from_image(img)
	)


static func get_door_mat_texture() -> Texture2D:
	return _get_cached("door_mat", func() -> Texture2D:
		var custom := PixelArtFactory.load_or_fallback("res://assets/sprites/interiors/door_mat.png")
		if custom != null:
			return custom
		var img := _make_img(44, 20)
		_rect(img, 2, 2, 40, 16, Color("#8f4739"))
		_rect(img, 5, 5, 34, 10, Color("#b8624d"))
		_rect(img, 8, 7, 28, 6, Color("#e8c374"))
		_outline(img, Color("#2b1c1c"))
		return ImageTexture.create_from_image(img)
	)


# -----------------------------------------------------------------------------
# NPC 大世界角色帧（64x64，脚底对齐 y=54）与 128x128 半身像素立绘
# -----------------------------------------------------------------------------
static func get_npc_frame(npc_id: String, pose: String = "idle", frame_idx: int = 0) -> Texture2D:
	var f: int = frame_idx % 2
	var key := "npc_%s_%s_%d" % [npc_id, pose, f]
	return _get_cached(key, func() -> Texture2D:
		return PixelArtFactory.load_first_or_fallback([
			"res://assets/sprites/npcs/%s_%s_%d.png" % [npc_id, pose, f],
			"res://assets/sprites/npcs/%s_%s.png" % [npc_id, pose],
			"res://assets/sprites/npcs/%s.png" % npc_id,
		], func() -> Texture2D:
			var img := _make_img(64, 64)
			var outline := Color("#231c24")
			var bob: int = 1 if (frame_idx % 2 == 1) else 0
			var stride: int = (-2 if (frame_idx % 2 == 0) else 2) if pose == "walk" else 0
			var base_y: int = 54 + bob

			var skin := Color("#f0c9a8")
			var hair := Color("#5c4132")
			var top_c := Color("#d9ceb8")
			var apron_c := Color("#6b442d")
			var pants_c := Color("#465063")
			var hat_c := Color(0, 0, 0, 0)
			var has_beard := false

			match npc_id:
				"blacksmith":
					skin = Color("#e3ae88")
					hair = Color("#4d3328")
					top_c = Color("#d9c8b4")
					apron_c = Color("#6e3f28")
					pants_c = Color("#3d3a40")
					has_beard = true
				"merchant":
					hair = Color("#8f5236")
					top_c = Color("#f0e4cc")
					apron_c = Color("#468f88")
					pants_c = Color("#634c4c")
					hat_c = Color("#d96552")
				"fisherman":
					skin = Color("#dfad8a")
					hair = Color("#c8cfd6")
					top_c = Color("#d9a944")
					apron_c = Color("#3a5c7d")
					pants_c = Color("#38495c")
					hat_c = Color("#34506e")
					has_beard = true
				"sailor":
					hair = Color("#47352c")
					top_c = Color("#e8eff5")
					apron_c = Color("#3b73a8")
					pants_c = Color("#384a63")
					hat_c = Color("#cc4b42")

			var body_w: int = 16 if npc_id == "blacksmith" else 12
			var bx: int = 32 - body_w / 2
			# 双腿与靴子
			_rect(img, bx + 1, base_y - 14 + stride, 4, 8, pants_c)
			_rect(img, bx + 1, base_y - 6 + stride, 4, 6, Color("#4a3327"))
			_rect(img, bx + body_w - 5, base_y - 14 - stride, 4, 8, pants_c)
			_rect(img, bx + body_w - 5, base_y - 6 - stride, 4, 6, Color("#4a3327"))
			# 躯干与围裙/外套
			_rect(img, bx, base_y - 30, body_w, 17, top_c)
			_rect(img, bx + 2, base_y - 26, body_w - 4, 15, apron_c)
			_rect(img, bx - 3, base_y - 28, 3, 11, skin if npc_id == "blacksmith" else top_c)
			_rect(img, bx + body_w, base_y - 28, 3, 11, skin if npc_id == "blacksmith" else top_c)
			if npc_id == "blacksmith":
				# 铁匠手握锻锤
				_rect(img, bx + body_w + 1, base_y - 22, 3, 10, Color("#7d5438"))
				_rect(img, bx + body_w - 1, base_y - 25, 7, 5, Color("#6b7685"))
			# 头部
			var hy: int = base_y - 42
			_rect(img, 27, hy + 2, 10, 10, skin)
			_rect(img, 26, hy, 12, 5, hair)
			if hat_c.a > 0.1:
				_rect(img, 25, hy - 2, 14, 5, hat_c)
			if has_beard:
				_rect(img, 27, hy + 9, 10, 5, hair)
			_px(img, 29, hy + 6, outline)
			_px(img, 34, hy + 6, outline)

			_outline(img, outline)
			return ImageTexture.create_from_image(img)
		)
	)


static func get_npc_portrait(portrait_id: String, expression: String = "") -> Texture2D:
	var raw_id: String = portrait_id.strip_edges()
	if raw_id.is_empty():
		raw_id = "merchant"
	var expr: String = expression.strip_edges().to_lower()
	if expr == "default" or expr == "neutral":
		expr = ""

	# 优先按 <portrait_id>_<expression>.png 加载；若缺少差分图，自动退回默认 <portrait_id>.png
	var candidate_paths: Array = []
	var fallback_id: String = raw_id
	var fallback_expr: String = expr
	if not expr.is_empty():
		candidate_paths.append("res://assets/portraits/%s_%s.png" % [raw_id, expr])
		candidate_paths.append("res://assets/portraits/%s.png" % raw_id)
	else:
		candidate_paths.append("res://assets/portraits/%s.png" % raw_id)
		var last_us: int = raw_id.rfind("_")
		if last_us > 0 and last_us < raw_id.length() - 1:
			var prefix: String = raw_id.substr(0, last_us)
			var suffix: String = raw_id.substr(last_us + 1).to_lower()
			candidate_paths.append("res://assets/portraits/%s.png" % prefix)
			if not (raw_id in ["blacksmith", "merchant", "fisherman", "sailor"]) and (prefix in ["blacksmith", "merchant", "fisherman", "sailor"]):
				fallback_id = prefix
				fallback_expr = "" if (suffix == "default" or suffix == "neutral") else suffix

	var cache_key: String = "portrait_%s" % raw_id if expr.is_empty() else "portrait_%s__%s" % [raw_id, expr]
	return _get_cached(cache_key, func() -> Texture2D:
		return PixelArtFactory.load_first_or_fallback(candidate_paths, func() -> Texture2D:
			# 方案 B：128x160（64x80 Nearest 2x）透明底破框半身立绘，完整双肩不裁边，底边自然延伸至 y=80 贴齐对话框底框
			var img := _make_img(64, 80)
			var outline := Color("#231c24")

			var skin := Color("#ebb894")
			var skin_sh := Color("#c98f6d")
			var hair := Color("#4f3428")
			var cloth := Color("#d9c8b4")
			var cloth_sh := Color("#b5a089")
			var accent := Color("#734229")
			var accent_hi := Color("#91593b")
			var beard := false
			var hat_col := Color(0, 0, 0, 0)
			var shoulder_rx: float = 19.0

			match fallback_id:
				"blacksmith":
					skin = Color("#e3a882")
					skin_sh = Color("#bd7f5b")
					hair = Color("#4a3026")
					cloth = Color("#d9c5ad")
					cloth_sh = Color("#b39b82")
					accent = Color("#6e3d26")
					accent_hi = Color("#8c5236")
					beard = true
					shoulder_rx = 22.0
				"merchant":
					skin = Color("#f5cfb2")
					skin_sh = Color("#d4a487")
					hair = Color("#945436")
					cloth = Color("#f2e6cf")
					cloth_sh = Color("#cfbfa4")
					accent = Color("#428f87")
					accent_hi = Color("#5ab0a7")
					hat_col = Color("#d96552")
					shoulder_rx = 18.0
				"fisherman":
					skin = Color("#dea784")
					skin_sh = Color("#b57f60")
					hair = Color("#cdd4db")
					cloth = Color("#d9a944")
					cloth_sh = Color("#b3842d")
					accent = Color("#365a7d")
					accent_hi = Color("#4a759e")
					hat_col = Color("#324e6e")
					beard = true
					shoulder_rx = 20.0
				"sailor":
					skin = Color("#f2cba8")
					skin_sh = Color("#cfa17e")
					hair = Color("#47342b")
					cloth = Color("#ebf2f7")
					cloth_sh = Color("#c4d3e0")
					accent = Color("#376fa6")
					accent_hi = Color("#4d8bc7")
					hat_col = Color("#cc4b42")
					shoulder_rx = 17.5

			# 巴尔多专属：右肩后扛着的钢头锻锤（不裁出边界）
			if fallback_id == "blacksmith":
				_rect(img, 45, 22, 4, 34, Color("#7d5438"))
				_rect(img, 46, 22, 1, 34, Color("#9e6e4d"))
				_rect(img, 40, 15, 14, 9, Color("#5b6573"))
				_rect(img, 41, 16, 12, 3, Color("#8894a6"))

			# 完整双肩与手臂（留出左右边距绝不裁肩，底边平齐收口至 y=80）
			_ellipse(img, 32, 60, shoulder_rx, 15, cloth)
			_ellipse(img, 32, 64, shoulder_rx - 1.5, 13, cloth_sh)
			var torso_w: int = int(shoulder_rx * 1.65)
			var torso_x: int = 32 - torso_w / 2
			_rect(img, torso_x, 56, torso_w, 24, cloth)
			_rect(img, torso_x, 60, 4, 20, cloth_sh)
			_rect(img, torso_x + torso_w - 4, 60, 4, 20, cloth_sh)

			# 服饰主色层（围裙 / 披肩 / 海魂条纹）
			if fallback_id == "sailor":
				for sy in range(56, 80, 6):
					_rect(img, torso_x + 3, sy, torso_w - 6, 3, accent)
				# 水手蓝领巾
				_rect(img, 24, 48, 16, 6, accent)
				_rect(img, 28, 54, 8, 5, Color("#cc4b42"))
			else:
				_rect(img, 20, 52, 24, 28, accent)
				_rect(img, 22, 52, 20, 4, accent_hi)
				_rect(img, 22, 47, 4, 8, accent)
				_rect(img, 38, 47, 4, 8, accent)

			# 玛尔塔专属：胸前捧着的松林草药与暖光小药包
			if fallback_id == "merchant":
				_ellipse(img, 24, 68, 6, 5, Color("#499e68"))
				_ellipse(img, 27, 65, 5, 4, Color("#70c47e"))
				_rect(img, 22, 70, 9, 6, Color("#b8824f"))

			# 颈部与头部（y=14..45，上方留 8px+ 呼吸余量）
			_rect(img, 27, 41, 10, 10, skin_sh)
			_ellipse(img, 32, 29, 12.5, 13.5, skin)
			_ellipse(img, 32, 35, 11.5, 7.5, skin_sh)
			_ellipse(img, 32, 28, 10.5, 10.5, skin)

			# 头发与侧鬓
			_ellipse(img, 32, 18, 13.5, 7.0, hair)
			_rect(img, 19, 19, 4, 12, hair)
			_rect(img, 41, 19, 4, 12, hair)
			if fallback_id == "merchant":
				_ellipse(img, 44, 29, 4, 6, hair)
				_ellipse(img, 20, 29, 4, 6, hair)

			# 帽子/头巾
			if hat_col.a > 0.1:
				_ellipse(img, 32, 14, 15.0, 6.0, hat_col)
				_rect(img, 17, 15, 30, 4, hat_col.darkened(0.18))
				if fallback_id == "sailor":
					_rect(img, 28, 12, 8, 2, Color("#ffe082"))

			# 眉眼与表情（占位图同步区分基础情绪，方便入库真图前直接验货逐句切表情）
			match fallback_expr:
				"laugh":
					_rect(img, 24, 24, 5, 2, hair)
					_rect(img, 35, 24, 5, 2, hair)
					_rect(img, 24, 28, 5, 1, outline)
					_px(img, 25, 27, outline)
					_px(img, 27, 27, outline)
					_rect(img, 35, 28, 5, 1, outline)
					_px(img, 36, 27, outline)
					_px(img, 38, 27, outline)
				"worried":
					_rect(img, 24, 26, 3, 2, hair)
					_rect(img, 27, 25, 2, 2, hair)
					_rect(img, 35, 25, 2, 2, hair)
					_rect(img, 37, 26, 3, 2, hair)
					_rect(img, 25, 29, 3, 2, outline)
					_rect(img, 36, 29, 3, 2, outline)
					_px(img, 25, 29, Color.WHITE)
					_px(img, 36, 29, Color.WHITE)
				"surprised":
					_rect(img, 24, 23, 5, 2, hair)
					_rect(img, 35, 23, 5, 2, hair)
					_rect(img, 25, 27, 3, 4, outline)
					_rect(img, 36, 27, 3, 4, outline)
					_px(img, 25, 28, Color.WHITE)
					_px(img, 36, 28, Color.WHITE)
				"serious":
					_rect(img, 24, 25, 3, 2, hair)
					_rect(img, 27, 26, 3, 2, hair)
					_rect(img, 34, 26, 3, 2, hair)
					_rect(img, 37, 25, 3, 2, hair)
					_rect(img, 25, 29, 3, 2, outline)
					_rect(img, 36, 29, 3, 2, outline)
					_px(img, 26, 29, Color.WHITE)
					_px(img, 37, 29, Color.WHITE)
				_:
					_rect(img, 24, 25, 5, 2, hair)
					_rect(img, 35, 25, 5, 2, hair)
					_rect(img, 25, 28, 3, 3, outline)
					_rect(img, 36, 28, 3, 3, outline)
					_px(img, 25, 28, Color.WHITE)
					_px(img, 36, 28, Color.WHITE)

			if beard:
				_ellipse(img, 32, 40, 12.5, 8.0, hair)
				_ellipse(img, 32, 37, 8.5, 3.8, hair.lightened(0.14))
				match fallback_expr:
					"laugh":
						_rect(img, 27, 35, 10, 4, outline)
						_rect(img, 28, 36, 8, 2, Color.WHITE)
					"surprised":
						_rect(img, 29, 35, 6, 4, outline)
						_rect(img, 30, 36, 4, 2, Color("#e8a898"))
					"worried":
						_rect(img, 29, 37, 6, 1, outline)
					"serious":
						_rect(img, 28, 36, 8, 1, outline)
					_:
						_rect(img, 28, 36, 8, 2, Color("#f5dcd0"))
			else:
				_rect(img, 29, 35, 6, 2, Color("#b56357"))

			# 统一 1px 深暖紫褐外描边（立绘叠在地图与对话框上轮廓分明）
			_outline(img, outline)
			# 清除底边 y=79 水平外描边，让半身自然贴齐对话框底沿不露硬框线
			for x in range(64):
				if img.get_pixel(x, 78).a > 0.5:
					img.set_pixel(x, 79, img.get_pixel(x, 78))

			img.resize(128, 160, Image.INTERPOLATE_NEAREST)
			return ImageTexture.create_from_image(img)
		)
	)
