class_name Bench
extends Node

const LENGTH := 70.0
const TOUR_START := 35.0
const TOUR_STEP := 5.0

var player: Player
var streamer: WorldStreamer
var _t := 0.0
var _next_hop := TOUR_START
var _dir := Vector2(1, 0)


static func wanted() -> bool:
	return OS.get_cmdline_user_args().has("--bench")


func setup(p: Player, s: WorldStreamer) -> void:
	player = p
	streamer = s
	Engine.max_fps = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	print("BENCH start")


func _process(delta: float) -> void:
	_t += delta
	if _t >= _next_hop and _t < LENGTH:
		_next_hop += TOUR_STEP
		_hop()
	if _t >= LENGTH:
		set_process(false)
		var dir := PerfTracker.inst.dir if PerfTracker.inst else ""
		if PerfTracker.inst:
			PerfTracker.inst._close()
		print("BENCH done ", dir)
		get_tree().quit()


func _hop() -> void:
	var p := player.global_position
	var target := Vector3(p.x + _dir.x * 140.0, 0, p.z + _dir.y * 140.0)
	var road := streamer.nearest_road(target, 80.0)
	if road.is_empty():
		_dir = Vector2(-_dir.y, _dir.x)
		return
	var q: Vector2 = road["point"]
	var d: Vector2 = road["dir"]
	if d.dot(_dir) < 0.0:
		d = -d
	_dir = d.normalized()
	player.place_at(Vector3(q.x, 0, q.y))
	streamer.update_focus(player.global_position)
