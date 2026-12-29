class_name Cutscene
extends Node
## Plays a list of camera shots live in the running scene: black bars, a title, music, and any button to skip. It owns its own
## camera and gives the old one back. Used by Opening (the start of the game) and MapIntro (every map); see docs/CUTSCENES.md.
##
## A shot is a Dictionary; only s, at and look are needed:
##   s        seconds
##   at       PackedVector3Array: the way the camera goes, world metres (one point = it stands still)
##   look     PackedVector3Array: what it looks at, travelled in the same time
##   fov      [first, last] vertical angle [deg]
##   follow   Node3D: at and look are measured from this node instead of from the world
##   on       Callable(): once, as the shot starts
##   frame    Callable(u: float, t: float): every frame before the camera; u = 0..1 through the shot, t = seconds into it
##   fade_in, fade_out   [s] from and to black
##   ease     true: starts and stops gently (else it moves evenly)

signal finished(skipped: bool)

const BAR := 0.105                  ## height of a black bar, share of the screen
const DEAF_S := 0.35                ## [s] the press that started the game or the map does not skip as well
const LONGEST_FRAME := 0.1          ## [s] a hitch slows the scene down instead of jumping over a part
const MUSIC_FADE := 0.6
const AXIS_PRESSED := 0.6

static var _open: Cutscene          ## the one that is playing

var shots: Array[Dictionary] = []
var camera := Camera3D.new()
var index := -1
var running := false
var _t := 0.0                       ## [s] into the shot
var _age := 0.0                     ## [s] since the first frame
var _before: Camera3D
var _layer := CanvasLayer.new()
var _black := ColorRect.new()
var _card: Control
var _card_from := 0.0
var _card_to := 0.0
var _music: AudioStreamPlayer
var _hint: Label


## Is one playing now?
static func playing() -> bool:
	return is_instance_valid(_open) and _open.running


## Length of a list of shots [s].
static func length_of(list: Array[Dictionary]) -> float:
	var sum := 0.0
	for shot in list:
		sum += float(shot.s)
	return sum


func _ready() -> void:
	name = "Cutscene"
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 20               # after everything it films has moved
	camera.far = 6000.0
	camera.near = 0.03
	camera.doppler_tracking = Camera3D.DOPPLER_TRACKING_DISABLED
	add_child(camera)
	_layer.layer = 22                   # over the menus and the driving displays, under messages
	add_child(_layer)
	var root := Control.new()
	root.theme = Ui.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(root)
	_black.color = Color.BLACK
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_black)
	for top: bool in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		bar.anchor_top = 0.0 if top else 1.0 - BAR
		bar.anchor_bottom = BAR if top else 1.0
		root.add_child(bar)
	_hint = Ui.label(root, "Press any button to skip", Ui.SIZE_SMALL, Ui.DIM)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.offset_right = -Ui.SPACE_XXL
	_hint.offset_bottom = -Ui.SPACE_L
	set_process(false)


func _exit_tree() -> void:
	if _open == self:
		_open = null


## A large line with a smaller one under it, bottom left, from `from` to `to` seconds into the scene.
func title(text: String, under: String, from: float, to: float, size := 64) -> void:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.get_child(0).add_child(box)
	for line: Array in [[text, size], [under, 28]]:
		if line[0] == "":
			continue
		var l := Ui.label(box, line[0])
		l.add_theme_font_size_override("font_size", line[1])
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
		l.add_theme_constant_override("shadow_offset_y", 2)
	box.anchor_top = 1.0 - BAR
	box.anchor_bottom = 1.0 - BAR
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_left = Ui.SPACE_XXL
	box.offset_bottom = -Ui.SPACE_L
	box.modulate.a = 0.0
	_card = box
	_card_from = from
	_card_to = to


## Starts. music: a stream or null.
func play(list: Array[Dictionary], music: AudioStream = null) -> void:
	_open = self
	running = true
	_before = get_viewport().get_camera_3d()
	camera.make_current()
	if music != null and float(Game.settings.get_value("sound", "music")) > 0.0:
		SoundPage.apply_master()
		_music = AudioStreamPlayer.new()
		_music.stream = music
		_music.volume_db = linear_to_db(float(Game.settings.get_value("sound", "music")))
		_music.process_mode = Node.PROCESS_MODE_ALWAYS
		Game.add_child(_music)          # so that it can fade out after the scene has gone
		_music.play()
	set_process(true)
	change(list)


## Goes on with another list, from its beginning.
func change(list: Array[Dictionary]) -> void:
	shots = list
	index = -1
	_t = 0.0
	_next()
	_show(0.0)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cutscene-shots=") and list.size() > 1:
			_save_shots.call_deferred(a.trim_prefix("--cutscene-shots="))


func _process(delta: float) -> void:
	if not running:
		return
	var dt := minf(delta, LONGEST_FRAME)
	_age += dt
	_t += dt
	while running and _t >= float(shots[index].s):
		_t -= float(shots[index].s)
		if index == shots.size() - 1:
			_t = float(shots[index].s)
			_show(_t)
			end(false)
			return
		_next()
	_show(_t)


func _next() -> void:
	index += 1
	if shots[index].has("on"):
		(shots[index].on as Callable).call()


## The picture t seconds into this shot.
func _show(t: float) -> void:
	var shot := shots[index]
	var u := clampf(t / float(shot.s), 0.0, 1.0)
	if shot.has("frame"):
		(shot.frame as Callable).call(u, t)
	var k := u
	if not Ui.motion_ok():              # less motion: a still picture per shot, and the last one where the scene ends
		k = 1.0 if index == shots.size() - 1 else 0.5
	elif bool(shot.get("ease", false)):
		k = smoothstep(0.0, 1.0, u)
	var at := along(shot.at, k)
	var to := along(shot.look, k)
	if shot.has("follow"):
		var f: Transform3D = (shot.follow as Node3D).global_transform
		at = f * at
		to = f * to
	if at.distance_squared_to(to) > 1e-4:
		camera.look_at_from_position(at, to)
	var fov: Array = shot.get("fov", [50.0, 50.0])
	camera.fov = lerpf(float(fov[0]), float(fov[-1]), k)
	var dark := 0.0
	if float(shot.get("fade_in", 0.0)) > 0.0:
		dark = 1.0 - clampf(t / float(shot.fade_in), 0.0, 1.0)
	if float(shot.get("fade_out", 0.0)) > 0.0:
		dark = maxf(dark, 1.0 - clampf((float(shot.s) - t) / float(shot.fade_out), 0.0, 1.0))
	_black.color.a = dark
	_black.visible = dark > 0.0
	if _card != null:
		_card.modulate.a = clampf((_age - _card_from) / 0.5, 0.0, 1.0) * clampf((_card_to - _age) / 0.4, 0.0, 1.0)


## A point k = 0..1 along a line of points, rounded at the corners. The points are passed at equal times.
static func along(points: PackedVector3Array, k: float) -> Vector3:
	var n := points.size()
	if n == 1:
		return points[0]
	var x := clampf(k, 0.0, 1.0) * (n - 1)
	var i := mini(int(x), n - 2)
	return points[i].cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)], points[mini(i + 2, n - 1)], x - i)


## Is this a press that skips? Any pad or wheel button, a trigger, a mouse button or a key.
static func skips(event: InputEvent) -> bool:
	if event is InputEventJoypadMotion:
		var m := event as InputEventJoypadMotion
		return m.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] and m.axis_value > AXIS_PRESSED and not RawInputState.wheels.has(m.device)   # a wheel's pedals may rest anywhere
	if event is InputEventKey:
		var k := event as InputEventKey
		return k.pressed and not k.echo and not k.physical_keycode in [KEY_ALT, KEY_TAB, KEY_META, KEY_PRINT, KEY_F10, KEY_F11]
	return (event is InputEventJoypadButton or event is InputEventMouseButton) and event.is_pressed()


func _input(event: InputEvent) -> void:
	if not running:
		return
	if skips(event) and _age >= DEAF_S:
		end(true)
	if not event is InputEventMouseMotion:
		get_viewport().set_input_as_handled()       # nothing behind the scene reacts


## Stops, gives the camera back and lets the music fade.
func end(skipped: bool) -> void:
	if not running:
		return
	running = false
	set_process(false)
	_layer.visible = false
	if is_instance_valid(_before) and _before.is_inside_tree():
		_before.make_current()
	if _music != null:
		var m := _music
		var tw := m.create_tween()
		tw.tween_property(m, "volume_db", -60.0, MUSIC_FADE if skipped else 2.5 * MUSIC_FADE)
		tw.tween_callback(m.queue_free)
	finished.emit(skipped)


## Dev: `-- --cutscenes --cutscene-shots=FOLDER,t1,t2,...` saves a picture at each time [s] from the first shot on, and quits.
func _save_shots(list: String) -> void:
	set_process(false)
	var a := list.split(",")
	var begin := _age
	for i in range(1, a.size()):
		while _age - begin < float(a[i]) - 0.001:
			_process(minf(0.05, float(a[i]) - _age + begin))
		for f in 4:
			await get_tree().process_frame
		print("cutscene %s s: shot %d, %d triangles, %d draws" % [a[i], index, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/cut_%s.png" % [a[0], a[i]])
	get_tree().quit()
