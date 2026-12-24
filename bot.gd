extends Node
# Bot brain, a child of a character. Reads the match (game) and acts through game.hit, game.toss and game.flick.
# Alone it bumps, sets to itself and attacks; in a pair whoever is nearest the landing bumps to the partner.

const Ball := preload("res://ball.gd")

# Everything that changes with difficulty: easy, normal, hard. See also BOT_CLEAN in main.gd.
const REACT := [0.4, 0.25, 0.12]  # seconds it stands still after the ball comes off the net
const SPEED := [4.0, 4.6, 5.3]  # run speed
const MIX := [[70, 20, 5, 0, 5], [45, 20, 15, 10, 10], [25, 15, 20, 20, 20]]  # weights of each attack: plain spike, soft drop, hard drive, flick, jump smash
const DRIVE := [0.7, 0.85, 1.0]  # the most power a drive gets
const DRIFT := [0.6, 0.45, 0.3]  # how far from dead opposite the attacker it may wait, in radians
const GAP := [0.0, 0.5, 0.9]  # how often it aims through the widest gap between the defenders
const LEAVE := [0.8, 0.5, 0.3]  # next to a human: leaves a ball they can reach unless it is this much nearer
const YIELD := [0.5, 1.5, 2.5]  # and counts itself this many metres further from every landing
const READS := [false, true, true]  # whether it reads where its human partner is aiming

# mostly flat hits, now and then some spin
const SPINS := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0), Vector2(1, 1)]

var game: Node
var me := 1
var plan := 0  # this possession's attack, an index into MIX's columns
var depth := 4.0  # this defence's distance from the net, and its angle from dead opposite
var drift := 0.0
var seen := -1  # whose turn it was last frame
var wait := 0.0
var react := 0.0
var skill := 1  # 0 easy, 1 normal, 2 hard


func _physics_process(dt: float) -> void:
	var body: Node3D = get_parent()
	var ball: Node3D = game.ball
	body.speed = SPEED[skill]
	var mate: Node3D = game.players[game.partner(me)]
	var ours: bool = game.rally and game.turn == game.team(me)
	# a second bounce on the net is the other side's fault
	var drop: Vector3 = ball.at(ball.land_time())
	var twice: bool = game.fresh and ball.live and Vector2(drop.x, drop.z).length() < Ball.NET_R - 0.1
	var mine := ours and not twice and go(body, mate)
	var goal := body.position
	body.jump = false
	body.poised = mine and plan == 3 and game.touches == 2 and not game.serving  # shows a coming flick
	if game.turn != seen:
		seen = game.turn
		new_plan()
	if game.held:
		if game.server == me:
			wait += dt
			if wait > 0.8:
				wait = 0.0
				game.toss()
	elif mine:
		goal = play(body, mate, ball, dt)
	elif ours and not game.serving:
		goal = support(body, mate)
	elif game.rally:
		# wait opposite the attacker, partners split to either side
		react = REACT[skill]
		var o := attacker(ball)
		var side := 0.0 if mate == body else (0.7 if me < game.partner(me) else -0.7)
		goal = -Vector3(o.x, 0, o.z).normalized().rotated(Vector3.UP, side + drift) * depth
	elif game.show.doing == "roam" and game.team(me) == game.show.team:  # victory lap
		goal = body.position.normalized().rotated(Vector3.UP, 0.5) * 4.5
		body.jump = randf() < dt
	var to := goal - body.position
	body.sprint = Vector2(to.x, to.z).length() > 2.0
	# dive for a ball about to land out of reach
	body.dive = mine and game.fresh and ball.live and ball.land_time() < 0.4 and Vector2(to.x, to.z).length() > 1.5
	body.move = Vector2(to.x, to.z) if Vector2(to.x, to.z).length() > 0.15 else Vector2.ZERO


# A new possession: picks an attack and a defending spot.
func new_plan() -> void:
	var roll := randi() % 100
	plan = 0
	while roll >= MIX[skill][plan]:
		roll -= MIX[skill][plan]
		plan += 1
	depth = randf_range(3.2, 6.5)
	drift = randf_range(-1, 1) * DRIFT[skill]


# The ball is this bot's: runs to it and bumps, sets or attacks. Returns where to run.
func play(body: Node3D, mate: Node3D, ball: Node3D, dt: float) -> Vector3:
	var goal := body.position
	react -= dt
	if react <= 0:
		goal = ball.at(minf(reach_t(body), ball.land_time()))
	var short: bool = game.receiving and game.touches == 0
	if short:  # returning a serve: feet stay outside the ring
		goal = goal * Vector3(1, 0, 1)
		goal = goal.normalized() * maxf(goal.length(), game.SERVE_DIST + 0.3)
	if short and (game.in_ring(body.position) or game.in_ring(ball.at(ball.land_time()))):
		return goal  # a serve landing inside the ring is the server's fault
	if game.touches > 0 and not game.serving and ball.vel.y > 0:
		return goal  # a pass is played on the way down
	if ball.position.distance_to(body.position + Vector3.UP) >= game.REACH * 0.7:
		return goal
	var out := Vector2(body.position.x, body.position.z).length()
	var third := randf() < 0.8  # mostly uses all three touches
	if game.touches < (2 if third else 1) and mate == body:
		var away := Vector2(body.position.x, body.position.z).normalized()
		game.hit(me, false, Vector3(away.x, 0, away.y) * 1.4 + Vector3.UP * Ball.R, 0.3)
	elif game.touches == 0 or (mate != body and game.touches == 1 and (third or out > 4.0)):  # a set, or too far out to spike
		# the set leads the partner toward the net; a human gets a higher one
		var lead: Vector2 = Vector2(mate.position.x, mate.position.z) + mate.move.normalized() * mate.speed * 0.5
		var pass_to: Vector2 = (lead - lead.normalized() * 0.5).limit_length(5.0 if mate.human else 2.2)
		if pass_to.length() < 1.2:
			pass_to = pass_to.normalized() * 1.2 if pass_to.length() > 0.01 else Vector2(1, 0)
		game.hit(me, false, Vector3(pass_to.x, Ball.R, pass_to.y), 0.15 if mate.human else 0.3)
	elif game.touches < 3 and ball.vel.y < 0:
		var jumping: bool = plan == 4 and not game.serving and ball.position.y > 1.9
		if jumping and body.position.y < 0.05:
			body.jump = true  # the hit comes once in the air
		elif not (jumping and body.vy > 2.0):  # still rising: hit near the top
			attack(body, ball)
	return goal


# The swing at the net, by this possession's plan.
func attack(body: Node3D, ball: Node3D) -> void:
	# better bots more often aim through the widest gap between the defenders
	var a := randf() * TAU
	var spot := Vector3(cos(a), 0, sin(a)) * randf() * (0.45 if game.serving else 0.9)
	var foe: int = game.after(game.team(me))
	if not game.serving and randf() < GAP[skill]:
		var foe_a: Vector3 = game.players[foe].position.normalized()
		var foe_b: Vector3 = game.players[game.partner(foe)].position.normalized()
		var best := 2.0
		for k in 6:
			a = randf() * TAU
			var try := Vector3(cos(a), 0, sin(a)) * randf() * 0.9
			var way: Vector3 = ((try - body.position) * Vector3(1, 0, 1)).normalized()
			var near := maxf(way.dot(foe_a), way.dot(foe_b))
			if near < best:
				best = near
				spot = try
	var power := randf_range(0.1, 0.65)
	if plan == 1 and not game.serving:
		power = randf_range(0.03, 0.2)
	elif plan in [2, 4] and not game.serving:
		power = randf_range(0.6, DRIVE[skill])
	var flick: bool = body.poised and game.in_ring(body.position)
	if game.hit(me, true, spot, power, 1.0, Vector2.ZERO if flick else SPINS.pick_random()) and flick and game.rally:
		# turned as far as allowed, toward the more open side
		var to_net: Vector3 = (-body.position * Vector3(1, 0, 1)).normalized()
		var turn: float = game.flick_limit(body.position) * randf_range(0.5, 1.0)
		var left: Vector3 = game.flick(body.position, to_net.rotated(Vector3.UP, turn))
		var right: Vector3 = game.flick(body.position, to_net.rotated(Vector3.UP, -turn))
		var open: Vector3 = game.players[foe].position.normalized()
		ball.steer = left if left.normalized().dot(open) < right.normalized().dot(open) else right


# The partner has the ball: where to be for their pass, or to cover them.
func support(body: Node3D, mate: Node3D) -> Vector3:
	var from_net := Vector3(body.position.x, 0, body.position.z).normalized()
	var theirs := Vector3(mate.position.x, 0, mate.position.z).normalized()
	# before its touch it closes in, after it drops back
	var goal := from_net * (3.0 if game.last == me else 1.6)
	if mate.human and game.touches == 0 and game.fresh:
		# getting set for the pass: hard goes to the open side, normal closes in, easy hangs back
		var side := 1.0 if theirs.rotated(Vector3.UP, PI / 2).dot(body.position) > 0 else -1.0
		goal = [goal.normalized() * 3.2, goal, theirs.rotated(Vector3.UP, PI / 2 * side) * 1.7][skill]
	if mate.human and game.last != me and game.touches < 2 and READS[skill]:
		if game.charging and not game.spiking:
			# the partner's aim is visible: go there
			var aim: Vector3 = game.ground_point() * Vector3(1, 0, 1)
			goal = aim.normalized() * clampf(aim.length(), 1.2, 6.0)
		elif game.charging:
			goal = from_net * 3.0  # they are taking it themselves: cover
	elif mate != body and not mate.human and theirs.dot(goal.normalized()) > 0.6:
		# a quarter turn round the net from the partner
		goal = theirs.rotated(Vector3.UP, PI / 2 * (1.0 if me < game.partner(me) else -1.0)) * goal.length()
	return goal


# Whether this bot, not its partner, should play the ball.
func go(body: Node3D, mate: Node3D) -> bool:
	if game.serving:
		return game.server == me
	if mate == body:
		return true
	if game.touches > 0:
		return game.may(me)  # touches alternate
	# the first touch belongs to whoever is nearest the landing
	var land: Vector3 = game.ball.at(game.ball.land_time()) * Vector3(1, 0, 1)
	var a := land.distance_to(body.position * Vector3(1, 0, 1))
	var b := land.distance_to(mate.position * Vector3(1, 0, 1))
	if mate.human:
		# a ball the human can reach is theirs; better bots judge this more strictly
		var theirs: bool = b < mate.speed * game.ball.land_time() * 0.9 + 0.8
		if theirs and a > b * LEAVE[skill]:
			return false
		a += YIELD[skill]
	return a < b or (a == b and me > game.partner(me))


# The opponent who will hit the ball.
func attacker(ball: Node3D) -> Vector3:
	var foe: int = game.before(game.team(me))  # the team that hits to this one
	var a: Vector3 = game.players[foe].position
	var b: Vector3 = game.players[game.partner(foe)].position
	return a if a.distance_to(ball.position) < b.distance_to(ball.position) else b


# Seconds until the body can meet the ball; if it cannot in time, the landing time plus the remaining run.
func reach_t(body: Node3D) -> float:
	var ball: Node3D = game.ball
	var end: float = ball.land_time()
	var t := 0.0
	var p: Vector3
	while t < end:
		p = ball.at(t)
		if p.y < 1.9 and Vector2(p.x - body.position.x, p.z - body.position.z).length() < body.speed * t + 0.5:
			return t
		t += 0.05
	p = ball.at(end)
	return end + Vector2(p.x - body.position.x, p.z - body.position.z).length() / body.speed
