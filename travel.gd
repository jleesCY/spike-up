extends ColorRect
# The home page's environment menu. Closing it goes to the place shown.

signal chosen(map: int)

const Settings := preload("res://settings.gd")
const Chooser := preload("res://chooser.gd")

var pick: Chooser
var card := PanelContainer.new()
var done := Button.new()
var back: Control  # what had the focus before


func _init(places: Array) -> void:
	pick = Chooser.new(places)
	color = Color(0.05, 0.06, 0.14, 0.6)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	centre.add_child(card)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 14)
	card.add_child(list)
	list.add_child(pick.title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	list.add_child(row)
	pick.frame.custom_minimum_size = Vector2(624, 351)
	row.add_child(pick.turner(-1))
	row.add_child(pick.frame)
	row.add_child(pick.turner(1))
	list.add_child(pick.times)
	done.text = "Done"
	done.custom_minimum_size = Vector2(220, 54)
	done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	Settings.tinted(done, Settings.GREEN)
	done.pressed.connect(close)
	list.add_child(done)
	gui_input.connect(func(e: InputEvent): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: close())


func open(at: int) -> void:
	pick.begin(at)
	visible = true
	Settings.asking = true
	back = get_viewport().gui_get_focus_owner()
	focus_behind(Control.FOCUS_BEHAVIOR_DISABLED)
	Settings.pop(card)
	done.grab_focus()


func close() -> void:
	visible = false
	Settings.asking = false
	focus_behind(Control.FOCUS_BEHAVIOR_INHERITED)
	if is_instance_valid(back) and back.is_visible_in_tree():
		back.grab_focus()
	chosen.emit(pick.map)


# Whether the keys can reach the page behind.
func focus_behind(how: Control.FocusBehaviorRecursive) -> void:
	for c in get_parent().get_children():
		if c != self:
			c.focus_behavior_recursive = how


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
