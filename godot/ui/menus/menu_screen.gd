class_name MenuScreen
extends Control
## Base of every menu screen: builds itself in _ready (build()), uses the shared
## theme, and focuses its first button so the wheel's D-pad / a pad / the
## keyboard can drive it (ui_up/down/left/right, ui_accept; ui_cancel = back).

var _first: Control = null


func _ready() -> void:
	theme = Ui.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	build()
	Ui.fade_in(self)


## Coming back to a screen fades it in again.
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready() and visible:
		Ui.fade_in(self)


## Override: add the screen's controls.
func build() -> void:
	pass


func focus_first() -> void:
	if _first != null and is_instance_valid(_first) and _first.is_visible_in_tree():
		_first.grab_focus()


## A page with the side menu on its left, unless the game is being driven. here = its entry in SideNav.
## Returns the column to fill.
func page(here: String, width := 1500.0) -> VBoxContainer:
	var in_menu: bool = Game.drive == null and not Game.in_my_garage
	var col := Ui.screen(self, width)
	if in_menu:
		(col.get_parent() as Control).offset_left = SideNav.WIDTH
		SideNav.add(self, here)
	return col


## Asked before another page is opened from the side menu. False keeps this screen open.
func leave() -> bool:
	return true


## ui_cancel / Back button.
func back() -> void:
	Game.pop_screen()


## Back button at the bottom of a column.
func back_button(parent: Node, text := "Back") -> Button:
	var b := Ui.button(parent, text, back, 160)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return b
