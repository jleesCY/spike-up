extends ColorRect
# A yes-or-no question over the screen. The safe answer has the focus, and Esc gives it.

const Settings := preload("res://settings.gd")

var card := PanelContainer.new()
var answers := HBoxContainer.new()
var back: Control  # what had the focus before


func _init(question: String, no: String, yes: String, act: Callable) -> void:
	color = Color(0.05, 0.06, 0.14, 0.6)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	centre.add_child(card)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 22)
	card.add_child(list)
	list.add_child(Settings.ribbon(question, 34))
	answers.add_theme_constant_override("separation", 14)
	answers.alignment = BoxContainer.ALIGNMENT_CENTER
	list.add_child(answers)
	for answer in [[no, Settings.GREEN, hide], [yes, Settings.RED, func(): hide(); act.call()]]:
		var b := Button.new()
		b.text = answer[0]
		b.custom_minimum_size = Vector2(170, 56)
		Settings.tinted(b, answer[1])
		b.pressed.connect(answer[2])
		answers.add_child(b)
	for k in 2:  # focus stays between the two answers
		var b := answers.get_child(k)
		var other := b.get_path_to(answers.get_child(1 - k))
		for way in ["focus_neighbor_left", "focus_neighbor_right", "focus_neighbor_top", "focus_neighbor_bottom", "focus_next", "focus_previous"]:
			b.set(way, other)
	visibility_changed.connect(func():
		Settings.asking = visible
		if visible:
			back = get_viewport().gui_get_focus_owner()
			Settings.pop(card)
			answers.get_child(0).grab_focus()
		elif is_instance_valid(back) and back.is_visible_in_tree():
			back.grab_focus())


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		hide()
