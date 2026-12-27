extends Node3D
# Night Raid - mission flow: menu -> convoy (shoot from the truck) -> ground (assassinate the target) -> exfil.

const WORLD = preload("res://scripts/world.gd")
const PLAYER = preload("res://scripts/player.gd")
const ENEMY = preload("res://scripts/enemy.gd")
const VEHICLE = preload("res://scripts/vehicle.gd")
const HUD = preload("res://scripts/hud.gd")
const AUDIO = preload("res://scripts/audio.gd")
const FX = preload("res://scripts/fx.gd")

enum State { MENU, CONVOY, GROUND, EXFIL, WIN, FAIL }

const BASE_SENS := 0.0021

const TRUCK_LANE_X := -4.0
const TRUCK_START_Z := 30.0
const TRUCK_STOP_Z := -690.0
const ROOF_Y := 3.98

const WAVES := [
	{"lanes": [4.2, 10.2], "per": 2},
	{"lanes": [4.2, 10.2], "per": 2},
	{"lanes": [4.2, 10.2], "per": 2},
]
const GUARDS := [
	[-7.5, -733.0, 165.0], [7.5, -737.0, 200.0], [-2.5, -754.0, 180.0],
	[-19.0, -766.0, 140.0], [15.0, -772.0, 210.0], [-12.0, -797.0, 170.0],
	[18.0, -801.0, 190.0], [-9.0, -834.0, 180.0], [10.5, -825.0, 200.0],
	[-5.0, -853.0, 170.0], [6.0, -847.0, 190.0],
]
const TARGET_POS := Vector3(0.0, 0.4, -860.6)
const REINFORCE := [
	Vector3(-29.0, 0.0, -862.0), Vector3(25.0, 0.0, -864.0), Vector3(12.0, 0.0, -872.0),
	Vector3(-2.0, 0.0, -890.0), Vector3(2.5, 0.0, -893.0),
]

var state: int = State.MENU
var world
var player
var hud
var audio
var fx
var truck
var rain: CPUParticles3D
var rain_audio: AudioStreamPlayer
var next_lightning := 5.0
var engine_player: AudioStreamPlayer3D
var truck_speed := 0.0
var rng := RandomNumberGenerator.new()

var mission_time := 0.0
var kills := 0
var headshots := 0
var alerted_once := false
var fled_notified := false

var convoy_wave := 0
var wave_delay := 1.4
var convoy_vehicles: Array = []
var convoy_enemies: Array = []

var ground_enemies: Array = []
var target = null

# command line test hooks
var shot_path := ""
var shot_at := 4.0
var start_stage := ""
var auto_start := false
var shot_taken := false
var wall_time := 0.0
var settings := {"sens": 1.0, "volume": 100.0, "quality": 2, "fullscreen": false}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.seed = 987654
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	audio = AUDIO.new()
	audio.name = "Audio"
	add_child(audio)
	fx = FX.new()
	fx.name = "FX"
	add_child(fx)
	world = WORLD.new()
	world.name = "World"
	add_child(world)
	world.build()

	player = PLAYER.new()
	player.name = "Player"
	player.game = self
	add_child(player)
	player.position = Vector3(0.0, 0.0, 8.0)
	player.rotation = Vector3.ZERO
	player.active = false
	player.frozen = true

	hud = HUD.new()
	hud.name = "HUD"
	add_child(hud)
	hud.start_pressed.connect(start_mission)
	hud.quit_pressed.connect(func() -> void: get_tree().quit())
	hud.resume_pressed.connect(func() -> void: _set_paused(false))
	hud.retry_pressed.connect(_retry)
	player.died.connect(_on_player_died)
	player.hit_confirmed.connect(func(killed: bool, head: bool) -> void: hud.hitmarker(killed, head))
	player.damaged.connect(_on_player_damaged)
	player.ammo_changed.connect(func() -> void: hud.set_ammo(player.mag, player.reserve, player.reloading))
	player.fired.connect(_on_player_fired)
	hud.settings_changed.connect(_on_settings_changed)
	_load_settings()
	_make_rain()
	rain_audio = audio.loop_player_2d("rain", -15.0)
	if rain_audio != null:
		add_child(rain_audio)
		rain_audio.play()
	hud.show_menu()
	hud.set_health(player.hp, player.max_hp)
	hud.set_ammo(player.mag, player.reserve, false)

	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot_path = a.substr(7)
		elif a.begins_with("--shot-at="):
			shot_at = float(a.substr(10))
		elif a.begins_with("--stage="):
			start_stage = a.substr(8)
		elif a == "--autostart":
			auto_start = true
		elif a == "--selftest":
			start_stage = "test"
		elif a == "--opensettings":
			call_deferred("hud_open_settings")
	if auto_start or start_stage != "":
		call_deferred("_auto_start")


func hud_open_settings() -> void:
	hud.open_settings()


func _auto_start() -> void:
	if start_stage == "test":
		_run_selftest()
		return
	if start_stage == "ground" or start_stage == "exfil":
		start_mission()
		convoy_wave = WAVES.size()
		truck.position.z = TRUCK_STOP_Z
		_begin_ground()
		if start_stage == "exfil" and target != null and is_instance_valid(target):
			target.take_damage(99999.0, target.global_position + Vector3(0.0, 1.0, 0.0), false, Vector3(0, 0, 1))
	else:
		start_mission()




# ---------------------------------------------------------------- settings

func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") == OK:
		for k in settings.keys():
			settings[k] = cf.get_value("settings", k, settings[k])
	settings["sens"] = clampf(float(settings["sens"]), 0.2, 3.0)
	settings["volume"] = clampf(float(settings["volume"]), 0.0, 100.0)
	settings["quality"] = clampi(int(settings["quality"]), 0, 3)
	settings["fullscreen"] = bool(settings["fullscreen"])
	hud.set_settings(settings)
	_apply_settings()


func _on_settings_changed() -> void:
	if hud._loading_settings:
		return
	settings = hud.get_settings()
	_apply_settings()
	var cf := ConfigFile.new()
	for k in settings.keys():
		cf.set_value("settings", k, settings[k])
	cf.save("user://settings.cfg")


func _apply_settings() -> void:
	player.mouse_sens = BASE_SENS * clampf(float(settings["sens"]), 0.2, 3.0)
	var vol := clampf(float(settings["volume"]), 0.0, 100.0) / 100.0
	AudioServer.set_bus_mute(0, vol <= 0.001)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(vol, 0.001)))
	var want_fs: bool = settings["fullscreen"]
	var is_fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if want_fs != is_fs:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if want_fs else DisplayServer.WINDOW_MODE_WINDOWED)
	world.apply_quality(int(settings["quality"]))


# ---------------------------------------------------------------- sound helpers

func sfx(sname: String, pos: Vector3, vol_db: float = 0.0, pitch: float = 1.0, unit: float = 16.0, max_dist: float = 160.0) -> void:
	audio.play(sname, pos, vol_db, pitch, unit, max_dist)


func sfx2d(sname: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	audio.play2d(sname, vol_db, pitch)


# ---------------------------------------------------------------- mission flow

func start_mission() -> void:
	get_tree().paused = false
	state = State.CONVOY
	mission_time = 0.0
	kills = 0
	headshots = 0
	alerted_once = false
	fled_notified = false
	convoy_wave = 0
	wave_delay = 1.4
	convoy_vehicles.clear()
	convoy_enemies.clear()
	ground_enemies.clear()
	target = null
	hud.show_game_hud()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	player.reset_for_mission()
	if truck == null:
		truck = VEHICLE.new()
		truck.name = "Truck"
		add_child(truck)
		truck.build("truck")
	truck.position = Vector3(TRUCK_LANE_X, 0.0, TRUCK_START_Z)
	truck.rotation = Vector3.ZERO
	truck_speed = 15.5
	if engine_player == null:
		engine_player = audio.loop_player("engine", -7.0, 9.0)
		truck.add_child(engine_player)
		engine_player.position = Vector3(0, 1.5, -1.5)
	engine_player.play()
	player.reparent(truck, false)
	player.position = Vector3(0.0, ROOF_Y, 0.6)
	player.rotation = Vector3.ZERO
	player.pitch = 0.0
	player.frozen = true
	player.active = true
	player.velocity = Vector3.ZERO
	hud.banner("مرحله ۱", "کاروان شبانه — از روی کامیون شلیک کن")
	hud.set_objective("کامیون‌های دشمن را نابود کن", Color(1.0, 0.86, 0.6))
	hud.set_target("")
	sfx2d("alarm", -12.0, 0.7)


func _begin_ground() -> void:
	# clear the convoy
	for cv in convoy_vehicles:
		var vn = cv["node"]
		if is_instance_valid(vn):
			vn.queue_free()
	convoy_vehicles.clear()
	for e in convoy_enemies:
		if is_instance_valid(e):
			e.queue_free()
	convoy_enemies.clear()
	if engine_player != null and is_instance_valid(engine_player):
		engine_player.stop()
		engine_player.queue_free()
	engine_player = null
	# dismount
	player.reparent(self, true)
	player.global_position = Vector3(truck.global_position.x + 3.4, 0.0, truck.global_position.z - 1.5)
	player.rotation = Vector3.ZERO
	player.pitch = 0.0
	player.velocity = Vector3.ZERO
	player.head.position = Vector3(0, 1.66, 0)
	player.frozen = false
	player.active = true
	state = State.GROUND
	alerted_once = false
	fled_notified = false
	_spawn_ground_forces()
	hud.banner("مرحله ۲", "هدف را پیدا کن و ترور کن")
	hud.set_objective("هدف را ترور کن", Color(1.0, 0.86, 0.6))
	hud.set_target("")


func _spawn_ground_forces() -> void:
	for g in GUARDS:
		_spawn_enemy("guard", Vector3(g[0], 0.0, g[1]), g[2])
	target = _spawn_enemy("target", TARGET_POS, 180.0)


func _spawn_enemy(kind: String, pos: Vector3, yaw_deg: float):
	var e = ENEMY.new()
	e.setup(self, player, kind, pos, yaw_deg)
	add_child(e)
	e.died.connect(_on_enemy_died)
	ground_enemies.append(e)
	return e


func _on_player_fired() -> void:
	if state == State.GROUND and not alerted_once:
		_alert_all()


func _alert_all() -> void:
	if state != State.GROUND and state != State.EXFIL:
		return
	if alerted_once:
		return
	alerted_once = true
	for e in ground_enemies:
		if is_instance_valid(e) and e.alive:
			if e.kind == "target":
				if e.mode != "flee":
					e.start_flee()
					if not fled_notified:
						fled_notified = true
						hud.notify("هدف در حال فرار است! او را بزن", Color(1.0, 0.45, 0.35), 32)
						audio.play2d("alarm", -6.0)
			else:
				e.alert_to(player.global_position)


func alert_all_guards() -> void:
	if state == State.GROUND or state == State.EXFIL:
		_alert_all()


func notify_target_fleeing() -> void:
	if state != State.GROUND:
		return
	if not fled_notified:
		fled_notified = true
		hud.notify("هدف در حال فرار است! او را بزن", Color(1.0, 0.45, 0.35), 32)
		audio.play2d("alarm", -6.0)
	_alert_all()


func _on_enemy_died(enemy: Node, head: bool) -> void:
	if state == State.WIN or state == State.FAIL:
		return
	kills += 1
	if head:
		headshots += 1
	hud.notify("+%d   %s" % [150 if head else 100, "شلیک به سر" if head else "حذف دشمن"], Color(1.0, 0.86, 0.5) if head else Color(0.95, 0.95, 0.95), 26)
	if enemy.get("kind") == "target":
		_on_target_killed()
		return
	var vi: int = enemy.get_meta("cv_index", -1)
	if vi >= 0 and vi < convoy_vehicles.size():
		_check_vehicle_wreck(vi)


func _check_vehicle_wreck(vi: int) -> void:
	var cv: Dictionary = convoy_vehicles[vi]
	if cv["state"] == "wreck":
		return
	var any_alive := false
	for e in cv["enemies"]:
		if is_instance_valid(e) and e.alive:
			any_alive = true
			break
	if any_alive:
		return
	cv["state"] = "wreck"
	cv["dead_t"] = 2.6
	var vn = cv["node"]
	if is_instance_valid(vn):
		fx.explosion(vn.global_position + Vector3(0, 1.2, 0), 1.2)
		fx.attach_fire(vn, Vector3(0.0, 1.6, 0.4), 1.2)
		hud.notify("خودروی دشمن منهدم شد", Color(1.0, 0.75, 0.4), 28)


func _on_target_killed() -> void:
	if state != State.GROUND:
		return
	state = State.EXFIL
	audio.play2d("alarm", -8.0, 0.8)
	hud.banner("هدف حذف شد", "مرحله ۳ — نیروهای کمکی آمدند. به کامیون برگرد!")
	hud.set_objective("به کامیون برگرد و با کلید E فرار کن", Color(0.6, 0.92, 1.0))
	for rp in REINFORCE:
		var e = _spawn_enemy("guard", rp, 0.0)
		e.alert = true
		e.mode = "combat"
		e.last_seen = player.global_position
		e.reaction = rng.randf_range(0.5, 1.2)


func _on_target_escaped(_enemy: Node) -> void:
	if state != State.GROUND:
		return
	_fail("هدف فرار کرد و از دسترس خارج شد")


func _on_player_damaged(amount: float) -> void:
	hud.set_health(player.hp, player.max_hp)
	if amount > 0.0:
		hud.damage_flash(amount)


func _on_player_died() -> void:
	_fail("سرباز در میدان نبرد کشته شد")


func explode_barrel(col: Object, _hit_pos: Vector3) -> void:
	var sb := col as Node3D
	if sb == null or not is_instance_valid(sb):
		return
	var pos := sb.global_position + Vector3(0, 0.6, 0)
	sb.queue_free()
	fx.explosion(pos, 1.5)
	hud.notify("انفجار بشکه!", Color(1.0, 0.62, 0.3), 26)
	for e in ground_enemies:
		if is_instance_valid(e) and e.alive:
			var d: float = e.global_position.distance_to(pos)
			if d < 8.5:
				e.take_damage(260.0 * (1.0 - d / 10.0) + 40.0, e.global_position + Vector3(0, 1.0, 0), false, Vector3.UP)
	for cv in convoy_vehicles:
		if cv["state"] == "wreck":
			continue
		var vn = cv["node"]
		if is_instance_valid(vn) and vn.global_position.distance_to(pos) < 8.0:
			for e in cv["enemies"]:
				if is_instance_valid(e) and e.alive:
					e.take_damage(240.0, e.global_position + Vector3(0, 1.0, 0), false, Vector3.UP)
	var pd: float = player.global_position.distance_to(pos)
	if pd < 6.5 and player.active:
		player.take_damage(45.0 * (1.0 - pd / 7.5))
	# nearby barrels chain
	for b in get_tree().get_nodes_in_group("barrels"):
		if b != sb and is_instance_valid(b):
			var bd: float = (b as Node3D).global_position.distance_to(pos)
			if bd < 5.0:
				var bp: Vector3 = (b as Node3D).global_position + Vector3(0, 0.6, 0)
				explode_barrel(b, bp)


func _try_exfil() -> void:
	if state != State.EXFIL:
		return
	var dx: float = player.global_position.x - truck.global_position.x
	var dz: float = player.global_position.z - truck.global_position.z
	var d := sqrt(dx * dx + dz * dz)
	if d < 6.5:
		_win()
	else:
		hud.notify("به کامیون نزدیک‌تر شو", Color(0.6, 0.9, 1.0), 26)


func _stats() -> Dictionary:
	return {"kills": kills, "headshots": headshots, "shots": player.shots, "hits": player.hits, "time": mission_time}


func _win() -> void:
	if state == State.WIN or state == State.FAIL:
		return
	state = State.WIN
	player.active = false
	player.frozen = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_target("")
	audio.play2d("win", -4.0)
	hud.show_end(true, "هدف ترور شد و سرباز سالم از منطقه خارج شد.", _stats())


func _fail(reason: String) -> void:
	if state == State.WIN or state == State.FAIL:
		return
	state = State.FAIL
	player.active = false
	player.frozen = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_target("")
	audio.play2d("fail", -4.0)
	var t := get_tree().create_timer(1.1)
	t.timeout.connect(func() -> void:
		if state == State.FAIL:
			hud.show_end(false, reason, _stats()))


func _set_paused(v: bool) -> void:
	get_tree().paused = v
	hud.show_pause(v)
	if v:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif state == State.CONVOY or state == State.GROUND or state == State.EXFIL:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _retry() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			if k.keycode == KEY_ESCAPE:
				if state == State.CONVOY or state == State.GROUND or state == State.EXFIL:
					_set_paused(not get_tree().paused)
			elif k.keycode == KEY_E and state == State.EXFIL and not get_tree().paused:
				_try_exfil()


# ---------------------------------------------------------------- per-frame

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if state != State.MENU and state != State.WIN and state != State.FAIL:
		mission_time += delta
	if state == State.CONVOY or state == State.GROUND or state == State.EXFIL:
		hud.set_crosshair(player.spread, player.ads, player.reloading, player.alive)
	# test hooks: timed screenshot then quit
	if shot_path != "":
		wall_time += delta
		if auto_start or start_stage != "":
			if not shot_taken and state != State.MENU and mission_time >= shot_at:
				shot_taken = true
				_take_shot()
		elif not shot_taken and wall_time >= maxf(shot_at, 1.0):
			shot_taken = true
			_take_shot()


func _take_shot() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(shot_path)
	print("SHOT_SAVED ", shot_path, " err=", err, " shots=", player.shots, " hp=", player.hp, " kills=", kills, " state=", state, " ppos=", player.global_position)
	get_tree().quit()


func _make_rain() -> void:
	rain = CPUParticles3D.new()
	rain.name = "Rain"
	rain.amount = 1500
	rain.lifetime = 0.9
	rain.preprocess = 1.0
	rain.local_coords = false
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(15.0, 1.0, 15.0)
	rain.direction = Vector3(0.1, -1.0, 0.04)
	rain.spread = 2.5
	rain.gravity = Vector3(0.0, -22.0, 0.0)
	rain.initial_velocity_min = 13.0
	rain.initial_velocity_max = 18.0
	rain.scale_amount_min = 0.65
	rain.scale_amount_max = 1.25
	rain.particle_flag_align_y = true
	rain.color = Color(0.62, 0.74, 1.0, 0.36)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	m.albedo_texture = _rain_streak_tex()
	m.disable_receive_shadows = true
	var qm := QuadMesh.new()
	qm.size = Vector2(0.016, 0.72)
	qm.material = m
	rain.mesh = qm
	add_child(rain)
	rain.global_position = Vector3(0.0, 14.0, -20.0)


func _rain_streak_tex() -> Texture2D:
	var img := Image.create_empty(4, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		var t := float(y) / 31.0
		var a := pow(sin(t * PI), 0.6)
		for x in 4:
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return
	# rain follows the camera; drops stay in world space so they fall naturally
	if rain != null and player != null and player.camera != null:
		rain.global_position = player.camera.global_position + Vector3(0.0, 7.0, 0.0)
	# occasional lightning + thunder
	next_lightning -= delta
	if next_lightning <= 0.0:
		next_lightning = rng.randf_range(11.0, 24.0)
		world.flash_lightning()
		var th := get_tree().create_timer(rng.randf_range(0.5, 1.6))
		th.timeout.connect(func() -> void: audio.play2d("thunder", -5.0, rng.randf_range(0.82, 1.05)))
	match state:
		State.CONVOY:
			_tick_convoy(delta)
		State.GROUND, State.EXFIL:
			_tick_ground(delta)


func _tick_convoy(delta: float) -> void:
	truck_speed = move_toward(truck_speed, 15.5, 6.0 * delta)
	truck.position.z -= truck_speed * delta
	truck.tick_wheels(truck_speed * delta)
	if engine_player != null and is_instance_valid(engine_player):
		engine_player.pitch_scale = 0.75 + (truck_speed / 15.5) * 0.45
	# engine rumble on the gunner position
	player.head.position.x = sin(mission_time * 31.0) * 0.005 + sin(mission_time * 7.3) * 0.012
	player.head.position.y = 1.66 + sin(mission_time * 23.0) * 0.005 + sin(mission_time * 5.1) * 0.008
	for cv in convoy_vehicles:
		_tick_convoy_vehicle(cv, delta)
	var alive_count := 0
	for e in convoy_enemies:
		if is_instance_valid(e) and e.alive:
			alive_count += 1
	if alive_count == 0 and convoy_wave < WAVES.size():
		wave_delay -= delta
		if wave_delay <= 0.0:
			_spawn_convoy_wave(convoy_wave)
			convoy_wave += 1
			wave_delay = 2.2
	if alive_count > 0:
		hud.set_target("دشمنان باقی‌مانده: %d" % alive_count, Color(1.0, 0.55, 0.45))
	else:
		hud.set_target("")
	if truck.position.z <= TRUCK_STOP_Z:
		truck.position.z = TRUCK_STOP_Z
		_begin_ground()


func _tick_convoy_vehicle(cv: Dictionary, delta: float) -> void:
	var vn = cv["node"]
	if not is_instance_valid(vn):
		return
	var st: String = cv["state"]
	var lane: float = cv["lane"]
	if st == "inbound":
		cv["speed"] = move_toward(float(cv["speed"]), 24.0, 12.0 * delta)
		var spd: float = cv["speed"]
		vn.position.z -= spd * delta
		vn.position.x = lerpf(vn.position.x, lane, clampf(delta * 1.6, 0.0, 1.0))
		vn.rotation.y = lerpf(vn.rotation.y, 0.0, clampf(delta * 3.0, 0.0, 1.0))
		vn.tick_wheels(spd * delta)
		if vn.position.z <= truck.position.z + 3.5:
			cv["state"] = "alongside"
			cv["speed"] = truck_speed
	elif st == "alongside":
		cv["wobble"] = float(cv["wobble"]) + delta
		var wob: float = cv["wobble"]
		var target_z: float = truck.position.z + 2.0 + sin(wob * 0.7) * 5.5
		var target_x: float = lane + sin(wob * 0.45) * 0.9
		vn.position.z = lerpf(vn.position.z, target_z, clampf(delta * 1.8, 0.0, 1.0))
		vn.position.x = lerpf(vn.position.x, target_x, clampf(delta * 2.0, 0.0, 1.0))
		vn.rotation.y = clampf((target_x - vn.position.x) * 0.12, -0.18, 0.18)
		vn.rotation.z = sin(wob * 9.0) * 0.006
		vn.tick_wheels(truck_speed * delta)
	elif st == "wreck":
		cv["dead_t"] = float(cv["dead_t"]) - delta
		cv["speed"] = move_toward(float(cv["speed"]), 6.0, 10.0 * delta)
		var spd3: float = cv["speed"]
		vn.position.z -= spd3 * delta
		var away := 1.0 if lane > truck.position.x else -1.0
		vn.position.x += away * 2.2 * delta
		vn.rotation.y += away * 0.55 * delta
		vn.position.y = lerpf(vn.position.y, 0.25, clampf(delta * 3.0, 0.0, 1.0))
		vn.tick_wheels(spd3 * delta)
		if float(cv["dead_t"]) <= 0.0:
			vn.queue_free()


func _spawn_convoy_wave(i: int) -> void:
	var w: Dictionary = WAVES[i]
	var lanes: Array = w["lanes"]
	var per: int = w["per"]
	var slots := [Vector3(0.42, 1.29, 1.05), Vector3(-0.42, 1.29, 0.35), Vector3(0.0, 1.29, 1.65)]
	for li in lanes.size():
		var lane: float = lanes[li]
		var vn = VEHICLE.new()
		vn.name = "Technical"
		add_child(vn)
		vn.build("technical")
		vn.position = Vector3(lane + rng.randf_range(-0.4, 0.4), 0.0, truck.position.z + 34.0 + rng.randf_range(0.0, 8.0) + li * 5.0)
		var cv := {"node": vn, "enemies": [], "lane": lane, "speed": 23.0, "state": "inbound", "wobble": rng.randf() * TAU, "dead_t": 0.0}
		var vi := convoy_vehicles.size()
		convoy_vehicles.append(cv)
		for k in per:
			var e = ENEMY.new()
			e.mounted = true
			e.setup(self, player, "guard", slots[k], 0.0)
			e.alert = true
			e.mode = "combat"
			e.reaction = 0.6
			e.fire_timer = rng.randf_range(0.5, 1.2)
			e.fire_interval = 1.65
			e.dmg = 4.0
			vn.add_child(e)
			e.died.connect(_on_enemy_died)
			e.set_meta("cv_index", vi)
			(cv["enemies"] as Array).append(e)
			convoy_enemies.append(e)


func _tick_ground(_delta: float) -> void:
	if state == State.GROUND:
		if target != null and is_instance_valid(target) and target.alive:
			var d: float = player.global_position.distance_to(target.global_position)
			if target.mode == "flee":
				hud.set_target("هدف در حال فرار!   %d متر" % int(d), Color(1.0, 0.42, 0.36))
			else:
				hud.set_target("فاصله تا هدف: %d متر" % int(d), Color(1.0, 0.82, 0.5))
			if not alerted_once and d < 26.0:
				_alert_all()
		elif target != null and is_instance_valid(target) and target.alive and target.mode != "flee" and alerted_once:
			target.start_flee()
	elif state == State.EXFIL:
		var dx: float = player.global_position.x - truck.global_position.x
		var dz: float = player.global_position.z - truck.global_position.z
		var d2 := sqrt(dx * dx + dz * dz)
		hud.set_target("کلید E برای فرار با کامیون   |   %d متر" % int(d2), Color(0.6, 0.9, 1.0))


# ---------------------------------------------------------------- self test (logic smoke test, no rendering needed)

func _aim_player_at(point: Vector3) -> void:
	var eye: Vector3 = player.camera.global_position
	var d: Vector3 = point - eye
	player.rotation.y = atan2(-d.x, -d.z)
	player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	player.recoil_recover = 0.0
	player.spread = 0.0


func _run_selftest() -> void:
	await get_tree().process_frame
	hud.sens_slider.value = 2.0
	hud.vol_slider.value = 50.0
	hud.quality_opt.select(1)
	hud.quality_opt.item_selected.emit(1)
	await get_tree().process_frame
	print("TS settings=", settings, " sens=", player.mouse_sens, " vol_db=", AudioServer.get_bus_volume_db(0), " ssr_steps=", world.env.ssr_max_steps, " msaa=", get_viewport().msaa_3d, " scale=", get_viewport().scaling_3d_scale, " saved=", FileAccess.file_exists("user://settings.cfg"))
	hud.sens_slider.value = 1.0
	hud.vol_slider.value = 100.0
	hud.quality_opt.select(2)
	hud.quality_opt.item_selected.emit(2)
	await get_tree().process_frame
	print("TS restored=", settings, " sens=", player.mouse_sens, " vol_db=", AudioServer.get_bus_volume_db(0), " ssr_steps=", world.env.ssr_max_steps, " msaa=", get_viewport().msaa_3d, " scale=", get_viewport().scaling_3d_scale)
	start_mission()
	await get_tree().physics_frame
	print("T1 state=", state, " parent=", player.get_parent().name, " frozen=", player.frozen)
	var frames := 0
	while convoy_vehicles.size() == 0 and frames < 900:
		await get_tree().physics_frame
		frames += 1
	print("T2 vehicles=", convoy_vehicles.size(), " enemies=", convoy_enemies.size(), " frames=", frames)
	var cv: Dictionary = convoy_vehicles[0]
	for e in cv["enemies"]:
		e.take_damage(999.0, e.global_position + Vector3(0, 1.0, 0), false, Vector3.FORWARD)
	await get_tree().physics_frame
	await get_tree().physics_frame
	print("T3 v0 state=", cv["state"], " kills=", kills, " state=", state)
	for wi in range(1, 3):
		frames = 0
		while convoy_vehicles.size() < (wi + 1) * 2 and frames < 1800 and state == State.CONVOY:
			await get_tree().physics_frame
			frames += 1
		for vi in range(wi * 2, convoy_vehicles.size()):
			var c2: Dictionary = convoy_vehicles[vi]
			for e in c2["enemies"]:
				if is_instance_valid(e) and e.alive:
					e.take_damage(999.0, e.global_position + Vector3(0, 1.0, 0), false, Vector3.FORWARD)
		await get_tree().physics_frame
		await get_tree().physics_frame
	print("T4 wave=", convoy_wave, " kills=", kills, " vehicles=", convoy_vehicles.size(), " state=", state)
	if state == State.CONVOY:
		truck.position.z = TRUCK_STOP_Z + 2.0
	frames = 0
	while state == State.CONVOY and frames < 300:
		await get_tree().physics_frame
		frames += 1
	await get_tree().physics_frame
	print("T5 state=", state, " parent=", player.get_parent().name, " frozen=", player.frozen, " ppos=", player.global_position, " ground_enemies=", ground_enemies.size())
	# shoot a guard with the real hitscan weapon
	var guard = ground_enemies[2]
	player.global_position = guard.global_position + Vector3(0.0, 0.0, 6.0)
	player.velocity = Vector3.ZERO
	player.frozen = true
	await get_tree().physics_frame
	_aim_player_at(guard.global_position + Vector3(0, 1.2, 0))
	await get_tree().physics_frame
	for i in 6:
		if guard.alive:
			_aim_player_at(guard.global_position + Vector3(0, 1.2, 0))
			player.fire_cooldown = 0.0
			player._shoot()
			await get_tree().physics_frame
	print("T6 guard alive=", guard.alive, " hp=", guard.hp, " shots=", player.shots, " hits=", player.hits, " alerted=", alerted_once, " target_mode=", target.mode)
	# kill the fleeing target with real shots
	player.global_position = target.global_position + Vector3(0.0, -target.global_position.y, 6.0)
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	var tries := 0
	while target.alive and tries < 16:
		_aim_player_at(target.global_position + Vector3(0, 1.25, 0))
		await get_tree().physics_frame
		player.fire_cooldown = 0.0
		player._shoot()
		await get_tree().physics_frame
		tries += 1
	await get_tree().physics_frame
	print("T7 target alive=", target.alive, " state=", state, " enemies=", ground_enemies.size(), " kills=", kills, " tries=", tries)
	player.global_position = Vector3(-0.6, 0.0, -760.0)
	await get_tree().physics_frame
	_try_exfil()
	print("T8 far exfil state=", state)
	player.global_position = truck.global_position + Vector3(3.0, 0.0, -1.0)
	await get_tree().physics_frame
	_try_exfil()
	print("T9 final state=", state, " WIN=", State.WIN, " kills=", kills, " headshots=", headshots)
	print("SELFTEST_DONE")
	get_tree().quit()
