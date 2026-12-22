class_name PlantBend
extends RefCounted

const CAPACITY := 32
const NEAR_SQ := 190.0 * 190.0

var count := 0
var bounds := Vector4.ZERO
var image := Image.create_empty(CAPACITY, 1, false, Image.FORMAT_RGBAF)
var _texture: ImageTexture
var _previous: Dictionary[int, Vector2] = {}
const SCAN_PERIOD := 0.12
var _scan_t := 0.0
var _ids := PackedInt64Array()
var _actors: Array[Node3D] = []
var _distances: Dictionary[Node3D, float] = {}


func update(player: Player, delta: float) -> void:
	var driven := player.vehicle if is_instance_valid(player.vehicle) else player.riding
	var focus := _xz(driven) if is_instance_valid(driven) else _xz(player)
	count = 0
	bounds = Vector4.ZERO
	_scan_t -= delta
	var scan := _scan_t <= 0.0
	if scan:
		_scan_t = SCAN_PERIOD
		_actors.clear()
		_distances.clear()
	var next: Dictionary[int, Vector2] = {}
	var trails: Array[Vector4] = []
	if is_instance_valid(driven):
		_add_actor(driven, delta, next, trails)
	else:
		_add_actor(player, delta, next, trails)
	if scan:
		for vehicle: Vehicle in Vehicle.all:
			_collect(vehicle, focus)
		for node: Node in player.get_tree().get_nodes_in_group(&"pedestrians"):
			_collect(node as Node3D, focus)
		_actors.sort_custom(_nearer)
		_actors.resize(mini(_actors.size(), CAPACITY + 8))
		_distances.clear()
		_ids.clear()
		for actor: Node3D in _actors:
			_ids.append(actor.get_instance_id())
		_actors.clear()
	for id in _ids:
		if count == CAPACITY:
			break
		var actor := instance_from_id(id) as Node3D
		if actor != null and actor != driven and actor.is_inside_tree():
			_add_actor(actor, delta, next, trails)
	for trail: Vector4 in trails:
		if count == CAPACITY:
			break
		_write(Vector2(trail.x, trail.y), trail.z, trail.w)
	_previous = next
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
	count = 0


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


func _add_actor(actor: Node3D, delta: float, next: Dictionary[int, Vector2], trails: Array[Vector4]) -> void:
	var p := _xz(actor)
	var vehicle := actor as Vehicle
	var radius := 0.95 if vehicle == null else Vector2(vehicle.length, vehicle.width).length() * 0.5 + 0.65
	_write(p, radius, 1.0)
	var id := actor.get_instance_id()
	var previous: Vector2 = _previous.get(id, p)
	var shift := p - previous
	var lag := p - shift.limit_length(radius * 1.5) * exp(-delta * 9.0)
	next[id] = lag if shift.length_squared() < 400.0 else p
	var strength := 0.65 * smoothstep(0.06, radius * 0.65, p.distance_to(next[id]))
	if strength > 0.01:
		trails.append(Vector4(lag.x, lag.y, radius, strength))


func _write(p: Vector2, radius: float, strength: float) -> void:
	var edge := Vector4(p.x - radius, p.y - radius, p.x + radius, p.y + radius)
	if count == 0:
		bounds = edge
	else:
		bounds = Vector4(minf(bounds.x, edge.x), minf(bounds.y, edge.y), maxf(bounds.z, edge.z), maxf(bounds.w, edge.w))
	image.set_pixel(count, 0, Color(p.x, p.y, radius, strength))
	count += 1
