extends CanvasLayer
# The show around a match: team introductions, slow-motion replays and the victory shot. While busy, view.gd takes
# its camera from here. main.gd calls intro(), replay(), victory() and stop().

signal ended  # finished or skipped

const Settings := preload("res://settings.gd")
const Avatar := preload("res://avatar.gd")
const Hud := preload("res://hud.gd")
const TEAMS := ["Blue team", "Red team", "Green team"]
const HOLD := 0.4  # seconds of the intro before its song starts
const INTRO := 7.3  # seconds of the introduction, longer than vs_theme.ogg
const RISE := 4.0  # seconds for the match music to come up afterwards
const PRIZE := 5.0  # seconds of the victory shot
const TAPE := 9.0  # seconds of play kept
const LATE := 1.7  # seconds recorded after the rally
const SLOW := 0.35  # replay speed from the deciding hit until the ball is down
const SLOWEST := 5.0  # most seconds that stretch may take
const LEAD := 3.0  # seconds at full speed before it
const TAIL := 0.6  # and after it
const HITS := ["spike", "smash", "serve", "bump", "struck"]  # sounds of a touch
const NETS := ["net", "slam", "rim", "pocket"]
const DEAF := 0.4  # clicks this soon after a cut are ignored

var game: Node
var doing := ""  # now showing: "intro", "replay", "victory", "roam" or nothing
var clock := 0.0  # seconds into it
var sung := false  # whether the intro's song has started
var team := -1  # the team being introduced
var eye := Vector3.ZERO  # camera position, target and lens
var at := Vector3.ZERO
var lens := 45.0
var tape: Array = []  # frames: [seconds, ball position, turn, in the net, heat, each player's position and pose, sounds, rally on, flick heading]
var long := 0.0  # seconds recorded
var after := 0.0  # seconds since the rally ended
var heard: Array = []  # sounds made since the last frame
var frame := 0  # the replay's frame
var gone_in := 0.0  # seconds into that frame
var slow := Vector2.ZERO  # start and end of the slow stretch
var played := 0.0  # seconds played
var pace := 1.0  # current speed
var side := Vector3.ZERO  # camera side
var minds := {}  # stopped bots: how they were
var human := true  # whether the player had the controls
var root := Control.new()
var low := VBoxContainer.new()  # the card at the bottom
var tag := HBoxContainer.new()  # label, top left
var menu := VBoxContainer.new()  # choices while roaming


func _ready() -> void:
	process_physics_priority = 100  # records after everything has moved
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Settings.make_theme()
	add_child(root)
	low.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	low.grow_vertical = Control.GROW_DIRECTION_BEGIN
	low.offset_bottom = -26
	tag.position = Vector2(24, 20)
	menu.set_anchors_preset(Control.PRESET_TOP_WIDE)
	for box: BoxContainer in [low, tag, menu]:
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", 10)
		root.add_child(box)
	menu.add_child(Settings.ribbon("", 34, Settings.GREEN))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	menu.add_child(row)
	for choice in [["Play again", func(): game.restart()], ["Change match", func(): game.home.open(); game.home.go("local")], ["Home", func(): game.home.open()]]:
		var b := Button.new()
		b.text = choice[0]
		b.custom_minimum_size = Vector2(170, 52)
		b.focus_mode = Control.FOCUS_NONE  # so that the jump key does not press it
		b.pressed.connect(choice[1])
		row.add_child(b)
	row.get_child(0).add_theme_stylebox_override("normal", Settings.block(Settings.GREEN))
	Settings.juice(menu)
	menu.visible = false


# Whether the show has the camera.
func busy() -> bool:
	return doing not in ["", "roam"]


func intro() -> void:
	begin("intro")
	sung = false
	game.tune(0.1)
	introduce(0)
	await ended


func introduce(t: int) -> void:
	team = t
	clock = 0.0
	stage(t)
	card(t, TEAMS[t])


# The stretch that decided the point, as two frames: from the deciding shot until the ball is down.
static func moment(reel: Array) -> Vector2i:
	var hits := []
	var net := -1
	var over := 0  # first frame after the rally
	for k in reel.size():
		var kinds: Array = reel[k][6].map(func(s): return s[0])
		if kinds.any(func(s): return s in HITS):
			hits.append(k)
		if kinds.any(func(s): return s in NETS):
			net = k
		if reel[k][7]:
			over = mini(k + 1, reel.size() - 1)
	var shots := hits.filter(func(k): return k <= net)
	var from: int = over if hits.is_empty() else (shots[-1] if not shots.is_empty() and hits.size() - shots.size() <= 1 else hits[-1])
	for k in range(from, reel.size()):
		if reel[k][6].any(func(s): return s[0] == "ground"):
			return Vector2i(from, k)
	return Vector2i(from, maxi(from, over))


# Removes hit-stop from the tape by spreading the flight that follows over the whole time.
static func unstick(reel: Array) -> void:
	var from := 0  # first frame at the ball's present position
	for k in range(1, reel.size()):
		if reel[k][1] == reel[k - 1][1]:
			continue
		var held := k - 1 - from
		if held >= 2 and held <= 8:  # longer is a ball at rest
			var end := k
			while end < reel.size() - 1 and not reel[end][3] and not reel[end][6].any(func(s): return s[0] in HITS + NETS + ["ground"]):
				end += 1
			var flight := reel.slice(k - 1, end + 1).map(func(f): return [f[1], f[2]])
			for j in range(from, end):
				var x := float(j - from) / (end - from) * (flight.size() - 1)
				reel[j][1] = flight[int(x)][0].lerp(flight[int(x) + 1][0], fmod(x, 1.0))
				reel[j][2] = flight[int(x)][1].slerp(flight[int(x) + 1][1], fmod(x, 1.0))
		from = k


# Replays the point, slowed from the deciding shot until the ball is down.
func replay(head: String, why: String) -> void:
	if tape.size() < 2:
		return
	begin("replay")
	unstick(tape)
	var key := moment(tape)
	var shot: Vector3 = tape[key.x][1]
	var first := key.x
	var lead := 0.0
	while first > 0 and lead < LEAD:
		first -= 1
		lead += tape[first][0]
	slow = Vector2(lead, lead)
	for k in range(key.x, key.y):
		slow.y += tape[k][0]
	var end := key.y
	var tail := 0.0
	while end < tape.size() - 1 and tail < TAIL:
		tail += tape[end][0]
		end += 1
	tape = tape.slice(first, end + 1)
	if tape.size() < 2:
		stop()
		return
	frame = 0
	gone_in = 0.0
	played = 0.0
	pace = 1.0
	for i in game.n:  # poses come from the tape
		game.players[i].process_mode = PROCESS_MODE_DISABLED
		game.players[i].vis.alarm(0.0)
		game.players[i].vis.swirl.mesh.clear_surfaces()
	game.ball.live = true  # shows its trail
	game.ball.led = true
	game.ball.past.clear()
	shot.y = 0
	side = shot.normalized().rotated(Vector3.UP, [-1, 1].pick_random() * 1.25) if shot.length() > 0.5 else Vector3.BACK  # filmed from the side
	at = tape[0][1]
	eye = side * 7.5 + Vector3.UP * 1.8
	tag.add_child(Settings.ribbon("Replay", 28, Settings.RED))
	low.add_child(plate("%s  ·  %s" % [head, why]))
	Settings.pop(low)
	await ended


# The winners' shot, then free roaming.
func victory(t: int) -> void:
	begin("victory")
	team = t
	stage(t)
	var who: String = game.names()[t]
	card(t, "%s %s!" % [who, "win" if who.contains(" & ") or who == "You" else "wins"], "Final score  " + " : ".join(game.score.map(func(s): return str(s))))
	menu.get_child(0).get_child(0).text = low.get_child(0).get_child(0).text
	game.sound("whistle", 0.6)
	await ended


# Freezes the match and hides its HUD.
func begin(what: String) -> void:
	stop()
	doing = what
	clock = 0.0
	minds.clear()
	for i in game.n:
		minds[game.brains.get(i)] = game.brains[i].process_mode
		game.brains[i].process_mode = PROCESS_MODE_DISABLED
		still(game.players[i])
	human = game.players[0].human
	game.players[0].human = false
	game.charging = 0
	game.tossing = false
	game.buffer = 0.0
	game.ball.freeze = INF
	game.hud.visible = false
	game.get_node("Aim").visible = false
	game.players[0].ring.visible = false


# Restores the match. Safe to call at any time.
func stop() -> void:
	menu.visible = false
	if doing == "":
		return
	var was := doing
	doing = ""
	clear()
	if was == "intro":
		game.tune(1.2 if game.home.visible else RISE)
	if was != "roam":
		release()
		ended.emit()


func release() -> void:
	for i in game.n:
		game.players[i].visible = true
		game.players[i].process_mode = PROCESS_MODE_INHERIT
		still(game.players[i])
	for b in minds:
		b.process_mode = minds[b]
	game.players[0].human = human
	game.ball.freeze = 0.0
	game.ball.led = false
	game.ball.past.clear()
	game.ball.live = false
	game.ball.in_net = false
	game.ball.visible = true
	game.hud.visible = not game.demo
	game.get_node("Aim").visible = not game.demo
	game.apply_setting("show_reach_ring")
	game.apply_setting("camera_fov")


func still(p: Node3D) -> void:
	p.move = Vector2.ZERO
	p.jump = false
	p.sprint = false
	p.dive = false
	p.poised = false


func clear() -> void:
	for box in [low, tag]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()


# Places team t alone on its side, running in to face the camera.
func stage(t: int) -> void:
	clear()
	game.rally = false
	game.held = false
	game.ball.live = false
	game.ball.visible = false
	side = Vector3.BACK.rotated(Vector3.UP, TAU * t / game.teams)
	var along := side.cross(Vector3.UP)
	var pair: bool = game.partner(t) != t
	for i in game.n:
		var p: Node3D = game.players[i]
		p.visible = game.team(i) == t
		still(p)
		if p.visible:
			p.position = side * 2.6 + along * ((0.95 if i == t else -0.95) if pair else 0.0)
			p.speed = 5.0
			p.move = Vector2(side.x, side.z)
	pose_for_camera()


# A team's name, over a card with each player's headshot and name.
func card(t: int, head: String, words := "") -> void:
	low.add_child(Settings.ribbon(head, 40, Hud.TEAM[t]))
	var box := PanelContainer.new()
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_theme_stylebox_override("panel", game.hud.dark(22, 10))
	low.add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 34)
	box.add_child(row)
	for i in game.n:
		if game.team(i) != t:
			continue
		var one := HBoxContainer.new()
		one.add_theme_constant_override("separation", 14)
		row.add_child(one)
		one.add_child(Avatar.Face.new(game.faces[i].get_texture(), Hud.TEAM[t], 92))
		var lines := VBoxContainer.new()
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		lines.add_theme_constant_override("separation", -2)
		one.add_child(lines)
		lines.add_child(game.hud.text(Label.new(), 30, Settings.CREAM, game.WHO[i]))
		lines.add_child(game.hud.text(Label.new(), 18, Settings.ORANGE.lightened(0.35), "Player" if i == 0 else "Bot · " + Settings.SKILLS[Settings.bots[i - 1].skill]))
	if words != "":
		low.add_child(plate(words))
	for c in low.get_children():
		Settings.pop(c, 0.12 * c.get_index())


func plate(words: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", game.hud.dark(16, 6))
	p.add_child(game.hud.text(Label.new(), 22, Settings.CREAM, words))
	return p


# A click or the jump key moves on.
func _unhandled_input(event: InputEvent) -> void:
	if busy() and clock > DEAF and event.is_pressed() and not event.is_echo() and (event is InputEventMouseButton and event.button_index <= MOUSE_BUTTON_MIDDLE or Settings.is_bind(event, "jump")):
		get_viewport().set_input_as_handled()
		clock = INF


func _physics_process(dt: float) -> void:
	if doing == "":
		record(dt)


func _process(dt: float) -> void:
	clock += dt
	match doing:
		"intro":
			if not sung and (clock > HOLD or team > 0):
				sung = true
				game.music[2].play()
			if clock > INTRO / game.teams and team + 1 == game.teams:
				game.sound("kickoff", 0.6)
				stop()
				return
			if clock > INTRO / game.teams:
				introduce(team + 1)
			pose_for_camera()
		"replay":
			play(dt)
		"victory":
			pose_for_camera()
			if clock > PRIZE:
				clear()
				release()
				doing = "roam"
				for i in game.n:
					if game.team(i) != team:  # back on their own side
						game.players[i].position = -side * 4.0 + side.cross(Vector3.UP) * (i - 2.0)
				game.ball.position = Vector3(1.6, game.Ball.R, 0)  # beside the net
				menu.offset_top = game.hud.below()
				menu.visible = true
				Settings.pop(menu)
				ended.emit()


# They run in, stop and cheer.
func pose_for_camera() -> void:
	var gone := minf(clock, PRIZE)
	for i in game.n:
		var p: Node3D = game.players[i]
		if p.visible and p.position.dot(side) > 4.6:
			p.move = Vector2.ZERO
		if p.visible and gone > 0.5 and p.vis.emote <= 0:
			p.cheer()
	at = side * 4.6 + Vector3.UP * 0.45  # low, to keep them above the card
	eye = side * (10.4 - 0.25 * gone) + Vector3.UP * 1.5
	lens = 42.0
	game.ball.position = eye  # out of sight; players look at the ball


# Records one frame, from the toss until the ball has come down.
func record(dt: float) -> void:
	after = 0.0 if game.rally else after + dt
	if game.demo or game.freeplay or game.held or after > LATE:
		heard.clear()
		if game.held:  # a new serve clears the tape
			tape.clear()
			long = 0.0
		return
	var cast := []
	for i in game.n:
		var p: Node3D = game.players[i]
		var sk: Skeleton3D = p.vis.sk
		cast.append([p.position, p.vis.transform, range(sk.get_bone_count()).map(sk.get_bone_pose)])
	var b: Node3D = game.ball
	tape.append([dt, b.seen(), b.facing, b.in_net, b.heat, cast, heard, game.rally, b.steer])
	heard = []
	long += dt
	while long > TAPE:
		long -= tape.pop_front()[0]


# Plays the tape, blending between frames.
func play(dt: float) -> void:
	# slows just before the hit
	var slowed := played > slow.x - 0.06 and played < slow.y
	pace = move_toward(pace, clampf((slow.y - slow.x) / SLOWEST, SLOW, 1.0) if slowed else 1.0, dt * 8)
	at = at.lerp(game.ball.position * Vector3(0.6, 0.5, 0.6) + Vector3.UP * 0.5, minf(4 * dt, 1))
	dt *= pace
	played += dt
	while frame < tape.size() - 1 and dt >= tape[frame][0] - gone_in:
		dt -= tape[frame][0] - gone_in
		gone_in = 0.0
		frame += 1
		for s in tape[frame][6]:
			game.sound(s[0], s[1] * 0.6)
	if frame >= tape.size() - 1 or clock == INF:
		stop()
		return
	gone_in += dt
	var a: Array = tape[frame]
	var z: Array = tape[frame + 1]
	var u: float = clampf(gone_in / maxf(a[0], 0.0001), 0, 1)
	var b: Node3D = game.ball
	b.position = a[1].lerp(z[1], u)
	b.facing = a[2].slerp(z[2], u)
	b.past.clear()
	for k in b.TICKS:
		var back: float = frame + u - (k + 1)
		if back < 0:
			break
		b.past.append(tape[int(back)][1].lerp(tape[int(back) + 1][1], fmod(back, 1.0)))
	b.in_net = a[3]
	b.heat = a[4]
	b.steer = a[8]
	for i in game.n:
		var p: Node3D = game.players[i]
		p.position = a[5][i][0].lerp(z[5][i][0], u)
		p.vis.transform = a[5][i][1].interpolate_with(z[5][i][1], u)
		for k in a[5][i][2].size():
			p.vis.sk.set_bone_pose(k, a[5][i][2][k].interpolate_with(z[5][i][2][k], u))
	eye = side.rotated(Vector3.UP, clock * 0.07) * 7.5 + Vector3.UP * 1.8
	lens = 50.0
