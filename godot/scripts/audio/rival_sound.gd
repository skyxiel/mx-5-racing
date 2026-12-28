class_name RivalSound
extends AudioStreamPlayer3D
## Engine note of another car: one short loop of a four-cylinder engine, made here, played faster or slower with its revs.
## Simple on purpose: the player's own car is CarAudio.

const RATE := 22050
const LOOP_RPM := 3000.0
const NEAR := 160.0                    ## [m] silent beyond this
static var _loop: AudioStreamWAV


func _ready() -> void:
	if _loop == null:
		_loop = _make()
	stream = _loop
	unit_size = 9.0
	max_distance = NEAR
	attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
	position = Vector3(0, 0.4, 1.8)


func update(s: VehicleState, away: float) -> void:
	var want := away < NEAR and not Game.paused
	if want != playing:
		if want:
			play(randf() * 0.1)
		else:
			stop()
	if want:
		pitch_scale = clampf(s.engine_rpm / LOOP_RPM, 0.25, 3.2)
		volume_db = linear_to_db(clampf(0.35 + s.engine_rpm / 9000.0, 0.2, 1.1) * float(Game.settings.get_value("sound", "engine")) + 0.0001)


## Eight turns of the crank: two firings a turn, cylinders that differ a little, some breath.
static func _make() -> AudioStreamWAV:
	var n := int(RATE * 60.0 / LOOP_RPM * 8.0)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var breath := 0.0
	for i in n:
		var turn := 8.0 * i / n
		var v := 0.0
		for h: Array in [[2.0, 0.50], [4.0, 0.30], [6.0, 0.20], [8.0, 0.10], [1.0, 0.13], [3.0, 0.08], [0.5, 0.06], [10.0, 0.06]]:
			v += h[1] * sin(TAU * h[0] * turn + 1.3 * h[0])
		breath = lerpf(breath, rng.randf_range(-1.0, 1.0), 0.35)
		v = tanh(1.3 * v) * 0.62 + 0.10 * breath * minf(1.0, 12.0 * minf(turn, 8.0 - turn))
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w
