extends Object
# The look of the game: toon materials, mesh helpers, and the maps with their scenery.

# angle is the sun's rotation in degrees; ground also tints the sky below the horizon
# hear: the ambience loops of the map and how loud each is
# place: which builder makes it; time: 0 day, 1 evening, 2 night
const MAPS := [
	{name = "Beach · Day", hear = {surf = 0.5}, place = "beach", time = 0, ground = Color(1.0, 0.82, 0.48), sky = Color(0.2, 0.52, 0.92), horizon = Color(0.7, 0.87, 1.0), sun = Color(1, 0.96, 0.88), energy = 1.0, angle = Vector3(-55, 30, 0), sea = Color(0.1, 0.5, 0.78), hill = Color(0.3, 0.6, 0.35), cloud = Color.WHITE},
	{name = "Beach · Evening", hear = {surf = 0.42}, place = "beach", time = 1, ground = Color(0.95, 0.77, 0.58), sky = Color(0.36, 0.24, 0.6), horizon = Color(1.0, 0.6, 0.4), sun = Color(1, 0.86, 0.72), energy = 0.95, angle = Vector3(-40, 62, 0)},
	{name = "Beach · Night", hear = {surf = 0.36, crickets = 0.12}, place = "beach", time = 2, ground = Color(0.85, 0.76, 0.6), sky = Color(0.05, 0.06, 0.22), horizon = Color(0.32, 0.26, 0.52), sun = Color(0.75, 0.82, 1.0), energy = 1.0, angle = Vector3(-55, -40, 0)},
	{name = "Backyard · Day", hear = {birds = 0.32, wind = 0.14}, place = "backyard", time = 0, ground = Color(0.36, 0.63, 0.27), sky = Color(0.28, 0.6, 0.93), horizon = Color(0.8, 0.9, 1.0), sun = Color(1, 0.97, 0.86), energy = 1.0, angle = Vector3(-50, 140, 0), hill = Color(0.32, 0.56, 0.3), cloud = Color.WHITE},
	{name = "Backyard · Evening", hear = {birds = 0.14, crickets = 0.15, wind = 0.1}, place = "backyard", time = 1, ground = Color(0.4, 0.6, 0.27), sky = Color(0.36, 0.24, 0.6), horizon = Color(1.0, 0.6, 0.4), sun = Color(1, 0.84, 0.68), energy = 0.95, angle = Vector3(-40, 140, 0)},
	{name = "Backyard · Night", hear = {crickets = 0.29, wind = 0.1}, place = "backyard", time = 2, ground = Color(0.36, 0.6, 0.3), sky = Color(0.05, 0.06, 0.22), horizon = Color(0.32, 0.26, 0.52), sun = Color(0.75, 0.82, 1.0), energy = 1.0, angle = Vector3(-55, 140, 0)},
	{name = "Gym", hear = {hum = 0.3}, place = "gym", time = 0, ground = Color(0.86, 0.64, 0.38), sky = Color(0.8, 0.8, 0.78), horizon = Color(0.85, 0.82, 0.75), sun = Color(1, 0.98, 0.94), energy = 0.9, angle = Vector3(-75, 20, 0)},
]

const EDGE := 0.03  # outline width for scenery
const LOW := 0.004  # heights of the two decal layers
const HIGH := 0.008
const KIT := "res://assets/kenney/"  # each kit has its own scale
const LEAF := Color(0.3, 0.62, 0.22)
const OFF := Color(0, 0, 0, 0)  # as a leaf colour: keep the model's own greens
const BARK := Color(0.72, 0.58, 0.48)  # trunk colour
const WARM := Color(1, 0.85, 0.55)
const CLEAR := 23.0  # radius round the net kept bare and flat for play
const SEA := 27.0  # the waterline on the two shore maps
const WALL := 28.0  # half the gym's width
const FAR := 40.0  # beyond this distance from the net nothing casts a shadow
const ROOFS := [Color(0.85, 0.35, 0.25), Color(0.3, 0.5, 0.75), Color(0.55, 0.4, 0.3), Color(0.35, 0.6, 0.5), Color(0.75, 0.6, 0.3)]
const PALMS := ["nature-kit/tree_palmDetailedTall", "nature-kit/tree_palmBend", "nature-kit/tree_palmTall", "pirate-kit/palm-detailed-bend", "pirate-kit/palm-detailed-straight", "pirate-kit/palm-bend"]
const TREES := ["nature-kit/tree_oak", "nature-kit/tree_default", "nature-kit/tree_detailed", "nature-kit/tree_fat", "nature-kit/tree_tall", "nature-kit/tree_plateau", "nature-kit/tree_simple"]
const FANS := ["female-a", "female-b", "female-c", "female-d", "female-e", "female-f", "male-a", "male-b", "male-c", "male-d", "male-e", "male-f"]
const CARS := ["sedan", "suv", "hatchback-sports", "van", "taxi", "sedan-sports", "suv-luxury", "truck"]
# Shader for every kit model: greens are swapped for `leaf`, the rest is multiplied by `tint`.
const KITSHADE := """shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform sampler2D tex : source_color, hint_default_white;
uniform vec3 base : source_color = vec3(1.0);
uniform vec3 tint : source_color = vec3(1.0);
uniform vec4 leaf : source_color = vec4(0.0);
void fragment() {
	vec3 c = texture(tex, UV).rgb * base;
	ALBEDO = (leaf.a > 0.0 && c.g > c.r * 1.05 && c.g > c.b * 1.05) ? leaf.rgb * (0.45 + c.g) : c * tint;
	ROUGHNESS = 1.0;
}"""
static var places := {}  # each place's scenery, built once
static var looks := {}  # materials by [texture, colour, tint, leaf], shared so that repeats batch
static var boxes := {}  # each kit model's bounds at scale 1
static var shade: Shader
static var bands := {}  # stripe textures by colours

# A toon material; outline > 0 adds a dark edge, drawn as an inflated back-face shell.
static func mat(c: Color, outline := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.roughness = 1.0
	if outline > 0:
		var edge := StandardMaterial3D.new()
		edge.albedo_color = Color(0.05, 0.05, 0.08)
		edge.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		edge.cull_mode = BaseMaterial3D.CULL_FRONT
		edge.grow = true
		edge.grow_amount = outline
		m.next_pass = edge
	return m


static func part(parent: Node, mesh: PrimitiveMesh, c: Color, pos := Vector3.ZERO, scale := Vector3.ONE, outline := 0.0) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	mesh.material = mat(c, outline)
	n.mesh = mesh
	n.position = pos
	n.scale = scale
	parent.add_child(n)
	return n


static func ball(r: float, seg := 64) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = 2 * r
	m.radial_segments = seg  # scenery asks for far fewer than the default
	m.rings = seg / 2
	return m


static func tube(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	return m


static func pill(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	return m


static func box(x: float, y: float, z: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(x, y, z)
	return m


static func cone(r: float, h: float) -> CylinderMesh:
	var m := tube(r, h)
	m.top_radius = 0
	return m


# Hard-edged bands repeating across U; seam adds a thin dark gap before each band.
static func stripes(colors: Array, seam := false) -> GradientTexture2D:
	var key := [colors, seam]
	if bands.has(key):
		return bands[key]  # shared, so that meshes with equal stripes batch
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var at := []
	var cols := []
	for k in colors.size():
		if seam:
			at.append(float(k) / colors.size())
			cols.append(Color(0.84, 0.84, 0.84))
		at.append((k + (0.07 if seam else 0.0)) / colors.size())
		cols.append(colors[k])
	g.offsets = PackedFloat32Array(at)
	g.colors = PackedColorArray(cols)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 4
	bands[key] = t
	return t


# Seamless noise in greys from lo to white, or a normal map of it when bump > 0.
static func noise(freq: float, lo: float, bump := 0.0) -> NoiseTexture2D:
	var t := NoiseTexture2D.new()
	t.noise = FastNoiseLite.new()
	t.noise.frequency = freq
	t.seamless = true
	t.as_normal_map = bump > 0
	t.bump_strength = bump
	t.color_ramp = Gradient.new()
	t.color_ramp.colors = PackedColorArray([Color(lo, lo, lo), Color.WHITE])
	return t


# Fine relief over a surface's base texture, tiled on UV2 at rep.
static func grain(n: MeshInstance3D, rep: Vector3, bump := 3.0, rough := 1.0) -> MeshInstance3D:
	n.mesh.add_uv2 = true
	var s: StandardMaterial3D = n.mesh.material
	s.detail_enabled = true
	s.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	s.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	s.detail_albedo = noise(0.05, 0.9)
	s.detail_normal = noise(0.05, 0.9, bump)
	s.uv2_scale = rep
	s.roughness = rough
	return n


# Water: two drifting ripple layers, a paler glancing angle, and an optional foam line along the +Z edge.
static func water(n: MeshInstance3D, tint: Color, rep: float, foam := 0.0, band := 1.0) -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
uniform vec3 tint : source_color;
uniform sampler2D waves : repeat_enable;
uniform float rep;
uniform float foam;
uniform float band = 1.0;
void fragment() {
	vec3 a = texture(waves, UV * rep + TIME * vec2(0.012, 0.007)).rgb;
	vec3 b = texture(waves, UV * rep * 0.6 - TIME * vec2(0.008, 0.013)).rgb;
	NORMAL_MAP = mix(a, b, 0.5);
	NORMAL_MAP_DEPTH = 0.5;
	float glance = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float edge = foam * smoothstep(1.0 - band * (0.016 + 0.012 * a.r), 1.0 - band * 0.002, UV.y);
	ALBEDO = mix(mix(tint, vec3(1.0), 0.4 * glance), vec3(1.0), edge);
	ROUGHNESS = mix(0.25, 1.0, edge);
}"""
	var w := ShaderMaterial.new()
	w.shader = sh
	w.set_shader_parameter("tint", tint)
	w.set_shader_parameter("waves", noise(0.02, 0.9, 6.0))
	w.set_shader_parameter("rep", rep)
	w.set_shader_parameter("foam", foam)
	w.set_shader_parameter("band", band)  # foam width, for a plane deeper than 150 m
	n.mesh.material = w




static func look(m: BaseMaterial3D, tint: Color, leaf: Color) -> Material:
	if not m or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return m  # glass and netting keep their own material
	var key := [m.albedo_texture, m.albedo_color, tint, leaf]
	if not looks.has(key):
		if not shade:
			shade = Shader.new()
			shade.code = KITSHADE
		var s := ShaderMaterial.new()
		s.shader = shade
		s.set_shader_parameter("tex", m.albedo_texture)
		s.set_shader_parameter("base", m.albedo_color)
		s.set_shader_parameter("tint", tint)
		s.set_shader_parameter("leaf", leaf)
		looks[key] = s
	return looks[key]


static func meshes(s: Node) -> Array:
	return (s.find_children("*", "MeshInstance3D", true, false) + [s]).filter(func(n): return n is MeshInstance3D)


# A kit model at pos and scale size, with its greens and tint applied.
static func model(parent: Node, path: String, pos: Vector3, size: float, yaw := 0.0, tint := Color.WHITE, leaf := LEAF) -> Node3D:
	var s: Node3D = load(KIT + path + ".glb").instantiate()
	s.position = pos
	s.scale = Vector3.ONE * size
	s.rotation.y = yaw
	for n in meshes(s):
		for k in n.mesh.get_surface_count():
			n.set_surface_override_material(k, look(n.mesh.surface_get_material(k), tint, leaf))
	parent.add_child(s)
	return s


# A mesh node's transform inside its own scene.
static func inner(n: Node, top: Node) -> Transform3D:
	return Transform3D() if n == top else inner(n.get_parent(), top) * n.transform


static func bounds(path: String) -> AABB:
	if not boxes.has(path):
		var s: Node3D = load(KIT + path + ".glb").instantiate()
		var b := AABB()
		for n in meshes(s):
			var piece: AABB = inner(n, s) * n.get_aabb()
			b = piece if b.size == Vector3.ZERO else b.merge(piece)
		boxes[path] = b
		s.free()
	return boxes[path]


# A kit model by real size: its longest side is span metres, standing on pos and centred there.
static func prop(parent: Node, path: String, pos: Vector3, span: float, yaw := 0.0, tint := Color.WHITE, leaf := LEAF) -> Node3D:
	var b := bounds(path)
	var size := span / maxf(b.size.x, maxf(b.size.y, b.size.z))
	var c := b.get_center()
	return model(parent, path, pos - Basis(Vector3.UP, yaw) * Vector3(c.x, b.position.y, c.z) * size, size, yaw, tint, leaf)


# rows of [path, x, z, span, yaw, y]
static func dress(parent: Node, rows: Array, tint := Color.WHITE, leaf := LEAF) -> void:
	for r in rows:
		prop(parent, r[0], Vector3(r[1], r[5] if r.size() > 5 else 0.0, r[2]), r[3], r[4] if r.size() > 4 else 0.0, tint, leaf)


# n props at random round the net between two radii and two angles (0 to PI is the +Z half).
static func ring(parent: Node, rng: RandomNumberGenerator, kinds: Array, n: int, r0: float, r1: float, s0: float, s1: float, a0 := 0.0, a1 := TAU, tint := Color.WHITE, leaf := LEAF) -> void:
	for k in n:
		var a := lerpf(a0, a1, (k + rng.randf()) / n)
		prop(parent, kinds[rng.randi() % kinds.size()], Vector3(cos(a), 0, sin(a)) * rng.randf_range(r0, r1), rng.randf_range(s0, s1), rng.randf() * TAU, tint, leaf)


# The same for large sets: one MultiMesh, no shadows.
static func scatter(parent: Node, rng: RandomNumberGenerator, path: String, n: int, r0: float, r1: float, span: float, a0 := 0.0, a1 := TAU, tint := Color.WHITE, leaf := LEAF) -> void:
	var s: Node3D = load(KIT + path + ".glb").instantiate()
	var from: MeshInstance3D = meshes(s)[0]
	var mesh: Mesh = from.mesh.duplicate()
	var stand := inner(from, s)
	s.free()
	for k in mesh.get_surface_count():
		mesh.surface_set_material(k, look(mesh.surface_get_material(k), tint, leaf))
	var b := stand * mesh.get_aabb()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	for k in n:
		var a := rng.randf_range(a0, a1)
		var r := sqrt(rng.randf_range(r0 * r0, r1 * r1))  # even over the area
		var size := span / maxf(b.size.x, maxf(b.size.y, b.size.z)) * rng.randf_range(0.7, 1.3)
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), Vector3(cos(a) * r, -b.position.y * size, sin(a) * r)) * stand)
	var i := MultiMeshInstance3D.new()
	i.multimesh = mm
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(i)


# The yaw that turns a model's front (+Z) from p toward the net.
static func face(p: Vector3) -> float:
	return atan2(-p.x, -p.z)


static func skin(n: MeshInstance3D, tex: Texture2D, rep: Vector3) -> MeshInstance3D:
	n.mesh.material.albedo_texture = tex
	n.mesh.material.uv1_scale = rep
	return n


# A ground decal. Player rings and the landing marker sit at 0.02, above it.
static func flat(parent: Node, w: float, d: float, c: Color, pos: Vector3, tex: Texture2D = null, rep := 1.0) -> MeshInstance3D:
	var p := PlaneMesh.new()
	p.size = Vector2(w, d)
	var n := skin(part(parent, p, c, pos), tex, Vector3(rep, rep, rep))
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


static func hoop(parent: Node, r: float, w: float, c: Color, y: float) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = r - w / 2
	t.outer_radius = r + w / 2
	return part(parent, t, c, Vector3(0, y, 0), Vector3(1, 0.05, 1))


# Painted outline of a w by d rectangle, x metres to the side of the net.
static func lines(parent: Node, w: float, d: float, c: Color, y: float, x := 0.0) -> void:
	for s in [-1, 1]:
		flat(parent, w, 0.08, c, Vector3(x, y, s * d / 2))
		flat(parent, 0.08, d, c, Vector3(x + s * w / 2, y, 0))


# Unshaded, so it reads as a light source; range > 0 also lights what is near it.
static func glow(parent: Node, mesh: PrimitiveMesh, c: Color, pos: Vector3, reach := 0.0) -> MeshInstance3D:
	var n := part(parent, mesh, c, pos)
	mesh.material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if reach > 0:
		var l := OmniLight3D.new()
		l.light_color = c
		l.light_energy = 1.2
		l.omni_range = reach
		n.add_child(l)
	return n


# A wall, ceiling or sign drawn from one side only, so a camera behind it sees through.
static func sheet(parent: Node, w: float, h: float, c: Color, pos: Vector3, yaw: float) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	var n := part(parent, q, c, pos)
	n.rotation.y = yaw
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


# A sun lounger: a low bed on short legs, the back third hinged up, a towel over both.
static func lounger(parent: Node, pos: Vector3, turn: float, c: Color) -> void:
	var l := Node3D.new()
	l.position = pos
	l.rotation.y = turn
	parent.add_child(l)
	var back := Node3D.new()  # the hinge
	back.position = Vector3(0, 0.3, -0.35)
	back.rotation.x = 0.7
	l.add_child(back)
	for b in [[l, Vector3(0, 0.3, 0.3), 1.3], [back, Vector3(0, 0, -0.33), 0.66]]:
		part(b[0], box(0.62, 0.06, b[2]), Color(0.96, 0.94, 0.9), b[1], Vector3.ONE, EDGE)
		skin(part(b[0], box(0.5, 0.03, b[2] - 0.08), Color.WHITE, b[1] + Vector3(0, 0.045, 0)), stripes([c, Color.WHITE]), Vector3(9, 1, 1))
	for x in [-0.26, 0.26]:
		for z in [-0.3, 0.85]:
			part(l, box(0.06, 0.3, 0.06), Color(0.96, 0.94, 0.9), Vector3(x, 0.15, z))


# A spectator, 1.7 m tall, held in a pose (idle loops).
static func fan(parent: Node, rng: RandomNumberGenerator, pos: Vector3, yaw: float, pose := "idle") -> void:
	var s := model(parent, "mini-characters/character-" + FANS[rng.randi() % FANS.size()], pos, 2.2, yaw, Color.WHITE, OFF)
	var ap: AnimationPlayer = s.find_child("AnimationPlayer", true, false)
	if ap and ap.has_animation(pose):
		ap.get_animation(pose).loop_mode = Animation.LOOP_LINEAR
		ap.play(pose)
		ap.seek(rng.randf(), true)
		if pose != "idle":
			ap.pause()


# A lamp model with a lit globe at height h.
static func lamp(parent: Node, path: String, pos: Vector3, span: float, h: float, c := WARM, reach := 0.0, leaf := Color(0.16, 0.2, 0.26)) -> void:
	prop(parent, path, pos, span, face(pos), Color.WHITE, leaf)
	glow(parent, ball(0.16, 12), c, pos + Vector3(0, h, 0), reach)


# A place's lights for after dark, in one node so that they can be shown and hidden.
static func dark(place: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Dark"
	var r: float = {"beach": 23.8, "backyard": 24.2}.get(place, 0.0)
	if r == 0.0:
		return root
	for k in 16:  # lanterns round the court
		var a := (k + 0.5) * TAU / 16
		lamp(root, "fantasy-town-kit/lantern", Vector3(cos(a), 0, sin(a)) * r, 2.4, 2.15, Color(1, 0.7, 0.3), 11.0)
	if place == "beach":  # a fire up the beach, lamps down the pier
		var fire := Vector3(-28.5, 0, -3)
		prop(root, "nature-kit/campfire_stones", fire, 1.5)
		prop(root, "survival-kit/campfire-pit", fire, 1.1, 0, Color.WHITE, OFF)
		glow(root, cone(0.32, 0.9), Color(1, 0.5, 0.15), fire + Vector3(0, 0.6, 0), 14)
		glow(root, cone(0.18, 0.55), Color(1, 0.9, 0.3), fire + Vector3(0, 0.5, 0))
		for z in [-30.0, -39.0, -48.5]:
			prop(root, "graveyard-kit/lantern-glass", Vector3(26, 0.8, z), 0.7, 0, Color.WHITE, Color(0.16, 0.2, 0.26))
			glow(root, ball(0.1), Color(1, 0.65, 0.2), Vector3(26, 1.15, z), 5)
	else:  # a lamp over the patio, a string of bulbs along the back fence
		glow(root, ball(0.18, 12), WARM, Vector3(-27.6, 2.6, -5), 11)
		for k in 27:
			glow(root, ball(0.09, 8), [Color(1, 0.8, 0.4), Color(1, 0.45, 0.4), Color(0.5, 0.8, 1), Color(0.6, 1, 0.5)][k % 4], Vector3(-26 + k * 2.0, 2.5 - 0.25 * absf(sin(k * PI / 3)), -27.2), 6.0 if k % 9 == 4 else 0.0)
	return root


# Day, evening or night for a built place: shows its lamps, dimmer in the evening.
static func relight(root: Node3D, time: int) -> void:
	var lamps := root.get_node("Dark")
	lamps.visible = time > 0
	for l in lamps.find_children("*", "OmniLight3D", true, false):
		l.light_energy = [0.0, 0.7, 1.3][time]


# A parasol in colour c over two loungers and a towel, facing the net.
static func sunspot(root: Node, rng: RandomNumberGenerator, p: Vector3, c: Color) -> void:
	prop(root, "city-kit-commercial/detail-parasol-" + "ab"[rng.randi() % 2], p, 2.7, rng.randf() * TAU, Color.WHITE, c)
	var turn := Basis(Vector3.UP, face(p) + PI)  # heads away from the net
	for s in [-1, 1]:
		lounger(root, p + turn * Vector3(s * 0.95, 0, 0.2), face(p) + PI + rng.randf_range(-0.15, 0.15), c)
	flat(root, 1.0, 2.0, Color.WHITE, p + turn * Vector3(2.3, LOW, 0.3), stripes([c, Color.WHITE]), 4).rotation.y = face(p) + rng.randf_range(-0.4, 0.4)


# Far hills in a ring: squashed spheres, hazed by the fog.
static func hills(root: Node, rng: RandomNumberGenerator, c: Color, r: float, n: int, h: float, a0 := 0.0, a1 := TAU) -> void:
	for k in n:
		var a := lerpf(a0, a1, (k + rng.randf()) / n)
		var w := rng.randf_range(0.25, 0.5) * r
		var hill := part(root, ball(1, 24), c.darkened(rng.randf() * 0.2), Vector3(cos(a), 0, sin(a)) * r * rng.randf_range(0.9, 1.2), Vector3(w, h * rng.randf_range(0.5, 1.2), w * 0.6))
		hill.rotation.y = PI / 2 - a
		hill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func clouds(root: Node, rng: RandomNumberGenerator, c: Color, n: int) -> void:
	for k in n:
		var a := rng.randf() * TAU
		var p := Vector3(cos(a), 0, sin(a)) * rng.randf_range(150, 420) + Vector3(0, rng.randf_range(55, 120), 0)
		for j in 3:
			var puff := glow(root, ball(1, 16), c, p + Vector3(j * 14 - 14, [0, 4, -1][j], rng.randf_range(-4, 4)), 0)
			puff.scale = Vector3(rng.randf_range(14, 22), rng.randf_range(5, 8), rng.randf_range(9, 13))
			puff.rotation.y = PI / 2 - a


# The beach: sea and islands on the -Z side, dunes, palms and hills on the +Z side.
static func shore(root: Node, rng: RandomNumberGenerator, sand: Color, sea: Color, hill: Color, cloud: Color) -> void:
	flat(root, 4000, 4000, sand, Vector3(0, -0.03, 0))
	grain(flat(root, 400, 400, sand, Vector3.ZERO, noise(0.012, 0.84), 12), Vector3(70, 260, 1), 2.5)  # drifts and wind ripples
	flat(root, 4000, 4, sand.darkened(0.12), Vector3(0, LOW, -SEA))
	water(flat(root, 4000, 2000, sea, Vector3(0, HIGH, -SEA - 1001.8)), sea, 300, 1, 0.075)
	for k in 12:
		var dune := part(root, ball(1, 16), sand.darkened(0.2), Vector3(-110 + k * 20 + rng.randf_range(-5, 5), -0.6, rng.randf_range(50, 62)), Vector3(rng.randf_range(13, 19), rng.randf_range(2.5, 4), rng.randf_range(7, 11)))
		dune.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scatter(root, rng, "pirate-kit/grass-patch", 260, 30, 90, 1.3, 0.25, PI - 0.25)
	scatter(root, rng, "pirate-kit/grass", 200, 24, 70, 0.7, 0.1, PI - 0.1)
	scatter(root, rng, "nature-kit/stone_smallA", 60, CLEAR + 0.5, 45, 0.35, -0.6, PI + 0.6, Color(1, 0.95, 0.85))
	scatter(root, rng, "nature-kit/stone_smallFlatB", 60, CLEAR + 0.5, 45, 0.4, -0.6, PI + 0.6, Color(1, 0.95, 0.85))
	for kind in ["nature-kit/tree_palmTall", "nature-kit/tree_palmDetailedTall", "nature-kit/tree_palmBend"]:
		scatter(root, rng, kind, 50, 46, 160, 8, 0.05, PI - 0.05, BARK)
	ring(root, rng, PALMS, 30, 28.5, 44, 6.0, 9.5, -0.25, PI + 0.25, BARK)
	hills(root, rng, hill, 260, 9, 34, 0.0, PI)
	hills(root, rng, hill, 300, 5, 16, PI + 0.3, TAU - 0.3)
	clouds(root, rng, cloud, 14)


# A street along X at depth z with parked cars, lamps and a row of houses behind it. turn 0 faces the net from +Z.
static func town(root: Node, rng: RandomNumberGenerator, z: float, turn: float) -> void:
	var t := Node3D.new()
	t.rotation.y = turn
	root.add_child(t)
	for k in 26:
		var x := -112.5 + k * 9
		prop(t, "city-kit-roads/road-straight", Vector3(x, 0.02, z), 9, PI / 2)
		if k % 2 == 0:
			prop(t, "city-kit-suburban/building-type-" + "abcdefghijklmnopqrstu"[rng.randi() % 21], Vector3(x + rng.randf_range(-1.5, 1.5), 0, z + 15 + rng.randf_range(-2, 2)), rng.randf_range(12, 15), PI, Color.WHITE, ROOFS[rng.randi() % 5])
		if k % 3 == 0:
			prop(t, "city-kit-roads/light-curved", Vector3(x + 4, 0, z - 4.2), 6, 0, Color.WHITE, OFF)
		if rng.randf() < 0.4:
			prop(t, "car-kit/" + CARS[rng.randi() % CARS.size()], Vector3(x + rng.randf_range(-2, 2), 0.05, z + [-1.7, 1.7][rng.randi() % 2]), 4.4, PI / 2 + PI * (rng.randi() % 2), Color.WHITE, OFF)
	for k in 16:
		prop(t, TREES[rng.randi() % TREES.size()], Vector3(rng.randf_range(-115, 115), 0, z + [-8.0, 30.0][k % 2] + rng.randf_range(-2, 2)), rng.randf_range(7, 10), rng.randf() * TAU, BARK)


static func beach(root: Node, rng: RandomNumberGenerator, m: Dictionary) -> void:
	shore(root, rng, m.ground, m.sea, m.hill, m.cloud)
	var bright := [Color(1, 0.3, 0.3), Color(1, 0.75, 0.15), Color(0.2, 0.65, 0.95), Color(1, 0.45, 0.7)]
	for k in 12:  # the edge of the court: parasols and loungers, flags between them, people on the towels
		var a := k * TAU / 12 + 0.26
		var p := Vector3(cos(a), 0, sin(a)) * 25.3
		sunspot(root, rng, p, bright[k % 4])
		if k % 2 == 0:
			fan(root, rng, p + Basis(Vector3.UP, face(p) + PI) * Vector3(2.3, 0, 0.3), face(p), "sit")
		prop(root, "pirate-kit/flag", Basis(Vector3.UP, TAU / 24) * p * 0.98, 2.6, face(p), bright[(k + 2) % 4] * 1.6)
	dress(root, [["pirate-kit/rocks-sand-a", -40, -25, 6, 0.4], ["pirate-kit/rocks-sand-c", -36, -27, 3.5, 2], ["pirate-kit/rocks-sand-b", 42, -24, 5.5, 1], ["pirate-kit/rocks-sand-a", 44, 14, 4.5, 3],
		["pirate-kit/rocks-a", -44, -48, 10, 1], ["pirate-kit/rocks-b", -38, -53, 6, 2.5], ["pirate-kit/rocks-c", 56, -64, 11, 0.5], ["pirate-kit/rocks-a", 80, -120, 22, 2],
		["watercraft-kit/boat-sail-a", -9, -42, 7, 1.9], ["watercraft-kit/boat-sail-b", 40, -60, 7, -1.2], ["watercraft-kit/boat-speed-a", 6, -36, 5, 0.6], ["watercraft-kit/boat-fishing-small", -24, -36, 5, -0.5],
		["watercraft-kit/ship-ocean-liner", -90, -270, 90, 1.4], ["watercraft-kit/buoy", 12, -33, 1.6], ["watercraft-kit/buoy-flag", -4, -35, 2.2], ["watercraft-kit/buoy", 36, -39, 1.6],
		["pirate-kit/boat-row-large", 8, -25.6, 3.4, 0.5], ["nature-kit/canoe", -1.5, -26.2, 4.2, -0.3, 0.05], ["nature-kit/canoe_paddle", -0.4, -25.2, 1.6, 0.4],
		["pirate-kit/boat-row-small", 30.2, -36, 3.2, 0.1, -0.25]], Color.WHITE, OFF)
	# the pier, with a row boat tied up beside it
	for k in 8:
		prop(root, "pirate-kit/structure-platform-dock", Vector3(27, -0.75, -SEA - 0.8 - k * 2.95), 3)
	dress(root, [["pirate-kit/barrel", 26.3, -38, 0.9, 0, 0.8], ["pirate-kit/crate", 27.6, -43, 1.0, 0.3, 0.8], ["pirate-kit/flag-high-pennant", 26, -49.5, 4, PI / 2, 0.8]], Color(1, 0.5, 0.45))
	fan(root, rng, Vector3(27.4, 0.8, -46), 2.6)
	# lifeguard tower: a roofed deck on stilts under a red flag
	var guard := Vector3(-13, 0, -25.6)
	prop(root, "pirate-kit/structure-platform-dock", guard, 3.2)
	prop(root, "pirate-kit/structure-fence", guard + Vector3(0, 1.6, 0), 3.2, 0, Color(1, 0.55, 0.5))
	prop(root, "pirate-kit/flag-high", guard + Vector3(1.2, 4.4, 1.2), 2.6, 0, Color(1.6, 0.4, 0.4))
	fan(root, rng, guard + Vector3(0, 1.65, 0.3), 0.3)
	# kiosks, a canopy with crates and boards for hire, and people about
	dress(root, [["coaster-kit/stall-drinks", 30.5, 5, 4.6, -PI / 2], ["coaster-kit/stall-food", 30.8, 11, 3.8, -PI / 2], ["coaster-kit/trash", 28.6, 8, 0.9], ["coaster-kit/bench", 27.6, 14.5, 1.9, -2.2], ["coaster-kit/bench", 28, 0.5, 1.9, -1.4],
		["survival-kit/signpost", 27.2, 20, 1.9, 0.6], ["pirate-kit/crate", -29.5, 18.4, 1.1, 0.3], ["pirate-kit/barrel", -27.2, 21, 1.0], ["survival-kit/box-large", -28.6, 21.3, 0.8, 0.8], ["survival-kit/bucket", -4.6, -24.2, 0.4], ["pirate-kit/tool-shovel", -6.5, -24, 0.7, 0.5]], Color.WHITE, OFF)
	prop(root, "racing-kit/tentLong", Vector3(-29, 0, 20), 6, 0.9, Color.WHITE, bright[2])
	prop(root, "racing-kit/tent", Vector3(15, 0, 29), 3.4, -0.3, Color.WHITE, bright[0])
	for k in 4:  # surfboards
		part(root, ball(1.0, 16), bright[k], Vector3(-31.6 + k * 0.7, 0.95, 16 + k * 0.45), Vector3(0.3, 1.15, 0.06), EDGE).rotation = Vector3(-0.2, 0.9, 0)
	for p in [[28.4, 5.2, -PI / 2], [28.6, 11, -PI / 2], [27.5, 7, -2.0], [-27, 18, 2.2], [15, 28.6, 2.8], [8.5, -27.4, 0.4], [1.5, 28.5, 3.0]]:
		fan(root, rng, Vector3(p[0], 0, p[1]), p[2])
	# sandcastle: watch towers shrunk and tinted to sand
	for p in [[-5.2, -24.4, 1.0], [-4.3, -24.9, 0.7], [-5.9, -25.1, 0.75]]:
		prop(root, "pirate-kit/tower-watch", Vector3(p[0], 0, p[1]), p[2], rng.randf(), Color(1.5, 1.2, 0.75))
	# the boardwalk over the dunes to the road, and the town behind
	for k in 10:
		prop(root, "pirate-kit/platform", Vector3(0.4 * sin(k), -0.12, 27.5 + k * 2.9), 3, PI / 2 + rng.randf_range(-0.06, 0.06))
	town(root, rng, 76, 0.0)


static func backyard(root: Node, rng: RandomNumberGenerator, m: Dictionary) -> void:
	flat(root, 4000, 4000, m.ground, Vector3(0, -0.03, 0))
	grain(flat(root, 400, 400, m.ground, Vector3.ZERO, stripes([Color.WHITE, Color(0.93, 0.93, 0.93)]), 50), Vector3(220, 260, 1))  # mower stripes
	for k in 12:  # plank fence along the back, the right side and the front
		for side in [[Vector3(-29.2 + k * 4.86, 0, -27.5), 0.0], [Vector3(29.1, 0, -27 + k * 4.86), PI / 2], [Vector3(-29.2 + k * 4.86, 0, 27.9), 0.0]]:
			model(root, "nature-kit/fence_planks", side[0], 1, side[1], Color(1.1, 1.0, 0.95)).scale = Vector3(4.86, 4.8, 2)
	# the house along the left, its patio, and the street behind it
	prop(root, "city-kit-suburban/building-type-a", Vector3(-38, 0, -9), 16, PI / 2, Color.WHITE, ROOFS[0])
	prop(root, "city-kit-suburban/building-type-d", Vector3(-37.5, 0, 10), 14, PI / 2, Color.WHITE, ROOFS[0])
	flat(root, 6, 50, Color(0.78, 0.76, 0.72), Vector3(-28.4, LOW, 0), stripes([Color.WHITE, Color(0.9, 0.9, 0.9)], true), 1).mesh.material.uv1_scale = Vector3(4, 32, 1)  # paving slabs
	dress(root, [["furniture-kit/tableCross", -27.6, -5, 1.8, 0.1], ["furniture-kit/chair", -27.5, -3.7, 0.95, PI], ["furniture-kit/chair", -27.7, -6.3, 0.95, 0], ["furniture-kit/chair", -26.3, -5, 0.95, -PI / 2], ["furniture-kit/bench", -30.4, -13, 1.8, PI / 2], ["furniture-kit/trashcan", -30.6, 2.4, 0.8],
		["nature-kit/log_stack", -30.6, 18.5, 1.8, PI / 2], ["nature-kit/pot_large", -26.2, 5.5, 0.9], ["furniture-kit/benchCushion", -26.4, 12, 1.9, PI / 2]], Color(0.95, 0.8, 0.65))
	prop(root, "city-kit-commercial/detail-parasol-a", Vector3(-27.6, 0, -5), 3.0, 0.3, Color.WHITE, Color(0.9, 0.35, 0.3))
	for z in [-18.0, -9.5, -1.0, 4.5, 14.5, 21.0]:
		prop(root, "furniture-kit/pottedPlant", Vector3(-30.8, 0, z), 1.5, rng.randf() * TAU)
	for p in [[-27.4, -3.4, PI, "sit"], [-25.6, -11.6, 2.2, "idle"], [-26.3, 12, PI / 2, "sit"]]:
		fan(root, rng, Vector3(p[0], 0.15 if p[3] == "sit" else 0.0, p[1]), p[2], p[3])
	# kettle grill
	var grill := Vector3(-26.2, 0, -10.6)
	for a in 3:
		part(root, tube(0.03, 0.9), Color(0.2, 0.2, 0.22), grill + Vector3(cos(a * TAU / 3) * 0.3, 0.45, sin(a * TAU / 3) * 0.3))
	part(root, ball(0.45), Color(0.85, 0.25, 0.2), grill + Vector3(0, 1.0, 0), Vector3(1, 0.8, 1), EDGE)
	part(root, tube(0.47, 0.06), Color(0.2, 0.2, 0.22), grill + Vector3(0, 1.0, 0))
	# paddling pool, with loungers under a parasol
	part(root, tube(2.0, 0.5), Color(0.95, 0.5, 0.7), Vector3(20.5, 0.25, -20.5), Vector3.ONE, EDGE)
	water(part(root, tube(1.8, 0.52), Color.WHITE, Vector3(20.5, 0.25, -20.5)), Color(0.3, 0.7, 0.9), 2)
	sunspot(root, rng, Vector3(25.3, 0, -9), Color(0.2, 0.65, 0.95))
	# shed, vegetable patch, ride-on mower, wheelbarrow and a bench along the fences
	dress(root, [["city-kit-industrial/building-h", 22, 22, 7, PI], ["car-kit/tractor", 13.5, 24.6, 2.2, 2.3], ["fantasy-town-kit/cart", 25.6, 9.5, 2.2, 0.5], ["graveyard-kit/bench", 26.6, 2.5, 1.9, -PI / 2], ["survival-kit/barrel", 26.5, 14.3, 0.9], ["pirate-kit/crate-bottles", 16.6, 25.8, 1.0, 0.2], ["graveyard-kit/hay-bale", 10.4, 26, 1.3, 0.3]], Color.WHITE, OFF)
	for k in 3:
		for j in 6:
			prop(root, "nature-kit/crops_dirtRow", Vector3(-12 + j * 2.2, 0, 24.5 + k * 1.1), 2.2, 0, Color(0.75, 0.6, 0.5))
			prop(root, "nature-kit/" + ["crop_pumpkin", "crop_carrot", "crops_cornStageC"][k], Vector3(-12 + j * 2.2 + rng.randf_range(-0.4, 0.4), 0.1, 24.5 + k * 1.1), [0.7, 0.5, 1.5][k], rng.randf() * TAU, Color.WHITE, OFF if k < 2 else LEAF)
	# flower beds and bushes along the back and right fences
	flat(root, 54, 1.6, Color(0.5, 0.35, 0.25), Vector3(1, LOW, -26.4))
	flat(root, 1.6, 30, Color(0.5, 0.35, 0.25), Vector3(28, LOW, -9))
	for k in 110:
		var along := rng.randf_range(-25, 27)
		var across := rng.randf_range(-0.6, 0.6)
		prop(root, "nature-kit/" + ["flower_redA", "flower_yellowB", "flower_purpleC", "flower_yellowA", "flower_redC", "grass_large", "plant_bushSmall"][k % 7], Vector3(along, 0, -26.4 + across) if k % 3 else Vector3(28 + across, 0, along * 0.55 - 9), rng.randf_range(0.6, 1.0), rng.randf() * TAU)
	for x in [-22.0, -13.0, -4.0, 5.0, 13.5, 24.5]:
		prop(root, "nature-kit/" + ["plant_bushDetailed", "plant_bush", "plant_bushLarge"][rng.randi() % 3], Vector3(x, 0, -26.3), rng.randf_range(1.6, 2.4), rng.randf() * TAU)
	for p in [Vector3(25, 0, -24.5), Vector3(-22, 0, 24.5), Vector3(-21, 0, -24)]:
		prop(root, TREES[rng.randi() % TREES.size()], p, rng.randf_range(6, 8), rng.randf() * TAU, BARK)
	scatter(root, rng, "nature-kit/grass_large", 260, 30, 110, 0.5)
	# the neighbourhood: the street past the house, and yards with houses and trees on the other three sides
	town(root, rng, 56, -PI / 2)
	for k in 32:
		var a := lerpf(-PI * 0.72, PI * 0.72, (k % 16 + 0.5) / 16)
		var p := Vector3(cos(a), 0, sin(a)) * ((44 if k < 16 else 72) + rng.randf_range(0, 8))
		prop(root, "city-kit-suburban/building-type-" + "abcdefghijklmnopqrstu"[rng.randi() % 21], p, rng.randf_range(12, 15), face(p) + (rng.randi() % 3 - 1) * 0.3, Color.WHITE, ROOFS[rng.randi() % 5])
	ring(root, rng, TREES + ["city-kit-suburban/tree-large"], 34, 31, 40, 6, 9, -PI * 0.75, PI * 0.75, BARK)
	for kind in TREES:
		scatter(root, rng, kind, 45, 50, 200, 9, 0, TAU, BARK)
	hills(root, rng, m.hill, 330, 14, 36)
	clouds(root, rng, m.cloud, 14)



static func gym(root: Node, rng: RandomNumberGenerator, m: Dictionary) -> void:
	flat(root, 400, 400, Color(0.25, 0.25, 0.3), Vector3(0, -0.05, 0))
	grain(flat(root, 56, 56, m.ground, Vector3.ZERO, stripes([Color.WHITE, Color(0.93, 0.93, 0.93), Color(0.97, 0.97, 0.97), Color(0.9, 0.9, 0.9), Color(0.95, 0.95, 0.95)], true), 28), Vector3(77, 6, 1), 1.5, 0.45).rotation.y = PI / 2
	var pad := Color(0.2, 0.42, 0.8)
	var gold := Color(1, 0.78, 0.2)
	flat(root, 44, 22, m.ground.darkened(0.12), Vector3(0, 0.002, 0))
	lines(root, 44, 22, Color.WHITE, LOW)
	flat(root, 0.08, 22, Color.WHITE, Vector3(0, LOW, 0))
	lines(root, 18, 9, Color(0.3, 0.6, 0.95), HIGH)
	for x in [-3.0, 3.0]:
		flat(root, 0.08, 9, Color(0.3, 0.6, 0.95), Vector3(x, HIGH, 0))
	for x in [-19.1, 19.1]:  # the keys of the basketball court
		flat(root, 5.8, 4.9, pad, Vector3(x, 0.003, 0))
		lines(root, 5.8, 4.9, Color.WHITE, LOW, x)
	# four walls and a ceiling, drawn from the inside only
	for k in 4:
		var turn := k * PI / 2
		var out := Basis(Vector3.UP, turn) * Vector3(0, 0, -WALL)
		sheet(root, WALL * 2, 12, Color(0.93, 0.89, 0.8), out + Vector3(0, 6, 0), turn)
		sheet(root, WALL * 2, 1.7, pad, out * 0.999 + Vector3(0, 0.85, 0), turn)
		sheet(root, WALL * 2, 0.5, gold, out * 0.999 + Vector3(0, 1.95, 0), turn)
		sheet(root, WALL * 2, 0.35, pad, out * 0.999 + Vector3(0, 9.4, 0), turn)
		for j in 7:  # high windows
			var across := Basis(Vector3.UP, turn) * Vector3(-21 + j * 7, 0, 0)
			var pane := glow(root, QuadMesh.new(), Color(0.75, 0.9, 1.0), out * 0.998 + across + Vector3(0, 7.4, 0))
			pane.scale = Vector3(4.4, 2.2, 1)
			pane.rotation.y = turn
			sheet(root, 0.15, 2.2, Color(0.95, 0.95, 0.95), out * 0.997 + across + Vector3(0, 7.4, 0), turn)
	sheet(root, WALL * 2, WALL * 2, Color(0.8, 0.78, 0.74), Vector3(0, 12, 0), 0).rotation.x = PI / 2
	for k in 9:  # rafters with strip lights under them
		var z := -24.0 + k * 6
		part(root, box(WALL * 2, 0.7, 0.4), Color(0.35, 0.38, 0.45), Vector3(0, 11.4, z)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for x in [-18.0, -6.0, 6.0, 18.0]:
			glow(root, box(3.2, 0.12, 0.5), Color(1, 0.98, 0.9), Vector3(x, 10.95, z))
	# stands with a crowd along both long walls
	for s in [-1, 1]:
		for k in 12:
			prop(root, "racing-kit/grandStand", Vector3(-24.75 + k * 4.5, 0, s * 25.75), 4.5, PI if s > 0 else 0.0, Color.WHITE, pad)
		for k in 46:
			var row := rng.randi() % 4
			fan(root, rng, Vector3(rng.randf_range(-26.5, 26.5), 0.85 + row * 0.82, s * (24.1 + row * 0.95)), PI if s > 0 else 0.0, "sit")
	# hoops, team benches, banners, doors and sponsor boards at both ends
	for s in [-1, 1]:
		part(root, tube(0.12, 3.6), Color(0.25, 0.27, 0.32), Vector3(s * 25.6, 1.8, 0), Vector3.ONE, EDGE)
		part(root, box(1.9, 0.12, 0.12), Color(0.25, 0.27, 0.32), Vector3(s * 24.7, 3.5, 0))
		part(root, box(0.08, 1.1, 1.8), Color(0.97, 0.97, 0.97), Vector3(s * 23.8, 3.5, 0), Vector3.ONE, EDGE)
		part(root, box(0.1, 0.5, 0.65), Color(0.9, 0.3, 0.25), Vector3(s * 23.78, 3.35, 0))
		part(root, box(0.085, 0.4, 0.55), Color(0.97, 0.97, 0.97), Vector3(s * 23.77, 3.35, 0))
		var rim := TorusMesh.new()
		rim.inner_radius = 0.2
		rim.outer_radius = 0.25
		part(root, rim, Color(1, 0.45, 0.1), Vector3(s * 23.5, 3.05, 0))
		for z in [-18.0, -9.0, 9.0, 18.0]:
			prop(root, "fantasy-town-kit/banner-" + ["red", "green"][int(absf(z)) / 9 % 2], Vector3(s * (WALL - 0.4), 4.4, z), 3.2, PI / 2 + PI / 2 * s, Color.WHITE, OFF)
			prop(root, "racing-kit/billboardLow", Vector3(s * 26.6, 0, z * 0.9), 3.6, -s * PI / 2, Color.WHITE, OFF)
		for z in [-7.0, -4.2, 4.2, 7.0]:
			prop(root, "graveyard-kit/bench", Vector3(s * 24.2, 0, z), 2.2, -s * PI / 2, Color.WHITE, OFF)
			if rng.randf() < 0.6:
				fan(root, rng, Vector3(s * 24.0, 0.12, z), -s * PI / 2, "sit")
		prop(root, "furniture-kit/doorway", Vector3(s * (WALL - 0.2), 0, 21), 2.6, -s * PI / 2, Color(0.6, 0.45, 0.35))
		prop(root, "furniture-kit/speaker", Vector3(s * 26.8, 0, -21.5), 1.8, face(Vector3(s, 0, -1)), Color(0.5, 0.5, 0.55))
		prop(root, "coaster-kit/trash", Vector3(s * 27, 0, 19), 0.9)
	# scorer's table, scoreboard, ball cart and cones
	dress(root, [["furniture-kit/desk", -24.4, 12, 2.2, PI / 2], ["furniture-kit/chairDesk", -25.3, 12.3, 1.0, PI / 2], ["furniture-kit/laptop", -24.4, 11.8, 0.4, -PI / 2, 0.83]], Color(0.9, 0.85, 0.8))
	part(root, box(6, 2.4, 0.3), Color(0.12, 0.13, 0.18), Vector3(0, 9.6, -WALL + 0.3), Vector3.ONE, EDGE)
	glow(root, box(1.6, 1.3, 0.1), Color(0.3, 0.65, 1.0), Vector3(-1.7, 9.6, -WALL + 0.5))
	glow(root, box(1.6, 1.3, 0.1), Color(1, 0.35, 0.3), Vector3(1.7, 9.6, -WALL + 0.5))
	glow(root, box(0.5, 0.25, 0.1), Color(1, 0.9, 0.5), Vector3(0, 9.6, -WALL + 0.5))
	var cart := Vector3(24.6, 0, 12)
	part(root, box(1.4, 0.6, 0.9), pad, cart + Vector3(0, 0.6, 0), Vector3.ONE, EDGE)
	for k in 6:
		part(root, ball(0.2, 16), Color(1, 0.95, 0.3), cart + Vector3(-0.45 + (k % 3) * 0.45, 1.05, -0.2 + (k / 3) * 0.4), Vector3.ONE, 0.02)
	for p in [[24, -11.5], [24.8, -12.6], [23.6, -13.2], [-23.8, -12], [-24.6, -13.2], [-23.6, 14.2]]:
		prop(root, "car-kit/cone", Vector3(p[0], 0, p[1]), 0.5, 0, Color.WHITE, OFF)


static func bake(root: Node3D) -> void:
	var sets := {}
	for n in root.find_children("*", "MeshInstance3D", true, false):
		if n.skin or n.get_child_count() > 0:
			continue
		var at := inner(n, root)
		var shade_it: bool = n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and Vector2(at.origin.x, at.origin.z).length() < FAR
		if not shade_it:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var key := [n.mesh]
		if n.mesh is PrimitiveMesh:
			var m := n.mesh.material as StandardMaterial3D
			if not m:
				continue
			key = [n.mesh.get_class(), hash(n.mesh.get_mesh_arrays()[Mesh.ARRAY_VERTEX]), m.albedo_color, m.albedo_texture, m.uv1_scale, m.shading_mode, m.detail_enabled, m.next_pass != null]
		else:
			for k in n.mesh.get_surface_count():
				key.append(n.get_surface_override_material(k))
		key.append(shade_it)
		if not sets.has(key):
			sets[key] = []
		sets[key].append([n, at])
	for key in sets:
		var group: Array = sets[key]
		if group.size() < 2:
			continue
		var first: MeshInstance3D = group[0][0]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = first.mesh
		if not first.mesh is PrimitiveMesh:
			mm.mesh = first.mesh.duplicate()
			for k in mm.mesh.get_surface_count():
				mm.mesh.surface_set_material(k, first.get_surface_override_material(k))
		mm.instance_count = group.size()
		var i := MultiMeshInstance3D.new()
		i.multimesh = mm
		i.cast_shadow = first.cast_shadow
		for k in group.size():
			mm.set_instance_transform(k, group[k][1])
			group[k][0].free()
		root.add_child(i)


# Sets the sun for map i and returns [the place, its sky and air]. Places are built once and shared by
# their times of day; the caller adds the sky node and calls relight().
static func build(i: int, light: DirectionalLight3D) -> Array:
	var m: Dictionary = MAPS[i]
	light.light_color = m.sun
	light.light_energy = m.energy * 0.85
	light.rotation_degrees = m.angle

	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = m.sky
	sky.sky_horizon_color = m.horizon
	sky.ground_horizon_color = m.horizon
	sky.ground_bottom_color = m.ground
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky
	# a flat fill in the sky's tint
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = m.sky.lerp(m.horizon, 0.5)
	env.ambient_light_energy = [0.4, 0.55, 1.0][m.time]  # more fill in the dark hours
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.2  # bright ground rolls off instead of clipping
	env.tonemap_exposure = 1.15
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 1.3
	# haze from beyond the play area to the horizon
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = m.horizon
	env.fog_depth_begin = 50
	env.fog_depth_end = 420
	env.fog_density = 0.85
	env.fog_sky_affect = 0
	var world := WorldEnvironment.new()
	world.environment = env
	if places.has(m.place) and is_instance_valid(places[m.place]):  # the scene may have been freed
		return [places[m.place], world]

	var root := Node3D.new()
	var day: Dictionary = MAPS.filter(func(x): return x.place == m.place)[0]  # surfaces use the day's colours
	var rng := RandomNumberGenerator.new()
	rng.seed = m.place.hash()
	{"beach": beach, "backyard": backyard, "gym": gym}[m.place].call(root, rng, day)

	# scenery is softly shaded, with outlines in its own colour
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var s := (n.mesh.material if n.mesh is PrimitiveMesh else null) as StandardMaterial3D
		if not s:
			continue
		if s.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
			s.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
			s.rim_enabled = not (n.mesh is PlaneMesh or n.mesh is QuadMesh)
			s.rim = 0.25
			s.rim_tint = 0.6
		if s.next_pass:
			s.next_pass.albedo_color = s.albedo_color.darkened(0.6)

	bake(root)
	hoop(root, 2.1, 0.06, Color.WHITE, 0.012)  # serve line
	root.add_child(dark(m.place))
	places[m.place] = root
	return [root, world]
