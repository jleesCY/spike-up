extends RefCounted
# The tutorial's lessons and its training ground. A lesson is passed when all its marks have been reported.

const Settings := preload("res://settings.gd")

# A lesson: name; say: sentences read first ({action} is drawn as its key, {action:hold} and {action:drag} with a hint);
# keys and tips: shown while playing; todo: the marks to report, in order; drill: drill.gd's scenario;
# scene and show: the looping picture, as timed steps [from, to, what, ...] in seconds and metres, net at the middle.
const ME := Vector2(0, 3)
const COACH := Vector2(0, -3.4)
const NET := Vector2(0, 0.2)
const STEPS := [
	{name = "Move", say = ["Welcome to roundnet! That is you, and the net is in the middle.", "Move with {up} {left} {down} {right}", "Run to each orange marker."],
		keys = ["up", "left", "down", "right"], tips = ["Run to the orange marker"], todo = ["way", "way", "way"], drill = {way = 3},
		scene = [["mark", Vector2(-3, 3)], ["mark", Vector2(-3, -1)], ["mark", Vector2(2, -1)]],
		show = [[0.2, 1.0, "key", "left"], [0.2, 1.0, "me", ME, Vector2(-3, 3)], [1.2, 2.0, "key", "up"], [1.2, 2.0, "me", Vector2(-3, 3), Vector2(-3, -1)],
			[2.2, 3.2, "key", "right"], [2.2, 3.2, "me", Vector2(-3, -1), Vector2(2, -1)], [3.4, 4.2, "key", "down"], [3.4, 4.2, "me", Vector2(2, -1), Vector2(2, 3)]]},
	{name = "Sprint", say = ["Hold {sprint:hold} while you move to sprint. Or tap a movement key twice, and keep it held.", "Sprinting burns stamina, the green arc at your feet. It comes back when you ease off.", "Reach the two far markers."],
		keys = ["sprint:hold", "up", "left", "down", "right"], tips = ["Sprint to the far marker"], todo = ["way", "way"], drill = {way = 2, far = true},
		scene = [["mark", Vector2(5, -3)]],
		show = [[0.2, 1.8, "key", "sprint"], [0.5, 1.8, "key", "right"], [0.5, 1.8, "key", "up"], [0.5, 1.8, "me", Vector2(-5, 3), Vector2(5, -3)]]},
	{name = "The toss", say = ["Every rally starts with a toss.", "Hold {bump:hold} to raise the ball: the longer the hold, the higher the toss.", "Aim it with the cursor and let go. In a match you serve from the green zone."],
		keys = ["bump:hold"], tips = ["Hold, aim with the cursor, let go"], todo = ["toss"], drill = {},
		show = [[0.2, 1.2, "key", "bump"], [0.2, 1.0, "aim", Vector2(1.5, 3), Vector2(0, 1.5)], [1.2, 2.8, "ball", ME, Vector2(0, 2.4), 3.0]]},
	{name = "The spike", say = ["Now the spike. First toss the ball up with {bump:hold}", "Put the cursor on the net. Wherever the cursor is, that is where the ball goes.", "Click {hit} for a quick hit, or hold {hit:hold} to charge a harder one.", "Let go as the ball drops to just above your head. Its outline turns white when it is there.", "Put two on the net."],
		keys = ["bump:hold", "hit:hold"], tips = ["Toss, aim at the net, hit as the ball drops"], todo = ["net", "net"], drill = {},
		show = [[0.2, 0.8, "key", "bump"], [0.8, 2.2, "ball", ME, Vector2(0, 2.7), 3.0], [0.8, 1.3, "aim", Vector2(1.5, 2), NET], [1.4, 2.2, "key", "hit"],
			[2.2, 2.4, "ball", Vector2(0, 2.7), NET], [2.4, 3.4, "ball", NET, Vector2(-1, -5), 1.0]]},
	{name = "Spike a set", say = ["Your coach sets the ball up for you.", "Spike three of them onto the net."],
		keys = ["hit:hold"], tips = ["Spike the coach's set onto the net"], todo = ["net", "net", "net"], drill = {feed = "set"},
		scene = [["coach", COACH]],
		show = [[0.2, 1.6, "ball", COACH, Vector2(0, 2.6), 3.0], [0.3, 0.7, "aim", Vector2(1.5, 2), NET], [0.9, 1.6, "key", "hit"],
			[1.6, 1.8, "ball", Vector2(0, 2.6), NET], [1.8, 2.8, "ball", NET, Vector2(1, -5), 1.0]]},
	{name = "The bump", say = ["A bump pops the ball up, for you or a partner to hit next.", "Tap {bump} and the ball floats high to the cursor.", "Hold {bump:hold} longer and it goes lower and quicker.", "The coach sends balls all around you: an orange marker shows where. Get under each one and bump it into the green ring. Land three."],
		keys = ["bump"], tips = ["Get under it, bump it into the green ring"], todo = ["spot", "spot", "spot"], drill = {feed = "set", side = 3, spread = 2.5, target = "spot"},
		scene = [["coach", COACH], ["spot", Vector2(-3, 2.5)]],
		show = [[0.2, 1.6, "ball", COACH, Vector2(2, 3.5), 3.0], [0.4, 1.4, "me", ME, Vector2(2, 3.3)], [0.4, 1.2, "aim", Vector2(0, 1.5), Vector2(-3, 2.5)],
			[1.3, 1.6, "key", "bump"], [1.6, 3.0, "ball", Vector2(2, 3.5), Vector2(-3, 2.5), 3.5]]},
	{name = "Receive", say = ["Now receive. The coach hits the ball off the net at you, from a new place each time.", "Bump it up with {bump} then spike it back with {hit:hold}", "Aim the spike at the green patch on the net. It moves after each hit. Hit three."],
		keys = ["bump", "hit:hold"], tips = ["Bump it up, then spike the green patch"], todo = ["patch", "patch", "patch"], drill = {feed = "serve", pace = 0, side = 3, target = "patch"},
		scene = [["coach", COACH], ["patch", Vector2(0.3, -0.2)]],
		show = [[0.2, 0.5, "ball", COACH, NET], [0.5, 1.3, "ball", NET, Vector2(1, 3), 1.0], [0.5, 1.2, "me", ME, Vector2(1, 2.8)], [1.1, 1.3, "key", "bump"],
			[1.3, 2.5, "ball", Vector2(1, 3), Vector2(1, 2.6), 3.0], [1.4, 1.9, "aim", Vector2(1, 1), Vector2(0.3, -0.2)], [1.9, 2.5, "key", "hit"],
			[2.5, 2.7, "ball", Vector2(1, 2.6), Vector2(0.3, -0.2)], [2.7, 3.5, "ball", Vector2(0.3, -0.2), Vector2(-1.5, -5), 1.0]]},
	{name = "Targets", say = ["A spike comes off the net and flies on. With no spin it carries straight on, the way you hit it.", "So line it up: the coach sets the ball to the orange marker, straight across the net from the green ring.", "Hold {hit:hold} and the line shows where the ball will go: a longer hold sends it further. Spike it across the net into the ring. It moves each time. Land three."],
		keys = ["hit:hold"], tips = ["From the marker, spike straight across the net into the green ring"], todo = ["ring", "ring", "ring"], drill = {feed = "set", side = 3, target = "ring", line = true},
		scene = [["coach", COACH], ["ring", Vector2(3, -3.6)]],
		show = [[0.2, 1.6, "ball", COACH, Vector2(0, 2.6), 3.0], [0.4, 0.9, "aim", Vector2(1.5, 2), Vector2(-0.2, 0.3)], [0.9, 1.6, "key", "hit"],
			[1.6, 1.8, "ball", Vector2(0, 2.6), Vector2(-0.2, 0.3)], [1.8, 2.8, "ball", Vector2(-0.2, 0.3), Vector2(3, -3.6), 1.0]]},
	{name = "Jump spike", say = ["Hold {jump:hold} to load a jump, and let go to leap. A longer hold jumps higher.", "A ball hit in the air comes off the net harder and steeper.", "The coach sets it high. Jump, and spike it while your feet are off the ground. Do three."],
		keys = ["jump:hold", "hit:hold"], tips = ["Jump, then spike it in the air"], todo = ["air", "air", "air"], drill = {feed = "set", pace = 0, high = true},
		scene = [["coach", COACH]],
		show = [[0.2, 1.8, "ball", COACH, Vector2(0, 2.6), 3.5], [0.6, 1.2, "key", "jump"], [1.2, 2.0, "me", ME, ME, 1.5], [1.3, 1.8, "key", "hit"],
			[1.8, 2.0, "ball", Vector2(0, 2.6), NET], [2.0, 3.0, "ball", NET, Vector2(0.5, -5), 1.0]]},
	{name = "Dive", say = ["Press {dive} while moving to dive. It covers ground fast, then you need a moment to get up.", "Hold {bump:hold} through the dive to dig the ball up.", "Remember: a short hold pops it up high, a longer hold sends it lower and quicker.", "The coach drops balls out of reach. Dive for the orange marker and keep two alive."],
		keys = ["dive", "bump:hold"], tips = ["Run, dive at the marker, hold the bump"], todo = ["dig", "dig"], drill = {feed = "drop", pace = 0},
		scene = [["coach", COACH], ["mark", Vector2(4.5, 3)]],
		show = [[0.2, 1.5, "ball", COACH, Vector2(4.5, 3), 1.5], [0.4, 1.3, "key", "right"], [0.4, 1.0, "me", ME, Vector2(2.2, 3)], [1.0, 1.3, "key", "dive"],
			[1.0, 1.3, "me", Vector2(2.2, 3), Vector2(4, 3)], [1.0, 1.6, "key", "bump"], [1.5, 3.0, "ball", Vector2(4.5, 3), Vector2(3, 2), 3.5]]},
	{name = "Spin", say = ["Spin is made while you charge a spike. Put the cursor on the net and press {hit:hold}: your aim locks there.", "Keep holding and drag the mouse. The drag is the spin, and the ball still goes to where you first pressed.", "Let go to hit. No drag means no spin.", "Drag up for topspin: it is knocked down off the net, low and fast.", "Drag down for backspin: it is knocked up off the net, slow and short.", "Drag sideways: it kicks off the net to that side, then keeps curving. Diagonals mix the two.", "Do each in turn, anywhere on the net. Then a green ring appears: curve one into it."],
		keys = ["hit:drag"], tips = ["Aim at the net, hold, drag UP, let go: topspin", "Aim at the net, hold, drag DOWN, let go: backspin", "Aim at the net, hold, drag SIDEWAYS, let go: a curve", "A green ring has appeared: curve one into it"], todo = ["topspin", "backspin", "sidespin", "curl"], drill = {feed = "set", target = "ring", after = 3},
		scene = [["coach", COACH], ["ring", Vector2(-3.2, -3.4)]],
		show = [[0.2, 1.6, "ball", COACH, Vector2(0, 2.6), 3.0], [0.9, 1.6, "key", "hit", Vector2(1, 0)], [1.6, 1.8, "ball", Vector2(0, 2.6), NET],
			[1.8, 2.3, "ball", NET, Vector2(-0.6, -2.4)], [2.3, 2.9, "ball", Vector2(-0.6, -2.4), Vector2(-3.2, -3.4)]]},
	{name = "Flick", say = ["Close to the net you can flick: steer the ball off the net any way you like.", "Step inside the line round the net. The coach drops the ball there: wait by the orange marker.", "Hold {redirect:hold} then spike with {hit:drag} and drag the mouse the way the ball should leave.", "Flick three."],
		keys = ["redirect:hold", "hit:drag"], tips = ["Inside the line: hold, spike and drag"], todo = ["flick", "flick", "flick"], drill = {feed = "set", near = true},
		scene = [["coach", COACH]],
		show = [[0.2, 1.0, "me", Vector2(0, 3.5), Vector2(0, 1.9)], [0.6, 2.0, "ball", COACH, Vector2(0, 1.5), 3.5], [1.0, 2.2, "key", "redirect"], [1.3, 2.0, "key", "hit", Vector2(1, 0)],
			[2.0, 2.15, "ball", Vector2(0, 1.5), NET], [2.15, 3.0, "ball", NET, Vector2(5, -1), 1.0]]},
	{name = "All done", say = ["That is everything!", "{Esc} opens the menu. Practice has drills for each of these.", "Stay and hit a few, or head out and play."],
		keys = ["Esc"], tips = ["Free practice: the menu when you are done"], todo = [], drill = {},
		show = [[0.3, 1.0, "key", "Esc"]]},
]


# The training ground: a pale floor ruled in metres under an empty sky.
# The profile page's room: a round floor and a plain backdrop, at `at`.
static func studio(light: DirectionalLight3D, at: Vector3) -> Node3D:
	var root := Node3D.new()
	light.light_color = Color(1.0, 0.97, 0.92)
	light.light_energy = 1.0
	light.rotation_degrees = Vector3(-50, 25, 0)
	var wall := Color(0.3, 0.33, 0.58)
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.13, 0.15, 0.33)
	sky.sky_horizon_color = wall
	sky.ground_horizon_color = wall
	sky.ground_bottom_color = Color(0.2, 0.22, 0.44)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var air := WorldEnvironment.new()
	air.environment = env
	root.add_child(air)
	var floor_mesh := CylinderMesh.new()
	floor_mesh.top_radius = 2.2
	floor_mesh.bottom_radius = 2.0
	floor_mesh.height = 0.3
	floor_mesh.radial_segments = 48
	floor_mesh.material = StandardMaterial3D.new()
	floor_mesh.material.albedo_color = Color(0.8, 0.76, 0.66)
	var stand := MeshInstance3D.new()
	stand.mesh = floor_mesh
	stand.position = at - Vector3(0, 0.15, 0)
	root.add_child(stand)
	return root


static func world(light: DirectionalLight3D, dark := false) -> Node3D:
	var root := Node3D.new()
	light.light_color = Color.WHITE
	light.light_energy = 0.45 if dark else 0.8
	light.rotation_degrees = Vector3(-55, 30, 0)
	var haze := Color(0.195, 0.222, 0.3) if dark else Color(0.765, 0.8, 0.855)  # close to the lit floor, which fades into it
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.135, 0.155, 0.235) if dark else Color(0.62, 0.72, 0.87)
	sky.sky_horizon_color = haze
	sky.sky_curve = 0.4
	sky.ground_horizon_color = haze
	sky.ground_bottom_color = haze
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.85, 0.95)
	env.ambient_light_energy = 0.6 if dark else 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var air := WorldEnvironment.new()
	air.environment = env
	root.add_child(air)
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	var grid := ShaderMaterial.new()
	grid.shader = Shader.new()
	grid.shader.code = """shader_type spatial;
uniform vec3 floor_colour = vec3(0.6, 0.65, 0.72);
uniform vec3 line_colour = vec3(0.16, 0.3, 0.62);
uniform vec3 haze : source_color;
uniform float glow = 0.0;  // glowing lines, for the dark ground
uniform float strength = 1.0;  // of the lines
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 a = abs(fract(w.xz) - 0.5);  // a thin line every metre, a strong one every five
	vec2 b = abs(fract(w.xz / 5.0) - 0.5);
	float thin = 1.0 - smoothstep(0.0, 0.03, 0.5 - max(a.x, a.y));
	float thick = 1.0 - smoothstep(0.0, 0.012, 0.5 - max(b.x, b.y));
	float fade = clamp(1.0 - length(w.xz) / 60.0, 0.0, 1.0);
	float ink = max(thin * 0.12, thick * 0.3) * fade * strength;
	float far = smoothstep(6.0, 45.0, length(w.xz));  // fades into the horizon
	ALBEDO = mix(floor_colour, line_colour, ink) * (1.0 - far);
	EMISSION = mix(line_colour * glow * ink, haze, far);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}"""
	grid.set_shader_parameter("haze", haze)
	if dark:
		grid.set_shader_parameter("floor_colour", Vector3(0.036, 0.043, 0.068))
		grid.set_shader_parameter("line_colour", Vector3(0.2, 0.75, 1.0))
		grid.set_shader_parameter("glow", 0.3)
		grid.set_shader_parameter("strength", 0.14)
	plane.material = grid
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	root.add_child(ground)
	var loop := TorusMesh.new()  # serve line
	loop.inner_radius = 2.07
	loop.outer_radius = 2.13
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color.WHITE if dark else Settings.INK
	loop.material = paint
	var line := MeshInstance3D.new()
	line.mesh = loop
	line.scale.y = 0.05
	line.position.y = 0.012
	root.add_child(line)
	return root
