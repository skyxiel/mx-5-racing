class_name CarLights
extends Node3D
## The car's headlights: two beams and the glow of the lamps. Automatic (dark or rain), or switched by the player.
## The beam's reach and spread are chosen by eye, not taken from the car's lamp data.

var on := false
var mode := "auto"
var _beams: Array[SpotLight3D] = []
var _car: Mx5Car


func _init(car: Mx5Car) -> void:
	_car = car
	name = "CarLights"
	for side: float in [-1.0, 1.0]:
		var s := SpotLight3D.new()
		s.position = car.lamp_points()[0 if side < 0.0 else 1] + Vector3(0, 0, -0.02)
		s.rotation = Vector3(deg_to_rad(-3.2), deg_to_rad(-1.5 * side), 0.0)
		s.spot_range = 75.0
		s.spot_angle = 27.0
		s.spot_attenuation = 0.9
		s.spot_angle_attenuation = 0.7
		s.light_color = Color(1.0, 0.95, 0.86)
		s.light_energy = 42.0
		s.light_specular = 0.4
		s.visible = false
		add_child(s)
		_beams.append(s)


## dark 0..1; raining turns them on as well.
func update(dark: float, raining: bool) -> void:
	var want := mode == "on" or (mode == "auto" and (dark > 0.3 or raining))
	for i in _beams.size():
		_beams[i].position = _car.lamp_points()[i] + Vector3(0, 0, -0.02)
	if want != on:
		on = want
		for b in _beams:
			b.visible = on
		_car.set_lamps(on)


## The key or button: from automatic to the opposite of what it shows now, then on and off.
func toggle() -> void:
	mode = "off" if on else "on"
