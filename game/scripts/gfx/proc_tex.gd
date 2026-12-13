class_name ProcTex
extends RefCounted

static var _cache: Dictionary = {}

const STREET_VARIANTS := 8
const STREET_BRANDS := ["Wężyk", "Rynnica", "Rumianek", "Patriotex", "Mussel", "Paliwex", "Łukasiewicz", "Naftopol", "PTM"]
const STREET_PALETTE := [Color("#176062"), Color("#81355b"), Color("#4b632d"), Color("#842e27"), Color("#355682"), Color("#373d47"), Color("#634d23"), Color("#185c80"), Color("#623c5a")]
const STREET_LINES := ["OPEN LATE", "WEEKLY DEALS", "FRESH TODAY", "BUILT TO LAST", "TAKE A BREAK", "FUEL UP", "ON THE ROAD", "KEEP MOVING", "JOIN THE CLUB"]


static func street_art(kind: int) -> Texture2D:
	var key := "street_%d" % kind
	if _cache.has(key):
		return _cache[key]
	var size := Vector2i(288, 96)
	match kind:
		PropMeshes.CITYLIGHT: size = Vector2i(120, 176)
		PropMeshes.POSTER_COLUMN: size = Vector2i(384, 208)
		PropMeshes.NOTICE_BOARD: size = Vector2i(216, 112)
		PropMeshes.SIGN_DIRECTION, PropMeshes.SIGN_DIRECTION_PLATE: size = Vector2i(192, 48)
		PropMeshes.SIGN_B18: size = Vector2i(96, 40)
	var atlas := _new_img(size.x, size.y * STREET_VARIANTS)
	for variant in STREET_VARIANTS:
		var img := _new_img(size.x, size.y)
		var rng := RandomNumberGenerator.new()
		rng.seed = 3719 + variant * 47 + kind * 127
		match kind:
			PropMeshes.SIGN_DIRECTION, PropMeshes.SIGN_DIRECTION_PLATE:
				var palette := [Color("#164b92"), Color("#176843"), Color("#efd34c")]
				var ink := Color("#212324") if variant % 3 == 2 else Color.WHITE
				img.fill(ink)
				img.fill_rect(Rect2i(3, 3, 186, 42), palette[variant % 3])
				var labels := ["← Testowo", "Brzeziny ↑", "→ Łąkowo", "→ Śródmieście", "Zalesie ↑", "← Żurawice", "Parkowa ↑", "→ Różan"]
				_street_text(img, labels[variant], Rect2i(0, 0, 192, 48), 2, ink)
			PropMeshes.SIGN_B18:
				img.fill(Color("#f7f5eb"))
				var limits := ["3.5 t", "7.5 t", "12 t", "18 t", "20 t", "24 t", "30 t", "40 t"]
				_street_text(img, limits[variant], Rect2i(Vector2i.ZERO, size), 3, Color("#181819"))
			PropMeshes.POSTER_COLUMN:
				img.fill(Color("#66584a"))
				for y in 2:
					for x in 4:
						var paper := Rect2i(x * 96 + rng.randi_range(0, 12), y * 98 + rng.randi_range(5, 18), 91, 87)
						_street_paper(img, paper, rng.randi_range(0, 8), rng)
			PropMeshes.NOTICE_BOARD:
				img.fill(Color("#414942"))
				_street_text(img, "TOWN NOTICES", Rect2i(0, 2, 216, 27), 2, Color("#ede5ca"))
				for i in 3:
					var paper := Rect2i(9 + i * 69, 33 + i % 2 * 7, 61, 63)
					img.fill_rect(paper, [Color("#f1e7cc"), Color("#e8d1a5"), Color("#dce4d1")][i])
					var labels := ["MARKET", "MEETING", "ROADWORK"]
					_street_text(img, labels[(i + variant) % 3], Rect2i(paper.position, Vector2i(61, 26)), 1, Color("#222b2e"))
					for line in 4:
						img.fill_rect(Rect2i(paper.position + Vector2i(6, 25 + line * 7), Vector2i(rng.randi_range(23, 49), 2)), Color("#777364"))
			_:
				_street_ad(img, Rect2i(Vector2i.ZERO, size), (variant + kind) % STREET_BRANDS.size(), rng)
		atlas.blit_rect(img, Rect2i(Vector2i.ZERO, size), Vector2i(0, size.y * variant))
	_cache[key] = _finish(atlas)
	return _cache[key]


static func _street_text(img: Image, value: String, area: Rect2i, max_scale: int, ink: Color) -> void:
	var scale_px := clampi(floori(float(area.size.x - 6) / PixelFont.width(value, 1)), 1, max_scale)
	var at := area.position + Vector2i((area.size.x - PixelFont.width(value, scale_px)) >> 1, (area.size.y - PixelFont.HEIGHT * scale_px) >> 1)
	PixelFont.draw(img, value, at, scale_px, ink)


static func _street_ad(img: Image, rect: Rect2i, brand: int, rng: RandomNumberGenerator) -> void:
	var bg: Color = STREET_PALETTE[brand]
	var ink := Color("#fff4d8")
	img.fill_rect(rect, bg)
	var w := rect.size.x
	var h := rect.size.y
	var origin := rect.position
	for stripe in 4:
		var start := 4 + stripe * 5
		img.fill_rect(Rect2i(origin + Vector2i(start, 0), Vector2i(2, h)), bg.lightened(0.13))
	var inset := Rect2i(origin + Vector2i(12, 4), Vector2i(w - 18, h - 8))
	_street_text(img, STREET_BRANDS[brand], Rect2i(inset.position, Vector2i(inset.size.x, h / 3)), 5, ink)
	_street_text(img, STREET_LINES[brand], Rect2i(origin + Vector2i(12, h / 3), Vector2i(w - 18, h / 4)), 2, ink)
	var price := "%d.%02d zł" % [rng.randi_range(2, 19), rng.randi_range(1, 9) * 10 + 9]
	var badge := Rect2i(origin + Vector2i(w / 5, 2 * h / 3), Vector2i(3 * w / 5, h / 4))
	img.fill_rect(badge, Color("#f5d365"))
	_street_text(img, price, badge, 3, Color("#28241d"))


static func _street_paper(img: Image, rect: Rect2i, brand: int, rng: RandomNumberGenerator) -> void:
	var paper := _new_img(rect.size.x, rect.size.y)
	_street_ad(paper, Rect2i(Vector2i.ZERO, rect.size), brand, rng)
	var backing := Color("#bbae92")
	img.fill_rect(Rect2i(rect.position - Vector2i(1, 3), Vector2i(rect.size.x + 3, rect.size.y + 3)), backing)
	for x in rect.size.x:
		var tear := rng.randi_range(0, 4) + (5 if x > 62 else 0)
		var height_px := rect.size.y - tear
		img.blit_rect(paper, Rect2i(x, 0, 1, height_px), rect.position + Vector2i(x, 0))
		img.fill_rect(Rect2i(rect.position + Vector2i(x, height_px), Vector2i(1, 1)), Color("#efe3cd"))


static func _new_img(w: int, h: int) -> Image:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


static func _finish(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _in_rrect(x: float, y: float, x0: float, y0: float, x1: float, y1: float, r: float) -> bool:
	if x < x0 or x > x1 or y < y0 or y > y1:
		return false
	var cx := clampf(x, x0 + r, x1 - r)
	var cy := clampf(y, y0 + r, y1 - r)
	return Vector2(x - cx, y - cy).length() <= r


static func _rrect(img: Image, x0: float, y0: float, x1: float, y1: float, r: float, col: Color) -> void:
	var w := img.get_width()
	for y in range(maxi(int(y0), 0), mini(int(ceil(y1)), img.get_height() - 1) + 1):
		var py := y + 0.5
		if py < y0 or py > y1:
			continue
		var dy := maxf(maxf(y0 + r - py, py - (y1 - r)), 0.0)
		if dy > r:
			continue
		var hc := sqrt(r * r - dy * dy)
		var xa := maxi(int(ceil(maxf(x0, x0 + r - hc) - 0.5)), maxi(int(x0), 0))
		var xb := mini(int(floor(minf(x1, x1 - r + hc) - 0.5)), mini(int(ceil(x1)), w - 1))
		if xb >= xa:
			img.fill_rect(Rect2i(xa, y, xb - xa + 1, 1), col)


static func person(jacket: Color, cap := Color(0, 0, 0, 0)) -> Texture2D:
	var key := "person_%s_%s" % [jacket.to_html(), cap.to_html()]
	if _cache.has(key):
		return _cache[key]
	var img := _new_img(32, 32)
	for y in 32:
		for x in 32:
			var p := Vector2(x + 0.5 - 16.0, y + 0.5 - 17.0)
			if (p.x * p.x) / (13.0 * 13.0) + (p.y * p.y) / (7.0 * 7.0) <= 1.0:
				img.set_pixel(x, y, jacket.darkened(absf(p.x) / 40.0))
	for y in 32:
		for x in 32:
			var d := Vector2(x + 0.5 - 16.0, y + 0.5 - 16.0).length()
			if d <= 6.0:
				img.set_pixel(x, y, Color(0.25, 0.17, 0.1).lightened(0.15 - d / 40.0))
	_rrect(img, 13, 6, 19, 9, 2, Color(0.86, 0.68, 0.55))
	if cap.a > 0.0:
		for y in 32:
			for x in 32:
				var d := Vector2(x + 0.5 - 16.0, y + 0.5 - 16.5).length()
				if d <= 5.6:
					img.set_pixel(x, y, cap.lightened(0.1 - d / 50.0))
		_rrect(img, 12, 8, 20, 11, 1, cap.darkened(0.3))
	var tex := _finish(img)
	_cache[key] = tex
	return tex


static func puff() -> Texture2D:
	if _cache.has("puff"):
		return _cache["puff"]
	var img := _new_img(32, 32)
	for y in 32:
		for x in 32:
			var d := Vector2(x + 0.5 - 16.0, y + 0.5 - 16.0).length() / 16.0
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	var tex := _finish(img)
	_cache["puff"] = tex
	return tex


static func wall() -> Texture2D:
	if _cache.has("wall"):
		return _cache["wall"]
	var n := FastNoiseLite.new()
	n.seed = 41
	n.frequency = 0.09
	n.fractal_octaves = 4
	var src := n.get_seamless_image(128, 128)
	var img := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var v := lerpf(0.55, 1.0, src.get_pixel(x, y).r)
			img.set_pixel(x, y, Color(v, v, v))
	var tex := _finish(img)
	_cache["wall"] = tex
	return tex


static func roof() -> Texture2D:
	if _cache.has("roof"):
		return _cache["roof"]
	var n := FastNoiseLite.new()
	n.seed = 77
	n.frequency = 0.05
	n.fractal_octaves = 3
	var src := n.get_seamless_image(64, 64)
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		var row := y / 8
		var ry := y % 8
		for x in 64:
			var xs := x + (row % 2) * 8
			var v := lerpf(0.8, 1.0, src.get_pixel(x, y).r)
			var tile := fposmod(sin(float(row * 7 + (xs / 16) % 4) * 12.9898) * 43758.5453, 1.0)
			v *= 0.93 + 0.07 * tile
			if ry == 7:
				v *= 0.76
			elif ry == 6:
				v *= 0.92
			if xs % 16 == 0 and ry < 7:
				v *= 0.88
			img.set_pixel(x, y, Color(v, v, v))
	var tex := _finish(img)
	_cache["roof"] = tex
	return tex


static func noise_gray(seed_v: int, lo: float, hi: float, freq: float) -> Texture2D:
	var key := "noise_%d_%f_%f_%f" % [seed_v, lo, hi, freq]
	if _cache.has(key):
		return _cache[key]
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.frequency = freq
	n.fractal_octaves = 4
	var src := n.get_seamless_image(128, 128)
	var img := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var v := lerpf(lo, hi, src.get_pixel(x, y).r)
			img.set_pixel(x, y, Color(v, v, v))
	var tex := _finish(img)
	_cache[key] = tex
	return tex
