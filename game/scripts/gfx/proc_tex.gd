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
