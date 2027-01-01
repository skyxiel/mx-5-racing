class_name FfbPage
extends SettingsPage
## Force feedback: the settings panel and a live graph of the force.

var _panel: FfbPanel
var _graph: FfbGraph


func page_title() -> String:
	return "Force feedback"


func build() -> void:
	set_process(Game.ffb != null)
	if Game.ffb == null:
		Ui.para(body, "Force feedback is not available.")
		return
	Ui.para(body, "The force comes only from the front tyres, as in iRacing: it builds up in a corner, goes light when the front tyres let go, and kicks on kerbs. If the graph says CLIPPING often, lower the strength: at the limit you feel nothing more. After a few hard laps, Auto strength sets the most this car can use without clipping.", Ui.SIZE_SMALL)
	var row := Ui.hbox(body, Ui.SPACE_L)
	_panel = FfbPanel.new()
	_panel.ffb = Game.ffb
	row.add_child(_panel)
	_panel.visible = true
	_panel.refresh.call_deferred()
	var gv := Ui.vbox(row)
	Ui.label(gv, "Live force (last 4 s)")
	_graph = FfbGraph.new()
	gv.add_child(_graph)


func _process(_delta: float) -> void:
	if _graph != null and _graph.is_visible_in_tree():
		_graph.show_data(Game.ffb.GetHistory(), Game.ffb.GetRequestedHistory(), Game.ffb.MaxOutput, Game.ffb.ClipFraction(), "device: " + String(Game.ffb.DeviceStatus))


func save_page() -> void:
	if _panel != null and Game.ffb != null:
		Game.ffb.SaveSettings()
