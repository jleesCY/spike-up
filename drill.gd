extends Node3D
# Practice aids for the tutorial and training: markers to run to, targets to hit and a coach who feeds the ball.
# Reports back through game.learn(). A scenario (cfg) is a dictionary:
#   feed: "" | "set" | "serve" | "drive" | "drop" (out of reach, to dive for)
#   side: 0 opposite, 1 left, 2 right, 3 a new place each ball; pace: 0..2; spread: metres from the player
#   near: sets drop by the net; way: markers to reach; far: markers further out
#   target: "" | "ring" (off the net) | "spot" (bump to a ring) | "patch" (spike a patch on the net)

const Art := preload("res://art.gd")
const Ball := preload("res://ball.gd")
const Brain := preload("res://bot.gd")
const Settings := preload("res://settings.gd")
const ORANGE := Color(1.0, 0.55, 0.1)  # where to go
const GREEN := Color(0.1, 0.8, 0.35)  # where to send the ball
const PRESETS := [
	["Spike the set", {feed = "set"}],
	["Hit the target", {feed = "set", target = "ring"}],
	["Chase the set", {feed = "set", side = 3, spread = 2.5}],
	["Bump to the spot", {feed = "set", side = 3, spread = 2.5, target = "spot"}],
	["Receive a serve", {feed = "serve"}],
	["Receive and pick a side of the net", {feed = "serve", side = 3, target = "patch"}],
	["Dive and dig", {feed = "drop"}],
	["Dig hard drives", {feed = "drive", pace = 2}],
	["Flick at the net", {feed = "set", near = true, target = "ring"}],
	["Serve at the target", {target = "ring"}],
	["Scramble: feeds from the side", {feed = "serve", side = 1}],
]
# the custom rows: key, label, choices
const ROWS := [
	["feed", "Coach", {"": "None: your own toss", "set": "Sets it up for you", "serve": "Serves it at you", "drive": "Drives it hard at you", "drop": "Drops it out of reach"}],
	["side", "Coach stands", {0: "Opposite you", 1: "To your left", 2: "To your right", 3: "Somewhere new each ball"}],
	["pace", "Pace", {0: "Gentle", 1: "Medium", 2: "Fast"}],
	["target", "Target", {"": "None", "ring": "Ring: land it off the net", "spot": "Ring: bump it in", "patch": "Patch on the net"}],
	["near", "Sets drop", {false: "Over your head", true: "By the net"}],
	["spread", "Sets land", {0.0: "On you", 2.5: "Around you"}],
]

var game: Node
var cfg := {}  # the scenario running, or empty
var training := false  # the training mode is on
var title := ""
var hits := 0  # balls put on the target
var fed := 0
var left := 0  # markers still to reach
var feed_in := 0.0
var drop := Vector3.ZERO  # where the coach's next ball comes down
var marker := Node3D.new()
var ring := Node3D.new()
var patch := Node3D.new()  # the part of the net to spike
var layer := CanvasLayer.new()
var picks := {}  # row key: its OptionButton
var preset := OptionButton.new()
var fold := Button.new()  # folds the panel away


func _ready() -> void:
	for row in [[marker, 1.0, 0.35], [ring, 1.8, 0.6], [patch, 0.45, 0.15]]:
		for r in row.slice(1):
			var loop := Art.hoop(row[0], r, minf(0.12, r * 0.3), ORANGE if row[0] == marker else GREEN, 0.02)
			loop.mesh.material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			loop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(row[0])
	Art.glow(marker, Art.tube(0.04, 2.2), ORANGE, Vector3(0, 1.1, 0))  # a post, to find the marker by
	# training panel: a preset, or any mix of the rows
	layer.layer = 5
	add_child(layer)
	var panel := PanelContainer.new()
	panel.theme = Settings.make_theme()
	panel.add_theme_stylebox_override("panel", Settings.block(Color(Settings.CREAM, 0.96), 0, 20, 12, 7))
	panel.position = Vector2(16, 110)
	layer.add_child(panel)
	var all := VBoxContainer.new()
	panel.add_child(all)
	var list := VBoxContainer.new()
	fold.text = "Drills    "
	fold.toggle_mode = true
	fold.button_pressed = true
	fold.focus_mode = Control.FOCUS_NONE
	fold.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	fold.tooltip_text = "Show or hide the drills"
	fold.add_theme_font_size_override("font_size", 20)
	Settings.tinted(fold, Settings.ORANGE)
	fold.draw.connect(func():  # arrow: down when open, right when folded
		var at := Vector2(fold.size.x - 22, fold.size.y / 2 - 2)
		var turn := PI / 2 if fold.button_pressed else 0.0
		fold.draw_colored_polygon([Vector2(-5, -7), Vector2(7, 0), Vector2(-5, 7)].map(func(v): return at + v.rotated(turn)), Color.WHITE))
	fold.toggled.connect(func(on: bool):
		list.visible = on
		panel.reset_size())
	all.add_child(fold)
	all.add_child(list)
	for row in PRESETS:
		preset.add_item(row[0])
	preset.add_item("Custom")
	preset.item_selected.connect(func(i: int): train(i))
	style(preset, "Drill")
	list.add_child(preset)
	for row in ROWS:
		var line := HBoxContainer.new()
		var name := Label.new()
		name.text = row[1]
		name.custom_minimum_size.x = 110
		name.add_theme_font_size_override("font_size", 15)
		line.add_child(name)
		var pick := OptionButton.new()
		for v in row[2]:
			pick.add_item(row[2][v])
		pick.item_selected.connect(func(_i): custom())
		style(pick, row[1])
		line.add_child(pick)
		picks[row[0]] = pick
		list.add_child(line)
	Settings.juice(panel)
	stop()


func style(b: OptionButton, name: String) -> void:
	b.focus_mode = Control.FOCUS_NONE  # so that Space does not press a button
	b.accessibility_name = name
	b.add_theme_font_size_override("font_size", 15)
	b.custom_minimum_size.x = 210


# The training mode: preset i, or the custom rows when i is past the presets.
func train(i := 0) -> void:
	training = true
	layer.visible = true
	preset.select(i)
	if i < PRESETS.size():
		for row in ROWS:
			picks[row[0]].select(row[2].keys().find(PRESETS[i][1].get(row[0], row[2].keys()[0])))
	title = preset.get_item_text(i)
	var c := {}
	for row in ROWS:
		c[row[0]] = row[2].keys()[picks[row[0]].selected]
	begin(c)


func custom() -> void:
	train(PRESETS.size())


func begin(c: Dictionary) -> void:
	cfg = c
	hits = 0
	fed = 0
	left = c.get("way", 0)
	feed_in = 0.0
	ring.visible = c.get("target", "") in ["ring", "spot"]
	ring.scale = Vector3.ONE * (0.65 if c.get("target", "") == "spot" else 1.0)
	patch.visible = c.get("target", "") == "patch"
	coach(c.get("feed", "") != "")
	place_marker()
	place_ring()
	if game.held:
		served()


func stop() -> void:
	cfg = {}
	training = false
	title = ""
	layer.visible = false
	marker.visible = false
	ring.visible = false
	patch.visible = false
	feed_in = 0.0
	if game:
		coach(false)


# The coach's fixed look, keyed as in the Profile rows.
const COACH := {"look_skin_tone": "#c78a63", "look_hair": 11, "look_hair_tint": "#5c4a3d", "look_brows": 2, "look_brows_tint": "#5c4a3d", "look_mouth": 0, "look_beard": [2], "look_beard_tint": "#5c4a3d",
	"look_hat": 1, "look_hat_tint": "#d9362f", "look_hat_tint2": "#f5f5f0", "look_top": 11, "look_top_tint": "#d9362f", "look_top_tint2": "#f5f5f0",
	"look_bottoms": 6, "look_bottoms_tint": "#262b59", "look_bottoms_tint2": "#f5f5f0", "look_shoe_tint": "#f5f5f0", "look_extras": [4, 5]}


# The first bot's body stands in as the coach, with its brain switched off.
func coach(on: bool) -> void:
	var p: Node3D = game.players[1]
	if game.n > 1:  # a match is using it
		on = false
	else:
		p.visible = on
		p.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		p.move = Vector2.ZERO
		p.sprint = false
		p.dive = false
	game.dress(p, COACH if on else Settings.bots[0].look)
	for c in p.get_children():
		if c.get_script() == Brain:
			c.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


func feeding() -> bool:
	return cfg.get("feed", "") != ""


# Direction from the net to the player, flat.
func out() -> Vector3:
	var d: Vector3 = game.players[0].position * Vector3(1, 0, 1)
	return d.normalized() if d.length() > 0.1 else Vector3(0, 0, 1)


func place_marker() -> void:
	marker.visible = left > 0
	if left > 0:
		var a := randf() * TAU
		marker.position = Vector3(cos(a), 0, sin(a)) * (randf_range(10, 14) if cfg.get("far", false) else randf_range(4, 8))


# Moves the target: a ring beyond the net from the player, or for bumps a few steps from them.
func place_ring() -> void:
	var round := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	patch.position = round * 0.4 + Vector3.UP * (Ball.NET_TOP + 0.06)
	# with the set lined up, only the power is left to judge
	ring.position = -out().rotated(Vector3.UP, randf_range(-1.0, 1.0)) * (randf_range(6.0, 11.0) if cfg.get("line", false) else randf_range(4.5, 8.5))
	if cfg.get("target", "") == "spot":
		var at: Vector3 = game.players[0].position * Vector3(1, 0, 1) + round * randf_range(2.5, 4.5)
		ring.position = at.normalized() * maxf(at.length(), 2.8)


# A rally has been set up. With a coach, the ball is fed in a moment.
func served() -> void:
	if not feeding():
		return
	var me: Vector3 = game.players[0].position * Vector3(1, 0, 1)
	var p: Node3D = game.players[1]
	p.position = -out().rotated(Vector3.UP, [0.0, -PI / 2, PI / 2, randf_range(-1.0, 1.0)][cfg.get("side", 0)]) * 3.4
	p.look = me
	feed_in = 1.3
	if cfg.feed == "drop":  # too far to reach by running
		drop = me + out().rotated(Vector3.UP, [-PI / 2, PI / 2].pick_random()) * [6.5, 7.5, 8.5][cfg.get("pace", 1)]
	elif cfg.get("near", false):  # inside the serve line, where a flick is allowed
		drop = out() * 1.7
	elif cfg.get("line", false):  # straight across the net from the ring
		drop = -(ring.position * Vector3(1, 0, 1)).normalized() * 3.0
	elif cfg.get("high", false):  # a little behind the player, to be met in the air
		drop = me + out() * 0.5
	else:
		drop = me - out() * 0.6 + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf() * cfg.get("spread", 0.0)
		if cfg.get("spread", 0.0) > 0:
			drop = drop.normalized() * maxf(drop.length(), 2.4)  # clear of the net
	marker.visible = cfg.feed in ["set", "drop"] and (drop.distance_to(me) > 1.0 or cfg.get("line", false))
	marker.position = drop
	marker.scale = Vector3(0.5, 1, 0.5) if cfg.get("near", false) else Vector3.ONE  # fits between the line and the net


func feed() -> void:
	if not game.held or not game.rally:
		return
	var ball: Node3D = game.ball
	var p: Node3D = game.players[1]
	var pace: int = cfg.get("pace", 1)
	game.release()
	if cfg.feed == "set" and cfg.get("near", false):  # steep, so it is inside the line at hitting height
		ball.position = p.position + Vector3(0, 1.3, 0)
		ball.lob(drop + Vector3.UP * Ball.R, [4.2, 3.7, 3.0][pace])
	elif cfg.feed == "set":
		ball.position = p.position + Vector3(0, 1.3, 0)
		ball.lob(drop + Vector3.UP * (3.0 if cfg.get("high", false) else 2.1), [3.2, 2.4, 1.6][pace])  # aimed at a jumper's hand
	elif cfg.feed == "drop":
		ball.position = p.position + Vector3(0, 1.3, 0)
		ball.lob(drop + Vector3.UP * Ball.R, [1.0, 0.8, 0.6][pace])
	else:  # onto the net, coming off at the player
		ball.position = p.position + Vector3(0, 1.9, 0)
		var a := randf() * TAU
		ball.spike(Vector3(cos(a) * 0.3, Ball.NET_TOP + Ball.R, sin(a) * 0.3), ([8.0, 10.0, 12.5] if cfg.feed == "serve" else [13.0, 16.0, 20.0])[pace])
	var soft: bool = cfg.feed in ["set", "drop"]
	p.swing(ball.position, not soft)
	game.sound("bump" if soft else "spike", 0.5)
	fed += 1


# The ball has landed at `at`; clean: straight off the net.
func landed(at: Vector3, clean: bool) -> void:
	var want: String = cfg.get("target", "")
	if ring.visible and clean == (want == "ring") and game.last == 0 and (at - ring.position).length() < 1.9 * ring.scale.x:
		var curled: bool = game.ball.curve.length() > 1.0  # side spin bent it
		scored(want)
		if curled:
			game.learn("curl")


# The player's spike has come off the net at `at`.
func bounced(at: Vector3) -> void:
	if patch.visible and ((at - patch.position) * Vector3(1, 0, 1)).length() < 0.55:
		scored("patch")


func scored(what: String) -> void:
	hits += 1
	game.sound("pocket")
	place_ring()
	game.learn(what)


func _physics_process(dt: float) -> void:
	if cfg.has("after"):  # the target waits for the tasks before it
		ring.visible = game.done >= cfg.after
	if feed_in > 0:
		feed_in -= dt
		if feed_in <= 0:
			feed()
	if left > 0 and (game.players[0].position - marker.position).length() < 1.1:
		left -= 1
		game.sound("click")
		place_marker()
		game.learn("way")


# The progress line for the screen.
func tally() -> String:
	var out := []
	if cfg.get("target", "") != "":
		out.append("On target: %d" % hits)
	if feeding():
		out.append("Fed: %d" % fed)
	return " · ".join(out)
