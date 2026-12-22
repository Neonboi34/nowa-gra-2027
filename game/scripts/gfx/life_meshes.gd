class_name LifeMeshes
extends RefCounted

const WOOD := Color(0.45, 0.3, 0.17)
const DARK_WOOD := Color(0.3, 0.2, 0.12)
const IRON := Color(0.15, 0.16, 0.18)
const ZINC := Color(0.55, 0.57, 0.6)
const WHITE := Color(0.93, 0.92, 0.88)
const CREAM := Color(0.86, 0.8, 0.64)
const RED := Color(0.72, 0.18, 0.14)
const GREEN := Color(0.2, 0.45, 0.24)
const BLUE := Color(0.2, 0.34, 0.62)
const YELLOW := Color(0.92, 0.72, 0.16)
const STRAW := Color(0.82, 0.66, 0.32)
const SKIN := Color(0.9, 0.7, 0.56)

static var _cache: Dictionary = {}
static var _mat: StandardMaterial3D
static var _signs: Dictionary = {}


static func clear() -> void:
	_cache.clear()
	_signs.clear()
	_mat = null


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = SoftMesh.matte(0.85)
	return _mat


static func get_mesh(id: StringName) -> Mesh:
	if not _cache.has(id):
		var st := SoftMesh.new()
		_build(id, st)
		var mat: Material = material()
		if String(id).begins_with("cloth"):
			mat = PropMeshes.material(PropMeshes.WASH_CLOTHES_A)
		_cache[id] = st.mesh(mat)
	return _cache[id]


static func sign_mesh(word: String, board: Color) -> Mesh:
	var key := word + board.to_html()
	if _signs.has(key):
		return _signs[key]
	var w := PixelFont.width(word, 1) + 6
	var img := Image.create_empty(w, 13, false, Image.FORMAT_RGBA8)
	img.fill(board)
	PixelFont.draw(img, word, Vector2i(3, 2), 1, Color(0.97, 0.94, 0.82) if board.get_luminance() < 0.5 else Color(0.14, 0.1, 0.08))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 0.8
	var q := QuadMesh.new()
	q.size = Vector2(w, 13) * 0.038
	q.material = mat
	_signs[key] = q
	return q


static func _wheel(st: SoftMesh, c: Vector3, r: float, col: Color) -> void:
	for k in 12:
		var a0 := TAU * k / 12.0
		var a1 := TAU * (k + 1) / 12.0
		st.rod(c + Vector3(cos(a0) * r, sin(a0) * r, 0), c + Vector3(cos(a1) * r, sin(a1) * r, 0), 0.028, col)
	for k in 3:
		var a := PI * k / 3.0
		st.rod(c + Vector3(cos(a), sin(a), 0) * r, c - Vector3(cos(a), sin(a), 0) * r, 0.008, ZINC)


static func _table_leg(st: SoftMesh, x: float, z: float, h: float, col: Color) -> void:
	st.box(Vector3(x, h * 0.5, z), Vector3(0.07, h, 0.07), col)


static func _build(id: StringName, st: SoftMesh) -> void:
	match id:
		&"cloth_shirt", &"cloth_sheet", &"cloth_socks", &"cloth_trousers":
			match id:
				&"cloth_shirt":
					_cloth(st, 0.0, 0.5, 0.62, WHITE)
					_cloth(st, -0.33, 0.16, 0.24, WHITE)
					_cloth(st, 0.33, 0.16, 0.24, WHITE)
				&"cloth_sheet":
					_cloth(st, 0.0, 1.1, 0.85, WHITE)
				&"cloth_socks":
					for x: float in [-0.28, -0.1, 0.12, 0.3]:
						_cloth(st, x, 0.1, 0.3, WHITE)
				_:
					_cloth(st, -0.12, 0.2, 0.85, WHITE)
					_cloth(st, 0.12, 0.2, 0.85, WHITE)
					_cloth(st, 0.0, 0.44, 0.25, WHITE)
		&"rope":
			st.box(Vector3(0, 0, 0), Vector3(1.0, 0.045, 0.045), Color(0.7, 0.68, 0.6))
		&"tpost":
			st.cyl(Vector3.ZERO, 0.05, 0.04, 2.15, IRON, 6)
			st.box(Vector3(0, 2.1, 0), Vector3(0.08, 0.08, 0.7), IRON)
		&"drainpipe":
			st.cyl(Vector3(0, 0.25, 0.1), 0.07, 0.07, 1.0, ZINC, 7)
			st.tube(Vector3(0, 0.27, 0.1), Vector3(0, 0.05, 0.3), 0.07, 0.07, ZINC)
		&"crate":
			st.box(Vector3(0, 0.22, 0), Vector3(0.62, 0.44, 0.46), WOOD)
			for y: float in [0.08, 0.22, 0.36]:
				st.box(Vector3(0, y, 0), Vector3(0.65, 0.04, 0.49), DARK_WOOD)
		&"puddle":
			for i in 16:
				var a := TAU * i / 16.0
				var b := TAU * (i + 1) / 16.0
				var ra := 0.8 + 0.22 * sin(a * 3.0) + 0.1 * cos(a * 5.0)
				var rb := 0.8 + 0.22 * sin(b * 3.0) + 0.1 * cos(b * 5.0)
				st.tri(Vector3.ZERO, Vector3(cos(a) * ra, 0, sin(a) * ra * 0.7), Vector3(cos(b) * rb, 0, sin(b) * rb * 0.7), Color(0.22, 0.27, 0.33), Vector3.UP)
		&"bike":
			for x: float in [-0.52, 0.52]:
				_wheel(st, Vector3(x, 0.36, 0), 0.34, IRON)
			var seat := Vector3(-0.2, 0.82, 0)
			var bar := Vector3(0.36, 0.9, 0)
			var crank := Vector3(-0.05, 0.36, 0)
			for p: Array in [[Vector3(-0.52, 0.36, 0), crank], [crank, seat], [Vector3(-0.52, 0.36, 0), seat], [seat, bar], [crank, bar], [bar, Vector3(0.52, 0.36, 0)]]:
				st.rod(p[0], p[1], 0.025, WHITE)
			st.box(seat + Vector3(0, 0.05, 0), Vector3(0.22, 0.05, 0.09), DARK_WOOD)
			st.rod(bar, bar + Vector3(-0.02, 0.12, 0), 0.018, ZINC)
			st.rod(bar + Vector3(-0.02, 0.12, -0.22), bar + Vector3(-0.02, 0.12, 0.22), 0.018, IRON)
			st.ball(bar + Vector3(-0.02, 0.16, 0.12), Vector3(0.035, 0.03, 0.035), YELLOW, 6)
		&"tag":
			for p: Array in [[-0.6, 0.0, 0.45, 0.5], [-0.25, 0.15, 0.4, 0.34], [0.12, -0.08, 0.5, 0.42], [0.5, 0.1, 0.36, 0.55]]:
				st.ball(Vector3(p[0], p[1], 0), Vector3(p[2] * 0.5, p[3] * 0.5, 0.012), WHITE, 7)
			st.rod(Vector3(-0.75, -0.2, 0.015), Vector3(0.75, 0.24, 0.015), 0.04, Color(0.4, 0.4, 0.4))
		&"lamp_arm":
			st.box(Vector3(0, 0, 0.03), Vector3(0.14, 0.24, 0.05), IRON)
			st.rod(Vector3(0, 0.05, 0.05), Vector3(0, 0.16, 0.34), 0.022, IRON)
			st.cyl(Vector3(0, 0.1, 0.36), 0.17, 0.05, 0.1, IRON, 8)
		&"bulb":
			st.ball(Vector3(0, 0.05, 0.36), Vector3(0.09, 0.09, 0.09), WHITE, 7)
		&"pane":
			st.quad(Vector3(-0.42, -0.5, 0), Vector3(0.42, -0.5, 0), Vector3(0.42, 0.5, 0), Vector3(-0.42, 0.5, 0), WHITE, Vector3.BACK)
		&"window_frame":
			for y: float in [-0.55, 0.55]:
				st.box(Vector3(0, y, 0.06), Vector3(1.04, 0.1, 0.12), WHITE)
			for x: float in [-0.47, 0.0, 0.47]:
				st.box(Vector3(x, 0, 0.05), Vector3(0.07 if x != 0.0 else 0.04, 1.1, 0.08), WHITE)
		&"grandma":
			st.box(Vector3(0, -0.02, 0.22), Vector3(0.78, 0.16, 0.3), Color(0.93, 0.9, 0.86))
			for x: float in [-0.25, 0.0, 0.25]:
				st.box(Vector3(x, 0.062, 0.22), Vector3(0.08, 0.008, 0.31), Color(0.55, 0.62, 0.8))
			st.ball(Vector3(0, 0.22, 0.04), Vector3(0.27, 0.22, 0.16), Color(0.42, 0.24, 0.45))
			st.ball(Vector3(0, 0.52, 0.12), Vector3(0.14, 0.15, 0.14), SKIN)
			st.ball(Vector3(0, 0.57, 0.08), Vector3(0.165, 0.14, 0.155), RED)
			for x: float in [-0.28, 0.28]:
				st.tube(Vector3(x, 0.28, 0.08), Vector3(x * 0.3, 0.12, 0.3), 0.08, 0.055, Color(0.42, 0.24, 0.45))
				st.ball(Vector3(x * 0.25, 0.11, 0.31), Vector3(0.055, 0.045, 0.055), SKIN, 6)
			for x: float in [-0.05, 0.05]:
				st.ball(Vector3(x, 0.53, 0.255), Vector3(0.016, 0.014, 0.01), IRON, 5)
		&"flower_box":
			st.box(Vector3(0, 0.08, 0.14), Vector3(0.9, 0.16, 0.22), DARK_WOOD)
			for i in 9:
				var x := -0.36 + i * 0.09
				st.ball(Vector3(x, 0.2 + 0.03 * (i % 3), 0.14), Vector3(0.07, 0.06, 0.07), GREEN, 6)
				st.ball(Vector3(x, 0.27 + 0.04 * (i % 2), 0.16), Vector3(0.045, 0.035, 0.045), RED if i % 2 == 0 else YELLOW, 5)
		&"pot":
			st.cyl(Vector3.ZERO, 0.14, 0.2, 0.3, Color(0.7, 0.36, 0.2), 9)
			st.ball(Vector3(0, 0.42, 0), Vector3(0.22, 0.18, 0.22), GREEN)
			st.ball(Vector3(0.1, 0.56, 0.05), Vector3(0.07, 0.06, 0.07), RED, 6)
			st.ball(Vector3(-0.09, 0.53, -0.04), Vector3(0.06, 0.05, 0.06), YELLOW, 6)
		&"sofa":
			var c := Color(0.5, 0.2, 0.18)
			st.box(Vector3(0, 0.28, 0), Vector3(1.9, 0.34, 0.8), c)
			st.box(Vector3(0, 0.68, -0.32), Vector3(1.9, 0.55, 0.2), c.darkened(0.15))
			for x: float in [-0.98, 0.98]:
				st.ball(Vector3(x, 0.55, 0), Vector3(0.16, 0.14, 0.42), c.lightened(0.05))
				st.box(Vector3(x, 0.3, 0), Vector3(0.22, 0.5, 0.8), c.darkened(0.08))
			for x: float in [-0.45, 0.45]:
				st.ball(Vector3(x, 0.47, 0.05), Vector3(0.45, 0.09, 0.34), c.lightened(0.12))
		&"spool":
			st.cyl(Vector3.ZERO, 0.55, 0.55, 0.09, WOOD, 14)
			st.cyl(Vector3(0, 0.09, 0), 0.28, 0.28, 0.45, DARK_WOOD, 10, false)
			st.cyl(Vector3(0, 0.54, 0), 0.55, 0.55, 0.09, WOOD, 14)
		&"beater":
			for x: float in [-0.8, 0.8]:
				st.cyl(Vector3(x, 0, 0), 0.05, 0.05, 1.7, IRON, 6)
			st.rod(Vector3(-0.8, 1.68, 0), Vector3(0.8, 1.68, 0), 0.04, IRON, 6)
			st.box(Vector3(0.1, 1.2, 0.04), Vector3(0.95, 0.95, 0.04), Color(0.55, 0.2, 0.18))
			st.box(Vector3(0.1, 1.2, 0.065), Vector3(0.65, 0.65, 0.02), CREAM)
			st.box(Vector3(0.1, 1.2, 0.08), Vector3(0.36, 0.36, 0.02), Color(0.2, 0.3, 0.45))
		&"feeder":
			st.cyl(Vector3.ZERO, 0.04, 0.04, 1.4, DARK_WOOD, 6)
			st.box(Vector3(0, 1.42, 0), Vector3(0.5, 0.05, 0.4), WOOD)
			for x: float in [-0.2, 0.2]:
				st.box(Vector3(x, 1.55, 0), Vector3(0.04, 0.24, 0.04), DARK_WOOD)
			for s: float in [-1.0, 1.0]:
				st.box(Vector3(0, 1.73, s * 0.13), Vector3(0.62, 0.04, 0.34), RED.darkened(0.3), Basis(Vector3.RIGHT, s * 0.6))
		&"garage_door":
			st.box(Vector3(0, 1.1, 0.04), Vector3(2.5, 2.2, 0.08), WHITE)
			for i in 6:
				st.box(Vector3(0, 0.25 + i * 0.36, 0.09), Vector3(2.4, 0.05, 0.02), Color(0.7, 0.7, 0.7))
			st.box(Vector3(0, 2.26, 0.07), Vector3(2.7, 0.14, 0.14), IRON)
			st.box(Vector3(0.0, 0.9, 0.11), Vector3(0.22, 0.05, 0.05), IRON)
		&"mailbox":
			st.cyl(Vector3.ZERO, 0.04, 0.04, 0.8, IRON, 6)
			st.box(Vector3(0, 1.02, 0), Vector3(0.42, 0.46, 0.3), RED)
			st.ball(Vector3(0, 1.25, 0), Vector3(0.22, 0.08, 0.16), RED.darkened(0.2))
			st.box(Vector3(0, 1.1, 0.152), Vector3(0.28, 0.05, 0.01), IRON)
			st.box(Vector3(0, 0.95, 0.152), Vector3(0.14, 0.09, 0.01), YELLOW)
		&"stand_table":
			for x: float in [-0.85, 0.85]:
				_table_leg(st, x, -0.28, 0.82, DARK_WOOD)
				_table_leg(st, x, 0.28, 0.58, DARK_WOOD)
			st.box(Vector3(0, 0.72, 0), Vector3(1.85, 0.06, 0.74), WOOD, Basis(Vector3.RIGHT, 0.36))
			st.box(Vector3(0, 0.6, 0.36), Vector3(1.85, 0.12, 0.04), DARK_WOOD)
		&"fruit":
			for bin in 4:
				var col: Color = [RED, YELLOW, Color(0.95, 0.5, 0.08), Color(0.45, 0.68, 0.2)][bin]
				var bx := -0.66 + bin * 0.44
				st.box(Vector3(bx + 0.21, 0.78, 0), Vector3(0.025, 0.08, 0.66), DARK_WOOD, Basis(Vector3.RIGHT, 0.36))
				for i in 12:
					var x := bx + (i % 3 - 1) * 0.11
					var z := (i / 3 - 1.5) * 0.15
					st.ball(Vector3(x, 0.8 - z * 0.38, z), Vector3(0.065, 0.06, 0.065), col.darkened(0.05 * (i % 3)), 6)
		&"flowers":
			for i in 5:
				var x := -0.72 + i * 0.36
				var y := 0.0 if i % 2 == 0 else 0.28
				var z := 0.42 if i % 2 == 0 else 0.1
				st.cyl(Vector3(x, y, z), 0.11, 0.15, 0.34, ZINC, 8, false)
				var col: Color = [RED, YELLOW, Color(0.85, 0.45, 0.75), WHITE, Color(0.45, 0.4, 0.85)][i]
				for k in 7:
					var a := k * 2.4
					var r := 0.04 + 0.014 * k
					var top := Vector3(x + cos(a) * r, y + 0.58 - 0.012 * k, z + sin(a) * r)
					st.rod(Vector3(x, y + 0.2, z), top, 0.008, GREEN)
					st.ball(top, Vector3(0.05, 0.04, 0.05), col, 6)
		&"kiosk":
			st.box(Vector3(0, 0.55, 0), Vector3(2.2, 1.1, 1.6), GREEN.darkened(0.15))
			st.box(Vector3(0, 1.75, -0.7), Vector3(2.2, 1.3, 0.2), GREEN.darkened(0.15))
			for x: float in [-1.02, 1.02]:
				st.box(Vector3(x, 1.75, 0), Vector3(0.16, 1.3, 1.6), GREEN.darkened(0.15))
			st.box(Vector3(0, 1.62, -0.58), Vector3(1.9, 0.95, 0.04), Color(0.2, 0.22, 0.24))
			for i in 12:
				var col: Color = [RED, BLUE, YELLOW, WHITE][i % 4]
				st.box(Vector3(-0.75 + (i % 6) * 0.3, 1.9 - (i / 6) * 0.42, -0.54), Vector3(0.23, 0.32, 0.02), col)
				st.box(Vector3(-0.75 + (i % 6) * 0.3, 0.75 - (i / 6) * 0.36, 0.82), Vector3(0.23, 0.3, 0.03), col)
			st.box(Vector3(0, 1.14, 0.86), Vector3(2.3, 0.08, 0.3), WOOD)
			st.box(Vector3(0, 2.46, 0.08), Vector3(2.55, 0.16, 2.0), CREAM)
			st.cyl(Vector3(0, 2.54, 0), 0.9, 0.1, 0.3, GREEN, 12, false)
		&"cafe_table":
			st.cyl(Vector3.ZERO, 0.22, 0.2, 0.04, IRON, 10)
			st.cyl(Vector3(0, 0.04, 0), 0.04, 0.04, 0.9, IRON, 6)
			st.cyl(Vector3(0, 0.94, 0), 0.45, 0.45, 0.05, CREAM, 14)
			for x: float in [-0.16, 0.17]:
				st.cyl(Vector3(x, 0.99, x * 0.4), 0.045, 0.055, 0.1, WHITE, 8)
			st.cyl(Vector3(0, 0.99, -0.2), 0.04, 0.06, 0.16, ZINC, 8)
		&"cafe_chair":
			for x: float in [-0.2, 0.2]:
				for z: float in [-0.2, 0.2]:
					st.rod(Vector3(x, 0, z), Vector3(x * 0.85, 0.6, z * 0.85), 0.018, IRON)
				st.rod(Vector3(x * 0.85, 0.6, 0.17), Vector3(x, 1.18, 0.26), 0.018, IRON)
			st.cyl(Vector3(0, 0.6, 0), 0.25, 0.25, 0.04, WOOD, 10)
			st.box(Vector3(0, 1.08, 0.25), Vector3(0.46, 0.16, 0.04), WOOD)
		&"hopscotch":
			var z := 0.0
			for row: int in [1, 1, 1, 2, 1, 2, 1]:
				for i in row:
					var x := (i - (row - 1) * 0.5) * 0.52
					for e: Array in [[Vector3(x, 0, z - 0.24), Vector3(0.5, 0.012, 0.04)], [Vector3(x, 0, z + 0.24), Vector3(0.5, 0.012, 0.04)],
							[Vector3(x - 0.24, 0, z), Vector3(0.04, 0.012, 0.5)], [Vector3(x + 0.24, 0, z), Vector3(0.04, 0.012, 0.5)], [Vector3(x, 0, z), Vector3(0.05, 0.012, 0.2)]]:
						st.box(e[0], e[1], WHITE)
				z += 0.5
		&"case":
			st.box(Vector3(0, 0.05, 0), Vector3(1.0, 0.1, 0.4), IRON)
			st.box(Vector3(0, 0.11, 0), Vector3(0.9, 0.02, 0.32), RED.darkened(0.25))
			st.box(Vector3(0, 0.2, -0.26), Vector3(1.0, 0.4, 0.06), IRON, Basis(Vector3.RIGHT, -0.3))
			for i in 7:
				st.cyl(Vector3(-0.3 + i * 0.1, 0.12, 0.1 * sin(i * 2.0)), 0.03, 0.03, 0.012, YELLOW, 6)
		&"guitar":
			st.ball(Vector3(-0.14, 0, 0), Vector3(0.21, 0.19, 0.06), WOOD)
			st.ball(Vector3(0.08, 0, 0), Vector3(0.15, 0.14, 0.055), WOOD)
			st.ball(Vector3(-0.08, 0, 0.055), Vector3(0.055, 0.055, 0.01), IRON, 7)
			st.box(Vector3(0.42, 0, 0.02), Vector3(0.55, 0.055, 0.03), DARK_WOOD)
			st.box(Vector3(0.73, 0, 0.02), Vector3(0.13, 0.09, 0.035), IRON)
		&"chessboard":
			st.box(Vector3(0, 0.66, 0), Vector3(0.62, 0.05, 0.62), DARK_WOOD)
			st.cyl(Vector3.ZERO, 0.18, 0.06, 0.64, IRON, 8, false)
			for i in 36:
				if (i % 6 + i / 6) % 2 == 0:
					st.box(Vector3((i % 6 - 2.5) * 0.09, 0.69, (i / 6 - 2.5) * 0.09), Vector3(0.09, 0.008, 0.09), CREAM)
			for i in 8:
				st.cyl(Vector3((i % 4 - 1.5) * 0.13, 0.69, -0.2 + 0.4 * (i / 4) + 0.04 * (i % 2)), 0.028, 0.01, 0.11, WHITE if i < 4 else IRON, 6)
		&"handtruck":
			for x: float in [-0.24, 0.24]:
				st.rod(Vector3(x, 0.1, 0), Vector3(x, 1.25, 0.28), 0.022, BLUE)
				st.cyl(Vector3(x * 1.3 - 0.03, 0.0, 0.05), 0.11, 0.11, 0.07, IRON, 9)
			st.box(Vector3(0, 0.08, -0.16), Vector3(0.52, 0.04, 0.34), BLUE)
			st.box(Vector3(0, 0.3, -0.12), Vector3(0.48, 0.38, 0.34), Color(0.66, 0.5, 0.3))
			st.box(Vector3(0, 0.66, -0.06), Vector3(0.42, 0.32, 0.3), Color(0.72, 0.56, 0.34))
		&"ball":
			st.ball(Vector3.ZERO, Vector3(0.18, 0.18, 0.18), WHITE, 10)
			st.ball(Vector3.ZERO, Vector3(0.185, 0.05, 0.185), RED, 10)
		&"can":
			st.cyl(Vector3(0, -0.11, 0), 0.075, 0.075, 0.22, ZINC, 8)
			st.cyl(Vector3(0, -0.06, 0), 0.078, 0.078, 0.11, RED, 8, false)
		&"coin":
			st.cyl(Vector3.ZERO, 0.08, 0.08, 0.025, YELLOW, 10)
		&"vent":
			st.box(Vector3(0, 0.03, 0), Vector3(0.7, 0.06, 0.5), IRON)
			for i in 5:
				st.box(Vector3(-0.26 + i * 0.13, 0.065, 0), Vector3(0.05, 0.02, 0.42), ZINC.darkened(0.4))
		&"scarecrow":
			st.cyl(Vector3.ZERO, 0.05, 0.05, 1.8, DARK_WOOD, 6)
			st.rod(Vector3(-0.75, 1.42, 0), Vector3(0.75, 1.42, 0), 0.04, DARK_WOOD)
			st.loft([[Vector3(0, 0.8, 0), 0.26, 0.18], [Vector3(0, 1.45, 0), 0.22, 0.14], [Vector3(0, 1.55, 0), 0.08, 0.08]], BLUE, 8)
			for x: float in [-1.0, 1.0]:
				st.tube(Vector3(x * 0.18, 1.43, 0), Vector3(x * 0.68, 1.4, 0), 0.1, 0.07, BLUE)
				for k in 4:
					st.rod(Vector3(x * 0.68, 1.4, 0), Vector3(x * (0.82 + 0.02 * k), 1.32 + 0.05 * k, 0.03 * (k - 2)), 0.012, STRAW)
			st.ball(Vector3(0, 1.73, 0), Vector3(0.17, 0.18, 0.17), Color(0.75, 0.62, 0.42))
			st.cyl(Vector3(0, 1.84, 0), 0.34, 0.33, 0.04, STRAW, 12)
			st.cyl(Vector3(0, 1.88, 0), 0.18, 0.12, 0.17, STRAW.darkened(0.15), 10)
			for x: float in [-0.06, 0.06]:
				st.ball(Vector3(x, 1.75, 0.16), Vector3(0.022, 0.022, 0.01), IRON, 5)
		&"beehive":
			for x: float in [-0.24, 0.24]:
				for z: float in [-0.22, 0.22]:
					_table_leg(st, x, z, 0.28, DARK_WOOD)
			st.box(Vector3(0, 0.52, 0), Vector3(0.66, 0.48, 0.6), WHITE)
			st.box(Vector3(0, 0.95, 0), Vector3(0.66, 0.36, 0.6), WHITE.darkened(0.1))
			st.box(Vector3(0, 1.19, 0), Vector3(0.8, 0.1, 0.74), IRON)
			st.box(Vector3(0, 0.34, 0.31), Vector3(0.28, 0.05, 0.02), IRON)
		&"shelter":
			for x: float in [-1.5, 1.5]:
				for z: float in [-0.55, 0.55]:
					st.box(Vector3(x, 1.2, z), Vector3(0.1, 2.4, 0.1), IRON)
			st.box(Vector3(0, 1.3, -0.56), Vector3(3.0, 1.9, 0.05), Color(0.36, 0.48, 0.56))
			for x: float in [-1.52, 1.52]:
				st.box(Vector3(x, 1.3, -0.1), Vector3(0.05, 1.9, 0.9), Color(0.36, 0.48, 0.56))
			st.box(Vector3(0, 2.5, 0), Vector3(3.4, 0.14, 1.6), YELLOW.darkened(0.2))
			st.box(Vector3(0, 0.55, -0.32), Vector3(2.4, 0.08, 0.36), WOOD)
			for x: float in [-1.0, 1.0]:
				st.box(Vector3(x, 0.27, -0.32), Vector3(0.08, 0.54, 0.3), IRON)
		&"shrine":
			st.box(Vector3(0, 0.15, 0), Vector3(1.0, 0.3, 1.0), Color(0.55, 0.54, 0.5))
			st.box(Vector3(0, 0.95, 0), Vector3(0.45, 1.3, 0.45), WHITE)
			st.box(Vector3(0, 1.85, -0.04), Vector3(0.66, 0.55, 0.5), WHITE)
			st.box(Vector3(0, 1.85, 0.215), Vector3(0.36, 0.4, 0.02), BLUE)
			st.ball(Vector3(0, 1.93, 0.25), Vector3(0.07, 0.08, 0.04), SKIN, 6)
			st.ball(Vector3(0, 1.8, 0.24), Vector3(0.11, 0.12, 0.04), WHITE, 7)
			for s: float in [-1.0, 1.0]:
				st.box(Vector3(s * 0.19, 2.24, -0.04), Vector3(0.48, 0.07, 0.62), RED.darkened(0.3), Basis(Vector3.BACK, -s * 0.62))
			st.box(Vector3(0, 2.6, -0.04), Vector3(0.06, 0.45, 0.06), IRON)
			st.box(Vector3(0, 2.68, -0.04), Vector3(0.26, 0.06, 0.06), IRON)
			for x: float in [-0.3, -0.12, 0.14, 0.32]:
				st.cyl(Vector3(x, 0.3, 0.38), 0.055, 0.05, 0.13, RED, 8)
			for x: float in [-0.38, 0.4]:
				st.ball(Vector3(x, 0.45, 0.3), Vector3(0.12, 0.12, 0.12), GREEN, 7)
				st.ball(Vector3(x, 0.55, 0.33), Vector3(0.06, 0.05, 0.06), YELLOW, 6)
		&"flame":
			for x: float in [-0.3, -0.12, 0.14, 0.32]:
				st.ball(Vector3(x, 0.47, 0.38), Vector3(0.025, 0.045, 0.025), WHITE, 5)
		&"tyres":
			for i in 3:
				var at := Vector3(0.1 * (i % 2), i * 0.24, 0)
				st.cyl(at, 0.55, 0.55, 0.22, IRON, 14, false)
				st.cyl(at + Vector3(0, 0.02, 0), 0.28, 0.28, 0.2, Color(0.08, 0.08, 0.09), 10, false)
				for k in 12:
					var a := TAU * k / 12.0
					var b := TAU * (k + 1) / 12.0
					st.quad(at + Vector3(cos(a) * 0.55, 0.22, sin(a) * 0.55), at + Vector3(cos(b) * 0.55, 0.22, sin(b) * 0.55),
						at + Vector3(cos(b) * 0.28, 0.22, sin(b) * 0.28), at + Vector3(cos(a) * 0.28, 0.22, sin(a) * 0.28), IRON, Vector3.UP)
		&"logs":
			for row in 4:
				for i in 7 - row:
					var x := (i - (6 - row) * 0.5) * 0.3
					var at := Vector3(x, 0.14 + row * 0.25, 0)
					st.tube(at + Vector3(0, 0, -0.55), at + Vector3(0, 0, 0.55), 0.14, 0.14, DARK_WOOD, 8)
					st.ball(at + Vector3(0, 0, 0.56), Vector3(0.12, 0.12, 0.02), CREAM.darkened(0.15), 8)
		&"hunting_stand":
			for x: float in [-1.0, 1.0]:
				for z: float in [-1.0, 1.0]:
					st.rod(Vector3(x * 0.95, 0, z * 0.95), Vector3(x * 0.6, 2.7, z * 0.6), 0.07, DARK_WOOD, 5)
				st.rod(Vector3(x * 0.9, 0.3, -0.9), Vector3(x * 0.68, 2.2, 0.68), 0.04, WOOD)
			st.box(Vector3(0, 2.72, 0), Vector3(1.55, 0.1, 1.55), WOOD)
			for x: float in [-0.72, 0.72]:
				st.box(Vector3(x, 3.15, 0), Vector3(0.08, 0.8, 1.5), WOOD)
				st.box(Vector3(x, 3.8, -0.7), Vector3(0.08, 0.6, 0.08), DARK_WOOD)
				st.box(Vector3(x, 3.8, 0.7), Vector3(0.08, 0.6, 0.08), DARK_WOOD)
			st.box(Vector3(0, 3.15, -0.72), Vector3(1.5, 0.8, 0.08), WOOD.darkened(0.15))
			st.box(Vector3(0, 4.15, 0), Vector3(1.8, 0.09, 1.8), GREEN.darkened(0.4), Basis(Vector3.RIGHT, 0.12))
			for i in 8:
				st.rod(Vector3(-0.25, 0.3 + i * 0.32, 1.25 - i * 0.07), Vector3(0.25, 0.3 + i * 0.32, 1.25 - i * 0.07), 0.025, WOOD)
			for x: float in [-0.27, 0.27]:
				st.rod(Vector3(x, 0, 1.33), Vector3(x, 2.72, 0.74), 0.035, DARK_WOOD)
		&"stork_pole":
			st.cyl(Vector3.ZERO, 0.17, 0.12, 6.5, DARK_WOOD, 8)
			for i in 26:
				var a := i * 2.4
				var p := Vector3(cos(a), 0, sin(a)) * (0.55 + 0.1 * (i % 3))
				st.rod(Vector3(0, 6.5 + 0.03 * (i % 5), 0) + p, Vector3(0, 6.6, 0) - p.rotated(Vector3.UP, 0.7), 0.028, Color(0.36, 0.28, 0.18))
			for s: Array in [[-0.2, 0.0, 0.3], [0.28, 0.15, -1.9]]:
				var o := Vector3(s[0], 6.68, s[1])
				var b := Basis(Vector3.UP, s[2])
				for x: float in [-0.05, 0.05]:
					st.rod(o + b * Vector3(x, 0, 0), o + b * Vector3(x, 0.42, 0), 0.016, RED)
				st.ball(o + b * Vector3(0, 0.55, 0), Vector3(0.16, 0.15, 0.2), WHITE)
				st.ball(o + b * Vector3(0, 0.56, -0.17), Vector3(0.11, 0.08, 0.15), IRON)
				st.tube(o + b * Vector3(0, 0.6, 0.13), o + b * Vector3(0, 0.9, 0.22), 0.055, 0.04, WHITE)
				st.ball(o + b * Vector3(0, 0.93, 0.23), Vector3(0.06, 0.055, 0.07), WHITE, 7)
				st.tube(o + b * Vector3(0, 0.91, 0.28), o + b * Vector3(0, 0.84, 0.52), 0.025, 0.006, RED)


static func _cloth(st: SoftMesh, x: float, w: float, h: float, col: Color) -> void:
	var cols := 4
	var rows := 5
	for j in rows:
		var y0 := 1.9 - h * j / rows
		var y1 := 1.9 - h * (j + 1) / rows
		for i in cols:
			var x0 := x - w * 0.5 + w * i / cols
			var x1 := x0 + w / cols
			var shade := col.darkened(0.08 * ((i + j) % 2))
			st.quad(Vector3(x0, y1, 0), Vector3(x1, y1, 0), Vector3(x1, y0, 0), Vector3(x0, y0, 0), shade, Vector3.BACK)
			st.quad(Vector3(x1, y1, -0.012), Vector3(x0, y1, -0.012), Vector3(x0, y0, -0.012), Vector3(x1, y0, -0.012), shade, Vector3.FORWARD)
