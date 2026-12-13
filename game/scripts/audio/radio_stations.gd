class_name RadioStations
extends RefCounted

enum Style { POP, DRILL, PUNK, DISCO, JAZZ, SYNTHWAVE, LOFI, HARDBASS }

const NAMES: Array[String] = [
	"Radio Oritopia FM (pop)", "Hajnówka Ninja Beats (drill)", "Puszcza FM (disco polo)",
	"Cytrynowy Demon FM (punk)", "Gustaw Chiny Radio (slop jazz)", "Ulung Podcast FM (synthwave)",
	"Chillzone Lo-Fi (for studying and heists)", "Sojuz Hardbass", "Police Scanner", "Radio Off",
]
const STYLES: Array[int] = [Style.POP, Style.DRILL, Style.DISCO, Style.PUNK, Style.JAZZ, Style.SYNTHWAVE, Style.LOFI, Style.HARDBASS]
const BPM: Array[float] = [148.0, 142.0, 128.0, 172.0, 104.0, 116.0, 82.0, 152.0]
const MINOR: Array[float] = [0.3, 0.9, 0.2, 0.6, 0.4, 0.7, 0.5, 0.8]
const SCANNER := 8
const OFF := 9

const ARTISTS: Array[String] = [
	"Ibuczki", "Staszek Igraszek", "Pan Fryteczek", "Mangetsuu", "Kuno Mario", "Gimper", "Misterix",
	"Dreamcia", "BlueBrine", "MokryKot", "Cytrynowy Demon", "Wojti2000", "Marcin4007", "Nrgeek", "Ryfek",
	"Kolega Ignacy", "Króliś", "Neon Boi", "Doblocwel", "Zielodziarz", "Obserwatoruch", "Mruczek",
	"Gruszka", "Floppa", "Komar", "El Serpento", "Babcia Rosołowa", "Tukan i 7 Bencwałów", "Kadet Kirko", "Piggy",
]
const TITLES: Array[String] = [
	"They Stole My Fish", "Yo Yo", "Orange Soda at 3 AM", "Krupnik and Me", "The Goose Screams",
	"Stąporków Radiator", "Gorgonzola Cheesecake", "Chillzone", "Pestkowice at Night", "Burger Joint",
	"Cat on SpeedBuilders", "Egg Wash", "Whatever", "Just Walking", "Fucking Nice (Radio Edit)",
	"So Fucking True", "Mushroom House", "Musor Drop", "New Year's Eve Bomb", "Starbound Era",
	"Kutno Exists", "12 Fortnite Street", "Milk for Albania", "Meksykańska Street", "Late for Shinri",
	"Forest Fox", "Bison in the Mirror", "Chives", "Toucans and Grudziądz", "This Server Sucks",
	"Much Ado About Nothing", "Calling Jesus 3 AM", "Gustaw Cooks Slop", "Aliens vs. Aztecs",
	"Rospuda Crisis", "Building Block Pistol", "Off-the-Charts Opsec", "Nano Values", "Lecture (Club Mix)",
	"Byczków Center", "Grindcore in Grudziądz", "Sony Ericsson Ringtone 2006", "Obra Dinn Multiplayer",
	"Dejvonia", "Kraków Crashed", "Ghost of Early Ulung", "Yogurt from Drive", "Little Ball",
]


static func track_name(seed_value: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var artist := ARTISTS[rng.randi_range(0, ARTISTS.size() - 1)]
	var title := TITLES[rng.randi_range(0, TITLES.size() - 1)]
	return "%s - %s" % [artist, title]


static func cycle(station: int, direction: int, police: bool) -> int:
	var next := posmod(station + direction, NAMES.size())
	if next == SCANNER and not police:
		next = posmod(next + direction, NAMES.size())
	return next


static func tune(vehicle: Vehicle, rng: RandomNumberGenerator) -> int:
	if vehicle.radio_station < 0:
		vehicle.radio_station = SCANNER if vehicle.police else rng.randi_range(0, STYLES.size() - 1)
	return vehicle.radio_station


static func retune(vehicle: Vehicle, direction: int) -> int:
	vehicle.radio_station = cycle(vehicle.radio_station, direction, vehicle.police)
	return vehicle.radio_station
