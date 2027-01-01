class_name SetupHelp
extends RefCounted
## What each setting on the Setup screen is for, in plain words. These are the general rules of car setup, not
## measurements of this car; what the simulation does and leaves out comes from the setting's own data file.

const TABS := [["drive", "Gears and drive"], ["tyres", "Tyres and brakes"], ["chassis", "Chassis"], ["dampers", "Dampers"], ["air", "Wings"], ["weight", "Fuel and weight"]]

## Part of the setting's id -> [tab, short name, what it is, towards the left, towards the right]. The first match counts.
## The arrows go from the first text to the second.
const ABOUT := [
	["final_drive", "drive", "Final drive", "The last pair of gears before the wheels. It changes all gears at once.",
		"Longer: a higher top speed and calmer gears, but it pulls less.", "Shorter: pulls harder in every gear, but the engine runs out of revs sooner."],
	["diff_power", "drive", "Differential lock, on the power", "How firmly the two driven wheels are held together while you accelerate.",
		"More open: turns in easily, but the inner wheel can spin.", "Tighter: both wheels push, so more drive out of bends, but it slides more easily."],
	["diff_coast", "drive", "Differential lock, off the power", "How firmly the two driven wheels are held together when you lift off or brake.",
		"More open: turns into the bend more willingly.", "Tighter: steadier when you lift off, but it wants to go straight on."],
	["brake_force", "tyres", "Brake strength", "How hard the brakes bite with the pedal right down.",
		"Lighter: the wheels lock less easily, so it is easier without ABS.", "Stronger: less pedal needed, but the wheels lock sooner."],
	["_brakes", "tyres", "Brake balance", "How the braking is shared between the front and rear wheels.",
		"To the front: steadier, but the front wheels lock first and the car runs straight on.", "To the rear: helps the car turn while braking, but the tail can come round."],
	["tune_steering", "chassis", "Steering speed", "How much the front wheels turn for each turn of the steering wheel.",
		"Slower: calmer and more exact at speed.", "Quicker: less arm work in hairpins and slides, but nervous at speed."],
	["toe_front", "chassis", "Toe", "Whether the front wheels point slightly in or out, seen from above.",
		"Out: the car turns in more quickly, but wanders a little on the straight.", "In: calmer on the straight, slower to turn in."],
	["toe_rear", "chassis", "Toe", "Whether the rear wheels point slightly in or out, seen from above.",
		"Out: the tail helps the car turn, and lets go sooner.", "In: the tail stays put, above all on the power."],
	["spring_balance", "chassis", "Spring balance", "Moves stiffness between the front and rear springs.",
		"Stiffer front: runs wide sooner, but is steadier.", "Stiffer rear: turns more, and the tail moves sooner."],
	["rake", "chassis", "Nose up or down", "Tilts the car by setting one end higher than the other.",
		"Nose down: a little more weight towards the front wheels.", "Nose up: a little more weight towards the rear wheels."],
	["springs", "chassis", "Springs", "How much the car gives when weight moves onto a wheel.",
		"Softer: more grip on bumps, but it leans and dives more.", "Stiffer: answers sooner and leans less, but it skips on bumps."],
	["front_bar", "chassis", "Front anti-roll bar", "A spring between the two front wheels that holds the car flat in bends.",
		"Softer: more grip at the front, so the car turns in more.", "Stiffer: less grip at the front, so the car runs wide sooner but feels steadier."],
	["rear_bar", "chassis", "Rear anti-roll bar", "A spring between the two rear wheels that holds the car flat in bends.",
		"Softer: more grip at the rear, so the tail stays put.", "Stiffer: less grip at the rear, so the tail moves sooner and the car turns more."],
	["wing_front", "air", "Front wing angle", "How steeply the front wing stands in the wind. It only works at speed.",
		"Flatter: less drag, and less grip at the front in fast bends.", "Steeper: more grip at the front in fast bends, and a little more drag."],
	["wing_rear", "air", "Rear wing angle", "How steeply the rear wing stands in the wind. It only works at speed.",
		"Flatter: a higher top speed, and a looser tail in fast bends.", "Steeper: a steadier tail in fast bends, but slower on the straight."],
	["bump_all", "dampers", "Compression", "Slows the wheels as they move up into the body, over a bump or when weight arrives.",
		"Softer: follows bumps better, but the body moves more.", "Harder: the car answers sooner, but it can skip over bumps."],
	["rebound_all", "dampers", "Rebound", "Slows the wheels as they move back down, when weight leaves.",
		"Softer: the wheels get back to the road sooner, but the body can float.", "Harder: holds the body down, but over a row of bumps the wheels may not come back in time."],
	["tune_ballast", "weight", "Extra weight", "Weight carried in the middle of the car, to even out a race between friends.",
		"Less: lighter and quicker.", "More: slower to speed up, stop and turn."],
	["tyre_pressure", "tyres", "Tyre pressure", "How hard the tyre is pumped up once it is warm.",
		"Lower: softer and slower to answer, drags more. Too low wears the edges.", "Higher: sharper to answer. Too high wears the middle of the tread."],
	["brake_bias", "tyres", "Rear brake share", "How much of the braking the rear wheels do.",
		"Less at the rear: steadier under braking, but the front wheels lock first and the car runs straight on.", "More at the rear: helps the car turn while braking, but the tail can come round."],
	["ride_height", "chassis", "Ride height", "How far the body sits above the road.",
		"Lower: less weight moves about in bends, but there is less room before the suspension hits its stops.", "Higher: more room for bumps and kerbs, but the car leans more."],
	["coilover_height", "chassis", "Ride height", "How far the body sits above the road.",
		"Lower: less weight moves about in bends, but there is less room before the suspension hits its stops.", "Higher: more room for bumps and kerbs, but the car leans more."],
	["front_arb", "chassis", "Anti-roll bar", "A spring between the two front wheels that holds the car flat in bends.",
		"Softer: more grip at the front, so the car turns in more.", "Stiffer: less grip at the front, so the car runs wide sooner but feels steadier."],
	["rear_arb", "chassis", "Anti-roll bar", "A spring between the two rear wheels that holds the car flat in bends.",
		"Softer: more grip at the rear, so the tail stays put, also on the power.", "Stiffer: less grip at the rear, so the tail moves sooner and the car turns more."],
	["toe", "chassis", "Toe", "Whether the wheels point slightly in or out, seen from above.",
		"None: rolls most freely.", "Out at the front and in at the rear: quicker to turn in and steadier at the back, with a little more drag and tyre wear."],
	["camber", "chassis", "Camber", "How far the top of the wheel leans in.",
		"More lean: more grip in bends, less when braking.", "Less lean: the tyre stands flat on the straight."],
	["damper_curve", "dampers", "Damper type", "How the damper's force grows as the wheel moves faster.",
		"Straight line: force grows evenly.", "Published curve: firm when the body moves slowly, softer over kerbs."],
	["damper_compression", "dampers", "Compression", "Slows the wheel as it moves up into the body, over a bump or when weight arrives.",
		"Softer: follows bumps better, but the body moves more.", "Harder: the car answers sooner, but it can skip over bumps."],
	["damper_rebound", "dampers", "Rebound", "Slows the wheel as it moves back down, when weight leaves.",
		"Softer: the wheel gets back to the road sooner, but the body can float.", "Harder: holds the body down, but over a row of bumps the wheel may not come back in time."],
	["dampers", "dampers", "Dampers", "One knob for how hard the dampers slow the wheels, both ways.",
		"Softer: follows bumps better, but the body moves more.", "Harder: the car answers sooner, but it can skip over bumps."],
	["fuel", "weight", "Fuel load", "The petrol in the tank at the start. A litre weighs about three quarters of a kilo.",
		"Less: a lighter car that is quicker everywhere, with fewer laps before it runs dry.", "More: more laps, and more weight to carry."],
	["ballast", "weight", "Ballast", "Lead plates that bring a light car up to the weight the rules ask for.",
		"Less: lighter and quicker, if the rules allow it.", "More: heavier, slower to stop and to turn."],
]
## Settings whose data lists them in another order than low to high.
const ORDER := {"front_arb": ["disconnected", "soft", "medium", "stiff"], "rear_arb": ["disconnected", "connected"]}
const BACKWARDS := ["coilover_height", "seven_ride_height", "rally_ride_height", "seven_fuel", "seven_brake_bias"]


static func of(id: String) -> Dictionary:
	for a: Array in ABOUT:
		if id.contains(a[0]):
			return {"tab": a[1], "name": a[2], "what": a[3], "less": a[4], "more": a[5]}
	return {"tab": "chassis", "name": "", "what": "", "less": "", "more": ""}


## "Front", "Rear" or "" for a setting that belongs to one end of the car.
static func end(id: String) -> String:
	if id.ends_with("_front") or id == "front_arb":
		return "Front"
	return "Rear" if id.ends_with("_rear") or id.ends_with("rear_arb") else ""


## The options of a row from low to high.
static func sorted(id: String, options: Array) -> Array:
	var out := options.duplicate()
	if ORDER.has(id):
		var o: Array = ORDER[id]
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return o.find(a.id) < o.find(b.id))
	elif id in BACKWARDS:
		out.reverse()
	return out
