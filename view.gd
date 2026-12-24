extends Camera3D
# The camera. Follows the player in a match, films cut shots behind the home page, and frames the character on the
# profile page. The match calls follow() once a frame.

const Settings := preload("res://settings.gd")

var shake := 0.0  # set by the match on a big hit, fading
var yaw := 0.0  # swing round the net, to stay behind the player
var pan := 0.0  # the player's own swing on top of it
var tilt := atan2(8.0, 7.0)  # height angle: low is near the ground, high is overhead
var wheel := 1.0  # the player's own zoom
var focus := Vector3.ZERO  # point on the ground the camera looks at
var zoom := 1.0
var tapped := ["", 0]  # the camera key last pressed and when, for double taps
var orbiting := false  # the middle mouse button is held
var orbit := Vector2.ZERO  # dragged offset from the normal view, round and up
var close := 0.0  # 0..1 how far the camera has moved to the orbit view
var shot := [0, 0.0, 0.0, 0]  # film shot: kind, seconds left, angle round the net, player watched
var film := [Vector3.ZERO, Vector3.ZERO]  # film camera position and target, eased
var swivel := Vector3(0, 0.3, 4.6)  # profile view: turn, height angle, distance

@onready var game: Node = get_parent()


func _unhandled_input(event: InputEvent) -> void:
	if game.demo:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and not -MOUSE_BUTTON_MIDDLE in Settings.binds.values():  # unless it is bound to an action
		orbiting = event.pressed
	elif event is InputEventMouseMotion and orbiting:
		orbit = Vector2(wrapf(orbit.x - event.relative.x * 0.006, -PI, PI), clampf(tilt + orbit.y + event.relative.y * 0.005, deg_to_rad(3), deg_to_rad(88)) - tilt)
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var up: bool = event.button_index == MOUSE_BUTTON_WHEEL_UP
		# the wheel works only with a camera key held
		if Settings.down("tilt"):
			tilt = clampf(tilt + deg_to_rad(4 if up else -4), deg_to_rad(15), deg_to_rad(85))
		elif Settings.down("pan"):
			pan = wrapf(pan + deg_to_rad(6 if up else -6), -PI, PI)
		elif Settings.down("zoom"):
			wheel = clampf(wheel * (0.9 if up else 1.1), 0.5, 2.5)
		return
	if not (event is InputEventKey or event is InputEventMouseButton) or event.is_echo() or not event.pressed:
		return
	for key in ["zoom", "pan", "tilt"]:
		if Settings.is_bind(event, key):
			if tapped[0] == key and Time.get_ticks_msec() - tapped[1] < 400:
				match key:
					"zoom": wheel = Settings.data.camera_zoom
					"pan": pan = deg_to_rad(Settings.data.camera_swing)
					"tilt": tilt = deg_to_rad(Settings.data.camera_angle)
			tapped = [key, Time.get_ticks_msec()]


func follow(dt: float) -> void:
	# centred on the player, the ball or the net by setting, pulling back with distance
	var me: Node3D = game.players[0]
	var want: Vector3 = [me.seen() * 0.75, game.ball.seen(), Vector3.ZERO][int(Settings.data.camera_focus)] * Vector3(1, 0, 1)
	focus = focus.lerp(want, 4 * dt)
	zoom = lerpf(zoom, maxf(1.0, (me.seen() * Vector3(1, 0, 1)).distance_to(focus) / 4.5), 4 * dt)
	# auto rotate: keeps the player between the camera and the net, except on top of it
	var out: Vector3 = me.seen() * Vector3(1, 0, 1)
	orbiting = orbiting and Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)  # a release over a menu is not reported
	close = move_toward(close, float(orbiting), 5 * dt)
	if close <= 0:
		orbit = Vector2.ZERO
	var u := smoothstep(0, 1, close)
	if orbiting:
		pass
	elif Settings.data.camera_rotate and out.length() > 1.0:
		yaw = lerp_angle(yaw, atan2(out.x, out.z), 1.5 * dt)
	elif not Settings.data.camera_rotate:
		yaw = lerp_angle(yaw, 0.0, 4 * dt)
	var middle := focus.lerp(me.seen() + Vector3.UP, u)
	var high := tilt + orbit.y * u
	look_at_from_position(middle + Vector3(0, sin(high), cos(high)).rotated(Vector3.UP, yaw + pan + orbit.x * u) * lerpf(10.6 * zoom, 7.0, u) * wheel, middle)
	if game.demo:
		# film shots change every few seconds, offset to clear the menu
		dt /= Engine.time_scale  # real time, while play is slowed
		shot[1] -= dt
		var cut: bool = shot[1] <= 0
		if cut:
			shot = [(shot[0] + randi_range(1, 5)) % 6, randf_range(4.5, 7.0), randf() * TAU, randi() % game.n]
		shot[2] += 0.1 * dt
		var ring := Vector3(sin(shot[2]), 0, cos(shot[2]))
		var b: Vector3 = game.ball.seen()
		var who: Vector3 = game.players[shot[3] % game.n].seen()
		var out_from: Vector3 = (who * Vector3(1, 0, 1)).normalized() if who.length() > 0.5 else ring
		var eye := Vector3.ZERO
		var at := Vector3.ZERO
		var lens := 60.0
		match shot[0]:
			0:  # the whole court, drifting round
				at = b * Vector3(0.5, 0, 0.5) + Vector3.UP
				eye = at + ring * 9.5 + Vector3.UP * 2.8
			1:  # flying with the ball
				at = b
				eye = b + ring * 3.5 + Vector3.UP * 1.2
				lens = 50.0
			2:  # close on one player, from low down
				at = who + Vector3.UP * 1.3
				eye = who + out_from.rotated(Vector3.UP, 0.6) * 3.2 + Vector3.UP * 1.0
				lens = 40.0
			3:  # beside the net, on the ground
				at = b * 0.3 + Vector3.UP * 0.3
				eye = ring * 2.6 + Vector3.UP * 0.35
			4:  # straight down from above
				at = b * Vector3(0.4, 0, 0.4)
				eye = at + Vector3.UP * 13 + ring * 1.5
				lens = 55.0
			5:  # a long lens sliding past
				at = b * 0.6 + Vector3.UP * 0.6
				eye = ring * 11 + ring.rotated(Vector3.UP, PI / 2) * (shot[1] - 3.0) * 1.2 + Vector3.UP * 0.7
				lens = 32.0
		var view := get_viewport().get_visible_rect().size
		var menu: float = game.home.side.anchor_right  # the share of the screen it covers
		if game.profiling:  # the profile page
			who = me.seen()
			at = who + Vector3.UP * (0.5 if game.gearing else 1.0)
			eye = at + Vector3(0, sin(swivel.y), -cos(swivel.y)).rotated(Vector3.UP, 0.35 + swivel.x) * swivel.z
			if game.gearing:  # further off when there is little room beside the menu
				eye = at + (eye - at) * maxf(1.0, view.y / (view.x * (1 - menu)))
			lens = 38.0
		var snap: bool = cut or game.profiling  # a dragged view is not eased
		film[0] = film[0].lerp(eye, 1.0 if snap else 3 * dt)
		film[1] = film[1].lerp(at, 1.0 if snap else 6 * dt)
		fov = lens
		var side: Vector3 = (film[1] - film[0]).cross(Vector3.UP).normalized() * film[0].distance_to(film[1]) * tan(deg_to_rad(lens / 2)) * view.x / view.y * menu  # to the middle of what the menu leaves free
		look_at_from_position(film[0] - side, film[1] - side)
	if game.show.busy():
		fov = game.show.lens
		look_at_from_position(game.show.eye, game.show.at)
	shake = move_toward(shake, 0, dt * 3)
	var kick := shake * 0.12 * float(Settings.data.camera_shake)
	h_offset = randf_range(-1, 1) * kick
	v_offset = randf_range(-1, 1) * kick
