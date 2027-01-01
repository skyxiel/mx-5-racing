class_name RangeShapes
extends RefCounted
## The numbers behind each car of RangeBody. Lengths in metres, frame as RangeBody. Overall length, width, height, wheelbase
## and tracks are the published ones (RR-300 to RR-308); everything else is ASSUMED, judged by eye.
##   width, belt, top, floor, tuck: [z, value] along the car: half width, shoulder height, height on the centre line,
##     underside, and how far the side leans in up to the shoulder
##   nose_profile, tail_profile: [height, how far back the skin lies]; *_bow: depth lost at the corner, and its power
##   cab: glasshouse. base, roof: z of the front and back edge in the middle; bow: how far the corners trail; rail: roof edge
##     height; half: half width of the roof; screen, back: across at the bottom, at the top, bottom, top (shares of the panel);
##     windows: outlines on the side panel, along (0 front, 1 back) and up
##   wheel, wheel_rear: see CarWheelStyles

const V := Vector2.ZERO

const PAINTS := {"mini": Color(0.42, 0.02, 0.025), "gti": Color(0.62, 0.03, 0.03), "escort": Color(0.80, 0.81, 0.80), "evo": Color(0.72, 0.03, 0.03), "s15": Color(0.03, 0.12, 0.33),
	"mustang": Color(0.80, 0.33, 0.02), "gt3": Color(0.76, 0.78, 0.80), "single": Color(0.02, 0.16, 0.40),
	"sr5": Color(0.02, 0.28, 0.42), "dmax": Color(0.72, 0.045, 0.03)}


static func of(car: String) -> Dictionary:
	return {"mini": MINI, "gti": GTI, "escort": ESCORT, "evo": EVO, "s15": S15, "mustang": MUSTANG, "gt3": GT3, "single": SINGLE, "sr5": SR5, "dmax": DMAX}[car]


const MINI := {
	"wb": 2.036, "tf": 1.205, "tr": 1.164, "nose": -1.505, "tail": 1.500, "half_width": 0.705,
	"width": [[-1.505, 0.655], [-1.30, 0.690], [-1.00, 0.700], [0.0, 0.705], [1.00, 0.700], [1.30, 0.680], [1.50, 0.640]],
	"belt": [[-1.505, 0.700], [-1.35, 0.765], [-1.00, 0.800], [-0.60, 0.835], [0.0, 0.850], [0.9, 0.845], [1.25, 0.815], [1.50, 0.720]],
	"top": [[-1.505, 0.745], [-1.42, 0.800], [-1.10, 0.855], [-0.62, 0.910], [0.0, 0.92], [1.15, 0.905], [1.35, 0.865], [1.50, 0.760]],
	"floor": [[-1.505, 0.270], [-1.20, 0.200], [-0.60, 0.165], [0.80, 0.165], [1.20, 0.220], [1.50, 0.290]],
	"tuck": [[-1.505, 0.09], [-1.0, 0.085], [0.0, 0.065], [1.0, 0.075], [1.5, 0.10]],
	"nose_profile": [[0.27, 0.060], [0.36, 0.012], [0.45, 0.0], [0.62, 0.012], [0.72, 0.040], [0.80, 0.100]], "nose_bow": Vector2(0.105, 3.0), "nose_round": 0.13,
	"tail_profile": [[0.29, 0.050], [0.38, 0.0], [0.60, 0.020], [0.76, 0.075], [0.86, 0.16]], "tail_bow": Vector2(0.09, 3.0), "tail_round": 0.12,
	"shoulder": 0.075, "crown": 2.0, "wide_at": 0.42, "under_tuck": 0.045, "lean": 1.6,
	"cab": {"base": Vector2(-0.690, 1.170), "roof": Vector2(-0.360, 0.900), "bow": Vector4(0.170, 0.110, 0.130, 0.090), "rail": [[-0.36, 1.272], [0.2, 1.296], [0.9, 1.262]], "crown": 0.050, "half": 0.530,
		"side_bulge": 0.012, "end_bulge": 0.016, "corner": 0.045, "narrow_front": 0.015, "narrow_rear": 0.030,
		"screen": Vector4(0.925, 0.900, 0.13, 0.90), "back": Vector4(0.800, 0.760, 0.22, 0.86),
		"windows": [[Vector2(0.055, 0.10), Vector2(0.115, 0.90), Vector2(0.520, 0.90), Vector2(0.530, 0.10)], [Vector2(0.575, 0.12), Vector2(0.570, 0.89), Vector2(0.885, 0.88), Vector2(0.900, 0.14)]]},
	"arch_front": {"r": 0.292, "hub": 0.249, "flare": 0.020, "wide": 0.035, "mat": "black"}, "arch_rear": {"r": 0.285, "hub": 0.249, "flat": 0.93, "flare": 0.022, "wide": 0.035, "mat": "black"},
	"front_lamps": [[0.500, 0.610, 0.088, "head", 0.0], [0.520, 0.445, 0.036, "amber", 0.0]], "bezel": "lip", "lamp_at": Vector3(0.500, 0.610, -1.44),
	"front_marks": [{"key": "black", "at": [Vector2(-0.300, 0.665), Vector2(0.300, 0.665), Vector2(0.360, 0.540), Vector2(0.330, 0.430), Vector2(-0.330, 0.430), Vector2(-0.360, 0.540)], "round": 0.05, "rim": "lip", "rim_w": 0.014, "slats": 8, "slat_key": "lip"},
		{"key": "plate_front", "at": [Vector2(-0.23, 0.345), Vector2(0.23, 0.345), Vector2(0.23, 0.265), Vector2(-0.23, 0.265)]}],
	"rear_marks": [{"key": "tail", "both": true, "at": [Vector2(0.505, 0.660), Vector2(0.575, 0.650), Vector2(0.585, 0.540), Vector2(0.505, 0.540)], "round": 0.025, "rim": "lip", "rim_w": 0.006},
		{"key": "amber", "both": true, "at": [Vector2(0.505, 0.532), Vector2(0.585, 0.532), Vector2(0.580, 0.480), Vector2(0.505, 0.480)], "round": 0.015, "rim": "lip", "rim_w": 0.006},
		{"key": "plate_rear", "at": [Vector2(-0.23, 0.560), Vector2(0.23, 0.560), Vector2(0.23, 0.470), Vector2(-0.23, 0.470)], "rim": "black"}],
	"bumper": {"key": "lip", "y_front": 0.385, "y_rear": 0.395, "h": 0.052, "wrap": 0.22, "out": 0.040},
	"doors": [[Vector2(-0.480, 0.86), Vector2(-0.500, 0.55), Vector2(-0.470, 0.230), Vector2(0.300, 0.230), Vector2(0.335, 0.55), Vector2(0.335, 0.86)]],
	"lids": [[Vector2(-0.56, -0.70), Vector2(-0.50, -1.38), Vector2(0.50, -1.38), Vector2(0.56, -0.70)]],
	"handles": [Vector2(0.230, 0.745)], "handle_key": "lip", "mirror": Vector2(-0.86, 0.060), "mirror_size": Vector3(0.115, 0.095, 0.06), "mirror_key": "lip",
	"exhaust": [[0.0, 0.215, 0.026]],
	"wheel": {"spokes": 8, "pair": 0.0, "hub_w": 0.016, "rim_w": 0.030, "dish": 0.022, "width": 5.5, "color": Color(0.80, 0.80, 0.78), "metal": 0.2, "rough": 0.4, "rim_r": 0.127, "tyre_r": 0.249, "tyre_w": 0.165, "disc_r": 0.095},
	"seat": {"x": 0.290, "eye": Vector3(0.290, 1.085, 0.230), "floor": 0.205, "wheel_r": 0.180, "wheel_tilt": 52.0, "kind": "classic", "back": true}, "number": Vector2(-0.06, 0.54),
}

const GTI := {
	"wb": 2.420, "tf": 1.393, "tr": 1.333, "nose": -1.900, "tail": 1.790, "half_width": 0.786,
	"width": [[-1.90, 0.735], [-1.60, 0.765], [-1.20, 0.775], [0.0, 0.778], [1.20, 0.772], [1.55, 0.750], [1.79, 0.715]],
	"belt": [[-1.90, 0.655], [-1.70, 0.715], [-1.20, 0.795], [-0.80, 0.850], [0.0, 0.875], [1.0, 0.900], [1.55, 0.905], [1.79, 0.860]],
	"top": [[-1.90, 0.690], [-1.80, 0.735], [-1.40, 0.810], [-0.95, 0.890], [0.0, 0.93], [1.50, 0.935], [1.79, 0.880]],
	"floor": [[-1.90, 0.255], [-1.50, 0.200], [-0.80, 0.180], [0.90, 0.180], [1.40, 0.230], [1.79, 0.300]],
	"tuck": [[-1.90, 0.07], [-1.2, 0.065], [0.0, 0.060], [1.2, 0.055], [1.79, 0.06]],
	"nose_profile": [[0.25, 0.060], [0.33, 0.010], [0.42, 0.0], [0.50, 0.010], [0.56, 0.050], [0.70, 0.085], [0.80, 0.16]], "nose_bow": Vector2(0.13, 2.6), "nose_round": 0.10,
	"tail_profile": [[0.30, 0.030], [0.40, 0.0], [0.50, 0.010], [0.56, 0.045], [0.80, 0.075], [0.95, 0.12]], "tail_bow": Vector2(0.10, 2.8), "tail_round": 0.10,
	"shoulder": 0.040, "crown": 2.6, "wide_at": 0.55, "under_tuck": 0.040, "lean": 1.7,
	"cab": {"base": Vector2(-0.900, 1.640), "roof": Vector2(-0.290, 1.200), "bow": Vector4(0.210, 0.110, 0.060, 0.050), "rail": [[-0.29, 1.262], [0.35, 1.300], [1.20, 1.268]], "crown": 0.050, "half": 0.560,
		"side_bulge": 0.014, "end_bulge": 0.022, "corner": 0.035, "screen": Vector4(0.930, 0.915, 0.08, 0.92), "back": Vector4(0.880, 0.860, 0.08, 0.90),
		"windows": [[Vector2(0.150, 0.085), Vector2(0.200, 0.90), Vector2(0.530, 0.90), Vector2(0.505, 0.085)], [Vector2(0.545, 0.085), Vector2(0.570, 0.90), Vector2(0.860, 0.87), Vector2(0.800, 0.10)]]},
	"arch_front": {"r": 0.345, "hub": 0.292, "flare": 0.028, "wide": 0.050, "mat": "black"}, "arch_rear": {"r": 0.345, "hub": 0.292, "flat": 0.96, "flare": 0.030, "wide": 0.050, "mat": "black"},
	"lamp_at": Vector3(0.560, 0.620, -1.80),
	"front_marks": [{"key": "lens", "back": true, "both": true, "at": [Vector2(0.415, 0.690), Vector2(0.690, 0.672), Vector2(0.700, 0.560), Vector2(0.415, 0.550)], "round": 0.012, "rim": "black", "rim_w": 0.008},
		{"key": "black", "at": [Vector2(-0.385, 0.685), Vector2(0.385, 0.685), Vector2(0.385, 0.560), Vector2(-0.385, 0.560)], "round": 0.012, "slats": 5, "slat_key": "satin"},
		{"key": "black", "at": [Vector2(-0.68, 0.360), Vector2(0.68, 0.360), Vector2(0.62, 0.275), Vector2(-0.62, 0.275)], "round": 0.02, "slats": 2}],
	"rear_marks": [{"key": "lens_red", "back": true, "both": true, "at": [Vector2(0.445, 0.795), Vector2(0.675, 0.785), Vector2(0.685, 0.620), Vector2(0.445, 0.620)], "round": 0.012, "rim": "black", "rim_w": 0.008},
		{"key": "black", "at": [Vector2(-0.425, 0.790), Vector2(0.425, 0.790), Vector2(0.425, 0.625), Vector2(-0.425, 0.625)], "round": 0.01},
		{"key": "plate_rear", "at": [Vector2(-0.26, 0.755), Vector2(0.26, 0.755), Vector2(0.26, 0.655), Vector2(-0.26, 0.655)]}],
	"bumper": {"key": "black", "y_front": 0.450, "y_rear": 0.470, "h": 0.098, "wrap": 0.36, "out": 0.020, "strip": "red", "plate": true},
	"doors": [[Vector2(-0.640, 0.90), Vector2(-0.690, 0.60), Vector2(-0.660, 0.240), Vector2(0.450, 0.240), Vector2(0.560, 0.50), Vector2(0.575, 0.90)]],
	"lids": [[Vector2(-0.64, -0.90), Vector2(-0.60, -1.78), Vector2(0.60, -1.78), Vector2(0.64, -0.90)]],
	"handles": [Vector2(0.430, 0.790)], "mirror": Vector2(-0.50, 0.065), "mirror_key": "black", "exhaust": [[-0.42, 0.265, 0.030]],
	"wheel": {"spokes": 9, "pair": 0.0, "hub_w": 0.018, "rim_w": 0.028, "dish": 0.012, "width": 6.0, "color": Color(0.42, 0.43, 0.45), "metal": 0.7, "rough": 0.35, "rim_r": 0.1905, "tyre_r": 0.292, "tyre_w": 0.185, "disc_r": 0.124},
	"seat": {"x": 0.345, "eye": Vector3(0.345, 1.120, 0.280), "floor": 0.230, "wheel_r": 0.185, "wheel_tilt": 28.0, "kind": "eighties", "back": true},
}

const ESCORT := {
	"wb": 2.405, "tf": 1.360, "tr": 1.380, "nose": -1.920, "tail": 2.050, "half_width": 0.870,
	"width": [[-1.92, 0.755], [-1.60, 0.775], [-1.00, 0.785], [0.0, 0.788], [1.20, 0.785], [1.75, 0.770], [2.05, 0.745]],
	"belt": [[-1.92, 0.765], [-1.70, 0.790], [-1.20, 0.810], [-0.60, 0.835], [0.0, 0.840], [1.0, 0.845], [1.5, 0.850], [2.05, 0.835]],
	"top": [[-1.92, 0.785], [-1.85, 0.805], [-1.30, 0.850], [-0.70, 0.890], [0.0, 0.90], [1.35, 0.885], [1.80, 0.875], [2.05, 0.855]],
	"floor": [[-1.92, 0.250], [-1.50, 0.210], [-0.80, 0.200], [0.90, 0.200], [1.60, 0.250], [2.05, 0.330]],
	"tuck": [[-1.92, 0.05], [0.0, 0.060], [1.2, 0.055], [2.05, 0.05]],
	"nose_profile": [[0.25, 0.070], [0.40, 0.020], [0.52, 0.010], [0.56, 0.0], [0.76, 0.0], [0.84, 0.030]], "nose_bow": Vector2(0.050, 3.4), "nose_round": 0.05,
	"tail_profile": [[0.33, 0.060], [0.45, 0.015], [0.60, 0.0], [0.80, 0.020], [0.90, 0.045]], "tail_bow": Vector2(0.040, 3.4), "tail_round": 0.05,
	"shoulder": 0.035, "crown": 3.0, "wide_at": 0.62, "under_tuck": 0.055, "lean": 1.4,
	"cab": {"base": Vector2(-0.730, 1.330), "roof": Vector2(-0.260, 0.850), "bow": Vector4(0.130, 0.090, 0.090, 0.060), "rail": [[-0.26, 1.236], [0.25, 1.262], [0.85, 1.235]], "crown": 0.055, "half": 0.545,
		"side_bulge": 0.012, "end_bulge": 0.020, "corner": 0.03, "screen": Vector4(0.940, 0.920, 0.08, 0.92), "back": Vector4(0.880, 0.850, 0.11, 0.90),
		"windows": [[Vector2(0.065, 0.085), Vector2(0.150, 0.90), Vector2(0.560, 0.90), Vector2(0.545, 0.085)], [Vector2(0.590, 0.090), Vector2(0.605, 0.90), Vector2(0.830, 0.87), Vector2(0.780, 0.10)]]},
	"arch_front": {"r": 0.345, "hub": 0.292, "flare": 0.082, "wide": 0.085}, "arch_rear": {"r": 0.345, "hub": 0.292, "flat": 0.98, "flare": 0.082, "wide": 0.085},
	"front_lamps": [[0.585, 0.665, 0.086, "head", 0.0]], "bezel": "satin", "lamp_at": Vector3(0.585, 0.665, -1.88),
	"front_marks": [{"key": "black", "at": [Vector2(-0.715, 0.765), Vector2(0.715, 0.765), Vector2(0.715, 0.565), Vector2(-0.715, 0.565)], "round": 0.02, "slats": 7, "slat_key": "satin"},
		{"key": "black", "at": [Vector2(-0.38, 0.410), Vector2(0.38, 0.410), Vector2(0.35, 0.305), Vector2(-0.35, 0.305)], "round": 0.03, "slats": 2},
		{"key": "amber", "both": true, "at": [Vector2(0.52, 0.475), Vector2(0.68, 0.475), Vector2(0.68, 0.425), Vector2(0.52, 0.425)], "round": 0.01, "rim": "black"}],
	"rear_marks": [{"key": "tail", "both": true, "at": [Vector2(0.430, 0.755), Vector2(0.600, 0.755), Vector2(0.600, 0.635), Vector2(0.430, 0.635)], "round": 0.01, "rim": "black", "rim_w": 0.008},
		{"key": "amber", "both": true, "at": [Vector2(0.612, 0.755), Vector2(0.705, 0.755), Vector2(0.705, 0.635), Vector2(0.612, 0.635)], "round": 0.01, "rim": "black", "rim_w": 0.008},
		{"key": "plate_rear", "at": [Vector2(-0.26, 0.560), Vector2(0.26, 0.560), Vector2(0.26, 0.460), Vector2(-0.26, 0.460)], "rim": "black"}],
	"bumper": {"key": "black", "y_front": 0.510, "y_rear": 0.590, "h": 0.050, "wrap": 0.20, "out": 0.022},
	"doors": [[Vector2(-0.560, 0.87), Vector2(-0.585, 0.55), Vector2(-0.570, 0.250), Vector2(0.430, 0.250), Vector2(0.505, 0.45), Vector2(0.515, 0.87)]],
	"lids": [[Vector2(-0.68, -0.76), Vector2(-0.68, -1.86), Vector2(0.68, -1.86), Vector2(0.68, -0.76)], [Vector2(-0.60, 1.99), Vector2(-0.60, 1.36), Vector2(0.60, 1.36), Vector2(0.60, 1.99)]],
	"handles": [Vector2(0.390, 0.770)], "handle_key": "lip", "mirror": Vector2(-0.52, 0.060), "mirror_size": Vector3(0.150, 0.100, 0.07), "exhaust": [[0.45, 0.285, 0.036]],
	"wheel": {"spokes": 4, "pair": 0.30, "hub_w": 0.026, "rim_w": 0.030, "dish": 0.040, "width": 8.0, "color": Color(0.78, 0.62, 0.22), "metal": 0.6, "rough": 0.4, "rim_r": 0.1651, "tyre_r": 0.292, "tyre_w": 0.205, "disc_r": 0.133},
	"seat": {"x": 0.330, "eye": Vector3(0.330, 1.080, 0.250), "floor": 0.250, "wheel_r": 0.175, "wheel_tilt": 25.0, "kind": "rally"}, "race": true, "cage": true, "number": Vector2(-0.05, 0.56),
}

const EVO := {
	"wb": 2.510, "tf": 1.510, "tr": 1.505, "nose": -2.170, "tail": 2.180, "half_width": 0.885,
	"width": [[-2.17, 0.820], [-1.80, 0.862], [-1.25, 0.868], [-0.60, 0.850], [0.30, 0.850], [1.25, 0.868], [1.80, 0.850], [2.18, 0.800]],
	"belt": [[-2.17, 0.640], [-1.95, 0.715], [-1.30, 0.815], [-0.70, 0.880], [0.0, 0.905], [1.0, 0.940], [1.6, 0.955], [2.18, 0.915]],
	"top": [[-2.17, 0.680], [-2.05, 0.735], [-1.60, 0.830], [-0.80, 0.955], [0.0, 0.97], [1.45, 0.985], [1.85, 0.990], [2.18, 0.955]],
	"floor": [[-2.17, 0.190], [-1.70, 0.165], [-0.80, 0.170], [1.00, 0.170], [1.70, 0.210], [2.18, 0.270]],
	"tuck": [[-2.17, 0.10], [-1.3, 0.110], [-0.6, 0.085], [0.6, 0.085], [1.3, 0.100], [2.18, 0.09]],
	"nose_profile": [[0.19, 0.045], [0.26, 0.0], [0.48, 0.005], [0.55, 0.045], [0.68, 0.085], [0.76, 0.16]], "nose_bow": Vector2(0.21, 2.6), "nose_round": 0.13,
	"tail_profile": [[0.27, 0.030], [0.36, 0.0], [0.58, 0.012], [0.64, 0.050], [0.95, 0.075], [1.0, 0.10]], "tail_bow": Vector2(0.13, 2.8), "tail_round": 0.10,
	"shoulder": 0.050, "crown": 2.6, "wide_at": 0.52, "under_tuck": 0.045, "lean": 1.9,
	"cab": {"base": Vector2(-0.860, 1.560), "roof": Vector2(-0.120, 0.930), "bow": Vector4(0.200, 0.110, 0.080, 0.060), "rail": [[-0.12, 1.318], [0.40, 1.352], [0.93, 1.318]], "crown": 0.055, "half": 0.570,
		"side_bulge": 0.016, "end_bulge": 0.022, "corner": 0.030, "screen": Vector4(0.935, 0.920, 0.07, 0.92), "back": Vector4(0.890, 0.860, 0.10, 0.91),
		"windows": [[Vector2(0.105, 0.075), Vector2(0.185, 0.90), Vector2(0.470, 0.905), Vector2(0.440, 0.075)], [Vector2(0.478, 0.075), Vector2(0.510, 0.905), Vector2(0.830, 0.885), Vector2(0.785, 0.50), Vector2(0.760, 0.080)]]},
	"arch_front": {"r": 0.370, "hub": 0.317, "flare": 0.016, "wide": 0.080}, "arch_rear": {"r": 0.368, "hub": 0.317, "flat": 0.97, "flare": 0.016, "wide": 0.085},
	"front_lamps": [[0.640, 0.330, 0.072, "fog", 0.0]], "bezel": "black", "lamp_at": Vector3(0.600, 0.625, -1.98),
	"front_marks": [{"key": "lens", "back": true, "both": true, "at": [Vector2(0.345, 0.675), Vector2(0.560, 0.695), Vector2(0.775, 0.690), Vector2(0.790, 0.600), Vector2(0.600, 0.560), Vector2(0.385, 0.575)], "round": 0.018, "rim": "black", "rim_w": 0.005},
		{"key": "black", "at": [Vector2(-0.300, 0.655), Vector2(0.300, 0.655), Vector2(0.335, 0.580), Vector2(-0.335, 0.580)], "round": 0.015, "slats": 2, "slat_key": "satin"},
		{"key": "black", "at": [Vector2(-0.470, 0.470), Vector2(0.470, 0.470), Vector2(0.500, 0.255), Vector2(-0.500, 0.255)], "round": 0.035, "slats": 3, "slat_key": "alu"},
		{"key": "black", "both": true, "at": [Vector2(0.555, 0.425), Vector2(0.735, 0.420), Vector2(0.735, 0.245), Vector2(0.555, 0.245)], "round": 0.05},
		{"key": "plate_front", "at": [Vector2(-0.17, 0.555), Vector2(0.17, 0.555), Vector2(0.17, 0.485), Vector2(-0.17, 0.485)]}],
	"rear_marks": [{"key": "lens_red", "back": true, "both": true, "at": [Vector2(0.430, 0.880), Vector2(0.745, 0.880), Vector2(0.765, 0.690), Vector2(0.480, 0.690)], "round": 0.02, "rim": "black", "rim_w": 0.005},
		{"key": "plate_rear", "at": [Vector2(-0.17, 0.830), Vector2(0.17, 0.830), Vector2(0.17, 0.700), Vector2(-0.17, 0.700)], "rim": "black"},
		{"key": "black", "at": [Vector2(-0.52, 0.350), Vector2(0.52, 0.350), Vector2(0.48, 0.285), Vector2(-0.48, 0.285)], "round": 0.02}],
	"doors": [[Vector2(-0.620, 0.92), Vector2(-0.690, 0.60), Vector2(-0.670, 0.240), Vector2(0.290, 0.240), Vector2(0.300, 0.93)], [Vector2(0.300, 0.240), Vector2(0.900, 0.240), Vector2(0.930, 0.42), Vector2(1.180, 0.75), Vector2(1.220, 0.96)]],
	"lids": [[Vector2(-0.70, -0.86), Vector2(-0.62, -1.97), Vector2(0.62, -1.97), Vector2(0.70, -0.86)], [Vector2(-0.63, 2.10), Vector2(-0.66, 1.60), Vector2(0.66, 1.60), Vector2(0.63, 2.10)]],
	"handles": [Vector2(0.200, 0.835), Vector2(1.070, 0.850)], "handle_key": "body", "mirror": Vector2(-0.52, 0.070), "exhaust": [[-0.50, 0.265, 0.045]], "wing": "evo", "vents": true,
	"wheel": {"spokes": 10, "pair": 0.0, "hub_w": 0.011, "rim_w": 0.017, "dish": 0.012, "width": 7.5, "color": Color(0.72, 0.73, 0.74), "metal": 0.4, "rough": 0.3, "rim_r": 0.216, "tyre_r": 0.317, "tyre_w": 0.225, "disc_r": 0.160},
	"seat": {"x": 0.360, "eye": Vector3(0.360, 1.145, 0.330), "floor": 0.230, "wheel_r": 0.185, "wheel_tilt": 25.0, "kind": "nineties", "back": true}, "number": Vector2(-0.20, 0.58),
}

const S15 := {
	"wb": 2.525, "tf": 1.470, "tr": 1.460, "nose": -2.190, "tail": 2.250, "half_width": 0.848,
	"width": [[-2.19, 0.775], [-1.85, 0.822], [-1.26, 0.843], [-0.50, 0.826], [0.40, 0.830], [1.26, 0.845], [1.85, 0.822], [2.25, 0.760]],
	"belt": [[-2.19, 0.575], [-1.95, 0.650], [-1.30, 0.765], [-0.70, 0.810], [0.0, 0.825], [0.9, 0.860], [1.4, 0.880], [2.25, 0.850]],
	"top": [[-2.19, 0.600], [-2.05, 0.655], [-1.55, 0.765], [-0.80, 0.870], [0.0, 0.89], [1.55, 0.910], [1.95, 0.920], [2.25, 0.890]],
	"floor": [[-2.19, 0.180], [-1.70, 0.150], [-0.80, 0.150], [1.00, 0.150], [1.70, 0.190], [2.25, 0.260]],
	"tuck": [[-2.19, 0.10], [-1.3, 0.120], [-0.5, 0.090], [0.6, 0.090], [1.3, 0.115], [2.25, 0.09]],
	"nose_profile": [[0.18, 0.040], [0.25, 0.0], [0.42, 0.010], [0.50, 0.050], [0.60, 0.105], [0.72, 0.25]], "nose_bow": Vector2(0.27, 2.4), "nose_round": 0.13,
	"tail_profile": [[0.26, 0.030], [0.35, 0.0], [0.56, 0.018], [0.62, 0.055], [0.88, 0.050], [0.94, 0.07]], "tail_bow": Vector2(0.17, 2.6), "tail_round": 0.12,
	"shoulder": 0.060, "crown": 2.4, "wide_at": 0.54, "under_tuck": 0.050, "lean": 2.0,
	"cab": {"base": Vector2(-0.800, 1.560), "roof": Vector2(0.010, 0.740), "bow": Vector4(0.230, 0.110, 0.080, 0.070), "rail": [[0.01, 1.196], [0.35, 1.220], [0.74, 1.192]], "crown": 0.055, "half": 0.520,
		"side_bulge": 0.020, "end_bulge": 0.030, "corner": 0.028, "screen": Vector4(0.935, 0.915, 0.06, 0.93), "back": Vector4(0.870, 0.830, 0.10, 0.92),
		"windows": [[Vector2(0.095, 0.075), Vector2(0.225, 0.89), Vector2(0.700, 0.89), Vector2(0.575, 0.075)], [Vector2(0.595, 0.080), Vector2(0.725, 0.88), Vector2(0.860, 0.80), Vector2(0.745, 0.090)]]},
	"arch_front": {"r": 0.366, "hub": 0.316, "flare": 0.012, "wide": 0.070}, "arch_rear": {"r": 0.366, "hub": 0.316, "flat": 0.97, "flare": 0.012, "wide": 0.075},
	"front_lamps": [[0.600, 0.290, 0.045, "fog", 0.0]], "bezel": "black", "lamp_at": Vector3(0.580, 0.555, -1.96),
	"front_marks": [{"key": "lens", "back": true, "both": true, "at": [Vector2(0.330, 0.545), Vector2(0.560, 0.625), Vector2(0.745, 0.665), Vector2(0.755, 0.580), Vector2(0.640, 0.510), Vector2(0.370, 0.500)], "round": 0.014, "rim": "black", "rim_w": 0.004},
		{"key": "black", "at": [Vector2(-0.250, 0.515), Vector2(0.250, 0.515), Vector2(0.235, 0.465), Vector2(-0.235, 0.465)], "round": 0.015, "slats": 1},
		{"key": "black", "at": [Vector2(-0.420, 0.370), Vector2(0.420, 0.370), Vector2(0.480, 0.215), Vector2(-0.480, 0.215)], "round": 0.030, "slats": 3},
		{"key": "black", "both": true, "at": [Vector2(0.530, 0.345), Vector2(0.690, 0.350), Vector2(0.680, 0.225), Vector2(0.545, 0.225)], "round": 0.03},
		{"key": "plate_front", "at": [Vector2(-0.17, 0.455), Vector2(0.17, 0.455), Vector2(0.17, 0.385), Vector2(-0.17, 0.385)]}],
	"rear_marks": [{"key": "lens_red", "back": true, "both": true, "at": [Vector2(0.360, 0.790), Vector2(0.560, 0.815), Vector2(0.730, 0.830), Vector2(0.735, 0.690), Vector2(0.390, 0.660)], "round": 0.02, "rim": "black", "rim_w": 0.005},
		{"key": "plate_rear", "at": [Vector2(-0.17, 0.790), Vector2(0.17, 0.790), Vector2(0.17, 0.665), Vector2(-0.17, 0.665)], "rim": "black"},
		{"key": "black", "at": [Vector2(-0.50, 0.330), Vector2(0.50, 0.330), Vector2(0.45, 0.275), Vector2(-0.45, 0.275)], "round": 0.02}],
	"doors": [[Vector2(-0.560, 0.85), Vector2(-0.640, 0.55), Vector2(-0.620, 0.220), Vector2(0.560, 0.220), Vector2(0.680, 0.50), Vector2(0.690, 0.88)]],
	"lids": [[Vector2(-0.66, -0.80), Vector2(-0.56, -1.98), Vector2(0.56, -1.98), Vector2(0.66, -0.80)], [Vector2(-0.60, 2.19), Vector2(-0.63, 1.60), Vector2(0.63, 1.60), Vector2(0.60, 2.19)]],
	"handles": [Vector2(0.560, 0.760)], "handle_key": "body", "mirror": Vector2(-0.44, 0.065), "exhaust": [[-0.50, 0.250, 0.045]], "wing": "lip",
	"wheel": {"spokes": 5, "pair": 0.0, "hub_w": 0.026, "rim_w": 0.036, "dish": 0.014, "width": 7.0, "color": Color(0.62, 0.63, 0.65), "metal": 0.7, "rough": 0.3, "rim_r": 0.2032, "tyre_r": 0.316, "tyre_w": 0.205, "disc_r": 0.140},
	"seat": {"x": 0.355, "eye": Vector3(0.355, 1.035, 0.400), "floor": 0.200, "wheel_r": 0.182, "wheel_tilt": 23.0, "kind": "nineties", "back": true}, "number": Vector2(0.0, 0.53),
}

const MUSTANG := {
	"wb": 2.720, "tf": 1.582, "tr": 1.647, "nose": -2.210, "tail": 2.570, "half_width": 0.957,
	"width": [[-2.21, 0.870], [-1.90, 0.918], [-1.36, 0.945], [-0.60, 0.912], [0.40, 0.918], [1.36, 0.957], [2.05, 0.930], [2.57, 0.860]],
	"belt": [[-2.21, 0.760], [-2.00, 0.815], [-1.40, 0.890], [-0.70, 0.925], [0.0, 0.930], [0.9, 0.950], [1.4, 0.985], [2.0, 0.985], [2.57, 0.955]],
	"top": [[-2.21, 0.790], [-2.10, 0.835], [-1.50, 0.925], [-0.65, 1.005], [0.0, 1.02], [1.85, 1.025], [2.25, 1.040], [2.57, 1.015]],
	"floor": [[-2.21, 0.190], [-1.80, 0.160], [-0.90, 0.165], [1.10, 0.165], [1.90, 0.200], [2.57, 0.290]],
	"tuck": [[-2.21, 0.09], [-1.36, 0.115], [-0.5, 0.085], [0.6, 0.085], [1.36, 0.130], [2.0, 0.120], [2.57, 0.09]],
	"nose_profile": [[0.19, 0.070], [0.26, 0.030], [0.45, 0.025], [0.55, 0.0], [0.74, 0.020], [0.82, 0.075], [0.90, 0.19]], "nose_bow": Vector2(0.21, 2.6), "nose_round": 0.13,
	"tail_profile": [[0.29, 0.050], [0.38, 0.0], [0.62, 0.010], [0.68, 0.040], [0.98, 0.030], [1.05, 0.05]], "tail_bow": Vector2(0.15, 2.8), "tail_round": 0.12,
	"shoulder": 0.070, "crown": 2.5, "wide_at": 0.60, "under_tuck": 0.060, "lean": 2.0,
	"cab": {"base": Vector2(-0.640, 1.900), "roof": Vector2(0.140, 0.820), "bow": Vector4(0.220, 0.110, 0.090, 0.070), "rail": [[0.14, 1.286], [0.45, 1.308], [0.82, 1.272]], "crown": 0.060, "half": 0.570,
		"side_bulge": 0.022, "end_bulge": 0.028, "corner": 0.030, "screen": Vector4(0.935, 0.915, 0.06, 0.93), "back": Vector4(0.840, 0.800, 0.12, 0.92),
		"windows": [[Vector2(0.080, 0.075), Vector2(0.200, 0.88), Vector2(0.700, 0.88), Vector2(0.530, 0.075)], [Vector2(0.555, 0.090), Vector2(0.700, 0.80), Vector2(0.780, 0.62), Vector2(0.690, 0.100)]]},
	"arch_front": {"r": 0.392, "hub": 0.343, "flare": 0.012, "wide": 0.070}, "arch_rear": {"r": 0.400, "hub": 0.351, "flat": 0.98, "flare": 0.012, "wide": 0.075},
	"lamp_at": Vector3(0.700, 0.720, -2.05),
	"front_marks": [{"key": "lens", "back": true, "both": true, "at": [Vector2(0.550, 0.765), Vector2(0.835, 0.800), Vector2(0.840, 0.735), Vector2(0.700, 0.685), Vector2(0.560, 0.680)], "round": 0.014, "rim": "black", "rim_w": 0.006},
		{"key": "black", "at": [Vector2(-0.430, 0.780), Vector2(0.430, 0.780), Vector2(0.530, 0.660), Vector2(0.470, 0.520), Vector2(-0.470, 0.520), Vector2(-0.530, 0.660)], "round": 0.025, "slats": 6, "slat_key": "satin"},
		{"key": "black", "at": [Vector2(-0.560, 0.390), Vector2(0.560, 0.390), Vector2(0.500, 0.255), Vector2(-0.500, 0.255)], "round": 0.030, "slats": 3},
		{"key": "black", "both": true, "at": [Vector2(0.650, 0.400), Vector2(0.800, 0.420), Vector2(0.790, 0.280), Vector2(0.690, 0.280)], "round": 0.025},
		{"key": "plate_front", "at": [Vector2(-0.16, 0.500), Vector2(0.16, 0.500), Vector2(0.16, 0.410), Vector2(-0.16, 0.410)]}],
	"rear_marks": [{"key": "black", "at": [Vector2(-0.800, 0.925), Vector2(0.800, 0.925), Vector2(0.780, 0.735), Vector2(-0.780, 0.735)], "round": 0.03},
		{"key": "tail", "both": true, "on": "black", "at": [Vector2(0.495, 0.905), Vector2(0.560, 0.905), Vector2(0.555, 0.755), Vector2(0.495, 0.755)], "round": 0.014},
		{"key": "tail", "both": true, "on": "black", "at": [Vector2(0.590, 0.905), Vector2(0.655, 0.905), Vector2(0.650, 0.755), Vector2(0.588, 0.755)], "round": 0.014},
		{"key": "tail", "both": true, "on": "black", "at": [Vector2(0.685, 0.905), Vector2(0.755, 0.905), Vector2(0.745, 0.755), Vector2(0.682, 0.755)], "round": 0.014},
		{"key": "plate_rear", "at": [Vector2(-0.16, 0.660), Vector2(0.16, 0.660), Vector2(0.16, 0.540), Vector2(-0.16, 0.540)], "rim": "black"},
		{"key": "black", "at": [Vector2(-0.62, 0.440), Vector2(0.62, 0.440), Vector2(0.56, 0.320), Vector2(-0.56, 0.320)], "round": 0.03}],
	"doors": [[Vector2(-0.400, 0.94), Vector2(-0.500, 0.60), Vector2(-0.470, 0.240), Vector2(0.730, 0.240), Vector2(0.840, 0.55), Vector2(0.850, 0.97)]],
	"lids": [[Vector2(-0.72, -0.64), Vector2(-0.68, -2.02), Vector2(0.68, -2.02), Vector2(0.72, -0.64)], [Vector2(-0.62, 2.50), Vector2(-0.66, 1.94), Vector2(0.66, 1.94), Vector2(0.62, 2.50)]],
	"handles": [Vector2(0.710, 0.860)], "handle_key": "body", "mirror": Vector2(-0.24, 0.070), "exhaust": [[-0.60, 0.330, 0.050], [0.60, 0.330, 0.050]], "wing": "lip",
	"wheel": {"spokes": 5, "pair": 0.16, "hub_w": 0.014, "rim_w": 0.017, "dish": 0.018, "width": 9.0, "color": Color(0.10, 0.10, 0.11), "metal": 0.6, "rough": 0.35, "rim_r": 0.2413, "tyre_r": 0.343, "tyre_w": 0.255, "disc_r": 0.190},
	"wheel_rear": {"tyre_r": 0.351, "tyre_w": 0.275, "width": 9.5, "dish": 0.030},
	"seat": {"x": -0.380, "eye": Vector3(-0.380, 1.130, 0.500), "floor": 0.230, "wheel_r": 0.185, "wheel_tilt": 23.0, "kind": "modern", "back": true}, "number": Vector2(0.15, 0.62),
}

const GT3 := {
	"wb": 2.459, "tf": 1.660, "tr": 1.590, "nose": -2.240, "tail": 2.300, "half_width": 0.960,
	"width": [[-2.24, 0.840], [-1.90, 0.930], [-1.23, 0.958], [-0.60, 0.900], [0.20, 0.895], [0.80, 0.930], [1.25, 0.956], [1.80, 0.935], [2.30, 0.850]],
	"belt": [[-2.24, 0.545], [-2.00, 0.660], [-1.70, 0.755], [-1.23, 0.815], [-0.70, 0.820], [0.0, 0.830], [0.8, 0.865], [1.3, 0.890], [1.8, 0.850], [2.30, 0.750]],
	"top": [[-2.24, 0.560], [-2.10, 0.600], [-1.70, 0.665], [-1.20, 0.745], [-0.85, 0.830], [0.0, 0.88], [1.60, 0.930], [2.00, 0.870], [2.30, 0.790]],
	"floor": [[-2.24, 0.105], [-1.70, 0.100], [-0.80, 0.095], [1.00, 0.095], [1.70, 0.130], [2.30, 0.250]],
	"tuck": [[-2.24, 0.12], [-1.7, 0.170], [-1.23, 0.190], [-0.6, 0.120], [0.3, 0.105], [0.9, 0.150], [1.3, 0.200], [1.8, 0.190], [2.30, 0.12]],
	"nose_profile": [[0.10, 0.010], [0.16, 0.0], [0.35, 0.020], [0.45, 0.070], [0.55, 0.150], [0.70, 0.36]], "nose_bow": Vector2(0.30, 2.4), "nose_round": 0.15,
	"tail_profile": [[0.25, 0.100], [0.34, 0.030], [0.50, 0.0], [0.68, 0.030], [0.78, 0.080], [0.88, 0.16]], "tail_bow": Vector2(0.24, 2.6), "tail_round": 0.15,
	"shoulder": 0.105, "crown": 1.9, "wide_at": 0.56, "under_tuck": 0.050, "lean": 2.2,
	"cab": {"base": Vector2(-0.830, 1.830), "roof": Vector2(-0.100, 0.560), "bow": Vector4(0.240, 0.120, 0.180, 0.090), "rail": [[-0.10, 1.155], [0.22, 1.180], [0.56, 1.140]], "crown": 0.065, "half": 0.520,
		"side_bulge": 0.026, "end_bulge": 0.045, "corner": 0.035, "screen": Vector4(0.930, 0.905, 0.05, 0.93), "back": Vector4(0.740, 0.760, 0.40, 0.93),
		"windows": [[Vector2(0.075, 0.080), Vector2(0.185, 0.88), Vector2(0.700, 0.88), Vector2(0.440, 0.080)], [Vector2(0.460, 0.090), Vector2(0.715, 0.86), Vector2(0.830, 0.70), Vector2(0.640, 0.20)]]},
	"arch_front": {"r": 0.372, "hub": 0.325, "flare": 0.004, "wide": 0.060}, "arch_rear": {"r": 0.400, "hub": 0.355, "flare": 0.004, "wide": 0.060},
	"front_ovals": [[0.665, 0.650, 0.098]], "lamp_at": Vector3(0.665, 0.650, -1.86),
	"front_marks": [{"key": "black", "both": true, "at": [Vector2(0.420, 0.375), Vector2(0.800, 0.400), Vector2(0.790, 0.220), Vector2(0.440, 0.200)], "round": 0.035, "slats": 2},
		{"key": "black", "at": [Vector2(-0.360, 0.330), Vector2(0.360, 0.330), Vector2(0.380, 0.200), Vector2(-0.380, 0.200)], "round": 0.030, "slats": 2},
		{"key": "drl", "both": true, "at": [Vector2(0.500, 0.425), Vector2(0.780, 0.450), Vector2(0.780, 0.436), Vector2(0.500, 0.411)], "round": 0.004}],
	"rear_marks": [{"key": "tail", "at": [Vector2(-0.760, 0.702), Vector2(0.760, 0.702), Vector2(0.760, 0.676), Vector2(-0.760, 0.676)], "round": 0.010, "rim": "black", "rim_w": 0.014},
		{"key": "black", "at": [Vector2(-0.640, 0.420), Vector2(0.640, 0.420), Vector2(0.560, 0.280), Vector2(-0.560, 0.280)], "round": 0.03, "slats": 3},
		{"key": "black", "both": true, "at": [Vector2(0.700, 0.560), Vector2(0.790, 0.560), Vector2(0.780, 0.400), Vector2(0.720, 0.400)], "round": 0.02}],
	"doors": [[Vector2(-0.500, 0.83), Vector2(-0.590, 0.55), Vector2(-0.560, 0.190), Vector2(0.450, 0.190), Vector2(0.590, 0.50), Vector2(0.610, 0.86)]],
	"lids": [[Vector2(-0.56, -0.86), Vector2(-0.50, -1.92), Vector2(0.50, -1.92), Vector2(0.56, -0.86)]],
	"handles": [Vector2(0.470, 0.730)], "handle_key": "body", "mirror": Vector2(-0.38, 0.085), "exhaust": [[-0.09, 0.300, 0.045], [0.09, 0.300, 0.045]], "wing": "gt",
	"wheel": {"spokes": 5, "pair": 0.19, "hub_w": 0.013, "rim_w": 0.016, "dish": 0.045, "width": 12.0, "color": Color(0.14, 0.14, 0.15), "metal": 0.6, "rough": 0.35, "rim_r": 0.2286, "tyre_r": 0.325, "tyre_w": 0.300, "disc_r": 0.190},
	"wheel_rear": {"tyre_r": 0.355, "tyre_w": 0.310, "width": 13.0, "dish": 0.090},
	"seat": {"x": -0.360, "eye": Vector3(-0.360, 1.000, 0.200), "floor": 0.150, "wheel_r": 0.150, "wheel_tilt": 15.0, "kind": "gt"}, "race": true, "cage": true, "number": Vector2(0.0, 0.52),
}

## Open-wheeled: its shape is in SingleBody, here is only what it shares with the others.
const SINGLE := {
	"wb": 2.600, "tf": 1.560, "tr": 1.500, "nose": -2.095, "tail": 2.255, "half_width": 0.940, "race": true, "lamp_at": Vector3(0.30, 0.35, -2.00),
	"wheel": {"spokes": 6, "pair": 0.10, "hub_w": 0.012, "rim_w": 0.013, "dish": 0.040, "width": 9.0, "color": Color(0.09, 0.09, 0.10), "metal": 0.6, "rough": 0.35, "rim_r": 0.1651, "tyre_r": 0.262, "tyre_w": 0.230, "disc_r": 0.135},
	"wheel_rear": {"tyre_r": 0.284, "tyre_w": 0.330, "width": 13.0, "dish": 0.100},
}

## Karts (KartBody): overall sizes, tracks and the race kart's wheelbase and disc are published (RR-320, RR-321).
const SR5 := {
	"kart": "hire", "wb": 1.060, "tf": 1.060, "tr": 1.120, "nose": -0.957, "tail": 0.957, "half_width": 0.666, "race": true, "lamp_at": Vector3(0.385, 0.158, -0.91), "disc_r": 0.095, "number_text": "14", "sponsor": "TARNBECK",
	"wheel": {"width": 4.5, "color": Color(0.10, 0.10, 0.11), "metal": 0.5, "rough": 0.4, "rim_r": 0.066, "tyre_r": 0.127, "tyre_w": 0.115},
	"wheel_rear": {"tyre_r": 0.1397, "tyre_w": 0.180, "width": 7.0},
}

const DMAX := {
	"kart": "race", "wb": 1.060, "tf": 1.060, "tr": 1.200, "nose": -1.000, "tail": 1.000, "half_width": 0.700, "race": true, "lamp_at": Vector3(0.385, 0.158, -0.95), "disc_r": 0.090, "number_text": "27", "sponsor": "OAKMERE",
	"wheel": {"width": 4.5, "color": Color(0.78, 0.66, 0.30), "metal": 0.6, "rough": 0.35, "rim_r": 0.066, "tyre_r": 0.127, "tyre_w": 0.117},
	"wheel_rear": {"tyre_r": 0.1397, "tyre_w": 0.180, "width": 7.0},
}
