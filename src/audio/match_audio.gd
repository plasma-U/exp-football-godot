extends Node
class_name MatchAudio

## Procedural copyright-free match audio synthesizer (16-bit mono 22050 Hz WAV).
## Safe in both GPU and headless modes with zero external audio assets.

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 6

var _players: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0
var _streams: Dictionary = {}
var _muted: bool = false
var _headless: bool = false


func _ready() -> void:
	_headless = (DisplayServer.get_name() == "headless")
	for i: int in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "MatchAudioPlayer_%d" % i
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_build_streams()


func _build_streams() -> void:
	_streams[&"whistle_short"] = _synth_whistle(0.28, 0.34)
	_streams[&"whistle_long"] = _synth_whistle(0.62, 0.38)
	_streams[&"whistle_fulltime"] = _synth_triple_whistle()
	_streams[&"kick_pass"] = _synth_kick(0.11, 145.0, 58.0, 0.50, 0.25)
	_streams[&"kick_shot"] = _synth_kick(0.16, 120.0, 42.0, 0.78, 0.38)
	_streams[&"kick_lob"] = _synth_kick(0.13, 165.0, 68.0, 0.56, 0.28)
	_streams[&"kick_dribble"] = _synth_kick(0.06, 180.0, 92.0, 0.22, 0.12)
	_streams[&"tackle_thud"] = _synth_tackle(0.14)
	_streams[&"post_clang"] = _synth_post_clang(0.36)
	_streams[&"net_swish"] = _synth_net_swish(0.28)
	_streams[&"goal_cheer"] = _synth_goal_chord(0.75)
	_streams[&"gk_save"] = _synth_glove_save(0.13)


func get_stream(sound_name: StringName) -> AudioStreamWAV:
	return _streams.get(sound_name, null) as AudioStreamWAV


func get_available_sounds() -> Array[StringName]:
	var names: Array[StringName] = []
	for k: Variant in _streams.keys():
		names.append(k as StringName)
	return names


func set_muted(muted: bool) -> void:
	_muted = muted


func is_muted() -> bool:
	return _muted


func toggle_mute() -> bool:
	_muted = not _muted
	return _muted


func play_whistle_short() -> void:
	_play(&"whistle_short", -6.0)


func play_whistle_long() -> void:
	_play(&"whistle_long", -5.0)


func play_whistle_fulltime() -> void:
	_play(&"whistle_fulltime", -4.5)


func play_kick(kick_type: StringName) -> void:
	match kick_type:
		&"shot":
			_play(&"kick_shot", -2.5)
		&"lob":
			_play(&"kick_lob", -4.0)
		&"tackle":
			_play(&"tackle_thud", -3.5)
		_:
			_play(&"kick_pass", -4.5)


func play_dribble() -> void:
	_play(&"kick_dribble", -14.0)


func play_tackle() -> void:
	_play(&"tackle_thud", -4.0)


func play_gk_save() -> void:
	_play(&"gk_save", -3.5)


func play_post_hit(impact_speed: float = 10.0) -> void:
	var vol: float = lerpf(-10.0, -1.5, clampf(impact_speed / 22.0, 0.0, 1.0))
	_play(&"post_clang", vol)


func play_net_hit(impact_speed: float = 8.0) -> void:
	var vol: float = lerpf(-11.0, -4.0, clampf(impact_speed / 20.0, 0.0, 1.0))
	_play(&"net_swish", vol)


func play_goal_stinger() -> void:
	_play(&"whistle_long", -4.0)
	_play(&"goal_cheer", -5.5)


func _play(sound_name: StringName, volume_db: float = 0.0) -> void:
	if _muted or _headless or _players.is_empty():
		return
	var stream: AudioStreamWAV = _streams.get(sound_name, null) as AudioStreamWAV
	if stream == null:
		return
	var player: AudioStreamPlayer = _players[_pool_cursor]
	_pool_cursor = (_pool_cursor + 1) % _players.size()
	player.stream = stream
	player.volume_db = volume_db
	player.play()


static func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var count: int = samples.size()
	var data := PackedByteArray()
	data.resize(count * 2)
	for i: int in range(count):
		var clamped: float = clampf(samples[i], -1.0, 1.0)
		var pcm: int = clampi(int(round(clamped * 32767.0)), -32768, 32767)
		data.encode_s16(i * 2, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav


static func _synth_whistle(duration: float, gain: float) -> AudioStreamWAV:
	var n: int = int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4201
	var phase_a: float = 0.0
	var phase_b: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = minf(1.0, t / 0.015) * minf(1.0, maxf(0.0, (duration - t) / 0.035))
		var pea: float = 0.78 + 0.22 * sin(TAU * 36.0 * t)
		var pitch_mod: float = 1.0 + 0.018 * sin(TAU * 36.0 * t)
		phase_a += TAU * 2810.0 * pitch_mod / float(SAMPLE_RATE)
		phase_b += TAU * 3085.0 * pitch_mod / float(SAMPLE_RATE)
		var tone: float = sin(phase_a) * 0.62 + sin(phase_b) * 0.38
		var breath: float = rng.randf_range(-1.0, 1.0) * 0.08
		buf[i] = (tone + breath) * env * pea * gain
	return _make_wav(buf)


static func _synth_triple_whistle() -> AudioStreamWAV:
	var total_dur: float = 1.15
	var n: int = int(total_dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var bursts: Array[Vector2] = [Vector2(0.0, 0.20), Vector2(0.30, 0.50), Vector2(0.60, 1.12)]
	var phase_a: float = 0.0
	var phase_b: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = 0.0
		for b: Vector2 in bursts:
			if t >= b.x and t <= b.y:
				env = minf(1.0, (t - b.x) / 0.014) * minf(1.0, (b.y - t) / 0.03)
				break
		if env <= 0.0:
			buf[i] = 0.0
			continue
		var pea: float = 0.78 + 0.22 * sin(TAU * 35.0 * t)
		phase_a += TAU * 2800.0 / float(SAMPLE_RATE)
		phase_b += TAU * 3090.0 / float(SAMPLE_RATE)
		buf[i] = (sin(phase_a) * 0.62 + sin(phase_b) * 0.38) * env * pea * 0.36
	return _make_wav(buf)


static func _synth_kick(duration: float, start_hz: float, end_hz: float, gain: float, noise_mix: float) -> AudioStreamWAV:
	var n: int = int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(start_hz * 10.0)
	var phase: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / maxf(0.001, duration)
		var hz: float = lerpf(start_hz, end_hz, minf(1.0, u * 1.6))
		phase += TAU * hz / float(SAMPLE_RATE)
		var body_env: float = exp(-u * 6.5) * minf(1.0, t / 0.003)
		var snap_env: float = exp(-u * 24.0)
		var sample: float = sin(phase) * body_env + rng.randf_range(-1.0, 1.0) * snap_env * noise_mix
		buf[i] = sample * gain
	return _make_wav(buf)


static func _synth_tackle(duration: float) -> AudioStreamWAV:
	var n: int = int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 881
	var lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / maxf(0.001, duration)
		var env: float = exp(-u * 5.2) * minf(1.0, t / 0.006)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.22)
		var thump: float = sin(TAU * lerpf(95.0, 40.0, u) * t) * exp(-u * 9.0) * 0.55
		buf[i] = (lp * 0.65 + thump) * env * 0.62
	return _make_wav(buf)


static func _synth_post_clang(duration: float) -> AudioStreamWAV:
	var n: int = int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 9.5) * minf(1.0, t / 0.002)
		var clang: float = sin(TAU * 620.0 * t) * 0.55 + sin(TAU * 1485.0 * t) * 0.30 + sin(TAU * 2340.0 * t) * 0.15
		buf[i] = clang * env * 0.55
	return _make_wav(buf)


static func _synth_net_swish(duration: float) -> AudioStreamWAV:
	var n: int = int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1997
	var prev: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / maxf(0.001, duration)
		var env: float = sin(minf(1.0, u) * PI) * exp(-u * 2.1)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var hp: float = raw - prev * 0.55
		prev = raw
		buf[i] = hp * env * 0.34
	return _make_wav(buf)


static func _synth_glove_save(duration: float) -> AudioStreamWAV:
	var n: int = int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 773
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / maxf(0.001, duration)
		var env: float = exp(-u * 8.5) * minf(1.0, t / 0.003)
		var slap: float = sin(TAU * lerpf(210.0, 80.0, u) * t) * 0.6 + rng.randf_range(-1.0, 1.0) * 0.45 * exp(-u * 14.0)
		buf[i] = slap * env * 0.52
	return _make_wav(buf)


static func _synth_goal_chord(duration: float) -> AudioStreamWAV:
	var n: int = int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / maxf(0.001, duration)
		var env: float = minf(1.0, t / 0.05) * exp(-u * 2.4)
		var chord: float = (
			sin(TAU * 261.63 * t) * 0.30
			+ sin(TAU * 329.63 * t) * 0.25
			+ sin(TAU * 392.00 * t) * 0.25
			+ sin(TAU * 523.25 * t) * 0.20
		)
		buf[i] = chord * env * 0.28
	return _make_wav(buf)
