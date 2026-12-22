class_name CharLook
extends RefCounted

enum Hair { BALD, SHORT, LONG, BUN, CAP, HAT, MOHAWK, PONY, CURLS, BUZZ, COMB, MULLET, BRAID, STRAIGHT, LOCKS,
	BEANIE, FLAT, SCARF, HOOD, BACKWARD, USHANKA, BUCKET, HARD }
enum Outfit { BASIC, TRACK, HOODIE, PUFFER, LEATHER, LONG_COAT, FUR, CARDIGAN, TANK, KNIT, APRON, WORK, SUIT, DRESS }
enum Carry { NONE, BAG, TWO, NET, UMBRELLA, CANE, CASE, PHONE, CAN, FLOWERS }
enum Foot { NORMAL, SANDALS, BOOTS, HEELS }
enum Beard { NONE, MOUSTACHE, FULL, STUBBLE }
enum Specs { NONE, CLEAR, DARK }
enum Arms { FREE, POCKETS, TEXTING, BEHIND }
enum Lower { NONE, SKIRT, COAT }

const SKINS := [
	Color(0.96, 0.8, 0.68), Color(0.9, 0.72, 0.58), Color(0.84, 0.64, 0.5), Color(0.72, 0.52, 0.38),
	Color(0.55, 0.38, 0.27), Color(0.4, 0.27, 0.19),
]
const HAIRS := [
	Color(0.12, 0.09, 0.07), Color(0.25, 0.16, 0.09), Color(0.42, 0.28, 0.15), Color(0.7, 0.55, 0.3),
	Color(0.85, 0.75, 0.5), Color(0.5, 0.22, 0.1), Color(0.55, 0.55, 0.55), Color(0.85, 0.85, 0.83),
]
const JACKETS := [
	Color(0.26, 0.34, 0.5), Color(0.62, 0.2, 0.16), Color(0.2, 0.46, 0.28), Color(0.7, 0.58, 0.38),
	Color(0.2, 0.2, 0.24), Color(0.68, 0.64, 0.58), Color(0.44, 0.26, 0.56), Color(0.82, 0.58, 0.14),
	Color(0.14, 0.38, 0.7), Color(0.72, 0.34, 0.38), Color(0.8, 0.76, 0.6), Color(0.48, 0.54, 0.2),
	Color(0.8, 0.18, 0.3), Color(0.12, 0.56, 0.6),
]
const TROUSERS := [
	Color(0.2, 0.24, 0.36), Color(0.15, 0.15, 0.17), Color(0.36, 0.4, 0.46), Color(0.5, 0.4, 0.24),
	Color(0.24, 0.36, 0.56), Color(0.52, 0.48, 0.42), Color(0.36, 0.26, 0.18),
]
const SHOES := [Color(0.08, 0.07, 0.07), Color(0.3, 0.2, 0.12), Color(0.85, 0.85, 0.82), Color(0.2, 0.2, 0.24)]
const VIS := 1.45
const EXTRA_OPEN := 1
const EXTRA_SCARF := 2
const EXTRA_ROLLED := 4
const GAIT_CAD := 0.5

const YOUNG := [Color("ba5160"), Color("327995"), Color("cb823d"), Color("6774ae"), Color("39917e")]
const OLD := [Color("796354"), Color("ae9677"), Color("605e5b"), Color("877e71"), Color("bfb49a")]
const DENIM := [Color("344964"), Color("577a98"), Color("8198ac"), Color("293748")]
const DYES := [Color("c7658c"), Color("477bb4"), Color("eee3cb")]

var outfit := Outfit.BASIC
var carry := Carry.NONE
var foot := Foot.NORMAL
var beard := Beard.NONE
var specs := Specs.NONE
var shorts := false
var height := 1.75
var fem := false
var arms := Arms.FREE
var lower := Lower.NONE
var bag := false
var bag_color := Color(0.85, 0.85, 0.8)
var shoulders := 1.0
var hips := 1.0
var limbs := 1.0
var belly := 0.0
var head_size := 1.0
var age := 0.4
var skin := Color(0.9, 0.72, 0.58)
var hair := Color(0.25, 0.16, 0.09)
var hair_style := Hair.SHORT
var jacket := Color(0.22, 0.26, 0.32)
var trousers := Color(0.16, 0.18, 0.24)
var shoes := Color(0.08, 0.07, 0.07)
var hat := Color(0.1, 0.1, 0.12)
var short_sleeves := false
var backpack := false
var pack_color := Color(0.3, 0.3, 0.32)

var stride := 1.0
var bounce := 1.0
var arm_swing := 1.0
var posture := 0.0
var energy := 1.0
var curiosity := 0.5
var nervous := 0.3
var friendly := 0.5
var asym := 0.0
var pace := 1.0
var face := 0
var extra := 0


static func _pick(rng: RandomNumberGenerator, arr: Array) -> Color:
	return arr[rng.randi() % arr.size()]


static func _q(v: float, step: float) -> float:
	return snappedf(v, step)


static func random(rng: RandomNumberGenerator, winter: bool = GameDate.season_index() == GameDate.WINTER) -> CharLook:
	var l := CharLook.new()
	l.age = rng.randf()
	l.fem = rng.randf() < 0.5
	var mean_h := 1.65 if l.fem else 1.79
	l.height = _q(clampf(rng.randfn(mean_h, 0.07) - maxf(l.age - 0.75, 0.0) * 0.2, 1.5, 1.98), 0.04)
	l.shoulders = _q(rng.randf_range(0.84, 0.98) if l.fem else rng.randf_range(0.96, 1.14), 0.06)
	l.hips = _q(rng.randf_range(1.02, 1.16) if l.fem else rng.randf_range(0.9, 1.04), 0.06)
	l.limbs = _q(rng.randf_range(0.9, 1.15), 0.08)
	l.belly = _q(clampf(rng.randfn(0.15 + l.age * 0.25, 0.25), 0.0, 1.0), 0.25)
	l.head_size = _q(rng.randf_range(0.95, 1.08), 0.05)
	l.skin = _pick(rng, SKINS)
	l.hair = _pick(rng, HAIRS.slice(0, 6))
	if rng.randf() < clampf((l.age - 0.4) * 1.65, 0.0, 0.95):
		l.hair = _pick(rng, HAIRS.slice(6))
	elif rng.randf() < 0.035:
		l.hair = _pick(rng, DYES)
	l.jacket = _pick(rng, JACKETS)
	l.trousers = _pick(rng, TROUSERS)
	l.shoes = _pick(rng, SHOES)
	l.hat = _pick(rng, JACKETS).darkened(0.25)
	l.short_sleeves = rng.randf() < 0.15
	l.backpack = l.age < 0.5 and rng.randf() < 0.25
	l.pack_color = _pick(rng, JACKETS).darkened(0.1)
	l._style(rng, winter)
	l.bag_color = Color(0.9, 0.9, 0.86) if rng.randf() < 0.5 else _pick(rng, JACKETS).lightened(0.2)
	var ar := rng.randf()
	if l.carry == Carry.PHONE:
		l.arms = Arms.TEXTING
	elif l.carry == Carry.NONE:
		if l.age > 0.7 and ar < 0.35:
			l.arms = Arms.BEHIND
		elif ar > 0.78:
			l.arms = Arms.POCKETS
	l.stride = rng.randf_range(0.88, 1.12) * (1.0 - maxf(l.age - 0.6, 0.0) * 0.4)
	l.bounce = rng.randf_range(0.8, 1.2) * (1.0 - l.age * 0.4)
	l.arm_swing = rng.randf_range(0.7, 1.2)
	l.posture = clampf(rng.randfn(0.0, 0.45) - maxf(l.age - 0.6, 0.0), -1.0, 1.0)
	l.energy = rng.randf_range(0.6, 1.4) * (1.1 - l.age * 0.4)
	l.curiosity = rng.randf()
	l.nervous = rng.randf()
	l.friendly = rng.randf()
	var build := rng.randi_range(0, 99)
	if build < 15:
		l.limbs = 0.8
		l.belly = 0.0
		l.shoulders *= 0.94
	elif build < 35:
		l.shoulders *= 1.11
		l.hips *= 1.09
		l.limbs = 1.22
		l.belly = 1.0 if build < 22 else 0.5
	var stature := rng.randf()
	if stature < 0.05:
		l.height = 1.48
	elif stature > 0.95:
		l.height = 2.04
	if l.age > 0.7 and rng.randf() < 0.55:
		l.posture = -0.95
	elif rng.randf() < 0.2:
		l.posture = 0.85
	l.stride *= 1.0 - 0.1 * l.belly
	if l.age < 0.14 and stature >= 0.05 and stature <= 0.95:
		l.height = _q(l.height * 0.91, 0.04)
		l.limbs = minf(l.limbs, 0.92)
		l.belly = minf(l.belly, 0.25)
		l.beard = Beard.NONE
	l.derive_traits()
	return l


func _style(rng: RandomNumberGenerator, winter: bool) -> void:
	var old := age > 0.7
	if (old or age < 0.35) and rng.randf() < 0.65:
		jacket = _pick(rng, OLD if old else YOUNG)
	var roll := rng.randi_range(0, 99)
	if roll < 23:
		outfit = Outfit.TRACK
	elif roll < 83:
		outfit = (Outfit.HOODIE + (roll - 23) / 5) as Outfit
	if outfit == Outfit.DRESS and not fem:
		outfit = Outfit.BASIC
	if not winter and outfit in [Outfit.FUR, Outfit.PUFFER] and rng.randf() < 0.75:
		outfit = Outfit.BASIC
	short_sleeves = outfit == Outfit.TANK or (short_sleeves and outfit in [Outfit.BASIC, Outfit.APRON, Outfit.DRESS])
	match outfit:
		Outfit.TRACK, Outfit.SUIT:
			if outfit == Outfit.SUIT:
				jacket = _pick(rng, DENIM).darkened(0.35)
			trousers = jacket.darkened(0.15)
		Outfit.LONG_COAT, Outfit.FUR:
			lower = Lower.COAT
			if outfit == Outfit.FUR:
				jacket = _pick(rng, OLD)
		Outfit.DRESS:
			lower = Lower.SKIRT
			trousers = jacket
		Outfit.LEATHER:
			jacket = _pick(rng, OLD).darkened(0.63)
		Outfit.WORK:
			jacket = Color("c4be45") if rng.randf() < 0.5 else Color("da7934")
		Outfit.BASIC, Outfit.CARDIGAN, Outfit.KNIT:
			if fem and rng.randf() < 0.4:
				lower = Lower.SKIRT
	if lower == Lower.NONE and outfit in [Outfit.BASIC, Outfit.TANK, Outfit.HOODIE]:
		shorts = rng.randf() < 0.38
	if lower != Lower.SKIRT and not shorts and outfit not in [Outfit.SUIT, Outfit.TRACK] and rng.randf() < 0.5:
		trousers = _pick(rng, DENIM)
	var shoe := rng.randf()
	if shoe < 0.1 and outfit not in [Outfit.SUIT, Outfit.FUR, Outfit.PUFFER, Outfit.LONG_COAT]:
		foot = Foot.SANDALS
	elif shoe >= 0.1 and shoe < 0.2:
		foot = Foot.BOOTS
		shoes = Color("384936")
	elif shoe >= 0.2 and shoe < 0.35 and fem and not shorts and outfit not in [Outfit.TRACK, Outfit.WORK]:
		foot = Foot.HEELS
	if outfit == Outfit.WORK:
		hair_style = Hair.HARD
		hat = Color("e6ad3e")
	elif outfit == Outfit.HOODIE and rng.randf() < 0.55:
		hair_style = Hair.HOOD
		hat = jacket
	elif outfit in [Outfit.PUFFER, Outfit.FUR, Outfit.LONG_COAT] and rng.randf() < 0.24:
		hair_style = Hair.USHANKA if winter else Hair.BEANIE
	elif old and fem and rng.randf() < 0.36:
		hair_style = Hair.SCARF
	else:
		var styles := [Hair.SHORT, Hair.SHORT, Hair.SHORT, Hair.SHORT, Hair.SHORT, Hair.LONG, Hair.LONG, Hair.BUN, Hair.CAP, Hair.CAP, Hair.HAT, Hair.PONY, Hair.PONY, Hair.CURLS, Hair.BUZZ, Hair.BUZZ, Hair.BUZZ, Hair.COMB, Hair.COMB, Hair.MULLET, Hair.BRAID, Hair.STRAIGHT, Hair.STRAIGHT, Hair.BEANIE, Hair.BEANIE, Hair.FLAT, Hair.FLAT, Hair.BACKWARD, Hair.BUCKET]
		if rng.randf() < 0.03 and age < 0.6:
			hair_style = Hair.MOHAWK if rng.randf() < 0.5 else Hair.LOCKS
		else:
			hair_style = Hair.BALD if not fem and rng.randf() < 0.08 + age * 0.12 else styles[rng.randi_range(0, styles.size() - 1)]
	if not fem:
		roll = rng.randi_range(0, 99)
		beard = Beard.MOUSTACHE if roll < 32 else (Beard.FULL if roll < 48 else (Beard.STUBBLE if roll < 66 else Beard.NONE))
	roll = rng.randi_range(0, 99)
	specs = Specs.DARK if roll < 9 else (Specs.CLEAR if roll < (53 if old else 23) else Specs.NONE)
	roll = rng.randi_range(0, 99)
	if old and roll < 18:
		carry = Carry.CANE
	elif roll >= 18 and roll < 30:
		carry = Carry.BAG
	elif roll >= 30 and roll < 34:
		carry = Carry.TWO
	elif roll >= 34 and roll < 38:
		carry = Carry.NET
	elif roll >= 38 and roll < 42:
		carry = Carry.UMBRELLA
	elif roll >= 42 and roll < 46:
		carry = Carry.CASE
	elif roll >= 46 and roll < 56:
		carry = Carry.PHONE
	elif roll >= 56 and roll < 60:
		carry = Carry.CAN
	elif roll >= 60 and roll < 63:
		carry = Carry.FLOWERS
	bag = carry != Carry.NONE and carry != Carry.PHONE


static func uniform(jacket_col: Color, cap_col: Color, rng: RandomNumberGenerator) -> CharLook:
	var l := random(rng)
	l.age = rng.randf_range(0.2, 0.55)
	l.height = _q(rng.randf_range(1.72, 1.9), 0.04)
	l.shoulders = _q(rng.randf_range(1.02, 1.18), 0.08)
	l.belly = _q(rng.randf_range(0.0, 0.4), 0.25)
	l.outfit = Outfit.BASIC
	l.carry = Carry.NONE
	l.foot = Foot.NORMAL
	l.shorts = false
	l.jacket = jacket_col
	l.trousers = jacket_col.darkened(0.25)
	l.shoes = SHOES[0]
	l.short_sleeves = false
	l.backpack = false
	l.bag = false
	l.lower = Lower.NONE
	l.arms = Arms.FREE
	if cap_col.a > 0.0:
		l.hair_style = Hair.CAP
		l.hat = cap_col
	elif l.hair_style == Hair.CAP or l.hair_style == Hair.HAT or l.hair_style >= Hair.BEANIE:
		l.hair_style = Hair.SHORT
	l.posture = absf(l.posture) * 0.6 + 0.2
	l.derive_traits()
	l.extra = 0
	return l


static func hero() -> CharLook:
	var l := CharLook.new()
	l.height = 1.8
	l.shoulders = 1.1
	l.hips = 1.0
	l.limbs = 1.0
	l.belly = 0.0
	l.age = 0.3
	l.skin = SKINS[1]
	l.hair = HAIRS[0]
	l.hair_style = Hair.SHORT
	l.lower = Lower.COAT
	l.jacket = Color(0.74, 0.3, 0.16)
	l.trousers = Color(0.2, 0.24, 0.36)
	l.shoes = SHOES[1]
	l.stride = 1.05
	l.bounce = 0.9
	l.arm_swing = 1.0
	l.posture = 0.3
	l.energy = 1.1
	l.curiosity = 0.6
	l.nervous = 0.2
	l.friendly = 0.5
	l.asym = 0.03
	l.extra = EXTRA_OPEN
	return l


func derive_traits() -> void:
	var f := hash("%.3f|%.3f|%.3f|%s|%s|%s" % [height, age, shoulders, jacket.to_html(false), hair.to_html(false), skin.to_html(false)])
	face = f % 6
	extra = 0
	if (f >> 4) % 5 < 2:
		extra |= EXTRA_OPEN
	if (f >> 8) % 7 == 0 and outfit not in [Outfit.TANK, Outfit.DRESS]:
		extra |= EXTRA_SCARF
	if (f >> 12) % 4 == 0 and outfit in [Outfit.BASIC, Outfit.KNIT, Outfit.APRON, Outfit.WORK]:
		extra |= EXTRA_ROLLED
	var h := hash("%s|%.2f|%.2f|%.2f|%.2f" % [key(), stride, arm_swing, energy, posture])
	asym = (float(h & 0xff) / 255.0 - 0.5) * 0.24
	pace = 0.92 + float((h >> 8) & 0xff) / 255.0 * 0.16
	pace *= 1.0 - 0.09 * belly


func body_scale() -> float:
	return height / 1.75 * VIS


func key() -> String:
	return ("%d_%d_%d_%d_%d_%d_%d_%d_%d_%d_" % [outfit, carry, foot, beard, specs, int(shorts), face, extra, int(age < 0.14), int(age > 0.72)]) + "%d_%d_%d_%s_%.2f_%.4f_%.4f_%.2f_%.2f_%.2f_%d_%s_%s_%s_%s_%s_%s_%d_%d_%s" % [int(fem), lower, int(bag), bag_color.to_html(false),
		height, shoulders, hips, limbs, belly, head_size, hair_style,
		skin.to_html(false), hair.to_html(false), jacket.to_html(false), trousers.to_html(false),
		shoes.to_html(false), hat.to_html(false), int(short_sleeves), int(backpack), pack_color.to_html(false)]
