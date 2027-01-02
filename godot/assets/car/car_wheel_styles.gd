class_name CarWheelStyles
extends RefCounted
## Wheel designs for the car model. All are our own shapes "in the style of" a type (no maker's design is copied);
## width follows the part's published size. The physics never reads this file.
##   spokes, pair: spoke count; pair > 0 splits each into two, that far apart [rad]
##   hub_w, rim_w: half width of a spoke at the hub and at the rim [m]; dish: how far the hub sits behind the rim [m]
##   width: rim width [in]; color, metal, rough: the finish it comes in; lip: polished lip
##   rim_r, tyre_r, tyre_w: radii and tyre width [m] when not 17 in and the standard tyre; blocks: open gravel tread
##   rear: what differs at the back with wide rear tyres

const DEFAULT := "rays_17x75_cup"
const STYLES := {
	"rays_17x75_cup": {"title": "Twin five-spoke", "spokes": 5, "pair": 0.17, "hub_w": 0.013, "rim_w": 0.014, "dish": 0.016, "width": 7.5, "color": Color(0.055, 0.055, 0.06), "metal": 0.5, "rough": 0.35},
	"oem_17x7": {"title": "Factory ten-spoke", "spokes": 10, "pair": 0.0, "hub_w": 0.012, "rim_w": 0.018, "dish": 0.004, "width": 7.0, "color": Color(0.30, 0.31, 0.34), "metal": 0.7, "rough": 0.32},
	"oem_2016": {"title": "Factory ten-spoke, 2016", "spokes": 10, "pair": 0.0, "hub_w": 0.012, "rim_w": 0.018, "dish": 0.004, "width": 7.0, "color": Color(0.13, 0.135, 0.145), "metal": 0.7, "rough": 0.34},
	"oem_2024": {"title": "Factory wheel, 2024", "spokes": 8, "pair": 0.10, "hub_w": 0.010, "rim_w": 0.011, "dish": 0.008, "width": 7.0, "color": Color(0.20, 0.205, 0.22), "metal": 0.75, "rough": 0.26},
	"te37_17x75": {"title": "Forged six-spoke", "spokes": 6, "pair": 0.0, "hub_w": 0.026, "rim_w": 0.034, "dish": 0.022, "width": 7.5, "color": Color(0.42, 0.27, 0.12), "metal": 0.75, "rough": 0.38},
	"wheels.kogeki_17x8": {"title": "Mesh seven-spoke", "spokes": 7, "pair": 0.20, "hub_w": 0.010, "rim_w": 0.010, "dish": 0.028, "width": 8.0, "color": Color(0.17, 0.18, 0.20), "metal": 0.7, "rough": 0.4, "cross": true},
	"wheels.kogeki_17x9": {"title": "Deep nine-spoke", "spokes": 9, "pair": 0.0, "hub_w": 0.014, "rim_w": 0.016, "dish": 0.052, "width": 9.0, "color": Color(0.05, 0.05, 0.055), "metal": 0.5, "rough": 0.35, "lip": true},
	"wheels.evolver_17x8": {"title": "Five-spoke", "spokes": 5, "pair": 0.0, "hub_w": 0.021, "rim_w": 0.030, "dish": 0.040, "width": 8.0, "color": Color(0.80, 0.81, 0.82), "metal": 0.15, "rough": 0.25},
	"wheels.konig_hypergram_17x8": {"title": "Twelve-spoke", "spokes": 12, "pair": 0.0, "hub_w": 0.0075, "rim_w": 0.0095, "dish": 0.034, "width": 8.0, "color": Color(0.50, 0.37, 0.17), "metal": 0.75, "rough": 0.42},
	"wheels.rally_15x7": {"title": "Closed eight-spoke gravel wheel", "spokes": 8, "pair": 0.0, "hub_w": 0.020, "rim_w": 0.040, "dish": 0.010, "width": 7.0, "color": Color(0.86, 0.86, 0.84), "metal": 0.05, "rough": 0.45,
		"rim_r": 0.1905, "tyre_r": 0.3238, "blocks": true},
	"wheels.seven_orcus_15": {"title": "Seven eight-spoke", "spokes": 8, "pair": 0.0, "hub_w": 0.013, "rim_w": 0.017, "dish": 0.018, "width": 6.5, "color": Color(0.07, 0.07, 0.075), "metal": 0.55, "rough": 0.35,
		"rim_r": 0.1905, "tyre_r": 0.288, "disc_r": 0.127},
	"wheels.seven_apollo_13": {"title": "Seven thirteen-inch", "spokes": 6, "pair": 0.16, "hub_w": 0.010, "rim_w": 0.013, "dish": 0.012, "width": 6.0, "color": Color(0.045, 0.045, 0.05), "metal": 0.5, "rough": 0.32,
		"rim_r": 0.1651, "tyre_r": 0.2668, "tyre_w": 0.185, "disc_r": 0.127, "rear": {"width": 8.0, "tyre_r": 0.2833, "tyre_w": 0.215, "dish": 0.045}},
	"wheels.seven_classic_14": {"title": "Seven classic", "spokes": 8, "pair": 0.0, "hub_w": 0.019, "rim_w": 0.012, "dish": 0.008, "width": 6.0, "color": Color(0.74, 0.75, 0.77), "metal": 0.9, "rough": 0.2, "lip": true,
		"rim_r": 0.1778, "tyre_r": 0.2888, "tyre_w": 0.185, "disc_r": 0.127},
}


static func of(id: String) -> Dictionary:
	return STYLES.get(id, STYLES[DEFAULT])


## The factory wheel as it came in that year; any other wheel is the same in every year.
static func in_year(id: String, year: int) -> String:
	return "oem_%d" % year if id == "oem_17x7" and STYLES.has("oem_%d" % year) else id


## The rear wheel's style: the same design, wider when wide rear tyres are fitted.
static func rear_of(s: Dictionary, parts: Dictionary) -> Dictionary:
	return s.merged(s.rear, true) if s.has("rear") and String(parts.get("tyre_rear", "")).contains("_215") else s


## Barrel, lip, spokes, nuts and centre cap into k, outer side +X. rim_r: rim radius [m]. Materials: rim, lip, black.
static func build(k: CarMeshKit, s: Dictionary, rim_r: float) -> void:
	var rw: float = float(s.width) * 0.0254 * 0.5
	var lip := &"lip" if s.has("lip") else &"rim"
	k.lathe(&"rim", PackedVector2Array([Vector2(rim_r + 0.004, -rw), Vector2(rim_r - 0.006, -rw + 0.010), Vector2(rim_r - 0.010, -rw + 0.030),
		Vector2(rim_r - 0.010, rw - 0.030)]), 40)
	k.lathe(lip, PackedVector2Array([Vector2(rim_r - 0.010, rw - 0.030), Vector2(rim_r + 0.002, rw - 0.006), Vector2(rim_r + 0.004, rw),
		Vector2(rim_r - 0.006, rw + 0.003), Vector2(rim_r - 0.014, rw - 0.004), Vector2(rim_r - 0.019, rw - 0.020)]), 40)
	var face := rw - 0.022                    # spoke face at the rim
	var hub := face - float(s.dish)           # and at the hub
	var pair := float(s.pair)
	var arms: Array[float] = []
	for i in int(s.spokes):
		var a := TAU * i / int(s.spokes)
		if pair > 0.0:
			arms.append_array([a - pair, a + pair])
		else:
			arms.append(a)
	for a in arms:
		_spoke(k, Basis(Vector3.RIGHT, a), 0.048, rim_r - 0.008, hub, face, float(s.hub_w), float(s.rim_w))
	if s.has("cross"):                         # mesh: short struts between neighbouring arms near the rim
		for i in int(s.spokes):
			var a := TAU * (i + 0.5) / int(s.spokes)
			for sg: float in [-1.0, 1.0]:
				var p0 := Basis(Vector3.RIGHT, a) * Vector3(lerpf(hub, face, 0.95) - 0.006, rim_r - 0.012, 0.0)
				var p1 := Basis(Vector3.RIGHT, a + sg * (PI / int(s.spokes) - pair)) * Vector3(lerpf(hub, face, 0.55) - 0.006, 0.145, 0.0)
				k.tube(&"rim", PackedVector3Array([p0, p1]), 0.0075, 6)
	# Hub, lug seats and cap.
	k.lathe(&"rim", PackedVector2Array([Vector2(0.074, hub - 0.030), Vector2(0.074, hub - 0.004), Vector2(0.068, hub + 0.004), Vector2(0.034, hub + 0.006), Vector2(0.0, hub + 0.006)]), 28)
	for i in 4:
		var nb := Basis(Vector3.RIGHT, TAU * i / 4.0 + 0.4)
		k.cylinder(&"black", 0.013, 0.004, 12, Transform3D(nb, nb * Vector3(hub + 0.007, 0.050, 0)))
		k.cylinder(&"alu", 0.0085, 0.016, 6, Transform3D(nb, nb * Vector3(hub + 0.012, 0.050, 0)))
	k.lathe(&"black", PackedVector2Array([Vector2(0.027, hub + 0.005), Vector2(0.027, hub + 0.012), Vector2(0.023, hub + 0.016), Vector2(0.0, hub + 0.017)]), 20)


## One spoke: a rounded section swept from the hub to the rim, thicker at both ends.
static func _spoke(k: CarMeshKit, b: Basis, r0: float, r1: float, x0: float, x1: float, w0: float, w1: float) -> void:
	var rows := []
	for i in 8:
		var t := i / 7.0
		var x := lerpf(x0, x1, t * t * (3.0 - 2.0 * t))
		var w := lerpf(w0, w1, t) * (0.86 + 0.14 * absf(2.0 * t - 1.0) + 0.35 * maxf(0.0, (t - 0.86) / 0.14))
		var d := lerpf(0.030, 0.022, t)
		var r := lerpf(r0, r1, t)
		var row := PackedVector3Array()
		for p: Vector2 in [Vector2(-d, -w), Vector2(-0.005, -w), Vector2(0.0, -w * 0.72), Vector2(0.002, 0.0), Vector2(0.0, w * 0.72), Vector2(-0.005, w), Vector2(-d, w)]:
			row.append(b * Vector3(x + p.x, r, p.y))
		rows.append(row)
	k.grid(&"rim", rows, Transform3D.IDENTITY, true)
