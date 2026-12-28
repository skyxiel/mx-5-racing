class_name PlacePicker
extends MenuScreen
## All places for a mode as cards, in tabs. One press picks one and goes back.

var _mode := "drive"
var _tab := ""


func _init(session_mode := "drive") -> void:
	_mode = session_mode


func build() -> void:
	_first = null
	var now := Session.place(_mode)
	if _tab == "":
		_tab = String(Session.find(_mode, now).group)
	var col := page(_mode)
	Ui.title(col, "Choose a stage or hill climb" if _mode == "rally" else "Choose a track")
	tab_row(col, Session.groups(_mode), _tab, func(id: String) -> void: _show(id))
	var grid := tile_grid(col, 4)
	for p: Dictionary in Session.places(_mode):
		if String(p.group) != _tab:
			continue
		var t := PickTile.new(Vector2(362, 330), 190, p.id == now)
		grid.add_child(t)
		t.picture.add_child(MapPreview.new(p.csv, p.course, p.course != "", true))
		for f: Array in p.pills:
			t.fact(f[0], f[1])
		t.words(p.title)
		var best := Session.best(p)
		Ui.label(t.body, String(p.sub) if best <= 0.0 else "%s  ·  %s" % [p.sub, Ui.time(best)], Ui.SIZE_SMALL, Ui.DIM if best <= 0.0 else Ui.BEST)
		t.pressed.connect(func() -> void:
			Session.choose(_mode, p.id)
			Game.pop_screen())
		if _first == null or p.id == now:
			_first = t
	back_button(col)


func switch_tab(step: int) -> void:
	var ids := Session.groups(_mode).map(func(g: Array) -> String: return g[0])
	_show(ids[posmod(ids.find(_tab) + step, ids.size())])


func _show(id: String) -> void:
	_tab = id
	for c in get_children():
		remove_child(c)
		c.queue_free()
	build()
	focus_first.call_deferred()


## Tabs of a picker: [[id, title], ...].
static func tab_row(col: Node, tabs: Array, on: String, cb: Callable) -> void:
	if tabs.size() < 2:
		return
	var row := Ui.hbox(col, Ui.SPACE_XS)
	for t: Array in tabs:
		var b := Ui.button(row, t[1], func() -> void: cb.call(t[0]), 180)
		UiStyle.tab_button(b, t[0] == on)


static func tile_grid(col: Node, columns: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 14)
	var m := MarginContainer.new()         # room for the focus ring inside the scrolling area
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 5)
	var list := Ui.scroll(col)
	(list.get_parent() as ScrollContainer).follow_focus = true
	list.add_child(m)
	m.add_child(g)
	return g
