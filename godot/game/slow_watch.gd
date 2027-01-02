class_name SlowWatch
extends Node
## Notices by itself when driving turns slow and writes down how the graphics card was doing at that moment, because the
## slowdown of KL-101 was never seen while anyone measured. One per run, owned by Game. Keeps one entry from a good moment
## of every run to compare with. Everything stays on this PC, in PATH.

const PATH := "user://slowdowns.json"
const KEEP := 40
const WINDOW_S := 5.0       ## one average over this long [s]
const SLOW_FPS := 40.0       ## below this on average, SLOW_WINDOWS times in a row, is slow
const SLOW_WINDOWS := 2
const AGAIN_S := 180.0       ## time between two entries while it stays slow [s]
const MAX_ENTRIES := 8       ## per run
const FULL := 0.95           ## share of the card's memory in use that counts as full
const FIELDS := ["memory.total", "memory.used", "clocks.gr", "clocks.max.gr", "clocks.mem", "clocks.max.mem", "temperature.gpu", "utilization.gpu", "power.draw", "pstate", "clocks_throttle_reasons.active"]

var _t := 0.0
var _frames := 0
var _slow := 0               ## slow windows in a row
var _good_kept := false
var _entries := 0
var _next_s := 0.0           ## no new slow entry before this time of the run
var _last_us := 0
var _gpu_ms := 0.0
var _thread: Thread
var _entry := {}
var _told := false


func _process(_delta: float) -> void:
	if _thread != null and not _thread.is_alive():
		_keep(_thread.wait_to_finish())
		_thread = null
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) / 1000.0
	_last_us = now
	if Game.drive == null or Game.paused or Game.loading != null or not DisplayServer.window_is_focused() or ms > 1000.0:
		_t = 0.0             # a menu, a loading screen or another program in front says nothing about driving
		_frames = 0
		_slow = 0
		_measure(false)
		return
	_t += ms / 1000.0
	_frames += 1
	if _slow > 0:
		_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	if _t >= WINDOW_S:
		var verdict := judge(_frames / _t, now / 1e6)
		if verdict != "" and _thread == null:
			_write_down(verdict, _frames / _t)
		_measure(_slow > 0)
		_t = 0.0
		_frames = 0
		_gpu_ms = 0.0


## What to do with one window's average: "" nothing, "good" the run's example of a good moment, "slow".
func judge(fps: float, run_s: float) -> String:
	if fps >= (minf(SLOW_FPS, 0.8 * Engine.max_fps) if Engine.max_fps > 0 else SLOW_FPS):
		_slow = 0
		if _good_kept:
			return ""
		_good_kept = true
		return "good"
	_slow += 1
	if _slow < SLOW_WINDOWS or run_s < _next_s or _entries >= MAX_ENTRIES:
		return ""
	_next_s = run_s + AGAIN_S
	_entries += 1
	return "slow"


## The card's own time per frame is only measured while it is slow. The speed test switches it by itself.
func _measure(on: bool) -> void:
	if on != get_meta(&"measuring", false) and not (Game.drive != null and Game.drive.speed_test_running()):
		set_meta(&"measuring", on)
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), on)


func _write_down(verdict: String, fps: float) -> void:
	_entry = {
		"what": verdict, "fps": snappedf(fps, 0.1), "gpu_ms": snappedf(_gpu_ms / maxi(_frames, 1), 0.1),
		"date": Time.get_datetime_string_from_system(), "minutes_open": snappedf(Time.get_ticks_msec() / 60000.0, 0.1),
		"version": FileAccess.get_file_as_string(DataPath.at("res://VERSION")).strip_edges(),
		"damaged": Game.drive.sim != null and Game.drive.sim.Damaged, "puffs": Game.drive.effects.Alive if Game.drive.effects != null else 0,
		"map": Game.map_id, "mode": Game.mode,
		"game_memory_mb": roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"triangles": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"window": "%d x %d" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
	}
	_thread = Thread.new()
	_thread.start(read_card.bind(RenderingServer.get_video_adapter_vendor()))


func _keep(card: Dictionary) -> void:
	_entry["card"] = card
	var all: Array = SaveStore.read(PATH).get("entries", [])
	all.append(_entry)
	SaveStore.write(PATH, {"version": 1, "entries": all.slice(-KEEP)})
	if _entry.what == "slow" and memory_full(card) and not _told:
		_told = true
		Game.toast("The game is running slowly and the graphics card's memory is full (%.0f of %.0f MB). Closing other programs, or a lower resolution or shadows, may help." % [card["memory.used"], card["memory.total"]], 10.0, Ui.WARN)


static func memory_full(card: Dictionary) -> bool:
	return float(card.get("memory.total", 0.0)) > 0.0 and float(card.get("memory.used", 0.0)) >= FULL * float(card["memory.total"])


## The whole card, other programs included, from NVIDIA's own tool, which comes with the driver. {} for other makes.
## Takes a moment: call it in a thread.
static func read_card(vendor: String) -> Dictionary:
	if not vendor.to_lower().contains("nvidia") or not OS.get_name() in ["Windows", "Linux"]:
		return {}
	var out := []
	if OS.execute("nvidia-smi", ["--query-gpu=" + ",".join(FIELDS), "--format=csv,noheader,nounits"], out, true) != 0 or out.is_empty():
		return {}
	return parse_card(out[0])


## One line of numbers in the order of FIELDS; what the card does not tell ("[N/A]") is left out.
static func parse_card(text: String) -> Dictionary:
	var cells := text.strip_edges().get_slice("\n", 0).split(",")
	if cells.size() != FIELDS.size():
		return {}
	var card := {}
	for i in cells.size():
		var v := cells[i].strip_edges()
		if v.is_valid_float():
			card[FIELDS[i]] = float(v)
		elif not v.begins_with("["):
			card[FIELDS[i]] = v
	return card


## For the speed test's report.
static func card_line(card: Dictionary) -> String:
	if card.is_empty():
		return "Graphics card during the test: no reading (NVIDIA cards only)"
	return "Graphics card during the test, all programs together: memory %s of %s MB, clock %s of %s MHz, memory clock %s of %s MHz, %s C, %s W, state %s, limits %s" % FIELDS_SHOWN.map(
		func(k: String) -> String: return SpeedStats.show(card.get(k), "%.0f" if card.get(k) is float else "%s"))


const FIELDS_SHOWN := ["memory.used", "memory.total", "clocks.gr", "clocks.max.gr", "clocks.mem", "clocks.max.mem", "temperature.gpu", "power.draw", "pstate", "clocks_throttle_reasons.active"]


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
