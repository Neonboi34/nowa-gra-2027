class_name SiteBuilder
extends RefCounted

const Pieces := preload("res://scripts/gfx/site_meshes.gd")
const Facilities := preload("res://scripts/world/site_facilities.gd")
const FUEL_BRANDS := [Pieces.BRANDS["fuel"][0][0], Pieces.BRANDS["fuel"][1][0], Pieces.BRANDS["fuel"][2][0], Pieces.BRANDS["fuel"][3][0], Pieces.BRANDS["fuel"][4][0]]
const FUEL_VARIANT_STRIDE := 10
const FUEL_LAYOUTS := 6
const VARIANTS := {
	"fuel": FUEL_LAYOUTS,
	"convenience": 2,
	"discount": 2,
	"supermarket": 2,
	"grocery": 2,
	"kiosk": 3,
	"pharmacy": 2,
	"bakery": 2,
	"liquor": 2,
	"mobile": 2,
	"hairdresser": 2,
	"billboard": 6,
	"wall_billboard": 3,
	"school": 2,
	"hospital": 2,
	"factory": 3,
	"farm": 2,
	"monument": 4,
	"castle_wall": 2,
	"castle_tower": 2,
	"castle_gate": 2,
	"castle_keep": 2,
	"bus_stop": 3,
	"car_dealer": 2,
	"ptm": 1,
}
const FRONTS := ["convenience", "grocery", "kiosk", "pharmacy", "bakery", "liquor", "mobile", "hairdresser", "supermarket", "discount"]
const FACILITY_SIGNS := {
	"school": ["SCHOOL", "SCHOOL"], "hospital": ["HOSPITAL", "HOSPITAL"],
	"factory": ["SAWMILL", "DAIRY", "WORKS"], "farm": ["STATE FARM", "FARM"],
	"car_dealer": ["AUTO SALES", "USED CARS"], "ptm": ["PTM"],
}


@warning_ignore("integer_division")
static func fuel_brand(variant: int) -> String:
	if not _supported("fuel", variant):
		return ""
	return FUEL_BRANDS[variant / FUEL_VARIANT_STRIDE]


static func fuel_variant(brand: String, layout: int) -> int:
	var index := FUEL_BRANDS.find(brand)
	if index < 0 or layout < 0 or layout >= FUEL_LAYOUTS:
		return -1
	return index * FUEL_VARIANT_STRIDE + layout


static func build(records: Array, seed: int = 0, elevations: PackedFloat64Array = PackedFloat64Array(),
		scales: Array = [], wall_records: Array = []) -> Dictionary:
	var batch := Pieces.Batch.new()
	for i: int in records.size():
		if not records[i] is Array:
			continue
		var record: Array = records[i]
		if record.size() != 5 or not record[3] is String:
			continue
		if not (_number(record[0]) and _number(record[1]) and _number(record[2]) and _number(record[4])):
			continue
		var kind: String = record[3]
		var variant := int(record[4])
		var elevation := elevations[i] if i < elevations.size() else 0.0
		if float(variant) != float(record[4]) or not _supported(kind, variant) or not is_finite(elevation):
			continue
		var scale := float(scales[i]) if i < scales.size() and _number(scales[i]) else 1.0
		if scale <= 0.0:
			continue
		var basis := Basis(Vector3.UP, float(record[2])) * Basis.from_scale(Vector3(scale, 1, scale))
		batch.placement = Transform3D(basis, Vector3(record[0], elevation, record[1]))
		match kind:
			"fuel":
				_fuel(batch, variant, seed)
			"convenience":
				if variant == 0:
					_shop(batch, Vector3.ZERO, Vector3(8.0, 3.2, 5.0), kind, seed)
				else:
					Pieces.storefront(batch, 6.0, 3.2, _brand(kind), 1)
			"discount":
				_discount(batch, variant, seed)
			"supermarket":
				if variant == 0:
					_supermarket(batch, seed)
				else:
					Pieces.storefront(batch, 9.0, 3.2, _brand(kind), variant)
			"kiosk":
				if variant == 2:
					_shop(batch, Vector3.ZERO, Vector3(3.2, 2.55, 2.5), kind, seed)
				else:
					Pieces.storefront(batch, 6.0, 3.2, _brand(kind), variant)
			"billboard":
				_roadside(batch, variant)
			"wall_billboard":
				_wall_ad(batch, 10.0, 6.0, variant)
			"school", "hospital", "factory", "farm", "monument", "castle_wall", "castle_tower", "castle_gate", "castle_keep", "bus_stop", "car_dealer", "ptm":
				Facilities.build(batch, kind, variant)
			_:
				Pieces.storefront(batch, 6.0, 3.2, _brand(kind), variant)
	for wall: Array in wall_records:
		_add_wall(batch, wall[0], wall[1], wall[2], wall[3], wall[4])
	return batch.finish()


static func shopfront(start: Vector3, end: Vector3, height: float, kind: String, variant: int) -> Dictionary:
	var batch := Pieces.Batch.new()
	if kind in FRONTS:
		_add_wall(batch, start, end, height, kind, variant)
	return batch.finish()


static func _add_wall(batch: Pieces.Batch, start: Vector3, end: Vector3, height: float, kind: String, variant: int) -> void:
	var frame := _wall_frame(start, end, height)
	if frame.x < 2.0 or frame.y < 1.8 or not _supported(kind, variant):
		return
	batch.placement = _wall_transform(start, end)
	if kind == "wall_billboard":
		_wall_ad(batch, frame.x, frame.y, variant)
	elif kind in FRONTS and not (kind == "kiosk" and variant == 2) and not (kind == "supermarket" and variant == 0):
		Pieces.storefront(batch, minf(frame.x - 0.1, 9.0), minf(frame.y, 3.2), _brand(kind), variant)
	elif kind == "fuel" or FACILITY_SIGNS.has(kind):
		var caption: String = fuel_brand(variant) if kind == "fuel" else FACILITY_SIGNS[kind][variant]
		var width := minf(6.5, frame.x - 0.25)
		var center := Vector3(0, minf(frame.y - 0.45, 3.15), 0.12)
		batch.box(center, Vector3(width, 0.8, 0.12), Pieces.FRAME)
		batch.sign(center + Vector3.BACK * 0.07, caption, Vector2(width - 0.2, 0.62))


static func wall_billboard(start: Vector3, end: Vector3, height: float, variant: int) -> Dictionary:
	var batch := Pieces.Batch.new()
	_add_wall(batch, start, end, height, "wall_billboard", variant)
	return batch.finish()


static func prepare_mesh(built: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key: String in ["walls", "details", "leds"]:
		var arrays: Array = built[key]
		if not arrays.is_empty():
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func apply(parent: Node3D, built: Dictionary) -> Node3D:
	var site := Node3D.new()
	site.name = "CommercialSites"
	var mesh: ArrayMesh = built.get("mesh")
	if mesh == null:
		mesh = prepare_mesh(built)
	var has_walls: bool = not built["walls"].is_empty()
	if has_walls:
		mesh.surface_set_material(0, Mats.walls())
	if not built["details"].is_empty():
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.roughness = 0.88
		mesh.surface_set_material(int(has_walls), material)
	if not built["leds"].is_empty():
		var shader_material := ShaderMaterial.new()
		shader_material.shader = load("res://shaders/led_cross.gdshader")
		mesh.surface_set_material(mesh.get_surface_count() - 1, shader_material)
	if mesh.get_surface_count() > 0:
		var model := MeshInstance3D.new()
		model.mesh = mesh
		site.add_child(model)
	var colliders: Array = built["colliders"]
	if not colliders.is_empty():
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		for record: Dictionary in colliders:
			var collision := CollisionShape3D.new()
			if record.has("points"):
				var shape := ConvexPolygonShape3D.new()
				shape.points = record["points"]
				collision.shape = shape
			else:
				var shape := BoxShape3D.new()
				shape.size = record["size"]
				collision.shape = shape
			collision.transform = record["transform"]
			body.add_child(collision)
		site.add_child(body)
	for sign: Dictionary in built["signs"]:
		var label := Pieces.label(sign)
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		site.add_child(label)
	parent.add_child(site)
	return site


static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


@warning_ignore("integer_division")
static func _supported(kind: String, variant: int) -> bool:
	if kind == "fuel":
		return variant >= 0 and variant / FUEL_VARIANT_STRIDE < FUEL_BRANDS.size() and variant % FUEL_VARIANT_STRIDE < FUEL_LAYOUTS
	return variant >= 0 and variant < int(VARIANTS.get(kind, 0))


static func _brand(kind: String, fuel_index: int = 0) -> Dictionary:
	var data: Array = Pieces.BRANDS["fuel"][fuel_index] if kind == "fuel" else Pieces.BRANDS[kind]
	return {"name": data[0], "primary": data[1], "accent": data[2], "copy": data[3], "cross": kind == "pharmacy", "mark": data[4] if data.size() > 4 else []}


static func _wall_frame(start: Vector3, end: Vector3, height: float) -> Vector2:
	if not (start.is_finite() and end.is_finite() and is_finite(height)):
		return Vector2.ZERO
	var delta := end - start
	return Vector2(Vector2(delta.x, delta.z).length(), height - absf(delta.y))


static func _wall_transform(start: Vector3, end: Vector3) -> Transform3D:
	var right := Vector3(end.x - start.x, 0, end.z - start.z).normalized()
	var middle := start.lerp(end, 0.5)
	middle.y = maxf(start.y, end.y)
	return Transform3D(Basis(right, Vector3.UP, right.cross(Vector3.UP)), middle)


static func _shell_color(seed: int, kind: String) -> Color:
	var tint := float(posmod(hash([seed, kind]), 17)) * 0.006 - 0.048
	return Pieces.PLASTER.lerp(Color.WHITE if tint >= 0.0 else Color.BLACK, absf(tint))


static func _shop(batch: Pieces.Batch, at: Vector3, size: Vector3, kind: String, seed: int, fuel_index: int = 0) -> void:
	batch.box(at + Vector3.UP * size.y * 0.5, size, _shell_color(seed, kind), true, true)
	var brand := _brand(kind, fuel_index)
	var mark: Array = brand["mark"]
	var roof: Color = brand["primary"] if not mark.is_empty() else Pieces.ROOF
	batch.box(at + Vector3.UP * (size.y + 0.10), Vector3(size.x + 0.2, 0.2, size.z + 0.2), roof, true)
	if kind == "convenience":
		Pieces.roof_mark(batch, at + Vector3(-2.28, size.y + 0.21, 0), mark)
		batch.top_sign(at + Vector3(1.13, size.y + 0.22, 0), brand["name"], Vector2(4.0, 1.3))
	elif kind == "supermarket":
		Pieces.roof_mark(batch, at + Vector3(-3.85, size.y + 0.21, 0), mark)
		batch.top_sign(at + Vector3(1.85, size.y + 0.22, 0), brand["name"], Vector2(7.0, 2.3))
	var original := batch.placement
	batch.placement = original.translated_local(at + Vector3.BACK * size.z * 0.5)
	if kind == "fuel":
		var copy: Array = brand["copy"]
		brand["copy"] = copy.slice(4, 6)
	Pieces.storefront(batch, size.x, size.y, brand, 0)
	batch.placement = original


static func _supermarket(batch: Pieces.Batch, seed: int) -> void:
	batch.box(Vector3(0, -0.07, 0), Vector3(17, 0.14, 20), Pieces.ASPHALT)
	_shop(batch, Vector3(0, 0, -5.2), Vector3(13.5, 3.75, 7.6), "supermarket", seed)
	_parking(batch, 5, 2.65, 7.35, 4.7)


@warning_ignore("integer_division")
static func _fuel(batch: Pieces.Batch, variant: int, seed: int) -> void:
	var brand_index := variant / FUEL_VARIANT_STRIDE
	var layout := variant % FUEL_VARIANT_STRIDE
	var brand := _brand("fuel", brand_index)
	var primary: Color = brand["primary"]
	var accent: Color = brand["accent"]
	var copy: Array = brand["copy"]
	var pumps := 2 + layout % 3
	var wash := layout >= 3
	var canopy_width := 2.9 * float(pumps) + 1.2
	var pad_width := 24.0 if wash else 18.0
	batch.box(Vector3(0, -0.07, 0), Vector3(pad_width, 0.14, 19.0), Pieces.ASPHALT)
	_shop(batch, Vector3(-2.0, 0, -5.7), Vector3(8.4, 3.25, 4.8), "fuel", seed, brand_index)
	batch.box(Vector3(0, 3.64, 2.0), Vector3(canopy_width, 0.42, 4.8), primary, true)
	Pieces.roof_mark(batch, Vector3(-canopy_width * 0.29, 3.86, 2.0), brand["mark"])
	batch.top_sign(Vector3(canopy_width * 0.19, 3.87, 2.0), brand["name"], Vector2(canopy_width * 0.55, 1.25))
	batch.box(Vector3(0, 3.43, 2.0), Vector3(canopy_width + 0.04, 0.09, 4.84), accent)
	batch.sign(Vector3(0, 3.65, 4.416), brand["name"], Vector2(canopy_width * 0.73, 0.29))
	for i: int in pumps:
		var x := (float(i) - float(pumps - 1) * 0.5) * 2.9
		batch.box(Vector3(x, 0.08, 2.0), Vector3(0.94, 0.16, 2.15), Pieces.CONCRETE, true)
		batch.box(Vector3(x, 1.795, 1.39), Vector3(0.26, 3.27, 0.26), Pieces.STEEL, true)
		batch.box(Vector3(x, 0.81, 2.3), Vector3(0.67, 1.3, 0.46), primary, true)
		batch.box(Vector3(x, 1.06, 2.542), Vector3(0.50, 0.36, 0.03), Pieces.FRAME)
		batch.box(Vector3(x, 1.12, 2.562), Vector3(0.28, 0.11, 0.015), accent)
		batch.box(Vector3(x + 0.35, 0.77, 2.38), Vector3(0.08, 0.51, 0.09), Pieces.FRAME)
	_pylon(batch, Vector3(-7.3, 0, 7.0), brand, copy.slice(0, 2))
	batch.box(Vector3(4.0, 0.6, -3.1), Vector3(0.51, 1.2, 0.36), primary, true)
	batch.box(Vector3(4.0, 1.04, -2.91), Vector3(0.45, 0.24, 0.035), Pieces.FRAME)
	batch.sign(Vector3(4.0, 1.04, -2.89), copy[2], Vector2(0.40, 0.17), accent)
	if wash:
		_wash(batch, brand, seed)


static func _wash(batch: Pieces.Batch, brand: Dictionary, seed: int) -> void:
	var shell := _shell_color(seed, "fuel")
	var copy: Array = brand["copy"]
	for x: float in [6.8, 10.5]:
		batch.box(Vector3(x, 1.5, -5.5), Vector3(0.25, 3.0, 4.4), shell, true, true)
	batch.box(Vector3(8.65, 1.5, -7.58), Vector3(3.45, 3.0, 0.24), shell, true, true)
	batch.box(Vector3(8.65, 3.02, -5.5), Vector3(4.2, 0.44, 4.6), brand["primary"], true)
	batch.box(Vector3(8.65, 0.03, -5.5), Vector3(3.45, 0.06, 4.4), Pieces.CONCRETE)
	batch.sign(Vector3(8.65, 3.02, -3.18), copy[3], Vector2(3.6, 0.31))


static func _pylon(batch: Pieces.Batch, at: Vector3, brand: Dictionary, lines: Array) -> void:
	batch.box(at + Vector3.UP * 1.95, Vector3(1.38, 3.9, 0.38), brand["primary"], true)
	batch.box(at + Vector3(0, 3.32, 0.20), Vector3(1.33, 0.62, 0.055), brand["accent"])
	batch.sign(at + Vector3(0, 3.32, 0.232), brand["name"], Vector2(1.25, 0.46), Pieces.FRAME)
	for i: int in lines.size():
		var y := 2.65 - float(i) * 0.36
		batch.box(at + Vector3(0, y, 0.202), Vector3(1.21, 0.29, 0.035), Pieces.FRAME)
		batch.sign(at + Vector3(0, y, 0.223), lines[i], Vector2(1.13, 0.24))


static func _discount(batch: Pieces.Batch, variant: int, seed: int) -> void:
	var brand := _brand("discount")
	var primary: Color = brand["primary"]
	var accent: Color = brand["accent"]
	var copy: Array = brand["copy"]
	var width := 18.0 + 4.0 * float(variant)
	var depth := 21.0 + 4.0 * float(variant)
	var hall_z := -depth * 0.5 + 6.0
	var front := hall_z + 4.8
	batch.box(Vector3(0, -0.07, 0), Vector3(width + 4.0, 0.14, depth), Pieces.ASPHALT)
	batch.box(Vector3(0, 2.14, hall_z), Vector3(width, 4.28, 9.6), _shell_color(seed, "discount"), true, true)
	var mark: Array = brand["mark"]
	batch.box(Vector3(0, 4.28, hall_z), Vector3(width + 0.16, 0.18, 9.76), mark[1], true)
	Pieces.roof_mark(batch, Vector3(-4.45, 4.38, hall_z), mark)
	batch.top_sign(Vector3(2.12, 4.39, hall_z), brand["name"], Vector2(8.0, 2.5))
	batch.box(Vector3(0, 3.58, front + 0.09), Vector3(width, 0.83, 0.18), primary)
	batch.box(Vector3(0, 3.17, front + 0.11), Vector3(width, 0.12, 0.23), accent)
	batch.sign(Vector3(0, 3.59, front + 0.195), brand["name"], Vector2(6.0, 0.59))
	for i: int in 3:
		batch.box(Vector3(-2.28 + 0.25 * float(i), 3.58, front + 0.196), Vector3(0.16, 0.19 + 0.09 * float(i), 0.035), accent)
	var corner := width * 0.5
	Pieces.glazing(batch, Vector3(corner - 2.15, 1.51, front + 0.06), Vector2(4.3, 3.02), 3)
	var original := batch.placement
	batch.placement = original * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(corner + 0.06, 0, front - 1.25))
	Pieces.glazing(batch, Vector3(0, 1.51, 0), Vector2(2.5, 3.02), 2)
	batch.placement = original
	var bays := 7 + 2 * variant
	var parking_z := depth * 0.5 - 2.35
	_parking(batch, bays, 2.42, parking_z, 4.15)
	var shelter := Vector3(-corner + 1.6, 0, front + 1.9)
	for x: float in [-1.12, 1.12]:
		for z: float in [-0.73, 0.73]:
			batch.box(shelter + Vector3(x, 1.05, z), Vector3(0.12, 2.1, 0.12), Pieces.STEEL, true)
		batch.box(shelter + Vector3(x, 0.70, 0), Vector3(0.09, 0.11, 1.46), Pieces.STEEL)
	batch.box(shelter + Vector3(0, 2.15, 0), Vector3(2.55, 0.17, 1.75), primary, true)
	batch.sign(shelter + Vector3(0, 2.15, 0.884), copy[1], Vector2(2.0, 0.13))
	_pylon(batch, Vector3(corner + 1.07, 0, parking_z - 1.1), brand, [copy[0]])


static func _parking(batch: Pieces.Batch, bays: int, pitch: float, z: float, length: float) -> void:
	for i: int in bays + 1:
		var x := (float(i) - float(bays) * 0.5) * pitch
		batch.box(Vector3(x, 0.013, z), Vector3(0.085, 0.015, length), Pieces.MARKING)
	batch.box(Vector3(0, 0.015, z - (length - 0.07) * 0.5), Vector3(float(bays) * pitch, 0.015, 0.085), Pieces.MARKING)


static func _roadside(batch: Pieces.Batch, variant: int) -> void:
	var pole_positions: Array = [0.0] if variant < 3 else [-1.96, 1.96]
	for x: float in pole_positions:
		batch.box(Vector3(x, 1.16, 0), Vector3(0.23, 2.32, 0.25), Pieces.STEEL, true)
		batch.box(Vector3(x, 0.08, 0), Vector3(0.54, 0.16, 0.54), Pieces.CONCRETE, true)
	Pieces.billboard(batch, 6.0, 3.0, Vector3(0, 3.6, 0), Pieces.BRANDS["ads"][variant % 3])


static func _wall_ad(batch: Pieces.Batch, width: float, height: float, variant: int) -> void:
	var face_height := minf(4.0, height * 0.67)
	var face_width := minf(9.0, minf(width - 0.2, face_height * 2.25))
	var center := Vector3(0, height - 0.2 - face_height * 0.5, 0.12)
	Pieces.billboard(batch, face_width, face_height, center, Pieces.BRANDS["ads"][variant])
