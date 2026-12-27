extends CharacterBody3D
# First-person player: movement, mouse look, ADS, automatic rifle, recoil, health.
# The rifle viewmodel has gloved hands, sleeves, a moving magazine and layered animation
# (breathing, walk bob, look sway, sprint pose, reload timeline, landing dip).

signal died
signal hit_confirmed(killed: bool, head: bool)
signal damaged(amount: float)
signal ammo_changed
signal fired

const MAG_SIZE := 30
const FIRE_RATE := 0.082
const RELOAD_TIME := 1.85
const HIP_FOV := 78.0
const ADS_FOV := 50.0
const GUN_HIP := Vector3(0.245, -0.225, -0.5)
const GUN_ADS := Vector3(0.0, -0.109, -0.4)
const MAG_BASE := Vector3(0.0, -0.13, -0.02)
const LEFT_BASE := Vector3(-0.045, -0.055, -0.34)

var game
var head: Node3D
var camera: Camera3D
var gun_root: Node3D
var mag_node: Node3D
var left_hand: Node3D
var muzzle_point: Node3D
var muzzle_mesh: MeshInstance3D
var muzzle_light: OmniLight3D
var rng := RandomNumberGenerator.new()

var active := false
var frozen := true
var alive := true
var hp := 100.0
var max_hp := 100.0
var mouse_sens := 0.0021
var pitch := 0.0
var ads := 0.0
var ads_target := 0.0

var mag := MAG_SIZE
var reserve := 240
var fire_cooldown := 0.0
var reloading := false
var reload_timer := 0.0
var spread := 0.0
var recoil_hold := 0.0
var recoil_recover := 0.0
var gun_kick := 0.0
var muzzle_t := 0.0
var is_sprinting := false
var bob_time := 0.0
var last_damage_msec := -100000
var shots := 0
var hits := 0

# animation state
var sway_look := Vector2.ZERO
var sway := Vector2.ZERO
var strafe := 0.0
var sprint_blend := 0.0
var land_dip := 0.0
var idle_time := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50.0)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 1.66, 0)
	add_child(head)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.near = 0.025
	camera.far = 1200.0
	camera.fov = HIP_FOV
	camera.current = true
	head.add_child(camera)
	_build_viewmodel()


# ---------------------------------------------------------------- viewmodel

func _vm_mat(color: Color, metal: float, rough: float, emis: Color = Color.BLACK, emis_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metal
	m.roughness = rough
	if emis_e > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = emis_e
	return m


func _vpart(size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var host: Node3D = parent if parent != null else gun_root
	host.add_child(mi)
	mi.position = pos
	mi.rotation = rot
	return mi


func _vcyl(radius: float, length: float, pos: Vector3, mat: Material, rot: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = length
	cm.radial_segments = 12
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var host: Node3D = parent if parent != null else gun_root
	host.add_child(mi)
	mi.position = pos
	mi.rotation = rot
	return mi


func _build_viewmodel() -> void:
	gun_root = Node3D.new()
	gun_root.name = "GunRoot"
	gun_root.position = GUN_HIP
	gun_root.scale = Vector3(0.82, 0.82, 0.82)
	camera.add_child(gun_root)
	var metal := _vm_mat(Color(0.035, 0.037, 0.043), 0.85, 0.38)
	var steel := _vm_mat(Color(0.11, 0.115, 0.125), 0.9, 0.3)
	var polymer := _vm_mat(Color(0.016, 0.017, 0.02), 0.2, 0.75)
	var tan := _vm_mat(Color(0.075, 0.065, 0.05), 0.2, 0.8)
	var glove := _vm_mat(Color(0.05, 0.05, 0.057), 0.0, 0.85)
	var knuckle := _vm_mat(Color(0.09, 0.092, 0.1), 0.1, 0.7)
	var sleeve := _vm_mat(Color(0.07, 0.075, 0.058), 0.0, 0.95)
	var dot := _vm_mat(Color(1.0, 0.15, 0.1), 0.0, 0.4, Color(1.0, 0.12, 0.08), 3.5)
	# receiver group
	_vpart(Vector3(0.07, 0.105, 0.44), Vector3(0, 0, 0), metal)
	_vpart(Vector3(0.05, 0.03, 0.5), Vector3(0, 0.065, -0.1), polymer)
	_vpart(Vector3(0.064, 0.08, 0.3), Vector3(0, -0.005, -0.34), tan)
	# top rail teeth
	for ri in 7:
		_vpart(Vector3(0.036, 0.01, 0.022), Vector3(0, 0.083, -0.02 - ri * 0.045), polymer)
	# ejection port cover + forward assist
	_vpart(Vector3(0.008, 0.026, 0.075), Vector3(0.037, 0.028, -0.04), steel)
	_vcyl(0.011, 0.035, Vector3(0.045, 0.03, 0.09), steel, Vector3(0, 0, PI * 0.5))
	# charging handle, trigger guard, trigger
	_vpart(Vector3(0.085, 0.016, 0.03), Vector3(0, 0.05, 0.215), polymer)
	_vpart(Vector3(0.01, 0.01, 0.085), Vector3(0, -0.082, 0.055), metal)
	_vpart(Vector3(0.01, 0.035, 0.012), Vector3(0, -0.07, 0.045), steel, Vector3(deg_to_rad(18.0), 0, 0))
	# barrel + muzzle brake
	_vcyl(0.016, 0.34, Vector3(0, 0.005, -0.6), metal, Vector3(PI * 0.5, 0, 0))
	_vcyl(0.027, 0.09, Vector3(0, 0.005, -0.79), steel, Vector3(PI * 0.5, 0, 0))
	# front sight post
	_vpart(Vector3(0.04, 0.018, 0.05), Vector3(0, 0.04, -0.7), metal)
	_vpart(Vector3(0.012, 0.045, 0.018), Vector3(0, 0.068, -0.7), metal)
	# stock + butt pad
	_vpart(Vector3(0.055, 0.1, 0.26), Vector3(0, -0.015, 0.33), polymer)
	_vpart(Vector3(0.06, 0.115, 0.025), Vector3(0, -0.02, 0.465), glove)
	# grip
	_vpart(Vector3(0.048, 0.13, 0.065), Vector3(0, -0.115, 0.135), polymer, Vector3(deg_to_rad(-16.0), 0, 0))
	# magazine (own node so the reload can move it)
	mag_node = Node3D.new()
	mag_node.name = "Magazine"
	mag_node.position = MAG_BASE
	mag_node.rotation = Vector3(deg_to_rad(14.0), 0, 0)
	gun_root.add_child(mag_node)
	_vpart(Vector3(0.045, 0.19, 0.085), Vector3.ZERO, metal, Vector3.ZERO, mag_node)
	_vpart(Vector3(0.05, 0.03, 0.09), Vector3(0, -0.085, 0), polymer, Vector3.ZERO, mag_node)
	# holo sight
	_vpart(Vector3(0.058, 0.05, 0.09), Vector3(0, 0.1, -0.03), polymer)
	_vpart(Vector3(0.012, 0.07, 0.02), Vector3(0.027, 0.13, -0.03), polymer)
	_vpart(Vector3(0.012, 0.07, 0.02), Vector3(-0.027, 0.13, -0.03), polymer)
	_vpart(Vector3(0.068, 0.012, 0.022), Vector3(0, 0.165, -0.03), polymer)
	var d := MeshInstance3D.new()
	var dsm := SphereMesh.new()
	dsm.radius = 0.006
	dsm.height = 0.012
	dsm.radial_segments = 8
	dsm.rings = 4
	d.mesh = dsm
	d.material_override = dot
	d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gun_root.add_child(d)
	d.position = Vector3(0, 0.133, -0.03)

	# ---- right hand on the grip (palm + fingers + thumb + forearm)
	var rh := Node3D.new()
	rh.name = "RightHand"
	gun_root.add_child(rh)
	_vpart(Vector3(0.048, 0.1, 0.09), Vector3(0.05, -0.115, 0.135), glove, Vector3(deg_to_rad(-14.0), 0, 0), rh)
	_vpart(Vector3(0.06, 0.022, 0.03), Vector3(0.05, -0.07, 0.145), knuckle, Vector3.ZERO, rh)
	for fi in 3:
		_vpart(Vector3(0.088, 0.021, 0.026), Vector3(0.004, -0.088 - fi * 0.024, 0.098 + fi * 0.008), glove, Vector3(0, 0, deg_to_rad(-8.0)), rh)
	_vpart(Vector3(0.026, 0.065, 0.024), Vector3(-0.022, -0.085, 0.13), glove, Vector3(deg_to_rad(-22.0), 0, 0), rh)
	_vcyl(0.042, 0.3, Vector3(0.085, -0.2, 0.33), sleeve, Vector3(deg_to_rad(74.0), 0, deg_to_rad(16.0)), rh)
	_vcyl(0.044, 0.06, Vector3(0.06, -0.15, 0.22), glove, Vector3(deg_to_rad(74.0), 0, deg_to_rad(16.0)), rh)

	# ---- left hand under the handguard (moves during the reload)
	left_hand = Node3D.new()
	left_hand.name = "LeftHand"
	left_hand.position = LEFT_BASE
	gun_root.add_child(left_hand)
	_vpart(Vector3(0.03, 0.04, 0.115), Vector3(-0.045, -0.02, 0.0), glove, Vector3(0, 0, deg_to_rad(-30.0)), left_hand)
	for fi in 4:
		_vpart(Vector3(0.02, 0.07, 0.022), Vector3(-0.024 + fi * 0.001, 0.022 + fi * 0.002, -0.048 + fi * 0.03), glove, Vector3(0, 0, deg_to_rad(-22.0)), left_hand)
	_vpart(Vector3(0.022, 0.03, 0.06), Vector3(0.028, 0.016, 0.03), knuckle, Vector3(0, 0, deg_to_rad(-20.0)), left_hand)
	_vcyl(0.042, 0.3, Vector3(-0.1, -0.155, 0.135), sleeve, Vector3(deg_to_rad(76.0), 0, deg_to_rad(-20.0)), left_hand)
	_vcyl(0.044, 0.06, Vector3(-0.068, -0.085, 0.05), glove, Vector3(deg_to_rad(76.0), 0, deg_to_rad(-20.0)), left_hand)

	# ---- muzzle flash
	muzzle_point = Node3D.new()
	muzzle_point.position = Vector3(0, 0.005, -0.86)
	gun_root.add_child(muzzle_point)
	muzzle_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.14
	sm.radial_segments = 8
	sm.rings = 4
	muzzle_mesh.mesh = sm
	muzzle_mesh.material_override = game.fx.add_mat(Color(1.0, 0.72, 0.34, 1.0))
	muzzle_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	muzzle_mesh.visible = false
	muzzle_point.add_child(muzzle_mesh)
	var star := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.26, 0.26)
	star.mesh = qm
	star.material_override = game.fx.flash_mat()
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	muzzle_mesh.add_child(star)
	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.7, 0.38)
	muzzle_light.light_energy = 0.0
	muzzle_light.omni_range = 12.0
	muzzle_point.add_child(muzzle_light)
	# faint fill light for the viewmodel (does not reach the world)
	var vm_fill := OmniLight3D.new()
	vm_fill.light_color = Color(0.72, 0.8, 1.0)
	vm_fill.light_energy = 0.34
	vm_fill.omni_range = 1.1
	vm_fill.omni_attenuation = 1.6
	vm_fill.light_specular = 0.6
	vm_fill.light_volumetric_fog_energy = 0.0
	camera.add_child(vm_fill)
	vm_fill.position = Vector3(0.2, 0.02, -0.22)


func reset_for_mission() -> void:
	hp = max_hp
	alive = true
	pitch = 0.0
	ads = 0.0
	ads_target = 0.0
	mag = MAG_SIZE
	reserve = 240
	reloading = false
	reload_timer = 0.0
	spread = 0.0
	recoil_hold = 0.0
	recoil_recover = 0.0
	gun_kick = 0.0
	muzzle_t = 0.0
	shots = 0
	hits = 0
	velocity = Vector3.ZERO
	last_damage_msec = -100000
	sway_look = Vector2.ZERO
	sway = Vector2.ZERO
	strafe = 0.0
	sprint_blend = 0.0
	land_dip = 0.0
	muzzle_mesh.visible = false
	muzzle_light.light_energy = 0.0
	mag_node.visible = true
	mag_node.position = MAG_BASE
	left_hand.position = LEFT_BASE
	head.rotation = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	ammo_changed.emit()
	damaged.emit(0.0)


func _unhandled_input(event: InputEvent) -> void:
	if not active or not alive:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		var sens := mouse_sens * lerpf(1.0, 0.62, ads)
		rotate_y(-mm.relative.x * sens)
		pitch = clampf(pitch - mm.relative.y * sens, deg_to_rad(-84.0), deg_to_rad(84.0))
		# the weapon lags a little behind fast camera turns
		sway_look.x = clampf(sway_look.x - mm.relative.x * 0.0013, -3.0, 3.0)
		sway_look.y = clampf(sway_look.y - mm.relative.y * 0.0013, -3.0, 3.0)


func _physics_process(delta: float) -> void:
	if not alive:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if active and hp < max_hp and now - last_damage_msec / 1000.0 > 3.5:
		hp = minf(max_hp, hp + 22.0 * delta)
		damaged.emit(0.0)
	if not active:
		_update_visuals(delta)
		return
	fire_cooldown -= delta
	recoil_hold -= delta
	# aim down sights
	ads_target = 1.0 if (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not reloading and not is_sprinting) else 0.0
	# reload
	if reloading:
		reload_timer -= delta
		if reload_timer <= 0.0:
			reloading = false
			mag = MAG_SIZE
			ammo_changed.emit()
	if Input.is_key_pressed(KEY_R) and not reloading and mag < MAG_SIZE and reserve > 0:
		_start_reload()
	# fire
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not reloading and not is_sprinting and fire_cooldown <= 0.0:
		if mag > 0:
			_shoot()
		elif reserve > 0:
			_start_reload()
			game.sfx2d("empty", -6.0)
		else:
			fire_cooldown = 0.35
			game.sfx2d("empty", -6.0)
	# recoil recovery
	if recoil_hold <= 0.0 and recoil_recover > 0.0:
		var step := minf(recoil_recover, delta * 0.5)
		pitch = clampf(pitch - step, deg_to_rad(-84.0), deg_to_rad(84.0))
		recoil_recover -= step
	if not frozen:
		_move(delta)
	else:
		velocity = Vector3.ZERO
		is_sprinting = false
	_update_visuals(delta)


func _move(delta: float) -> void:
	var ix := (1.0 if Input.is_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) else 0.0)
	var iz := (1.0 if Input.is_key_pressed(KEY_S) else 0.0) - (1.0 if Input.is_key_pressed(KEY_W) else 0.0)
	var wish := global_transform.basis.x * ix + global_transform.basis.z * iz
	wish.y = 0.0
	if wish.length() > 0.1:
		wish = wish.normalized()
	is_sprinting = Input.is_key_pressed(KEY_SHIFT) and iz < -0.1 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and is_on_floor() and not reloading
	var spd := 5.3
	if is_sprinting:
		spd = 8.4
	elif ads_target > 0.5:
		spd = 3.3
	if wish.length() > 0.05:
		velocity.x = move_toward(velocity.x, wish.x * spd, 48.0 * delta)
		velocity.z = move_toward(velocity.z, wish.z * spd, 48.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 42.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 42.0 * delta)
	var was_floor := is_on_floor()
	var fall_speed := velocity.y
	if is_on_floor():
		if Input.is_key_pressed(KEY_SPACE):
			velocity.y = 6.8
		else:
			velocity.y = -0.5
	else:
		velocity.y -= 22.0 * delta
	move_and_slide()
	# landing dip: the weapon and the view drop a little when the feet hit the ground
	if not was_floor and is_on_floor() and fall_speed < -4.0:
		land_dip = clampf(-fall_speed * 0.016, 0.04, 0.2)
		game.sfx2d("impact", -14.0, 0.6)


func _start_reload() -> void:
	if reloading or reserve <= 0 or mag >= MAG_SIZE:
		return
	reloading = true
	reload_timer = RELOAD_TIME
	game.sfx2d("reload", -4.0)
	ammo_changed.emit()


func _shoot() -> void:
	fire_cooldown = FIRE_RATE
	mag -= 1
	shots += 1
	ammo_changed.emit()
	fired.emit()
	# noisy cone
	var cone_deg := lerpf(1.35, 0.1, ads) + spread
	spread = minf(spread + 0.32, 2.0)
	var cdir := -camera.global_transform.basis.z
	var dir := _spread(cdir, cone_deg)
	var from := camera.global_position
	var end := from + dir * 320.0
	var q := PhysicsRayQueryParameters3D.create(from, end, 5)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		end = hit.position
		var col = hit.collider
		var normal: Vector3 = hit.normal
		if col is CharacterBody3D and col.has_method("take_damage"):
			hits += 1
			var head_hit: bool = (end.y - col.global_position.y) > 1.52
			col.take_damage(34.0, end, head_hit, dir)
			game.fx.blood(end, -dir)
			var killed: bool = not col.alive
			hit_confirmed.emit(killed, head_hit)
			game.sfx2d("kill" if killed else "hit", -5.0 if killed else -9.0, 1.0 if killed else rng.randf_range(0.95, 1.05))
		elif col.has_meta("barrel"):
			game.explode_barrel(col, end)
		else:
			game.fx.sparks(end, normal, Color(1.0, 0.62, 0.28), 7, 5.0, 0.045, 0.32)
			game.sfx("impact", end, -8.0, rng.randf_range(0.9, 1.1), 8.0, 60.0)
	# visuals
	var muzzle_pos := muzzle_point.global_position
	game.fx.tracer(muzzle_pos, end, Color(1.0, 0.76, 0.4), 0.028)
	# spent casing flies out of the ejection port
	var cb := camera.global_transform.basis
	var port_pos := gun_root.to_global(Vector3(0.055, 0.03, -0.04))
	var shell_vel := cb.x * rng.randf_range(2.2, 3.4) + cb.y * rng.randf_range(1.0, 1.9) - cb.z * rng.randf_range(0.2, 0.8) + velocity * 0.6
	game.fx.eject_casing(port_pos, shell_vel)
	muzzle_mesh.visible = true
	muzzle_mesh.rotation.z = rng.randf() * TAU
	muzzle_light.light_energy = 3.2
	muzzle_t = 0.045
	gun_kick = 1.0
	game.sfx2d("rifle", -3.5, rng.randf_range(0.96, 1.04))
	# recoil
	var kick := deg_to_rad(rng.randf_range(0.42, 0.66) * lerpf(1.0, 0.72, ads))
	pitch = clampf(pitch + kick, deg_to_rad(-84.0), deg_to_rad(84.0))
	recoil_recover += kick * 0.65
	recoil_hold = 0.1
	rotate_y(deg_to_rad(rng.randf_range(-0.22, 0.22) * lerpf(1.0, 0.6, ads)))


func _spread(dir: Vector3, deg: float) -> Vector3:
	var r := deg_to_rad(deg)
	var right := dir.cross(Vector3.UP)
	if right.length() < 0.01:
		right = Vector3.RIGHT
	right = right.normalized()
	var up := right.cross(dir).normalized()
	var a := rng.randf() * TAU
	var m := sqrt(rng.randf()) * tan(r)
	return (dir + right * cos(a) * m + up * sin(a) * m).normalized()


# ---------------------------------------------------------------- animation

func _update_visuals(delta: float) -> void:
	ads = lerpf(ads, ads_target, clampf(delta * 12.0, 0.0, 1.0))
	camera.fov = lerpf(HIP_FOV, ADS_FOV, ads)
	head.rotation.x = pitch
	idle_time += delta
	# walk bob
	var hspeed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and hspeed > 0.5 and not frozen:
		bob_time += delta * (12.5 if is_sprinting else 9.0)
	var move_amt := clampf(hspeed / 5.3, 0.0, 1.55) * (1.0 - ads * 0.85)
	var bob := Vector3(cos(bob_time * 0.5) * 0.009, absf(sin(bob_time * 0.5)) * 0.010, 0.0) * move_amt
	var bob_rot := Vector3(sin(bob_time * 0.5) * 0.012, cos(bob_time * 0.5) * 0.014, cos(bob_time * 0.5) * 0.016) * move_amt
	# slow breathing when still
	var breath_amt := (1.0 - ads * 0.6) * clampf(1.0 - move_amt, 0.25, 1.0)
	var breath := Vector3(sin(idle_time * 1.3) * 0.0016, sin(idle_time * 2.1) * 0.0026, 0.0) * breath_amt
	var breath_rot := Vector3(sin(idle_time * 2.1 + 0.6) * 0.006, sin(idle_time * 1.3) * 0.005, 0.0) * breath_amt
	# weapon sways behind mouse movement, then springs back
	sway_look = sway_look.lerp(Vector2.ZERO, clampf(delta * 7.0, 0.0, 1.0))
	var sway_target := Vector2(clampf(sway_look.x, -0.1, 0.1), clampf(sway_look.y, -0.08, 0.08)) * (1.0 - ads * 0.55)
	sway = sway.lerp(sway_target, clampf(delta * 10.0, 0.0, 1.0))
	var sway_pos := Vector3(-sway.x * 0.32, sway.y * 0.26, 0.0)
	var sway_rot := Vector3(sway.y * 1.25, -sway.x * 1.5, -sway.x * 1.1)
	# strafe lean
	var ix := (1.0 if Input.is_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) else 0.0)
	var strafe_target := ix if not frozen else 0.0
	strafe = lerpf(strafe, strafe_target, clampf(delta * 7.0, 0.0, 1.0))
	camera.rotation.z = lerpf(camera.rotation.z, -strafe * 0.016 * (1.0 - ads * 0.5), clampf(delta * 8.0, 0.0, 1.0))
	# sprint blend
	sprint_blend = lerpf(sprint_blend, 1.0 if is_sprinting else 0.0, clampf(delta * 9.0, 0.0, 1.0))
	# landing dip
	land_dip = lerpf(land_dip, 0.0, clampf(delta * 9.0, 0.0, 1.0))
	# recoil kick
	gun_kick = lerpf(gun_kick, 0.0, clampf(delta * 15.5, 0.0, 1.0))
	# reload timeline: tilt, magazine out, magazine in, tilt back
	var rt := 0.0
	var mag_off := 0.0
	var mag_vis := true
	var left_lift := 0.0
	if reloading:
		var p := clampf(1.0 - reload_timer / RELOAD_TIME, 0.0, 1.0)
		rt = smoothstep(0.0, 0.13, p) * (1.0 - smoothstep(0.86, 1.0, p))
		if p < 0.17:
			mag_off = 0.0
		elif p < 0.36:
			mag_off = -smoothstep(0.17, 0.36, p) * 0.36
		elif p < 0.45:
			mag_off = -0.36
			mag_vis = false
		elif p < 0.70:
			mag_off = -0.36 * (1.0 - smoothstep(0.45, 0.70, p))
			if p > 0.655:
				mag_off += sin(clampf((p - 0.655) / 0.045, 0.0, 1.0) * PI) * 0.018
		else:
			mag_off = 0.0
		left_lift = smoothstep(0.05, 0.2, p) * (1.0 - smoothstep(0.72, 0.88, p))
	mag_node.visible = mag_vis
	mag_node.position = MAG_BASE + Vector3(0.0, mag_off, 0.0)
	var hand_y: float = minf(mag_off, 0.0)
	left_hand.position = LEFT_BASE + Vector3(0.07 * left_lift, (hand_y - 0.07) * left_lift, 0.31 * left_lift)
	left_hand.rotation = Vector3(deg_to_rad(-18.0) * left_lift, 0.0, deg_to_rad(22.0) * left_lift)
	# final pose
	var base_pos := GUN_HIP.lerp(GUN_ADS, ads)
	var sprint_pos := Vector3(-0.075, -0.075, 0.06)
	var sprint_rot := Vector3(deg_to_rad(-22.0), deg_to_rad(38.0), deg_to_rad(28.0))
	var reload_pos := Vector3(-0.03, -0.085, 0.03)
	var reload_rot := Vector3(deg_to_rad(16.0), deg_to_rad(10.0), deg_to_rad(-34.0))
	var pos := base_pos + bob + breath + sway_pos + Vector3(0.012 * strafe, -0.008 * absf(strafe), 0.0)
	pos += sprint_pos * sprint_blend
	pos += reload_pos * rt
	pos.y -= land_dip
	pos.z += 0.075 * gun_kick - 0.012 * gun_kick * (1.0 - ads)
	var rot := Vector3(
		deg_to_rad(2.2 * gun_kick) + bob_rot.x + breath_rot.x + sway_rot.x,
		deg_to_rad(-0.5 * (1.0 - ads)) + bob_rot.y + breath_rot.y + sway_rot.y,
		bob_rot.z + sway_rot.z - strafe * 0.045
	)
	rot += sprint_rot * sprint_blend + reload_rot * rt
	gun_root.position = pos
	gun_root.rotation = rot
	# muzzle flash lifetime
	if muzzle_t > 0.0:
		muzzle_t -= delta
		if muzzle_t <= 0.0:
			muzzle_mesh.visible = false
			muzzle_light.light_energy = 0.0
	spread = maxf(0.0, spread - delta * 3.0)


func take_damage(amount: float) -> void:
	if not alive or not active:
		return
	hp -= amount
	last_damage_msec = Time.get_ticks_msec()
	damaged.emit(amount)
	game.sfx2d("hurt", -5.0, rng.randf_range(0.92, 1.06))
	if hp <= 0.0:
		hp = 0.0
		alive = false
		active = false
		ads = 0.0
		muzzle_mesh.visible = false
		muzzle_light.light_energy = 0.0
		damaged.emit(0.0)
		died.emit()


func _process(delta: float) -> void:
	if not alive:
		# fall to the ground
		head.position.y = lerpf(head.position.y, 0.4, clampf(delta * 3.5, 0.0, 1.0))
		camera.rotation.z = lerpf(camera.rotation.z, deg_to_rad(58.0), clampf(delta * 3.0, 0.0, 1.0))
