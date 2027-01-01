class_name CompareScreen
extends MenuScreen
## Our MX-5 next to the one in iRacing (ADR-210): choose own iRacing recordings, compare, read the table.
## Measuring is done in sim/Compare/ through GarageBridge; the screen only shows it.

const SHOWN := 8
const COLORS := {"same": Ui.GOOD, "close": Ui.WARN, "off": Ui.BAD, "missing": Ui.DIM}
const WORDS := {"same": "Same", "close": "Close", "off": "Different", "missing": "Not recorded"}

static var folder := ""                  ## tests point it elsewhere

var _chosen: Dictionary = {}             ## path -> true
var _files: Array = []
var _note: Label
var _go: Button
var _running := false


func build() -> void:
	_first = null
	_note = null
	_go = null
	var col := page("compare")
	var status: Dictionary = Game.garage.CompareStatus()
	_running = status.state == "running"
	if status.state == "done":
		_table(col, status)
	else:
		_choose(col, status)


## The car that is compared: the one in use when it is a Cup car, with its setup, else the standard Cup car.
static func our_car() -> Dictionary:
	if String(Game.garage_selection.get("base", "")) == "cup_2026":
		return Game.garage_selection
	return Game.garage.DefaultSelection("cup_2026", "cup")


func _choose(col: Node, status: Dictionary) -> void:
	var at: String = folder if folder != "" else Game.garage.RecordingsFolder()
	Ui.title(col, "Compare with iRacing", "Measures the MX-5 in your own iRacing recordings and ours in the same way, and shows what differs.")
	_files = Game.garage.Recordings(at, SHOWN)
	if _files.is_empty():
		Ui.para(col, "No recordings in %s yet." % at, Ui.SIZE_BODY, Ui.TEXT)
	else:
		Ui.section(col, "Your newest recordings")
		for f: Dictionary in _files:
			if _chosen.is_empty() and f.mx5:
				for g: Dictionary in _files:
					if g.mx5 and g.car == f.car:
						_chosen[g.path] = true
			var c := Ui.check_row(col, "%s at %s, %d min, %s" % [f.car, f.track, maxi(1, roundi(f.minutes)), f.date], _chosen.has(f.path), _pick.bind(String(f.path)))
			if _first == null:
				_first = c
	Ui.section(col, "How to record")
	Ui.para(col, "In iRacing, start a test drive with the MX-5 Cup. Press Alt+L before you leave the pits, and again when you have finished.", Ui.SIZE_BODY)
	Ui.para(col, "Centripetal Circuit: drive a steady circle, slowly faster until the car slides, once each way. Then some hard stops and quick left-right flicks.", Ui.SIZE_BODY)
	Ui.para(col, "Any circuit: a few laps, flat out through all the gears once, and both pedals up on a straight once.", Ui.SIZE_BODY)
	Ui.spring(col)
	_note = Ui.para(col, String(status.get("error", "")), Ui.SIZE_BODY, Ui.BAD)
	var foot := Ui.hbox(col, Ui.SPACE_M)
	var b := back_button(foot)
	_go = Ui.primary(Ui.button(foot, "Compare", _start, 220))
	Ui.button(foot, "Look again", _again, 180)
	if _first == null:
		_first = b
	_refresh()


func _pick(on: bool, path: String) -> void:
	if on:
		_chosen[path] = true
	else:
		_chosen.erase(path)
	_refresh()


func _refresh() -> void:
	_go.disabled = _running or _chosen.is_empty()


func _start() -> void:
	var wrong: String = Game.garage.StartCompare(PackedStringArray(_chosen.keys()), our_car())
	_running = wrong == ""
	_note.text = wrong
	_refresh()


func _process(_dt: float) -> void:
	if not _running:
		return
	var s: Dictionary = Game.garage.CompareStatus()
	if s.state == "running":
		_note.add_theme_color_override("font_color", Ui.TEXT)
		_note.text = "%s ..." % s.stage
	else:
		_again()


func _again() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	build()
	focus_first.call_deferred()


static func number(v: float, r: Dictionary) -> String:
	if not is_finite(v):
		return "-"
	return String.num(v, r.decimals).pad_decimals(r.decimals) + (" " + String(r.unit) if r.unit != "" else "")


static func summary(rows: Array) -> String:
	var n := {"same": 0, "close": 0, "off": 0, "missing": 0}
	for r: Dictionary in rows:
		n[r.verdict] += 1
	var text := "%d the same, %d close, %d different" % [n.same, n.close, n.off]
	return text + (", %d not in the recordings" % n.missing if n.missing > 0 else "")


func _table(col: Node, s: Dictionary) -> void:
	Ui.title(col, "Compare with iRacing", "%s, %s, %.0f min of driving, against our Cup car" % [s.car, s.tracks, maxf(1.0, s.minutes)])
	Ui.para(col, summary(s.rows), Ui.SIZE_HEADING, Ui.TEXT)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 36)
	grid.add_theme_constant_override("v_separation", 6)
	Ui.scroll(col, 420).add_child(grid)
	for h: String in ["", "iRacing", "Ours", "Difference", ""]:
		Ui.label(grid, h, Ui.SIZE_SMALL, Ui.DIM)
	var group := ""
	for r: Dictionary in s.rows:
		if r.group != group:
			group = r.group
			Ui.label(grid, group, Ui.SIZE_SMALL, Ui.ACCENT)
			for k in 4:
				Ui.label(grid, "", Ui.SIZE_SMALL)
		Ui.label(grid, r.label).custom_minimum_size.x = 400
		Ui.label(grid, number(r.theirs, r))
		Ui.label(grid, number(r.ours, r))
		Ui.label(grid, "%+.0f %%" % r.off if is_finite(r.off) else "")
		Ui.label(grid, WORDS[r.verdict] if r.verdict != "missing" or r.needs == "" else "Needs " + String(r.needs), Ui.SIZE_BODY, COLORS[r.verdict])
	Ui.para(col, "Same is within 3 %, close within 10 %.")
	var foot := Ui.hbox(col, Ui.SPACE_M)
	_first = back_button(foot)
	Ui.button(foot, "Copy the table", func() -> void:
		DisplayServer.clipboard_set(as_text(s))
		Game.toast("Table copied"), 220)
	Ui.button(foot, "Compare others", _others, 220)


func _others() -> void:
	Game.garage.ForgetCompare()
	_again()


static func as_text(s: Dictionary) -> String:
	var out := "%s (version %s), %s, %.0f min, against our Cup car\n%s\n" % [s.car, s.version, s.tracks, s.minutes, summary(s.rows)]
	for r: Dictionary in s.rows:
		out += "%s\t%s\t%s\t%s\n" % [r.label, number(r.theirs, r), number(r.ours, r), WORDS[r.verdict]]
	return out


func back() -> void:
	if _running:
		Game.garage.StopCompare()
	super.back()
