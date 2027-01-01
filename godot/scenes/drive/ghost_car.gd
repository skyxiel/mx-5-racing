class_name GhostCar
extends Node3D
## One ghost: the simple shape of the car that drove the lap (CarFar, one mesh, no shadow) in one see-through colour,
## with the driver's name over it. It fades out close to the player's car, so it never hides the road.

const GhostShader := preload("res://godot/assets/car/ghost.gdshader")
const DepthShader := preload("res://godot/assets/car/ghost_depth.gdshader")
const NEAR := Vector2(3.0, 9.0)           ## [m] not there at all .. fully there
const NAME_FAR := 150.0
const AFTER_S := 1.5                      ## [s] it stays this long after its finish
const GOLD := Color(1.0, 0.76, 0.22)
const SILVER := Color(0.82, 0.88, 0.94)
const BRONZE := Color(0.93, 0.55, 0.30)
const BLUE := Color(0.45, 0.80, 1.0)      ## the best in this car
const GREEN := Color(0.45, 0.95, 0.55)    ## the computer

var lap: Dictionary
var _low: Transform3D
var _mat := ShaderMaterial.new()
var _name := Label3D.new()


## shape: as LapSession._shape(). line: names of several ghosts stand above each other.
func _init(of: Dictionary, shape: Dictionary, colour: Color, line := 0) -> void:
	lap = of
	_low = shape.low
	_mat.shader = GhostShader
	_mat.set_shader_parameter(&"tint", colour)
	var m := MeshInstance3D.new()
	m.mesh = shape.mesh
	var first := ShaderMaterial.new()
	first.shader = DepthShader
	first.next_pass = _mat
	_mat.render_priority = 1
	m.material_override = first
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	_name.text = "%s  %s" % [String(of.get("driver", "Best")), Hud.format_time(float(of.get("lap_time", 0.0)))]
	_name.position = Vector3(0, 1.9, 0)
	_name.offset.y = 44.0 * line
	_name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name.fixed_size = true
	_name.pixel_size = 0.0007
	_name.font_size = 34
	_name.outline_size = 10
	_name.modulate = colour.lerp(Color.WHITE, 0.4)
	add_child(_name)
	visible = false


static func colour_of(of: Dictionary, several: bool) -> Color:
	if several:
		return [GOLD, SILVER, BRONZE][clampi(int(of.get("place", 1)) - 1, 0, 2)]
	return GREEN if bool(of.get("computer", false)) else (GOLD if int(of.get("place", 0)) == 1 else BLUE)


## Where the lap was t seconds after its start: [position, orientation].
static func at(path: Array, t: float) -> Array:
	var x := maxf(t, 0.0) / 0.1
	var i := clampi(int(x), 0, path.size() - 2)
	var f := clampf(x - i, 0.0, 1.0)
	var a: Array = path[i]
	var b: Array = path[i + 1]
	return [Vector3(a[0], a[1], a[2]).lerp(Vector3(b[0], b[1], b[2]), f),
		Quaternion(a[3], a[4], a[5], a[6]).normalized().slerp(Quaternion(b[3], b[4], b[5], b[6]).normalized(), f)]


## lift: how far the drawn road lies above the physics road.
func pose(t: float, lift: Callable, player: Vector3) -> void:
	visible = t <= float(lap.lap_time) + AFTER_S
	if not visible:
		return
	var p := GhostCar.at(lap.ghost, t)
	global_transform = Transform3D(Basis(p[1] as Quaternion), (p[0] as Vector3) + Vector3.UP * float(lift.call(p[0]))) * _low
	var d := player.distance_to(p[0])
	var seen := smoothstep(NEAR.x, NEAR.y, d)
	visible = seen > 0.01
	_mat.set_shader_parameter(&"fade", seen)
	_name.visible = d > NEAR.y and d < NAME_FAR
