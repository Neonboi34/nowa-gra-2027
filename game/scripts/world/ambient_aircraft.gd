class_name AmbientAircraft
extends Node3D

enum Kind { PLANE, DUSTER, HELI }

const RATE := 22050.0
const SOUND_C := 340.0
const HIDE_MARGIN := 8.0
const SQRT2 := 1.4142
const ROOF_MARGIN := 9.0

var kind := Kind.PLANE
var heading := 0.0
var air_speed := 45.0
var agl := 150.0
var age := 0.0
var done := false
var camera: Camera3D
var listener: Node3D
var ground_vel := Vector3.ZERO
var bank := 0.0
var phase := 0.0
var turn_amp := 0.07
var silent := false
var orbit_r := 0.0
var orbit_dir := 1.0
var orbit_time := 0.0

var _root: Node3D
var _rotor: Node3D
var _tail: Node3D
var _prop: Node3D
var _shadow: MeshInstance3D
var _audio: AudioStreamPlayer
var _pb: AudioStreamGeneratorPlayback
var _ph1 := 0.0
var _ph2 := 0.0
var _lp := 0.0
var _lp2 := 0.0
var _gain := 0.0
var _rng := RandomNumberGenerator.new()
var _turn := 0.0
var _ready_done := false
var _cur_agl := 0.0
var _ph_blade := 0.0
var _orbiting := false
var _orbit_end := 0.0
var _roof_y := -INF
var _roof_cd := 0.0
var _ray := PhysicsRayQueryParameters3D.new()


func start(k: Kind, at: Vector3, head: float, speed: float, height: float, cam: Camera3D, lis: Node3D) -> void:
	kind = k
	heading = head
	air_speed = speed
	agl = height
	camera = cam
	listener = lis
	phase = randf() * TAU
	_rng.randomize()
	position = at
	_cur_agl = height
	_build()
	_ready_done = true


func _build() -> void:
	_root = Node3D.new()
	add_child(_root)
	var mat := AircraftMesh.material()
	_shadow = MeshInstance3D.new()
	_shadow.material_override = AircraftMesh.shadow_material()
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.top_level = true
	if kind == Kind.HELI:
		var parts := AircraftMesh.heli_parts({"body": Color(0.8, 0.82, 0.84), "accent": Color(0.2, 0.32, 0.55)})
		var hull := MeshInstance3D.new()
		hull.mesh = parts["hull"]
		hull.material_override = mat
		_root.add_child(hull)
		_rotor = Node3D.new()
		_rotor.position = Vector3(0.0, 2.3 * AircraftMesh.HELI_S, 0.0)
		_root.add_child(_rotor)
		var rm := MeshInstance3D.new()
		rm.mesh = parts["rotor"]
		rm.material_override = mat
		_rotor.add_child(rm)
		var disc := MeshInstance3D.new()
		disc.mesh = AircraftMesh.disc_mesh(2.9 * AircraftMesh.HELI_S, 24)
		disc.rotation_degrees = Vector3(90, 0, 0)
		disc.material_override = AircraftMesh.disc_material(0.12)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rotor.add_child(disc)
		_tail = Node3D.new()
		_tail.position = Vector3(0.0, 1.78 * AircraftMesh.HELI_S, 5.0 * AircraftMesh.HELI_S)
		_root.add_child(_tail)
		var tm := MeshInstance3D.new()
		tm.mesh = parts["tail"]
		tm.material_override = mat
		_tail.add_child(tm)
		_shadow.visible = false
	else:
		var duster := kind == Kind.DUSTER
		var style := {"body": Color(0.93, 0.8, 0.2), "accent": Color(0.15, 0.4, 0.2), "duster": true} if duster else {
			"body": Color(0.92, 0.91, 0.86), "accent": [Color(0.15, 0.3, 0.7), Color(0.78, 0.14, 0.1), Color(0.1, 0.5, 0.35)][_rng.randi() % 3], "duster": false}
		var parts := AircraftMesh.plane_parts(style)
		for key in ["hull", "elevator", "rudder", "aileron"]:
			var mi := MeshInstance3D.new()
			mi.mesh = parts[key]
			mi.material_override = mat
			if key == "elevator":
				mi.position = AircraftMesh.P(0.0, 1.39, 4.65)
			elif key == "rudder":
				mi.position = AircraftMesh.P(0.0, 1.3, 4.85)
			elif key == "aileron":
				mi.position = AircraftMesh.P(-4.05, 2.2, 0.2)
				var mi2 := MeshInstance3D.new()
				mi2.mesh = parts[key]
				mi2.material_override = mat
				mi2.position = AircraftMesh.P(4.05, 2.2, 0.2)
				_root.add_child(mi2)
			_root.add_child(mi)
		_prop = Node3D.new()
		_prop.position = AircraftMesh.P(0.0, AircraftMesh.PROP_Y, AircraftMesh.PROP_Z)
		_root.add_child(_prop)
		var bm := MeshInstance3D.new()
		bm.mesh = parts["blades"]
		bm.material_override = mat
		_prop.add_child(bm)
		var disc2 := MeshInstance3D.new()
		disc2.mesh = AircraftMesh.disc_mesh(AircraftMesh.PROP_R * AircraftMesh.S)
		disc2.material_override = AircraftMesh.disc_material(0.2)
		disc2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_prop.add_child(disc2)
		_shadow.mesh = AircraftMesh.plane_shadow()
	add_child(_shadow)
	if DisplayServer.get_name() != "headless" and not silent:
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = RATE
		gen.buffer_length = 0.12
		_audio = AudioStreamPlayer.new()
		_audio.stream = gen
		_audio.volume_db = -80.0
		add_child(_audio)
		_audio.play()
		_pb = _audio.get_stream_playback() as AudioStreamGeneratorPlayback


func forward_dir() -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))


func _process(delta: float) -> void:
	if not _ready_done or done:
		return
	step(delta)


func step(delta: float) -> void:
	age += delta
	var spd_turn := 0.5 if kind == Kind.HELI else 1.0
	var target_turn := sin(age * 0.19 + phase) * turn_amp * spd_turn
	if kind == Kind.HELI and orbit_r > 0.0 and listener != null and is_instance_valid(listener):
		target_turn = _orbit_turn(target_turn, delta)
	_turn = lerpf(_turn, target_turn, 1.0 - exp(-1.5 * delta))
	heading += _turn * delta
	var fwd := forward_dir()
	var wind := WindField.velocity_at(position)
	var wv := Vector3(wind.x, 0.0, wind.z) * 0.9
	ground_vel = fwd * air_speed + wv
	position += ground_vel * delta
	var want := agl + (6.0 * sin(age * 0.33 + phase) if kind != Kind.DUSTER else 2.0 * sin(age * 0.9 + phase))
	_cur_agl = lerpf(_cur_agl, want, 1.0 - exp(-1.2 * delta))
	var gy := Terrain.height(position.x, position.z)
	var floor_y := gy + _cur_agl
	if kind != Kind.PLANE:
		_roof_cd -= delta
		if _roof_cd <= 0.0:
			_roof_cd = 0.12
			_roof_y = _roof_ahead()
		floor_y = maxf(floor_y, _roof_y + ROOF_MARGIN)
	position.y = lerpf(position.y, floor_y, 1.0 - exp(-2.5 * delta)) if age > 0.5 else floor_y
	if kind != Kind.PLANE:
		position.y = maxf(position.y, _roof_y + ROOF_MARGIN * 0.5)
	var bank_goal := clampf(_turn * air_speed / 9.81, -0.6, 0.6)
	bank = lerpf(bank, bank_goal, 1.0 - exp(-2.0 * delta))
	var pitch := 0.05 if kind == Kind.HELI else 0.0
	_root.rotation = Vector3(pitch, heading, -bank)
	_shadow.global_position = Vector3(position.x, gy + 0.14, position.z)
	_shadow.global_rotation = Vector3(0.0, heading, 0.0)
	_shadow.transparency = clampf((position.y - gy) / 600.0, 0.0, 0.65)
	if _rotor:
		_rotor.rotation.y += 38.0 * delta
	if _tail:
		_tail.rotation.x += 60.0 * delta
	if _prop:
		_prop.rotation.z += 70.0 * delta
	if camera != null and is_instance_valid(camera):
		_root.visible = camera.global_position.y > position.y + (-3.0 if kind == Kind.HELI else HIDE_MARGIN)
	_sound(delta)


func _roof_ahead() -> float:
	if not is_inside_tree():
		return -INF
	var space := get_world_3d().direct_space_state
	var best := -INF
	var flat := Vector3(ground_vel.x, 0.0, ground_vel.z)
	_ray.collision_mask = 1
	for t in [0.0, 1.2, 2.4, 3.6]:
		var p := position + flat * float(t)
		_ray.from = Vector3(p.x, position.y + 80.0, p.z)
		_ray.to = Vector3(p.x, Terrain.height(p.x, p.z) - 0.1, p.z)
		var hit := space.intersect_ray(_ray)
		if not hit.is_empty():
			best = maxf(best, (hit["position"] as Vector3).y)
	return best


func _orbit_turn(default_turn: float, delta: float) -> float:
	var c := Vector2(listener.global_position.x, listener.global_position.z)
	var off := Vector2(position.x, position.z) - c
	var d := off.length()
	if not _orbiting:
		if d > orbit_r * 2.2 or age < 4.0:
			var approach := atan2(off.x, off.y)
			return clampf(angle_difference(heading, approach), -0.25, 0.25)
		_orbiting = true
		_orbit_end = age + orbit_time
	if age > _orbit_end:
		orbit_r = 0.0
		return default_turn
	air_speed = move_toward(air_speed, 19.0, 4.0 * delta)
	var radial := off / maxf(d, 0.1)
	var tangent := Vector2(-radial.y, radial.x) * orbit_dir
	var want_dir := (tangent - radial * clampf((d - orbit_r) / orbit_r, -1.0, 1.0) * 0.9).normalized()
	var want := atan2(-want_dir.x, -want_dir.y)
	var cap := air_speed / maxf(orbit_r, 10.0) * 1.4
	return clampf(wrapf(want - heading, -PI, PI) * 2.0, -cap, cap)


func distance_to_listener() -> float:
	if listener == null or not is_instance_valid(listener):
		return 1e9
	return position.distance_to(listener.global_position)


func _sound(delta: float) -> void:
	if _pb == null:
		return
	var d := distance_to_listener()
	var to_l := (listener.global_position - position)
	var dir := to_l.normalized() if to_l.length() > 0.1 else Vector3.UP
	var approach := ground_vel.dot(dir)
	var dopp := clampf(SOUND_C / (SOUND_C - approach), 0.8, 1.25)
	var reach := 1300.0 if kind == Kind.HELI else 1000.0
	var g := pow(clampf(1.0 - d / reach, 0.0, 1.0), 2.0) * (0.75 if kind == Kind.HELI else 0.55)
	_gain = lerpf(_gain, g, 1.0 - exp(-4.0 * delta))
	_audio.volume_db = linear_to_db(maxf(_gain, 0.0001))
	if _gain < 0.002 and g < 0.002:
		return
	var cutoff := lerpf(0.5, 0.06, clampf(d / reach, 0.0, 1.0))
	var frames := _pb.get_frames_available()
	var pan_l := 1.0
	var pan_r := 1.0
	var flat := Vector2(-to_l.x, -to_l.z)
	var ref: Node3D = camera if camera != null and is_instance_valid(camera) else listener
	var right := Vector2(ref.global_basis.x.x, ref.global_basis.x.z)
	if flat.length() > 1.0 and right.length() > 0.01:
		var pan := clampf(flat.normalized().dot(right.normalized()), -1.0, 1.0) * 0.85
		var ang := (pan + 1.0) * PI * 0.25
		pan_l = cos(ang) * SQRT2
		pan_r = sin(ang) * SQRT2
	var heli := kind == Kind.HELI
	var f0 := 21.0 if heli else (92.0 if kind == Kind.PLANE else 74.0)
	f0 *= dopp
	var out := PackedVector2Array()
	out.resize(frames)
	for i in frames:
		_ph1 = fmod(_ph1 + f0 / RATE, 1.0)
		_ph2 = fmod(_ph2 + f0 * 2.0 / RATE, 1.0)
		var n := _rng.randf() * 2.0 - 1.0
		var raw := 0.0
		if heli:
			var slap := pow(maxf(sin(_ph1 * TAU), 0.0), 3.0)
			raw = slap * (0.7 + 0.5 * n) + sin(_ph2 * TAU) * 0.2 + n * 0.18 + sin(_ph_blade * TAU) * 0.05
			_ph_blade = fmod(_ph_blade + 880.0 * dopp / RATE, 1.0)
		else:
			raw = sin(_ph1 * TAU) + 0.55 * sin(_ph2 * TAU) + 0.3 * sin(_ph1 * TAU * 3.0) + 0.18 * sin(_ph1 * TAU * 4.0) + n * 0.12
			raw *= 0.5
		_lp += (raw - _lp) * cutoff
		_lp2 += (_lp - _lp2) * cutoff
		var s := clampf(_lp2 * 1.4, -1.0, 1.0)
		out[i] = Vector2(s * pan_l, s * pan_r)
	if frames > 0:
		_pb.push_buffer(out)


func end() -> void:
	done = true
	queue_free()
