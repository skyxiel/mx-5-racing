class_name DriverPose
extends RefCounted
## Where the driver's body, hands and feet are, in the frame of the figure (X right, Y up, -Z forward) [m]. The figure works
## out elbows and knees from it, so two poses can be mixed without arms or legs changing length. Side 0 = left, 1 = right.

const RELAXED := Vector3(0.35, 0.45, 0.15)
const FIST := Vector3(1.25, 1.45, 0.55)
const PALM := 0.019                              ## [m] half the thickness of the palm

var pelvis := Transform3D(Basis.IDENTITY, Vector3(0, DriverMesh.HIP.y, 0))
var chest := Transform3D(Basis.IDENTITY, Vector3(0, DriverMesh.SHOULDER.y, 0))
var head := Basis.IDENTITY
var hand: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]   ## at the wrist
var foot: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]   ## at the ankle
var curl: Array[Vector3] = [RELAXED, RELAXED]                                 ## fingers, finger tips, thumb [rad]
var elbow: Array[Vector3] = [Vector3(-0.3, -0.2, 1.0), Vector3(0.3, -0.2, 1.0)]   ## which way elbows and knees point
var knee: Array[Vector3] = [Vector3(-0.08, 0, -1), Vector3(0.08, 0, -1)]


func mix(to: DriverPose, k: float) -> DriverPose:
	var p := DriverPose.new()
	p.pelvis = pelvis.interpolate_with(to.pelvis, k)
	p.chest = chest.interpolate_with(to.chest, k)
	p.head = Basis(Quaternion(head).slerp(Quaternion(to.head), k))
	for s in 2:
		p.hand[s] = hand[s].interpolate_with(to.hand[s], k)
		p.foot[s] = foot[s].interpolate_with(to.foot[s], k)
		p.curl[s] = curl[s].lerp(to.curl[s], k)
		p.elbow[s] = elbow[s].lerp(to.elbow[s], k)
		p.knee[s] = knee[s].lerp(to.knee[s], k)
	return p


## The same pose seen from another frame: xf takes this pose's frame to the new one.
func moved(xf: Transform3D) -> DriverPose:
	var p := mix(self, 0.0)
	p.pelvis = xf * pelvis
	p.chest = xf * chest
	p.head = xf.basis * head
	for s in 2:
		p.hand[s] = xf * hand[s]
		p.foot[s] = xf * foot[s]
		p.elbow[s] = xf.basis * elbow[s]
		p.knee[s] = xf.basis * knee[s]
	return p


## How a hand is turned: palm = the way the palm faces, thumb = the way the thumb side points.
static func hand_basis(s: int, palm: Vector3, thumb: Vector3) -> Basis:
	palm = palm.normalized()
	thumb = (thumb - palm * thumb.dot(palm)).normalized()
	var fingers := palm.cross(thumb) if s == 1 else thumb.cross(palm)
	return Basis(-palm if s == 1 else palm, -fingers, -thumb)


## A hand round something of this radius whose middle is at `at`.
static func grip(s: int, at: Vector3, radius: float, palm: Vector3, thumb: Vector3) -> Transform3D:
	var b := hand_basis(s, palm, thumb)
	return Transform3D(b, at - palm.normalized() * (radius + PALM) + b.y * 0.080)


## Standing still, breathing. t [s].
static func idle(t: float) -> DriverPose:
	var p := DriverPose.new()
	var breath := sin(t * 1.7)
	var sway := sin(t * 0.55)
	p.pelvis.origin += Vector3(0.012 * sway, -0.012, 0)
	p.chest = Transform3D(Basis(Vector3.RIGHT, 0.02 + 0.006 * breath), Vector3(0.006 * sway, DriverMesh.SHOULDER.y - 0.012 + 0.003 * breath, 0.004))
	p.head = Basis(Vector3.UP, 0.06 * sin(t * 0.31))
	for s in 2:
		var sgn := -1.0 if s == 0 else 1.0
		p.foot[s] = Transform3D(Basis(Vector3.UP, -0.14 * sgn), Vector3(0.115 * sgn, DriverMesh.ANKLE_Y, 0.02 if s == 0 else -0.02))
		p.hand[s] = Transform3D(hand_basis(s, Vector3(-sgn, 0, 0.25), Vector3(-0.25 * sgn, 0.12, -1)), Vector3(0.245 * sgn, 0.925 + 0.003 * breath, -0.045))
	return p


## Walking or running. v: velocity over the ground in the figure's frame [m/s]; cycle: 0..1 through two steps.
static func gait(v: Vector3, cycle: float) -> DriverPose:
	var p := DriverPose.new()
	var speed := v.length()
	var dir := v / maxf(speed, 0.01)
	var run := smoothstep(2.2, 4.0, speed)
	var stance := lerpf(0.58, 0.38, run)
	var reach := minf(lerpf(0.30, 0.40, run), stride(speed) * stance * 0.5)
	var lift := lerpf(0.09, 0.24, run)
	var bob := cos(cycle * TAU * 2.0)
	var low := lerpf(0.030, 0.060, run)
	var ahead := -dir.z                            # 1 = forward, -1 = backward
	var twist := sin(cycle * TAU) * lerpf(0.09, 0.15, run) * ahead
	p.pelvis = Transform3D(Basis(Vector3.UP, -twist) * Basis(Vector3.RIGHT, -0.10 * run * ahead), Vector3(0, DriverMesh.HIP.y - low + bob * lerpf(-0.014, 0.030, run), 0))
	var lean := Basis(dir.cross(Vector3.UP), -lerpf(0.05, 0.17, run)) if speed > 0.05 else Basis.IDENTITY
	p.chest = Transform3D(lean * Basis(Vector3.UP, twist * 1.4), p.pelvis.origin + lean * Vector3(0, DriverMesh.SHOULDER.y - DriverMesh.HIP.y, 0))
	p.head = Basis(Vector3.RIGHT, -0.04 * run)
	for s in 2:
		var sgn := -1.0 if s == 0 else 1.0
		var c := fposmod(cycle + 0.5 * s, 1.0)
		var at := 0.0                              # along the way, +1 = foot ahead
		var up := 0.0
		var pitch := 0.0                           # + = toes up
		if c < stance:
			var k := c / stance
			at = 1.0 - 2.0 * k
			pitch = lerpf(0.30, 0.0, minf(k * 5.0, 1.0)) - 0.55 * smoothstep(0.62, 1.0, k)
			up = 0.075 * smoothstep(0.62, 1.0, k)
		else:
			var k := (c - stance) / (1.0 - stance)
			at = -1.0 + 2.0 * smoothstep(0.0, 1.0, k)
			up = lift * sin(PI * pow(k, 0.75)) + 0.075 * (1.0 - smoothstep(0.0, 0.5, k))
			pitch = lerpf(-0.55 - 0.5 * run, 0.30, smoothstep(0.1, 0.9, k))
		p.foot[s] = Transform3D(Basis(Vector3.RIGHT, pitch * ahead), dir * (at * reach) + Vector3(lerpf(0.085, 0.060, run) * sgn, DriverMesh.ANKLE_Y + up, 0.0))
		# Arms swing against the legs.
		var swing := -cos(c * TAU) * ahead * lerpf(0.42, 0.75, run) * clampf(speed / 1.2, 0.0, 1.0)
		var bend := lerpf(0.28, 1.65, run) + 0.25 * swing
		var a := swing - 0.35 * run
		var shoulder := p.chest * Vector3(DriverMesh.SHOULDER.x * sgn, 0, 0)
		var upper := Vector3(0.10 * sgn, -cos(a), -sin(a)).normalized()
		var fore := Vector3(lerpf(0.03, -0.25, run) * sgn, -cos(a + bend), -sin(a + bend)).normalized()
		var wrist := shoulder + upper * (DriverMesh.SHOULDER.y - DriverMesh.ELBOW_Y) + fore * (DriverMesh.ELBOW_Y - DriverMesh.WRIST_Y)
		var thumb := Vector3(-0.2 * sgn, sin(a + bend), -cos(a + bend) + 0.001)
		p.hand[s] = Transform3D(hand_basis(s, Vector3(-sgn, 0, 0), thumb), wrist)
		p.curl[s] = RELAXED.lerp(FIST, 0.75 * run)
		p.elbow[s] = Vector3(0.35 * sgn, -0.2, 1.0)
	return p


## Ground covered in two steps at this speed [m].
static func stride(speed: float) -> float:
	return clampf(0.55 + 0.42 * speed, 0.6, 2.7)
