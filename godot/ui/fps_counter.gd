class_name FpsCounter
extends CanvasLayer
## The frame-rate counter: one per run, owned by Game, over the drive and the menus.
## Setting graphics/fps_counter: "off", "on" (frames per second) or "details" (adds the slowest
## 1 % of the last WINDOW_S seconds, the mean frame time and the game's graphics memory).
## The maths is SpeedStats, the same as in the speed test.

const MODES := [["off", "Off"], ["on", "On"], ["details", "On, with details"]]
const WINDOW_S := 10.0      ## frames the 1 % low looks back over [s]
const REFRESH_S := 0.5      ## how often the numbers change [s]
const LEFT_OF_MINIMAP := 336.0   ## distance from the right edge, in UI pixels

var _panel: PanelContainer
var _fps: Label
var _more: Label
var _ms := PackedFloat64Array()   ## frame times of the last WINDOW_S [ms], oldest first
var _last_us := 0
var _since_ms := 0.0
var _since_frames := 0


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	_panel.theme = Ui.theme()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.72), 6, 8))
	add_child(_panel)
	var col := Ui.vbox(_panel, 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps = Ui.label(col, "", 24)
	_more = Ui.label(col, "", Ui.SIZE_SMALL, Ui.DIM)
	for l: Label in [_fps, _more]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_panel.position.x -= LEFT_OF_MINIMAP
	_panel.visible = false


static func mode() -> String:
	return String(Game.settings.get_value("graphics", "fps_counter"))


## Off -> on -> details -> off, kept for the next start.
static func cycle() -> void:
	var names := MODES.map(func(m: Array) -> String: return m[0])
	Game.settings.set_value("graphics", "fps_counter", names[(names.find(mode()) + 1) % names.size()])
	if not Game.selftest:
		Game.settings.save()


func _process(_delta: float) -> void:
	var m := mode()
	_panel.visible = m != "off"
	if not _panel.visible:
		_ms.clear()
		_last_us = 0
		_since_ms = 0.0
		_since_frames = 0
		return
	var now := Time.get_ticks_usec()
	if _last_us > 0:   # the clock, not _delta: the engine may smooth that
		add_frame((now - _last_us) / 1000.0)
	_last_us = now
	if _since_ms >= REFRESH_S * 1000.0:
		_show(m == "details")


func add_frame(ms: float) -> void:
	_ms.append(ms)
	_since_ms += ms
	_since_frames += 1


func _show(details: bool) -> void:
	var fps := 1000.0 * _since_frames / _since_ms
	_since_ms = 0.0
	_since_frames = 0
	_trim()
	_fps.text = "%.0f fps" % fps
	_fps.add_theme_color_override("font_color", Ui.BAD if fps < 30.0 else (Ui.WARN if fps < 55.0 else Ui.TEXT))
	_more.visible = details
	if details:
		var s := SpeedStats.summarise(_ms)
		_more.text = "Slowest 1 %%: %s fps\n%s ms per frame\n%.0f MB graphics memory" % [SpeedStats.show(s.low1_fps, "%.0f"),
			SpeedStats.show(s.avg_ms), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0]
	_panel.reset_size()


## Forgets the frames older than WINDOW_S.
func _trim() -> void:
	var total := 0.0
	var i := _ms.size()
	while i > 0 and total < WINDOW_S * 1000.0:
		i -= 1
		total += _ms[i]
	_ms = _ms.slice(i)
