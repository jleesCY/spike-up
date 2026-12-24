extends SceneTree
# Run: godot --headless -s tools/figcheck.gd    (ends "figures ok")
# Checks the characters: every vertex rides a valid bone, and in bot play at several speeds no body part leaves the
# space it should be in.

const Figure := preload("res://figure.gd")
const BONES := ["root", "leg-left", "leg-right", "torso", "arm-left", "arm-right", "head"]

var bad := 0
var lowest := {}  # per state, the lowest vertex seen
const FLOOR := {"standing": -0.1, "air": -0.1, "down": -0.12}  # how far below the ground each state may reach


var seen := {}
var cheers := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		if bad < 20:
			printerr("FAIL: ", what)


# Tells when every figure has posed for this frame.
class After extends Node:
	signal posed

	func _process(_dt: float) -> void:
		posed.emit()


func _initialize() -> void:
	for file: String in Figure.FILES:
		var model: Node = load(Figure.FILE % file).instantiate()
		for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var a := m.mesh.surface_get_arrays(0)
			var per: int = a[Mesh.ARRAY_BONES].size() / a[Mesh.ARRAY_VERTEX].size()
			for v in a[Mesh.ARRAY_VERTEX].size():
				var to := String(m.skin.get_bind_name(a[Mesh.ARRAY_BONES][v * per]))
				check(a[Mesh.ARRAY_WEIGHTS][v * per] > 0.99 and to in BONES and (to == "head" or not m.name.contains("head")), "%s %s vertex %d rides %s" % [file, m.name, v, to])
		model.free()

	var all: Node = load(Figure.WARDROBE).instantiate()
	for m: MeshInstance3D in all.find_children("*", "MeshInstance3D", true, false):
		check(range(m.skin.get_bind_count()).map(func(k): return String(m.skin.get_bind_name(k))) == BONES, "%s hangs on the seven bones" % m.name)
	for row in Figure.WEAR:
		for option in Figure.WEAR[row]:
			for piece in Figure.WEAR[row][option]:
				if piece is String:
					check(all.find_child(piece, true, false) != null, "%s %s: there is a %s" % [row, option, piece])
	all.free()
	seed(1)
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.home.shut()
	game.add_bot(0)
	game.set_mode(5)
	var after := After.new()
	after.process_priority = 100
	root.add_child(after)
	await after.posed
	var tick := root.get_process_delta_time()
	for pass_ in 3:  # enough passes to show every option
		for k in game.players.size():
			var wear := {}
			for row in Figure.WEAR:
				var options: Array = Figure.WEAR[row].keys()
				wear[row] = options[(pass_ * 6 + k) % options.size()]
				if row in ["look_beard", "look_extras"]:  # several at once
					wear[row] = options.filter(func(o): return options.find(o) % 3 == pass_)
			game.players[k].wear = wear
			game.players[k].vis.restyle()
		# the last pass uses the longest frames figure.gd accepts
		for speed in [1.0, 0.4, 0.05 / tick]:
			print("characters from ", pass_ * 6, " at speed ", speed)
			Engine.time_scale = speed
			for f in 200:
				await after.posed
				var played: bool = game.show.busy()  # replays are not checked
				game.show.stop()
				for p in game.players:
					if not played:
						look(p)
					if f == 40:
						p.diving = 0.25
						p.dive_dir = Vector2(1, 0)
					if f == 100 or f == 48:  # a spike from the ground during a dive
						p.vis.swing(p.position + Vector3(0, 2.2, -0.4), true)
					if f == 130:
						p.vy = 7.0
						p.position.y = 0.01
					if f in [45, 110, 135]:  # struck while down, standing and in the air
						p.vis.flinch(p.position + Vector3(1.0 if f == 110 else -0.7, 1, 0.7))
					if f >= 60 and f < 100 or f >= 170:  # ready to flick
						p.vis.poise = 1.0
					if f == 160:
						p.vis.react(game.players.find(p) % 2 == 0)
						if p.vis.happy:  # every cheer gets a turn
							p.vis.variant = cheers % Figure.CHEERS
							cheers += 1
					if p.vis.pace > 0:
						seen["striding"] = true
					if p.vis.stun > 0.4 and p.vis.prone == 0:  # confirms that each pose was reached
						seen["reeling on the feet" if p.position.y <= 0 else "reeling in the air"] = true
	Engine.time_scale = 1
	for pose in ["striding", "reeling on the feet", "reeling in the air"]:
		check(seen.has(pose), "no figure was ever seen %s" % pose)
	print("lowest: ", lowest)
	print("figures ok" if bad == 0 else "figures FAILED: %d" % bad)
	quit(int(bad > 0))


# The posed mesh stays between the ground and well over the head. Only each bone's outermost vertices are tested.
func look(p: Node) -> void:
	var fig: Node3D = p.vis
	var sk: Skeleton3D = fig.sk
	var mesh: Mesh = fig.shown.mesh
	if mesh == null:
		return
	if not mesh.has_meta("tips"):
		var a := mesh.surface_get_arrays(0)
		var per: int = a[Mesh.ARRAY_BONES].size() / a[Mesh.ARRAY_VERTEX].size()
		var share := {}
		var hem := []  # the lowest edge of loose cloth, with bones and weights
		var bottom := INF
		for v in a[Mesh.ARRAY_VERTEX].size():
			if a[Mesh.ARRAY_WEIGHTS][v * per] < 0.99:
				if String(fig.shown.skin.get_bind_name(a[Mesh.ARRAY_BONES][v * per + 1])) in Figure.LOWER:
					continue  # skip the inside of elbows and knees
				if a[Mesh.ARRAY_VERTEX][v].y < bottom - 0.002:
					hem.clear()
					bottom = a[Mesh.ARRAY_VERTEX][v].y
				if a[Mesh.ARRAY_VERTEX][v].y < bottom + 0.002:
					hem.append([a[Mesh.ARRAY_VERTEX][v], a[Mesh.ARRAY_BONES].slice(v * per, v * per + per), a[Mesh.ARRAY_WEIGHTS].slice(v * per, v * per + per)])
				continue
			share.get_or_add(a[Mesh.ARRAY_BONES][v * per], []).append(a[Mesh.ARRAY_VERTEX][v])
		var tips := {}
		for b in share:
			var far := {}
			for k in 64:
				var y := 1 - (k + 0.5) / 32.0
				var way := Vector3(cos(k * 2.4) * sqrt(1 - y * y), y, sin(k * 2.4) * sqrt(1 - y * y))  # evenly spread directions
				var best: Vector3 = share[b][0]
				for v: Vector3 in share[b]:
					if v.dot(way) > best.dot(way):
						best = v
				far[best] = true
			tips[b] = far.keys()
		mesh.set_meta("tips", tips)
		mesh.set_meta("hem", hem)
	var who := "%s (%s)" % [p.name, p.wear]
	var head := sk.get_bone_global_pose(sk.find_bone("head")).basis.get_scale()
	check(head.x > 0.8 and head.x < 1.25 and head.y > 0.8 and head.y < 1.25 and head.z > 0.8 and head.z < 1.25, "%s head scale %s" % [who, head])
	var tips: Dictionary = mesh.get_meta("tips")
	var state := "down" if fig.down > 0 else "standing" if fig.position.y <= 0 else "air"
	var all: Transform3D = Transform3D(Basis.IDENTITY, fig.position * Vector3(-1, 0, -1)) * fig.transform * Figure.fit  # relative to the ground under the figure
	var turns := range(fig.shown.skin.get_bind_count()).map(func(b): return all * sk.get_bone_global_pose(sk.find_bone(fig.shown.skin.get_bind_name(b))) * fig.shown.skin.get_bind_pose(b))
	for h in mesh.get_meta("hem"):
		var y := 0.0  # a long skirt may dip slightly
		for k in h[1].size():
			y += (turns[h[1][k]] * h[0]).y * h[2][k]
		check(y > -0.17, "%s %s hem at %.3f" % [who, state, y])
	for b in tips:
		var bone := sk.find_bone(fig.shown.skin.get_bind_name(b))
		check(bone >= 0, "%s has no bone %s" % [who, fig.shown.skin.get_bind_name(b)])
		if bone < 0:
			continue
		var posed: Transform3D = turns[b]
		for v: Vector3 in tips[b]:
			var at := posed * v
			lowest[state] = minf(lowest.get(state, 0.0), at.y)
			check(at.is_finite() and at.y > (FLOOR.down if "shin" in sk.get_bone_name(bone) else FLOOR[state]) and at.y - fig.position.y < 3.6 and Vector2(at.x, at.z).length() < 2.0, "%s %s %s at %s [swing %.2f smash %s stun %.2f toss %.2f prone %.2f diving %.2f hold %s charge %.2f hands %s %s at height %.2f stretch %.2f hips %s speed %.1f]" % [who, state, sk.get_bone_name(bone), at, fig.sw, fig.smash, fig.stun, fig.flick, fig.prone, p.diving, fig.holding, p.charge, fig.hp[0], fig.hp[1], p.position.y, fig.stretch, fig.hips, Engine.time_scale])
