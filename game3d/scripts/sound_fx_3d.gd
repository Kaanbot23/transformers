class_name SoundFX3D
extends Node

const SAMPLE_RATE := 22050

var _streams: Dictionary = {}
var _engine_streams: Dictionary = {}
var _boss_music_stream: AudioStreamWAV
var _boss_music_player: AudioStreamPlayer
var _boss_music_target_db := -40.0
var _boss_music_active := false

var _engine_player: AudioStreamPlayer
var _current_engine_char := ""
var _audio_paused := false


func _ready() -> void:
	_streams["shoot"] = _make_sweep(680.0, 220.0, 0.09, 0.18, "square")
	_streams["ion_shoot"] = _make_sweep(300.0, 75.0, 0.19, 0.24, "saw")
	_streams["transform"] = _make_transformers_transform(false)
	_streams["boss_transform"] = _make_transformers_transform(true)
	_streams["ram"] = _make_explosion(0.16, 0.20)
	_streams["enemy_shoot"] = _make_sweep(340.0, 140.0, 0.11, 0.12, "saw")
	_streams["dash"] = _make_noise_sweep(0.16, 0.18)
	_streams["energon"] = _make_arpeggio([523.25, 659.25, 783.99, 1046.5], 0.045, 0.18)
	_streams["heal"] = _make_arpeggio([440.0, 554.37, 659.25, 880.0], 0.055, 0.18)
	_streams["hit"] = _make_sweep(210.0, 65.0, 0.14, 0.24, "saw")
	_streams["explosion"] = _make_explosion(0.24, 0.22)
	_streams["bomb_launch"] = _make_sweep(420.0, 160.0, 0.16, 0.22, "saw")
	_streams["bomb_explode"] = _make_explosion(0.36, 0.30)
	_streams["sonic_blast"] = _make_sweep(880.0, 120.0, 0.28, 0.24, "sine")
	_streams["wave"] = _make_arpeggio([392.0, 523.25, 659.25, 783.99], 0.075, 0.2)
	_streams["level_up"] = _make_arpeggio([523.25, 659.25, 783.99, 1046.5, 1318.5], 0.06, 0.22)
	_streams["kill_feed"] = _make_arpeggio([440.0, 659.25], 0.045, 0.16)
	_streams["gameover"] = _make_arpeggio([392.0, 349.23, 311.13, 261.63], 0.13, 0.22)

	_boss_music_player = AudioStreamPlayer.new()
	_boss_music_player.volume_db = -40.0
	add_child(_boss_music_player)

	_engine_player = AudioStreamPlayer.new()
	_engine_player.volume_db = -18.0
	add_child(_engine_player)


func _process(delta: float) -> void:
	if _audio_paused:
		return
	if _boss_music_player != null:
		if _boss_music_active:
			_boss_music_player.volume_db = move_toward(_boss_music_player.volume_db, _boss_music_target_db, 32.0 * delta)
		elif _boss_music_player.playing:
			_boss_music_player.volume_db = move_toward(_boss_music_player.volume_db, -45.0, 26.0 * delta)
			if _boss_music_player.volume_db <= -44.0:
				_boss_music_player.stop()


func set_paused(paused: bool) -> void:
	_audio_paused = paused
	if _boss_music_player != null:
		_boss_music_player.stream_paused = paused
	if _engine_player != null:
		_engine_player.stream_paused = paused


func start_boss_music() -> void:
	if _boss_music_stream == null:
		_boss_music_stream = _make_tense_boss_theme()
		_boss_music_player.stream = _boss_music_stream
	_boss_music_active = true
	_boss_music_target_db = -6.5
	if not _boss_music_player.playing:
		_boss_music_player.volume_db = -26.0
		_boss_music_player.play()
	_boss_music_player.stream_paused = _audio_paused


func stop_boss_music() -> void:
	_boss_music_active = false
	if _boss_music_player != null and _audio_paused:
		_boss_music_player.stop()


func update_vehicle_engine(active: bool, char_id: String, speed_ratio: float) -> void:
	if _engine_player == null:
		return
	if not active or _audio_paused:
		if _engine_player.playing:
			_engine_player.stop()
		return

	if not _engine_streams.has(char_id):
		var wav_path := "res://assets/audio/engine_%s.wav" % char_id
		if ResourceLoader.exists(wav_path):
			var loaded := load(wav_path)
			if loaded is AudioStreamWAV:
				loaded.loop_mode = AudioStreamWAV.LOOP_FORWARD
				loaded.loop_begin = 0
				loaded.loop_end = loaded.data.size() / 2
				_engine_streams[char_id] = loaded
		if not _engine_streams.has(char_id):
			_engine_streams[char_id] = _make_sweep(70.0, 90.0, 0.5, 0.25, "saw")

	if _current_engine_char != char_id or not _engine_player.playing:
		_current_engine_char = char_id
		_engine_player.stream = _engine_streams[char_id]
		_engine_player.play()

	var clamped := clampf(speed_ratio, 0.0, 1.35)
	_engine_player.pitch_scale = lerpf(0.84, 1.50, clamped)
	_engine_player.volume_db = lerpf(-18.5, -10.0, minf(clamped, 1.0))


func stop_vehicle_engine() -> void:
	if _engine_player != null and _engine_player.playing:
		_engine_player.stop()


func play(sfx_name: String, pitch_jitter: float = 0.06, volume_db: float = -4.0) -> void:
	if not _streams.has(sfx_name):
		return
	var player := AudioStreamPlayer.new()
	player.stream = _streams[sfx_name]
	player.volume_db = volume_db
	if pitch_jitter > 0.0:
		player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


func _pack_samples(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


func _make_transformers_transform(deep: bool) -> AudioStreamWAV:
	var dur := 0.56 if deep else 0.44
	var count := int(dur * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var base_scale := 0.68 if deep else 1.0
	var segments := [
		[0.00, 0.17, 520.0, 210.0, 145.0],
		[0.18, 0.35, 290.0, 610.0, 220.0],
		[0.37, 0.55, 680.0, 260.0, 175.0],
		[0.57, 0.78, 220.0, 480.0, 310.0],
		[0.80, 1.00, 420.0, 130.0, 120.0],
	]
	var car_ph := 0.0
	var mod_ph := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 404 if deep else 202
	for i in range(count):
		var t := float(i) / float(count)
		var val := 0.0
		for seg in segments:
			var t0: float = seg[0]
			var t1: float = seg[1]
			if t >= t0 and t <= t1:
				var st := (t - t0) / (t1 - t0)
				var f_car := lerpf(float(seg[2]), float(seg[3]), st) * base_scale
				var f_mod := float(seg[4]) * base_scale
				mod_ph += TAU * f_mod / float(SAMPLE_RATE)
				var fm := sin(mod_ph) * 2.4
				car_ph += TAU * (f_car + fm * 95.0) / float(SAMPLE_RATE)
				var mech := sin(car_ph) * 0.55 + (1.0 if sin(car_ph * 2.0) >= 0.0 else -1.0) * 0.28
				var click := rng.randf_range(-1.0, 1.0) * exp(-st * 9.0) * 0.26
				val = (mech + click) * sin(st * PI) * 0.42
				break
		samples[i] = clampf(val, -0.95, 0.95)
	return _pack_samples(samples)


func _make_tense_boss_theme() -> AudioStreamWAV:
	var bpm := 160.0
	var step_dur := (60.0 / bpm) * 0.5
	var total_steps := 32
	var step_samples := int(step_dur * SAMPLE_RATE)
	var total_samples := step_samples * total_steps
	var samples := PackedFloat32Array()
	samples.resize(total_samples)
	var bass_roots := [
		73.42, 73.42, 77.78, 73.42, 73.42, 73.42, 103.83, 77.78,
		73.42, 73.42, 77.78, 73.42, 65.41, 69.30, 77.78, 69.30,
		58.27, 58.27, 61.74, 58.27, 58.27, 73.42, 77.78, 69.30,
		55.00, 58.27, 55.00, 61.74, 65.41, 69.30, 77.78, 73.42,
	]
	var tension_lead := [
		293.66, 0.0, 311.13, 293.66, 0.0, 415.30, 392.00, 311.13,
		293.66, 0.0, 311.13, 349.23, 311.13, 293.66, 277.18, 0.0,
		466.16, 0.0, 440.00, 415.30, 392.00, 0.0, 349.23, 311.13,
		440.00, 466.16, 440.00, 415.30, 466.16, 554.37, 622.25, 587.33,
	]
	var bass_ph := 0.0
	var drone_ph := 0.0
	var drone_ph2 := 0.0
	var lead_ph := 0.0
	var lead_ph2 := 0.0
	var cur_lead := 293.66
	var rng := RandomNumberGenerator.new()
	rng.seed = 6667
	for i in range(total_samples):
		var step := mini(int(i / step_samples), total_steps - 1)
		var local_i := i % step_samples
		var st := float(local_i) / float(step_samples)
		var global_t := float(i) / float(total_samples)
		var bf: float = bass_roots[step]
		bass_ph += TAU * bf / float(SAMPLE_RATE)
		var b_saw := fmod(bass_ph / TAU, 1.0) * 2.0 - 1.0
		var b_sq := 1.0 if sin(bass_ph) >= 0.0 else -1.0
		var bass := (b_saw * 0.55 + b_sq * 0.30 + sin(bass_ph) * 0.45) * exp(-st * 3.6) * 0.28
		drone_ph += TAU * 73.42 / float(SAMPLE_RATE)
		drone_ph2 += TAU * 103.83 / float(SAMPLE_RATE)
		var drone := (sin(drone_ph) * 0.55 + sin(drone_ph2) * 0.45) * (0.55 + 0.45 * sin(global_t * TAU * 2.0)) * 0.16
		if tension_lead[step] > 0.0:
			cur_lead = tension_lead[step]
		lead_ph += TAU * cur_lead / float(SAMPLE_RATE)
		lead_ph2 += TAU * (cur_lead * 1.008) / float(SAMPLE_RATE)
		var l_env := minf(st * 18.0, 1.0) * exp(-st * 3.2) if tension_lead[step] > 0.0 else 0.08
		var lead := ((fmod(lead_ph / TAU, 1.0) * 2.0 - 1.0) * 0.55 + (fmod(lead_ph2 / TAU, 1.0) * 2.0 - 1.0) * 0.45) * l_env * 0.21
		var drum := 0.0
		if (step % 2 == 0 or step % 8 == 7) and st < 0.45:
			var kt := st / 0.45
			drum += sin(kt * TAU * lerpf(150.0, 38.0, kt) * 0.09) * exp(-kt * 7.0) * 0.34
		if (step % 4 == 2 or step % 16 == 15) and st < 0.38:
			drum += rng.randf_range(-1.0, 1.0) * exp(-st * 13.0) * 0.20
		samples[i] = clampf(bass + drone + lead + drum, -0.95, 0.95)
	return _pack_samples(samples, true)


func _make_sweep(f_start: float, f_end: float, duration: float, amp: float, wave: String) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		phase += TAU * lerpf(f_start, f_end, t) / float(SAMPLE_RATE)
		var s := (1.0 if sin(phase) >= 0.0 else -1.0) if wave == "square" else ((fmod(phase / TAU, 1.0) * 2.0 - 1.0) if wave == "saw" else sin(phase))
		samples[i] = s * (1.0 - t) * (1.0 - t) * amp
	return _pack_samples(samples)


func _make_arpeggio(notes: Array, step_dur: float, amp: float) -> AudioStreamWAV:
	var step_count := int(step_dur * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(step_count * notes.size())
	var phase := 0.0
	for n_idx in range(notes.size()):
		var freq: float = float(notes[n_idx])
		for j in range(step_count):
			var t := float(j) / float(step_count)
			phase += TAU * freq / float(SAMPLE_RATE)
			samples[n_idx * step_count + j] = (sin(phase) * 0.7 + sin(phase * 2.0) * 0.3) * minf(t * 8.0, 1.0) * (1.0 - t * 0.65) * amp
	return _pack_samples(samples)


func _make_noise_sweep(duration: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		lp += (randf_range(-1.0, 1.0) - lp) * lerpf(0.45, 0.08, t)
		samples[i] = lp * sin(t * PI) * amp * 1.4
	return _pack_samples(samples)


func _make_explosion(duration: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		lp += (randf_range(-1.0, 1.0) - lp) * lerpf(0.35, 0.05, t)
		samples[i] = lp * pow(1.0 - t, 1.6) * amp * 1.8
	return _pack_samples(samples)
