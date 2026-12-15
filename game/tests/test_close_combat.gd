extends SceneTree

const Crash := preload("res://scripts/traffic/crash_response.gd")
const Close := preload("res://scripts/combat/close_combat.gd")

var failures := 0


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _initialize() -> void:
	var found := {}
	var stable := true
	var mild := true
	var innocent := true
	for i in 512:
		for dv: float in [2.0, 5.0, 11.0]:
			var result := Crash.choose(i, dv, true, false, 0, false, 1.0)
			found[result] = true
			stable = stable and result == Crash.choose(i, dv, true, false, 0, false, 1.0)
			if dv < Crash.TAP:
				mild = mild and result in [Crash.Action.STOP, Crash.Action.HONK]
			innocent = innocent and Crash.choose(i, dv, false, false, 0, false, 1.0) not in [Crash.Action.REPORT, Crash.Action.FIGHT]
	_check(stable and found.size() == 7, "Repeatable selection covers all seven reactions")
	_check(mild and innocent, "Taps stay mild and bystanders are not blamed")
	_check(Crash.choose(4, 10.0, true, true, 3, true, 0.9) == Crash.Action.REPORT, "Police context")
	var pool := Close.new()
	var actors: Array[Node] = []
	var admitted := 0
	for i in 10:
		var actor := Node.new()
		actors.append(actor)
		if pool.reserve(actor):
			admitted += 1
	_check(admitted == 2 and pool.holders.size() == 2, "Two commitments maximum")
	actors.pop_front().free()
	_check(pool.reserve(actors.back()), "Removed fighter releases slot")
	for actor in actors:
		actor.free()
	var move := Close.new()
	var forces: Array[float] = []
	for i in 4:
		move.start(i as Close.Strike, 0, 0.1)
		forces.append(move.impact())
		var hits := 0
		var first := -1.0
		for frame in 200:
			if move.advance(0.01):
				hits += 1
				first = (frame + 1) * 0.01
				move.connected = true
		_check(hits == 1 and first >= float(Close.WIND[i]) - 0.001 and first < 0.46 and move.ready(), "Wind-up, single contact and recovery %d" % i)
	_check(forces[0] < forces[1] and forces[1] < forces[3] and forces[3] < forces[2], "Knockback scales with strike")
	quit(1 if failures else 0)
