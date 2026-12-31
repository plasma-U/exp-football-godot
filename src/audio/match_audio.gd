extends Node
class_name MatchAudio

## Procedural copyright-free match audio synthesizer (16-bit mono 22050 Hz WAV).
## Multi-layered acoustic synthesis with dynamic crowd ambience bed and zero external assets.

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 8

var _players: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0
var _crowd_player: AudioStreamPlayer = null
var _crowd_target_db: float = -24.0
var _crowd_current_db: float = -24.0
var _crowd_swell_timer: float = 0.0
var _streams: Dictionary = {}
var _muted: bool = false
var _headless: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_headless = (DisplayServer.get_name() == "headless")
	_rng.randomize()
	for i: int in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "MatchAudioPlayer_%d" % i
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_build_streams()
	_crowd_player = AudioStreamPlayer.new()
	_crowd_player.name = "AmbientCrowdPlayer"
	_crowd_player.bus = "Master"
	_crowd_player.stream = _streams.get(&"ambient_crowd", null) as AudioStreamWAV
	_crowd_player.volume_db = _crowd_current_db
	add_child(_crowd_player)
	if not _headless and not _muted and _crowd_player.stream != null:
		_crowd_player.play()


func _process(delta: float) -> void:
	if _crowd_player == null or _headless:
		return
	if _muted:
		if _crowd_player.playing:
			_crowd_player.stop()
		return
	if not _crowd_player.playing and _crowd_player.stream != null:
		_crowd_player.play()
	if _crowd_swell_timer > 0.0:
		_crowd_swell_timer = maxf(0.0, _crowd_swell_timer - delta)
		if _crowd_swell_timer <= 0.0:
			_crowd_target_db = -24.0
	_crowd_current_db = lerpf(_crowd_current_db, _crowd_target_db, clampf(delta * 3.8, 0.0, 1.0))
	_crowd_player.volume_db = _crowd_current_db


func _build_streams() -> void:
	_streams[&"whistle_short"] = _synth_whistle(0.28, 0.36)
	_streams[&"whistle_long"] = _synth_whistle(0.64, 0.40)
	_streams[&"whistle_fulltime"] = _synth_triple_whistle()
	_streams[&"kick_pass"] = _synth_layered_kick(0.14, 138.0, 52.0, 0.56, 0.34, 860.0)
	_streams[&"kick_shot"] = _synth_layered_kick(0.22, 118.0, 40.0, 0.86, 0.46, 680.0)
	_streams[&"kick_lob"] = _synth_layered_kick(0.17, 162.0, 62.0, 0.62, 0.32, 980.0)
	_streams[&"kick_dribble"] = _synth_layered_kick(0.08, 172.0, 82.0, 0.28, 0.18, 1020.0)
	_streams[&"tackle_thud"] = _synth_tackle(0.20)
	_streams[&"slide_scrape"] = _synth_slide_scrape(0.32)
	_streams[&"post_clang"] = _synth_post_clang(0.46)
	_streams[&"net_swish"] = _synth_net_swish(0.34)
	_streams[&"goal_cheer"] = _synth_crowd_roar(2.40)
	_streams[&"gk_save"] = _synth_glove_save(0.17)
	_streams[&"ambient_crowd"] = _synth_ambient_crowd(3.20)


func get_stream(sound_name: StringName) -> AudioStreamWAV:
	return _streams.get(sound_name, null) as AudioStreamWAV


func get_available_sounds() -> Array[StringName]:
	var names: Array[StringName] = []
	for k: Variant in _streams.keys():
		names.append(k as StringName)
	return names


func set_muted(muted: bool) -> void:
	_muted = muted
	if _crowd_player != null:
		if _muted:
			_crowd_player.stop()
		elif not _headless and _crowd_player.stream != null and not _crowd_player.playing:
			_crowd_player.play()


func is_muted() -> bool:
	return _muted


func toggle_mute() -> bool:
	set_muted(not _muted)
	return _muted


func swell_crowd(target_db: float = -13.0, hold_sec: float = 1.6) -> void:
	_crowd_target_db = clampf(target_db, -28.0, -6.0)
	_crowd_swell_timer = maxf(_crowd_swell_timer, hold_sec)


func play_whistle_short() -> void:
	_play(&"whistle_short", -6.0, _rng.randf_range(0.98, 1.02))


func play_whistle_long() -> void:
	_play(&"whistle_long", -5.0, _rng.randf_range(0.98, 1.02))


func play_whistle_fulltime() -> void:
	_play(&"whistle_fulltime", -4.5, 1.0)
	swell_crowd(-12.0, 2.5)


func play_kick(kick_type: StringName) -> void:
	var pitch: float = _rng.randf_range(0.93, 1.07)
	match kick_type:
		&"shot":
			_play(&"kick_shot", -2.0, _rng.randf_range(0.92, 1.04))
			swell_crowd(-16.0, 0.9)
		&"lob":
			_play(&"kick_lob", -3.8, pitch)
		&"tackle":
			_play(&"tackle_thud", -3.5, pitch)
		_:
			_play(&"kick_pass", -4.2, pitch)


func play_dribble() -> void:
	_play(&"kick_dribble", -15.5, _rng.randf_range(0.90, 1.12))


func play_tackle() -> void:
	_play(&"tackle_thud", -3.8, _rng.randf_range(0.92, 1.08))


func play_slide_tackle() -> void:
	_play(&"slide_scrape", -6.5, _rng.randf_range(0.94, 1.06))


func play_gk_save() -> void:
	_play(&"gk_save", -3.0, _rng.randf_range(0.95, 1.06))
	swell_crowd(-14.0, 1.1)


func play_post_hit(impact_speed: float = 10.0) -> void:
	var vol: float = lerpf(-9.5, -1.0, clampf(impact_speed / 22.0, 0.0, 1.0))
	_play(&"post_clang", vol, _rng.randf_range(0.97, 1.03))
	swell_crowd(-11.0, 1.4)


func play_net_hit(impact_speed: float = 8.0) -> void:
	var vol: float = lerpf(-10.5, -3.5, clampf(impact_speed / 20.0, 0.0, 1.0))
	_play(&"net_swish", vol, _rng.randf_range(0.94, 1.08))


func play_goal_stinger() -> void:
	_play(&"whistle_long", -4.0, 1.0)
	_play(&"goal_cheer", -3.5, 1.0)
	swell_crowd(-9.5, 3.0)


func _play(sound_name: StringName, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if _muted or _headless or _players.is_empty():
		return
	var stream: AudioStreamWAV = _streams.get(sound_name, null) as AudioStreamWAV
	if stream == null:
		return
	var player: AudioStreamPlayer = _players[_pool_cursor]
	_pool_cursor = (_pool_cursor + 1) % _players.size()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch_scale
	player.play()


static func _make_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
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
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = count
	return wav


static func _synth_whistle(duration: float, gain: float) -> AudioStreamWAV:
	var n: int = int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4201
	var phase_a: float = 0.0
	var phase_b: float = 0.0
	var air_lp: float = 0.0
	var air_hp_prev: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var attack: float = minf(1.0, t / 0.018)
		var release: float = minf(1.0, maxf(0.0, (duration - t) / 0.045))
		var env: float = attack * release
		var pea_freq: float = 34.0 + 3.5 * sin(TAU * 4.5 * t)
		var pea: float = 0.72 + 0.28 * sin(TAU * pea_freq * t)
		var pitch_mod: float = 1.0 + 0.022 * sin(TAU * pea_freq * t)
		phase_a += TAU * 2785.0 * pitch_mod / float(SAMPLE_RATE)
		phase_b += TAU * 3110.0 * pitch_mod / float(SAMPLE_RATE)
		var tone: float = sin(phase_a) * 0.58 + sin(phase_b) * 0.34 + sin(phase_a * 2.0) * 0.08
		var raw: float = rng.randf_range(-1.0, 1.0)
		var hp: float = raw - air_hp_prev * 0.75
		air_hp_prev = raw
		air_lp = lerpf(air_lp, hp, 0.35)
		buf[i] = (tone * pea + air_lp * 0.24) * env * gain
	return _make_wav(buf)


static func _synth_triple_whistle() -> AudioStreamWAV:
	var total_dur: float = 1.25
	var n: int = int(total_dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4207
	var bursts: Array[Vector2] = [Vector2(0.0, 0.22), Vector2(0.32, 0.54), Vector2(0.64, 1.22)]
	var phase_a: float = 0.0
	var phase_b: float = 0.0
	var air_lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = 0.0
		for b: Vector2 in bursts:
			if t >= b.x and t <= b.y:
				env = minf(1.0, (t - b.x) / 0.016) * minf(1.0, (b.y - t) / 0.038)
				break
		if env <= 0.0:
			buf[i] = 0.0
			continue
		var pea: float = 0.74 + 0.26 * sin(TAU * 35.0 * t)
		var pitch_mod: float = 1.0 + 0.019 * sin(TAU * 35.0 * t)
		phase_a += TAU * 2785.0 * pitch_mod / float(SAMPLE_RATE)
		phase_b += TAU * 3105.0 * pitch_mod / float(SAMPLE_RATE)
		air_lp = lerpf(air_lp, rng.randf_range(-1.0, 1.0), 0.32)
		buf[i] = ((sin(phase_a) * 0.58 + sin(phase_b) * 0.34) * pea + air_lp * 0.20) * env * 0.38
	return _make_wav(buf)


static func _synth_layered_kick(duration: float, start_hz: float, end_hz: float, gain: float, noise_mix: float, pop_hz: float) -> AudioStreamWAV:
	var n: int = int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(start_hz * 13.0)
	var phase: float = 0.0
	var pop_phase: float = 0.0
	var bp_lp: float = 0.0
	var bp_prev: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / maxf(0.001, duration)
		var hz: float = lerpf(start_hz, end_hz, minf(1.0, pow(u, 0.55) * 1.45))
		phase += TAU * hz / float(SAMPLE_RATE)
		pop_phase += TAU * lerpf(pop_hz, pop_hz * 0.45, u) / float(SAMPLE_RATE)
		var body_env: float = exp(-u * 6.2) * minf(1.0, t / 0.0025)
		var pop_env: float = exp(-u * 26.0) * minf(1.0, t / 0.0015)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var hp: float = raw - bp_prev * 0.65
		bp_prev = raw
		bp_lp = lerpf(bp_lp, hp, 0.28)
		var thump: float = sin(phase) * body_env * 0.78
		var leather_pop: float = (sin(pop_phase) * 0.28 + bp_lp * noise_mix) * pop_env
		var air_whoosh: float = bp_lp * exp(-u * 9.5) * 0.14 if gain > 0.7 else 0.0
		buf[i] = (thump + leather_pop + air_whoosh) * gain
	return _make_wav(buf)


static func _synth_tackle(duration: float) -> AudioStreamWAV:
	var n: int = int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 881
	var lp: float = 0.0
	var turf: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / maxf(0.001, duration)
		var env: float = exp(-u * 4.8) * minf(1.0, t / 0.005)
		var r: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, r, 0.18)
		turf = lerpf(turf, r, 0.42)
		var thump: float = sin(TAU * lerpf(98.0, 38.0, u) * t) * exp(-u * 8.5) * 0.58
		buf[i] = (lp * 0.52 + turf * 0.28 + thump) * env * 0.66
	return _make_wav(buf)


static func _synth_slide_scrape(duration: float) -> AudioStreamWAV:
	var n: int = int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1249
	var lp: float = 0.0
	var prev: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / maxf(0.001, duration)
		var env: float = minf(1.0, t / 0.025) * exp(-u * 3.4)
		var r: float = rng.randf_range(-1.0, 1.0)
		var hp: float = r - prev * 0.52
		prev = r
		lp = lerpf(lp, hp, 0.32)
		var grit: float = 0.8 + 0.2 * sin(TAU * 18.0 * t)
		buf[i] = lp * env * grit * 0.45
	return _make_wav(buf)


static func _synth_post_clang(duration: float) -> AudioStreamWAV:
	var n: int = int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env_a: float = exp(-t * 7.2) * minf(1.0, t / 0.0015)
		var env_b: float = exp(-t * 14.0) * minf(1.0, t / 0.0015)
		var clang: float = (
			sin(TAU * 512.0 * t) * 0.45 * env_a
			+ sin(TAU * 1192.0 * t) * 0.28 * env_a
			+ sin(TAU * 2145.0 * t) * 0.18 * env_b
			+ sin(TAU * 3280.0 * t) * 0.12 * env_b
		)
		buf[i] = clang * 0.62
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
		var flutter: float = 0.65 + 0.35 * sin(TAU * 22.0 * t)
		var env: float = sin(minf(1.0, u) * PI) * exp(-u * 1.9) * flutter
		var raw: float = rng.randf_range(-1.0, 1.0)
		var hp: float = raw - prev * 0.62
		prev = raw
		buf[i] = hp * env * 0.38
	return _make_wav(buf)


static func _synth_glove_save(duration: float) -> AudioStreamWAV:
	var n: int = int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 773
	var lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / maxf(0.001, duration)
		var env: float = exp(-u * 7.8) * minf(1.0, t / 0.0025)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.36)
		var slap: float = sin(TAU * lerpf(215.0, 74.0, u) * t) * 0.58 + lp * 0.52 * exp(-u * 12.0)
		buf[i] = slap * env * 0.58
	return _make_wav(buf)


static func _synth_ambient_crowd(duration: float) -> AudioStreamWAV:
	var n: int = int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	var b0: float = 0.0
	var b1: float = 0.0
	var lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var r: float = rng.randf_range(-1.0, 1.0)
		b0 = 0.96 * b0 + r * 0.08
		b1 = 0.85 * b1 + r * 0.14
		lp = lerpf(lp, b0 * 0.65 + b1 * 0.35, 0.12)
		# Gentle crossfade loop smoothing near edges.
		var swell: float = 0.88 + 0.12 * sin(TAU * t / duration)
		var edge: float = minf(1.0, minf(t, duration - t) / 0.18)
		buf[i] = lp * swell * (0.4 + 0.6 * edge) * 0.48
	return _make_wav(buf, true)


static func _synth_crowd_roar(duration: float) -> AudioStreamWAV:
	var n: int = int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31415
	var low: float = 0.0
	var mid: float = 0.0
	var hi_prev: float = 0.0
	var clap_lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / maxf(0.001, duration)
		var env: float = minf(1.0, t / 0.14) * exp(-maxf(0.0, u - 0.18) * 1.65)
		var r: float = rng.randf_range(-1.0, 1.0)
		low = 0.94 * low + r * 0.10
		mid = 0.72 * mid + r * 0.24
		var formant_mod: float = 0.75 + 0.25 * sin(TAU * 3.1 * t + 0.5)
		var roar: float = (low * 0.65 + mid * 0.48 * formant_mod)
		var hp: float = r - hi_prev * 0.68
		hi_prev = r
		clap_lp = lerpf(clap_lp, hp, 0.45)
		var applause: float = clap_lp * (0.35 + 0.65 * absf(sin(TAU * 7.5 * t))) * 0.24
		buf[i] = (roar + applause) * env * 0.62
	return _make_wav(buf)
