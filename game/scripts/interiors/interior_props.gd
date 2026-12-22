class_name InteriorProps
extends RefCounted

const P := InteriorMesh.Pat
const ITEMS: Array[String] = [
	"mug", "glass", "crystal_glass", "crystal_bowl", "vase", "bottle", "beer_bottle", "jar", "can", "plate",
	"plate_stack", "pot", "pan", "kettle", "toaster", "microwave", "cutting_board", "bread", "fruit_bowl", "paper_stack",
	"newspaper", "magazine", "book_single", "book_stack", "remote", "phone", "laptop", "game_pad", "pizza_box", "backpack",
	"shoes", "slippers", "boots", "coat_hanging", "cap", "umbrella", "laundry_pile", "basket", "bucket", "mop",
	"toothbrush_cup", "soap", "towel", "toilet_paper", "shampoo", "candle", "ashtray", "knitting", "doily", "table_lamp",
	"desk_lamp", "globe", "flower_pot", "cactus", "fern", "ficus", "radio_set", "photo_frames", "crate_small", "sack",
	"barrel", "toolbox", "ladder", "tyre", "hay_fork", "cash_register", "scale", "cardboard_box", "drying_rack", "broom",
]
const WALL_ITEMS: Array[String] = ["clock", "picture", "holy_frame", "mirror", "calendar", "poster", "plates_wall", "tapestry", "kitchen_towel", "shelf_small"]
const CLOTH: Array[Color] = [
	Color(0.62, 0.16, 0.14), Color(0.16, 0.3, 0.5), Color(0.24, 0.42, 0.22), Color(0.78, 0.6, 0.16),
	Color(0.86, 0.84, 0.78), Color(0.32, 0.18, 0.4), Color(0.14, 0.15, 0.18), Color(0.8, 0.42, 0.18),
]
const BOOKS: Array[Color] = [
	Color(0.5, 0.1, 0.1), Color(0.12, 0.22, 0.4), Color(0.16, 0.34, 0.2), Color(0.66, 0.5, 0.2),
	Color(0.78, 0.74, 0.62), Color(0.3, 0.16, 0.1), Color(0.1, 0.1, 0.14), Color(0.62, 0.3, 0.14),
]
const GOODS: Array[Color] = [
	Color(0.82, 0.16, 0.12), Color(0.94, 0.74, 0.1), Color(0.12, 0.44, 0.76), Color(0.22, 0.6, 0.24),
	Color(0.92, 0.9, 0.82), Color(0.56, 0.22, 0.6), Color(0.94, 0.46, 0.08), Color(0.08, 0.62, 0.62),
]


static func cloth(rng: RandomNumberGenerator) -> Color:
	return CLOTH[rng.randi() % CLOTH.size()]


static func book_row(m: InteriorMesh, rng: RandomNumberGenerator, x0: float, x1: float, y: float, z: float, max_h: float) -> void:
	m.use(P.PLAIN)
	var x := x0
	while x < x1 - 0.07:
		if rng.randf() < 0.07:
			x += rng.randf_range(0.14, 0.3)
			continue
		var w := rng.randf_range(0.06, 0.12)
		var hh := max_h * rng.randf_range(0.66, 0.98)
		var c := BOOKS[rng.randi() % BOOKS.size()]
		m.box(Vector3(x + w * 0.5, y + hh * 0.5, z), Vector3(w - 0.008, hh, 0.34), c, c.lightened(0.35))
		m.box(Vector3(x + w * 0.5, y + hh * 0.72, z + 0.172), Vector3(w - 0.008, 0.035, 0.005), Color(0.86, 0.72, 0.36))
		x += w


static func goods_row(m: InteriorMesh, rng: RandomNumberGenerator, x0: float, x1: float, y: float, z: float, d: float, _st: Dictionary) -> void:
	var x := x0
	while x < x1 - 0.12:
		var kind := rng.randi() % 3
		var c := GOODS[rng.randi() % GOODS.size()]
		var n := 1 + rng.randi() % 3
		var w := rng.randf_range(0.16, 0.26)
		var hh := rng.randf_range(0.24, 0.46)
		for i in n:
			if x >= x1 - w:
				break
			match kind:
				0:
					m.use(P.GLOSS)
					m.box(Vector3(x + w * 0.5, y + hh * 0.5, z), Vector3(w * 0.9, hh, d), c)
					m.box(Vector3(x + w * 0.5, y + hh * 0.55, z + d * 0.5 + 0.004), Vector3(w * 0.66, hh * 0.3, 0.005), Color(0.94, 0.93, 0.86))
				1:
					m.use(P.GLOSS)
					m.cyl(Vector3(x + w * 0.5, y + hh * 0.35, z), w * 0.42, w * 0.42, hh * 0.7, c, 7)
					m.cyl(Vector3(x + w * 0.5, y + hh * 0.84, z), w * 0.14, w * 0.2, hh * 0.3, Color(0.86, 0.84, 0.78), 6)
				_:
					m.use(P.METAL)
					m.cyl(Vector3(x + w * 0.5, y + 0.09, z), w * 0.42, w * 0.42, 0.18, c, 7, Color(0.7, 0.72, 0.74))
					m.cyl(Vector3(x + w * 0.5, y + 0.28, z), w * 0.42, w * 0.42, 0.18, c.darkened(0.15), 7, Color(0.7, 0.72, 0.74))
			x += w
		x += 0.025


static func place(m: InteriorMesh, id: String, pos: Vector3, yaw: float, rng: RandomNumberGenerator, scale := 1.0) -> void:
	var old := m.xf
	var pat := m.pat
	var par := m.param
	m.xf = old * Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(scale, scale, scale)), pos)
	_item(m, id, rng)
	m.xf = old
	m.pat = pat
	m.param = par


static func _item(m: InteriorMesh, id: String, rng: RandomNumberGenerator) -> void:
	var white := Color(0.88, 0.87, 0.82)
	var metal := Color(0.6, 0.62, 0.66)
	var glass := Color(0.55, 0.74, 0.76)
	var dark := Color(0.09, 0.09, 0.11)
	var wood := Color(0.5, 0.32, 0.16)
	var green := Color(0.18, 0.42, 0.16)
	var clay := Color(0.66, 0.32, 0.18)
	m.use(P.PLAIN)
	match id:
		"mug":
			var c := cloth(rng)
			m.use(P.GLOSS)
			m.cyl(Vector3(0, 0.09, 0), 0.075, 0.07, 0.18, c, 8, c.darkened(0.5))
			m.box(Vector3(0.1, 0.1, 0), Vector3(0.05, 0.1, 0.03), c)
		"glass":
			m.use(P.GLOSS)
			m.cyl(Vector3(0, 0.1, 0), 0.06, 0.05, 0.2, glass, 8, glass.lightened(0.4))
		"crystal_glass":
			m.use(P.GLOSS)
			m.cyl(Vector3(0, 0.01, 0), 0.06, 0.06, 0.02, glass.lightened(0.35), 8)
			m.cyl(Vector3(0, 0.07, 0), 0.015, 0.015, 0.1, glass.lightened(0.35), 5)
			m.cyl(Vector3(0, 0.18, 0), 0.085, 0.035, 0.12, glass.lightened(0.3), 6, glass)
		"crystal_bowl":
			m.use(P.GLOSS)
			m.cyl(Vector3(0, 0.02, 0), 0.08, 0.1, 0.04, glass.lightened(0.3), 8)
			m.cyl(Vector3(0, 0.11, 0), 0.21, 0.08, 0.14, glass.lightened(0.25), 8, glass)
		"vase":
			var c := cloth(rng)
			m.use(P.GLOSS)
			m.cyl(Vector3(0, 0.11, 0), 0.13, 0.07, 0.22, c, 8)
			m.cyl(Vector3(0, 0.3, 0), 0.06, 0.13, 0.16, c, 8)
			m.cyl(Vector3(0, 0.42, 0), 0.08, 0.055, 0.08, c, 8)
			m.use(P.PLAIN)
			for i in 3:
				var tip := Vector3(rng.randf_range(-0.14, 0.14), rng.randf_range(0.66, 0.8), rng.randf_range(-0.14, 0.14))
				m.rod(Vector3(0, 0.45, 0), tip, 0.014, green)
				m.ball(tip, 0.055, Color(0.85, 0.24, 0.2) if i != 1 else Color(0.95, 0.8, 0.22), 5)
		"bottle", "beer_bottle":
			var c := Color(0.36, 0.2, 0.06) if id == "beer_bottle" else Color(0.14, 0.36, 0.2)
			m.use(P.GLOSS)
			m.cyl(Vector3(0, 0.13, 0), 0.07, 0.07, 0.26, c, 8)
			m.cyl(Vector3(0, 0.3, 0), 0.028, 0.07, 0.08, c, 8)
			m.cyl(Vector3(0, 0.39, 0), 0.028, 0.028, 0.1, c, 6, Color(0.8, 0.7, 0.3))
			m.cyl(Vector3(0, 0.13, 0), 0.074, 0.074, 0.11, Color(0.86, 0.82, 0.66), 8, c, false)
		"jar":
			m.use(P.GLOSS)
			var inside: Color = [Color(0.36, 0.5, 0.14), Color(0.7, 0.14, 0.1), Color(0.86, 0.6, 0.12)][rng.randi() % 3]
			m.cyl(Vector3(0, 0.13, 0), 0.11, 0.11, 0.26, inside.lerp(glass, 0.25), 9)
			m.cyl(Vector3(0, 0.29, 0), 0.085, 0.085, 0.06, Color(0.76, 0.62, 0.24), 9)
		"can":
			m.use(P.METAL)
			m.cyl(Vector3(0, 0.09, 0), 0.055, 0.055, 0.18, cloth(rng), 8, metal)
		"plate":
			m.use(P.GLOSS)
			m.cyl(Vector3(0, 0.015, 0), 0.2, 0.14, 0.03, white, 12)
			m.cyl(Vector3(0, 0.033, 0), 0.12, 0.12, 0.006, white.darkened(0.12), 12)
		"plate_stack":
			m.use(P.GLOSS)
			for i in 5:
				m.cyl(Vector3(0, 0.02 + float(i) * 0.04, 0), 0.19, 0.14, 0.025, white.darkened(float(i % 2) * 0.1), 10)
		"pot":
			var c := Color(0.72, 0.14, 0.12) if rng.randf() < 0.5 else metal
			m.use(P.GLOSS)
			m.cyl(Vector3(0, 0.12, 0), 0.19, 0.18, 0.24, c, 10)
			m.cyl(Vector3(0, 0.26, 0), 0.06, 0.2, 0.05, c.lightened(0.12), 10)
			m.box(Vector3(0, 0.31, 0), Vector3(0.07, 0.05, 0.07), dark)
			for sx: float in [-1.0, 1.0]:
				m.box(Vector3(sx * 0.22, 0.2, 0), Vector3(0.07, 0.035, 0.1), dark)
		"pan":
			m.use(P.METAL)
			m.cyl(Vector3(0, 0.035, 0), 0.2, 0.17, 0.07, dark, 10, dark.lightened(0.12))
			m.box(Vector3(0.34, 0.06, 0), Vector3(0.3, 0.035, 0.05), dark)
		"kettle":
			var c := cloth(rng)
			m.use(P.GLOSS)
			m.cyl(Vector3(0, 0.13, 0), 0.11, 0.17, 0.26, c, 10)
			m.cyl(Vector3(0, 0.28, 0), 0.04, 0.11, 0.05, c.lightened(0.1), 10)
			m.ball(Vector3(0, 0.33, 0), 0.035, dark, 5)
			m.rod(Vector3(0.12, 0.14, 0), Vector3(0.26, 0.29, 0), 0.045, c)
			m.rod(Vector3(-0.13, 0.26, 0), Vector3(0.05, 0.42, 0), 0.035, dark)
		"toaster":
			m.use(P.METAL)
			m.soft(Vector3(0, 0.14, 0), Vector3(0.44, 0.28, 0.26), metal, 0.08)
			for sz: float in [-0.05, 0.05]:
				m.box(Vector3(0, 0.284, sz), Vector3(0.28, 0.006, 0.04), dark)
		"microwave":
			m.use(P.GLOSS)
			m.soft(Vector3(0, 0.2, 0), Vector3(0.76, 0.4, 0.5), white, 0.035)
			m.box(Vector3(-0.1, 0.2, 0.253), Vector3(0.48, 0.28, 0.008), dark)
			m.box(Vector3(0.27, 0.2, 0.255), Vector3(0.12, 0.28, 0.008), Color(0.3, 0.34, 0.36))
		"cutting_board":
			m.use(P.GRAIN)
			m.box(Vector3(0, 0.018, 0), Vector3(0.5, 0.036, 0.32), wood.lightened(0.3))
			m.use(P.PLAIN)
			m.box(Vector3(0.05, 0.045, 0.02), Vector3(0.26, 0.015, 0.035), metal)
			m.box(Vector3(0.24, 0.047, 0.02), Vector3(0.13, 0.025, 0.04), dark)
			m.ball(Vector3(-0.14, 0.09, -0.04), 0.065, Color(0.82, 0.18, 0.12), 7)
		"bread":
			m.soft(Vector3(0, 0.1, 0), Vector3(0.46, 0.2, 0.24), Color(0.7, 0.44, 0.18), 0.09)
			for i in 3:
				m.box(Vector3(-0.1 + float(i) * 0.1, 0.203, 0), Vector3(0.03, 0.006, 0.17), Color(0.86, 0.68, 0.4))
		"fruit_bowl":
			m.use(P.GLOSS)
			m.cyl(Vector3(0, 0.05, 0), 0.24, 0.13, 0.1, white, 10, white.darkened(0.2))
			var fr: Array[Color] = [Color(0.8, 0.16, 0.1), Color(0.92, 0.56, 0.08), Color(0.56, 0.68, 0.14), Color(0.9, 0.76, 0.14)]
			for i in 4:
				m.ball(Vector3(cos(float(i) * 1.7) * 0.11, 0.13, sin(float(i) * 1.7) * 0.11), 0.085, fr[rng.randi() % fr.size()], 6)
		"paper_stack":
			for i in 3:
				m.at_add(Vector3(rng.randf_range(-0.04, 0.04), 0.008 + float(i) * 0.015, rng.randf_range(-0.03, 0.03)), rng.randf_range(-0.3, 0.3))
				m.box(Vector3.ZERO, Vector3(0.3, 0.012, 0.42), Color(0.92, 0.9, 0.84).darkened(float(i) * 0.06))
				m.pop()
		"newspaper":
			m.box(Vector3(0, 0.014, 0), Vector3(0.48, 0.028, 0.34), Color(0.8, 0.78, 0.7))
			m.box(Vector3(0, 0.031, -0.11), Vector3(0.4, 0.004, 0.06), dark)
			for i in 4:
				m.box(Vector3(-0.1, 0.031, -0.03 + float(i) * 0.05), Vector3(0.2, 0.004, 0.016), Color(0.35, 0.35, 0.36))
			m.box(Vector3(0.13, 0.031, 0.04), Vector3(0.16, 0.004, 0.16), Color(0.5, 0.5, 0.52))
		"magazine":
			m.use(P.GLOSS)
			m.box(Vector3(0, 0.012, 0), Vector3(0.3, 0.024, 0.4), cloth(rng))
			m.box(Vector3(0, 0.026, -0.12), Vector3(0.24, 0.004, 0.07), white)
			m.box(Vector3(0, 0.026, 0.06), Vector3(0.18, 0.004, 0.2), cloth(rng))
		"book_single":
			var c := BOOKS[rng.randi() % BOOKS.size()]
			m.box(Vector3(0, 0.035, 0), Vector3(0.24, 0.07, 0.34), c)
			m.box(Vector3(0.01, 0.035, 0.004), Vector3(0.23, 0.045, 0.342), Color(0.9, 0.87, 0.76))
		"book_stack":
			var y := 0.0
			for i in 4:
				var c := BOOKS[rng.randi() % BOOKS.size()]
				m.box(Vector3(rng.randf_range(-0.03, 0.03), y + 0.03, rng.randf_range(-0.03, 0.03)), Vector3(0.32 - float(i) * 0.02, 0.06, 0.24), c)
				y += 0.062
		"remote":
			m.box(Vector3(0, 0.02, 0), Vector3(0.09, 0.04, 0.3), dark)
			for i in 4:
				m.box(Vector3(0, 0.043, -0.09 + float(i) * 0.055), Vector3(0.05, 0.008, 0.025), metal if i else Color(0.8, 0.15, 0.1))
		"phone":
			m.use(P.GLOSS)
			m.box(Vector3(0, 0.012, 0), Vector3(0.12, 0.024, 0.24), dark)
			m.box(Vector3(0, 0.026, 0), Vector3(0.1, 0.004, 0.2), Color(0.24, 0.4, 0.56))
		"laptop":
			m.use(P.METAL)
			m.box(Vector3(0, 0.02, 0.06), Vector3(0.56, 0.04, 0.38), metal.darkened(0.2))
			m.box(Vector3(0, 0.042, 0.04), Vector3(0.46, 0.004, 0.2), dark)
			m.box(Vector3(0, 0.22, -0.15), Vector3(0.56, 0.37, 0.025), metal.darkened(0.3))
			m.use(P.GLOSS)
			m.box(Vector3(0, 0.22, -0.134), Vector3(0.5, 0.31, 0.006), Color(0.3, 0.56, 0.76))
		"game_pad":
			m.soft(Vector3(0, 0.035, 0), Vector3(0.28, 0.07, 0.13), dark.lightened(0.1), 0.035)
			for sx: float in [-1.0, 1.0]:
				m.soft(Vector3(sx * 0.11, 0.035, 0.07), Vector3(0.07, 0.065, 0.12), dark.lightened(0.1), 0.03)
				m.cyl(Vector3(sx * 0.06, 0.08, 0.01), 0.022, 0.022, 0.025, metal, 6)
		"pizza_box":
			m.box(Vector3(0, 0.035, 0), Vector3(0.6, 0.07, 0.6), Color(0.72, 0.56, 0.36))
			m.cyl(Vector3(0, 0.073, 0), 0.17, 0.17, 0.006, Color(0.74, 0.18, 0.12), 10)
			m.cyl(Vector3(0, 0.077, 0), 0.09, 0.09, 0.006, Color(0.94, 0.8, 0.3), 8)
		"backpack":
			var c := cloth(rng)
			m.use(P.FABRIC)
			m.soft(Vector3(0, 0.3, 0), Vector3(0.46, 0.6, 0.3), c, 0.13)
			m.soft(Vector3(0, 0.22, 0.17), Vector3(0.34, 0.28, 0.1), c.darkened(0.2), 0.05)
			for sx: float in [-0.13, 0.13]:
				m.box(Vector3(sx, 0.34, -0.17), Vector3(0.07, 0.46, 0.05), dark)
		"shoes", "slippers", "boots":
			var c := Color(0.86, 0.86, 0.82) if id == "shoes" else (cloth(rng) if id == "slippers" else Color(0.3, 0.18, 0.08))
			for sx: float in [-0.12, 0.12]:
				var tz := rng.randf_range(-0.04, 0.04)
				m.soft(Vector3(sx, 0.06, 0.03 + tz), Vector3(0.17, 0.11, 0.4), c, 0.055)
				if id == "boots":
					m.cyl(Vector3(sx, 0.24, -0.09 + tz), 0.085, 0.08, 0.3, c, 7, dark)
				else:
					m.box(Vector3(sx, 0.115, -0.06 + tz), Vector3(0.11, 0.006, 0.13), dark)
		"coat_hanging":
			var c := cloth(rng)
			m.use(P.FABRIC)
			m.soft(Vector3(0, -0.14, 0), Vector3(0.4, 0.26, 0.2), c, 0.1)
			m.cyl(Vector3(0, -0.66, 0), 0.2, 0.3, 0.86, c, 7)
			for sx: float in [-1.0, 1.0]:
				m.rod(Vector3(sx * 0.18, -0.12, 0), Vector3(sx * 0.3, -0.84, 0.02), 0.12, c.darkened(0.12))
			m.box(Vector3(0, -0.6, 0.22), Vector3(0.025, 0.7, 0.03), c.darkened(0.4))
		"cap":
			var c := cloth(rng)
			m.cyl(Vector3(0, 0.06, 0), 0.08, 0.15, 0.12, c, 8)
			m.box(Vector3(0, 0.015, 0.17), Vector3(0.2, 0.025, 0.13), c.darkened(0.2))
		"umbrella":
			var c := cloth(rng)
			m.cyl(Vector3(0, 0.55, 0), 0.075, 0.015, 0.8, c, 6)
			m.rod(Vector3(0, 0.0, 0), Vector3(0, 1.12, 0), 0.025, metal)
			m.rod(Vector3(0, 1.12, 0), Vector3(0.11, 1.15, 0), 0.04, wood)
		"laundry_pile":
			m.use(P.FABRIC)
			for i in 6:
				m.at_add(Vector3(rng.randf_range(-0.16, 0.16), 0.05 + float(i) * 0.035, rng.randf_range(-0.12, 0.12)), rng.randf() * TAU)
				m.soft(Vector3.ZERO, Vector3(0.38, 0.09, 0.24), cloth(rng), 0.045)
				m.pop()
		"basket":
			var c := Color(0.64, 0.44, 0.2)
			m.cyl(Vector3(0, 0.14, 0), 0.27, 0.2, 0.28, c, 10, c.darkened(0.45))
			for i in 3:
				m.cyl(Vector3(0, 0.06 + float(i) * 0.09, 0), 0.285 - 0.02 * float(2 - i), 0.275 - 0.02 * float(2 - i), 0.025, c.darkened(0.25), 10, c, false)
			for i in 4:
				m.ball(Vector3(cos(float(i) * 1.6) * 0.1, 0.3, sin(float(i) * 1.6) * 0.1), 0.075, Color(0.8, 0.66, 0.4), 6, 0.7)
		"bucket":
			m.use(P.METAL)
			m.cyl(Vector3(0, 0.18, 0), 0.22, 0.16, 0.36, metal if rng.randf() < 0.5 else cloth(rng), 10, dark)
			m.rod(Vector3(-0.22, 0.34, 0), Vector3(0, 0.52, 0), 0.02, metal)
			m.rod(Vector3(0, 0.52, 0), Vector3(0.22, 0.34, 0), 0.02, metal)
		"mop", "broom":
			m.rod(Vector3(0, 0.1, 0), Vector3(0.08, 1.9, -0.18), 0.045, wood.lightened(0.2))
			if id == "mop":
				for i in 7:
					m.rod(Vector3(0, 0.14, 0), Vector3(cos(float(i)) * 0.18, 0.02, sin(float(i)) * 0.18), 0.05, white.darkened(0.25))
			else:
				m.soft(Vector3(0, 0.09, 0), Vector3(0.42, 0.18, 0.1), Color(0.72, 0.56, 0.24), 0.03)
		"toothbrush_cup":
			m.cyl(Vector3(0, 0.07, 0), 0.055, 0.05, 0.14, cloth(rng), 8, dark)
			for i in 2:
				m.rod(Vector3(0, 0.08, 0), Vector3(-0.05 + float(i) * 0.1, 0.28, 0.01), 0.018, cloth(rng))
		"soap":
			m.use(P.GLOSS)
			m.soft(Vector3(0, 0.03, 0), Vector3(0.15, 0.06, 0.1), Color(0.86, 0.6, 0.68), 0.028)
		"towel":
			var c := cloth(rng)
			m.use(P.FABRIC)
			m.box(Vector3(0, 0.0, 0), Vector3(0.62, 0.035, 0.035), metal)
			m.soft(Vector3(0, -0.36, 0.03), Vector3(0.5, 0.74, 0.06), c, 0.028)
			m.box(Vector3(0, -0.56, 0.064), Vector3(0.5, 0.06, 0.006), c.lightened(0.4))
		"toilet_paper":
			m.cyl(Vector3(0, 0.08, 0), 0.085, 0.085, 0.16, white, 10, white.darkened(0.3))
		"shampoo":
			for i in 2:
				var c := GOODS[rng.randi() % GOODS.size()]
				m.use(P.GLOSS)
				m.soft(Vector3(float(i) * 0.12, 0.13 - float(i) * 0.03, 0), Vector3(0.09, 0.26 - float(i) * 0.06, 0.06), c, 0.028)
				m.box(Vector3(float(i) * 0.12, 0.28 - float(i) * 0.06, 0), Vector3(0.04, 0.05, 0.035), white)
		"candle":
			m.cyl(Vector3(0, 0.02, 0), 0.08, 0.08, 0.04, Color(0.78, 0.62, 0.26), 8)
			m.cyl(Vector3(0, 0.15, 0), 0.035, 0.035, 0.24, white, 8)
			m.cyl(Vector3(0, 0.31, 0), 0.002, 0.022, 0.07, Color(1.0, 0.72, 0.2), 5)
		"ashtray":
			m.use(P.GLOSS)
			m.cyl(Vector3(0, 0.03, 0), 0.13, 0.1, 0.06, glass.darkened(0.2), 8, glass.darkened(0.55))
			m.rod(Vector3(0.0, 0.07, 0.0), Vector3(0.13, 0.09, 0.05), 0.022, white)
		"knitting":
			m.use(P.FABRIC)
			var c := cloth(rng)
			m.ball(Vector3(0, 0.09, 0), 0.1, c, 7)
			m.ball(Vector3(0.18, 0.07, 0.05), 0.075, cloth(rng), 7)
			m.rod(Vector3(-0.14, 0.04, -0.06), Vector3(0.12, 0.2, 0.06), 0.012, metal)
			m.rod(Vector3(-0.1, 0.18, 0.08), Vector3(0.14, 0.05, -0.08), 0.012, metal)
			m.box(Vector3(-0.2, 0.012, 0.04), Vector3(0.24, 0.024, 0.2), c.lightened(0.1))
		"doily":
			m.cyl(Vector3(0, 0.004, 0), 0.24, 0.24, 0.008, white, 14)
			m.cyl(Vector3(0, 0.01, 0), 0.15, 0.15, 0.004, white.darkened(0.14), 10)
			m.cyl(Vector3(0, 0.014, 0), 0.08, 0.08, 0.004, white, 8)
		"table_lamp", "desk_lamp":
			m.use(P.METAL)
			m.cyl(Vector3(0, 0.02, 0), 0.11, 0.13, 0.04, dark, 10)
			if id == "table_lamp":
				m.cyl(Vector3(0, 0.16, 0), 0.04, 0.09, 0.24, clay, 8)
				m.cyl(Vector3(0, 0.4, 0), 0.13, 0.22, 0.24, Color(0.94, 0.8, 0.52), 10)
			else:
				m.rod(Vector3(0, 0.02, 0), Vector3(-0.06, 0.34, 0), 0.035, dark)
				m.rod(Vector3(-0.06, 0.34, 0), Vector3(0.14, 0.48, 0.08), 0.035, dark)
				m.cyl(Vector3(0.16, 0.46, 0.09), 0.05, 0.13, 0.13, cloth(rng), 8)
		"globe":
			m.cyl(Vector3(0, 0.02, 0), 0.1, 0.12, 0.04, wood, 8)
			m.cyl(Vector3(0, 0.08, 0), 0.02, 0.02, 0.1, Color(0.78, 0.62, 0.26), 6)
			m.use(P.GLOSS)
			m.ball(Vector3(0, 0.28, 0), 0.17, Color(0.18, 0.42, 0.66), 9)
			m.box(Vector3(0.05, 0.32, 0.14), Vector3(0.12, 0.09, 0.05), green.lightened(0.2))
			m.box(Vector3(-0.12, 0.24, 0.08), Vector3(0.07, 0.13, 0.08), green.lightened(0.2))
		"flower_pot":
			m.cyl(Vector3(0, 0.09, 0), 0.13, 0.09, 0.18, clay, 9, Color(0.24, 0.14, 0.08))
			var bloom := cloth(rng)
			for i in 5:
				var a := float(i) * 1.26
				var p := Vector3(cos(a) * 0.09, 0.27 + float(i % 2) * 0.07, sin(a) * 0.09)
				m.ball(p, 0.08, green.lightened(0.08 * float(i % 2)), 5)
				m.ball(p + Vector3(0, 0.07, 0), 0.042, bloom, 5)
		"cactus":
			m.cyl(Vector3(0, 0.09, 0), 0.12, 0.09, 0.18, clay, 9, Color(0.3, 0.2, 0.12))
			m.cyl(Vector3(0, 0.36, 0), 0.07, 0.08, 0.38, green, 8, green.lightened(0.2))
			m.rod(Vector3(0.06, 0.32, 0), Vector3(0.17, 0.38, 0), 0.07, green)
			m.rod(Vector3(0.17, 0.36, 0), Vector3(0.17, 0.52, 0), 0.065, green.lightened(0.1))
			m.ball(Vector3(0, 0.58, 0), 0.05, Color(0.9, 0.36, 0.5), 5)
		"fern":
			m.cyl(Vector3(0, 0.12, 0), 0.17, 0.12, 0.24, clay, 9, Color(0.24, 0.14, 0.08))
			for i in 11:
				var a := float(i) * TAU / 11.0 + rng.randf() * 0.4
				var dir := Vector3(cos(a), 0, sin(a))
				var mid := dir * 0.18 + Vector3(0, rng.randf_range(0.42, 0.56), 0)
				var tip := dir * rng.randf_range(0.36, 0.46) + Vector3(0, rng.randf_range(0.24, 0.4), 0)
				var side := dir.cross(Vector3.UP) * 0.07
				var c := green.lightened(rng.randf_range(0.0, 0.25))
				m.poly([Vector3(0, 0.24, 0), mid + side, tip, mid - side], Vector3.UP, c)
				m.poly([Vector3(0, 0.24, 0), mid - side, tip, mid + side], Vector3.DOWN, c.darkened(0.25))
		"ficus":
			m.cyl(Vector3(0, 0.15, 0), 0.19, 0.14, 0.3, Color(0.42, 0.24, 0.16), 9, Color(0.2, 0.12, 0.07))
			m.rod(Vector3(0, 0.25, 0), Vector3(0.03, 0.9, 0), 0.05, wood.darkened(0.2))
			for i in 34:
				var p := Vector3(rng.randf_range(-0.28, 0.28), rng.randf_range(0.62, 1.28), rng.randf_range(-0.28, 0.28))
				var u := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.3), rng.randf_range(-1, 1)).normalized() * 0.11
				var v := u.cross(Vector3.UP).normalized() * 0.06
				var c := green.lightened(rng.randf_range(-0.02, 0.3))
				m.poly([p - u, p + v, p + u, p - v], Vector3.UP, c)
				m.poly([p - u, p - v, p + u, p + v], Vector3.DOWN, c.darkened(0.25))
		"radio_set":
			m.use(P.GRAIN)
			m.soft(Vector3(0, 0.15, 0), Vector3(0.52, 0.3, 0.2), wood, 0.05)
			m.use(P.FABRIC)
			m.box(Vector3(-0.1, 0.15, 0.101), Vector3(0.24, 0.2, 0.006), Color(0.66, 0.56, 0.36))
			for i in 2:
				m.box(Vector3(0.14, 0.2 - float(i) * 0.11, 0.108), Vector3(0.07, 0.06, 0.02), white)
			m.rod(Vector3(0.2, 0.3, 0), Vector3(0.36, 0.62, 0), 0.012, metal)
		"photo_frames":
			for i in 3:
				var x := -0.24 + float(i) * 0.24
				var hh := 0.24 + 0.05 * float(i % 2)
				m.box(Vector3(x, hh * 0.5, 0), Vector3(0.19, hh, 0.035), Color(0.78, 0.62, 0.26) if i != 1 else dark)
				m.box(Vector3(x, hh * 0.5, 0.021), Vector3(0.14, hh - 0.06, 0.004), Color(0.86, 0.8, 0.66))
				m.box(Vector3(x, hh * 0.42, 0.025), Vector3(0.07, hh * 0.4, 0.004), Color(0.42, 0.32, 0.26))
		"crate_small":
			m.use(P.GRAIN)
			m.box(Vector3(0, 0.14, 0), Vector3(0.5, 0.28, 0.36), wood.lightened(0.15), wood.darkened(0.3))
			for i in 8:
				m.ball(Vector3(-0.17 + float(i % 4) * 0.11, 0.3, -0.07 + float(i / 4) * 0.14), 0.06, Color(0.78, 0.18, 0.1) if rng.randf() < 0.6 else Color(0.5, 0.64, 0.14), 6)
		"sack":
			m.use(P.FABRIC)
			var c := Color(0.68, 0.54, 0.32)
			m.cyl(Vector3(0, 0.2, 0), 0.26, 0.22, 0.4, c, 9)
			m.cyl(Vector3(0, 0.46, 0), 0.1, 0.26, 0.13, c, 9)
			m.cyl(Vector3(0, 0.57, 0), 0.13, 0.08, 0.09, c.lightened(0.1), 9)
		"barrel":
			m.use(P.METAL)
			var c := Color(0.14, 0.26, 0.5) if rng.randf() < 0.5 else Color(0.5, 0.16, 0.1)
			m.cyl(Vector3(0, 0.36, 0), 0.26, 0.26, 0.72, c, 12, c.darkened(0.2))
			for y: float in [0.06, 0.36, 0.66]:
				m.cyl(Vector3(0, y, 0), 0.275, 0.275, 0.035, metal.darkened(0.25), 12, c, false)
		"toolbox":
			m.use(P.METAL)
			m.soft(Vector3(0, 0.12, 0), Vector3(0.56, 0.24, 0.26), Color(0.72, 0.14, 0.1), 0.03)
			m.rod(Vector3(-0.14, 0.24, 0), Vector3(-0.14, 0.34, 0), 0.03, dark)
			m.rod(Vector3(0.14, 0.24, 0), Vector3(0.14, 0.34, 0), 0.03, dark)
			m.rod(Vector3(-0.14, 0.34, 0), Vector3(0.14, 0.34, 0), 0.045, dark)
		"ladder":
			for sx: float in [-0.25, 0.25]:
				m.rod(Vector3(sx, 0, 0), Vector3(sx * 0.8, 2.4, -0.45), 0.07, wood.lightened(0.15))
			for i in 7:
				var t := float(i + 1) / 8.0
				m.box(Vector3(0, 2.4 * t, -0.45 * t), Vector3(0.48, 0.045, 0.07), wood)
		"tyre":
			for i in 10:
				var a := TAU * float(i) / 10.0
				var b := TAU * float(i + 1) / 10.0
				m.rod(Vector3(cos(a) * 0.3, sin(a) * 0.3 + 0.36, 0), Vector3(cos(b) * 0.3, sin(b) * 0.3 + 0.36, 0), 0.15, dark)
		"hay_fork":
			m.rod(Vector3(0, 0.3, 0), Vector3(0.05, 1.95, -0.2), 0.05, wood)
			m.box(Vector3(0, 0.3, 0), Vector3(0.32, 0.04, 0.04), dark)
			for i in 3:
				m.rod(Vector3(-0.14 + float(i) * 0.14, 0.3, 0), Vector3(-0.14 + float(i) * 0.14, 0.02, 0.03), 0.025, metal)
		"cash_register":
			m.use(P.GLOSS)
			m.soft(Vector3(0, 0.12, 0), Vector3(0.62, 0.24, 0.5), dark.lightened(0.12), 0.05)
			m.soft(Vector3(0, 0.3, -0.12), Vector3(0.44, 0.14, 0.2), dark.lightened(0.12), 0.04)
			m.box(Vector3(0, 0.31, -0.012), Vector3(0.34, 0.08, 0.006), Color(0.36, 0.8, 0.5))
			for i in 12:
				m.box(Vector3(-0.18 + float(i % 4) * 0.11, 0.25, 0.04 + float(i / 4) * 0.07), Vector3(0.07, 0.025, 0.045), white)
		"scale":
			m.use(P.METAL)
			m.soft(Vector3(0, 0.07, 0), Vector3(0.4, 0.14, 0.34), white, 0.04)
			m.cyl(Vector3(0, 0.17, 0), 0.19, 0.17, 0.05, metal, 10)
			m.box(Vector3(0, 0.34, -0.16), Vector3(0.22, 0.14, 0.04), white)
			m.box(Vector3(0, 0.34, -0.137), Vector3(0.16, 0.08, 0.006), Color(0.36, 0.8, 0.5))
		"cardboard_box":
			var c := Color(0.68, 0.5, 0.28).darkened(rng.randf_range(0.0, 0.15))
			var hh := rng.randf_range(0.32, 0.52)
			m.box(Vector3(0, hh * 0.5, 0), Vector3(0.62, hh, 0.5), c, c.lightened(0.1))
			m.box(Vector3(0, hh + 0.004, 0), Vector3(0.63, 0.008, 0.09), Color(0.84, 0.72, 0.46))
			m.box(Vector3(0.12, hh * 0.6, 0.252), Vector3(0.2, 0.12, 0.004), white)
		"drying_rack":
			for sx: float in [-0.55, 0.55]:
				m.rod(Vector3(sx, 0, -0.32), Vector3(sx, 1.25, 0.28), 0.035, metal)
				m.rod(Vector3(sx, 0, 0.32), Vector3(sx, 1.25, -0.28), 0.035, metal)
			for sz: float in [-0.28, 0.0, 0.28]:
				m.rod(Vector3(-0.6, 1.25, sz), Vector3(0.6, 1.25, sz), 0.022, metal)
			m.use(P.FABRIC)
			for i in 3:
				var c := cloth(rng)
				var x := -0.38 + float(i) * 0.38
				m.box(Vector3(x, 1.0, -0.29), Vector3(0.3, 0.52, 0.035), c)
				m.box(Vector3(x, 1.27, -0.14), Vector3(0.3, 0.035, 0.3), c)


static func wall_item(m: InteriorMesh, id: String, rng: RandomNumberGenerator, st: Dictionary) -> void:
	var gold := Color(0.78, 0.6, 0.22)
	var dark := Color(0.1, 0.08, 0.07)
	var white := Color(0.9, 0.88, 0.82)
	var wood: Color = st["wood"]
	m.use(P.PLAIN)
	match id:
		"clock":
			for i in 14:
				var a := TAU * float(i) / 14.0
				var b := TAU * float(i + 1) / 14.0
				m.rod(Vector3(cos(a) * 0.27, sin(a) * 0.27, 0.04), Vector3(cos(b) * 0.27, sin(b) * 0.27, 0.04), 0.06, wood.darkened(0.2))
				m.poly([Vector3(0, 0, 0.035), Vector3(cos(a) * 0.27, sin(a) * 0.27, 0.035), Vector3(cos(b) * 0.27, sin(b) * 0.27, 0.035)], Vector3.BACK, white)
			m.rod(Vector3(0, 0, 0.055), Vector3(0.02, 0.18, 0.055), 0.022, dark)
			m.rod(Vector3(0, 0, 0.06), Vector3(0.13, -0.05, 0.06), 0.03, dark)
		"picture":
			var w := rng.randf_range(0.6, 1.0)
			m.box(Vector3(0, 0, 0.03), Vector3(w, 0.66, 0.06), gold if rng.randf() < 0.5 else wood.darkened(0.3))
			m.box(Vector3(0, 0.1, 0.063), Vector3(w - 0.14, 0.3, 0.006), Color(0.6, 0.74, 0.86))
			m.box(Vector3(0, -0.14, 0.063), Vector3(w - 0.14, 0.22, 0.006), Color(0.32, 0.46, 0.2))
			m.box(Vector3(-w * 0.18, -0.02, 0.068), Vector3(0.14, 0.18, 0.004), Color(0.2, 0.32, 0.16))
		"holy_frame":
			m.box(Vector3(0, 0, 0.035), Vector3(0.74, 0.92, 0.07), gold)
			m.box(Vector3(0, 0.5, 0.035), Vector3(0.4, 0.14, 0.07), gold)
			m.box(Vector3(0, 0, 0.073), Vector3(0.56, 0.74, 0.008), Color(0.34, 0.1, 0.1))
			m.cyl(Vector3(0, 0.12, 0.08), 0.13, 0.13, 0.01, gold.lightened(0.3), 10)
			m.box(Vector3(0, -0.14, 0.082), Vector3(0.26, 0.34, 0.006), Color(0.14, 0.22, 0.46))
			m.box(Vector3(0, 0.1, 0.092), Vector3(0.13, 0.17, 0.006), Color(0.84, 0.66, 0.5))
		"mirror":
			m.box(Vector3(0, 0, 0.025), Vector3(0.62, 0.86, 0.05), wood)
			m.use(P.METAL)
			m.box(Vector3(0, 0, 0.053), Vector3(0.52, 0.76, 0.006), Color(0.66, 0.78, 0.84))
			m.use(P.PLAIN)
			m.box(Vector3(-0.1, 0.1, 0.058), Vector3(0.05, 0.44, 0.003), Color(0.86, 0.94, 0.98))
		"calendar":
			m.box(Vector3(0, 0, 0.012), Vector3(0.44, 0.62, 0.02), white)
			m.box(Vector3(0, 0.22, 0.024), Vector3(0.44, 0.14, 0.004), Color(0.72, 0.16, 0.12))
			for i in 20:
				m.box(Vector3(-0.14 + float(i % 5) * 0.07, -0.06 - float(i / 5) * 0.06, 0.024), Vector3(0.035, 0.03, 0.004), dark if i != 11 else Color(0.8, 0.14, 0.1))
		"poster":
			var c := cloth(rng)
			m.box(Vector3(0, 0, 0.008), Vector3(0.66, 0.92, 0.012), c)
			m.box(Vector3(0, 0.3, 0.016), Vector3(0.5, 0.12, 0.003), white)
			m.cyl(Vector3(0, -0.06, 0.018), 0.19, 0.19, 0.004, cloth(rng), 10)
			m.box(Vector3(0, -0.34, 0.016), Vector3(0.4, 0.06, 0.003), dark)
		"plates_wall":
			m.use(P.GLOSS)
			for i in 3:
				var o := Vector3(-0.42 + float(i) * 0.42, 0.1 if i == 1 else -0.06, 0.02)
				for k in 10:
					var a := TAU * float(k) / 10.0
					var b := TAU * float(k + 1) / 10.0
					m.poly([o, o + Vector3(cos(a) * 0.17, sin(a) * 0.17, 0), o + Vector3(cos(b) * 0.17, sin(b) * 0.17, 0)], Vector3.BACK, white)
					m.rod(o + Vector3(cos(a) * 0.13, sin(a) * 0.13, 0.01), o + Vector3(cos(b) * 0.13, sin(b) * 0.13, 0.01), 0.022, Color(0.14, 0.26, 0.6))
		"tapestry":
			m.use(P.RUG, 1.0)
			var c: Color = st["rug"]
			m.poly([Vector3(-0.9, -0.62, 0.03), Vector3(0.9, -0.62, 0.03), Vector3(0.9, 0.62, 0.03), Vector3(-0.9, 0.62, 0.03)], Vector3.BACK, c, [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
			m.use(P.PLAIN)
			m.box(Vector3(0, 0.65, 0.04), Vector3(1.96, 0.06, 0.06), wood.darkened(0.3))
		"kitchen_towel":
			m.box(Vector3(0, 0.02, 0.05), Vector3(0.62, 0.05, 0.05), wood)
			m.use(P.CHECK)
			m.box(Vector3(-0.14, -0.26, 0.06), Vector3(0.22, 0.52, 0.03), cloth(rng))
			m.box(Vector3(0.16, -0.22, 0.06), Vector3(0.22, 0.44, 0.03), white)
		"shelf_small":
			m.use(P.GRAIN)
			m.box(Vector3(0, -0.2, 0.14), Vector3(1.1, 0.06, 0.28), wood)
			var things := ["jar", "flower_pot", "vase", "book_stack", "crystal_glass", "mug", "radio_set"]
			for i in 3:
				place(m, things[rng.randi() % things.size()], Vector3(-0.36 + float(i) * 0.36, -0.17, 0.14), 0.0, rng, 0.85)
