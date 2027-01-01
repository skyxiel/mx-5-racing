class_name DayCycle
extends Node
## Time of day in the drive scene: where the sun stands, the colours of the sky, haze and light, the lamps that come on
## after dark, and time passing if the player wants it. Looks only, but the hour also warms the road (DriveWeather.heat, ADR-190).
## It starts from what DriveWeather set up, so "day, standing still" is that picture unchanged.

const STEP := 0.2                   ## [s] between updates while time passes
const LAT := 52.07                  ## Vale's latitude [deg]
const DECL := 10.0                  ## the sun's height for the season: mid April or late August [deg]
const MOONRISE := -6.0              ## sun height [deg] where the one light in the sky changes from sun to moon

## Colours by height of the sun [deg]; "day" is whatever the weather has set. b: brightness against day.
const STOPS := [-14.0, -5.0, 2.0, 11.0, 30.0]
const PAL := {
	"top": [Color(0.055, 0.075, 0.140), Color(0.13, 0.19, 0.38), Color(0.22, 0.36, 0.60), Color(0.21, 0.46, 0.72)],
	"horizon": [Color(0.150, 0.185, 0.270), Color(0.66, 0.44, 0.42), Color(0.98, 0.70, 0.45), Color(0.98, 0.83, 0.65)],
	"cloud_lit": [Color(0.20, 0.23, 0.31), Color(0.60, 0.42, 0.46), Color(1.0, 0.74, 0.55), Color(1.0, 0.91, 0.80)],
	"cloud_shade": [Color(0.12, 0.14, 0.20), Color(0.26, 0.25, 0.36), Color(0.52, 0.44, 0.52), Color(0.67, 0.67, 0.75)],
	"fog": [Color(0.110, 0.135, 0.200), Color(0.36, 0.31, 0.38), Color(0.80, 0.64, 0.54), Color(0.87, 0.79, 0.71)],
	"ambient": [Color(0.40, 0.46, 0.60), Color(0.60, 0.60, 0.76), Color(0.78, 0.75, 0.86), Color(0.80, 0.80, 0.89)],
	"sun": [Color(0.74, 0.83, 1.0), Color(1.0, 0.50, 0.30), Color(1.0, 0.60, 0.32), Color(1.0, 0.83, 0.62)],
}
const BRIGHT := [0.10, 0.32, 0.66, 0.88, 1.0]          ## grey sky under cloud, against day
const AMBIENT := [2.1, 1.15, 0.90, 0.95, 1.0]         ## share of the weather's ambient light
const SUNLIGHT := [0.0, 0.0, 0.50, 0.88, 1.0]          ## share of the weather's sunlight
const MOONLIGHT := 0.55
## A late, dark night (`deep`): what is left of the ordinary night's ambient light, moon and sky.
const DEEP_AMBIENT := 0.30
const DEEP_MOON := 0.22
const DEEP_SKY := 0.42
## There the lamps are many, so few are real at once: beyond this [m] a light painted on the ground takes over (DockDressing).
const LAMP_NEAR := 85.0
const LAMP_FADE := 30.0

var drive: DriveScene
var hour := 13.0
var passing := 0.0                  ## [hours per second]
var deep := false                   ## late and dark whatever the clock says: the lamps and headlights do the work (ADR-110)
var still_day := false              ## the untouched daytime picture
var dark := 0.0                     ## 0 day .. 1 night: lamps, windows, stars
var _due := 0.0
var _env: Environment
var _sky: ShaderMaterial
var _sun: DirectionalLight3D
var _base := {}
var _cloudy := 0.0
var _lamps: Array[Light3D] = []


func _init(scene: DriveScene, time_id: String, pass_id: String) -> void:
	drive = scene
	name = "DayCycle"
	var t: Dictionary = Conditions.TIMES.get(time_id, Conditions.TIMES.day)
	hour = t.hour
	passing = 24.0 / 60.0 / float(Conditions.PASSING[pass_id].minutes) if float(Conditions.PASSING.get(pass_id, {"minutes": 0.0}).minutes) > 0.0 else 0.0
	still_day = passing == 0.0 and Conditions.TIMES.find_key(t) == "day"


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"night", 0.0)


## After DriveWeather.show_it: keeps what that chose for daytime and works from there.
func start(we: WorldEnvironment, sun: DirectionalLight3D) -> void:
	_sun = sun
	if still_day and not (drive.weather != null and drive.weather.changes):
		return
	_env = we.environment.duplicate() as Environment
	_env.sky = _env.sky.duplicate()
	_sky = _env.sky.sky_material.duplicate() as ShaderMaterial
	_env.sky.sky_material = _sky
	if passing > 0.0 or (drive.weather != null and drive.weather.changes):   # the light from the sky follows bit by bit instead of all at once
		_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	we.environment = _env
	for k: String in ["top", "horizon", "cloud_lit", "cloud_shade"]:
		var c: Variant = _sky.get_shader_parameter(k)
		if c == null:
			c = RenderingServer.shader_get_parameter_default(_sky.shader.get_rid(), k)
		if c == null:
			c = Color(0.7, 0.8, 0.9)   # without a window there is no shader to ask, and no sky to see
		_base[k] = c if c is Color else Color(c.x, c.y, c.z)
	_base.fog = _env.fog_light_color
	_base.ambient = _env.ambient_light_color
	_base.ambient_e = _env.ambient_light_energy
	_base.sun = sun.light_color
	_base.sun_e = sun.light_energy
	if drive.weather != null:
		_cloudy = {"dry": 0.0, "damp": 0.35}.get(drive.weather.id, 0.8)
	_make_lamps()
	for l: Label3D in drive.find_children("*", "Label3D", true, false):   # signs are lit like the rest, they do not glow
		l.shaded = true
	_base.cover = _sky.get_shader_parameter("cover") if _sky.get_shader_parameter("cover") != null else 0.5
	_base.fog_density = _env.fog_density
	_base.saturation = _env.adjustment_saturation
	if deep:                               # the moon is too weak for shadows anyone would see, and they cost a lot
		_sun.remove_from_group(&"sun")
		_sun.shadow_enabled = false
	show_hour()


## What the weather may change (DriveWeather.LOOKS has the same names).
func looks() -> Dictionary:
	return _base.duplicate()


func set_looks(l: Dictionary, cloudy: float) -> void:
	_base = l
	_cloudy = cloudy
	_sky.set_shader_parameter("cover", l.cover)
	_env.fog_density = l.fog_density
	_env.adjustment_saturation = l.saturation
	show_hour()


func step(delta: float) -> void:
	if passing <= 0.0 or _env == null:
		return
	hour = fposmod(hour + passing * delta, 24.0)
	_due += delta
	if _due >= STEP:
		_due = 0.0
		show_hour()


## Unit vector to the sun, world axes (north = -z, east = -x turned: ISO x east = -z, y north = -x).
static func sun_at(h: float) -> Vector3:
	var a := deg_to_rad(15.0 * (h - 12.0))
	var lat := deg_to_rad(LAT)
	var dec := deg_to_rad(DECL)
	var up := sin(lat) * sin(dec) + cos(lat) * cos(dec) * cos(a)
	var east := -cos(dec) * sin(a)
	var north := cos(lat) * sin(dec) - sin(lat) * cos(dec) * cos(a)
	return Vector3(-north, up, -east).normalized()


static func _mix(list: Array, e: float, last: Variant) -> Variant:
	var full := list.duplicate()
	if full.size() < STOPS.size():
		full.append(last)
	if e <= STOPS[0]:
		return full[0]
	for i in range(1, STOPS.size()):
		if e <= STOPS[i]:
			return lerp(full[i - 1], full[i], (e - STOPS[i - 1]) / (STOPS[i] - STOPS[i - 1]))
	return full[-1]


func show_hour() -> void:
	var to_sun := sun_at(hour)
	var e := rad_to_deg(asin(to_sun.y))
	dark = 1.0 - smoothstep(-5.0, 5.0, e)
	RenderingServer.global_shader_parameter_set(&"night", dark)
	var b: float = _mix(BRIGHT, e, 1.0)
	for k: String in ["top", "horizon", "cloud_lit", "cloud_shade"]:
		_sky.set_shader_parameter(k, _weathered(k, e, b))
	_env.fog_light_color = _weathered("fog", e, b)
	_env.ambient_light_color = _weathered("ambient", e, 1.0)
	_env.ambient_light_energy = float(_base.ambient_e) * float(_mix(AMBIENT, e, 1.0))
	_sky.set_shader_parameter("stars", (1.0 - smoothstep(-13.0, -5.0, e)) * (1.0 - minf(_cloudy * 1.25, 1.0)))
	# One light in the sky: the sun, and once it is well down the full moon opposite it.
	var moon := e < MOONRISE
	var dir := -to_sun if moon else to_sun
	dir.y = maxf(dir.y, 0.035)
	_sun.basis = Basis.looking_at(-dir.normalized(), Vector3.UP)
	_sun.light_color = (PAL.sun[0] as Color) if moon else (_mix(PAL.sun, e, _base.sun) as Color).lerp(_base.sun, _cloudy * 0.7)
	var full: float = MOONLIGHT * (1.0 - 0.7 * _cloudy) * smoothstep(MOONRISE, MOONRISE - 7.0, e) if moon else float(_base.sun_e) * float(_mix(SUNLIGHT, e, 1.0))
	_sun.light_energy = full
	_sun.visible = true
	_sky.set_shader_parameter("glow", (0.18 if moon else 1.0) * (1.0 - _cloudy))
	if deep:
		_sun.light_energy *= DEEP_MOON
		_env.ambient_light_energy *= DEEP_AMBIENT
		for k: String in ["top", "horizon", "cloud_lit", "cloud_shade"]:
			_sky.set_shader_parameter(k, _weathered(k, e, b) * Color(DEEP_SKY, DEEP_SKY, DEEP_SKY))
		_env.fog_light_color *= Color(DEEP_SKY, DEEP_SKY, DEEP_SKY)
	for l in _lamps:
		l.visible = dark > 0.35


## Clear-sky colour of the hour, turned towards the weather's own grey under cloud.
func _weathered(k: String, e: float, b: float) -> Color:
	var day: Color = _base[k]
	return (_mix(PAL[k], e, day) as Color).lerp(Color(day.r * b, day.g * b, day.b * b), _cloudy)


## Real light under the lamp posts and over the doors (the lamp heads themselves glow in their shader).
func _make_lamps() -> void:
	var place: Node3D = drive.vale if drive.vale != null else drive.circuit_buildings
	if place == null:
		return
	var tint: Array = drive.track.meta.get("lamp_colour", [1.0, 0.86, 0.64])
	for p: Vector4 in place.LampPoints:
		var s := SpotLight3D.new()
		s.position = Vector3(p.x, p.y, p.z)
		s.rotation.x = -PI / 2
		s.spot_range = p.w
		s.spot_angle = 62.0
		s.spot_attenuation = 0.8
		s.light_color = Color(tint[0], tint[1], tint[2])
		s.light_energy = 26.0
		s.light_specular = 0.2
		s.distance_fade_enabled = true
		s.distance_fade_begin = 160.0 if not deep else (LAMP_NEAR if p.w > 20.0 else 50.0)
		s.distance_fade_length = 40.0 if not deep else LAMP_FADE
		s.visible = false
		add_child(s)
		_lamps.append(s)


## "18:20" for the hint line.
func clock() -> String:
	return "%02d:%02d" % [int(hour), int(fposmod(hour, 1.0) * 60.0)]
