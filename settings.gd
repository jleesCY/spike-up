extends CanvasLayer
# The settings screen and the saved data. Other scripts read Settings.data.<key>, is_bind() and down().

signal keep_view  # save_view() stores the current camera
signal changed(key: String)
signal settled  # a colour picker has closed
signal closed
signal menu_requested  # Esc during a game

const PATH := "user://settings.json"  # its folder is set in project.godot, and must stay the same in every version
const ROOM := Vector2(1152, 680)  # smallest window the menus fit in at full size
const BIG := Vector2(1920, 1080)  # largest window they are not enlarged in
const RECENT := 5  # how many of the colours last picked are kept
const ONOFF := {false: "Off", true: "On"}
const INK := Color(0.13, 0.17, 0.33)
const CREAM := Color(1, 0.97, 0.88)
const ORANGE := Color(1, 0.55, 0.15)
const GREEN := Color(0.3, 0.78, 0.4)
const YELLOW := Color(1, 0.82, 0.2)  # rim and ball
const DEEP := Color(0.05, 0.07, 0.2)  # shadows and dark edges
const SAND := Color(0.95, 0.89, 0.74)  # inset on cream
const ACCENT := [Color(0.99, 0.82, 0.24), Color(0.96, 0.96, 0.94), Color(0.14, 0.14, 0.17), Color(1.0, 0.5, 0.15), Color(0.4, 0.8, 0.3), Color(0.95, 0.45, 0.7), Color(0.25, 0.55, 0.95)]
# colour suggestions; the first, transparent, means automatic
const TONE := [Color(0, 0, 0, 0), Color(0.62, 0.42, 0.3), Color(1.0, 0.8, 0.62), Color(0.84, 0.6, 0.44), Color(0.97, 0.75, 0.61), Color(0.42, 0.28, 0.2), Color(0.78, 0.62, 0.42)]
const LOCKS := [Color(0, 0, 0, 0), Color(0.13, 0.1, 0.1), Color(0.93, 0.72, 0.25), Color(0.42, 0.28, 0.2), Color(0.8, 0.33, 0.13), Color(0.45, 0.8, 0.2), Color(0.25, 0.5, 0.95), Color(0.95, 0.45, 0.7)]
const KIT := [Color(0, 0, 0, 0), Color(0.99, 0.82, 0.24), Color(0.96, 0.96, 0.94), Color(0.14, 0.14, 0.17), Color(1.0, 0.5, 0.15), Color(0.4, 0.8, 0.3), Color(0.95, 0.45, 0.7), Color(0.25, 0.55, 0.95)]
const LEGS := [Color(0, 0, 0, 0), Color(0.27, 0.27, 0.27), Color(0.15, 0.17, 0.35), Color(0.94, 0.94, 0.92), Color(0.75, 0.66, 0.48), Color(0.3, 0.5, 0.35)]
# ball and net suggestions; the last, transparent, means automatic
const PAINTS := [Color(1, 0.86, 0.12), Color(0.96, 0.96, 0.94), Color(0.12, 0.12, 0.14), Color(1.0, 0.5, 0.12), Color(0.4, 0.8, 0.3), Color(0.95, 0.45, 0.7), Color(0.25, 0.55, 0.95), Color(0.92, 0.26, 0.24), Color(0.58, 0.36, 0.9), Color(0, 0, 0, 0)]
const EXTRAS := {1: "Earrings", 9: "Headphones", 17: "Flower", 18: "Eye black", 6: "Scarf", 16: "Bow tie", 10: "Chain", 11: "Medal", 5: "Whistle", 2: "Backpack", 7: "Cape", 15: "Wings", 13: "Bum bag", 3: "Wristbands", 4: "Watch", 8: "Gloves", 12: "Knee pads", 14: "Long socks"}
const EXTRA_COLOURS := {1: "#f5f5f0", 9: "#242429", 17: "#f273b3", 18: "#242429", 10: "#fcd13d", 11: "#fcd13d", 5: "#fcd13d", 4: "#242429", 14: "#f5f5f0"}  # the rest use the team's colour
# Each setting: key, page, label, default, choices, description. Choices: {value: name}, where a list as default
# allows several; [min, max, step, shown scale, unit]; or, for a colour, the name of its automatic colour (or ""),
# then its suggestions, and [row it belongs to, options it applies to].
static var SPEC := [
	["match_teams", "Kept", "Teams", 2, {2: "2", 3: "3"}, "Two teams face each other. Three play in a loop: you hit to the next team and receive from the one before."],
	["environment", "Kept", "Environment", 0, {-2: "", -1: "", 0: "", 1: "", 2: "", 3: "", 4: "", 5: "", 6: ""}, "The environment last picked on the home page: main.gd map numbers."],
	["team_size_0", "Team", "Blue team", 2, {1: "1", 2: "2"}, "Your team: you alone, or with a partner."],
	["team_size_1", "Team", "Red team", 2, {1: "1", 2: "2"}, "One player or two. A lone player may touch the ball three times running; a pair must take turns."],
	["team_size_2", "Team", "Green team", 2, {1: "1", 2: "2"}, "One player or two. A lone player may touch the ball three times running; a pair must take turns."],
	["points_to_win", "Match", "Points to win", 11, {11: "11", 15: "15", 21: "21"}, "First to this many points."],
	["win_by_two", "Match", "Win by 2", true, ONOFF, "On: the winner must be two points ahead. Off: the first to the points wins."],
	["aim_colour", "Game", "Aim mark colour", "#fcd13d", "", "The colour of the dot at the centre of the aim ring, and of the line that shows where a shot will go.", ACCENT],
	["show_reach_ring", "Game", "Player reach ring", true, ONOFF, "The ring on the ground showing how far you can reach."],
	["show_landing_marker", "Game", "Ball landing marker", true, ONOFF, "The mark where the ball will land."],
	["show_control_hints", "Game", "Control hints", true, ONOFF, "The control reminders on screen during play."],
	["camera_focus", "Camera", "Camera follows", 0, {0: "Player", 1: "Ball", 2: "Net"}, "What the camera keeps in the middle. It pulls back as you get far from it."],
	["camera_rotate", "Camera", "Auto rotate", true, ONOFF, "Swing the camera round to stay behind you as you circle the net, so you always hit away from the camera."],
	["camera_shake", "Camera", "Camera shake", true, ONOFF, "Kick the camera on big hits and blocks."],
	["camera_zoom", "Camera", "Starting distance", 1.0, [0.5, 2.5, 0.01, 100.0, "%"], "How far back the camera starts. The scroll wheel changes it during play."],
	["camera_angle", "Camera", "Starting angle", 49.0, [15.0, 85.0, 1.0, 1.0, "°"], "How high the camera starts: low is near the ground, high is overhead. Hold the tilt key and scroll to change it during play."],
	["camera_swing", "Camera", "Starting swing", 0.0, [-180.0, 180.0, 1.0, 1.0, "°"], "How far round to the side the camera starts. Hold the swing key and scroll to change it during play."],
	["camera_fov", "Camera", "Field of view", 65.0, [50.0, 90.0, 1.0, 1.0, "°"], "Wider sees more of the court, narrower brings the net closer."],
	["show_fps", "Graphics", "Frame counter", false, ONOFF, "Show frames per second at the top left of the screen."],
	["graphics", "Graphics", "Preset", 2, {0: "Fast", 1: "Balanced", 2: "Best"}, "Sets everything below in one go. Fast gives the highest frame rate, Best the best picture."],
	["gfx_aa", "Graphics", "Smooth edges", 3, {0: "Off", 1: "FXAA", 2: "2x", 3: "4x"}, "Anti-aliasing. FXAA is nearly free; 2x and 4x are sharper and cost more."],
	["gfx_shadows", "Graphics", "Shadows", 3, {0: "Off", 1: "Low", 2: "Medium", 3: "High"}, "How sharp and soft the sun's shadows are."],
	["gfx_ssao", "Graphics", "Contact shading", true, ONOFF, "Soft darkening where things meet the ground and each other."],
	["gfx_scale", "Graphics", "Render scale", 1.0, [0.5, 1.0, 0.05, 100.0, "%"], "Draw the 3D picture at a lower resolution and stretch it. Lower is faster and blurrier; menus and text stay sharp."],
	["fullscreen", "Display", "Fullscreen", false, ONOFF, "Fill the whole screen."],
	["vsync", "Display", "VSync", true, ONOFF, "Match the screen's refresh rate to stop tearing."],
	["max_fps", "Display", "Frame rate limit", 0, {0: "None", 60: "60", 120: "120", 144: "144"}, "Cap frames per second."],
	["master_volume", "Audio", "Master volume", 1.0, [0.0, 1.0, 0.05, 100.0, "%"], "Volume of everything."],
	["menu_music", "Audio", "Menu music", 0, {0: "Full", 1: "Mellow", 2: "Off"}, "Which take of the theme plays on the home page."],
	["music_volume", "Audio", "Menu music volume", 0.7, [0.0, 1.0, 0.05, 100.0, "%"], "How loud the music is on the home page."],
	["game_music", "Audio", "Match music", 1, {0: "Full", 1: "Mellow", 2: "Off"}, "Which take of the theme plays during a match."],
	["match_volume", "Audio", "Match music volume", 0.7, [0.0, 1.0, 0.05, 100.0, "%"], "How loud the music is during a match, the teams' introduction song included."],
	["player_name", "Profile", "Name", "You", null, "Your name on the score card and in the calls. Up to 12 letters."],
	["look_skin_tone", "Profile", "Skin", "#d69970", "", "Your skin.", TONE],
	["look_face", "Profile", "Eyes", 0, {11: "None", 0: "Round", 1: "Lashes", 2: "Fierce", 3: "Happy", 4: "Sleepy", 5: "Big", 6: "Wide open", 7: "Side-eye", 8: "Wink", 9: "Dots", 10: "Stars"}, "The look in your eyes."],
	["look_face_tint", "Profile", "Eye colour", "#403847", "", "Your eyes.", LOCKS, ["look_face"]],
	["look_brows", "Profile", "Eyebrows", 0, {0: "None", 1: "Thin", 2: "Thick", 3: "Angry", 4: "Worried", 5: "Raised", 6: "One long one"}, "Your eyebrows."],
	["look_brows_tint", "Profile", "Eyebrow colour", "", "Hair", "Your eyebrows.", LOCKS, ["look_brows"]],
	["look_mouth", "Profile", "Mouth", 0, {10: "None", 0: "Smile", 1: "Smirk", 2: "Grin", 3: "Laugh", 4: "Straight", 5: "Frown", 6: "Surprised", 7: "Tongue out", 8: "Cat", 9: "Teeth"}, "Your mouth."],
	["look_hair", "Profile", "Hair", 0, {8: "None", 0: "Fringe", 2: "Spiky", 3: "Quiff", 13: "Side part", 14: "Flat top", 18: "Curly", 12: "Afro", 9: "Mohawk", 19: "Mullet", 16: "Bob", 7: "Long", 6: "Ponytail", 15: "Braids", 4: "Bun", 5: "Twin buns", 17: "Top knot", 11: "Buzz cut", 10: "Balding", 20: "Comb-over"}, "Your hair. A hat holds down what is inside it."],
	["look_hair_tint", "Profile", "Hair colour", "#211a1a", "", "Your hair.", LOCKS, ["look_hair"]],
	["look_beard", "Profile", "Facial hair", [], {1: "Stubble", 2: "Moustache", 9: "Handlebar moustache", 8: "Soul patch", 5: "Small chin beard", 7: "Goatee", 3: "Chin beard", 6: "Sideburns", 11: "Mutton chops", 10: "Chin strap", 4: "Full beard", 12: "Long beard"}, "Any of these together."],
	["look_beard_tint", "Profile", "Facial hair colour", "", "Hair", "All your facial hair.", LOCKS, ["look_beard"]],
	["look_hat", "Profile", "Headwear", 0, {0: "None", 1: "Cap", 8: "Backwards cap", 2: "Beanie", 9: "Pom-pom beanie", 3: "Headband", 4: "Visor", 5: "Bucket hat", 6: "Bandana", 7: "Top hat", 10: "Cowboy hat", 11: "Crown"}, "What you wear on your head."],
	["look_hat_tint", "Profile", "Headwear colour", "", "Team", "Your headwear.", KIT, ["look_hat"]],
	["look_hat_tint2", "Profile", "Trim", "#f5f5f0", "Team", "A cap's peak, a hat's band, a beanie's cuff, a crown's jewels.", KIT, ["look_hat", 1, 2, 4, 5, 6, 7, 8, 9, 10, 11]],
	["look_glasses", "Profile", "Eyewear", 0, {0: "None", 1: "Glasses", 2: "Sunglasses", 3: "Square shades", 4: "Sport shades", 6: "Star shades", 7: "Goggles", 5: "Eye patch"}, "What you wear on your face."],
	["look_glasses_tint", "Profile", "Frame", "#242429", "Team", "The frame, or the patch.", KIT, ["look_glasses"]],
	["look_glasses_tint2", "Profile", "Lenses", "#408cf2", "Team", "The lenses.", KIT, ["look_glasses", 2, 3, 4, 6, 7]],
	["look_top", "Profile", "Top", 0, {0: "Tee", 1: "Long sleeve", 14: "Tank top", 11: "Polo shirt", 13: "Jersey", 2: "Shirt and tie", 4: "Braces", 16: "Sweater", 10: "Hoodie", 9: "Jacket", 15: "Varsity jacket", 5: "Puffer vest", 8: "Blazer", 3: "Suit", 17: "Dungarees"}, "The cut of your top."],
	["look_top_tint", "Profile", "Top colour", "", "Team", "Your top. Team wears your team's colour.", KIT, ["look_top"]],
	["look_top_tint2", "Profile", "Second colour", "#f5f5f0", "Team", "Collar and cuffs, the shirt underneath, straps, strings, sleeves or number.", KIT, ["look_top", 2, 3, 4, 5, 8, 9, 10, 11, 13, 15]],
	["look_top_tint3", "Profile", "Tie", "#c73a35", "Team", "Your tie.", KIT, ["look_top", 2, 3]],
	["look_number", "Profile", "Number", "7", null, "The number on your jersey, one or two digits.", ["0123456789", 2], ["look_top", 13]],
	["look_letter", "Profile", "Letter", "L", null, "The letter on your varsity jacket.", ["ABCDEFGHIJKLMNOPQRSTUVWXYZ", 1], ["look_top", 15]],
	["look_pattern", "Profile", "Pattern", 0, {0: "Plain", 1: "Stripes", 2: "Pinstripes", 3: "Two halves", 4: "Checks", 5: "Dots", 6: "Squares", 7: "Fade"}, "Printed on your top."],
	["look_pattern_tint", "Profile", "Pattern colour", "#f5f5f0", "Team", "The pattern on your top.", KIT, ["look_pattern"]],
	["look_bottoms", "Profile", "Bottoms", 0, {0: "Shorts", 8: "Belted shorts", 1: "Trousers", 3: "Belted trousers", 6: "Track pants", 7: "Cargo trousers", 4: "Skirt", 5: "Long skirt"}, "Shorts, trousers or a skirt."],
	["look_bottoms_tint", "Profile", "Bottoms colour", "#262b59", "Team", "Your shorts, trousers or skirt.", LEGS, ["look_bottoms"]],
	["look_bottoms_tint2", "Profile", "Belt, stripe or flaps", "#8c5a33", "Team", "The belt, a track suit's stripe, or the flaps of the pockets.", KIT, ["look_bottoms", 3, 6, 7, 8]],
	["look_shoe_tint", "Profile", "Shoes", "#f5f5f0", "Team", "Your shoes.", KIT],
	["look_extras", "Profile", "Extras", [], EXTRAS, "Any of these together, each in its own colour."],
	["gear_ball_style", "Gear", "Ball pattern", 0, {0: "Ribs", 1: "Beach ball", 2: "Rings", 3: "Dots"}, "The markings on the ball."],
	["gear_ball_colour", "Gear", "Ball colour", "#ffdb1f", "", "The ball itself.", PAINTS, ["gear_ball_style"]],
	["gear_ball_marks", "Gear", "Marking colour", "", "Darker", "The ball's markings.", PAINTS, ["gear_ball_style"]],
	["gear_net_rim", "Gear", "Net rim", "#ffdb1f", "", "The ring round the net.", PAINTS],
	["gear_net_cords", "Gear", "Netting", "#1f1f24", "", "The net itself.", PAINTS],
	["gear_net_legs", "Gear", "Net legs", "#1f1f24", "", "The legs, joints and hooks.", PAINTS],
	["sfx_volume", "Audio", "Effects volume", 1.0, [0.0, 1.0, 0.05, 100.0, "%"], "Volume of hits, the net and the whistle."],
	["ambient_volume", "Audio", "Ambient volume", 0.5, [0.0, 1.0, 0.05, 100.0, "%"], "Volume of the sounds of each place: waves, birds, crickets, wind."],
]
# Controls: action, label, default, description. Positive codes are physical keys, negative ones mouse buttons.
const BINDS := [
	["up", "Move up", KEY_W, "Away from the camera."],
	["down", "Move down", KEY_S, "Toward the camera."],
	["left", "Move left", KEY_A, ""],
	["right", "Move right", KEY_D, ""],
	["sprint", "Sprint", KEY_SHIFT, "Hold to run faster, or tap a movement key twice and keep it held. Costs stamina."],
	["jump", "Jump", KEY_SPACE, "Hold to load, release to jump. A spike from higher up bounces higher off the net."],
	["dive", "Dive", KEY_CTRL, "Lunge the way you are moving. Hold bump as you go to dig the ball up."],
	["hit", "Spike", -MOUSE_BUTTON_LEFT, "Click, or hold to charge, and it goes to the cursor. Drag while charging for spin."],
	["bump", "Bump / serve toss", -MOUSE_BUTTON_RIGHT, "A slow, high pass to the cursor: a longer hold goes lower and shorter. Also tosses the serve."],
	["redirect", "Flick", KEY_E, "Hold with a spike at the net, and drag to steer the ball off it."],
	["restart", "Ball to hand", KEY_R, "In freeplay, the ball comes back to your hand. Hold it to go back to where you started too."],
	["camera", "Camera view", KEY_V, "Follow the player, the ball or the net."],
	["zoom", "Camera zoom", KEY_Z, "Hold and scroll. Tap twice for your saved default."],
	["pan", "Camera swing", KEY_X, "Hold and scroll to swing left or right. Tap twice for your saved default."],
	["tilt", "Camera angle", KEY_C, "Hold and scroll to tilt up or down. Tap twice for your saved default."],
]
const PICTURED := ["show_reach_ring", "show_landing_marker", "show_control_hints"]  # choices drawn on their buttons
const SKILLS := ["Easy", "Normal", "Hard"]
const NAMES := ["Milo", "Zoe", "Finn", "Ruby", "Otis", "Nell", "Jax", "Ivy", "Theo", "Luna", "Gus", "Pip", "Remy", "Kit", "Bea", "Hugo", "Wren", "Cleo", "Arlo", "Dot"]
const OWNER := "jlees"  # the name shown in the credits
# The Credits tab: [heading, lines].
const CREDITS := [
	["Spike Up!", ["A game by %s" % OWNER, "Programmed by %s with the help of Claude" % OWNER]],
	["Music", ["Programmed and arranged by %s, alongside Suno" % OWNER, "Main theme, mellow theme and versus theme"]],
	["3D models", ["Kenney (kenney.nl), CC0", "Characters: Mini Characters, reshaped for this game", "Places: Nature, Pirate, Furniture, Survival, Graveyard, Fantasy Town, Watercraft, Coaster, Car and Racing Kits, and the Commercial, Industrial, Roads and Suburban City Kits"]],
	["Sounds", ["Whistle, ball and more: mixed from the Versilian Community Sample Library, CC0", "Slaps and grass: The Designer's Choice by Nicholas A. Judy, CC0", "Slaps and sand: Red Library, USC Cinema and Sunset Editorial, CC0", "Swishes: qubodup, from Sonic Pi's samples, CC0", "Surf: \"Beach Ocean Waves\" by jasinski, CC0", "Birds: \"Ambient Bird Sounds\" by isaiah658, CC0", "Crickets: \"Crickets Ambient Noise - Loopable\", from opengameart.org, CC0", "Wind: \"Park Ambiences\", from opengameart.org, CC0", "Everything else was made for this game"]],
	["Font", ["Fredoka, copyright 2016 The Fredoka Project Authors, SIL Open Font License 1.1 (scripts.sil.org/OFL)"]],
	["Engine and add-ons", ["Godot Engine (godotengine.org), MIT licence", "Discord Rich Presence, copyright 2026 SlayHorizon (Ekonia Online), MIT licence"]],
]
const RED := Color(0.92, 0.26, 0.24)

static var DEFAULTS := {}  # key: default
static var data := {}
static var binds := {}
static var bots := []  # the five bots of the match set-up: {name, skill, look}
static var best := 0  # longest freeplay streak
static var recent := []  # the colours last picked, newest first, as hex
static var picking := false  # a colour picker is open
static var looks := [{}, {}, {}, {}, {}]  # saved looks, as look_now() returns them; empty slots are {}
static var fonts := {}
static var shared: Theme

var waiting := ""  # the action waiting for a new key
var bind_buttons := {}

var resume := Button.new()
var fps := Label.new()  # frame counter
var counter := CanvasLayer.new()
var in_match := true  # false on the home page
static var asking := false  # a question is open, and Esc answers it
var match_only: Array[Control] = []
var tabs := TabContainer.new()
var card := PanelContainer.new()


# Checks a saved value: a wrong type or unknown option becomes the default.
static func _static_init() -> void:
	for n in EXTRAS:  # a colour row for each extra
		SPEC.append(["look_extra_%d" % n, "Profile", EXTRAS[n], EXTRA_COLOURS.get(n, ""), "Team", "The colour of this extra.", KIT, ["look_extras", n]])
	for row in SPEC:
		DEFAULTS[row[0]] = row[3]
	load_data()


static func clean(row: Array, v: Variant) -> Variant:
	var def: Variant = row[3]
	if row[4] is String:  # a colour
		if v is float or v is int:  # an index into the suggestions
			v = "" if v < 0 or v >= row[6].size() or row[6][v].a == 0 else "#" + row[6][v].to_html(false)
		elif not v is String or v != "" and not Color.html_is_valid(v):
			return def
		return def if v == "" and row[4] == "" else "" if v == "" else "#" + Color(v).to_html(false)
	if def is Array:  # several allowed
		var picked: Array = v if v is Array else [v]
		return row[4].keys().filter(func(k): return picked.any(func(p): return (p is float or p is int) and p == k))
	if def is String:
		var s: String = typed(row, v.strip_edges()) if v is String else ""
		return s if s != "" else def
	if def is bool:
		return v if v is bool else def
	if not (v is float or v is int):
		return def
	if row[4] is Array:
		return snappedf(clampf(v, row[4][0], row[4][1]), row[4][2])  # rounded as the slider shows it
	return int(v) if int(v) == v and row[4].has(int(v)) else def


# Filters typed text by length and, for some rows, by allowed characters (row[6]).
static func typed(row: Array, text: String) -> String:
	if row.size() <= 6:
		return text.left(12)
	return "".join(Array(text.to_upper().split("")).filter(func(ch): return ch in row[6][0])).left(row[6][1])


static func load_data() -> void:
	var copy := PATH + ".bak"  # the save before the last one
	var old := OS.get_data_dir().path_join("%s/app_userdata/Spike Up!/settings.json" % ("godot" if OS.has_feature("linux") else "Godot"))
	if not FileAccess.file_exists(PATH) and not FileAccess.file_exists(copy) and FileAccess.file_exists(old):
		DirAccess.copy_absolute(old, PATH)  # from the folder used before
	for path in [PATH, copy]:
		if FileAccess.file_exists(path):
			var json := JSON.new()
			if json.parse(FileAccess.get_file_as_string(path)) == OK and json.data is Dictionary:
				read(json.data)
				return
			DirAccess.rename_absolute(path, path + ".bad")  # unreadable: put aside
	read(null)


# Loads saved values: unknown keys are dropped, missing ones get defaults, and older keys are converted.
static func read(saved: Variant) -> void:
	for row in SPEC:
		var key: String = "match_size" if row[1] == "Team" and saved is Dictionary and not saved.has(row[0]) else row[0]  # one size for all teams
		if key == "match_volume" and saved is Dictionary and not saved.has(key):
			key = "music_volume"  # one volume for both
		if key == "look_extras" and saved is Dictionary and not saved.has(key):
			key = "look_extra"  # a single extra
		data[row[0]] = clean(row, saved.get(key) if saved is Dictionary else null)
	var b: Variant = saved.get("binds") if saved is Dictionary else null
	var saved_v: Variant = saved.get("binds_v", 1) if saved is Dictionary else 4
	var old: bool = not (saved_v is float or saved_v is int) or saved_v < 4  # older key layout
	var taken := []
	for row in BINDS:
		var v: Variant = b.get(row[0]) if b is Dictionary and not (old and row[0] in ["sprint", "dive", "tilt", "redirect", "camera"]) else null
		var code: int = int(v) if v is float or v is int else 0
		binds[row[0]] = 0 if code in taken else code  # 0: no key yet
		taken.append(code)
	for row in BINDS:  # an action without a key gets its default
		if binds[row[0]] == 0 and not row[2] in binds.values():
			binds[row[0]] = row[2]
	for row in BINDS:  # or, when another action has that one, a default nobody uses
		if binds[row[0]] == 0:
			binds[row[0]] = BINDS.filter(func(r): return not r[2] in binds.values())[0][2]
	var top: Variant = saved.get("best") if saved is Dictionary else null
	best = maxi(0, int(top)) if top is float or top is int else 0
	var last: Variant = saved.get("recent") if saved is Dictionary else null
	recent = last.filter(func(c): return c is String and Color.html_is_valid(c)).slice(0, RECENT) if last is Array else []
	var kept: Variant = saved.get("looks") if saved is Dictionary else null
	for i in looks.size():
		var one: Variant = kept[i] if kept is Array and i < kept.size() else null
		looks[i] = {}
		if one is Dictionary and not one.is_empty():
			for row in SPEC:
				if row[1] == "Profile" and row[0] != "player_name":
					looks[i][row[0]] = clean(row, one.get(row[0]))
	var was: Variant = saved.get("bots") if saved is Dictionary else null
	var level: Variant = saved.get("bot_difficulty") if saved is Dictionary else null  # one level for all bots
	bots.clear()
	for i in 5:
		var bot: Variant = was[i] if was is Array and i < was.size() else null
		if not bot is Dictionary:
			bot = {"skill": level}
		var look := random_look()
		for row in SPEC:
			if look.has(row[0]) and bot.get("look") is Dictionary:
				look[row[0]] = clean(row, bot.look.get(row[0]))
		look.look_top_tint = ""  # a bot wears its team's colour
		var skill: Variant = bot.get("skill")
		bots.append({"name": clean(["", "", "", NAMES[i], null], bot.get("name")), "skill": clampi(skill, 0, 2) if skill is float or skill is int else 1, "look": look})


# The teams' sizes, and each player's team for given sizes: the first of every team in turn, then the seconds.
static func match_sizes() -> Array:
	return range(data.match_teams).map(func(t): return int(data["team_size_%d" % t]))


static func seating(sizes: Array) -> Array:
	var out := []
	for k in 2:
		for t in sizes.size():
			if sizes[t] > k:
				out.append(t)
	return out


static func random_look() -> Dictionary:
	var look := {}
	for row in SPEC:
		if row[1] == "Profile" and row[4] is Dictionary:
			look[row[0]] = row[4].keys().filter(func(k): return row[4][k] != "None" or row[0] == "look_hair").pick_random() if not row[0] in ["look_hat", "look_glasses", "look_brows", "look_pattern"] or randf() < 0.35 else row[3]  # these are often left out
			if row[3] is Array:
				look[row[0]] = row[4].keys().filter(func(_k): return randf() < 0.09)
		elif row[1] == "Profile" and row[4] == null and row.size() > 6:
			look[row[0]] = clean(row, "".join(range(row[6][1]).map(func(_k): return row[6][0][randi() % row[6][0].length()])))
		elif row[1] == "Profile" and row[4] is String:
			look[row[0]] = row[3] if randf() < 0.5 and not row[0] in ["look_skin_tone", "look_hair_tint"] else random_colour(row)
	return look


static func random_colour(row: Array) -> String:
	return "#" + row[6].filter(func(c): return c.a > 0).pick_random().to_html(false)


# A colour setting, or the given one if it is automatic.
static func colour(key: String, automatic: Color) -> Color:
	return Color(data[key]) if data[key] != "" else automatic


# The character's look: every Profile row but the name.
static func look_now() -> Dictionary:
	var look := {}
	for row in SPEC:
		if row[1] == "Profile" and row[0] != "player_name":
			look[row[0]] = data[row[0]]
	return look


# Sets several settings and saves once.
func put_all(what: Dictionary) -> void:
	for row in SPEC:
		if what.has(row[0]):
			set_value(row, what[row[0]], false)
	save()


# Writes to a new file first, so a crash never leaves half a save, and keeps the one before as a copy.
static func save() -> void:
	var out := data.duplicate()
	out.looks = looks
	out.recent = recent
	out.best = best
	out.binds = binds
	out.bots = bots
	out.binds_v = 4
	var f := FileAccess.open(PATH + ".new", FileAccess.WRITE)
	if not f or not f.store_string(JSON.stringify(out, "\t")):
		push_warning("The settings could not be saved")
		return
	f.close()
	if FileAccess.file_exists(PATH):
		DirAccess.rename_absolute(PATH, PATH + ".bak")
	DirAccess.rename_absolute(PATH + ".new", PATH)


# Whether this event is the one bound to the action.
static func is_bind(e: InputEvent, action: String) -> bool:
	return (e is InputEventKey and e.physical_keycode == binds[action]) or (e is InputEventMouseButton and -e.button_index == binds[action])


static func down(action: String) -> bool:
	var c: int = binds[action]
	return Input.is_mouse_button_pressed(-c) if c < 0 else Input.is_physical_key_pressed(c)


static func bind_name(action: String) -> String:
	var c: int = binds[action]
	if c < 0:
		return {1: "Left click", 2: "Right click", 3: "Middle click"}.get(-c, "Mouse %d" % -c)
	return OS.get_keycode_string(c)


func rebind(action: String, code: int) -> void:
	for other in binds:  # swaps keys when one is already in use
		if binds[other] == code:
			binds[other] = binds[action]
	binds[action] = code
	save()
	for a in bind_buttons:
		bind_buttons[a].text = bind_name(a)
	changed.emit("binds")


func set_value(row: Array, v: Variant, keep := true) -> void:  # keep: save at once
	v = clean(row, v)
	if data[row[0]] == v and row[0] != "graphics":  # a preset can be applied again
		return
	data[row[0]] = v
	apply(row[0])
	if keep:
		save()
	changed.emit(row[0])


# Gives a set-up bot a new level, or with level -1 a new random look and name.
func set_bot(i: int, level := -1) -> void:
	if level >= 0:
		bots[i].skill = level
	else:
		bots[i].name = NAMES.filter(func(n): return bots.all(func(b): return b.name != n)).pick_random()
		bots[i].look = random_look()
		bots[i].look.look_top_tint = ""
	save()
	changed.emit("bots")


# Stores the current camera as the default.
func save_view(zoom: float, angle: float, swing: float) -> void:
	put("camera_zoom", zoom)
	put("camera_angle", angle)
	put("camera_swing", swing)


# Step a choice setting to its next option, for a key press in the game.
func cycle(key: String) -> void:
	for row in SPEC:
		if row[0] == key:
			set_value(row, (data[key] + 1) % row[4].size())


# Applies the settings that belong to the engine.
func apply(key: String) -> void:
	var v: Variant = data[key]
	match key:
		"master_volume":
			AudioServer.set_bus_volume_linear(0, v)
		"ambient_volume":
			AudioServer.set_bus_volume_linear(AudioServer.get_bus_index("Ambient"), v)
		"sfx_volume":
			AudioServer.set_bus_volume_linear(AudioServer.get_bus_index("Sfx"), v)
		"fullscreen":
			# only on a change, so that a maximised window stays as it is
			if (DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN) != v:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if v else DisplayServer.WINDOW_MODE_WINDOWED)
		"vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if v else DisplayServer.VSYNC_DISABLED)
		"max_fps":
			Engine.max_fps = v


# Sets a setting by its key.
func put(key: String, v: Variant) -> void:
	for row in SPEC:
		if row[0] == key:
			set_value(row, v)


func _process(_dt: float) -> void:
	fps.visible = data.show_fps
	fps.text = "%d FPS" % Engine.get_frames_per_second()


# Scales the interface down in windows smaller than ROOM, and up in those larger than BIG.
func fit() -> void:
	var share := Vector2(get_window().size) / ROOM
	var more := Vector2(get_window().size) / BIG
	get_window().content_scale_factor = maxf(clampf(minf(share.x, share.y), 0.25, 1.0), minf(more.x, more.y))


func toggle() -> void:
	visible = not visible
	get_tree().paused = visible
	if visible:
		for c in match_only:
			c.visible = in_match
		resume.grab_focus()
		pop(card)
	else:
		closed.emit()


func _input(event: InputEvent) -> void:
	if waiting != "":
		var code := 0
		if event is InputEventKey and event.pressed:
			code = event.physical_keycode
		elif event is InputEventMouseButton and event.pressed and event.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			code = -event.button_index
		if code != 0:
			if code == KEY_ESCAPE:  # Esc cancels
				bind_buttons[waiting].text = bind_name(waiting)
			else:
				rebind(waiting, code)
			waiting = ""
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and not asking:
		if visible or not in_match:
			toggle()
		else:
			menu_requested.emit()
		get_viewport().set_input_as_handled()


func _ready() -> void:
	layer = 100
	visible = false
	process_mode = PROCESS_MODE_ALWAYS
	for bus in ["Sfx", "Music", "Ambient"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	for row in SPEC:
		apply(row[0])
	get_window().size_changed.connect(fit)
	fit()
	counter.layer = 101  # stays visible when this menu is hidden
	add_child(counter)
	fps.position = Vector2(12, 8)
	fps.add_theme_font_override("font", font())
	fps.add_theme_font_size_override("font_size", 20)
	fps.add_theme_color_override("font_color", Color(0.4, 1.0, 0.5))
	fps.add_theme_stylebox_override("normal", block(INK, 0, 10, 4, 3))
	counter.add_child(fps)

	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.1, 0.25, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.theme = make_theme()
	add_child(center)
	card.custom_minimum_size.x = 930
	center.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	card.add_child(col)
	col.add_child(ribbon("Settings", 36))

	tabs.tab_alignment = TabBar.ALIGNMENT_CENTER
	tabs.custom_minimum_size.y = 462
	col.add_child(tabs)
	for row in SPEC:
		if row[1] in ["Profile", "Gear", "Match", "Team", "Kept"]:  # shown elsewhere
			continue
		var page := tabs.get_node_or_null(row[1])
		if not page:
			page = VBoxContainer.new()
			page.name = row[1]
			page.add_theme_constant_override("separation", 6)
			tabs.add_child(page)
		add_row(page, row)
	var keep := Button.new()
	keep.text = "Save current view as default"
	keep.tooltip_text = "Make the distance, angle and swing you have now (from scrolling) the starting view. Tapping a camera key twice goes back to it."
	keep.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	keep.pressed.connect(func(): keep_view.emit())
	tabs.get_node("Camera").add_child(keep)
	match_only.append(keep)
	var controls := VBoxContainer.new()
	controls.name = "Controls"
	controls.add_theme_constant_override("separation", 10)
	tabs.add_child(controls)
	var reset := Button.new()
	reset.text = "Reset controls"
	reset.tooltip_text = "Put every key and mouse button back as it came."
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tinted(reset, RED)
	reset.pressed.connect(func():
		for row in BINDS:
			binds[row[0]] = row[2]
		rebind("up", KEY_W))
	controls.add_child(reset)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 9)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()  # scrolls when longer than the panel
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(grid)
	controls.add_child(scroll)
	for row in BINDS:
		var name_label := Label.new()
		name_label.text = row[1]
		name_label.add_theme_font_size_override("font_size", 18)
		grid.add_child(name_label)
		var b := Button.new()
		b.text = bind_name(row[0])
		b.tooltip_text = "Click, then press the new key or mouse button. Esc cancels."
		b.accessibility_name = row[1]
		b.custom_minimum_size = Vector2(170, 0)
		b.add_theme_font_size_override("font_size", 16)
		b.pressed.connect(func(): waiting = row[0]; b.text = "Press a key…")
		bind_buttons[row[0]] = b
		grid.add_child(b)
		var does := Label.new()
		does.text = row[3]
		does.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		does.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		does.add_theme_font_size_override("font_size", 15)
		does.add_theme_color_override("font_color", Color(INK, 0.65))
		grid.add_child(does)

	tabs.add_child(credits())

	resume.text = "Back"
	resume.tooltip_text = "Close the settings (Esc)"
	resume.custom_minimum_size = Vector2(190, 52)
	resume.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	resume.pressed.connect(toggle)
	col.add_child(resume)
	resume.add_theme_stylebox_override("normal", block(GREEN))
	resume.add_theme_color_override("font_color", Color.WHITE)
	juice(self)


# The Credits tab, ending with the MIT licence text.
func credits() -> ScrollContainer:
	var roll := ScrollContainer.new()
	roll.name = "Credits"
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.focus_mode = Control.FOCUS_ALL  # scrolls with the arrow keys
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roll.add_child(list)
	for part in CREDITS + [["The MIT licence", [Engine.get_license_text().strip_edges()]]]:
		for i in part[1].size() + 1:
			var line := Label.new()
			line.text = part[0] if i == 0 else part[1][i - 1]
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			line.add_theme_font_size_override("font_size", 24 if i == 0 else 17)
			if i == 0:
				line.add_theme_color_override("font_color", ORANGE)
			list.add_child(line)
	return roll


func add_row(page: Node, row: Array) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.custom_minimum_size.y = 46
	line.tooltip_text = row[5]
	page.add_child(line)
	var label := Label.new()
	label.text = row[2]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	if row[4] is String:
		var b := colour_button(row, colour.bind(row[0], Color.WHITE))
		b.custom_minimum_size = Vector2(92, 42)
		line.add_child(b)
	elif row[4] is Array:
		var o: Array = row[4]
		var shown := Label.new()
		shown.custom_minimum_size.x = 70
		shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var slider := HSlider.new()
		slider.min_value = o[0]
		slider.max_value = o[1]
		slider.step = o[2]
		slider.custom_minimum_size = Vector2(300, 32)
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_control(slider, row)
		var show := func(v: float): shown.text = "%d%s" % [roundi(v * o[3]), o[4]]
		var drag := [false]  # saves once, when the drag ends
		slider.drag_started.connect(func(): drag[0] = true)
		slider.drag_ended.connect(func(_moved): drag[0] = false; save())
		slider.value_changed.connect(func(v: float): set_value(row, v, not drag[0]); show.call(v))
		changed.connect(func(key): if key == row[0]: slider.set_value_no_signal(data[key]); show.call(data[key]))  # updates when changed elsewhere
		slider.value = data[row[0]]
		show.call(slider.value)
		line.add_child(slider)
		line.add_child(shown)
	else:  # one button per choice
		var group := ButtonGroup.new()
		for v in row[4]:
			var b := Button.new()
			b.text = row[4][v]
			b.toggle_mode = true
			b.button_group = group
			b.button_pressed = data[row[0]] == v
			b.custom_minimum_size = Vector2(92, 42)
			name_control(b, row, " " + b.text)
			if row[0] in PICTURED:
				b.draw.connect(picture.bind(b, row[0], v))
				b.custom_minimum_size.x = 110
				b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
			b.pressed.connect(set_value.bind(row, v))
			changed.connect(func(key): if key == row[0]: b.set_pressed_no_signal(data[key] == v))  # updates when changed elsewhere
			line.add_child(b)
	return line


# Draws what a choice looks like in play on its button.
func picture(b: Button, key: String, v: Variant) -> void:
	var at := Vector2(26, b.size.y / 2 - 2)
	match key:
		"show_reach_ring":
			if v:
				b.draw_arc(at, 13, 0, TAU, 32, INK, 6, true)
				b.draw_arc(at, 13, 0, TAU, 32, Color.WHITE, 3, true)
			b.draw_circle(at, 6, INK)
			b.draw_circle(at, 4, Color(0.2, 0.55, 0.9))
		"show_landing_marker":
			if v:
				for coat in [[6.0, INK], [3.0, Color.WHITE]]:
					b.draw_arc(at + Vector2(0, 6), 9, 0, TAU, 24, coat[1], coat[0], true)
			b.draw_circle(at + Vector2(0, -5 if v else 0), 8, INK)
			b.draw_circle(at + Vector2(0, -5 if v else 0), 6, YELLOW)
		"show_control_hints":
			for k in 2:
				b.draw_style_box(box(Color(INK, 1.0 if v else 0.18), Color.TRANSPARENT, 5, 0), Rect2(at + Vector2(-16, -12 + k * 14), Vector2(32 - k * 12, 11)))


# A button that shows a colour and opens a picker with swatches, recent colours, a colour field and a hex box.
# `now` returns the current colour.
func colour_button(row: Array, now: Callable, edge := INK) -> ColorPickerButton:
	var b := ColorPickerButton.new()
	var before := [""]  # the colour it opened on
	b.edit_alpha = false
	b.tooltip_text = "%s: pick any colour" % row[2]
	b.accessibility_name = b.tooltip_text
	b.color_changed.connect(func(c: Color): set_value(row, "#" + c.to_html(false), false))
	b.popup_closed.connect(func():
		picking = false
		var c := b.color.to_html(false)
		if c != before[0]:
			recent.erase(c)
			recent.push_front(c)
			recent.resize(mini(recent.size(), RECENT))
		save()
		settled.emit())
	b.pressed.connect(func(): before[0] = b.color.to_html(false))
	var fill := func(_c = null):  # fills the button with the colour
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(state, box(b.color, YELLOW if "hover" in state else edge, 20, 10))
	b.color_changed.connect(fill)
	b.picker_created.connect(func():
		var p := b.get_picker()
		for part in ["color_modes_visible", "sliders_visible", "sampler_visible", "hex_visible", "presets_visible"]:  # hides the engine's own controls
			p.set(part, false)
		var number := LineEdit.new()
		var pick := func(c: Color):
			p.color = c
			p.color_changed.emit(c)
		var dabs := []
		for part in [["Swatches", row[6].filter(func(c): return c.a > 0)], ["Recent colours", recent]]:
			var words := Label.new()
			words.text = part[0]
			words.add_theme_font_override("font", font())
			words.add_theme_font_size_override("font_size", 17)
			p.add_child(words)
			var shelf := GridContainer.new()
			shelf.columns = RECENT
			p.add_child(shelf)
			for k in RECENT if part[1] == recent else part[1].size():
				var dab := Dab.new()
				dab.shirt = part[1] == recent
				if not dab.shirt:
					dab.paint = part[1][k]
				dab.pressed.connect(func(): pick.call(dab.paint); number.text = dab.paint.to_html(false))
				shelf.add_child(dab)
				dabs.append(dab)
		var mark := func(c: Color):  # rings the chosen one
			for dab: Dab in dabs:
				dab.picked = dab.paint.a > 0 and dab.paint.to_html(false) == c.to_html(false)
				dab.queue_redraw()
		p.color_changed.connect(mark)
		b.get_popup().about_to_popup.connect(func():
			for k in RECENT:
				var dab: Dab = dabs[k - RECENT]
				dab.paint = Color(recent[k]) if k < recent.size() else Color.TRANSPARENT
				dab.disabled = k >= recent.size()
			mark.call(b.color))
		var last := HBoxContainer.new()
		last.add_theme_constant_override("separation", 8)
		p.add_child(last)
		number.max_length = 7
		number.select_all_on_focus = true
		number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		number.tooltip_text = "The colour's number (hex)"
		number.accessibility_name = number.tooltip_text
		for state in ["normal", "focus"]:
			number.add_theme_stylebox_override(state, box(Color.WHITE, ORANGE if state == "focus" else INK, 10, 6))
		number.add_theme_color_override("font_color", INK)
		number.text_changed.connect(func(t: String): if t.trim_prefix("#").length() == 6 and Color.html_is_valid(t): pick.call(Color(t)))
		last.add_child(number)
		var done := Button.new()
		done.text = "Done"
		tinted(done, GREEN)
		done.pressed.connect(b.get_popup().hide)
		last.add_child(done)
		juice(p)
		p.color_changed.connect(func(c: Color): if not number.has_focus(): number.text = c.to_html(false))
		b.get_popup().about_to_popup.connect(func(): number.text = b.color.to_html(false)))
	b.pressed.connect(func():  # keeps the popup on the screen
		picking = true
		var pop := b.get_popup()
		var room := b.get_viewport_rect().size - Vector2(pop.size) - Vector2(12, 16)
		pop.position = Vector2i(Vector2(pop.position).clamp(Vector2(12, 12), room.max(Vector2(12, 12)))))
	var show_it := func():
		if b.color.to_html(false) != now.call().to_html(false):  # skips its own change, which would move the picker
			b.color = now.call()
			fill.call()
	show_it.call()
	fill.call()
	changed.connect(func(key): if key == row[0] or key in ["look_hair_tint", "gear_ball_colour"]: show_it.call())  # the last two set automatic colours
	return b


# A colour to pick, drawn as a ball, or as a shirt for recent ones. Transparent: an empty slot.
class Dab extends Button:
	var paint := Color.TRANSPARENT
	var shirt := false
	var picked := false

	func _init() -> void:
		custom_minimum_size = Vector2(52, 44)
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())

	func _draw() -> void:
		tooltip_text = "#" + paint.to_html(false) if paint.a > 0 else "The next colour you pick goes here"
		accessibility_name = tooltip_text
		var at := size / 2
		var edge := ORANGE if picked else INK
		var shade := paint.darkened(0.22) if paint.get_luminance() > 0.12 else paint.lightened(0.25)
		if shirt:
			var cut := PackedVector2Array([Vector2(-7, -16), Vector2(-3, -12), Vector2(3, -12), Vector2(7, -16), Vector2(20, -8), Vector2(15, 2), Vector2(11, 0), Vector2(11, 16), Vector2(-11, 16), Vector2(-11, 0), Vector2(-15, 2), Vector2(-20, -8), Vector2(-7, -16)])
			for k in cut.size():
				cut[k] += at
			if paint.a == 0:
				for k in cut.size() - 1:
					draw_dashed_line(cut[k], cut[k + 1], Color(INK, 0.35), 2, 4)
				return
			draw_colored_polygon(cut.slice(0, -1), paint)
			draw_line(at + Vector2(-10, 13), at + Vector2(10, 13), shade, 4)
			draw_polyline(cut, edge, 4 if picked else 3, true)
		else:
			draw_circle(at + Vector2(0, 4), 19, Color(DEEP, 0.25))
			draw_circle(at, 20 if picked else 19, edge)
			draw_circle(at, 16, paint)
			draw_arc(at + Vector2(-22, 0), 18, -0.75, 0.75, 14, shade, 2.5, true)  # seams
			draw_arc(at + Vector2(22, 0), 18, PI - 0.75, PI + 0.75, 14, shade, 2.5, true)
			draw_arc(at, 11, -2.3, -1.2, 10, Color(1, 1, 1, 0.75), 4, true)


func name_control(c: Control, row: Array, suffix := "") -> void:
	c.tooltip_text = row[5]
	c.accessibility_name = row[2] + suffix
	c.accessibility_description = row[5]


static func box(fill: Color, edge: Color, radius := 14, pad := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(3)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s


# Fredoka at a weight: 500 for text, 700 for titles and buttons.
static func font(weight := 700) -> Font:
	if not fonts.has(weight):
		var f := FontVariation.new()
		f.base_font = load("res://assets/fonts/Fredoka.ttf")
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		f.fallbacks = [ThemeDB.fallback_font]  # for symbols missing from Fredoka
		fonts[weight] = f
	return fonts[weight]


# A flat block with a darker lower edge. `drop` sinks it for pressed buttons.
static func block(fill: Color, drop := 0, radius := 14, pad := 10, lip := 5) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = Color.from_hsv(fill.h, minf(fill.s * 1.6 + 0.12, 1.0), fill.v * 0.78, fill.a) if fill.s > 0.05 else fill.lerp(Color(DEEP, fill.a), 0.3)
	s.border_width_bottom = lip - drop
	s.expand_margin_top = -drop
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad + 4)
	s.content_margin_top = pad - 3 + drop
	s.content_margin_bottom = pad - 3 + lip - drop
	s.shadow_color = Color(DEEP, 0.3)
	s.shadow_size = 3
	s.shadow_offset = Vector2(0, 3)
	return s


# A block button in one colour with white text.
static func tinted(b: Button, fill: Color, radius := 14) -> void:
	b.add_theme_stylebox_override("normal", block(fill, 0, radius))
	b.add_theme_stylebox_override("hover", block(fill.lightened(0.2), 0, radius))
	for state in ["pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, block(fill.darkened(0.1), 3, radius))
	for c in ["font_color", "font_hover_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color.WHITE)


# A title on a slanted block.
static func ribbon(words: String, px := 34, fill := ORANGE) -> PanelContainer:
	var p := PanelContainer.new()
	var s := block(fill, 0, 12, 8, 6)
	s.skew = Vector2(0.2, 0)
	p.add_theme_stylebox_override("panel", s)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var l := Label.new()
	l.text = words
	l.add_theme_font_override("font", font())
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", CREAM)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", 8)
	p.add_child(l)
	return p


# A tween that ignores slow motion and pause, replacing the previous one.
static func motion(c: Control, trans: Tween.TransitionType) -> Tween:
	if c.has_meta("motion"):
		c.get_meta("motion").kill()
	c.pivot_offset_ratio = Vector2(0.5, 0.5)
	c.modulate.a = 1.0
	var t := c.create_tween().set_parallel().set_ignore_time_scale().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_trans(trans).set_ease(Tween.EASE_OUT)
	c.set_meta("motion", t)
	return t


# Springs a control back from a squashed or turned start.
static func spring(c: Control, from := Vector2(1.05, 0.84), turn := 0.0) -> void:
	if c.is_inside_tree():
		var t := motion(c, Tween.TRANS_ELASTIC)
		t.tween_property(c, "scale", Vector2.ONE, 0.5).from(from)
		t.tween_property(c, "rotation", 0.0, 0.5).from(turn)


# Makes a control grow in after a delay.
static func pop(c: Control, delay := 0.0, from := 0.6) -> void:
	if c.is_inside_tree():
		var t := motion(c, Tween.TRANS_BACK)
		c.modulate.a = 0.0
		t.tween_property(c, "scale", Vector2.ONE, 0.35).from(Vector2.ONE * from).set_delay(delay)  # containers reset scale when they sort
		t.tween_property(c, "modulate:a", 1.0, 0.12).set_delay(delay)


# Adds hover, press and toggle animations to every button under root, except the colour buttons.
static func juice(root: Node) -> void:
	for b in root.find_children("*", "BaseButton", true, false):
		if b is ColorPickerButton or b is Dab:
			continue
		b.mouse_entered.connect(spring.bind(b))
		b.button_down.connect(spring.bind(b, Vector2(0.93, 0.8)))
		if b.toggle_mode:
			b.toggled.connect(func(on: bool): if on: spring(b, Vector2(1.12, 1.12), 0.12))


# A round dot with a ring, as a texture.
static func dot(px: int, inner: Color, ring: Color) -> GradientTexture2D:
	var d := GradientTexture2D.new()
	d.width = px
	d.height = px
	d.fill = GradientTexture2D.FILL_RADIAL
	d.fill_from = Vector2(0.5, 0.5)
	d.fill_to = Vector2(1, 0.5)
	d.gradient = Gradient.new()
	d.gradient.offsets = PackedFloat32Array([0, 0.56, 0.64, 0.92, 1])
	d.gradient.colors = PackedColorArray([inner, inner, ring, ring, Color(ring, 0)])
	return d


static func make_theme() -> Theme:
	if shared:
		return shared
	var t := Theme.new()
	shared = t
	t.default_font = font(500)
	t.default_font_size = 22
	var white := Color.WHITE
	var sun := Color(1, 0.88, 0.45)  # hover
	for type in ["Button", "TabContainer"]:
		t.set_font("font", type, font())
	t.set_stylebox("panel", "PanelContainer", block(CREAM, 0, 28, 26, 9))
	for type in ["Label", "Button", "TabContainer", "PopupMenu"]:
		for c in ["font_color", "font_hover_color", "font_focus_color", "font_unselected_color", "font_hovered_color"]:
			t.set_color(c, type, INK)
	for c in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(c, "Button", white)
	t.set_color("font_selected_color", "TabContainer", white)
	t.set_stylebox("normal", "Button", block(white))
	t.set_stylebox("hover", "Button", block(sun))
	t.set_stylebox("pressed", "Button", block(ORANGE, 3))
	t.set_stylebox("hover_pressed", "Button", block(ORANGE.lightened(0.15), 3))
	t.set_stylebox("disabled", "Button", block(Color(0.8, 0.8, 0.84)))
	var ring := box(Color.TRANSPARENT, Color(0.1, 0.6, 1), 18, 0)
	ring.set_border_width_all(4)
	ring.set_expand_margin_all(5)
	for type in ["Button", "HSlider", "TabContainer"]:
		t.set_stylebox("focus", type, ring)
	t.set_stylebox("tab_focus", "TabContainer", ring)
	var page := block(SAND, 0, 20, 20, 0)
	page.expand_margin_top = -8  # gap under the tabs
	page.content_margin_top = 26
	page.shadow_size = 0
	t.set_stylebox("panel", "TabContainer", page)
	t.set_stylebox("tab_selected", "TabContainer", block(ORANGE, 0, 14, 12))
	t.set_stylebox("tab_unselected", "TabContainer", block(white, 0, 14, 12))
	t.set_stylebox("tab_hovered", "TabContainer", block(sun, 0, 14, 12))
	t.set_constant("tab_separation", "TabContainer", 8)
	t.set_stylebox("tabbar_background", "TabContainer", StyleBoxEmpty.new())
	t.set_stylebox("slider", "HSlider", box(Color(0.8, 0.8, 0.86), Color(0.66, 0.67, 0.78), 9, 7))
	for s in ["grabber_area", "grabber_area_highlight"]:
		t.set_stylebox(s, "HSlider", box(ORANGE, ORANGE.darkened(0.25), 9, 7))
	for s in ["grabber", "grabber_highlight"]:
		t.set_icon(s, "HSlider", dot(34, YELLOW, INK))  # the ball
	t.set_stylebox("panel", "PopupMenu", block(CREAM, 0, 12, 4, 4))
	t.set_stylebox("hover", "PopupMenu", box(sun, sun, 8, 4))
	t.set_font_size("font_size", "PopupMenu", 16)
	for i in ["radio_checked", "radio_unchecked"]:
		t.set_icon(i, "PopupMenu", dot(18, ORANGE if i == "radio_checked" else CREAM, INK))
	t.set_stylebox("panel", "PopupPanel", block(CREAM, 0, 20, 14, 7))
	for size in [["sv_width", 250], ["sv_height", 140], ["h_width", 30], ["margin", 0]]:
		t.set_constant(size[0], "ColorPicker", size[1])
	t.set_constant("separation", "ColorPicker", 10)
	t.set_icon("picker_cursor", "ColorPicker", dot(22, Color.TRANSPARENT, INK))
	t.set_constant("modulate_arrow", "OptionButton", 1)
	t.set_stylebox("scroll", "VScrollBar", box(Color(0.5, 0.55, 0.75, 0.2), Color.TRANSPARENT, 6, 5))
	t.set_stylebox("grabber", "VScrollBar", box(Color(0.6, 0.64, 0.82), Color.TRANSPARENT, 6, 5))
	for s in ["grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(s, "VScrollBar", box(ORANGE, Color.TRANSPARENT, 6, 5))
	t.set_stylebox("panel", "TooltipPanel", block(INK, 0, 10, 6, 4))
	t.set_font_size("font_size", "TooltipLabel", 16)
	t.set_color("font_color", "TooltipLabel", white)
	return t
