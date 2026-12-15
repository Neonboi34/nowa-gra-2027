extends RefCounted

enum Strike { JAB, HOOK, KICK, SHOVE }
const WIND := [0.26, 0.36, 0.44, 0.3]
const FORCE := [2.6, 4.5, 6.4, 5.5]
const POWER := [0.75, 1.15, 1.3, 0.4]
const RECOVERY := [0.29, 0.44, 0.55, 0.38]
const ACTIVE := 0.11
const PAUSE := 0.055
const LIMIT := 2

var strike := Strike.JAB
var weapon := 0
var wind := 0.0
var active := 0.0
var recovery := 0.0
var cooldown := 0.0
var guard := 0.0
var evade := 0.0
var stun := 0.0
var pause := 0.0
var decision := 0.0
var sample_time := 0.0
var connected := false
var released := false
var holders: Array[Node] = []


func reserve(actor: Node) -> bool:
	for i in range(holders.size() - 1, -1, -1):
		if not is_instance_valid(holders[i]):
			holders.remove_at(i)
	if actor in holders:
		return true
	if holders.size() >= LIMIT:
		return false
	holders.append(actor)
	return true


func committed() -> bool:
	return wind > 0.0 or active > 0.0


func ready() -> bool:
	return not committed() and maxf(maxf(cooldown, recovery), maxf(guard, evade)) <= 0.0 and stun <= 0.0


func start(kind: Strike, w: int, extra: float, body: CharBody = null) -> void:
	strike = kind
	weapon = w
	wind = WIND[kind]
	sample_time = 0.0
	connected = false
	released = false
	cooldown = wind + ACTIVE + float(RECOVERY[kind]) + extra
	if body:
		body.play(CharBody.Gesture.GUARD, wind)


func interrupt() -> void:
	wind = 0.0
	active = 0.0
	guard = 0.0
	evade = 0.0


func advance(dt: float, body: CharBody = null) -> bool:
	cooldown -= dt
	guard -= dt
	evade -= dt
	stun -= dt
	decision -= dt
	recovery -= dt
	if wind > 0.0:
		wind -= dt
		if body and not released and wind <= 0.12:
			released = true
			body.play([CharBody.Gesture.PUNCH, CharBody.Gesture.SWING, CharBody.Gesture.KICK, CharBody.Gesture.SHOVE][strike], 0.31)
		if wind > 0.0:
			return false
		active = ACTIVE
	elif active > 0.0:
		active -= dt
		if active <= 0.0:
			recovery = RECOVERY[strike]
	sample_time -= dt
	if active <= 0.0 or connected or sample_time > 0.0:
		return false
	sample_time = ACTIVE * 0.45
	return true


func impact() -> float:
	return FORCE[strike]


func stagger() -> void:
	interrupt()
	pause = PAUSE
	stun = 0.24


func movement(dir: Vector3, dist: float, side: float, speed: float, reach: float) -> Vector3:
	var across := Vector3(-dir.z, 0, dir.x) * side
	if evade > 0.0:
		return across * 3.8 - dir * 1.4
	if committed():
		return dir * clampf((dist - reach + 0.65) * 4.0, -0.5, 1.9)
	if recovery > 0.0:
		return -dir * 1.45 + across * 0.55
	var gap := reach + (0.65 if cooldown > 0.0 else 0.12)
	return dir * clampf((dist - gap) * 3.5, -2.0, speed) + across * (1.05 if dist < gap + 1.0 else 0.0)
