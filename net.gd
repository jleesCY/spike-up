extends Node3D
# The net set: five rim pieces on legs, and a see-through net that dimples under the ball.

const Ball := preload("res://ball.gd")
const Art := preload("res://art.gd")
const Settings := preload("res://settings.gd")
const SPRING := 900.0  # stiffness of the released net's wobble
const DAMP := 12.0

# The dimple: a point load on a circular membrane tied at radius a.
const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec2 at;
uniform float sag;
uniform float a;
uniform float c;
uniform vec3 cord_colour : source_color;
varying vec2 p;

void vertex() {
	p = VERTEX.xz;
	float d = max(distance(p, at), c);
	float w = log(a * d / sqrt(a * a * a * a - 2.0 * a * a * dot(p, at) + dot(p, p) * dot(at, at))) / log(a * c / (a * a - dot(at, at)));
	VERTEX.y -= sag * clamp(w, 0.0, 1.0);
}

void fragment() {
	float r = length(p);
	if (r > a) discard;
	vec2 g = vec2(p.x + p.y, p.x - p.y) / 0.11;  // the weave
	vec2 f = abs(fract(g) - 0.5);
	vec2 px = max(fwidth(g), 0.001);  // smoothed over a pixel, against shimmer
	vec2 l = clamp((0.2 - f) / px + 0.5, 0.0, 1.0);
	float cord = smoothstep(a - 0.1, a - 0.085, r);
	ALBEDO = cord_colour;
	ALPHA = max(max(max(l.x, l.y), cord), 0.1);
}
"""

var at := Vector2.ZERO
var sag := 0.0
var vel := 0.0
var held := false
var cloth := ShaderMaterial.new()
var ring: MeshInstance3D
var black: Array[MeshInstance3D] = []  # legs, joints and hooks


func _ready() -> void:
	var top := Ball.NET_TOP
	var mid := Ball.NET_R - Ball.RIM / 2
	var rim := TorusMesh.new()
	rim.inner_radius = Ball.NET_R - Ball.RIM
	rim.outer_radius = Ball.NET_R
	ring = Art.part(self, rim, Color.WHITE, Vector3(0, top, 0), Vector3.ONE, 0.012)
	for k in 5:
		var leg := Node3D.new()  # local +x points outward
		leg.rotation.y = k * TAU / 5 + 0.3
		add_child(leg)
		# joint between two rim pieces and a leg
		var joint := Art.part(leg, Art.tube(Ball.RIM / 2 + 0.014, 0.16), Color.WHITE, Vector3(mid, top, 0))
		joint.rotation.x = PI / 2
		var pole := Art.part(leg, Art.pill(0.028, top + 0.04), Color.WHITE, Vector3(mid + 0.04, top / 2, 0))
		pole.rotation.z = atan(0.08 / top)
		black.append_array([joint, pole, Art.part(leg, Art.ball(0.05), Color.WHITE, Vector3(mid + 0.08, 0.02, 0), Vector3(1, 0.5, 1))])
	for k in 25:  # hooks, five to a rim piece
		var hook := Art.part(self, Art.box(0.05, 0.02, 0.03), Color.WHITE, Vector3(Ball.NET_R - Ball.RIM - 0.01, top, 0).rotated(Vector3.UP, (k + 0.5) * TAU / 25 + 0.3))
		hook.rotation.y = (k + 0.5) * TAU / 25 + 0.3
		black.append(hook)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 2 * Ball.NET_A
	plane.subdivide_width = 47
	plane.subdivide_depth = 47
	cloth.shader = Shader.new()
	cloth.shader.code = SHADER
	cloth.set_shader_parameter("a", Ball.NET_A)
	cloth.set_shader_parameter("c", Ball.CONTACT)
	plane.material = cloth
	var net := MeshInstance3D.new()
	net.mesh = plane
	net.position.y = top
	net.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(net)


# Applies the chosen colours.
func repaint() -> void:
	ring.mesh.material.albedo_color = Settings.colour("gear_net_rim", Color.WHITE)
	cloth.set_shader_parameter("cord_colour", Settings.colour("gear_net_cords", Color.WHITE).darkened(0.3))
	for part in black:
		part.mesh.material.albedo_color = Settings.colour("gear_net_legs", Color.WHITE)


# Presses the net down by depth at this spot; call every frame while it lasts.
func press(xz: Vector2, depth: float) -> void:
	at = xz.limit_length(Ball.NET_A - Ball.CONTACT)  # the whole contact patch stays inside the rim
	sag = clampf(depth, 0.0, Ball.NET_TOP - 0.02)
	vel = 0.0
	held = true


func _process(dt: float) -> void:
	if not held:  # released: a damped wobble back to flat
		vel += (-SPRING * sag - DAMP * vel) * minf(dt, 0.03)
		sag += vel * minf(dt, 0.03)
	held = false
	cloth.set_shader_parameter("at", at)
	cloth.set_shader_parameter("sag", sag)
