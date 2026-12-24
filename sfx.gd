extends Object
# Every sound effect: assets/sounds/<sound>_0, <sound>_1 ... up to _9, as wav, ogg or mp3.

const NAMES := ["bump", "spike", "smash", "serve", "net", "slam", "pocket", "rim", "struck", "ground", "step_grass", "step_sand", "step_gym", "jump", "land_grass", "land_sand", "land_gym", "dive", "flop_grass", "flop_sand", "flop_gym", "toss", "hover", "click", "whistle", "kickoff"]


# Each sound's takes, played at random with slight pitch and volume variation.
static func all() -> Dictionary:
	var out := {}
	for name in NAMES:
		var takes := AudioStreamRandomizer.new()
		takes.random_pitch = 1.03 if name in ["whistle", "kickoff"] else 1.07
		takes.random_volume_offset_db = 1.5
		for i in 10:
			for ext in ["wav", "ogg", "mp3"]:
				var path := "res://assets/sounds/%s_%d.%s" % [name, i, ext]
				if ResourceLoader.exists(path):
					takes.add_stream(-1, load(path))
		if takes.streams_count > 0:
			out[name] = takes
	return out
