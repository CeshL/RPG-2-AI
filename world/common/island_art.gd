extends RefCounted
## 仅绘制原生像素。每种外景只建一次纹理，替换图沿用相同画布和脚底。
const INK := Color("#303143")
const OAK := Color("#875136")
const HONEY := Color("#d79652")
const LIGHT := Color("#ffe4a0")
const TEAL := Color("#367374")

var img: Image
var rng := RandomNumberGenerator.new()


static func texture(key: String, painter: Callable) -> Texture2D:
	return PixelArtFactory._get_cached("island_" + key, func() -> Texture2D:
		return PixelArtFactory.load_first_or_fallback(["res://assets/sprites/props/%s.png" % key], painter)
	)


func start(w: int, h: int) -> void:
	img = PixelArtFactory._make_img(w, h)
	rng.seed = w * 203 + h


func finish() -> Texture2D:
	PixelArtFactory._outline_image(img, INK)
	return ImageTexture.create_from_image(img)


# 横向海纹跨过港口、渔巷与浅滩。第一列从浅湾颜色渐变到外海。
static func sea(depth: int, pattern: int) -> Texture2D:
	var band := clampi(depth, 0, 7)
	var v := posmod(pattern, 9)
	return texture("open_sea_%d_%d" % [band, v], func() -> Texture2D:
		var tile := PixelArtFactory._make_img(32, 32)
		var random := RandomNumberGenerator.new()
		random.seed = 754 + v * 47 + band
		for x in 32:
			var t := minf(1, (band + x / 32.0) / 7)
			var c := Color("#309caf").lerp(Color("#245487"), t)
			tile.fill_rect(Rect2i(x, 0, 1, 32), c)
		for i in 10:
			var x := random.randi_range(0, 22)
			var y := random.randi_range(0, 30)
			var c := tile.get_pixel(x, y)
			var w := random.randi_range(3, mini(16, 32 - x))
			tile.fill_rect(Rect2i(x, y, w, 1), c.darkened(0.1) if i < 6 else c.lightened(0.15))
			if i == 9:
				tile.fill_rect(Rect2i(x + 2, y + 1, 3, 1), c.lightened(0.44))
		return ImageTexture.create_from_image(tile)
	)


func bar(x: int, y: int, w: int, h: int, c: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h), c)


func oval(x: int, y: int, w: int, h: int, c: Color) -> void:
	PixelArtFactory._ellipse(img, x, y, w, h, c)


func beam(x: int, y: int, w: int, h: int) -> void:
	bar(x, y, w, h, INK)
	bar(x + 1, y + 1, w - 2, h - 2, OAK)
	bar(x + 1, y + 1, w - 2, 1, HONEY)
	bar(x + 1, y + 1, 1, h - 2, HONEY)


# 塔体逐层收分，砖缝随弧面下沉。灯塔和风车共用砌体与拱门。
func tower(lighthouse: bool) -> Texture2D:
	var height := 264 if lighthouse else 176
	var roof := 85 if lighthouse else 52
	start(144, height)
	for y in range(roof, height - 14):
		var t := float(y - roof) / (height - 14 - roof)
		var half := roundi(30 + t * 19)
		for x in range(-half, half + 1):
			var u := float(x) / half
			var v := y + roundi(10 * (1 - u * u))
			var stone := Color("#e7e1cb") if lighthouse else Color("#f3cc8c")
			if lighthouse and y > 122 and y < 147:
				stone = Color("#ba5945")
			var seam := (x + 80 + int(y / 9.0) * 8) % 17
			var shade := 0.05 if u < -0.62 else (0.0 if u < 0.1 else (0.21 if u < 0.66 else 0.44))
			if y % 9 == 0 or seam < 1 or y < roof + 10:
				shade += 0.15
			if y % 9 == 1 or seam == 1:
				shade -= 0.06
			img.set_pixel(x + 72, v, stone.lerp(Color("#273450"), shade + rng.randf_range(0, 0.045)))
	for y in range(roof + 30, height - 60, 48):
		for x in [55, 91]:
			bar(x - 2, y - 2, 11, 18, INK)
			bar(x, y, 7, 13, TEAL)
			bar(x, y, 3, 8, Color("#91ccd2"))
			bar(x - 4, y + 14, 15, 3, OAK)
	var door_y := height - 34
	oval(72, door_y, 16, 17, INK)
	bar(56, door_y, 32, 30, INK)
	oval(72, door_y, 12, 13, OAK)
	for x in 5:
		bar(60 + x * 5, door_y, 4, 28, OAK.lightened(0.03 * x))
	for y in [door_y + 5, door_y + 21]:
		bar(60, y, 24, 3, INK)
	oval(80, door_y + 13, 2, 2, LIGHT)
	beam(51, height - 6, 42, 5)
	if lighthouse:
		# 铜顶、玻璃分面、金色棱镜与环形铁栏。
		bar(45, 34, 54, 42, INK)
		for x in range(48, 98, 10):
			bar(x, 37, 8, 35, TEAL)
			bar(x, 38, 5, 29, Color("#74bfc4"))
			bar(x, 39, 2, 14, Color("#d6fff5"))
		for y in range(-15, 16):
			var w := 12 - int(abs(y) * 0.7)
			bar(72 - w, 54 + y, w * 2, 1, Color("#ffb34e"))
			bar(72 - w, 54 + y, w, 1, LIGHT)
		for x in range(28, 118, 8):
			bar(x, 65, 2, 15, INK)
		beam(26, 62, 92, 4)
		beam(24, 77, 96, 10)
	else:
		for x in range(14, 131, 10):
			beam(x, 101, 5, 17)
		beam(11, 99, 122, 5)
		beam(8, 114, 128, 8)
	var eave := 34 if lighthouse else 55
	beam(70, 2, 5, 22)
	oval(72, 5, 4, 4, LIGHT)
	for y in range(12, eave):
		var r := 5 + roundi((y - 12) * (32.0 if lighthouse else 43.0) / (eave - 12))
		var tile := TEAL if lighthouse else Color("#aa4836")
		if y % 7 == 0:
			tile = tile.lightened(0.24)
		bar(72 - r, y, 2 * r, 1, tile)
		bar(72 - r, y, 4, 1, tile.lightened(0.32))
		bar(72 + int(r * 0.22), y, int(r * 0.78), 1, tile.darkened(0.34))
	beam(31 if lighthouse else 19, eave, 82 if lighthouse else 106, 6)
	return finish()


func sails() -> Texture2D:
	start(200, 200)
	for arm in 4:
		for r in range(4, 97):
			var span := 21 if r > 23 else 3
			for s in range(-3, span):
				var p := Vector2i(100, 100) + Vector2i(Vector2.RIGHT.rotated(arm * PI / 2.0).round()) * r
				var color := Color("#fff1c6") if s < 16 else Color("#eac28a")
				if s <= 2 or s == 20 or r % 14 < 2 or r > 93 or r == 24:
					color = HONEY if s == -1 or r % 14 == 1 else OAK
				p += Vector2i(Vector2.DOWN.rotated(arm * PI / 2.0).round()) * s
				img.set_pixelv(p, color)
	oval(100, 100, 12, 12, INK)
	oval(100, 99, 9, 9, HONEY)
	oval(100, 100, 5, 5, OAK)
	oval(98, 97, 2, 2, LIGHT)
	return finish()


func stone(kind: int, reef := false) -> Texture2D:
	var h := (32 if reef else 88) + kind * (6 if reef else 19)
	start(72, h)
	var top := 10 + kind
	for x in range(7, 65):
		var d := x - 36
		var crown := top + int(abs(d) * 0.27 + sin(x * 0.25) * 2 + d * 0.13)
		var foot := h - 3 - int(abs(d) * 0.28)
		for y in range(crown, foot):
			if abs(d + sin(y * 0.08) * 2) > 19 + 11.0 * y / h:
				continue
			var vein := d + int(y * 0.07 + sin(y * 0.14))
			var c := Color("#52697a") if vein > -10 else Color("#829598")
			if vein > 11 or (vein + 48) % 14 == 0:
				c = Color("#344459")
			if y < crown + 6:
				c = Color("#96afb0")
			if rng.randf() < 0.05:
				c = c.lightened(0.12)
			if not reef and (y < crown + 3 + (x * 13 % 11) or foot - y < (x * 7 % 12)):
				c = Color("#84aa62") if y <= crown + 3 else Color("#486e50")
			img.set_pixel(x, y, c)
	if not reef:
		var cy := int(h * 0.52)
		for i in range(-12, 13):
			var dx := 8 - int(abs(i) * 0.65)
			for side in [-1, 1]:
				bar(33 + side * dx, cy + i, 3, 2, INK)
				bar(33 + side * dx, cy + i, 1, 1, Color("#8ac6b9"))
		bar(33, cy - 4, 2, 24 + kind, Color("#87b4ac"))
	return finish()


func pier_prop(net: bool) -> Texture2D:
	start(112, 72)
	for x in [6, 98]:
		beam(x, 5, 8, 65)
		for y in [13, 16, 58]:
			bar(x - 1, y, 10, 2, LIGHT)
	beam(2, 8, 108, 6)
	if net:
		for x in range(14, 98):
			var sag := roundi(11 * sin((x - 14) * PI / 84))
			for y in range(0, 36):
				if (x + y) % 9 == 0 or (x - y) % 9 == 0 or y == 35:
					img.set_pixel(x, 14 + y + sag, Color("#bcd5c1") if y % 3 else TEAL)
			if x % 14 == 0:
				oval(x, 15 + sag, 3, 4, Color("#e37043"))
	else:
		for x in [30, 77]:
			bar(x, 14, 2, 38, INK)
			oval(x, 24, 4, 5, HONEY)
		for y in range(40, 62, 6):
			var trim := (y - 40) * 2
			beam(12 + trim, y, 88 - trim * 2, 7)
		for x in [23, 77]:
			beam(x, 56, 10, 13)
	return finish()


func hay() -> Texture2D:
	start(68, 52)
	for y in range(3, 50):
		var w := mini(30, roundi(5 * sqrt(y)))
		bar(34 - w, y, 2 * w, 1, Color("#c48234") if y > 39 else Color("#e8ae42"))
		for i in 8:
			bar(34 + rng.randi_range(-w, w), y, 2, 2, LIGHT if i < 4 else HONEY)
	for x in [19, 46]:
		beam(x, 9, 4, 40)
	return finish()


func granary() -> Texture2D:
	start(134, 126)
	for x in range(13, 120, 12):
		beam(x, 52, 12, 70)
	for y in [55, 80, 114]:
		beam(8, y, 118, 8)
	for y in range(5, 62):
		var w := 4 + roundi(59 * pow((y - 5) / 56.0, 0.76))
		var red := Color("#ad4931") if y % 7 != 0 else Color("#783c34")
		bar(67 - w, y, w * 2, 1, red)
		bar(67 - w, y, 5, 1, Color("#ec9650"))
		bar(67 + w - 6, y, 6, 1, Color("#683b35"))
		if y > 18:
			var inner := roundi((y - 18) * 0.70)
			bar(67 - inner, y, inner * 2, 1, LIGHT)
	beam(54, 39, 26, 24)
	bar(57, 42, 20, 18, INK)
	for x in [45, 67]:
		beam(x, 78, 22, 44)
		for i in 36:
			var d := int(i * 0.48)
			bar(x + 1 + d, 82 + i, 3, 1, LIGHT)
			bar(x + 18 - d, 82 + i, 3, 1, LIGHT)
	for x in [23, 94]:
		bar(x, 66, 16, 11, INK)
		bar(x + 2, 68, 12, 7, HONEY)
		bar(x + 7, 66, 2, 11, OAK)
	return finish()


func blossoms(cool: bool) -> Texture2D:
	start(58, 26)
	for i in 20:
		var x := rng.randi_range(4, 53)
		var y := rng.randi_range(5, 20)
		bar(x, y, 2, 5, Color("#457057"))
		bar(x - 2, y + 2, 3, 2, Color("#9ec66a"))
		if i % 3 == 0:
			bar(x - 1, y - 1, 4, 3, Color("#a0e2ea") if cool else Color("#ffe47a"))
			bar(x, y - 2, 2, 2, Color("#ffffe7"))
	return ImageTexture.create_from_image(img)


func fence() -> Texture2D:
	start(96, 32)
	for y in [9, 20]:
		beam(1, y, 94, 6)
	for x in [4, 46, 85]:
		beam(x, 2, 7, 29)
	return finish()


func fish() -> Texture2D:
	start(64, 20)
	beam(1, 1, 62, 18)
	for i in 3:
		var x := i * 18 + 12
		oval(x, 9, 7, 4, Color("#62b6c9") if i != 1 else Color("#e77452"))
		bar(x - 5, 10, 10, 2, Color("#d2eded"))
		bar(x - 4, 8, 2, 2, INK)
		bar(x + 6, 6, 3, 7, TEAL)
	return finish()
