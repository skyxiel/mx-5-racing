class_name RivalSound
extends AudioStreamPlayer3D
## Engine of another car, heard from outside: two loops made by the player's own engine sound (CarSoundSynth.EngineLoop), one
## pulling and one coasting, played faster or slower with the revs and faded into each other with the throttle.

const CarAudioScript := preload("res://godot/scripts/audio/CarAudio.cs")
const LOOP_RPM := 5000.0
const NEAR := 180.0                    ## [m] silent beyond this

var open_exhaust := false
var engine := 0                        ## CarSoundSynth.EngineKind (DriveScene.engine_kind)
var _mix := AudioStreamSynchronized.new()
var _pull := 0.0


func _ready() -> void:
	_mix.stream_count = 2
	_mix.set_sync_stream(0, CarAudioScript.EngineLoop(LOOP_RPM, 1.0, open_exhaust, engine))
	_mix.set_sync_stream(1, CarAudioScript.EngineLoop(LOOP_RPM, 0.0, open_exhaust, engine))
	stream = _mix
	unit_size = 9.0
	max_distance = NEAR
	attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
	position = Vector3(0, 0.4, 1.8)


func update(s: VehicleState, away: float, throttle: float) -> void:
	var want := away < NEAR and not Game.paused
	if want != playing:
		if want:
			play(randf() * 0.5)
		else:
			stop()
	if not want:
		return
	_pull = lerpf(_pull, throttle, 0.25)
	_mix.set_sync_stream_volume(0, linear_to_db(sqrt(_pull) + 0.0001))
	_mix.set_sync_stream_volume(1, linear_to_db(sqrt(1.0 - _pull) * 1.3 + 0.0001))
	pitch_scale = clampf(s.engine_rpm / LOOP_RPM, 0.15, 2.0)
	volume_db = linear_to_db(clampf(0.5 + s.engine_rpm / 8000.0, 0.4, 1.5) * float(Game.settings.get_value("sound", "engine")) + 0.0001)
