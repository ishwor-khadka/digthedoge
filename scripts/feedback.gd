extends Node
## Autoload "Feedback": sound effects and haptics, with player-facing toggles
## saved to user://settings.cfg. All sounds are synthesized at startup (no
## audio assets). Haptics use Input.vibrate_handheld (no-op on desktop).
##
##   Feedback.play("meet", pitch)   one-shot SFX
##   Feedback.dig(speed)            drive the looping dig bed (0 = silent)
##   Feedback.buzz(ms, strength)    haptic pulse

const SETTINGS_PATH := "user://settings.cfg"
const RATE := 22050

var sound_on := true:
	set(v):
		sound_on = v
		if not v and _dig_player:
			_dig_player.stop()
		_save()
var haptics_on := true:
	set(v):
		haptics_on = v
		_save()

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next_player := 0
var _dig_player: AudioStreamPlayer
var _dig_level := 0.0     # smoothed 0..1 intensity
var _dig_target := 0.0
var _dig_tick := 0.0      # time until next haptic grain while digging
var _loading := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load()
	_streams = {
		"dig": _make_dig_loop(),
		"meet": _make_meet(),
		"win": _make_win(),
		"lose": _make_lose(),
		"tap": _make_tap(),
		"wrong": _make_wrong(),
		"new": _make_new(),
	}
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_dig_player = AudioStreamPlayer.new()
	_dig_player.stream = _streams["dig"]
	_dig_player.volume_db = -60.0
	add_child(_dig_player)


func play(name: String, pitch := 1.0, volume_db := 0.0) -> void:
	if not sound_on:
		return
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = _streams[name]
	p.pitch_scale = pitch
	p.volume_db = volume_db
	p.play()


func buzz(ms: int, strength := 0.5) -> void:
	if haptics_on:
		Input.vibrate_handheld(ms, strength)


## Called every dig input with the stroke speed in px/s; 0 when the finger
## lifts. The loop fades in and out and its pitch follows speed.
func dig(speed: float) -> void:
	_dig_target = clampf(speed / 1400.0, 0.0, 1.0) if speed > 0.0 else 0.0
	if speed > 0.0:
		_dig_target = maxf(_dig_target, 0.25)


func _process(delta: float) -> void:
	var rate := 14.0 if _dig_target > _dig_level else 6.0
	_dig_level = move_toward(_dig_level, _dig_target, rate * delta)
	_dig_target = move_toward(_dig_target, 0.0, 2.5 * delta)  # decays unless fed
	if sound_on and _dig_level > 0.01:
		if not _dig_player.playing:
			_dig_player.play(randf() * 1.5)
		_dig_player.volume_db = linear_to_db(_dig_level * 0.9)
		_dig_player.pitch_scale = 0.85 + 0.35 * _dig_level
	elif _dig_player.playing:
		_dig_player.stop()
	if _dig_level > 0.2:
		_dig_tick -= delta
		if _dig_tick <= 0.0:
			_dig_tick = 0.11
			buzz(8, 0.25)


# --- synthesis --------------------------------------------------------------

func _wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = samples.size()
	return w


static func _env(t: float, attack: float, decay: float) -> float:
	return minf(1.0, t / attack) * exp(-t / decay)


## Earthy scrape: brown-noise rumble, band-passed crunch grains and the odd
## pebble tick. Loops seamlessly (grains wrap around the loop point).
func _make_dig_loop() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var n := int(RATE * 1.6)
	var out := PackedFloat32Array()
	out.resize(n)
	var brown := 0.0
	var lp := 0.0
	for i in n:
		brown = clampf(brown + rng.randf_range(-1, 1) * 0.06, -1.0, 1.0) * 0.995
		var white := rng.randf_range(-1, 1)
		lp += (white - lp) * 0.18
		out[i] = brown * 0.35 + lp * 0.12
	# Crunch grains: short bursts of filtered noise.
	for g in 46:
		var start := rng.randi_range(0, n - 1)
		var length := int(RATE * rng.randf_range(0.012, 0.045))
		var amp := rng.randf_range(0.25, 0.6)
		var k := rng.randf_range(0.25, 0.6)  # filter brightness
		var y := 0.0
		for j in length:
			y += (rng.randf_range(-1, 1) - y) * k
			out[(start + j) % n] += y * amp * _env(float(j) / RATE, 0.002, length / float(RATE) * 0.35)
	# Pebble ticks: tiny decaying sines.
	for g in 9:
		var start := rng.randi_range(0, n - 1)
		var f := rng.randf_range(1800, 3200)
		for j in int(RATE * 0.03):
			var t := float(j) / RATE
			out[(start + j) % n] += sin(TAU * f * t) * 0.22 * exp(-t / 0.006)
	# Fade the seam region slightly to avoid a click on loop.
	for i in n:
		out[i] *= 0.8
	return _wav(out, true)


## Playful reunion: springy "boing" up-sweep, then a two-note bell sparkle.
func _make_meet() -> AudioStreamWAV:
	var n := int(RATE * 0.7)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 330.0 + 520.0 * (1.0 - exp(-t / 0.05)) + 30.0 * sin(TAU * 22.0 * t) * exp(-t / 0.08)
		phase += TAU * f / RATE
		var boing := sin(phase) * _env(t, 0.004, 0.09) * 0.55
		var bell := 0.0
		for note in [[0.09, 1046.5], [0.17, 1568.0]]:
			var tt: float = t - note[0]
			if tt > 0.0:
				var fq: float = note[1]
				bell += (sin(TAU * fq * tt) + 0.35 * sin(TAU * fq * 2.76 * tt)) * _env(tt, 0.002, 0.16) * 0.32
		out[i] = boing + bell
	return _wav(out)


## Bright four-note arpeggio with a soft square tone and a shimmer tail.
func _make_win() -> AudioStreamWAV:
	var notes := [523.25, 659.25, 783.99, 1046.5]
	var n := int(RATE * 1.3)
	var out := PackedFloat32Array()
	out.resize(n)
	for k in notes.size():
		var start := k * 0.11
		var f: float = notes[k]
		var hold := 0.5 if k == notes.size() - 1 else 0.18
		for i in range(int(start * RATE), n):
			var t := float(i) / RATE - start
			var sq := signf(sin(TAU * f * t)) * 0.18 + sin(TAU * f * t) * 0.4
			out[i] += sq * _env(t, 0.004, hold) * 0.45
	return _wav(out)


## Sad trombone-ish "wah wah": detuned saws with vibrato, stepping down.
func _make_lose() -> AudioStreamWAV:
	var steps := [392.0, 370.0, 349.2, 311.1]
	var n := int(RATE * 1.25)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := mini(int(t / 0.26), steps.size() - 1)
		var local := t - k * 0.26
		var f: float = steps[k] * 0.5 * (1.0 + (0.02 * sin(TAU * 6.0 * t) if k == steps.size() - 1 else 0.0))
		phase = fmod(phase + f / RATE, 1.0)
		var saw := phase * 2.0 - 1.0
		lp += (saw - lp) * 0.12
		var hold := 0.6 if k == steps.size() - 1 else 0.2
		out[i] = lp * _env(local, 0.02, hold) * 0.7
	return _wav(out)


## Wooden UI tap.
func _make_tap() -> AudioStreamWAV:
	var n := int(RATE * 0.08)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		out[i] = (sin(TAU * 880.0 * t) * 0.5 + sin(TAU * 1760.0 * t) * 0.2) * exp(-t / 0.012)
	return _wav(out)


## Wrong-color bump: low double buzz.
func _make_wrong() -> AudioStreamWAV:
	var n := int(RATE * 0.35)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var local := fmod(t, 0.16)
		out[i] = signf(sin(TAU * 140.0 * t)) * 0.3 * _env(local, 0.003, 0.05)
	return _wav(out)


## "New obstacle" reveal: rising sparkle glissando.
func _make_new() -> AudioStreamWAV:
	var n := int(RATE * 0.6)
	var out := PackedFloat32Array()
	out.resize(n)
	for k in 6:
		var start := k * 0.06
		var f := 880.0 * pow(2.0, k * 2.0 / 12.0)
		for i in range(int(start * RATE), n):
			var t := float(i) / RATE - start
			out[i] += sin(TAU * f * t) * _env(t, 0.002, 0.12) * 0.22
	return _wav(out)


# --- settings ---------------------------------------------------------------

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		_loading = true
		sound_on = cfg.get_value("settings", "sound", true)
		haptics_on = cfg.get_value("settings", "haptics", true)
		_loading = false


func _save() -> void:
	if _loading or not is_inside_tree():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "sound", sound_on)
	cfg.set_value("settings", "haptics", haptics_on)
	cfg.save(SETTINGS_PATH)
