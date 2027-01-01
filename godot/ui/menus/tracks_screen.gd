class_name TracksScreen
extends MenuScreen
## The track builder's first page: start a new track, or go on with one that was saved.

const FACTS := {"club": "About 1.6 km. A bit of everything.", "fast": "About 3 km. Long straights, wide bends.", "hills": "About 1.8 km, up and over a hill.", "bridge": "About 2.1 km. The road crosses over itself.", "dirt": "About 900 m, part tarmac, part dirt."}
const ICONS := {"club": "flag", "fast": "bolt", "hills": "hill", "bridge": "length", "dirt": "rally"}


func build() -> void:
	_first = null
	var col := page("builder")
	Ui.title(col, "Track builder", "Draw the road; the game adds the land, barriers and scenery. Finished tracks can be driven, raced and passed on.")
	Ui.label(col, "New track, starting from", Ui.SIZE_BODY, Ui.DIM)
	var row := Ui.hbox(col, 14)
	for kind: String in MyTracks.STARTERS:
		var card := Ui.vbox(row, Ui.SPACE_XS)
		var b := Ui.icon_button(card, ICONS[kind], MyTracks.STARTERS[kind][0], func() -> void: _open(MyTracks.starter(kind)), 287)
		b.custom_minimum_size.y = 56
		Ui.label(card, FACTS[kind], Ui.SIZE_SMALL, Ui.DIM)
		if _first == null:
			_first = b
	Ui.gap(col, Ui.SPACE_S)
	var tracks := MyTracks.all()
	if tracks.is_empty():
		Ui.label(col, "Your saved tracks will be shown here.", Ui.SIZE_BODY, Ui.DIM)
		Ui.spring(col)
	else:
		Ui.label(col, "Saved tracks", Ui.SIZE_BODY, Ui.DIM)
		var grid := PlacePicker.tile_grid(col, 4)
		for id: String in tracks:
			var tile := _tile(grid, tracks[id])
			if id == TrackEditor.last or grid.get_child_count() == 1:
				_first = tile
	var foot := Ui.hbox(col, Ui.SPACE_M)
	back_button(foot)
	Ui.button(foot, "Bring in track files from Downloads", _import, 300)


func _tile(grid: Node, t: Dictionary) -> PickTile:
	var tile := PickTile.new(Vector2(362, 316), 190)
	grid.add_child(tile)
	var wrong := MyTracks.problem(t)
	if wrong == "":
		tile.picture.add_child(MapPreview.new(MyTracks.csv(t.id), "", false, true))
		var f := MyTracks.facts(t)
		tile.fact("length", "%.2f km" % (f.length / 1000.0))
		tile.fact("corner", str(f.corners))
		tile.fact("hill", "%d m" % roundi(f.range))
	else:
		tile.fact("warn", "Not finished", Ui.WARN)
	tile.words(t.name, "Came with the game. Changes are saved as your own copy." if MyTracks.shipped(t.id) else wrong)
	tile.pressed.connect(func() -> void: _open(t.duplicate(true)))
	return tile


func _open(t: Dictionary) -> void:
	Game.push_screen(TrackEditor.new(t))


func _import() -> void:
	var got := MyTracks.import_from(MyTracks.share_folder())
	Game.toast("No new track files (%s) in %s" % [MyTracks.ENDING, MyTracks.share_folder()] if got.is_empty() else "Added: " + ", ".join(got), 5.0)
	if not got.is_empty():
		on_return()
		focus_first.call_deferred()


func on_return() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	build()
