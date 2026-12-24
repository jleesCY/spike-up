extends CanvasLayer
# The pause menu: resume, restart, settings, or leave for the home page.

signal picked(what: String)  # "restart", "settings", "home"

const Settings := preload("res://settings.gd")
const Ask := preload("res://ask.gd")

var first: Button
var card := PanelContainer.new()
# asked when there is a score to lose
var sure := {
	"restart": Ask.new("Restart the match?", "Keep playing", "Restart", leave.bind("restart")),
	"home": Ask.new("Leave the match?", "Keep playing", "Leave", leave.bind("home")),
	"quit": Ask.new("Quit the game?", "Keep playing", "Quit", leave.bind("quit")),
}
var from_settings := false  # the settings were opened from here


func _ready() -> void:
	layer = 99
	visible = false
	process_mode = PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = Settings.make_theme()
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.06, 0.14, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(mid)
	mid.add_child(card)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	card.add_child(list)
	list.add_child(Settings.ribbon("Paused", 38))
	for row in [["Resume", "Back to the game (Esc)", ""], ["Restart", "From the first serve, 0 : 0", "restart"], ["Settings", "Sound, camera, display and controls", "settings"], ["Home", "Leave for the home page", "home"], ["Quit game", "Close the game", "quit"]]:
		var b := Button.new()
		b.text = row[0]
		b.tooltip_text = row[1]
		b.custom_minimum_size = Vector2(320, 56)
		b.pressed.connect(pick.bind(row[2]))
		list.add_child(b)
	first = list.get_child(1)
	first.add_theme_stylebox_override("normal", Settings.block(Settings.GREEN))
	for what in sure:
		root.add_child(sure[what])
	Settings.juice(root)


func toggle() -> void:
	visible = not visible
	get_tree().paused = visible
	if visible:
		first.grab_focus()
		Settings.pop(card)
		for b in first.get_parent().get_children():
			Settings.pop(b, 0.1 + 0.05 * b.get_index())


func pick(what: String) -> void:
	if sure.has(what) and not get_parent().freeplay and not get_parent().over:
		sure[what].show()
	else:
		leave(what)


# Closes the menu and reports the choice.
func leave(what: String) -> void:
	if what == "quit":
		get_tree().quit()
		return
	from_settings = what == "settings"
	toggle()
	if what != "":
		picked.emit(what)


# The settings have closed: comes back if they were opened from here.
func settings_closed() -> void:
	if from_settings:
		from_settings = false
		toggle()
