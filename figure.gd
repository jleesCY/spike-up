extends Node3D
# The figure of a character.gd (its parent) and all its animation. Body parts come from assets/characters/mini-*.glb
# and wardrobe.glb; elbows and knees are added on loading (jointed()). Each frame a pose is worked out from the
# character's state, eased on damped springs, and the limbs bend to reach it. Faces -Z.

const Ball := preload("res://ball.gd")
const Settings := preload("res://settings.gd")
# What each option of the Profile rows is made of: names of wardrobe.glb's pieces, or {name: paint to use instead},
# or [kit file, slot].
const FILES := ["male-a", "male-b", "male-c", "male-d", "male-e", "male-f", "male-g", "female-a", "female-b", "female-c", "female-d", "female-e", "female-f"]
const BODY := ["skull", [0, 7]]  # legs come with the bottoms, arms with the top
const TEE := ["trunk", "arms", "short"]
const LONG := ["trunk", "arms", "long"]
const WEAR := {
	"look_hair": {0: [[0, 1]], 2: ["spiky"], 3: ["quiff"], 4: [[7, 1]], 5: [[8, 1]], 6: [[11, 1]], 7: [[12, 1]], 9: ["mohawk"], 10: ["balding"], 12: ["afro"], 13: ["sidepart"], 14: ["flattop"], 15: ["braids"], 16: ["bob"], 17: ["topknot"], 18: ["curly"], 19: ["mullet"], 20: ["combover"]},
	"look_beard": {2: ["moustache"], 3: [[6, 2]], 4: [[1, 2]], 5: ["chin"], 6: ["sideburns"], 7: ["goatee"], 8: ["soul"], 9: ["handlebar"], 10: ["strap"], 11: ["chops"], 12: ["long-beard"]},
	"look_hat": {1: ["cap"], 2: ["beanie"], 3: ["headband"], 4: ["visor"], 5: ["bucket"], 6: ["bandana"], 7: ["tophat"], 8: ["cap-back"], 9: ["pompom"], 10: ["cowboy"], 11: ["crown"]},
	"look_glasses": {1: ["glasses"], 2: ["sunglasses"], 3: ["square"], 4: ["sport"], 5: ["patch"], 6: ["stars"], 7: ["goggles"]},
	"look_top": {0: TEE, 1: LONG, 2: LONG + ["shirt-tie"], 3: LONG + ["suit"], 4: LONG + ["braces"], 5: ["trunk", "arms", {"long": 10}, "puffer"], 8: LONG + ["blazer"], 9: LONG + ["jacket"], 10: LONG + ["hoodie"], 11: TEE + ["polo"], 13: TEE + ["jersey"], 14: ["trunk", "arms"], 15: ["trunk", "arms", {"long": 10}, "varsity"], 16: LONG + ["sweater"], 17: TEE + ["dungarees"]},
	"look_bottoms": {0: [[0, 6]], 1: [[1, 6]], 3: [[1, 6], "belt"], 4: [[0, 6], "skirt"], 5: [[0, 6], "long-skirt"], 6: [[1, 6], "stripes"], 7: [[1, 6], "pockets"], 8: [[0, 6], "belt"]},
	"look_extras": {1: ["earrings"], 2: ["backpack"], 3: ["wristbands"], 4: ["watch"], 5: ["whistle"], 6: ["scarf"], 7: ["cape"], 8: ["gloves"], 9: ["headphones"], 10: ["chain"], 11: ["medal"], 12: ["kneepads"], 13: ["bumbag"], 14: ["socks"], 15: ["wings"], 16: ["bowtie"], 17: ["flower"], 18: ["eyeblack"]},
	"look_face": {0: ["eyes-round"], 1: ["eyes-lashes"], 2: ["eyes-fierce"], 3: ["eyes-happy"], 4: ["eyes-sleepy"], 5: ["eyes-big"], 6: ["eyes-wide"], 7: ["eyes-side"], 8: ["eyes-wink"], 9: ["eyes-dots"], 10: ["eyes-stars"]},
	"look_brows": {1: ["brows-thin"], 2: ["brows-thick"], 3: ["brows-angry"], 4: ["brows-worried"], 5: ["brows-raised"], 6: ["brows-mono"]},
	"look_mouth": {0: ["mouth-smile"], 1: ["mouth-smirk"], 2: ["mouth-grin"], 3: ["mouth-laugh"], 4: ["mouth-flat"], 5: ["mouth-frown"], 6: ["mouth-o"], 7: ["mouth-tongue"], 8: ["mouth-cat"], 9: ["mouth-teeth"]},
}
const JERSEY := 13  # the top that shows a number
const VARSITY := 15
const STUBBLE := 1  # painted on the skin
const SHAVED := {11: 0.8, 9: 0.45, 17: 0.65}  # painted hair: how dark, per style
# How a hat holds the hair inside it: from what height, half width, and up to what height.
const HOLDS := {1: [0.545, 0.16, 0.65], 2: [0.545, 0.158, 0.655], 3: [0.55, 0.17, 0.63, true], 4: [0.55, 0.17, 0.63, true], 5: [0.545, 0.158, 0.65], 6: [0.545, 0.16, 0.652], 7: [0.57, 0.17, 0.612], 8: [0.545, 0.16, 0.65], 9: [0.545, 0.158, 0.655], 10: [0.57, 0.17, 0.607], 11: [0.55, 0.17, 0.66, true]}
const FILE := "res://assets/characters/mini-%s.glb"
const KEPT := [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_INDEX]
const WARDROBE := "res://assets/characters/wardrobe.glb"
const SIZE := 2.4  # scale of the model
const REST := 0.422  # hip height in the model's rest pose; the next five are joints too
const HIP := 0.49  # hip height when standing
const TRUNK := 1.3  # torso length factor
const DEPTH := 0.85  # torso depth factor
const CENTRED := Vector3(0, 0, -0.069 * DEPTH)  # moves the torso over the legs
const LEG := 0.211  # half the leg
const ARM := 0.33  # half the arm, shoulder to fingertip
const SHOULDER := Vector3(0.38, 0.38, 0)  # right shoulder, from the hips
const SOCKET := Vector3(0.2, 0, 0)  # right hip joint, from the hips
const SLOPE := PI / 2  # the arms rest straight out
const NECK := 0.52  # from the hips
const ANKLE := 0.0
const STRETCH := 1.7  # how far a limb may stretch to reach its target
const SWING := 0.4
const TOSS := 0.5  # seconds of the toss's follow-through
# UV2.x is the paint of a face, an index into the palette (paints()); CUSTOM0 is its place at rest, in model metres.
const PAINT := """shader_type spatial;
uniform vec4 paint[80] : source_color;
uniform float stubble = 0.0;
uniform float shaved = 0.0;
uniform int pattern = 0;
instance uniform float alarm = 0.0;  // 0..1 red tint
varying vec3 rest;
void vertex() {
	rest = CUSTOM0.xyz;
}
float speck(vec3 p) {
	p = floor(p * 170.0);
	return fract(sin(dot(p, vec3(12.99, 78.23, 37.72))) * 43758.55);
}
float bars(float at, float share) {
	float d = abs(fract(at) - 0.5) * 2.0, soft = fwidth(at) * 2.0 + 0.001;
	return 1.0 - smoothstep(share - soft, share + soft, d);
}
void fragment() {
	int what = int(UV2.x + 0.5);
	vec3 c = paint[what].rgb;
	float x = abs(rest.x);
	if (what == 1 && rest.y > 0.342 && x < 0.18) {  // the skin of the head
		float side = smoothstep(0.125, 0.15, x);
		float jaw = (1.0 - smoothstep(0.388, 0.4, rest.y)) * smoothstep(-0.03, 0.02, rest.z);
		float cheek = side * smoothstep(0.02, 0.04, rest.z) * (1.0 - smoothstep(0.075, 0.12, rest.z)) * (1.0 - smoothstep(0.5, 0.52, rest.y));
		float muzzle = step(0.13, rest.z) * (1.0 - smoothstep(0.068, 0.085, x)) * (1.0 - smoothstep(0.455, 0.47, rest.y));
		muzzle *= smoothstep(0.8, 1.3, length(vec2(rest.x / 0.043, (rest.y - 0.424) / 0.017)));  // not the lips
		float hairs = max(max(jaw, cheek), muzzle);
		c = mix(c, paint[7].rgb, stubble * hairs * (0.32 + 0.3 * speck(rest)));
		float scalp = max(smoothstep(0.572, 0.58, rest.y), smoothstep(0.0, 0.02, -rest.z) * smoothstep(0.44, 0.45, rest.y));
		scalp = max(scalp, side * (1.0 - smoothstep(0.06, 0.07, rest.z)) * smoothstep(0.5, 0.51, rest.y));
		c = mix(c, paint[2].rgb, shaved * scalp * (0.8 + 0.2 * speck(rest)));
	} else if (what == 3 && pattern > 0) {  // the cloth of the top
		float high = rest.x > 0.127 || rest.x < -0.127 ? x : rest.y;  // round the body, and round the sleeves
		float on = pattern == 1 ? bars(high * 21.0, 0.5) : pattern == 2 ? bars(rest.x * 42.0, 0.18)
			: pattern == 3 ? step(0.0, rest.x) : pattern == 4 ? 0.5 * (bars(rest.x * 14.0, 0.45) + bars(high * 14.0, 0.45))
			: pattern == 5 ? 1.0 - smoothstep(0.24, 0.29, length(fract(vec2(rest.x + (rest.z > 0.0 ? 0.0 : 0.01), high) * 21.0) - 0.5))
			: pattern == 6 ? step(0.5, fract(0.5 * (floor(rest.x * 20.0) + floor(high * 20.0))) * 2.0) : 1.0 - smoothstep(0.2, 0.33, high);
		c = mix(c, paint[22].rgb, on);
	}
	ALBEDO = mix(c, vec3(1.0, 0.05, 0.03), alarm);
	ROUGHNESS = 1.0;
}"""

static var parts := {}  # kit file: {slot: arrays}, read once
static var pieces := {}  # wardrobe name: arrays
static var looks := {}  # look: its mesh
static var bind: Skin
static var paint: ShaderMaterial
static var fit := Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * SIZE), Vector3.ZERO)  # the model faces the other way
static var unfit := fit.affine_inverse()
# clips used for the arms, the lean and the legs in the air
const KIT := "res://assets/kenney/mini-characters/character-male-a.glb"
const SHOES := ["shoe-left", "shoe-right"]
const LIMBS := ["arm-left", "arm-right", "leg-left", "leg-right"]
const LOWER := ["forearm-left", "forearm-right", "shin-left", "shin-right"]  # bones added from the elbow or knee on
const CREASE := 0.04  # how far each side of the joint the limb curves
static var clips := {}  # name: Animation
static var tracks := {}  # name: {bone: rotation track}
static var kit := []  # per limb: parent's rest, joint position, end offset, joint rest and turn
static var rests := {}  # torso and head: rest turn

var c: Node3D
var game: Node  # main.gd, for the shot charging, the ball and who holds it
var rig: Node3D  # the hips: torso and head hang off it
var pelvis: Node3D  # turns toward the direction of travel
var head: Node3D  # pivots at the neck
var sk: Skeleton3D
var dirty := false  # a rebuild is queued
var dressed_at := 0  # counts rebuilds, so that pictures know when to redraw
var shown := MeshInstance3D.new()
# limbs, arms then legs, left then right: bones, joints and rest frames
var upper: Array[int] = []
var lower: Array[int] = []
var joint: Array[Vector3] = []
var frame: Array[Basis] = []
var shoe: Array[int] = []  # a bone for each shoe, so it can stay flat
var sole: Array[float] = [0.0, 0.0]  # world direction each shoe points
var turned_from: Array[float] = [0.0, 0.0]  # its direction as its step began
var flat := 1.0  # 1: shoes lie flat; 0: they turn with the legs
var leg_turn := Basis.IDENTITY  # turn of the last limb posed, below its joint
var riders := []  # [bone, -, rest] for torso, head and root
var hp: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # this frame's pose: hand targets and sizes,
var stance: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # where the feet want to stand, from the body,
var fp: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # where they are posed when off the ground,
var hat: Array[Vector3] = [Vector3(-0.27, 0.8, -0.16), Vector3(0.27, 0.8, -0.16)]  # eased hand targets
var fat: Array[Vector3] = [Vector3(-0.2, ANKLE, 0), Vector3(0.2, ANKLE, 0)]  # eased foot targets when off the ground
var hip := Vector3(0, HIP, 0)  # eased hips, lean and head turn
var rot := Vector3.ZERO
var hrot := Vector3.ZERO
var vel: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]  # of the two hands, hips, lean, head
var clock := 0.0
var throb := 0.0  # phase of the red pulse of the player's character when low on stamina
var stride := 0.0  # gait cycle 0..1, advanced by distance travelled so planted feet do not slide
var plant: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # world position of each foot, standing or mid-step
var from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # where that step began, from the body
var step: Array[float] = [1.0, 1.0]  # progress of each foot's step; 1 is planted
var rush: Array[bool] = [false, false]  # that step is a quick correction, not part of the gait
var high: Array[float] = [0.0, 0.0]  # eased foot lift
var wv := Vector3.ZERO  # velocity
# the run's own motion, added on top of the springs
var go := 0.0  # 0..1 how much of it there is
var bob := Vector3.ZERO  # hips' bounce and sideways shift
var sway := Vector3.ZERO  # trunk's nod, twist and tip
var push := Vector3.ZERO  # eased acceleration, in figure space
var before := Vector3.ZERO  # the velocity last frame
var toe_out: Array[float] = [0.0, 0.0]  # how far each foot turns out from the hips
var tip: Array[float] = [0.0, 0.0]  # how far each shoe is up on its heel (positive) or toe
var free := 0.0  # 0: the feet walk the ground; 1: they follow the pose (in the air, diving)
var toe := 0.0  # feet and hips turn to the direction of travel
var face := 0.0  # yaw
var last_vy := 0.0
var s := 1.0  # squash and stretch
var sv := 0.0
var down := 0.0  # seconds left on the ground after a dive
var lying := 0.0  # seconds since a dive landed
var land := 0.0  # 0..1 how hard the last landing was, fading
var sw := 0.0  # seconds left of a swing
var smash := false  # that swing is a spike, not a bump
var power := 0.0
var wound := 0.0  # charge just before the swing
var hit := Vector3.ZERO
var held := false  # was holding the ball for the serve last frame
var holder := 1  # the hand under it
var flick := 0.0  # seconds left of the toss
var stun := 0.0  # seconds left of reeling from a ball to the body
var knock := Vector3.ZERO  # direction of the knock, in figure space
var poise := 0.0  # 0..1 into the flick stance
var snap := false  # that swing is a flick
var swirl := MeshInstance3D.new()  # trail drawn by the hand during a flick
var drawn: Array = []  # its points, latest first: [clock, place]
var emote := 0.0  # seconds left of a cheer or slump
var fidget := 6.0  # seconds until the next idle fidget
var peek := 0.0  # seconds left of looking around
var happy := false
var variant := 0
static var danced := 0  # the last cheer anyone did
const CHEERS := 10
const HEAD_BOX := AABB(Vector3(-0.6, -0.15, -0.36), Vector3(1.2, 0.9, 0.72))  # room for the head with hair and hats, about the neck
const GET_UP := 0.2  # seconds of the push up at the end of a dive

# This frame's pose, built up in stages (see _process), which settle() eases toward.
var diving: bool
var grounded: bool
var prone: float
var charge_now: float
var wind: float
var holding: bool
var turn: float
var ball_at: Vector3
var lv: Vector3
var tired: float
var walking: bool
var pace: float
var fast: float
var reach: float
var ground: float
var hips: Vector3
var pitch: float
var roll: float
var twist: float
var waist: float
var stretch: float
var nod: float
var shake: float
var loose: bool
var top: float



func _ready() -> void:
	c = get_parent()
	game = c.get_parent()
	var model: Node3D = load(FILE % "male-a").instantiate()  # for its skeleton
	model.transform = fit
	add_child(model)
	sk = model.find_children("*", "Skeleton3D", true, false)[0]
	for m in model.find_children("*", "MeshInstance3D", true, false) + model.find_children("*", "AnimationPlayer", true, false):
		m.free()
	if clips.is_empty():
		var from_kit: Node = load(KIT).instantiate()
		var bones: Skeleton3D = from_kit.find_children("*", "Skeleton3D", true, false)[0]
		var player: AnimationPlayer = from_kit.find_children("*", "AnimationPlayer", true, false)[0]
		for k in 4:
			var i := bones.find_bone(LIMBS[k])
			var end := bones.get_bone_global_rest(i).origin + (Vector3(1 if k == 0 else -1, 0, 0) * 2 * ARM if k < 2 else Vector3.DOWN * 2 * LEG) / SIZE  # the model's left is +X
			kit.append([bones.get_bone_global_rest(bones.get_bone_parent(i)), bones.get_bone_rest(i).origin, bones.get_bone_global_rest(i).affine_inverse() * end, fit * bones.get_bone_global_rest(i).origin, bones.get_bone_rest(i).basis])
		for b in ["torso", "head"]:
			rests[b] = bones.get_bone_rest(bones.find_bone(b)).basis.orthonormalized()
		for n in ["idle", "jump", "fall", "emote-yes", "emote-no"]:
			var a := player.get_animation(n)
			clips[n] = a
			tracks[n] = {}
			for k in a.get_track_count():
				if a.track_get_type(k) == Animation.TYPE_ROTATION_3D:
					tracks[n][String(a.track_get_path(k).get_subname(0))] = k
		from_kit.free()
	if paint == null:
		paint = ShaderMaterial.new()
		paint.shader = Shader.new()
		paint.shader.code = PAINT
	shown.material_override = paint.duplicate()  # its own palette
	sk.add_child(shown)
	shown.skeleton = NodePath("..")
	shown.custom_aabb = AABB(Vector3(-0.7, -0.2, -0.7), Vector3(1.4, 1.7, 1.4))  # the bones carry it away from its rest pose

	Ball.air(swirl)
	add_child(swirl)
	rig = Node3D.new()
	rig.position.y = REST
	add_child(rig)
	pelvis = Node3D.new()
	rig.add_child(pelvis)
	head = Node3D.new()
	head.position.y = NECK
	rig.add_child(head)
	for row in [["torso", rig.position], ["head", Vector3(0, REST + 0.4, 0)], ["root", rig.position]]:
		var i := sk.find_bone(row[0])
		riders.append([i, null, Transform3D(Basis.IDENTITY, -row[1]) * fit * sk.get_bone_global_rest(i)])
	for limb in ["arm", "leg"]:
		for x in [-1, 1]:
			upper.append(sk.find_bone(limb + ("-left" if x < 0 else "-right")))
			var along := Vector3(x * sin(SLOPE), -cos(SLOPE), 0) if limb == "arm" else Vector3.DOWN
			var across := along.cross(Vector3.BACK if limb == "arm" else Vector3.FORWARD)  # elbows bend back, knees forward
			joint.append(fit * sk.get_bone_global_rest(upper[-1]).origin)
			frame.append(Basis(across, along, across.cross(along)).inverse())
			lower.append(sk.add_bone(LOWER[lower.size()]))
			sk.set_bone_rest(lower[-1], sk.get_bone_global_rest(upper[-1]))
			sk.reset_bone_pose(lower[-1])
			if limb == "leg":
				shoe.append(sk.add_bone(SHOES[shoe.size()]))
				sk.set_bone_rest(shoe[-1], sk.get_bone_global_rest(upper[-1]))
				sk.reset_bone_pose(shoe[-1])  # set a pose before the first frame
	restyle()


# Tints the whole character red by this much.
func alarm(amount: float) -> void:
	shown.set_instance_shader_parameter("alarm", amount)


# Shows the character's look; several calls in one frame make one rebuild.
func restyle() -> void:
	if not dirty:
		dirty = true
		build.call_deferred()


func build() -> void:
	dirty = false
	var hat_on: int = wears(c.wear, "look_hat")
	var key := [pieces_of(c.wear), hat_on]
	if not looks.has(key):
		if looks.size() >= 40:
			looks.clear()  # those being worn stay
		looks[key] = dressed(key[0], HOLDS.get(hat_on, []))
	shown.mesh = looks[key]
	shown.skin = bind
	paint_as(shown.material_override, c.wear, c.shirt)
	dressed_at += 1


# A look's option for a row, its pieces, and a colour of it (or else_ when automatic).
static func wears(wear: Dictionary, row: String) -> Variant:
	return wear.get(row, Settings.DEFAULTS[row])


static func pieces_of(wear: Dictionary) -> Array:
	var worn := []
	for row in WEAR:
		var picked: Variant = wears(wear, row)
		for option in picked if picked is Array else [picked]:
			worn.append_array(WEAR[row].get(option, []))
	var top: int = wears(wear, "look_top")
	if top == JERSEY:
		var number: String = wears(wear, "look_number")
		for i in number.length():
			worn.append("number-%s-%s" % [number[i], "one" if number.length() == 1 else ["first", "second"][i]])
	elif top == VARSITY:
		worn.append("letter-" + wears(wear, "look_letter"))
	return worn


static func tint(wear: Dictionary, row: String, else_: Color) -> Color:
	var picked: String = wears(wear, row)
	return Color(picked) if picked != "" else else_


# Gives a material a look's colours, on a team that plays in `team`.
static func paint_as(m: ShaderMaterial, wear: Dictionary, team: Color) -> void:
	var all := PackedColorArray()
	all.resize(80)
	all.fill(Color.MAGENTA)
	var hair := tint(wear, "look_hair_tint", Color.BLACK)
	var top := tint(wear, "look_top_tint", team)
	var fixed := {1: tint(wear, "look_skin_tone", Color.BLACK), 2: hair, 3: top, 4: tint(wear, "look_bottoms_tint", team), 5: tint(wear, "look_shoe_tint", team), 6: tint(wear, "look_brows_tint", hair), 7: tint(wear, "look_beard_tint", hair),
		8: tint(wear, "look_hat_tint", team), 9: tint(wear, "look_hat_tint2", team), 10: tint(wear, "look_top_tint2", team), 11: tint(wear, "look_top_tint3", team), 12: tint(wear, "look_bottoms_tint2", team),
		13: tint(wear, "look_glasses_tint", team), 14: tint(wear, "look_glasses_tint2", team), 15: Color(0.8, 0.72, 0.45), 16: tint(wear, "look_face_tint", Color.BLACK), 17: Color(0.25, 0.22, 0.27), 18: Color(0.96, 0.96, 0.94),
		19: Color(0.88, 0.3, 0.33), 20: Color(0.72, 0.74, 0.78), 21: top.darkened(0.2), 22: tint(wear, "look_pattern_tint", team)}
	for k in fixed:
		all[k] = fixed[k]
	for n in WEAR.look_extras:
		all[30 + 2 * n] = tint(wear, "look_extra_%d" % n, team)
		all[31 + 2 * n] = all[30 + 2 * n].darkened(0.25)
	m.set_shader_parameter("paint", all)
	m.set_shader_parameter("stubble", float(STUBBLE in wears(wear, "look_beard")))
	m.set_shader_parameter("shaved", SHAVED.get(wears(wear, "look_hair"), 0.0))
	m.set_shader_parameter("pattern", wears(wear, "look_pattern"))


# The body and these pieces as one mesh, with hair and head held inside the hat.
static func dressed(worn: Array, hold: Array, body := BODY) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	for at in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
		arrays[at] = PackedVector3Array()
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array()
	arrays[Mesh.ARRAY_BONES] = PackedInt32Array()
	arrays[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array()
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array()
	arrays[Mesh.ARRAY_CUSTOM0] = PackedFloat32Array()
	var inside: Array = WEAR.look_hair.values().reduce(func(all, one): return all + one, ["skull"])
	for piece in body + worn:
		var a := arrays_of(piece)
		var first: int = arrays[Mesh.ARRAY_VERTEX].size()
		var held: bool = not hold.is_empty() and piece in inside
		for v: Vector3 in a[Mesh.ARRAY_VERTEX]:
			arrays[Mesh.ARRAY_CUSTOM0].append_array([v.x, v.y, v.z])
			if held and v.y > hold[0] and (hold.size() < 4 or v.y < hold[2]):
				v = Vector3(clampf(v.x, -hold[1], hold[1]), minf(v.y, hold[2]), clampf(v.z, -hold[1] - 0.002, hold[1] - 0.002))
			arrays[Mesh.ARRAY_VERTEX].append(v)
		for at in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			arrays[at].append_array(a[at])
		for uv: Vector2 in a[Mesh.ARRAY_TEX_UV2]:
			arrays[Mesh.ARRAY_TEX_UV2].append(Vector2(piece.values()[0], 0) if piece is Dictionary else uv)
		for ix in a[Mesh.ARRAY_INDEX]:
			arrays[Mesh.ARRAY_INDEX].append(ix + first)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh


# A piece's arrays: a kit file's slot, or a mesh of the wardrobe.
static func arrays_of(piece: Variant) -> Array:
	if not parts.has(0):
		parts[0] = cut(0)  # also finds the bones
	if piece is Array:
		if not parts.has(piece[0]):
			parts[piece[0]] = cut(piece[0])
		return parts[piece[0]][piece[1]]
	if pieces.is_empty():
		var all: Node = load(WARDROBE).instantiate()
		for m: MeshInstance3D in all.find_children("*", "MeshInstance3D", true, false):
			pieces[String(m.name)] = jointed(m.mesh.surface_get_arrays(0))
		all.free()
	return pieces[piece.keys()[0] if piece is Dictionary else piece]


# Which of a skin's binds a bone is, and which are the legs.
static func bone_at(skin: Skin, bone: String) -> int:
	return range(skin.get_bind_count()).find_custom(func(k): return skin.get_bind_name(k) == bone)


static func legs_at(skin: Skin) -> Array:
	return [bone_at(skin, "leg-left"), bone_at(skin, "leg-right")]


# Cuts limbs across at the elbow or knee and blends the far part onto the lower bone. Cloth hung from several bones
# is left as it is.
static func jointed(a: Array) -> Array:
	var per: int = a[Mesh.ARRAY_BONES].size() / a[Mesh.ARRAY_VERTEX].size()
	var has_uv: bool = a[Mesh.ARRAY_TEX_UV2] != null
	for k in 4:
		var bone := bone_at(bind, LIMBS[k])
		var lower_bone := bone_at(bind, LOWER[k])
		var origin := bind.get_bind_pose(bone).affine_inverse().origin
		var along := Vector3.DOWN if k > 1 else Vector3(signf(origin.x), 0, 0)
		var middle := along.dot(origin) + (LEG if k > 1 else ARM) / SIZE + (0.0 if k > 1 else 0.024)  # just past the elbow, clear of short sleeves
		var on := func(v: int) -> bool: return a[Mesh.ARRAY_BONES][v * per] == bone and a[Mesh.ARRAY_WEIGHTS][v * per] > 0.99
		if not range(a[Mesh.ARRAY_VERTEX].size()).any(on):
			continue
		for at in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var line: float = middle + at * CREASE
			var cuts := {}  # edge: the vertex where the line crosses it
			var index := PackedInt32Array()
			for t in range(0, a[Mesh.ARRAY_INDEX].size(), 3):
				var tri: Array = [a[Mesh.ARRAY_INDEX][t], a[Mesh.ARRAY_INDEX][t + 1], a[Mesh.ARRAY_INDEX][t + 2]]
				var far := tri.map(func(v): return along.dot(a[Mesh.ARRAY_VERTEX][v]) - line)
				if far.min() > -0.0001 or far.max() < 0.0001 or not tri.all(on):
					index.append_array(tri)
					continue
				var sides := [[], []]  # corners of the piece on each side, in order
				for c in 3:
					var d := (c + 1) % 3
					if absf(far[c]) <= 0.0001:
						sides[0].append(tri[c])
						sides[1].append(tri[c])
						continue
					sides[int(far[c] > 0)].append(tri[c])
					if absf(far[d]) > 0.0001 and far[c] * far[d] < 0:
						var edge := Vector2i(mini(tri[c], tri[d]), maxi(tri[c], tri[d]))
						if not cuts.has(edge):
							cuts[edge] = a[Mesh.ARRAY_VERTEX].size()
							var u: float = far[c] / (far[c] - far[d])
							a[Mesh.ARRAY_VERTEX].append(a[Mesh.ARRAY_VERTEX][tri[c]].lerp(a[Mesh.ARRAY_VERTEX][tri[d]], u))
							a[Mesh.ARRAY_NORMAL].append(a[Mesh.ARRAY_NORMAL][tri[c]].lerp(a[Mesh.ARRAY_NORMAL][tri[d]], u).normalized())
							if has_uv:
								a[Mesh.ARRAY_TEX_UV2].append(a[Mesh.ARRAY_TEX_UV2][tri[c]])
							for at_ in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
								a[at_].append_array(a[at_].slice(tri[c] * per, tri[c] * per + per))
						sides[0].append(cuts[edge])
						sides[1].append(cuts[edge])
				for side in sides:
					for c in range(2, side.size()):
						index.append_array([side[0], side[c - 1], side[c]])
			a[Mesh.ARRAY_INDEX] = index
		for v in a[Mesh.ARRAY_VERTEX].size():
			if on.call(v):
				var share := smoothstep(-CREASE, CREASE, along.dot(a[Mesh.ARRAY_VERTEX][v]) - middle)
				a[Mesh.ARRAY_WEIGHTS][v * per] = 1 - share
				a[Mesh.ARRAY_BONES][v * per + 1] = lower_bone
				a[Mesh.ARRAY_WEIGHTS][v * per + 1] = share
				if share > 0.99:  # the first match keeps the vertex
					a[Mesh.ARRAY_BONES][v * per] = lower_bone
					a[Mesh.ARRAY_WEIGHTS][v * per] = 1.0
					a[Mesh.ARRAY_WEIGHTS][v * per + 1] = 0.0
	return a


# One kit file's head and body, sorted into its slots' arrays.
static func cut(file: int) -> Dictionary:
	var model: Node = load(FILE % FILES[file]).instantiate()
	var out := {}
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var a := m.mesh.surface_get_arrays(0)
		if bind == null:
			bind = m.skin.duplicate()
			for k in 2:
				bind.add_named_bind(SHOES[k], bind.get_bind_pose(legs_at(m.skin)[k]))
			for k in 4:
				bind.add_named_bind(LOWER[k], bind.get_bind_pose(bone_at(m.skin, LIMBS[k])))
		var legs := legs_at(m.skin)
		var per: int = a[Mesh.ARRAY_BONES].size() / a[Mesh.ARRAY_VERTEX].size()
		var moved := PackedInt32Array()  # where each vertex went in its slot's arrays
		for v in a[Mesh.ARRAY_VERTEX].size():
			var slot := roundi(1 - a[Mesh.ARRAY_TEX_UV2][v].y)  # V is flipped in the file
			if not out.has(slot):
				out[slot] = []
				out[slot].resize(Mesh.ARRAY_MAX)
				for at in KEPT:
					out[slot][at] = a[at].duplicate()
					out[slot][at].clear()
			var to: Array = out[slot]
			moved.append(to[Mesh.ARRAY_VERTEX].size())
			for at in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV2]:
				to[at].append(a[at][v])
			for at in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
				to[at].append_array(a[at].slice(v * per, v * per + per))
			if slot == BODY[1][1] and a[Mesh.ARRAY_BONES][v * per] in legs:
				to[Mesh.ARRAY_BONES][-per] = m.skin.get_bind_count() + legs.find(a[Mesh.ARRAY_BONES][v * per])
		for ix in a[Mesh.ARRAY_INDEX]:
			out[roundi(1 - a[Mesh.ARRAY_TEX_UV2][ix].y)][Mesh.ARRAY_INDEX].append(moved[ix])
	model.free()
	for slot in out:
		jointed(out[slot])
	return out


func swing(at: Vector3, spike := true) -> void:
	hit = at
	smash = spike
	sw = SWING
	snap = spike and c.poised
	emote = 0.0  # playing the ball ends a cheer
	power = maxf(wound, 0.25) if c.human else 0.6  # bots have no charge
	sv += 1.5 + 2.5 * power if spike else 1.0


# Struck by the ball: knocked back, arms out, head shaking.
func flinch(from: Vector3) -> void:
	stun = c.STAGGER
	sw = 0.0
	knock = (to_local(from) * Vector3(-1, 0, -1)).normalized()
	sv -= 4.0


func react(win: bool) -> void:
	happy = win
	emote = 1.6
	if win:
		danced = (danced + randi_range(1, CHEERS - 1)) % CHEERS  # never the same cheer twice in a row
	variant = danced if win else randi() % 3


# A slightly underdamped spring easing x toward `to` at rate w, exact for any frame time. vel[i] keeps its speed.
func damp(i: int, x: Vector3, to: Vector3, w: float, dt: float, z := 0.6) -> Vector3:
	var d := x - to
	var wd := w * sqrt(1 - z * z)
	var e := exp(-z * w * dt)
	var b := (vel[i] + z * w * d) / wd
	var now := e * (d * cos(wd * dt) + b * sin(wd * dt))
	vel[i] = -z * w * now + e * wd * (b * cos(wd * dt) - d * sin(wd * dt))
	return to + now


# Where clip `name` at time t puts the end of limb k, from its joint.
static func swung(name: String, k: int, t: float) -> Vector3:
	var a: Animation = clips[name]
	var turned: Basis = Basis(a.rotation_track_interpolate(tracks[name][LIMBS[k]], fposmod(t, a.length))) if tracks[name].has(LIMBS[k]) else kit[k][4]
	return fit * (kit[k][0] * Transform3D(turned, kit[k][1]) * kit[k][2]) - kit[k][3]


# How that clip leans the torso or turns the head: pitch, twist, roll.
static func leant(name: String, bone: String, t: float) -> Vector3:
	var a: Animation = clips[name]
	if not tracks[name].has(bone):
		return Vector3.ZERO
	var e: Vector3 = (Basis(a.rotation_track_interpolate(tracks[name][bone], fposmod(t, a.length))) * rests[bone].inverse()).get_euler()
	return Vector3(-e.x, e.y, -e.z)


# Sets bone i so that what rests at `from` is at `to`, turned and stretched by b.
func pose(i: int, b: Basis, from: Vector3, to: Vector3) -> void:
	sk.set_bone_global_pose(i, unfit * Transform3D(b, to - b * from) * fit * sk.get_bone_global_rest(i))


# Corners of a shoe's sole and of a hand at rest, right side.
const SOLE: Array[Vector3] = [Vector3(0.04, 0, -0.25), Vector3(0.357, 0, -0.25), Vector3(0.04, 0, 0.262), Vector3(0.357, 0, 0.262)]
const FIST: Array[Vector3] = [Vector3(0.78, 0.48, -0.2), Vector3(0.78, 0.48, 0.2), Vector3(0.92, 0.58, -0.2), Vector3(0.92, 0.58, 0.2)]


# Points limb k (two bones, each l long) from a toward b, its joint bending toward pole for a leg and back for an arm.
# Stretches when out of reach, further with give. Returns where its end is.
func limb(k: int, a: Vector3, b: Vector3, l: float, pole: Vector3, give := 1.25, lift := 6) -> Vector3:
	if k < 2:
		b.y = maxf(b.y, 0.16 - c.seen().y)  # a hand stays above the ground
	var d := b - a
	var dir := d.normalized() if d.length() > 0.001 else Vector3.DOWN
	var n := clampf(d.length(), (0.7 if k >= 2 else 1.0) * l, 2 * l * give)
	if k < 2 and (a + dir * n).y < 0.16 - c.seen().y:  # an arm that would end underground is turned up
		dir = (Vector3(a.x + dir.x * n, 0.16 - c.seen().y, a.z + dir.z * n) - a).normalized()
	var side := signf(joint[k].x)
	var bend := pole
	if k < 2:  # an arm turns the shortest way from its rest
		var own := (rig.basis.inverse() * dir).normalized()
		pole = rig.basis * (Quaternion(Vector3(side, 0, 0), own) * Vector3.BACK)
		bend = rig.basis * (own.cross(Vector3.RIGHT) + Vector3(0.25 * side, -0.35, 0.15))  # elbow behind a lowered hand, under a raised one
	var out := (pole - pole.project(dir)).normalized()
	if out == Vector3.ZERO:  # the pole lies along the limb
		out = dir.cross(Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.BACK).normalized()
	var x := dir.cross(out)
	var reaches := 2 * l * (1.06 if k >= 2 else 1.0)  # how long it is when straight
	var fold := minf(acos(minf(n / reaches, 1)), 0.5 if k >= 2 else 0.6)  # turn of each half off the line, limited; past that the limb shortens
	var long := n / (2 * cos(fold))  # each half
	var hinge := bend.slide(dir)
	hinge = dir.cross(hinge).normalized() if hinge.length() > 0.001 else x
	if k < 2 and (a + dir.rotated(hinge, fold) * long).y < 0.2 - c.seen().y and absf(dir.y) < 0.95:
		hinge = dir.cross(Vector3.UP).normalized()  # near the ground the elbow bends up
	var to := Basis(x, dir * long / l, x.cross(dir)) * frame[k]
	var above := Basis(hinge, fold) * to
	var below := Basis(hinge, -fold) * to
	var middle := joint[k] + (Vector3(side, 0, 0) if k < 2 else Vector3.DOWN) * l
	var at := a + dir.rotated(hinge, fold) * long
	if lift > 0:  # raise the end if its corners would dip underground
		var dip := 0.0
		for corner: Vector3 in SOLE if k >= 2 else FIST:
			dip = maxf(dip, -(below * (corner * Vector3(side, 1, 1) - middle) + at).y - c.seen().y)
		if dip > 0.05:
			return limb(k, a, b + Vector3.UP * dip if lift > 1 or k < 2 else Vector3(a.x, b.y, a.z), l, pole, give, lift - 1)  # if that fails, the foot goes straight under
	pose(upper[k], above, joint[k], a)
	pose(lower[k], below, middle, at)
	leg_turn = below
	return a + dir * n


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)  # limits the step after a long frame
	clock += dt
	lying = 0.0 if c.diving > 0 else lying + dt
	if diving and c.diving <= 0:
		sv -= 5.0  # landing squash
	diving = c.diving > 0
	grounded = c.seen().y <= 0
	down = 0.3 if diving or c.recover > 0 else down - dt  # down while the player cannot move, then gets up
	prone = clampf(down / 0.3, 0, 1)  # 1 while lying, easing to 0
	sw -= dt
	emote -= dt
	flick -= dt
	stun -= dt
	poise = move_toward(poise, float(c.poised and sw <= 0 and prone <= 0), 7 * dt)
	land = maxf(land - 3 * dt, 0)
	charge_now = c.charge
	wind = 1 - (1 - charge_now) * (1 - charge_now)  # the wind-up shows early in the charge
	wound = maxf(charge_now, wound - 2 * dt)
	holding = game.held and game.players[game.server] == c
	if held and not holding and game.ball.live:  # tossed or fed, not just put away
		flick = TOSS
		sv += 2.0
	held = holding

	var d: Vector3 = c.look - c.seen()
	if prone >= 1:
		d = Vector3(c.dive_dir.x, 0, c.dive_dir.y)
	elif holding or flick > 0:  # the server faces the net
		d = -c.seen()
	if Vector2(d.x, d.z).length() > 0.3:  # a ball straight overhead gives no direction
		face = lerp_angle(face, atan2(-d.x, -d.z), minf(10 * dt, 1))
	turn = 0.0
	ball_at = to_local(c.look)
	lv = wv.rotated(Vector3.UP, -face)
	tired = clampf(1 - c.stamina / 0.3, 0, 1)
	throb += dt * TAU * 1.6
	alarm(lerpf(0.08, 0.2, tired) * (0.5 - 0.5 * cos(throb)) if c.human and tired > 0 else 0.0)
	if tired <= 0:
		throb = 0.0
	var speed := Vector2(wv.x, wv.z).length() if grounded and prone == 0 else 0.0
	walking = speed > 0.5
	pace = clampf(speed / 5.0, 0, 1) * float(walking)
	fast = clampf((speed - 5.6) / 1.5, 0, 1)  # sprinting
	# a foot is down only while within `reach` of the hip: over half the cycle at a walk, a third at a run
	reach = (lerpf(0.16, 0.31, pace) + 0.05 * fast) * (1 - 0.2 * tired)
	ground = lerpf(0.55, 0.38, pace) - 0.05 * fast
	var length := 2 * reach / ground
	if walking:
		stride = fposmod(stride + speed * dt / length, 1.0)
	var along := Vector3(lv.x, 0, lv.z).normalized()
	var heading := atan2(-along.x, -along.z) if walking else 0.0
	if absf(heading) > 1.9:
		heading = wrapf(heading + PI, -PI, PI)  # backpedalling: the toes stay forward
	toe = lerpf(toe, heading, minf(8 * dt, 1))  # always turns by way of the front
	stand(dt)
	run(dt)
	if game.profiling:  # on the profile page it only breathes
		pose_for_picture()
	cheer()
	wind_up()
	sprawl()
	strike()
	reel()
	settle(dt)
	limbs(dt)
	if poise > 0.5 or snap and sw > 0:
		drawn.push_front([clock, to_global(hat[1])])
	while not drawn.is_empty() and clock - drawn[-1][0] > 0.28:
		drawn.pop_back()
	Ball.ribbon(swirl, drawn.map(func(p): return p[1]), Color(Ball.FLICK, 0.85), 0.07)


# Base pose: breathing, weight on the planted foot, arm swing, airborne limbs, and the sink around a jump.
func stand(dt: float) -> void:
	var breath := sin(clock * lerpf(2.5, 11, tired)) * lerpf(0.008, 0.03, tired)
	hips = Vector3(sin(clock * 1.1) * 0.03 * (1 - pace), HIP - 0.035 + breath - 0.05 * tired, 0)
	pitch = lv.z * (0.04 + 0.01 * fast) - 0.3 * tired + push.z * 0.014  # negative leans forward
	roll = -lv.x * 0.035 - push.x * 0.012 + sin(clock * 1.1) * 0.02 * (1 - pace)
	twist = toe * 0.25
	waist = toe * 0.75  # the hips square up to the direction of travel; the chest stays on the ball
	stretch = 1.0 + clampf(c.vy * 0.04, -0.2, 0.25) - 0.1 * c.crouch
	nod = -0.3 * tired - clampf(c.vy * 0.03, -0.2, 0.2)
	shake = 0.0
	var lean := leant("idle", "torso", clock) * (1 - pace)
	pitch += lean.x
	twist += lean.y
	roll += lean.z
	var look := leant("idle", "head", clock) * (1 - pace)
	nod += look.x
	shake += look.y
	# waiting: shifts its weight, bounces and looks around
	hips.y += absf(sin(clock * 2.2)) * 0.015 * (1 - pace)
	fidget -= dt if pace == 0 and grounded and charge_now == 0 and not holding and emote <= 0 else 0.0
	if fidget < 0:
		fidget = randf_range(4, 9)
		peek = 1.2
		sv += 1.8
	peek -= dt
	shake += sin(maxf(peek, 0) / 1.2 * TAU) * 0.7 * float(peek > 0)
	for i in 2:
		stance[i] = Vector3(0.4 * i - 0.2, 0, 0)
	loose = not grounded or prone >= 1
	top = hips.y + SHOULDER.y
	for i in 2:
		var side := i * 2 - 1
		fp[i] = Vector3(side * 0.2, ANKLE, 0)
		# the arm swings opposite its leg, the elbow folding as the hand comes forward
		var shoulder := Vector3(side * SHOULDER.x, top, 0)
		# hands hang by the hips, with a little of the clip's breathing
		hp[i] = Vector3(side * 0.5, top - 0.64, -0.04) + (swung("idle", i, clock) - swung("idle", i, 0)) * (1 - pace)
		hp[i] += Vector3(0, breath * 2 - 0.15 * tired, 0)
		hp[i] = hp[i].lerp(Vector3(side * 0.14, 0.42, -0.2), tired * (1 - pace))  # no stamina: hands on knees
		if not grounded:  # arms up on the rise, knees tucked at the top, limbs wide on the way down
			var rise := clampf(c.vy / 6.0, -1, 1)
			var tuck := 1 - absf(rise)
			var air := "jump" if rise > 0 else "fall"
			var when: float = clips.jump.length * (1 - rise) * 0.99 if rise > 0 else clock
			fp[i] = Vector3(side * SOCKET.x, hips.y, 0) + swung(air, 2 + i, when)
			hp[i] = shoulder + swung(air, i, when) + Vector3(0, 0.12 * tuck, 0)
		# loading a jump: sink, lean in, arms swept back
		hp[i] = hp[i].lerp(Vector3(side * 0.27, 0.5, 0.3), c.crouch)
		hp[i] += Vector3(0, -0.2, -0.12) * land
	hips.y -= 0.22 * c.crouch + 0.18 * land
	pitch -= 0.45 * c.crouch + 0.3 * land


# Walking and running: the hips bounce with each step, the shoulders twist against them and the arms pump.
func run(dt: float) -> void:
	var v := Vector3(wv.x, 0, wv.z)
	push = push.lerp(((v - before) / maxf(dt, 0.001)).limit_length(15).rotated(Vector3.UP, -face) * float(grounded and prone == 0), minf(10 * dt, 1))
	before = v
	go = move_toward(go, pace, 9 * dt)
	var beat := TAU * (stride - ground / 2)  # 0 when the left foot is under the body, PI for the right
	var over := cos(beat)
	var down_beat := cos(2 * beat)  # 1 as a foot bears the weight, -1 between steps
	bob = Vector3(-over * 0.025, -down_beat * (0.02 + 0.01 * fast) + 0.01, 0) * go
	sway = Vector3(-0.015 * down_beat, 0.18 * cos(TAU * stride), over * (0.035 + 0.06 * tired)) * go
	if pace <= 0:
		return
	# arm swing: strong going forward or back, less and wider going sideways
	var ahead := absf(lv.z) / maxf(Vector2(lv.x, lv.z).length(), 0.1)
	for i in 2:
		var side := i * 2 - 1
		var at := side * cos(TAU * (stride + 0.05))  # 1 when furthest forward
		var turned := (at * lerpf(0.6, 0.95, fast) - 0.1) * lerpf(0.6, 1.0, ahead) * (1 - 0.4 * tired)  # the upper arm
		var bent := turned + lerpf(0.4, 0.9, pace) + 0.2 * at  # the forearm, folding as it comes forward
		var out := 0.1 - 0.12 * maxf(at, 0) + 0.12 * (1 - ahead)
		var hand := Vector3(side * (SHOULDER.x + out), top - ARM * (cos(turned) + cos(bent)) - 0.05 * tired, -ARM * (sin(turned) + sin(bent)))
		hp[i] = hp[i].lerp(hand, minf(pace * 1.5, 1) * (1 - c.crouch))


# The profile page's character: standing still.
func pose_for_picture() -> void:
	hips = Vector3(0, HIP - 0.03 + sin(clock * 1.6) * 0.004, 0)
	pitch = 0.0
	roll = 0.0
	twist = 0.0
	waist = 0.0
	nod = 0.0
	shake = 0.0
	fidget = 6.0
	peek = 0.0
	for i in 2:
		hp[i] = Vector3((i * 2 - 1) * 0.52, top - 0.64, -0.03)


# Celebrations, and three slumps for a loss. The feet either both stay down or both leave the ground.
func cheer() -> void:
	if emote > 0 and charge_now == 0 and prone == 0 and not holding:
		var t := 1.6 - emote
		if happy:
			match variant:
				0:  # victory bounce: both fists up, knees tucked
					var hop := absf(sin(clock * 8)) * 0.35
					hips.y += hop
					pitch += 0.1
					loose = true
					for i in 2:
						fp[i] = Vector3(0.14 * (i * 2 - 1), ANKLE + hop * 1.5, 0.1)
						hp[i] = Vector3(0.33 * (i * 2 - 1), top + 0.45 + hop + 0.08 * sin(clock * 16 + i * PI), -0.05)
				1:  # fist pump
					pitch += 0.2
					twist = -0.3
					hips.y -= 0.07 * absf(cos(clock * 8))
					hp[1] = Vector3(0.28, top + 0.15 + 0.45 * absf(sin(clock * 8)), -0.2)
					hp[0] = Vector3(-0.27, top - 0.25, -0.15)
				2:  # one big jump with a full turn, arms flung wide
					var up := sin(minf(t / 0.8, 1) * PI) * 0.6
					turn = TAU * smoothstep(0, 0.8, t)
					hips.y += up
					loose = t < 0.8
					for i in 2:
						fp[i].y += up * 0.75
						hp[i] = Vector3(0.5 * (i * 2 - 1), top + 0.35 + up, 0)
				3:  # disco: one arm from the hip to the sky, the other on the hip
					var up := smoothstep(-0.5, 0.5, sin(clock * 7))
					hp[1] = Vector3(lerpf(-0.35, 0.55, up), lerpf(top - 0.5, top + 0.55, up), -0.25)
					hp[0] = Vector3(-0.42, top - 0.45, 0.05)
					hips.x += lerpf(-0.07, 0.07, up)
					roll += lerpf(0.12, -0.12, up)
					twist += lerpf(0.35, -0.25, up)
				4:  # waving overhead from side to side
					var sway := sin(clock * 5.5)
					hips.x += sway * 0.06
					roll -= sway * 0.16
					for i in 2:
						hp[i] = Vector3(0.28 * (i * 2 - 1) + sway * 0.35, top + 0.55, -0.05)
				5:  # floss: arms to one side, hips to the other
					var sway := clampf(sin(clock * 9) * 1.6, -1, 1)
					hips.x -= sway * 0.09
					roll += sway * 0.08
					for i in 2:
						hp[i] = Vector3(sway * 0.5 + 0.16 * (i * 2 - 1), top - 0.48, -0.34 if sin(clock * 4.5) > 0 else 0.3)
				6:  # star jumps
					var out := 0.5 - 0.5 * cos(clock * 9)
					var hop := absf(sin(clock * 9)) * 0.16
					hips.y += hop
					loose = true
					for i in 2:
						fp[i] = Vector3(lerpf(0.13, 0.36, out) * (i * 2 - 1), ANKLE + hop, 0)
						hp[i] = Vector3(lerpf(0.42, 0.3, out) * (i * 2 - 1), lerpf(top - 0.5, top + 0.58, out), -0.05)
				7:  # shadow boxing
					var jab := sin(clock * 11)
					hips.y -= 0.06
					pitch -= 0.12
					twist += jab * 0.35
					for i in 2:
						var far := maxf(jab * (i * 2 - 1), 0)
						hp[i] = Vector3(lerpf(0.24, 0.1, far) * (i * 2 - 1), top + lerpf(-0.05, 0.05, far), lerpf(-0.3, -0.75, far))
				8:  # a bow
					var low := smoothstep(0.35, 0.65, t) * (1 - smoothstep(1.15, 1.5, t))
					pitch -= 0.75 * low
					nod -= 0.3 * low
					hp[0] = Vector3(-0.6, top + lerpf(0.2, 0.1, low), 0.1)
					hp[1] = Vector3(lerpf(0.6, -0.05, low), top + lerpf(0.2, -0.45, low), lerpf(0.1, -0.35, low))
				9:  # windmill arms
					hips.y -= 0.03 * absf(sin(clock * 9))
					for i in 2:
						var a := clock * 9 + i * PI
						hp[i] = Vector3(0.42 * (i * 2 - 1), top + 0.6 * sin(a), -0.6 * cos(a))
					twist += 0.2 * sin(clock * 9)
		else:
			match variant:
				0:  # head down, arms hanging
					pitch -= 0.4
					hips.y -= 0.06
					nod = -0.5
					for i in 2:
						hp[i] = Vector3(0.18 * (i * 2 - 1), 0.4, -0.25 + 0.03 * sin(clock * 2 + i))
				1:  # hands on head, looking at the sky
					pitch += 0.2
					nod = 0.45
					for i in 2:
						hp[i] = Vector3(0.3 * (i * 2 - 1), top + 0.55, 0.0)
				2:  # squat, hands on the ground, shaking the head
					hips += Vector3(0, -0.28, 0.1)
					pitch -= 0.5
					nod = -0.3
					shake = sin(clock * 7) * 0.35
					for i in 2:
						hp[i] = Vector3(0.22 * (i * 2 - 1), 0.1, -0.38)
		var beat := leant("emote-yes" if happy else "emote-no", "head", t)  # nodding along, or shaking the head
		nod += beat.x
		shake += beat.y


# Holding the ball to serve, tossing it, or winding up a shot.
func wind_up() -> void:
	if holding or flick > 0:
		if holding:  # serve: a wide stance, the ball in one hand
			holder = 1 if ball_at.x > -0.1 else 0
			hp[holder] = ball_at - Vector3(0, 0.17, 0)
			for i in 2:
				stance[i].x = 0.2 * (i * 2 - 1)
			# waiting: weighing the ball, the other hand beside it
			hp[1 - holder] = hp[1 - holder].lerp(ball_at + Vector3(0.2 * (1 - 2 * holder), -0.1, 0.08), 0.7 * (1 - wind))
			# charging the toss: knees bend and the free arm swings back
			hips.y -= 0.05 + 0.16 * wind
			pitch -= 0.16 * wind
			twist += 0.2 * wind * (holder * 2 - 1)
			nod += 0.15 * wind
			hp[1 - holder] = hp[1 - holder].lerp(Vector3(0.34 * (1 - 2 * holder), 0.55, 0.3), wind)
		else:
			# the toss: legs drive up, the arm follows the ball, the head tips back to watch
			var u := 1 - flick / TOSS
			var up_now := sin(u * PI)  # onto the toes and back down
			var reach_up := 1 - (1 - u) * (1 - u)  # fast at first, easing out at the top
			hips.y += 0.09 * up_now
			stretch += 0.14 * (1 - u)
			pitch += 0.16 * up_now
			nod += 0.4 * (1 - u * 0.5)
			var side := holder * 2 - 1
			hp[holder] = Vector3(0.16 * side, lerpf(top - 0.1, top + 0.72, reach_up), lerpf(-0.5, -0.1, reach_up))
			hp[1 - holder] = Vector3(-0.4 * side, top - 0.2 + 0.1 * up_now, -0.18)
	elif poise > 0 and sw <= 0 and (charge_now == 0 or game.spiking):
		# flick stance: low and side-on, the hitting hand circling over the net, the other arm wide
		var on := smoothstep(0, 1, poise) * lerpf(0.8, 1, wind)
		var spin := clock * lerpf(13, 22, wind)
		twist += 0.45 * on
		roll += 0.16 * on
		pitch -= 0.12 * on
		hips += Vector3(0, -0.1 - 0.05 * wind, -0.06) * on
		stance[1].z -= 0.3 * on
		stance[0].z += 0.26 * on
		hp[1] = hp[1].lerp(Vector3(0.2, top - 0.05, -0.66) + Vector3(cos(spin), sin(spin), 0) * 0.17, on)
		hp[0] = hp[0].lerp(Vector3(-0.85, top + 0.3, 0.12), on)
	elif charge_now > 0 and game.spiking:
		# spike wind-up: hitting arm cocked behind the head, the other pointing at the ball
		twist += -0.75 * wind
		pitch += 0.25 * wind
		hips += Vector3(0, -0.07, 0.08) * wind
		stance[1].z += 0.22 * wind
		stance[0].z -= 0.16 * wind
		hp[1] = hp[1].lerp(Vector3(0.36, top + 0.4, 0.4), wind) + Vector3(sin(clock * 50), cos(clock * 41), 0) * (0.012 if charge_now >= 1 else 0.0)
		var sh := Vector3(-SHOULDER.x, top, 0)
		hp[0] = hp[0].lerp(sh + (ball_at - sh).normalized() * 0.38, 0.8 * wind)
		stretch -= 0.08 * wind
	elif charge_now > 0:
		# bump ready: low and wide, forearms together
		hips.y -= 0.1 + 0.08 * wind
		pitch -= 0.2
		for i in 2:
			stance[i].x = 0.22 * (i * 2 - 1)
			hp[i] = Vector3(0.07 * (i * 2 - 1), top - 0.14 - 0.08 * wind, -0.36)


# The dive and lying after it.
func sprawl() -> void:
	if prone <= 0:
		return
	twist *= 1 - prone
	waist *= 1 - prone
	nod = 0.5
	if diving:  # the leap: stretched out, tipping over to land on the belly
		var u := clampf(1 - c.diving / c.DIVE_TIME, 0, 1)
		var up := 0.5 * sin(PI * u)
		pitch = lerpf(-1.1, -1.6, u)
		hips = Vector3(0, lerpf(0.5, 0.2, u), 0)  # low enough at landing for the bounce to show
		bob.y += up  # not on the springs, which would lag
		stretch -= 0.12
		for i in 2:
			var side := i * 2 - 1
			hp[i] = Vector3(side * 0.2, hips.y + 0.3 - 0.35 * u, -1.05)
			fp[i] = Vector3(side * 0.13, hips.y + up + 0.05 + 0.3 * u, 0.65)
		return
	# on the ground: two bounces while it slides, legs kicking up behind
	var bounce := 0.24 * sin(PI * lying / 0.17) if lying < 0.17 else 0.07 * sin(PI * minf((lying - 0.17) / 0.11, 1))
	var kick := sin(PI * clampf(lying / 0.32, 0, 1))
	# getting up: push the chest off the ground, bring a knee under, stand
	var rise: float = smoothstep(0, 1, clampf(1 - c.recover / GET_UP, 0, 1))
	pitch = lerpf(pitch, lerpf(lerpf(-1.4, -1.2, smoothstep(0.15, 0.3, lying)), -0.7, rise), prone)
	hips = hips.lerp(Vector3(0, lerpf(0.3, 0.4, rise), 0.1 * rise), prone)
	hips.y -= 0.12 * sin(PI * prone)
	bob.y += bounce * prone
	for i in 2:
		var side := i * 2 - 1
		var out := Vector3(side * 0.3, 0.2 + bounce, -0.95)  # hands slap down in front, then move under the shoulders
		hp[i] = hp[i].lerp(out.lerp(Vector3(side * 0.34, 0.16, -0.6), rise), prone)
		fp[i] = Vector3(side * 0.14, hips.y + bounce + (0.5 - 0.14 * i) * kick, 0.62).lerp(Vector3(side * 0.2, ANKLE, -0.3 if i == 1 else 0.45), rise)
	if prone < 1:  # ends with a hand on the knee
		hp[1] = hp[1].lerp(Vector3(0.24, 0.5, -0.3), sin(PI * prone))


# The swing: the hand goes to the ball, then through it.
func strike() -> void:
	if sw > 0:
		var u := 1 - sw / SWING
		var at := to_local(hit)
		if smash:  # spike: hand to the ball, then down across the body
			twist = 0.5 if u < 0.3 else 0.9
			# bows only when standing
			pitch -= (0.2 * power if u < 0.3 else 0.3 + 0.4 * power) * (1 - prone)
			hips.y -= 0.1 * power * float(u >= 0.3) * (1 - prone)
			stretch += 0.12 * float(u < 0.3)
			stance[1].z = -0.2  # the back foot steps through
			hp[1] = at if u < 0.3 else Vector3(-0.24, 0.58 - 0.15 * power, -0.38)
			if snap and u >= 0.3 and prone <= 0:  # flick: the hand whips out wide
				twist = -0.5
				hp[1] = Vector3(0.62, top + 0.1, -0.3)
			if prone <= 0:  # when lying, the other arm keeps the dive's pose
				hp[0] = Vector3(-0.3, maxf(top - 0.28, 0.6), 0.15)  # no lower than the waist
		else:  # bump: the forearms meet the ball, then the legs lift it
			hips.y += -0.12 if u < 0.35 else 0.05
			pitch += -0.15 if u < 0.35 else 0.12
			for i in 2:
				hp[i] = (at if u < 0.35 else Vector3(0, top + 0.05, -0.42)) + Vector3(0.07 * (i * 2 - 1), -0.05, 0)


# Reeling from a hit: trunk thrown back, arms wide, head shaking.
func reel() -> void:
	if stun <= 0 or prone > 0:  # not while lying or getting up
		return
	var u := minf(stun / 0.6, 1.0)  # held, then eased out over the last 0.6 s
	if grounded:  # the body rocks only when on its feet
		pitch += knock.z * 0.4 * u
		roll -= knock.x * 0.4 * u
		hips += knock * 0.18 * u
	shake = sin(clock * 34) * 0.5 * u
	nod = 0.35 * u
	for i in 2:
		hp[i] = hp[i].lerp(Vector3((i * 2 - 1) * 0.62, top + 0.2, 0.05) + knock * 0.2, u)


# Eases the pose on springs, then sets the bones.
func settle(dt: float) -> void:
	if grounded and last_vy < 0:
		sv += last_vy * 0.6  # landing squash, harder from higher
		land = clampf(-last_vy / 9.0, 0.2, 1)
	elif c.vy > 0 and last_vy <= 0:
		sv += 2.0  # take-off stretch
	last_vy = c.vy
	sv += ((stretch - s) * 200 - sv * 12) * dt
	s = clampf(s + sv * dt, 0.6, 1.4)
	var tall := s * (1 - 0.02 * cos(2 * TAU * (stride - ground / 2)) * go)
	scale = Vector3(1 / sqrt(tall), tall, 1 / sqrt(tall))
	rotation.y = face + turn

	# hips lead, the lean follows, the head follows last
	hip = damp(2, hip, hips, 30, dt)
	var lowest := lerpf(0.31, 0.15, prone)
	hip.y = maxf(hip.y, lowest)  # no lower than the legs can fold
	rot = damp(3, rot, Vector3(pitch if prone > 0 else clampf(pitch, -0.75, 0.5), twist, roll), 18, dt)  # limits stacked leans
	rig.rotation = rot + sway
	if prone <= 0:
		rig.rotation.x = maxf(rig.rotation.x, lerpf(minf(rot.x, -0.75), -0.75, go))
	# keeps the body's lowest corner above the ground
	var over := rig.basis.transposed() * Vector3.UP
	lowest = maxf(lowest, lerpf(0.09, -0.02, prone) + 0.28 * (absf(over.x) + absf(over.z)) + 0.32 * absf(over.y) - 0.19 * over.y)
	hip.y = maxf(hip.y, lowest)
	bob.y = maxf(bob.y, lowest - hip.y)
	rig.position = hip + bob
	pelvis.rotation.y = waist - rig.rotation.y - 0.3 * sway.y  # the hips wind the other way
	# the head stays mostly level and turns to the ball
	var l := ball_at - Vector3(0, 1.3, 0)
	var up := clampf(atan2(l.y, Vector2(l.x, l.z).length()), -0.5, 0.8) * 0.6
	hrot = damp(4, hrot, Vector3(up + nod - pitch * lerpf(0.7, 0.9, prone), (clampf(atan2(-l.x, -l.z), -1.2, 1.2) - twist + shake) * (1 - prone), -roll), 12, dt)  # no head turn while lying
	head.rotation = hrot - Vector3(sway.x * 0.4 + 0.03 * sin(2 * TAU * (stride - ground / 2)) * go, sway.y * 0.9, sway.z * 1.3)  # counters the trunk's sway
	if prone > 0:  # keeps the chin and face above the ground
		var chin := INF
		for corner in 8:
			chin = minf(chin, (rig.transform * head.transform * (HEAD_BOX.position + HEAD_BOX.size * Vector3(corner & 1, corner >> 1 & 1, corner >> 2))).y)
		rig.position.y += maxf(-0.1 - chin, 0)
	sk.set_bone_global_pose(riders[2][0], unfit * rig.transform * pelvis.transform * Transform3D(Basis.from_scale(Vector3(1, 1, DEPTH)), CENTRED) * riders[2][2])  # first: the others hang from it
	sk.set_bone_global_pose(riders[0][0], unfit * rig.transform * Transform3D(Basis.from_scale(Vector3(1, TRUNK, DEPTH)), CENTRED) * riders[0][2])
	sk.set_bone_global_pose(riders[1][0], unfit * rig.transform * head.transform * riders[1][2])


# Hands ease to their targets; feet stay planted while the body passes over, then step.
func limbs(dt: float) -> void:
	free = move_toward(free, float(loose), 8 * dt)
	var body := Vector3(c.seen().x, 0, c.seen().z)
	var way := Vector3(wv.x, 0, wv.z).normalized()
	var legs := rig.transform * pelvis.transform  # hip joints and knees turn with the pelvis
	flat = move_toward(flat, 1.0 if grounded and prone <= 0 and (free <= 0 or emote > 0) else 0.0, 12 * dt)
	var standing := flat >= 0.99 and not walking
	for i in 2:
		var side := i * 2 - 1
		hat[i] = damp(i, hat[i], hp[i], 45 if sw > 0 else 26, dt, 0.95 if sw > 0 else 0.6)  # a swing goes straight to the ball
		limb(i, rig.transform * (SHOULDER * Vector3(side, 1, 1)), hat[i] + bob, ARM, Vector3.ZERO, STRETCH if sw > 0 or c.diving > 0 else 1.25)
		var home: Vector3 = body + Basis(Vector3.UP, face + toe * 0.75) * stance[i]
		if prone >= 1 or plant[i].distance_to(home) > 1.2:  # lying, moved, or just landed
			plant[i] = home
			step[i] = 1.0
		var ph := fposmod(stride + 0.5 * i, 1.0)
		var want := home + way * reach * float(walking)  # where a step lands: as far ahead as it will trail before lifting
		var off := plant[i].distance_to(home)
		var lifted: bool = rush[i] or walking and ph >= ground
		var roll_to := 0.0  # heel strike, flat, then toe push-off
		if rush[i]:
			step[i] = minf(step[i] + dt / 0.14, 1)
			plant[i] = body + from[i].lerp(want - body, smoothstep(0, 1, step[i]))
			rush[i] = step[i] < 1
		elif walking and ph >= ground:  # the swing
			if step[i] >= 1:
				from[i] = plant[i] - body
				turned_from[i] = sole[i]
			step[i] = (ph - ground) / (1 - ground)
			plant[i] = body + from[i].lerp(want - body, smoothstep(0, 1, step[i]))
			roll_to = lerpf(-0.85 - 0.2 * sin(PI * minf(step[i] / 0.6, 1)), 0.4, smoothstep(0.35, 0.9, step[i]))
		else:
			step[i] = 1.0
			if walking:
				roll_to = 0.4 * (1 - smoothstep(0.0, 0.14, ph / ground)) - 0.85 * smoothstep(0.72, 1.0, ph / ground)
			# out of place: step at once if far, else one foot at a time
			if off > (reach + 0.15 if walking else 0.3) or (not walking and off > 0.08 and not rush[1 - i]):
				rush[i] = true
				from[i] = plant[i] - body
				turned_from[i] = sole[i]
				step[i] = 0.0
		var arc := sin(PI * pow(step[i], 0.8))
		high[i] = lerpf(high[i], arc * (lerpf(0.06, 0.12, pace) + 0.03 * fast - 0.04 * tired * pace), minf(40 * dt, 1))
		var on_ground := to_local(plant[i] + Vector3.UP * (ANKLE + high[i]))
		if free <= 0:
			fat[i] = on_ground
		else:
			fat[i] = fat[i].lerp(fp[i], minf(25 * dt, 1))
			fat[i].y = maxf(fat[i].y, ANKLE - c.seen().y)  # stays above the ground
			if loose:  # lands where it is
				plant[i] = to_global(fat[i]) * Vector3(1, 0, 1)
				step[i] = 1.0
		var f := smoothstep(0, 1, free)
		var socket := legs * (SOCKET * Vector3(side, 1, 1))
		var foot := on_ground.lerp(fat[i], f)
		# standing, the leg's hidden top moves over the foot
		socket += ((foot - socket) * Vector3(1, 0, 1)).limit_length(0.16) * flat * (1 - go)
		var ahead := legs.basis * Basis(Vector3.UP, toe_out[i]) * Vector3(side * 0.2, 0.2, -1)
		var facing := atan2(-ahead.x, -ahead.z) + rotation.y
		if flat < 0.99 or free > 0:
			sole[i] = facing
		elif lifted:  # a shoe turns only during its step
			sole[i] = lerp_angle(turned_from[i], facing, smoothstep(0.1, 0.9, step[i]))
		elif standing and absf(angle_difference(sole[i], facing)) > 0.5 and not rush[1 - i]:
			rush[i] = true
			from[i] = plant[i] - body
			turned_from[i] = sole[i]
			step[i] = 0.0
		var level := Basis(Vector3.UP, sole[i] - rotation.y)
		var fore := level * Vector3.FORWARD
		# the end of the shoe that is down stays put
		tip[i] = move_toward(tip[i], roll_to * pace * fore.dot(way.rotated(Vector3.UP, -rotation.y)), 25 * dt)
		var shod := level * Basis(Vector3.RIGHT, tip[i])
		var end := 0.25 if tip[i] < 0 else -0.262  # its toe or heel
		var under := foot + fore * end * (1 - cos(tip[i])) + Vector3.UP * absf(end * sin(tip[i]))
		var ankle := under + shod * Vector3.UP * 0.12
		var to := socket + (ankle - socket) * 2 * LEG / (2 * LEG - 0.1)  # the leg runs through the ankle into the shoe
		var at := limb(2 + i, socket, foot.lerp(to, flat), LEG, ahead.normalized().lerp(fore, flat), lerpf(1.25, 1.7, flat), 6 if flat < 0.99 else 0)
		pose(shoe[i], Basis(leg_turn.get_rotation_quaternion().slerp(shod.get_rotation_quaternion(), flat)), joint[2 + i] + Vector3.DOWN * 2 * LEG, at.lerp(under, flat))
		toe_out[i] = (toe - side * 0.3 * (1 - pace)) * (1 - f)  # standing, the toes turn out
