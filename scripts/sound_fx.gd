class_name SoundFX
extends Node

const SAMPLE_RATE := 22050

var _streams: Dictionary = {}


func _ready() -> void:
	_streams["shoot"] = _make_sweep(680.0, 220.0, 0.09, 0.18, "square")
	_streams["ion_shoot"] = _make_sweep(300.0, 75.0, 0.19, 0.24, "saw")
	_streams["transform"] = _make_arpeggio([240.0, 360.0, 290.0, 480.0, 620.0], 0.04, 0.22)
	_streams["ram"] = _make_explosion(0.16, 0.20)
	_streams["enemy_shoot"] = _make_sweep(340.0, 140.0, 0.11, 0.12, "saw")
	_streams["dash"] = _make_noise_sweep(0.16, 0.18)
	_streams["energon"] = _make_arpeggio([523.25, 659.25, 783.99, 1046.5], 0.045, 0.18)
	_streams["heal"] = _make_arpeggio([440.0, 554.37, 659.25, 880.0], 0.055, 0.18)
	_streams["hit"] = _make_sweep(210.0, 65.0, 0.14, 0.24, "saw")
	_streams["explosion"] = _make_explosion(0.24, 0.22)
	_streams["wave"] = _make_arpeggio([392.0, 523.25, 659.25, 783.99], 0.075, 0.2)
	_streams["gameover"] = _make_arpeggio([392.0, 349.23, 311.13, 261.63], 0.13, 0.22)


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


func _pack_samples(samples: PackedFloat32Array) -> AudioStreamWAV:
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
	return wav


func _make_sweep(f_start: float, f_end: float, duration: float, amp: float, wave: String) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var freq := lerpf(f_start, f_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var s := 0.0
		if wave == "square":
			s = 1.0 if sin(phase) >= 0.0 else -1.0
		elif wave == "saw":
			s = fmod(phase / TAU, 1.0) * 2.0 - 1.0
		else:
			s = sin(phase)
		var env := (1.0 - t) * (1.0 - t)
		samples[i] = s * env * amp
	return _pack_samples(samples)


func _make_arpeggio(notes: Array, step_dur: float, amp: float) -> AudioStreamWAV:
	var step_count := int(step_dur * SAMPLE_RATE)
	var total := step_count * notes.size()
	var samples := PackedFloat32Array()
	samples.resize(total)
	var phase := 0.0
	for n_idx in range(notes.size()):
		var freq: float = float(notes[n_idx])
		for j in range(step_count):
			var t := float(j) / float(step_count)
			phase += TAU * freq / float(SAMPLE_RATE)
			var s := sin(phase) * 0.7 + sin(phase * 2.0) * 0.3
			var env := minf(t * 8.0, 1.0) * (1.0 - t * 0.65)
			samples[n_idx * step_count + j] = s * env * amp
	return _pack_samples(samples)


func _make_noise_sweep(duration: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var noise := randf_range(-1.0, 1.0)
		var cutoff := lerpf(0.45, 0.08, t)
		lp += (noise - lp) * cutoff
		var env := sin(t * PI)
		samples[i] = lp * env * amp * 1.4
	return _pack_samples(samples)


func _make_explosion(duration: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var noise := randf_range(-1.0, 1.0)
		lp += (noise - lp) * lerpf(0.35, 0.05, t)
		var env := pow(1.0 - t, 1.6)
		samples[i] = lp * env * amp * 1.8
	return _pack_samples(samples)
