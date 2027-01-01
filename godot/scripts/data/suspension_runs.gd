class_name SuspensionRuns
## Suspension reports of past off-road runs (ADR-210), so that one setup can be held against another: the last runs of every challenge in
## user://suspension_runs.json.  A run: {score, time, setup, car, weather, date, report} with report as SimVehicleAdapter.SuspensionReport.

const PATH := "user://suspension_runs.json"
const KEEP := 20                    ## runs per challenge


static func all(event_id: String, path := PATH) -> Array:
	return SaveStore.read(path).get(event_id, [])


static func add(event_id: String, run: Dictionary, path := PATH) -> void:
	var d := SaveStore.read(path)
	var list: Array = d.get(event_id, [])
	list.append(run)
	d[event_id] = list.slice(-KEEP)
	SaveStore.write(path, d)


static func _pair(v: Array, from: int, how: Callable) -> float:
	return how.call(float(v[from]), float(v[from + 1]))


## Rows for the result screen: [what, figure, -1 less is better / +1 more / 0 neither, text].
static func rows(r: Dictionary) -> Array:
	var most := func(a: float, b: float) -> float: return maxf(a, b)
	var sum := func(a: float, b: float) -> float: return a + b
	var out := []
	for e: Array in [["Front", 0], ["Rear", 2]]:
		var t := maxf(_pair(r.travel, e[1], most), 0.0)
		out.append([e[0] + " bump travel used", t, 0, "%d %%" % roundi(100.0 * t) if t < 1.0 else "all"])
	for e: Array in [["Front", 0], ["Rear", 2]]:
		var k := _pair(r.stops, e[1], sum)
		out.append([e[0] + " hits on the stops", k, -1, str(int(k))])
	out.append(["Floor on the ground", float(r.floor), -1, "%d times" % int(r.floor) if int(r.floor) != 1 else "once"])
	var light := 0.0
	for x: float in r.light:
		light += x * 0.25
	out.append(["Wheels without grip", light, -1, "%d %% of the time" % roundi(100.0 * light)])
	out.append(["Longest flight", float(r.flight_s), 0, "%.2f s" % r.flight_s])
	out.append(["Hardest landing", float(r.hardest_g), -1, "%.1f g" % r.hardest_g])
	out.append(["Shaking", float(r.shake_g), -1, "%.2f g" % r.shake_g])
	return out


## What to try next, the most useful first, two lines at most. Plain rules of thumb (ASSUMED), not a calculation.
static func advice(r: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var front := int(r.stops[0]) + int(r.stops[1])
	var rear := int(r.stops[2]) + int(r.stops[3])
	var light := 0.0
	for x: float in r.light:
		light += x * 0.25
	var used := 0.0
	for x: float in r.travel:
		used = maxf(used, x)
	if int(r.floor) > 0 and int(r.floor) * 2 >= front + rear:
		out.append("The floor hits the ground. Raise the ride height first.")
	if front + rear > 0:
		var end := "The front hits its" if front > rear * 2 else ("The rear hits its" if rear > front * 2 else "Both ends hit their")
		out.append(end + " bump stops. More ride height, stiffer springs or more bump damping there will help.")
	if light > 0.18:
		out.append("The wheels lose the ground for %d %% of the time. Softer springs or less damping let them follow it." % roundi(100.0 * light))
	if used < 0.6 and out.is_empty():
		out.append("Plenty of travel is left. Softer springs would follow the ground better, or you can go faster.")
	if out.is_empty():
		out.append("The suspension copes well here. Go faster, or try a harder challenge.")
	return out.slice(0, 2)
