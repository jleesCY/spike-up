# Bevels the character models and marks what each face is, for figure.gd to recolour.
# blender --background --python tools/minis.py -- <assets/kenney/mini-characters> <assets/characters>
# Writes mini-<name>.glb with a second UV: u is the paint (0 none, 1 skin, 2 hair, 3 top, 4 bottoms, 5 shoes,
# 6 stubble, 7 beard, 8 hat, 9 extra), v the slot (SLOTS).
import bpy, bmesh, sys, glob, os
from mathutils import Vector
from collections import Counter
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from wardrobe import fused

SLOTS = ["body", "hair", "beard", "hat", "glasses", "top", "bottoms", "shoes", "extra", "face"]
SRC, OUT = sys.argv[sys.argv.index("--") + 1:][:2]


def cell(uv):  # which swatch of the colour map: 8 across, 4 down
	return (min(int(uv.x * 8), 7), min(int((1 - uv.y) * 4), 3))


def most(faces, but=()):  # the swatch covering most of these faces
	area = Counter()
	for f, key, c in faces:
		if key not in but:
			area[key] += f.calc_area()
	return area.most_common(1)[0][0] if area else None


def only(bm, keep):  # a mesh of just these vertices of bm
	half = bm.copy()
	half.verts.ensure_lookup_table()
	bmesh.ops.delete(half, geom=[half.verts[v.index] for v in bm.verts if v not in keep], context='VERTS')
	mesh = bpy.data.meshes.new("half")
	half.to_mesh(mesh)
	half.free()
	return mesh


def whole(ob, slots):  # fuses the pieces of each hairstyle, beard or hat into one shell
	bm = bmesh.new()
	bm.from_mesh(ob.data)
	what = bm.loops.layers.uv["what"]
	for slot in slots:
		left, pieces = {v for f in bm.faces if round(f.loops[0][what].uv.y) == slot for v in f.verts}, []
		while left:
			piece, todo = set(), [next(iter(left))]
			while todo:
				v = todo.pop()
				if v not in piece:
					piece.add(v)
					todo += [e.other_vert(v) for e in v.link_edges]
			left -= piece
			pieces.append(piece)
		if len(pieces) < 2:
			continue
		bm.verts.index_update()
		pieces.sort(key=lambda p: -len(p))
		one = fused(only(bm, pieces[0]), only(bm, set().union(*pieces[1:])))
		span = lambda vs: [f(c[i] for c in vs) for i in range(3) for f in (min, max)]
		was, now = span([v.co for p in pieces for v in p]), span([v.co for v in one.vertices]) if one.vertices else None
		if not now or max(abs(x - y) for x, y in zip(was, now)) > 0.002:
			print("  NOT FUSED", ob.name, SLOTS[slot])  # left as it was
			continue
		dl = bm.verts.layers.deform.active
		bone = max(next(iter(pieces[0]))[dl].items(), key=lambda g: g[1])[0]
		bmesh.ops.delete(bm, geom=[v for p in pieces for v in p], context='VERTS')
		kept = set(bm.verts)
		bm.from_mesh(one)
		for v in bm.verts:  # fusing drops the weights: restore them
			if v not in kept:
				v[dl].clear()
				v[dl][bone] = 1.0
	bm.to_mesh(ob.data)
	bm.free()


for path in sorted(glob.glob(os.path.join(SRC, "character-*.glb"))):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=path)
	parts, marked = {}, {}
	for ob in [o for o in bpy.context.scene.objects if o.type == 'MESH' and o.parent]:  # skip the importer's bone shape
		marks = [ob.vertex_groups.new(name=n).index for n in SLOTS + ["skirt"]]  # vertex groups survive the modifiers
		marked["head" if "head" in ob.name else "body"] = marks
		weld = bmesh.new()  # join the faces so that their edges can be bevelled
		weld.from_mesh(ob.data)
		bmesh.ops.remove_doubles(weld, verts=weld.verts, dist=0.0002)
		crease = weld.edges.layers.float.new("crease_edge")
		w, back, seen, soft, gone = ob.matrix_world, ob.matrix_world.inverted(), set(), [], []
		for first in weld.verts:  # classify each loose piece as a whole
			if first in seen:
				continue
			piece, todo = {first}, [first]
			while todo:
				v = todo.pop()
				for o in [e.other_vert(v) for e in v.link_edges]:
					if o not in piece:
						piece.add(o)
						todo.append(o)
			seen |= piece
			at = [w @ v.co for v in piece]
			lo, hi = Vector([min(c[i] for c in at) for i in range(3)]), Vector([max(c[i] for c in at) for i in range(3)])
			c, size, n = (lo + hi) / 2, hi - lo, len(piece)
			dl = weld.verts.layers.deform.active
			if "head" in ob.name:
				round_ = c.y > 0.1  # buns and ponytails
				specs = abs(c.y + 0.078) < 0.006 and abs(size.y - 0.184) < 0.005  # glasses or an eye patch
				slot = ("face" if n == 40 and abs(size.z - 0.318) < 0.01 or n == 16 and abs(c.x) > 0.17 and size.x < 0.08  # head and ears
					else "face" if size.y < 0.001 and c.z < 0.52 else "beard" if c.y < -0.15 and c.z < 0.44 else "glasses" if specs
					else "extra" if n == 8 and c.z < 0.43 else "hat" if c.z > 0.66 and c.y < 0 else "hair")  # earrings; a cap and its badge
				if slot == "glasses" and n == 40 or n == 16 and size.x > 0.36 or "male-g" in path and slot == "beard" and n == 20:
					gone += piece  # replaced by pieces from wardrobe.py
					continue
			else:
				round_ = (n == 20 and abs(c.x) > 0.28) or (n == 32 and size.y < 0.03)  # hands; beads
				# hems and belts are removed; skirts and cuffs are pulled in
				bone = ob.vertex_groups[max(((g, x) for g, x in first[dl].items() if g not in marks), key=lambda g: g[1], default=(ob.vertex_groups["torso"].index, 1))[0]].name
				slot = ("extra" if round_ and n == 32 or c.y > 0.15 or n == 10  # a necklace; a backpack and its straps
					else ("shoes" if c.z < 0.065 else "bottoms") if "leg" in bone else "bottoms" if c.z < 0.215 else "top")  # skirts, buckles and holsters
				slab = abs(c.x) < 0.01 and size.z < 0.08 and size.x > 0.27 and c.z < 0.21
				if slab and size.z < 0.06 or abs(c.x) > 0.3 and n in (12, 16) or round_ and n == 32 or n == 10:  # held items, beads and straps are removed
					gone += piece
					continue
				if c.y > 0.15:  # a backpack, lowered clear of long hair
					for v in piece:
						v.co = back @ (w @ v.co - Vector((0, 0, 0.045)))
				fit = (0, 0.252, 0.218) if slab else (c.x, 0.106, 0.148) if n == 16 and abs(abs(c.x) - 0.083) < 0.005 and size.x > 0.12 and c.z > 0.06 else None
				if fit:
					for v in piece:
						p = w @ v.co
						v.co = back @ Vector((fit[0] + (p.x - fit[0]) * (fit[1] + 0.014) / size.x, 0.029 + (p.y - 0.029) * (fit[2] + 0.014) / size.y, p.z))
			if slot == "hair" and not round_:  # made fuller first, since smoothing shrinks it
				for v in piece:
					p = w @ v.co
					v.co = back @ Vector((p.x * 1.1, p.y * 1.1, p.z + 0.012 * (p.z > 0.6)))
			for v in piece:
				v[dl][marks[SLOTS.index(slot)]] = 1.0
				if "head" not in ob.name and slab:
					v[dl][marks[-1]] = 1.0
			if round_:
				soft += piece
				for e in {e for v in piece for e in v.link_edges}:
					e[crease] = 0.5 if len(e.link_faces) == 2 and e.calc_face_angle() > 1.3 else 0.0  # lenses keep a flat face
		bmesh.ops.delete(weld, geom=gone, context='VERTS')
		soft = set(soft)
		weld.verts.index_update()
		bits = []
		for keep in (False, True):  # blocks get bevelled corners first; round pieces are only subdivided
			half = weld.copy()
			half.verts.ensure_lookup_table()
			bmesh.ops.delete(half, geom=[half.verts[v.index] for v in weld.verts if (v in soft) != keep], context='VERTS')
			bmesh.ops.dissolve_limit(half, angle_limit=0.02, verts=half.verts, edges=half.edges, delimit={'UV'})  # merge triangles into whole sides, per colour
			mesh = ob.data.copy()
			half.to_mesh(mesh)
			half.free()
			ob.data = mesh
			if keep:
				mod = [ob.modifiers.new("round", 'SUBSURF')]
				mod[0].levels = 2 if "head" in ob.name else 1
			else:
				mod = [ob.modifiers.new("bevel", 'BEVEL'), ob.modifiers.new("smooth", 'SUBSURF'), ob.modifiers.new("normals", 'WEIGHTED_NORMAL')]  # only the corners are rounded
				mod[1].levels = int("head" in ob.name)
				mod[0].width, mod[0].segments, mod[0].limit_method, mod[0].angle_limit = (0.04, 2, 'ANGLE', 0.8) if "head" in ob.name else (0.044, 4, 'ANGLE', 0.8)
			for i, m in enumerate(mod):
				ob.modifiers.move(len(ob.modifiers) - 1, i)  # before the armature
			bits.append(bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()), preserve_all_data_layers=True, depsgraph=bpy.context.evaluated_depsgraph_get()))
			for m in mod:
				ob.modifiers.remove(m)
			for q in bits[-1].polygons:
				q.use_smooth = True
		weld.free()
		done = bits[0]
		ob.data = done
		done.materials.clear()
		bm = bmesh.new()
		bm.from_mesh(done)
		bm.from_mesh(bits[1])
		uv = bm.loops.layers.uv[0]
		faces = []
		for f in bm.faces:  # bevel faces take one side's colour whole
			key = Counter(cell(l[uv].uv) for l in f.loops).most_common(1)[0][0]
			for l in f.loops:
				l[uv].uv.x = min(max(l[uv].uv.x, key[0] / 8 + 0.004), (key[0] + 1) / 8 - 0.004)
				l[uv].uv.y = 1 - min(max(1 - l[uv].uv.y, key[1] / 4 + 0.004), (key[1] + 1) / 4 - 0.004)
			faces.append((f, key, ob.matrix_world @ f.calc_center_median()))
		parts["head" if "head" in ob.name else "body"] = (ob, bm, faces)
	head, body = parts["head"][2], parts["body"][2]
	# skin colour: what two of the ears, face and hands agree on
	votes = [most([x for x in head if abs(x[2].x) > 0.2]), most([x for x in head if x[2].y < -0.1 and 0.45 < x[2].z < 0.56]), most([x for x in body if abs(x[2].x) > 0.33])]
	skin = next((v for v in votes if votes.count(v) > 1), votes[0])
	hair = most(head, (skin,))
	top = most([x for x in body if x[2].z > 0.26 and abs(x[2].x) < 0.26], (skin,))
	bottoms = most([x for x in body if 0.08 < x[2].z < 0.2 and abs(x[2].x) < 0.17], (skin,))
	for name, (ob, bm, faces) in parts.items():
		what = bm.loops.layers.uv.new("what")
		dl, torso = bm.verts.layers.deform.active, ob.vertex_groups["torso"].index
		slots = {v: next((k for k, g in enumerate(marked[name][:-1]) if v[dl].get(g, 0) > 0.5), 0) for v in bm.verts}
		skirt = {v for v in bm.verts if v[dl].get(marked[name][-1], 0) > 0.5}
		main = {k: most([x for x in faces if slots[x[0].verts[0]] == k]) for k in (3, 8)}  # the main colour of a hat or extra
		for v in bm.verts:
			for g in marked[name]:
				if g in v[dl]:
					del v[dl][g]
		for v in bm.verts:  # each vertex rides one bone, with full weight
			near = [g for u in [v] + [e.other_vert(v) for e in v.link_edges] for g, x in u[dl].items() if x > 0]
			g = ob.vertex_groups["head"].index if name == "head" else max(v[dl].items(), key=lambda g: g[1])[0] if v[dl] and max(v[dl].values()) > 0 else near[0] if near else torso
			v[dl].clear()
			v[dl][g] = 1.0
		for f, key, c in faces:
			slot = slots[f.verts[0]]
			if name == "head":
				beard = key != skin and (c.y < -0.17 and c.z < 0.46 or c.y < -0.1 and c.z < 0.395)  # in front of or under the face
				kind = 1 if key == skin else 2 if beard or key == hair and not (c.y < -0.12 and c.z < 0.53) else 0  # eyes and mouths keep the hair's swatch
			else:
				kind = 5 if slots[f.verts[0]] == 7 and key != bottoms else 1 if key == skin else 4 if f.verts[0] in skirt else 3 if key == top and (c.z >= 0.2 or bottoms != top) else 4 if key == bottoms and c.z < 0.26 and abs(c.x) < 0.2 else 0
			if slot in (1, 2):  # one colour throughout
				kind = 2 if slot == 1 else 7
			if slot in (3, 8):  # trim keeps its colour
				kind = slot + 5 if key == main[slot] else 0
			if slot == 5 and key == skin and abs(c.x) < 0.12 and c.z > 0.27:  # closes the neck opening
				kind = 3
				for l in f.loops:  # takes the top's swatch
					at = bm.loops.layers.uv[0]
					l[at].uv = ((top[0] + l[at].uv.x * 8 % 1) / 8, 1 - (top[1] + (1 - l[at].uv.y) * 4 % 1) / 4)
			for l in f.loops:
				l[what].uv = (kind, slot)
		bm.to_mesh(ob.data)
		bm.free()
		whole(ob, (1, 2, 3, 4) if name == "head" else (8,))
	name = os.path.basename(path).replace("character-", "mini-")
	for o in [o for o in bpy.context.scene.objects if o.type == 'MESH' and not o.parent]:
		bpy.data.objects.remove(o)
	bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name), export_format='GLB', export_animations=False)
	print(name, "skin", skin, "hair", hair, "top", top, "bottoms", bottoms, "triangles", sum(len(p.vertices) - 2 for ob, _, _ in parts.values() for p in ob.data.polygons))
