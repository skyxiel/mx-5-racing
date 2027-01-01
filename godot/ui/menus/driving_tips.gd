class_name DrivingTips
extends MenuScreen
## How to get quicker: the basics of driving fast, in the order worth learning them. One of them also shows while a map loads.

## [heading, text]
const TIPS := [
	["Follow the line", "Start on the outside of the road, turn in, touch the inside kerb in the middle of the corner, and let the car run out to the outside again. That makes the bend as wide as it can be, so you can go faster through it."],
	["Brake in a straight line", "Do the hard braking before you turn the wheel. Press firmly at once, then ease off as the car slows. A tyre that is braking hard has little grip left for turning."],
	["Slow in, fast out", "Entering too fast costs more than it gains: you miss the inside and wait for the throttle. Give up a little speed on the way in, and be early on the throttle on the way out. You keep that speed all the way down the next straight."],
	["Ease off the brake as you turn", "When braking in a straight line feels easy, keep a little brake on as you turn in and let it go bit by bit until the middle of the corner. The weight on the front tyres helps the car to turn."],
	["Squeeze the throttle", "Push the throttle down as you straighten the wheel, not before. If the rear slides, you pushed too early or too hard. If the front runs wide, wait a moment longer."],
	["Always use a pedal", "Rolling along without throttle or brake is lost time. Stay on the throttle until the braking point, then go straight to the brake."],
	["Look ahead", "Look at the place you want to reach next: the braking point, then the inside kerb, then the way out. The car follows your eyes."],
	["Use a mark for braking", "Pick something beside the road, such as a board or the start of a kerb, and brake there every lap. Move it a little later each time until you just miss the inside, then go back one step."],
	["Smooth beats wild", "Sudden steering and pedals make the tyres slide, and sliding tyres are slow and get hot. Small, calm movements are quicker."],
	["Know what drives your car", "With rear-wheel drive, like the MX-5, be gentle with the throttle out of slow corners. With front-wheel drive, wait for the front to point the right way, then use all of it. With four-wheel drive you can go early and hard."],
	["In the wet", "Everything happens earlier: brake sooner, turn more gently and wait longer with the throttle. The driving line already allows for the wet road and your tyres."],
	["One corner at a time", "Open the lap review in the pause menu. Choose the corner with the most time to find and practise only that one. Corners that lead onto a long straight are worth the most."],
]
const LOADING := ["Esc or the wheel's pause button opens the pause menu (teleport, garage, settings). R puts the car back on the nearest road.",
	"The driving line turns red where you have to brake at the speed you have now. N switches it between the whole line, braking only and off."]


static func one() -> String:
	var k := randi() % (TIPS.size() + LOADING.size())
	return LOADING[k] if k < LOADING.size() else "%s. %s" % TIPS[k - LOADING.size()]


func build() -> void:
	var col := page("school")
	Ui.title(col, "How to get quicker", "The basics, in the order worth learning them. The driving line and the tip after each corner help with all of them; switch them in Settings > Gameplay.")
	var list := Ui.scroll(col, 420)
	list.focus_mode = Control.FOCUS_NONE
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	list.add_child(grid)
	for k in TIPS.size():
		var c := Ui.card(grid)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.focus_mode = Control.FOCUS_ALL        # so that a controller can move down the page
		c.focus_entered.connect(func() -> void: c.add_theme_stylebox_override("panel", Ui.box(Ui.PANEL_LIGHT, Ui.RADIUS_CARD, Ui.SPACE_M, Ui.ACCENT)))
		c.focus_exited.connect(func() -> void: c.add_theme_stylebox_override("panel", Ui.box(Ui.PANEL_LIGHT, Ui.RADIUS_CARD, Ui.SPACE_M, Ui.LINE)))
		var v := Ui.vbox(c, 4)
		Ui.label(v, "%d  %s" % [k + 1, TIPS[k][0]], Ui.SIZE_HEADING, Ui.TEXT)
		Ui.para(v, TIPS[k][1], Ui.SIZE_BODY, Ui.DIM).custom_minimum_size.x = 500
	_first = back_button(col)
