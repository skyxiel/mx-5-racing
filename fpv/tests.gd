extends Node
## Runs when the game is started with "-- --selftest", "-- --shots=FOLDER" or "-- --bench".

var main: Main
var _bad := 0


func _init(of: Main) -> void:
	main = of


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--selftest":
			_physics()
			_field()
			await _menu()
			print("SELFTEST ", "OK" if _bad == 0 else "FAILED: %d" % _bad)
		elif a == "--bench":
			await _bench()
		elif a.begins_with("--shots="):
			await _shots(a.trim_prefix("--shots="))
	get_tree().quit(mini(_bad, 1))


func check(what: String, ok: bool, seen: Variant = "") -> void:
	print("  %s  %s  %s" % ["ok  " if ok else "FAIL", what, seen])
	if not ok:
		_bad += 1


static func drone(feel: String) -> Flight:
	var f := Flight.new()
	f.feel = (Flight.FEELS[feel] as Dictionary).duplicate()
	f.place(Vector3(0, 1000, 0), 0.0)
	return f


## [s] to fall 30 m from a hover with the throttle stick here.
static func fall(feel: String, stick: float) -> float:
	var f := drone(feel)
	var t := 0.0
	while f.position.y > 970.0 and t < 60.0:
		f.advance(Flight.STEP * 1.0001, Vector4(0, 0, 0, stick))
		t += Flight.STEP
	return t


func _physics() -> void:
	for n: String in Flight.FEELS:
		var f := drone(n)
		for i in 300:
			f.advance(1.0 / 60.0, Vector4.ZERO)
		check("%s: middle stick holds height" % n, absf(f.position.y - 1000.0) < 0.05, f.position.y - 1000.0)
		f.velocity = Vector3.ZERO
		f.attitude = Quaternion(Vector3.RIGHT, deg_to_rad(-78.0))
		f.omega = Vector3.ZERO
		for i in 1200:
			f.advance(1.0 / 60.0, Vector4(0, 0, 0, 1))
		print("        flat out %d km/h, falls 30 m in %.2f s (stick down), %.2f s (stick half down)" % [
			roundi(Vector2(f.velocity.x, f.velocity.z).length() * 3.6), fall(n, -1.0), fall(n, -0.5)])
	check("heavy falls faster than the racing game's", fall("Heavy", -0.5) < 0.75 * fall("Floaty (racing game)", -0.5))
	# The same ten seconds of stick at 30 and at 144 frames a second. The stick stays put within each fifth of a second.
	var ends: Array[Vector3] = []
	for fps: int in [30, 60, 240]:
		var f := drone("Heavy")
		for i in fps * 10:
			var t := floorf(float(i) / fps * 5.0 + 0.001) / 5.0
			f.advance(1.0 / fps + 1e-9, Vector4(sin(t * 2.0) * 0.3, cos(t * 1.3) * 0.3, 0.2, sin(t) * 0.3))
		ends.append(f.position)
	var apart := maxf(ends[0].distance_to(ends[1]), ends[0].distance_to(ends[2]))
	check("same flight at 30, 60 and 240 FPS", apart < 0.5, "%.3f m apart" % apart)
	for start: Quaternion in [Quaternion(Vector3.RIGHT, PI), Quaternion(Vector3.BACK, PI), Quaternion(Vector3.RIGHT, -PI / 2), Quaternion(Vector3.RIGHT, PI / 2), Quaternion(Vector3(1, 1, 1).normalized(), 2.0)]:
		var f := drone("Heavy")
		f.self_level = true
		f.attitude = start
		for i in 120:
			f.advance(1.0 / 60.0, Vector4.ZERO)
		check("self-levelling comes back level", (f.attitude * Vector3.UP).y > 0.999, (f.attitude * Vector3.UP).y)
	var g := drone("Heavy")
	g.self_level = true
	for i in 90:
		g.advance(1.0 / 60.0, Vector4(0.5, 1, 0, 0.2))
	check("self-levelling: forward and right go forward and right", g.velocity.z < -3.0 and g.velocity.x > 1.0, g.velocity)
	g = drone("Heavy")
	for i in 12:
		g.advance(1.0 / 60.0, Vector4(0, 0.5, 0, 0))
	check("full FPV: forward tips forward", (g.attitude * Vector3.UP).z < -0.1)
	check("the lock between feel and name", main.feel_name() == "Heavy")


func _field() -> void:
	var f := main.flight
	f.place(Vector3(0, 30, -200), 0.0)
	f.velocity = Vector3(0, 0, -60)
	for i in 60:
		f.advance(1.0 / 30.0, Vector4.ZERO)
	check("60 m/s into the red tower: crash, not through it", f.crashed and f.position.z > -224.0, f.position)
	f.place(Vector3(20, 3, 0), 0.0)
	for i in 120:
		f.advance(1.0 / 30.0, Vector4(0, 0, 0, -0.45))
	check("lands and stays on the ground", f.touching or absf(f.position.y - Flight.RADIUS) < 0.05, f.position.y)
	f.place(Vector3(20, 0.2, 0), 0.0)
	for i in 30:
		f.advance(1.0 / 30.0, Vector4(0, 0, 0, 0.4))
	check("takes off again", f.position.y > 2.0, f.position.y)
	main.restart()
	var passed := 0
	for i in World.GATES.size():
		var frame := World.gate_frame(i)
		f.place(frame * Vector3(0.8, 0.5, 4), deg_to_rad(World.GATES[i][1]))
		f.velocity = frame.basis * Vector3(0, 0, -20)
		for k in 15:
			f.advance(1.0 / 30.0, Vector4.ZERO)
		passed += int(main.gate == (i + 1) % World.GATES.size() and f.hits == 0 or main.gate == (i + 1) % World.GATES.size() and not f.crashed)
	check("every gate counts and is open", passed == World.GATES.size(), passed)
	check("a gate flown backwards does not count", not World.through(0, Vector3(0, 2.2, -26), Vector3(0, 2.2, -24)))


## The page worked with a pad: A on "Fly" closes it without also putting the drone back.
func _menu() -> void:
	main.restart()
	main.flight.place(Vector3(50, 20, 50), 0.0)
	main.open_menu()
	main.set_process(true)
	var tap := func(button: JoyButton) -> void:
		for down: bool in [true, false]:
			var e := InputEventJoypadButton.new()
			e.button_index = button
			e.pressed = down
			Input.parse_input_event(e)
			await get_tree().process_frame
			await get_tree().process_frame
	await tap.call(JOY_BUTTON_DPAD_DOWN)
	await tap.call(JOY_BUTTON_DPAD_DOWN)
	await tap.call(JOY_BUTTON_DPAD_RIGHT)
	check("pad in the menu: gravity one step up", is_equal_approx(main.flight.feel.gravity, 1.55), main.flight.feel.gravity)
	await tap.call(JOY_BUTTON_DPAD_UP)
	await tap.call(JOY_BUTTON_DPAD_UP)
	await tap.call(JOY_BUTTON_A)
	check("pad in the menu: A on Fly closes it, the drone stays where it was", not main.menu.visible and main.flight.position.x > 49.0, main.flight.position)
	main.set_process(false)


## The camera carried round the course, as fast as the machine draws.
func _ride(t: float) -> void:
	var n := World.GATES.size()
	var i := int(t) % n
	var p := func(k: int) -> Vector3: return World.GATES[posmod(k, n)][0]
	var at: Vector3 = p.call(i).cubic_interpolate(p.call(i + 1), p.call(i - 1), p.call(i + 2), fmod(t, 1.0))
	var to: Vector3 = p.call(i).cubic_interpolate(p.call(i + 1), p.call(i - 1), p.call(i + 2), minf(fmod(t, 1.0) + 0.05, 1.05))
	var d := to - at
	main.flight.place(at, atan2(-d.x, -d.z))
	main.gate = (i + 1) % n
	main.world.light_gate(main.gate)
	main._aim()


func _bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for s: float in [1.0, 0.5]:
		get_viewport().scaling_3d_scale = s
		var times: Array[float] = []
		var t := 0.0
		for k in 10:
			await get_tree().process_frame
		while t < 10.0:
			_ride(t)
			var a := Time.get_ticks_usec()
			await get_tree().process_frame
			times.append((Time.get_ticks_usec() - a) / 1000.0)
			t += 0.1
		times.sort()
		print("%s at %d %%: middle %.1f ms, slowest 1 in 100 %.1f ms, %d draw calls, %d triangles" % [get_window().size, roundi(s * 100), times[times.size() / 2],
			times[int(times.size() * 0.99)], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	# The game's own work, without drawing: one drawn frame at 30 FPS is eight flight steps.
	main.restart()
	var b := Time.get_ticks_usec()
	for i in 300:
		main.flight.advance(1.0 / 30.0, Vector4(0, 0, 0, 0.01))
	print("flying: %.3f ms a frame at 30 FPS" % ((Time.get_ticks_usec() - b) / 300000.0))


func _shots(folder: String) -> void:
	var views := {"start": [Vector3(0, 1.5, 0), 0.0], "building": [Vector3(-40, 9, -25), 42.0], "field": [Vector3(60, 45, 120), 28.0], "low": [Vector3(0, 0.8, 120), 10.0]}
	for v: String in views:
		main.flight.place(views[v][0], deg_to_rad(views[v][1]))
		main.flight.attitude *= Quaternion(Vector3.RIGHT, deg_to_rad(-35.0 if v == "field" else -20.0))
		main.flight.velocity = Vector3(0, 0, -18)
		main.flight.advance(0.01, Vector4.ZERO)
		main._aim()
		await _snap(folder.path_join(v + ".png"))
	main.menu.open()
	await _snap(folder.path_join("menu.png"))


func _snap(to: String) -> void:
	main.hud._due = 0.0
	for k in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(to)
