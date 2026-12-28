class_name ConfirmDialog
extends Control
## A question over the current screen, with Cancel focused first and up to two answers. Focus cannot
## leave the buttons; the screen underneath calls cancel() from its back().

var _on_yes: Callable
var _was: Control


static func ask(parent: Control, title: String, text: String, yes_text: String, on_yes: Callable, other_text := "", on_other := Callable()) -> ConfirmDialog:
	var d := ConfirmDialog.new()
	d._was = parent.get_viewport().gui_get_focus_owner()
	d._on_yes = on_yes
	parent.add_child(d)
	d._build(title, text, yes_text, other_text, on_other)
	return d


func _build(title: String, text: String, yes_text: String, other_text: String, on_other: Callable) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var veil := ColorRect.new()
	veil.color = Ui.VEIL
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var card := Ui.card(centre)
	card.custom_minimum_size.x = 640
	var v := Ui.vbox(card, Ui.SPACE_M)
	Ui.label(v, title, Ui.SIZE_HEADING)
	Ui.para(v, text, Ui.SIZE_BODY)
	var row := Ui.hbox(v, Ui.SPACE_M)
	row.alignment = BoxContainer.ALIGNMENT_END
	var no := Ui.button(row, "Cancel", cancel, 160)
	var all: Array[Button] = [no]
	if other_text != "":
		all.append(Ui.button(row, other_text, func() -> void:
			_close()
			on_other.call(), 160))
	if yes_text != "":
		all.append(Ui.primary(Ui.button(row, yes_text, _yes, 200)))
	for i in all.size():
		var a := all[i]
		var right := a.get_path_to(all[(i + 1) % all.size()])
		var left := a.get_path_to(all[i - 1])
		a.focus_neighbor_right = right
		a.focus_next = right
		a.focus_neighbor_left = left
		a.focus_previous = left
		a.focus_neighbor_top = a.get_path_to(a)
		a.focus_neighbor_bottom = a.get_path_to(a)
	no.grab_focus()
	Ui.fade_in(self)


func cancel() -> void:
	_close()


func _yes() -> void:
	_close()
	_on_yes.call()


func _close() -> void:
	get_parent().remove_child(self)
	queue_free()
	if _was != null and is_instance_valid(_was) and _was.is_inside_tree():
		_was.grab_focus()
