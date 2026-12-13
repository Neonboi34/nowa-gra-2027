class_name JobProgress
extends RefCounted

enum Kind { NONE, TAXI, COURIER, AMBULANCE, FIRE }

var kind := Kind.NONE
var streak := 0
var session_earnings := 0
var total_earnings := 0
var best_taxi_streak := 0


func start(job: Kind) -> void:
	cancel()
	kind = job


func cancel() -> void:
	kind = Kind.NONE
	streak = 0
	session_earnings = 0


func interrupt(mission_active: bool, player_downed: bool, vehicle_lost: bool) -> String:
	if kind == Kind.NONE:
		return ""
	var reason := ""
	if player_downed:
		reason = "Driver unavailable."
	elif mission_active:
		reason = "A mission has started."
	elif vehicle_lost:
		reason = "Job vehicle lost."
	if not reason.is_empty():
		cancel()
	return reason


static func fare_pay(distance: float, remaining: float, chain: int) -> int:
	var base := 40 + int(maxf(distance, 0.0) * 20.0 / 22.0) + int(maxf(remaining, 0.0) * 3.0)
	return base * (100 + 5 * clampi(chain - 1, 0, 10)) / 100


func complete(distance: float, remaining: float) -> int:
	var pay := 0
	match kind:
		Kind.TAXI:
			streak += 1
			best_taxi_streak = maxi(best_taxi_streak, streak)
			pay = fare_pay(distance, remaining, streak)
		Kind.COURIER:
			pay = 250 + int(distance * 20.0 / 12.0)
		Kind.AMBULANCE:
			pay = 300 + int(distance) + int(remaining * 3.0)
		Kind.FIRE:
			pay = 500 + int(remaining * 3.0)
	session_earnings += pay
	total_earnings += pay
	return pay


func to_dict() -> Dictionary:
	return {"total_earnings": total_earnings, "best_taxi_streak": best_taxi_streak}


func from_dict(data: Dictionary) -> void:
	cancel()
	total_earnings = maxi(0, int(data.get("total_earnings", 0)))
	best_taxi_streak = maxi(0, int(data.get("best_taxi_streak", 0)))
