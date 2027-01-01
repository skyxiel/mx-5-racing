class_name SideNav
extends PanelContainer
## The menu down the left of every main page. The page being shown is marked; choosing another one goes straight to it.
## While driving there is no side menu: the pause menu does that.

const WIDTH := 292.0


static func add(root: Control, here: String) -> SideNav:
	var n := SideNav.new()
	var sb := Ui.box(Ui.BG_SOLID, 0, Ui.SPACE_M, Ui.LINE)
	sb.set_border_width_all(0)
	sb.border_width_right = 1
	n.add_theme_stylebox_override("panel", sb)
	n.custom_minimum_size.x = WIDTH
	n.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	root.add_child(n)
	n._fill(here)
	return n


## [id, icon, text, screen to open]; one entry alone in a row is a heading.
static func entries() -> Array:
	return [
		["home", "home", "Home", Callable()],
		["Drive"],
		["drive", "wheel", "Free drive", func() -> Control: return SessionScreen.new("drive")],
		["time_trial", "watch", "Time trial", func() -> Control: return SessionScreen.new("time_trial")],
		["race", "flag", "Race", func() -> Control: return SessionScreen.new("race")],
		["rally", "rally", "Rally and hill climb", func() -> Control: return SessionScreen.new("rally")],
		["drift", "drift", "Drift", func() -> Control: return SessionScreen.new("drift")],
		["touge", "corner", "Touge", func() -> Control: return TougeScreen.new()],
		["events", "list", "Events", func() -> Control: return EventsScreen.new()],
		["career", "trophy", "Career", func() -> Control: return CareerScreen.new()],
		["builder", "pencil", "Track builder", func() -> Control: return TracksScreen.new()],
		["Go-karts"],
		["kart", "kart", "Karts and Daytona MK", func() -> Control: return KartScreen.new()],
		["Car"],
		["garage_room", "car", "Garage", Game.open_my_garage],
		["tune", "bolt", "Upgrade and tune", func() -> Control: return TuneScreen.new()],
		["garage", "wrench", "Parts and paint", func() -> Control: return ModsScreen.new("menu")],
		["More"],
		["records", "podium", "Leaderboards", func() -> Control: return LeaderboardScreen.new()],
		["settings", "gear", "Settings", func() -> Control: return SettingsScreen.new()],
		["credits", "info", "Credits", func() -> Control: return CreditsScreen.new()],
	] + ([["debug", "bug", "Debug menu", func() -> Control: return DebugMenu.new()]] if bool(Game.settings.get_value("gameplay", "debug_menu")) else [])


func _fill(here: String) -> void:
	var v := Ui.vbox(self, 2)
	Ui.gap(v, Ui.SPACE_S)
	Ui.label(v, "MX-5 RACING", 30)
	Ui.gap(v, Ui.SPACE_M)
	for e: Array in entries():
		if e.size() == 1:
			Ui.gap(v, Ui.SPACE_S)
			Ui.label(v, "  " + String(e[0]), Ui.SIZE_SMALL, Color(Ui.DIM, 0.75))
			continue
		_entry(v, e[1], e[2], e[0] == here, func() -> void: Game.open_page(e[3]))
	Ui.spring(v)
	_entry(v, "power", "Quit", false, Game.quit_game)
	Ui.label(v, "  Version " + FileAccess.get_file_as_string(DataPath.at("res://VERSION")).strip_edges(), Ui.SIZE_SMALL, Color(Ui.DIM, 0.75))


static func _entry(v: Node, icon: String, text: String, on: bool, cb: Callable) -> Button:
	var b := Ui.icon_button(v, icon, text, cb)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 42
	UiStyle.nav(b, on)
	return b
