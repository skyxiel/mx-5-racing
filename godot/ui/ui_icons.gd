class_name UiIcons
extends RefCounted
## The menu icons: our own line drawings on a 24 x 24 grid, white, so a control can tint them.
## Made into textures once, when first asked for.

const STROKE := 2.0
const SHAPES := {
	"home": "<path d='M3 11 12 4l9 7M6 9.5V20h12V9.5'/>",
	"wheel": "<circle cx='12' cy='12' r='9'/><circle cx='12' cy='12' r='2.5'/><path d='M3.4 10.5h6.3M14.3 10.5h6.3M12 14.5V21'/>",
	"watch": "<circle cx='12' cy='13.5' r='7.5'/><path d='M12 13.5V9.5M9.5 3h5M12 3v3M18 6.5l1.5 1.5'/>",
	"flag": "<path d='M5 21V4M5 4h14v10H5M12 4v10M5 9h14'/>",
	"rally": "<path d='M3 20 9 8l4 6 3-5 5 11zM9 8V3l4 1.7L9 6.4'/>",
	"drift": "<path d='M4 20c0-6 3-9 8-9s8-2 8-7M9 21c0-4 2-6 5-6M16 4h4v4'/>",
	"trophy": "<path d='M7 4h10v6a5 5 0 0 1-10 0zM7 6H3.5c0 3 1.2 4.5 3.8 5M17 6h3.500c0 3-1.2 4.5-3.8 5M12 15v4M8 20h8'/>",
	"car": "<path d='M3 16v-3l3-1.500L8.5 7.500H15l3.5 4 2.5 1v3.500zM3 16h18'/><circle cx='7.5' cy='17' r='2'/><circle cx='16.5' cy='17' r='2'/>",
	"wrench": "<path d='M20 7.500a5 5 0 0 1-6.7 4.700L7 18.500a2 2 0 0 1-2.9-2.900l6.4-6.300A5 5 0 0 1 16.5 4l-2.7 2.9 2.7 2.700z'/>",
	"sliders": "<path d='M5 4v7M5 15v5M12 4v3M12 11v9M19 4v9M19 17v3M3 13h4M10 9h4M17 15h4'/>",
	"podium": "<path d='M9 20V9h6v11M3 20v-7h6M21 20v-4h-6M3 20h18M12 6V3.500'/>",
	"list": "<path d='M8 6h12M8 12h12M8 18h12M4 6h.010M4 12h.010M4 18h.01'/>",
	"gear": "<circle cx='12' cy='12' r='3'/><path d='M12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.600l2.1 2.100M16.3 16.300l2.1 2.100M5.6 18.400l2.1-2.100M16.3 7.700l2.1-2.1'/><circle cx='12' cy='12' r='6.5'/>",
	"info": "<circle cx='12' cy='12' r='9'/><path d='M12 11v5.500M12 7.500v.01'/>",
	"power": "<path d='M12 3v8M7 6.300a8 8 0 1 0 10 0'/>",
	"person": "<circle cx='12' cy='7' r='3.5'/><path d='M5 21c0-5 3-7.5 7-7.500s7 2.500 7 7.5'/>",
	"length": "<path d='M3 12h18M6 9l-3 3 3 3M18 9l3 3-3 3'/>",
	"hill": "<path d='M2.5 19 9 8l4.5 7L17 10l4.5 9z'/>",
	"corner": "<path d='M6 20v-7a5 5 0 0 1 5-5h8M15 4l4 4-4 4'/>",
	"kart": "<circle cx='6' cy='17' r='2.5'/><circle cx='18' cy='17' r='2.5'/><path d='M8.500 17h7M2 14l3-3h5l2 2h5l1-5M14 9l-3 1.500'/><circle cx='15.500' cy='5.500' r='1.800'/>",
	"tyre": "<circle cx='12' cy='12' r='9'/><circle cx='12' cy='12' r='5'/><path d='M12 7v3M12 14v3M7 12h3M14 12h3'/>",
	"disc": "<circle cx='12' cy='12' r='8.500'/><circle cx='12' cy='12' r='2.500'/><path d='M17 5.500a9 9 0 0 1 3.500 5M19 3.500A12 12 0 0 1 22.500 10'/>",
	"spring": "<path d='M7 3h10M7 21h10M8 6l8 2-8 3 8 2-8 3 8 2'/>",
	"wing": "<path d='M3 8c6-3 12-3 18-1M3 8v3c6-3 12-3 18-1V7M8 10v8M16 9.500v8.500M5 19h14'/>",
	"bolt": "<path d='M13 3 5 14h6l-1 7 8-11h-6z'/>",
	"weight": "<path d='M5 20 7 9h10l2 11z'/><circle cx='12' cy='6' r='2.5'/>",
	"temp": "<path d='M10 14V5a2 2 0 0 1 4 0v9a4 4 0 1 1-4 0zM12 9v7'/>",
	"drop": "<path d='M12 3.500c4 5 6 7.5 6 10.500a6 6 0 0 1-12 0c0-3 2-5.5 6-10.500z'/>",
	"cloud": "<path d='M7 19a4 4 0 0 1-.5-8A5.5 5.5 0 0 1 17 9.500a4.700 4.700 0 0 1 0 9.500z'/>",
	"sun": "<circle cx='12' cy='12' r='4'/><path d='M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6 7 7M17 17l1.4 1.400M5.6 18.4 7 17M17 7l1.4-1.4'/>",
	"pencil": "<path d='M4 20l1-4.500L16.500 4l3.500 3.500L8.500 19zM14 6.500l3.500 3.500'/>",
	"check": "<path d='M4.5 12.5 10 18 19.5 6.5'/>",
	"warn": "<path d='M12 4 2.5 20h19zM12 10v5M12 17.500v.01'/>",
	"left": "<path d='M15 5l-7 7 7 7'/>",
	"right": "<path d='M9 5l7 7-7 7'/>",
	"undo": "<path d='M4 9h10a5.5 5.5 0 0 1 0 11H8M8 5 4 9l4 4'/>",
	"save": "<path d='M4 4h13l3 3v13H4zM8 4v5h7V4M8 20v-6h8v6'/>",
	"people": "<circle cx='9' cy='8' r='3.5'/><path d='M2.5 20a6.5 6.5 0 0 1 13 0M16 5a3.5 3.5 0 0 1 0 6.500M18 14.500a6.5 6.5 0 0 1 3.5 5.5'/>",
	"bug": "<path d='M8 9h8v6a4 4 0 0 1-8 0zM9 9a3 3 0 0 1 6 0M12 12v7M4 13h4M16 13h4M5 7l3 3M19 7l-3 3M5 20l3-3M19 20l-3-3'/>",
}

static var _made := {}


static func tex(name: String, px := 24) -> Texture2D:
	var key := "%s/%d" % [name, px]
	if not _made.has(key):
		var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24'><g fill='none' stroke='#fff' stroke-width='%s' stroke-linecap='round' stroke-linejoin='round'>%s</g></svg>" % [STROKE, SHAPES.get(name, SHAPES.info)]
		var img := Image.new()
		if img.load_svg_from_string(svg, px / 24.0) != OK:
			push_error("icon " + name)
			return null
		_made[key] = ImageTexture.create_from_image(img)
	return _made[key]


## An icon on its own, tinted.
static func add(parent: Node, name: String, color := Ui.TEXT, px := 24) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex(name, px)
	r.modulate = color
	r.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	r.custom_minimum_size = Vector2(px, px)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r
