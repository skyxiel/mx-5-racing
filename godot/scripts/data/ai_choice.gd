class_name AiChoice
extends RefCounted
## How good the computer drivers are and how they behave (ADR-260), and the player's own skill number, which grows out of the races
## driven. Same scale for both: about 27 is the level Easy, 54 Medium, 76 Hard and 92 Expert.

const PATH := "user://driver_skill.json"
const START := 45.0                ## a player nobody has measured yet
const LEAST := 8                   ## stretches of clean road before a race says anything
const OWN := [["custom", "A skill number I set"], ["adaptive", "Match my pace"]]
const CHALLENGES := [["low", "Low: I should win"], ["even", "Medium: as quick as me"], ["high", "High: quicker than me"]]
const MANNERS := [["aggression", "Aggression"], ["patience", "Patience"], ["clean", "Clean racing"]]
const TEXTS := {
	"aggression": ["They wait for a gap nobody could miss.", "They pass when they have the speed for it.", "They dive for the inside under braking and cover it when you attack."],
	"patience": ["Stuck behind you for a few seconds, they start to push.", "They follow for a quarter of a minute before they push.", "They follow for more than a minute if they have to."],
	"clean": ["They lean on you, brake late behind you and do not move over.", "They leave room, and let a leader past.", "They leave plenty of room and back out when it gets tight."],
}
const SETS := [["Gentle", {"aggression": 20, "patience": 80, "clean": 90}], ["Balanced", {"aggression": 50, "patience": 50, "clean": 50}],
	["Hard but fair", {"aggression": 85, "patience": 30, "clean": 75}], ["No mercy", {"aggression": 100, "patience": 0, "clean": 10}]]

static var path := PATH            ## the self-test has its own


static func levels() -> Array:
	return Array(RaceSession.RaceGridScript.Levels()) + OWN


static func own(level: String) -> bool:
	return level in ["custom", "adaptive"]


static func value(key: String) -> Variant:
	return Game.settings.get_value("race", key)


## One of the four levels, for events that are tables of times: the nearest one to what is chosen.
static func named() -> String:
	var l := String(value("level"))
	if not own(l):
		return l
	return RaceSession.RaceGridScript.NearestLevel(float(value("skill")) if l == "custom" else skill())


## What the slider does where it stands.
static func says(key: String, v: float) -> String:
	return TEXTS[key][0 if v < 34.0 else (1 if v <= 66.0 else 2)]


## Gives the race what is chosen here. Also while it runs.
static func tell(grid: Node) -> void:
	grid.SetManners(float(value("aggression")), float(value("patience")), float(value("clean")))


## Before the cars are added: what "custom" and "adaptive" mean in this race.
static func prepare(grid: Node, level: String) -> void:
	tell(grid)
	grid.SetOwnLevel(float(value("skill")), skill(), String(value("challenge")), level == "adaptive")


static func measured() -> bool:
	return int(SaveStore.read(path).get("races", 0)) > 0


## The player's skill number.
static func skill() -> float:
	return float(SaveStore.read(path).get("skill", START))


## A race is over: its number moves the player's own, a lot at first and a quarter of the way later.
static func add_race(number: float) -> float:
	var d := SaveStore.read(path)
	var n := int(d.get("races", 0))
	d["skill"] = lerpf(float(d.get("skill", number)), number, maxf(1.0 / (n + 1), 0.25))
	d["races"] = n + 1
	SaveStore.write(path, d)
	return float(d.skill)
