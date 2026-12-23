class_name PlantBend
extends RefCounted

const CAPACITY := 32
const NEAR_SQ := 190.0 * 190.0
const SCAN_PERIOD := 0.12

var count := 0
var bounds := Vector4.ZERO
var image := Image.create_empty(CAPACITY, 1, false, Image.FORMAT_RGBAF)
var _texture: ImageTexture
var _previous: Dictionary[int, Vector2] = {}
var _scan_t := 0.0
var _since := 0.0
var _rested := true
var _lead_id := 0
var _lead_last := Vector2.INF
var _crowd_count := 1
var _crowd_bounds := Vector4.ZERO
var _ids := PackedInt64Array()
var _radii := PackedFloat32Array()
var _actors: Array[Node3D] = []
var _distances: Dictionary[Node3D, float] = {}


func update(player: Player, delta: float) -> void:
	var driven := player.vehicle if is_instance_valid(player.vehicle) else player.riding
	var lead: Node3D = driven if is_instance_valid(driven) else player
	var lead_id := lead.get_instance_id()
	var at := _xz(lead)
	_scan_t -= delta
	_since += delta
	var scan := _scan_t <= 0.0
	if scan:
		_scan_t = SCAN_PERIOD
		_scan(player, at)
	if lead_id != _lead_id:
		_lead_id = lead_id
		_lead_last = _previous.get(lead_id, at)
		_rested = true
	if scan or _rested:
		_crowd(lead, _since)
		_since = 0.0
		_rested = false
	else:
		_rested = true
	count = 0
	bounds = _crowd_bounds
	var radius := _radius(lead)
	_write(at, radius, 1.0)
	count = _crowd_count
	var shift := at - _lead_last
	var lag := at - shift.limit_length(radius * 1.5) * exp(-delta * 9.0)
	_lead_last = lag if shift.length_squared() < 400.0 else at
	var strength := 0.65 * smoothstep(0.06, radius * 0.65, at.distance_to(_lead_last))
	if strength > 0.01:
		count = mini(count, CAPACITY - 1)
		_write(lag, radius, strength)
	if _texture == null:
		_texture = ImageTexture.create_from_image(image)
		RenderingServer.global_shader_parameter_set(&"plant_discs", _texture)
	else:
		_texture.update(image)
	RenderingServer.global_shader_parameter_set(&"plant_disc_count", count)
	RenderingServer.global_shader_parameter_set(&"plant_disc_bounds", bounds)


func clear() -> void:
	RenderingServer.global_shader_parameter_set(&"plant_disc_count", 0)
	RenderingServer.global_shader_parameter_set(&"plant_discs", null)
	_previous.clear()
	_texture = null
	_lead_id = 0
	count = 0


func _scan(player: Player, focus: Vector2) -> void:
	_actors.clear()
	_distances.clear()
	for vehicle: Vehicle in Vehicle.all:
		_collect(vehicle, focus)
	for node: Node in player.get_tree().get_nodes_in_group(&"pedestrians"):
		_collect(node as Node3D, focus)
	_actors.sort_custom(_nearer)
	_ids.clear()
	_radii.clear()
	for i in mini(_actors.size(), CAPACITY + 8):
		_ids.append(_actors[i].get_instance_id())
		_radii.append(_radius(_actors[i]))
	_distances.clear()
	_actors.clear()


func _crowd(lead: Node3D, delta: float) -> void:
	count = 1
	bounds = Vector4(INF, INF, -INF, -INF)
	var next: Dictionary[int, Vector2] = {}
	var trails: Array[Vector4] = []
	var keep := exp(-delta * 9.0)
	for i in _ids.size():
		if count == CAPACITY:
			break
		var id := _ids[i]
		var actor := instance_from_id(id) as Node3D
		if actor == null or actor == lead or not actor.is_inside_tree():
			continue
		var p := _xz(actor)
		var radius := _radii[i]
		_write(p, radius, 1.0)
		var shift: Vector2 = p - _previous.get(id, p)
		var gap := shift.length_squared()
		if gap < 0.001 or gap >= 400.0:
			next[id] = p
			continue
		var lag := p - shift.limit_length(radius * 1.5) * keep
		next[id] = lag
		var strength := 0.65 * smoothstep(0.06, radius * 0.65, p.distance_to(lag))
		if strength > 0.01:
			trails.append(Vector4(lag.x, lag.y, radius, strength))
	for trail: Vector4 in trails:
		if count == CAPACITY:
			break
		_write(Vector2(trail.x, trail.y), trail.z, trail.w)
	_previous = next
	_crowd_count = count
	_crowd_bounds = bounds


func _nearer(a: Node3D, b: Node3D) -> bool:
	return _distances[a] < _distances[b]


func _collect(actor: Node3D, focus: Vector2) -> void:
	if actor == null or actor.is_queued_for_deletion() or not actor.is_visible_in_tree():
		return
	var distance := focus.distance_squared_to(_xz(actor))
	if distance <= NEAR_SQ:
		_actors.append(actor)
		_distances[actor] = distance


static func _xz(actor: Node3D) -> Vector2:
	var p := actor.global_position
	return Vector2(p.x, p.z)


static func _radius(actor: Node3D) -> float:
	var vehicle := actor as Vehicle
	return 0.95 if vehicle == null else Vector2(vehicle.length, vehicle.width).length() * 0.5 + 0.65


func _write(p: Vector2, radius: float, strength: float) -> void:
	bounds = Vector4(minf(bounds.x, p.x - radius), minf(bounds.y, p.y - radius), maxf(bounds.z, p.x + radius), maxf(bounds.w, p.y + radius))
	image.set_pixel(count, 0, Color(p.x, p.y, radius, strength))
	count += 1
