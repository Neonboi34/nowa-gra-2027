class_name InteriorFurniture
extends RefCounted

const GOODS: Array[Color] = [
	Color(0.85, 0.3, 0.25), Color(0.95, 0.8, 0.25), Color(0.3, 0.6, 0.85), Color(0.4, 0.75, 0.4),
	Color(0.9, 0.9, 0.85), Color(0.7, 0.4, 0.75), Color(0.95, 0.55, 0.2),
]
const WHITE := Color(0.92, 0.93, 0.94)
const DARK := Color(0.1, 0.1, 0.12)
const METAL := Color(0.55, 0.57, 0.6)
const GLASS := Color(0.62, 0.8, 0.88)
const GREEN := Color(0.25, 0.5, 0.25)


static func _p(cx: float, cy: float, cz: float, sx: float, sy: float, sz: float, col: Color) -> Array:
	return [Vector3(cx, cy, cz), Vector3(sx, sy, sz), col]


static func _legs(out: Array, w: float, d: float, h: float, t: float, col: Color, inset := 0.1) -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			out.append(_p(sx * (w * 0.5 - inset), h * 0.5, sz * (d * 0.5 - inset), t, h, t, col))


static func _goods(out: Array, w: float, y: float, z: float, d: float, n: int, seed_i: int) -> void:
	var step := w / float(n)
	for i in n:
		var g := GOODS[(seed_i + i * 3) % GOODS.size()]
		var hh := 0.35 + 0.1 * float((seed_i + i) % 3)
		out.append(_p(-w * 0.5 + step * (i + 0.5), y + hh * 0.5, z, step * 0.78, hh, d, g))


static func parts(type: String, s: Vector3, col: Color, col2: Color) -> Array:
	var out: Array = []
	var w := s.x
	var h := s.y
	var d := s.z
	match type:
		"table":
			out.append(_p(0, h - 0.075, 0, w, 0.15, d, col))
			_legs(out, w, d, h - 0.15, 0.18, col.darkened(0.2))
		"chair":
			out.append(_p(0, 0.85, 0, w, 0.12, d, col))
			_legs(out, w, d, 0.8, 0.1, col.darkened(0.2), 0.06)
			out.append(_p(0, 1.28, -d * 0.5 + 0.06, w, 0.85, 0.12, col))
		"bed":
			out.append(_p(0, 0.25, 0, w, 0.5, d, col))
			out.append(_p(0, 0.68, 0.05, w - 0.2, 0.36, d - 0.2, WHITE))
			out.append(_p(0, 0.9, 0.55, w - 0.25, 0.1, d * 0.58, col2))
			out.append(_p(-w * 0.22, 0.98, -d * 0.5 + 0.55, w * 0.34, 0.2, 0.7, WHITE.darkened(0.05)))
			out.append(_p(w * 0.22, 0.98, -d * 0.5 + 0.55, w * 0.34, 0.2, 0.7, WHITE.darkened(0.05)))
			out.append(_p(0, 0.75, -d * 0.5 + 0.07, w, 1.1, 0.14, col.darkened(0.15)))
		"wardrobe":
			out.append(_p(0, h * 0.5, 0, w, h, d, col))
			out.append(_p(0, h * 0.5, d * 0.5 + 0.01, 0.06, h * 0.9, 0.04, col.darkened(0.4)))
			out.append(_p(-0.25, h * 0.5, d * 0.5 + 0.03, 0.08, 0.35, 0.06, METAL))
			out.append(_p(0.25, h * 0.5, d * 0.5 + 0.03, 0.08, 0.35, 0.06, METAL))
		"nightstand":
			out.append(_p(0, h * 0.5, 0, w, h, d, col))
			out.append(_p(0, h * 0.62, d * 0.5 + 0.01, w * 0.8, 0.04, 0.03, col.darkened(0.4)))
			out.append(_p(0, h * 0.35, d * 0.5 + 0.02, 0.3, 0.06, 0.05, METAL))
		"sofa":
			out.append(_p(0, 0.3, 0, w, 0.6, d, col.darkened(0.15)))
			out.append(_p(0, 0.78, 0.2, w - 0.9, 0.36, d - 0.5, col))
			out.append(_p(0, 1.0, -d * 0.5 + 0.25, w, 1.0, 0.5, col))
			out.append(_p(-w * 0.5 + 0.22, 0.75, 0, 0.44, 0.9, d, col.darkened(0.1)))
			out.append(_p(w * 0.5 - 0.22, 0.75, 0, 0.44, 0.9, d, col.darkened(0.1)))
		"coffee":
			out.append(_p(0, h - 0.05, 0, w, 0.1, d, col))
			_legs(out, w, d, h - 0.1, 0.12, col.darkened(0.2))
		"tv":
			out.append(_p(0, 0.35, 0, w, 0.7, d, col))
			out.append(_p(0, 1.3, 0, w * 0.88, 1.0, 0.12, DARK))
			out.append(_p(0, 0.78, 0, 0.5, 0.15, 0.3, DARK))
		"bookshelf", "shelf":
			var shop := type == "shelf"
			out.append(_p(0, h * 0.5, -d * 0.5 + 0.04, w, h, 0.08, col.darkened(0.2)))
			out.append(_p(-w * 0.5 + 0.05, h * 0.5, 0, 0.1, h, d, col))
			out.append(_p(w * 0.5 - 0.05, h * 0.5, 0, 0.1, h, d, col))
			var levels := 4
			for i in levels + 1:
				var y := 0.05 + (h - 0.1) * float(i) / float(levels)
				out.append(_p(0, y, 0, w - 0.1, 0.08, d, col))
				if i < levels:
					_goods(out, w - 0.3, y + 0.04, 0.0, d * 0.6 if shop else d * 0.5, 6 if shop else 8, i * 2 + int(w * 3.0))
		"lamp":
			out.append(_p(0, 0.05, 0, 0.5, 0.1, 0.5, DARK))
			out.append(_p(0, 1.3, 0, 0.08, 2.5, 0.08, DARK))
			out.append(_p(0, 2.6, 0, 0.7, 0.7, 0.7, Color(1.0, 0.9, 0.6)))
		"plant":
			out.append(_p(0, 0.3, 0, 0.55, 0.6, 0.55, Color(0.62, 0.35, 0.25)))
			out.append(_p(0, 0.95, 0, 0.7, 0.7, 0.7, GREEN))
			out.append(_p(0.12, 1.4, -0.05, 0.5, 0.5, 0.5, GREEN.lightened(0.15)))
		"rug", "mat":
			out.append(_p(0, h * 0.5, 0, w, h, d, col))
			if type == "rug":
				out.append(_p(0, h * 0.5 + 0.005, 0, w - 0.5, h, d - 0.5, col.lightened(0.18)))
		"counter":
			out.append(_p(0, (h - 0.12) * 0.5, 0, w, h - 0.12, d, col))
			out.append(_p(0, h - 0.06, 0.02, w + 0.04, 0.12, d + 0.06, WHITE.darkened(0.1)))
			for i in 3:
				out.append(_p(-w * 0.3 + float(i) * w * 0.3, 0.7, d * 0.5 + 0.01, w * 0.26, 0.9, 0.03, col.darkened(0.25)))
		"stove":
			out.append(_p(0, (h - 0.06) * 0.5, 0, w, h - 0.06, d, col))
			out.append(_p(0, h - 0.03, 0, w, 0.06, d, DARK))
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					out.append(_p(sx * 0.35, h + 0.01, sz * 0.25, 0.4, 0.03, 0.4, METAL))
			out.append(_p(0, 0.55, d * 0.5 + 0.01, w * 0.8, 0.6, 0.03, DARK))
		"fridge":
			out.append(_p(0, h * 0.5, 0, w, h, d, col))
			out.append(_p(0, h * 0.62, d * 0.5 + 0.01, w, 0.04, 0.03, DARK))
			out.append(_p(w * 0.35, h * 0.8, d * 0.5 + 0.04, 0.07, 0.6, 0.07, METAL))
			out.append(_p(w * 0.35, h * 0.4, d * 0.5 + 0.04, 0.07, 0.6, 0.07, METAL))
		"sink":
			out.append(_p(0, (h - 0.12) * 0.5, 0, w, h - 0.12, d, col))
			out.append(_p(0, h - 0.06, 0, w + 0.04, 0.12, d + 0.06, WHITE.darkened(0.1)))
			out.append(_p(0, h + 0.005, 0.02, w * 0.5, 0.02, d * 0.6, METAL.darkened(0.3)))
			out.append(_p(0, h + 0.3, -d * 0.35, 0.1, 0.6, 0.1, METAL))
		"tub":
			out.append(_p(0, h * 0.5, 0, w, h, d, col))
			out.append(_p(0, h + 0.005, 0, w - 0.4, 0.02, d - 0.4, Color(0.62, 0.78, 0.86)))
			out.append(_p(-w * 0.5 + 0.3, h + 0.3, 0, 0.1, 0.6, 0.1, METAL))
		"toilet":
			out.append(_p(0, 0.35, 0.15, 0.7, 0.7, 0.9, col))
			out.append(_p(0, 1.0, -d * 0.5 + 0.2, 0.9, 0.8, 0.4, col))
			out.append(_p(0, 0.75, 0.15, 0.78, 0.07, 0.95, col.darkened(0.08)))
		"basin":
			out.append(_p(0, 0.45, 0, 0.4, 0.9, 0.4, col))
			out.append(_p(0, 1.05, 0.05, w, 0.25, d, col))
			out.append(_p(0, 2.1, -d * 0.5 + 0.03, w * 0.85, 1.0, 0.05, GLASS))
		"shop_counter":
			out.append(_p(0, (h - 0.12) * 0.5, 0, w, h - 0.12, d, col))
			out.append(_p(0, h - 0.06, 0, w + 0.06, 0.12, d + 0.08, col.lightened(0.25)))
			out.append(_p(w * 0.3, h + 0.25, -d * 0.1, 0.7, 0.5, 0.6, DARK))
			out.append(_p(w * 0.3, h + 0.6, -d * 0.2, 0.55, 0.35, 0.06, Color(0.4, 0.7, 0.5)))
			_goods(out, w * 0.5, h, d * 0.15, 0.3, 4, 2)
		"crate":
			out.append(_p(0, h * 0.5, 0, w, h, d, col))
			for i in 3:
				out.append(_p(0, 0.2 + float(i) * 0.4, d * 0.5 + 0.01, w * 1.0, 0.07, 0.03, col.darkened(0.3)))
		"rack":
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					out.append(_p(sx * (w * 0.5 - 0.06), h * 0.5, sz * (d * 0.5 - 0.06), 0.12, h, 0.12, METAL))
			for i in 4:
				var y := 0.2 + float(i) * (h - 0.4) / 3.0
				out.append(_p(0, y, 0, w, 0.08, d, METAL.darkened(0.2)))
				if i < 3:
					out.append(_p(-0.7, y + 0.35, 0, 1.0, 0.6, d * 0.8, Color(0.62, 0.48, 0.3)))
					out.append(_p(0.6, y + 0.3, 0, 0.9, 0.5, d * 0.8, Color(0.7, 0.58, 0.38)))
		"desk":
			out.append(_p(0, h - 0.06, 0, w, 0.12, d, col))
			out.append(_p(-w * 0.5 + 0.1, (h - 0.12) * 0.5, 0, 0.2, h - 0.12, d - 0.1, col.darkened(0.2)))
			out.append(_p(w * 0.5 - 0.1, (h - 0.12) * 0.5, 0, 0.2, h - 0.12, d - 0.1, col.darkened(0.2)))
			out.append(_p(0.4, h + 0.3, -0.2, 0.9, 0.55, 0.08, DARK))
			out.append(_p(0.4, h + 0.04, -0.2, 0.3, 0.08, 0.25, DARK))
			out.append(_p(-0.8, h + 0.04, 0.1, 0.5, 0.08, 0.4, WHITE))
		"cabinet":
			out.append(_p(0, h * 0.5, 0, w, h, d, col))
			out.append(_p(0, h * 0.5, d * 0.5 + 0.01, 0.05, h * 0.9, 0.03, col.darkened(0.4)))
			out.append(_p(-0.2, h * 0.5, d * 0.5 + 0.03, 0.07, 0.3, 0.05, METAL))
		"coat_rack":
			out.append(_p(0, h * 0.5, -d * 0.5 + 0.05, w, h, 0.1, col))
			for i in 3:
				var x := -w * 0.3 + float(i) * w * 0.3
				out.append(_p(x, 2.3, 0.0, 0.12, 0.12, 0.5, METAL))
				out.append(_p(x, 1.6, 0.05, 0.4, 1.2, 0.2, _fabric(i)))
		"stairs":
			var n := 8
			for i in n:
				var sh := h * float(i + 1) / float(n)
				out.append(_p(0, sh * 0.5, d * 0.5 - (float(i) + 0.5) * d / float(n), w, sh, d / float(n), col.lerp(Color(0.6, 0.6, 0.58), 0.6)))
			out.append(_p(-w * 0.5 + 0.05, 1.6, 0, 0.1, 0.1, d, DARK))
			out.append(_p(w * 0.5 - 0.05, 1.6, 0, 0.1, 0.1, d, DARK))
		"mailboxes":
			out.append(_p(0, h * 0.5, 0, w, h, d, METAL.darkened(0.2)))
			for i in 6:
				var x := -w * 0.5 + 0.25 + float(i % 3) * (w - 0.5) / 2.0
				var y := 0.5 + float(i / 3) * 0.8
				out.append(_p(x, y, d * 0.5 + 0.01, 0.6, 0.5, 0.03, GOODS[i % GOODS.size()]))
		"bench":
			out.append(_p(0, h * 0.5 - 0.1, 0.05, w, 0.2, d - 0.3, col))
			out.append(_p(0, h * 0.5 + 0.5, -d * 0.5 + 0.08, w, 0.8, 0.12, col))
			out.append(_p(-w * 0.5 + 0.12, 0.35, 0, 0.14, 0.7, d * 0.8, col.darkened(0.25)))
			out.append(_p(w * 0.5 - 0.12, 0.35, 0, 0.14, 0.7, d * 0.8, col.darkened(0.25)))
		"hay":
			out.append(_p(0, h * 0.5, 0, w, h, d, col))
			out.append(_p(0, h * 0.3, 0, w + 0.02, 0.06, d + 0.02, col.darkened(0.35)))
			out.append(_p(0, h * 0.7, 0, w + 0.02, 0.06, d + 0.02, col.darkened(0.35)))
		"gondola":
			out.append(_p(0, 0.15, 0, w, 0.3, d, col))
			out.append(_p(0, h * 0.5, 0, w, h, 0.1, col.darkened(0.15)))
			for i in 3:
				var y := 0.35 + float(i) * 0.7
				out.append(_p(0, y, 0.0, w, 0.06, d, col))
				_goods(out, w - 0.3, y + 0.03, d * 0.25, 0.4, 7, i + 1)
				_goods(out, w - 0.3, y + 0.03, -d * 0.25, 0.4, 7, i + 4)
		"fridge_case":
			out.append(_p(0, h * 0.5, -d * 0.5 + 0.05, w, h, 0.1, col))
			out.append(_p(-w * 0.5 + 0.05, h * 0.5, 0, 0.1, h, d, col))
			out.append(_p(w * 0.5 - 0.05, h * 0.5, 0, 0.1, h, d, col))
			for i in 4:
				var y := 0.3 + float(i) * 0.7
				out.append(_p(0, y, -0.05, w - 0.1, 0.05, d - 0.2, METAL))
				_goods(out, w - 0.4, y + 0.025, -0.05, 0.5, 5, i + 2)
			out.append(_p(0, h - 0.05, d * 0.5 - 0.03, w - 0.1, 0.1, 0.06, GLASS))
		_:
			out.append(_p(0, h * 0.5, 0, w, h, d, col))
	return out


static func _fabric(i: int) -> Color:
	return InteriorLayout.FABRIC[i % InteriorLayout.FABRIC.size()]
