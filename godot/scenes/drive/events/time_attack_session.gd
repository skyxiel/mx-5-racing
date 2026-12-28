class_name TimeAttackSession
extends EventSession
## Time attack: an out lap, then a few timed laps of which the best counts. Laps are LapTimer's and TimeTrial's, so they
## are also in the records of the circuit.

var laps: Array = []               ## [seconds, counts, why not]
var _seen := 0


func start() -> void:
	super.start()
	var i := drive._index_at_s(drive.track.length - float(drive._circuit.grid_before))
	drive.spawner._place(drive.track.points[i], drive.track.tangents[i])
	laps = []
	_seen = drive.tt.recorded_laps     # after placing: that closes a lap in progress
	drive.laps.computer.find_quietly()
	drive.hud.show_message("Out lap. Then %d timed laps, the best one counts" % int(ev.laps), 5.0)


func step(dt: float) -> void:
	super.step(dt)
	if over or drive.tt.recorded_laps == _seen:
		return
	_seen = drive.tt.recorded_laps
	var l := drive.tt.last_lap
	laps.append([float(l.lap_time_s), bool(l.valid), String(l.invalid_reason)])
	if laps.size() >= int(ev.laps):
		end()


func score() -> float:
	var best := -1.0
	for l: Array in laps:
		if l[1] and (best < 0.0 or l[0] < best):
			best = l[0]
	return best


func state_text() -> String:
	if over:
		return "Time attack: finished"
	if drive.timer.lap_number <= 0 and laps.is_empty():
		return "Out lap: warm the tyres"
	return "Timed lap %d of %d" % [mini(laps.size() + 1, int(ev.laps)), int(ev.laps)]


func result_lines() -> Array:
	var out := []
	for k in laps.size():
		out.append("Lap %d   %s%s" % [k + 1, Ui.time(laps[k][0]), "" if laps[k][1] else "   does not count: " + String(ResultsScreen.REASONS.get(laps[k][2], laps[k][2]))])
	return out
