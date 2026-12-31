class_name PixelArtFactory
extends RefCounted
## 程序化像素占位图生成器（严格对齐 32x32 瓦片 & 64x64 3~3.5 头身主角规格）
## 后期只要把 AI 生成的真实 PNG 放进 res://assets/sprites/ 对应路径，load_or_fallback 会自动优先加载真图。

static var _cache: Dictionary = {}


static func load_or_fallback(asset_path: String, fallback: Callable = Callable()) -> Texture2D:
	if not asset_path.is_empty() and ResourceLoader.exists(asset_path):
		var loaded := ResourceLoader.load(asset_path)
		if loaded is Texture2D:
			return loaded as Texture2D
	if fallback.is_valid():
		return fallback.call() as Texture2D
	return null


static func load_first_or_fallback(asset_paths: Array, fallback: Callable = Callable()) -> Texture2D:
	for raw_path in asset_paths:
		var path := str(raw_path)
		if not path.is_empty() and ResourceLoader.exists(path):
			var loaded := ResourceLoader.load(path)
			if loaded is Texture2D:
				return loaded as Texture2D
	if fallback.is_valid():
		return fallback.call() as Texture2D
	return null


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
# 主角占位图：64x64 画布，人物净高约 44px（3~3.5 头身红斗篷旅人），脚底位于 y=54
# dir: "down" | "up" | "side"（左向由 Sprite2D.flip_h 镜像）
# pose: "idle" | "walk" | "sprint" | "attack" | "aim" | "roll"
# -----------------------------------------------------------------------------
static func get_player_frame(dir: String, pose: String, frame_idx: int) -> Texture2D:
	var norm_idx: int = (frame_idx % 4) if (pose == "walk" or pose == "sprint") else ((frame_idx % 2) if (pose == "idle" or pose == "drink") else 0)
	var key := "player_%s_%s_%d" % [dir, pose, norm_idx]
	return _get_cached(key, func() -> Texture2D:
		var custom := load_first_or_fallback([
			"res://assets/sprites/player/player_%s_%s_%d.png" % [dir, pose, norm_idx],
			"res://assets/sprites/player/player_%s_%s.png" % [dir, pose],
		])
		if custom != null:
			return custom
		var img := _make_img(64, 64)
		var outline := Color("#231c24")
		var hair_dark := Color("#432f28")
		var hair_light := Color("#6b4a3d")
		var skin := Color("#f2cfb3")
		var skin_shade := Color("#d7a688")
		var cloak_main := Color("#b84339")
		var cloak_shade := Color("#852c27")
		var cloak_hi := Color("#d96658")
		var cloak_trim := Color("#e0bf73")
		var tunic := Color("#e5dac4")
		var tunic_shade := Color("#bfb096")
		var belt := Color("#6a4831")
		var pants := Color("#454e61")
		var boot := Color("#5b3b29")
		var boot_hi := Color("#7d563d")
		var sword_hilt := Color("#d8b663")
		var sword_blade := Color("#dce6f2")
		var bow_wood := Color("#8d5b34")
		var bow_string := Color("#e8eef5")

		var bob: int = 0
		var left_leg_y: int = 0
		var right_leg_y: int = 0
		var cape_sway: int = 0

		if pose == "sprint":
			# 专属前倾冲刺姿态：压低重心、大跨步摆腿、摆臂与水平狂飘的红斗篷
			var sp_step: int = frame_idx % 4
			var base_sy: int = 54 + ([2, 0, 2, 0][sp_step])
			if dir == "side":
				var front_x: int = [7, 2, -6, -1][sp_step]
				var back_x: int = [-7, -2, 6, 1][sp_step]
				var front_lift: int = [2, 0, 4, 2][sp_step]
				var back_lift: int = [4, 2, 2, 0][sp_step]
				var cape_wave: int = [0, -2, 1, -1][sp_step]

				# 水平向身后大幅拉飞的红斗篷（极强疾跑速度感记忆点）
				_rect(img, 10, base_sy - 29 + cape_wave, 19, 10, cloak_main)
				_rect(img, 6, base_sy - 26 + cape_wave, 11, 7, cloak_shade)
				_rect(img, 14, base_sy - 30 + cape_wave, 16, 4, cloak_hi)
				_rect(img, 7, base_sy - 21 + cape_wave, 14, 2, cloak_trim)
				_rect(img, 4, base_sy - 25 + cape_wave, 4, 4, cloak_main)

				# 后摆手臂
				var arm_back: int = -front_x / 2
				_rect(img, 27 + arm_back, base_sy - 23, 5, 4, tunic_shade)
				_rect(img, 25 + arm_back, base_sy - 21, 3, 3, skin_shade)

				# 后腿（大幅后蹬并微抬脚跟）
				_rect(img, 29 + back_x, base_sy - 14 - back_lift, 5, 8, pants.darkened(0.16))
				_rect(img, 28 + back_x, base_sy - 6 - back_lift, 6, 5, boot.darkened(0.1))
				# 前腿（大幅前跨）
				_rect(img, 32 + front_x, base_sy - 14 - front_lift, 5, 8, pants)
				_rect(img, 32 + front_x, base_sy - 6 - front_lift, 7, 5, boot)
				_rect(img, 34 + front_x, base_sy - 5 - front_lift, 3, 2, boot_hi)

				# 前倾压低的躯干（重心明显前移 +3px）
				_rect(img, 30, base_sy - 27, 10, 13, tunic)
				_rect(img, 29, base_sy - 27, 3, 13, tunic_shade)
				_rect(img, 30, base_sy - 17, 10, 3, belt)
				_rect(img, 36, base_sy - 17, 2, 3, cloak_trim)
				# 披肩前领
				_rect(img, 28, base_sy - 29, 13, 5, cloak_main)
				_rect(img, 30, base_sy - 29, 9, 2, cloak_hi)
				# 背剑斜露肩后
				_rect(img, 25, base_sy - 34, 4, 2, sword_hilt)
				_rect(img, 27, base_sy - 36, 2, 6, sword_hilt)

				# 前摆手臂
				var arm_front: int = front_x / 2
				_rect(img, 36 + arm_front, base_sy - 23, 6, 4, tunic)
				_rect(img, 41 + arm_front, base_sy - 22, 3, 3, skin)

				# 前探低伏的头部与向后飘飞的发尾
				var head_sy: int = base_sy - 38
				_rect(img, 34, head_sy + 2, 8, 8, skin)
				_rect(img, 34, head_sy + 7, 8, 3, skin_shade)
				_rect(img, 32, head_sy, 11, 5, hair_dark)
				_rect(img, 28, head_sy + 2 + cape_wave / 2, 6, 5, hair_dark)
				_rect(img, 35, head_sy + 1, 5, 2, hair_light)
				_px(img, 40, head_sy + 5, outline)
				_px(img, 40, head_sy + 6, outline)
			elif dir == "up":
				var l_kick: int = [-4, 0, 3, 1][sp_step]
				var r_kick: int = [3, 1, -4, 0][sp_step]
				var flare: int = [2, 4, 2, 4][sp_step]
				# 背剑
				_rect(img, 34, base_sy - 38, 2, 7, sword_hilt)
				_rect(img, 32, base_sy - 33, 6, 2, sword_hilt)
				# 大步交替双腿（明显抬脚跑动）
				_rect(img, 26, base_sy - 14 + l_kick, 5, 8, pants)
				_rect(img, 26, base_sy - 6 + l_kick, 5, 5, boot)
				_rect(img, 33, base_sy - 14 + r_kick, 5, 8, pants)
				_rect(img, 33, base_sy - 6 + r_kick, 5, 5, boot)
				# 摆动双肘
				_rect(img, 21, base_sy - 24 - l_kick / 2, 4, 6, tunic_shade)
				_rect(img, 39, base_sy - 24 - r_kick / 2, 4, 6, tunic)
				# 背面翻卷飞扬的宽大红斗篷
				_rect(img, 22 - flare / 2, base_sy - 29, 20 + flare, 16, cloak_main)
				_rect(img, 24, base_sy - 29, 7, 13, cloak_hi)
				_rect(img, 34, base_sy - 27, 7 + flare / 2, 14, cloak_shade)
				_rect(img, 20 - flare / 2, base_sy - 16, 24 + flare, 4, cloak_main)
				_rect(img, 21 - flare / 2, base_sy - 13, 22 + flare, 2, cloak_trim)
				# 低伏后脑勺
				var head_uy: int = base_sy - 39
				_rect(img, 27, head_uy, 10, 10, hair_dark)
				_rect(img, 28, head_uy + 1, 6, 4, hair_light)
				_rect(img, 25, head_uy + 4, 14, 4, hair_dark)
			else:
				var l_kick2: int = [-4, 0, 3, 1][sp_step]
				var r_kick2: int = [3, 1, -4, 0][sp_step]
				var cape_out: int = [3, 5, 3, 5][sp_step]
				# 背面扬起的红斗篷双翼（正面冲刺时在两侧大张翻飞）
				_rect(img, 18 - cape_out / 2, base_sy - 28, 10, 14, cloak_shade)
				_rect(img, 36 + cape_out / 2, base_sy - 28, 10, 14, cloak_main)
				_rect(img, 18 - cape_out / 2, base_sy - 15, 9, 2, cloak_trim)
				_rect(img, 37 + cape_out / 2, base_sy - 15, 9, 2, cloak_trim)
				# 大步交替腿
				_rect(img, 26, base_sy - 14 + l_kick2, 5, 8, pants)
				_rect(img, 26, base_sy - 6 + l_kick2, 5, 5, boot)
				_rect(img, 33, base_sy - 14 + r_kick2, 5, 8, pants)
				_rect(img, 33, base_sy - 6 + r_kick2, 5, 5, boot)
				# 压低前冲躯干与摆臂
				_rect(img, 25, base_sy - 27, 14, 13, tunic)
				_rect(img, 25, base_sy - 27, 3, 13, tunic_shade)
				_rect(img, 25, base_sy - 17, 14, 3, belt)
				_rect(img, 31, base_sy - 17, 2, 3, cloak_trim)
				_rect(img, 21, base_sy - 24 - l_kick2 / 2, 4, 6, tunic_shade)
				_rect(img, 39, base_sy - 24 - r_kick2 / 2, 4, 6, tunic)
				# 披肩前领
				_rect(img, 23, base_sy - 29, 18, 5, cloak_main)
				_rect(img, 25, base_sy - 29, 8, 3, cloak_hi)
				# 前倾压低头部
				var head_dy: int = base_sy - 38
				_rect(img, 28, head_dy + 2, 8, 8, skin)
				_rect(img, 28, head_dy + 8, 8, 2, skin_shade)
				_rect(img, 26, head_dy, 12, 5, hair_dark)
				_rect(img, 24, head_dy + 2, 3, 5, hair_dark)
				_rect(img, 37, head_dy + 2, 3, 5, hair_dark)
				_rect(img, 29, head_dy + 1, 5, 2, hair_light)
				_px(img, 29, head_dy + 6, outline)
				_px(img, 29, head_dy + 7, outline)
				_px(img, 34, head_dy + 6, outline)
				_px(img, 34, head_dy + 7, outline)

			_outline_image(img, outline)
			return ImageTexture.create_from_image(img)

		if pose == "idle":
			bob = 1 if (frame_idx % 2 == 1) else 0
			cape_sway = 1 if (frame_idx % 2 == 1) else 0
		elif pose == "walk":
			var step: int = frame_idx % 4
			bob = -1 if (step == 1 or step == 3) else 0
			if step == 0:
				left_leg_y = -2
				right_leg_y = 1
				cape_sway = -1
			elif step == 2:
				left_leg_y = 1
				right_leg_y = -2
				cape_sway = 2
			else:
				cape_sway = 1
		elif pose == "attack":
			bob = 2
			cape_sway = 4
		elif pose == "aim":
			bob = 1
			cape_sway = 2
		elif pose == "drink":
			bob = 1 if (frame_idx % 2 == 1) else 0
			cape_sway = 1
		elif pose == "roll":
			# 翻滚收身冲刺剪影（更紧凑向前倾斜）
			_ellipse(img, 32, 41, 11, 9, cloak_main)
			_ellipse(img, 30, 39, 9, 6, cloak_hi)
			_ellipse(img, 34, 44, 9, 6, cloak_shade)
			_rect(img, 24, 34, 7, 5, hair_dark)
			_rect(img, 22, 43, 6, 3, cloak_trim)
			_rect(img, 36, 45, 7, 4, boot)
			_outline_image(img, outline)
			return ImageTexture.create_from_image(img)

		var base_y: int = 54 + bob

		# 背负长剑剑柄（站立/移动时露在肩后）
		if pose != "attack":
			_rect(img, 35, base_y - 40, 2, 7, sword_hilt)
			_rect(img, 33, base_y - 35, 6, 2, sword_hilt)
			if dir == "up":
				_rect(img, 32, base_y - 33, 3, 18, sword_blade)

		# 腿与靴子（修长腿部约 16px）
		if dir == "side":
			var stride: int = 0
			if pose == "walk":
				stride = [-3, 0, 3, 0][frame_idx % 4]
			# 后腿
			_rect(img, 29 - stride, base_y - 15, 4, 9, pants.darkened(0.15))
			_rect(img, 29 - stride, base_y - 6, 5, 6, boot.darkened(0.1))
			# 前腿
			_rect(img, 31 + stride, base_y - 15, 4, 9, pants)
			_rect(img, 31 + stride, base_y - 6, 6, 6, boot)
			_rect(img, 32 + stride, base_y - 5, 3, 2, boot_hi)
		else:
			# 左腿
			_rect(img, 27, base_y - 15 + left_leg_y, 4, 9, pants)
			_rect(img, 27, base_y - 6 + left_leg_y, 4, 6, boot)
			_rect(img, 28, base_y - 5 + left_leg_y, 2, 2, boot_hi)
			# 右腿
			_rect(img, 33, base_y - 15 + right_leg_y, 4, 9, pants)
			_rect(img, 33, base_y - 6 + right_leg_y, 4, 6, boot)
			_rect(img, 34, base_y - 5 + right_leg_y, 2, 2, boot_hi)

		# 躯干（亚麻外衣 + 皮带）
		if dir == "side":
			_rect(img, 28, base_y - 30, 9, 15, tunic)
			_rect(img, 28, base_y - 30, 3, 15, tunic_shade)
			_rect(img, 28, base_y - 18, 9, 3, belt)
			_rect(img, 33, base_y - 18, 2, 3, cloak_trim)
		else:
			_rect(img, 26, base_y - 30, 12, 15, tunic)
			_rect(img, 26, base_y - 30, 3, 15, tunic_shade)
			_rect(img, 26, base_y - 18, 12, 3, belt)
			_rect(img, 31, base_y - 18, 2, 3, cloak_trim)

		# 飘逸红褐色斗篷（主角核心剪影记忆点）
		if dir == "up":
			_rect(img, 24, base_y - 31, 16, 19, cloak_main)
			_rect(img, 25, base_y - 31, 5, 16, cloak_hi)
			_rect(img, 34, base_y - 29, 6, 17, cloak_shade)
			_rect(img, 23 + cape_sway, base_y - 14, 18, 5, cloak_main)
			_rect(img, 24 + cape_sway, base_y - 11, 16, 2, cloak_trim)
		elif dir == "side":
			# 斗篷向身后飘起
			_rect(img, 22 - cape_sway, base_y - 30, 10, 18, cloak_main)
			_rect(img, 19 - cape_sway, base_y - 22, 7, 11, cloak_shade)
			_rect(img, 25, base_y - 31, 11, 5, cloak_hi)
			_rect(img, 20 - cape_sway, base_y - 13, 10, 2, cloak_trim)
		else:
			# 正面披肩 + 两侧垂摆
			_rect(img, 23, base_y - 31, 18, 6, cloak_main)
			_rect(img, 24, base_y - 31, 7, 4, cloak_hi)
			_rect(img, 23, base_y - 25, 4, 14, cloak_shade)
			_rect(img, 37 + cape_sway / 2, base_y - 25, 4, 14, cloak_main)
			_rect(img, 23, base_y - 13, 4, 2, cloak_trim)
			_rect(img, 37 + cape_sway / 2, base_y - 13, 4, 2, cloak_trim)

		# 攻击定格时伸出的剑身剪影 / 拉弓瞄准时的短弓剪影
		if pose == "attack":
			if dir == "side":
				_rect(img, 37, base_y - 25, 14, 3, sword_blade)
				_rect(img, 35, base_y - 27, 2, 7, sword_hilt)
			elif dir == "up":
				_rect(img, 37, base_y - 42, 3, 15, sword_blade)
				_rect(img, 35, base_y - 28, 7, 2, sword_hilt)
			else:
				_rect(img, 37, base_y - 24, 11, 3, sword_blade)
				_rect(img, 35, base_y - 26, 2, 7, sword_hilt)
		elif pose == "aim":
			if dir == "side":
				_rect(img, 40, base_y - 31, 2, 15, bow_wood)
				_rect(img, 38, base_y - 32, 3, 2, bow_wood)
				_rect(img, 38, base_y - 17, 3, 2, bow_wood)
				_rect(img, 35, base_y - 30, 1, 13, bow_string)
				_rect(img, 35, base_y - 24, 11, 2, sword_blade)
			elif dir == "up":
				_rect(img, 24, base_y - 36, 16, 2, bow_wood)
				_rect(img, 31, base_y - 41, 2, 10, sword_blade)
			else:
				_rect(img, 24, base_y - 20, 16, 2, bow_wood)
				_rect(img, 31, base_y - 24, 2, 10, sword_blade)
		elif pose == "drink":
			var bottle_red := Color("#e84545")
			var bottle_hi := Color("#ff9e8a")
			var cork := Color("#d8b663")
			if dir == "side":
				_rect(img, 35, base_y - 29, 4, 4, tunic)
				_rect(img, 38, base_y - 31, 3, 3, skin)
				_rect(img, 38, base_y - 37, 4, 6, bottle_red)
				_rect(img, 39, base_y - 36, 1, 3, bottle_hi)
				_rect(img, 39, base_y - 39, 2, 2, cork)
			elif dir == "up":
				_rect(img, 38, base_y - 37, 4, 5, bottle_red)
				_rect(img, 39, base_y - 39, 2, 2, cork)
			else:
				_rect(img, 34, base_y - 28, 4, 4, tunic)
				_rect(img, 33, base_y - 32, 3, 3, skin)
				_rect(img, 34, base_y - 37, 4, 6, bottle_red)
				_rect(img, 35, base_y - 36, 1, 3, bottle_hi)
				_rect(img, 35, base_y - 39, 2, 2, cork)

		# 头部（约 11px，配合总高 44px 呈现修长 3.5 头身）
		var head_y: int = base_y - 42
		if dir == "side":
			_rect(img, 28, head_y + 2, 8, 9, skin)
			_rect(img, 28, head_y + 8, 8, 3, skin_shade)
			_rect(img, 27, head_y, 10, 5, hair_dark)
			_rect(img, 26, head_y + 2, 4, 7, hair_dark)
			_rect(img, 29, head_y + 1, 5, 2, hair_light)
			# 眼睛
			_px(img, 34, head_y + 6, outline)
			_px(img, 34, head_y + 7, outline)
		elif dir == "up":
			_rect(img, 27, head_y, 10, 11, hair_dark)
			_rect(img, 28, head_y + 1, 6, 4, hair_light)
			_rect(img, 26, head_y + 4, 12, 4, hair_dark)
		else:
			_rect(img, 28, head_y + 2, 8, 9, skin)
			_rect(img, 28, head_y + 9, 8, 2, skin_shade)
			_rect(img, 27, head_y, 10, 5, hair_dark)
			_rect(img, 26, head_y + 2, 2, 5, hair_dark)
			_rect(img, 36, head_y + 2, 2, 5, hair_dark)
			_rect(img, 29, head_y + 1, 5, 2, hair_light)
			# 眼睛
			_px(img, 29, head_y + 6, outline)
			_px(img, 29, head_y + 7, outline)
			_px(img, 34, head_y + 6, outline)
			_px(img, 34, head_y + 7, outline)

		_outline_image(img, outline)
		return ImageTexture.create_from_image(img)
	)


## 松树专用三层投影，挂点 (0, -1)，接触影中心对准树干脚底。
static func get_pine_shadow_texture() -> Texture2D:
	return _get_cached("pine_shadow", func() -> Texture2D:
		var img := _make_img(42, 12)
		_ellipse(img, 21.0, 6.0, 21.0, 6.0, Color8(15, 36, 28, 44))
		_ellipse(img, 21.0, 6.0, 15.0, 4.0, Color8(13, 31, 24, 78))
		_ellipse(img, 21.0, 7.0, 7.0, 2.5, Color8(10, 24, 18, 122))
		return ImageTexture.create_from_image(img)
	)


## 上半部藏在墙基后，下半部先露出两行接触影，再过渡到浅影。
static func get_building_shadow_texture(w: int, h: int = 10) -> Texture2D:
	return _get_cached("building_shadow_%d_%d" % [w, h], func() -> Texture2D:
		var img := _make_img(w, h)
		var shade := Color8(36, 46, 64, 61)
		var contact := Color8(28, 34, 46, 105)
		for y in range(h):
			var inset := maxi(0, 2 - mini(y, h - 1 - y))
			var at_wall := y >= h * 0.5 - 1 and y < h * 0.5 + 2
			_rect(img, inset, y, w - 2 * inset, 1, contact if at_wall else shade)
		return ImageTexture.create_from_image(img)
	)


static func get_shadow_texture(w: int = 28, h: int = 10) -> Texture2D:
	return _get_cached("shadow_%d_%d" % [w, h], func() -> Texture2D:
		var img := _make_img(w, h)
		_ellipse(img, w * 0.5, h * 0.5, w * 0.45, h * 0.42, Color(0.08, 0.14, 0.19, 0.36))
		return ImageTexture.create_from_image(img)
	)


## 喷泉专用贴底双层接触椭圆影，外圈柔影 + 内圈紧贴石池底缘的深接触影（与港镇建筑/杂货摊色阶一致）。
static func get_fountain_shadow_texture(w: int = 54, h: int = 16) -> Texture2D:
	return _get_cached("fountain_shadow_%d_%d" % [w, h], func() -> Texture2D:
		var img := _make_img(w, h)
		var shade := Color8(36, 46, 64, 61)
		var contact := Color8(28, 34, 46, 105)
		_ellipse(img, w * 0.5, h * 0.5, w * 0.48, h * 0.47, shade)
		_ellipse(img, w * 0.5, h * 0.5, w * 0.43, h * 0.39, contact)
		return ImageTexture.create_from_image(img)
	)


static func get_slash_arc(style: String = "light") -> Texture2D:
	return _get_cached("slash_%s" % style, func() -> Texture2D:
		var size: int = 96 if style == "charged" else (78 if style == "heavy" else 64)
		var img := _make_img(size, size)
		var c := Vector2(size * 0.42, size * 0.5)
		var outer_r: float = size * 0.46
		var inner_r: float = size * (0.20 if style == "charged" else 0.27)
		var max_angle: float = 1.48 if style == "charged" else (1.35 if style == "heavy" else 1.12)

		var core_col := Color("#ffffff")
		var mid_col := Color("#a8ebff")
		var rim_col := Color("#4ea8de")
		if style == "charged":
			core_col = Color("#fffbe0")
			mid_col = Color("#ffcf56")
			rim_col = Color("#f07133")
		elif style == "heavy":
			core_col = Color("#f2feff")
			mid_col = Color("#72f0d9")
			rim_col = Color("#2e9eb8")

		for y in range(size):
			for x in range(size):
				var v := Vector2(x + 0.5, y + 0.5) - c
				var dist := v.length()
				var ang := atan2(v.y, v.x)
				if absf(ang) > max_angle:
					continue
				var taper: float = 1.0 - pow(absf(ang) / max_angle, 1.8)
				var eff_inner: float = lerpf(outer_r - 1.5, inner_r, taper)
				if dist >= eff_inner and dist <= outer_r:
					var t: float = (dist - eff_inner) / maxf(1.0, outer_r - eff_inner)
					var col := rim_col
					if t > 0.72:
						col = core_col
					elif t > 0.35:
						col = mid_col
					col.a = clampf(taper * 1.15, 0.2, 1.0)
					img.set_pixel(x, y, col)
		return ImageTexture.create_from_image(img)
	)


static func get_charge_ring() -> Texture2D:
	return _get_cached("charge_ring", func() -> Texture2D:
		var size := 44
		var img := _make_img(size, size)
		var c := Vector2(22.0, 22.0)
		for y in range(size):
			for x in range(size):
				var d := (Vector2(x + 0.5, y + 0.5) - c).length()
				if d >= 16.0 and d <= 19.5:
					var col := Color("#ffe07d", 0.85) if d >= 17.2 and d <= 18.4 else Color("#f2923d", 0.45)
					img.set_pixel(x, y, col)
		return ImageTexture.create_from_image(img)
	)


static func get_grass_tile(variant: int = 0) -> Texture2D:
	return _get_cached("grass_%d" % variant, func() -> Texture2D:
		var custom := load_first_or_fallback([
			"res://assets/tiles/grass_%d.png" % variant,
			"res://assets/tiles/grass.png",
		])
		if custom != null:
			return custom
		var img := _make_img(32, 32)
		var base := Color("#74a85a")
		var soft_hi := Color("#88ba66")
		var shade := Color("#5f914c")
		var deep := Color("#4f7d43")
		img.fill(base)

		var seed_val := 1007 + variant * 97
		for i in range(28):
			seed_val = (seed_val * 1103515245 + 12345) & 0x7fffffff
			var rx: int = seed_val % 30
			seed_val = (seed_val * 1103515245 + 12345) & 0x7fffffff
			var ry: int = seed_val % 30
			var col := soft_hi if (i % 3 == 0) else (shade if (i % 3 == 1) else deep)
			_px(img, rx, ry, col)
			if i % 4 == 0:
				_px(img, rx + 1, ry, col)
			if i % 5 == 0:
				_px(img, rx, ry + 1, shade)

		# 变体 2/3 点缀悬崖野花（呼应风鸣悬崖概念图）
		if variant == 2:
			_rect(img, 8, 12, 2, 2, Color("#f7f4dc"))
			_px(img, 9, 12, Color("#f2c75c"))
			_rect(img, 22, 21, 2, 2, Color("#f7f4dc"))
			_px(img, 22, 22, Color("#f2c75c"))
		elif variant == 3:
			_rect(img, 14, 9, 2, 2, Color("#d48ec9"))
			_px(img, 15, 11, deep)
			_rect(img, 6, 23, 2, 2, Color("#ef7b68"))
			_px(img, 7, 25, deep)

		return ImageTexture.create_from_image(img)
	)


static func get_dirt_tile(variant: int = 0) -> Texture2D:
	return _get_cached("dirt_%d" % variant, func() -> Texture2D:
		var custom := load_first_or_fallback([
			"res://assets/tiles/dirt_%d.png" % variant,
			"res://assets/tiles/dirt.png",
		])
		if custom != null:
			return custom
		var img := _make_img(32, 32)
		var base := Color("#caa77c")
		var hi := Color("#dbbe95")
		var shade := Color("#ae8a62")
		img.fill(base)

		var seed_val := 2309 + variant * 131
		for i in range(24):
			seed_val = (seed_val * 1103515245 + 12345) & 0x7fffffff
			var rx: int = seed_val % 30
			seed_val = (seed_val * 1103515245 + 12345) & 0x7fffffff
			var ry: int = seed_val % 30
			var col := hi if (i % 2 == 0) else shade
			_px(img, rx, ry, col)
			if i % 4 == 0:
				_px(img, rx + 1, ry, col)
		return ImageTexture.create_from_image(img)
	)


static func get_cliff_edge_tile() -> Texture2D:
	return _get_cached("cliff_edge", func() -> Texture2D:
		var custom := load_or_fallback("res://assets/tiles/cliff_edge.png")
		if custom != null:
			return custom
		var img := _make_img(32, 48)
		# 顶部垂草
		_rect(img, 0, 0, 32, 7, Color("#74a85a"))
		_rect(img, 0, 6, 32, 3, Color("#568246"))
		for x in range(0, 32, 4):
			_rect(img, x, 8, 2, 2 + (x % 3), Color("#4a703e"))
		# 石灰岩断崖层理
		_rect(img, 0, 10, 32, 38, Color("#939da8"))
		_rect(img, 0, 10, 32, 6, Color("#b8bec2"))
		_rect(img, 0, 26, 32, 22, Color("#737f8f"))
		_rect(img, 0, 38, 32, 10, Color("#5a6778"))
		for x in range(3, 30, 8):
			_rect(img, x, 14, 2, 16, Color("#5e6978"))
			_rect(img, x + 2, 13, 3, 10, Color("#c7ccd0"))
		return ImageTexture.create_from_image(img)
	)


# 东侧只露一条窄石脊，西侧草皮与东侧落影随轮廓一起起伏。
static func get_cliff_ridge(height: int) -> Texture2D:
	return _get_cached("cliff_ridge_%d" % height, func() -> Texture2D:
		var custom := load_first_or_fallback(["res://assets/tiles/cliff_ridge_%d.png" % height])
		if custom != null:
			return custom
		var img := _make_img(76, height)
		var rng := RandomNumberGenerator.new()
		rng.seed = height
		var seam := 0
		var tone := 0.0
		for y in range(height):
			var x := 8 + roundi(3.8 * sin(y * 0.073) + 2.4 * sin(y * 0.18) + sin(y * 0.64))
			if y >= seam:
				seam = y + rng.randi_range(10, 25)
				tone = rng.randf_range(0.0, 0.18)
			var width := 22 + roundi(2 * sin(y * 0.28))
			var foot := x + width
			_rect(img, 0, y, x, 1, Color("#74a85a"))
			_rect(img, x, y, width, 1, Color("#867965").darkened(tone))
			_rect(img, x, y, 6, 1, Color("#9ebd5d"))
			_rect(img, x + 4, y, 4, 1, Color("#55783d"))
			_rect(img, x + 8, y, 2, 1, Color("#484938"))
			_rect(img, x + 10, y, 3, 1, Color("#ae9c79").darkened(tone))
			_rect(img, foot - 6, y, 6, 1, Color("#514d46"))
			_rect(img, foot - 2, y, 2, 1, Color("#343d38"))
			if seam - y <= 2:
				_rect(img, x + 9, y, width - 9, 1, Color("#49443f"))
			if rng.randf() < 0.35:
				_rect(img, x + rng.randi_range(-2, 5), y, 3, 2, Color("#729848"))
			for j in range(38):
				var a := 1.0 - j / 38.0
				_px(img, foot + j, y, Color(0.08, 0.13, 0.16, 0.66 * a * a))
		return ImageTexture.create_from_image(img)
	)


# 南向岩面从草皮上缘到岩脚共 68px，最下方另留 16px 接触影。
static func get_cliff_drop_wall_tile() -> Texture2D:
	return _get_cached("south_cliff", func() -> Texture2D:
		var custom := load_first_or_fallback(["res://assets/tiles/south_cliff.png"])
		if custom != null:
			return custom
		var img := _make_img(180, 92)
		var rng := RandomNumberGenerator.new()
		rng.seed = 4207
		var layers := [8, 27, 38, 57, 69, 76]
		for layer in range(5):
			var top: int = layers[layer]
			var h: int = layers[layer + 1] - top
			var x := -rng.randi_range(0, 18)
			while x < 180:
				var w := rng.randi_range(14, 34)
				var base := Color("#ac9479").lerp(Color("#58545a"), layer * 0.19 + rng.randf_range(0, 0.21))
				for j in range(h):
					var shift := roundi(sin((j + x) * 0.4) * 1.6)
					var edge := maxi(1, j - h + 5)
					var tint := base.lightened(0.22) if j < 3 else base
					if j >= h - 3:
						tint = base.darkened(0.22)
					_rect(img, x, top + j, w, 1, Color("#463e3c"))
					_rect(img, x + 2 + shift, top + j, w - 2 - edge, 1, tint)
					_rect(img, x + w - edge - 1, top + j, edge, 1, base.darkened(0.36))
				for i in range(8):
					_rect(img, x + rng.randi_range(0, w - 3), top + rng.randi_range(1, h - 2),
						rng.randi_range(1, 5), 1, base.darkened(0.16))
				x += w
		for x in range(180):
			var lip := 7 + roundi(2.5 * sin(x * 0.16) + sin(x * 0.63))
			_rect(img, x, 0, 1, lip, Color("#74a85a"))
			_rect(img, x, lip, 1, 3, Color("#a6c363"))
			_rect(img, x, lip + 3, 1, 4, Color("#5e7b3b"))
			_rect(img, x, lip + 7, 1, 3, Color("#454733"))
			_rect(img, x, 73, 1, 3, Color("#373939"))
			for j in range(16):
				_px(img, x, 76 + j, Color(0.06, 0.12, 0.15, 0.65 * (1.0 - j / 16.0)))
		for i in range(30):
			var x := rng.randi_range(0, 177)
			var y := rng.randi_range(6, 13) if i % 2 else rng.randi_range(29, 60)
			for j in range(rng.randi_range(6, 17)):
				x += rng.randi_range(-1, 1)
				_rect(img, x, y + j, 2, 1, Color("#443f39"))
				if j < 8:
					_rect(img, x - 2, y + j, 4, 1, Color("#52693c"))
					_px(img, x - 1, y + j, Color("#a2b75b"))
		var face := _make_img(218, 92)
		for x in range(180):
			var offset := roundi(2.4 * sin(x * 0.23) + sin(x * 0.52))
			for y in range(92):
				var sy := clampi(y + offset, 0, 91)
				# 西端草唇顺着岩层转向南脊，东端的影子绕过岩脚淡出。
				var edge := 4 + roundi(2 * sin(y * 0.27) + sin(y * 0.63))
				if x < edge:
					continue
				var pixel := img.get_pixel(x, sy)
				if x < edge + 3 and sy < 76:
					pixel = Color("#668344")
				face.set_pixel(x, y, pixel)
		for y in range(8, 92):
			var dy := maxf(0, y - 76) / 16.0
			for j in range(38):
				var a := maxf(0.0, 1.0 - Vector2(j / 38.0, dy).length())
				_px(face, 180 + j, y, Color(0.08, 0.13, 0.16, 0.66 * a * a))
		return ImageTexture.create_from_image(face)
	)


# 踏面、基座与护阶石共用缺角石板。rise 控制南向踢脚高度。
static func _pass_slab(img: Image, rect: Rect2i, rise: int, stone: Color, rng: RandomNumberGenerator) -> void:
	var top := rect.size.y - rise
	for j in range(rect.size.y):
		var notch := 1 if j == 0 or j == rect.size.y - 1 else 0
		var c := stone
		if j == 0:
			c = stone.darkened(0.16)
		elif j == top - 1:
			c = stone.lightened(0.36)
		elif j >= top:
			c = Color("#50453f") if j == rect.size.y - 1 else stone.darkened(0.48)
		_rect(img, rect.position.x + notch, rect.position.y + j, rect.size.x - notch * 2, 1, c)
		_px(img, rect.end.x - 1, rect.position.y + j, stone.darkened(0.5))
	for i in range(5):
		var x := rng.randi_range(rect.position.x + 1, rect.end.x - 3)
		var y := rng.randi_range(rect.position.y + 1, rect.position.y + top - 2)
		_rect(img, x, y, rng.randi_range(1, 2), 1, stone.darkened(0.16))


static func get_cliff_stair_tile() -> Texture2D:
	return _get_cached("south_stairs", func() -> Texture2D:
		var custom := load_first_or_fallback(["res://assets/tiles/south_stairs.png"])
		if custom != null:
			return custom
		var img := _make_img(112, 168)
		var rng := RandomNumberGenerator.new()
		rng.seed = 763
		# 两端为错缝平石，远离梯段的一排散开，逐渐没入碎石土路。
		for upper in [true, false]:
			for row in range(3):
				var y := 38 - row * 14 if upper else 120 + row * 14
				var x := 16 + (rng.randi_range(3, 11) if row == 2 else 0)
				while x < 88:
					var w := rng.randi_range(16, 29)
					if x + w > 86:
						w = 96 - x
					var trim := rng.randi_range(2, 8) if row == 2 else 0
					var rect := Rect2i(x, y + (trim if upper else 0), w - 1, 14 - trim)
					_pass_slab(img, rect, 1, Color("#ceb995").darkened(rng.randf_range(0, 0.14)), rng)
					x += w
		# y=188..256：六级踏面，踢脚阴影只出现在梯段。
		_rect(img, 16, 52, 80, 68, Color("#443e38"))
		for i in range(6):
			var y := 52 + roundi(i * 68.0 / 6)
			var h := 52 + roundi((i + 1) * 68.0 / 6) - y
			var x := 16
			while x < 96:
				var w := rng.randi_range(21, 40)
				if x + w > 84:
					w = 96 - x
				_pass_slab(img, Rect2i(x, y, w, h), h - 7,
					Color("#d5c5a5").darkened(rng.randf_range(0.0, 0.11) + i * 0.014), rng)
				x += w
		for side in [0, 1]:
			for i in range(5):
				var w := rng.randi_range(12, 16)
				var x := 16 - w if side == 0 else 96
				var y := 44 + i * 16
				_pass_slab(img, Rect2i(x, y, w, 17), 8, Color("#b0a181"), rng)
				for j in range(6):
					var dx := rng.randi_range(1, w - 4)
					var dy := rng.randi_range(0, 6)
					_rect(img, x + dx, y + dy, 3, rng.randi_range(2, 5), Color("#60723f"))
					_px(img, x + dx, y + dy, Color("#a5b95f"))
		return ImageTexture.create_from_image(img)
	)


# 从练功场东沿 (672,128) 到溪谷接缝 (960,320)，用弧形边缘收住两段土路。
static func get_cliff_approach() -> Texture2D:
	return _get_cached("cliff_approach", func() -> Texture2D:
		var custom := load_first_or_fallback(["res://assets/tiles/cliff_approach.png"])
		if custom != null:
			return custom
		var img := _make_img(288, 192)
		var rng := RandomNumberGenerator.new()
		rng.seed = 693
		for x in range(288):
			var high_edge := 64.0 + 96.0 * (1.0 - sqrt(1.0 - pow(maxf(0.0, 1.0 - x / 78.0), 2)))
			var low_edge := 128.0 - 32.0 * smoothstep(218, 287, x)
			for y in range(192):
				var upper := y < high_edge and Vector2(maxi(x - 212, 0), mini(y - 28, 0)).length() < 28.0
				var lower := y >= low_edge and Vector2(mini(x - 200, 0), maxi(y - 150, 0)).length() < 42.0
				if not upper and not lower:
					continue
				var c := Color("#caa77c")
				if rng.randf() < 0.026:
					c = Color("#dbbe95") if y % 2 else Color("#ae8a62")
				_px(img, x, y, c)
		for i in range(130):
			var x := rng.randi_range(143, 253)
			var y := rng.randi_range(1, 190)
			if img.get_pixel(x, y).a > 0:
				_ellipse(img, x, y, rng.randi_range(1, 3), 1, Color("#ac916f"))
				_px(img, x, y - 1, Color("#e1cb9f"))
		return ImageTexture.create_from_image(img)
	)


static func get_forest_canopy_floor_patch() -> Texture2D:
	return _get_cached("pine_floor", func() -> Texture2D:
		var custom := load_first_or_fallback(["res://assets/tiles/pine_floor.png"])
		if custom != null:
			return custom
		var img := _make_img(112, 68)
		var rng := RandomNumberGenerator.new()
		rng.seed = 761
		for y in range(68):
			for x in range(112):
				var r := Vector2((x - 56) / 56.0, (y - 34) / 34.0).length()
				var a := clampf((1.0 - r) * 1.6 + rng.randf_range(-0.08, 0.08), 0.0, 1.0)
				_px(img, x, y, Color(0.09, 0.24, 0.20, a * 0.74))
		for i in range(72):
			var p := Vector2(rng.randf_range(-46, 46), rng.randf_range(-25, 25))
			if (p / Vector2(46, 25)).length_squared() < 1.0:
				var tint := Color("#678449ad") if i % 4 else Color("#997a4f9a")
				_rect(img, 56 + int(p.x), 34 + int(p.y), rng.randi_range(1, 4), 1, tint)
		return ImageTexture.create_from_image(img)
	)


static func get_forest_light_pool() -> Texture2D:
	return _get_cached("forest_light_pool", func() -> Texture2D:
		var custom := load_first_or_fallback(["res://assets/sprites/nature/forest_light_pool.png"])
		if custom != null:
			return custom
		var img := _make_img(104, 48)
		for y in range(48):
			for x in range(104):
				var r := Vector2((x - 52.0) / 46.0, (y - 24.0) / 20.0).length()
				var base := maxf(0.0, 1.0 - r * r)
				var d1 := maxf(0.0, 1.0 - Vector2((x - 40.0) / 22.0, (y - 21.0) / 10.0).length_squared())
				var d2 := maxf(0.0, 1.0 - Vector2((x - 65.0) / 20.0, (y - 26.0) / 9.0).length_squared())
				var alpha := clampf(base * base * 0.62 + (d1 * d1 + d2 * d2) * 0.24, 0.0, 0.85)
				_px(img, x, y, Color(1, 1, 1, alpha))
		return ImageTexture.create_from_image(img)
	)


static func get_forest_sunbeam() -> Texture2D:
	return _get_cached("forest_sunbeam", func() -> Texture2D:
		var custom := load_first_or_fallback(["res://assets/sprites/nature/forest_sunbeam.png"])
		if custom != null:
			return custom
		# 光柱轮廓由 Shader 生成。可选 PNG 的 alpha 只调节透光率，白图为全透光。
		var img := _make_img(2, 2)
		img.fill(Color.WHITE)
		return ImageTexture.create_from_image(img)
	)


static func get_pine_tree() -> Texture2D:
	return _get_cached("pine_tree", func() -> Texture2D:
		var custom := load_or_fallback("res://assets/sprites/nature/pine_tree.png")
		if custom != null:
			return custom
		var img := _make_img(64, 80)
		var outline := Color("#1e2b2b")
		var trunk := Color("#6b4c39")
		var trunk_hi := Color("#8c674f")
		var leaf_dark := Color("#2e5748")
		var leaf_mid := Color("#457a55")
		var leaf_hi := Color("#74ab62")

		# 树干（脚底在 y=74）
		_rect(img, 28, 56, 8, 18, trunk)
		_rect(img, 29, 56, 3, 16, trunk_hi)

		# 三层松冠（阳光从左上照来）
		var layers := [
			[32, 50, 24, 15],
			[32, 36, 19, 13],
			[32, 23, 13, 11],
		]
		for layer in layers:
			var cx: float = layer[0]
			var cy: float = layer[1]
			var rx: float = layer[2]
			var ry: float = layer[3]
			_ellipse(img, cx, cy + 2, rx, ry, leaf_dark)
			_ellipse(img, cx - 1, cy - 1, rx * 0.9, ry * 0.85, leaf_mid)
			_ellipse(img, cx - rx * 0.28, cy - ry * 0.28, rx * 0.52, ry * 0.45, leaf_hi)

		# 树尖
		_rect(img, 30, 9, 4, 6, leaf_mid)
		_rect(img, 30, 9, 2, 4, leaf_hi)

		_outline_image(img, outline)
		return ImageTexture.create_from_image(img)
	)


static func get_rock() -> Texture2D:
	return _get_cached("cliff_rock", func() -> Texture2D:
		var custom := load_or_fallback("res://assets/sprites/nature/cliff_rock.png")
		if custom != null:
			return custom
		var img := _make_img(36, 28)
		var outline := Color("#273038")
		_ellipse(img, 18, 17, 14, 9, Color("#778491"))
		_ellipse(img, 16, 14, 11, 7, Color("#9da8b2"))
		_ellipse(img, 13, 12, 6, 4, Color("#c7d0d6"))
		# 一点点青苔
		_rect(img, 10, 9, 6, 3, Color("#6b9c57"))
		_rect(img, 12, 8, 4, 2, Color("#88ba66"))
		_outline_image(img, outline)
		return ImageTexture.create_from_image(img)
	)


static func get_training_dummy() -> Texture2D:
	return _get_cached("training_dummy", func() -> Texture2D:
		var custom := load_or_fallback("res://assets/sprites/props/training_dummy.png")
		if custom != null:
			return custom
		var img := _make_img(48, 52)
		var outline := Color("#2a1f1d")
		var wood := Color("#7c5439")
		var wood_hi := Color("#a17351")
		var straw := Color("#d8ba79")
		var straw_shade := Color("#b39252")
		var cloth := Color("#b84b3e")

		# 木桩底座与立柱（底在 y=46）
		_rect(img, 17, 42, 14, 4, wood)
		_rect(img, 22, 26, 4, 17, wood)
		_rect(img, 22, 26, 2, 16, wood_hi)
		# 横臂
		_rect(img, 10, 21, 28, 4, wood)
		_rect(img, 11, 21, 24, 2, wood_hi)
		# 稻草身体与靶心红布
		_rect(img, 17, 17, 14, 16, straw)
		_rect(img, 25, 17, 6, 16, straw_shade)
		_rect(img, 19, 22, 10, 6, cloth)
		_rect(img, 22, 24, 4, 2, Color("#f5ebd6"))
		# 稻草圆头
		_ellipse(img, 24, 11, 6, 6, straw)
		_ellipse(img, 22, 10, 3, 3, Color("#ebcf8e"))
		_outline_image(img, outline)
		return ImageTexture.create_from_image(img)
	)


static func get_cuttable_bush(is_cut: bool = false) -> Texture2D:
	return _get_cached("bush_%s" % str(is_cut), func() -> Texture2D:
		var custom := load_or_fallback("res://assets/sprites/props/bush_cut.png" if is_cut else "res://assets/sprites/props/bush_full.png")
		if custom != null:
			return custom
		var img := _make_img(32, 32)
		var outline := Color("#1e3026")
		if is_cut:
			# 割完留下的草茬
			_ellipse(img, 16, 23, 9, 4, Color("#4c7542"))
			_rect(img, 11, 20, 2, 4, Color("#6b9c57"))
			_rect(img, 16, 19, 2, 5, Color("#7eb061"))
			_rect(img, 20, 21, 2, 3, Color("#6b9c57"))
			return ImageTexture.create_from_image(img)

		_ellipse(img, 16, 18, 12, 10, Color("#3a6b44"))
		_ellipse(img, 12, 16, 8, 7, Color("#569151"))
		_ellipse(img, 20, 17, 7, 6, Color("#49804b"))
		_ellipse(img, 14, 12, 6, 4, Color("#7db562"))
		# 几朵野花点缀
		_rect(img, 10, 14, 2, 2, Color("#f7f2d0"))
		_rect(img, 20, 13, 2, 2, Color("#f2c75c"))
		_outline_image(img, outline)
		return ImageTexture.create_from_image(img)
	)


static func get_vista_stele(discovered: bool = false) -> Texture2D:
	return _get_cached("vista_stele_%s" % str(discovered), func() -> Texture2D:
		var custom := load_first_or_fallback([
			"res://assets/sprites/props/vista_stele_lit.png" if discovered else "res://assets/sprites/props/vista_stele.png",
			"res://assets/sprites/props/vista_stele.png",
		])
		if custom != null:
			return custom
		var img := _make_img(48, 64)
		var outline := Color("#232b36")
		var stone_dark := Color("#74808f")
		var stone_mid := Color("#a5b0ba")
		var stone_hi := Color("#cfd6dc")
		var rune_col := Color("#6bf0ff") if discovered else Color("#9cd4e8")

		# 石基座（底在 y=58）
		_rect(img, 11, 51, 26, 7, stone_dark)
		_rect(img, 13, 49, 22, 4, stone_mid)
		# 石碑主体（不规则古石轮廓）
		_rect(img, 15, 16, 18, 35, stone_mid)
		_rect(img, 16, 11, 15, 6, stone_mid)
		_rect(img, 18, 9, 10, 3, stone_hi)
		_rect(img, 15, 16, 5, 34, stone_hi)
		_rect(img, 28, 17, 5, 34, stone_dark)
		# 石碑上的罗盘星纹（呼应概念图悬崖石碑）
		_ellipse(img, 24, 28, 6, 6, stone_dark)
		_ellipse(img, 24, 28, 5, 5, stone_mid)
		_rect(img, 23, 21, 2, 14, rune_col)
		_rect(img, 17, 27, 14, 2, rune_col)
		_px(img, 20, 24, rune_col)
		_px(img, 27, 24, rune_col)
		_px(img, 20, 31, rune_col)
		_px(img, 27, 31, rune_col)
		# 基座青苔
		_rect(img, 12, 48, 6, 3, Color("#629650"))
		_rect(img, 30, 50, 5, 2, Color("#629650"))

		_outline_image(img, outline)
		return ImageTexture.create_from_image(img)
	)


static func get_dust_puff() -> Texture2D:
	return _get_cached("dust_puff", func() -> Texture2D:
		var img := _make_img(12, 12)
		_ellipse(img, 6, 6, 5, 4, Color(0.95, 0.93, 0.85, 0.85))
		_ellipse(img, 5, 5, 3, 2.5, Color(1.0, 1.0, 0.96, 0.95))
		return ImageTexture.create_from_image(img)
	)


static func get_speed_streak() -> Texture2D:
	return _get_cached("speed_streak", func() -> Texture2D:
		var img := _make_img(16, 4)
		_rect(img, 0, 1, 5, 2, Color(0.92, 0.98, 1.0, 0.35))
		_rect(img, 5, 1, 8, 2, Color(0.95, 0.99, 1.0, 0.72))
		_rect(img, 13, 1, 3, 2, Color(1.0, 1.0, 1.0, 0.95))
		return ImageTexture.create_from_image(img)
	)


static func get_arrow_texture(charged: bool = false) -> Texture2D:
	return _get_cached("arrow_%s" % str(charged), func() -> Texture2D:
		var custom := load_or_fallback("res://assets/sprites/projectiles/arrow_charged.png" if charged else "res://assets/sprites/projectiles/arrow.png")
		if custom != null:
			return custom
		var img := _make_img(24, 9)
		var outline := Color("#1f242d")
		var shaft := Color("#e5c46b") if charged else Color("#9e7246")
		var tip := Color("#fff3a1") if charged else Color("#dce8f5")
		var fletch := Color("#6bf0ff") if charged else Color("#d9574a")
		# 尾羽
		_rect(img, 2, 2, 4, 2, fletch)
		_rect(img, 2, 5, 4, 2, fletch)
		# 箭杆
		_rect(img, 4, 4, 14, 2, shaft)
		# 箭头
		_rect(img, 17, 3, 4, 4, tip)
		_rect(img, 21, 4, 2, 2, tip)
		_outline_image(img, outline)
		return ImageTexture.create_from_image(img)
	)


static func get_chest_texture(is_open: bool = false, is_rare: bool = false) -> Texture2D:
	return _get_cached("chest_%s_%s" % [str(is_open), str(is_rare)], func() -> Texture2D:
		var tier := "rare" if is_rare else "common"
		var st := "open" if is_open else "closed"
		var custom := load_or_fallback("res://assets/sprites/props/chest_%s_%s.png" % [tier, st])
		if custom != null:
			return custom
		var img := _make_img(36, 32)
		var outline := Color("#231c24")
		var body_c := Color("#3b5280") if is_rare else Color("#8f5c34")
		var body_dark := Color("#273659") if is_rare else Color("#633d22")
		var trim := Color("#f2cf66") if is_rare else Color("#b8bec7")
		var glow := Color("#ffe98a")

		# 箱体底部（底在 y=29）
		_rect(img, 6, 15, 24, 14, body_c)
		_rect(img, 6, 22, 24, 7, body_dark)
		_rect(img, 6, 15, 3, 14, trim)
		_rect(img, 27, 15, 3, 14, trim)
		_rect(img, 6, 27, 24, 2, trim)

		if is_open:
			# 掀起的箱盖与内部微光
			_rect(img, 6, 5, 24, 8, body_dark)
			_rect(img, 6, 5, 24, 2, trim)
			_rect(img, 8, 13, 20, 4, Color("#241b1a"))
			if is_rare:
				_rect(img, 12, 13, 12, 2, glow)
		else:
			# 闭合弧形箱盖 + 锁扣
			_rect(img, 5, 10, 26, 6, body_c)
			_rect(img, 7, 8, 22, 3, body_c.lightened(0.14))
			_rect(img, 5, 14, 26, 2, trim)
			_rect(img, 15, 13, 6, 6, trim)
			_rect(img, 17, 15, 2, 3, Color("#2a2224"))

		_outline_image(img, outline)
		return ImageTexture.create_from_image(img)
	)


static func get_crystal_switch_texture(activated: bool = false) -> Texture2D:
	return _get_cached("crystal_switch_%s" % str(activated), func() -> Texture2D:
		var custom := load_or_fallback("res://assets/sprites/props/crystal_switch_on.png" if activated else "res://assets/sprites/props/crystal_switch_off.png")
		if custom != null:
			return custom
		var img := _make_img(36, 48)
		var outline := Color("#1d2633")
		var base_c := Color("#6f7b8a")
		var base_hi := Color("#9daab8")
		var crys_main := Color("#54f0ff") if activated else Color("#6e84a8")
		var crys_hi := Color("#e4ffff") if activated else Color("#9db3d4")
		var crys_dark := Color("#2399bd") if activated else Color("#465978")

		# 石底座（底在 y=44）
		_rect(img, 9, 36, 18, 8, base_c)
		_rect(img, 11, 34, 14, 3, base_hi)
		# 菱形悬空共鸣水晶
		_rect(img, 16, 8, 4, 26, crys_main)
		_rect(img, 13, 13, 10, 16, crys_main)
		_rect(img, 11, 17, 14, 8, crys_main)
		_rect(img, 13, 13, 4, 12, crys_hi)
		_rect(img, 19, 17, 5, 10, crys_dark)
		if activated:
			_rect(img, 6, 19, 3, 2, Color("#fff3a1"))
			_rect(img, 27, 15, 3, 2, Color("#fff3a1"))
			_rect(img, 17, 4, 2, 3, Color("#fff3a1"))
		_outline_image(img, outline)
		return ImageTexture.create_from_image(img)
	)


static func get_crystal_switch_pedestal_texture() -> Texture2D:
	return _get_cached("crystal_switch_pedestal", func() -> Texture2D:
		return load_or_fallback("res://assets/sprites/props/crystal_switch_pedestal.png")
	)


static func get_crystal_switch_gem_texture(activated: bool = false) -> Texture2D:
	return _get_cached("crystal_switch_gem_%s" % str(activated), func() -> Texture2D:
		return load_or_fallback("res://assets/sprites/props/crystal_switch_gem_on.png" if activated else "res://assets/sprites/props/crystal_switch_gem_off.png")
	)


static func get_stream_tile(variant: int = 0) -> Texture2D:
	var v: int = variant % 3
	return _get_cached("stream_tile_%d" % v, func() -> Texture2D:
		var custom := load_first_or_fallback([
			"res://assets/tiles/water_%d.png" % v,
			"res://assets/tiles/water.png",
		])
		if custom != null:
			return custom
		var img := _make_img(32, 32)
		img.fill(Color("#4793c7"))
		_rect(img, 0, 0, 3, 32, Color("#3a78a8"))
		_rect(img, 29, 0, 3, 32, Color("#3a78a8"))
		var off: int = (variant % 3) * 8
		_rect(img, 6, (4 + off) % 28, 3, 7, Color("#88d4f2"))
		_rect(img, 17, (14 + off) % 28, 4, 8, Color("#b9ecff"))
		_rect(img, 23, (2 + off) % 28, 2, 6, Color("#7ec9eb"))
		return ImageTexture.create_from_image(img)
	)


static func get_stone_bridge_tile() -> Texture2D:
	return _get_cached("stone_bridge_tile", func() -> Texture2D:
		var custom := load_or_fallback("res://assets/tiles/stone_bridge.png")
		if custom != null:
			return custom
		var img := _make_img(32, 32)
		img.fill(Color("#a8aeb5"))
		_rect(img, 0, 0, 32, 4, Color("#6e7782"))
		_rect(img, 0, 28, 32, 4, Color("#6e7782"))
		_rect(img, 0, 4, 32, 2, Color("#cfd6dc"))
		for x in [0, 10, 21]:
			_rect(img, x, 6, 1, 22, Color("#878f99"))
		_rect(img, 0, 16, 32, 1, Color("#878f99"))
		return ImageTexture.create_from_image(img)
	)


static func get_wooden_bridge_tile(lowered: bool = true) -> Texture2D:
	return _get_cached("wood_bridge_%s" % str(lowered), func() -> Texture2D:
		var custom := load_or_fallback("res://assets/tiles/wood_bridge.png" if lowered else "res://assets/tiles/wood_bridge_ghost.png")
		if custom != null:
			return custom
		var img := _make_img(32, 32)
		if not lowered:
			# 未降下时只显示淡青色魔法基桩虚影提示
			_rect(img, 2, 3, 28, 2, Color(0.55, 0.90, 1.0, 0.35))
			_rect(img, 2, 27, 28, 2, Color(0.55, 0.90, 1.0, 0.35))
			return ImageTexture.create_from_image(img)
		img.fill(Color("#8c5c38"))
		for x in range(0, 32, 8):
			_rect(img, x, 2, 7, 28, Color("#a16c43"))
			_rect(img, x + 7, 2, 1, 28, Color("#5e3b22"))
		_rect(img, 0, 0, 32, 3, Color("#633e24"))
		_rect(img, 0, 29, 32, 3, Color("#633e24"))
		return ImageTexture.create_from_image(img)
	)


static func get_portal_signpost(pointing_right: bool = true) -> Texture2D:
	return _get_cached("signpost_%s" % str(pointing_right), func() -> Texture2D:
		var custom := load_or_fallback("res://assets/sprites/props/signpost_right.png" if pointing_right else "res://assets/sprites/props/signpost_left.png")
		if custom != null:
			return custom
		var img := _make_img(36, 44)
		var outline := Color("#231c24")
		var wood := Color("#8a5d3b")
		var wood_hi := Color("#b38054")
		_rect(img, 16, 16, 4, 24, wood)
		_rect(img, 16, 16, 2, 24, wood_hi)
		_rect(img, 7, 10, 22, 8, wood_hi)
		_rect(img, 7, 15, 22, 3, wood)
		if pointing_right:
			_rect(img, 29, 12, 3, 4, wood_hi)
		else:
			_rect(img, 4, 12, 3, 4, wood_hi)
		_outline_image(img, outline)
		return ImageTexture.create_from_image(img)
	)


static func get_slime_frame(state_name: String = "idle", frame_idx: int = 0) -> Texture2D:
	var f: int = frame_idx % 2
	return _get_cached("slime_%s_%d" % [state_name, f], func() -> Texture2D:
		var custom := load_first_or_fallback([
			"res://assets/sprites/enemies/moss_slime_%s_%d.png" % [state_name, f],
			"res://assets/sprites/enemies/moss_slime_%s.png" % state_name,
			"res://assets/sprites/enemies/moss_slime.png",
		])
		if custom != null:
			return custom
		var img := _make_img(48, 48)
		var outline := Color("#1c2b21")
		var body := Color("#54a85d")
		var hi := Color("#8ce079")
		var shade := Color("#357544")
		var leaf := Color("#b2f279")

		var rx: float = 12.0
		var ry: float = 9.0
		var cy: float = 34.0
		if state_name == "telegraph":
			body = Color("#d96459")
			hi = Color("#ffa08c")
			shade = Color("#8f3430")
			rx = 14.5
			ry = 6.5
			cy = 36.0
		elif state_name == "attack":
			rx = 10.0
			ry = 12.0
			cy = 27.0
		elif frame_idx % 2 == 1:
			rx = 13.0
			ry = 8.0
			cy = 35.0

		_ellipse(img, 24.0, cy, rx, ry, body)
		_ellipse(img, 21.0, cy - ry * 0.35, rx * 0.45, ry * 0.35, hi)
		_ellipse(img, 24.0, cy + ry * 0.45, rx * 0.85, ry * 0.35, shade)
		# 头顶小嫩芽
		_rect(img, 23, int(cy - ry) - 4, 2, 5, shade)
		_rect(img, 25, int(cy - ry) - 5, 4, 3, leaf)
		# 圆眼睛
		_rect(img, 19, int(cy) - 2, 2, 3, outline)
		_rect(img, 27, int(cy) - 2, 2, 3, outline)
		_px(img, 19, int(cy) - 2, Color.WHITE)
		_px(img, 27, int(cy) - 2, Color.WHITE)

		_outline_image(img, outline)
		return ImageTexture.create_from_image(img)
	)


static func get_goblin_frame(pose: String = "idle", frame_idx: int = 0) -> Texture2D:
	var f: int = (frame_idx % 4) if pose == "walk" else (frame_idx % 2)
	return _get_cached("goblin_%s_%d" % [pose, f], func() -> Texture2D:
		var custom := load_first_or_fallback([
			"res://assets/sprites/enemies/forest_goblin_%s_%d.png" % [pose, f],
			"res://assets/sprites/enemies/forest_goblin_%s.png" % pose,
			"res://assets/sprites/enemies/forest_goblin.png",
		])
		if custom != null:
			return custom
		var img := _make_img(48, 48)
		var outline := Color("#1e2024")
		var skin := Color("#6ca853")
		var skin_dark := Color("#4b7d39")
		var hood := Color("#78553b")
		var hood_hi := Color("#9c7250")
		var club := Color("#8a5a36")
		var bob: int = 1 if (frame_idx % 2 == 1) else 0
		var stride: int = [-2, 0, 2, 0][frame_idx % 4] if pose == "walk" else 0
		var base_y: int = 42 + bob

		# 双腿
		_rect(img, 19 - stride, base_y - 9, 4, 9, skin_dark)
		_rect(img, 25 + stride, base_y - 9, 4, 9, skin)
		# 破布披肩与躯干
		_rect(img, 18, base_y - 21, 12, 13, hood)
		_rect(img, 19, base_y - 21, 5, 10, hood_hi)
		# 尖耳与绿脸
		_rect(img, 13, base_y - 29, 6, 3, skin)
		_rect(img, 29, base_y - 29, 6, 3, skin)
		_rect(img, 18, base_y - 31, 12, 10, skin)
		_rect(img, 18, base_y - 33, 12, 4, hood)
		# 凶狠黄红眼
		var eye_col := Color("#ff4747") if pose == "telegraph" else Color("#ffe066")
		_rect(img, 20, base_y - 27, 2, 2, eye_col)
		_rect(img, 26, base_y - 27, 2, 2, eye_col)
		# 木棒武器（蓄力高举 vs 挥击前伸）
		if pose == "telegraph":
			_rect(img, 30, base_y - 38, 5, 16, club)
			_rect(img, 29, base_y - 39, 7, 5, Color("#ff6b6b"))
		elif pose == "attack":
			_rect(img, 30, base_y - 21, 14, 5, club)
			_rect(img, 40, base_y - 22, 5, 7, Color("#d4a472"))
		else:
			_rect(img, 31, base_y - 26, 4, 14, club)

		_outline_image(img, outline)
		return ImageTexture.create_from_image(img)
	)


static func get_crab_frame(pose: String, frame: int, giant: bool = false) -> Texture2D:
	var species := "abyssal_crab_boss" if giant else "tidal_hermit_crab"
	var key := "%s_%s_%d" % [species, pose, frame]
	return _get_cached(key, func() -> Texture2D:
		var custom := load_first_or_fallback([
			"res://assets/sprites/enemies/%s.png" % key,
			"res://assets/sprites/enemies/%s_%s.png" % [species, pose],
			"res://assets/sprites/enemies/%s.png" % species,
		])
		if custom != null:
			return custom
		var img := _make_img(48, 48)
		var tucked := pose == "shell"
		var y := 32 + (4 if tucked else frame % 2)
		var ink := Color("#152144")
		var shell := Color("#30539a") if giant else Color("#b35342")
		var light := Color("#48d6ef") if giant else Color("#ffad63")
		var glint := Color("#dbfff5")
		for side in [-1, 1]:
			for i in range(3):
				var x: int = 24 + side * (10 + i * 3)
				var lift: int = 2 if pose == "walk" and (frame + i) % 2 == 0 else 0
				_rect(img, x - 3, 32 + i, 7, 4, shell)
				_rect(img, x + side * 3 - 1, 35, 3, 7 - i - lift, light)
		_ellipse(img, 24, y - 6, 15, 12, ink)
		_ellipse(img, 24, y - 8, 14, 11, shell)
		if giant:
			for i in range(-2, 3):
				var h := y - 23 + absi(i) * 3
				_rect(img, 22 + i * 5, h, 4, 11, Color("#2274b2"))
				_rect(img, 22 + i * 5, h, 2, 7, light)
			_ellipse(img, 24, y - 11, 8, 6, light)
			_ellipse(img, 24, y - 12, 5, 4, glint)
		else:
			_ellipse(img, 24, y - 11, 11, 10, Color("#ffcf87"))
			_ellipse(img, 25, y - 11, 8, 8, Color("#9f5d54"))
			_ellipse(img, 24, y - 10, 6, 6, light)
			_ellipse(img, 23, y - 10, 3, 3, shell)
			_rect(img, 15, y - 17, 6, 2, glint)
		_ellipse(img, 24, y, 12, 6, shell)
		for side in [-1, 1]:
			var cx: int = 24 + side * (7 if tucked else 16)
			var cy := y - (12 if pose == "telegraph" else (-2 if pose == "attack" else 4))
			if not tucked:
				_rect(img, 22 + side * 5, y - 5, 4, 6, ink)
				_rect(img, 23 + side * 5, y - 5, 2, 3, glint)
			_ellipse(img, cx, cy, 7, 7, shell)
			_ellipse(img, cx - 1, cy - 2, 6, 5, light)
			_rect(img, cx - 3, cy - 5, 4, 2, glint)
			_rect(img, cx - (6 if side == 1 else 0), cy - 1, 6, 2, ink)
		_outline_image(img, ink)
		if giant:
			img.resize(96, 96, Image.INTERPOLATE_NEAREST)
		return ImageTexture.create_from_image(img)
	)


static func get_item_icon(icon_id: String) -> Texture2D:
	return _get_cached("icon_%s" % icon_id, func() -> Texture2D:
		var custom := load_first_or_fallback(["res://assets/icons/%s.png" % icon_id])
		if custom != null:
			return custom
		var img := _make_img(32, 32)
		var outline := Color("#1c2029")
		match icon_id:
			"ah_hai_pocketwatch":
				_ellipse(img, 16, 5, 4, 4, Color("#f7bc53"))
				_ellipse(img, 16, 5, 2, 2, Color.TRANSPARENT)
				_ellipse(img, 16, 18, 11, 11, Color("#ae6133"))
				_ellipse(img, 16, 17, 10, 10, Color("#ffce66"))
				_ellipse(img, 16, 17, 8, 8, Color("#ffefc3"))
				_rect(img, 15, 10, 2, 8, outline)
				_rect(img, 16, 16, 5, 2, outline)
				_rect(img, 15, 16, 2, 2, Color("#de5339"))
			"tidal_glow_crystal":
				for i in [-1, 1, 0]:
					for y in range(22 - absi(i) * 8):
						var w := mini(4, mini(y + 1, 22 - absi(i) * 8 - y))
						var row := 5 + absi(i) * 8 + y
						_rect(img, 16 + i * 8 - w, row, w, 1, Color("#71ffee"))
						_rect(img, 16 + i * 8, row, w, 1, Color("#207bc8"))
				_rect(img, 14, 8, 2, 9, Color.WHITE)
			"abyssal_pearl_ring":
				_ellipse(img, 16, 19, 10, 10, Color("#4f83ce"))
				_ellipse(img, 16, 18, 9, 9, Color("#95ffed"))
				_ellipse(img, 16, 19, 6, 7, Color.TRANSPARENT)
				_rect(img, 7, 9, 18, 4, Color("#fcc972"))
				_ellipse(img, 16, 10, 7, 7, Color("#366fd5"))
				_ellipse(img, 16, 9, 5, 5, Color("#69f6ff"))
				_ellipse(img, 14, 7, 2, 2, Color.WHITE)
			"tidal_surge_blade":
				for i in range(24):
					var w := mini(4, i + 1)
					_rect(img, 27 - i - w, 4 + i, w, 1, Color("#dcffff") if i < 17 else outline)
					_rect(img, 27 - i, 4 + i, w, 1, Color("#18bed4") if i < 17 else Color("#425493"))
				for i in range(13):
					_rect(img, i + 3, 14 + i, 3, 2, Color("#ffc56a"))
				_ellipse(img, 10, 21, 3, 3, Color("#4775ce"))
				_px(img, 9, 20, Color.WHITE)
			"pine_herb":
				_rect(img, 14, 15, 3, 12, Color("#498245"))
				_ellipse(img, 11, 13, 5, 4, Color("#72c462"))
				_ellipse(img, 20, 12, 5, 4, Color("#8ce079"))
				_ellipse(img, 16, 8, 4, 4, Color("#ffe98a"))
			"blue_crystal_ore":
				_rect(img, 13, 6, 6, 20, Color("#4fd9ff"))
				_rect(img, 9, 12, 5, 13, Color("#2f99cc"))
				_rect(img, 19, 14, 5, 11, Color("#7ef2ff"))
				_rect(img, 14, 8, 2, 9, Color("#e8ffff"))
			"sea_breeze_blade":
				for i in range(14):
					_rect(img, 8 + i, 21 - i, 4, 4, Color("#cceeff"))
					_rect(img, 9 + i, 21 - i, 2, 2, Color("#ffffff"))
				_rect(img, 7, 19, 7, 3, Color("#f2cf66"))
				_rect(img, 5, 22, 4, 5, Color("#7d4f32"))
			"ancient_tree_charm":
				_ellipse(img, 16, 17, 10, 10, Color("#d9b359"))
				_ellipse(img, 16, 17, 7, 7, Color("#499e5b"))
				_ellipse(img, 16, 17, 4, 4, Color("#a3f59b"))
				_rect(img, 14, 4, 4, 5, Color("#f2cf66"))
			"gale_cleaver_blade":
				for i in range(15):
					_rect(img, 8 + i, 21 - i, 4, 4, Color("#7ef5ff"))
					_rect(img, 9 + i, 21 - i, 2, 2, Color("#f2ffff"))
				_rect(img, 7, 19, 8, 3, Color("#f2cf66"))
				_rect(img, 5, 22, 4, 5, Color("#3a6985"))
				_rect(img, 19, 6, 6, 3, Color("#aef9ff"))
			"tide_triple_bow":
				_rect(img, 17, 6, 3, 20, Color("#99653d"))
				_rect(img, 13, 5, 5, 3, Color("#b88052"))
				_rect(img, 13, 24, 5, 3, Color("#b88052"))
				_rect(img, 13, 8, 1, 16, Color("#7ef5ff"))
				_rect(img, 8, 15, 16, 2, Color("#e8f8ff"))
				_rect(img, 12, 10, 11, 2, Color("#7ef5ff"))
				_rect(img, 12, 20, 11, 2, Color("#7ef5ff"))
			"zephyr_stride_cloak":
				_rect(img, 9, 7, 14, 5, Color("#3aa89f"))
				_rect(img, 7, 12, 18, 13, Color("#2f8785"))
				_rect(img, 10, 12, 6, 11, Color("#6fe8d8"))
				_rect(img, 7, 23, 18, 3, Color("#f2cf66"))
				_rect(img, 14, 9, 4, 3, Color("#ffe98a"))
			"healing_potion":
				_rect(img, 13, 5, 6, 3, Color("#c79a52"))
				_rect(img, 12, 8, 8, 4, Color("#c5dbe8"))
				_ellipse(img, 16, 19, 8, 8, Color("#c92c38"))
				_ellipse(img, 16, 18, 6, 6, Color("#eb4b55"))
				_ellipse(img, 13, 16, 2.5, 3.0, Color("#ffb0a8"))
				_rect(img, 12, 12, 8, 2, Color("#f0f8ff"))
			"treant_heart_ring":
				_ellipse(img, 16, 18, 9, 8, Color("#c99d49"))
				_ellipse(img, 16, 18, 6, 5, Color(0, 0, 0, 0))
				_ellipse(img, 16, 10, 5, 4, Color("#49c97a"))
				_ellipse(img, 16, 10, 3, 2.5, Color("#b8ff9e"))
				_px(img, 15, 9, Color("#ffffff"))
			_:
				_ellipse(img, 16, 16, 9, 9, Color("#99c2ff"))
		_outline_image(img, outline)
		return ImageTexture.create_from_image(img)
	)


static func get_wind_wave_texture() -> Texture2D:
	return PixelArtTown.get_wind_wave_texture()
