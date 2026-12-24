extends Node3D
# shortcut: hand-written ballistics, no collision with players or props; use RigidBody3D if maps get obstacles.

signal net_hit(rim: bool)
signal grounded

const R := 0.1
const NET_R := 0.9
const NET_TOP := 0.2
# Rim and pocket are decided by how much of the ball's disc is over the net's disc where it lands (inside()):
# under RIM_SHARE is a rim, under POCKET_SHARE a pocket, more is clean.
const RIM := 0.03  # drawn width of the rim
const RIM_SHARE := 0.5
const POCKET_SHARE := 0.9
# The net is a round membrane tied to a fixed rim and pressed by the ball over a small patch (see press()).
# It gets stiffer and steeper toward the rim, which throws the ball back toward the centre.
const NET_A := 0.88  # radius where the drawn net is tied to the rim
const CONTACT := 0.07  # radius of the patch of the drawn net the ball presses on
const PATCH := 0.04  # radius of the patch that throws the ball
const MIN_SLACK := 0.2  # limits stiffness and slope at the rim, for the substeps' sake
const STIFF := 8100.0  # centre stiffness per unit of ball mass
const DAMP := 0.12  # damping ratio for a gentle ball
const DAMP_V := 4.0  # extra damping for harder hits
const GRIP := 80.0  # how fast the net drags the ball to its exit pace
const SPIN_KICK := deg_to_rad(24)  # how far full side spin turns the ball's heading as it leaves the net
const SPIN_BEND := 8.0  # how hard it goes on bending in the air, m/s2
const SPIN_UP := 0.35  # the share full backspin adds to the bounce off the net
const SPIN_DOWN := 0.3  # share full topspin takes from it
const SPIN_KEEP := 0.85  # share of ground pace that full spin adds (top) or takes away (back)
const SUBSTEPS := 12  # steps per tick while on the net
const G := 14.0
enum {CLEAN, LOFTED}  # perfect contact: fast, its height set by the jump. Mistimed: higher and slower
const RANGE := 19.0  # furthest a ball lands from the net after leaving it
const FLOAT := 0.65  # gravity share for a bumped or blocked ball
const SPIKE_SPEED := 14.0
const FLICK := Color(0.3, 0.95, 1.0)  # colour of a flick's aim, swirl and trail
const TICKS := 20  # trail length
const TRAIL := 0.6  # trail opacity at the ball, fading to nothing

const Art := preload("res://art.gd")
const Settings := preload("res://settings.gd")

var vel := Vector3.ZERO
var live := false
# Spin from a spike or serve. x: side (-1 left, +1 right of its flight); y: +1 topspin, -1 backspin.
var spin := Vector2.ZERO
var steer := Vector3.ZERO  # a flick's exit heading off the net, or zero
var facing := Basis.IDENTITY  # which way the ball's skin is turned
var rolling := Vector3.ZERO  # turning axis, radians a second
var curve := Vector3.ZERO  # sideways pull after the net, from side spin
var wobble := 0.0  # random drift after the net, from backspin
var pocket := false  # the last net hit was a pocket
var in_net := false  # pressing into the net right now
var net_t := 0.0
var entry := Vector3.ZERO  # where it last met the net
var entry_vel := Vector3.ZERO  # ground velocity it came in with
var g := G  # gravity on the ball now: G, or FLOAT of it after a bump
var shape := CLEAN  # how well the last spike was struck
var lift := 0.0  # extra bounce off the net for a spike hit from a jump
var freeze := 0.0  # hit-stop: seconds the ball still hangs
var heat := 0.0  # 0..1 power of the last hit, colours the trail
var past: Array = []  # positions a tick apart, latest first
var tail := MeshInstance3D.new()  # the trail
var due := false  # a new skin is queued
var was := Vector3.ZERO  # where the last tick began
var led := false  # a replay is moving the ball
var shadow: MeshInstance3D


# Visibility aids: drawn larger than it collides, a shadow spot below it, a trail, and a stretch along its flight.
func _ready() -> void:
	var blob := PlaneMesh.new()
	blob.size = Vector2.ONE * 1.1
	shadow = Art.glow(self, blob, Color.WHITE, Vector3.ZERO)
	var soft := GradientTexture2D.new()  # darkest in the middle, gone at the edge
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1, 0.5)
	soft.gradient = Gradient.new()
	soft.gradient.offsets = [0.0, 0.35, 0.7, 1.0]
	soft.gradient.colors = [0.5, 0.4, 0.12, 0.0].map(func(a): return Color(0.05, 0.06, 0.14, a))
	blob.material.albedo_texture = soft
	blob.material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow.top_level = true
	air(tail)
	add_child(tail)


# Gives the ball its skin material.
func dress() -> void:
	repaint()
	var grain := NoiseTexture2D.new()
	grain.noise = FastNoiseLite.new()
	grain.noise.frequency = 0.12
	grain.as_normal_map = true
	grain.seamless = true
	$Mesh.mesh.material.normal_enabled = true
	$Mesh.mesh.material.normal_scale = 0.25
	$Mesh.mesh.material.normal_texture = grain
	$Mesh.mesh.material.roughness = 0.55


# Repaints the ball in the chosen style; several calls in one frame make one new skin.
func repaint() -> void:
	if not due:
		due = true
		(func():
			due = false
			var base := Settings.colour("gear_ball_colour", Color.WHITE)
			$Mesh.mesh.material.albedo_texture = skin(base, Settings.colour("gear_ball_marks", base.darkened(0.25)), Settings.data.gear_ball_style)).call_deferred()


# Draws the ball's texture. Styles: ribs, beach ball panels, rings, dots.
static func skin(base: Color, marks: Color, style: int) -> ImageTexture:
	var im := Image.create(256, 128, false, Image.FORMAT_RGB8)
	var spots := range(16).map(func(k): return Vector3.UP.rotated(Vector3.RIGHT, acos(1 - (k + 0.5) / 8.0)).rotated(Vector3.UP, k * 2.4))  # evenly spread over the ball
	for y in 128:
		var lat := absf(y / 127.0 - 0.5) * 2  # 0 at the equator, 1 at a pole
		var plain := base.lerp(base.lightened(0.25), 1 - lat)
		for x in 256:
			var on := false
			match style:
				0: on = absf(sin(x / 256.0 * TAU * 6)) < 0.09 and lat < 0.72 or absf(lat - 0.74) < 0.025 or lat > 0.93
				1: on = x * 6 / 256 % 2 == 0 or lat > 0.9
				2: on = y * 7 / 128 % 2 == 1
				3:
					var out := Vector3.UP.rotated(Vector3.RIGHT, PI * y / 127.0).rotated(Vector3.UP, TAU * x / 256.0)
					for spot: Vector3 in spots:
						on = on or out.dot(spot) > 0.955
			im.set_pixel(x, y, marks if on else plain)
	return ImageTexture.create_from_image(im)


# Makes the outline jump to a colour and thicken, then fade back.
func flash(c: Color) -> void:
	var edge: StandardMaterial3D = $Mesh.mesh.material.next_pass
	edge.albedo_color = c
	edge.grow_amount = 0.07


# A softer flash that can be held part-way.
func glow(c: Color, amount: float) -> void:
	var edge: StandardMaterial3D = $Mesh.mesh.material.next_pass
	if amount > 0:
		edge.albedo_color = Color(0.05, 0.05, 0.08).lerp(c, amount)
		edge.grow_amount = lerpf(0.03, 0.07, amount)


# The position to draw this frame, between the last two ticks. Moves of over a metre are not blended.
static func between(from: Vector3, to: Vector3) -> Vector3:
	return from.lerp(to, Engine.get_physics_interpolation_fraction()) if from.distance_squared_to(to) < 1.0 else to


func seen() -> Vector3:
	return between(was, position) if live and not led and freeze <= 0 else position


func _process(dt: float) -> void:
	var at := seen()
	$Mesh.position = at - position
	var edge: StandardMaterial3D = $Mesh.mesh.material.next_pass
	if edge:
		edge.albedo_color = edge.albedo_color.lerp(Color(0.05, 0.05, 0.08), 2.5 * dt)
		edge.grow_amount = lerpf(edge.grow_amount, 0.03, 2.5 * dt)
	shadow.global_position = Vector3(at.x, 0.03, at.z)
	var high := clampf(at.y / 8.0, 0, 1)  # wider and fainter as the ball rises
	shadow.scale = Vector3.ONE * (1 + 0.5 * high)
	shadow.transparency = 0.45 * high
	var speed := vel.length() if live and freeze <= 0 else 0.0
	# rotation follows the spin; the stretch of a fast ball does not turn its skin
	var way := Vector3(vel.x, 0, vel.z).normalized()
	if spin != Vector2.ZERO and way != Vector3.ZERO:  # topspin rolls forward, backspin back, side spin about the upright
		rolling = rolling.lerp(Vector3.UP.cross(way) * spin.y * 26.0 + Vector3.UP * spin.x * 26.0, minf(10 * dt, 1))
	if live and freeze <= 0 and rolling.length() > 0.01:
		facing = (Basis(rolling.normalized(), rolling.length() * dt) * facing).orthonormalized()
		rolling *= 1.0 - 0.15 * dt
	var squeeze := Basis.IDENTITY
	if speed > 1:
		var d := vel / speed
		var extra := minf(speed * 0.02, 0.3)  # slight stretch with speed
		squeeze = Basis(Vector3.RIGHT + d * d.x * extra, Vector3.UP + d * d.y * extra, Vector3.BACK + d * d.z * extra)
	$Mesh.basis = squeeze * facing.scaled(Vector3.ONE * 2.2)
	draw_tail()


func draw_tail() -> void:
	var line := [seen()]
	for p in past:
		if p.distance_to(line[-1]) > 0.01:
			line.append(p)
	var hue := FLICK if steer != Vector3.ZERO else Color(1, 1, 0.8).lerp(Color(1, 0.2, 0.05), heat)
	ribbon(tail, line if live else [], Color(hue, TRAIL), 0.19)


# Prepares a node for ribbon(), drawn in world space.
static func air(node: MeshInstance3D) -> void:
	node.mesh = ImmediateMesh.new()
	node.top_level = true
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var see := StandardMaterial3D.new()
	see.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	see.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	see.cull_mode = BaseMaterial3D.CULL_DISABLED
	see.vertex_color_use_as_albedo = true
	node.material_override = see


# A flat ribbon along a line, facing the camera, narrowing and fading from its first point.
static func ribbon(node: MeshInstance3D, line: Array, hue: Color, wide: float) -> void:
	node.global_transform = Transform3D.IDENTITY
	node.mesh.clear_surfaces()
	var cam := node.get_viewport().get_camera_3d()
	if line.size() < 3 or not cam:
		return
	node.mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in line.size():
		var left := 1.0 - float(i) / (line.size() - 1)
		var along: Vector3 = line[maxi(i - 1, 0)] - line[mini(i + 1, line.size() - 1)]
		var across: Vector3 = along.cross(cam.global_position - line[i]).normalized() * wide * left
		for edge in [across, -across]:
			node.mesh.surface_set_color(Color(hue, hue.a * left))
			node.mesh.surface_add_vertex(line[i] + edge)
	node.mesh.surface_end()


func _physics_process(dt: float) -> void:
	was = position
	if led:
		return
	past.push_front(global_position)  # one trail sample a tick
	if past.size() > TICKS:
		past.pop_back()
	if freeze > 0:
		freeze -= dt
		return
	step(dt)


# The share of the ball's disc over the net's disc, seen from above, with its centre `flat` metres out.
static func inside(flat: float) -> float:
	if flat <= NET_R - R:
		return 1.0
	if flat >= NET_R + R:
		return 0.0
	var a := R * R * acos((flat * flat + R * R - NET_R * NET_R) / (2 * flat * R))
	var b := NET_R * NET_R * acos((flat * flat + NET_R * NET_R - R * R) / (2 * flat * NET_R))
	var c := 0.5 * sqrt((-flat + R + NET_R) * (flat + R - NET_R) * (flat - R + NET_R) * (flat + R + NET_R))
	return (a + b - c) / (PI * R * R)


# The net pressed `depth` deep, `flat` metres from the centre. x: stiffness per unit of ball mass;
# y: slope of the push toward the centre.
static func press(flat: float, depth: float) -> Vector2:
	var tilt := 0.0
	var slack := 0.0  # how much the net gives here
	for i in 6:  # the ball rests on the outer side of its dent, so solve for that point
		var at := minf(flat + R * sin(atan(tilt)), NET_R - PATCH - 0.002)
		var u := (NET_R * NET_R + PATCH * PATCH - at * at) / (2 * NET_R * PATCH)
		slack = maxf(acosh(u), MIN_SLACK)
		# slope: how fast the slack changes toward the rim
		tilt = minf(depth / 2 * at / (NET_R * PATCH * sinh(slack)) / slack, 1.2)
	return Vector2(STIFF * log(NET_R / PATCH) / slack * (1 + pow(depth / 0.12, 2)), tilt)


func step(dt: float) -> void:
	for i in SUBSTEPS:
		if live:
			substep(dt / SUBSTEPS)


func substep(dt: float) -> void:
	var prev := position
	# exact ballistic step, independent of frame rate
	position += vel * dt + Vector3.DOWN * 0.5 * g * dt * dt
	vel.y -= g * dt
	vel += curve * dt + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * wobble * dt
	var top := NET_TOP + R
	var flat := Vector2(position.x, position.z).length()
	if in_net:
		net_t += dt
		var depth := top - position.y
		if inside(flat) < RIM_SHARE:  # slid off over the rim
			in_net = false
			position.y = top
			vel = Vector3(vel.x, absf(vel.y), vel.z) * 0.4
			net_hit.emit(true)
		elif depth <= 0 and vel.y > 0:  # thrown clear
			in_net = false
			# Spin acts mostly as the ball leaves the net: side spin turns it, backspin lifts it, topspin lowers it.
			# In the air side spin keeps bending it and backspin makes it wander.
			curve = Vector3(-vel.z, 0, vel.x).normalized() * spin.x * SPIN_BEND
			wobble = maxf(-spin.y, 0) * 25.0
			g = G
			var flat_v := Vector3(vel.x, 0, vel.z).rotated(Vector3.UP, -spin.x * SPIN_KICK)
			vel.y *= 1.0 - (SPIN_DOWN if spin.y > 0 else SPIN_UP) * spin.y
			if shape == LOFTED:
				flat_v *= 0.6
				vel.y = maxf(vel.y * 1.5, 0.45 * flat_v.length())
				var hang := 2 * vel.y / G
				flat_v = flat_v.limit_length((4 + 5 * hang) / hang)
			elif lift > 0:
				vel.y *= 1 + lift
			if steer != Vector3.ZERO:  # flicked: new heading, no bend
				flat_v = steer * flat_v.length()  # steer's length is the share of pace kept
				curve = Vector3.ZERO
				steer = Vector3.ZERO
			# keep the landing inside the play area: cap the hang time, then the run and the bend
			vel.y = minf(vel.y, 15.0)
			var air := (vel.y + sqrt(vel.y * vel.y + 2 * G * position.y)) / G
			flat_v = flat_v.limit_length(RANGE * 0.75 / air)
			curve = curve.limit_length(RANGE * 0.5 / (air * air))  # bend distance is half its acceleration times the time squared
			vel = flat_v + Vector3.UP * vel.y
			shape = CLEAN
			lift = 0.0
			spin = Vector2.ZERO
			rolling *= 0.6  # the net takes some of the turn
			net_hit.emit(false)
		elif net_t > 0.6:  # died in the net
			live = false
			grounded.emit()
		elif depth > 0:
			var net := press(flat, depth)
			var k := net.x
			var tilt := net.y
			var n := (Vector3.UP - Vector3(position.x, 0, position.z).normalized() * tilt).normalized()
			# topspin comes off low, backspin high
			var zeta := minf(DAMP * (1 + pow(vel.dot(n) / DAMP_V, 2)) * (1 + 1.2 * maxf(spin.y, 0) - 0.3 * maxf(-spin.y, 0)), 0.9)  # capped below critical damping
			var push := maxf(k * depth - 2 * zeta * sqrt(k) * vel.dot(n), 0)
			# backspin brakes the ball, no spin and topspin keep its pace
			var slip := vel - entry_vel * (1 + SPIN_KEEP * minf(spin.y, 0))
			slip -= n * slip.dot(n)
			vel += (n * push - slip * GRIP) * dt
	elif vel.y < 0 and prev.y >= top and position.y < top:
		# crossing test, so a fast ball cannot pass through; uses the point where it crossed the net's plane
		var cross := prev.lerp(position, (prev.y - top) / maxf(prev.y - position.y, 0.0001))
		flat = Vector2(cross.x, cross.z).length()
		var share := inside(flat)
		if share > 0:
			position = cross
			entry = cross
			pocket = share < POCKET_SHARE
			if share < RIM_SHARE:  # mostly on the rim: a dead bounce
				# and a glance outward off the round tube
				vel = Vector3(vel.x, -vel.y, vel.z) * 0.3 + Vector3(cross.x, 0, cross.z).normalized() * 1.5
				net_hit.emit(true)
			else:
				in_net = true
				net_t = 0.0
				entry_vel = Vector3(vel.x, 0, vel.z)
	elif position.y < R:
		position.y = R
		vel = Vector3.ZERO
		live = false
		grounded.emit()


# Throws the ball so that it arrives at target after t seconds.
func launch(target: Vector3, t: float) -> void:
	t = maxf(t, 0.05)
	vel = (target - position) / t
	vel.y += 0.5 * g * t
	live = true
	spin = Vector2.ZERO
	steer = Vector3.ZERO
	in_net = false
	curve = Vector3.ZERO
	wobble = 0.0
	# every hit turns the ball a little: spikes roll forward, bumps float back
	var way := Vector3(vel.x, 0, vel.z).normalized()
	rolling = Vector3.UP.cross(way) * (7.0 if g == G else -5.0) + Vector3(randf_range(-2, 2), randf_range(-2, 2), randf_range(-2, 2))


func lob(target: Vector3, apex := 2.5) -> void:
	shape = CLEAN
	lift = 0.0
	var top := maxf(position.y, target.y) + apex
	g = G * FLOAT
	launch(target, sqrt(2 * (top - position.y) / g) + sqrt(2 * (top - target.y) / g))


func spike(target: Vector3, speed := SPIKE_SPEED) -> void:
	g = G
	launch(target, position.distance_to(target) / speed)


# Where the ball will be in t seconds, ignoring the net.
func at(t: float) -> Vector3:
	return position + vel * t + Vector3.DOWN * 0.5 * g * t * t


func land_time() -> float:
	return (vel.y + sqrt(vel.y * vel.y + 2 * g * maxf(position.y - R, 0))) / g
