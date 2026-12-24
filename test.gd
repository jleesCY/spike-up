extends SceneTree
# Run: tools/test.sh [parts], which gives every part its own data folder. These tests overwrite the settings.

const Figure := preload("res://figure.gd")
const Ball := preload("res://ball.gd")

var failed := false
var finished := 0  # scene checks completed
var due := 0  # scene checks started


func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ", what)
		failed = true


func drop(from: Vector3, target = null, spike := false) -> Dictionary:
	var b = Ball.new()
	var seen := {"net": 0, "rim": 0, "ground": 0, "at_net": Vector3.ZERO}
	b.net_hit.connect(func(rim):
		seen.net += 1
		if seen.net == 1:  # judge the aim on the first contact only
			seen.rim = int(rim)
			seen.at_net = b.entry)
	b.grounded.connect(func(): seen.ground += 1)
	b.position = from
	b.live = true
	if target != null:
		if spike: b.spike(target)
		else: b.lob(target)
	for i in 600:
		b.step(1.0 / 60)
		if seen.net and not seen.has("vy"):
			seen.vy = b.vel.y
	b.free()
	return seen


# Whether to run this part: all of them, or those named after `--`.
func part(name: String) -> bool:
	var only := OS.get_cmdline_user_args()
	var yes := only.is_empty() or name in only
	due += int(yes and not name.begins_with("figures"))
	return yes


func _initialize() -> void:
	if OS.get_environment("SPARE_DATA") == "":
		print("Run tools/test.sh instead: run directly, the tests would overwrite your own settings")
		quit(1)
		return
	load("res://settings.gd").read(null)
	seed(1)  # same random numbers every run
	var centre := drop(Vector3(0, 2, 0))
	check(centre.net >= 1 and centre.rim == 0 and centre.vy > 0, "centre drop bounces up cleanly")
	check(drop(Vector3(0.885, 2, 0)).rim == 0 and drop(Vector3(0.93, 2, 0)).rim >= 1, "a drop is a rim hit only when more than half the ball is off the net")
	var miss := drop(Vector3(3, 2, 0))
	check(miss.net == 0 and miss.ground == 1, "drop off the net lands once")
	var net_top := Vector3(0.1, Ball.NET_TOP + Ball.R, 0.1)
	for spike in [false, true]:
		var hit := drop(Vector3(3, 1.5, 2), net_top, spike)
		check(hit.net >= 1 and hit.at_net.distance_to(net_top) < 0.05, "aimed hit reaches the net target, spike=%s" % spike)
	var fast := drop(Vector3(0, 30, 0))
	check(fast.net >= 1, "fast ball does not tunnel through the net")
	# spin changes how the ball leaves the net
	var flat_hit := off_net(Vector3(3, 1.5, 0), Vector3.ZERO, Vector2.ZERO)
	var top_hit := off_net(Vector3(3, 1.5, 0), Vector3.ZERO, Vector2(0, 1))
	var back_hit := off_net(Vector3(3, 1.5, 0), Vector3.ZERO, Vector2(0, -1))
	# harder hits leave the net faster
	var soft := off_net(Vector3(1.8, 1.6, 0), Vector3.ZERO, Vector2.ZERO, 9.0)
	var hard := off_net(Vector3(1.8, 1.6, 0), Vector3.ZERO, Vector2.ZERO, 19.0)
	print("off the net, soft spike: %.1f m/s along, %.1f up; hard spike: %.1f along, %.1f up" % [-soft.vel.x, soft.vel.y, -hard.vel.x, hard.vel.y])
	check(-hard.vel.x > -soft.vel.x * 1.8 and hard.lift < soft.lift, "a hard spike leaves the net much faster and proportionally flatter")
	check(top_hit.vel.y < flat_hit.vel.y and top_hit.keep > flat_hit.keep, "topspin leaves the net lower and faster")
	check(back_hit.vel.y > flat_hit.vel.y and back_hit.keep < flat_hit.keep, "backspin leaves the net higher and slower")
	var side_hit := off_net(Vector3(3, 1.5, 0), Vector3.ZERO, Vector2(1, 0))
	var other := off_net(Vector3(3, 1.5, 0), Vector3.ZERO, Vector2(-1, 0))
	check(side_hit.curve > 0 and flat_hit.curve == 0, "side spin bends the ball after the net")
	# side spin turns the ball at the net the way it goes on bending
	var turned: float = Vector2(flat_hit.vel.x, flat_hit.vel.z).angle_to(Vector2(side_hit.vel.x, side_hit.vel.z))
	check(absf(absf(turned) - deg_to_rad(24)) < 0.05 and side_hit.vel.z * other.vel.z < 0, "side spin kicks the ball about 24 degrees sideways off the net, left or right")
	var both := off_net(Vector3(3, 1.5, 0), Vector3.ZERO, Vector2(0.7, -0.7))
	check(both.vel.y > flat_hit.vel.y and absf(both.vel.z) > 0.5, "back and side spin together knock it up and sideways")
	# a dropped ball is thrown toward the centre, more so near the rim
	var kick := []
	for x in [0.0, 0.3, 0.55, 0.8, 0.84, 0.86, 0.89]:
		var d := off_net(Vector3(x, 1.2, 0), Vector3(x, 0, 0), Vector2.ZERO)
		kick.append(-d.vel.x)
		check(d.pocket == (x > 0.82), "a ball wholly over the net is clean, x=%s" % x)
	print("inward kick by distance from centre: ", kick)
	check(absf(kick[0]) < 0.01 and range(1, kick.size()).all(func(i): return kick[i] > kick[i - 1]), "the net deflects more the nearer the rim")
	check(kick[3] < 1 and kick[6] > 4, "a nudge a hand's width from the rim, a real pocket right beside it")
	# rim and pocket depend on how much of the ball is over the net
	check(Ball.inside(0.8) == 1.0 and Ball.inside(1.0) == 0.0 and absf(Ball.inside(0.9) - 0.5) < 0.03, "the overlap runs from all to none across the rim")
	check(Ball.inside(0.82) > 0.9 and Ball.inside(0.84) < 0.9 and Ball.inside(0.87) > 0.5, "nine tenths over the net is the line between clean and pocket")
	var calls := {}
	for x in [0.82, 0.84, 0.93]:
		var edge = Ball.new()
		edge.position = Vector3(x, 1.2, 0)
		edge.live = true
		var seen := []
		edge.net_hit.connect(func(rim): seen.append(rim))
		for i in 300:
			edge.step(1.0 / 60)
			if seen:
				break
		calls[x] = "none" if not seen else ("rim" if seen[0] else ("pocket" if edge.pocket else "clean"))
		edge.free()
	print("dropped at 0.82, 0.84, 0.93 m: ", calls)
	check(calls[0.82] == "clean" and calls[0.84] == "pocket" and calls[0.93] == "rim", "clean, pocket and rim fall where the overlap says")
	# older settings files are converted
	var saved = load("res://settings.gd")
	saved.read({"bot_difficulty": 2, "match_size": 1, "character": 7, "look_hair": 99, "player_name": "Sam", "points_to_win": 15})
	check(saved.bots.size() == 5 and saved.bots.all(func(b): return b.skill == 2 and b.name != "" and b.look.look_top_tint == ""), "an old bot difficulty becomes every bot's level")
	check(not saved.data.has("bot_difficulty") and not saved.data.has("character") and saved.data.look_hair == 0 and saved.data.player_name == "Sam" and saved.data.points_to_win == 15, "old settings load: what is still known is kept, the rest dropped or reset")
	check(saved.match_sizes() == [1, 1], "an old team size becomes every team's size")
	# colours by number, a single extra
	var row: Array = saved.SPEC.filter(func(r): return r[0] == "look_hair_tint")[0]
	saved.read({"look_hair_tint": 1, "look_top_tint": "nonsense", "look_hat_tint": "#12AB34", "look_extra": 2, "look_beard": [7, 1, 99, "x"]})
	check(saved.data.look_hair_tint == "#" + row[6][1].to_html(false) and saved.data.look_top_tint == "" and saved.data.look_hat_tint == "#12ab34", "colours load from numbers and from any colour, and nonsense is the default")
	saved.read({"look_hair_tint": 1, "look_top_tint": "nonsense", "look_hat_tint": "#12AB34", "look_extra": 2, "look_beard": [7, 1, 99, "x"], "aim_colour": 3, "looks": [{"look_hat": 7}, 5], "recent": ["ff0000", 3]})
	check(saved.data.aim_colour == "#ff8026" and saved.looks[0].look_hat == 7 and saved.looks[1].is_empty() and saved.recent == ["ff0000"], "an aim colour stored by number, saved looks and recent colours load: %s %s" % [saved.data.aim_colour, saved.recent])
	check(saved.data.look_extras == [2] and saved.data.look_beard == [1, 7], "one extra becomes a list, and a list keeps what is known: %s %s" % [saved.data.look_extras, saved.data.look_beard])
	for r in saved.SPEC:
		if Figure.WEAR.has(r[0]):
			check(Figure.WEAR[r[0]].keys().all(func(k): return r[4].has(k)), "all there is to wear can be picked: %s" % r[0])
	saved.load_data()
	if part("rules"):
		await rules_check()
	# a flicked ball leaves the net in its set heading
	var rb = Ball.new()
	rb.position = Vector3(1.2, 1.8, 0)
	rb.spike(Vector3(0, Ball.NET_TOP, 0), 14.0)
	rb.steer = Vector3(0, 0, 1)
	var went := [Vector3.ZERO]
	rb.net_hit.connect(func(_rim): went[0] = rb.vel)
	for i in 200:
		rb.step(1.0 / 60)
		if went[0] != Vector3.ZERO:
			break
	check(went[0].z > 2.0 and absf(went[0].x) < 0.5, "a redirected ball leaves the net in the chosen direction")
	rb.free()
	if part("practice"):
		save_check(saved)
		await practice_check()
	for fps in [30, 60, 144]:  # fixed frame times, for repeatable results
		if not part("figures%d" % fps):
			continue
		var said := []
		var fig := OS.execute(OS.get_executable_path(), ["--headless", "--fixed-fps", str(fps), "-s", "tools/figcheck.gd"], said, true)
		if fig != 0:  # print which part failed and where
			for line in str(said[0]).split("\n"):
				if line.begins_with("FAIL"):
					print("  figcheck ", line)
		check(fig == 0, "tools/figcheck.gd: no character part leaves the space a body can be in")
	for m in [[1, 3], [2, 5], [4, 3], [5, 3]]:  # 4 and 5 have three teams
		if part("match%d" % m[0]):
			await bot_match(m[0], m[1])
	if part("match7"):
		var set_up := [saved.data.match_teams, saved.data.team_size_0, saved.data.team_size_1]
		saved.data.merge({"match_teams": 2, "team_size_0": 2, "team_size_1": 1}, true)  # not saved
		await bot_match(7, 3)  # 2v1
		saved.data.merge({"match_teams": set_up[0], "team_size_0": set_up[1], "team_size_1": set_up[2]}, true)
	if part("serve"):
		await serve_check()
	if part("show"):
		await show_check()
	check(finished == due, "all %d scene checks ran to the end (a script error stops them early), got %d" % [due, finished])
	if not failed:
		print("ok")
	quit(int(failed))


# Serve rules, the saved environment and the place picker.
func serve_check() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.home.shut()
	for m in [1, 4]:  # two teams, then three in a loop
		game.set_mode(m)
		game.faults = 0
		var server: int = game.team(game.server)
		var score: Array = game.score.duplicate()
		game.rally = true
		game.serving = true
		game.lose(server, "test")
		check(game.faults == 1 and game.score == score, "mode %d: the first fault on a serve earns a second serve" % m)
		game.rally = true
		game.serving = true
		game.lose(server, "test")
		score[game.after(server)] += 1
		check(game.faults == 0 and game.score == score, "mode %d: the second gives the point to the team served to" % m)
	# at 10 all, a point ends the match only when it need not be won by two
	game.set_mode(1)
	for by_two in [true, false]:
		game.settings.data.win_by_two = by_two
		game.win = 11
		game.score = [10, 10]
		game.over = false
		game.rally = true
		game.serving = false
		game.receiving = false
		game.lose(1, "test")
		check(game.score == [11, 10] and game.over != by_two, "11 to 10 with win by two %s" % by_two)
		game.point += 1  # cancels what follows the point
	game.settings.data.win_by_two = true
	game.over = false
	game.score = [0, 0]
	# a toss that falls on the net is a fault
	game.set_mode(1)
	game.rally = true
	game.serving = true
	game.receiving = false
	game.last = -1
	game.touches = 2
	game.faults = 0
	game.ball.pocket = false
	game._on_net_hit(false)
	check(game.note == "Serve not struck" and game.faults == 1, "a toss that falls on the net unstruck is a fault")
	# only a fast smash slams off the net, and only on its first bounce
	for hit in [[0.9, 1, "slam"], [0.4, 1, "net"], [0.9, 0, "net"]]:
		game.rally = true
		game.serving = false
		game.receiving = false
		game.last = 0
		game.touches = hit[1]
		game.ball.heat = hit[0]
		game.ball.pocket = false
		game.show.heard.clear()
		game._on_net_hit(false)
		check(game.show.heard[0][0] == hit[2], "power %s after %d touches sounds like %s off the net" % hit)
	var was: int = game.settings.data.environment
	game.pick_map(4)
	check(game.settings.data.environment == 4, "the environment picked is remembered")
	var menu = game.home.travel
	var pick = menu.pick
	game.home.place.pressed.emit()
	var trip := []
	for k in 4:
		trip.append(pick.map)
		pick.turn(1)
	check(trip == [4, -1, 6, 1] and pick.map == 4, "the arrows go round the four places, back at the time of day chosen: %s" % [trip])
	pick.times.get_child(2).pressed.emit()
	check(pick.photo.texture != null and menu.visible and game.map == 4, "a time of day only changes the picture")
	menu.close()
	check(game.map == 5 and game.home.place.text == "Backyard · Night" and not game.settings.asking, "closing the menu goes to the place shown")
	for m in range(-2, load("res://art.gd").MAPS.size()):
		check(ResourceLoader.exists(pick.PICTURE % m), "map %d has its picture" % m)
	for row in game.settings.SPEC:
		if row[0] == "environment":
			check(row[4].has(load("res://art.gd").MAPS.size() - 1), "every environment can be remembered")
	game.pick_map(was)
	game.free()
	finished += 1


# The show: introductions, a replay, the victory shot and free roaming.
func show_check() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	while game.home.loading.visible:  # Play waits for the loading screen
		await process_frame
	for t in 2:
		game.settings.put("team_size_%d" % t, 2)
	game.settings.put("match_teams", 2)
	game.home.go("play")
	await game.home.play
	Engine.time_scale = 5
	var until := func(what: Callable) -> bool:  # waits, with a time limit
		for f in 20000:
			if what.call():
				return true
			await process_frame
		return false
	var show = game.show
	# slowed part of a tape: one sound per frame, and when the rally ended
	var reel := func(sounds: Array, over: int) -> Array:
		return range(sounds.size()).map(func(k): return [0.1, 0, 0, 0, 0, 0, [] if sounds[k] == "" else [[sounds[k], 1.0]], k < over])
	check(show.moment(reel.call(["bump", "", "smash", "net", "", "ground", ""], 6)) == Vector2i(2, 5), "an ace is slowed from the spike, off the net, to the ground")
	check(show.moment(reel.call(["smash", "net", "", "bump", "", "ground"], 6)) == Vector2i(0, 5), "so is a spike the receiver only got a hand to")
	check(show.moment(reel.call(["smash", "net", "bump", "bump", "", "ground"], 6)) == Vector2i(3, 5), "a rally dropped later is slowed from its own last touch")
	check(show.moment(reel.call(["smash", "net", "", "net", "", ""], 4)) == Vector2i(0, 4), "a ball that never comes down is slowed until the rally ends")
	check(show.moment(reel.call(["", "", "", ""], 2)) == Vector2i(2, 2), "nobody touched it: nothing is slowed")
	# a ball frozen for three ticks, then flying to the net
	var stuck := [0, 1, 1, 1, 1, 3, 5, 7, 9].map(func(x): return [0.1, Vector3(x, 0, 0), Basis.IDENTITY, x == 9, 0, 0, [], true])
	show.unstick(stuck)
	check(range(1, 9).all(func(k): return stuck[k][1].x > stuck[k - 1][1].x) and is_equal_approx(stuck[4][1].x, 1 + 2 * 12.0 / 7) and stuck[8][1].x == 9, "a big hit's pause is not in the replay, and the ball is at the net when it was")
	check(show.doing == "intro" and not game.held, "nobody can serve during the introduction")
	check(await until.call(func(): return game.music[2].playing and game.music[2].volume_linear > 0.6 and game.music[1].volume_linear == 0), "which has its own song, alone")
	check(game.music[0].stream.loop and game.music[1].stream.loop and game.music[0].stream.get_length() == game.music[1].stream.get_length(), "the two takes loop together")
	check(not game.music[2].stream.loop, "once")
	check(await until.call(func(): return show.team == 1) and game.players[1].visible and game.players[3].visible and not game.players[0].visible, "the second team follows the first, both players in the picture")
	check(await until.call(func(): return game.held), "then the match starts")
	check(await until.call(func(): return not game.music[2].playing and game.music[1].volume_linear > 0.3), "and its usual music")
	game.settings.put("music_volume", 0.1)
	game.settings.put("match_volume", 0.4)
	check(await until.call(func(): return is_equal_approx(game.music[1].volume_linear, 0.2)), "as loud as the match's own volume says")
	var Set = game.Settings
	var kept: Dictionary = Set.data.duplicate()
	Set.read({music_volume = 0.6})
	check(is_equal_approx(Set.data.match_volume, 0.6), "which starts as the one volume there used to be")
	Set.data.merge(kept, true)
	var heard := func(): return game.ambience.keys().filter(func(k): return game.ambience[k].playing and game.ambience[k].volume_linear > 0.015)
	for m in game.Art.MAPS.size():
		game.set_map(m)
		check(await until.call(func(): return heard.call() == game.ambience.keys().filter(func(k): return game.Art.MAPS[m].hear.has(k))), "%s sounds like itself" % game.Art.MAPS[m].name)
	game.set_map(game.my_map)
	check(show.doing == "" and game.players[0].human and game.players[0].visible and game.hud.visible and game.ball.visible, "with the controls and the screen back")
	for last in [false, true]:
		game.score = [game.win - 1, 0] if last else [0, 0]
		game.faults = 0
		game.toss()
		game.serving = false
		game.last = 0
		for f in 30:
			await process_frame
		var was: Vector3 = game.players[0].position
		game.lose(1, "test")
		check(await until.call(func(): return show.doing == "replay"), "a point is played back")
		check(game.players[0].position.distance_to(was) < 1.0 and game.players[0].process_mode == Node.PROCESS_MODE_DISABLED, "with the players where they were")
		if not last:
			check(await until.call(func(): return game.held) and game.players[0].human and game.players[0].process_mode == Node.PROCESS_MODE_INHERIT, "and then the next serve")
	check(await until.call(func(): return show.doing == "victory") and not game.players[1].visible, "the match ends on its winners")
	check(await until.call(func(): return show.doing == "roam") and game.players[0].human and game.players[1].visible and show.menu.visible, "who may then run about")
	game.restart()
	check(show.doing == "" and not show.menu.visible and game.held and game.score == [0, 0], "until the next match")
	game.home.open()
	check(await until.call(func(): return heard.call().is_empty()), "the home page has only its music")
	# every asset folder is credited
	var said := str(Set.CREDITS)
	for kit in DirAccess.get_directories_at("res://assets/kenney"):
		var word: String = Array(kit.trim_prefix("city-kit-").trim_suffix("-kit").split("-")).map(func(w): return w.capitalize()).reduce(func(a, b): return a + " " + b)
		check(word in said, "%s is in the credits" % kit)
	check(game.settings.tabs.has_node("Credits"), "the settings have a Credits tab")
	# the ball and net show the chosen colours
	check(game.get_node("Net").ring.mesh.material.albedo_color.is_equal_approx(Color(Set.data.gear_net_rim)), "the net starts in its colours")
	game.home.go("profile")
	var edge: float = game.home.side.get_rect().end.x
	var turns := [0]
	game.home.turned.connect(func(_by): turns[0] += 1)
	for x in [edge - 1, edge + 1]:
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.pressed = true
		wheel.position = Vector2(x, 300)
		game.home.side.get_parent().gui_input.emit(wheel)
		check(turns[0] == int(x > edge), "the wheel zooms over the picture only")
	# every row is under one header, and its pictures select it
	var keys: Array = game.home.SECTIONS.values().reduce(func(all, tab): return all + tab, []).reduce(func(all, one): return all + one[1], [])
	for r in Set.SPEC:
		if r[1] in ["Profile", "Gear"]:
			check(keys.count(r[7][0] if r.size() > 7 else r[0]) == 1, "%s is under one header" % r[0])
	var press := func(tip: String):
		for b in game.home.side.find_children("*", "Button", true, false):
			if b.tooltip_text == tip:
				b.button_pressed = not b.button_pressed
				b.pressed.emit()
	game.settings.put("look_extras", [])
	for tip in ["Headwear: Top hat", "Extras: Cape", "Extras: Medal", "Extras: Cape"]:
		press.call(tip)
	check(Set.data.look_hat == 7 and Set.data.look_extras == [11], "a picture picks, and one of several goes on and off")
	var boxes := func() -> Array:
		return game.home.side.find_children("*", "LineEdit", true, false).filter(func(e): return e.accessibility_name in ["Number", "Letter"] and e.get_parent().visible).map(func(e): return e.accessibility_name)
	game.home.show_tab("Clothes")
	check(boxes.call() == [], "a plain top has nothing to write on: %s" % [boxes.call()])
	for sort in [["Top: Jersey", "Number", "4x2", "look_number", "42", ["number-4-first", "number-2-second"]], ["Top: Varsity jacket", "Letter", "q", "look_letter", "Q", ["letter-Q"]]]:
		press.call(sort[0])
		check(boxes.call() == [sort[1]], "%s has its box: %s" % [sort[0], boxes.call()])
		for e: LineEdit in game.home.side.find_children("*", "LineEdit", true, false):
			if e.accessibility_name == sort[1]:
				e.text = sort[2]
				e.text_changed.emit(sort[2])
				check(e.text == sort[4], "the box keeps only what can be written: %s" % e.text)
		var worn: Array = Figure.pieces_of(Set.data)
		check(Set.data[sort[3]] == sort[4] and sort[5].all(func(p): return p in worn and Figure.arrays_of(p)[Mesh.ARRAY_VERTEX].size() > 0), "%s reads %s" % [sort[0], Set.data[sort[3]]])
	var swatch: ColorPickerButton = game.home.find_children("*", "ColorPickerButton", true, false)[0]
	var nearly_grey := Color.from_hsv(0.6, 0.01, 0.1)  # its hue changes when rounded for saving
	swatch.get_picker().color = nearly_grey
	swatch.get_picker().color_changed.emit(nearly_grey)
	check(swatch.get_picker().color == nearly_grey, "a colour being picked is not moved by its own saving")
	# colour rows stay visible, features can be none, undo and redo
	for tab in ["Body", "Clothes"]:
		game.home.show_tab(tab)
		for head in game.home.side.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and b.text in ["Hair", "Eyes", "Eyebrows", "Facial hair", "Headwear", "Eyewear", "Pattern", "Extras"]):
			head.button_pressed = true
			check(game.home.side.find_children("*", "ColorPickerButton", true, false).any(func(b): return b.is_visible_in_tree()), "%s always shows its colour" % head.text)
	for r in Set.SPEC:
		if r[0] in ["look_hair", "look_face", "look_brows", "look_mouth", "look_hat", "look_glasses"]:
			check("None" in r[4].values(), "%s can be none" % r[2])
	press.call("Extras: Cape")
	press.call("Extras: None")
	check(Set.data.look_extras == [], "None takes off everything worn several at a time")
	await process_frame
	var one: Dictionary = Set.look_now()
	game.home.go("random")
	await process_frame
	var two: Dictionary = Set.look_now()
	game.home.go("undo")
	await process_frame
	check(Set.look_now() == one and one != two, "undo brings the whole look back in one step")
	game.home.go("redo")
	await process_frame
	check(Set.look_now() == two, "and redo puts it on again")
	var place: Button = game.home.kept.get_child(0)
	place.pressed.emit()
	game.home.go("undo")
	Set.read(JSON.parse_string(FileAccess.get_file_as_string(Set.PATH)))
	check(Set.looks[0] == two and Set.looks[1].is_empty(), "a saved look is kept on disk")
	place.pressed.emit()
	check(Set.look_now() == two, "and is worn again with one press")
	game.home.unsave.show()
	place.get_child(-1).pressed.emit()
	game.home.unsave.answers.get_child(1).pressed.emit()
	check(Set.looks[0].is_empty() and not game.home.unsave.visible, "its cross deletes it, once asked")
	var tall: float = game.home.kept.get_combined_minimum_size().y
	for slot in game.home.kept.get_children():
		slot.pressed.emit()
	check(Set.looks.all(func(l): return not l.is_empty()) and game.home.kept.get_combined_minimum_size().y == tall, "the saved looks keep their size when all are filled")
	for i in Set.looks.size():
		Set.looks[i] = {}
		game.home.kept.get_child(i).get_child(0).stale = false
	for b in game.home.find_children("*", "ColorPickerButton", true, false):
		b.mouse_entered.emit()
		check(not b.has_meta("motion"), "a colour button does not move")
	var full: Vector2i = root.size
	root.size = Vector2i(1152, 648)
	game.settings.fit()
	# the colour popup stays on screen, and picks are added to the recent colours
	for b: ColorPickerButton in game.home.side.find_children("*", "ColorPickerButton", true, false).filter(func(c): return c.is_visible_in_tree()).slice(0, 3):
		b.get_popup().popup()
		b.pressed.emit()
		var on := Rect2(b.get_popup().position, b.get_popup().size)
		check(b.get_viewport_rect().encloses(on), "the colour popup is on the screen: %s in %s" % [on, b.get_viewport_rect()])
		b.get_picker().color_changed.emit(Color("#22ccaa"))
		b.get_popup().hide()
		b.popup_closed.emit()
		check(Set.recent.count("22ccaa") == 1, "a picked colour is kept once: %s" % [Set.recent])
	# a slider saves at the end of a drag, and at once when moved by key
	var knob: HSlider = game.settings.find_children("*", "HSlider", true, false)[0]
	var written := func(): return FileAccess.get_file_as_string(Set.PATH)
	var at_first: String = written.call()
	knob.drag_started.emit()
	knob.value = knob.min_value if knob.value != knob.min_value else knob.max_value
	check(written.call() == at_first, "nothing is saved during a drag")
	knob.drag_ended.emit(true)
	var dragged: String = written.call()
	check(dragged != at_first, "the end of the drag saves")
	knob.value += knob.step if knob.value == knob.min_value else -knob.step
	check(written.call() != dragged, "a key press saves")
	# the interface scales down in small windows, and up past 1080p
	for size in [[Vector2i(800, 450), 450.0 / 680], [Vector2i(640, 480), 640.0 / 1152], [Vector2i(1920, 1080), 1.0], [Vector2i(3840, 2160), 2.0]]:
		root.size = size[0]
		game.settings.fit()
		check(absf(root.content_scale_factor - size[1]) < 0.001 and root.get_visible_rect().size.x >= 1151 and root.get_visible_rect().size.y >= 679, "%s: drawn at %.2f, room for %s" % [size[0], root.content_scale_factor, root.get_visible_rect().size])
	root.size = full
	game.settings.fit()
	game.home.show_tab("Gear")
	check(game.gearing and game.get_node("Net").visible and game.ball.visible and not game.players[0].visible, "the ball and net have the stage on their tab")
	for pick in [["gear_ball_colour", "#408cf2"], ["gear_ball_marks", "#f5f5f0"], ["gear_ball_style", 3], ["gear_net_rim", "#f273b3"], ["gear_net_cords", "#f5f5f0"], ["gear_net_legs", "#945ce6"]]:
		game.settings.put(pick[0], pick[1])
	await process_frame
	await process_frame
	var ink: Image = game.ball.get_node("Mesh").mesh.material.albedo_texture.get_image()
	var blue := 0
	for x in range(0, 256, 8):
		for y in range(8, 120, 8):
			blue += int(ink.get_pixel(x, y).b > 0.7 and ink.get_pixel(x, y).r < 0.6)
	check(blue > 150 and blue < 448, "a blue ball with dots")
	check(game.get_node("Net").ring.mesh.material.albedo_color.is_equal_approx(Color("#f273b3")) and game.get_node("Net").black[0].mesh.material.albedo_color.is_equal_approx(Color("#945ce6")), "and a net in its colours")
	game.home.go("main")
	check(not game.gearing and game.players[0].visible and game.get_node("Net").position == Vector3.ZERO and game.get_node("Net").visible and game.ball.visible, "and all goes back to the court")
	game.home.go("quit")
	check(game.home.sure.visible and root.gui_get_focus_owner().text == "Stay", "the X asks first")
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	check(await until.call(func(): return not game.home.sure.visible) and game.home.visible, "and Esc is a no")
	Engine.time_scale = 1
	game.free()
	finished += 1


func off_net(from: Vector3, at: Vector3, spin: Vector2, speed := 14.0) -> Dictionary:
	var b = Ball.new()
	var out := {}
	b.position = from
	at.y = Ball.NET_TOP + Ball.R
	if from.x == at.x:
		b.live = true
	else:
		b.spike(at, speed)
	b.spin = spin
	var vin := Vector3.ZERO
	b.net_hit.connect(func(_rim): out.vel = b.vel)
	for i in 300:
		if not b.in_net:
			vin = b.vel
		b.step(1.0 / 60)
		if out.has("vel"):
			break
	out.keep = Vector2(out.vel.x, out.vel.z).length() / maxf(Vector2(vin.x, vin.z).length(), 0.001)
	out.lift = out.vel.y / -vin.y
	out.curve = b.curve.length()
	out.pocket = b.pocket
	b.free()
	return out


# Bots play a short match; it has to finish, with serves returned.
func bot_match(mode: int, win: int) -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame  # wait for the scene
	game.home.shut()  # the home page pauses the game
	game.add_bot(0)
	game.set_mode(mode)
	game.win = win
	var seen := {"net": 0, "rally": 0, "rallies": [], "ends": {}, "was": true, "touches": [0, 0, 0, 0], "t": 0}
	game.ball.net_hit.connect(func(rim):
		seen.net += int(not rim)
		seen.rally += int(not rim))
	Engine.time_scale = 10  # physics ticks scale too, to stay at 1/60 s
	Engine.physics_ticks_per_second = 600
	Engine.max_physics_steps_per_frame = 100
	for i in 60000:
		await physics_frame
		if seen.was and not game.rally:  # a rally ended
			seen.rallies.append(seen.rally)
			seen.rally = 0
			var why: String = game.note
			seen.ends[why] = seen.ends.get(why, 0) + 1
		seen.was = game.rally
		if game.touches < seen.t and not game.held:  # a possession ended on the net
			seen.touches[seen.t] += 1
		seen.t = game.touches
		if game.over:
			break
	Engine.time_scale = 1
	var points := 0
	for s in game.score:
		points += s
	print("%s bot match: score %s, %d clean net hits over %d points" % [["", "1v1", "2v2", "", "1v1v1", "2v2v2", "", "2v1"][mode], game.score, seen.net, points])
	print("  net hits per rally: %s\n  rallies ended by: %s\n  returns made with 1, 2, 3 touches (a serve counts as 3): %s" % [seen.rallies, seen.ends, seen.touches.slice(1)])
	check(game.score.size() == (3 if mode in [4, 5] else 2), "one score per team")
	check(mode != 2 or seen.touches[2] + seen.touches[3] > 0, "2v2 bots pass to each other before spiking")
	check(game.over, "bot match finishes")
	check(seen.net > points, "some serves are returned")
	game.free()
	finished += 1


# Balls into the body, training presets, freeplay keys and the pause menu.
func practice_check() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.home.go(6)
	check(game.drill.training and game.freeplay and game.players[1].visible, "training starts in freeplay with the coach on court")
	check(game.players[1].wear == game.drill.COACH, "who is dressed as the coach")
	for i in game.drill.PRESETS.size():
		game.drill.train(i)
		game.restart()
		var flew: bool = game.drill.cfg.get("feed", "") == ""  # no feed: the player serves it
		for f in 240:
			await physics_frame
			flew = flew or (game.ball.live and not game.held)
		check(flew, "the preset '%s' puts a ball in the air" % game.drill.title)
	game.drill.train(1)
	game.last = 0
	game.drill.landed(game.drill.ring.position, true)
	check(game.drill.hits == 1, "a clean landing in the ring counts")
	game.home.go(0)
	check(not game.players[1].visible and game.in_zone(), "freeplay has no coach and no serving zone")
	check(game.players[1].wear == game.settings.bots[0].look, "and the bot has its own clothes back")
	game.players[0].position = Vector3(3, 0, 4)
	game.streak = 5
	game.toss()
	game.recall()
	check(game.held and game.streak == 5 and game.players[0].position == Vector3(3, 0, 4), "R in freeplay brings the ball back and changes nothing else")
	# in freeplay a dead ball and the player stay where they are
	var press := func(what: String, down: bool):
		var e: Variant = InputEventMouseButton.new() if what == "hit" else InputEventKey.new()
		if what == "hit":
			e.button_index = MOUSE_BUTTON_LEFT
		else:
			e.keycode = KEY_R
			e.physical_keycode = KEY_R
		e.pressed = down
		game._unhandled_input(e)
	game.toss()
	game.ball.position = Vector3(6, 0.3, 4)
	game.ball.vel = Vector3.ZERO
	for f in 150:
		await physics_frame
	check(not game.held and not game.ball.live and game.rally and game.players[0].position == Vector3(3, 0, 4), "a dropped ball in freeplay ends nothing and moves nobody")
	press.call("hit", true)
	press.call("hit", false)
	check(not game.held, "a ball out of reach is not picked up")
	game.players[0].position = Vector3(5, 0, 4)
	press.call("hit", true)
	check(game.held and game.charging == 0 and game.players[0].position == Vector3(5, 0, 4), "one close by is")
	press.call("hit", false)
	press.call("R", true)
	for f in 40:
		await physics_frame
	press.call("R", false)
	check(game.held and game.players[0].position.is_equal_approx(Vector3(0, 0, 3)), "holding R goes back to the start")
	for f in 5:  # no touch limit in freeplay
		game.held = false
		game.ball.live = true
		game.ball.position = game.players[0].position + Vector3(0.3, 1.6, 0)
		game.cool = 0.0
		game.since_net = 9.0
		check(game.hit(0, false, Vector3(2, 0.1, 3), 0.3) and game.rally, "touch %d in freeplay" % (f + 1))
	# a spinless shot lands exactly at the aim
	for spike in [false, true]:
		game.recall()
		game.held = false
		game.ball.live = true
		game.ball.position = game.players[0].position + Vector3(1.0, 2.3, 0.4)
		game.ball.vel = Vector3.ZERO
		game.cool = 0.0
		var to := Vector3(0.3, Ball.NET_TOP + Ball.R, -0.2) if spike else Vector3(-4, Ball.R, 3)
		game.hit(0, spike, to, 0.5)
		var miss := 99.0
		for f in 1200:
			game.ball.step(1.0 / 480)
			miss = minf(miss, game.ball.position.distance_to(to))
		check(miss < 0.03, "the player's %s arrives where it was aimed (missed by %.3f m)" % ["spike" if spike else "bump", miss])
	# two taps of any one movement key sprint until it is let go
	var runner = game.players[0]
	for key in ["up", "down", "left", "right"]:
		for other in [key, "up" if key != "up" else "left"]:
			runner.stamina = 1.0
			for step in [[other, true], [other, false], [key, true]]:
				var e := InputEventKey.new()
				e.physical_keycode = game.settings.binds[step[0]]
				e.pressed = step[1]
				Input.parse_input_event(e)
				Input.flush_buffered_events()
				await physics_frame
				await physics_frame
			check(runner.sprint == (other == key), "%s then %s: sprint %s" % [other, key, runner.sprint])
			var up := InputEventKey.new()
			up.physical_keycode = game.settings.binds[key]
			Input.parse_input_event(up)
			Input.flush_buffered_events()
			await physics_frame
			await physics_frame
			check(not runner.sprint, "letting go of %s ends the sprint" % key)
			runner.tapped = ["", 0]
	# a ball past the head or the shoulder can still be played; one at the chest cannot
	for at in [[Vector3(0, 1.9, 0), false], [Vector3(0.45, 1.2, 0), false], [Vector3(0.2, 1.1, 0), true], [Vector3(0, 1.5, 0), true]]:
		game.recall()
		game.held = false
		game.ball.live = true
		game.turn = 0
		game.touches = 0
		game.fresh = true
		game.ball.position = runner.position + at[0]
		game.body_contact(0)
		check((runner.stagger > 0) == at[1], "a ball at %s bounces off the body: %s" % at)
		runner.stagger = 0.0
	# letting go of the button during a pause or in another window drops the shot, or the toss
	for lost in [func(): game.pause.toggle(); game.pause.pick(""), func(): root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)]:
		game.recall()
		game.charging = 1
		lost.call()
		check(game.charging == 0, "a shot is dropped")
		game.tossing = true
		lost.call()
		check(not game.tossing and game.held, "a toss is dropped, the ball still in hand")
		game.homing = 0.5
		game.players[0].crouch = 0.5
		lost.call()
		check(game.homing <= 0 and game.players[0].crouch == 0, "so are a held restart key and a loaded jump")
	# being hit by the ball stops movement and hitting for a moment
	var hurt = game.players[0]
	game.recall()
	game.held = false
	game.ball.live = true
	game.turn = 0
	game.touches = 0
	game.fresh = true
	game.ball.position = hurt.position + Vector3(0, 1.0, -0.2)
	game.ball.vel = Vector3(0, 0, 12)
	game.body_contact(0)
	var stood: Vector3 = hurt.position
	hurt.human = false
	hurt.move = Vector2(1, 0)
	game.cool = 0.0
	game.ball.position = hurt.position + Vector3(0, 2.0, 0)
	check(hurt.stagger > 0 and not game.hit(0, false, Vector3(3, 0, 3), 0.5), "a player struck by the ball cannot hit it while staggered")
	for f in 20:
		await physics_frame
	check(hurt.position.distance_to(stood) < 0.01, "nor move")
	for f in 55:
		await physics_frame
	check(hurt.position.distance_to(stood) > 0.3, "and is free again after it")
	hurt.move = Vector2.ZERO
	hurt.human = true
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	game.settings._input(esc)
	check(game.pause.visible and not game.settings.visible and paused, "Esc in a game opens the pause menu, not the settings")
	game.pause.pick("settings")
	check(game.settings.visible and not game.pause.visible, "the pause menu opens the settings")
	game.settings.toggle()
	check(game.pause.visible and paused, "closing those settings comes back to the pause menu")
	game.pause.pick("")
	check(not game.pause.visible and not paused, "Resume closes it and the game runs again")
	# matches restart only from the pause menu, after confirming
	game.home.open()
	game.home.go(2)
	game.score = [3, 2]
	var r := InputEventKey.new()
	r.physical_keycode = game.settings.binds.restart
	r.pressed = true
	game._unhandled_input(r)
	check(game.score == [3, 2], "R does nothing in a match")
	game.pause.toggle()
	for what in ["home", "quit"]:
		game.pause.pick(what)
		check(game.pause.sure[what].visible and game.pause.visible and not game.demo, "%s asks first" % what)
		game.pause.sure[what].hide()
	game.pause.pick("restart")
	check(game.pause.sure.restart.visible and paused and root.gui_get_focus_owner().text == "Keep playing", "Restart asks first")
	Input.parse_input_event(esc)
	for f in 3:
		await process_frame
	check(not game.pause.sure.restart.visible and game.pause.visible and paused and game.score == [3, 2], "Esc is a no, back to the pause menu")
	game.pause.pick("restart")
	game.pause.sure.restart.answers.get_child(1).pressed.emit()
	check(game.score == [0, 0] and not game.pause.visible and not paused and not game.settings.asking, "a yes starts the match again")
	game.over = true
	game.pause.toggle()
	game.pause.pick("home")
	check(not game.pause.visible and game.demo, "a finished match is left without asking")
	game.free()
	finished += 1


# Touches alternate in 2v2 but not in 1v1, and the serve rotates.
# Lessons with a target are passed by real shots: the coach feeds, the player stands on the marker and spikes.
func lesson_shots(game: Node, steps: Array) -> void:
	var me: Node3D = game.players[0]
	for i in steps.size():
		var set_up: Dictionary = steps[i].drill
		if not (set_up.has("line") or set_up.has("high") or set_up.has("after")):
			continue
		game.serve()
		game.tutorial = i
		game.done = 0
		game.read(99)
		var ring: Node3D = game.drill.ring
		if set_up.has("after"):
			await physics_frame
			check(not ring.visible, "%s: no ring at first" % steps[i].name)
			game.done = set_up.after
		var before: int = game.done
		for f in 400:  # until the ball is fed and comes down to hitting height
			await physics_frame
			me.position = game.drill.drop * Vector3(1, 0, 1) + Vector3.UP * me.position.y
			if set_up.has("high") and game.ball.live and me.position.y == 0 and game.ball.land_time() < 0.85:
				me.vy = 5.5
			var off: float = game.ball.position.distance_to(me.position + Vector3.UP * game.SWEET_UP)
			if game.ball.live and game.ball.vel.y < 0 and off < 0.6 and (me.position.y > 0.3 or not set_up.has("high")):
				break
		check(game.ball.live, "%s: the coach's ball can be met" % steps[i].name)
		check(ring.visible == set_up.has("target"), "%s: the ring shows when it should" % steps[i].name)
		# tries shots on a copy of the ball, then plays the one that lands nearest the ring
		var best := [99.0, Vector3.ZERO, 0.5, Vector2.ZERO]
		if set_up.has("target"):
			var timing: float = (1 - 0.35 * game.ball.position.distance_to(me.position + Vector3.UP) / game.REACH) * lerpf(0.7, 1.0, me.stamina)
			for turn in 32 if set_up.has("after") else 1:  # 16 ways round, near the middle of the net and further out
				for power in range(1, 11):
					for spin in [Vector2(1, 0), Vector2(-1, 0)] if set_up.has("after") else [Vector2.ZERO]:
						var copy := Ball.new()
						copy.position = game.ball.position
						var aim := Vector3(0.25 + 0.3 * (turn % 2), 0, 0).rotated(Vector3.UP, turn * TAU / 32) if set_up.has("after") else Vector3.ZERO
						copy.spike(aim + Vector3.UP * (Ball.NET_TOP + Ball.R), game.spike_speed(power / 10.0 * timing, copy.position.y))
						copy.spin = spin
						copy.shape = game.contact(0)
						for t in 400:
							if copy.live:
								copy.step(1.0 / 60)
						var miss: float = ((copy.position - ring.position) * Vector3(1, 0, 1)).length()
						if miss < best[0]:
							best = [miss, aim, power / 10.0, spin]
						copy.free()
			check(best[0] < 1.6, "%s: the ring can be reached, by %.1f m at best" % [steps[i].name, best[0]])
		check(game.hit(0, true, best[1], best[2], 1.0, best[3]), "%s: the ball is struck" % steps[i].name)
		for f in 400:
			if game.done > before or game.tutorial != i or not game.ball.live:
				break
			await physics_frame
		check(game.done > before or game.tutorial == i + 1, "%s: a real shot counts" % steps[i].name)


# Saves survive a crash, damage and the move from the older folder.
func save_check(saved: Object) -> void:
	var path: String = saved.PATH
	var old := OS.get_data_dir().path_join("%s/app_userdata/Spike Up!/settings.json" % ("godot" if OS.has_feature("linux") else "Godot"))
	var wipe := func():
		for end in ["", ".bak", ".new", ".bad", ".bak.bad"]:
			DirAccess.remove_absolute(path + end)
	wipe.call()
	saved.read(null)
	saved.data.player_name = "First"
	saved.best = 12
	saved.save()
	saved.data.player_name = "Second"
	saved.save()
	saved.read(null)
	saved.load_data()
	check(saved.data.player_name == "Second" and saved.best == 12, "the profile and the best streak come back")
	FileAccess.open(path, FileAccess.WRITE).store_string('{"player_name": "Seco')
	saved.load_data()
	check(saved.data.player_name == "First" and FileAccess.file_exists(path + ".bad"), "a damaged save falls back to the one before, and is put aside")
	saved.save()
	saved.load_data()
	check(saved.data.player_name == "First" and FileAccess.file_exists(path), "and saving works again after it")
	DirAccess.remove_absolute(path)
	saved.save()
	DirAccess.rename_absolute(path, path + ".bak")  # as left by a crash between the two renames
	saved.load_data()
	check(saved.data.player_name == "First", "a save cut off half way loses nothing")
	wipe.call()
	DirAccess.make_dir_recursive_absolute(old.get_base_dir())
	FileAccess.open(old, FileAccess.WRITE).store_string('{"player_name": "Mover", "look_hat": 7}')
	saved.load_data()
	check(saved.data.player_name == "Mover" and saved.data.look_hat == 7 and FileAccess.file_exists(path) and FileAccess.file_exists(old), "a profile from the older folder is copied over")
	saved.data.player_name = "Moved"
	saved.save()
	saved.load_data()
	check(saved.data.player_name == "Moved", "once only: later saves are not replaced by it")
	DirAccess.remove_absolute(old)
	wipe.call()
	# keys: an action missing from the save must not disturb the player's own keys
	var keys := {"up": KEY_I, "sprint": KEY_CTRL, "jump": KEY_J}
	for row in saved.BINDS:
		if row[0] != "dive" and not keys.has(row[0]):
			keys[row[0]] = row[2]
	saved.read({"binds": keys, "binds_v": 4})
	var now: Array = saved.binds.values()
	check(keys.keys().all(func(k): return saved.binds[k] == keys[k]), "the player's keys stay when a new action's default is taken")
	check(saved.binds.dive != 0 and now.all(func(k): return now.count(k) == 1), "and the new action gets a key of its own, got %s" % saved.binds.dive)
	saved.read({"binds": {"up": KEY_W, "down": KEY_W}, "binds_v": 4})
	check(saved.binds.up == KEY_W and saved.binds.down == KEY_S, "a key saved twice keeps its first action")
	saved.read(null)
	saved.save()


func rules_check() -> void:
	var heard: Dictionary = load("res://sfx.gd").all()
	for key in load("res://sfx.gd").NAMES:
		check(heard.has(key) and heard[key].streams_count > 1, "sound %s has its recordings, more than one" % key)
	check(heard.kickoff.get_stream(0).get_length() > heard.whistle.get_stream(0).get_length() + 0.4, "the match starts on a longer whistle than a point ends on")
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.home.shut()
	game.settings.rebind("jump", KEY_W)  # swaps with the action that had the key
	check(game.settings.binds.jump == KEY_W and game.settings.binds.up == KEY_SPACE, "rebinding swaps a key already in use")
	game.settings.rebind("jump", KEY_SPACE)
	var mine := [1.73, 0.62, -0.9]  # a double tap on a camera key restores its saved value
	game.cam.wheel = mine[0]
	game.cam.tilt = mine[1]
	game.cam.pan = mine[2]
	game.settings.keep_view.emit()
	game.cam.wheel = 0.6
	game.cam.tilt = 1.2
	game.cam.pan = 2.0
	for k in 3:
		var key := InputEventKey.new()
		key.physical_keycode = game.settings.binds[["zoom", "tilt", "pan"][k]]
		key.pressed = true
		game.cam._unhandled_input(key)
		var now: Array = [game.cam.wheel, game.cam.tilt, game.cam.pan]
		check(not is_equal_approx(now[k], mine[k]), "one tap of a camera key leaves the view alone")
		game.cam._unhandled_input(key)
		now = [game.cam.wheel, game.cam.tilt, game.cam.pan]
		check(absf(now[k] - mine[k]) < 0.01, "two taps go back to the saved view, got %s" % [now])
	# middle mouse orbits the player and returns on release
	var hub: Node3D = game.players[0]
	var middle := func(down: bool):
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_MIDDLE
		e.button_mask = MOUSE_BUTTON_MASK_MIDDLE if down else 0
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	for f in 60:
		game.cam.follow(0.05)
	var normal: Vector3 = game.cam.position
	middle.call(true)
	var sights := []
	for f in 40:
		var e := InputEventMouseMotion.new()
		e.relative = Vector2(26, 0)
		game.cam._unhandled_input(e)
		game.cam.follow(0.05)
		if f >= 10:
			sights.append(game.cam.position - hub.seen())
			check(absf(sights[-1].length() - sights[0].length()) < 0.01 and game.cam.is_position_in_frustum(hub.seen() + Vector3.UP), "the free camera keeps its distance and the player in view")
	check(sights.map(func(p): return p.x).min() < -2 and sights.map(func(p): return p.x).max() > 2, "and goes all the way round")
	middle.call(false)
	for f in 60:
		game.cam.follow(0.05)
	check(game.cam.position.distance_to(normal) < 0.3, "let go, the view of play comes back: %.2f off" % game.cam.position.distance_to(normal))
	# movement is drawn between ticks, teleports are not
	check(Ball.between(Vector3.ZERO, Vector3(0.5, 0, 0)).x <= 0.5 and Ball.between(Vector3.ZERO, Vector3(4, 0, 0)).x == 4, "a step is drawn part-way, a jump to a new place is not")
	var home_map: int = game.map
	for m in range(-1, game.Art.MAPS.size()):
		game.map = m
		var ground: String = {beach = "_sand", backyard = "_grass"}.get(game.Art.MAPS[m].place if m >= 0 else "", "_gym")
		check(["step", "land", "flop"].all(func(k): return game.underfoot(k) == k + ground) and game.underfoot("ground") == "ground", "map %d: feet and bodies sound like its ground, the ball like itself" % m)
	game.map = home_map
	var walker: Node3D = game.players[1]
	# after walking, the body is square and the shoes are flat
	var fig: Node3D = walker.vis
	var was_on: int = game.brains[1].process_mode
	game.brains[1].process_mode = Node.PROCESS_MODE_DISABLED
	walker.position = Vector3(6, 0, 0)
	# a running foot is flat for a moment and does not slide
	var flat_for := 0
	var after := preload("res://tools/figcheck.gd").After.new()
	after.process_priority = 100
	root.add_child(after)
	var skid := 0.0
	var last_at := [Vector3.INF, Vector3.INF]
	for f in 90:
		walker.move = Vector2(0, 1 if f < 45 else -1)
		await after.posed  # the pose as drawn
		for i in 2:
			var shoe_on: Transform3D = fig.global_transform * fig.fit * fig.sk.get_bone_global_pose(fig.shoe[i]) * fig.sk.get_bone_global_rest(fig.shoe[i]).affine_inverse() * fig.unfit
			var ends: Array = fig.SOLE.map(func(p): return shoe_on * (p * Vector3(i * 2 - 1, 1, 1)))
			var down: bool = f > 15 and fig.step[i] >= 1 and ends.all(func(p): return absf(p.y) < 0.02)  # planted
			flat_for += int(down)
			if down and last_at[i] != Vector3.INF:
				skid = maxf(skid, last_at[i].distance_to(ends[0]))
			last_at[i] = ends[0] if down else Vector3.INF
	check(flat_for > 25 and skid < 0.03, "a running foot is planted flat and does not skid: flat in %d of 148, %.3f moved" % [flat_for, skid])
	for side in [1, -1, 0]:
		for f in 90:
			var way := Vector3.FORWARD.rotated(Vector3.UP, fig.face + 1.7 * side)
			walker.move = Vector2(way.x, way.z) * absi(side)
			await physics_frame
	check(absf(fig.toe) < 0.1, "a change of direction does not leave the body turned, got %.2f" % fig.toe)
	# standing feet stay flat during gestures
	for doing in ["nothing", "spike", "bump", "flick"] + range(fig.CHEERS) + ["slump"]:
		var tilted := 0.0
		var slid := 0.0
		var was := [Vector3.INF, Vector3.INF]
		if doing is int or doing == "slump":
			fig.react(doing is int)
			fig.variant = doing if doing is int else 2
		var began: float = fig.clock
		while fig.clock - began < 1.35:
			walker.charge = 1.0 if doing is String and doing in ["spike", "bump"] else 0.0
			game.spiking = doing is String and doing == "spike"
			walker.poised = doing is String and doing == "flick"
			await process_frame
			for i in 2:
				var on: Transform3D = fig.transform * fig.fit * fig.sk.get_bone_global_pose(fig.shoe[i]) * fig.sk.get_bone_global_rest(fig.shoe[i]).affine_inverse() * fig.unfit
				var corners: Array = fig.SOLE.map(func(p): return on * (p * Vector3(i * 2 - 1, 1, 1)))
				tilted = maxf(tilted, corners.map(func(p): return p.y).max() - corners.map(func(p): return p.y).min())
				if fig.clock - began > 0.85:  # already in its stance
					if not (doing is int and doing in [0, 2, 6]):  # these jump
						tilted = maxf(tilted, absf(corners[0].y))
						slid = maxf(slid, was[i].distance_to(corners[0]) if was[i] != Vector3.INF else 0.0)
				was[i] = corners[0]
		check(tilted < 0.01 and slid < 0.005, "standing and doing %s, the shoes are flat and still: %.3f off, %.3f moved" % [doing, tilted, slid])
	walker.poised = false
	game.spiking = true
	game.brains[1].process_mode = was_on
	walker.position = Vector3(0.5, 0, 0)  # placed inside the net, the player is pushed out
	await physics_frame
	await physics_frame
	check(Vector2(walker.position.x, walker.position.z).length() >= 0.9, "nobody stands inside the net")
	# stamina recovers only when back on the feet
	walker.position = Vector3(5, 0, 0)
	walker.stamina = 0.6
	walker.move = Vector2(1, 0)
	walker.dive = true
	walker._physics_process(1.0 / 60)
	walker.dive = false
	var leapt := 0.0
	var dived_from: Vector3 = walker.position
	while walker.diving > 0:
		await process_frame
		leapt = maxf(leapt, walker.vis.rig.position.y)
	check(leapt > 0.75 and walker.position.y == 0, "a dive leaves the ground, to look at: the body up to %.2f" % leapt)
	var landed: Vector3 = walker.position
	check(absf(landed.distance_to(dived_from) - 3.5) < 0.6, "a dive flies about 3.5 m: %.2f" % landed.distance_to(dived_from))
	while walker.skidding > 0:
		await process_frame
	check(absf(walker.position.distance_to(landed) - 0.9) < 0.3 and walker.recover > 0, "and skids on a little: %.2f" % walker.position.distance_to(landed))
	check(walker.vis.rig.rotation.x < -0.9, "on its belly: leaning %.2f" % walker.vis.rig.rotation.x)
	var left: float = walker.stamina
	check(walker.recover > 0 and left < 0.31, "a dive costs stamina")
	while walker.recover > 0:
		check(walker.stamina == left, "none of it comes back on the ground")
		walker._physics_process(1.0 / 60)
	walker._physics_process(1.0 / 60)
	check(walker.stamina > left, "it does once up again")
	# a bot shows a flick before it swings
	var mind = game.brains[1]
	game.rally = true
	game.held = false
	game.serving = false
	game.turn = game.team(1)
	game.last = game.partner(1)
	game.ball.position = Vector3(1.5, 4, 0)
	game.ball.live = true
	walker.position = Vector3(1.5, 0, 0)
	mind.seen = game.turn
	mind.plan = 3
	for touch in [1, 2]:
		game.touches = touch
		mind._physics_process(1.0 / 60)
		check(walker.poised == (touch == 2), "a bot's flick is announced, on its last touch")
	game.set_mode(1)
	# flick limits: less turn from the serve line, never straight back, slower when sharper
	var back := Vector3(1, 0, 0)  # straight back at a hitter on +x
	check(game.flick(Vector3(2.0, 0, 0), back).angle_to(Vector3(-1, 0, 0)) < deg_to_rad(90), "a flick from the serve line turns less than one at the rim")
	var sharp: Vector3 = game.flick(Vector3(0.8, 0, 0), back)
	check(absf(sharp.angle_to(Vector3(-1, 0, 0)) - deg_to_rad(155)) < 0.01 and sharp.length() < 0.85 and sharp.length() > 0.75, "a flick at the rim stops at 155 degrees, never straight back, and loses a fifth of its pace")
	check(game.flick(Vector3(0.8, 0, 0), back, 0.5).angle_to(Vector3(-1, 0, 0)) < deg_to_rad(130), "a mistimed flick turns less")
	check(game.in_zone(), "the server starts inside the serving zone")
	game.players[game.server].position = Vector3(9, 0, -9)
	check(not game.in_zone(), "far away is outside the serving zone")
	game.restart()
	# the home page runs bots and then restores the player
	game.home.open()
	check(game.demo and not game.players[0].human, "the home page runs the game as b-roll")
	game.home.go(3)
	check(not game.demo and game.tutorial == 0 and game.page == 0 and game.map == -1, "the tutorial starts on the training ground, with the first lesson to read")
	# no input until the lesson has been read
	var me: Node3D = game.players[0]
	var key := InputEventKey.new()
	key.physical_keycode = game.settings.binds.right
	key.pressed = true
	Input.parse_input_event(key)
	var from := me.position
	for f in 20:
		await physics_frame
	check(me.position.distance_to(from) < 0.01, "the player cannot move while a lesson is being read")
	game.learn("way")
	check(game.done == 0, "nothing counts while a lesson is being read")
	game.read(game.page - 1)
	check(game.page == 0, "there is no sentence before the first")
	while game.page >= 0:
		game.read(game.page + 1)
	for f in 20:
		await physics_frame
	check(me.position.distance_to(from) > 0.5, "the player can move once the lesson is read")
	key.pressed = false
	Input.parse_input_event(key)
	# every lesson can be read and passed
	var steps: Array = load("res://tutorial.gd").STEPS
	for i in steps.size() - 1:
		check(game.tutorial == i and (i == 0 or game.page == 0), "lesson %d opens with its reading" % (i + 1))
		game.read(99)
		for mark in steps[i].todo:
			game.learn("net" if mark != "net" else "way")  # other marks do not count
			game.learn(mark)
	check(game.tutorial == steps.size() - 1 and game.page == 0, "the tutorial can be played through to its last lesson")
	await lesson_shots(game, steps)
	# a lesson waits for its ball to land
	game.tutorial = 2
	game.done = 0
	game.read(99)
	game.held = true
	game.toss()
	check(game.tutorial == 2 and game.page < 0, "the toss lesson is still going while the toss is in the air")
	game._on_grounded()
	check(game.tutorial == 3 and game.page == 0, "it ends when the ball comes down")
	# the jump lesson needs an airborne hit
	game.tutorial = 8
	game.done = 0
	game.read(99)
	for high in [0.0, 1.0]:
		me.position = Vector3(0, high, 3)
		game.ball.position = me.position + Vector3.UP * 2.1
		game.ball.vel = Vector3.ZERO
		game.ball.live = true
		game.held = false
		game.rally = true
		game.touches = 1
		game.last = -1
		game.cool = 0.0
		check(game.hit(0, true, Vector3(0, 0.3, 0), 0.5) and game.done == int(high > 0), "a spike %s counts as a jump spike" % ("in the air" if high > 0 else "from the ground does not"))
	me.position.y = 0
	# the flick lesson's set lands inside the serve line
	game.tutorial = 11
	game.recall()
	game.read(99)
	game.drill.feed()
	var b: Node3D = game.ball
	check(b.live and not game.held, "the flick lesson's coach feeds")
	var low := false
	for f in 400:
		b.step(1.0 / 60)
		if b.vel.y < 0 and b.position.y < 2.6 and not low:
			low = true
			check(game.in_ring(b.position), "the flick lesson's set is inside the serve line at hitting height")
		if b.position.y < 0.4:
			break
	check(low and game.in_ring(b.position) and game.in_ring(game.drill.marker.position), "the flick lesson's set lands inside the serve line, by its marker")
	game.home.open()
	game.home.go(1)
	check(game.tutorial == -1 and game.page == -1 and me.human and game.map == game.my_map, "a match leaves the tutorial")
	var view: int = game.settings.data.camera_focus
	for i in 3:
		game.settings.cycle("camera_focus")
	check(game.settings.data.camera_focus == view, "three presses of the camera key come back round")
	game.ball.curve = Vector3(14, 0, 0)  # leftover spin is cleared by a toss
	game.ball.wobble = 45.0
	game.toss()
	check(game.ball.curve == Vector3.ZERO and game.ball.wobble == 0.0, "a toss clears old spin")
	for mode in [1, 2]:
		game.set_mode(mode)
		var results := []
		for who in [0, 0, 2, 2]:  # the player twice, then the partner twice
			game.held = false
			game.serving = false
			game.turn = 0
			game.cool = 0.0
			game.ball.live = true
			game.ball.position = game.players[who].position + Vector3.UP
			if results.size() == 0:
				game.touches = 0
			var ok: bool = game.hit(who, false, Vector3(2, 0, 2), 0.3)
			results.append([ok, game.rally, game.score[1]])
		if mode == 1:
			check(results[1] == [true, true, 0], "1v1: the same player may touch twice in a row")
		else:
			check(results[0] == [true, true, 0], "2v2: a first touch is fine")
			check(results[1] == [true, false, 1], "2v2: the same player twice in a row loses the point")
	# serve rotation
	game.set_mode(2)
	var order := []
	var places := []
	for loser in [1, 1, 0, 1, 0, 1, 0]:  # team 0 wins twice, then points alternate
		order.append(game.server)
		places.append(game.players[game.server].position)
		check(places[-1].distance_to(-game.players[1 - game.team(game.server)].position) < 0.01
			or places[-1].distance_to(-game.players[game.partner(1 - game.team(game.server))].position) < 0.01, "the server stands opposite a receiver")
		game.rally = true
		game.serving = false
		game.lose(loser, "test")
		game.serve()
	check(order == [0, 0, 0, 1, 2, 3, 0], "serve order rotates through all four players, got %s" % [order])
	check(places[0].distance_to(places[1]) > 1 and places[1].distance_to(places[2]) > 1, "a server who wins the point switches places with their partner")
	check(game.score == [4, 3], "points go to the other team, got %s" % [game.score])
	# match set-up: teams, bot levels and names
	var keys := ["match_teams", "team_size_0", "team_size_1", "team_size_2"]
	var was: Array = keys.map(func(k): return game.settings.data[k]) + [game.settings.bots[0].skill, game.settings.bots[2].skill]
	game.home.open()
	for k in 4:
		game.settings.put(keys[k], [3, 2, 2, 2][k])
	game.settings.set_bot(0, 0)
	game.settings.set_bot(2, 2)
	check(game.brains[1].skill == 1, "the b-roll's bots play at normal whatever the set-up says")
	while game.home.loading.visible:
		await process_frame
	game.home.go("play")
	await game.home.play
	check(game.show.doing == "intro" and not game.players[1].visible, "Play introduces the teams, the first one first")
	check(game.sizes == [2, 2, 2] and game.n == 6 and game.brains[1].skill == 0 and game.brains[3].skill == 2, "the match set-up starts 2v2v2 with each bot at its own level")
	check(game.WHO[3] == game.settings.bots[2].name and game.names()[1] == "%s & %s" % [game.WHO[1], game.WHO[4]], "the bots' names are the set-up's")
	check(game.home.sides.all(func(s): return s[0].visible and s[1].get_children().filter(func(c): return c.visible).size() == 2), "three teams of two show two players each")
	game.home.open()
	game.home.go("local")
	await create_timer(0.5, true, false, true).timeout  # the panel slides
	var window: Vector2i = root.size
	for size in [Vector2i(1152, 648), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(3840, 2160), Vector2i(1280, 1024), Vector2i(1024, 768)]:
		root.size = size
		for f in 30:
			await process_frame
		var page: Control = game.home.pages.local
		var within: Rect2 = game.home.col.get_global_rect().grow(1)
		var wide: Array = game.home.sides.map(func(s): return s[0].size.x)
		var photo: Vector2 = game.home.field.frame.size
		check(within.encloses(page.get_global_rect()) and wide.max() - wide.min() < 2, "%s: the page fits its panel, the teams in equal thirds: %s %s %s" % [size, within, page.get_global_rect(), wide])
		check(photo.x / photo.y > 1.7 and photo.x / photo.y < 3.6, "%s: the picture keeps its shape: %s" % [size, photo])
	root.size = window
	game.home.go("main")
	# a match may be somewhere else than the default, which stays as it is
	var usual: int = game.my_map
	game.home.open()
	game.home.go("local")
	check(game.home.field.map == usual, "a match is set up at the default place")
	game.home.field.turn(1)
	var there: int = game.home.field.map
	game.home.go("play")
	await game.home.play
	check(there != usual and game.map == there and game.settings.data.environment == usual and game.my_map == usual, "and played where it was changed to, the default kept")
	game.home.open()
	check(game.map == usual, "the home page goes back to the default")
	game.home.go("local")
	check(game.home.field.map == usual, "and so does the next match")
	# uneven teams
	game.home.open()
	for k in 3:
		game.settings.put(keys[k], [2, 2, 1][k])
	game.home.go("play")
	await game.home.play
	check(game.sizes == [2, 1] and game.n == 3 and game.sides == [0, 1, 0] and game.teams == 2, "2v1 is three players on two teams")
	check(game.partner(0) == 2 and game.partner(2) == 0 and game.partner(1) == 1, "the pair are partners and the lone player is their own")
	check(game.names() == ["Your team", game.WHO[1]], "a pair has a team name and a lone player their own, got %s" % [game.names()])
	var touch := func(who: int) -> bool:
		game.rally = true
		game.held = false
		game.serving = false
		game.turn = game.team(who)
		game.cool = 0.0
		game.ball.live = true
		game.ball.position = game.players[who].position + Vector3.UP
		return game.hit(who, false, Vector3(2, 0, 2), 0.3)
	game.touches = 0
	check(touch.call(1) and touch.call(1) and game.rally and game.score == [0, 0], "2v1: the lone player may touch twice running")
	game.last = -1
	game.touches = 0
	check(touch.call(0) and touch.call(2) and game.rally, "2v1: the pair may pass to each other")
	touch.call(2)
	check(not game.rally and game.score == [0, 1], "2v1: one of the pair touching twice running loses the point")
	game.restart()
	var turns := []
	for k in 5:  # whoever serves loses, so the serve passes every point
		turns.append(game.server)
		check(game.team(game.server) == 1 or game.players[1].position.distance_to(-game.players[game.server].position) < 0.01, "the lone receiver stands opposite the server")
		game.rally = true
		game.serving = false
		game.lose(game.team(game.server), "test")
		game.serve()
	check(turns == [0, 1, 2, 1, 0], "2v1: the serve goes through all three players, got %s" % [turns])
	for k in 4:
		game.settings.put(keys[k], was[k])  # restore the settings
	game.settings.set_bot(0, was[4])
	game.settings.set_bot(2, was[5])
	game.free()
	finished += 1
