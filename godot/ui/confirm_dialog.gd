class_name ConfirmDialog
extends Control
## A question over the current screen, with Cancel focused first. Focus cannot leave the two
## buttons; the screen underneath calls cancel() from its back().

var _on_yes: Callable
var _was: Control


static func ask(parent: Control, title: String, text: String, yes_text: String, on_yes: Callable) -> ConfirmDialog:
	var d := ConfirmDialog.new()
	d._was = parent.get_viewport().gui_get_focus_owner()
	d._on_yes = on_yes
	parent.add_child(d)
	d._build(title, text, yes_text)
	return d


func _build(title: String, text: String, yes_text: String) -> void:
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
	var yes := Ui.primary(Ui.button(row, yes_text, _yes, 240))
	for pair: Array in [[no, yes], [yes, no]]:
		var a: Button = pair[0]
		var other := a.get_path_to(pair[1])
		for p: String in ["focus_neighbor_left", "focus_neighbor_right", "focus_next", "focus_previous"]:
			a.set(p, other)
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
