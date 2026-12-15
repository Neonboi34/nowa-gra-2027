extends RefCounted

const Meshes := preload("res://scripts/gfx/site_meshes.gd")
const GREEN := Color("#65715a")
const BRICK := Color("#945945")
const STONE := Color("#969187")
const BLUE := Color("#265987")
const CREAM := Color("#c6baa2")
const COURT := Color("#966d59")
const WHITE := Meshes.MARKING
const PTM_BLUE := Color("#1d3f8f")
const PTM_YELLOW := Color("#f2c21b")
const CONE := Color("#e8672a")


static func build(batch: Meshes.Batch, kind: String, variant: int) -> void:
	match kind:
		"school":
			_school(batch, variant)
		"hospital":
			_hospital(batch, variant)
		"factory":
			_factory(batch, variant)
		"farm":
			_farm(batch, variant)
		"monument":
			_monument(batch, variant)
		"bus_stop":
			_bus_stop(batch, variant)
		"car_dealer":
			_dealer(batch, variant)
		"ptm":
			_ptm(batch)
		_:
			_castle(batch, kind, variant)


static func _pad(batch: Meshes.Batch, at: Vector3, size: Vector2, color: Color) -> void:
	batch.box(at - Vector3.UP * 0.06, Vector3(size.x, 0.12, size.y), color)


static func _paint(batch: Meshes.Batch, at: Vector3, size: Vector2, color: Color = WHITE) -> void:
	batch.box(at, Vector3(size.x, 0.012, size.y), color)


static func _block(batch: Meshes.Batch, at: Vector3, size: Vector3, wall: Color, roof: Color) -> void:
	batch.box(at + Vector3.UP * (size.y * 0.5), size, wall, true, true)
	batch.box(at + Vector3.UP * (size.y + 0.12), Vector3(size.x + 0.28, 0.24, size.z + 0.28), roof, true)


static func _door(batch: Meshes.Batch, at: Vector3, width: float, height: float) -> void:
	batch.box(at + Vector3.UP * (height * 0.5), Vector3(width, height, 0.11), Meshes.FRAME, true)
	batch.box(at + Vector3(width * 0.23, height * 0.49, 0.067), Vector3(width * 0.22, 0.055, 0.025), Meshes.STEEL)


static func _windows(batch: Meshes.Batch, at: Vector3, columns: int, floors: int, pitch: Vector2) -> void:
	for level: int in floors:
		for i: int in columns:
			var x := (float(i) - (columns - 1) * 0.5) * pitch.x
			var y := 2.15 + float(level) * pitch.y
			batch.box(at + Vector3(x, y, 0), Vector3(pitch.x * 0.65, 1.15, 0.10), Meshes.GLASS)
		batch.box(at + Vector3(0, 1.65 + float(level) * pitch.y, 0.055), Vector3(pitch.x * (columns - 0.26), 0.10, 0.085), CREAM)


static func _fence(batch: Meshes.Batch, at: Vector3, length: float, yaw: float, gate: bool = false) -> void:
	var original := batch.placement
	batch.placement = original * Transform3D(Basis(Vector3.UP, yaw), at)
	var color := Meshes.FRAME if gate else GREEN
	var scale := batch.placement.basis.get_scale()
	batch.colliders.append({"transform": batch.placement.translated_local(Vector3.UP * 0.88).orthonormalized(),
		"size": Vector3(length, 1.76, 0.13) * scale})
	for y: float in [0.36, 1.52]:
		batch.box(Vector3(0, y, 0), Vector3(length, 0.075, 0.10), color)
	var sections := ceili(length / 5.2)
	for i: int in sections + 1:
		batch.box(Vector3(length * (float(i) / sections - 0.5), 0.88, 0), Vector3(0.13, 1.76, 0.13), color)
	if gate:
		batch.box(Vector3(0.22, 0.94, 0.07), Vector3(0.31, 0.2, 0.14), Meshes.CONCRETE)
		for x: float in [-1.25, -0.75, -0.25, 0.25, 0.75, 1.25]:
			batch.box(Vector3(x, 0.94, 0), Vector3(0.055, 1.16, 0.08), color)
	batch.placement = original


static func _yard(batch: Meshes.Batch, width: float, depth: float, locked: bool) -> void:
	var half_width := width * 0.5
	var half_depth := depth * 0.5
	_fence(batch, Vector3(0, 0, -half_depth), width, 0.0)
	for side: float in [-1.0, 1.0]:
		_fence(batch, Vector3(side * half_width, 0, 0), depth, PI * 0.5)
		_fence(batch, Vector3(side * (width + 3.4) * 0.25, 0, half_depth), (width - 3.4) * 0.5, 0.0)
	if locked:
		_fence(batch, Vector3(0, 0, half_depth), 3.4, 0.0, true)


static func _school(batch: Meshes.Batch, variant: int) -> void:
	var floors := 2 + variant
	var height := 3.2 * floors
	_pad(batch, Vector3.ZERO, Vector2(34, 30), GREEN)
	_yard(batch, 33, 29, true)
	_block(batch, Vector3(-5, 0, -8), Vector3(21, height, 9), CREAM, Meshes.ROOF)
	_windows(batch, Vector3(-5, 0, -3.48), 6, floors, Vector2(3.2, 3.2))
	_door(batch, Vector3(-5, 0, -3.38), 2.4, 2.55)
	_block(batch, Vector3(10, 0, -7), Vector3(8.7, 5.3, 10.4), BRICK, Color("#6a736e"))
	_windows(batch, Vector3(10, 1.4, -1.78), 3, 1, Vector2(2.6, 3.2))
	_door(batch, Vector3(10, 0, -1.74), 1.8, 2.35)
	batch.top_sign(Vector3(-5, height + 0.26, -8), "SCHOOL", Vector2(12, 2.7))
	_pad(batch, Vector3(5, 0.012, 7), Vector2(19, 11), COURT)
	for z: float in [2.0, 12.0]:
		_paint(batch, Vector3(5, 0.024, z), Vector2(18, 0.13))
	for x: float in [-4.0, 5.0, 14.0]:
		_paint(batch, Vector3(x, 0.025, 7), Vector2(0.13, 10))
	for x: float in [-4.0, 14.0]:
		batch.box(Vector3(x, 1.35, 7), Vector3(0.09, 0.10, 2.4), WHITE, true)
		for z: float in [5.8, 8.2]:
			batch.box(Vector3(x, 0.7, z), Vector3(0.09, 1.4, 0.09), WHITE, true)
	for i: int in 4:
		var x := -13.1 + float(i) * 0.58
		for z: float in [-0.5, 0.5]:
			batch.box(Vector3(x, 0.33, z), Vector3(0.075, 0.66, 0.075), Meshes.STEEL, true)
		batch.box(Vector3(x, 0.66, 0), Vector3(0.075, 0.075, 1.08), Meshes.STEEL, true)


static func _hospital(batch: Meshes.Batch, variant: int) -> void:
	var floors := 3 + variant
	var height := 3.6 * floors
	_pad(batch, Vector3.ZERO, Vector2(36, 32), Meshes.ASPHALT)
	_block(batch, Vector3(-3, 0, -6), Vector3(26, height, 13), Color("#cbc9bb"), Meshes.ROOF)
	_block(batch, Vector3(13.5, 0, -6), Vector3(6, 7.2, 11), CREAM, Meshes.ROOF)
	_windows(batch, Vector3(-3, 0, 0.53), 7, floors, Vector2(3.4, 3.6))
	_door(batch, Vector3(-3, 0, 0.67), 3.4, 2.8)
	batch.box(Vector3(-3, 3.25, 2.9), Vector3(8.4, 0.34, 5.0), BLUE, true)
	for x: float in [-6.7, 0.7]:
		batch.box(Vector3(x, 1.55, 5.05), Vector3(0.25, 3.1, 0.25), Meshes.STEEL, true)
	batch.top_sign(Vector3(-3, 3.44, 2.9), "HOSPITAL", Vector2(7.6, 1.7))
	_h_mark(batch, Vector3(5, height + 0.27, -6), BLUE, WHITE, 5.6)
	for x: float in [6.8, 10.2, 13.6]:
		_paint(batch, Vector3(x, 0.017, 8.3), Vector2(0.14, 6), Color("#e3bd5a"))
	_paint(batch, Vector3(10.2, 0.018, 5.3), Vector2(6.8, 0.14), Color("#e3bd5a"))
	batch.top_sign(Vector3(10.2, 0.025, 8.3), "AMBULANCE", Vector2(5.8, 1.55))
	if variant == 1:
		var helipad := Vector3(-10, height + 0.44, -6)
		batch.cylinder(helipad - Vector3.UP * 0.20, 5.2, 0.20, Meshes.FRAME, 12)
		batch.disk(helipad + Vector3.UP * 0.013, Vector2.ONE * 4.65, WHITE, 12)
		batch.disk(helipad + Vector3.UP * 0.024, Vector2.ONE * 4.41, Meshes.FRAME, 12)
		_h_mark(batch, helipad + Vector3.UP * 0.037, Meshes.FRAME, WHITE, 4.0)


static func _h_mark(batch: Meshes.Batch, at: Vector3, background: Color, ink: Color, size: float) -> void:
	_paint(batch, at, Vector2.ONE * size, background)
	for side: float in [-1.0, 1.0]:
		_paint(batch, at + Vector3(side * size * 0.22, 0.013, 0), Vector2(size * 0.13, size * 0.66), ink)
	_paint(batch, at + Vector3.UP * 0.015, Vector2(size * 0.44, size * 0.115), ink)


static func _factory(batch: Meshes.Batch, variant: int) -> void:
	var walls: Array[Color] = [BRICK, Color("#c3c6b7"), STONE]
	var captions: Array[String] = ["SAWMILL", "DAIRY", "WORKS"]
	var width := 22.0 + 2.0 * variant
	_pad(batch, Vector3.ZERO, Vector2(38, 29), Meshes.ASPHALT)
	_yard(batch, 37, 28, false)
	batch.box(Vector3(-4, 2.5, -5), Vector3(width, 5.0, 12.0), walls[variant], true, true)
	for i: int in 3:
		var z := -11.0 + float(i) * 4.0
		var x := -4.0 - width * 0.5
		batch.prism(PackedVector3Array([Vector3(x, 5, z), Vector3(x, 5, z + 4), Vector3(x, 6.65, z + 4)]), Vector3.RIGHT * width, Meshes.ROOF)
		batch.box(Vector3(-4, 5.74, z + 4.015), Vector3(width - 1.0, 0.86, 0.027), Meshes.GLASS_LIGHT)
	batch.box(Vector3(-4, 6.64, 0.96), Vector3(12.5, 0.12, 2.0), Meshes.FRAME, true)
	batch.top_sign(Vector3(-4, 6.72, 0.96), captions[variant], Vector2(11, 1.7))
	for x: float in [-10.0, -4.0, 2.0]:
		batch.box(Vector3(x, 0.42, 2.05), Vector3(4.3, 0.84, 2.15), Meshes.CONCRETE, true)
		_door(batch, Vector3(x, 0.84, 1.06), 3.55, 2.85)
		_paint(batch, Vector3(x, 0.853, 3.05), Vector2(4, 0.10), Color("#e3bd5a"))
	batch.cylinder(Vector3(13.8, 0, -9.0), 0.96, 11.5 - variant, BRICK)
	batch.cylinder(Vector3(13.8, 11.1 - variant, -9.0), 1.05, 0.40, Meshes.FRAME)
	for i: int in 2:
		var tank := Vector3(12.8, 0, -2.6 + i * 4.25)
		batch.cylinder(tank, 1.75, 4.5 + variant * 0.65, Meshes.STEEL if variant != 1 else CREAM)
		batch.cylinder(tank + Vector3.UP * (4.5 + variant * 0.65), 1.64, 0.3, Meshes.CONCRETE)
	match variant:
		0:
			for i: int in 3:
				batch.box(Vector3(-12, 0.55 + i * 0.34, 9), Vector3(5.3 - i * 0.45, 0.32, 2.8), Color("#a5885c"), true)
		1:
			batch.box(Vector3(11, 0.75, 8.5), Vector3(5.8, 1.5, 3.2), CREAM, true)
		2:
			batch.box(Vector3(11, 1.05, 8.5), Vector3(5.8, 2.1, 3.2), BRICK, true)


static func _shed(batch: Meshes.Batch, at: Vector3, size: Vector3, wall: Color, roof: Color) -> void:
	batch.box(at + Vector3.UP * size.y * 0.5, size, wall, true, true)
	var base := at + Vector3(-size.x * 0.5 - 0.18, size.y, 0)
	var half_depth := size.z * 0.5 + 0.18
	batch.prism(PackedVector3Array([base + Vector3.FORWARD * half_depth, base + Vector3.BACK * half_depth, base + Vector3.UP * (size.z * 0.19)]), Vector3.RIGHT * (size.x + 0.36), roof)


static func _farm(batch: Meshes.Batch, variant: int) -> void:
	var roof := Color("#71635a")
	if variant == 1:
		_pad(batch, Vector3.ZERO, Vector2(14, 12), GREEN)
		_shed(batch, Vector3(0, 0, -1.8), Vector3(9.8, 3.3, 5.8), BRICK, roof)
		_door(batch, Vector3(0, 0, 1.17), 3.8, 2.95)
		return
	_pad(batch, Vector3.ZERO, Vector2(39, 31), GREEN)
	for z: float in [-9.0, 1.0]:
		_shed(batch, Vector3(-5, 0, z), Vector3(21, 3.65, 7.2), CREAM, roof)
		_windows(batch, Vector3(-5, 0, z + 3.63), 6, 1, Vector2(3.1, 3.2))
		_door(batch, Vector3(-5, 0, z + 3.73), 2.8, 2.6)
	_shed(batch, Vector3(-4, 0, 10.7), Vector3(15, 4.0, 6.8), BRICK, Meshes.ROOF)
	for x: float in [-8.0, 0.0]:
		_door(batch, Vector3(x, 0, 14.17), 4.6, 3.3)
	for x: float in [9.5, 14.2]:
		batch.cylinder(Vector3(x, 0, -8.5), 1.95, 7.4, Meshes.STEEL)
		batch.cylinder(Vector3(x, 7.4, -8.5), 1.72, 0.4, Meshes.CONCRETE)
	batch.cylinder(Vector3(11.7, 0, 5.8), 3.35, 1.85, Meshes.CONCRETE, 12)
	batch.disk(Vector3(11.7, 1.86, 5.8), Vector2.ONE * 3.05, Color("#5c5644"), 12)


static func _monument(batch: Meshes.Batch, variant: int) -> void:
	var pad := 8.4 if variant == 3 else 5.8
	if variant == 3:
		batch.cylinder(Vector3(0, -0.14, 0), pad * 0.5, 0.25, GREEN, 12)
	else:
		_pad(batch, Vector3.ZERO, Vector2.ONE * pad, Meshes.CONCRETE)
	batch.box(Vector3(0, 0.36, 0), Vector3(3.2, 0.72, 2.8), STONE, true, true)
	match variant:
		0, 3:
			for i: int in 3:
				var x := (i - 1) * 0.86
				var height := 2.0 + i * 0.47 + variant * 0.12
				var original := batch.placement
				batch.placement = original * Transform3D(Basis(Vector3.UP, i * 0.32), Vector3(x, 0.72, -x * 0.52))
				batch.box(Vector3.UP * height * 0.5, Vector3(0.69, height, 1.02), Color("#4b625d"), true)
				batch.placement = original
		1:
			batch.box(Vector3(0, 2.71, 0), Vector3(1.34, 3.98, 1.34), STONE, true, true)
			var ring := PackedVector3Array([Vector3(-0.67, 4.7, -0.67), Vector3(0.67, 4.7, -0.67), Vector3(0.67, 4.7, 0.67), Vector3(-0.67, 4.7, 0.67)])
			var tip := Vector3(0, 5.61, 0)
			for i: int in ring.size():
				var j := (i + 1) % ring.size()
				var outward := (ring[i] + ring[j]) * 0.5 - Vector3.UP * 4.7
				batch.detail.polygon(batch.placement, PackedVector3Array([ring[i], ring[j], tip]), outward, STONE)
			ring.append(tip)
			var scale := batch.placement.basis.get_scale()
			for i: int in ring.size():
				ring[i] *= scale
			batch.colliders.append({"transform": batch.placement.orthonormalized(), "points": ring})
		2:
			batch.box(Vector3(0, 1.87, 0), Vector3(2.8, 2.3, 0.56), STONE, true, true)
			for x: float in [-0.64, 0.64]:
				batch.box(Vector3(x, 1.97, 0.31), Vector3(0.97, 0.98, 0.075), Meshes.FRAME, true)
				for i: int in 3:
					batch.box(Vector3(x, 1.76 + i * 0.20, 0.353), Vector3(0.65 - i * 0.11, 0.032, 0.014), Meshes.CONCRETE)


static func _castle(batch: Meshes.Batch, kind: String, variant: int) -> void:
	var masonry := BRICK if variant == 0 else STONE
	var rubble := Color("#6a5046") if variant == 0 else Color("#77756d")
	match kind:
		"castle_wall":
			batch.box(Vector3(0, 1.32, 0), Vector3(8, 2.64, 1.65), masonry, true, true)
			for i: int in 4:
				var height := 1.12 - 0.16 * i
				batch.box(Vector3(-3 + 2.0 * i, 2.64 + height * 0.5, 0), Vector3(1.72, height, 1.6), masonry.lerp(rubble, 0.14 * i), true, true)
		"castle_tower":
			batch.cylinder(Vector3.ZERO, 2.72, 5.4, masonry, 12, true)
			for i: int in 5:
				var yaw := -0.4 + i * 0.77
				var original := batch.placement
				batch.placement = original * Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)
				batch.box(Vector3(0, 5.66 + 0.07 * i, 2.26), Vector3(1.18, 0.60 + 0.14 * i, 0.62), rubble, true, true)
				batch.placement = original
		"castle_gate":
			for x: float in [-2.8, 2.8]:
				batch.box(Vector3(x, 2.85, 0), Vector3(2.6, 5.7, 4.0), masonry, true, true)
				batch.box(Vector3(x, 6.0, -0.68), Vector3(2.2, 0.62, 1.15), rubble, true, true)
				batch.box(Vector3(x * 0.59, 3.50, 0), Vector3(0.58, 0.54, 3.12), masonry, true, true)
			batch.box(Vector3(0, 4.72, 0), Vector3(3.2, 1.92, 3.15), masonry, true, true)
		"castle_keep":
			for x: float in [-3.6, 3.6]:
				batch.box(Vector3(x, 2.7, 0), Vector3(0.88, 5.4, 6.4), masonry, true, true)
			batch.box(Vector3(0, 3.35, -2.76), Vector3(6.32, 6.7, 0.88), masonry, true, true)
			batch.box(Vector3(-1.85, 1.84, 2.76), Vector3(2.62, 3.68, 0.88), masonry, true, true)
			for i: int in 3:
				batch.box(Vector3(-2.2 + i * 2.0, 7.01, -2.76), Vector3(1.25, 0.62, 0.88), rubble, true, true)
	var width := 5.6 if kind == "castle_tower" else 8.0
	for i: int in 4:
		var x := width * (float(i) / 5.0 - 0.39)
		var size := 0.58 + 0.10 * i
		var z := 3.55 if kind == "castle_keep" else -2.8
		batch.box(Vector3(x, size * 0.27, z - 0.13 * i), Vector3(size, size * 0.54, size * 0.75), rubble, true, true)


static func _bus_stop(batch: Meshes.Batch, variant: int) -> void:
	var roofs: Array[Color] = [Color("#8e5647"), BLUE, GREEN]
	var width := 3.7 + 0.5 * variant
	var roof := roofs[variant]
	_pad(batch, Vector3.ZERO, Vector2(width + 2.6, 2.7), Meshes.CONCRETE)
	var panel := CREAM if variant == 0 else Meshes.GLASS_LIGHT
	for x: float in [-width * 0.5, width * 0.5]:
		for z: float in [-0.88, 0.88]:
			batch.box(Vector3(x, 1.14, z), Vector3(0.11, 2.28, 0.11), Meshes.STEEL, true)
	batch.box(Vector3(0, 1.25, -0.88), Vector3(width, 1.88, 0.115), panel, true)
	var side_depth := 1.70 if variant < 2 else 0.88
	batch.box(Vector3(-width * 0.5, 1.25, -0.88 + side_depth * 0.5), Vector3(0.115, 1.88, side_depth), panel, true)
	batch.box(Vector3(0, 2.33, 0), Vector3(width + 0.4, 0.19, 2.17), roof, true)
	if variant == 0:
		batch.prism(PackedVector3Array([Vector3(-width * 0.5 - 0.2, 2.42, -1.08), Vector3(-width * 0.5 - 0.2, 2.42, 1.08), Vector3(-width * 0.5 - 0.2, 2.85, 0)]), Vector3.RIGHT * (width + 0.4), roof)
	else:
		batch.top_sign(Vector3(0, 2.45, 0), "BUS STOP", Vector2(width, 0.94))
	batch.box(Vector3(0, 0.52, -0.53), Vector3(width - 0.62, 0.13, 0.37), Color("#997747"), true)
	for x: float in [-1.0, 1.0]:
		batch.box(Vector3(x, 0.23, -0.53), Vector3(0.11, 0.46, 0.28), Meshes.STEEL, true)
	var pole := Vector3(width * 0.5 + 0.88, 0, 0.74)
	batch.box(pole + Vector3.UP * 1.21, Vector3(0.095, 2.42, 0.095), Meshes.STEEL, true)
	batch.box(pole + Vector3.UP * 2.35, Vector3(0.54, 0.54, 0.07), BLUE, true)
	batch.box(pole + Vector3(0, 2.35, 0.042), Vector3(0.39, 0.39, 0.014), WHITE)
	batch.box(pole + Vector3(0, 2.37, 0.054), Vector3(0.27, 0.12, 0.012), Meshes.FRAME)
	for x: float in [-0.083, 0.083]:
		batch.box(pole + Vector3(x, 2.30, 0.054), Vector3(0.054, 0.052, 0.012), Meshes.FRAME)


static func _dealer(batch: Meshes.Batch, variant: int) -> void:
	var width := 20.0 + variant * 4.0
	var roof := BLUE if variant == 0 else Color("#506154")
	_pad(batch, Vector3.ZERO, Vector2(width, 19), Meshes.ASPHALT)
	_block(batch, Vector3(0, 0, -5.8), Vector3(10 + variant * 3.0, 3.45, 5.2), CREAM, roof)
	Meshes.glazing(batch, Vector3(0, 1.49, -3.13), Vector2(8.9, 2.9), 4)
	_door(batch, Vector3(0, 0, -3.0), 1.35, 2.49)
	batch.top_sign(Vector3(0, 3.72, -5.8), "AUTO SALES" if variant == 0 else "USED CARS", Vector2(9.4, 2.1))
	var count := 6 + 2 * variant
	var pitch := 2.65
	for i: int in count + 1:
		var x := (i - count * 0.5) * pitch
		_paint(batch, Vector3(x, 0.015, 6.6), Vector2(0.11, 4.9))
	_paint(batch, Vector3(0, 0.017, 4.15), Vector2(count * pitch, 0.11))
	for i: int in count:
		var x := (i + 0.5 - count * 0.5) * pitch
		batch.spots.append(batch.placement.translated_local(Vector3(x, 0, 6.6)).orthonormalized())
	_fence(batch, Vector3(0, 0, -9.05), width - 0.8, 0.0)
	for x: float in [1.0, -1.0]:
		_fence(batch, Vector3(x * (width * 0.5 - 0.4), 0, -4.85), 8.4, PI * 0.5)


static func _wheel_mark(batch: Meshes.Batch, center: Vector3, radius: float) -> void:
	var original := batch.placement
	batch.box(center + Vector3(0, 0, -0.04), Vector3.ONE * (radius * 2.35), PTM_BLUE)
	var rim := 2.0 * radius * tan(PI / 8.0) * 1.08
	for i: int in 8:
		var angle := float(i) * PI / 4.0
		batch.placement = original * Transform3D(Basis(Vector3.BACK, angle), center)
		batch.box(Vector3(0, radius, 0.03), Vector3(rim, radius * 0.17, 0.08), PTM_YELLOW)
	for i: int in 3:
		batch.placement = original * Transform3D(Basis(Vector3.BACK, float(i) * PI / 3.0 + PI / 6.0), center)
		batch.box(Vector3(0, 0, 0.04), Vector3(radius * 1.9, radius * 0.1, 0.07), PTM_YELLOW)
	batch.placement = original
	batch.box(center + Vector3(0, 0, 0.05), Vector3.ONE * radius * 0.34, PTM_YELLOW)
	for side: float in [-1.0, 1.0]:
		batch.box(center + Vector3(side * radius * 1.46, radius * 0.45, 0.02), Vector3(radius * 0.7, radius * 0.1, 0.06), PTM_YELLOW)
		batch.box(center + Vector3(side * radius * 1.46, radius * 0.2, 0.02), Vector3(radius * 0.52, radius * 0.1, 0.06), PTM_YELLOW)


static func _cone(batch: Meshes.Batch, at: Vector3) -> void:
	batch.cylinder(at, 0.2, 0.55, CONE, 6)


static func _tow_truck(batch: Meshes.Batch, at: Vector3) -> void:
	var dark := Color("#2b3033")
	batch.box(at + Vector3(0, 0.78, 0), Vector3(2.3, 0.5, 6.4), dark, true)
	batch.box(at + Vector3(0, 1.8, -2.2), Vector3(2.3, 1.55, 1.9), PTM_YELLOW, true)
	batch.box(at + Vector3(0, 2.05, -3.17), Vector3(1.9, 0.62, 0.06), Meshes.GLASS)
	batch.box(at + Vector3(0, 2.72, -2.2), Vector3(0.9, 0.16, 0.34), CONE)
	batch.box(at + Vector3(0, 1.1, 1.3), Vector3(2.45, 0.2, 4.1), PTM_YELLOW, true)
	batch.box(at + Vector3(0, 2.1, 0.0), Vector3(0.18, 1.7, 0.18), Meshes.STEEL)
	batch.box(at + Vector3(0, 2.95, 1.1), Vector3(0.14, 0.14, 2.4), Meshes.STEEL)
	batch.box(at + Vector3(0, 2.2, 2.4), Vector3(0.06, 1.7, 0.06), dark)
	for side: float in [-1.0, 1.0]:
		for z: float in [-2.2, 1.0, 2.5]:
			batch.box(at + Vector3(side * 1.15, 0.5, z), Vector3(0.3, 1.0, 1.0), dark)
		batch.box(at + Vector3(side * 1.16, 1.2, 1.3), Vector3(0.06, 0.12, 4.1), PTM_BLUE)


static func _ptm(batch: Meshes.Batch) -> void:
	_pad(batch, Vector3.ZERO, Vector2(28, 24), Meshes.ASPHALT)
	_yard(batch, 27, 23, false)
	_block(batch, Vector3(-6.5, 0, -8), Vector3(13, 6.4, 6), CREAM, PTM_BLUE)
	_windows(batch, Vector3(-6.5, 0, -4.98), 4, 2, Vector2(3.4, 3.2))
	_door(batch, Vector3(-6.5, 0, -4.88), 1.2, 2.45)
	batch.top_sign(Vector3(-6.5, 6.72, -8), "PTM", Vector2(7.5, 2.4))
	batch.box(Vector3(4.5, 2.4, -3), Vector3(0.3, 4.8, 0.3), Meshes.STEEL, true)
	_wheel_mark(batch, Vector3(4.5, 6.0, -3), 1.5)
	batch.box(Vector3(4.5, 4.35, -3), Vector3(3.2, 0.7, 0.2), PTM_BLUE, true)
	batch.sign(Vector3(4.5, 4.35, -2.88), "PTM", Vector2(2.6, 0.55))
	for x: float in [7.6, 12.0]:
		batch.box(Vector3(x, 1.4, -3), Vector3(0.14, 2.8, 0.14), Meshes.STEEL, true)
	batch.box(Vector3(9.8, 2.0, -3), Vector3(4.8, 1.9, 0.14), PTM_BLUE, true)
	var lines: Array[String] = ["Roadside assistance 24h", "Driving school", "Car inspection"]
	for i: int in 3:
		batch.sign(Vector3(9.8, 2.6 - i * 0.58, -2.9), lines[i], Vector2(4.5, 0.5), PTM_YELLOW if i == 0 else Meshes.TEXT)
	_tow_truck(batch, Vector3(9.0, 0, 5.5))
	for i: int in 5:
		_cone(batch, Vector3(-11.5 + 2.8 * i, 0, 1.5))
	_paint(batch, Vector3(-7, 0.015, 8.0), Vector2(5.8, 0.11))
	_paint(batch, Vector3(-7, 0.015, 10.4), Vector2(5.8, 0.11))
	for x: float in [-9.9, -4.1]:
		_paint(batch, Vector3(x, 0.015, 9.2), Vector2(0.11, 2.4))
	for x: float in [-9.9, -4.1]:
		_cone(batch, Vector3(x, 0, 8.0))
	batch.top_sign(Vector3(-7, 0.03, 4.9), "DRIVING SCHOOL", Vector2(7.5, 0.9))
