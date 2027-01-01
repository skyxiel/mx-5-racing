class_name WeatherSelftest
extends DriftSelftest
## Changing weather and tyre wear in the drive scene (ADR-065). Runs in the self-test part "drift".


func _selftest_weather() -> void:
	var sim: Node = drive.sim
	drive.day = DayCycle.new(drive, "day", "off")
	drive.weather = DriveWeather.new(drive, "showers")
	drive.add_child(drive.weather)
	drive.add_child(drive.day)
	drive.weather.to_sim()
	sim.SetWearRate(6.0)
	drive.weather.show_it(drive.get_node("WorldEnvironment"), drive.get_node("Sun"))
	drive.day.start(drive.get_node("WorldEnvironment"), drive.get_node("Sun"))
	drive.weather.start_changes()
	var w := drive.weather
	_check(w.changes and w.rain == 0.0 and w.wetness == 0.0, "weather: showers start dry")
	var rained := 0.0
	var most := 0.0
	var dried := false
	for k in 4 * 1800:
		w._due = 1.0
		w.step(0.25)
		rained += 0.25 if w.rain > 0.1 else 0.0
		most = maxf(most, w.wetness)
		dried = dried or (most > 0.4 and w.wetness < 0.1)
	_check(rained > 60.0 and most > 0.4, "weather: in half an hour it rains for %d s and the road gets %d %% wet" % [rained, roundi(100.0 * most)])
	_check(dried, "weather: the road dries again")
	w.restart()
	_check(w.wetness == 0.0 and w.rain == 0.0, "weather: a restart begins the same weather again")
	_check(w._panel != null and w._panel._road.text == "Dry road" and w.forecast() != "", "weather: the display says '%s', '%s'" % [w._panel._road.text, w.forecast()])
	w._sky.Hurry(20.0)
	_check(w.forecast() == "Rain very soon", "weather: rain in 20 s is announced")
	w.restart()
	var starts := {}
	for seed_ in 2:
		w._sky.Begin(seed_, seed_ % 2 == 1)
		w._sky.PlanFor(300.0)
		starts[w._sky.Wetness] = true
		var was: bool = w._sky.Showering
		for k in 4 * 140:
			w._sky.Step(0.25)
		_check(w._sky.Showering != was or w._sky.Wetness != float(seed_ % 2), "weather: a five-minute race gets its change before half distance")
	_check(starts.size() == 2, "weather: a surprise can start wet or dry")
	w.restart()
	var clear: Dictionary = w._clear
	var wet := DriveWeather.looks_at(clear, 1.0)
	_check(wet.sun_e < clear.sun_e and (DriveWeather.looks_at(clear, 0.0).top as Color).is_equal_approx(clear.top), "weather: the sky goes from clear to grey")
	w._sky.Begin(0, false)             # from a dry, sunny start
	w.restart()
	var h := w.heat
	_check(h != null and h.SunC > h.ShadeC + 5.0 and h.SunC > h.AirC, "heat: road %.0f °C in the sun, %.0f °C in the shade, air %.0f °C" % [h.SunC, h.ShadeC, h.AirC])
	var noon: float = h.SunC
	drive.day.hour = 23.0
	w.settle_heat()
	_check(h.SunC < noon - 10.0, "heat: %.0f °C at night" % h.SunC)
	drive.day.hour = 13.0
	w.settle_heat()
	_check(absf(h.SunC - noon) < 0.01, "heat: the same noon gives the same road")
	w.find_shade()
	sim.FitNewTyres()
	var c := VehicleControls.new()
	drive.spawner._place_yaw(drive.drift._centre, 0.0)
	c.throttle = 1.0
	c.steering = 1.0
	for k in 240 * 8:
		sim.StepTick(c, 1 if k == 480 else 0)
	var worn: float = sim.WorstWear()
	_check(worn > 0.001 and float(sim.TyreRows()[2][3]) < 1.0, "tyres: hard driving wears them (%.2f %% in 8 s at 6 times)" % (100.0 * worn))
	_check(sim.RoadHere() > sim.AirHere() + 2.0, "heat: %.0f °C under the tyres, air %.0f °C" % [sim.RoadHere(), sim.AirHere()])
	var across: Array = sim.TyreRows()[0]
	_check(across.size() == 7 and absf((across[4] + across[5] + across[6]) / 3.0 - across[3]) < 0.02 and across[4] != across[6], "tyres: worn unevenly across the tread (%.2f %.2f %.2f)" % [across[4], across[5], across[6]])
	drive.pit.serve(0.0, true)
	_check(is_equal_approx(drive.pit.service_left, PitStop.TYRES_S), "tyres: a change takes %d s" % int(PitStop.TYRES_S))
	drive.pit._service(PitStop.TYRES_S + 0.1)
	_check(sim.WorstWear() == 0.0, "tyres: new ones are on after the stop")
