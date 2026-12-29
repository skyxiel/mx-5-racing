class_name DronePanel
extends CanvasLayer
## What is written over the drone's picture: state at the top left, time line and buttons at the bottom. View (H) takes it all away.

const PAD := {"play": "A", "leave": "B", "lock": "X", "mode": "Y", "slow": "LB", "back": "RB", "help": "View", "photo": "Menu", "shot": "Right stick click"}
const KEYS := {"play": "Space", "leave": "Esc", "lock": "X", "mode": "M", "slow": "Z", "back": "C", "help": "H", "photo": "P", "shot": "F10"}

var replay: DroneReplay
var _root: Control
var _title: Label
var _state: Label
var _bar: ProgressBar
var _time: Label
var _help: Label
var _bottom: Control
var _due := 0


func _init(of: DroneReplay) -> void:
	replay = of
	layer = 12


func _ready() -> void:
	_root = Control.new()
	_root.theme = Ui.theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.66), 4, 14))
	top.position = Vector2(24, 24)
	_root.add_child(top)
	var tv := Ui.vbox(top, 2)
	_title = Ui.label(tv, "", 24)
	_state = Ui.label(tv, "", 18, Ui.DIM)
	var low := PanelContainer.new()
	low.add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.66), 4, 14))
	_root.add_child(low)
	low.grow_vertical = Control.GROW_DIRECTION_BEGIN
	low.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 24)
	_bottom = low
	var lv := Ui.vbox(low, 6)
	var row := Ui.hbox(lv, 14)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 8
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_bar)
	_time = Ui.label(row, "", 18)
	_help = Ui.para(lv, "", 17, Ui.TEXT)


## Everything, or nothing for a clean recording.
func next_view() -> void:
	_root.visible = not _root.visible


func refresh() -> void:
	if not _root.visible:
		return
	_due -= 1
	if _due > 0:
		return
	_due = 6                                 # ten times a second is enough to read
	var r := replay
	var f := r.flight
	var tape: RefCounted = r.drive.tape
	_bar.max_value = maxf(tape.LengthS, 0.01)
	_bar.value = r.t - tape.StartS
	_time.text = "%s / %s" % [clock(r.t - tape.StartS), clock(tape.LengthS)]
	var s := Game.settings
	if r.photo:
		_title.text = "Photo mode"
		_state.text = "Look: %s   Blur: %s   Zoom: %d°" % [DroneReplay.LOOKS[r.look_at][0], "on" if r.blur else "off", roundi(r.fov)]
	else:
		_title.text = "Drone: %s" % ("easy" if f.easy else "real FPV")
		_state.text = "%s   %d %s   lens %d°%s" % [("locked on the car" if f.locked else "free") if f.easy else "camera tilt %d°" % roundi(f.tilt),
			roundi(s.speed_value(f.speed())), "mph" if s.mph() else "km/h", roundi(r.fov),
			"" if r.playing and r.slow == 0 else ("   1/%d speed" % roundi(1.0 / DroneReplay.SPEEDS[r.slow]) if r.playing else "   paused")]
	_help.text = help(r.photo, f.easy, f.locked, PadDevice.on_pad)


static func clock(x: float) -> String:
	return "%d:%04.1f" % [int(x / 60.0), fmod(x, 60.0)]


static func help(photo: bool, easy: bool, locked: bool, pad: bool) -> String:
	var k := PAD if pad else KEYS
	var left := "Left stick" if pad else "W A S D"
	var right := "Right stick" if pad else "Arrows"
	var dials := "D-pad up / down: %s" if pad else "Page up / down: %s"
	var zoom := "D-pad left / right: zoom" if pad else "- / =: zoom"
	var wind := "LT / RT: rewind, forward" if pad else "Q / E: rewind, forward"
	var out := PackedStringArray()
	if photo:
		out = PackedStringArray(["%s: height, turn" % left, "%s: move" % right, dials % "look up and down", zoom, "%s / %s: lean" % [k.slow, k.back], wind, "%s: aim at the car" % k.lock,
			"%s: next look" % k.mode, "%s: take the photo" % k.play, "%s: drone" % k.photo])
	else:
		out = PackedStringArray(["%s: height%s" % [left, "" if easy and locked else ", turn"] if easy else "%s: throttle, turn" % left,
			("%s: round the car, nearer, further" if locked else "%s: move") % right if easy else "%s: tip and roll" % right,
			zoom, wind, "%s: play, pause" % k.play, "%s: slow motion" % k.slow, "%s: bring the drone back" % k.back])
		if not (easy and locked):
			out.append(dials % ("look up and down" if easy else "camera tilt"))
		if easy:
			out.append("%s: %s the car" % [k.lock, "let go of" if locked else "lock on"])
		out.append("%s: %s" % [k.mode, "real FPV" if easy else "easy flying"])
		out.append("%s: photo mode" % k.photo)
	out.append("%s: %s" % [k.shot, "blur" if photo else "picture"])
	out.append("%s: hide this" % k.help)
	out.append("%s: leave" % k.leave)
	# No line break inside an item.
	return "     ".join(Array(out).map(func(x: String) -> String: return x.replace(" ", "\u00a0")))
