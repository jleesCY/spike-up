extends CanvasLayer
# On-screen display during play: score card, point summary, status line and controls reminder.

const Settings := preload("res://settings.gd")
const Lesson := preload("res://lesson.gd")
const Avatar := preload("res://avatar.gd")
const INK := Settings.INK
const PAPER := Color(1, 0.97, 0.88, 0.93)
const TEAM := [Color(0.2, 0.55, 0.9), Color(0.9, 0.3, 0.25), Color(0.25, 0.72, 0.35)]
const CAMERAS := ["Player", "Ball", "Net"]
const KEYS := [
	["{up} {left} {down} {right}", "Move"],
	["{sprint} · {jump} · {dive}", "Sprint · Jump · Dive"],
	["Hold {hit}", "Spike · drag for spin"],
	["{redirect} + {hit} at the net", "Flick · drag to steer"],
	["Hold {bump}", "Bump to the cursor · serve toss"],
	["{restart}", "Ball to hand · hold: back to the start"],
	["{camera}", "Camera view"],
	["Hold middle mouse + drag", "Look around yourself"],
	["{zoom} · {pan} · {tilt} + scroll", "Camera zoom · swing · angle"],
	["Esc", "Menu"],
]

var game: Node
var card: PanelContainer  # the score card
var teams: Array = []  # per team, a box with its score and headshots
var scores: Array = []
var heads: Array = []  # per team, the headshots of its one or two players
var sub := Label.new()
var chips: Array = []
var recall_hint: Array = []  # the hint shown only in freeplay: its key and words
var colon: Label  # between two scores
var mid := CenterContainer.new()  # holds the point card
var lesson := Label.new()  # the training drill's name and tally
var lesson_box: Control
var tutor := Lesson.new()  # the tutorial's cards
var summary: Control
var title := Label.new()
var detail := Label.new()
var keys: Control
var corner := Label.new()
var fade: Tween


func _ready() -> void:
	var bars := Bars.new()
	bars.g = game
	add_child(bars)
	layer = 0
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_top = 8
	top.add_theme_constant_override("separation", 6)
	add_child(top)
	card = panel(top, 20, 5)
	card.add_theme_stylebox_override("panel", dark(20, 5))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", -1)
	card.add_child(rows)
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 10)
	rows.add_child(line)
	for t in 3:
		scores.append(text(Label.new(), 42, Settings.CREAM))
		scores[t].custom_minimum_size.x = 54
		scores[t].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		scores[t].size_flags_vertical = Control.SIZE_SHRINK_CENTER
		scores[t].size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		scores[t].add_theme_stylebox_override("normal", Settings.block(TEAM[t], 0, 10, 2, 4))
		heads.append(HBoxContainer.new())
		heads[t].alignment = BoxContainer.ALIGNMENT_CENTER
		heads[t].custom_minimum_size.y = 54  # room for the server's larger headshot
		for k in 2:
			heads[t].add_child(Avatar.Face.new(null, TEAM[t], 40))
		teams.append(BoxContainer.new())
		teams[t].add_child(scores[t])
		teams[t].add_child(heads[t])
		line.add_child(teams[t])
	colon = text(Label.new(), 30, Settings.ORANGE, ":")
	line.add_child(colon)
	line.move_child(colon, 1)
	rows.add_child(text(sub, 15, Color(Settings.CREAM, 0.75)))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var low := CenterContainer.new()  # bottom centre
	low.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	low.grow_vertical = Control.GROW_DIRECTION_BEGIN
	low.offset_bottom = -52  # above the map label
	low.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(low)
	lesson_box = panel(low, 16, 10)
	lesson_box.add_theme_stylebox_override("panel", dark(18, 10))
	lesson_box.add_child(text(lesson, 21, Settings.CREAM))
	lesson.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lesson.custom_minimum_size.x = 660
	lesson.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tutor.game = game
	add_child(tutor)
	# point summary
	mid.set_anchors_preset(Control.PRESET_TOP_WIDE)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mid)
	summary = panel(mid, 22, 10)
	summary.add_theme_stylebox_override("panel", dark(22, 10))
	var lines := VBoxContainer.new()
	summary.add_child(lines)
	lines.add_theme_constant_override("separation", -2)
	for l in [text(title, 32, Settings.CREAM), text(detail, 17, Settings.ORANGE.lightened(0.35))]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lines.add_child(l)
	summary.modulate.a = 0.0
	# controls reminder
	keys = panel(self, 16, 12)
	keys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	keys.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	keys.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 5)
	keys.add_child(grid)
	for k in KEYS:
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", Settings.block(INK, 0, 7, 4, 3))
		chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		chips.append(text(Label.new(), 14, Color.WHITE))
		chip.add_child(chips[-1])
		grid.add_child(chip)
		grid.add_child(text(Label.new(), 15, INK, k[1]))
		if k[0] == "{restart}":
			recall_hint = [chip, grid.get_child(-1)]
	show_keys()
	# map and camera, bottom left
	var tag := panel(self, 12, 5)
	tag.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 14)
	tag.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tag.add_child(text(corner, 15, INK))


# Shows the keys as they are bound now.
func show_keys() -> void:
	var names := {}
	for row in Settings.BINDS:
		names[row[0]] = Settings.bind_name(row[0])
	for i in chips.size():
		chips[i].text = KEYS[i][0].format(names)
	tutor.refresh()


func panel(parent: Node, radius: int, pad: int) -> PanelContainer:
	var p := PanelContainer.new()
	var style := Settings.block(PAPER, 0, radius, pad)
	p.add_theme_stylebox_override("panel", style)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


# Dark block for the score card, point card and objective.
func dark(radius: int, pad: int) -> StyleBoxFlat:
	var style := Settings.block(Color(0.09, 0.14, 0.32, 0.94), 0, radius, pad + 3, 6)
	style.border_color = Settings.ORANGE
	style.content_margin_left = pad * 2.2 + 8
	style.content_margin_right = pad * 2.2 + 8
	return style


func text(l: Label, px: int, colour: Color, words := "") -> Label:
	l.text = words
	l.add_theme_font_override("font", Settings.font(700 if px >= 20 else 600))
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", colour)
	return l


# The bottom edge of the score card.
func below() -> float:
	return card.global_position.y + card.size.y + 14


# The centre card: who won the point and why.
func point(head: String, why: String) -> void:
	title.text = head
	detail.text = why
	summary.modulate.a = 1.0
	if fade:
		fade.kill()
	# pops in at an angle and stays for most of the pause
	summary.pivot_offset_ratio = Vector2(0.5, 0.5)
	fade = create_tween().set_ignore_time_scale()
	fade.tween_property(summary, "scale", Vector2.ONE, 0.3).from(Vector2.ONE * 2.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	fade.parallel().tween_property(summary, "rotation", -0.025, 0.3).from(0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	fade.tween_interval(2.3)
	fade.tween_property(summary, "modulate:a", 0.0, 0.35)


func clear() -> void:
	if fade:
		fade.kill()
	summary.modulate.a = 0.0


func _process(_dt: float) -> void:
	var g := game
	colon.visible = g.teams == 2 and not g.freeplay
	mid.offset_top = below()
	mid.offset_bottom = mid.offset_top + 88
	for c in recall_hint:
		c.visible = g.freeplay
	for t in 3:
		teams[t].visible = (not g.freeplay or t == 0) and t < g.teams
		teams[t].vertical = g.teams == 3
		teams[t].move_child(scores[t], 1 if t == 0 and g.teams == 2 else 0)  # two scores meet in the middle
		heads[t].visible = not g.freeplay
		if t >= g.teams:
			continue
		for k in 2:  # the server is ringed in yellow
			var i: int = [t, g.partner(t)][k]
			var face: Control = heads[t].get_child(k)
			face.visible = k == 0 or i != t
			face.pic.texture = g.faces[i].get_texture()
			face.lit = i == g.server
		heads[t].modulate.a = 1.0 if g.turn == t else 0.75  # the team with the ball is bright
		var shown := str(g.streak if g.freeplay else g.score[t])
		if scores[t].text != shown:  # pops when it changes
			scores[t].text = shown
			Settings.spring(scores[t], Vector2(1.7, 1.7))
	var pips := "●".repeat(g.touches) + "○".repeat(maxi(3 - g.touches, 0))
	if g.freeplay:
		sub.text = "Freeplay streak · best %d · touches %s" % [Settings.best, pips]
	else:
		sub.text = "First to %d%s · %s" % [g.win, ", win by 2" if Settings.data.win_by_two else "", "serve" if g.serving else "touches " + pips]
	lesson_box.visible = g.drill.training
	var saying := "%s\n%s" % [g.drill.title, g.drill.tally()]
	if saying != lesson.text:
		if saying.split("\n")[0] != lesson.text.split("\n")[0]:  # pops for a new drill, not for progress
			lesson_box.modulate = Color(2.2, 2.2, 2.2)
			create_tween().tween_property(lesson_box, "modulate", Color.WHITE, 0.6)
			Settings.spring(lesson_box, Vector2(1.12, 0.8))
		lesson.text = saying
	keys.visible = Settings.data.show_control_hints and g.tutorial < 0 and not g.drill.training  # lessons name their own keys
	corner.text = "%s · camera on %s" % [g.map_name(g.map), CAMERAS[int(Settings.data.camera_focus)].to_lower()]


# Stamina, jump and shot charge as half rings on the ground round each player's feet, on the camera's side.
class Bars extends Control:
	var g: Node

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_dt: float) -> void:
		queue_redraw()

	# The first `share` of a half ring on the ground, left to right with round ends. `side` and `near` point to the
	# right of the screen and toward the camera.
	func band(feet: Vector3, side: Vector3, near: Vector3, radius: float, wide: float, share: float, fill: Color, edge: Color) -> void:
		var rim := PackedVector2Array()
		var last := PI * (1 - share)
		var put := func(mid: Vector2, r: float, angle: float):
			var at := mid + r * Vector2.from_angle(angle)
			rim.append(g.cam.unproject_position(feet + side * at.x + near * at.y))
		for k in 25:
			put.call(Vector2.ZERO, radius + wide / 2, lerpf(PI, last, k / 24.0))
		for k in range(1, 8):
			put.call(radius * Vector2.from_angle(last), wide / 2, last - PI * k / 8)
		for k in 25:
			put.call(Vector2.ZERO, radius - wide / 2, lerpf(last, PI, k / 24.0))
		for k in range(1, 8):
			put.call(radius * Vector2.from_angle(PI), wide / 2, -PI * k / 8)
		draw_colored_polygon(rim, fill)
		rim.append(rim[0])
		draw_polyline(rim, edge, 2.5, true)

	func _draw() -> void:
		var side: Vector3 = (g.cam.global_basis.x * Vector3(1, 0, 1)).normalized()
		var near := side.cross(Vector3.UP).rotated(side, maxf(0.42 - asin(clampf(g.cam.global_basis.z.y, -1, 1)), 0))  # tipped up when seen from low down
		for i in g.n:
			var p: Node3D = g.players[i]
			var feet: Vector3 = g.discs[i].global_position * Vector3(1, 0, 1)
			if g.cam.is_position_behind(feet + near * 1.5):
				continue
			var meters := []  # [filled, colour], from the inside out
			if p.human or p.stamina < 0.98:  # a bot's shows only once it is spending
				meters.append([p.stamina, Color.from_hsv(minf(p.stamina * 1.6, 1) * 0.36, 0.7, 0.9)])  # green, turning red as it runs out
			if p.crouch > 0:  # jump charge: yellow, white when full
				meters.append([p.crouch, Color.WHITE if p.crouch >= 1.0 else Color(1, 0.85, 0.1)])
			if p.charge > 0:  # shot charge
				meters.append([p.charge, Settings.ORANGE])
			for k in meters.size():
				var radius := 0.54 + 0.19 * k  # rings round the team disc
				band(feet, side, near, radius, 0.13, 1.0, Color(Settings.CREAM).darkened(0.25), Settings.INK)
				if meters[k][0] > 0.02:
					band(feet, side, near, radius, 0.13, meters[k][0], meters[k][1], Settings.INK)
