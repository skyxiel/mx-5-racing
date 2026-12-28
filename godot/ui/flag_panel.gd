class_name FlagPanel
extends PanelContainer
## The flag shown to the player, waving at the top of the screen, with what it means. Two flags for a double yellow.

var shown := FlagLook.NONE
var _cloth: Array[ColorRect] = []
var _title: Label
var _what: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.72), 8, 8))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := Ui.hbox(self, 12)
	for k in 2:
		var c := ColorRect.new()
		c.custom_minimum_size = Vector2(84, 60)
		c.material = FlagLook.material(FlagLook.SCREEN, FlagLook.GREEN)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(c)
		_cloth.append(c)
	var v := Ui.vbox(h, 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_title = Ui.label(v, "", 24)
	_what = Ui.label(v, "", 17, Ui.DIM)
	visible = false


func show_flag(kind: int) -> void:
	if kind == shown:
		return
	shown = kind
	visible = kind != FlagLook.NONE
	if not visible:
		return
	for c in _cloth:
		(c.material as ShaderMaterial).set_shader_parameter("kind", kind)
	_cloth[1].visible = kind == FlagLook.DOUBLE_YELLOW
	_title.text = FlagLook.WORDS[kind][0]
	_what.text = FlagLook.WORDS[kind][1]
	reset_size()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 18)
