# Makes the clothes, hair and face pieces, one mesh per piece, by name.
# blender --background --python tools/wardrobe.py -- <assets/kenney/mini-characters> <assets/characters/wardrobe.glb>
# figure.gd (WEAR) picks pieces by name and colours them by paint, stored in the second UV's u.
# Model space: x to the character's left, y back, z up; the head is 0.34..0.66 high and 0.158 to a side.
import bpy, bmesh, sys, os, math
from mathutils import Vector
from collections import Counter

SKIN, HAIR, TOP, BOTTOMS, BEARD, HAT, HAT2, TOP2, TOP3, BELT, FRAME, LENS, BUCKLE, EYE, DARK, WHITE, RED, METAL, SHADE, BROW = 1, 2, 3, 4, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 6
EXTRA = 30  # extra n is painted EXTRA + 2n, its trim the next one


def fused(a, b, bevel=0.0):  # mesh a with all that mesh b adds, as one bevelled shell
	obs = [bpy.data.objects.new("fuse", m) for m in (a, b) if m]
	for o in obs:
		bpy.context.scene.collection.objects.link(o)
	if b:
		mod = obs[0].modifiers.new("one", 'BOOLEAN')
		mod.operation, mod.solver, mod.use_self, mod.object = 'UNION', 'EXACT', True, obs[1]
	if bevel:
		mod = obs[0].modifiers.new("bevel", 'BEVEL')
		mod.width, mod.segments, mod.limit_method, mod.angle_limit = bevel, 4 if bevel >= 0.03 else 3 if bevel >= 0.015 else 2, 'ANGLE', 0.8
	out = bpy.data.meshes.new_from_object(obs[0].evaluated_get(bpy.context.evaluated_depsgraph_get()), preserve_all_data_layers=True, depsgraph=bpy.context.evaluated_depsgraph_get())
	obs[0].modifiers.clear()
	bm = bmesh.new()
	bm.from_mesh(out)
	for e in bm.edges:  # keep creases where two parts meet
		e.smooth = not (len(e.link_faces) == 2 and e.calc_face_angle() > 1.0)
	for f in bm.faces:
		f.smooth = True
	bm.to_mesh(out)
	bm.free()
	obs[0].data = out
	obs[0].modifiers.new("normals", 'WEIGHTED_NORMAL').keep_sharp = True
	out = bpy.data.meshes.new_from_object(obs[0].evaluated_get(bpy.context.evaluated_depsgraph_get()), preserve_all_data_layers=True, depsgraph=bpy.context.evaluated_depsgraph_get())
	for o in obs:
		bpy.data.objects.remove(o)
	return out


ROUND = 1.45  # corner rounding factor
# Shapes: (kind, *numbers). A piece is a list of (paint, shape).
def box(x0, x1, y0, y1, z0, z1):
	return ("z", [(z, (x1 - x0) / 2, (y1 - y0) / 2, (x0 + x1) / 2, (y0 + y1) / 2) for z in (z0, z1)])


def stack(*sections):  # sections as (height, half width) or (height, half x, half y, centre x, centre y)
	return ("z", [(s[0], s[1], s[1], 0, 0.002) if len(s) == 2 else s for s in sections])


def soft(x0, x1, y0, y1, z0, z1, r=0.044, taper=0.0):  # a box with rounded upright corners and top edges, wider at the top by taper
	return ("soft", x0, x1, y0, y1, z0, z1, r, taper)


def ring(z0, z1, half):
	return stack((z0, half), (z1, half))


def round_(cx, cz, rx, rz, n=16, start=0.0, turn=math.tau):  # points of an oval, or part of one
	k = n if turn >= math.tau else n + 1
	return [(cx + rx * math.cos(start + turn * i / n), cz + rz * math.sin(start + turn * i / n)) for i in range(k)]


def stroke(points, thick):  # an outline round a line through points
	out, back = [], []
	for i, p in enumerate(points):
		a, b = points[max(i - 1, 0)], points[min(i + 1, len(points) - 1)]
		l = math.hypot(b[0] - a[0], b[1] - a[1]) or 1
		nx, nz = -(b[1] - a[1]) / l * thick / 2, (b[0] - a[0]) / l * thick / 2
		out.append((p[0] + nx, p[1] + nz))
		back.append((p[0] - nx, p[1] - nz))
	return out + back[::-1]


def flat(points, y0, y1):  # an outline (x, z) given depth from y0 (front) to y1
	return ("flat", points, y0, y1)


FACE = -0.1605  # just in front of the face
def drawn(points, layer=0):  # on the face
	return flat(points, FACE - 0.0015 * layer, -0.15)


def chest(points, out=0.008):  # on the front of a top
	return flat(points, -0.08 - out, -0.06)


def back(points, out=0.008):
	return flat(points, 0.12, 0.138 + out)


ARM_Y, ARM_Z = 0.017, 0.288  # the arms' axis
def arm(s, x0, x1, grow=0.0, grow1=None):  # a box round an arm, larger by grow
	return ("x", [(s * x, 0.054 + g, 0.049 + g, ARM_Y, ARM_Z) for x, g in ((x0, grow), (x1, grow if grow1 is None else grow1))])


def cuff(s, x0=0.276, x1=0.306):  # the end of a long sleeve
	return arm(s, x0, x1, 0.0115)


def sides(make, bevel):  # both arms
	return [("arm-left", bevel, make(1)), ("arm-right", bevel, make(-1))]


SLEEVE_END = sides(lambda s: [(TOP2, arm(s, 0.222, 0.249, 0.0155))], 0.008)  # the band of a short sleeve

def both(make):  # left and right
	return [make(1), make(-1)]


def mirror(points):
	return [(-x, z) for x, z in points[::-1]]


def curls(places, r):
	return [(HAIR, ("ball", p, (r, r, r))) for p in places]


HEM = (TOP, box(-0.1295, 0.1295, -0.0845, 0.1425, 0.171, 0.2))
# follows the skull
CROP = [(HAIR, soft(-0.171, 0.171, -0.169, 0.173, 0.585, 0.672)), (HAIR, soft(-0.169, 0.169, 0.03, 0.171, 0.44, 0.65, 0.03))] + [(HAIR, box(min(s * 0.14, s * 0.1675), max(s * 0.14, s * 0.1675), -0.075, 0.1, 0.5, 0.63)) for s in (1, -1)]
SHIRT_V = [(-0.062, 0.343), (0.062, 0.343), (0, 0.225)]
LAPELS = [(SHADE, chest([(s * 0.062, 0.343), (s * 0.092, 0.343), (s * 0.088, 0.285), (s * 0.006, 0.212), (s * 0.0, 0.225)], 0.014)) for s in (1, -1)]
COLLAR = [(TOP2, chest([(s * 0.012, 0.343), (s * 0.075, 0.343), (s * 0.06, 0.305), (s * 0.028, 0.318)], 0.014)) for s in (1, -1)]
TIE = [(TOP3, chest([(-0.015, 0.343), (0.015, 0.343), (0.01, 0.318), (-0.01, 0.318)], 0.017)), (TOP3, chest([(-0.01, 0.32), (0.01, 0.32), (0.021, 0.24), (0, 0.218), (-0.021, 0.24)], 0.013))]
button = lambda z, paint=SHADE, x=0.0: (paint, chest(round_(x, z, 0.0075, 0.0075, 8), 0.013))
EYES = 0.0725, 0.487  # eye position: out and up
eye = lambda s, rx=0.02, rz=0.024: round_(s * EYES[0], EYES[1], rx, rz)
arch = lambda s, up=1: stroke(round_(s * EYES[0], EYES[1] - 0.008 * up, 0.025, 0.02 * up, 10, 0, math.pi), 0.011)
star = lambda cx, cz, r: [(cx + math.sin(i * math.pi / 5) * r * (1 if i % 2 == 0 else 0.45), cz + math.cos(i * math.pi / 5) * r * (1 if i % 2 == 0 else 0.45)) for i in range(10)]
temples = [(FRAME, ("path", [(s * 0.1, -0.168, 0.488), (s * 0.138, -0.166, 0.488), (s * 0.166, -0.13, 0.488), (s * 0.174, -0.06, 0.488), (s * 0.176, 0.02, 0.488)], 0.007, 0.009)) for s in (1, -1)]
bridge = (FRAME, box(-0.05, 0.05, -0.172, -0.158, 0.484, 0.492))


def specs(frame, lens):  # frame and lens outlines round each eye
	return [bridge] + temples + [(FRAME, flat(frame(s), -0.176, -0.156)) for s in (1, -1)] + [(LENS, flat(lens(s), -0.179, -0.17)) for s in (1, -1)]


def skirt(top, hem, z, slant):  # cloth hung from the hips, following both legs a little
	return ("skirt", top, hem, z, slant)


def extra(n):
	return EXTRA + 2 * n, EXTRA + 2 * n + 1


# name: (bone, bevel, [(paint, shape)]), or a list of them. Bevel None: shapes stay separate.
P = {
	# headwear
	"cap": ("head", 0.018, [(HAT, stack((0.575, 0.175), (0.64, 0.172), (0.69, 0.145), (0.705, 0.1))), (HAT2, ("z", [(0.572, 0.125, 0.09, 0, -0.225), (0.59, 0.12, 0.085, 0, -0.22)])), (HAT2, box(-0.018, 0.018, -0.016, 0.02, 0.69, 0.714))]),
	"cap-back": ("head", 0.018, [(HAT, stack((0.575, 0.175), (0.64, 0.172), (0.69, 0.145), (0.705, 0.1))), (HAT2, ("z", [(0.572, 0.125, 0.09, 0, 0.225), (0.59, 0.12, 0.085, 0, 0.22)])), (HAT2, box(-0.018, 0.018, -0.016, 0.02, 0.69, 0.714))]),
	"beanie": ("head", 0.018, [(HAT, stack((0.58, 0.17), (0.66, 0.168), (0.705, 0.115))), (HAT2, ring(0.562, 0.606, 0.177))]),
	"pompom": ("head", 0.018, [(HAT, stack((0.58, 0.17), (0.66, 0.168), (0.705, 0.115))), (HAT2, ring(0.562, 0.606, 0.177)), (HAT2, ("ball", (0, 0.002, 0.73), (0.045, 0.045, 0.045)))]),
	"headband": ("head", 0.01, [(HAT, ring(0.578, 0.618, 0.1765))]),
	"visor": ("head", 0.01, [(HAT, ring(0.58, 0.617, 0.1765)), (HAT2, ("z", [(0.578, 0.125, 0.09, 0, -0.225), (0.594, 0.12, 0.085, 0, -0.22)]))]),
	"bucket": ("head", 0.013, [(HAT, stack((0.562, 0.203), (0.574, 0.2), (0.605, 0.172), (0.685, 0.162), (0.698, 0.14))), (HAT2, ring(0.604, 0.624, 0.1755))]),
	"bandana": ("head", 0.014, [(HAT, stack((0.565, 0.1735), (0.655, 0.171), (0.685, 0.14))), (HAT2, box(-0.03, 0.03, 0.165, 0.2, 0.572, 0.6)), (HAT2, flat([(-0.055, 0.5), (-0.02, 0.49), (0.0, 0.585), (0.02, 0.51), (0.05, 0.52), (0.015, 0.59), (-0.015, 0.59)], 0.174, 0.186))]),
	"tophat": ("head", 0.01, [(HAT, ring(0.602, 0.62, 0.21)), (HAT, stack((0.615, 0.132), (0.8, 0.138))), (HAT2, ring(0.619, 0.652, 0.1385))]),
	"cowboy": ("head", 0.012, [(HAT, ("z", [(0.6, 0.2, 0.225, 0, 0.002), (0.616, 0.2, 0.225, 0, 0.002)])), (HAT, box(0.185, 0.225, -0.17, 0.17, 0.604, 0.64)), (HAT, box(-0.225, -0.185, -0.17, 0.17, 0.604, 0.64)), (HAT, ("z", [(0.61, 0.135, 0.15, 0, 0.002), (0.73, 0.105, 0.135, 0, 0.002), (0.755, 0.06, 0.12, 0, 0.002)])), (HAT2, ("z", [(0.615, 0.139, 0.154, 0, 0.002), (0.64, 0.134, 0.152, 0, 0.002)]))]),
	"crown": ("head", 0.006, [(HAT, ring(0.6, 0.645, 0.177))] + [(HAT, ("z", [(0.64, 0.034 if a == 0 else 0.012, 0.012 if a == 0 else 0.034, x, y), (0.71, 0.004, 0.004, x, y)])) for x, y, a in [(-0.12, -0.163, 0), (0, -0.163, 0), (0.12, -0.163, 0), (-0.12, 0.167, 0), (0, 0.167, 0), (0.12, 0.167, 0), (0.165, 0, 1), (-0.165, 0, 1)]] + [(HAT2, flat(round_(x, 0.622, 0.013, 0.013, 8), -0.182, -0.16)) for x in (-0.09, 0, 0.09)]),
	# eyewear
	"glasses": ("head", None, [bridge] + temples + [(FRAME, ("hoop", (s * EYES[0], EYES[1]), 0.047, 0.036, -0.176, -0.16)) for s in (1, -1)]),
	"sunglasses": ("head", 0.004, specs(lambda s: eye(s, 0.048, 0.044), lambda s: eye(s, 0.039, 0.035))),
	"square": ("head", 0.004, specs(lambda s: [(s * EYES[0] + x, z) for x, z in ((-0.05, 0.455), (0.05, 0.455), (0.05, 0.522), (-0.05, 0.522))], lambda s: [(s * EYES[0] + x, z) for x, z in ((-0.042, 0.463), (0.042, 0.463), (0.042, 0.514), (-0.042, 0.514))])),
	"sport": ("head", 0.007, [(FRAME, box(-0.145, 0.145, -0.177, -0.155, 0.496, 0.516)), (LENS, box(-0.14, 0.14, -0.18, -0.155, 0.46, 0.502))] + temples),
	"stars": ("head", None, specs(lambda s: star(s * EYES[0], EYES[1], 0.062), lambda s: star(s * EYES[0], EYES[1], 0.045))),
	"goggles": ("head", 0.012, [(FRAME, box(-0.145, 0.145, -0.195, -0.15, 0.445, 0.53)), (LENS, box(-0.125, 0.125, -0.203, -0.18, 0.46, 0.515)), (FRAME, ("path", [(-0.13, -0.17, 0.488), (-0.176, -0.12, 0.488), (-0.178, 0.14, 0.488), (-0.14, 0.18, 0.488), (0.14, 0.18, 0.488), (0.178, 0.14, 0.488), (0.176, -0.12, 0.488), (0.13, -0.17, 0.488)], 0.01, 0.028))]),
	"patch": ("head", None, [(FRAME, flat(round_(-EYES[0], EYES[1], 0.042, 0.042, 12), -0.172, -0.155)), (FRAME, ("path", [(-EYES[0], -0.168, 0.492), (-0.135, -0.166, 0.47), (-0.172, -0.13, 0.458), (-0.178, 0.0, 0.48), (-0.178, 0.14, 0.515), (-0.14, 0.18, 0.53), (0.14, 0.18, 0.58), (0.178, 0.14, 0.59), (0.178, -0.12, 0.575), (0.14, -0.177, 0.56), (0.06, -0.174, 0.535), (-EYES[0], -0.168, 0.492)], 0.008, 0.014))]),
	# facial hair
	"moustache": ("head", 0.008, [(BEARD, flat([(-0.052, 0.424), (-0.044, 0.452), (0, 0.462), (0.044, 0.452), (0.052, 0.424), (0.03, 0.436), (0, 0.441), (-0.03, 0.436)], -0.178, -0.15))]),
	"handlebar": ("head", 0.003, [(BEARD, flat([(0, 0.443), (-0.05, 0.434), (-0.078, 0.445), (-0.086, 0.472), (-0.097, 0.468), (-0.093, 0.432), (-0.07, 0.417), (-0.03, 0.426), (0, 0.436), (0.03, 0.426), (0.07, 0.417), (0.093, 0.432), (0.097, 0.468), (0.086, 0.472), (0.078, 0.445), (0.05, 0.434)][::-1], -0.176, -0.15)), (BEARD, flat([(-0.045, 0.432), (0, 0.44), (0.045, 0.432), (0.03, 0.457), (0, 0.46), (-0.03, 0.457)], -0.178, -0.15))]),
	"chin": ("head", 0.012, [(BEARD, ("z", [(0.318, 0.026, 0.02, 0, -0.158), (0.352, 0.04, 0.028, 0, -0.152), (0.392, 0.036, 0.024, 0, -0.15)]))]),
	"soul": ("head", 0.004, [(BEARD, flat([(-0.013, 0.396), (0.013, 0.396), (0.006, 0.366), (-0.006, 0.366)], -0.172, -0.15))]),
	"goatee": ("head", 0.004, [(BEARD, flat([(s * x, z) for x, z in ((0.066, 0.44), (0.045, 0.458), (0, 0.464), (0, 0.447), (0.05, 0.436))], -0.174, -0.15)) for s in (1, -1)] + [(BEARD, box(min(s * 0.066, s * 0.049), max(s * 0.066, s * 0.049), -0.174, -0.15, 0.36, 0.446)) for s in (1, -1)] + [(BEARD, ("z", [(0.33, 0.045, 0.024, 0, -0.152), (0.35, 0.062, 0.026, 0, -0.15), (0.39, 0.062, 0.022, 0, -0.15)]))]),
	"sideburns": ("head", 0.006, [(BEARD, box(min(s * 0.14, s * 0.1685), max(s * 0.14, s * 0.1685), -0.095, -0.03, 0.405, 0.53)) for s in (1, -1)]),
	"chops": ("head", 0.01, [(BEARD, ("z", [(0.36, 0.02, 0.05, s * 0.146, -0.1), (0.4, 0.02, 0.055, s * 0.154, -0.1), (0.45, 0.018, 0.05, s * 0.155, -0.085), (0.53, 0.015, 0.032, s * 0.155, -0.065)])) for s in (1, -1)]),
	"strap": ("head", 0.012, [(BEARD, ("z", [(0.332, 0.12, 0.02, 0, -0.14), (0.372, 0.15, 0.02, 0, -0.15)]))] + [(BEARD, box(min(s * 0.13, s * 0.162), max(s * 0.13, s * 0.162), -0.155, -0.04, 0.348, 0.385)) for s in (1, -1)] + [(BEARD, box(min(s * 0.14, s * 0.1685), max(s * 0.14, s * 0.1685), -0.09, -0.04, 0.37, 0.53)) for s in (1, -1)]),
	"long-beard": ("head", 0.02, [(BEARD, ("z", [(0.2, 0.03, 0.022, 0, -0.165), (0.27, 0.085, 0.035, 0, -0.165), (0.35, 0.14, 0.045, 0, -0.145), (0.4, 0.162, 0.03, 0, -0.145)]))] + [(BEARD, box(min(s * 0.13, s * 0.169), max(s * 0.13, s * 0.169), -0.165, -0.03, 0.37, 0.47)) for s in (1, -1)]),
	# hair
	"spiky": ("head", 0.0, CROP + [(HAIR, ("z", [(0.65, 0.05, 0.05, x, y), (0.75 + 0.02 * ((i * 7) % 3), 0.006, 0.006, x * 1.25, y * 1.1 - 0.02)])) for i, (x, y) in enumerate((x, y) for y in (-0.11, 0.0, 0.11) for x in (-0.11, 0.0, 0.11))] + [(HAIR, ("z", [(0.56, 0.006, 0.006, x * 1.05, -0.182), (0.63, 0.04, 0.02, x, -0.155)])) for x in (-0.12, -0.04, 0.04, 0.12)]),
	"quiff": ("head", 0.0, CROP + [(HAIR, soft(-0.15, 0.15, -0.187, -0.05, 0.6, 0.752, 0.045, 0.012)), (HAIR, soft(-0.146, 0.146, -0.1, 0.13, 0.63, 0.712, 0.04))]),
	"mohawk": ("head", 0.012, [(HAIR, ("x", [(-0.034, 0.165, 0.05, 0.002, 0.66), (0.034, 0.165, 0.05, 0.002, 0.66)])), (HAIR, box(-0.034, 0.034, 0.12, 0.2, 0.44, 0.68))] + [(HAIR, ("z", [(0.68, 0.03, 0.045, 0, y), (0.79 - abs(y) * 0.25, 0.018, 0.02, 0, y * 1.2 + 0.01)])) for y in (-0.13, -0.045, 0.04, 0.125)] + [(HAIR, ("x", [(-0.026, 0.03, 0.05, 0.2, z), (0.026, 0.03, 0.05, 0.2, z)])) for z in (0.62, 0.51)]),
	"balding": ("head", 0.012, [(HAIR, box(-0.17, 0.17, 0.05, 0.173, 0.43, 0.575))] + [(HAIR, box(min(s * 0.14, s * 0.172), max(s * 0.14, s * 0.172), -0.055, 0.12, 0.5, 0.58)) for s in (1, -1)]),
	"combover": ("head", 0.012, [(HAIR, box(-0.17, 0.17, 0.05, 0.173, 0.43, 0.575))] + [(HAIR, box(min(s * 0.14, s * 0.172), max(s * 0.14, s * 0.172), -0.055, 0.12, 0.5, 0.58)) for s in (1, -1)] + [(HAIR, ("x", [(-0.171, 0.014, 0.03, y, 0.6), (-0.13, 0.014, 0.008, y - 0.01, 0.666), (0.1, 0.012, 0.007, y - 0.02, 0.666)])) for y in (-0.08, -0.03, 0.02, 0.07)]),
	"afro": ("head", 0.0, [(HAIR, soft(-0.215, 0.215, -0.2, 0.225, 0.59, 0.85, 0.11, 0.02)), (HAIR, soft(-0.212, 0.212, 0.0, 0.228, 0.45, 0.72, 0.07, 0.01))]),
	"flattop": ("head", 0.0, CROP + [(HAIR, soft(-0.166, 0.166, -0.165, 0.168, 0.6, 0.765, 0.02, 0.004))]),
	"sidepart": ("head", 0.0, CROP + [(HAIR, soft(-0.055, 0.166, -0.188, 0.14, 0.572, 0.712, 0.045, 0.006))]),
	"braids": ("head", 0.0, CROP + [(HAIR, soft(-0.168, 0.168, -0.178, -0.05, 0.565, 0.66, 0.03))] + [(HAIR, ("ball", (s * (0.19 + 0.004 * i), 0.055 - 0.012 * i, 0.5 - 0.052 * i), (0.034 - 0.003 * i, 0.034 - 0.003 * i, 0.036))) for s in (1, -1) for i in range(5)]),
	"bob": ("head", 0.0, [(HAIR, soft(-0.178, 0.178, -0.18, 0.18, 0.56, 0.68)), (HAIR, soft(-0.183, 0.183, 0.02, 0.188, 0.365, 0.65, 0.03))] + [(HAIR, ("z", [(0.365, 0.026, 0.11, s * 0.176, 0.02), (0.6, 0.02, 0.12, s * 0.165, 0.02)])) for s in (1, -1)]),
	"topknot": ("head", 0.0, [(HAIR, soft(-0.17, 0.17, -0.168, 0.172, 0.6, 0.674)), (HAIR, ("ball", (0, 0.06, 0.715), (0.062, 0.062, 0.055))), (HAIR, ("z", [(0.66, 0.035, 0.035, 0, 0.06), (0.69, 0.03, 0.03, 0, 0.06)]))]),
	"curly": ("head", 0.0, CROP + curls([(x, y, 0.675 + 0.012 * ((i * 5) % 3)) for i, (x, y) in enumerate((x, y) for x in (-0.125, -0.042, 0.042, 0.125) for y in (-0.125, -0.042, 0.042, 0.125))], 0.056) + curls([(x, -0.15, 0.61 + 0.01 * (i % 2)) for i, x in enumerate((-0.13, -0.065, 0, 0.065, 0.13))], 0.042) + curls([(s * 0.155, y, z) for s in (1, -1) for y, z in ((0.0, 0.6), (0.08, 0.6), (0.1, 0.52))] + [(x, 0.155, z) for x in (-0.11, 0, 0.11) for z in (0.6, 0.51)], 0.05)),
	"mullet": ("head", 0.0, CROP + [(HAIR, soft(-0.15, 0.15, -0.186, -0.05, 0.562, 0.662, 0.03)), (HAIR, ("z", [(0.29, 0.11, 0.022, 0, 0.185), (0.37, 0.15, 0.035, 0, 0.165), (0.5, 0.168, 0.05, 0, 0.125)]))]),
	# tops: laid over a torso and sleeves
	"shirt-tie": [("torso", 0.004, COLLAR + TIE + [button(0.2)]), ("arm-left", 0.008, [(TOP2, cuff(1))]), ("arm-right", 0.008, [(TOP2, cuff(-1))])],
	"suit": [("torso", 0.003, [(TOP2, chest(SHIRT_V))] + LAPELS + TIE + [button(0.2), (TOP2, chest([(0.062, 0.262), (0.088, 0.262), (0.088, 0.273), (0.062, 0.273)], 0.012))]), ("arm-left", 0.008, [(TOP2, cuff(1, 0.285))]), ("arm-right", 0.008, [(TOP2, cuff(-1, 0.285))])],
	"blazer": [("torso", 0.003, [(TOP2, chest(SHIRT_V))] + LAPELS + [button(0.205, METAL), button(0.187, METAL)] + [(SHADE, chest([(s * 0.05, 0.188), (s * 0.1, 0.188), (s * 0.1, 0.202), (s * 0.05, 0.202)], 0.012)) for s in (1, -1)]), ("arm-left", 0.008, [(SHADE, cuff(1, 0.28))]), ("arm-right", 0.008, [(SHADE, cuff(-1, 0.28))])],
	"jacket": [("torso", 0.004, [(TOP2, chest([(-0.034, 0.176), (0.034, 0.176), (0.045, 0.343), (-0.045, 0.343)]))] + [(METAL, chest([(s * 0.034, 0.176), (s * 0.041, 0.176), (s * 0.052, 0.343), (s * 0.045, 0.343)], 0.012)) for s in (1, -1)] + [(SHADE, chest([(s * 0.045, 0.343), (s * 0.095, 0.343), (s * 0.085, 0.3), (s * 0.05, 0.312)], 0.016)) for s in (1, -1)] + [(SHADE, chest(stroke([(s * 0.062, 0.235), (s * 0.095, 0.205)], 0.01), 0.011)) for s in (1, -1)]), ("arm-left", 0.008, [(SHADE, cuff(1))]), ("arm-right", 0.008, [(SHADE, cuff(-1))])],
	"hoodie": [("torso", 0.012, [(TOP, ("z", [(0.255, 0.07, 0.03, 0, 0.15), (0.3, 0.115, 0.05, 0, 0.16), (0.352, 0.125, 0.045, 0, 0.165)])), (TOP, box(-0.118, 0.118, -0.1, -0.05, 0.316, 0.35))] + [(TOP, box(min(s * 0.09, s * 0.128), max(s * 0.09, s * 0.128), -0.095, 0.17, 0.322, 0.35)) for s in (1, -1)]), ("torso", 0.004, [(SHADE, HEM[1]), (SHADE, chest([(-0.055, 0.25), (0.055, 0.25), (0.082, 0.2), (0.082, 0.19), (-0.082, 0.19), (-0.082, 0.2)], 0.012))] + [(TOP2, box(s * 0.03 - 0.005, s * 0.03 + 0.005, -0.108, -0.08, 0.262, 0.325)) for s in (1, -1)]), ("arm-left", 0.008, [(SHADE, cuff(1))]), ("arm-right", 0.008, [(SHADE, cuff(-1))])],
	"polo": [("torso", 0.004, COLLAR + [(TOP2, chest([(-0.011, 0.27), (0.011, 0.27), (0.011, 0.343), (-0.011, 0.343)], 0.01)), button(0.285), button(0.308)])] + SLEEVE_END,
	"braces": ("torso", 0.004, [(TOP2, chest([(s * 0.045, 0.176), (s * 0.067, 0.176), (s * 0.075, 0.343), (s * 0.053, 0.343)], 0.01)) for s in (1, -1)] + [(TOP2, back([(s * 0.045, 0.176), (s * 0.067, 0.176), (s * 0.075, 0.343), (s * 0.053, 0.343)], 0.01)) for s in (1, -1)] + [(METAL, chest([(s * 0.04, 0.178), (s * 0.072, 0.178), (s * 0.073, 0.196), (s * 0.041, 0.196)], 0.014)) for s in (1, -1)]),
	"jersey": SLEEVE_END,  # digits are separate pieces: add_signs()
	"varsity": [("torso", 0.004, [(TOP2, HEM[1]), (SHADE, chest([(-0.006, 0.2), (0.006, 0.2), (0.006, 0.343), (-0.006, 0.343)], 0.01))] + [button(z, WHITE) for z in (0.215, 0.245, 0.275, 0.305)]), ("torso", 0.008, [(TOP2, ("z", [(0.32, 0.112, 0.108, 0, 0.03), (0.35, 0.105, 0.1, 0, 0.03)]))]), ("arm-left", 0.008, [(TOP, cuff(1))]), ("arm-right", 0.008, [(TOP, cuff(-1))])],
	"puffer": ("torso", 0.014, [(TOP, ("z", [(z, 0.132, 0.116, 0, 0.029), (z + 0.02, 0.139, 0.122, 0, 0.029), (z + 0.042, 0.132, 0.116, 0, 0.029)])) for z in (0.174, 0.214, 0.254, 0.294)] + [(TOP, ("z", [(0.325, 0.12, 0.11, 0, 0.029), (0.352, 0.112, 0.104, 0, 0.029)])), (SHADE, box(-0.007, 0.007, -0.106, -0.06, 0.18, 0.345))]),
	"sweater": [("torso", 0.006, [(SHADE, HEM[1]), (SHADE, ("z", [(0.318, 0.11, 0.108, 0, 0.026), (0.352, 0.102, 0.1, 0, 0.026)]))]), ("arm-left", 0.008, [(SHADE, cuff(1))]), ("arm-right", 0.008, [(SHADE, cuff(-1))])],
	"dungarees": ("torso", 0.004, [(BOTTOMS, box(-0.1295, 0.1295, -0.0845, 0.1425, 0.168, 0.215)), (BOTTOMS, chest([(-0.075, 0.2), (0.075, 0.2), (0.066, 0.295), (-0.066, 0.295)], 0.01)), (BOTTOMS, back([(-0.07, 0.2), (0.07, 0.2), (0.05, 0.28), (-0.05, 0.28)], 0.01))] + [(BOTTOMS, make([(s * 0.038, 0.27), (s * 0.06, 0.27), (s * 0.072, 0.343), (s * 0.05, 0.343)], 0.013)) for s in (1, -1) for make in (chest, back)] + [button(0.28, METAL, s * 0.05)[0:1] + (chest(round_(s * 0.05, 0.28, 0.009, 0.009, 8), 0.018),) for s in (1, -1)]),
	"skull": [("head", 0.046, [(SKIN, box(-0.163, 0.163, -0.158, 0.158, 0.343, 0.658))]), ("head", 0.017, [(SKIN, box(min(s * 0.15, s * 0.211), max(s * 0.15, s * 0.211), 0.012, 0.081, 0.416, 0.505)) for s in (1, -1)])],
	"trunk": ("torso", 0.028, [(TOP, ("z", [(0.176, 0.126, 0.109, 0, 0.029), (0.343, 0.113, 0.104, 0, 0.029)]))]),
	"arms": sides(lambda s: [(SKIN, arm(s, 0.06, 0.384))], 0.024),  # starts inside the sleeves
	"short": sides(lambda s: [(TOP, arm(s, 0.046, 0.245, 0.008, 0.012))], 0.016),
	"long": sides(lambda s: [(TOP, arm(s, 0.046, 0.3, 0.008, 0.007))], 0.016),
	# bottoms: over shorts or trousers
	"belt": ("root", 0.004, [(BELT, box(-0.133, 0.133, -0.088, 0.146, 0.17, 0.204)), (BUCKLE, flat([(-0.025, 0.172), (0.025, 0.172), (0.025, 0.208), (-0.025, 0.208)], -0.098, -0.07))]),
	"skirt": ("root", None, [(BOTTOMS, skirt((0.13, 0.114), (0.168, 0.15), (0.19, 0.1), 1.0))]),
	"long-skirt": ("root", None, [(BOTTOMS, skirt((0.13, 0.114), (0.168, 0.152), (0.19, 0.085), 1.0))]),  # as long as a full stride allows
	"stripes": [(n, 0.003, [(BELT, ("z", [(0.045, 0.022, 0.02, s * 0.1235, 0.03), (0.105, 0.022, 0.02, s * 0.119, 0.03), (0.2, 0.022, 0.02, s * 0.1155, 0.03)]))]) for n, s in (("leg-left", 1), ("leg-right", -1))],
	"pockets": [(n, 0.007, [(BOTTOMS, box(min(s * 0.1, s * 0.152), max(s * 0.1, s * 0.152), -0.02, 0.075, 0.085, 0.14)), (BELT, box(min(s * 0.1, s * 0.156), max(s * 0.1, s * 0.156), -0.024, 0.079, 0.126, 0.146))]) for n, s in (("leg-left", 1), ("leg-right", -1))],
	# eyes, brows, mouths
	"eyes-round": ("head", None, [(EYE, drawn(eye(s))) for s in (1, -1)]),
	"eyes-lashes": ("head", None, [(EYE, drawn(eye(s))) for s in (1, -1)] + [(EYE, drawn(p)) for p in ([(0.07, 0.511), (0.108, 0.519), (0.09, 0.49)], [(0.085, 0.5), (0.112, 0.5), (0.09, 0.482)])] + [(EYE, drawn(mirror(p))) for p in ([(0.07, 0.511), (0.108, 0.519), (0.09, 0.49)], [(0.085, 0.5), (0.112, 0.5), (0.09, 0.482)])]),
	"eyes-fierce": ("head", None, [(EYE, drawn(p)) for q in [[(0.048, 0.478), (0.056, 0.465), (0.078, 0.462), (0.095, 0.474), (0.099, 0.51)]] for p in (q, mirror(q))]),
	"eyes-happy": ("head", None, [(EYE, drawn(arch(s))) for s in (1, -1)]),
	"eyes-sleepy": ("head", None, [(EYE, drawn(round_(s * EYES[0], 0.486, 0.022, 0.021, 10, math.pi, math.pi))) for s in (1, -1)] + [(EYE, drawn(stroke([(s * 0.046, 0.488), (s * 0.1, 0.488)], 0.007))) for s in (1, -1)]),
	"eyes-big": ("head", None, [(EYE, drawn(eye(s, 0.029, 0.034))) for s in (1, -1)] + [(WHITE, drawn(round_(s * EYES[0] + 0.009, 0.499, 0.01, 0.011, 10), 1)) for s in (1, -1)] + [(WHITE, drawn(round_(s * EYES[0] - 0.01, 0.474, 0.005, 0.005, 8), 1)) for s in (1, -1)]),
	"eyes-wide": ("head", None, [(WHITE, drawn(eye(s, 0.032, 0.034))) for s in (1, -1)] + [(EYE, drawn(round_(s * EYES[0] - s * 0.004, 0.487, 0.015, 0.017), 1)) for s in (1, -1)]),
	"eyes-side": ("head", None, [(WHITE, drawn(eye(s, 0.032, 0.026))) for s in (1, -1)] + [(EYE, drawn(round_(s * EYES[0] + 0.014, 0.486, 0.015, 0.018), 1)) for s in (1, -1)] + [(EYE, drawn(stroke([(s * EYES[0] - 0.036, 0.507), (s * EYES[0] + 0.036, 0.507)], 0.01), 2)) for s in (1, -1)]),
	"eyes-wink": ("head", None, [(EYE, drawn(eye(-1))), (EYE, drawn(arch(1)))]),
	"eyes-dots": ("head", None, [(EYE, drawn(eye(s, 0.012, 0.013))) for s in (1, -1)]),
	"eyes-stars": ("head", None, [(EYE, drawn(star(s * EYES[0], EYES[1], 0.034))) for s in (1, -1)]),
	"brows-thin": ("head", None, [(BROW, drawn(stroke([(s * 0.045, 0.526), (s * 0.075, 0.534), (s * 0.104, 0.526)], 0.008))) for s in (1, -1)]),
	"brows-thick": ("head", 0.004, [(BROW, flat([(s * EYES[0] + x, z) for x, z in ((-0.034, 0.522), (0.034, 0.522), (0.032, 0.542), (-0.032, 0.542))], -0.169, -0.15)) for s in (1, -1)]),
	"brows-angry": ("head", 0.003, [(BROW, flat(stroke([(s * 0.036, 0.514), (s * 0.106, 0.541)], 0.016), -0.168, -0.15)) for s in (1, -1)]),
	"brows-worried": ("head", 0.003, [(BROW, flat(stroke([(s * 0.04, 0.541), (s * 0.104, 0.52)], 0.014), -0.168, -0.15)) for s in (1, -1)]),
	"brows-raised": ("head", 0.003, [(BROW, flat(stroke([(-0.104, 0.524), (-0.04, 0.524)], 0.014), -0.168, -0.15)), (BROW, flat(stroke([(0.04, 0.536), (0.072, 0.552), (0.104, 0.54)], 0.014), -0.168, -0.15))]),
	"brows-mono": ("head", 0.004, [(BROW, flat([(-0.108, 0.522), (0.108, 0.522), (0.1, 0.542), (-0.1, 0.542)], -0.169, -0.15))]),
	"mouth-smile": ("head", None, [(DARK, drawn(stroke([(-0.034, 0.434), (-0.02, 0.418), (0, 0.412), (0.02, 0.418), (0.034, 0.434)], 0.013)))]),
	"mouth-smirk": ("head", None, [(DARK, drawn(stroke([(-0.03, 0.417), (-0.005, 0.415), (0.018, 0.422), (0.034, 0.44)], 0.013)))]),
	"mouth-grin": ("head", None, [(DARK, drawn([(-0.046, 0.44)] + round_(0, 0.44, 0.046, 0.034, 12, math.pi, math.pi) + [(0.046, 0.44)])), (WHITE, drawn([(-0.039, 0.434), (-0.034, 0.422), (0.034, 0.422), (0.039, 0.434)], 1))]),
	"mouth-laugh": ("head", None, [(DARK, drawn(round_(0, 0.442, 0.042, 0.052, 14, math.pi, math.pi))), (RED, drawn(round_(0, 0.407, 0.022, 0.011, 10), 1)), (WHITE, drawn([(-0.034, 0.442), (-0.031, 0.432), (0.031, 0.432), (0.034, 0.442)], 1))]),
	"mouth-flat": ("head", None, [(DARK, drawn(stroke([(-0.03, 0.42), (0.03, 0.42)], 0.011)))]),
	"mouth-frown": ("head", None, [(DARK, drawn(stroke([(-0.034, 0.408), (-0.02, 0.424), (0, 0.43), (0.02, 0.424), (0.034, 0.408)], 0.013)))]),
	"mouth-o": ("head", None, [(DARK, drawn(round_(0, 0.42, 0.017, 0.022, 12)))]),
	"mouth-tongue": ("head", None, [(RED, drawn([(0.002, 0.42), (0.03, 0.42), (0.029, 0.398)] + round_(0.016, 0.398, 0.013, 0.012, 8, 0, -math.pi) + [(0.003, 0.398)], 1)), (DARK, drawn(stroke([(-0.034, 0.434), (-0.02, 0.42), (0, 0.415), (0.02, 0.42), (0.034, 0.434)], 0.012), 2))]),
	"mouth-cat": ("head", None, [(DARK, drawn(stroke([(-0.036, 0.43), (-0.026, 0.416), (-0.01, 0.416), (0, 0.432), (0.01, 0.416), (0.026, 0.416), (0.036, 0.43)], 0.009)))]),
	"mouth-teeth": ("head", None, [(DARK, drawn([(-0.045, 0.407), (0.045, 0.407), (0.045, 0.439), (-0.045, 0.439)])), (WHITE, drawn([(-0.039, 0.425), (0.039, 0.425), (0.039, 0.434), (-0.039, 0.434)], 1)), (WHITE, drawn([(-0.039, 0.412), (0.039, 0.412), (0.039, 0.421), (-0.039, 0.421)], 1))]),
}


def add_extras():
	a, b = extra(1)
	P["earrings"] = ("head", 0.004, [(a, box(min(s * 0.19, s * 0.21), max(s * 0.19, s * 0.21), -0.012, 0.012, 0.392, 0.425)) for s in (1, -1)])
	a, b = extra(2)
	P["backpack"] = ("torso", 0.016, [(a, ("z", [(0.165, 0.092, 0.045, 0, 0.175), (0.3, 0.092, 0.042, 0, 0.17), (0.345, 0.07, 0.035, 0, 0.165)])), (b, box(-0.065, 0.065, 0.2, 0.24, 0.178, 0.25)), (b, box(-0.02, 0.02, 0.205, 0.222, 0.27, 0.3))] + [(b, box(s * 0.082 - 0.012, s * 0.082 + 0.012, -0.096, -0.06, 0.19, 0.345)) for s in (1, -1)])
	a, b = extra(3)
	P["wristbands"] = [(n, 0.01, [(a, arm(s, 0.306, 0.338, 0.005))]) for n, s in (("arm-left", 1), ("arm-right", -1))]
	a, b = extra(4)
	P["watch"] = ("arm-left", 0.005, [(a, arm(1, 0.309, 0.329, 0.004)), (METAL, box(0.301, 0.337, -0.007, 0.041, 0.335, 0.357)), (WHITE, box(0.307, 0.331, -0.001, 0.035, 0.35, 0.36))])
	a, b = extra(5)
	P["whistle"] = ("torso", 0.006, [(b, chest([(s * 0.062, 0.343), (s * 0.074, 0.343), (s * 0.008, 0.262), (s * -0.004, 0.262)], 0.018)) for s in (1, -1)] + [(a, box(-0.03, 0.02, -0.118, -0.08, 0.236, 0.266)), (a, box(0.015, 0.04, -0.112, -0.085, 0.25, 0.266))])
	a, b = extra(6)
	P["scarf"] = ("torso", 0.014, [(a, ("z", [(0.302, 0.128, 0.118, 0, 0.022), (0.35, 0.122, 0.114, 0, 0.022)])), (a, box(0.03, 0.088, -0.112, -0.07, 0.205, 0.32)), (b, box(0.028, 0.09, -0.114, -0.07, 0.205, 0.225))])
	a, b = extra(7)
	P["cape"] = ("torso", 0.012, [(a, ("z", [(0.135, 0.162, 0.012, 0, 0.19), (0.2, 0.15, 0.012, 0, 0.172), (0.343, 0.118, 0.014, 0, 0.152)])), (b, ("z", [(0.316, 0.124, 0.115, 0, 0.026), (0.35, 0.116, 0.108, 0, 0.026)]))])
	a, b = extra(8)
	P["gloves"] = sides(lambda s: [(a, arm(s, 0.318, 0.387, 0.005)), (b, arm(s, 0.3, 0.322, 0.009)), (a, ("x", [(s * x, 0.015, 0.015, -0.058, 0.303) for x in (0.328, 0.362)]))], 0.008)  # glove, cuff and thumb
	a, b = extra(9)
	P["headphones"] = ("head", 0.012, [(a, box(min(s * 0.175, s * 0.25), max(s * 0.175, s * 0.25), -0.045, 0.055, 0.415, 0.525)) for s in (1, -1)] + [(b, flat(stroke([(-0.2, 0.5), (-0.197, 0.63), (-0.17, 0.682), (-0.11, 0.698), (0.11, 0.698), (0.17, 0.682), (0.197, 0.63), (0.2, 0.5)], 0.024), -0.016, 0.026))])
	a, b = extra(10)
	P["chain"] = ("torso", 0.003, [(a, chest([(s * 0.07, 0.343), (s * 0.08, 0.343), (s * 0.03, 0.272), (0, 0.258), (0, 0.268), (s * 0.024, 0.28)], 0.013)) for s in (1, -1)] + [(a, chest(round_(0, 0.252, 0.017, 0.017, 10), 0.016))])
	a, b = extra(11)
	P["medal"] = ("torso", 0.003, [(RED, chest([(s * 0.055, 0.343), (s * 0.078, 0.343), (s * 0.012, 0.25), (s * -0.011, 0.25)], 0.013)) for s in (1, -1)] + [(a, chest(round_(0, 0.232, 0.028, 0.028, 14), 0.018)), (b, chest(star(0, 0.232, 0.017), 0.022))])
	a, b = extra(12)
	P["kneepads"] = [(n, 0.012, [(a, box(s * 0.083 - 0.052, s * 0.083 + 0.052, -0.068, 0.0, 0.08, 0.135)), (b, box(s * 0.083 - 0.064, s * 0.083 + 0.064, -0.058, 0.114, 0.097, 0.118))]) for n, s in (("leg-left", 1), ("leg-right", -1))]
	a, b = extra(13)
	P["bumbag"] = ("root", 0.012, [(b, box(-0.134, 0.134, -0.09, 0.148, 0.18, 0.2)), (a, box(-0.066, 0.066, -0.132, -0.075, 0.163, 0.222)), (b, box(-0.045, 0.045, -0.137, -0.12, 0.196, 0.205))])
	a, b = extra(14)
	P["socks"] = [(n, 0.008, [(a, box(s * 0.083 - 0.057, s * 0.083 + 0.057, -0.05, 0.107, 0.05, 0.092)), (b, box(s * 0.083 - 0.06, s * 0.083 + 0.06, -0.053, 0.11, 0.078, 0.095))]) for n, s in (("leg-left", 1), ("leg-right", -1))]
	a, b = extra(15)
	P["wings"] = ("torso", 0.008, [(a, flat([(s * 0.02, 0.24), (s * 0.05, 0.32), (s * 0.15, 0.4), (s * 0.26, 0.41), (s * 0.245, 0.35), (s * 0.215, 0.3), (s * 0.18, 0.255), (s * 0.13, 0.215), (s * 0.08, 0.195), (s * 0.03, 0.2)][::int(s)], 0.165, 0.19)) for s in (1, -1)] + [(b, box(-0.03, 0.03, 0.13, 0.182, 0.2, 0.3))])
	a, b = extra(16)
	P["bowtie"] = ("torso", 0.006, [(a, chest([(s * 0.006, 0.322), (s * 0.05, 0.34), (s * 0.05, 0.297), (s * 0.006, 0.315)], 0.024)) for s in (1, -1)] + [(b, box(-0.011, 0.011, -0.108, -0.07, 0.308, 0.33))])
	a, b = extra(17)
	P["flower"] = ("head", 0.004, [(a, flat(round_(0.15 + 0.026 * math.cos(i * math.tau / 5), 0.555 + 0.026 * math.sin(i * math.tau / 5), 0.02, 0.02, 10), -0.186, -0.16)) for i in range(5)] + [(WHITE, flat(round_(0.15, 0.555, 0.014, 0.014, 10), -0.194, -0.16))])
	a, b = extra(18)
	P["eyeblack"] = ("head", None, [(a, drawn([(s * 0.05, 0.442), (s * 0.108, 0.442), (s * 0.108, 0.456), (s * 0.05, 0.456)], 1)) for s in (1, -1)])


O = [(1, 0.8), (0.8, 1), (0.2, 1), (0, 0.8), (0, 0.2), (0.2, 0), (0.8, 0), (1, 0.2)]
P_ = [(0, 0), (0, 1), (0.8, 1), (1, 0.85), (1, 0.6), (0.8, 0.45), (0, 0.45)]
SIGNS = {  # strokes of each digit and letter, in a unit square
	"0": [[(0, 0), (1, 0), (1, 1), (0, 1), (0, 0)]], "1": [[(0.5, 0), (0.5, 1), (0.2, 0.8)]], "2": [[(0, 1), (1, 1), (1, 0.5), (0, 0.5), (0, 0), (1, 0)]],
	"3": [[(0, 1), (1, 1), (1, 0), (0, 0)], [(0.25, 0.5), (1, 0.5)]], "4": [[(0, 1), (0, 0.45), (1, 0.45)], [(1, 1), (1, 0)]], "5": [[(1, 1), (0, 1), (0, 0.5), (1, 0.5), (1, 0), (0, 0)]],
	"6": [[(1, 1), (0, 1), (0, 0), (1, 0), (1, 0.5), (0, 0.5)]], "7": [[(0, 1), (1, 1), (0.4, 0)]], "8": [[(0, 0), (1, 0), (1, 1), (0, 1), (0, 0)], [(0, 0.5), (1, 0.5)]], "9": [[(1, 0.5), (0, 0.5), (0, 1), (1, 1), (1, 0), (0, 0)]],
	"A": [[(0, 0), (0.5, 1), (1, 0)], [(0.2, 0.35), (0.8, 0.35)]], "B": [[(0, 0), (0, 1), (0.75, 1), (0.95, 0.85), (0.95, 0.65), (0.75, 0.5), (1, 0.35), (1, 0.15), (0.8, 0), (0, 0)], [(0, 0.5), (0.75, 0.5)]],
	"C": [O], "D": [[(0, 0), (0, 1), (0.7, 1), (1, 0.75), (1, 0.25), (0.7, 0), (0, 0)]], "E": [[(1, 1), (0, 1), (0, 0), (1, 0)], [(0, 0.5), (0.8, 0.5)]], "F": [[(0, 0), (0, 1), (1, 1)], [(0, 0.5), (0.8, 0.5)]],
	"G": [O + [(1, 0.45), (0.6, 0.45)]], "H": [[(0, 0), (0, 1)], [(1, 0), (1, 1)], [(0, 0.5), (1, 0.5)]], "I": [[(0.5, 0), (0.5, 1)], [(0.15, 1), (0.85, 1)], [(0.15, 0), (0.85, 0)]], "J": [[(1, 1), (1, 0.2), (0.8, 0), (0.2, 0), (0, 0.2)]],
	"K": [[(0, 0), (0, 1)], [(1, 1), (0, 0.4)], [(0.35, 0.6), (1, 0)]], "L": [[(0, 1), (0, 0), (1, 0)]], "M": [[(0, 0), (0, 1), (0.5, 0.4), (1, 1), (1, 0)]], "N": [[(0, 0), (0, 1), (1, 0), (1, 1)]],
	"O": [O + O[:1]], "P": [P_], "Q": [O + O[:1], [(0.6, 0.35), (1, 0)]], "R": [P_, [(0.5, 0.45), (1, 0)]], "S": [[(1, 0.85), (0.8, 1), (0.2, 1), (0, 0.85), (0, 0.65), (0.2, 0.5), (0.8, 0.5), (1, 0.35), (1, 0.15), (0.8, 0), (0.2, 0), (0, 0.15)]],
	"T": [[(0, 1), (1, 1)], [(0.5, 1), (0.5, 0)]], "U": [[(0, 1), (0, 0.2), (0.2, 0), (0.8, 0), (1, 0.2), (1, 1)]], "V": [[(0, 1), (0.5, 0), (1, 1)]], "W": [[(0, 1), (0.2, 0), (0.5, 0.6), (0.8, 0), (1, 1)]],
	"X": [[(0, 0), (1, 1)], [(0, 1), (1, 0)]], "Y": [[(0, 1), (0.5, 0.45), (1, 1)], [(0.5, 0.45), (0.5, 0)]], "Z": [[(0, 1), (1, 1), (0, 0), (1, 0)]],
}


def sign(what, x, z, wide, high, thick, make, out):  # draws one centred on (x, z), on the chest or the back
	to = -1 if make is back else 1
	shapes = []
	for line in SIGNS[what]:
		at = [(x + (px - 0.5) * (wide - thick), z + (pz - 0.5) * (high - thick)) for px, pz in line]
		for (ax, az), (bx, bz) in zip(at, at[1:]):  # extend each line to fill the corners
			ex, ez = (bx - ax) / math.hypot(bx - ax, bz - az) * thick / 2, (bz - az) / math.hypot(bx - ax, bz - az) * thick / 2
			shapes.append((TOP2, make([(to * px, pz) for px, pz in stroke([(ax - ex, az - ez), (bx + ex, bz + ez)], thick)], out)))
	return shapes


def add_signs():
	for d in "0123456789":  # alone, first or second of two
		for place, x, wide in (("one", 0, 0.068), ("first", -0.031, 0.052), ("second", 0.031, 0.052)):
			P["number-%s-%s" % (d, place)] = ("torso", None, sign(d, x, 0.247, wide, 0.085, 0.015, chest, 0.008) + sign(d, x, 0.258, wide, 0.105, 0.017, back, 0.008))
	for c in "ABCDEFGHIJKLMNOPQRSTUVWXYZ":
		P["letter-" + c] = ("torso", None, sign(c, 0.062, 0.28, 0.042, 0.052, 0.011, chest, 0.01))


def build(shapes, bone, bevel, weights):  # a bmesh of these shapes, with the paint in its UV
	meshes, flip = [], []
	for group in ([shapes] if bevel is None else (shapes[:1], shapes[1:])):
		bm = bmesh.new()
		uv = bm.loops.layers.uv.new("UVMap")
		for paint, (kind, *n) in group:
			before = set(bm.faces)
			if kind == "ball":
				made = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)["verts"]
				for v in made:
					v.co = Vector(c + v.co[i] * r for i, (c, r) in enumerate(zip(*n)))
			elif kind == "flat":
				points, y0, y1 = n
				front, behind = [bm.verts.new((x, y0, z)) for x, z in points], [bm.verts.new((x, y1, z)) for x, z in points]
				bm.faces.new(front)
				bm.faces.new(behind)
				for i in range(len(points)):
					j = (i + 1) % len(points)
					bm.faces.new((front[i], front[j], behind[j], behind[i]))
			elif kind == "soft":
				x0, x1, y0, y1, z0, z1, r, taper = n
				loops = []
				for z, into in ((z0, 0), (z1 - r, 0), (z1 - 0.62 * r, 0.08 * r), (z1 - 0.29 * r, 0.29 * r), (z1 - 0.08 * r, 0.62 * r), (z1, r)):
					grow = taper * min((z - z0) / (z1 - z0), 1) - into
					ends = ((x0 - grow + r, y0 - grow + r, math.pi), (x1 + grow - r, y0 - grow + r, 1.5 * math.pi), (x1 + grow - r, y1 + grow - r, 0), (x0 - grow + r, y1 + grow - r, 0.5 * math.pi))
					loops.append([bm.verts.new((cx + r * math.cos(a + i * math.pi / 8), cy + r * math.sin(a + i * math.pi / 8), z)) for cx, cy, a in ends for i in range(5)])
				for a, b in zip(loops, loops[1:]):
					for i in range(20):
						bm.faces.new((a[i], a[(i + 1) % 20], b[(i + 1) % 20], b[i]))
				bm.faces.new(loops[0])
				bm.faces.new(loops[-1])
			elif kind == "hoop":
				(cx, cz), r0, r1, y0, y1 = n
				loops = [[bm.verts.new((x, y, z)) for x, z in round_(cx, cz, r, r, 20)] for r, y in ((r0, y0), (r0, y1), (r1, y1), (r1, y0))]
				for a, b in zip(loops, loops[1:] + loops[:1]):
					for i in range(20):
						bm.faces.new((a[i], a[(i + 1) % 20], b[(i + 1) % 20], b[i]))
			elif kind == "path":  # a flat band along points round the head
				points, thick, high = n
				rings = []
				for i, p in enumerate(points):
					a, b = Vector(points[max(i - 1, 0)]), Vector(points[min(i + 1, len(points) - 1)])
					out = Vector((b.y - a.y, a.x - b.x, 0)).normalized() * thick / 2
					up = Vector((0, 0, high / 2))
					rings.append([bm.verts.new(Vector(p) + o) for o in (out + up, up - out, -out - up, out - up)])
				bm.faces.new(rings[0])
				bm.faces.new(rings[-1])
				for r0, r1 in zip(rings, rings[1:]):
					for i in range(4):
						bm.faces.new((r0[i], r0[(i + 1) % 4], r1[(i + 1) % 4], r1[i]))
			elif kind == "skirt":
				(tx, ty), (hx, hy), (z0, z1), slant = n
				rows, count = 7, 40
				loops = []
				for r in range(rows):
					t = r / (rows - 1)
					hw, hd = tx + (hx - tx) * t, ty + (hy - ty) * t
					loop = []
					for i in range(count):
						a = math.tau * i / count
						c, s_ = math.cos(a), math.sin(a)
						k = (abs(c) ** 4 + abs(s_) ** 4) ** -0.25  # a square with round corners
						v = bm.verts.new((c * k * hw, 0.029 + s_ * k * hd, z0 + (z1 - z0) * t))
						loop.append(v)
						weights[tuple(round(q, 5) for q in v.co)] = (t * 0.85, min(max(v.co.x / 0.12 + 0.5, 0), 1))
					loops.append(loop)
				for a, b in zip(loops, loops[1:]):
					for i in range(count):
						bm.faces.new((a[i], a[(i + 1) % count], b[(i + 1) % count], b[i]))
				bm.faces.new(loops[0])
				bm.faces.new(loops[-1])
			else:
				rings = [[bm.verts.new((ca + sa * ha, cb + sb * hb, t) if kind == "z" else (t, ca + sa * ha, cb + sb * hb)) for sa, sb in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for t, ha, hb, ca, cb in n[0]]
				bm.faces.new(rings[0])
				bm.faces.new(rings[-1])
				for r0, r1 in zip(rings, rings[1:]):
					for i in range(4):
						bm.faces.new((r0[i], r0[(i + 1) % 4], r1[(i + 1) % 4], r1[i]))
			faces = [f for f in bm.faces if f not in before]
			bmesh.ops.recalc_face_normals(bm, faces=faces)
			if bevel and kind in ("z", "x", "flat"):  # bevel each shape before joining
				edges = {e for f in faces for e in f.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > 0.3}
				bmesh.ops.bevel(bm, geom=list(edges), offset=bevel * ROUND, segments=5 if bevel > 0.03 else 3, profile=0.5, affect='EDGES', clamp_overlap=True)
				faces = [f for f in bm.faces if f not in before]
			for f in faces:
				for l in f.loops:
					l[uv].uv = ((paint + 0.5) / 100, 0.5)
		mesh = bpy.data.meshes.new("thing")
		bm.to_mesh(mesh)
		meshes.append(mesh if len(bm.verts) else None)
		bm.free()
	bm = bmesh.new()
	bm.from_mesh(fused(meshes[0], meshes[1] if len(meshes) > 1 else None, 0.0))
	uv = bm.loops.layers.uv[0]
	paints, cells = {p for p, _ in shapes}, {}
	for f in bm.faces:  # bevel faces take their neighbour's paint
		own = Counter(int(l[uv].uv.x * 100) for l in f.loops if int(l[uv].uv.x * 100) in paints and abs(l[uv].uv.y - 0.5) < 0.01).most_common(1)
		if own and own[0][1] == len(f.loops):
			cells[f] = own[0][0]
	todo = [f for f in bm.faces if f not in cells]
	while todo:
		got = {f: Counter(near).most_common(1)[0][0] for f in todo for near in [[cells[g] for e in f.edges for g in e.link_faces if g in cells]] if near}
		if not got:
			break
		cells.update(got)
		todo = [f for f in todo if f not in cells]
	for f in bm.faces:
		for l in f.loops:
			l[uv].uv = ((cells.get(f, shapes[0][0]) + 0.5) / 100, 0.5)
	return bm


def main():
	src, out = sys.argv[sys.argv.index("--") + 1:][:2]
	add_extras()
	add_signs()
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=os.path.join(src, "character-male-a.glb"))  # for its skeleton
	model = next(o for o in bpy.context.scene.objects if o.type == 'MESH' and o.parent)
	rig, world, back_ = model.parent, model.matrix_world.copy(), model.matrix_world.inverted()
	local = model.matrix_local.copy()
	bones = [b.name for b in rig.data.bones]
	for o in [o for o in bpy.context.scene.objects if o.type == 'MESH']:
		bpy.data.objects.remove(o)
	for name, made in P.items():
		mesh = bpy.data.meshes.new(name)
		all_ = bmesh.new()
		all_.loops.layers.uv.new("UVMap")
		dl = all_.verts.layers.deform.verify()
		for bone, bevel, shapes in made if isinstance(made, list) else [made]:
			weights = {}
			bm = build(shapes, bone, bevel, weights)
			part = bpy.data.meshes.new("part")
			bm.to_mesh(part)
			bm.free()
			had = set(all_.verts)
			all_.from_mesh(part)
			for v in all_.verts:
				if v in had:
					continue
				v[dl].clear()
				down, left = weights.get(tuple(round(q, 5) for q in v.co), (0, 0))
				if bone == "torso":  # slimmer toward the shoulders
					slim = 1 - 0.09 * min(max((v.co.z - 0.2) / 0.1, 0), 1)
					v.co.x, v.co.y = v.co.x * slim, 0.029 + (v.co.y - 0.029) * slim
				v[dl][bones.index(bone)] = 1 - down
				if down > 0:
					v[dl][bones.index("leg-left")], v[dl][bones.index("leg-right")] = down * left, down * (1 - left)
		paint, what = all_.loops.layers.uv[0], all_.loops.layers.uv.new("what")
		for f in all_.faces:
			for l in f.loops:
				l[what].uv = (int(l[paint].uv.x * 100), 1)
		for v in all_.verts:
			v.co = back_ @ v.co
		bmesh.ops.triangulate(all_, faces=all_.faces)
		all_.to_mesh(mesh)
		ob = bpy.data.objects.new(name, mesh)
		bpy.context.scene.collection.objects.link(ob)
		for b in bones:
			ob.vertex_groups.new(name=b)
		ob.parent = rig
		ob.matrix_local = local
		ob.modifiers.new("rig", 'ARMATURE').object = rig
		print(name, len(all_.faces), "NO FACES" if not all_.faces else "")
		all_.free()
	bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_animations=False)


if __name__ == "__main__":
	main()
