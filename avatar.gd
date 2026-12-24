extends SubViewport
# A head-and-shoulders picture of one character, redrawn when their look changes. Face shows it in a round frame.

const Settings := preload("res://settings.gd")

var who: Node3D  # the character pictured
var shirt := Color.WHITE  # their team's colour
var seen := []  # the look in the current picture
var model := MeshInstance3D.new()
var cam := Camera3D.new()


func _init() -> void:
	size = Vector2i(128, 128)
	own_world_3d = true
	transparent_bg = true
	render_target_update_mode = UPDATE_DISABLED
	process_mode = PROCESS_MODE_ALWAYS
	add_child(model)
	cam.fov = 13
	cam.position = Vector3(0, 0.52, 2.3)
	add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, 0.5, 0)
	sun.light_energy = 0.6
	add_child(sun)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color.WHITE
	air.environment.ambient_light_energy = 0.55
	add_child(air)


# The look as dressed now: mesh, shirt colour and dressing count.
func look() -> Array:
	var shown: MeshInstance3D = who.vis.shown
	return [shown.mesh, shirt, who.vis.dressed_at]


func _process(_dt: float) -> void:
	var now := look()
	if now == seen or now[0] == null:
		return
	seen = now
	model.mesh = now[0]
	if model.material_override == null:
		model.material_override = who.vis.shown.material_override.duplicate()
	who.vis.paint_as(model.material_override, who.wear, shirt)
	render_target_update_mode = UPDATE_ONCE


# A round frame with an avatar's picture in it; `lit` rings it in yellow.
class Face extends Panel:
	var px: int
	var pic := TextureRect.new()
	var colour: Color:
		set(to):
			if to != colour:
				colour = to
				frame()
	var lit := false:
		set(on):
			if on != lit:
				lit = on
				frame()

	func _init(texture: Texture2D, on: Color, wide := 44) -> void:
		px = wide
		colour = on
		frame()
		clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pic.texture = texture
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pic)

	func frame() -> void:
		custom_minimum_size = Vector2.ONE * px
		var ring := Settings.box(colour.lightened(0.55), Settings.YELLOW if lit else colour, 999, 0)
		ring.set_border_width_all(5 if lit else 3)
		add_theme_stylebox_override("panel", ring)
