class_name JitterProbe
extends Node

const WARM := 1.5
const RUN := 4.0
const SKIP := 36

var player: Player
var streamer: WorldStreamer
var cam: Camera3D
var _scenes: Array[Dictionary] = []
var _i := -1
var _t := 0.0
var _rec := false
var _pts: Array[Vector2] = []
var _cams: Array[Vector3] = []
var _results := {}


static func wanted() -> bool:
	return OS.get_cmdline_user_args().has("--jitter")


func setup(p: Player, s: WorldStreamer, c: Camera3D) -> void:
	player = p
	streamer = s
	cam = c
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fps="):
			Engine.max_fps = int(arg.trim_prefix("--fps="))
	_build()
	_next()


func _props() -> Array:
	var out: Array = []
	for x in 6:
		for z in 6:
			var path := "res://data/worlds/test/testbed/chunks/c_%d_%d.json.gz" % [x, z]
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
			var origin := Vector2(x, z) * 256.0
			for pr: Array in data["props"]:
				out.append([origin + Vector2(pr[0], pr[1]), float(pr[2]), int(pr[3])])
	return out


func _build() -> void:
	var props := _props()
	var open := player.global_position
	_scenes.append({"name": "open", "pos": open, "keys": ["move_right"]})
	var fence := Vector2.INF
	var gate := Vector2.INF
	for p: Array in props:
		if int(p[2]) == 12 and absf(sin(float(p[1]))) < 0.01 and fence == Vector2.INF:
			fence = p[0]
		if int(p[2]) == 11 and absf(sin(float(p[1]))) < 0.01 and gate == Vector2.INF:
			gate = p[0]
	if fence != Vector2.INF:
		_scenes.append({"name": "fence_a", "pos": Vector3(fence.x - 1.0, 0, fence.y + 0.6), "keys": ["move_right", "move_up"]})
		_scenes.append({"name": "fence_b", "pos": Vector3(fence.x - 1.0, 0, fence.y - 0.6), "keys": ["move_right", "move_down"]})
	if gate != Vector2.INF:
		_scenes.append({"name": "gate", "pos": Vector3(gate.x, 0, gate.y - 4.0), "keys": ["move_down"]})
		_scenes.append({"name": "gate_diag", "pos": Vector3(gate.x - 1.2, 0, gate.y - 4.0), "keys": ["move_down", "move_right"]})
	print("JITTER scenes ", _scenes.size(), " fence ", fence, " gate ", gate)


func _release() -> void:
	for a in ["move_right", "move_left", "move_up", "move_down"]:
		Input.action_release(a)


func _next() -> void:
	_release()
	_i += 1
	_t = 0.0
	_rec = false
	_pts.clear()
	_cams.clear()
	if _i >= _scenes.size():
		print("JITTER done")
		get_tree().quit()
		return
	var s: Dictionary = _scenes[_i]
	var pos: Vector3 = s["pos"]
	player.place_at(Terrain.at2(Vector2(pos.x, pos.z)))
	var tc := cam as TopDownCamera
	if tc:
		tc.snap()
	streamer.update_focus(player.global_position)


func _process(delta: float) -> void:
	if _i >= _scenes.size():
		return
	_t += delta
	if not _rec and _t >= WARM:
		_rec = true
		_t = 0.0
		for k: String in _scenes[_i]["keys"]:
			Input.action_press(k, 1.0 if k != "move_right" or _scenes[_i]["keys"].size() == 1 else 0.8)
	if _rec:
		var vp := player.body.get_global_transform_interpolated().origin + Vector3(0, 1.0, 0)
		_pts.append(cam.unproject_position(vp))
		_cams.append(cam.global_position)
		if _t >= RUN:
			_report()
			_next()


func _report() -> void:
	_pts = _pts.slice(SKIP)
	_cams = _cams.slice(SKIP)
	var n := _pts.size()
	var cacc := 0.0
	for k in range(2, _cams.size()):
		var d := (_cams[k] - 2.0 * _cams[k - 1] + _cams[k - 2]).length()
		cacc += d * d
	var crms := sqrt(cacc / maxf(_cams.size() - 2, 1))
	var steps: Array[Vector2] = []
	for k in range(1, n):
		steps.append(_pts[k] - _pts[k - 1])
	var acc := 0.0
	var cnt := 0
	var mean := Vector2.ZERO
	for s in steps:
		mean += s
	mean /= maxf(steps.size(), 1)
	var maxd := 0.0
	for k in range(1, steps.size()):
		var d := (steps[k] - steps[k - 1]).length()
		acc += d * d
		cnt += 1
		maxd = maxf(maxd, d)
	var rms := sqrt(acc / maxf(cnt, 1))
	var travel := (_pts[n - 1] - _pts[0]).length() if n > 1 else 0.0
	print("JITTER %s frames=%d fps=%.1f meanstep=%.2fpx accel_rms=%.3fpx accel_max=%.3fpx screen_travel=%.0fpx cam_accel_rms=%.5fm" % [_scenes[_i]["name"], n, Engine.get_frames_per_second(), mean.length(), rms, maxd, travel, crms])
