class_name SettingsPage
extends ScrollContainer
## One settings tab. Subclasses set page_title and build into body.

var screen: SettingsScreen
var body: VBoxContainer


func page_title() -> String:
	return ""


func open(tabs: TabContainer, shell: SettingsScreen) -> void:
	screen = shell
	name = page_title()
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	follow_focus = true
	tabs.add_child(self)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, Ui.SPACE_XS if side != "right" else Ui.SPACE_M)
	add_child(m)
	body = Ui.vbox(m)
	build()


func build() -> void:
	pass


## Writes the page's own file when the player leaves Settings.
func save_page() -> void:
	pass


## Stops anything half done. True if there was something.
func cancel() -> bool:
	return false


## Another screen on top of Settings was closed.
func on_return() -> void:
	pass
