extends RefCounted
# The parts for choosing an environment: its picture, arrows to the other places, and its times of day.
# Whoever makes one lays the parts out, and reads `map`.

const Settings := preload("res://settings.gd")
const PICTURE := "res://assets/previews/%d.jpg"  # by map number, from tools/shot.gd

var places: Array  # [name, [[map, time of day], ...]]
var map := 0  # the one shown
var time := ""  # the time of day last asked for, kept for places that have it
var title := Settings.ribbon("", 34)
var frame := Panel.new()  # rounds the picture's corners
var under := TextureRect.new()  # the picture being replaced
var photo := TextureRect.new()
var times := HBoxContainer.new()


func _init(all: Array) -> void:
	places = all
	frame.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", Settings.box(Color.WHITE, Color.WHITE, 18, 0))
	for t in [under, photo]:
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.set_anchors_preset(Control.PRESET_FULL_RECT)
		frame.add_child(t)
	times.alignment = BoxContainer.ALIGNMENT_CENTER
	times.add_theme_constant_override("separation", 10)
	for k in places.map(func(p): return p[1].size()).max():
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(130, 44)
		b.pressed.connect(func():
			var look: Array = places[index(map)][1][k]
			time = look[1]
			show_map(look[0], 0))
		times.add_child(b)


# An arrow button to the place before (-1) or after (1).
func turner(way: int, px := 64) -> Button:
	var b := Button.new()
	b.tooltip_text = "Next place" if way > 0 else "Previous place"
	b.accessibility_name = b.tooltip_text
	b.custom_minimum_size = Vector2(px, px)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Settings.tinted(b, Settings.ORANGE, px / 2)
	b.draw.connect(func():
		var at := Vector2(b.size.x, b.size.y - 5) / 2
		var k := px / 64.0
		b.draw_polyline([at + Vector2(-6 * way, -13) * k, at + Vector2(7 * way, 0) * k, at + Vector2(-6 * way, 13) * k], Settings.CREAM, 8 * k, true))
	b.pressed.connect(turn.bind(way))
	return b


# Starts at a map, whose time of day is then the one kept.
func begin(at: int) -> void:
	time = places[index(at)][1].filter(func(look): return look[0] == at)[0][1]
	show_map(at, 0)


# Which place a map belongs to.
func index(at: int) -> int:
	return places.find_custom(func(p): return p[1].any(func(look): return look[0] == at))


# Goes to the next place or the one before, at the same time of day if it has it.
func turn(way: int) -> void:
	var looks: Array = places[posmod(index(map) + way, places.size())][1]
	var same := looks.filter(func(look): return look[1] == time)
	show_map(looks[0][0] if same.is_empty() else same[0][0], way)


# Shows a map's picture, sliding in from the side of `way`, and the buttons of its place.
func show_map(at: int, way: int) -> void:
	map = at
	var here: Array = places[index(at)]
	title.get_child(0).text = here[0]
	under.texture = photo.texture
	photo.texture = load(PICTURE % at)
	if photo.is_inside_tree():
		var t := Settings.motion(photo, Tween.TRANS_CUBIC)
		t.tween_property(photo, "position:x", 0.0, 0.3).from(90.0 * way)
		t.tween_property(photo, "modulate:a", 1.0, 0.25).from(0.0)
	for b in times.get_children():
		b.visible = b.get_index() < here[1].size()
		if b.visible:
			b.text = here[1][b.get_index()][1]
			b.set_pressed_no_signal(here[1][b.get_index()][0] == at)
