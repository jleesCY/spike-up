extends Node3D
# A player's body, driven by the keyboard (human) or a bot.gd child.
# shortcut: no collisions between players or with scenery; move to CharacterBody3D when contact matters.

const Settings := preload("res://settings.gd")
const Ball := preload("res://ball.gd")
const Art := preload("res://art.gd")
const JUMP := 6.0
const JUMP_CHARGE := 0.45  # seconds of holding for the highest jump
const G := 14.0
const AREA := 22.0  # how far from the net players may run
const SPRINT := 1.5
const DOUBLE_TAP := 280  # longest time between the taps that start a sprint, in milliseconds
const DIVE_SPEED := 19.0
const DIVE_TIME := 0.22  # seconds in the air
const DIVE_BRAKE := 0.12  # the last of it slows to SKID_SPEED
const SKID_SPEED := 7.0  # speed on landing, sliding to a stop
const SKID_TIME := 0.25
const DIVE_COOLDOWN := 0.8
const STAGGER := 1.0  # seconds lost to being hit by the ball
const SPENT_UP := 2.5  # how many times longer getting up takes with no stamina
const RECOVER := 0.45  # seconds on the ground after a dive
# stamina runs 0..1; an empty tank is slow and weak
const SPRINT_COST := 0.3  # per second
const DIVE_COST := 0.3
const JUMP_COST := 0.1
const REGEN := 0.22  # per second, only on the feet and not sprinting

@export var human := false
@export var shirt := Color(0.2, 0.55, 0.9)
var wear := {}  # the look: Profile rows of settings.gd by key

signal did(what: String, strength: float)  # something worth a sound: step, jump, land, dive, flop

var speed := 5.0
var move := Vector2.ZERO
var jump := false
var dive := false
var sprint := false
var dashing := false  # sprinting from a double tap, until the movement keys are let go or stamina runs out
var tapped := ["", 0]  # the last movement key pressed, and when
var charge := 0.0  # 0..1 wind-up of the shot being held
var poised := false  # about to flick
var stamina := 1.0
var was := Vector3.ZERO  # position at the start of the last tick
var look := Vector3.ZERO  # the point the body faces
var vy := 0.0
var on_net := false  # standing on the net
var strode := 0.0  # ground covered since the last footstep
var crouch := 0.0  # 0..1 how loaded the jump is
var diving := 0.0
var skidding := 0.0  # seconds of the slide left
var dive_cd := 0.0
var recover := 0.0  # seconds left of the dive and getting up
var stagger := 0.0  # seconds left of reeling from the ball
var dive_dir := Vector2.ZERO
var vis: Node3D = preload("res://figure.gd").new()  # figure and animation
var ring: MeshInstance3D


func _ready() -> void:
	vis.top_level = true  # placed by seen()
	add_child(vis)
	was = position
	if human:
		var loop := TorusMesh.new()  # reach ring
		loop.inner_radius = 1.5
		loop.outer_radius = 1.56
		ring = Art.part(self, loop, Color.WHITE, Vector3(0, 0.02, 0), Vector3(1, 0.1, 1))
		ring.top_level = true


# Two quick taps of the same movement key start a sprint.
func _unhandled_input(event: InputEvent) -> void:
	if not human or not event.is_pressed() or event.is_echo():
		return
	for key in ["up", "down", "left", "right"]:
		if Settings.is_bind(event, key):
			var now := Time.get_ticks_msec()
			dashing = dashing or (tapped[0] == key and now - tapped[1] <= DOUBLE_TAP)
			tapped = [key, now]


func _physics_process(dt: float) -> void:
	was = position
	if human:
		# keys are relative to the camera
		var keys := Vector3(
			int(Settings.down("right")) - int(Settings.down("left")), 0,
			int(Settings.down("down")) - int(Settings.down("up"))).rotated(Vector3.UP, get_viewport().get_camera_3d().global_rotation.y)
		move = Vector2(keys.x, keys.z)
		jump = Settings.down("jump")
		dashing = dashing and move != Vector2.ZERO and stamina > 0
		sprint = dashing or Settings.down("sprint")
		dive = Settings.down("dive")
	var grounded := position.y <= 0
	dive_cd -= dt
	stagger -= dt
	if dive and dive_cd <= 0 and recover <= 0 and stagger <= 0 and move != Vector2.ZERO and grounded and stamina >= DIVE_COST:
		stamina -= DIVE_COST
		did.emit("dive", 0.7)
		diving = DIVE_TIME
		dive_cd = DIVE_COOLDOWN
		recover = DIVE_TIME + RECOVER * lerpf(SPENT_UP, 1.0, minf(stamina * 4, 1))  # slower with low stamina
		dive_dir = move.normalized()
	var running := sprint and move != Vector2.ZERO and stamina > 0 and charge == 0 and diving <= 0 and recover <= 0 and stagger <= 0
	if running:
		stamina -= SPRINT_COST * dt
	elif recover <= 0:
		stamina += REGEN * dt
	stamina = clampf(stamina, 0, 1)
	# charging a shot slows the run; an empty tank stops the sprint
	var v := move.normalized() * speed * (SPRINT if running else 1.0) * (0.85 if charge > 0 else 1.0)
	recover -= dt
	if diving > 0:
		v = dive_dir * lerpf(SKID_SPEED, DIVE_SPEED, clampf(diving / DIVE_BRAKE, 0, 1))
		diving -= dt
		if diving <= 0:
			skidding = SKID_TIME
			did.emit("flop", 0.8)
	elif skidding > 0 and recover > 0:
		v = dive_dir * SKID_SPEED * skidding / SKID_TIME
		skidding -= dt
	elif recover > 0 or stagger > 0:
		v = Vector2.ZERO  # no running or jumping while down; hitting still works
	var flat := (Vector2(position.x, position.z) + v * dt).limit_length(AREA)
	# the human's jump goes on release, higher the longer it was held
	if human and grounded and jump:
		crouch = minf(crouch + dt / JUMP_CHARGE, 1.0)
	var go := jump
	if human:
		go = crouch > 0 and not jump
	if grounded and go and diving <= 0 and recover <= 0 and stagger <= 0 and stamina >= JUMP_COST:
		stamina -= JUMP_COST
		did.emit("jump", 0.3 + 0.5 * crouch)
		vy = lerpf(JUMP * 0.6, JUMP * 1.4, crouch) if human else JUMP
	if not jump or not grounded:
		crouch = 0.0
	vy -= G * dt
	var y := maxf(0, position.y + vy * dt)
	# the net is solid from the side, but can be landed on
	on_net = false
	if flat.length() < Ball.NET_R + 0.25:
		if position.y >= Ball.NET_TOP:
			y = maxf(y, Ball.NET_TOP)
			on_net = y == Ball.NET_TOP
			if on_net:
				vy = 0
		else:
			flat = (flat if flat.length() > 0.01 else Vector2(0, 1)).normalized() * (Ball.NET_R + 0.25)
	if y == 0:
		if vy < -2:
			did.emit("land", clampf(-vy / 9.0, 0.2, 1.0))
		vy = 0
		# a footstep per stride of ground covered
		strode += Vector2(position.x, position.z).distance_to(flat)
		if strode > 1.2 and diving <= 0:
			strode = 0.0
			did.emit("step", 0.35 if sprint else 0.2)
	vis.wv = Vector3(flat.x - position.x, 0, flat.y - position.z) / dt  # velocity for the figure's stride; teleports are not included
	position = Vector3(flat.x, y, flat.y)


# The position to draw this frame.
func seen() -> Vector3:
	return Ball.between(was, position) if can_process() else position


func _process(_dt: float) -> void:
	var at := seen()
	vis.position = at
	if ring:
		ring.global_position = Vector3(at.x, 0.02, at.z)


func swing(at: Vector3, spike := true) -> void:  # spike: overhead; otherwise a two-handed bump
	vis.swing(at, spike)


func flinch(from: Vector3) -> void:  # hit by the ball
	stagger = STAGGER
	crouch = 0.0
	vis.flinch(from)


# Rebuilds the figure after a change of look.
func restyle() -> void:
	vis.restyle()


# One-shot reactions to winning or losing a point.
func cheer() -> void:
	vis.react(true)


func slump() -> void:
	vis.react(false)
