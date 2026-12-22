class_name InteriorFurniture
extends RefCounted

const P := InteriorMesh.Pat
const F := CharLook.VIS
const WHITE := Color(0.88, 0.88, 0.86)
const LINEN := Color(0.92, 0.9, 0.84)
const DARK := Color(0.07, 0.07, 0.09)
const METAL := Color(0.58, 0.6, 0.63)
const BRASS := Color(0.78, 0.62, 0.26)
const HOLLOW := Color(0.09, 0.06, 0.05)
const CONTAINERS: Array[String] = ["wardrobe", "cabinet", "dresser", "nightstand", "fridge", "counter", "wallunit", "desk"]


static func _legs(m: InteriorMesh, w: float, d: float, h: float, t: float, col: Color, inset := 0.12) -> void:
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			m.cyl(Vector3(sx * (w * 0.5 - inset), h * 0.5, sz * (d * 0.5 - inset)), t, t * 0.65, h, col, 6, col, false)


static func _wood(m: InteriorMesh) -> void:
	m.use(P.GRAIN)


static func _drawer(m: InteriorMesh, c: Vector3, w: float, h: float, col: Color) -> void:
	m.use(P.GRAIN)
	m.box(c, Vector3(w, h, 0.05), col)
	m.use(P.METAL)
	m.box(c + Vector3(0, 0, 0.05), Vector3(minf(w * 0.3, 0.34), 0.05, 0.05), BRASS)


static func build(m: InteriorMesh, type: String, s: Vector3, col: Color, col2: Color, st: Dictionary, rng: RandomNumberGenerator) -> void:
	var w := s.x
	var h := s.y
	var d := s.z
	var wood: Color = st["wood"]
	var front: Color = st["front"]
	match type:
		"table":
			_wood(m)
			m.soft(Vector3(0, h - 0.06, 0), Vector3(w, 0.12, d), wood.lightened(0.08), 0.05)
			m.box(Vector3(0, h - 0.18, 0), Vector3(w - 0.2, 0.12, d - 0.2), wood.darkened(0.25))
			_legs(m, w, d, h - 0.12, 0.085, wood.darkened(0.15), 0.14)
			m.use(P.CHECK)
			if st["heat"] == "tiled_stove":
				m.box(Vector3(0, h + 0.008, 0), Vector3(w * 0.72, 0.016, d + 0.06), col2)
		"chair":
			_wood(m)
			m.soft(Vector3(0, 0.45 * F, 0.02), Vector3(w * 0.94, 0.09, d * 0.9), wood, 0.035)
			_legs(m, w * 0.94, d * 0.9, 0.45 * F - 0.04, 0.055, wood.darkened(0.2), 0.07)
			for sx: float in [-1.0, 1.0]:
				m.box(Vector3(sx * w * 0.38, 0.45 * F + 0.3, -d * 0.42), Vector3(0.08, 0.64, 0.08), wood.darkened(0.15))
			m.soft(Vector3(0, 0.45 * F + 0.55, -d * 0.42), Vector3(w * 0.86, 0.22, 0.09), wood, 0.03)
			m.box(Vector3(0, 0.45 * F + 0.28, -d * 0.42), Vector3(w * 0.7, 0.09, 0.05), wood)
		"bed":
			_wood(m)
			m.box(Vector3(0, 0.26, 0), Vector3(w, 0.3, d), wood)
			_legs(m, w, d, 0.14, 0.1, wood.darkened(0.4), 0.14)
			m.soft(Vector3(0, 0.82, -d * 0.5 + 0.09), Vector3(w + 0.1, 1.0, 0.16), wood.darkened(0.1), 0.07)
			m.soft(Vector3(0, 0.55, d * 0.5 - 0.06), Vector3(w + 0.08, 0.5, 0.12), wood.darkened(0.1), 0.05)
			m.use(P.FABRIC)
			m.soft(Vector3(0, 0.55, 0.02), Vector3(w - 0.14, 0.32, d - 0.24), LINEN, 0.1)
			m.use(P.CHECK if st["heat"] == "tiled_stove" else P.FABRIC)
			m.soft(Vector3(0, 0.74, d * 0.16), Vector3(w - 0.04, 0.16, d * 0.62), col2, 0.07)
			m.soft(Vector3(0, 0.77, -d * 0.15), Vector3(w - 0.02, 0.12, 0.3), col2.lightened(0.35), 0.05)
			m.use(P.FABRIC)
			for sx: float in [-1.0, 1.0]:
				m.soft(Vector3(sx * w * 0.23, 0.8 + rng.randf_range(0.0, 0.03), -d * 0.5 + 0.55), Vector3(w * 0.4, 0.24, 0.6), LINEN.darkened(rng.randf_range(0.0, 0.08)), 0.1)
		"sofa", "armchair":
			var folding: bool = st["seat"] == "wersalka" and type == "sofa"
			var arm := 0.3
			m.use(P.GRAIN)
			_legs(m, w, d, 0.16, 0.09, wood.darkened(0.45), 0.16)
			m.use(P.FABRIC)
			m.soft(Vector3(0, 0.34, 0.02), Vector3(w, 0.38, d - 0.06), col.darkened(0.2), 0.08)
			var n := 2 if type == "sofa" else 1
			var seat_w := (w - arm * 2.0) / float(n)
			for i in n:
				var x := -w * 0.5 + arm + seat_w * (float(i) + 0.5)
				m.soft(Vector3(x, 0.62, 0.14), Vector3(seat_w - 0.03, 0.22, d - 0.4), col, 0.09)
				m.soft(Vector3(x, 1.0, -d * 0.5 + 0.34), Vector3(seat_w - 0.04, 0.6, 0.34), col.lightened(0.05), 0.14)
			m.soft(Vector3(0, 0.82, -d * 0.5 + 0.11), Vector3(w, 0.9, 0.2), col.darkened(0.12), 0.08)
			for sx: float in [-1.0, 1.0]:
				if folding:
					m.use(P.GRAIN)
					m.soft(Vector3(sx * (w * 0.5 - 0.1), 0.62, 0.04), Vector3(0.2, 0.7, d - 0.1), wood, 0.07)
					m.use(P.FABRIC)
				else:
					m.soft(Vector3(sx * (w * 0.5 - arm * 0.5), 0.68, 0.04), Vector3(arm, 0.62, d - 0.08), col.darkened(0.06), 0.13)
			m.soft(Vector3(-w * 0.5 + arm + 0.22, 0.94, -d * 0.12), Vector3(0.44, 0.42, 0.16), col2.lightened(0.12), 0.08)
			if type == "sofa":
				m.soft(Vector3(w * 0.5 - arm - 0.26, 0.9, -d * 0.1), Vector3(0.4, 0.36, 0.16), Color(0.86, 0.74, 0.42) if folding else col.lightened(0.4), 0.07)
			if folding:
				m.use(P.CHECK)
				m.box(Vector3(w * 0.12, 0.745, 0.24), Vector3(seat_w * 0.8, 0.012, d * 0.5), col2)
		"coffee":
			_wood(m)
			m.soft(Vector3(0, h - 0.05, 0), Vector3(w, 0.1, d), wood.lightened(0.1), 0.045)
			m.box(Vector3(0, 0.2, 0), Vector3(w - 0.3, 0.05, d - 0.25), wood)
			_legs(m, w, d, h - 0.1, 0.07, wood.darkened(0.3))
			m.use(P.CHECK)
			if st["seat"] == "wersalka":
				m.box(Vector3(0, h + 0.006, 0), Vector3(w * 0.5, 0.012, d * 0.6), LINEN)
		"tv":
			_wood(m)
			m.soft(Vector3(0, 0.42, 0), Vector3(w, 0.5, d), wood, 0.03)
			_legs(m, w, d, 0.18, 0.07, wood.darkened(0.4))
			for sx: float in [-1.0, 1.0]:
				_drawer(m, Vector3(sx * w * 0.24, 0.42, d * 0.5), w * 0.42, 0.34, front)
			if st["tv"] == "crt":
				m.use(P.GLOSS)
				m.soft(Vector3(0, 1.08, 0.02), Vector3(1.3, 0.92, d * 0.82), Color(0.16, 0.14, 0.13), 0.09)
				m.box(Vector3(-0.12, 1.1, d * 0.42 + 0.005), Vector3(0.9, 0.68, 0.015), Color(0.1, 0.13, 0.14))
				m.use(P.METAL)
				for i in 3:
					m.box(Vector3(0.52, 1.34 - float(i) * 0.16, d * 0.42 + 0.01), Vector3(0.08, 0.08, 0.03), METAL)
				m.rod(Vector3(-0.1, 1.54, 0), Vector3(-0.5, 2.0, 0), 0.02, METAL)
				m.rod(Vector3(0.1, 1.54, 0), Vector3(0.42, 2.05, 0), 0.02, METAL)
			else:
				m.use(P.GLOSS)
				m.soft(Vector3(0, 1.34, -0.05), Vector3(w * 0.84, 1.08, 0.09), DARK, 0.02)
				m.box(Vector3(0, 0.75, -0.05), Vector3(0.14, 0.18, 0.1), DARK)
				m.box(Vector3(0, 0.69, 0.02), Vector3(0.6, 0.04, 0.3), DARK)
		"bookshelf", "shelf":
			var shop := type == "shelf"
			_wood(m)
			var body := col if shop else wood
			m.box(Vector3(0, h * 0.5, -d * 0.5 + 0.03), Vector3(w, h, 0.06), body.darkened(0.3))
			for sx: float in [-1.0, 1.0]:
				m.box(Vector3(sx * (w * 0.5 - 0.04), h * 0.5, 0), Vector3(0.08, h, d), body)
			var levels := 4
			for i in levels + 1:
				var y := 0.1 + (h - 0.16) * float(i) / float(levels)
				_wood(m)
				m.box(Vector3(0, y, 0), Vector3(w - 0.14, 0.06, d), body.lightened(0.06))
				if shop:
					m.use(P.GLOSS)
					m.box(Vector3(0, y, d * 0.5 + 0.015), Vector3(w - 0.14, 0.09, 0.03), Color(0.92, 0.9, 0.82))
					for k in 5:
						m.box(Vector3(-w * 0.4 + float(k) * w * 0.2 + rng.randf_range(-0.05, 0.05), y, d * 0.5 + 0.035), Vector3(0.14, 0.07, 0.01), Color(0.95, 0.8, 0.2) if k % 3 else Color(0.85, 0.2, 0.15))
				if i < levels:
					if shop:
						InteriorProps.goods_row(m, rng, -w * 0.5 + 0.14, w * 0.5 - 0.14, y + 0.03, 0.04, d * 0.6, st)
					else:
						InteriorProps.book_row(m, rng, -w * 0.5 + 0.12, w * 0.5 - 0.12, y + 0.03, 0.02, (h - 0.16) / levels - 0.12)
		"wallunit":
			_wood(m)
			m.box(Vector3(0, h * 0.5, -d * 0.5 + 0.03), Vector3(w, h, 0.06), wood.darkened(0.35))
			m.box(Vector3(0, 0.08, -0.02), Vector3(w - 0.08, 0.16, d - 0.08), wood.darkened(0.45))
			var cw := w / 3.0
			for i in 4:
				m.box(Vector3(clampf(-w * 0.5 + cw * float(i), -w * 0.5 + 0.035, w * 0.5 - 0.035), h * 0.5, 0), Vector3(0.07, h, d), wood.darkened(0.12))
			m.soft(Vector3(0, h - 0.03, 0.02), Vector3(w + 0.08, 0.1, d + 0.06), wood.darkened(0.2), 0.03)
			m.box(Vector3(0, 1.02, 0), Vector3(w - 0.08, 0.08, d), wood.lightened(0.05))
			m.box(Vector3(0, h - 0.95, 0), Vector3(w - 0.08, 0.06, d), wood)
			for i in 3:
				var x := -w * 0.5 + cw * (float(i) + 0.5)
				if i != 1:
					_drawer(m, Vector3(x, 0.78, d * 0.5 - 0.01), cw - 0.14, 0.34, wood.lightened(0.04))
					_drawer(m, Vector3(x, 0.38, d * 0.5 - 0.01), cw - 0.14, 0.36, wood.lightened(0.04))
					_wood(m)
					m.box(Vector3(x, h - 0.5, d * 0.5 - 0.03), Vector3(cw - 0.12, 0.8, 0.05), wood.lightened(0.03))
					m.use(P.METAL)
					m.box(Vector3(x + cw * 0.3 * (1.0 if i == 0 else -1.0), h - 0.55, d * 0.5 + 0.02), Vector3(0.05, 0.16, 0.04), BRASS)
			_wood(m)
			m.box(Vector3(0, 1.75, 0), Vector3(w - 0.08, 0.05, d), wood)
			for k in 6:
				InteriorProps.place(m, "crystal_glass" if k % 2 == 0 else "crystal_bowl", Vector3(-cw * 0.35 + float(k % 3) * cw * 0.35, 1.06 if k < 3 else 1.79, 0.08), 0.0, rng)
			InteriorProps.book_row(m, rng, -w * 0.5 + 0.12, -w * 0.5 + cw - 0.1, 1.77, 0.0, 0.46)
			InteriorProps.place(m, "vase", Vector3(cw, 1.78, 0.05), 0.0, rng)
			InteriorProps.place(m, "photo_frames", Vector3(cw, 1.06, 0.1), 0.0, rng)
			InteriorProps.place(m, "radio_set", Vector3(-cw, 1.06, 0.06), 0.0, rng)
		"wardrobe":
			_wood(m)
			m.box(Vector3(0, h * 0.5, -d * 0.5 + 0.04), Vector3(w, h, 0.08), HOLLOW)
			m.box(Vector3(-w * 0.25, h * 0.5, 0), Vector3(w * 0.5, h - 0.04, d - 0.04), wood.darkened(0.08))
			for sx: float in [-1.0, 1.0]:
				m.box(Vector3(sx * (w * 0.5 - 0.03), h * 0.5, 0), Vector3(0.07, h, d), wood.darkened(0.15))
			m.soft(Vector3(0, h - 0.02, 0.02), Vector3(w + 0.08, 0.1, d + 0.06), wood.darkened(0.2), 0.03)
			m.box(Vector3(0, 0.1, 0), Vector3(w, 0.2, d), wood.darkened(0.3))
			m.box(Vector3(-w * 0.25, h * 0.55, d * 0.5 - 0.01), Vector3(w * 0.4, h * 0.72, 0.02), wood.lightened(0.07))
			m.use(P.METAL)
			m.box(Vector3(-0.1, h * 0.5, d * 0.5 + 0.02), Vector3(0.05, 0.3, 0.05), BRASS)
			m.use(P.FABRIC)
			for k in 4:
				m.box(Vector3(w * 0.08 + float(k) * w * 0.11, h * 0.56, 0), Vector3(w * 0.07, h * 0.5 - rng.randf() * 0.4, d * 0.6), InteriorProps.cloth(rng))
			m.use(P.PLAIN)
			InteriorProps.place(m, "cardboard_box", Vector3(-w * 0.22, h + 0.03, 0.0), 0.2, rng)
		"cabinet":
			_wood(m)
			m.box(Vector3(0, h * 0.5 + 0.06, -d * 0.5 + 0.04), Vector3(w, h - 0.12, 0.08), HOLLOW)
			for sx: float in [-1.0, 1.0]:
				m.box(Vector3(sx * (w * 0.5 - 0.03), h * 0.5 + 0.06, 0), Vector3(0.07, h - 0.12, d), wood)
			m.soft(Vector3(0, h + 0.02, 0), Vector3(w + 0.08, 0.1, d + 0.06), wood.lightened(0.08), 0.03)
			m.box(Vector3(0, 0.16, 0), Vector3(w, 0.1, d), wood.darkened(0.2))
			_legs(m, w, d, 0.14, 0.07, wood.darkened(0.45))
			m.box(Vector3(0, h * 0.55, 0), Vector3(w - 0.1, 0.05, d - 0.1), wood.darkened(0.1))
		"dresser", "nightstand":
			_wood(m)
			m.box(Vector3(0, h * 0.5 + 0.06, -0.03), Vector3(w, h - 0.14, d - 0.06), wood)
			m.soft(Vector3(0, h - 0.03, 0), Vector3(w + 0.08, 0.08, d + 0.04), wood.lightened(0.1), 0.03)
			_legs(m, w, d, 0.16, 0.06, wood.darkened(0.45))
			var rows := 3 if type == "dresser" else 2
			var rh := (h - 0.3) / float(rows)
			for i in rows - 1:
				_drawer(m, Vector3(0, 0.18 + rh * (float(i) + 0.5), d * 0.5 - 0.035), w - 0.14, rh - 0.07, wood.lightened(0.05))
		"fridge":
			m.use(P.GLOSS)
			m.box(Vector3(0, h * 0.5, -d * 0.5 + 0.05), Vector3(w, h, 0.1), col)
			for sx: float in [-1.0, 1.0]:
				m.box(Vector3(sx * (w * 0.5 - 0.04), h * 0.5, -0.04), Vector3(0.09, h, d - 0.08), col)
			m.soft(Vector3(0, h - 0.04, -0.03), Vector3(w, 0.1, d - 0.06), col, 0.04)
			m.box(Vector3(0, 0.08, -0.04), Vector3(w, 0.16, d - 0.1), col.darkened(0.3))
			m.soft(Vector3(0, h * 0.815, d * 0.5 - 0.06), Vector3(w, h * 0.34, 0.1), col, 0.04)
			m.use(P.METAL)
			m.box(Vector3(w * 0.36, h * 0.76, d * 0.5 + 0.02), Vector3(0.06, 0.44, 0.06), METAL)
			for k in 4:
				var y := 0.4 + float(k) * h * 0.14
				m.box(Vector3(0, y, -0.05), Vector3(w - 0.18, 0.025, d - 0.3), METAL)
				InteriorProps.goods_row(m, rng, -w * 0.38, w * 0.38, y + 0.015, -0.05, 0.26, st)
			for k in 3:
				m.use(P.GLOSS)
				m.box(Vector3(rng.randf_range(-w * 0.3, w * 0.3), h * 0.8 + rng.randf_range(-0.2, 0.2), d * 0.5 - 0.005), Vector3(0.12, 0.12, 0.02), InteriorProps.cloth(rng))
		"counter":
			_wood(m)
			m.box(Vector3(0, 0.07, -0.05), Vector3(w, 0.14, d - 0.12), front.darkened(0.55))
			m.box(Vector3(0, h * 0.5, -d * 0.5 + 0.04), Vector3(w, h - 0.14, 0.08), HOLLOW)
			m.box(Vector3(-w * 0.26, h * 0.5 + 0.02, -0.02), Vector3(w * 0.48, h - 0.2, d - 0.06), front.darkened(0.18))
			m.box(Vector3(w * 0.485, h * 0.5 + 0.02, 0), Vector3(w * 0.03, h - 0.2, d), front)
			_drawer(m, Vector3(-w * 0.26, h - 0.3, d * 0.5 - 0.02), w * 0.46, 0.26, front)
			_wood(m)
			m.box(Vector3(-w * 0.26, h * 0.4, d * 0.5 - 0.02), Vector3(w * 0.46, h - 0.62, 0.04), front)
			m.use(P.GLOSS)
			m.soft(Vector3(0, h - 0.04, 0.02), Vector3(w, 0.1, d + 0.06), col2.lerp(Color(0.4, 0.36, 0.32), 0.82), 0.025)
		"stove":
			if st["heat"] == "tiled_stove":
				m.use(P.BATHTILE, 9.0)
				m.box(Vector3(0, (h - 0.1) * 0.5, 0), Vector3(w, h - 0.1, d), Color(0.36, 0.55, 0.46))
				m.use(P.METAL)
				m.box(Vector3(0, h - 0.05, 0), Vector3(w + 0.06, 0.1, d + 0.06), Color(0.14, 0.13, 0.13))
				for k in 2:
					m.cyl(Vector3(-0.28 + float(k) * 0.56, h + 0.02, 0.02), 0.22, 0.22, 0.03, Color(0.24, 0.22, 0.2), 10)
				m.box(Vector3(-0.3, 0.5, d * 0.5 + 0.02), Vector3(0.42, 0.34, 0.04), DARK)
				m.box(Vector3(0.3, 0.66, d * 0.5 + 0.02), Vector3(0.44, 0.44, 0.04), DARK)
				m.rod(Vector3(-w * 0.45, h - 0.2, d * 0.5 + 0.08), Vector3(w * 0.45, h - 0.2, d * 0.5 + 0.08), 0.045, BRASS)
				InteriorProps.place(m, "kettle", Vector3(0.3, h + 0.03, 0.0), 0.6, rng)
				return
			m.use(P.GLOSS)
			m.soft(Vector3(0, (h - 0.06) * 0.5, 0), Vector3(w, h - 0.06, d), WHITE, 0.03)
			m.box(Vector3(0, h - 0.04, 0), Vector3(w - 0.04, 0.06, d - 0.04), Color(0.11, 0.11, 0.13))
			m.use(P.METAL)
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					m.cyl(Vector3(sx * w * 0.24, h, sz * d * 0.22), 0.16, 0.16, 0.025, METAL.darkened(0.45), 10)
					m.cyl(Vector3(sx * w * 0.24, h + 0.015, sz * d * 0.22), 0.07, 0.07, 0.02, DARK, 8)
				m.box(Vector3(sx * w * 0.25, h - 0.16, d * 0.5 + 0.02), Vector3(0.08, 0.08, 0.05), DARK)
			m.use(P.GLOSS)
			m.box(Vector3(0, 0.52, d * 0.5 + 0.008), Vector3(w * 0.74, 0.46, 0.02), DARK)
			m.rod(Vector3(-w * 0.34, 0.84, d * 0.5 + 0.07), Vector3(w * 0.34, 0.84, d * 0.5 + 0.07), 0.04, METAL)
			InteriorProps.place(m, "pot", Vector3(-w * 0.24, h + 0.02, -d * 0.22), 0.0, rng)
		"sink":
			_wood(m)
			m.box(Vector3(0, 0.07, -0.05), Vector3(w, 0.14, d - 0.12), front.darkened(0.55))
			m.box(Vector3(0, h * 0.5, -0.02), Vector3(w, h - 0.2, d - 0.06), front.darkened(0.1))
			for sx: float in [-1.0, 1.0]:
				m.box(Vector3(sx * w * 0.245, h * 0.5 - 0.02, d * 0.5 - 0.03), Vector3(w * 0.46, h - 0.28, 0.04), front)
				m.use(P.METAL)
				m.box(Vector3(sx * 0.1, h * 0.62, d * 0.5 + 0.015), Vector3(0.05, 0.22, 0.04), BRASS)
				_wood(m)
			m.use(P.METAL)
			m.soft(Vector3(0, h - 0.04, 0.02), Vector3(w, 0.1, d + 0.06), METAL.lightened(0.12), 0.025)
			m.box(Vector3(-w * 0.14, h + 0.014, 0.04), Vector3(w * 0.4, 0.006, d * 0.58), METAL.darkened(0.55))
			m.cyl(Vector3(-w * 0.14, h + 0.02, 0.04), 0.05, 0.05, 0.01, DARK, 8)
			m.rod(Vector3(-w * 0.14, h, -d * 0.36), Vector3(-w * 0.14, h + 0.34, -d * 0.36), 0.06, METAL.lightened(0.2))
			m.rod(Vector3(-w * 0.14, h + 0.34, -d * 0.36), Vector3(-w * 0.14, h + 0.3, -d * 0.04), 0.05, METAL.lightened(0.2))
			for k in 4:
				m.use(P.GLOSS)
				m.cyl(Vector3(w * 0.18 + float(k) * 0.09, h + 0.2, 0.0), 0.17, 0.17, 0.025, LINEN, 10)
		"tub":
			m.use(P.BATHTILE, 9.0)
			m.box(Vector3(0, h * 0.42, 0), Vector3(w, h * 0.84, d), Color(0.7, 0.76, 0.78))
			m.use(P.GLOSS)
			for sx: float in [-1.0, 1.0]:
				m.soft(Vector3(sx * (w * 0.5 - 0.11), h - 0.1, 0), Vector3(0.22, 0.2, d), col, 0.08)
				m.soft(Vector3(0, h - 0.1, sx * (d * 0.5 - 0.11)), Vector3(w - 0.3, 0.2, 0.22), col, 0.08)
			m.box(Vector3(0, h - 0.13, 0), Vector3(w - 0.4, 0.04, d - 0.4), Color(0.48, 0.7, 0.76))
			for k in 6:
				m.ball(Vector3(rng.randf_range(-w * 0.3, w * 0.1), h - 0.1, rng.randf_range(-d * 0.2, d * 0.2)), rng.randf_range(0.07, 0.15), LINEN, 6, 0.5)
			m.use(P.METAL)
			m.rod(Vector3(w * 0.5 - 0.1, h, 0), Vector3(w * 0.5 - 0.1, h + 0.3, 0), 0.06, METAL)
			m.rod(Vector3(w * 0.5 - 0.1, h + 0.3, 0), Vector3(w * 0.5 - 0.35, h + 0.28, 0), 0.05, METAL)
			InteriorProps.place(m, "shampoo", Vector3(-w * 0.5 + 0.14, h, d * 0.2), 0.0, rng)
			InteriorProps.place(m, "soap", Vector3(-w * 0.5 + 0.14, h, -d * 0.2), 0.0, rng)
		"washer":
			m.use(P.GLOSS)
			m.soft(Vector3(0, h * 0.5, 0), Vector3(w, h, d), WHITE, 0.05)
			m.box(Vector3(0, h - 0.14, d * 0.5 + 0.005), Vector3(w * 0.9, 0.18, 0.015), WHITE.darkened(0.18))
			m.box(Vector3(-w * 0.2, h - 0.14, d * 0.5 + 0.02), Vector3(0.24, 0.07, 0.02), DARK)
			m.use(P.METAL)
			for k in 10:
				var a := TAU * float(k) / 10.0
				var b := TAU * float(k + 1) / 10.0
				m.rod(Vector3(cos(a) * 0.3, h * 0.44 + sin(a) * 0.3, d * 0.5 + 0.02), Vector3(cos(b) * 0.3, h * 0.44 + sin(b) * 0.3, d * 0.5 + 0.02), 0.07, METAL)
			m.use(P.GLOSS)
			m.box(Vector3(0, h * 0.44, d * 0.5 + 0.008), Vector3(0.42, 0.42, 0.012), Color(0.16, 0.24, 0.3))
			InteriorProps.place(m, "laundry_pile", Vector3(0, h, 0), 0.4, rng)
		"toilet":
			m.use(P.GLOSS)
			m.cyl(Vector3(0, 0.18, 0.12), 0.2, 0.26, 0.36, col, 10)
			m.cyl(Vector3(0, 0.48, 0.16), 0.38, 0.24, 0.26, col, 10)
			m.cyl(Vector3(0, 0.63, 0.16), 0.4, 0.4, 0.06, col.lightened(0.05), 10, col.darkened(0.08))
			m.soft(Vector3(0, 0.98, -d * 0.5 + 0.22), Vector3(w * 0.8, 0.62, 0.34), col, 0.07)
			m.rod(Vector3(0, 0.4, -0.3), Vector3(0, 0.75, -d * 0.5 + 0.22), 0.12, col)
			m.use(P.METAL)
			m.box(Vector3(0, 1.31, -d * 0.5 + 0.22), Vector3(0.14, 0.04, 0.1), METAL)
			InteriorProps.place(m, "toilet_paper", Vector3(w * 0.3, 1.3, -d * 0.5 + 0.22), 0.0, rng)
		"basin":
			m.use(P.GLOSS)
			m.cyl(Vector3(0, 0.55, -0.08), 0.15, 0.11, 1.1, col, 10)
			m.soft(Vector3(0, 1.14, 0), Vector3(w, 0.22, d), col, 0.1)
			m.box(Vector3(0, 1.252, 0.07), Vector3(w * 0.64, 0.008, d * 0.58), Color(0.58, 0.7, 0.74))
			m.use(P.METAL)
			m.rod(Vector3(0, 1.25, -d * 0.34), Vector3(0, 1.5, -d * 0.34), 0.05, METAL)
			m.rod(Vector3(0, 1.5, -d * 0.34), Vector3(0, 1.46, -d * 0.1), 0.04, METAL)
			InteriorProps.place(m, "toothbrush_cup", Vector3(w * 0.34, 1.25, -d * 0.2), 0.0, rng)
			InteriorProps.place(m, "soap", Vector3(-w * 0.34, 1.25, -d * 0.2), 0.0, rng)
		"lamp":
			m.use(P.METAL)
			m.cyl(Vector3(0, 0.04, 0), 0.26, 0.3, 0.08, DARK, 10)
			m.rod(Vector3(0, 0.05, 0), Vector3(0, h - 0.4, 0), 0.05, BRASS.darkened(0.3))
		"plant":
			var kinds := ["ficus", "fern", "cactus"]
			InteriorProps.place(m, "ficus" if h > 1.9 else kinds[rng.randi() % kinds.size()], Vector3.ZERO, rng.randf() * TAU, rng, 1.5)
		"rug":
			var base: Color = st["rug"]
			m.use(P.RUG, 1.0 if rng.randf() < 0.5 else 0.0)
			m.flat(Vector3(0, 0.03, 0), w, d, base, true)
			m.use(P.FABRIC)
			for sx: float in [-1.0, 1.0]:
				for k in 14:
					m.box(Vector3(sx * (w * 0.5 + 0.06), 0.015, -d * 0.5 + (float(k) + 0.5) * d / 14.0), Vector3(0.12, 0.012, d / 28.0), LINEN.darkened(0.15))
		"mat":
			m.use(P.FABRIC)
			m.box(Vector3(0, 0.02, 0), Vector3(w, 0.035, d), col2.darkened(0.3))
			m.box(Vector3(0, 0.042, 0), Vector3(w - 0.24, 0.01, d - 0.24), col2.darkened(0.05))
		"shop_counter":
			_wood(m)
			m.box(Vector3(0, (h - 0.12) * 0.5, 0), Vector3(w, h - 0.12, d), col)
			for k in 5:
				m.box(Vector3(-w * 0.4 + float(k) * w * 0.2, (h - 0.1) * 0.5, d * 0.5 + 0.015), Vector3(w * 0.14, h - 0.45, 0.03), col.lightened(0.14))
			m.use(P.GRAIN)
			m.soft(Vector3(0, h - 0.06, 0.02), Vector3(w + 0.1, 0.12, d + 0.14), col.lightened(0.22), 0.03)
			InteriorProps.place(m, "cash_register", Vector3(w * 0.28, h, -d * 0.1), PI, rng)
			InteriorProps.place(m, "scale", Vector3(-w * 0.3, h, -d * 0.08), 0.0, rng)
			for k in 3:
				InteriorProps.place(m, "jar", Vector3(-w * 0.06 + float(k) * 0.3, h, d * 0.22), 0.0, rng)
		"crate":
			_wood(m)
			var wc := Color(0.58, 0.42, 0.22).darkened(rng.randf_range(0.0, 0.2))
			m.box(Vector3(0, h * 0.5, 0), Vector3(w - 0.1, h - 0.1, d - 0.1), wc.darkened(0.3))
			for k in 4:
				var y := 0.16 + float(k) * (h - 0.3) / 3.0
				for sz: float in [-1.0, 1.0]:
					m.box(Vector3(0, y, sz * (d * 0.5 - 0.03)), Vector3(w, 0.17, 0.06), wc)
					m.box(Vector3(sz * (w * 0.5 - 0.03), y, 0), Vector3(0.06, 0.17, d - 0.12), wc)
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					m.box(Vector3(sx * (w * 0.5 - 0.06), h * 0.5, sz * (d * 0.5 - 0.02)), Vector3(0.14, h, 0.07), wc.lightened(0.08))
			m.box(Vector3(0, h - 0.04, 0), Vector3(w - 0.06, 0.06, d - 0.06), wc)
		"rack":
			m.use(P.METAL)
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					m.box(Vector3(sx * (w * 0.5 - 0.05), h * 0.5, sz * (d * 0.5 - 0.05)), Vector3(0.09, h, 0.09), Color(0.25, 0.36, 0.55))
			for k in 4:
				var y := 0.2 + float(k) * (h - 0.35) / 3.0
				m.use(P.METAL)
				m.box(Vector3(0, y, 0), Vector3(w, 0.07, d), Color(0.75, 0.42, 0.12))
				if k < 3:
					var x := -w * 0.5 + 0.55
					while x < w * 0.5 - 0.3:
						var items := ["cardboard_box", "cardboard_box", "sack", "toolbox", "barrel", "bucket"]
						InteriorProps.place(m, items[rng.randi() % items.size()], Vector3(x, y + 0.04, 0), rng.randf_range(-0.2, 0.2), rng)
						x += 0.9
		"desk":
			_wood(m)
			m.soft(Vector3(0, h - 0.05, 0), Vector3(w, 0.1, d), wood.lightened(0.08), 0.03)
			m.box(Vector3(-w * 0.5 + 0.08, (h - 0.1) * 0.5, 0), Vector3(0.1, h - 0.1, d - 0.08), wood.darkened(0.2))
			m.box(Vector3(w * 0.3, (h - 0.1) * 0.5, -0.04), Vector3(w * 0.38, h - 0.1, d - 0.14), wood.darkened(0.12))
			for k in 2:
				_drawer(m, Vector3(w * 0.3, 0.2 + float(k) * 0.3, d * 0.5 - 0.09), w * 0.34, 0.26, wood)
			InteriorProps.place(m, "laptop", Vector3(-0.1, h, -0.05), PI * 0.05, rng)
			InteriorProps.place(m, "desk_lamp", Vector3(-w * 0.36, h, -d * 0.24), 0.6, rng)
			InteriorProps.place(m, "paper_stack", Vector3(w * 0.3, h, 0.05), 0.3, rng)
			InteriorProps.place(m, "mug", Vector3(w * 0.14, h, d * 0.22), 1.2, rng)
		"coat_rack":
			_wood(m)
			m.box(Vector3(0, 2.25, -d * 0.5 + 0.05), Vector3(w, 0.24, 0.08), wood)
			m.box(Vector3(0, 2.62, -d * 0.5 + 0.2), Vector3(w, 0.06, 0.42), wood.lightened(0.05))
			InteriorProps.place(m, "cardboard_box", Vector3(-w * 0.24, 2.65, -d * 0.5 + 0.2), 0.0, rng, 0.7)
			InteriorProps.place(m, "cap", Vector3(w * 0.22, 2.65, -d * 0.5 + 0.22), 0.3, rng)
			for k in 3:
				var x := -w * 0.32 + float(k) * w * 0.32
				m.use(P.METAL)
				m.rod(Vector3(x, 2.25, -d * 0.5 + 0.08), Vector3(x, 2.28, -d * 0.1), 0.04, BRASS)
				if k < 2 or rng.randf() < 0.5:
					InteriorProps.place(m, "coat_hanging", Vector3(x, 2.22, -d * 0.12), 0.0, rng)
			InteriorProps.place(m, "umbrella", Vector3(w * 0.42, 0.0, -d * 0.2), 0.0, rng)
			InteriorProps.place(m, "boots", Vector3(-w * 0.3, 0.0, 0.0), 0.2, rng)
			InteriorProps.place(m, "shoes", Vector3(w * 0.1, 0.0, 0.05), -0.3, rng)
		"stairs":
			var n := 10
			var stone := Color(0.62, 0.6, 0.56)
			for i in n:
				var sh := h * float(i + 1) / float(n)
				var z := d * 0.5 - (float(i) + 0.5) * d / float(n)
				m.use(P.TERRAZZO)
				m.box(Vector3(0, sh * 0.5, z), Vector3(w - 0.16, sh, d / float(n)), stone.darkened(0.22), stone)
				m.use(P.METAL)
				m.box(Vector3(0, sh + 0.012, z + d / float(n) * 0.5 - 0.04), Vector3(w - 0.16, 0.025, 0.09), Color(0.24, 0.2, 0.18))
				for sx: float in [-1.0, 1.0]:
					m.box(Vector3(sx * (w * 0.5 - 0.1), sh + 0.55, z), Vector3(0.045, 1.1, 0.045), Color(0.16, 0.16, 0.18))
			_wood(m)
			for sx: float in [-1.0, 1.0]:
				m.rod(Vector3(sx * (w * 0.5 - 0.1), h / n + 1.14, d * 0.5 - d / n * 0.5), Vector3(sx * (w * 0.5 - 0.1), h + 1.14, -d * 0.5 + d / n * 0.5), 0.13, Color(0.36, 0.18, 0.08))
				m.box(Vector3(sx * (w * 0.5 - 0.1), (h / n + 1.14) * 0.5, d * 0.5 - d / n * 0.5), Vector3(0.14, h / n + 1.14, 0.14), Color(0.3, 0.15, 0.07))
		"mailboxes":
			m.use(P.METAL)
			m.box(Vector3(0, 1.55, -d * 0.2), Vector3(w, 1.15, d * 0.6), METAL.darkened(0.35))
			for i in 8:
				var x := -w * 0.5 + w / 8.0 + float(i % 4) * w / 4.0
				var y := 1.25 + float(i / 4) * 0.56
				m.use(P.METAL)
				m.box(Vector3(x, y, d * 0.12), Vector3(w / 4.0 - 0.07, 0.48, 0.05), Color(0.36, 0.45, 0.4))
				m.box(Vector3(x, y + 0.12, d * 0.18), Vector3(w / 6.0, 0.035, 0.02), DARK)
				m.box(Vector3(x, y - 0.1, d * 0.18), Vector3(0.05, 0.05, 0.03), BRASS)
				if rng.randf() < 0.4:
					m.use(P.PLAIN)
					m.box(Vector3(x + 0.05, y + 0.18, d * 0.2), Vector3(0.22, 0.12, 0.015), LINEN)
		"bench":
			_wood(m)
			for k in 3:
				m.soft(Vector3(0, 0.45 * F, -d * 0.22 + float(k) * d * 0.25), Vector3(w, 0.09, d * 0.22), col, 0.03)
			m.soft(Vector3(0, 1.05, -d * 0.5 + 0.09), Vector3(w, 0.24, 0.08), col, 0.03)
			m.soft(Vector3(0, 1.38, -d * 0.5 + 0.07), Vector3(w, 0.24, 0.08), col, 0.03)
			for sx: float in [-1.0, 1.0]:
				m.soft(Vector3(sx * (w * 0.5 - 0.07), 0.74, -0.02), Vector3(0.12, 1.48, d * 0.9), col.darkened(0.25), 0.04)
		"hay":
			m.use(P.FABRIC)
			m.soft(Vector3(0, h * 0.5, 0), Vector3(w, h, d), col, 0.16)
			for k in 2:
				m.box(Vector3(-w * 0.25 + float(k) * w * 0.5, h * 0.5 + 0.005, 0), Vector3(0.05, h + 0.02, d + 0.02), Color(0.38, 0.26, 0.1))
			for k in 14:
				var p := Vector3(rng.randf_range(-w * 0.5, w * 0.5), 0.02, rng.randf_range(-d * 0.55, d * 0.55))
				m.box(p, Vector3(0.22, 0.012, 0.025), col.lightened(rng.randf_range(0.0, 0.25)))
		"gondola":
			m.use(P.METAL)
			m.box(Vector3(0, 0.12, 0), Vector3(w, 0.24, d), col.darkened(0.3))
			m.box(Vector3(0, h * 0.5, 0), Vector3(w, h, 0.08), col.darkened(0.15))
			for k in 3:
				var y := 0.3 + float(k) * (h - 0.4) / 3.0
				m.use(P.METAL)
				m.box(Vector3(0, y, 0.0), Vector3(w, 0.05, d), col)
				for sz: float in [-1.0, 1.0]:
					m.use(P.GLOSS)
					m.box(Vector3(0, y, sz * (d * 0.5 + 0.012)), Vector3(w, 0.08, 0.025), Color(0.9, 0.88, 0.8))
					for n in 6:
						m.box(Vector3(-w * 0.42 + float(n) * w * 0.168, y, sz * (d * 0.5 + 0.03)), Vector3(0.14, 0.065, 0.01), Color(0.96, 0.8, 0.18) if n % 4 else Color(0.82, 0.18, 0.14))
					InteriorProps.goods_row(m, rng, -w * 0.5 + 0.08, w * 0.5 - 0.08, y + 0.025, sz * d * 0.28, d * 0.34, st)
			for sx: float in [-1.0, 1.0]:
				m.use(P.METAL)
				m.box(Vector3(sx * w * 0.5, h * 0.5, 0), Vector3(0.06, h, d * 0.5), col.darkened(0.25))
		"fridge_case":
			m.use(P.GLOSS)
			m.box(Vector3(0, h * 0.5, -d * 0.5 + 0.06), Vector3(w, h, 0.1), Color(0.9, 0.95, 0.97))
			for sx: float in [-1.0, 1.0]:
				m.box(Vector3(sx * (w * 0.5 - 0.06), h * 0.5, 0), Vector3(0.12, h, d), col)
			m.soft(Vector3(0, 0.18, 0), Vector3(w, 0.36, d), col.darkened(0.2), 0.04)
			m.soft(Vector3(0, h - 0.14, 0), Vector3(w, 0.28, d), Color(0.14, 0.34, 0.54), 0.05)
			for k in 4:
				var y := 0.42 + float(k) * (h - 0.75) / 4.0
				m.use(P.METAL)
				m.box(Vector3(0, y, -0.05), Vector3(w - 0.2, 0.035, d - 0.25), METAL)
				InteriorProps.goods_row(m, rng, -w * 0.5 + 0.16, w * 0.5 - 0.16, y + 0.02, -0.04, d * 0.5, st)
			m.use(P.METAL)
			for k in 3:
				m.box(Vector3(-w * 0.5 + 0.12 + float(k) * (w - 0.24) / 2.0, h * 0.5, d * 0.5 - 0.02), Vector3(0.05, h - 0.62, 0.05), METAL.lightened(0.2))
		_:
			m.box(Vector3(0, h * 0.5, 0), s, col)


static func glow(m: InteriorMesh, type: String, s: Vector3, st: Dictionary) -> void:
	var w := s.x
	var h := s.y
	var d := s.z
	match type:
		"lamp":
			var shade: Color = st["curtain"]
			m.cyl(Vector3(0, h - 0.24, 0), 0.24, 0.44, 0.48, shade.lerp(Color(0.94, 0.76, 0.46), 0.68), 12, Color(0.94, 0.84, 0.6))
		"fridge_case":
			m.box(Vector3(0, h - 0.32, -d * 0.2), Vector3(w - 0.28, 0.05, 0.12), Color(0.86, 0.96, 1.0))
			m.box(Vector3(0, h - 0.14, d * 0.5 + 0.005), Vector3(w * 0.66, 0.14, 0.01), Color(0.92, 0.96, 1.0))
		"stove":
			if st["heat"] == "tiled_stove":
				m.box(Vector3(-0.3, 0.45, d * 0.5 + 0.045), Vector3(0.28, 0.12, 0.01), Color(1.0, 0.45, 0.08))
		"desk":
			m.cyl(Vector3(-w * 0.36 + 0.16, h + 0.42, -d * 0.24 + 0.1), 0.08, 0.14, 0.1, Color(1.0, 0.86, 0.55), 8)


static func lid(m: InteriorMesh, type: String, s: Vector3, col: Color, st: Dictionary) -> Dictionary:
	var w := s.x
	var h := s.y
	var d := s.z
	var wood: Color = st["wood"]
	var front: Color = st["front"]
	match type:
		"wardrobe":
			_wood(m)
			m.box(Vector3(-w * 0.245, h * 0.5 + 0.03, 0), Vector3(w * 0.49, h - 0.3, 0.06), wood)
			m.box(Vector3(-w * 0.245, h * 0.55, 0.035), Vector3(w * 0.4, h * 0.72, 0.015), wood.lightened(0.07))
			m.use(P.METAL)
			m.box(Vector3(-w * 0.43, h * 0.5, 0.06), Vector3(0.05, 0.3, 0.05), BRASS)
			return {"pos": Vector3(w * 0.49, 0, d * 0.5 - 0.02), "kind": "swing", "amount": 1.8}
		"cabinet":
			_wood(m)
			m.box(Vector3(-w * 0.45, h * 0.5 + 0.1, 0), Vector3(w * 0.9, h - 0.32, 0.05), wood.lightened(0.04))
			m.box(Vector3(-w * 0.45, h * 0.5 + 0.1, 0.03), Vector3(w * 0.64, h - 0.62, 0.012), wood.lightened(0.1))
			m.use(P.METAL)
			m.box(Vector3(-w * 0.8, h * 0.55, 0.05), Vector3(0.05, 0.2, 0.05), BRASS)
			return {"pos": Vector3(w * 0.45, 0, d * 0.5 - 0.02), "kind": "swing", "amount": 1.8}
		"dresser", "nightstand":
			var rows := 3 if type == "dresser" else 2
			var rh := (h - 0.3) / float(rows)
			_drawer(m, Vector3(0, 0, 0), w - 0.14, rh - 0.07, wood.lightened(0.05))
			_wood(m)
			m.box(Vector3(0, -rh * 0.25, -d * 0.3), Vector3(w - 0.22, 0.04, d * 0.6), wood.darkened(0.3))
			for sx: float in [-1.0, 1.0]:
				m.box(Vector3(sx * (w * 0.5 - 0.11), -rh * 0.08, -d * 0.3), Vector3(0.04, rh * 0.4, d * 0.6), wood.darkened(0.2))
			return {"pos": Vector3(0, 0.18 + rh * (float(rows) - 0.5), d * 0.5 - 0.035), "kind": "slide", "amount": d * 0.5}
		"fridge":
			m.use(P.GLOSS)
			m.soft(Vector3(-w * 0.5, h * 0.4, 0), Vector3(w, h * 0.48, 0.1), col, 0.04)
			m.use(P.METAL)
			m.box(Vector3(-w * 0.86, h * 0.45, 0.07), Vector3(0.06, 0.5, 0.06), METAL)
			return {"pos": Vector3(w * 0.5, 0, d * 0.5 - 0.06), "kind": "swing", "amount": 1.8}
		"counter":
			_wood(m)
			m.box(Vector3(-w * 0.23, h * 0.5 + 0.02, 0), Vector3(w * 0.46, h - 0.22, 0.04), front)
			m.use(P.METAL)
			m.box(Vector3(-w * 0.4, h * 0.6, 0.04), Vector3(0.05, 0.22, 0.04), BRASS)
			return {"pos": Vector3(w * 0.47, 0, d * 0.5 - 0.02), "kind": "swing", "amount": 1.7}
		"wallunit":
			_wood(m)
			m.box(Vector3(-w / 6.0 + 0.06, 0.58, 0), Vector3(w / 3.0 - 0.12, 0.78, 0.05), wood.lightened(0.04))
			m.use(P.METAL)
			m.box(Vector3(-w / 3.0 + 0.2, 0.62, 0.05), Vector3(0.05, 0.18, 0.04), BRASS)
			return {"pos": Vector3(w / 6.0 - 0.06, 0, d * 0.5 - 0.02), "kind": "swing", "amount": 1.6}
		"desk":
			_drawer(m, Vector3.ZERO, w * 0.34, 0.2, wood)
			_wood(m)
			m.box(Vector3(0, -0.07, -d * 0.3), Vector3(w * 0.32, 0.03, d * 0.56), wood.darkened(0.3))
			return {"pos": Vector3(w * 0.3, h - 0.24, d * 0.5 - 0.09), "kind": "slide", "amount": d * 0.45}
	return {}
