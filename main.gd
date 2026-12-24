extends Node3D
# The match: rules, players and ball. Modes: freeplay, 1v1, 2v2, 1v1v1 and 2v2v2; the tutorial and training are
# freeplay with drill.gd on top. Player i is on team sides[i]; the human is player 0. The team whose ball it is
# when the rally dies loses it.

const Ball := preload("res://ball.gd")
const Art := preload("res://art.gd")
const Presence := preload("res://addons/discord_rich_presence/discord_rich_presence.gd")
const DISCORD := ""  # the application ID for Discord's status; empty: off
const HUSH := 0.34  # overall ambience level, on top of each map's own mix
const Brain := preload("res://bot.gd")
const Sfx := preload("res://sfx.gd")
const Settings := preload("res://settings.gd")
const Home := preload("res://home.gd")
const Tutorial := preload("res://tutorial.gd")
const Drill := preload("res://drill.gd")
const Pause := preload("res://pause.gd")
const Hud := preload("res://hud.gd")
const Avatar := preload("res://avatar.gd")
const Show := preload("res://show.gd")
const REACH := 1.9
const GRACE := 0.35  # a bump released this many seconds early still connects when the ball arrives
const SWING := 0.16  # a spike connects only if the ball is in the hitting zone within this long of the release
const BOT_CLEAN := [0.3, 0.5, 0.7]  # how often a bot's contact is clean, by difficulty
const SPIKE_REACH := 1.4  # radius of the hitting zone round the sweet spot
const WHIFF := 0.45  # seconds before another swing after one that missed
const SWEET := 0.7  # distance from the sweet spot that still counts as perfect
const SWEET_UP := 2.1  # height of the sweet spot above the feet
const BODY := 0.36  # how close to the middle of a body the ball glances off it
const BODY_TOP := 1.3  # highest point of that middle line; a ball skimming the head goes by
const REACT := 0.28  # seconds after the ball leaves the net before it can be played
const ZONE_IN := SERVE_DIST  # inner radius of the serving zone
const ZONE_OUT := 6.1  # outer radius
const SLOW := 0.4  # game speed behind the home page
const SERVE_HIGH := 2.2  # a serve may not come off the net higher than this
const TOSS_DRIFT := 2.0  # furthest a toss comes down from the server, toward the cursor
const SERVE_DIST := 2.1  # serve line radius
const CHARGE_TIME := 0.8  # seconds of holding the button for a full-power shot
const SPIN_DRAG := 120.0  # pixels of mouse drag for full spin
const HOMING := 0.5  # seconds the restart key is held to go back to the start
const PICK_UP := 1.6  # reach for picking up a ball on the ground
const SMASH := 0.6  # hits harder than this sound like a smash, off the hand and off the net
# big moments: the outline flashes this colour, with a sound of the same name
const MOMENTS := {"smash": Color(1, 0.15, 0.1), "serve": Color(1, 0.55, 0.05), "pocket": Color(0.7, 0.3, 1)}
var WHO: Array = ["You"] + Settings.bots.map(func(b): return b.name)  # each player's name

@onready var ball: Node3D = $Ball
@onready var cam: Camera3D = $Camera  # view.gd
@onready var players: Array = [$Player, $Bot, $Partner, $Bot2]

var win := 11  # points to win
var score := [0, 0]
var server := 0  # the player serving
var servers := [0, 1]  # who serves next time each team wins the serve
var spot := [0, 0, 1, 1]  # which of their team's two starting places each player takes
var faults := 0
var turn := 0  # the team whose ball it is
var last := -1  # who touched the ball last in this possession
var touches := 0
var rally := false
var serving := false
var held := true  # the server has the ball in hand
var note := ""  # why the last rally ended
var over := false
var point := 0  # counts serves, so a stale timer cannot serve twice
var mode := 1  # see set_mode()
var freeplay := false
var homing := 0.0  # seconds until the held restart key resets the player's position
var sizes := [1, 1]  # players on each team
var sides := [0, 1]  # each player's team
var teams := 2  # with three, each team hits to the next one round
var discs: Array = []  # team-coloured disc under each player
var n := 2  # players on court
var streak := 0
var map := 0
var map_node: Node3D
var land: Node3D
var charging := 0  # mouse button held to charge a shot, 0 for none
var charge_t := 0.0
var shine := 0.0  # how white the ball's outline is, eased
var since_net := 9.0  # seconds since the ball last left the net
var whiff := 0.0  # seconds left recovering from a missed swing
var music := [AudioStreamPlayer.new(), AudioStreamPlayer.new(), AudioStreamPlayer.new()]  # menu music, match music, team introduction
var fade: Tween  # from one to another
var ambience := {}  # ambience loop name: its player
var settle: Tween  # from one place's to the next's
var zone: MeshInstance3D  # the serving zone drawn on the ground
var zone_at := 0.0  # its angle round the net
var tossing := false  # the toss is being charged
var receiving := false  # the serve is off the net and not yet returned
var settings := Settings.new()
var home := Home.new()
var tutorial := -1  # the lesson being taught, or -1 outside the tutorial
var done := 0  # how many of the lesson's tasks are done
var page := -1  # the sentence of the lesson being read, or -1 once the player may act
var my_map := 0  # the environment picked on the home page, where matches start
var demo := false  # the home page is up and bots play behind it
var autopilot: Node  # the bot that plays the human's character meanwhile
var my_mode := 1  # the player's own mode, restored afterwards
var hidden: Array[Node3D] = []  # what the profile page hides
var profiling := false  # the profile page is up
var gearing := false  # and showing the ball and net
var air: WorldEnvironment  # sky and air of the current map
var built := {}  # every environment made so far: index: [node, sun colour, energy, angle]
var reel := 0.0  # seconds this background match has run
var hud := Hud.new()
var faces: Array = []  # headshot of each player
var brains := {}  # player: the bot that plays them
var pause := Pause.new()
var show := Show.new()  # the teams' introduction, the replays and the victory shot
var drill := Drill.new()  # practice aids
var press := Vector2.ZERO  # where the mouse was when the charge began
var lock := Vector3.ZERO  # the aim at that moment, kept by a spike while the mouse drags for spin
var spiking := false  # the charge began with the cursor on the net
var shot_target := Vector3.ZERO  # the shot as released, kept for an early release
var shot_spin := Vector2.ZERO
var shot_steer := Vector3.ZERO  # a flick's heading off the net, or zero
var path := [MeshInstance3D.new(), MeshInstance3D.new()]  # the previewed shot: a dark edge and the line on it
var sounds := {}
var buffer := 0.0  # seconds left on an early release waiting for the ball
var buffer_power := 0.0
var fresh := false  # off the net and not yet touched
var cool := 0.0  # seconds until the ball can be struck again


func _ready() -> void:
	$Ball/Mesh.mesh.material = Art.mat(Color.WHITE, 0.03)
	ball.dress()
	for i in 2:  # two more bodies for 2v2v2
		var extra := Node3D.new()
		extra.set_script(load("res://character.gd"))
		add_child(extra)
		players.append(extra)
	for p in players:  # team disc under each player
		discs.append(Art.part(p, Art.tube(0.34, 0.01), Color.WHITE, Vector3(0, 0.012, 0)))
	# landing marker: a dot and ring, a wide ring that closes as the ball falls, and ripples running inward
	var spot := QuadMesh.new()
	spot.size = Vector2(3.2, 3.2)
	spot.orientation = PlaneMesh.FACE_Y
	spot.material = ShaderMaterial.new()
	spot.material.shader = Shader.new()
	spot.material.shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float near = 0.0;  // 0 the ball is far off, 1 it is landing
void fragment() {
	vec2 p = (UV - 0.5) * 3.2;  // metres from the middle
	float r = length(p);
	vec3 hot = mix(vec3(1.0), vec3(1.0, 0.45, 0.1), smoothstep(0.3, 1.0, near));
	// the target: a ring with a dot, and a fill that brightens at the end
	float target = smoothstep(0.02, 0.0, abs(r - 0.2) - 0.035) + smoothstep(0.02, 0.0, r - 0.05);
	float fill = smoothstep(0.2, 0.0, r) * 0.35 * near;
	// a ring closes in as the ball falls, with ripples running inward
	float reach = mix(1.45, 0.2, near);
	float ring = smoothstep(0.02, 0.0, abs(r - reach) - 0.04);
	float ripple = 0.0;
	for (int k = 0; k < 2; k++) {
		float f = fract(TIME * 0.9 + float(k) * 0.5);
		ripple += smoothstep(0.02, 0.0, abs(r - mix(reach, 0.2, f)) - 0.022) * (1.0 - f) * 0.6 * step(0.3, reach - 0.2);
	}
	float edge = smoothstep(0.02, 0.0, abs(r - reach) - 0.07) + smoothstep(0.02, 0.0, abs(r - 0.2) - 0.05);  // dark rim
	float lit = max(max(target, ring), ripple);
	ALBEDO = mix(vec3(0.13, 0.17, 0.33), hot, max(lit, fill * 2.0));
	ALPHA = clamp(max(max(lit, edge * 0.8), fill), 0.0, 1.0) * mix(0.55, 1.0, near);
}"""
	land = MeshInstance3D.new()
	land.mesh = spot
	add_child(land)
	var edge_line := TorusMesh.new()  # edge of the play area
	edge_line.inner_radius = players[0].AREA + 0.3
	edge_line.outer_radius = players[0].AREA + 0.45
	Art.part(self, edge_line, Color.WHITE, Vector3(0, 0.015, 0), Vector3(1, 0.05, 1))
	# serving zone: a quarter ring behind the serve line
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for k in 25:
		var a := lerpf(-PI / 4, PI / 4, k / 24.0)
		for r in [ZONE_IN, ZONE_OUT]:
			st.add_vertex(Vector3(sin(a) * r, 0.02, cos(a) * r))
	zone = MeshInstance3D.new()
	zone.mesh = st.commit()
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(1, 1, 1, 0.22)
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	zone.material_override = paint
	zone.visible = false
	add_child(zone)
	# its outline: two arcs and two straight sides
	var edge := SurfaceTool.new()
	edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3):
		for v in [a, b, c, a, c, d]:
			edge.add_vertex(v + Vector3.UP * 0.025)
	var at := func(a: float, r: float) -> Vector3: return Vector3(sin(a) * r, 0, cos(a) * r)
	for k in 24:
		var a0 := lerpf(-PI / 4, PI / 4, k / 24.0)
		var a1 := lerpf(-PI / 4, PI / 4, (k + 1) / 24.0)
		for r in [ZONE_IN, ZONE_OUT - 0.09]:
			quad.call(at.call(a0, r), at.call(a1, r), at.call(a1, r + 0.09), at.call(a0, r + 0.09))
	for side in [-1.0, 1.0]:
		var a: float = side * PI / 4
		var across: Vector3 = Vector3(cos(a), 0, -sin(a)) * 0.09 * -side
		quad.call(at.call(a, ZONE_IN), at.call(a, ZONE_OUT), at.call(a, ZONE_OUT) + across, at.call(a, ZONE_IN) + across)
	var line := MeshInstance3D.new()
	line.mesh = edge.commit()
	line.material_override = paint.duplicate()
	zone.add_child(line)
	for i in 2:
		Ball.air(path[i])
		path[i].material_override.render_priority = i
		add_child(path[i])
	for p in players:
		faces.append(Avatar.new())
		faces[-1].who = p
		add_child(faces[-1])
	hud.game = self
	add_child(hud)
	show.game = self
	add_child(show)
	settings.layer = 2  # above the home page
	# shadows cover only the court, so they are fine enough for a small bias
	$Light.shadow_opacity = 0.75  # shadows are tinted, not black
	$Light.shadow_blur = 1.2
	$Light.shadow_bias = 0.03
	$Light.shadow_normal_bias = 1.0
	$Light.directional_shadow_max_distance = 40
	$Light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS  # two shadow splits instead of four
	$Light.directional_shadow_split_1 = 0.35  # the near split covers the court
	$Light.directional_shadow_blend_splits = true
	$Light.directional_shadow_fade_start = 0.9
	add_child(settings)  # before the sounds: it creates the Sfx bus
	add_child(pause)
	settings.menu_requested.connect(pause.toggle)
	settings.closed.connect(pause.settings_closed)
	pause.picked.connect(func(what: String):
		if what == "restart":
			restart()
		elif what == "settings":
			settings.toggle()
		elif what == "home":
			home.open())
	settings.changed.connect(apply_setting)
	settings.keep_view.connect(func(): settings.save_view(cam.wheel, rad_to_deg(cam.tilt), rad_to_deg(cam.pan)))
	settings.changed.connect(func(key): if key == "binds": hud.show_keys())
	var made := Sfx.all()
	for key in made:
		sounds[key] = AudioStreamPlayer.new()
		sounds[key].stream = made[key]
		sounds[key].bus = "Sfx"
		sounds[key].max_polyphony = 4  # overlapping footsteps do not cut each other off
		add_child(sounds[key])
	for p in players:
		p.did.connect(func(what: String, strength: float):
			if p == players[0]:
				learn(what)
			if rally or p.human:
				sound(what, strength if p.human else strength * 0.5))
	# two takes of one song, started together so they stay in step; switching changes which is audible.
	# The third is the team introduction, started by show.gd.
	for i in 3:
		var song: AudioStream = load("res://assets/music/" + ["main_theme.ogg", "mellow_theme.ogg", "vs_theme.ogg"][i])
		if song:
			song.loop = i < 2
			music[i].stream = song
			music[i].bus = "Music"
			music[i].volume_linear = 0.0  # raised by tune()
			music[i].process_mode = PROCESS_MODE_ALWAYS if i < 2 else PROCESS_MODE_INHERIT  # menus pause the tree
			add_child(music[i])
	for m in Art.MAPS:
		for key in m.hear:
			if not ambience.has(key):
				var p := AudioStreamPlayer.new()
				p.stream = load("res://assets/ambience/%s.ogg" % key)
				p.stream.loop = true
				p.bus = "Ambient"
				p.volume_linear = 0.0
				add_child(p)
				ambience[key] = p
	ball.net_hit.connect(_on_net_hit)
	ball.grounded.connect(_on_grounded)
	for i in range(1, players.size()):
		add_bot(i)
	# aim marker: a ring that fills clockwise with the shot's power, white when full
	var reticle := QuadMesh.new()
	reticle.size = Vector2(1.5, 1.5)
	reticle.orientation = PlaneMesh.FACE_Y
	reticle.material = ShaderMaterial.new()
	reticle.material.shader = Shader.new()
	reticle.material.shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.9, 0.1, 1.0);
uniform vec4 dot_colour : source_color = vec4(1.0, 0.9, 0.1, 1.0);
uniform float power = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float turn = atan(p.x, -p.y) / 6.28318 + 0.5;  // 0 to 1 clockwise from the top
	float edge = smoothstep(0.03, 0.0, abs(r - 0.52) - 0.13);  // the ring's dark outline
	float track = smoothstep(0.03, 0.0, abs(r - 0.52) - 0.08);
	float d = r - 0.11;  // distance outside the dot at the centre
	float dot_edge = smoothstep(0.03, 0.0, d - 0.06);
	float dot_fill = smoothstep(0.03, 0.0, d);
	vec3 full = power >= 1.0 ? vec3(1.0) : tint.rgb;
	vec3 c = vec3(0.13, 0.17, 0.33);
	c = mix(c, mix(vec3(1.0, 0.97, 0.88), tint.rgb, 0.45), track * 0.9);  // tinted by the kind of shot
	c = mix(c, full, track * step(turn, power));  // fills with the charge
	c = mix(c, dot_colour.rgb, dot_fill);
	ALBEDO = c;
	ALPHA = max(edge, dot_edge) * 0.95;
}"""
	$Aim.mesh = reticle
	my_map = Settings.data.environment
	set_map(my_map)
	set_mode(1)
	for k in ["camera_fov", "camera_zoom", "camera_angle", "camera_swing", "points_to_win", "show_reach_ring", "player_name", "look_hair", "bots", "match_teams", "aim_colour", "gear_net_rim"]:
		apply_setting(k)
	autopilot = Brain.new()
	autopilot.game = self
	autopilot.me = 0
	autopilot.process_mode = PROCESS_MODE_DISABLED
	players[0].add_child(autopilot)
	brains[0] = autopilot
	home.settings = settings
	home.faces = faces
	add_child(home)  # opens on top of a bot match
	home.visibility_changed.connect(func(): set_demo(home.visible))
	set_demo(true)
	home.visibility_changed.connect(tune)  # not in _process, which stops while paused
	# menu sounds: hover and use
	for key in ["hover", "click"]:
		sounds[key].process_mode = PROCESS_MODE_ALWAYS
	for menu in [home, settings, pause, show]:
		wire_sounds(menu)
	# the song starts once the first frame is on screen
	tune(0.0)
	if DISCORD != "":
		var presence := Presence.new()
		presence.app_id = DISCORD
		add_child(presence)
		presence.process_mode = PROCESS_MODE_ALWAYS
		presence.set_activity({timestamps = {start = int(Time.get_unix_time_from_system())}})
	start_music()  # not awaited: the rest of the set-up must not wait for it
	home.play.connect(start)
	home.settings_requested.connect(settings.toggle)
	drill.game = self
	add_child(drill)
	wire_sounds(drill.layer)
	home.map_requested.connect(pick_map)
	home.blink(map)
	home.profile_shown.connect(set_profile)
	home.gear_shown.connect(set_gear)
	home.turned.connect(func(by: Vector3):
		cam.swivel = Vector3(cam.swivel.x - by.x * 0.01, clampf(cam.swivel.y + by.y * 0.008, -0.15, 1.4), clampf(cam.swivel.z * (1.0 + 0.1 * by.z), 1.4, 7.0)))
	warm_up()  # not awaited


func apply_setting(key: String) -> void:
	if key.begins_with("look_"):
		dress(players[0], Settings.data)
	match key:
		"camera_fov":
			cam.fov = Settings.data.camera_fov
		"menu_music", "game_music":
			tune()
		"music_volume", "match_volume":
			tune(0.1)
		"camera_zoom":
			cam.wheel = Settings.data.camera_zoom
		"camera_angle":
			cam.tilt = deg_to_rad(Settings.data.camera_angle)
		"camera_swing":
			cam.pan = deg_to_rad(Settings.data.camera_swing)
		"graphics":  # the preset sets the separate choices; each then applies itself
			var q: int = Settings.data.graphics
			settings.put("gfx_aa", q + 1)
			settings.put("gfx_shadows", q + 1)
			settings.put("gfx_ssao", q == 2)
		"gfx_aa", "gfx_shadows", "gfx_ssao", "gfx_scale":
			# rendering quality only
			var look := Settings.data
			get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][look.gfx_aa]
			get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if look.gfx_aa == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
			get_viewport().scaling_3d_scale = look.gfx_scale
			$Light.shadow_enabled = look.gfx_shadows > 0
			RenderingServer.directional_shadow_atlas_set_size([2048, 2048, 4096, 4096][look.gfx_shadows], true)
			RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][look.gfx_shadows])
			if air:
				air.environment.ssao_enabled = look.gfx_ssao and map >= 0
		"aim_colour":
			$Aim.mesh.material.set_shader_parameter("dot_colour", Color(Settings.data.aim_colour))
		"points_to_win":
			win = Settings.data.points_to_win
		"show_reach_ring":
			players[0].ring.visible = Settings.data.show_reach_ring and not demo
		"player_name":
			WHO[0] = Settings.data.player_name
		"gear_ball_style", "gear_ball_colour", "gear_ball_marks":
			ball.repaint()
		"gear_net_rim", "gear_net_cords", "gear_net_legs":
			$Net.repaint()
		"bots":
			for i in Settings.bots.size():
				WHO[i + 1] = Settings.bots[i].name
				dress(players[i + 1], Settings.bots[i].look)
		"match_teams", "team_size_0", "team_size_1", "team_size_2":  # headshots wear the team colours of the chosen match
			var seats := Settings.seating(Settings.match_sizes())
			for i in seats.size():
				faces[i].shirt = Hud.TEAM[seats[i]]


# Gives a character a look (Profile rows by key).
func dress(me: Node3D, look: Dictionary) -> void:
	me.wear = look
	me.vis.restyle()


# The match behind the home page: all bots, no HUD or sounds. Leaving it restores the player's game.
func set_demo(on: bool) -> void:
	if on == demo:
		return
	show.stop()
	demo = on
	if on:
		drill.stop()
		tutorial = -1
		page = -1
		my_mode = mode
		if map != my_map:
			set_map(my_map)
	players[0].human = not on
	players[0].speed = 5.0  # its bot runs at another
	players[0].sprint = false
	players[0].dive = false
	autopilot.process_mode = PROCESS_MODE_INHERIT if on else PROCESS_MODE_DISABLED
	hud.visible = not on
	settings.in_match = not on
	$Aim.visible = not on
	apply_setting("show_reach_ring")
	apply_setting("camera_fov")  # the film shots change the lens
	Engine.time_scale = SLOW if on else 1.0  # slow motion
	profiling = false
	ball.visible = true
	discs[0].visible = true
	reel = 0.0
	if on:
		set_mode(2)
	else:
		set_mode(my_mode)
	surround()


func add_bot(i: int) -> void:
	var b := Brain.new()
	b.game = self
	b.me = i
	players[i].human = false
	players[i].add_child(b)
	brains[i] = b


func wire_sounds(menu: Node) -> void:
	for c in menu.find_children("*", "Control", true, false):
		if c is BaseButton or c is Slider:
			c.mouse_entered.connect(sound.bind("hover", 0.5))
		if c is BaseButton:
			c.pressed.connect(sound.bind("click", 0.7))
		elif c is Slider:
			c.drag_ended.connect(func(_changed): sound("click", 0.5))
		elif c is TabContainer:
			c.tab_changed.connect(func(_tab): sound("click", 0.7))
			c.get_tab_bar().tab_hovered.connect(func(_tab): sound("hover", 0.5))


# A button or key let go while paused or in another window is never reported, so drop what it was holding.
func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		charging = 0
		tossing = false
		homing = 0.0
		if players:
			players[0].crouch = 0.0


# Frees the places kept in memory but not in the tree.
func _exit_tree() -> void:
	for i in built:
		for k in [0, 4]:
			if is_instance_valid(built[i][k]) and not built[i][k].is_inside_tree():
				built[i][k].queue_free()


func set_map(i: int) -> void:
	if map_node and map_node.get_parent() == self:
		remove_child(map_node)  # kept in `built`
	if air and air.get_parent() == self:
		remove_child(air)
	map = i
	make(i)
	map_node = built[i][0]
	air = built[i][4]
	$Light.light_color = built[i][1]  # each map has its own sun
	$Light.light_energy = built[i][2]
	$Light.rotation = built[i][3]
	add_child(map_node)
	add_child(air)
	if i >= 0:
		Art.relight(map_node, Art.MAPS[i].time)
	apply_setting("gfx_ssao")  # each map has its own environment
	surround()


# Ambience plays in matches and practice, not on the home page.
func surround() -> void:
	var hear: Dictionary = {} if demo or map == -3 else Art.MAPS[map].hear if map >= 0 else {wind = 0.3}
	if settle:
		settle.kill()
	settle = create_tween().set_parallel()
	for key in ambience:
		var p: AudioStreamPlayer = ambience[key]
		if hear.has(key) and not p.playing:
			p.play()
		settle.tween_property(p, "volume_linear", hear.get(key, 0.0) * HUSH, 1.5)
		if not hear.has(key):
			settle.tween_callback(p.stop).set_delay(1.5)


# Builds map i once: [scenery, sun colour, energy and angle, sky]. Scenery is shared by a place's times of day.
func make(i: int) -> void:
	if built.has(i):
		return
	var sun := [$Light.light_color, $Light.light_energy, $Light.rotation]  # building changes the sun: put it back
	var made: Array
	if i >= 0:
		made = Art.build(i, $Light)
	else:  # -1 training ground, -2 the same after dark, -3 the profile page's room
		var ground: Node3D = Tutorial.studio($Light, Vector3(0, 0, 12)) if i == -3 else Tutorial.world($Light, i == -2)
		var sky: Node = ground.find_children("*", "WorldEnvironment", true, false)[0]
		ground.remove_child(sky)
		made = [ground, sky]
	built[i] = [made[0], $Light.light_color, $Light.light_energy, $Light.rotation, made[1]]
	$Light.light_color = sun[0]
	$Light.light_energy = sun[1]
	$Light.rotation = sun[2]


# Starts a mode from the home page; 3 is the tutorial.
func start(m: int) -> void:
	drill.stop()
	tutorial = 0 if m == 3 else -1
	done = 0
	page = -1
	var where: int = -1 if m == 3 else home.field.map if m == 7 else my_map  # the tutorial uses the training ground
	if map != where:
		set_map(where)
	set_mode(0 if m in [3, 6] else m)  # 6 is training: freeplay with drills
	if m == 3:
		read(0)
	elif m == 6:
		drill.train()
	elif m == 7:
		var p := point
		await show.intro()
		if p == point:  # not left or restarted meanwhile
			restart()


# Reports something the tutorial may be waiting for.
func learn(what: String) -> void:
	if tutorial < 0 or demo or page >= 0:
		return
	var todo: Array = Tutorial.STEPS[tutorial].todo
	if done < todo.size() and what == todo[done]:
		done += 1
		sound("pocket" if done == todo.size() else "click", 1.0)
		if held:
			lesson_over()  # no ball in play; otherwise the lesson ends when it lands


# Moves on once the tasks are done and the last ball is down.
func lesson_over() -> void:
	if tutorial < 0 or page >= 0 or done == 0 or done < Tutorial.STEPS[tutorial].todo.size():
		return
	tutorial += 1
	done = 0
	drill.stop()
	read(0)


# Shows sentence `to` of the lesson. The player and coach wait until the last one is passed.
func read(to: int) -> void:
	page = maxi(to, 0) if to < Tutorial.STEPS[tutorial].say.size() else -1
	var me: Node3D = players[0]
	me.human = page < 0
	me.move = Vector2.ZERO
	me.jump = false
	me.sprint = false
	me.dive = false
	charging = 0  # ignores a release while reading
	tossing = false
	if page < 0:
		drill.begin(Tutorial.STEPS[tutorial].drill)


# The loading screen: builds and draws every environment once, so that switching is instant. Skipped without a screen.
func warm_up() -> void:
	if DisplayServer.get_name() != "headless":
		for f in 6:  # the song starts first
			await get_tree().process_frame
		var all := range(-2, Art.MAPS.size())
		for k in all.size():
			home.load_step(float(k + 1) / all.size())
			await get_tree().process_frame  # let the bar draw
			if not demo:  # a game has started: build the rest when needed
				home.intro()
				return
			set_map(all[k])
			for f in 2:  # draw it once, to compile its shaders
				await get_tree().process_frame
		home.load_step(1.0)
		set_map(my_map)
		for f in 2:  # the current map is drawn before the menu appears
			await get_tree().process_frame
		while home.bar.value < 0.999:  # let the bar finish
			await get_tree().process_frame
	home.intro()


# The profile page: the match stops and the player's character stands alone in front of the camera.
func set_profile(on: bool) -> void:
	if on == profiling or not demo:
		return
	set_gear(false)
	profiling = on
	cam.swivel = Vector3(0, 0.3, 4.6)
	# hides the court, to be restored afterwards
	for c in get_children():
		if on and c is Node3D and c.visible and c not in [cam, $Light, players[0]]:
			hidden.append(c)
			c.visible = false
	if not on:
		for c in hidden:
			c.visible = true
		hidden.clear()
	mellow(on)
	ball.visible = not on
	discs[0].visible = not on
	autopilot.process_mode = PROCESS_MODE_DISABLED if on else PROCESS_MODE_INHERIT
	Engine.time_scale = 1.0 if on else SLOW
	set_map(-3 if on else my_map)  # the profile room
	set_mode(1 if on else 2)
	if on:
		# no match, the character alone and clear of the net
		point += 1  # cancels any serve waiting on a timer
		held = false
		rally = false
		ball.live = false
		players[1].visible = false
		var me: Node3D = players[0]
		me.position = Vector3(0, 0, 12)
		me.move = Vector2.ZERO  # stop running
		me.sprint = false
		me.dive = false


# The profile tab for the net and ball.
func set_gear(on: bool) -> void:
	if on == gearing or not profiling:
		return
	gearing = on
	cam.swivel = Vector3(0, 0.45, 3.4) if on else Vector3(0, 0.3, 4.6)
	players[0].visible = not on
	$Net.visible = on
	$Net.position = players[0].position if on else Vector3.ZERO
	ball.visible = on


func map_name(i: int) -> String:
	return Art.MAPS[i].name if i >= 0 else ["Training · Light", "Training · Dark", "Profile"][-1 - i]


# Picks the environment from the home page.
func pick_map(i: int) -> void:
	my_map = i
	settings.put("environment", i)
	set_map(my_map)
	reel = 0.0
	home.blink(map)


func set_mode(m: int) -> void:
	mode = m
	freeplay = m == 0
	# 0 freeplay, 1 1v1, 2 2v2, 4 1v1v1, 5 2v2v2, 7 the match set up on the home page.
	sizes = {0: [1, 0], 1: [1, 1], 2: [2, 2], 4: [1, 1, 1], 5: [2, 2, 2]}[m] if m != 7 else Settings.match_sizes()
	sides = Settings.seating(sizes)
	teams = sizes.size()
	n = sides.size()
	for i in brains:  # bots take their level from the match set-up; others are normal
		brains[i].skill = 1 if i == 0 or demo or freeplay else Settings.bots[i - 1].skill
	for i in players.size():
		var p: Node3D = players[i]
		if i > 0:
			p.visible = i < n
			p.process_mode = PROCESS_MODE_INHERIT if i < n else PROCESS_MODE_DISABLED
		if i < n and p.shirt != Hud.TEAM[team(i)]:
			p.shirt = Hud.TEAM[team(i)]
			p.restyle()
		if i < n:
			discs[i].mesh.material.albedo_color = Hud.TEAM[team(i)]
	restart()


func team(i: int) -> int:
	return sides[i] if i < n else i % teams  # a drill's coach is on court but in no match


# The team that receives from team t, and the one that sends to it.
func after(t: int) -> int:
	return (t + 1) % teams


func before(t: int) -> int:
	return (t + teams - 1) % teams


# The other player of i's team, or i when alone.
func partner(i: int) -> int:
	for k in n:
		if k != i and team(k) == team(i):
			return k
	return i


# Each team's name: one name, a pair's two, or "Your team".
func names() -> Array:
	return range(teams).map(func(t):
		if partner(t) == t:
			return WHO[t]
		return "Your team" if t == 0 else "%s & %s" % [WHO[t], WHO[partner(t)]])


# Whether player i is allowed the next touch.
func may(i: int) -> bool:
	return team(i) == turn and not (serving and i != server) and not (i == last and partner(i) != i)  # a pair takes turns


func restart() -> void:
	show.stop()
	score = [0, 0, 0].slice(0, teams)
	server = 0
	servers = [0, 1, 2].slice(0, teams)
	spot = [0, 0, 0, 0, 0, 0]
	for i in n:
		spot[i] = int(i >= teams)  # the second of each team takes the other place
	faults = 0
	streak = 0
	over = false
	hud.clear()
	serve()


func serve() -> void:
	point += 1
	rally = true
	held = true
	serving = not freeplay
	receiving = false
	tossing = false
	turn = team(server)
	last = -1
	touches = 0 if freeplay else 2  # a serve is a single touch
	fresh = false
	charging = 0
	buffer = 0.0
	ball.live = false
	# partners stand 90 degrees apart, each facing an opponent
	for i in n:
		players[i].stamina = 1.0
		players[i].position = (Vector3(3, 0, 0) if spot[i] else Vector3(0, 0, 3)) * (1 - 2 * team(i))
		if teams == 3:
			# serving and receiving teams face each other; a third team waits to the side
			var role := (team(i) - team(server) + 3) % 3  # 0 serving, 1 receiving, 2 waiting
			players[i].position = (Vector3(3, 0, 0) if spot[i] else Vector3(0, 0, 3)) * (1 - 2 * role)
			if role == 2:
				players[i].position = Vector3(1, 0, -1).normalized().rotated(Vector3.UP, 0.3 if spot[i] else -0.3) * 5.0 if partner(i) != i else Vector3(4.5, 0, 0)
	var catcher := after(team(server))  # a team's first player has its number
	if catcher < n and partner(catcher) == catcher:
		players[catcher].position = -players[server].position  # a lone receiver faces the server
	zone_at = atan2(players[server].position.x, players[server].position.z)
	if freeplay:
		drill.served()
	lesson_over()  # a finished lesson ends as the ball returns to hand


# Plain freeplay: nothing ends a rally, and a dead ball lies there until picked up.
func roaming() -> bool:
	return freeplay and not drill.training and tutorial < 0


# The restart key in freeplay: only brings the ball back to hand.
func recall() -> void:
	point += 1
	rally = true
	held = true
	tossing = false
	last = -1
	touches = 0
	fresh = false
	charging = 0
	buffer = 0.0
	ball.live = false
	hud.clear()
	zone_at = atan2(players[0].position.x, players[0].position.z)
	drill.served()
	lesson_over()


func toss(v := Vector3(0, 6.5, 0)) -> void:
	held = false
	sound("toss", 0.4)
	if server == 0:
		learn("toss")
	ball.vel = v
	ball.g = Ball.G
	ball.curve = Vector3.ZERO  # clear leftover spin
	ball.wobble = 0.0
	ball.spin = Vector2.ZERO
	ball.in_net = false
	ball.live = true


# The ball leaves the hand without a toss, for a drill's feed. The caller then launches it.
func release() -> void:
	held = false
	touches = 1  # the feeder's touch
	ball.shape = Ball.CLEAN
	ball.lift = 0.0
	ball.heat = 0.0


# The human's toss: the hold sets the height, the cursor the direction, up to TOSS_DRIFT.
func toss_vel() -> Vector3:
	var to: Vector3 = (ground_point() - ball.position) * Vector3(1, 0, 1)  # measured from the ball
	var up := sqrt(2 * Ball.G * lerpf(1.0, 3.5, clampf(charge_t / CHARGE_TIME, 0, 1) if tossing else 0.0))
	return to.limit_length(TOSS_DRIFT) / (2 * up / Ball.G) + Vector3.UP * up


func start_music() -> void:
	for i in 3:  # wait until the window is drawing
		await get_tree().process_frame
	AudioServer.lock()  # both start in the same audio mix
	for m in music.slice(0, 2):
		if m.stream:
			m.play()
	AudioServer.unlock()


# Crossfades to the chosen music; softer and muffled on the profile page.
func mellow(on: bool) -> void:
	var bus := AudioServer.get_bus_index("Music")
	if AudioServer.get_bus_effect_count(bus) == 0:
		AudioServer.add_bus_effect(bus, AudioEffectLowPassFilter.new())
	var muffle: AudioEffectLowPassFilter = AudioServer.get_bus_effect(bus, 0)
	create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(muffle, "cutoff_hz", 700.0 if on else 20000.0, 0.8)


func tune(seconds := 1.2) -> void:
	var pick: int = Settings.data.menu_music if home.visible else Settings.data.game_music  # 2 is off
	var want := [0.63 if pick == 0 else 0.0, 0.5 if pick == 1 else 0.0, 0.0]
	if show.doing == "intro" and not home.visible:
		want = [0.0, 0.0, 0.0 if pick == 2 else 1.5]  # louder than the others
	for i in 3:
		want[i] *= Settings.data.music_volume if home.visible else Settings.data.match_volume
	if fade:
		fade.kill()
	if seconds <= 0:
		for i in 3:
			music[i].volume_linear = want[i]
		return
	# fades loudness, not decibels, to avoid a dip in the middle
	fade = create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	for i in 3:
		fade.tween_property(music[i], "volume_linear", want[i], seconds if i < 2 else minf(seconds, 0.4))
	if want[2] == 0:
		fade.chain().tween_callback(music[2].stop)


# Plays a sound; harder hits are louder and slightly higher.
func sound(key: String, strength := 1.0) -> void:
	if key not in ["whistle", "kickoff", "hover", "click"] and not show.busy():
		show.heard.append([key, strength])
	if demo and key not in ["hover", "click"]:  # silent behind the home page
		return
	if key == "jump" or key == "dive":  # the push-off from the ground
		ring_out(underfoot("step"), 0.8 if key == "jump" else 0.35)
	ring_out(underfoot(key), strength)


# The surface version of a sound, if there is one.
func underfoot(key: String) -> String:  # other maps use the gym's
	var on: String = key + {beach = "_sand", backyard = "_grass"}.get(Art.MAPS[map].place if map >= 0 else "", "_gym")
	return on if sounds.has(on) else key


func ring_out(key: String, strength: float) -> void:
	if not sounds.has(key):
		return
	sounds[key].volume_db = lerpf(-14, 0, clampf(strength, 0, 1))
	sounds[key].pitch_scale = lerpf(0.85, 1.2, clampf(strength, 0, 1))
	sounds[key].play()


# A big moment: outline flash, sound, camera kick and a short freeze.
func mark(key: String, kick: float) -> void:
	ball.flash(MOMENTS[key])
	sound(key)
	cam.shake = kick
	ball.freeze = 0.09


func spike_speed(strength: float, height: float) -> float:
	# higher contact and more charge hit harder
	return lerpf(6, 26, strength) + 3 * clampf((height - 1.0) / 1.5, 0, 1)


# Player i strikes the ball: a spike at the net, or a bump to target. power and timing are 0..1.
# Returns false if the ball could not be struck.
func hit(i: int, spike: bool, target: Vector3, power: float, timing := 1.0, spin := Vector2.ZERO) -> bool:
	var p: Node3D = players[i]
	var d := ball.position.distance_to(p.position + Vector3.UP)
	if not rally or not ball.live or team(i) != turn or (serving and i != server) or d > REACH or cool > 0:
		return false
	if p.stagger > 0:
		return false  # still reeling
	if spike and p.human and ball.position.distance_to(p.position + Vector3.UP * SWEET_UP) > SPIKE_REACH:
		return false  # a spike needs the ball near the sweet spot; a bump reaches anywhere
	if touches == 0 and not serving and since_net < REACT:
		return false  # too soon to react
	cool = 0.45  # minimum time between touches
	fresh = false
	touches = 1 if roaming() and touches == 3 else touches + 1
	if touches > 3:
		lose(turn, "Four touches")
		return true
	if i == last and partner(i) != i:
		lose(turn, "%s touched it twice in a row" % WHO[i])
		return true
	last = i
	if receiving and touches == 1 and in_ring(p.position):  # judged by the feet
		lose(turn, "Touched the serve with feet inside the ring")
		return true
	if serving and Vector2(p.position.x, p.position.z).length() < SERVE_DIST:
		lose(turn, "Served inside the line")
		return true
	# a great spike needs full charge and good timing
	var slop := d / REACH
	timing *= (1.0 - 0.35 * slop) * lerpf(0.7, 1.0, p.stamina)
	var strength := power * timing
	if not p.human:  # bots lose accuracy at the edge of their reach
		var a := randf() * TAU
		target += Vector3(cos(a), 0, sin(a)) * slop * slop * (0.3 if spike else 1.0)
	p.swing(ball.position, spike)
	if i == 0 and spike:
		if p.position.y > 0.3:
			learn("air")
		if spin != Vector2.ZERO:
			learn("sidespin" if absf(spin.x) > absf(spin.y) else ("topspin" if spin.y > 0 else "backspin"))
	ball.heat = strength if spike else 0.0
	if spike and strength > SMASH:
		mark("serve" if serving else "smash", 1.0)
	else:
		sound("spike" if spike else "bump", strength if spike else 0.5)
	if spike:
		if Vector2(target.x, target.z).length() < Ball.NET_R:
			target.y = Ball.NET_TOP + Ball.R
		var shape := contact(i) if p.human else (Ball.CLEAN if randf() < BOT_CLEAN[brains[i].skill] else Ball.LOFTED)
		ball.spike(target, spike_speed(strength, ball.position.y))
		ball.spin = spin
		if i == 0 and p.human and shot_steer != Vector3.ZERO and in_ring(p.position):  # flick
			ball.steer = flick(p.position, shot_steer, timing)  # poor timing turns less
			learn("flick")
		ball.shape = shape
		ball.lift = 2.0 * clampf(p.position.y / 2.0, 0, 1)  # higher jumps bounce higher off the net
	else:
		# bump: a light touch floats, a full charge goes low and fast
		var near := Vector2(target.x, target.z).limit_length(Ball.RANGE)  # stays inside the play area
		target = Vector3(near.x, target.y, near.y)
		ball.lob(target, lerpf(4.0, 0.5, power))
	return true


# The ball hits the receiver's body before a swing: it glances off, and counts as a touch.
func body_contact(i: int) -> void:
	var p: Node3D = players[i]
	var near := p.position + Vector3.UP * clampf(ball.position.y - p.position.y, 0.3, BODY_TOP)
	if not rally or not fresh or team(i) != turn or ball.position.distance_to(near) > BODY:
		return
	fresh = false
	cool = 0.15
	touches += 1
	last = i  # not a fault here: only a hit from inside the ring is
	sound("struck", clampf(ball.vel.length() / 12.0, 0.6, 1.2))
	var n := (ball.position - near).normalized()
	# glances off hard and low
	ball.vel = ball.vel.bounce(n) * 0.6 + Vector3(randf_range(-3.5, 3.5), 0, randf_range(-3.5, 3.5))
	ball.vel.y = maxf(ball.vel.y, 1.5)
	ball.curve = Vector3.ZERO
	ball.wobble = 0.0
	p.flinch(ball.position)


# Team t loses the rally.
func lose(t: int, why: String) -> void:
	if not rally:
		return
	note = why
	if roaming():
		streak = 0
		touches = 0
		return
	rally = false
	if freeplay:
		streak = 0
	elif (serving or receiving) and t == team(server) and faults == 0:  # a serving fault earns one re-serve
		faults = 1
		hud.point("Fault", why + " · second serve")
	else:
		# the point goes to the team that sent the ball
		var w := after(t) if t == team(server) and (serving or receiving) else before(t)
		score[w] += 1
		sound("whistle", 0.6)
		for i in n:
			if team(i) == w:
				players[i].cheer()
			else:
				players[i].slump()
		if w == team(server):
			# same server, from the partner's place, to the other receiver
			var mate := partner(server)
			var s: int = spot[server]
			spot[server] = spot[mate]
			spot[mate] = s
		else:
			servers[team(server)] = partner(server)  # next time the partner serves
			server = servers[w]
		faults = 0
		hud.point("Point · %s" % names()[w], "%s · %s" % [why, " : ".join(score.map(func(s): return str(s)))])
		var rest := score.duplicate()
		rest.remove_at(w)
		if score[w] >= win and score[w] - rest.max() >= (2 if Settings.data.win_by_two else 1):
			over = true
	var p := point
	var scored := faults == 0 and not freeplay and not demo
	# pause before the next serve, shorter after a replay
	await get_tree().create_timer(1.0 if freeplay else (1.8 if scored else 3.0), false).timeout
	if scored and p == point:
		await show.replay(hud.title.text, why)
	if p != point:
		return
	if not over:
		serve()
	elif not demo:
		show.victory(score.find(score.max()))


func _on_net_hit(rim: bool) -> void:
	if not rally:
		return
	if rim or not ball.pocket:
		sound("rim" if rim else ("slam" if touches > 0 and ball.heat > SMASH else "net"), ball.vel.length() / 12.0)
	if rim:
		lose(turn, "Rim")
	elif ball.pocket and serving:
		lose(turn, "Pocket on the serve")
	elif serving and last < 0 and not freeplay:
		lose(turn, "Serve not struck")  # a toss that falls on the net is not a serve
	elif touches == 0:
		lose(turn if freeplay else before(turn), "Double bounce")
	elif receiving and touches < 2:  # judged when the ball reaches the net
		lose(turn, "Serve sent straight back: it needs a second touch first")
	else:
		touches = 0
		since_net = 0.0
		receiving = serving
		serving = false
		fresh = true
		cam.shake = maxf(cam.shake, ball.heat * 0.6)
		if ball.pocket:
			mark("pocket", 0.5)
		if freeplay and last == 0:  # the coach's feeds do not count
			streak += 1
			learn("net")
			drill.bounced(ball.entry)
			if streak > Settings.best:
				Settings.best = streak
				Settings.save()
		elif freeplay:
			pass
		else:
			turn = after(turn)


func _on_grounded() -> void:
	sound("ground")
	drill.landed(ball.position * Vector3(1, 0, 1), fresh and touches == 0)
	lesson_over()
	if receiving and touches == 0 and in_ring(ball.position):
		lose(before(turn), "Serve landed inside the ring")
	else:
		lose(turn, "Dropped" if touches == 0 else "Missed the net")


# How a spike struck now would come off: clean at the sweet spot, lofted away from it.
func contact(i: int) -> int:
	var p: Node3D = players[i]
	# not while the ball is still rising
	if ball.vel.y > 1.5 or ball.position.distance_to(p.position + Vector3.UP * SWEET_UP) > SWEET:
		return Ball.LOFTED
	return Ball.CLEAN


# Whether the server stands in the serving zone.
func in_zone() -> bool:
	if freeplay:
		return true  # freeplay has no serving zone
	var at: Vector3 = players[server].position
	var r := Vector2(at.x, at.z).length()
	return r >= ZONE_IN and r <= ZONE_OUT and absf(angle_difference(zone_at, atan2(at.x, at.z))) <= PI / 4


# Whether a spot is inside the serving ring.
func in_ring(at: Vector3) -> bool:
	return Vector2(at.x, at.z).length() < SERVE_DIST


# The aim: on the net when the cursor is over it, else on the ground.
func aim_point() -> Vector3:
	var m := get_viewport().get_mouse_position()
	var from := cam.project_ray_origin(m)
	var dir := cam.project_ray_normal(m)
	var net_pt = Plane(Vector3.UP, Ball.NET_TOP + Ball.R).intersects_ray(from, dir)
	# exactly at the cursor
	if net_pt != null and Vector2(net_pt.x, net_pt.z).length() < Ball.NET_R:
		return Vector3(net_pt.x, Ball.NET_TOP + Ball.R, net_pt.z)
	return ground_point()


func ground_point() -> Vector3:
	var m := get_viewport().get_mouse_position()
	var on_ground = Plane(Vector3.UP, Ball.R).intersects_ray(cam.project_ray_origin(m), cam.project_ray_normal(m))
	return on_ground if on_ground != null else Vector3(0, Ball.R, 0)


func on_net(p: Vector3) -> bool:
	return p.y > Ball.R + 0.01


# Spin from dragging while a spike charges: up topspin, down backspin, left and right side spin.
func drag_spin() -> Vector2:
	var d := (get_viewport().get_mouse_position() - press) / SPIN_DRAG
	if not spiking or redirecting() or d.length() < 0.15:  # dead zone for a still hand
		return Vector2.ZERO
	return Vector2(clampf(d.x, -1, 1), clampf(-d.y, -1, 1))


# Flicking: with the key held inside the serve line, the drag sets the ball's exit heading instead of spin.
func redirecting() -> bool:
	return Settings.down("redirect") and in_ring(players[0].position) and not serving


# How far a flick may turn the ball: 75 degrees at the serve line, up to 155 at the rim.
func flick_limit(at: Vector3) -> float:
	return lerpf(deg_to_rad(155), deg_to_rad(75), clampf((Vector2(at.x, at.z).length() - 1.1) / (SERVE_DIST - 1.1), 0, 1))


# A flick's exit heading: limited by position and timing, slower the sharper it turns (length = pace kept).
func flick(at: Vector3, want: Vector3, timing := 1.0) -> Vector3:
	var through := -Vector3(at.x, 0, at.z).normalized()
	var limit := flick_limit(at)
	var by := clampf(through.signed_angle_to(want, Vector3.UP), -limit, limit) * lerpf(0.6, 1.0, clampf(timing, 0, 1))
	return through.rotated(Vector3.UP, by) * (1.0 - 0.2 * absf(by) / deg_to_rad(155))


# The heading a flick drag asks for, relative to the camera; zero for none.
func drag_steer() -> Vector3:
	var d := (get_viewport().get_mouse_position() - press) / SPIN_DRAG
	if not spiking or not redirecting() or d.length() < 0.15:
		return Vector3.ZERO
	return Vector3(d.x, 0, d.y).normalized().rotated(Vector3.UP, cam.yaw + cam.pan)


# The released shot: a spike if the charge began on the net, else a bump to the cursor.
func shoot(power: float, timing: float) -> bool:
	return hit(0, spiking, shot_target, power, timing, shot_spin)


# Previews the shot being charged.
func preview() -> void:
	var line := []
	if held and tossing and server == 0 and rally and not get_tree().paused:
		# toss: its arc
		var v := toss_vel()
		for i in 31:
			var t: float = 2 * v.y / Ball.G * i / 30.0
			line.append(ball.position + v * t + Vector3.DOWN * 0.5 * Ball.G * t * t)
	elif charging and spiking and rally and ball.live and may(0) and not demo:
		# spike: a copy of the ball flies through the net physics, and the start of its path is drawn
		var me: Node3D = players[0]
		var copy := Ball.new()
		copy.position = ball.position if ball.position.distance_to(me.position + Vector3.UP) <= REACH else me.position + Vector3.UP * SWEET_UP
		copy.spike(lock, spike_speed(clampf(charge_t / CHARGE_TIME, 0, 1), copy.position.y))
		copy.spin = drag_spin()
		copy.steer = flick(me.position, drag_steer()) if drag_steer() != Vector3.ZERO else Vector3.ZERO
		copy.lift = 2.0 * clampf(me.position.y / 2.0, 0, 1)
		var off := [false]
		copy.net_hit.connect(func(rim: bool): off[0] = not rim)
		for i in 90:
			copy.step(1.0 / 60)
			if off[0]:
				break
		while off[0] and line.size() < 18:  # 0.3 s of flight
			copy.step(1.0 / 60)
			line.append(copy.position)
		copy.free()
	Ball.ribbon(path[0], line, Color(Settings.INK.srgb_to_linear(), 0.55), 0.085)
	Ball.ribbon(path[1], line, Color(Settings.data.aim_colour).srgb_to_linear(), 0.055)


func _unhandled_input(event: InputEvent) -> void:
	if demo or page >= 0 or show.doing != "" and not Settings.is_bind(event, "camera"):
		return
	# every other control can be rebound
	if not (event is InputEventKey or event is InputEventMouseButton) or event.is_echo():
		return
	if freeplay and Settings.is_bind(event, "restart"):  # matches restart from the pause menu
		homing = HOMING if event.pressed else 0.0
		if event.pressed:
			recall()
	elif event.pressed and Settings.is_bind(event, "camera"):
		settings.cycle("camera_focus")
	elif Settings.is_bind(event, "hit") or Settings.is_bind(event, "bump"):
		var spike: bool = Settings.is_bind(event, "hit")  # one button spikes, the other bumps
		if event.pressed:
			if roaming() and not held and not ball.live and Vector2(ball.position.x - players[0].position.x, ball.position.z - players[0].position.z).length() < PICK_UP:
				recall()
				return
			if held:  # a serve is a toss, then a hit
				if server == 0 and rally and not spike and in_zone() and not drill.feeding():  # the toss uses the bump button, inside the zone
					tossing = true
					charge_t = 0.0
				return
			if whiff > 0:
				return
			charging = 1
			charge_t = 0.0
			press = get_viewport().get_mouse_position()
			lock = aim_point()
			spiking = spike
		elif tossing and not spike:
			if held:
				toss(toss_vel())
			tossing = false
		elif charging and spiking == spike:
			# the shot goes on release, never before
			shot_target = lock if spiking else aim_point()
			shot_spin = drag_spin()
			shot_steer = drag_steer()
			charging = 0
			buffer_power = clampf(charge_t / CHARGE_TIME, 0, 1)
			# an early spike waits for the ball to reach the sweet spot
			if not shoot(buffer_power, 1.0):
				buffer = SWING if spiking else GRACE


func _physics_process(dt: float) -> void:
	if homing > 0:
		homing -= dt
		if homing <= 0 and freeplay:
			players[0].diving = 0.0
			players[0].recover = 0.0
			serve()  # also places the player
	cool -= dt
	whiff -= dt
	zone.visible = held and serving and rally and not demo  # shown until the toss
	zone.rotation.y = zone_at
	var tint := Color(0.2, 0.9, 0.3) if in_zone() else Color(1, 0.2, 0.15)
	zone.material_override.albedo_color = Color(tint, 0.25)
	zone.get_child(0).material_override.albedo_color = Color(tint, 0.95)
	if receiving and touches == 0 and rally and ball.live and ball.position.y > SERVE_HIGH:
		lose(before(turn), "Serve bounced above head height")  # judged when it gets that high
	since_net += dt
	var me: Node3D = players[0]
	if charging or tossing:
		charge_t += dt
	elif buffer > 0:
		buffer -= dt
		if may(0) and shoot(buffer_power, 1.0):  # an automatic swing never costs a double touch
			buffer = 0.0
		elif buffer <= 0 and spiking:  # a miss: the arm swings and needs a moment to recover
			whiff = WHIFF
			me.swing(me.position + Vector3.UP * SWEET_UP)
	if me.human:
		me.poised = redirecting()
	me.charge = clampf(charge_t / CHARGE_TIME, 0.05, 1) if charging or tossing else 0.0
	for i in n:
		var p: Node3D = players[i]
		if p.diving > 0 and touches < 3 and may(i):
			if not p.human:  # a bot's dive digs up any ball it reaches
				var in_front := Vector2(p.position.x, p.position.z) * 0.7
				hit(i, false, Vector3(in_front.x, Ball.R, in_front.y), 0.3)
			# the human must hold bump through the dive; a longer hold plays it lower
			elif charging and not spiking and hit(i, false, aim_point(), clampf(charge_t / CHARGE_TIME, 0, 1)):
				charging = 0
				learn("dig")
		body_contact(i)
		if p.on_net and rally and not held:
			lose(team(i), "%s landed on the net" % WHO[i])


func _process(dt: float) -> void:
	if held:
		# held out in front, toward the net, at waist height
		var holder: Node3D = players[1 if drill.feeding() else server]  # the coach holds it in a feeding drill
		var front: Vector3 = (-holder.seen() * Vector3(1, 0, 1)).normalized() if holder.seen().length() > 0.1 else Vector3.FORWARD
		ball.position = holder.seen() + front * 0.62 + front.cross(Vector3.UP) * 0.16 + Vector3.UP * 0.74
	if gearing:  # the ball on show, turning over the net
		ball.position = $Net.position + Vector3.UP * (0.85 + 0.06 * sin(Time.get_ticks_msec() / 600.0))
		ball.facing = Basis(Vector3(0.3, 1, 0).normalized(), 0.9 * dt) * ball.facing
	for i in players.size():
		players[i].look = ball.seen()
		discs[i].position = players[i].seen() - players[i].position + Vector3.UP * 0.012
	if profiling:
		players[0].look = players[0].position + Vector3(0, 1.2, -5)
	var me: Node3D = players[0]
	var can_hit: bool = not demo and rally and ball.live and may(0) and ball.position.distance_to(me.position + Vector3.UP) <= REACH
	# the outline whitens near the sweet spot, scaled by charge
	var white := 0.0
	if can_hit and ball.vel.y <= 1.5:
		var off: float = ball.position.distance_to(me.position + Vector3.UP * SWEET_UP) - SWEET
		white = (1.0 - clampf(off / 0.9, 0, 1)) * lerpf(0.35, 1.0, clampf(charge_t / CHARGE_TIME, 0, 1) if charging else 0.0)
	shine = move_toward(shine, white, dt / 0.2)
	ball.glow(Color.WHITE, shine)
	me.ring.mesh.material.albedo_color = Color(0.2, 1, 0.3) if can_hit else Color(1, 1, 1)
	cam.follow(dt)
	if demo:
		reel += dt / Engine.time_scale  # real seconds
		if (reel > 30 or over) and not profiling:  # starts a new match
			reel = 0.0
			set_mode(2 if randf() < 0.6 else 1)
	if ball.in_net:  # the net sags under the ball
		var at: Vector3 = ball.seen()
		$Net.press(Vector2(at.x, at.z), Ball.NET_TOP + Ball.R - at.y)
	var aim := lock if charging and spiking else aim_point()  # a charging spike keeps its aim while the mouse drags
	preview()
	$Aim.position = aim
	# yellow: spike, red: bump
	$Aim.mesh.material.set_shader_parameter("tint", Ball.FLICK if redirecting() else ((Color(0.75, 0.4, 1.0) if Ball.inside(Vector2(aim.x, aim.z).length()) < Ball.POCKET_SHARE else Color(1, 0.9, 0.1)) if on_net(aim) else Color(1, 0.3, 0.25)))  # cyan: flick, purple: pocket
	$Aim.mesh.material.set_shader_parameter("power", me.charge)  # the ring fills with the charge
	land.visible = ball.live and not show.busy() and Settings.data.show_landing_marker and not demo
	land.mesh.material.set_shader_parameter("near", 1.0 - clampf(ball.land_time() / 1.4, 0, 1))
	land.position = ball.at(ball.land_time()) * Vector3(1, 0, 1) + Vector3.UP * 0.02
