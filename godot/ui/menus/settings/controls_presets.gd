class_name ControlsPresets
extends PanelContainer
## Save, load, rename, copy and delete the player's own control presets.

var _page: ControlsPage
var _list: OptionButton
var _name: LineEdit
var _with_preset: Array[Button] = []


func _init(page: ControlsPage) -> void:
	_page = page
	add_theme_stylebox_override("panel", Ui.box(Ui.PANEL_LIGHT, Ui.RADIUS_CARD, Ui.SPACE_M, Ui.LINE))
	var v := Ui.vbox(self, Ui.SPACE_S)
	var top := Ui.hbox(v)
	Ui.label(top, "Preset").custom_minimum_size.x = 110
	_list = OptionButton.new()
	_list.custom_minimum_size.x = 380
	top.add_child(_list)
	_with_preset = [Ui.button(top, "Load", _load, 110), Ui.button(top, "Update", _update, 110), Ui.button(top, "Delete", _delete, 110)]
	var low := Ui.hbox(v)
	Ui.label(low, "Name").custom_minimum_size.x = 110
	_name = LineEdit.new()
	_name.max_length = ControlPresets.MAX_NAME
	_name.placeholder_text = "New name"
	_name.custom_minimum_size.x = 380
	low.add_child(_name)
	Ui.button(low, "Save as new", _save_new, 150)
	_with_preset.append(Ui.button(low, "Rename", func() -> void: _named(ControlPresets.rename, "Renamed"), 110))
	_with_preset.append(Ui.button(low, "Copy", func() -> void: _named(ControlPresets.duplicate_as, "Copied"), 110))
	Ui.para(v, "A preset holds every wheel, pad and keyboard control.")
	refresh("")


func refresh(pick: String) -> void:
	_list.clear()
	var names := ControlPresets.names()
	for n: String in names:
		_list.add_item(n)
	if names.is_empty():
		_list.add_item("No presets saved yet")
	_list.disabled = names.is_empty()
	_list.select(maxi(names.find(pick), 0))
	for b: Button in _with_preset:
		b.disabled = names.is_empty()


func _picked() -> String:
	return "" if _list.disabled else _list.get_item_text(_list.selected)


func _say(why: String, done: String) -> bool:
	Game.toast(done if why == "" else why, 3.0, Ui.TEXT if why == "" else Ui.WARN)
	return why == ""


func _save_new() -> void:
	var n := _name.text.strip_edges()
	if _say(ControlPresets.save_current(n, _page.store, Game.settings), "Saved: %s" % n):
		_name.clear()
		refresh(n)


func _named(what: Callable, done: String) -> void:
	var n := _name.text.strip_edges()
	if _say(what.call(_picked(), n), "%s: %s" % [done, n]):
		_name.clear()
		refresh(n)


func _update() -> void:
	var n := _picked()
	_page.screen.confirm("Update %s?" % n, "The controls in use now replace what this preset holds.", "Update preset", func() -> void:
		_say(ControlPresets.save_current(n, _page.store, Game.settings, true), "Updated: %s" % n))


func _delete() -> void:
	var n := _picked()
	_page.screen.confirm("Delete %s?" % n, "Your controls in use now do not change.", "Delete preset", func() -> void:
		if _say(ControlPresets.delete(n), "Deleted: %s" % n):
			refresh(""))


func _load() -> void:
	var n := _picked()
	_page.screen.confirm("Load %s?" % n, "It replaces the controls in use now. Save them as a preset first if you want them back.", "Load preset", func() -> void:
		if _say(ControlPresets.load_into(n, _page.store, Game.settings), "Loaded: %s" % n):
			_page.controls_replaced())
