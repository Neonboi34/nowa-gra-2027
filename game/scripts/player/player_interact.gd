class_name PlayerInteract
extends Node

enum State { NONE, SIT, PET }

const SEAT_REACH := 2.2
const DOG_REACH := 1.6
const PET_TIME := 2.4
const CRUMB_FLOCK_RANGE := 15.0
const CRUMB_BIRD_RANGE := 25.0
const CRUMB_COOLDOWN := 6.0
const CRUMB_TIME := 16.0

var player: Player
var peds: PedestrianManager
var birds: BirdManager
var yard: YardAnimalManager
var hud: Hud
var interiors: InteriorManager
var field_work: FieldWork

var _state := State.NONE
var _seat_key := Vector3i.ZERO
var _seat_at := Vector2.ZERO
var _seat_yaw := 0.0
var _seat_custom := false
var _pet_t := 0.0
var _pet_dir := Vector2.ZERO
var _crumb_cd := 0.0
var _crumb_delay := -1.0
var _crumb_spot := Vector2.ZERO
var _scan_t := 0.0
var _near_seat: Array = []
var _near_dog := false
var _near_birds := false


func holding() -> bool:
	return _state != State.NONE


func _pos2() -> Vector2:
	return Vector2(player.global_position.x, player.global_position.z)


func _scan() -> void:
	_near_seat = []
	_near_dog = false
	_near_birds = false
	if InteriorState.active or not player.can_interact() or player.vehicle_in_reach():
		return
	var pp := _pos2()
	if yard != null:
		_near_dog = yard.dog_near(pp, DOG_REACH) != Vector2.INF
	if peds != null and not _near_dog:
		_near_seat = peds.find_free_seat(pp, SEAT_REACH)
	if birds != null and _crumb_cd <= 0.0:
		_near_birds = birds.pigeons_near(pp, CRUMB_FLOCK_RANGE) != Vector2.INF


func use() -> void:
	if _state != State.NONE or not player.can_interact():
		return
	if interiors != null and interiors.use():
		return
	if InteriorState.active:
		return
	if player.train_use():
		return
	var pp := _pos2()
	if yard != null:
		var dog := yard.pet_dog(pp, PET_TIME, DOG_REACH)
		if dog != Vector2.INF:
			_state = State.PET
			_pet_t = PET_TIME
			_pet_dir = (dog - pp).normalized() if dog.distance_to(pp) > 0.05 else Vector2(0, -1)
			player.body.play(CharBody.Gesture.PET, PET_TIME)
			return
	if peds == null:
		return
	var seat := peds.find_free_seat(pp, SEAT_REACH)
	if seat.is_empty() or not peds.take_seat(seat[0]):
		return
	_seat_custom = false
	_seat_key = seat[0]
	_seat_at = seat[1]
	_seat_yaw = seat[2]
	_state = State.SIT
	player.body.hold(CharBody.Gesture.SIT)


func lie_at(at: Vector2, yaw: float) -> void:
	sit_at(at, yaw, 0.0, true)


func sit_at(at: Vector2, yaw: float, lift := 0.0, lie := false) -> void:
	if _state != State.NONE or not player.can_interact():
		return
	_seat_custom = true
	_seat_at = at
	_seat_yaw = yaw
	_state = State.SIT
	if lie:
		player.body.lying = true
		player.body.rotation.x = PI * 0.5
		player.body.position.y = InteriorLayout.LIE_LIFT
	else:
		player.body.hold(CharBody.Gesture.SIT)
		player.body.position.y = lift


func stand() -> void:
	match _state:
		State.SIT:
			player.body.lying = false
			player.body.rotation.x = 0.0
			player.body.position.y = 0.0
			player.body.stop_gesture(CharBody.Gesture.SIT)
			if peds != null and not _seat_custom:
				peds.release_seat(_seat_key)
		State.PET:
			player.body.stop_gesture(CharBody.Gesture.PET)
	_state = State.NONE


func _exit_tree() -> void:
	if _state == State.SIT and not _seat_custom and is_instance_valid(peds):
		peds.release_seat(_seat_key)
	_state = State.NONE


func _throw_crumbs() -> void:
	var pp := _pos2()
	var flock := birds.pigeons_near(pp, CRUMB_FLOCK_RANGE)
	if flock == Vector2.INF:
		return
	var to := flock - pp
	var dir := to.normalized() if to.length() > 0.3 else Vector2(0, -1)
	_crumb_spot = pp + dir * minf(3.0, maxf(to.length(), 1.5))
	_crumb_cd = CRUMB_COOLDOWN
	_crumb_delay = 0.3
	player.rotation.y = atan2(-dir.x, -dir.y)
	player.body.play(CharBody.Gesture.THROW)


func _physics_process(delta: float) -> void:
	if player == null:
		return
	_crumb_cd = maxf(0.0, _crumb_cd - delta)
	if _crumb_delay >= 0.0:
		_crumb_delay -= delta
		if _crumb_delay < 0.0 and birds != null:
			birds.throw_crumbs(_crumb_spot, CRUMB_BIRD_RANGE, CRUMB_TIME)
	if _state != State.NONE:
		var moving := Input.get_vector("move_left", "move_right", "move_up", "move_down").length() > 0.2
		if not player.can_interact() or moving or Input.is_action_just_pressed("dodge"):
			stand()
			return
		if _state == State.SIT:
			player.hold_at(_seat_at, _seat_yaw, delta)
		else:
			player.rotation.y = atan2(-_pet_dir.x, -_pet_dir.y)
			_pet_t -= delta
			if _pet_t <= 0.0:
				stand()
		return
	if birds != null and _crumb_cd <= 0.0 and not InteriorState.active and Input.is_action_just_pressed("throw_crumbs") and player.can_interact():
		_throw_crumbs()


func _process(delta: float) -> void:
	if player == null or hud == null:
		return
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.15
		_scan()
	var parts: PackedStringArray = []
	if _state == State.SIT:
		parts.append("[F] Stand up")
	elif _state == State.NONE:
		if _near_dog:
			parts.append("[F] Pet dog")
		elif not _near_seat.is_empty():
			parts.append("[F] Sit")
		if _near_birds and _crumb_cd <= 0.0:
			parts.append("[B] Throw crumbs")
	if interiors != null and not interiors.prompt_text.is_empty() and _state == State.NONE:
		parts.insert(0, interiors.prompt_text)
	if field_work != null and not field_work.prompt_text.is_empty() and _state == State.NONE:
		parts.append(field_work.prompt_text)
	hud.prompt = "   ".join(parts) if player.can_interact() or _state != State.NONE else ""
	var train_text := player.train_prompt()
	if not train_text.is_empty():
		hud.prompt = train_text
