class_name DayMood
extends RefCounted

enum { GOLD, ROSE, EMBER, VIOLET, MILK }

const NAMES: Array[String] = ["gold", "rose", "ember", "violet", "milk"]
const WEIGHTS: Array[float] = [0.34, 0.24, 0.16, 0.14, 0.12]
const EVE := {
	GOLD: {"sun": Color(1.0, 0.77, 0.48), "amb": Color(0.44, 0.52, 0.86), "haze": Color(1.0, 0.72, 0.46), "light": Color(1.0, 0.8, 0.5), "shade": Color(0.2, 0.36, 0.62), "after": Color(0.92, 0.5, 0.46)},
	ROSE: {"sun": Color(1.0, 0.62, 0.6), "amb": Color(0.5, 0.48, 0.86), "haze": Color(0.98, 0.6, 0.6), "light": Color(1.0, 0.7, 0.6), "shade": Color(0.3, 0.32, 0.68), "after": Color(0.9, 0.42, 0.6)},
	EMBER: {"sun": Color(1.0, 0.59, 0.34), "amb": Color(0.36, 0.46, 0.76), "haze": Color(0.98, 0.52, 0.32), "light": Color(1.0, 0.66, 0.36), "shade": Color(0.12, 0.34, 0.52), "after": Color(0.9, 0.32, 0.24)},
	VIOLET: {"sun": Color(0.98, 0.64, 0.7), "amb": Color(0.52, 0.42, 0.9), "haze": Color(0.8, 0.54, 0.8), "light": Color(1.0, 0.76, 0.72), "shade": Color(0.36, 0.24, 0.72), "after": Color(0.62, 0.38, 0.82)},
	MILK: {"sun": Color(1.0, 0.8, 0.58), "amb": Color(0.6, 0.62, 0.78), "haze": Color(0.96, 0.82, 0.66), "light": Color(1.0, 0.88, 0.7), "shade": Color(0.4, 0.44, 0.62), "after": Color(0.78, 0.6, 0.62)},
}

static var forced := -1


static func roll(day: int, salt: int) -> float:
	return float(hash("%d|%d" % [day, salt]) & 0xffff) / 65536.0


static func evening(day: int) -> int:
	if forced >= 0:
		return forced
	var h := roll(day, 11)
	for i in WEIGHTS.size():
		h -= WEIGHTS[i]
		if h < 0.0:
			return i
	return GOLD


static func mist(day: int, hour: float) -> float:
	var amount := smoothstep(0.35, 0.95, roll(day, 23))
	return amount * smoothstep(3.6, 5.4, hour) * (1.0 - smoothstep(7.2, 9.4, hour))


static func golden(hour: float) -> float:
	return smoothstep(16.2, 17.7, hour) * (1.0 - smoothstep(18.7, 19.3, hour))


static func after(hour: float) -> float:
	return smoothstep(18.6, 19.2, hour) * (1.0 - smoothstep(19.8, 20.8, hour))


static func apply(g: Array, hour: float, day: int) -> Array:
	var out := g.duplicate()
	var eve: Dictionary = EVE[evening(day)]
	var k := golden(hour)
	var a := after(hour)
	out[AtmosphereGrade.K.SUN_COLOR] = (g[AtmosphereGrade.K.SUN_COLOR] as Color).lerp(eve["sun"], k * 0.8)
	out[AtmosphereGrade.K.AMB_COLOR] = (g[AtmosphereGrade.K.AMB_COLOR] as Color).lerp(eve["amb"], maxf(k * 0.85, a * 0.35))
	var haze: Color = (g[AtmosphereGrade.K.HAZE_COLOR] as Color).lerp(eve["haze"], k * 0.75)
	out[AtmosphereGrade.K.HAZE_COLOR] = haze.lerp(eve["after"], a * 0.45)
	out[AtmosphereGrade.K.HAZE_K] = float(g[AtmosphereGrade.K.HAZE_K]) * (1.0 + mist(day, hour) * 2.2)
	return out


static func split_light(hour: float, day: int) -> Color:
	var eve: Dictionary = EVE[evening(day)]
	var c := Color(1.0, 0.95, 0.84)
	return c.lerp(eve["light"], golden(hour)).lerp(eve["after"], after(hour) * 0.42)


static func split_shade(hour: float, day: int) -> Color:
	var eve: Dictionary = EVE[evening(day)]
	var c := Color(0.3, 0.42, 0.58)
	return c.lerp(eve["shade"], maxf(golden(hour), after(hour)))


static func split_amount(hour: float) -> float:
	var dawn := smoothstep(5.0, 6.2, hour) * (1.0 - smoothstep(7.6, 9.5, hour))
	return maxf(maxf(golden(hour), after(hour) * 0.9), maxf(dawn * 0.7, 0.34))
