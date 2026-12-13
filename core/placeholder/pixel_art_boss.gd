class_name PixelArtBoss
extends RefCounted
## 古林守卫树精小 Boss、地刺陷阱与古林祭坛程序像素占位图工厂
## 后期只要将 AI 生图的真实 PNG 放入 res://assets/sprites/enemies/ 对应路径，load_or_fallback 会自动优先加载真图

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


static func _outline_image(img: Image, outline_color: Color) -> void:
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
						img.set_pixel(x, y, outline_color)
						break


# -----------------------------------------------------------------------------
# 古林守卫 · 苍苔树精 Boss：96x96 画布，盘根脚底锚定于 y=84
# pose: "dormant" | "idle" | "walk" | "telegraph_slam" | "attack_slam" | "cast"
# -----------------------------------------------------------------------------
static func get_treant_boss_frame(pose: String = "idle", frame_idx: int = 0, enraged: bool = false) -> Texture2D:
	var f: int = (frame_idx % 4) if pose == "walk" else ((frame_idx % 2) if pose == "idle" else 0)
	var key := "treant_boss_%s_%d_%s" % [pose, f, str(enraged)]
	return _get_cached(key, func() -> Texture2D:
		var paths: Array = []
		if enraged:
			paths.append("res://assets/sprites/enemies/treant_boss_%s_enraged_%d.png" % [pose, f])
			paths.append("res://assets/sprites/enemies/treant_boss_%s_enraged.png" % pose)
		paths.append("res://assets/sprites/enemies/treant_boss_%s_%d.png" % [pose, f])
		paths.append("res://assets/sprites/enemies/treant_boss_%s.png" % pose)
		paths.append("res://assets/sprites/enemies/treant_boss.png")
		return PixelArtFactory.load_first_or_fallback(paths, func() -> Texture2D:
			var img := _make_img(96, 96)
			var outline := Color("#1a1e1d")
			var bark_dark := Color("#422d22") if not enraged else Color("#4a251d")
			var bark_mid := Color("#634433") if not enraged else Color("#6e3929")
			var bark_hi := Color("#855e47") if not enraged else Color("#94543d")
			var moss_dark := Color("#29543e") if not enraged else Color("#523a29")
			var moss_mid := Color("#428255") if not enraged else Color("#7d4f32")
			var moss_hi := Color("#74bd68") if not enraged else Color("#c77b40")
			var rune_glow := Color("#ff5b3b") if (enraged or pose == "telegraph_slam" or pose == "cast") else Color("#68f2b8")
			var rune_core := Color("#ffe680") if (enraged or pose == "telegraph_slam" or pose == "cast") else Color("#d9fff0")

			var bob: int = 0
			var step_l: int = 0
			var step_r: int = 0
			if pose == "walk":
				var s: int = frame_idx % 4
				bob = -1 if (s == 1 or s == 3) else 1
				step_l = [-3, 0, 3, 0][s]
				step_r = [3, 0, -3, 0][s]
			elif pose == "idle":
				bob = 1 if (frame_idx % 2 == 1) else 0
			elif pose == "telegraph_slam":
				bob = -3
			elif pose == "attack_slam":
				bob = 4
			elif pose == "cast":
				bob = 2

			var base_y: int = 84 + bob

			# 1. 粗壮盘根双足
			_rect(img, 26, base_y - 16 + step_l, 14, 15, bark_dark)
			_rect(img, 28, base_y - 16 + step_l, 8, 13, bark_mid)
			_rect(img, 21, base_y - 5 + step_l, 18, 5, bark_dark)
			_rect(img, 56, base_y - 16 + step_r, 14, 15, bark_dark)
			_rect(img, 58, base_y - 16 + step_r, 8, 13, bark_mid)
			_rect(img, 57, base_y - 5 + step_r, 18, 5, bark_dark)

			# 2. 厚重古木躯干
			_rect(img, 26, base_y - 54, 44, 42, bark_mid)
			_rect(img, 26, base_y - 54, 10, 42, bark_hi)
			_rect(img, 58, base_y - 54, 12, 42, bark_dark)
			# 纵向树皮刻痕
			for bx in [34, 44, 54]:
				_rect(img, bx, base_y - 49, 2, 32, bark_dark)

			# 3. 胸口古神木心符文槽
			_ellipse(img, 48.0, float(base_y - 31), 8.0, 9.0, bark_dark)
			if pose != "dormant":
				_ellipse(img, 48.0, float(base_y - 31), 5.5, 6.5, rune_glow)
				_ellipse(img, 48.0, float(base_y - 31), 2.5, 3.5, rune_core)
			else:
				_ellipse(img, 48.0, float(base_y - 31), 4.0, 5.0, Color("#3a6654"))

			# 4. 左右巨木臂膀（随招式姿态大幅变化以增强动作读招）
			if pose == "telegraph_slam":
				# 高举巨木右臂蓄力，带赤红符文环
				_rect(img, 14, base_y - 46, 13, 28, bark_dark)
				_rect(img, 15, base_y - 45, 7, 24, bark_mid)
				_rect(img, 69, base_y - 78, 16, 34, bark_mid)
				_rect(img, 71, base_y - 76, 6, 28, bark_hi)
				_rect(img, 67, base_y - 80, 20, 12, bark_dark)
				_rect(img, 71, base_y - 77, 12, 5, rune_glow)
				_rect(img, 74, base_y - 76, 6, 3, rune_core)
			elif pose == "attack_slam":
				# 双臂前压猛砸地面
				_rect(img, 12, base_y - 36, 15, 34, bark_mid)
				_rect(img, 10, base_y - 10, 20, 10, bark_dark)
				_rect(img, 69, base_y - 34, 17, 36, bark_mid)
				_rect(img, 66, base_y - 10, 24, 11, bark_dark)
				_rect(img, 70, base_y - 8, 16, 4, rune_glow)
			elif pose == "cast":
				# 双臂向外张开扎入大地引导荆棘与震怒共鸣环
				_rect(img, 8, base_y - 46, 18, 14, bark_mid)
				_rect(img, 6, base_y - 34, 12, 26, bark_dark)
				_rect(img, 9, base_y - 24, 5, 10, rune_glow)
				_rect(img, 70, base_y - 46, 18, 14, bark_mid)
				_rect(img, 78, base_y - 34, 12, 26, bark_dark)
				_rect(img, 81, base_y - 24, 5, 10, rune_glow)
			else:
				# 沉稳垂立巨臂 + 肩苔
				_rect(img, 13, base_y - 48, 13, 30, bark_mid)
				_rect(img, 14, base_y - 48, 5, 26, bark_hi)
				_rect(img, 11, base_y - 22, 16, 10, bark_dark)
				_rect(img, 70, base_y - 48, 13, 30, bark_mid)
				_rect(img, 76, base_y - 48, 6, 28, bark_dark)
				_rect(img, 69, base_y - 22, 16, 10, bark_dark)

			# 5. 层叠苍苔树冠与双角枝丫
			_rect(img, 24, base_y - 76, 6, 18, bark_mid)
			_rect(img, 66, base_y - 76, 6, 18, bark_dark)
			_ellipse(img, 48.0, float(base_y - 58), 30.0, 14.0, moss_dark)
			_ellipse(img, 47.0, float(base_y - 61), 26.0, 12.0, moss_mid)
			_ellipse(img, 38.0, float(base_y - 66), 14.0, 8.0, moss_hi)
			_ellipse(img, 58.0, float(base_y - 64), 12.0, 7.0, moss_mid)
			_ellipse(img, 48.0, float(base_y - 71), 16.0, 8.0, moss_hi)
			# 肩部垂苔
			_rect(img, 14, base_y - 50, 12, 6, moss_mid)
			_rect(img, 70, base_y - 50, 12, 6, moss_dark)

			# 6. 古木面孔与发光双目
			_rect(img, 36, base_y - 46, 24, 10, bark_dark)
			if pose != "dormant":
				_rect(img, 39, base_y - 43, 5, 4, rune_glow)
				_rect(img, 40, base_y - 42, 3, 2, rune_core)
				_rect(img, 52, base_y - 43, 5, 4, rune_glow)
				_rect(img, 53, base_y - 42, 3, 2, rune_core)
			else:
				_rect(img, 39, base_y - 42, 5, 2, Color("#2b3630"))
				_rect(img, 52, base_y - 42, 5, 2, Color("#2b3630"))

			_outline_image(img, outline)
			return ImageTexture.create_from_image(img)
		)
	)


static func get_root_spike_texture(erupted: bool = true, enraged: bool = false) -> Texture2D:
	var key := "root_spike_%s_%s" % [str(erupted), str(enraged)]
	return _get_cached(key, func() -> Texture2D:
		var st := "erupted" if erupted else "warn"
		var paths: Array = []
		if enraged:
			paths.append("res://assets/sprites/props/root_spike_%s_enraged.png" % st)
		paths.append("res://assets/sprites/props/root_spike_%s.png" % st)
		var custom := PixelArtFactory.load_first_or_fallback(paths)
		if custom != null:
			return custom
		var img := _make_img(36, 44)
		var outline := Color("#1c1a1c")
		var bark := Color("#6b3c2c") if enraged else Color("#5c4331")
		var bark_hi := Color("#99583d") if enraged else Color("#856349")
		var glow := Color("#ff6b3d") if enraged else Color("#7ef5a8")

		if not erupted:
			# 破土前的裂纹与蓄力根芽
			_ellipse(img, 18.0, 35.0, 11.0, 4.5, Color(0.18, 0.13, 0.10, 0.78))
			_rect(img, 13, 33, 10, 2, glow)
			_rect(img, 16, 29, 4, 6, bark)
			_px(img, 17, 28, glow)
			return ImageTexture.create_from_image(img)

		# 破土冲出的尖锐荆棘树根
		_ellipse(img, 18.0, 37.0, 12.0, 4.5, Color(0.24, 0.17, 0.13, 0.9))
		# 左侧斜刺
		_rect(img, 8, 22, 5, 15, bark)
		_rect(img, 9, 17, 3, 7, bark_hi)
		# 右侧斜刺
		_rect(img, 23, 24, 5, 13, bark)
		_rect(img, 24, 19, 3, 7, bark_hi)
		# 主干巨刺
		_rect(img, 14, 12, 8, 26, bark)
		_rect(img, 15, 10, 4, 24, bark_hi)
		_rect(img, 16, 5, 4, 8, bark_hi)
		_rect(img, 17, 2, 2, 5, glow)
		# 缠绕发光荆棘纹
		_rect(img, 13, 20, 10, 2, glow)
		_rect(img, 12, 28, 12, 2, glow)
		_outline_image(img, outline)
		return ImageTexture.create_from_image(img)
	)


static func get_ancient_altar_dais(purified: bool = false) -> Texture2D:
	var key := "ancient_altar_dais_%s" % str(purified)
	return _get_cached(key, func() -> Texture2D:
		var st := "purified" if purified else "dormant"
		var custom := PixelArtFactory.load_first_or_fallback([
			"res://assets/sprites/props/ancient_altar_dais_%s.png" % st,
			"res://assets/sprites/props/ancient_altar_dais.png",
		])
		if custom != null:
			return custom
		var img := _make_img(128, 96)
		var stone_dark := Color("#54616b")
		var stone_mid := Color("#78868f")
		var stone_hi := Color("#9ba8b0")
		var moss := Color("#4f8752")
		var rune := Color("#6bf0ff") if purified else Color("#d98b43")

		# 外层古石圆台
		_ellipse(img, 64.0, 48.0, 58.0, 40.0, stone_dark)
		_ellipse(img, 64.0, 46.0, 54.0, 36.0, stone_mid)
		_ellipse(img, 64.0, 46.0, 44.0, 29.0, stone_hi)
		_ellipse(img, 64.0, 46.0, 40.0, 26.0, stone_mid)

		# 古石符文十字与内环
		_rect(img, 62, 16, 4, 60, stone_dark)
		_rect(img, 20, 44, 88, 4, stone_dark)
		_ellipse(img, 64.0, 46.0, 18.0, 12.0, stone_dark)
		_ellipse(img, 64.0, 46.0, 14.0, 9.0, rune)
		_ellipse(img, 64.0, 46.0, 9.0, 6.0, stone_mid)

		# 边缘青苔点缀
		_ellipse(img, 22.0, 30.0, 7.0, 5.0, moss)
		_ellipse(img, 104.0, 62.0, 8.0, 5.0, moss)
		_ellipse(img, 36.0, 72.0, 9.0, 4.0, moss)
		_ellipse(img, 96.0, 24.0, 7.0, 4.0, moss)
		return ImageTexture.create_from_image(img)
	)


static func get_altar_totem(purified: bool = false) -> Texture2D:
	var key := "altar_totem_%s" % str(purified)
	return _get_cached(key, func() -> Texture2D:
		var st := "purified" if purified else "dormant"
		var custom := PixelArtFactory.load_first_or_fallback([
			"res://assets/sprites/props/altar_totem_%s.png" % st,
			"res://assets/sprites/props/altar_totem.png",
		])
		if custom != null:
			return custom
		var img := _make_img(48, 64)
		var outline := Color("#1f272e")
		var stone_dark := Color("#5b6673")
		var stone_mid := Color("#88949e")
		var stone_hi := Color("#b6c0c7")
		var rune := Color("#6bf0ff") if purified else Color("#ff944d")
		var rune_hi := Color("#e4ffff") if purified else Color("#ffe299")

		# 底座（y=58）
		_rect(img, 10, 50, 28, 8, stone_dark)
		_rect(img, 13, 47, 22, 5, stone_mid)
		# 古林图腾石柱
		_rect(img, 16, 14, 16, 35, stone_mid)
		_rect(img, 16, 14, 5, 34, stone_hi)
		_rect(img, 27, 15, 5, 34, stone_dark)
		_rect(img, 18, 9, 12, 6, stone_hi)
		# 发光古林核心棱晶
		_rect(img, 21, 20, 6, 16, rune)
		_rect(img, 23, 22, 2, 12, rune_hi)
		# 青苔
		_rect(img, 12, 46, 6, 3, Color("#568f51"))
		_rect(img, 28, 13, 5, 4, Color("#568f51"))
		_outline_image(img, outline)
		return ImageTexture.create_from_image(img)
	)
