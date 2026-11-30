extends Node
## Autoload "Sfx": placeholder sounds synthesized at startup (no audio files).

const RATE := 22050
var _streams := {}


func _ready() -> void:
	_streams[&"bonk"] = _synth(0.14, func(t, _p): return _sweep(t, 0.14, 420.0, 110.0) * _env(t, 0.14, 0.004) + _noise() * 0.25 * _env(t, 0.02, 0.001))
	_streams[&"whoosh"] = _synth(0.2, func(t, p): return _lp_noise(p, 0.15 + 0.6 * sin(PI * t / 0.2)) * sin(PI * t / 0.2) * 0.6)
	_streams[&"boing"] = _synth(0.32, func(t, _p): return sin(TAU * (220.0 * t + 300.0 * t * t) + 2.0 * sin(TAU * 14.0 * t)) * _env(t, 0.32, 0.005) * 0.6)
	_streams[&"squeak"] = _synth(0.12, func(t, _p): return sin(TAU * (1200.0 * t + 2500.0 * t * t)) * _env(t, 0.12, 0.005) * 0.4)
	_streams[&"ko"] = _synth(0.65, func(t, _p): return _sweep(t, 0.65, 620.0, 70.0) * _env(t, 0.65, 0.01) * 0.6)
	_streams[&"quack"] = _synth(0.3, func(t, _p): return _square(TAU * (330.0 - 160.0 * t) * t) * (0.5 + 0.5 * sin(TAU * 30.0 * t)) * _env(t, 0.3, 0.01) * 0.35)
	_streams[&"clunk"] = _synth(0.12, func(t, _p): return _square(TAU * (140.0 - 300.0 * t) * t) * _env(t, 0.12, 0.002) * 0.45 + _noise() * 0.2 * _env(t, 0.03, 0.001))
	_streams[&"step"] = _synth(0.05, func(t, _p): return _noise() * _env(t, 0.05, 0.001) * 0.2)


func play(kind: StringName, pos: Vector3 = Vector3.INF, pitch_jitter := 0.1) -> void:
	var s: AudioStream = _streams.get(kind)
	if s == null:
		return
	var vol: float = Game.settings.get("volume", 0.8)
	if vol <= 0.0:
		return
	if pos == Vector3.INF or get_tree().current_scene == null:
		var a := AudioStreamPlayer.new()
		a.stream = s
		a.volume_db = linear_to_db(vol)
		a.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
		add_child(a)
		a.finished.connect(a.queue_free)
		a.play()
	else:
		var a3 := AudioStreamPlayer3D.new()
		a3.stream = s
		a3.volume_db = linear_to_db(vol) + 4.0
		a3.unit_size = 8.0
		a3.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
		get_tree().current_scene.add_child(a3)
		a3.global_position = pos
		a3.finished.connect(a3.queue_free)
		a3.play()


var _lp := 0.0


func _synth(seconds: float, f: Callable) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	_lp = 0.0
	for i in n:
		var t := float(i) / RATE
		var v := clampf(float(f.call(t, i)), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


func _env(t: float, dur: float, attack: float) -> float:
	if t < attack:
		return t / attack
	return pow(1.0 - clampf((t - attack) / (dur - attack), 0.0, 1.0), 2.0)


func _sweep(t: float, dur: float, f0: float, f1: float) -> float:
	var k := (f1 - f0) / dur
	return sin(TAU * (f0 * t + 0.5 * k * t * t))


func _square(phase: float) -> float:
	return 1.0 if sin(phase) >= 0.0 else -1.0


func _noise() -> float:
	return randf_range(-1.0, 1.0)


func _lp_noise(_i: int, cutoff: float) -> float:
	_lp += (randf_range(-1.0, 1.0) - _lp) * cutoff
	return _lp * 2.0
