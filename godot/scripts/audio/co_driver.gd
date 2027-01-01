class_name CoDriver
extends Node
## The co-driver on a rally stage (ADR-180): reads the pace notes aloud, each far enough ahead to act on. Made from the stage's own
## notes and road: "left 3, long", "60", "into", "over crest". Phrases are files in VOICE, made by tools/audio/make_codriver_voice.py.

const VOICE := "res://godot/assets/audio/codriver/%s.ogg"
const LEADS := {"early": 3.6, "normal": 2.4, "late": 1.4}   ## [s] from the last word to the corner
const TIMINGS := [["off", "Off"], ["early", "Early"], ["normal", "Normal"], ["late", "Late"]]
const SHORT_S := 0.8            ## [s] with less time than this left after the words, only the corner itself is said
const SLOW := 10.0              ## [m/s] timing for a car that is slower than this, or standing at the start
const INTO_M := 20.0            ## [m] corners closer together than this: "into"
const DISTANCES := [30, 40, 50, 60, 80, 100, 120, 150, 200, 250, 300, 400, 500]
const CREST_SPAN := 16.0        ## [m] before and after the top
const CREST_BEND := 0.08        ## change of slope over the top that is worth a word
const SHAPE_MIN_M := 30.0       ## [m] shorter corners are neither long nor change their shape
const SHAPE_RATIO := 1.5        ## bend of one half of the corner against the other

var calls: Array[Dictionary] = []   ## {s, end, words, short}: what there is to say, in order
var said := PackedStringArray()     ## every phrase spoken since the last start, for the self-test
var _next := 0
var _queue: Array[String] = []
var _clips := {}
var _player := AudioStreamPlayer.new()


func _init() -> void:
	name = "CoDriver"
	add_child(_player)
	_player.finished.connect(_speak)


## Only real rally stages have a co-driver: hill climbs and mountain passes are driven alone.
static func rides_on(course_id: String) -> bool:
	return Courses.STAGES.any(func(c: Dictionary) -> bool: return c.id == course_id) or UkStages.ids("rally").any(func(id: String) -> bool: return course_id == id + "_v1")


static func timing() -> String:
	return String(Game.settings.get_value("gameplay", "codriver"))


## Adds to every note of the stage what the road does there: "shape" ("tightens", "opens", "long", "") and "crest".
static func read_road(track: TrackGeometry, notes: Array) -> Array:
	var out := notes.duplicate(true)
	var tops := crests(track)
	for n: Dictionary in out:
		n.shape = _shape(track, n)
		n.crest = tops.any(func(s: float) -> bool: return s > float(n.s_m) - 10.0 and s < float(n.end_s_m))
	return out


static func crests(track: TrackGeometry) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var k := maxi(roundi(CREST_SPAN / (track.s_values[1] - track.s_values[0])), 1)
	var best := 0.0
	for i in range(k, track.size() - k):
		var p := track.points
		var up := (p[i].y - p[i - k].y) / (track.s_values[i] - track.s_values[i - k])
		var down := (p[i + k].y - p[i].y) / (track.s_values[i + k] - track.s_values[i])
		var bend := up - down
		if bend < CREST_BEND or track.s_values[i] < 0.0:
			continue
		if not out.is_empty() and track.s_values[i] - out[-1] < 2.0 * CREST_SPAN:   # the same top: keep its sharpest point
			if bend > best:
				best = bend
				out[-1] = track.s_values[i]
			continue
		best = bend
		out.append(track.s_values[i])
	return out


## Compares how far the road turns in the first and the last half of a corner.
static func _shape(track: TrackGeometry, n: Dictionary) -> String:
	var a := float(n.s_m)
	var b := float(n.end_s_m)
	if b - a >= SHAPE_MIN_M:
		var at := [_heading(track, a), _heading(track, (a + b) * 0.5), _heading(track, b)]
		var first := absf(angle_difference(at[0], at[1]))
		var last := absf(angle_difference(at[1], at[2]))
		if last > SHAPE_RATIO * first:
			return "tightens"
		if first > SHAPE_RATIO * last:
			return "opens"
	return "long" if bool(n.long) else ""


static func _heading(track: TrackGeometry, s: float) -> float:
	var t := track.tangents[mini(track.s_values.bsearch(s), track.size() - 1)]
	return atan2(-t.x, -t.z)


## The nearest distance that has a phrase; "" when it is too short for one.
static func distance_word(m: float) -> String:
	if m < (INTO_M + DISTANCES[0]) * 0.5:
		return ""
	var best: int = DISTANCES[0]
	for d: int in DISTANCES:
		if absf(d - m) < absf(best - m):
			best = d
	return "d_%d" % best


## notes: from read_road.
func prepare(track: TrackGeometry, notes: Array) -> void:
	calls.clear()
	for n: Dictionary in notes:
		var corner := "%s_%d" % [n.dir, int(n.grade)]
		var words: Array[String] = [corner if n.shape == "" else corner + "_" + String(n.shape)]
		if n.crest:
			words.push_front("over_crest")
		calls.append({"s": float(n.s_m), "end": float(n.end_s_m), "words": words, "short": corner})
	for s in crests(track):
		if s < track.finish_s and not notes.any(func(n: Dictionary) -> bool: return s > float(n.s_m) - 10.0 and s < float(n.end_s_m)):
			calls.append({"s": s, "end": s, "words": ["over_crest"] as Array[String], "short": "over_crest"})
	calls.append({"s": track.finish_s, "end": track.finish_s, "words": ["finish"] as Array[String], "short": "finish"})
	calls.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.s < b.s)
	for c in calls:
		for w: String in c.words + [c.short]:
			_clip(w)
	restart()


## Ready to read the stage from its start.
func restart() -> void:
	_next = 0
	said.clear()
	hush()


func hush() -> void:
	_queue.clear()
	_player.stop()


func talking() -> bool:
	return _player.playing or not _queue.is_empty()


## The first corner, read while the lights count down.
func first_call() -> void:
	if timing() != "off" and _next == 0 and not calls.is_empty():
		say(_words(0, 0.0))
		_next = 1


## Every frame of a run: says the next call once it is time.
func follow(s: float, speed: float) -> void:
	while _next < calls.size() and calls[_next].s < s:      # too late to be of use
		_next += 1
	if timing() == "off" or _next >= calls.size() or talking():
		return
	var words := _words(_next, s)
	var left: float = (float(calls[_next].s) - s) / maxf(speed, SLOW)
	if left > float(LEADS.get(timing(), LEADS.normal)) + seconds(words):
		return
	if left < seconds(words) + SHORT_S:
		words = [calls[_next].short]
	say(words)
	_next += 1


## What to say for call k with the car at s: how far it is from the corner before (or from the car, once past that), then the corner.
func _words(k: int, s: float) -> Array[String]:
	var c := calls[k]
	var from := s if k == 0 else maxf(s, float(calls[k - 1].end))
	var gap := float(c.s) - from
	var out: Array[String] = []
	var d := distance_word(gap)
	if d != "":
		out.append(d)
	elif k > 0 and float(c.s) - float(calls[k - 1].end) < INTO_M and s < float(calls[k - 1].end):
		out.append("into")
	out.append_array(c.words)
	return out


func seconds(words: Array[String]) -> float:
	var t := 0.0
	for w in words:
		t += _clip(w).get_length()
	return t


func say(words: Array[String]) -> void:
	_queue.append_array(words)
	if not _player.playing:
		_speak()


func _speak() -> void:
	if _queue.is_empty():
		return
	var w: String = _queue.pop_front()
	said.append(w)
	var volume := float(Game.settings.get_value("sound", "codriver"))
	_player.volume_db = linear_to_db(maxf(volume, 0.001))
	_player.stream = _clip(w)
	_player.play()


func _clip(w: String) -> AudioStream:
	if not _clips.has(w):
		_clips[w] = load(VOICE % w)
	return _clips[w]


## Put back on the stage after getting stuck: the notes go on from there.
func put_back(s: float) -> void:
	hush()
	_next = 0
	while _next < calls.size() and calls[_next].s < s:
		_next += 1
	remark(["back_1", "back_2"].pick_random())


func finished(counts: bool) -> void:
	hush()
	remark(["done_1", "done_2"].pick_random() if counts else "done_cut")


func remark(w: String) -> void:
	if timing() != "off":
		say([w])
