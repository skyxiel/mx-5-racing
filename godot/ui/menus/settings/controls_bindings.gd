class_name ControlsBindings
extends VBoxContainer
## Every binding of the edited profile, with its Bind / Clear buttons.

const NAME_W := 260
const VALUE_W := 400

var focus_key := ""          ## button to focus after the next rebuild
var _page: ControlsPage


func _init(page: ControlsPage) -> void:
	_page = page


func rebuild() -> void:
	var owner_now := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if focus_key == "" and owner_now != null and is_ancestor_of(owner_now) and owner_now.has_meta("key"):
		focus_key = owner_now.get_meta("key")
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var p := _page.edit_profile
	Ui.section(self, "Car controls: %s (wheel, pedals, pad)" % p.capitalize())
	for ch: Array in ControlsStore.CHANNELS:
		_channel_row(p, ch)
	Ui.section(self, "Game buttons: %s" % p.capitalize())
	_command_rows(p, false)
	Ui.section(self, "Menu buttons: %s (only work in the menus)" % p.capitalize())
	_command_rows(p, true)
	Ui.section(self, "Keyboard: driving")
	for a: Array in ControlsStore.KEY_ACTIONS:
		var r := _row(a[1], OS.get_keycode_string(ControlsStore.action_key(a[0])))
		_button(r, "Bind key", "action/" + str(a[0]), func() -> void: _page.capture.start({"kind": "action", "action": a[0], "title": a[1]}))
	Ui.section(self, "Keyboard: game")
	for cmd: String in GameSettings.DEFAULT_KEYS:
		var title: String = GameSettings.KEY_TITLES.get(cmd, cmd)
		var r := _row(title, OS.get_keycode_string(Game.settings.key(cmd)))
		_button(r, "Bind key", "key/" + cmd, func() -> void: _page.capture.start({"kind": "cmdkey", "command": cmd, "title": title}))
	Ui.para(self, "Also fixed: 1-5 pick a camera directly, F1 next profile, F2 next map. Menus: arrows, Enter and Esc always work, next to the menu buttons above.")
	var restore := Ui.button(self, "Restore default controls", _page.ask_restore, 280)
	restore.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	restore.set_meta("key", "restore")
	_restore_focus.call_deferred()


func _restore_focus() -> void:
	if focus_key == "":
		return
	for b: Node in find_children("*", "Button", true, false):
		if b.has_meta("key") and b.get_meta("key") == focus_key and (b as Button).is_visible_in_tree():
			(b as Button).grab_focus()
			break
	focus_key = ""


func _row(title: String, value: String) -> HBoxContainer:
	var r := Ui.row(self)
	var n := Ui.label(r, title)
	n.custom_minimum_size.x = NAME_W
	var v := Ui.label(r, value, Ui.SIZE_SMALL, Ui.DIM)
	v.custom_minimum_size.x = VALUE_W
	v.clip_text = true
	v.tooltip_text = value
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	return r


func _button(row: HBoxContainer, text: String, key: String, cb: Callable, width := 150.0) -> void:
	Ui.button(row, text, cb, width).set_meta("key", key)


func _channel_row(p: String, ch: Array) -> void:
	var b := _page.store.device_binding(p, ch[0])
	var r := _row(ch[1], ControlsStore.describe(b))
	var value := r.get_child(1) as Label
	var lever: bool = ch[0] == "handbrake"      # a lever axis or a plain button, whichever the player has
	if ch[2] or lever:
		_button(r, "Bind axis", "channel/" + str(ch[0]), func() -> void: _page.capture.start({"kind": "axis", "channel": ch[0], "title": ch[1]}))
	if not ch[2]:
		_button(r, "Bind button", "button/" + str(ch[0]), func() -> void: _page.capture.start({"kind": "button", "channel": ch[0], "title": ch[1]}))
	if lever:
		_button(r, "Clear", "clear/handbrake", func() -> void:
			_page.store.clear_device_binding(p, "handbrake")
			_page.save_controls(true), 90)
		Ui.check_row(self, "Handbrake button and key: press once to pull, press again to release", bool(_page.store.profile(p).get("handbrake_toggle", false)), func(on: bool) -> void:
			_page.store.profile(p)["handbrake_toggle"] = on
			_page.save_controls(false))
	if b.get("type", "") == "joy_axis":
		add_child(AxisTuning.new(b, func() -> void:
			value.text = ControlsStore.describe(b)
			_page.save_controls(false)))


## Rows for the driving commands, or for the menu commands.
func _command_rows(p: String, menu: bool) -> void:
	for c: Array in ControlsConfig.COMMAND_INFO:
		if (c[2] == ControlsConfig.Use.MENU) != menu:
			continue
		var cmd := String(c[0])
		var r := _row(c[1], ControlsStore.describe(_page.store.command_binding(p, cmd)))
		_button(r, "Bind button", "cmd/" + cmd, func() -> void: _page.capture.start({"kind": "cmd", "command": cmd, "title": c[1]}))
		_button(r, "Clear", "clear/" + cmd, func() -> void:
			_page.store.clear_command_binding(p, cmd)
			_page.save_controls(true), 90)
