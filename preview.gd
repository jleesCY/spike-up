extends "res://avatar.gd"
# A picture on a profile button: the character with one option on, some pieces alone, or the ball. Drawn when first
# shown and after a change.

const Figure := preload("res://figure.gd")
const Ball := preload("res://ball.gd")
const Hud := preload("res://hud.gd")
# The camera for each row, in model metres: [height, field of view, turn in degrees].
const VIEWS := {"look_skin_tone": [0.5, 11, 20], "look_hair": [0.55, 14.5, 30], "look_face": [0.49, 7.5, 0], "look_brows": [0.51, 7.5, 0], "look_mouth": [0.45, 7.5, 0], "look_beard": [0.44, 10, 20],
	"look_hat": [0.56, 13, 30], "look_glasses": [0.49, 10, 20], "look_top": [0.25, 16, 0], "look_pattern": [0.25, 13, 0], "look_bottoms": [0.12, 9, 20], "look_extras": [0.25, 13, 20]}
const HEAD := [0.52, 13, 30]
const BEHIND := [0.25, 13, 160]
const APART := {"look_hair": {12: [0.56, 17, 30], 6: [0.5, 13, 140], 19: [0.5, 13, 140]}, "look_hat": {8: [0.56, 13, 150], 7: [0.6, 16, 30]},
	"look_extras": {1: HEAD, 9: HEAD, 17: HEAD, 18: [0.49, 9, 0], 2: BEHIND, 7: BEHIND, 15: BEHIND, 3: [0.27, 18, 0], 4: [0.27, 18, 0], 8: [0.27, 18, 0], 12: [0.1, 9, 10], 14: [0.06, 8, 20]}}
# What is left off so that the option shows. Extras are left off in all but their own pictures.
const OFF := {"look_hair": ["look_hat"], "look_face": ["look_glasses"], "look_brows": ["look_glasses", "look_hat"], "look_mouth": ["look_beard"]}

static var drew := -1  # the frame the last model was built in: one per frame

var row := ""
var option: Variant
var only := []  # for a header: only these pieces, in default colours
var on: Button
var made: Variant  # what the model was made of
var stale := true
var outfit := {}  # a saved look to show instead of the current one


func _init(button: Button, of: String, picked: Variant, alone := [], view: Array = APART.get(of, {}).get(picked, VIEWS.get(of, [0.0, 13, 0]))) -> void:
	super()
	size = Vector2i(160, 160)
	msaa_3d = Viewport.MSAA_4X
	on = button
	row = of
	option = picked
	only = alone
	cam.position.y = view[0]
	cam.fov = view[1]
	model.rotation.y = deg_to_rad(view[2])


func _process(_dt: float) -> void:
	if not stale or not on.is_visible_in_tree():
		return
	if row == "gear_ball_style":
		var plain := Color(Settings.data.gear_ball_colour)
		if not turn():
			return
		if model.mesh == null:
			model.mesh = SphereMesh.new()
			model.mesh.radius = 0.21
			model.mesh.height = 0.42
			model.material_override = StandardMaterial3D.new()
			model.rotation = Vector3(0.5, 0, 0.3)
		model.material_override.albedo_texture = Ball.skin(plain, Settings.colour("gear_ball_marks", plain.darkened(0.25)), option)
	else:
		var wear := {} if only else Settings.data.duplicate()
		if outfit:
			wear = outfit
		elif not only:
			if row != "look_extras":
				wear.look_extras = []
			else:
				wear.look_top_tint = "#f5f5f0"  # so that team-coloured extras stand out
			for other in OFF.get(row, []):
				wear[other] = Settings.DEFAULTS[other]
			wear[row] = ([] if option == null else [option]) if Settings.DEFAULTS[row] is Array else option
		var now := [only if only else Figure.pieces_of(wear), Figure.wears(wear, "look_hat")]
		if now != made:
			if not turn():
				return
			made = now
			model.mesh = Figure.dressed(now[0], Figure.HOLDS.get(now[1], []), [] if only else Figure.BODY)
		if model.material_override == null:
			model.material_override = Figure.paint.duplicate()
		Figure.paint_as(model.material_override, wear, Hud.TEAM[0])
	stale = false
	render_target_update_mode = UPDATE_ONCE


static func turn() -> bool:
	var free := drew != Engine.get_process_frames()
	drew = Engine.get_process_frames()
	return free
