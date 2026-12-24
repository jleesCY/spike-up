extends Control
# The tutorial's cards: a reading card with a sentence and a looping picture, then a small card with keys, a tip
# and progress. Keys are drawn as key caps and mouse buttons (Keys).

const Settings := preload("res://settings.gd")
const Tutorial := preload("res://tutorial.gd")

var game: Node
var shown := []  # the lesson, sentence and progress now shown
var reading := PanelContainer.new()
var doing := PanelContainer.new()
var demo := Demo.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	for card in [reading, doing]:
		var hold := CenterContainer.new()
		hold.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(hold)
		hold.set_anchors_and_offsets_preset(PRESET_FULL_RECT if card == reading else PRESET_BOTTOM_WIDE, PRESET_MODE_MINSIZE, 18)
		hold.grow_vertical = GROW_DIRECTION_BEGIN
		hold.add_child(card)
	reading.add_theme_stylebox_override("panel", Settings.block(Settings.CREAM, 0, 26, 18, 8))
	doing.add_theme_stylebox_override("panel", game.hud.dark(18, 10))


func _process(_dt: float) -> void:
	var now := [game.tutorial, game.page, game.done]
	visible = game.tutorial >= 0
	if visible and now != shown:
		var turned: bool = shown.slice(0, 2) != now.slice(0, 2)
		shown = now
		refresh()
		if turned:  # pops for a new card, not for progress
			Settings.spring(reading if game.page >= 0 else doing, Vector2(1.06, 0.9))


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or game.page < 0 or not event.is_pressed() or event.is_echo():
		return
	var back: bool = event is InputEventKey and event.keycode in [KEY_BACKSPACE, KEY_LEFT]
	var on: bool = (event is InputEventKey and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_RIGHT]) or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)
	if back or on:
		get_viewport().set_input_as_handled()  # so the closing click does not start a shot
		game.sound("click")
		game.read(game.page + (1 if on else -1))


# Builds the card for the current lesson, sentence and progress.
func refresh() -> void:
	if game.tutorial < 0:
		return
	var lesson: Dictionary = Tutorial.STEPS[game.tutorial]
	var head := "%d of %d · %s" % [game.tutorial + 1, Tutorial.STEPS.size(), lesson.name]
	reading.visible = game.page >= 0
	doing.visible = game.page < 0
	var card := reading if game.page >= 0 else doing
	if demo.get_parent():
		demo.get_parent().remove_child(demo)
	for c in card.get_children():
		card.remove_child(c)
		c.queue_free()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	card.add_child(row)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 8)
	if game.page >= 0:
		var screen := PanelContainer.new()  # picture frame
		screen.add_theme_stylebox_override("panel", Settings.block(Settings.INK, 0, 18, 6, 6))
		screen.add_child(demo)
		demo.play(lesson)
		row.add_child(screen)
		side.custom_minimum_size = Vector2(440, 0)
		var title := Settings.ribbon(head, 22)
		title.size_flags_horizontal = SIZE_SHRINK_BEGIN
		side.add_child(title)
		var words := flow(lesson.say[game.page], 25, Settings.INK)
		words.size_flags_vertical = SIZE_EXPAND_FILL
		side.add_child(words)
		var last: bool = game.page == lesson.say.size() - 1
		var foot := flow(("{Backspace} Back    " if game.page > 0 else "") + "{Space} or {Click} " + ("Start!" if last else "Next"), 20, Settings.INK.lightened(0.25))
		foot.alignment = FlowContainer.ALIGNMENT_END
		side.add_child(game.hud.text(Label.new(), 15, Settings.ORANGE, pips(game.page + 1, lesson.say.size())))
		side.add_child(foot)
	else:
		var keys := Keys.new()
		keys.set_items(lesson.keys)
		keys.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(keys)
		var todo: int = lesson.todo.size()
		side.add_child(game.hud.text(Label.new(), 16, Settings.ORANGE.lightened(0.35), head + ("    " + pips(game.done, todo) if todo else "")))
		var tip := flow(lesson.tips[mini(game.done, lesson.tips.size() - 1)], 21, Settings.CREAM)
		tip.custom_minimum_size.x = 380
		side.add_child(tip)
	row.add_child(side)
	for c in card.find_children("*", "Control", true, false):
		c.mouse_filter = MOUSE_FILTER_IGNORE  # clicks go to the game
	card.mouse_filter = MOUSE_FILTER_IGNORE


static func pips(done: int, of: int) -> String:
	return "● ".repeat(mini(done, of)) + "○ ".repeat(maxi(of - done, 0))


# A sentence as a wrapping row of words, with each {key} in it drawn as that key.
func flow(words: String, px: int, colour: Color) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", int(px * 0.28))
	row.add_theme_constant_override("v_separation", 2)
	for word in words.split(" ", false):
		if word.begins_with("{"):
			var key := Keys.new()
			key.px = int(px * 0.72)
			key.set_items([word.substr(1, word.find("}") - 1)])
			row.add_child(key)
			word = word.substr(word.find("}") + 1)
		if word != "":
			var l: Label = game.hud.text(Label.new(), px, colour, word)
			l.size_flags_vertical = SIZE_SHRINK_CENTER
			row.add_child(l)
	return row


# A row of controls as key caps and mouse pictures. An item is an action, "Click" or a key's name;
# ":hold" or ":drag" adds that hint.
class Keys extends Control:
	var items: Array = []
	var px := 16
	var lit := {}  # item: true while the demo holds it
	var pull := Vector2.ZERO  # the demo's mouse drag, -1..1 each way
	var caps := [Settings.block(Settings.CREAM, 0, 8, 0, 4), Settings.block(Settings.ORANGE, 3, 8, 0, 4)]  # up, down

	func set_items(list: Array) -> void:
		items = list
		var w := 0.0
		for item in items:
			w += wide(item) + px * 0.4
		custom_minimum_size = Vector2(w - px * 0.4, px * 2.3 + (px * 0.8 if items.any(func(item): return ":" in item) else 0.0))
		queue_redraw()

	# The mouse button an item is bound to (1 left, 2 right, 3 middle), or 0 for a key.
	func button(item: String) -> int:
		var code: int = Settings.binds.get(item.get_slice(":", 0), -1 if item.begins_with("Click") else 0)
		return -code if code < 0 and code >= -3 else 0

	func name_of(item: String) -> String:
		var action := item.get_slice(":", 0)
		return Settings.bind_name(action) if Settings.binds.has(action) else action

	func wide(item: String) -> float:
		if button(item):
			return px * (2.6 if item.ends_with(":drag") else 1.5)
		return maxf(px * 2.0, Settings.font().get_string_size(name_of(item), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + px * 1.1)

	func _draw() -> void:
		var font := Settings.font()
		var x := 0.0
		for item in items:
			var w := wide(item)
			var down: bool = lit.get(item.get_slice(":", 0), false)
			var hint: String = item.get_slice(":", 1) if ":" in item else ""
			if button(item):
				mouse(Vector2(x + px * 0.75, px * 1.15) + (pull * px * 0.35 if hint == "drag" else Vector2.ZERO), button(item), down)
				if hint == "drag":  # arrows for a drag
					for way in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN]:
						var from: Vector2 = Vector2(x + px * 1.95, px * 1.15) + way * px * 0.2
						arrow(from, from + way * px * 0.55, Settings.ORANGE)
			else:
				draw_style_box(caps[int(down)], Rect2(x, px * 0.15, w, px * 2.0))
				draw_string(font, Vector2(x, px * 1.5 + (1 if down else -2)), name_of(item), HORIZONTAL_ALIGNMENT_CENTER, w, px, Settings.INK)
			if hint != "":
				draw_string(font, Vector2(x - px, px * 3.0), hint.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, w + px * 2, int(px * 0.62), Settings.ORANGE)
			x += w + px * 0.4

	func arrow(from: Vector2, to: Vector2, colour: Color) -> void:
		var way := (to - from).normalized()
		draw_line(from, to, colour, px * 0.14, true)
		draw_colored_polygon([to + way * px * 0.22, to + way.rotated(2.2) * px * 0.24, to + way.rotated(-2.2) * px * 0.24], colour)

	# A mouse seen from above, centred on `mid`, with one button coloured; `down` presses it.
	func mouse(mid: Vector2, which: int, down: bool) -> void:
		var size := Vector2(px * 1.4, px * 2.1)
		var body := Rect2(mid - size / 2 + Vector2(0, px * 0.12 if down else 0.0), size)
		var shell := Settings.block(Settings.CREAM, 0, int(px * 0.65), 0, 4)
		shell.set_border_width_all(2)
		shell.border_width_bottom = 4
		shell.border_color = Settings.INK
		draw_style_box(shell, body)
		var colour := Settings.YELLOW if down else Settings.ORANGE
		var top := Rect2(body.position + Vector2(2, 2), Vector2(size.x / 2 - 2, size.y * 0.42))
		if which == 3:  # the wheel
			draw_rect(Rect2(mid.x - px * 0.14, top.position.y + px * 0.18, px * 0.28, px * 0.55), colour)
		else:
			var half := StyleBoxFlat.new()
			half.bg_color = colour
			half.set("corner_radius_top_" + ("left" if which == 1 else "right"), int(px * 0.6))
			draw_style_box(half, top if which == 1 else Rect2(top.position + Vector2(top.size.x, 0), top.size))
		draw_line(Vector2(mid.x, top.position.y), Vector2(mid.x, top.end.y), Settings.INK, 2)
		draw_line(Vector2(body.position.x + 2, top.end.y), Vector2(body.end.x - 2, top.end.y), Settings.INK, 2)
		if down:  # pressed
			for a in [-2.2, -1.57, -0.94]:
				var out := Vector2.from_angle(a + (0.0 if which == 3 else (-0.5 if which == 1 else 0.5)))
				draw_line(mid + Vector2(0, -size.y * 0.5) + out * px * 0.2, mid + Vector2(0, -size.y * 0.5) + out * px * 0.55, Settings.ORANGE, 2)


# The looping picture beside a lesson: the court from above, its timed steps played on the real clock,
# and its keys pressed in time.
class Demo extends Control:
	const M := 23.0  # pixels to a metre
	const MID := Vector2(170, 136)
	const BLUE := Color(0.2, 0.55, 0.9)
	const RED := Color(0.9, 0.3, 0.25)
	var lesson := {}
	var keys := Keys.new()
	var began := 0

	func _init() -> void:
		custom_minimum_size = Vector2(340, 296)
		clip_contents = true
		keys.px = 17
		add_child(keys)

	func play(l: Dictionary) -> void:
		if l != lesson:
			began = Time.get_ticks_msec()
		lesson = l
		keys.set_items(l.keys)
		keys.position = Vector2((340 - keys.custom_minimum_size.x) / 2, 238)

	func _process(_dt: float) -> void:
		if is_visible_in_tree():
			queue_redraw()

	# Where a mover is at time t: [place, height, the step it is in or last finished].
	func where(what: String, t: float) -> Array:
		var out := []
		for s in lesson.show:
			if s[2] == what and (t >= s[0] or out.is_empty()):
				var p := clampf((t - s[0]) / (s[1] - s[0]), 0, 1)
				out = [s[3].lerp(s[4], p), 4 * (s[5] if s.size() > 5 else 0.0) * p * (1 - p), s]
		return out

	func _draw() -> void:
		var length := 0.0
		for s in lesson.show:
			length = maxf(length, s[1] + 0.9)
		var t := fmod((Time.get_ticks_msec() - began) / 1000.0, length)
		draw_rect(Rect2(0, 0, 340, 230), Color(0.6, 0.65, 0.72))  # the ground; keys sit below
		draw_circle(MID, 2.1 * M, Color(Settings.INK, 0.5), false, 1.5, true)  # the serve line
		draw_circle(MID, 0.9 * M, Color(0.2, 0.22, 0.3))
		draw_circle(MID, 0.9 * M, Settings.YELLOW, false, 3, true)
		for thing in lesson.get("scene", []):
			var at: Vector2 = MID + thing[1] * M
			match thing[0]:
				"coach":
					dot(at, 11, RED)
				"mark":
					draw_circle(at, 0.8 * M, Settings.ORANGE, false, 2.5, true)
					draw_circle(at, 3, Settings.ORANGE)
				"patch":
					draw_circle(at, 0.45 * M, Settings.GREEN, false, 3, true)
				_:  # target: "ring" off the net, "spot" for a bump
					var r := (1.8 if thing[0] == "ring" else 1.2) * M
					draw_circle(at, r, Color(Settings.GREEN, 0.3))
					draw_circle(at, r, Settings.GREEN, false, 3, true)
					draw_circle(at, r / 3, Settings.GREEN, false, 2, true)
		var me := where("me", t)
		dot(MID + (me[0] if me else Tutorial.ME) * M, 11, BLUE, me[1] if me else 0.0)
		var aim := where("aim", t)
		if aim:
			draw_circle(MID + aim[0] * M, 6, Color(1, 0.9, 0.1), false, 2.5, true)
			draw_circle(MID + aim[0] * M, 1.5, Color(1, 0.9, 0.1))
		var ball := where("ball", t)
		if ball:
			if t >= ball[2][0]:
				draw_dashed_line(MID + ball[2][3] * M, MID + ball[0] * M, Color(1, 1, 1, 0.6), 2, 5)  # its path so far
			dot(MID + ball[0] * M, 6, Settings.YELLOW, ball[1])
		keys.lit.clear()
		keys.pull = Vector2.ZERO
		for s in lesson.show:
			if s[2] == "key" and t >= s[0] and t < s[1]:
				keys.lit[s[3]] = true
				if s.size() > 4:
					keys.pull = s[4] * (t - s[0]) / (s[1] - s[0])
		keys.queue_redraw()

	# A player or the ball from above; the shadow stays on the ground and it grows as it rises.
	func dot(at: Vector2, r: float, colour: Color, height := 0.0) -> void:
		draw_circle(at + Vector2(0, 2), r, Color(Settings.DEEP, 0.3))
		at.y -= height * M * 0.3
		r *= 1 + height * 0.12
		draw_circle(at, r, colour)
		draw_circle(at, r, Settings.INK, false, 2, true)
