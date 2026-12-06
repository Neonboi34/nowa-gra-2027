class_name ProcTex
extends RefCounted

static var _cache: Dictionary = {}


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


static func _shade_edges(img: Image, amount: float) -> void:
	var w := img.get_width()
	var cols: Array[int] = []
	for x in w:
		if absf((x + 0.5) / w - 0.5) * 2.0 > 0.8:
			cols.append(x)
	for y in img.get_height():
		for x in cols:
			var c := img.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			var e := absf((x + 0.5) / w - 0.5) * 2.0
			img.set_pixel(x, y, c.darkened(amount * (e - 0.8) / 0.2))


static func car(col: Color, variant: int = 0) -> Texture2D:
	var key := "car_%s_%d" % [col.to_html(), variant]
	if _cache.has(key):
		return _cache[key]
	var img := _new_img(48, 100)
	var glass := Color(0.1, 0.13, 0.18)
	_rrect(img, 3, 2, 45, 98, 10, col)
	var roof_end := 86 if variant == 1 else 72
	_rrect(img, 7, 30, 41, 44, 4, glass)
	_rrect(img, 8, 44, 40, roof_end, 3, col.lightened(0.12))
	if variant != 1:
		_rrect(img, 8, 72, 40, 82, 3, glass)
	else:
		_rrect(img, 8, 86, 40, 94, 2, glass)
	_rrect(img, 6, 3, 14, 7, 2, Color(0.22, 0.22, 0.23))
	_rrect(img, 34, 3, 42, 7, 2, Color(0.22, 0.22, 0.23))
	_rrect(img, 6, 94, 13, 97, 1, Color(0.3, 0.06, 0.05))
	_rrect(img, 35, 94, 42, 97, 1, Color(0.3, 0.06, 0.05))
	for y in range(10, 28):
		var c := img.get_pixel(24, y)
		img.set_pixel(24, y, c.darkened(0.08))
	if variant == 2:
		var blue := Color(0.1, 0.2, 0.55)
		_rrect(img, 3, 46, 7, 70, 1, blue)
		_rrect(img, 41, 46, 45, 70, 1, blue)
		_rrect(img, 3, 12, 45, 17, 1, blue)
		_rrect(img, 3, 86, 45, 90, 1, blue)
	_shade_edges(img, 0.35)
	var tex := _finish(img)
	_cache[key] = tex
	return tex


static func bus(col: Color) -> Texture2D:
	var key := "bus_%s" % col.to_html()
	if _cache.has(key):
		return _cache[key]
	var img := _new_img(56, 260)
	var roof := Color(0.9, 0.9, 0.88)
	_rrect(img, 2, 2, 54, 258, 6, col)
	_rrect(img, 5, 16, 51, 254, 4, roof)
	_rrect(img, 5, 3, 51, 15, 4, Color(0.1, 0.13, 0.18))
	_rrect(img, 14, 60, 42, 100, 3, Color(0.62, 0.64, 0.66))
	_rrect(img, 14, 170, 42, 200, 3, Color(0.62, 0.64, 0.66))
	_rrect(img, 18, 120, 38, 134, 2, Color(0.55, 0.57, 0.6))
	_rrect(img, 18, 215, 38, 229, 2, Color(0.55, 0.57, 0.6))
	_rrect(img, 4, 2, 12, 5, 1, Color(1.0, 0.97, 0.8))
	_rrect(img, 44, 2, 52, 5, 1, Color(1.0, 0.97, 0.8))
	_shade_edges(img, 0.3)
	var tex := _finish(img)
	_cache[key] = tex
	return tex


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
