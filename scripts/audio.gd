extends Node
# Procedural sound bank. Every sound is synthesized at startup, so the game ships with no audio files.

var bank: Dictionary = {}
var loop_bank: Dictionary = {}


func _ready() -> void:
	for sname in ["rifle", "rifle_enemy", "explosion", "hit", "kill", "hurt", "reload", "impact", "empty", "alarm", "win", "fail", "thunder"]:
		bank[sname] = _make(sname)
	loop_bank["engine"] = _make_engine()
	loop_bank["rain"] = _make_rain_loop()


func _make(kind: String) -> AudioStreamWAV:
	var rate := 22050
	var dur := 0.4
	match kind:
		"rifle": dur = 0.36
		"rifle_enemy": dur = 0.34
		"explosion": dur = 2.4
		"hit": dur = 0.08
		"kill": dur = 0.22
		"hurt": dur = 0.3
		"reload": dur = 0.85
		"impact": dur = 0.14
		"empty": dur = 0.08
		"alarm": dur = 1.2
		"win": dur = 1.5
		"fail": dur = 2.0
		"thunder": dur = 4.2
	var n := int(dur * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / float(rate)
		var x := rng.randf_range(-1.0, 1.0)
		var s := 0.0
		match kind:
			"rifle", "rifle_enemy":
				lp += (x - lp) * 0.5
				lp2 += (lp - lp2) * 0.25
				var crack := lp * exp(-t * 70.0) * 1.3
				var rumble := sin(TAU * (110.0 * t - 60.0 * t * t)) * exp(-t * 22.0) * 0.85
				var tail := lp2 * exp(-t * 11.0) * 0.9
				s = crack + rumble + tail
				if kind == "rifle_enemy":
					s *= 0.85
			"explosion":
				lp += (x - lp) * 0.08
				lp2 += (lp - lp2) * 0.2
				s = lp2 * 3.0 * exp(-t * 2.6) + sin(TAU * (58.0 - 14.0 * t) * t) * exp(-t * 4.0) * 0.9 + x * 0.25 * exp(-t * 9.0)
			"hit":
				s = (sin(TAU * 1900.0 * t) * 0.7 + x * 0.3) * exp(-t * 60.0)
			"kill":
				s = (sin(TAU * 1500.0 * t) + sin(TAU * 2250.0 * t) * 0.8) * 0.5 * exp(-t * 22.0)
			"hurt":
				lp += (x - lp) * 0.3
				s = (lp * 1.4 + sin(TAU * 110.0 * t) * 0.6) * exp(-t * 16.0)
			"reload":
				var c1 := exp(-pow((t - 0.06) * 90.0, 2.0))
				var c2 := exp(-pow((t - 0.5) * 70.0, 2.0))
				s = (x * 0.6 + sin(TAU * 900.0 * t) * 0.5) * (c1 * 0.9 + c2)
			"impact":
				lp += (x - lp) * 0.7
				s = lp * exp(-t * 55.0)
			"empty":
				s = (x * 0.5 + sin(TAU * 1300.0 * t)) * exp(-t * 90.0)
			"alarm":
				s = sin(TAU * (520.0 + sin(TAU * 2.5 * t) * 160.0) * t) * 0.5 * minf(1.0, t * 20.0) * exp(-t * 1.2)
			"win":
				var notes := [392.0, 523.25, 659.25, 783.99]
				var idx := int(t / 0.28)
				if idx < notes.size():
					var lt := t - idx * 0.28
					s = (sin(TAU * notes[idx] * lt) * 0.6 + sin(TAU * notes[idx] * 2.0 * lt) * 0.2) * exp(-lt * 4.5)
			"thunder":
				lp += (x - lp) * 0.018
				lp2 += (lp - lp2) * 0.08
				var swell := 0.55 + 0.45 * sin(t * 2.6 + 1.0)
				s = lp2 * 9.0 * exp(-t * 1.05) * swell + x * 0.55 * exp(-t * 26.0) + lp * 2.0 * exp(-t * 2.2)
			"fail":
				var fnotes := [220.0, 207.65, 196.0, 155.56]
				var idx2 := int(t / 0.4)
				if idx2 < fnotes.size():
					var lt2 := t - idx2 * 0.4
					s = (sin(TAU * fnotes[idx2] * lt2) * 0.6 + sin(TAU * fnotes[idx2] * 0.5 * lt2) * 0.4) * exp(-lt2 * 3.0)
		s = clampf(s, -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 30000.0))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = rate
	st.stereo = false
	st.data = data
	return st


func _make_engine() -> AudioStreamWAV:
	var rate := 22050
	var n := rate
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var lp := 0.0
	for i in n:
		var t := float(i) / float(rate)
		var x := rng.randf_range(-1.0, 1.0)
		lp += (x - lp) * 0.06
		var s := sin(TAU * 46.0 * t) * 0.45 + sin(TAU * 92.0 * t) * 0.25 + sin(TAU * 138.0 * t) * 0.12 + lp * 1.6 * (0.75 + 0.25 * sin(TAU * 4.0 * t))
		s = clampf(s, -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 26000.0))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = rate
	st.stereo = false
	st.data = data
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_begin = 0
	st.loop_end = n
	return st


func _make_rain_loop() -> AudioStreamWAV:
	var rate := 22050
	var n := rate * 3
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var lp := 0.0
	var hp := 0.0
	for i in n:
		var x := rng.randf_range(-1.0, 1.0)
		lp += (x - lp) * 0.35
		hp += (lp - hp) * 0.03
		var s := (lp - hp) * 0.55 + x * 0.12
		s = clampf(s, -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 22000.0))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = rate
	st.stereo = false
	st.data = data
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_begin = 0
	st.loop_end = n
	return st


func loop_player_2d(sname: String, vol_db: float = -12.0) -> AudioStreamPlayer:
	if not loop_bank.has(sname):
		return null
	var p := AudioStreamPlayer.new()
	p.stream = loop_bank[sname]
	p.volume_db = vol_db
	return p


func play(sname: String, pos: Vector3, vol_db: float = 0.0, pitch: float = 1.0, unit: float = 16.0, max_dist: float = 160.0) -> void:
	if not bank.has(sname):
		return
	var tree := get_tree()
	if tree == null:
		return
	var host := tree.current_scene
	if host == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = bank[sname]
	p.volume_db = vol_db
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.unit_size = unit
	p.max_distance = max_dist
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.panning_strength = 0.8
	host.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


func play2d(sname: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	if not bank.has(sname):
		return
	var p := AudioStreamPlayer.new()
	p.stream = bank[sname]
	p.volume_db = vol_db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func loop_player(sname: String, vol_db: float = -6.0, unit: float = 9.0) -> AudioStreamPlayer3D:
	if not loop_bank.has(sname):
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = loop_bank[sname]
	p.volume_db = vol_db
	p.unit_size = unit
	p.max_distance = 80.0
	return p
