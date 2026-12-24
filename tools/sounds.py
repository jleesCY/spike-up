# Mixes the game's sound effects from recordings (listed in assets/sounds/CREDITS.txt).
# blender --background --python tools/sounds.py -- <folder for the downloaded recordings> <assets/sounds>
# Blender is used for its Python, numpy and audio reader. hover and click are not made here.
import aud, numpy as np, os, sys, urllib.parse, urllib.request, wave

RATE = 44100
VCSL = "https://raw.githubusercontent.com/sgossner/VCSL/master/"
SONIC = "https://raw.githubusercontent.com/sonic-pi-net/sonic-pi/dev/etc/samples/"
STRUCK, SKINS = "Idiophones/Struck Idiophones/", "Membranophones/Struck Membranophones/"
FROM = {  # short name: its folder and file name prefix
	"BallWhistle": "Aerophones/Edge-blown Aerophones/Ball Whistle/Main_", "OceanDrum": "Membranophones/Other Membranophones/Ocean Drum/",
	"Bongo": SKINS + "Bongos/", "Conga": SKINS + "Conga/", "Quinto": SKINS + "Conga/", "Tumba": SKINS + "Conga/", "Darbuka": SKINS + "Darbuka/",
	"HDrum": SKINS + "Frame Drum/", "TomH": SKINS + "Tom 1/Mallet/", "TomL": SKINS + "Tom 2/Mallet/",
	"Cabasa": STRUCK + "Cabasa/", "Cajon": STRUCK + "Cajon/", "SoloClap": STRUCK + "Claps/", "slapstick": STRUCK + "Slapstick/",
	"LShaker": STRUCK + "Shaker, Large/", "wood": STRUCK + "Woodblock/",
}

ARCHIVE = "https://archive.org/download/"
LONG = {  # long recordings: "name@second" is the sound starting there
	"slaps": ARCHIVE + "Designers-Choice-Collection-Human/HUMAN/SKIN/HMNSkin-Blue Snowball Microphone, CU_Claps, Slaps, Multiple_Nicholas Judy_TDC.wav",
	"stings": ARCHIVE + "Red_Library_Fights/R15-17-Series of Slaps.wav",
	"grass": ARCHIVE + "designers-choice-complete/FOOTSTEPS/HUMAN/FEETHmn-MCU_Footsteps, On Grass_The Designer's Choice_GNRL2.wav",
	"dirt": ARCHIVE + "Red_Library_Footsteps_4/R19-19-Slow Footsteps Deep Dirt.wav",
	"fall": ARCHIVE + "Designers-Choice-Collection-Fight/FIGHT/BODYFALL/FGHTBf-Samsung Galaxy Smartphone, CU_Bodyfall, On Grass_Nicholas Judy_TDC.wav",
}
whole = {}


def load(name):
	name, _, start = name.partition("@")
	if name in LONG:
		url = urllib.parse.quote(LONG[name], safe=":/")
	elif name.startswith("sp_"):
		url = SONIC + name[3:] + ".flac"
	else:
		url = VCSL + urllib.parse.quote(next(FROM[k] for k in FROM if name.startswith(k)) + name + ".wav")
	path = os.path.join(raw, name + os.path.splitext(url)[1])
	if not os.path.exists(path):
		urllib.request.urlretrieve(url, path)
	if path not in whole:
		sound = aud.Sound(path)
		whole[path] = sound.data().mean(axis=1).astype(float), sound.specs[0]
	x, rate = whole[path]
	if start:
		x = x[int(float(start) * rate):][:int(0.6 * rate)]
	if rate != RATE:
		x = np.interp(np.arange(0, len(x), rate / RATE), np.arange(len(x)), x)
	x = x[max(np.argmax(abs(x) > abs(x).max() * 0.05) - 40, 0):]  # trim the silence before it
	return x / abs(x).max()


def through(x, f):  # applies a filter given as its frequency response, without pre-ringing
	n = 2 * len(x)
	return np.fft.irfft(np.fft.rfft(x, n) * f(np.fft.rfftfreq(n, 1 / RATE)), n)[:len(x)]


def low(x, hz):  # low-pass
	return through(x, lambda f: 1 / (1 + 1.414j * (f / hz) - (f / hz) ** 2))


def high(x, hz):  # high-pass
	return through(x, lambda f: -(f / hz) ** 2 / (1 + 1.414j * (f / hz) - (f / hz) ** 2))


# One recording in a mix. pitch: 2 is an octave up; bend: how much higher (or, negative, lower) it starts;
# hold: seconds until it has died to a third.
def play(name, gain, pitch=1.0, hold=None, lo=None, hi=None, at=0.0, bend=0.0, slow=0.04, rise=0.0):
	x = load(name)
	if lo:
		x = low(x, lo)
	if hi:
		x = high(x, hi)
	t = np.arange(int(min(len(x) / RATE, 3) * RATE)) / RATE
	where = (t + bend * slow * (1 - np.exp(-t / slow))) * pitch * RATE
	x = np.interp(where, np.arange(len(x)), x, right=0)
	if hold:
		x = x * np.exp(-t / hold)
	if rise:
		x = x * np.minimum(t / rise, 1) ** 2
	return np.concatenate([np.zeros(int(at * RATE)), x / abs(x).max() * gain])


# A smooth note sliding from one pitch to another. wobble: vibrato depth.
def pop(start, end, hold, gain, slide=0.03, wobble=0.0, at=0.0):
	t = np.arange(int(7 * hold * RATE)) / RATE
	f = (end + (start - end) * np.exp(-t / slide)) * (1 + wobble * np.sin(2 * np.pi * 17 * t) * np.exp(-t / 0.08))
	turn = 2 * np.pi * np.cumsum(f) / RATE
	x = (np.sin(turn) + 0.22 * np.sin(2 * turn) * np.exp(-t / (hold / 2)) + 0.08 * np.sin(3 * turn) * np.exp(-t / (hold / 4))) * np.exp(-t / hold) * np.minimum(t / 0.002, 1)
	return np.concatenate([np.zeros(int(at * RATE)), x / abs(x).max() * gain])


def mix(*layers):
	out = np.zeros(max(map(len, layers)))
	for l in layers:
		out[:len(l)] += l
	return out


def loudness(x):  # A-weighted loudness of the loudest 60 ms, in dB
	def a(f):
		return 1.259 * 12194 ** 2 * f ** 4 / ((f ** 2 + 20.6 ** 2) * np.sqrt((f ** 2 + 107.7 ** 2) * (f ** 2 + 737.9 ** 2)) * (f ** 2 + 12194 ** 2))
	y = through(np.concatenate([x, np.zeros(2646)]), a) ** 2
	return 10 * np.log10(np.convolve(y, np.ones(2646) / 2646, "valid").max() + 1e-12)


def save(name, x, level):
	if not name.startswith(("whistle", "kickoff")):  # these stay clean
		x = np.tanh(1.6 * x / abs(x).max())  # light compression
	x = high(x, 45)
	x *= 10 ** ((level - loudness(x)) / 20)
	over = abs(x).max() / 0.89
	if over > 1:  # soft limiting
		x = 0.89 * np.tanh(x / 0.89)
	x = x[:np.where(abs(x) > abs(x).max() * 0.002)[0][-1] + 1]
	tail = min(len(x), 900)
	x[-tail:] *= np.linspace(1, 0, tail)
	with wave.open(os.path.join(out, name + ".wav"), "wb") as w:
		w.setparams((1, 2, RATE, 0, "NONE", ""))
		w.writeframes((x * 32767).astype("<i2").tobytes())
	print("%-10s %.2f s, %5.1f dB loud, peak %.2f%s" % (name, len(x) / RATE, loudness(x), abs(x).max(), ", peaks rounded %.1f dB" % (20 * np.log10(over)) if over > 1 else ""))


def whistle(length):  # shortened to `length` seconds, keeping its start and end
	x = high(load("BallWhistle_Long-001"), 500)
	stop, join = 0.86 - length / 2, 0.03
	a, b = int(length / 2 * RATE), int(stop * RATE)
	n = int(join * RATE)
	fade = np.linspace(0, 1, n)
	return np.concatenate([x[:a], x[a:a + n] * np.sqrt(1 - fade) + x[b:b + n] * np.sqrt(fade), x[b + n:]])


# A hand slap with a little of the ball under it. weight: 0 a tap, 1 a smash.
def slap(clap, sting, r, pitch, weight):
	return mix(play(f"slaps@{clap - 0.01}", 1.0, pitch, 0.09, 9000, 250), play(f"stings@{sting - 0.01}", 0.25 + 0.4 * weight, 0.95 * pitch, 0.05 + 0.06 * weight, hi=300),
		play(f"BongoH_HitMuted1_v3_rr{r}_Mid", 0.3 + 0.1 * weight, 0.9 * pitch, 0.04, bend=0.25))


def step(ground, gain, thud, r):  # a ground sound with a soft heel
	return mix(ground * gain, play(f"Cajon_hit3_p_rr{r}", thud, 1.4, 0.04, 900))


# Surface sounds, and the body's own soft thud.
def blades(second, gain, hold, at=0.0, rise=0.008):
	return play(f"grass@{second}", gain, 0.85, hold, 5500, 350, at, rise=rise)


def grains(second, gain, hold, at=0.0, rise=0.004):
	return play(f"dirt@{second}", gain, 1.05, hold, 4500, 300, at, rise=rise)


def boards(r, gain, pitch, at=0.0):
	return mix(play(f"Cajon_hit1_mp_rr{r}", gain, pitch, 0.05, 2500, 160, at), play(f"wood_click3_vl{r}", 0.5 * gain, 0.32 * pitch, 0.03, 3000, 200, at))


def soft(r, gain, at=0.0):
	return play(f"Cajon_hit3_p_rr{r}", gain, 1.5, 0.04, 1000, 160, at)


# For each sound: its level and takes.
def all_of_them():
	two = [1, 2]
	return {
		"bump": (LEVEL["bump"], [mix(slap(c, 2.96, r, 0.62, 0) * 0.6, play(f"Bongo{d}_HitMuted{m}_v3_rr{r}_Mid", 0.7, p, 0.05, 3500, bend=-0.12), pop(380 * p, 620 * p, 0.05, 0.42))
			for d, m, p, c in [("L", 2, 1.15, 8.32), ("H", 1, 0.8, 22.07)] for r in two]),  # off the forearms: round, with a soft slap
		"spike": (LEVEL["spike"], [mix(slap(c, t, r, 0.9, 0.3), pop(620 + 30 * r, 360 + 20 * r, 0.035, 0.5, 0.007)) for c, t, r in [(2.17, 1.8, 1), (9.37, 2.96, 2), (12.37, 4.12, 1), (24.02, 5.24, 2)]]),
		"smash": (LEVEL["smash"], [mix(slap(c, t, r, 0.78, 1), pop(560 + 30 * r, 290 + 15 * r, 0.045, 0.6, 0.007), pop(260, 130, 0.05, 0.5, 0.01)) for c, t, r in [(4.24, 5.24, 1), (14.39, 1.8, 2), (28.66, 2.96, 1), (33.36, 4.12, 2)]]),
		"serve": (LEVEL["serve"], [mix(slap(c, t, r, 0.84, 0.7), play("sp_perc_swash", 0.2, 1.5, hi=300, at=0.02), pop(600 + 30 * r, 325 + 20 * r, 0.04, 0.55, 0.007)) for c, t, r in [(3.18, 1.8, 1), (18.26, 5.24, 2), (38.11, 2.96, 1)]]),
		"net": (LEVEL["net"], [mix(play(f"TomH_HitM_v4_rr{r}_Mid", 1.0, p, 0.08, 1500), play(f"Darbuka_1_hit_vl2_rr{r}", 0.35, 1.2 * p, 0.06), play(f"Cabasa1_Hit_rr{r}_Mid", 0.12, 0.6, 0.04, 6000), pop(400 * p, 290 * p, 0.055, 0.7, 0.01))
			for p in [1.12, 1.0] for r in two]),  # taut net, with rattling hooks
		"slam": (LEVEL["slam"], [mix(play(f"TomL_HitM_v4_rr{r}_Mid", 0.8, 1.15 * p, 0.09, 2200, 140), play(f"Darbuka_1_hit_vl2_rr{r}", 0.7, 0.9 * p, 0.08, hi=200), play(f"Cabasa1_Hit_rr{r}_Mid", 0.3, 0.55, 0.1, 6000), play(f"Cabasa1_Hit_rr{3 - r}_Mid", 0.15, 0.5, 0.08, 5000, at=0.07), pop(420 * p, 225 * p, 0.09, 0.8, 0.01))
			for p in [1.0, 0.92] for r in two]),  # a fast smash on the net: deeper, longer, more rattle
		"pocket": (LEVEL["pocket"], [mix(play(f"TomL_HitM_v4_rr{r}_Mid", 1.0, 1.1, 0.12, 1200), play(f"TomH_HitM_v3_rr{r}_Mid", 0.45, 1.1, 0.08, 1500, at=0.13), play(f"Cabasa1_Hit_rr{r}_Mid", 0.15, 0.5, lo=5000), play(f"Cabasa1_Hit_rr{3 - r}_Mid", 0.08, 0.5, lo=5000, at=0.13), pop(300 + 20 * r, 210 + 15 * r, 0.08, 0.7, 0.012), pop(380 + 20 * r, 280 + 15 * r, 0.05, 0.4, 0.012, at=0.13))
			for r in two]),  # near the rim: two bounces
		"rim": (LEVEL["rim"], [mix(play(f"wood_click3_vl{1 + r % 2}", 0.8, p, 0.05), play(f"Cajon_hit1_fff_rr{r}", 0.8, 1.3, 0.05), play(f"BongoH_HitMuted1_v2_rr{r}_Mid", 0.5, 0.9, 0.05), pop(1900 * p / 0.55, 1750 * p / 0.55, 0.06, 0.3), pop(3100 * p / 0.55, 2900 * p / 0.55, 0.035, 0.12))
			for p in [0.52, 0.58] for r in two]),  # hard plastic
		"struck": (LEVEL["struck"], [mix(play(f"Cajon_hit2_f_rr{r}", 1.0, 0.95), play(f"HDrumL_HitMuted_v3_rr{r}_Sum", 0.7, 1.2, 0.1), play("SoloClap_vl3", 0.4, 0.6, lo=1800), play(f"BongoL_HitMuted2_v3_rr{r}_Mid", 0.6, 0.7, 0.12, 1500, at=0.01, bend=0.7, slow=0.08), pop(640 + 40 * r, 300, 0.08, 0.5, 0.06))
			for r in two] ),  # a ball to the body
		"ground": (LEVEL["ground"], [mix(play(f"Conga_HitN_v3_rr{r}_Sum", 1.0, p, 0.07, bend=0.3), play(f"BongoL_HitMuted2_v2_rr{r}_Mid", 0.4, 0.9, 0.05), play(f"Cajon_hit3_mp_rr{r}", 0.6), play(f"LShaker_Hit_rr{r}_Mid", 0.12, 0.6, 0.05, 3000), pop(520 * p, 330 * p, 0.045, 0.5, 0.02))
			for p in [1.0, 1.12] for r in two]),  # the ball on the ground
		"step_grass": (LEVEL["step_grass"], [step(play(f"grass@{at}", 1.0, 0.85, 0.08, 5500, 400, rise=0.008), 1.0, 0.28, 1 + i % 2) for i, at in enumerate([0.0, 0.51, 2.19, 2.78, 6.05, 6.62])]),
		"step_sand": (LEVEL["step_sand"], [step(mix(play(f"dirt@{at}", 1.0, 1.15, 0.045, 5000, 350), play(f"LShaker_Shake1D_rr{2 + i % 2}_Mid", 0.35, 0.6, 0.03, 4500, 400)), 1.0, 0.3, 1 + i % 2)
			for i, at in enumerate([0.84, 3.73, 4.82, 5.86, 10.0, 18.24])]),
		"step_gym": (LEVEL["step_gym"], [mix(play(f"wood_click3_vl{1 + i % 2}", 0.6, p, 0.03, 3000), play(f"Cajon_hit1_mp_rr{1 + i % 2}", 1.0, 1.5 * p / 0.42, 0.05, 2500, 120), play("slaps@16.39", 0.12, 0.7, 0.02, 4000))
			for i, p in enumerate([0.38, 0.42, 0.45, 0.4])]),  # boards
		"jump": (LEVEL["jump"], [mix(play("sp_perc_swash", 1.0, 1.5 + 0.15 * r, 0.07, hi=500), pop(300 + 20 * r, 640 + 50 * r, 0.05, 0.45, 0.05))
			for r in two]),  # air and a rising note
		# two feet landing
		"land_grass": (LEVEL["land_grass"], [mix(blades(a, 1.0, 0.07), blades(b, 0.7, 0.07, 0.035), soft(r, 0.4)) for r, a, b in [(1, 2.19, 0.51), (2, 2.78, 6.62)]]),
		"land_sand": (LEVEL["land_sand"], [mix(grains(a, 1.0, 0.07), grains(b, 0.7, 0.07, 0.04), soft(r, 0.3)) for r, a, b in [(1, 0.84, 4.82), (2, 3.73, 10.0)]]),
		"land_gym": (LEVEL["land_gym"], [mix(boards(r, 1.0, 1.25), boards(3 - r, 0.6, 1.4, 0.03)) for r in two]),
		"dive": (LEVEL["dive"], [play("sp_perc_swash", 1.0, 1.0 + 0.1 * r, hi=250) for r in two]),  # air
		# belly landing, a smaller bounce, and a slide
		"flop_grass": (LEVEL["flop_grass"], [mix(soft(r, 0.8), blades(a, 0.7, 0.08), soft(3 - r, 0.3, 0.13), blades(3.92, 0.8, 0.14, 0.05, 0.05), blades(b, 0.6, 0.12, 0.15, 0.05)) for r, a, b in [(1, 6.62, 5.02), (2, 2.78, 6.08)]]),
		"flop_sand": (LEVEL["flop_sand"], [mix(soft(r, 0.7), grains(a, 0.7, 0.08), soft(3 - r, 0.25, 0.13), grains(19.64, 0.8, 0.08, 0.05, 0.05), grains(b, 0.6, 0.06, 0.14, 0.04)) for r, a, b in [(1, 0.84, 21.44), (2, 3.73, 15.3)]]),
		"flop_gym": (LEVEL["flop_gym"], [mix(boards(r, 1.0, 1.0), play(f"slaps@{c}", 0.25, 0.7, 0.03, 4000, 300), boards(3 - r, 0.4, 1.15, 0.13), play("sp_perc_swash", 0.6, 0.8, 0.16, 2200, 350, at=0.04, rise=0.04))
			for r, c in [(1, 36.98), (2, 41.37)]]),  # hands, chest and shirt
		"toss": (LEVEL["toss"], [mix(play(f"BongoL_HitMuted2_v2_rr{r}_Mid", 0.7, 1.15, 0.05, 1800, bend=-0.15), play("SoloClap_vl1", 0.25, 0.6, lo=1500), play("sp_perc_swash", 0.5, 1.6 + 0.2 * r, hi=400), pop(420, 760 + 60 * r, 0.05, 0.4, 0.05))
			for r in two]),
		"whistle": (LEVEL["whistle"], [whistle(0.3), whistle(0.36)]),  # a point
		"kickoff": (LEVEL["whistle"], [whistle(1.2), whistle(1.3)]),  # the match start
	}


LEVEL = {  # level of each sound, in dB as `loudness` measures it
	"bump": -19, "spike": -15, "smash": -12.5, "serve": -14, "net": -18, "slam": -15, "pocket": -18, "rim": -18, "struck": -18.5, "ground": -22,
	"step_grass": -33.5, "step_sand": -31, "step_gym": -31, "jump": -25, "land_grass": -27, "land_sand": -27, "land_gym": -26, "toss": -19, "whistle": -13,
	"dive": -33, "flop_grass": -33, "flop_sand": -30.5, "flop_gym": -30.5,
}

if __name__ == "__main__":
	raw, out = sys.argv[sys.argv.index("--") + 1:][:2]
	os.makedirs(raw, exist_ok=True)
	for name, (level, takes) in all_of_them().items():
		for i, x in enumerate(takes):
			save("%s_%d" % (name, i), x, level)
