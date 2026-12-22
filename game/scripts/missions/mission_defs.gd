class_name MissionDefs
extends RefCounted

const GIVERS := {
	"wiktor": {"name": "Wiktor", "at": ["spawn", 25.0, 60.0]},
}


static func list() -> Array:
	return [
		{
			"id": "wheels", "title": "Second Hand", "giver": "wiktor", "after": "",
			"spots": {"car": ["giver", 220.0, 420.0], "drop": ["giver", 0.0, 0.0]},
			"steps": [
				{"do": "talk", "lines": [
					["Wiktor", "You're the one they pulled out of the river at dawn. Nobody here knows your face. Good."],
					["Wiktor", "I fix cars. Sometimes the cars aren't mine yet."],
					["Wiktor", "There's a grey sedan parked across town. Bring it here before the owner wakes up. Don't scratch it."],
				]},
				{"do": "car", "key": "car", "at": "car", "color": Color(0.55, 0.56, 0.58), "variant": 0, "protect": true},
				{"do": "enter", "key": "car", "text": "Get into the grey car."},
				{"do": "goto", "at": "drop", "need": "car", "stop": true, "time": 240.0, "text": "Bring the car to Wiktor's garage."},
				{"do": "release", "key": "car"},
				{"do": "pay", "n": 450},
				{"do": "talk", "lines": [
					["Wiktor", "Clean work. Leave it. By tonight it belongs to someone else."],
					["Wiktor", "Come back when you need money. Everyone here does."],
				]},
			],
		},
		{
			"id": "envelope", "title": "The Envelope", "giver": "wiktor", "after": "wheels",
			"spots": {"env": ["Wasilków", 20.0, 90.0], "drop": ["Choroszcz", 10.0, 80.0]},
			"steps": [
				{"do": "talk", "lines": [
					["Wiktor", "An envelope is waiting for you in Wasilków. Don't open it."],
					["Wiktor", "Take it to a man in Choroszcz. He'll be standing by the gate. He always is."],
				]},
				{"do": "gang", "key": "g", "at": "env", "n": 2, "w": [WeaponDefs.FISTS, WeaponDefs.PISTOL], "aggro": 28.0},
				{"do": "item", "key": "env", "at": "env", "label": "ENVELOPE", "text": "Pick up the envelope in Wasilków."},
				{"do": "goto", "at": "drop", "time": 300.0, "text": "Deliver the envelope to Choroszcz."},
				{"do": "pay", "n": 800},
				{"do": "talk", "lines": [
					["Courier", "You're late. The ones who fall through are always late."],
					["Courier", "Tell Wiktor the river is rising again."],
				]},
			],
		},
		{
			"id": "debts", "title": "Old Debts", "giver": "wiktor", "after": "envelope",
			"spots": {"debt": ["Supraśl", 10.0, 70.0], "bag": ["spot:debt", 3.0, 8.0], "drop": ["giver", 0.0, 0.0]},
			"steps": [
				{"do": "talk", "lines": [
					["Wiktor", "Three men in Supraśl owe me for a car. It burned with its owner inside."],
					["Wiktor", "They won't pay with words. Bring back what they owe."],
				]},
				{"do": "gang", "key": "t", "at": "debt", "n": 3, "w": [WeaponDefs.PISTOL, WeaponDefs.FISTS, WeaponDefs.PISTOL], "aggro": 35.0},
				{"do": "kill", "key": "t", "text": "Deal with the debtors in Supraśl."},
				{"do": "item", "key": "bag", "at": "bag", "label": "CASH", "text": "Take the money."},
				{"do": "goto", "at": "drop", "text": "Bring the money to Wiktor."},
				{"do": "pay", "n": 1500},
				{"do": "talk", "lines": [
					["Wiktor", "All of it. You didn't even count it first."],
					["Wiktor", "People like you don't last here. But while you do, I have work."],
				]},
			],
		},
	]
