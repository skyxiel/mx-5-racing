class_name SettingsScreen
extends MenuScreen
## Settings shell, one tab per page (godot/ui/menus/settings/). Every page writes its own user:// file
## (see GameSettings). Changes apply at once; Back (or Esc / the right paddle) saves and shows a toast.

var _tabs: TabContainer
var _pages: Array[SettingsPage] = []
var _dialog: ConfirmDialog


func build() -> void:
	var col := page("settings", 1400)
	Ui.title(col, "Settings", "Changes apply at once and are saved when you leave.")
	_tabs = TabContainer.new()
	_tabs.custom_minimum_size.y = 600
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_tabs)
	_pages = [ControlsPage.new(), FfbPage.new(), CameraPage.new(), GraphicsPage.new(), HudPage.new(), SoundPage.new(), GameplayPage.new()]
	for p: SettingsPage in _pages:
		p.open(_tabs, self)
	var row := Ui.hbox(col)
	_first = back_button(row, "Save and back")
	_tabs.tab_changed.connect(func(_i: int) -> void: _cancel_pages())


## LB / RB: the next page, from anywhere on this one.
func switch_tab(step: int) -> void:
	if is_instance_valid(_dialog) and _dialog.is_inside_tree():
		return
	_tabs.current_tab = posmod(_tabs.current_tab + step, _tabs.get_tab_count())
	focus_first()


func focus_first() -> void:
	_tabs.get_tab_bar().grab_focus()


func on_return() -> void:
	for p: SettingsPage in _pages:
		p.on_return()


## Asks before something that cannot be undone.
func confirm(title: String, text: String, yes_text: String, on_yes: Callable, other_text := "", on_other := Callable()) -> void:
	_dialog = ConfirmDialog.ask(self, title, text, yes_text, on_yes, other_text, on_other)


func leave() -> bool:
	if is_instance_valid(_dialog) and _dialog.is_inside_tree():
		return false
	_cancel_pages()
	_save()
	return true


func _save() -> void:
	MenuInput.apply()
	Game.save_settings()
	for p: SettingsPage in _pages:
		p.save_page()


func back() -> void:
	if is_instance_valid(_dialog) and _dialog.is_inside_tree():
		_dialog.cancel()
		return
	if _cancel_pages():
		return
	_save()
	Game.pop_screen()


## True when a page was in the middle of something (a key binding) and stopped it.
func _cancel_pages() -> bool:
	var stopped := false
	for p: SettingsPage in _pages:
		stopped = p.cancel() or stopped
	return stopped
