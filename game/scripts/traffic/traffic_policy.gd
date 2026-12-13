extends RefCounted

enum Personality { CAUTIOUS, NORMAL, AGGRESSIVE }


static func personality(seed_value: int) -> Personality:
	var roll := posmod(seed_value ^ (seed_value >> 7), 10)
	if roll < 2:
		return Personality.CAUTIOUS
	if roll >= 8:
		return Personality.AGGRESSIVE
	return Personality.NORMAL


static func following_speed(gap: float, lead_speed: float, deceleration: float, headway: float) -> float:
	var clearance := maxf(gap - 2.2, 0.0)
	if clearance <= 0.0:
		return 0.0
	var lead := maxf(lead_speed, 0.0)
	var delay := deceleration * headway
	var allowance := lead * lead + 2.0 * deceleration * clearance
	return allowance / (sqrt(delay * delay + allowance) + delay)


static func yield_to_siren(relative: Vector2, heading: Vector2, emergency_heading: Vector2, closing_speed: float) -> bool:
	var behind := -relative.dot(heading)
	return behind > 0.0 and behind < 32.0 and absf(relative.cross(heading)) < 4.0 \
		and emergency_heading.dot(heading) > 0.8 and closing_speed > 0.5


static func flee_duration(position: Vector2, source: Vector2, radius: float, age: float, kind: int) -> float:
	if age > 1.0 or position.distance_squared_to(source) > radius * radius:
		return 0.0
	match kind:
		CharEvents.Kind.GUNSHOT:
			return 5.0
		CharEvents.Kind.EXPLOSION:
			return 8.0
	return 0.0
