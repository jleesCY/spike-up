extends CanvasLayer
# The home page: a panel on the left with the menus, over a bot match run by main.gd. Pages: main, local, online,
# practice, profile.

signal play(mode: int)  # see main.gd set_mode(); 3 is the tutorial
signal settings_requested
signal profile_shown(on: bool)  # the profile page is up
signal gear_shown(on: bool)  # its ball and net tab is up
signal turned(by: Vector3)  # on the profile page: a drag orbits the view (x, y), the wheel zooms (z)
signal map_requested(i: int)

const Settings := preload("res://settings.gd")
const Art := preload("res://art.gd")
const Avatar := preload("res://avatar.gd")
const Hud := preload("res://hud.gd")
const Ask := preload("res://ask.gd")
const Travel := preload("res://travel.gd")
const Chooser := preload("res://chooser.gd")
const Preview := preload("res://preview.gd")
# pages as [words, hint, action]: a page name, a mode number, or a signal name
const PAGES := {
	"main": [
		["Local Play", "Set up a match against bots on this computer", "local"],
		["Online Play", "Play against other people", "online"],
		["Practice", "The tutorial, drills and freeplay", "practice"],
	],
	"local": [
		["Back", "", "main"],
		["Play", "Start the match", "play"],
	],
	"online": [
		["Back", "", "main"],
	],
	"profile": [
		["Done", "", "main"],
	],
	"practice": [
		["Tutorial", "Learn the game step by step on the training ground", 3],
		["Drills", "Drills with a coach: presets, or set up your own", 6],
		["Freeplay", "Practise alone, no score", 0],
		["Back", "", "main"],
	],
}
const TITLES := {"main": "", "local": "Local Play", "online": "Online Play", "practice": "Practice", "profile": "Profile"}

# Profile headers: name, rows, the pieces its icon shows, and the icon's view (as in preview.gd's VIEWS).
const SECTIONS := {
	"Body": [
		["You", ["player_name", "look_skin_tone"], ["skull", "eyes-round", "mouth-smile"], [0.5, 9.5, 20]],
		["Hair", ["look_hair"], ["quiff"], [0.58, 10, 30]],
		["Eyes", ["look_face"], ["eyes-big"], [0.487, 5.5, 0]],
		["Eyebrows", ["look_brows"], ["brows-thick"], [0.532, 5.5, 0]],
		["Mouth", ["look_mouth"], ["mouth-laugh"], [0.42, 3, 0]],
		["Facial hair", ["look_beard"], ["handlebar", "goatee"], [0.42, 4.5, 0]],
	],
	"Clothes": [
		["Headwear", ["look_hat"], ["cap"], [0.63, 9, 30]],
		["Eyewear", ["look_glasses"], ["sunglasses"], [0.487, 7, 0]],
		["Top", ["look_top"], ["trunk", "short", "polo"], [0.26, 13, 0]],
		["Pattern", ["look_pattern"], ["trunk"], [0.26, 6.5, 20]],
		["Bottoms", ["look_bottoms", "look_shoe_tint"], [[1, 6], [0, 7]], [0.09, 7, 20]],
		["Extras", ["look_extras"], ["headphones"], [0.57, 11, 30]],
	],
	"Gear": [["Ball and net", ["gear_ball_style", "gear_net_rim", "gear_net_cords", "gear_net_legs"], []]],
}
var pages := {}
var dragging := false  # the last press was on the picture
var tabs := {}  # profile tabs: [button, list]
var side := Control.new()
var col := VBoxContainer.new()  # the page on show, in the panel
var foot := HBoxContainer.new()  # bottom bar: profile and settings
var faces: Array = []  # headshot of each player
var seats: Array = []  # match set-up, per player: {card, face, name, skill}
var sides: Array = []  # per team: [its box, the row its players sit in]
var kind: Label  # describes a match that is not a preset
var presets: Array = []  # [team sizes, button]
var levels: Array = []  # the buttons that set every bot's level
var shade := ColorRect.new()  # black cover for fades
var place := Button.new()  # the environment, bottom right: opens the menu for it
var at_map := 0  # the current environment
# each place and its looks as [map index, label], from art.gd's MAPS plus the training grounds
var PLACES := places()
var travel := Travel.new(PLACES)
var field := Chooser.new(PLACES)  # where the match being set up is played
var logo := Logo.new()
var settings: Node  # the settings menu, which saves the profile
var sure := Ask.new("Quit the game?", "Stay", "Quit", func(): get_tree().quit())  # asked before quitting
var unsave := Ask.new("Delete this look?", "Keep", "Delete", func(): clear_it.call())
var clear_it: Callable  # deletes the chosen saved look
var kept := HBoxContainer.new()  # the saved looks
var steps: Array = []  # the undo and redo buttons
var history: Array = []  # looks and gear since the page was first opened
var now_at := 0  # position in the history
var loading := Control.new()  # covers everything until the maps are loaded
var bar := ProgressBar.new()
var filled := 0.0  # share loaded
var frame := Control.new()  # holds the logo
var played := false  # the intro runs once


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP  # blocks clicks on the match behind
	root.theme = Settings.make_theme()
	add_child(root)
	shade.color = Color.BLACK
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	place.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	place.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	place.grow_vertical = Control.GROW_DIRECTION_BEGIN
	place.offset_right = -20
	place.offset_bottom = -16
	place.custom_minimum_size = Vector2(190, 54)
	place.tooltip_text = "Choose where you play, and the time of day"
	place.pressed.connect(func(): travel.open(at_map))
	travel.chosen.connect(func(at: int): if at != at_map: map_requested.emit(at))
	root.add_child(place)
	# the panel
	side.anchor_right = 0.34
	root.resized.connect(func(): side.anchor_right = share())
	side.anchor_bottom = 1.0
	root.add_child(side)
	var back := Backdrop.new()
	back.slant = 24.0
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	side.add_child(back)
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 28
	col.offset_right = -62
	col.offset_top = 24
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 14)
	side.add_child(col)
	root.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseMotion and e.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			if dragging:
				turned.emit(Vector3(e.relative.x, e.relative.y, 0))
		elif e is InputEventMouseButton and e.pressed:
			dragging = e.position.x > side.get_rect().end.x  # on the picture, not the panel
			if dragging and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				turned.emit(Vector3(0, 0, -1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1)))
	# a plain holder: a container would reset the logo's scale
	frame.custom_minimum_size = Vector2(330, 190)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(frame)
	logo.scale = Vector2.ONE * 0.5
	logo.pivot_offset = logo.custom_minimum_size / 2
	logo.position = (frame.custom_minimum_size - logo.custom_minimum_size) / 2
	frame.add_child(logo)
	for key in PAGES:
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 12)
		page.visible = false
		col.add_child(page)
		pages[key] = page
		if TITLES[key] != "":
			var head := Settings.ribbon(TITLES[key])
			head.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			page.add_child(head)
		if key == "profile":
			page.size_flags_vertical = Control.SIZE_EXPAND_FILL
			var row := HBoxContainer.new()  # title and tabs
			row.add_theme_constant_override("separation", 8)
			page.add_child(row)
			page.get_child(0).reparent(row, false)
			row.move_child(row.get_child(-1), 0)
			var group := ButtonGroup.new()
			for tab in [["Body", "Body"], ["Clothes", "Clothes"], ["Ball & net", "Gear"]]:
				var b := Button.new()
				b.text = tab[0]
				b.toggle_mode = true
				b.button_group = group
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				b.pressed.connect(show_tab.bind(tab[1]))
				row.add_child(b)
				tabs[tab[1]] = [b, sections(page, tab[1])]
		var into: Node = page
		if key == "online":
			page.add_child(soon())
		if key == "local":
			setup_rows(page)
		if key in ["local", "profile"]:
			into = HBoxContainer.new()  # buttons side by side
			into.add_theme_constant_override("separation", 12)
			page.add_child(into)
		if key == "profile":
			page.add_child(wardrobe())
			page.move_child(into, -1)
			into.add_child(knob("Shuffle: a random look", Settings.ORANGE, 62, "random", shuffle))
			for way in ["undo", "redo"]:
				var k := -1 if way == "undo" else 1
				steps.append(knob("%s the last change" % way.capitalize(), Color(0.2, 0.27, 0.52), 62, way, func(b: Button, at: Vector2):
					var bend := range(9).map(func(i): return at + Vector2(-13 * k, 4) + Vector2(13 * k, 0) + Vector2(-12 * k, 0).rotated(k * PI * i / 8.0) * Vector2(1, 0.95))
					arrow(b, bend + [bend[-1] + Vector2(0, 7)])))
				into.add_child(steps[-1])
		for item in PAGES[key]:
			var b := Button.new()
			b.text = item[0]
			b.tooltip_text = item[1]
			b.custom_minimum_size.y = 46 if item[0] == "Back" else 54 if key == "local" else 62
			b.add_theme_font_size_override("font_size", 20 if item[0] == "Back" else 28)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.size_flags_vertical = Control.SIZE_SHRINK_END
			if item[0] in ["Play", "Done"] or item == PAGES[key][0] and key not in ["local", "online", "profile"]:  # highlighted
				b.add_theme_stylebox_override("normal", Settings.block(Settings.GREEN))
				b.size_flags_stretch_ratio = 2.0
			b.pressed.connect(go.bind(item[2]))
			into.add_child(b)
	# bottom bar
	foot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	foot.grow_vertical = Control.GROW_DIRECTION_BEGIN
	foot.offset_left = 24
	foot.offset_right = -70
	foot.offset_bottom = -14
	foot.add_theme_constant_override("separation", 12)
	side.add_child(foot)
	var me := Button.new()
	me.tooltip_text = "Profile: your name and your character"
	me.accessibility_name = "Profile"
	me.custom_minimum_size.y = 68
	me.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Settings.tinted(me, Color(0.2, 0.27, 0.52), 34)
	me.pressed.connect(go.bind("profile"))
	foot.add_child(me)
	var tag := HBoxContainer.new()
	tag.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
	tag.offset_bottom = -9
	tag.add_theme_constant_override("separation", 12)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	me.add_child(tag)
	tag.add_child(Avatar.Face.new(faces[0].get_texture(), Hud.TEAM[0], 52))
	var called := Label.new()
	called.text = Settings.data.player_name
	called.add_theme_font_override("font", Settings.font())
	called.add_theme_font_size_override("font_size", 24)
	called.add_theme_color_override("font_color", Settings.CREAM)
	tag.add_child(called)
	settings.changed.connect(func(key): if key == "player_name": called.text = Settings.data.player_name)
	foot.add_child(knob("Settings: sound, camera, display and controls", Settings.ORANGE, 60, "settings_requested", func(b: Button, at: Vector2):
		for k in 8:
			b.draw_line(at, at + Vector2.from_angle(k * TAU / 8) * 19, Settings.CREAM, 7)
		b.draw_circle(at, 13, Settings.CREAM)
		b.draw_circle(at, 6, Settings.ORANGE.darkened(0.2))))
	var quit := knob("Quit: close the game", Settings.RED, 52, "quit", func(b: Button, at: Vector2):
		for k in [-1, 1]:
			b.draw_line(at + Vector2(-9, -9 * k), at + Vector2(9, 9 * k), Settings.CREAM, 7, true))
	root.add_child(quit)
	quit.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	root.add_child(sure)
	root.add_child(unsave)
	root.add_child(travel)
	settings.changed.connect(func(key: String):
		if history and not settings.picking and (key.begins_with("look_") or key.begins_with("gear_")):
			note.call_deferred())  # after the whole change, so a random look is one step
	settings.settled.connect(note)
	# loading screen
	loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(loading)
	var night := Backdrop.new()
	night.set_anchors_preset(Control.PRESET_FULL_RECT)
	night.offset_right = 40
	loading.add_child(night)
	var mid := VBoxContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 18)
	loading.add_child(mid)
	var big := Logo.new()
	big.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mid.add_child(big)
	bar.custom_minimum_size = Vector2(520, 30)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.0005
	bar.add_theme_stylebox_override("background", Settings.box(Settings.DEEP, Settings.CREAM, 15, 0))
	bar.add_theme_stylebox_override("fill", Settings.box(Settings.ORANGE, Settings.CREAM, 15, 0))
	bar.draw.connect(func():  # the ball at the head of the bar
		var at := Vector2(bar.size.x * bar.value, bar.size.y / 2)
		bar.draw_circle(at, 20, Settings.INK)
		bar.draw_circle(at, 16, Settings.YELLOW)
		bar.draw_arc(at, 10, bar.value * 35 - 2.2, bar.value * 35 - 0.9, 8, Color(1, 1, 1, 0.8), 4))
	mid.add_child(bar)
	Settings.juice(root)
	open.call_deferred()


# A round button with a drawing in place of words.
func knob(tip: String, fill: Color, px: int, does: Variant, drawing: Callable) -> Button:
	var b := Button.new()
	b.tooltip_text = tip
	b.accessibility_name = tip
	b.custom_minimum_size = Vector2(px, px)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Settings.tinted(b, fill, px / 2)
	var ring := Settings.box(Color.TRANSPARENT, Color(0.1, 0.6, 1), px, 0)  # round focus ring
	ring.set_border_width_all(4)
	ring.set_expand_margin_all(5)
	b.add_theme_stylebox_override("focus", ring)
	b.draw.connect(func(): drawing.call(b, Vector2(b.size.x, b.size.y - 5) / 2))
	b.pressed.connect(does if does is Callable else go.bind(does))
	return b


# Two crossing arrows.
func shuffle(b: Button, at: Vector2, size := 1.0) -> void:
	for k in [-1, 1]:
		arrow(b, [Vector2(-17, 9 * k), Vector2(-8, 9 * k), Vector2(5, -9 * k), Vector2(16, -9 * k)].map(func(v): return at + v * size), size)


# The card for online play, which is not available yet.
func soon() -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Settings.block(Settings.CREAM, 0, 20, 14, 7))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	card.add_child(rows)
	var tape := Control.new()  # striped tape
	tape.custom_minimum_size.y = 18
	tape.clip_contents = true
	tape.draw.connect(func():
		tape.draw_rect(Rect2(Vector2.ZERO, tape.size), Settings.YELLOW)
		for x in range(-20, int(tape.size.x), 28):
			tape.draw_colored_polygon([Vector2(x, 18), Vector2(x + 14, 18), Vector2(x + 32, 0), Vector2(x + 18, 0)], Settings.INK))
	rows.add_child(tape)
	var versus := HBoxContainer.new()
	versus.alignment = BoxContainer.ALIGNMENT_CENTER
	versus.add_theme_constant_override("separation", 14)
	rows.add_child(versus)
	var nobody := Avatar.Face.new(null, Hud.TEAM[1], 64)
	for words in ["VS", "?", "Under construction", "Playing other people over the internet is being built. It is not ready yet."]:
		var l := Label.new()
		l.text = words
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_override("font", Settings.font(500 if words.length() > 20 else 700))
		l.add_theme_font_size_override("font_size", 18 if words.length() > 20 else 26)
		if words == "VS":
			versus.add_child(Avatar.Face.new(faces[0].get_texture(), Hud.TEAM[0], 64))
			versus.add_child(l)
			versus.add_child(nobody)
		elif words == "?":
			l.set_anchors_preset(Control.PRESET_FULL_RECT)
			l.add_theme_color_override("font_color", Settings.CREAM)
			nobody.add_child(l)
		else:
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rows.add_child(l)
	return card


# Match set-up: environment, kind, points, bot level, then the teams side by side. Saved with the settings.
func setup_rows(page: Node) -> void:
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 24)
	page.alignment = BoxContainer.ALIGNMENT_CENTER
	var view := field_view(page.get_child(0))
	page.add_child(view)
	var fit := func():  # the picture takes the height left over, up to its own shape
		var free: float = page.size.y - page.get_combined_minimum_size().y + view.custom_minimum_size.y
		view.custom_minimum_size.y = maxf(150, minf(free, field.frame.size.x * 9 / 16))
	page.resized.connect(fit)
	field.frame.resized.connect(fit)
	var rules := VBoxContainer.new()
	rules.add_theme_constant_override("separation", 7)
	page.add_child(rules)
	var line := setup_row(rules, "Match")
	kind = line.get_child(0)
	for sizes in [[1, 1], [2, 2], [1, 1, 1], [2, 2, 2]]:
		var b := setup_choice(line, "v".join(sizes), "%d teams of %d" % [sizes.size(), sizes[0]])
		b.pressed.connect(func():
			for t in sizes.size():
				settings.put("team_size_%d" % t, sizes[t])
			settings.put("match_teams", sizes.size())
			arrange())  # keeps an active preset pressed
		presets.append([sizes, b])
	for row in Settings.SPEC:
		if row[1] == "Match":
			line = settings.add_row(rules, row)
			line.get_child(0).add_theme_color_override("font_color", Settings.CREAM)
			spread(line)
	line = setup_row(rules, "Difficulty")
	for level in 3:
		var b := setup_choice(line, Settings.SKILLS[level], "Every bot plays at this level")
		b.pressed.connect(func():
			for i in Settings.bots.size():
				settings.set_bot(i, level)
			arrange())
		levels.append(b)
	var teams := HBoxContainer.new()
	teams.add_theme_constant_override("separation", 10)
	page.add_child(teams)
	for row in Settings.SPEC:
		if row[1] == "Team":
			teams.add_child(team_box(row))
	for i in 6:
		seats.append(seat(i))
		sides[0][1].add_child(seats[i].card)
	settings.changed.connect(func(key): if key == "match_teams" or key.begins_with("team_size") or key in ["bots", "player_name"]: arrange())
	arrange()


# The top of the match set-up: the page's title, and the environment's picture with its name and times of day in it.
func field_view(head: Control) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 150
	row.add_theme_constant_override("separation", 12)
	var view := Control.new()
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for part in [[field.frame, Control.PRESET_FULL_RECT, 0], [field.title, Control.PRESET_CENTER_TOP, 10], [field.times, Control.PRESET_BOTTOM_RIGHT, 12]]:
		view.add_child(part[0])
		part[0].set_anchors_and_offsets_preset(part[1], Control.PRESET_MODE_MINSIZE, part[2])
		part[0].grow_horizontal = Control.GROW_DIRECTION_BOTH if part[0] != field.times else Control.GROW_DIRECTION_BEGIN
	field.times.alignment = BoxContainer.ALIGNMENT_END
	field.times.grow_vertical = Control.GROW_DIRECTION_BEGIN
	field.title.get_child(0).add_theme_font_size_override("font_size", 22)
	for b in field.times.get_children():
		b.custom_minimum_size = Vector2(84, 34)
		compact(b)
	row.add_child(field.turner(-1, 50))
	row.add_child(view)
	row.add_child(field.turner(1, 50))
	head.reparent(view, false)  # over the picture's corner
	head.position = Vector2(-62, -4)
	return row


# A flatter button, for places with little room.
func compact(b: Button, pad := 4) -> void:
	b.add_theme_font_size_override("font_size", 16)
	for state in [["normal", Color.WHITE, 0], ["hover", Color(1, 0.88, 0.45), 0], ["pressed", Settings.ORANGE, 2], ["hover_pressed", Settings.ORANGE.lightened(0.15), 2]]:
		b.add_theme_stylebox_override(state[0], Settings.block(state[1], state[2], 11, pad, 4))


# One team's box: its name and size, and room for its players side by side.
func team_box(row: Array) -> Control:
	var box := PanelContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_stylebox_override("panel", Settings.block(Hud.TEAM[sides.size()].darkened(0.3), 0, 18, 6, 5))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 5)
	box.add_child(list)
	var head: HBoxContainer = settings.add_row(list, row)
	head.custom_minimum_size.y = 30
	head.get_child(0).add_theme_font_override("font", Settings.font())
	head.get_child(0).add_theme_font_size_override("font_size", 15)
	head.get_child(0).add_theme_color_override("font_color", Settings.CREAM)
	for b in head.get_children().slice(1):
		b.custom_minimum_size = Vector2(30, 30)
		compact(b, 3)
	var room := HBoxContainer.new()
	room.add_theme_constant_override("separation", 6)
	list.add_child(room)
	sides.append([box, room])
	return box


# Player i's card: headshot and name, and for a bot its difficulty and a button for a new look and name.
func seat(i: int) -> Dictionary:
	var out := {"card": PanelContainer.new(), "face": Avatar.Face.new(faces[i].get_texture(), Hud.TEAM[0], 46), "name": Label.new(), "skill": null}
	out.card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var paper := Settings.block(Settings.CREAM, 0, 14, 6, 4)
	paper.content_margin_left = 4
	paper.content_margin_right = 4
	out.card.add_theme_stylebox_override("panel", paper)
	out.card.custom_minimum_size.x = 80
	var list := VBoxContainer.new()
	list.alignment = BoxContainer.ALIGNMENT_CENTER
	list.add_theme_constant_override("separation", 1)
	out.card.add_child(list)
	out.face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	list.add_child(out.face)
	out.name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	out.name.clip_text = true
	out.name.add_theme_font_override("font", Settings.font())
	out.name.add_theme_font_size_override("font_size", 16)
	out.name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	list.add_child(out.name)
	if i == 0:
		var you := Label.new()
		you.text = "Player 1"
		you.custom_minimum_size.y = 28
		you.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		you.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		you.add_theme_font_size_override("font_size", 15)
		you.add_theme_color_override("font_color", Settings.ORANGE.darkened(0.15))
		list.add_child(you)
		return out
	out.skill = OptionButton.new()
	for level in 3:
		out.skill.add_item(Settings.SKILLS[level])
	out.skill.tooltip_text = "How well this bot plays"
	out.skill.accessibility_name = "Bot %d: difficulty" % i
	out.skill.fit_to_longest_item = false
	out.skill.custom_minimum_size = Vector2(72, 28)
	out.skill.add_theme_constant_override("arrow_margin", 3)
	out.skill.add_theme_constant_override("h_separation", 2)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:  # narrow enough for six players in a row
		var tag := Settings.block(Color(1, 0.88, 0.45) if state == "hover" else Color.WHITE, 0, 10, 3, 3)
		tag.content_margin_left = 4
		tag.content_margin_right = 4
		out.skill.add_theme_stylebox_override(state, tag)
	out.skill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	out.skill.add_theme_font_size_override("font_size", 14)
	out.skill.item_selected.connect(func(level: int): settings.set_bot(i - 1, level))
	list.add_child(out.skill)
	var dice := knob("Bot %d: a new look and a new name" % i, Settings.ORANGE, 26, settings.set_bot.bind(i - 1), shuffle.bind(0.4))
	dice.size_flags_horizontal = Control.SIZE_SHRINK_END
	dice.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	out.card.add_child(dice)
	return out


# A set-up row with its name on the left.
func setup_row(page: Node, words: String) -> HBoxContainer:
	var line := HBoxContainer.new()
	page.add_child(line)
	var label := Label.new()
	label.text = words
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color", Settings.CREAM)
	line.add_child(label)
	spread(line)
	return line


# Lines the buttons of a row up with those of the other rows, all one size.
func spread(line: HBoxContainer) -> void:
	line.custom_minimum_size.y = 36
	line.get_child(0).size_flags_horizontal = Control.SIZE_FILL
	line.get_child(0).custom_minimum_size.x = 140
	for b in line.get_children().slice(1):
		b.custom_minimum_size = Vector2(100, 36)
		compact(b)


func setup_choice(line: Node, words: String, tip: String) -> Button:
	var b := Button.new()
	b.text = words
	b.tooltip_text = tip
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(100, 36)
	compact(b)
	line.add_child(b)
	return b


# Shows the current match set-up: matching preset and level, then each team and its players.
func arrange() -> void:
	var now := Settings.match_sizes()
	var seating := Settings.seating(now)
	kind.text = "Match"
	for p in presets:
		p[1].set_pressed_no_signal(p[0] == now)
	if not presets.any(func(p): return p[0] == now):
		kind.text = "Match: " + "v".join(now)
	var skills := range(1, seating.size()).map(func(i): return Settings.bots[i - 1].skill)
	for level in 3:
		levels[level].set_pressed_no_signal(skills.all(func(s): return s == level))
	for t in 3:
		sides[t][0].visible = t < Settings.data.match_teams
	for i in 6:
		var it: Dictionary = seats[i]
		it.card.visible = i < seating.size()
		it.name.text = Settings.data.player_name if i == 0 else Settings.bots[i - 1].name
		if it.skill:
			it.skill.select(Settings.bots[i - 1].skill)
		if it.card.visible:
			it.card.reparent(sides[seating[i]][1], false)
			it.face.colour = Hud.TEAM[seating[i]]


# Play: shows the loading screen, then starts the match.
func load_match() -> void:
	loading.visible = true
	loading.modulate.a = 1.0
	bar.value = 0.0
	filled = 1.0
	while bar.value < 0.999:
		await get_tree().process_frame
	loading.visible = false
	shut()
	play.emit(7)  # the match as set up


func go(what: Variant) -> void:
	if what is int:
		shut()
		play.emit(what)
	elif what is String and what == "play":
		if not loading.visible:
			load_match()
	elif what is String and what == "quit":
		sure.show()
	elif what is String and what == "random":
		var look := Settings.random_look()
		if tabs.Gear[1].visible:
			look = {}
			for row in Settings.SPEC:
				if row[1] == "Gear":
					look[row[0]] = Settings.random_colour(row) if row[4] is String else row[4].keys().pick_random()
		settings.put_all(look)
	elif what is String and what in ["undo", "redo"]:
		now_at = clampi(now_at + (1 if what == "redo" else -1), 0, history.size() - 1)
		settings.put_all(history[now_at])
		show_steps()
	elif what is String and pages.has(what):
		profile_shown.emit(what == "profile")
		if what == "profile":
			show_tab("Body")
			note()  # the first undo step
		if what == "local":
			field.begin(at_map)  # every match starts out at the default
		frame.visible = what not in ["profile", "local"]  # these pages need the logo's room
		foot.visible = frame.visible
		col.offset_bottom = -84 if foot.visible else -20
		for key in pages:
			pages[key].visible = key == what
		create_tween().set_ignore_time_scale().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(side, "anchor_right", share(), 0.35)
		place.visible = what not in ["profile", "local"]  # these pages have no use for it
		for c in pages[what].get_children():
			Settings.pop(c, 0.04 * c.get_index(), 0.8)
		var all: Array = pages[what].find_children("*", "Button", true, false)
		all[-1 if what == "local" else 0].grab_focus.call_deferred()  # focus starts on Play in the set-up
	else:
		emit_signal(what)


# How much of the screen's width the panel takes for the page on show. A wide screen counts as 16:9.
func share() -> float:
	var screen := side.get_parent_area_size()
	var wide := minf(screen.x, screen.y * 16 / 9)
	var px := wide * (0.5 if pages.profile.visible else 0.34)
	if pages.local.visible:  # as wide as three teams of two need, whatever the match
		var card: float = seats.map(func(s): return s.card.get_combined_minimum_size().x).max()
		var team: PanelContainer = sides[0][0]
		var each: float = card * 2 + sides[0][1].get_theme_constant("separation") + team.get_theme_stylebox("panel").get_minimum_size().x
		px = maxf(px, each * 3 + team.get_parent().get_theme_constant("separation") * 2 + col.offset_left - col.offset_right)
	return px / screen.x


static func places() -> Array:
	var out := []
	for i in Art.MAPS.size():
		var words: PackedStringArray = Art.MAPS[i].name.split(" · ")
		if out.is_empty() or out[-1][0] != words[0]:
			out.append([words[0], []])
		out[-1][1].append([i, words[1] if words.size() > 1 else "Indoors"])
	out.insert(out.size() - 1, ["Training", [[-1, "Light"], [-2, "Dark"]]])  # before the Gym
	return out


# The environment has changed: fades through black and updates the picker.
func blink(at := 0) -> void:
	at_map = at
	for spot in PLACES:
		for look in spot[1]:
			if look[0] == at:
				place.text = spot[0] if spot[1].size() == 1 else "%s · %s" % [spot[0], look[1]]
				place.accessibility_name = "Environment: " + place.text
	field.begin(at)
	shade.color.a = 1.0
	create_tween().set_ignore_time_scale().tween_property(shade, "color:a", 0.0, 0.7)


# Shows a profile tab: "Body", "Clothes" or "Gear".
func show_tab(what: String) -> void:
	for key in tabs:
		tabs[key][0].set_pressed_no_signal(key == what)
		tabs[key][1].visible = key == what
	tabs[what][0].grab_focus.call_deferred()
	kept.visible = what != "Gear"
	gear_shown.emit(what == "Gear")


# Adds the current look and gear to the undo history if they changed.
func note() -> void:
	var now := Settings.look_now()
	for row in Settings.SPEC:
		if row[1] == "Gear":
			now[row[0]] = Settings.data[row[0]]
	if history.is_empty() or history[now_at] != now:
		history.resize(mini(now_at + 1, history.size()))  # a new change drops the redo steps
		history.append(now)
		now_at = history.size() - 1
	show_steps()


func show_steps() -> void:
	steps[0].disabled = now_at <= 0
	steps[1].disabled = now_at >= history.size() - 1


# A line through points with an arrow head.
static func arrow(b: Button, points: Array, size := 1.0) -> void:
	var tip: Vector2 = points[-1]
	var way: Vector2 = (tip - points[-2]).normalized()
	var shade := Color(Settings.CREAM, 0.35 if b.disabled else 1.0)
	b.draw_polyline(PackedVector2Array(points), shade, 5 * size, true)
	b.draw_colored_polygon(PackedVector2Array([tip + way * 8 * size, tip + way.orthogonal() * 8 * size, tip - way.orthogonal() * 8 * size]), shade)


# The saved looks: empty slots save the current look, full ones wear theirs, the cross deletes.
func wardrobe() -> Control:
	kept.add_theme_constant_override("separation", 8)
	for i in Settings.looks.size():
		var b := tile("", "", Vector2(50, 81))  # as tall as the "+" needs, so filling the slots does not shrink the row
		b.toggle_mode = false
		var picture := Preview.new(b, "", null, [], [0.44, 17, 20])
		b.add_child(picture)
		var cross := Button.new()
		cross.tooltip_text = "Delete this saved look"
		cross.accessibility_name = cross.tooltip_text
		cross.custom_minimum_size = Vector2(22, 22)
		Settings.tinted(cross, Settings.RED, 11)
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var small: StyleBoxFlat = Settings.box(Settings.RED, Settings.CREAM, 11, 0)
			small.set_border_width_all(2)
			cross.add_theme_stylebox_override(state, small)
		cross.draw.connect(func():
			for k in [-1, 1]:
				cross.draw_line(Vector2(7.5, 11 - 3.5 * k), Vector2(14.5, 11 + 3.5 * k), Settings.CREAM, 2.5, true))
		cross.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, -4)
		b.add_child(cross)
		var show_it := func():
			var full: bool = not Settings.looks[i].is_empty()
			b.text = "" if full else "+"
			b.icon = picture.get_texture() if full else null
			b.tooltip_text = "Wear saved look %d" % (i + 1) if full else "Save the look you have now here"
			b.accessibility_name = b.tooltip_text
			picture.outfit = Settings.looks[i]
			picture.stale = full
			cross.visible = full
		b.add_theme_font_size_override("font_size", 28)
		b.pressed.connect(func():
			if Settings.looks[i].is_empty():
				Settings.looks[i] = Settings.look_now()
				Settings.save()
				show_it.call()
			else:
				settings.put_all(Settings.looks[i]))
		cross.pressed.connect(func():
			clear_it = func():
				Settings.looks[i] = {}
				Settings.save()
				show_it.call()
			unsave.show())
		show_it.call()
		kept.add_child(b)
	return kept


# A tab's headers with icons, and the contents of the chosen one.
func sections(page: Node, tab: String) -> Control:
	var all := VBoxContainer.new()
	all.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_theme_constant_override("separation", 12)
	page.add_child(all)
	var heads := GridContainer.new()
	heads.columns = 6
	heads.visible = SECTIONS[tab].size() > 1
	all.add_child(heads)
	var group := ButtonGroup.new()
	for part in SECTIONS[tab]:
		var inside := section(part[1])
		all.add_child(inside)
		var b := tile(part[0], part[0], Vector2(80, 66))
		b.button_group = group
		b.toggled.connect(func(on: bool): inside.visible = on)
		heads.add_child(b)
		if part[2]:
			b.add_child(Preview.new(b, part[1][-1] if part[0] == "You" else part[1][0], null, part[2], part[3]))
			b.icon = b.get_child(-1).get_texture()
		inside.visible = false
	heads.get_child(0).button_pressed = true
	return all


# A button that is mostly a picture, with its name underneath.
func tile(words: String, tip: String, least: Vector2) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.text = words
	b.tooltip_text = tip
	b.accessibility_name = tip
	b.custom_minimum_size = least
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_constant_override("h_separation", 0)
	b.add_theme_stylebox_override("normal", Settings.block(Color(0.8, 0.86, 0.97), 0, 12, 4))
	b.add_theme_stylebox_override("hover", Settings.block(Color(1, 0.88, 0.45), 0, 12, 4))
	for state in ["pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, Settings.block(Settings.ORANGE, 0, 12, 4))
	return b


# A header's contents: a scrolling list of options, with the colours pinned below.
func section(keys: Array) -> Control:
	var inside := Control.new()  # lays out its two halves itself
	inside.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var halves := []
	for content in [GridContainer.new(), VBoxContainer.new()]:
		var roll := ScrollContainer.new()
		roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		roll.add_child(content)
		inside.add_child(roll)
		halves.append(content)
	var pictures: GridContainer = halves[0]
	var below: VBoxContainer = halves[1]
	pictures.columns = 5
	for way in ["h_separation", "v_separation"]:
		pictures.add_theme_constant_override(way, 8)
	below.add_theme_constant_override("separation", 6)
	var arrange_halves := func():
		var low := minf(below.get_combined_minimum_size().y, inside.size.y - 112 if below.get_child_count() < 8 else below.get_child(0).get_combined_minimum_size().y * 3 + 12)  # a long list shows three rows and scrolls
		pictures.get_parent().size = Vector2(inside.size.x, inside.size.y - low - 12)
		below.get_parent().position.y = inside.size.y - low
		below.get_parent().size = Vector2(inside.size.x, low)
	for c in [inside, pictures, below]:
		c.resized.connect(arrange_halves)
		c.minimum_size_changed.connect(arrange_halves)
	for row in Settings.SPEC:
		var of: Array = row[7] if row.size() > 7 else []
		if not (row[0] in keys or of and of[0] in keys):
			continue
		if row[4] is Dictionary:
			if row[3] is Array:
				option(pictures, row, null, "None")
			for v in row[4]:
				option(pictures, row, v, row[4][v])
		elif row[0] == "look_skin_tone":  # skin: a head in each preset colour
			for c in row[6].slice(1):  # the first is the empty one
				option(pictures, row, "#" + c.to_html(false), "")
		if row[4] is Dictionary:
			continue
		var cell := HBoxContainer.new()  # name, then a button filling the row
		cell.add_theme_constant_override("separation", 12)
		cell.add_child(heading(row[2]))
		var pick: Control = name_box(row) if row[4] == null else colour_picker(row)
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_child(pick)
		below.add_child(cell)
		if of and row[4] == null:  # only shown with a matching top
			var matters := func(): cell.visible = Settings.data[of[0]] in of.slice(1)
			matters.call()
			settings.changed.connect(func(key): if key == of[0]: matters.call())
		if row[0].begins_with("look_extra_"):  # worn extras come first
			var n: int = of[1]
			var rank := func(): if n in Settings.data.look_extras: below.move_child(cell, 0)
			rank.call()
			settings.changed.connect(func(key): if key == "look_extras": rank.call())
	var widest := 0.0
	for cell in below.get_children():
		widest = maxf(widest, cell.get_child(0).get_theme_font("font").get_string_size(cell.get_child(0).text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x)
	for cell in below.get_children():
		cell.get_child(0).custom_minimum_size.x = ceilf(widest)  # lines the buttons up
	return inside


# One option as a picture. Rows that allow several toggle each one.
func option(into: Node, row: Array, v: Variant, words: String) -> void:
	var b := tile(words, "%s: %s" % [row[2], words if words else v], Vector2(90, 104))
	into.add_child(b)
	var several: bool = row[3] is Array
	var show_it := func(): b.set_pressed_no_signal(Settings.data[row[0]].is_empty() if v == null else v in Settings.data[row[0]] if several else v == Settings.data[row[0]])
	show_it.call()
	b.pressed.connect(func():
		var now: Variant = v
		if v == null:
			now = []
		elif several:
			now = Settings.data[row[0]].filter(func(k): return k != v)
			if b.button_pressed:
				now.append(v)
		settings.set_value(row, now)
		show_it.call())  # a chosen option stays pressed
	var picture := Preview.new(b, row[0], v)
	b.add_child(picture)
	b.icon = picture.get_texture()
	settings.changed.connect(func(key: String):
		picture.stale = picture.stale or key.begins_with(row[0].get_slice("_", 0))
		if key == row[0]:
			show_it.call())


func name_box(row: Array) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = Settings.data[row[0]]
	edit.max_length = row[6][1] if row.size() > 6 else 12
	edit.select_all_on_focus = true  # typing replaces the text
	edit.tooltip_text = row[5]
	edit.accessibility_name = row[2]
	edit.custom_minimum_size.x = 60 if row.size() > 6 else 180
	for state in ["normal", "focus"]:
		edit.add_theme_stylebox_override(state, Settings.box(Color.WHITE, Settings.ORANGE if state == "focus" else Settings.INK, 10, 6))
	edit.add_theme_color_override("font_color", Settings.INK)
	edit.text_changed.connect(func(t: String):
		if Settings.typed(row, t) != t:
			edit.text = Settings.typed(row, t)
			edit.caret_column = edit.text.length()
		settings.set_value(row, t))
	settings.changed.connect(func(key): if key == row[0] and not edit.has_focus(): edit.text = Settings.data[key])  # changed by undo or a saved look
	return edit


func heading(words: String) -> Label:
	var head := Label.new()
	head.text = words
	head.add_theme_font_size_override("font_size", 17)
	head.add_theme_color_override("font_color", Settings.CREAM)
	return head


# A colour button, with an "automatic" button where the row has one.
func colour_picker(row: Array) -> HBoxContainer:
	var both := HBoxContainer.new()
	both.add_theme_constant_override("separation", 6)
	var auto := Button.new()
	if row[4] != "":
		auto.text = row[4]
		auto.toggle_mode = true
		auto.tooltip_text = "%s: %s" % [row[2], {"Team": "your team's colour", "Hair": "the same as your hair", "Darker": "a darker shade of the ball"}[row[4]]]
		auto.add_theme_font_size_override("font_size", 15)
		auto.custom_minimum_size.y = 36
		auto.pressed.connect(func(): settings.set_value(row, "" if auto.button_pressed else "#" + automatic(row).to_html(false)))
	var b: ColorPickerButton = settings.colour_button(row, func(): return Settings.colour(row[0], automatic(row)), Settings.CREAM)
	b.custom_minimum_size.y = 36
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	both.add_child(b)
	if auto.text:
		both.add_child(auto)
	else:
		auto.free()
		return both
	var show_it := func(): auto.set_pressed_no_signal(Settings.data[row[0]] == "")
	show_it.call()
	settings.changed.connect(func(key): if key == row[0]: show_it.call())
	return both


static func automatic(row: Array) -> Color:
	match row[4]:
		"Hair":
			return Color(Settings.data.look_hair_tint)
		"Darker":
			return Color(Settings.data.gear_ball_colour).darkened(0.25)
	return Hud.TEAM[0]


# Called as each thing is loaded.
func load_step(share: float) -> void:
	filled = share


# Moves the bar smoothly toward the share loaded.
func _process(dt: float) -> void:
	if loading.visible:
		bar.value = move_toward(bar.value, filled, minf(dt / Engine.time_scale, 1.0 / 30) * 1.2)


func open() -> void:
	visible = true
	go("main")


# Hides the loading screen and plays the intro once.
func intro() -> void:
	create_tween().set_ignore_time_scale().tween_property(loading, "modulate:a", 0.0, 0.5).finished.connect(loading.hide)
	if played or not is_inside_tree():
		return
	# fade up from black, slide the panel in, pop the logo and buttons
	played = true
	shade.color.a = 1.0
	logo.scale = Vector2.ZERO
	var t := create_tween().set_parallel().set_ignore_time_scale()  # ignores the slow motion
	t.tween_property(shade, "color:a", 0.0, 1.6).set_delay(0.3)
	t.tween_property(side, "position:x", 0.0, 0.7).from(-600.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(logo, "scale", Vector2.ONE * 0.5, 0.6).set_delay(0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for b in pages["main"].get_children():
		Settings.pop(b, 0.9 + 0.09 * b.get_index())
	Settings.pop(place, 1.5)


func shut() -> void:
	visible = false


# The logo: the net at an angle, the ball leaving it, and the name in front.
class Logo extends Control:
	const INK := Settings.INK
	const YELLOW := Color(1, 0.85, 0.1)
	const PX := 118
	var font := Settings.font()
	var letters := "SPIKE UP!".split("")
	var steps := PackedFloat32Array([0.0])  # start of each letter, total width last

	func _init() -> void:
		custom_minimum_size = Vector2(760, 330)
		for l in letters:
			steps.append(steps[-1] + font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, PX).x)

	func _process(_dt: float) -> void:
		queue_redraw()  # animates the ball

	func _draw() -> void:
		var mid := size / 2 + Vector2(0, -30)
		# legs, rim and mesh, as a squashed circle
		for x in [-150, -55, 55, 150]:
			draw_line(mid + Vector2(x, 20), mid + Vector2(x * 1.08, 78), INK, 16)
			draw_line(mid + Vector2(x, 20), mid + Vector2(x * 1.08, 74), YELLOW, 7)
		draw_set_transform(mid, 0, Vector2(1, 0.42))
		draw_circle(Vector2.ZERO, 196, INK)
		draw_circle(Vector2.ZERO, 184, YELLOW)
		draw_circle(Vector2.ZERO, 156, INK)
		draw_circle(Vector2.ZERO, 148, Color(0.2, 0.22, 0.3))
		for i in range(-5, 6):
			var x := i * 27.0
			var h := sqrt(148.0 * 148.0 - x * x)
			draw_line(Vector2(x, -h), Vector2(x, h), Color(1, 1, 1, 0.13), 2)
			draw_line(Vector2(-h, x), Vector2(h, x), Color(1, 1, 1, 0.13), 3)
		draw_set_transform(Vector2.ZERO)
		# the ball and its trail
		var t := Time.get_ticks_msec() / 1000.0
		var ball := mid + Vector2(190, -118 + sin(t * 2.5) * 8)
		for i in 5:
			var p := (mid + Vector2(40, -6)).lerp(ball, 0.25 + i * 0.15)
			draw_circle(p, 9 + i * 4, Color(1, 1, 1, 0.25 + i * 0.08))
		draw_circle(ball, 50, INK)
		draw_circle(ball, 41, Color(1, 0.95, 0.3))
		draw_arc(ball, 27, -2.2, -0.9, 12, Color(1, 1, 1, 0.8), 6)
		# letters on a wave, in three passes so that outlines stay behind
		var left := (size.x - steps[-1]) / 2
		draw_set_transform(Vector2(0, 14), -0.035)
		for layer in 3:
			for i in letters.size():
				var at := Vector2(left + steps[i], mid.y + 132 + sin(t * 3.0 - i * 0.7) * 5)
				if layer == 2:
					draw_string(font, at, letters[i], HORIZONTAL_ALIGNMENT_LEFT, -1, PX, Settings.CREAM)
				else:
					draw_string_outline(font, at + Vector2(0, 9 - 9 * layer), letters[i], HORIZONTAL_ALIGNMENT_LEFT, -1, PX, 30, INK)
		draw_set_transform(Vector2.ZERO)


# The dotted navy background; as the side panel its edge is slanted and striped.
class Backdrop extends Control:
	var slant := 0.0

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 60 or h < 1:
			return
		for band in [[0.0, Settings.YELLOW], [10.0, Settings.ORANGE], [22.0, Color(0.09, 0.14, 0.32, 0.96)]]:
			var x: float = w - band[0]
			draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(x, 0), Vector2(x - slant, h), Vector2(0, h)]), band[1])
		for row in ceili(h / 40) + 1:
			for i in ceili(w / 40) + 1:
				var at := Vector2(i * 40 + (row % 2) * 20, row * 40)
				if at.x < w - 34 - slant * at.y / h:
					draw_circle(at, 5, Color(1, 1, 1, 0.05))
